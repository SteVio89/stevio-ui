-- Run with: lua tests/visibility_test.lua  (from the repo root)
-- Core/Visibility.lua: ns.ManageShown hides frames by alpha at once and by
-- Show/Hide once combat (and an optional wait) allows it, and undoes
-- Blizzard showing them again.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- Hooks run after the hooked method, like the client's.
_G.hooksecurefunc = function(frame, method, hook)
	local original = frame[method]
	frame[method] = function(...)
		original(...)
		hook(...)
	end
end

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

local inCombat, queued = false, {}
_G.InCombatLockdown = function()
	return inCombat
end
local function EndCombat()
	inCombat = false
	local pending = queued
	queued = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end
local ns = {
	RunAfterCombat = function(fn)
		if inCombat then
			for _, queuedFn in ipairs(queued) do
				if queuedFn == fn then
					return
				end
			end
			queued[#queued + 1] = fn
		else
			fn()
		end
	end,
}
loadAddonFile("Core/Visibility.lua", ns)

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
inCombat = true
controller:SetHidden(true)
check(not plain.shown and plain.alpha == 0, "unprotected hidden in combat")
check(secure.shown and secure.alpha == 0, "protected only faded in combat")
EndCombat()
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
inCombat = true
controller:SetHidden(true)
check(other.shown and other.alpha == 0, "waits in combat")
EndCombat()
check(not other.shown, "hidden after combat")
print("deferred ok")

-- waitUntil: only alpha until ready, registered with the first SetHidden.
local ready
local waited = Frame(false)
controller = ns.ManageShown({ waited }, {
	waitUntil = function(fn)
		ready = fn
	end,
})
check(ready == nil, "not registered before the first SetHidden")
controller:SetHidden(true)
check(waited.shown and waited.alpha == 0 and waited.setShownCalls == 0, "only faded before ready")
waited:Show()
check(waited.shown and waited.setShownCalls == 0, "re-show before ready only fades again")
ready()
check(not waited.shown, "hidden once ready")
controller:SetHidden(false)
check(waited.shown and waited.alpha == 1, "shown again")
print("wait until ok")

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

print("visibility tests passed")
