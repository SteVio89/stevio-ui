local _, ns = ...

ns.config.units = {
	enabled = true,

	-- Order matters: later frames anchor to earlier ones. `healthTextSize` is
	-- the font size of the "12.3k · 87%" health text inside the health bar.
	frames = {
		{
			unit = "player",
			width = 200,
			healthHeight = 20,
			powerHeight = 6,
			showName = true,
			showCombat = true,
			healthTextSize = 11,
		},
		{ unit = "target", width = 200, healthHeight = 20, powerHeight = 6, showName = true, healthTextSize = 11 },
		{
			unit = "pet",
			width = 120,
			healthHeight = 10,
			powerHeight = 4,
			anchorTo = "player",
			align = "RIGHT",
			gap = 18,
			healthTextSize = 8,
		},
		{
			unit = "targettarget",
			width = 120,
			healthHeight = 10,
			powerHeight = 0,
			anchorTo = "target",
			align = "LEFT",
			gap = 8,
			healthTextSize = 8,
		},
		{ unit = "focus", width = 120, healthHeight = 10, powerHeight = 0, showName = true, healthTextSize = 8 },
	},

	combatIconSize = 16,

	-- Target of target has no unit events of its own, so it's polled (and
	-- updated at once when the target or its target changes).
	pollInterval = 0.2,

	-- Spell name on the left, remaining seconds on the right; the bar is in
	-- the theme's accent unless the cast can't be interrupted.
	castBar = {
		height = 14,
		fontSize = 10,
		gap = 6,
		notInterruptibleColor = { 0.6, 0.6, 0.6 },
		-- The focus frame's own, smaller cast bar.
		focusHeight = 10,
		focusFontSize = 8,
	},

	-- Own debuffs (DoTs) on the target, in a row above the target's name,
	-- starting right of the group grid (see Layout.lua).
	targetAuras = {
		filter = "HARMFUL|PLAYER",
		max = 8,
		size = 18,
		spacing = 2,
	},

	-- All buffs on the target (players and NPCs alike), in rows of `iconsPerRow`
	-- above the own debuffs, growing upwards.
	targetBuffs = {
		filter = "HELPFUL",
		max = 16,
		iconsPerRow = 8,
		size = 18,
		spacing = 2,
	},

	classPower = {
		height = 5,
		gap = 4,
		spacing = 2,
		max = 5,
	},
}
