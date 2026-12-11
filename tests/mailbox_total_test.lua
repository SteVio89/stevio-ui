-- Run with: lua tests/mailbox_total_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-tweaks/Mailbox/Total.lua")
local Total = ns.MailTotal

local function English(english)
	return english
end
local function Money(copper)
	return copper .. "c"
end

-- Only letters with money count; cash on delivery isn't money in the letter.
local copper, count = Total.Sum({ { money = 150 }, { money = 0 }, {}, { money = 10050 } })
check(copper == 10200 and count == 2, "sum and count")
copper, count = Total.Sum({})
check(copper == 0 and count == 0, "empty inbox")

check(Total.Text(0, 0, 3, 3, Money, English) == nil, "no gold, no line")
check(Total.Text(0, 0, 0, 0, Money, English) == nil, "empty inbox, no line")
check(Total.Text(150, 1, 3, 3, Money, English) == "Gold in 1 letter: 150c", "one letter")
check(Total.Text(10200, 2, 5, 5, Money, English) == "Gold in 2 letters: 10200c", "two letters")
check(
	Total.Text(10200, 2, 50, 72, Money, English) == "Gold in 2 letters: 10200c (first 50 of 72 letters)",
	"more letters on the server"
)
check(Total.Text(0, 0, 50, 72, Money, English) ~= nil, "no gold yet, but more letters waiting")

-- Taking the gold skips letters without money, cash on delivery and GM letters.
check(
	Total.NextGoldLetter({ {}, { money = 0 }, { money = 5, cod = 100 }, { money = 5, gm = true }, { money = 7 } }) == 5,
	"next gold letter"
)
check(Total.NextGoldLetter({ { money = 5, cod = 100 } }) == nil, "only cash on delivery")
check(Total.NextGoldLetter({}) == nil, "empty inbox, nothing to take")

print("mailbox total tests passed")
