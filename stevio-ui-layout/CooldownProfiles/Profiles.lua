local ns = StevioUI

local Profiles = ns.RegisterModule("cooldownProfiles", {})

-- Blizzard remembers the last Cooldown Manager profile per specialization
-- and switches on its own (CooldownViewerSettingsDataProvider's
-- SpecChangeUpdater). Forever has one specialization per class, so its two
-- talent groups share that memory and never switch. This switches to the
-- profile the player picked for the group (View.lua), the way Blizzard's
-- own dropdown does, which also saves the Cooldown Manager data. A #117
-- exception the player chose (tests/no_settings_writes_test.lua). As it sets
-- Blizzard's memory for the specialization too, Blizzard's own update after
-- the switch keeps the pick. A switch from addon code leaves the Cooldown
-- Manager bars tainted until a reload (#125), so it asks for one; after it
-- Blizzard starts with the picked profile and nothing needs switching.

-- The starter layout Blizzard's dropdown offers ("use the default layout").
local STARTER = 0

local function Saved()
	StevioUILayoutCharacter = StevioUILayoutCharacter or {}
	StevioUILayoutCharacter.cooldownProfiles = StevioUILayoutCharacter.cooldownProfiles or {}
	return StevioUILayoutCharacter.cooldownProfiles
end

-- Blizzard's layout manager, once it has read the profiles (after
-- VARIABLES_LOADED, PLAYER_ENTERING_WORLD and COOLDOWN_VIEWER_DATA_LOADED).
function ns.CooldownProfileManager()
	local settings = CooldownViewerSettings
	local manager = settings and settings:GetLayoutManager()
	if manager and manager:IsLoaded() then
		return manager
	end
end

-- The profile picked for talent group `group`: a layout id, STARTER, or nil
-- (no pick: the group is left alone).
function ns.CooldownProfilePick(group)
	return Saved()[group]
end

local function AskForReload()
	ns.RequestLayoutReload(
		"cooldownProfile",
		ns.T(
			"The Cooldown Manager switched to the profile of this talent group. Reload before the next fight, or its bars fail in combat.",
			"Der Cooldown-Manager hat zum Profil dieser Talentgruppe gewechselt. Lade vor dem nächsten Kampf neu, sonst versagen seine Leisten im Kampf."
		)
	)
end

local function Apply()
	local manager = ns.CooldownProfileManager()
	if not manager then
		return
	end
	local id = Saved()[C_SpecializationInfo.GetActiveSpecGroup()]
	if id == nil then
		return
	end
	if id == STARTER then
		if manager:GetActiveLayoutID() == nil then
			return
		end
		CooldownViewerSettings:UseDefaultLayout() -- allowed: tests/no_settings_writes_test.lua
		AskForReload()
	else
		local layout = manager:GetLayout(id)
		if not (layout and manager:CanActivateLayout(layout)) then
			-- Deleted since, or made for another class: the pick stays, in
			-- case it's a passing state, but nothing is switched.
			return
		end
		if manager:GetActiveLayoutID() == id then
			return
		end
		CooldownViewerSettings:SetActiveLayoutByID(id) -- allowed: tests/no_settings_writes_test.lua
		AskForReload()
	end
end

local function ApplySafe()
	ns.SafeCall(Apply)
end

-- Out of combat: the Cooldown Manager bars rebuild, and they handle secret
-- aura data in combat.
local function ApplySoon()
	ns.RunAfterCombat(ApplySafe)
end

function ns.SetCooldownProfilePick(group, id)
	Saved()[group] = id
	if group == C_SpecializationInfo.GetActiveSpecGroup() then
		ApplySoon()
	end
end

-- A talent group switch isn't done when ACTIVE_TALENT_GROUP_CHANGED fires:
-- the new group's spells and talents arrive just after it. Switching right
-- away made Blizzard build the bars from the old spell list, so some icons
-- were missing until a reload. So the switch waits until the spell and
-- talent updates have been quiet for a moment.
local SETTLE_SECONDS = 1
local settleTimer

local function ApplyWhenSettled()
	if settleTimer then
		settleTimer:Cancel()
	end
	settleTimer = C_Timer.NewTimer(SETTLE_SECONDS, function()
		settleTimer = nil
		ApplySoon()
	end)
end

local function OnSpellsOrTalentsChanged()
	if settleTimer then
		ApplyWhenSettled()
	end
end

function Profiles:OnEnable()
	ns.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", ApplyWhenSettled)
	ns.RegisterEvent("SPELLS_CHANGED", OnSpellsOrTalentsChanged)
	ns.RegisterEvent("TRAIT_CONFIG_UPDATED", OnSpellsOrTalentsChanged)
	-- At login Blizzard picks the profile last used, maybe in the other
	-- group. Its manager reads the profiles a moment after these events.
	local function ApplyNextFrame()
		C_Timer.After(0, ApplySoon)
	end
	ns.RegisterEvent("PLAYER_ENTERING_WORLD", ApplyNextFrame)
	ns.RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED", ApplyNextFrame)
	ApplySoon()
	ns.CreateCooldownProfileView()
end
