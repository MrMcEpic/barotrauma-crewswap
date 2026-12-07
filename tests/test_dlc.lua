-- core/dweller.lua (pure decision) and server/dlc.lua (the Home & Harbor guard) against fakes.
local dweller = require('crewswap.core.dweller')
local registry = require('crewswap.core.registry')
local F = require('fakes')

local DEF = { owncharacters = 'refuse', dwellerwallet = 'bank', claimedbots = 'allow' }
local function set(o)
  local s = {}
  for k, v in pairs(DEF) do s[k] = v end
  for k, v in pairs(o or {}) do s[k] = v end
  return s
end
-- A living crew bot nobody plays, empty wallet, unclaimed, CrewSwap active.
local function facts(o)
  local f = { alive = true, driven = false, crew = true, hasCcd = false, absent = false, ownerOnline = false,
              active = true, wallet = 0 }
  for k, v in pairs(o or {}) do f[k] = v end
  return f
end

-- ---------- fake world for server/dlc.lua ----------

local W

local function wallet(n)
  local w = { Balance = n, given = 0 }
  function w:Deduct(a) self.Balance = self.Balance - a end
  function w:Give(a) self.Balance = self.Balance + a; self.given = self.given + a end
  return w
end

local nextId = 0
local function body(o)
  nextId = nextId + 1
  local ch = { ID = nextId, Name = 'Bot' .. nextId, IsHuman = true, IsDead = false, Removed = false,
               IsRemotePlayer = false, TeamID = 1, Info = { ID = 7000 + nextId }, Wallet = wallet(0),
               types = { ['Barotrauma.Character'] = true } }
  for k, v in pairs(o or {}) do ch[k] = v end
  Character.CharacterList[#Character.CharacterList + 1] = ch
  return ch
end

local function client(name, admin)
  local c = { Name = name, AccountId = { StringRepresentation = 'acct:' .. name }, Character = nil, CharacterInfo = nil }
  function c:HasPermission() return admin == true end
  Client.ClientList[#Client.ClientList + 1] = c
  return c
end

local function world(dlcOn, o)
  o = o or {}
  for _, m in ipairs({ 'game', 'patch', 'selftest', 'dlc' }) do package.loaded['crewswap.server.' .. m] = nil end
  W = { hooks = {}, patches = {}, hookPatches = {}, chat = {}, told = {}, log = {}, roster = {}, ccd = {},
        discarded = {}, crewSet = {} }
  _G.SERVER = true
  _G.CharacterTeamType = { Team1 = 1, FriendlyNPC = 3 }
  _G.ChatMessageType = { Server = 3 }
  _G.ClientPermissions = { ManageSettings = 8 }
  _G.Timer = nil
  _G.Hook = {
    Add = function(ev, id, fn) W.hooks[ev .. '/' .. id] = fn end,
    Patch = function(id, class, method, a, b, c)
      local types, fn, when = a, b, c
      if type(a) == 'function' then types, fn, when = nil, a, b end
      if o.patchFails and o.patchFails[id] then error('cannot resolve ' .. class) end
      W.hookPatches[id] = { class = class, method = method, types = types, fn = fn, when = when }
    end,
    HookMethodType = { Before = 'B', After = 'A' },
  }
  _G.LuaUserData = {
    IsTargetType = function(x, ty) return type(x) == 'table' and x.types ~= nil and x.types[ty] == true end,
    CreateStatic = function(name)
      if name == 'Barotrauma.GameSession' then
        return { GetSessionCrewCharacters = function()
          return { Contains = function(_, ch) return W.crewSet[ch] == true end }
        end }
      end
      return { TotalTime = 0 }
    end,
    CreateEnumTable = function() return { Both = 3, None = 0, MidRound = 1, BetweenRounds = 2, Permadeath = 3 } end,
    RegisterType = function(name) return { name = name } end,
    HasMember = function() return true end,
  }
  _G.Client = { ClientList = {} }
  _G.Character = { CharacterList = {} }
  _G.Identifier = function(s) return { id = s } end
  _G.CharacterInfo = function(species, name) return { fresh = true, Name = name, ID = -1 } end
  local campaign = { types = { ['Barotrauma.MultiPlayerCampaign'] = true }, Bank = wallet(1000) }
  campaign.CrewManager = { GetCharacterInfos = function() return W.roster end }
  function campaign:GetCharacterData(info)
    for _, cd in ipairs(W.ccd) do if cd.CharacterInfo == info then return cd end end
  end
  function campaign:DiscardClientCharacterData(c)
    for i = #W.ccd, 1, -1 do
      if W.ccd[i]:MatchesClient(c) then
        W.ccd[i].CharacterInfo.Discarded = true
        W.ccd[i].walletAtDiscard = W.ccd[i].WalletData
        W.discarded[#W.discarded + 1] = table.remove(W.ccd, i)
      end
    end
  end
  W.campaign = campaign
  _G.Game = {
    GameSession = {},
    ServerSettings = { RespawnMode = 1 },
    SendMessage = function(text) W.chat[#W.chat + 1] = text end,
    SendDirectChatMessage = function(_, text, _, _, c) W.told[#W.told + 1] = { c = c, text = text } end,
  }
  setmetatable(Game.GameSession, { __index = function(_, k) if k == 'Campaign' then return W.campaign end end })
  local reg = registry.new()
  _G.CS = { active = true, campaignOk = true, reg = reg, absent = {}, legit = {}, config = { toggles = set(o.toggles) } }
  CS.config.toggles.pool = o.pool or 'shared'
  function CS.fail(r) W.failed = r end
  function CS.noteLegit(kind, id) CS.legit[#CS.legit + 1] = kind .. ':' .. tostring(id) end
  function CS.runCheck(label, quiet) W.checks = (W.checks or 0) + 1; W.checkQuiet = quiet; return W.checkOk ~= false end
  F.dlc(dlcOn)
  local realPrint = print
  print = function(s) W.log[#W.log + 1] = s end
  local ok, D = pcall(require, 'crewswap.server.dlc')
  print = realPrint
  assert(ok, D)
  local P = require('crewswap.server.patch')
  return D, P
end

local function quiet(fn, ...)
  local realPrint = print
  print = function(s) W.log[#W.log + 1] = s end
  local r = table.pack(pcall(fn, ...))
  print = realPrint
  assert(r[1], r[2])
  return table.unpack(r, 2, r.n)
end

local function bot(o)
  local ch = body(o)
  W.roster[#W.roster + 1] = ch.Info
  W.crewSet[ch] = true
  return ch
end

-- A player's own character: in W.ccd, owned by `owner` (a client or an account name).
local function home(ownerName, o)
  local ch = body(o)
  local cd = { Name = ownerName, CharacterInfo = ch.Info, acct = 'acct:' .. ownerName, WalletData = { saved = 40 } }
  function cd:MatchesClient(c) return c.AccountId.StringRepresentation == self.acct end
  W.ccd[#W.ccd + 1] = cd
  W.crewSet[ch] = true
  return ch, cd
end

local function move(ch)
  local p = { character = ch }
  local r = quiet(W.hookPatches['crewswap.dlc.tooutpost'].fn, nil, p)
  return p.PreventExecution == true, r
end

local function convert(ch)
  local p = { character = ch, partOfBulkConversion = false }
  local r = quiet(W.hookPatches['crewswap.dlc.convert'].fn, nil, p)
  return p.PreventExecution == true, r
end

-- The DLC UI handler: PluginData.ServerRead from `c`, which calls MoveCrewMemberToDweller.
local function viaClient(c, ch)
  quiet(W.hookPatches['crewswap.dlc.requester'].fn, nil, { connectedClient = c })
  local prevented = move(ch)
  quiet(W.hookPatches['crewswap.dlc.requester.post'].fn, nil, {})
  return prevented
end

local function chatHas(s)
  for _, l in ipairs(W.chat) do if l:find(s, 1, true) then return true end end
  return false
end

return {
  -- ---------- the pure decision ----------
  ['dweller: a plain living crew bot may go; a non-crew NPC is left to vanilla'] = function(t)
    local d = dweller.decide(facts(), set(), 'move')
    t.eq(d.ok, true); t.eq(d.dropCcd, false); t.eq(d.wallet, nil); t.eq(d.notifyClaimant, nil); t.eq(d.ignore, nil)
    local n = dweller.decide(facts({ crew = false }), set(), 'convert')
    t.eq(n.ok, true); t.eq(n.ignore, true)
  end,
  ['dweller: dead and driven bodies are always refused'] = function(t)
    for _, s in ipairs({ set(), set({ owncharacters = 'allow' }) }) do
      t.eq(dweller.decide(facts({ alive = false }), s, 'move').reason, 'dead')
      t.eq(dweller.decide(facts({ driven = true }), s, 'move').reason, 'driven')
      t.eq(dweller.decide(facts({ driven = true, hasCcd = true, ownerOnline = true }), s, 'move').reason, 'driven')
      t.eq(dweller.decide(facts({ alive = false, hasCcd = true, ownerOnline = true }), s, 'move').reason, 'dead')
      -- a body someone plays is refused even when it is not crew (cheat, convert's generic branch)
      t.eq(dweller.decide(facts({ driven = true, crew = false }), s, 'convert').reason, 'driven')
    end
    -- a dead NPC that is not crew stays vanilla's business
    t.eq(dweller.decide(facts({ alive = false, crew = false }), set(), 'convert').ignore, true)
  end,
  ['dweller: owncharacters=refuse keeps homes and offline bots in the crew'] = function(t)
    t.eq(dweller.decide(facts({ hasCcd = true, ownerOnline = true }), set(), 'move').reason, 'player')
    t.eq(dweller.decide(facts({ absent = true, hasCcd = true }), set(), 'move').reason, 'player')
    t.eq(dweller.decide(facts({ absent = true, crew = false }), set(), 'convert').reason, 'player')
  end,
  ['dweller: owncharacters=allow drops the campaign data, only while active and the owner is online'] = function(t)
    local s = set({ owncharacters = 'allow' })
    local d = dweller.decide(facts({ hasCcd = true, ownerOnline = true }), s, 'move')
    t.eq(d.ok, true); t.eq(d.dropCcd, true)
    t.eq(dweller.decide(facts({ hasCcd = true, ownerOnline = true, active = false }), s, 'move').reason, 'locked')
    t.eq(dweller.decide(facts({ hasCcd = true, absent = true }), s, 'move').reason, 'owneroffline')
    -- ConvertNPCToDweller: only its crew branch (which calls MoveCrewMemberToDweller) may take one
    t.eq(dweller.decide(facts({ hasCcd = true, ownerOnline = true, inCrewSet = false }), s, 'convert').reason, 'player')
    t.eq(dweller.decide(facts({ hasCcd = true, ownerOnline = true, inCrewSet = true }), s, 'convert').ok, true)
  end,
  ['dweller: dwellerwallet bank, mover (with its fallback) and refuse'] = function(t)
    local rich = { wallet = 120, requester = 'acct:B', requesterHasWallet = true }
    t.eq(dweller.decide(facts(rich), set(), 'move').wallet, 'bank')
    t.eq(dweller.decide(facts(rich), set({ dwellerwallet = 'mover' }), 'move').wallet, 'mover')
    t.eq(dweller.decide(facts({ wallet = 120 }), set({ dwellerwallet = 'mover' }), 'move').wallet, 'bank', 'unknown requester')
    t.eq(dweller.decide(facts({ wallet = 120, requester = 'acct:B', requesterHasWallet = false }),
      set({ dwellerwallet = 'mover' }), 'move').wallet, 'bank', 'requester without a character')
    t.eq(dweller.decide(facts(rich), set({ dwellerwallet = 'refuse' }), 'move').reason, 'wallet')
    t.eq(dweller.decide(facts({ wallet = 0 }), set({ dwellerwallet = 'refuse' }), 'move').ok, true)
  end,
  ['dweller: claimedbots allow (notice) and claimant (refused for others, admins and unknown pass)'] = function(t)
    local d = dweller.decide(facts({ claimant = 'acct:A', requester = 'acct:B' }), set(), 'move')
    t.eq(d.ok, true); t.eq(d.notifyClaimant, true)
    local own = dweller.decide(facts({ claimant = 'acct:A', requester = 'acct:A' }), set({ claimedbots = 'claimant' }), 'move')
    t.eq(own.ok, true); t.eq(own.notifyClaimant, nil)
    local s = set({ claimedbots = 'claimant' })
    t.eq(dweller.decide(facts({ claimant = 'acct:A', requester = 'acct:B' }), s, 'move').reason, 'claimed')
    local adm = dweller.decide(facts({ claimant = 'acct:A', requester = 'acct:B', requesterAdmin = true }), s, 'move')
    t.eq(adm.ok, true); t.eq(adm.notifyClaimant, true)
    local unk = dweller.decide(facts({ claimant = 'acct:A' }), s, 'move')
    t.eq(unk.ok, true); t.eq(unk.notifyClaimant, true)
  end,
  ['dweller: chat lines name the character and the player'] = function(t)
    t.eq(dweller.refusal('player', { name = 'Kim', owner = 'Ann' }), "[CrewSwap] Kim is Ann's own character and stays in the crew.")
    t.ok(dweller.refusal('driven', { name = 'Kim', driver = 'Bob' }):find('Bob is playing them', 1, true))
    t.ok(dweller.refusal('owneroffline', { name = 'Kim', owner = 'Ann' }):find('while Ann is offline', 1, true))
    t.ok(dweller.refusal('claimed', { name = 'Kim', claimant = 'Ann' }):find('only Ann or an admin', 1, true))
    t.ok(dweller.refusal('wallet', { name = 'Kim', amount = 50 }):find('50 mk', 1, true))
    t.ok(dweller.refusal('dead', { name = 'Kim' }):find('dead', 1, true))
    t.ok(dweller.walletNote('bank', { name = 'Kim', amount = 50 }):find('campaign bank', 1, true))
    t.ok(dweller.walletNote('mover', { name = 'Kim', amount = 50, mover = 'Bob', moverChar = 'Rex' }):find("Bob's character Rex", 1, true))
    t.ok(dweller.claimNote({ name = 'Kim', claimant = 'Ann', mover = 'Bob' }):find('claimed by Ann, was sent to the outpost by Bob', 1, true))
    t.ok(dweller.dropNote({ name = 'Kim', owner = 'Ann' }):find('Ann gets a new character', 1, true))
  end,

  -- ---------- the module ----------
  ['dlc: without Home & Harbor nothing is patched or hooked and the self-test skips'] = function(t)
    local D, P = world(false)
    t.eq(next(W.hookPatches), nil)
    for k in pairs(W.hooks) do t.ok(not k:find('dlc', 1, true), 'hook ' .. k) end
    t.eq(P.targets['crewswap.dlc.tooutpost'], nil); t.eq(P.ok, 0)
    local ST = require('crewswap.server.selftest')
    local r = ST.checks['dlc-dweller-guard']()
    t.eq(r, 'skip')
    t.eq(W.failed, nil)
  end,
  ['dlc: with Home & Harbor exactly the two guard patches go through P.patch, typed'] = function(t)
    local D, P = world(true)
    local ids = {}
    for id in pairs(P.targets) do ids[#ids + 1] = id end
    table.sort(ids)
    t.eq(table.concat(ids, ','), 'crewswap.dlc.convert,crewswap.dlc.tooutpost')
    t.eq(P.ok, 2); t.eq(W.failed, nil)
    local m = W.hookPatches['crewswap.dlc.tooutpost']
    t.eq(m.class, 'HomeAndHarbor.OutpostDwellerManager'); t.eq(m.method, 'MoveCrewMemberToDweller'); t.eq(m.when, 'B')
    t.eq(table.concat(m.types, ','), 'Barotrauma.Character')
    local c = W.hookPatches['crewswap.dlc.convert']
    t.eq(c.method, 'ConvertNPCToDweller'); t.eq(table.concat(c.types, ','), 'Barotrauma.Character,System.Boolean')
    local rq = W.hookPatches['crewswap.dlc.requester']
    t.eq(rq.class, 'Barotrauma.PluginData'); t.eq(rq.method, 'ServerRead'); t.eq(rq.types, nil); t.eq(rq.when, 'B')
    t.eq(W.hookPatches['crewswap.dlc.requester.post'].when, 'A')
    local fi = W.hookPatches['crewswap.dlc.finale']
    t.eq(fi.class, 'HomeAndHarbor.DlcEndingManager'); t.eq(fi.method, 'TriggerEndingSlideshow')
    t.eq(table.concat(fi.types, ','), 'Barotrauma.Identifier')
    t.eq(D.requesterHook, 'ok'); t.eq(D.finaleHook, 'ok')
    t.eq(require('crewswap.server.selftest').checks['dlc-dweller-guard'](), true)
  end,
  ['dlc: the optional hooks failing only log; the guard still installs'] = function(t)
    local D, P = world(true, { patchFails = { ['crewswap.dlc.requester'] = true, ['crewswap.dlc.finale'] = true } })
    t.eq(W.failed, nil); t.eq(P.ok, 2)
    t.ok(D.requesterHook ~= 'ok'); t.ok(D.finaleHook ~= 'ok')
    local logged = table.concat(W.log, '\n')
    t.ok(logged:find('requester detection unavailable', 1, true)); t.ok(logged:find('finale hook unavailable', 1, true))
    local s = require('crewswap.server.selftest').checks['dlc-optional-hooks']()
    t.eq(s, 'skip')
    -- the move still works, with the unknown-requester fallbacks
    local b = bot({ Wallet = wallet(30) })
    t.eq((move(b)), false)
    t.eq(W.campaign.Bank.given, 30)
  end,
  ['dlc: a plain bot leaves: leftcrew noted, wallet banked once, state marked dirty'] = function(t)
    world(true)
    local b = bot({ Wallet = wallet(75) })
    local prevented = move(b)
    t.eq(prevented, false)
    t.eq(CS.legit[1], 'leftcrew:' .. b.Info.ID)
    t.eq(b.Wallet.Balance, 0); t.eq(W.campaign.Bank.given, 75)
    t.ok(chatHas("75 mk went to the campaign bank"))
    t.eq(CS.stateDirty, true)
    move(b)   -- the crew branch of ConvertNPCToDweller can reach the prefix twice
    t.eq(W.campaign.Bank.given, 75, 'idempotent')
  end,
  ['dlc: homes, offline bots, driven and dead bodies are refused, also in a lockdown'] = function(t)
    for _, locked in ipairs({ false, true }) do
      world(true)
      CS.active = not locked
      local h = home('Ann')
      local off = home('Bea'); CS.absent[off.Info.ID] = { body = off }
      local driven = bot()
      local driver = client('Cy'); driver.Character = driven
      local dead = bot({ IsDead = true })
      for _, ch in ipairs({ h, off, driven, dead }) do
        t.eq((move(ch)), true, ch.Name .. ' locked ' .. tostring(locked))
        t.eq((convert(ch)), true, 'convert ' .. ch.Name)
      end
      t.eq(#CS.legit, 0); t.eq(#W.discarded, 0)
      t.ok(chatHas("is Ann's own character and stays in the crew"))
      t.ok(chatHas('Cy is playing them')); t.ok(chatHas("they're dead"))
    end
  end,
  ['dlc: a refused conversion returns false; a non-crew NPC is left to vanilla'] = function(t)
    world(true)
    local h = home('Ann')
    local prevented, r = convert(h)
    t.eq(prevented, true); t.eq(r, false)
    local npc = body({ TeamID = 3 })
    local p2, r2 = convert(npc)
    t.eq(p2, false); t.eq(r2, nil)
    t.eq(#CS.legit, 0); t.eq(#W.chat, 0 + 1)   -- only the refusal line for Ann's character
  end,
  ['dlc: a guard error refuses the move'] = function(t)
    world(true)
    local b = bot()
    W.campaign.GetCharacterData = function() error('boom') end
    t.eq((move(b)), true)
    t.ok(table.concat(W.log, '\n'):find('guard error, move refused', 1, true))
    t.eq((convert(b)), true)
  end,
  ['dlc: without a campaign the guard stays out of the way'] = function(t)
    world(true)
    local b = bot()
    W.campaign = nil
    t.eq((move(b)), false); t.eq(#W.chat, 0)
  end,
  ['dlc: owncharacters=allow drops the campaign data of an online owner and gives them a fresh info'] = function(t)
    world(true, { toggles = { owncharacters = 'allow' } })
    local h, cd = home('Ann', { Wallet = wallet(40) })
    local ann = client('Ann')
    local borrowed = bot()
    ann.Character = borrowed; ann.CharacterInfo = borrowed.Info   -- Ann plays a bot; her home is idle
    t.eq((move(h)), false)
    t.eq(#W.discarded, 1); t.eq(W.discarded[1], cd); t.eq(h.Info.Discarded, true)
    t.eq(W.campaign:GetCharacterData(h.Info), nil)
    t.eq(ann.CharacterInfo.fresh, true, 'the next spawn uses a new character, not the bot or the dweller')
    t.eq(W.campaign.Bank.given, 40)
    t.ok(chatHas('Ann gets a new character'))
    t.eq(CS.legit[1], 'leftcrew:' .. h.Info.ID)
    -- vanilla banks a discarded character's saved wallet at SavePlayers when its body is gone
    -- (MoveDiscardedCharacterBalancesToBank): CrewSwap already moved the money, so none is left
    t.eq(cd.walletAtDiscard, nil, 'saved wallet cleared before the discard')
    t.eq(cd.WalletData, nil)
  end,
  ['dlc: owncharacters=allow still refuses an offline owner, a lockdown and the convert generic branch'] = function(t)
    world(true, { toggles = { owncharacters = 'allow' } })
    local off = home('Bea'); CS.absent[off.Info.ID] = { body = off }
    t.eq((move(off)), true); t.ok(chatHas('while Bea is offline'))
    world(true, { toggles = { owncharacters = 'allow' } })
    local h = home('Ann'); client('Ann')
    CS.active = false
    t.eq((move(h)), true); t.ok(chatHas('locked down'))
    world(true, { toggles = { owncharacters = 'allow' } })
    local h2 = home('Ann'); client('Ann')
    W.crewSet[h2] = nil
    t.eq((convert(h2)), true)
    W.crewSet[h2] = true
    t.eq((convert(h2)), false, 'the crew branch goes on to MoveCrewMemberToDweller')
    t.eq(#W.discarded, 0, 'convert itself never drops the data')
  end,
  ['dlc: dwellerwallet=mover pays the requesting client, falls back to the bank when unknown'] = function(t)
    world(true, { toggles = { dwellerwallet = 'mover' } })
    local b = bot({ Wallet = wallet(60) })
    local bob = client('Bob')
    local mine = bot({ Name = 'Rex' }); bob.Character = mine
    t.eq(viaClient(bob, b), false)
    t.eq(mine.Wallet.given, 60); t.eq(W.campaign.Bank.given, 0)
    t.ok(chatHas("Bob's character Rex"))
    t.eq(require('crewswap.server.dlc').requester, nil, 'cleared by the postfix')
    local b2 = bot({ Wallet = wallet(10) })
    move(b2)   -- cheat / event path: nobody asked
    t.eq(W.campaign.Bank.given, 10)
  end,
  ['dlc: a requester left behind by a throwing ServerRead (no postfix) is never reused'] = function(t)
    world(true, { toggles = { dwellerwallet = 'mover' } })
    local D = require('crewswap.server.dlc')
    local bob = client('Bob')
    local mine = bot({ Name = 'Rex' }); bob.Character = mine
    -- one request, one move: the requester is used once
    quiet(W.hookPatches['crewswap.dlc.requester'].fn, nil, { connectedClient = bob })
    local b1 = bot({ Wallet = wallet(5) })
    move(b1)
    t.eq(mine.Wallet.given, 5)
    t.eq(D.requester, nil, 'consumed by the move')
    local b2 = bot({ Wallet = wallet(7) })
    move(b2)   -- later cheat move in the same tick: unknown requester, bank
    t.eq(W.campaign.Bank.given, 7); t.eq(mine.Wallet.given, 5)
    -- ServerRead threw before any move: the next tick forgets the requester
    quiet(W.hookPatches['crewswap.dlc.requester'].fn, nil, { connectedClient = bob })
    W.hooks['think/crewswap.dlc.requester.tick']()
    t.eq(D.requester, nil, 'cleared every tick')
    local b3 = bot({ Wallet = wallet(9) })
    move(b3)
    t.eq(W.campaign.Bank.given, 16); t.eq(mine.Wallet.given, 5)
    -- an event conversion never comes from ServerRead: unknown requester, and it does not consume one
    quiet(W.hookPatches['crewswap.dlc.requester'].fn, nil, { connectedClient = bob })
    world(true, { pool = 'own', toggles = { claimedbots = 'claimant' } })
    D = require('crewswap.server.dlc')
    local ann, cy = client('Ann'), client('Cy')
    local b4 = bot(); CS.reg:bind(b4.Info.ID, 'k'); CS.reg:record('k').owner = 'acct:Ann'
    quiet(W.hookPatches['crewswap.dlc.requester'].fn, nil, { connectedClient = cy })
    t.eq((convert(b4)), false, 'an event conversion counts as requester-unknown')
    t.ok(not chatHas('only Ann or an admin'))
    t.eq(D.requester, cy, 'convert leaves it for the move it leads to')
  end,
  ['dlc: with CrewSwap off (Ironman, not locked down) the guard leaves every move to vanilla'] = function(t)
    world(true, { toggles = { dwellerwallet = 'refuse' } })
    CS.active, CS.lockdown, CS.campaignOk = false, false, false
    local b = bot({ Wallet = wallet(20) })
    local h = home('Ann')
    t.eq((move(b)), false); t.eq(b.Wallet.Balance, 20); t.eq(W.campaign.Bank.given, 0)
    t.eq((convert(h)), false)
    t.eq(#W.chat, 0); t.eq(#CS.legit, 0); t.eq(CS.stateDirty, nil)
    -- a lockdown keeps campaignOk: still guarded
    world(true, { toggles = { dwellerwallet = 'refuse' } })
    CS.active, CS.lockdown = false, true
    local b2 = bot({ Wallet = wallet(20) })
    t.eq((move(b2)), true)
  end,
  ['dlc: a body a client plays is refused even when it is not crew'] = function(t)
    world(true)
    local npc = body({ TeamID = 3 })
    local cy = client('Cy'); cy.Character = npc
    local prevented, r = convert(npc)
    t.eq(prevented, true); t.eq(r, false)
    t.eq((move(npc)), true)
    t.ok(chatHas('Cy is playing them'))
  end,
  ['dlc: dwellerwallet=refuse keeps a bot with money'] = function(t)
    world(true, { toggles = { dwellerwallet = 'refuse' } })
    local b = bot({ Wallet = wallet(5) })
    t.eq((move(b)), true); t.ok(chatHas('5 mk'))
    t.eq(#CS.legit, 0)
  end,
  ['dlc: claimedbots in own pool: notice by default, claimant-only refuses others'] = function(t)
    world(true, { pool = 'own' })
    local ann, bob = client('Ann'), client('Bob')
    local b = bot()
    CS.reg:bind(b.Info.ID, 's1'); CS.reg:record('s1').owner = 'acct:Ann'
    t.eq(viaClient(bob, b), false)
    t.ok(chatHas('claimed by Ann, was sent to the outpost by Bob'))
    world(true, { pool = 'own', toggles = { claimedbots = 'claimant' } })
    ann, bob = client('Ann'), client('Bob')
    local root = client('Root', true)
    local b2, b3, b4 = bot(), bot(), bot()
    for i, x in ipairs({ b2, b3, b4 }) do CS.reg:bind(x.Info.ID, 'c' .. i); CS.reg:record('c' .. i).owner = 'acct:Ann' end
    t.eq(viaClient(bob, b2), true); t.ok(chatHas('only Ann or an admin'))
    t.eq(viaClient(root, b3), false)
    t.eq(viaClient(ann, b4), false)
    -- shared pool: claims don't count
    world(true, { toggles = { claimedbots = 'claimant' } })
    bob = client('Bob')
    local b5 = bot(); CS.reg:bind(b5.Info.ID, 'x'); CS.reg:record('x').owner = 'acct:Ann'
    t.eq(viaClient(bob, b5), false); t.eq(#W.chat, 0)
  end,
  ['dlc: the finale hook marks the finale and warns only admins of a failed check'] = function(t)
    world(true)
    local root, ann = client('Root', true), client('Ann')
    W.checkOk = false
    quiet(W.hookPatches['crewswap.dlc.finale'].fn, nil, {})
    t.eq(CS.finalePending, true); t.eq(W.checkQuiet, true)
    t.eq(#W.told, 1); t.eq(W.told[1].c, root); t.ok(W.told[1].text:find('will still be saved', 1, true))
    t.eq(#W.chat, 0)
    W.hooks['roundStart/crewswap.dlc.finale.rs']()
    t.eq(CS.finalePending, false)
  end,
}
