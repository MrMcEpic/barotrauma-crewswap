-- Pure: what CrewSwap does when Home & Harbor moves a crew member to the outpost, and
-- the chat lines that go with it. server/dlc.lua gathers the facts and acts.
local M = {}

-- f (facts about the character and the request):
--   alive        not dead and not removed
--   driven       a client controls it right now (or it is still a remote player's body)
--   crew         a crew member: in the bot roster, or a player's own character
--   hasCcd       a player's own character (its info is a CharacterCampaignData info)
--   absent       an offline player's bot (CS.absent)
--   ownerOnline  the player whose own character it is is connected
--   active       CrewSwap is active (not locked down)
--   wallet       the character's wallet balance
--   claimant     own-pool claim (account key), nil when unclaimed or the pool is shared
--   requester    account key of the client who asked, nil when unknown (event, console, cheat)
--   requesterAdmin, requesterHasWallet
--   inCrewSet    (convert only) the character is in vanilla's session crew set
-- via: 'move' (MoveCrewMemberToDweller) or 'convert' (ConvertNPCToDweller)
-- s: the settings (owncharacters, dwellerwallet, claimedbots), defaults when missing.
-- → { ok = bool, reason = string?, ignore = bool?, dropCcd = bool?,
--     wallet = 'bank'|'mover'|nil, notifyClaimant = bool? }
function M.decide(f, s, via)
  s = s or {}
  local function refuse(why) return { ok = false, reason = why } end
  local player = f.hasCcd == true or f.absent == true
  -- a body someone plays right now never becomes a dweller, crew or not (the cheat and
  -- ConvertNPCToDweller's generic branch don't check)
  if f.driven and f.alive then return refuse('driven') end
  if not f.crew and not player then return { ok = true, ignore = true } end   -- not ours: vanilla
  if not f.alive then return refuse('dead') end
  local d = { ok = true, dropCcd = false }
  if player then
    if s.owncharacters ~= 'allow' then return refuse('player') end
    -- no registry or campaign-data change in a lockdown
    if not f.active then return refuse('locked') end
    -- the player's campaign data can only be dropped through their connected client
    if not f.ownerOnline then return refuse('owneroffline') end
    -- ConvertNPCToDweller's generic branch never reaches MoveCrewMemberToDweller, where the
    -- campaign data is dropped: only the crew branch may take a player's own character
    if via == 'convert' and not f.inCrewSet then return refuse('player') end
    d.dropCcd = true
  elseif f.claimant ~= nil and f.claimant ~= f.requester then
    if s.claimedbots == 'claimant' and f.requester ~= nil and not f.requesterAdmin then
      return refuse('claimed')
    end
    d.notifyClaimant = true
  end
  if (tonumber(f.wallet) or 0) > 0 then
    if s.dwellerwallet == 'refuse' then return refuse('wallet') end
    if s.dwellerwallet == 'mover' and f.requester ~= nil and f.requesterHasWallet then
      d.wallet = 'mover'
    else
      d.wallet = 'bank'
    end
  end
  return d
end

-- t: { name = character, owner = player name, driver = player name, claimant = player name,
--      mover = player name, moverChar = character name, amount = number }
local function who(x, fallback) return (x ~= nil and x ~= '') and tostring(x) or fallback end

M.REFUSALS = {
  dead = function(t) return t.name .. " can't be sent to the outpost: they're dead." end,
  driven = function(t)
    return t.name .. " can't be sent to the outpost: " .. who(t.driver, 'a player') .. ' is playing them.'
  end,
  player = function(t) return t.name .. ' is ' .. who(t.owner, 'a player') .. "'s own character and stays in the crew." end,
  locked = function(t)
    return t.name .. ' is ' .. who(t.owner, 'a player') .. "'s own character and stays in the crew while CrewSwap is locked down."
  end,
  owneroffline = function(t)
    local o = who(t.owner, 'a player')
    return t.name .. ' is ' .. o .. "'s own character and stays in the crew while " .. o .. ' is offline.'
  end,
  wallet = function(t)
    return t.name .. ' stays in the crew: their wallet still holds ' .. tostring(t.amount)
      .. " mk, and this server only sends bots with an empty wallet to the outpost."
  end,
  claimed = function(t)
    local c = who(t.claimant, 'another player')
    return t.name .. ' stays in the crew: they belong to ' .. c .. ', and only ' .. c
      .. ' or an admin can send them to the outpost.'
  end,
}

function M.refusal(reason, t)
  local fn = M.REFUSALS[reason]
  return '[CrewSwap] ' .. (fn and fn(t) or (t.name .. " can't be sent to the outpost."))
end

function M.walletNote(how, t)
  if how == 'mover' then
    return '[CrewSwap] ' .. t.name .. "'s " .. tostring(t.amount) .. ' mk went to ' .. who(t.mover, 'the player')
      .. "'s character " .. who(t.moverChar, '') .. '.'
  end
  return '[CrewSwap] ' .. t.name .. "'s " .. tostring(t.amount) .. ' mk went to the campaign bank.'
end

function M.claimNote(t)
  return '[CrewSwap] ' .. t.name .. ', claimed by ' .. who(t.claimant, 'another player') .. ', was sent to the outpost'
    .. (t.mover and (' by ' .. tostring(t.mover)) or '') .. '.'
end

function M.dropNote(t)
  local o = who(t.owner, 'their player')
  return '[CrewSwap] ' .. t.name .. ' was ' .. o .. "'s own character and now lives in the outpost; "
    .. o .. ' gets a new character.'
end

return M
