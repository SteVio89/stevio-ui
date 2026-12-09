local _, ns = ...

local config = ns.config.settings
local Model = ns.SettingsModel

local SettingsModule = ns.RegisterModule("settings", {})

-- Set while stevio-ui itself changes CVars or bindings, so those changes
-- aren't taken for the player's own (see the capture below).
local applying = false

-- The profile with the options panel's overrides (StevioUIConfig) on top.
local function EffectiveBindings()
	return ns.Overrides.Merge(config.profile.bindings or {}, StevioUIConfig.bindings)
end

-- With mirrorRaidCVars the raid variants take their base CVar's value.
local function EffectiveCVars()
	local cvars = ns.Overrides.Merge(config.profile.cvars or {}, StevioUIConfig.cvars)
	if config.mirrorRaidCVars then
		cvars = ns.CVarInfo.Mirror(cvars)
	end
	return cvars
end

local function ApplyActionBars(toggles)
	local current = ns.CurrentActionBarToggles()
	for index, enabled in ipairs(toggles) do
		-- A bar the client doesn't report counts as off.
		if (not not current[index]) ~= enabled then
			SetActionBarToggles(unpack(toggles))
			return true
		end
	end
	return false
end

-- Runs `fn` with `applying` set; an error inside still resets it, so one bad
-- value can't stop the capture for the rest of the session.
local function Applying(fn, ...)
	applying = true
	local ok, result = ns.SafeCall(fn, ...)
	applying = false
	if not ok then
		return false
	end
	return result
end

