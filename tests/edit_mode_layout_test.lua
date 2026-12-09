-- Run with: lua tests/edit_mode_layout_test.lua  (from the repo root)
-- Core/EditModeLayout.lua against a fake C_EditMode: when the layout is
-- applied, how it is saved, the layout limit and the callbacks afterwards.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.Enum = {
	EditModeLayoutType = { Preset = 0, Account = 1, Character = 2 },
	EditModeSystem = { ActionBar = 0 },
}
_G.Constants = { EditModeConsts = { EditModeMaxLayoutsPerType = 5 } }
function _G.CopyTable(source)
	local copy = {}
	for key, value in pairs(source) do
		copy[key] = type(value) == "table" and _G.CopyTable(value) or value
	end
	return copy
end
function _G.tAppendAll(list, other)
	for _, value in ipairs(other) do
		list[#list + 1] = value
	end
end

local function System(index)
	return {
		system = 0,
		systemIndex = index,
		anchorInfo = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 0, offsetY = 0 },
		isInDefaultPosition = true,
		settings = { { setting = 0, value = 0 } },
	}
end
local function Preset(name)
	return { layoutName = name, layoutType = 0, systems = { System(1) } }
end
_G.EditModePresetLayoutManager = {
	GetCopyOfPresetLayouts = function()
		return { Preset("Modern"), Preset("Classic") }
	end,
}

