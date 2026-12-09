-- Run with: lua tests/damage_meter_test.lua  (from the repo root)
-- The damage meter hides while the chat is hidden and comes back with it, but
-- only if it was hidden for the chat (#111).
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.hooksecurefunc = fake.HookSecureFunc

_G.Clamp = function(value, min, max)
	return math.max(min, math.min(max, value))
end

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

_G.Enum = {
	EditModeDamageMeterSetting = {
		Style = 1,
		FrameWidth = 3,
		FrameHeight = 4,
		Padding = 5,
		BarHeight = 10,
		TextSize = 11,
		BackgroundTransparency = 12,
	},
	DamageMeterStyle = { Default = 0, Thin = 1, Bordered = 2, FullBackground = 3 },
	EditModeSystem = { DamageMeter = 23 },
}

-- Frames the module creates: the panel behind the meter.
local created = {}
_G.CreateFrame = function(_, _, parent)
	local frame = { parent = parent }
	function frame:SetAllPoints(target)
		self.allPoints = target or self.parent
	end
	function frame:SetFrameStrata(strata)
		self.strata = strata
	end
	function frame:EnableMouse(enabled)
		self.mouse = enabled
	end
	created[#created + 1] = frame
	return frame
end

-- A fresh session: the module enabled, the chat announcing its visibility.
-- `options` change the damage meter config.
-- `chatOptions` the chat config, `extra` adds to ns. Returns the chat's
-- visibility setter, the first Edit Mode wish and the session's state (its
-- chat config, its latest wish).
local function Session(meter, options, chatOptions, extra)
	_G.DamageMeter = meter
	local module, listener
	local state = {}
	local config = {
		hideWithChat = true,
		matchChatWidth = false,
		width = 390,
		height = 210,
		style = "Thin",
		barHeight = 20,
		padding = 3,
		textSize = 90,
		backgroundAlpha = 0,
	}
	for key, value in pairs(options or {}) do
		config[key] = value
	end
	local chat = { enabled = true, width = 570, height = 300, alertGap = 4, alertHeight = 63, openAlpha = 0.45 }
	for key, value in pairs(chatOptions or {}) do
		chat[key] = value
	end
	local ns = {
		config = {
			damageMeter = config,
			chat = chat,
			style = { palette = { panel = { 0.1, 0.2, 0.3, 0.9 } } },
		},
		CreatePanel = function(frame, opts)
			frame.panelOptions = opts
		end,
		ChatInternal = {
			ChatWidth = function()
				return chat.width
			end,
		},
		layout = {
			damageMeter = { point = "TOPLEFT", x = 12, y = -384 },
			chat = { point = "TOPLEFT", x = 12, y = -10 },
		},
		RegisterModule = function(_, m)
			module = m
			return m
		end,
		EditModeStep = function(value, minimum, step)
			return (value - minimum) / step
		end,
		SetEditModeSystem = function(system, index, layout, settings)
			state.placed = { system = system, index = index, layout = layout, settings = settings }
			state.first = state.first or state.placed
		end,
		OnChatVisibility = function(fn)
			listener = fn
		end,
		RunAfterCombat = combat.RunAfterCombat,
		RegisterEvent = function() end,
		UpdateEditModeLayout = function() end,
	}
	for key, value in pairs(extra or {}) do
		ns[key] = value
	end
	state.chat = chat
	loadAddonFile("Modules/DamageMeter/DamageMeter.lua", ns)
	module:OnEnable()
	return function(hidden)
		listener(hidden)
	end, state.first, state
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

-- The size goes into the Edit Mode layout, clamped to Blizzard's limits.
local _, placed = Session(Frame(), { width = 900, height = 210 })
check(placed.system == 23 and placed.layout.y == -384, "the meter's system and position")
check(placed.settings[3] == 400 and placed.settings[4] == 90, "width and height as steps above the minimum")

-- Blizzard's own settings, as Edit Mode stores them (steps above the minimum).
_, placed =
	Session(Frame(), { style = "Bordered", barHeight = 18, padding = 4, textSize = 120, backgroundAlpha = 0.35 })
local settings = placed.settings
check(settings[1] == 2, "style")
check(settings[10] == 3 and settings[5] == 2, "bar height and padding")
check(settings[11] == 7, "text size in steps of 10 above 50%")
check(settings[12] == 35, "background opacity in percent")
_, placed = Session(Frame(), { style = "FullBackground", textSize = 300, barHeight = 5 })
check(placed.settings[1] == 1, "a style Edit Mode no longer offers falls back to thin")
check(placed.settings[11] == 10 and placed.settings[10] == 0, "values clamped to Blizzard's limits")

-- The width follows the chat's, within Blizzard's limits.
_, placed = Session(Frame(), { matchChatWidth = true })
check(placed.settings[3] == 370, "as wide as the chat")
_, placed = Session(Frame(), { matchChatWidth = true }, { width = 800 })
check(placed.settings[3] == 400, "at most 600")
_, placed = Session(Frame(), { matchChatWidth = true }, { enabled = false })
check(placed.settings[3] == 190, "own width without the chat module")

-- The position follows the chat's height and its toasts (#171).
_, placed = Session(Frame(), nil, { height = 450, alertGap = 6 })
check(placed.layout.y == -384 - 152 and placed.layout.x == 12, "a taller chat moves the meter down")
_, placed = Session(Frame(), nil, { height = 200 })
check(placed.layout.y == -284, "a shorter chat moves it up")

-- The chat's panel sits behind each session window: on its MinimizeContainer
-- (shown, hidden, faded and minimized with it), its size, below its bars, no
-- mouse, no glass edge.
created = {}
meter = Frame()
Session(meter)
local panel = created[1]
local primary = meter.windowDataList[1].sessionWindow:GetMinimizeContainer()
check(#created == 1 and panel.parent == primary and panel.allPoints == primary, "panel on the primary window")
check(panel.strata == "LOW" and panel.mouse == false, "panel below the bars, click-through")
local color = panel.panelOptions.color
check(color[1] == 0.1 and color[3] == 0.3 and color[4] == 0.45, "the theme's panel color at the chat's opacity")
check(panel.panelOptions.edge == false, "no glass edge, like the chat")
-- A secondary window gets its own, once, also when set up again.
local windowData = {}
meter:SetupSessionWindow(2, windowData)
check(#created == 2 and created[2].parent == windowData.sessionWindow:GetMinimizeContainer(), "panel on a new window")
meter:SetupSessionWindow(2, windowData)
check(#created == 2, "one panel per window")

-- The width follows the chat when the UI scale or window size changes: the
-- wish is sent again a frame later and the layout written after combat.
local handlers, timers, updates = {}, {}, 0
_G.C_Timer = {
	After = function(_, fn)
		timers[#timers + 1] = fn
	end,
}
local function RunTimers()
	local pending = timers
	timers = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end
local screenNs = {
	RegisterEvent = function(event, fn)
		handlers[event] = fn
	end,
	UpdateEditModeLayout = function()
		updates = updates + 1
	end,
}
local _, _, state = Session(Frame(), { matchChatWidth = true }, nil, screenNs)
check(handlers.UI_SCALE_CHANGED and handlers.DISPLAY_SIZE_CHANGED, "listens for screen changes")
state.chat.width = 450
handlers.UI_SCALE_CHANGED()
check(updates == 0 and state.placed.settings[3] == 370, "waits a frame for the new size")
RunTimers()
check(state.placed.settings[3] == 250 and updates == 1, "the new chat width written")
handlers.DISPLAY_SIZE_CHANGED()
RunTimers()
check(updates == 1, "an unchanged width writes nothing")
handlers = {}
Session(Frame(), { matchChatWidth = false }, nil, screenNs)
check(not handlers.UI_SCALE_CHANGED, "a fixed width ignores screen changes")
Session(Frame(), { matchChatWidth = true }, { enabled = false }, screenNs)
check(not handlers.UI_SCALE_CHANGED, "so does one without the chat module")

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
