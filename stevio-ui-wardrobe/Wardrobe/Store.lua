local ns = StevioUI

-- The wardrobe's sets (#103), saved per character in StevioUIWardrobeStore. Kept
-- free of WoW API calls so it can be tested outside the game
-- (tests/wardrobe_store_test.lua).
--
-- db = {
--   version = 2,
--   sets = { { name = "Heal", items = { HEADSLOT = { guid, link }, ... },
--              -- the Blizzard set the wardrobe made for it, by id and name
--              blizzardID = 3, blizzardName = "Heal" }, ... },
--   shown = 1,           -- the set whose tab was open last
--   bank = { [guid] = true }, -- items seen in the bank at the last visit
-- }
-- Items are kept by their GUID, which stays the same while the item moves
-- between bags, bank and body; the link draws it once it is gone.

local Store = {}
ns.WardrobeStore = Store
Store.__index = Store

Store.VERSION = 2

function Store.New(db)
	db = db or {}
	db.version = db.version or Store.VERSION
	-- Version 1 didn't keep which Blizzard set it made: it used the one of the
	-- set's name. Its sets may take that one over once (Equip.lua).
	if db.version < 2 then
		for _, set in ipairs(db.sets or {}) do
			set.legacyCopy = true
		end
		db.version = 2
	end
	db.sets = db.sets or {}
	db.bank = db.bank or {}
	if not db.shown or not db.sets[db.shown] then
		db.shown = db.sets[1] and 1 or nil
	end
	return setmetatable({ db = db }, Store)
end

local Trimmed = ns.TrimOrNil

function Store:Sets()
	return self.db.sets
end

function Store:Get(index)
	return index and self.db.sets[index]
end

-- The index of the set called `name`, case ignored.
function Store:Find(name)
	name = Trimmed(name)
	if not name then
		return nil
	end
	name = name:lower()
	for index, set in ipairs(self.db.sets) do
		if set.name:lower() == name then
			return index
		end
	end
	return nil
end

-- Why `name` can't name a set (other than the one at `except`): "empty",
-- "exists", or nil when it can.
function Store:NameProblem(name, except)
	local trimmed = Trimmed(name)
	if not trimmed then
		return "empty"
	end
	local found = self:Find(trimmed)
	if found and found ~= except then
		return "exists"
	end
	return nil
end

-- Adds a set holding `items` (slot name -> { guid, link }, copied) and
-- shows it; returns its index, or nil and the NameProblem.
function Store:Add(name, items)
	local problem = self:NameProblem(name)
	if problem then
		return nil, problem
	end
	local copy = {}
	for slot, item in pairs(items or {}) do
		copy[slot] = { guid = item.guid, link = item.link }
	end
	local sets = self.db.sets
	sets[#sets + 1] = { name = Trimmed(name), items = copy }
	self.db.shown = #sets
	return #sets
end

function Store:Rename(index, name)
	local set = self:Get(index)
	local problem = set and self:NameProblem(name, index)
	if not set or problem then
		return false, problem
	end
	set.name = Trimmed(name)
	return true
end

function Store:Remove(index)
	if not self:Get(index) then
		return
	end
	table.remove(self.db.sets, index)
	local shown = self.db.shown
	if shown and shown >= index then
		shown = shown - 1
	end
	if not self.db.sets[shown or 0] then
		shown = self.db.sets[1] and 1 or nil
	end
	self.db.shown = shown
end

function Store:Shown()
	return self.db.shown
end

function Store:Show(index)
	if self:Get(index) then
		self.db.shown = index
	end
end

-- Puts the item ({ guid, link }) into `slot` of the set; the same item in
-- another slot of that set leaves it (a ring moved to the other finger).
function Store:SetItem(index, slot, item)
	local set = self:Get(index)
	if not set then
		return
	end
	for other, held in pairs(set.items) do
		if held.guid == item.guid then
			set.items[other] = nil
		end
	end
	set.items[slot] = { guid = item.guid, link = item.link }
end

function Store:ClearItem(index, slot)
	local set = self:Get(index)
	if set then
		set.items[slot] = nil
	end
end

-- Replaces all items of the set (e.g. with what is worn).
function Store:ReplaceItems(index, items)
	local set = self:Get(index)
	if not set then
		return
	end
	set.items = {}
	for slot, item in pairs(items) do
		set.items[slot] = { guid = item.guid, link = item.link }
	end
end

-- Whether the set at `index` holds the item with `guid`.
function Store:Holds(index, guid)
	local set = self:Get(index)
	if not set or not guid then
		return false
	end
	for _, item in pairs(set.items) do
		if item.guid == guid then
			return true
		end
	end
	return false
end

-- The indexes of the sets holding the item with `guid`, in tab order.
function Store:SetsOf(guid)
	local list = {}
	for index in ipairs(self.db.sets) do
		if self:Holds(index, guid) then
			list[#list + 1] = index
		end
	end
	return list
end

-- "Heal, Tank": the names of the sets holding the item, or nil.
function Store:Names(guid)
	local names = {}
	for _, index in ipairs(self:SetsOf(guid)) do
		names[#names + 1] = self.db.sets[index].name
	end
	return #names > 0 and table.concat(names, ", ") or nil
end

-- The first letter of a name, also when it is a multi-byte UTF-8 one ("Ä").
function Store.Initial(name)
	return (name:match("^[%z\1-\127\194-\244][\128-\191]*") or ""):upper()
end

-- "HT": the initials of the sets holding the item, for the marker on its
-- bag slot, or nil.
function Store:Marker(guid)
	local letters = {}
	for _, index in ipairs(self:SetsOf(guid)) do
		letters[#letters + 1] = Store.Initial(self.db.sets[index].name)
	end
	return #letters > 0 and table.concat(letters) or nil
end

-- Bank ------------------------------------------------------------------------

-- What the bank held at the last visit: `guids` replaces it (a table of
-- guid -> true), since the bank can only be read while it is open.
function Store:SetBank(guids)
	self.db.bank = guids
end

function Store:InBank(guid)
	return self.db.bank[guid] == true
end
