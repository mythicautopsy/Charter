-- Charter: settings page.
local _, C = ...
local UI = C.UI
local col = UI.colors

local page

local function row(parent, y, label, hint)
  local l = UI.Text(parent, 13, col.text)
  l:SetPoint("TOPLEFT", 24, y)
  l:SetText(label)
  local h = UI.Text(parent, 11, col.muted)
  h:SetPoint("TOPLEFT", 24, y - 18)
  h:SetPoint("RIGHT", parent, "LEFT", 560, 0)
  h:SetWordWrap(true)
  h:SetText(hint or "")
  return l, h
end

local function stepper(parent, y, get, set, min, max)
  local minus = UI.Button(parent, "-", 28, 26)
  minus:SetPoint("TOPLEFT", 600, y)
  local value = UI.Text(parent, 13, col.text)
  value:SetPoint("LEFT", minus, "RIGHT", 10, 0)
  value:SetWidth(40)
  value:SetJustifyH("CENTER")
  local plus = UI.Button(parent, "+", 28, 26)
  plus:SetPoint("LEFT", value, "RIGHT", 10, 0)
  local function paint() value:SetText(tostring(get())) end
  minus:SetScript("OnClick", function() set(math.max(min, get() - 1)); paint() end)
  plus:SetScript("OnClick", function() set(math.min(max, get() + 1)); paint() end)
  paint()
  return { minus = minus, plus = plus, paint = paint }
end

local function toggle(parent, y, get, set)
  local b = UI.Button(parent, "", 70, 26, "chip")
  b:SetPoint("TOPLEFT", 600, y)
  local function paint()
    b.text:SetText(get() and "On" or "Off")
    UI.SetActive(b, get())
  end
  b:SetScript("OnClick", function() set(not get()); paint() end)
  paint()
  return { button = b, paint = paint }
end

local function build(p)
  page = p
  local s = C.db.settings

  local title = UI.Text(p, 15, col.text)
  title:SetPoint("TOPLEFT", 24, -20)
  title:SetText("Settings")

  row(p, -60, "Officer ranks", "Ranks from the top down to this number count as officers when Charter checks who changed join dates or notes. 0 is the Guild Master, 1 the rank below, and so on. Set by the Guild Master and shared with everyone running Charter.")
  p.officer = stepper(p, -60, function() return C:OfficerRankMax() end, function(v)
    local g = C:Guild()
    if g then C:EditField(g.guildRec, "officerRanks", v) end
  end, 0, 9)

  row(p, -130, "Inactive after (days)", "Members offline this long count as inactive, and are logged as returning when they come back.")
  p.inactive = stepper(p, -130, function() return s.inactiveDays end, function(v) s.inactiveDays = v end, 7, 180)

  row(p, -190, "Share data with guildmates", "Sync profiles, alts and join dates with others running Charter. Officer notes only go to officers.")
  p.sync = toggle(p, -190, function() return s.syncEnabled end, function(v) s.syncEnabled = v end)

  row(p, -250, "Open Charter instead of the guild window", "The guild key (J) and the guild button open Charter. Use the Guild tab, or /charter guild, to reach the game's window. In combat the game's window opens as usual. You can also bind a key: Options > Keybindings > AddOns > Charter.")
  p.replace = toggle(p, -250, function() return s.replaceGuild end, function(v) s.replaceGuild = v end)

  row(p, -320, "Debug messages", "Print extra details in chat. Useful when testing.")
  p.debug = toggle(p, -320, function() return s.debug end, function(v) s.debug = v end)

  local divider = UI.Divider(p)
  divider:SetPoint("TOPLEFT", 24, -370)
  divider:SetPoint("TOPRIGHT", -24, -370)

  local syncNow = UI.Button(p, "Sync now", 110, 28, "primary")
  syncNow:SetPoint("TOPLEFT", 24, -390)
  syncNow:SetScript("OnClick", function() C:StartSync(true) end)

  local scan = UI.Button(p, "Rescan roster", 120, 28)
  scan:SetPoint("LEFT", syncNow, "RIGHT", 8, 0)
  scan:SetScript("OnClick", function() C:RequestRoster(true); C:Print("Roster scan requested.") end)

  local probe = UI.Button(p, "Run probe", 110, 28)
  probe:SetPoint("LEFT", scan, "RIGHT", 8, 0)
  probe:SetScript("OnClick", function() C:RunProbe() end)
  probe.tip = "Prints what guild data the game gives addons. Share the output when reporting a problem."

  local exportRoster = UI.Button(p, "Export roster", 120, 28)
  exportRoster:SetPoint("LEFT", probe, "RIGHT", 8, 0)
  exportRoster:SetScript("OnClick", function() C:ExportRoster() end)

  local reset = UI.Button(p, "Clear guild data", 130, 28)
  reset:SetPoint("LEFT", exportRoster, "RIGHT", 8, 0)
  reset:SetScript("OnClick", function() StaticPopup_Show("CHARTER_RESET_GUILD") end)

  p.version = UI.Text(p, 11, col.muted)
  p.version:SetPoint("BOTTOMLEFT", 24, 16)
end

function C:ExportRoster()
  local g = self:Guild()
  if not g then return end
  local officer = self:IAmOfficer()
  local header = "Name,Level,Class,Rank,Main,Joined,Last online,Discord,Role,Plays,Professions,Guild note,Public note"
  if officer then header = header .. ",Officer note,Officer note (game)" end
  local lines = { header }
  local function q(v) return '"' .. tostring(v or ""):gsub('"', '""') .. '"' end
  local list = {}
  for _, rec in pairs(g.members) do table.insert(list, rec) end
  table.sort(list, function(a, b) return (a.rankIndex or 99) < (b.rankIndex or 99) end)
  for _, rec in ipairs(list) do
    local main = self:MainOf(rec)
    local owner = main or rec
    local joined, before = self:JoinInfo(rec)
    local cells = {
      q(self.DisplayName(rec.name)), rec.level or "", q(rec.class), q(rec.rankName),
      q(main and self.DisplayName(main.name) or ""),
      joined and ((before and "before " or "") .. date("%Y-%m-%d", joined)) or "",
      rec.online and "online" or (rec.lastOnline and date("%Y-%m-%d", rec.lastOnline) or ""),
      q(self:FieldValue(owner, "discord")), q(self:FieldValue(owner, "role")), q(self:FieldValue(owner, "plays")),
      q(self:ProfessionText(rec, "; ")), q(self:FieldValue(rec, "gnote")), q(rec.pnote),
    }
    if officer then
      table.insert(cells, q(self:FieldValue(rec, "onote")))
      table.insert(cells, q(rec.gameONote))
    end
    table.insert(lines, table.concat(cells, ","))
  end
  UI.ShowExport("Roster export", table.concat(lines, "\n"))
end

C:RegisterPage("settings", build, function(p)
  local gm = C:IAmGuildMaster()
  p.officer.minus:SetEnabled(gm)
  p.officer.plus:SetEnabled(gm)
  p.officer.paint()
  p.inactive.paint()
  p.sync.paint()
  p.replace.paint()
  p.debug.paint()
  local g = C:Guild()
  local users = 0
  if g then
    for _, rec in pairs(g.members) do if rec.hasCharter then users = users + 1 end end
  end
  p.version:SetText("Charter " .. C.VERSION .. " · " .. users .. " guildmates seen running Charter · /charter probe reports what the game gives addons")
end)
