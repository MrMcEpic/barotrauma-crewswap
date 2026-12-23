-- server/offline.lua against fake game globals: spawning an offline owner's character as an AI
-- bot, the round-start pass, the unsaved-end clean-up and the save hooks.
local registry = require('crewswap.core.registry')
local F = require('fakes')

local W

local function body(info)
  local ch = { ID = 9000 + info.ID, Info = info, Name = info.Name, TeamID = 0, Removed = false, IsDead = false,
               Inventory = { inv = true }, calls = {} }
  ch.Wallet = { Balance = 0, rd = nil }
  function ch.Wallet:SetRewardDistribution(v) self.rd = v end
  function ch.Wallet:Save() return 'wallet:' .. tostring(self.Balance) end
  function ch:GiveJobItems(pvp, wp)
    self.calls[#self.calls + 1] = 'job'
    if W.jobThrow then error('job items failed') end
  end
  function ch:GiveIdCardTags(wp, net) self.calls[#self.calls + 1] = 'tags:' .. tostring(wp.name) .. ':' .. tostring(net) end
  function ch:LoadTalents() self.calls[#self.calls + 1] = 'talents' end
  function ch:DespawnNow(net, force)
    self.despawnArgs = { net, force }
    self.Removed = true
    W.despawned = W.despawned or {}
    W.despawned[#W.despawned + 1] = self
    for i, c in ipairs(Character.CharacterList) do if c == self then table.remove(Character.CharacterList, i); break end end
  end
  return ch
end

local function client(acct)
  return { Name = acct, AccountId = { StringRepresentation = acct } }
end

local function world(opts)
  opts = opts or {}
  for _, m in ipairs({ 'offline', 'patch', 'selftest', 'game', 'switch' }) do
    package.loaded['crewswap.server.' .. m] = nil
  end
  W = { created = {}, removed = {}, fails = {}, broadcasts = 0, patches = {}, hooks = {}, roster = {},
        wp = { name = 'main', WorldPosition = 'pos-main' }, outpost = {}, st = {} }
  _G.SERVER = true
  _G.CharacterTeamType = { Team1 = 1 }
  _G.SpawnType = { Human = 0 }
  _G.CauseOfDeathType = { Disconnected = 7 }
  _G.Hook = { Add = function(ev, id, fn) W.hooks[ev .. '/' .. id] = fn end,
              Patch = function() end, HookMethodType = { Before = 'B', After = 'A' } }
  _G.LuaUserData = { RegisterType = function(n) return n end, HasMember = function() return true end,
                     IsTargetType = function() return true end }
  _G.Submarine = { MainSub = { name = 'mainsub' } }
  _G.WayPoint = { GetRandom = function(st, job, sub)
    W.wpArgs = W.wpArgs or {}
    W.wpArgs[#W.wpArgs + 1] = { st = st, job = job, sub = sub }
    if job ~= nil and W.noJobWp then return nil end
    return W.wp
  end }
  _G.Level = { Loaded = opts.outpost and { ShouldSpawnCrewInsideOutpost = function(_, team, isInitial)
    W.outpostArgs = { team = team, isInitial = isInitial }
    return true
  end } or nil }
  _G.Character = { CharacterList = {} }
  function Character.Create(info, pos, name, id, remote, ai, ragdoll, initialItems, fromSave)
    W.created[#W.created + 1] = { info = info, pos = pos, name = name, id = id, remote = remote, ai = ai, ragdoll = ragdoll,
      initialItems = initialItems, fromSave = fromSave, teamAtCreate = info.TeamID }
    if W.createThrow then error('create failed') end
    local ch = body(info)
    Character.CharacterList[#Character.CharacterList + 1] = ch
    if W.onCreate then W.onCreate(ch) end
    return ch
  end
  _G.Entity = { Spawner = { AddEntityToRemoveQueue = function(_, ch) ch.Removed = true; W.removed[#W.removed + 1] = ch end } }
  _G.Client = { ClientList = {} }
  _G.Game = { ServerSettings = { MaxPlayers = 8 } }
  local campaign = { characterData = {} }
  campaign.CrewManager = { GetCharacterInfos = function() return W.roster end,
                           GetOutpostSpawnpoints = function(_, ...) W.outpostPointsArgs = select('#', ...); return W.outpost end }
  function campaign:GetCharacterData(info)
    for _, cd in ipairs(self.characterData) do if cd.CharacterInfo == info then return cd end end
  end
  function campaign:GetClientCharacterData(c)
    for _, cd in ipairs(self.characterData) do if cd:MatchesClient(c) then return cd end end
  end
  W.campaign = campaign
  _G.CS = { active = true, campaignOk = true, lockdown = false, reg = registry.new(),
            config = { toggles = { pool = 'shared', protect = true, offlinebots = true } },
            onSavePlayersPre = {}, onSavePlayersPost = {} }
  function CS.fail(r) W.fails[#W.fails + 1] = r; CS.active = false end
  function CS.sidOfInfo(info)
    local sid = CS.reg:sidOf(info.ID)
    if sid == nil then sid = 'sid' .. info.ID; CS.reg:bind(info.ID, sid); CS.reg:record(sid) end
    return sid
  end
  package.loaded['crewswap.server.game'] = {
    campaign = function() return W.noCampaign and nil or campaign end,
    list = function(x) local out = {}; for i, v in ipairs(x or {}) do out[i] = v end; return out end,
    clients = function() return Client.ClientList end,
    toggles = function() return CS.config.toggles end,
    accountKey = function(c) return c.AccountId.StringRepresentation end,
    homeBodyOf = function(c)
      local cd = campaign:GetClientCharacterData(c)
      if cd == nil then return nil end
      for _, ch in ipairs(Character.CharacterList) do if ch.Info == cd.CharacterInfo and not ch.Removed then return ch end end
    end,
  }
  package.loaded['crewswap.server.switch'] = { broadcastState = function() W.broadcasts = W.broadcasts + 1 end }
  package.loaded['crewswap.server.patch'] = { errors = {}, patch = function(id, cls, m, types, fn, when)
    W.patches[id] = { cls = cls, m = m, types = types, fn = fn, when = when }
    return true
  end }
  package.loaded['crewswap.server.selftest'] = { add = function(name, fn) W.st[name] = fn end }
  local realPrint = print; print = function() end
  local ok, OB = pcall(require, 'crewswap.server.offline')
  print = realPrint
  assert(ok, OB)
  return OB, campaign
end

local function addCcd(campaign, o)
  local cd = F.ccd(o)
  campaign.characterData[#campaign.characterData + 1] = cd
  return cd
end

local function quiet(fn, ...)
  local realPrint = print; print = function() end
  local r = { pcall(fn, ...) }
  print = realPrint
  assert(r[1], r[2])
  return (table.unpack or unpack)(r, 2)
end

local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end

return {
  ['spawnOne: Create gets isRemotePlayer=false, hasAi=true, and Team1 before the call'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { Name = 'Ann' })
    local ch = quiet(OB.spawnOne, campaign, cd)
    t.ok(ch ~= nil)
    local c = W.created[1]
    t.eq(c.remote, false); t.eq(c.ai, true); t.eq(c.id, 0); t.eq(c.name, cd.CharacterInfo.Name)
    t.eq(c.teamAtCreate, 1, 'TeamID set before Create')
    t.eq(c.pos, 'pos-main'); t.eq(ch.TeamID, 1)
    t.eq(W.wpArgs[1].st, 0); t.eq(W.wpArgs[1].job, 'job'); t.eq(W.wpArgs[1].sub.name, 'mainsub')
  end,
  ['spawnOne: the spawn point follows ActualJob, not a temporary job override'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { CharacterInfo = F.info({ ActualJob = { Prefab = 'medic' }, Job = { Prefab = 'override' } }) })
    quiet(OB.spawnOne, campaign, cd)
    t.eq(W.wpArgs[1].job, 'medic')
  end,
  ['spawnOne: job items without item data (even with StartItemsGiven), saved items with it'] = function(t)
    local OB, campaign = world()
    local a = addCcd(campaign, { acct = 'A', CharacterInfo = F.info({ StartItemsGiven = true }) })
    local chA = quiet(OB.spawnOne, campaign, a)
    t.ok(has(chA.calls, 'job')); t.ok(not has(a.calls, 'items'))
    local b = addCcd(campaign, { acct = 'B', HasItemData = true })
    local chB = quiet(OB.spawnOne, campaign, b)
    t.ok(not has(chB.calls, 'job')); t.eq(b.calls[2], 'items')
    t.eq(table.concat(b.calls, ','), 'health,items,orders,wallet', 'health before items, as vanilla 1.15 spawns')
    t.eq(a.CharacterInfo.StartItemsGiven, true, 'never written')
    local c = addCcd(campaign, { acct = 'C' })
    quiet(OB.spawnOne, campaign, c)
    -- isLoadedFromSave as GameServer.cs:3158 (HasItemData or StartItemsGiven); ragdoll nil, initial items on
    t.eq(W.created[1].fromSave, true); t.eq(W.created[2].fromSave, true); t.eq(W.created[3].fromSave, false)
    t.eq(W.created[3].ragdoll, nil); t.eq(W.created[3].initialItems, true)
  end,
  ['spawnOne: id tags in mid-round form, talents, salary from LastRewardDistribution'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { CharacterInfo = F.info({ LastRewardDistribution = 40 }) })
    local ch = quiet(OB.spawnOne, campaign, cd)
    t.ok(has(ch.calls, 'tags:main:true')); t.ok(has(ch.calls, 'talents'))
    t.eq(ch.Wallet.rd, 40)
    local cd2 = addCcd(campaign, { acct = 'B' })
    local ch2 = quiet(OB.spawnOne, campaign, cd2)
    t.eq(ch2.Wallet.rd, nil, 'no salary set when the option is empty')
  end,
  ['spawnOne: outpost rounds spawn at an outpost point, tags from both'] = function(t)
    local OB, campaign = world({ outpost = true })
    W.outpost = { { name = 'outpost', WorldPosition = 'pos-outpost' } }
    local cd = addCcd(campaign)
    local ch = quiet(OB.spawnOne, campaign, cd)
    t.eq(W.created[1].pos, 'pos-outpost')
    t.ok(has(ch.calls, 'tags:main:true')); t.ok(has(ch.calls, 'tags:outpost:true'))
    t.eq(W.outpostArgs.team, 1); t.eq(W.outpostArgs.isInitial, true)
    t.eq(W.outpostPointsArgs, 0, 'GetOutpostSpawnpoints takes no team since 1.15.40')
  end,
  ['spawnOne: falls back to any human spawn point; none at all means no spawn'] = function(t)
    local OB, campaign = world()
    W.noJobWp = true
    local cd = addCcd(campaign)
    t.ok(quiet(OB.spawnOne, campaign, cd) ~= nil)
    t.eq(W.wpArgs[2].job, nil)
    W.wp = nil
    local cd2 = addCcd(campaign, { acct = 'B' })
    local ch, why = quiet(OB.spawnOne, campaign, cd2)
    t.eq(ch, nil); t.ok(tostring(why):find('spawn point', 1, true)); t.eq(cd2.HasSpawned, false)
  end,
  ['spawnOne: HasSpawned set last, only on success; a stale cause is cleared'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { CharacterInfo = F.info({ CauseOfDeath = { Type = 1 } }) })
    W.onCreate = function() t.eq(cd.HasSpawned, false, 'not yet at Create') end
    quiet(OB.spawnOne, campaign, cd)
    t.eq(cd.HasSpawned, true); t.eq(cd.CharacterInfo.CauseOfDeath, nil)
    t.ok(CS.absent[cd.CharacterInfo.ID] ~= nil, 'tracked for the wallet stash')
    t.eq(CS.absent[cd.CharacterInfo.ID].cd, cd)
  end,
  ['spawnOne: a throw after Create removes the body and leaves HasSpawned false'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { HasItemData = true, itemsThrow = true })
    local ch, why = quiet(OB.spawnOne, campaign, cd)
    t.eq(ch, nil); t.ok(tostring(why):find('item spawn failed', 1, true))
    t.eq(#W.removed, 1); t.eq(W.removed[1].Info, cd.CharacterInfo)
    t.eq(cd.HasSpawned, false); t.eq(CS.absent[cd.CharacterInfo.ID], nil)
    t.eq(#W.fails, 0)
  end,
  ['spawnOne: the dev force file makes the spawn fail after Create'] = function(t)
    local OB, campaign = world()
    Game.SaveFolder = '/save'
    _G.File = { Exists = function(p) return p == '/save/CrewSwap/force-offline-spawn-fail' end }
    local cd = addCcd(campaign)
    local ch, why = quiet(OB.spawnOne, campaign, cd)
    _G.File = nil
    t.eq(ch, nil); t.ok(tostring(why):find('forced', 1, true)); t.eq(#W.removed, 1); t.eq(cd.HasSpawned, false)
  end,
  ['spawnOne: an info that lands in the roster despawns the body and fails closed'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign)
    W.onCreate = function(ch) W.roster = { ch.Info } end
    local ch = quiet(OB.spawnOne, campaign, cd)
    t.eq(ch, nil); t.eq(#W.removed, 1); t.eq(cd.HasSpawned, false)
    t.eq(#W.fails, 1); t.ok(W.fails[1]:find('in the bot roster', 1, true))
  end,
  ['roundStart: spawns offline owners, skips online ones, broadcasts once'] = function(t)
    local OB, campaign = world()
    local ann = addCcd(campaign, { acct = 'A', Name = 'Ann' })
    local bob = addCcd(campaign, { acct = 'B', Name = 'Bob' })
    Client.ClientList = { client('B') }
    quiet(OB.roundStart)
    t.eq(#W.created, 1); t.eq(W.created[1].info, ann.CharacterInfo)
    t.eq(ann.HasSpawned, true); t.eq(bob.HasSpawned, false)
    t.eq(W.broadcasts, 1)
  end,
  ['roundStart: stops spawning once the roster assertion switched the mod off'] = function(t)
    local OB, campaign = world()
    local a = addCcd(campaign, { acct = 'A' })
    local b = addCcd(campaign, { acct = 'B' })
    W.onCreate = function(ch) W.roster = { ch.Info } end
    quiet(OB.roundStart)
    t.eq(#W.created, 1); t.eq(#W.fails, 1); t.eq(a.HasSpawned or b.HasSpawned, false)
  end,
  ['roundStart: per-CCD errors are swallowed, the rest still spawn, no CS.fail'] = function(t)
    local OB, campaign = world()
    addCcd(campaign, { acct = 'A', HasItemData = true, itemsThrow = true })
    local bob = addCcd(campaign, { acct = 'B' })
    quiet(OB.roundStart)
    t.eq(bob.HasSpawned, true); t.eq(#W.fails, 0); t.eq(W.broadcasts, 1)
    W.createThrow = true
    local cy = addCcd(campaign, { acct = 'C' })
    quiet(OB.roundStart)
    t.eq(cy.HasSpawned, false); t.eq(#W.fails, 0)
  end,
  ['roundStart: toggle off or lockdown spawns nobody but clears stale flags'] = function(t)
    for _, mutate in ipairs({ function() CS.config.toggles.offlinebots = false end,
                              function() CS.active = false; CS.lockdown = true end }) do
      local OB, campaign = world()
      mutate()
      local cd = addCcd(campaign, { HasSpawned = true, CharacterInfo = F.info({ CauseOfDeath = { Type = 1 } }) })
      quiet(OB.roundStart)
      t.eq(#W.created, 0); t.eq(cd.HasSpawned, false); t.eq(cd.CharacterInfo.CauseOfDeath, nil)
      t.eq(W.broadcasts, 0)
    end
  end,
  ['roundStart: a lockdown or FAIL says why nothing spawned'] = function(t)
    local OB, campaign = world()
    CS.active, CS.lockdown = false, true
    addCcd(campaign, { acct = 'A' })
    local lines = {}
    local realPrint = print; print = function(x) lines[#lines + 1] = tostring(x) end
    local ok, err = pcall(OB.roundStart)
    print = realPrint
    assert(ok, err)
    local found = false
    for _, l in ipairs(lines) do
      if l:find('[CrewSwap] offline: CrewSwap is inactive', 1, true) then found = true end
    end
    t.ok(found, 'an offline: line names the inactive mod')
  end,
  ['roundStart: not campaignOk (Ironman, version) touches nothing'] = function(t)
    local OB, campaign = world()
    CS.campaignOk, CS.active = false, false
    local cd = addCcd(campaign, { HasSpawned = true })
    quiet(OB.roundStart)
    t.eq(#W.created, 0); t.eq(cd.HasSpawned, true)
  end,
  ['roundStart: a permadead stale cause stays; a live body is never doubled'] = function(t)
    local OB, campaign = world()
    local dead = addCcd(campaign, { acct = 'A', HasSpawned = true,
                                    CharacterInfo = F.info({ PermanentlyDead = true, CauseOfDeath = { Type = 1 } }) })
    local live = addCcd(campaign, { acct = 'B', HasSpawned = true })
    Character.CharacterList = { body(live.CharacterInfo) }
    quiet(OB.roundStart)
    t.eq(dead.HasSpawned, false); t.ok(dead.CharacterInfo.CauseOfDeath ~= nil)
    t.eq(#W.created, 0); t.eq(live.HasSpawned, true)
  end,
  ['roundStart: the cap is MaxPlayers minus connected clients, newest lastAt first'] = function(t)
    local OB, campaign = world()
    Game.ServerSettings.MaxPlayers = 3
    Client.ClientList = { client('X'), client('Y') }
    local a = addCcd(campaign, { acct = 'A' })
    local b = addCcd(campaign, { acct = 'B' })
    CS.reg:bind(a.CharacterInfo.ID, 'sa'); CS.reg:record('sa').lastAt = 5
    CS.reg:bind(b.CharacterInfo.ID, 'sb'); CS.reg:record('sb').lastAt = 50
    quiet(OB.roundStart)
    t.eq(#W.created, 1); t.eq(W.created[1].info, b.CharacterInfo)
  end,
  ['roundStart: the cap sorts on the owner\'s seenAt, not a borrower\'s lastAt'] = function(t)
    local OB, campaign = world()
    Game.ServerSettings.MaxPlayers = 3
    Client.ClientList = { client('X'), client('Y') }
    local a = addCcd(campaign, { acct = 'A' })
    local b = addCcd(campaign, { acct = 'B' })
    CS.reg:bind(a.CharacterInfo.ID, 'sa'); CS.reg:record('sa').lastAt = 500; CS.reg:record('sa').seenAt = 5
    CS.reg:bind(b.CharacterInfo.ID, 'sb'); CS.reg:record('sb').seenAt = 40
    quiet(OB.roundStart)
    t.eq(#W.created, 1); t.eq(W.created[1].info, b.CharacterInfo)
  end,
  ['seenAt: round start and SavePlayers stamp every connected owner\'s record'] = function(t)
    local OB, campaign = world()
    local a = addCcd(campaign, { acct = 'A' })
    local b = addCcd(campaign, { acct = 'B' })
    Client.ClientList = { client('A') }
    quiet(OB.roundStart)
    local ra = CS.reg.chars[CS.reg:sidOf(a.CharacterInfo.ID)]
    t.eq(type(ra.seenAt), 'number')
    t.eq(CS.reg:sidOf(b.CharacterInfo.ID), nil, 'an offline owner is never stamped')
    ra.seenAt = 1
    quiet(CS.onSavePlayersPre[1], campaign)
    t.ok(ra.seenAt > 1, 'stamped again at the save')
  end,
  ['seenAt: nothing is stamped while locked down (no registry writes)'] = function(t)
    local OB, campaign = world()
    local a = addCcd(campaign, { acct = 'A' })
    Client.ClientList = { client('A') }
    CS.active, CS.lockdown = false, true
    quiet(OB.roundStart)
    quiet(CS.onSavePlayersPre[1], campaign)
    quiet(OB.trackLeaver, client('A'))
    t.eq(CS.reg:sidOf(a.CharacterInfo.ID), nil)
  end,
  ['roundStart: empties the absent tracker first'] = function(t)
    local OB = world()
    CS.absent = { [1] = { cd = {}, body = {} } }
    quiet(OB.roundStart)
    t.eq(next(CS.absent), nil)
  end,
  ['save: an offline death keeps its money (stash before SavePlayers, restore after Reset)'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { WalletData = 'old' })
    local ch = quiet(OB.spawnOne, campaign, cd)
    ch.Wallet.Balance = 321
    ch.IsDead, ch.Removed = true, true   -- died, then CampaignMode.End despawned it
    t.eq(#CS.onSavePlayersPre, 1); t.eq(#CS.onSavePlayersPost, 1)
    quiet(CS.onSavePlayersPre[1], campaign)
    cd.WalletData = nil   -- vanilla's absent branch: ApplyDeathEffects + Reset
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(cd.WalletData, 'wallet:321')
  end,
  ['save: no restore when permadead, online, still alive, or vanilla kept the wallet'] = function(t)
    local OB, campaign = world()
    local perma = addCcd(campaign, { acct = 'A' })
    local online = addCcd(campaign, { acct = 'B' })
    local alive = addCcd(campaign, { acct = 'C' })
    local kept = addCcd(campaign, { acct = 'D' })
    local bodies = {}
    for i, cd in ipairs({ perma, online, alive, kept }) do bodies[i] = quiet(OB.spawnOne, campaign, cd); bodies[i].Wallet.Balance = 50 end
    for _, i in ipairs({ 1, 2, 4 }) do bodies[i].IsDead = true end
    perma.CharacterInfo.PermanentlyDead = true
    Client.ClientList = { client('B') }
    quiet(CS.onSavePlayersPre[1], campaign)
    for _, cd in ipairs({ perma, online, alive }) do cd.WalletData = nil end
    kept.WalletData = 'vanilla'
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(perma.WalletData, nil); t.eq(online.WalletData, nil); t.eq(alive.WalletData, nil)
    t.eq(kept.WalletData, 'vanilla')
  end,
  ['save: a disconnect death is not stashed (vanilla saves it as-is)'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign)
    local ch = quiet(OB.spawnOne, campaign, cd)
    ch.IsDead = true; ch.CauseOfDeath = { Type = 7 }
    quiet(CS.onSavePlayersPre[1], campaign)
    cd.WalletData = nil
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(cd.WalletData, nil)
  end,
  ['save: with no tracker entry (Lua reload) a dead body still in CharacterList is found'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { HasSpawned = true })
    local ch = body(cd.CharacterInfo); ch.IsDead = true; ch.Wallet.Balance = 9
    Character.CharacterList = { ch }
    quiet(CS.onSavePlayersPre[1], campaign)
    cd.WalletData = nil
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(cd.WalletData, 'wallet:9')
  end,
  ['save: an older corpse of an absent owner who respawned and left is despawned first'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { acct = 'X', HasSpawned = true })
    local corpse = body(cd.CharacterInfo); corpse.IsDead = true
    local living = body(cd.CharacterInfo); living.ID = 9999; living.Wallet.Balance = 70
    local other = addCcd(campaign, { acct = 'Y', HasSpawned = true })
    local otherCorpse = body(other.CharacterInfo); otherCorpse.IsDead = true   -- no living body: vanilla's death path
    Character.CharacterList = { corpse, otherCorpse, living }
    CS.absent[cd.CharacterInfo.ID] = { cd = cd, body = living }
    quiet(CS.onSavePlayersPre[1], campaign)
    t.eq(#(W.despawned or {}), 1); t.eq(W.despawned[1], corpse)
    t.eq(corpse.despawnArgs[1], true); t.eq(corpse.despawnArgs[2], true, 'forced, as CampaignMode.End does')
    t.eq(Character.CharacterList[1], otherCorpse, 'vanilla\'s Find now meets the living body first')
    t.eq(Character.CharacterList[2], living)
    cd.WalletData = 'kept'
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(cd.WalletData, 'kept', 'the living body was not stashed as a death')
  end,
  ['save: corpses of a connected owner, or with no living body, are left alone'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { acct = 'X', HasSpawned = true })
    local corpse = body(cd.CharacterInfo); corpse.IsDead = true
    local living = body(cd.CharacterInfo)
    Character.CharacterList = { corpse, living }
    Client.ClientList = { client('X') }
    quiet(CS.onSavePlayersPre[1], campaign)
    t.eq(W.despawned, nil)
    CS.campaignOk = false; Client.ClientList = {}
    quiet(CS.onSavePlayersPre[1], campaign)
    t.eq(W.despawned, nil, 'not our campaign')
  end,
  ['save: StartItemsGiven cleared for an offline owner without item data only'] = function(t)
    local OB, campaign = world()
    local a = addCcd(campaign, { acct = 'A', CharacterInfo = F.info({ StartItemsGiven = true }) })
    local b = addCcd(campaign, { acct = 'B', CharacterInfo = F.info({ StartItemsGiven = true }) })
    local c = addCcd(campaign, { acct = 'C', HasItemData = true, CharacterInfo = F.info({ StartItemsGiven = true }) })
    Client.ClientList = { client('B') }
    quiet(CS.onSavePlayersPre[1], campaign)
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(a.CharacterInfo.StartItemsGiven, false)
    t.eq(b.CharacterInfo.StartItemsGiven, true); t.eq(c.CharacterInfo.StartItemsGiven, true)
  end,
  ['save: hook errors are logged, never raised (a raise would block the save)'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign)
    local ch = quiet(OB.spawnOne, campaign, cd)
    ch.IsDead = true
    function ch.Wallet:Save() error('wallet broke') end
    local realPrint = print; print = function() end
    local ok1 = pcall(CS.onSavePlayersPre[1], campaign)
    cd.MatchesClient = function() error('match broke') end
    local ok2 = pcall(CS.onSavePlayersPost[1], campaign)
    print = realPrint
    t.ok(ok1, 'pre'); t.ok(ok2, 'post')
  end,
  ['save hooks do nothing unless the campaign is ours'] = function(t)
    local OB, campaign = world()
    local cd = addCcd(campaign, { CharacterInfo = F.info({ StartItemsGiven = true }) })
    CS.campaignOk = false
    quiet(CS.onSavePlayersPre[1], campaign)
    quiet(CS.onSavePlayersPost[1], campaign)
    t.eq(cd.CharacterInfo.StartItemsGiven, true)
  end,
  ['endgame: an unsaved end clears offline owners\' flags, not online ones; cause kept if permadead'] = function(t)
    local OB, campaign = world()
    local pe = W.patches['crewswap.offline.endgame']
    t.eq(pe.cls, 'Barotrauma.Networking.GameServer'); t.eq(pe.m, 'EndGame'); t.eq(pe.when, 'A')
    local a = addCcd(campaign, { acct = 'A', HasSpawned = true, CharacterInfo = F.info({ CauseOfDeath = { Type = 1 } }) })
    local p = addCcd(campaign, { acct = 'P', HasSpawned = true,
                                 CharacterInfo = F.info({ PermanentlyDead = true, CauseOfDeath = { Type = 1 } }) })
    local b = addCcd(campaign, { acct = 'B', HasSpawned = true, CharacterInfo = F.info({ CauseOfDeath = { Type = 1 } }) })
    Client.ClientList = { client('B') }
    CS.absent = { [1] = {} }
    CS.active = false; CS.lockdown = true   -- runs under a lockdown too
    quiet(pe.fn, nil, { wasSaved = false })
    t.eq(a.HasSpawned, false); t.eq(a.CharacterInfo.CauseOfDeath, nil)
    t.eq(p.HasSpawned, false); t.ok(p.CharacterInfo.CauseOfDeath ~= nil)
    t.eq(b.HasSpawned, true); t.ok(b.CharacterInfo.CauseOfDeath ~= nil)
    t.eq(next(CS.absent), nil)
  end,
  ['endgame: a saved end, or a campaign that is not ours, is left alone'] = function(t)
    local OB, campaign = world()
    local pe = W.patches['crewswap.offline.endgame']
    local a = addCcd(campaign, { HasSpawned = true })
    quiet(pe.fn, nil, { wasSaved = true })
    t.eq(a.HasSpawned, true)
    CS.campaignOk = false
    quiet(pe.fn, nil, { wasSaved = false })
    t.eq(a.HasSpawned, true)
  end,
  ['trackLeaver records the leaver\'s home and any CCD body they drove'] = function(t)
    local OB, campaign = world()
    local ann = addCcd(campaign, { acct = 'A' })
    local bob = addCcd(campaign, { acct = 'B' })
    local annHome, bobHome = body(ann.CharacterInfo), body(bob.CharacterInfo)
    Character.CharacterList = { annHome, bobHome }
    local c = client('A'); c.Character = bobHome   -- Ann drives Bob's home (protect off)
    OB.trackLeaver(c)
    t.eq(CS.absent[ann.CharacterInfo.ID].body, annHome); t.eq(CS.absent[ann.CharacterInfo.ID].cd, ann)
    t.eq(CS.absent[bob.CharacterInfo.ID].body, bobHome)
  end,
  ['seenAt: trackLeaver stamps the leaver\'s own record even with no body'] = function(t)
    local OB, campaign = world()
    local ann = addCcd(campaign, { acct = 'A' })
    local c = client('A')   -- left from the lobby / spectating: no Character
    quiet(OB.trackLeaver, c)
    local rec = CS.reg.chars[CS.reg:sidOf(ann.CharacterInfo.ID)]
    t.ok(rec ~= nil and type(rec.seenAt) == 'number')
    t.eq(rec.lastAt, nil, 'lastAt is not touched')
  end,
  ['selftest offline-api is registered'] = function(t)
    world()
    t.ok(W.st['offline-api'] ~= nil)
  end,
  ['selftest offline-spawnpoints: calls the 1.15.40+ arities once, on a live level'] = function(t)
    local OB, campaign = world({ outpost = true })
    W.outpost = { { name = 'o1' } }
    local lines, realPrint = {}, print
    print = function(x) lines[#lines + 1] = x end
    OB.checkSpawnPoints(); OB.checkSpawnPoints()
    print = realPrint
    t.eq(#lines, 1); t.eq(lines[1], '[CrewSwap] SELFTEST PASS offline-spawnpoints')
    t.eq(W.outpostArgs.team, 1); t.eq(W.outpostArgs.isInitial, true); t.eq(W.outpostPointsArgs, 0)
  end,
}
