-- Charter: guild chat (and officer chat for officers) inside the window.
local _, C = ...
local UI = C.UI
local col = UI.colors

local HISTORY = 300
C.chatLog = {}            -- this session's messages: { t, channel, sender, guid, text }

local page
local sendChannel = "GUILD"

local COLORS = {
  GUILD   = { 0.25, 1.00, 0.25 },
  OFFICER = { 0.25, 0.75, 0.25 },
}

local function format(m)
  local c = COLORS[m.channel] or COLORS.GUILD
  local hex = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  local g = C:Guild()
  local rec = g and m.guid and g.members[m.guid]
  local who = rec and ("|c" .. C.ClassHex(rec.class) .. C.DisplayName(m.sender) .. "|r") or C.DisplayName(m.sender)
  local tag = m.channel == "OFFICER" and "[O] " or ""
  return "|cff8d93a0" .. date("%H:%M", m.t) .. "|r |c" .. hex .. tag .. "|r" .. who .. ": |c" .. hex .. m.text .. "|r"
end

local function store(channel, text, sender, guid)
  if C.IsSecret(text) or C.IsSecret(sender) then return end
  if C.IsSecret(guid) then guid = nil end
  local m = { t = time(), channel = channel, sender = sender or "?", guid = guid, text = text or "" }
  table.insert(C.chatLog, m)
  while #C.chatLog > HISTORY do table.remove(C.chatLog, 1) end
  if page and page.messages and (channel == "GUILD" or C:IAmOfficer()) then
    page.messages:AddMessage(format(m))
  end
end

C:On("CHAT_MSG_GUILD", function(_, text, sender, _, _, _, _, _, _, _, _, _, guid)
  store("GUILD", text, sender, guid)
end)
C:On("CHAT_MSG_OFFICER", function(_, text, sender, _, _, _, _, _, _, _, _, _, guid)
  store("OFFICER", text, sender, guid)
end)

local function send(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return end
  local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not fn then
    C:Print("This client doesn't let addons send chat.")
    return
  end
  local ok, err = pcall(fn, text, sendChannel)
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
  for _, m in ipairs(C.chatLog) do
    if m.channel == "GUILD" or C:IAmOfficer() then msgs:AddMessage(format(m)) end
  end

  -- input
  p.channelBtn = UI.Button(p, "Guild", 80, 28, "chip")
  p.channelBtn:SetPoint("BOTTOMLEFT", 16, 14)
  p.channelBtn.tip = "Officers: click to switch between guild and officer chat."
  p.channelBtn:SetScript("OnClick", function()
    if not C:IAmOfficer() then return end
    sendChannel = (sendChannel == "GUILD") and "OFFICER" or "GUILD"
    C:RefreshChat()
  end)

  local input = UI.EditBox(p, 600, 28)
  input:SetPoint("LEFT", p.channelBtn, "RIGHT", 8, 0)
  input:SetPoint("RIGHT", p, "RIGHT", -112, 0)
  input.placeholder:SetText("Type a message and press Enter")
  input.edit:SetMaxLetters(255)
  input.edit:SetScript("OnEnterPressed", function(self)
    send(self:GetText())
    self:SetText("")
  end)
  p.input = input

  local sendBtn = UI.Button(p, "Send", 88, 28, "primary")
  sendBtn:SetPoint("BOTTOMRIGHT", -16, 14)
  sendBtn:SetScript("OnClick", function()
    send(input.edit:GetText())
    input.edit:SetText("")
  end)

  C:Listen("GUILD_TEXT_UPDATED", function() C:RefreshChat() end)
end

function C:RefreshChat()
  if not page then return end
  local motd = self:GetMOTD()
  page.motd:SetText(motd ~= "" and motd or "|cff8d93a0No message of the day.|r")
  page.motdEdit:SetShown(self:CanEditMOTD())
  if not self:IAmOfficer() then sendChannel = "GUILD" end
  page.channelBtn.text:SetText(sendChannel == "OFFICER" and "Officer" or "Guild")
  UI.SetActive(page.channelBtn, sendChannel == "OFFICER")
end

C:RegisterPage("chat", build, function() C:RefreshChat() end)
