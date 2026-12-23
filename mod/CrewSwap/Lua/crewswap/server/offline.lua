-- Offline players' characters as AI bots.
-- At round start every offline owner's own CCD CharacterInfo is spawned as an ordinary AI body
-- with no owner client, never put in the CrewManager roster, and its ccd.HasSpawned set last.
-- That is exactly the state vanilla already saves for a mid-round leaver whose body lives on
-- (MultiPlayerCampaign.SavePlayers' absent branch, server MPC.cs:263), so nothing new is persisted.
-- presence.lua's roundStart handler calls OB.roundStart() first. The pure rules: core/offline.lua.
if not SERVER then return end
local P = require('crewswap.server.patch')
local G = require('crewswap.server.game')
local SW = require('crewswap.server.switch')
local offline = require('crewswap.core.offline')

local OB = { errors = {} }   -- errors[name] = callback errors so far

-- [CharacterInfo.ID] = {cd=, body=}: offline owners' bodies this round (spawned here, or a home
-- released by presence.lua). The Lua reference keeps a despawned body's Wallet readable.
CS.absent = CS.absent or {}
-- This module loads before roundend.lua, which keeps these lists (and calls them) if they exist.
-- Our entries don't depend on roundend's: keepdead rejects CCD infos, and its revive touches
-- only kept roster infos.
CS.onSavePlayersPre = CS.onSavePlayersPre or {}
CS.onSavePlayersPost = CS.onSavePlayersPost or {}

local function log(s) print('[CrewSwap] offline: ' .. s) end

OB.FORCE_FILE = '/CrewSwap/force-offline-spawn-fail'   -- dev-only trigger, under Game.SaveFolder

local function forced()
  local ok, exists = pcall(function() return File.Exists(Game.SaveFolder .. OB.FORCE_FILE) end)
  return ok and exists == true
end

