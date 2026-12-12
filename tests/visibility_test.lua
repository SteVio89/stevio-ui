-- Run with: lua tests/visibility_test.lua  (from the repo root)
-- stevio-ui/Core/Visibility.lua: ns.ManageShown hides frames by alpha at once and by
-- Show/Hide once combat (and an optional wait) allows it, and undoes
-- Blizzard showing them again.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.hooksecurefunc = fake.HookSecureFunc
_G.issecretvalue = fake.IsSecret

local function Frame(protected)
	local frame = { shown = true, alpha = 1, setShownCalls = 0 }
	function frame:SetShown(shown)
		self.shown = shown
		self.setShownCalls = self.setShownCalls + 1
	end
	function frame:Show()
		self.shown = true
	end
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	function frame:IsProtected()
		return protected
	end
	return frame
end

local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown
local ns = {
	RunAfterCombat = combat.RunAfterCombat,
}
loadAddonFile("stevio-ui/Core/Visibility.lua", ns)

-- Nothing changes before the first SetHidden.
local plain, secure = Frame(false), Frame(true)
local controller = ns.ManageShown({ plain, secure }, { immediate = true })
check(plain.shown and secure.shown and plain.setShownCalls == 0, "untouched at first")
check(controller:IsHidden() == false, "starts shown")

-- Out of combat: hidden at once.
controller:SetHidden(true)
check(not plain.shown and not secure.shown and plain.alpha == 0 and secure.alpha == 0, "hidden")
check(controller:IsHidden(), "remembered")

-- In combat with immediate: the unprotected frame at once, the protected one
-- by alpha and after combat.
controller:SetHidden(false)
combat.active = true
controller:SetHidden(true)
check(not plain.shown and plain.alpha == 0, "unprotected hidden in combat")
check(secure.shown and secure.alpha == 0, "protected only faded in combat")
combat.End()
check(not secure.shown, "protected hidden after combat")
print("immediate ok")

-- Blizzard showing a hidden frame again is undone; while shown it's left alone.
plain:Show()
check(not plain.shown, "re-hidden after Show")
plain:SetShown(true)
check(not plain.shown, "re-hidden after SetShown")
controller:SetHidden(false)
plain:SetShown(false)
check(not plain.shown, "while shown, Blizzard hiding a frame is left alone")
print("reassert ok")

-- Without immediate, every frame waits for the end of combat.
local other = Frame(false)
controller = ns.ManageShown({ other })
combat.active = true
controller:SetHidden(true)
check(other.shown and other.alpha == 0, "waits in combat")
combat.End()
check(not other.shown, "hidden after combat")
print("deferred ok")

-- alphaOnly: while it says so, only the alpha changes.
local inPlace = true
local fadedOnly = Frame(false)
controller = ns.ManageShown({ fadedOnly }, {
	alphaOnly = function()
		return inPlace
	end,
})
controller:SetHidden(true)
check(fadedOnly.shown and fadedOnly.alpha == 0 and fadedOnly.setShownCalls == 0, "only faded")
fadedOnly:Show()
check(fadedOnly.shown and fadedOnly.setShownCalls == 0, "re-show only fades again")
controller:SetHidden(false)
check(fadedOnly.shown and fadedOnly.alpha == 1, "faded in again")
inPlace = false
controller:SetHidden(true)
check(not fadedOnly.shown, "really hidden once moved")
controller:SetHidden(false)
check(fadedOnly.shown and fadedOnly.alpha == 1, "shown again")
print("alpha only ok")

-- canShow: showing leaves a frame alone while it has nothing to show;
-- hiding still hides.
local hasContent = false
local empty = Frame(false)
controller = ns.ManageShown({ empty }, {
	canShow = function()
		return hasContent
	end,
})
controller:SetHidden(true)
check(not empty.shown, "hidden while empty")
controller:SetHidden(false)
check(not empty.shown and empty.alpha == 1, "not shown while empty")
controller:SetHidden(true)
hasContent = true
controller:SetHidden(false)
check(empty.shown, "shown once it has content")
print("can show ok")

-- FadeAndMute: children stop taking the mouse while hidden and get it back
-- once shown. A frame whose mouse state is secret is left alone, and the
-- walk goes on past it.
local function MouseFrame(mouse, wheel, children)
	local frame = { mouse = mouse, wheel = wheel, children = children or {}, alpha = 1, enableCalls = 0 }
	function frame:IsMouseEnabled()
		return self.mouse
	end
	function frame:IsMouseWheelEnabled()
		return self.wheel
	end
	function frame:EnableMouse(value)
		self.mouse = value
		self.enableCalls = self.enableCalls + 1
	end
	function frame:EnableMouseWheel(value)
		self.wheel = value
	end
	function frame:GetChildren()
		return unpack(self.children)
	end
	function frame:IsProtected()
		return false
	end
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	return frame
end
_G.C_Timer = {
	NewTicker = function()
		return { Cancel = function() end }
	end,
}
local secretBar = MouseFrame(fake.Secret(true), fake.Secret(false))
local clickable = MouseFrame(true, false)
local root = MouseFrame(false, false, { secretBar, clickable })
local fader = ns.FadeAndMute(root)
fader:SetHidden(true)
check(root.alpha == 0 and clickable.mouse == false, "muted while hidden")
check(secretBar.enableCalls == 0, "secret mouse state left alone")
fader:SetHidden(false)
check(root.alpha == 1 and clickable.mouse == true and clickable.wheel == false, "mouse back once shown")
check(secretBar.enableCalls == 0, "secret mouse state still left alone")
print("fade and mute ok")

print("visibility tests passed")
