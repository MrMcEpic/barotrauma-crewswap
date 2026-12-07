local v = require('crewswap.core.version')
-- luacs = the LuaCsForBarotrauma package modversion (filelist.xml modversion), compared exactly.
local E = { game='1.15.34', luacs='1.0.122' }
local WARN_OTHER = '[CrewSwap] WARNING: built for LuaCs 1.0.122, running on 1.0.121; continuing (patch audit and boot probes still guard)'
local WARN_UNKNOWN = '[CrewSwap] WARNING: built for LuaCs 1.0.122, running on unknown; continuing (patch audit and boot probes still guard)'
return {
 ['exact versions pass without a warning'] = function(t)
   local ok, why, warn = v.compare({game='1.15.34.1', luacs='1.0.122'}, E); t.eq(ok, true); t.eq(why, nil); t.eq(warn, nil) end,
 ['other game revision passes'] = function(t)
   local ok, _, warn = v.compare({game='1.15.34.7', luacs='1.0.122'}, E); t.eq(ok, true); t.eq(warn, nil) end,
 ['newer game fails with reason'] = function(t)
   local ok, why = v.compare({game='1.15.35.0', luacs='1.0.122'}, E); t.eq(ok, false); t.eq(why, 'game 1.15.35.0') end,
 ['previous game (1.15.33) fails with reason'] = function(t)
   local ok, why = v.compare({game='1.15.33.2', luacs='1.0.122'}, E); t.eq(ok, false); t.eq(why, 'game 1.15.33.2') end,
 ['old game fails with reason'] = function(t)
   local ok, why = v.compare({game='1.13.5.0', luacs='1.0.122'}, E); t.eq(ok, false); t.eq(why, 'game 1.13.5.0') end,
 ['other luacs passes with a warning'] = function(t)
   local ok, why, warn = v.compare({game='1.15.34.1', luacs='1.0.121'}, E); t.eq(ok, true); t.eq(why, nil); t.eq(warn, WARN_OTHER) end,
 ['luacs is not a prefix match'] = function(t)
   local ok, _, warn = v.compare({game='1.15.34.1', luacs='1.0.12'}, E); t.eq(ok, true)
   t.ok(warn and warn:find('running on 1.0.12;', 1, true), warn)
   local _, _, warn2 = v.compare({game='1.15.34.1', luacs='1.0.1220'}, E)
   t.ok(warn2 and warn2:find('running on 1.0.1220;', 1, true), warn2) end,
 ['missing luacs passes with an unknown warning'] = function(t)
   local ok, _, warn = v.compare({game='1.15.34.1', luacs=''}, E); t.eq(ok, true); t.eq(warn, WARN_UNKNOWN) end,
 ['dotted boundary: 1.15.340 fails'] = function(t)
   local ok, why = v.compare({game='1.15.340.0', luacs='1.0.122'}, E); t.eq(ok, false); t.eq(why, 'game 1.15.340.0') end,
 ['bare expected version passes'] = function(t) t.ok(v.compare({game='1.15.34', luacs='1.0.122'}, E)) end,
 ['non-string fields'] = function(t)
   t.eq((v.compare({game=nil, luacs='1.0.122'}, E)), false)
   local ok, _, warn = v.compare({game='1.15.34.1', luacs=nil}, E); t.eq(ok, true); t.eq(warn, WARN_UNKNOWN) end,
 ['game mismatch wins over a luacs mismatch (no warning)'] = function(t)
   local ok, why, warn = v.compare({game='1.16.0.0', luacs='1.0.121'}, E); t.eq(ok, false); t.eq(why, 'game 1.16.0.0'); t.eq(warn, nil) end,
}
