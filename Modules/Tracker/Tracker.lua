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

function Tracker:OnEnable()
	ns.SetEditModeSystem(Enum.EditModeSystem.ObjectiveTracker, nil, ns.LayoutPosition("tracker"), {
		[Enum.EditModeObjectiveTrackerSetting.Height] = ns.EditModeStep(config.height, 400, 10),
	})

	-- Blizzard re-shows the tracker on its own (quest updates, layout passes),
	-- which is undone.
	tracker = ns.ManageShown({ ObjectiveTrackerFrame }, { waitUntil = ns.OnEditModeLayoutApplied })

	badge = CreateBadge()
	shown = config.shownOnLogin
	Apply()
end
