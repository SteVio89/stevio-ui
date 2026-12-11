-- Run with: lua tests/group_finder_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local GroupFinder
loadAddonFile("stevio-ui-tweaks/GroupFinder/GroupFinder.lua", {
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

-- The hooks are only set while the browser looks as expected.
local frame = { CategoryDropdown = {}, ActivityDropdown = {}, RefreshButton = {} }
check(GroupFinder.CanHook(frame), "expected browser")
check(not GroupFinder.CanHook(nil), "no browser")
check(not GroupFinder.CanHook({ CategoryDropdown = {}, ActivityDropdown = {} }), "changed browser")

-- The language search follows a search Blizzard just started, never its own.
local category = 2
local browser = {
	searching = true,
	CategoryDropdown = {
		GetValue = function()
			return category
		end,
	},
	ActivityDropdown = { selectedValues = {} },
}
local function Filtered(categoryID)
	return { categoryID * 10, categoryID * 10 + 1 }
end
local categoryID, activityIDs = GroupFinder.SearchArgs(browser, Filtered)
check(categoryID == 2, "category searched")
check(#activityIDs == 2 and activityIDs[1] == 20, "every activity of the category when none is picked")

browser.ActivityDropdown.selectedValues = { 7 }
categoryID, activityIDs = GroupFinder.SearchArgs(browser, Filtered)
check(categoryID == 2 and #activityIDs == 1 and activityIDs[1] == 7, "picked activities")

browser.searching = false
check(GroupFinder.SearchArgs(browser, Filtered) == nil, "no search when Blizzard started none")

browser.searching = true
category = 0
check(GroupFinder.SearchArgs(browser, Filtered) == nil, "no search without a category")
category = nil
check(GroupFinder.SearchArgs(browser, Filtered) == nil, "no search without a category value")

print("group finder tests passed")
