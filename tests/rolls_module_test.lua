-- Run with: lua tests/rolls_module_test.lua  (from the repo root)
-- The roll module's glue (stevio-ui-loot/Rolls/Rolls.lua, #213): what is read from
-- the loot history and what waits for the chat lockdown to end, with the
-- game faked.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local secret = fake.Secret
_G.issecretvalue = fake.IsSecret

-- The game.
local inCombat = false
local drops, events = {}, {}
local reads = 0
_G.C_LootHistory = {
	GetSortedInfoForDrop = function(encounterID, lootListKey)
		reads = reads + 1
		return drops[encounterID .. ":" .. lootListKey]
	end,
}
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

-- The rest of the addon.
local ns = loadAddonFile("stevio-ui-loot/Rolls/Logic.lua")
local module, restrictionsChanged
local updates = {}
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
loadAddonFile("stevio-ui-loot/Rolls/Rolls.lua", ns)
-- A /reload in combat enables the module after combat, when Blizzard's
-- frames are already open: they are closed right away.
blizzardShown = true
module:OnEnable()
check(blizzardClosed == 1 and not blizzardShown, "frames opened before the hook closed on enable")
blizzardClosed = 0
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

-- Every update of a drop reaches its card, still rolling or decided.
drops["672:1"] = Drop(nil)
Update(672, 1)
check(#updates == 1 and updates[1].dropKey == "672:1" and updates[1].summary.pending, "card updated")
drops["672:1"] = Drop("Bob")
Update(672, 1)
check(#updates == 2 and not updates[2].summary.pending, "decided")

-- Secret during the lockdown: waits, once however often it changes, and is
-- read when the lockdown is over.
local hidden = Drop("Bob")
hidden.winner.playerName = secret("Bob")
drops["672:2"] = hidden
Update(672, 2)
Update(672, 2)
Update(672, 2)
check(#updates == 2, "secret drop waits")
drops["672:2"] = Drop("Bob")
reads = 0
restrictionsChanged()
check(reads == 1, "a waiting drop is read once: " .. reads)
check(#updates == 3 and updates[3].dropKey == "672:2", "read after the lockdown")
restrictionsChanged()
check(#updates == 3, "nothing waiting any more")

-- Other secret fields wait too (#119).
drops["672:3"] = Drop("Bob", { playerRollState = secret(State.Greed) })
Update(672, 3)
drops["672:4"] = Drop("Bob")
drops["672:4"].rollInfos[1].playerClass = secret("MAGE")
Update(672, 4)
check(#updates == 3, "secret own state or class: waits")
drops["672:3"], drops["672:4"] = Drop("Bob"), Drop("Bob")
restrictionsChanged()
check(#updates == 5, "both read later")

-- Without an item link nothing happens.
drops["672:5"] = Drop("Bob", { itemHyperlink = false })
local count = #updates
Update(672, 5)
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
