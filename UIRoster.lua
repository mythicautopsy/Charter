-- Charter: roster list and member card.
local _, C = ...
local UI = C.UI
local col = UI.colors

local ROW_H = 24
local LIST_W = 574
local COLS = {
  { key = "name",   label = "Name",       x = 12,  w = 186 },
  { key = "level",  label = "Lvl",        x = 202, w = 34 },
  { key = "rank",   label = "Rank",       x = 240, w = 100 },
  { key = "seen",   label = "Zone / last seen", x = 344, w = 124 },
  { key = "alts",   label = "Alts",       x = 472, w = 32 },
  { key = "joined", label = "Joined",     x = 506, w = 64 },
}

local state = { search = "", online = false, mains = false, inactive = false, sort = "seen", offset = 0, selected = nil }
local page, rows, items = nil, {}, {}

-- Filtering and sorting ----------------------------------------------------------
local function matches(rec, q)
  if q == "" then return true end
  local fields = { rec.name, rec.rankName, rec.zone, C:FieldValue(rec, "discord") }
  local main = C:MainOf(rec)
  if main then table.insert(fields, main.name) end
  for _, f in ipairs(fields) do
    if f and tostring(f):lower():find(q, 1, true) then return true end
  end
  return false
end

local SORTS = {
  name = function(a, b) return C.NameKey(a.name) < C.NameKey(b.name) end,
  level = function(a, b)
    if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
    return C.NameKey(a.name) < C.NameKey(b.name)
  end,
  rank = function(a, b)
    if a.rankIndex ~= b.rankIndex then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    return C.NameKey(a.name) < C.NameKey(b.name)
  end,
  seen = function(a, b)
    if a.online ~= b.online then return a.online end
    if (a.lastOnline or 0) ~= (b.lastOnline or 0) then return (a.lastOnline or 0) > (b.lastOnline or 0) end
    return C.NameKey(a.name) < C.NameKey(b.name)
  end,
  joined = function(a, b)
    local ja, jb = C:FieldValue(a, "joined") or 0, C:FieldValue(b, "joined") or 0
    if ja ~= jb then return ja > jb end
    return C.NameKey(a.name) < C.NameKey(b.name)
  end,
}
SORTS.alts = SORTS.name

local function buildItems()
  wipe(items)
  local g = C:Guild()
  if not g then return 0 end
  local q = state.search:lower()
  local cutoff = C.Now() - C.db.settings.inactiveDays * 86400
  local total = 0
  for _, rec in pairs(g.members) do
    total = total + 1
    local ok = matches(rec, q)
    if ok and state.online and not rec.online then ok = false end
    if ok and state.mains and not C:IsMain(rec) then ok = false end
    if ok and state.inactive and (rec.online or (rec.lastOnline or 0) > cutoff) then ok = false end
    if ok then table.insert(items, rec) end
  end
  table.sort(items, SORTS[state.sort] or SORTS.seen)
  return total
end

-- Rows ---------------------------------------------------------------------------
local function makeRow(parent, i)
  local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
  r:SetSize(LIST_W, ROW_H - 2)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetSize(8, 8)
  r.dot:SetPoint("LEFT", COLS[1].x, 0)
  r.cells = {}
  for c, def in ipairs(COLS) do
    local fs = UI.Text(r, 12, c == 1 and col.text or col.soft)
    local x = def.x + (c == 1 and 14 or 0)
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(def.w - (c == 1 and 14 or 0))
    r.cells[def.key] = fs
  end
  r:SetScript("OnClick", function(self)
    state.selected = self.guid
    C:RefreshRoster()
  end)
  r:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
  r:SetScript("OnLeave", function(self) self.hovered = false; self:Paint() end)
  function r:Paint()
    local sel = self.guid and self.guid == state.selected
    if sel then
      self:SetBackdropColor(col.gold[1], col.gold[2], col.gold[3], 0.10)
      self:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], 0.55)
    else
      local b = self.hovered and col.hover or col.panel
      self:SetBackdropColor(b[1], b[2], b[3], 1)
      self:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end
  end
  return r
