-- Charter: main window and shared widgets.
local _, C = ...

local UI = {}
C.UI = UI

UI.colors = {
  bg      = { 0.078, 0.086, 0.110 },
  panel   = { 0.094, 0.106, 0.133 },
  well    = { 0.059, 0.067, 0.086 },
  border  = { 0.173, 0.192, 0.235 },
  text    = { 0.910, 0.902, 0.882 },
  soft    = { 0.788, 0.800, 0.827 },
  muted   = { 0.553, 0.576, 0.627 },
  gold    = { 0.878, 0.698, 0.322 },
  good    = { 0.498, 0.820, 0.545 },
  bad     = { 1.000, 0.604, 0.541 },
  blue    = { 0.435, 0.659, 1.000 },
  purple  = { 0.788, 0.627, 1.000 },
  hover   = { 0.149, 0.165, 0.200 },
}
local col = UI.colors
local FLAT = "Interface\\Buttons\\WHITE8x8"

function UI.Font(fs, size, color, flags)
  fs:SetFont(STANDARD_TEXT_FONT, size or 12, flags or "")
  local c = color or col.text
  fs:SetTextColor(c[1], c[2], c[3])
  return fs
end

function UI.Text(parent, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  UI.Font(fs, size, color)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

function UI.Box(parent, bg, border)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
  local b = bg or col.panel
  local e = border or col.border
  f:SetBackdropColor(b[1], b[2], b[3], b[4] or 1)
  f:SetBackdropBorderColor(e[1], e[2], e[3], e[4] or 1)
  return f
end

-- Flat button. style: "primary" (gold), "chip" (toggle pill) or nil (outline).
function UI.Button(parent, label, width, height, style)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width or 90, height or 26)
  b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
  b.text = UI.Text(b, 12)
  b.text:SetPoint("CENTER")
  b.text:SetJustifyH("CENTER")
  b.text:SetText(label)
  b.style = style
  function b:Paint()
    if self.style == "primary" then
      self:SetBackdropColor(col.gold[1], col.gold[2], col.gold[3], self:IsEnabled() and 1 or 0.4)
      self:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], 1)
      self.text:SetTextColor(col.bg[1], col.bg[2], col.bg[3])
    elseif self.style == "chip" and self.active then
      self:SetBackdropColor(col.gold[1], col.gold[2], col.gold[3], 0.14)
      self:SetBackdropBorderColor(col.gold[1], col.gold[2], col.gold[3], 0.9)
      self.text:SetTextColor(0.94, 0.79, 0.43)
    else
      local h = self.hovered and col.hover or col.panel
      self:SetBackdropColor(h[1], h[2], h[3], 1)
      self:SetBackdropBorderColor(col.border[1], col.border[2], col.border[3], 1)
      local t = self:IsEnabled() and col.soft or col.muted
      self.text:SetTextColor(t[1], t[2], t[3])
    end
  end
  b:SetScript("OnEnter", function(self)
    self.hovered = true
    self:Paint()
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.hovered = false
    self:Paint()
    GameTooltip:Hide()
  end)
  b:HookScript("OnEnable", function(self) self:Paint() end)
  b:HookScript("OnDisable", function(self) self:Paint() end)
  b:Paint()
  return b
end

function UI.SetActive(btn, on)
  btn.active = on and true or false
  btn:Paint()
end

function UI.EditBox(parent, width, height)
  local box = UI.Box(parent, col.well)
  box:SetSize(width or 200, height or 26)
  local e = CreateFrame("EditBox", nil, box)
  e:SetPoint("TOPLEFT", 8, 0)
  e:SetPoint("BOTTOMRIGHT", -8, 0)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal)
  UI.Font(e, 12)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box.edit = e
  box.placeholder = UI.Text(box, 12, col.muted)
  box.placeholder:SetPoint("LEFT", 8, 0)
  e:HookScript("OnTextChanged", function(self)
    box.placeholder:SetShown(self:GetText() == "")
  end)
  return box
