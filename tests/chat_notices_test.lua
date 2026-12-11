-- Run with: lua tests/chat_notices_test.lua  (from the repo root)
-- Lines Blizzard writes into its chat window without a chat event go to the
-- channels named in config.notices, worded like Blizzard's.
local check, loadAddonFile = dofile("tests/helpers.lua")

_G.TIME_PLAYED_TOTAL = "Total time played: %s"
_G.TIME_PLAYED_LEVEL = "Time played this level: %s"
_G.TIME_DAYHOURMINUTESECOND = "%d days, %d hours, %d minutes, %d seconds"
_G.GUILD_MOTD_TEMPLATE = "Guild Message of the Day: %s"
_G.LEVEL_UP = "|Hlevelup:%d|h[Level %d]|h"
_G.LEVEL_UP_NO_LINK = "Level %d"
_G.BN_CHAT_CONNECTED = "Connected"
_G.Enum = { GameRule = { ChatLinkLevelToastsDisabled = 1 } }
_G.C_GameRules = {
	IsGameRuleActive = function()
		return false
	end,
}
_G.C_PlayerInfo = {
	IsPlayerNPERestricted = function()
		return false
	end,
}
-- Blizzard's display functions, as in ChatFrameUtil.lua: they only call
-- AddMessage on the frame they are given.
_G.ChatFrameUtil = {
	TimeBreakDown = function(t)
		return 0, 0, 0, t
	end,
	DisplayTimePlayed = function(frame, total, level)
		frame:AddMessage(format(TIME_PLAYED_TOTAL, format(TIME_DAYHOURMINUTESECOND, 0, 0, 0, total)), 1, 1, 0, 1)
		frame:AddMessage(format(TIME_PLAYED_LEVEL, format(TIME_DAYHOURMINUTESECOND, 0, 0, 0, level)), 1, 1, 0, 1)
	end,
	DisplayGMOTD = function(frame, motd)
		if motd and motd ~= "" then
			frame:AddMessage(format(GUILD_MOTD_TEMPLATE, motd), 0, 1, 0, 2)
		end
	end,
}
_G.format = string.format

local handlers = {}
local ns = {
	config = {
		chat = {
			notices = { system = { key = "system" }, guildMotd = { key = "guild" }, levelUp = { key = "progress" } },
		},
	},
	ChatInternal = {},
	RegisterEvent = function(event, handler)
		handlers[event] = handler
	end,
}
local C = ns.ChatInternal
local received = {}
C.ReceiveLine = function(def, text, colorType)
	received[#received + 1] = { key = def.key, text = text, colorType = colorType }
end
loadAddonFile("stevio-ui-chat/Chat/Notices.lua", ns)
C.SetupNotices()

handlers.TIME_PLAYED_MSG("TIME_PLAYED_MSG", 10, 5)
check(#received == 2 and received[1].key == "system", "/played: two lines in System")
check(received[1].text == "Total time played: 0 days, 0 hours, 0 minutes, 10 seconds", received[1].text)
check(received[2].text:find("this level", 1, true) and received[2].colorType == "SYSTEM", "worded by Blizzard")

received = {}
handlers.GUILD_MOTD("GUILD_MOTD", "raid at 8")
check(#received == 1 and received[1].key == "guild" and received[1].colorType == "GUILD", "message of the day in Guild")
check(received[1].text == "Guild Message of the Day: raid at 8", "worded by Blizzard")
handlers.GUILD_MOTD("GUILD_MOTD", "")
check(#received == 1, "no message of the day: no line")

received = {}
handlers.PLAYER_LEVEL_CHANGED("PLAYER_LEVEL_CHANGED", 9, 10, true)
check(#received == 1 and received[1].key == "progress" and received[1].text:find("Level 10", 1, true), "level up")
handlers.PLAYER_LEVEL_CHANGED("PLAYER_LEVEL_CHANGED", 10, 10, true)
handlers.PLAYER_LEVEL_CHANGED("PLAYER_LEVEL_CHANGED", 0, 10, true)
check(#received == 1, "no level up, no line")

received = {}
handlers.BN_CONNECTED("BN_CONNECTED", true)
check(#received == 0, "suppressed notice")
handlers.BN_CONNECTED("BN_CONNECTED", false)
check(#received == 1 and received[1].text == "Connected", "Battle.net connected")

print("chat notices tests passed")
