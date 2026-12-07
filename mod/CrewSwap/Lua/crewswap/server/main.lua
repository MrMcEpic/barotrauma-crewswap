if not SERVER then return end
local build = require('crewswap.shared.build')
local version = require('crewswap.core.version')
print('[CrewSwap] server loaded build ' .. build.BUILD)

local prevCS = CS
CS = { active = false, versionOk = false, lockdown = false, campaignOk = false }
-- A server Lua reload leaves every client's Lua running: keep what their hellos told us, or no
-- connected player would get state again until they rejoined (switch.lua re-checks the builds).
if type(prevCS) == 'table' then
  for _, k in ipairs({ 'clientBuild', 'clientBad', 'joinedAt', 'noHelloTold' }) do
    if type(prevCS[k]) == 'table' then CS[k] = prevCS[k] end
  end
end

-- The mod switches itself off (failed patch, module load error, runtime audit). It says so
-- in chat, now and at every round start, until the server restarts: `!crewswap check` lifts
-- only integrity lockdowns, so a broken mod stays off until it is fixed and redeployed.
function CS.fail(reason)
  CS.active = false
  CS.lockdown = true
  print('[CrewSwap] FAIL: ' .. tostring(reason))
  if CS.failReason == nil then CS.failReason = tostring(reason) end
  pcall(function() Game.SendMessage(require('crewswap.core.commands').FAIL_NOTICE, ChatMessageType.Server) end)
end
Hook.Add('roundStart', 'crewswap.failnotice', function()
  if CS.failReason == nil then return end
  pcall(function() Game.SendMessage(require('crewswap.core.commands').FAIL_NOTICE, ChatMessageType.Server) end)
end)

-- Start-up gate. Needs unsandboxed server Lua (CSActive, set by the LuaCsForBarotrauma
-- plugin from its DisableLuaSandbox setting), which is checked first and has its own message.
-- A wrong game version or an unsupported DLC switches the mod off; another LuaCs version only warns.
local LUACS_PACKAGE = 'LuaCsForBarotrauma'

