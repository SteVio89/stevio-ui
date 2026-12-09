local _, ns = ...

local config = ns.config.units

-- The stack count's font size on the target's aura icons.
local COUNT_SIZE = 10

-- How the target's buffs are laid out from `options` (config.units.targetBuffs):
-- icons per row, the rows `max` buffs take, and the line size for Blizzard's
-- flow layout that wraps after exactly that many icons. Its lines count the
-- spacing after each icon, so a whole step per icon leaves room for the last
-- one without the next fitting.
function ns.TargetBuffLayout(options)
	local iconsPerRow = math.max(1, math.min(options.iconsPerRow, options.max))
	local step = options.size + options.spacing
	return iconsPerRow, math.ceil(options.max / iconsPerRow), iconsPerRow * step
end

-- Own debuffs on the target: target auras turn secret in combat, so
-- Blizzard's secure container reads and tracks them (see Group/Cell.lua).
-- Hovering an icon shows Blizzard's aura tooltip, which its secure button
-- fills itself, also while the aura is secret.
local function CreateOwnDebuffs()
	local options = config.targetAuras
	return ns.CreateAuraContainer(UIParent, {
		place = function(container)
			-- Blizzard sizes the container to its icons after each layout pass;
			-- this is only its size while empty.
			container:SetSize(options.max * (options.size + options.spacing), options.size)
			ns.SetPoint(container, ns.LayoutPosition("targetAuras"))
		end,
		flowAnchor = "TOPLEFT",
		growth = AnchorUtil.FlowDirection.Right,
		key = "own",
		filter = options.filter,
		max = options.max,
		spacing = options.spacing,
		initializeFrame = ns.AuraButtonInitializer(options.size, COUNT_SIZE, nil, true),
		unit = "target",
	})
end

-- Every buff on the target, so another player's buffs can be seen too, in
-- rows growing upwards.
local function CreateBuffs()
	local options = config.targetBuffs
	local iconsPerRow, rows, lineSize = ns.TargetBuffLayout(options)
	local step = options.size + options.spacing
	return ns.CreateAuraContainer(UIParent, {
		place = function(container)
			-- Only the size while empty, as for the debuffs; the line size
			-- below is what wraps the rows.
			container:SetSize(iconsPerRow * step, rows * step - options.spacing)
			ns.SetPoint(container, ns.LayoutPosition("targetBuffs"))
		end,
		flowAnchor = "BOTTOMLEFT",
		growth = AnchorUtil.FlowDirection.Right,
		wrap = AnchorUtil.FlowDirection.Up,
		maxLineSize = lineSize,
		key = "buffs",
		filter = options.filter,
		max = options.max,
		spacing = options.spacing,
		initializeFrame = ns.AuraButtonInitializer(options.size, COUNT_SIZE, nil, true),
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
