local _, ns = ...

local DamageMeter = ns.RegisterModule("damageMeter", {})
local config = ns.config.damageMeter

-- Blizzard's limits of the Edit Mode settings written (minimum, maximum,
-- step; EditModeSettingDisplayInfo.lua). Edit Mode stores each value as steps
-- above the minimum.
local LIMITS = {
	width = { 200, 600, 1 },
	height = { 120, 400, 1 },
	barHeight = { 15, 40, 1 },
	padding = { 2, 10, 1 },
	textSize = { 50, 150, 10 },
	backgroundAlpha = { 0, 100, 1 },
}

local function Step(value, limits)
	local minimum, maximum, step = unpack(limits)
	return math.floor(ns.EditModeStep(Clamp(value, minimum, maximum), minimum, step) + 0.5)
end

-- As wide as the chat above it, so the left column lines up (Step caps it
-- at Blizzard's 600). The chat module's own width, also when it is off.
local function Width()
	local chat = ns.ChatInternal
	if config.matchChatWidth and ns.config.chat.enabled and chat then
		return chat.ChatWidth()
	end
	return config.width
end

-- The styles Edit Mode offers (FullBackground is gone from its dropdown).
local STYLES = { Default = true, Thin = true, Bordered = true }

-- Blizzard's own meter settings: its size, and a look that fits the UI.
-- Visibility, numbers, icons and class colors stay Edit Mode's.
local function Settings()
	local Setting = Enum.EditModeDamageMeterSetting
	local Style = Enum.DamageMeterStyle
	return {
		[Setting.FrameWidth] = Step(Width(), LIMITS.width),
		[Setting.FrameHeight] = Step(config.height, LIMITS.height),
		[Setting.Style] = STYLES[config.style] and Style[config.style] or Style.Thin,
		[Setting.BarHeight] = Step(config.barHeight, LIMITS.barHeight),
		[Setting.Padding] = Step(config.padding, LIMITS.padding),
		[Setting.TextSize] = Step(config.textSize, LIMITS.textSize),
		[Setting.BackgroundTransparency] = Step(config.backgroundAlpha * 100, LIMITS.backgroundAlpha),
	}
end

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

-- The chat's panel behind the meter, so the left column reads as one: the
-- theme's panel color at the open chat's opacity, black border and shadow,
-- no glass edge (like the chat, #77). Blizzard's own background is off
-- (backgroundAlpha) and its bars stay untouched. Each session window (the
-- primary one Edit Mode places and the secondary ones opened from its menu)
-- gets one, as Blizzard's background did: on the window's MinimizeContainer,
-- which holds that background, so it shows, hides and fades with the window,
-- takes its size and goes away while the window is minimized (only the
-- header stays). On a lower strata it stays below the bars; it takes no mouse.
local function CreatePanel(frame)
	local panel = CreateFrame("Frame", nil, frame)
	panel:SetAllPoints()
	panel:SetFrameStrata("LOW")
	panel:EnableMouse(false)
	local color = ns.config.style.palette.panel
	ns.CreatePanel(panel, {
		color = { color[1], color[2], color[3], ns.config.chat.openAlpha },
		edge = false,
	})
	return panel
end

-- Blizzard's session windows that have their panel, without writing onto them.
local panels = setmetatable({}, { __mode = "k" })

local function DecorateWindow(sessionWindow)
	if panels[sessionWindow] or not sessionWindow.GetMinimizeContainer then
		return
	end
	panels[sessionWindow] = CreatePanel(sessionWindow:GetMinimizeContainer())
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
	-- The windows there now, and each one Blizzard sets up later.
	if frame.ForEachSessionWindow then
		frame:ForEachSessionWindow(DecorateWindow)
	end
	if frame.SetupSessionWindow then
		hooksecurefunc(frame, "SetupSessionWindow", function(_, _, windowData)
			if windowData and windowData.sessionWindow then
				DecorateWindow(windowData.sessionWindow)
			end
		end)
	end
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

-- The chat's width is a share of the screen, which a change of UI scale or
-- window size changes at once (Chat.lua); the meter's width follows, as far
-- as Edit Mode lets it: the layout is written again after combat. A width
-- that stays the same step writes nothing.
local appliedWidth

local function ApplySettings()
	local settings = Settings()
	appliedWidth = settings[Enum.EditModeDamageMeterSetting.FrameWidth]
	ns.SetEditModeSystem(Enum.EditModeSystem.DamageMeter, nil, Position(), settings)
end

local function OnScreenChanged()
	-- A frame later, once UIParent and the chat have their new size.
	C_Timer.After(0, function()
		if Step(Width(), LIMITS.width) ~= appliedWidth then
			ApplySettings()
			ns.UpdateEditModeLayout()
		end
	end)
end

function DamageMeter:OnEnable()
	ApplySettings()
	if config.matchChatWidth and ns.config.chat.enabled then
		ns.RegisterEvent("UI_SCALE_CHANGED", OnScreenChanged)
		ns.RegisterEvent("DISPLAY_SIZE_CHANGED", OnScreenChanged)
	end

	ns.OnChatVisibility(function(hidden)
		chatHidden = hidden
		Update()
	end)
	EventUtil.ContinueOnAddOnLoaded("Blizzard_DamageMeter", FindMeter)
end
