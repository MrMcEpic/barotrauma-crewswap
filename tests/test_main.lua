-- server/main.lua start-up gate: sandbox, game/LuaCs versions, DLC. Runs the real file with fakes.
local V = require('crewswap.core.version')

local MODULES = { 'game', 'patch', 'selftest', 'spawn', 'identity', 'switch', 'offline', 'presence',
  'roundend', 'death', 'crewdown', 'safety', 'admin' }

local function pkg(name, version, o)
  local p = { Name = name, ModVersion = version, Dir = 'LocalMods/' .. name, CheckSteamAppOwnership = false }
  for k, x in pairs(o or {}) do p[k] = x end
  return p
end

-- o: csActive, game {maj,min,build,rev}, packages (array), packagesThrow, gitRevision
local function boot(o)
  o = o or {}
  local env = { lines = {}, chat = {}, hooks = {}, modulesLoaded = 0 }
  _G.SERVER = true
  _G.CS = nil
  _G.CSActive = o.csActive
  if o.csActive == nil then _G.CSActive = true end
  _G.ChatMessageType = { Server = 'server' }
  _G.Hook = { Add = function(name, id, fn) env.hooks[#env.hooks + 1] = { name = name, id = id, fn = fn } end }
  local g = o.game or { 1, 15, 33, 2 }
  _G.LuaUserData = {
    RegisterType = function() end,
    IsTargetType = function() return false end,
    CreateStatic = function(name)
      if name == 'Barotrauma.GameMain' then
        return { Version = { Major = g[1], Minor = g[2], Build = g[3], Revision = g[4] } }
      elseif name == 'AssemblyInfo' then
        if o.gitRevision == false then error('no AssemblyInfo') end
        return { GitRevision = o.gitRevision or '9a0a459131' }
      end
      error('unexpected CreateStatic ' .. tostring(name))
    end,
  }
  local packages = o.packages or { pkg('LuaCsForBarotrauma', '1.0.121'), pkg('CrewSwap', '0.1.0') }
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
   local e = boot({ game = { 1, 15, 34, 0 } })
   t.ok(e.has('[CrewSwap] OFF: version mismatch (game 1.15.34.0)'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(#e.chat, 1); t.ok(e.chat[1]:find('game 1.15.34.0', 1, true))
 end,
 ['main: right versions log game, rev and LuaCs and load the modules'] = function(t)
   local e = boot()
   t.ok(e.has('[CrewSwap] running on game 1.15.33.2 (rev 9a0a459131), LuaCs 1.0.121'), table.concat(e.lines, '\n'))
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
   t.ok(e.has('built for LuaCs 1.0.121, running on 1.0.130'))
   t.eq(e.CS.versionOk, true)
 end,
 ['main: unreadable git revision is only logged as ?'] = function(t)
   local e = boot({ gitRevision = false })
   t.ok(e.has('(rev ?)')); t.eq(e.CS.versionOk, true)
 end,
 ['main: enabled DLC package (steam ownership check) goes OFF'] = function(t)
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.121'),
     pkg('Home & Harbor Expansion', '1.27.0.2', { CheckSteamAppOwnership = true, Dir = 'DLC/Home & Harbor' }) } })
   t.ok(e.has(V.DLC_OFF), table.concat(e.lines, '\n'))
   t.ok(e.has('Home & Harbor Expansion'))
   t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
   e.roundStart()
   t.eq(e.chat[1], V.DLC_CHAT)
 end,
 ['main: a package in the DLC folder counts as DLC'] = function(t)
   local e = boot({ packages = { pkg('LuaCsForBarotrauma', '1.0.121'), pkg('X', '1', { Dir = 'DLC/X' }) } })
   t.ok(e.has(V.DLC_OFF)); t.eq(e.CS.versionOk, false)
 end,
 ['main: a package list that cannot be read fails closed'] = function(t)
   local e = boot({ packagesThrow = true })
   t.ok(e.has('OFF:')); t.eq(e.CS.versionOk, false); t.eq(e.modulesLoaded, 0)
 end,
 ['main: isDlcPackage is pure'] = function(t)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = true, Dir = 'LocalMods/A' }, 'DLC'), true)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = 'DLC/Home & Harbor' }, 'DLC'), true)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = 'DLC\\Home & Harbor' }, 'DLC'), true)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = 'LocalMods/DLCthing' }, 'DLC'), false)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = 'DLCthing/x' }, 'DLC'), false)
   t.eq(V.isDlcPackage({ CheckSteamAppOwnership = false, Dir = '/opt/game/DLC/H' }, '/opt/game/DLC'), true)
 end,
}
