local _, ns = ...

-- The texts of the player database shared by its window, popup, tooltips
-- and chat lines. The window and popup are built from the kit (ns.Kit).

local PW = {}
ns.PlayerWidgets = PW

-- The roll choice and verdict colors ("need", "avoid", ...) by name in the kit.
ns.Kit.AddColors(ns.config.players.colors)

local Store = ns.PlayersStore
local T = ns.T

-- The player database's icon (notch button, window title).
PW.ICON = "Interface\\Icons\\Achievement_GuildPerk_HaveGroup WillTravel"

local ROLE_NAMES = {
	TANK = { "Tank", "Tank" },
	HEALER = { "Healer", "Heiler" },
	DAMAGER = { "DPS", "Schaden" },
}

function PW.RoleName(role)
	local names = ROLE_NAMES[role]
	return names and T(names[1], names[2]) or "–"
end

-- "★ 4.3 (3)" with the star as a texture, since the game fonts have none.
function PW.Rating(entry)
	if not entry then
		return "–"
	end
	return ("|T%s:0|t %s (%d)"):format(ns.Kit.ICON_STAR, Store.FormatAverage(entry.average), entry.count)
end

-- "★ 3.8 (4) · Healer 4.3 (3) · DPS 2.0 (1)", or nil when nothing is rated.
function PW.SummaryText(player)
	local summary = Store.Summary(player)
	if not summary.overall then
		return nil
	end
	local parts = { PW.Rating(summary.overall) }
	for _, role in ipairs(Store.ROLES) do
		local entry = summary[role]
		if entry then
			parts[#parts + 1] = ("%s %s (%d)"):format(
				PW.RoleName(role),
				Store.FormatAverage(entry.average),
				entry.count
			)
		end
	end
	return table.concat(parts, " · ")
end

-- Times (#86) ---------------------------------------------------------------------

-- Local midnight of the day of `now`.
function PW.DayStart(now)
	local day = date("*t", now)
	day.hour, day.min, day.sec = 0, 0, 0
	return time(day)
end

local WEEKDAYS = {
	{ "Su", "So" },
	{ "Mo", "Mo" },
	{ "Tu", "Di" },
	{ "We", "Mi" },
	{ "Th", "Do" },
	{ "Fr", "Fr" },
	{ "Sa", "Sa" },
}

function PW.Weekday(time)
	local names = WEEKDAYS[tonumber(date("%w", time)) + 1]
	return T(names[1], names[2])
end

-- When something happened, as short as the list needs it: "18:12" today,
-- the weekday within the week, else "12.11." (and the year when older).
function PW.When(time, now)
	if not time then
		return ""
	end
	local age = Store.Age(time, PW.DayStart(now))
	if age == "today" then
		return date("%H:%M", time)
	elseif age == "yesterday" or age == "week" then
		return PW.Weekday(time)
	elseif date("%Y", time) == date("%Y", now) then
		return ns.FormatDate(time)
	end
	return ns.FormatDate(time, true)
end

-- Where a session was: "Deadmines, Stockade", "Westfall · open world" or
-- "grouped now"; the second value is the open world part on its own.
function PW.SessionPlace(session)
	if session.open then
		return T("grouped now", "gerade in der Gruppe")
	elseif session.instance then
		return session.where
	elseif session.where then
		return session.where .. T(" · open world", " · offene Welt")
	end
	return "?"
end

local CHOICE_NAMES = {
	need = { "Need", "Bedarf" },
	greed = { "Greed", "Gier" },
	transmog = { "Transmog", "Transmog" },
	pass = { "Pass", "Passen" },
}

function PW.ChoiceName(choice)
	return T(CHOICE_NAMES[choice][1], CHOICE_NAMES[choice][2])
end

-- "Won 5 items · Need 40% · Greed 50% · Pass 10% (20 rolls)", or nil when
-- there is no loot to tell about.
function PW.LootText(stats)
	if stats.wins == 0 and stats.rollCount == 0 then
		return nil
	end
	local parts = { T("Won %d items", "%d Gegenstände gewonnen"):format(stats.wins) }
	if stats.rollCount > 0 then
		for _, choice in ipairs(Store.CHOICES) do
			local count = stats.rolls[choice]
			if count > 0 then
				parts[#parts + 1] = ("%s %d%%"):format(PW.ChoiceName(choice), Store.Percent(count, stats.rollCount))
			end
		end
		parts[#parts] = parts[#parts] .. T(" (%d rolls)", " (%d Würfe)"):format(stats.rollCount)
	end
	return table.concat(parts, " · ")
end

-- "Avoid · Needs on everything, Rage quit": the verdict and the tags, nil
-- when there are neither. Colored when `colored`: red for avoid, green for
-- play again.
function PW.VerdictText(player, colored)
	local parts = {}
	if player.verdict == "avoid" then
		parts[1] = T("Avoid", "Meiden")
	elseif player.verdict == "like" then
		parts[1] = T("Play again", "Gerne wieder")
	end
	if player.tags and #player.tags > 0 then
		parts[#parts + 1] = table.concat(player.tags, ", ")
	end
	if #parts == 0 then
		return nil
	end
	local text = table.concat(parts, " · ")
	local color = colored and ns.config.players.colors[player.verdict or ""]
	return color and (ns.Hex(color) .. text .. "|r") or text
end

-- Why a player is marked: "guild <Name> (matches "pattern")", plus where
-- they were seen since when that is another guild. Nil when not marked.
function PW.BlockReason(player)
	local blocked = player.blocked
	if not blocked then
		return nil
	end
	local text = T('guild <%s> (matches "%s")', 'Gilde <%s> (passt zu "%s")'):format(
		blocked.guild or "?",
		blocked.pattern or "?"
	)
	if player.guild and player.guild ~= blocked.guild then
		text = text .. T(", since seen in <%s>", ", seitdem gesehen in <%s>"):format(player.guild)
	end
	return text
end
