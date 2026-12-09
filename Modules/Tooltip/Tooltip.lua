local _, ns = ...

local Tooltip = ns.RegisterModule("tooltip", {})
local config = ns.config.tooltip

-- Only the default anchor moves, via Edit Mode; tooltips anchored to their
-- owner (action buttons, bags) stay where Blizzard puts them. The position is
-- derived from the minimap's corner (its size and the mark toolbar's offset
-- above it, worked out by the minimap module), so this module must be
-- enabled after the minimap one. The mark toolbar on top of the map stays
-- uncovered.
local function TooltipBottom(mapLayout, mapSize, marksY, marks, gap)
	local above = mapLayout.y + mapSize
	if marks and marks.enabled ~= false then
		local _, barHeight = ns.MarkSymbols.BarSize(marks)
		above = above + marksY + barHeight
	end
	return above + gap
end

local function PlaceDefaultAnchor(corner)
	local mapLayout = ns.layout.minimap
	local size, marksY = Minimap:GetHeight(), ns.layout.marks.y
	if corner then
		size, marksY = corner.size, corner.marksY
	end
	ns.SetEditModeSystem(Enum.EditModeSystem.HudTooltip, nil, {
		point = "BOTTOMRIGHT",
		x = mapLayout.x,
		y = TooltipBottom(mapLayout, size, marksY, ns.config.marks, config.gapAboveMinimap),
	})
end

-- Blizzard sets its colors on every backdrop change; the hook follows each one.
local function ThemeBackdrop(tooltip)
	if tooltip ~= GameTooltip or not tooltip.NineSlice then
		return
	end
	local style = ns.config.style
	tooltip.NineSlice:SetCenterColor(unpack(style.palette.panel))
	tooltip.NineSlice:SetBorderColor(unpack(style.borderColor))
end

function Tooltip:OnEnable()
	if config.themedBackdrop then
		hooksecurefunc("SharedTooltip_SetBackdropStyle", ThemeBackdrop)
		ThemeBackdrop(GameTooltip)
	end

	PlaceDefaultAnchor(ns.MinimapCorner())
	-- The minimap module writes the changed Edit Mode layout afterwards.
	ns.OnMinimapCornerChanged(PlaceDefaultAnchor)
end
