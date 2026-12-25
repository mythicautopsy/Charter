-- Charter: shared member data and how it syncs between guildmates.
--
-- Each shared field on a member record is stored as { v = value, t = time, by = editor guid }.
-- The newest edit wins. Dates found automatically ("auto") never overwrite a
-- date an officer set by hand, and between two automatic dates the earlier wins.
--
-- Wire format: records are separated by \030 and fields by \031.
--   header: type \031 senderGuid \031 ...
--   D (digest):  D, sender, scope, hash, q|a, version
--   B (batch):   B, sender, scope, flag ("p" push / "e" edit), then field records
--   field record: guid \031 code \031 value \031 t \031 by     (guid "guild" = guild settings)
--   L (log):     L, sender, "log", flag, then log records
--   log record:  guid \031 kind \031 t \031 text \031 by \031 name \031 class
local _, C = ...

local FIELDS = {
  joined       = { code = "j", scope = "pub", num = true, rule = "officer" },
  main         = { code = "m", scope = "pub",              rule = "self" },
  discord      = { code = "d", scope = "pub", max = 40,    rule = "profile" },
  did          = { code = "u", scope = "pub", max = 24,    rule = "profile" },   -- Discord user id (Raid-Helper)
  role         = { code = "r", scope = "pub", max = 20,    rule = "profile" },
  plays        = { code = "z", scope = "pub", max = 40,    rule = "profile" },
  gnote        = { code = "g", scope = "pub", max = 150,   rule = "officer" },
  prof         = { code = "p", scope = "pub", max = 160,   rule = "self" },
  lfg          = { code = "l", scope = "pub", max = 200,   rule = "own" },
  officerRanks = { code = "k", scope = "pub", num = true,  rule = "gm" },
  onote        = { code = "o", scope = "off", max = 150,   rule = "officer" },
}
C.FIELDS = FIELDS
local BY_CODE = {}
for name, def in pairs(FIELDS) do BY_CODE[def.code] = name end

local SCOPE_CHANNEL = { pub = "GUILD", off = "OFFICER", log = "OFFICER", chat = "GUILD", ochat = "OFFICER", ev = "GUILD" }
local F, R = C.SEP_FIELD, C.SEP_REC
local LOG_SYNC_DAYS = 30
local LOG_SYNC_MAX = 150

local function shortGuid(g)
  local s = (g or ""):gsub("^Player%-", "")
  return s
end
local function longGuid(g)
  if g == "" or g == "auto" or g == "guild" then return g end
  if g:find("^Player%-") then return g end
  return "Player-" .. g
end
C.ShortGuid, C.LongGuid = shortGuid, longGuid

-- Merge -------------------------------------------------------------------------
function C:SetField(rec, field, v, t, by)
  rec.f = rec.f or {}
  local cur = rec.f[field]
  if cur then
    local curAuto, newAuto = cur.by == "auto", by == "auto"
    if curAuto and newAuto then
      if field == "joined" then
        if tonumber(v) and tonumber(cur.v) and tonumber(v) >= tonumber(cur.v) then return false end
      elseif t <= cur.t then
        return false
      end
    elseif newAuto and not curAuto then
      return false
    elseif curAuto and not newAuto then
      -- a manual edit always beats an automatic one
    else
      if t < cur.t then return false end
      if t == cur.t and tostring(v) <= tostring(cur.v) then return false end
    end
  end
  rec.f[field] = { v = v, t = t, by = by }
  local g = self:Guild()
  if g then g.hashCache = nil end
  if field == "main" then
    self.suggestCache = nil
    self.altsIndex = nil
  end
  return true
end

function C:FieldValue(rec, field)
  local x = rec and rec.f and rec.f[field]
  if not x then return nil end
  if x.v == "" then return nil end
  return x.v
end

-- Record a field refers to: a member, or the guild settings record.
local function recordFor(g, guid)
  if guid == "guild" then return g.guildRec end
  return g.members[guid]
end

-- Permissions -----------------------------------------------------------------------
-- Officer ranks are set once by the Guild Master and shared, so every client
-- checks edits the same way. Until that arrives, the local fallback applies.
function C:OfficerRankMax()
  local g = self:Guild()
  local v = g and self:FieldValue(g.guildRec, "officerRanks")
  return tonumber(v) or self.db.settings.officerRankMax or 1
