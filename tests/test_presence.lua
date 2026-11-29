-- server/presence.lua against fake modules: round-start order and the rejoin poll.
local registry = require('crewswap.core.registry')
local F = require('fakes')

local W

local function body(o)
  local ch = { ID = o.id, Name = o.name or ('c' .. o.id), IsDead = false, Removed = false, ActiveConversation = nil,
               Info = { ID = 1000 + o.id } }
  for k, v in pairs(o) do if k ~= 'id' and k ~= 'name' then ch[k] = v end end
  return ch
end

local function client(name)
  return { Name = name, key = 'acct:' .. name, InGame = true, NeedsMidRoundSync = false, Character = nil,
           Connection = { name = name } }
end

local function world()
  for _, m in ipairs({ 'presence', 'patch', 'selftest', 'game', 'switch', 'offline' }) do
    package.loaded['crewswap.server.' .. m] = nil
  end
  W = { hooks = {}, patches = {}, order = {}, told = {}, moves = {}, released = {}, raw = {}, now = 100,
        views = {}, homes = {}, clients = {}, traitors = {} }
  _G.SERVER = true
  _G.Hook = { Add = function(ev, id, fn) W.hooks[ev .. '/' .. id] = fn end,
              Patch = function() end, HookMethodType = { Before = 'B', After = 'A' } }
  _G.Entity = { FindEntityByID = function(id)
    for _, c in pairs(W.bodies or {}) do if c.ID == id then return c end end
  end }
  _G.Game = { Server = {} }
  function Game.Server:SetClientCharacter(c, ch)
    W.raw[#W.raw + 1] = { c = c, ch = ch }
    c.Character = ch
  end
  _G.CS = { active = true, lockdown = false, campaignOk = true, roundEnding = false, reg = registry.new() }
  function CS.sidOfInfo(info)
    local sid = CS.reg:sidOf(info.ID)
    if sid == nil then sid = 'sid' .. info.ID; CS.reg:bind(info.ID, sid); CS.reg:record(sid) end
    return sid
  end
  package.loaded['crewswap.server.patch'] = { errors = {}, patch = function(id, cls, m, types, fn, when)
    W.patches[id] = { fn = fn, when = when }
    return true
  end }
  package.loaded['crewswap.server.selftest'] = { add = function() end }
  package.loaded['crewswap.server.offline'] = {
    roundStart = function() W.order[#W.order + 1] = 'offline:' .. tostring(CS.active) end,
    trackLeaver = function(c) W.tracked = c end,
  }
  package.loaded['crewswap.server.game'] = {
    accountKey = function(c) return c.key end,
    homeBodyOf = function(c) return W.homes[c.key] end,
    crewViews = function() W.order[#W.order + 1] = 'views'; return W.views end,
    toggles = function() return W.toggles or { pool = 'shared', protect = false } end,
    clients = function() return W.clients end,
    list = function(x) return x end,
    now = function() return W.now end,
    tell = function(c, text) W.told[#W.told + 1] = { c = c, text = text } end,
    controllerOf = function(ch) for _, c in ipairs(W.clients) do if c.Character == ch then return c end end end,
    view = function(ch) for _, v in ipairs(W.views) do if v.id == ch.ID then return v end end end,
  }
  package.loaded['crewswap.server.switch'] = {
    switch = function(c, target)
      if W.switchFails then return false end
      W.moves[#W.moves + 1] = { c = c, target = target }
      c.Character = target
      return true
    end,
    release = function(c) W.released[#W.released + 1] = c; c.Character = nil end,
    isTraitor = function(c) return W.traitors[c.key] == true end,
    broadcastState = function() end,
  }
  local realPrint = print; print = function() end
  local ok, Pr = pcall(require, 'crewswap.server.presence')
  print = realPrint
  assert(ok, Pr)
  return Pr
end

local function quiet(fn, ...)
  local realPrint = print; print = function() end
  local ok, err = pcall(fn, ...)
  print = realPrint
  assert(ok, err)
end

local function roundStart() quiet(W.hooks['roundStart/crewswap.presence.rs']) end

-- Ann (home id 10, an AI body) rejoins; Bob (home id 20) is in game.
local function scene()
  local ann, bob = client('Ann'), client('Bob')
  local annHome, bobHome = body{ id = 10, name = 'AnnHome' }, body{ id = 20, name = 'BobHome' }
  W.bodies = { annHome, bobHome }
  W.homes = { ['acct:Ann'] = annHome, ['acct:Bob'] = bobHome }
  W.clients = { ann, bob }
  W.views = { F.view{ id = 10, sid = 'sA', homeOf = 'acct:Ann', name = 'AnnHome' },
              F.view{ id = 20, sid = 'sB', homeOf = 'acct:Bob', name = 'BobHome' } }
  return { ann = ann, bob = bob, annHome = annHome, bobHome = bobHome }
end

-- Bob drives Ann's home (protect off); Bob's own home is idle.
local function borrowed(s)
  s.bob.Character = s.annHome
  W.views[1].controller = 'acct:Bob'
end

local function join(c)
  quiet(W.patches['crewswap.join'].fn, { ConnectedClients = { c } }, { connection = c.Connection })
end

local function poll()
  W.now = W.now + 1
  quiet(W.hooks['think/crewswap.presence.join'])
end

return {
  ['roundStart calls the offline spawner first, before placement'] = function(t)
    world()
    local ann = client('Ann'); ann.Character = body{ id = 1 }
    W.clients = { ann }
    roundStart()
    t.eq(W.order[1], 'offline:true'); t.eq(W.order[2], 'views')
  end,
  ['leaving tracks the body for the wallet stash, then releases it'] = function(t)
    world()
    local ann = client('Ann'); ann.Character = body{ id = 1 }
    quiet(W.hooks['client.disconnected/crewswap.presence.leave'], ann)
    t.eq(W.tracked, ann); t.eq(W.released[1], ann)
  end,
  ['rejoin: an idle home (offline bot / released home) is taken back'] = function(t)
    world(); local s = scene()
    join(s.ann); poll()
    t.eq(s.ann.Character, s.annHome); t.eq(#W.moves, 1)
  end,
  ['rejoin: an unconscious home is taken back too'] = function(t)
    world(); local s = scene()
    W.views[1].conscious = false
    join(s.ann); poll()
    t.eq(s.ann.Character, s.annHome)
  end,
  ['rejoin: a borrower is evicted, sent to their own Free home and told'] = function(t)
    world(); local s = scene(); borrowed(s)
    join(s.ann); poll()
    t.eq(W.released[1], s.bob)
    t.eq(s.bob.Character, s.bobHome, 'Bob is back in his own home')
    t.eq(s.ann.Character, s.annHome)
    t.eq(W.told[1].c, s.bob)
    t.eq(W.told[1].text, '[CrewSwap] Ann is back and has taken their character back.')
  end,
  ['rejoin: an evicted borrower whose home is not Free is left with no character'] = function(t)
    world(); local s = scene(); borrowed(s)
    W.views[2].alive = false
    join(s.ann); poll()
    t.eq(s.bob.Character, nil); t.eq(s.ann.Character, s.annHome)
    t.eq(W.told[1].c, s.bob)
    t.eq(W.told[1].text, '[CrewSwap] Ann is back and has taken their character back.'
      .. ' You have no character now: pick a Free crew member from the crew list.')
  end,
  ['rejoin: a borrower in a conversation or a traitor is not evicted; the owner waits'] = function(t)
    world(); local s = scene(); borrowed(s)
    s.annHome.ActiveConversation = {}
    join(s.ann); poll(); poll()
    t.eq(s.ann.Character, nil); t.eq(s.bob.Character, s.annHome); t.eq(#W.released, 0)
    s.annHome.ActiveConversation = nil
    W.traitors['acct:Bob'] = true
    poll()
    t.eq(s.ann.Character, nil)
    W.traitors['acct:Bob'] = nil
    poll()
    t.eq(s.ann.Character, s.annHome, 'gets it once the blocker is gone')
  end,
  ['rejoin: the poll keeps retrying while a living home exists, until the window ends'] = function(t)
    local Pr = world(); local s = scene()
    W.switchFails = true
    join(s.ann); poll(); poll()
    t.eq(s.ann.Character, nil)
    W.switchFails = false
    poll()
    t.eq(s.ann.Character, s.annHome)
    -- a fresh join that never succeeds is dropped after JOIN_WINDOW
    s.ann.Character = nil
    W.switchFails = true
    join(s.ann)
    W.now = W.now + Pr.JOIN_WINDOW + 1
    poll()
    W.switchFails = false
    poll()
    t.eq(s.ann.Character, nil, 'dropped')
  end,
  ['rejoin: no living home and nowhere to go drops the entry'] = function(t)
    world(); local s = scene()
    s.annHome.IsDead = true; W.views[1].alive = false
    join(s.ann); poll()
    s.annHome.IsDead = false; W.views[1].alive = true
    poll()
    t.eq(s.ann.Character, nil, 'not retried')
  end,
  ['rejoin: a retry stops once the client has a body some other way'] = function(t)
    world(); local s = scene()
    W.switchFails = true
    join(s.ann); poll()
    local other = body{ id = 30 }
    s.ann.Character = other
    W.switchFails = false
    poll()
    t.eq(s.ann.Character, other); t.eq(#W.moves, 0)
  end,
  ['rejoin under lockdown: a raw home return, only into an undriven home'] = function(t)
    world(); local s = scene()
    CS.active, CS.lockdown = false, true
    join(s.ann); poll()
    t.eq(#W.raw, 1); t.eq(W.raw[1].ch, s.annHome); t.eq(#W.moves, 0, 'no SW.switch (no registry write)')
    world(); s = scene(); borrowed(s)
    CS.active, CS.lockdown = false, true
    join(s.ann); poll()
    t.eq(#W.raw, 0); t.eq(#W.released, 0)
  end,
  ['rejoin: nothing at all when the mod is neither active nor locked down'] = function(t)
    world(); local s = scene()
    CS.active = false
    join(s.ann); poll()
    t.eq(#W.raw, 0); t.eq(#W.moves, 0)
  end,
  ['rejoin waits while the round is ending'] = function(t)
    world(); local s = scene()
    CS.roundEnding = true
    join(s.ann); poll()
    t.eq(s.ann.Character, nil)
    CS.roundEnding = false
    poll()
    t.eq(s.ann.Character, s.annHome)
  end,
  ['roundStart calls the offline spawner even when inactive (stale-flag clean-up)'] = function(t)
    world()
    CS.active = false
    roundStart()
    t.eq(W.order[1], 'offline:false'); t.eq(#W.order, 1, 'no placement while inactive')
  end,
}
