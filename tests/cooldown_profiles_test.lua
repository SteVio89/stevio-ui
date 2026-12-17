-- Run with: lua tests/cooldown_profiles_test.lua  (from the repo root)
-- stevio-ui-layout/CooldownProfiles: the Cooldown Manager profile picked for
-- the active talent group is switched to through Blizzard's settings frame,
-- only when it isn't active already, out of combat, and once Blizzard has
-- read the profiles. A group without a pick, a deleted profile or one of
-- another class is left alone. A switch asks for a reload: from addon code
-- it leaves the Cooldown Manager tainted (#125).
local check, loadAddonFile = dofile("tests/helpers.lua")

-- luacheck: globals C_SpecializationInfo CooldownViewerSettings C_Timer StevioUILayoutCharacter

local group = 1
C_SpecializationInfo = {
	GetActiveSpecGroup = function()
		return group
	end,
}
-- NewTimer callbacks wait until the test runs them with FireTimers().
local timers = {}
C_Timer = {
	After = function(_, fn)
		fn()
	end,
	NewTimer = function(_, fn)
		local timer = { fn = fn }
		function timer.Cancel()
			timer.cancelled = true
		end
		timers[#timers + 1] = timer
		return timer
	end,
}
local function PendingTimers()
	local count = 0
	for _, timer in ipairs(timers) do
		if not timer.cancelled then
			count = count + 1
		end
	end
	return count
end
local function FireTimers()
	local pending = timers
	timers = {}
	for _, timer in ipairs(pending) do
		if not timer.cancelled then
			timer.fn()
		end
	end
end

local loaded = false
local active -- nil: Blizzard's starter layout
local layouts = { [3] = { name = "Heal" }, [4] = { name = "Tank" }, [7] = { name = "Other class", foreign = true } }
local calls = {}

local manager = {
	IsLoaded = function()
		return loaded
	end,
	GetActiveLayoutID = function()
		return active
	end,
	GetLayout = function(_, id)
		return layouts[id]
	end,
	CanActivateLayout = function(_, layout)
		return not layout.foreign
	end,
}
CooldownViewerSettings = {
	GetLayoutManager = function()
		return manager
	end,
	SetActiveLayoutByID = function(_, id)
		calls[#calls + 1] = "set " .. id
		active = id
	end,
	UseDefaultLayout = function()
		calls[#calls + 1] = "starter"
		active = nil
	end,
}

local reloads = 0
local combat = false
local queued = {}
local events = {}
local module
local ns = {
	config = {},
	T = function(english)
		return english
	end,
	RegisterModule = function(_, m)
		module = m
		return m
	end,
	RegisterEvent = function(event, fn)
		events[event] = fn
	end,
	RunAfterCombat = function(fn)
		if combat then
			queued[#queued + 1] = fn
		else
			fn()
		end
	end,
	SafeCall = function(fn, ...)
		fn(...)
		return true
	end,
	CreateCooldownProfileView = function() end,
	RequestLayoutReload = function(key)
		check(key == "cooldownProfile", "reload asked for the profile switch")
		reloads = reloads + 1
	end,
}
loadAddonFile("stevio-ui-layout/CooldownProfiles/Config.lua", ns)
loadAddonFile("stevio-ui-layout/CooldownProfiles/Profiles.lua", ns)
check(module and module.OnEnable, "the module registers")

-- Nothing picked yet: nothing switches.
loaded = true
module:OnEnable()
check(#calls == 0, "no pick, no switch")
check(StevioUILayoutCharacter.cooldownProfiles, "picks saved per character")

-- Profiles not read yet: waits for Blizzard's data.
loaded = false
ns.SetCooldownProfilePick(1, 3)
check(#calls == 0, "waits until Blizzard has read the profiles")
loaded = true
events.COOLDOWN_VIEWER_DATA_LOADED()
check(calls[1] == "set 3" and active == 3, "switched once the profiles are read")
check(reloads == 1, "a reload asked for after the switch")

-- Already active: nothing more.
events.PLAYER_ENTERING_WORLD()
check(#calls == 1, "already active profile isn't switched again")
check(reloads == 1, "no reload asked for without a switch")

-- A pick for the other group doesn't switch now; the group switch does.
ns.SetCooldownProfilePick(2, 4)
check(#calls == 1, "pick for the inactive group waits")
group = 2
events.ACTIVE_TALENT_GROUP_CHANGED("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
check(#calls == 1, "group switch waits for the new spells")
events.SPELLS_CHANGED()
events.TRAIT_CONFIG_UPDATED()
check(#calls == 1 and PendingTimers() == 1, "spell and talent updates restart the wait")
FireTimers()
check(calls[2] == "set 4", "group switch switches the profile once settled")
events.SPELLS_CHANGED()
check(PendingTimers() == 0, "spell updates outside a group switch don't start a wait")

-- In combat it waits until combat ends.
group = 1
combat = true
events.ACTIVE_TALENT_GROUP_CHANGED("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
FireTimers()
check(#calls == 2, "nothing switches in combat")
combat = false
for _, fn in ipairs(queued) do
	fn()
end
check(calls[3] == "set 3", "switched after combat")

-- The starter layout.
ns.SetCooldownProfilePick(1, 0)
check(calls[4] == "starter" and active == nil, "starter layout used")
check(reloads == 4, "a reload asked for after each switch")
ns.SetCooldownProfilePick(1, 0)
check(#calls == 4, "starter not used again while active")

-- Deleted, or another class's: left alone, the pick stays.
ns.SetCooldownProfilePick(1, 9)
ns.SetCooldownProfilePick(1, 7)
check(#calls == 4, "missing or foreign profile not switched to")
check(ns.CooldownProfilePick(1) == 7, "the pick stays")

-- "Don't switch".
ns.SetCooldownProfilePick(1, nil)
check(ns.CooldownProfilePick(1) == nil, "pick removed")

print("cooldown profiles tests passed")
