local _, ns = ...

-- Pure minimap math, kept free of WoW API calls so it can be tested outside the game.
local Geometry = {}
ns.MinimapGeometry = Geometry

-- Used when the unit list has no target frame: the target frame's default width.
Geometry.FALLBACK_TARGET_WIDTH = 200

-- The width of the target frame in `frames` (config.units.frames), or the fallback.
function Geometry.TargetWidth(frames)
	for _, spec in ipairs(frames) do
		if spec.unit == "target" then
			return spec.width
		end
	end
	return Geometry.FALLBACK_TARGET_WIDTH
end

-- Side length of the map: the space between the target frame's right edge and
-- the map's right edge (both from the layout, in UIParent units), minus
-- `gap`, scaled by `sizeScale` and rounded down.
function Geometry.MapSize(uiWidth, targetX, targetWidth, mapX, gap, sizeScale)
	local targetRight = uiWidth / 2 + targetX + targetWidth
	local mapRight = uiWidth + mapX
	return math.floor((mapRight - targetRight - gap) * sizeScale)
end

-- The target's own debuffs and buff rows (config.units.targetAuras and
-- targetBuffs, placed at `debuffsAt` and `buffsAt`, both BOTTOMLEFT from the
-- screen's bottom centre, the buffs in `buffRows` rows of `buffsPerRow`
-- growing upwards) as one rectangle: left and right from the centre line,
-- bottom and top from the bottom edge.
function Geometry.AuraBlock(debuffs, debuffsAt, buffs, buffsAt, buffRows, buffsPerRow)
	local debuffStep, buffStep = debuffs.size + debuffs.spacing, buffs.size + buffs.spacing
	return {
		left = math.min(debuffsAt.x, buffsAt.x),
		right = math.max(
			debuffsAt.x + debuffs.max * debuffStep - debuffs.spacing,
			buffsAt.x + buffsPerRow * buffStep - buffs.spacing
		),
		bottom = math.min(debuffsAt.y, buffsAt.y),
		top = math.max(debuffsAt.y + debuffs.size, buffsAt.y + buffRows * buffStep - buffs.spacing),
	}
end

-- The lower right corner for a UIParent `uiWidth` wide: the map's side length
-- and the mark toolbar's offset above the map's top edge. `corner`:
-- - targetX, targetWidth, mapX, gap, sizeScale: as for MapSize;
-- - mapY: the map's bottom edge;
-- - auras: the target's aura block (AuraBlock), or nil without one;
-- - barWidth, barHeight, barY: the toolbar, right aligned on the map's top
--   edge, barY above it; with raiseBar it may move up.
-- The map keeps its MapSize unless it would reach the auras: then it stays
-- either right of them or below them, whichever leaves it bigger. The
-- toolbar is wider than the map on narrow screens; where it would cover the
-- auras it moves up above them, barY above their top.
function Geometry.Corner(uiWidth, corner)
	local size =
		Geometry.MapSize(uiWidth, corner.targetX, corner.targetWidth, corner.mapX, corner.gap, corner.sizeScale)
	local auras, barY = corner.auras, corner.barY
	if not auras then
		return size, barY
	end
	local mapRight = uiWidth + corner.mapX
	local aurasRight = uiWidth / 2 + auras.right
	if corner.mapY + size > auras.bottom - corner.gap and mapRight - size < aurasRight + corner.gap then
		local beside = math.floor(mapRight - aurasRight - corner.gap)
		local below = math.floor(auras.bottom - corner.gap - corner.mapY)
		size = math.max(0, math.min(size, math.max(beside, below)))
	end
	if corner.raiseBar then
		local mapTop = corner.mapY + size
		local barBottom = mapTop + barY
		local besideAuras = mapRight - corner.barWidth >= aurasRight + corner.barY
		local belowAuras = barBottom + corner.barHeight <= auras.bottom - corner.barY
		local aboveAuras = barBottom >= auras.top + corner.barY
		if not (besideAuras or belowAuras or aboveAuras) then
			barY = auras.top + corner.barY - mapTop
		end
	end
	return size, barY
end
