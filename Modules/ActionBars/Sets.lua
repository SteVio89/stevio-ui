local _, ns = ...

-- Action sets: named snapshots of the action slots of every bar and page
-- (stance and form pages included, the game's own pages 11-12 not, see
-- Sets.IsSetSlot). Keybindings belong to the buttons, not to
-- the slots, so swapping what sits in the slots keeps every key working as before.
-- This file is the game-independent part: snapshot format, comparison and the
-- list of slot changes a switch needs. SetSwitcher.lua does the rest.

local Sets = {}
ns.ActionSets = Sets

-- 15 pages of 12 slots in Blizzard's numbering: 1-120 are pages 1-10 (the
-- main bar's pages, the side and bottom bars, the stance and form pages
-- 7-10), 121-144 pages 11-12 and 145-180 MultiBar5-7
-- (MULTIBAR_5/6/7_ACTIONBAR_PAGE 13-15).
Sets.MAX_SLOT = 180
-- Pages 11-12 are filled by the game for vehicles, possess and override bars,
-- not by the player: sets neither save nor switch them.
Sets.GAME_FIRST_SLOT, Sets.GAME_LAST_SLOT = 121, 144

-- Whether `slot` belongs to a set: 1-120 and 145-180.
function Sets.IsSetSlot(slot)
	return slot >= 1 and slot <= Sets.MAX_SLOT and (slot < Sets.GAME_FIRST_SLOT or slot > Sets.GAME_LAST_SLOT)
end

-- `slots` ({ [slot] = entry }) without the slots that don't belong to a set
-- (sets saved before kept pages 11-12 too).
function Sets.OnlySetSlots(slots)
	for slot in pairs(slots) do
		if type(slot) ~= "number" or not Sets.IsSetSlot(slot) then
			slots[slot] = nil
		end
	end
	return slots
end

-- An entry is { type = "spell" | "item" | "macro" | ..., id = number|string, name = string? }.
-- Macros are kept by name as well: their index shifts when macros are added or removed.
function Sets.Same(a, b)
	if a == nil or b == nil then
		return a == b
	end
	if a.type ~= b.type then
		return false
	end
	if a.type == "macro" and a.name and b.name then
		return a.name == b.name
	end
	return a.id == b.id
end

-- The first action slot of each Edit Mode bar but the main bar, which pages
-- through several. Every bar has 12 slots.
Sets.BAR_FIRST_SLOT = {
	Bar2 = 61, -- bottom left
	Bar3 = 49, -- bottom right
	Bar4 = 25, -- right
	Bar5 = 37, -- right 2
	Bar6 = 145,
	Bar7 = 157,
	Bar8 = 169,
}

-- The slots of the named bars as a set ({ [slot] = true }); unknown names are skipped.
function Sets.BarSlots(bars)
	local slots = {}
	for _, bar in ipairs(bars or {}) do
		local first = Sets.BAR_FIRST_SLOT[bar]
		if first then
			for slot = first, first + 11 do
				slots[slot] = true
			end
		end
	end
	return slots
end

-- The slots whose content differs between `current` and `wanted`, ascending.
-- A slot missing from `wanted` is to be emptied. Slots in `keep` (a set as
-- returned by Sets.BarSlots) and slots that don't belong to a set are left as
-- they are.
function Sets.Changes(current, wanted, keep)
	keep = keep or {}
	local changes = {}
	for slot = 1, Sets.MAX_SLOT do
		if Sets.IsSetSlot(slot) and not keep[slot] and not Sets.Same(current[slot], wanted[slot]) then
			changes[#changes + 1] = { slot = slot, action = wanted[slot] }
		end
	end
	return changes
end

-- Index of the set after `current`, wrapping around.
function Sets.Next(current, count)
	if count < 1 then
		return nil
	end
	return (current or 0) % count + 1
end

-- Index of the set before `current`, wrapping around; the last one without a current.
function Sets.Previous(current, count)
	if count < 1 then
		return nil
	end
	return ((current or 1) - 2) % count + 1
end

-- Index of a set given by number or (case-insensitive) name, nil if unknown.
function Sets.Find(names, query)
	local number = tonumber(query)
	if number and names[number] then
		return number
	end
	query = tostring(query or ""):lower()
	for index, name in ipairs(names) do
		if name:lower() == query then
			return index
		end
	end
	return nil
end

-- Index of the set named exactly `name` (as stored), nil if it is not in the list.
function Sets.IndexOf(names, name)
	for index, other in ipairs(names) do
		if other == name then
			return index
		end
	end
	return nil
end

-- The saved state ({ current = name, sets = { [name] = slots }, missing = { [slot] = entry } })
-- -------------------------------------------------------------------------------------------

-- Sets used to be stored by their position in the list of names, so removing
-- or reordering names gave a set's actions to another name. This moves such
-- entries to the name at that position once. An entry whose position has no
-- name any more is kept as "#<position>" instead of being dropped.
function Sets.Migrate(state, names)
	if type(state.current) == "number" then
		state.current = names[state.current] or ("#" .. state.current)
	end
	local numbered = {}
	for key in pairs(state.sets) do
		if type(key) == "number" then
			numbered[#numbered + 1] = key
		end
	end
	table.sort(numbered)
	for _, key in ipairs(numbered) do
		local name = names[key] or ("#" .. key)
		if state.sets[name] == nil then
			state.sets[name] = state.sets[key]
		end
		state.sets[key] = nil
	end
end

-- Fills in and migrates the saved state. On first use the bars as they are
-- become the first set. Returns the active set's name when it is no longer in
-- `names`: it stays active under that name (the bars still hold it), so the
-- next switch saves it there instead of over another set.
function Sets.Load(state, names)
	state.sets = state.sets or {}
	state.missing = Sets.OnlySetSlots(state.missing or {})
	Sets.Migrate(state, names)
	if state.current == nil then
		state.current = names[1]
		state.missing = {}
		return nil
	end
	if not Sets.IndexOf(names, state.current) then
		return state.current
	end
	return nil
end

-- Stores `slots` (what the bars hold now) as the active set, plus what it
-- could not place and still has no other action for. Slots that don't belong
-- to a set are dropped.
function Sets.Save(state, slots)
	for slot, entry in pairs(state.missing) do
		if slots[slot] == nil then
			slots[slot] = entry
		end
	end
	state.sets[state.current] = Sets.OnlySetSlots(slots)
	state.missing = {}
end
