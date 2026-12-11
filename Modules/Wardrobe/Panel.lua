local _, ns = ...

-- The mannequin (#103): a panel beside Blizzard's bags (or beside the bank
-- while it is open) with one tab per set and the set's slots like on the
-- character sheet. Dropping an item from the bags or bank on it puts it
-- into the shown set, without equipping it; right-click empties a slot.

local Panel = {}
ns.WardrobePanel = Panel

local Slots = ns.WardrobeSlots
local Items = ns.WardrobeItems
local Equip = ns.WardrobeEquip
local Plan = ns.WardrobePlan
local config = ns.config.wardrobe
local style = ns.config.style
local T = ns.T

local PAD = 10
local GAP = 4
local TAB_HEIGHT = 20

local store, slots
local frame
local slotButtons = {}
local addTab
-- Runs after a change to the sets (the module refreshes everything).
Panel.onChange = nil

local function Changed()
	if Panel.onChange then
		Panel.onChange()
	end
end

-- Name popups --------------------------------------------------------------------

StaticPopupDialogs.STEVIOUI_WARDROBE_NAME = {
	text = "%s",
	button1 = OKAY,
	button2 = CANCEL,
	hasEditBox = true,
	maxLetters = 32,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnShow = function(self, data)
		local edit = self:GetEditBox()
		edit:SetText(data.text or "")
		edit:HighlightText()
		edit:SetFocus()
	end,
	OnAccept = function(self, data)
		data.callback(self:GetEditBox():GetText())
	end,
	EditBoxOnEnterPressed = function(self, data)
		data.callback(self:GetText())
		self:GetParent():Hide()
	end,
	EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
}

StaticPopupDialogs.STEVIOUI_WARDROBE_DELETE = {
	text = "%s",
	button1 = YES,
	button2 = NO,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnAccept = function(_, data)
		data.callback()
	end,
}

local function ReportNameProblem(problem, name)
	if problem == "exists" then
		ns.Print(T("A set named %s exists already.", "Ein Set namens %s gibt es schon."):format(name))
	elseif problem == "empty" then
		ns.Print(T("A set needs a name.", "Ein Set braucht einen Namen."))
	end
end

local function AskName(question, text, callback)
	StaticPopup_Show("STEVIOUI_WARDROBE_NAME", question, nil, { text = text, callback = callback })
end

-- A new set starts with what is worn, like a new action set starts as a
-- copy of the bars.
local function NewSet()
	AskName(
		T(
			"Name of the new set (it starts with what you wear):",
			"Name des neuen Sets (es beginnt mit deiner Ausrüstung):"
		),
		"",
		function(name)
			Items.Scan()
			local index, problem = store:Add(name, Items.Worn())
			if not index then
				ReportNameProblem(problem, name)
			end
			Changed()
		end
	)
end

local function RenameSet(index)
	local set = store:Get(index)
	AskName(T("New name of %s:", "Neuer Name für %s:"):format(set.name), set.name, function(name)
		local oldName = set.name
		local ok, problem = store:Rename(index, name)
		if ok then
			Equip.RenameBlizzardCopy(oldName, set.name)
		else
			ReportNameProblem(problem, name)
		end
		Changed()
	end)
end

local function DeleteSet(index)
	local set = store:Get(index)
	StaticPopup_Show(
		"STEVIOUI_WARDROBE_DELETE",
		T(
			"Delete the set %s? Its items stay where they are.",
			"Set %s löschen? Seine Gegenstände bleiben, wo sie sind."
		):format(set.name),
		nil,
		{
			callback = function()
				Equip.DeleteBlizzardCopy(set.name)
				store:Remove(index)
				Changed()
			end,
		}
	)
end

-- Dropping items -------------------------------------------------------------------

