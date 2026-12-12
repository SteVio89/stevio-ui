-- Run with: lua tests/player_frame_test.lua  (from the repo root)
-- stevio-ui-notch/PlayerFrame: Blizzard's player frame keeps only its portrait. The
-- bars, the frame art, name, level and the class resources under it turn
-- invisible (and stay so when Blizzard sets their alpha again); PlayerFrame
-- itself and the portrait are left alone.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")
_G.issecretvalue = fake.IsSecret

_G.hooksecurefunc = fake.HookSecureFunc
_G.C_Timer = {
	NewTicker = function()
		return { Cancel = function() end }
	end,
}
local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown

local function Region()
	local region = { alpha = 1 }
	function region:SetAlpha(alpha)
		self.alpha = alpha
	end
	return region
end

local function Frame(children)
	local frame = Region()
	frame.mouse, frame.wheel, frame.children = true, false, children or {}
	function frame:GetChildren()
		return unpack(self.children)
	end
	function frame:IsMouseEnabled()
		return self.mouse
	end
	function frame:IsMouseWheelEnabled()
		return self.wheel
	end
	function frame:EnableMouse(on)
		self.mouse = on
	end
	function frame:EnableMouseWheel(on)
		self.wheel = on
	end
	function frame:IsProtected()
		return false
	end
	return frame
end

local healthBar = Frame()
local main = Frame()
main.HealthBarsContainer = Frame({ healthBar })
main.ManaBarArea = Frame()
main.StatusTexture = Region()
local container = Frame()
container.FrameTexture = Region()
container.PlayerPortrait = Region()
local playerFrame = Frame({ container, main })
playerFrame.PlayerFrameContainer = container
playerFrame.PlayerFrameContent = { PlayerFrameContentMain = main }
_G.PlayerFrame = playerFrame
_G.PlayerName, _G.PlayerLevelText = Region(), Region()
local comboPoints = Frame()
_G.PlayerFrameBottomManagedFramesContainer = Frame({ comboPoints })

local module
local ns = {
	config = {},
	RegisterModule = function(_, m)
		module = m
		return m
	end,
}
loadAddonFile("stevio-ui/Core/Visibility.lua", ns)
loadAddonFile("stevio-ui-notch/PlayerFrame/Config.lua", ns)
loadAddonFile("stevio-ui-notch/PlayerFrame/PlayerFrame.lua", ns)
check(ns.config.playerFrame.enabled, "on by default")

module:OnEnable()
check(main.HealthBarsContainer.alpha == 0 and main.ManaBarArea.alpha == 0, "health and mana bars invisible")
check(not healthBar.mouse, "the invisible health bar takes no mouse")
check(container.FrameTexture.alpha == 0 and main.StatusTexture.alpha == 0, "frame art and glow invisible")
check(PlayerName.alpha == 0 and PlayerLevelText.alpha == 0, "name and level invisible")
check(PlayerFrameBottomManagedFramesContainer.alpha == 0 and not comboPoints.mouse, "class resources invisible")
check(playerFrame.alpha == 1 and playerFrame.mouse, "PlayerFrame itself untouched: it keeps its clicks")
check(container.PlayerPortrait.alpha == 1 and container.alpha == 1, "the portrait stays")

main.StatusTexture:SetAlpha(0.6)
check(main.StatusTexture.alpha == 0, "Blizzard's pulsing glow stays invisible")
main.ManaBarArea:SetAlpha(1)
check(main.ManaBarArea.alpha == 0, "a bar Blizzard shows again stays invisible")

print("player frame tests passed")
