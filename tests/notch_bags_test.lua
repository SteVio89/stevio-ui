-- Run with: lua tests/notch_bags_test.lua  (from the repo root)
-- Blizzard's bag buttons in the notch island (stevio-ui-notch/Notch/Bags.lua):
-- the buttons move into a holder, the Edit Mode bar itself stays put but
-- invisible, Blizzard's anchor onto the bar is redirected, and the row is
-- shown by opacity and mouse only.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.hooksecurefunc = fake.HookSecureFunc
local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown
local bagsDisabled = false
_G.Enum = { GameRule = { BagsUIDisabled = 1 } }
_G.C_GameRules = {
	IsGameRuleActive = function()
		return bagsDisabled
	end,
}

local function Frame(name, kind)
	local frame = {
		name = name,
		kind = kind or "Frame",
		alpha = 1,
		scale = 1,
		width = 1,
		height = 1,
		mouse = true,
		shown = true,
		scripts = {},
		children = {},
	}
	function frame:SetParent(parent)
		self.parent = parent
	end
	function frame:GetParent()
		return self.parent
	end
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	function frame:SetScale(scale)
		assert(scale > 0, "SetScale: scale must be > 0")
		self.scale = scale
	end
	function frame:GetScale()
		return self.scale
	end
	function frame:SetSize(width, height)
		self.width, self.height = width, height
		if self.scripts.OnSizeChanged then
			self.scripts.OnSizeChanged(self, width, height)
		end
	end
	function frame:GetWidth()
		return self.width
	end
	function frame:GetHeight()
		return self.height
	end
	function frame:ClearAllPoints()
		self.point = nil
	end
	function frame:SetPoint(point, relative, relativePoint)
		self.point = { point, relative, relativePoint }
	end
	function frame:SetFrameStrata() end
	function frame:SetFrameLevel() end
	function frame:GetFrameLevel()
		return 1
	end
	function frame:EnableMouse(enabled)
		self.mouse = enabled
	end
	function frame:IsProtected()
		return false
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:Hide()
		self.shown = false
	end
	function frame:IsObjectType(objectType)
		return objectType == self.kind or (objectType == "Button" and self.kind == "ItemButton")
	end
	function frame:GetChildren()
		return unpack(self.children)
	end
	function frame:HookScript(script, fn)
		self.scripts[script] = fn
	end
	return frame
end

_G.UIParent = Frame("UIParent")
_G.CreateFrame = function(_, name, parent)
	local frame = Frame(name)
	frame.parent = parent
	if name then
		_G[name] = frame
	end
	return frame
end

-- Blizzard's bar (MainMenuBarBagButtons.xml, BagsBar.lua), reduced to the
-- parents and the backpack's anchor.
local bar = Frame("BagsBar")
_G.BagsBar = bar
bar.direction = "left"
local backpack = Frame("MainMenuBarBackpackButton", "ItemButton")
local cluster = Frame("BagSlotCluster")
local keyRing = Frame("KeyRingButton", "ItemButton")
local slots = {}
for index = 1, 4 do
	slots[index] = Frame("CharacterBag" .. index .. "Slot", "ItemButton")
	slots[index].parent = cluster
	cluster.children[index] = slots[index]
end
local divider = Frame(nil)
for _, part in ipairs({ backpack, cluster, keyRing, divider }) do
	part.parent = bar
end
_G.MainMenuBarBackpackButton, _G.BagSlotCluster, _G.KeyRingButton = backpack, cluster, keyRing
function bar:GetBagButtonAnchorPoints()
	if self.direction == "left" then
		return "RIGHT", "LEFT", -2, 0
	end
	return "BOTTOM", "TOP", 0, 2
end
function bar:Layout()
	self:SetSize(200, 45)
	local point = self:GetBagButtonAnchorPoints()
	backpack:ClearAllPoints()
	backpack:SetPoint(point, self, point)
end
bar:Layout()

local function Buttons()
	local buttons = { backpack, keyRing }
	for _, slot in ipairs(slots) do
		buttons[#buttons + 1] = slot
	end
	return buttons
end
local function Mouse()
	local buttons = Buttons()
	for _, button in ipairs(buttons) do
		if button.mouse ~= buttons[1].mouse then
			return "mixed"
		end
	end
	return buttons[1].mouse
end

local ns = { RunAfterCombat = combat.RunAfterCombat }
loadAddonFile("stevio-ui-notch/Notch/Layout.lua", ns)
loadAddonFile("stevio-ui-notch/Notch/Bags.lua", ns)
local Bags = ns.NotchBags

local row = Frame("row")
Bags.Setup(row)
local holder = _G.StevioUI_BagsHolder
check(holder and holder.parent == UIParent, "the holder hangs from UIParent, not the island")
check(Bags.IsAdopted(), "adopted")
check(backpack.parent == holder and cluster.parent == holder and keyRing.parent == holder, "buttons moved")
check(divider.parent == bar, "the dividers stay with the bar")
check(bar.parent == nil and bar.shown and bar.alpha == 0, "the bar stays where it is, invisible")
check(backpack.point[1] == "RIGHT" and backpack.point[2] == holder, "backpack anchored in the holder")
check(holder.width == 200 and holder.height == 45, "holder as large as the bar")
check(holder.alpha == 0 and Mouse() == false, "closed: invisible, no mouse")

Bags.SetIslandShown(true)
check(holder.alpha == 1 and Mouse() == true, "open: visible and clickable")
Bags.SetIslandShown(false)
check(holder.alpha == 0 and Mouse() == false, "closed again")

-- Blizzard lays the bar out again (bag added, Edit Mode orientation): the
-- backpack lands in the holder again, at the bar's new point.
bar.direction = "up"
bar:Layout()
check(backpack.point[1] == "BOTTOM" and backpack.point[2] == holder, "relayout redirected")

-- Shrunk to the row, never grown; the bar's Edit Mode size counts.
check(math.abs(Bags.Layout(100) - 22.5) < 1e-9, "row height when shrunk")
check(math.abs(holder.scale - 0.5) < 1e-9, "scaled down to the row")
check(Bags.Layout(400) == 45 and holder.scale == 1, "a wide row keeps the size")
bar:SetScale(0.8)
check(math.abs(holder.scale - 0.8) < 1e-9, "Edit Mode size followed")
check(math.abs(Bags.Layout(400) - 36) < 1e-9, "row height at that size")

-- With the bags UI turned off by a game rule nothing moves.
_G.StevioUI_BagsHolder = nil
bagsDisabled = true
backpack.parent = bar
loadAddonFile("stevio-ui-notch/Notch/Bags.lua", ns)
ns.NotchBags.Setup(Frame("row"))
check(_G.StevioUI_BagsHolder == nil and backpack.parent == bar, "bags UI off: left alone")
check(ns.NotchBags.Layout(300) == 0 and not ns.NotchBags.IsAdopted(), "no row")

print("notch bags tests passed")
