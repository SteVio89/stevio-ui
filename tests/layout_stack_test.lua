-- Run with: lua tests/layout_stack_test.lua  (from the repo root)
-- Positions that follow the action bar and aura sizes (Core/Layout.lua): at
-- the shipped sizes they are the numbers in the layout, other sizes move what
-- depends on them, and positions saved in the options panel stay.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in pairs(value) do
		copy[key] = Copy(inner)
	end
	return copy
end

local function Near(a, b)
	return math.abs(a - b) < 1e-9
end

-- A fresh layout with the shipped config; `saved` changes it like the
-- options panel does after the defaults were taken.
local function Load(saved)
	local ns = { config = {} }
	loadAddonFile("Core/Layout.lua", ns)
	loadAddonFile("Modules/ActionBars/Config.lua", ns)
	loadAddonFile("Modules/Auras/Config.lua", ns)
	ns.overrideDefaults = Copy({ config = ns.config, layout = ns.layout })
	if saved then
		saved(ns)
	end
	return ns
end

local function Bar(ns, name)
	for _, entry in ipairs(ns.layout.actionBars) do
		if entry.bar == name then
			return ns.ActionBarPosition(entry)
		end
	end
end

-- Blizzard's frame heights: rows of (40 + 5) * icon size.
do
	local ns = Load()
	check(ns.AuraFrameHeight({ iconSize = 80, iconsPerRow = 16 }, 32, 5) == 72, "two buff rows at 80 %")
	check(ns.AuraFrameHeight({ iconSize = 100, iconsPerRow = 8 }, 16, 5) == 90, "two debuff rows at 100 %")
	check(ns.AuraFrameHeight({ iconSize = 80, iconsPerRow = 8 }, 32, 5) == 144, "four buff rows")
	check(ns.AuraFrameHeight({ iconSize = 100, iconsPerRow = 0 }, 2, 5) == 90, "at least one icon per row")
	local step, width = ns.ActionBarMetrics({ iconSize = 80, iconPadding = 2 })
	check(step == 38 and width == 454, "bar step and width at 80 %")
	step = ns.ActionBarMetrics({ iconSize = 80, iconPadding = 0 })
	check(step == 38, "Edit Mode pads at least 2")
	print("heights ok")
end

-- The shipped sizes give the numbers in the layout.
do
	local ns = Load()
	-- Beside-the-grid positions count from the grid's edge; 0 keeps them as listed.
	ns.GetGroupHalfWidth = function()
		return 0
	end
	for _, name in ipairs({
		"player",
		"target",
		"actionSets",
		"targetAuras",
		"targetBuffs",
		"focus",
		"group",
		"buffs",
		"debuffs",
		"tracker",
	}) do
		local placed, layout = ns.LayoutPosition(name), ns.layout[name]
		check(placed.x == layout.x and placed.y == layout.y, name .. " at the shipped sizes")
	end
	for _, entry in ipairs(ns.layout.actionBars) do
		local placed = ns.ActionBarPosition(entry)
		check(placed.x == entry.x and placed.y == entry.y, entry.bar .. " at the shipped sizes")
	end
	-- Today's bottom cluster, unchanged.
	check(ns.layout.player.x == -243 and ns.layout.player.y == 152, "player as before")
	check(Bar(ns, "Bar3").y == 114, "third bar row as before")
	check(ns.layout.tracker.x == -85, "tracker beside the bars as before")
	print("shipped ok")
end

-- The top right stack: nothing overlaps, and the icons end at one edge.
local function CheckStack(ns, label)
	local auras = ns.config.auras
	local buffs, debuffs = ns.LayoutPosition("buffs"), ns.LayoutPosition("debuffs")
	local buffsBottom = buffs.y - ns.AuraFrameHeight(auras.buffs, 32, 5)
	local debuffsBottom = debuffs.y - ns.AuraFrameHeight(auras.debuffs, 16, 5)
	check(buffsBottom >= debuffs.y, label .. ": debuffs below the buffs")
	for _, name in ipairs({ "Bar4", "Bar5" }) do
		check(Bar(ns, name).y <= debuffsBottom, label .. ": " .. name .. " below the debuffs")
	end
	check(ns.LayoutPosition("tracker").y <= debuffsBottom, label .. ": tracker below the debuffs")
	check(
		Near(buffs.x - 15 * auras.buffs.iconSize / 100, debuffs.x),
		label .. ": buff icons end where the debuff icons end"
	)
end

