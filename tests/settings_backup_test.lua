-- Run with: lua tests/settings_backup_test.lua  (from the repo root)
-- Modules/Settings/Backup.lua: the backup taken at the takeover and
-- /sui restore handing it back (#211), with the client faked.
local check, loadAddonFile = dofile("tests/helpers.lua")

local calls = {}
local function Call(text)
	calls[#calls + 1] = text
end

_G.Enum = { BindingSet = { Account = 1, Character = 2 } }
local currentSet, loadedSet, inCombat = 1, 1, false
local bindingsOf = {
	[1] = { W = "MOVEFORWARD", F = "ACCOUNT_THING" },
	[2] = { W = "MOVEFORWARD", G = "CHARACTER_THING" },
}
_G.time = function()
	return 500
end
_G.GetCurrentBindingSet = function()
	return currentSet
end
_G.LoadBindings = function(set)
	loadedSet = set
	Call("load " .. set)
end
_G.InCombatLockdown = function()
	return inCombat
end
_G.C_CVar = {
	GetCVarDefault = function(name)
		return name == "newCVar" and "0" or nil
	end,
}
_G.C_AddOns = {
	DisableAddOn = function(name)
		Call("disable " .. name)
	end,
}
_G.ReloadUI = function()
	Call("reload")
end

local printed = {}
local ns = {
	T = function(english)
		return english
	end,
	Print = function(text)
		printed[#printed + 1] = text
	end,
	CurrentActionBarToggles = function()
		return { true, false }
	end,
	BoundKeys = function()
		local copy = {}
		for key, command in pairs(bindingsOf[loadedSet]) do
			copy[key] = command
		end
		return copy, {}
	end,
	GetActiveEditModeLayout = function()
		return "Modern"
	end,
	ForEachCVar = function(fn)
		fn("farclip", "3000")
		fn("graphicsQuality", "4")
		fn("unmanagedCVar", "7")
	end,
	RestoreEditModeLayout = function(layout)
		Call("layout " .. tostring(layout))
	end,
}
loadAddonFile("Modules/Settings/Model.lua", ns)
loadAddonFile("Modules/Settings/Backup.lua", ns)

-- Taking the backup: every CVar, the bindings in use and their set, the
-- action bars and the Edit Mode layout.
local backup = ns.CaptureBackup()
check(backup.time == 500 and backup.actionBars[1] == true and backup.editModeLayout == "Modern", "parts")
check(backup.cvars.farclip == "3000" and backup.cvars.unmanagedCVar == "7", "every CVar")
check(backup.bindings.F == "ACCOUNT_THING" and backup.bindingSet == 1, "account bindings")
check(backup.accountBindings == nil and #calls == 0, "no second set for account bindings")
print("capture ok")

-- #162: with character bindings the account's are taken too, and the
-- character's are loaded again.
currentSet, loadedSet = 2, 2
backup = ns.CaptureBackup()
check(backup.bindingSet == 2 and backup.bindings.G == "CHARACTER_THING", "character bindings")
check(backup.accountBindings and backup.accountBindings.F == "ACCOUNT_THING", "account bindings as well")
check(loadedSet == 2 and table.concat(calls, ",") == "load 1,load 2", "back on the character's")
-- Not in combat, where the sets can't be switched.
calls, inCombat = {}, true
backup = ns.CaptureBackup()
check(backup.accountBindings == nil and #calls == 0, "not in combat")
inCombat = false
print("capture character ok")

-- A fake of Settings.lua's apply functions, recording what is restored.
local function Apply(managed)
	return {
		ActionBars = function(toggles)
			Call("bars " .. tostring(toggles[1]))
		end,
		CVars = function(values)
			local names = {}
			for name, value in pairs(values) do
				names[#names + 1] = name .. "=" .. tostring(value)
			end
			table.sort(names)
			Call("cvars " .. table.concat(names, ","))
		end,
		Bindings = function(bindings, set)
			local keys = {}
			for key in pairs(bindings) do
				keys[#keys + 1] = key
			end
			table.sort(keys)
			Call(("bindings %s %s"):format(tostring(set), table.concat(keys, "")))
		end,
		EffectiveCVars = function()
			return managed
		end,
	}
end

-- No backup: says so and changes nothing.
calls, _G.StevioUIState = {}, { consented = true }
ns.RestoreBackup(Apply({}))
check(#calls == 0 and #printed == 1 and printed[1]:find("No backup"), "nothing without a backup")
print("no backup ok")

-- Restoring: managed CVars get the backup's value or (missing from an older
-- backup) the default; unmanaged ones stay; bindings into their set; the
-- addon is disabled and the UI reloaded last.
calls = {}
_G.StevioUIState = {
	consented = true,
	backup = {
		actionBars = { true },
		cvars = { farclip = "3000", unmanagedCVar = "7" },
		bindings = { W = "MOVEFORWARD" },
		bindingSet = 1,
		editModeLayout = "Modern",
	},
}
ns.RestoreBackup(Apply({ farclip = "6000", newCVar = "1" }))
check(calls[1] == "bars true", "action bars first")
check(calls[2] == "cvars farclip=3000,newCVar=0", "managed CVars only: " .. calls[2])
check(calls[3] == "bindings 1 W", "bindings into their set")
check(calls[4] == "layout Modern", "edit mode layout")
check(calls[5] == "disable stevio-ui" and calls[6] == "reload" and #calls == 6, "disabled, then reloaded")
check(StevioUIState == nil, "consent forgotten")
print("restore ok")

-- #162: the account's bindings first, then the character's into their set.
calls = {}
_G.StevioUIState = {
	backup = {
		actionBars = {},
		cvars = {},
		bindings = { G = "CHARACTER_THING" },
		bindingSet = 2,
		accountBindings = { F = "ACCOUNT_THING" },
	},
}
ns.RestoreBackup(Apply({}))
check(calls[3] == "bindings 1 F" and calls[4] == "bindings 2 G", "account, then character")
print("restore character ok")

print("settings backup tests passed")
