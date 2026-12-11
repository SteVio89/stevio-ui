local ns = StevioUI

-- Blizzard's micro menu (character, spellbook, ..., game menu) as the
-- island's last row. The menu frame itself moves into a holder of ours, so
-- Blizzard's own grid, order, game-rule hidden buttons and notifications keep
-- working; Blizzard supports a foreign parent (MicroMenuContainer's Layout and
-- MicroMenu's AnchorToMenuContainer leave the menu alone then).
--
-- The holder hangs from UIParent, not from the island: the island shows and
-- hides on every hover, and showing or hiding the menu from our code would
-- run the buttons' OnShow/OnHide (MicroMenuContainer:Layout and more) as
-- ours. The island only changes the holder's opacity and whether the buttons
-- take the mouse, which is allowed in combat (the buttons aren't secure).

local Micro = {}
ns.NotchMicro = Micro

local Layout = ns.NotchLayout

local holder, row
local islandShown = false
-- The row width the menu was last fitted to.
local rowWidth = 0

local function Adopted()
	return holder ~= nil and MicroMenu:GetParent() == holder
end

local function MenuButtons()
	local buttons = {}
	for _, child in ipairs({ MicroMenu:GetChildren() }) do
		if child:IsObjectType("Button") then
			buttons[#buttons + 1] = child
		end
	end
	return buttons
end

-- Wherever Blizzard put the menu meanwhile (on a vehicle bar), its buttons
-- take the mouse; in the island only while it is open.
local function ApplyShown()
	if not holder then
		return
	end
	holder:SetAlpha(islandShown and 1 or 0)
	local mouse = islandShown or not Adopted()
	for _, button in ipairs(MenuButtons()) do
		button:EnableMouse(mouse)
	end
end

-- Sizes the holder to the menu and scales it down to the row (scales
-- multiply, so Blizzard's own scale on the menu is never fought). Returns
-- the row's height.
local function Fit()
	if not Adopted() then
		return 0
	end
	local menuScale = MicroMenu:GetScale()
	local width, height = MicroMenu:GetWidth() * menuScale, MicroMenu:GetHeight() * menuScale
	local scale, rowHeight = Layout.MicroRow(rowWidth, width, height)
	holder:SetSize(math.max(width, 1), math.max(height, 1))
	if math.abs(holder:GetScale() - scale) > 0.001 then
		holder:SetScale(scale)
	end
	return rowHeight
end

-- Takes the menu (again): at login and whenever Blizzard has put it back
-- into its Edit Mode container (vehicle exit, end of a pet battle) or onto
-- UIParent (after a fullscreen frame). Only C methods on a frame that isn't
-- protected; nothing of Blizzard's is called or written.
local function Adopt()
	if not holder or Adopted() then
		return
	end
	if InCombatLockdown() and MicroMenu:IsProtected() then
		ns.RunAfterCombat(Adopt)
		return
	end
	MicroMenu:SetParent(holder)
	MicroMenu:ClearAllPoints()
	MicroMenu:SetPoint("TOP", holder, "TOP")
	Fit()
	ApplyShown()
end

-- `parent` is the island's micro row; the holder follows it.
function Micro.Setup(parent)
	row = parent
	-- Shown all the time (at no opacity while the island is closed), so
	-- moving the menu into it shows or hides nothing.
	holder = CreateFrame("Frame", "StevioUI_MicroMenuHolder", UIParent)
	holder:SetFrameStrata("FULLSCREEN_DIALOG")
	holder:SetFrameLevel(row:GetFrameLevel() + 10)
	holder:SetPoint("TOP", row, "TOP")
	holder:SetAlpha(0)

	Adopt()
	hooksecurefunc(MicroMenu, "ResetMicroMenuPosition", Adopt)
	if MicroMenuBar_ClearFullScreenFrame then
		hooksecurefunc("MicroMenuBar_ClearFullScreenFrame", Adopt)
	end
	-- A skinned vehicle or a pet battle puts the menu on its own bar (smaller,
	-- in two lines) until Blizzard resets it; there it takes clicks.
	hooksecurefunc(MicroMenu, "OverrideMicroMenuPosition", ApplyShown)
	-- Buttons come and go with game rules, and Edit Mode sets the menu's size.
	MicroMenu:HookScript("OnSizeChanged", Fit)
	hooksecurefunc(MicroMenu, "SetScale", Fit)
end

-- Fits the menu to a row `width` wide; returns the row's height, 0 while the
-- menu is elsewhere (then the row hides).
function Micro.Layout(width)
	rowWidth = width
	return Fit()
end

-- Whether the menu is in the island (not on a vehicle bar).
function Micro.IsAdopted()
	return Adopted()
end

-- The island opened or closed.
function Micro.SetIslandShown(shown)
	islandShown = shown
	ApplyShown()
end