do
	local ns = Load()
	CheckStack(ns, "shipped")
	check(ns.layout.debuffs.y == -82 and ns.layout.buffs.x == 0, "shipped stack")
	check(Bar(ns, "Bar4").y == -172 and ns.layout.tracker.y == -180, "bars and tracker below the debuffs")

	ns = Load(function(n)
		n.config.auras.buffs.iconsPerRow = 8
	end)
	CheckStack(ns, "four buff rows")
	check(ns.LayoutPosition("debuffs").y == -154, "debuffs below four buff rows")

	ns = Load(function(n)
		n.config.auras.buffs.iconSize = 120
		n.config.auras.debuffs.iconSize = 150
		n.config.auras.debuffs.iconsPerRow = 4
	end)
	CheckStack(ns, "bigger icons")

	ns = Load(function(n)
		n.config.auras.debuffs.iconSize = 50
	end)
	CheckStack(ns, "smaller debuffs")
	check(Bar(ns, "Bar4").y > -172, "the bars move up with smaller debuffs")
	print("stack ok")
end

-- External defensives go below the debuffs and only take room when shown.
do
	local ns = Load()
	local externals = ns.ExternalDefensivesPosition()
	check(externals.y == -172 and externals.x == -12 and externals.point == "TOPRIGHT", "externals below the debuffs")
	_G.ExternalDefensivesFrame = {}
	_G.C_CVar = {
		GetCVarBool = function(name)
			return name == "externalDefensivesEnabled"
		end,
	}
	check(ns.RightBarsTop() == -172 - 45, "bars below the shown externals")
	check(ns.LayoutPosition("tracker").y == -172 - 45 - 8, "tracker below the shown externals")
	_G.ExternalDefensivesFrame, _G.C_CVar = nil, nil
	print("external defensives ok")
end

-- Turning the external defensives on or off later moves the right edge bars
-- and the tracker at once (out of combat), as Blizzard shows the frame at once.
do
	local handlers, combat, updates, placed = {}, fake.Combat(), 0, {}
	local ns = {
		config = {},
		RegisterEvent = function(event, handler)
			handlers[event] = handler
		end,
		RunAfterCombat = combat.RunAfterCombat,
		SafeCall = function(fn, ...)
			return pcall(fn, ...)
		end,
		UpdateEditModeLayout = function()
			updates = updates + 1
		end,
	}
	loadAddonFile("Core/Layout.lua", ns)
	loadAddonFile("Modules/ActionBars/Config.lua", ns)
	loadAddonFile("Modules/Auras/Config.lua", ns)
	ns.overrideDefaults = Copy({ config = ns.config, layout = ns.layout })
	ns.OnRightBarsTopChanged(function()
		placed = { bar4 = Bar(ns, "Bar4").y, bar5 = Bar(ns, "Bar5").y, tracker = ns.LayoutPosition("tracker").y }
	end)
	local enabled = false
	_G.ExternalDefensivesFrame = {}
	_G.C_CVar = {
		GetCVarBool = function(name)
			return name == "externalDefensivesEnabled" and enabled
		end,
	}

	handlers.CVAR_UPDATE("CVAR_UPDATE", "someOtherCVar", "1")
	check(updates == 0 and placed.bar4 == nil, "other CVars change nothing")

	enabled = true
	combat.active = true
	handlers.CVAR_UPDATE("CVAR_UPDATE", "externalDefensivesEnabled", "1")
	check(updates == 0 and placed.bar4 == nil, "waits for the end of combat")
	combat.End()
	check(placed.bar4 == -172 - 45 and placed.bar5 == -172 - 45, "bars below the shown externals")
	check(placed.tracker == -172 - 45 - 8, "tracker below the shown externals")
	check(updates == 1, "Edit Mode layout updated")

	enabled = false
	handlers.CVAR_UPDATE("CVAR_UPDATE", "EXTERNALDEFENSIVESENABLED", "0")
	check(placed.bar4 == -172 and placed.bar5 == -172 and placed.tracker == -180, "back up without them")
	check(updates == 2, "updated again")
	_G.ExternalDefensivesFrame, _G.C_CVar = nil, nil
	print("external defensives toggle ok")
end

-- The action bar sizes move the bottom cluster and the right edge bars.
do
	local ns = Load(function(n)
		n.config.actionBars.iconSize = 100
	end)
	local step, width = 47, 12 * 45 + 11 * 2
	check(Bar(ns, "Bar2").y == 38 + step and Bar(ns, "Bar3").y == 38 + 2 * step, "bar rows a step apart")
	check(ns.LayoutPosition("player").x == -(width / 2 + 16), "player beside the wider bars")
	check(ns.LayoutPosition("target").x == width / 2 + 16, "target beside the wider bars")
	check(ns.LayoutPosition("player").y == 38 + 3 * step, "unit frames above the third row")
	check(ns.LayoutPosition("actionSets").x == -(width / 2 + 4), "set button left of the bars")
	check(ns.LayoutPosition("group").y == 38 + 3 * step + 24, "grid above the bars")
	check(Bar(ns, "Bar5").x == -(5 + step), "second edge column a step left")
	check(ns.LayoutPosition("tracker").x == -(5 + 2 * step + 4), "tracker left of both columns")
	print("bar sizes ok")
