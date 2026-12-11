local _, ns = ...

-- The positions of stevio-ui's own frames, in UI units relative to UIParent
-- unless noted. Blizzard's frames (minimap, tracker, damage meter, action
-- bars, ...) stay where the player puts them in Edit Mode.

ns.layout = {
	-- Top left, as close to the top edge as Blizzard's buffs on the right.
	chat = { point = "TOPLEFT", x = 12, y = -10 },
	chatBadge = { point = "LEFT", x = 0, y = 0 },

	-- Above the bags, growing upwards.
	lootTicker = { point = "BOTTOMLEFT", x = 12, y = 52 },

	-- Relative to the minimap's cluster (where Edit Mode puts it): the mark
	-- toolbar sits on its top edge, right aligned.
	marks = { point = "BOTTOMRIGHT", relativePoint = "TOPRIGHT", x = 0, y = 4 },
}
