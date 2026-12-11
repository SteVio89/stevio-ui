-- Run with: lua tests/wardrobe_store_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-wardrobe/Wardrobe/Store.lua")
local Store = ns.WardrobeStore

-- New fills in a missing table and repairs the shown tab.
local store = Store.New(nil)
check(store.db.version == 2 and #store:Sets() == 0 and store:Shown() == nil, "fresh table")

-- Sets of version 1 may take over the Blizzard set of their name once.
local old = Store.New({ version = 1, sets = { { name = "Heal", items = {} } } })
check(old.db.version == 2 and old:Get(1).legacyCopy, "version 1 sets marked as legacy")
check(Store.New({ sets = { { name = "New", items = {} } } }):Get(1).legacyCopy == nil, "new tables aren't")
local saved = { sets = { { name = "Heal", items = {} } }, shown = 5 }
store = Store.New(saved)
check(store.db == saved and store:Shown() == 1 and store.db.bank, "existing table kept, shown repaired")
print("new ok")

-- Add, Find, names.
store = Store.New(nil)
local helm = { guid = "Item-1", link = "[Helm]" }
local ring = { guid = "Item-2", link = "[Ring]" }
local heal = store:Add("  Heal ", { HEADSLOT = helm })
check(heal == 1 and store:Get(1).name == "Heal" and store:Shown() == 1, "added and shown")
check(store:Get(1).items.HEADSLOT ~= helm and store:Get(1).items.HEADSLOT.guid == "Item-1", "items copied")
local index, problem = store:Add("heal")
check(index == nil and problem == "exists", "name taken, case ignored")
index, problem = store:Add("   ")
check(index == nil and problem == "empty", "empty name")
local tank = store:Add("Tank", { HEADSLOT = helm, FINGER0SLOT = ring })
check(tank == 2 and store:Shown() == 2 and store:Find("TANK") == 2 and store:Find("x") == nil, "second set")
print("add ok")

-- Rename.
check(not store:Rename(2, "Heal"), "rename to a taken name")
check(store:Rename(2, "tank") and store:Get(2).name == "tank", "rename to itself with other case")
check(store:Rename(2, "Tank"), "rename back")
print("rename ok")

-- SetItem moves an item within a set; ClearItem empties a slot.
store:SetItem(2, "FINGER1SLOT", ring)
check(store:Get(2).items.FINGER0SLOT == nil and store:Get(2).items.FINGER1SLOT.guid == "Item-2", "ring moved")
local function Count(at)
	local count = 0
	for _ in pairs(store:Get(at).items) do
		count = count + 1
	end
	return count
end
check(Count(2) == 2, "count")
store:ClearItem(2, "HEADSLOT")
check(Count(2) == 1 and store:Holds(1, "Item-1") and not store:Holds(2, "Item-1"), "cleared")
store:SetItem(2, "HEADSLOT", helm)
print("items ok")

-- Which sets hold an item, names and markers.
check(table.concat(store:SetsOf("Item-1"), ",") == "1,2", "sets of helm")
check(store:Names("Item-1") == "Heal, Tank" and store:Names("Item-9") == nil, "names")
check(store:Marker("Item-1") == "HT" and store:Marker("Item-2") == "T" and store:Marker("x") == nil, "markers")
check(Store.Initial("Ölung") == "Ö" and Store.Initial("tank") == "T", "initials, multi-byte kept whole")
print("markers ok")

-- ReplaceItems.
store:ReplaceItems(1, { NECKSLOT = { guid = "Item-3", link = "[Neck]" } })
check(Count(1) == 1 and store:Holds(1, "Item-3") and not store:Holds(1, "Item-1"), "replaced")
print("replace ok")

-- Remove keeps the shown tab on the same set where it can.
local third = store:Add("PvP", {})
check(third == 3 and store:Shown() == 3, "third shown")
store:Remove(1)
check(#store:Sets() == 2 and store:Shown() == 2 and store:Get(2).name == "PvP", "shown follows its set")
store:Show(1)
store:Remove(1)
check(store:Shown() == 1 and store:Get(1).name == "PvP", "shown set removed")
store:Remove(1)
check(store:Shown() == nil and #store:Sets() == 0, "last set removed")
store:Show(4)
check(store:Shown() == nil, "can't show a missing set")
print("remove ok")

-- Bank contents seen at the last visit.
store:SetBank({ ["Item-5"] = true })
check(store:InBank("Item-5") and not store:InBank("Item-6"), "bank")
print("bank ok")

print("wardrobe store tests passed")
