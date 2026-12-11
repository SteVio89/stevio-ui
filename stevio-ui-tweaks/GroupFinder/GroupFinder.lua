local ns = StevioUI

local GroupFinder = ns.RegisterModule("groupFinder", {})

-- Blizzard's group browser (Blizzard_GroupFinder_VanillaStyle) searches
-- without a language filter, which the server takes as the client's language:
-- a German client only sees German groups. When the player starts a search by
-- hand (search button, category, activity reset, an activity group ticked in
-- the activity dropdown), the same search is sent
-- again right after Blizzard's, allowing every language; the newer search's
-- results are the ones the list shows. The results carry no language, so they
-- cannot be told apart.
--
-- C_LFGList.Search is restricted: addon code may only call it during a click.
-- Blizzard also searches on its own (e.g. when the own listing changes); those
-- searches stay Blizzard's alone. Nothing of the browser is replaced or written
-- to: replacing LFGBrowse_DoSearch made every search addon code, the ones
-- without a click were blocked, and the browser's `searching` flag, set after
-- the blocked call, never cleared again (stevio-ui-108).

local BROWSER_ADDON = "Blizzard_GroupFinder_VanillaStyle"

-- The fields of the WowLocale structure C_LFGList.Search takes.
GroupFinder.LOCALES = { "enUS", "koKR", "frFR", "deDE", "zhCN", "zhTW", "esES", "esMX", "ruRU", "ptBR", "itIT" }

-- Testable without the game: a language filter allowing all of `locales`.
function GroupFinder.LanguageFilter(locales)
	local filter = {}
	for _, locale in ipairs(locales) do
		filter[locale] = true
	end
	return filter
end

-- Whether the browser still looks the way the hooks expect; if Blizzard
-- changes it, its own search stays alone.
function GroupFinder.CanHook(frame)
	return type(frame) == "table"
		and type(frame.CategoryDropdown) == "table"
		and type(frame.ActivityDropdown) == "table"
		and type(frame.RefreshButton) == "table"
end

-- What to search for after Blizzard's search: its category and activities, or
-- nil when Blizzard did not start a search (no category, or none in flight).
-- `filteredActivities` is LFGUtil_GetFilteredActivities.
function GroupFinder.SearchArgs(frame, filteredActivities)
	if not frame.searching then
		return nil
	end
	local categoryID = frame.CategoryDropdown:GetValue()
	if type(categoryID) ~= "number" or categoryID <= 0 then
		return nil
	end
	local activityIDs = frame.ActivityDropdown.selectedValues or {}
	if #activityIDs == 0 then
		activityIDs = filteredActivities(categoryID)
	end
	return categoryID, activityIDs
end

local function Hook()
	local frame = LFGBrowseFrame
	if not GroupFinder.CanHook(frame) then
		return
	end
	local languages = GroupFinder.LanguageFilter(GroupFinder.LOCALES)
	local function SearchEveryLanguage()
		local categoryID, activityIDs = GroupFinder.SearchArgs(frame, LFGUtil_GetFilteredActivities)
		if categoryID then
			C_LFGList.Search(categoryID, 0, 0, languages, false, nil, activityIDs)
		end
	end
	frame.RefreshButton:HookScript("OnClick", SearchEveryLanguage)
	local reset = frame.ActivityDropdown.ResetButton
	if type(reset) == "table" and reset.HookScript then
		reset:HookScript("OnClick", SearchEveryLanguage)
	end
	if type(LFGBrowseCategoryButton_OnClick) == "function" then
		hooksecurefunc("LFGBrowseCategoryButton_OnClick", SearchEveryLanguage)
	end
	-- Ticking an activity group searches from a local function of the
	-- dropdown's menu. The menu's response callbacks run after it, still
	-- inside the click; ticking a single activity starts no search, and
	-- SearchArgs then finds none in flight.
	if Menu and Menu.ModifyMenu then
		Menu.ModifyMenu("MENU_LFG_BROWSE_ACTIVITY", function(_, rootDescription)
			rootDescription:AddMenuResponseCallback(SearchEveryLanguage)
		end)
	end
end

function GroupFinder:OnEnable()
	EventUtil.ContinueOnAddOnLoaded(BROWSER_ADDON, Hook)
end
