-- Client UI: click a Free crew row to ask the server for that body, grey out taken
-- rows, housekeeping after the client's own control changes, and denial messages.
-- Talks to the server over the crewswap.* network messages (hello, request, state, denied).
if not CLIENT then return end
local build = require('crewswap.shared.build')
local codec = require('crewswap.core.statecodec')
local rules = require('crewswap.core.rules')
local version = require('crewswap.core.version')
print('[CrewSwap] client loaded build ' .. build.BUILD)

CSC = {
  state = {},       -- [entity id] = { controller = name or '', free = bool }, from crewswap.state
  rows = {},        -- [entity id] = Character with a crew row we have seen built
  orig = {},        -- [entity id] = { row =, color =, hover =, nameColor = } saved before any tint
  builtPlayer = {}, -- [entity id] = c.IsPlayer when its row was built (objective icons depend on it)
  probesOk = true,
  lastSwitchAt = nil,
  lastNonNil = nil, -- id of the last non-nil Game.Client.Character this round
  missingSince = {}, -- [entity id] = now() when a listed crew member was first seen without a row
  healLogged = {},   -- [entity id] = true once its restore was logged this round
  versionOk = false, -- the running game is the one shared/build.lua EXPECT_GAME names
}

local GREY = Color(110, 110, 110, 255)
local DIM = Color(165, 165, 165, 255)   -- name of a crew bot that isn't Free for this player
local LABEL = 'crewswap.label'
local TALENTS = 4   -- TabMenu.InfoFrameTab { Crew, Mission, Reputation, Submarine, Talents }
local REBUILD_EVERY = 0.5
-- A listed crew member must be without a row this long before the heal puts it back. A fired bot
-- loses its row on the CREW packet a moment before the server's refreshed crewswap.state drops it
-- (server/switch.lua polls the roster every 0.5 s), so a shorter wait could re-add a fired bot.
CSC.HEAL_GRACE = 2
CSC.CLICK_HELLO_EVERY = 5
CSC.TEXT_UNLISTED = 'That crew member is not in the list from the server yet. Refreshing it; try again in a moment.'

local function log(s) print('[CrewSwap] client: ' .. s) end

