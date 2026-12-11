-- Run with: lua tests/chat_flow_test.lua  (from the repo root)
-- Decisions of the chat flow: delivering a message, cycling channels, finding
-- a Battle.net friend and where Blizzard's input box writes (#94).
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = { config = { chat = {} }, ChatInternal = { state = {} } }
loadAddonFile("stevio-ui-chat/Chat/History.lua", ns)
loadAddonFile("stevio-ui-chat/Chat/Receive.lua", ns)
loadAddonFile("stevio-ui-chat/Chat/Input.lua", ns)
local C, History = ns.ChatInternal, ns.ChatHistory

-- Delivering a message: unread, where it shows, opening and popping up.
do
	local focusAsked = 0
	local function focused()
		focusAsked = focusAsked + 1
		return true
	end
	local function unfocused()
		focusAsked = focusAsked + 1
		return false
	end
	local party = { kind = "group", key = "party" }

	local markUnread, show, action = C.Delivery(party, "party", false, "guild", false, true, unfocused)
	check(markUnread and show == "party" and action == "preview", "hidden chat: a preview line instead of popping up")

	markUnread, show, action = C.Delivery(party, "party", false, "guild", true, false, unfocused)
	check(markUnread and show == "party" and not action, "open chat stays on its channel")

	markUnread = C.Delivery(party, "party", false, "party", true, false, unfocused)
	check(not markUnread, "read while viewing the channel")
	markUnread = C.Delivery(party, "party", false, "party", false, false, unfocused)
	check(markUnread, "unread when the chat only showed for /sui")

	markUnread, show, action = C.Delivery(party, "party", "main", "main", true, false, unfocused)
	check(not markUnread and show == "main" and not action, "read while viewing Main")
	markUnread, show, action = C.Delivery(party, "party", "main", "guild", true, true, unfocused)
	check(markUnread and show == "main" and action == "preview", "merged channels preview from Main")

	local say = { kind = "public", key = "say", quiet = true }
	markUnread, show, action = C.Delivery(say, "say", false, "guild", false, true, unfocused)
	check(markUnread and show == "say" and not action, "quiet channels only count unread")
	markUnread, show, action = C.Delivery(say, "say", "main", "guild", false, true, unfocused)
	check(markUnread and show == "main" and action == "preview", "quiet lines shown in Main preview too")

	local outgoing = { kind = "whisper", outgoing = true }
	markUnread, show, action = C.Delivery(outgoing, "whisper:Bob", "main", "guild", false, true, unfocused)
	check(not markUnread and show == "main" and not action, "outgoing never counts unread nor shows")

	focusAsked = 0
	local answer = { key = "system", focus = true, quiet = true }
	markUnread, show, action = C.Delivery(answer, "system", false, "guild", true, false, unfocused)
	check(markUnread and show == "system" and action == "open", "focus channels open in the open chat")
	action = select(3, C.Delivery(answer, "system", false, "guild", true, false, focused))
	check(not action, "focus channels don't interrupt typing")
	check(focusAsked == 2, "input focus asked for focus channels")
	action = select(3, C.Delivery(answer, "system", false, "system", true, false, unfocused))
	check(action == "open" and focusAsked == 2, "focus channel already open: focus not asked")
	action = select(3, C.Delivery(answer, "system", false, "guild", true, true, focused))
	check(action == "open" and focusAsked == 2, "hidden chat: focus not asked")
end
print("delivery ok")

-- Cycling channels with Tab and the bindings.
do
	local keys = { "a", "b", "c" }
	check(History.NextIndex(keys, "a", 1) == 2, "next")
	check(History.NextIndex(keys, "c", 1) == 1, "next wraps")
	check(History.NextIndex(keys, "a", -1) == 3, "previous wraps")
	check(History.NextIndex(keys, "b", -1) == 1, "previous")
	check(History.NextIndex(keys, "x", 1) == 1, "unknown selection: next is the first")
	check(History.NextIndex(keys, nil, -1) == 3, "unknown selection: previous is the last")
	check(History.NextIndex({ "a" }, "a", 1) == 1 and History.NextIndex({ "a" }, nil, -1) == 1, "one channel")
	check(History.NextIndex({}, nil, 1) == nil, "no channels")
