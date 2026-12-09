local _, ns = ...

-- Switches between the action sets named in config.sets (e.g. levelling and
-- healing), out of combat only. Leaving a set saves what its slots hold at
-- that moment, entering one puts its actions back into the same slots, so
-- every bar and page changes and every keybinding stays where it was; pages
-- 11-12, which the game fills for vehicles, possess and override bars, stay
-- as they are (Sets.IsSetSlot). The bars
-- in config.sharedBars (emotes, consumables) keep their actions in every set.
-- Stored per character in StevioUIActionSets:
--   { current = name, sets = { [name] = { [slot] = entry } }, missing = { [slot] = entry } }
-- Sets are kept by name, so removing or reordering names in config.sets
-- leaves every set with its own actions; a renamed set starts anew and the
-- old name's actions come back when the name is added again (Sets.Load).
-- `missing` holds what the active set could not place (e.g. a talent spell
-- not known right now); it is kept for that set instead of being lost on the next switch.

local Sets = ns.ActionSets
local config = ns.config.actionBars
local style = ns.config.style
local T = ns.T

local state
local button

local RANDOM_FAVORITE_MOUNT = 268435455

local function ReadSlot(slot)
	if not HasAction(slot) then
		return nil
	end
	local actionType, id, subType = GetActionInfo(slot)
	if not actionType or id == nil then
		return nil
	end
	local entry = { type = actionType, id = id, subType = subType }
	if actionType == "macro" then
		entry.name = GetActionText(slot)
	end
	return entry
end

-- What the slots of a set hold now; pages 11-12 are the game's (Sets.IsSetSlot).
local function Snapshot()
	local slots = {}
	for slot = 1, Sets.MAX_SLOT do
		if Sets.IsSetSlot(slot) then
			slots[slot] = ReadSlot(slot)
		end
	end
	return slots
end

local function FindFlyout(flyoutID)
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
			local item = C_SpellBook.GetSpellBookItemInfo(index, bank)
			if item and item.itemType == Enum.SpellBookItemType.Flyout and item.actionID == flyoutID then
				return index, bank
			end
		end
	end
	return nil
end

-- Puts an action on the cursor; the caller checks GetCursorInfo() for success.
local pickup = {
	spell = function(entry)
		C_Spell.PickupSpell(entry.id)
		-- A slot can report a talent's replacement spell, which is not in the
		-- spellbook itself; the spell it replaces is, and shows the replacement.
		local base = not GetCursorInfo() and C_Spell.GetBaseSpell(entry.id)
		if base and base ~= entry.id then
			C_Spell.PickupSpell(base)
		end
	end,
	item = function(entry)
		C_Item.PickupItem(entry.id)
	end,
	-- By name: indices shift when macros are added or removed. Only entries
	-- saved without a name fall back to the index. A deleted (or renamed)
	-- macro picks up nothing and is reported as missing.
	macro = function(entry)
		if entry.name and entry.name ~= "" then
			local index = GetMacroIndexByName(entry.name)
			if index and index > 0 then
				PickupMacro(index)
			end
		else
			PickupMacro(entry.id)
		end
	end,
	equipmentset = function(entry)
		local id = entry.id
		if type(id) == "string" then
			id = C_EquipmentSet.GetEquipmentSetID(id)
		end
		C_EquipmentSet.PickupEquipmentSet(id)
	end,
	summonpet = function(entry)
		C_PetJournal.PickupPet(entry.id)
	end,
	summonmount = function(entry)
		if entry.id == RANDOM_FAVORITE_MOUNT then
			C_MountJournal.Pickup(0)
		else
			local _, spellID = C_MountJournal.GetMountInfoByID(entry.id)
			C_Spell.PickupSpell(spellID)
		end
	end,
	flyout = function(entry)
		local index, bank = FindFlyout(entry.id)
		if index then
			C_SpellBook.PickupSpellBookItem(index, bank)
		end
	end,
}

-- Makes every slot hold what `wanted` says, except the slots of the bars
-- shared by all sets; returns what could not be placed.
local function Apply(wanted)
	local missing = {}
	for _, change in ipairs(Sets.Changes(Snapshot(), wanted, Sets.BarSlots(config.sharedBars))) do
		ClearCursor()
		local placed = false
		local action = change.action
		if action then
			local fn = pickup[action.type]
			if fn then
				pcall(fn, action)
			end
			if GetCursorInfo() then
				PlaceAction(change.slot)
				placed = true
			end
		end
		ClearCursor()
		if not placed and HasAction(change.slot) then
			PickupAction(change.slot)
			ClearCursor()
		end
		if action and not placed then
			missing[change.slot] = action
		end
	end
	return missing
