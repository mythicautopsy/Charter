-- Charter: Calendar - guild raids imported from Raid-Helper. Left: upcoming
-- raids (then recent ones). Right: the chosen raid's teams and groups, each
-- player in class colour with whether they're online. Officers import,
-- change the time, remove, and say who an unknown sign-up is.
local _, C = ...
local UI = C.UI
local col = UI.colors

local LIST_X, LIST_W = 24, 180
local AREA_X = LIST_X + LIST_W + 20
local ROW_H = 46          -- a raid in the list
local LINE_H = 18         -- a player in a group
local GROUP_W_MIN = 132
local GOLD, MUTED, GOOD = "|cffe0b252", "|cff8d93a0", "|cff7fd18b"

local page
local state = { selected = nil, missing = false, tab = {} }   -- tab[raid id] = team name or "\1all"
local rows, lines = {}, {}

-- Date and time picker --------------------------------------------------------------------
-- C:ShowWhenPicker{ heading, t (epoch, optional), title (optional: shows a
-- title box), onSave = function(t, title) } — a month calendar, hour and
-- minute steppers, and quick raid times. Times are local.

local picker
local poster   -- the full-screen raid view (Export)
local QUICK_TIMES = { { 19, 0 }, { 19, 30 }, { 20, 0 }, { 20, 30 }, { 21, 0 } }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July",
  "August", "September", "October", "November", "December" }

local function defaultWhen()
  -- today at 20:00, or tomorrow if that's gone
  local now = date("*t")
  local t = time({ year = now.year, month = now.month, day = now.day, hour = 20, min = 0, sec = 0 })
  if t < time() then
    local tm = date("*t", time() + 86400)
    t = time({ year = tm.year, month = tm.month, day = tm.day, hour = 20, min = 0, sec = 0 })
  end
  return t
end

local function stepper(parent, x, y, onStep)
  local minus = UI.Button(parent, "-", 26, 26)
  minus:SetPoint("TOPLEFT", x, y)
  local box = UI.Box(parent, col.well)
  box:SetSize(40, 26)
  box:SetPoint("LEFT", minus, "RIGHT", 4, 0)
  local val = UI.Text(box, 14, col.text)
  val:SetPoint("CENTER")
  local plus = UI.Button(parent, "+", 26, 26)
  plus:SetPoint("LEFT", box, "RIGHT", 4, 0)
  minus:SetScript("OnClick", function() onStep(-1) end)
  plus:SetScript("OnClick", function() onStep(1) end)
  box:EnableMouseWheel(true)
  box:SetScript("OnMouseWheel", function(_, delta) onStep(delta > 0 and 1 or -1) end)
  return val, minus
end

local function buildPicker()
  local f = UI.Box(UIParent, col.bg, col.gold)
  f:SetFrameStrata("DIALOG")
  f:SetFrameLevel(50)
  f:SetWidth(332)
  f:SetPoint("CENTER", 0, 40)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.heading = UI.Text(f, 14)
  f.heading:SetPoint("TOPLEFT", 16, -14)

  f.titleLabel = UI.Text(f, 11, col.muted)
  f.titleLabel:SetText("Title")
  f.titleBox = UI.EditBox(f, 300, 26)
  f.titleBox.edit:SetMaxLetters(60)

  f.prev = UI.Button(f, "<", 26, 24)
  f.next = UI.Button(f, ">", 26, 24)
  f.month = UI.Text(f, 13, col.gold)
  f.month:SetJustifyH("CENTER")
  f.days, f.wk = {}, {}
  for i, wd in ipairs({ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }) do
    local t = UI.Text(f, 10, col.muted)
    t:SetText(wd)
    t:SetJustifyH("CENTER")
    t:SetWidth(42)
    f.wk[i] = t
  end
  for i = 1, 42 do
    local b = UI.Button(f, "", 40, 26, "chip")
    b:SetScript("OnClick", function(self)
      if not self.day then return end
      f.sel.year, f.sel.month, f.sel.day = f.view.year, f.view.month, self.day
      f:Redraw()
    end)
    f.days[i] = b
  end
  f.timeLabel = UI.Text(f, 11, col.muted)
  f.timeLabel:SetText("TIME")
  f.quick = {}
  for i, qt in ipairs(QUICK_TIMES) do
    local b = UI.Button(f, string.format("%02d:%02d", qt[1], qt[2]), 56, 22, "chip")
    b:SetScript("OnClick", function()
      f.sel.hour, f.sel.min = qt[1], qt[2]
      f:Redraw()
    end)
    f.quick[i] = b
  end
  f.preview = UI.Text(f, 12, col.soft)
  f.preview:SetJustifyH("LEFT")
  f.preview:SetWordWrap(false)
  f.save = UI.Button(f, "Save", 90, 26, "primary")
  f.save:SetPoint("BOTTOMRIGHT", -16, 14)
  f.cancel = UI.Button(f, "Cancel", 90, 26)
  f.cancel:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
  f.cancel:SetScript("OnClick", function() f:Hide() end)

  f.prev:SetScript("OnClick", function()
    f.view.month = f.view.month - 1
    if f.view.month < 1 then f.view.month, f.view.year = 12, f.view.year - 1 end
    f:Redraw()
  end)
  f.next:SetScript("OnClick", function()
    f.view.month = f.view.month + 1
    if f.view.month > 12 then f.view.month, f.view.year = 1, f.view.year + 1 end
    f:Redraw()
  end)

  -- lays out from the top; y depends on whether the title box shows
  function f:Layout()
    local y = 42
    self.titleLabel:SetShown(self.withTitle)
    self.titleBox:SetShown(self.withTitle)
    if self.withTitle then
      self.titleLabel:ClearAllPoints()
      self.titleLabel:SetPoint("TOPLEFT", 16, -y)
      self.titleBox:ClearAllPoints()
      self.titleBox:SetPoint("TOPLEFT", 16, -(y + 16))
      y = y + 54
    end
    self.prev:ClearAllPoints()
    self.prev:SetPoint("TOPLEFT", 16, -y)
    self.next:ClearAllPoints()
    self.next:SetPoint("TOPRIGHT", -16, -y)
    self.month:ClearAllPoints()
    self.month:SetPoint("TOP", 0, -(y + 5))
    y = y + 32
    for i, t in ipairs(self.wk) do
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 16 + (i - 1) * 43, -y)
    end
    y = y + 16
    for i, b in ipairs(self.days) do
      local r, c = math.floor((i - 1) / 7), (i - 1) % 7
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 16 + c * 43, -(y + r * 29))
    end
    y = y + 6 * 29 + 10
    self.timeLabel:ClearAllPoints()
    self.timeLabel:SetPoint("TOPLEFT", 16, -(y + 8))
    if not self.hourVal then
      self.hourVal, self.hourMinus = stepper(self, 60, -y, function(d)
        self.sel.hour = (self.sel.hour + d) % 24
        self:Redraw()
      end)
      self.colon = UI.Text(self, 14, col.text)
      self.colon:SetText(":")
      -- minutes in steps of 15 (an odd time like :37 snaps to :30 or :45)
      self.minVal, self.minMinus = stepper(self, 182, -y, function(d)
        local m = self.sel.min
        if d > 0 then m = (m - m % 15) + 15 else m = (m % 15 == 0) and (m - 15) or (m - m % 15) end
        if m < 0 then m = 45 self.sel.hour = (self.sel.hour - 1) % 24
        elseif m >= 60 then m = 0 self.sel.hour = (self.sel.hour + 1) % 24 end
        self.sel.min = m
        self:Redraw()
      end)
    end
    self.hourMinus:ClearAllPoints()
    self.hourMinus:SetPoint("TOPLEFT", 60, -y)
    self.minMinus:ClearAllPoints()
    self.minMinus:SetPoint("TOPLEFT", 182, -y)
    self.colon:ClearAllPoints()
    self.colon:SetPoint("TOPLEFT", 170, -(y + 5))
    y = y + 34
    for i, b in ipairs(self.quick) do
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 16 + (i - 1) * 60, -y)
    end
    y = y + 32
    self.preview:ClearAllPoints()
    self.preview:SetPoint("TOPLEFT", 16, -y)
    self.preview:SetWidth(300)
    y = y + 24
    self:SetHeight(y + 52)
  end

  function f:Value()
    local sv = self.sel
    return time({ year = sv.year, month = sv.month, day = sv.day, hour = sv.hour, min = sv.min, sec = 0 })
  end

  function f:Redraw()
    local v, sv = self.view, self.sel
    self.month:SetText(MONTHS[v.month] .. " " .. v.year)
    local first = date("*t", time({ year = v.year, month = v.month, day = 1, hour = 12 }))
    local offset = (first.wday + 5) % 7          -- Monday first
    local last = date("*t", time({ year = v.year, month = v.month + 1, day = 0, hour = 12 })).day
    local today = date("*t")
    for i, b in ipairs(self.days) do
      local day = i - offset
      if day >= 1 and day <= last then
        b.day = day
        local isToday = v.year == today.year and v.month == today.month and day == today.day
        local past = time({ year = v.year, month = v.month, day = day, hour = 23, min = 59 }) < time()
        b.text:SetText((isToday and "|cffe0b252" or (past and MUTED or "")) .. day .. ((isToday or past) and "|r" or ""))
        UI.SetActive(b, v.year == sv.year and v.month == sv.month and day == sv.day)
        b:Show()
      else
        b.day = nil
        b:Hide()
      end
    end
    self.hourVal:SetText(string.format("%02d", sv.hour))
    self.minVal:SetText(string.format("%02d", sv.min))
    for i, qt in ipairs(QUICK_TIMES) do UI.SetActive(self.quick[i], sv.hour == qt[1] and sv.min == qt[2]) end
    local t = self:Value()
    self.preview:SetText(C.EventWhen(t, true) .. MUTED .. "  ·  " .. C.Until(t) .. "|r")
  end

  tinsert(UISpecialFrames, "CharterWhenPicker")
  _G.CharterWhenPicker = f
  return f
