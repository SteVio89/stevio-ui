-- Run with: lua tests/action_set_switch_test.lua  (from the repo root)
-- SetSwitcher.lua against a fake action bar: slots, a cursor, known spells,
-- items in the bags and macros.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

-- luacheck: globals HasAction GetActionInfo GetActionText PickupAction PlaceAction
-- luacheck: globals ClearCursor GetCursorInfo GetMacroIndexByName PickupMacro InCombatLockdown
-- luacheck: globals CopyTable CountTable CreateFrame UIParent GameTooltip C_Spell C_Item
-- luacheck: globals GameTooltip_Hide HIGHLIGHT_FONT_COLOR GRAY_FONT_COLOR

local slots, cursor, combat = {}, nil, false
local known, bags, macros = {}, {}, {}
local baseSpell = {}

local function Copy(t)
	if type(t) ~= "table" then
		return t
	end
	local copy = {}
	for k, v in pairs(t) do
		copy[k] = Copy(v)
	end
	return copy
end

function HasAction(slot)
	return slots[slot] ~= nil
end
function GetActionInfo(slot)
	local entry = slots[slot]
	if entry then
		return entry.type, entry.id, entry.subType
	end
end
function GetActionText(slot)
	return slots[slot] and slots[slot].name
end
function PickupAction(slot)
	cursor, slots[slot] = slots[slot], cursor
end
function PlaceAction(slot)
	slots[slot], cursor = cursor, slots[slot]
end
function ClearCursor()
	cursor = nil
end
function GetCursorInfo()
	return cursor and cursor.type
end
function InCombatLockdown()
	return combat
end
function GetMacroIndexByName(name)
	for index, other in ipairs(macros) do
		if other == name then
			return index
		end
	end
	return 0
end
function PickupMacro(index)
	if macros[index] then
		cursor = { type = "macro", id = index, name = macros[index] }
	end
end
C_Spell = {
	PickupSpell = function(id)
		if known[id] then
			cursor = { type = "spell", id = id }
		end
	end,
	GetBaseSpell = function(id)
		return baseSpell[id] or id
	end,
	GetSpellName = function(id)
		return "spell " .. id
	end,
}
C_Item = {
	PickupItem = function(id)
		if bags[id] then
			cursor = { type = "item", id = id }
		end
	end,
	GetItemNameByID = function(id)
		return "item " .. id
	end,
}
CopyTable = Copy
function CountTable(t)
	local count = 0
	for _ in pairs(t) do
		count = count + 1
	end
	return count
end

-- Frames: the shared fakes, so a misspelled or missing method fails here.
CreateFrame = fake.CreateFrame
UIParent = fake.NewWidget("Frame")
-- The game tooltip's methods aren't in widget_methods.lua: only those used.
local tooltip = { lines = {} }
GameTooltip = {
	SetOwner = function(_, owner)
		tooltip.owner, tooltip.lines, tooltip.shown = owner, {}, false
	end,
	AddLine = function(_, text)
		tooltip.lines[#tooltip.lines + 1] = text
	end,
	Show = function()
		tooltip.shown = true
	end,
	Hide = function()
		tooltip.owner, tooltip.shown = nil, false
	end,
	IsOwned = function(_, frame)
		return tooltip.owner == frame
	end,
}
function GameTooltip_Hide()
	GameTooltip:Hide()
end
HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5 }

