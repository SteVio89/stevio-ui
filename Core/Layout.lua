local _, ns = ...

-- All positions are UI units relative to UIParent. At uiScale 0.8 on a 1964px
-- high screen the UI is ~960 units high, so one unit is roughly two pixels.
-- Everything hangs off the action bar block so the cluster moves as one.
--
-- The numbers below are the positions for the shipped icon sizes. Where a
-- position depends on a size the options panel can change (action bar and
-- aura icons), ns.LayoutPosition works it out again from the config when it
-- is applied; a position saved in the options panel is kept as it is.

-- The shipped action bar and aura sizes the numbers below are made for
-- (Modules/ActionBars/Config.lua, Modules/Auras/Config.lua; a test keeps
-- them in step).
local SHIPPED_BARS = { iconSize = 80, iconPadding = 2 }
local SHIPPED_AURAS = { buffs = { iconSize = 80, iconsPerRow = 16 }, debuffs = { iconSize = 100, iconsPerRow = 8 } }

-- Blizzard's action button is 45 square at 100 % and Edit Mode keeps at
-- least 2 between buttons (ActionBarMixin minButtonPadding).
local ACTION_BUTTON_SIZE = 45
local MIN_BUTTON_PADDING = 2
local BAR_BUTTONS = 12
-- The main bar's bottom edge; the stance and pet bars sit below it.
local MAIN_BAR_Y = 38

-- One bar button plus padding, and the width of a bar of 12, for the
-- action bar options `actionBars` (iconSize in %, iconPadding).
function ns.ActionBarMetrics(actionBars)
	local button = ACTION_BUTTON_SIZE * actionBars.iconSize / 100
	local padding = math.max(MIN_BUTTON_PADDING, actionBars.iconPadding)
	return button + padding, BAR_BUTTONS * button + (BAR_BUTTONS - 1) * padding
end

-- Blizzard's horizontal aura frames (BuffFrame.lua: AuraFrameMixin:UpdateSize)
-- reserve a cell of 30 x 40 (icon and duration text below it) plus the
-- padding for every possible aura (32 buffs, 16 debuffs), scaled by the icon
-- size, whether shown or not. The padding is written into Edit Mode with
-- the sizes (Modules/Auras), so this stays true.
ns.AURA_PADDING = 5
local AURA_CELL_HEIGHT = 40
-- The buff frame keeps the room of its collapse button (15 wide, scaled
-- like the icons) right of the icons even while it is hidden.
local COLLAPSE_BUTTON_WIDTH = 15
ns.BUFF_MAX = 32
ns.DEBUFF_MAX = 16

-- The height of an aura frame of up to `maxAuras` with `options`
-- (iconSize in %, iconsPerRow): its rows of cells with their padding.
function ns.AuraFrameHeight(options, maxAuras, padding)
	local rows = math.ceil(maxAuras / math.max(1, options.iconsPerRow))
	return rows * (AURA_CELL_HEIGHT + padding) * options.iconSize / 100
end

local sideGap = 16
-- The two vertical bars keep clear of the tracker's toggle badge on the
-- right screen edge (3 wide, style.badge.width in Core/Config.lua) plus a gap.
local rightBarsEdge = 3 + 2
-- The right edge of the buff and debuff icons.
local aurasRight = -12
local aurasTop = -10
-- The tracker's header starts a little lower than the bars beside it.
local trackerDrop = 8

-- Everything that follows from the action bar sizes.
local function BarBlock(actionBars)
	local step, width = ns.ActionBarMetrics(actionBars)
	return {
		step = step,
		width = width,
		-- The top edge of the third bar row.
		top = MAIN_BAR_Y + 3 * step,
		-- From the screen edge to the left of the two right edge bars, plus
		-- the gap before what sits left of them.
		rightBarsWidth = rightBarsEdge + 2 * step + 4,
	}
end

-- The top right stack from the aura sizes: the buffs' x (their icons right
-- aligned with the debuffs'), and the debuffs' and the right edge bars' y
-- below the rows above them (`buffsY`, `debuffsY`: where those are placed).
local function BuffsX(auras)
	return aurasRight + COLLAPSE_BUTTON_WIDTH * auras.buffs.iconSize / 100
