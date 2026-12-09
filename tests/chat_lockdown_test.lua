-- Run with: lua tests/chat_lockdown_test.lua  (from the repo root)
-- Chat lines that arrive secret during the chat lockdown (encounters, ...)
-- are kept as placeholders and read once it is over (#38).
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

-- The client: chat lines are read back by line id once the lockdown is over.
local SECRET = fake.Secret("hidden")
local lockdown = true
local lines = {}
_G.issecretvalue = fake.IsSecret
_G.Ambiguate = function(name)
	return (name:gsub("%-.*", ""))
end
_G.time = function()
	return 100
end
_G.GetNormalizedRealmName = function()
	return "Realm"
end
_G.UnitGUID = function()
	return "Player-1-0000000A"
end
_G.UnitName = function()
	return "Me"
end
_G.C_ChatInfo = {
	InChatMessagingLockdown = function()
		return lockdown
	end,
	GetChatLineText = function(lineID)
		if lockdown then
			return SECRET
		end
		return lines[lineID] and lines[lineID].text
	end,
	GetChatLineSenderName = function(lineID)
		if lockdown then
			return SECRET
		end
		return lines[lineID] and lines[lineID].sender
	end,
}

-- Message event filters, as Blizzard's registry runs them: the first that
-- discards wins, others may replace the arguments.
local filters = {}
local filtered = 0
_G.DEFAULT_CHAT_FRAME = {}
_G.ChatFrameUtil = {
	ProcessMessageEventFilters = function(frame, event, ...)
		assert(frame == DEFAULT_CHAT_FRAME)
		local args = { ... }
		for _, filter in ipairs(filters[event] or {}) do
			filtered = filtered + 1
			local results = { filter(frame, event, unpack(args, 1, 14)) }
			if results[1] then
				return true
			end
			if results[2] then
				args = { unpack(results, 2, 15) }
			end
		end
		return false, unpack(args, 1, 14)
	end,
}

local party = { kind = "group", key = "party", chatType = "PARTY", merge = "party" }
local ns = {
	T = function(en)
		return en
	end,
	config = {
		chat = {
			main = { enabled = true, key = "main", kind = "main", channels = { party = true, whisper = true } },
			events = {
				CHAT_MSG_PARTY = party,
				CHAT_MSG_WHISPER = { kind = "whisper", chatType = "WHISPER", merge = "whisper" },
				CHAT_MSG_BN_WHISPER = { kind = "whisper", chatType = "BN_WHISPER", merge = "whisper", bnet = true },
				CHAT_MSG_GUILD = { kind = "group", key = "guild", chatType = "GUILD" },
				CHAT_MSG_YELL = { kind = "nearby", key = "nearby", chatType = "SAY", tint = "YELL" },
			},
			cityChannels = {},
			autoShowDuration = 10,
			preview = { enabled = true },
		},
	},
	ChatInternal = { state = {}, hidden = true },
}
loadAddonFile("Core/Realm.lua", ns)
loadAddonFile("Modules/Chat/History.lua", ns)
loadAddonFile("Modules/Chat/Receive.lua", ns)
local C, History = ns.ChatInternal, ns.ChatHistory
local config = ns.config.chat
-- From Input.lua.
C.InLockdown = function()
	return lockdown
end

C.store = History.New({}, 10, true)
C.store:Ensure("main", config.main)
C.ui = {}
local rendered = 0
C.IsMerged = function(def)
	return def.merge ~= nil and config.main.channels[def.merge] == true
end
C.Attended = function()
	return false
end
C.Label = function(channel)
	return channel.label or channel.key
end
C.AppendEntry = function() end
C.IsGroupKey = function()
	return false
end
C.ExpandExpressions = function(text)
	return text
end
C.Peek = function() end
local previews = {}
C.ShowPreview = function(channel, entry)
	previews[#previews + 1] = { key = channel.key, entry = entry }
end
C.StartAutoTimer = function() end
C.Update = function() end
C.Selected = function() end
C.RenderMessages = function()
	rendered = rendered + 1
end

-- A chat event: text, sender, then the rest up to the line id (11th argument).
local function Event(event, text, sender, lineID)
	C.OnChatMessage(event, text, sender, "", "", "", "", 0, 0, "", 0, lineID, SECRET, SECRET)
end

local function Messages(key)
	return C.store:Get(key).messages
end

-- Whispers from players the notes marked get a warning line under them (#45).
ns.BlockedWhisperWarning = function(sender)
	return sender:match("^Ann") and "Careful, Ann is marked: guild <X>" or nil
end

-- During the lockdown: a party line becomes a placeholder, a whisper can't be placed yet.
Event("CHAT_MSG_PARTY", SECRET, SECRET, 11)
lines[11] = { text = "need heal", sender = "Bob-Realm" }
Event("CHAT_MSG_PARTY", SECRET, SECRET, 12) -- the client can't read this one back
Event("CHAT_MSG_WHISPER", SECRET, SECRET, 13)
lines[13] = { text = "psst", sender = "Ann-Other" }
Event("CHAT_MSG_BN_WHISPER", SECRET, SECRET, 15) -- its account id stays secret: not kept
lines[15] = { text = "lost", sender = "Cid" }
check(#Messages("party") == 2 and Messages("party")[1].pending == 11, "placeholder in the party channel")
check(Messages("party")[1].text:find("readable after the fight", 1, true), "placeholder says when")
check(#Messages("main") == 3 and Messages("main")[1].pending == 11, "placeholder mirrored in Main")
-- Shown live while it lasts (#94): the hidden text, never stored.
local liveLine = C.LiveLine(11)
check(liveLine and liveLine.text == SECRET and liveLine.sender == SECRET, "party line shown live")
check(C.LiveLine(15) == nil, "Battle.net whisper not kept")
check(not liveLine.emote and not liveLine.tint, "a party line is no emote")
local inMain = Messages("main")[3]
check(inMain.pending == 13 and inMain.source == "Whisper" and not inMain.sourceKey, "whisper shown live in Main")
check(C.LiveLine(13).text == SECRET, "with its hidden text")
check(C.store:Get("party").unread == 2, "placeholders count as unread")
check(C.store:Get("whisper:Ann-Other") == nil, "whisper partner unknown during the lockdown")
check(#previews == 0, "placeholders don't preview")

C.ReadPending()
check(Messages("party")[1].pending == 11 and rendered == 0, "nothing read while still locked down")

-- The lockdown ends.
lockdown = false
_G.time = function()
	return 500
end
C.ReadPending()
local filled = Messages("party")[1]
check(filled.text == "need heal" and filled.sender == "Bob" and filled.player == "Bob-Realm", "party line filled")
check(filled.time == 100 and not filled.pending, "keeps the time it arrived")
check(Messages("main")[1].text == "need heal" and Messages("main")[1].sourceKey == "party", "Main copy filled")
check(Messages("party")[2].text == "(could not be read)", "unreadable line says so")
check(C.store:Get("party").unread == 2, "filling doesn't count unread again")
local whisper = C.store:Get("whisper:Ann-Other")
check(whisper and whisper.messages[1].text == "psst", "whisper arrives after the lockdown")
check(whisper.messages[1].time == 100, "with the time it was sent")
check(whisper.messages[2].text:find("Ann is marked", 1, true) and whisper.messages[2].time == 100, "warned after")
check(whisper.unread == 2, "unread, with the warning")
check(rendered == 1, "the open channel is drawn again")
check(#C.store:Sorted({}) == 4, "no channel for the Battle.net whisper") -- main, party, guild, Ann
check(C.LiveLine(11) == nil and C.LiveLine(13) == nil, "live text dropped once read")
local mainLines = Messages("main")
for _, entry in ipairs(mainLines) do
	check(not entry.pending, "no placeholder left in Main")
end
check(mainLines[3].text == "psst" and mainLines[3].sourceKey == "whisper:Ann-Other", "whisper now in Main as usual")

C.ReadPending()
check(rendered == 1, "nothing left to read")

-- Readable lines (outside the lockdown) are stored right away.
Event("CHAT_MSG_PARTY", "hi", "Bob-Realm", 14)
check(Messages("party")[3].text == "hi", "readable line stored as it comes")
check(previews[#previews].key == "main" and previews[#previews].entry.text == "hi", "and previews from Main")
-- A character whisper: no Battle.net account id.
local function Whisper(text, sender, lineID)
	C.OnChatMessage("CHAT_MSG_WHISPER", text, sender, "", "", "", "", 0, 0, "", 0, lineID, 0, "")
end
Whisper("hello", "Ann-Other", 16)
local annLines = C.store:Get("whisper:Ann-Other").messages
check(annLines[3].text == "hello" and annLines[4].text:find("marked", 1, true), "readable whisper warned right away")
Whisper("yo", "Bob-Realm", 17)
check(#C.store:Get("whisper:Bob-Realm").messages == 1, "unmarked whisperer: no warning")

-- Like Blizzard's chat: a line hidden in the cinematic letterbox (16th
-- argument) isn't stored; a Discord user in guild chat (18th) has no
-- clickable character name.
local function Guild(text, sender, lineID, hideSender, discordInfo)
	C.OnChatMessage(
		"CHAT_MSG_GUILD",
		text,
		sender,
		"",
		"",
		"",
		"",
		0,
		0,
		"",
		0,
		lineID,
		0,
		"",
		nil,
		nil,
		hideSender,
		nil,
		discordInfo
	)
end
Guild("from a cutscene", "Bob-Realm", 18, true)
check(C.store:Get("guild") == nil or #C.store:Get("guild").messages == 0, "letterbox line not stored")
Guild("hi from discord", "Dee", 19, false, { userID = 77 })
local guildLines = C.store:Get("guild").messages
check(
	guildLines[#guildLines].text == "hi from discord" and not guildLines[#guildLines].player,
	"Discord user not linked"
)
Guild("hi from game", "Bob-Realm", 20, false, { userID = 0 })
check(guildLines[#guildLines].player == "Bob-Realm", "character in guild chat linked")
check(not C.IsFromDiscord(nil) and not C.IsFromDiscord({ userID = SECRET }), "no or secret Discord info")
print("letterbox and Discord ok")

-- Message event filters (#69): a filter drops spam, another changes the text.
filters.CHAT_MSG_GUILD = {
	function(_, _, text)
		return text:find("gold", 1, true) ~= nil
	end,
	function(_, _, text, ...)
		return false, text:gsub("darn", "d*rn"), ...
	end,
}
local before = #guildLines
Guild("cheap gold", "Bob-Realm", 22, false, { userID = 0 })
check(#guildLines == before, "a line a filter discards isn't stored")
Guild("darn it", "Bob-Realm", 23, false, { userID = 0 })
check(guildLines[#guildLines].text == "d*rn it", "a filter may change the text")
check(guildLines[#guildLines].player == "Bob-Realm", "the other arguments stay")
filtered = 0
lockdown = true
Event("CHAT_MSG_GUILD", SECRET, SECRET, 24)
check(filtered == 0, "secret lines aren't filtered")
lockdown = false
filters.CHAT_MSG_GUILD = nil
print("message filters ok")

-- A yell during the lockdown shows live in the yell color, as it will once read.
lockdown = true
Event("CHAT_MSG_YELL", SECRET, SECRET, 21)
check(C.LiveLine(21).tint == "YELL" and C.LiveLine(21).sender == SECRET, "live yell keeps its tint")
lockdown = false

-- A line in System when the lockdown starts and ends (#94).
do
	local handlers, timers = {}, {}
	ns.RegisterEvent = function(event, handler)
		handlers[event] = handler
	end
	-- As Core/Init.lua: both events, a frame later.
	ns.OnRestrictionsChanged = function(fn)
		local function Soon()
			C_Timer.After(0, fn)
		end
		ns.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", Soon)
		ns.RegisterEvent("PLAYER_REGEN_ENABLED", Soon)
	end
	_G.C_Timer = {
		After = function(_, callback)
			timers[#timers + 1] = callback
		end,
	}
	local function Fire(event)
		handlers[event](event)
		local due = timers
		timers = {}
		for _, callback in ipairs(due) do
			callback()
		end
	end
	local refreshed = 0
	C.RefreshInput = function()
		refreshed = refreshed + 1
	end
	config.notices = { system = { kind = "system", key = "system", chatType = "SYSTEM", readOnly = true } }
	config.logLockdown = true
	C.SetupLockdown()
	lockdown = true
	Fire("ADDON_RESTRICTION_STATE_CHANGED")
	local system = Messages("system")
	check(#system == 1 and system[1].text:find("Chat lockdown:", 1, true), "start noted")
	check(refreshed == 1, "input hint refreshed")
	Fire("PLAYER_REGEN_ENABLED")
	check(#system == 1, "no change, no line")
	lockdown = false
	Fire("ADDON_RESTRICTION_STATE_CHANGED")
	check(#system == 2 and system[2].text == "Chat lockdown over.", "end noted")
	config.logLockdown = false
	lockdown = true
	Fire("ADDON_RESTRICTION_STATE_CHANGED")
	check(#system == 2 and refreshed == 3, "switched off: no line, hint still refreshed")
	lockdown = false
end
print("lockdown notes ok")

-- Lines written straight into Blizzard's main chat window (#78) go to System,
-- unless they belong to an event taken already; print() isn't taken twice.
do
	_G.GUILD_MOTD_TEMPLATE = "Guild Message of the Day: %s"
	ns.SafeCall = function(fn, ...)
		return pcall(fn, ...)
	end
	config.print = { kind = "system", key = "system", chatType = "SYSTEM", readOnly = true, focus = true }
	C.noticeEvents = { TIME_PLAYED_MSG = true }
	-- Blizzard's window: OnEvent runs ConfigEventHandler first, then writes.
	local scripts = {}
	local frame = {
		ConfigEventHandler = function() end,
		AddMessage = function() end,
		HookScript = function(_, script, hook)
			scripts[script] = hook
		end,
	}
	_G.hooksecurefunc = fake.HookSecureFunc
	_G.DEFAULT_CHAT_FRAME = frame
	C.SetupChatFrameCapture()
	local function OnEvent(event, line)
		frame:ConfigEventHandler(event)
		if line then
			frame:AddMessage(line, 1, 1, 0, 1)
		end
		scripts.OnEvent(frame, event)
	end
	local system = Messages("system")
	local count = #system

	frame:AddMessage("Addon says hi", 1, 1, 0)
	check(#system == count + 1 and system[#system].text == "Addon says hi", "another addon's line in System")
	check(system[#system].colorType == "SYSTEM", "in the system color")
	OnEvent("CHAT_MSG_SYSTEM", "Bob has come online.")
	OnEvent("TIME_PLAYED_MSG", "Total time played: 1 day")
	check(#system == count + 1, "lines of events taken already aren't taken again")
	-- The Camelot chat's level-up lines: the notice is Notices.lua's (PLAYER_LEVEL_CHANGED).
	frame:ConfigEventHandler("PLAYER_LEVEL_UP")
	frame:AddMessage("Congratulations, you have reached level 10!", 1, 1, 0, 1)
	frame:AddMessage("You have gained 14 hit points and 20 mana.", 1, 1, 0, 1)
	frame:AddMessage("Your Stamina increases by 1.", 1, 1, 0, 1)
	scripts.OnEvent(frame, "PLAYER_LEVEL_UP")
	check(#system == count + 1, "Blizzard's level-up and stat lines aren't taken")
	OnEvent("UPDATE_INSTANCE_INFO", "You are not saved to any instances.")
	check(system[#system].text == "You are not saved to any instances.", "Blizzard's lines without a chat event")
	frame:AddMessage("Guild Message of the Day: raid at 8")
	check(
		system[#system].text ~= "Guild Message of the Day: raid at 8",
		"the message of the day is a notice of its own"
	)
	count = #system
	frame:AddMessage(SECRET)
	check(#system == count and C.store:Get("system").unread > 0, "a secret line only counts as unread")

	-- print() writes through the window: taken there, not again by the print hook.
	-- Blizzard's print handler joins the arguments; a secret one makes the line secret.
	local function Print(...)
		local parts = { ... }
		for i, part in ipairs(parts) do
			if part == SECRET then
				parts = SECRET
				break
			end
			parts[i] = tostring(part)
		end
		frame:AddMessage(parts == SECRET and SECRET or table.concat(parts, " "))
		C.OnPrint(...)
	end
	count = #system
	Print("hello", 42)
	check(#system == count + 1 and system[#system].text == "hello 42", "a print taken once")
	C.OnPrint("elsewhere") -- a print handler that doesn't write into the window
	check(#system == count + 2 and system[#system].text == "elsewhere", "a print not written there still shows")
	ns.printing = true
	Print("/sui answer")
	ns.printing = false
	check(system[#system].text == "/sui answer" and #system == count + 3, "our own print")
	local unread = C.store:Get("system").unread
	C.OnPrint("x", SECRET)
	check(#system == count + 3 and C.store:Get("system").unread == unread + 1, "a secret print only counts as unread")
	Print(SECRET)
	check(C.store:Get("system").unread == unread + 2, "a secret print taken in the window counts once")

	-- A line failing to be taken doesn't loop through an error printed to chat.
	local receiveLine = C.ReceiveLine
	C.ReceiveLine = function()
		frame:AddMessage("error!")
		error("broken")
	end
	frame:AddMessage("breaks")
	C.ReceiveLine = receiveLine
	check(system[#system].text == "/sui answer", "no loop")
end
print("chat window lines ok")

print("chat lockdown tests passed")
