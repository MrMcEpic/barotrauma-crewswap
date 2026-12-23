-- client/main.lua against fake client globals (Networking, Hook, Timer, GUI, Game, CrewManager rows).
local codec = require('crewswap.core.statecodec')
local rules = require('crewswap.core.rules')
local BUILD = require('crewswap.shared.build').BUILD
local F = require('fakes')

local W

local function row(c)
  local r = { UserData = c, Color = 'white', HoverColor = 'hover', children = {}, RectTransform = {} }
  r.RectTransform.owner = r
  r.children[1] = { UserData = 'name', TextColor = 'job' }
  function r:FindChild(ud, rec)
    for _, ch in ipairs(self.children) do if ch.UserData == ud and (rec or ud ~= 'name') then return ch end end
  end
  function r:RemoveChild(ch)
    for i, x in ipairs(self.children) do if x == ch then table.remove(self.children, i) return end end
  end
  return r
end

local function char(id, o)
  local c = { ID = id, Name = 'c' .. id, IsPlayer = false, IsDead = false, Removed = false, IsOnPlayerTeam = true,
              IsHuman = true, TeamID = 1, Info = { ID = 1000 + id }, types = { ['Barotrauma.Character'] = true } }
  for k, v in pairs(o or {}) do c[k] = v end
  W.entities[id] = c
  return c
end

