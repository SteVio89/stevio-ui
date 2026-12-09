-- Run with: lua tests/action_sets_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/ActionBars/Sets.lua")
local Sets = ns.ActionSets

local fireball = { type = "spell", id = 133 }
local heal = { type = "spell", id = 2050 }
local potion = { type = "item", id = 118 }

check(Sets.Same(nil, nil), "two empty slots")
check(not Sets.Same(fireball, nil), "spell vs empty")
check(Sets.Same(fireball, { type = "spell", id = 133 }), "same spell")
check(not Sets.Same(fireball, heal), "different spells")
check(not Sets.Same({ type = "item", id = 133 }, fireball), "same id, different type")
check(
	Sets.Same({ type = "macro", id = 3, name = "Mount" }, { type = "macro", id = 5, name = "Mount" }),
	"macros by name"
)
check(
	not Sets.Same({ type = "macro", id = 3, name = "Mount" }, { type = "macro", id = 3, name = "Heal" }),
	"renamed macro"
)

-- Only differing slots change; slots beyond the main bar (other bars, pages) count too.
local current = { [1] = fireball, [2] = potion, [61] = fireball }
local wanted = { [1] = heal, [2] = potion, [62] = heal, [100] = potion }
local changes = Sets.Changes(current, wanted)
check(#changes == 4, "four slots differ")
check(changes[1].slot == 1 and changes[1].action == heal, "replace")
check(changes[2].slot == 61 and changes[2].action == nil, "clear")
check(changes[3].slot == 62 and changes[3].action == heal, "fill")
check(changes[4].slot == 100, "bonus bar page")
check(#Sets.Changes(wanted, wanted) == 0, "nothing to do")
check(#Sets.Changes({ [181] = heal }, {}) == 0, "beyond the last slot")

-- Slots of shared bars stay as they are in every set.
local shared = Sets.BarSlots({ "Bar4", "Bar5", "NoSuchBar" })
check(shared[25] and shared[36] and shared[37] and shared[48], "both bars' slots")
check(not shared[24] and not shared[49], "only those slots")
local kept = Sets.Changes({ [25] = potion, [30] = heal, [1] = fireball }, { [26] = fireball, [1] = heal }, shared)
check(#kept == 1 and kept[1].slot == 1, "shared slots are neither cleared nor filled")
check(next(Sets.BarSlots(nil)) == nil, "no shared bars")

check(Sets.Next(1, 2) == 2 and Sets.Next(2, 2) == 1, "wraps")
check(Sets.Next(nil, 3) == 1, "starts at one")
check(Sets.Next(1, 0) == nil, "no sets")
check(Sets.Previous(2, 2) == 1 and Sets.Previous(1, 2) == 2, "previous wraps")
check(Sets.Previous(1, 3) == 3 and Sets.Previous(3, 3) == 2, "previous of three")
check(Sets.Previous(1, 1) == 1, "previous of one")
check(Sets.Previous(1, 0) == nil, "previous without sets")
check(Sets.Previous(nil, 3) == 3, "previous without a current set is the last")

local names = { "Leveling", "Healing" }
check(Sets.Find(names, "healing") == 2, "by name")
check(Sets.Find(names, "1") == 1, "by number")
check(Sets.Find(names, "3") == nil, "number out of range")
check(Sets.Find(names, "tank") == nil, "unknown name")

check(Sets.IndexOf(names, "Healing") == 2, "index by exact name")
check(Sets.IndexOf(names, "healing") == nil, "stored names match exactly")

-- Saved state: first use takes the first name.
local state = {}
check(Sets.Load(state, names) == nil, "nothing lost on first use")
check(state.current == "Leveling" and next(state.sets) == nil and next(state.missing) == nil, "first use")

-- Sets stored by position move to the name at that position, once.
local a, b, c = { [1] = fireball }, { [1] = heal }, { [1] = potion }
state = { current = 2, sets = { a, b, c }, missing = { [5] = heal } }
check(Sets.Load(state, names) == nil, "migrated current is listed")
check(state.current == "Healing" and state.sets.Leveling == a and state.sets.Healing == b, "moved by position")
check(state.sets["#3"] == c and state.sets[1] == nil and state.sets[3] == nil, "unnamed position kept, numbers gone")
check(state.missing[5] == heal, "missing actions stay with the active set")
check(Sets.Load(state, names) == nil and state.sets.Leveling == a, "a second load changes nothing")
state = { current = 3, sets = { a, b, c } }
check(Sets.Load(state, names) == "#3" and state.current == "#3", "active position without a name stays active")

-- Removing or reordering names keeps every set with its own actions.
state = { current = "Healing", sets = { Leveling = a, Healing = b } }
check(Sets.Load(state, { "Healing", "Leveling" }) == nil and state.current == "Healing", "reordered")
state = { current = "PvP", sets = { Leveling = a, PvP = c }, missing = { [5] = heal } }
check(Sets.Load(state, names) == "PvP", "removed active set is reported")
check(state.current == "PvP" and state.sets.Leveling == a and state.missing[5] == heal, "nothing taken over")

-- Save keeps unplaced actions in slots that are still empty.
state = { current = "Leveling", sets = {}, missing = { [1] = heal, [2] = potion } }
Sets.Save(state, { [1] = fireball })
check(state.sets.Leveling[1] == fireball and state.sets.Leveling[2] == potion, "missing merged into empty slots")
check(next(state.missing) == nil, "missing cleared")

print("action sets tests passed")
