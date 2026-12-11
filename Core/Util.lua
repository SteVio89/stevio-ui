local _, ns = ...

local style = ns.config.style

function ns.PixelSize(region)
	return PixelUtil.ConvertPixelsToUIForRegion(1, region)
end

function ns.SetPoint(frame, layout, relativeTo)
	frame:ClearAllPoints()
	frame:SetPoint(
		layout.point,
		relativeTo or UIParent,
		layout.relativePoint or layout.point,
		layout.x or 0,
		layout.y or 0
	)
end

local Border = {}
Border.__index = Border

function Border:SetColor(r, g, b, a)
	for _, edge in ipairs(self) do
		edge:SetColorTexture(r, g, b, a or 1)
	end
end

function Border:SetShown(shown)
	for _, edge in ipairs(self) do
		edge:SetShown(shown)
	end
end

-- Lets the client resolve possibly-secret booleans (e.g. UnitIsUnit in combat):
-- the edges are shown while `value` equals `shownWhen`.
local function SetShownWhen(border, value, shownWhen)
	if issecretvalue(value) then
		for _, edge in ipairs(border) do
			edge:Show()
			edge:SetAlphaFromBoolean(value, shownWhen and 1 or 0, shownWhen and 0 or 1)
		end
	else
		for _, edge in ipairs(border) do
			edge:SetAlpha(1)
		end
		if shownWhen then
			border:SetShown(value)
		else
			border:SetShown(not value)
		end
	end
end

function Border:SetShownFromBoolean(value)
	SetShownWhen(self, value, true)
end

-- The opposite of SetShownFromBoolean: shown while the value is false.
function Border:SetHiddenFromBoolean(value)
	SetShownWhen(self, value, false)
end

-- Edges sit outside the frame so the border never covers bar content.
-- Higher sublevels draw later, which lets highlight borders stack on the base one.
function ns.CreateBorder(frame, sublevel, size)
	local px = ns.PixelSize(frame) * (size or 1)
	local border = setmetatable({}, Border)
	for i = 1, 4 do
		border[i] = frame:CreateTexture(nil, "OVERLAY", nil, sublevel or 0)
	end
	local top, bottom, left, right = border[1], border[2], border[3], border[4]

	top:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -px, 0)
	top:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", px, 0)
	top:SetHeight(px)
	bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -px, 0)
	bottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", px, 0)
	bottom:SetHeight(px)
	left:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
	left:SetWidth(px)
	right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(px)

	border:SetColor(unpack(style.borderColor))
	return border
end

-- Like CreateBorder, but the edges sit inside the frame: state edges (accent,
-- aggro, dispel) on top of the content without moving it. `layer` defaults
-- to OVERLAY.
function ns.CreateInsetBorder(frame, sublevel, size, layer)
	local px = ns.PixelSize(frame) * (size or 1)
	local border = setmetatable({}, Border)
	for i = 1, 4 do
		border[i] = frame:CreateTexture(nil, layer or "OVERLAY", nil, sublevel or 5)
	end
	local top, bottom, left, right = border[1], border[2], border[3], border[4]

	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(px)
	bottom:SetPoint("BOTTOMLEFT")
	bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(px)
	left:SetPoint("TOPLEFT", 0, -px)
	left:SetPoint("BOTTOMLEFT", 0, px)
	left:SetWidth(px)
	right:SetPoint("TOPRIGHT", 0, -px)
	right:SetPoint("BOTTOMRIGHT", 0, px)
	right:SetWidth(px)

	border:SetColor(unpack(style.borderColor))
	return border
end

-- A click-through frame over `frame` and its child frames (bars, aura
-- icons), for edges that must not disappear under them.
function ns.CreateOverlay(frame, levels)
	local overlay = CreateFrame("Frame", nil, frame)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(frame:GetFrameLevel() + (levels or 10))
	return overlay
end

-- The glass edge of a panel: a light line along the inside of its top edge
-- and a faint inner frame, above the panel's child frames. `topOnly` skips
-- the frame (small icons).
function ns.CreateInnerEdge(frame, topOnly)
	local palette = style.palette
	local px = ns.PixelSize(frame)
	local overlay = ns.CreateOverlay(frame)
	local edge = { overlay = overlay }
	if not topOnly then
		edge.inner = ns.CreateInsetBorder(overlay, 6)
		edge.inner:SetColor(unpack(palette.edgeInner))
	end
	edge.top = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
	edge.top:SetPoint("TOPLEFT")
	edge.top:SetPoint("TOPRIGHT")
	edge.top:SetHeight(px)
	edge.top:SetColorTexture(unpack(palette.edgeTop))
	return edge
