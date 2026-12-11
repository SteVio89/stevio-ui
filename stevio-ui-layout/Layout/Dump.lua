local ns = StevioUI

-- /sui layout dump: a read-only snapshot of the active Edit Mode layout and
-- of where every Edit Mode element really is, written to StevioUILayoutDump
-- (the WTF SavedVariables file after a /reload), because the player can't
-- copy text out of the game. The config's places are imported from it, and
-- the sizes that differ per class (Cooldown Manager bars, the Personal
-- Resource Display with or without class power) are read from it, so one
-- snapshot per class and talent group helps. Nothing here changes anything.

-- Plain values only: SavedVariables can't hold frames.
local function Plain(value, depth)
	local kind = type(value)
	if kind == "number" or kind == "string" or kind == "boolean" or kind == "nil" then
		return value
	end
	if kind == "table" then
		if value.GetObjectType then
			local ok, name = pcall(value.GetName, value)
			return "frame:" .. tostring(ok and name)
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
		return nil
	end
	return { left = left, bottom = bottom, width = width, height = height }
end

local function Points(region)
	local points = {}
	for index = 1, region:GetNumPoints() do
		local point, relativeTo, relativePoint, x, y = region:GetPoint(index)
		local ok, name = pcall(function()
			return relativeTo and relativeTo:GetName()
		end)
		points[index] = { point, tostring(ok and name), relativePoint, x or 0, y or 0 }
	end
	return points
end

-- Runs `fn`; an error lands in the snapshot instead of stopping it.
local function Try(fn)
	local ok, result = pcall(fn)
	if ok then
		return result
	end
	return "error: " .. tostring(result)
end

local function Screen()
	local width, height = GetPhysicalScreenSize()
	return {
		width = GetScreenWidth(),
		height = GetScreenHeight(),
		physicalWidth = width,
		physicalHeight = height,
		uiScale = UIParent:GetScale(),
		effectiveScale = UIParent:GetEffectiveScale(),
	}
end

-- Each value on its own: a function the client lacks (GetNumSpecGroups is a
-- global, not in C_SpecializationInfo) costs only its own value.
local function Value(fn, ...)
	local ok, result = pcall(fn, ...)
	if ok then
		return result
	end
	return "error: " .. tostring(result)
end

local function Player()
	local _, classFile = UnitClass("player")
	return {
		class = classFile,
		classID = select(3, UnitClass("player")),
		level = UnitLevel("player"),
		specGroup = Value(function()
			return C_SpecializationInfo.GetActiveSpecGroup()
		end),
		numSpecGroups = Value(function()
			return GetNumSpecGroups()
		end),
		-- Whether the specialization differs between the groups in Forever.
		specialization = Value(function()
			return C_SpecializationInfo.GetSpecialization()
		end),
	}
end

-- The saved layouts (as Blizzard saves them), the active one's name and its
-- export string (a backup the player could import again in Edit Mode).
local function Layouts()
	local saved = C_EditMode.GetLayouts()
	local result = { saved = Plain(saved, 8) }
	local active = EditModeManagerFrame:GetActiveLayoutInfo()
	if active then
		result.activeName = active.layoutName
		result.activeType = active.layoutType
		result.activeExport = C_EditMode.ConvertLayoutInfoToString(active)
		result.active = Plain(active, 8)
	end
	return result
end

-- Every Edit Mode element as it is on screen now.
local function Frames()
	local frames = {}
	for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do
		local name = frame:GetName() or ("system " .. tostring(frame.system) .. "/" .. tostring(frame.systemIndex))
		frames[name] = Try(function()
			return {
				system = frame.system,
				systemIndex = frame.systemIndex,
				shown = frame:IsShown(),
				rect = Rect(frame),
				points = Points(frame),
				scale = frame:GetScale(),
				inDefaultPosition = frame.IsInDefaultPosition and (frame:IsInDefaultPosition() and true or false),
			}
		end)
	end
	return frames
end

-- The Personal Resource Display's height comes from its bars and the class
-- power below them (UpdateFrameHeight), which differ per class.
local function ResourceDisplay()
	local frame = PersonalResourceDisplayFrame
	if not frame then
		return "missing"
	end
	local function Part(region)
		return region and { shown = region:IsShown(), rect = Rect(region) }
	end
	return {
		rect = Rect(frame),
		hasClassInfo = frame.HasClassInfo and frame:HasClassInfo() or false,
		health = Part(frame.HealthBarsContainer),
		power = Part(frame.PowerBar),
		alternatePower = Part(frame.AlternatePowerBar),
		classFrame = Part(frame.ClassFrameContainer),
	}
end

-- The Cooldown Manager's profiles and which one is active.
local function CooldownManager()
	local manager = CooldownViewerSettings and CooldownViewerSettings:GetLayoutManager()
	if not (manager and manager:IsLoaded()) then
		return "not loaded"
	end
	local profiles = {}
	for id, layout in manager:EnumerateLayouts() do
		profiles[#profiles + 1] = { id = id, name = manager:GetLayoutName(layout) }
	end
	return { activeID = manager:GetActiveLayoutID(), profiles = profiles }
end

function ns.LayoutDump()
	local player = Try(Player)
	local snapshot = {
		time = date("%Y-%m-%d %H:%M:%S"),
		inCombat = InCombatLockdown(),
		editMode = EditModeManagerFrame:IsEditModeActive(),
		player = player,
		screen = Try(Screen),
		layouts = Try(Layouts),
		frames = Try(Frames),
		resourceDisplay = Try(ResourceDisplay),
		cooldownManager = Try(CooldownManager),
	}
	-- One snapshot per class and talent group: the sizes differ per class.
	local key = "unknown"
	if type(player) == "table" then
		key = ("%s:%s"):format(tostring(player.class), tostring(player.specGroup))
	end
	StevioUILayoutDump = StevioUILayoutDump or {}
	StevioUILayoutDump[key] = snapshot
	return key
end