-- Returns whether a CVar changed, and the names of those that did.
local function ApplyCVars(cvars)
	local names = {}
	local changed = Applying(function()
		for name, value in pairs(cvars) do
			if not Model.SameCVarValue(GetCVar(name), value) then
				SetCVar(name, value)
				names[#names + 1] = name
			end
		end
		return #names > 0
	end)
	table.sort(names)
	return changed, names
end

-- Strict: every key not bound in the profile gets unbound, so a fresh client
-- ends up with exactly the bindings in code.
local function ApplyBindingsNow(bindings, bindingSet)
	bindingSet = bindingSet or Enum.BindingSet.Account
	local boundKeys = {}
	for index = 1, GetNumBindings() do
		for _, key in ipairs(ns.GetBindingKeys(index)) do
			boundKeys[#boundKeys + 1] = key
		end
	end
	local unbind, bind = Model.BindingChanges(boundKeys, GetBindingAction, bindings)
	for _, key in ipairs(unbind) do
		SetBinding(key)
	end
	for _, entry in ipairs(bind) do
		SetBinding(entry.key, entry.command)
	end
	local changed = #unbind > 0 or #bind > 0
	if changed or GetCurrentBindingSet() ~= bindingSet then
		SaveBindings(bindingSet)
	end
	return changed
end

local function ApplyBindings(bindings, bindingSet)
	return Applying(function()
		return ApplyBindingsNow(bindings, bindingSet)
	end)
end

-- /sui restore; a single function, so a restore asked for twice in combat runs once.
local function Restore()
	ns.RestoreBackup({
		ActionBars = ApplyActionBars,
		CVars = ApplyCVars,
		Bindings = ApplyBindings,
		EffectiveCVars = EffectiveCVars,
	})
end

-- Changes are only taken for the player's own once the profile is in place.
local profileApplied = false

local function ApplyProfile()
	local profile = config.profile
	local changed = {}
	if profile.actionBars and ApplyActionBars(profile.actionBars) then
		changed[#changed + 1] = ns.T("action bars", "Aktionsleisten")
	end
	if profile.cvars then
		local cvarsChanged, names = ApplyCVars(EffectiveCVars())
		if cvarsChanged then
			-- Named, so a CVar the client keeps resetting shows up.
			changed[#changed + 1] = ("%s: %s"):format(ns.T("settings", "Einstellungen"), table.concat(names, ", "))
		end
	end
	if profile.bindings and ApplyBindings(EffectiveBindings()) then
		changed[#changed + 1] = ns.T("key bindings", "Tastenbelegung")
	end
	profileApplied = true
	-- Shown on the settings window's profile page.
	if StevioUIState then
		StevioUIState.lastApplied = time()
	end
	if #changed > 0 then
		-- Nobody asked for it, so it doesn't open the chat (ns.Notify).
		ns.Notify(ns.T("Profile applied (%s).", "Profil angewendet (%s)."):format(table.concat(changed, "; ")))
	end
end

-- Capture: a binding or CVar the player changes anywhere (Blizzard's
-- Keybindings and Options menus, other addons) becomes an override instead of
-- being reverted at the next login. Client-state CVars (config.ignoredCVars)
-- and CVars the player can't set are left out.
-- Profile keys whose command isn't there this session (an addon turned off)
-- count as unchanged, so they aren't saved as removed.
local function CurrentBindings()
	local current, commands = ns.BoundKeys()
	return Model.AddUnknownProfileBindings(current, commands, config.profile.bindings)
end

local function OnBindingsChanged()
	if applying or not profileApplied or not config.profile.bindings then
		return
	end
	StevioUIConfig.bindings = ns.Overrides.Diff(config.profile.bindings, CurrentBindings())
end

-- CVar names are case-insensitive; the profile's or override's spelling wins.
function ns.KnownCVarName(name)
	return Model.KnownCVarName(name, { config.profile.cvars or {}, StevioUIConfig.cvars })
end

local function OnCVarChanged(_, name)
	if applying or not profileApplied or not config.profile.cvars or not name or ns.IsIgnoredCVar(name) then
		return
	end
	local value, defaultValue = ns.SettableCVar(name)
	if value == nil then
		return
	end
	name = ns.KnownCVarName(name)
	-- A raid variant (Blizzard's raid graphics) follows its base while
	-- mirroring: an override of it would never take effect (#161).
	local managed = ns.Overrides.Merge(config.profile.cvars, StevioUIConfig.cvars)
	if config.mirrorRaidCVars and ns.CVarInfo.RaidBase(name, managed) then
		return
	end
	StevioUIConfig.cvars[name] = Model.CVarOverrideFor(value, defaultValue, config.profile.cvars[name])
end

-- Applies the effective bindings and CVars right away (out of combat), after
-- the options panel changed an override; `cvarName` is first set to `cvarValue`
-- (a CVar that stopped being managed, back to its default).
function ns.ApplyOverridesNow(cvarName, cvarValue)
	ns.RunAfterCombat(function()
		if cvarName and cvarValue then
			Applying(SetCVar, cvarName, cvarValue)
		end
		if config.profile.cvars then
			ApplyCVars(EffectiveCVars())
		end
		if config.profile.bindings then
			ApplyBindings(EffectiveBindings())
		end
	end)
end

ns.RegisterEvent("UPDATE_BINDINGS", OnBindingsChanged)
ns.RegisterEvent("CVAR_UPDATE", OnCVarChanged)

-- Bindings and account CVars arrive from the server around login; by the
-- first PLAYER_ENTERING_WORLD both are in place. The module only enables after
-- the player has agreed to the takeover.
local enabled, enteredWorld, applied = false, false, false

local function TryApply()
	if applied or not enabled or not enteredWorld then
		return
	end
	applied = true
	ns.RunAfterCombat(ApplyProfile)
end

local function OnEnteringWorld()
	ns.UnregisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)
	enteredWorld = true
	TryApply()
end
ns.RegisterEvent("PLAYER_ENTERING_WORLD", OnEnteringWorld)

function SettingsModule:OnEnable()
	-- An override of a CVar that is ignored now (one a module sets itself)
	-- would otherwise be applied, and reported, on every login.
	Model.RemoveIgnoredCVars(StevioUIConfig.cvars, config.ignoredCVars)
	-- Raid variants captured before #161 while mirroring: they never took
	-- effect and the graphics page can't show them.
	if config.mirrorRaidCVars then
		ns.CVarInfo.RemoveMirroredVariants(
			StevioUIConfig.cvars,
			ns.Overrides.Merge(config.profile.cvars or {}, StevioUIConfig.cvars)
		)
	end
	enabled = true
	TryApply()

	if config.consoleKey then
		SetConsoleKey(config.consoleKey)
	end

	ns.RegisterSlashCommand("export", function()
		local text = ns.BuildProfileExport()
		StevioUIExport = text
		ns.ShowTextWindow(text)
	end)
	ns.RegisterSlashCommand("apply", function()
		ns.RunAfterCombat(ApplyProfile)
	end)
	ns.RegisterSlashCommand("restore", function()
		ns.RunAfterCombat(Restore)
	end)

	-- Last, so a failing settings window can't take /sui restore down with
	-- it; the window itself is only built when it is first opened.
	ns.SafeCall(ns.SetupOptionsPanel)
end
