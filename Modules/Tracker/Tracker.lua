local _, ns = ...

local config = ns.config.tracker
local badgeStyle = ns.config.style.badge

local Tracker = ns.RegisterModule("tracker", {})

local shown = false
local badge, tracker

-- The tracker holds secure quest item buttons, which makes Show/Hide protected
-- in combat: alpha changes at once, the real Show/Hide once combat allows it
-- (ns.ManageShown). The real Show/Hide also waits for our Edit Mode layout:
-- in Blizzard's default position the tracker belongs to the right side's
-- managed frames, and hiding it there from addon code would reorder (and
-- taint) that container, which also lays out action bars.
local function Apply()
	tracker:SetHidden(not shown)
	badge.texture:SetColorTexture(unpack(shown and badgeStyle.shownColor or badgeStyle.hiddenColor))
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
	if not badge then
		return
	end
	shown = not shown
	Apply()
end

local function CreateBadge()
	local button = ns.CreateEdgeBadge("StevioUI_TrackerBadge", ns.layout.trackerBadge, ns.ToggleTracker)
	button.texture = button:CreateTexture(nil, "ARTWORK")
	button.texture:SetAllPoints()
	ns.CreateBorder(button)
	return button
end

local function Place()
	ns.SetEditModeSystem(Enum.EditModeSystem.ObjectiveTracker, nil, ns.LayoutPosition("tracker"), {
		[Enum.EditModeObjectiveTrackerSetting.Height] = ns.EditModeStep(config.height, 400, 10),
	})
end

function Tracker:OnEnable()
	Place()
	-- It hangs below the right edge bars' top, which follows the external defensives.
	ns.OnRightBarsTopChanged(Place)

	-- Blizzard re-shows the tracker on its own (quest updates, layout passes),
	-- which is undone. Once it has content, Blizzard shows it on its own.
	tracker = ns.ManageShown({ ObjectiveTrackerFrame }, {
		waitUntil = ns.OnEditModeLayoutApplied,
		canShow = HasContent,
	})

	badge = CreateBadge()
	shown = config.shownOnLogin
	Apply()
end
