local ns = StevioUI

-- Under Blizzard's Cooldown Manager window, where the profiles are made: one
-- dropdown per talent group to pick the profile it switches to. Our own
-- frames, only hung onto Blizzard's window; nothing of Blizzard's changes.

local STARTER = 0
-- The dropdowns' value for "no pick" (nil can't be a radio's value).
local NONE = -1

local GROUPS = {
	{ group = 1, label = ns.T("Primary talents", "Primäre Talente") },
	{ group = 2, label = ns.T("Secondary talents", "Sekundäre Talente") },
}

local holder
local rows = {}

local function Refresh()
	local active = C_SpecializationInfo.GetActiveSpecGroup()
	for _, row in ipairs(rows) do
		local color = row.group == active and NORMAL_FONT_COLOR or GRAY_FONT_COLOR
		row.label:SetTextColor(color:GetRGB())
		row.dropdown:GenerateMenu()
	end
end

local function SetupMenu(row)
	local function IsSelected(value)
		return (ns.CooldownProfilePick(row.group) or NONE) == value
	end
	local function SetSelected(value)
		ns.SetCooldownProfilePick(row.group, value ~= NONE and value or nil)
		Refresh()
	end
	row.dropdown:SetupMenu(function(_, rootDescription)
		rootDescription:CreateRadio(ns.T("Don't switch", "Nicht wechseln"), IsSelected, SetSelected, NONE)
		local manager = ns.CooldownProfileManager()
		if not manager then
			return
		end
		local layouts = {}
		for id, layout in manager:EnumerateLayouts() do
			if manager:CanActivateLayout(layout) then
				layouts[#layouts + 1] = { id = id, name = manager:GetLayoutName(layout) }
			end
		end
		table.sort(layouts, function(a, b)
			return a.id < b.id
		end)
		for _, layout in ipairs(layouts) do
			rootDescription:CreateRadio(layout.name, IsSelected, SetSelected, layout.id)
		end
		rootDescription:CreateRadio(COOLDOWN_VIEWER_SETTINGS_USE_STARTER_LAYOUT, IsSelected, SetSelected, STARTER)
	end)
end

local function Build()
	holder = CreateFrame("Frame", nil, CooldownViewerSettings)
	holder:SetPoint("TOPLEFT", CooldownViewerSettings, "BOTTOMLEFT", 0, -4)
	holder:SetPoint("TOPRIGHT", CooldownViewerSettings, "BOTTOMRIGHT", 0, -4)
	holder:SetHeight(#GROUPS * 30 + 10)
	ns.CreatePanel(holder)

	for index, entry in ipairs(GROUPS) do
		local row = { group = entry.group }
		row.label = ns.CreateFontString(holder, 12)
		row.label:SetText(entry.label)
		row.label:SetPoint("TOPLEFT", 10, -10 - (index - 1) * 30)
		row.dropdown = CreateFrame("DropdownButton", nil, holder, "WowStyle1DropdownTemplate")
		row.dropdown:SetWidth(200)
		row.dropdown:SetPoint("RIGHT", holder, "TOPRIGHT", -8, -16 - (index - 1) * 30)
		SetupMenu(row)
		rows[#rows + 1] = row
	end

	holder:SetScript("OnShow", Refresh)
	Refresh()
end

-- Called by Profiles.lua once the module is on.
function ns.CreateCooldownProfileView()
	if holder or not CooldownViewerSettings then
		return
	end
	Build()
	ns.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", function()
		if holder:IsVisible() then
			Refresh()
		end
	end)
end
