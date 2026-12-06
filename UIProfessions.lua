-- Charter: guild professions - who in the guild has each profession, their
-- skill and recipe counts, and what they can craft, filtered by quality.
-- Professions come from guildmates who run Charter and, for everyone else,
-- from Profession Master if it's installed (see Professions.lua).
local _, C = ...
local UI = C.UI
local col = UI.colors

local LIST_X, LIST_W = 24, 200
local AREA_X = LIST_X + LIST_W + 20
local ROW_W = 600
local GOLD, MUTED = "|cffe0b252", "|cff8d93a0"
local QUALITY_HEX = {
  [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000", [6] = "ff71d5ff",
}
-- the quality filters: label, the qualities each covers, colour
local FILTERS = {
  { key = "common",   label = "Common",   q = { 1 },    hex = "ffffffff" },
  { key = "uncommon", label = "Uncommon", q = { 2 },    hex = "ff1eff00" },
  { key = "rare",     label = "Rare",     q = { 3 },    hex = "ff0070dd" },
  { key = "epic",     label = "Epic",     q = { 4, 5 }, hex = "ffa335ee" },
  { key = "enchant",  label = "Enchants", q = { 6 },    hex = "ff71d5ff" },
}
local DEFAULT_FILTERS = { rare = true, epic = true }

local state = { prof = nil, search = "" }

-- which qualities are shown (saved); none ticked shows everything
local function filters()
  local s = C.db.settings
  if type(s.craftFilters) ~= "table" then
    s.craftFilters = {}
    for k, v in pairs(DEFAULT_FILTERS) do s.craftFilters[k] = v end
  end
  return s.craftFilters
end

local function allowedQualities()
  local f, allowed, any = filters(), {}, false
  for _, def in ipairs(FILTERS) do
    if f[def.key] then
      any = true
      for _, q in ipairs(def.q) do allowed[q] = true end
    end
  end
  if not any then
    for _, def in ipairs(FILTERS) do for _, q in ipairs(def.q) do allowed[q] = true end end
  end
  return allowed, any
end
local page
local profButtons, rows = {}, {}

local function craftText(craft)
  return "|c" .. (QUALITY_HEX[craft.q] or "ffffffff") .. craft.n .. "|r"
end

-- Every (character, profession) pair to show, best crafters first.
local function collect()
  local g = C:Guild()
  local list, counts, hidden = {}, {}, 0
  if not g then return list, counts, hidden end
  local query = state.search:lower()
  local allowed = allowedQualities()
  for _, rec in pairs(g.members) do
    for _, p in ipairs(C:Professions(rec)) do
      counts[p.name] = (counts[p.name] or 0) + 1
      local crafts = {}
      for _, id in ipairs(p.crafts or {}) do
        local craft = C:PMCraft(id)
        if craft and allowed[craft.q] then crafts[#crafts + 1] = craft end
      end
      local show
      if query ~= "" then
        -- searching looks through every profession: names, professions and crafts
        if C.DisplayName(rec.name):lower():find(query, 1, true) or p.name:lower():find(query, 1, true) then
          show = true
        else
          local matching = {}
          for _, craft in ipairs(crafts) do
            if craft.n:lower():find(query, 1, true) then matching[#matching + 1] = craft end
          end
          if #matching > 0 then crafts, show = matching, true end
        end
      else
        show = p.name == state.prof
      end
      -- with Profession Master data, hide people with nothing of the chosen quality
      if show and #crafts == 0 and p.crafts then
        show = false
        hidden = hidden + 1
      end
      if show then list[#list + 1] = { rec = rec, prof = p, crafts = crafts } end
    end
  end
  table.sort(list, function(a, b)
    if #a.crafts ~= #b.crafts then return #a.crafts > #b.crafts end
    if (a.prof.rank or 0) ~= (b.prof.rank or 0) then return (a.prof.rank or 0) > (b.prof.rank or 0) end
    return C.NameKey(a.rec.name) < C.NameKey(b.rec.name)
  end)
  return list, counts, hidden
end

local function showTooltip(row)
  local item = row.item
  if not item then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local r, g, b = C.ClassColor(item.rec.class)
  GameTooltip:AddLine(C.DisplayName(item.rec.name), r, g, b)
  GameTooltip:AddLine(item.prof.name, 0.88, 0.70, 0.32)
  for i, craft in ipairs(item.crafts) do
    if i > 40 then
      GameTooltip:AddLine("and " .. (#item.crafts - 40) .. " more", 0.55, 0.58, 0.63)
      break
    end
    GameTooltip:AddLine(craftText(craft))
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click to open their card · right-click for options", 0.55, 0.58, 0.63)
  GameTooltip:AddLine("Hover an icon for the item · shift-click it to link in chat", 0.55, 0.58, 0.63)
  GameTooltip:Show()
end

local ICON, GAP = 30, 4           -- craft icons: size and spacing
local ICON_LINES = 2              -- the rest are behind a "+N" tile
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local function hexColor(hex)
  return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

-- The bare link ("item:123:...") inside a coloured chat link.
local function linkTarget(link)
  return type(link) == "string" and link:match("|H(.-)|h") or nil
end

local function rowClick(row, button)
  if not row.item then return end
  if button == "RightButton" then
    C:ShowNameMenu(row, row.item.rec, row.item.rec.name)
  else
    C:OpenMember(row.item.rec)
  end
end

-- One craft icon: quality border, item tooltip on hover, shift-click to link.
local function makeIcon(row)
  local b = CreateFrame("Button", nil, row)
  b:SetSize(ICON, ICON)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.border = b:CreateTexture(nil, "BACKGROUND")
  b.border:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.more = UI.Text(b, 12, col.text)
  b.more:SetPoint("CENTER")
  b:SetScript("OnEnter", function(self)
    self:GetParent():GetScript("OnEnter")(self:GetParent())
    if self.craft then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local target = linkTarget(self.craft.l) or linkTarget(self.craft.s)
      if not (target and pcall(GameTooltip.SetHyperlink, GameTooltip, target)) then
        GameTooltip:AddLine("|c" .. (QUALITY_HEX[self.craft.q] or "ffffffff") .. self.craft.n .. "|r")
      end
      GameTooltip:AddLine("Shift-click to link it in chat", 0.55, 0.58, 0.63)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self:GetParent():GetScript("OnLeave")(self:GetParent())
  end)
  b:SetScript("OnClick", function(self, button)
    if self.craft and IsShiftKeyDown() then
      local link = self.craft.l or self.craft.s
      local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
      if link and insert then insert(link) end
      return
    end
    rowClick(self:GetParent(), button)
  end)
  return b
end

local function makeRow(parent)
  local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
  r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  r:SetBackdropColor(col.panel[1], col.panel[2], col.panel[3], 1)
  r:SetBackdropBorderColor(col.border[1], col.border[2], col.border[3], 1)
  r:SetWidth(ROW_W)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- online marker, name on the left, details on the right
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetSize(6, 6)
  r.dot:SetPoint("TOPLEFT", 12, -15)
  r.dot:SetColorTexture(0.5, 0.82, 0.55, 1)
  r.name = UI.Text(r, 14)
  r.name:SetPoint("TOPLEFT", 24, -10)
  r.detail = UI.Text(r, 11, col.muted)
  r.detail:SetPoint("TOPRIGHT", -12, -12)
  r.detail:SetJustifyH("RIGHT")
  r.note = UI.Text(r, 12, col.muted)
  r.note:SetPoint("TOPLEFT", 12, -36)
  r.icons = {}
  r:SetScript("OnEnter", function(self)
    self:SetBackdropColor(col.hover[1], col.hover[2], col.hover[3], 1)
    showTooltip(self)
  end)
  r:SetScript("OnLeave", function(self)
    self:SetBackdropColor(col.panel[1], col.panel[2], col.panel[3], 1)
    GameTooltip:Hide()
  end)
  r:SetScript("OnClick", rowClick)
  return r
end

local function fillRow(r, item, searching, rowW)
  r.item = item
  local rec, p = item.rec, item.prof
  r.dot:SetShown(rec.online and true or false)
  r.name:ClearAllPoints()
  r.name:SetPoint("TOPLEFT", rec.online and 24 or 12, -10)
  r.name:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r"
    .. (searching and ("  " .. GOLD .. p.name .. "|r") or ""))
  local detail = {}
  if p.rank then detail[#detail + 1] = "skill " .. p.rank .. (p.max and p.max > 0 and ("/" .. p.max) or "") end
  if p.recipes then detail[#detail + 1] = p.recipes .. (p.recipes == 1 and " recipe" or " recipes") end
  detail[#detail + 1] = rec.online and "|cff7fd18bonline|r" or ("seen " .. C.Ago(rec.lastOnline))
  r.detail:SetText(table.concat(detail, "  ·  "))

  local crafts = item.crafts
  local perLine = math.max(1, math.floor((rowW - 24 + GAP) / (ICON + GAP)))
  local slots = perLine * ICON_LINES
  local shown = #crafts > slots and (slots - 1) or #crafts
  for i = 1, math.max(#r.icons, shown + 1) do
    local b = r.icons[i]
    if i <= shown or (i == shown + 1 and #crafts > shown) then
      b = b or makeIcon(r)
      r.icons[i] = b
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 12 + ((i - 1) % perLine) * (ICON + GAP), -36 - math.floor((i - 1) / perLine) * (ICON + GAP))
      if i <= shown then
        local craft = crafts[i]
        b.craft = craft
        b.icon:SetTexture(craft.i or QUESTION)
        b.icon:Show()
        b.more:SetText("")
        b.border:SetColorTexture(hexColor(QUALITY_HEX[craft.q] or "ff808080"))
      else
        b.craft = nil   -- the "+N" tile: hover shows the whole list
        b.icon:Hide()
        b.more:SetText("+" .. (#crafts - shown))
        b.border:SetColorTexture(col.well[1], col.well[2], col.well[3], 1)
      end
      b:Show()
    elseif b then
      b:Hide()
      b.craft = nil
    end
  end

  local h
  if #crafts == 0 then
    r.note:SetText(C:PMEntry(rec) and "Nothing of the chosen quality." or "Crafts unknown: Profession Master has no data for them.")
    r.note:Show()
    h = 36 + 22
  else
    r.note:Hide()
    local lines = math.ceil(math.min(#crafts, slots) / perLine)
    h = 36 + lines * (ICON + GAP) + 8
  end
  r:SetHeight(h)
  return h
end

local function build(p)
  page = p

  local title = UI.Text(p, 11, col.gold)
  title:SetPoint("TOPLEFT", LIST_X, -20)
  title:SetText("GUILD PROFESSIONS")

  p.listHolder = CreateFrame("Frame", nil, p)
  p.listHolder:SetPoint("TOPLEFT", LIST_X, -40)
  p.listHolder:SetSize(LIST_W, 400)

  p.source = UI.Text(p, 11, col.muted)
  p.source:SetPoint("BOTTOMLEFT", LIST_X, 20)
  p.source:SetWidth(LIST_W)
  p.source:SetWordWrap(true)
  p.source:SetJustifyV("BOTTOM")

  p.search = UI.EditBox(p, 240, 26)
  p.search:SetPoint("TOPLEFT", AREA_X, -14)
  p.search.placeholder:SetText("Search names, professions or crafts")
  p.search.edit:SetScript("OnTextChanged", function(self)
    p.search.placeholder:SetShown(self:GetText() == "")
    state.search = C.Clean(self:GetText(), 40) or ""
    C:RefreshProfessionsPage()
  end)
  p.search.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  -- quality filters: click to show or hide that quality
  p.filterButtons = {}
  local prev
  for _, def in ipairs(FILTERS) do
    local b = UI.Button(p, "|c" .. def.hex .. def.label .. "|r", 74, 26, "chip")
    b:SetWidth(math.max(60, math.ceil(b.text:GetStringWidth()) + 20))
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", p.search, "RIGHT", 12, 0) end
    b:SetScript("OnClick", function()
      local f = filters()
      f[def.key] = not f[def.key] or nil
      C:RefreshProfessionsPage()
    end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine("Show " .. def.label:lower() .. (def.key == "enchant" and "" or " crafts"))
      GameTooltip:AddLine("Click to turn on or off. With none on, everything shows.", 0.55, 0.58, 0.63, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.filterButtons[def.key] = b
    prev = b
  end

  p.summary = UI.Text(p, 11, col.muted)
  p.summary:SetPoint("TOPLEFT", AREA_X, -48)

  local scroll = CreateFrame("ScrollFrame", "CharterProfessionsScroll", p, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", AREA_X, -68)
  scroll:SetPoint("BOTTOMRIGHT", -34, 16)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(ROW_W, 10)
  scroll:SetScrollChild(child)
  p.scroll, p.child = scroll, child

  p.empty = UI.Text(child, 12, col.muted)
  p.empty:SetPoint("TOPLEFT", 4, -8)
  p.empty:SetWidth(ROW_W - 8)
  p.empty:SetWordWrap(true)
  p.empty:SetJustifyV("TOP")
end

local function profButton(i)
  local b = profButtons[i]
  if b then return b end
  b = UI.Button(page.listHolder, "", LIST_W, 26, "chip")
  b:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
  b.text:ClearAllPoints()
  b.text:SetPoint("LEFT", 10, 0)
  b.text:SetJustifyH("LEFT")
  b.count = UI.Text(b, 11, col.muted)
  b.count:SetPoint("RIGHT", -10, 0)
  b:SetScript("OnClick", function(self)
    state.prof = self.prof
    if state.search ~= "" then page.search.edit:SetText("") end
    C:RefreshProfessionsPage()
    page.scroll:SetVerticalScroll(0)
  end)
  profButtons[i] = b
  return b
end

function C:RefreshProfessionsPage()
  if not page then return end
  local names = self:GuildProfessionNames()
  if not state.prof or not tContains(names, state.prof) then state.prof = names[1] end
  local list, counts, hidden = collect()
  local f = filters()
  for key, b in pairs(page.filterButtons) do UI.SetActive(b, f[key] and true or false) end

  for i, name in ipairs(names) do
    local b = profButton(i)
    b.prof = name
    b.text:SetText(name)
    b.count:SetText(counts[name] or 0)
    UI.SetActive(b, state.search == "" and name == state.prof)
    b:Show()
  end
  for i = #names + 1, #profButtons do profButtons[i]:Hide() end

  local searching = state.search ~= ""
  -- rows fill the width, which changes when the window is resized
  local rowW = math.max(400, math.floor((page.scroll:GetWidth() or ROW_W) - 4))
  page.child:SetWidth(rowW)
  page.empty:SetWidth(rowW - 8)
  local y = 0
  for i, item in ipairs(list) do
    local r = rows[i] or makeRow(page.child)
    rows[i] = r
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetWidth(rowW)
    y = y + fillRow(r, item, searching, rowW) + 6
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide(); rows[i].item = nil end
  page.child:SetHeight(math.max(y, 10))

  local craftCount = 0
  for _, item in ipairs(list) do craftCount = craftCount + #item.crafts end
  local _, filtered = allowedQualities()
  local extra = (filtered and hidden > 0) and (" · " .. hidden .. " more with none of the chosen quality") or ""
  if searching then
    page.summary:SetText(MUTED .. #list .. (#list == 1 and " match" or " matches") .. extra .. "|r")
  elseif state.prof then
    page.summary:SetText(GOLD .. state.prof .. "|r" .. MUTED .. " · " .. #list
      .. (#list == 1 and " member" or " members") .. " · " .. craftCount
      .. (craftCount == 1 and " craft" or " crafts") .. extra .. "|r")
  else
    page.summary:SetText("")
  end

  page.empty:SetShown(#list == 0)
  if #names == 0 then
    page.empty:SetText("No professions known yet. They come from guildmates who run Charter"
      .. (rawget(_G, "PM_Data") and ", and from Profession Master once you've logged in with it." or ", and from Profession Master if you install it."))
  elseif searching then
    page.empty:SetText("Nobody matches \"" .. state.search .. "\". Search looks at names, professions and crafts of the chosen qualities.")
  else
    page.empty:SetText("Nobody with " .. tostring(state.prof) .. " has crafts of the chosen quality. Turn on another filter above.")
  end

  local g = self:Guild()
  local pmLine = g and g.pmScanned and ("Profession Master read " .. self.Ago(g.pmScanned) .. ".") or
    (rawget(_G, "PM_Data") and "Profession Master: read at your next login." or "Install Profession Master to see guildmates' recipes.")
  page.source:SetText("Crafts come from Profession Master. Skill levels come from guildmates who run Charter.\n\n" .. pmLine)
end

C:RegisterPage("professions", build, function() C:RefreshProfessionsPage() end)