end

-- A small "x" at the right of an edit box that empties it. Call it after the
-- box's own OnTextChanged is set (SetScript would drop this hook).
function UI.AddClear(box)
  local e = box.edit
  e:SetPoint("BOTTOMRIGHT", -24, 0)
  local x = CreateFrame("Button", nil, box)
  x:SetSize(20, 20)
  x:SetPoint("RIGHT", -3, 0)
  x.text = UI.Text(x, 13, col.muted)
  x.text:SetPoint("CENTER", 0, 1)
  x.text:SetText("x")
  x:SetScript("OnEnter", function(self)
    self.text:SetTextColor(col.text[1], col.text[2], col.text[3])
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Clear")
    GameTooltip:Show()
  end)
  x:SetScript("OnLeave", function(self)
    self.text:SetTextColor(col.muted[1], col.muted[2], col.muted[3])
    GameTooltip:Hide()
  end)
  x:SetScript("OnClick", function()
    e:SetText("")
    e:ClearFocus()
  end)
  x:Hide()
  e:HookScript("OnTextChanged", function(self) x:SetShown(self:GetText() ~= "") end)
  box.clear = x
  return x
end

function UI.Divider(parent)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(col.border[1], col.border[2], col.border[3], 1)
  t:SetHeight(1)
  return t
end

-- Small label + value block used on the member card.
function UI.Stat(parent, label, width)
  local f = UI.Box(parent, col.well, col.well)
  f:SetSize(width or 130, 40)
  f.label = UI.Text(f, 11, col.muted)
  f.label:SetPoint("TOPLEFT", 8, -6)
  f.label:SetText(label)
  f.value = UI.Text(f, 12, col.text)
  f.value:SetPoint("TOPLEFT", 8, -21)
  f.value:SetPoint("RIGHT", -8, 0)
  return f
end

