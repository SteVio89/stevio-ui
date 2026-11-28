local _, ns = ...

ns.config.news = {
	enabled = true,

	-- The band below the notch, scrolling from right to left. It only shows
	-- while there is news, and gives way to everything else there: it hides
	-- while the notch island is open or loot roll cards show.
	width = 420,
	height = 18,
	fontSize = 12,
	-- Gap below the notch.
	notchGap = 6,
	-- Scroll speed in UI units per second.
	speed = 40,
	-- Between two items.
	separator = "+++",

	-- Sources, each with the seconds its items stay in the band; time hidden
	-- behind the island or the roll cards doesn't count.
	auctionSold = true,
	auctionSoldDuration = 60,

	-- Test mode (/sui news test): a made-up sale every this many seconds,
	-- through the same path as a real one.
	testInterval = 10,
}
