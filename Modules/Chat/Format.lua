local _, ns = ...

local C = ns.ChatInternal
local History = ns.ChatHistory

-- Messages without a sender of their own (system notices, NPC speech, loot,
-- achievements, ...) are stored as one finished line, worded like Blizzard's
-- chat words them. `def.format` in config.events names the formatter.
-- Each gets the chat type (event name without CHAT_MSG_), the message text,
-- the sender, the channel arguments, the channel definition and the
-- Battle.net account id; it returns the line, or nil when the message isn't
-- shown at all.

local formatters = {}
C.formatters = formatters -- for the tests

-- Player names as Blizzard's chat shows them: the realm only for other realms.
local function PlayerName(sender)
	if not sender or sender == "" then
		return sender
	end
	return Ambiguate(sender, "none")
end

-- Blizzard's "%s says: " style prefix of `chatType`.
local function GetPrefix(chatType)
	return _G["CHAT_" .. chatType .. "_GET"] or "%s: "
end

function formatters.plain(_, text)
	return text
end

-- Blizzard's "%s says: " style prefix (CHAT_<TYPE>_GET). Like Blizzard's chat,
-- only NPC lines (MONSTER_*, RAID_BOSS_*) carry the name as "%s" in their own
-- text and are formatted with it; a player's text stays as typed, "%" and all
-- (an AFK reply "back in 5%s"). NPC text with a stray "%" keeps it too.
function formatters.get(chatType, text, sender)
	sender = PlayerName(sender)
	local prefix = GetPrefix(chatType)
	if chatType:sub(1, 7) == "MONSTER" or chatType:sub(1, 9) == "RAID_BOSS" then
		local ok, line = pcall(format, prefix .. text, sender, sender)
		if ok then
			return line
		end
	end
	return format(prefix, sender) .. text
end

-- "[Name]" as achievement and guild loot lines name the player, clickable
-- like a sender's name (a whisper, or the menu on right click; Blizzard links
-- it too), unless it is the player's own.
local function NameTag(sender)
	local tag = "[" .. PlayerName(sender) .. "]"
	if not sender or sender == "" then
		return tag
	end
	local realm = ns.OwnRealm()
	local full = History.FullName(sender, realm)
	if full == History.FullName(UnitName("player"), realm) then
		return tag
	end
	return History.PlayerLink(full, tag)
end

-- Achievements name the player as "%s" inside the text.
function formatters.name(_, text, sender)
	local ok, line = pcall(format, text, NameTag(sender))
	return ok and line or text
end

-- A guild member's loot names the player as "$s".
function formatters.guildLoot(_, text, sender)
	local from, to = text:find("$s", 1, true)
	if not from then
		return text
	end
	return text:sub(1, from - 1) .. NameTag(sender) .. text:sub(to + 1)
end

function formatters.ignored(_, _, sender)
	return format(CHAT_IGNORED, PlayerName(sender))
end

function formatters.filtered(_, _, sender)
	return format(CHAT_FILTERED, PlayerName(sender))
end

function formatters.restricted()
	return CHAT_RESTRICTED_TRIAL
end

-- The sender of a ping is already worded by the client (it may carry the role).
function formatters.ping(chatType, text, sender)
	return format(GetPrefix(chatType), sender) .. text
end

local function NoticeTemplate(token)
	return _G["CHAT_" .. token .. "_NOTICE_BN"] or _G["CHAT_" .. token .. "_NOTICE"]
end

local function ChannelDisplayName(channelName)
	if channelName:find("Community:", 1, true) then
		return ChatFrameUtil.ResolvePrefixedChannelName(channelName)
	end
	return channelName
end

-- Channel notices (you joined, left, changed, ...) arrive as a token.
function formatters.notice(_, token, _, channelName, _, channelIndex)
	local template = NoticeTemplate(token)
	return template and format(template, channelIndex, ChannelDisplayName(channelName))
end

-- Notices about other players in a channel (kicked, banned, owner changed, invites).
function formatters.noticeUser(_, token, sender, channelName, otherPlayer, channelIndex)
	local template = NoticeTemplate(token)
	if not template then
		return nil
	end
	channelName = ChannelDisplayName(channelName)
	if not issecretvalue(otherPlayer) and otherPlayer and otherPlayer ~= "" then
		return format(template, channelIndex, channelName, sender, otherPlayer)
	elseif token == "INVITE" then
		return format(template, channelName, "[" .. sender .. "]")
	end
	return format(template, channelIndex, channelName, sender)
end

-- The sender of Battle.net notices is the friend's Real ID name (|K...|k),
-- which only holds within a session: a saved line would name someone else
-- after a relog. They are named by BattleTag instead, as their whisper
-- channels are (History.Route), or neutrally when that can't be looked up.
local function BattleNetName(bnetID)
	local info = bnetID and not issecretvalue(bnetID) and C_BattleNet.GetAccountInfoByID(bnetID)
	local battleTag = info and info.battleTag
	if type(battleTag) == "string" and battleTag ~= "" then
		return History.BattleTagName(battleTag)
	end
	return History.BATTLE_NET_LABEL
end

-- Battle.net notices arrive as a token (e.g. "FRIEND_ONLINE") plus the friend;
-- Blizzard's text for it is a global. Only the tokens listed in `def.toast`
-- are shown, others (requests, pending) take different arguments.
function formatters.toast(_, token, _, _, _, _, def, bnetID)
	local template = def.toast[token] and _G["BN_INLINE_TOAST_" .. token]
	return template and format(template, BattleNetName(bnetID))
end

function formatters.broadcast(_, text, _, _, _, _, _, bnetID)
	if text == "" then
		return nil
	end
	-- Cleaned up like Blizzard's chat does, so a broadcast stays on one line.
	text = RemoveNewlines((RemoveExtraSpaces(text)))
	return format(BN_INLINE_TOAST_BROADCAST, "[" .. BattleNetName(bnetID) .. "]", text)
end

function formatters.broadcastInform(_, text)
	if text == "" then
		return nil
	end
	return BN_INLINE_TOAST_BROADCAST_INFORM
end

-- Returns the finished line for a message of `def`, or nil when it isn't shown.
-- A formatter failing (a missing global string) falls back to the raw text.
function C.FormatLine(def, chatType, text, sender, channelName, otherPlayer, channelIndex, bnetID)
	local formatter = formatters[def.format]
	local ok, line = pcall(formatter, chatType, text, sender, channelName, otherPlayer, channelIndex, def, bnetID)
	if not ok then
		return text
	end
	return line
end
