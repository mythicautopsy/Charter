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

-- Rows: one line per person (name, skill, recipes, crafts by quality, last
-- seen). Click a line to open their crafts underneath as a tidy list; hover a
-- craft for the item, shift-click to link it in chat.
local LINE_H = 26                -- a member's line
local CRAFT_H, CRAFT_W = 18, 210 -- one craft in the open list
local MAX_OPEN = 36              -- crafts listed when open; the rest are counted
local QUALITY_SHOWN = { 5, 4, 3, 6, 2, 1 }   -- order of the per-quality counts

state.open = {}

-- column positions from the right edge of a row
local COLS = {
  skill   = { right = 330, w = 60,  label = "Skill" },
  recipes = { right = 260, w = 60,  label = "Recipes" },
  crafts  = { right = 100, w = 150, label = "Crafts" },
  seen    = { right = 12,  w = 80,  label = "Seen" },
}

local function linkTarget(link)
  return type(link) == "string" and link:match("|H(.-)|h") or nil
end

local function openKey(item) return item.rec.guid .. ":" .. item.prof.name end

local function makeCraftLine(row)
  local b = CreateFrame("Button", nil, row)
  b:SetSize(CRAFT_W, CRAFT_H)
  b.text = UI.Text(b, 12)
  b.text:SetPoint("LEFT")
  b.text:SetPoint("RIGHT")
  b.text:SetWordWrap(false)
  b:SetScript("OnEnter", function(self)
    if not self.craft then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local target = linkTarget(self.craft.l) or linkTarget(self.craft.s)
    if not (target and pcall(GameTooltip.SetHyperlink, GameTooltip, target)) then
      GameTooltip:AddLine(craftText(self.craft))
    end
    GameTooltip:AddLine("Shift-click to link it in chat", 0.55, 0.58, 0.63)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    if self.craft and IsShiftKeyDown() then
      local link = self.craft.l or self.craft.s
      local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
      if link and insert then insert(link) end
    end
  end)
  return b
end

local function makeRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r.line = CreateFrame("Button", nil, r)
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(LINE_H)
  r.line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.hover = r.line:CreateTexture(nil, "BACKGROUND", nil, 1)
  r.hover:SetAllPoints()
  r.hover:SetColorTexture(col.hover[1], col.hover[2], col.hover[3], 1)
  r.hover:Hide()
  r.sep = r:CreateTexture(nil, "BORDER")
  r.sep:SetPoint("BOTTOMLEFT")
  r.sep:SetPoint("BOTTOMRIGHT")
  r.sep:SetHeight(1)
  r.sep:SetColorTexture(col.border[1], col.border[2], col.border[3], 0.6)
  r.arrow = UI.Text(r.line, 11, col.muted)
  r.arrow:SetPoint("LEFT", 8, 0)
  r.name = UI.Text(r.line, 13)
  r.name:SetPoint("LEFT", 24, 0)
  r.name:SetWordWrap(false)
  r.cols = {}
  for key, c in pairs(COLS) do
    local t = UI.Text(r.line, 12, key == "seen" and col.muted or col.soft)
    t:SetWidth(c.w)
    t:SetJustifyH("RIGHT")
    t:SetPoint("RIGHT", r.line, "RIGHT", -c.right, 0)
    r.cols[key] = t
  end
  r.name:SetPoint("RIGHT", r.cols.skill, "LEFT", -8, 0)
  r.name:SetJustifyH("LEFT")
  r.note = UI.Text(r, 12, col.muted)
  r.note:SetPoint("TOPLEFT", 24, -LINE_H - 2)
  r.lines = {}
  r.line:SetScript("OnEnter", function(self)
    r.hover:Show()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Click to " .. (r.isOpen and "hide" or "show") .. " their crafts")
    GameTooltip:AddLine("Right-click for whisper, invite and more", 0.55, 0.58, 0.63)
    GameTooltip:Show()
  end)
  r.line:SetScript("OnLeave", function() r.hover:Hide(); GameTooltip:Hide() end)
  r.line:SetScript("OnClick", function(_, button)
    if not r.item then return end
    if button == "RightButton" then
      C:ShowNameMenu(r.line, r.item.rec, r.item.rec.name)
      return
    end
    local key = openKey(r.item)
    state.open[key] = not state.open[key] or nil
    C:RefreshProfessionsPage()
  end)
  return r
end

