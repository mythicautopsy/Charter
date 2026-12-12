-- Charter: guild chat (and officer chat for officers) inside the window.
local _, C = ...
local UI = C.UI
local col = UI.colors

local HISTORY = 300
C.chatLog = {}            -- this session's messages: { t, channel, sender, guid, text }

local page
C.chatChannel = "GUILD"   -- where typed messages go (officers can switch)
C.chatSinks = {}          -- message frames showing chat (Chat tab, roster strip)

local COLORS = {
  GUILD   = { 0.25, 1.00, 0.25 },
  OFFICER = { 0.25, 0.75, 0.25 },
}

function C.ChatFormat(m)
  local c = COLORS[m.channel] or COLORS.GUILD
  local hex = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  local g = C:Guild()
  local rec = g and m.guid and g.members[m.guid]
  local who = rec and ("|c" .. C.ClassHex(rec.class) .. C.DisplayName(m.sender) .. "|r") or C.DisplayName(m.sender)
  -- clickable name: left-click whispers, right-click opens Charter's menu
  who = "|Haddon:Charter:" .. (m.sender or "") .. "|h" .. who .. "|h"
  local tag = m.channel == "OFFICER" and "[O] " or ""
  return "|cff8d93a0" .. date("%H:%M", m.t) .. "|r |c" .. hex .. tag .. "|r" .. who .. ": |c" .. hex .. C.LinkifyURLs(m.text, hex) .. "|r"
end

-- Web addresses in a message become clickable (Charter shows them ready to
-- copy: WoW can't open websites). Words with game links or colours in them
-- are left alone.
function C.LinkifyURLs(text, hex)
  return (tostring(text):gsub("%S+", function(w)
    if w:find("|", 1, true) then return w end
    if w:match("^[Hh][Tt][Tt][Pp][Ss]?://") or w:match("^www%.") or w:match("^discord%.gg/") then
      return "|cff71d5ff|Haddon:Charter:url:" .. w .. "|h[" .. w .. "]|h|r|c" .. (hex or "ffffffff")
    end
    return w
  end))
end

local function store(channel, text, sender, guid)
  if C.IsSecret(text) or C.IsSecret(sender) then return end
  if C.IsSecret(guid) then guid = nil end
  local m = { t = time(), channel = channel, sender = sender or "?", guid = guid, text = text or "" }
  table.insert(C.chatLog, m)
  while #C.chatLog > HISTORY do table.remove(C.chatLog, 1) end
  if channel == "GUILD" or C:IAmOfficer() then
    for _, frame in ipairs(C.chatSinks) do pcall(frame.AddMessage, frame, C.ChatFormat(m)) end
  end
end

-- Links in Charter's chat behave like the game's: player names (Charter's
-- own link) whisper on click and open the menu on right-click; web addresses
-- open ready to copy; anything else (items, recipes, quests, spells) goes to
-- the game's own link handling (item card, shift-click to chat, ctrl-click to
-- try on).
local function onLinkClick(frame, link, text, button)
  local url = link:match("^addon:Charter:url:(.+)$")
  if url then
    C:CopyName(url)
    return
  end
  local name = link:match("^addon:Charter:(.+)$")
  if name then
    if button == "RightButton" then
      C:ShowNameMenu(frame, C:FindByName(name), name)
    else
      local send = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
      if send then send(name) end
    end
    return
  end
  if SetItemRef then pcall(SetItemRef, link, text, button, frame) end
end

-- hovering a game link shows its tooltip
local TOOLTIP_LINKS = { item = true, spell = true, enchant = true, quest = true, achievement = true,
  talent = true, currency = true, instancelock = true, unit = false }
local function onLinkEnter(frame, link)
  local kind = link:match("^(%a+):")
  if not kind or not TOOLTIP_LINKS[kind] then return end
  GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
  if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
end

function C:AddChatSink(frame)
  table.insert(C.chatSinks, frame)
  frame:SetScript("OnHyperlinkClick", onLinkClick)
  frame:SetScript("OnHyperlinkEnter", onLinkEnter)
  frame:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
  for _, m in ipairs(C.chatLog) do
    if m.channel == "GUILD" or C:IAmOfficer() then pcall(frame.AddMessage, frame, C.ChatFormat(m)) end
  end