end

function C:ShowWhenPicker(opts)
  picker = picker or buildPicker()
  local t = (opts.t and opts.t > 0) and opts.t or defaultWhen()
  local tm = date("*t", t)
  picker.sel = { year = tm.year, month = tm.month, day = tm.day, hour = tm.hour, min = tm.min }
  picker.view = { year = tm.year, month = tm.month }
  picker.heading:SetText(opts.heading or "When is the raid?")
  picker.withTitle = opts.title ~= nil
  picker.titleBox.edit:SetText(opts.title or "")
  picker:Layout()
  picker:Redraw()
  picker.save:SetText(opts.saveText or "Save")
  picker.save:SetScript("OnClick", function()
    local title = picker.withTitle and C.Clean(picker.titleBox.edit:GetText(), 60) or nil
    picker:Hide()
    opts.onSave(picker:Value(), title)
  end)
  picker:Show()
end

-- Import dialog --------------------------------------------------------------------------

local dialog

local function buildDialog()
  local d = UI.Box(UIParent, col.bg, col.gold)
  d:SetFrameStrata("DIALOG")
  d:SetSize(560, 470)
  d:SetPoint("CENTER", 0, 40)
  d:EnableMouse(true)
  d:SetMovable(true)
  d:RegisterForDrag("LeftButton")
  d:SetScript("OnDragStart", d.StartMoving)
  d:SetScript("OnDragStop", d.StopMovingOrSizing)
  d.title = UI.Text(d, 14)
  d.title:SetPoint("TOPLEFT", 16, -14)
  d.title:SetText("Import a raid from Raid-Helper")
  local hint = UI.Text(d, 11, col.muted)
  hint:SetPoint("TOPLEFT", 16, -34)
  hint:SetPoint("RIGHT", -16, 0)
  hint:SetWordWrap(true)
  hint:SetJustifyH("LEFT")
  hint:SetText("Paste Raid-Helper JSON below with Ctrl+V (Cmd+V on Mac): the comp tool's export for groups, or the event's "
    .. "sign-ups for bench, tentative and the rest. Pasting into a raid you have adds to it. Times are your local time.")

  local function field(label, x, y, w, placeholder)
    local l = UI.Text(d, 11, col.muted)
    l:SetPoint("TOPLEFT", x, y)
    l:SetText(label)
    local b = UI.EditBox(d, w, 26)
    b:SetPoint("TOPLEFT", x, y - 16)
    b.placeholder:SetText(placeholder)
    return b
  end
  d.name = field("Title", 16, -70, 260, "Raid")
  d.name.edit:SetMaxLetters(60)
  local whenLabel = UI.Text(d, 11, col.muted)
  whenLabel:SetPoint("TOPLEFT", 290, -70)
  whenLabel:SetText("When (your local time)")
  d.whenBtn = UI.Button(d, "Pick a date and time", 254, 26)
  d.whenBtn:SetPoint("TOPLEFT", 290, -86)
  function d:SetWhen(t)
    self.when = t
    self.whenBtn.text:SetText(t and C.EventWhen(t) or "Pick a date and time")
  end
  d.whenBtn:SetScript("OnClick", function()
    C:ShowWhenPicker({ heading = "When is the raid?", t = d.when, onSave = function(t) d:SetWhen(t) end })
  end)

  local well = UI.Box(d, col.well)
  well:SetPoint("TOPLEFT", 16, -122)
  well:SetPoint("BOTTOMRIGHT", -16, 76)
  local scroll = CreateFrame("ScrollFrame", "CharterEventImportScroll", well, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local e = CreateFrame("EditBox", nil, scroll)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetMaxLetters(0)
  e:SetFontObject(ChatFontNormal)
  UI.Font(e, 11)
  e:SetWidth(470)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  scroll:SetScrollChild(e)
  well:EnableMouse(true)
  well:SetScript("OnMouseDown", function() e:SetFocus() end)
  d.paste = e
  d.pasteHint = UI.Text(well, 12, col.muted)
  d.pasteHint:SetPoint("CENTER")
  d.pasteHint:SetText("Paste the Raid-Helper JSON here")

  d.status = UI.Text(d, 12, col.soft)
  d.status:SetPoint("BOTTOMLEFT", 16, 50)
  d.status:SetPoint("RIGHT", -16, 0)
  d.status:SetJustifyH("LEFT")
  d.status:SetWordWrap(false)

  -- read the paste as soon as it lands, and fill in what the JSON knows
  e:SetScript("OnTextChanged", function(self, user)
    local text = self:GetText()
    d.pasteHint:SetShown(text == "")
    d.parsed = nil
    if text == "" then d.status:SetText("") return end
    local ev, err = C:ParseRaidHelper(text)
    if not ev then
      d.status:SetText("|cffff9a8a" .. err .. "|r")
      return
    end
    d.parsed = ev
    local old = (d.target and C:Events()[d.target]) or C:Events()[ev.id]
    local nTeams = ev.teams and #ev.teams or 0
    d.status:SetText(GOOD .. "Found " .. #ev.slots .. " players" .. (nTeams > 0 and (" in " .. nTeams .. " teams") or "")
      .. ".|r" .. (old and (MUTED .. " Adds to \"" .. (old.title ~= "" and old.title or "Raid") .. "\"; everyone keeps their spot unless this is a comp.|r") or ""))
    local t = ev.t or (old and old.t)
    if d.name.edit:GetText() == "" then d.name.edit:SetText(ev.title or (old and old.title) or "") end
    if t and t > 0 and not d.when then d:SetWhen(t) end
  end)

  d.save = UI.Button(d, "Import", 100, 26, "primary")
  d.save:SetPoint("BOTTOMRIGHT", -16, 14)
  d.cancel = UI.Button(d, "Cancel", 90, 26)
  d.cancel:SetPoint("RIGHT", d.save, "LEFT", -8, 0)
  d.cancel:SetScript("OnClick", function() d:Hide() end)
  d.save:SetScript("OnClick", function()
    local ev = d.parsed
    if not ev then
      d.status:SetText("|cffff9a8aPaste Raid-Helper's JSON first.|r")
      return
    end
    local t = d.when
    if not t then
      d.status:SetText("|cffff9a8aPick the raid's date and time first.|r")
      return
    end
    local title = C.Clean(d.name.edit:GetText(), 60)
    if title == "" then title = "Raid" end
    local old = (d.target and C:Events()[d.target]) or C:Events()[ev.id]
    local added
    if old then
      added = C:MergeRaid(old, ev)
      ev = old
    end
    ev.t, ev.title = t, title
    C:SaveEvent(ev)
    state.selected = ev.id
    d:Hide()
    local found = 0
    for _, s in ipairs(ev.slots) do if s.c ~= "" then found = found + 1 end end
    if added then
      C:Print("Updated " .. ev.title .. ": " .. added .. " new player" .. (added == 1 and "" or "s")
        .. ", " .. #ev.slots .. " in all. Sent to guildmates running Charter.")
    else
      C:Print("Imported " .. ev.title .. " (" .. C.EventWhen(t) .. ") with " .. #ev.slots .. " players; "
        .. found .. " found in the guild. Sent to guildmates running Charter.")
    end
    if C.ShowTab then C:ShowTab("calendar") end
  end)
  tinsert(UISpecialFrames, "CharterEventImport")
  _G.CharterEventImport = d
  return d
end

-- target: a raid id to add to (bench and other sign-ups), or nil for a new one
function C:ShowEventImport(target)
  dialog = dialog or buildDialog()
  dialog.parsed = nil
  local ev = target and C:Events()[target]
  dialog.target = ev and target or nil
  dialog.title:SetText(ev and ("Add sign-ups to " .. (ev.title ~= "" and ev.title or "the raid")) or "Import a raid from Raid-Helper")
  dialog.name.edit:SetText(ev and ev.title or "")
  dialog:SetWhen(ev and ev.t and ev.t > 0 and ev.t or nil)
  dialog.paste:SetText("")
  dialog.status:SetText("")
  dialog:Show()
  dialog.paste:SetFocus()
end

-- Officer actions ---------------------------------------------------------------------------

local function editTime(ev)
  C:ShowWhenPicker({
    heading = "Change Raid Timing",
    title = ev.title or "",
    t = ev.t,
    onSave = function(nt, title)
      local copy = {}
      for k, val in pairs(ev) do copy[k] = val end
      copy.t = nt
      copy.title = (title and title ~= "") and title or "Raid"
      C:SaveEvent(copy)
    end,
  })
end

local function linkPrompt(slot)
  UI.Prompt("Who is " .. slot.raw .. "?", {
    { label = "Character name in the guild", value = "", placeholder = "First Surname", max = 40 },
  }, function(v)
    local rec = C:FindByName(v[1] or "")
    if not rec then
      C:Print("No guild member called \"" .. (v[1] or "") .. "\".")
      return
    end
    C:LinkSignup(slot, rec)
    C:Print(slot.raw .. " is now " .. C.DisplayName(rec.name) .. ", in this raid and later imports.")
  end, "Charter saves this on their Discord account, so everyone's imports find them from now on.")
end

-- Build --------------------------------------------------------------------------------------

local function build(p)
  page = p
  -- closing Charter (or leaving this tab) closes its pop-ups too
  p:HookScript("OnHide", function()
    if picker then picker:Hide() end
    if dialog then dialog:Hide() end
    if poster then poster:Hide() end
  end)

  local head = UI.Text(p, 11, col.gold)
  head:SetPoint("TOPLEFT", LIST_X, -18)
  head:SetText("RAIDS")

  p.import = UI.Button(p, "Import", 80, 24, "primary")
  p.import:SetPoint("TOPRIGHT", p, "TOPLEFT", LIST_X + LIST_W, -12)
  p.import.tip = "Officers: paste Raid-Helper's JSON to add or update a raid."
  p.import:SetScript("OnClick", function() C:ShowEventImport() end)

  p.list = CreateFrame("Frame", nil, p)
  p.list:SetPoint("TOPLEFT", LIST_X, -44)
  p.list:SetPoint("BOTTOMLEFT", LIST_X, 16)
  p.list:SetWidth(LIST_W)
  p.list:SetClipsChildren(true)

  p.listEmpty = UI.Text(p.list, 12, col.muted)
  p.listEmpty:SetPoint("TOPLEFT", 4, -6)
  p.listEmpty:SetWidth(LIST_W - 8)
  p.listEmpty:SetWordWrap(true)
  p.listEmpty:SetJustifyH("LEFT")

  -- the chosen raid
  local d = UI.Box(p, col.well, col.border)
  d:SetPoint("TOPLEFT", AREA_X, -12)
  d:SetPoint("BOTTOMRIGHT", -16, 16)
  p.detail = d
  -- line 1: title and a countdown badge; line 2: when, who, updated;
  -- line 3: your spot, players, online, and who isn't found
  d.title = UI.Text(d, 16)
  d.title:SetPoint("TOPLEFT", 16, -15)
  d.title:SetJustifyH("LEFT")
  d.title:SetWordWrap(false)
  d.chip = UI.Box(d, col.panel, col.gold)
  d.chip:SetHeight(20)
  d.chip:SetPoint("LEFT", d.title, "RIGHT", 10, 0)
  d.chip.text = UI.Text(d.chip, 11, col.gold)
  d.chip.text:SetPoint("CENTER")
  d.when = UI.Text(d, 11, col.muted)
  d.when:SetPoint("TOPLEFT", 16, -40)
  d.when:SetJustifyH("LEFT")
  d.when:SetWordWrap(false)
  d.me = UI.Text(d, 12, col.gold)
  d.me:SetPoint("TOPLEFT", 16, -63)
  d.me:SetJustifyH("LEFT")
  d.me:SetWordWrap(false)
  d.counts = UI.Text(d, 12, col.soft)
  d.counts:SetPoint("LEFT", d.me, "RIGHT", 0, 0)
  d.counts:SetJustifyH("LEFT")
  d.counts:SetWordWrap(false)
  d.missing = UI.Button(d, "", 120, 20, "chip")
  d.missing:SetPoint("LEFT", d.counts, "RIGHT", 10, 0)
  d.missing.tip = "Highlight the players Charter couldn't find in the guild. Right-click each one to say who they are."
  d.missing:SetScript("OnClick", function()
    state.missing = not state.missing
    C:RefreshCalendarPage()
  end)

  d.remove = UI.Button(d, "Remove", 80, 24)
  d.remove:SetPoint("TOPRIGHT", -14, -12)
  d.edit = UI.Button(d, "Change time", 104, 24)
  d.edit:SetPoint("RIGHT", d.remove, "LEFT", -6, 0)
  d.edit.tip = "Change the title, date or time. Guildmates get the change."
  d.invite = UI.Button(d, "Invite", 76, 24)
  d.invite.tip = "Invite the players in this team's groups who are online, then sort them into their groups. For the raid leader."
  d.discord = UI.Button(d, "Export", 80, 24)
  d.discord.tip = "Show the raid full screen, ready to screenshot and paste into Discord."
  d.addPlayer = UI.Button(d, "Add player", 96, 24)
  d.addPlayer:SetPoint("TOPRIGHT", -14, -42)
  d.addPlayer.tip = "Add a guild member by name. They start as signed up, not placed; drag them into a group."
  d.addSignups = UI.Button(d, "Add sign-ups", 104, 24)
  d.addSignups:SetPoint("RIGHT", d.addPlayer, "LEFT", -6, 0)
  d.addSignups.tip = "Paste the event's sign-ups from Raid-Helper to bring in bench, tentative, late and absent players. Everyone placed keeps their spot."

  d.empty = UI.Text(d, 12, col.muted)
  d.empty:SetPoint("TOPLEFT", 16, -16)
  d.empty:SetPoint("RIGHT", -16, 0)
  d.empty:SetJustifyH("LEFT")
  d.empty:SetWordWrap(true)

  local scroll = CreateFrame("ScrollFrame", "CharterCalendarScroll", d, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 10, -90)
  d.scrollTop = scroll
  scroll:SetPoint("BOTTOMRIGHT", -30, 10)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(200, 10)
  scroll:SetScrollChild(child)
  d.scroll, d.child = scroll, child
end

-- Raid list -----------------------------------------------------------------------------------

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, page.list)
  r:SetSize(LIST_W, ROW_H - 4)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.mark = r:CreateTexture(nil, "ARTWORK")
  r.mark:SetPoint("TOPLEFT")
  r.mark:SetPoint("BOTTOMLEFT")
  r.mark:SetWidth(3)
  r.mark:SetColorTexture(col.gold[1], col.gold[2], col.gold[3], 1)
  r.title = UI.Text(r, 13)
  r.title:SetPoint("TOPLEFT", 12, -6)
  r.title:SetJustifyH("LEFT")
  r.title:SetWordWrap(false)
  r.left = UI.Text(r, 11, col.muted)
  r.left:SetPoint("TOPRIGHT", -10, -7)
  r.left:SetJustifyH("RIGHT")
  r.title:SetPoint("RIGHT", r.left, "LEFT", -6, 0)
  r.sub = UI.Text(r, 11, col.soft)
  r.sub:SetPoint("TOPLEFT", 12, -24)
  r.sub:SetPoint("RIGHT", -10, 0)
  r.sub:SetJustifyH("LEFT")
  r.sub:SetWordWrap(false)
  function r:Paint()
    local c = (self.selected or self.hovered) and col.hover or col.panel
    self.bg:SetColorTexture(c[1], c[2], c[3], self.selected and 1 or (self.hovered and 1 or 0.6))
    self.mark:SetShown(self.selected)
  end
  r:SetScript("OnEnter", function(self) self.hovered = true self:Paint() end)
  r:SetScript("OnLeave", function(self) self.hovered = false self:Paint() end)
  r:SetScript("OnClick", function(self)
    state.selected = self.id
    C:RefreshCalendarPage()
  end)
  rows[i] = r
  return r
end

local pastLabel

local function fillList(up, past)
  local y, i = 0, 0
  local function add(ev, old)
    i = i + 1
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r.id = ev.id
    r.selected = ev.id == state.selected
    r.title:SetText((old and MUTED or "") .. (ev.title ~= "" and ev.title or "Raid"))
    r.left:SetText(old and "" or C.Until(ev.t))
    local mine = C:MySlot(ev)
    local place = mine and C.SlotPlace(mine) or ""
    r.sub:SetText((old and MUTED or "") .. C.EventWhen(ev.t) .. MUTED .. " · " .. #ev.slots .. " players"
      .. (place ~= "" and (" · |cffe0b252You: " .. place .. "|r") or ""))
    r:Paint()
    r:Show()
    y = y + ROW_H
  end
  for _, ev in ipairs(up) do add(ev, false) end
  if #past > 0 then
    if not pastLabel then
      pastLabel = UI.Text(page.list, 11, col.gold)
    end
    pastLabel:ClearAllPoints()
    pastLabel:SetPoint("TOPLEFT", 4, -(y + 8))
    pastLabel:SetText("EARLIER")
    pastLabel:Show()
    y = y + 30
    for _, ev in ipairs(past) do add(ev, true) end
  elseif pastLabel then
    pastLabel:Hide()
  end
  for j = i + 1, #rows do rows[j]:Hide() end
end

-- Groups ------------------------------------------------------------------------------------
-- The raid is drawn as zones: each group (5 players), then Bench, Not placed
-- (by role) and the other sign-ups. Officers drag players between zones, or
-- onto a player to swap them.

local zones = {}
local teamTabs = {}   -- the team tab buttons above the groups
local ALL = "\1all"
local current        -- the raid on screen
local drag           -- { slot, line } while an officer drags someone
local ghost

local BUFFS = {
  { class = "SHAMAN",  icon = "Spell_Nature_Windfury",            label = "Totems (Shaman)" },
  { class = "WARRIOR", icon = "Ability_Warrior_BattleShout",      label = "Battle Shout (Warrior)" },
  { class = "DRUID",   icon = "Spell_Nature_UnyeildingStamina",   label = "Leader of the Pack (Feral Druid)", spec = { feral = true, guardian = true } },
}

-- Which group buffs a set of players brings: list of { def, present }
local function groupBuffs(slots)
  local out = {}
  for _, b in ipairs(BUFFS) do
    local has = false
    for _, s in ipairs(slots) do
      local rec = C:ResolveSignup(s)
      local cls = (rec and rec.class) or s.cls
      if cls == b.class and (not b.spec or b.spec[(s.spec or ""):lower()]) then has = true end
    end
    out[#out + 1] = { def = b, present = has }
  end
  return out
end

local function zone(i)
  local z = zones[i]
  if z then return z end
  z = CreateFrame("Frame", nil, page.detail.child)
  z:EnableMouse(true)
  z:SetScript("OnEnter", function(self)
    if drag or not self.buffs then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self.label:GetText():gsub("|T.-|t", ""):gsub("%s+$", ""), 1, 1, 1)
    for _, b in ipairs(self.buffs) do
      if b.present then GameTooltip:AddLine("Has " .. b.def.label, 0.5, 0.82, 0.55)
      else GameTooltip:AddLine("No " .. b.def.label, 0.55, 0.58, 0.63) end
    end
    GameTooltip:Show()
  end)
  z:SetScript("OnLeave", function() GameTooltip:Hide() end)
  z.bg = z:CreateTexture(nil, "BACKGROUND")
  z.bg:SetAllPoints()
  z.bg:SetColorTexture(col.panel[1], col.panel[2], col.panel[3], 0.55)
  z.hi = z:CreateTexture(nil, "BORDER")
  z.hi:SetAllPoints()
  z.hi:SetColorTexture(col.gold[1], col.gold[2], col.gold[3], 0.16)
  z.hi:Hide()
  z.label = UI.Text(z, 11, col.muted)
  z.label:SetPoint("TOPLEFT", 6, -4)
  z.label:SetJustifyH("LEFT")
  z.empties = {}
  z.count = UI.Text(z, 10, col.muted)
  z.count:SetPoint("TOPRIGHT", -6, -5)
  z.count:SetJustifyH("RIGHT")
  zones[i] = z
  return z
end

local function lineUnderMouse()
  for _, l in ipairs(lines) do
    if l:IsShown() and l ~= (drag and drag.line) and l:IsMouseOver() then return l end
  end
end

local function zoneUnderMouse()
  for _, z in ipairs(zones) do
    if z:IsShown() and z:IsMouseOver() then return z end
  end
end

local endDrag
local function buildGhost()
  ghost = UI.Box(UIParent, col.bg, col.gold)
  ghost:SetFrameStrata("TOOLTIP")
  ghost:SetSize(150, 22)
  ghost.text = UI.Text(ghost, 12)
  ghost.text:SetPoint("LEFT", 8, 0)
  ghost.text:SetPoint("RIGHT", -8, 0)
  ghost.text:SetJustifyH("LEFT")
  ghost.text:SetWordWrap(false)
  ghost:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / sc + 14, y / sc)
    local over = lineUnderMouse()
    local z = not over and zoneUnderMouse()
    for _, zz in ipairs(zones) do zz.hi:SetShown(zz == z) end
    for _, l in ipairs(lines) do
      if l:IsShown() then l.hl:SetShown(l == over or l == drag.line) end
    end
    -- hold over a team's tab to open it, then drop into one of its groups
    local tabOver
    for _, b in ipairs(teamTabs) do
      if b:IsShown() and b:IsMouseOver() then tabOver = b end
    end
    if tabOver ~= self.tabOver then
      self.tabOver, self.tabSince = tabOver, GetTime()
    elseif tabOver and current and GetTime() - self.tabSince > 0.45 and state.tab[current.id] ~= tabOver.key then
      state.tab[current.id] = tabOver.key
      C:RefreshCalendarPage()
    end
    -- the button that started the drag may have been redrawn: watch the mouse
    if not IsMouseButtonDown("LeftButton") then endDrag() end
  end)