local function safe(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      OB.errors[name] = (OB.errors[name] or 0) + 1
      log(name .. ' error: ' .. tostring(err))
    end
  end
end

local function ownerOnline(cd, clients)
  for _, c in ipairs(clients) do
    if cd:MatchesClient(c) then return true end
  end
  return false
end

local function liveBodyOf(info)
  for _, ch in ipairs(G.list(Character.CharacterList)) do
    if ch.Info == info and not ch.Removed and not ch.IsDead then return ch end
  end
  return nil
end

local function rosterIds(campaign)
  local ids = {}
  local cm = campaign.CrewManager
  if cm ~= nil then
    for _, ci in ipairs(G.list(cm:GetCharacterInfos(true))) do ids[ci.ID] = true end
  end
  return ids
end

local function inRoster(campaign, info) return rosterIds(campaign)[info.ID] == true end

local function nameOf(cd)
  local info = cd.CharacterInfo
  return tostring(info ~= nil and info.Name or cd.Name)
end

-- One core/offline.plan fact per CCD (vanilla's own list, made accessible by identity.lua).
function OB.facts(campaign)
  local clients, roster = G.clients(), rosterIds(campaign)
  local facts = {}
  for _, cd in ipairs(G.list(campaign.characterData)) do
    local info = cd.CharacterInfo
    local sid = info ~= nil and CS.reg ~= nil and CS.reg:sidOf(info.ID) or nil   -- never minted here
    local rec = sid and CS.reg.chars[sid]
    facts[#facts + 1] = {
      cd = cd, id = info and info.ID, sid = sid, name = nameOf(cd), hasInfo = info ~= nil,
      discarded = info ~= nil and info.Discarded == true,
      permadead = info ~= nil and info.PermanentlyDead == true,
      hasJob = info ~= nil and info.Job ~= nil, shuttle = cd.ChosenNewBotViaShuttle == true,
      online = ownerOnline(cd, clients), hasSpawned = cd.HasSpawned == true,
      liveBody = info ~= nil and liveBodyOf(info) ~= nil,
      inRoster = info ~= nil and roster[info.ID] == true,
      hasCause = info ~= nil and info.CauseOfDeath ~= nil,
      lastAt = rec and rec.lastAt or nil, seenAt = rec and rec.seenAt or nil,
    }
  end
  return facts
end

-- The offline-bot cap's order (core/offline newerFirst): stamp seenAt on the record of a
-- connected client's own character (their CCD). lastAt can't serve: borrowers write it, and the
-- owner's own plays never do. Registry writes only while active (none in a lockdown).
function OB.noteSeen(campaign, client)
  if not CS.active or campaign == nil or CS.sidOfInfo == nil then return end
  local cd = campaign:GetClientCharacterData(client)
  local info = cd and cd.CharacterInfo
  if info == nil or info.Discarded == true then return end
  CS.reg:record(CS.sidOfInfo(info)).seenAt = os.time()
end

local function noteAllSeen(campaign)
  for _, c in ipairs(G.clients()) do
    local ok, err = pcall(OB.noteSeen, campaign, c)
    if not ok then log('seenAt error for ' .. tostring(c.Name) .. ': ' .. tostring(err)) end
  end
end

-- HasSpawned / CauseOfDeath left over from a round that ended without a save.
local function clearStale(f)
  local cd = f.cd
  cd.HasSpawned = false
  local info = cd.CharacterInfo
  if info ~= nil and not info.PermanentlyDead then info.CauseOfDeath = nil end
  log('cleared stale round flags on ' .. f.name)
end

-- The spawn point: the main-sub human spawn for the job (any human spawn as a fallback), or an
-- outpost spawn point when the crew starts in the outpost (the round-start rule of
-- GameServer.cs:3128-3133: Level.ShouldSpawnCrewInsideOutpost(team, isInitialSpawn) at Level.cs:514,
-- CrewManager.GetOutpostSpawnpoints() at CrewManager.cs:447, no team since 1.15.40; it skips flooded
-- hulls and can come back empty, and then the main-sub point stands, as vanilla falls back to the sub). ActualJob: a job override
-- (CharacterInfo.cs:417) is temporary; the saved job picks the spawn.
local function spawnPoints(campaign, info)
  local job = info.ActualJob or info.Job
  local mainWp = WayPoint.GetRandom(SpawnType.Human, job.Prefab, Submarine.MainSub)
    or WayPoint.GetRandom(SpawnType.Human, nil, Submarine.MainSub)
  local spawnWp = mainWp
  if Level.Loaded ~= nil and Level.Loaded:ShouldSpawnCrewInsideOutpost(CharacterTeamType.Team1, true) then
    local o = G.list(campaign.CrewManager:GetOutpostSpawnpoints())
    if #o > 0 then spawnWp = o[math.random(#o)] end
  end
  return mainWp, spawnWp
end

-- Spawn one offline owner's character. Mirrors the vanilla player branch (GameServer.cs:3143-3203:
-- health first, then items, orders, wallet, ID card, talents) minus the owner client, and the
-- mid-round respawn (RespawnManager.cs:340).
-- → the body, or nil, why. On any error the body is removed and HasSpawned stays false.
function OB.spawnOne(campaign, cd)
  local info = cd.CharacterInfo
  info.TeamID = CharacterTeamType.Team1   -- before Create: the constructor copies Info.TeamID
  local mainWp, spawnWp = spawnPoints(campaign, info)
  if spawnWp == nil or mainWp == nil then return nil, 'no spawn point' end
  if not info.PermanentlyDead then info.CauseOfDeath = nil end
  local itemMode = offline.itemMode(cd.HasItemData == true, info.StartItemsGiven == true)
  -- id 0, isRemotePlayer=false, hasAi=true, ragdoll, spawnInitialItems, isLoadedFromSave (Character.cs:1603);
  -- isLoadedFromSave as vanilla's player spawn computes it (GameServer.cs:3158).
  local fromSave = cd.HasItemData == true or info.StartItemsGiven == true
  local ch = Character.Create(info, spawnWp.WorldPosition, info.Name, 0, false, true, nil, true, fromSave)
  if ch == nil then return nil, 'Character.Create returned nothing' end
  local ok, err = pcall(function()
    ch.TeamID = CharacterTeamType.Team1
    if forced() then error('forced spawn failure (' .. OB.FORCE_FILE .. ')') end
    cd:ApplyHealthData(ch)
    if itemMode == 'items' then
      cd:SpawnInventoryItems(ch, ch.Inventory)
    else
      ch:GiveJobItems(false, mainWp)
    end
    cd:ApplyOrderData(ch)
    cd:ApplyWalletData(ch)
    local salary = info.LastRewardDistribution   -- Option<int>: a number or nil
    if type(salary) == 'number' then ch.Wallet:SetRewardDistribution(salary) end
    ch:GiveIdCardTags(mainWp, true)
    if spawnWp ~= mainWp then ch:GiveIdCardTags(spawnWp, true) end
    ch:LoadTalents()
  end)
  if ok and (campaign:GetCharacterData(info) == nil or inRoster(campaign, info)) then
    Entity.Spawner:AddEntityToRemoveQueue(ch)
    CS.fail('offline spawn put ' .. nameOf(cd) .. ' in the bot roster')
    return nil, 'roster'
  end
  if not ok then
    Entity.Spawner:AddEntityToRemoveQueue(ch)
    return nil, tostring(err)
  end
  cd.HasSpawned = true   -- LAST: SavePlayers refreshes the CCD from this body from now on
  CS.absent[info.ID] = { cd = cd, body = ch }
  return ch
end

function OB.roundStart()
  CS.absent = {}
  if not CS.campaignOk then return end
  local campaign = G.campaign()
  if campaign == nil then return end
  noteAllSeen(campaign)
  local enabled = G.toggles().offlinebots ~= false
  local cap = math.max(0, (Game.ServerSettings.MaxPlayers or 0) - #G.clients())
  local plan = offline.plan(OB.facts(campaign),
    { campaignOk = true, active = CS.active == true, enabled = enabled, cap = cap })
  for _, f in ipairs(plan.clearStale) do
    local ok, err = pcall(clearStale, f)
    if not ok then log('stale-flag clean-up failed for ' .. f.name .. ': ' .. tostring(err)) end
  end
  if not CS.active or not enabled then
    if not CS.active then
      log('CrewSwap is inactive (locked down or switched off by a FAIL): offline characters not spawned')
    else
      log('offline bots are off: no offline characters spawn')
    end
    return
  end
  for _, s in ipairs(plan.skipped) do
    if s.why == 'in the bot roster' then
      log('WARNING: ' .. s.fact.name .. ' is both a player character and in the bot roster: not spawned')
    elseif s.why ~= 'online' then
      log('not spawning ' .. s.fact.name .. ': ' .. s.why .. (s.why == 'over the cap' and (' (' .. cap .. ')') or ''))
    end
  end
  local spawned = 0
  for _, f in ipairs(plan.spawn) do
    if not CS.active then break end   -- the roster assertion switched the mod off
    local ok, ch, why = pcall(OB.spawnOne, campaign, f.cd)
    if ok and ch ~= nil then
      spawned = spawned + 1
      log(f.name .. ' is offline: spawned as an AI bot')
    else
      OB.errors.spawn = (OB.errors.spawn or 0) + 1
      log('could not spawn ' .. f.name .. ': ' .. tostring(ok and why or ch))
    end
  end
  if spawned > 0 then SW.broadcastState() end   -- crewswap.state.rs broadcast before these existed
end

-- presence.lua's leave handler, before it releases the body: a leaver's home body (and any CCD body
-- they were driving) lives on under the AI; track it for the wallet stash.
function OB.trackLeaver(client)
  local campaign = G.campaign()
  if campaign == nil then return end
  local okS, errS = pcall(OB.noteSeen, campaign, client)   -- with or without a body
  if not okS then log('seenAt error: ' .. tostring(errS)) end
  local home = G.homeBodyOf(client)
  local cd = campaign:GetClientCharacterData(client)
  if home ~= nil and cd ~= nil and home.Info ~= nil then CS.absent[home.Info.ID] = { cd = cd, body = home } end
  local driven = client.Character
  local dcd = driven ~= nil and driven.Info ~= nil and campaign:GetCharacterData(driven.Info) or nil
  if dcd ~= nil then CS.absent[driven.Info.ID] = { cd = dcd, body = driven } end
end

-- ---------- unsaved round end ----------

-- An EndGame without a save leaves every CCD's HasSpawned (and a death's CauseOfDeath) set; the
-- campaign can go on from memory (admin end without save, console endgame), and the next
-- SavePlayers would then penalize an absent owner who never spawned (MPC.cs:317-323).
-- campaignOk, not CS.active: a lockdown round needs it too.
P.patch('crewswap.offline.endgame', 'Barotrauma.Networking.GameServer', 'EndGame', nil, safe('endgame', function(_, p)
  if p['wasSaved'] ~= false or not CS.campaignOk then return end
  local campaign = G.campaign()
  if campaign ~= nil then
    local clients, byId, facts = G.clients(), {}, {}
    for _, cd in ipairs(G.list(campaign.characterData)) do
      local info = cd.CharacterInfo
      if info ~= nil then
        byId[info.ID] = cd
        facts[#facts + 1] = { id = info.ID, online = ownerOnline(cd, clients), permadead = info.PermanentlyDead == true }
      end
    end
    local r = offline.unsaved(facts)
    for _, id in ipairs(r.clearSpawned) do byId[id].HasSpawned = false end
    for _, id in ipairs(r.clearCause) do byId[id].CharacterInfo.CauseOfDeath = nil end
    if #r.clearSpawned > 0 then log('unsaved round end: cleared the round flags of ' .. #r.clearSpawned .. ' offline character(s)') end
  end
  CS.absent = {}
end), Hook.HookMethodType.After)

-- ---------- save hooks (wallet, StartItemsGiven) ----------

-- Errors are logged and never raised: a raise would block the save (roundend.lua runHooks), and
-- the fallback here is vanilla's own state (money lost / the item flag left), not corruption.
local stash = {}   -- [CharacterInfo.ID] = wallet XElement, SavePlayers prefix to postfix

local function bodyFor(info)
  local tracked = CS.absent[info.ID]
  if tracked ~= nil and tracked.body ~= nil then return tracked.body end
  local dead
  for _, ch in ipairs(G.list(Character.CharacterList)) do
    if ch.Info == info and not ch.IsHusk then
      if not ch.IsDead and not ch.Removed then return ch end
      dead = dead or ch
    end
  end
  return dead
end

local function isDisconnected(info, ch)
  local cod = info.CauseOfDeath
  if cod == nil and ch ~= nil then cod = ch.CauseOfDeath end
  return cod ~= nil and cod.Type == CauseOfDeathType.Disconnected
end

-- An absent owner's dead non-husk bodies, when a living one with the same info exists (see
-- core/offline.corpses): an offline bot died, the owner rejoined, vanilla respawned them (the corpse
-- was not their c.Character, so vanilla's respawn left it) and they left again. DespawnNow(force) is
-- what CampaignMode.End (CampaignMode.cs:1094-1102) does to every dead body before a normal save.
-- Network events stay on: unlike End, this runs while clients still follow the round.
local function despawnCorpses(campaign, clients)
  local facts, deadOf = {}, {}
  for _, cd in ipairs(G.list(campaign.characterData)) do
    local info = cd.CharacterInfo
    if info ~= nil then
      local live, dead = false, {}
      for _, ch in ipairs(G.list(Character.CharacterList)) do
        if ch.Info == info and not ch.IsHusk and not ch.Removed then
          if ch.IsDead then dead[#dead + 1] = ch else live = true end
        end
      end
      deadOf[info.ID] = { cd = cd, dead = dead }
      facts[#facts + 1] = { id = info.ID, online = ownerOnline(cd, clients), hasSpawned = cd.HasSpawned == true,
                            liveBody = live, deadBodies = #dead }
    end
  end
  for _, id in ipairs(offline.corpses(facts)) do
    local e = deadOf[id]
    for _, ch in ipairs(e.dead) do ch:DespawnNow(true, true) end
    local tracked = CS.absent[id]
    if tracked ~= nil and tracked.body ~= nil and tracked.body.IsDead then CS.absent[id] = nil end
    log('despawned ' .. #e.dead .. ' old corpse(s) of ' .. nameOf(e.cd) .. ' so the save keeps the living body')
  end
end

-- SavePlayers prefix (after the restore): first the stale corpses above, then the wallets of
-- offline owners' bodies that died this round. Vanilla's absent branch is about to Reset() those
-- CCDs, WalletData included (CCD.cs:142-147).
CS.onSavePlayersPre[#CS.onSavePlayersPre + 1] = function(campaign)
  stash = {}
  if not CS.campaignOk or campaign == nil then return end
  local okC, errC = pcall(despawnCorpses, campaign, G.clients())
  if not okC then log('corpse clean-up error: ' .. tostring(errC)) end
  noteAllSeen(campaign)
  local ok, err = pcall(function()
    local clients = G.clients()
    for _, cd in ipairs(G.list(campaign.characterData)) do
      local okOne, errOne = pcall(function()
        local info = cd.CharacterInfo
        if info == nil then return end
        local ch = bodyFor(info)
        local f = { id = info.ID, online = ownerOnline(cd, clients), hasSpawned = cd.HasSpawned == true,
                    hasBody = ch ~= nil, bodyGone = ch ~= nil and (ch.IsDead == true or ch.Removed == true),
                    disconnected = isDisconnected(info, ch), permadead = info.PermanentlyDead == true }
        if #offline.stash({ f }) == 1 then
          stash[info.ID] = ch.Wallet:Save()
          log('kept the wallet of ' .. nameOf(cd) .. ' (died while the owner was offline)')
        end
      end)
      if not okOne then log('wallet stash error for ' .. nameOf(cd) .. ': ' .. tostring(errOne)) end
    end
  end)
  if not ok then log('wallet stash error: ' .. tostring(err)) end
end

-- SavePlayers postfix: put a stashed wallet back on a CCD vanilla Reset(), and clear StartItemsGiven
-- on an offline owner's CCD without item data, or their next vanilla spawn would throw inside
-- StartGame (GameServer.cs:3175-3183 -> CCD.cs:163-166). Both values are ones vanilla itself writes.
CS.onSavePlayersPost[#CS.onSavePlayersPost + 1] = function(campaign)
  local held = stash
  stash = {}
  if not CS.campaignOk or campaign == nil then return end
  local ok, err = pcall(function()
    local clients = G.clients()
    for _, cd in ipairs(G.list(campaign.characterData)) do
      local okOne, errOne = pcall(function()
        local info = cd.CharacterInfo
        if info == nil then return end
        local r = offline.afterSave({ { id = info.ID, online = ownerOnline(cd, clients),
          permadead = info.PermanentlyDead == true, stashed = held[info.ID] ~= nil,
          walletNil = cd.WalletData == nil, hasItemData = cd.HasItemData == true,
          startItemsGiven = info.StartItemsGiven == true } })
        if #r.restoreWallet == 1 then
          cd.WalletData = held[info.ID]
          log('restored the wallet of ' .. nameOf(cd))
        end
        if #r.clearStartItems == 1 then
          info.StartItemsGiven = false
          log('cleared StartItemsGiven on ' .. nameOf(cd) .. ' (no saved items: job items next spawn)')
        end
      end)
      if not okOne then log('post-save error for ' .. nameOf(cd) .. ': ' .. tostring(errOne)) end
    end
  end)
  if not ok then log('post-save error: ' .. tostring(err)) end
end

-- The boot selftests run with no level loaded: at the first round start of a selftest boot,
-- prove the 1.15.40+ spawn-point calls bind (two arguments and none) on the live level.
OB.spawnPointsChecked = false
function OB.checkSpawnPoints()
  if OB.spawnPointsChecked then return end
  local campaign = G.campaign()
  if campaign == nil or Level.Loaded == nil or campaign.CrewManager == nil then return end
  OB.spawnPointsChecked = true
  local ok, err = pcall(function()
    local inside = Level.Loaded:ShouldSpawnCrewInsideOutpost(CharacterTeamType.Team1, true)
    if type(inside) ~= 'boolean' then error('ShouldSpawnCrewInsideOutpost gave ' .. type(inside)) end
    local pts = G.list(campaign.CrewManager:GetOutpostSpawnpoints())
    return inside, #pts
  end)
  if ok then print('[CrewSwap] SELFTEST PASS offline-spawnpoints')
  else print('[CrewSwap] SELFTEST FAIL offline-spawnpoints: ' .. tostring(err)) end
end
Hook.Add('roundStart', 'crewswap.offline.spawncheck', function()
  local okE, on = pcall(function() return File.Exists(Game.SaveFolder .. '/CrewSwap/selftest') end)
  if not (okE and on) then return end
  local ok, err = pcall(OB.checkSpawnPoints)
  if not ok then print('[CrewSwap] SELFTEST FAIL offline-spawnpoints: ' .. tostring(err)) end
end)

local ST = require('crewswap.server.selftest')
ST.add('offline-patches', function()
  if P.errors['crewswap.offline.endgame'] ~= nil then return false, P.errors['crewswap.offline.endgame'] end
  return true
end)
-- Member lookups for everything spawnOne and the save hooks touch, so a renamed member fails at boot.
ST.add('offline-api', function()
  local need = {
    ['Barotrauma.CharacterCampaignData'] = { 'HasSpawned', 'HasItemData', 'SpawnInventoryItems', 'ApplyHealthData',
      'ApplyOrderData', 'ApplyWalletData', 'WalletData', 'ChosenNewBotViaShuttle', 'MatchesClient', 'CharacterInfo' },
    ['Barotrauma.Character'] = { 'GiveJobItems', 'GiveIdCardTags', 'LoadTalents', 'Wallet', 'Create', 'DespawnNow', 'IsHusk' },
    ['Barotrauma.WayPoint'] = { 'GetRandom', 'WorldPosition' },
    ['Barotrauma.Level'] = { 'ShouldSpawnCrewInsideOutpost', 'Loaded' },
    ['Barotrauma.CrewManager'] = { 'GetOutpostSpawnpoints', 'GetCharacterInfos' },
    ['Barotrauma.Networking.ServerSettings'] = { 'MaxPlayers' },
    ['Barotrauma.CharacterInfo'] = { 'StartItemsGiven', 'Discarded', 'PermanentlyDead', 'CauseOfDeath',
      'LastRewardDistribution', 'Job', 'ActualJob', 'TeamID' },
    ['Barotrauma.Wallet'] = { 'Save', 'SetRewardDistribution' },
    ['Barotrauma.EntitySpawner'] = { 'AddEntityToRemoveQueue' },
  }
  for ty, members in pairs(need) do
    local d = LuaUserData.RegisterType(ty)
    for _, m in ipairs(members) do
      if not LuaUserData.HasMember(d, m) then return false, ty .. ' has no ' .. m end
    end
  end
  if type(SpawnType.Human) ~= 'number' then return false, 'SpawnType.Human is ' .. type(SpawnType.Human) end
  if type(Game.ServerSettings.MaxPlayers) ~= 'number' then return false, 'MaxPlayers is not a number' end
  return true
end)

return OB
