local ns = StevioUI

ns.config.lootTicker = {
	enabled = true,

	-- On top of Blizzard's bags bar (where Edit Mode puts it), growing upwards.
	position = { point = "BOTTOMLEFT", relativePoint = "TOPLEFT", x = 0, y = 6 },

	-- Newest loot enters at the bottom and pushes older lines up; once all
	-- rows are taken the oldest line at the top drops out.
	-- 13 rows end below the damage meter, which hangs from below the chat.
	maxRows = 13,
	width = 320,
	iconSize = 20,
	rowGap = 3,
	fontSize = 14,

	-- A line fades in, stays for holdTime seconds, then fades out slowly.
	fadeInTime = 0.2,
	holdTime = 10,
	fadeOutTime = 5,
	-- Rows glide to their new place in this many seconds.
	slideTime = 0.25,

	-- Only the player's own loot; group loot rolls are on the roll cards
	-- (stevio-ui-loot/Rolls). Lowest item quality shown (0 poor, 1 common,
	-- 2 uncommon, 3 rare, 4 epic, 5 legendary).
	minQuality = 0,

	showCurrency = true,
	-- Looted gold, silver and copper, all on one line.
	showMoney = true,
	-- Looting more of something still listed adds to that line instead of
	-- starting a new one.
	mergeRepeats = true,
}
