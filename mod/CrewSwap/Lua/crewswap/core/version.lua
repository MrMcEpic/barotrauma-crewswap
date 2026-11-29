-- Pure: compare the running game / LuaCs versions with the ones this build was made for.
local M = {}

-- '1.15.33' matches '1.15.33' and '1.15.33.<anything>', but not '1.15.330'.
local function gameMatches(found, want)
  if type(found) ~= 'string' or found:sub(1, #want) ~= want then return false end
  local nextChar = found:sub(#want + 1, #want + 1)
  return nextChar == '' or nextChar == '.'
end

-- LuaCs is the LuaCsForBarotrauma content package; its modversion must match exactly.
local function luacsMatches(found, want)
  return type(found) == 'string' and found == want
end

-- found / expect = { game = string, luacs = string }. Returns ok, reason, warning.
-- Only a game mismatch fails (ok = false, reason set). A different or unreadable LuaCs version
-- passes with a console warning: the patch-install audit and safety.lua's boot probe (a nil
-- argument from a prefix must reach the game as null, or the mod fails closed) still guard it.
function M.compare(found, expect)
  if not gameMatches(found.game, expect.game) then
    return false, 'game ' .. tostring(found.game), nil
  end
  if not luacsMatches(found.luacs, expect.luacs) then
    local rev = found.luacs
    if type(rev) ~= 'string' or rev == '' then rev = 'unknown' end
    return true, nil, '[CrewSwap] WARNING: built for LuaCs ' .. expect.luacs .. ', running on ' .. rev
      .. '; continuing (patch audit and boot probes still guard)'
  end
  return true, nil, nil
end

-- The server's Lua sandbox (LuaCsForBarotrauma DisableLuaSandbox=false, the default) hides what
-- CrewSwap's safety layer needs (SaveUtil, System types). Players keep the default sandbox.
M.SANDBOX_OFF = "[CrewSwap] OFF: the server's Lua sandbox is on. CrewSwap needs DisableLuaSandbox=true for "
  .. 'LuaCsForBarotrauma on the SERVER (Data/Mods/LuaCsForBarotrauma/SettingsData.xml, then restart). '
  .. "Players don't need it."
M.SANDBOX_CHAT = "[CrewSwap] CrewSwap is off: the server's Lua sandbox is on (an admin must set DisableLuaSandbox=true "
  .. "for LuaCsForBarotrauma on the server and restart it). Players don't need to change anything."

-- The Home & Harbor DLC can turn crew members into outpost dwellers, which CrewSwap does not
-- handle yet, so the mod stays off while any DLC package is enabled.
M.DLC_OFF = '[CrewSwap] OFF: a DLC content package is enabled'
M.DLC_CHAT = "[CrewSwap] CrewSwap is off: the Home & Harbor DLC is enabled and isn't supported yet."

local function normDir(d)
  d = tostring(d or ''):gsub('\\', '/'):lower()
  d = d:gsub('^%./', ''):gsub('/+$', '')
  return d
end

-- pkg: a ContentPackage (or a table with CheckSteamAppOwnership and Dir). DLC packages declare
-- a Steam app id, which turns CheckSteamAppOwnership on by default, and live under dlcDir.
function M.isDlcPackage(pkg, dlcDir)
  if pkg.CheckSteamAppOwnership == true then return true end
  local dir, root = normDir(pkg.Dir), normDir(dlcDir)
  return root ~= '' and dir:sub(1, #root + 1) == root .. '/'
end

return M
