-- Home & Harbor guard. Loaded in both modes; without the DLC it only adds
-- a self-test that says 'skip' and registers no patch or hook (the HomeAndHarbor.* types don't
-- exist then, and P.patch would switch CrewSwap off).
--
-- The DLC moves a crew member to the outpost with OutpostDwellerManager.MoveCrewMemberToDweller
-- (UI handler, cheat command crewtooutpostdweller, and ConvertNPCToDweller's crew branch for events).
-- ConvertNPCToDweller's generic branch turns any other character with an info into a dweller.
-- Both are guarded here: a body someone is playing, a dead body and (by default) a player's own
-- character never leave the crew. The guard holds whenever a campaign is loaded, lockdown included.
if not SERVER then return end
local dweller = require('crewswap.core.dweller')
local commands = require('crewswap.core.commands')
local P = require('crewswap.server.patch')
local G = require('crewswap.server.game')
local ST = require('crewswap.server.selftest')

local D = { errors = {} }

-- Fail-closed patches (P.patch): installed only in DLC mode.
D.IDS = { 'crewswap.dlc.tooutpost', 'crewswap.dlc.convert' }
D.ODM = 'HomeAndHarbor.OutpostDwellerManager'

local function on() return CS.dlc ~= nil and CS.dlc.homeHarbor == true end

local function log(s) print('[CrewSwap] dlc: ' .. s) end

local function safe(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      D.errors[name] = (D.errors[name] or 0) + 1
      log(name .. ' error: ' .. tostring(err))
    end
  end
end

ST.add('dlc-dweller-guard', function()
  if not on() then return 'skip', 'Home & Harbor is not enabled' end
  for _, id in ipairs(D.IDS) do
    if P.targets[id] == nil then return false, id .. ' was never patched' end
    if P.errors[id] ~= nil then return false, id .. ': ' .. P.errors[id] end
  end
  local d = LuaUserData.RegisterType(D.ODM)
  for _, m in ipairs({ 'MoveCrewMemberToDweller', 'ConvertNPCToDweller' }) do
    if not LuaUserData.HasMember(d, m) then return false, D.ODM .. ' has no ' .. m end
  end
  return true
end)

if not on() then return D end

-- ---------- the requesting client (optional) ----------

-- Every client message to a plugin (PLUGIN_CUSTOM) is read by PluginData.ServerRead(IReadMessage,
-- Client) (PluginData.cs:237), which calls the plugin's handler synchronously; the DLC's
-- ServerReadMoveCrewToDweller then calls MoveCrewMemberToDweller in the same call stack
-- (OutpostDwellerManagerServer.cs:111-156). So the client is known from the prefix to the postfix.
-- Untyped: the plugin can't resolve the IReadMessage interface; PluginData has one ServerRead.
-- Optional: when it doesn't install, the requester stays unknown (event and cheat paths are
-- unknown anyway) and dwellerwallet=mover / claimedbots=claimant use their fallbacks.
-- Short-lived: ServerRead reads the message header (NetReadInit) outside its try/catch, so a
-- malformed message throws past the postfix. The requester is therefore used by one move only
-- (a message moves one character), and forgotten on the next tick and at round start.
D.requester = nil
D.requesterHook = 'not installed'
do
  local ok, err = pcall(function()
    Hook.Patch('crewswap.dlc.requester', 'Barotrauma.PluginData', 'ServerRead', function(_, p)
      D.requester = p['connectedClient']
    end, Hook.HookMethodType.Before)
    Hook.Patch('crewswap.dlc.requester.post', 'Barotrauma.PluginData', 'ServerRead', function()
      D.requester = nil
    end, Hook.HookMethodType.After)
  end)
  D.requesterHook = ok and 'ok' or tostring(err)
  if not ok then
    log('requester detection unavailable (' .. tostring(err) .. '); the dwellerwallet "mover" and '
      .. 'claimedbots "claimant" settings fall back to the bank and to allowing the move')
  end
end
Hook.Add('roundStart', 'crewswap.dlc.rs', function() D.requester = nil end)
Hook.Add('think', 'crewswap.dlc.requester.tick', function() D.requester = nil end)

-- ---------- facts ----------

local function ownerClientOf(ccd)
  if ccd == nil then return nil end
  for _, c in ipairs(G.clients()) do
    if ccd:MatchesClient(c) then return c end
  end
  return nil
end

local function nameOfKey(key)
  if key == nil then return nil end
  for _, c in ipairs(G.clients()) do
    if G.accountKey(c) == key then return tostring(c.Name) end
  end
  return tostring(key)
end

local function inCrewSet(ch)
  local GS = LuaUserData.CreateStatic('Barotrauma.GameSession')
  local set = GS.GetSessionCrewCharacters(LuaUserData.CreateEnumTable('Barotrauma.CharacterType').Both)
  return set:Contains(ch) == true
end

-- → facts (core/dweller), context for the chat lines
function D.facts(campaign, ch, requester, via)
  local info = ch.Info
  local ccd = info ~= nil and campaign:GetCharacterData(info) or nil
  local owner = ownerClientOf(ccd)
  local ctl = G.controllerOf(ch)
  local okW, bal = pcall(function() return ch.Wallet.Balance end)
  local sid = info ~= nil and CS.reg ~= nil and CS.reg:sidOf(info.ID) or nil
  local rec = sid and CS.reg.chars[sid]
  local claimant = G.toggles().pool == 'own' and rec and rec.owner or nil
  local rch = requester and requester.Character
  local f = {
    alive = not ch.IsDead and not ch.Removed,
    driven = ctl ~= nil or ch.IsRemotePlayer == true,
    crew = G.isCrew(ch),
    hasCcd = ccd ~= nil,
    absent = info ~= nil and CS.absent ~= nil and CS.absent[info.ID] ~= nil,
    ownerOnline = owner ~= nil,
    active = CS.active == true,
    wallet = okW and tonumber(bal) or 0,
    claimant = claimant,
    requester = requester and G.accountKey(requester) or nil,
    requesterAdmin = requester ~= nil and G.isAdmin(requester),
    requesterHasWallet = rch ~= nil and rch ~= ch and not rch.IsDead and not rch.Removed,
  }
  if via == 'convert' and (f.hasCcd or f.absent) then
    local okS, inSet = pcall(inCrewSet, ch)
    f.inCrewSet = okS and inSet == true
  end
  local ccdName = ccd ~= nil and ccd.Name or nil
  local t = { name = tostring(ch.Name), owner = owner and tostring(owner.Name) or (ccdName and tostring(ccdName)),
              driver = ctl and tostring(ctl.Name) or nil, claimant = nameOfKey(claimant),
              mover = requester and tostring(requester.Name) or nil, moverChar = rch and tostring(rch.Name) or nil,
              amount = f.wallet }
  return f, t, owner
end

local function settings()
  local tg = G.toggles()
  return { owncharacters = commands.choice(tg, 'owncharacters'), dwellerwallet = commands.choice(tg, 'dwellerwallet'),
           claimedbots = commands.choice(tg, 'claimedbots') }
end

-- Chat after the current call: the DLC's own "moved X to the outpost" line (UI path) is sent
-- after MoveCrewMemberToDweller returns, and a correction should come after it.
function D.say(text)
  log(text)
  local function send() pcall(G.announce, text) end
  if Timer ~= nil and Timer.Wait ~= nil then
    local ok = pcall(Timer.Wait, send, 250)
    if ok then return end
  end
  send()
end

-- ---------- acting on a decision ----------

-- A player's own character becomes a dweller: drop their campaign data like vanilla's "create a
-- new character" does (DiscardClientCharacterData: the info is marked Discarded and leaves the
-- list; safety notes it as 'discarded'), and give the client a fresh info: client.CharacterInfo
-- may still point at this character or at a bot they borrowed, and the next spawn uses it
-- (GameServer.cs:3054-3058, RespawnManager.cs:365).
-- The saved wallet goes first: vanilla banks a discarded character's balance at SavePlayers
-- (MoveDiscardedCharacterBalancesToBank, MultiPlayerCampaign.cs:372) from its body or, when the
-- body is gone (a dweller killed and despawned), from the saved WalletData. D.moveWallet already
-- moved that money; banking it again would create it twice.
function D.dropOwnCharacter(campaign, owner, ch)
  local ccd = campaign:GetCharacterData(ch.Info)
  if ccd ~= nil then
    ccd.WalletData = nil
    if ccd.WalletData ~= nil then error('the saved wallet of ' .. tostring(ch.Name) .. ' could not be cleared') end
  end
  campaign:DiscardClientCharacterData(owner)
  if campaign:GetCharacterData(ch.Info) ~= nil then error('the campaign data of ' .. tostring(ch.Name) .. ' is still there') end
  local okNew, fresh = pcall(function() return CharacterInfo(Identifier('human'), tostring(owner.Name)) end)
  owner.CharacterInfo = okNew and fresh or nil
  log(tostring(owner.Name) .. "'s own character " .. tostring(ch.Name) .. ' left for the outpost; campaign data dropped')