end

local function fillRow(r, rec)
  r.guid = rec.guid
  r.dot:SetColorTexture(C.ClassColor(rec.class))
  r.cells.name:SetText(C.DisplayName(rec.name))
  r.cells.level:SetText(rec.level or "")
  r.cells.rank:SetText(rec.rankName or "")
  if rec.online then
    r.cells.seen:SetText(rec.zone or "Online")
    r.cells.seen:SetTextColor(col.good[1], col.good[2], col.good[3])
  else
    r.cells.seen:SetText(C.Ago(rec.lastOnline))
    r.cells.seen:SetTextColor(col.muted[1], col.muted[2], col.muted[3])
  end
  local alts = C:AltsOf(rec)
  local main = C:MainOf(rec)
  r.cells.alts:SetText(main and "alt" or (#alts > 0 and tostring(#alts) or ""))
  local j = C:FieldValue(rec, "joined")
  r.cells.joined:SetText(j and date("%d %b", j) or "")
  r:Paint()
  r:Show()
end

-- Card ---------------------------------------------------------------------------
local card

local function cardLine(parent, y)
  local fs = UI.Text(parent, 12, col.soft)
  fs:SetPoint("TOPLEFT", 16, y)
  fs:SetPoint("RIGHT", -16, 0)
  return fs
end

local function buildCard(parent)
  card = UI.Box(parent, col.panel, col.panel)
  card:SetPoint("TOPLEFT", parent, "TOPLEFT", 604, 0)
  card:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  local edge = parent:CreateTexture(nil, "ARTWORK")
  edge:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
  edge:SetWidth(1)
  edge:SetPoint("TOPRIGHT", card, "TOPLEFT")
  edge:SetPoint("BOTTOMRIGHT", card, "BOTTOMLEFT")

  card.empty = UI.Text(card, 12, col.muted)
  card.empty:SetPoint("CENTER")
  card.empty:SetText("Select a member to see their card.")

  card.content = CreateFrame("Frame", nil, card)
  card.content:SetAllPoints()
  local c = card.content

  c.name = UI.Text(c, 16, col.text)
  c.name:SetPoint("TOPLEFT", 16, -16)
  c.name:SetPoint("RIGHT", -16, 0)
  c.sub = UI.Text(c, 11, col.muted)
  c.sub:SetPoint("TOPLEFT", 16, -38)
  c.sub:SetPoint("RIGHT", -16, 0)

  c.stats = {}
  local labels = { "Rank", "Joined", "Last seen", "Discord" }
  for i, label in ipairs(labels) do
    local s = UI.Stat(c, label, 125)
    local colIdx, rowIdx = (i - 1) % 2, math.floor((i - 1) / 2)
    s:SetPoint("TOPLEFT", 16 + colIdx * 133, -60 - rowIdx * 48)
    c.stats[i] = s
  end
  c.profile = cardLine(c, -160)

  c.altsHead = UI.Text(c, 11, col.muted)
  c.altsHead:SetPoint("TOPLEFT", 16, -184)
  c.alts = {}
  for i = 1, 4 do c.alts[i] = cardLine(c, -184 - i * 17) end

  c.histHead = UI.Text(c, 11, col.muted)
  c.histHead:SetPoint("TOPLEFT", 16, -276)
  c.histHead:SetText("HISTORY")
  c.hist = {}
  for i = 1, 4 do c.hist[i] = cardLine(c, -276 - i * 17) end

  c.noteBox = UI.Box(c, col.well, col.well)
  c.noteBox:SetPoint("TOPLEFT", 16, -364)
  c.noteBox:SetPoint("RIGHT", -16, 0)
  c.noteBox:SetHeight(44)
  c.noteLabel = UI.Text(c.noteBox, 11, col.muted)
  c.noteLabel:SetPoint("TOPLEFT", 8, -6)
  c.noteLabel:SetText("Officer note · officers only")
  c.note = UI.Text(c.noteBox, 12, col.soft)
  c.note:SetPoint("TOPLEFT", 8, -21)
  c.note:SetPoint("RIGHT", -8, 0)

  -- buttons: two rows at the bottom
  c.btnProfile = UI.Button(c, "Edit profile", 124, 26, "primary")
  c.btnProfile:SetPoint("BOTTOMLEFT", 16, 48)
  c.btnMain = UI.Button(c, "Make my main", 124, 26)
  c.btnMain:SetPoint("LEFT", c.btnProfile, "RIGHT", 8, 0)
  c.btnSetMain = UI.Button(c, "Set main", 80, 26)
  c.btnSetMain:SetPoint("BOTTOMLEFT", 16, 14)
  c.btnJoined = UI.Button(c, "Join date", 80, 26)
  c.btnJoined:SetPoint("LEFT", c.btnSetMain, "RIGHT", 6, 0)
  c.btnNote = UI.Button(c, "Note", 84, 26)
  c.btnNote:SetPoint("LEFT", c.btnJoined, "RIGHT", 6, 0)

  c.btnMain.tip = "Mark this character as your main. Your other characters on this account link to it as alts when you log in on them."
  c.btnSetMain.tip = "Officers: set which character this one is an alt of."
  c.btnJoined.tip = "Officers: correct the join date."
  c.btnNote.tip = "Officers: edit the officer note. It is only shared with officers."
end

local function profileOwner(rec)
  return C:MainOf(rec) or rec
end

local function fillCard(rec)
  local c = card.content
  if not rec then
    c:Hide()
    card.empty:Show()
    return
  end
  card.empty:Hide()
  c:Show()
  local officer = C:IAmOfficer()
  local me = UnitGUID("player")
  local main = C:MainOf(rec)
  local owner = profileOwner(rec)

  c.name:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r")
  local className = rec.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[rec.class]) or rec.class or ""
  c.sub:SetText("Lvl " .. (rec.level or "?") .. " " .. className .. " · " .. (main and ("Alt of " .. C.DisplayName(main.name)) or "Main"))

  local joined = C:FieldValue(rec, "joined")
  c.stats[1].value:SetText(rec.rankName or "?")
  c.stats[2].value:SetText(joined and C.Date(joined) or "unknown")
  c.stats[3].value:SetText(rec.online and ("Online · " .. (rec.zone or "")) or C.Ago(rec.lastOnline))
  c.stats[4].value:SetText(C:FieldValue(owner, "discord") or "not set")

  local role, plays = C:FieldValue(owner, "role"), C:FieldValue(owner, "plays")
  if role or plays then
    c.profile:SetText((role and ("Role: " .. role) or "") .. ((role and plays) and "   ·   " or "") .. (plays and ("Plays: " .. plays) or ""))
  else
    c.profile:SetText("|cff8d93a0No role or play times set.|r")
  end

  -- alts: for a main, its alts; for an alt, the main plus its siblings
  local list = {}
  if main then
    table.insert(list, main)
    for _, a in ipairs(C:AltsOf(main)) do if a ~= rec then table.insert(list, a) end end
    c.altsHead:SetText("SAME PLAYER")
  else
    list = C:AltsOf(rec)
    c.altsHead:SetText("ALTS · " .. #list)
  end
  for i = 1, 4 do
    local a = list[i]
    if a then
      local tag = (a == main) and " (main)" or ""
      local more = (i == 4 and #list > 4) and ("   +" .. (#list - 4) .. " more") or ""
      c.alts[i]:SetText("|c" .. C.ClassHex(a.class) .. C.DisplayName(a.name) .. "|r|cff8d93a0" .. tag .. "  " .. (a.level or "") .. more .. "|r")
    else
      c.alts[i]:SetText(i == 1 and "|cff8d93a0None linked.|r" or "")
    end
  end

  -- history: newest rank changes, then the join
  local hist = {}
  for i = #(rec.rankHistory or {}), 1, -1 do
    local h = rec.rankHistory[i]
    table.insert(hist, (h.toIndex < h.fromIndex and "Promoted to " or "Demoted to ") .. (h.to or "?")
      .. "|cff8d93a0 · " .. C.Date(h.t) .. (h.by and (" by " .. h.by) or "") .. "|r")
  end
  if joined then
    table.insert(hist, "Joined|cff8d93a0 · " .. C.Date(joined) .. (rec.invitedBy and (", invited by " .. rec.invitedBy) or "") .. "|r")
  end
  for i = 1, 4 do c.hist[i]:SetText(hist[i] or (i == 1 and "|cff8d93a0Nothing recorded yet.|r" or "")) end

  c.noteBox:SetShown(officer)
  c.note:SetText(C:FieldValue(rec, "onote") or "|cff8d93a0No note.|r")

  -- buttons
  c.btnProfile:SetShown(C:CanEdit(me, owner, "discord"))
  c.btnMain:SetShown(C:IsMine(rec))
  c.btnSetMain:SetShown(officer)
  c.btnJoined:SetShown(officer)
  c.btnNote:SetShown(officer)

  c.btnProfile:SetScript("OnClick", function()
    UI.Prompt("Profile for " .. C.DisplayName(owner.name), {
      { label = "Discord name", value = C:FieldValue(owner, "discord"), max = 40, placeholder = "e.g. kaelen.sg" },
      { label = "Role", value = C:FieldValue(owner, "role"), max = 20, placeholder = "Tank, Healer, Melee DPS or Ranged DPS" },
      { label = "Usually plays", value = C:FieldValue(owner, "plays"), max = 40, placeholder = "e.g. Weeknights SGT" },
    }, function(v)
      C:EditField(owner, "discord", v[1])
      C:EditField(owner, "role", v[2])
      C:EditField(owner, "plays", v[3])
    end, "Shown to everyone in the guild who runs Charter. Your alts share this profile.")
  end)
  c.btnMain:SetScript("OnClick", function()
    C:SetAccountMain(rec)
    C:Print(C.DisplayName(rec.name) .. " is now your main. Your other characters link to it when you log in on them.")
    C:RefreshRoster()
  end)
  c.btnSetMain:SetScript("OnClick", function()
    UI.Prompt("Set main for " .. C.DisplayName(rec.name), {
      { label = "Main character's full name (leave empty to make this a main)", value = main and C.DisplayName(main.name) or "", max = 60 },
    }, function(v)
      local name = C.Clean(v[1], 60)
      if name == "" then
        C:EditField(rec, "main", "")
        return
      end
      local target = C:FindByName(name)
      if not target then
        C:Print("No guild member called " .. name .. ".")
      elseif target == rec then
        C:EditField(rec, "main", "")
      else
        C:EditField(rec, "main", (C:MainOf(target) or target).guid)
      end
    end)
  end)
  c.btnJoined:SetScript("OnClick", function()
    UI.Prompt("Join date for " .. C.DisplayName(rec.name), {
      { label = "Date (YYYY-MM-DD)", value = joined and date("%Y-%m-%d", joined) or "", max = 10, placeholder = "2026-11-05" },
    }, function(v)
      local y, m, d = (v[1] or ""):match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
      if not y then
        C:Print("Use the format YYYY-MM-DD.")
        return
      end
      local ts = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
      C:EditField(rec, "joined", ts)
    end)
  end)
  c.btnNote:SetScript("OnClick", function()
    UI.Prompt("Officer note for " .. C.DisplayName(rec.name), {
      { label = "Note (officers only, 150 characters)", value = C:FieldValue(rec, "onote"), max = 150 },
    }, function(v) C:EditField(rec, "onote", v[1]) end)
  end)
end

-- Page ---------------------------------------------------------------------------
local function build(p)
  page = p
  local list = CreateFrame("Frame", nil, p)
  list:SetPoint("TOPLEFT", 16, -14)
  list:SetPoint("BOTTOMLEFT", 16, 12)
  list:SetWidth(LIST_W)
  p.list = list

  local search = UI.EditBox(list, 220, 26)
  search:SetPoint("TOPLEFT")
  search.placeholder:SetText("Search name, rank, zone, Discord")
  search.edit:SetScript("OnTextChanged", function(self)
    search.placeholder:SetShown(self:GetText() == "")
    state.search = self:GetText() or ""
    state.offset = 0
    C:RefreshRoster()
  end)

  local chips = {
    { key = "online",   label = "Online",   w = 70 },
    { key = "mains",    label = "Mains only", w = 90 },
    { key = "inactive", label = "Inactive", w = 76 },
  }
  local prev = search
  p.chips = {}
  for _, ch in ipairs(chips) do
    local b = UI.Button(list, ch.label, ch.w, 26, "chip")
    b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    b:SetScript("OnClick", function()
      state[ch.key] = not state[ch.key]
      UI.SetActive(b, state[ch.key])
      state.offset = 0
      C:RefreshRoster()
    end)
    if ch.key == "inactive" then b.tip = "Offline longer than the inactive threshold in Settings." end
    p.chips[ch.key] = b
    prev = b
  end

  -- column headers (click to sort)
  p.headers = {}
  for _, def in ipairs(COLS) do
    local h = CreateFrame("Button", nil, list)
    h:SetSize(def.w, 18)
    h:SetPoint("TOPLEFT", def.x, -38)
    h.text = UI.Text(h, 11, col.muted)
    h.text:SetPoint("LEFT")
    h.text:SetText(def.label:upper())
    h:SetScript("OnClick", function()
      state.sort = def.key
      C:RefreshRoster()
    end)
    p.headers[def.key] = h
  end

  local area = CreateFrame("Frame", nil, list)
  area:SetPoint("TOPLEFT", 0, -60)
  area:SetPoint("BOTTOMRIGHT", 0, 24)
  area:EnableMouseWheel(true)
  area:SetScript("OnMouseWheel", function(_, delta)
    state.offset = math.max(0, state.offset - delta * 3)
    C:RefreshRoster()
  end)
  p.area = area

  p.footer = UI.Text(list, 11, col.muted)
  p.footer:SetPoint("BOTTOMLEFT", 0, 4)

  p.scrollbar = area:CreateTexture(nil, "OVERLAY")
  p.scrollbar:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
  p.scrollbar:SetWidth(3)

  buildCard(p)
end

function C:RefreshRoster()
  if not page then return end
  local total = buildItems()
  local areaH = page.area:GetHeight()
  if not areaH or areaH < 50 then areaH = 400 end
  local visible = math.max(1, math.floor(areaH / ROW_H))
  local maxOffset = math.max(0, #items - visible)
  if state.offset > maxOffset then state.offset = maxOffset end
  for i = 1, visible do
    if not rows[i] then rows[i] = makeRow(page.area, i) end
    local rec = items[state.offset + i]
    if rec then fillRow(rows[i], rec) else rows[i]:Hide(); rows[i].guid = nil end
  end
  for i = visible + 1, #rows do rows[i]:Hide() end

  for key, h in pairs(page.headers) do
    local c = (key == state.sort) and col.gold or col.muted
    h.text:SetTextColor(c[1], c[2], c[3])
  end

  if #items > visible then
    local h = areaH
    local barH = math.max(20, h * visible / #items)
    local y = (h - barH) * (state.offset / maxOffset)
    page.scrollbar:ClearAllPoints()
    page.scrollbar:SetPoint("TOPRIGHT", page.area, "TOPRIGHT", 6, -y)
    page.scrollbar:SetHeight(barH)
    page.scrollbar:Show()
  else
    page.scrollbar:Hide()
  end

  if total == 0 then
    page.footer:SetText(IsInGuild() and "Reading the roster… (type /charter scan if this stays empty)" or "You're not in a guild.")
  else
    page.footer:SetText("Showing " .. #items .. " of " .. total .. " members" .. (state.offset > 0 and (" · from #" .. (state.offset + 1)) or ""))
  end

  local g = self:Guild()
  local rec = g and state.selected and g.members[state.selected]
  if not rec and g then
    rec = g.members[UnitGUID("player") or ""]
    if rec then state.selected = rec.guid end
  end
  fillCard(rec)
end

C:RegisterPage("roster", build, function() C:RefreshRoster() end)
