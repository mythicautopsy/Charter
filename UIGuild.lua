-- Charter: guild page - message of the day, guild information, invite,
-- members by rank, and a way into the game's own guild window.
local _, C = ...
local UI = C.UI
local col = UI.colors

local page

local function heading(parent, text, x, y)
  local h = UI.Text(parent, 11, col.gold)
  h:SetPoint("TOPLEFT", x, y)
  h:SetText(text)
  return h
end

local function textBlock(parent, x, y, w, h)
  local box = UI.Box(parent, col.well, col.well)
  box:SetPoint("TOPLEFT", x, y)
  box:SetSize(w, h)
  box.text = UI.Text(box, 12, col.text)
  box.text:SetPoint("TOPLEFT", 10, -8)
  box.text:SetPoint("BOTTOMRIGHT", -10, 8)
  box.text:SetWordWrap(true)
  box.text:SetJustifyV("TOP")
  return box
end

local function build(p)
  page = p
  -- left column: message of the day and guild information
  heading(p, "MESSAGE OF THE DAY", 24, -20)
  p.motd = textBlock(p, 24, -38, 520, 60)
  p.motdEdit = UI.Button(p, "Edit", 70, 22)
  p.motdEdit:SetPoint("TOPRIGHT", p.motd, "BOTTOMRIGHT", 0, -6)
  p.motdEdit:SetScript("OnClick", function()
    UI.Prompt("Message of the day", {
      { label = "Shown to everyone in the guild when they log in", value = C:GetMOTD(), max = 128 },
    }, function(v) C:SetMOTD(v[1]) end)
  end)

  heading(p, "GUILD INFORMATION", 24, -134)
  p.info = textBlock(p, 24, -152, 520, 200)
  p.infoEdit = UI.Button(p, "Edit", 70, 22)
  p.infoEdit:SetPoint("TOPRIGHT", p.info, "BOTTOMRIGHT", 0, -6)
  p.infoEdit:SetScript("OnClick", function()
    UI.Prompt("Guild information", {
      { label = "Shown in the guild window (500 characters)", value = C:GetGuildInfoText(), max = 500 },
    }, function(v) C:SetGuildInfoText(v[1]) end, "WoW Forever may block addons from changing this. If it doesn't change, edit it in the game's guild window.")
  end)

  -- right column: invite, ranks, game window
  local x = 580
  heading(p, "INVITE A PLAYER", x, -20)
  p.inviteBox = UI.EditBox(p, 200, 26)
  p.inviteBox:SetPoint("TOPLEFT", x, -38)
  p.inviteBox.placeholder:SetText("Character name")
  p.inviteBtn = UI.Button(p, "Invite", 84, 26, "primary")
  p.inviteBtn:SetPoint("LEFT", p.inviteBox, "RIGHT", 8, 0)
  -- the game only allows guild invites from its own interface, so this
  -- puts /ginvite Name in your chat box for you to send with Enter
  local function invite()
    local name = p.inviteBox.edit:GetText()
    p.inviteBox.edit:ClearFocus()
    if C.Clean(name, 60) ~= "" then p.inviteBox.edit:SetText("") end
    C:InviteToGuild(name)
  end
  p.inviteBtn:SetScript("OnClick", invite)
  p.inviteBox.edit:SetScript("OnTextChanged", function(self)
    p.inviteBox.placeholder:SetShown(self:GetText() == "")
  end)
  p.inviteBox.edit:SetScript("OnEnterPressed", invite)
  p.inviteNote = UI.Text(p, 11, col.muted)
  p.inviteNote:SetPoint("TOPLEFT", x, -70)

  heading(p, "MEMBERS BY RANK", x, -100)
  p.ranks = UI.Text(p, 12, col.soft)
  p.ranks:SetPoint("TOPLEFT", x, -118)
  p.ranks:SetWidth(290)
  p.ranks:SetWordWrap(true)
  p.ranks:SetJustifyV("TOP")
  p.ranks:SetSpacing(4)

  local game = UI.Button(p, "Open the game's guild window", 230, 28)
  game:SetPoint("BOTTOMLEFT", x, 20)
  game.tip = "For guild chat channels, communities, and rank names and permissions."
  game:SetScript("OnClick", function()
    C:BuildWindow():Hide()
    C:OpenGameGuildWindow()
  end)

  C:Listen("GUILD_TEXT_UPDATED", function() C:RefreshGuildPage() end)
end

function C:RefreshGuildPage()
  if not page then return end
  local motd = self:GetMOTD()
  page.motd.text:SetText(motd ~= "" and motd or "|cff8d93a0No message of the day.|r")
  page.motdEdit:SetShown(self:CanEditMOTD())
  local info = self:GetGuildInfoText()
  page.info.text:SetText(info ~= "" and info or "|cff8d93a0No guild information.|r")
  page.infoEdit:SetShown(self:CanEditGuildInfo())

  local canInvite = self:CanGuildAction("invite")
  page.inviteBtn:SetEnabled(canInvite)
  page.inviteNote:SetText(canInvite and "Click Invite, then press Enter in chat." or "Your rank can't invite players.")

  local g = self:Guild()
  local byRank, names = {}, {}
  if g then
    for _, rec in pairs(g.members) do
      local i = rec.rankIndex or 99
      byRank[i] = (byRank[i] or 0) + 1
      names[i] = names[i] or rec.rankName
    end
  end
  local idx = {}
  for i in pairs(byRank) do idx[#idx + 1] = i end
  table.sort(idx)
  local lines = {}
  local officerMax = self:OfficerRankMax()
  for _, i in ipairs(idx) do
    local tag = i <= officerMax and " |cffe0b252(officer)|r" or ""
    lines[#lines + 1] = (names[i] or ("Rank " .. i)) .. tag .. "  |cff8d93a0" .. byRank[i] .. "|r"
  end
  page.ranks:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff8d93a0Waiting for the roster.|r")
end

C:RegisterPage("guild", build, function() C:RefreshGuildPage() end)
C:On("GUILD_ROSTER_UPDATE", function() if page and page:IsShown() then C:RefreshGuildPage() end end)
