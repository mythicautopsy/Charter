-- Charter: guild raids from Raid-Helper.
--
-- An officer pastes Raid-Helper JSON (the comp tool's export, or an event's
-- sign-ups) and picks the date and time. Charter keeps the raid and sends it
-- to guildmates over the guild addon channel, so only one officer pastes.
--
-- Stored in CharterDB.guilds[key]:
--   events[id]     = { id, t, title, by, updated, slots = { slot, ... },
--                      groups = { [n] = team name or "" } }  (empty groups too)
--   eventsGone[id] = time it was removed (so an old copy can't bring it back)
--   rhLinks[discordUserId] = member guid (an officer's "this is who it is")
-- slot = { u = discord user id, raw = Raid-Helper name, c = character name
--          ("" if not found), cls, spec, role (T/H/M/R), grp, team, note,
--          st = status ("" or Bench / Tentative / Late / Absent),
--          tag = "RL", "MT", "OT" (comma list), heals = tank's slot key or "raid" }
--
-- Wire (scope "ev", GUILD; only accepted from officers):
--   E: E, sender, "ev", id, t, updated, title, by, groups ("1:Team A;2:Team A;..")
--      then one record per slot:
--      u, raw, c, cls, spec, role, grp, team, note, st, tag, heals
--   X: X, sender, "ev", id, updated                 (removed)
--   Q: Q, sender, "ev", newest updated the sender has (asks officers for raids)
local _, C = ...
local F, R = C.SEP_FIELD, C.SEP_REC

local KEEP_DAYS = 14   -- raids are kept this long after they start

C.ROLE_LABEL = { T = "Tanks", H = "Healers", M = "Melee", R = "Ranged" }

-- Raid-Helper colours each class the way the game does
local COLOR_CLASS = {
  c69b6d = "WARRIOR", c79c6e = "WARRIOR", f48cba = "PALADIN", f58cba = "PALADIN",
  aad372 = "HUNTER", abd473 = "HUNTER", fff468 = "ROGUE", fff569 = "ROGUE",
  ffffff = "PRIEST", ["0070dd"] = "SHAMAN", ["0070de"] = "SHAMAN",
  ["3fc7eb"] = "MAGE", ["69ccf0"] = "MAGE", ["8788ee"] = "WARLOCK", ["9482c9"] = "WARLOCK",
  ff7c0a = "DRUID", ff7d0a = "DRUID",
}
local CLASS_WORDS = {
  warrior = "WARRIOR", paladin = "PALADIN", hunter = "HUNTER", rogue = "ROGUE", priest = "PRIEST",
  shaman = "SHAMAN", mage = "MAGE", warlock = "WARLOCK", druid = "DRUID",
}
-- specs that only one class has
local SPEC_CLASS = {
  arms = "WARRIOR", fury = "WARRIOR", retribution = "PALADIN", shockadin = "PALADIN",
  discipline = "PRIEST", shadow = "PRIEST", smite = "PRIEST",
  balance = "DRUID", feral = "DRUID", guardian = "DRUID",
  elemental = "SHAMAN", enhancement = "SHAMAN",
  arcane = "MAGE", fire = "MAGE", frost = "MAGE",
  affliction = "WARLOCK", demonology = "WARLOCK", destruction = "WARLOCK",
  beastmastery = "HUNTER", marksmanship = "HUNTER", survival = "HUNTER",
  assassination = "ROGUE", combat = "ROGUE", subtlety = "ROGUE",
}
local ROLE_WORDS = {
  tank = "T", tanks = "T", healer = "H", healers = "H", heal = "H",
  melee = "M", ranged = "R", caster = "R", casters = "R",
}
local SPEC_ROLE = {
  protection = "T", guardian = "T",
  holy = "H", discipline = "H", restoration = "H",
  arms = "M", fury = "M", retribution = "M", feral = "M", enhancement = "M",
  assassination = "M", combat = "M", subtlety = "M", survival = "M",
}
-- Raid-Helper puts these in className for people who aren't simply signed
local STATUS_WORDS = {
  bench = "Bench", tentative = "Tentative", late = "Late", absence = "Absent", absent = "Absent",
}

-- JSON helpers ------------------------------------------------------------------------
-- (Raid-Helper's JSON is flat enough to read with patterns: each sign-up is
-- an object with no objects inside it.)

local function utf8char(cp)
  if cp >= 0xD800 and cp <= 0xDFFF then return "" end   -- half an emoji
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
  return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local INVISIBLE = { [0x200B] = true, [0x200C] = true, [0x200D] = true, [0x2060] = true, [0x2063] = true, [0xFEFF] = true }
local ESCAPES = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", n = " ", r = " ", t = " ", b = "", f = "" }

local function unescape(s)
  s = s:gsub("\\u(%x%x%x%x)", function(h)
    local cp = tonumber(h, 16)
    if INVISIBLE[cp] then return "" end
    return utf8char(cp)
  end)
  s = s:gsub("\\(.)", ESCAPES)
  -- the same invisible characters, unescaped (U+2063, U+200B..D, U+FEFF)
  s = s:gsub("\226\129\163", ""):gsub("\226\128[\139\140\141]", ""):gsub("\239\187\191", "")
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function str(obj, key)
  -- an empty value first: the pattern below would run on into the next field
  if obj:find('"' .. key .. '"%s*:%s*""') then return "" end
  local v = obj:match('"' .. key .. '"%s*:%s*"(.-[^\\])"')
  return v and unescape(v) or nil
end

local function num(obj, key)
  return tonumber(obj:match('"' .. key .. '"%s*:%s*"?(%-?%d+)'))
end

-- Names --------------------------------------------------------------------------------
-- Raid-Helper names are Discord nicknames, often with the character in them:
--   "Teddimon <Kani Nabe>"        -> character in <>
--   "shano (Chaddius Massivus)"   -> character, or a note, in ()
--   "[chunk0meat] <Lychee Baikia>"
--   "Cyndehime *sat only"         -> "sat only" is a note
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function nameParts(raw)
  local s, note = raw, nil
  local star = s:match("%*%s*(.-)%s*$")
  if star then
    note = star ~= "" and star or nil
    s = s:gsub("%s*%*.*$", "")
  end
  local angle = s:match("<([^>]+)>")
  local paren = s:match("%(([^%)]+)%)")
  local square = s:match("%[([^%]]+)%]")
  local bare = trim((s:gsub("%b<>", ""):gsub("%b()", ""):gsub("%b[]", "")))
  local cands = {}
  for _, c in ipairs({ angle or "", paren or "", bare, square or "" }) do
    c = trim(c)
    if c ~= "" then cands[#cands + 1] = c end
  end
  return cands, note, angle and trim(angle) or nil, paren and trim(paren) or nil, bare
end

-- Discord user id -> the player (main) it was saved on. Rebuilt after roster changes.
local didCache
C:Listen("ROSTER_UPDATED", function() didCache = nil end)
function C:DiscordIdIndex()
  if didCache then return didCache end
  didCache = {}
  local g = self:Guild()
  if not g then return didCache end
  for _, rec in pairs(g.members) do
    local v = self:FieldValue(rec, "did")
    if v and v ~= "" then didCache[v] = rec end
  end
  return didCache
end

-- The guild member a sign-up is, or nil; and how it was found:
-- "link" (an officer said so), "discord" (their saved Discord id), "name", or
-- "guess" (a first name only one member has).
function C:ResolveSignup(slot)
  local g = self:Guild()
  if not g then return nil end
  local link = g.rhLinks and slot.u and g.rhLinks[slot.u]
  if link and g.members[link] then return g.members[link], "link" end
  local cands = nameParts(slot.raw or "")
  -- their Discord id is saved on a member: that player, and the character the
  -- name points at if it's one of theirs (else their main)
  local owner = slot.u and slot.u ~= "" and self:DiscordIdIndex()[slot.u]
  if owner then
    local chars = self:PlayerChars(owner)
    local function theirs(r)
      for _, x in ipairs(chars) do if x == r then return true end end
    end
    if slot.c and slot.c ~= "" then
      local r = self:FindByName(slot.c)
      if r and theirs(r) then return r, "discord" end
    end
    for _, cand in ipairs(cands) do
      local r = self:FindByName(cand)
      if r and theirs(r) then return r, "discord" end
    end
    return self:PlayerOf(owner), "discord"
  end
  if slot.c and slot.c ~= "" then
    local rec = self:FindByName(slot.c)
    if rec then return rec, "name" end
  end
  for _, cand in ipairs(cands) do
    local rec = self:FindByName(cand)
    if rec then return rec, "name" end
  end
  -- one word ("Saber"): the only member whose first name it is, or the only
  -- one of the right class
  for _, cand in ipairs(cands) do
    local key = self.NameKey(cand)
    if not key:find(" ") then
      local hits, classHits = {}, {}
      for _, rec in pairs(g.members) do
        local first = self.NameKey(rec.name or ""):match("^(%S+)")
        if first == key then
          hits[#hits + 1] = rec
          if slot.cls and rec.class == slot.cls then classHits[#classHits + 1] = rec end
        end
      end
      if #hits == 1 then return hits[1], "guess" end
      if #classHits == 1 then return classHits[1], "guess" end
    end
  end
  return nil
end

-- Their Discord nickname: the name without the character in <> or ().
function C.SignupNick(slot)
  local _, _, _, _, bare = nameParts(slot.raw or "")
  return bare ~= "" and bare or (slot.raw or "")
end

-- Save a sign-up's Discord id (and nickname, if they have none) on the player,
-- so everyone's imports find them from now on. Moves the id off anyone else.
function C:RememberDiscord(slot, rec)
  if not rec or not slot.u or slot.u == "" then return end
  local owner = self:PlayerOf(rec)
  local prev = self:DiscordIdIndex()[slot.u]
  if prev and prev ~= owner then self:EditField(prev, "did", "", true) end
  if self:FieldValue(owner, "did") ~= slot.u then self:EditField(owner, "did", slot.u, true) end
  local nick = C.Clean(C.SignupNick(slot), 40)
  if nick ~= "" and (self:FieldValue(owner, "discord") or "") == "" then
    self:EditField(owner, "discord", nick, true)
  end
end

-- The name to show for a sign-up nobody matched yet.
function C.SignupDisplayName(slot)
  local _, _, angle, _, bare = nameParts(slot.raw or "")
  return angle or (bare ~= "" and bare) or slot.raw or "?"
end

-- Parsing -------------------------------------------------------------------------------

local function classOf(color, className, specName)
  local c = color and COLOR_CLASS[color:lower():gsub("^#", "")]
  if c then return c end
  local cn = (className or ""):lower()
  if CLASS_WORDS[cn] then return CLASS_WORDS[cn] end
  local sp = (specName or ""):lower():gsub("%d+$", "")
  return SPEC_CLASS[sp]
end

local function roleOf(className, roleName, specName)
  local r = ROLE_WORDS[(className or ""):lower()] or ROLE_WORDS[(roleName or ""):lower()]
  if r then return r end
  local sp = (specName or ""):lower():gsub("%d+$", "")
  if SPEC_ROLE[sp] then return SPEC_ROLE[sp] end
  if sp ~= "" then return "R" end
  return ""
end

-- Raid-Helper JSON -> { id, t, title, slots, teams }, or nil and a reason.
function C:ParseRaidHelper(text)
  text = (text or ""):gsub("\r", "")
  if not text:find("{") then return nil, "That isn't Raid-Helper JSON. Paste the whole export, starting with {." end

  -- teams: the comp tool's dividers sit between its groups
  local groupTeam = {}
  local groupsTxt = text:match('"groups"%s*:%s*%[(.-)%]')
  local divTxt = text:match('"dividers"%s*:%s*%[(.-)%]')
  local teams = {}
  if groupsTxt then
    local dividers = {}
    for obj in (divTxt or ""):gmatch("{[^{}]*}") do
      local pos = num(obj, "position")
      if pos then dividers[#dividers + 1] = { pos = pos, name = C.Clean(str(obj, "name") or "", 30) } end
    end
    table.sort(dividers, function(a, b) return a.pos < b.pos end)
    local i = 0
    for obj in groupsTxt:gmatch("{[^{}]*}") do
      i = i + 1
      local pos = num(obj, "position") or i
      local team
      for _, d in ipairs(dividers) do
        if d.pos < pos and d.name ~= "" then team = d.name end
      end
      groupTeam[i] = team
      if team and not teams[team] then
        teams[team] = true
        teams[#teams + 1] = team
      end
    end
  end

  local slots = {}
  for obj in text:gmatch("{[^{}]*}") do
    if obj:find('"userId"') or obj:find('"slotNumber"') then
      local raw = str(obj, "name")
      if raw and raw ~= "" then
        local className = str(obj, "className") or ""
        local specName = str(obj, "specName") or ""
        local status = STATUS_WORDS[className:lower()] or STATUS_WORDS[(str(obj, "status") or ""):lower()] or ""
        local grp = num(obj, "groupNumber") or num(obj, "partyId")
        local cands, note, angle, paren = nameParts(raw)
        slots[#slots + 1] = {
          u = str(obj, "userId") or (num(obj, "userId") and tostring(num(obj, "userId"))) or "",
          raw = C.Clean(raw, 60),
          c = "",
          cls = classOf(str(obj, "color"), className, specName) or "",
          spec = C.Clean((specName:gsub("%d+$", "")), 20),
          role = roleOf(className, str(obj, "roleName"), specName),
          grp = grp,
          team = grp and groupTeam[grp] or nil,
          note = C.Clean(note or "", 40),
          st = status,
          paren = paren, angle = angle,   -- used once, to pick the note below
        }
      end
    end
  end
  if #slots == 0 then return nil, "No sign-ups found in that JSON." end

  -- the event's own fields: what is left with every [...] list taken out
  -- (each sign-up has an "id" too)
  local top = text:gsub("%b[]", "")
  local title = str(top, "title")
  if title == "Composition Tool" then title = nil end
  local t = num(top, "startTime") or num(top, "date")
  if t and t > 1e11 then t = math.floor(t / 1000) end   -- milliseconds
  local id = top:match('"id"%s*:%s*"?(%d+)') or tostring(C.Hash(text))
  local groups
  local nGroups = #groupTeam > 0 and #groupTeam or num(top, "groupCount")
  for _, sl in ipairs(slots) do
    if sl.grp then nGroups = math.max(nGroups or 0, sl.grp) end
  end
  if nGroups and nGroups > 0 then
    groups = {}
    for i = 1, math.min(nGroups, 40) do groups[i] = groupTeam[i] or "" end
  end
  return { id = id, t = t, title = title and C.Clean(title, 60) or nil, slots = slots, teams = teams, groups = groups }
end

-- Matching ------------------------------------------------------------------------------

-- Fill in each sign-up's character (and its note) from the roster.
function C:MatchSlots(ev)
  for _, s in ipairs(ev.slots) do
    local rec = self:ResolveSignup(s)
    s.c = rec and rec.name or ""
    if s.paren or s.angle then
      -- "(text)" is a note unless it was the character's name
      local recKey = rec and self.NameKey(rec.name)
      local isNote = s.paren and ((rec and self.NameKey(s.paren) ~= recKey) or (not rec and s.angle))
      if isNote then
        s.note = C.Clean(s.paren .. (s.note ~= "" and (", " .. s.note) or ""), 40)
      end
    end
    s.paren, s.angle = nil, nil
    -- "(RL)", "MT" or "OT" in the Raid-Helper name or note
    if not s.tag or s.tag == "" then
      local text = " " .. (s.raw or "") .. " " .. (s.note or "") .. " "
      local tags = {}
      for _, t in ipairs({ "RL", "MT", "OT" }) do
        if text:find("[^%a]" .. t .. "[^%a]") then tags[#tags + 1] = t end
      end
      s.tag = table.concat(tags, ",")
      -- a note that only said "RL" is now the tag
      local bare = (s.note or ""):upper():gsub("[^%a,]", "")
      if bare == "RL" or bare == "MT" or bare == "OT" then s.note = "" end
    end
  end
end

-- Storage -------------------------------------------------------------------------------

function C:Events()
  local g = self:Guild()
  if not g then return {} end
  g.events = g.events or {}
  g.eventsGone = g.eventsGone or {}
  g.rhLinks = g.rhLinks or {}
  return g.events
end

-- Raids, soonest first; past ones (started over 6 hours ago) at the end, newest first.
function C:SortedEvents()
  local now = self.Now()
  local up, past = {}, {}
  for _, ev in pairs(self:Events()) do
    if (ev.t or 0) > now - 6 * 3600 then up[#up + 1] = ev else past[#past + 1] = ev end
  end
  table.sort(up, function(a, b) return (a.t or 0) < (b.t or 0) end)
  table.sort(past, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return up, past
end

local function prune()
  local g = C:Guild()
  if not g then return end
  C:Events()
  local cutoff = C.Now() - KEEP_DAYS * 86400
  for id, ev in pairs(g.events) do
    if (ev.t or 0) < cutoff then g.events[id] = nil end
  end
  for id, t in pairs(g.eventsGone) do
    if t < cutoff then g.eventsGone[id] = nil end
  end
end

-- Sending -------------------------------------------------------------------------------

local lastSent = {}   -- [id] = GetTime() we last sent it

function C:SendEvent(ev)
  local c = C.Clean
  local body = table.concat({ "E", C.ShortGuid(UnitGUID("player")), "ev", ev.id, tostring(ev.t or 0),
    tostring(ev.updated or 0), c(ev.title, 60), c(ev.by, 40), C.EncodeGroups(ev.groups) }, F)
  for _, s in ipairs(ev.slots) do
    body = body .. R .. table.concat({ c(s.u, 24), c(s.raw, 60), c(s.c, 40), c(s.cls, 12), c(s.spec, 20),
      c(s.role, 1), tostring(s.grp or ""), c(s.team, 30), c(s.note, 40), c(s.st, 12), c(s.tag, 12), c(s.heals, 40) }, F)
  end
  lastSent[ev.id] = GetTime()
  self:Send(body, "GUILD")
end

-- An officer saves a raid (new or changed) and sends it to the guild.
function C:SaveEvent(ev)
  local g = self:Guild()
  if not g or not self:IAmOfficer() then return end
  local events = self:Events()
  local me = g.members[UnitGUID("player") or ""]
  ev.by = me and me.name or UnitName("player")
  ev.updated = self.Now()
  self:MatchSlots(ev)
  ev.teams = nil
  if not ev.groups or not next(ev.groups) then
    ev.groups = {}
    for i = 1, 8 do ev.groups[i] = "" end
  end
  events[ev.id] = ev
  g.eventsGone[ev.id] = nil
  self:SendEvent(ev)
  -- remember who's who for next time (not for first-name guesses)
  for _, s in ipairs(ev.slots) do
    local rec, how = self:ResolveSignup(s)
    if rec and (how == "name" or how == "link") and s.u ~= "" and self:FieldValue(self:PlayerOf(rec), "did") ~= s.u then
      self:RememberDiscord(s, rec)
    end
  end
  self:Fire("EVENTS_UPDATED")
end

function C:RemoveEvent(id)
  local g = self:Guild()
  if not g or not self:IAmOfficer() then return end
  local events = self:Events()
  if not events[id] then return end
  events[id] = nil
  local t = self.Now()
  g.eventsGone[id] = t
  self:Send(table.concat({ "X", C.ShortGuid(UnitGUID("player")), "ev", id, tostring(t) }, F), "GUILD")
  self:Fire("EVENTS_UPDATED")
end

-- An officer says which member a sign-up is; it sticks for later imports.
function C:LinkSignup(slot, rec)
  local g = self:Guild()
  if not g or not self:IAmOfficer() then return end
  self:Events()
  g.rhLinks[slot.u] = rec.guid
  self:RememberDiscord(slot, rec)
  for _, ev in pairs(g.events) do
    local changed = false
    for _, s in ipairs(ev.slots) do
      if s.u ~= "" and s.u == slot.u and s.c ~= rec.name then
        s.c = rec.name
        changed = true
      end
    end
    if changed then
      ev.updated = self.Now()
      self:SendEvent(ev)
    end
  end
  self:Fire("EVENTS_UPDATED")
end

-- Anyone: "this sign-up is me" (saves their Discord id on their own character).
function C:ClaimSignup(slot)
  local g = self:Guild()
  local me = g and g.members[UnitGUID("player") or ""]
  if not me or not slot.u or slot.u == "" then return false end
  self:Events()
  g.rhLinks[slot.u] = me.guid
  self:RememberDiscord(slot, me)
  self:Fire("EVENTS_UPDATED")
  return true
end

-- Receiving -----------------------------------------------------------------------------

local pendingQ = {}

function C:OnEventMessage(kind, h, parts, senderRec)
  local g = self:Guild()
  if not g then return end
  local events = self:Events()

  if kind == "Q" then
    if not self:IAmOfficer() then return end
    local since = tonumber(h[4]) or 0
    local key = h[2] or ""
    if pendingQ[key] then return end
    pendingQ[key] = true
    C_Timer.After(2 + math.random() * 4, function()
      pendingQ[key] = nil
      local up = self:SortedEvents()
      for _, ev in ipairs(up) do
        -- another officer may have just sent it
        if (ev.updated or 0) > since and not (lastSent[ev.id] and GetTime() - lastSent[ev.id] < 30) then
          self:SendEvent(ev)
        end
      end
    end)
    return
  end

  -- raids only come from officers
  if not self:RankIsOfficer(senderRec.rankIndex) then
    self:Debug("Ignored a raid from " .. self.DisplayName(senderRec.name) .. ": not an officer.")
    return
  end
  local id = h[4]
  if not id or id == "" then return end

  if kind == "X" then
    local t = tonumber(h[5]) or 0
    local cur = events[id]
    if cur and (cur.updated or 0) > t then return end
    events[id] = nil
    g.eventsGone[id] = math.max(g.eventsGone[id] or 0, t)
    self:Fire("EVENTS_UPDATED")
    return
  end

  if kind ~= "E" then return end
  local t, updated = tonumber(h[5]) or 0, tonumber(h[6]) or 0
  if g.eventsGone[id] and g.eventsGone[id] >= updated then return end
  local cur = events[id]
  if cur and (cur.updated or 0) >= updated then return end
  lastSent[id] = GetTime()   -- someone sent it: officers answering a Q skip it
  local ev = { id = id, t = t, updated = updated, title = h[7] or "", by = h[8] or "", slots = {},
    groups = C.DecodeGroups(h[9]) }
  for i = 2, #parts do
    local r = self.Split(parts[i], F)
    if r[2] and r[2] ~= "" then
      ev.slots[#ev.slots + 1] = {
        u = r[1] or "", raw = r[2], c = r[3] or "", cls = r[4] or "", spec = r[5] or "", role = r[6] or "",
        grp = tonumber(r[7] or ""), team = (r[8] ~= "" and r[8]) or nil, note = r[9] or "", st = r[10] or "",
        tag = r[11] or "", heals = r[12] or "",
      }
    end
  end
  events[id] = ev
  self:Fire("EVENTS_UPDATED")
  self:Debug("Got the raid \"" .. (ev.title ~= "" and ev.title or "Raid") .. "\" from " .. self.DisplayName(senderRec.name) .. ".")
end

function C:RequestEvents()
  local newest = 0
  for _, ev in pairs(self:Events()) do newest = math.max(newest, ev.updated or 0) end
  self:Send(table.concat({ "Q", C.ShortGuid(UnitGUID("player")), "ev", tostring(newest) }, F), "GUILD")
end

-- Time ----------------------------------------------------------------------------------

function C.TimeOfDay(t)
  if GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1" then return date("%H:%M", t) end
  local s = date("%I:%M %p", t):lower():gsub("^0", "")
  return s
end

function C.EventWhen(t, long)
  if not t or t == 0 then return "No time set" end
  return date(long and "%A %d %b" or "%a %d %b", t) .. ", " .. C.TimeOfDay(t)
end

-- "in 2 days 3 h", "in 40 min", "started 1 h ago"
function C.Until(t)
  if not t or t == 0 then return "" end
  local d = t - C.Now()
  local function span(s)
    if s >= 2 * 86400 then return math.floor(s / 86400) .. " days" end
    if s >= 86400 then return "1 day " .. math.floor((s - 86400) / 3600) .. " h" end
    if s >= 3600 then
      local m = math.floor((s % 3600) / 60)
      return math.floor(s / 3600) .. " h" .. (m > 0 and (" " .. m .. " min") or "")
    end
    return math.max(1, math.floor(s / 60)) .. " min"
  end
  if d > 0 then return "in " .. span(d) end
  if d > -6 * 3600 then return "started " .. span(-d) .. " ago" end
  return C.Ago(t)
end

-- Typed date and time -> epoch. date: "27/12", "27/12/2026", "2026-12-27",
-- "today", "tomorrow", or a weekday ("sat"). time: "20:00", "8pm", "8:30 pm".
local WEEKDAYS = { sun = 1, mon = 2, tue = 3, wed = 4, thu = 5, fri = 6, sat = 7 }

function C.ParseWhen(dateText, timeText)
  local dt = (dateText or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local tt = (timeText or ""):lower():gsub("%s+", "")
  local now = date("*t")
  local y, m, d
  if dt == "today" or dt == "" then
    y, m, d = now.year, now.month, now.day
  elseif dt == "tomorrow" then
    local tm = date("*t", time() + 86400)
    y, m, d = tm.year, tm.month, tm.day
  elseif WEEKDAYS[dt:sub(1, 3)] and dt:match("^%a+$") then
    local ahead = (WEEKDAYS[dt:sub(1, 3)] - now.wday) % 7
    local tm = date("*t", time() + ahead * 86400)
    y, m, d = tm.year, tm.month, tm.day
  else
    local a, b, c = dt:match("^(%d+)%-(%d+)%-(%d+)$")
    if a and #a == 4 then
      y, m, d = tonumber(a), tonumber(b), tonumber(c)
    else
      d, m, y = dt:match("^(%d+)[/%.%-](%d+)[/%.%-]?(%d*)$")
      d, m, y = tonumber(d), tonumber(m), tonumber(y)
      if y and y < 100 then y = 2000 + y end
      if d and not y then
        y = now.year
        -- "05/01" typed in December means next January
        if m < now.month - 1 then y = y + 1 end
      end
    end
  end
  if not (y and m and d) or m < 1 or m > 12 or d < 1 or d > 31 then return nil, "Date not understood. Try 27/12, tomorrow or sat." end
  local hh, mm, ap = tt:match("^(%d%d?)[:%.]?(%d%d)(%a*)$")
  if not hh then hh, ap = tt:match("^(%d%d?)(%a*)$"); mm = "0" end
  hh, mm = tonumber(hh), tonumber(mm)
  if not hh then return nil, "Time not understood. Try 20:00 or 8pm." end
  if ap == "pm" and hh < 12 then hh = hh + 12 elseif ap == "am" and hh == 12 then hh = 0 end
  if hh > 23 or mm > 59 then return nil, "Time not understood. Try 20:00 or 8pm." end
  return time({ year = y, month = m, day = d, hour = hh, min = mm, sec = 0 })
end

-- Where am I in this raid? -> slot, or nil
function C:MySlot(ev)
  for _, s in ipairs(ev.slots) do
    local rec = self:ResolveSignup(s)
    if rec and self:IsMine(rec) then return s, rec end
  end
end

-- Groups on the wire: "1:Team A;2:Team A;5:Team B" (":" and ";" are taken out of names)
function C.EncodeGroups(groups)
  local out = {}
  for n, team in pairs(groups or {}) do
    out[#out + 1] = n .. ":" .. C.Clean(team, 30):gsub("[:;]", " ")
  end
  table.sort(out, function(a, b) return tonumber(a:match("^%d+")) < tonumber(b:match("^%d+")) end)
  return table.concat(out, ";")
end

function C.DecodeGroups(text)
  if not text or text == "" then return nil end
  local groups = {}
  for n, team in text:gmatch("(%d+):([^;]*)") do groups[tonumber(n)] = team end
  return next(groups) and groups or nil
end

-- Editing (officers) ------------------------------------------------------------------

local function slotKey(s)
  if s.u and s.u ~= "" then return s.u end
  return "n:" .. C.NameKey((s.c ~= "" and s.c) or s.raw or "")
end
C.SlotKey = slotKey

-- Fold a new paste into a raid that already exists. A comp (players with
-- groups) sets everyone's group; a sign-up list adds the people who aren't
-- in yet (bench, tentative, late, absent, or simply not placed) and keeps
-- everyone's spot. Returns how many players were added.
function C:MergeRaid(old, new)
  local byKey = {}
  for _, s in ipairs(old.slots) do byKey[slotKey(s)] = s end
  local isComp = false
  for _, s in ipairs(new.slots) do if s.grp then isComp = true break end end
  local seen, added = {}, 0
  for _, s in ipairs(new.slots) do
    local k = slotKey(s)
    seen[k] = true
    local o = byKey[k]
    if o then
      if isComp then
        o.grp, o.team, o.st = s.grp, s.team, ""
      elseif not o.grp then
        o.st = s.st
      end
      for _, f in ipairs({ "cls", "spec", "role", "note" }) do
        if s[f] and s[f] ~= "" then o[f] = s[f] end
      end
      o.raw = s.raw
      o.paren, o.angle = s.paren, s.angle
    else
      old.slots[#old.slots + 1] = s
      byKey[k] = s
      added = added + 1
    end
  end
  if isComp then
    -- placed before but not in this comp: no longer placed
    for _, s in ipairs(old.slots) do
      if s.grp and not seen[slotKey(s)] then s.grp, s.team = nil, nil end
    end
    if new.groups then old.groups = new.groups end
  end
  return added
end

-- After a change: show it now, send it once the officer stops for a moment.
local sendToken = {}
function C:EventChanged(ev)
  ev.updated = self.Now()
  self:Fire("EVENTS_UPDATED")
  local token = {}
  sendToken[ev.id] = token
  C_Timer.After(3, function()
    if sendToken[ev.id] ~= token then return end
    sendToken[ev.id] = nil
    if self:Events()[ev.id] == ev then self:SendEvent(ev) end
  end)
end

local function place(ev, s, grp, st)
  s.grp = grp
  s.team = grp and ev.groups and ev.groups[grp] ~= "" and ev.groups[grp] or nil
  s.st = st or ""
end

function C:GroupSize(ev, grp)
  local n = 0
  for _, s in ipairs(ev.slots) do if s.grp == grp and s.st == "" then n = n + 1 end end
  return n
end

-- dest: { grp = n } | { st = "Bench" } | { unplace = true } | { swap = otherSlot }
-- Returns false and a reason when it can't.
function C:MoveSlot(ev, s, dest)
  if not self:IAmOfficer() or s == dest.swap then return false end
  if dest.swap then
    local o = dest.swap
    local g1, st1 = s.grp, s.st
    place(ev, s, o.grp, o.st)
    place(ev, o, g1, st1)
  elseif dest.grp then
    if s.grp == dest.grp and s.st == "" then return false end
    if self:GroupSize(ev, dest.grp) >= 5 then
      return false, "Group " .. dest.grp .. " is full. Drop onto a player to swap."
    end
    place(ev, s, dest.grp, "")
  elseif dest.st then
    place(ev, s, nil, dest.st)
  elseif dest.unplace then
    place(ev, s, nil, "")
  end
  self:EventChanged(ev)
  return true
end

-- Roles in the raid ------------------------------------------------------------------

C.TAG_LABEL = { RL = "Raid leader", MT = "Main tank", OT = "Off tank" }

function C.HasTag(s, tag)
  return ((s.tag or "") .. ","):find(tag .. ",", 1, true) ~= nil
end

-- One raid leader and one main tank per team (or per raid with no teams).
function C:ToggleTag(ev, s, tag)
  if not self:IAmOfficer() then return end
  local function set(x, t, want)
    local parts = {}
    for part in (x.tag or ""):gmatch("[^,]+") do if part ~= t then parts[#parts + 1] = part end end
    if want then parts[#parts + 1] = t end
    x.tag = table.concat(parts, ",")
  end
  local on = not C.HasTag(s, tag)
  if on then
    if tag == "RL" or tag == "MT" then
      for _, x in ipairs(ev.slots) do
        if x ~= s and (x.team or "") == (s.team or "") then set(x, tag, false) end
      end
    end
    -- a main tank isn't also an off tank
    if tag == "MT" then set(s, "OT", false) elseif tag == "OT" then set(s, "MT", false) end
  end
  set(s, tag, on)
  self:EventChanged(ev)
end

-- target: a tank's slot, "raid", or nil to clear
function C:SetHeals(ev, s, target)
  if not self:IAmOfficer() then return end
  s.heals = (target == "raid" and "raid") or (target and slotKey(target)) or ""
  self:EventChanged(ev)
end

function C:SlotByKey(ev, key)
  if not key or key == "" or key == "raid" then return nil end
  for _, x in ipairs(ev.slots) do if slotKey(x) == key then return x end end
end

-- Tanks a healer in this team could be given: marked tanks first, then the rest.
function C:TanksFor(ev, s)
  local marked, others = {}, {}
  for _, x in ipairs(ev.slots) do
    if x ~= s and x.st == "" and (x.team or "") == (s.team or "") then
      if C.HasTag(x, "MT") then table.insert(marked, 1, x)
      elseif C.HasTag(x, "OT") then marked[#marked + 1] = x
      elseif x.role == "T" then others[#others + 1] = x end
    end
  end
  for _, x in ipairs(others) do marked[#marked + 1] = x end
  return marked
end

function C:RemoveFromRaid(ev, s)
  if not self:IAmOfficer() then return end
  for i, x in ipairs(ev.slots) do
    if x == s then table.remove(ev.slots, i) break end
  end
  self:EventChanged(ev)
end

-- Add a guild member by hand (not placed yet). Returns false if already in.
function C:AddToRaid(ev, rec)
  if not self:IAmOfficer() then return false end
  for _, s in ipairs(ev.slots) do
    if self:ResolveSignup(s) == rec then return false end
  end
  ev.slots[#ev.slots + 1] = {
    u = "", raw = self.DisplayName(rec.name), c = rec.name, cls = rec.class or "",
    spec = "", role = "", note = "", st = "",
  }
  self:EventChanged(ev)
  return true
end

-- Copy for Discord ---------------------------------------------------------------------
-- Discord's <t:...> timestamps show the time in each reader's own time zone.
function C:RaidDiscordText(ev)
  local out = {}
  local function name(s)
    local rec = self:ResolveSignup(s)
    return rec and self.DisplayName(rec.name) or C.SignupDisplayName(s)
  end
  local function tagged(s)
    local t = {}
    for _, tag in ipairs({ "RL", "MT", "OT" }) do if C.HasTag(s, tag) then t[#t + 1] = tag end end
    return (#t > 0 and ("**" .. table.concat(t, "/") .. "** ") or "") .. name(s)
  end
  local title = (ev.title and ev.title ~= "") and ev.title or "Raid"
  if ev.t and ev.t > 0 then
    out[#out + 1] = "**" .. title .. "** - <t:" .. ev.t .. ":F> (<t:" .. ev.t .. ":R>)"
  else
    out[#out + 1] = "**" .. title .. "**"
  end

  -- groups, team by team
  local nums = {}
  for n in pairs(ev.groups or {}) do nums[#nums + 1] = n end
  for _, s in ipairs(ev.slots) do
    if s.grp and not (ev.groups and ev.groups[s.grp]) then nums[#nums + 1] = s.grp end
  end
  table.sort(nums)
  local teams, order, seenNum = {}, {}, {}
  for _, n in ipairs(nums) do
    if not seenNum[n] then
      seenNum[n] = true
      local team = (ev.groups and ev.groups[n]) or ""
      if team == "" then
        for _, s in ipairs(ev.slots) do if s.grp == n and s.team then team = s.team break end end
      end
      if not teams[team] then
        teams[team] = {}
        order[#order + 1] = team
      end
      table.insert(teams[team], n)
    end
  end
  for _, team in ipairs(order) do
    out[#out + 1] = ""
    if team ~= "" then out[#out + 1] = "__**" .. team .. "**__" end
    local rl, tanks, heals = {}, {}, {}
    local groupLines = {}
    for _, n in ipairs(teams[team]) do
      local names = {}
      for _, s in ipairs(ev.slots) do
        if s.grp == n and s.st == "" then
          names[#names + 1] = tagged(s)
          if C.HasTag(s, "RL") then rl[#rl + 1] = name(s) end
          if C.HasTag(s, "MT") then table.insert(tanks, 1, "MT " .. name(s)) end
          if C.HasTag(s, "OT") then tanks[#tanks + 1] = "OT " .. name(s) end
          if (s.heals or "") ~= "" then
            local tk = self:SlotByKey(ev, s.heals)
            heals[#heals + 1] = name(s) .. " > " .. (s.heals == "raid" and "raid" or (tk and name(tk) or "?"))
          end
        end
      end
      if #names > 0 then groupLines[#groupLines + 1] = "**Group " .. n .. ":** " .. table.concat(names, ", ") end
    end
    if #rl > 0 then out[#out + 1] = "Raid leader: " .. table.concat(rl, ", ") end
    if #tanks > 0 then out[#out + 1] = "Tanks: " .. table.concat(tanks, ", ") end
    if #heals > 0 then out[#out + 1] = "Healing: " .. table.concat(heals, ", ") end
    for _, l in ipairs(groupLines) do out[#out + 1] = l end
  end

  -- everyone not in a group
  local rest = {
    { "Bench", function(s) return s.st == "Bench" end },
    { "Signed up, not placed", function(s) return not s.grp and s.st == "" end },
    { "Tentative", function(s) return s.st == "Tentative" end },
    { "Late", function(s) return s.st == "Late" end },
    { "Absent", function(s) return s.st == "Absent" end },
  }
  local first = true
  for _, r in ipairs(rest) do
    local names = {}
    for _, s in ipairs(ev.slots) do if r[2](s) then names[#names + 1] = name(s) end end
    if #names > 0 then
      if first then out[#out + 1] = "" first = false end
      out[#out + 1] = "**" .. r[1] .. ":** " .. table.concat(names, ", ")
    end
  end
  return table.concat(out, "\n")
end

function C.SlotPlace(s)
  local bits = {}
  if s.team and s.team ~= "" then bits[#bits + 1] = s.team end
  if s.grp then bits[#bits + 1] = "Group " .. s.grp end
  if s.st and s.st ~= "" then bits[#bits + 1] = s.st end
  return table.concat(bits, ", ")
end

-- Next raid per member (Roster badge, member card) ------------------------------------

local nextCache, nextCacheAt
local function dropNext() nextCache = nil end
C:Listen("EVENTS_UPDATED", dropNext)
C:Listen("ROSTER_UPDATED", dropNext)

-- The soonest raid (starting in the next 7 days, or under way) a member's
-- player is in: ev, slot. nil if none.
function C:NextRaidOf(rec)
  if not rec then return nil end
  local now = self.Now()
  if not nextCache or now - (nextCacheAt or 0) > 60 then
    nextCache, nextCacheAt = {}, now
    local up = self:SortedEvents()
    for _, ev in ipairs(up) do
      if (ev.t or 0) < now + 7 * 86400 then
        for _, s in ipairs(ev.slots) do
          if s.st == "" or s.st == "Bench" then
            local r = self:ResolveSignup(s)
            if r then
              local p = self:PlayerOf(r)
              if not nextCache[p.guid] then nextCache[p.guid] = { ev, s } end
              if not nextCache[r.guid] then nextCache[r.guid] = { ev, s } end
            end
          end
        end
      end
    end
  end
  local hit = nextCache[rec.guid] or nextCache[self:PlayerOf(rec).guid]
  if hit then return hit[1], hit[2] end
end

-- Invite and sort (raid leader) ----------------------------------------------------------
-- team: a team name, or nil for the whole raid. A single team's groups are
-- put in game groups 1, 2, 3 ... in order (Team B's groups 5-8 become 1-4).

function C:RaidWanted(ev, team)
  local nums, seen = {}, {}
  for _, s in ipairs(ev.slots) do
    if s.st == "" and s.grp and (not team or s.team == team) and not seen[s.grp] then
      seen[s.grp] = true
      nums[#nums + 1] = s.grp
    end
  end
  table.sort(nums)
  local target = {}
  for i, n in ipairs(nums) do target[n] = team and i or n end
  local want, offline, missing = {}, {}, {}
  for _, s in ipairs(ev.slots) do
    if s.st == "" and s.grp and target[s.grp] then
      local rec = self:ResolveSignup(s)
      if not rec then
        missing[#missing + 1] = C.SignupDisplayName(s)
      else
        local on = rec.online and rec or self:PlayerOnlineChar(rec)
        if on then
          want[#want + 1] = { name = self.DisplayName(on.name), key = self.NameKey(on.name), grp = math.min(8, target[s.grp]) }
        else
          offline[#offline + 1] = self.DisplayName(rec.name)
        end
      end
    end
  end
  return want, offline, missing
end

local function inMyGroup(name)
  return (UnitInRaid and UnitInRaid(name)) or (UnitInParty and UnitInParty(name))
end

local inviteQueue, inviteFrame

local function sendInvites(list)
  local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if not fn then return false end
  for i, name in ipairs(list) do
    C_Timer.After((i - 1) * 0.15, function()
      if not inMyGroup(name) then pcall(fn, name) end
    end)
  end
  return true
end

function C:InviteRaid(ev, team)
  if InCombatLockdown and InCombatLockdown() then self:Print("Can't invite in combat.") return end
  local want, offline, missing = self:RaidWanted(ev, team)
  local me = self.NameKey(UnitName("player") or "")
  local g = self:Guild()
  local myRec = g and g.members[UnitGUID("player") or ""]
  if myRec then me = self.NameKey(myRec.name) end
  local list = {}
  for _, w in ipairs(want) do
    if w.key ~= me and not inMyGroup(w.name) then list[#list + 1] = w.name end
  end
  if #list == 0 then
    self:Print("Nobody to invite: everyone online is already in your group." .. (#offline > 0 and (" Offline: " .. table.concat(offline, ", ") .. ".") or ""))
    return
  end
  local size = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  if size == 0 then size = 1 end
  if not IsInRaid() and size + #list > 5 then
    -- a party holds 5: fill it, make it a raid once they join, then the rest
    local room = 5 - size
    local first = {}
    for i = 1, room do first[#first + 1] = table.remove(list, 1) end
    inviteQueue = list
    if not inviteFrame then
      inviteFrame = CreateFrame("Frame")
      inviteFrame:SetScript("OnEvent", function(f)
        if not inviteQueue then f:UnregisterAllEvents() return end
        if IsInRaid() then
          local rest = inviteQueue
          inviteQueue = nil
          f:UnregisterAllEvents()
          sendInvites(rest)
        elseif IsInGroup() and UnitIsGroupLeader("player") then
          local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
          if convert then pcall(convert) end
        end
      end)
    end
    inviteFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    sendInvites(first)
    self:Print("Inviting " .. #first .. " now; the other " .. #inviteQueue .. " once it's a raid (it turns into one when the first accepts).")
  else
    sendInvites(list)
    self:Print("Inviting " .. #list .. (team and (" from " .. team) or "") .. ".")
  end
  if #offline > 0 then self:Print("Offline: " .. table.concat(offline, ", ") .. ".") end
  if #missing > 0 then self:Print("Not found in the guild (invite them yourself): " .. table.concat(missing, ", ") .. ".") end
end

-- Move raid members into their planned groups, a few moves at a time.
function C:SortRaid(ev, team)
  if not IsInRaid() then self:Print("You're not in a raid yet. Invite first.") return end
  if not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
    self:Print("Only the raid leader or an assistant can move people between groups.")
    return
  end
  if InCombatLockdown and InCombatLockdown() then self:Print("Can't move people in combat.") return end
  local want = {}
  for _, w in ipairs((self:RaidWanted(ev, team))) do want[w.key] = w.grp end
  local passes = 0
  local function pass()
    passes = passes + 1
    if InCombatLockdown and InCombatLockdown() then return end
    local members, count = {}, {}
    for i = 1, GetNumGroupMembers() do
      local name, _, sub = GetRaidRosterInfo(i)
      if name then
        members[#members + 1] = { i = i, key = self.NameKey(name), sub = sub }
        count[sub] = (count[sub] or 0) + 1
      end
    end
    local moved = 0
    for _, m in ipairs(members) do
      local tg = want[m.key]
      if tg and m.sub ~= tg and moved < 6 then
        if (count[tg] or 0) < 5 then
          pcall(SetRaidSubgroup, m.i, tg)
          count[m.sub] = count[m.sub] - 1
          count[tg] = (count[tg] or 0) + 1
          m.sub = tg
          moved = moved + 1
        else
          -- swap with someone in that group who belongs elsewhere
          for _, o in ipairs(members) do
            if o.sub == tg and want[o.key] ~= tg then
              pcall(SwapRaidSubgroup, m.i, o.i)
              o.sub, m.sub = m.sub, tg
              moved = moved + 1
              break
            end
          end
        end
      end
    end
    if moved == 0 then
      self:Print("Raid sorted into its groups.")
    elseif passes < 15 then
      C_Timer.After(0.7, pass)
    else
      self:Print("Couldn't finish sorting: some groups are full of people not in the plan. Move them and try again.")
    end
  end
  pass()
end

-- Start-up ------------------------------------------------------------------------------

C:Listen("READY", function()
  prune()
  C_Timer.After(20, function() C:RequestEvents() end)
  -- a reminder when you're in a raid in the next 12 hours
  C_Timer.After(30, function()
    local up = C:SortedEvents()
    local ev = up[1]
    if not ev or not ev.t then return end
    local d = ev.t - C.Now()
    if d < 0 or d > 12 * 3600 then return end
    local s = C:MySlot(ev)
    if not s then return end
    local place = C.SlotPlace(s)
    C:Print((ev.title ~= "" and ev.title or "Raid") .. " " .. C.Until(ev.t) .. " (" .. C.TimeOfDay(ev.t) .. ")"
      .. (place ~= "" and (". You're in " .. place) or "") .. ". /charter to see the groups.")
  end)
end)
