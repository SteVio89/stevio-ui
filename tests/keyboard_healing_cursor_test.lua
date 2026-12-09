-- Run with: lua tests/keyboard_healing_cursor_test.lua  (from the repo root)
-- Where KeyboardHealing.lua puts the cursor out of combat (roster changes,
-- target changes), with faked frames. The restricted snippets themselves are
-- covered by tests/keyboard_healing_test.lua; here the fake SecureHandlerExecute
-- only reads the position it is given and parents the cursor like UPDATE_CURSOR.
local check, loadAddonFile = dofile("tests/helpers.lua")

local MAX_GROUPS, UNITS_PER_GROUP = 8, 5

local function Frame()
	local frame = { attributes = {}, shown = true, hooks = {} }
	function frame:SetAttribute(name, value)
		self.attributes[name] = value
		if self.hooks.OnAttributeChanged then
			self.hooks.OnAttributeChanged(self, name, value)
		end
	end
	function frame:GetAttribute(name)
		return self.attributes[name]
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:Hide()
		self.shown = false
	end
	function frame:Show()
		self.shown = true
	end
	function frame:GetParent()
		return rawget(self, "parent")
	end
	function frame:HookScript(script, fn)
		self.hooks[script] = fn
	end
	function frame:GetName()
		return self.name
	end
	return setmetatable(frame, {
		__index = function()
			return function() end
		end,
	})
end

_G.UIParent = Frame()

-- Group g's members get the tokens "g-1" .. "g-n"; `units[token]` is who that is.
local headers, units = {}, {}
for g = 1, MAX_GROUPS do
	local header = Frame()
	for s = 1, UNITS_PER_GROUP do
		header.attributes["child" .. s] = Frame()
	end
	headers[g] = header
end
local function Roster(sizes, names)
	units = names or {}
	for g, header in ipairs(headers) do
		for s = 1, UNITS_PER_GROUP do
			local cell = header.attributes["child" .. s]
			cell.shown = s <= (sizes[g] or 0)
			cell.attributes.unit = cell.shown and (g .. "-" .. s) or nil
		end
	end
end

local cursor
local secret = false
_G.issecretvalue = function(value)
	return value == "secret"
end
_G.UnitIsUnit = function(unit, other)
	if secret then
		return "secret"
	end
	local function Who(token)
		return units[token] or token
	end
	return Who(unit) == Who(other)
end
_G.CreateFrame = function(_, name, parent, template)
	local frame = Frame()
	frame.name, frame.parent = name, parent
	if template == "SecureFrameTemplate" then
		cursor = frame
	end
	return frame
end
_G.SecureHandlerWrapScript = function() end
_G.SecureHandlerSetFrameRef = function() end
_G.SetOverrideBindingClick = function() end
-- Like UPDATE_CURSOR: on the cell at the position, or hidden without one.
local placed
_G.SecureHandlerExecute = function(_, body)
	local g, s = body:match("cursorGroup = (%w+); cursorSlot = (%w+)")
	placed = { tonumber(g), tonumber(s) }
	local cell = placed[1] and headers[placed[1]].attributes["child" .. placed[2]]
	cursor.parent = cell or rawget(cursor, "parent")
end
local afterFrame = {}
_G.C_Timer = {
	After = function(_, fn)
		afterFrame[#afterFrame + 1] = fn
	end,
}
local function NextFrame()
	local pending = afterFrame
	afterFrame = {}
	for _, fn in ipairs(pending) do
		fn()
	end
end

local events, module = {}, nil
local inCombat, queued = false, {}
local ns = {
	MAX_GROUPS = MAX_GROUPS,
	UNITS_PER_GROUP = UNITS_PER_GROUP,
	config = {},
	groupHeaders = headers,
	RegisterModule = function(_, m)
		module = m
		return m
	end,
	RegisterEvent = function(event, handler)
		events[event] = handler
	end,
	RunAfterCombat = function(fn)
		if inCombat then
			queued[fn] = true
		else
			fn()
		end
	end,
	CreateBorder = function()
		return Frame()
	end,
	GetGroupLayoutMode = function()
		return "rows"
	end,
	GetHighestUsedGroup = function()
		return 1
	end,
}
loadAddonFile("Modules/KeyboardHealing/Config.lua", ns)
loadAddonFile("Modules/KeyboardHealing/Snippets.lua", ns)
loadAddonFile("Modules/KeyboardHealing/KeyboardHealing.lua", ns)

local function At(g, s)
	return placed[1] == g and placed[2] == s
end
local function LeaveCombat()
	inCombat = false
	for fn in pairs(queued) do
		fn()
	end
	queued = {}
end

-- At login the cursor starts on the player's cell.
Roster({ 5, 5, 5 }, { ["1-3"] = "player", ["3-2"] = "tank" })
module:OnEnable()
NextFrame()
check(At(1, 3), "starts on the player")

-- An arrow press or click moves it (here: by hand, as the snippets would).
SecureHandlerExecute(nil, "cursorGroup = 3; cursorSlot = 2")
events.PLAYER_TARGET_CHANGED()
check(At(3, 2), "stays on a cell it was moved to")

-- A roster change elsewhere doesn't send it back to the player.
units.target = "tank"
events.GROUP_ROSTER_UPDATE()
NextFrame()
check(At(3, 2), "kept after an unrelated roster change")

-- The target moves to another cell: the cursor follows the player, not the slot.
Roster({ 5, 5, 5 }, { ["1-3"] = "player", ["2-4"] = "tank", target = "tank" })
events.GROUP_ROSTER_UPDATE()
NextFrame()
check(At(2, 4), "follows the target to its new cell")

-- Targeting an enemy leaves it on its cell.
units.target = "enemy"
events.PLAYER_TARGET_CHANGED()
check(At(2, 4), "an enemy target leaves the cursor")

-- A group member targeted another way gets the cursor.
units.target = "1-5"
events.PLAYER_TARGET_CHANGED()
check(At(1, 5), "follows a member targeted another way")

-- In combat it can't move; it catches up once combat ends.
inCombat = true
units.target = "3-1"
events.PLAYER_TARGET_CHANGED()
check(At(1, 5), "doesn't move in combat")
LeaveCombat()
check(At(3, 1), "moves after combat")

-- Its cell is gone and the target isn't in the group: back to the player.
units.target = nil
Roster({ 5, 5, 0 }, { ["2-1"] = "player" })
events.GROUP_ROSTER_UPDATE()
NextFrame()
check(At(2, 1), "the player's cell when its cell is gone")

-- Secret answers (combat) count as no match; the current cell stays.
secret = true
events.PLAYER_TARGET_CHANGED()
check(At(2, 1), "secret answers keep the cell")
secret = false

-- Nobody shown: the cursor hides (no position).
Roster({})
events.GROUP_ROSTER_UPDATE()
NextFrame()
check(placed[1] == nil and placed[2] == nil, "no cell, no cursor")

-- The border reads the unit from the cursor's cell, not from a stale copy.
Roster({ 5 }, { ["1-2"] = "player", target = "1-4" })
SecureHandlerExecute(nil, "cursorGroup = 1; cursorSlot = 4")
cursor.attributes.unit = "1-1"
local shownFrom
cursor.activeBorder.SetShownFromBoolean = function(_, value)
	shownFrom = value
end
events.PLAYER_TARGET_CHANGED()
check(shownFrom == true, "border checks the cell's unit")

print("keyboard healing cursor tests passed")
