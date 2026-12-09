local _, ns = ...

local Auras = ns.RegisterModule("auras", {})
local config = ns.config.auras

-- Blizzard's buff and debuff frames are kept; only their Edit Mode position,
-- icon size, padding and icons per row are owned here, so they stay compact
-- in the top right corner and the bars and the tracker fit below them
-- (Core/Layout.lua works out the stack from these sizes).

-- The Edit Mode settings of an aura frame: `limitSetting` names its
-- icons-per-row setting. The padding is written too, as the stack's row
-- heights count on it (ns.AuraFrameHeight).
function ns.AuraSettings(options, limitSetting)
	local Setting = Enum.EditModeAuraFrameSetting
	return {
		[Setting.IconSize] = ns.EditModeStep(options.iconSize, 50, 10),
		[Setting.IconPadding] = ns.AURA_PADDING,
		[Setting[limitSetting]] = options.iconsPerRow,
	}
end

function Auras:OnEnable()
	local indices = Enum.EditModeAuraFrameSystemIndices
	ns.SetEditModeSystem(
		Enum.EditModeSystem.AuraFrame,
		indices.BuffFrame,
		ns.LayoutPosition("buffs"),
		ns.AuraSettings(config.buffs, "IconLimitBuffFrame")
	)
	ns.SetEditModeSystem(
		Enum.EditModeSystem.AuraFrame,
		indices.DebuffFrame,
		ns.LayoutPosition("debuffs"),
		ns.AuraSettings(config.debuffs, "IconLimitDebuffFrame")
	)
	-- Blizzard's external defensives (shown with the client option
	-- externalDefensivesEnabled) would sit at the top centre under the notch;
	-- they go below the debuffs instead, at the debuffs' size, in one row
	-- filling from the right like the debuffs (Blizzard's grows to the right).
	if indices.ExternalDefensivesFrame then
		local settings = ns.AuraSettings(
			{ iconSize = config.debuffs.iconSize, iconsPerRow = ns.EXTERNAL_DEFENSIVES_MAX },
			"IconLimitBuffFrame"
		)
		settings[Enum.EditModeAuraFrameSetting.IconDirection] = Enum.AuraFrameIconDirection.Left
		ns.SetEditModeSystem(
			Enum.EditModeSystem.AuraFrame,
			indices.ExternalDefensivesFrame,
			ns.ExternalDefensivesPosition(),
			settings
		)
	end
end
