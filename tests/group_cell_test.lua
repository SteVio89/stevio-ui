-- Run with: lua tests/group_cell_test.lua  (from the repo root)
-- The group cell's secret-aware decisions and its unit glue (attribute
-- changes, show, roster catch-up), with faked frames and unit API.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local SECRET = fake.Secret(true)
_G.issecretvalue = fake.IsSecret

-- Unit state by token; a missing field reads as the default below.
local units = {}
local function Field(unit, name, default)
	local state = units[unit]
	if state and state[name] ~= nil then
		return state[name]
	end
	return default
end
_G.UnitExists = function(unit)
	return units[unit] ~= nil
end
_G.UnitName = function(unit)
	return Field(unit, "name", unit)
end
_G.UnitIsConnected = function(unit)
	return Field(unit, "connected", true)
end
_G.UnitIsDeadOrGhost = function(unit)
	return Field(unit, "dead", false)
end
_G.UnitIsPlayer = function(unit)
	return Field(unit, "isPlayer", true)
end
_G.UnitClass = function(unit)
	local class = Field(unit, "class", "WARRIOR")
	return class, class
end
_G.UnitIsUnit = function(unit, other)
	if other == "player" then
		return Field(unit, "isMe", false)
	end
	return Field(unit, "isTarget", false)
end
_G.UnitInRange = function(unit)
	return Field(unit, "inRange", true), Field(unit, "checkedRange", true)
end
_G.UnitThreatSituation = function(unit)
	return Field(unit, "threat", nil)
end
_G.UnitGetDetailedHealPrediction = function() end
_G.C_ClassColor = {
	GetClassColor = function(class)
		local colors = { PRIEST = { r = 1, g = 1, b = 1 }, WARRIOR = { r = 0.2, g = 0.2, b = 0.2 } }
		return colors[class]
	end,
}
_G.AnchorUtil = { FlowDirection = {} }
_G.Enum = { SummonStatus = { Pending = 1 } }
_G.C_IncomingSummon = {
	HasIncomingSummon = function(unit)
		return Field(unit, "summon", nil) ~= nil
	end,
	IncomingSummonStatus = function(unit)
		return Field(unit, "summon", 0)
	end,
}
_G.UnitHasIncomingResurrection = function(unit)
	return Field(unit, "rez", false)
end
_G.UnitGUID = function(unit)
	return Field(unit, "guid", "Player-" .. tostring(unit))
end
_G.GetReadyCheckStatus = function(unit)
	return Field(unit, "ready", nil)
end
_G.UnitFrameUtil = { UpdateUnitFrameRoleIcon = function() end }
local now = 1
_G.GetTime = function()
	return now
