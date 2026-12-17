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

-- Secure buttons are placed by screen position, never anchored to Charter's
-- frames: anchoring would make Charter's window protected too, and then the
-- game would refuse to show, hide or move it in combat.
local function syncOverlay(b)
  if InCombatLockdown() then return end
  local p = b.placeholder
  local left, bottom = p:GetLeft(), p:GetBottom()
  if p:IsVisible() and p:IsEnabled() and b.target and b.target ~= "" and left and bottom then
    local scale = p:GetEffectiveScale() / UIParent:GetEffectiveScale()
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    b:SetSize(p:GetWidth() * scale, p:GetHeight() * scale)
    b:SetFrameStrata(p:GetFrameStrata())
    b:SetFrameLevel(p:GetFrameLevel() + 10)
    b:Show()
  else
    b:Hide()
    b:ClearAllPoints()
  end
end

function C:SyncOverlays()
  for _, b in ipairs(overlays) do syncOverlay(b) end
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
    C.lastMacro = self:GetAttribute("macrotext")
    C:Debug("Secure button ran: " .. tostring(C.lastMacro))
    C_Timer.After(2, function() C.lastMacro = nil end)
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

-- When the game blocks something Charter did, say exactly what, and keep it
-- for /charter probe (Forever's rules for guild actions aren't documented).
local function onBlocked(event, addon, func)
  if addon ~= "Charter" then return end
  local what = tostring(func or "?")
  C.db.lastBlocked = { event = event, func = what, at = C.Now(), macro = C.lastMacro }
  -- only with /charter debug on; /charter probe always shows the last one
  C:Debug("The game blocked Charter from using " .. what .. (C.lastMacro and (" (while running: " .. C.lastMacro .. ")") or "")
    .. (InCombatLockdown() and " in combat" or "") .. ".")
end
C:On("ADDON_ACTION_BLOCKED", function(...) onBlocked("blocked", select(2, ...)) end)
C:On("ADDON_ACTION_FORBIDDEN", function(...) onBlocked("forbidden", select(2, ...)) end)

C:On("PLAYER_REGEN_DISABLED", function()
  -- still allowed at this moment; secure buttons can't change once combat starts
  for _, b in ipairs(overlays) do b:Hide() end
end)
C:On("PLAYER_REGEN_ENABLED", function()
  for _, b in ipairs(overlays) do
    if SLASH[b.kind] then
      b:SetAttribute("macrotext", (b.target and b.target ~= "") and (SLASH[b.kind] .. b.target) or nil)
    end
    syncOverlay(b)
  end
end)

-- Confirmations whose action button is secure (used by Remove, and by the
-- right-click menu, whose own entries can't be secure).
local CONFIRM = {
  remove  = { button = "Remove",  text = "Remove %s from the guild?" },
  promote = { button = "Promote", text = "Promote %s one rank?" },
  demote  = { button = "Demote",  text = "Demote %s one rank?" },
  invite  = { button = "Invite",  text = "Invite %s to the guild?" },
}
local confirms = {}

function C:ConfirmGuildAction(kind, name)
  if not name or name == "" then return end
  if InCombatLockdown() then
    self:Print("Guild actions are unavailable in combat.")
    return
  end
  local d = confirms[kind]
  if not d then
    local UI, col = C.UI, C.UI.colors
    d = UI.Box(UIParent, col.bg, col.gold)
    d:SetFrameStrata("DIALOG")
    d:SetSize(340, 110)
    d:SetPoint("CENTER", 0, 120)
    d:EnableMouse(true)
    d.text = UI.Text(d, 13, col.text)
    d.text:SetPoint("TOPLEFT", 16, -18)
    d.text:SetPoint("RIGHT", -16, 0)
    d.text:SetWordWrap(true)
    d.ok = UI.Button(d, CONFIRM[kind].button, 100, 26, "primary")
    d.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    d.cancel = UI.Button(d, "Cancel", 90, 26)
    d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -8, 0)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    C:SecureOverlay(d.ok, kind, function() d:Hide() end)
    local frameName = "CharterConfirm" .. kind
    _G[frameName] = d
    tinsert(UISpecialFrames, frameName)
    confirms[kind] = d
  end
  for _, other in pairs(confirms) do if other ~= d then other:Hide() end end
  d.text:SetText(string.format(CONFIRM[kind].text, self.DisplayName(name)))
  d:Show()
  self:SetSecureTarget(d.ok, name)
