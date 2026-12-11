-- Run with: lua tests/mailbox_take_test.lua  (from the repo root)
-- The gold run of stevio-ui-tweaks/Mailbox/Mailbox.lua, with the inbox faked.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

-- The inbox: one { money = n } per letter. A take empties the letter; with
-- `deleteEmptied` the game then deletes it and the ones behind move up, with
-- `stuck` the take changes nothing (gold cap).
local inbox, takes = {}, 0
local deleteEmptied, stuck = false, false
_G.GetInboxNumItems = function()
	return #inbox, #inbox
end
_G.GetInboxHeaderInfo = function(index)
	local letter = inbox[index]
	return nil, nil, "Auction House", "Sold", letter.money, 0, 30, 0, true, false, false, false, false
end
_G.TakeInboxMoney = function(index)
	takes = takes + 1
	if stuck then
		return
	end
	inbox[index].money = 0
	if deleteEmptied then
		table.remove(inbox, index)
	end
end
_G.C_Mail = {
	IsCommandPending = function()
		return false
	end,
}
_G.GetMoneyString = function(copper)
	return tostring(copper)
end
_G.CreateFrame = fake.CreateFrame
_G.hooksecurefunc = fake.HookSecureFunc
_G.GameTooltip_Hide = function() end
_G.MailFrame = fake.CreateFrame("Frame")
local inboxFrame = fake.CreateFrame("Frame")
inboxFrame.Update = function() end
_G.InboxFrame = inboxFrame

local ns = loadAddonFile("stevio-ui-tweaks/Mailbox/Total.lua")
local module
ns.config = { mailbox = { fontSize = 12 } }
ns.T = function(english)
	return english
end
ns.RegisterModule = function(_, m)
	module = m
	return m
end
ns.RegisterEvent = function() end
ns.CreateFontString = function(parent)
	local text = fake.NewWidget("FontString")
	text.parent = parent
	return text
end
local button
local createFrame = CreateFrame
_G.CreateFrame = function(...)
	local frame = createFrame(...)
	button = frame
	return frame
end
loadAddonFile("stevio-ui-tweaks/Mailbox/Mailbox.lua", ns)
module:OnEnable()

-- Clicks the gold line and lets the run go until it stops.
local function Run()
	takes = 0
	button.scripts.OnClick(button)
	for _ = 1, 100 do
		button.scripts.OnUpdate(button, 1)
	end
end
local function Letters(count, money)
	inbox = {}
	for i = 1, count do
		inbox[i] = { money = money }
	end
end
local function GoldLeft()
	local sum = 0
	for _, letter in ipairs(inbox) do
		sum = sum + letter.money
	end
	return sum
end

-- Five sale letters with the same gold, each deleted once emptied: all taken.
Letters(5, 100)
deleteEmptied = true
Run()
check(takes == 5 and #inbox == 0, "identical deleted letters all taken: " .. takes)

-- Emptied letters that stay: all taken too.
Letters(5, 100)
deleteEmptied = false
Run()
check(takes == 5 and GoldLeft() == 0, "identical kept letters all taken: " .. takes)

-- A letter whose gold can't be taken is given up on after three tries.
Letters(2, 100)
stuck = true
Run()
check(takes == 3, "stuck letter given up on: " .. takes)

print("mailbox take tests passed")
