local _, ns = ...

local config = ns.config.chat
local C = ns.ChatInternal

-- The chat is hidden through alpha and disabled mouse input instead of Hide():
-- Blizzard's chat code checks IsShown() to pick and focus the input box, and
-- focusing it from addon code is restricted. Invisible-but-shown keeps all of
-- Blizzard's chat behaviour intact.

local chatFrames = {}
local tabs = {}
local editBoxes = {}
local applyingAlpha = false
local applyingMouse = false
-- The C.hidden and active input box that ApplyBlizzardVisibility last applied.
local appliedHidden, appliedActive

-- Blizzard's chat windows are never shown: the channel view replaces them.
-- Only their input box is still used: all typing goes into it (#94, see
-- Input.lua). It sits on the channel view's input line and shows only while
-- it is typed into: with chat style "im" Blizzard keeps it shown when idle,
-- which read as a second input line (#88); the idle input line is ours.
local function IsSuppressed(frame)
	if editBoxes[frame] then
		return C.hidden or ACTIVE_CHAT_EDIT_BOX ~= frame
	end
	return true
end

local function ApplyAlpha(frame)
	applyingAlpha = true
	frame:SetAlpha(IsSuppressed(frame) and 0 or 1)
	applyingAlpha = false
end

-- Blizzard fades tabs and flashes them on new messages via SetAlpha, which
-- would make them pop up on an otherwise hidden chat.
local function GuardAlpha(frame)
	hooksecurefunc(frame, "SetAlpha", function(self)
		if IsSuppressed(self) and not applyingAlpha then
			ApplyAlpha(self)
		end
	end)
end

-- Whether `frame` should take mouse input: Blizzard's windows and tabs never,
-- the input box whenever the chat is shown. Idle it is invisible over the
-- input line, so a click on the line lands in the box: the game focuses it and
-- Blizzard's own OnEditFocusGained opens it (ChatFrameUtil.ActivateChat), as
-- addon code mustn't (see Input.lua). That needs chat style "im", where
-- Blizzard keeps the idle box shown; with "classic" it hides the box when
-- idle, and the click reaches the input line, which can't open it.
local function WantsMouse(frame)
	return editBoxes[frame] and not C.hidden or false
end

-- Blizzard switches mouse input back on now and then (docking, new windows);
-- a hidden window would then catch clicks. `method` is "EnableMouse" or
-- "EnableMouseWheel".
local function GuardMouse(frame, method)
	hooksecurefunc(frame, method, function(self, enabled)
		local wanted = WantsMouse(self)
		if not applyingMouse and (enabled and true or false) ~= wanted then
			applyingMouse = true
			self[method](self, wanted)
			applyingMouse = false
		end
	end)
end

local function ApplyMouse(frame, method)
	applyingMouse = true
	frame[method](frame, WantsMouse(frame))
	applyingMouse = false
end

-- Blizzard puts the idle input box down to the "LOW" strata, under the
-- channel view, which would then take the click meant for the box (see
-- WantsMouse). It stays in "DIALOG", where Blizzard puts it while typing.
local applyingStrata = false
local function KeepStrata(editBox)
	hooksecurefunc(editBox, "SetFrameStrata", function(self, strata)
		if strata ~= "DIALOG" and not applyingStrata then
			applyingStrata = true
			self:SetFrameStrata("DIALOG")
			applyingStrata = false
		end
	end)
	editBox:SetFrameStrata("DIALOG")
end

-- Blizzard anchors the input box to its own (invisible) chat window and
-- re-anchors it now and then (docking, chat style), so the anchor is restored
-- whenever Blizzard moves it (ns.PinFrame). It covers the input line.
local function PlaceEditBox(editBox)
	editBox:ClearAllPoints()
	editBox:SetAllPoints(C.ui.input)
end

-- The input box takes the look of the input line under it: its own frame
-- textures are see-through (Blizzard only shows, hides and tints them), its
-- text and the target in front of it ("Guild:") use the chat's font. Only
-- looks are changed, never its scripts or what it sends.
local function StyleEditBox(editBox)
	local name = editBox:GetName()
	for _, region in ipairs({
		name and _G[name .. "Left"],
		name and _G[name .. "Mid"],
		name and _G[name .. "Right"],
		editBox.focusLeft,
		editBox.focusMid,
		editBox.focusRight,
	}) do
		region:SetAlpha(0)
	end
	C.ApplyFont(editBox)
	for _, text in ipairs({ editBox.header, editBox.headerSuffix, editBox.languageHeader, editBox.prompt }) do
		C.ApplyFont(text)
	end
end

-- Blizzard stacks its chat toasts (Battle.net friend online, ...) upwards from
-- ChatAlertFrame, which sits above its own chat window. That window is at the
-- top of the screen, so the toasts ended up in the top left corner; they go
-- right under the channel view instead, which stays where it is (also while
-- the chat is hidden).
local function PlaceAlerts(alerts)
	alerts:ClearAllPoints()
	alerts:SetPoint("TOPLEFT", C.ui.frame, "BOTTOMLEFT", 0, -config.alertGap)
	alerts:SetHeight(config.alertHeight)
end

local function ManageAlerts()
	if not ChatAlertFrame then
		return
	end
	ns.PinFrame(ChatAlertFrame, PlaceAlerts)
end

local function ManageChatFrame(frame)
	if chatFrames[frame] then
		return
	end
	chatFrames[frame] = true

	ns.KeepHidden(frame.buttonFrame)
	GuardAlpha(frame)
	GuardMouse(frame, "EnableMouse")
	GuardMouse(frame, "EnableMouseWheel")

	local tab = _G[frame:GetName() .. "Tab"]
	if tab and not tabs[tab] then
		tabs[tab] = true
		GuardAlpha(tab)
		GuardMouse(tab, "EnableMouse")
	end

	-- Blizzard parents the input box to UIParent, so it doesn't inherit the chat's alpha.
	local editBox = frame.editBox
	if editBox and not editBoxes[editBox] then
		editBoxes[editBox] = true
		GuardAlpha(editBox)
		GuardMouse(editBox, "EnableMouse")
		KeepStrata(editBox)
		StyleEditBox(editBox)
		ns.PinFrame(editBox, PlaceEditBox)
	end
end

local function ScanChatFrames()
	for _, name in ipairs(CHAT_FRAMES) do
		ManageChatFrame(_G[name])
	end
end

-- Applies the current `C.hidden` and active input box to Blizzard's chat
-- windows, tabs and input boxes. Runs on every chat update, but only does the
-- work when the visibility changed (or with `force`, for newly managed
-- windows): the alpha and mouse hooks keep it in place in between.
function C.ApplyBlizzardVisibility(force)
	local active = ACTIVE_CHAT_EDIT_BOX
	if not force and appliedHidden == C.hidden and appliedActive == active then
		return
	end
	appliedHidden, appliedActive = C.hidden, active
	for frame in pairs(chatFrames) do
		ApplyAlpha(frame)
		ApplyMouse(frame, "EnableMouse")
		ApplyMouse(frame, "EnableMouseWheel")
	end
	for tab in pairs(tabs) do
		ApplyAlpha(tab)
		ApplyMouse(tab, "EnableMouse")
	end
	for editBox in pairs(editBoxes) do
		ApplyAlpha(editBox)
		ApplyMouse(editBox, "EnableMouse")
	end
	ApplyAlpha(GeneralDockManager)
end

local function HideChatButtons()
	ns.KeepHidden(ChatFrameMenuButton)
	ns.KeepHidden(ChatFrameChannelButton)
	ns.KeepHidden(ChatFrameToggleVoiceDeafenButton)
	ns.KeepHidden(ChatFrameToggleVoiceMuteButton)
	ns.KeepHidden(QuickJoinToastButton)
end

-- Edit Mode stores chat size split into hundreds and the remainder;
-- `Setting` is Enum.EditModeChatFrameSetting.
function C.SizeSettings(Setting, width, height)
	return {
		[Setting.WidthHundreds] = math.floor(width / 100),
		[Setting.WidthTensAndOnes] = width % 100,
		[Setting.HeightHundreds] = math.floor(height / 100),
		[Setting.HeightTensAndOnes] = height % 100,
	}
end

-- Typing in Blizzard's input box (Enter, a click into the input line, R, a
-- slash key; always opened by the game, never from here) opens the chat by hand: it stays open after the line is sent
-- (see C.Pin). Starting to type sets where the box writes (Input.lua); a
-- channel tag picked in Main only counts until the line is sent.
local function OnActivate(editBox)
	local started = not C.state.typing
	C.state.typing = true
	C.Pin()
	if started then
		C.OnTypingStarted(editBox)
	end
	C.Update()
	C.RefreshInput()
