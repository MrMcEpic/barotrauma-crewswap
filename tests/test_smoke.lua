return { ['build module loads and has expectations'] = function(t)
  local b = require('crewswap.shared.build')
  t.eq(b.EXPECT_GAME, '1.13.5'); t.eq(b.EXPECT_LUACS, 'c6e8829'); t.ok(type(b.BUILD) == 'string')
end }
