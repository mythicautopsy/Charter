-- Charter: roster list and member card.
local _, C = ...
local UI = C.UI
local col = UI.colors

local ROW_H = 24
local LIST_W = 574
local CHAT_H = 150
local COLS = {
  { key = "name",   label = "Name",             x = 26,  w = 214 },
  { key = "level",  label = "Lvl",              x = 244, w = 34 },
  { key = "rank",   label = "Rank",             x = 282, w = 118 },
  { key = "seen",   label = "Zone",             x = 404, w = 166 },
}
local GOLD, MUTED = "|cffe0b252", "|cff8d93a0"

local state = {
  search = "", online = false, lfg = false, group = true, inactive = false, unlinked = false,
  notes = false, prof = nil, sort = "seen", desc = false, offset = 0, selected = nil, expanded = {},
}
local page, rows, items = nil, {}, {}

-- Filtering and sorting ----------------------------------------------------------
local function matches(rec, q)
  if q == "" then return true end
  local owner = C:PlayerOf(rec)
  local fields = {
    rec.name, rec.rankName, rec.zone, rec.pnote,
    C:FieldValue(owner, "discord"), C:FieldValue(owner, "role"), C:FieldValue(rec, "gnote"),
    C:ProfessionText(rec), C:PrivateNote(rec),
  }
  if C:IAmOfficer() then
    table.insert(fields, C:FieldValue(rec, "onote"))
    table.insert(fields, rec.gameONote)
  end
  local main = C:MainOf(rec)
  if main then table.insert(fields, main.name) end
  for _, f in pairs(fields) do
    if f and tostring(f):lower():find(q, 1, true) then return true end
  end
  return false
end

-- Character-level filters (online, LFG, profession).
local function charPasses(rec)
  if state.online and not rec.online then return false end
  if state.lfg and not C:LFGStatus(rec) then return false end
  if state.prof and not C:HasProfession(rec, state.prof) then return false end
  return true
end

local function byName(a, b) return C.NameKey(a.name) < C.NameKey(b.name) end
local lastOnlineCache = {}
local lfgCache = {}
local SORTS = {
  name = byName,
  level = function(a, b)
    if a.level ~= b.level then return (a.level or 0) > (b.level or 0) end
    return byName(a, b)
  end,
  rank = function(a, b)
    if a.rankIndex ~= b.rankIndex then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    return byName(a, b)
  end,
  seen = function(a, b)
    local fa, fb = lfgCache[a] and 1 or 0, lfgCache[b] and 1 or 0
    if fa ~= fb then return fa > fb end
    local la, lb = lastOnlineCache[a] or 0, lastOnlineCache[b] or 0
    if la ~= lb then return la > lb end
    return byName(a, b)
  end,
  joined = function(a, b)
    local ja, jb = C:JoinInfo(a) or 0, C:JoinInfo(b) or 0
    if ja ~= jb then return ja > jb end
    return byName(a, b)
  end,
}
SORTS.alts = function(a, b)
  local na, nb = #C:AltsOf(a), #C:AltsOf(b)
  if na ~= nb then return na > nb end
  return byName(a, b)
end

-- Builds `items` as { rec = record, alt = true/nil }. Returns members, players shown.
local function buildItems()
  wipe(items)
  local g = C:Guild()
  if not g then return 0, 0 end
  local q = state.search:lower()
  local cutoff = C.Now() - C.db.settings.inactiveDays * 86400
  local officer = C:IAmOfficer()
  local total = 0
  for _ in pairs(g.members) do total = total + 1 end

  local grouped = state.group and q == ""
  local list = {}
  for _, rec in pairs(g.members) do
    local ok = true
    if grouped then
      -- one row per player; filters pass if any of their characters passes
      if C:MainOf(rec) then
        ok = false
      else
        local any = false
        for _, c in ipairs(C:PlayerChars(rec)) do
          if charPasses(c) then any = true; break end
        end
        ok = any
      end
    else
      ok = matches(rec, q) and charPasses(rec)
    end
    if ok and state.inactive and C:PlayerLastOnline(rec) > cutoff then ok = false end
    if ok and state.unlinked and officer and not C:IsUnlinked(rec) then ok = false end
    if ok then table.insert(list, rec) end
  end
  wipe(lastOnlineCache)
  wipe(lfgCache)
  for _, rec in ipairs(list) do
    lastOnlineCache[rec] = C:PlayerLastOnline(rec)
    lfgCache[rec] = (grouped and C:PlayerLFG(rec) or C:LFGStatus(rec)) and true or false
  end
  local cmp = SORTS[state.sort] or SORTS.seen
  if state.desc then
    table.sort(list, function(a, b) return cmp(b, a) end)
  else
    table.sort(list, cmp)
  end

  for _, rec in ipairs(list) do
    table.insert(items, { rec = rec })
    if grouped and state.expanded[rec.guid] then
      for _, alt in ipairs(C:AltsOf(rec)) do table.insert(items, { rec = alt, alt = true }) end
    end
  end
  return total, #list