end

function C:RankIsOfficer(rankIndex)
  return rankIndex ~= nil and rankIndex <= self:OfficerRankMax()
end

function C:IAmGuildMaster()
  local g = self:Guild()
  local me = g and g.members[UnitGUID("player") or ""]
  if me then return me.rankIndex == 0 end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex == 0
end

-- Can the member `editorGuid` change `field` on `rec`?
function C:CanEdit(editorGuid, rec, field)
  local def = FIELDS[field]
  local g = self:Guild()
  if not def or not g or not rec then return false end
  local editor = g.members[editorGuid]
  local isMe = editorGuid == UnitGUID("player")
  if def.rule == "gm" then
    if isMe then return self:IAmGuildMaster() end
    return editor and editor.rankIndex == 0 or false
  end
  if def.rule == "own" then return editorGuid == rec.guid end
  local editorOfficer
  if isMe then
    editorOfficer = self:IAmOfficer()
  else
    editorOfficer = editor and self:RankIsOfficer(editor.rankIndex)
  end
  if def.rule == "officer" then return editorOfficer and true or false end
  if editorOfficer then return true end
  if editorGuid == rec.guid then return true end
  if def.rule == "profile" then
    -- a player's alts may edit their main's profile
    return editor and editor.f and editor.f.main and editor.f.main.v == rec.guid or false
  end
  return false
end

-- Local edits --------------------------------------------------------------------
function C:EditField(rec, field, value, quiet)
  local def = FIELDS[field]
  local me = UnitGUID("player")
  if not def or not self:CanEdit(me, rec, field) then
    if not quiet then self:Print("You can't change that.") end
    return false
  end
  if def.num then
    value = tonumber(value) or ""
  else
    value = self.Clean(value, def.max or 80)
  end
  if not self:SetField(rec, field, value, self.Now(), me) then return false end
  if self.db.settings.syncEnabled then
    local body = table.concat({ "B", shortGuid(me), def.scope, "e" }, F) .. R .. self:EncodeRecord(rec, field)
    self:Send(body, SCOPE_CHANNEL[def.scope])
  end
  self:Fire("ROSTER_UPDATED")
  return true
end

-- Encoding ----------------------------------------------------------------------
function C:EncodeRecord(rec, field)
  local x = rec.f[field]
  return table.concat({ shortGuid(rec.guid), FIELDS[field].code, tostring(x.v), tostring(x.t), shortGuid(x.by) }, F)
end

local function encodeLog(e)
  local function c(s) return (tostring(s or ""):gsub("[\030\031]", " ")) end
  return table.concat({ shortGuid(e.guid), c(e.kind), tostring(e.t or 0), c(e.text), c(e.by), c(e.name), c(e.class) }, F)
end

