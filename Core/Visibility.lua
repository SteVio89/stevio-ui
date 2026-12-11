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
-- - alphaOnly(frame): while it returns true, only the alpha changes and the
--   real Show/Hide is left out, e.g. for a frame in Blizzard's default
--   position, where hiding it from addon code would reorder (and taint) the
--   container laying it out.
-- - canShow(frame): when it returns false, showing leaves the frame as it is
--   instead of showing it, for a frame Blizzard itself keeps hidden while
--   it has nothing to show. Hiding always hides.
function ns.ManageShown(frames, opts)
	opts = opts or {}
	local hidden, applying = false, false

	local function SetFrameShown(frame)
		if opts.alphaOnly and opts.alphaOnly(frame) then
			return
		end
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
			if opts.immediate and not (InCombatLockdown() and frame:IsProtected()) then
				SetFrameShown(frame)
			end
		end
		applying = false
		ns.RunAfterCombat(ApplyShown)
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

	local controller = {}
	function controller.SetHidden(_, value)
		hidden = value and true or false
		Apply()
	end
	function controller.IsHidden()
		return hidden
	end
	return controller
end