end

-- Where each shadow strip sits and which way it fades: SetGradient's min
-- color is the bottom (VERTICAL) or left (HORIZONTAL) end.
local SHADOW_SIDES = {
	top = { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", "VERTICAL", true },
	bottom = { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "VERTICAL", false },
	left = { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "HORIZONTAL", false },
	right = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "HORIZONTAL", true },
}

-- A soft shadow outside the black border: strips `size` (default 4) wide
-- that fade from palette.shadow to nothing. The corners stay empty, which is
-- invisible at this size. `sides` limits it (e.g. { bottom = true }).
function ns.CreateShadow(frame, size, sides)
	size = size or 4
	local px = ns.PixelSize(frame)
	local r, g, b, a = unpack(style.palette.shadow)
	local dark, clear = CreateColor(r, g, b, a), CreateColor(r, g, b, 0)
	local shadow = {}
	for side, spec in pairs(SHADOW_SIDES) do
		if not sides or sides[side] then
			local point1, relative1, point2, relative2, orientation, darkFirst = unpack(spec)
			local strip = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
			strip:SetTexture(style.texture)
			local vertical = orientation == "VERTICAL"
			local dx = vertical and 0 or (side == "left" and -px or px)
			local dy = vertical and (side == "top" and px or -px) or 0
			-- Along the side, the strip covers the border's corners as well.
			local ax = vertical and px or 0
			local ay = vertical and 0 or px
			strip:SetPoint(point1, frame, relative1, dx - ax, dy + ay)
			strip:SetPoint(point2, frame, relative2, dx + ax, dy - ay)
			if vertical then
				strip:SetHeight(size)
			else
				strip:SetWidth(size)
			end
			if darkFirst then
				strip:SetGradient(orientation, dark, clear)
			else
				strip:SetGradient(orientation, clear, dark)
			end
			shadow[side] = strip
		end
	end
	return shadow
end

-- The common panel: background (palette.panel unless `opts.color`), black
-- border, glass edge and shadow. `opts`: color, background (false for none),
-- edge (false for none), shadow (false for none), shadowSize, shadowSides.
function ns.CreatePanel(frame, opts)
	opts = opts or {}
	local panel = {}
	if opts.background ~= false then
		panel.background = ns.CreateBackground(frame, opts.color)
	end
	panel.border = ns.CreateBorder(frame)
	if opts.edge ~= false then
		panel.edge = ns.CreateInnerEdge(frame)
	end
	if opts.shadow ~= false then
		panel.shadow = ns.CreateShadow(frame, opts.shadowSize, opts.shadowSides)
	end
	return panel
end

-- Muted icons that come to full color on hover.
function ns.Desaturate(region, on)
	region:SetDesaturated(on)
	region:SetAlpha(on and 0.62 or 1)
end

-- Desaturates what `regions(frame)` returns while the mouse is off `frame`.
-- A function, because Blizzard swaps some textures (micro menu atlases).
-- Returns the setter (true: muted), to reapply after such a swap.
function ns.DesaturateUntilHover(frame, regions)
	local function Set(on)
		for _, region in ipairs(regions(frame)) do
			ns.Desaturate(region, on)
		end
	end
	frame:HookScript("OnEnter", function()
		Set(false)
	end)
	frame:HookScript("OnLeave", function()
		Set(true)
	end)
	Set(true)
	return Set
end

-- Backdrop of windows and overlay panels (notes, players, flight list): the
-- theme's panel color, a little more opaque.
function ns.PanelColor()
	local panel = style.palette.panel
	return { panel[1], panel[2], panel[3], 0.9 }
end

-- A dialog window on UIParent named `name`: above other UI, raised on
-- click, kept on screen, the common panel, and closed by Escape like any
-- Blizzard panel. `opts.movable` lets it be dragged anywhere on it.
function ns.CreateWindow(name, opts)
	local frame = CreateFrame("Frame", name, UIParent)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetClampedToScreen(true)
	if opts and opts.movable then
		frame:SetMovable(true)
		frame:RegisterForDrag("LeftButton")
		frame:SetScript("OnDragStart", frame.StartMoving)
		frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	end
	ns.CreatePanel(frame, { color = ns.PanelColor() })
	tinsert(UISpecialFrames, name)
	return frame
end

-- `color` defaults to the style's background colour.
function ns.CreateBackground(frame, color, sublevel)
	local bg = frame:CreateTexture(nil, "BACKGROUND", nil, sublevel)
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(color or style.backgroundColor))
	return bg
end

-- Crops the built-in border off a square icon texture.
function ns.CropIcon(texture)
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