-- Prompt: a small form with one or more text fields.
-- fields = { { label = "Discord", value = "x", max = 40 }, ... }
local prompt
function UI.Prompt(title, fields, onSave, hint)
  if not prompt then
    prompt = UI.Box(UIParent, col.bg, col.gold)
    prompt:SetFrameStrata("DIALOG")
    prompt:SetSize(360, 100)
    prompt:SetPoint("CENTER", 0, 80)
    prompt:EnableMouse(true)
    prompt.title = UI.Text(prompt, 14, col.text)
    prompt.title:SetPoint("TOPLEFT", 16, -14)
    prompt.hint = UI.Text(prompt, 11, col.muted)
    prompt.hint:SetPoint("TOPLEFT", 16, -34)
    prompt.hint:SetPoint("RIGHT", -16, 0)
    prompt.hint:SetWordWrap(true)
    prompt.rows = {}
    prompt.save = UI.Button(prompt, "Save", 90, 26, "primary")
    prompt.cancel = UI.Button(prompt, "Cancel", 90, 26)
    prompt.save:SetPoint("BOTTOMRIGHT", -16, 14)
    prompt.cancel:SetPoint("RIGHT", prompt.save, "LEFT", -8, 0)
    prompt.cancel:SetScript("OnClick", function() prompt:Hide() end)
    tinsert(UISpecialFrames, "CharterPrompt")
    _G.CharterPrompt = prompt
  end
  prompt.title:SetText(title)
  prompt.hint:SetText(hint or "")
  local top = hint and hint ~= "" and 64 or 44
  for _, r in ipairs(prompt.rows) do r:Hide() end
  for i, fdef in ipairs(fields) do
    local r = prompt.rows[i]
    if not r then
      r = CreateFrame("Frame", nil, prompt)
      r:SetSize(328, 48)
      r.label = UI.Text(r, 11, col.muted)
      r.label:SetPoint("TOPLEFT", 0, 0)
      r.box = UI.EditBox(r, 328, 26)
      r.box:SetPoint("TOPLEFT", 0, -16)
      prompt.rows[i] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 16, -top - (i - 1) * 52)
    r.label:SetText(fdef.label)
    r.box.edit:SetMaxLetters(fdef.max or 80)
    r.box.edit:SetText(fdef.value or "")
    r.box.placeholder:SetText(fdef.placeholder or "")
    r.box.placeholder:SetShown((fdef.value or "") == "")
    r:Show()
  end
  prompt:SetHeight(top + #fields * 52 + 52)
  prompt.save:SetScript("OnClick", function()
    local values = {}
    for i = 1, #fields do values[i] = prompt.rows[i].box.edit:GetText() end
    prompt:Hide()
    onSave(values)
  end)
  prompt:Show()
  if prompt.rows[1] then prompt.rows[1].box.edit:SetFocus() end
end

-- Read-only text the player can copy (export).
local export
function UI.ShowExport(title, text, hintText)
  if not export then
    export = UI.Box(UIParent, col.bg, col.gold)
    export:SetFrameStrata("DIALOG")
    export:SetSize(560, 380)
    export:SetPoint("CENTER")
    export:EnableMouse(true)
    export.title = UI.Text(export, 14)
    export.title:SetPoint("TOPLEFT", 16, -14)
    local hint = UI.Text(export, 11, col.muted)
    hint:SetPoint("TOPLEFT", 16, -34)
    export.hint = hint
    local well = UI.Box(export, col.well)
    well:SetPoint("TOPLEFT", 16, -56)
    well:SetPoint("BOTTOMRIGHT", -16, 52)
    local scroll = CreateFrame("ScrollFrame", "CharterExportScroll", well, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetFontObject(ChatFontNormal)
    e:SetWidth(480)
    e:SetScript("OnEscapePressed", function() export:Hide() end)
    scroll:SetScrollChild(e)
    export.edit = e
    local close = UI.Button(export, "Close", 90, 26)
    close:SetPoint("BOTTOMRIGHT", -16, 14)
    close:SetScript("OnClick", function() export:Hide() end)
    tinsert(UISpecialFrames, "CharterExport")
    _G.CharterExport = export
  end
  export.title:SetText(title)
  export.hint:SetText(hintText or "Press Ctrl+C (Cmd+C on Mac) to copy, then paste into Google Sheets or Excel.")
  export.edit:SetText(text)
  export:Show()
  export.edit:SetFocus()
  export.edit:HighlightText()
end

-- Main window ---------------------------------------------------------------------
local W, H = 900, 600   -- 3:2, a landscape rectangle (the smallest width)
local MIN_H, MAX_H = 540, 1000
local MAX_W = 1600
local win

local TABS = {
  { key = "roster",   label = "Roster" },
  { key = "professions", label = "Professions" },
  { key = "calendar", label = "Raid Calendar" },
  { key = "overview", label = "Overview" },
  { key = "log",      label = "Log",      officer = true },
  { key = "settings", label = "Settings" },
}

local function initials(name)
  local out = ""
  for word in (name or ""):gmatch("%S+") do
    if #out < 3 and word:sub(1, 1):match("%a") then out = out .. word:sub(1, 1):upper() end
  end
  return out ~= "" and out or "G"
end

function C:BuildWindow()
  if win then return win end
  win = UI.Box(UIParent, col.bg)
  _G.CharterFrame = win
  local saved = self.db.window
  -- 0.3.1 changed the default size; forget heights saved before that once
  if (saved.sizeVersion or 0) < 2 then
    saved.h = nil
    saved.sizeVersion = 2
  end
  win:SetSize(math.max(W, math.min(MAX_W, saved.w or W)), math.max(MIN_H, math.min(MAX_H, saved.h or H)))
  if saved.point then
    win:SetPoint(saved.point, UIParent, saved.relPoint or saved.point, saved.x or 0, saved.y or 0)
  else
    win:SetPoint("CENTER")
  end
  -- MEDIUM like the game's own windows (bags, character, spellbook), so they
  -- can sit on top of Charter; clicking Charter brings it back to the front
  win:SetFrameStrata("MEDIUM")
  win:SetToplevel(true)
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:SetResizable(true)
  if win.SetResizeBounds then win:SetResizeBounds(W, MIN_H, MAX_W, MAX_H) end
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  local function savePosition()
    local point, _, relPoint, x, y = win:GetPoint(1)
    saved.point, saved.relPoint, saved.x, saved.y = point, relPoint, x, y
    saved.h = win:GetHeight()
    saved.w = win:GetWidth()
  end
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    savePosition()
    if C.SyncOverlays then C:SyncOverlays() end
  end)

  -- drag the bottom-right corner to make the window wider, taller or smaller
  local grip = CreateFrame("Button", nil, win)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  -- pin the top-left corner first: anchored at its centre the window would
  -- grow both ways, the corner would outrun the mouse and the size would
  -- jump back and forth (worst on high-resolution screens)
  local function stopSizing()
    if not win.sizing then return end
    win.sizing = false
    win:StopMovingOrSizing()
    savePosition()
    C:RefreshWindow()
  end
  grip:SetScript("OnMouseDown", function()
    local left, top = win:GetLeft(), win:GetTop()
    if left and top then
      win:ClearAllPoints()
      win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    win.sizing = true
    win:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", stopSizing)
  win:HookScript("OnHide", stopSizing)
  win:SetScript("OnSizeChanged", function()
    -- while dragging, the layout stretches by itself; the full refresh
    -- (lists, rows, overlays) runs once you let go
    if win.sizing or win.sizeRefresh then return end
    win.sizeRefresh = true
    C_Timer.After(0.05, function()
      win.sizeRefresh = false
      C:RefreshWindow()
    end)
  end)
  win:SetScale(self.db.settings.windowScale or 1)
  win:Hide()
  tinsert(UISpecialFrames, "CharterFrame")

  -- header
  local head = UI.Box(win, col.panel, col.panel)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(56)
  local line = UI.Divider(win)
  line:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
  line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT")

  local crest = UI.Box(head, col.gold, col.gold)
  crest:SetSize(34, 34)
  crest:SetPoint("LEFT", 16, 0)
  win.crestText = UI.Text(crest, 13, col.bg)
  win.crestText:SetPoint("CENTER")
  win.crestText:SetJustifyH("CENTER")

  win.guildName = UI.Text(head, 15, col.text)
  win.guildName:SetPoint("TOPLEFT", crest, "TOPRIGHT", 12, -1)
  win.guildInfo = UI.Text(head, 11, col.muted)
  win.guildInfo:SetPoint("BOTTOMLEFT", crest, "BOTTOMRIGHT", 12, 1)

  win.guildName:SetWidth(180)
  win.guildInfo:SetWidth(200)
  win.tabs = {}
  for _, t in ipairs(TABS) do
    local b = UI.Button(head, t.label, 70, 28, "chip")
    b:SetWidth(math.max(56, math.ceil(b.text:GetStringWidth()) + 24))
    b:SetScript("OnClick", function() C:ShowTab(t.key) end)
    b.def = t
    win.tabs[t.key] = b
  end

  local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
  close:SetPoint("RIGHT", -8, 0)
  close:SetScript("OnClick", function() win:Hide() end)

  win.badge = UI.Text(head, 11, col.soft)
  win.badge:SetPoint("RIGHT", close, "LEFT", -8, 6)
  win.badge:SetJustifyH("RIGHT")
  win.syncText = UI.Text(head, 11, col.muted)
  win.syncText:SetPoint("RIGHT", close, "LEFT", -8, -8)
  win.syncText:SetJustifyH("RIGHT")

  -- content area
  win.body = CreateFrame("Frame", nil, win)
  win.body:SetPoint("TOPLEFT", 1, -58)
  win.body:SetPoint("BOTTOMRIGHT", -1, 1)
  win.pages = {}
  return win
end

function C:Page(key)
  local w = self:BuildWindow()
  if not w.pages[key] then
    local p = CreateFrame("Frame", nil, w.body)
    p:SetAllPoints()
    p:Hide()
    w.pages[key] = p
  end
  return w.pages[key]
end

local builders = {}
function C:RegisterPage(key, build, refresh)
  builders[key] = { build = build, refresh = refresh }
end

function C:ShowTab(key)
  local w = self:BuildWindow()
  local def
  for _, t in ipairs(TABS) do if t.key == key then def = t end end
  if def and def.officer and not self:IAmOfficer() then key = "roster" end
  for k, p in pairs(w.pages) do p:SetShown(k == key) end
  local page = self:Page(key)
  local b = builders[key]
  if b and not page.built then
    page.built = true
    local ok, err = pcall(b.build, page)
    if not ok then self:ReportError("the " .. key .. " tab", err) end
  end
  page:Show()
  for k, btn in pairs(w.tabs) do UI.SetActive(btn, k == key) end
  w.current = key
  if b and b.refresh then
    local ok, err = pcall(b.refresh, page)
    if not ok then self:ReportError("refreshing the " .. key .. " tab", err) end
  end
end

function C:RefreshHeader()
  if not win then return end
  local g = self:Guild()
  local gname = self:GuildKey() or "No guild"
  win.crestText:SetText(initials(gname))
  win.guildName:SetText(gname)
  if g then
    local total, online, users = 0, 0, 0
    local weekAgo = self.Now() - 7 * 86400
    for _, rec in pairs(g.members) do
      total = total + 1
      if rec.online then online = online + 1 end
      if rec.charterSeen and rec.charterSeen > weekAgo then users = users + 1 end
    end
    local lfg = self:LFGCount()
    win.guildInfo:SetText(total .. " members · " .. online .. " online"
      .. (lfg > 0 and (" · |cff6fa8ff" .. lfg .. " in LFG|r") or "")
      .. " · " .. users .. " others using Charter")
    win.syncText:SetText("Last scan " .. self.Ago(g.lastScan) .. (self:QueueLength() > 0 and " · syncing" or ""))
  else
    win.guildInfo:SetText("Join a guild to use Charter")
    win.syncText:SetText("")
  end
  local me = g and g.members[UnitGUID("player") or ""]
  local rank = me and me.rankName or ""
  -- UnitName gives only the first name on Forever; the roster has the full name
  local myName = me and me.name or UnitName("player")
  win.badge:SetText(self.DisplayName(myName) .. (rank ~= "" and (" · " .. rank) or ""))
  -- lay out the tabs this player can use, left to right
  local officer = self:IAmOfficer()
  local prev
  for _, t in ipairs(TABS) do
    local b = win.tabs[t.key]
    local show = officer or not t.officer
    b:SetShown(show)
    if show then
      b:ClearAllPoints()
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", win.tabs.roster:GetParent(), "LEFT", 290, 0) end
      prev = b
    end
  end
end

function C:ToggleWindow()
  local w = self:BuildWindow()
  if w:IsShown() then
    w:Hide()
    return
  end
  w:Show()
  self:RefreshHeader()
  self:ShowTab(w.current or "roster")
  self:RequestRoster(false)
end

function C:RefreshWindow()
  if not win or not win:IsShown() then return end
  self:RefreshHeader()
  local b = builders[win.current]
  if b and b.refresh then
    local ok, err = pcall(b.refresh, self:Page(win.current))
    if not ok then self:ReportError("refreshing the " .. tostring(win.current) .. " tab", err) end
  end
  if self.SyncOverlays then self:SyncOverlays() end
end

C:Listen("ROSTER_UPDATED", function() C:RefreshWindow() end)
C:Listen("LOG_ADDED", function() C:RefreshWindow() end)
C:Listen("LFG_UPDATED", function() C:RefreshWindow() end)
