-- Shared test doubles used across the test files.
local F = {}

-- A free, eligible crew bot. Override any field via `o`.
function F.view(o)
  local v = { id = 1, sid = 's1', alive = true, conscious = true, removed = false,
              crew = true, isAI = true, controller = nil, homeOf = nil, owner = nil, name = 'Bot' }
  for k, x in pairs(o or {}) do v[k] = x end
  return v
end

-- An eligible requester (in game, synced, has a campaign character, no blockers, never switched).
function F.requester(o)
  local r = { key = 'acct:A', inGame = true, synced = true, voluntarySpectator = false,
              traitor = false, inDialogue = false, lastSwitchAt = nil, hasHome = true }
  for k, x in pairs(o or {}) do r[k] = x end
  return r
end

-- A network message double: Write*/Read* for UInt16, String, Boolean and Single, backed by an array
-- of {t=type, v=value}. A read of the wrong type, or past the end, raises.
function F.buffer()
  local b = { data = {}, pos = 0 }
  local function writer(ty) return function(self, v) self.data[#self.data + 1] = { t = ty, v = v } end end
  local function reader(ty)
    return function(self)
      self.pos = self.pos + 1
      local e = self.data[self.pos]
      if e == nil then error('read past end (' .. ty .. ')', 2) end
      if e.t ~= ty then error('read ' .. ty .. ' but next is ' .. e.t, 2) end
      return e.v
    end
  end
  for _, ty in ipairs({ 'UInt16', 'String', 'Boolean', 'Single' }) do
    b['Write' .. ty] = writer(ty)
    b['Read' .. ty] = reader(ty)
  end
  return b
end

-- A CharacterInfo double for the offline-bots code (server/offline.lua).
local nextInfo = 500
function F.info(o)
  nextInfo = nextInfo + 1
  local i = { ID = nextInfo, Name = 'Info' .. nextInfo, Job = { Prefab = 'job' }, TeamID = 0,
              PermanentlyDead = false, Discarded = false, StartItemsGiven = false, CauseOfDeath = nil,
              LastRewardDistribution = nil }
  for k, x in pairs(o or {}) do i[k] = x end
  return i
end

-- A CharacterCampaignData double: the fields and methods the offline-bots code reads. `acct` is
-- the owner's AccountId string; MatchesClient compares it with client.AccountId. calls records
-- the Apply*/SpawnInventoryItems order; itemsThrow makes SpawnInventoryItems raise.
function F.ccd(o)
  local cd = { Name = 'Owner', acct = 'STEAM_A', HasSpawned = false, HasItemData = false,
               ChosenNewBotViaShuttle = false, WalletData = nil, calls = {} }
  for k, x in pairs(o or {}) do cd[k] = x end
  cd.CharacterInfo = cd.CharacterInfo or F.info({ Name = cd.Name })
  cd.AccountId = { StringRepresentation = cd.acct }
  function cd:MatchesClient(c) return c.AccountId ~= nil and c.AccountId.StringRepresentation == self.acct end
  function cd:SpawnInventoryItems(ch, inv)
    self.calls[#self.calls + 1] = 'items'
    if self.itemsThrow then error('item spawn failed') end
  end
  function cd:ApplyHealthData(ch) self.calls[#self.calls + 1] = 'health' end
  function cd:ApplyOrderData(ch) self.calls[#self.calls + 1] = 'orders' end
  function cd:ApplyWalletData(ch) self.calls[#self.calls + 1] = 'wallet' end
  return cd
end

-- Sets the DLC mode the start-up gate decides (server/main.lua) on the global CS, creating CS
-- when a test has none yet. on = Home & Harbor enabled. Returns CS.dlc.
function F.dlc(on)
  _G.CS = _G.CS or {}
  if on then
    CS.dlc = { homeHarbor = true, version = '1.28.1.0', name = 'Home & Harbor Expansion' }
  else
    CS.dlc = { homeHarbor = false }
  end
  return CS.dlc
end

return F