end

local function DebuffsY(auras, buffsY)
	return buffsY - ns.AuraFrameHeight(auras.buffs, ns.BUFF_MAX, ns.AURA_PADDING)
end

-- Blizzard's external defensives (a third aura frame, one row of up to five)
-- below the debuffs; it only takes room while the game shows it (what hangs
-- below follows the option live, see ns.OnRightBarsTopChanged).
ns.EXTERNAL_DEFENSIVES_MAX = 5

local function ExternalDefensivesHeight(auras, shown)
	if not shown then
		return 0
	end
	local options = { iconSize = auras.debuffs.iconSize, iconsPerRow = ns.EXTERNAL_DEFENSIVES_MAX }
	return ns.AuraFrameHeight(options, ns.EXTERNAL_DEFENSIVES_MAX, ns.AURA_PADDING)
end

local function RightBarsTop(auras, debuffsY, externalsShown)
	return debuffsY
		- ns.AuraFrameHeight(auras.debuffs, ns.DEBUFF_MAX, ns.AURA_PADDING)
		- ExternalDefensivesHeight(auras, externalsShown)
end

local block = BarBlock(SHIPPED_BARS)
local debuffsY = DebuffsY(SHIPPED_AURAS, aurasTop)
local rightBarsTop = RightBarsTop(SHIPPED_AURAS, debuffsY, false)

ns.layout = {

	-- The action bars that are styled and placed: `bar` names Blizzard's
	-- Edit Mode bar ("MainBar", "Bar2" to "Bar8"), the rest is its position;
	-- `vertical` makes it one column instead of one row.
	actionBars = {
		{ bar = "MainBar", point = "BOTTOM", x = 0, y = MAIN_BAR_Y },
		{ bar = "Bar2", point = "BOTTOM", x = 0, y = MAIN_BAR_Y + block.step }, -- bottom left
		{ bar = "Bar3", point = "BOTTOM", x = 0, y = MAIN_BAR_Y + 2 * block.step }, -- bottom right
		-- Two columns on the right screen edge for emotes and consumables,
		-- hanging from below the debuffs so they end above the minimap (which
		-- grows with the screen width); the same in every action set.
		{ bar = "Bar4", point = "TOPRIGHT", x = -rightBarsEdge, y = rightBarsTop, vertical = true },
		{
			bar = "Bar5",
			point = "TOPRIGHT",
			x = -(rightBarsEdge + block.step),
			y = rightBarsTop,
			vertical = true,
		},
	},
	-- Left of the main bar, the same height as one bar row.
	actionSets = { point = "BOTTOMRIGHT", relativePoint = "BOTTOM", x = -(block.width / 2 + 4), y = MAIN_BAR_Y },
	-- Below the main bar, centred on their middle so they stay centred however
	-- many buttons they show. Both share the row: few classes have stances and
	-- a pet bar at once (they overlap then).
	stanceBar = { point = "BOTTOM", x = 0, y = 6 },
	petBar = { point = "BOTTOM", x = 0, y = 6 },

	player = { point = "TOPRIGHT", relativePoint = "BOTTOM", x = -(block.width / 2 + sideGap), y = block.top },
	target = { point = "TOPLEFT", relativePoint = "BOTTOM", x = block.width / 2 + sideGap, y = block.top },
	-- Above the target's name line (which ends at about barBlockTop + 17),
	-- right of the group grid, running towards the minimap. x counts from the
	-- grid's right edge (see ns.LayoutPosition).
	targetAuras = { point = "BOTTOMLEFT", relativePoint = "BOTTOM", x = 4, y = block.top + 20 },
	-- The target's buffs, one icon row (18 high, 2 apart) above its own
	-- debuffs, rows growing upwards. x counts from the grid's right edge too.
	targetBuffs = { point = "BOTTOMLEFT", relativePoint = "BOTTOM", x = 4, y = block.top + 40 },
	-- Above the player's name line, left of the group grid: its cast bar
	-- (10 high, 6 below it) ends where the player's name line ends. Overlaps
	-- the loot ticker, which is click-through. x counts from the grid's left edge.
	focus = { point = "BOTTOMRIGHT", relativePoint = "BOTTOM", x = -4, y = block.top + 36 },

	group = { point = "BOTTOM", x = 0, y = block.top + 24 },

	minimap = { point = "BOTTOMRIGHT", x = -12, y = 44 },
	-- Relative to the minimap: the always shown mark toolbar sits on its top
	-- edge, right aligned (the tooltip's default position goes above both).
	-- Where it would cover the target's auras (narrow screens, high UI
	-- scale), it moves up above them (Modules/Minimap/Geometry.lua).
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
	-- right edge bars and the tracker, so nothing covers the auras. The rows
	-- are as high as Blizzard makes them (ns.AuraFrameHeight), and the buffs
	-- sit further right by their collapse button's room, so both end at the
	-- same edge.
	buffs = { point = "TOPRIGHT", x = BuffsX(SHIPPED_AURAS), y = aurasTop },
	debuffs = { point = "TOPRIGHT", x = aurasRight, y = debuffsY },

	-- Left of the two vertical bars on the right edge, so it doesn't cover them.
	tracker = { point = "TOPRIGHT", x = -block.rightBarsWidth, y = rightBarsTop - trackerDrop },
	trackerBadge = { point = "RIGHT", x = 0, y = 0 },

	-- Top left, as close to the top edge as the buffs on the right (Blizzard's
	-- chat tabs, which this once left room for, are hidden).
	chat = { point = "TOPLEFT", x = 12, y = -10 },
	chatBadge = { point = "LEFT", x = 0, y = 0 },
}