end

-- Rows ---------------------------------------------------------------------------
local function makeRow(parent, i)
  local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
  r:SetSize(LIST_W, ROW_H - 2)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  r.dot = r:CreateTexture(nil, "ARTWORK")
  r.dot:SetSize(8, 8)
  r.cells = {}
  for c, def in ipairs(COLS) do
    local fs = UI.Text(r, 12, c == 1 and col.text or col.soft)
    fs:SetWidth(def.w - (c == 1 and 14 or 0))
    r.cells[def.key] = fs
  end
  -- the Alts cell doubles as an expand/collapse button
  -- small +/- at the left of a main's row shows or hides their alts
  r.expand = CreateFrame("Button", nil, r)
  r.expand:SetPoint("LEFT", 2, 0)
  r.expand:SetSize(20, ROW_H - 2)
  r.expand.text = UI.Text(r.expand, 14, col.gold)
  r.expand.text:SetPoint("CENTER")
  r.expand.text:SetJustifyH("CENTER")
  r.expand:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tip or "", 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  r.expand:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.expand:SetScript("OnClick", function()
    local guid = r.guid
    if guid and state.group then
      state.expanded[guid] = not state.expanded[guid]
      C:RefreshRoster()
    end
  end)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      local g = C:Guild()
      local rec = g and self.guid and g.members[self.guid]
      if rec then C:ShowNameMenu(self, rec) end
      return
    end
    state.selected = self.guid
    C:RefreshRoster()
  end)
  r:SetScript("OnEnter", function(self)
    self.hovered = true
    self:Paint()
    local g = C:Guild()
    local rec = g and self.guid and g.members[self.guid]
    if rec then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r")
      if rec.pnote then GameTooltip:AddLine(rec.pnote, 1, 1, 1, true) end
      C:AddTooltipLines(GameTooltip, rec)
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self)
    self.hovered = false
    self:Paint()
    GameTooltip:Hide()
  end)
  function r:Paint()
    local sel = self.guid and self.guid == state.selected
    if sel then
      self:SetBackdropColor(col.gold[1], col.gold[2], col.gold[3], 0.10)
      self:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], 0.55)
    else
      local b = self.hovered and col.hover or (self.isAlt and col.well or col.panel)
      self:SetBackdropColor(b[1], b[2], b[3], 1)
      self:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end
  end
  return r
end

