local _, ns = ...

local config = ns.config.marks
local style = ns.config.style
local Symbols = ns.MarkSymbols

local Marks = ns.RegisterModule("marks", {})

local bar
local buttons = {}

local function CanMark()
	return UnitExists("target") and CanBeRaidTarget("target")
end

-- The target's symbol, or nil when it has none or the game keeps it secret.
local function TargetSymbol()
	local index = GetRaidTargetIndex("target")
	if issecretvalue(index) then
		return nil
	end
	return index
end

-- Full color for the target's symbol and the one under the cursor, muted
-- otherwise; dimmed further while it can't be used.
local function ShowButtonState(button)
	local icon = button.icon
	ns.Desaturate(icon, not (button.isActive or button:IsMouseOver()))
	if button.dimmed then
		icon:SetAlpha(config.unusableAlpha)
	end
end

local function UpdateTargetMarks()
	local usable = CanMark()
	local current = TargetSymbol()
	for _, button in ipairs(buttons) do
		local index = button.symbol and button.symbol.index
		button.isActive = index ~= nil and index == current
		button.active:SetShown(button.isActive)
		-- The clear button is dimmed while the target has no symbol to clear.
		if index then
			button.dimmed = not usable
		else
			button.dimmed = not current
		end
		ShowButtonState(button)
	end
end

local function ShowTooltip(button)
	-- The default position, above the toolbar (Modules/Tooltip).
	GameTooltip_SetDefaultAnchor(GameTooltip, button)
	if button.symbol then
		GameTooltip:SetText(ns.T(button.symbol.name[1], button.symbol.name[2]))
		GameTooltip:AddLine(ns.T("Left click: mark the target", "Linksklick: Ziel markieren"), 1, 1, 1)
	else
		GameTooltip:SetText(ns.T("Clear", "Entfernen"))
		GameTooltip:AddLine(
			ns.T("Left click: unmark the target", "Linksklick: Markierung des Ziels entfernen"),
			1,
			1,
			1
		)
	end
	GameTooltip:Show()
end

-- Marking a unit is protected, so the buttons are secure, set up by
-- Symbols.Attributes.
local function CreateButton(position, symbol)
	local button = CreateFrame("Button", "StevioUI_Mark" .. position, bar, "SecureActionButtonTemplate")
	button:SetSize(config.buttonSize, config.buttonSize)
	button:SetPoint("LEFT", config.padding + (position - 1) * (config.buttonSize + config.buttonGap), 0)
	button.active = ns.CreateInsetBorder(button, 1)
	button.active:SetColor(unpack(style.palette.accent))
	button.active:SetShown(false)

	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetPoint("TOPLEFT", 2, -2)
	button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	button:SetHighlightTexture(style.texture)
	button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)

	button:RegisterForClicks("LeftButtonUp")
	for name, value in pairs(Symbols.Attributes(symbol)) do
		button:SetAttribute(name, value)
	end
	if symbol then
		button.symbol = symbol
		button.icon:SetTexture(Symbols.Texture(symbol.index))
	else
		-- No symbol: a cross that clears.
		button.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
	end

	-- The target's mark changes with RAID_TARGET_UPDATE.
	button:HookScript("OnEnter", ShowTooltip)
	button:HookScript("OnLeave", GameTooltip_Hide)
	button:HookScript("OnEnter", ShowButtonState)
	button:HookScript("OnLeave", ShowButtonState)
	buttons[#buttons + 1] = button
	return button
end

-- On the map's top edge, or higher where the minimap module moved it up
-- above the target's auras (ns.MinimapCorner; nil with that module off).
local function PlaceBar(corner)
	local layout = ns.layout.marks
	ns.SetPoint(bar, {
		point = layout.point,
		relativePoint = layout.relativePoint,
		x = layout.x,
		y = corner and corner.marksY or layout.y,
	}, Minimap)
end

function Marks:OnEnable()
	bar = CreateFrame("Frame", "StevioUI_MarkBar", UIParent)
	bar:SetSize(Symbols.BarSize(config))
	-- No glass edge: its light line reads as a second border (#77).
	ns.CreatePanel(bar, { edge = false })
	PlaceBar(ns.MinimapCorner())
	-- Called out of combat: the bar holds secure buttons.
	ns.OnMinimapCornerChanged(PlaceBar)

	for position, symbol in ipairs(Symbols.LIST) do
		CreateButton(position, symbol)
	end
	CreateButton(#Symbols.LIST + 1, nil)

	ns.RegisterEvent("PLAYER_TARGET_CHANGED", UpdateTargetMarks)
	ns.RegisterEvent("RAID_TARGET_UPDATE", UpdateTargetMarks)
	UpdateTargetMarks()
end
