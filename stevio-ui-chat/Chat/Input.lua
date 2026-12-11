local ns = StevioUI

local C = ns.ChatInternal
local History = ns.ChatHistory

-- Writing (#94): the channel view has no input of its own any more. Blizzard's
-- input box sits in its input line and does all the sending, so whispers,
-- group and guild chat, emotes and slash commands go out from Blizzard's own
-- code, also during the chat lockdown of boss fights, where the client
-- refuses chat sent from addon code.
--
-- This addon never opens the box itself (no ChatFrameUtil.OpenChat, SendTell
-- and the like from addon code): opening it writes Blizzard's globals
-- ACTIVE_CHAT_EDIT_BOX and LAST_ACTIVE_CHAT_EDIT_BOX, which then count as
-- written by addon code. Blizzard's own code reads them before writing them
-- again (Enter, R, every later activation), so the taint stuck for the session,
-- and R during a boss fight then compared the secret sender of the last
-- whisper in tainted code and errored. The box opens through the game only:
-- Enter, R, a slash key, or a click on the input line (Blizzard.lua lets the
-- box take that click). Picking a channel, a click on a name or our menu's
-- "Whisper" select where the next line goes.
--
-- When typing starts, the box is set to write to the open channel. The box
-- then keeps that target while typing: switching channels doesn't redirect a
-- half-written line (a whisper once went to Guild that way). During the
-- lockdown the box is left alone, as anything addon code sets on it may get
-- the line blocked; the player picks the target with /p, /g, /w Name or R.

-- The account id may change between sessions, so channels with a BattleTag
-- look it up again in the friend list; a friend no longer in the list gets
-- nothing rather than whoever holds the old id now. `numFriends()` and
-- `friendInfo(index)` read the friend list.
function C.CurrentBattleNetID(channel, numFriends, friendInfo)
	if not channel.battleTag then
		return channel.bnetID
	end
	for index = 1, numFriends() do
		local info = friendInfo(index)
		if info and info.battleTag == channel.battleTag then
			channel.bnetID = info.bnetAccountID
			return info.bnetAccountID
		end
	end
end

-- What Blizzard's input box is set to for writing to `channel` (Main's target
-- already resolved): { chatType, tellTarget, channelTarget }, or nil when it
-- can't be written to (read-only, a friend no longer listed, a community or
-- chat channel not joined). `lookups` reaches the game: bnetID(channel) (see
-- C.CurrentBattleNetID), bnetName(bnetID) the name Blizzard's box whispers a
-- Battle.net friend by, communityChannel(clubId, streamId) its chat channel
-- number and getChannelName (GetChannelName).
function C.EditBoxTarget(channel, lookups)
	if not channel or channel.readOnly or not channel.chatType then
		return nil
	end
	if channel.clubId then
		local number = lookups.communityChannel(channel.clubId, channel.streamId)
		return number and { chatType = "CHANNEL", channelTarget = number }
	end
	if channel.bnetID or channel.battleTag or channel.chatType == "BN_WHISPER" then
		local bnetID = lookups.bnetID(channel)
		local name = bnetID and lookups.bnetName(bnetID)
		return name and { chatType = "BN_WHISPER", tellTarget = name }
	end
	if channel.kind == "whisper" then
		-- Without the realm, which WoW Forever refuses (see History.SendName).
		return channel.target and { chatType = "WHISPER", tellTarget = History.SendName(channel.target) }
	end
	if channel.channelIndex then
		local number = History.ChannelNumber(channel, lookups.getChannelName)
		if number and number > 0 then
			return { chatType = "CHANNEL", channelTarget = number }
		end
		return nil
	end
	return { chatType = channel.chatType }
end

local lookups = {
	bnetID = function(channel)
		return C.CurrentBattleNetID(channel, BNGetNumFriends, C_BattleNet.GetFriendAccountInfo)
	end,
	bnetName = function(bnetID)
		local info = C_BattleNet.GetAccountInfoByID(bnetID)
		return info and info.accountName
	end,
	communityChannel = function(clubId, streamId)
		return select(2, ChatFrameUtil.GetCommunitiesChannel(clubId, streamId))
	end,
	getChannelName = function(name)
		return GetChannelName(name)
	end,
}

function C.InLockdown()
	return C_ChatInfo.InChatMessagingLockdown()
end