end

function endDrag()
  if not drag then return end
  local d = drag
  drag = nil
  ghost:Hide()
  for _, z in ipairs(zones) do z.hi:Hide() end
  for _, l in ipairs(lines) do l.hl:Hide() end
  d.line.dragEnd = GetTime()
  if not current then return end
  local over = lineUnderMouse()
  local ok, why
  if over and over.slot then
    ok, why = C:MoveSlot(current, d.slot, { swap = over.slot })
  else
    local z = zoneUnderMouse()
    if z and z.dest then ok, why = C:MoveSlot(current, d.slot, z.dest) end
  end
  if why then C:Print(why) end
end

local function startDrag(l)
  if not (current and l.slot and C:IAmOfficer()) then return end
  if not ghost then buildGhost() end
  drag = { slot = l.slot, line = l }
  ghost.text:SetText(l.text:GetText())
  ghost:Show()
  GameTooltip:Hide()
end

-- Spec icons (Raid-Helper's spec names, per class) --------------------------------------
local SPEC_ICON = {
  WARRIOR = { arms = "Ability_Warrior_SavageBlow", fury = "Ability_Warrior_InnerRage", protection = "Ability_Warrior_DefensiveStance" },
  PALADIN = { holy = "Spell_Holy_HolyBolt", protection = "Spell_Holy_DevotionAura", retribution = "Spell_Holy_AuraOfLight",
              shockadin = "Spell_Holy_SearingLight" },
  HUNTER  = { beastmastery = "Ability_Hunter_BeastTaming", marksmanship = "Ability_Marksmanship", survival = "Ability_Hunter_SwiftStrike" },
  ROGUE   = { assassination = "Ability_Rogue_Eviscerate", combat = "Ability_BackStab", subtlety = "Ability_Stealth" },
  PRIEST  = { discipline = "Spell_Holy_WordFortitude", holy = "Spell_Holy_GreaterHeal", shadow = "Spell_Shadow_ShadowWordPain",
              smite = "Spell_Holy_HolySmite" },
  SHAMAN  = { elemental = "Spell_Nature_Lightning", enhancement = "Spell_Nature_LightningShield", restoration = "Spell_Nature_MagicImmunity" },
  MAGE    = { arcane = "Spell_Holy_MagicalSentry", fire = "Spell_Fire_FireBolt02", frost = "Spell_Frost_FrostBolt02" },
  WARLOCK = { affliction = "Spell_Shadow_DeathCoil", demonology = "Spell_Shadow_Metamorphosis", destruction = "Spell_Shadow_RainOfFire" },
  DRUID   = { balance = "Spell_Nature_StarFall", feral = "Ability_Druid_CatForm", guardian = "Ability_Racial_BearForm",
              restoration = "Spell_Nature_HealingTouch" },
}

-- Show a spec icon, or the class icon when the spec isn't known.
local function setIcon(tex, class, spec)
  local key = (spec or ""):lower():gsub("[^%a]", "")
  local file = class and SPEC_ICON[class] and SPEC_ICON[class][key]
  if file then
    tex:SetTexture("Interface\\Icons\\" .. file)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:Show()
  elseif class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
    tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    tex:Show()
  else
    tex:Hide()
  end
end

local function nameOf(slot)
  local rec = C:ResolveSignup(slot)
  return rec and C.DisplayName(rec.name) or C.SignupDisplayName(slot)
end

-- Right-click on a player. Officers: raid leader, tanks, heals, who it is,
-- take out. Everyone: whisper, member options, "this is me".
local function slotMenu(owner, ev, s, rec)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    if rec then C:ShowNameMenu(owner, rec, rec.name) end
    return
  end
  local officer = C:IAmOfficer()
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(nameOf(s))
    if officer then
      for _, t in ipairs({ "RL", "MT", "OT" }) do
        root:CreateCheckbox(C.TAG_LABEL[t], function() return C.HasTag(s, t) end, function() C:ToggleTag(ev, s, t) end)
      end
      if s.role == "H" or (s.heals or "") ~= "" then
        local sub = root:CreateButton("Heals")
        for _, tk in ipairs(C:TanksFor(ev, s)) do
          local mark = C.HasTag(tk, "MT") and " (MT)" or (C.HasTag(tk, "OT") and " (OT)" or "")
          sub:CreateRadio(nameOf(tk) .. mark, function() return s.heals == C.SlotKey(tk) end,
            function() C:SetHeals(ev, s, tk) end)
        end
        sub:CreateRadio("Raid healing", function() return s.heals == "raid" end, function() C:SetHeals(ev, s, "raid") end)
        sub:CreateRadio("No assignment", function() return (s.heals or "") == "" end, function() C:SetHeals(ev, s, nil) end)
      end
      root:CreateDivider()
    end
    if rec then
      if not C:IsMine(rec) then
        root:CreateButton("Whisper", function()
          local target = rec.online and rec or C:PlayerOnlineChar(rec) or rec
          local send = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
          if send then send(target.name) end
        end)
      end
      root:CreateButton("Member options...", function() C:ShowNameMenu(owner, rec, rec.name) end)
    end
    -- anyone can say "that's me" (it saves their Discord id on their character)
    if s.u ~= "" and not (rec and C:IsMine(rec)) then
      root:CreateButton("This is me", function()
        if C:ClaimSignup(s) then C:Print(s.raw .. " is now you. Charter will find you by your Discord account from now on.") end
      end)
    end
    if officer then
      root:CreateButton(rec and "This is someone else..." or "Say who this is...", function() linkPrompt(s) end)
      root:CreateButton("Take out of the raid", function() C:RemoveFromRaid(ev, s) end)
    end
  end)
