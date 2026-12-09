local _, ns = ...

local MinimapModule = ns.RegisterModule("minimap", {})
local config = ns.config.minimap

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

-- Moves a cluster part onto the map, pinned to the same corner of the map
-- at the given offset.
local function AttachToMap(frame, point, x, y)
	frame:SetParent(Minimap)
	frame:SetScale(config.iconScale)
	ns.PinFrame(frame, function(pinned)
		pinned:ClearAllPoints()
		pinned:SetPoint(point, Minimap, point, x, y)
	end)
end

-- Mail and tracking are the only cluster parts worth keeping; they move onto
-- the map itself so the whole cluster (border, zone text, clock, calendar) can go.
-- Mail goes to the lower right corner, so the top edge stays free for the
-- zone name and clock.
local function AdoptIndicators()
	local indicators = MinimapCluster.IndicatorFrame
	AttachToMap(indicators, "BOTTOMRIGHT", -2, 2)
	-- Above the map and the pins other addons put on it, like the tracking
	-- button; reparenting alone may leave it level with them (#101).
	indicators:SetFrameLevel(Minimap:GetFrameLevel() + 5)
	local mailFrame = indicators.MailFrame
	if mailFrame then
		-- Blizzard set it one above its old parent's level at load.
		mailFrame:SetFrameLevel(indicators:GetFrameLevel() + 1)
	end
	ns.MinimapMail.Keep(mailFrame)

	local tracking = MinimapCluster.Tracking
	ns.KillTexture(tracking.Background)
	AttachToMap(tracking, "TOPLEFT", 2, -2)
	-- Above the zone header's fade.
	tracking:SetFrameLevel(Minimap:GetFrameLevel() + 5)
end

-- Blizzard anchors the looking-for-group eye to the micro menu, which ends up
-- covering the map; the map's lower left corner keeps it out of the way.
-- The eye is an Edit Mode system whose own size setting scales it again
-- (on layout changes, or changed in Edit Mode); the icon scale is put back
-- each time.
local function PlaceQueueButton()
	local button = QueueStatusButton
	AttachToMap(button, "BOTTOMLEFT", 2, 2)
	-- Above the map; set after the reparenting, which changes the level.
	button:SetFrameLevel(Minimap:GetFrameLevel() + 5)
	hooksecurefunc(button, "SetScale", function(frame)
		if math.abs(frame:GetScale() - config.iconScale) > 0.001 then
			frame:SetScale(config.iconScale)
		end
	end)
end

-- The target's aura block, if the unit frames show it.
local function TargetAuraBlock()
	local units = ns.config.units
	if not units or units.enabled == false then
		return nil
	end
	local buffs = units.targetBuffs
	local perRow, rows = ns.TargetBuffLayout(buffs)
	return ns.MinimapGeometry.AuraBlock(
		units.targetAuras,
		ns.LayoutPosition("targetAuras"),
		buffs,
		ns.LayoutPosition("targetBuffs"),
		rows,
		perRow
	)
end

-- Derived from the layout instead of a fixed size so the map scales with the
-- space right of the target frame and its auras, whatever the screen width
-- or UI scale; the mark toolbar on top of it moves up above the target's
-- auras where it would cover them (unless its position was set in the options).
local function GetCorner()
	local marks = ns.config.marks
	local barWidth, barHeight = ns.MarkSymbols.BarSize(marks)
	local mapLayout = ns.layout.minimap
	return ns.MinimapGeometry.Corner(UIParent:GetWidth(), {
		targetX = ns.LayoutPosition("target").x,
		targetWidth = ns.MinimapGeometry.TargetWidth(ns.config.units.frames),
		mapX = mapLayout.x,
		mapY = mapLayout.y,
		gap = config.gapToTarget,
		sizeScale = config.sizeScale,
		auras = TargetAuraBlock(),
		barWidth = barWidth,
		barHeight = barHeight,
		barY = ns.layout.marks.y,
		raiseBar = marks.enabled ~= false and ns.IsLayoutShipped("marks", "y"),
	})
end

-- The map's size and the mark toolbar's offset above it, as last applied.
local corner

-- The corner as placed now ({ size, marksY }), for the mark toolbar and the
-- tooltip position; nil while the module is off.
function ns.MinimapCorner()
	return corner
end

local cornerCallbacks = {}

-- Runs `fn(corner)` whenever the corner changes after it was first placed
-- (UI scale or window size), out of combat.
function ns.OnMinimapCornerChanged(fn)
	cornerCallbacks[#cornerCallbacks + 1] = fn
end

-- The leave button would sit on the action bars; under the map's lower left
-- corner it stays clear of them. Via Edit Mode because Blizzard re-stacks it
-- with the bottom bars, in combat too.
local function PlaceVehicleLeaveButton(size)
	local mapLayout = ns.layout.minimap
	ns.SetEditModeSystem(Enum.EditModeSystem.VehicleLeaveButton, nil, {
		point = "TOPLEFT",
		relativePoint = "BOTTOMRIGHT",
		x = mapLayout.x - size,
		y = mapLayout.y - config.vehicleLeaveGap,
	})
end

local function ApplySquareMask()
	Minimap:SetMaskTexture(OTHER_SQUARE_MASK)
	Minimap:SetMaskTexture(SQUARE_MASK)
end

-- The map stays north up and square. Blizzard's UpdateMinimapConfig sets its
-- round mask (for a rotating map and a fixed one alike) whenever the
-- rotation CVar changes, so the square mask follows every call. The CVar is
-- saved, so a rotation left on from an earlier session (or set by Edit Mode
-- or another addon) is switched off again.
local function KeepNorthUp()
	if GetCVar("rotateMinimap") ~= "0" then
		SetCVar("rotateMinimap", "0")
	end
	ApplySquareMask()
end

-- The zone name (after the tracking button) and the clock on a fade along
-- the top edge, above the map but below its icons.
local function CreateHeader()
	if not (config.showZone or config.showClock) then
		return
	end
	local palette = ns.config.style.palette
	local header = CreateFrame("Frame", nil, Minimap)
	header:SetPoint("TOPLEFT")
	header:SetPoint("TOPRIGHT")
	header:SetHeight(config.headerHeight)
	header:SetFrameLevel(Minimap:GetFrameLevel() + 1)
	local fade = header:CreateTexture(nil, "BACKGROUND")
	fade:SetAllPoints()
	fade:SetTexture(ns.config.style.texture)
	fade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.62))

	local clock
	if config.showClock then
		clock = ns.CreateFontString(header, 11, "RIGHT")
		clock:SetPoint("TOPRIGHT", -10, -7)
		local r, g, b = unpack(palette.text)
		clock:SetTextColor(r, g, b, 0.8)
		local function UpdateClock()
			clock:SetText(ns.ClockText())
		end
		UpdateClock()
		-- Every second, so a new minute shows when it starts.
		C_Timer.NewTicker(1, UpdateClock)
	end

	if config.showZone then
		local zone = ns.CreateFontString(header, 11, "LEFT")
		zone:SetPoint("TOPLEFT", MinimapCluster.Tracking, "TOPRIGHT", 4, -5)
		zone:SetPoint("RIGHT", clock or header, clock and "LEFT" or "RIGHT", -8, 0)
		zone:SetTextColor(unpack(palette.textStrong))
		local function UpdateZone()
			zone:SetText(GetMinimapZoneText())
		end
		UpdateZone()
		for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
			ns.RegisterEvent(event, UpdateZone)
		end
	end
