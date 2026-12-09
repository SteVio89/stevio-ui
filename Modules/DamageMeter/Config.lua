local _, ns = ...

ns.config.damageMeter = {
	-- Places Blizzard's damage and healing meter (turned on by
	-- damageMeterEnabled in the profile) below the chat, above the loot ticker.
	enabled = true,

	-- Hides the meter while the chat is hidden, and shows it with the chat.
	hideWithChat = true,

	-- Written into the Edit Mode layout (Blizzard limits: width 200-600, height 120-400).
	width = 390,
	height = 210,
}
