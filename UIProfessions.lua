-- Charter: guild professions. Left: the professions in the guild. Middle:
-- the members with the chosen profession (or everyone matching a search).
-- Right: every recipe of the member you click, grouped by quality. Recipes
-- come from Profession Master (see Professions.lua); skill levels from
-- guildmates who run Charter.
local _, C = ...
local UI = C.UI
local col = UI.colors

local LIST_X, LIST_W = 24, 200          -- profession list
local AREA_X = LIST_X + LIST_W + 20     -- search, members and recipes
local MEMBERS_W = 290                   -- member list (including its scroll bar)
local LINE_H = 26                       -- a member line
local RECIPE_H = 18                     -- a recipe line
local GOLD, MUTED = "|cffe0b252", "|cff8d93a0"

local QUALITY_HEX = {
  [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000", [6] = "ff71d5ff",
}
-- recipe groups in the right-hand panel, best first
local GROUPS = {
  { label = "Legendary", q = 5 }, { label = "Epic", q = 4 }, { label = "Rare", q = 3 },
  { label = "Enchants", q = 6 }, { label = "Uncommon", q = 2 }, { label = "Common", q = 1 },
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

local COOLDOWN_VIEW = "\1cooldowns"   -- the "Cooldowns" entry in the profession list
local state = { prof = nil, search = "", selected = nil }
local page
local profButtons, rows, recipeLines, groupHeads = {}, {}, {}, {}

-- Filters --------------------------------------------------------------------------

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

local function craftText(craft)
  return "|c" .. (QUALITY_HEX[craft.q] or "ffffffff") .. craft.n .. "|r"
end

local function linkTarget(link)
  return type(link) == "string" and link:match("|H(.-)|h") or nil
end

local function itemKey(item) return item.rec.guid .. ":" .. item.prof.name end

-- Data -------------------------------------------------------------------------------

-- Every (character, profession) pair to list, best crafters first. Each item
-- has all its crafts (for the recipe panel) and those of the chosen quality.
local function collect()
  local g = C:Guild()
  local list, counts, hidden = {}, {}, 0
  if not g then return list, counts, hidden end
  local query = state.search:lower()
  local allowed = allowedQualities()
  if query == "" and state.prof == COOLDOWN_VIEW then
    -- everyone with a key cooldown: ready first, then the soonest
    for _, rec in pairs(g.members) do
      local cds = C:Cooldowns(rec)
      if #cds > 0 then
        list[#list + 1] = { rec = rec, prof = { name = "Cooldowns" }, all = {}, crafts = {}, cds = cds, cdView = true }
      end
    end
    table.sort(list, function(a, b)
      local ca, cb = a.cds[1], b.cds[1]
      if ca.ready ~= cb.ready then return ca.ready end
      if ca.at ~= cb.at then return ca.at < cb.at end
      return C.NameKey(a.rec.name) < C.NameKey(b.rec.name)
    end)
    for _, rec in pairs(g.members) do
      for _, p in ipairs(C:Professions(rec)) do counts[p.name] = (counts[p.name] or 0) + 1 end
    end
    return list, counts, hidden
  end
  for _, rec in pairs(g.members) do
    for _, p in ipairs(C:Professions(rec)) do
      counts[p.name] = (counts[p.name] or 0) + 1
      local all, chosen = {}, {}
      for _, id in ipairs(p.crafts or {}) do
        local craft = C:PMCraft(id)
        if craft then
          all[#all + 1] = craft
          if allowed[craft.q] then chosen[#chosen + 1] = craft end
        end
      end
      local show, matches
      if query ~= "" then
        -- searching looks through every profession and every recipe, whatever
        -- the quality filters say: who can make it?
        matches = {}
        for _, craft in ipairs(all) do
          if craft.n:lower():find(query, 1, true) then matches[#matches + 1] = craft end
        end
        show = #matches > 0 or C.DisplayName(rec.name):lower():find(query, 1, true)
          or p.name:lower():find(query, 1, true)
        if #matches > 0 then chosen = matches end
      else
        show = p.name == state.prof
        -- with Profession Master data, leave out people with nothing of the chosen quality
        if show and #chosen == 0 and #all > 0 then
          show = false
          hidden = hidden + 1
        end
      end
      if show then
        list[#list + 1] = { rec = rec, prof = p, all = all, crafts = chosen, matches = matches and #matches > 0 and matches or nil }
      end
    end
  end
  table.sort(list, function(a, b)
    if #a.crafts ~= #b.crafts then return #a.crafts > #b.crafts end
    if (a.prof.rank or 0) ~= (b.prof.rank or 0) then return (a.prof.rank or 0) > (b.prof.rank or 0) end
    return C.NameKey(a.rec.name) < C.NameKey(b.rec.name)
  end)
  return list, counts, hidden
end

-- counts of the chosen crafts per quality, each in its colour ("1 · 12")
local function craftCounts(crafts)
  local n = {}
  for _, c in ipairs(crafts) do n[c.q] = (n[c.q] or 0) + 1 end
  local parts = {}
  for _, grp in ipairs(GROUPS) do
    if n[grp.q] then parts[#parts + 1] = "|c" .. QUALITY_HEX[grp.q] .. n[grp.q] .. "|r" end
  end
  return table.concat(parts, MUTED .. " · |r")
end

-- Member list ------------------------------------------------------------------------

local function makeRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(LINE_H)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.mark = r:CreateTexture(nil, "ARTWORK")     -- gold bar on the selected member
  r.mark:SetPoint("TOPLEFT")
  r.mark:SetPoint("BOTTOMLEFT")
  r.mark:SetWidth(3)
  r.mark:SetColorTexture(col.gold[1], col.gold[2], col.gold[3], 1)
  r.name = UI.Text(r, 13)
  r.name:SetPoint("LEFT", 12, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.right = UI.Text(r, 12, col.soft)
  r.right:SetPoint("RIGHT", -10, 0)
  r.right:SetJustifyH("RIGHT")
  r.right:SetWordWrap(false)
  r.name:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
  r:SetScript("OnEnter", function(self)
    if not self.selected then self.bg:SetColorTexture(col.hover[1], col.hover[2], col.hover[3], 1) end
  end)
  r:SetScript("OnLeave", function(self) self:Paint() end)
  -- background: selected, or zebra stripes so long lists are easy to follow
  function r:Paint()
    if self.selected then
      self.bg:SetColorTexture(col.hover[1], col.hover[2], col.hover[3], 1)
    else
      self.bg:SetColorTexture(col.panel[1], col.panel[2], col.panel[3], (self.index or 1) % 2 == 0 and 0.6 or 0.2)
    end
  end
  r:SetScript("OnClick", function(self, button)
    if not self.item then return end
    if button == "RightButton" then
      C:ShowNameMenu(self, self.item.rec, self.item.rec.name)
      return
    end
    state.selected = itemKey(self.item)
    C:RefreshProfessionsPage()
  end)
  return r
end

local function fillRow(r, item, searching, index, selected)
  r.item, r.selected, r.index = item, selected, index
  local rec = item.rec
  r:Paint()
  r.mark:SetShown(selected)
  r.name:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r"
    .. (searching and (MUTED .. "  " .. item.prof.name .. "|r") or ""))
  r.name:SetAlpha(rec.online and 1 or 0.65)
  if item.cdView then
    local first, more = item.cds[1], #item.cds - 1
    r.right:SetText(first.name .. "  " .. C.CooldownText(first) .. (more > 0 and (MUTED .. " +" .. more .. "|r") or ""))
  elseif item.matches then
    -- the recipe they can make, plus how many more matched
    local more = #item.matches - 1
    r.right:SetText(craftText(item.matches[1]) .. (more > 0 and (MUTED .. " +" .. more .. "|r") or ""))
  else
    r.right:SetText(craftCounts(item.crafts))
  end
end

-- Recipe panel -----------------------------------------------------------------------

local function makeRecipeLine(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(RECIPE_H)
  b.text = UI.Text(b, 12)
  b.text:SetPoint("LEFT", 4, 0)
  b.text:SetPoint("RIGHT", -4, 0)
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(col.hover[1], col.hover[2], col.hover[3], 1)
  b.hl:Hide()
  b:SetScript("OnEnter", function(self)
    self.hl:Show()
    if not self.craft then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local target = linkTarget(self.craft.l) or linkTarget(self.craft.s)
    if not (target and pcall(GameTooltip.SetHyperlink, GameTooltip, target)) then
      GameTooltip:AddLine(craftText(self.craft))
    end
    GameTooltip:AddLine("Shift-click to link it in chat", 0.55, 0.58, 0.63)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    if self.craft and IsShiftKeyDown() then
      local link = self.craft.l or self.craft.s
      local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
      if link and insert then insert(link) end
    end
  end)
  return b
end

local function fillRecipes(item)
  local d = page.detail
  for _, b in ipairs(recipeLines) do b:Hide(); b.craft = nil end
  for _, h in ipairs(groupHeads) do h:Hide() end
  if not item then
    d.title:SetText("")
    d.sub:SetText("")
    d.hint:SetText(MUTED .. "Click a member to see all their recipes.|r")
    d.hint:Show()
    d.child:SetHeight(10)
    return
  end
  local rec, p = item.rec, item.prof
  d.title:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r")
  local sub = { GOLD .. p.name .. "|r" }
  if p.rank then sub[#sub + 1] = "skill " .. p.rank .. (p.max and p.max > 0 and ("/" .. p.max) or "") end
  if p.recipes then sub[#sub + 1] = p.recipes .. (p.recipes == 1 and " recipe" or " recipes") end
  sub[#sub + 1] = rec.online and "|cff7fd18bonline|r" or ("seen " .. C.Ago(rec.lastOnline))
  d.sub:SetText(table.concat(sub, MUTED .. " · |r"))

  -- their cooldowns: all of them in the Cooldowns view, otherwise this profession's
  local cds = {}
  for _, cd in ipairs(item.cds or C:Cooldowns(rec)) do
    if item.cdView or cd.prof == p.name then cds[#cds + 1] = cd end
  end
  if item.cdView then
    d.sub:SetText(GOLD .. "Cooldowns|r" .. MUTED .. " · |r" .. (rec.online and "|cff7fd18bonline|r" or ("seen " .. C.Ago(rec.lastOnline))))
  end
  if #item.all == 0 and #cds == 0 then
    d.hint:SetText(MUTED .. (C:PMEntry(rec) and "No recipes recorded." or "Recipes unknown: Profession Master has no data for them.") .. "|r")
    d.hint:Show()
    d.child:SetHeight(10)
    return
  end
  d.hint:Hide()

  -- group the recipes by quality, best first
  local byQ = {}
  for _, craft in ipairs(item.all) do
    byQ[craft.q] = byQ[craft.q] or {}
    table.insert(byQ[craft.q], craft)
  end
  local w = d.child:GetWidth()
  local y, li, hi = 0, 0, 0
  -- what you searched for comes first
  local groups = {}
  if #cds > 0 then groups[#groups + 1] = { label = #cds == 1 and "Cooldown" or "Cooldowns", cds = cds } end
  if item.matches then groups[#groups + 1] = { label = "Matches your search", list = item.matches } end
  for _, grp in ipairs(GROUPS) do
    if byQ[grp.q] then groups[#groups + 1] = { label = grp.label, q = grp.q, list = byQ[grp.q] } end
  end
  for _, grp in ipairs(groups) do
    local list = grp.list or grp.cds
    if list then
      if grp.list then table.sort(list, function(a, b) return a.n < b.n end) end
      hi = hi + 1
      local h = groupHeads[hi]
      if not h then
        h = UI.Text(d.child, 11, col.muted)
        groupHeads[hi] = h
      end
      if hi > 1 then y = y + 8 end
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", 4, -y)
      h:SetText((grp.q and ("|c" .. QUALITY_HEX[grp.q]) or GOLD) .. grp.label:upper() .. "|r" .. MUTED .. "  " .. #list .. "|r")
      h:Show()
      y = y + 18
      for _, craft in ipairs(list) do
        li = li + 1
        local b = recipeLines[li]
        if not b then
          b = makeRecipeLine(d.child)
          recipeLines[li] = b
        end
        if grp.cds then
          b.craft = nil
          b.text:SetText(craft.name .. MUTED .. " (" .. craft.prof .. ")|r   " .. C.CooldownText(craft)
            .. (craft.ready and "" or (MUTED .. "  " .. date("%a %H:%M", craft.at) .. "|r")))
        else
          b.craft = craft
          b.text:SetText(craftText(craft))
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetWidth(w)
        b:Show()
        y = y + RECIPE_H
      end
    end
  end
  d.child:SetHeight(math.max(y + 8, 10))
end

-- Page -------------------------------------------------------------------------------

local function build(p)
  page = p

  local title = UI.Text(p, 11, col.gold)
  title:SetPoint("TOPLEFT", LIST_X, -20)
  title:SetText("GUILD PROFESSIONS")

  p.listHolder = CreateFrame("Frame", nil, p)
  p.listHolder:SetPoint("TOPLEFT", LIST_X, -40)
  p.listHolder:SetSize(LIST_W, 400)

  -- key cooldowns (transmutes, Mooncloth, Salt Shaker), below the professions
  p.cdButton = UI.Button(p.listHolder, "Cooldowns", LIST_W, 26, "chip")
  p.cdButton.text:ClearAllPoints()
  p.cdButton.text:SetPoint("LEFT", 10, 0)
  p.cdButton.text:SetJustifyH("LEFT")
  p.cdButton.count = UI.Text(p.cdButton, 11, col.muted)
  p.cdButton.count:SetPoint("RIGHT", -10, 0)
  p.cdButton:SetScript("OnClick", function()
    state.prof = COOLDOWN_VIEW
    state.selected = nil
    if state.search ~= "" then page.search.edit:SetText("") end
    C:RefreshProfessionsPage()
    page.scroll:SetVerticalScroll(0)
  end)
  p.cdButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Key profession cooldowns")
    GameTooltip:AddLine("Transmutes, Mooncloth and Salt Shaker: who has them and when they're ready. From Profession Master, updated when they open their profession window.", 0.55, 0.58, 0.63, true)
    GameTooltip:Show()
  end)
  p.cdButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  p.source = UI.Text(p, 11, col.muted)
  p.source:SetPoint("BOTTOMLEFT", LIST_X, 20)
  p.source:SetWidth(LIST_W)
  p.source:SetWordWrap(true)
  p.source:SetJustifyV("BOTTOM")

  p.search = UI.EditBox(p, 240, 26)
  p.search:SetPoint("TOPLEFT", AREA_X, -14)
  p.search.placeholder:SetText("Search a recipe, name or profession")
  p.search.edit:SetScript("OnTextChanged", function(self)
    p.search.placeholder:SetShown(self:GetText() == "")
    state.search = C.Clean(self:GetText(), 40) or ""
    C:RefreshProfessionsPage()
  end)
  p.search.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  UI.AddClear(p.search)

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
      GameTooltip:AddLine("Show members with " .. def.label:lower() .. (def.key == "enchant" and "" or " crafts"))
      GameTooltip:AddLine("Click to turn on or off. With none on, everyone shows.", 0.55, 0.58, 0.63, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.filterButtons[def.key] = b
    prev = b
  end

  p.summary = UI.Text(p, 11, col.muted)
  p.summary:SetPoint("TOPLEFT", AREA_X, -50)
  p.summary:SetWidth(MEMBERS_W)
  p.summary:SetWordWrap(false)

  -- members
  local scroll = CreateFrame("ScrollFrame", "CharterProfessionsScroll", p, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", AREA_X, -70)
  scroll:SetPoint("BOTTOMLEFT", AREA_X, 16)
  scroll:SetWidth(MEMBERS_W - 22)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(MEMBERS_W - 24, 10)
  scroll:SetScrollChild(child)
  p.scroll, p.child = scroll, child

  p.empty = UI.Text(child, 12, col.muted)
  p.empty:SetPoint("TOPLEFT", 8, -8)
  p.empty:SetWidth(MEMBERS_W - 40)
  p.empty:SetWordWrap(true)
  p.empty:SetJustifyV("TOP")

  -- recipes of the selected member
  local d = UI.Box(p, col.well, col.border)
  d:SetPoint("TOPLEFT", AREA_X + MEMBERS_W + 10, -50)
  d:SetPoint("BOTTOMRIGHT", -16, 16)
  d.title = UI.Text(d, 15)
  d.title:SetPoint("TOPLEFT", 14, -12)
  d.title:SetPoint("RIGHT", -14, 0)
  d.title:SetJustifyH("LEFT")
  d.sub = UI.Text(d, 11, col.muted)
  d.sub:SetPoint("TOPLEFT", 14, -32)
  d.sub:SetPoint("RIGHT", -14, 0)
  d.sub:SetJustifyH("LEFT")
  d.hint = UI.Text(d, 12, col.muted)
  d.hint:SetPoint("TOPLEFT", 14, -60)
  d.hint:SetPoint("RIGHT", -14, 0)
  d.hint:SetJustifyH("LEFT")
  d.hint:SetWordWrap(true)
  local rs = CreateFrame("ScrollFrame", "CharterRecipeScroll", d, "UIPanelScrollFrameTemplate")
  rs:SetPoint("TOPLEFT", 10, -56)
  rs:SetPoint("BOTTOMRIGHT", -30, 10)
  local rc = CreateFrame("Frame", nil, rs)
  rc:SetSize(200, 10)
  rs:SetScrollChild(rc)
  d.scroll, d.child = rs, rc
  p.detail = d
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
    state.selected = nil
    if state.search ~= "" then page.search.edit:SetText("") end
    C:RefreshProfessionsPage()
    page.scroll:SetVerticalScroll(0)
  end)
  profButtons[i] = b
  return b
end

-- Open the Professions tab on its Cooldowns list (from the Overview).
function C:ShowCooldowns()
  state.prof, state.selected = COOLDOWN_VIEW, nil
  if page and state.search ~= "" then page.search.edit:SetText("") end
  state.search = ""
  self:ShowTab("professions")
end

function C:RefreshProfessionsPage()
  if not page then return end
  local names = self:GuildProfessionNames()
  if not state.prof or (state.prof ~= COOLDOWN_VIEW and not tContains(names, state.prof)) then state.prof = names[1] end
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

  -- the Cooldowns entry sits under the professions, a little apart
  local cdPeople, cdReady = 0, 0
  for _, rec in pairs(self:Guild() and self:Guild().members or {}) do
    local cds = self:Cooldowns(rec)
    if #cds > 0 then
      cdPeople = cdPeople + 1
      if cds[1].ready then cdReady = cdReady + 1 end
    end
  end
  page.cdButton:ClearAllPoints()
  page.cdButton:SetPoint("TOPLEFT", 0, -#names * 30 - 12)
  page.cdButton.count:SetText(cdReady > 0 and ("|cff7fd18b" .. cdReady .. " ready|r") or cdPeople)
  UI.SetActive(page.cdButton, state.search == "" and state.prof == COOLDOWN_VIEW)

  -- keep the selection if it's still listed, otherwise pick the first member
  local selectedItem
  for _, item in ipairs(list) do
    if itemKey(item) == state.selected then selectedItem = item end
  end
  if not selectedItem and list[1] then
    selectedItem = list[1]
    state.selected = itemKey(selectedItem)
  end

  local searching = state.search ~= ""
  local rowW = MEMBERS_W - 24
  for i, item in ipairs(list) do
    local r = rows[i] or makeRow(page.child)
    rows[i] = r
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -(i - 1) * LINE_H)
    r:SetWidth(rowW)
    fillRow(r, item, searching, i, item == selectedItem)
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide(); rows[i].item = nil end
  page.child:SetHeight(math.max(#list * LINE_H, 10))

  -- the recipe panel fills the rest of the width
  local d = page.detail
  d.child:SetWidth(math.max(150, (d.scroll:GetWidth() or 200) - 4))
  fillRecipes(selectedItem)

  local _, filtered = allowedQualities()
  local extra = (filtered and hidden > 0) and (", " .. hidden .. " hidden by filters") or ""
  if searching then
    local makers = 0
    for _, item in ipairs(list) do if item.matches then makers = makers + 1 end end
    page.summary:SetText(MUTED .. (makers > 0 and (makers .. (makers == 1 and " member can" or " members can") .. " make \"" .. state.search .. "\"")
      or (#list .. (#list == 1 and " match" or " matches"))) .. "|r")
  elseif state.prof == COOLDOWN_VIEW then
    page.summary:SetText(GOLD .. "Cooldowns|r" .. MUTED .. " · " .. #list .. (#list == 1 and " member" or " members") .. "|r")
  elseif state.prof then
    page.summary:SetText(GOLD .. state.prof .. "|r" .. MUTED .. " · " .. #list
      .. (#list == 1 and " member" or " members") .. extra .. "|r")
  else
    page.summary:SetText("")
  end

  page.empty:SetShown(#list == 0)
  if #names == 0 then
    page.empty:SetText("No professions known yet. They come from guildmates who run Charter"
      .. (rawget(_G, "PM_Data") and ", and from Profession Master once you've logged in with it." or ", and from Profession Master if you install it."))
  elseif searching then
    page.empty:SetText("Nobody can make \"" .. state.search .. "\". Search looks at names, professions and every recipe Profession Master knows about.")
  elseif state.prof == COOLDOWN_VIEW then
    page.empty:SetText("No cooldowns known yet. They come from Profession Master: a guildmate's cooldowns appear once they've opened their profession window with it.")
  else
    page.empty:SetText("Nobody with " .. tostring(state.prof) .. " has crafts of the chosen quality. Turn on another filter above.")
  end

  local g = self:Guild()
  local pmLine = g and g.pmScanned and ("Profession Master read " .. self.Ago(g.pmScanned) .. ".") or
    (rawget(_G, "PM_Data") and "Profession Master: read at your next login." or "Install Profession Master to see guildmates' recipes.")
  page.source:SetText("Recipes come from Profession Master. Skill levels come from guildmates who run Charter.\n\n" .. pmLine)
end

C:RegisterPage("professions", build, function() C:RefreshProfessionsPage() end)
