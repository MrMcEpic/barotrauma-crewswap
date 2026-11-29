-- core/offline.lua: who spawns as an offline bot, and the pure save/clean-up decisions.
local O = require('crewswap.core.offline')

-- An offline owner's CCD that should spawn. Override any field via `o`.
local function fact(o)
  local f = { id = 1, sid = 's1', name = 'Ann', hasInfo = true, discarded = false, permadead = false,
              hasJob = true, shuttle = false, online = false, hasSpawned = false, liveBody = false,
              inRoster = false, hasCause = false, lastAt = 10 }
  for k, v in pairs(o or {}) do f[k] = v end
  for _, k in ipairs({ 'lastAt', 'sid' }) do if f[k] == 'nil' then f[k] = nil end end   -- pairs() never sees a nil override
  return f
end

local CTX = { campaignOk = true, active = true, enabled = true, cap = 8 }
local function ctx(o)
  local c = {}
  for k, v in pairs(CTX) do c[k] = v end
  for k, v in pairs(o or {}) do c[k] = v end
  return c
end

local function ids(list)
  local out = {}
  for _, f in ipairs(list) do out[#out + 1] = tostring(f.id) end
  return table.concat(out, ',')
end

local function why(plan, id)
  for _, s in ipairs(plan.skipped) do if s.fact.id == id then return s.why end end
end

return {
  ['plan: an offline owner with a CCD spawns'] = function(t)
    local p = O.plan({ fact() }, ctx())
    t.eq(ids(p.spawn), '1'); t.eq(#p.clearStale, 0)
  end,
  ['plan: campaignOk false gives nothing at all, not even clearStale'] = function(t)
    local p = O.plan({ fact{ hasSpawned = true } }, ctx{ campaignOk = false })
    t.eq(#p.spawn, 0); t.eq(#p.clearStale, 0); t.eq(#p.skipped, 0)
  end,
  ['plan: toggle off or lockdown spawns nobody but still clears stale flags'] = function(t)
    for _, c in ipairs({ ctx{ enabled = false }, ctx{ active = false } }) do
      local p = O.plan({ fact{ hasSpawned = true }, fact{ id = 2, sid = 's2' } }, c)
      t.eq(#p.spawn, 0); t.eq(ids(p.clearStale), '1')
    end
  end,
  ['plan: stale HasSpawned or cause on an offline owner without a living body is cleared, then spawns'] = function(t)
    local p = O.plan({ fact{ hasSpawned = true }, fact{ id = 2, sid = 's2', hasCause = true } }, ctx())
    t.eq(ids(p.clearStale), '1,2'); t.eq(ids(p.spawn), '1,2')
  end,
  ['plan: clearStale never touches an online owner or a living body'] = function(t)
    local p = O.plan({ fact{ hasSpawned = true, online = true },
                       fact{ id = 2, sid = 's2', hasSpawned = true, liveBody = true } }, ctx())
    t.eq(#p.clearStale, 0); t.eq(#p.spawn, 0)
    t.eq(why(p, 1), 'online'); t.eq(why(p, 2), 'has a body')
  end,
  ['plan: a permadead info with only a cause is not cleared (the cause stays)'] = function(t)
    local p = O.plan({ fact{ permadead = true, hasCause = true } }, ctx())
    t.eq(#p.clearStale, 0); t.eq(why(p, 1), 'permanently dead')
  end,
  ['plan: one skip reason per table row'] = function(t)
    local p = O.plan({
      fact{ id = 1, online = true },
      fact{ id = 2, hasInfo = false },
      fact{ id = 3, discarded = true },
      fact{ id = 4, permadead = true },
      fact{ id = 5, hasJob = false },
      fact{ id = 6, shuttle = true },
      fact{ id = 7, liveBody = true },
      fact{ id = 8, inRoster = true },
    }, ctx())
    t.eq(#p.spawn, 0)
    t.eq(why(p, 1), 'online'); t.eq(why(p, 2), 'no character')
    t.eq(why(p, 3), 'discarded'); t.eq(why(p, 4), 'permanently dead')
    t.eq(why(p, 5), 'no job'); t.eq(why(p, 6), 'waiting for the shuttle')
    t.eq(why(p, 7), 'has a body'); t.eq(why(p, 8), 'in the bot roster')
  end,
  ['plan: cap keeps the most recently played, nil lastAt last, ties by sid'] = function(t)
    local p = O.plan({
      fact{ id = 1, sid = 'sa', lastAt = 5 },
      fact{ id = 2, sid = 'sb', lastAt = 'nil' },
      fact{ id = 3, sid = 'sc', lastAt = 9 },
      fact{ id = 4, sid = 'sd', lastAt = 5 },
      fact{ id = 5, sid = 'se', lastAt = 7 },
    }, ctx{ cap = 3 })
    t.eq(ids(p.spawn), '3,5,1')
    t.eq(why(p, 4), 'over the cap'); t.eq(why(p, 2), 'over the cap')
    local all = O.plan({ fact{ id = 1, sid = 'sa', lastAt = 'nil' }, fact{ id = 2, sid = 'sb', lastAt = 1 } }, ctx())
    t.eq(ids(all.spawn), '2,1')
  end,
  ['plan: cap sorts on seenAt (owner last present); lastAt only when seenAt is unset'] = function(t)
    local p = O.plan({
      fact{ id = 1, sid = 'sa', seenAt = 100, lastAt = 900 },   -- a borrower stamped lastAt later
      fact{ id = 2, sid = 'sb', lastAt = 50 },                  -- an old save: no seenAt yet
      fact{ id = 3, sid = 'sc', seenAt = 300, lastAt = 'nil' }, -- never switched or left mid-round
    }, ctx{ cap = 2 })
    t.eq(ids(p.spawn), '3,1')
    t.eq(why(p, 2), 'over the cap')
  end,
  ['plan: cap 0 (or negative) spawns nobody'] = function(t)
    t.eq(#O.plan({ fact() }, ctx{ cap = 0 }).spawn, 0)
    t.eq(#O.plan({ fact() }, ctx{ cap = -3 }).spawn, 0)
  end,
  ['plan: deterministic whatever the input order'] = function(t)
    local a = { fact{ id = 1, sid = 'sa', lastAt = 3 }, fact{ id = 2, sid = 'sb', lastAt = 3 }, fact{ id = 3, sid = 'sc', lastAt = 'nil' } }
    local b = { a[3], a[2], a[1] }
    t.eq(ids(O.plan(a, ctx()).spawn), ids(O.plan(b, ctx()).spawn))
    t.eq(ids(O.plan(a, ctx()).spawn), '1,2,3')
  end,
  ['plan: two absent owners spawn independently'] = function(t)
    local p = O.plan({ fact{ id = 1, sid = 'sa' }, fact{ id = 2, sid = 'sb', name = 'Bob' } }, ctx())
    t.eq(#p.spawn, 2)
  end,
  ['plan: a fact without a sid sorts by id'] = function(t)
    local p = O.plan({ fact{ id = 7, sid = 'nil', lastAt = 'nil' }, fact{ id = 3, sid = 'nil', lastAt = 'nil' } }, ctx())
    t.eq(ids(p.spawn), '3,7')
  end,
  ['itemMode: saved items only with item data'] = function(t)
    t.eq(O.itemMode(true, false), 'items')
    t.eq(O.itemMode(true, true), 'items')
    t.eq(O.itemMode(false, false), 'job')
    t.eq(O.itemMode(false, true), 'job', 'vanilla would throw here (CCD.cs:163-166)')
  end,
  ['stash: only an offline, spawned CCD whose body is gone, not disconnected, not permadead'] = function(t)
    local base = { id = 1, online = false, hasSpawned = true, hasBody = true, bodyGone = true,
                   disconnected = false, permadead = false }
    local function with(o) local f = {}; for k, v in pairs(base) do f[k] = v end; for k, v in pairs(o) do f[k] = v end; return f end
    t.eq(#O.stash({ base }), 1)
    for _, o in ipairs({ { online = true }, { hasSpawned = false }, { hasBody = false }, { bodyGone = false },
                         { disconnected = true }, { permadead = true } }) do
      t.eq(#O.stash({ with(o) }), 0)
    end
  end,
  ['afterSave: wallet restored only with a stash, nil WalletData, not permadead'] = function(t)
    local r = O.afterSave({
      { id = 1, stashed = true, walletNil = true, permadead = false, online = false, hasItemData = true },
      { id = 2, stashed = true, walletNil = false, permadead = false, online = false, hasItemData = true },
      { id = 3, stashed = false, walletNil = true, permadead = false, online = false, hasItemData = true },
      { id = 4, stashed = true, walletNil = true, permadead = true, online = false, hasItemData = true },
    })
    t.eq(table.concat(r.restoreWallet, ','), '1')
  end,
  ['afterSave: StartItemsGiven cleared only for an offline owner with no item data'] = function(t)
    local r = O.afterSave({
      { id = 1, online = false, hasItemData = false, startItemsGiven = true },
      { id = 2, online = true, hasItemData = false, startItemsGiven = true },
      { id = 3, online = false, hasItemData = true, startItemsGiven = true },
      { id = 4, online = false, hasItemData = false, startItemsGiven = false },
    })
    t.eq(table.concat(r.clearStartItems, ','), '1')
    t.eq(#r.restoreWallet, 0)
  end,
  ['unsaved: HasSpawned cleared for offline owners, cause only when not permadead'] = function(t)
    local r = O.unsaved({
      { id = 1, online = false, permadead = false },
      { id = 2, online = false, permadead = true },
      { id = 3, online = true, permadead = false },
    })
    t.eq(table.concat(r.clearSpawned, ','), '1,2')
    t.eq(table.concat(r.clearCause, ','), '1')
  end,
  ['permadeathApplies: Permadeath, not a disconnect, and the mod active or the body tracked'] = function(t)
    local base = { campaignOk = true, active = true, permadeath = true, disconnected = false, tracked = false }
    local function with(o) local c = {}; for k, v in pairs(base) do c[k] = v end; for k, v in pairs(o) do c[k] = v end; return c end
    t.eq(O.permadeathApplies(base), true)
    t.eq(O.permadeathApplies(with{ permadeath = false }), false)
    t.eq(O.permadeathApplies(with{ disconnected = true }), false)
    t.eq(O.permadeathApplies(with{ campaignOk = false, active = false, tracked = true }), false)
    t.eq(O.permadeathApplies(with{ active = false }), false, 'a lockdown leaves untracked bodies to vanilla')
    t.eq(O.permadeathApplies(with{ active = false, tracked = true }), true, 'a body the mod spawned or released')
  end,
  ['corpses: dead bodies of an absent owner go when a living one exists'] = function(t)
    local out = O.corpses({
      { id = 1, online = false, hasSpawned = true, liveBody = true, deadBodies = 1 },
      { id = 2, online = false, hasSpawned = true, liveBody = false, deadBodies = 1 },  -- nothing to save instead
      { id = 3, online = true, hasSpawned = true, liveBody = true, deadBodies = 2 },    -- connected branch: no Find
      { id = 4, online = false, hasSpawned = false, liveBody = true, deadBodies = 1 },  -- absent branch skips it
      { id = 5, online = false, hasSpawned = true, liveBody = true, deadBodies = 0 },
    })
    t.eq(table.concat(out, ','), '1')
  end,
}
