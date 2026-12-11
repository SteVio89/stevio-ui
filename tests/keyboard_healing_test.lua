-- Run with: lua tests/keyboard_healing_test.lua  (from the repo root)
-- Runs the restricted snippets in plain Lua against stand-ins for the handles
-- of Blizzard's raid and party frames: the arrow keys move by where the
-- frames are on screen, whatever Blizzard's layout.
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/KeyboardHealing/Snippets.lua")
local Snippets = ns.KeyboardHealingSnippets

local function Run(snippet, env)
	return setfenv(assert(loadstring(snippet)), env)()
end

-- A frame 60x30 at column `col`, row `row` (rows counting down from the top).
local function Frame(unit, col, row, visible)
	return {
		unit = unit,
		IsVisible = function()
			return visible ~= false
		end,
		GetAttribute = function(_, name)
			return name == "unit" and unit or nil
		end,
		GetRect = function()
			return col * 60, 1000 - row * 30, 60, 30
		end,
	}
end

-- One press against `frames` (listed as f1..fN), starting on `current`.
-- Returns the snippet's result, the new current frame and the targeted unit.
local function Press(frames, current, button, canAssist)
	local targeter = { attributes = {} }
	function targeter:SetAttribute(name, value)
		self.attributes[name] = value
	end
	local env = {
		current = current,
		button = button,
		self = targeter,
		abs = math.abs,
		owner = {
			GetAttribute = function(_, name)
				return name == "frameCount" and #frames or nil
			end,
			GetFrameRef = function(_, name)
				return frames[tonumber(name:match("^f(%d+)$"))]
			end,
		},
		PlayerCanAssist = function(unit)
			assert(unit == "target")
			return canAssist ~= false
		end,
	}
	local result = Run(Snippets.NAVIGATE, env)
	return result, env.current, targeter.attributes.unit
end

-- Blizzard's party frames, top to bottom.
local party = {}
for index = 1, 5 do
	party[index] = Frame("party" .. index, 0, index - 1)
end

local _, result, current, unit
result, current, unit = Press(party, party[2], "down")
check(result == "LeftButton" and current == party[3] and unit == "party3", "down to the next")
_, current = Press(party, party[2], "up")
check(current == party[1], "up to the one above")
_, current, unit = Press(party, party[5], "down")
check(current == party[5] and unit == "party5", "at the end it stays and retargets")
_, current = Press(party, party[3], "right")
check(current == party[3], "nothing to the side")
print("party ok")

-- No friendly target: the first press only returns to the current frame.
_, current, unit = Press(party, party[2], "down", false)
check(current == party[2] and unit == "party2", "back to the current frame first")
-- No current frame (or a hidden one): the first shown one.
_, current = Press(party, nil, "down")
check(current == party[1], "starts on the first frame")
local hidden = Frame("gone", 0, 0, false)
local withHidden = { hidden, party[2], party[3] }
_, current = Press(withHidden, hidden, "down")
check(current == party[2], "a hidden current frame starts over on the first shown one")
result = Press({ hidden }, nil, "down")
check(result == false, "no shown frame: no click")
print("start ok")

-- Raid groups side by side (columns), members top to bottom.
local raid = {}
local function At(group, slot)
	return raid[(group - 1) * 5 + slot]
end
for group = 1, 3 do
	for slot = 1, 5 do
		raid[#raid + 1] = Frame("raid" .. ((group - 1) * 5 + slot), group - 1, slot - 1)
	end
end
_, current = Press(raid, At(1, 3), "right")
check(current == At(2, 3), "right: same row in the next group")
_, current = Press(raid, At(2, 3), "left")
check(current == At(1, 3), "left: back")
_, current = Press(raid, At(2, 1), "down")
check(current == At(2, 2), "down within the group")
-- Group 3 only has two members: right from row 4 goes to its nearest.
raid[13].IsVisible, raid[14].IsVisible, raid[15].IsVisible =
	function()
		return false
	end, function()
		return false
	end, function()
		return false
	end
_, current = Press(raid, At(2, 4), "right")
check(current == At(3, 2), "a shorter group: its nearest member")
print("raid ok")

-- The snippets that keep `current` in step with clicks and with Lua.
local env = { button = "LeftButton", self = party[4] }
Run(Snippets.SYNC_FROM_CLICK, env)
check(env.current == party[4], "a left click makes the frame current")
env = { button = "RightButton", self = party[4], current = party[1] }
Run(Snippets.SYNC_FROM_CLICK, env)
check(env.current == party[1], "a right click (menu) doesn't")
env = {
	self = {
		GetFrameRef = function(_, name)
			return name == "current" and party[5] or nil
		end,
	},
}
Run(Snippets.SET_CURRENT, env)
check(env.current == party[5], "set from Lua")
print("sync ok")

print("keyboard healing tests passed")
