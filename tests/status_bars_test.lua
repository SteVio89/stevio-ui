-- Run with: lua tests/status_bars_test.lua  (from the repo root)
-- stevio-ui-notch/StatusBars: Blizzard's XP and reputation bars fade out through
-- their parent, stop taking the mouse, and come back while Edit Mode is open.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")
_G.issecretvalue = fake.IsSecret

local tick
_G.C_Timer = {
	NewTicker = function(_, fn)
		tick = fn
		return {
			Cancel = function()
				tick = nil
			end,
		}
	end,
}
local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown

local function Frame(children)
	local frame = { shown = true, alpha = 1, mouse = true, wheel = false, children = children or {} }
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
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	function frame:IsProtected()
		return false
	end
	function frame:Hide()
		self.shown = false
	end
	return frame
end

local xpBar = Frame()
local main, secondary = Frame({ xpBar }), Frame()
_G.StatusTrackingBarManager = Frame({ main, secondary })

local callbacks = {}
_G.EventRegistry = {
	RegisterCallback = function(_, event, fn)
		callbacks[event] = fn
	end,
}

local module
local ns = {
	config = {},
	RegisterModule = function(_, m)
		module = m
		return m
	end,
}
loadAddonFile("stevio-ui/Core/Visibility.lua", ns)
loadAddonFile("stevio-ui-notch/StatusBars/Config.lua", ns)
loadAddonFile("stevio-ui-notch/StatusBars/StatusBars.lua", ns)
check(ns.config.statusBars.enabled, "on by default")

module:OnEnable()
-- The containers are Edit Mode systems Blizzard fades itself: their parent
-- fades, nothing is hidden.
check(StatusTrackingBarManager.alpha == 0 and main.alpha == 1, "the parent faded, the containers left alone")
check(StatusTrackingBarManager.shown and main.shown and secondary.shown, "nothing hidden")
check(not xpBar.mouse and not main.mouse, "no tooltips from the invisible bars")

local later = Frame()
table.insert(secondary.children, later)
tick()
check(not later.mouse, "a bar shown later is muted too")

callbacks["EditMode.Enter"]()
check(StatusTrackingBarManager.alpha == 1 and xpBar.mouse and later.mouse, "back in Edit Mode, to be moved")
callbacks["EditMode.Exit"]()
check(StatusTrackingBarManager.alpha == 0 and not xpBar.mouse, "faded again after it")

print("status bars tests passed")
