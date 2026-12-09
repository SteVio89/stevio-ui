local _, ns = ...

local C = ns.ChatInternal
local History = ns.ChatHistory

-- Writing (#94): the channel view has no input of its own any more. Blizzard's
-- input box sits in its input line and does all the sending, so whispers,
-- group and guild chat, emotes and slash commands go out from Blizzard's own
-- code, also during the chat lockdown of boss fights, where the client
-- refuses chat sent from addon code.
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

-- Opens Blizzard's input box, or, while it is open, sets it to the open
-- channel (a click on a name or a channel tag asks to write there).
function C.StartTyping()
	local active = ACTIVE_CHAT_EDIT_BOX
	if active then
		C.TargetEditBox(active)
		return
	end
	ChatFrameUtil.OpenChat("")
end

-- ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN for us: the client refused a
-- line typed into Blizzard's box, because what this addon had set on the box
-- counts as addon code during the lockdown. Picking the target by hand works.
-- Only a blocked chat send (`action` names the function, e.g.
-- "C_ChatInfo.SendChatMessage()") gets that hint; anything else blocked
-- during the lockdown is only noted, without opening the chat on a hint
-- about lines the player never typed.
function C.OnActionBlocked(_, addon, action)
	if addon ~= ns.name or not C.InLockdown() then
		return
	end
	if type(action) == "string" and action:find("SendChatMessage", 1, true) then
		ns.Print(
			ns.T(
				"The game didn't send that line during the fight (%s). Start it with /p, /g or /w Name, or press R.",
				"Das Spiel hat die Zeile im Kampf nicht gesendet (%s). Beginne sie mit /p, /g oder /w Name, oder drücke R."
			):format(action)
		)
		return
	end
	ns.Notify(
		ns.T("The game blocked %s during the fight.", "Das Spiel hat %s im Kampf blockiert."):format(tostring(action))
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