-- Puts the cursor's item into the shown set: into `slotName` if it fits
-- there, otherwise into the slot it fits (`slotName` nil: dropped on the panel).
local function Drop(slotName)
	local item = Items.Cursor()
	if not item then
		return
	end
	local index = store:Shown()
	local set = store:Get(index)
	if not set then
		ns.Print(T("Create a set first (the + tab).", "Lege zuerst ein Set an (der Reiter +)."))
		return
	end
	local opts = { available = slots.byName, canDualWield = CanDualWield and CanDualWield() }
	local target = Slots.Pick(item.equipLoc, slotName, opts, function(name)
		return set.items[name] == nil
	end)
	if not target then
		ns.Print(T("%s can't be part of a set.", "%s kann nicht Teil eines Sets sein."):format(item.link))
		return
	end
	if C_PlayerInfo and C_PlayerInfo.CanUseItem and not C_PlayerInfo.CanUseItem(item.itemID) then
		ns.Print(T("You can't wear %s.", "Du kannst %s nicht tragen."):format(item.link))
		return
	end
	store:SetItem(index, target, item)
	ClearCursor()
	Changed()
end

-- Slots --------------------------------------------------------------------------

local STATUS_TEXT = {
	worn = { "Worn", "Angelegt" },
	body = { "Worn in another slot", "In einem anderen Platz angelegt" },
	bags = { "In the bags", "In den Taschen" },
	bank = { "In the bank", "In der Bank" },
	missing = { "Missing – sold, mailed or destroyed?", "Fehlt – verkauft, verschickt oder zerstört?" },
}

local function SlotItem(button)
	local set = store:Get(store:Shown())
	return set and set.items[button.slot.name]
end

