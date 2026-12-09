local _, ns = ...

local config = ns.config.chat
local C = ns.ChatInternal
local state = C.state

local Chat = ns.RegisterModule("chat", {})

-- Chat organised in channels like Slack/Teams. This file holds the visibility
-- state, channel switching and the setup; incoming messages are handled in
-- Receive.lua; writing goes through Blizzard's input box (Input.lua). The
-- frames live in View.lua, Copy.lua, Preview.lua and Badge.lua, the handling
-- of Blizzard's own chat in Blizzard.lua, the wording of finished lines in
-- Format.lua, lines without a chat event in Notices.lua and the channel store
-- in History.lua.

-- Picking a channel in the open chat is opening it by hand.
function C.Select(key)
	-- A channel picked by hand stays, also when picked during a peek.
	state.peekReturn = nil
	if not C.hidden then
		C.Pin()
	end
	local channel = C.ShowChannel(key)
	if channel and C.Attended() then
		C.MarkRead(key)
	end
	C.RefreshSidebar()
end

-- Where the chat opens when no channel is picked: Main (#65), without it the
-- latest activity, so messages in quiet channels (say, General, ...) aren't
-- hidden behind an empty Guild channel.
local function DefaultKey()
	if config.main.enabled then
		return config.main.key
	end
	local recent = C.store:MostRecent()
	if recent then
		return recent.key
	end
	local first = C.store:Sorted(config.kindOrder)[1]
	return first and first.key
end

local function IsEmpty(channel)
	return #channel.messages == 0 and channel.unread == 0
end

function C.DeleteChannel(key)
	if not C.store:Delete(key) then
		return
	end
	if state.selected == key then
		state.selected = nil
		C.Select(DefaultKey())
	else
		C.RefreshSidebar()
	end
	C.UpdateBadge()
end

-- Shows channel `key` in the chat that pops up for an answer to /sui (see Receive.lua)
-- until it hides again: the channel open before comes back then, so the
-- messages at login don't leave the chat on System (#65).
function C.Peek(key)
	if not C.Attended() and state.peekReturn == nil then
		state.peekReturn = state.selected or false
	end
	C.ShowChannel(key)
end

-- Other modules that follow the chat's visibility (the damage meter hides
-- with it, #111): each listener is called with whether the chat is hidden,
-- once when the chat is set up and then on every change. Registered while the
-- modules enable, before the chat (see stevio-ui.toc).
local visibilityListeners = {}
local announcedHidden

function ns.OnChatVisibility(fn)
	visibilityListeners[#visibilityListeners + 1] = fn
end

local function AnnounceVisibility()
	if C.hidden == announcedHidden then
		return
	end
	announcedHidden = C.hidden
	for _, fn in ipairs(visibilityListeners) do
		ns.SafeCall(fn, C.hidden)
	end
end

function C.Update()
	local wasHidden = C.hidden
	C.hidden = not (state.manual or state.typing or state.autoTimer)
	if C.hidden and state.peekReturn ~= nil then
		local key = state.peekReturn
		state.peekReturn = nil
		if key and key ~= state.selected then
			C.ShowChannel(key)
		end
	end
	local channel = C.Selected()
	-- An empty channel picked by hand stays open; one left over from before
	-- the chat was hidden gives way to where something happened.
	if not channel or (wasHidden and not C.hidden and IsEmpty(channel)) then
		local key = DefaultKey()
		if key ~= state.selected or not channel then
			state.selected = key
			C.RenderMessages(C.Selected())
		end
	end
	if C.Attended() and state.selected then
		C.MarkRead(state.selected)
	end
	C.ApplyBlizzardVisibility()
	C.ui.frame:SetShown(not C.hidden)
	-- The open chat shows the lines the preview did.
	if not C.hidden then
		C.ClearPreview()
	end
	C.RefreshSidebar()
	C.UpdateBadge()
	AnnounceVisibility()
end

local function IsMouseOverChat()
	return C.ui.frame:IsVisible() and C.ui.frame:IsMouseOver()
end

-- Shows the chat for `duration` seconds (see Receive.lua).
local function StartAutoTimer(duration)
	if state.autoTimer then
		state.autoTimer:Cancel()
	end
	state.autoTimer = C_Timer.NewTimer(duration, function()
		-- Hiding the chat under the cursor would yank away what's being read.
		if IsMouseOverChat() or state.typing or C.ui.copy:IsShown() then
			StartAutoTimer(1)
			return
		end
		state.autoTimer = nil
		C.Update()
	end)
end
C.StartAutoTimer = StartAutoTimer

-- Keeps the chat open until it is toggled closed: anything the player does
-- with it (toggle key, typing, picking a channel, a click on a name) opens it
-- by hand. Only a chat that popped up by itself hides by itself (#37).
function C.Pin()
	state.manual = true
	-- Opened during a peek, the chat stays on the peeked channel.
	state.peekReturn = nil
	if state.autoTimer then
		state.autoTimer:Cancel()
		state.autoTimer = nil
	end
end

-- Opens the whisper channel with `fullName` ("Name-Realm"), creating it when
-- there is none yet, so the next line goes there: what a click on a player's
-- name in the chat does. Blizzard's input box isn't opened from here (see
-- Input.lua): Enter or a click on the input line writes to the whisper.
function C.OpenWhisper(fullName)
	local key = ns.ChatHistory.WhisperKey(fullName)
	C.store:Ensure(key, {
		kind = "whisper",
		chatType = "WHISPER",
		label = Ambiguate(fullName, "none"),
		target = fullName,
	})
	-- Opened first: opening a hidden chat moves on from an empty channel.
	ns.FocusChatInput()
	C.Select(key)
	-- Already typing: the line now goes to the whisper (see C.RetargetTyping).
	C.RetargetTyping()
end

-- A right click on a player's name in the chat: a menu of what to do with
-- that character, built from the name in the link alone. Blizzard's player
-- menu works the player out from the chat line's location (line ID, GUID),
-- which our lines (replayed from the history) don't carry, and didn't resolve
-- the right name for whispers and invites (#35).
function C.ShowPlayerMenu(owner, fullName)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle(Ambiguate(fullName, "none"))
		root:CreateButton(ns.T("Whisper", "Flüstern"), function()
			C.OpenWhisper(fullName)
		end)
		root:CreateButton(ns.T("Invite", "Einladen"), function()
			C_PartyInfo.InviteUnit(ns.ChatHistory.SendName(fullName))
		end)
		if ns.Players and ns.Players.active then
			root:CreateButton(ns.T("Player info", "Spielerinfo"), function()
				ns.OpenPlayerNote(fullName)
			end)
		end
	end)
end

-- A click on a line's channel tag in Main: writes to that channel from Main.
function C.PickMainTarget(key)
	local channel = C.store:Get(key)
	if not channel or channel.readOnly then
		return
	end
	state.mainTarget = key
	ns.FocusChatInput()
	C.RefreshSidebar()
end

-- The next or previous channel as the sidebar lists them.
function C.CycleChannel(step)
	if not C.store then
		return
	end
	local key = C.CycleKey(C.SidebarEntries(C.store:Sorted(config.kindOrder)), state.selected, step)
	if key then
		C.Select(key)
	end
end

-- Hides the chat whenever it is shown, also when it only popped up for a
-- message (#50: that press used to pin it open instead); opens it otherwise.
-- The key bindings call these even when the chat is off or failed to enable,
-- so they do nothing until its view exists, like the other toggles.
function ns.ToggleChat()
	if not C.ui.input then
		return
	end
	if C.hidden then
		C.Pin()
	else
		state.manual = false
		if state.autoTimer then
			state.autoTimer:Cancel()
			state.autoTimer = nil
		end
	end
	C.Update()
end

-- Opens the chat (pinned) for writing to the selected channel: Enter or a
-- click on the input line then starts the line in Blizzard's input box, which
-- isn't opened from here (see Input.lua). While typing, the line goes to the
-- selected channel from now on.
function ns.FocusChatInput()
	if not C.ui.input then
		return
	end
	if not state.manual then
		C.Pin()
		C.Update()
	end
	C.RetargetTyping()
end

-- Opens the whisper channel with `name` (a character on the own realm, as
-- whispers go to it: "First Last") for the Players window's "Whisper"; false
-- while the chat is off.
function ns.OpenChatWhisper(name)
	if not C.ui.input then
		return false
	end
	C.OpenWhisper(ns.ChatHistory.FullName(name, ns.OwnRealm()))
	return true
end

function ns.NextChatChannel()
	C.CycleChannel(1)
end

function ns.PreviousChatChannel()
	C.CycleChannel(-1)
end

-- The chat's width is a share of the screen (`widthFraction`), which a
-- change of UI scale or window size changes; the copy view follows the
-- message area by itself. Blizzard's own (invisible) chat window keeps the
-- size written into the Edit Mode layout at login.
function C.ApplyWidth()
	local width = C.ChatWidth()
	C.ui.frame:SetWidth(width)
	C.SetPreviewWidth(width)
end

local function ApplyWidthSoon()
	-- A frame later, once UIParent has its new size (as in Notch.lua).
	C_Timer.After(0, C.ApplyWidth)
end

function Chat:OnEnable()
	StevioUIChatHistory = StevioUIChatHistory or {}
	C.store = ns.ChatHistory.New(StevioUIChatHistory, config.historyLimit, config.main.enabled)
	-- One-time clean-ups of older saved history, run on every enable: they find
	-- nothing once done and are cheap, so they stay for characters not logged
	-- in since. Say and Yell before they became Nearby (#50).
	C.store:MergeInto({ "say", "yell" }, "nearby", { kind = "nearby", chatType = "SAY" })
	-- Battle.net account ids from an earlier session may belong to someone else
	-- now; channels without a BattleTag can't look theirs up again, so they lose it.
	for _, channel in pairs(StevioUIChatHistory.channels) do
		if channel.bnetID and not channel.battleTag then
			channel.bnetID = nil
		end
	end
	-- Turned off, Main keeps its history until deleted with `x`.
	if config.main.enabled then
		C.store:Ensure(config.main.key, config.main)
	end
	C.CreateChannelView()
	C.CreatePreview()
	C.CreateBadge()

	-- Registered first, so messages are stored even if a Blizzard hook below fails.
	for event in pairs(config.events) do
		ns.RegisterEvent(event, C.OnChatMessage)
	end
	hooksecurefunc("print", C.OnPrint)
	ns.RegisterEvent("UI_SCALE_CHANGED", ApplyWidthSoon)
	ns.RegisterEvent("DISPLAY_SIZE_CHANGED", ApplyWidthSoon)

	C.SetupBlizzardChat()
	C.SetupChatFrameCapture()
	C.SetupInput()
	C.SetupNotices()
	C.SetupLockdown()

	C.Update()
end