-- CLR arrays arrive as tables; anything else iterable is walked with for-in.
local function toArray(x)
  if type(x) == 'table' then return x end
  local out = {}
  for v in x do out[#out + 1] = v end
  return out
end

local function enabledPackages() return toArray(Game.GetEnabledContentPackages()) end

local function readVersions(packages)
  LuaUserData.RegisterType('System.Version')
  local v = LuaUserData.CreateStatic('Barotrauma.GameMain').Version
  local luacs
  for _, pkg in ipairs(packages) do
    if pkg.Name == LUACS_PACKAGE then luacs = pkg.ModVersion end
  end
  -- AssemblyInfo is the game's own build info now (the plugin no longer replaces the game), so
  -- its git revision is only logged.
  local okRev, rev = pcall(function()
    LuaUserData.RegisterType('AssemblyInfo')
    return LuaUserData.CreateStatic('AssemblyInfo').GitRevision
  end)
  return { game = v.Major .. '.' .. v.Minor .. '.' .. v.Build .. '.' .. v.Revision,
           luacs = tostring(luacs or ''), rev = okRev and tostring(rev) or '?' }
end

local function dlcDir()
  local ok, d = pcall(function()
    LuaUserData.RegisterType('Barotrauma.ContentPackage')
    return LuaUserData.CreateStatic('Barotrauma.ContentPackage').DlcDir
  end)
  return ok and d or 'DLC'
end

-- The Home & Harbor plugin types resolve only while its code is loaded (LuaCs searches the
-- plugin load contexts; RegisterType throws for an unknown type).
local function hhTypesLoaded()
  for _, name in ipairs(version.HH_TYPES) do
    if not pcall(LuaUserData.RegisterType, name) then return false end
  end
  return true
end

local function versionOff(why)
  return false, '[CrewSwap] OFF: version mismatch (' .. tostring(why) .. ')',
    "[CrewSwap] CrewSwap is off until it's updated for this game version (" .. tostring(why) .. ').'
end

-- Returns ok, offConsole, offChat, warning.
local function checkStart()
  if CSActive ~= true then return false, version.SANDBOX_OFF, version.SANDBOX_CHAT end
  local okPk, packages = pcall(enabledPackages)
  if not okPk then
    local why = 'cannot list the enabled content packages: ' .. tostring(packages)
    return false, '[CrewSwap] OFF: ' .. why, '[CrewSwap] CrewSwap is off (' .. why .. ').'
  end
  local okRead, found = pcall(readVersions, packages)
  if not okRead then return versionOff('version read failed: ' .. tostring(found)) end
  print('[CrewSwap] running on game ' .. found.game .. ' (rev ' .. found.rev .. '), LuaCs '
    .. (found.luacs ~= '' and found.luacs or 'unknown'))
  CS.versions = found
  local okVer, why, warn = version.compare(found, { game = build.EXPECT_GAME, luacs = build.EXPECT_LUACS })
  if not okVer then return versionOff(why) end
  -- DLC mode is decided once, here: joining clients must own every enabled DLC, and the DLC's
  -- code can't be swapped in or out without a restart.
  local root = dlcDir()
  local hh
  for _, pkg in ipairs(packages) do
    local okC, kind = pcall(version.classify, pkg, root)
    if not okC then
      return false, version.DLC_ERROR_OFF .. ' (' .. tostring(pkg.Name) .. '): ' .. tostring(kind),
        version.DLC_ERROR_CHAT, warn
    end
    if kind == 'unknown-dlc' then
      return false, version.UNKNOWN_DLC_OFF .. ' (' .. tostring(pkg.Name) .. ')', version.unknownDlcChat(pkg.Name), warn
    end
    if kind == 'homeharbor' then hh = pkg end
  end
  local typesOk = hhTypesLoaded()
  if hh and not typesOk then return false, version.HH_NOT_LOADED, version.HH_NOT_LOADED_CHAT, warn end
  if typesOk and not hh then return false, version.HH_NO_PACKAGE, version.HH_NO_PACKAGE_CHAT, warn end
  if hh then
    local v = tostring(hh.ModVersion or '')
    CS.dlc = { homeHarbor = true, version = v, name = tostring(hh.Name) }
    CS.versions.homeHarbor = v
    print('[CrewSwap] Home & Harbor DLC ' .. (v ~= '' and v or 'unknown') .. ' enabled')
    local dlcWarn = version.compareDlc(v, build.EXPECT_HH)
    if dlcWarn then print(dlcWarn) end
  else
    CS.dlc = { homeHarbor = false }
    print('[CrewSwap] no DLC enabled')
  end
  return true, nil, nil, warn
end

local okStart, offConsole, offChat, luacsWarning = checkStart()
if luacsWarning then print(luacsWarning) end
if not okStart then
  CS.active = false
  print(offConsole)
  Hook.Add('roundStart', 'crewswap.versionoff', function()
    Game.SendMessage(offChat, ChatMessageType.Server)
  end)
  return
end
CS.versionOk = true
print('[CrewSwap] save folder: ' .. tostring(Game.SaveFolder))

-- Active = right version, not locked down, a multiplayer campaign, and not Ironman.
-- Patches stay installed for the server's lifetime (CrewSwap never removes them), so every callback
-- checks CS.active; this recomputes it.
LuaUserData.RegisterType('Barotrauma.MultiPlayerCampaign')
local ironmanNotified = false
-- `campaign` overrides Game.GameSession.Campaign (unset while a campaign is still loading).
function CS.recomputeActive(campaign)
  local ok, mp, ironman = pcall(function()
    local gs = Game.GameSession
    campaign = campaign or (gs and gs.Campaign)
    local isMp = campaign ~= nil and LuaUserData.IsTargetType(campaign, 'Barotrauma.MultiPlayerCampaign')
    return isMp, Game.ServerSettings.IronmanModeActive == true
  end)
  if not ok then
    CS.active, CS.campaignOk = false, false
    print('[CrewSwap] recomputeActive error: ' .. tostring(mp))
    return false
  end
  -- campaignOk ignores lockdowns: the identity layer keeps writing the ids and records it already
  -- holds while locked down, or the next vanilla save would drop them for good.
  CS.campaignOk = CS.versionOk and mp and not ironman
  CS.active = CS.campaignOk and not CS.lockdown
  if mp and ironman and not ironmanNotified then
    ironmanNotified = true
    Game.SendMessage('[CrewSwap] CrewSwap is off in Ironman campaigns.', ChatMessageType.Server)
  end
  return CS.active
end

Hook.Add('roundStart', 'crewswap.active', function()
  ironmanNotified = false   -- the Ironman notice goes out once per round
  print('[CrewSwap] round start, active: ' .. tostring(CS.recomputeActive()))
end)

-- Load the server modules in dependency order; ones that don't exist yet are skipped.
local MODULES = { 'game', 'patch', 'selftest', 'spawn', 'identity', 'switch', 'offline', 'presence',
  'roundend', 'death', 'crewdown', 'safety', 'admin', 'dlc' }
local loaded = {}
for _, name in ipairs(MODULES) do
  local mod = 'crewswap.server.' .. name
  local ok, err = pcall(require, mod)
  if ok then
    loaded[#loaded + 1] = name
  elseif not tostring(err):find("module '" .. mod .. "' not found", 1, true) then
    CS.fail('loading ' .. mod .. ': ' .. tostring(err))
  end
end
print('[CrewSwap] modules loaded: ' .. table.concat(loaded, ', '))
require('crewswap.server.patch').summary()

CS.recomputeActive()
print('[CrewSwap] active: ' .. tostring(CS.active))

if File.Exists(Game.SaveFolder .. '/CrewSwap/selftest') then
  Timer.Wait(function() require('crewswap.server.selftest').run() end, 1000)
end
