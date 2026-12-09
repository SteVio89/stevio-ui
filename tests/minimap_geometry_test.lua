-- Run with: lua tests/minimap_geometry_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/Minimap/Geometry.lua")
local Geometry = ns.MinimapGeometry

-- 1000 wide: the target ends at 500 + 100 + 200 = 800, the map at 1000 - 20.
check(Geometry.MapSize(1000, 100, 200, -20, 16, 1) == 164, "space between target and map")
check(Geometry.MapSize(1000, 100, 200, -20, 16, 0.75) == 123, "scaled and rounded down")
check(Geometry.MapSize(2000, 100, 200, -20, 16, 1) == 664, "grows with the screen")
check(Geometry.TargetWidth({ { unit = "player", width = 1 }, { unit = "target", width = 150 } }) == 150, "target width")
check(Geometry.TargetWidth({ { unit = "player", width = 1 } }) == 200, "fallback without a target frame")
print("map size ok")

-- The aura block: own debuffs in a row, buff rows above.
local debuffs = { max = 8, size = 18, spacing = 2 }
local buffs = { size = 18, spacing = 2 }
local block = Geometry.AuraBlock(debuffs, { x = 335, y = 172 }, buffs, { x = 335, y = 192 }, 2, 8)
check(block.left == 335 and block.right == 493, "eight icons wide")
check(block.bottom == 172 and block.top == 230, "a debuff row and two buff rows")
block = Geometry.AuraBlock(debuffs, { x = 335, y = 172 }, buffs, { x = 335, y = 192 }, 1, 10)
check(block.right == 533 and block.top == 210, "the wider row counts")
print("aura block ok")

-- The corner with an aura block at 335..493 x 172..230 from the centre.
local function Corner(uiWidth, extra)
	local corner = {
		targetX = 243,
		targetWidth = 200,
		mapX = -12,
		mapY = 44,
		gap = 16,
		sizeScale = 0.75,
		auras = { left = 335, right = 493, bottom = 172, top = 230 },
		barWidth = 244,
		barHeight = 36,
		barY = 4,
		raiseBar = true,
	}
	for key, value in pairs(extra or {}) do
		corner[key] = value
	end
	return Geometry.Corner(uiWidth, corner)
end

-- Wide enough: the map keeps its size and the toolbar its place.
local size, barY = Corner(1478)
check(size == 201 and barY == 4, "3024x1964 at 0.8 unchanged")
-- Bigger maps reach the auras: they stay right of them.
size = Corner(1478, { sizeScale = 1 })
check(size == 1466 - (739 + 493) - 16, "map capped beside the auras")
-- Without auras (unit frames off) only the target frame counts.
size, barY = Corner(1478, { sizeScale = 1, auras = false })
check(size == Geometry.MapSize(1478, 243, 200, -12, 16, 1) and barY == 4, "no auras: no cap")
-- Narrow: the toolbar would cover the buff rows and moves up above them.
size, barY = Corner(1365)
check(44 + size + barY == 234, "toolbar above the auras")
-- A toolbar position set in the options stays.
barY = select(2, Corner(1365, { raiseBar = false }))
check(barY == 4, "saved toolbar position kept")
print("corner ok")

-- The shipped layout on real screens: the target's auras, the map and the
-- mark toolbar never overlap, and the map stays clear of the target frame.
local function Overlap(a, b)
	return a.left < b.right and b.left < a.right and a.bottom < b.top and b.bottom < a.top
end

do
	local real = { config = {}, MAX_GROUPS = 8, UNITS_PER_GROUP = 5 }
	loadAddonFile("Core/Layout.lua", real)
	loadAddonFile("Modules/Units/Config.lua", real)
	loadAddonFile("Modules/Units/TargetAuras.lua", real)
	loadAddonFile("Modules/Group/Config.lua", real)
	loadAddonFile("Modules/Group/Grid.lua", real)
	loadAddonFile("Modules/Minimap/Config.lua", real)
	loadAddonFile("Modules/Minimap/Geometry.lua", real)
	loadAddonFile("Modules/Marks/Config.lua", real)
	loadAddonFile("Modules/Marks/Symbols.lua", real)
	-- The cell width from Modules/Group/Cell.xml.
	function real.GetGroupHalfWidth()
		return math.ceil(real.GetGroupGridWidth(80) / 2)
	end
	local units, marks, minimap = real.config.units, real.config.marks, real.config.minimap
	local barWidth, barHeight = real.MarkSymbols.BarSize(marks)
	check(barWidth == 244 and barHeight == 36, "toolbar size")

	local function Check(label, screenWidth, screenHeight, uiScale)
		local uiHeight = 768 / uiScale
		local uiWidth = uiHeight * screenWidth / screenHeight
		local center = uiWidth / 2
		local perRow, rows = real.TargetBuffLayout(units.targetBuffs)
		local auras = real.MinimapGeometry.AuraBlock(
			units.targetAuras,
			real.LayoutPosition("targetAuras"),
			units.targetBuffs,
			real.LayoutPosition("targetBuffs"),
			rows,
			perRow
		)
		local mapLayout = real.layout.minimap
		local mapSize, marksY = real.MinimapGeometry.Corner(uiWidth, {
			targetX = real.LayoutPosition("target").x,
			targetWidth = real.MinimapGeometry.TargetWidth(units.frames),
			mapX = mapLayout.x,
			mapY = mapLayout.y,
			gap = minimap.gapToTarget,
			sizeScale = minimap.sizeScale,
			auras = auras,
			barWidth = barWidth,
			barHeight = barHeight,
			barY = real.layout.marks.y,
			raiseBar = true,
		})
		local mapRight = uiWidth + mapLayout.x
		local map = { left = mapRight - mapSize, right = mapRight, bottom = mapLayout.y, top = mapLayout.y + mapSize }
		local bar = { left = mapRight - barWidth, right = mapRight, bottom = map.top + marksY }
		bar.top = bar.bottom + barHeight
		local aurasRect = {
			left = center + auras.left,
			right = center + auras.right,
			bottom = auras.bottom,
			top = auras.top,
		}
		check(mapSize > 0, label .. ": a map")
		check(not Overlap(map, aurasRect), label .. ": map clear of the target's auras")
		check(not Overlap(bar, aurasRect), label .. ": toolbar clear of the target's auras")
		local targetRight = center + real.LayoutPosition("target").x + 200
		check(map.left >= targetRight + minimap.gapToTarget, label .. ": map clear of the target frame")
		return mapSize, marksY
	end

	local mapSize, marksY = Check("3024x1964 at 0.8", 3024, 1964, 0.8)
	check(mapSize == 201 and marksY == 4, "the author's screen as before")
	Check("1920x1080 at 0.8", 1920, 1080, 0.8)
	Check("1920x1080 at 1.0", 1920, 1080, 1)
	Check("2560x1600 at 0.9", 2560, 1600, 0.9)
	Check("1680x1050 at 1.0", 1680, 1050, 1)
	Check("3:2 at 0.9", 3000, 2000, 0.9)
	Check("4:3 at 1.0", 1024, 768, 1)
	Check("5:4 at 0.8", 1280, 1024, 0.8)
	Check("21:9 at 0.8", 3440, 1440, 0.8)
	Check("3024x1964 at 0.64", 3024, 1964, 0.64)
	-- Wider target rows and a bigger map in the options still fit.
	units.targetBuffs.iconsPerRow = 12
	minimap.sizeScale = 1
	Check("wide rows, full map", 3024, 1964, 0.8)
	Check("wide rows, full map, 1.0", 1920, 1080, 1)
	print("shipped layout ok")
end

print("minimap geometry tests passed")