local printed = {}
local command
local config = {
	sets = { "Leveling", "Healing" },
	sharedBars = { "Bar4" },
	setButtonWidth = 60,
	setButtonHeight = 24,
	highlightAlpha = 0.2,
}
local ns = {
	config = { actionBars = config, style = { palette = { accent = { 1, 1, 1 }, text = { 1, 1, 1 } } } },
	layout = {},
	T = function(english)
		return english
	end,
	Print = function(text)
		printed[#printed + 1] = text
	end,
	RegisterModuleCommand = function(name, moduleName, handler)
		assert(name == "bars" and moduleName == "actionBars")
		command = handler
	end,
}
ns.PrintLine, ns.Notify = ns.Print, ns.Print
function ns.CreateFontString()
	return fake.NewWidget("FontString")
end
local function Noop() end
ns.SetPoint, ns.LayoutPosition, ns.CreatePanel, ns.RegisterEvent = Noop, Noop, Noop, Noop
loadAddonFile("Modules/ActionBars/Sets.lua", ns)
loadAddonFile("Modules/ActionBars/SetSwitcher.lua", ns)

local function Printed(pattern)
	for _, text in ipairs(printed) do
		if text:find(pattern) then
			return true
		end
	end
	return false
end

-- Starts over with these bars, this saved state and these set names.
local function Start(bars, saved, names)
	slots, cursor, combat, printed = Copy(bars), nil, false, {}
	StevioUIActionSets = saved -- luacheck: ignore 111
	config.sets = names or { "Leveling", "Healing" }
	ns.CreateActionSetSwitcher()
	return StevioUIActionSets
end

local fireball = { type = "spell", id = 133 }
local heal = { type = "spell", id = 2050 }
local potion = { type = "item", id = 118 }
local mount = { type = "macro", id = 1, name = "Mount" }
known = { [133] = true, [2050] = true, [999] = true, [1000] = true }
bags = { [118] = true }
macros = { "Mount", "Heal" }

-- First use: the bars become the first set; a new set starts as their copy.
local state = Start({ [1] = fireball, [2] = mount, [25] = potion })
check(state.current == "Leveling" and next(state.sets) == nil, "first use")
command("healing")
check(state.current == "Healing" and Printed("is new"), "switched to a new set")
check(state.sets.Healing[1].id == 133 and state.sets.Healing ~= state.sets.Leveling, "new set is a copy")
print("first use ok")

-- Switching back and forth restores each set exactly; shared bars stay.
slots[1] = Copy(heal)
slots[3] = { type = "spell", id = 999 }
slots[26] = Copy(heal)
command("Next")
check(state.current == "Leveling", "keywords ignore case")
check(slots[1].id == 133 and slots[3] == nil and slots[2].name == "Mount", "Leveling restored")
check(slots[25].id == 118 and slots[26].id == 2050, "shared bar left alone")
check(state.sets.Healing[1].id == 2050 and state.sets.Healing[3].id == 999, "Healing saved on leaving")
command("2")
check(slots[1].id == 2050 and slots[3].id == 999, "Healing restored")
print("switch ok")

-- An action that can't be placed leaves its slot empty and stays in the set.
known[999] = nil
command("leveling")
command("healing")
check(slots[3] == nil and state.missing[3].id == 999, "unplaceable spell is missing")
check(Printed("could not be placed"), "missing reported")
command("leveling")
check(state.sets.Healing[3].id == 999 and next(state.missing) == nil, "missing saved back into its set")
command("healing")
printed = {}
command("FORGET")
check(next(state.missing) == nil and Printed("Removed 1 unplaced"), "forget")
command("leveling")
check(state.sets.Healing[3] == nil, "forgotten action is gone")
known[999] = true
print("missing ok")

-- A talent's replacement spell is placed through the spell it replaces.
known[1001], baseSpell[1001] = nil, 1000
state.sets.Healing[4] = { type = "spell", id = 1001 }
command("healing")
check(slots[4] and slots[4].id == 1000 and state.missing[4] == nil, "base spell placed")
command("leveling")
print("base spell ok")

-- A deleted macro is missing, not replaced by whatever has its old index now.
command("healing")
slots[2] = nil
macros = { "Heal" }
command("leveling")
check(slots[2] == nil and state.missing[2].name == "Mount", "deleted macro is missing")
state.sets.Healing[5] = { type = "macro", id = 1 }
command("healing")
check(slots[5] and slots[5].name == "Heal", "a macro saved without a name still uses its index")
macros = { "Mount", "Heal" }
print("macros ok")

-- No switch in combat or with something on the cursor.
local before = state.current
combat = true
command("next")
check(state.current == before and Printed("out of combat"), "not in combat")
combat = false
cursor = potion
command("next")
check(state.current == before and Printed("cursor"), "not with a full cursor")
cursor = nil
print("guards ok")

-- Unknown names list the sets.
printed = {}
command("tank")
check(Printed("Unknown action set: tank") and Printed("Leveling"), "unknown set")
print("command ok")

-- Old saved state by position: migrated to names on load.
state = Start({ [1] = Copy(heal) }, {
	current = 2,
	sets = { { [1] = fireball }, { [1] = heal } },
	missing = {},
})
check(state.current == "Healing" and state.sets.Leveling[1].id == 133 and state.sets[1] == nil, "migrated")
command("next")
check(state.current == "Leveling" and slots[1].id == 133 and state.sets.Healing[1].id == 2050, "migrated sets switch")
print("migration ok")

-- Removing the active set's name: nothing is overwritten and the player is told.
state = Start({ [1] = { type = "item", id = 118 } }, {
	current = "PvP",
	sets = { Leveling = { [1] = fireball }, Healing = { [1] = heal }, PvP = { [1] = potion } },
	missing = {},
}, { "Leveling", "Healing" })
check(state.current == "PvP" and Printed("no longer in the list"), "lost set reported")
command("next")
check(state.current == "Leveling" and slots[1].id == 133, "next goes to the first set")
check(state.sets.PvP[1].id == 118 and state.sets.Leveling[1].id == 133, "lost set saved under its own name")
print("lost set ok")

-- Pages 11-12 (a vehicle's or override bar's actions) stay as the game set
-- them; entries an older version saved there are ignored and dropped.
state = Start({ [1] = Copy(heal), [121] = Copy(potion), [133] = Copy(heal) }, {
	current = "Healing",
	sets = { Leveling = { [1] = fireball, [122] = mount, [133] = fireball }, Healing = { [1] = heal } },
	missing = {},
})
command("leveling")
check(slots[1].id == 133, "set slots switched")
check(slots[121].id == 118 and slots[122] == nil and slots[133].id == 2050, "pages 11-12 left alone")
check(next(state.missing) == nil, "nothing missing there")
check(state.sets.Healing[1].id == 2050 and state.sets.Healing[121] == nil, "not saved on leaving")
command("healing")
check(state.sets.Leveling[122] == nil and state.sets.Leveling[133] == nil, "older entries dropped on saving")
check(slots[121].id == 118 and slots[133].id == 2050, "still left alone")
print("game pages ok")

-- Reordering names keeps each set's actions.
state = Start({ [1] = Copy(heal) }, {
	current = "Healing",
	sets = { Leveling = { [1] = fireball }, Healing = { [1] = heal } },
	missing = {},
}, { "Healing", "Leveling" })
check(#printed == 0, "nothing to report")
command("next")
check(state.current == "Leveling" and slots[1].id == 133 and state.sets.Healing[1].id == 2050, "reordered")
print("reorder ok")

-- The button: its tooltip lists the sets, a click switches and keeps it.
local button = StevioUI_ActionSetButton -- luacheck: globals StevioUI_ActionSetButton
check(button.shown and button.text.text == "LEVELING", "button shows the current set")
button.scripts.OnEnter(button)
check(tooltip.shown and tooltip.lines[2] == "Healing" and tooltip.lines[3] == "Leveling", "tooltip lists the sets")
button.scripts.OnClick(button, "LeftButton")
check(state.current == "Healing" and button.text.text == "HEALING", "click switches")
check(tooltip.owner == button and tooltip.shown, "tooltip stays after the click")
button.scripts.OnLeave(button)
check(not tooltip.shown, "tooltip hides")
print("button ok")

print("action set switch tests passed")
