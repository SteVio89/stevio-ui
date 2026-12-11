local ns = StevioUI

-- The wardrobe (#103): gear sets kept by the addon and shown as a mannequin
-- beside the bags and the bank. Sets are edited by dropping items on the
-- mannequin, without equipping them; putting a set on also saves it as a
-- Blizzard equipment set of the same name. Set items are covered in the
-- bags, can't be sold and are marked where they could get lost.
--
-- Slots.lua, Store.lua and Plan.lua hold the parts without game API calls
-- (tested in tests/wardrobe_*_test.lua), Items.lua finds items, Equip.lua
-- moves them, Bags.lua covers them in Blizzard's bags and Panel.lua is the
-- mannequin.

local Wardrobe = ns.RegisterModule("wardrobe", {})

local Slots = ns.WardrobeSlots
local Store = ns.WardrobeStore
local Items = ns.WardrobeItems
local Equip = ns.WardrobeEquip
local Bags = ns.WardrobeBags
local Panel = ns.WardrobePanel
local T = ns.T

local store

local function Refresh()
	Items.Scan()
	Panel.Refresh()
	Bags.Refresh()
end

-- Bag updates come in bursts; one refresh after the last one is enough.
local pending = false
local function ScheduleRefresh()
	if pending then
		return
	end
	pending = true
	C_Timer.After(0.1, function()
		pending = false
		Refresh()
	end)
end

-- The slots this client has: GetInventorySlotInfo fails for unknown names.
local function Probe(name)
	local ok, id, texture = pcall(GetInventorySlotInfo, name)
	if ok and id then
		return id, texture
	end
	return nil
end

function Wardrobe:OnEnable()
	-- Until the split (#120) the core saved the sets as StevioUIWardrobe.
	store = Store.New(ns.TakeOverSaved("StevioUIWardrobeStore", "StevioUIWardrobe"))
	StevioUIWardrobeStore = store.db
	local slots = Slots.Available(Probe)

	Items.Install(store, slots)
	Equip.store, Equip.slots = store, slots
	Equip.onChange = ScheduleRefresh
	Equip.Install()
	Panel.onChange = Refresh
	Panel.Install(store, slots)
	Bags.Install(store)

	ns.RegisterEvent("BAG_UPDATE_DELAYED", ScheduleRefresh)
	ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", ScheduleRefresh)
	ns.RegisterEvent("PLAYERBANKSLOTS_CHANGED", ScheduleRefresh)
	ns.RegisterEvent("BANKFRAME_OPENED", function()
		Items.SetBankOpen(true)
		ScheduleRefresh()
	end)
	ns.RegisterEvent("BANKFRAME_CLOSED", function()
		Items.SetBankOpen(false)
		ScheduleRefresh()
	end)
	Refresh()
end

-- Keybinding (Bindings.xml): puts on the next set.
function ns.NextWardrobeSet()
	if Wardrobe.active then
		Equip.PutOnNext()
	end
end

-- /sui wardrobe lists the sets; /sui wardrobe <name> puts one on.
ns.RegisterModuleCommand("wardrobe", "wardrobe", function(input)
	if input == "" then
		Items.Scan()
		local worn = Equip.WornIndex()
		local names = {}
		for index, set in ipairs(store:Sets()) do
			names[#names + 1] = index == worn and (set.name .. T(" (worn)", " (angelegt)")) or set.name
		end
		if #names == 0 then
			ns.Print(
				T(
					"The wardrobe has no sets yet; open your bags and click +.",
					"Die Garderobe hat noch keine Sets; öffne die Taschen und klicke +."
				)
			)
		else
			ns.Print(T("Wardrobe: %s", "Garderobe: %s"):format(table.concat(names, ", ")))
		end
		return
	end
	local index = store:Find(input)
	if index then
		Equip.PutOn(index)
	else
		ns.Print(T("No set named %s.", "Kein Set namens %s."):format(input))
	end
end)
