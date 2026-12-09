local _, ns = ...

-- The player database (#74): everyone you group with, with group sessions
-- (role, stars, comment, place, bosses), a note, the guild, blocked-guild
-- marks and their loot rolls; see docs/players.md. This file connects the
-- store to the game: group, zone and boss tracking, the roll history's
-- results, tooltips, the notch button and /sui players.

local Players = ns.RegisterModule("players", {})
ns.Players = Players

local Store = ns.PlayersStore
local W = ns.NotesWidgets
local PW = ns.PlayerWidgets
local config = ns.config.players
local T = ns.T

local NOTE_COLOR = W.NOTE_COLOR
local WARN_COLOR = "|cffff5050"

-- Sessions that ended while in the current group, for the popup on leaving it.
local ended = {}

-- The name players are stored under (Store.NormalizeName): "Name" on your
-- realm, else "Name-Realm". Every name from the game goes through here, so
-- one player never gets two entries.
local function Key(fullName)
	if not fullName or issecretvalue(fullName) then
		return nil
	end
	local store = Players.store
	if not store.ownRealm then
		-- Not known yet at login on a slow start.
		store.ownRealm = ns.OwnRealm()
	end
	return store:Key(fullName)
end

-- Nil while the name isn't known yet or is secret.
local function UnitKey(unit)
	local name, realm = UnitName(unit)
	if issecretvalue(name) or issecretvalue(realm) or not name or name == "" or name == UNKNOWNOBJECT then
		return nil
	end
	if realm and realm ~= "" then
		name = name .. "-" .. realm
		-- Teaches which realm their server is, for when your own realm is unknown (#93).
		ns.LearnRealm(UnitGUID(unit), realm)
	end
	return Key(name)
end

-- Where you are: an instance (dungeon, raid, battleground, ...) by name, or
-- else the zone.
local function CurrentPlace()
	local name, instanceType = GetInstanceInfo()
	if instanceType and instanceType ~= "none" and name and name ~= "" then
		return name, true
	end
	local zone = GetRealZoneText() or ""
	if zone == "" then
		zone = GetZoneText() or ""
	end
	return zone ~= "" and zone or nil, false
end

local function GroupUnits()
	local units = {}
	if IsInRaid() then
		for index = 1, GetNumGroupMembers() do
			units[#units + 1] = "raid" .. index
		end
	else
		for index = 1, GetNumSubgroupMembers() do
			units[#units + 1] = "party" .. index
		end
	end
	return units
end

-- Blocked guilds (#45) ----------------------------------------------------------

local function Warn(text, ...)
	if config.blockWarnings then
		ns.Print(WARN_COLOR .. text:format(...) .. "|r")
	end
end

-- Records the guild of `unit` when it is a player whose guild the game knows,
-- marking them when the guild is blocked. Returns the player's entry (nil
-- when not in the notes) and whether they were marked just now.
local function CheckGuild(unit)
	local isPlayer = UnitIsPlayer(unit)
	if issecretvalue(isPlayer) or not isPlayer then
		return nil, false
	end
	local name = UnitKey(unit)
	if not name or name == UnitKey("player") then
		return nil, false
	end
	local guild = GetGuildInfo(unit)
	-- Nil both for no guild and not known yet: only a name is recorded.
	if issecretvalue(guild) or not guild or guild == "" then
		return Players.store:Player(name), false
	end
	local _, class = UnitClass(unit)
	if issecretvalue(class) then
		class = nil
	end
	return Players.store:SeeGuild(name, guild, class, config.blockedGuilds, time())
end

-- A target, mouseover, nameplate or tooltip: warns when it is marked just
-- now. Returns the player's entry (nil when not in the notes).
local function CheckSeen(unit)
	if not UnitExists(unit) then
		return nil
	end
	local player, marked = CheckGuild(unit)
	if marked then
		Warn(
			T("Marked %s: %s", "Markiert %s: %s"),
			W.ClassColored(player.name, player.class) .. WARN_COLOR,
			PW.BlockReason(player)
		)
	end
	return player
end

-- The warning for a whisper from `fullName` ("Name-Realm" or "Name"), nil
-- when they aren't marked; the chat shows it under the whisper.
function ns.BlockedWhisperWarning(fullName)
	if not Players.active or not config.blockWarnings or not fullName or issecretvalue(fullName) then
		return nil
	end
	local player = Players.store:Player(Key(fullName))
	if not player or not player.blocked then
		return nil
	end
	return WARN_COLOR
		.. T("Careful, %s is marked: %s", "Vorsicht, %s ist markiert: %s"):format(player.name, PW.BlockReason(player))
		.. "|r"
end

-- Whispers when the chat module is off (it shows the warning itself).
local function OnWhisper(_, _, sender)
	if ns.ChatInternal and ns.ChatInternal.store then
		return
	end
	local warning = not issecretvalue(sender) and ns.BlockedWhisperWarning(sender)
	if warning then
		ns.Print(warning)
	end
end

local function WarnInGroup(player)
	if player.blocked then
		Warn(
			T("In your group: %s, marked: %s", "In deiner Gruppe: %s, markiert: %s"),
			W.ClassColored(player.name, player.class) .. WARN_COLOR,
			PW.BlockReason(player)
		)
	end
end

-- The line when someone you know joins: rating, verdict, tags and note. Red
-- for players you chose to avoid, like the marked ones (#86).
local function Remind(player)
	WarnInGroup(player)
	local known = player.note or Store.HasRating(player) or player.verdict or player.tags
	if not config.joinReminder or not known then
		return
	end
	local avoid = player.verdict == "avoid"
	local parts = { W.ClassColored(player.name, player.class) .. (avoid and WARN_COLOR or "") }
	parts[#parts + 1] = PW.VerdictText(player, not avoid)
	parts[#parts + 1] = PW.SummaryText(player) or T("not rated", "nicht bewertet")
	if player.note then
		parts[#parts + 1] = (avoid and "" or NOTE_COLOR) .. ns.FirstLine(player.note) .. (avoid and "" or "|r")
	end
	local text = T("In your group: %s", "In deiner Gruppe: %s"):format(table.concat(parts, " · "))
	ns.Print(avoid and (WARN_COLOR .. text .. "|r") or text)
end

local function EndSession(name, now)
	local session = Players.store:Close(name, now)
	if not session then
		return
	end
	for _, entry in ipairs(ended) do
		if entry.session == session then
			return
		end
	end
	ended[#ended + 1] = { name = name, session = session }
end

-- Groups left whose players are still to rate, each a list of
-- { name, class, session }, waiting for the end of a fight (#136, #146).
local toRate = {}

-- Shows the groups waiting to be rated, one after the other.
local function OfferRatings()
	local groups = toRate
	toRate = {}
	for _, entries in ipairs(groups) do
		ns.PlayersPopup.Show(entries)
	end
end

-- You left the group: offers to rate its players whose sessions are unrated.
-- Not during a fight (a kick or a disband while mobs are still on you): the
-- popup would take clicks in the middle of the screen, so it waits until
-- the fight is over.
local function FinishGroup()
	local entries = {}
	for _, entry in ipairs(ended) do
		local player = Players.store:Player(entry.name)
		if player and not entry.session.open and not entry.session.stars then
			entries[#entries + 1] = { name = entry.name, class = player.class, session = entry.session }
		end
	end
	ended = {}
	if #entries == 0 or not config.popupAfterGroup then
		return
	end
	toRate[#toRate + 1] = entries
	ns.RunAfterCombat(OfferRatings)
end

-- Brings the sessions in line with the group: opens one for each member,
-- closes those of players no longer in it.
local function Sync()
	local store, now = Players.store, time()
	if not IsInGroup() then
		for _, name in ipairs(store:OpenNames()) do
			EndSession(name, now)
		end
		FinishGroup()
		return
	end

	local place, isInstance = CurrentPlace()
	local own = UnitKey("player")
	local present, complete = {}, true
	for _, unit in ipairs(GroupUnits()) do
		if UnitExists(unit) then
			local name = UnitKey(unit)
			if not name then
				-- Not known yet: keep everyone's sessions until the roster is.
				complete = false
			elseif name ~= own and UnitIsPlayer(unit) then
				present[name] = true
				local _, marked = CheckGuild(unit)
				local _, class = UnitClass(unit)
				local _, isNew = store:Open(name, {
					class = class,
					role = UnitGroupRolesAssigned(unit),
					place = place,
					isInstance = isInstance,
				}, now)
				if isNew then
					Remind(store:Player(name))
				elseif marked then
					-- Already grouped, the guild only became known now.
					WarnInGroup(store:Player(name))
				end
			end
		end
	end
	if complete then
		for _, name in ipairs(store:OpenNames()) do
			if not present[name] then
				EndSession(name, now)
			end
		end
	end
end

local function OnZoneChanged()
	local place, isInstance = CurrentPlace()
	Players.store:Visit(place, isInstance, time())
	Sync()
end

-- Tooltips ---------------------------------------------------------------------

local function AddUnitLines(tooltip)
	if not config.showInTooltip or not tooltip.GetUnit then
		return
	end
	local _, unit = tooltip:GetUnit()
	if issecretvalue(unit) or not unit then
		return
	end
	local isPlayer = UnitIsPlayer(unit)
	if issecretvalue(isPlayer) or not isPlayer then
		return
	end
	local player = CheckSeen(unit)
	if not player then
		return
	end
	if player.blocked then
		tooltip:AddLine(WARN_COLOR .. T("Marked: ", "Markiert: ") .. PW.BlockReason(player) .. "|r", 1, 1, 1, true)
	end
	local verdict = PW.VerdictText(player, true)
	if verdict then
		tooltip:AddLine(verdict, 1, 1, 1, true)
	end
	local summary = PW.SummaryText(player)
	if summary then
		tooltip:AddLine(summary, 1, 1, 1)
	end
	if config.lootInTooltip then
		local loot = PW.LootText(Store.Stats(player, time()))
		if loot then
			tooltip:AddLine(loot, 0.8, 0.8, 0.8)
		end
	end
	if player.note then
		tooltip:AddLine(NOTE_COLOR .. player.note .. "|r", 1, 1, 1, true)
	end
end

-- Bosses and loot (#74) --------------------------------------------------------

-- A boss fight ended: kills and wipes go into the open sessions. The boss
-- name may be secret right then; the kill still counts.
local function OnEncounterEnd(_, _, encounterName, _, _, success)
	if issecretvalue(success) then
		return
	end
	local boss = not issecretvalue(encounterName) and encounterName ~= "" and encounterName or nil
	Players.store:Encounter(boss, success == 1)
end

local CHOICE_OF_STATE
local function Choice(state)
	if not CHOICE_OF_STATE then
		local State = ns.RollLogic.State
		CHOICE_OF_STATE = {
			[State.NeedMainSpec] = "need",
			[State.NeedOffSpec] = "need",
			[State.Greed] = "greed",
			[State.Transmog] = "transmog",
			[State.Pass] = "pass",
		}
	end
	return CHOICE_OF_STATE[state]
end

-- The loot history spells names of other realms its own way; Key() turns
-- them into the spelling the sessions use (#86).
local function RollKey(roll)
	return Key(roll.fullName or roll.name)
end

-- The choice a drop was won with; nil for a pass (all passed) or unknown.
local function WinChoice(state)
	local choice = state and Choice(state)
	return choice ~= "pass" and choice or nil
end

-- Wins saved before #86 get their choice from the roll history, as long as
-- it still has the drop (same item and time).
local function FillWinChoices(store)
	local history = StevioUIRollHistory and StevioUIRollHistory.records
	if type(history) ~= "table" then
		return
	end
	local byDrop = {}
	for _, record in ipairs(history) do
		local winner = record.winner
		local name = winner and not winner.isSelf and RollKey(winner)
		if name and record.link and record.time then
			byDrop[name .. "\0" .. record.link .. "\0" .. record.time] = WinChoice(winner.state)
		end
	end
	store:FillWinChoices(function(name, win)
		return win.link and win.time and byDrop[name .. "\0" .. win.link .. "\0" .. win.time] or nil
	end)
end

-- A decided group loot roll from the roll history (Modules/Rolls), passed
-- once per drop: every other player's choice and the winner's item.
function ns.PlayersRecordLoot(record)
	if not Players.active then
		return
	end
	local store, now = Players.store, time()
	for _, roll in ipairs(record.rolls or {}) do
		local name, choice = RollKey(roll), Choice(roll.state)
		if name and choice and not roll.isSelf then
			store:AddRoll(name, roll.class, choice, now)
		end
	end
	local winner = record.winner
	local name = winner and not winner.isSelf and RollKey(winner)
	if name and record.link then
		store:AddWin(name, winner.class, {
			link = record.link,
			encounter = record.encounter ~= "" and record.encounter or nil,
			instance = record.instance,
			time = record.time or now,
			choice = WinChoice(winner.state),
		}, now)
	end
	ns.PlayersWindow.Refresh()
end

-- Notch button -----------------------------------------------------------------

local function CreateNotchButton()
	if not ns.NotchButtons then
		return
	end
	ns.NotchButtons.CreateOwn(
		"StevioUI_PlayersButton",
		PW.ICON,
		T("Players", "Spieler"),
		nil,
		ns.PlayersWindow.Toggle,
		"StevioUI_Players"
	)
end

-- Reset ------------------------------------------------------------------------

local RESET_DIALOG = "STEVIOUI_RESET_PLAYERS"

-- Empties the player database. The current group starts afresh, as if
-- everyone had just joined.
function Players.ResetDatabase()
	local count = Players.store:Reset()
	ended, toRate = {}, {}
	Sync()
	ns.PlayersWindow.Reset()
	ns.Print(T("Player database emptied (%d players).", "Spieler-Datenbank geleert (%d Spieler)."):format(count))
end

StaticPopupDialogs[RESET_DIALOG] = {
	text = "%s",
	button1 = YES,
	button2 = NO,
	OnAccept = function()
		Players.ResetDatabase()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
}

-- Asks first: the database can't be brought back.
function Players.ConfirmReset()
	local count = #Players.store:Players()
	StaticPopup_Show(
		RESET_DIALOG,
		T(
			"Delete all %d players with every group, rating, note, verdict, tag and mark? This can't be undone.",
			"Alle %d Spieler mit allen Gruppen, Bewertungen, Notizen, Urteilen, Tags und Markierungen löschen? Das lässt sich nicht rückgängig machen."
		):format(count)
	)
end

-- API for other modules --------------------------------------------------------

-- Opens the player database on a player ("Name-Realm" or "Name"), e.g. from
-- the chat's name menu; false while the module is off. A player not in the
-- database yet is only saved with the first edit on their page (#138).
function ns.OpenPlayerNote(fullName)
	if not Players.active then
		return false
	end
	local name = Key(fullName)
	if not name then
		return false
	end
	ns.PlayersWindow.Open(name)
	return true
end

-- "Player info" in Blizzard's right-click menus of players: the unit frames,
-- group and raid members, friends and guild members (#145). The menus are
-- tagged "MENU_UNIT_<which>" (Blizzard_UnitPopupShared).
local UNIT_MENUS = { "PARTY", "RAID_PLAYER", "RAID", "PLAYER", "FRIEND", "GUILD" }

-- The stored name of the player a unit menu is about; nil when it isn't a
-- player, is you or the name is secret.
local function MenuPlayerKey(contextData)
	local unit = contextData and contextData.unit
	if unit and not issecretvalue(unit) then
		local isPlayer = UnitIsPlayer(unit)
		if issecretvalue(isPlayer) or not isPlayer then
			return nil
		end
		-- Names, not UnitIsUnit: that comparison can be secret.
		local key = UnitKey(unit)
		return key ~= UnitKey("player") and key or nil
	end
	-- Without a unit (friends, guild) the menu split the name into name and
	-- surname, the part UnitName gives as its second value.
	local name, surname = contextData and contextData.name, contextData and contextData.surname
	if not name or issecretvalue(name) or issecretvalue(surname) or name == "" then
		return nil
	end
	if surname and surname ~= "" then
		name = name .. "-" .. surname
	end
	local key = Key(name)
	return key ~= UnitKey("player") and key or nil
end

local function AddUnitMenuEntries()
	if not (Menu and Menu.ModifyMenu) then
		return
	end
	local function AddEntry(_, root, contextData)
		local name = Players.active and MenuPlayerKey(contextData)
		if not name then
			return
		end
		root:CreateDivider()
		root:CreateButton(T("Player info", "Spielerinfo"), function()
			ns.OpenPlayerNote(name)
		end)
	end
	for _, which in ipairs(UNIT_MENUS) do
		Menu.ModifyMenu("MENU_UNIT_" .. which, AddEntry)
	end
end

-- Players used to live in the notes (StevioUINotes.players, before #74):
-- they move over once, with the logout time their open sessions need.
local function TakeOverNotes()
	local notes = StevioUINotes
	if type(notes) ~= "table" or type(notes.players) ~= "table" then
		return
	end
	-- The logout time only belongs to the sessions moved into a new table.
	if StevioUIPlayers == nil then
		StevioUIPlayers = { loggedOut = notes.loggedOut }
	end
	StevioUIPlayers.players = StevioUIPlayers.players or {}
	for name, player in pairs(notes.players) do
		if StevioUIPlayers.players[name] == nil then
			StevioUIPlayers.players[name] = player
		end
	end
	notes.players, notes.loggedOut = nil, nil
end

function Players:OnEnable()
	TakeOverNotes()
	self.store = Store.New(StevioUIPlayers, { rejoinGrace = config.rejoinGrace, ownRealm = ns.OwnRealm() })
	StevioUIPlayers = self.store.db
	if self.store.upgradedFrom and self.store.upgradedFrom < 2 then
		FillWinChoices(self.store)
	end
	-- Sessions still open at the last logout ended then, not now: the time
	-- offline isn't spent in their place. After a /reload in the same group
	-- they continue (rejoinGrace). Without a recorded logout (a crash) they
	-- end at the next roster check, as before.
	local loggedOut = self.store.db.loggedOut
	self.store.db.loggedOut = nil
	if loggedOut then
		for _, name in ipairs(self.store:OpenNames()) do
			EndSession(name, loggedOut)
		end
	end
	ns.RegisterEvent("PLAYER_LOGOUT", function()
		Players.store.db.loggedOut = time()
	end)
	self.store:Prune(time(), config.keepUnratedDays)

	ns.RegisterEvent("GROUP_ROSTER_UPDATE", Sync)
	ns.RegisterEvent("PLAYER_ROLES_ASSIGNED", Sync)
	ns.RegisterEvent("PLAYER_ENTERING_WORLD", OnZoneChanged)
	ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", OnZoneChanged)
	ns.RegisterEvent("ENCOUNTER_END", OnEncounterEnd)
	ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
		CheckSeen("target")
	end)
	ns.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function()
		CheckSeen("mouseover")
	end)
	ns.RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit)
		CheckSeen(unit)
	end)
	ns.RegisterEvent("CHAT_MSG_WHISPER", OnWhisper)
	OnZoneChanged()

	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddUnitLines)

	CreateNotchButton()
	AddUnitMenuEntries()
end

-- /sui players toggles the window; /sui players <name> opens that player;
-- /sui players reset empties the database (after asking).
ns.RegisterModuleCommand("players", "players", function(input)
	-- The whole input: WoW Forever's names have a space ("First Last").
	local name = ns.Trim(input)
	if name == "" then
		name = nil
	end
	if name and name:lower() == "reset" then
		Players.ConfirmReset()
	elseif name then
		ns.OpenPlayerNote(name)
	else
		ns.PlayersWindow.Toggle()
	end
end)