end

-- Shift-clicking an item, recipe or spell puts its link into the game's own
-- chat box only. While one of Charter's chat boxes is being typed in, put
-- the link there instead.
C.chatInputs = {}
local lastInsert, lastLink = 0, nil
local function insertIntoCharter(link)
  if type(link) ~= "string" or link == "" then return end
  -- the game can call this twice for one click (old and new name)
  if link == lastLink and GetTime() - lastInsert < 0.2 then return end
  for _, e in ipairs(C.chatInputs) do
    -- typing in it, or was a moment ago (the click may have taken the cursor)
    if e:IsVisible() and (e:HasFocus() or GetTime() - (e.charterLostFocus or 0) < 0.5) then
      e:SetFocus()
      e:Insert(link)
      lastInsert, lastLink = GetTime(), link
      return true
    end
  end
end
if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insertIntoCharter) end
if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insertIntoCharter) end

local function watchInput(e)
  table.insert(C.chatInputs, e)
  e:HookScript("OnEditFocusLost", function(self) self.charterLostFocus = GetTime() end)
  e:HookScript("OnEditFocusGained", function(self) self.charterLostFocus = nil end)
end

-- A small chat panel (messages, channel switch, input) for other pages.
function C:BuildChatPanel(parent)
  local box = UI.Box(parent, col.well)
  local msgs = CreateFrame("ScrollingMessageFrame", nil, box)
  msgs:SetPoint("TOPLEFT", 8, -6)
  msgs:SetPoint("BOTTOMRIGHT", -8, 34)
  msgs:SetFontObject(ChatFontNormal)
  msgs:SetJustifyH("LEFT")
  msgs:SetFading(false)
  msgs:SetMaxLines(HISTORY)
  msgs:SetHyperlinksEnabled(true)
  msgs:EnableMouseWheel(true)
  msgs:SetScript("OnMouseWheel", function(self, delta)
    if delta > 0 then self:ScrollUp() else self:ScrollDown() end
  end)
  C:AddChatSink(msgs)
  box.channel = UI.Button(box, "Guild", 64, 24, "chip")
  box.channel:SetPoint("BOTTOMLEFT", 6, 6)
  box.channel.tip = "Officers: click to switch between guild and officer chat."
  box.channel:SetScript("OnClick", function()
    if not C:IAmOfficer() then return end
    C.chatChannel = (C.chatChannel == "GUILD") and "OFFICER" or "GUILD"
    C:RefreshChat()
    C:RefreshRoster()
  end)
  box.input = UI.EditBox(box, 200, 24)
  box.input:SetPoint("LEFT", box.channel, "RIGHT", 6, 0)
  box.input:SetPoint("RIGHT", box, "RIGHT", -6, 0)
  box.input.placeholder:SetText("Message the guild and press Enter")
  box.input.edit:SetMaxLetters(255)
  watchInput(box.input.edit)
  box.input.edit:SetScript("OnEnterPressed", function(self)
    C:SendGuildChat(self:GetText())
    self:SetText("")
  end)
  function box:Refresh()
    if not C:IAmOfficer() then C.chatChannel = "GUILD" end
    self.channel.text:SetText(C.chatChannel == "OFFICER" and "Officer" or "Guild")
    UI.SetActive(self.channel, C.chatChannel == "OFFICER")
  end
  return box
end

C:On("CHAT_MSG_GUILD", function(_, text, sender, _, _, _, _, _, _, _, _, _, guid)
  store("GUILD", text, sender, guid)
end)
C:On("CHAT_MSG_OFFICER", function(_, text, sender, _, _, _, _, _, _, _, _, _, guid)
  store("OFFICER", text, sender, guid)
end)

