local _, ns = ...

local config = ns.config.chat
local C = ns.ChatInternal
local state = C.state
local History = ns.ChatHistory

-- Incoming messages: which channel each one belongs to, storing it there and
-- showing it as a preview or opening the chat for it (the visibility state is in Chat.lua).

-- Upvalues, as these run for every chat message.
local issecretvalue, Ambiguate, time = issecretvalue, Ambiguate, time

-- The game API History.Route looks things up with.
local lookups = {
	isSecret = issecretvalue,
	accountInfo = function(bnetID)
		return C_BattleNet.GetAccountInfoByID(bnetID)
	end,
	channelLabel = function(baseName)
		return ChatFrameUtil.ResolveChannelName(baseName) or baseName
	end,
	ambiguate = Ambiguate,
}

-- What a message of `def` arriving in channel `key` does. `mainKey` is Main's
-- key when the channel is merged into it (else false), `selected` the open
-- channel, `attended` and `hidden` the chat's state and `hasFocus()` whether
-- the player is typing. Returns whether the message counts as
-- unread, the channel it shows in (Main for merged channels) and what it does
-- besides: "open" that channel in the chat, "preview" it while the chat is
-- hidden, or nothing.
function C.Delivery(def, key, mainKey, selected, attended, hidden, hasFocus)
	local viewing = attended and (selected == key or (mainKey and selected == mainKey))
	local markUnread = not viewing and not def.outgoing
	-- Lines of merged channels show in Main.
	local show = mainKey or key
	if def.outgoing then
		return markUnread, show
	end
	-- `focus` channels (answers to /sui) open, also in the open chat, unless
	-- the player is typing into another channel.
	if def.focus then
		if hidden or selected == show or not hasFocus() then
			return markUnread, show, "open"
		end
		return markUnread, show
	end
	-- Lines of Main and the other channels that aren't quiet (busy public
	-- chat, NPCs, loot, ...) show as a preview instead of popping up the
	-- hidden chat (#69).
	if hidden and (mainKey or not def.quiet) then
		return markUnread, show, "preview"
	end
	return markUnread, show
end

local function Typing()
	return C.state.typing
end

-- Stores a message (`entry`, nil when its contents are secret) in channel `key`
-- and shows it according to `def` (see config.events).
function C.Receive(def, key, opts, entry)
	local main = C.IsMerged(def) and config.main
	-- A channel shown in the open heading's view (#78) counts as open.
	local viewed = state.selected
	local group = C.IsGroupKey(viewed) and C.Selected()
	if group and group.labels[key] then
		viewed = key
	end
	local markUnread, show, action = C.Delivery(def, key, main and main.key, viewed, C.Attended(), C.hidden, Typing)
	-- The line as it shows in `show`, for the preview.
	local shownChannel, shownEntry
	if not entry then
		C.store:AddUnreadOnly(key, opts, time(), main ~= false)
	else
		local channel = C.store:Add(key, opts, entry, markUnread, main ~= false)
		C.AppendEntry(channel, entry)
		shownChannel, shownEntry = channel, entry
		if main then
			local copy = History.Mirror(entry, key, C.Label(channel), channel.chatType)
			shownChannel, shownEntry = C.store:Add(main.key, main, copy, false), copy
			C.AppendEntry(shownChannel, copy)
		end
	end
	-- Lines whose contents are secret (chat lockdown) only light the badge:
	-- their placeholder ("… readable after the fight") says nothing.
	if action == "preview" and shownEntry and not shownEntry.pending and config.preview.enabled then
		C.ShowPreview(shownChannel, shownEntry)
	elseif action == "open" then
		if show ~= viewed then
			C.Peek(show)
		end
		C.StartAutoTimer(config.autoShowDuration)
	end
	C.Update()
end

-- A finished line (`colorType` names the chat type whose color it takes) in
-- the channel of `def`, which is its own channel options too.
function C.ReceiveLine(def, text, colorType)
	C.Receive(def, def.key, def, { time = time(), text = text, colorType = colorType })
end

-- What a chat event makes: the channel def, key and options and the entry
-- (nil when the contents are secret) of a message that arrived at `now`.
-- Returns nothing for messages that aren't shown or whose channel can't be
-- told (secret values).
local function Read(event, now, text, sender, ...)
	local def = config.events[event]
	local _, channelName, otherPlayer, _, _, channelIndex, baseName = ...
	local bnetID = select(11, ...)
	local secret = issecretvalue(text) or issecretvalue(sender)
	local chatType = event:sub(10)
	if def.format then
		if not secret then
			text = C.FormatLine(def, chatType, text, sender, channelName, otherPlayer, channelIndex, bnetID)
			if not text then
				return -- a notice that isn't shown as text
			end
		end
		sender = nil -- finished lines name whoever they are about in their text
	elseif def.textEmote then
		sender = nil -- text emotes name the sender in their text
	elseif not secret then
		text = C.ExpandExpressions(text, chatType, select(15, ...))
	end

	-- Character names are clickable (see C.FormatEntry); Battle.net names, our
	-- own and Discord users' in guild chat (no character to whisper; Blizzard
	-- links those as Discord users) aren't.
	local full = not issecretvalue(sender) and sender and History.FullName(sender, ns.OwnRealm())
	local player = not secret
		and not C.IsFromDiscord(select(16, ...))
		and not def.format
		and not def.textEmote
		and not def.bnet
		and not def.outgoing
		and sender
		and sender ~= ""
		and full
	local key, opts, source, sourceType, displayName =
		History.Route(def, sender, bnetID, channelIndex, baseName, channelName, full, config.cityChannels, lookups)
	-- Lines show whisper partners with the realm when it isn't the own one, everyone else by name only.
	if not def.format and not def.textEmote and not def.bnet and not issecretvalue(sender) then
		sender = Ambiguate(sender, def.kind == "whisper" and "none" or "short")
	end
	sender = displayName or sender
	if not key then
		return
	end
	local entry = not secret
		and History.BuildEntry(
			def,
			chatType,
			text,
			sender,
			player,
			source,
			sourceType,
			now,
			def.outgoing and UnitName("player")
		)
	return def, key, opts, entry or nil