local function crewManager()
  -- infos: the client's characterInfos list; Contains is by reference, like the real List<CharacterInfo>
  -- (CharacterInfo overrides no Equals), so a ClientRead copy with the same id is a separate entry.
  local cm = { calls = {}, infos = {} }
  local function holds(info) for _, i in ipairs(cm.infos) do if i == info then return true end end return false end
  function cm:GetCharacterInfos(includeBench) return self.infos end
  function cm:RemoveCharacterInfo(info)
    for i, x in ipairs(self.infos) do if x == info then table.remove(self.infos, i) break end end
    self.calls[#self.calls + 1] = 'rminfo'
  end
  cm.crewList = { DraggedElement = nil, Content = { rows = {} } }
  local content = cm.crewList.Content
  function content:GetChildByUserData(c) for _, r in ipairs(self.rows) do if r.UserData == c then return r end end end
  function content:GetChildIndex(r) for i, x in ipairs(self.rows) do if x == r then return i - 1 end end return -1 end
  function cm:RemoveCharacterFromCrewList(c)
    for i, r in ipairs(content.rows) do if r.UserData == c then table.remove(content.rows, i) break end end
    self.calls[#self.calls + 1] = 'remove'
  end
  -- Like the real AddCharacter: builds the row via AddCharacterToCrewList, so the postfix runs.
  function cm:AddCharacter(c, changeItemTeams, createNetworkEvent)
    if W.addThrows then error('AddCharacter broke') end
    if W.addRejects3 and changeItemTeams ~= nil then error('no overload takes 3 arguments') end
    if c.Info ~= nil and not holds(c.Info) then self.infos[#self.infos + 1] = c.Info end
    self.calls[#self.calls + 1] = 'add'; self.addArgs = { changeItemTeams, createNetworkEvent }; W.addRow(c)
  end
  -- The crew-list half of AddCharacter only (client CrewManager.cs:331).
  function cm:AddCharacterToCrewList(c)
    if W.listThrows then error('AddCharacterToCrewList broke') end
    self.calls[#self.calls + 1] = 'addlist'; W.addRow(c)
  end
  function cm:GetReserveBenchInfos() return W.bench end
  -- What vanilla UpdateCrewManagerIfNecessary does to a bot missing from the server's CREW list:
  -- RemoveCharacter(c, removeInfo: true) drops the info and the crew-list row (CrewManager.cs:325).
  function cm:vanillaDrop(c)
    for i, r in ipairs(content.rows) do if r.UserData == c then table.remove(content.rows, i) break end end
    for i, x in ipairs(self.infos) do if x == c.Info then table.remove(self.infos, i) break end end
  end
  function cm:DisableCommandUI() self.calls[#self.calls + 1] = 'disablecmd' end
  function cm:ResetCrewListOpenState() self.calls[#self.calls + 1] = 'resetopen' end
  function cm:AutoHideCrewList() self.calls[#self.calls + 1] = 'autohide' end
  return cm
end

local function load(o)
  o = o or {}
  package.loaded['crewswap.client.main'] = nil
  W = { recv = {}, sent = {}, patches = {}, hooks = {}, waits = {}, msgs = {}, chat = {}, order = {},
        entities = {}, now = 50, statics = {}, bench = {} }
  W.statics['Barotrauma.Timing'] = setmetatable({}, { __index = function(_, k) if k == 'TotalTime' then return W.now end end })
  W.statics['Barotrauma.CoroutineManager'] = { IsCoroutineRunning = function(name) return W.transition == true end }
  W.statics['Barotrauma.ConversationAction'] = { IsDialogOpen = false }
  W.statics['Barotrauma.HintManager'] = { OnChangeCharacter = function() W.hinted = true end }
  W.statics['Barotrauma.TabMenu'] = { SelectedTab = 0 }
  W.statics['Barotrauma.GameSession'] = { TabMenuInstance = nil }
  W.statics['Barotrauma.ChatBox'] = { ResetChatBoxOpenState = function() W.chatReset = true end,
                                      AutoHideChatBox = function() W.chatHidden = true end }
  -- gameVersion = false: GameMain.Version unreadable
  local gv = o.gameVersion
  if gv == nil then gv = { Major = 1, Minor = 15, Build = 41, Revision = 0 } end
  W.statics['Barotrauma.GameMain'] = gv and { Version = gv } or {}
  _G.SERVER, _G.CLIENT = false, true
  _G.CharacterTeamType = { Team1 = 1, Team2 = 2, FriendlyNPC = 3 }
  _G.CSC = nil
  _G.Color = setmetatable({ Red = 'red', LightGreen = 'green' }, { __call = function(_, r, g, b, a) return 'grey' end })
  _G.Vector2 = function(x, y) return { x = x, y = y } end
  _G.ChatMessageType = { Server = 3, Error = 1 }
  _G.Inventory = { DraggingSlot = 'slot' }
  _G.Entity = { FindEntityByID = function(id) return W.entities[id] end }
  _G.GUI = {
    AddMessage = function(text, color) W.msgs[#W.msgs + 1] = { text = text, color = color } end,
    RectTransform = function(size, parent, anchor) return { parent = parent } end,
    TextBlock = function(rt, text)
      local b = { Text = text }
      local owner = rt.parent.owner
      owner.children[#owner.children + 1] = b
      return b
    end,
    Anchor = { CenterRight = 5 }, Alignment = { CenterRight = 6 }, GUIStyle = { SmallFont = 'small' },
  }
  _G.LuaUserData = {
    CreateStatic = function(name) return W.statics[name] or {} end,
    IsTargetType = function(x, ty) return type(x) == 'table' and x.types ~= nil and x.types[ty] == true end,
    RegisterType = function(name) return { name = name } end,
    MakeFieldAccessible = function() if o.fieldFails then error('no field') end end,
  }
  _G.Networking = {
    Receive = function(name, fn) W.recv[name] = fn; W.order[#W.order + 1] = 'recv:' .. name end,
    Start = function(name) local b = F.buffer(); b.name = name; return b end,
    Send = function(m) W.sent[#W.sent + 1] = m; W.order[#W.order + 1] = 'send:' .. m.name end,
  }
  _G.Hook = {
    HookMethodType = { Before = 'B', After = 'A' },
    Patch = function(id, class, method, types, fn, when)
      W.order[#W.order + 1] = 'patch:' .. id
      if o.failPatch == id then error('method not found') end
      assert(type(types) == 'table', 'client patch ' .. id .. ' must name its parameter types')
      W.patches[id] = { class = class, method = method, types = types, fn = fn, when = when }
    end,
    Add = function(ev, id, fn) W.hooks[ev] = fn end,
  }
  _G.Timer = { Wait = function(fn, ms)
    local quiet = function() local rp = print; print = function() end; fn(); print = rp end
    W.waits[#W.waits + 1] = { fn = quiet, ms = ms }
  end }
  W.cm = crewManager()
  W.me = char(1, { Name = 'Me', IsPlayer = true })
  _G.Game = {
    IsMultiplayer = true,
    GameSession = { CrewManager = W.cm, Campaign = {} },
    Client = { Character = W.me, EndCinematic = nil },
  }
  function Game.Client:AddChatMessage(text, ty) W.chat[#W.chat + 1] = { text = text, ty = ty } end
  function W.addRow(c)
    local r = row(c)
    table.insert(W.cm.crewList.Content.rows, r)
    local p = { character = c, ReturnValue = r }
    local n = select('#', W.patches['crewswap.row'].fn(W.cm, p))
    W.lastRowReturns = n
    return r
  end
  local realPrint = print
  print = function() end
  local ok, err = pcall(dofile, 'mod/CrewSwap/Lua/crewswap/client/main.lua')
  print = realPrint
  assert(ok, err)
  return W
end

local function stateMsg(entries)
  local b = F.buffer()
  codec.encode(b, entries)
  return b
end

local function state(entries) W.recv['crewswap.state'](stateMsg(entries)) end

-- A row tick: think after REBUILD_EVERY has passed.
local function tick(dt)
  W.now = W.now + (dt or 1)
  W.hooks.think()
end

local function hasRow(c) return W.cm.crewList.Content:GetChildByUserData(c) ~= nil end

local function quietly(fn)
  local lines, rp = {}, print
  print = function(s) lines[#lines + 1] = tostring(s) end
  local ok, err = pcall(fn)
  print = rp
  assert(ok, err)
  return lines
end

local function click(sel)
  local p = { selection = sel }
  local r = W.patches['crewswap.click'].fn(W.cm, p)
  return r, p
end

return {
 ['client: handlers registered before patches and before the hello'] = function(t)
   load()
   t.eq(W.order[1], 'recv:crewswap.state'); t.eq(W.order[2], 'recv:crewswap.denied')
   t.eq(#W.sent, 0, 'hello waits')
   t.eq(#W.waits, 1); t.eq(W.waits[1].ms, 2000)
   W.waits[1].fn()
   local m = W.sent[1]
   t.eq(m.name, 'crewswap.hello')
   t.eq(m:ReadString(), BUILD); t.eq(m:ReadBoolean(), true)
 end,
 ['client: patches are Before CharacterClicked and After AddCharacterToCrewList'] = function(t)
   load()
   t.eq(W.patches['crewswap.click'].method, 'CharacterClicked'); t.eq(W.patches['crewswap.click'].when, 'B')
   t.eq(W.patches['crewswap.row'].method, 'AddCharacterToCrewList'); t.eq(W.patches['crewswap.row'].when, 'A')
   t.eq(table.concat(W.patches['crewswap.click'].types, ','), 'Barotrauma.GUIComponent,System.Object')
   t.eq(table.concat(W.patches['crewswap.row'].types, ','), 'Barotrauma.Character')
 end,
 ['client: a failed patch or field probe reports probes false in the hello'] = function(t)
   for _, o in ipairs({ { failPatch = 'crewswap.row' }, { failPatch = 'crewswap.click' }, { fieldFails = true } }) do
     load(o)
     W.waits[1].fn()
     local m = W.sent[1]; m:ReadString()
     t.eq(m:ReadBoolean(), false)
   end
 end,
 ['client: state message fills CSC.state by entity id'] = function(t)
   load()
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true }, { id = 8, controller = 'Bob', free = false } }))
   t.eq(CSC.state[7].free, true); t.eq(CSC.state[7].controller, '')
   t.eq(CSC.state[8].controller, 'Bob'); t.eq(CSC.state[8].free, false)
   W.recv['crewswap.state'](stateMsg({ { id = 8, controller = '', free = true } }))
   t.eq(CSC.state[7], nil, 'replaced, not merged')
 end,
 ['client: click on a free bot sends the request and prevents vanilla'] = function(t)
   load()
   local bot = char(7)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   local r, p = click(bot)
   t.eq(r, true); t.eq(p.PreventExecution, true)
   local m = W.sent[#W.sent]
   t.eq(m.name, 'crewswap.request'); t.eq(m:ReadUInt16(), 7)
 end,
 ['client: clicks stay vanilla for taken, own, unknown rows, non-characters and singleplayer'] = function(t)
   load()
   local bot, taken, unknown = char(7), char(8), char(9)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true }, { id = 8, controller = 'Bob', free = false },
                                        { id = 1, controller = 'Me', free = true } }))
   for _, sel in ipairs({ taken, W.me, unknown, { ID = 7 }, nil }) do
     local r, p = click(sel)
     t.eq(r, nil); t.eq(p.PreventExecution, nil)
   end
   Game.IsMultiplayer = false
   local r, p = click(bot)
   t.eq(r, nil); t.eq(p.PreventExecution, nil)
   for _, m in ipairs(W.sent) do t.ok(m.name ~= 'crewswap.request', 'no request') end
   t.eq(#W.sent, 1, 'only the unknown row asked for the state again')
 end,
 ['client: a click on a character not on the player team stays vanilla (no request)'] = function(t)
   load()
   local npc = char(7, { IsOnPlayerTeam = false })   -- e.g. a Home & Harbor outpost dweller
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   local r, p = click(npc)
   t.eq(r, nil); t.eq(p.PreventExecution, nil)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = false } }))
   r, p = click(npc)
   t.eq(r, nil); t.eq(#W.sent, 0)
 end,
 ['client: click on a crew bot that is not Free for me asks the server, which says why; vanilla runs'] = function(t)
   load()
   local bot = char(7)   -- e.g. another player's idle home under protect, or an unconscious bot
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = false } }))
   local r, p = click(bot)
   t.eq(r, nil); t.eq(p.PreventExecution, nil, 'vanilla camera behaviour kept')
   local m = W.sent[#W.sent]
   t.eq(m.name, 'crewswap.request'); t.eq(m:ReadUInt16(), 7)
   -- the local guards still apply: no request inside a conversation
   W.statics['Barotrauma.ConversationAction'].IsDialogOpen = true
   local n = #W.sent
   click(bot)
   t.eq(#W.sent, n)
 end,
 ['client: rows that are not Free for me (and not taken) get a dimmed name'] = function(t)
   load()
   local bot = char(7)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = false } }))
   local r = W.addRow(bot)
   t.eq(r.children[1].TextColor, 'grey', 'dimmed'); t.eq(r.Color, 'white', 'row colour unchanged')
   t.eq(r:FindChild('crewswap.label', false), nil)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   t.eq(r.children[1].TextColor, 'job', 'Free again: original colour')
 end,
 ['client: the hello is resent every 5 s until the first state arrives (at most 12 tries)'] = function(t)
   load()
   W.waits[1].fn()
   t.eq(#W.sent, 1)
   t.eq(W.waits[2].ms, 5000)
   W.waits[2].fn()
   t.eq(#W.sent, 2); t.eq(W.sent[2].name, 'crewswap.hello')
   W.recv['crewswap.state'](stateMsg({}))
   W.waits[3].fn()
   t.eq(#W.sent, 2, 'no resend once state arrived')
   t.eq(W.waits[4], nil, 'and no further retry')
   load()
   local i = 1
   while W.waits[i] do W.waits[i].fn(); i = i + 1 end
   t.eq(#W.sent, 12, 'capped')
 end,
 ['client: the server asking for a hello gets one at once, even after state arrived'] = function(t)
   load()
   W.recv['crewswap.state'](stateMsg({}))
   t.ok(W.recv['crewswap.hello?'] ~= nil, 'handler registered')
   W.recv['crewswap.hello?'](F.buffer())
   local m = W.sent[#W.sent]
   t.eq(m.name, 'crewswap.hello'); t.eq(m:ReadString(), BUILD)
 end,
 ['client: click while dead (no character) on a free bot still requests'] = function(t)
   load()
   local bot = char(7)
   Game.Client.Character = nil
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   local r = click(bot)
   t.eq(r, true); t.eq(W.sent[#W.sent].name, 'crewswap.request')
 end,
 ['client: dialogue and camera transition block locally without a request'] = function(t)
   load()
   local bot = char(7)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   W.statics['Barotrauma.ConversationAction'].IsDialogOpen = true
   local r, p = click(bot)
   t.eq(r, true); t.eq(p.PreventExecution, true)
   t.eq(W.msgs[#W.msgs].text, rules.message('dialogue')); t.eq(W.msgs[#W.msgs].color, 'red')
   W.statics['Barotrauma.ConversationAction'].IsDialogOpen = false
   W.transition = true
   r, p = click(bot)
   t.eq(r, true); t.eq(p.PreventExecution, true)
   W.transition = false
   Game.Client.EndCinematic = { Running = true }
   click(bot)
   t.eq(#W.sent, 0)
 end,
 ['client: own control change notifies once, does housekeeping and starts the cooldown echo'] = function(t)
   load()
   state({})
   W.hooks.think()
   t.eq(#W.msgs, 0, 'first body is not a switch')
   local bot = char(7, { Name = 'Ann' })
   Game.Client.Character = bot
   W.hooks.think()
   t.eq(W.msgs[1].text, '[CrewSwap] Now playing Ann'); t.eq(W.msgs[1].color, 'green')
   t.eq(W.chat[1].text, '[CrewSwap] Now playing Ann'); t.eq(W.chat[1].ty, 3)
   t.eq(Inventory.DraggingSlot, nil); t.eq(W.hinted, true); t.eq(W.chatReset, true)
   t.eq(W.cm.calls[1], 'disablecmd')
   W.hooks.think()
   t.eq(#W.msgs, 1, 'no repeat while unchanged')
   -- cooldown echo: within 3 s a click on a free bot shows seconds and sends nothing
   local other = char(9)
   W.recv['crewswap.state'](stateMsg({ { id = 9, controller = '', free = true } }))
   W.now = W.now + 1
   click(other)
   t.eq(W.msgs[#W.msgs].text, rules.message('cooldown', 2)); t.eq(#W.sent, 0)
   W.now = W.now + 2.5
   click(other)
   t.eq(W.sent[#W.sent].name, 'crewswap.request')
 end,
 ['client: a throwing UI call during a control change fires once and fails open'] = function(t)
   for _, mode in ipairs({ 'chat', 'textblock' }) do
     load()
     local taken = char(8)
     W.recv['crewswap.state'](stateMsg({ { id = 8, controller = 'Bob', free = false }, { id = 9, controller = '', free = true } }))
     if mode == 'chat' then
       function Game.Client:AddChatMessage() error('chat broke') end
     else
       GUI.TextBlock = function() error('textblock broke') end
       W.addRow(taken)   -- label creation fails inside the (pcall'd) postfix; styleAll will retry and throw
     end
     W.hooks.think()
     Game.Client.Character = char(7, { Name = 'Ann' })
     W.hooks.think()
     t.eq(#W.msgs, 1, mode .. ': notified once')
     t.eq(W.msgs[1].text, '[CrewSwap] Now playing Ann', mode)
     t.eq(W.cm.calls[1], 'disablecmd', mode)
     local ncalls, changedAt = #W.cm.calls, CSC.lastSwitchAt
     W.now = W.now + 1
     W.hooks.think()
     t.eq(#W.msgs, 1, mode .. ': second think does not re-fire')
     t.eq(#W.cm.calls, ncalls, mode .. ': no repeated housekeeping')
     t.eq(CSC.lastSwitchAt, changedAt, mode .. ': cooldown not reset')
     W.now = W.now + 2.5
     click(char(9))
     t.eq(W.sent[#W.sent].name, 'crewswap.request', mode .. ': click after 3 s requests')
   end
 end,
 ['client: a nil frame between old and new body still counts as a switch'] = function(t)
   load()
   state({})
   W.hooks.think()
   Game.Client.Character = nil; W.hooks.think()
   Game.Client.Character = char(7, { Name = 'Ann' }); W.hooks.think()
   t.eq(W.msgs[1].text, '[CrewSwap] Now playing Ann')
 end,
 ['client: round start and end reset the control watch'] = function(t)
   for _, ev in ipairs({ 'roundStart', 'roundEnd' }) do
     load()
     state({})
     W.hooks.think()
     W.hooks[ev]()
     Game.Client.Character = char(7); W.hooks.think()
     t.eq(#W.msgs, 0, ev)
   end
 end,
 ['client: denied shows the rules message as an error'] = function(t)
   load()
   local m = F.buffer(); m:WriteString('cooldown'); m:WriteSingle(2)
   W.recv['crewswap.denied'](m)
   t.eq(W.msgs[1].text, rules.message('cooldown', 2)); t.eq(W.msgs[1].color, 'red')
   t.eq(W.chat[1].ty, 1)
   m = F.buffer(); m:WriteString('taken'); m:WriteSingle(0)
   W.recv['crewswap.denied'](m)
   t.eq(W.msgs[2].text, rules.message('taken'))
 end,
 ['client: row postfix returns nothing and styles taken rows grey with the controller name'] = function(t)
   load()
   local bot = char(7)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = 'Bob', free = false } }))
   local r = W.addRow(bot)
   t.eq(W.lastRowReturns, 0, 'bare return')
   t.eq(r.Color, 'grey'); t.eq(r.HoverColor, 'grey'); t.eq(r.children[1].TextColor, 'grey')
   local label = r:FindChild('crewswap.label', false)
   t.ok(label, 'label'); t.eq(label.Text, 'Bob'); t.eq(label.CanBeFocused, false)
   -- free again: originals restored and the label removed
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = '', free = true } }))
   t.eq(r.Color, 'white'); t.eq(r.HoverColor, 'hover'); t.eq(r.children[1].TextColor, 'job')
   t.eq(r:FindChild('crewswap.label', false), nil)
 end,
 ['client: postfix ignores a nil row (row already existed)'] = function(t)
   load()
   local p = { character = char(7), ReturnValue = nil }
   t.eq(select('#', W.patches['crewswap.row'].fn(W.cm, p)), 0)
   t.eq(CSC.rows[7], nil)
 end,
 ['client: rows built before the Lua state are adopted on a state message'] = function(t)
   load()
   local bot = char(7)
   local r = row(bot); table.insert(W.cm.crewList.Content.rows, r)
   W.recv['crewswap.state'](stateMsg({ { id = 7, controller = 'Bob', free = false } }))
   t.eq(r.Color, 'grey'); t.eq(CSC.rows[7], bot)
 end,
 ['client: a row is rebuilt in place when IsPlayer flips, but not mid-drag'] = function(t)
   load()
   local a, bot = char(5), char(7, { IsPlayer = true })
   state({ { id = 5, controller = '', free = true }, { id = 7, controller = '', free = true },
           { id = 8, controller = '', free = true } })
   W.addRow(a); W.addRow(bot); W.addRow(char(8))
   bot.IsPlayer = false
   W.cm.crewList.DraggedElement = 'dragging'
   W.hooks.think()
   t.eq(#W.cm.calls, 0, 'not while dragging')
   W.cm.crewList.DraggedElement = nil
   local repositioned
   W.now = W.now + 1
   local realAdd = W.addRow
   W.addRow = function(c)
     local r = realAdd(c)
     function r.RectTransform:RepositionChildInHierarchy(i) repositioned = i end
     return r
   end
   W.hooks.think()
   t.eq(W.cm.calls[1], 'remove'); t.eq(W.cm.calls[2], 'add'); t.eq(repositioned, 1)
   t.eq(W.cm.addArgs[1], false); t.eq(W.cm.addArgs[2], false)
   t.eq(CSC.builtPlayer[7], false)
   W.now = W.now + 1
   W.hooks.think()
   t.eq(#W.cm.calls, 2, 'no second rebuild')
 end,
 ['client: a rebuild falls back to one-argument AddCharacter, so the row is never lost'] = function(t)
   load()
   local bot = char(7, { IsPlayer = true })
   state({ { id = 7, controller = '', free = true } })
   W.addRow(bot)
   bot.IsPlayer = false
   W.addRejects3 = true
   W.now = W.now + 1
   W.hooks.think()
   t.eq(W.cm.calls[1], 'remove'); t.eq(W.cm.calls[2], 'add')
   t.eq(W.cm.addArgs[1], nil, 'the one-argument form was used')
   t.ok(W.cm.crewList.Content:GetChildByUserData(bot) ~= nil, 'row rebuilt')
 end,
 ['client heal: a crew row vanilla removed on a CREW packet comes back after the grace, logged once'] = function(t)
   load()
   local home = char(7, { Name = 'Ann' })   -- e.g. A's home body, AI-driven while A borrows a bot
   state({ { id = 7, controller = '', free = true } })
   W.addRow(home)
   W.cm:vanillaDrop(home)
   local lines = quietly(function() tick(1) end)
   t.eq(hasRow(home), false, 'not before the grace (a fresh state may still drop it)')
   t.eq(CSC.rows[7], home, 'checkFlips keeps tracking a live crew row')
   lines = quietly(function() tick(3) end)
   t.ok(hasRow(home), 'restored')
   t.eq(W.cm.calls[#W.cm.calls], 'add'); t.eq(W.cm.addArgs[1], false); t.eq(W.cm.addArgs[2], false)
   t.eq(#lines, 1); t.eq(lines[1], '[CrewSwap] client: row for Ann vanished, restored')
   t.eq(CSC.rows[7], home)
   -- removed again (another packet): restored again, but logged once per round
   W.cm:vanillaDrop(home)
   lines = quietly(function() tick(1); tick(3) end)
   t.ok(hasRow(home)); t.eq(#lines, 0)
   -- and the restored row still switches
   local r = click(home)
   t.eq(r, true); t.eq(W.sent[#W.sent].name, 'crewswap.request')
 end,
 ['client heal: AddCharacter throwing falls back to AddCharacterToCrewList'] = function(t)
   load()
   local bot = char(7)
   state({ { id = 7, controller = '', free = true } })
   W.addThrows = true
   quietly(function() tick(1); tick(3) end)
   t.ok(hasRow(bot)); t.eq(W.cm.calls[#W.cm.calls], 'addlist')
 end,
 ['client heal: when every add path throws, the row is restored on a later tick'] = function(t)
   load()
   local bot = char(7)
   state({ { id = 7, controller = '', free = true } })
   W.addThrows, W.listThrows = true, true
   quietly(function() tick(1); tick(3); tick(1) end)
   t.eq(hasRow(bot), false)
   W.addThrows, W.listThrows = false, false
   quietly(function() tick(1) end)
   t.ok(hasRow(bot), 'restored once the add works again')
 end,
 ['client heal: skips non-Team1, dead, removed, unlisted and benched characters'] = function(t)
   load()
   local dweller = char(7, { TeamID = 3, IsOnPlayerTeam = false })   -- Home & Harbor outpost dweller
   local dead, gone, unlisted = char(8, { IsDead = true }), char(9, { Removed = true }), char(10)
   local benched = char(11)                                     -- its info is in the client's reserve bench
   local flagged = char(12); flagged.Info.IsOnReserveBench = true
   local notChar = char(13); notChar.types = {}
   W.bench = { { ID = 1011 } }
   state({ { id = 7, controller = '', free = true }, { id = 8, controller = '', free = true },
           { id = 9, controller = '', free = true }, { id = 11, controller = '', free = true },
           { id = 12, controller = '', free = true }, { id = 13, controller = '', free = true },
           { id = 99, controller = '', free = true } })   -- 99: not spawned on this client
   quietly(function() tick(1); tick(3); tick(3) end)
   t.eq(#W.cm.calls, 0, 'nothing re-added')
   for _, c in ipairs({ dweller, dead, gone, unlisted, benched, flagged, notChar }) do t.eq(hasRow(c), false) end
 end,
 ['client heal: a bot benched then returned mid-round keeps one info (the ClientRead copy is replaced)'] = function(t)
   load()
   local bot = char(7, { Name = 'Yuri' })
   state({ { id = 7, controller = '', free = true } })
   W.cm.infos = { bot.Info }; W.addRow(bot)
   -- benched: the CREW packet drops its row and info, the bench holds a fresh copy
   W.cm:vanillaDrop(bot); W.bench = { { ID = 1007, IsOnReserveBench = true } }
   quietly(function() tick(1); tick(3) end)
   t.eq(hasRow(bot), false, 'benched: no heal')
   -- back to active service: the next CREW packet's toAdd appends another ClientRead copy, no row
   W.bench = {}
   local copy = { ID = 1007 }
   W.cm.infos[#W.cm.infos + 1] = copy
   quietly(function() tick(1); tick(3) end)
   t.ok(hasRow(bot), 'row restored')
   local n = 0
   for _, i in ipairs(W.cm.infos) do if i.ID == 1007 then n = n + 1 end end
   t.eq(n, 1, 'one info for the id, as vanilla keeps after a spawn (CharacterNetworking.cs:789)')
   t.ok(rawequal(W.cm.infos[1], bot.Info), "the body's own info is the one kept")
 end,
 ['client heal: a rebuild leaves the info list alone'] = function(t)
   load()
   local bot = char(7)
   state({ { id = 7, controller = '', free = true } })
   W.cm.infos = { bot.Info }; W.addRow(bot)
   bot.IsPlayer = true
   quietly(function() tick(1) end)
   t.ok(hasRow(bot)); t.eq(#W.cm.infos, 1); t.ok(rawequal(W.cm.infos[1], bot.Info))
   for _, call in ipairs(W.cm.calls) do t.ok(call ~= 'rminfo', 'nothing removed') end
 end,
 ['client heal: a crew member who leaves Team1 or the state is not re-added'] = function(t)
   load()
   local bot, fired = char(7), char(8)
   state({ { id = 7, controller = '', free = true }, { id = 8, controller = '', free = true } })
   W.addRow(bot); W.addRow(fired)
   bot.TeamID = 3; W.cm:vanillaDrop(bot)                      -- became a dweller
   W.cm:vanillaDrop(fired)
   quietly(function() tick(1) end)
   state({ { id = 7, controller = '', free = true } })         -- the server's refresh after the fire
   quietly(function() tick(3); tick(3) end)
   t.eq(hasRow(bot), false); t.eq(hasRow(fired), false)
   t.eq(CSC.rows[8], nil, 'an unlisted character without a row is forgotten')
 end,
 ['client: outside a campaign a click on an unlisted crew member stays vanilla and silent'] = function(t)
   load()
   Game.GameSession.Campaign = nil
   state({})
   local n, m = #W.sent, #W.msgs
   local r, p = click(char(7))
   t.eq(r, nil); t.eq(p.PreventExecution, nil)
   t.eq(#W.sent, n, 'no hello'); t.eq(#W.msgs, m, 'no notice')
 end,
 ['client: a click on a crew member missing from the state asks the server again'] = function(t)
   load()
   state({})
   local bot = char(7)
   local r, p = click(bot)
   t.eq(r, nil); t.eq(p.PreventExecution, nil, 'vanilla runs')
   t.eq(W.sent[#W.sent].name, 'crewswap.hello')
   t.eq(W.msgs[#W.msgs].text, '[CrewSwap] That crew member is not in the list from the server yet. Refreshing it; try again in a moment.')
   t.eq(W.msgs[#W.msgs].color, 'green')
   local n, m = #W.sent, #W.msgs
   click(bot)
   t.eq(#W.sent, n, 'no second hello within 5 s'); t.eq(#W.msgs, m)
   W.now = W.now + 5
   click(bot)
   t.eq(#W.sent, n + 1)
   -- non-humans and characters off the player team stay silent
   click(char(8, { IsHuman = false })); click(char(9, { IsOnPlayerTeam = false }))
   t.eq(#W.sent, n + 1)
 end,
 ['client: nothing rebuilds, heals or hijacks clicks before the server answers'] = function(t)
   load()
   local bot = char(7, { IsPlayer = true })
   W.addRow(bot)
   t.eq(CSC.rows[7], nil, 'row postfix inert')
   bot.IsPlayer = false
   W.cm:vanillaDrop(bot)
   quietly(function() tick(1); tick(3) end)
   t.eq(#W.cm.calls, 0)
   local r, p = click(bot)
   t.eq(r, nil); t.eq(p.PreventExecution, nil); t.eq(#W.sent, 0)
   Game.Client.Character = char(8, { Name = 'Ann' }); W.hooks.think()
   t.eq(#W.msgs, 0, 'no switch housekeeping either')
 end,
 ['client: a game version other than the build target stays inert after state arrives'] = function(t)
   for _, gv in ipairs({ { Major = 1, Minor = 15, Build = 38, Revision = 1 }, { Major = 1, Minor = 15, Build = 410, Revision = 0 } }) do
     load({ gameVersion = gv })
     t.eq(CSC.versionOk, false, gv.Build)
     local bot = char(7, { IsPlayer = true })
     state({ { id = 7, controller = '', free = true } })
     W.addRow(bot)
     bot.IsPlayer = false
     W.cm:vanillaDrop(bot)
     quietly(function() tick(1); tick(3) end)
     t.eq(#W.cm.calls, 0)
     local r = click(bot)
     t.eq(r, nil); t.eq(#W.sent, 0)
   end
   load()
   t.eq(CSC.versionOk, true, '1.15.41.0 matches')
   -- unreadable (the client sandbox may refuse System.Version): left to the server's gate
   load({ gameVersion = false })
   t.eq(CSC.versionOk, true, 'unreadable fails open')
 end,
 ['client: roundEnd clears the state and the per-round heal log'] = function(t)
   load()
   local bot = char(7, { Name = 'Ann' })
   state({ { id = 7, controller = '', free = true } })
   W.addRow(bot); W.cm:vanillaDrop(bot)
   local lines = quietly(function() tick(1); tick(3) end)
   t.eq(#lines, 1)
   W.hooks.roundEnd()
   t.eq(next(CSC.state), nil, 'state cleared')
   t.eq(next(CSC.rows), nil)
   W.cm:vanillaDrop(bot)
   quietly(function() tick(1); tick(3) end)
   t.eq(hasRow(bot), false, 'no stale state to heal from')
   state({ { id = 7, controller = '', free = true } })
   lines = quietly(function() tick(1); tick(3) end)
   t.ok(hasRow(bot)); t.eq(#lines, 1, 'logged again in the new round')
 end,
 ['client: a rebuild whose remove throws keeps the row; a lost rebuild is healed'] = function(t)
   load()
   local bot = char(7, { IsPlayer = true })
   state({ { id = 7, controller = '', free = true } })
   W.addRow(bot)
   bot.IsPlayer = false
   local realRemove = W.cm.RemoveCharacterFromCrewList
   W.cm.RemoveCharacterFromCrewList = function() error('remove broke') end
   quietly(function() tick(1) end)
   t.ok(hasRow(bot), 'row kept')
   W.cm.RemoveCharacterFromCrewList = realRemove
   W.addThrows, W.listThrows = true, true
   quietly(function() tick(1) end)
   t.eq(hasRow(bot), false, 'rebuild lost it')
   W.addThrows, W.listThrows = false, false
   quietly(function() tick(1); tick(3) end)
   t.ok(hasRow(bot), 'healed'); t.eq(CSC.builtPlayer[7], false)
 end,
}