end

-- Idempotent: the wallet is emptied before the money is given. → amount moved, 'bank'|'mover'
function D.moveWallet(campaign, ch, how, requester)
  local w = ch.Wallet
  local amount = tonumber(w.Balance) or 0
  if amount <= 0 then return 0, how end
  local target = campaign.Bank
  if how == 'mover' and requester ~= nil and requester.Character ~= nil then
    target = requester.Character.Wallet
  else
    how = 'bank'
  end
  w:Deduct(amount)
  target:Give(amount)
  return amount, how
end

-- → true when the move may go ahead. Acts on an allowed move only when `act` (the move prefix).
function D.guard(ch, via, act)
  local campaign = G.campaign()
  if campaign == nil or ch == nil then return true end
  -- CrewSwap off for this campaign (Ironman): vanilla. A lockdown keeps campaignOk: still guarded.
  if not CS.campaignOk then return true end
  -- Only a move comes from a client message (ServerReadMoveCrewToDweller); it uses the requester
  -- up. Conversions come from events and leave it alone.
  local requester = nil
  if via == 'move' then requester, D.requester = D.requester, nil end
  local f, t, owner = D.facts(campaign, ch, requester, via)
  local d = dweller.decide(f, settings(), via)
  if not d.ok then
    log('refused ' .. via .. ' of ' .. t.name .. ' (' .. tostring(d.reason) .. ')'
      .. (requester and (', asked by ' .. tostring(requester.Name)) or ''))
    D.say(dweller.refusal(d.reason, t))
    return false
  end
  if d.ignore or not act then return true end
  if CS.noteLegit then CS.noteLegit('leftcrew', ch.Info.ID) end   -- belt and braces
  -- The money first: if dropping the campaign data then fails, the move is refused and the
  -- character stays a player's own character (the money is in the bank, nothing duplicated).
  if d.wallet ~= nil then
    local amount, how = D.moveWallet(campaign, ch, d.wallet, requester)
    if amount > 0 then
      t.amount = amount
      D.say(dweller.walletNote(how, t))
    end
  end
  if d.dropCcd then D.dropOwnCharacter(campaign, owner, ch); D.say(dweller.dropNote(t)) end
  if d.notifyClaimant then D.say(dweller.claimNote(t)) end
  CS.stateDirty = true
  log(t.name .. ' left the crew for the outpost' .. (requester and (', asked by ' .. tostring(requester.Name)) or ''))
  return true
