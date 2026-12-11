local ns = StevioUI

ns.config.layout = {
	-- Writes the character layout "stevio-ui" into Edit Mode at every login
	-- and after a talent-group switch, and makes it the active layout. The
	-- code always wins: changes made to it in Edit Mode are overwritten at
	-- the next write. The player's own layouts are never changed; a backup
	-- of them is saved before the first write (StevioUILayoutBackup).
	enabled = true,

	-- Every Edit Mode element's place and settings. Empty until the player's
	-- own layout is imported (/sui layout dump, docs/layout-design.md):
	-- while it is empty, nothing is written.
	--   system, systemIndex: Blizzard's Enum.EditModeSystem and its index
	--     (nil for systems that have only one).
	--   point, relativePoint, x, y: the anchor on UIParent.
	--   settings: [Enum.EditMode...Setting] = the value as Edit Mode saves it
	--     (see Blizzard_EditMode/Shared/EditModeSettingDisplayInfo.lua).
	systems = {},
}
