local _, ns = ...

-- Putting a set on, its copy in Blizzard's equipment manager and the bank
-- buttons (#103).

local Equip = {}
ns.WardrobeEquip = Equip

local Items = ns.WardrobeItems
local Plan = ns.WardrobePlan
local Slots = ns.WardrobeSlots
local T = ns.T

-- Tries again while items are still locked from the previous swap.
local PASS_DELAY = 0.3
local MAX_PASSES = 6

-- Set by the module once enabled.
Equip.store = nil
Equip.slots = nil
-- Runs after gear or bank contents were changed by a button.
Equip.onChange = nil

local running

-- "Head, Off Hand": the client's names of slots.
local function SlotNames(names)
	local list = {}
	for _, name in ipairs(names) do
		list[#list + 1] = _G[name] or name
	end
	return table.concat(list, ", ")
end

local function Changed()
	if Equip.onChange then
		Equip.onChange()
	end
end

-- The index of the first set worn completely, or nil.
function Equip.WornIndex()
	for index, set in ipairs(Equip.store:Sets()) do
		if Plan.IsWorn(set.items, Items.Where) then
			return index
		end
	end
	return nil
end

-- Blizzard's equipment manager ------------------------------------------------------

local function HasManager()
	return C_EquipmentSet and C_EquipmentSet.SaveEquipmentSet and C_EquipmentSet.GetEquipmentSetID
end

-- Saves what is worn in the set's slots as the Blizzard set of the same
-- name (created when missing); every other slot is ignored, so Blizzard's
-- set leaves it alone too. Its tooltip line and protection then match ours.
local function SaveBlizzardCopy(set)
	if not HasManager() then
		return
	end
	local used = {}
	for name in pairs(set.items) do
		local slot = Equip.slots.byName[name]
		if slot then
			used[slot.id] = true
		end
	end
	for id = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
		if not used[id] then
			C_EquipmentSet.IgnoreSlotForSave(id)
		end
	end
	local id = C_EquipmentSet.GetEquipmentSetID(set.name)
	if id then
		C_EquipmentSet.SaveEquipmentSet(id)
	else
		-- The main hand's icon, or the question mark.
		local main = Equip.slots.byName.MAINHANDSLOT
		local icon = main and GetInventoryItemTexture("player", main.id) or 134400
		C_EquipmentSet.CreateEquipmentSet(set.name, icon)
	end
	C_EquipmentSet.ClearIgnoredSlotsForSave()
end

function Equip.RenameBlizzardCopy(oldName, newName)
	local id = HasManager() and C_EquipmentSet.GetEquipmentSetID(oldName)
	if id and C_EquipmentSet.ModifyEquipmentSet then
		ns.SafeCall(C_EquipmentSet.ModifyEquipmentSet, id, newName)
	end
end

function Equip.DeleteBlizzardCopy(name)
	local id = HasManager() and C_EquipmentSet.GetEquipmentSetID(name)
	if id and C_EquipmentSet.DeleteEquipmentSet then
		ns.SafeCall(C_EquipmentSet.DeleteEquipmentSet, id)
	end
end

-- Putting a set on ------------------------------------------------------------------

-- The game's "Equipping this item will bind it to you" dialogs
-- (Blizzard_StaticPopup_Game/Mainline/GameDialogDefs.lua).
local BIND_DIALOGS = { "EQUIP_BIND", "EQUIP_BIND_REFUNDABLE", "EQUIP_BIND_TRADEABLE" }

local function BindDialogShown()
	for _, which in ipairs(BIND_DIALOGS) do
		if StaticPopup_Visible(which) then
			return true
		end
	end
	return false
end

-- The bind question open for the running set: { slot, guid, answer }, the
-- answer "yes" or "no" once the player clicked.
local question

-- Called once the module is enabled: the dialogs' buttons call these.
local installed = false
function Equip.Install()
	if installed then
		return
	end
	installed = true
	local function Answer(answer)
		if question and not question.answer then
			question.answer = answer
		end
	end
	if EquipPendingItem then
		hooksecurefunc("EquipPendingItem", function()
			Answer("yes")
		end)
	end
	if CancelPendingEquip then
		hooksecurefunc("CancelPendingEquip", function()
			Answer("no")
		end)
	end
end

-- One round of swaps; returns how many were still needed, what can't be
-- reached, and the move the game asks about before binding its item (the
-- pass stops there: putting another item on the cursor would drop the
-- question).
local function Pass(set, declined)
	Items.Scan()
	local moves, unreachable = Plan.Moves(set.items, Items.Where)
	moves = Plan.Pass(moves, Items.Binds, declined)
	for _, move in ipairs(moves) do
		local entry = Items.Location(move.guid)
		local target = Equip.slots.byName[move.slot]
		if entry and target and not Items.IsLocked(entry) and not IsInventoryItemLocked(target.id) then
			Items.PickUp(entry)
			if CursorHasItem() then
				PickupInventoryItem(target.id)
			end
			if move.binds or BindDialogShown() then
				return #moves, unreachable, move
			end
			-- Refused (e.g. a two-hander with the off hand's item unable to
			-- go into full bags): put it back.
			if CursorHasItem() then
				ClearCursor()
			end
		end
	end
	return #moves, unreachable, nil
end

local function Finish(set, pending, unreachable, refused)
	Items.Scan()
	local notes = {}
	if #unreachable.bank > 0 then
		notes[#notes + 1] = T("in the bank: %s", "in der Bank: %s"):format(SlotNames(unreachable.bank))
	end
	if #unreachable.missing > 0 then
		notes[#notes + 1] = T("missing: %s", "fehlt: %s"):format(SlotNames(unreachable.missing))
	end
	local left = {}
	for _, slot in ipairs(Slots.ORDER) do
		if refused[slot] then
			left[#left + 1] = slot
		end
	end
	if #left > 0 then
		notes[#notes + 1] =
			T("not bound, so not put on: %s", "nicht gebunden, daher nicht angelegt: %s"):format(SlotNames(left))
	end
	if pending > 0 then
		notes[#notes + 1] = T("not everything could be put on", "nicht alles ließ sich anlegen")
	end
	if Plan.IsWorn(set.items, Items.Where) then
		ns.SafeCall(SaveBlizzardCopy, set)
	end
	if #notes > 0 then
		ns.Print(T("Put on %s (%s).", "%s angelegt (%s)."):format(set.name, table.concat(notes, "; ")))
	else
		ns.Print(T("Put on %s.", "%s angelegt."):format(set.name))
	end
	Changed()
end

function Equip.PutOn(index)
	local set = Equip.store:Get(index)
	if not set then
		return
	end
	if InCombatLockdown() then
		ns.Print(T("Gear can't be changed during combat.", "Im Kampf lässt sich die Ausrüstung nicht wechseln."))
		return
	end
	if next(set.items) == nil then
		ns.Print(T("%s holds no items yet.", "%s enthält noch keine Gegenstände."):format(set.name))
		return
	end
	-- The items the player chose not to bind (guid -> true) and their slots
	-- (name -> true): left off for the rest of this run.
	local run = { passes = 0, declined = {}, refused = {} }
	running = run
	question = nil
	local function Step()
		if running ~= run then
			return
		end
		if InCombatLockdown() then
			running, question = nil, nil
			ns.Print(T("Changing gear was stopped by combat.", "Der Ausrüstungswechsel wurde vom Kampf unterbrochen."))
			Changed()
			return
		end
		-- A bind question is open: wait for the player's answer.
		if question then
			local action, clearCursor = Plan.AfterQuestion(run, question, BindDialogShown(), MAX_PASSES)
			if action == "wait" then
				C_Timer.After(PASS_DELAY, Step)
				return
			end
			question = nil
			-- The game didn't ask after all, or the dialog went away
			-- unanswered: the item goes back.
			if clearCursor and CursorHasItem() then
				ClearCursor()
			end
			if action == "finish" then
				-- The game kept refusing an item without asking (#124).
				running = nil
				Items.Scan()
				local moves, unreachable = Plan.Moves(set.items, Items.Where)
				Finish(set, #Plan.Pass(moves, Items.Binds, run.declined), unreachable, run.refused)
				return
			end
		end
		local pending, unreachable, asking = Pass(set, run.declined)
		local action = Plan.AfterPass(run, pending, asking, MAX_PASSES)
		if action == "ask" then
			-- One question per pass, however many unbound items the set has.
			question = { slot = asking.slot, guid = asking.guid }
			C_Timer.After(PASS_DELAY, Step)
		elseif action == "finish" then
			running = nil
			Finish(set, pending, unreachable, run.refused)
		else
			C_Timer.After(PASS_DELAY, Step)
		end
	end
	Step()
end

-- Puts on the set after the one worn now (the first if none is), so a key
-- switches between two sets. A set counts as worn here even with an item in
-- the bank or missing, or the key would put it on again and again (#125).
function Equip.PutOnNext()
	local count = #Equip.store:Sets()
	if count == 0 then
		ns.Print(T("The wardrobe has no sets yet.", "Die Garderobe hat noch keine Sets."))
		return
	end
	Items.Scan()
	local worn = Plan.CurrentIndex(Equip.store:Sets(), Items.Where)
	Equip.PutOn(worn and (worn % count + 1) or 1)
end

-- Bank buttons -----------------------------------------------------------------------

local function BankReady()
	if not Items.BankOpen() then
		return false
	end
	if InCombatLockdown() then
		ns.Print(T("Not during combat.", "Nicht im Kampf."))
		return false
	end
	return true
end

-- Moves the set's items from the bank into the bags.
function Equip.Fetch(index)
	local set = Equip.store:Get(index)
	if not set or not BankReady() then
		return
	end
	Items.Scan()
	for _, guid in ipairs(Plan.Fetch(set.items, Items.Where)) do
		local entry = Items.Location(guid)
		if entry and entry.place == "bank" and not Items.IsLocked(entry) then
			C_Container.UseContainerItem(entry.bag, entry.slot)
		end
	end
	Changed()
end

-- Moves the items of the other sets that this one doesn't use from the bags
-- into the (character) bank.
function Equip.StoreOthers(index)
	if not Equip.store:Get(index) or not BankReady() then
		return
	end
	Items.Scan()
	local bankType = Enum.BankType and Enum.BankType.Character
	for _, guid in ipairs(Plan.StoreOthers(Equip.store, index, Items.Where)) do
		local entry = Items.Location(guid)
		if entry and entry.place == "bags" and not Items.IsLocked(entry) then
			C_Container.UseContainerItem(entry.bag, entry.slot, nil, bankType)
		end
	end
	Changed()
end