-- The channel typing writes to: the open one, or Main's target.
local function WriteTarget()
	local channel = C.Selected()
	if channel and C.IsMain(channel.key) then
		return C.MainTarget()
	end
	return channel
end

-- Sets Blizzard's input box `editBox` to write to the open channel. Left
-- alone during the lockdown, and when the open channel can't be written to:
-- it then writes where Blizzard's box last wrote.
function C.TargetEditBox(editBox)
	if not editBox or C.InLockdown() then
		return
	end
	local target = C.EditBoxTarget(WriteTarget(), lookups)
	if not target then
		return
	end
	editBox:SetChatType(target.chatType)
	if target.tellTarget then
		editBox:SetTellTarget(target.tellTarget)
	end
	if target.channelTarget then
		editBox:SetChannelTarget(target.channelTarget)
	end
	editBox:UpdateHeader()
	C.RefreshInput()
end

-- Typing started in Blizzard's box: on Enter, a click into the input line, or
-- by Blizzard's own code that already picked where it writes (R, /w from a
-- player menu, a pre-filled line). Those are noted by hooks that run after
-- the activation, so the box is set a frame later, unless one of them came.
local pendingBox
local blizzardPicked = false

local function TargetPending()
	local editBox = pendingBox
	pendingBox = nil
	if blizzardPicked then
		blizzardPicked = false
		return
	end
	-- Something typed or pre-filled already (a slash command) picks its own target.
	if editBox and ACTIVE_CHAT_EDIT_BOX == editBox and editBox:GetText() == "" then
		C.TargetEditBox(editBox)
	end
end

function C.OnTypingStarted(editBox)
	if pendingBox then
		return
	end
	pendingBox = editBox
	blizzardPicked = false
	C_Timer.After(0, TargetPending)
end

local function BlizzardPicked()
	blizzardPicked = true
end

-- Blizzard's link types whose click (SetItemRef) opens the input box, or a
-- menu whose "Whisper" does: player names (whisper), Battle.net names, chat
-- channel names ("/2 ") and the "rewrite" offer on a censored line. A shift
-- click (`chatLink`) on them only inserts the name or does nothing.
local OPENS_INPUT = {
	player = true,
	playerCommunity = true,
	playerGM = true,
	BNplayer = true,
	BNplayerCommunity = true,
	channel = true,
}

-- Whether a click on `link` would have Blizzard's link handling open its
-- input box; the chat view then leaves the click alone (see the top of this
-- file).
function C.OpensChatInput(link, chatLink)
	local linkType = link:match("^([^:]+)")
	if linkType == "censoredmessagerewrite" then
		return true
	end
	return OPENS_INPUT[linkType] and not chatLink or false
end

-- While Blizzard's input box is typed into, sets it to the open channel (a
-- click on a name or a channel tag asks to write there). Otherwise nothing:
-- the box isn't opened from here (see the top of this file), the next Enter
-- or click on the input line writes to the open channel.
function C.RetargetTyping()
	local active = ACTIVE_CHAT_EDIT_BOX
	if active then
		C.TargetEditBox(active)
	end
end

-- ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN for us: the client refused a
-- line typed into Blizzard's box, because what this addon had set on the box
-- (its target, set when typing starts outside the lockdown) counts as addon
-- code during the lockdown. Picking the target by hand works. The box itself
-- is only ever opened by the game (see the top of this file).
function C.OnActionBlocked(_, addon, action)
	if not ns.IsOwnAddon(addon) or not C.InLockdown() then
		return
	end
	ns.Print(
		ns.T(
			"The game didn't send that line during the fight (%s). Start it with /p, /g or /w Name, or press R.",
			"Das Spiel hat die Zeile im Kampf nicht gesendet (%s). Beginne sie mit /p, /g oder /w Name, oder drücke R."
		):format(tostring(action))
	)
end

function C.SetupInput()
	for _, name in ipairs({ "ReplyTell", "ReplyTell2", "SendTellWithMessage", "SendBNetTell" }) do
		hooksecurefunc(ChatFrameUtil, name, BlizzardPicked)
	end
	hooksecurefunc(ChatFrameUtil, "OpenChat", function(text)
		if text and text ~= "" then
			BlizzardPicked()
		end
	end)
	ns.RegisterEvent("ADDON_ACTION_BLOCKED", C.OnActionBlocked)
	ns.RegisterEvent("ADDON_ACTION_FORBIDDEN", C.OnActionBlocked)
end