-- Every record that syncs: all members plus the guild settings record.
local function allRecords(g)
  local list = {}
  for guid, rec in pairs(g.members) do list[#list + 1] = { guid, rec } end
  list[#list + 1] = { "guild", g.guildRec }
  table.sort(list, function(a, b) return a[1] < b[1] end)
  return list
end

-- Log entries recent enough to share, newest last.
local function recentLog(g)
  local cutoff = C.Now() - LOG_SYNC_DAYS * 86400
  local out = {}
  for i = #g.log, 1, -1 do
    local e = g.log[i]
    if (e.t or 0) < cutoff or #out >= LOG_SYNC_MAX then break end
    table.insert(out, 1, e)
  end
  return out
end

-- Digest of everything in one scope, so two clients can tell if they differ.
function C:ScopeHash(scope)
  local g = self:Guild()
  if not g then return "0", 0 end
  if scope == "log" then
    if not g.logHash then
      local ids = {}
      for _, e in ipairs(recentLog(g)) do ids[#ids + 1] = e.id or self.LogId(e) end
      table.sort(ids)
      g.logHash = { tostring(self.Hash(table.concat(ids, ";"))), #ids }
    end
    return g.logHash[1], g.logHash[2]
  end
  g.hashCache = g.hashCache or {}
  if g.hashCache[scope] then return g.hashCache[scope][1], g.hashCache[scope][2] end
  local names = {}
  for name, def in pairs(FIELDS) do if def.scope == scope then table.insert(names, name) end end
  table.sort(names)
  local buf, count = {}, 0
  for _, pair in ipairs(allRecords(g)) do
    local guid, rec = pair[1], pair[2]
    for _, field in ipairs(names) do
      local x = rec.f and rec.f[field]
      if x then
        buf[#buf + 1] = guid .. field .. tostring(x.v) .. tostring(x.t)
        count = count + 1
      end
    end
  end
  local h = tostring(self.Hash(table.concat(buf, ";")))
  g.hashCache[scope] = { h, count }
  return h, count
end

-- Protocol --------------------------------------------------------------------------
local pushTimers = {}
local lastPushSeen = {}
local lastAnswered = {}
local newerNoticeShown = false

function C:SendDigest(scope, kind)
  local h = self:ScopeHash(scope)
  local body = table.concat({ "D", shortGuid(UnitGUID("player")), scope, h, kind, self.VERSION }, F)
  self:Send(body, SCOPE_CHANNEL[scope])
end

function C:StartSync(manual)
  if not self.db or not self.db.settings.syncEnabled then return end
  local g = self:Guild()
  if not g or not g.baselined then
    if manual then self:Print("Waiting for the first roster scan before syncing.") end
    return
  end
  g.hashCache = nil
  g.logHash = nil
  self:SendDigest("pub", "q")
  if self:IAmOfficer() then
    self:SendDigest("off", "q")
    self:SendDigest("log", "q")
  end
  if manual then self:Print("Asked guildmates running Charter for their data.") end
end

-- Send everything in a scope, packed into as few messages as possible.
function C:PushScope(scope)
  local g = self:Guild()
  if not g then return end
  local me = shortGuid(UnitGUID("player"))
  local header = table.concat({ scope == "log" and "L" or "B", me, scope, "p" }, F)
  local body, n = header, 0
  local function add(enc)
    if #body + #enc + 1 > 240 and n > 0 then
      self:Send(body, SCOPE_CHANNEL[scope])
      body, n = header, 0
    end
    body = body .. R .. enc
    n = n + 1
  end
  if scope == "log" then
    for _, e in ipairs(recentLog(g)) do add(encodeLog(e)) end
  else
    for _, pair in ipairs(allRecords(g)) do
      local rec = pair[2]
      for field, def in pairs(FIELDS) do
        if def.scope == scope and rec.f and rec.f[field] then add(self:EncodeRecord(rec, field)) end
      end
    end
  end
  if n > 0 then self:Send(body, SCOPE_CHANNEL[scope]) end
  self:Debug("Pushed " .. scope .. " data.")
end

local function schedulePush(scope)
  if pushTimers[scope] then return end
  pushTimers[scope] = true
  C_Timer.After(2 + math.random() * 6, function()
    pushTimers[scope] = nil
    -- someone else already pushed recently; their data covers it
    if lastPushSeen[scope] and GetTime() - lastPushSeen[scope] < 12 then return end
    C:PushScope(scope)
  end)
end

-- Is the sender really the member their message claims to be?
function C:VerifySender(senderGuid, senderName)
  local g = self:Guild()
  local rec = g and g.members[senderGuid]
  if not rec then return nil end
  if self.NameKey(rec.name) ~= self.NameKey(senderName) then return nil end
  return rec
end

function C:OnMessage(body, channel, sender)
  if not self.db or not self.db.settings.syncEnabled then return end
  local g = self:Guild()
  if not g or not g.baselined then return end
  local parts = self.Split(body, R)
  local h = self.Split(parts[1], F)
  local kind, senderGuid = h[1], longGuid(h[2] or "")
  if senderGuid == UnitGUID("player") then return end
  local senderRec = self:VerifySender(senderGuid, sender)
  if not senderRec then
    self:Debug("Ignored a message from " .. tostring(sender) .. ": not matched to a guild member.")
    return
  end
  local scope = h[3]
  if SCOPE_CHANNEL[scope] ~= channel then return end
  senderRec.charterSeen = self.Now()
  senderRec.hasCharter = senderRec.hasCharter or true

  -- guild chat history (UIChat.lua)
  if kind == "H" or kind == "Y" then
    if scope == "chat" or scope == "ochat" then self:OnChatHistory(kind, h, parts, scope, senderRec) end
    return
  end

  -- raids from Raid-Helper (Events.lua)
  if scope == "ev" then
    self:OnEventMessage(kind, h, parts, senderRec)
    return
  end

  if kind == "D" then
    local theirHash, q, version = h[4], h[5], h[6]
    if version and version ~= "" then
      senderRec.hasCharter = version
      if not newerNoticeShown and self.VersionNewer(version, self.VERSION) then
        newerNoticeShown = true
        self:Print("A guildmate is running Charter " .. version .. " (you have " .. self.VERSION .. "). Update it in the CurseForge app when you can.")
      end
    end
    local mine = self:ScopeHash(scope)
    if theirHash == mine then return end
    if q == "q" then
      local now = GetTime()
      local key = sender .. scope
      if not lastAnswered[key] or now - lastAnswered[key] > 30 then
        lastAnswered[key] = now
        self:SendDigest(scope, "a")
      end
    end
    schedulePush(scope)

  elseif kind == "B" and scope ~= "log" then
    if h[4] == "p" then lastPushSeen[scope] = GetTime() end
    local changed = 0
    for i = 2, #parts do
      local r = self.Split(parts[i], F)
      local guid, field = longGuid(r[1] or ""), BY_CODE[r[2] or ""]
      local rec = recordFor(g, guid)
      local def = field and FIELDS[field]
      if rec and def and def.scope == scope then
        local v, t, by = r[3] or "", tonumber(r[4]), longGuid(r[5] or "")
        if def.num then v = tonumber(v) or "" else v = self.Clean(v, def.max or 80) end
        if t and t <= self.Now() + 300 and (by == "auto" or self:CanEdit(by, rec, field)) then
          if self:SetField(rec, field, v, t, by) then changed = changed + 1 end
        end
      end
    end
    if changed > 0 then
      self:Debug("Received " .. changed .. " updates from " .. self.DisplayName(sender))
      self:Fire("ROSTER_UPDATED")
    end

  elseif kind == "L" and scope == "log" then
    -- only officers send on the officer channel, so the sender is trusted here
    if h[4] == "p" then lastPushSeen[scope] = GetTime() end
    local changed = 0
    for i = 2, #parts do
      local r = self.Split(parts[i], F)
      local t = tonumber(r[3])
      if t and r[2] and r[2] ~= "" and t <= self.Now() + 300 then
        local entry = {
          guid = longGuid(r[1] or ""), kind = r[2], t = t,
          text = r[4] ~= "" and r[4] or nil, by = r[5] ~= "" and r[5] or nil,
          name = r[6] ~= "" and r[6] or nil, class = r[7] ~= "" and r[7] or nil,
        }
        if self:MergeLogEntry(g, entry) then changed = changed + 1 end
      end
    end
    if changed > 0 then
      g.logHash = nil
      self:Debug("Received " .. changed .. " log entries from " .. self.DisplayName(sender))
      self:Fire("LOG_ADDED")
    end
  end
end

-- Account main --------------------------------------------------------------------
-- The player picks one of their characters as their main once; every other
-- character on the account links itself to it the next time it logs in.
function C:SetAccountMain(rec)
  local key = self:GuildKey()
  if not key or not rec then return end
  self.db.accountMain = self.db.accountMain or {}
  self.db.accountMain[key] = rec.guid
  self:ApplyAccountMain()
end

function C:ApplyAccountMain()
  local key = self:GuildKey()
  local g = self:Guild()
  if not key or not g or not self.db.accountMain then return end
  local mainGuid = self.db.accountMain[key]
  local me = g.members[UnitGUID("player") or ""]
  if not mainGuid or not me then return end
  local want = (mainGuid == me.guid) and "" or mainGuid
  if (self:FieldValue(me, "main") or "") ~= want then
    self:EditField(me, "main", want)
  end
end

-- Kick off ------------------------------------------------------------------------
local started = false
C:Listen("ROSTER_UPDATED", function()
  if started then return end
  local g = C:Guild()
  if not g or not g.baselined then return end
  started = true
  C:ApplyAccountMain()
  C:Fire("READY")
  C_Timer.After(15, function() C:StartSync(false) end)
end)

C:On("PLAYER_ENTERING_WORLD", function()
  -- leaving an instance is a good moment to catch up
  if started then C_Timer.After(10, function() C:StartSync(false) end) end
end)
