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

-- Not shown anywhere in Charter (still recorded, in case that changes):
-- secondary professions and gathering professions.
local IGNORED = {
  ["First Aid"] = true, Fishing = true, Cooking = true,
  Herbalism = true, Mining = true, Skinning = true,
}
C.IGNORED_PROFESSIONS = IGNORED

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

-- Decode a record's professions into { { name, rank, max, recipes }, ... }.
-- What the character shared through Charter comes first; for anyone who
-- hasn't, what Profession Master knows about them fills the gap (no rank,
-- since Profession Master only keeps recipe lists for other players).
function C:Professions(rec)
  local v = self:FieldValue(rec, "prof")
  local out = {}
  local pm = self:PMEntry(rec)
  local recipes = {}
  if pm then
    for _, p in ipairs(pm.profs) do recipes[p.name] = p.recipes end
  end
  if v then
    for part in tostring(v):gmatch("[^;]+") do
      local name, rank, max = part:match("^([^:]+):(%d+):?(%d*)$")
      if name and not IGNORED[name] then
        out[#out + 1] = { name = name, rank = tonumber(rank), max = tonumber(max), recipes = recipes[name], crafts = pm and (pm.craftsBy or pm.rareBy) and (pm.craftsBy or pm.rareBy)[name] }
      end
    end
  end
  if #out == 0 and pm then
    for _, p in ipairs(pm.profs) do
      if not IGNORED[p.name] then
        out[#out + 1] = { name = p.name, rank = p.rank, recipes = p.recipes, crafts = p.crafts or p.rare, fromPM = true }
      end
    end
  end
  return out
end

function C:ProfessionText(rec, sep)
  local list = {}
  for _, p in ipairs(self:Professions(rec)) do
    list[#list + 1] = p.rank and (p.name .. " " .. p.rank) or p.name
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

-- Profession Master ------------------------------------------------------------------
-- Profession Master (if installed) keeps the professions and recipe lists of
-- every guildmate who runs it. Charter reads them once you log in (and on
-- /charter scan) and keeps a copy, so the roster shows professions for
-- people who don't run Charter. Read only: Charter never writes to it.
-- Its saved data isn't an official interface, so every read is guarded and a
-- change in its format just means nothing is imported.
--   PM_Data[node].guildmates[name-realm][skillLineId] = { recipe ids }
--   PM_Data[node].own[name-realm][skillLineId]        = { { skillId = ... } }
--   PM_Data[node].ownLevels[name-realm][skillLineId]  = level (your characters)
--   PM_Data[node].skillTimes[name-realm][skillLineId] = last update
local PM_PROFESSIONS = {
  [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking",
  [171] = "Alchemy", [182] = "Herbalism", [185] = "Cooking", [186] = "Mining",
  [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting",
  [356] = "Fishing", [393] = "Skinning", [755] = "Jewelcrafting", [773] = "Inscription",
}

local NO_RECIPES = { Herbalism = true, Skinning = true, Fishing = true }

local function count(t)
  local n = 0
  if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
  return n
end

-- The Profession Master node holding this character, and the "-Realm" suffix
-- it adds to names (taken from our own entry, so nothing is guessed).
local function findNode(myName)
  local data = rawget(_G, "PM_Data")
  if type(data) ~= "table" then return nil, nil, "Profession Master data not loaded" end
  local prefix = myName .. "-"
  for nodeKey, node in pairs(data) do
    if type(node) == "table" then
      for _, field in ipairs({ "ownLevels", "own", "skillTimes", "guildmates" }) do
        local list = node[field]
        if type(list) == "table" then
          for key in pairs(list) do
            if type(key) == "string" then
              if key == myName then return node, "", nodeKey end
              if key:sub(1, #prefix) == prefix then return node, key:sub(#myName + 1), nodeKey end
            end
          end
        end
      end
    end
  end
  return nil, nil, "this character isn't in Profession Master's data yet"
end

-- Quality of what a Profession Master skill makes: 1 common, 2 uncommon,
-- 3 rare, 4 epic, 5 legendary, and 6 for enchants (no item, shown in the
-- game's light blue).
C.CRAFT_ENCHANT = 6
local COLOR_QUALITY = {
  ffffffff = 1, ff1eff00 = 2, ff0070dd = 3, ffa335ee = 4, ffff8000 = 5, ff71d5ff = 6,
}
local function skillQuality(info)
  local c = type(info.itemColor) == "string" and COLOR_QUALITY[info.itemColor:lower()]
  if c then return c end
  return type(info.itemLink) == "string" and tonumber(info.itemLink:match("|cnIQ(%d)")) or nil
end
-- best first: legendary, epic, rare, enchants, uncommon, common
local QUALITY_ORDER = { [5] = 6, [4] = 5, [3] = 4, [6] = 3, [2] = 2, [1] = 1 }

local function readCharacter(node, key, skills, crafts)
  local byId = {}
  local function note(id, recipes)
    local name = type(id) == "number" and PM_PROFESSIONS[id]
    if not name or IGNORED[name] then return nil end
    byId[id] = byId[id] or { name = name, ids = {} }
    if recipes and recipes > (byId[id].recipes or 0) then byId[id].recipes = recipes end
    return byId[id]
  end
  for _, field in ipairs({ "guildmates", "own" }) do
    local profs = type(node[field]) == "table" and node[field][key]
    if type(profs) == "table" then
      for id, list in pairs(profs) do
        local p = note(id, count(list))
        if p and type(list) == "table" then
          for _, entry in pairs(list) do
            local sid = type(entry) == "table" and entry.skillId or entry
            if type(sid) == "number" then p.ids[sid] = true end
          end
        end
      end
    end
  end
  local times = type(node.skillTimes) == "table" and node.skillTimes[key]
  local updated = 0
  if type(times) == "table" then
    for id, t in pairs(times) do
      note(id)
      if type(t) == "number" and t > updated then updated = t end
    end
  end
  local levels = type(node.ownLevels) == "table" and node.ownLevels[key]
  if type(levels) == "table" then
    for id, lvl in pairs(levels) do
      local p = note(id)
      if p and type(lvl) == "number" then p.rank = lvl end
    end
  end
  local profs = {}
  for _, p in pairs(byId) do
    -- gathering professions have no real recipes to count
    if p.recipes == 0 or NO_RECIPES[p.name] then p.recipes = nil end
    -- everything they can craft, with its quality, best first
    local list = {}
    if type(skills) == "table" then
      for sid in pairs(p.ids) do
        local info = skills[sid]
        local q = type(info) == "table" and skillQuality(info)
        if q and type(info.name) == "string" then
          crafts[sid] = crafts[sid] or {
            n = info.name, q = q,
            l = type(info.itemLink) == "string" and info.itemLink or nil,
            s = type(info.skillLink) == "string" and info.skillLink or nil,
            i = (type(info.icon) == "number" or type(info.icon) == "string") and info.icon or nil,
          }
          list[#list + 1] = sid
        end
      end
    end
    table.sort(list, function(a, b)
      local qa, qb = QUALITY_ORDER[crafts[a].q] or 0, QUALITY_ORDER[crafts[b].q] or 0
      if qa ~= qb then return qa > qb end
      return crafts[a].n < crafts[b].n
    end)
    p.crafts = #list > 0 and list or nil
    p.ids = nil
    profs[#profs + 1] = p
  end
  table.sort(profs, function(a, b) return a.name < b.name end)
  return profs, updated
end

-- Key profession cooldowns. Profession Master keeps, per character, when each
-- cooldown spell is ready again (0 = ready). Arcanite, Legionite and the
-- elemental transmutes share one timer, so they're one "Transmute". The one-
-- hour Iron to Gold and Mithril to Truesilver aren't worth tracking.
local COOLDOWNS = {
  { key = "transmute", name = "Transmute", prof = "Alchemy",
    spells = { 17187, 1317279, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566 } },
  { key = "mooncloth", name = "Mooncloth", prof = "Tailoring", spells = { 18560 } },
  { key = "salt", name = "Salt Shaker", prof = "Leatherworking", spells = { 19566 } },
}
C.COOLDOWNS = COOLDOWNS

-- { [guid] = { [cooldown key] = ready-at time (0 = ready) } }
local function readCooldowns(node, suffix, byKey, self)
  local out = {}
  if type(node.cooldowns) ~= "table" then return out end
  for key, spells in pairs(node.cooldowns) do
    if type(key) == "string" and type(spells) == "table" then
      local name = key
      if suffix ~= "" and key:sub(-#suffix) == suffix then name = key:sub(1, #key - #suffix) end
      local guid = byKey[self.NameKey(name)]
      if guid then
        for _, cd in ipairs(COOLDOWNS) do
          local at
          for _, id in ipairs(cd.spells) do
            local t = spells[id]
            if type(t) == "number" then at = math.max(at or 0, t) end
          end
          if at then
            out[guid] = out[guid] or {}
            out[guid][cd.key] = math.floor(at)
          end
        end
      end
    end
  end
  return out
end

-- A character's key cooldowns: { { key, name, prof, at, ready }, ... },
-- ready ones first, then soonest.
function C:Cooldowns(rec)
  local g = self:Guild()
  local mine = g and g.pmCooldowns and rec and g.pmCooldowns[rec.guid]
  local list = {}
  if not mine then return list end
  local now = self.Now()
  for _, cd in ipairs(COOLDOWNS) do
    local at = mine[cd.key]
    if at then
      list[#list + 1] = { key = cd.key, name = cd.name, prof = cd.prof, at = at, ready = at <= now }
    end
  end
  table.sort(list, function(a, b)
    if a.ready ~= b.ready then return a.ready end
    return a.at < b.at
  end)
  return list
end

-- "Ready" or how long until it is ("13h 20m", "1d 4h", "45m").
function C.CooldownText(cd)
  if cd.ready then return "|cff7fd18bReady|r" end
  local left = cd.at - C.Now()
  local d, h, m = math.floor(left / 86400), math.floor(left % 86400 / 3600), math.floor(left % 3600 / 60)
  local text = d > 0 and (d .. "d " .. h .. "h") or h > 0 and (h .. "h " .. m .. "m") or (math.max(m, 1) .. "m")
  return "|cffe0b252" .. text .. "|r"
end

-- Rebuild the copy of Profession Master's data. Returns members matched, or
-- nil and a reason.
function C:ScanProfessionMaster()
  local g = self:Guild()
  local me = g and g.members[UnitGUID("player") or ""]
  if not me then return nil, "roster not read yet" end
  local node, suffix, why = findNode(me.name)
  if not node then return nil, why end
  local byKey = {}
  for guid, rec in pairs(g.members) do byKey[self.NameKey(rec.name)] = guid end
  local result, seen, matched = {}, {}, 0
  local skills, crafts = rawget(_G, "PM_Skills"), {}
  for _, field in ipairs({ "guildmates", "own", "skillTimes", "ownLevels" }) do
    local list = node[field]
    if type(list) == "table" then
      for key in pairs(list) do
        if type(key) == "string" and not seen[key] then
          seen[key] = true
          local name = key
          if suffix ~= "" and key:sub(-#suffix) == suffix then name = key:sub(1, #key - #suffix) end
          local guid = byKey[self.NameKey(name)]
          if guid then
            local profs, updated = readCharacter(node, key, skills, crafts)
            if #profs > 0 then
              local craftsBy = {}
              for _, p in ipairs(profs) do craftsBy[p.name] = p.crafts end
              result[guid] = { profs = profs, updated = updated, craftsBy = craftsBy }
              matched = matched + 1
            end
          end
        end
      end
    end
  end
  g.pmProf = result
  g.pmCrafts = crafts
  g.pmCooldowns = readCooldowns(node, suffix, byKey, self)
  g.pmScanned = self.Now()
  return matched
end

-- A craft: { n = name, q = quality (see skillQuality), l = item link,
-- s = recipe link, i = icon }.
function C:PMCraft(id)
  local g = self:Guild()
  return g and g.pmCrafts and g.pmCrafts[id] or nil
end

function C:PMEntry(rec)
  local g = self:Guild()
  return g and g.pmProf and rec and g.pmProf[rec.guid] or nil
end

local function scanPM(manual)
  local ok, matched, why = pcall(C.ScanProfessionMaster, C)
  if not ok then
    C:Debug("Profession Master import failed: " .. tostring(matched))
    if manual then C:Print("Couldn't read Profession Master's data (it may have changed format).") end
    return
  end
  if matched then
    C:Debug("Profession Master: professions for " .. matched .. " members imported.")
    if manual then C:Print("Profession Master: professions for " .. matched .. " members imported.") end
    C:Fire("ROSTER_UPDATED")
  elseif manual and rawget(_G, "PM_Data") then
    C:Print("Profession Master: nothing imported (" .. tostring(why) .. ").")
  end
end
C.ScanPM = scanPM

-- every login, once the roster has been read
local pmDone = false
C:Listen("READY", function()
  if pmDone then return end
  pmDone = true
  C_Timer.After(3, function() scanPM(false) end)
end)

function C:ProfessionMasterReport()
  local api = rawget(_G, "ProfessionMasterApi")
  local data = rawget(_G, "PM_Data")
  local parts = { "loaded=" .. tostring(type(data) == "table"), "api=" .. tostring(api and api.Version) }
  local g = self:Guild()
  local me = g and g.members[UnitGUID("player") or ""]
  parts[#parts + 1] = "realm=" .. tostring(GetNormalizedRealmName and GetNormalizedRealmName())
  if me and type(data) == "table" then
    local ok, node, suffix, keyOrWhy = pcall(findNode, me.name)
    if ok and node then
      parts[#parts + 1] = "node=" .. tostring(keyOrWhy) .. " suffix=" .. tostring(suffix)
      parts[#parts + 1] = "guildmates=" .. count(node.guildmates)
    else
      parts[#parts + 1] = "node=none (" .. tostring(ok and keyOrWhy or node) .. ")"
    end
  end
  if g and g.pmProf then parts[#parts + 1] = "imported=" .. count(g.pmProf) .. " " .. self.Ago(g.pmScanned) end
  return table.concat(parts, " ")
end
