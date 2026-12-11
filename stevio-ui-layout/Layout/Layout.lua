local ns = StevioUI

local Layout = ns.RegisterModule("layout", {})

-- Edit Mode has no grow direction: a frame grows from whatever anchor point
-- Edit Mode saved, which depends on how it was dropped or snapped (#122).
-- So the places come from code: a character layout "stevio-ui", rebuilt
-- from the config at every login and after a talent-group switch, and made
-- the active layout. The code always wins; the player's own layouts are
-- never changed, and turning this part off gives Edit Mode back to them.
-- These writes are #117 exceptions the player chose (tests/no_settings_writes_test.lua).

local NAME = "stevio-ui"

local Systems = ns.LayoutSystems
local config

local layoutsReady = false
-- Once per session: every later write would say the same.
local noticeShown = {}

local function NotifyOnce(key, text)
	if not noticeShown[key] then
		noticeShown[key] = true
		ns.Notify(text)
	end
end

local function CharacterKey()
	return ("%s-%s"):format(UnitNameUnmodified("player"), GetRealmName())
end

-- The player's layouts as they were before this part first wrote one on
-- this character, as export strings Edit Mode's import takes.
local function Backup(saved)
	StevioUILayoutBackup = StevioUILayoutBackup or {}
	local key = CharacterKey()
	if StevioUILayoutBackup[key] then
		return
	end
	local backup = { time = date("%Y-%m-%d %H:%M:%S"), activeLayout = saved.activeLayout, layouts = {} }
	for _, layoutInfo in ipairs(saved.layouts) do
		backup.layouts[#backup.layouts + 1] = {
			name = layoutInfo.layoutName,
			layoutType = layoutInfo.layoutType,
			export = C_EditMode.ConvertLayoutInfoToString(layoutInfo),
		}
	end
	StevioUILayoutBackup[key] = backup
end

local Write

-- Edit Mode open: writing would fight the player's unsaved changes there.
-- Waits for it to close instead.
local waitingForExit = false
local function WriteAfterEditMode()
	if waitingForExit then
		return
	end
	waitingForExit = true
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		EventRegistry:UnregisterCallback("EditMode.Exit", Layout)
		waitingForExit = false
		ns.RunAfterCombat(Write)
	end, Layout)
end