end

function C:ConfirmRemove(rec)
  self:ConfirmGuildAction("remove", rec.name)
end

-- Copy a name: addons can't write to the clipboard, so show it selected in a
-- small box and close it as soon as it's copied.
local copyBox
function C:CopyName(name)
  if not copyBox then
    local UI, col = C.UI, C.UI.colors
    copyBox = UI.Box(UIParent, col.bg, col.gold)
    copyBox:SetFrameStrata("DIALOG")
    copyBox:SetSize(300, 92)
    copyBox:SetPoint("CENTER", 0, 160)
    copyBox:EnableMouse(true)
    local hint = UI.Text(copyBox, 11, col.muted)
    hint:SetPoint("TOPLEFT", 14, -12)
    hint:SetText("Press Cmd+C (Ctrl+C on Windows) to copy")
    copyBox.field = UI.EditBox(copyBox, 272, 28)
    copyBox.field:SetPoint("TOPLEFT", 14, -32)
    local e = copyBox.field.edit
    e:SetScript("OnEscapePressed", function() copyBox:Hide() end)
    e:SetScript("OnEnterPressed", function() copyBox:Hide() end)
    -- keep the name selected and unchanged
    e:SetScript("OnTextChanged", function(self, user)
      if user then self:SetText(copyBox.name); self:HighlightText() end
    end)
    e:SetScript("OnKeyDown", function(_, key)
      if key == "C" and (IsControlKeyDown() or IsMetaKeyDown()) then
        C_Timer.After(0.1, function()
          copyBox:Hide()
          C:Print("Copied " .. (copyBox.name:find("[/.]") and copyBox.name or C.DisplayName(copyBox.name)) .. ".")
        end)
      end
    end)
    local close = UI.Button(copyBox, "Close", 70, 22)
    close:SetPoint("BOTTOMRIGHT", -14, 8)
    close:SetScript("OnClick", function() copyBox:Hide() end)
    _G.CharterCopyName = copyBox
    tinsert(UISpecialFrames, "CharterCopyName")
  end
  copyBox.name = name
  copyBox.field.edit:SetText(name)
  copyBox:Show()
  copyBox.field.edit:SetFocus()
  copyBox.field.edit:HighlightText()
end

