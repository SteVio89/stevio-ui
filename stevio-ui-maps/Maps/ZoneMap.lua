local ns = StevioUI

-- Blizzard's zone map (Blizzard_BattlefieldMap, the map Shift-M opens),
-- restyled to serve as a second, larger minimap: no frame art, the theme's
-- border, a size of its own and a mouse wheel zoom that follows the player.
-- Its position, opacity and lock stay Blizzard's (its tab's menu). Showing
-- and hiding goes through Maps.lua; Blizzard's own toggle isn't used, as it
-- saves the shown state in a CVar.
local ZoneMap = {}
ns.ZoneMap = ZoneMap

local config = ns.config.maps.zoneMap

local map
local zoom = 1
-- The pan and zoom last applied, so the follow ticker only moves the canvas
-- when something changed.
local appliedX, appliedY, appliedScale

-- The player's position on the shown map, or nil (in instances the game gives none).
local function PlayerPosition()
	local mapID = map:GetMapID()
	local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
	if not position then
		return nil
	end
	local x, y = position:GetXY()
	if issecretvalue(x) or issecretvalue(y) or not x or not y then
		return nil
	end
	return x, y
end

-- Pans and zooms the canvas: the whole zone at zoom 1, otherwise centred on
-- the player (or the middle without a position). Blizzard resets the zoom on
-- every map or size change; the next tick sets it again.
local function ApplyZoom(force)
	local container = map.ScrollContainer
	if not container.zoomLevels or #container.zoomLevels == 0 then
		return
	end
	local scale = container:GetScaleForMinZoom() * zoom
	local x, y = 0.5, 0.5
	if zoom > 1 then
		x, y = PlayerPosition()
		x, y = x or 0.5, y or 0.5
	end
	if
		not force
		and x == appliedX
		and y == appliedY
		and scale == appliedScale
		and container:GetCanvasScale() == scale
	then
		return
	end
	appliedX, appliedY, appliedScale = x, y, scale
	container:InstantPanAndZoom(scale, x, y, true)
end

local function OnMouseWheel(_, delta)
	zoom = Clamp(zoom + delta * config.zoomStep, 1, config.maxZoom)
	ApplyZoom(true)
end

local ZONE_EVENTS = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "NEW_WMO_CHUNK" }

-- The zone (or building, or instance) the player is in, while the map shows.
local function FollowZone()
	if not map:IsShown() then
		return
	end
	local mapID = MapUtil.GetDisplayableMapForPlayer()
	if mapID and mapID ~= map:GetMapID() then
		map:SetMapID(mapID)
		ApplyZoom(true)
	end
end

local ticker

local function StartFollowing()
	if not ticker then
		ticker = C_Timer.NewTicker(config.followInterval, function()
			if zoom > 1 or map.ScrollContainer:GetCanvasScale() ~= appliedScale then
				ApplyZoom(false)
			end
		end)
	end
end

local function StopFollowing()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

-- Blizzard's frame art goes; its frame stays, Blizzard fades it with the map.
local function Restyle()
	local border = map.BorderFrame
	for _, key in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Top", "Bottom", "Left", "Right" }) do
		ns.KillTexture(border[key])
	end
	-- Its click would also save the shown state in a CVar.
	ns.KeepHidden(border.CloseButton)
	ns.CreatePanel(map, { background = false })
end

local function ApplySize()
	map:SetSize(config.width, config.height)
	-- Blizzard works out the zoom levels for the frame's size only when told.
	map:OnFrameSizeChanged()
	ApplyZoom(true)
end

-- Loads Blizzard's zone map (once) and sets it up; nil when it can't load.
function ZoneMap.Load()
	if map then
		return map
	end
	if not BattlefieldMapFrame then
		C_AddOns.LoadAddOn("Blizzard_BattlefieldMap")
	end
	map = BattlefieldMapFrame
	if not map then
		return nil
	end
	Restyle()
	-- The wheel zooms by our steps instead of Blizzard's zoom levels, which
	-- most zone maps don't have.
	map.ScrollContainer:SetMouseWheelZoomMode(MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE)
	map.ScrollContainer:HookScript("OnMouseWheel", OnMouseWheel)
	map:HookScript("OnShow", function()
		ApplySize()
		StartFollowing()
	end)
	map:HookScript("OnHide", StopFollowing)
	-- Blizzard shows its map on these events when Shift-M left it open (a
	-- CVar of its own) and otherwise only follows zones while that CVar is
	-- set. Showing it is Maps.lua's job, so they are ours: the map follows the
	-- player into new zones however it was opened. Session only, nothing saved.
	for _, event in ipairs(ZONE_EVENTS) do
		map:UnregisterEvent(event)
		ns.RegisterEvent(event, FollowZone)
	end
	ns.RegisterEvent("ZONE_CHANGED_INDOORS", FollowZone)
	ns.RegisterEvent("ZONE_CHANGED", FollowZone)
	if map:IsShown() then
		ApplySize()
		StartFollowing()
	end
	return map
end

function ZoneMap.Frame()
	return map
end
