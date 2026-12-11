-- Run with: lua tests/chat_view_test.lua  (from the repo root)
-- What the channel view's message frame gets (stevio-ui-chat/Chat/View.lua): a line
-- appended to the open channel, a heading's view (#78) and date lines.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- Days are hundreds: 150 and 199 are one day, 250 the next.
_G.date = function(dateFormat, t)
	return dateFormat == "%H:%M" and ("t" .. t) or ("d" .. math.floor(t / 100))
end
_G.ChatTypeInfo = {}

local ns = {
	config = { style = {} },
	T = function(english)
		return english
	end,
}
loadAddonFile("stevio-ui-chat/Chat/Config.lua", ns)
loadAddonFile("stevio-ui-chat/Chat/History.lua", ns)
loadAddonFile("stevio-ui-chat/Chat/Shared.lua", ns)
loadAddonFile("stevio-ui-chat/Chat/View.lua", ns)
local C, History = ns.ChatInternal, ns.ChatHistory
local config = ns.config.chat

-- The message frame: what was added since the last look.
local added, maxLines = {}, nil
C.ui.messages = {
	AddMessage = function(_, line)
		added[#added + 1] = line
	end,
	Clear = function()
		added = {}
	end,
	SetMaxLines = function(_, lines)
		maxLines = lines
	end,
	ScrollToBottom = function() end,
}
local live = {}
C.LiveLine = function(lineID)
	return live[lineID]
end
local function Added()
	local lines = added
	added = {}
	return lines
end
local function IsDayLine(line)
	return line:find("——", 1, true) ~= nil
end

C.store = History.New({}, 10, false)
local store = C.store
local party = { kind = "group", key = "party", chatType = "PARTY" }
local npc = { kind = "npc", key = "npc", chatType = "MONSTER_SAY", readOnly = true }
local system = { kind = "system", key = "system", chatType = "SYSTEM", readOnly = true }

local function Store(key, opts, entry)
	local channel = store:Add(key, opts, entry, false, false)
	C.AppendEntry(channel, entry)
	return channel
end

-- The open channel: a date line only before the first line of a day.
C.state.selected = "party"
Store("party", party, { time = 150, sender = "Bob", text = "one" })
local lines = Added()
check(#lines == 2 and IsDayLine(lines[1]) and lines[2]:find("one", 1, true), "first line: date line first")
Store("party", party, { time = 160, sender = "Bob", text = "two" })
lines = Added()
check(#lines == 1 and lines[1]:find("two", 1, true), "same day: no date line")
Store("party", party, { time = 250, sender = "Bob", text = "three" })
lines = Added()
check(#lines == 2 and IsDayLine(lines[1]), "next day: a date line")

-- Lines of other channels don't show in it.
Store("npc", npc, { time = 260, text = "Grr.", colorType = "MONSTER_SAY" })
check(#Added() == 0, "another channel's line isn't shown")

-- A heading's view (the log): lines of its channels, tagged with their row.
C.state.selected = "group:log"
C.RenderMessages(C.Selected())
lines = Added()
check(
	#lines == 2 and IsDayLine(lines[1]) and lines[2]:find("|hNPC|h", 1, true),
	"the log's view: " .. table.concat(lines, " / ")
)
Store("system", system, { time = 270, text = "Bob is online.", colorType = "SYSTEM" })
lines = Added()
check(#lines == 1 and lines[1]:find("|hSystem|h", 1, true), "a new line in a channel of the view shows, tagged")
check(lines[1]:find("channel:system", 1, true), "its tag opens the channel")
Store("system", system, { time = 350, text = "Next day.", colorType = "SYSTEM" })
lines = Added()
check(#lines == 2 and IsDayLine(lines[1]), "the view's own last line decides the date line")
Store("party", party, { time = 360, sender = "Bob", text = "not here" })
check(#Added() == 0, "a channel outside the view isn't shown")
C.RenderMessages(C.Selected())
check(maxLines == 2 * config.historyLimit * 2, "room for the lines of all its channels: " .. tostring(maxLines))
check(#Added() == 5, "redrawn: three lines over two days")

-- A single channel again: the frame holds one channel's lines.
C.state.selected = "party"
C.RenderMessages(C.Selected())
check(maxLines == config.historyLimit * 2, "one channel's room")
check(#Added() == 7, "its four lines over three days")

-- A line kept during the chat lockdown shows its hidden text live (#94).
live[7] = { text = "need heal", sender = "Ann" }
Store("party", party, History.Placeholder(370, 7, "… (readable after the fight)"))
lines = Added()
check(#lines == 1 and lines[1]:find("Ann", 1, true) and lines[1]:find("need heal", 1, true), "live line: " .. lines[1])

print("chat view tests passed")
