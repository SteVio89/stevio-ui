local ns = StevioUI

-- The gold waiting in the inbox (#98). Kept free of WoW API calls so it can
-- be tested outside the game (tests/mailbox_total_test.lua).
local Total = {}
ns.MailTotal = Total

-- Copper in all `letters` ({ money } each) together, and how many of them
-- carry any. Cash on delivery is what a letter costs, not what it holds, so
-- it isn't read at all.
function Total.Sum(letters)
	local copper, count = 0, 0
	for _, letter in ipairs(letters) do
		local money = letter.money or 0
		if money > 0 then
			copper = copper + money
			count = count + 1
		end
	end
	return copper, count
end

-- The line above the inbox, or nil when no letter holds gold.
-- `shown` and `total` are the letters the client has sent and those waiting
-- on the server: the client sends at most 50 at a time, so with more the
-- sum only covers those.
function Total.Text(copper, count, shown, total, formatMoney, T)
	if count == 0 and (total or 0) <= (shown or 0) then
		return nil
	end
	local text
	if count == 1 then
		text = T("Gold in 1 letter: %s", "Gold in 1 Brief: %s"):format(formatMoney(copper))
	else
		text = T("Gold in %d letters: %s", "Gold in %d Briefen: %s"):format(count, formatMoney(copper))
	end
	if total and shown and total > shown then
		text = text .. " " .. T("(first %d of %d letters)", "(erste %d von %d Briefen)"):format(shown, total)
	end
	return text
end

-- The letter to take gold from next: the first one holding money that
-- Blizzard's "Open All" would also take from. Cash on delivery letters are
-- opened by hand to confirm the payment, and GM letters by hand so they
-- aren't missed. `letters` lists { money, cod, gm } per inbox letter.
function Total.NextGoldLetter(letters)
	for index, letter in ipairs(letters) do
		if (letter.money or 0) > 0 and (letter.cod or 0) == 0 and not letter.gm then
			return index
		end
	end
end
