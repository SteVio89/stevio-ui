-- Run with: lua tests/chat_blizzard_test.lua  (from the repo root)
-- Blizzard's input box on the channel view's input line shows only while it
-- is typed into, not whenever the chat is open (#88); starting and ending to
-- type are noted for setting where it writes (#94).
local check, loadAddonFile = dofile("tests/helpers.lua")

local function Stub() end

-- hooksecurefunc on a widget method or a table function: the hook runs after it.
_G.hooksecurefunc = function(target, name, hook)
	if type(target) == "string" then
		return
	end
	local original = target[name]
	target[name] = function(...)
		original(...)
		hook(...)
	end
end

local function Widget()
	local widget = { alpha = 1, mouse = true, wheel = true }
	function widget:SetAlpha(alpha)
		self.alpha = alpha
	end
	function widget:EnableMouse(enabled)
		self.mouse = enabled
	end
	function widget:EnableMouseWheel(enabled)
		self.wheel = enabled
	end
	return widget
end

local editBox = Widget()
function editBox.GetName()
	return "ChatFrame1EditBox"
end
-- Its frame textures and the texts in front of what is typed.
for _, name in ipairs({ "Left", "Mid", "Right" }) do
	_G["ChatFrame1EditBox" .. name] = Widget()
end
for _, key in ipairs({ "focusLeft", "focusMid", "focusRight", "header", "headerSuffix", "languageHeader", "prompt" }) do
	editBox[key] = Widget()
end
local chatFrame = Widget()
chatFrame.editBox = editBox
chatFrame.buttonFrame = Widget()
function chatFrame.GetName()
	return "ChatFrame1"
end
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.ChatFrame1 = chatFrame
_G.ChatFrame1Tab = Widget()
_G.GeneralDockManager = Widget()
_G.DEFAULT_CHAT_FRAME = chatFrame

-- What Blizzard's activation does to the box and the global, in its order.
_G.ChatFrameUtil = {
	ActivateChat = function(box)
		_G.ACTIVE_CHAT_EDIT_BOX = box
		box:SetAlpha(1)
	end,
	DeactivateChat = function(box)
		if _G.ACTIVE_CHAT_EDIT_BOX == box then
			_G.ACTIVE_CHAT_EDIT_BOX = nil
		end
		box:SetAlpha(0.35)
	end,
}
_G.Enum = {
	EditModeSystem = { ChatFrame = 1 },
	EditModeChatFrameSetting = { WidthHundreds = 1, WidthTensAndOnes = 2, HeightHundreds = 3, HeightTensAndOnes = 4 },
}

local ns = {
	config = { chat = { height = 300 } },
	layout = { chat = { point = "TOPLEFT" } },
	ChatInternal = { state = {}, ui = {} },
	SetEditModeSystem = Stub,
	KeepHidden = Stub,
	PinFrame = Stub,
}
local C = ns.ChatInternal
C.ChatWidth = function()
	return 500
end
C.Pin = Stub
C.Update = function()
	C.ApplyBlizzardVisibility()
end
local fonts = {}
C.ApplyFont = function(widget)
	fonts[widget] = true
end
C.RefreshInput = Stub
local started = {}
C.OnTypingStarted = function(box)
	started[#started + 1] = box
end
loadAddonFile("Modules/Chat/Blizzard.lua", ns)

C.hidden = true
C.SetupBlizzardChat()
C.ApplyBlizzardVisibility(true)
check(editBox.alpha == 0 and not editBox.mouse, "hidden chat: input box invisible")
check(_G.ChatFrame1EditBoxMid.alpha == 0 and editBox.focusMid.alpha == 0, "its own frame textures are see-through")
check(fonts[editBox] and fonts[editBox.header], "its text and target in the chat's font")

C.hidden = false
C.ApplyBlizzardVisibility()
check(editBox.alpha == 0 and not editBox.mouse, "open chat, not typing: input box stays invisible")

ChatFrameUtil.ActivateChat(editBox)
check(C.state.typing, "Enter counts as typing")
check(editBox.alpha == 1 and editBox.mouse, "typing into it shows the input box")
check(#started == 1 and started[1] == editBox, "typing started is noted")
ChatFrameUtil.ActivateChat(editBox)
check(#started == 1, "focused again while typing: still the same line")

C.state.mainTarget = "guild"
-- Another box deactivated while typing (a whisper window opening): Blizzard
-- keeps the active box, so the line goes on.
local otherBox = Widget()
ChatFrameUtil.DeactivateChat(otherBox)
check(C.state.typing and C.state.mainTarget == "guild", "another box deactivated: still typing")
ChatFrameUtil.DeactivateChat(editBox)
check(editBox.alpha == 0 and not editBox.mouse, "sent: the input box hides again")
check(not C.state.typing and C.state.mainTarget == nil, "sent: a picked Main target is used up")

ChatFrameUtil.ActivateChat(editBox)
check(#started == 2, "the next line is noted again")

print("chat blizzard tests passed")
