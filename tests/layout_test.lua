-- Run with: lua tests/layout_test.lua  (from the repo root)
-- stevio-ui-layout/Layout: the character layout "stevio-ui" is built from a
-- preset, the config and the measured sizes (code always wins), added after
-- the player's own layouts without moving them, written only when it
-- differs, saved as the active layout but never applied (that taints the
-- Cooldown Manager, #125: a reload applies it), and never written while Edit
-- Mode is open, there is no room, or the Cooldown Manager isn't laid out yet. Writes wait until the
-- events that change the sizes are quiet, and for the end of combat. The
-- player's layouts are backed up once before the first write.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- luacheck: globals CopyTable tAppendAll Enum Constants C_EditMode EditModeManagerFrame C_Timer
-- luacheck: globals EditModePresetLayoutManager EventRegistry UnitNameUnmodified GetRealmName date
-- luacheck: globals UIParent PlayerFrame TargetFrame GetActionBarToggles hooksecurefunc MultiActionBar_Update
-- luacheck: globals EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer
-- luacheck: globals SwingTimerMainHandFrame SwingTimerOffHandFrame SwingTimerRangedFrame StanceBar PetActionBar

function CopyTable(source)
	local copy = {}
	for key, value in pairs(source) do
		copy[key] = type(value) == "table" and CopyTable(value) or value
	end
	return copy
end
function tAppendAll(target, source)
	for _, value in ipairs(source) do
		target[#target + 1] = value
	end
end
Enum = { EditModeLayoutType = { Preset = 0, Account = 1, Character = 2, Override = 3 } }
Constants = { EditModeConsts = { EditModeMaxLayoutsPerType = 5 } }

local ACCOUNT, CHARACTER = Enum.EditModeLayoutType.Account, Enum.EditModeLayoutType.Character

local function System(system, systemIndex, settings)
	local list = {}
	for setting, value in pairs(settings or {}) do
		list[#list + 1] = { setting = setting, value = value }
	end
	return {
		system = system,
		systemIndex = systemIndex,
		anchorInfo = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 0, offsetY = 0 },
		isInDefaultPosition = true,
		settings = list,
	}
end

-- A preset with a few of the systems the layout places.
local function Preset(name)
	return {
		layoutName = name,
		layoutType = Enum.EditModeLayoutType.Preset,
		systems = {
			System(0, 1, { [0] = 1, [1] = 4 }),
			System(0, 2),
			System(1, nil, { [0] = 0, [1] = 1 }),
			System(3, 1),
			System(3, 8, { [16] = 2 }),
			System(20, 1),
			System(21, nil, { [4] = 3, [9] = 3, [12] = 5 }),
		},
	}
end

-- What the client holds.
local server = {}
local calls = {}
local editModeActive = false
local exitCallback, dataChanged
local inCombat = false
local combatQueue = {}

local function Reset(layouts, activeLayout)
	server = { layouts = layouts, activeLayout = activeLayout }
	calls = {}
end

C_EditMode = {
	GetLayouts = function()
		return CopyTable(server)
	end,
	SaveLayouts = function(info)
		calls[#calls + 1] = "save"
		local saved = {}
		-- The client keeps only the layouts after the presets.
		for index = 3, #info.layouts do
			saved[#saved + 1] = CopyTable(info.layouts[index])
		end
		server = { layouts = saved, activeLayout = info.activeLayout }
	end,
	OnLayoutAdded = function(index, activate)
		calls[#calls + 1] = ("added %d %s"):format(index, tostring(activate))
	end,
	SetActiveLayout = function(index)
		calls[#calls + 1] = "active " .. index
		server.activeLayout = index
	end,
	ConvertLayoutInfoToString = function(info)
		return "export:" .. info.layoutName
	end,
}
EditModePresetLayoutManager = {
	GetCopyOfPresetLayouts = function()
		return { Preset("Modern"), Preset("Classic") }
	end,
}
EditModeManagerFrame = {
	IsInitialized = function()
		return true
	end,
	IsEditModeActive = function()
		return editModeActive
	end,
}
EventRegistry = {
	RegisterCallback = function(_, event, fn)
		if event == "EditMode.Exit" then
			exitCallback = fn
		elseif event == "CooldownViewerSettings.OnDataChanged" then
			dataChanged = fn
		else
			error("unexpected callback " .. event)
		end
	end,
	UnregisterCallback = function() end,
}
function UnitNameUnmodified()
	return "Stevio"
end
function GetRealmName()
	return "Forever"
end
function date()
	return "now"
end

-- NewTimer callbacks wait until the test runs them with FireTimers().
local timers = {}
C_Timer = {
	NewTimer = function(seconds, fn)
		local timer = { fn = fn, seconds = seconds }
		function timer.Cancel()
			timer.cancelled = true
		end
		timers[#timers + 1] = timer
		return timer
	end,
}
local function PendingTimers()
	local count = 0
	for _, timer in ipairs(timers) do
		if not timer.cancelled then
			count = count + 1
		end
	end
	return count
end
local function FireTimers()
	local pending = timers
	timers = {}
	for _, timer in ipairs(pending) do
		if not timer.cancelled then
			timer.fn()
		end
	end
end

-- Frames with a size; `shown` false hides one.
local function Frame(width, height, shown)
	local frame = { width = width, height = height, shown = shown ~= false }
	function frame.IsShown(self)
		return self.shown
	end
	function frame.GetWidth(self)
		return self.width
	end
	function frame.GetHeight(self)
		return self.height
	end
	function frame.GetEffectiveScale()
		return 0.65
	end
	return frame
end
UIParent = Frame(1819.2, 1181.5)
PlayerFrame = Frame(232, 100)
TargetFrame = Frame(232, 100, false)
EssentialCooldownViewer = Frame(338, 50)
UtilityCooldownViewer = Frame(226, 30)
BuffIconCooldownViewer = Frame(101, 36)
SwingTimerMainHandFrame = Frame(213, 60)
SwingTimerOffHandFrame = Frame(213, 60, false)
SwingTimerRangedFrame = Frame(213, 60, false)
StanceBar = Frame(184, 24)
PetActionBar = Frame(318, 30, false)
function GetActionBarToggles()
	return true, true, false, false, false, false, false
end
local hooked = {}
function hooksecurefunc(name, fn)
	hooked[name] = fn
end
function MultiActionBar_Update() end

local events = {}
local module
local notices = {}
local reloads = {}
local ns = {
	config = {},
	T = function(english)
		return english
	end,
	RegisterModule = function(_, m)
		module = m
		return m
	end,
	RegisterEvent = function(event, fn)
		events[event] = fn
	end,
	UnregisterEvent = function(event)
		events[event] = nil
	end,
	RunAfterCombat = function(fn)
		if inCombat then
			combatQueue[#combatQueue + 1] = fn
		else
			fn()
		end
	end,
	SafeCall = function(fn, ...)
		return true, fn(...)
	end,
	Notify = function(text)
		notices[#notices + 1] = text
	end,
	RegisterModuleCommand = function() end,
	RequestLayoutReload = function(key)
		reloads[#reloads + 1] = key
	end,
}
loadAddonFile("stevio-ui-layout/Layout/Config.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Systems.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Plan.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Layout.lua", ns)
check(module and module.OnEnable, "the layout module registers")

local Systems = ns.LayoutSystems
local mine = { layoutName = "Test", layoutType = ACCOUNT, systems = { System(0, 1) } }
local alt = { layoutName = "Alt", layoutType = CHARACTER, systems = { System(0, 1) } }

-- Build: the config's place and only known settings; the rest from the preset.
local built, missing = Systems.Build(Preset("Modern"), "stevio-ui", {
	{ system = 0, systemIndex = 1, point = "TOPLEFT", x = 10, y = -20, settings = { [1] = 5, [9] = 7 } },
	{ system = 1, point = "CENTER" },
	{ system = 3, systemIndex = 8, default = true, settings = { [16] = 0 } },
	{ system = 42, systemIndex = 1, point = "TOP" },
})
local bar = Systems.Find(built, 0, 1)
check(built.layoutName == "stevio-ui" and built.layoutType == CHARACTER, "named character layout")
check(bar.anchorInfo.point == "TOPLEFT" and bar.anchorInfo.relativePoint == "TOPLEFT", "point used for both sides")
check(bar.anchorInfo.offsetX == 10 and bar.anchorInfo.offsetY == -20, "offsets")
check(bar.isInDefaultPosition == false, "no longer in default position")
check(#bar.settings == 2, "no unknown setting added")
for _, settingInfo in ipairs(bar.settings) do
	check(settingInfo.setting ~= 1 or settingInfo.value == 5, "known setting written")
end
check(Systems.Find(built, 1, nil).anchorInfo.point == "CENTER", "system without index found")
check(Systems.Find(built, 0, 2).isInDefaultPosition == true, "unconfigured system keeps the preset")
local petFrame = Systems.Find(built, 3, 8)
check(petFrame.isInDefaultPosition == true and petFrame.anchorInfo.point == "BOTTOM", "default: Blizzard's place stays")
check(petFrame.settings[1].value == 0, "default: settings still written")
check(#missing == 1 and missing[1].system == 42, "unknown system reported")
check(Systems.Same(CopyTable(built), built), "same layout is same")
local moved = CopyTable(built)
Systems.Find(moved, 0, 1).anchorInfo.offsetX = 11
check(not Systems.Same(moved, built), "a moved system differs")
local nudged = CopyTable(built)
Systems.Find(nudged, 0, 1).anchorInfo.offsetX = 10.0001
check(Systems.Same(nudged, built), "float noise from the client isn't a change")
local reordered = CopyTable(built)
reordered.systems[1], reordered.systems[3] = reordered.systems[3], reordered.systems[1]
check(Systems.Same(reordered, built), "order of systems doesn't matter")

-- Nothing before Edit Mode has the layouts and the events settled.
Reset({ CopyTable(mine), CopyTable(alt) }, 3)
module:OnEnable()
check(#calls == 0, "waits a moment after login")
check(PendingTimers() == 1, "one write pending")
check(hooked.MultiActionBar_Update and dataChanged and events.PLAYER_EQUIPMENT_CHANGED, "listens for size changes")

-- First write: added after the player's layouts, saved as active, reported
-- without activating, a reload asked for.
FireTimers()
check(server.layouts[1].layoutName == "Test" and server.layouts[2].layoutName == "Alt", "own layouts kept in place")
check(server.layouts[3].layoutName == "stevio-ui", "added after them")
check(#calls == 2 and calls[1] == "save" and calls[2] == "added 5 false", "saved and reported, not applied")
check(server.activeLayout == 5, "saved as the active layout")
check(#reloads == 1 and reloads[1] == "layout", "a reload asked for")
check(StevioUILayoutBackup["Stevio-Forever"].activeLayout == 3, "backup has the active layout")
check(StevioUILayoutBackup["Stevio-Forever"].layouts[1].export == "export:Test", "backup has export strings")
local resource = Systems.Find(server.layouts[3], 21, nil)
check(resource.anchorInfo.point == "BOTTOM" and resource.anchorInfo.offsetY == 394, "the column is planned")
local castBar = Systems.Find(server.layouts[3], 1, nil)
check(castBar.anchorInfo.point == "TOP" and castBar.isInDefaultPosition == false, "cast bar in the column")
check(#notices == 1 and notices[1]:find("places in the layout config"), "missing systems told once")

-- Unchanged and active: nothing happens.
calls = {}
reloads = {}
ns.UpdateLayout()
FireTimers()
check(#calls == 0, "unchanged active layout isn't written")
check(#reloads == 0, "no reload asked for without a change")

-- Several events in a row: one write once they are quiet.
dataChanged()
events.PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED")
hooked.MultiActionBar_Update()
check(PendingTimers() == 1, "events in a row make one write")
FireTimers()

-- A narrower Essential bar (another profile): rewritten, not applied.
EssentialCooldownViewer.width = 242
calls = {}
dataChanged()
FireTimers()
check(#calls == 1 and calls[1] == "save", "rewritten, not applied")
check(#reloads == 1, "a reload asked for")
local player = Systems.Find(server.layouts[3], 3, 1)
check(player.anchorInfo.point == "TOPRIGHT" and player.anchorInfo.offsetX > -200, "player frame moved in")
check(#server.layouts == 3, "not added twice")

-- Changed in Edit Mode: the code wins.
Systems.Find(server.layouts[3], 0, 1).anchorInfo.offsetX = 99
calls = {}
ns.UpdateLayout()
FireTimers()
check(Systems.Find(server.layouts[3], 0, 1).anchorInfo.offsetX == 0, "code wins")

-- Edit Mode switched to the layout it remembers for the specialization:
-- ours is saved as the active one again, unchanged.
server.activeLayout = 3
calls = {}
events.PLAYER_SPECIALIZATION_CHANGED("PLAYER_SPECIALIZATION_CHANGED", "player")
FireTimers()
check(#calls == 1 and calls[1] == "save" and server.activeLayout == 5, "saved as active again")
calls = {}
events.PLAYER_SPECIALIZATION_CHANGED("PLAYER_SPECIALIZATION_CHANGED", "party1")
check(PendingTimers() == 0, "other units' changes ignored")

-- In combat: waits for the end of it.
EssentialCooldownViewer.width = 338
inCombat = true
calls = {}
events.PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED")
FireTimers()
check(#calls == 0 and #combatQueue == 1, "nothing written in combat")
inCombat = false
combatQueue[1]()
combatQueue = {}
check(calls[1] == "save", "written after combat")

-- The Cooldown Manager isn't laid out yet: looks again a few times.
EssentialCooldownViewer.width = 1
calls = {}
ns.UpdateLayout()
FireTimers()
check(#calls == 0, "nothing written before Essential has a width")
check(PendingTimers() == 1 and timers[1].seconds == 2, "looks again")
for _ = 1, 10 do
	FireTimers()
end
check(PendingTimers() == 0, "gives up after a few tries")
EssentialCooldownViewer.width = 338
dataChanged()
FireTimers()
check(PendingTimers() == 0, "written once it is laid out")

-- The backup is taken only once.
StevioUILayoutBackup["Stevio-Forever"].activeLayout = "first"
ns.UpdateLayout()
FireTimers()
check(StevioUILayoutBackup["Stevio-Forever"].activeLayout == "first", "backup not overwritten")

-- Edit Mode open: waits until it closes.
Reset({ CopyTable(mine) }, 3)
editModeActive = true
ns.UpdateLayout()
FireTimers()
check(#calls == 0 and exitCallback, "nothing written while Edit Mode is open")
editModeActive = false
exitCallback()
FireTimers()
check(server.layouts[2] and server.layouts[2].layoutName == "stevio-ui", "written when Edit Mode closes")

-- No room for another character layout: told once, nothing written.
local full = {}
for index = 1, 5 do
	full[index] = { layoutName = "C" .. index, layoutType = CHARACTER, systems = {} }
end
Reset(full, 3)
notices = {}
ns.UpdateLayout()
FireTimers()
ns.UpdateLayout()
FireTimers()
check(#calls == 0, "nothing written without room")
check(#notices == 1 and notices[1]:find("5 character layouts"), "told once")

print("layout tests passed")