Write = function()
	if not layoutsReady or #config.systems == 0 then
		return
	end
	if EditModeManagerFrame:IsEditModeActive() then
		WriteAfterEditMode()
		return
	end

	local saved = C_EditMode.GetLayouts()
	local presets = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
	local customLayouts = saved.layouts
	Backup(saved)

	local index, own = Systems.FindOwn(customLayouts, NAME)
	if not own then
		local max = Constants.EditModeConsts.EditModeMaxLayoutsPerType
		if Systems.Count(customLayouts, Enum.EditModeLayoutType.Character) >= max then
			NotifyOnce(
				"room",
				ns.T(
					"Edit Mode already has %d character layouts; delete one so the stevio-ui layout can be added.",
					"Der Bearbeitungsmodus hat schon %d Charakter-Layouts; lösche eins, damit das stevio-ui-Layout angelegt werden kann."
				):format(max)
			)
			return
		end
		index = Systems.NewCharacterIndex(customLayouts)
		table.insert(customLayouts, index, false)
	end

	local built, missing = Systems.Build(presets[1], NAME, config.systems)
	if #missing > 0 then
		NotifyOnce(
			"missing",
			ns.T(
				"%d places in the layout config name an Edit Mode element this client doesn't have.",
				"%d Plätze in der Layout-Konfiguration nennen ein Edit-Mode-Element, das dieser Client nicht hat."
			):format(#missing)
		)
	end
	local changed = not own or not Systems.Same(own, built)
	customLayouts[index] = built

	-- Blizzard counts its presets first, then the saved layouts.
	local activeIndex = #presets + index
	local wasActive = saved.activeLayout == activeIndex
	if not changed and wasActive then
		return
	end

	if changed then
		local allLayouts = presets
		tAppendAll(allLayouts, customLayouts)
		C_EditMode.SaveLayouts({ layouts = allLayouts, activeLayout = activeIndex }) -- allowed: tests/no_settings_writes_test.lua
		-- How Blizzard reports a new layout (MakeNewLayout), so the layouts
		-- other characters and specializations remember keep their place.
		if not own then
			C_EditMode.OnLayoutAdded(activeIndex, true, false) -- allowed: tests/no_settings_writes_test.lua
		end
	end
	-- Blizzard re-reads a layout only when the active one changes, so an
	-- already active one is left for a moment to make the new places apply.
	if wasActive then
		C_EditMode.SetActiveLayout(1) -- allowed: tests/no_settings_writes_test.lua
	end
	C_EditMode.SetActiveLayout(activeIndex) -- allowed: tests/no_settings_writes_test.lua
end

local function WriteSafe()
	ns.SafeCall(Write)
end

-- Out of combat: applying a layout moves protected frames (action bars).
function ns.UpdateLayout()
	ns.RunAfterCombat(WriteSafe)
end

-- Blizzard reads the layouts only from EDIT_MODE_LAYOUTS_UPDATED. Entering
-- the world counts as ready only once Edit Mode has them (the event may have
-- fired before this part loaded): before that the list could miss the
-- player's own layouts, and saving it would drop them.
local function OnLayoutsReady(event)
	if event == "PLAYER_ENTERING_WORLD" and not EditModeManagerFrame:IsInitialized() then
		return
	end
	ns.UnregisterEvent("EDIT_MODE_LAYOUTS_UPDATED", OnLayoutsReady)
	ns.UnregisterEvent("PLAYER_ENTERING_WORLD", OnLayoutsReady)
	layoutsReady = true
	ns.UpdateLayout()
end

local function Status()
	local saved = C_EditMode.GetLayouts()
	local presets = #EditModePresetLayoutManager:GetCopyOfPresetLayouts()
	local index = Systems.FindOwn(saved.layouts, NAME)
	local active = index and saved.activeLayout == presets + index
	if #config.systems == 0 then
		ns.Print(
			ns.T(
				"no places configured yet: /sui layout dump, then send the SavedVariables file stevio-ui-layout.lua",
				"noch keine Plätze konfiguriert: /sui layout dump, dann die SavedVariables-Datei stevio-ui-layout.lua schicken"
			)
		)
	elseif active then
		ns.Print(ns.T("the stevio-ui layout is active", "das stevio-ui-Layout ist aktiv"))
	else
		ns.Print(ns.T("the stevio-ui layout is not active", "das stevio-ui-Layout ist nicht aktiv"))
	end
end

function Layout:OnEnable()
	config = ns.config.layout
	ns.RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", OnLayoutsReady)
	ns.RegisterEvent("PLAYER_ENTERING_WORLD", OnLayoutsReady)
	-- Modules enable after PLAYER_LOGIN (later still after a /reload in
	-- combat), when Edit Mode may already have its layouts.
	if EditModeManagerFrame:IsInitialized() then
		OnLayoutsReady("PLAYER_ENTERING_WORLD")
	end
	-- Recomputed for the other group (its Cooldown Manager profile); and Edit
	-- Mode switches to the layout it remembers per specialization, which may
	-- not be ours.
	ns.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", ns.UpdateLayout)
	ns.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", function(_, unit)
		if unit == "player" then
			ns.UpdateLayout()
		end
	end)

	ns.RegisterModuleCommand("layout", "layout", function(input)
		if input == "dump" then
			local key = ns.LayoutDump()
			ns.Print(
				ns.T(
					"layout saved as %s – /reload, then send WTF/Account/<account>/SavedVariables/stevio-ui-layout.lua",
					"Layout als %s gespeichert – /reload, dann WTF/Account/<Account>/SavedVariables/stevio-ui-layout.lua schicken"
				):format(key)
			)
		else
			Status()
		end
	end)
end