end
print("cycling ok")

-- Battle.net whispers look the friend up by BattleTag.
do
	local friends = {
		{ battleTag = "Anna#1", bnetAccountID = 11 },
		{ battleTag = "Bo#2", bnetAccountID = 22 },
	}
	local asked = 0
	local function numFriends()
		asked = asked + 1
		return #friends
	end
	local function friendInfo(index)
		return friends[index]
	end
	local channel = { battleTag = "Bo#2", bnetID = 5 }
	check(C.CurrentBattleNetID(channel, numFriends, friendInfo) == 22, "friend found by BattleTag")
	check(channel.bnetID == 22, "the current id is remembered")
	channel = { battleTag = "Gone#3", bnetID = 5 }
	check(C.CurrentBattleNetID(channel, numFriends, friendInfo) == nil, "friend no longer listed")
	check(channel.bnetID == 5, "a missing friend keeps the old id stored")
	asked = 0
	check(C.CurrentBattleNetID({ bnetID = 7 }, numFriends, friendInfo) == 7, "no BattleTag: the session id")
	check(asked == 0, "no BattleTag: friend list not read")
	check(C.CurrentBattleNetID({ battleTag = "Anna#1" }, numFriends, function()
		return nil
	end) == nil, "friend info not loaded yet")
end
print("battle.net friends ok")

-- Where Blizzard's input box is set to write when typing starts in a channel.
do
	local lookups = {
		bnetID = function(channel)
			return channel.bnetID
		end,
		bnetName = function(bnetID)
			return bnetID == 7 and "|Kq7|k" or nil
		end,
		communityChannel = function(clubId)
			return clubId == 1 and 4 or nil
		end,
		getChannelName = function(name)
			return name == "Trade - City" and 2 or 0
		end,
	}
	local function Target(channel)
		return C.EditBoxTarget(channel, lookups)
	end

	local target = Target({ kind = "guild", chatType = "GUILD" })
	check(target.chatType == "GUILD" and not target.tellTarget, "guild")
	target = Target({ kind = "whisper", chatType = "WHISPER", target = "First Last-Realm" })
	check(target.chatType == "WHISPER" and target.tellTarget == "First Last", "whisper without the realm")
	check(Target({ kind = "whisper", chatType = "WHISPER" }) == nil, "whisper without a partner")
	target = Target({ kind = "whisper", chatType = "BN_WHISPER", bnetID = 7, battleTag = "Anna#1" })
	check(target.chatType == "BN_WHISPER" and target.tellTarget == "|Kq7|k", "Battle.net friend by account name")
	check(Target({ kind = "whisper", chatType = "BN_WHISPER", battleTag = "Gone#2" }) == nil, "friend gone")
	target = Target({ kind = "channel", chatType = "CHANNEL", channelIndex = 5, channelName = "Trade - City" })
	check(target.chatType == "CHANNEL" and target.channelTarget == 2, "chat channel by its current number")
	check(Target({ kind = "channel", chatType = "CHANNEL", channelIndex = 0 }) == nil, "chat channel not joined")
	target = Target({ kind = "community", chatType = "CHANNEL", clubId = 1, streamId = 9 })
	check(target.chatType == "CHANNEL" and target.channelTarget == 4, "community by its chat channel")
	check(Target({ kind = "community", chatType = "CHANNEL", clubId = 2, streamId = 9 }) == nil, "community not joined")
	check(Target({ kind = "system", chatType = "SYSTEM", readOnly = true }) == nil, "read-only")
	check(Target({ kind = "group", readOnly = true }) == nil, "a heading's view")
	check(Target(nil) == nil, "no channel")
end
print("input target ok")

print("chat flow tests passed")