-- Loads the file fresh with `saved` as the server's layouts; returns the
-- event handlers, what was saved and activated, and the notices.
local function Load(saved, initialized)
	local handlers, calls, notices = {}, { saves = {}, active = {}, added = {}, deleted = {} }, {}
	_G.C_EditMode = {
		GetLayouts = function()
			return CopyTable(saved)
		end,
		SaveLayouts = function(info)
			calls.saves[#calls.saves + 1] = info
		end,
		SetActiveLayout = function(index)
			calls.active[#calls.active + 1] = index
		end,
		OnLayoutAdded = function(index, activate, imported)
			calls.added[#calls.added + 1] = { index, activate, imported }
		end,
		OnLayoutDeleted = function(index)
			calls.deleted[#calls.deleted + 1] = index
		end,
	}
	_G.EditModeManagerFrame = {
		IsInitialized = function()
			return initialized
		end,
	}
	local ns = {
		T = function(english)
			return english
		end,
		Notify = function(text)
			notices[#notices + 1] = text
		end,
		RegisterEvent = function(event, handler)
			handlers[event] = handler
		end,
		UnregisterEvent = function(event)
			handlers[event] = nil
		end,
		RunAfterCombat = fake.Combat().RunAfterCombat,
		SafeCall = function(fn, ...)
			return pcall(fn, ...)
		end,
	}
	loadAddonFile("Core/EditModeSystems.lua", ns)
	loadAddonFile("Core/EditModeLayout.lua", ns)
	ns.SetEditModeSystem(0, 1, { point = "BOTTOM", y = 40 }, { [0] = 1 })
	local function Fire(event, ...)
		if handlers[event] then
			handlers[event](event, ...)
		end
	end
	return ns, calls, notices, Fire, handlers
end

-- First time: our layout is added in front of the custom ones and activated.
local mine = { layoutName = "Mine", layoutType = 2, systems = { System(1) } }
local ns, calls, _, Fire = Load({ layouts = { mine }, activeLayout = 3 }, true)
local ran = 0
ns.OnEditModeLayoutApplied(function()
	ran = ran + 1
end)
Fire("EDIT_MODE_LAYOUTS_UPDATED")
check(#calls.saves == 0 and ran == 0, "waits for the modules")
ns.ApplyEditModeLayout()
check(#calls.saves == 1, "saved once")
local layouts = calls.saves[1].layouts
check(
	#layouts == 4 and layouts[3].layoutName == "stevio-ui" and layouts[4].layoutName == "Mine",
	"presets, ours, then the player's"
)
check(layouts[3].layoutType == 1, "ours is an account layout")
check(calls.saves[1].activeLayout == 3 and calls.active[#calls.active] == 3, "ours is activated")
check(#calls.added == 1 and calls.added[1][1] == 3 and calls.added[1][2] == true, "the addition is reported")
local system = layouts[3].systems[1]
check(system.anchorInfo.offsetY == 40 and not system.isInDefaultPosition, "position written")
check(system.settings[1].value == 1, "setting written")
check(ran == 1, "callback after applying")
local late = 0
ns.OnEditModeLayoutApplied(function()
	late = late + 1
end)
check(late == 1, "a callback registered afterwards runs at once")
Fire("EDIT_MODE_LAYOUTS_UPDATED")
check(#calls.saves == 1, "applied only once per session")
print("first apply ok")

-- Already in place and active: nothing is saved.
local ours = CopyTable(layouts[3])
ns, calls, _, Fire = Load({ layouts = { ours, mine }, activeLayout = 3 }, true)
ns.ApplyEditModeLayout()
Fire("PLAYER_ENTERING_WORLD")
check(#calls.saves == 0 and #calls.active == 0, "unchanged layout left alone")
print("unchanged ok")

-- A specialization change that activated another layout: ours again, without
-- adding it a second time.
do
	local current = { layouts = { CopyTable(ours), mine }, activeLayout = 3 }
	ns, calls, _, Fire = Load(current, true)
	ns.ApplyEditModeLayout()
	Fire("PLAYER_ENTERING_WORLD")
	current.activeLayout = 4
	Fire("PLAYER_SPECIALIZATION_CHANGED", "target")
	check(#calls.active == 0, "other units ignored")
	Fire("PLAYER_SPECIALIZATION_CHANGED", "player")
	check(#calls.saves == 1 and #calls.saves[1].layouts == 4, "saved without a second copy")
	check(calls.active[#calls.active] == 3 and #calls.added == 0, "ours is active again, nothing added")
	current.activeLayout = 3
	calls.saves, calls.active = {}, {}
	Fire("PLAYER_SPECIALIZATION_CHANGED", "player")
	check(#calls.saves == 0 and #calls.active == 0, "still ours: left alone")
end
print("specialization change ok")

-- Ours goes after the player's account layouts, before the character ones.
do
	local account = { layoutName = "Acc", layoutType = 1, systems = { System(1) } }
	ns, calls, _, Fire = Load({ layouts = { account, mine }, activeLayout = 4 }, true)
	ns.ApplyEditModeLayout()
	Fire("EDIT_MODE_LAYOUTS_UPDATED")
	local saved = calls.saves[1].layouts
	check(
		saved[3].layoutName == "Acc" and saved[4].layoutName == "stevio-ui" and saved[5].layoutName == "Mine",
		"after the account layouts"
	)
	check(calls.saves[1].activeLayout == 4 and calls.added[1][1] == 4, "activated and reported at its index")
end
print("insert position ok")

-- Active but changed: saved, then left and re-entered so it applies now.
ours.systems[1].anchorInfo.offsetY = 10
ns, calls, _, Fire = Load({ layouts = { ours, mine }, activeLayout = 3 }, true)
ns.ApplyEditModeLayout()
Fire("EDIT_MODE_LAYOUTS_UPDATED")
check(#calls.saves == 1 and calls.active[1] == 1 and calls.active[2] == 3, "re-entered after saving")
print("changed ok")

-- Entering the world before Blizzard has the layouts: wait for them.
ns, calls, _, Fire = Load({ layouts = {}, activeLayout = 1 }, false)
ns.ApplyEditModeLayout()
Fire("PLAYER_ENTERING_WORLD")
check(#calls.saves == 0, "no save before the layouts arrived")
Fire("EDIT_MODE_LAYOUTS_UPDATED")
check(#calls.saves == 1, "saved once they arrived")
print("waiting for layouts ok")

-- No room for ours: nothing saved, a notice, and callbacks still run.
local full = {}
for i = 1, 5 do
	full[i] = { layoutName = "A" .. i, layoutType = 1, systems = { System(1) } }
end
full[6] = mine
local notices
ns, calls, notices, Fire = Load({ layouts = full, activeLayout = 3 }, true)
ran = 0
ns.OnEditModeLayoutApplied(function()
	ran = ran + 1
end)
ns.ApplyEditModeLayout()
Fire("EDIT_MODE_LAYOUTS_UPDATED")
check(#calls.saves == 0 and #calls.active == 0, "nothing saved without room")
check(#notices == 1 and notices[1]:find("5 account layouts", 1, true), "the player is told")
check(ran == 1, "callbacks still run")
-- Later applies try again but don't repeat the notice.
ns.UpdateEditModeLayout()
Fire("PLAYER_SPECIALIZATION_CHANGED", "player")
check(#notices == 1, "the notice is shown once per session")
check(#calls.saves == 0, "still nothing saved without room")
print("layout limit ok")

-- HasRoomForOwnLayout counts account layouts only.
local Systems = ns.EditModeSystems
check(Systems.HasRoomForOwnLayout({ mine, mine, mine, mine, mine, mine }, 5), "character layouts don't count")
check(not Systems.HasRoomForOwnLayout(full, 5), "five account layouts")
-- Backup and restore: the player's layout is found again after ours shifted
-- the indices, and ours is deleted on restore.
do
	local account = { layoutName = "Acc", layoutType = 1, systems = { System(1) } }
	local current = { layouts = { account, mine }, activeLayout = 4 }
	ns, calls, _, Fire = Load(current, true)
	local previous = ns.GetActiveEditModeLayout()
	check(previous.name == "Mine" and previous.layoutType == 2, "custom layout remembered by name")
	ns.ApplyEditModeLayout()
	Fire("EDIT_MODE_LAYOUTS_UPDATED")
	-- What the server now holds: presets, Acc, ours, Mine; ours active.
	local withOurs = calls.saves[1].layouts
	current.layouts = { withOurs[3], withOurs[4], withOurs[5] }
	current.activeLayout = 4
	check(ns.GetActiveEditModeLayout() == nil, "ours active: nothing to remember")

	calls.saves, calls.active = {}, {}
	ns.RestoreEditModeLayout(previous)
	local after = calls.saves[1].layouts
	check(#after == 4 and after[3].layoutName == "Acc" and after[4].layoutName == "Mine", "ours deleted")
	check(calls.saves[1].activeLayout == 4, "saved with the active index as it was, like Blizzard")
	check(#calls.deleted == 1 and calls.deleted[1] == 4, "the deletion is reported at ours' index")
	check(calls.active[#calls.active] == 4, "Mine active again at its new index")

	-- A preset is remembered by index.
	current.layouts, current.activeLayout = { mine }, 2
	previous = ns.GetActiveEditModeLayout()
	check(previous.preset == 2 and previous.name == nil, "preset remembered by index")
	calls.saves, calls.active, calls.deleted = {}, {}, {}
	ns.RestoreEditModeLayout(previous)
	check(#calls.saves == 0 and #calls.deleted == 0, "nothing to delete without ours")
	check(calls.active[1] == 2, "preset active again")

	-- No backup, or the player's layout is gone: the first preset.
	calls.active = {}
	ns.RestoreEditModeLayout(nil)
	ns.RestoreEditModeLayout({ name = "Gone", layoutType = 2 })
	check(calls.active[1] == 1 and calls.active[2] == 1, "falls back to the first preset")
end
print("backup and restore ok")

-- A wish set again replaces the first one; once the layout is in place an
-- update writes it, before that the first apply does.
do
	ns, calls, _, Fire = Load({ layouts = {}, activeLayout = 1 }, true)
	ns.UpdateEditModeLayout()
	check(#calls.saves == 0, "no update before the layout is in place")
	ns.SetEditModeSystem(0, 1, { point = "BOTTOM", y = 50 }, { [0] = 1 })
	Fire("EDIT_MODE_LAYOUTS_UPDATED")
	ns.ApplyEditModeLayout()
	check(calls.saves[1].layouts[3].systems[1].anchorInfo.offsetY == 50, "the later wish wins")
	ns.SetEditModeSystem(0, 1, { point = "BOTTOM", y = 60 }, { [0] = 1 })
	ns.UpdateEditModeLayout()
	check(#calls.saves == 2, "saved again")
	check(calls.saves[2].layouts[3].systems[1].anchorInfo.offsetY == 60, "updated position written")
end
print("update ok")

print("edit mode layout tests passed")
