local _, ns = ...

-- What putting a set on or the bank buttons have to move (#103). Kept free
-- of WoW API calls so it can be tested outside the game
-- (tests/wardrobe_plan_test.lua).
--
-- `where(guid)` tells where an item is now: "worn" and the slot name it is
-- worn in, "bags", "bank", or nil when it is gone (sold, mailed, destroyed).

local Plan = {}
ns.WardrobePlan = Plan

local Slots = ns.WardrobeSlots

-- How the item meant for `slot` stands: "worn" (in that slot), "body" (worn
-- in another slot, e.g. the other finger), "bags", "bank" or "missing".
function Plan.Status(item, slot, where)
	local place, wornIn = where(item.guid)
	if place == "worn" then
		return wornIn == slot and "worn" or "body"
	end
	return place or "missing"
end

-- The moves that put the set's `items` on, in Slots.ORDER: { slot, guid }
-- for every item not yet worn in its slot that can be reached (in the bags
-- or worn elsewhere), and the slots that can't be reached, as
-- { bank = { slot, ... }, missing = { slot, ... } }.
function Plan.Moves(items, where)
	local moves = {}
	local unreachable = { bank = {}, missing = {} }
	for _, slot in ipairs(Slots.ORDER) do
		local item = items[slot]
		if item then
			local status = Plan.Status(item, slot, where)
			if status == "bags" or status == "body" then
				moves[#moves + 1] = { slot = slot, guid = item.guid }
			elseif status == "bank" or status == "missing" then
				table.insert(unreachable[status], slot)
			end
		end
	end
	return moves, unreachable
end

-- The `moves` to make in one pass (#104). An item that binds when put on
-- (`binds(guid)`) makes the game ask first, and taking the next item onto
-- the cursor would drop that question: so every other move comes first and
-- at most one such move ends the pass, marked `binds = true`. Moves of items
-- in `declined` (guid -> true: the player refused to bind them) are left out.
function Plan.Pass(moves, binds, declined)
	local list, asking = {}, nil
	for _, move in ipairs(moves) do
		if not declined[move.guid] then
			if not binds(move.guid) then
				list[#list + 1] = move
			elseif not asking then
				asking = { slot = move.slot, guid = move.guid, binds = true }
			end
		end
	end
	list[#list + 1] = asking
	return list
end

-- Whether every item of the set is worn in its slot (an empty set is not worn).
function Plan.IsWorn(items, where)
	local any = false
	for slot, item in pairs(items) do
		if Plan.Status(item, slot, where) ~= "worn" then
			return false
		end
		any = true
	end
	return any
end

-- The GUIDs of the set's items lying in the bank, in Slots.ORDER.
function Plan.Fetch(items, where)
	local list = {}
	for _, slot in ipairs(Slots.ORDER) do
		local item = items[slot]
		if item and where(item.guid) == "bank" then
			list[#list + 1] = item.guid
		end
	end
	return list
end

-- The GUIDs of items in the bags that belong to another set of `store` but
-- not to the set at `index`: what "store the other sets" puts in the bank.
-- Each item once, in tab and slot order.
function Plan.StoreOthers(store, index, where)
	local list, seen = {}, {}
	for other, set in ipairs(store:Sets()) do
		if other ~= index then
			for _, slot in ipairs(Slots.ORDER) do
				local item = set.items[slot]
				if
					item
					and not seen[item.guid]
					and not store:Holds(index, item.guid)
					and where(item.guid) == "bags"
				then
					seen[item.guid] = true
					list[#list + 1] = item.guid
				end
			end
		end
	end
	return list
end