end

-- The target's buffs stay one debuff row above the own debuffs.
do
	local function NoGrid(n)
		n.GetGroupHalfWidth = function()
			return 0
		end
	end
	local ns = Load(function(n)
		NoGrid(n)
		loadAddonFile("Modules/Units/Config.lua", n)
		n.config.units.targetAuras.size = 24
	end)
	check(ns.LayoutPosition("targetBuffs").y == ns.layout.targetAuras.y + 26, "buffs above bigger debuffs")
	ns = Load(function(n)
		NoGrid(n)
		n.layout.targetAuras.y = 200
	end)
	check(ns.LayoutPosition("targetBuffs").y == 220, "buffs above moved debuffs")
	print("target auras ok")
end

-- Saved positions win; what hangs below them follows them.
do
	local ns = Load(function(n)
		n.layout.debuffs.y = -100
		n.config.auras.buffs.iconsPerRow = 8
	end)
	check(ns.LayoutPosition("debuffs").y == -100, "saved debuffs position kept")
	check(Bar(ns, "Bar4").y == -190, "bars below the saved debuffs")

	ns = Load(function(n)
		n.layout.player.x = -300
		n.config.actionBars.iconSize = 100
	end)
	check(ns.LayoutPosition("player").x == -300, "saved x kept")
	check(ns.LayoutPosition("player").y == 38 + 3 * 47, "unsaved y still follows")

	ns = Load(function(n)
		n.layout.actionBars[4].y = -200
		n.layout.actionBars[6] = { bar = "Bar6", point = "TOP", x = 0, y = -50 }
	end)
	check(Bar(ns, "Bar4").y == -200, "saved bar position kept")
	check(Bar(ns, "Bar6").y == -50, "an added bar stays where it was put")
	check(ns.layout.debuffs.y == -82, "the layout itself unchanged")
	print("saved ok")
end

-- The shipped sizes in Layout.lua are the configs'.
do
	local ns = Load()
	check(ns.config.actionBars.iconSize == 80 and ns.config.actionBars.iconPadding == 2, "bar sizes as shipped")
	local buffs, debuffs = ns.config.auras.buffs, ns.config.auras.debuffs
	check(buffs.iconSize == 80 and buffs.iconsPerRow == 16, "buff sizes as shipped")
	check(debuffs.iconSize == 100 and debuffs.iconsPerRow == 8, "debuff sizes as shipped")
end

-- The Edit Mode settings written for each aura frame.
do
	local Setting =
		{ IconSize = 1, IconPadding = 2, IconLimitBuffFrame = 3, IconLimitDebuffFrame = 4, IconDirection = 5 }
	_G.Enum = {
		EditModeAuraFrameSetting = Setting,
		EditModeAuraFrameSystemIndices = { BuffFrame = 1, DebuffFrame = 2, ExternalDefensivesFrame = 3 },
		EditModeSystem = { AuraFrame = 7 },
		AuraFrameIconDirection = { Left = 0 },
	}
	local ns = Load()
	local systems, module = {}, nil
	function ns.RegisterModule(_, m)
		module = m
		return m
	end
	function ns.EditModeStep(value, minimum, step)
		return (value - minimum) / step
	end
	function ns.SetEditModeSystem(system, index, layout, settings)
		systems[index] = { system = system, layout = layout, settings = settings }
	end
	loadAddonFile("Modules/Auras/Auras.lua", ns)
	module:OnEnable()
	local buffs, debuffs, externals = systems[1], systems[2], systems[3]
	check(buffs.system == 7 and buffs.layout.x == 0 and buffs.layout.y == -10, "buffs placed")
	check(buffs.settings[Setting.IconSize] == 3 and buffs.settings[Setting.IconPadding] == 5, "buff size and padding")
	check(buffs.settings[Setting.IconLimitBuffFrame] == 16, "buffs per row")
	check(debuffs.layout.y == -82 and debuffs.settings[Setting.IconLimitDebuffFrame] == 8, "debuffs placed")
	check(debuffs.settings[Setting.IconSize] == 5, "debuff size")
	check(externals.layout.y == -172 and externals.settings[Setting.IconLimitBuffFrame] == 5, "externals placed")
	check(externals.settings[Setting.IconDirection] == 0, "externals fill from the right")
	_G.Enum = nil
	print("aura settings ok")
end

print("layout stack tests passed")
