local ns = StevioUI

local Layout = ns.RegisterModule("layout", {})

-- Edit Mode has no grow direction: a frame grows from whatever anchor point
-- Edit Mode saved, which depends on how it was dropped or snapped (#122).
-- So the places come from code: a character layout, rebuilt from the config
-- and the measured sizes (Plan.lua) at every login and whenever those sizes
-- change, and saved as the active layout, which Blizzard applies at the next
-- reload (applying it from here taints the Cooldown Manager, #125; see
-- Reload.lua). The code always wins; the player's own layouts are never
-- changed, and turning this part off gives Edit Mode back to them. These writes are #117 exceptions the player chose
-- (tests/no_settings_writes_test.lua).

local Systems = ns.LayoutSystems
local Plan = ns.LayoutPlan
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

-- A frame's size in UIParent units (Edit Mode scales some frames).
local function Size(frame)
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return (frame:GetWidth() or 0) * scale, (frame:GetHeight() or 0) * scale
end

local function Shown(frame)
	if not (frame and frame:IsShown()) then
		return { shown = false, width = 0, height = 0 }
	end
	local width, height = Size(frame)
	return { shown = true, width = width, height = height }
end

-- Bars 2 to 8, in the order GetActionBarToggles reports them.
local MULTI_BARS = {
	"MultiBarBottomLeft",
	"MultiBarBottomRight",
	"MultiBarRight",
	"MultiBarLeft",
	"MultiBar5",
	"MultiBar6",
	"MultiBar7",
}

-- What Plan.Build needs (see there), or nil while the Cooldown Manager's
-- Essential bar is shown but not laid out yet (its width is unknown then).
local function Measure()
	local essential = Shown(_G.EssentialCooldownViewer)
	if essential.shown and essential.width <= 1 then
		return nil
	end
	-- As switched on in the game's settings: with "only out of combat" a bar
	-- may be hidden right now.
	local toggles = GetActionBarToggles and { GetActionBarToggles() } or {}
	local bars = {}
	for index, name in ipairs(MULTI_BARS) do
		local toggle = toggles[index]
		if toggle == nil then
			toggle = _G[name] and _G[name]:IsShown()
		end
		bars[index + 1] = toggle and true or false
	end
	local playerWidth, playerHeight = Size(PlayerFrame)
	local targetWidth, targetHeight = Size(TargetFrame)
	return {
		screen = { width = UIParent:GetWidth(), height = UIParent:GetHeight() },
		essential = essential,
		utility = Shown(_G.UtilityCooldownViewer),
		buffIcons = Shown(_G.BuffIconCooldownViewer),
		swing = {
			Shown(_G.SwingTimerMainHandFrame).shown,
			Shown(_G.SwingTimerOffHandFrame).shown,
			Shown(_G.SwingTimerRangedFrame).shown,
		},
		bars = bars,
		stance = Shown(_G.StanceBar),
		pet = Shown(_G.PetActionBar),
		player = { width = playerWidth, height = playerHeight },
		target = { width = targetWidth, height = targetHeight },
	}
end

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
		ns.UpdateLayout()
	end, Layout)
end

