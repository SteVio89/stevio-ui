local _, ns = ...

-- The addon's keys, bound for the session only (Core/Keys.lua); "" for none.
ns.config.keys = {
	-- Shows and hides the chat, and the damage meter with it.
	chat = ",",
	-- Switches between the minimap, the zone map and neither.
	map = ".",
	-- Shows and hides the objective tracker.
	tracker = "-",
}

ns.config.style = {
	texture = "Interface\\Buttons\\WHITE8X8",
	font = STANDARD_TEXT_FONT,
	fontSize = 11,
	fontFlags = "OUTLINE",
	-- Text gets a drop shadow instead of an outline; text on bright bars
	-- (health) keeps the outline and adds a thin shadow.
	textShadow = true,

	borderColor = { 0, 0, 0, 1 },

	-- Violet tinted black, muted dark violet accent. Modules read their colors
	-- from here; Core/Theme.lua sets style.backgroundColor to the panel color.
	palette = {
		panel = { 0.070, 0.043, 0.102, 0.86 },
		cell = { 0.043, 0.027, 0.059, 1 },
		edgeTop = { 0.77, 0.63, 1, 0.12 },
		edgeInner = { 0.77, 0.63, 1, 0.04 },
		shadow = { 0, 0, 0, 0.45 },
		textStrong = { 0.96, 0.94, 0.98 },
		text = { 0.93, 0.91, 0.95 },
		textMuted = { 0.56, 0.53, 0.63 },
		textFaint = { 0.44, 0.41, 0.50 },
		accent = { 0.52, 0.33, 0.79 },
		track = { 0.11, 0.08, 0.14, 1 },
		selected = { 0.52, 0.33, 0.79, 0.18 },
		pill = { 0.52, 0.33, 0.79, 0.30 },
		pillText = { 0.89, 0.84, 0.96 },
		xpFrom = { 0.29, 0.15, 0.50 },
		xpTo = { 0.52, 0.33, 0.79 },
		warning = { 0.95, 0.64, 0.30 },
		danger = { 0.90, 0.38, 0.42 },
	},

	-- Edge badges that toggle hidden-by-default elements (the chat).
	-- Segments that light up (new whispers) glow in their color away from the edge.
	badge = {
		width = 3,
		height = 48,
		hiddenColor = { 1, 1, 1, 0.18 },
		shownColor = { 1, 1, 1, 0.45 },
		glowWidth = 8,
	},
}
