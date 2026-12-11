-- Run with: lua tests/wardrobe_plan_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-wardrobe/Wardrobe/Slots.lua")
loadAddonFile("stevio-ui-wardrobe/Wardrobe/Store.lua", ns)
loadAddonFile("stevio-ui-wardrobe/Wardrobe/Plan.lua", ns)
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

-- A two-hander empties the off hand first (#113), unless the set holds an
-- off hand of its own (Titan's Grip) or the main hand is already worn.
local twoHanders = { greatsword = true }
local function TwoHanded(item)
	return twoHanders[item.guid] == true
end
places.greatsword = { "bags" }
places.dagger = { "worn", "MAINHANDSLOT" }
local twoHand = { MAINHANDSLOT = I("greatsword") }
check(Plan.ClearsOffHand(twoHand, Plan.Moves(twoHand, Where), TwoHanded), "two-hander clears the off hand")
local grip = { MAINHANDSLOT = I("greatsword"), SECONDARYHANDSLOT = I("shield") }
check(not Plan.ClearsOffHand(grip, Plan.Moves(grip, Where), TwoHanded), "set with its own off hand")
local oneHand = { MAINHANDSLOT = I("staff") }
check(not Plan.ClearsOffHand(oneHand, Plan.Moves(oneHand, Where), TwoHanded), "one-hander keeps the off hand")
local wornMain = { MAINHANDSLOT = I("dagger") }
twoHanders.dagger = true
check(not Plan.ClearsOffHand(wornMain, Plan.Moves(wornMain, Where), TwoHanded), "main hand already worn")
check(not Plan.ClearsOffHand({ HEADSLOT = I("helm") }, {}, TwoHanded), "no main hand")
print("off hand ok")

-- IsWorn.
check(Plan.IsWorn({ HEADSLOT = I("helm"), FINGER1SLOT = I("ringA") }, Where), "worn set")
check(not Plan.IsWorn(heal, Where), "not worn")
check(not Plan.IsWorn({}, Where), "empty set is not worn")
print("worn ok")

-- The set worn now, for the key that puts on the next one (#125): an item
-- in the bank or missing doesn't stop a set from counting as worn.
check(Plan.IsWornReachable({ HEADSLOT = I("helm"), NECKSLOT = I("gone") }, Where), "missing item aside")
check(Plan.IsWornReachable({ HEADSLOT = I("helm"), SECONDARYHANDSLOT = I("shield") }, Where), "bank item aside")
check(not Plan.IsWornReachable(heal, Where), "an item in the bags is not worn")
check(not Plan.IsWornReachable({ NECKSLOT = I("gone") }, Where), "nothing worn at all")
local healMissing = { items = { HEADSLOT = I("helm"), NECKSLOT = I("gone") } }
local full = { items = { HEADSLOT = I("helm"), FINGER1SLOT = I("ringA") } }
local tank = { items = { MAINHANDSLOT = I("staff") } }
check(Plan.CurrentIndex({ healMissing, tank }, Where) == 1, "worn apart from a missing item")
check(Plan.CurrentIndex({ healMissing, full }, Where) == 2, "a set worn completely comes first")
check(Plan.CurrentIndex({ tank }, Where) == nil, "none worn")
print("current set ok")

-- The put-on loop (#124, #127), driven by a made-up game: `script` lists
-- what each pass returns ({ pending, asking }) and, for a question, the
-- answer and whether its dialog shows.
local MAX = 6
local function Run(passResult, answerOf)
	local run = { passes = 0, declined = {}, refused = {} }
	local steps, question, cleared = 0, nil, 0
	while steps < 100 do
		steps = steps + 1
		if question then
			question.answer, question.shown = answerOf(question, steps)
			local action, clear = Plan.AfterQuestion(run, question, question.shown, MAX)
			if clear then
				cleared = cleared + 1
			end
			if action == "finish" then
				return "finish", run, steps, cleared
			end
			if action ~= "wait" then
				question = nil
			end
		end
		if not question then
			local pending, asking = passResult(run)
			local action = Plan.AfterPass(run, pending, asking, MAX)
			if action == "ask" then
				question = { slot = asking.slot, guid = asking.guid }
			elseif action == "finish" then
				return "finish", run, steps, cleared, pending
			end
		end
	end
	return "endless", run, steps, cleared
end

-- Everything goes on in the first pass.
local result, run, steps = Run(function()
	return 0, nil
end)
check(result == "finish" and run.passes == 1 and steps == 1, "done in one pass")

-- Items stay locked: at most MAX passes.
result, run = Run(function()
	return 2, nil
end)
check(result == "finish" and run.passes == MAX, "locked items: stops after the last pass")

-- An unbound item: asked, answered yes, then nothing left.
local wearing = false
result, run = Run(function()
	if wearing then
		return 0, nil
	end
	return 1, { slot = "HEADSLOT", guid = "helm" }
end, function(_, step)
	wearing = step > 2
	return step > 2 and "yes" or nil, true
end)
check(result == "finish" and run.passes == 1 and next(run.refused) == nil, "bind question answered yes")

-- Answered no: the item is left off, the slot reported.
result, run = Run(function(r)
	if r.declined.helm then
		return 0, nil
	end
	return 1, { slot = "HEADSLOT", guid = "helm" }
end, function()
	return "no", true
end)
check(result == "finish" and run.declined.helm and run.refused.HEADSLOT, "bind question answered no")

-- The game refuses the item every time without asking (full bags, too low
-- a level): it used to be tried again every 0.3 s for ever.
local _, cleared, pending
result, run, _, cleared, pending = Run(function()
	return 1, { slot = "MAINHANDSLOT", guid = "staff" }
end, function()
	return nil, false
end)
check(result == "finish", "a silent refusal ends")
check(run.passes == MAX and cleared == MAX, "after the last pass, the cursor emptied each time")
check(pending == nil and next(run.refused) == nil, "finished from the question, nothing reported as refused")
print("put-on loop ok")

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