-- Returns false when it couldn't measure yet (try again a little later).
local function Write()
	if not layoutsReady then
		return true
	end
	if EditModeManagerFrame:IsEditModeActive() then
		WriteAfterEditMode()
		return true
	end
	local measured = Measure()
	if not measured then
		return false
	end

	local saved = C_EditMode.GetLayouts()
	local presets = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
	local customLayouts = saved.layouts
	Backup(saved)

	local index, own = Systems.FindOwn(customLayouts, config.name)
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
			return true
		end
		index = Systems.NewCharacterIndex(customLayouts)
		table.insert(customLayouts, index, false)
	end

	local entries = Plan.Merge(config.systems, Plan.Build(measured, config))
	local built, missing = Systems.Build(presets[1], config.name, entries)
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
	if not changed and saved.activeLayout == activeIndex then
		return true
	end

	-- Only saved, never applied: applying a layout (C_EditMode.SetActiveLayout)
	-- runs Edit Mode's update of every frame from here, which leaves the
	-- Cooldown Manager bars tainted and failing in combat (#125). Blizzard
	-- applies the saved layout itself at the next reload.
	local allLayouts = presets
	tAppendAll(allLayouts, customLayouts)
	C_EditMode.SaveLayouts({ layouts = allLayouts, activeLayout = activeIndex }) -- allowed: tests/no_settings_writes_test.lua
	-- How Blizzard reports a new layout (MakeNewLayout), so the layouts
	-- other characters and specializations remember keep their place; not
	-- activated now, for the same reason.
	if not own then
		C_EditMode.OnLayoutAdded(activeIndex, false, false) -- allowed: tests/no_settings_writes_test.lua
	end
	ns.RequestLayoutReload(
		"layout",
		ns.T(
			"The stevio-ui Edit Mode layout changed. It applies after a reload.",
			"Das stevio-ui-Layout im Bearbeitungsmodus hat sich geändert. Es gilt nach dem Neuladen."
		)
	)
	return true
end

-- What the layout is measured from settles a moment after the event that
-- changed it (the Cooldown Manager rebuilds its bars on the next frame, a
-- talent group switch brings its spells just after), and such events come
-- in bunches. So a write waits until they have been quiet for a moment.
local SETTLE_SECONDS = 0.5
-- While the Cooldown Manager isn't laid out yet, how often to look again.
local RETRY_SECONDS, MAX_RETRIES = 2, 5
local timer
local retries = 0

local WriteSafe
local function WriteLater(seconds)
	if timer then
		timer:Cancel()
	end
	timer = C_Timer.NewTimer(seconds, function()
		timer = nil
		-- Out of combat: applying a layout moves protected frames (action bars).
		ns.RunAfterCombat(WriteSafe)
	end)
end

WriteSafe = function()
	local ok, done = ns.SafeCall(Write)
	if ok and not done and retries < MAX_RETRIES then
		retries = retries + 1
		WriteLater(RETRY_SECONDS)
	end
end

function ns.UpdateLayout()
	retries = 0
	WriteLater(SETTLE_SECONDS)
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
	local index = Systems.FindOwn(saved.layouts, config.name)
	local text
	if index and saved.activeLayout == presets + index and ns.LayoutReloadRequested("layout") then
		text = ns.T(
			"the %s layout is saved and applies after /reload",
			"das %s-Layout ist gespeichert und gilt nach /reload"
		)
	elseif index and saved.activeLayout == presets + index then
		text = ns.T("the %s layout is active", "das %s-Layout ist aktiv")
	else
		text = ns.T("the %s layout is not active", "das %s-Layout ist nicht aktiv")
	end
	ns.Print(text:format(config.name))
end

local function OnPlayerEvent(_, unit)
	if unit == "player" then
		ns.UpdateLayout()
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

	-- What the layout is measured from: the Cooldown Manager bars (tracked
	-- spells, profile, talent group, level), the swing timers (weapons), the
	-- stance and pet bar, the action bars switched on, the screen. A talent
	-- group switch also lets Edit Mode switch to the layout it remembers for
	-- the specialization, which may not be this one.
	EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", ns.UpdateLayout, Layout)
	ns.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", ns.UpdateLayout)
	ns.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", OnPlayerEvent)
	ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", ns.UpdateLayout)
	ns.RegisterEvent("UPDATE_SHAPESHIFT_FORMS", ns.UpdateLayout)
	ns.RegisterEvent("UNIT_PET", OnPlayerEvent)
	ns.RegisterEvent("UI_SCALE_CHANGED", ns.UpdateLayout)
	ns.RegisterEvent("DISPLAY_SIZE_CHANGED", ns.UpdateLayout)
	if MultiActionBar_Update then
		hooksecurefunc("MultiActionBar_Update", ns.UpdateLayout)
	end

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
