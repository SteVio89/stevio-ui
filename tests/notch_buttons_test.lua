-- Run with: lua tests/notch_buttons_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-notch/Notch/Buttons.lua")
local Buttons = ns.NotchButtons

local function info(extra)
	local result = { name = "DBMMinimapButton", owner = "DBM-Core", isButton = true, width = 31, height = 31 }
	for k, v in pairs(extra) do
		result[k] = v
	end
	return result
end

-- Only named buttons another addon created count; Blizzard's (no owner) and ours stay.
check(Buttons.IsAddonButton(info({})), "addon button")
check(not Buttons.IsAddonButton(info({ owner = false })), "Blizzard button (secure global)")
check(not Buttons.IsAddonButton(info({ owner = "stevio-ui" })), "our own frame")
check(not Buttons.IsAddonButton(info({ owner = "stevio-ui-maps" })), "a frame of one of our parts")
check(not Buttons.IsAddonButton(info({ name = false })), "unnamed frame")
check(not Buttons.IsAddonButton(info({ isButton = false })), "plain frame")
check(not Buttons.IsAddonButton(info({ width = 12, height = 12 })), "map pin")

-- Grid: lines are centred, the last one holds the rest.
local positions, height = Buttons.Grid(0, 100, 20, 5)
check(#positions == 0 and height == 0, "empty grid")

positions, height = Buttons.Grid(2, 100, 20, 5)
check(height == 20, "one line")
check(positions[1].x == 27.5 and positions[2].x == 52.5, "single line centred")
check(positions[1].y == 0 and positions[2].y == 0, "single line on top")

-- 100 wide fits 4 of 20 + 5 gap (4 * 20 + 3 * 5 = 95).
positions, height = Buttons.Grid(5, 100, 20, 5)
check(height == 45, "two lines")
check(positions[1].x == 2.5 and positions[4].x == 77.5, "full line")
check(positions[5].x == 40 and positions[5].y == 25, "rest centred on the next line")

-- Narrower than one button still gives one column.
positions = Buttons.Grid(2, 10, 20, 5)
check(positions[2].y == 25, "at least one column")

-- Slot order: stevio-ui's own buttons first, then the others by name.
check(Buttons.SlotOrder(true, "Z", false, "A"), "own before foreign")
check(not Buttons.SlotOrder(false, "A", true, "Z"), "foreign after own")
check(Buttons.SlotOrder(false, "A", false, "B") and not Buttons.SlotOrder(false, "B", false, "A"), "then by name")
check(Buttons.SlotOrder(true, "A", true, "B"), "own ones by name too")

print("notch buttons tests passed")
