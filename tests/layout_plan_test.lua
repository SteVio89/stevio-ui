-- Run with: lua tests/layout_plan_test.lua  (from the repo root)
-- stevio-ui-layout/Layout/Plan.lua: the centre column (#122). Everything is
-- centred on the screen's middle and anchored to the screen; the elements
-- are stacked with one gap; the resource display, swing line and cast bar
-- follow the Essential bar's width as far as Edit Mode's settings go; the
-- frames beside the column are mirrored; the action bars form one block at
-- the bottom that the column stays above. Sizes from the player's dumps.
local check, loadAddonFile = dofile("tests/helpers.lua")

local ns = { config = {} }
loadAddonFile("stevio-ui-layout/Layout/Config.lua", ns)
loadAddonFile("stevio-ui-layout/Layout/Plan.lua", ns)
local Plan = ns.LayoutPlan
local config = ns.config.layout

local function Near(a, b)
	return math.abs(a - b) < 0.6
end

-- Paladin, talent group 1 (dump of 2026-12-11): 1819 x 1181.5 UI units.
local function Paladin(essentialWidth)
	return {
		screen = { width = 1819.2, height = 1181.5 },
		essential = { shown = true, width = essentialWidth or 338, height = 50 },
		utility = { shown = true, width = 226, height = 30 },
		buffIcons = { shown = true, width = 101, height = 36 },
		swing = { true, false, false },
		bars = { [2] = true, [3] = true, [4] = false, [5] = false, [6] = false, [7] = false, [8] = false },
		stance = { shown = true, width = 184, height = 24 },
		pet = { shown = false, width = 318, height = 30 },
		player = { width = 232, height = 100 },
		target = { width = 232, height = 100 },
	}
end

local function Index(entries)
	local byKey = {}
	for _, entry in ipairs(entries) do
		local key = entry.system .. "/" .. tostring(entry.systemIndex)
		check(not byKey[key], "one entry per element: " .. key)
		byKey[key] = entry
	end
	return byKey
end

-- Resource display: as wide as Essential, by size x width setting.
local resource = Plan.Resource(338, config.column)
check(resource.width == 338, "338 wide resource display (size 130 % x width 130 %)")
check(resource.settings[9] == 6 and resource.settings[12] == 8, "size and width settings")
check(resource.settings[4] == 0 and resource.settings[5] == 0, "bars as thin as Edit Mode allows (10)")
local small = Plan.Resource(98, config.column)
check(Near(small.width, 98), "98 wide for the level-1 rogue")
check(small.settings[9] == 0, "the preferred size 70 % when it fits")
check(Plan.Resource(5000, config.column).width == 450, "at most 150 % x 150 %")

-- Swing line: width setting in steps of 10 at half scale, 8 high.
local swing = Plan.Swing(338, config.column)
check(swing.settings[0] == 0 and swing.settings[3] == 460, "scale 50 %, width 213 + 460")
check(Near(swing.width, 336.5) and swing.height == 8, "about 338 wide, 8 high")
check(swing.settings[4] == 1, "height setting 16 (x 0.5)")
check(Plan.Swing(50, config.column).settings[3] == 0, "never below Edit Mode's minimum width")

-- Cast bar: only 100 to 150 %.
check(Plan.Cast(338).settings[0] == 5 and Plan.Cast(338).width == 312, "338 -> 150 %")
check(Plan.Cast(98).settings[0] == 0, "98 -> 100 %")
check(Plan.Cast(242).settings[0] == 2, "242 -> 120 %")

-- The whole plan for the paladin.
local byKey = Index(Plan.Build(Paladin(), config))
local column = config.column

-- Action bars from the bottom up: bar 1, stance, bars 2 and 3.
check(byKey["0/1"].point == "BOTTOM" and byKey["0/1"].x == 0 and byKey["0/1"].y == 4, "bar 1 at the bottom centre")
check(byKey["0/11"].point == "BOTTOM" and byKey["0/11"].y == 53, "stance bar above it, centred alone")
check(byKey["0/2"].y == 81 and byKey["0/3"].y == 130, "bars 2 and 3 above")
for systemIndex = 4, 8 do
	check(byKey["0/" .. systemIndex].y == 179, "switched-off bars wait on top")
end

-- The spine: the lower third (394), as the bars leave room.
local spine = byKey["21/nil"].y
check(spine == 394, "resource display's bottom at a third of the screen")
check(byKey["21/nil"].point == "BOTTOM" and byKey["21/nil"].x == 0, "it grows up from there, centred")

-- Below it, centred, top anchored, one gap apart.
local order = { "29/1", "20/1", "20/2", "1/nil", "20/3" }
local heights = { 8, 50, 30, 23 * 1.5, 36 }
local top = spine
for index, key in ipairs(order) do
	local entry = byKey[key]
	top = top - column.gap
	check(entry.point == "TOP" and entry.relativePoint == "BOTTOM" and entry.x == 0, key .. " centred, top anchored")
	check(Near(entry.y, top), key .. " one gap below the one above")
	top = top - heights[index]
end
check(byKey["1/nil"].settings[0] == 5, "cast bar settings")
check(byKey["29/1"].settings[3] == 460, "swing settings")
check(byKey["29/2"].settings[3] == 460, "hidden swing timers get them too")
check(byKey["17/nil"].y == spine + column.mirrorAbove, "breath bars above the resource display")

-- Beside the column: mirrored, as far out as the widest element (338).
local inner = 338 / 2 + column.side
check(byKey["3/1"].point == "TOPRIGHT" and byKey["3/1"].x == -inner and byKey["3/1"].y == spine, "player left")
check(byKey["3/2"].point == "TOPLEFT" and byKey["3/2"].x == inner and byKey["3/2"].y == spine, "target right")
check(byKey["20/4"].point == "TOPLEFT" and byKey["20/4"].x == inner, "buff bars under the target")
check(byKey["20/4"].y == spine - 100 - column.gap, "one gap under it")
check(byKey["3/4"] == nil and byKey["3/5"] == nil, "party and raid keep their configured place")
check(byKey["6/3"].point == "TOPRIGHT" and byKey["6/3"].x == -203, "defensives under the player frame")
check(byKey["6/3"].y == spine - 100 - 22, "below its pet frame")
check(byKey["9/nil"].x == -inner - 232, "vehicle exit above the portrait")

-- A narrower Essential bar: same centre, the frames move in, nothing up or down.
local narrow = Index(Plan.Build(Paladin(242), config))
check(narrow["20/1"].x == 0 and narrow["20/1"].y == byKey["20/1"].y, "Essential stays put")
local widest = math.max(242, Plan.Resource(242, column).width, Plan.Swing(242, column).width, Plan.Cast(242).width, 226)
check(narrow["3/1"].x == math.floor(-(widest / 2 + column.side) + 0.5), "player frame closer")
check(narrow["3/1"].x > byKey["3/1"].x, "closer than with 338")
check(
	narrow["21/nil"].settings[12] ~= byKey["21/nil"].settings[12]
		or narrow["21/nil"].settings[9] ~= byKey["21/nil"].settings[9],
	"resource display narrower"
)

-- Two-handed or dual wield: an off-hand line pushes the rest down by one line.
local rogue = Paladin(98)
rogue.swing = { true, true, false }
local dual = Index(Plan.Build(rogue, config))
check(dual["29/2"].y == dual["29/1"].y - 8 - column.gap, "off-hand line under the main hand")
check(dual["20/1"].y == dual["29/2"].y - 8 - column.gap, "Essential under both")
check(dual["3/1"].x == math.floor(-(226 / 2 + column.side) + 0.5), "Utility is the widest then")

-- Hidden elements take no room.
local bare = Paladin()
bare.swing = { false, false, false }
bare.utility.shown = false
local noSwing = Index(Plan.Build(bare, config))
check(noSwing["20/1"].y == spine - column.gap, "Essential right under the spine")
check(noSwing["1/nil"].y == spine - column.gap - 50 - column.gap, "cast bar right under Essential")

-- Cooldown Manager off: the fallback width.
local off = Paladin()
off.essential = { shown = false, width = 0, height = 0 }
local offPlan = Index(Plan.Build(off, config))
check(
	offPlan["3/1"].x == math.floor(-(Plan.Cast(column.fallbackWidth).width / 2 + column.side) + 0.5),
	"fallback width"
)

-- Stance and pet bar both: side by side.
local both = Paladin()
both.pet.shown = true
local bothPlan = Index(Plan.Build(both, config))
check(bothPlan["0/11"].point == "BOTTOMRIGHT" and bothPlan["0/12"].point == "BOTTOMLEFT", "side by side")
check(bothPlan["0/2"].y == 53 + 30 + 4, "the taller one sets the row")

-- Many bars on a small screen: the column moves up to stay above them.
local crowded = Paladin()
for systemIndex = 2, 8 do
	crowded.bars[systemIndex] = true
end
crowded.screen.height = 768
local crowdedPlan = Index(Plan.Build(crowded, config))
local barsTop = crowdedPlan["0/8"].y + 45
local lowest = crowdedPlan["20/3"].y - 36
check(lowest >= barsTop + column.aboveBars - 0.6, "column stays above the bars")
check(crowdedPlan["21/nil"].y > 768 / 3, "spine moved up")

-- Merge: planned places over the config, single settings replaced, others kept.
local merged = Plan.Merge({
	{ system = 21, settings = { [7] = 50, [9] = 0 } },
	{ system = 3, systemIndex = 8, default = true, settings = { [16] = 0 } },
	{ system = 2, point = "LEFT", x = 1, y = 2 },
}, {
	{ system = 21, point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 394, settings = { [9] = 6 } },
	{ system = 9, point = "BOTTOMLEFT", relativePoint = "BOTTOM", x = -5, y = 6 },
})
local mergedBy = Index(merged)
check(mergedBy["21/nil"].point == "BOTTOM" and mergedBy["21/nil"].y == 394, "planned place")
check(mergedBy["21/nil"].settings[7] == 50 and mergedBy["21/nil"].settings[9] == 6, "settings merged")
check(mergedBy["3/8"].default == true, "default kept")
check(mergedBy["2/nil"].point == "LEFT", "configured place kept")
check(mergedBy["9/nil"] and mergedBy["9/nil"].x == -5, "planned element without config")

-- Every element of the config ends up with a place or Blizzard's default.
local all = Index(Plan.Merge(config.systems, Plan.Build(Paladin(), config)))
for key, entry in pairs(all) do
	check(entry.default or entry.point, key .. " has a place")
end

-- No action bar hides in combat (visible setting 0 = always, #124).
for index = 1, 8 do
	local bar = all["0/" .. index]
	local visible = bar.settings[5]
	check(visible == nil or visible == 0, "action bar " .. index .. " stays visible in combat")
end

print("layout plan tests passed")
