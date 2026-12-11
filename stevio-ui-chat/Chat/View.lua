local ns = StevioUI

local config = ns.config.chat
local style = ns.config.style
local C = ns.ChatInternal

-- The channel view: sidebar with the channels, header, messages and input line.

-- A message frame can't draw lines, so the date line is made of dashes.
local function DayLine(entry)
	return C.GREY .. "——  " .. C.Day(entry.time) .. "  ——|r"
end

-- A line kept during the chat lockdown, with its hidden text shown live
-- (#94, see Receive.lua and C.LiveText). Should the client refuse even
-- joining the hidden text to the rest, the text shows on its own. Returns nil
-- for other lines.
local function LiveLine(channel, entry)
	local live = entry.pending and C.LiveLine(entry.pending)
	if not live then
		return nil
	end
	local r, g, b = 1, 1, 1
	if live.colorType then
		r, g, b = C.TypeColor(live.colorType)
	end
	local ok, line = pcall(C.LiveText, channel, entry, live, C.TypeColor)
	return ok and line or live.text, r, g, b
end

-- Adds `entry` to the message frame, after a date line when it starts a new
-- day; `previous` is the last message shown before it.
function C.ShowEntry(channel, previous, entry)
	if ns.ChatHistory.StartsDay(previous, entry, C.Day) then
		C.ui.messages:AddMessage(DayLine(entry))
	end
	local line, r, g, b = LiveLine(channel, entry)
	if not line then
		line, r, g, b = C.FormatEntry(channel, entry, C.TypeColor)
	end
	C.ui.messages:AddMessage(line, r or 1, g or 1, b or 1)
	if entry.time then
		C.ui.lastTimed = entry
	end
end

-- A line just stored in `channel` (a copy of `entry` when the open view is
-- the heading it sits under), added to the open view when it shows there.
function C.AppendEntry(channel, entry)
	local selected = C.state.selected
	if selected == channel.key then
		C.ShowEntry(channel, ns.ChatHistory.PreviousTimed(channel.messages, #channel.messages), entry)
	elseif C.IsGroupKey(selected) then
		local group = C.Selected()
		local label = group and group.labels[channel.key]
		if label then
			local copy = ns.ChatHistory.Mirror(entry, channel.key, label, channel.chatType)
			C.ShowEntry(group, C.ui.lastTimed, copy)
		end
	end
end

function C.RenderMessages(channel)
	local messages = C.ui.messages
	messages:Clear()
	C.ui.lastTimed = nil
	if not channel then
		return
	end
	-- Room for every stored line and a date line before each: a heading's
	-- view (#78) holds the lines of all its channels, also those that arrive
	-- while it is open.
	local channels = channel.members and math.max(1, #channel.members) or 1
	messages:SetMaxLines(channels * config.historyLimit * 2)
	local previous
	for _, entry in ipairs(channel.messages) do
		C.ShowEntry(channel, previous, entry)
		previous = entry.time and entry or previous
	end
	messages:ScrollToBottom()
end

-- Opens channel `key` in the message area, closing the copy view; returns the
-- channel. The sidebar and unread counts are left to the caller.
function C.ShowChannel(key)
	C.state.selected = key
	C.ui.copy:Hide()
	local channel = C.Selected()
	C.RenderMessages(channel)
	return channel
end

-- Muted until hovered, like the other icons; the ✕ is two crossed lines,
-- as the standard font has no such glyph.
local function CreateDeleteButton(row)
	local button = CreateFrame("Button", nil, row)
	button:SetSize(config.rowHeight, config.rowHeight)
	button:SetPoint("RIGHT")
	local px = ns.PixelSize(row)
	for _, angle in ipairs({ 45, -45 }) do
		local line = button:CreateTexture(nil, "ARTWORK")
		line:SetSize(9, 1.5 * px)
		line:SetPoint("CENTER")
		line:SetColorTexture(unpack(config.deleteColor))
		line:SetRotation(math.rad(angle))
	end
	button:SetScript("OnClick", function()
		C.DeleteChannel(row.key)
	end)
	button:Hide()
	return button
end

-- The ✕ shows while the cursor is over a deletable row, in place of the unread pill.
local function UpdateRowHover(row)
	local over = row:IsMouseOver() and row.deletable
	row.delete:SetShown(over)
	row.pill:SetShown(row.unread > 0 and not over)
end

local function CreateRow()
	local ui = C.ui
	local palette = style.palette
	local row = CreateFrame("Button", nil, ui.list)
	row:SetHeight(config.rowHeight)

	row.highlight = row:CreateTexture(nil, "BACKGROUND")
	row.highlight:SetAllPoints()
	row.highlight:SetColorTexture(unpack(palette.selected))
	row.marker = row:CreateTexture(nil, "ARTWORK")
	row.marker:SetSize(2, config.rowHeight - 4)
	row.marker:SetPoint("LEFT")
	row.marker:SetColorTexture(unpack(palette.accent))

	row.text = ns.CreateFontString(row, config.sidebarFontSize, "LEFT")
	row.text:SetPoint("LEFT", 8, 0)
	row.text:SetPoint("RIGHT", -config.rowHeight, 0)

	-- The unread count, right aligned in a pill.
	row.pill = CreateFrame("Frame", nil, row)
	row.pill:SetHeight(14)
	row.pill:SetPoint("RIGHT", -4, 0)
	ns.CreateBackground(row.pill, palette.pill)
	row.pill.text = ns.CreateFontString(row.pill, config.sidebarFontSize - 3, "CENTER")
	row.pill.text:SetPoint("CENTER")
	row.pill.text:SetTextColor(unpack(palette.pillText))

	row.delete = CreateDeleteButton(row)
	row.unread = 0
	local function Hover()
		UpdateRowHover(row)
	end
	row:SetScript("OnEnter", Hover)
	row:SetScript("OnLeave", Hover)
	row.delete:SetScript("OnEnter", Hover)
	row.delete:SetScript("OnLeave", Hover)

	row:SetScript("OnClick", function()
		C.Select(row.key)
	end)
	return row
end

-- The text color of a heading: strong while its view is open, brighter under
-- the cursor.
local function UpdateHeadingColor(heading)
	local palette = style.palette
	local color = heading.selected and palette.textStrong
		or heading:IsMouseOver() and palette.textMuted
		or palette.textFaint
	heading.text:SetTextColor(unpack(color))
end

-- A section heading of the sidebar; a click opens all channels under it (#78).
local function CreateHeading()
	local palette = style.palette
	local heading = CreateFrame("Button", nil, C.ui.list)
	heading:SetHeight(config.headerHeight)
	heading.highlight = heading:CreateTexture(nil, "BACKGROUND")
	heading.highlight:SetAllPoints()
	heading.highlight:SetColorTexture(unpack(palette.selected))
	heading.marker = heading:CreateTexture(nil, "ARTWORK")
	heading.marker:SetSize(2, config.headerHeight - 4)
	heading.marker:SetPoint("LEFT")
	heading.marker:SetColorTexture(unpack(palette.accent))
	heading.text = ns.CreateFontString(heading, config.sidebarFontSize - 3, "LEFT")
	heading.text:SetPoint("LEFT", 8, 0)
	heading.text:SetPoint("RIGHT", -4, 0)
	heading:SetScript("OnEnter", UpdateHeadingColor)
	heading:SetScript("OnLeave", UpdateHeadingColor)
	heading:SetScript("OnClick", function(self)
		C.Select(self.key)
	end)
	return heading
end

-- Scrolls the channel list to `offset` (clamped) and moves the scroll thumb.
local function SetSidebarScroll(offset)
	local ui = C.ui
	local listHeight = ui.listHeight or 0
	local viewHeight = ui.listScroll:GetHeight()
	offset = C.ClampSidebarScroll(offset, viewHeight, listHeight)
	ui.listScroll:SetVerticalScroll(offset)
	if viewHeight <= 0 or listHeight <= viewHeight then
		ui.thumb:Hide()
		return
	end
	ui.thumb:SetHeight(viewHeight * viewHeight / listHeight)
	ui.thumb:SetPoint("TOPRIGHT", ui.sidebar, "TOPRIGHT", 0, -viewHeight * offset / listHeight)
	ui.thumb:Show()
end

local function ShowRow(row, entry, top)
	local channel = entry.channel
	local palette = style.palette
	row.key = channel.key
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, -top)
	row:SetPoint("TOPRIGHT", 0, -top)

	local selected = channel.key == C.state.selected
	local unread = C.Unread(channel)
	row.unread = unread
	row.text:SetText(entry.label)
	if selected then
		row.text:SetTextColor(unpack(palette.textStrong))
	else
		local r, g, b = C.ChannelColor(channel)
		row.text:SetTextColor(r, g, b, unread > 0 and 1 or 0.7)
	end
	row.highlight:SetShown(selected)
	row.marker:SetShown(selected)
	if unread > 0 then
		row.pill.text:SetText(unread)
		row.pill:SetWidth(row.pill.text:GetStringWidth() + 10)
	end
	row.deletable = C.store.IsDeletable(channel, config.main.enabled)
	UpdateRowHover(row)
	row:Show()
	return selected
end

-- "Main › Party": the channel in strong text, the one Main writes to in its color.
local function RefreshHeader()
	local ui, palette = C.ui, style.palette
	local channel = C.Selected()
	if not channel then
		ui.header:SetText("")
		return
	end
	local text = ns.Hex(palette.textStrong) .. C.Label(channel) .. "|r"
	local target = C.IsMain(channel.key) and C.MainTarget()
	if target then
		text = ("%s %s›|r %s%s|r"):format(
			text,
			ns.Hex(palette.textFaint),
			C.ColorCode(C.ChannelColor(target)),
			C.Label(target)
		)
	end
	ui.header:SetText(text)
end

function C.RefreshSidebar()
	local ui, store = C.ui, C.store
	local entries = C.SidebarEntries(store:Sorted(config.kindOrder))
	local tops, listHeight = C.SidebarLayout(entries, config.rowHeight, config.headerHeight)
	local rowCount, headingCount = 0, 0
	local selectedIndex
	for index, entry in ipairs(entries) do
		if entry.header then
			headingCount = headingCount + 1
			local heading = ui.headings[headingCount] or CreateHeading()
			ui.headings[headingCount] = heading
			heading.key = entry.group
			heading.selected = entry.group == C.state.selected
			heading.text:SetText(C.Upper(entry.header))
			heading.highlight:SetShown(heading.selected)
			heading.marker:SetShown(heading.selected)
			UpdateHeadingColor(heading)
			heading:ClearAllPoints()
			heading:SetPoint("TOPLEFT", 0, -tops[index])
			heading:SetPoint("TOPRIGHT", 0, -tops[index])
			heading:Show()
			if heading.selected then
				selectedIndex = index
			end
		else
			rowCount = rowCount + 1
			local row = ui.rows[rowCount] or CreateRow()
			ui.rows[rowCount] = row
			if ShowRow(row, entry, tops[index]) then
				selectedIndex = index
			end
		end
	end
	for index = rowCount + 1, #ui.rows do
		ui.rows[index]:Hide()
	end
	for index = headingCount + 1, #ui.headings do
		ui.headings[index]:Hide()
	end

	-- More channels than fit scroll; a newly selected one is scrolled into view,
	-- otherwise the list stays where the player scrolled it.
	ui.listHeight = listHeight
	ui.list:SetHeight(math.max(1, listHeight))
	local offset = ui.listScroll:GetVerticalScroll()
	local viewHeight = ui.listScroll:GetHeight()
	if selectedIndex and viewHeight > 0 and C.state.selected ~= ui.scrolledTo then
		local height = entries[selectedIndex].header and config.headerHeight or config.rowHeight
		offset = C.ScrollToRow(offset, viewHeight, tops[selectedIndex], height)
		ui.scrolledTo = C.state.selected
	end
	SetSidebarScroll(offset)

	RefreshHeader()
	C.RefreshInput()
end

-- The input line's placeholder (where Enter writes to) and its border: grey,
-- or while typing the color of the chat type Blizzard's input box writes to.
function C.RefreshInput()
	local input = C.ui.input
	if not input then
		return
	end
	local active = C.state.typing and ACTIVE_CHAT_EDIT_BOX
	input.hint:SetText(C.InputHint(C.Selected(), C.InLockdown()))
	input.hint:SetShown(not active)
	local info
	if active then
		local chatType = active:GetChatType()
		-- A chat channel in its own color, like Blizzard's box header and the
		-- sidebar row: Blizzard sets the box's channel target to its number.
		local number = chatType == "CHANNEL" and active:GetChannelTarget()
		info = number and ChatTypeInfo["CHANNEL" .. number]
		if not (info and info.r) then
			info = ChatTypeInfo[chatType or ""]
		end
	end
	if info and info.r then
		input.border:SetColor(info.r, info.g, info.b)
	else
		input.border:SetColor(unpack(config.inputBorderColor))
	end
end

-- The input line: the box and placeholder of the chat's input. The typing
-- itself happens in Blizzard's input box, which covers the line (#94, see
-- Input.lua); while the chat is shown, a click on the line lands in that box,
-- and the game opens it (Blizzard.lua). Only with chat style "classic", where
-- Blizzard hides the idle box, does the click reach this line: it can't open
-- the box (addon code never does), so it only keeps the chat open.
local function CreateInput(frame)
	local ui = C.ui
	local input = CreateFrame("Button", nil, frame)
	-- Room above and below the text, so tall letters (Ä, É), descenders and
	-- the text's shadow aren't cut off at the box's edge (#79).
	input:SetHeight(math.max(config.rowHeight, config.fontSize + 10))
	input:SetPoint("BOTTOMLEFT", ui.sidebar, "BOTTOMRIGHT", 6, 4)
	input:SetPoint("BOTTOMRIGHT", -6, 4)
	ns.CreateBackground(input, config.inputBackgroundColor)
	input.border = ns.CreateBorder(input)
	input.hint = ns.CreateFontString(input, config.fontSize, "LEFT")
	input.hint:SetPoint("LEFT", 4, 0)
	input.hint:SetPoint("RIGHT", -4, 0)
	input.hint:SetTextColor(unpack(style.palette.textFaint))
	input:SetScript("OnClick", function()
		ns.FocusChatInput()
	end)
	ui.input = input
end

local function CreateMessages(frame)
	local ui = C.ui
	local messages = CreateFrame("ScrollingMessageFrame", nil, frame)
	C.ApplyFont(messages)
	messages:SetJustifyH("LEFT")
	messages:SetFading(false)
	-- Room for a date line before each message, so date lines never push
	-- stored messages out of the view.
	messages:SetMaxLines(config.historyLimit * 2)
	messages:SetPoint("TOPLEFT", ui.header, "BOTTOMLEFT", 0, -7)
	messages:SetPoint("BOTTOMRIGHT", ui.input, "TOPRIGHT", 0, config.inputGap)
	-- Blizzard's message frame clips its lines to its own bounds, and the last
	-- line sits right on its bottom edge, so that line's descenders (g, y),
	-- shadow and inline icons were cut off (#89). Its line container reaches
	-- down to just above the input line instead; the lines stay where they are.
	local lines = messages.FontStringContainer
	lines:ClearAllPoints()
	lines:SetPoint("TOPLEFT", messages)
	lines:SetPoint("BOTTOMRIGHT", ui.input, "TOPRIGHT", 0, config.inputClipGap)
	messages:EnableMouseWheel(true)
	messages:SetScript("OnMouseWheel", function(self, delta)
		-- Wheel up (delta > 0) scrolls back, like ScrollUp.
		self:ScrollByAmount(delta * config.scrollStep)
	end)
	messages:SetHyperlinksEnabled(true)
	-- A click on a channel tag in Main writes to that channel, in a heading's
	-- view it opens that channel;
	-- a left click on a player's name opens the whisper channel with them,
	-- a right click our menu for them (see C.ShowPlayerMenu);
	-- a shift click on a name and other links stay Blizzard's, except for
	-- links whose click opens Blizzard's input box (C.OpensChatInput): from
	-- here that would be addon code opening it (see Input.lua).
	messages:SetScript("OnHyperlinkClick", function(self, link, text, button)
		local channelKey = ns.ChatHistory.LinkedChannel(link)
		if channelKey and C.IsGroupKey(C.state.selected) then
			C.Select(channelKey)
			return
		end
		if channelKey then
			C.PickMainTarget(channelKey)
			return
		end
		local player = ns.ChatHistory.LinkedPlayer(link)
		local chatLink = IsModifiedClick("CHATLINK")
		if player and button == "LeftButton" and not chatLink then
			C.OpenWhisper(player)
			return
		end
		if player and button == "RightButton" and not chatLink then
			C.ShowPlayerMenu(self, player)
			return
		end
		if C.OpensChatInput(link, chatLink) then
			return
		end
		-- A shift click on a name puts it into the line being typed (or looks
		-- them up), which Blizzard handles for a chat frame: its own takes it.
		SetItemRef(link, text, button, player and DEFAULT_CHAT_FRAME or self)
	end)
	ui.messages = messages
end

-- The sidebar's channel rows sit in a scroll frame, which clips them, so a
-- long list scrolls with the mouse wheel instead of running out of the chat.
local function CreateChannelList()
	local ui = C.ui
	local scroll = CreateFrame("ScrollFrame", nil, ui.sidebar)
	scroll:SetAllPoints()
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		SetSidebarScroll(self:GetVerticalScroll() - delta * config.rowHeight)
	end)
	scroll:SetScript("OnSizeChanged", function(self)
		SetSidebarScroll(self:GetVerticalScroll())
	end)

	local list = CreateFrame("Frame", nil, scroll)
	list:SetSize(config.sidebarWidth, 1)
	scroll:SetScrollChild(list)

	local thumb = ui.sidebar:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(unpack(config.scrollThumbColor))
	thumb:SetWidth(2)
	thumb:Hide()

	ui.listScroll, ui.list, ui.thumb = scroll, list, thumb
end

function C.CreateChannelView()
	local ui = C.ui
	local frame = CreateFrame("Frame", "StevioUI_Chat", UIParent)
	frame:SetSize(C.ChatWidth(), config.height)
	ns.SetPoint(frame, config.position)
	frame:SetFrameStrata("MEDIUM")
	frame:EnableMouse(true)
	frame:Hide()
	-- The panel color without its alpha: the background's opacity is its own (below).
	local panel = style.palette.panel
	ui.background = ns.CreateBackground(frame, { panel[1], panel[2], panel[3], 1 }, -7)
	-- No glass edge: its light line reads as a second border (#77).
	ns.CreateBorder(frame)
	ns.CreateShadow(frame)
	C.GREY = ns.Hex(style.palette.textFaint)
	ui.frame = frame
	-- The background turns solid while the chat is read closely (#69); a chat
	-- that just showed starts at its opacity instead of fading to it.
	local function TargetAlpha()
		local active = frame:IsMouseOver() or C.state.typing or ui.copy:IsShown()
		return C.BackgroundAlpha(active)
	end
	frame:SetScript("OnShow", function()
		ui.background:SetAlpha(TargetAlpha())
	end)
	frame:SetScript("OnUpdate", function(_, elapsed)
		local current, target = ui.background:GetAlpha(), TargetAlpha()
		if current ~= target then
			local step = config.fadeTime > 0 and elapsed / config.fadeTime or 1
			ui.background:SetAlpha(C.Approach(current, target, step))
		end
	end)
	ui.rows = {}
	ui.headings = {}

	ui.sidebar = CreateFrame("Frame", nil, frame)
	ui.sidebar:SetWidth(config.sidebarWidth)
	ui.sidebar:SetPoint("TOPLEFT", 0, -4)
	ui.sidebar:SetPoint("BOTTOMLEFT")
	CreateChannelList()
	local divider = frame:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(unpack(config.dividerColor))
	divider:SetWidth(ns.PixelSize(frame))
	divider:SetPoint("TOPLEFT", ui.sidebar, "TOPRIGHT")
	divider:SetPoint("BOTTOMLEFT", ui.sidebar, "BOTTOMRIGHT")

	ui.header = ns.CreateFontString(frame, config.sidebarFontSize, "LEFT")
	ui.header:SetPoint("TOPLEFT", ui.sidebar, "TOPRIGHT", 6, 0)
	local headerLine = frame:CreateTexture(nil, "ARTWORK")
	headerLine:SetColorTexture(unpack(config.dividerColor))
	headerLine:SetHeight(ns.PixelSize(frame))
	headerLine:SetPoint("TOPLEFT", ui.header, "BOTTOMLEFT", 0, -3)
	headerLine:SetPoint("RIGHT", frame, "RIGHT", -6, 0)

	CreateInput(frame)
	CreateMessages(frame)
	C.CreateCopyView(frame)
end
