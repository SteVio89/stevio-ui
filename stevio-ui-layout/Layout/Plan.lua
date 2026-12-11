local ns = StevioUI

-- Where the centre column, the frames beside it and the action bar block go
-- (#122), from what Layout.lua measured in the game. No game API here, so it
-- can be tested outside the game. All places in UI units on UIParent.
--
-- Every element is anchored to the screen, never to another element: one
-- that hangs on an element without a size yet at login ends up 1x1 (#118).
-- Elements that change size grow away from the column: the resource display
-- (class power) grows up from the spine, the column's elements are centred
-- (a wider Cooldown Manager bar grows to both sides), party and raid grow
-- to the left and down, the buff bars down.

local Plan = {}
ns.LayoutPlan = Plan

-- Edit Mode's sizes and ranges (Blizzard_EditMode/Shared/EditModeSettingDisplayInfo.lua,
-- Blizzard_PersonalResourceDisplay, CastingBarFrame.xml).
local RESOURCE_WIDTH = 200 -- the resource display at 100 % size and width
local SWING_MIN_WIDTH, SWING_MAX_WIDTH, SWING_WIDTH_STEP = 213, 852, 10
local SWING_MIN_HEIGHT, SWING_MAX_HEIGHT = 15, 60
local CAST_WIDTH = 208
local CAST_HEIGHT = 11 + 12 -- the bar and the spell name under it
local BUTTON = 45 -- an action button at 100 %

local function Round(value, step)
	step = step or 1
	return math.floor(value / step + 0.5) * step
end

local function Clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- The resource display's size and width settings that come closest to
-- `width`; of equally close ones the size nearest `column.resourceScale`.
-- Its bars keep `column.resourceBarHeight` on screen as far as they can.
function Plan.Resource(width, column)
	local best
	for size = 70, 150, 10 do
		for barWidth = 50, 150, 10 do
			local candidate = {
				size = size,
				barWidth = barWidth,
				width = RESOURCE_WIDTH * size * barWidth / 10000,
				preference = math.abs(size / 100 - column.resourceScale),
			}
			candidate.miss = math.abs(candidate.width - width)
			if
				not best
				or candidate.miss < best.miss - 0.5
				or (candidate.miss <= best.miss + 0.5 and candidate.preference < best.preference)
			then
				best = candidate
			end
		end
	end
	local barHeight = Clamp(Round(column.resourceBarHeight * 100 / best.size), 10, 30)
	return {
		width = best.width,
		settings = {
			[4] = barHeight - 10, -- health bar height
			[5] = barHeight - 10, -- power bar height
			[9] = (best.size - 70) / 10, -- size
			[12] = (best.barWidth - 50) / 10, -- bar width
		},
	}
end

-- The swing timers as a thin line of `column.swingHeight`, as close to
-- `width` as Edit Mode's width setting goes.
function Plan.Swing(width, column)
	local scale = column.swingScale
	local extra = Clamp(Round(width / scale - SWING_MIN_WIDTH, SWING_WIDTH_STEP), 0, SWING_MAX_WIDTH - SWING_MIN_WIDTH)
	local height = Clamp(Round(column.swingHeight / scale), SWING_MIN_HEIGHT, SWING_MAX_HEIGHT)
	return {
		width = (SWING_MIN_WIDTH + extra) * scale,
		height = height * scale,
		settings = {
			[0] = Round((scale * 100 - 50) / 10), -- scale
			[3] = extra, -- width
			[4] = height - SWING_MIN_HEIGHT, -- height
		},
	}
end

-- The cast bar's size setting nearest `width` (it only goes from 100 to 150 %).
function Plan.Cast(width)
	local size = Clamp(Round(width / CAST_WIDTH * 100, 10), 100, 150)
	return {
		width = CAST_WIDTH * size / 100,
		height = CAST_HEIGHT * size / 100,
		settings = { [0] = (size - 100) / 10 },
	}
end

local function Key(system, systemIndex)
	return system .. "/" .. tostring(systemIndex)
end

local function Settings(config, system, systemIndex)
	for _, entry in ipairs(config.systems) do
		if entry.system == system and entry.systemIndex == systemIndex then
			return entry.settings or {}
		end
	end
	return {}
end

-- An action bar row's height: its icon size setting (50 to 200 % in steps of 10).
local function BarHeight(config, systemIndex)
	local iconSize = Settings(config, 0, systemIndex)[3] or 5
	return BUTTON * (50 + iconSize * 10) / 100
end

-- The planned places and settings: a list of entries shaped like
-- config.systems' (Plan.Merge puts them together). `m` is what Layout.lua
-- measured:
--   screen = { width, height }
--   essential, utility, buffIcons = { shown, width, height }
--   swing = { [1] = shown, [2] = shown, [3] = shown } (main hand, off hand, ranged)
--   bars = { [systemIndex] = shown } for bars 2 to 8
--   stance, pet = { shown, height }
--   player, target = { width, height }
function Plan.Build(m, config)
	local column, barsConfig = config.column, config.bars
	local entries = {}
	local function Put(system, systemIndex, point, relativePoint, x, y, settings)
		entries[#entries + 1] = {
			system = system,
			systemIndex = systemIndex,
			point = point,
			relativePoint = relativePoint,
			x = Round(x),
			y = Round(y),
			settings = settings,
		}
	end

	-- The action bar block, from the bottom up.
	local y = barsConfig.bottom
	Put(0, 1, "BOTTOM", "BOTTOM", 0, y)
	y = y + BarHeight(config, 1) + barsConfig.gap
	local stance, pet = m.stance.shown, m.pet.shown
	if stance and pet then
		Put(0, 11, "BOTTOMRIGHT", "BOTTOM", -barsConfig.gap / 2, y)
		Put(0, 12, "BOTTOMLEFT", "BOTTOM", barsConfig.gap / 2, y)
	else
		Put(0, 11, "BOTTOM", "BOTTOM", 0, y)
		Put(0, 12, "BOTTOM", "BOTTOM", 0, y)
	end
	if stance or pet then
		y = y + math.max(stance and m.stance.height or 0, pet and m.pet.height or 0) + barsConfig.gap
	end
	for systemIndex = 2, 8 do
		-- Bars switched off in the game's settings stay hidden; they wait
		-- where the next shown bar would go.
		Put(0, systemIndex, "BOTTOM", "BOTTOM", 0, y)
		if m.bars[systemIndex] then
			y = y + BarHeight(config, systemIndex) + barsConfig.gap
		end
	end
	local barsTop = y - barsConfig.gap

	-- The column's sizes. Its width follows the Essential cooldowns.
	local width = m.essential.shown and m.essential.width or column.fallbackWidth
	local resource = Plan.Resource(width, column)
	local swing = Plan.Swing(width, column)
	local cast = Plan.Cast(width)

	-- Below the spine, top to bottom; hidden elements take no room.
	local below = {}
	for systemIndex = 1, 3 do
		if m.swing[systemIndex] then
			below[#below + 1] =
				{ system = 29, systemIndex = systemIndex, height = swing.height, settings = swing.settings }
		end
	end
	if m.essential.shown then
		below[#below + 1] = { system = 20, systemIndex = 1, height = m.essential.height }
	end
	if m.utility.shown then
		below[#below + 1] = { system = 20, systemIndex = 2, height = m.utility.height }
	end
	below[#below + 1] = { system = 1, height = cast.height, settings = cast.settings }
	if m.buffIcons.shown then
		below[#below + 1] = { system = 20, systemIndex = 3, height = m.buffIcons.height }
	end
	local columnHeight = 0
	for _, element in ipairs(below) do
		columnHeight = columnHeight + column.gap + element.height
	end

	local spine = Round(math.max(m.screen.height * column.spine, barsTop + column.aboveBars + columnHeight))

	Put(21, nil, "BOTTOM", "BOTTOM", 0, spine, resource.settings)
	local top = spine
	local placed = {}
	for _, element in ipairs(below) do
		top = top - column.gap
		Put(element.system, element.systemIndex, "TOP", "BOTTOM", 0, top, element.settings)
		placed[Key(element.system, element.systemIndex)] = true
		top = top - element.height
	end
	-- Hidden ones still need a place and their settings: where they would go
	-- (a swing timer shows when a weapon is put on; the next write moves it).
	for systemIndex = 1, 3 do
		if not placed[Key(29, systemIndex)] then
			Put(29, systemIndex, "TOP", "BOTTOM", 0, spine - column.gap, swing.settings)
		end
	end
	for systemIndex = 1, 3 do
		if not placed[Key(20, systemIndex)] then
			Put(20, systemIndex, "TOP", "BOTTOM", 0, top - column.gap)
		end
	end
	Put(17, nil, "BOTTOM", "BOTTOM", 0, spine + column.mirrorAbove)

	-- Beside the column, mirrored: as far out as its widest element.
	local half = math.max(
		width,
		resource.width,
		m.swing[1] and swing.width or 0,
		cast.width,
		m.utility.shown and m.utility.width or 0,
		m.buffIcons.shown and m.buffIcons.width or 0
	) / 2
	local inner = half + column.side
	Put(3, 1, "TOPRIGHT", "BOTTOM", -inner, spine)
	Put(3, 2, "TOPLEFT", "BOTTOM", inner, spine)
	Put(20, 4, "TOPLEFT", "BOTTOM", inner, spine - m.target.height - column.gap)

	-- Left of the player frame (its portrait): party and raid, the external
	-- defensives above them, the vehicle exit button above the portrait.
	local playerLeft = -inner - m.player.width
	local groupRight = playerLeft - column.side
	Put(3, 4, "TOPRIGHT", "BOTTOM", groupRight, spine)
	Put(3, 5, "TOPRIGHT", "BOTTOM", groupRight, spine)
	Put(6, 3, "BOTTOMRIGHT", "BOTTOM", groupRight, spine + column.gap)
	Put(9, nil, "BOTTOMLEFT", "BOTTOM", playerLeft, spine + column.gap)

	return entries
end

-- config.systems with the planned entries laid over them: a planned place
-- replaces the configured one, planned settings replace single settings.
function Plan.Merge(systems, planned)
	local byKey, merged = {}, {}
	for _, entry in ipairs(systems) do
		local copy = {}
		for field, value in pairs(entry) do
			copy[field] = value
		end
		copy.settings = {}
		for setting, value in pairs(entry.settings or {}) do
			copy.settings[setting] = value
		end
		merged[#merged + 1] = copy
		byKey[Key(entry.system, entry.systemIndex)] = copy
	end
	for _, entry in ipairs(planned) do
		local target = byKey[Key(entry.system, entry.systemIndex)]
		if not target then
			target = { system = entry.system, systemIndex = entry.systemIndex, settings = {} }
			merged[#merged + 1] = target
			byKey[Key(entry.system, entry.systemIndex)] = target
		end
		target.point, target.relativePoint = entry.point, entry.relativePoint
		target.x, target.y = entry.x, entry.y
		target.default = nil
		for setting, value in pairs(entry.settings or {}) do
			target.settings[setting] = value
		end
	end
	return merged
end
