-- Run with: lua tests/aura_filter_test.lua  (from the repo root)
-- Aura filters (editable in the options panel) are checked the way Blizzard's
-- aura containers check them, and the shipped ones pass.
local check, loadAddonFile = dofile("tests/helpers.lua")

-- AuraUtil.AuraFilters and IsValidFilterString as in
-- Blizzard_FrameXMLUtil/AuraUtil.lua.
local tokens = {}
for _, token in ipairs({
	"HELPFUL",
	"HARMFUL",
	"PLAYER",
	"RAID",
	"CANCELABLE",
	"INCLUDE_NAME_PLATE_ONLY",
	"MAW",
	"EXTERNAL_DEFENSIVE",
	"CROWD_CONTROL",
	"RAID_IN_COMBAT",
	"RAID_PLAYER_DISPELLABLE",
	"BIG_DEFENSIVE",
	"IMPORTANT",
	"DISPELLABLE",
}) do
	tokens[token] = true
end
_G.AuraUtil = {
	IsValidFilterString = function(filter)
		for component in filter:gmatch("[^| ]*") do
			local negated = component:sub(1, 1) == "!"
			if negated then
				component = component:sub(2)
			end
			if negated and component == "" then
				return false, "bare !"
			end
			if component ~= "" and not tokens[component] then
				return false, "unknown " .. component
			end
		end
		return true
	end,
}
_G.CreateFrame = function()
	return { Hide = function() end }
end

local ns = loadAddonFile("Core/Util.lua", { config = { style = {} } })

check(ns.IsValidAuraFilter("HARMFUL|PLAYER"), "plain filter")
check(ns.IsValidAuraFilter("HARMFUL|!RAID"), "negated component")
check(not ns.IsValidAuraFilter("HARMFUL|RAD"), "typo")
check(not ns.IsValidAuraFilter("HARMFUL|!"), "bare negation")
check(not ns.IsValidAuraFilter(nil), "no filter")
print("filter check ok")

-- The shipped filters.
local config = {}
loadAddonFile("Modules/Group/Config.lua", { config = config })
loadAddonFile("Modules/Units/Config.lua", { config = config })
local shipped = {
	config.group.ownAuraFilter,
	config.group.dispellableFilter,
	config.group.otherFilter,
	config.units.targetAuras.filter,
	config.units.targetBuffs.filter,
}
for i, filter in ipairs(shipped) do
	check(ns.IsValidAuraFilter(filter), ("shipped filter %d: %s"):format(i, tostring(filter)))
end
print("shipped filters ok")

-- The container gets the row wrap and the spacing between rows; without a
-- line size (group cells) it never wraps.
do
	_G.AnchorUtil = { FlowDirection = { Right = 1, Down = -1, Up = 1 } }
	local function Container()
		local calls = {}
		local container = setmetatable({ calls = calls }, {
			__index = function(_, method)
				return function(_, ...)
					calls[method] = { ... }
				end
			end,
		})
		return container
	end
	local created, template
	_G.CreateFrame = function(_, _, _, inherits)
		created, template = Container(), inherits
		return created
	end
	local function Create(extra)
		local options = {
			place = function() end,
			flowAnchor = "BOTTOMLEFT",
			growth = 1,
			key = "buffs",
			filter = "HELPFUL",
			max = 16,
			spacing = 2,
		}
		for key, value in pairs(extra) do
			options[key] = value
		end
		ns.CreateAuraContainer({}, options)
		return created.calls
	end
	local calls = Create({ wrap = 1, maxLineSize = 160 })
	check(calls.SetFlowLayoutMaximumLineSize[1] == 160, "line size set")
	check(calls.SetFlowLayoutGrowthDirection[2] == 1, "rows grow up")
	local group = calls.AddAuraGroup[3]
	check(group.layout.elementSpacing == 2 and group.layout.lineSpacing == 2, "rows as far apart as icons")
	calls = Create({})
	check(calls.SetFlowLayoutMaximumLineSize == nil, "no line size: one row")
	check(calls.SetFlowLayoutGrowthDirection[2] == -1, "wraps down by default")
	check(template == "CustomAuraContainerTemplate", "plain container")
	-- Anchored to another container (which forbids untrusted layout scripts
	-- once it has a group), it takes that aspect from creation.
	Create({ anchoredToContainer = true })
	check(template:find("DisableUntrustedLayoutScriptsTemplate", 1, true), "anchored container takes the aspect")
	_G.AnchorUtil = nil
	print("container ok")
end

print("aura filter tests passed")
