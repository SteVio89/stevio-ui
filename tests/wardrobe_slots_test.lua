-- Run with: lua tests/wardrobe_slots_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-wardrobe/Wardrobe/Slots.lua")
local Slots = ns.WardrobeSlots

-- No shirt or tabard; the main hand comes before the off hand.
local order = table.concat(Slots.ORDER, " ")
check(not order:find("SHIRT") and not order:find("TABARD"), "no shirt or tabard")
check(order:find("MAINHANDSLOT") < order:find("SECONDARYHANDSLOT"), "main hand first")
check(#Slots.ORDER == 17, "17 slots")
print("order ok")

-- Available: slots the client lacks are left out.
local ids = {}
for index, name in ipairs(Slots.ORDER) do
	ids[name] = index
end
local function Probe(withRanged)
	return function(name)
		if name == "RANGEDSLOT" and not withRanged then
			return nil
		end
		return ids[name], "tex-" .. name
	end
end
local modern = Slots.Available(Probe(false))
check(#modern.bottom == 2 and modern.byName.RANGEDSLOT == nil, "no ranged slot")
check(#modern.left == 6 and #modern.right == 8, "columns")
check(modern.byName.HEADSLOT.id == ids.HEADSLOT and modern.byName.HEADSLOT.texture == "tex-HEADSLOT", "slot info")
local classic = Slots.Available(Probe(true))
check(#classic.bottom == 3 and classic.byName.RANGEDSLOT, "ranged slot")
print("available ok")

-- Targets: per equip location, client and class.
local function Targets(equipLoc, available, canDualWield)
	return table.concat(Slots.Targets(equipLoc, { available = available.byName, canDualWield = canDualWield }), " ")
end
check(Targets("INVTYPE_HEAD", modern) == "HEADSLOT", "head")
check(Targets("INVTYPE_ROBE", modern) == "CHESTSLOT", "robe")
check(Targets("INVTYPE_FINGER", modern) == "FINGER0SLOT FINGER1SLOT", "rings")
check(Targets("INVTYPE_WEAPON", modern, false) == "MAINHANDSLOT", "one-hander without dual wield")
check(Targets("INVTYPE_WEAPON", modern, true) == "MAINHANDSLOT SECONDARYHANDSLOT", "dual wield")
check(Targets("INVTYPE_SHIELD", modern) == "SECONDARYHANDSLOT", "shield")
check(Targets("INVTYPE_RANGED", modern) == "MAINHANDSLOT", "bow in the main hand")
check(Targets("INVTYPE_RANGED", classic) == "RANGEDSLOT", "bow in the ranged slot")
check(Targets("INVTYPE_RELIC", modern) == "", "no relic without ranged slot")
check(Targets("INVTYPE_RELIC", classic) == "RANGEDSLOT", "relic")
check(Targets("INVTYPE_TABARD", modern) == "" and Targets("INVTYPE_BODY", modern) == "", "no tabard or shirt")
check(Targets("", modern) == "" and Targets("INVTYPE_BAG", modern) == "", "not wearable")
print("targets ok")

-- Pick.
local opts = { available = modern.byName, canDualWield = false }
local free = { FINGER1SLOT = true }
local function IsFree(name)
	return free[name] == true
end
check(Slots.Pick("INVTYPE_FINGER", "FINGER0SLOT", opts, IsFree) == "FINGER0SLOT", "dropped where it fits")
check(Slots.Pick("INVTYPE_FINGER", "HEADSLOT", opts, IsFree) == "FINGER1SLOT", "free fitting slot")
check(Slots.Pick("INVTYPE_TRINKET", nil, opts, IsFree) == "TRINKET0SLOT", "first fitting slot")
check(Slots.Pick("INVTYPE_BAG", "HEADSLOT", opts, IsFree) == nil, "fits nowhere")
print("pick ok")

-- Two-handed in the main hand (#113): two-handers, bows, guns and
-- crossbows, but no wands or one-handers.
check(Slots.TwoHanded("INVTYPE_2HWEAPON", 2, 1), "two-hander")
check(Slots.TwoHanded("INVTYPE_RANGED", 2, 2), "bow")
check(Slots.TwoHanded("INVTYPE_RANGEDRIGHT", 2, 3), "gun")
check(not Slots.TwoHanded("INVTYPE_RANGEDRIGHT", 2, 19), "wand")
check(not Slots.TwoHanded("INVTYPE_WEAPON", 2, 7), "one-hander")
check(not Slots.TwoHanded(nil), "unknown item")
print("two-handed ok")

print("wardrobe slots tests passed")
