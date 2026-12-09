local _, ns = ...

-- Channel store behind the chat: pure data, no frames, so it can be unit tested
-- outside the game (see tests/history_test.lua). A channel is
-- { key, kind, chatType, label, messages = {...}, unread, last, bnetID, battleTag,
--   target, channelIndex, clubId, streamId, readOnly, silent }. Silent channels (crafting notices, ...)
-- never count unread and never count as the latest activity.

local History = {}
ns.ChatHistory = History

local Store = {}
Store.__index = Store

-- Strips WoW escape sequences (colors, textures, atlases, hyperlinks,
-- Battle.net names) so text can be copied. An escaped "||" is a literal "|",
-- so it is set aside first and never read as the start of a sequence.
function History.StripMarkup(text)
	text = text:gsub("||", "\1")
	text = text:gsub("|H.-|h(.-)|h", "%1")
	text = text:gsub("|T.-|t", "")
	text = text:gsub("|A.-|a", "")
	text = text:gsub("|K.-|k", "")
	text = text:gsub("|c%x%x%x%x%x%x%x%x", "")
	text = text:gsub("|cn[^:|]*:", "")
	text = text:gsub("|r", "")
	text = text:gsub("|n", "\n")
	text = text:gsub("\1", "|")
	return text
end

-- One message line: time first, then the chat channel it came from (only set in
-- the shared "Other" channel), then the sender. System messages have no sender;
-- emotes (`entry.emote`) read as a sentence, "Bob waves.", without the colon
-- (text emotes like /dance carry the name in their text and have no sender).
-- `stamp`, `source` and `sender` are the already formatted (e.g. colored) parts;
-- `source` and `sender` default to the entry's own.
function History.Line(entry, stamp, source, sender)
	local parts = { stamp }
	if entry.source then
		parts[#parts + 1] = "[" .. (source or entry.source) .. "]"
	end
	if entry.sender then
		parts[#parts + 1] = (sender or entry.sender) .. (entry.emote and "" or ":")
	end
	parts[#parts + 1] = entry.text or ""
	return table.concat(parts, " ")
end

-- Whether `entry` starts a new day after `previous` (nil for the first message),
-- so the chat can put a date line before it. `day(time)` names the day (e.g.
-- the formatted date). Messages without a time never start a day.
function History.StartsDay(previous, entry, day)
	if not entry.time then
		return false
	end
	if not previous or not previous.time then
		return true
	end
	return day(previous.time) ~= day(entry.time)
end

-- The last message with a time before index `index` (nil when there is none):
-- what decides whether a message appended at `index` starts a new day.
function History.PreviousTimed(messages, index)
	for i = index - 1, 1, -1 do
		if messages[i].time then
			return messages[i]
		end
	end
end

-- Plain-text transcript of a channel, one "[stamp] [source] sender: text" line per message.
-- `stamp(time)` formats the time (defaults to the raw number); with `day(time)`
-- a "-- day --" line precedes the first message of each day.
function History.Transcript(channel, stamp, day)
	local lines = {}
	local previous
	for _, entry in ipairs(channel.messages) do
		if day and History.StartsDay(previous, entry, day) then
			lines[#lines + 1] = "-- " .. day(entry.time) .. " --"
		end
		if entry.time then
			previous = entry
		end
		local when = entry.time and (stamp and stamp(entry.time) or tostring(entry.time)) or "--:--"
		lines[#lines + 1] = History.StripMarkup(History.Line(entry, "[" .. when .. "]"))
	end
	return table.concat(lines, "\n")
end

-- Where a message in a numbered chat channel (General, Trade, ...) goes: each
-- has a channel of its own by its full name without the number
-- (`channelName`, "1. General - Elwynn Forest"), so zone channels get one per
-- zone. Channels named in `cities` (the part before " - ", case-insensitive)
-- are one channel wherever they are joined. `baseName` stands in when there
-- is no full name. Returns key and label.
function History.PublicChannel(channelName, baseName, cities)
	local name = channelName and channelName:gsub("^%d+%.%s*", "") or ""
	if name == "" then
		name = baseName
	end
	local base = name:match("^(.-)%s+%-%s+.+$")
	if base then
		for _, city in ipairs(cities) do
			if city:lower() == base:lower() then
				name = base
				break
			end
		end
	end
	return "channel:" .. name:lower(), name
end

-- Full "Name-Realm" of a player: chat events name players of the own realm
-- without the realm on some clients, so it is added to tell same-named players
-- of different realms apart and to whisper the right one. `realm` may be nil
-- (not known yet), which leaves the name as it is.
function History.FullName(name, realm)
	if name:find("-", 1, true) or not realm or realm == "" then
		return name
	end
	return name .. "-" .. realm
end

-- The name a whisper or invite goes to: WoW Forever names characters
-- "First Last" and refuses a name with the realm ("First Last-Realm"), which
-- FullName and the chat events add (#42). So everything from the last "-" on
-- is dropped.
function History.SendName(fullName)
	return fullName:match("^(.+)%-[^-]*$") or fullName
end

function History.WhisperKey(fullName)
	return "whisper:" .. fullName
end

-- A clickable player name in a message line: Blizzard's "player" hyperlink
-- around `text` (the already formatted name), naming `fullName`.
function History.PlayerLink(fullName, text)
	return "|Hplayer:" .. fullName .. "|h" .. text .. "|h"
end

-- The full name a "player" hyperlink (as passed to OnHyperlinkClick) names,
-- or nil for other links. Blizzard's own links carry more fields after the
-- name ("player:Name-Realm:lineID:chatType:target").
function History.LinkedPlayer(link)
	local name = link:match("^player:([^:]+)")
	if name and name ~= "" then
		return name
	end
end

-- A clickable channel tag ("[Party]") in the merged channel: picks that
-- channel as where the input line writes to (see Chat.lua).
function History.ChannelLink(key, text)
	return "|Haddon:stevioui:channel:" .. key .. "|h" .. text .. "|h"
end

-- The channel key a channel tag link names, or nil for other links.
function History.LinkedChannel(link)
	return link:match("^addon:stevioui:channel:(.+)$")
end

-- The copy of `entry` (from channel `key`, labelled `label`, colored like
-- `chatType`) shown in the merged channel: like a line in "Other" it names its
-- channel before the sender, and `sourceKey` remembers the channel to answer in.
function History.Mirror(entry, key, label, chatType)
	local copy = {}
	for field, value in pairs(entry) do
		copy[field] = value
	end
	copy.source, copy.sourceType, copy.sourceKey = label, chatType, key
	return copy
end

History.BATTLE_NET_LABEL = "Battle.net"

-- Battle.net whisper partners are keyed by BattleTag ("Name#1234"): the
-- account id may change between sessions and the Real ID name in chat events
-- can't be saved; the BattleTag stays. Lines and labels show its name part.
function History.BattleTagName(battleTag)
	return battleTag:match("^([^#]+)") or battleTag
end

function History.BattleNetKey(battleTag)
	return "bn:" .. battleTag
end

-- Community streams added to the chat are chat channels named
-- "Community:<clubId>:<streamId>". Returns both ids as numbers, or nil.
function History.CommunityIds(baseName)
	local clubId, streamId = baseName:match("^Community:(%d+):(%d+)$")
	if clubId then
		return tonumber(clubId), tonumber(streamId)
	end
end

function History.CommunityKey(clubId, streamId)
	return "community:" .. clubId .. ":" .. streamId
end

-- Which channel a chat message of `def` (see config.events) goes to.
-- Whisper partners are keyed by full name (`fullName`, "Name-Realm") or
-- BattleTag, group chats by type, chat channels by name (`baseName` and
-- `channelName`, see History.PublicChannel with `cities`).
-- `lookups` reaches the game: isSecret(value), accountInfo(bnetID) (Battle.net
-- account info), channelLabel(baseName) (a community's name) and
-- ambiguate(name, context).
-- Returns key and channel options; for Battle.net whispers the fifth value is
-- the name to show as sender. Returns nil when the channel can't be told (secret values).
function History.Route(def, sender, bnetID, channelIndex, baseName, channelName, fullName, cities, lookups)
	if def.key then
		return def.key,
			{
				kind = def.kind,
				chatType = def.chatType,
				label = def.label,
				readOnly = def.readOnly,
				silent = def.silent,
			}
	end
	if def.channel then
		if
			lookups.isSecret(baseName)
			or lookups.isSecret(channelName)
			or lookups.isSecret(channelIndex)
			or not baseName
		then
			return nil
		end
		local chatType = "CHANNEL" .. channelIndex
		local clubId, streamId = History.CommunityIds(baseName)
		if clubId then
			return History.CommunityKey(clubId, streamId),
				{
					kind = "community",
					chatType = chatType,
					label = lookups.channelLabel(baseName),
					relabel = true,
					clubId = clubId,
					streamId = streamId,
				}
		end
		local key, label = History.PublicChannel(channelName, baseName, cities)
		return key,
			{ kind = def.kind, chatType = chatType, label = label, channelIndex = channelIndex, channelName = baseName }
	end
	if lookups.isSecret(sender) or lookups.isSecret(bnetID) then
		return nil
	end
	if def.bnet then
		local info = lookups.accountInfo(bnetID)
		local battleTag = info and info.battleTag
		if battleTag and battleTag ~= "" then
			local name = History.BattleTagName(battleTag)
			local opts =
				{ kind = def.kind, chatType = def.chatType, label = name, bnetID = bnetID, battleTag = battleTag }
			return History.BattleNetKey(battleTag), opts, nil, nil, name
		end
		-- No account info: keyed by the session id, as before. The sender is
		-- the Real ID name, which is never saved, so the label stays neutral.
		return History.BattleNetKey(bnetID),
			{ kind = def.kind, chatType = def.chatType, label = History.BATTLE_NET_LABEL, bnetID = bnetID }
	end
	-- The full name answers the right player even across realms; the label shows
	-- the realm only for other realms, like Blizzard's chat.
	local label = lookups.ambiguate(fullName, "none")
	return History.WhisperKey(fullName), { kind = def.kind, chatType = def.chatType, label = label, target = fullName }
end

-- The stored entry (see Store:Add) of a readable chat message of `def`:
-- `sender` as shown, `player` the sender's full name when clickable (or
-- false), `source`/`sourceType` the chat channel of a line in "Other", `now`
-- the time and `ownName` the player's name for outgoing messages.
function History.BuildEntry(def, chatType, text, sender, player, source, sourceType, now, ownName)
	return {
		time = now,
		sender = def.outgoing and ownName or sender,
		player = player or nil,
		text = (def.prefix or "") .. text,
		outgoing = def.outgoing,
		emote = def.emote,
		tint = def.tint,
		-- Finished lines take the color of their own kind (loot, boss emote, ...).
		colorType = def.format and chatType,
		-- "Other" mixes channels, so each line names its own.
		source = source,
		sourceType = sourceType,
	}
end

-- Index of the channel `step` places after `selected` in `keys` (the sidebar
-- order), wrapping around; nil when there are none. With `selected` not in
-- the list, "next" starts at the first channel and "previous" at the last.
function History.NextIndex(keys, selected, step)
	if #keys == 0 then
		return nil
	end
	local index = step < 0 and #keys + 1 or 0
	for i, key in ipairs(keys) do
		if key == selected then
			index = i
		end
	end
	return (index - 1 + step) % #keys + 1
end

-- Drops the oldest of `messages` down to `limit`.
local function Trim(messages, limit)
	local excess = #messages - limit
	if excess > 0 then
		for i = 1, #messages do
			messages[i] = messages[i + excess]
		end
	end
end

-- `saved` is the SavedVariables table (may be empty); `limit` caps messages per
-- channel, also for saved channels (a lowered limit deletes what is above it);
-- `mainOn` keeps the merged channel from being deleted.
function History.New(saved, limit, mainOn)
	saved.channels = saved.channels or {}
	for _, channel in pairs(saved.channels) do
		Trim(channel.messages, limit)
	end
	return setmetatable({ db = saved, limit = limit, mainOn = mainOn }, Store)
end

function Store:Get(key)
	return self.db.channels[key]
end

-- The number to send a chat channel's message to. Numbers change between
-- sessions (Trade was /2, now /3), so like Blizzard's edit box the channel's
-- name is looked up at send time (`getChannelName` is GetChannelName); the
-- number of its latest message is the fallback when the name isn't joined.
function History.ChannelNumber(channel, getChannelName)
	if channel.channelName then
		local number = getChannelName(channel.channelName)
		if number and number > 0 then
			return number
		end
	end
	return channel.channelIndex
end

-- opts: kind, chatType, label, bnetID, battleTag, target, channelIndex, channelName, readOnly, silent,
-- clubId, streamId, relabel. Created on first use; the channel number and color follow
-- the latest message, and so does the label with `relabel` (a renamed community).
function Store:Ensure(key, opts)
	local channel = self.db.channels[key]
	if not channel then
		channel = {
			key = key,
			kind = opts.kind,
			chatType = opts.chatType,
			label = opts.label,
			messages = {},
			unread = 0,
			last = 0,
			readOnly = opts.readOnly,
			silent = opts.silent,
		}
		self.db.channels[key] = channel
	end
	if opts.bnetID then
		channel.bnetID = opts.bnetID
	end
	if opts.battleTag then
		channel.battleTag = opts.battleTag
	end
	if opts.target then
		channel.target = opts.target
	end
	if opts.channelIndex then
		channel.channelIndex = opts.channelIndex
		channel.channelName = opts.channelName or channel.channelName
		channel.chatType = opts.chatType
	end
	if opts.clubId then
		channel.clubId, channel.streamId = opts.clubId, opts.streamId
		channel.chatType = opts.chatType
	end
	if opts.relabel then
		channel.label = opts.label
	end
	return channel
end

-- entry: { time, sender, player, text, outgoing, source, sourceType, sourceKey, emote,
-- colorType }: `sender` is nil for finished lines (system, NPC, loot, ...) and text
-- emotes, `player` is the sender's full "Name-Realm" when it is another character,
-- `emote` marks emotes, `source` names the chat channel of a message in "Other"
-- (or Main) and `sourceType` its chat type (for its color); `sourceKey` is the
-- channel a line in Main came from (see History.Mirror); `colorType` is the chat
-- type whose color a finished line takes; `tint` a chat type whose color the
-- whole line takes (yelling). `inMain`: the line shows in Main too, which
-- counts it among its unread (see Store:MergedUnread). Returns the channel.
function Store:Add(key, opts, entry, markUnread, inMain)
	local channel = self:Ensure(key, opts)
	local messages = channel.messages
	messages[#messages + 1] = entry
	Trim(messages, self.limit)
	channel.last = entry.time or channel.last
	if markUnread then
		self:CountUnread(channel, inMain)
	end
	return channel
end

-- One more unread line in `channel`, `inMain` when it shows in Main too.
function Store:CountUnread(channel, inMain)
	if channel.silent then
		return
	end
	channel.unread = channel.unread + 1
	if inMain then
		channel.mainUnread = (channel.mainUnread or 0) + 1
	end
end

-- Messages arriving secret during the chat lockdown (encounters, PvP, ...) are stored as a placeholder naming their chat line (`lineID`)
-- until the lockdown ends and the line can be read (see Receive.lua, #38).
function History.Placeholder(now, lineID, text)
	return { time = now, text = text, pending = lineID }
end

-- Replaces the placeholder of `lineID` in channel `key` with `entry`, which
-- keeps the placeholder's time; nil `entry` removes it. Unread counts stay as
-- they are: the placeholder was counted when it arrived. Returns whether the
-- placeholder was still there (the history limit may have dropped it).
function Store:Fill(key, lineID, entry)
	local channel = self.db.channels[key]
	local messages = channel and channel.messages or {}
	for i = #messages, 1, -1 do
		if messages[i].pending == lineID then
			if entry then
				entry.time = messages[i].time
				messages[i] = entry
			else
				table.remove(messages, i)
			end
			return true
		end
	end
	return false
end

-- Placeholders left from an earlier session can't be read any more: chat line
-- ids only hold within a session. They keep their place with `text`.
function Store:ForgetPending(text)
	for _, channel in pairs(self.db.channels) do
		for _, entry in ipairs(channel.messages) do
			if entry.pending then
				entry.pending = nil
				entry.text = text
			end
		end
	end
end

-- Battle.net names (|K...|k) only hold within a session and may name someone
-- else after a relog; lines saved with one get `name` in its place.
function Store:ForgetRealIDNames(name)
	for _, channel in pairs(self.db.channels) do
		for _, entry in ipairs(channel.messages) do
			if type(entry.text) == "string" and entry.text:find("|K", 1, true) then
				entry.text = entry.text:gsub("|K.-|k", name)
			end
		end
	end
end

-- Messages that couldn't be read (secret) still count as unread.
function Store:AddUnreadOnly(key, opts, time, inMain)
	local channel = self:Ensure(key, opts)
	self:CountUnread(channel, inMain)
	channel.last = time or channel.last
	return channel
end

function Store:MarkRead(key)
	local channel = self.db.channels[key]
	if channel then
		channel.unread = 0
		channel.mainUnread = nil
	end
end

-- `mainOn`: whether the merged channel is in use (only then is it permanent).
function Store.IsDeletable(channel, mainOn)
	return channel.kind ~= "guild" and not (mainOn and channel.kind == "main")
end

-- Removes the channel with its whole history. Guild and the merged channel are permanent.
function Store:Delete(key)
	local channel = self.db.channels[key]
	if not channel or not Store.IsDeletable(channel, self.mainOn) then
		return false
	end
	self.db.channels[key] = nil
	return true
end

function Store:HasUnread(kind)
	for _, channel in pairs(self.db.channels) do
		if channel.unread > 0 and (not kind or channel.kind == kind) then
			return true
		end
	end
	return false
end

-- The merged channel counts no unread of its own: its count is that of the
-- unread lines it shows from other channels (`mainUnread`), and reading it
-- reads them there, leaving the lines that aren't in Main (say lines next to
-- emotes in Nearby) unread.
function Store:MergedUnread()
	local count = 0
	for _, channel in pairs(self.db.channels) do
		count = count + (channel.mainUnread or 0)
	end
	return count
end

function Store:MarkMergedRead()
	for _, channel in pairs(self.db.channels) do
		if channel.mainUnread then
			channel.unread = math.max(0, channel.unread - channel.mainUnread)
			channel.mainUnread = nil
		end
	end
end

-- Moves the history of the channels `keys` into channel `key` (created from
-- `opts`), in the order the lines arrived, and deletes them: Say and Yell
-- became Nearby (#50). Unread counts add up.
function Store:MergeInto(keys, key, opts)
	local lines, unread = {}, 0
	for _, from in ipairs(keys) do
		local channel = from ~= key and self.db.channels[from]
		if channel then
			for _, entry in ipairs(channel.messages) do
				lines[#lines + 1] = { entry = entry, order = #lines }
			end
			unread = unread + channel.unread
			self.db.channels[from] = nil
		end
	end
	if #lines == 0 and unread == 0 then
		return
	end
	local target = self:Ensure(key, opts)
	for _, entry in ipairs(target.messages) do
		lines[#lines + 1] = { entry = entry, order = #lines }
	end
	table.sort(lines, function(a, b)
		local ta, tb = a.entry.time or 0, b.entry.time or 0
		if ta ~= tb then
			return ta < tb
		end
		return a.order < b.order
	end)
	target.messages = {}
	for i, line in ipairs(lines) do
		target.messages[i] = line.entry
		target.last = math.max(target.last, line.entry.time or 0)
	end
	Trim(target.messages, self.limit)
	target.unread = target.unread + unread
end

-- Where the merged channel `key` answers: the channel of its latest line whose
-- channel still exists and can be written to. Returns that channel or nil.
function Store:ReplyChannel(key)
	local merged = self.db.channels[key]
	if not merged then
		return nil
	end
	for i = #merged.messages, 1, -1 do
		local source = merged.messages[i].sourceKey
		local channel = source and self.db.channels[source]
		if channel and not channel.readOnly then
			return channel
		end
	end
end

-- The channel with the latest activity, or nil when there is none yet. Opening
-- the chat there shows what just happened instead of an empty channel.
function Store:MostRecent()
	local best
	for _, channel in pairs(self.db.channels) do
		if
			channel.last > 0
			and not channel.silent
			and (not best or channel.last > best.last or (channel.last == best.last and channel.key < best.key))
		then
			best = channel
		end
	end
	return best
end

-- Channels in sidebar order: by kind order, then most recent activity first.
-- Guild is always listed so it can be opened before the first message.
function Store:Sorted(kindOrder)
	self:Ensure("guild", { kind = "guild", chatType = "GUILD", label = "Guild" })
	local list = {}
	for _, channel in pairs(self.db.channels) do
		list[#list + 1] = channel
	end
	table.sort(list, function(a, b)
		local ka, kb = kindOrder[a.kind] or 99, kindOrder[b.kind] or 99
		if ka ~= kb then
			return ka < kb
		end
		if a.last ~= b.last then
			return a.last > b.last
		end
		return a.key < b.key
	end)
	return list
end
