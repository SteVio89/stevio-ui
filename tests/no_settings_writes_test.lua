-- Run with: lua tests/no_settings_writes_test.lua  (from the repo root)
-- The player sets up the game with Blizzard's own tools (#117): the addon
-- never writes game settings (CVars), saved keybindings or Edit Mode layouts.
-- Its keys are override bindings, which last only for the session and are
-- never saved. A call to any of these in the addon code fails here.
--
-- The exceptions, each the player's choice; only these exact lines pass:
-- - AutoPushSpellToActionBar, which the client offers no option for
--   (stevio-ui-tweaks/AutoPush);
-- - the Cooldown Manager profile switched with the talent group (#122,
--   stevio-ui-layout/CooldownProfiles);
-- - the Edit Mode layout "stevio-ui" written from code, the player's own
--   layouts untouched (#122, stevio-ui-layout/Layout).
local check, _, fake = dofile("tests/helpers.lua")

-- Lua patterns of calls that change what the player set up.
local FORBIDDEN = {
	{ "SetCVar%s*%(", "a CVar" },
	{ "SetCVarToDefault", "a CVar" },
	{ "ResetTestCVars", "CVars" },
	{ "ConsoleExec", "a console command (CVars)" },
	{ "SetConsoleKey", "the console key" },
	-- SetBinding, SetBindingClick, SetBindingSpell, ...; override bindings are fine.
	{ "%f[%w_]SetBinding%w*%s*%(", "a saved keybinding" },
	{ "SaveBindings", "the saved keybindings" },
	{ "LoadBindings", "the keybinding set" },
	{ "C_EditMode%.Save", "an Edit Mode layout" },
	{ "C_EditMode%.SetActive", "the active Edit Mode layout" },
	{ "C_EditMode%.OnLayout", "an Edit Mode layout" },
	{ "C_EditMode%.Set", "an Edit Mode setting" },
	{ "SetActionBarToggles", "the shown action bars" },
	-- The Cooldown Manager's profiles (Blizzard_CooldownViewer): switching
	-- one saves them all (C_CooldownViewer.SetLayoutData).
	{ "C_CooldownViewer%.Set", "the Cooldown Manager's profiles" },
	{ "SetActiveLayoutByID", "the active Cooldown Manager profile" },
	{ "UseDefaultLayout", "the active Cooldown Manager profile" },
	-- Blizzard's zone map toggle saves its shown state in a CVar.
	{ "BattlefieldMap_ToggleUI", "a CVar (showBattlefieldMinimap)" },
	{ "BattlefieldMapFrame:Toggle", "a CVar (showBattlefieldMinimap)" },
}

local ALLOWED = {
	["stevio-ui-tweaks/AutoPush/AutoPush.lua"] = {
		'C_CVar.SetCVar(CVAR, "0") -- allowed: tests/no_settings_writes_test.lua',
	},
	["stevio-ui-layout/Layout/Layout.lua"] = {
		"C_EditMode.SaveLayouts({ layouts = allLayouts, activeLayout = activeIndex }) -- allowed: tests/no_settings_writes_test.lua",
		"C_EditMode.OnLayoutAdded(activeIndex, true, false) -- allowed: tests/no_settings_writes_test.lua",
		"C_EditMode.SetActiveLayout(1) -- allowed: tests/no_settings_writes_test.lua",
		"C_EditMode.SetActiveLayout(activeIndex) -- allowed: tests/no_settings_writes_test.lua",
	},
	["stevio-ui-layout/CooldownProfiles/Profiles.lua"] = {
		"CooldownViewerSettings:UseDefaultLayout() -- allowed: tests/no_settings_writes_test.lua",
		"CooldownViewerSettings:SetActiveLayoutByID(id) -- allowed: tests/no_settings_writes_test.lua",
	},
}

local function IsAllowed(path, line)
	local trimmed = line:match("^%s*(.-)%s*$")
	for _, allowed in ipairs(ALLOWED[path] or {}) do
		if trimmed == allowed then
			return true
		end
	end
	return false
end

local files = fake.Lines("git ls-files 'stevio-ui*/*.lua' 'stevio-ui*/*.xml'")
check(#files > 0, "found the addon code (run from the repo root)")

local found = {}
for _, path in ipairs(files) do
	local number = 0
	for line in fake.Read(path):gmatch("[^\n]*") do
		number = number + 1
		local code = line:gsub("%-%-.*$", "")
		if IsAllowed(path, line) then
			code = ""
		end
		for _, forbidden in ipairs(FORBIDDEN) do
			if code:find(forbidden[1]) then
				found[#found + 1] = ("%s:%d writes %s"):format(path, number, forbidden[2])
			end
		end
	end
end
check(#found == 0, "the addon writes the player's settings:\n" .. table.concat(found, "\n"))

-- The patterns themselves find what they should, and leave override bindings alone.
local function Matches(code)
	for _, forbidden in ipairs(FORBIDDEN) do
		if code:find(forbidden[1]) then
			return true
		end
	end
	return false
end
check(Matches('SetCVar("rotateMinimap", "0")'), "SetCVar found")
check(Matches("C_CVar.SetCVar(name, value)"), "C_CVar.SetCVar found")
check(Matches('SetBinding("F", "JUMP")'), "SetBinding found")
check(Matches("SetBindingClick(key, button)"), "SetBindingClick found")
check(Matches("C_EditMode.SaveLayouts(layouts)"), "SaveLayouts found")
check(not Matches("SetOverrideBindingClick(owner, false, key, button)"), "override bindings allowed")
check(not Matches("ClearOverrideBindings(owner)"), "clearing override bindings allowed")
check(not Matches("GetCVar(name)"), "reading a CVar allowed")
check(Matches("CooldownViewerSettings:SetActiveLayoutByID(id)"), "Cooldown Manager profile switch found")
check(Matches("C_CooldownViewer.SetLayoutData(data)"), "Cooldown Manager save found")
check(not Matches("manager:GetActiveLayoutID()"), "reading the active profile allowed")

-- Every allowed line is still in its file: a stale entry would let a
-- changed write through unnoticed elsewhere.
for path, lines in pairs(ALLOWED) do
	local code = fake.Read(path)
	for _, allowed in ipairs(lines) do
		local present = false
		for line in code:gmatch("[^\n]*") do
			if line:match("^%s*(.-)%s*$") == allowed then
				present = true
			end
		end
		check(present, path .. " still has the allowed line: " .. allowed)
	end
end

print("no settings writes tests passed")
