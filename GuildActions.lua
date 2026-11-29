-- Charter: guild actions (invite, promote, demote, remove), message of the day,
-- guild information, and opening Charter in place of the game's guild window.
-- The game still checks your rank permissions for every action.
local _, C = ...

BINDING_HEADER_CHARTER = "Charter"
BINDING_NAME_CHARTER_TOGGLE = "Open or close Charter"

function Charter_Toggle()
  C:ToggleWindow()
end

-- Find a game function under its modern or classic name.
local function api(modern, classic)
  if C_GuildInfo and modern and C_GuildInfo[modern] then return C_GuildInfo[modern] end
  if classic and _G[classic] then return _G[classic] end
  return nil
end

local ACTIONS = {
  invite  = { fn = function() return api("Invite", "GuildInvite") end,     can = "CanGuildInvite",  done = "Invited %s to the guild." },
  promote = { fn = function() return api("Promote", "GuildPromote") end,   can = "CanGuildPromote", done = "Promoted %s." },
  demote  = { fn = function() return api("Demote", "GuildDemote") end,     can = "CanGuildDemote",  done = "Demoted %s." },
  remove  = { fn = function() return api("Uninvite", "GuildUninvite") end, can = "CanGuildRemove",  done = "Removed %s from the guild." },
}

-- Does the game let you do this at all (rank permission and function present)?
function C:CanGuildAction(kind)
  local a = ACTIONS[kind]
  if not a or not a.fn() then return false end
  local check = api(a.can, a.can)
  if not check then return self:IAmOfficer() end
  local ok, res = pcall(check)
  return ok and res and not self.IsSecret(res) and true or false
end

function C:GuildAction(kind, name)
  local a = ACTIONS[kind]
  local fn = a and a.fn()
  if not fn or not name or name == "" then
    self:Print("This client doesn't offer that action.")
    return false
  end
  local ok, err = pcall(fn, name)
  if not ok then
    self:Print("The game didn't allow that: " .. tostring(err))
    return false
  end
  self:Print(string.format(a.done, self.DisplayName(name)))
  C_Timer.After(1, function() C:RequestRoster(true) end)
  return true
end

StaticPopupDialogs["CHARTER_REMOVE_MEMBER"] = {
  text = "Remove %s from the guild?",
  button1 = REMOVE or "Remove",
  button2 = CANCEL,
  OnAccept = function(_, name) C:GuildAction("remove", name) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

function C:ConfirmRemove(rec)
  StaticPopup_Show("CHARTER_REMOVE_MEMBER", self.DisplayName(rec.name), nil, rec.name)
end

-- Message of the day and guild information ----------------------------------------------
function C:GetMOTD()
  local fn = api("GetMOTD", "GetGuildRosterMOTD")
  if not fn then return "" end
  local ok, text = pcall(fn)
  if not ok or not text or self.IsSecret(text) then return "" end
  return text
end

function C:CanEditMOTD()
  local fn = api("CanEditMOTD", "CanEditMOTD")
  if not fn then return false end
  local ok, res = pcall(fn)
  return ok and res and not self.IsSecret(res) and true or false
end

function C:SetMOTD(text)
  local fn = api("SetMOTD", "GuildSetMOTD")
  if not fn then
    self:Print("This client doesn't let addons set the message of the day.")
    return
  end
  local ok, err = pcall(fn, self.Clean(text, 255))
  if not ok then self:Print("The game didn't allow that: " .. tostring(err)) end
end

function C:GetGuildInfoText()
  local fn = api("GetGuildInfoText", "GetGuildInfoText")
  if not fn then return "" end
  local ok, text = pcall(fn)
  if not ok or not text or self.IsSecret(text) then return "" end
  return text
end

function C:CanEditGuildInfo()
  local fn = api("CanEditGuildInfo", "CanEditGuildInfo")
  if not fn then return false end
  local ok, res = pcall(fn)
  return ok and res and not self.IsSecret(res) and true or false
end

function C:SetGuildInfoText(text)
  local fn = api("SetGuildInfoText", "SetGuildInfoText")
  if not fn then
    self:Print("This client doesn't let addons change the guild information.")
    return
  end
  local ok, err = pcall(fn, text or "")
  if not ok then
    self:Print("The game didn't allow that: " .. tostring(err))
    return
  end
  C_Timer.After(1, function()
    if C:GetGuildInfoText() ~= (text or "") then
      C:Print("The guild information didn't change. WoW Forever may not let addons edit it; use the game's guild window.")
    end
  end)
end

C:On("GUILD_MOTD", function() C:Fire("GUILD_TEXT_UPDATED") end)

-- Charter in place of the game's guild window --------------------------------------------
function C:ShowWindow()
  local w = self:BuildWindow()
  if not w:IsShown() then self:ToggleWindow() end
end

-- Open the game's own guild window, bypassing the replacement.
function C:OpenGameGuildWindow()
  self.allowGameGuild = true
  if ToggleGuildFrame then
    pcall(ToggleGuildFrame)
  elseif ToggleFriendsFrame then
    pcall(ToggleFriendsFrame, 3)
  end
  self.allowGameGuild = false
end

local function closeGameGuildWindow()
  if _G.CommunitiesFrame and _G.CommunitiesFrame:IsShown() then
    HideUIPanel(_G.CommunitiesFrame)
  end
  if _G.GuildFrame and _G.GuildFrame:IsVisible() and _G.FriendsFrame and _G.FriendsFrame:IsShown() then
    HideUIPanel(_G.FriendsFrame)
  end
end

local function onGameToggle()
  if not C.db or not C.db.settings.replaceGuild or C.allowGameGuild then return end
  -- in combat, leave the game's window alone to avoid blocked-action errors
  if InCombatLockdown() then return end
  local charterWasOpen = _G.CharterFrame and _G.CharterFrame:IsShown()
  C_Timer.After(0, function()
    if InCombatLockdown() then return end
    closeGameGuildWindow()
    if charterWasOpen then
      _G.CharterFrame:Hide()
    else
      C:ShowWindow()
    end
  end)
end

C:Listen("LOGIN", function()
  if ToggleGuildFrame then hooksecurefunc("ToggleGuildFrame", onGameToggle) end
end)

-- Report for /charter probe.
function C:GuildActionsReport()
  local out = {}
  for _, kind in ipairs({ "invite", "promote", "demote", "remove" }) do
    out[#out + 1] = kind .. "=" .. tostring(ACTIONS[kind].fn() ~= nil) .. "/can:" .. tostring(self:CanGuildAction(kind))
  end
  out[#out + 1] = "MOTD set=" .. tostring(api("SetMOTD", "GuildSetMOTD") ~= nil) .. "/can:" .. tostring(self:CanEditMOTD())
  out[#out + 1] = "info set=" .. tostring(api("SetGuildInfoText", "SetGuildInfoText") ~= nil) .. "/can:" .. tostring(self:CanEditGuildInfo())
  out[#out + 1] = "ToggleGuildFrame=" .. tostring(ToggleGuildFrame ~= nil)
  out[#out + 1] = "send chat=" .. tostring((C_ChatInfo and C_ChatInfo.SendChatMessage) ~= nil or SendChatMessage ~= nil)
  return table.concat(out, " | ")
end
