-- Pure: the !crewswap admin chat command parser, the config file format and status text.
local M = {}

M.PREFIX = '!crewswap'
-- Home & Harbor settings: word choices, the first one is the default. They parse, persist and
-- show in both modes, but only take effect while the DLC is enabled.
M.DLC_KEYS = { 'owncharacters', 'dwellerwallet', 'claimedbots', 'finalecheck' }
M.CHOICES = {
  owncharacters = { 'refuse', 'allow' },       -- a player's own home body / offline bot -> dweller
  dwellerwallet = { 'bank', 'mover', 'refuse' }, -- the money of a bot that becomes a dweller
  claimedbots = { 'allow', 'claimant' },        -- who may send a claimed bot to the outpost
  finalecheck = { 'warn', 'block' },            -- a failed integrity check before the DLC finale
}

M.DEFAULTS = { pool = 'shared', protect = true, offlinebots = true,
  owncharacters = 'refuse', dwellerwallet = 'bank', claimedbots = 'allow', finalecheck = 'warn' }

local USAGE = {
  pool = 'Usage: !crewswap pool shared|own',
  protect = 'Usage: !crewswap protect on|off',
  offlinebots = 'Usage: !crewswap offlinebots on|off',
  owner = 'Usage: !crewswap owner "<character>" "<player>"',
}
local general = { 'status', 'pool shared|own', 'protect on|off', 'offlinebots on|off' }
for _, k in ipairs(M.DLC_KEYS) do
  local opts = table.concat(M.CHOICES[k], '|')
  USAGE[k] = 'Usage: !crewswap ' .. k .. ' ' .. opts
  general[#general + 1] = k .. ' ' .. opts
end
general[#general + 1] = 'owner "<character>" "<player>"'
general[#general + 1] = 'check'
USAGE.general = 'Usage: !crewswap ' .. table.concat(general, ' | ')

local function isChoice(key, v)
  for _, c in ipairs(M.CHOICES[key]) do if c == v then return true end end
  return false
end

local function err(kind) return { op = 'error', text = '[CrewSwap] ' .. USAGE[kind] } end

-- Split on whitespace; "double quoted" parts keep their spaces. nil when a quote never closes.
local function tokens(s)
  local out, i, n = {}, 1, #s
  while i <= n do
    local c = s:sub(i, i)
    if c:match('%s') then
      i = i + 1
    elseif c == '"' then
      local close = s:find('"', i + 1, true)
      if not close then return nil end
      out[#out + 1] = s:sub(i + 1, close - 1)
      i = close + 1
    else
      local j = s:find('[%s"]', i) or n + 1
      out[#out + 1] = s:sub(i, j - 1)
      i = j
    end
  end
  return out
end

function M.parse(text)
  if type(text) ~= 'string' then return nil end
  local s = text:match('^%s*(.-)%s*$')
  if s:sub(1, #M.PREFIX):lower() ~= M.PREFIX then return nil end
  local rest = s:sub(#M.PREFIX + 1)
  if rest ~= '' and not rest:match('^%s') then return nil end   -- !crewswapper is not ours
  local tk = tokens(rest)
  if tk == nil then return err('general') end
  local op = (tk[1] or 'status'):lower()
  if op == 'status' and #tk <= 1 then return { op = 'status' } end
  if op == 'check' and #tk == 1 then return { op = 'check' } end
  if op == 'pool' then
    local v = tk[2] and tk[2]:lower()
    if #tk == 2 and (v == 'shared' or v == 'own') then return { op = 'pool', value = v } end
    return err('pool')
  end
  if op == 'protect' then
    local v = tk[2] and tk[2]:lower()
    if #tk == 2 and (v == 'on' or v == 'off') then return { op = 'protect', value = v == 'on' } end
    return err('protect')
  end
  if op == 'offlinebots' then
    local v = tk[2] and tk[2]:lower()
    if #tk == 2 and (v == 'on' or v == 'off') then return { op = 'offlinebots', value = v == 'on' } end
    return err('offlinebots')
  end
  if M.CHOICES[op] then
    local v = tk[2] and tk[2]:lower()
    if #tk == 2 and isChoice(op, v) then return { op = op, value = v } end
    return err(op)
  end
  if op == 'owner' then
    if #tk == 3 then return { op = 'owner', character = tk[2], player = tk[3] } end
    return err('owner')
  end
  return err('general')
end

local function onoff(b) return b and 'on' or 'off' end

-- A missing or unknown word reads as the default.
function M.choice(t, key)
  local v = t and t[key]
  if type(v) == 'string' and isChoice(key, v) then return v end
  return M.DEFAULTS[key]
end

function M.configEncode(t)
  local pool = (t and t.pool == 'own') and 'own' or 'shared'
  local protect = not (t and t.protect == false)
  local offlinebots = not (t and t.offlinebots == false)
  local out = 'pool=' .. pool .. '\nprotect=' .. onoff(protect) .. '\nofflinebots=' .. onoff(offlinebots) .. '\n'
  for _, k in ipairs(M.DLC_KEYS) do out = out .. k .. '=' .. M.choice(t, k) .. '\n' end
  return out
end

-- A full copy of the defaults.
function M.defaults()
  local t = {}
  for k, v in pairs(M.DEFAULTS) do t[k] = v end
  return t
end

-- A key missing from the file keeps its default: a config.txt from before offlinebots existed
-- has only pool/protect, and reads as offline bots on; one from before the
-- Home & Harbor settings reads as their defaults.
function M.configDecode(s)
  local t = M.defaults()
  if type(s) ~= 'string' then return t end
  for line in s:gmatch('[^\r\n]+') do
    local k, v = line:match('^%s*(%a+)%s*=%s*(%a+)%s*$')
    if k == 'pool' and (v == 'shared' or v == 'own') then t.pool = v end
    if k == 'protect' and (v == 'on' or v == 'off') then t.protect = v == 'on' end
    if k == 'offlinebots' and (v == 'on' or v == 'off') then t.offlinebots = v == 'on' end
    if k and M.CHOICES[k] and isChoice(k, v) then t[k] = v end
  end
  return t
end

M.FAIL_NOTICE = '[CrewSwap] CrewSwap is off until an admin restarts the server (see the server console).'

-- How each Home & Harbor setting reads in the status line.
M.DLC_STATUS = {
  owncharacters = { label = "Players' own characters to the outpost",
    refuse = 'refused', allow = 'allowed when nobody is playing them' },
  dwellerwallet = { label = "An outpost dweller's wallet",
    bank = 'goes to the bank', mover = 'goes to the player who moved them', refuse = 'must be empty first' },
  claimedbots = { label = 'Claimed bots to the outpost',
    allow = 'any manager (the claimant is told)', claimant = 'only the claimant or an admin' },
  finalecheck = { label = 'Integrity check before the finale',
    warn = 'warns admins', block = 'blocks the save and reloads' },
}

-- info (optional): { active = bool, failReason = string (the mod switched itself off),
--   dlc = true when Home & Harbor is enabled (adds its settings) }
function M.statusText(t, info)
  if info and info.failReason then
    return '[CrewSwap] CrewSwap is off: ' .. tostring(info.failReason)
      .. '. Fix it and restart the server; !crewswap check cannot turn it back on.'
  end
  local state = (info and info.active == false) and 'inactive right now' or 'active'
  local s = string.format('[CrewSwap] CrewSwap is %s. Crew pool: %s. Home protection: %s. Offline players: %s.',
    state, t.pool, onoff(t.protect), t.offlinebots == false and 'not spawned' or 'AI bots')
  if info and info.dlc then
    s = s .. ' Home & Harbor:'
    for _, k in ipairs(M.DLC_KEYS) do
      local d = M.DLC_STATUS[k]
      s = s .. ' ' .. d.label .. ': ' .. d[M.choice(t, k)] .. '.'
    end
  end
  return s
end

-- Case-insensitive name lookup: exact match first, then a unique prefix.
-- → item | nil, 'none' | 'ambiguous'
function M.findByName(list, name)
  local want = tostring(name):lower()
  local function pick(match)
    local hit, n = nil, 0
    for _, it in ipairs(list) do
      if match(tostring(it.name):lower()) then hit, n = it, n + 1 end
    end
    if n == 1 then return hit end
    if n > 1 then return nil, 'ambiguous' end
  end
  local r, why = pick(function(nm) return nm == want end)
  if r or why then return r, why end
  r, why = pick(function(nm) return nm:sub(1, #want) == want end)
  if r or why then return r, why end
  return nil, 'none'
end

return M
