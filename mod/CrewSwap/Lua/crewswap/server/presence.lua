-- Joining, leaving and round-start placement. The pure rules live in core/placement.
-- Disconnect: the Hook.Add event client.disconnected is a PREFIX on DisconnectClient,
-- so client.Character is still set; releasing there makes DisconnectClient skip
-- ClientDisconnected=true and the body reverts to AI). Join: a reliable "this client finished
-- joining" signal.
if not SERVER then return end
local P = require('crewswap.server.patch')
local G = require('crewswap.server.game')
local SW = require('crewswap.server.switch')
local OB = require('crewswap.server.offline')
local placement = require('crewswap.core.placement')
local rules = require('crewswap.core.rules')

local Pr = {}

Pr.JOIN_WINDOW = 180   -- seconds to wait for a joiner to be in game and synced

local pending = {}     -- [accountKey] = { client =, since =, tries = }

local function log(s) print('[CrewSwap] presence: ' .. s) end

local function safe(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then log(name .. ' error: ' .. tostring(err)) end
  end
end

local function playerFor(client)
  local key = G.accountKey(client)
  local home = G.homeBodyOf(client)
  return { key = key, homeId = home and home.ID or nil, last = placement.lastPlayed(CS.reg.chars, key) }
end

local function move(client, targetId, why)
  local target = targetId and Entity.FindEntityByID(targetId)
  if target == nil then return false end
  if not SW.switch(client, target) then return false end
  log(why .. ': ' .. tostring(client.Name) .. ' -> ' .. tostring(target.Name))
  return true
end

-- A lockdown can come after players switched; the save still needs the vanilla shape (roundend.lua).
local function engaged() return CS.active == true or CS.lockdown == true end

local function recordLast(client)
  local ch = client.Character
  if ch == nil or ch.Info == nil then return end
  local rec = CS.reg:record(CS.sidOfInfo(ch.Info))
  rec.last = G.accountKey(client)
  rec.lastAt = os.time()
end

-- ---------- leaving ----------

Hook.Add('client.disconnected', 'crewswap.presence.leave', safe('leave', function(client)
  pending[G.accountKey(client)] = nil
  if not CS.active then return end
  local okT, errT = pcall(OB.trackLeaver, client)   -- the wallet stash (offline.lua) needs the body
  if not okT then log('track error: ' .. tostring(errT)) end
  if client.Character == nil then return end
  recordLast(client)
  SW.release(client)
  log(tostring(client.Name) .. ' left; body handed back to the AI')
end))

-- ---------- joining ----------

-- GameServer.OnInitializationComplete(NetworkConnection, string clientName) (GameServer.cs:302).
P.patch('crewswap.join', 'Barotrauma.Networking.GameServer', 'OnInitializationComplete',
  { 'Barotrauma.Networking.NetworkConnection', 'System.String' },
  safe('join', function(instance, p)
    if not engaged() then return end
    local conn = p['connection']
    for _, c in ipairs(G.list(instance.ConnectedClients)) do
      if c.Connection == conn then
        pending[G.accountKey(c)] = { client = c, since = G.now(), tries = 0 }
      end
    end
  end), Hook.HookMethodType.After)

local function livingHome(c)
  local h = G.homeBodyOf(c)
  if h ~= nil and not h.IsDead and not h.Removed then return h end
  return nil
end

-- The owner takes their home back from whoever is driving it. Not from a player in
-- a conversation or an active traitor (that would break the dialogue or the mission): the owner
-- waits and the poll retries. → true when the home is now undriven.
local function evict(owner, home)
  local driver = G.controllerOf(home)
  if driver == nil then return true end
  if driver == owner then return false end
  local dch = driver.Character
  if (dch ~= nil and dch.ActiveConversation ~= nil) or SW.isTraitor(driver) then return false end
  SW.release(driver)
  if driver.Character ~= nil then return false end
  local dhome = livingHome(driver)
  local dview = dhome and G.view(dhome)
  if dview ~= nil and rules.isFree(dview, G.toggles(), G.accountKey(driver)) then SW.switch(driver, dhome) end
  local msg = '[CrewSwap] ' .. tostring(owner.Name) .. ' is back and has taken their character back.'
  if driver.Character == nil then
    -- their own home is not Free (unconscious, driven, dead): say so, or they just find themselves spectating
    msg = msg .. ' You have no character now: pick a Free crew member from the crew list.'
  end
  G.tell(driver, msg)
  log(tostring(owner.Name) .. ' took ' .. tostring(home.Name) .. ' back from ' .. tostring(driver.Name))
  return true
end

-- One attempt to put a rejoiner in a body. → true when done (drop the entry), false to retry.
-- Retry while a living home exists, or vanilla leaves them with no body all round
-- (it never respawns a player whose home lives, server RespawnManager.cs:30-35).
local function tryRejoin(c, first)
  if not first and c.Character ~= nil then return true end   -- a body some other way
  if not CS.active then
    -- In a lockdown: a plain home return only, raw like CS.restoreAll step (2), so no
    -- registry write or adoption happens; and only into an undriven home.
    if c.Character ~= nil then return true end
    local h = livingHome(c)
    if h == nil then return true end
    if G.controllerOf(h) ~= nil then return false end
    Game.Server:SetClientCharacter(c, h)
    log('rejoin (locked down): ' .. tostring(c.Name) .. ' -> ' .. tostring(h.Name))
    return true
  end
  local id, evictKey = placement.rejoinTarget(playerFor(c), G.crewViews(), G.toggles())
  if id ~= nil then
    local target = Entity.FindEntityByID(id)
    if target ~= nil and (evictKey == nil or evict(c, target)) and move(c, id, 'rejoin') then return true end
  end
  return livingHome(c) == nil or c.Character ~= nil
end

local nextPoll = 0
Hook.Add('think', 'crewswap.presence.join', safe('joinpoll', function()
  if next(pending) == nil then return end
  local now = G.now()
  if now < nextPoll then return end
  nextPoll = now + 0.5
  for key, e in pairs(pending) do
    local c = e.client
    if not engaged() or now - e.since > Pr.JOIN_WINDOW then
      pending[key] = nil
    elseif c.InGame and not c.NeedsMidRoundSync and not CS.roundEnding then   -- no moves mid-save
      local ok, done = pcall(tryRejoin, c, e.tries == 0)
      e.tries = e.tries + 1
      if not ok then log('rejoin error for ' .. tostring(c.Name) .. ': ' .. tostring(done)) end
      if not ok or done then pending[key] = nil end
    end
  end
end))

-- ---------- round start ----------

Hook.Add('roundStart', 'crewswap.presence.rs', safe('roundStart', function()
  pending = {}   -- everyone present is placed below
  -- Offline owners' bots first, so protect-off placement already sees them. Before
  -- the CS.active gate: its stale-flag clean-up runs whenever the campaign is ours (campaignOk).
  local okOb, errOb = pcall(OB.roundStart)
  if not okOb then log('offline bots error: ' .. tostring(errOb)) end
  if not CS.active then return end
  local players, byKey = {}, {}
  for _, c in ipairs(G.clients()) do
    if c.Character ~= nil then
      local p = playerFor(c)
      players[#players + 1] = p
      byKey[p.key] = c
    end
  end
  for _, m in ipairs(placement.roundStart(players, G.crewViews(), G.toggles())) do
    move(byKey[m.key], m.targetId, 'round start')
  end
end))

local ST = require('crewswap.server.selftest')
ST.add('join-patch-resolves', function()
  if P.errors['crewswap.join'] ~= nil then return false, P.errors['crewswap.join'] end
  return true
end)

return Pr
