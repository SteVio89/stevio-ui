local _, ns = ...

-- The eight raid symbols, kept free of WoW API calls so they can be tested
-- outside the game. `index` is the raid target index (1 star ... 8 skull,
-- SetRaidTarget).

local Symbols = {}
ns.MarkSymbols = Symbols

-- Toolbar order: skull first, the usual kill order, like Blizzard's menu.
-- The names come from the client (RAID_TARGET_<index>), in its language.
Symbols.LIST = {
	{ index = 8 },
	{ index = 7 },
	{ index = 6 },
	{ index = 5 },
	{ index = 4 },
	{ index = 3 },
	{ index = 2 },
	{ index = 1 },
}

function Symbols.Texture(index)
	return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index
end

-- The secure action attributes of a toolbar button (symbol nil: the clear
-- button): a click runs Blizzard's "raidtarget" action on the target.
function Symbols.Attributes(symbol)
	return {
		-- Act on the mouse release. The template otherwise follows the
		-- ActionButtonUseKeyDown setting (on by default) and then ignores the
		-- release, the only click these buttons register for.
		useOnKeyDown = false,
		unit = "target",
		type1 = "raidtarget",
		action1 = symbol and "toggle" or "clear",
		marker1 = symbol and symbol.index,
	}
end
