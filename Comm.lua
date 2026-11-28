-- Charter: addon messaging over the guild and officer channels.
-- A paced send queue (Blizzard throttles addon messages per prefix) and
-- splitting/joining of messages longer than the 255-byte limit.
local _, C = ...

local MAX_PART = 240        -- payload bytes per message, leaves room for the header
local BURST = 4             -- messages allowed back to back
local REFILL = 1.2          -- seconds to earn one more message
local STALE_PARTS = 60      -- seconds before an unfinished multi-part message is dropped

local queue = { GUILD = {}, OFFICER = {} }
local tokens = BURST
local lastRefill = 0
local nextId = 0
local ticker

local function idString()
  nextId = (nextId + 1) % 1296
  local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
  local a = math.floor(nextId / 36) + 1
  local b = nextId % 36 + 1
  return digits:sub(a, a) .. digits:sub(b, b)
end

local function rawSend(text, channel)
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, C.PREFIX, text, channel)
  if not ok then return false end
  -- Newer clients return a result enum (0 = success); older ones a boolean or nothing.
  if res == nil or res == true or res == 0 then return true end
  if Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success then return true end
  return false
end

local function canSendNow()
  if not IsInGuild() then return false end
  -- Forever blocks addon messages inside instances; hold the queue until we leave.
  local inInstance = IsInInstance()
  if inInstance and not C.IsSecret(inInstance) then return false end
  return true
end

local function pump()
  local now = GetTime()
  tokens = math.min(BURST, tokens + (now - lastRefill) / REFILL)
  lastRefill = now
  if not canSendNow() then return end
  for _, channel in ipairs({ "OFFICER", "GUILD" }) do
    local q = queue[channel]
    while tokens >= 1 and #q > 0 do
      if rawSend(q[1], channel) then
        table.remove(q, 1)
        tokens = tokens - 1
      else
        return -- throttled or blocked; try again on the next tick
      end
    end
  end
end

-- Queue one logical message; it is split if it is too long.
function C:Send(body, channel)
  channel = channel or "GUILD"
  if channel == "OFFICER" and not self:IAmOfficer() then return end
  local q = queue[channel]
  if #body <= MAX_PART then
    table.insert(q, "S" .. body)
  else
    local id = idString()
    local pos, n = 1, #body
    while pos <= n do
      local piece = body:sub(pos, pos + MAX_PART - 1)
      local tag
      if pos == 1 then tag = "F" elseif pos + MAX_PART > n then tag = "L" else tag = "M" end
      table.insert(q, tag .. id .. piece)
      pos = pos + MAX_PART
    end
  end
  pump()
end

function C:QueueLength()
  return #queue.GUILD + #queue.OFFICER
end

-- Receiving ------------------------------------------------------------------------
local partial = {} -- [sender .. id] = { parts, t }

local function deliver(body, channel, sender)
  C:OnMessage(body, channel, sender)
end

C:On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
  if C.IsSecret(prefix) or prefix ~= C.PREFIX then return end
  if C.IsSecret(text) or C.IsSecret(sender) or C.IsSecret(channel) then return end
  if channel ~= "GUILD" and channel ~= "OFFICER" then return end
  if not text or #text < 1 then return end
  local tag = text:sub(1, 1)
  if tag == "S" then
    deliver(text:sub(2), channel, sender)
    return
  end
  if #text < 3 then return end
  local key = sender .. text:sub(2, 3)
  local piece = text:sub(4)
  local now = GetTime()
  if tag == "F" then
    partial[key] = { parts = { piece }, t = now }
  elseif tag == "M" or tag == "L" then
    local p = partial[key]
    if not p then return end
    table.insert(p.parts, piece)
    p.t = now
    if tag == "L" then
      partial[key] = nil
      deliver(table.concat(p.parts), channel, sender)
    end
  end
end)

C:Listen("LOGIN", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(C.PREFIX)
  end
  lastRefill = GetTime()
  ticker = C_Timer.NewTicker(0.5, function()
    pump()
    local now = GetTime()
    for k, p in pairs(partial) do
      if now - p.t > STALE_PARTS then partial[k] = nil end
    end
  end)
end)
