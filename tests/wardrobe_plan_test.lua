-- Run with: lua tests/wardrobe_plan_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/Wardrobe/Slots.lua")
loadAddonFile("Modules/Wardrobe/Store.lua", ns)
loadAddonFile("Modules/Wardrobe/Plan.lua", ns)
local Plan, Store = ns.WardrobePlan, ns.WardrobeStore

local places = {
	helm = { "worn", "HEADSLOT" },
	ringA = { "worn", "FINGER1SLOT" },
	ringB = { "bags" },
	staff = { "bags" },
	shield = { "bank" },
	sword = { "bank" },
	cloak = { "bags" },
}
local function Where(guid)
	local place = places[guid]
	if place then
		return place[1], place[2]
	end
	return nil
end
local function I(guid)
	return { guid = guid, link = "[" .. guid .. "]" }
end

-- Status of each item.
check(Plan.Status(I("helm"), "HEADSLOT", Where) == "worn", "worn")
check(Plan.Status(I("ringA"), "FINGER0SLOT", Where) == "body", "worn in the other slot")
check(Plan.Status(I("staff"), "MAINHANDSLOT", Where) == "bags", "bags")
check(Plan.Status(I("shield"), "SECONDARYHANDSLOT", Where) == "bank", "bank")
check(Plan.Status(I("gone"), "NECKSLOT", Where) == "missing", "missing")
print("status ok")

-- Moves in slot order; the bank and missing items are reported.
local heal = {
	HEADSLOT = I("helm"),
	FINGER0SLOT = I("ringA"),
	FINGER1SLOT = I("ringB"),
	MAINHANDSLOT = I("staff"),
	SECONDARYHANDSLOT = I("shield"),
	NECKSLOT = I("gone"),
}
local moves, unreachable = Plan.Moves(heal, Where)
local order = {}
for _, move in ipairs(moves) do
	order[#order + 1] = move.slot .. "=" .. move.guid
end
check(
	table.concat(order, " ") == "FINGER0SLOT=ringA FINGER1SLOT=ringB MAINHANDSLOT=staff",
	"moves: " .. table.concat(order, " ")
)
check(unreachable.bank[1] == "SECONDARYHANDSLOT" and #unreachable.bank == 1, "bank")
check(unreachable.missing[1] == "NECKSLOT" and #unreachable.missing == 1, "missing")
print("moves ok")

-- One pass (#104): items that bind when put on go last, one per pass, and
-- refused ones are left out.
local function Order(list)
	local parts = {}
	for _, move in ipairs(list) do
		parts[#parts + 1] = move.slot .. "=" .. move.guid .. (move.binds and "!" or "")
	end
	return table.concat(parts, " ")
end
local unbound = { ringB = true, staff = true }
local function Binds(guid)
	return unbound[guid] == true
end
check(Plan.Pass(moves, Binds, {}) ~= moves, "a new list")
check(Order(Plan.Pass(moves, Binds, {})) == "FINGER0SLOT=ringA FINGER1SLOT=ringB!", "bound first, one unbound last")
check(
	Order(Plan.Pass(moves, Binds, { ringB = true })) == "FINGER0SLOT=ringA MAINHANDSLOT=staff!",
	"a refused item is skipped, the next one asks"
)
check(Order(Plan.Pass(moves, Binds, { ringB = true, staff = true })) == "FINGER0SLOT=ringA", "all refused")
local function NoneBind()
	return false
end
check(
	Order(Plan.Pass(moves, NoneBind, {})) == "FINGER0SLOT=ringA FINGER1SLOT=ringB MAINHANDSLOT=staff",
	"nothing to bind: all moves in order"
)
print("pass ok")

-- IsWorn.
check(Plan.IsWorn({ HEADSLOT = I("helm"), FINGER1SLOT = I("ringA") }, Where), "worn set")
check(not Plan.IsWorn(heal, Where), "not worn")
check(not Plan.IsWorn({}, Where), "empty set is not worn")
print("worn ok")

-- Bank helpers.
check(table.concat(Plan.Fetch(heal, Where), ",") == "shield", "fetch")
local store = Store.New(nil)
store:Add("Heal", heal)
store:Add("Tank", { BACKSLOT = I("cloak"), MAINHANDSLOT = I("sword"), FINGER1SLOT = I("ringB") })
store:Add("PvP", { BACKSLOT = I("cloak"), HEADSLOT = I("helm") })
-- From Heal: the cloak (Tank and PvP, in the bags) once; ringB is Heal's
-- too, the sword is in the bank already, the helm is worn.
check(table.concat(Plan.StoreOthers(store, 1, Where), ",") == "cloak", "store others from heal")
-- From Tank: the staff (Heal); ringB is Tank's own.
check(table.concat(Plan.StoreOthers(store, 2, Where), ",") == "staff", "store others from tank")
print("bank helpers ok")

print("wardrobe plan tests passed")
