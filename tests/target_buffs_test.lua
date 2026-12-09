-- Run with: lua tests/target_buffs_test.lua  (from the repo root)
-- The target's buffs: rows of iconsPerRow growing upwards. Blizzard's flow
-- layout wraps a row only past its line size (the container's size doesn't
-- matter), so the line size must let exactly iconsPerRow icons in.
local check, loadAddonFile = dofile("tests/helpers.lua")

local ns = loadAddonFile("Modules/Units/TargetAuras.lua", { config = { units = {} } })

local function Buffs(max, iconsPerRow)
	return { max = max, iconsPerRow = iconsPerRow, size = 18, spacing = 2 }
end

local perRow, rows = ns.TargetBuffLayout(Buffs(16, 8))
check(perRow == 8 and rows == 2, "two full rows")
perRow, rows = ns.TargetBuffLayout(Buffs(10, 8))
check(perRow == 8 and rows == 2, "a partly filled second row")
perRow, rows = ns.TargetBuffLayout(Buffs(5, 8))
check(perRow == 5 and rows == 1, "fewer than one row")
perRow, rows = ns.TargetBuffLayout(Buffs(4, 0))
check(perRow == 1 and rows == 4, "iconsPerRow below one counts as one")

-- How many icons Blizzard's flow layout (AnchorUtil.ApplyFlowLayout) puts on
-- the first line: each icon's line size counts the spacing after it.
local function FirstLine(count, size, spacing, maxLineSize)
	local line, placed = 0, 0
	for _ = 1, count do
		local nextLine = line > 0 and line + size or size
		if line > 0 and nextLine > maxLineSize then
			break
		end
		placed = placed + 1
		line = nextLine + spacing
	end
	return placed
end

for _, case in ipairs({ { 16, 8 }, { 16, 5 }, { 12, 6 }, { 3, 1 } }) do
	local options = Buffs(case[1], case[2])
	local iconsPerRow, _, lineSize = ns.TargetBuffLayout(options)
	check(
		FirstLine(options.max, options.size, options.spacing, lineSize) == iconsPerRow,
		("%d per row wrap after %d"):format(case[2], iconsPerRow)
	)
end

-- The shipped config fits the debuff row's width.
local config = {}
loadAddonFile("Modules/Units/Config.lua", { config = config })
local buffs, debuffs = config.units.targetBuffs, config.units.targetAuras
check(
	buffs.iconsPerRow * (buffs.size + buffs.spacing) <= debuffs.max * (debuffs.size + debuffs.spacing),
	"as wide as the debuffs"
)

print("target buffs tests passed")
