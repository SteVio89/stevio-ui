local ns = StevioUI

ns.config.marks = {
	enabled = true,

	-- Relative to the minimap's cluster (where Edit Mode puts it): the mark
	-- toolbar sits on its top edge, right aligned.
	position = { point = "BOTTOMRIGHT", relativePoint = "TOPRIGHT", x = 0, y = 4 },
	-- Below the map instead where there is no room above it (a map at the
	-- top of the screen, as in Blizzard's default layout).
	positionBelow = { point = "TOPRIGHT", relativePoint = "BOTTOMRIGHT", x = 0, y = -4 },

	buttonSize = 24,
	buttonGap = 2,
	-- Space between the bar's panel and the symbols.
	padding = 6,
	-- Symbols that can't be used right now (no target, or one that can't be
	-- marked) are dimmed to this alpha; the others are muted until hovered,
	-- except the symbol the target carries, which gets an accent edge.
	unusableAlpha = 0.35,
}