local function fillRow(r, item)
  local rec = item.rec
  r.guid = rec.guid
  r.isAlt = item.alt
  local indent = item.alt and 16 or 0
  r.dot:ClearAllPoints()
  r.dot:SetPoint("LEFT", COLS[1].x + indent, 0)
  r.dot:SetColorTexture(C.ClassColor(rec.class))
  for c, def in ipairs(COLS) do
    local fs = r.cells[def.key]
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", def.x + (c == 1 and (14 + indent) or 0), 0)
  end
  r.cells.name:SetText(C.DisplayName(rec.name))
  r.cells.level:SetText(rec.level or "")
  r.cells.rank:SetText(rec.rankName or "")

  local seen = r.cells.seen
  local lfg, lfgChar = C:LFGStatus(rec), rec
  if not lfg and not item.alt and state.group then lfg, lfgChar = C:PlayerLFG(rec) end
  if state.notes then
    seen:SetText(rec.pnote or "")
    seen:SetTextColor(col.soft[1], col.soft[2], col.soft[3])
  elseif lfg then
    seen:SetText("LFG: " .. (lfg.activity ~= "" and lfg.activity or "listed"))
    seen:SetTextColor(col.blue[1], col.blue[2], col.blue[3])
  elseif rec.online then
    seen:SetText(rec.zone or "Online")
    seen:SetTextColor(col.good[1], col.good[2], col.good[3])
  else
    local onlineAlt = (not item.alt and state.group) and C:PlayerOnlineChar(rec) or nil
    if onlineAlt then
      seen:SetText("Online as " .. C.DisplayName(onlineAlt.name))
      seen:SetTextColor(col.good[1], col.good[2], col.good[3])
    else
      seen:SetText(C.Ago(rec.lastOnline))
      seen:SetTextColor(col.muted[1], col.muted[2], col.muted[3])
    end
  end

  -- alt status now lives in the name cell; details are on the member card
  local alts = C:AltsOf(rec)
  local nameText = C.DisplayName(rec.name)
  if C:MainOf(rec) and not item.alt then
    nameText = nameText .. MUTED .. "  alt|r"
  elseif #alts > 0 and not (state.group and state.search == "") then
    nameText = nameText .. MUTED .. "  +" .. #alts .. " alts|r"
  elseif #alts == 0 and not C:MainOf(rec) and C:IAmOfficer() and C:SuggestMain(rec) then
    nameText = nameText .. MUTED .. "  ?|r"
  end
  r.cells.name:SetText(nameText)
  local canExpand = #alts > 0 and state.group and state.search == ""
  r.expand:SetShown(canExpand)
  if canExpand then
    r.expand.text:SetText(state.expanded[rec.guid] and "-" or "+")
    r.expand.tip = (state.expanded[rec.guid] and "Hide " or "Show ") .. #alts .. (#alts == 1 and " alt" or " alts")
  end
  r:Paint()
  r:Show()
end

-- Prompts (also used from the guild window's right-click menu) ----------------------
function C:PromptPrivateNote(rec)
  UI.Prompt("Your note on " .. self.DisplayName(rec.name), {
    { label = "Private note (only you see this, never shared)", value = self:PrivateNote(rec), max = 200 },
  }, function(v) C:SetPrivateNote(rec, v[1]) end)
end

function C:PromptNotes(rec)
  UI.Prompt("Notes on " .. self.DisplayName(rec.name), {
    { label = "Guild note (everyone with Charter sees this)", value = self:FieldValue(rec, "gnote"), max = 150, placeholder = "e.g. Class lead - Hunters" },
    { label = "Officer note (officers only)", value = self:FieldValue(rec, "onote"), max = 150 },
  }, function(v)
    C:EditField(rec, "gnote", v[1])
    C:EditField(rec, "onote", v[2])
  end, "The game's own public and officer notes can't be changed by addons; these are Charter's notes.")
end

function C:PromptPublicNote(rec)
  UI.Prompt("Public note on " .. self.DisplayName(rec.name), {
    { label = "Everyone in the guild running Charter sees this", value = self:FieldValue(rec, "gnote"), max = 150, placeholder = "e.g. Class lead - Hunters" },
  }, function(v) C:EditField(rec, "gnote", v[1]) end)
end

function C:PromptOfficerNote(rec)
  UI.Prompt("Officer note on " .. self.DisplayName(rec.name), {
    { label = "Only officers see this", value = self:FieldValue(rec, "onote"), max = 150 },
  }, function(v) C:EditField(rec, "onote", v[1]) end)
end

function C:PromptSetMain(rec)
  local main = self:MainOf(rec)
  local sug = self:SuggestMain(rec)
  local value = main and self.DisplayName(main.name) or (sug and self.DisplayName(sug.name)) or ""
  UI.Prompt("Set main for " .. self.DisplayName(rec.name), {
    { label = "Main character's full name (leave empty to make this a main)", value = value, max = 60 },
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
      C:EditField(rec, "main", C:PlayerOf(target).guid)
    end
  end, sug and not main and ("Their public note suggests " .. self.DisplayName(sug.name) .. ".") or nil)
end

function C:PromptJoined(rec)
  local joined = self:FieldValue(rec, "joined")
  UI.Prompt("Join date for " .. self.DisplayName(rec.name), {
    { label = "Date (YYYY-MM-DD)", value = joined and date("%Y-%m-%d", joined) or "", max = 10, placeholder = "2026-11-05" },
  }, function(v)
    local y, m, d = (v[1] or ""):match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
    if not y then
      C:Print("Use the format YYYY-MM-DD.")
      return
    end
    C:EditField(rec, "joined", time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }))
  end)
