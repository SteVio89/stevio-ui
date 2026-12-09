local addonName, ns = ...

-- The backup of the player's own settings and /sui restore handing it back.

local Model = ns.SettingsModel

-- The account's bindings while this character uses character bindings:
-- applying the profile saves it to the account set (Settings.lua), so the
-- account's own keys are overwritten too and need a backup of their own
-- (#162). The account set is loaded to read it, then the character's again.
-- Not in combat, where the bindings can't be switched.
local function CaptureAccountBindings()
	if GetCurrentBindingSet() ~= Enum.BindingSet.Character or InCombatLockdown() then
		return nil
	end
	LoadBindings(Enum.BindingSet.Account)
	local bindings = ns.BoundKeys()
	LoadBindings(Enum.BindingSet.Character)
	return bindings
end

-- Taken once when the player agrees to the takeover, so /sui restore can hand
-- back what the profile overwrote. It holds every CVar, so CVars added to the
-- profile later can be handed back too.
function ns.CaptureBackup()
	local backup = {
		time = time(),
		actionBars = ns.CurrentActionBarToggles(),
		bindings = (ns.BoundKeys()),
		bindingSet = GetCurrentBindingSet(),
		cvars = {},
		editModeLayout = ns.GetActiveEditModeLayout(),
	}
	backup.accountBindings = CaptureAccountBindings()
	ns.ForEachCVar(function(name, value)
		backup.cvars[name] = value
	end)
	return backup
end

-- Only the CVars stevio-ui manages (profile and overrides) go back, so
-- settings stevio-ui never touched stay. Backups from before the full snapshot
-- lack CVars the profile gained since; those go back to the default.
local function RestoreCVars(apply, backupCVars)
	apply.CVars(Model.RestoreCVarValues(apply.EffectiveCVars(), backupCVars or {}, C_CVar.GetCVarDefault))
end

-- The account's bindings first, then the character's: each is saved to its
-- own set, and the character ends up on the set it used before.
local function RestoreBindings(apply, backup)
	if backup.accountBindings then
		apply.Bindings(backup.accountBindings, Enum.BindingSet.Account)
	end
	apply.Bindings(backup.bindings, backup.bindingSet)
end

-- `apply` holds Settings.lua's ActionBars, CVars, Bindings and EffectiveCVars,
-- so the backup goes back the same way the profile goes in.
function ns.RestoreBackup(apply)
	local backup = StevioUIState and StevioUIState.backup
	if not backup then
		ns.Print(ns.T("No backup found.", "Keine Sicherung vorhanden."))
		return
	end
	apply.ActionBars(backup.actionBars)
	RestoreCVars(apply, backup.cvars)
	RestoreBindings(apply, backup)
	ns.RestoreEditModeLayout(backup.editModeLayout)
	-- Forgetting the consent makes a later re-enable ask again and take a fresh backup.
	StevioUIState = nil
	C_AddOns.DisableAddOn(addonName)
	ReloadUI()
end
