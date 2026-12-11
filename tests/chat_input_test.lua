-- Run with: lua tests/chat_input_test.lua  (from the repo root)
-- Typing goes into Blizzard's input box (#94): when typing starts it is set
-- to write to the open channel, unless Blizzard's own code picked the target
-- (R, /w from a menu, a pre-filled line) or the chat lockdown is on.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local function Stub() end

local timers = {}
_G.C_Timer = {
	After = function(_, callback)
		timers[#timers + 1] = callback
	end,
}
local function FireTimers()
	local due = timers
	timers = {}
	for _, callback in ipairs(due) do
		callback()
	end
end

local lockdown = false
_G.C_ChatInfo = {
	InChatMessagingLockdown = function()
		return lockdown
	end,
}
_G.hooksecurefunc = fake.HookSecureFunc

-- Blizzard's input box: what it was set to.
local function EditBox()
	local box = { text = "", headerUpdates = 0 }
	function box:GetText()
		return self.text
	end
	function box:SetChatType(chatType)
		self.chatType = chatType
	end
	function box:SetTellTarget(target)
		self.tellTarget = target
	end
	function box:SetChannelTarget(target)
		self.channelTarget = target
	end
	function box:UpdateHeader()
		self.headerUpdates = self.headerUpdates + 1
	end
	return box
end
local editBox = EditBox()

-- Blizzard's functions that open the box: opening activates it (where the
-- activation hook notes typing started, see Blizzard.lua); R picks the last
-- whisper itself before.
local C
_G.ChatFrameUtil = {
	OpenChat = function()
		if not _G.ACTIVE_CHAT_EDIT_BOX then
			_G.ACTIVE_CHAT_EDIT_BOX = editBox
			C.OnTypingStarted(editBox)
		end
	end,
	ReplyTell = function()
		editBox.chatType, editBox.tellTarget = "WHISPER", "Last"
		ChatFrameUtil.OpenChat("")
	end,
	ReplyTell2 = Stub,
	SendTellWithMessage = function(name)
		ChatFrameUtil.OpenChat("/w " .. name .. " ")
	end,
	SendBNetTell = Stub,
}

