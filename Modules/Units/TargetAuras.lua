local _, ns = ...

local config = ns.config.units

-- The size is read on every call, as buttons are created when first needed.
local function InitTargetAura(button)
	ns.InitAuraButton(button, config.targetAuras.size, 10)
end

local function InitTargetBuff(button)
	ns.InitAuraButton(button, config.targetBuffs.size, 10)
end

-- How many rows of `iconsPerRow` icons `max` buffs take, and how many may show:
-- without an upward flow direction in Blizzard's layout the rows would wrap
-- down over the debuffs, so the buffs then stay in a single row.
function ns.TargetBuffRows(options, canGrowUp)
	local iconsPerRow = math.max(1, math.min(options.iconsPerRow, options.max))
	if not canGrowUp then
		return 1, iconsPerRow
	end
	return math.ceil(options.max / iconsPerRow), options.max
end

-- Own debuffs on the target: target auras turn secret in combat, so
-- Blizzard's secure container reads and tracks them (see Group/Cell.lua).
local function CreateOwnDebuffs()
	local options = config.targetAuras
	return ns.CreateAuraContainer(UIParent, {
		place = function(container)
			container:SetSize(options.max * (options.size + options.spacing), options.size)
			ns.SetPoint(container, ns.LayoutPosition("targetAuras"))
		end,
		flowAnchor = "TOPLEFT",
		growth = AnchorUtil.FlowDirection.Right,
		key = "own",
		filter = options.filter,
		max = options.max,
		spacing = options.spacing,
		initializeFrame = InitTargetAura,
		unit = "target",
	})
end

-- Every buff on the target, so another player's buffs can be seen too.
local function CreateBuffs()
	local options = config.targetBuffs
	local up = AnchorUtil.FlowDirection.Up
	local rows, max = ns.TargetBuffRows(options, up ~= nil)
	local iconsPerRow = math.min(options.iconsPerRow, max)
	local step = options.size + options.spacing
	return ns.CreateAuraContainer(UIParent, {
		place = function(container)
			container:SetSize(iconsPerRow * step, rows * step - options.spacing)
			ns.SetPoint(container, ns.LayoutPosition("targetBuffs"))
		end,
		flowAnchor = "BOTTOMLEFT",
		growth = AnchorUtil.FlowDirection.Right,
		wrap = up,
		key = "buffs",
		filter = options.filter,
		max = max,
		spacing = options.spacing,
		initializeFrame = InitTargetBuff,
		unit = "target",
	})
end

function ns.CreateTargetAuras()
	local containers = { CreateOwnDebuffs(), CreateBuffs() }
	-- A new target brings a new set of auras; the containers expose
	-- UpdateAllAuras for such outside triggers and are left untouched otherwise.
	-- No other handler of the event reads them, so their order doesn't matter.
	ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
		for _, container in ipairs(containers) do
			container:UpdateAllAuras()
		end
	end)
end