end

function C:PromptProfile(rec)
  local owner = self:PlayerOf(rec)
  UI.Prompt("Profile for " .. self.DisplayName(owner.name), {
    { label = "Discord name", value = self:FieldValue(owner, "discord"), max = 40, placeholder = "e.g. kaelen.sg" },
    { label = "Role", value = self:FieldValue(owner, "role"), max = 20, placeholder = "Tank, Healer, Melee DPS or Ranged DPS" },
    { label = "Usually plays", value = self:FieldValue(owner, "plays"), max = 40, placeholder = "e.g. Weeknights SGT" },
  }, function(v)
    C:EditField(owner, "discord", v[1])
    C:EditField(owner, "role", v[2])
    C:EditField(owner, "plays", v[3])
  end, "Shown to everyone in the guild who runs Charter. Your alts share this profile.")
end

-- Open the window on one member (used by the right-click menu).
function C:OpenMember(rec)
  local w = self:BuildWindow()
  state.selected = rec.guid
  local main = self:MainOf(rec)
  if main then state.expanded[main.guid] = true end
  if not w:IsShown() then self:ToggleWindow() end
  self:ShowTab("roster")
end

-- Card ---------------------------------------------------------------------------
local card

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
  c.name:SetPoint("TOPLEFT", 16, -14)
  c.name:SetPoint("RIGHT", -16, 0)
  c.nameHit = CreateFrame("Button", nil, c)
  c.nameHit:SetPoint("TOPLEFT", 12, -10)
  c.nameHit:SetPoint("RIGHT", -16, 0)
  c.nameHit:SetHeight(24)
  c.nameHit:RegisterForClicks("RightButtonUp")
  c.sub = UI.Text(c, 11, col.muted)
  c.sub:SetPoint("TOPLEFT", 16, -36)
  c.sub:SetPoint("RIGHT", -16, 0)
  c.lfg = UI.Text(c, 11, col.blue)
  c.lfg:SetPoint("TOPLEFT", 16, -52)
  c.lfg:SetPoint("RIGHT", -16, 0)

  c.stats = {}
  local labels = { "Rank", "Joined", "Last seen", "Discord" }
  for i, label in ipairs(labels) do
    local s = UI.Stat(c, label, 125)
    local colIdx, rowIdx = (i - 1) % 2, math.floor((i - 1) / 2)
    s:SetPoint("TOPLEFT", 16 + colIdx * 133, -72 - rowIdx * 46)
    c.stats[i] = s
  end

  -- scrolling details
  local scroll = CreateFrame("ScrollFrame", "CharterCardScroll", c, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 16, -170)
  scroll:SetPoint("BOTTOMRIGHT", -30, 118)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(244, 10)
  scroll:SetScrollChild(child)
  c.details = UI.Text(child, 12, col.soft)
  c.details:SetPoint("TOPLEFT")
  c.details:SetWidth(244)
  c.details:SetWordWrap(true)
  c.details:SetJustifyV("TOP")
  c.details:SetSpacing(3)
  c.scroll, c.scrollChild = scroll, child

  -- buttons: player row and officer row
  c.btnProfile = UI.Button(c, "Edit profile", 96, 26, "primary")
  c.btnProfile:SetPoint("BOTTOMLEFT", 16, 80)
  c.btnMain = UI.Button(c, "Make my main", 92, 26)
  c.btnMain:SetPoint("LEFT", c.btnProfile, "RIGHT", 6, 0)
  c.btnNote = UI.Button(c, "My note", 62, 26)
  c.btnNote:SetPoint("LEFT", c.btnMain, "RIGHT", 6, 0)

  c.btnSetMain = UI.Button(c, "Set main", 86, 26)
  c.btnSetMain:SetPoint("BOTTOMLEFT", 16, 46)
  c.btnJoined = UI.Button(c, "Join date", 80, 26)
  c.btnJoined:SetPoint("LEFT", c.btnSetMain, "RIGHT", 6, 0)
  c.btnNotes = UI.Button(c, "Notes", 84, 26)
  c.btnNotes:SetPoint("LEFT", c.btnJoined, "RIGHT", 6, 0)

  c.btnPromote = UI.Button(c, "Promote", 86, 26)
  c.btnPromote:SetPoint("BOTTOMLEFT", 16, 12)
  c.btnDemote = UI.Button(c, "Demote", 80, 26)
  c.btnDemote:SetPoint("LEFT", c.btnPromote, "RIGHT", 6, 0)
  c.btnRemove = UI.Button(c, "Remove", 84, 26)
  c.btnRemove:SetPoint("LEFT", c.btnDemote, "RIGHT", 6, 0)
  c.btnPromote.tip = "Promote one rank. The game checks your rank permissions."
  c.btnDemote.tip = "Demote one rank. The game checks your rank permissions."
  c.btnRemove.tip = "Remove from the guild (asks first)."
  C:SecureOverlay(c.btnPromote, "promote")
  C:SecureOverlay(c.btnDemote, "demote")

  c.btnMain.tip = "Mark this character as your main. Your other characters on this account link to it as alts when you log in on them."
  c.btnNote.tip = "A private note only you can see."
  c.btnJoined.tip = "Officers: correct the join date."
  c.btnNotes.tip = "Officers: the guild note (everyone sees it) and the officer note (officers only)."