-- Guild invites --------------------------------------------------------------------------
-- Forever only lets the game's own interface invite to the guild: a secure
-- macro is refused ("A macro script has been blocked from an action only
-- available to the Blizzard UI"), and a box Charter opened itself would be
-- refused too. What does work is clicking the game's own buttons through a
-- secure button: Charter's Invite clicks the guild window's own "Invite
-- Member" button (the game's invite box opens straight away), or, before the
-- guild window has been opened this session, the game's guild button.
local function gameInviteButton()
  local cf = _G.CommunitiesFrame
  return cf and cf.InviteButton
end

local function guildSelected()
  local cf = _G.CommunitiesFrame
  if not cf or not cf.GetSelectedClubId or not C_Club or not C_Club.GetGuildClubId then return false end
  local ok, selected = pcall(cf.GetSelectedClubId, cf)
  local ok2, guildId = pcall(C_Club.GetGuildClubId)
  if not ok or not ok2 or selected == nil or guildId == nil then return false end
  if C.IsSecret(selected) or C.IsSecret(guildId) then return false end
  return selected == guildId
end

-- The game's invite box, if it's open.
local function invitePopup()
  for i = 1, 4 do
    local d = _G["StaticPopup" .. i]
    if d and d:IsShown() and d.which == "ADD_GUILDMEMBER" then return d end
  end
end

-- Put a name in the game's invite box (you still press its Accept).
local function fillInvitePopup(name, tries)
  if not name or name == "" then return end
  local d = invitePopup()
  if d then
    local box = (d.GetEditBox and d:GetEditBox()) or d.editBox or d.EditBox
    if box and box:GetText() == "" then box:SetText(name); box:HighlightText() end
  elseif (tries or 0) < 5 then
    C_Timer.After(0.1, function() fillInvitePopup(name, (tries or 0) + 1) end)
  end
end

-- What Charter's Invite does right now: "popup" (click the game's Invite
-- Member button), "window" (click the game's guild button) or nil.
local function inviteMode()
  if gameInviteButton() and guildSelected() then return "popup" end
  if _G.GuildMicroButton then return "window" end
  return nil
end

-- Make `placeholder` (a Charter button) invite. getName, if given, returns
-- the name to put in the game's invite box.
function C:InviteOverlay(placeholder, getName)
  local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp", "AnyDown")
  b.placeholder, b.kind, b.target = placeholder, "gameinvite", "invite"
  b:Hide()
  -- decide just before the click what the game button should be
  b:SetScript("PreClick", function(self)
    if InCombatLockdown() then return end
    self.mode = inviteMode()
    if self.mode == "popup" then
      self:SetAttribute("type", "click")
      self:SetAttribute("clickbutton", gameInviteButton())
    elseif self.mode == "window" then
      C.allowGameGuild, C.allowGameGuildAt = true, GetTime()
      self:SetAttribute("type", "click")
      self:SetAttribute("clickbutton", _G.GuildMicroButton)
    else
      self:SetAttribute("type", nil)
    end
  end)
  b:HookScript("OnClick", function(self, _, down)
    if down ~= GetCVarBool("ActionButtonUseKeyDown") then return end
    local name = getName and getName() or nil
    if self.mode == "popup" then
      C:Debug("Invite: clicked the game's Invite Member button.")
      if _G.CharterConfirmInvite then _G.CharterConfirmInvite:Hide() end
      fillInvitePopup(name)
      C_Timer.After(30, function() C:RequestRoster(true) end)
    elseif self.mode == "window" then
      C:Debug("Invite: opened the game's guild window with its own button.")
      if _G.CharterFrame then _G.CharterFrame:Hide() end
      if _G.CharterConfirmInvite then _G.CharterConfirmInvite:Hide() end
      C:Print("Click Invite Member in the guild window. From now on Charter's Invite opens the game's invite box directly.")
      if name and name ~= "" then C:CopyName(name) end
    else
      C:InviteToGuild(name)
    end
  end)
  b:SetScript("OnEnter", function()
    local f = placeholder:GetScript("OnEnter")
    if f then f(placeholder) end
  end)
  b:SetScript("OnLeave", function()
    local f = placeholder:GetScript("OnLeave")
    if f then f(placeholder) end
  end)
  placeholder:HookScript("OnShow", function() syncOverlay(b) end)
  placeholder:HookScript("OnHide", function() if not InCombatLockdown() then b:Hide() end end)
  placeholder:HookScript("OnEnable", function() syncOverlay(b) end)
  placeholder:HookScript("OnDisable", function() syncOverlay(b) end)
  placeholder.secure = b
  table.insert(overlays, b)
  syncOverlay(b)
  return b
end

-- Fallback (no game buttons to click, e.g. in combat): open the game's guild
-- window and show the name ready to copy.
function C:InviteToGuild(name)
  if InCombatLockdown() then
    self:Print("Guild actions are unavailable in combat.")
    return
  end
  name = self.Clean(name or "", 60)
  if _G.CharterFrame and _G.CharterFrame:IsShown() then _G.CharterFrame:Hide() end
  self:OpenGameGuildWindow()
  if name ~= "" then
    self:CopyName(name)
    self:Print("Use Invite Member in the guild window, then paste " .. self.DisplayName(name) .. " (Cmd+V).")
  else
    self:Print("Use Invite Member in the guild window to invite a player.")
  end
  C_Timer.After(30, function() C:RequestRoster(true) end)
end

-- Right-click menu entries can't click game buttons, so "Invite to guild"
-- asks first, and that dialog's Invite button can.
local inviteConfirm
function C:ConfirmInvite(name)
  if not name or name == "" then return end
  if InCombatLockdown() then
    self:Print("Guild actions are unavailable in combat.")
    return
  end
  if not inviteConfirm then
    local UI, col = C.UI, C.UI.colors
    local d = UI.Box(UIParent, col.bg, col.gold)
    d:SetFrameStrata("DIALOG")
    d:SetSize(340, 110)
    d:SetPoint("CENTER", 0, 120)
    d:EnableMouse(true)
    d.text = UI.Text(d, 13, col.text)
    d.text:SetPoint("TOPLEFT", 16, -18)
    d.text:SetPoint("RIGHT", -16, 0)
    d.text:SetWordWrap(true)
    d.ok = UI.Button(d, "Invite", 100, 26, "primary")
    d.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    d.cancel = UI.Button(d, "Cancel", 90, 26)
    d.cancel:SetPoint("RIGHT", d.ok, "LEFT", -8, 0)
    d.cancel:SetScript("OnClick", function() d:Hide() end)
    C:InviteOverlay(d.ok, function() return d.name end)
    _G.CharterConfirmInvite = d
    tinsert(UISpecialFrames, "CharterConfirmInvite")
    inviteConfirm = d
  end
  inviteConfirm.name = name
  inviteConfirm.text:SetText("Invite " .. self.DisplayName(name) .. " to the guild? The game's invite box opens with the name filled in; click its Accept.")
  inviteConfirm:Show()
end

-- Right-click menu for any name in Charter --------------------------------------------
local function whisper(name)
  local send = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
  if send then
    send(name)
  else
    C:Print("Type /w " .. name .. " to whisper.")
  end
end

local function groupInvite(name)
  local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if not fn then return end
  local ok, err = pcall(fn, name)
  if not ok then C:Print("The game didn't allow that: " .. tostring(err)) end
end

local function friendCall(fnName, name)
  local fn = C_FriendList and C_FriendList[fnName]
  if fn then pcall(fn, name) end
end

-- rec may be nil (for example a chat name of someone who left); name is then used.
function C:ShowNameMenu(owner, rec, name)
  name = (rec and rec.name) or name
  if not name or name == "" or not MenuUtil or not MenuUtil.CreateContextMenu then return end
  local display = self.DisplayName(name)
  local officer = self:IAmOfficer()
  local isMe = rec and rec.guid == UnitGUID("player")
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(display)
    if not isMe then
      root:CreateButton("Whisper", function() whisper(name) end)
      local inv = root:CreateButton("Invite to group", function() groupInvite(name) end)
      if rec and not rec.online and inv.SetEnabled then inv:SetEnabled(false) end
    end
    if rec then
      if officer then
        root:CreateButton("Create public note...", function() C:PromptPublicNote(rec) end)
        root:CreateButton("Create officer note...", function() C:PromptOfficerNote(rec) end)
        root:CreateButton("Set main...", function() C:PromptSetMain(rec) end)
      end
      if not isMe and (C:CanGuildAction("promote") or C:CanGuildAction("demote") or C:CanGuildAction("remove")) then
        root:CreateDivider()
        if C:CanGuildAction("promote") then root:CreateButton("Promote...", function() C:ConfirmGuildAction("promote", name) end) end
        if C:CanGuildAction("demote") then root:CreateButton("Demote...", function() C:ConfirmGuildAction("demote", name) end) end
        if C:CanGuildAction("remove") then root:CreateButton("Remove from guild...", function() C:ConfirmGuildAction("remove", name) end) end
      end
    elseif not isMe and C:CanGuildAction("invite") then
      root:CreateButton("Invite to guild...", function() C:ConfirmInvite(name) end)
    end
    if not isMe then
      root:CreateDivider()
      root:CreateButton("Add friend", function() friendCall("AddFriend", name) end)
      root:CreateButton("Ignore", function() friendCall("AddIgnore", name) end)
    end
    root:CreateButton("Copy character name", function() C:CopyName(name) end)
  end)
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

