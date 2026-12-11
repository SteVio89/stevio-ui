local ns = StevioUI

-- The parts of an Edit Mode layout the layout part works with: finding its
-- own layout, building it from a base layout and the config, and telling
-- whether it changed. Only CopyTable and Enum come from the game, so it can
-- be tested outside it.

local Systems = {}
ns.LayoutSystems = Systems

function Systems.Find(layoutInfo, system, systemIndex)
	for _, systemInfo in ipairs(layoutInfo.systems) do
		if systemInfo.system == system and systemInfo.systemIndex == systemIndex then
			return systemInfo
		end
	end
end

-- The character layout called `name` among `customLayouts` (the saved
-- layouts, without Blizzard's presets): its index and the layout.
function Systems.FindOwn(customLayouts, name)
	for index, layoutInfo in ipairs(customLayouts) do
		if layoutInfo.layoutName == name and layoutInfo.layoutType == Enum.EditModeLayoutType.Character then
			return index, layoutInfo
		end
	end
end

function Systems.Count(customLayouts, layoutType)
	local count = 0
	for _, layoutInfo in ipairs(customLayouts) do
		if layoutInfo.layoutType == layoutType then
			count = count + 1
		end
	end
	return count
end

-- Where a new character layout goes among `customLayouts`: after the last
-- character layout, or else after the last account layout (as Blizzard's
-- MakeNewLayout), so the other layouts keep their indices.
function Systems.NewCharacterIndex(customLayouts)
	local index = 1
	for customIndex, layoutInfo in ipairs(customLayouts) do
		local layoutType = layoutInfo.layoutType
		if layoutType == Enum.EditModeLayoutType.Character or layoutType == Enum.EditModeLayoutType.Account then
			index = customIndex + 1
		end
	end
	return index
end

-- The layout called `name` built from `base` (a preset, so it carries every
-- system and setting the client knows) with the places and settings of
-- `entries` (ns.config.layout.systems with Plan.lua's places laid over
-- them). Built anew at every write, so nothing changed in Edit Mode
-- survives: the code always wins. Also returns the entries whose system the
-- base doesn't have.
function Systems.Build(base, name, entries)
	local layoutInfo = CopyTable(base)
	layoutInfo.layoutName = name
	layoutInfo.layoutType = Enum.EditModeLayoutType.Character
	local missing = {}
	for _, entry in ipairs(entries) do
		local systemInfo = Systems.Find(layoutInfo, entry.system, entry.systemIndex)
		if systemInfo then
			-- `default`: Blizzard's place stays (the preset's anchor and flag),
			-- e.g. frames Blizzard stacks itself, like the pet frame under the
			-- player frame.
			if not entry.default then
				systemInfo.anchorInfo = {
					point = entry.point,
					relativeTo = "UIParent",
					relativePoint = entry.relativePoint or entry.point,
					offsetX = entry.x or 0,
					offsetY = entry.y or 0,
				}
				systemInfo.anchorInfo2 = nil
				systemInfo.isInDefaultPosition = false
			end
			-- Only settings the system carries: Blizzard rejects or misreads
			-- a layout with unknown ones.
			for _, settingInfo in ipairs(systemInfo.settings) do
				local value = entry.settings and entry.settings[settingInfo.setting]
				if value ~= nil then
					settingInfo.value = value
				end
			end
		else
			missing[#missing + 1] = entry
		end
	end
	return layoutInfo, missing
end

-- The client keeps offsets as floats: 413.3 may come back as 413.2999.
local TOLERANCE = 0.01

local function Equal(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < TOLERANCE
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		if not Equal(value, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Whether the saved layout `saved` already holds what `built` (Systems.Build)
-- holds: every system's place and settings. Then writing would change
-- nothing. Compared system by system, as the client may list them in
-- another order or add fields of its own.
function Systems.Same(saved, built)
	if saved.layoutName ~= built.layoutName or saved.layoutType ~= built.layoutType then
		return false
	end
	if #saved.systems ~= #built.systems then
		return false
	end
	for _, systemInfo in ipairs(built.systems) do
		local savedInfo = Systems.Find(saved, systemInfo.system, systemInfo.systemIndex)
		if
			not savedInfo
			or not Equal(savedInfo.anchorInfo, systemInfo.anchorInfo)
			or not Equal(savedInfo.anchorInfo2, systemInfo.anchorInfo2)
			or savedInfo.isInDefaultPosition ~= systemInfo.isInDefaultPosition
		then
			return false
		end
		local savedValues = {}
		for _, settingInfo in ipairs(savedInfo.settings) do
			savedValues[settingInfo.setting] = settingInfo.value
		end
		for _, settingInfo in ipairs(systemInfo.settings) do
			if not Equal(savedValues[settingInfo.setting], settingInfo.value) then
				return false
			end
		end
	end
	return true
end