-- A button at a screen edge (chat, tracker) that toggles what it belongs to.
function ns.CreateEdgeBadge(name, layout, onClick)
	local badge = style.badge
	local button = CreateFrame("Button", name, UIParent)
	button:SetSize(badge.width, badge.height)
	ns.SetPoint(button, layout)
	button:SetScript("OnClick", onClick)
	return button
end

function ns.CreateStatusBar(parent)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetStatusBarTexture(style.texture)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	return bar
end

-- With style.textShadow, text gets a drop shadow instead of the outline;
-- `outline` keeps the outline as well, for text on bright bars.
function ns.SetFont(text, size, outline)
	local shadow = style.textShadow
	text:SetFont(style.font, size or style.fontSize, (outline or not shadow) and style.fontFlags or "")
	if shadow then
		local offset = outline and 0.5 or 1
		text:SetShadowOffset(offset, -offset)
		text:SetShadowColor(0, 0, 0, 1)
	else
		text:SetShadowOffset(0, 0)
	end
end

-- A small square button with a ✕, grey and white while hovered. The ✕ is two
-- crossed lines (like the chat's delete button): the game fonts lack the glyph.
function ns.CreateCloseButton(parent, size, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(size, size)
	local lines = {}
	local function SetColor(value)
		for _, line in ipairs(lines) do
			line:SetColorTexture(value, value, value, 1)
		end
	end
	local px = ns.PixelSize(parent)
	for _, angle in ipairs({ 45, -45 }) do
		local line = button:CreateTexture(nil, "ARTWORK")
		line:SetSize(math.floor(size * 0.5), 1.5 * px)
		line:SetPoint("CENTER")
		line:SetRotation(math.rad(angle))
		lines[#lines + 1] = line
	end
	SetColor(0.7)
	button:SetHighlightTexture(style.texture)
	button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.1)
	button:SetScript("OnEnter", function()
		SetColor(1)
	end)
	button:SetScript("OnLeave", function()
		SetColor(0.7)
	end)
	button:SetScript("OnClick", onClick)
	return button
end

function ns.CreateFontString(parent, size, justify, outline)
	local text = parent:CreateFontString(nil, "OVERLAY")
	ns.SetFont(text, size, outline)
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	return text
end

-- A name in its class color; a class that is unknown or secret (chat
-- lockdown) leaves it plain, as secrets must not even be tested.
function ns.ClassColored(name, class)
	local color = not issecretvalue(class) and class and C_ClassColor.GetClassColor(class)
	return color and color:WrapTextInColorCode(name) or name
end

-- Red, green and blue of an item: its quality's color (Blizzard's, which
-- follows the player's color overrides), else the link's own color, else white.
function ns.ItemColor(link, quality)
	if quality then
		local r, g, b = C_Item.GetItemQualityColor(quality)
		if r then
			return r, g, b
		end
	end
	local hex = ns.LinkColor(link)
	if hex then
		return ns.HexToRGB(hex)
	end
	return 1, 1, 1
end

-- Edit Mode and the UIParent frame manager re-anchor Blizzard frames whenever a
-- layout is applied or neighbours change size. Hooking SetPoint catches every
-- one of those paths, and the flag stops our own SetPoint from re-triggering.
function ns.PinFrame(frame, place)
	local function apply()
		frame.stevioPlacing = true
		place(frame)
		frame.stevioPlacing = nil
	end

	-- Unprotected frames may move in combat, so only protected ones wait.
	local function request()
		if frame:IsProtected() then
			ns.RunAfterCombat(apply)
		else
			apply()
		end
	end

	hooksecurefunc(frame, "SetPoint", function()
		if not frame.stevioPlacing then
			request()
		end
	end)
	request()
end

-- Hides a Blizzard frame that other systems keep showing, without reparenting
-- it, for frames Edit Mode re-parents on every layout pass.
function ns.KeepHidden(frame)
	if not frame then
		return
	end
	frame:Hide()
	hooksecurefunc(frame, "Show", frame.Hide)
	hooksecurefunc(frame, "SetShown", function(self, shown)
		if shown then
			self:Hide()
		end
	end)
end

-- Strips textures for good, because Blizzard code may re-set them on updates.
function ns.KillTexture(texture)
	if not texture then
		return
	end
	texture:SetAlpha(0)
	texture:Hide()
	hooksecurefunc(texture, "Show", texture.Hide)
end

-- The time as Blizzard's clock shows it: 12 or 24 hours and local or server
-- time, as set in its clock options (GameTime_GetTime).
function ns.ClockText()
	return (GameTime_GetTime(true))
end
