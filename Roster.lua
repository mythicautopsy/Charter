-- Charter: roster scanning, change detection and the officer change log.
local _, C = ...

local REQUEST_INTERVAL = 60   -- seconds between background roster requests
local DEBOUNCE = 1.5          -- wait after GUILD_ROSTER_UPDATE before scanning
local MISSING_SCANS = 2       -- full scans that must agree before logging a departure

-- Requests -----------------------------------------------------------------------
function C:RequestRoster(force)
  if not IsInGuild() then return end
  local now = GetTime()
  if not force and self.lastRequest and now - self.lastRequest < 10 then return end
  self.lastRequest = now
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
  if QueryGuildEventLog then QueryGuildEventLog() end
end

local scanPending = false
local function scheduleScan()
  if scanPending then return end
  scanPending = true
  C_Timer.After(DEBOUNCE, function()
    scanPending = false
    C:ScanRoster()
  end)
end

C:On("GUILD_ROSTER_UPDATE", scheduleScan)
C:On("PLAYER_GUILD_UPDATE", scheduleScan)
C:On("GUILD_EVENT_LOG_UPDATE", function() C:ReadEventLog() end)

C:Listen("LOGIN", function()
  C_Timer.After(5, function() C:RequestRoster(true) end)
  C_Timer.NewTicker(REQUEST_INTERVAL, function() C:RequestRoster(false) end)
end)

-- Log ------------------------------------------------------------------------------
function C:AddLog(g, kind, rec, text, by)
  local entry = {
    t = self.Now(),
    kind = kind,
    guid = rec and rec.guid,
    name = rec and rec.name,
    class = rec and rec.class,
    text = text,
    by = by,
  }
  table.insert(g.log, entry)
  while #g.log > self.LOG_CAP do table.remove(g.log, 1) end
  self:Fire("LOG_ADDED", entry)
end