local function gameWindowOpen()
  local cf = _G.CommunitiesFrame
  if cf and cf:IsShown() then return true end
  return _G.GuildFrame and _G.GuildFrame:IsVisible() and true or false
end

local function closeGameGuildWindow()
  local cf = _G.CommunitiesFrame
  if cf and cf:IsShown() then
    pcall(HideUIPanel, cf)
    -- if the panel system didn't close it, hide it directly
    if cf:IsShown() then cf:Hide() end
  end
  if _G.GuildFrame and _G.GuildFrame:IsVisible() and _G.FriendsFrame and _G.FriendsFrame:IsShown() then
    pcall(HideUIPanel, _G.FriendsFrame)
  end
end

-- True when the game's window is showing the guild (not another community).
-- When it can't tell, it assumes the guild.
local function isGuildView()
  if _G.GuildFrame and _G.GuildFrame:IsVisible() then return true end
  local cf = _G.CommunitiesFrame
  if not cf or not cf:IsShown() then return false end
  local ok, selected = pcall(function() return cf.GetSelectedClubId and cf:GetSelectedClubId() end)
  local ok2, guildId = pcall(function() return C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId() end)
  if not ok or not ok2 or selected == nil or guildId == nil then return true end
  if C.IsSecret(selected) or C.IsSecret(guildId) then return true end
  return selected == guildId
