-- Run with: lua tests/damage_meter_test.lua  (from the repo root)
-- The damage meter hides while the chat is hidden and comes back with it, but
-- only if it was hidden for the chat (#111).
local check, loadAddonFile = dofile("tests/helpers.lua")

-- Hooks run after the hooked method, like the client's.
_G.hooksecurefunc = function(frame, method, hook)
	local original = frame[method]
	frame[method] = function(...)
		original(...)
		hook(...)
	end
end

local function Frame(protected)
	local frame = { shown = true, alpha = 1 }
	function frame:SetShown(shown)
		self.shown = shown and true or false
	end
	function frame:Show()
		self.shown = true
	end
	function frame:Hide()
		self.shown = false
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	function frame:GetAlpha()
		return self.alpha
	end
	function frame:IsProtected()
		return protected
	end
	return frame
end

local inCombat = false
_G.InCombatLockdown = function()
	return inCombat
end
local queued = {}
local function EndCombat()
	inCombat = false
	local pending = queued
	queued = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end

_G.Enum = { EditModeDamageMeterSetting = { FrameWidth = 1, FrameHeight = 2 }, EditModeSystem = {} }

-- A fresh session: the module enabled, the chat announcing its visibility.
local function Session(meter, hideWithChat)
	_G.DamageMeter = meter
	local module, listener
	local events = {}
	local ns = {
		config = { damageMeter = { width = 390, height = 210, hideWithChat = hideWithChat ~= false } },
		layout = { damageMeter = {} },
		RegisterModule = function(_, m)
			module = m
			return m
		end,
		SetEditModeSystem = function() end,
		OnChatVisibility = function(fn)
			listener = fn
		end,
		RegisterEvent = function(event, fn)
			events[event] = fn
		end,
		UnregisterEvent = function(event)
			events[event] = nil
		end,
		RunAfterCombat = function(fn)
			if inCombat then
				queued[#queued + 1] = fn
			else
				fn()
			end
		end,
	}
	loadAddonFile("Modules/DamageMeter/DamageMeter.lua", ns)
	module:OnEnable()
	return function(hidden)
		listener(hidden)
	end, events
end

-- Hides and shows with the chat.
local meter = Frame(false)
local SetChatHidden = Session(meter)
SetChatHidden(false)
check(meter.shown, "meter shown with the chat")
SetChatHidden(true)
check(not meter.shown, "meter hides with the chat")
SetChatHidden(false)
check(meter.shown, "meter comes back with the chat")

-- Blizzard showing it while the chat is hidden doesn't bring it back.
SetChatHidden(true)
meter:Show()
check(not meter.shown, "meter shown by Blizzard hides again")
SetChatHidden(false)
check(meter.shown, "and comes back with the chat")

-- A meter turned off in Blizzard's options stays off.
meter:Hide()
SetChatHidden(true)
SetChatHidden(false)
check(not meter.shown, "meter Blizzard hid stays hidden")
-- Turned off while hidden for the chat: stays off too.
meter:Show()
SetChatHidden(true)
meter:Hide()
SetChatHidden(false)
check(not meter.shown, "meter turned off during the hidden chat stays hidden")

-- Turned off in the config: follows nothing.
meter = Frame(false)
SetChatHidden = Session(meter, false)
SetChatHidden(true)
check(meter.shown, "hideWithChat off keeps the meter")

-- A protected meter in combat fades at once and hides after combat.
meter = Frame(true)
meter.alpha = 0.8
SetChatHidden = Session(meter)
inCombat = true
SetChatHidden(true)
check(meter.shown and meter.alpha == 0, "protected meter fades in combat")
EndCombat()
check(not meter.shown and meter.alpha == 0.8, "and hides after combat with its alpha back")
inCombat = true
SetChatHidden(false)
check(not meter.shown, "protected meter waits for the end of combat to show")
EndCombat()
check(meter.shown and meter.alpha == 0.8, "and shows after combat")

-- Blizzard's meter addon loading after ours.
local events
SetChatHidden, events = Session(nil)
SetChatHidden(true)
meter = Frame(false)
_G.DamageMeter = meter
events.ADDON_LOADED()
check(not meter.shown and events.ADDON_LOADED == nil, "late meter hides with the hidden chat")

print("damage_meter_test: ok")
