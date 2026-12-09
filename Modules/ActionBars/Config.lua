local _, ns = ...

ns.config.actionBars = {
	enabled = true,

	-- Which bars are styled and where they go is ns.layout.actionBars (Core/Layout.lua).
	-- Written into the Edit Mode layout; the positions in Layout.lua around
	-- the bars (unit frames, group grid, set button) follow these sizes.
	iconSize = 80,
	iconPadding = 2,

	iconCrop = 0.08,
	highlightAlpha = 0.2,
	pushedAlpha = 0.35,
	-- Checked buttons (active stance) use the theme's accent.

	-- Action sets switched with the button left of the bars, /sui bars or a key
	-- (out of combat only). Every set has the same slots and keybindings, only
	-- the actions in them differ. Fewer than two names hide the button.
	sets = { "Leveling", "Healing" },
	setButtonWidth = 64,
	setButtonHeight = 36,
	-- Bars whose actions are the same in every set (emotes, consumables):
	-- switching sets leaves them alone. Edit Mode names, "Bar2" to "Bar8".
	sharedBars = { "Bar4", "Bar5" },

	-- Edit Mode percentage for the micro menu (70-200); bags are matched to it.
	menubarSize = 75,
}