end

-- Chat lines that arrived secret during the chat lockdown (encounters, PvP,
-- ...): the client hands addons only their chat line id then,
-- and the line can be read by it once the lockdown is over (#38). Each is
-- { event, time, lineID, args, n, key, mainKey }, `key`/`mainKey` where its
-- placeholder went (nil when its channel couldn't be told, e.g. a whisper).
local pending = {}

local function PendingText()
	return ns.T("… (readable after the fight)", "… (nach dem Kampf lesbar)")
end

local function UnreadableText()
	return ns.T("(could not be read)", "(nicht lesbar)")
end

-- The hidden text of those lines, shown live while the lockdown lasts (#94):
-- addon code can't read, compare or save it, but the message frame can show
-- it. By chat line id: { text, sender, colorType, emote, tint } (`text` and
-- `sender` secret values; `sender` nil where the text names the sender,
-- `colorType` the chat type whose color the whole line takes, nil for white
-- text; `emote` and `tint` as in config.events). Never saved: the placeholder in
-- the history gets the real line once the lockdown is over.
local live = {}

function C.LiveLine(lineID)
	return live[lineID]
end

local function KeepLive(def, event, lineID, text, sender)
	local named = def.format or def.textEmote
	live[lineID] = {
		text = text,
		sender = not named and sender or nil,
		colorType = def.textEmote and "EMOTE" or def.format and event:sub(10) or nil,
		emote = not named and def.emote or nil,
		tint = not named and def.tint or nil,
	}
end

-- A line whose channel can't be told while it is secret (a whisper: who sent
-- it is hidden) shows live in Main until it can be read and goes to its
-- channel (see C.ReadPending). It doesn't count as unread before.
local function ShowInMain(def, line)
	if not C.IsMerged(def) then
		return
	end
	local main = config.main
	local label = def.kind == "whisper" and ns.T("Whisper", "Flüstern") or ns.T("Channel", "Kanal")
	local copy = History.Mirror(History.Placeholder(line.time, line.lineID, PendingText()), nil, label, def.chatType)
	local channel = C.store:Add(main.key, main, copy, false)
	C.AppendEntry(channel, copy)
	line.mainKey, line.mainOnly = main.key, true
	C.Update()
end

-- Whether a secret line of `def` with chat line id `lineID` can be read
-- later. Battle.net whispers can't: their account id stays secret, so they
-- can't be told apart. Neither can outgoing whispers, whose line names us
-- rather than who they went to.
local function CanReadLater(def, lineID)
	return not def.bnet and not def.outgoing and not issecretvalue(lineID) and type(lineID) == "number" and lineID > 0
end

-- Keeps what the event said for the line `lineID` (secret values are left out:
-- they are read again by line id).
local function Remember(event, now, lineID, ...)
	local n = select("#", ...)
	local args = {}
	for i = 1, n do
		local value = select(i, ...)
		if not issecretvalue(value) then
			args[i] = value
		end
	end
	local line = { event = event, time = now, lineID = lineID, args = args, n = n }
	pending[#pending + 1] = line
	return line
end

-- A whisper from a player the player database marked (#45): a warning with the reason
-- under it, in the whisper's channel.
local function WarnAfterWhisper(event, sender, def, key, opts, now)
	local warning = event == "CHAT_MSG_WHISPER" and ns.BlockedWhisperWarning and ns.BlockedWhisperWarning(sender)
	if warning then
		C.Receive(def, key, opts, { time = now, text = warning, colorType = "SYSTEM" })
	end
end

-- Whether a guild line comes from Discord: the event's discordInfo (its 18th
-- argument) names a Discord user, as Blizzard's chat checks.
function C.IsFromDiscord(discordInfo)
	if type(discordInfo) ~= "table" then
		return false
	end
	local userID = discordInfo.userID
	return not issecretvalue(userID) and userID ~= nil and userID ~= 0
end

-- Like Blizzard's chat, a line goes through the message event filters
-- (ChatFrameUtil.AddMessageEventFilter: Blizzard's own, e.g. the summary of
-- players joining a battleground, and other addons' spam filters), which may
-- drop it or change its first 14 arguments (`...`: text, sender, ...).
-- Returns whether it is dropped, else the arguments to use and their count
-- (nil when no filter could run). Lines with a secret argument aren't
-- filtered: Blizzard's filters skip those too.
function C.FilterMessage(event, ...)
	local process = ChatFrameUtil.ProcessMessageEventFilters
	if not process or not DEFAULT_CHAT_FRAME then
		return false
	end
	local args = { ... }
	for i = 1, 14 do
		if issecretvalue(args[i]) then
			return false
		end
	end
	local results = { process(DEFAULT_CHAT_FRAME, event, unpack(args, 1, 14)) }
	if results[1] then
		return true
	end
	for i = 1, 14 do
		args[i] = results[i + 1]
	end
	return false, args, math.max(select("#", ...), 14)
end

-- Message contents may be secret during the chat lockdown: those are stored as
-- a placeholder and read once it ends (C.ReadPending); without a chat line id
-- they only light up the channel as unread.
local function OnMessage(event, text, sender, ...)
	local now = time()
	local lineID = select(9, ...)
	local line = (issecretvalue(text) or issecretvalue(sender))
		and CanReadLater(config.events[event], lineID)
		and Remember(event, now, lineID, ...)
	if line then
		KeepLive(config.events[event], event, lineID, text, sender)
	end
	local def, key, opts, entry = Read(event, now, text, sender, ...)
	if not def then
		if line then
			ShowInMain(config.events[event], line)
		end
		return
	end
	if line and not entry then
		entry = History.Placeholder(now, lineID, PendingText())
		line.key = key
		line.mainKey = C.IsMerged(def) and config.main.key
	end
	C.Receive(def, key, opts, entry)
	if entry then
		WarnAfterWhisper(event, sender, def, key, opts, now)
	end
end

function C.OnChatMessage(event, ...)
	-- Like Blizzard's chat: a line whose sender is hidden in the cinematic
	-- letterbox (16th argument) only shows there, not in the chat.
	local hideSenderInLetterbox = select(16, ...)
	if not issecretvalue(hideSenderInLetterbox) and hideSenderInLetterbox then
		return
	end
	local discard, args, n = C.FilterMessage(event, ...)
	if discard then
		return
	end
	if args then
		OnMessage(event, unpack(args, 1, n))
	else
		OnMessage(event, ...)
	end
end

-- Puts `entry` (nil: the line isn't shown after all) in place of the
-- placeholder of `line`, in its channel and in Main.
local function Fill(line, entry)
	local channel = C.store:Get(line.key)
	if not channel then
		return
	end
	C.store:Fill(line.key, line.lineID, entry)
	if line.mainKey then
		local copy = entry and History.Mirror(entry, line.key, C.Label(channel), channel.chatType)
		C.store:Fill(line.mainKey, line.lineID, copy)
	end
end

-- Reads the lines kept during the chat lockdown once it is over: placeholders
-- get their message, lines whose channel wasn't known then (whispers) arrive
-- now, with the time they were sent.
function C.ReadPending()
	if #pending == 0 or C.InLockdown() then
		return
	end
	local lines = pending
	pending = {}
	for _, line in ipairs(lines) do
		live[line.lineID] = nil
		local text = C_ChatInfo.GetChatLineText(line.lineID)
		local sender = C_ChatInfo.GetChatLineSenderName(line.lineID)
		local readable = not issecretvalue(text) and not issecretvalue(sender) and text ~= nil and sender ~= nil
		local def, key, opts, entry
		if readable then
			-- One line failing to read mustn't lose the others.
			local ok
			ok, def, key, opts, entry = pcall(Read, line.event, line.time, text, sender, unpack(line.args, 1, line.n))
			if not ok then
				readable, def, key, opts, entry = false, nil, nil, nil, nil
			end
		end
		if line.key then
			if not readable then
				entry = { text = UnreadableText() }
			end
			Fill(line, entry)
		elseif line.mainOnly then
			-- Shown in Main during the lockdown: now in its channel (and Main) as usual.
			C.store:Fill(line.mainKey, line.lineID, not entry and { text = UnreadableText() } or nil)
			if entry then
				C.Receive(def, key, opts, entry)
				WarnAfterWhisper(line.event, sender, def, key, opts, line.time)
			end
		elseif entry then
			C.Receive(def, key, opts, entry)
			WarnAfterWhisper(line.event, sender, def, key, opts, line.time)
		end
	end
	C.RenderMessages(C.Selected())
	C.Update()
end

-- A line in System when the chat lockdown starts or ends (`logLockdown`), to
-- see when it is on: in instances, but not in every fight there (#94).
local lockedDown = false

local function NoteLockdown()
	local now = C.InLockdown()
	if now == lockedDown then
		return
	end
	lockedDown = now
	if config.logLockdown then
		local text = now
				and ns.T(
					"Chat lockdown: messages show without names or links until it ends; write with /p, /g, /w Name or R.",
					"Chat-Sperre: Nachrichten erscheinen bis zu ihrem Ende ohne Namen und Links; schreibe mit /p, /g, /w Name oder R."
				)
			or ns.T("Chat lockdown over.", "Chat-Sperre vorbei.")
		C.ReceiveLine(config.notices.system, text, "SYSTEM")
	end
	C.RefreshInput()
end

-- The chat lockdown comes with the addon restrictions (boss encounters, PvP, ...).
function C.SetupLockdown()
	C.store:ForgetPending(UnreadableText())
	lockedDown = C.InLockdown()
	ns.OnRestrictionsChanged(function()
		NoteLockdown()
		C.ReadPending()
	end)
end

-- Lines written straight into Blizzard's main chat window (#78): other
-- addons' DEFAULT_CHAT_FRAME:AddMessage, print(), Blizzard's own lines without
-- a chat event (/raidinfo without lockouts, the battleground's summary of who
-- joined, unknown slash commands, ...). That window is never shown, so they go
-- to System. Lines it writes for an event taken here already are left out:
-- chat messages (C.OnChatMessage, or left out on purpose) and the notices
-- (Notices.lua). `chatFrameEvent` is the event the window is handling.
local chatFrameEvent
-- The last line taken, so print() (which writes through AddMessage) doesn't
-- add it again; SECRET_LINE for one that was secret.
local lastCaptured
local SECRET_LINE = {}
local capturing = false

-- Blizzard's Camelot chat writes its level-up lines (and the stat gains) on
-- PLAYER_LEVEL_UP; the level-up notice is Notices.lua's (PLAYER_LEVEL_CHANGED).
local alsoTaken = { PLAYER_LEVEL_UP = true }

local function TakenElsewhere(event)
	return event:sub(1, 8) == "CHAT_MSG" or C.noticeEvents[event] ~= nil or alsoTaken[event] ~= nil
end

-- The message of the day is a notice of its own (Notices.lua); Blizzard's
-- window also writes it when it registers for it late (UPDATE_CHAT_WINDOWS).
local function IsMotd(text)
	local prefix = GUILD_MOTD_TEMPLATE and GUILD_MOTD_TEMPLATE:match("^(.-)%%s")
	return prefix ~= nil and prefix ~= "" and text:sub(1, #prefix) == prefix
end

local function Capture(text)
	-- Ours (/sui replies, see ns.Print) open System; everything else only
	-- counts as unread there.
	local def = ns.printing and config.print or config.notices.system
	if issecretvalue(text) then
		lastCaptured = SECRET_LINE
		C.Receive(def, def.key, def, nil)
		return
	end
	if type(text) == "number" then
		text = tostring(text)
	end
	if type(text) ~= "string" or text == "" or IsMotd(text) then
		return
	end
	lastCaptured = text
	C.ReceiveLine(def, text, "SYSTEM")
end

-- AddMessage on Blizzard's main chat window (`text` and what follows).
function C.OnAddMessage(_, text)
	if capturing or (chatFrameEvent and TakenElsewhere(chatFrameEvent)) then
		return
	end
	-- A line failing here mustn't come back through an error printed to chat.
	capturing = true
	ns.SafeCall(Capture, text)
	capturing = false
end

-- Blizzard's chat window handles each event in OnEvent, starting with
-- ConfigEventHandler: the event is known from there until OnEvent is through.
function C.SetupChatFrameCapture()
	local frame = DEFAULT_CHAT_FRAME
	hooksecurefunc(frame, "ConfigEventHandler", function(_, event)
		chatFrameEvent = event
	end)
	frame:HookScript("OnEvent", function()
		chatFrameEvent = nil
	end)
	hooksecurefunc(frame, "AddMessage", C.OnAddMessage)
end

-- Addon output (print()) normally lands in Blizzard's chat, which is never
-- shown; it goes to the System channel instead. Our own (/sui replies, see
-- ns.Print) opens it, since it answers something just typed; other addons'
-- output only counts as unread. print() writes through Blizzard's main chat
-- window, where it is taken already (C.OnAddMessage); this only takes it when
-- another print handler sends it elsewhere.
function C.OnPrint(...)
	local captured = lastCaptured
	lastCaptured = nil
	local def = ns.printing and config.print or config.notices.system
	local parts = {}
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if issecretvalue(value) then
			if captured ~= SECRET_LINE then
				C.Receive(def, def.key, def, nil)
			end
			return
		end
		parts[i] = tostring(value)
	end
	local line = table.concat(parts, " ")
	if line ~= captured then
		C.ReceiveLine(def, line, "SYSTEM")
	end
end