end

local function replacing()
  -- "use the game's window" only lasts while that window is open; clear it
  -- if the window closed without us noticing
  if C.allowGameGuild and not gameWindowOpen() then C.allowGameGuild = false end
  -- in combat the game's guild window is protected: it can't be closed
  return C.db and C.db.settings.replaceGuild and not C.allowGameGuild and not InCombatLockdown()
end

-- Close the game's window now, next frame and a little later, because the
-- game can show it again a moment after opening it.
local function keepGameWindowClosed(guildOnly)
  local function check(when)
    if not replacing() then return end
    if gameWindowOpen() and (not guildOnly or isGuildView()) then
      closeGameGuildWindow()
      C:Debug("Guild key: closed the game's guild window (" .. when .. ").")
    end
  end
  check("now")
  C_Timer.After(0, function() check("next frame") end)
  C_Timer.After(0.2, function() check("0.2s") end)
  C_Timer.After(0.5, function() check("0.5s") end)
end

-- Only the key toggles Charter (every press counts); the game's window appearing on its own (it can
-- reappear a moment later) only closes it and makes sure Charter is open.
local lastTakeover = 0
local function takeOver(source, guildOnly)
  if not replacing() then
    local why = {}
    if not (C.db and C.db.settings.replaceGuild) then why[#why + 1] = "setting off" end
    if C.allowGameGuild then why[#why + 1] = "game window asked for" end
    if InCombatLockdown() then why[#why + 1] = "in combat" end
    C:Debug("Guild key (" .. source .. "): not replacing (" .. (#why > 0 and table.concat(why, ", ") or "unknown") .. ").")
    return
  end
  -- already closed (the key got there first): nothing to do
  if source == "window" and not gameWindowOpen() then return end
  if guildOnly and not isGuildView() then
    C:Debug("Guild key (" .. source .. "): the game window shows another community; leaving it.")
    return
  end
  keepGameWindowClosed(guildOnly)
  local recent = GetTime() - lastTakeover < 0.75
  local w = C:BuildWindow()
  if source == "key" then
    lastTakeover = GetTime()
    if w:IsShown() then
      w:Hide()   -- pressing J again closes Charter
      C:Debug("Guild key: closed Charter.")
    else
      C:ShowWindow()
      C:Debug("Guild key: opened Charter.")
    end
  elseif not w:IsShown() and not recent then
    lastTakeover = GetTime()
    C:ShowWindow()
    C:Debug("Guild window opened: showing Charter instead.")
  end
end

-- Open the game's own guild window, bypassing the replacement.
function C:OpenGameGuildWindow()
  self.allowGameGuild = true
  self.allowGameGuildAt = GetTime()
  if ToggleGuildFrame then
    pcall(ToggleGuildFrame)
  elseif ToggleFriendsFrame then
    pcall(ToggleFriendsFrame, 3)
  end
  -- stays allowed until that window closes (see HookGuildReplace)
  self:HookGuildReplace()
  if not gameWindowOpen() then self.allowGameGuild = false end
end

local function onGameWindowShown()
  -- leave the next frame so the window has picked which community it shows
  C_Timer.After(0, function() takeOver("window", true) end)
end

function C:HookGuildReplace()
  local cf = _G.CommunitiesFrame
  if cf and not cf.charterReplaceHooked then
    cf.charterReplaceHooked = true
    cf:HookScript("OnShow", onGameWindowShown)
    cf:HookScript("OnHide", function() C.allowGameGuild = false end)
    self:Debug("Watching the Guild & Communities window.")
    -- the window's code loads the first time it opens, so it can already be
    -- showing by the time we start watching it
    if cf:IsShown() then onGameWindowShown() end
  end
  local gf = _G.GuildFrame
  if gf and not gf.charterReplaceHooked then
    gf.charterReplaceHooked = true
    gf:HookScript("OnShow", onGameWindowShown)
    gf:HookScript("OnHide", function() C.allowGameGuild = false end)
    if gf:IsVisible() then onGameWindowShown() end
  end
end

C:Listen("LOGIN", function() C:HookGuildReplace() end)
C:On("ADDON_LOADED", function(_, name)
  if name == "Blizzard_Communities" or name == "Blizzard_GuildUI" then
    C:HookGuildReplace()
    C_Timer.After(0, function() C:HookGuildReplace() end)
  end
end)
-- The guild key (J) and the guild button call ToggleGuildFrame: take over
-- right after it, whichever window it opened.
if ToggleGuildFrame then
  hooksecurefunc("ToggleGuildFrame", function()
    if not (C.db and C.db.settings.replaceGuild) then return end
    C:HookGuildReplace()
    -- "use the game's window" is for the press Charter itself made; a later
    -- press of the guild key is yours again
    if C.allowGameGuild and GetTime() - (C.allowGameGuildAt or 0) > 1 then C.allowGameGuild = false end
    if C.allowGameGuild then return end
    C:Debug("Guild key pressed.")
    takeOver("key", false)
  end)
end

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
  local b = self.db and self.db.lastBlocked
  out[#out + 1] = "last blocked=" .. (b and (b.event .. " " .. b.func .. " " .. self.Ago(b.at) .. (b.macro and (" via " .. b.macro) or "")) or "none")
  out[#out + 1] = "guild key=" .. table.concat({ GetBindingKey("TOGGLEGUILDTAB") }, ",") .. " -> Charter: " .. tostring(self.guildKeys and #self.guildKeys or 0)
  out[#out + 1] = "invite via: GuildMicroButton=" .. tostring(_G.GuildMicroButton ~= nil)
    .. " InviteButton=" .. tostring(gameInviteButton() ~= nil) .. " guild selected=" .. tostring(guildSelected())
    .. " mode=" .. tostring(inviteMode())
  out[#out + 1] = "key down=" .. tostring(GetCVarBool("ActionButtonUseKeyDown"))
  return table.concat(out, " | ")
end

-- Guild key -> Charter ---------------------------------------------------------------
-- With "Open Charter instead of the guild window" on, the keys bound to the
-- game's guild window (J) are bound to Charter instead, as an override that
-- lasts while the setting is on. Then the key never opens the game's window,
-- in combat too (where that window is protected and can't be closed). The
-- window hooks above still catch the game's guild button. Bindings can only
-- change out of combat, so a change waits for combat to end.
local bindOwner = CreateFrame("Frame")
local bindPending, ownChangeUntil, redoQueued = false, 0, false

function C:ApplyGuildKey()
  if InCombatLockdown() then bindPending = true return end
  bindPending = false
  ownChangeUntil = GetTime() + 0.5   -- our own change announces itself too
  ClearOverrideBindings(bindOwner)
  if not (self.db and self.db.settings.replaceGuild) then return end
  local keys = { GetBindingKey("TOGGLEGUILDTAB") }
  for _, key in ipairs(keys) do
    SetOverrideBinding(bindOwner, false, key, "CHARTER_TOGGLE")
  end
  self.guildKeys = keys
  self:Debug("Guild key: " .. (#keys > 0 and table.concat(keys, ", ") or "no key") .. " now opens Charter.")
end

C:Listen("LOGIN", function() C:ApplyGuildKey() end)
-- you changed a key binding: follow the guild window's key
C:On("UPDATE_BINDINGS", function()
  if GetTime() < ownChangeUntil or redoQueued then return end
  redoQueued = true
  C_Timer.After(0.2, function() redoQueued = false; C:ApplyGuildKey() end)
end)
C:On("PLAYER_REGEN_ENABLED", function() if bindPending then C:ApplyGuildKey() end end)
