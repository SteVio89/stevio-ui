-- Run with: lua tests/cast_bar_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/Units/CastBar.lua", { config = { units = { castBar = {} } } })
local CastAction = ns.CastBar.CastAction

local function is(event, action, isChannel)
	local gotAction, gotChannel = CastAction(event)
	return gotAction == action and gotChannel == isChannel
end

check(is("UNIT_SPELLCAST_START", "start", false), "cast start")
check(is("UNIT_SPELLCAST_DELAYED", "start", false), "pushback restarts the cast")
check(is("UNIT_SPELLCAST_CHANNEL_START", "start", true), "channel start")
check(is("UNIT_SPELLCAST_CHANNEL_UPDATE", "start", true), "channel update")

check(is("UNIT_SPELLCAST_STOP", "stop"), "cast stop")
check(is("UNIT_SPELLCAST_FAILED", "stop"), "failed")
check(is("UNIT_SPELLCAST_INTERRUPTED", "stop"), "interrupted")
check(is("UNIT_SPELLCAST_CHANNEL_STOP", "stop"), "channel stop")

check(is("PLAYER_TARGET_CHANGED", "refresh"), "new target")
check(is("PLAYER_FOCUS_CHANGED", "refresh"), "new focus")
-- Also fired during a channel, so they refresh whichever is running.
check(is("UNIT_SPELLCAST_INTERRUPTIBLE", "refresh"), "interruptible again")
check(is("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "refresh"), "no longer interruptible")

-- EndsShownCast: a cast ends only with its own castID.
local SECRET = {}
function _G.issecretvalue(value)
	return value == SECRET
end
local Ends = ns.CastBar.EndsShownCast
check(Ends("UNIT_SPELLCAST_STOP", "cast-1", "cast-1"), "own cast stops")
check(not Ends("UNIT_SPELLCAST_FAILED", "cast-2", "cast-1"), "another spell pressed during the cast")
check(not Ends("UNIT_SPELLCAST_INTERRUPTED", "cast-2", "cast-1"), "another cast interrupted")
check(Ends("UNIT_SPELLCAST_INTERRUPTED", "cast-1", "cast-1"), "own cast interrupted")
check(not Ends("UNIT_SPELLCAST_CHANNEL_STOP", "cast-2", "cast-1"), "a channel stop doesn't end a cast")
check(Ends("UNIT_SPELLCAST_STOP", nil, "cast-1"), "event without castID")
check(Ends("UNIT_SPELLCAST_STOP", "cast-1", nil), "shown cast without castID")
check(Ends("UNIT_SPELLCAST_FAILED", SECRET, "cast-1"), "secret event castID")
check(Ends("UNIT_SPELLCAST_FAILED", "cast-2", SECRET), "secret shown castID")

-- A channel has no castID and ends only with its own stop event.
check(Ends("UNIT_SPELLCAST_CHANNEL_STOP", nil, nil, true), "channel stop ends the channel")
check(Ends("UNIT_SPELLCAST_CHANNEL_STOP", SECRET, nil, true), "secret channel stop ends it too")
check(not Ends("UNIT_SPELLCAST_FAILED", "cast-2", nil, true), "another spell pressed during the channel")
check(not Ends("UNIT_SPELLCAST_STOP", "cast-2", nil, true), "another cast stops during the channel")
check(not Ends("UNIT_SPELLCAST_INTERRUPTED", nil, nil, true), "interrupted alone doesn't end a channel")

-- IsCasting: isTradeskill (the sixth return) says whether there is a cast at all.
local casting, channeling
function _G.UnitCastingInfo(unit)
	assert(unit == "focus")
	if casting then
		return SECRET, SECRET, SECRET, SECRET, SECRET, false, "cast-1"
	end
end
function _G.UnitChannelInfo(unit)
	assert(unit == "focus")
	if channeling then
		return SECRET, SECRET, SECRET, SECRET, SECRET, false
	end
end
local IsCasting = ns.CastBar.IsCasting
casting = true
check(IsCasting("focus", false) and not IsCasting("focus", true), "a cast, no channel")
casting, channeling = false, true
check(IsCasting("focus", true) and not IsCasting("focus", false), "a channel, no cast")
channeling = false
check(not IsCasting("focus", false) and not IsCasting("focus", nil), "nothing cast")

print("cast bar tests passed")
