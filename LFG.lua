-- Charter: who in the guild is in the Looking For Group tool.
-- Two sources:
--   1. Guildmates running Charter share their own listing (field "lfg").
--   2. When you browse the LFG tool, listings led by guildmates are noticed,
--      whether or not they run Charter (kept for this session only).
-- Field value: activity ~ title ~ comment ~ members (empty when not listed).
local _, C = ...

local SHARED_TTL = 3 * 3600   -- ignore a shared listing older than this
local SEEN_TTL = 30 * 60      -- forget a listing seen in search results after this

C.lfgSeen = {}                 -- [guid] = { activity, title, comment, members, t }

local function clean(s)
  if s == nil or C.IsSecret(s) then return "" end
  return (C.Clean(s, 80):gsub("~", "-"))
end

local function activityName(info)
  local ids = info.activityIDs or (info.activityID and { info.activityID }) or {}
  local id = ids[1]
  if not id or not C_LFGList.GetActivityInfoTable then return "" end
  local ok, act = pcall(C_LFGList.GetActivityInfoTable, id)
  if ok and act and act.fullName and not C.IsSecret(act.fullName) then return act.fullName end
  return ""
end

-- This character's own listing, encoded; "" when not listed.
function C:ReadMyListing()
  if not C_LFGList or not C_LFGList.GetActiveEntryInfo then return nil end
  local ok, info = pcall(C_LFGList.GetActiveEntryInfo)
  if not ok then return nil end
  if not info then return "" end
  local members = GetNumGroupMembers and GetNumGroupMembers() or 0
  if members == 0 then members = 1 end
  return table.concat({ clean(activityName(info)), clean(info.name), clean(info.comment), tostring(members) }, "~")
end

local function decode(v)
  local a, b, c, d = tostring(v):match("^(.-)~(.-)~(.-)~(.-)$")
  if not a then return nil end
  return { activity = a, title = b, comment = c, members = tonumber(d) }
end

-- Current LFG status of one character, or nil.
function C:LFGStatus(rec)
  if not rec then return nil end
  local x = rec.f and rec.f.lfg
  if x and x.v ~= "" and rec.online and (self.Now() - (x.t or 0)) < SHARED_TTL then
    local s = decode(x.v)
    if s then s.source = "charter"; return s end
  end
  local seen = self.lfgSeen[rec.guid]
  if seen and GetTime() - seen.t < SEEN_TTL then return seen end
  return nil
end

-- Any character of this player in LFG.
function C:PlayerLFG(rec)
  for _, c in ipairs(self:PlayerChars(rec)) do
    local s = self:LFGStatus(c)
    if s then return s, c end
  end
  return nil
end

function C:LFGCount()
  local g = self:Guild()
  local n = 0
  if not g then return 0 end
  for _, rec in pairs(g.members) do
    if self:LFGStatus(rec) then n = n + 1 end
  end
  return n
end

function C.LFGText(s)
  if not s then return "" end
  local t = s.activity ~= "" and s.activity or "Looking for group"
  if s.title and s.title ~= "" then t = t .. ": " .. s.title end
  if s.members and s.members > 1 then t = t .. " (" .. s.members .. " in group)" end
  return t
end

-- 1. Share our own listing ---------------------------------------------------------
local pending = false
local function updateMine()
  pending = false
  local g = C:Guild()
  local me = g and g.baselined and g.members[UnitGUID("player") or ""]
  if not me then return end
  local value = C:ReadMyListing()
  if value == nil then return end
  if (me.f and me.f.lfg and me.f.lfg.v or "") ~= value then
    C:EditField(me, "lfg", value, true)
  end
end
local function schedule()
  if pending then return end
  pending = true
  C_Timer.After(3, updateMine)
end
C:Listen("READY", schedule)
C:On("LFG_LIST_ACTIVE_ENTRY_UPDATE", schedule)
C:On("GROUP_ROSTER_UPDATE", schedule)

-- 2. Notice guildmates in search results --------------------------------------------
C:On("LFG_LIST_SEARCH_RESULTS_RECEIVED", function()
  if not C_LFGList or not C_LFGList.GetSearchResults then return end
  local ok, a, b = pcall(C_LFGList.GetSearchResults)
  if not ok then return end
  local results = type(a) == "table" and a or b
  if type(results) ~= "table" then return end
  local found = 0
  for _, id in ipairs(results) do
    local ok2, info = pcall(C_LFGList.GetSearchResultInfo, id)
    if ok2 and info and info.leaderName and not C.IsSecret(info.leaderName) then
      local rec = C:FindByName(info.leaderName)
      if rec then
        C.lfgSeen[rec.guid] = {
          activity = clean(activityName(info)), title = clean(info.name), comment = clean(info.comment),
          members = info.numMembers, t = GetTime(), source = "search",
        }
        found = found + 1
      end
    end
  end
  if found > 0 then C:Fire("LFG_UPDATED") end
end)
