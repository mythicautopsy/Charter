-- Charter: core setup, saved data, events and slash commands.
local ADDON, C = ...

C.VERSION = "0.3.11"
C.PREFIX = "Charter"
C.LOG_CAP = 1500

local DEFAULTS = {
  schema = 1,
  guilds = {},
  myChars = {},          -- [guid] = { name, guildKey, class, level, seen }
  privateNotes = {},     -- [guid] = text, never shared
  window = {},           -- saved position and height
  settings = {
    officerRankMax = 1,  -- fallback until the Guild Master's setting arrives by sync
    inactiveDays = 30,
    milestoneLevel = 60,
    windowScale = 1,
    syncEnabled = true,
    replaceGuild = false, -- open Charter instead of the game's guild window
    rosterChat = true,    -- guild chat strip under the roster
    debug = false,
  },
}

local function copyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      copyDefaults(v, dst[k])
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

-- Event dispatch -------------------------------------------------------------
local frame = CreateFrame("Frame")
C.frame = frame
local handlers = {}

function C:On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok and C.db and C.db.settings.debug then
      C:Print("error in " .. event .. ": " .. tostring(err))
    end
  end
end)

-- Small callback bus so modules can refresh the UI.
local listeners = {}
function C:Listen(name, fn)
  listeners[name] = listeners[name] or {}
  table.insert(listeners[name], fn)
end
function C:Fire(name, ...)
  local list = listeners[name]
  if not list then return end
  for i = 1, #list do pcall(list[i], ...) end
end

function C:Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffe0b252Charter|r: " .. tostring(msg))
end

-- Report an error once per place, so a broken part shows a message instead of
-- silently blanking the window.
local reported = {}
function C:ReportError(where, err)
  if reported[where] then return end
  reported[where] = true
  self:Print("|cffff9a8aSomething went wrong in " .. where .. ":|r " .. tostring(err))
  self:Print("Please send this message to the author (MythicAutopsy).")
end

function C:Debug(msg)
  if self.db and self.db.settings.debug then self:Print("|cff8d93a0" .. tostring(msg) .. "|r") end
end

-- Guild data -----------------------------------------------------------------
-- Forever has no realms, so the guild name alone identifies it; the realm is
-- added when the client reports one, so the same code is safe either way.
function C:GuildKey()
  if not IsInGuild() then return nil end
  local name, _, _, realm = GetGuildInfo("player")
  if not name or self.IsSecret(name) then return nil end
  if realm and realm ~= "" and not self.IsSecret(realm) then
    return name .. "@" .. realm
  end
  return name
end

function C:Guild()
  if not self.db then return nil end
  local key = self:GuildKey()
  if not key then return nil end
  local g = self.db.guilds[key]
  if not g then
    g = {
      name = key,
      members = {},   -- [guid] = record
      former = {},    -- [guid] = record (with leftAt)
      log = {},       -- oldest first
      baselined = false,
      lastScan = 0,
      syncHash = nil,
    }
    self.db.guilds[key] = g
  end
  -- guild-wide shared settings travel like a member record
  if not g.guildRec then g.guildRec = { guid = "guild", f = {} } end
  return g
end

-- Officer status of the player on this client.
function C:IAmOfficer()
  if C_GuildInfo and C_GuildInfo.IsGuildOfficer then
    local ok, res = pcall(C_GuildInfo.IsGuildOfficer)
    if ok and res and not self.IsSecret(res) then return true end
  end
  if CanViewOfficerNote then
    local ok, res = pcall(CanViewOfficerNote)
    if ok and res and not self.IsSecret(res) then return true end
  end
  return false
end

-- Init -------------------------------------------------------------------------
C:On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  CharterDB = CharterDB or {}
  copyDefaults(DEFAULTS, CharterDB)
  C.db = CharterDB
  C:Fire("DB_READY")
end)

C:On("PLAYER_LOGIN", function()
  C:Fire("LOGIN")
end)

-- Slash commands --------------------------------------------------------------
local function slash(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "" then
    C:ToggleWindow()
  elseif msg == "probe" then
    C:RunProbe()
  elseif msg == "scan" then
    C:RequestRoster(true)
    C:Print("Roster scan requested.")
    if rawget(_G, "PM_Data") then C.ScanPM(true) end
  elseif msg == "sync" then
    C:StartSync(true)
  elseif msg == "guild" then
    C:OpenGameGuildWindow()
  elseif msg == "debug" then
    C.db.settings.debug = not C.db.settings.debug
    C:Print("Debug messages " .. (C.db.settings.debug and "on" or "off") .. ".")
  elseif msg == "reset" then
    StaticPopup_Show("CHARTER_RESET_GUILD")
  else
    C:Print("/charter - open the window")
    C:Print("/charter probe - report what guild data the client gives addons")
    C:Print("/charter scan - rescan the guild roster now (and Profession Master's professions)")
    C:Print("/charter sync - ask guildmates for their data now")
    C:Print("/charter guild - open the game's own guild window")
    C:Print("/charter debug - toggle debug messages")
  end
end

SLASH_CHARTER1 = "/charter"
SLASH_CHARTER2 = "/ch"
SlashCmdList.CHARTER = slash

StaticPopupDialogs["CHARTER_RESET_GUILD"] = {
  text = "Delete all Charter data for your current guild on this account? Guildmates running Charter can sync most of it back.",
  button1 = YES,
  button2 = NO,
  OnAccept = function()
    local key = C:GuildKey()
    if key then
      C.db.guilds[key] = nil
      C:Print("Guild data cleared. Rescanning.")
      C:RequestRoster(true)
    end
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

-- Addon compartment (the addon list button by the minimap).
function Charter_OnAddonCompartmentClick()
  C:ToggleWindow()
end