local printed = {}
local events = {}
local ns = {
	T = function(english)
		return english
	end,
	Print = function(text)
		printed[#printed + 1] = text
	end,
	RegisterEvent = function(event, handler)
		events[event] = handler
	end,
	config = { chat = {} },
	ChatInternal = { state = {}, ui = {} },
}
loadAddonFile("stevio-ui-chat/Chat/History.lua", ns)
C = ns.ChatInternal
local selected = { key = "guild", kind = "guild", chatType = "GUILD" }
C.Selected = function()
	return selected
end
C.IsMain = function(key)
	return key == "main"
end
C.MainTarget = function()
	return { key = "party", kind = "group", chatType = "PARTY" }
end
C.RefreshInput = Stub
loadAddonFile("stevio-ui-chat/Chat/Input.lua", ns)
C.SetupInput()

-- What Enter does.
local function PressEnter()
	ChatFrameUtil.OpenChat("")
end

local function Reset()
	_G.ACTIVE_CHAT_EDIT_BOX = nil
	editBox.chatType, editBox.tellTarget, editBox.channelTarget, editBox.text = "SAY", nil, nil, ""
	timers = {}
end

-- Enter in the guild channel: the box writes to Guild, a frame later.
Reset()
PressEnter()
check(editBox.chatType == "SAY", "set a frame later, once Blizzard is through")
FireTimers()
check(editBox.chatType == "GUILD" and editBox.headerUpdates == 1, "Enter in Guild writes to Guild")

-- A whisper channel: to the partner, without the realm.
Reset()
selected = { key = "whisper:First Last-Realm", kind = "whisper", chatType = "WHISPER", target = "First Last-Realm" }
PressEnter()
FireTimers()
check(editBox.chatType == "WHISPER" and editBox.tellTarget == "First Last", "whisper channel: to the partner")

-- Main writes to its target.
Reset()
selected = { key = "main", kind = "main", chatType = "SAY" }
PressEnter()
FireTimers()
check(editBox.chatType == "PARTY", "Main writes to its target")

-- R: Blizzard picked the last whisper; it stays.
Reset()
selected = { key = "guild", kind = "guild", chatType = "GUILD" }
ChatFrameUtil.ReplyTell()
FireTimers()
check(editBox.chatType == "WHISPER" and editBox.tellTarget == "Last", "R keeps Blizzard's target")

-- A pre-filled line (whisper from a player menu): it picks its own target.
Reset()
ChatFrameUtil.SendTellWithMessage("Bob")
FireTimers()
check(editBox.chatType == "SAY", "pre-filled line keeps its target")

-- Something typed already when the frame passes: left alone.
Reset()
PressEnter()
editBox.text = "/p "
FireTimers()
check(editBox.chatType == "SAY", "typed text picks its own target")

-- The next Enter after R is set again.
Reset()
PressEnter()
FireTimers()
check(editBox.chatType == "GUILD", "after R, Enter writes to the open channel again")

-- Lockdown: the box is left as Blizzard has it.
Reset()
lockdown = true
PressEnter()
FireTimers()
check(editBox.chatType == "SAY", "lockdown: box left alone")
lockdown = false

-- A read-only channel: the box keeps where it last wrote.
Reset()
selected = { key = "system", kind = "system", chatType = "SYSTEM", readOnly = true }
PressEnter()
FireTimers()
check(editBox.chatType == "SAY", "read-only channel: box left alone")

-- Already typing, a click on a name asks to write there: set right away.
Reset()
selected = { key = "guild", kind = "guild", chatType = "GUILD" }
_G.ACTIVE_CHAT_EDIT_BOX = editBox
C.RetargetTyping()
check(editBox.chatType == "GUILD", "already typing: set right away")
-- Not typing: Blizzard's box isn't opened from addon code (that tainted its
-- chat globals, and R then errored in boss fights); the next Enter writes there.
Reset()
local opened = 0
local openChat = _G.ChatFrameUtil.OpenChat
_G.ChatFrameUtil.OpenChat = function(...)
	opened = opened + 1
	return openChat(...)
end
C.RetargetTyping()
check(opened == 0 and _G.ACTIVE_CHAT_EDIT_BOX == nil, "not typing: the box stays closed")
check(editBox.chatType == "SAY" and #timers == 0, "and isn't set either")
PressEnter()
FireTimers()
check(editBox.chatType == "GUILD", "the next Enter writes to the open channel")
_G.ChatFrameUtil.OpenChat = openChat

-- Links whose click would have Blizzard open its input box from our code.
check(C.OpensChatInput("player:Bob-Realm:12", false), "a name: Blizzard whispers")
check(not C.OpensChatInput("player:Bob-Realm:12", true), "a shift click on a name only inserts it")
check(C.OpensChatInput("BNplayer:Bob:7:0:BN_WHISPER:", false), "a Battle.net name: Blizzard whispers")
check(C.OpensChatInput("channel:CHANNEL:2", false), "a channel name: Blizzard opens /2")
check(C.OpensChatInput("censoredmessagerewrite:1:2:Bob", false), "rewriting a censored line")
check(not C.OpensChatInput("item:19019::::", false), "an item link: a tooltip")
check(not C.OpensChatInput("addon:stevioui:channel:guild", false), "our own links: ours")

-- A line the client blocked during the lockdown names how to send it.
events.ADDON_ACTION_BLOCKED("ADDON_ACTION_BLOCKED", "stevio-ui", "SendChatMessage()")
check(#printed == 0, "outside the lockdown: not ours to explain")
lockdown = true
events.ADDON_ACTION_BLOCKED("ADDON_ACTION_BLOCKED", "other-addon", "Foo()")
check(#printed == 0, "other addons' blocks: nothing")
-- The client names the part whose code it blocked: the chat's own addon.
events.ADDON_ACTION_FORBIDDEN("ADDON_ACTION_FORBIDDEN", "stevio-ui-chat", "SendChatMessage()")
check(printed[1] and printed[1]:find("/p, /g or /w Name", 1, true), "blocked in the lockdown: how to send it")
lockdown = false

print("chat input tests passed")
