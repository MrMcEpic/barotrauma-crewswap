-- server/patch.lua against a fake Hook global; output captured from print.
local function fresh(hookPatch)
  package.loaded['crewswap.server.patch'] = nil
  _G.Hook = { Patch = hookPatch, HookMethodType = { Before = 'B', After = 'A' } }
  local lines = {}
  _G.CS = { failed = {}, fail = function(r) table.insert(_G.CS.failed, r) end }
  local P = require('crewswap.server.patch')
  local realPrint = print
  return P, lines, function(fn) print = function(s) lines[#lines + 1] = s end; local ok, e = pcall(fn); print = realPrint; assert(ok, e) end
end

local function readFile(path)
  local f = assert(io.open(path, 'r'))
  local s = f:read('*a')
  f:close()
  return s
end

local function luaFiles()
  local out = {}
  local p = io.popen('find mod -name "*.lua" | sort')
  for line in p:lines() do out[#out + 1] = line end
  p:close()
  return out
end

-- Every `P.patch(`/`P.patchFirst(` call in mod/: { id, typesArg (source text of the 4th argument) }.
local function patchCalls()
  local calls = {}
  for _, path in ipairs(luaFiles()) do
    local src = readFile(path)
    for args in src:gmatch('P%.patch%a*(%b())') do
      local inner = args:sub(2, -2)
      local id, rest = inner:match("^%s*'([^']+)'%s*,%s*'[^']*'%s*,%s*'[^']*'%s*,%s*(.*)$")
      if id ~= nil then
        local typesArg = rest:match('^(%b{})') or rest:match('^([%w_%.]+)')
        calls[#calls + 1] = { id = id, types = typesArg, file = path }
      end
    end
  end
  return calls
end

return {
 ['patch with types passes them and counts ok'] = function(t)
   local got
   local P, _, quiet = fresh(function(...) got = { ... } end)
   local fn = function() end
   quiet(function() t.eq(P.patch('id1', 'C', 'M', { 'System.Int32' }, fn, 'A'), true) end)
   t.eq(#got, 6); t.eq(got[1], 'id1'); t.eq(got[4][1], 'System.Int32'); t.eq(got[5], fn); t.eq(got[6], 'A')
   t.eq(P.ok, 1); t.eq(P.failed, 0)
 end,
 ['an empty type list is passed through as a table (zero-parameter method)'] = function(t)
   local got
   local P, _, quiet = fresh(function(...) got = { ... } end)
   quiet(function() t.eq(P.patch('id0', 'C', 'M', {}, function() end, 'B'), true) end)
   t.eq(#got, 6); t.eq(type(got[4]), 'table'); t.eq(#got[4], 0)
 end,
 ['allow-listed untyped patch omits the type list'] = function(t)
   local got
   local P, _, quiet = fresh(function(...) got = { ... } end)
   local fn = function() end
   quiet(function() t.eq(P.patch('crewswap.takeover', 'C', 'M', nil, fn, 'B'), true) end)
   t.eq(#got, 5); t.eq(got[4], fn); t.eq(got[5], 'B')
   t.eq(#CS.failed, 0)
 end,
 ['untyped patch outside UNTYPED_OK fails closed without calling Hook.Patch'] = function(t)
   local called = false
   local P, _, quiet = fresh(function() called = true end)
   quiet(function() t.eq(P.patch('crewswap.new', 'C', 'M', nil, function() end, 'B'), false) end)
   t.eq(called, false); t.eq(P.failed, 1); t.eq(P.ok, 0)
   t.ok(tostring(P.errors['crewswap.new']):find('untyped', 1, true))
   t.eq(#CS.failed, 1); t.ok(CS.failed[1]:find('crewswap.new', 1, true))
 end,
 ['UNTYPED_OK lists only the interface-parameter methods'] = function(t)
   local P = fresh(function() end)
   t.eq(table.concat(P.UNTYPED_OK, ','), 'crewswap.safety.revert,crewswap.endgame,crewswap.offline.endgame,crewswap.takeover')
 end,
 ['when defaults to Before'] = function(t)
   local got
   local P, _, quiet = fresh(function(...) got = { ... } end)
   quiet(function() P.patch('id3', 'C', 'M', {}, function() end) end)
   t.eq(got[6], 'B')
 end,
 ['failure is counted, recorded and fails the mod'] = function(t)
   local P, _, quiet = fresh(function() error('ambiguous method signature') end)
   quiet(function() t.eq(P.patch('bad', 'C', 'M', {}, function() end, 'B'), false) end)
   t.eq(P.failed, 1); t.eq(P.ok, 0)
   t.ok(tostring(P.errors['bad']):find('ambiguous', 1, true))
   t.eq(#CS.failed, 1); t.ok(CS.failed[1]:find('bad', 1, true))
 end,
 ['summary prints ok/total'] = function(t)
   local n = 0
   local P, lines, quiet = fresh(function() n = n + 1; if n == 2 then error('x') end end)
   quiet(function()
     P.patch('a', 'C', 'M', {}, function() end); P.patch('b', 'C', 'M', {}, function() end)
     P.patch('c', 'C', 'M', {}, function() end); P.summary()
   end)
   t.eq(lines[#lines], '[CrewSwap] patches installed: 2/3')
 end,
 ['summary with no patches is 0/0'] = function(t)
   local P, lines, quiet = fresh(function() end)
   quiet(function() P.summary() end)
   t.eq(lines[#lines], '[CrewSwap] patches installed: 0/0')
 end,
 ['patchFirst uses the first signature that resolves'] = function(t)
   local tried = {}
   local P, _, quiet = fresh(function(id, c, m, types) tried[#tried + 1] = types[1]; if types[1] == 'A' then error('invalid parameter type') end end)
   quiet(function()
     local ok, i = P.patchFirst('pf', 'C', 'M', { { 'A' }, { 'B' } }, function() end, 'B')
     t.eq(ok, true); t.eq(i, 2)
   end)
   t.eq(table.concat(tried, ','), 'A,B'); t.eq(P.ok, 1); t.eq(P.failed, 0); t.eq(P.picked.pf, 2); t.eq(#CS.failed, 0)
 end,
 ['patchFirst fails closed when no signature resolves'] = function(t)
   local P, _, quiet = fresh(function(id, c, m, types) error('no ' .. types[1]) end)
   quiet(function() t.eq(P.patchFirst('pf2', 'C', 'M', { { 'A' }, { 'B' } }, function() end), false) end)
   t.eq(P.failed, 1); t.ok(P.errors.pf2:find('no A', 1, true)); t.ok(P.errors.pf2:find('no B', 1, true))
   t.eq(#CS.failed, 1)
 end,
 ['lint: every patch in mod/ is typed unless allow-listed'] = function(t)
   local P = fresh(function() end)
   local ok = {}
   for _, id in ipairs(P.UNTYPED_OK) do ok[id] = true end
   local calls = patchCalls()
   t.ok(#calls >= 30, 'found only ' .. #calls .. ' patch calls')
   local untyped = {}
   for _, c in ipairs(calls) do
     t.ok(c.types ~= nil, 'could not read the types of ' .. c.id .. ' in ' .. c.file)
     if c.types == 'nil' then
       t.ok(ok[c.id], c.id .. ' (' .. c.file .. ') is untyped but not in P.UNTYPED_OK')
       untyped[c.id] = true
     end
   end
   for id in pairs(ok) do t.ok(untyped[id], id .. ' is in UNTYPED_OK but no longer untyped') end
 end,
 ['lint: the patch call count matches the P.patch occurrences'] = function(t)
   local n = 0
   for _, path in ipairs(luaFiles()) do
     if not path:find('server/patch.lua', 1, true) then
       for _ in readFile(path):gmatch('P%.patch%a*%(') do n = n + 1 end
     end
   end
   t.eq(#patchCalls(), n, 'some P.patch calls are not in the id/class/method form the lint reads')
 end,
 ['lint: nothing patches SaveUtil or another LuaCs-prohibited type'] = function(t)
   for _, path in ipairs(luaFiles()) do
     local src = readFile(path)
     for _, bad in ipairs({ 'Barotrauma.SaveUtil', 'Barotrauma.IO', 'Barotrauma.ToolBox', 'Barotrauma.Steam.',
                            'Barotrauma.ContentPackageManager', 'Barotrauma.Lua', 'Barotrauma.Cs' }) do
       for args in src:gmatch('P%.patch%a*(%b())') do
         local class = args:match("^%(%s*'[^']+'%s*,%s*'([^']*)'")
         t.ok(class == nil or class:sub(1, #bad) ~= bad, path .. ' patches ' .. tostring(class))
       end
       for args in src:gmatch('Hook%.Patch(%b())') do
         local class = args:match("^%(%s*'[^']+'%s*,%s*'([^']*)'")
         t.ok(class == nil or class:sub(1, #bad) ~= bad, path .. ' patches ' .. tostring(class))
       end
     end
   end
 end,
 ['lint: the patch-zeroarg selftest covers every {} patch'] = function(t)
   package.loaded['crewswap.server.selftest'] = nil
   local ST = require('crewswap.server.selftest')
   local want, got = {}, {}
   for _, id in ipairs(ST.ZERO_ARG) do want[id] = true end
   for _, c in ipairs(patchCalls()) do
     if c.types and c.types:match('^{%s*}$') then got[c.id] = true; t.ok(want[c.id], c.id .. ' is {} but not in ZERO_ARG') end
   end
   for id in pairs(want) do t.ok(got[id], id .. ' is in ZERO_ARG but not a {} patch') end
 end,
}
