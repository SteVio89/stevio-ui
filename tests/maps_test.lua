-- Run with: lua tests/maps_test.lua  (from the repo root)
-- The map key switches between the minimap, the zone map and neither (#117):
-- the state is kept across sessions, the mark toolbar follows the shown map
-- and hides with neither (in combat too, through the secure button), and
-- Blizzard's own zone map key and re-showing stay in step with it.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")
_G.issecretvalue = fake.IsSecret

_G.hooksecurefunc = function(target, method, hook)
	if type(target) == "string" then
		local original, after = _G[target], method
		_G[target] = function(...)
			original(...)
			after(...)
		end
		return
	end
	fake.HookSecureFunc(target, method, hook)
end

local later = {}
local tick
_G.C_Timer = {
	After = function(_, fn)
		later[#later + 1] = fn
	end,
	NewTicker = function(_, fn)
		tick = fn
		return {
			Cancel = function()
				tick = nil
			end,
		}
	end,
}
local function RunLater()
	local pending = later
	later = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end

local function Frame(protected, children)
	local frame = { shown = true, alpha = 1, scripts = {}, mouse = true, wheel = false, children = children or {} }
	function frame:GetChildren()
		return unpack(self.children)
	end
	function frame:IsMouseEnabled()
		return self.mouse
	end
	function frame:IsMouseWheelEnabled()
		return self.wheel
	end
	function frame:EnableMouse(on)
		self.mouse = on
	end
	function frame:EnableMouseWheel(on)
		self.wheel = on
	end
	function frame:SetShown(shown)
		self.shown = shown
		if shown then
			for _, script in ipairs(self.scripts.OnShow or {}) do
				script(self)
			end
		end
	end
	function frame:Show()
		self:SetShown(true)
	end
	function frame:Hide()
		self:SetShown(false)
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:SetAlpha(alpha)
		self.alpha = alpha
	end
	function frame:IsProtected()
		return protected
	end
	function frame:HookScript(script, hook)
		self.scripts[script] = self.scripts[script] or {}
		table.insert(self.scripts[script], hook)
	end
	return frame
end

local combat = fake.Combat()
_G.InCombatLockdown = combat.InCombatLockdown

-- The secure button the map key clicks: its snippet runs as the restricted
-- environment would, then the hooked OnClick.
local button
_G.CreateFrame = function(_, name)
	button = { name = name, attributes = {}, refs = {}, hooks = {} }
	function button:SetAttribute(key, value)
		self.attributes[key] = value
	end
	function button:GetAttribute(key)
		return self.attributes[key]
	end
	function button:SetFrameRef(key, frame)
		self.refs[key] = frame
	end
	function button:HookScript(_, hook)
		self.hooks[#self.hooks + 1] = hook
	end
	function button:Click()
		local state, hasZone = self.attributes.mapState, self.attributes.hasZone
		local nextState = "minimap"
		if state == "minimap" then
			nextState = hasZone and "zone" or "none"
		elseif state == "zone" then
			nextState = "none"
		end
		self.attributes.mapState = nextState
		local bar = self.refs.markBar
		if bar then
			bar.shown = nextState ~= "none"
		end
		for _, hook in ipairs(self.hooks) do
			hook(self)
		end
	end
	return button
end

-- A fresh session: the module loaded and enabled with the saved state.
local placed, boundKey, mapButton, editMode
local function Session(saved, withZone)
	-- The map with its wheel zoom, and a button (tracking) inside the cluster.
	local map = Frame(false)
	map.wheel = true
	mapButton = Frame(false)
	_G.MinimapCluster = Frame(false, { map, mapButton })
	_G.MinimapCluster.map = map
	_G.Minimap = map
	editMode = {}
	_G.EventRegistry = {
		RegisterCallback = function(_, event, fn)
			editMode[event] = fn
		end,
	}
	_G.StevioUI_MarkBar = Frame(true)
	_G.StevioUIState = saved
	local zone = withZone ~= false and Frame(false) or nil
	if zone then
		zone.shown = false
	end
	_G.ToggleBattlefieldMap = function()
		zone:SetShown(not zone.shown)
	end
	button, placed, boundKey = nil, nil, nil
	local module
	local ns = {
		config = { maps = { toggleKey = "." } },
		layout = { marks = { point = "BOTTOMRIGHT" } },
		RegisterModule = function(_, m)
			module = m
			return m
		end,
		RunAfterCombat = combat.RunAfterCombat,
		PlaceMarkBar = function(anchor)
			placed = anchor
		end,
		BindSessionKeyClick = function(key, name)
			boundKey = key .. "=" .. name
		end,
		ZoneMap = {
			Load = function()
				return zone
			end,
		},
	}
	loadAddonFile("stevio-ui/Core/Visibility.lua", ns)
	loadAddonFile("stevio-ui-maps/Maps/Maps.lua", ns)
	return ns, module, zone
end

local function Shown(frame)
	return frame.shown and frame.alpha == 1
end

-- The order, without the zone map too.
local _, module = Session({})
check(module.Next("minimap", true) == "zone", "minimap, then the zone map")
check(module.Next("zone", true) == "none", "then neither")
check(module.Next("none", true) == "minimap", "then the minimap again")
check(module.Next("minimap", false) == "none", "without a zone map: minimap, then neither")
print("order ok")

-- Before the module is enabled the key does nothing.
local ns, zone
ns, module, zone = Session({})
ns.ToggleMap()
check(Shown(MinimapCluster) and StevioUIState.mapState == nil, "toggle before enable does nothing")

-- The minimap on the first login; the key goes on to the zone map and neither.
module:OnEnable()
check(Shown(MinimapCluster) and not zone.shown and placed == MinimapCluster, "minimap first, marks on it")
check(boundKey == ".=StevioUI_MapToggle", "the map key clicks the secure button")
button:Click()
check(not Shown(MinimapCluster) and zone.shown and placed == zone, "zone map, marks on it")
check(StevioUIState.mapState == "zone", "zone map saved")
-- Edit Mode breaks the snaps to a hidden MinimapCluster: it is never hidden,
-- only faded out, and its parts stop taking the mouse.
check(MinimapCluster.shown and MinimapCluster.alpha == 0, "minimap faded, not hidden")
check(not mapButton.mouse and not MinimapCluster.map.wheel, "its parts ignore the mouse")
check(not MinimapCluster.mouse, "the cluster itself too")
-- The engine draws the player arrow whatever the alpha: the map itself hides.
check(not Minimap.shown, "the map inside hidden, so its player arrow goes too")
-- Later parts (another addon's map pin) are muted on the next tick; a part
-- that left the cluster (a button the notch took over) gets its mouse back.
local pin = Frame(false)
table.insert(MinimapCluster.map.children, pin)
table.remove(MinimapCluster.children, 2)
tick()
check(not pin.mouse and mapButton.mouse, "later parts muted, parts that left unmuted")
table.insert(MinimapCluster.children, mapButton)
button:Click()
check(not Shown(MinimapCluster) and not zone.shown, "neither map")
check(not StevioUI_MarkBar.shown and StevioUIState.mapState == "none", "marks hidden, saved")
button:Click()
check(Shown(MinimapCluster) and Shown(StevioUI_MarkBar) and StevioUIState.mapState == nil, "minimap again")
check(mapButton.mouse and MinimapCluster.map.wheel and MinimapCluster.map.mouse, "mouse back")
check(Minimap.shown, "the map inside shown again")

-- In Edit Mode the minimap shows whatever the state, so it can be moved.
button:Click()
editMode["EditMode.Enter"]()
check(Shown(MinimapCluster) and mapButton.mouse and Minimap.shown, "minimap shown in Edit Mode")
editMode["EditMode.Exit"]()
check(not Shown(MinimapCluster) and zone.shown and not Minimap.shown, "and back to the zone map after it")
button:Click()
button:Click()
print("cycle ok")

-- Kept across sessions; the old corner state counts as neither.
_, module, zone = Session({ mapState = "zone" })
module:OnEnable()
check(zone.shown and not Shown(MinimapCluster), "zone map restored")
_, module, zone = Session({ cornerHidden = true })
module:OnEnable()
check(not zone.shown and not Shown(MinimapCluster) and not StevioUI_MarkBar.shown, "old hidden corner: neither")
check(StevioUIState.cornerHidden == nil and StevioUIState.mapState == "none", "old state moved")
_, module = Session({ mapState = "zone" }, false)
module:OnEnable()
check(Shown(MinimapCluster), "no zone map: back to the minimap")
print("saved ok")

-- In combat the secure button hides the toolbar at once; it moves to the
-- other map once combat is over.
_, module, zone = Session({})
module:OnEnable()
combat.active = true
button:Click()
check(zone.shown and not Shown(MinimapCluster) and placed == MinimapCluster, "zone map in combat, marks wait")
combat.End()
check(placed == zone, "marks moved after combat")
combat.active = true
button:Click()
check(not StevioUI_MarkBar.shown, "marks hidden in combat")
combat.End()
print("combat ok")

-- Blizzard re-showing its zone map (after a loading screen) is undone unless
-- it is the shown map; its own key switches to it and back.
_, module, zone = Session({})
module:OnEnable()
zone:Show()
RunLater()
check(not zone.shown and Shown(MinimapCluster), "re-shown zone map hidden again")
ToggleBattlefieldMap()
RunLater()
check(zone.shown and not Shown(MinimapCluster) and StevioUIState.mapState == "zone", "Shift-M: the zone map")
check(button.attributes.mapState == "zone", "the secure button follows")
ToggleBattlefieldMap()
check(not zone.shown and Shown(MinimapCluster) and StevioUIState.mapState == nil, "Shift-M again: the minimap")
print("blizzard ok")

print("maps tests passed")