end

local function section(lines, title)
  if #lines > 0 then table.insert(lines, " ") end
  table.insert(lines, GOLD .. title .. "|r")
end

local function charLine(a, tag)
  local dot = a.online and "|cff7fd18b*|r " or ""
  return dot .. "|c" .. C.ClassHex(a.class) .. C.DisplayName(a.name) .. "|r" .. MUTED .. (tag or "") .. "  " .. (a.level or "") .. "|r"
end

local function detailsText(rec)
  local officer = C:IAmOfficer()
  local owner = C:PlayerOf(rec)
  local main = C:MainOf(rec)
  local lines = {}

  local role, plays = C:FieldValue(owner, "role"), C:FieldValue(owner, "plays")
  if role or plays then
    section(lines, "PROFILE")
    if role then table.insert(lines, "Role: " .. role) end
    if plays then table.insert(lines, "Plays: " .. plays) end
  end

  local profs = C:Professions(rec)
  if #profs > 0 then
    section(lines, "PROFESSIONS")
    for _, p in ipairs(profs) do
      table.insert(lines, p.name .. MUTED .. "  " .. p.rank .. (p.max and p.max > 0 and ("/" .. p.max) or "") .. "|r")
    end
  end

  if main then
    section(lines, "SAME PLAYER")
    table.insert(lines, charLine(main, " (main)"))
    for _, a in ipairs(C:AltsOf(main)) do
      if a ~= rec then table.insert(lines, charLine(a)) end
    end
  else
    local alts = C:AltsOf(rec)
    section(lines, "ALTS · " .. #alts)
    if #alts == 0 then
      table.insert(lines, MUTED .. "None linked.|r")
      local sug = officer and C:SuggestMain(rec)
      if sug then table.insert(lines, MUTED .. "Public note suggests: alt of |r" .. C.DisplayName(sug.name)) end
    end
    for _, a in ipairs(alts) do table.insert(lines, charLine(a)) end
  end
  local last, lastChar = C:PlayerLastOnline(rec)
  if not rec.online and lastChar and lastChar ~= rec then
    table.insert(lines, MUTED .. "Player online now as |r" .. C.DisplayName(lastChar.name))
  elseif not rec.online and last > (rec.lastOnline or 0) + 3600 then
    table.insert(lines, MUTED .. "Player last active " .. C.Ago(last) .. " (on an alt)|r")
  end

  local notes = {}
  local gnote = C:FieldValue(rec, "gnote")
  if gnote then table.insert(notes, "Guild note: |cffffffff" .. gnote .. "|r") end
  if rec.pnote then table.insert(notes, "Public note (game): |cffffffff" .. rec.pnote .. "|r") end
  if officer then
    local onote = C:FieldValue(rec, "onote")
    if onote then table.insert(notes, "|cffffd280Officer note:|r |cffffffff" .. onote .. "|r") end
    if rec.gameONote then table.insert(notes, "|cffffd280Officer note (game):|r |cffffffff" .. rec.gameONote .. "|r") end
  end
  local mine = C:PrivateNote(rec)
  if mine then table.insert(notes, "|cff99d999Your note:|r |cffffffff" .. mine .. "|r") end
  if #notes > 0 then
    section(lines, "NOTES")
    for _, n in ipairs(notes) do table.insert(lines, n) end
  end

  local hist = {}
  for i = #(rec.rankHistory or {}), 1, -1 do
    local h = rec.rankHistory[i]
    table.insert(hist, ((h.toIndex or 0) < (h.fromIndex or 0) and "Promoted to " or "Demoted to ") .. (h.to or "?")
      .. MUTED .. " · " .. C.Date(h.t) .. (h.by and (" by " .. h.by) or "") .. "|r")
  end
  local joined, before = C:JoinInfo(rec)
  if joined and before then
    table.insert(hist, "Joined" .. MUTED .. " before " .. C.Date(joined) .. " (before Charter's first scan)|r")
  elseif joined then
    table.insert(hist, "Joined" .. MUTED .. " · " .. C.Date(joined) .. (rec.invitedBy and (", invited by " .. rec.invitedBy) or "") .. "|r")
  end
  section(lines, "HISTORY")
  if #hist == 0 then table.insert(hist, MUTED .. "Nothing recorded yet.|r") end
  for _, h in ipairs(hist) do table.insert(lines, h) end

  return table.concat(lines, "\n")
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
  local owner = C:PlayerOf(rec)

  c.name:SetText("|c" .. C.ClassHex(rec.class) .. C.DisplayName(rec.name) .. "|r")
  local className = rec.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[rec.class] or rec.class or ""
  c.sub:SetText("Lvl " .. (rec.level or "?") .. " " .. className .. " · " .. (main and ("Alt of " .. C.DisplayName(main.name)) or "Main"))
  local lfg = C:LFGStatus(rec)
  c.lfg:SetText(lfg and ("In LFG: " .. C.LFGText(lfg) .. (lfg.comment ~= "" and (" - " .. lfg.comment) or "")) or "")

  c.stats[1].value:SetText(rec.rankName or "?")
  c.stats[2].value:SetText(C:JoinText(rec))
  c.stats[3].value:SetText(rec.online and ("Online · " .. (rec.zone or "")) or C.Ago(rec.lastOnline))
  c.stats[4].value:SetText(C:FieldValue(owner, "discord") or "not set")

  c.details:SetText(detailsText(rec))
  c.scrollChild:SetHeight(math.max(10, c.details:GetStringHeight() + 8))
  c.scroll:SetVerticalScroll(0)

  c.btnProfile:SetEnabled(C:CanEdit(me, owner, "discord") and true or false)
  c.btnMain:SetShown(C:IsMine(rec))
  c.btnSetMain:SetShown(officer)
  c.btnJoined:SetShown(officer)
  c.btnNotes:SetShown(officer)
  local sug = officer and not main and C:SuggestMain(rec)
  c.btnSetMain.text:SetText(sug and "Confirm main" or "Set main")
  c.btnSetMain.tip = sug and ("Their public note suggests " .. C.DisplayName(sug.name) .. ". Click to link; Shift-click to choose another main.")
    or "Officers: set which character this one is an alt of."

  c.nameHit:SetScript("OnClick", function(self) C:ShowNameMenu(self, rec) end)
  c.btnProfile:SetScript("OnClick", function() C:PromptProfile(rec) end)
  c.btnMain:SetScript("OnClick", function()
    C:SetAccountMain(rec)
    C:Print(C.DisplayName(rec.name) .. " is now your main. Your other characters link to it when you log in on them.")
    C:RefreshRoster()
  end)
  c.btnNote:SetScript("OnClick", function() C:PromptPrivateNote(rec) end)
  c.btnSetMain:SetScript("OnClick", function()
    if sug and not IsShiftKeyDown() then
      C:EditField(rec, "main", sug.guid)
    else
      C:PromptSetMain(rec)
    end
  end)
  c.btnJoined:SetScript("OnClick", function() C:PromptJoined(rec) end)
  local isMe = rec.guid == me
  c.btnPromote:SetShown(not isMe and C:CanGuildAction("promote"))
  c.btnDemote:SetShown(not isMe and C:CanGuildAction("demote"))
  c.btnRemove:SetShown(not isMe and C:CanGuildAction("remove"))
  C:SetSecureTarget(c.btnPromote, rec.name)
  C:SetSecureTarget(c.btnDemote, rec.name)
  c.btnRemove:SetScript("OnClick", function() C:ConfirmRemove(rec) end)
  c.btnNotes:SetScript("OnClick", function() C:PromptNotes(rec) end)
end

-- Page ---------------------------------------------------------------------------
local function chip(parent, label, width, key, tip)
  local b = UI.Button(parent, label, width, 24, "chip")
  b:SetScript("OnClick", function()
    state[key] = not state[key]
    UI.SetActive(b, state[key])
    state.offset = 0
    C:RefreshRoster()
  end)
  b.tip = tip
  UI.SetActive(b, state[key])
  return b
end

local function build(p)
  page = p
  local list = CreateFrame("Frame", nil, p)
  list:SetPoint("TOPLEFT", 16, -12)
  list:SetPoint("BOTTOMLEFT", 16, 12)
  list:SetWidth(LIST_W)
  p.list = list

  -- row 1: search, profession, notes column
  local search = UI.EditBox(list, 214, 26)
  search:SetPoint("TOPLEFT")
  search.placeholder:SetText("Search names, notes, Discord")
  search.edit:SetScript("OnTextChanged", function(self)
    search.placeholder:SetShown(self:GetText() == "")
    state.search = self:GetText() or ""
    state.offset = 0
    C:RefreshRoster()
  end)

  local prof = UI.Button(list, "Profession: all", 150, 26)
  prof:SetPoint("LEFT", search, "RIGHT", 8, 0)
  prof:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  prof.tip = "Click to cycle through the professions in your guild. Right-click to clear."
  prof:SetScript("OnClick", function(_, button)
    local names = C:GuildProfessionNames()
    if button == "RightButton" or #names == 0 then
      state.prof = nil
    else
      local idx = 0
      for i, n in ipairs(names) do if n == state.prof then idx = i end end
      state.prof = names[idx + 1]
    end
    prof.text:SetText("Profession: " .. (state.prof or "all"))
    UI.SetActive(prof, state.prof ~= nil)
    state.offset = 0
    C:RefreshRoster()
  end)
  prof.style = "chip"

  local notes = chip(list, "Notes column", 104, "notes", "Show the game's public note instead of zone / last seen.")
  notes:SetPoint("LEFT", prof, "RIGHT", 8, 0)

  local chatChip = UI.Button(list, "Chat", 66, 26, "chip")
  chatChip:SetPoint("LEFT", notes, "RIGHT", 8, 0)
  chatChip.tip = "Show or hide guild chat under the roster."
  chatChip:SetScript("OnClick", function()
    C.db.settings.rosterChat = not C.db.settings.rosterChat
    C:LayoutRosterChat()
    C:RefreshRoster()
  end)
  p.chatChip = chatChip

  -- row 2: filters
  p.chips = {}
  local defs = {
    { "online",   "Online",     64, "Only members online now." },
    { "lfg",      "In LFG",     68, "Members listed in the Looking For Group tool." },
    { "inactive", "Inactive",   72, "Players with no character online for longer than the inactive threshold in Settings." },
    { "unlinked", "Unlinked",   76, "Officers: members with no main or alts set. A ? after a name means their public note suggests a main." },
  }
  local prev
  for _, d in ipairs(defs) do
    local b = chip(list, d[2], d[3], d[1], d[4])
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 0, -34) end
    p.chips[d[1]] = b
    prev = b
  end

  -- column headers (click to sort)
  p.headers = {}
  for _, def in ipairs(COLS) do
    local h = CreateFrame("Button", nil, list)
    h:SetSize(def.w, 18)
    h:SetPoint("TOPLEFT", def.x, -68)
    h.text = UI.Text(h, 11, col.muted)
    h.text:SetPoint("LEFT")
    h.text:SetText(def.label:upper())
    h:SetScript("OnClick", function()
      if state.sort == def.key then
        state.desc = not state.desc
      else
        state.sort, state.desc = def.key, false
      end
      state.offset = 0
      C:RefreshRoster()
    end)
    h:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Click to sort by this column; click again to reverse.", 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.headers[def.key] = h
  end

  local area = CreateFrame("Frame", nil, list)
  area:SetPoint("TOPLEFT", 0, -88)
  area:SetPoint("RIGHT", 0, 0)
  area:EnableMouseWheel(true)
  area:SetScript("OnMouseWheel", function(_, delta)
    state.offset = math.max(0, state.offset - delta * 3)
    C:RefreshRoster()
  end)
  p.area = area

  p.footer = UI.Text(list, 11, col.muted)

  -- the chat strip and the card are built separately, so a problem in either
  -- can't stop the member list from showing
  local okChat, chatErr = pcall(function()
    p.chat = C:BuildChatPanel(list)
    p.chat:SetPoint("BOTTOMLEFT", 0, 0)
    p.chat:SetPoint("BOTTOMRIGHT", 0, 0)
    p.chat:SetHeight(CHAT_H)
  end)
  if not okChat then
    p.chat = nil
    C:ReportError("the roster's chat strip", chatErr)
  end

  p.scrollbar = area:CreateTexture(nil, "OVERLAY")
  p.scrollbar:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
  p.scrollbar:SetWidth(3)

  C:LayoutRosterChat()
  local okCard, cardErr = pcall(buildCard, p)
  if not okCard then
    card = nil
    C:ReportError("the member card", cardErr)
  end
