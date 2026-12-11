-- Run with: lua tests/tracker_test.lua  (from the repo root)
-- The objective tracker toggle: alpha at once, the real Show/Hide only out of
-- combat and only once the tracker left Blizzard's default position; shown
-- while Edit Mode is open.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

-- ObjectiveTrackerFrame with hooks that run after the method, like hooksecurefunc.
local content = { height = 10 }
function content:GetContentsHeight()
	return self.height
end
local tracker = { shown = true, alpha = 1, hooks = {}, modules = { content }, inDefault = true }
function tracker:IsInDefaultPosition()
	return self.inDefault
end
function tracker:SetShown(shown)
	self.shown = shown
	for _, hook in ipairs(self.hooks.SetShown or {}) do
		hook(self, shown)
	end
end
function tracker:Show()
	self:SetShown(true)
end
function tracker:SetAlpha(alpha)
	self.alpha = alpha
end
_G.ObjectiveTrackerFrame = tracker
function _G.hooksecurefunc(object, method, hook)
	object.hooks[method] = object.hooks[method] or {}
	table.insert(object.hooks[method], hook)
end

local editMode = {}
_G.EventRegistry = {
	RegisterCallback = function(_, event, fn)
		editMode[event] = fn
	end,
}

local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown
local module, boundKey
local ns = {
	config = { tracker = { shownOnLogin = false, toggleKey = "-" } },
	BindSessionKey = function(key, command)
		boundKey = key .. "=" .. command
	end,
	RegisterModule = function(_, table)
		module = table
		return table
	end,
	RunAfterCombat = combat.RunAfterCombat,
}
loadAddonFile("stevio-ui/Core/Visibility.lua", ns)
loadAddonFile("stevio-ui-maps/Tracker/Tracker.lua", ns)

-- The key does nothing while the module isn't enabled.
ns.ToggleTracker()
check(tracker.shown and tracker.alpha == 1, "toggle before enabling does nothing")

-- Enabled hidden: in Blizzard's default position only invisible.
module:OnEnable()
check(tracker.alpha == 0 and tracker.shown, "in the default position only invisible")
check(boundKey == "-=STEVIOUI_TOGGLE_TRACKER", "its key bound for the session")
tracker:Show()
check(tracker.alpha == 0 and tracker.shown, "re-shown by Blizzard only fades again")

-- Moved in Edit Mode: really hidden.
tracker.inDefault = false
ns.ToggleTracker()
ns.ToggleTracker()
check(not tracker.shown and tracker.alpha == 0, "hidden once moved")
print("login ok")

-- Edit Mode shows it, so it can be moved; afterwards it hides again.
editMode["EditMode.Enter"]()
check(tracker.shown and tracker.alpha == 1, "shown in Edit Mode")
editMode["EditMode.Exit"]()
check(not tracker.shown and tracker.alpha == 0, "hidden after Edit Mode")
print("edit mode ok")

-- Toggling afterwards.
ns.ToggleTracker()
check(tracker.shown and tracker.alpha == 1, "shown")
ns.ToggleTracker()
check(not tracker.shown and tracker.alpha == 0, "hidden")

-- Blizzard showing it again is undone.
tracker:Show()
check(not tracker.shown and tracker.alpha == 0, "re-shown by Blizzard is hidden again")

-- In combat: alpha now, Show/Hide after combat.
ns.ToggleTracker()
combat.active = true
ns.ToggleTracker()
check(tracker.alpha == 0 and tracker.shown, "in combat only invisible")
combat.End()
check(not tracker.shown, "hidden after combat")
print("toggle ok")

-- Showing an empty tracker is left to Blizzard, which shows it once it has content.
check(not tracker.shown, "hidden")
content.height = 0
ns.ToggleTracker()
check(not tracker.shown and tracker.alpha == 1, "empty tracker not shown")
ns.ToggleTracker()
content.height = 10
ns.ToggleTracker()
check(tracker.shown, "shown with content")
print("empty ok")

print("tracker tests passed")
