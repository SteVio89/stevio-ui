local ns = StevioUI

ns.config.layout = {
	-- Writes the character layout below into Edit Mode at every login and
	-- whenever the things it is measured from change (talent group, Cooldown
	-- Manager profile, weapons, shown action bars, screen size), and makes it
	-- the active layout. The code always wins: changes made to it in Edit Mode
	-- are overwritten at the next write. The player's own layouts are never
	-- changed; a backup of them is saved before the first write
	-- (StevioUILayoutBackup). /sui layout dump stays read-only.
	enabled = true,
	name = "stevio-ui",

	-- The centre column (#122): everything you act on, centred on the
	-- screen's middle, top to bottom: resource display, swing timers,
	-- Essential and Utility cooldowns, cast bar, tracked buff icons. Player
	-- and target frame sit beside it, mirrored; the buff bars under the
	-- target frame, the external defensives under the player frame. All in
	-- UI units. Party and raid have their own place (systems below).
	column = {
		-- The resource display's bottom edge, as a share of the screen height
		-- (lower third). The column hangs below it, the resource display (and
		-- its class power) grows up from it.
		spine = 1 / 3,
		-- Between the elements of the column.
		gap = 4,
		-- Between the column and the unit frames.
		side = 12,
		-- The column's bottom stays this far above the action bars (the
		-- spine moves up when more bars are shown).
		aboveBars = 12,
		-- The breath/fatigue bars sit this far above the spine, above the
		-- resource display.
		mirrorAbove = 80,
		-- Width the column is matched to when the Cooldown Manager is off.
		fallbackWidth = 240,
		-- The resource display is as wide as the Essential cooldowns. Its
		-- width comes from a size and a width setting; of the pairs that match
		-- equally well the one with the size closest to this wins.
		resourceScale = 0.7,
		-- Height of its health and power bars on screen (bars are at least 10
		-- units high before the size setting scales them).
		resourceBarHeight = 7,
		-- The swing timers as a thin line, as wide as the Essential cooldowns.
		swingScale = 0.5,
		swingHeight = 8,
		-- The external defensives' top right corner, from the player frame's
		-- bottom right corner: under the player frame and its pet frame
		-- (placed so in Edit Mode, 2026-12-12).
		defensivesX = -22.5,
		defensivesY = -22,
	},

	-- All action bars in one block at the bottom centre: bar 1 at the bottom,
	-- then stance and pet bar side by side, then the other shown bars. Bars 2
	-- to 8 only out of combat (Edit Mode offers no such setting for bar 1,
	-- stance and pet bar).
	bars = {
		bottom = 4,
		gap = 4,
	},

	-- Every Edit Mode element's settings, and the place of those the column
	-- and the action bar block don't place (Plan.lua places the others).
	-- Started from the player's layout "Test" (/sui layout dump, 2026-12-11);
	-- elements that were chained to another element are anchored to the
	-- screen where they were, so nothing waits for another element's size.
	--   system, systemIndex: Blizzard's Enum.EditModeSystem and its index.
	--   point, relativePoint, x, y: the anchor on UIParent (UI units).
	--   default: left in Blizzard's default position (only the settings).
	--   settings: [Enum.EditMode...Setting] = the value as Edit Mode saves it
	--     (see Blizzard_EditMode/Shared/EditModeSettingDisplayInfo.lua).
	systems = {
		-- Action bars: horizontal, one row each. Visible setting 2 = only out of combat.
		{
			system = 0,
			systemIndex = 1,
			settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [6] = 1, [8] = 0, [9] = 1 },
		},
		{ system = 0, systemIndex = 2, settings = { [0] = 0, [1] = 1, [2] = 8, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 3, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 4, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 5, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 6, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 7, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 8, settings = { [0] = 0, [1] = 1, [2] = 12, [3] = 5, [4] = 2, [5] = 2, [9] = 1 } },
		{ system = 0, systemIndex = 11, settings = { [0] = 0, [1] = 1, [3] = 3, [4] = 10 } }, -- stance bar
		{ system = 0, systemIndex = 12, settings = { [0] = 0, [1] = 1, [3] = 5, [4] = 2, [9] = 0 } }, -- pet bar
		{
			system = 0,
			systemIndex = 13,
			point = "CENTER",
			relativePoint = "CENTER",
			x = -807,
			y = 20,
			settings = { [0] = 0, [1] = 1, [3] = 5, [4] = 2 },
		}, -- possess bar
		{ system = 1, settings = { [1] = 0, [2] = 0 } }, -- cast bar, not locked to the player frame
		{
			system = 2,
			point = "LEFT",
			relativePoint = "LEFT",
			x = 1565.8,
			y = -392.9,
			settings = { [0] = 0, [1] = 0, [2] = 5, [3] = 5 },
		}, -- minimap
		{ system = 3, systemIndex = 1, settings = { [1] = 0, [16] = 0 } }, -- player
		{ system = 3, systemIndex = 2, settings = { [2] = 1, [16] = 0 } }, -- target
		{
			system = 3,
			systemIndex = 3,
			point = "TOP",
			relativePoint = "CENTER",
			x = 353.5,
			y = 10.5,
			settings = { [2] = 0, [3] = 0, [16] = 0 },
		}, -- focus
		-- Party and raid: up left of the screen's middle, anchored to its top
		-- centre by their top left corner (placed so in Edit Mode, 2026-12-12).
		-- Party frames in raid style, stacked vertically.
		{
			system = 3,
			systemIndex = 4,
			point = "TOPLEFT",
			relativePoint = "TOP",
			x = -349,
			y = -398,
			settings = {
				[4] = 1,
				[5] = 0,
				[6] = 0,
				[10] = 72,
				[11] = 36,
				[12] = 0,
				[14] = 0,
				[16] = 0,
				[18] = 0,
				[19] = 3,
				[20] = 100,
				[21] = 7,
				[22] = 3,
			},
		}, -- party
		{
			system = 3,
			systemIndex = 5,
			point = "TOPLEFT",
			relativePoint = "TOP",
			x = -571,
			y = -326,
			settings = {
				[9] = 2,
				[10] = 2,
				[11] = 6,
				[12] = 0,
				[13] = 1,
				[14] = 0,
				[15] = 5,
				[16] = 0,
				[18] = 0,
				[19] = 0,
				[20] = 100,
				[21] = 3,
				[22] = 0,
			},
		}, -- raid
		{
			system = 3,
			systemIndex = 6,
			point = "TOPRIGHT",
			relativePoint = "TOPRIGHT",
			x = -1565.8,
			y = -267.9,
			settings = { [3] = 0, [7] = 1, [16] = 0 },
		}, -- boss
		{
			system = 3,
			systemIndex = 7,
			default = true,
			settings = { [10] = 26, [11] = 8, [12] = 0, [17] = 1, [18] = 0, [19] = 5, [20] = 100, [21] = 5, [22] = 5 },
		}, -- arena
		-- Pet frame: Blizzard's default place hangs it under the player frame.
		{ system = 3, systemIndex = 8, default = true, settings = { [16] = 0 } },
		{
			system = 6,
			systemIndex = 1,
			point = "TOPRIGHT",
			relativePoint = "TOPRIGHT",
			x = -12,
			y = -53.5,
			settings = { [0] = 0, [1] = 0, [2] = 0, [3] = 32, [5] = 2, [6] = 5 },
		}, -- buffs
		{
			system = 6,
			systemIndex = 2,
			point = "TOPRIGHT",
			relativePoint = "TOPRIGHT",
			x = -12,
			y = -102.5,
			settings = { [0] = 0, [1] = 0, [2] = 0, [4] = 16, [5] = 5, [6] = 5, [10] = 1 },
		}, -- debuffs
		-- External defensives: one row under the player frame, filling to the left.
		{
			system = 6,
			systemIndex = 3,
			settings = { [0] = 0, [1] = 1, [2] = 0, [3] = 10, [5] = 5, [6] = 5, [8] = 0, [9] = 100 },
		},
		{
			system = 8,
			point = "BOTTOM",
			relativePoint = "BOTTOM",
			x = -674.8,
			y = 974.4,
			settings = { [0] = 4, [1] = 30, [2] = 1, [3] = 70 },
		}, -- chat
		{ system = 10, point = "TOP", relativePoint = "TOP", x = -772, y = -593.5 }, -- loot
		{ system = 11, point = "TOP", relativePoint = "TOP", x = 693, y = -413.5 }, -- tooltip
		{
			system = 12,
			point = "TOPRIGHT",
			relativePoint = "TOPRIGHT",
			x = -12,
			y = -197.1,
			settings = { [0] = 0, [1] = 0, [2] = 0 },
		}, -- quest tracker
		{
			system = 13,
			point = "BOTTOM",
			relativePoint = "BOTTOM",
			x = 772.8,
			y = 2,
			settings = { [0] = 0, [1] = 0, [2] = 6 },
		}, -- micro menu
		{
			system = 14,
			point = "BOTTOM",
			relativePoint = "BOTTOM",
			x = -760.5,
			y = 2,
			settings = { [0] = 0, [1] = 0, [2] = 5 },
		}, -- bags
		{
			system = 15,
			systemIndex = 1,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 319,
			y = 30,
			settings = { [3] = 0 },
		}, -- XP bar
		{
			system = 15,
			systemIndex = 2,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 319,
			y = 9,
			settings = { [3] = 0 },
		}, -- reputation bar
		{
			system = 16,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 1484.2,
			y = 245.1,
			settings = { [0] = 5 },
		}, -- durability
		{ system = 17, settings = { [0] = 0 } }, -- breath/fatigue bars
		{ system = 18, default = true, settings = { [0] = 10 } }, -- vehicle seats
		{ system = 19, default = true, settings = { [0] = 0 } }, -- archaeology
		-- Cooldown Manager: Essential, Utility, buff icons, buff bars.
		{
			system = 20,
			systemIndex = 1,
			settings = { [0] = 0, [1] = 20, [2] = 1, [3] = 5, [4] = 2, [5] = 100, [6] = 0, [8] = 1, [9] = 1, [10] = 1 },
		},
		{
			system = 20,
			systemIndex = 2,
			settings = { [0] = 0, [1] = 20, [2] = 1, [3] = 5, [4] = 2, [5] = 100, [6] = 0, [8] = 1, [9] = 1, [10] = 1 },
		},
		{
			system = 20,
			systemIndex = 3,
			settings = { [0] = 0, [1] = 1, [2] = 1, [3] = 4, [4] = 0, [5] = 100, [6] = 0, [8] = 1, [9] = 1, [10] = 1 },
		},
		{
			system = 20,
			systemIndex = 4,
			settings = {
				[0] = 1,
				[1] = 1,
				[2] = 0,
				[3] = 4,
				[4] = 0,
				[5] = 100,
				[6] = 0,
				[7] = 0,
				[8] = 0,
				[9] = 1,
				[10] = 1,
				[11] = 55,
			},
		},
		-- Resource display (size, width and bar heights: Plan.lua).
		{
			system = 21,
			settings = { [0] = 0, [2] = 0, [3] = 0, [6] = 0, [7] = 50, [8] = 0, [10] = 0, [11] = 0, [13] = 1, [14] = 0 },
		},
		{
			system = 22,
			systemIndex = 1,
			default = true,
			settings = {
				[0] = 1,
				[1] = 1,
				[2] = 0,
				[3] = 5,
				[4] = 5,
				[5] = 0,
				[6] = 50,
				[7] = 1,
				[8] = 2,
				[9] = 1,
				[10] = 0,
				[11] = 0,
				[12] = 50,
				[13] = 2,
			},
		}, -- encounter events
		{ system = 22, systemIndex = 2, default = true, settings = { [3] = 5, [4] = 5, [6] = 50, [7] = 0, [8] = 2 } },
		{ system = 22, systemIndex = 3, default = true, settings = { [3] = 5, [4] = 5, [6] = 50, [7] = 0, [8] = 2 } },
		{ system = 22, systemIndex = 4, default = true, settings = { [3] = 5, [4] = 5, [6] = 50, [7] = 0, [8] = 2 } },
		{
			system = 23,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 0,
			y = 51,
			settings = {
				[0] = 0,
				[1] = 2,
				[2] = 2,
				[3] = 114,
				[4] = 78,
				[5] = 0,
				[6] = 50,
				[8] = 1,
				[9] = 1,
				[10] = 5,
				[11] = 10,
				[12] = 0,
			},
		}, -- damage meter
		{ system = 25, point = "BOTTOM", relativePoint = "BOTTOM", x = -423, y = 194.1 }, -- totem bar
		{
			system = 26,
			systemIndex = 1,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 292,
			y = 49,
			settings = { [0] = 1 },
		}, -- bar 1 end caps
		{
			system = 26,
			systemIndex = 2,
			point = "BOTTOMLEFT",
			relativePoint = "BOTTOMLEFT",
			x = 787,
			y = 49,
			settings = { [0] = 1 },
		},
		{ system = 27, point = "TOP", relativePoint = "TOP", x = 664.5, y = -1062.4, settings = { [0] = 10 } }, -- group finder eye
		{ system = 28, point = "TOP", relativePoint = "TOP", x = 0, y = -526.5, settings = { [0] = 0 } }, -- loss of control
		-- Swing timers (scale, width, height: Plan.lua); no title and time on the thin line.
		{ system = 29, systemIndex = 1, settings = { [1] = 50, [2] = 0, [5] = 0, [6] = 0 } },
		{ system = 29, systemIndex = 2, settings = { [1] = 50, [2] = 0, [5] = 0, [6] = 0 } },
		{ system = 29, systemIndex = 3, settings = { [1] = 50, [2] = 0, [5] = 0, [6] = 0 } },
	},
}
