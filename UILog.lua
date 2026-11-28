-- Charter: officer-only change log.
local _, C = ...
local UI = C.UI
local col = UI.colors

local ROW_H = 26
local FILTERS = {
  { key = "all",    label = "All",        kinds = nil },
  { key = "joins",  label = "Joins",      kinds = { join = true, rejoin = true } },
  { key = "leaves", label = "Leaves",     kinds = { leave = true } },
  { key = "ranks",  label = "Ranks",      kinds = { promote = true, demote = true } },
  { key = "other",  label = "Milestones", kinds = { level = true, ["return"] = true, rename = true } },
}
local TAGS = {
  join    = { "Joined",   col.good },
  rejoin  = { "Rejoined", col.bad },
  leave   = { "Left",     col.bad },
  promote = { "Promoted", col.gold },
  demote  = { "Demoted",  col.purple },
  level   = { "Level up", col.blue },
  ["return"] = { "Returned", col.good },
  rename  = { "Renamed",  col.soft },
}

local state = { filter = "all", offset = 0 }
local page, rows, items = nil, {}, {}

local function makeRow(parent, i)
  local r = UI.Box(parent, col.panel, col.panel)
  r:SetSize(840, ROW_H - 2)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  r.tag = UI.Box(r, col.hover, col.hover)
  r.tag:SetSize(78, 18)
  r.tag:SetPoint("LEFT", 8, 0)
  r.tagText = UI.Text(r.tag, 11)
  r.tagText:SetPoint("CENTER")
  r.tagText:SetJustifyH("CENTER")
  r.text = UI.Text(r, 12, col.soft)
  r.text:SetPoint("LEFT", r.tag, "RIGHT", 12, 0)
  r.text:SetPoint("RIGHT", -130, 0)
  r.when = UI.Text(r, 11, col.muted)
  r.when:SetPoint("RIGHT", -12, 0)
  r.when:SetJustifyH("RIGHT")
  return r
end

local function filtered()
  wipe(items)
  local g = C:Guild()
  if not g then return end
  local kinds
  for _, f in ipairs(FILTERS) do if f.key == state.filter then kinds = f.kinds end end
  for i = #g.log, 1, -1 do
    local e = g.log[i]
    if not kinds or kinds[e.kind] then table.insert(items, e) end
  end
end

local function build(p)
  page = p
  local title = UI.Text(p, 15, col.text)
  title:SetPoint("TOPLEFT", 24, -20)
  title:SetText("Guild changes")

  local prev
  p.filters = {}
  for _, f in ipairs(FILTERS) do
    local b = UI.Button(p, f.label, 84, 26, "chip")
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", title, "RIGHT", 20, 0) end
    b:SetScript("OnClick", function()
      state.filter = f.key
      state.offset = 0
      C:RefreshLog()
    end)
    p.filters[f.key] = b
    prev = b
  end

  local export = UI.Button(p, "Export", 80, 26)
  export:SetPoint("TOPRIGHT", -24, -14)
  export:SetScript("OnClick", function() C:ExportLog() end)

  local area = CreateFrame("Frame", nil, p)
  area:SetPoint("TOPLEFT", 24, -54)
  area:SetPoint("BOTTOMRIGHT", -24, 36)
  area:EnableMouseWheel(true)
  area:SetScript("OnMouseWheel", function(_, delta)
    state.offset = math.max(0, state.offset - delta * 3)
    C:RefreshLog()
  end)
  p.area = area

  p.footer = UI.Text(p, 11, col.muted)
  p.footer:SetPoint("BOTTOMLEFT", 24, 14)
end

function C:RefreshLog()
  if not page then return end
  if not self:IAmOfficer() then
    self:ShowTab("roster")
    return
  end
  filtered()
  for key, b in pairs(page.filters) do UI.SetActive(b, key == state.filter) end
  local areaH = page.area:GetHeight()
  if not areaH or areaH < 50 then areaH = 400 end
  local visible = math.max(1, math.floor(areaH / ROW_H))
  local maxOffset = math.max(0, #items - visible)
  if state.offset > maxOffset then state.offset = maxOffset end
  for i = 1, visible do
    rows[i] = rows[i] or makeRow(page.area, i)
    local e = items[state.offset + i]
    local r = rows[i]
    if e then
      local tag = TAGS[e.kind] or { e.kind, col.soft }
      r.tagText:SetText(tag[1])
      r.tagText:SetTextColor(tag[2][1], tag[2][2], tag[2][3])
      local who = "|c" .. self.ClassHex(e.class) .. self.DisplayName(e.name) .. "|r"
      r.text:SetText(who .. " " .. (e.text or "") .. (e.by and ("|cff8d93a0, by " .. e.by .. "|r") or ""))
      r.when:SetText(self.Ago(e.t))
      r:Show()
    else
      r:Hide()
    end
  end
  for i = visible + 1, #rows do rows[i]:Hide() end
  local g = self:Guild()
  if g and #g.log == 0 then
    page.footer:SetText("Nothing yet. Changes appear here from your first scan onwards. Only officers see this tab.")
  else
    page.footer:SetText(#items .. " entries · recorded by your client while it was online or at your next login · officers only")
  end
end

function C:ExportLog()
  local g = self:Guild()
  if not g then return end
  local lines = { "Date,Type,Name,Details,By" }
  for i = #g.log, 1, -1 do
    local e = g.log[i]
    local function q(s) return '"' .. tostring(s or ""):gsub('"', '""') .. '"' end
    table.insert(lines, table.concat({
      date("%Y-%m-%d %H:%M", e.t), q(e.kind), q(self.DisplayName(e.name)), q(e.text), q(e.by),
    }, ","))
  end
  UI.ShowExport("Change log export", table.concat(lines, "\n"))
end

C:RegisterPage("log", build, function() C:RefreshLog() end)
