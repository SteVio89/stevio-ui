local _, ns = ...

-- /sui diag: a read-only snapshot of Blizzard's bottom action bars and their
-- Edit Mode state, written to StevioUIState.diag (the WTF SavedVariables file
-- after a /reload), because the player can't copy text out of the game. It
-- takes one snapshot at once, one shortly after Edit Mode next opens, and two
-- at the next login (as the world appears and 3 s later), when Edit Mode lays
-- the frames out for the first time. Nothing here changes a frame or a setting.

local FRAMES = {
	"MainActionBar",
	"MultiBarBottomLeft",
	"MultiBarBottomRight",
	"MultiBarRight",
	"MultiBarLeft",
	"MultiBar5",
	"MultiBar6",
	"MultiBar7",
	"StanceBar",
	"PetActionBar",
	"PossessActionBar",
	"OverrideActionBar",
	"BagsBar",
	"MicroMenuContainer",
	"MicroMenu",
	"MainStatusTrackingBarContainer",
	"SecondaryStatusTrackingBarContainer",
	"PlayerFrame",
	"TargetFrame",
	"PlayerCastingBarFrame",
	"ObjectiveTrackerFrame",
	"MinimapCluster",
	"QueueStatusButton",
	-- Frames the player's own layout hangs other systems off (#118): bar 1 on
	-- the main-hand swing timer, the player frame on the mirror timers.
	"SwingTimerMainHandFrame",
	"SwingTimerOffHandFrame",
	"SwingTimerRangedFrame",
	"MirrorTimerContainer",
	"PlayerBottomManagedFrameContainer",
	"UIParentBottomManagedFrameContainer",
	"UIParentRightManagedFrameContainer",
}

local ADDONS = { "Blizzard_SwingTimer", "Blizzard_MirrorTimer", "Blizzard_EditMode", "Blizzard_ActionBar" }

local function AddOns()
	local result = {}
	for _, name in ipairs(ADDONS) do
		local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
		result[name] = ok and loaded or ("error: " .. tostring(loaded))
	end
	return result
end

local function Name(region)
	if region == nil then
		return nil
	end
	if type(region) ~= "table" or not region.GetName then
		return tostring(region)
	end
	local ok, name = pcall(region.GetName, region)
	if ok and name then
		return name
	end
	local parent = region.GetParent and region:GetParent()
	return "<anon of " .. tostring(parent and Name(parent)) .. ">"
end

-- Plain values only: SavedVariables can't hold frames.
local function Plain(value, depth)
	local kind = type(value)
	if kind == "number" or kind == "string" or kind == "boolean" or kind == "nil" then
		return value
	end
	if kind == "table" then
		if value.GetObjectType then
			return "frame:" .. tostring(Name(value))
		end
		if depth <= 0 then
			return "<table>"
		end
		local copy = {}
		for key, inner in pairs(value) do
			if type(key) == "number" or type(key) == "string" then
				copy[key] = Plain(inner, depth - 1)
			end
		end
		return copy
	end
	return "<" .. kind .. ">"
end

local function Rect(region)
	local left, bottom, width, height = region:GetRect()
	if not left then
		return "no rect"
	end
	return ("%.1f %.1f %.1fx%.1f"):format(left, bottom, width, height)
end

local function Points(region)
	local points = {}
	for index = 1, region:GetNumPoints() do
		local point, relativeTo, relativePoint, x, y = region:GetPoint(index)
		points[index] = ("%s -> %s %s (%.1f, %.1f)"):format(
			point,
			tostring(Name(relativeTo)),
			relativePoint,
			x or 0,
			y or 0
		)
	end
	return points
end

local function Describe(frame)
	local info = {
		shown = frame:IsShown(),
		visible = frame:IsVisible(),
		rect = Rect(frame),
		points = Points(frame),
		parent = Name(frame:GetParent()),
		scale = frame:GetScale(),
		alpha = frame:GetAlpha(),
		protected = frame:IsProtected(),
		strata = frame:GetFrameStrata(),
		level = frame:GetFrameLevel(),
	}
	if frame.IsShownBase then
		info.shownBase = frame:IsShownBase()
	end
	if frame.system then
		info.system, info.systemIndex = frame.system, frame.systemIndex
		info.isSelected, info.isHighlighted, info.isLocked = frame.isSelected, frame.isHighlighted, frame.isLocked
		info.isManagedFrame, info.isBottomManagedFrame = frame.isManagedFrame, frame.isBottomManagedFrame
		info.snappedToFrame = Name(frame.snappedToFrame)
		info.attachedFrame = Name(frame.attachedFrame)
		info.defaultHideSelection = frame.defaultHideSelection
		if frame.IsInitialized then
			info.initialized = frame:IsInitialized()
		end
		if frame.IsInDefaultPosition then
			local ok, default = pcall(frame.IsInDefaultPosition, frame)
			info.inDefaultPosition = ok and default or ("error: " .. tostring(default))
		end
		info.systemInfo = Plain(frame.systemInfo, 4)
		if frame.Selection then
			info.selection = {
				shown = frame.Selection:IsShown(),
				visible = frame.Selection:IsVisible(),
				rect = Rect(frame.Selection),
				mouse = frame.Selection:IsMouseEnabled(),
			}
		end
	end
	if frame.numButtonsShowable or frame.shownButtonContainers then
		info.numButtonsShowable = frame.numButtonsShowable
		info.shownButtonContainers = frame.shownButtonContainers and #frame.shownButtonContainers
		info.numRows, info.isHorizontal = frame.numRows, frame.isHorizontal
	end
	return info
