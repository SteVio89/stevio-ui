local ns = StevioUI

-- Where the wardrobe's items are (#103): bags, bank and the body, looked up
-- by item GUID. The bank can only be read while it is open; what it held at
-- the last visit is kept in the store.

local Items = {}
ns.WardrobeItems = Items

local index = {}
local bankOpen = false

-- Set by Items.Install once the module is enabled.
Items.store = nil
Items.slots = nil

local function GUIDAt(location)
	if location and C_Item.DoesItemExist(location) then
		return C_Item.GetItemGUID(location)
	end
	return nil
end

function Items.BagLocation(bag, slot)
	return ItemLocation:CreateFromBagAndSlot(bag, slot)
end

function Items.GUIDInBag(bag, slot)
	return GUIDAt(Items.BagLocation(bag, slot))
end

-- The carried bags, the reagent bag included.
local function BagIDs()
	local ids = {}
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
		ids[#ids + 1] = bag
	end
	return ids
end

-- The bank's containers: the bought tabs of the character and warband bank.
local function BankIDs()
	local ids = {}
	for _, bankType in ipairs({ Enum.BankType.Character, Enum.BankType.Account }) do
		for _, id in ipairs(C_Bank.FetchPurchasedBankTabIDs(bankType) or {}) do
			ids[#ids + 1] = id
		end
	end
	return ids
end

local function ScanContainers(ids, place, found)
	for _, bag in ipairs(ids) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local guid = Items.GUIDInBag(bag, slot)
			if guid then
				index[guid] = { place = place, bag = bag, slot = slot }
				if found then
					found[guid] = true
				end
			end
		end
	end
end

-- Reads where every item is now.
function Items.Scan()
	wipe(index)
	ScanContainers(BagIDs(), "bags")
	if bankOpen then
		local bank = {}
		ScanContainers(BankIDs(), "bank", bank)
		Items.store:SetBank(bank)
	end
	for name, slot in pairs(Items.slots.byName) do
		local guid = GUIDAt(ItemLocation:CreateFromEquipmentSlot(slot.id))
		if guid then
			index[guid] = { place = "worn", slot = name, id = slot.id }
		end
	end
end

function Items.SetBankOpen(open)
	bankOpen = open
end

function Items.BankOpen()
	return bankOpen
end

-- Where the item is (the `where` of WardrobePlan): "worn" and the slot name,
-- "bags", "bank" (also when it lay there at the last visit), or nil.
function Items.Where(guid)
	local entry = index[guid]
	if entry then
		return entry.place, entry.slot
	end
	if not bankOpen and Items.store:InBank(guid) then
		return "bank"
	end
	return nil
end

-- The item's place: { place, bag, slot } in a container, { place = "worn",
-- slot = name, id } on the body; nil when it is not in reach.
function Items.Location(guid)
	return index[guid]
end

function Items.ItemLocation(entry)
	if entry.place == "worn" then
		return ItemLocation:CreateFromEquipmentSlot(entry.id)
	end
	return Items.BagLocation(entry.bag, entry.slot)
end

function Items.IsLocked(entry)
	return C_Item.IsLocked(Items.ItemLocation(entry))
end

-- Whether putting the item on binds it, so that the game asks first (#104).
-- Worn items are bound already.
function Items.Binds(guid)
	local entry = index[guid]
	if not entry or entry.place ~= "bags" then
		return false
	end
	return not C_Item.IsBound(Items.ItemLocation(entry))
end

-- Puts the item at `entry` on the cursor.
function Items.PickUp(entry)
	ClearCursor()
	if entry.place == "worn" then
		PickupInventoryItem(entry.id)
	else
		C_Container.PickupContainerItem(entry.bag, entry.slot)
	end
end

-- Whether the set item takes both hands in the main hand (#113).
function Items.TwoHanded(item)
	local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(item.link)
	return ns.WardrobeSlots.TwoHanded(equipLoc, classID, subclassID)
end

-- A carried bag (the backpack or an equipped bag, not the reagent bag) with
-- a free slot that takes any item, or nil when they are full.
function Items.FreeBag()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free and free > 0 and family == 0 then
			return bag
		end
	end
	return nil
end

-- Moves what is worn in the slot (`id`) into the bag from Items.FreeBag.
function Items.Unequip(id, bag)
	ClearCursor()
	PickupInventoryItem(id)
	if not CursorHasItem() then
		return
	end
	if bag == 0 then
		PutItemInBackpack()
	else
		PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
	end
	if CursorHasItem() then
		ClearCursor()
	end
end

-- What is worn in the set slots now, as set items (slot name -> { guid, link }).
function Items.Worn()
	local items = {}
	for name, slot in pairs(Items.slots.byName) do
		local location = ItemLocation:CreateFromEquipmentSlot(slot.id)
		local guid = GUIDAt(location)
		if guid then
			items[name] = { guid = guid, link = C_Item.GetItemLink(location) }
		end
	end
	return items
end

-- The cursor's item -------------------------------------------------------------

-- Where the cursor's item came from: C_Cursor knows where the client has
-- it; otherwise the last pickup from a bag or the body is remembered.
local lastPicked

-- Called once the module is enabled.
function Items.Install(store, slots)
	Items.store = store
	Items.slots = slots
	hooksecurefunc(C_Container, "PickupContainerItem", function(bag, slot)
		lastPicked = Items.BagLocation(bag, slot)
	end)
	hooksecurefunc("PickupInventoryItem", function(id)
		lastPicked = ItemLocation:CreateFromEquipmentSlot(id)
	end)
end

-- The item on the cursor: { guid, link, itemID, equipLoc }, or nil when the
-- cursor holds no item from the bags, bank or body.
function Items.Cursor()
	local kind, itemID, link = GetCursorInfo()
	if kind ~= "item" then
		return nil
	end
	local location = C_Cursor.GetCursorItem()
	if not (location and location.IsValid and location:IsValid()) then
		location = lastPicked
	end
	local guid = GUIDAt(location)
	if not guid or C_Item.GetItemID(location) ~= itemID then
		return nil
	end
	local equipLoc = select(4, C_Item.GetItemInfoInstant(itemID))
	return { guid = guid, link = C_Item.GetItemLink(location) or link, itemID = itemID, equipLoc = equipLoc }
end
