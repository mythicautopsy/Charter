-- Charter: helpers for names, time, text and restricted ("secret") values.
local _, C = ...

-- Midnight-era clients can hand addons "secret" values in restricted states
-- (combat, instances). issecretvalue exists on those clients; elsewhere we
-- assume nothing is secret.
local issecret = _G.issecretvalue
function C.IsSecret(v)
  if issecret then
    local ok, res = pcall(issecret, v)
    return ok and res and true or false
  end
  return false
end

function C.Now()
  return GetServerTime and GetServerTime() or time()
end

-- Names ------------------------------------------------------------------------
-- Forever characters have a two-part name ("First Surname") and no realm.
-- Never split on "-" blindly: only strip a trailing "-Realm" when it matches
-- the player's own realm, so a surname can never be cut off.
local myRealm
function C.DisplayName(raw)
  if not raw or raw == "" then return "?" end
  if C.IsSecret(raw) then return "?" end
  myRealm = myRealm or (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
  if myRealm ~= "" then
    local suffix = "-" .. myRealm
    if raw:sub(-#suffix) == suffix then
      return raw:sub(1, #raw - #suffix)
    end
  end
  return raw
end

-- Same key for "Name", "Name-Realm" and odd spacing, for matching senders.
function C.NameKey(raw)
  local n = C.DisplayName(raw)
  local key = n:lower():gsub("%s+", " ")
  return key
end

-- Time -------------------------------------------------------------------------
function C.Ago(ts)
  if not ts or ts == 0 then return "never" end
  local d = C.Now() - ts
  if d < 60 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if d < 86400 then return math.floor(d / 3600) .. " h ago" end
  if d < 86400 * 2 then return "yesterday" end
  if d < 86400 * 60 then return math.floor(d / 86400) .. " days ago" end
  return date("%d %b %Y", ts)
end

function C.Date(ts)
  if not ts or ts == 0 then return "unknown" end
  return date("%d %b %Y", ts)
end

-- Text -------------------------------------------------------------------------
-- Separators used on the wire; stripped from anything a player types.
C.SEP_FIELD = "\031"
C.SEP_REC = "\030"

function C.Clean(s, maxLen)
  if s == nil then return "" end
  s = tostring(s)
  s = s:gsub("[%z\001-\031]", " "):gsub("|", "/")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if maxLen and #s > maxLen then s = s:sub(1, maxLen) end
  return s
end

function C.Split(s, sep)
  local out = {}
  local start = 1
  while true do
    local i = string.find(s, sep, start, true)
    if not i then
      table.insert(out, s:sub(start))
      break
    end
    table.insert(out, s:sub(start, i - 1))
    start = i + #sep
  end
  return out
end

-- Simple stable string hash (fits in a double without losing precision).
function C.Hash(s)
  local h = 5381
  for i = 1, #s do
    h = (h * 33 + s:byte(i)) % 2147483647
  end
  return h
end

-- Class colours ------------------------------------------------------------------
function C.ClassColor(classFile)
  local c = classFile and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(classFile))
  if c then return c.r, c.g, c.b end
  local t = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if t then return t.r, t.g, t.b end
  return 0.8, 0.8, 0.8
end

function C.ClassHex(classFile)
  local r, g, b = C.ClassColor(classFile)
  return string.format("ff%02x%02x%02x", r * 255, g * 255, b * 255)
end

-- True if version string a is newer than b ("0.2.0" > "0.1.3").
function C.VersionNewer(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  local function parts(v)
    local out = {}
    for n in v:gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return out
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

-- Localised class name ("Hunter") from the class file name ("HUNTER").
function C.ClassName(classFile)
  if not classFile then return "" end
  local names = LOCALIZED_CLASS_NAMES_MALE
  local n = names and names[classFile]
  if n then return n end
  return classFile:sub(1, 1) .. classFile:sub(2):lower()
end
