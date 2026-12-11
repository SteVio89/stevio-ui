-- Run with: lua tests/util_colors_test.lua  (from the repo root)
-- stevio-ui/Core/Util.lua's ns.ItemColor and ns.ClassColored.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

function _G.CreateFrame()
	return { Hide = function() end }
end
local secret = fake.Secret("MAGE")
_G.issecretvalue = fake.IsSecret
_G.C_Item = {
	GetItemQualityColor = function(quality)
		if quality == 3 then
			return 0, 0.44, 0.87
		end
	end,
}
_G.C_ClassColor = {
	GetClassColor = function(class)
		if class == "MAGE" then
			return {
				WrapTextInColorCode = function(_, text)
					return "|cff3fc7eb" .. text .. "|r"
				end,
			}
		end
	end,
}

local ns = { config = { style = {} } }
loadAddonFile("stevio-ui/Core/Util.lua", ns)

-- ItemColor: the quality first, then the link's color, then white.
local r, g, b = ns.ItemColor("|cffffffff|Hitem:1|h[X]|h|r", 3)
check(r == 0 and g == 0.44 and b == 0.87, "quality color wins")
r, g, b = ns.ItemColor("|cffa335ee|Hitem:1|h[X]|h|r", nil)
check(r == 0xa3 / 255 and g == 0x35 / 255 and b == 0xee / 255, "link color without a quality")
r = ns.ItemColor("|cffa335ee|Hitem:1|h[X]|h|r", 9)
check(r == 0xa3 / 255, "link color for a quality without a color")
r, g, b = ns.ItemColor(nil, nil)
check(r == 1 and g == 1 and b == 1, "white without either")
print("item colors ok")

-- ClassColored: plain for an unknown, missing or secret class.
check(ns.ClassColored("Anna", "MAGE") == "|cff3fc7ebAnna|r", "class colored")
check(ns.ClassColored("Anna", nil) == "Anna", "no class")
check(ns.ClassColored("Anna", "NOPE") == "Anna", "unknown class")
check(ns.ClassColored("Anna", secret) == "Anna", "secret class")
print("class colors ok")

print("util colors tests passed")
