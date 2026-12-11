local _, ns = ...

local MinimapModule = ns.RegisterModule("minimap", {})
local config = ns.config.minimap

-- Blizzard's minimap made square and borderless. Where it sits and how big it
-- is stays the player's choice in Edit Mode (its cluster is an Edit Mode
-- system); so does the header with the zone name, the clock and the tracking
-- button. The rotation option is read, never written: a rotating map keeps
-- turning, inside the square.

local SQUARE_MASK = "Interface\\Buttons\\WHITE8X8"
-- Another plain square, set first: setting the mask already set does nothing.
local OTHER_SQUARE_MASK = "Interface\\ChatFrame\\ChatFrameBackground"

-- Read by other addons (e.g. LibDBIcon) to place their minimap buttons
-- correctly. Defined at load, as they may place buttons before the module is
-- enabled; with the module off they get Blizzard's round map.
function GetMinimapShape()
	return config.enabled == false and "ROUND" or "SQUARE"
end

local function OnMouseWheel(minimap, delta)
	local zoom = Clamp(minimap:GetZoom() + delta, 0, minimap:GetZoomLevels() - 1)
	minimap:SetZoom(zoom)
end

-- Blizzard's UpdateMinimapConfig sets its round mask whenever the rotation
-- option changes, so the square one follows every call.
local function ApplySquareMask()
	Minimap:SetMaskTexture(OTHER_SQUARE_MASK)
	Minimap:SetMaskTexture(SQUARE_MASK)
end

-- A mask change needs a forced redraw, otherwise the map keeps the old
-- shape. The zoom the player chose comes back afterwards.
local function RedrawMap()
	local zoom = Minimap:GetZoom()
	Minimap:SetZoom(zoom > 0 and zoom - 1 or 1)
	Minimap:SetZoom(zoom)
end

function MinimapModule:OnEnable()
	ns.CreatePanel(Minimap, { background = false })

	-- The round frame art (and its underlay for a rotating map); the backdrop
	-- itself stays, as it holds Blizzard's event buttons.
	ns.KillTexture(MinimapCompassTexture)
	ns.KillTexture(MinimapCompassTextureUnderlay)
	ns.KeepHidden(Minimap.ZoomIn)
	ns.KeepHidden(Minimap.ZoomOut)
	ns.KeepHidden(Minimap.ZoomHitArea)

	Minimap:EnableMouseWheel(true)
	Minimap:SetScript("OnMouseWheel", OnMouseWheel)

	ApplySquareMask()
	RedrawMap()
	hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", ApplySquareMask)
end
