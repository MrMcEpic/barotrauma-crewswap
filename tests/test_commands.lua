local C = require('crewswap.core.commands')

return {
  ['non-command returns nil'] = function(t)
    t.eq(C.parse('hello there'), nil)
    t.eq(C.parse('!crewswapper'), nil)
    t.eq(C.parse(''), nil)
    t.eq(C.parse(nil), nil)
  end,
  ['status'] = function(t)
    t.eq(C.parse('!crewswap status').op, 'status')
    t.eq(C.parse('  !crewswap  ').op, 'status', 'bare command is status')
  end,
  ['pool own'] = function(t)
    local c = C.parse('!crewswap pool own')
    t.eq(c.op, 'pool'); t.eq(c.value, 'own')
    t.eq(C.parse('!crewswap pool shared').value, 'shared')
  end,
  ['protect off'] = function(t)
    local c = C.parse('!crewswap protect off')
    t.eq(c.op, 'protect'); t.eq(c.value, false)
    t.eq(C.parse('!crewswap protect on').value, true)
  end,
  ['offlinebots on|off'] = function(t)
    local c = C.parse('!crewswap offlinebots off')
    t.eq(c.op, 'offlinebots'); t.eq(c.value, false)
    t.eq(C.parse('!crewswap OfflineBots ON').value, true)
    local bad = C.parse('!crewswap offlinebots maybe')
    t.eq(bad.op, 'error'); t.eq(bad.text, '[CrewSwap] Usage: !crewswap offlinebots on|off')
    t.eq(C.parse('!crewswap offlinebots').op, 'error')
    t.ok(C.parse('!crewswap nope').text:find('offlinebots on|off', 1, true), 'general usage lists it')
  end,
  ['an old two-line config turns offline bots on'] = function(t)
    local d = C.configDecode('pool=own\nprotect=off\n')
    t.eq(d.offlinebots, true); t.eq(d.pool, 'own')
    t.eq(C.configDecode('offlinebots=banana\n').offlinebots, true)
    t.eq(C.DEFAULTS.offlinebots, true)
  end,
  ['status text says what happens to offline players'] = function(t)
    local on = C.statusText({ pool = 'shared', protect = true, offlinebots = true }, { active = true })
    t.ok(on:find('Offline players: AI bots.', 1, true), on)
    local off = C.statusText({ pool = 'shared', protect = true, offlinebots = false }, { active = true })
    t.ok(off:find('Offline players: not spawned.', 1, true), off)
    local old = C.statusText({ pool = 'shared', protect = true }, { active = true })
    t.ok(old:find('Offline players: AI bots.', 1, true), 'a missing key means on')
  end,
  ['check'] = function(t) t.eq(C.parse('!crewswap check').op, 'check') end,
  ['owner with quoted names'] = function(t)
    local c = C.parse('!crewswap owner "Kim Lee" "Zoë Park"')
    t.eq(c.op, 'owner'); t.eq(c.character, 'Kim Lee'); t.eq(c.player, 'Zoë Park')
    local d = C.parse('!crewswap owner Bob Alice')
    t.eq(d.character, 'Bob'); t.eq(d.player, 'Alice')
  end,
  ['bad pool value gives usage'] = function(t)
    local c = C.parse('!crewswap pool everyone')
    t.eq(c.op, 'error'); t.ok(c.text:find('!crewswap pool', 1, true), 'usage names the command')
    t.eq(C.parse('!crewswap protect maybe').op, 'error')
    t.eq(C.parse('!crewswap owner "only one"').op, 'error')
    t.eq(C.parse('!crewswap owner "unterminated Bob').op, 'error')
    t.eq(C.parse('!crewswap frobnicate').op, 'error')
  end,
  ['config round trip'] = function(t)
    local s = C.configEncode({ pool = 'own', protect = false })
    t.eq(s, 'pool=own\nprotect=off\nofflinebots=on\nowncharacters=refuse\ndwellerwallet=bank\nclaimedbots=allow\nfinalecheck=warn\n')
    local d = C.configDecode(s)
    t.eq(d.pool, 'own'); t.eq(d.protect, false); t.eq(d.offlinebots, true)
    t.eq(C.configEncode({ pool = 'shared', protect = true, offlinebots = false }), 'pool=shared\nprotect=on\nofflinebots=off\nowncharacters=refuse\ndwellerwallet=bank\nclaimedbots=allow\nfinalecheck=warn\n')
    t.eq(C.configDecode('pool=shared\nprotect=on\nofflinebots=off\n').offlinebots, false)
  end,
  ['config defaults on garbage'] = function(t)
    for _, s in ipairs({ '', 'garbage\n\x00\xff', 'pool=banana\nprotect=perhaps\n', 'pool\n=\n' }) do
      local d = C.configDecode(s)
      t.eq(d.pool, 'shared'); t.eq(d.protect, true); t.eq(d.offlinebots, true)
    end
    t.eq(C.configDecode(nil).pool, 'shared')
    local half = C.configDecode('protect=off\r\n')
    t.eq(half.protect, false); t.eq(half.pool, 'shared')
  end,
  ['status text mentions both toggles'] = function(t)
    local s = C.statusText({ pool = 'own', protect = false }, { active = true })
    t.ok(s:find('own', 1, true), 'pool'); t.ok(s:find('off', 1, true), 'protect')
    t.ok(s:find('^%[CrewSwap%]'), 'prefix')
    local d = C.statusText({ pool = 'shared', protect = true }, { active = false })
    t.ok(d:find('shared', 1, true) and d:find('on', 1, true))
    t.ok(not s:find('color'), 'no US spelling')
  end,
  ['statusText says the mod switched itself off, and why'] = function(t)
    local s = C.statusText({ pool = 'shared', protect = true }, { active = false, failReason = 'patch x failed' })
    t.ok(s:find('^%[CrewSwap%] CrewSwap is off'), s)
    t.ok(s:find('patch x failed', 1, true), s)
    t.ok(s:find('restart', 1, true), s)
    t.ok(not s:find('inactive right now', 1, true), s)
  end,
  ['findByName exact, case-insensitive, ambiguity'] = function(t)
    local list = { { name = 'Kim Lee' }, { name = 'Kim Leeson' }, { name = 'Bob' }, { name = 'bobby' } }
    t.eq(C.findByName(list, 'kim lee').name, 'Kim Lee')
    t.eq(C.findByName(list, 'Bob').name, 'Bob')
    local r, why = C.findByName(list, 'zzz'); t.eq(r, nil); t.eq(why, 'none')
    local r2, why2 = C.findByName({ { name = 'A' }, { name = 'a' } }, 'a'); t.eq(r2, nil); t.eq(why2, 'ambiguous')
    t.eq(C.findByName(list, 'Kim Leeso').name, 'Kim Leeson', 'unique prefix')
  end,
  ['Home & Harbor settings parse every choice, case-insensitively'] = function(t)
    local all = { owncharacters = { 'refuse', 'allow' }, dwellerwallet = { 'bank', 'mover', 'refuse' },
                  claimedbots = { 'allow', 'claimant' }, finalecheck = { 'warn', 'block' } }
    for key, values in pairs(all) do
      for _, v in ipairs(values) do
        local c = C.parse('!crewswap ' .. key .. ' ' .. v)
        t.eq(c.op, key); t.eq(c.value, v)
        t.eq(C.parse('!crewswap ' .. key:upper() .. ' ' .. v:upper()).value, v)
      end
      local bad = C.parse('!crewswap ' .. key .. ' maybe')
      t.eq(bad.op, 'error'); t.eq(bad.text, '[CrewSwap] Usage: !crewswap ' .. key .. ' ' .. table.concat(values, '|'))
      t.eq(C.parse('!crewswap ' .. key).op, 'error')
      t.eq(C.parse('!crewswap ' .. key .. ' ' .. values[1] .. ' extra').op, 'error')
      t.ok(C.parse('!crewswap nope').text:find(key .. ' ' .. table.concat(values, '|'), 1, true), 'general usage lists ' .. key)
    end
  end,
  ['Home & Harbor settings default to the plan defaults'] = function(t)
    t.eq(C.DEFAULTS.owncharacters, 'refuse'); t.eq(C.DEFAULTS.dwellerwallet, 'bank')
    t.eq(C.DEFAULTS.claimedbots, 'allow'); t.eq(C.DEFAULTS.finalecheck, 'warn')
    local d = C.configDecode('pool=own\nprotect=off\nofflinebots=off\n')
    t.eq(d.owncharacters, 'refuse'); t.eq(d.dwellerwallet, 'bank'); t.eq(d.claimedbots, 'allow'); t.eq(d.finalecheck, 'warn')
    t.eq(C.configDecode(nil).finalecheck, 'warn')
  end,
  ['Home & Harbor settings round trip and ignore bad words'] = function(t)
    local tg = { pool = 'shared', protect = true, offlinebots = true,
                 owncharacters = 'allow', dwellerwallet = 'refuse', claimedbots = 'claimant', finalecheck = 'block' }
    local s = C.configEncode(tg)
    t.eq(s, 'pool=shared\nprotect=on\nofflinebots=on\nowncharacters=allow\ndwellerwallet=refuse\nclaimedbots=claimant\nfinalecheck=block\n')
    local d = C.configDecode(s)
    for k, v in pairs(tg) do t.eq(d[k], v, k) end
    local g = C.configDecode('dwellerwallet=keep\nowncharacters=on\nclaimedbots=\nfinalecheck=Block\n')
    t.eq(g.dwellerwallet, 'bank'); t.eq(g.owncharacters, 'refuse'); t.eq(g.claimedbots, 'allow'); t.eq(g.finalecheck, 'warn')
    t.eq(C.configEncode({ pool = 'own', dwellerwallet = 'nonsense' }):match('dwellerwallet=(%a+)'), 'bank')
    t.eq(C.choice(nil, 'claimedbots'), 'allow')
  end,
  ['status text: Home & Harbor settings only when the DLC is on'] = function(t)
    local tg = C.defaults()
    local off = C.statusText(tg, { active = true })
    t.eq(off, '[CrewSwap] CrewSwap is active. Crew pool: shared. Home protection: on. Offline players: AI bots.')
    local off2 = C.statusText(tg, { active = true, dlc = false })
    t.eq(off2, off)
    local on = C.statusText(tg, { active = true, dlc = true })
    t.eq(on, off .. " Home & Harbor: Players' own characters to the outpost: refused."
      .. " An outpost dweller's wallet: goes to the bank."
      .. ' Claimed bots to the outpost: any manager (the claimant is told).'
      .. ' Integrity check before the finale: warns admins.')
    tg.owncharacters, tg.dwellerwallet, tg.claimedbots, tg.finalecheck = 'allow', 'mover', 'claimant', 'block'
    local on2 = C.statusText(tg, { active = true, dlc = true })
    t.ok(on2:find('allowed when nobody is playing them.', 1, true), on2)
    t.ok(on2:find('goes to the player who moved them.', 1, true), on2)
    t.ok(on2:find('only the claimant or an admin.', 1, true), on2)
    t.ok(on2:find('blocks the save and reloads.', 1, true), on2)
    tg.dwellerwallet = 'refuse'
    t.ok(C.statusText(tg, { dlc = true }):find('must be empty first.', 1, true))
    -- an old toggles table without the keys shows the defaults
    t.ok(C.statusText({ pool = 'shared', protect = true }, { dlc = true }):find('refused.', 1, true))
    -- a FAIL wins, DLC or not
    t.ok(C.statusText(tg, { dlc = true, failReason = 'x' }):find('^%[CrewSwap%] CrewSwap is off: x'))
  end,
}
