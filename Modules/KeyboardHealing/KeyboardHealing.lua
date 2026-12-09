local _, ns = ...

local KeyboardHealing = ns.RegisterModule("keyboardHealing", {})
local config = ns.config.keyboardHealing

-- Healing by keyboard: the arrow keys move a cursor over the group grid and
-- target the unit under it, so spells work as usual. While the target isn't
-- friendly (an enemy picked with Tab, or nothing), the first arrow press only
-- returns to the cursor's unit; moving starts with the next one.
--
-- All of it has to keep working in combat, so the logic lives in restricted
-- snippets (Snippets.lua); Lua only sets things up out of combat. Snippet state (gridMode,
-- cursorGroup, cursorSlot) lives in the controller's environment, which every
-- snippet wrapped against it shares.

local MAX_GROUPS = ns.MAX_GROUPS
local UNITS_PER_GROUP = ns.UNITS_PER_GROUP

local Snippets = ns.KeyboardHealingSnippets

local controller
local cursor
local testCells = {}
local testActive = false

-- The cursor stays on its cell when the target moves elsewhere (an enemy,
-- loot, or nothing); then it switches to the thinner, dimmer idle border, so
-- it still shows where the arrow keys continue without looking like the target.
-- Only the border textures change, which is allowed on a secure frame in combat.
-- The unit is read from the cell the cursor sits on, not from the cursor's own
-- copy: the header may hand that cell another unit in combat, which only
-- reaches the copy with the next arrow press or click.
local function UpdateCursorState()
	local cell = cursor:GetParent()
	local unit = cell and cell:GetAttribute("unit")
	local isTarget = unit ~= nil and UnitIsUnit(unit, "target")
	-- isTarget may be secret. The FromBoolean setters take it either way and
	-- also reset the alpha a secret evaluation may have left at 0.
	cursor.activeBorder:SetShownFromBoolean(isTarget)
	cursor.idleBorder:SetHiddenFromBoolean(isTarget)
end

local function CreateCursor()
	cursor = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
	cursor.activeBorder = ns.CreateBorder(cursor, 7, config.cursorSize)
	cursor.activeBorder:SetColor(unpack(config.cursorColor))
	cursor.idleBorder = ns.CreateBorder(cursor, 6, config.idleCursorSize)
	cursor.idleBorder:SetColor(unpack(config.idleCursorColor))
	-- Runs after the snippet that moved the cursor set the unit of its new cell.
	cursor:HookScript("OnAttributeChanged", function(_, name)
		if name == "unit" then
			UpdateCursorState()
		end
	end)
	cursor:Hide()
	UpdateCursorState()
	return cursor
end

local function CreateTargeter()
	local targeter = CreateFrame("Button", "StevioUI_GridTargeter", UIParent, "SecureActionButtonTemplate")
	targeter:SetAttribute("type", "target")
	-- Bindings deliver the direction as the mouse button; only the down press counts.
	targeter:SetAttribute("useOnKeyDown", true)
	targeter:RegisterForClicks("AnyDown")
	SecureHandlerWrapScript(targeter, "OnClick", controller, Snippets.NAVIGATE)
	return targeter
end

local function MarkCell(cell, groupIndex, slot)
	cell:SetAttribute("stevio-group", groupIndex)
	cell:SetAttribute("stevio-slot", slot)
	SecureHandlerWrapScript(cell, "OnClick", controller, Snippets.SYNC_FROM_CLICK)
end

local function PointCellRefsAt(getCell)
	for groupIndex = 1, MAX_GROUPS do
		for slot = 1, UNITS_PER_GROUP do
			SecureHandlerSetFrameRef(controller, "cell" .. groupIndex .. "-" .. slot, getCell(groupIndex, slot))
		end
	end
end

local function GetLiveCell(groupIndex, slot)
	return ns.groupHeaders[groupIndex]:GetAttribute("child" .. slot)
end

local function GetTestCell(groupIndex, slot)
	return testCells[(groupIndex - 1) * UNITS_PER_GROUP + slot]
end

local function SetCursor(mode, groupIndex, slot)
	SecureHandlerExecute(
		controller,
		("gridMode = %q; cursorGroup = %s; cursorSlot = %s; owner:RunAttribute(%q)"):format(
			mode,
			tostring(groupIndex),
			tostring(slot),
			"UpdateCursor"
		)
	)
end

-- The shown live cell (as { group, slot }) whose unit is `which` ("target",
-- "player"), plus the first shown cell. A secret answer (only in combat)
-- counts as no.
local function FindCell(which)
	local first
	for groupIndex, header in ipairs(ns.groupHeaders) do
		for slot = 1, UNITS_PER_GROUP do
			local cell = header:GetAttribute("child" .. slot)
			local unit = cell and cell:IsShown() and cell:GetAttribute("unit")
			if unit then
				first = first or { groupIndex, slot }
				local isUnit = UnitIsUnit(unit, which)
				if not issecretvalue(isUnit) and isUnit then
					return { groupIndex, slot }, first
				end
			end
		end
	end
	return nil, first
