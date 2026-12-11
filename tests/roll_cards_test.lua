-- Run with: lua tests/roll_cards_test.lua  (from the repo root)
-- The choice a roll card shows (stevio-ui-loot/Rolls/Cards.lua), without frames:
-- what the player clicked, what the game asked to confirm and what the loot
-- history says (#112, #114).
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

_G.issecretvalue = fake.IsSecret
local bindOnPickUp = {}
_G.GetLootRollItemInfo = function(rollID)
	-- texture, name, count, quality, bindOnPickUp, canNeed, canGreed, ...
	return 134400, "Thunderfury", 1, 4, bindOnPickUp[rollID] or false, true, true
end
_G.GetLootRollItemLink = function()
	return "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
end
_G.GetTime = function()
	return 100
end

local ns = loadAddonFile("stevio-ui-loot/Rolls/Logic.lua")
ns.config = { rolls = { holdAfterWinner = 15 }, style = {} }
ns.T = function(english)
	return english
end
loadAddonFile("stevio-ui-loot/Rolls/Cards.lua", ns)
local Cards, Logic = ns.RollCards, ns.RollLogic
local RollType, State = Logic.RollType, Logic.State
local layouts = 0
Cards.Layout = function()
	layouts = layouts + 1
end

-- Unanswered when the roll ends: passed by the game.
local card = Cards.Open(1, 60)
Cards.Ended(1)
check(card.choice == RollType.Pass, "unanswered: pass")

-- Rolled (our card or Blizzard's popup): the roll ends with that choice,
-- not as a pass (#114).
card = Cards.Open(2, 60, nil, true)
Cards.Clicked(2, RollType.Need)
check(card.choice == nil, "no choice before the roll ends")
Cards.Ended(2)
check(card.choice == RollType.Need, "ended with the choice made")

-- Bind on pickup: confirmed in Blizzard's dialog.
bindOnPickUp[3] = true
card = Cards.Open(3, 60)
Cards.Clicked(3, RollType.Need)
Cards.Asked(3)
check(card.choice == nil, "open while the game asks")
Cards.Confirmed(3, RollType.Need)
check(card.choice == RollType.Need, "confirmed")
Cards.Ended(3)
check(card.choice == RollType.Need, "still need when the roll ends")

-- Bind on pickup, cancelled in the dialog and never rolled: a pass (#112).
bindOnPickUp[4] = true
card = Cards.Open(4, 60)
Cards.Clicked(4, RollType.Need)
Cards.Asked(4)
Cards.Ended(4)
check(card.choice == RollType.Pass, "cancelled: passed by the game")

-- The loot history knows best, but no choice there keeps the card's own.
card = Cards.Open(5, 60)
card.choice = RollType.Pass
card.dropKey = "9:1"
Cards.UpdateDrop("9:1", { link = card.link, pending = true, mine = { state = State.Greed } })
check(card.choice == RollType.Greed, "loot history corrects the card")
Cards.UpdateDrop("9:1", { link = card.link, pending = true, mine = { state = State.NoRoll } })
check(card.choice == RollType.Greed, "no choice there leaves it")
Cards.UpdateDrop("9:1", { link = card.link, pending = false })
check(card.choice == RollType.Greed and card.fadeAt == 115, "decided: fades later")

-- The game ends every roll on a loading screen and offers the open ones
-- again afterwards: an unanswered card opens again with the time left (#115).
card = Cards.Open(6, 60)
Cards.Ended(6)
check(card.choice == RollType.Pass, "ended on the loading screen")
check(Cards.Open(6, 60, 40) == card, "the same card")
check(card.choice == nil and card.started == 80 and card.duration == 60, "open again with the time left")
Cards.Ended(6)
card.fadeAt = 200
card.dropKey = "9:6"
Cards.UpdateDrop("9:6", { link = card.link, pending = true, mine = { state = State.Pass } })
Cards.Open(6, 60, 30)
check(card.choice == nil and card.fadeAt == nil, "a pass in the loot history may be the game's")
-- A choice the player made stays.
Cards.Clicked(6, RollType.Greed)
Cards.Ended(6)
Cards.Open(6, 60, 20)
check(card.choice == RollType.Greed, "rolled: stays answered")
bindOnPickUp[7] = true
card = Cards.Open(7, 60)
Cards.Clicked(7, RollType.Need)
Cards.Asked(7)
Cards.Ended(7)
Cards.Open(7, 60, 30)
check(card.choice == nil and card.asked == nil, "asked but never confirmed: open again")
Cards.Clicked(7, RollType.Need)
Cards.Asked(7)
Cards.Confirmed(7, RollType.Need)
Cards.Open(7, 60, 20)
check(card.choice == RollType.Need, "confirmed: stays answered")
card = Cards.Open(8, 60)
card.dropKey = "9:8"
Cards.Ended(8)
Cards.UpdateDrop("9:8", { link = card.link, pending = true, mine = { state = State.Greed } })
Cards.Open(8, 60, 30)
check(card.choice == RollType.Greed, "chosen in the loot history: stays answered")
-- Still open: left as it is.
card = Cards.Open(9, 60)
Cards.Open(9, 60, 10)
check(card.choice == nil and card.started == 100, "an open card keeps its timer")

-- Unknown rolls are ignored.
Cards.Clicked(99, RollType.Need)
Cards.Confirmed(99, RollType.Need)
Cards.Asked(99)
Cards.Ended(99)
check(layouts > 0, "laid out")
print("roll cards tests passed")
