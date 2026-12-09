-- Run with: lua tests/taxi_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local Taxi
loadAddonFile("Modules/Taxi/Taxi.lua", {
	config = { taxi = {} },
	RegisterModule = function(_, module)
		Taxi = module
		return module
	end,
})

-- Flight destinations: only reachable ones, by name ignoring case.
local nodes = Taxi.ReachableSorted({
	{ index = 1, type = "REACHABLE", name = "stormwind", cost = 10 },
	{ index = 2, type = "CURRENT" },
	{ index = 3, type = "REACHABLE", name = "Goldshire", cost = 5 },
	{ index = 4, type = "NONE" },
	{ index = 5, type = "REACHABLE", name = "Ironforge", cost = 20 },
})
check(#nodes == 3, "reachable only")
check(nodes[1].index == 3 and nodes[2].index == 5 and nodes[3].index == 1, "sorted ignoring case")

-- Cost column: nothing for free flights, like Blizzard's flight map.
local function Money(copper)
	return copper .. "c"
end
check(Taxi.CostText(0, Money) == "", "free flight")
check(Taxi.CostText(nil, Money) == "", "no cost known")
check(Taxi.CostText(150, Money) == "150c", "paid flight")

-- Panel height: the rows plus padding, at most the map's height (the rest scrolls).
check(Taxi.PanelHeight(3, 18, 6, 500) == 66, "short list")
check(Taxi.PanelHeight(50, 18, 6, 500) == 500, "long list capped at the map")
check(Taxi.PanelHeight(50, 18, 6, nil) == 912, "no cap")

-- The flight map pin of a node.
local pins = { {}, { taxiNodeData = { slotIndex = 3 } }, { taxiNodeData = { slotIndex = 7 } } }
-- Like the map's pin pools: pins are the keys of pairs().
local active = {}
for _, pin in ipairs(pins) do
	active[pin] = true
end
check(Taxi.FindPin(7, pairs(active)) == pins[3], "pin of node 7")
check(Taxi.FindPin(4, pairs(active)) == nil, "no pin for node 4")

print("taxi tests passed")
