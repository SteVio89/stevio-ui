-- Run with: lua tests/group_finder_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local GroupFinder
loadAddonFile("Modules/GroupFinder/GroupFinder.lua", {
	config = { groupFinder = {} },
	RegisterModule = function(_, module)
		GroupFinder = module
		return module
	end,
})

-- The language filter allows every locale of the WowLocale structure.
local filter = GroupFinder.LanguageFilter(GroupFinder.LOCALES)
local count = 0
for locale, allowed in pairs(filter) do
	check(allowed == true, "allowed: " .. locale)
	count = count + 1
end
check(count == 11, "every locale")
check(filter.deDE and filter.enUS and filter.frFR and filter.ruRU, "common locales")
check(next(GroupFinder.LanguageFilter({})) == nil, "no locales")

-- The search is only replaced while the browser looks as expected.
local frame = { CategoryDropdown = {}, ActivityDropdown = {}, UpdateResults = function() end }
local function Search() end
check(GroupFinder.CanReplace(frame, Search), "expected browser")
check(not GroupFinder.CanReplace(nil, Search), "no browser")
check(not GroupFinder.CanReplace(frame, nil), "no search")
check(not GroupFinder.CanReplace({ CategoryDropdown = {}, UpdateResults = Search }, Search), "changed browser")

print("group finder tests passed")
