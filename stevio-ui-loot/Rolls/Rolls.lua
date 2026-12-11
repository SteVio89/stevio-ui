local ns = StevioUI

local Rolls = ns.RegisterModule("rolls", {})

-- Group loot rolls: a card below the notch for every roll the player is
-- offered (Cards.lua), in place of Blizzard's popup. Results come from the
-- loot history (C_LootHistory); drops whose names are secret during the chat
-- lockdown are read again once it is over.

local Logic = ns.RollLogic
local Cards = ns.RollCards
local config = ns.config.rolls
local T = ns.T

-- Drops ({ encounterID, lootListKey }) that couldn't be read yet, in the
-- order they came, each once ("encounterID:lootListKey" -> true in `queued`).
local pending, queued = {}, {}

-- Whether any text of a drop is secret (can't be read, e.g. in encounters).
local function HasSecrets(drop)
	if issecretvalue(drop.itemHyperlink) or issecretvalue(drop.allPassed) or issecretvalue(drop.playerRollState) then
		return true
	end
	local function Secret(info)
		return issecretvalue(info.playerName)
			or issecretvalue(info.playerClass)
			or issecretvalue(info.state)
			or issecretvalue(info.roll)
			or issecretvalue(info.isSelf)
	end
	if drop.winner and Secret(drop.winner) then
		return true
	end
	for _, info in ipairs(drop.rollInfos or {}) do
		if Secret(info) then
			return true
		end
	end
	return false
end

local function ReadDrop(encounterID, lootListKey)
	local drop = C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)
	if not drop then
		return
	end
	-- Secret values can't even be tested, so this comes first.
	if HasSecrets(drop) then
		local key = ("%s:%s"):format(encounterID, lootListKey)
		if not queued[key] then
			queued[key] = true
			pending[#pending + 1] = { encounterID = encounterID, lootListKey = lootListKey }
		end
		return
	end
	if not drop.itemHyperlink then
		return
	end
	Cards.UpdateDrop(("%s:%s"):format(encounterID, lootListKey), Logic.Summary(drop))
end

local function OnDrop(_, encounterID, lootListKey)
	if issecretvalue(encounterID) or issecretvalue(lootListKey) then
		return
	end
	ReadDrop(encounterID, lootListKey)
end

local function ReadPending()
	if #pending == 0 then
		return
	end
	local drops = pending
	pending, queued = {}, {}
	for _, drop in ipairs(drops) do
		ReadDrop(drop.encounterID, drop.lootListKey)
	end
end

local function OnStartRoll(_, rollID, rollTime)
	if issecretvalue(rollID) or issecretvalue(rollTime) then
		return
	end
	Cards.Open(rollID, rollTime / 1000, nil, not config.replaceBlizzardRolls)
end

local function OnCancelRoll(_, rollID)
	if not issecretvalue(rollID) then
		Cards.Ended(rollID)
	end
end

-- What the player chose on a roll, from our card or Blizzard's popup, and
-- whether the game asked to confirm it (bind on pickup, #112).
local function OnRolled(rollID, rollType)
	if not issecretvalue(rollID) and not issecretvalue(rollType) then
		Cards.Clicked(rollID, rollType)
	end
end

local function OnConfirmed(rollID, rollType)
	if not issecretvalue(rollID) and not issecretvalue(rollType) then
		Cards.Confirmed(rollID, rollType)
	end
end

local function OnConfirmAsked(_, rollID)
	if not issecretvalue(rollID) then
		Cards.Asked(rollID)
	end
end

-- E.g. after leaving the group: every open roll is over.
local function OnCancelAll()
	-- A copy: ending a roll re-sorts the cards.
	for _, card in ipairs(CopyTable(Cards.All(), true)) do
		if not card.preview then
			Cards.Ended(card.rollID)
		end
	end
end

-- Rolls still open after a /reload or a loading screen get their card
-- again, also one the game ended on the loading screen (#115). Checked when
-- the module is enabled and after every loading screen (and the one of a
-- /reload): only then does the game list the open rolls again, when
-- Blizzard opens its own frames for them too.
local function OpenActiveRolls()
	for _, rollID in ipairs(GetActiveLootRollIDs()) do
		local duration = C_Loot.GetLootRollDuration(rollID)
		local timeLeft = GetLootRollTimeLeft(rollID)
		if not issecretvalue(duration) and not issecretvalue(timeLeft) and timeLeft and timeLeft > 0 then
			-- Without a duration the timer counts down from what is left.
			duration = math.max(duration or 0, timeLeft)
			Cards.Open(rollID, duration / 1000, timeLeft / 1000, not config.replaceBlizzardRolls)
		end
	end
end

-- Blizzard's roll frames opened on a loading screen, closed again once
-- out of combat: they lay out frames of UIParent's bottom stack.
local closeAfterCombat = false

local function CloseBlizzardRolls()
	if InCombatLockdown() then
		closeAfterCombat = true
		return
	end
	closeAfterCombat = false
	-- Nothing opened (no rolls): leave Blizzard's container untouched.
	if GroupLootContainer:IsShown() then
		GroupLootContainer_RemoveAllRolls(GroupLootContainer)
	end
end

local function OnCombatEnd()
	if closeAfterCombat then
		CloseBlizzardRolls()
	end
end

-- Blizzard opens its popup from its game event router; without that route
-- its roll frames never show, while the bind-on-pickup confirmation (its own
-- event) still comes from Blizzard. After every loading screen (and a
-- /reload) Blizzard opens its frames again for the rolls still open
-- (GameEvent.HandlePlayerEnteringWorld -> GroupLootContainer_RefreshRolls);
-- the cards show those rolls, so the frames are closed again (#111). Not
-- covered: the gamepad UI's own roll frame (GamepadGroupLootRollFrame).
local function SuppressBlizzard()
	if config.replaceBlizzardRolls then
		GameEvent.UnregisterInternalEvent("START_LOOT_ROLL")
		hooksecurefunc("GroupLootContainer_RefreshRolls", CloseBlizzardRolls)
		ns.RegisterEvent("PLAYER_REGEN_ENABLED", OnCombatEnd)
		-- Frames Blizzard's PLAYER_ENTERING_WORLD refresh opened before the
		-- hook existed: a /reload in combat enables the module only after
		-- combat.
		CloseBlizzardRolls()
	end
end

-- /sui rolls: two made-up cards with an item from the bags, to check the look.
local function Preview()
	local link = Cards.BagItems()[1]
	if not link then
		ns.Print(
			T("Put an item in your bags for the preview", "Für die Vorschau einen Gegenstand in die Taschen legen")
		)
		return
	end
	Cards.Preview(link)
end

function Rolls:OnEnable()
	Cards.Setup()
	SuppressBlizzard()
	-- The island would push the cards down while the cursor reaches for them.
	ns.NotchBlocked = Cards.Shown

	ns.RegisterEvent("START_LOOT_ROLL", OnStartRoll)
	ns.RegisterEvent("CANCEL_LOOT_ROLL", OnCancelRoll)
	ns.RegisterEvent("CONFIRM_LOOT_ROLL", OnConfirmAsked)
	hooksecurefunc("RollOnLoot", OnRolled)
	hooksecurefunc("ConfirmLootRoll", OnConfirmed)
	ns.RegisterEvent("CANCEL_ALL_LOOT_ROLLS", OnCancelAll)
	ns.RegisterEvent("LOOT_HISTORY_UPDATE_DROP", OnDrop)
	ns.OnRestrictionsChanged(ReadPending)
	ns.RegisterEvent("PLAYER_ENTERING_WORLD", OpenActiveRolls)
	OpenActiveRolls()
end

ns.RegisterModuleCommand("rolls", "rolls", Preview)