end

local function line(i)
  local l = lines[i]
  if l then return l end
  local child = page.detail.child
  l = CreateFrame("Button", nil, child)
  l:SetHeight(LINE_H)
  l:SetFrameLevel(child:GetFrameLevel() + 5)
  l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  l:RegisterForDrag("LeftButton")
  l.hl = l:CreateTexture(nil, "BACKGROUND")
  l.hl:SetAllPoints()
  l.hl:SetColorTexture(col.hover[1], col.hover[2], col.hover[3], 1)
  l.hl:Hide()
  l.dot = l:CreateTexture(nil, "ARTWORK")
  l.dot:SetSize(6, 6)
  l.dot:SetPoint("LEFT", 5, 0)
  l.dot:SetTexture("Interface\\Buttons\\WHITE8x8")
  l.icon = l:CreateTexture(nil, "ARTWORK")
  l.icon:SetSize(14, 14)
  l.icon:SetPoint("LEFT", 15, 0)
  l.spec = UI.Text(l, 10, col.muted)
  l.spec:SetPoint("RIGHT", -3, 0)
  l.spec:SetJustifyH("RIGHT")
  l.spec:SetWordWrap(false)
  l.text = UI.Text(l, 12)
  l.text:SetPoint("LEFT", 33, 0)
  l.text:SetPoint("RIGHT", l.spec, "LEFT", -4, 0)
  l.text:SetJustifyH("LEFT")
  l.text:SetWordWrap(false)
  l:SetScript("OnDragStart", startDrag)
  l:SetScript("OnDragStop", endDrag)
  l:SetScript("OnEnter", function(self)
    if drag then return end
    self.hl:Show()
    local s, rec = self.slot, self.rec
    if not s then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if rec then
      local r, gg, b = C.ClassColor(rec.class)
      GameTooltip:AddLine(C.DisplayName(rec.name), r, gg, b)
    else
      GameTooltip:AddLine(C.SignupDisplayName(s), 1, 1, 1)
    end
    GameTooltip:AddLine("Raid-Helper: " .. s.raw, 0.75, 0.75, 0.75)
    local what = ((s.spec ~= "" and (s.spec .. " ") or "") .. (C.ClassName(s.cls ~= "" and s.cls or nil)))
    if C.ROLE_LABEL[s.role] then what = what .. " · " .. C.ROLE_LABEL[s.role] end
    if what ~= "" then GameTooltip:AddLine(what, 0.8, 0.8, 0.8) end
    if s.note ~= "" then GameTooltip:AddLine("Note: " .. s.note, 0.88, 0.70, 0.32, true) end
    for _, t in ipairs({ "RL", "MT", "OT" }) do
      if C.HasTag(s, t) then GameTooltip:AddLine(C.TAG_LABEL[t], 0.88, 0.70, 0.32) end
    end
    if current and (s.heals or "") ~= "" then
      local tk = C:SlotByKey(current, s.heals)
      GameTooltip:AddLine(s.heals == "raid" and "Raid healing" or ("Heals " .. (tk and nameOf(tk) or "?")), 0.5, 0.82, 0.55)
    end
    if rec then
      local online = rec.online and rec or C:PlayerOnlineChar(rec)
      if online then
        GameTooltip:AddLine("Online" .. (online ~= rec and (" as " .. C.DisplayName(online.name)) or "")
          .. ((online.zone and online.zone ~= "") and (" · " .. online.zone) or ""), 0.5, 0.82, 0.55)
      else
        GameTooltip:AddLine("Offline", 0.55, 0.58, 0.63)
      end
      GameTooltip:AddLine("Click to whisper. Right-click for more.", 0.55, 0.58, 0.63)
    else
      GameTooltip:AddLine("Not found in the guild.", 1, 0.6, 0.54)
      GameTooltip:AddLine(C:IAmOfficer() and "Right-click to say which character this is." or "Right-click and pick \"This is me\" if it's you.", 0.55, 0.58, 0.63)
    end
    if C:IAmOfficer() then
      GameTooltip:AddLine("Drag to move (onto a player to swap). Right-click for raid leader, tanks and heals.", 0.55, 0.58, 0.63, true)
    end
    GameTooltip:Show()
  end)
  l:SetScript("OnLeave", function(self)
    if not drag then self.hl:Hide() end
    GameTooltip:Hide()
  end)
  l:SetScript("OnClick", function(self, button)
    local s, rec = self.slot, self.rec
    if not s or drag then return end
    if self.dragEnd and GetTime() - self.dragEnd < 0.3 then return end
    if IsAltKeyDown() and C:IAmOfficer() and current then
      C:RemoveFromRaid(current, s)
      C:Print((rec and C.DisplayName(rec.name) or s.raw) .. " taken out of the raid.")
      return
    end
    if button == "RightButton" then
      if current then slotMenu(self, current, s, rec) end
      return
    end
    if rec and not C:IsMine(rec) then
      local target = rec.online and rec or C:PlayerOnlineChar(rec) or rec
      local send = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
      if send then send(target.name) end
    end
  end)
  lines[i] = l
  return l
