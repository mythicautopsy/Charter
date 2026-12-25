-- Charter: /charter probe
-- Reports what guild data this client actually gives addons, and saves the
-- report to CharterDB.probe so it can be copied out of SavedVariables.
local _, C = ...

local function show(v)
  if v == nil then return "nil" end
  if C.IsSecret(v) then return "<secret>" end
  return tostring(v)
end

function C:RunProbe()
  local out = {}
  local function add(line) table.insert(out, line) end

  local _, build, _, iface = GetBuildInfo()
  add("Client: interface " .. show(iface) .. ", build " .. show(build) .. ", project " .. show(WOW_PROJECT_ID))
  add("issecretvalue present: " .. tostring(_G.issecretvalue ~= nil))
  add("In guild: " .. show(IsInGuild()))
  if not IsInGuild() then
    add("Not in a guild; nothing more to test.")
  else
    local gName, gRank, gRankIndex, gRealm = GetGuildInfo("player")
    add("Guild: " .. show(gName) .. " | your rank: " .. show(gRank) .. " (" .. show(gRankIndex) .. ") | realm: " .. show(gRealm))
    add("Player: UnitName=" .. show(UnitName("player")) .. " | GUID=" .. show(UnitGUID("player"))
      .. " | realm=" .. show(GetNormalizedRealmName and GetNormalizedRealmName()))
    add("Officer: IsGuildOfficer=" .. show(C_GuildInfo and C_GuildInfo.IsGuildOfficer and C_GuildInfo.IsGuildOfficer())
      .. " | CanViewOfficerNote=" .. show(CanViewOfficerNote and CanViewOfficerNote())
      .. " | CanEditOfficerNote=" .. show(CanEditOfficerNote and CanEditOfficerNote()))

    local total, online = GetNumGuildMembers()
    add("GetNumGuildMembers: total=" .. show(total) .. " online=" .. show(online))
    local complete, secretRows, nilRows = 0, 0, 0
    if total and not C.IsSecret(total) then
      for i = 1, total do
        local name, _, rankIndex, level, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if name == nil or guid == nil then
          nilRows = nilRows + 1
        elseif C.IsSecret(name) or C.IsSecret(guid) or C.IsSecret(rankIndex) or C.IsSecret(level) then
          secretRows = secretRows + 1
        else
          complete = complete + 1
        end
      end
      add("Roster rows: complete=" .. complete .. " secret=" .. secretRows .. " missing=" .. nilRows)
      for i = 1, math.min(3, total) do
        local name, rankName, rankIndex, level, classDisplay, zone, note, onote, isOnline, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        local y, m, d, h = GetGuildRosterLastOnline(i)
        add(string.format("Row %d: name=%s | display=%s | rank=%s(%s) | level=%s | class=%s/%s | zone=%s | online=%s | guid=%s | lastOnline=%s/%s/%s/%s | note=%s | officerNote=%s",
          i, show(name), C.DisplayName(name), show(rankName), show(rankIndex), show(level), show(classDisplay), show(class),
          show(zone), show(isOnline), show(guid), show(y), show(m), show(d), show(h), show(note), show(onote)))
      end
    end

    local nEvents = GetNumGuildEvents and GetNumGuildEvents()
    add("Guild event log entries: " .. show(nEvents) .. (GetNumGuildEvents and "" or " (API missing)"))
    if nEvents and not C.IsSecret(nEvents) then
      for i = 1, math.min(3, nEvents) do
        local kind, p1, p2, rank, y, m, d, h = GetGuildEventInfo(i)
        add(string.format("Event %d: %s | %s | %s | rank %s | %s y %s m %s d %s h ago",
          i, show(kind), show(p1), show(p2), show(rank), show(y), show(m), show(d), show(h)))
      end
    end

    local registered = C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered
      and C_ChatInfo.IsAddonMessagePrefixRegistered(C.PREFIX)
    add("Addon prefix registered: " .. show(registered))
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, C.PREFIX, "Sprobe", "GUILD")
    add("Test send to GUILD: ok=" .. tostring(ok) .. " result=" .. show(res))
    local inInstance, instanceType = IsInInstance()
    add("In instance: " .. show(inInstance) .. " (" .. show(instanceType) .. ")")
  end

  -- 0.2.0 checks
  add("Guild window: " .. self:GuildWindowReport())
  add("Guild actions: " .. self:GuildActionsReport())
  local okPM, pmReport = pcall(self.ProfessionMasterReport, self)
  add("Profession Master: " .. tostring(pmReport) .. (okPM and "" or " (error)"))
  add("Raid tools: InviteUnit=" .. tostring((C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit) ~= nil)
    .. " ConvertToRaid=" .. tostring((C_PartyInfo and C_PartyInfo.ConvertToRaid or ConvertToRaid) ~= nil)
    .. " SetRaidSubgroup=" .. tostring(SetRaidSubgroup ~= nil) .. " SwapRaidSubgroup=" .. tostring(SwapRaidSubgroup ~= nil))
  add("Screenshot API: " .. tostring(type(Screenshot) == "function") .. " | Screenshots: " .. tostring(GetCVar and GetCVar("screenshotFormat")))
  add("Professions API: GetProfessions=" .. tostring(GetProfessions ~= nil)
    .. " GetSkillLineInfo=" .. tostring(GetSkillLineInfo ~= nil))
  local okProf, prof = pcall(self.ReadMyProfessions, self)
  add("My professions read: " .. (okProf and show(prof) or ("error " .. tostring(prof))))
  local lfgApi = {}
  for _, fn in ipairs({ "GetActiveEntryInfo", "GetSearchResults", "GetSearchResultInfo", "GetActivityInfoTable", "Search" }) do
    lfgApi[#lfgApi + 1] = fn .. "=" .. tostring(C_LFGList ~= nil and C_LFGList[fn] ~= nil)
  end
  add("LFG API: C_LFGList=" .. tostring(C_LFGList ~= nil) .. " " .. table.concat(lfgApi, " "))
  local okL, listing = pcall(self.ReadMyListing, self)
  add("My LFG listing: " .. (okL and show(listing) or ("error " .. tostring(listing))))
  local seen = 0
  for _ in pairs(self.lfgSeen or {}) do seen = seen + 1 end
  add("Guildmates noticed in LFG search results this session: " .. seen)

  self.db.probe = { t = self.Now(), version = self.VERSION, lines = out }
  self:Print("Probe report (also saved to SavedVariables/Charter.lua under 'probe'):")
  for _, line in ipairs(out) do
    DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
  end
  -- refresh the event log for next time
  if QueryGuildEventLog then QueryGuildEventLog() end
end
