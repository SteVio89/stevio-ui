local ns = StevioUI

-- The mannequin's slots (#103) and which item goes where. Kept free of WoW
-- API calls so it can be tested outside the game (tests/wardrobe_slots_test.lua).

local Slots = {}
ns.WardrobeSlots = Slots

-- Inventory slot names (GetInventorySlotInfo) in the mannequin's three
-- columns, like the character sheet. Shirt and tabard are not part of sets.
-- Slots the client doesn't have (the ranged slot, which also holds relics
-- in clients that have it) are left out at runtime, see Slots.Available.
Slots.COLUMNS = {
	left = { "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "BACKSLOT", "CHESTSLOT", "WRISTSLOT" },
	right = {
		"HANDSSLOT",
		"WAISTSLOT",
		"LEGSSLOT",
		"FEETSLOT",
		"FINGER0SLOT",
		"FINGER1SLOT",
		"TRINKET0SLOT",
		"TRINKET1SLOT",
	},
	bottom = { "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT" },
}

-- Every slot in the order a set is put on: the main hand before the off
-- hand, so a one-hander replacing a two-hander frees the off hand first.
Slots.ORDER = {}
for _, column in ipairs({ "left", "right", "bottom" }) do
	for _, name in ipairs(Slots.COLUMNS[column]) do
		Slots.ORDER[#Slots.ORDER + 1] = name
	end
end

local MAIN, OFF, RANGED = "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT"

-- Where an item's equip location (C_Item.GetItemInfoInstant's 4th value)
-- may go, best slot first.
local TARGETS = {
	INVTYPE_HEAD = { "HEADSLOT" },
	INVTYPE_NECK = { "NECKSLOT" },
	INVTYPE_SHOULDER = { "SHOULDERSLOT" },
	INVTYPE_CLOAK = { "BACKSLOT" },
	INVTYPE_CHEST = { "CHESTSLOT" },
	INVTYPE_ROBE = { "CHESTSLOT" },
	INVTYPE_WRIST = { "WRISTSLOT" },
	INVTYPE_HAND = { "HANDSSLOT" },
	INVTYPE_WAIST = { "WAISTSLOT" },
	INVTYPE_LEGS = { "LEGSSLOT" },
	INVTYPE_FEET = { "FEETSLOT" },
	INVTYPE_FINGER = { "FINGER0SLOT", "FINGER1SLOT" },
	INVTYPE_TRINKET = { "TRINKET0SLOT", "TRINKET1SLOT" },
	INVTYPE_WEAPON = { MAIN, OFF },
	INVTYPE_2HWEAPON = { MAIN },
	INVTYPE_WEAPONMAINHAND = { MAIN },
	INVTYPE_WEAPONOFFHAND = { OFF },
	INVTYPE_SHIELD = { OFF },
	INVTYPE_HOLDABLE = { OFF },
	-- Bows, guns, crossbows and wands: the ranged slot where the client has
	-- one, the main hand otherwise.
	INVTYPE_RANGED = { RANGED, MAIN },
	INVTYPE_RANGEDRIGHT = { RANGED, MAIN },
	INVTYPE_THROWN = { RANGED },
	INVTYPE_RELIC = { RANGED },
}

-- Item class and subclass of wands (Enum.ItemClass.Weapon,
-- Enum.ItemWeaponSubclass.Wand): the one ranged weapon held in one hand.
local WEAPON, WAND = 2, 19

-- Whether an item (C_Item.GetItemInfoInstant's equip location, class and
-- subclass) takes both hands when worn in the main hand: two-handers, bows,
-- guns and crossbows, but not wands (#113).
function Slots.TwoHanded(equipLoc, classID, subclassID)
	if equipLoc == "INVTYPE_2HWEAPON" or equipLoc == "INVTYPE_RANGED" then
		return true
	end
	if equipLoc == "INVTYPE_RANGEDRIGHT" then
		return not (classID == WEAPON and subclassID == WAND)
	end
	return false
end

-- The slots of `columns` the client knows, as { name, id, texture } lists
-- per column plus a by-name lookup. `probe(name)` returns the slot's id
-- and empty-slot texture, or nil for a slot the client doesn't have.
function Slots.Available(probe)
	local result = { byName = {} }
	for column, names in pairs(Slots.COLUMNS) do
		local list = {}
		for _, name in ipairs(names) do
			local id, texture = probe(name)
			if id then
				local slot = { name = name, id = id, texture = texture }
				list[#list + 1] = slot
				result.byName[name] = slot
			end
		end
		result[column] = list
	end
	return result
end

-- The slots an item with `equipLoc` may go into, best first. `opts`:
-- available (by-name lookup of the client's slots), canDualWield (a second
-- one-hander may go into the off hand). Empty for items no set can hold
-- (shirts, tabards, bags, things that can't be worn).
function Slots.Targets(equipLoc, opts)
	local list = {}
	local hasRanged = opts.available[RANGED] ~= nil
	for _, name in ipairs(TARGETS[equipLoc] or {}) do
		local allowed = opts.available[name] ~= nil
		if name == OFF and equipLoc == "INVTYPE_WEAPON" and not opts.canDualWield then
			allowed = false
		end
		if name == MAIN and (equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT") and hasRanged then
			allowed = false
		end
		if allowed then
			list[#list + 1] = name
		end
	end
	return list
end

-- Where a dropped item goes: `slot` if it fits there, otherwise the first
-- fitting slot that `isFree(name)` calls empty, otherwise the first fitting
-- one. nil when it fits nowhere.
function Slots.Pick(equipLoc, slot, opts, isFree)
	local targets = Slots.Targets(equipLoc, opts)
	if #targets == 0 then
		return nil
	end
	for _, name in ipairs(targets) do
		if name == slot then
			return name
		end
	end
	for _, name in ipairs(targets) do
		if isFree(name) then
			return name
		end
	end
	return targets[1]
end