end

local ROLE_ORDER = { "T", "H", "M", "R" }
local OTHER_ST = { "Tentative", "Late", "Absent" }

-- What to draw: sections of zones. A zone is { title, slots, dest, cap, wide }.
local function sections(ev, officer)
  local out = {}
  -- groups, by team
  local nums = {}
  local groups = ev.groups or {}
  for n in pairs(groups) do nums[#nums + 1] = n end
  for _, s in ipairs(ev.slots) do
    if s.grp and s.st == "" and not groups[s.grp] then
      groups[s.grp] = s.team or ""
      nums[#nums + 1] = s.grp
    end
  end
  ev.groups = groups
  table.sort(nums)
  local byTeam, teamOrder = {}, {}
  for _, n in ipairs(nums) do
    local team = groups[n] or ""
    if not byTeam[team] then
      byTeam[team] = { name = team, zones = {}, isTeam = true }
      teamOrder[#teamOrder + 1] = byTeam[team]
    end
    local slots = {}
    for _, s in ipairs(ev.slots) do if s.grp == n and s.st == "" then slots[#slots + 1] = s end end
    table.insert(byTeam[team].zones, { title = "Group " .. n, slots = slots, dest = { grp = n }, cap = 5 })
  end
  for _, sec in ipairs(teamOrder) do out[#out + 1] = sec end

  local function collect(test)
    local t = {}
    for _, s in ipairs(ev.slots) do if test(s) then t[#t + 1] = s end end
    return t
  end
  local bench = collect(function(s) return s.st == "Bench" end)
  if #bench > 0 or officer then
    out[#out + 1] = { name = "Bench", zones = { { title = "Bench", slots = bench, dest = { st = "Bench" }, wide = true } } }
  end
  local unplaced = collect(function(s) return not s.grp and s.st == "" end)
  if #unplaced > 0 then
    local sec = { name = "Signed up, not placed", zones = {} }
    local rest = {}
    for _, r in ipairs(ROLE_ORDER) do
      local t = {}
      for _, s in ipairs(unplaced) do if s.role == r then t[#t + 1] = s end end
      if #t > 0 then sec.zones[#sec.zones + 1] = { title = C.ROLE_LABEL[r], slots = t, dest = { unplace = true } } end
    end
    for _, s in ipairs(unplaced) do if not C.ROLE_LABEL[s.role] then rest[#rest + 1] = s end end
    if #rest > 0 then sec.zones[#sec.zones + 1] = { title = "Other", slots = rest, dest = { unplace = true } } end
    out[#out + 1] = sec
  end
  local other = { name = "Can't make it for sure", zones = {} }
  for _, st in ipairs(OTHER_ST) do
    local t = collect(function(s) return s.st == st end)
    if #t > 0 then other.zones[#other.zones + 1] = { title = st, slots = t, dest = { st = st } } end
  end
  if #other.zones > 0 then out[#out + 1] = other end
  return out
end

-- A card per team (and for Bench and the other sign-ups), drawn under the zones.
local cards = {}
local function card(i)
  local c = cards[i]
  if c then return c end
  local child = page.detail.child
  c = UI.Box(child, col.bg, col.border)
  c:SetFrameLevel(child:GetFrameLevel() + 1)
  c.title = UI.Text(c, 14, col.gold)
  c.title:SetPoint("TOPLEFT", 12, -9)
  c.sub = UI.Text(c, 11, col.muted)
  c.sub:SetPoint("TOPRIGHT", -12, -11)
  c.sub:SetJustifyH("RIGHT")
  c.labels, c.values, c.cells = {}, {}, {}
  for k = 1, 3 do
    local h = UI.Text(c, 10, col.muted)
    h:SetJustifyH("LEFT")
    c.labels[k] = h
  end
  for k = 1, 2 do
    local v = UI.Text(c, 12, col.text)
    v:SetJustifyH("LEFT")
    v:SetWordWrap(false)
    c.values[k] = v
  end
  c.rule = c:CreateTexture(nil, "ARTWORK")
  c.rule:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
  c.rule:SetHeight(1)
  cards[i] = c
  return c
end

-- role icons from the game's group finder, inline in text
local ROLE_TEX = "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:14:14:0:0:64:64:"
local ROLE_ICON = {
  T = ROLE_TEX .. "0:19:22:41|t",
  H = ROLE_TEX .. "20:39:1:20|t",
  D = ROLE_TEX .. "20:39:22:41|t",
}

local function coloredName(slot)
  local rec = C:ResolveSignup(slot)
  local cls = rec and rec.class or (slot.cls ~= "" and slot.cls) or nil
  return "|c" .. (cls and C.ClassHex(cls) or "ffc9ccd3") .. nameOf(slot) .. "|r"
end

-- Raid leader, tanks and healing for one team, as three blocks of text.
local function teamRoles(ev, teamName, plain)
  local rl, tanks, ots, heals, free = {}, {}, {}, {}, {}
  for _, s in ipairs(ev.slots) do
    if s.st == "" and s.grp and (s.team or "") == teamName then
      if C.HasTag(s, "RL") then rl[#rl + 1] = coloredName(s) end
      if C.HasTag(s, "MT") then tanks[#tanks + 1] = GOLD .. "MT|r " .. coloredName(s) end
      if C.HasTag(s, "OT") then ots[#ots + 1] = GOLD .. "OT|r " .. coloredName(s) end
      if (s.heals or "") ~= "" then
        local tk = C:SlotByKey(ev, s.heals)
        heals[#heals + 1] = coloredName(s) .. MUTED .. " > |r"
          .. (s.heals == "raid" and "Raid" or (tk and coloredName(tk) or "?"))
      elseif s.role == "H" then
        -- plain (the screenshot): just the name
        free[#free + 1] = coloredName(s) .. (plain and "" or (MUTED .. " > ?|r"))
      end
    end
  end
  for _, x in ipairs(ots) do tanks[#tanks + 1] = x end
  for _, x in ipairs(free) do heals[#heals + 1] = x end
  return rl, tanks, heals
end

local function fillGroups(ev)
  local d = page.detail
  local officer = C:IAmOfficer()
  local width = d.scroll:GetWidth()
  if not width or width < 100 then width = 560 end
  d.child:SetWidth(width)
  local PAD = 10
  local cardW = width - 4
  local inner = cardW - PAD * 2
  local perRow = math.max(1, math.floor(inner / GROUP_W_MIN))
  local gw = math.floor(inner / perRow)
  local y = 0
  local nl, nz, nc = 0, 0, 0

  local function drawSlot(s, x, ly, w)
    nl = nl + 1
    local l = line(nl)
    local rec = C:ResolveSignup(s)
    l.slot, l.rec = s, rec
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", x, -ly)
    l:SetWidth(w)
    local name, hex
    if rec then
      name = C.DisplayName(rec.name)
      hex = C.ClassHex(rec.class)
    else
      name = C.SignupDisplayName(s)
      hex = (s.cls ~= "" and C.ClassHex(s.cls)) or "ffc9ccd3"
    end
    local online = rec and (rec.online or C:PlayerOnlineChar(rec))
    local dc = rec and (online and col.good or col.border) or col.bad
    l.dot:SetVertexColor(dc[1], dc[2], dc[3], 1)
    local mine = rec and C:IsMine(rec)
    local badges = ""
    for _, t in ipairs({ "RL", "MT", "OT" }) do
      if C.HasTag(s, t) then badges = badges .. GOLD .. t .. "|r " end
    end
    -- badges go first so a long name can't push them out of sight
    l.text:SetText(badges .. (mine and GOLD or ("|c" .. hex)) .. name .. "|r"
      .. (rec and "" or (MUTED .. " ?|r")) .. (s.note ~= "" and (MUTED .. " *|r") or ""))
    -- offline players fade; "not found" mode fades everyone who was found
    local alpha = rec and (online and 1 or 0.5) or 0.85
    if state.missing then alpha = rec and 0.2 or 1 end
    l.text:SetAlpha(alpha)
    l.icon:SetAlpha(alpha)
    local cls = (rec and rec.class) or (s.cls ~= "" and s.cls) or nil
    setIcon(l.icon, cls, s.spec)
    -- the spec's name on the right, when the column has room for it
    local showSpec = w >= 190 and s.spec ~= ""
    l.spec:SetText(showSpec and s.spec or "")
    l.spec:SetWidth(showSpec and 70 or 1)
    l:Show()
  end

  local tab = state.tab[ev.id]
  for _, sec in ipairs(sections(ev, officer)) do
    if sec.isTeam and tab and tab ~= ALL and sec.name ~= tab then
      -- another team's tab: not drawn
    else
    nc = nc + 1
    local c = card(nc)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 0, -y)
    c:SetWidth(cardW)
    local n = 0
    for _, zd in ipairs(sec.zones) do n = n + #zd.slots end
    c.title:SetText(sec.name ~= "" and sec.name or "Groups")
    if sec.isTeam then
      local r = { T = 0, H = 0, M = 0, R = 0 }
      for _, zd in ipairs(sec.zones) do
        for _, sl in ipairs(zd.slots) do if r[sl.role] then r[sl.role] = r[sl.role] + 1 end end
      end
      -- short on tanks (under 2) or healers (under one per 5 players) shows red
      local function num(v, low) return (low and "|cffff9a8a" or "|cffe8e6e1") .. v .. "|r" end
      c.sub:SetText(ROLE_ICON.T .. " " .. num(r.T, r.T < 2) .. "   " .. ROLE_ICON.H .. " " .. num(r.H, r.H < math.ceil(n / 5))
        .. "   " .. ROLE_ICON.D .. " " .. num(r.M, false) .. " melee  " .. num(r.R, false) .. " ranged"
        .. MUTED .. "   ·   " .. n .. " players|r")
    else
      c.sub:SetText(n .. (n == 1 and " player" or " players"))
    end
    local cy = 34

    -- who leads, tanks and heals in this team
    local showRoles = false
    if sec.isTeam then
      local rl, tanks, heals = teamRoles(ev, sec.name)
      showRoles = officer or #rl + #tanks + #heals > 0
      if showRoles then
        local LABEL_W = 92
        local ROW = 19
        local valueW = inner - LABEL_W
        for k, txt in ipairs({ "RAID LEADER", "TANKS", "HEALING" }) do
          local h = c.labels[k]
          h:ClearAllPoints()
          h:SetPoint("TOPLEFT", PAD, -(cy + (k - 1) * ROW + 2))
          h:SetText(txt)
          h:Show()
        end
        for k, list in ipairs({ rl, tanks }) do
          local v = c.values[k]
          v:ClearAllPoints()
          v:SetPoint("TOPLEFT", PAD + LABEL_W, -(cy + (k - 1) * ROW))
          v:SetWidth(valueW)
          v:SetText(#list > 0 and table.concat(list, "      ") or (MUTED .. "Not set|r"))
          v:Show()
        end
        -- healers in a grid, so a long list wraps into tidy columns
        local cellsPerRow = math.max(1, math.floor(valueW / 190))
        local cellW = math.floor(valueW / cellsPerRow)
        local hy = cy + 2 * ROW
        local list = #heals > 0 and heals or { MUTED .. "No healers in this team|r" }
        for i, txt in ipairs(list) do
          local cell = c.cells[i]
          if not cell then
            cell = UI.Text(c, 12, col.text)
            cell:SetJustifyH("LEFT")
            cell:SetWordWrap(false)
            c.cells[i] = cell
          end
          local ci, ri = (i - 1) % cellsPerRow, math.floor((i - 1) / cellsPerRow)
          cell:ClearAllPoints()
          cell:SetPoint("TOPLEFT", PAD + LABEL_W + ci * cellW, -(hy + ri * ROW))
          cell:SetWidth(cellW - 10)
          cell:SetText(txt)
          cell:Show()
        end
        for i = #list + 1, #c.cells do c.cells[i]:Hide() end
        cy = hy + math.ceil(#list / cellsPerRow) * ROW + 6
        c.rule:ClearAllPoints()
        c.rule:SetPoint("TOPLEFT", PAD, -cy)
        c.rule:SetPoint("TOPRIGHT", -PAD, -cy)
        c.rule:Show()
        cy = cy + 10
      end
    end
    if not showRoles then
      for _, x in ipairs(c.labels) do x:Hide() end
      for _, x in ipairs(c.values) do x:Hide() end
      for _, x in ipairs(c.cells) do x:Hide() end
      c.rule:Hide()
    end

    -- the zones (groups, bench ...), placed in the scroll child over the card
    local top = y + cy
    local rowTop, rowH, colIdx = top, 0, 0
    -- spread the groups across the whole card (4 groups: 4 wide columns)
    local narrow = 0
    for _, zd in ipairs(sec.zones) do if not zd.wide then narrow = narrow + 1 end end
    local cols = math.max(1, math.min(perRow, narrow))
    local gw = math.min(math.floor(inner / cols), 260)
    for _, zd in ipairs(sec.zones) do
      nz = nz + 1
      local z = zone(nz)
      z:SetFrameLevel(d.child:GetFrameLevel() + 3)
      z.dest = zd.dest
      z.buffs = nil
      local labelText = zd.title
      if zd.cap and #zd.slots > 0 then
        -- group buffs it has, as small icons (hover for what's missing)
        z.buffs = groupBuffs(zd.slots)
        for _, b in ipairs(z.buffs) do
          if b.present then labelText = labelText .. " |TInterface\\Icons\\" .. b.def.icon .. ":12:12:0:0:64:64:5:59:5:59|t" end
        end
      end
      z.label:SetText(labelText)
      z.count:SetText(zd.cap and (#zd.slots .. "/" .. zd.cap) or #zd.slots)
      z:ClearAllPoints()
      for _, e in ipairs(z.empties) do e:Hide() e.text:Hide() end
      if zd.wide then
        if colIdx > 0 then rowTop, rowH, colIdx = rowTop + rowH + 8, 0, 0 end
        local rowsN = math.max(1, math.ceil(#zd.slots / perRow))
        local h = 20 + rowsN * LINE_H + 4
        z:SetPoint("TOPLEFT", PAD, -rowTop)
        z:SetSize(inner, h)
        local wgw = math.floor(inner / perRow)
        for i, s in ipairs(zd.slots) do
          local col_ = (i - 1) % perRow
          local r = math.floor((i - 1) / perRow)
          drawSlot(s, PAD + col_ * wgw + 2, rowTop + 20 + r * LINE_H, wgw - 8)
        end
        z:Show()
        rowTop, rowH = rowTop + h + 8, 0
      else
        if colIdx >= perRow then rowTop, rowH, colIdx = rowTop + rowH + 8, 0, 0 end
        local x = PAD + colIdx * gw
        local h = 20 + math.max(zd.cap or #zd.slots, #zd.slots, 1) * LINE_H + 4
        z:SetPoint("TOPLEFT", x, -rowTop)
        z:SetSize(gw - 4, h)
        for i, s in ipairs(zd.slots) do
          drawSlot(s, x + 2, rowTop + 20 + (i - 1) * LINE_H, gw - 8)
        end
        -- open spots, so it's clear where a player can go
        for i = 1, 5 do
          local e = z.empties[i]
          local spot = #zd.slots + i
          if zd.cap and spot <= zd.cap then
            if not e then
              e = z:CreateTexture(nil, "BORDER")
              e:SetColorTexture(col.border[1], col.border[2], col.border[3], 0.35)
              e.text = UI.Text(z, 11, col.muted)
              e.text:SetText("empty")
              e.text:SetAlpha(0.6)
              z.empties[i] = e
            end
            e:ClearAllPoints()
            e:SetPoint("TOPLEFT", 4, -(20 + (spot - 1) * LINE_H + 2))
            e:SetSize(gw - 12, LINE_H - 4)
            e.text:ClearAllPoints()
            e.text:SetPoint("LEFT", e, "LEFT", 11, 0)
            e:Show()
            e.text:Show()
          elseif e then
            e:Hide()
            e.text:Hide()
          end
        end
        z:Show()
        rowH = math.max(rowH, h)
        colIdx = colIdx + 1
      end
    end
    local bottom = rowTop + rowH + PAD - 8
    if rowH == 0 then bottom = rowTop + PAD - 8 end
    c:SetHeight(bottom - y + 8)
    c:Show()
    y = bottom + 8 + 14
    end
  end
  for i = nl + 1, #lines do lines[i]:Hide() end
  for i = nz + 1, #zones do zones[i]:Hide() end
  for i = nc + 1, #cards do cards[i]:Hide() end
  if d.lead then d.lead:Hide() end
  d.child:SetHeight(math.max(10, y))
end

-- Raid poster (a screenshot for Discord) ----------------------------------------------------
-- A full-screen view of the raid with nothing else on screen, then the game's
-- own screenshot. Addons can't make image files; the game saves this one in
-- World of Warcraft/_forever_/Screenshots.

local pool = { texts = {}, icons = {}, nt = 0, ni = 0 }

local function ptext(size, color)
  pool.nt = pool.nt + 1
  local t = pool.texts[pool.nt]
  if not t then
    t = poster.card:CreateFontString(nil, "OVERLAY")
    pool.texts[pool.nt] = t
  end
  UI.Font(t, size)
  local c = color or col.text
  t:SetTextColor(c[1], c[2], c[3])
  t:SetJustifyH("LEFT")
  t:SetJustifyV("TOP")
  t:SetWordWrap(false)
  t:SetWidth(0)
  t:ClearAllPoints()
  t:Show()
  return t
end

local function picon()
  pool.ni = pool.ni + 1
  local x = pool.icons[pool.ni]
  if not x then
    x = poster.card:CreateTexture(nil, "OVERLAY")
    pool.icons[pool.ni] = x
  end
  x:SetSize(16, 16)
  x:ClearAllPoints()
  x:Show()
  return x
end

local function utcOffset()
  local now = time()
  local off = (now - time(date("!*t", now))) / 3600
  if off == 0 then return "UTC" end
  local h = math.floor(math.abs(off))
  local m = math.floor((math.abs(off) - h) * 60 + 0.5)
  return "UTC" .. (off > 0 and "+" or "-") .. h .. (m > 0 and string.format(":%02d", m) or "")
end

local function buildPoster()
  poster = CreateFrame("Frame", "CharterRaidPoster", UIParent)
  poster:SetFrameStrata("FULLSCREEN_DIALOG")
  poster:SetAllPoints(UIParent)
  poster:EnableMouse(true)
  poster:SetScript("OnMouseDown", function(self) self:Hide() end)
  local bg = poster:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.035, 0.045, 1)
  poster.card = UI.Box(poster, col.bg, col.gold)
  poster.card:SetPoint("CENTER")
  poster.hint = poster:CreateFontString(nil, "OVERLAY")
  UI.Font(poster.hint, 12)
  poster.hint:SetTextColor(col.muted[1], col.muted[2], col.muted[3])
  poster.hint:SetPoint("BOTTOM", 0, 18)
  poster:RegisterEvent("SCREENSHOT_SUCCEEDED")
  poster:RegisterEvent("SCREENSHOT_FAILED")
  poster:SetScript("OnEvent", function(self, event)
    if not self.waiting then return end
    self.waiting = nil
    if event == "SCREENSHOT_SUCCEEDED" then
      C:Print("Screenshot saved in World of Warcraft > _forever_ > Screenshots. Drag it into your Discord raid channel.")
      -- shown only now, so it isn't in the picture
      self.hint:SetText("|cff7fd18bScreenshot saved|r in World of Warcraft > _forever_ > Screenshots. Click anywhere or press Esc to close.")
      self.hint:Show()
    else
      self.hint:SetText("The screenshot didn't work. Take one yourself (Cmd+Shift+4 on Mac), then click anywhere or press Esc to close.")
      self.hint:Show()
    end
  end)
  tinsert(UISpecialFrames, "CharterRaidPoster")
end

local function drawPoster(ev)
  pool.nt, pool.ni = 0, 0
  local card = poster.card
  local P, GAP = 28, 28
  local W = 1400   -- laid out at this width, then scaled to the screen
  local y = P

  local title = ptext(26, col.gold)
  title:SetPoint("TOPLEFT", P, -y)
  local tabNow = state.tab[ev.id]
  title:SetText((ev.title ~= "" and ev.title or "Raid") .. ((tabNow and tabNow ~= ALL) and ("  ·  " .. tabNow) or ""))
  local guild = ptext(13, col.muted)
  guild:SetPoint("TOPRIGHT", -P, -(y + 4))
  guild:SetJustifyH("RIGHT")
  guild:SetText(((C:GuildKey() or ""):gsub("@.*$", "")))
  y = y + 34
  local when = ptext(15, col.soft)
  when:SetPoint("TOPLEFT", P, -y)
  when:SetText(C.EventWhen(ev.t, true) .. " (" .. utcOffset() .. ")")
  y = y + 34

  -- teams side by side
  local secs = sections(ev, false)
  local teams, others = {}, {}
  local tab = state.tab[ev.id]
  for _, sec in ipairs(secs) do
    if sec.isTeam then
      if not tab or tab == ALL or sec.name == tab then teams[#teams + 1] = sec end
    else
      others[#others + 1] = sec
    end
  end
  local nT = math.max(1, #teams)
  local colW = math.floor((W - 2 * P - (nT - 1) * GAP) / nT)
  local tallest = 0
  for ti, sec in ipairs(teams) do
    local x = P + (ti - 1) * (colW + GAP)
    local ty = y
    local name = ptext(19, col.gold)
    name:SetPoint("TOPLEFT", x, -ty)
    name:SetText(sec.name ~= "" and sec.name or "Groups")
    -- role counts
    local r, n = { T = 0, H = 0, M = 0, R = 0 }, 0
    for _, zd in ipairs(sec.zones) do
      for _, sl in ipairs(zd.slots) do
        n = n + 1
        if r[sl.role] then r[sl.role] = r[sl.role] + 1 end
      end
    end
    local counts = ptext(13, col.soft)
    counts:SetPoint("TOPRIGHT", card, "TOPLEFT", x + colW, -(ty + 5))
    counts:SetJustifyH("RIGHT")
    counts:SetText(ROLE_ICON.T .. " " .. r.T .. "   " .. ROLE_ICON.H .. " " .. r.H .. "   " .. ROLE_ICON.D .. " "
      .. (r.M + r.R) .. MUTED .. "   ·   " .. n .. " players|r")
    ty = ty + 32

    -- raid leader, tanks, healing
    local rl, tanks, heals = teamRoles(ev, sec.name, true)
    for _, row in ipairs({ { "RAID LEADER", rl }, { "TANKS", tanks }, { "HEALING", heals } }) do
      if #row[2] > 0 then
        local lab = ptext(11, col.muted)
        lab:SetPoint("TOPLEFT", x, -(ty + 2))
        lab:SetText(row[1])
        local val = ptext(13, col.text)
        val:SetPoint("TOPLEFT", x + 100, -ty)
        val:SetWidth(colW - 100)
        val:SetWordWrap(true)
        val:SetSpacing(3)
        val:SetText(table.concat(row[2], row[1] == "HEALING" and ",   " or "      "))
        ty = ty + math.max(18, math.ceil(val:GetStringHeight())) + 6
      end
    end
    ty = ty + 10

    -- groups in a grid
    local gcols = math.max(1, math.min(#sec.zones, math.floor(colW / 190)))
    local gw = math.floor(colW / gcols)
    local rowTop = ty
    for gi, zd in ipairs(sec.zones) do
      local ci = (gi - 1) % gcols
      if ci == 0 and gi > 1 then rowTop = rowTop + 22 + 5 * 21 + 14 end
      local gx = x + ci * gw
      local gh = ptext(12, col.muted)
      gh:SetPoint("TOPLEFT", gx, -rowTop)
      gh:SetText(zd.title:upper())
      for i, sl in ipairs(zd.slots) do
        local ly = rowTop + 20 + (i - 1) * 21
        local rec = C:ResolveSignup(sl)
        local cls = (rec and rec.class) or (sl.cls ~= "" and sl.cls) or nil
        local ic = picon()
        ic:SetPoint("TOPLEFT", gx, -(ly + 1))
        setIcon(ic, cls, sl.spec)
        local badges = ""
        for _, t in ipairs({ "RL", "MT", "OT" }) do
          if C.HasTag(sl, t) then badges = badges .. GOLD .. t .. "|r " end
        end
        local nm = ptext(14, col.text)
        nm:SetPoint("TOPLEFT", gx + 22, -ly)
        nm:SetWidth(gw - 30)
        nm:SetText(badges .. coloredName(sl))
      end
    end
    ty = rowTop + 22 + 5 * 21
    tallest = math.max(tallest, ty)
  end
  y = tallest + 20

  -- bench and the rest, one line each
  for _, sec in ipairs(others) do
    for _, zd in ipairs(sec.zones) do
      if #zd.slots > 0 then
        local lab = ptext(12, col.gold)
        lab:SetPoint("TOPLEFT", P, -(y + 1))
        lab:SetText(zd.title == "Bench" and "BENCH" or (sec.name == "Signed up, not placed" and ("NOT PLACED") or zd.title:upper()))
        local names = {}
        for _, sl in ipairs(zd.slots) do names[#names + 1] = coloredName(sl) end
        local val = ptext(13, col.text)
        val:SetPoint("TOPLEFT", P + 100, -y)
        val:SetWidth(W - 2 * P - 100)
        val:SetWordWrap(true)
        val:SetSpacing(3)
        val:SetText(table.concat(names, ",  "))
        y = y + math.max(18, math.ceil(val:GetStringHeight())) + 8
      end
    end
  end

  local foot = ptext(11, col.muted)
  foot:SetPoint("TOPRIGHT", -P, -(y + 6))
  foot:SetJustifyH("RIGHT")
  foot:SetText("Made with Charter")
  y = y + 24 + P

  for i = pool.nt + 1, #pool.texts do pool.texts[i]:Hide() end
  for i = pool.ni + 1, #pool.icons do pool.icons[i]:Hide() end
  -- design at a set width, then scale it to fill the screen
  card:SetSize(W, y)
  local sc = math.min(UIParent:GetWidth() * 0.96 / W, UIParent:GetHeight() * 0.92 / y, 2)
  card:SetScale(sc)
end

-- auto: take the screenshot straight away; otherwise just show the view.
function C:ShowRaidPoster(ev, auto)
  if not poster then buildPoster() end
  local ok, err = pcall(drawPoster, ev)
  if not ok then
    C:ReportError("the raid screenshot", err)
    return
  end
  poster.hint:SetText("|cffe0b252Mac:|r press Cmd+Ctrl+Shift+4 and drag over the raid to copy it, then Cmd+V in Discord.   "
    .. "|cffe0b252Windows:|r Win+Shift+S.   Click anywhere or press Esc to close.")
  poster.hint:SetShown(not auto)
  poster:Show()
  if auto then
    -- give the view a moment to draw, then let the game take the picture
    C_Timer.After(0.3, function()
      if not poster:IsShown() then return end
      poster.waiting = true
      local took = Screenshot and pcall(Screenshot)
      local function manual()
        poster.waiting = nil
        poster.hint:SetText("Charter can't take screenshots here. Take one yourself (Cmd+Shift+4 on Mac), then click anywhere or press Esc to close.")
        poster.hint:Show()
      end
      if not took then manual() return end
      -- the game may quietly refuse: if nothing comes back, say so
      C_Timer.After(3, function()
        if poster.waiting and poster:IsShown() then manual() end
      end)
    end)
  end
end

-- Refresh -------------------------------------------------------------------------------------

function C:RefreshCalendarPage()
  if not page then return end
  local officer = self:IAmOfficer()
  page.import:SetShown(officer)
  local up, past = self:SortedEvents()
  local all = {}
  for _, ev in ipairs(up) do all[#all + 1] = ev end
  for _, ev in ipairs(past) do all[#all + 1] = ev end
  local events = self:Events()
  if not (state.selected and events[state.selected]) then state.selected = all[1] and all[1].id or nil end
  fillList(up, past)
  page.listEmpty:SetShown(#all == 0)
  page.listEmpty:SetText(officer
    and "No raids yet. Click Import and paste the JSON from Raid-Helper's comp tool."
    or "No raids yet. When an officer imports one from Raid-Helper, it shows up here.")

  local d = page.detail
  local ev = state.selected and events[state.selected]
  for _, part in ipairs({ d.title, d.chip, d.when, d.me, d.counts, d.scroll, d.discord }) do part:SetShown(ev ~= nil) end
  current = ev
  for _, b in ipairs({ d.edit, d.remove, d.addPlayer, d.addSignups }) do b:SetShown(ev ~= nil and officer) end
  d.discord:ClearAllPoints()
  if officer then d.discord:SetPoint("RIGHT", d.edit, "LEFT", -6, 0) else d.discord:SetPoint("TOPRIGHT", -14, -12) end
  d.invite:ClearAllPoints()
  d.invite:SetPoint("RIGHT", d.discord, "LEFT", -6, 0)
  d.invite:SetShown(ev ~= nil)
  if not ev then d.missing:Hide() end
  d.empty:SetShown(ev == nil)
  if not ev then
    d.empty:SetText("Raids from Raid-Helper show here with their teams and groups.")
    return
  end
  -- title, as wide as it can be next to the countdown and the buttons
  d.title:SetWidth(0)
  d.title:SetText(ev.title ~= "" and ev.title or "Raid")
  local room = (d:GetWidth() or 600) - 32 - (officer and 372 or 182) - 130
  d.title:SetWidth(math.max(60, math.min(math.ceil(d.title:GetStringWidth()) + 2, room)))
  local untilText = C.Until(ev.t)
  d.chip.text:SetText(untilText)
  d.chip:SetWidth(math.ceil(d.chip.text:GetStringWidth()) + 16)
  d.chip:SetShown(untilText ~= "")
  d.when:SetText(C.EventWhen(ev.t, true) .. " (your time)"
    .. ((ev.by and ev.by ~= "") and ("  ·  from " .. C.DisplayName(ev.by)) or "") .. "  ·  updated " .. C.Ago(ev.updated))
  local mine = self:MySlot(ev)
  d.me:SetText(mine and ("You're in " .. C.SlotPlace(mine) .. (mine.spec ~= "" and (" as " .. mine.spec) or "") .. "  ·  ")
    or (MUTED .. "You're not in this raid  ·  |r"))

  local found, online, inRaid = 0, 0, 0
  for _, s in ipairs(ev.slots) do
    if s.st == "" and s.grp then inRaid = inRaid + 1 end
    local rec = self:ResolveSignup(s)
    if rec then
      found = found + 1
      if rec.online or self:PlayerOnlineChar(rec) then online = online + 1 end
    end
  end
  local missing = #ev.slots - found
  d.counts:SetText(inRaid .. " in groups  ·  " .. #ev.slots .. " signed  ·  " .. GOOD .. online .. " online|r")
  if missing == 0 then state.missing = false end
  d.missing:SetShown(missing > 0)
  d.missing.text:SetText("|cffff9a8a" .. missing .. " not found|r")
  d.missing:SetWidth(math.ceil(d.missing.text:GetStringWidth()) + 20)
  UI.SetActive(d.missing, state.missing)
  d.invite:SetScript("OnClick", function(self)
    local tab = state.tab[ev.id]
    local team = (tab and tab ~= ALL) and tab or nil
    local want = C:RaidWanted(ev, team)
    local label = team or "the whole raid"
    if not (MenuUtil and MenuUtil.CreateContextMenu) then C:InviteRaid(ev, team) return end
    MenuUtil.CreateContextMenu(self, function(_, root)
      root:CreateTitle(team or "Whole raid")
      root:CreateButton("Invite " .. label .. " (" .. #want .. " online)", function() C:InviteRaid(ev, team) end)
      root:CreateButton("Sort into their groups", function() C:SortRaid(ev, team) end)
      if team then
        root:CreateDivider()
        root:CreateTitle(team .. "'s groups go into raid groups 1, 2, 3 ...")
      end
    end)
  end)
  d.discord:SetScript("OnClick", function() C:ShowRaidPoster(ev, false) end)

  d.edit:SetScript("OnClick", function() editTime(ev) end)
  d.addSignups:SetScript("OnClick", function() C:ShowEventImport(ev.id) end)
  d.addPlayer:SetScript("OnClick", function()
    UI.Prompt("Add a player", {
      { label = "Character name in the guild", value = "", placeholder = "First Surname", max = 40 },
    }, function(v)
      local rec = C:FindByName(v[1] or "")
      if not rec then C:Print("No guild member called \"" .. (v[1] or "") .. "\".") return end
      if not C:AddToRaid(ev, rec) then C:Print(C.DisplayName(rec.name) .. " is already in this raid.") end
    end, "They show under \"Signed up, not placed\". Drag them into a group or onto Bench.")
  end)
  d.remove.text:SetText("Remove")
  d.remove.armed = nil
  d.remove.tip = "Remove this raid for everyone. Click twice."
  d.remove:SetScript("OnClick", function(self)
    if not self.armed then
      self.armed = true
      self.text:SetText("Sure?")
      C_Timer.After(3, function()
        if self.armed then self.armed = nil self.text:SetText("Remove") end
      end)
      return
    end
    self.armed = nil
    C:RemoveEvent(ev.id)
  end)
  -- team tabs (2 or more teams)
  local names, seen = {}, {}
  for _, team in pairs(ev.groups or {}) do
    if team ~= "" and not seen[team] then seen[team] = true names[#names + 1] = team end
  end
  for _, sl in ipairs(ev.slots) do
    if sl.team and sl.team ~= "" and not seen[sl.team] then seen[sl.team] = true names[#names + 1] = sl.team end
  end
  table.sort(names)
  if #names >= 2 then
    local tab = state.tab[ev.id]
    if not (tab == ALL or seen[tab or ""]) then
      -- open on your own team, else the first
      tab = (mine and mine.team and seen[mine.team]) and mine.team or names[1]
      state.tab[ev.id] = tab
    end
    names[#names + 1] = ALL
    local prev
    for i, key in ipairs(names) do
      local b = teamTabs[i]
      if not b then
        b = UI.Button(d, "", 90, 24, "chip")
        b:SetScript("OnClick", function(self)
          state.tab[current.id] = self.key
          C:RefreshCalendarPage()
          d.scroll:SetVerticalScroll(0)
        end)
        teamTabs[i] = b
      end
      b.key = key
      local n = 0
      for _, sl in ipairs(ev.slots) do
        if sl.st == "" and sl.grp and (key == ALL or sl.team == key) then n = n + 1 end
      end
      b.text:SetText((key == ALL and "All teams" or key) .. MUTED .. "  " .. n .. "|r")
      b:SetWidth(math.ceil(b.text:GetStringWidth()) + 26)
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 16, -88) end
      b.tip = key == ALL and "Every team at once." or ("Show " .. key .. ". While dragging a player, hold over a tab to open that team.")
      UI.SetActive(b, tab == key)
      b:Show()
      prev = b
    end
    for i = #names + 1, #teamTabs do teamTabs[i]:Hide() end
    d.scroll:SetPoint("TOPLEFT", 10, -120)
  else
    for _, b in ipairs(teamTabs) do b:Hide() end
    d.scroll:SetPoint("TOPLEFT", 10, -90)
  end
  fillGroups(ev)
end

C:RegisterPage("calendar", build, function() C:RefreshCalendarPage() end)
C:Listen("EVENTS_UPDATED", function()
  if page and page:IsVisible() then
    local ok, err = pcall(C.RefreshCalendarPage, C)
    if not ok then C:ReportError("refreshing the calendar", err) end
  end
end)
