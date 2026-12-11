local ns = StevioUI

-- Blizzard's bag buttons (backpack, bag slots, key ring) as the island's row
-- below the micro menu. BagsBar itself is an Edit Mode system and stays
-- where Edit Mode puts it (reparenting a system broke bar 1 in #118): only
-- its buttons move into a holder of ours, and the then empty bar is made
-- invisible, keeping its size and place so nothing anchored to it moves.
-- Blizzard keeps laying the buttons out (order, game-rule hidden slots,
-- Edit Mode orientation and padding); its anchor of the backpack onto the
-- bar is redirected onto the holder.
--
-- Like the micro menu's, the holder hangs from UIParent and the island only
-- changes its opacity and whether the buttons take the mouse.

local Bags = {}
ns.NotchBags = Bags

local Layout = ns.NotchLayout

-- BagsBar's children that carry the buttons (BagSlotCluster holds the bag
-- slots); its dividers and Edit Mode selection stay with the bar.
local PARTS = { "MainMenuBarBackpackButton", "BagSlotCluster", "KeyRingButton" }

local holder
local islandShown = false
local rowWidth = 0

local function Adopted()
	return holder ~= nil and MainMenuBarBackpackButton:GetParent() == holder
end

-- ItemButton is its own widget type; checked by name too in case the client
-- doesn't count it as a Button.
local function IsButton(frame)
	return frame:IsObjectType("Button") or frame:IsObjectType("ItemButton")
end

local function BagButtons()
	local buttons = {}
	for _, name in ipairs(PARTS) do
		local part = _G[name]
		if part and IsButton(part) then
			buttons[#buttons + 1] = part
		elseif part then
			for _, child in ipairs({ part:GetChildren() }) do
				if IsButton(child) then
					buttons[#buttons + 1] = child
				end
			end
		end
	end
	return buttons
end

local function ApplyShown()
	if not Adopted() then
		return
	end
	holder:SetAlpha(islandShown and 1 or 0)
	for _, button in ipairs(BagButtons()) do
		button:EnableMouse(islandShown)
	end
end

-- The holder takes the bar's size in the buttons' own units, and its scale
-- is the bar's Edit Mode size times the fit to the row (the buttons no
-- longer inherit the bar's scale). Returns the row's height.
local function Fit()
	if not Adopted() then
		return 0
	end
	local barScale = BagsBar:GetScale()
	local width, height = BagsBar:GetWidth(), BagsBar:GetHeight()
	local scale, rowHeight = Layout.FitRow(rowWidth, width * barScale, height * barScale)
	holder:SetSize(math.max(width, 1), math.max(height, 1))
	if math.abs(holder:GetScale() - scale * barScale) > 0.001 then
		holder:SetScale(scale * barScale)
	end
	return rowHeight
end

-- BagsBar:Layout anchors the backpack onto the bar (the other buttons hang
-- off the backpack); the same point on the holder instead. The hook sits on
-- the button's SetPoint because Blizzard calls Layout through references
-- taken before any addon loads, which a hook on Layout would miss.
local function Anchor(_, _, relativeTo)
	if relativeTo == holder or not Adopted() then
		return
	end
	local point = BagsBar:GetBagButtonAnchorPoints()
	MainMenuBarBackpackButton:ClearAllPoints()
	MainMenuBarBackpackButton:SetPoint(point, holder, point)
end

-- Only C methods on frames that aren't protected; nothing of Blizzard's is
-- called that changes state, nothing written.
local function Adopt()
	if InCombatLockdown() and MainMenuBarBackpackButton:IsProtected() then
		ns.RunAfterCombat(Adopt)
		return
	end
	for _, name in ipairs(PARTS) do
		local part = _G[name]
		if part and part:GetParent() == BagsBar then
			part:SetParent(holder)
		end
	end
	-- Its background art and dividers, now without buttons. Opacity, not
	-- Hide: Blizzard shows and hides the bar itself (vehicles), and Edit Mode
	-- needs it in place.
	BagsBar:SetAlpha(0)
	Anchor()
	Fit()
	ApplyShown()
end

-- `parent` is the island's bags row; the holder follows it.
function Bags.Setup(parent)
	-- A game rule can turn the bags UI off; then Blizzard hides the bar for good.
	if not BagsBar or not MainMenuBarBackpackButton then
		return
	end
	if C_GameRules.IsGameRuleActive(Enum.GameRule.BagsUIDisabled) then
		return
	end
	holder = CreateFrame("Frame", "StevioUI_BagsHolder", UIParent)
	holder:SetFrameStrata("FULLSCREEN_DIALOG")
	holder:SetFrameLevel(parent:GetFrameLevel() + 10)
	holder:SetPoint("TOP", parent, "TOP")
	holder:SetAlpha(0)

	hooksecurefunc(MainMenuBarBackpackButton, "SetPoint", Anchor)
	-- Bags come and go and Edit Mode changes orientation and size.
	BagsBar:HookScript("OnSizeChanged", Fit)
	hooksecurefunc(BagsBar, "SetScale", Fit)
	Adopt()
end

-- Fits the buttons to a row `width` wide; returns the row's height, 0
-- without them (then the row hides).
function Bags.Layout(width)
	rowWidth = width
	return Fit()
end

function Bags.IsAdopted()
	return Adopted()
end

-- The island opened or closed.
function Bags.SetIslandShown(shown)
	islandShown = shown
	ApplyShown()
end
