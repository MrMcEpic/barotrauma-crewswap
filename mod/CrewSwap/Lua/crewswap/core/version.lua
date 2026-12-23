-- Pure: compare the running game / LuaCs versions with the ones this build was made for.
local M = {}

-- '1.15.34' matches '1.15.34' and '1.15.34.<anything>', but not '1.15.340'.
local function gameMatches(found, want)
  if type(found) ~= 'string' or found:sub(1, #want) ~= want then return false end
  local nextChar = found:sub(#want + 1, #want + 1)
  return nextChar == '' or nextChar == '.'
end

M.gameMatches = gameMatches

-- LuaCs is the LuaCsForBarotrauma content package; its modversion must match exactly.
local function luacsMatches(found, want)
  return type(found) == 'string' and found == want
end

-- found / expect = { game = string, luacs = string }. Returns ok, reason, warning.
-- Only a game mismatch fails (ok = false, reason set). A different or unreadable LuaCs version
-- passes with a console warning: the patch-install audit and safety.lua's boot probe (S.probeSkip:
-- PreventExecution must still skip MultiPlayerCampaign.Save, or the mod fails closed) still guard it.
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

-- DLC packages (Steam-owned content packages under the game's DLC folder). Home & Harbor is
-- supported; any other DLC keeps the mod off, because CrewSwap has never been checked against it.
M.HH_APP_ID = '3714450'
M.HH_NAME = 'Home & Harbor Expansion'
M.HH_DIR = 'home & harbor'
M.HH_TYPES = { 'HomeAndHarbor.Plugin', 'HomeAndHarbor.OutpostDwellerManager' }

M.UNKNOWN_DLC_OFF = '[CrewSwap] OFF: an unsupported DLC content package is enabled'
function M.unknownDlcChat(name)
  return '[CrewSwap] CrewSwap is off: the DLC ' .. tostring(name) .. ' is not supported yet.'
end
M.DLC_ERROR_OFF = '[CrewSwap] OFF: could not classify an enabled content package'
M.DLC_ERROR_CHAT = '[CrewSwap] CrewSwap is off: it could not check the enabled DLC (see the server console).'
M.HH_NOT_LOADED = '[CrewSwap] OFF: Home & Harbor is enabled but its code is not loaded'
M.HH_NOT_LOADED_CHAT = "[CrewSwap] CrewSwap is off: Home & Harbor is enabled but its code didn't load (see the server console)."
M.HH_NO_PACKAGE = '[CrewSwap] OFF: the Home & Harbor code is loaded but no Home & Harbor package is enabled (detectors disagree)'
M.HH_NO_PACKAGE_CHAT = "[CrewSwap] CrewSwap is off: it couldn't tell whether Home & Harbor is enabled (see the server console)."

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

-- SteamDlcAppId is an Option<AppId> (ContentPackage.cs:345); from Lua it may read as a number,
-- a 'Some<AppId>(3714450)' string or something unreadable, so it only ever adds a match.
local function appIdMatches(pkg)
  local ok, s = pcall(function() return tostring(pkg.SteamDlcAppId) end)
  return ok and type(s) == 'string' and s:find('%f[%d]' .. M.HH_APP_ID .. '%f[%D]') ~= nil
end

local function lastSegment(dir) return normDir(dir):match('([^/]*)$') end

-- → 'none' | 'homeharbor' | 'unknown-dlc'. Home & Harbor = a DLC package with its Steam app id,
-- or (fallback) its name in a folder called Home & Harbor.
function M.classify(pkg, dlcDir)
  if not M.isDlcPackage(pkg, dlcDir) then return 'none' end
  if appIdMatches(pkg) then return 'homeharbor' end
  if pkg.Name == M.HH_NAME and lastSegment(pkg.Dir) == M.HH_DIR then return 'homeharbor' end
  return 'unknown-dlc'
end

-- Warn-only: the DLC code ships with the game build, and the patch audit fails closed on a
-- changed signature anyway. → warning string | nil
function M.compareDlc(found, want)
  if gameMatches(found, want) then return nil end
  local v = found
  if type(v) ~= 'string' or v == '' then v = 'unknown' end
  return '[CrewSwap] WARNING: built for Home & Harbor ' .. want .. ', running on ' .. v .. '; continuing'
end

return M
