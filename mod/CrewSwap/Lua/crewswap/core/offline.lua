-- Pure: offline players' characters as AI bots. Who spawns at round start, the item rule, and
-- the decisions behind the stale-flag clean-up, the wallet stash and the StartItemsGiven guard.
-- One fact per CharacterCampaignData (CCD), built by server/offline.lua.
local M = {}

-- Stale flags: an offline owner's CCD with no living body still marked spawned (or carrying a
-- death) from a round that ended without a save. The next SavePlayers would penalize it.
local function isStale(f)
  if not f.hasInfo or f.online or f.liveBody then return false end
  return f.hasSpawned == true or (f.hasCause == true and not f.permadead)
end

-- The first reason (in this order) not to spawn the character, or nil for a candidate.
local function skipReason(f)
  if f.online then return 'online' end
  if not f.hasInfo then return 'no character' end
  if f.discarded then return 'discarded' end
  if f.permadead then return 'permanently dead' end
  if not f.hasJob then return 'no job' end
  if f.shuttle then return 'waiting for the shuttle' end
  if f.liveBody then return 'has a body' end
  if f.inRoster then return 'in the bot roster' end
  return nil
end

-- The cap's order: most recently present first, ties by sid, then id. seenAt is stamped for the owner
-- only (connected at a save or round start, or leaving); lastAt is also written by borrowers, so it
-- is only a fallback for a record saved before seenAt existed. Neither = -1.
local function seen(f) return f.seenAt or f.lastAt or -1 end
local function newerFirst(a, b)
  local at, bt = seen(a), seen(b)
  if at ~= bt then return at > bt end
  local as, bs = tostring(a.sid or ''), tostring(b.sid or '')
  if as ~= bs then return as < bs end
  return (a.id or 0) < (b.id or 0)
end

-- facts: see the field list in tests/test_offline.lua. ctx = { campaignOk, active, enabled, cap }.
-- → { spawn = {fact..}, clearStale = {fact..}, skipped = { {fact=, why=}.. } }
function M.plan(facts, ctx)
  local out = { spawn = {}, clearStale = {}, skipped = {} }
  if not ctx.campaignOk then return out end
  for _, f in ipairs(facts) do
    if isStale(f) then out.clearStale[#out.clearStale + 1] = f end
  end
  if not ctx.active or not ctx.enabled then return out end
  local cands = {}
  for _, f in ipairs(facts) do
    local why = skipReason(f)
    if why then out.skipped[#out.skipped + 1] = { fact = f, why = why }
    else cands[#cands + 1] = f end
  end
  table.sort(cands, newerFirst)
  local cap = math.max(0, ctx.cap or 0)
  for i, f in ipairs(cands) do
    if i <= cap then out.spawn[#out.spawn + 1] = f
    else out.skipped[#out.skipped + 1] = { fact = f, why = 'over the cap' } end
  end
  return out
end

-- Saved inventory only when the CCD has item data, otherwise job items. Vanilla also uses the saved
-- inventory when StartItemsGiven is set, and throws when there is none (CCD.cs:163-166).
function M.itemMode(hasItemData, startItemsGiven)
  if hasItemData then return 'items' end
  return 'job'
end

-- Which tracked bodies' wallets to keep before SavePlayers' absent branch runs Reset().
-- fact = { id, online, hasSpawned, hasBody, bodyGone, disconnected, permadead } → ids
function M.stash(facts)
  local out = {}
  for _, f in ipairs(facts) do
    if not f.online and f.hasSpawned and f.hasBody and f.bodyGone and not f.disconnected and not f.permadead then
      out[#out + 1] = f.id
    end
  end
  return out
end

-- After SavePlayers. fact = { id, online, permadead, stashed, walletNil, hasItemData, startItemsGiven }
-- → { restoreWallet = ids, clearStartItems = ids }
function M.afterSave(facts)
  local out = { restoreWallet = {}, clearStartItems = {} }
  for _, f in ipairs(facts) do
    if f.stashed and f.walletNil and not f.permadead then out.restoreWallet[#out.restoreWallet + 1] = f.id end
    if not f.online and not f.hasItemData and f.startItemsGiven then
      out.clearStartItems[#out.clearStartItems + 1] = f.id
    end
  end
  return out
end

-- Permadeath for an undriven crew body: the mod applies Permadeath itself (vanilla only does it through a
-- driving client). After a mid-round lockdown it still does so for the bodies it spawned or
-- released this round (tracked), so an offline character's bot death stays permanent.
-- ctx = { campaignOk, active, permadeath, disconnected, tracked } → bool
function M.permadeathApplies(ctx)
  if not ctx.campaignOk or not ctx.permadeath or ctx.disconnected then return false end
  return ctx.active == true or ctx.tracked == true
end

-- Before SavePlayers: vanilla's absent branch (server MultiPlayerCampaign.SavePlayers) takes the
-- FIRST non-husk body with the CCD's info, so an older corpse (an offline bot that died, then the
-- owner respawned and left) would make it penalize and Reset() a character who is alive.
-- CampaignMode.End (CampaignMode.cs:1094-1102) despawns the dead before a transition save and,
-- in game 1.15, before a save-and-quit too; the old save-before-End order (the DLC ending) does not.
-- fact = { id, online, hasSpawned, liveBody, deadBodies } → ids whose dead bodies to despawn
function M.corpses(facts)
  local out = {}
  for _, f in ipairs(facts) do
    if not f.online and f.hasSpawned and f.liveBody and (f.deadBodies or 0) > 0 then out[#out + 1] = f.id end
  end
  return out
end

-- An EndGame that did not save. fact = { id, online, permadead }
-- → { clearSpawned = ids, clearCause = ids }
function M.unsaved(facts)
  local out = { clearSpawned = {}, clearCause = {} }
  for _, f in ipairs(facts) do
    if not f.online then
      out.clearSpawned[#out.clearSpawned + 1] = f.id
      if not f.permadead then out.clearCause[#out.clearCause + 1] = f.id end
    end
  end
  return out
end

return M
