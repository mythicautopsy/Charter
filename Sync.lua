-- Charter: shared member data and how it syncs between guildmates.
--
-- Each shared field on a member record is stored as { v = value, t = time, by = editor guid }.
-- The newest edit wins. Dates found automatically ("auto") never overwrite a
-- date an officer set by hand, and between two automatic dates the earlier wins.
--
-- Wire format: records are separated by \030 and fields by \031.
--   header: type \031 senderGuid \031 ...
--   D (digest):  D, sender, scope, hash, q|a, version
--   B (batch):   B, sender, scope, flag ("p" push / "e" edit), then records
--   record:      guid \031 code \031 value \031 t \031 by
local _, C = ...

local FIELDS = {
  joined  = { code = "j", scope = "pub", num = true,  rule = "officer" },
  main    = { code = "m", scope = "pub",               rule = "self" },
  discord = { code = "d", scope = "pub", max = 40,     rule = "profile" },
  role    = { code = "r", scope = "pub", max = 20,     rule = "profile" },
  plays   = { code = "z", scope = "pub", max = 40,     rule = "profile" },
  onote   = { code = "o", scope = "off", max = 150,    rule = "officer" },
}
C.FIELDS = FIELDS
local BY_CODE = {}
for name, def in pairs(FIELDS) do BY_CODE[def.code] = name end

local SCOPE_CHANNEL = { pub = "GUILD", off = "OFFICER" }
local F, R = C.SEP_FIELD, C.SEP_REC

local function shortGuid(g)
  local s = (g or ""):gsub("^Player%-", "")
  return s
end
local function longGuid(g)
  if g == "" or g == "auto" then return g end
  if g:find("^Player%-") then return g end
  return "Player-" .. g
end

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
  return true
end

function C:FieldValue(rec, field)
  local x = rec and rec.f and rec.f[field]
  if not x then return nil end
  if x.v == "" then return nil end
  return x.v
end

-- Permissions -----------------------------------------------------------------------
function C:RankIsOfficer(rankIndex)
  return rankIndex ~= nil and rankIndex <= (self.db.settings.officerRankMax or 1)
end

-- Can the member `editorGuid` change `field` on `rec`?
function C:CanEdit(editorGuid, rec, field)
  local def = FIELDS[field]
  local g = self:Guild()
  if not def or not g or not rec then return false end
  local editor = g.members[editorGuid]
  local myGuid = UnitGUID("player")
  local editorOfficer
  if editorGuid == myGuid then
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
function C:EditField(rec, field, value)
  local def = FIELDS[field]
  local me = UnitGUID("player")
  if not def or not self:CanEdit(me, rec, field) then
    self:Print("You can't change that.")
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

-- Digest of everything in one scope, so two clients can tell if they differ.
function C:ScopeHash(scope)
  local g = self:Guild()
  if not g then return "0", 0 end
  g.hashCache = g.hashCache or {}
  if g.hashCache[scope] then return g.hashCache[scope][1], g.hashCache[scope][2] end
  local guids = {}
  for guid in pairs(g.members) do table.insert(guids, guid) end
  table.sort(guids)
  local buf, count = {}, 0
  local names = {}
  for name, def in pairs(FIELDS) do if def.scope == scope then table.insert(names, name) end end
  table.sort(names)
  for _, guid in ipairs(guids) do
    local rec = g.members[guid]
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
  self:SendDigest("pub", "q")
  if self:IAmOfficer() then self:SendDigest("off", "q") end
  if manual then self:Print("Asked guildmates running Charter for their data.") end
end

-- Send every record in a scope, packed into as few messages as possible.
function C:PushScope(scope)
  local g = self:Guild()
  if not g then return end
  local me = shortGuid(UnitGUID("player"))
  local header = table.concat({ "B", me, scope, "p" }, F)
  local body, n = header, 0
  for _, rec in pairs(g.members) do
    for field, def in pairs(FIELDS) do
      if def.scope == scope and rec.f and rec.f[field] then
        local enc = self:EncodeRecord(rec, field)
        if #body + #enc + 1 > 240 and n > 0 then
          self:Send(body, SCOPE_CHANNEL[scope])
          body, n = header, 0
        end
        body = body .. R .. enc
        n = n + 1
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
  senderRec.hasCharter = h[6] or senderRec.hasCharter or true
  senderRec.charterSeen = self.Now()

  if kind == "D" then
    local theirHash, q = h[4], h[5]
    if q == "q" then senderRec.hasCharter = h[6] or true end
    local mine = self:ScopeHash(scope)
    if theirHash == mine then return end
    if q == "q" then
      local now = GetTime()
      if not lastAnswered[sender] or now - lastAnswered[sender] > 30 then
        lastAnswered[sender] = now
        self:SendDigest(scope, "a")
      end
    end
    schedulePush(scope)

  elseif kind == "B" then
    if h[4] == "p" then lastPushSeen[scope] = GetTime() end
    local changed = 0
    for i = 2, #parts do
      local r = self.Split(parts[i], F)
      local guid, field = longGuid(r[1] or ""), BY_CODE[r[2] or ""]
      local rec = guid and g.members[guid]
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
  C_Timer.After(15, function() C:StartSync(false) end)
end)

C:On("PLAYER_ENTERING_WORLD", function()
  -- leaving an instance is a good moment to catch up
  if started then C_Timer.After(10, function() C:StartSync(false) end) end
end)
