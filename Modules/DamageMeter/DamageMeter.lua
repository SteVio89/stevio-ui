local _, ns = ...

local DamageMeter = ns.RegisterModule("damageMeter", {})
local config = ns.config.damageMeter

-- Edit Mode stores the meter size as the distance from the slider minimum.
local MIN_WIDTH, MIN_HEIGHT = 200, 120

-- The meter sits below the chat and hides with it (#111): with the chat away
-- the left side of the screen is free. It comes back with the chat only if it
-- was hidden for the chat; one Blizzard hid itself (meter turned off in its
-- options) stays hidden.
local meter
local chatHidden = false
local hiddenForChat = false
local applying = false
-- The meter's alpha before it was faded out for a hide that has to wait for
-- the end of combat.
local fadedFrom

local function WantsHidden()
	return config.hideWithChat and chatHidden
end

local function ApplyShown()
	if not meter then
		return
	end
	applying = true
	meter:SetShown(not hiddenForChat)
	if fadedFrom then
		meter:SetAlpha(fadedFrom)
		fadedFrom = nil
	end
	applying = false
end

-- Should the meter be protected (it may hold secure frames), Show/Hide waits
-- for the end of combat; it fades out at once instead, like the corner does.
local function Apply()
	if InCombatLockdown() and meter:IsProtected() then
		applying = true
		if hiddenForChat then
			fadedFrom = fadedFrom or meter:GetAlpha()
			meter:SetAlpha(0)
		elseif fadedFrom then
			meter:SetAlpha(fadedFrom)
			fadedFrom = nil
		end
		applying = false
	end
	ns.RunAfterCombat(ApplyShown)
end

local function Update()
	if not meter then
		return
	end
	if WantsHidden() then
		-- Also when already hidden for the chat: Blizzard showed it again.
		if meter:IsShown() then
			hiddenForChat = true
			Apply()
		end
	elseif hiddenForChat then
		hiddenForChat = false
		Apply()
	end
end

-- Blizzard shows the meter on its own (new session, loading screens) and
-- hides it when it is turned off. Shown while the chat is hidden, it hides
-- again; hidden by Blizzard, it is no longer ours to bring back.
local function Track(frame)
	meter = frame
	local function OnShown(_, shown)
		if applying then
			return
		end
		if shown == false then
			hiddenForChat = false
			return
		end
		Update()
	end
	hooksecurefunc(frame, "Show", OnShown)
	hooksecurefunc(frame, "SetShown", OnShown)
	hooksecurefunc(frame, "Hide", function(self)
		OnShown(self, false)
	end)
	Update()
end

-- The meter is Blizzard's own addon, which may load after ours.
local function FindMeter()
	if not meter and _G.DamageMeter then
		Track(_G.DamageMeter)
	end
	return meter
end

function DamageMeter:OnEnable()
	local Setting = Enum.EditModeDamageMeterSetting
	ns.SetEditModeSystem(Enum.EditModeSystem.DamageMeter, nil, ns.layout.damageMeter, {
		[Setting.FrameWidth] = config.width - MIN_WIDTH,
		[Setting.FrameHeight] = config.height - MIN_HEIGHT,
	})

	if not ns.OnChatVisibility then
		return
	end
	ns.OnChatVisibility(function(hidden)
		chatHidden = hidden
		if FindMeter() then
			Update()
		end
	end)
	if not FindMeter() then
		local function OnAddonLoaded()
			if FindMeter() then
				ns.UnregisterEvent("ADDON_LOADED", OnAddonLoaded)
			end
		end
		ns.RegisterEvent("ADDON_LOADED", OnAddonLoaded)
	end
end
