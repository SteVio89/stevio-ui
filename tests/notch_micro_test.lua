-- Run with: lua tests/notch_micro_test.lua  (from the repo root)
-- Blizzard's micro menu in the notch island (stevio-ui-notch/Notch/Micro.lua): taken
-- into a holder once and again after Blizzard takes it back, shown by
-- opacity and mouse only, and shrunk to the island's row.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.hooksecurefunc = fake.HookSecureFunc
local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown

local function Frame(name)
	local frame = {
		name = name,
		alpha = 1,
		scale = 1,
		width = 1,
		height = 1,
		mouse = true,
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
		-- The game rejects a scale of 0 or below with an error.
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
	function frame:SetPoint(point, relative)
		self.point = { point, relative }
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
		return self.protected == true
	end
	function frame:IsObjectType(kind)
		return kind == (self.kind or "Frame")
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

-- Blizzard's menu and what moves it (MicroMenuContainer.lua,
-- MainMenuBarMicroButtons.lua), reduced to the parent changes.
_G.MicroMenuContainer = Frame("MicroMenuContainer")
local menu = Frame("MicroMenu")
_G.MicroMenu = menu
menu.parent = MicroMenuContainer
local buttons = {}
for index = 1, 3 do
	local button = Frame("Button" .. index)
	button.kind = "Button"
	buttons[index] = button
	menu.children[index] = button
end
local vehicleBar = Frame("OverrideActionBar")
function menu:ResetMicroMenuPosition()
	self:SetParent(MicroMenuContainer)
end
function menu:OverrideMicroMenuPosition(parent)
	self:SetScale(0.85)
	self:SetParent(parent)
end
function _G.MicroMenuBar_ClearFullScreenFrame()
	menu:SetParent(UIParent)
end

local function Mouse()
	for _, button in ipairs(buttons) do
		if button.mouse ~= buttons[1].mouse then
			return "mixed"
		end
	end
	return buttons[1].mouse
end

local ns = { RunAfterCombat = combat.RunAfterCombat }
loadAddonFile("stevio-ui-notch/Notch/Layout.lua", ns)
loadAddonFile("stevio-ui-notch/Notch/Micro.lua", ns)
local Micro = ns.NotchMicro

-- Taken at setup, invisible and without mouse while the island is closed.
local row = Frame("row")
Micro.Setup(row)
local holder = _G.StevioUI_MicroMenuHolder
check(holder and menu.parent == holder and Micro.IsAdopted(), "menu moved into the holder")
check(holder.parent == UIParent, "the holder hangs from UIParent, not the island")
check(menu.point[1] == "TOP" and menu.point[2] == holder, "menu anchored in the holder")
check(holder.alpha == 0 and Mouse() == false, "closed: invisible, no mouse")
check(holder.scale == 1, "full scale before the row has a width")

-- Opening the island shows it by opacity and mouse only.
Micro.SetIslandShown(true)
check(holder.alpha == 1 and Mouse() == true, "open: visible and clickable")
Micro.SetIslandShown(false)
check(holder.alpha == 0 and Mouse() == false, "closed again")

-- Shrunk to the row, never grown.
menu:SetSize(300, 40)
local height = Micro.Layout(200)
check(math.abs(holder.scale - 2 / 3) < 1e-9, "scaled down to the row")
check(holder.width == 300 and holder.height == 40, "holder as large as the menu")
check(math.abs(height - 80 / 3) < 1e-9, "row height at that scale")
height = Micro.Layout(400)
check(holder.scale == 1 and height == 40, "a wide row keeps the size")
-- Blizzard's own scale (Edit Mode size) counts, and a later change refits.
Micro.Layout(200)
menu:SetScale(0.5)
check(holder.width == 150 and holder.scale == 1, "menu scale followed")
menu:SetScale(1)

-- A skinned vehicle takes it to its bar, where it takes clicks; the row hides.
menu:OverrideMicroMenuPosition(vehicleBar)
check(not Micro.IsAdopted() and Mouse() == true, "on the vehicle bar with mouse")
check(Micro.Layout(200) == 0, "no row while it's away")
Micro.SetIslandShown(true)
Micro.SetIslandShown(false)
check(Mouse() == true, "the island leaves it alone while away")
-- Leaving the vehicle puts it back into the container: taken again.
menu:ResetMicroMenuPosition()
check(menu.parent == holder and Mouse() == false, "taken back after the reset")
check(menu.point[2] == holder, "anchored again")

-- After a fullscreen frame Blizzard leaves it on UIParent.
menu:SetParent(MicroMenuContainer)
MicroMenuBar_ClearFullScreenFrame()
check(menu.parent == holder, "taken back after a fullscreen frame")

-- Should the menu ever be protected, it waits for the end of combat.
menu.protected = true
combat.active = true
menu:ResetMicroMenuPosition()
check(menu.parent == MicroMenuContainer, "protected in combat: waits")
combat.End()
check(menu.parent == holder, "taken after combat")

print("notch micro tests passed")
