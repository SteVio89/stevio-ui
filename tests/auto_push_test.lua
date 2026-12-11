-- Run with: lua tests/auto_push_test.lua  (from the repo root)
-- AutoPush.lua: turns the AutoPushSpellToActionBar CVar off (only when it
-- isn't already), and a spell the client still pushes into a free slot is
-- taken off again while the CVar is off; left alone while the player has it on.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- luacheck: globals GetActionInfo PickupAction ClearCursor GetCursorInfo C_CVar InCombatLockdown

local slots, cursor, combat, cvar = {}, nil, false, "1"
local writes = 0

function GetActionInfo(slot)
	local entry = slots[slot]
	if entry then
		return entry.type, entry.id
	end
end
function PickupAction(slot)
	cursor, slots[slot] = slots[slot], cursor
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
C_CVar = {
	GetCVar = function(name)
		assert(name == "AutoPushSpellToActionBar", name)
		return cvar
	end,
	SetCVar = function(name, value)
		assert(name == "AutoPushSpellToActionBar", name)
		cvar, writes = value, writes + 1
	end,
	GetCVarBool = function(name)
		assert(name == "AutoPushSpellToActionBar", name)
		if cvar == nil then
			return nil
		end
		return cvar == "1"
	end,
}

local handler
local queued = {}
local module
local ns = {
	RegisterModule = function(_, m)
		module = m
		return m
	end,
	RegisterEvent = function(event, fn)
		check(event == "SPELL_PUSHED_TO_ACTIONBAR", "listens to the push event")
		handler = fn
	end,
	RunAfterCombat = function(fn)
		if InCombatLockdown() then
			queued[#queued + 1] = fn
		else
			fn()
		end
	end,
}
loadAddonFile("stevio-ui-tweaks/AutoPush/AutoPush.lua", ns)
module:OnEnable()
check(handler, "registered a handler")
check(cvar == "0" and writes == 1, "turned off at login")
module:OnEnable()
check(writes == 1, "not written again while it is off")

local function Push(spellID, slot)
	slots[slot] = { type = "spell", id = spellID }
	handler("SPELL_PUSHED_TO_ACTIONBAR", spellID, slot, 1)
end

-- CVar off: the pushed copy goes, the cursor stays empty.
cvar = "0"
slots[1] = { type = "spell", id = 100 }
Push(100, 7)
check(slots[7] == nil, "a pushed spell is taken off")
check(slots[1].id == 100, "the spell already on the bar stays")
check(cursor == nil, "nothing is left on the cursor")

-- A client without the CVar counts as off.
cvar = nil
Push(101, 8)
check(slots[8] == nil, "taken off when the client lacks the CVar")

-- CVar on: the player wants pushes.
cvar = "1"
Push(102, 9)
check(slots[9] and slots[9].id == 102, "kept while the CVar is on")

-- In combat it waits; a slot that changed meanwhile is left alone.
cvar = "0"
combat = true
Push(103, 10)
Push(104, 11)
check(slots[10] and slots[11], "nothing changes in combat")
slots[11] = { type = "macro", id = 5 }
combat = false
for _, fn in ipairs(queued) do
	fn()
end
check(slots[10] == nil, "taken off after combat")
check(slots[11] and slots[11].type == "macro", "a slot holding something else stays")

-- Something on the cursor: picking the slot up would drop it there.
cursor = { type = "item", id = 9 }
Push(105, 12)
check(slots[12] and slots[12].id == 105, "left alone while the cursor holds something")
check(cursor.type == "item", "the cursor keeps its item")

print("auto push tests passed")
