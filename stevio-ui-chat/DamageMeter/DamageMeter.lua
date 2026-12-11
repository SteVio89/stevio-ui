local ns = StevioUI

local DamageMeter = ns.RegisterModule("damageMeter", {})
local config = ns.config.damageMeter

-- Blizzard's damage meter, wherever and however the player set it up in
-- Edit Mode; this only hides it while the chat is hidden.

-- The meter hides with the chat (#111), so one key shows and hides both. It comes back with the chat only if it
-- was hidden for the chat; one Blizzard hid itself (meter turned off in its
-- options, its visibility setting) stays hidden.
local meter
local chatHidden = false
local hiddenForChat = false
local applying = false
-- A show waiting for the end of combat (see Apply).
local showPending = false

local function WantsHidden()
	-- Edit Mode shows the meter to place and set it up, whatever the chat
	-- does (#170); leaving it shows the meter again, which hides it anew.
	if meter.IsEditing and meter:IsEditing() then
		return false
	end
	return config.hideWithChat and chatHidden
end

-- Back with the chat, the meter shows only where Blizzard's own rules (its
-- option, its visibility setting, Edit Mode) want it (#169). ShouldBeShown
-- only reads them; UpdateShownState would also run Blizzard's session timer
-- code from ours. Both are read when this runs, so a call that waited for the
-- end of combat does what is right by then.
local function ApplyShown()
	showPending = false
	applying = true
	if hiddenForChat then
		meter:Hide()
	elseif not meter.ShouldBeShown or meter:ShouldBeShown() then
		meter:Show()
	end
	applying = false
end

-- Blizzard's meter holds no secure frames, so it hides at once, in combat
-- too (#168). Showing it from our code in combat would run its session
-- windows' OnShow -> Refresh tainted, which compares secret session values
-- (duration, names) and fails, so the show waits for the end of combat. A
-- protected meter waits in both directions.
local function Apply()
	if InCombatLockdown() and (meter:IsProtected() or not hiddenForChat) then
		showPending = not hiddenForChat
		ns.RunAfterCombat(ApplyShown)
	else
		ApplyShown()
	end
end

local function Update()
	if not meter then
		return
	end
	if WantsHidden() then
		-- Also when already hidden for the chat: Blizzard showed it again.
		-- Still hidden with its show waiting for the end of combat: that show
		-- is called off.
		if meter:IsShown() or showPending then
			hiddenForChat = true
			Apply()
		end
	elseif hiddenForChat then
		hiddenForChat = false
		Apply()
	end
end

-- Blizzard shows the meter on its own (new session, combat, Edit Mode) and
-- hides it when it is turned off. Shown while the chat is hidden, it hides
-- again; hidden by Blizzard, it is no longer ours to bring back. Its SetShown
-- goes through Show and Hide (EditModeSystemMixin:SetShownOverride), so
-- those two hooks see every change. Methods, not OnShow/OnHide scripts:
-- OnHide also runs when Alt-Z hides UIParent, which isn't Blizzard turning
-- the meter off.
local function Track(frame)
	meter = frame
	hooksecurefunc(frame, "Show", function()
		if not applying then
			Update()
		end
	end)
	hooksecurefunc(frame, "Hide", function()
		if not applying then
			hiddenForChat = false
		end
	end)
	Update()
end

-- The meter is Blizzard's own addon, which may load after ours.
local function FindMeter()
	if not meter and _G.DamageMeter then
		Track(_G.DamageMeter)
	end
end

function DamageMeter:OnEnable()
	ns.OnChatVisibility(function(hidden)
		chatHidden = hidden
		Update()
	end)
	EventUtil.ContinueOnAddOnLoaded("Blizzard_DamageMeter", FindMeter)
end