end

-- The active set as it stands now, plus what it could not place and still lacks.
local function SaveCurrent()
	if state.current then
		Sets.Save(state, Snapshot())
	end
end

local function CurrentName()
	return state.current or "?"
end

-- Position of the active set in config.sets, nil if it is no longer listed.
local function CurrentIndex()
	return Sets.IndexOf(config.sets, state.current)
end

-- A readable name for a stored action, e.g. "Flash Heal" or "Macro: Mount".
local function ActionName(entry)
	local name
	if entry.type == "spell" then
		name = C_Spell.GetSpellName(entry.id)
	elseif entry.type == "item" then
		name = C_Item.GetItemNameByID(entry.id)
	elseif entry.type == "macro" then
		return T("Macro: ", "Makro: ") .. (entry.name or tostring(entry.id))
	elseif entry.type == "summonmount" and entry.id ~= RANDOM_FAVORITE_MOUNT then
		name = C_MountJournal.GetMountInfoByID(entry.id)
	end
	return name or ("%s %s"):format(entry.type, tostring(entry.id))
end

-- Lists what the active set could not place. `always` also reports an empty list.
local function ReportMissing(always)
	local slots = {}
	for slot in pairs(state.missing) do
		slots[#slots + 1] = slot
	end
	if #slots == 0 then
		if always then
			ns.Print(
				T("Action set %s has no unplaced actions.", "Aktionsleisten-Set %s hat keine fehlenden Aktionen."):format(
					CurrentName()
				)
			)
		end
		return
	end
	table.sort(slots)
	ns.Print(
		T(
			"Action set %s: %d actions could not be placed because your character does not know them right now (other talents or spec, deleted macro, item gone). They stay in the set and come back once known:",
			"Aktionsleisten-Set %s: %d Aktionen konnten nicht platziert werden, weil dein Charakter sie gerade nicht kennt (andere Talente oder Spezialisierung, gelöschtes Makro, Gegenstand weg). Sie bleiben im Set und kehren zurück, sobald sie bekannt sind:"
		):format(CurrentName(), #slots)
	)
	for _, slot in ipairs(slots) do
		ns.PrintLine(("  %s %d: %s"):format(T("slot", "Platz"), slot, ActionName(state.missing[slot])))
	end
	ns.PrintLine(
		T(
			"  /sui bars forget removes them from the set; putting something else in their slot does too.",
			"  /sui bars forget entfernt sie aus dem Set; etwas anderes in ihren Platz zu legen ebenfalls."
		)
	)
end

local DOT_SIZE, DOT_GAP = 4, 3

local function UpdateButton()
	if not button then
		return
	end
	button:SetShown(#config.sets > 1)
	button.text:SetText(CurrentName():upper())
	button:SetAlpha(InCombatLockdown() and 0.4 or 1)

	-- One dot per set, the active one in the accent.
	local palette = style.palette
	local count = #config.sets
	local current = CurrentIndex()
	local dots = button.dots
	for index = 1, math.max(count, #dots) do
		local dot = dots[index]
		if not dot then
			dot = button:CreateTexture(nil, "ARTWORK")
			dot:SetSize(DOT_SIZE, DOT_SIZE)
			dots[index] = dot
		end
		dot:SetShown(index <= count)
		dot:ClearAllPoints()
		dot:SetPoint("TOP", button, "CENTER", (index - (count + 1) / 2) * (DOT_SIZE + DOT_GAP), -4)
		if index == current then
			dot:SetColorTexture(unpack(palette.accent))
		else
			dot:SetColorTexture(1, 1, 1, 0.2)
		end
	end
end

local function SwitchTo(name)
	if InCombatLockdown() then
		ns.Print(
			T(
				"Action sets can only be switched out of combat.",
				"Aktionsleisten-Sets lassen sich nur außerhalb des Kampfes wechseln."
			)
		)
		return
	end
	if GetCursorInfo() then
		ns.Print(T("Put down what is on the cursor first.", "Lege zuerst ab, was am Mauszeiger hängt."))
		return
	end
	if name == state.current then
		return
	end

	SaveCurrent()
	local previous = state.current
	state.current = name
	local wanted = state.sets[name]
	if not wanted then
		-- A set used for the first time starts as a copy of the bars as they are.
		state.sets[name] = CopyTable(previous and state.sets[previous] or Snapshot())
		ns.Print(
			T(
				"Action set %s is new and starts as a copy of your bars; changes to it are kept.",
				"Aktionsleisten-Set %s ist neu und beginnt als Kopie deiner Leisten; Änderungen bleiben erhalten."
			):format(CurrentName())
		)
	else
		state.missing = Apply(wanted)
		ReportMissing(false)
	end
	UpdateButton()
end

function ns.NextActionSet()
	if state and #config.sets > 1 then
		SwitchTo(config.sets[Sets.Next(CurrentIndex(), #config.sets)])
	end
end

local function PreviousActionSet()
	if state and #config.sets > 1 then
		SwitchTo(config.sets[Sets.Previous(CurrentIndex(), #config.sets)])
	end
end

local function ShowTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:AddLine(T("Action sets", "Aktionsleisten-Sets"))
	for _, name in ipairs(config.sets) do
		local color = name == state.current and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR
		GameTooltip:AddLine(name, color.r, color.g, color.b)
	end
	GameTooltip:AddLine(
		T(
			"Click: next, right click: previous. Out of combat only.",
			"Klick: nächstes, Rechtsklick: vorheriges. Nur außerhalb des Kampfes."
		),
		0.6,
		0.6,
		0.6,
		true
	)
	GameTooltip:Show()
end

local function CreateButton()
	local b = CreateFrame("Button", "StevioUI_ActionSetButton", UIParent)
	b:SetSize(config.setButtonWidth, config.setButtonHeight)
	ns.SetPoint(b, ns.LayoutPosition("actionSets"))
	ns.CreatePanel(b)
	-- The name above the middle, the set dots below it (UpdateButton).
	b.text = ns.CreateFontString(b, 10, "CENTER")
	b.text:SetTextColor(unpack(style.palette.text))
	b.text:SetPoint("BOTTOMLEFT", b, "LEFT", 2, 0)
	b.text:SetPoint("BOTTOMRIGHT", b, "RIGHT", -2, 0)
	b.dots = {}
	b:SetHighlightTexture(style.texture)
	b:GetHighlightTexture():SetVertexColor(1, 1, 1, config.highlightAlpha)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			PreviousActionSet()
		else
			ns.NextActionSet()
		end
		if GameTooltip:IsOwned(self) then
			ShowTooltip(self)
		end
	end)
	b:SetScript("OnEnter", ShowTooltip)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

local function ListSets()
	for index, name in ipairs(config.sets) do
		ns.PrintLine(("%s %d  %s"):format(name == state.current and ">" or " ", index, name))
	end
end

function ns.CreateActionSetSwitcher()
	StevioUIActionSets = StevioUIActionSets or {}
	state = StevioUIActionSets
	local lost = Sets.Load(state, config.sets)
	if lost then
		ns.Notify(
			T(
				"Action set %s is no longer in the list of sets, but your bars still hold it. Switching to another set keeps it saved under this name; add the name to the list again to get it back.",
				"Aktionsleisten-Set %s steht nicht mehr in der Liste der Sets, deine Leisten enthalten es aber noch. Beim Wechsel zu einem anderen Set bleibt es unter diesem Namen gespeichert; trage den Namen wieder in die Liste ein, um es zurückzubekommen."
			):format(lost)
		)
	end

	button = CreateButton()
	UpdateButton()
	ns.RegisterEvent("PLAYER_REGEN_DISABLED", UpdateButton)
	ns.RegisterEvent("PLAYER_REGEN_ENABLED", UpdateButton)
end

-- Runs only while the module is on, so after CreateActionSetSwitcher.
ns.RegisterModuleCommand("bars", "actionBars", function(input)
	local keyword = input:lower()
	if keyword == "" then
		ListSets()
		return
	end
	if keyword == "next" then
		ns.NextActionSet()
		return
	end
	if keyword == "missing" then
		ReportMissing(true)
		return
	end
	if keyword == "forget" then
		local count = CountTable(state.missing)
		state.missing = {}
		ns.Print(
			T(
				"Removed %d unplaced actions from action set %s.",
				"%d fehlende Aktionen aus Aktionsleisten-Set %s entfernt."
			):format(count, CurrentName())
		)
		return
	end
	local index = Sets.Find(config.sets, input)
	if index then
		SwitchTo(config.sets[index])
	else
		ns.Print(T("Unknown action set: ", "Unbekanntes Aktionsleisten-Set: ") .. input)
		ListSets()
	end
end)