end

local function Buttons()
	local buttons = {}
	for index = 1, 12 do
		local button = _G["ActionButton" .. index]
		if button then
			buttons[index] = ("%s shown=%s visible=%s parent=%s %s"):format(
				Name(button),
				tostring(button:IsShown()),
				tostring(button:IsVisible()),
				tostring(Name(button:GetParent())),
				Rect(button)
			)
		end
	end
	return buttons
end

-- Every Lua error of the session, not only stevio-ui's (the error log keeps
-- only ours): a Blizzard error while laying out Edit Mode would stop the bars
-- after the failing one.
local function Errors()
	local errors = {}
	if not ScriptErrorsFrame or not ScriptErrorsFrame.errorData then
		return errors
	end
	for _, entry in ipairs(ScriptErrorsFrame.errorData) do
		if not (issecretvalue(entry.message) or issecretvalue(entry.stack)) then
			errors[#errors + 1] = {
				time = entry.time,
				count = entry.count,
				message = entry.message,
				stack = entry.stack,
			}
		end
	end
	return errors
end

-- The saved (server side) entry of the main bar in the active layout.
local function SavedMainBar()
	if not (C_EditMode and C_EditMode.GetLayouts) then
		return nil
	end
	local ok, layouts = pcall(C_EditMode.GetLayouts)
	if not ok or type(layouts) ~= "table" then
		return "error: " .. tostring(layouts)
	end
	local result = { activeLayout = layouts.activeLayout }
	-- activeLayout counts Blizzard's presets first; GetLayouts lists only the rest.
	local presets = Enum.EditModePresetLayoutsMeta and Enum.EditModePresetLayoutsMeta.NumValues or 2
	local active = layouts.layouts and layouts.layouts[(layouts.activeLayout or 0) - presets]
	local mainBar = Enum.EditModeActionBarSystemIndices and Enum.EditModeActionBarSystemIndices.MainBar or 1
	if active then
		result.layoutName = active.layoutName
		for _, system in ipairs(active.systems or {}) do
			if system.system == Enum.EditModeSystem.ActionBar and system.systemIndex == mainBar then
				result.mainBar = Plain(system, 4)
			end
		end
	end
	return result
end

local function Snapshot(label)
	local snapshot = {
		label = label,
		time = date("%Y-%m-%d %H:%M:%S"),
		inCombat = InCombatLockdown(),
		editMode = EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() or false,
		frames = {},
	}
	if EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo then
		local ok, layout = pcall(EditModeManagerFrame.GetActiveLayoutInfo, EditModeManagerFrame)
		snapshot.activeLayout = ok and layout and { name = layout.layoutName, type = layout.layoutType }
	end
	for _, name in ipairs(FRAMES) do
		local frame = _G[name]
		if frame then
			local ok, info = pcall(Describe, frame)
			snapshot.frames[name] = ok and info or ("error: " .. tostring(info))
		else
			snapshot.frames[name] = "missing"
		end
	end
	local endCaps = MainActionBar and MainActionBar.EndCaps
	if endCaps then
		for _, key in ipairs({ "LeftEndCap", "RightEndCap" }) do
			local ok, info = pcall(Describe, endCaps[key])
			snapshot.frames["EndCaps." .. key] = ok and info or ("error: " .. tostring(info))
		end
	end
	local ok, buttons = pcall(Buttons)
	snapshot.actionButtons = ok and buttons or tostring(buttons)
	local savedOk, saved = pcall(SavedMainBar)
	snapshot.savedMainBar = savedOk and saved or ("error: " .. tostring(saved))
	snapshot.errors = Errors()
	local addOnsOk, addOns = pcall(AddOns)
	snapshot.addOns = addOnsOk and addOns or tostring(addOns)
	if MainActionBar then
		snapshot.mainBarGridCache = Plain(MainActionBar.oldGridSettings, 2)
	end
	return snapshot
end

local waitingForEditMode = false

local function Record(label)
	StevioUIState.diag = StevioUIState.diag or {}
	local diag = StevioUIState.diag
	diag[#diag + 1] = Snapshot(label)
	while #diag > 6 do
		table.remove(diag, 1)
	end
end

ns.RegisterSlashCommand("diag", function(input)
	if input == "clear" then
		StevioUIState.diag = nil
		ns.Print(ns.T("diagnostics cleared", "Diagnose gelöscht"))
		return
	end
	Record("command")
	StevioUIState.diagAtLogin = true
	if EventRegistry and not waitingForEditMode then
		waitingForEditMode = true
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			C_Timer.After(1, function()
				Record("edit mode")
				ns.Print(
					ns.T(
						"Edit Mode snapshot taken – now /reload twice",
						"Edit-Mode-Aufnahme gespeichert – jetzt zweimal /reload"
					)
				)
			end)
		end, StevioUIState)
	end
	ns.Print(
		ns.T(
			"snapshot taken – open Edit Mode once, then /reload twice",
			"Aufnahme gespeichert – einmal den Edit Mode öffnen, dann zweimal /reload"
		)
	)
end)

-- Armed by /sui diag: the next login records the first layout pass. The first
-- /reload saves these snapshots, the second writes them to the file.
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
	if not (StevioUIState and StevioUIState.diagAtLogin) then
		return
	end
	StevioUIState.diagAtLogin = nil
	Record("login")
	C_Timer.After(3, function()
		Record("login + 3s")
	end)
end)
