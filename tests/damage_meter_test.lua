-- Run with: lua tests/damage_meter_test.lua  (from the repo root)
-- The damage meter hides while the chat is hidden and comes back with it, but
-- only if it was hidden for the chat (#111).
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.hooksecurefunc = fake.HookSecureFunc

local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown

-- Blizzard_DamageMeter's addon loading: either before ours or later.
local meterLoaded, onMeterLoaded = true, nil
_G.EventUtil = {
	ContinueOnAddOnLoaded = function(name, fn)
		assert(name == "Blizzard_DamageMeter")
		if meterLoaded then
			fn()
		else
			onMeterLoaded = fn
		end
	end,
}

-- Like Blizzard's meter (DamageMeter.lua, EditModeSystemTemplates.lua): its
-- SetShown calls Show or Hide (SetShownOverride), and UpdateShownState shows
-- it where its own rules want it: Edit Mode, else `wanted` (its option and
-- visibility setting). Not protected, like the real one, unless asked.
-- Its session windows (the primary one, secondary ones set up later) each
-- hold a MinimizeContainer with Blizzard's background. Showing the meter runs
-- their OnShow -> Refresh, which compares secret session values: from our
-- (tainted) code in combat that is an error (`onShowErrors` counts them).
local function SessionWindow()
	local container = {}
	return {
		GetMinimizeContainer = function()
			return container
		end,
	}
end

local function Frame(protected)
	local frame = { shown = true, wanted = true, editing = false, onShowErrors = 0 }
	frame.windowDataList = { { sessionWindow = SessionWindow() } }
	function frame:Show()
		if not self.shown and InCombatLockdown() then
			self.onShowErrors = self.onShowErrors + 1
		end
		self.shown = true
	end
	function frame:ForEachSessionWindow(func)
		for _, windowData in pairs(self.windowDataList) do
			if windowData.sessionWindow then
				func(windowData.sessionWindow)
			end
		end
	end
	function frame:SetupSessionWindow(index, windowData)
		windowData.sessionWindow = windowData.sessionWindow or SessionWindow()
		self.windowDataList[index] = windowData
	end
	function frame:Hide()
		self.shown = false
	end
	function frame:SetShown(shown)
		if shown then
			self:Show()
		else
			self:Hide()
		end
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:IsProtected()
		return protected or false
	end
	function frame:IsEditing()
		return self.editing
	end
	function frame:ShouldBeShown()
		return self.editing or self.wanted
	end
	function frame:UpdateShownState()
		self:SetShown(self:ShouldBeShown())
	end
	function frame:SetIsEditing(editing)
		self.editing = editing
		self:UpdateShownState()
	end
	-- Blizzard's own rules changing (combat over for "in combat", option off).
	function frame:SetWanted(wanted)
		self.wanted = wanted
		self:UpdateShownState()
	end
	return frame
end

-- A fresh session: the module enabled, the chat announcing its visibility.
-- `options` change the damage meter config.
-- Returns the chat's visibility setter.
local function Session(meter, options)
	_G.DamageMeter = meter
	local module, listener
	local config = { hideWithChat = true }
	for key, value in pairs(options or {}) do
		config[key] = value
	end
	local ns = {
		config = { damageMeter = config },
		RegisterModule = function(_, m)
			module = m
			return m
		end,
		OnChatVisibility = function(fn)
			listener = fn
		end,
		RunAfterCombat = combat.RunAfterCombat,
	}
	loadAddonFile("stevio-ui-chat/DamageMeter/DamageMeter.lua", ns)
	module:OnEnable()
	return function(hidden)
		listener(hidden)
	end
end

-- Hides and shows with the chat.
local meter = Frame()
local SetChatHidden = Session(meter)
SetChatHidden(false)
check(meter.shown, "meter shown with the chat")
SetChatHidden(true)
check(not meter.shown, "meter hides with the chat")
SetChatHidden(false)
check(meter.shown, "meter comes back with the chat")

-- Blizzard showing it while the chat is hidden doesn't bring it back.
SetChatHidden(true)
meter:UpdateShownState()
check(not meter.shown, "meter shown by Blizzard hides again")
SetChatHidden(false)
check(meter.shown, "and comes back with the chat")

-- A meter turned off in Blizzard's options stays off.
meter:SetWanted(false)
SetChatHidden(true)
SetChatHidden(false)
check(not meter.shown, "meter Blizzard hid stays hidden")
-- Turned off while hidden for the chat: stays off too.
meter:SetWanted(true)
SetChatHidden(true)
meter:SetWanted(false)
SetChatHidden(false)
check(not meter.shown, "meter turned off during the hidden chat stays hidden")
meter:SetWanted(true)
check(meter.shown, "turned on again with the chat shown")

-- Turned off in the config: follows nothing.
meter = Frame()
SetChatHidden = Session(meter, { hideWithChat = false })
SetChatHidden(true)
check(meter.shown, "hideWithChat off keeps the meter")

-- In combat the meter (not protected) hides at once (#168), but shows only
-- after the fight: its OnShow would compare secret values from our code.
meter = Frame()
SetChatHidden = Session(meter)
SetChatHidden(false)
combat.active = true
SetChatHidden(true)
check(not meter.shown and #combat.queue == 0, "meter hides at once in combat")
meter:UpdateShownState()
check(not meter.shown, "Blizzard's show on entering combat is undone at once")
SetChatHidden(false)
check(not meter.shown and #combat.queue == 1, "meter waits in combat to show with the chat")
check(meter.onShowErrors == 1, "only Blizzard's own show ran in combat")
combat.End()
check(meter.shown and meter.onShowErrors == 1, "and shows after combat")

-- The chat hidden again before combat ends: the waiting show does nothing.
meter = Frame()
SetChatHidden = Session(meter)
SetChatHidden(true)
combat.active = true
SetChatHidden(false)
SetChatHidden(true)
combat.End()
check(not meter.shown, "chat hidden again: the meter stays hidden after combat")
SetChatHidden(false)
check(meter.shown, "and comes back with the chat")

-- Blizzard no longer wanting the meter when combat ends: it stays hidden.
meter = Frame()
SetChatHidden = Session(meter)
SetChatHidden(true)
combat.active = true
SetChatHidden(false)
meter.wanted = false
combat.End()
check(not meter.shown, "meter Blizzard no longer wants stays hidden after combat")

-- Back with the chat, it follows Blizzard's rules, not just the chat (#169):
-- "in combat" visibility and the chat shown again after the fight.
meter = Frame()
SetChatHidden = Session(meter)
SetChatHidden(true)
meter.wanted = false -- combat ended meanwhile, Blizzard's own hide still to come
SetChatHidden(false)
check(not meter.shown, "meter Blizzard doesn't want stays hidden with the chat")

-- A protected meter waits for the end of combat.
meter = Frame(true)
SetChatHidden = Session(meter)
combat.active = true
SetChatHidden(true)
check(meter.shown and #combat.queue == 1, "protected meter waits in combat")
combat.End()
check(not meter.shown, "and hides after combat")
combat.active = true
SetChatHidden(false)
check(not meter.shown and #combat.queue == 1, "protected meter waits for the end of combat to show")
combat.End()
check(meter.shown, "and shows after combat")

-- Edit Mode shows the meter while the chat is hidden, and leaving it hides
-- it again (#170).
meter = Frame()
SetChatHidden = Session(meter)
SetChatHidden(true)
meter:SetIsEditing(true)
check(meter.shown, "meter shown in Edit Mode with the chat hidden")
SetChatHidden(true)
check(meter.shown, "and stays while editing")
meter:SetIsEditing(false)
check(not meter.shown, "hidden again after Edit Mode")
SetChatHidden(false)
check(meter.shown, "and back with the chat")

-- Blizzard's meter addon loading after ours.
meterLoaded = false
SetChatHidden = Session(nil)
SetChatHidden(true)
meter = Frame()
_G.DamageMeter = meter
meterLoaded = true
onMeterLoaded()
check(not meter.shown, "late meter hides with the hidden chat")

print("damage_meter_test: ok")
