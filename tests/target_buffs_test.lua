-- Run with: lua tests/target_buffs_test.lua  (from the repo root)
-- The target's buffs: rows of iconsPerRow growing upwards, or one row when
-- Blizzard's layout can't grow upwards.
local check, loadAddonFile = dofile("tests/helpers.lua")

local ns = loadAddonFile("Modules/Units/TargetAuras.lua", { config = { units = {} } })

local rows, max = ns.TargetBuffRows({ max = 16, iconsPerRow = 8 }, true)
check(rows == 2 and max == 16, "two full rows")
rows, max = ns.TargetBuffRows({ max = 10, iconsPerRow = 8 }, true)
check(rows == 2 and max == 10, "a partly filled second row")
rows, max = ns.TargetBuffRows({ max = 5, iconsPerRow = 8 }, true)
check(rows == 1 and max == 5, "fewer than one row")
rows, max = ns.TargetBuffRows({ max = 16, iconsPerRow = 8 }, false)
check(rows == 1 and max == 8, "no upward growth: one row")
rows, max = ns.TargetBuffRows({ max = 4, iconsPerRow = 0 }, true)
check(rows == 4 and max == 4, "iconsPerRow below one counts as one")

-- The shipped config fits the debuff row's width.
local config = {}
loadAddonFile("Modules/Units/Config.lua", { config = config })
local buffs, debuffs = config.units.targetBuffs, config.units.targetAuras
check(
	buffs.iconsPerRow * (buffs.size + buffs.spacing) <= debuffs.max * (debuffs.size + debuffs.spacing),
	"as wide as the debuffs"
)

print("target buffs tests passed")
