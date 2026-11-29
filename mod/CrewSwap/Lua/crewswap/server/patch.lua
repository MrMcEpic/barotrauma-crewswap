-- P.patch(): every Hook.Patch goes through here. A patch that does not resolve means the
-- game/LuaCs is not what this build was made for, so the mod fails closed (CS.fail).
--
-- Every patch names its parameter types. Without them the LuaCs plugin picks the overload with
-- the most parameters and only logs a warning, so a new overload would silently retarget a patch.
-- `{}` names a method with no parameters. The plugin cannot resolve interface parameter types
-- (IEnumerable<T>, IReadMessage), so the few methods that take one stay untyped: they are listed
-- in UNTYPED_OK, and the patch-overloads selftest checks by reflection that each has one overload.
local P = { ok = 0, failed = 0, errors = {}, targets = {} }   -- targets[id] = {class=, method=}

P.UNTYPED_OK = {
  'crewswap.safety.revert',     -- GameServer.EndGame(TransitionType, bool, IEnumerable<Mission>, int?)
  'crewswap.endgame',           -- same method
  'crewswap.offline.endgame',   -- same method
  'crewswap.takeover',          -- GameServer.ReadTakeOverBotMessage(IReadMessage, Client)
}
-- Signatures patched from more than one module (game 1.15.33).
P.SIG = {
  -- Character.KillProjSpecific(CauseOfDeathType, Affliction, bool) (server Character.cs:17)
  kill = { 'Barotrauma.CauseOfDeathType', 'Barotrauma.Affliction', 'System.Boolean' },
  -- GameSession.Save(string filePath, bool isSavingOnLoading) (GameSession.cs:1857)
  gameSessionSave = { 'System.String', 'System.Boolean' },
}

local untypedOk = {}
for _, id in ipairs(P.UNTYPED_OK) do untypedOk[id] = true end

local function failed(id, class, method, err)
  P.failed = P.failed + 1
  P.errors[id] = tostring(err)
  CS.fail('patch ' .. id .. ' (' .. class .. '.' .. method .. '): ' .. tostring(err))
  return false
end

function P.patch(id, class, method, types, fn, when)
  when = when or Hook.HookMethodType.Before
  P.targets[id] = { class = class, method = method }
  if types == nil and not untypedOk[id] then
    return failed(id, class, method, 'untyped patch (name the parameter types)')
  end
  local ok, err = pcall(function()
    if types then Hook.Patch(id, class, method, types, fn, when)
    else Hook.Patch(id, class, method, fn, when) end
  end)
  if ok then
    P.ok = P.ok + 1
    return true
  end
  return failed(id, class, method, err)
end

-- Like P.patch, for a signature whose type names may need another spelling: tries each list
-- in `alternatives` in turn and fails closed only when none resolves. Returns ok, the index used.
function P.patchFirst(id, class, method, alternatives, fn, when)
  when = when or Hook.HookMethodType.Before
  P.targets[id] = { class = class, method = method }
  local errs = {}
  for i, types in ipairs(alternatives) do
    local ok, err = pcall(function() Hook.Patch(id, class, method, types, fn, when) end)
    if ok then
      P.ok = P.ok + 1
      P.picked = P.picked or {}
      P.picked[id] = i
      return true, i
    end
    errs[#errs + 1] = tostring(err)
  end
  return failed(id, class, method, table.concat(errs, ' | '))
end

function P.summary()
  print('[CrewSwap] patches installed: ' .. P.ok .. '/' .. (P.ok + P.failed))
end

return P
