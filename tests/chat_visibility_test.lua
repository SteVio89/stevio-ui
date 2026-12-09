-- Run with: lua tests/chat_visibility_test.lua  (from the repo root)
-- When the chat hides by itself: only after popping up for a message, never
-- once the player opened it or did something with it (#37).
local check, loadAddonFile = dofile("tests/helpers.lua")

-- Timers fire only when the test says so.
local timers = {}
_G.C_Timer = {
	NewTimer = function(_, callback)
		local timer = { callback = callback }
		function timer:Cancel()
			self.cancelled = true
		end
		timers[#timers + 1] = timer
		return timer
	end,
}
local function FireTimers()
	local due = timers
	timers = {}
	for _, timer in ipairs(due) do
		if not timer.cancelled then
			timer.callback()
		end
	end
end

local function Stub() end
local function NotShown()
	return false
end
local ns = {
	config = { chat = { autoShowDuration = 8, main = { enabled = true, key = "main" } } },
	ChatInternal = { state = {} },
	RegisterModule = function()
		return {}
	end,
}
local C = ns.ChatInternal
local state = C.state
local channel = { key = "guild", messages = { {} }, unread = 0 }
C.Selected = function()
	return state.selected and channel
end
C.RenderMessages = Stub
C.ShowChannel = function(key)
	state.selected = key
	return channel
end
C.Attended = function()
	return state.manual or state.typing
end
C.MarkRead, C.RefreshSidebar, C.UpdateBadge, C.ApplyBlizzardVisibility = Stub, Stub, Stub, Stub
C.ClearPreview = Stub
C.ui = {
	frame = { SetShown = Stub, IsVisible = NotShown, IsMouseOver = NotShown },
	input = {},
	copy = { IsShown = NotShown },
}
-- Typing happens in Blizzard's input box (Input.lua), which only the game
-- opens; picking a channel while typing switches the box to it.
local retargeted = 0
C.RetargetTyping = function()
	retargeted = retargeted + 1
end
loadAddonFile("Modules/Chat/Chat.lua", ns)

local function Reset()
	state.manual, state.typing, state.autoTimer, state.selected = false, false, nil, "guild"
	state.peekReturn = nil
	timers = {}
	C.Update()
end

-- A message pops up the hidden chat and it hides again by itself.
Reset()
check(C.hidden, "starts hidden")
C.StartAutoTimer(8)
C.Update()
check(not C.hidden, "message pops up the chat")
FireTimers()
check(C.hidden, "popped-up chat hides by itself")

-- Opened with the toggle key: no message hides it.
Reset()
ns.ToggleChat()
C.StartAutoTimer(8)
C.Update()
FireTimers()
check(not C.hidden, "chat opened by hand stays open")
ns.ToggleChat()
check(C.hidden, "toggled closed")

-- Popped up for a message: the toggle key hides it right away (#50).
Reset()
C.StartAutoTimer(8)
C.Update()
ns.ToggleChat()
check(C.hidden and not state.autoTimer, "toggle hides a popped-up chat")
ns.ToggleChat()
check(not C.hidden and state.manual, "and opens it again by hand")

-- The chat input key on a popped-up chat keeps it open.
Reset()
C.StartAutoTimer(8)
C.Update()
ns.FocusChatInput()
FireTimers()
check(not C.hidden and state.manual, "focusing the input pins a popped-up chat")
check(retargeted == 1, "the chat input key only switches a line being typed, it opens nothing")

-- Popped up, then the player picks a channel or starts typing: stays open.
Reset()
C.StartAutoTimer(8)
C.Update()
C.Select("party")
FireTimers()
check(not C.hidden, "picking a channel in the popped-up chat keeps it open")

Reset()
C.StartAutoTimer(8)
C.Update()
C.Pin() -- what typing (input focus, Enter, a slash command) does
state.typing = true
C.Update()
state.typing = false -- the line is sent
C.Update()
FireTimers()
check(not C.hidden, "typing into the popped-up chat keeps it open after sending")

-- Picking a channel of the hidden chat (a key binding) doesn't open it.
Reset()
C.Select("party")
check(C.hidden and not state.manual, "selecting in the hidden chat doesn't open it")

-- With no channel open yet (login) the chat starts on Main (#65).
Reset()
state.selected = nil
C.Update()
check(state.selected == "main", "the chat starts on Main")

-- A message peeks at its channel in the hidden chat; once the chat hides
-- again, the channel open before comes back (#65: login left it on System).
local function PeekAt(key)
	C.Peek(key)
	C.StartAutoTimer(8)
	C.Update()
end

Reset()
PeekAt("system")
check(not C.hidden and state.selected == "system", "the popped-up chat shows the message's channel")
PeekAt("party")
check(state.selected == "party", "a later message peeks at its channel")
FireTimers()
check(C.hidden and state.selected == "guild", "hidden again, the channel open before comes back")
ns.ToggleChat()
check(state.selected == "guild", "opened by hand on the channel open before")

-- Closing the popped-up chat with the toggle key ends the peek as well.
Reset()
PeekAt("system")
ns.ToggleChat()
check(C.hidden and state.selected == "guild", "toggled closed: the channel open before comes back")

-- Opened or picked in during a peek: the chat stays on that channel.
Reset()
PeekAt("system")
ns.ToggleChat()
ns.ToggleChat()
check(not C.hidden and state.selected == "guild", "toggled closed and open again: no peek left")
ns.ToggleChat()

Reset()
PeekAt("system")
ns.FocusChatInput()
ns.ToggleChat()
check(C.hidden and state.selected == "system", "typing into the peeked channel keeps it")

Reset()
PeekAt("system")
C.Select("party")
FireTimers()
ns.ToggleChat()
ns.ToggleChat()
check(state.selected == "party", "a channel picked during a peek stays picked")

-- A focus channel opened in the chat the player opened is no peek.
Reset()
ns.ToggleChat()
PeekAt("system")
ns.ToggleChat()
check(C.hidden and state.selected == "system", "focus channel in the open chat stays")

-- Modules following the chat (the damage meter, #111) hear of each change once.
local heard = {}
ns.SafeCall = function(fn, ...)
	return pcall(fn, ...)
end
ns.OnChatVisibility(function(hidden)
	heard[#heard + 1] = hidden
end)
Reset()
C.Update()
ns.ToggleChat()
C.Update()
ns.ToggleChat()
check(#heard == 2 and heard[1] == false and heard[2] == true, "chat visibility announced on change only")

-- Deleting the open channel goes back to where the chat opens (Main); other
-- channels leave the open one alone.
do
	local deleted = {}
	C.store = {
		Delete = function(_, key)
			deleted[#deleted + 1] = key
			return key ~= "guild"
		end,
		Ensure = function(_, key, opts)
			C.store.ensured = { key = key, opts = opts }
		end,
	}
	Reset()
	state.selected = "whisper:Bob"
	C.DeleteChannel("whisper:Bob")
	check(state.selected == "main", "deleting the open channel opens Main")
	C.DeleteChannel("party")
	check(state.selected == "main" and #deleted == 2, "deleting another channel keeps the open one")
	C.DeleteChannel("guild")
	check(state.selected == "main", "a channel that can't be deleted changes nothing")

	-- A click on a name opens the whisper channel with them; the next line goes there.
	ns.ChatHistory = {
		WhisperKey = function(name)
			return "whisper:" .. name
		end,
	}
	_G.Ambiguate = function(name)
		return (name:gsub("%-.*", ""))
	end
	Reset()
	retargeted = 0
	C.OpenWhisper("Bob-Realm")
	local ensured = C.store.ensured
	check(ensured.key == "whisper:Bob-Realm" and ensured.opts.target == "Bob-Realm", "the whisper channel exists")
	check(ensured.opts.label == "Bob" and ensured.opts.kind == "whisper", "labelled by name")
	check(state.selected == "whisper:Bob-Realm" and not C.hidden and state.manual, "opened by hand on it")
	check(retargeted >= 1, "a line being typed goes there")

	-- The Players window's "Whisper": a name on the own realm, as whispers go to it.
	ns.ChatHistory.FullName = function(name, realm)
		return name .. "-" .. realm
	end
	ns.OwnRealm = function()
		return "Realm"
	end
	Reset()
	check(ns.OpenChatWhisper("First Last") == true, "Players' whisper: taken by the chat")
	check(C.store.ensured.key == "whisper:First Last-Realm", "into the whisper channel chat lines use")
	check(state.selected == "whisper:First Last-Realm", "opened on it")
	C.store = nil
end

print("chat_visibility_test: ok")
