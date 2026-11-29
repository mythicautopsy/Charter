-- Charter: professions.
-- The game only tells an addon about the player's own professions, so each
-- character records its own and shares them (field "prof"):
--   "Alchemy:265:300;Herbalism:300:300"
local _, C = ...

local KNOWN = {
  Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true,
  Herbalism = true, Leatherworking = true, Mining = true, Skinning = true,
  Tailoring = true, Jewelcrafting = true, Inscription = true,
  Cooking = true, ["First Aid"] = true, Fishing = true,
}
C.PROFESSIONS = KNOWN

-- Read this character's professions. Tries the modern API first, then the
-- classic skill list. Returns the encoded string, or nil if neither worked.
function C:ReadMyProfessions()
  local found = {}
  local function add(name, rank, max)
    if name and not self.IsSecret(name) and KNOWN[name] and tonumber(rank) then
      found[name] = { tonumber(rank), tonumber(max) or 0 }
    end
  end
  if GetProfessions and GetProfessionInfo then
    local ok, p1, p2, arch, fish, cook = pcall(GetProfessions)
    if ok then
      for _, idx in pairs({ p1, p2, arch, fish, cook }) do
        local ok2, name, _, rank, max = pcall(GetProfessionInfo, idx)
        if ok2 then add(name, rank, max) end
      end
    end
  end
  if not next(found) and GetNumSkillLines and GetSkillLineInfo then
    local ok, n = pcall(GetNumSkillLines)
    if ok and n and not self.IsSecret(n) then
      for i = 1, n do
        local name, isHeader, _, rank, _, _, max = GetSkillLineInfo(i)
        if not isHeader then add(name, rank, max) end
      end
    end
  end
  local names = {}
  for name in pairs(found) do names[#names + 1] = name end
  table.sort(names)
  local parts = {}
  for _, name in ipairs(names) do
    parts[#parts + 1] = name .. ":" .. found[name][1] .. ":" .. found[name][2]
  end
  return table.concat(parts, ";")
end

-- Decode a record's professions into { { name, rank, max }, ... }.
function C:Professions(rec)
  local v = self:FieldValue(rec, "prof")
  local out = {}
  if not v then return out end
  for part in tostring(v):gmatch("[^;]+") do
    local name, rank, max = part:match("^([^:]+):(%d+):?(%d*)$")
    if name then out[#out + 1] = { name = name, rank = tonumber(rank), max = tonumber(max) } end
  end
  return out
end

function C:ProfessionText(rec, sep)
  local list = {}
  for _, p in ipairs(self:Professions(rec)) do
    list[#list + 1] = p.name .. " " .. p.rank
  end
  return table.concat(list, sep or " · ")
end

function C:HasProfession(rec, name)
  for _, p in ipairs(self:Professions(rec)) do
    if p.name == name then return true end
  end
  return false
end

-- Professions present anywhere in the guild, sorted.
function C:GuildProfessionNames()
  local g = self:Guild()
  local seen, out = {}, {}
  if not g then return out end
  for _, rec in pairs(g.members) do
    for _, p in ipairs(self:Professions(rec)) do
      if not seen[p.name] then seen[p.name] = true; out[#out + 1] = p.name end
    end
  end
  table.sort(out)
  return out
end

-- Keep this character's entry current ------------------------------------------------
local pending = false
local function update()
  pending = false
  local g = C:Guild()
  local me = g and g.baselined and g.members[UnitGUID("player") or ""]
  if not me then return end
  local value = C:ReadMyProfessions()
  if value == nil or value == "" then return end
  if (C:FieldValue(me, "prof") or "") ~= value then
    C:EditField(me, "prof", value, true)
  end
end

local function schedule()
  if pending then return end
  pending = true
  C_Timer.After(5, update)
end

C:Listen("READY", schedule)
C:On("SKILL_LINES_CHANGED", schedule)
C:On("TRADE_SKILL_SHOW", schedule)
C:On("CHAT_MSG_SKILL", schedule)
