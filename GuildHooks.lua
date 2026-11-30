-- Charter: additions to the game's own guild window.
--   * extra lines in the tooltip when you hover a member
--   * Charter entries in the member right-click menu
--   * a Charter button on the guild window
-- Forever may use the modern Guild & Communities window or the classic Guild
-- tab under Social, so both are handled. Nothing here changes how the game's
-- window works; Charter only adds to its tooltips and menus.
local _, C = ...

local GOLD = "|cffe0b252"
local MUTED = "|cff8d93a0"

-- Tooltip lines ----------------------------------------------------------------------
function C:AddTooltipLines(tt, rec)
  if not rec then return end
  local officer = self:IAmOfficer()
  tt:AddLine(" ")
  tt:AddLine(GOLD .. "Charter|r")
  local main = self:MainOf(rec)
  if main then
    tt:AddLine("Alt of |c" .. self.ClassHex(main.class) .. self.DisplayName(main.name) .. "|r", 1, 1, 1)
  else
    local alts = self:AltsOf(rec)
    if #alts > 0 then
      local names = {}
      for i = 1, math.min(4, #alts) do names[i] = self.DisplayName(alts[i].name) end
      local more = #alts > 4 and (" +" .. (#alts - 4)) or ""
      tt:AddLine("Alts: " .. table.concat(names, ", ") .. more, 1, 1, 1, true)
    elseif officer then
      local sug = self:SuggestMain(rec)
      if sug then tt:AddLine(MUTED .. "Public note suggests: alt of " .. self.DisplayName(sug.name) .. "|r", 1, 1, 1, true) end
    end
  end
  local joined = self:JoinInfo(rec)
  local last = rec.rankHistory and rec.rankHistory[#rec.rankHistory]
  local line = joined and ("Joined " .. self:JoinText(rec):gsub("^Before", "before")) or nil
  if last then
    line = (line and (line .. " · ") or "") .. (last.to or "?") .. " since " .. self.Date(last.t)
  end
  if line then tt:AddLine(line, 0.8, 0.8, 0.8) end

  local owner = self:PlayerOf(rec)
  local d, r, p = self:FieldValue(owner, "discord"), self:FieldValue(owner, "role"), self:FieldValue(owner, "plays")
  local prof = {}
  if d then prof[#prof + 1] = "Discord " .. d end
  if r then prof[#prof + 1] = r end
  if p then prof[#prof + 1] = p end
  if #prof > 0 then tt:AddLine(table.concat(prof, " · "), 0.8, 0.8, 0.8, true) end
  local profs = self:ProfessionText(rec)
  if profs ~= "" then tt:AddLine(profs, 0.8, 0.8, 0.8, true) end

  local lfg, lfgChar = self:PlayerLFG(rec)
  if lfg then
    local who = (lfgChar and lfgChar ~= rec) and (" (on " .. self.DisplayName(lfgChar.name) .. ")") or ""
    tt:AddLine("In LFG" .. who .. ": " .. self.LFGText(lfg), 0.44, 0.66, 1, true)
  end

  local gnote = self:FieldValue(rec, "gnote")
  if gnote then tt:AddLine("Guild note: " .. gnote, 1, 1, 1, true) end
  if officer then
    local onote = self:FieldValue(rec, "onote")
    if onote then tt:AddLine("Officer note: " .. onote, 1, 0.82, 0.5, true) end
  end
  local mine = self:PrivateNote(rec)
  if mine then tt:AddLine("Your note: " .. mine, 0.6, 0.85, 0.6, true) end
end

-- Find a member from what the game hands us.
function C:ResolveMember(guid, name)
  local g = self:Guild()
  if not g then return nil end
  if guid and not self.IsSecret(guid) and g.members[guid] then return g.members[guid] end
  if name and not self.IsSecret(name) then return self:FindByName(name) end
  return nil
end

local function showFor(owner, rec)
  if not rec then return end
  if not GameTooltip:IsOwned(owner) then
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r")
  end
  C:AddTooltipLines(GameTooltip, rec)
  GameTooltip:Show()
end

-- Charter button on a guild window --------------------------------------------------
local function addButton(parent, point, rel, relPoint, x, y)
  if not parent or parent.charterButton then return end
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(72, 20)
  b:SetText("Charter")
  b:SetPoint(point, rel or parent, relPoint or point, x, y)
  b:SetScript("OnClick", function() C:ToggleWindow() end)
  parent.charterButton = b
end

-- Modern Guild & Communities window ---------------------------------------------------
local function modernEnter(frame)
  local info = frame.GetMemberInfo and frame:GetMemberInfo()
  if not info then return end
  showFor(frame, C:ResolveMember(info.guid, info.name))
end

function C:HookCommunities()
  if self.communitiesHooked then return true end
  local cf = _G.CommunitiesFrame
  local list = cf and cf.MemberList
  local box = list and list.ScrollBox
  if not box or not ScrollUtil or not ScrollUtil.AddAcquiredFrameCallback then return false end
  self.communitiesHooked = true
  ScrollUtil.AddAcquiredFrameCallback(box, function(_, frame)
    if frame.charterHooked then return end
    frame.charterHooked = true
    frame:HookScript("OnEnter", modernEnter)
  end, self, true)
  addButton(cf, "TOPRIGHT", cf, "TOPRIGHT", -70, -1)
  self:Debug("Hooked the Guild & Communities window.")
  return true
end

-- Classic Guild tab -------------------------------------------------------------------
local function classicEnter(button)
  local idx = button.guildIndex
  if not idx then return end
  local name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(idx)
  showFor(button, C:ResolveMember(guid, name))
end
local function classicLeave(button)
  if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

function C:HookClassicGuild()
  if not _G.GuildFrameButton1 and not _G.GuildFrameGuildStatusButton1 then return false end
  local n = 0
  for _, prefix in ipairs({ "GuildFrameButton", "GuildFrameGuildStatusButton" }) do
    for i = 1, 40 do
      local b = _G[prefix .. i]
      if b and not b.charterHooked then
        b.charterHooked = true
        b:HookScript("OnEnter", classicEnter)
        b:HookScript("OnLeave", classicLeave)
        n = n + 1
      end
    end
  end
  if _G.GuildFrame then addButton(_G.GuildFrame, "TOPRIGHT", _G.GuildFrame, "TOPRIGHT", -40, -44) end
  if n > 0 then self:Debug("Hooked the classic Guild tab (" .. n .. " rows).") end
  return n > 0
end

function C:HookGuildWindows()
  self:HookCommunities()
  self:HookClassicGuild()
end

-- Right-click menus ------------------------------------------------------------------
local MENU_TAGS = { "MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_GUILD", "MENU_UNIT_GUILD_OFFLINE" }

local function menuMember(owner, contextData)
  local guid, name
  if contextData then
    guid = contextData.guid or (contextData.clubMemberInfo and contextData.clubMemberInfo.guid)
    name = contextData.name or (contextData.clubMemberInfo and contextData.clubMemberInfo.name)
  end
  if not guid and owner and owner.GetMemberInfo then
    local info = owner:GetMemberInfo()
    if info then guid, name = info.guid, info.name end
  end
  return C:ResolveMember(guid, name)
end

function C:HookMenus()
  if self.menusHooked or not Menu or not Menu.ModifyMenu then return false end
  self.menusHooked = true
  for _, tag in ipairs(MENU_TAGS) do
    Menu.ModifyMenu(tag, function(owner, root, contextData)
      local rec = menuMember(owner, contextData)
      if not rec then return end
      root:CreateDivider()
      root:CreateTitle("Charter")
      root:CreateButton("Open in Charter", function() C:OpenMember(rec) end)
      root:CreateButton("My private note...", function() C:PromptPrivateNote(rec) end)
      root:CreateButton("Copy character name", function() C:CopyName(rec.name) end)
      if C:IAmOfficer() then
        root:CreateButton("Guild & officer notes...", function() C:PromptNotes(rec) end)
        root:CreateButton("Set main...", function() C:PromptSetMain(rec) end)
      end
    end)
  end
  return true
end

-- When to hook -----------------------------------------------------------------------
C:On("ADDON_LOADED", function(_, name)
  if name == "Blizzard_Communities" or name == "Blizzard_GuildUI" then
    C_Timer.After(0, function() C:HookGuildWindows() end)
  end
end)

C:Listen("LOGIN", function()
  C:HookMenus()
  C:HookGuildWindows()
  if _G.FriendsFrame then
    _G.FriendsFrame:HookScript("OnShow", function() C:HookGuildWindows() end)
  end
  if _G.GuildFrame then
    _G.GuildFrame:HookScript("OnShow", function() C:HookGuildWindows() end)
  end
end)

-- Which guild window does this client have? (for /charter probe)
function C:GuildWindowReport()
  local parts = {}
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
  parts[#parts + 1] = "CommunitiesFrame=" .. tostring(_G.CommunitiesFrame ~= nil)
    .. (loaded and (" (Blizzard_Communities loaded=" .. tostring(loaded("Blizzard_Communities")) .. ")") or "")
  parts[#parts + 1] = "classic GuildFrameButton1=" .. tostring(_G.GuildFrameButton1 ~= nil)
  parts[#parts + 1] = "GuildFrame=" .. tostring(_G.GuildFrame ~= nil)
  parts[#parts + 1] = "Menu.ModifyMenu=" .. tostring(Menu ~= nil and Menu.ModifyMenu ~= nil)
  parts[#parts + 1] = "hooked: communities=" .. tostring(self.communitiesHooked or false)
    .. " classic=" .. tostring(_G.GuildFrameButton1 and _G.GuildFrameButton1.charterHooked or false)
    .. " menus=" .. tostring(self.menusHooked or false)
  return table.concat(parts, " | ")
end