local function safe(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then log(name .. ' error: ' .. tostring(err)) end
  end
end

local function static(name)
  local ok, s = pcall(LuaUserData.CreateStatic, name)
  if ok then return s end
  CSC.probesOk = false
  log('missing ' .. name .. ': ' .. tostring(s))
  return nil
end

local Timing = static('Barotrauma.Timing')
local CoMgr = static('Barotrauma.CoroutineManager')
local ConvAction = static('Barotrauma.ConversationAction')
local HintMgr = static('Barotrauma.HintManager')
local TabMenuS = static('Barotrauma.TabMenu')
local GameSessS = static('Barotrauma.GameSession')
local ChatBoxS = static('Barotrauma.ChatBox')

local function now() return Timing.TotalTime end

-- Client half of the start-up gate: a game other than the one shared/build.lua EXPECT_GAME
-- names keeps the crew list vanilla. The server half gates on the same version (and the game
-- refuses joins across versions), so an unreadable version here (players keep the default Lua
-- sandbox, which may refuse to register System.Version) is logged and left to the server.
local function readGameVersion()
  pcall(LuaUserData.RegisterType, 'System.Version')
  local v = LuaUserData.CreateStatic('Barotrauma.GameMain').Version
  return v.Major .. '.' .. v.Minor .. '.' .. v.Build .. '.' .. v.Revision
end
do
  local ok, found = pcall(readGameVersion)
  if not ok then
    CSC.versionOk = true
    log('game version unreadable (' .. tostring(found) .. '); relying on the server version gate')
  else
    CSC.versionOk = version.gameMatches(found, build.EXPECT_GAME)
    if not CSC.versionOk then
      log('OFF: built for game ' .. build.EXPECT_GAME .. ', running on ' .. tostring(found) .. '; the crew list stays vanilla')
    end
  end
end

-- Active = the right game and the server half answered our hello. Until then every patch and
-- tick below leaves the crew list to vanilla.
function CSC.isActive() return CSC.versionOk == true and CSC.gotState == true end

function CSC.notify(text, isError)
  if text:sub(1, 10) ~= '[CrewSwap]' then text = '[CrewSwap] ' .. text end
  GUI.AddMessage(text, isError and Color.Red or Color.LightGreen)
  if Game.Client ~= nil then
    Game.Client:AddChatMessage(text, isError and ChatMessageType.Error or ChatMessageType.Server)
  end
end

local function crewManager()
  local gs = Game.GameSession
  return gs ~= nil and gs.CrewManager or nil
end

local function rowOf(cm, c)
  if cm == nil or cm.crewList == nil then return nil end
  return cm.crewList.Content:GetChildByUserData(c)
end

-- ---------- row styling ----------

local function saveOriginal(c, row)
  local o = CSC.orig[c.ID]
  if o ~= nil and o.row == row then return o end
  local name = row:FindChild('name', true)
  o = { row = row, color = row.Color, hover = row.HoverColor, nameColor = name and name.TextColor }
  CSC.orig[c.ID] = o
  return o
end

function CSC.styleRow(c)
  local row = rowOf(crewManager(), c)
  if row == nil then return end
  local o = saveOriginal(c, row)
  local st = CSC.state[c.ID]
  local controller = st and st.controller ~= '' and st.controller or nil
  local name = row:FindChild('name', true)
  local label = row:FindChild(LABEL, false)
  if controller then
    row.Color = GREY
    row.HoverColor = GREY
    if name then name.TextColor = GREY end
    if label == nil then
      label = GUI.TextBlock(GUI.RectTransform(Vector2(0.45, 1), row.RectTransform, GUI.Anchor.CenterRight),
        '', nil, GUI.GUIStyle.SmallFont, GUI.Alignment.CenterRight)
      label.UserData = LABEL
      label.CanBeFocused = false
    end
    label.Text = controller
    label.TextColor = GREY
  else
    if label ~= nil then row:RemoveChild(label) end
    row.Color = o.color
    row.HoverColor = o.hover
    if name then
      if st ~= nil and not st.free then name.TextColor = DIM   -- not takeable by me
      elseif o.nameColor then name.TextColor = o.nameColor end
    end
  end
end

function CSC.styleAll()
  local seen = {}
  for id, c in pairs(CSC.rows) do seen[id] = true; CSC.styleRow(c) end
  for id in pairs(CSC.state) do
    if not seen[id] then
      -- a row built before this Lua state existed (e.g. after reloadlua): adopt it
      local c = Entity.FindEntityByID(id)
      if c ~= nil and LuaUserData.IsTargetType(c, 'Barotrauma.Character') and rowOf(crewManager(), c) ~= nil then
        CSC.rows[id] = c
        CSC.builtPlayer[id] = c.IsPlayer == true
        CSC.styleRow(c)
      end
    end
  end
end

-- Postfix on AddCharacterToCrewList; ReturnValue is nil when the row already existed.
-- Must not return a value (it would replace the method's result).
function CSC.onRowAdded(cm, p)
  if not CSC.isActive() then return end
  local row, c = p.ReturnValue, p['character']
  if row == nil or c == nil then return end
  CSC.rows[c.ID] = c
  CSC.builtPlayer[c.ID] = c.IsPlayer == true
  saveOriginal(c, row)
  CSC.styleRow(c)
end

-- CLR enumerables (IEnumerable<CharacterInfo>) arrive as tables, iterator functions or userdata.
local function toList(x)
  if type(x) == 'table' then
    local out = {}
    for _, v in pairs(x) do out[#out + 1] = v end
    return out
  end
  local out = {}
  if type(x) == 'function' then
    for v in x do out[#out + 1] = v end
    return out
  end
  local e = x:GetEnumerator()
  while e:MoveNext() do out[#out + 1] = e.Current end
  return out
end

-- Benched mid-round (outpost): the body stays, vanilla drops its row and moves its info to the
-- reserve bench (client UpdateReserveBenchIfNeeded holds fresh copies, so match by info id).
local benchErrLogged = false
local function benched(cm, c)
  local info = c.Info
  if info == nil then return false end
  if info.IsOnReserveBench == true then return true end
  local ok, list = pcall(function() return toList(cm:GetReserveBenchInfos()) end)
  if not ok then
    if not benchErrLogged then benchErrLogged = true; log('reserve bench unreadable: ' .. tostring(list)) end
    return false
  end
  for _, i in ipairs(list) do
    if i ~= nil and i.ID == info.ID then return true end
  end
  return false
end

-- A character the server lists as crew (current crewswap.state) that should have a crew row
-- here: alive, still on the player team (a Home & Harbor dweller is not) and not benched.
function CSC.shouldHaveRow(cm, c)
  if c == nil or CSC.state[c.ID] == nil then return false end
  if not LuaUserData.IsTargetType(c, 'Barotrauma.Character') then return false end
  if c.Removed or c.IsDead then return false end
  if c.TeamID ~= CharacterTeamType.Team1 then return false end
  return not benched(cm, c)
end

-- AddCharacter skips an info only by reference (characterInfos.Contains; CharacterInfo has no
-- Equals). A bot returned from the reserve bench mid-round already has a ClientRead copy with its
-- id in the list (client UpdateCrewManagerIfNecessary toAdd), so drop that copy first, as
-- vanilla's spawn path does (client CharacterNetworking.cs:785-786). AddCharacter puts c.Info in the
-- list before its crew-list code, so the id is not left without an info.
local function dropInfoCopies(cm, c)
  local info = c.Info
  if info == nil then return end
  for _, i in ipairs(toList(cm:GetCharacterInfos())) do
    if i ~= nil and i ~= info and i.ID == info.ID then cm:RemoveCharacterInfo(i) end
  end
end

-- Builds c's crew row, trying AddCharacter(c, false, false) (CrewManager.cs:211; it skips infos
-- and characters it already holds), then AddCharacter(c), then the row-only AddCharacterToCrewList
-- (client CrewManager.cs:331). Never throws; true when the row exists afterwards.
local function addRow(cm, c)
  local tries = {
    { 'AddCharacter(c, false, false)', function()
      local ok, err = pcall(dropInfoCopies, cm, c)
      if not ok and not CSC.dropErrLogged then CSC.dropErrLogged = true; log('info copy check failed: ' .. tostring(err)) end
      cm:AddCharacter(c, false, false)
    end },
    { 'AddCharacter(c)', function() cm:AddCharacter(c) end },
    { 'AddCharacterToCrewList(c)', function() cm:AddCharacterToCrewList(c) end },
  }
  for i, try in ipairs(tries) do
    local ok, err = pcall(try[2])
    if ok and rowOf(cm, c) ~= nil then return true end
    if not ok and not CSC.addFallbackLogged then
      CSC.addFallbackLogged = true
      log(try[1] .. ' failed' .. (tries[i + 1] and (', using ' .. tries[i + 1][1]) or '') .. ': ' .. tostring(err))
    end
  end
  return rowOf(cm, c) ~= nil
end

-- Rebuild a row whose IsPlayer flipped since it was built, so vanilla re-reads it. Never mid-drag.
-- A rebuild that loses the row leaves it to the heal.
function CSC.rebuildRow(cm, c)
  if cm.crewList.DraggedElement ~= nil then return false end
  if c.IsDead or c.Removed then return false end
  local row = rowOf(cm, c)
  if row == nil then return false end
  local idx = cm.crewList.Content:GetChildIndex(row)
  local okRm, errRm = pcall(function() cm:RemoveCharacterFromCrewList(c) end)
  if not okRm then
    log('rebuild of ' .. tostring(c.Name) .. ': remove failed: ' .. tostring(errRm))
    return false
  end
  if rowOf(cm, c) ~= nil then return false end
  if not addRow(cm, c) then
    log('rebuild of ' .. tostring(c.Name) .. ' lost its row; the heal will restore it')
    return false
  end
  pcall(function() rowOf(cm, c).RectTransform:RepositionChildInHierarchy(idx) end)
  return true
end

-- Vanilla's UpdateCrewManagerIfNecessary (client CrewManager.cs:3936) removes the row of every
-- IsBot character missing from the server's CREW list, which lists bots only: a player's home
-- body while someone else drives it, an offline bot, or the player's own body while Controlled
-- is null. The heal puts back the row of each crew member the current state still lists, once
-- it has been missing for HEAL_GRACE.
function CSC.heal(cm)
  if cm == nil or cm.crewList == nil then return end
  local t = now()
  for id in pairs(CSC.missingSince) do
    if CSC.state[id] == nil then CSC.missingSince[id] = nil end
  end
  for id in pairs(CSC.state) do
    local c = Entity.FindEntityByID(id)
    if not CSC.shouldHaveRow(cm, c) or rowOf(cm, c) ~= nil then
      CSC.missingSince[id] = nil
    elseif CSC.missingSince[id] == nil then
      CSC.missingSince[id] = t
    elseif t - CSC.missingSince[id] >= CSC.HEAL_GRACE and cm.crewList.DraggedElement == nil then
      if addRow(cm, c) then
        CSC.missingSince[id] = nil
        if not CSC.healLogged[id] then
          CSC.healLogged[id] = true
          log('row for ' .. tostring(c.Name) .. ' vanished, restored')
        end
      end
    end
  end
end

local function checkFlips()
  local cm = crewManager()
  if cm == nil then return end
  for id, c in pairs(CSC.rows) do
    if c.Removed then
      CSC.rows[id], CSC.builtPlayer[id], CSC.orig[id] = nil, nil, nil
    elseif rowOf(cm, c) == nil then
      -- a live listed crew member keeps its entry: the heal brings the row back
      if not CSC.shouldHaveRow(cm, c) then CSC.rows[id], CSC.builtPlayer[id], CSC.orig[id] = nil, nil, nil end
    elseif (c.IsPlayer == true) ~= CSC.builtPlayer[id] then
      CSC.rebuildRow(cm, c)
    end
  end
  CSC.heal(cm)
end

-- ---------- click: request a body; guards for dialogue, camera transitions, cooldown ----------

local function cameraTransitionActive()
  if CoMgr.IsCoroutineRunning('CameraTransition') then return true end
  local ec = Game.Client and Game.Client.EndCinematic
  return ec ~= nil and ec.Running == true
end

local function sendRequest(id)
  local m = Networking.Start('crewswap.request')
  m:WriteUInt16(id)
  Networking.Send(m)
end

-- Returns nil for vanilla, or true after setting PreventExecution.
-- A crew bot that isn't Free for this player (another player's home under protect, someone
-- else's in own mode, unconscious) still asks the server, so its denial says why; vanilla's
-- click (camera) runs as usual. Taken rows already show who has them.
function CSC.onClick(cm, p)
  if not Game.IsMultiplayer or Game.Client == nil or not CSC.isActive() then return end
  local sel = p['selection']
  if sel == nil or not LuaUserData.IsTargetType(sel, 'Barotrauma.Character') then return end
  -- vanilla ignores these too (client CrewManager.cs:595); e.g. a row left over for a crew member
  -- who just became a Home & Harbor outpost dweller
  if not sel.IsOnPlayerTeam then return end
  local mine = Game.Client.Character
  if mine ~= nil and mine.ID == sel.ID then return end
  local st = CSC.state[sel.ID]
  if st == nil then
    -- a crew row the state doesn't list (it arrived before this body, or got lost): ask again
    -- Only in a campaign: outside one the server's state is always empty, so asking would never help
    -- (an unreadable Campaign keeps asking, the campaign behaviour).
    local okc, camp = pcall(function() return Game.GameSession.Campaign end)
    if okc and camp == nil then return end
    if sel.IsHuman and (CSC.lastClickHello == nil or now() - CSC.lastClickHello >= CSC.CLICK_HELLO_EVERY) then
      CSC.lastClickHello = now()
      CSC.helloMessage('click')
      CSC.notify(CSC.TEXT_UNLISTED)
    end
    return
  end
  if not st.free then
    if st.controller == '' and not ConvAction.IsDialogOpen and not cameraTransitionActive() then
      sendRequest(sel.ID)
    end
    return
  end
  p.PreventExecution = true
  if ConvAction.IsDialogOpen then
    CSC.notify(rules.message('dialogue'), true)
  elseif cameraTransitionActive() then
    -- silently ignored: a switch now would be undone when the transition restores its character
  elseif CSC.lastSwitchAt ~= nil and now() - CSC.lastSwitchAt < rules.COOLDOWN then
    CSC.notify(rules.message('cooldown', math.ceil(rules.COOLDOWN - (now() - CSC.lastSwitchAt))), true)
  else
    sendRequest(sel.ID)
  end
  return true
end

-- ---------- own control change: detected by watching Character.ID (lastNonNil), then UI housekeeping ----------

local function try(name, fn)
  local ok, err = pcall(fn)
  if not ok then log('housekeeping ' .. name .. ': ' .. tostring(err)) end
end

function CSC.afterOwnControlChange(newChar)
  local cm = crewManager()
  if cm then try('command ui', function() cm:DisableCommandUI() end) end
  -- Inventory.DraggingItems is a copied List (no Clear); GameScreen clears it once the button is up.
  try('drag', function() Inventory.DraggingSlot = nil end)
  try('hints', function() HintMgr.OnChangeCharacter() end)
  try('talents', function()
    local tm = GameSessS.TabMenuInstance
    if tm ~= nil and TabMenuS.SelectedTab == TALENTS then tm:SelectInfoFrameTab(TabMenuS.SelectedTab) end
  end)
  try('open state', function()
    local sel = newChar.SelectedItem
    local operating = sel ~= nil and sel:GetComponentString('Controller') ~= nil
    if not operating and newChar.SelectedCharacter == nil then
      if cm then cm:ResetCrewListOpenState() end
      ChatBoxS.ResetChatBoxOpenState()
    else
      if cm then cm:AutoHideCrewList() end
      ChatBoxS.AutoHideChatBox()
    end
  end)
end

function CSC.resetControl() CSC.lastNonNil = nil end

local nextFlipCheck = 0
function CSC.think()
  local cl = Game.Client
  if cl == nil then return end
  local mine = cl.Character
  if mine ~= nil then
    -- Record the new id before any side effect, so a throwing UI call can't re-fire this every frame.
    local prev = CSC.lastNonNil
    CSC.lastNonNil = mine.ID
    if prev ~= nil and mine.ID ~= prev and CSC.isActive() then
      CSC.lastSwitchAt = now()
      try('control change', function() CSC.afterOwnControlChange(mine) end)
      try('notify', function() CSC.notify('Now playing ' .. mine.Name) end)
      try('style', CSC.styleAll)
    end
  end
  if CSC.isActive() and now() >= nextFlipCheck then
    nextFlipCheck = now() + REBUILD_EVERY
    checkFlips()
  end
end

-- ---------- messages ----------

function CSC.applyState(entries)
  CSC.gotState = true   -- the server has our hello: stop resending it
  local st = {}
  for _, e in ipairs(entries) do st[e.id] = { controller = e.controller, free = e.free } end
  CSC.state = st
  if not CSC.isActive() then return end
  CSC.styleAll()
  local cm = crewManager()
  if cm ~= nil then CSC.heal(cm) end
end

-- Handlers first: state sent before Receive is registered is dropped (see book: Networking).
Networking.Receive('crewswap.state', safe('state', function(msg) CSC.applyState(codec.decode(msg)) end))
Networking.Receive('crewswap.denied', safe('denied', function(msg)
  local reason = msg:ReadString()
  local extra = msg:ReadSingle()
  CSC.notify(rules.message(reason, extra), true)
end))

-- Probe-install the patches; a failure means this client can't run the UI, which the hello reports.
-- Types are always named: untyped, the LuaCs plugin would pick the widest overload silently.
local function probe(id, class, method, types, fn, when)
  local ok, err = pcall(function() Hook.Patch(id, class, method, types, fn, when) end)
  if not ok then
    CSC.probesOk = false
    log('patch ' .. id .. ' failed: ' .. tostring(err))
  end
end

local okField, fieldErr = pcall(function()
  LuaUserData.MakeFieldAccessible(LuaUserData.RegisterType('Barotrauma.CrewManager'), 'crewList')
end)
if not okField then
  CSC.probesOk = false
  log('crewList access failed: ' .. tostring(fieldErr))
end

-- CrewManager.CharacterClicked(GUIComponent, object) (client CrewManager.cs:592)
local CLICK_SIG = { 'Barotrauma.GUIComponent', 'System.Object' }
probe('crewswap.click', 'Barotrauma.CrewManager', 'CharacterClicked', CLICK_SIG, function(cm, p)
  local ok, r = pcall(CSC.onClick, cm, p)
  if not ok then log('click error: ' .. tostring(r)); return end
  if r then return true end
end, Hook.HookMethodType.Before)

-- CrewManager.AddCharacterToCrewList(Character) (client CrewManager.cs:331)
probe('crewswap.row', 'Barotrauma.CrewManager', 'AddCharacterToCrewList', { 'Barotrauma.Character' }, function(cm, p)
  local ok, err = pcall(CSC.onRowAdded, cm, p)
  if not ok then log('row error: ' .. tostring(err)) end
end, Hook.HookMethodType.After)

Hook.Add('think', 'crewswap.client.think', safe('think', CSC.think))
-- Rows are built before roundStart fires, so only roundEnd forgets them.
Hook.Add('roundStart', 'crewswap.client.rs', safe('roundStart', CSC.resetControl))
Hook.Add('roundEnd', 'crewswap.client.re', safe('roundEnd', function()
  CSC.resetControl()
  CSC.rows, CSC.orig, CSC.builtPlayer = {}, {}, {}
  -- the next round's crewswap.state (sent at its round start) lists the new bodies
  CSC.state, CSC.missingSince, CSC.healLogged = {}, {}, {}
end))

-- 2 s after load the client is usually in the server's ConnectedClients (see book: Networking).
-- A hello that lands too early (slow join, mod download) is lost, so it is resent every 5 s
-- until the first crewswap.state answers it, at most HELLO_TRIES times.
CSC.HELLO_RETRY_MS = 5000
CSC.HELLO_TRIES = 12
CSC.helloTries = 0
CSC.gotState = false
function CSC.helloMessage(why)
  local m = Networking.Start('crewswap.hello')
  m:WriteString(build.BUILD)
  m:WriteBoolean(CSC.probesOk)
  Networking.Send(m)
  log('hello sent (' .. why .. '), probes ' .. (CSC.probesOk and 'ok' or 'FAILED'))
end

function CSC.sendHello()
  if CSC.gotState or CSC.helloTries >= CSC.HELLO_TRIES then return end
  CSC.helloTries = CSC.helloTries + 1
  if CSC.helloTries < CSC.HELLO_TRIES then   -- scheduled first: a throwing send still retries
    Timer.Wait(safe('hello', CSC.sendHello), CSC.HELLO_RETRY_MS)
  end
  CSC.helloMessage(tostring(CSC.helloTries))
end
Timer.Wait(safe('hello', CSC.sendHello), 2000)
-- The server asks again when it has no hello from us (e.g. after a server Lua reload).
Networking.Receive('crewswap.hello?', safe('hello?', function() CSC.helloMessage('asked') end))