end

-- ---------- patches ----------

-- OutpostDwellerManager.MoveCrewMemberToDweller(Character) (ODM:837, void). A refusal skips it.
-- A guard error refuses too: a broken guard must not let a player's character be duplicated.
P.patch('crewswap.dlc.tooutpost', 'HomeAndHarbor.OutpostDwellerManager', 'MoveCrewMemberToDweller', { 'Barotrauma.Character' }, function(_, p)
  local ok, allowed = pcall(D.guard, p['character'], 'move', true)
  if not ok then
    D.errors.tooutpost = (D.errors.tooutpost or 0) + 1
    log('guard error, move refused: ' .. tostring(allowed))
  end
  if not ok or not allowed then p.PreventExecution = true end
end, Hook.HookMethodType.Before)

-- OutpostDwellerManager.ConvertNPCToDweller(Character, bool partOfBulkConversion) (ODM:594, bool).
-- Refused: skipped, and the Lua return value (false) becomes the result. Allowed crew members go
-- on to MoveCrewMemberToDweller, which acts; anyone else is left to vanilla.
P.patch('crewswap.dlc.convert', 'HomeAndHarbor.OutpostDwellerManager', 'ConvertNPCToDweller', { 'Barotrauma.Character', 'System.Boolean' }, function(_, p)
  local ok, allowed = pcall(D.guard, p['character'], 'convert', false)
  if not ok then
    D.errors.convert = (D.errors.convert or 0) + 1
    log('guard error, conversion refused: ' .. tostring(allowed))
  end
  if not ok or not allowed then
    p.PreventExecution = true
    return false
  end
end, Hook.HookMethodType.Before)

-- ---------- the DLC finale ----------

-- DlcEndingManager.TriggerEndingSlideshow(Identifier) (DlcEndingManager.cs:47) starts a 14 s
-- countdown; Update() then runs SavePlayers -> HandleSaveAndQuit -> SaveGame -> EndGame(EndCustom)
-- (:92-106). From here to that EndGame CS.finalePending is set: with finalecheck=warn a failed
-- integrity check around that save only warns the admins (server/safety.lua). Optional: when this
-- doesn't install, the finale save is checked like any other (finalecheck=block behaviour).
D.finaleHook = 'not installed'
do
  local ok, err = pcall(function()
    Hook.Patch('crewswap.dlc.finale', 'HomeAndHarbor.DlcEndingManager', 'TriggerEndingSlideshow', { 'Barotrauma.Identifier' },
      safe('finale', function()
        CS.finalePending = true
        log('the Home & Harbor finale is starting (finalecheck=' .. commands.choice(G.toggles(), 'finalecheck') .. ')')
        if CS.active and CS.runCheck ~= nil and not CS.runCheck('pre-finale', true) then
          G.tellAdmins('[CrewSwap] Integrity check failed before the Home & Harbor finale (see the server console). '
            .. (commands.choice(G.toggles(), 'finalecheck') == 'warn' and 'The finale will still be saved.'
              or 'The finale save will be blocked and the campaign reloaded.'))
        end
      end), Hook.HookMethodType.Before)
  end)
  D.finaleHook = ok and 'ok' or tostring(err)
  if not ok then
    log('finale hook unavailable (' .. tostring(err) .. '); the finale save is checked like any other save')
  end
end
Hook.Add('roundStart', 'crewswap.dlc.finale.rs', function() CS.finalePending = false end)

ST.add('dlc-optional-hooks', function()
  if D.requesterHook ~= 'ok' or D.finaleHook ~= 'ok' then
    return 'skip', 'requester: ' .. D.requesterHook .. '; finale: ' .. D.finaleHook
  end
  return true
end)

return D