end

-- A size change needs a forced redraw, otherwise the map keeps rendering at the old size.
local function RedrawMap()
	Minimap:SetZoom(Minimap:GetZoom() > 0 and 0 or 1)
	Minimap:SetZoom(0)
end

-- A UI scale or window size change makes UIParent narrower or wider in UI
-- units: the map, the mark toolbar and what Edit Mode places by them follow,
-- out of combat (the toolbar holds secure buttons and hangs from the map).
local function UpdateCorner()
	local size, marksY = GetCorner()
	if size == corner.size and marksY == corner.marksY then
		return
	end
	corner = { size = size, marksY = marksY }
	Minimap:SetSize(size, size)
	RedrawMap()
	PlaceVehicleLeaveButton(size)
	for _, fn in ipairs(cornerCallbacks) do
		ns.SafeCall(fn, corner)
	end
	ns.UpdateEditModeLayout()
end

local function OnScreenChanged()
	-- UIParent takes its new size a moment later (as for the notch).
	C_Timer.After(0, function()
		ns.RunAfterCombat(UpdateCorner)
	end)
end

function MinimapModule:OnEnable()
	local size, marksY = GetCorner()
	corner = { size = size, marksY = marksY }
	Minimap:SetParent(UIParent)
	Minimap:SetSize(size, size)
	ns.PinFrame(Minimap, function(frame)
		ns.SetPoint(frame, ns.layout.minimap)
	end)

	ns.CreatePanel(Minimap, { background = false })

	AdoptIndicators()
	CreateHeader()
	PlaceQueueButton()
	PlaceVehicleLeaveButton(size)

	ns.KeepHidden(MinimapBackdrop)
	ns.KeepHidden(Minimap.ZoomIn)
	ns.KeepHidden(Minimap.ZoomOut)
	ns.KeepHidden(Minimap.ZoomHitArea)
	ns.KeepHidden(MinimapCluster)

	Minimap:EnableMouseWheel(true)
	Minimap:SetScript("OnMouseWheel", OnMouseWheel)

	RedrawMap()
	ns.RegisterEvent("UI_SCALE_CHANGED", OnScreenChanged)
	ns.RegisterEvent("DISPLAY_SIZE_CHANGED", OnScreenChanged)

	KeepNorthUp()
	hooksecurefunc(MinimapCluster, "UpdateMinimapConfig", ApplySquareMask)
	ns.RegisterEvent("CVAR_UPDATE", function(_, name)
		-- Compared without case: the payload's spelling is unverified.
		if name and name:lower() == "rotateminimap" then
			KeepNorthUp()
		end
	end)
end