end

-- The live cell the cursor sits on, if it is still shown.
local function CurrentCell()
	local cell = cursor:GetParent()
	local groupIndex, slot = cell:GetAttribute("stevio-group"), cell:GetAttribute("stevio-slot")
	if groupIndex and cell:IsShown() and GetLiveCell(groupIndex, slot) == cell then
		return { groupIndex, slot }
	end
end

-- Out of combat only (it rewrites the snippets' state). The cursor goes to
-- the target's cell when the target is in the group, however it was
-- targeted; otherwise it stays on its cell, or starts on the player's (or the
-- first shown) cell. Positions follow players, not slots: after a roster
-- change the target's cell may be another one.
local function PlaceCursor()
	if testActive then
		return
	end
	local targetCell, first = FindCell("target")
	local cell = targetCell or CurrentCell() or FindCell("player") or first
	local mode = ns.GetGroupLayoutMode(ns.GetHighestUsedGroup())
	if cell then
		SetCursor(mode, cell[1], cell[2])
	else
		SetCursor(mode)
	end
end

-- /sui test has no real units, so secure stand-ins cover the preview cells,
-- all targeting the player; navigation, the cursor and the Tab round trip
-- behave as in a real group.
local function GetOrCreateTestCell(index)
	local cell = testCells[index]
	if not cell then
		cell = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
		cell:RegisterForClicks("AnyUp")
		cell:SetAttribute("type1", "target")
		cell:SetAttribute("unit", "player")
		MarkCell(cell, math.ceil(index / UNITS_PER_GROUP), (index - 1) % UNITS_PER_GROUP + 1)
		testCells[index] = cell
	end
	return cell
end

local function ShowTestCells(previewCells, count, mode)
	for index, previewCell in ipairs(previewCells) do
		local cell = GetOrCreateTestCell(index)
		cell:ClearAllPoints()
		cell:SetAllPoints(previewCell)
		cell:SetFrameLevel(previewCell:GetFrameLevel() + 10)
		cell:SetShown(index <= count)
	end
	testActive = true
	PointCellRefsAt(GetTestCell)
	SetCursor(mode, 1, 1)
end

local function HideTestCells()
	if not testActive then
		return
	end
	for _, cell in ipairs(testCells) do
		cell:Hide()
	end
	testActive = false
	PointCellRefsAt(GetLiveCell)
	PlaceCursor()
end

-- Secure frames can't be shown, hidden or re-referenced in combat.
function ns.OnGroupPreviewChanged(previewCells, count, mode)
	if not controller then
		return
	end
	ns.RunAfterCombat(function()
		if previewCells then
			ShowTestCells(previewCells, count, mode)
		else
			HideTestCells()
		end
	end)
end

-- The headers fill their cells in their own GROUP_ROSTER_UPDATE handler, so
-- the cursor waits a frame for them. In combat the cursor keeps its slot,
-- whose unit may now be someone else, so the border is checked against the
-- target again; the cursor moves once combat ends.
local function RequestReset()
	C_Timer.After(0, function()
		UpdateCursorState()
		ns.RunAfterCombat(PlaceCursor)
	end)
end

-- A group member targeted another way (clicking them in the world, a party
-- targeting key) gets the cursor. Restricted snippets can't compare units,
-- so in combat it only moves once combat ends.
local function OnTargetChanged()
	UpdateCursorState()
	ns.RunAfterCombat(PlaceCursor)
end

function KeyboardHealing:OnEnable()
	if not ns.groupHeaders then
		return
	end

	controller = CreateFrame("Frame", "StevioUI_GridCursor", UIParent, "SecureHandlerBaseTemplate")
	controller:SetAttribute("UpdateCursor", Snippets.UPDATE_CURSOR)
	SecureHandlerSetFrameRef(controller, "cursor", CreateCursor())
	for groupIndex = 1, MAX_GROUPS do
		for slot = 1, UNITS_PER_GROUP do
			MarkCell(GetLiveCell(groupIndex, slot), groupIndex, slot)
		end
	end
	PointCellRefsAt(GetLiveCell)

	local targeter = CreateTargeter()
	for direction, key in pairs(config.keys) do
		SetOverrideBindingClick(controller, false, key, targeter:GetName(), direction)
	end

	ns.RegisterEvent("GROUP_ROSTER_UPDATE", RequestReset)
	ns.RegisterEvent("PLAYER_TARGET_CHANGED", OnTargetChanged)
	RequestReset()
end