function C:SendGuildChat(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return end
  local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not fn then
    C:Print("This client doesn't let addons send chat.")
    return
  end
  local ok, err = pcall(fn, text, C.chatChannel)
  if not ok then C:Print("Couldn't send: " .. tostring(err)) end
end

local function build(p)
  page = p

  -- message of the day
  local motd = UI.Box(p, col.well, col.well)
  motd:SetPoint("TOPLEFT", 16, -12)
  motd:SetPoint("TOPRIGHT", -16, -12)
  motd:SetHeight(40)
  local label = UI.Text(motd, 11, col.gold)
  label:SetPoint("TOPLEFT", 10, -6)
  label:SetText("MESSAGE OF THE DAY")
  p.motd = UI.Text(motd, 12, col.text)
  p.motd:SetPoint("TOPLEFT", 10, -21)
  p.motd:SetPoint("RIGHT", -90, 0)
  p.motdEdit = UI.Button(motd, "Edit", 70, 24)
  p.motdEdit:SetPoint("RIGHT", -8, 0)
  p.motdEdit:SetScript("OnClick", function()
    UI.Prompt("Message of the day", {
      { label = "Shown to everyone in the guild when they log in", value = C:GetMOTD(), max = 128 },
    }, function(v) C:SetMOTD(v[1]) end)
  end)

  -- messages
  local box = UI.Box(p, col.well)
  box:SetPoint("TOPLEFT", 16, -62)
  box:SetPoint("BOTTOMRIGHT", -16, 52)
  local msgs = CreateFrame("ScrollingMessageFrame", nil, box)
  msgs:SetPoint("TOPLEFT", 10, -8)
  msgs:SetPoint("BOTTOMRIGHT", -10, 8)
  msgs:SetFontObject(ChatFontNormal)
  msgs:SetJustifyH("LEFT")
  msgs:SetFading(false)
  msgs:SetMaxLines(HISTORY)
  msgs:SetHyperlinksEnabled(true)
  msgs:EnableMouseWheel(true)
  msgs:SetScript("OnMouseWheel", function(self, delta)
    if delta > 0 then self:ScrollUp() else self:ScrollDown() end
  end)
  p.messages = msgs
  C:AddChatSink(msgs)

  -- input
  p.channelBtn = UI.Button(p, "Guild", 80, 28, "chip")
  p.channelBtn:SetPoint("BOTTOMLEFT", 16, 14)
  p.channelBtn.tip = "Officers: click to switch between guild and officer chat."
  p.channelBtn:SetScript("OnClick", function()
    if not C:IAmOfficer() then return end
    C.chatChannel = (C.chatChannel == "GUILD") and "OFFICER" or "GUILD"
    C:RefreshChat()
    C:RefreshRoster()
  end)

  local input = UI.EditBox(p, 600, 28)
  input:SetPoint("LEFT", p.channelBtn, "RIGHT", 8, 0)
  input:SetPoint("RIGHT", p, "RIGHT", -112, 0)
  input.placeholder:SetText("Type a message and press Enter")
  input.edit:SetMaxLetters(255)
  watchInput(input.edit)
  input.edit:SetScript("OnEnterPressed", function(self)
    C:SendGuildChat(self:GetText())
    self:SetText("")
  end)
  p.input = input

  local sendBtn = UI.Button(p, "Send", 88, 28, "primary")
  sendBtn:SetPoint("BOTTOMRIGHT", -16, 14)
  sendBtn:SetScript("OnClick", function()
    C:SendGuildChat(input.edit:GetText())
    input.edit:SetText("")
  end)

  C:Listen("GUILD_TEXT_UPDATED", function() C:RefreshChat() end)
end

function C:RefreshChat()
  if not page then return end
  local motd = self:GetMOTD()
  page.motd:SetText(motd ~= "" and motd or "|cff8d93a0No message of the day.|r")
  page.motdEdit:SetShown(self:CanEditMOTD())
  if not self:IAmOfficer() then C.chatChannel = "GUILD" end
  page.channelBtn.text:SetText(C.chatChannel == "OFFICER" and "Officer" or "Guild")
  UI.SetActive(page.channelBtn, C.chatChannel == "OFFICER")
end

C:RegisterPage("chat", build, function() C:RefreshChat() end)