-- craft counts per quality, each in its quality colour ("1 · 12" = 1 epic, 12 rare)
local function craftCounts(crafts)
  local n = {}
  for _, c in ipairs(crafts) do n[c.q] = (n[c.q] or 0) + 1 end
  local parts = {}
  for _, q in ipairs(QUALITY_SHOWN) do
    if n[q] then parts[#parts + 1] = "|c" .. QUALITY_HEX[q] .. n[q] .. "|r" end
  end
  return #parts > 0 and table.concat(parts, MUTED .. " · |r") or (MUTED .. "-|r")
end

local function fillRow(r, item, searching, rowW, index)
  r.item = item
  local rec, p = item.rec, item.prof
  local open = state.open[openKey(item)] and true or false
  r.isOpen = open
  -- zebra stripes keep long lists easy to follow
  r.bg:SetColorTexture(col.panel[1], col.panel[2], col.panel[3], index % 2 == 0 and 0.55 or 0.25)
  r.arrow:SetText(#item.crafts > 0 and (open and "-" or "+") or "")
  local name = "|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r"
  r.name:SetText(name .. (searching and ("  " .. GOLD .. p.name .. "|r") or ""))
  r.name:SetAlpha(rec.online and 1 or 0.7)
  r.cols.skill:SetText(p.rank and (p.rank .. (p.max and p.max > 0 and ("/" .. p.max) or "")) or (MUTED .. "-|r"))
  r.cols.recipes:SetText(p.recipes or (MUTED .. "-|r"))
  r.cols.crafts:SetText(craftCounts(item.crafts))
  r.cols.seen:SetText(rec.online and "|cff7fd18bonline|r" or C.Ago(rec.lastOnline))

  -- the open list: crafts in columns, best first
  local shown = open and math.min(#item.crafts, MAX_OPEN) or 0
  local perCol = 0
  if shown > 0 then
    local columns = math.max(1, math.floor((rowW - 36) / CRAFT_W))
    perCol = math.ceil(shown / columns)
  end
  for i = 1, math.max(#r.lines, shown) do
    local b = r.lines[i]
    if i <= shown then
      b = b or makeCraftLine(r)
      r.lines[i] = b
      local c = item.crafts[i]
      b.craft = c
      b.text:SetText(craftText(c))
      b:ClearAllPoints()
      local column, line = math.floor((i - 1) / perCol), (i - 1) % perCol
      b:SetPoint("TOPLEFT", 24 + column * CRAFT_W, -LINE_H - 4 - line * CRAFT_H)
      b:Show()
    elseif b then
      b:Hide()
      b.craft = nil
    end
  end
  local h = LINE_H
  local more = open and (#item.crafts - shown) or 0
  if open and more > 0 then
    r.note:SetText(more .. " more not listed: turn off a filter or search to narrow it down.")
    r.note:ClearAllPoints()
    r.note:SetPoint("TOPLEFT", 24, -LINE_H - 4 - perCol * CRAFT_H - 2)
    r.note:Show()
    h = h + perCol * CRAFT_H + 28
  elseif open and #item.crafts == 0 then
    r.note:SetText(C:PMEntry(rec) and "Nothing of the chosen quality." or "Crafts unknown: Profession Master has no data for them.")
    r.note:ClearAllPoints()
    r.note:SetPoint("TOPLEFT", 24, -LINE_H - 2)
    r.note:Show()
    h = h + 22
  else
    r.note:Hide()
    if shown > 0 then h = h + perCol * CRAFT_H + 10 end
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

  -- column headings over the list
  p.header = CreateFrame("Frame", nil, p)
  p.header:SetPoint("TOPLEFT", AREA_X, -66)
  p.header:SetPoint("RIGHT", p, "RIGHT", -34, 0)
  p.header:SetHeight(18)
  local nameHead = UI.Text(p.header, 11, col.muted)
  nameHead:SetPoint("LEFT", 24, 0)
  nameHead:SetText("Name")
  for _, c in pairs(COLS) do
    local t = UI.Text(p.header, 11, col.muted)
    t:SetWidth(c.w)
    t:SetJustifyH("RIGHT")
    t:SetPoint("RIGHT", p.header, "RIGHT", -c.right - 4, 0)
    t:SetText(c.label)
  end

  local scroll = CreateFrame("ScrollFrame", "CharterProfessionsScroll", p, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", AREA_X, -86)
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
  local rowW = math.max(520, math.floor((page.scroll:GetWidth() or ROW_W) - 4))
  page.child:SetWidth(rowW)
  page.empty:SetWidth(rowW - 8)
  local y = 0
  for i, item in ipairs(list) do
    local r = rows[i] or makeRow(page.child)
    rows[i] = r
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetWidth(rowW)
    y = y + fillRow(r, item, searching, rowW, i)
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
