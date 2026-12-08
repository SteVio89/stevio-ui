local _, ns = ...

local GroupFinder = ns.RegisterModule("groupFinder", {})

-- Blizzard's group browser (Blizzard_GroupFinder_VanillaStyle) searches
-- without a language filter, which the server takes as the client's language:
-- a German client only sees German groups. Every search of the browser (search
-- button, activity filter, own listing) goes through the global
-- LFGBrowse_DoSearch, so that is replaced by the same search allowing every
-- language. The list itself stays Blizzard's. The results carry no language,
-- so they cannot be told apart.
--
-- Replacing a Blizzard global taints what it touches (LFGBrowseFrame.searching);
-- the browser's own actions are not protected, so this is accepted.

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

-- Whether the browser still looks the way the replacement expects; if
-- Blizzard changes it, its own search stays.
function GroupFinder.CanReplace(frame, doSearch)
	return type(doSearch) == "function"
		and type(frame) == "table"
		and type(frame.CategoryDropdown) == "table"
		and type(frame.ActivityDropdown) == "table"
		and type(frame.UpdateResults) == "function"
end

-- Blizzard's LFGBrowse_DoSearch with every language instead of none.
local function DoSearch(languages)
	local frame = LFGBrowseFrame
	if frame.searching then
		return
	end
	local categoryID = frame.CategoryDropdown:GetValue()
	if not categoryID or categoryID <= 0 then
		return
	end
	local activityIDs = frame.ActivityDropdown.selectedValues or {}
	if #activityIDs == 0 then
		activityIDs = LFGUtil_GetFilteredActivities(categoryID)
	end
	C_LFGList.Search(categoryID, 0, 0, languages, false, nil, activityIDs)
	frame.searching = true
	frame.searchFailed = false
	frame:UpdateResults()
end

local function Replace()
	if not GroupFinder.CanReplace(LFGBrowseFrame, LFGBrowse_DoSearch) then
		return
	end
	local languages = GroupFinder.LanguageFilter(GroupFinder.LOCALES)
	LFGBrowse_DoSearch = function()
		DoSearch(languages)
	end
end

function GroupFinder:OnEnable()
	EventUtil.ContinueOnAddOnLoaded(BROWSER_ADDON, Replace)
end
