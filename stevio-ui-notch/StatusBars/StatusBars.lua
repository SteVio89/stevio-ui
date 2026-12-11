local ns = StevioUI

local StatusBars = ns.RegisterModule("statusBars", {})

-- Blizzard's XP and reputation bars aren't needed: the notch shows both. Each
-- sits in its own container, an Edit Mode system the player may have snapped
-- other frames to, and Blizzard fades those containers in and out itself. So
-- their shared parent, StatusTrackingBarManager (a plain frame whose alpha
-- Blizzard leaves alone), is faded out instead; the containers keep their
-- place and stay shown for Edit Mode. While Edit Mode is open they come back,
-- so they can still be picked and moved.

function StatusBars:OnEnable()
	local manager = _G.StatusTrackingBarManager
	if not manager then
		return
	end
	local fader = ns.FadeAndMute(manager)
	fader:SetHidden(true)
	if EventRegistry then
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			fader:SetHidden(false)
		end, StatusBars)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			fader:SetHidden(true)
		end, StatusBars)
	end
end
