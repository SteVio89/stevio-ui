local _, ns = ...

local DamageMeter = ns.RegisterModule("damageMeter", {})
local config = ns.config.damageMeter

-- Edit Mode stores the meter size as the distance from the slider minimum.
local MIN_WIDTH, MIN_HEIGHT = 200, 120

-- Layout.lua's position holds for the chat's default size: 300 high at y -10,
-- the toasts (4 + 63) below it. A taller or shorter chat moves the meter
-- along (#171); like the chat's size, after a reload.
local DEFAULT_CHAT_BOTTOM = 10 + 300 + 4 + 63

local function Position()
	local chat = ns.config.chat
	local bottom = -(ns.layout.chat.y or 0) + chat.height + chat.alertGap + chat.alertHeight
	local placed = {}
	for key, value in pairs(ns.layout.damageMeter) do
		placed[key] = value
	end
	placed.y = (placed.y or 0) - (bottom - DEFAULT_CHAT_BOTTOM)
	return placed
end

-- The meter sits below the chat and hides with it (#111): with the chat away
-- the left side of the screen is free. It comes back with the chat only if it
-- was hidden for the chat; one Blizzard hid itself (meter turned off in its
-- options, its visibility setting) stays hidden.
local meter
local chatHidden = false
local hiddenForChat = false
local applying = false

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
-- code from ours.
local function ApplyShown()
	applying = true
	if hiddenForChat then
		meter:Hide()
	elseif not meter.ShouldBeShown or meter:ShouldBeShown() then
		meter:Show()
	end
	applying = false
end

-- Blizzard's meter holds no secure frames, so it shows and hides at once,
-- in combat too (#168). Should it ever be protected, Show/Hide waits for the
-- end of combat instead of being blocked.
local function Apply()
	if InCombatLockdown() and meter:IsProtected() then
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
		if meter:IsShown() then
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
	local Setting = Enum.EditModeDamageMeterSetting
	ns.SetEditModeSystem(Enum.EditModeSystem.DamageMeter, nil, Position(), {
		[Setting.FrameWidth] = ns.EditModeStep(Clamp(config.width, MIN_WIDTH, 600), MIN_WIDTH, 1),
		[Setting.FrameHeight] = ns.EditModeStep(Clamp(config.height, MIN_HEIGHT, 400), MIN_HEIGHT, 1),
	})

	ns.OnChatVisibility(function(hidden)
		chatHidden = hidden
		Update()
	end)
	EventUtil.ContinueOnAddOnLoaded("Blizzard_DamageMeter", FindMeter)
end
