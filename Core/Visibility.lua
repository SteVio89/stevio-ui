local _, ns = ...

-- Hiding Blizzard frames on demand (the corner, the objective tracker) while
-- Blizzard keeps showing them on its own. Kept free of frame creation, so
-- the modules' tests can load it; tests/visibility_test.lua checks it.

-- Takes over showing and hiding `frames`, returning a controller with
-- :SetHidden(hidden) and :IsHidden(). Frames start as they are; nothing
-- changes until the first SetHidden.
--
-- Show/Hide of a frame holding secure buttons is protected in combat. Alpha
-- never is, so it changes at once and the real Show/Hide follows through
-- ns.RunAfterCombat. Blizzard showing a hidden frame again (Show or
-- SetShown) is undone the same way.
--
-- `opts`:
-- - immediate: frames that are not protected show and hide at once even in
--   combat, instead of waiting with the others.
-- - waitUntil(ready): the real Show/Hide waits until `ready` is called (only
--   alpha changes until then), e.g. ns.OnEditModeLayoutApplied for a frame
--   that must leave Blizzard's default position first. It is called with
--   the first SetHidden.
-- - canShow(frame): when it returns false, showing leaves the frame as it is
--   instead of showing it, for a frame Blizzard itself keeps hidden while
--   it has nothing to show. Hiding always hides.
function ns.ManageShown(frames, opts)
	opts = opts or {}
	local hidden, applying = false, false
	local ready = not opts.waitUntil

	local function SetFrameShown(frame)
		if hidden or not opts.canShow or opts.canShow(frame) then
			frame:SetShown(not hidden)
		end
	end

	local function ApplyShown()
		applying = true
		for _, frame in ipairs(frames) do
			SetFrameShown(frame)
		end
		applying = false
	end

	local function Apply()
		applying = true
		for _, frame in ipairs(frames) do
			frame:SetAlpha(hidden and 0 or 1)
			if ready and opts.immediate and not (InCombatLockdown() and frame:IsProtected()) then
				SetFrameShown(frame)
			end
		end
		applying = false
		if ready then
			ns.RunAfterCombat(ApplyShown)
		end
	end

	local function Reassert()
		if hidden and not applying then
			Apply()
		end
	end
	for _, frame in ipairs(frames) do
		hooksecurefunc(frame, "Show", Reassert)
		hooksecurefunc(frame, "SetShown", Reassert)
	end

	-- Registered with the first SetHidden, so the real Show/Hide that follows
	-- `ready` already knows the wanted state.
	local waiting = false
	local function Wait()
		if opts.waitUntil and not waiting then
			waiting = true
			opts.waitUntil(function()
				ready = true
				ns.RunAfterCombat(ApplyShown)
			end)
		end
	end

	local controller = {}
	function controller.SetHidden(_, value)
		hidden = value and true or false
		Apply()
		Wait()
	end
	function controller.IsHidden()
		return hidden
	end
	return controller
end
