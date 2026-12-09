local _, ns = ...

-- All positions are UI units relative to UIParent. At uiScale 0.8 on a 1964px
-- high screen the UI is ~960 units high, so one unit is roughly two pixels.
-- Everything hangs off the action bar block so the cluster moves as one.

local barBlockWidth = 454 -- 12 buttons at Edit Mode icon size 80% plus padding
local barBlockTop = 152 -- top edge of the third action bar row
local sideGap = 16
-- One bar button at Edit Mode icon size 80% plus padding.
local buttonStep = 38
-- Below the second debuff row (see buffs and debuffs further down).
local rightBarsTop = -152
-- The two vertical bars keep clear of the tracker's toggle badge on the
-- right screen edge (3 wide, style.badge.width in Core/Config.lua) plus a gap.
local rightBarsEdge = 3 + 2
-- From the screen edge to the left of the two bars, plus the gap before what sits left of them.
local rightBarsWidth = rightBarsEdge + 2 * buttonStep + 4

ns.layout = {

	-- The action bars that are styled and placed: `bar` names Blizzard's
	-- Edit Mode bar ("MainBar", "Bar2" to "Bar8"), the rest is its position;
	-- `vertical` makes it one column instead of one row.
	actionBars = {
		{ bar = "MainBar", point = "BOTTOM", x = 0, y = 38 },
		{ bar = "Bar2", point = "BOTTOM", x = 0, y = 76 }, -- bottom left
		{ bar = "Bar3", point = "BOTTOM", x = 0, y = 114 }, -- bottom right
		-- Two columns on the right screen edge for emotes and consumables,
		-- hanging from below the debuffs so they end above the minimap (which
		-- grows with the screen width); the same in every action set.
		{ bar = "Bar4", point = "TOPRIGHT", x = -rightBarsEdge, y = rightBarsTop, vertical = true },
		{
			bar = "Bar5",
			point = "TOPRIGHT",
			x = -(rightBarsEdge + buttonStep),
			y = rightBarsTop,
			vertical = true,
		},
	},
	-- Left of the main bar, the same height as one bar row.
	actionSets = { point = "BOTTOMRIGHT", relativePoint = "BOTTOM", x = -(barBlockWidth / 2 + 4), y = 38 },
	-- Below the main bar, centred on their middle so they stay centred however
	-- many buttons they show. Both share the row: few classes have stances and
	-- a pet bar at once (they overlap then).
	stanceBar = { point = "BOTTOM", x = 0, y = 6 },
	petBar = { point = "BOTTOM", x = 0, y = 6 },

	player = { point = "TOPRIGHT", relativePoint = "BOTTOM", x = -(barBlockWidth / 2 + sideGap), y = barBlockTop },
	target = { point = "TOPLEFT", relativePoint = "BOTTOM", x = barBlockWidth / 2 + sideGap, y = barBlockTop },
	-- Above the target's name line (which ends at about barBlockTop + 17),
	-- right of the group grid, running towards the minimap. x counts from the
	-- grid's right edge (see ns.LayoutPosition).
	targetAuras = { point = "BOTTOMLEFT", relativePoint = "BOTTOM", x = 4, y = barBlockTop + 20 },
	-- The target's buffs, one icon row (18 high, 2 apart) above its own
	-- debuffs, rows growing upwards. x counts from the grid's right edge too.
	targetBuffs = { point = "BOTTOMLEFT", relativePoint = "BOTTOM", x = 4, y = barBlockTop + 40 },
	-- Above the player's name line, left of the group grid: its cast bar
	-- (10 high, 6 below it) ends where the player's name line ends. Overlaps
	-- the loot ticker, which is click-through. x counts from the grid's left edge.
	focus = { point = "BOTTOMRIGHT", relativePoint = "BOTTOM", x = -4, y = barBlockTop + 36 },

	group = { point = "BOTTOM", x = 0, y = barBlockTop + 24 },

	minimap = { point = "BOTTOMRIGHT", x = -12, y = 44 },
	-- Relative to the minimap: the always shown mark toolbar sits on its top
	-- edge, right aligned (the tooltip's default position goes above both).
	marks = { point = "BOTTOMRIGHT", relativePoint = "TOPRIGHT", x = 0, y = 4 },
	menubar = { point = "BOTTOMRIGHT", x = -12, y = 8 },
	bags = { point = "BOTTOMLEFT", x = 12, y = 8 },
	-- Above the bags, growing upwards until just below the damage meter.
	lootTicker = { point = "BOTTOMLEFT", x = 12, y = 52 },
	-- Blizzard's damage meter, hanging from below the chat (300 high at
	-- y -10) and the toasts under it (4 + 63), above the loot ticker. y is for
	-- that chat size; the meter moves along with a taller or shorter chat
	-- (Modules/DamageMeter).
	damageMeter = { point = "TOPLEFT", x = 12, y = -384 },

	-- Top right, stacked: two rows of buffs, two rows of debuffs, then the
	-- tracker, so the tracker no longer covers the auras when shown. The row
	-- heights follow the icon sizes in Modules/Auras/Config.lua (a row at 100%
	-- is about 36 units, icon plus duration text).
	buffs = { point = "TOPRIGHT", x = -12, y = -10 },
	debuffs = { point = "TOPRIGHT", x = -12, y = -76 },

	-- Left of the two vertical bars on the right edge, so it doesn't cover them.
	tracker = { point = "TOPRIGHT", x = -rightBarsWidth, y = -160 },
	trackerBadge = { point = "RIGHT", x = 0, y = 0 },

	-- Top left, as close to the top edge as the buffs on the right (Blizzard's
	-- chat tabs, which this once left room for, are hidden).
	chat = { point = "TOPLEFT", x = 12, y = -10 },
	chatBadge = { point = "LEFT", x = 0, y = 0 },
}

-- Positions beside the group grid, by side (1 right, -1 left): their x counts
-- from the grid's edge, so they follow its width (cell size and spacing, which
-- the options panel may change) instead of a copy of it.
local besideGroup = { targetAuras = 1, targetBuffs = 1, focus = -1 }

-- `layout` placed beside a grid `halfWidth` wide on `side`: a copy with x
-- moved from the grid's edge to the screen's center line.
function ns.BesideGroup(layout, side, halfWidth)
	local placed = {}
	for key, value in pairs(layout) do
		placed[key] = value
	end
	placed.x = side * halfWidth + (layout.x or 0)
	return placed
end

-- The position ns.layout[name] stands for, worked out when it is applied
-- (the group config isn't loaded yet when this file runs).
function ns.LayoutPosition(name)
	local layout = ns.layout[name]
	local side = besideGroup[name]
	if not side then
		return layout
	end
	return ns.BesideGroup(layout, side, ns.GetGroupHalfWidth())
end
