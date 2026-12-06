-- Charter: overview - the guild at a glance: headline numbers, members by
-- rank, classes and levels, guild information, and (officers) the last week.
local _, C = ...
local UI = C.UI
local col = UI.colors

local page
local MUTED = "|cff8d93a0"

local function heading(parent, text, x, y)
  local h = UI.Text(parent, 11, col.gold)
  h:SetPoint("TOPLEFT", x, y)
  h:SetText(text)
  return h
end

-- A list of labelled bars: label on the left, count on the right, a thin
-- bar underneath scaled to the largest value.
local function barList(parent, x, y, w)
  local list = { rows = {}, x = x, y = y, w = w, parent = parent }
  function list:Set(items)
    local max = 1
    for _, it in ipairs(items) do if it.n > max then max = it.n end end
    for i, it in ipairs(items) do
      local r = self.rows[i]
      if not r then
        r = {}
        r.label = UI.Text(self.parent, 12, col.text)
        r.count = UI.Text(self.parent, 12, col.soft)
        r.count:SetJustifyH("RIGHT")
        r.track = self.parent:CreateTexture(nil, "ARTWORK")
        r.track:SetColorTexture(col.well[1], col.well[2], col.well[3], 1)
        r.bar = self.parent:CreateTexture(nil, "OVERLAY")
        self.rows[i] = r
      end
      local top = self.y - (i - 1) * 26
      r.label:ClearAllPoints()
      r.label:SetPoint("TOPLEFT", self.x, top)
      r.label:SetText(it.label)
      r.count:ClearAllPoints()
      r.count:SetPoint("TOPRIGHT", self.parent, "TOPLEFT", self.x + self.w, top)
      r.count:SetText(it.n)
      r.track:ClearAllPoints()
      r.track:SetPoint("TOPLEFT", self.x, top - 16)
      r.track:SetSize(self.w, 4)
      r.bar:ClearAllPoints()
      r.bar:SetPoint("TOPLEFT", self.x, top - 16)
      r.bar:SetSize(math.max(1, self.w * it.n / max), 4)
      local c = it.color or col.gold
      r.bar:SetColorTexture(c[1], c[2], c[3], 0.9)
      for _, part in pairs({ r.label, r.count, r.track, r.bar }) do part:Show() end
    end
    for i = #items + 1, #self.rows do
      for _, part in pairs(self.rows[i]) do part:Hide() end
    end
    return #items * 26
  end
  return list
end

local STATS = {
  { "chars",    "Characters" },
  { "players",  "Players" },
  { "online",   "Online now" },
  { "active",   "Active this week" },
  { "inactive", "Inactive" },
  { "max",      "At max level" },
  { "charter",  "Using Charter" },
}

local function build(p)
  page = p

  -- headline numbers
  p.stats = {}
  local prev
  for _, s in ipairs(STATS) do
    local tile = UI.Stat(p, s[2], 116)
    if prev then tile:SetPoint("LEFT", prev, "RIGHT", 8, 0) else tile:SetPoint("TOPLEFT", 16, -14) end
    p.stats[s[1]] = tile
    prev = tile
  end

  -- column 1: ranks
  heading(p, "MEMBERS BY RANK", 16, -74)
  p.ranks = barList(p, 16, -94, 250)

  -- column 2: classes, then levels
  heading(p, "CLASSES", 290, -74)
  p.classes = barList(p, 290, -94, 250)
  p.levelsHead = heading(p, "LEVELS", 290, -360)
  p.levels = barList(p, 290, -380, 250)

  -- column 3: guild information, actions, the last week
  local x = 566
  heading(p, "GUILD INFORMATION", x, -74)
  p.info = UI.Box(p, col.well, col.well)
  p.info:SetPoint("TOPLEFT", x, -92)
  p.info:SetSize(312, 200)
  p.info.text = UI.Text(p.info, 12, col.text)
  p.info.text:SetPoint("TOPLEFT", 10, -8)
  p.info.text:SetPoint("BOTTOMRIGHT", -10, 8)
  p.info.text:SetWordWrap(true)
  p.info.text:SetJustifyV("TOP")
  p.infoEdit = UI.Button(p, "Edit", 70, 22)
  p.infoEdit:SetPoint("TOPRIGHT", p.info, "BOTTOMRIGHT", 0, -6)
  p.infoEdit:SetScript("OnClick", function()
    UI.Prompt("Guild information", {
      { label = "Shown in the guild window (500 characters)", value = C:GetGuildInfoText(), max = 500 },
    }, function(v) C:SetGuildInfoText(v[1]) end, "WoW Forever may block addons from changing this. If it doesn't change, edit it in the game's guild window.")
  end)

  p.weekHead = heading(p, "THE LAST 7 DAYS", x, -330)
  p.week = UI.Text(p, 12, col.soft)
  p.week:SetPoint("TOPLEFT", x, -348)
  p.week:SetWidth(312)
  p.week:SetJustifyV("TOP")
  p.week:SetSpacing(4)

  local game = UI.Button(p, "Open the game's guild window", 220, 26)
  game:SetPoint("BOTTOMLEFT", x, 16)
  game:SetScript("OnClick", function()
    if _G.CharterFrame then _G.CharterFrame:Hide() end
    C:OpenGameGuildWindow()
  end)

  C:Listen("GUILD_TEXT_UPDATED", function() C:RefreshOverview() end)
