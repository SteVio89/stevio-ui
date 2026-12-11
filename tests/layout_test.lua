-- Run with: lua tests/layout_test.lua  (from the repo root)
-- stevio-ui-layout/Layout: the character layout "stevio-ui" is built from a
-- preset and the config (code always wins), added after the player's own
-- layouts without moving them, written only when it differs, made active,
-- and never written while the config is empty, Edit Mode is open, or there
-- is no room. The player's layouts are backed up once before the first write.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- luacheck: globals CopyTable tAppendAll Enum Constants C_EditMode EditModeManagerFrame
-- luacheck: globals EditModePresetLayoutManager EventRegistry UnitNameUnmodified GetRealmName date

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

local function Preset(name)
	return {
		layoutName = name,
		layoutType = Enum.EditModeLayoutType.Preset,
		systems = { System(0, 1, { [0] = 0, [1] = 1 }), System(0, 2), System(1, nil) },
	}
end

-- What the client holds.
local server = {}
local calls = {}
local editModeActive = false
local exitCallback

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
		check(event == "EditMode.Exit", "waits for Edit Mode to close")
		exitCallback = fn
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

local events = {}
local module
local notices = {}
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
		fn()
	end,
	SafeCall = function(fn, ...)
		fn(...)
		return true
	end,
	Notify = function(text)
		notices[#notices + 1] = text
	end,
	RegisterModuleCommand = function() end,
}
loadAddonFile("stevio-ui-layout/Layout/Config.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Systems.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Layout.lua", ns)
check(module and module.OnEnable, "the layout module registers")

local Systems = ns.LayoutSystems
local mine = { layoutName = "Test", layoutType = ACCOUNT, systems = { System(0, 1) } }
local alt = { layoutName = "Alt", layoutType = CHARACTER, systems = { System(0, 1) } }

-- Build: the config's place and only known settings; the rest from the preset.
local built, missing = Systems.Build(Preset("Modern"), "stevio-ui", {
	{ system = 0, systemIndex = 1, point = "TOPLEFT", x = 10, y = -20, settings = { [1] = 5, [9] = 7 } },
	{ system = 1, point = "CENTER" },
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
check(#missing == 1 and missing[1].system == 42, "unknown system reported")
check(Systems.Same(CopyTable(built), built), "same layout is same")
local moved = CopyTable(built)
Systems.Find(moved, 0, 1).anchorInfo.offsetX = 11
check(not Systems.Same(moved, built), "a moved system differs")
local reordered = CopyTable(built)
reordered.systems[1], reordered.systems[3] = reordered.systems[3], reordered.systems[1]
check(Systems.Same(reordered, built), "order of systems doesn't matter")

-- Empty config: nothing is written at all.
Reset({ CopyTable(mine) }, 3)
module:OnEnable()
check(#calls == 0, "nothing written while the config is empty")
check(StevioUILayoutBackup == nil, "no backup without a write")

-- First write: added after the player's layouts, saved, reported, activated.
ns.config.layout.systems = { { system = 0, systemIndex = 1, point = "TOPLEFT", x = 1, y = 2 } }
Reset({ CopyTable(mine), CopyTable(alt) }, 3)
ns.UpdateLayout()
check(server.layouts[1].layoutName == "Test" and server.layouts[2].layoutName == "Alt", "own layouts kept in place")
check(server.layouts[3].layoutName == "stevio-ui", "added after them")
check(calls[1] == "save" and calls[2] == "added 5 true" and calls[3] == "active 5", "saved, reported, activated")
check(StevioUILayoutBackup["Stevio-Forever"].activeLayout == 3, "backup has the active layout")
check(StevioUILayoutBackup["Stevio-Forever"].layouts[1].export == "export:Test", "backup has export strings")

-- Unchanged and active: nothing happens.
calls = {}
ns.UpdateLayout()
check(#calls == 0, "unchanged active layout isn't written")

-- Changed in Edit Mode: the code wins, and it re-applies by leaving it briefly.
local saved = server.layouts[3]
Systems.Find(saved, 0, 1).anchorInfo.offsetX = 99
calls = {}
ns.UpdateLayout()
check(Systems.Find(server.layouts[3], 0, 1).anchorInfo.offsetX == 1, "code wins")
check(calls[1] == "save" and calls[2] == "active 1" and calls[3] == "active 5", "re-applied")
check(#server.layouts == 3, "not added twice")

-- Edit Mode switched to the layout it remembers for the specialization:
-- ours becomes active again, unchanged.
server.activeLayout = 3
calls = {}
events.PLAYER_SPECIALIZATION_CHANGED("PLAYER_SPECIALIZATION_CHANGED", "player")
check(#calls == 1 and calls[1] == "active 5", "only activated")

-- A talent-group switch recomputes it too.
server.activeLayout = 3
calls = {}
events.ACTIVE_TALENT_GROUP_CHANGED("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
check(#calls == 1 and calls[1] == "active 5", "rewritten after a group switch")

-- The backup is taken only once.
StevioUILayoutBackup["Stevio-Forever"].activeLayout = "first"
ns.UpdateLayout()
check(StevioUILayoutBackup["Stevio-Forever"].activeLayout == "first", "backup not overwritten")

-- Edit Mode open: waits until it closes.
Reset({ CopyTable(mine) }, 3)
editModeActive = true
ns.UpdateLayout()
check(#calls == 0 and exitCallback, "nothing written while Edit Mode is open")
editModeActive = false
exitCallback()
check(server.layouts[2] and server.layouts[2].layoutName == "stevio-ui", "written when Edit Mode closes")

-- No room for another character layout: told once, nothing written.
local full = {}
for index = 1, 5 do
	full[index] = { layoutName = "C" .. index, layoutType = CHARACTER, systems = {} }
end
Reset(full, 3)
ns.UpdateLayout()
ns.UpdateLayout()
check(#calls == 0, "nothing written without room")
check(#notices == 1 and notices[1]:find("5 character layouts"), "told once")

print("layout tests passed")
