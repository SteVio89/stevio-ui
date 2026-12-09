local _, ns = ...

-- Rating groups: a small window listing a group's players with role, stars,
-- comment and verdict. It opens after leaving a group (once out of combat),
-- and from the overview's "Rate now" for every unrated group of the last
-- week, one after the other (#86). Ratings are saved as they are clicked;
-- "Later" moves on to the next group, the players stay unrated in the
-- players window. Built from the kit like the players window (#139).

local Popup = {}
ns.PlayersPopup = Popup

local Store = ns.PlayersStore
local PW = ns.PlayerWidgets
local K = ns.Kit
local config = ns.config.players
local T = ns.T

local ROW_HEIGHT = 30
local TOP = 44
local WIDTH = 820
local LABEL_WIDTH = 150

local frame
-- The groups still to show and the one shown: { entries = { { name, class,
-- session } }, prompt = true for a group too large to list at once }.
local queue, position = {}, 0

local function Players()
	return ns.Players.store
end

-- The title with the place in the queue, and the button's text.
local function UpdateHeader(rated)
	frame.rated = rated
	local title = T("Rate your group", "Bewerte deine Gruppe")
	if #queue > 1 then
		title = title .. (" (%d/%d)"):format(position, #queue)
	end
	frame.title:SetText(title)
	if rated then
		frame.close:SetLabel(position < #queue and T("Next", "Weiter") or T("Done", "Fertig"))
	else
		frame.close:SetLabel(T("Later", "Später"))
	end
end

local function RoleText(role)
	return role and PW.RoleName(role) or T("Role?", "Rolle?")
end

local function OnRated()
	UpdateHeader(true)
	ns.PlayersWindow.Refresh()
end

-- One player of the group: name, role, stars, comment and the verdict
-- switch. Edits go straight into the session and the player.
local function CreateRow(index)
	local row = CreateFrame("Frame", nil, frame)
	row:SetHeight(ROW_HEIGHT - 4)
	row:SetPoint("TOPLEFT", 12, -TOP - (index - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT", -12, 0)

	row.label = K.Text(row, 12, "textStrong")
	row.label:SetPoint("LEFT")
	row.label:SetWidth(LABEL_WIDTH)
	row.label:SetWordWrap(false)

	row.role = K.Chip(row, 22)
	row.role:SetPoint("LEFT", LABEL_WIDTH + 8, 0)
	row.role.tooltip = T("Click to change the role", "Klicken wechselt die Rolle")
	row.role:SetScript("OnClick", function(self)
		row.session.role = Store.NextRole(row.session.role)
		self:SetChip(RoleText(row.session.role))
		OnRated()
	end)

	row.stars = K.Stars(row, 16, function(stars)
		Store.Rate(row.session, stars)
		OnRated()
	end, 4)
	row.stars:SetPoint("LEFT", LABEL_WIDTH + 8 + 84, 0)

	row.verdict = K.Segmented(row, {
		{ "like", T("Play again", "Gerne wieder"), "like" },
		{ "neutral", T("Neutral", "Neutral") },
		{ "avoid", T("Avoid", "Meiden"), "avoid" },
	}, function(key)
		Players():SetVerdict(row.name, key ~= "neutral" and key or nil, time())
		OnRated()
	end, 24)
	row.verdict:SetPoint("RIGHT")

	-- Saved with every key, the window only refreshed once the typing is
	-- done: it recomputes the whole list and overview (#141).
	row.comment = K.Input(row, T("Add a comment …", "Kommentar hinzufügen …"), function(text)
		Store.SetComment(row.session, text)
		UpdateHeader(true)
	end, 24)
	row.comment:SetPoint("LEFT", row.stars, "RIGHT", 14, 0)
	row.comment:SetPoint("RIGHT", row.verdict, "LEFT", -10, 0)
	row.comment.edit:HookScript("OnEditFocusLost", function()
		ns.PlayersWindow.Refresh()
	end)

	function row:Set(entry)
		-- A row gets the next group's player while its comment may still be
		-- focused: the typed text must not go into that session.
		if entry.session ~= self.session and self.comment.edit:HasFocus() then
			self.comment.edit:ClearFocus()
		end
		self.name, self.session = entry.name, entry.session
		self.label:SetText(K.ColoredName(entry.name, entry.class))
		self.role:SetChip(RoleText(entry.session.role))
		self.stars:SetValue(entry.session.stars)
		self.comment:SetText(entry.session.comment)
		local player = Players():Player(entry.name)
		self.verdict:Select(player and player.verdict or "neutral")
	end
	return row
end

-- Splits the shown group into groups of at most popupMaxPlayers and shows
-- the first of them.
local function RateAll()
	local entries = queue[position].entries
	local size = math.max(1, config.popupMaxPlayers)
	table.remove(queue, position)
	local at = position
	for first = 1, #entries, size do
		local part = {}
		for index = first, math.min(first + size - 1, #entries) do
			part[#part + 1] = entries[index]
		end
		table.insert(queue, at, { entries = part })
		at = at + 1
	end
	position = position - 1
	Popup.Next()
end

local function CreatePopup()
	frame = CreateFrame("Frame", "StevioUI_PlayersPopup", UIParent)
	frame:SetWidth(WIDTH)
	frame:SetPoint("TOP", 0, -140)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	ns.CreatePanel(frame, { color = ns.PanelColor() })
	tinsert(UISpecialFrames, frame:GetName())

	frame.title = K.Text(frame, 14, "textStrong")
	frame.title:SetPoint("TOPLEFT", 14, -14)
	frame.place = K.Text(frame, 11, "textMuted")
	frame.place:SetPoint("LEFT", frame.title, "RIGHT", 12, -1)
	frame.place:SetPoint("RIGHT", -130, 0)
	frame.place:SetWordWrap(false)

	frame.close = K.Button(frame, "", 24)
	frame.close:SetPoint("TOPRIGHT", -10, -9)
	frame.close:SetScript("OnClick", function()
		Popup.Next()
	end)

	-- A group too large to list: how many, and a button to rate them all
	-- in parts.
	frame.prompt = K.Text(frame, 12, "text")
	frame.prompt:SetPoint("TOPLEFT", 14, -TOP - 6)
	frame.rateAll = K.Button(frame, "", 24)
	frame.rateAll:SetPoint("LEFT", frame.prompt, "RIGHT", 12, 0)
	frame.rateAll:SetActive(true)
	frame.rateAll:SetScript("OnClick", RateAll)

	frame.rows = K.Pool(CreateRow)
end

local function ShowGroup(group)
	local entries = group.entries
	UpdateHeader(false)
	local first = entries[1] and entries[1].session
	local place = first and PW.SessionPlace(first) or ""
	if first and first.start then
		place = ("%s · %s"):format(ns.NotesWidgets.Date(first.start), place)
	end
	frame.place:SetText(place)

	frame.prompt:SetShown(group.prompt == true)
	frame.rateAll:SetShown(group.prompt == true)
	local rows = 0
	if group.prompt then
		frame.prompt:SetText(
			T("%d players from your group to rate.", "%d Spieler aus deiner Gruppe zu bewerten."):format(#entries)
		)
		frame.rateAll:SetLabel(T("Rate all %d", "Alle %d bewerten"):format(#entries))
		frame:SetHeight(TOP + ROW_HEIGHT + 14)
	else
		for index, entry in ipairs(entries) do
			frame.rows:Get(index):Set(entry)
		end
		rows = #entries
		frame:SetHeight(TOP + rows * ROW_HEIGHT + 14)
	end
	frame.rows:HideFrom(rows + 1)
	frame:Show()
end

-- Shows the next group of the queue, or closes the popup after the last.
function Popup.Next()
	position = position + 1
	local group = queue[position]
	if group then
		ShowGroup(group)
	else
		queue, position = {}, 0
		frame:Hide()
	end
end

-- groups: { { entries = { { name, class, session } } } }, shown one after
-- the other (Store:UnratedGroups).
function Popup.ShowQueue(groups)
	if #groups == 0 then
		return
	end
	if not frame then
		CreatePopup()
	end
	queue, position = groups, 0
	Popup.Next()
end

-- entries: { name, class, session } of the players of the group just left.
-- While another group is shown it waits behind it. A group larger than
-- popupMaxPlayers first only says how many there are, with a button to
-- rate them all (#146).
function Popup.Show(entries)
	local group = { entries = entries, prompt = #entries > config.popupMaxPlayers or nil }
	if frame and frame:IsShown() and position > 0 then
		queue[#queue + 1] = group
		UpdateHeader(frame.rated)
		return
	end
	Popup.ShowQueue({ group })
end
