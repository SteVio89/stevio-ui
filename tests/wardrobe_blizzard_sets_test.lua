-- Run with: lua tests/wardrobe_blizzard_sets_test.lua  (from the repo root)
-- The wardrobe only changes Blizzard equipment sets it made itself (#117):
-- kept by id and name, so a set of the player's (same name, a reused id, or
-- renamed in Blizzard's manager) is never overwritten, renamed or deleted.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- Blizzard's sets by id: { name = ... }.
local blizzard = {}
_G.C_EquipmentSet = {
	GetEquipmentSetInfo = function(id)
		return blizzard[id] and blizzard[id].name or nil
	end,
	GetEquipmentSetID = function(name)
		for id, set in pairs(blizzard) do
			if set.name == name then
				return id
			end
		end
	end,
	ModifyEquipmentSet = function(id, name)
		blizzard[id].name = name
	end,
	DeleteEquipmentSet = function(id)
		blizzard[id] = nil
	end,
}

local ns = loadAddonFile("stevio-ui-wardrobe/Wardrobe/Equip.lua", {
	T = function(en)
		return en
	end,
	SafeCall = function(fn, ...)
		return pcall(fn, ...)
	end,
})
local Equip = ns.WardrobeEquip

-- A set of the player's with the wardrobe set's name is not the wardrobe's.
blizzard[1] = { name = "Heal" }
local heal = { name = "Heal" }
check(Equip.BlizzardCopyID(heal) == nil, "the player's set of the same name isn't ours")
Equip.DeleteBlizzardCopy(heal)
check(blizzard[1], "and isn't deleted")

-- An older version's set takes the one of its name over once.
local legacy = { name = "Heal", legacyCopy = true }
check(Equip.BlizzardCopyID(legacy) == 1 and legacy.blizzardName == "Heal", "legacy set adopts its copy")
check(Equip.BlizzardCopyID(legacy) == 1 and not legacy.legacyCopy, "only once")
legacy.name = "Healer"
Equip.RenameBlizzardCopy(legacy)
check(blizzard[1].name == "Healer" and legacy.blizzardName == "Healer", "renamed along")
print("ownership ok")

-- Renamed in Blizzard's manager, or the id reused for another set: no longer ours.
blizzard[1].name = "Mine now"
check(Equip.BlizzardCopyID(legacy) == nil and legacy.blizzardID == nil, "renamed by the player")
blizzard[2] = { name = "PvP" }
local tank = { name = "Tank", blizzardID = 2, blizzardName = "Tank" }
check(Equip.BlizzardCopyID(tank) == nil, "a reused id isn't ours")
Equip.DeleteBlizzardCopy(tank)
check(blizzard[2], "and the player's set stays")

-- Ours: deleted with the wardrobe set.
blizzard[3] = { name = "Dps" }
local dps = { name = "Dps", blizzardID = 3, blizzardName = "Dps" }
Equip.DeleteBlizzardCopy(dps)
check(blizzard[3] == nil and dps.blizzardID == nil, "our copy deleted")
print("foreign sets ok")

print("wardrobe blizzard sets tests passed")
