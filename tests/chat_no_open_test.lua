-- Run with: lua tests/chat_no_open_test.lua  (from the repo root)
-- No addon code opens Blizzard's chat input box or writes its chat globals:
-- that left ACTIVE_CHAT_EDIT_BOX and LAST_ACTIVE_CHAT_EDIT_BOX tainted for the
-- session, and R then errored in boss fights on the secret sender of the last
-- whisper (see Modules/Chat/Input.lua). Only the game opens the box. Hooking
-- these functions (hooksecurefunc with their name as a string) is fine.
local check, _, fake = dofile("tests/helpers.lua")

-- Blizzard's functions that open the box, pick or write where it writes, or
-- write the chat globals; old global names included.
local OPENERS = {
	"OpenChat",
	"ActivateChat",
	"FocusActiveWindow",
	"SetLastActiveWindow",
	"ChooseBoxForSend",
	"SendTell",
	"SendTellWithMessage",
	"SendBNetTell",
	"ReplyTell",
	"ReplyTell2",
	"SetLastTellTarget",
	"LinkItem",
}

-- The code of `text` without its comments (whole-line and trailing ones).
local function Code(text)
	local lines = {}
	for line in (text .. "\n"):gmatch("(.-)\r?\n") do
		lines[#lines + 1] = line:gsub("%-%-.*$", "")
	end
	return table.concat(lines, "\n")
end

local files = fake.Lines("git ls-files 'Core/*.lua' 'Modules/*.lua' 'Modules/*.xml' 'Bindings.xml'")
check(#files > 0, "addon files are listed by git")
for _, path in ipairs(files) do
	local code = Code(fake.Read(path))
	for _, name in ipairs(OPENERS) do
		-- ChatFrameUtil.Name(...) or a reference to it (local send = ChatFrameUtil.Name).
		for rest in code:gmatch("ChatFrameUtil%s*%.%s*" .. name .. "([^%w_])") do
			check(false, path .. " uses ChatFrameUtil." .. name .. rest)
		end
	end
	for old in code:gmatch("(ChatFrame_OpenChat)") do
		check(false, path .. " uses " .. old)
	end
	for old in code:gmatch("(ChatFrame_SendTell)") do
		check(false, path .. " uses " .. old)
	end
	for old in code:gmatch("(ChatFrame_ReplyTell)") do
		check(false, path .. " uses " .. old)
	end
	for old in code:gmatch("(ChatEdit_[%w_]+)") do
		check(false, path .. " uses " .. old)
	end
	for global in code:gmatch("([%w_]*ACTIVE_CHAT_EDIT_BOX)%s*=[^=]") do
		check(false, path .. " writes " .. global)
	end
end

-- The check itself finds a call.
local found = Code("local x = 1 -- ChatFrameUtil.OpenChat('')\nChatFrameUtil.OpenChat('')"):match(
	"ChatFrameUtil%s*%.%s*OpenChat[^%w_]"
)
check(found, "a call outside a comment is found")
check(
	not Code('-- ChatFrameUtil.SendTell(name)\nhooksecurefunc(ChatFrameUtil, "SendTell", f)'):match(
		"ChatFrameUtil%s*%.%s*SendTell[^%w_]"
	),
	"comments and hooks by name are not calls"
)

print("chat no open tests passed")