end

-- Place the roster rows and footer above the chat strip, or use the full height.
function C:LayoutRosterChat()
  if not page then return end
  local on = self.db.settings.rosterChat ~= false and page.chat ~= nil
  if page.chat then page.chat:SetShown(on) end
  UI.SetActive(page.chatChip, on)
  local bottom = on and (CHAT_H + 6) or 0
  page.area:ClearAllPoints()
  page.area:SetPoint("TOPLEFT", 0, -88)
  page.area:SetPoint("BOTTOMRIGHT", 0, bottom + 22)
  page.footer:ClearAllPoints()
  page.footer:SetPoint("BOTTOMLEFT", 0, bottom + 4)
end

function C:RefreshRoster()
  if not page then return end
  if page.chat then pcall(page.chat.Refresh, page.chat) end
  page.chips.unlinked:SetShown(self:IAmOfficer())
  local total, players = buildItems()
  local areaH = page.area:GetHeight()
  if not areaH or areaH < 50 then areaH = 400 end
  local visible = math.max(1, math.floor(areaH / ROW_H))
  local maxOffset = math.max(0, #items - visible)
  if state.offset > maxOffset then state.offset = maxOffset end
  for i = 1, visible do
    if not rows[i] then rows[i] = makeRow(page.area, i) end
    local item = items[state.offset + i]
    if item then fillRow(rows[i], item) else rows[i]:Hide(); rows[i].guid = nil end
  end
  for i = visible + 1, #rows do rows[i]:Hide() end

  for _, def in ipairs(COLS) do
    local h = page.headers[def.key]
    local active = def.key == state.sort
    local c = active and col.gold or col.muted
    h.text:SetTextColor(c[1], c[2], c[3])
    local label = def.label:upper()
    if def.key == "seen" and state.notes then label = "PUBLIC NOTE" end
    h.text:SetText(label .. (active and (state.desc and " ^" or " v") or ""))
  end

  if #items > visible then
    local barH = math.max(20, areaH * visible / #items)
    local y = (areaH - barH) * (state.offset / maxOffset)
    page.scrollbar:ClearAllPoints()
    page.scrollbar:SetPoint("TOPRIGHT", page.area, "TOPRIGHT", 6, -y)
    page.scrollbar:SetHeight(barH)
    page.scrollbar:Show()
  else
    page.scrollbar:Hide()
  end

  if total == 0 then
    page.footer:SetText(IsInGuild() and "Reading the roster... (type /charter scan if this stays empty)" or "You're not in a guild.")
  elseif state.group and state.search == "" then
    page.footer:SetText("Showing " .. players .. " players · " .. total .. " characters in the guild")
  else
    page.footer:SetText("Showing " .. players .. " of " .. total .. " characters")
  end

  local g = self:Guild()
  local rec = g and state.selected and g.members[state.selected]
  if not rec and g then
    rec = g.members[UnitGUID("player") or ""]
    if rec then state.selected = rec.guid end
  end
  if card then
    local ok, err = pcall(fillCard, rec)
    if not ok then self:ReportError("the member card", err) end
  end
end

C:RegisterPage("roster", build, function() C:RefreshRoster() end)