end

-- Blizzard also deactivates boxes that aren't typed into (a temporary
-- window opening for a whisper, all boxes on a chat settings update). Its own
-- DeactivateChat only lets go of ACTIVE_CHAT_EDIT_BOX when that box is
-- deactivated, and this hook runs after it: a box still active means the
-- line being typed goes on.
local function OnDeactivate()
	if ACTIVE_CHAT_EDIT_BOX then
		return
	end
	C.state.typing = false
	C.state.mainTarget = nil
	C.Update()
	C.RefreshInput()
end

-- Needs the channel view (C.ui.input) to exist, since the input box covers its input line.
function C.SetupBlizzardChat()
	ns.SetEditModeSystem(
		Enum.EditModeSystem.ChatFrame,
		nil,
		ns.layout.chat,
		C.SizeSettings(Enum.EditModeChatFrameSetting, C.ChatWidth(), config.height)
	)

	HideChatButtons()
	ScanChatFrames()
	ManageAlerts()
	GuardAlpha(GeneralDockManager)
	-- Temporary windows (whispers popped out, pet battle log, ...) get hidden
	-- as they open.
	hooksecurefunc("FCF_OpenTemporaryWindow", function()
		ScanChatFrames()
		C.ApplyBlizzardVisibility(true)
	end)

	hooksecurefunc(ChatFrameUtil, "ActivateChat", OnActivate)
	hooksecurefunc(ChatFrameUtil, "DeactivateChat", OnDeactivate)
end