end

local LEVEL_BANDS = { { 1, 19 }, { 20, 39 }, { 40, 59 } }

function C:RefreshOverview()
  if not page then return end
  local g = self:Guild()
  local info = self:GetGuildInfoText()
  page.info.text:SetText(info ~= "" and info or (MUTED .. "No guild information.|r"))
  page.infoEdit:SetShown(self:CanEditGuildInfo())
  if not g then return end

  local now = self.Now()
  local weekAgo = now - 7 * 86400
  local inactiveAge = (self.db.settings.inactiveDays or 30) * 86400
  local maxLevel = self.db.settings.milestoneLevel or 60
  local n = { chars = 0, players = 0, online = 0, active = 0, inactive = 0, max = 0, charter = 0 }
  local byRank, rankNames, byClass, byBand = {}, {}, {}, {}
  local seenPlayer = {}
  for _, rec in pairs(g.members) do
    n.chars = n.chars + 1
    if rec.online then n.online = n.online + 1 end
    if (rec.level or 0) >= maxLevel then n.max = n.max + 1 end
    if rec.charterSeen and rec.charterSeen > weekAgo then n.charter = n.charter + 1 end
    local i = rec.rankIndex or 99
    byRank[i] = (byRank[i] or 0) + 1
    rankNames[i] = rankNames[i] or rec.rankName
    if rec.class then byClass[rec.class] = (byClass[rec.class] or 0) + 1 end
    local lvl = rec.level or 0
    local band = lvl >= maxLevel and "max" or (lvl >= 40 and 3) or (lvl >= 20 and 2) or 1
    byBand[band] = (byBand[band] or 0) + 1
    -- players: a main and its alts count once
    local main = self:PlayerOf(rec)
    if not seenPlayer[main.guid] then
      seenPlayer[main.guid] = true
      n.players = n.players + 1
      local last = self:PlayerLastOnline(rec)
      if last >= weekAgo then n.active = n.active + 1 end
      if last > 0 and now - last > inactiveAge then n.inactive = n.inactive + 1 end
    end
  end
  for key, tile in pairs(page.stats) do tile.value:SetText(n[key]) end

  -- ranks, highest first
  local ranks, officerMax = {}, self:OfficerRankMax()
  local idx = {}
  for i in pairs(byRank) do idx[#idx + 1] = i end
  table.sort(idx)
  for _, i in ipairs(idx) do
    ranks[#ranks + 1] = {
      label = (rankNames[i] or ("Rank " .. i)) .. (i <= officerMax and " |cffe0b252(officer)|r" or ""),
      n = byRank[i],
    }
  end
  page.ranks:Set(ranks)

  -- classes, most first
  local classes = {}
  for class, count in pairs(byClass) do
    local r, gr, b = self.ClassColor(class)
    classes[#classes + 1] = { label = "|c" .. self.ClassHex(class) .. self.ClassName(class) .. "|r", n = count, color = { r, gr, b } }
  end
  table.sort(classes, function(a, b) return a.n > b.n end)
  local h = page.classes:Set(classes)

  -- levels, below the classes
  local levels = {}
  for b, range in ipairs(LEVEL_BANDS) do
    levels[#levels + 1] = { label = "Level " .. range[1] .. "-" .. range[2], n = byBand[b] or 0 }
  end
  levels[#levels + 1] = { label = "Level " .. maxLevel, n = byBand.max or 0 }
  local top = -94 - h - 20
  page.levelsHead:ClearAllPoints()
  page.levelsHead:SetPoint("TOPLEFT", 290, top)
  page.levels.y = top - 20
  page.levels:Set(levels)

  -- the last week, from the change log (officers only)
  local officer = self:IAmOfficer()
  page.weekHead:SetShown(officer)
  page.week:SetShown(officer)
  if officer then
    local counts = {}
    for i = #g.log, 1, -1 do
      local e = g.log[i]
      if (e.t or 0) < weekAgo then break end
      counts[e.kind] = (counts[e.kind] or 0) + 1
    end
    local function line(label, k1, k2)
      return label .. "  " .. MUTED .. ((counts[k1] or 0) + (k2 and counts[k2] or 0)) .. "|r"
    end
    page.week:SetText(table.concat({
      line("Joined", "join", "rejoin"),
      line("Left or removed", "leave"),
      line("Promoted", "promote"),
      line("Demoted", "demote"),
      line("Reached level " .. maxLevel, "level"),
      line("Came back after a break", "return"),
    }, "\n"))
  end
end

C:RegisterPage("overview", build, function() C:RefreshOverview() end)
C:On("GUILD_ROSTER_UPDATE", function() if page and page:IsShown() then C:RefreshOverview() end end)