-- Event log (the server's short guild history) ---------------------------------------
-- Entries come back as "how long ago"; turn them into rough timestamps.
local function eventTime(year, month, day, hour)
  local ago = ((year or 0) * 365 + (month or 0) * 30 + (day or 0)) * 86400 + (hour or 0) * 3600
  return C.Now() - ago
end

function C:ReadEventLog()
  local g = self:Guild()
  if not g or not GetNumGuildEvents then return end
  local n = GetNumGuildEvents()
  if not n or self.IsSecret(n) or n == 0 then return end
  local events = {}
  for i = 1, n do
    local kind, p1, p2, rank, year, month, day, hour = GetGuildEventInfo(i)
    if kind and not self.IsSecret(kind) and not self.IsSecret(p1 or "") then
      table.insert(events, {
        kind = kind,
        p1 = p1 and self.NameKey(p1),
        p1Name = p1 and self.DisplayName(p1),
        p2 = p2 and self.NameKey(p2),
        rank = rank,
        t = eventTime(year, month, day, hour),
      })
    end
  end
  self.events = events
  self:BackfillJoins(g)
end

-- Most recent server event of one of `kinds` that involves `nameKey`.
-- For invite/promote/demote/remove the target is p2 and the actor p1;
-- for join/quit the player is p1.
function C:FindEvent(nameKey, kinds, since)
  if not self.events then return nil end
  local best
  for _, e in ipairs(self.events) do
    if kinds[e.kind] and (not since or e.t >= since) then
      local target = (e.kind == "join" or e.kind == "quit") and e.p1 or e.p2
      if target == nameKey and (not best or e.t > best.t) then best = e end
    end
  end
  return best
end

local JOIN_KINDS = { join = true, invite = true }

function C:BackfillJoins(g)
  local changed = false
  for _, rec in pairs(g.members) do
    if not (rec.f and rec.f.joined) then
      local e = self:FindEvent(self.NameKey(rec.name), JOIN_KINDS)
      if e then
        local inviter = (e.kind == "invite") and e.p1Name or nil
        self:SetField(rec, "joined", e.t, e.t, "auto")
        rec.invitedBy = rec.invitedBy or inviter
        changed = true
      end
    end
  end
  if changed then self:Fire("ROSTER_UPDATED") end
end

-- Scan ---------------------------------------------------------------------------
local function lastOnlineTs(i, isOnline)
  if isOnline then return C.Now() end
  if not GetGuildRosterLastOnline then return nil end
  local y, m, d, h = GetGuildRosterLastOnline(i)
  if y == nil or C.IsSecret(y) then return nil end
  return C.Now() - (((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 86400 + (h or 0) * 3600)
end

local function newRecord(e, now)
  return {
    guid = e.guid,
    name = e.name,
    class = e.class,
    level = e.level,
    rankIndex = e.rankIndex,
    rankName = e.rankName,
    zone = e.zone,
    online = e.online,
    lastOnline = e.lastOnline,
    firstSeen = now,
    missing = 0,
    rankHistory = {},
    f = {},
  }
end

-- Read the whole roster. Returns nil if any row is missing or restricted, so a
-- partial answer from the server can never be mistaken for people leaving.
function C:ReadRoster()
  local total = GetNumGuildMembers()
  if not total or self.IsSecret(total) or total == 0 then return nil end
  local rows = {}
  for i = 1, total do
    local name, rankName, rankIndex, level, _, zone, _, _, isOnline, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if not name or not guid or self.IsSecret(name) or self.IsSecret(guid)
      or rankIndex == nil or self.IsSecret(rankIndex) or level == nil or self.IsSecret(level) then
      return nil
    end
    if self.IsSecret(zone) then zone = nil end
    if self.IsSecret(isOnline) then isOnline = false end
    if self.IsSecret(class) then class = nil end
    if self.IsSecret(rankName) then rankName = nil end
    rows[#rows + 1] = {
      name = name,
      guid = guid,
      rankIndex = rankIndex,
      rankName = rankName,
      level = level,
      zone = zone,
      online = isOnline and true or false,
      class = class,
      lastOnline = lastOnlineTs(i, isOnline),
    }
  end
  return rows
end

local RANK_KINDS = { promote = true, demote = true }
local LEAVE_KINDS = { remove = true, quit = true }

function C:ScanRoster()
  if not self.db then return end
  local g = self:Guild()
  if not g then return end
  local rows = self:ReadRoster()
  if not rows then
    self:Debug("Roster scan skipped: the client returned incomplete data.")
    return
  end

  local now = self.Now()
  local baseline = g.baselined
  local milestone = self.db.settings.milestoneLevel
  local inactive = self.db.settings.inactiveDays * 86400
  local seen = {}
  local myGuid = UnitGUID("player")

  for _, e in ipairs(rows) do
    seen[e.guid] = true
    local rec = g.members[e.guid]
    if not rec then
      local old = g.former[e.guid]
      if old then
        rec = old
        g.former[e.guid] = nil
        rec.leftAt = nil
        rec.leftHow = nil
        rec.missing = 0
        if baseline then
          local banned = g.bans and g.bans[e.guid]
          self:AddLog(g, "rejoin", rec, "rejoined the guild" .. (banned and " (on the ban list)" or ""))
        end
      else
        rec = newRecord(e, now)
        if baseline then
          self:SetField(rec, "joined", now, now, "auto")
          local ev = self:FindEvent(self.NameKey(e.name), JOIN_KINDS, now - 86400)
          rec.invitedBy = ev and ev.kind == "invite" and ev.p1Name or nil
          self:AddLog(g, "join", rec, "joined" .. (rec.invitedBy and (", invited by " .. rec.invitedBy) or ""))
        end
      end
      g.members[e.guid] = rec
    else
      if e.name ~= rec.name then
        self:AddLog(g, "rename", rec, "is now " .. self.DisplayName(e.name) .. " (was " .. self.DisplayName(rec.name) .. ")")
      end
      if e.rankIndex ~= rec.rankIndex and rec.rankIndex ~= nil then
        local promoted = e.rankIndex < rec.rankIndex
        local ev = self:FindEvent(self.NameKey(e.name), RANK_KINDS, now - 2 * 86400)
        local by = ev and ev.p1Name or nil
        table.insert(rec.rankHistory, {
          t = now, from = rec.rankName, to = e.rankName, fromIndex = rec.rankIndex, toIndex = e.rankIndex, by = by,
        })
        if baseline then
          self:AddLog(g, promoted and "promote" or "demote", rec,
            (rec.rankName or "?") .. " -> " .. (e.rankName or "?"), by)
        end
      end
      if baseline and milestone and rec.level and rec.level < milestone and e.level >= milestone then
        self:AddLog(g, "level", rec, "reached level " .. milestone)
      end
      if baseline and e.online and not rec.online and rec.lastOnline and (now - rec.lastOnline) >= inactive then
        self:AddLog(g, "return", rec, "back after " .. math.floor((now - rec.lastOnline) / 86400) .. " days offline")
      end
    end

    rec.name = e.name
    rec.class = e.class or rec.class
    rec.level = e.level
    rec.rankIndex = e.rankIndex
    rec.rankName = e.rankName or rec.rankName
    rec.zone = e.zone
    rec.online = e.online
    if e.lastOnline then rec.lastOnline = e.lastOnline end
    rec.missing = 0

    if myGuid and e.guid == myGuid then
      self.db.myChars[e.guid] = {
        name = e.name, guildKey = self:GuildKey(), class = e.class, level = e.level, seen = now,
      }
    end
  end

  -- Departures: only after several complete scans agree someone is gone.
  for guid, rec in pairs(g.members) do
    if not seen[guid] then
      rec.missing = (rec.missing or 0) + 1
      if rec.missing >= MISSING_SCANS then
        g.members[guid] = nil
        rec.leftAt = now
        rec.online = false
        local ev = self:FindEvent(self.NameKey(rec.name), LEAVE_KINDS, now - 2 * 86400)
        if ev and ev.kind == "remove" then
          rec.leftHow = "removed"
          self:AddLog(g, "leave", rec, "was removed from the guild", ev.p1Name)
        else
          rec.leftHow = "left"
          self:AddLog(g, "leave", rec, "left the guild")
        end
        g.former[guid] = rec
      end
    end
  end

  g.lastScan = now
  g.memberCount = #rows
  g.hashCache = nil
  if not baseline then
    g.baselined = true
    self:BackfillJoins(g)
    self:Print("Saved your guild's roster (" .. #rows .. " members). Changes from now on go into the log.")
  end
  self:Fire("ROSTER_UPDATED")
end

-- Lookups --------------------------------------------------------------------------
function C:FindByName(name)
  local g = self:Guild()
  if not g or not name then return nil end
  local key = self.NameKey(name)
  for _, rec in pairs(g.members) do
    if self.NameKey(rec.name) == key then return rec end
  end
  return nil
end

function C:MainOf(rec)
  local g = self:Guild()
  local m = rec and rec.f and rec.f.main and rec.f.main.v
  if m and m ~= "" and g and g.members[m] then return g.members[m] end
  return nil
end

-- All members whose main is `rec`.
function C:AltsOf(rec)
  local g = self:Guild()
  local out = {}
  if not g or not rec then return out end
  for _, other in pairs(g.members) do
    if other ~= rec and other.f and other.f.main and other.f.main.v == rec.guid then
      table.insert(out, other)
    end
  end
  table.sort(out, function(a, b) return (a.level or 0) > (b.level or 0) end)
  return out
end

function C:IsMain(rec)
  return not self:MainOf(rec)
end

-- Characters on this WoW account that are in the current guild.
function C:MyCharacters()
  local g = self:Guild()
  local out = {}
  if not g then return out end
  for guid in pairs(self.db.myChars) do
    if g.members[guid] then table.insert(out, g.members[guid]) end
  end
  return out
end

function C:IsMine(rec)
  return rec and self.db.myChars[rec.guid] ~= nil and true or false
end