local function ShowSlotTooltip(button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	local item = SlotItem(button)
	if not item then
		GameTooltip:SetText(_G[button.slot.name] or button.slot.name)
		GameTooltip:AddLine(T("Drop an item here.", "Zieh einen Gegenstand hierher."), 1, 1, 1)
		GameTooltip:Show()
		return
	end
	local entry = Items.Location(item.guid)
	if entry and entry.place == "worn" then
		GameTooltip:SetInventoryItem("player", entry.id)
	elseif entry then
		GameTooltip:SetBagItem(entry.bag, entry.slot)
	else
		GameTooltip:SetHyperlink(item.link)
	end
	local status = Plan.Status(item, button.slot.name, Items.Where)
	local color = status == "missing" and style.palette.danger or style.palette.accent
	GameTooltip:AddLine(T(STATUS_TEXT[status][1], STATUS_TEXT[status][2]), unpack(color))
	GameTooltip:AddLine(T("Right-click: remove from the set", "Rechtsklick: aus dem Set nehmen"), 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function CreateSlot(slot)
	local size = config.slotSize
	local button = CreateFrame("Button", nil, frame)
	button:SetSize(size, size)
	button.slot = slot
	ns.CreateBackground(button, style.palette.cell)
	ns.CreateBorder(button)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	ns.CropIcon(button.icon)
	button.quality = ns.CreateInsetBorder(button, 5, 1)
	button.badge = ns.CreateFontString(button, 10, "RIGHT")
	button.badge:SetPoint("BOTTOMRIGHT", -2, 2)
	button.worn = button:CreateTexture(nil, "OVERLAY", nil, 6)
	button.worn:SetPoint("BOTTOMLEFT", 2, 2)
	button.worn:SetSize(6, 6)
	button:SetHighlightTexture(style.texture)
	button:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)

	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnReceiveDrag", function(self)
		Drop(self.slot.name)
	end)
	button:SetScript("OnClick", function(self, mouseButton)
		if GetCursorInfo() == "item" then
			Drop(self.slot.name)
			return
		end
		local item = SlotItem(self)
		if not item then
			return
		end
		if IsModifiedClick() then
			HandleModifiedItemClick(item.link)
		elseif mouseButton == "RightButton" then
			store:ClearItem(store:Shown(), self.slot.name)
			Changed()
		end
	end)
	button:SetScript("OnEnter", ShowSlotTooltip)
	button:SetScript("OnLeave", GameTooltip_Hide)
	slotButtons[#slotButtons + 1] = button
	return button
end

local function UpdateSlot(button)
	local item = SlotItem(button)
	local palette = style.palette
	button.badge:SetText("")
	button.worn:Hide()
	button.quality:SetShown(false)
	if not item then
		button.icon:SetTexture(button.slot.texture)
		button.icon:SetDesaturated(true)
		button.icon:SetAlpha(0.35)
		return
	end
	-- The link draws the item also once it is gone; 134400 is the question mark.
	button.icon:SetTexture(select(5, C_Item.GetItemInfoInstant(item.link)) or 134400)
	local status = Plan.Status(item, button.slot.name, Items.Where)
	local missing = status == "missing"
	button.icon:SetDesaturated(missing)
	button.icon:SetAlpha(missing and 0.5 or 1)
	if missing then
		button.quality:SetColor(unpack(palette.danger))
		button.quality:SetShown(true)
	else
		local quality = C_Item.GetItemQualityByID(item.link)
		local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
		if color and quality > 1 then
			button.quality:SetColor(color.r, color.g, color.b, 0.9)
			button.quality:SetShown(true)
		end
	end
	if status == "bank" then
		button.badge:SetText(T("B", "B"))
		button.badge:SetTextColor(unpack(palette.warning))
	elseif status == "worn" then
		button.worn:SetColorTexture(unpack(palette.accent))
		button.worn:Show()
	end
end

-- Tabs ---------------------------------------------------------------------------

-- Frames recycled by index: pool:Get(index) creates them with `create`,
-- pool:HideFrom(n) hides the rest.
local function Pool(create)
	local pool = { frames = {} }
	function pool:Get(index)
		local made = self.frames[index]
		if not made then
			made = create(index)
			self.frames[index] = made
		end
		made:Show()
		return made
	end
	function pool:HideFrom(first)
		for index = first, #self.frames do
			self.frames[index]:Hide()
		end
	end
	return pool
end
local function CreateTab()
	local tab = CreateFrame("Button", nil, frame)
	tab:SetHeight(TAB_HEIGHT)
	tab.fill = tab:CreateTexture(nil, "BACKGROUND")
	tab.fill:SetAllPoints()
	tab.text = ns.CreateFontString(tab, 11, "CENTER")
	tab.text:SetPoint("CENTER", 0, 0)
	tab.dot = tab:CreateTexture(nil, "OVERLAY")
	tab.dot:SetSize(4, 4)
	tab.dot:SetPoint("RIGHT", tab.text, "LEFT", -3, 0)
	tab:SetHighlightTexture(style.texture)
	tab:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
	tab:SetScript("OnClick", function(self)
		store:Show(self.index)
		Changed()
	end)
	tab:SetScript("OnReceiveDrag", function(self)
		if self.index then
			store:Show(self.index)
			Drop(nil)
		end
	end)
	return tab
end

local tabs = Pool(CreateTab)

-- Lays the tabs out in rows; returns the height they take.
local function LayoutTabs(width)
	local palette = style.palette
	local list = {}
	for index, set in ipairs(store:Sets()) do
		local tab = tabs:Get(index)
		tab.index = index
		tab.text:SetText(set.name)
		local selected = index == store:Shown()
		tab.text:SetTextColor(unpack(selected and palette.textStrong or palette.textMuted))
		tab.fill:SetColorTexture(unpack(selected and palette.pill or { 0, 0, 0, 0 }))
		tab.dot:SetColorTexture(unpack(palette.accent))
		tab.dot:SetShown(Plan.IsWorn(set.items, Items.Where))
		tab:SetWidth(math.ceil(tab.text:GetStringWidth()) + 20)
		list[#list + 1] = tab
	end
	tabs:HideFrom(#store:Sets() + 1)
	list[#list + 1] = addTab

	local x, y = PAD, PAD
	for _, tab in ipairs(list) do
		local tabWidth = tab:GetWidth()
		if x > PAD and x + tabWidth > width - PAD then
			x = PAD
			y = y + TAB_HEIGHT + GAP
		end
		tab:ClearAllPoints()
		tab:SetPoint("TOPLEFT", x, -y)
		x = x + tabWidth + GAP
	end
	return y + TAB_HEIGHT - PAD
end

-- Middle column --------------------------------------------------------------------

local function StatusLine(set)
	local counts = { worn = 0, body = 0, bags = 0, bank = 0, missing = 0 }
	local total = 0
	for name, item in pairs(set.items) do
		local status = Plan.Status(item, name, Items.Where)
		counts[status] = counts[status] + 1
		total = total + 1
	end
	local lines = { T("%d items", "%d Gegenstände"):format(total) }
	if total > 0 and counts.worn == total then
		lines[#lines + 1] = ns.Hex(style.palette.accent) .. T("worn", "angelegt") .. "|r"
	end
	if counts.bank > 0 then
		lines[#lines + 1] = ns.Hex(style.palette.warning)
			.. T("%d in the bank", "%d in der Bank"):format(counts.bank)
			.. "|r"
	end
	if counts.missing > 0 then
		lines[#lines + 1] = ns.Hex(style.palette.danger) .. T("%d missing", "%d fehlen"):format(counts.missing) .. "|r"
	end
	return table.concat(lines, "\n")
end

local function CreateMiddle()
	local middle = CreateFrame("Frame", nil, frame)
	frame.middle = middle
	middle.name = ns.CreateFontString(middle, 14, "CENTER")
	middle.name:SetPoint("TOPLEFT")
	middle.name:SetPoint("TOPRIGHT")
	middle.name:SetTextColor(unpack(style.palette.textStrong))
	middle.status = ns.CreateFontString(middle, 11, "CENTER")
	middle.status:SetPoint("TOPLEFT", middle.name, "BOTTOMLEFT", 0, -6)
	middle.status:SetPoint("TOPRIGHT", middle.name, "BOTTOMRIGHT", 0, -6)
	middle.status:SetWordWrap(true)
	middle.status:SetSpacing(2)
	middle.status:SetTextColor(unpack(style.palette.textMuted))

	local function Button(text, onClick)
		local button = CreateFrame("Button", nil, middle, "UIPanelButtonTemplate")
		button:SetSize(config.middleWidth, 22)
		button:SetText(text)
		button:SetScript("OnClick", function()
			local index = store:Shown()
			if store:Get(index) then
				onClick(index)
			end
		end)
		return button
	end
	middle.buttons = {
		Button(T("Put on", "Anlegen"), Equip.PutOn),
		Button(T("Save worn gear", "Ausrüstung übernehmen"), function(index)
			Items.Scan()
			store:ReplaceItems(index, Items.Worn())
			Changed()
		end),
		Button(T("Rename", "Umbenennen"), RenameSet),
		Button(T("Delete", "Löschen"), DeleteSet),
	}
	middle.bankButtons = {
		Button(T("Fetch from bank", "Aus der Bank holen"), Equip.Fetch),
		Button(T("Store other sets", "Andere Sets einlagern"), Equip.StoreOthers),
	}
	local previous
	for _, button in ipairs(middle.buttons) do
		if previous then
			button:SetPoint("TOP", previous, "BOTTOM", 0, -GAP)
		end
		previous = button
	end
	middle.bankButtons[1]:SetPoint("TOP", previous, "BOTTOM", 0, -3 * GAP)
	middle.bankButtons[2]:SetPoint("TOP", middle.bankButtons[1], "BOTTOM", 0, -GAP)
end

local function UpdateMiddle(top)
	local middle = frame.middle
	local set = store:Get(store:Shown())
	if set then
		middle.name:SetText(set.name)
		middle.status:SetText(StatusLine(set))
	else
		middle.name:SetText(T("No sets yet", "Noch keine Sets"))
		middle.status:SetText(T("+ saves what you wear as a set.", "+ speichert deine Ausrüstung als Set."))
	end
	for _, button in ipairs(middle.buttons) do
		button:SetShown(set ~= nil)
	end
	for _, button in ipairs(middle.bankButtons) do
		button:SetShown(set ~= nil and Items.BankOpen())
	end
	-- The buttons hang below the status text, which grows with its lines.
	middle.buttons[1]:ClearAllPoints()
	middle.buttons[1]:SetPoint("TOP", middle.status, "BOTTOM", 0, -10)
	middle:ClearAllPoints()
	local size = config.slotSize
	middle:SetPoint("TOPLEFT", PAD + size + 2 * GAP, -top)
	middle:SetSize(config.middleWidth, 8 * (size + GAP))
end

-- Panel ------------------------------------------------------------------------------

local function Width()
	return 2 * PAD + 2 * config.slotSize + 4 * GAP + config.middleWidth
end

local function LayoutSlots(top)
	local size = config.slotSize
	local width = Width()
	for _, button in ipairs(slotButtons) do
		button:Hide()
	end
	local index = 0
	local function Place(button, x, y)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", x, -y)
		UpdateSlot(button)
		button:Show()
	end
	for row = 1, #slots.left do
		index = index + 1
		Place(slotButtons[index], PAD, top + (row - 1) * (size + GAP))
	end
	for row = 1, #slots.right do
		index = index + 1
		Place(slotButtons[index], width - PAD - size, top + (row - 1) * (size + GAP))
	end
	local rows = math.max(#slots.left, #slots.right)
	local bottomTop = top + rows * (size + GAP) + GAP
	local count = #slots.bottom
	local x = (width - (count * size + (count - 1) * GAP)) / 2
	for _ = 1, count do
		index = index + 1
		Place(slotButtons[index], x, bottomTop)
		x = x + size + GAP
	end
	return bottomTop + size
end

-- Where the panel sits: beside the bank while it is open, beside the bags
-- otherwise; nil when neither is shown.
local function Anchor()
	if Items.BankOpen() and BankFrame and BankFrame:IsShown() then
		return "TOPLEFT", BankFrame, "TOPRIGHT", 6, 0
	end
	for _, bags in ipairs({ ContainerFrameCombinedBags, ContainerFrame1 }) do
		if bags and bags:IsShown() then
			return "TOPRIGHT", bags, "TOPLEFT", -6, 0
		end
	end
	return nil
end

function Panel.Refresh()
	if not frame then
		return
	end
	local point, relativeTo, relativePoint, x, y = Anchor()
	if not point then
		frame:Hide()
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint(point, relativeTo, relativePoint, x, y)
	local width = Width()
	frame:SetWidth(width)
	local top = PAD + LayoutTabs(width) + 2 * GAP
	UpdateMiddle(top)
	local bottom = LayoutSlots(top)
	frame:SetHeight(bottom + PAD)
	frame:Show()
end

function Panel.Install(theStore, theSlots)
	store, slots = theStore, theSlots
	frame = CreateFrame("Frame", "StevioUI_Wardrobe", UIParent)
	frame:SetFrameStrata("MEDIUM")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:SetClampedToScreen(true)
	ns.CreatePanel(frame, { color = ns.PanelColor() })
	-- Dropped next to the slots: the item goes where it fits.
	frame:SetScript("OnReceiveDrag", function()
		Drop(nil)
	end)
	frame:SetScript("OnMouseUp", function()
		if GetCursorInfo() == "item" then
			Drop(nil)
		end
	end)
	frame:Hide()

	for _, column in ipairs({ "left", "right", "bottom" }) do
		for _, slot in ipairs(slots[column]) do
			CreateSlot(slot)
		end
	end
	CreateMiddle()

	addTab = CreateTab()
	addTab.text:SetText("+")
	addTab.text:SetTextColor(unpack(style.palette.textMuted))
	addTab.dot:Hide()
	addTab:SetWidth(TAB_HEIGHT + 4)
	addTab:SetScript("OnClick", NewSet)
	addTab:SetScript("OnReceiveDrag", nil)

	local function Follow(blizzardFrame)
		if blizzardFrame then
			blizzardFrame:HookScript("OnShow", Changed)
			blizzardFrame:HookScript("OnHide", Panel.Refresh)
		end
	end
	Follow(ContainerFrameCombinedBags)
	Follow(ContainerFrame1)
	Follow(BankFrame)
end
