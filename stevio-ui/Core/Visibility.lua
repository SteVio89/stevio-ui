local _, ns = ...

-- Hiding Blizzard frames on demand (the maps, the objective tracker) while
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

-- Fades `root` out instead of hiding it, for frames that must keep their
-- place (an Edit Mode system: hiding it from addon code breaks the snaps of
-- the frames snapped to it) or whose own scripts shouldn't run from addon
-- code. Returns a controller with :SetHidden(hidden).
--
-- While hidden, root and everything in it stops taking the mouse (tooltips,
-- clicks); again every `interval` seconds (default 1), for parts that come
-- later (other addons' pins). Parts that left it meanwhile get the mouse back.
-- Frames that are protected keep the mouse in combat, and so do frames whose
-- mouse state is secret (the player frame's health bar while its values
-- are): what to give back later can't be read.
--
-- `opts`:
-- - interval: seconds between the re-mutes.
-- - onHide(), onShow(): run as it hides (and each re-mute) and as it shows.
function ns.FadeAndMute(root, opts)
	opts = opts or {}
	local muted = {}
	local ticker
	local function Mute(frame)
		if muted[frame] or (frame:IsProtected() and InCombatLockdown()) then
			return
		end
		local mouse, wheel = frame:IsMouseEnabled(), frame:IsMouseWheelEnabled()
		if issecretvalue(mouse) or issecretvalue(wheel) then
			return
		end
		if mouse or wheel then
			muted[frame] = { mouse, wheel }
			frame:EnableMouse(false)
			frame:EnableMouseWheel(false)
		end
	end
	local function Unmute(frame)
		local was = muted[frame]
		if was and not (frame:IsProtected() and InCombatLockdown()) then
			frame:EnableMouse(was[1])
			frame:EnableMouseWheel(was[2])
			muted[frame] = nil
		end
	end
	local function Walk(frame, inside)
		for _, child in ipairs({ frame:GetChildren() }) do
			inside[child] = true
			Mute(child)
			Walk(child, inside)
		end
	end
	local function MuteAll()
		if opts.onHide then
			opts.onHide()
		end
		local inside = { [root] = true }
		Mute(root)
		Walk(root, inside)
		for frame in pairs(muted) do
			if not inside[frame] then
				Unmute(frame)
			end
		end
	end
	local controller = {}
	function controller.SetHidden(_, hidden)
		root:SetAlpha(hidden and 0 or 1)
		if hidden then
			MuteAll()
			ticker = ticker or C_Timer.NewTicker(opts.interval or 1, MuteAll)
			return
		end
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
		if opts.onShow then
			opts.onShow()
		end
		for frame in pairs(muted) do
			Unmute(frame)
		end
	end
	return controller
end
