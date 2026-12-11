local ns = StevioUI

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

-- Whether the off hand must be emptied before `moves` are made (#113): the
-- set puts a two-handed item (`twoHanded(item)`) into the main hand and
-- holds nothing for the off hand, so an off hand worn from the last set has
-- to go too, not stay on or keep the game from taking the two-hander.
function Plan.ClearsOffHand(items, moves, twoHanded)
	if items.SECONDARYHANDSLOT or not items.MAINHANDSLOT then
		return false
	end
	for _, move in ipairs(moves) do
		if move.slot == "MAINHANDSLOT" then
			return twoHanded(items.MAINHANDSLOT) == true
		end
	end
	return false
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

-- Whether every item of the set that can be reached is worn in its slot,
-- items in the bank or missing aside; at least one must be worn. What
-- "the set worn now" means for the key that puts on the next set (#125).
function Plan.IsWornReachable(items, where)
	local any = false
	for slot, item in pairs(items) do
		local status = Plan.Status(item, slot, where)
		if status == "worn" then
			any = true
		elseif status ~= "bank" and status ~= "missing" then
			return false
		end
	end
	return any
end

-- The index of the set in `sets` worn now: the first worn completely,
-- otherwise the first worn as far as its items can be reached; nil when
-- none is.
function Plan.CurrentIndex(sets, where)
	for index, set in ipairs(sets) do
		if Plan.IsWorn(set.items, where) then
			return index
		end
	end
	for index, set in ipairs(sets) do
		if Plan.IsWornReachable(set.items, where) then
			return index
		end
	end
	return nil
end

-- The put-on loop (Equip.PutOn) ----------------------------------------------
--
-- `run` is { passes, declined = { guid = true }, refused = { slot = true } };
-- a pass that ends in a bind question doesn't count, one without an answer
-- does, so an item the game keeps refusing without asking can't keep the
-- loop going (#124).

-- What follows a bind question ({ slot, guid, answer }; `answer` "yes",
-- "no" or nil while none was given): "wait" while its dialog is still open
-- unanswered, "pass" for the next pass, or "finish" once `maxPasses`
-- passes are used up. The second value tells whether the cursor still
-- holds the item and must be emptied (the game didn't ask after all, or
-- the dialog went away unanswered). A "no" leaves the item off for the
-- rest of the run.
function Plan.AfterQuestion(run, question, dialogShown, maxPasses)
	if question.answer == "no" then
		run.declined[question.guid] = true
		run.refused[question.slot] = true
		return "pass", false
	elseif question.answer then
		return "pass", false
	end
	if dialogShown then
		return "wait", false
	end
	run.passes = run.passes + 1
	return run.passes >= maxPasses and "finish" or "pass", true
end

-- What follows a pass that left `pending` moves to make, `asking` the move
-- whose bind question is open (or nil): "ask" (wait for the answer),
-- "finish" (all done, or `maxPasses` used up) or "again".
function Plan.AfterPass(run, pending, asking, maxPasses)
	if asking then
		return "ask"
	end
	run.passes = run.passes + 1
	if pending == 0 or run.passes >= maxPasses then
		return "finish"
	end
	return "again"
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
