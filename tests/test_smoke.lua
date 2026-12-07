local function read(path)
  local f = assert(io.open(path, 'r')); local s = f:read('*a'); f:close(); return s
end

return {
 ['build module loads and has expectations'] = function(t)
   local b = require('crewswap.shared.build')
   t.eq(b.EXPECT_GAME, '1.15.34'); t.eq(b.EXPECT_LUACS, '1.0.122'); t.eq(b.EXPECT_HH, '1.28.1'); t.ok(type(b.BUILD) == 'string')
 end,
 ['filelist targets the expected game and keeps the LuaCs dependency optional'] = function(t)
   local b = require('crewswap.shared.build')
   local s = read('mod/CrewSwap/filelist.xml')
   local gv = s:match('gameversion="([^"]+)"')
   t.ok(gv ~= nil and gv:sub(1, #b.EXPECT_GAME) == b.EXPECT_GAME, 'gameversion ' .. tostring(gv))
   local dep = s:match('<Dependency[^>]*/>')
   t.ok(dep ~= nil, 'no <Dependency> on LuaCs')
   t.ok(dep:find('names="LuaCsForBarotrauma"', 1, true)); t.ok(dep:find('ids="2559634234"', 1, true))
   -- a hard dependency makes vanilla refuse to enable CrewSwap for a player without LuaCs
   t.ok(dep:find('isoptional="true"', 1, true), 'the LuaCs dependency must be optional')
   t.ok(not s:find('isoptional="false"', 1, true))
 end,
}