local EXTERNAL_DEFENSIVES_CVAR = "externalDefensivesEnabled"

-- Whether Blizzard shows its external defensives frame (a client option).
function ns.ExternalDefensivesShown()
	return ExternalDefensivesFrame ~= nil and C_CVar.GetCVarBool(EXTERNAL_DEFENSIVES_CVAR) == true
end

local rightBarsTopCallbacks = {}

-- Runs `fn()` whenever ns.RightBarsTop() may have moved after login (the
-- external defensives option turned on or off; Blizzard shows or hides the
-- frame at once), out of combat; the Edit Mode layout is updated afterwards.
function ns.OnRightBarsTopChanged(fn)
	rightBarsTopCallbacks[#rightBarsTopCallbacks + 1] = fn
end

local function RightBarsTopChanged()
	for _, fn in ipairs(rightBarsTopCallbacks) do
		ns.SafeCall(fn)
	end
	ns.UpdateEditModeLayout()
end

if ns.RegisterEvent then
	ns.RegisterEvent("CVAR_UPDATE", function(_, name)
		-- Compared without case: the payload's spelling is unverified.
		if name and name:lower() == EXTERNAL_DEFENSIVES_CVAR:lower() then
			ns.RunAfterCombat(RightBarsTopChanged)
		end
	end)
end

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

-- The sizes the positions follow, from the config (the shipped ones while a
-- module's config isn't there, as in some tests).
local function Sizes()
	local config = ns.config or {}
	return config.actionBars or SHIPPED_BARS, config.auras or SHIPPED_AURAS
end

-- Whether `value` is what the code ships for it (`default`); a value saved in
-- the options panel differs and is kept. Without the saved overrides loaded
-- (tests) every value counts as shipped.
local function Shipped(value, default)
	return default == nil or value == default
end

local function Defaults(name)
	local defaults = ns.overrideDefaults and ns.overrideDefaults.layout
	return defaults and defaults[name]
end

-- A copy of `layout` with the fields of `derived` that it still has at their
-- shipped value (`defaults`, nil: all) replaced.
local function Derive(layout, defaults, derived)
	local placed = {}
	for key, value in pairs(layout) do
		placed[key] = value
	end
	for key, value in pairs(derived) do
		if Shipped(layout[key], defaults and defaults[key]) then
			placed[key] = value
		end
	end
	return placed
end

-- Whether ns.layout[name][field] is still the shipped value, so it may follow
-- what it depends on (the mark toolbar moving up above the target's auras).
function ns.IsLayoutShipped(name, field)
	local defaults = Defaults(name)
	return Shipped(ns.layout[name][field], defaults and defaults[field])
end

local Resolve

-- The fields that follow the sizes, by position name.
local derive = {
	player = function(bars)
		return { x = -(bars.width / 2 + sideGap), y = bars.top }
	end,
	target = function(bars)
		return { x = bars.width / 2 + sideGap, y = bars.top }
	end,
	actionSets = function(bars)
		return { x = -(bars.width / 2 + 4) }
	end,
	targetAuras = function(bars)
		return { y = bars.top + 20 }
	end,
	-- One row of the target's own debuffs (config.units.targetAuras) above them.
	targetBuffs = function()
		local units = ns.config and ns.config.units
		local debuffs = units and units.targetAuras or { size = 18, spacing = 2 }
		return { y = Resolve("targetAuras").y + debuffs.size + debuffs.spacing }
	end,
	focus = function(bars)
		return { y = bars.top + 36 }
	end,
	group = function(bars)
		return { y = bars.top + 24 }
	end,
	buffs = function(_, auras)
		return { x = BuffsX(auras) }
	end,
	debuffs = function(_, auras)
		return { y = DebuffsY(auras, Resolve("buffs").y) }
	end,
	tracker = function(bars)
		return { x = -bars.rightBarsWidth, y = ns.RightBarsTop() - trackerDrop }
	end,
}

-- The top edge of the right edge bars: below the debuffs where they are
-- placed (and the external defensives, while shown).
function ns.RightBarsTop()
	local _, auras = Sizes()
	return RightBarsTop(auras, Resolve("debuffs").y, ns.ExternalDefensivesShown())
end

-- Where Blizzard's external defensives go: right below the debuffs.
function ns.ExternalDefensivesPosition()
	local _, auras = Sizes()
	local debuffs = Resolve("debuffs")
	return {
		point = "TOPRIGHT",
		x = debuffs.x,
		y = RightBarsTop(auras, debuffs.y, false),
	}
end

Resolve = function(name)
	local layout = ns.layout[name]
	local fields = derive[name]
	if not fields then
		return layout
	end
	local actionBars, auras = Sizes()
	return Derive(layout, Defaults(name), fields(BarBlock(actionBars), auras))
end

-- The fields of the action bar entries that follow the sizes, by bar name.
local deriveBar = {
	Bar2 = function(bars)
		return { y = MAIN_BAR_Y + bars.step }
	end,
	Bar3 = function(bars)
		return { y = MAIN_BAR_Y + 2 * bars.step }
	end,
	Bar4 = function()
		return { y = ns.RightBarsTop() }
	end,
	Bar5 = function(bars)
		return { x = -(rightBarsEdge + bars.step), y = ns.RightBarsTop() }
	end,
}

-- The shipped entry for `bar` in the action bar list (nil: not shipped).
local function ShippedBar(bar)
	local defaults = Defaults("actionBars")
	if not defaults then
		return nil
	end
	for _, entry in ipairs(defaults) do
		if entry.bar == bar then
			return entry
		end
	end
	-- A bar added in the options panel has no shipped position to follow.
	return false
end

-- The position an entry of ns.layout.actionBars stands for, worked out when
-- it is applied, like ns.LayoutPosition.
function ns.ActionBarPosition(layout)
	local fields = deriveBar[layout.bar]
	local defaults = ShippedBar(layout.bar)
	if not fields or defaults == false then
		return layout
	end
	local actionBars = Sizes()
	return Derive(layout, defaults, fields(BarBlock(actionBars)))
end

-- The position ns.layout[name] stands for, worked out when it is applied
-- (the group and size configs aren't loaded yet when this file runs).
function ns.LayoutPosition(name)
	local layout = Resolve(name)
	local side = besideGroup[name]
	if not side then
		return layout
	end
	return ns.BesideGroup(layout, side, ns.GetGroupHalfWidth())
end
