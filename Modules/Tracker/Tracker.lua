local _, ns = ...

local config = ns.config.tracker

local Tracker = ns.RegisterModule("tracker", {})

-- Blizzard's objective tracker, shown and hidden by key. Where it sits is the
-- player's choice in Edit Mode.
local shown = false
local tracker

-- The tracker holds secure quest item buttons, which makes Show/Hide protected
-- in combat: alpha changes at once, the real Show/Hide once combat allows it
-- (ns.ManageShown). Moved anywhere in Edit Mode, it really hides. In
-- Blizzard's default position it belongs to the right side's managed frames:
-- hiding it there from addon code would lay out that container (with the
-- right action bars) as ours and could block Blizzard's own layout of it in
-- a later fight. There it only fades out (and still takes clicks).
local function InDefaultPosition(frame)
	return frame.IsInDefaultPosition == nil or frame:IsInDefaultPosition() ~= false
end

-- Blizzard hides the tracker itself while no module has anything to show
-- (outside Edit Mode); showing it then would leave an empty header until its
-- next layout pass. Read only: running Blizzard's update from here would taint.
local function HasContent(frame)
	if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then
		return true
	end
	for _, module in ipairs(frame.modules or {}) do
		if (module:GetContentsHeight() or 0) > 0 then
			return true
		end
	end
	return false
end

-- Bound to a key even while the module is off; then there is nothing to toggle.
function ns.ToggleTracker()
	if not tracker then
		return
	end
	shown = not shown
	tracker:SetHidden(not shown)
end

function Tracker:OnEnable()
	-- Blizzard re-shows the tracker on its own (quest updates, layout passes),
	-- which is undone. Once it has content, Blizzard shows it on its own.
	tracker = ns.ManageShown({ ObjectiveTrackerFrame }, {
		alphaOnly = InDefaultPosition,
		canShow = HasContent,
	})
	shown = config.shownOnLogin
	tracker:SetHidden(not shown)
	-- In Edit Mode it shows whatever the key says, so it can be picked and moved.
	if EventRegistry then
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			tracker:SetHidden(false)
		end, Tracker)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			tracker:SetHidden(not shown)
		end, Tracker)
	end
	ns.BindSessionKey(ns.config.keys.tracker, "STEVIOUI_TOGGLE_TRACKER")
end
