-- Run with: lua tests/rolls_module_test.lua  (from the repo root)
-- The roll module's glue (Modules/Rolls/Rolls.lua, #213): what is read from
-- the loot history, what waits for the chat lockdown to end and what is
-- saved and passed to the player database, with the game faked.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local secret = fake.Secret
_G.issecretvalue = fake.IsSecret

-- The game.
local now, historyTime, inCombat = 100000, 500, false
local drops, encounters, events = {}, {}, {}
local reads = 0
_G.time = function()
	return now
end
_G.C_LootHistory = {
	GetSortedInfoForDrop = function(encounterID, lootListKey)
		reads = reads + 1
		return drops[encounterID .. ":" .. lootListKey]
	end,
	GetInfoForEncounter = function(encounterID)
		return encounters[encounterID]
	end,
	GetLootHistoryTime = function()
		return historyTime
	end,
}
_G.GetInstanceInfo = function()
	return "Molten Core"
end
_G.GameEvent = { UnregisterInternalEvent = function() end }
_G.hooksecurefunc = fake.HookSecureFunc
-- Blizzard's functions the module hooks: what reached them.
local blizzardRolls = {}
_G.RollOnLoot = function(rollID, rollType)
	blizzardRolls[#blizzardRolls + 1] = { rollID, rollType }
end
_G.ConfirmLootRoll = function() end
_G.GroupLootContainer_RefreshRolls = function() end
local activeRolls = {}
_G.GetActiveLootRollIDs = function()
	local ids = {}
	for rollID in pairs(activeRolls) do
		ids[#ids + 1] = rollID
	end
	return ids
end
_G.GetLootRollTimeLeft = function(rollID)
	return activeRolls[rollID]
end
_G.C_Loot = {
	GetLootRollDuration = function()
		return 60000
	end,
}
_G.InCombatLockdown = function()
	return inCombat
end
local blizzardShown, blizzardClosed = false, 0
_G.GroupLootContainer = {
	IsShown = function()
		return blizzardShown
	end,
}
_G.GroupLootContainer_RemoveAllRolls = function()
	blizzardClosed = blizzardClosed + 1
	blizzardShown = false
end
_G.StevioUIRollHistory = nil

-- The rest of the addon.
local ns = loadAddonFile("Modules/Rolls/Logic.lua")
local module, restrictionsChanged
local updates, recorded, refreshed = {}, {}, 0
ns.config = { rolls = { replaceBlizzardRolls = true } }
ns.T = function(english)
	return english
end
ns.RegisterModule = function(_, m)
	module = m
	return m
end
ns.RegisterModuleCommand = function() end
ns.RegisterEvent = function(event, handler)
	events[event] = handler
end
ns.OnRestrictionsChanged = function(fn)
	restrictionsChanged = fn
end
ns.PlayersRecordLoot = function(record)
	recorded[#recorded + 1] = record
end
local clicked, opened = {}, {}
ns.RollCards = {
	Open = function(rollID, duration, timeLeft)
		opened[#opened + 1] = ("%d:%d:%d"):format(rollID, duration, timeLeft)
	end,
	Setup = function() end,
	Shown = function() end,
	UpdateDrop = function(dropKey, summary)
		updates[#updates + 1] = { dropKey = dropKey, summary = summary }
	end,
	Clicked = function(rollID, rollType)
		clicked[#clicked + 1] = rollID .. "=" .. rollType
	end,
}
ns.RollHistory = {
	SetRecords = function() end,
	Toggle = function() end,
	Refresh = function()
		refreshed = refreshed + 1
	end,
}
loadAddonFile("Modules/Rolls/Rolls.lua", ns)
-- A /reload in combat enables the module after combat, when Blizzard's
-- frames are already open: they are closed right away.
blizzardShown = true
module:OnEnable()
check(blizzardClosed == 1 and not blizzardShown, "frames opened before the hook closed on enable")
blizzardClosed = 0
local Saved = function()
	return StevioUIRollHistory.records
end
local State = ns.RollLogic.State

local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
local function Drop(winnerName, extra)
	local drop = {
		itemHyperlink = link,
		winner = winnerName and { playerName = winnerName, playerClass = "MAGE", state = State.Greed, roll = 80 },
		rollInfos = {
			{ playerName = "Bob", playerClass = "MAGE", state = State.Greed, roll = 80 },
			{ playerName = "Me", playerClass = "PRIEST", state = State.Greed, roll = 20, isSelf = true },
		},
	}
	for k, v in pairs(extra or {}) do
		drop[k] = v
	end
	return drop
end
local function Update(encounterID, lootListKey)
	events.LOOT_HISTORY_UPDATE_DROP(nil, encounterID, lootListKey)
end

-- A drop still being rolled shows on the card, nothing is saved.
encounters[672] = { encounterName = "Ragnaros", startTime = 200 }
drops["672:1"] = Drop(nil)
Update(672, 1)
check(#updates == 1 and updates[1].dropKey == "672:1" and updates[1].summary.pending, "card updated")
check(#Saved() == 0 and #recorded == 0, "nothing saved while rolling")

-- Decided: saved once, with the fight's time from the loot history clock.
drops["672:1"] = Drop("Bob")
Update(672, 1)
check(#Saved() == 1 and #recorded == 1, "saved and recorded")
local record = Saved()[1]
check(record.encounter == "Ragnaros" and record.instance == "Molten Core", "fight name and instance")
check(record.fightTime == now - (historyTime - 200), "fight time: " .. tostring(record.fightTime))

-- The loot history repeats it (e.g. after a reload): replaced, not counted again.
now = now + 2
Update(672, 1)
check(#Saved() == 1 and #recorded == 1, "repeated drop counted once")

-- Cleared, then repeated: stays cleared and isn't counted again (#113).
for i = #Saved(), 1, -1 do
	Saved()[i] = nil
end
Update(672, 1)
check(#Saved() == 0 and #recorded == 1, "a cleared drop doesn't come back")

-- Secret during the lockdown: waits, once however often it changes, and is
-- read when the lockdown is over.
local hidden = Drop("Bob")
hidden.winner.playerName = secret("Bob")
drops["672:2"] = hidden
Update(672, 2)
Update(672, 2)
Update(672, 2)
check(#Saved() == 0, "secret drop not saved")
drops["672:2"] = Drop("Bob")
reads = 0
restrictionsChanged()
check(reads == 1, "a waiting drop is read once: " .. reads)
check(#Saved() == 1 and Saved()[1].lootListKey == 2 and #recorded == 2, "read after the lockdown")
restrictionsChanged()
check(#recorded == 2, "nothing waiting any more")

-- Other secret fields wait too (#119).
drops["672:3"] = Drop("Bob", { playerRollState = secret(State.Greed) })
Update(672, 3)
drops["672:4"] = Drop("Bob")
drops["672:4"].rollInfos[1].playerClass = secret("MAGE")
Update(672, 4)
check(#Saved() == 1, "secret own state or class: waits")
drops["672:3"], drops["672:4"] = Drop("Bob"), Drop("Bob")
restrictionsChanged()
check(#Saved() == 3 and #recorded == 4, "both read later")

-- A secret boss name: all of its drops keep the time the first was seen,
-- so they stay under one header.
encounters[700] = { encounterName = secret("Hidden"), startTime = 300 }
local firstSeen = now
drops["700:1"] = Drop("Bob")
Update(700, 1)
now = now + 30
drops["700:2"] = Drop("Bob")
Update(700, 2)
local a, b = Saved()[#Saved() - 1], Saved()[#Saved()]
check(a.fightTime == firstSeen and b.fightTime == firstSeen and a.encounter == "", "one header for the fight")

-- Without an item link nothing happens.
drops["700:3"] = Drop("Bob", { itemHyperlink = false })
local count = #updates
Update(700, 3)
check(#updates == count, "no item, no card update")
print("drops ok")

-- Blizzard's frames that a loading screen opens are closed (#111), out of
-- combat only.
blizzardShown = true
inCombat = true
GroupLootContainer_RefreshRolls()
check(blizzardClosed == 0, "left open in combat")
inCombat = false
events.PLAYER_REGEN_ENABLED()
check(blizzardClosed == 1, "closed once combat is over")
events.PLAYER_REGEN_ENABLED()
check(blizzardClosed == 1, "only once")
GroupLootContainer_RefreshRolls()
check(blizzardClosed == 1, "nothing opened, nothing to close")
blizzardShown = true
GroupLootContainer_RefreshRolls()
check(blizzardClosed == 2, "closed right away out of combat")
print("blizzard frames ok")

-- Rolls made anywhere reach the cards (#112).
RollOnLoot(7, 1)
RollOnLoot(secret(8), 2)
check(#clicked == 1 and clicked[1] == "7=1", "roll passed on, secret ones not")
check(#blizzardRolls == 2 and blizzardRolls[1][1] == 7, "Blizzard's RollOnLoot still runs")
print("rolls ok")

-- Rolls the game still offers after a loading screen get their card (#115).
activeRolls = { [9] = 30000, [10] = 0 }
events.PLAYER_ENTERING_WORLD()
check(#opened == 1 and opened[1] == "9:60:30", "open roll offered again: " .. table.concat(opened, ","))
print("active rolls ok")

print("rolls module tests passed")