end
local timers = {}
_G.C_Timer = {
	After = function(_, fn)
		timers[#timers + 1] = fn
	end,
}

-- A frame that takes any call; the ones the tests read are recorded. Its
-- numbers (frame levels) are fakes too and take arithmetic.
local function Fake(fields)
	return setmetatable(fields or {}, {
		__index = function()
			return function()
				return Fake()
			end
		end,
		__add = function()
			return Fake()
		end,
	})
end

_G.CreateFrame = function()
	return Fake()
end

local events = {}
local ns = Fake({
	config = { style = { palette = Fake() } },
	T = function(english)
		return english
	end,
	SafeCall = function(fn, ...)
		return pcall(fn, ...)
	end,
	RegisterEvent = function(event, handler)
		events[event] = handler
	end,
	Luminance = function(r, g, b)
		return 0.2126 * r + 0.7152 * g + 0.0722 * b
	end,
	UnitHealthColor = function()
		return 1, 1, 1
	end,
	Trim = function() end,
})
ns.config.style.palette = setmetatable({}, {
	__index = function()
		return { 1, 1, 1 }
	end,
})
loadAddonFile("Modules/Group/Config.lua", ns)
loadAddonFile("Modules/Group/Cell.lua", ns)
local GroupCell = ns.GroupCell

-- UnitStatus: offline before dead; secret states show as alive.
units.a = { connected = false, dead = true }
check(GroupCell.UnitStatus("a") == "offline", "offline")
units.a = { dead = true }
check(GroupCell.UnitStatus("a") == "dead", "dead")
units.a = {}
check(GroupCell.UnitStatus("a") == nil, "alive")
units.a = { connected = SECRET, dead = true }
check(GroupCell.UnitStatus("a") == nil, "secret connection")
units.a = { dead = SECRET }
check(GroupCell.UnitStatus("a") == nil, "secret death")

-- WantsDarkName: bright classes only, never for secret values.
units.a = { class = "PRIEST" }
check(GroupCell.WantsDarkName("a") == true, "priest gets a dark name")
units.a = { class = "WARRIOR" }
check(GroupCell.WantsDarkName("a") == false, "warrior keeps a light name")
units.a = { class = "PRIEST", isPlayer = false }
check(GroupCell.WantsDarkName("a") == false, "not a player")
units.a = { class = "PRIEST", isPlayer = SECRET }
check(GroupCell.WantsDarkName("a") == false, "secret player flag")
units.a = { class = SECRET }
check(GroupCell.WantsDarkName("a") == false, "secret class")

-- IsPlayerCell: a secret answer reuses the last readable one of the same token.
local cell = { unit = "player" }
check(GroupCell.IsPlayerCell(cell) == true, "the player token")
cell = { unit = "raid3" }
units.raid3 = { isMe = true }
check(GroupCell.IsPlayerCell(cell) == true, "readable yes")
units.raid3 = { isMe = SECRET }
check(GroupCell.IsPlayerCell(cell) == true, "secret: last answer")
cell.unit = "raid4"
units.raid4 = { isMe = SECRET }
check(not GroupCell.IsPlayerCell(cell), "secret: another token isn't known")

-- UpdateRange: own cell full, the rest dimmed only when checked and out of range.
local function Range(state)
	units.raid5 = state
	local got = {}
	local rangeCell = {
		unit = "raid5",
		SetAlpha = function(_, alpha)
			got.alpha = alpha
		end,
		SetAlphaFromBoolean = function(_, value, yes, no)
			got.fromBoolean = { value, yes, no }
		end,
	}
	GroupCell.UpdateRange(rangeCell)
	return got
end
local dim = ns.config.group.outOfRangeAlpha
check(Range({ inRange = false }).alpha == dim, "out of range dims")
check(Range({ inRange = true }).alpha == 1, "in range")
check(Range({ inRange = false, checkedRange = false }).alpha == 1, "unchecked stays")
check(Range({ isMe = true, inRange = false }).alpha == 1, "own cell stays")
local got = Range({ inRange = SECRET })
check(got.alpha == nil and got.fromBoolean[1] == SECRET and got.fromBoolean[3] == dim, "secret range")

-- UpdateThreat: shown from status 2 on, off when secret.
local function Threat(status)
	units.raid6 = { threat = status }
	local shown
	GroupCell.UpdateThreat({
		unit = "raid6",
		aggroBorder = {
			SetShown = function(_, value)
				shown = value
			end,
		},
	})
	return shown
end
check(Threat(3) == true and Threat(2) == true, "aggro")
check(Threat(1) == false and Threat(nil) == false, "no aggro")
check(Threat(SECRET) == false, "secret threat")

-- StatusIconKey: a ready check answer first, then summon, then resurrection.
local Key = GroupCell.StatusIconKey
check(Key("ready", true, true) == "ready", "ready check first")
check(Key("waiting") == "waiting" and Key("notready") == "notready", "every answer")
check(Key(nil, true, true) == "summon", "summon before resurrection")
check(Key(nil, false, true) == "resurrect", "resurrection")
check(Key(nil, false, false) == nil and Key("unknown") == nil, "nothing to show")

-- The glue: a cell built by InitGroupCell, with the hooks it installs.
local function Cell()
	local hooks, attributes, registered = {}, {}, {}
	-- No heal prediction: building it needs more of the client than faked here.
	local live = Fake({ shown = true, refreshes = 0, calculator = false })
	function live.HookScript(_, script, fn)
		hooks[script] = fn
	end
	function live.SetAttribute(self, name, value)
		attributes[name] = value
		hooks.OnAttributeChanged(self, name, value)
	end
	function live.GetAttribute(_, name)
		return attributes[name]
	end
	function live.IsShown(self)
		return self.shown
	end
	function live.RegisterUnitEvent(_, _, unit)
		registered.unit = unit
	end
	function live.UnregisterAllEvents()
		registered.unit = nil
	end
	ns.InitGroupCell(live)
	-- Counted through the aura containers each full refresh reaches.
	live.auraContainers = {
		{
			SetUnit = function(_, unit)
				live.newUnit = unit
			end,
			UpdateAllAuras = function()
				live.refreshes = live.refreshes + 1
			end,
		},
	}
	live.hooks, live.attributes, live.registered = hooks, attributes, registered
	return live
end

units.raid1, units.raid2 = {}, {}
local live = Cell()
live:SetAttribute("unit", "raid1")
check(rawget(live, "unit") == "raid1" and live.newUnit == "raid1" and live.registered.unit == "raid1", "new unit")
live:SetAttribute("unit", "raid1")
check(live.refreshes == 1, "the same token again refreshes everything")
live:SetAttribute("unit", nil)
check(rawget(live, "unit") == nil and live.registered.unit == nil, "no unit clears")

-- Shown again with a unit the cell missed.
live.attributes.unit = "raid2"
live.hooks.OnShow(live)
check(rawget(live, "unit") == "raid2" and live.newUnit == "raid2", "OnShow catches up")

-- Roster change: cells the headers refreshed that frame aren't refreshed again.
local other = Cell()
other:SetAttribute("unit", "raid1")
now = 2
events.GROUP_ROSTER_UPDATE()
live:SetAttribute("unit", "raid2")
local before, otherBefore = live.refreshes, other.refreshes
check(#timers == 1, "one pass for the roster change")
timers[1]()
check(live.refreshes == before, "refreshed by the header, not again")
check(other.refreshes == otherBefore + 1, "missed by the header, refreshed")

-- A hidden cell is only caught up when its unit differs.
now, timers = 3, {}
other.shown = false
events.GROUP_ROSTER_UPDATE()
otherBefore = other.refreshes
timers[1]()
check(other.refreshes == otherBefore and rawget(other, "unit") == "raid1", "hidden cell with its unit left alone")
now, timers = 4, {}
other.attributes.unit = nil
events.GROUP_ROSTER_UPDATE()
timers[1]()
check(rawget(other, "unit") == nil, "hidden cell that lost its unit catches up")

-- The badge: a pending summon shows; a ready check takes over and its
-- result stays after the check, those who didn't answer as not ready.
local function Badge(target)
	local shown = {}
	target.statusBadge = {
		icon = {
			SetAtlas = function(_, atlas)
				shown.atlas = atlas
			end,
		},
		Show = function()
			shown.visible = true
		end,
		Hide = function()
			shown.visible = false
		end,
	}
	return shown
end
units.raid1 = { summon = 1 }
local badgeCell = Cell()
local badge = Badge(badgeCell)
badgeCell:SetAttribute("unit", "raid1")
check(badge.visible and badge.atlas == "RaidFrame-Icon-SummonPending", "pending summon")
units.raid1.summon = SECRET
events.INCOMING_SUMMON_CHANGED()
check(badge.visible == false, "secret summon shows nothing")

units.raid1.ready = "waiting"
events.READY_CHECK()
check(badge.visible and badge.atlas == "UI-LFG-PendingMark-Raid", "ready check waiting")
units.raid1.ready = nil
timers = {}
events.READY_CHECK_FINISHED()
check(badge.visible and badge.atlas == "UI-LFG-DeclineMark-Raid", "no answer is not ready")
check(#timers == 1, "the result fades later")
timers[1]()
check(badge.visible == false, "result gone after the delay")

-- A finished result stays on its player, not on the token: after a roster
-- change the header hands the cell the same token, now someone else's.
units.raid1.ready = "ready"
events.READY_CHECK()
timers = {}
events.READY_CHECK_FINISHED()
badgeCell:SetAttribute("unit", "raid1")
check(badge.visible and badge.atlas == "UI-LFG-ReadyMark-Raid", "same player keeps the result")
units.raid1.guid = "Player-other"
badgeCell:SetAttribute("unit", "raid1")
check(badge.visible == false, "another player on the token doesn't get the result")
timers[1]()
units.raid1.ready, units.raid1.guid = nil, nil

units.raid1.rez = true
events.INCOMING_RESURRECT_CHANGED()
check(badge.visible and badge.atlas == "RaidFrame-Icon-Rez", "pending resurrection")

print("group cell tests passed")
