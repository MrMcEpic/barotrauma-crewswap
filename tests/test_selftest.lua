-- server/selftest.lua runner semantics (the built-in checks need the game and are not run here).
local function fresh()
  package.loaded['crewswap.server.selftest'] = nil
  local S = require('crewswap.server.selftest')
  S.checks, S.order = {}, {}   -- drop the built-in game checks
  return S
end
local function capture(fn)
  local lines, realPrint = {}, print
  print = function(s) lines[#lines + 1] = s end
  local ok, e = pcall(fn); print = realPrint; assert(ok, e)
  return lines
end

return {
 ['pass, fail, error and skip lines in registration order'] = function(t)
   local S = fresh()
   S.add('one', function() return true end)
   S.add('two', function() return false, 'not a number' end)
   S.add('three', function() error('boom', 0) end)
   S.add('four', function() return 'skip', 'not implemented yet' end)
   local lines = capture(S.run)
   t.eq(lines[1], '[CrewSwap] SELFTEST PASS one')
   t.eq(lines[2], '[CrewSwap] SELFTEST FAIL two: not a number')
   t.eq(lines[3], '[CrewSwap] SELFTEST FAIL three: boom')
   t.eq(lines[4], '[CrewSwap] SELFTEST SKIP four: not implemented yet')
   t.eq(lines[5], '[CrewSwap] SELFTEST done: 1 passed, 2 failed, 1 skipped')
 end,
 ['re-adding a name replaces the check in place'] = function(t)
   local S = fresh()
   S.add('a', function() return 'skip', 'placeholder' end)
   S.add('b', function() return true end)
   S.add('a', function() return true end)
   local lines = capture(S.run)
   t.eq(lines[1], '[CrewSwap] SELFTEST PASS a'); t.eq(lines[2], '[CrewSwap] SELFTEST PASS b'); t.eq(#lines, 3)
 end,
 ['run returns the failure count'] = function(t)
   local S = fresh()
   S.add('x', function() return nil end)
   local n; capture(function() n = S.run() end); t.eq(n, 1)
 end,
 ['built-in checks are registered'] = function(t)
   package.loaded['crewswap.server.selftest'] = nil
   local S = require('crewswap.server.selftest')
   t.eq(S.order[1], 'timing'); t.eq(S.order[2], 'enum-numbers'); t.eq(S.order[3], 'list-convert')
 end,
 ['countNamed counts methods by name'] = function(t)
   local S = fresh()
   t.eq(S.countNamed({ { Name = 'EndGame' }, { Name = 'Update' }, { Name = 'EndGame' } }, 'EndGame'), 2)
   t.eq(S.countNamed({}, 'EndGame'), 0)
 end,
 ['the port checks are registered'] = function(t)
   package.loaded['crewswap.server.selftest'] = nil
   local S = require('crewswap.server.selftest')
   for _, name in ipairs({ 'version-gate', 'dlc-mode', 'patch-zeroarg', 'patch-overloads', 'savefolder' }) do
     t.ok(S.checks[name] ~= nil, name)
   end
   t.eq(table.concat(S.ZERO_ARG, ','), 'crewswap.safety.lobby,crewswap.restore,crewswap.restore.post,crewswap.wallets.init')
 end,
 ['dlc-mode passes when the type probe agrees with CS.dlc, in both modes'] = function(t)
   local F = require('fakes')
   package.loaded['crewswap.server.selftest'] = nil
   local S = require('crewswap.server.selftest')
   local savedCS, savedLUD = _G.CS, _G.LuaUserData
   local typesLoaded
   _G.LuaUserData = { RegisterType = function(name)
     if name:find('^HomeAndHarbor%.') and not typesLoaded then error('no such type') end
     return {}
   end }
   local function run() local ok, res, why = pcall(S.checks['dlc-mode']); assert(ok, res); return res, why end
   _G.CS = {}
   F.dlc(false); typesLoaded = false; t.eq(run(), true)
   F.dlc(true); typesLoaded = true; t.eq(run(), true)
   F.dlc(true); typesLoaded = false; local r, why = run(); t.eq(r, false); t.ok(why:find('DLC mode: true', 1, true))
   F.dlc(false); typesLoaded = true; t.eq((run()), false)
   CS.dlc = nil; local r2, why2 = run(); t.eq(r2, false); t.ok(why2:find('not set', 1, true))
   _G.CS, _G.LuaUserData = savedCS, savedLUD
 end,
}
