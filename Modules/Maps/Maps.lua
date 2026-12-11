local _, ns = ...

local Maps = ns.RegisterModule("maps", {})

-- The map key switches between three states, kept across sessions:
-- "minimap" (Blizzard's minimap cluster where Edit Mode puts it), "zone"
-- (Blizzard's zone map, ZoneMap.lua) and "none". The mark toolbar sits on
-- the shown map and hides with "none". Shift-M (Blizzard's zone map key)
-- switches to the zone map and back to the minimap.
local STATES = { "minimap", "zone", "none" }

-- The state after `state` (skipping the zone map when there is none).
function Maps.Next(state, hasZone)
	local nextState = state == "minimap" and "zone" or state == "zone" and "none" or "minimap"
	if nextState == "zone" and not hasZone then
		return "none"
	end
	return nextState
end

local BUTTON_NAME = "StevioUI_MapToggle"

-- The mark toolbar holds secure buttons, so addon code can't hide it in
-- combat, and at alpha 0 its buttons would still take clicks. The map key
-- therefore clicks a secure button whose snippet moves to the next state and
-- hides or shows the toolbar, in combat too; the rest follows in its OnClick.
local SNIPPET = [=[
	local state = self:GetAttribute("mapState")
	local hasZone = self:GetAttribute("hasZone")
	local nextState = "minimap"
	if state == "minimap" then
		nextState = hasZone and "zone" or "none"
	elseif state == "zone" then
		nextState = "none"
	end
	self:SetAttribute("mapState", nextState)
	local bar = self:GetFrameRef("markBar")
	if bar then
		if nextState == "none" then
			bar:Hide()
		else
			bar:Show()
		end
	end
]=]

local state = "minimap"
local minimap, marks, zoneMap, markBar, button

-- MinimapCluster is an Edit Mode system: hiding it from addon code would make
-- Edit Mode break the snaps of every frame the player snapped to it (and
-- write that into the active layout). So it only fades out, and its parts
-- stop taking the mouse until it comes back. Nothing of it is protected, so
-- this works in combat too.
-- The engine draws the player arrow on the map whatever the alpha, so the map
-- itself (Minimap, inside the cluster, not an Edit Mode system) is hidden as
-- well, as Blizzard's ToggleMinimap does; the cluster keeps its place. It is
-- only shown again if we hid it (a game rule may keep it hidden).
local REMUTE_INTERVAL = 1

local function CreateMinimapHider()
	local muted = {}
	local ticker
	local mapHidden = false
	local function CanChange(frame)
		return frame and not (frame:IsProtected() and InCombatLockdown())
	end
	local function HideMap()
		if not mapHidden and CanChange(Minimap) and Minimap:IsShown() then
			Minimap:Hide()
			mapHidden = true
		end
	end
	local function ShowMap()
		if mapHidden and CanChange(Minimap) then
			Minimap:Show()
			mapHidden = false
		end
	end
	local function Mute(frame)
		if muted[frame] or (frame:IsProtected() and InCombatLockdown()) then
			return
		end
		local mouse, wheel = frame:IsMouseEnabled(), frame:IsMouseWheelEnabled()
		if mouse or wheel then
			muted[frame] = { mouse, wheel }
			frame:EnableMouse(false)
			frame:EnableMouseWheel(false)
		end
	end
	local function Unmute(frame)
		local was = muted[frame]
		if was and not (frame:IsProtected() and InCombatLockdown()) then
			frame:EnableMouse(was[1])
			frame:EnableMouseWheel(was[2])
			muted[frame] = nil
		end
	end
	local function Walk(frame, inside)
		for _, child in ipairs({ frame:GetChildren() }) do
			inside[child] = true
			Mute(child)
			Walk(child, inside)
		end
	end
	-- The cluster and everything in it; again every second while hidden, for
	-- what comes later (other addons' map pins). Frames that left it meanwhile
	-- (buttons the notch took over) get their mouse back.
	local function MuteAll()
		local inside = { [MinimapCluster] = true }
		HideMap()
		Mute(MinimapCluster)
		Walk(MinimapCluster, inside)
		for frame in pairs(muted) do
			if not inside[frame] then
				Unmute(frame)
			end
		end
	end
	local controller = {}
	function controller.SetHidden(_, hidden)
		MinimapCluster:SetAlpha(hidden and 0 or 1)
		if hidden then
			MuteAll()
			ticker = ticker or C_Timer.NewTicker(REMUTE_INTERVAL, MuteAll)
			return
		end
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
		ShowMap()
		for frame in pairs(muted) do
			Unmute(frame)
		end
	end
	return controller
end
local applying = false

-- The mark toolbar on the top edge of the shown map. It holds secure
-- buttons, so it moves out of combat.
local function PlaceMarks()
	if markBar and ns.PlaceMarkBar then
		ns.PlaceMarkBar(state == "zone" and zoneMap or MinimapCluster)
	end
end

local function SyncButton()
	if button then
		button:SetAttribute("mapState", state)
	end
end

local function Apply(newState)
	state = newState
	StevioUIState.mapState = state ~= "minimap" and state or nil
	minimap:SetHidden(state ~= "minimap")
	if zoneMap then
		applying = true
		zoneMap:SetShown(state == "zone")
		applying = false
	end
	if marks then
		marks:SetHidden(state == "none")
	end
	ns.RunAfterCombat(PlaceMarks)
	ns.RunAfterCombat(SyncButton)
end

-- Bound to a key even before the module is enabled; then there is nothing to
-- switch. With the module the map key normally clicks the secure button
-- instead; this path remains for a key bound in Blizzard's menu.
function ns.ToggleMap()
	if not minimap then
		return
	end
	Apply(Maps.Next(state, zoneMap ~= nil))
end

local function CreateButton()
	button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureHandlerClickTemplate")
	if markBar then
		button:SetFrameRef("markBar", markBar)
	end
	button:SetAttribute("hasZone", zoneMap ~= nil)
	button:SetAttribute("_onclick", SNIPPET)
	button:SetAttribute("mapState", state)
	-- After the snippet: the frames that may change in combat, and the saved state.
	button:HookScript("OnClick", function(self)
		Apply(self:GetAttribute("mapState"))
	end)
	ns.BindSessionKeyClick(ns.config.keys.map, BUTTON_NAME)
end

-- Anything else showing the zone map (another addon; Blizzard's own showing
-- after a loading screen is switched off in ZoneMap.lua) is undone unless it
-- is the shown map. A frame later, so Shift-M itself (hooked below) has
-- switched first.
local function OnZoneMapShown()
	if applying then
		return
	end
	C_Timer.After(0, function()
		if state ~= "zone" and zoneMap:IsShown() then
			applying = true
			zoneMap:Hide()
			applying = false
		end
	end)
end

local function IsState(value)
	for _, known in ipairs(STATES) do
		if value == known then
			return true
		end
	end
	return false
end

function Maps:OnEnable()
	minimap = CreateMinimapHider()
	markBar = _G.StevioUI_MarkBar
	if markBar then
		marks = ns.ManageShown({ markBar })
	end
	zoneMap = ns.ZoneMap.Load()
	if zoneMap then
		zoneMap:HookScript("OnShow", OnZoneMapShown)
		if ToggleBattlefieldMap then
			hooksecurefunc("ToggleBattlefieldMap", function()
				Apply(zoneMap:IsShown() and "zone" or "minimap")
			end)
		end
	end

	-- Saved before #117 as the corner's hidden state.
	if StevioUIState.cornerHidden then
		StevioUIState.mapState = "none"
	end
	StevioUIState.cornerHidden = nil
	local saved = StevioUIState.mapState
	if not IsState(saved) or (saved == "zone" and not zoneMap) then
		saved = "minimap"
	end
	Apply(saved)
	ns.RunAfterCombat(CreateButton)

	-- In Edit Mode the minimap shows whatever the map key says, so it can be
	-- picked and moved.
	if EventRegistry then
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			minimap:SetHidden(false)
		end, Maps)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			Apply(state)
		end, Maps)
	end
end
