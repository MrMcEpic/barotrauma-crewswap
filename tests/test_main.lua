-- server/main.lua start-up gate: sandbox, game/LuaCs versions, DLC. Runs the real file with fakes.
local V = require('crewswap.core.version')

local MODULES = { 'game', 'patch', 'selftest', 'spawn', 'identity', 'switch', 'offline', 'presence',
  'roundend', 'death', 'crewdown', 'safety', 'admin', 'dlc' }

local function pkg(name, version, o, o2)
  local p = { Name = name, ModVersion = version, Dir = 'LocalMods/' .. name, CheckSteamAppOwnership = false }
  for k, x in pairs(o or {}) do p[k] = x end
  for k, x in pairs(o2 or {}) do p[k] = x end
  return p
end

-- The Home & Harbor DLC package, with the values of DLC/Home & Harbor/filelist.xml.
local function HH(o)
  return pkg('Home & Harbor Expansion', '1.28.1.0', { Dir = 'DLC/Home & Harbor', CheckSteamAppOwnership = true,
    SteamDlcAppId = 'Some<AppId>(3714450)' }, o)
end
local function merge(a, b) for k, x in pairs(b or {}) do a[k] = x end return a end

-- o: csActive, game {maj,min,build,rev}, packages (array), packagesThrow, gitRevision,
--    dlcTypes (the HomeAndHarbor.* types resolve), dlcDir (ContentPackage.DlcDir)
local function boot(o)
  o = o or {}
  local env = { lines = {}, chat = {}, hooks = {}, modulesLoaded = 0 }
  _G.SERVER = true
  _G.CS = nil
  _G.CSActive = o.csActive
  if o.csActive == nil then _G.CSActive = true end
  _G.ChatMessageType = { Server = 'server' }
  _G.Hook = { Add = function(name, id, fn) env.hooks[#env.hooks + 1] = { name = name, id = id, fn = fn } end }
  local g = o.game or { 1, 15, 34, 1 }
  env.registered = {}
  _G.LuaUserData = {
    RegisterType = function(name)
      env.registered[#env.registered + 1] = name
      if tostring(name):find('^HomeAndHarbor%.') and not o.dlcTypes then
        error('tried to register a type that doesn\'t exist: ' .. tostring(name) .. '.')
      end
      return {}
    end,
    IsTargetType = function() return false end,
    CreateStatic = function(name)
      if name == 'Barotrauma.GameMain' then
        return { Version = { Major = g[1], Minor = g[2], Build = g[3], Revision = g[4] } }
      elseif name == 'Barotrauma.ContentPackage' then
        return { DlcDir = o.dlcDir or 'DLC' }
      elseif name == 'AssemblyInfo' then
        if o.gitRevision == false then error('no AssemblyInfo') end
        return { GitRevision = o.gitRevision or '9a0a459131' }
      end
      error('unexpected CreateStatic ' .. tostring(name))
    end,
  }
  local packages = o.packages or { pkg('LuaCsForBarotrauma', '1.0.122'), pkg('CrewSwap', '0.1.0') }
  _G.Game = {
    SaveFolder = '/save', GameSession = nil, ServerSettings = { IronmanModeActive = false },
    SendMessage = function(text) env.chat[#env.chat + 1] = text end,
    GetEnabledContentPackages = function()
      if o.packagesThrow then error('boom') end
      return packages
    end,
  }
  _G.File = { Exists = function() return false end }
  _G.Timer = { Wait = function() end }
  for _, name in ipairs(MODULES) do
    package.loaded['crewswap.server.' .. name] = { summary = function() env.modulesLoaded = env.modulesLoaded + 1 end }
  end
  local realPrint = print
  print = function(s) env.lines[#env.lines + 1] = tostring(s) end
  local ok, err = pcall(dofile, 'mod/CrewSwap/Lua/crewswap/server/main.lua')
  print = realPrint
  for _, name in ipairs(MODULES) do package.loaded['crewswap.server.' .. name] = nil end
  assert(ok, err)
  env.CS = _G.CS
  function env.has(text)
    for _, l in ipairs(env.lines) do if l:find(text, 1, true) then return true end end
    return false
  end
  function env.roundStart()
    for _, h in ipairs(env.hooks) do if h.name == 'roundStart' then h.fn() end end
  end
  return env
end

return {
 ['main: sandboxed server goes OFF with the sandbox text, not version mismatch'] = function(t)
   local e = boot({ csActive = false })
   t.ok(e.has(V.SANDBOX_OFF), 'sandbox console line')
   t.ok(not e.has('version mismatch'), 'no version mismatch line')
   t.eq(e.CS.versionOk, false); t.eq(e.CS.active, false)
   t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(#e.chat, 1); t.eq(e.chat[1], V.SANDBOX_CHAT)
 end,
 ['main: sandbox text names the setting, the file and that players do not need it'] = function(t)
   t.ok(V.SANDBOX_OFF:find('DisableLuaSandbox=true', 1, true))
   t.ok(V.SANDBOX_OFF:find('Data/Mods/LuaCsForBarotrauma/SettingsData.xml', 1, true))
   t.ok(V.SANDBOX_OFF:find('OFF:', 1, true))
   t.ok(V.SANDBOX_CHAT:find("Players don't need", 1, true) or V.SANDBOX_OFF:find("Players don't need", 1, true))
 end,
 ['main: game mismatch is a version mismatch'] = function(t)
   local e = boot({ game = { 1, 15, 35, 0 } })
   t.ok(e.has('[CrewSwap] OFF: version mismatch (game 1.15.35.0)'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(#e.chat, 1); t.ok(e.chat[1]:find('game 1.15.35.0', 1, true))
 end,
 ['main: right versions log game, rev and LuaCs and load the modules'] = function(t)
   local e = boot()
   t.ok(e.has('[CrewSwap] running on game 1.15.34.1 (rev 9a0a459131), LuaCs 1.0.122'), table.concat(e.lines, '\n'))
   t.ok(not e.has('WARNING'))
   t.ok(not e.has('OFF:'))
   t.eq(e.CS.versionOk, true); t.eq(e.modulesLoaded, 1)
 end,
 ['main: missing LuaCs package warns unknown and carries on'] = function(t)
   local e = boot({ packages = { pkg('CrewSwap', '0.1.0') } })
   t.ok(e.has('running on unknown'), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, true); t.eq(e.modulesLoaded, 1)
 end,
 ['main: other LuaCs package version warns and carries on'] = function(t)
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.130') } })
   t.ok(e.has('built for LuaCs 1.0.122, running on 1.0.130'))
   t.eq(e.CS.versionOk, true)
 end,
 ['main: unreadable git revision is only logged as ?'] = function(t)
   local e = boot({ gitRevision = false })
   t.ok(e.has('(rev ?)')); t.eq(e.CS.versionOk, true)
 end,
 ['main: no DLC -> active, vanilla mode, "no DLC" line'] = function(t)
   local e = boot()
   t.ok(e.has('[CrewSwap] no DLC enabled'), table.concat(e.lines, '\n'))
   t.ok(not e.has('Home & Harbor'))
   t.eq(e.CS.versionOk, true); t.eq(e.modulesLoaded, 1)
   t.eq(e.CS.dlc.homeHarbor, false)
   t.eq(e.CS.versions.homeHarbor, nil)
 end,
 ['main: Home & Harbor with its code loaded -> active, DLC mode'] = function(t)
   local e = boot({ dlcTypes = true, packages = { pkg('LuaCsForBarotrauma', '1.0.122'), HH() } })
   t.ok(e.has('[CrewSwap] Home & Harbor DLC 1.28.1.0 enabled'), table.concat(e.lines, '\n'))
   t.ok(not e.has('OFF:')); t.ok(not e.has('WARNING'))
   t.eq(e.CS.versionOk, true); t.eq(e.modulesLoaded, 1)
   t.eq(e.CS.dlc.homeHarbor, true); t.eq(e.CS.dlc.version, '1.28.1.0')
   t.eq(e.CS.dlc.name, 'Home & Harbor Expansion'); t.eq(e.CS.versions.homeHarbor, '1.28.1.0')
   local seen = {}
   for _, n in ipairs(e.registered) do seen[n] = true end
   t.ok(seen['HomeAndHarbor.Plugin']); t.ok(seen['HomeAndHarbor.OutpostDwellerManager'])
   t.ok(not e.has('no DLC enabled'))
 end,
 ['main: Home & Harbor enabled but its code is not loaded -> OFF'] = function(t)
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.122'), HH() } })
   t.ok(e.has(V.HH_NOT_LOADED), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(e.chat[1], V.HH_NOT_LOADED_CHAT)
 end,
 ['main: an unknown DLC goes OFF, alone and next to Home & Harbor'] = function(t)
   local other = pkg('Deep Trouble', '1.0.0.0', { Dir = 'DLC/Deep Trouble', CheckSteamAppOwnership = true })
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.122'), other } })
   t.ok(e.has(V.UNKNOWN_DLC_OFF .. ' (Deep Trouble)'), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(e.chat[1], '[CrewSwap] CrewSwap is off: the DLC Deep Trouble is not supported yet.')
   local e2 = boot({ dlcTypes = true, packages = { pkg('LuaCsForBarotrauma', '1.0.122'), HH(), other } })
   t.ok(e2.has(V.UNKNOWN_DLC_OFF), table.concat(e2.lines, '\n'))
   t.eq(e2.CS.versionOk, false); t.eq(e2.modulesLoaded, 0)
   local e3 = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.122'), pkg('X', '1', { Dir = 'DLC/X' }) } })
   t.ok(e3.has(V.UNKNOWN_DLC_OFF .. ' (X)')); t.eq(e3.CS.versionOk, false)
 end,
 ['main: a local mod named like Home & Harbor is not a DLC'] = function(t)
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.122'),
     pkg('Home & Harbor Expansion', '1.28.1.0', { Dir = 'LocalMods/Home & Harbor' }) } })
   t.ok(e.has('[CrewSwap] no DLC enabled'), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, true); t.eq(e.CS.dlc.homeHarbor, false)
 end,
 ['main: another Home & Harbor version only warns'] = function(t)
   local e = boot({ dlcTypes = true, packages = { pkg('LuaCsForBarotrauma', '1.0.122'), HH({ ModVersion = '1.29.0.0' }) } })
   t.ok(e.has('[CrewSwap] WARNING: built for Home & Harbor 1.28.1, running on 1.29.0.0; continuing'), table.concat(e.lines, '\n'))
   t.ok(not e.has('OFF:'))
   t.eq(e.CS.versionOk, true); t.eq(e.CS.dlc.homeHarbor, true)
 end,
 ['main: Windows paths (backslash Dir and DlcDir) still classify Home & Harbor'] = function(t)
   local e = boot({ dlcTypes = true, dlcDir = 'C:\\Game\\DLC', packages = { pkg('LuaCsForBarotrauma', '1.0.122'),
     HH({ Dir = 'C:\\Game\\DLC\\Home & Harbor', SteamDlcAppId = false, CheckSteamAppOwnership = false }) } })
   t.ok(e.has('[CrewSwap] Home & Harbor DLC 1.28.1.0 enabled'), table.concat(e.lines, '\n'))
   t.eq(e.CS.dlc.homeHarbor, true)
 end,
 ['main: Home & Harbor types without an enabled package -> OFF (detectors disagree)'] = function(t)
   local e = boot({ dlcTypes = true })
   t.ok(e.has(V.HH_NO_PACKAGE), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
 end,
 ['main: a package that cannot be classified fails closed'] = function(t)
   local bad = setmetatable({ Name = 'Weird' }, { __index = function(_, k)
     if k == 'CheckSteamAppOwnership' then error('cannot read') end end })
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.122'), bad } })
   t.ok(e.has(V.DLC_ERROR_OFF), table.concat(e.lines, '\n'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
 end,
 ['main: a package list that cannot be read fails closed'] = function(t)
   local e = boot({ packagesThrow = true })
   t.ok(e.has('OFF:')); t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
 end,
 ['main: classify is pure'] = function(t)
   local function c(p, root) return V.classify(merge({ CheckSteamAppOwnership = false, Name = 'X', Dir = 'LocalMods/X' }, p), root or 'DLC') end
   t.eq(c({}), 'none')
   t.eq(c({ Dir = 'LocalMods/DLCthing' }), 'none')
   t.eq(c({ Dir = 'DLCthing/x' }), 'none')
   t.eq(c({ CheckSteamAppOwnership = true }), 'unknown-dlc')
   t.eq(c({ Dir = 'DLC/X' }), 'unknown-dlc')
   t.eq(c({ Dir = '/opt/game/DLC/H' }, '/opt/game/DLC'), 'unknown-dlc')
   -- the app id alone, whatever the name and folder
   t.eq(c({ CheckSteamAppOwnership = true, SteamDlcAppId = 3714450 }), 'homeharbor')
   t.eq(c({ CheckSteamAppOwnership = true, SteamDlcAppId = 'Some<AppId>(3714450)' }), 'homeharbor')
   t.eq(c({ CheckSteamAppOwnership = true, SteamDlcAppId = 'Some<AppId>(37144501)' }), 'unknown-dlc')
   t.eq(c({ CheckSteamAppOwnership = true, SteamDlcAppId = 'None<AppId>' }), 'unknown-dlc')
   -- the name + folder fallback (case-insensitive folder, either slash)
   t.eq(c({ Name = 'Home & Harbor Expansion', Dir = 'DLC/Home & Harbor' }), 'homeharbor')
   t.eq(c({ Name = 'Home & Harbor Expansion', Dir = 'DLC\\HOME & HARBOR\\' }), 'homeharbor')
   t.eq(c({ Name = 'Home & Harbor Expansion', Dir = 'DLC/Other' }), 'unknown-dlc')
   t.eq(c({ Name = 'Home and Harbor', Dir = 'DLC/Home & Harbor' }), 'unknown-dlc')
   -- an unreadable app id only loses that match
   local p = setmetatable({ CheckSteamAppOwnership = true, Name = 'Home & Harbor Expansion', Dir = 'DLC/Home & Harbor' },
     { __index = function(_, k) if k == 'SteamDlcAppId' then error('no converter') end end })
   t.eq(V.classify(p, 'DLC'), 'homeharbor')
   -- isDlcPackage stays the DLC test
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = 'DLC\\Home & Harbor' }, 'DLC'), true)
 end,
 ['main: compareDlc warns only on another version'] = function(t)
   t.eq(V.compareDlc('1.28.1.0', '1.28.1'), nil)
   t.eq(V.compareDlc('1.28.1', '1.28.1'), nil)
   t.ok(V.compareDlc('1.28.10.0', '1.28.1'):find('running on 1.28.10.0', 1, true))
   t.ok(V.compareDlc('', '1.28.1'):find('running on unknown', 1, true))
   t.ok(V.compareDlc(nil, '1.28.1'):find('running on unknown', 1, true))
 end,
}
