local _, ns = ...

ns.config.damageMeter = {
	-- Places Blizzard's damage and healing meter (turned on by
	-- damageMeterEnabled in the profile) below the chat, above the loot ticker.
	enabled = true,

	-- Hides the meter while the chat is hidden, and shows it with the chat.
	hideWithChat = true,

	-- Everything below is written into the Edit Mode layout, within Blizzard's
	-- limits (EditModeSettingDisplayInfo.lua); changes there are overwritten
	-- at the next login.

	-- As wide as the chat above it (at most 600, Blizzard's limit), so the
	-- left column lines up; `width` applies when off (200-600).
	matchChatWidth = true,
	width = 390,
	-- 120-400.
	height = 210,

	-- Blizzard's look of the bars: "Default" (gold frame art), "Thin" (the
	-- name above a slim bar) or "Bordered".
	style = "Thin",
	-- Height of one bar with its name (15-40) and the space between two (2-10).
	barHeight = 20,
	padding = 3,
	-- Size of the names and numbers in percent (50-150, steps of 10).
	textSize = 90,
	-- Opacity (0-1) of Blizzard's own background behind the bars. Off: the
	-- chat's panel sits behind each meter window instead.
	backgroundAlpha = 0,
}
