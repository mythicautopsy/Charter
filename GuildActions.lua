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
  invite  = { fn = function() return api("Invite", "GuildInvite") end,     can = "CanGuildInvite" },
  promote = { fn = function() return api("Promote", "GuildPromote") end,   can = "CanGuildPromote" },
  demote  = { fn = function() return api("Demote", "GuildDemote") end,     can = "CanGuildDemote" },
  remove  = { fn = function() return api("Uninvite", "GuildUninvite") end, can = "CanGuildRemove" },
}

-- Does your rank allow this? (Used to show or hide the buttons. The actions
-- themselves run through secure buttons below, never by calling these functions.)
function C:CanGuildAction(kind)
  local a = ACTIONS[kind]
  if not a or not a.fn() then return false end
  local check = api(a.can, a.can)
  if not check then return self:IAmOfficer() end
  local ok, res = pcall(check)
  return ok and res and not self.IsSecret(res) and true or false
end

-- Secure buttons ----------------------------------------------------------------------
-- Invite, promote, demote and remove are protected on Forever: the game only
-- allows them straight from a click. So each of Charter's buttons gets an
-- invisible secure button on top that runs the game's own slash command
-- (/ginvite Name, ...) when clicked. The secure buttons belong to UIParent, not
-- Charter's window, so the window can still be closed in combat.
local SLASH = { invite = "/ginvite ", promote = "/gpromote ", demote = "/gdemote ", remove = "/gremove " }
local overlays = {}

local function syncOverlay(b)
  if InCombatLockdown() then return end
  local p = b.placeholder
  if p:IsVisible() and p:IsEnabled() and b.target and b.target ~= "" then
    b:ClearAllPoints()
    b:SetAllPoints(p)
    b:SetFrameStrata(p:GetFrameStrata())
    b:SetFrameLevel(p:GetFrameLevel() + 10)
    b:Show()
  else
    b:Hide()
  end
end

-- Put a secure button over `placeholder` (one of Charter's buttons).
function C:SecureOverlay(placeholder, kind, after)
  local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "macro")
  b.placeholder, b.kind = placeholder, kind
  b:Hide()
  b:SetScript("OnEnter", function()
    local f = placeholder:GetScript("OnEnter")
    if f then f(placeholder) end
  end)
  b:SetScript("OnLeave", function()
    local f = placeholder:GetScript("OnLeave")
    if f then f(placeholder) end
  end)
  b:HookScript("OnClick", function(self, _, down)
    -- secure buttons fire on either key down or key up, depending on a setting
    if down ~= GetCVarBool("ActionButtonUseKeyDown") then return end
    C_Timer.After(1, function() C:RequestRoster(true) end)
    if after then C_Timer.After(0, after) end
  end)
  placeholder:HookScript("OnShow", function() syncOverlay(b) end)
  placeholder:HookScript("OnHide", function() if not InCombatLockdown() then b:Hide() end end)
  placeholder:HookScript("OnEnable", function() syncOverlay(b) end)
  placeholder:HookScript("OnDisable", function() syncOverlay(b) end)
  -- only reached when the secure button isn't covering it
  placeholder:HookScript("OnClick", function()
    if InCombatLockdown() then
      C:Print("Guild actions are unavailable in combat.")
    elseif not b.target or b.target == "" then
      C:Print("Type a character name first.")
    end
  end)
  placeholder.secure = b
  table.insert(overlays, b)
  return b
end

-- Set who the button acts on.
function C:SetSecureTarget(placeholder, name)
  local b = placeholder.secure
  if not b then return end
  b.target = name
  if InCombatLockdown() then return end
  b:SetAttribute("macrotext", (name and name ~= "") and (SLASH[b.kind] .. name) or nil)
  syncOverlay(b)
end

C:On("PLAYER_REGEN_DISABLED", function()
  -- still allowed at this moment; secure buttons can't change once combat starts
  for _, b in ipairs(overlays) do b:Hide() end
end)
C:On("PLAYER_REGEN_ENABLED", function()
  for _, b in ipairs(overlays) do
    b:SetAttribute("macrotext", (b.target and b.target ~= "") and (SLASH[b.kind] .. b.target) or nil)
    syncOverlay(b)
  end
end)

-- Remove: Charter's own confirmation, whose Remove button is secure.
local confirm
function C:ConfirmRemove(rec)
  if not confirm then
    local UI, col = C.UI, C.UI.colors
    confirm = UI.Box(UIParent, col.bg, col.gold)
    confirm:SetFrameStrata("DIALOG")
    confirm:SetSize(340, 110)
    confirm:SetPoint("CENTER", 0, 120)
    confirm:EnableMouse(true)
    confirm.text = UI.Text(confirm, 13, col.text)
    confirm.text:SetPoint("TOPLEFT", 16, -18)
    confirm.text:SetPoint("RIGHT", -16, 0)
    confirm.text:SetWordWrap(true)
    confirm.remove = UI.Button(confirm, "Remove", 100, 26, "primary")
    confirm.remove:SetPoint("BOTTOMRIGHT", -16, 14)
    confirm.cancel = UI.Button(confirm, "Cancel", 90, 26)
    confirm.cancel:SetPoint("RIGHT", confirm.remove, "LEFT", -8, 0)
    confirm.cancel:SetScript("OnClick", function() confirm:Hide() end)
    C:SecureOverlay(confirm.remove, "remove", function() confirm:Hide() end)
    tinsert(UISpecialFrames, "CharterRemoveConfirm")
    _G.CharterRemoveConfirm = confirm
  end
  if InCombatLockdown() then
    self:Print("Guild actions are unavailable in combat.")
    return
  end
  confirm.text:SetText("Remove " .. self.DisplayName(rec.name) .. " from the guild?")
  confirm:Show()
  self:SetSecureTarget(confirm.remove, rec.name)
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
