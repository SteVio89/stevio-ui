-- Run with: lua tests/wardrobe_bags_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("stevio-ui-wardrobe/Wardrobe/Bags.lua", {
	WardrobeItems = {},
	config = { wardrobe = {}, style = {} },
})
local Bags = ns.WardrobeBags

local a, b = { name = "a" }, { name = "b" }

-- Bags: Blizzard's container frames yield (index, button).
local bag = {
	EnumerateValidItems = function()
		return ipairs({ a, b })
	end,
}
local buttons = Bags.ItemButtons(bag)
check(#buttons == 2 and buttons[1] == a and buttons[2] == b, "bag buttons by index")

-- Bank: the bank panel's pool yields (button, true).
local bank = {
	EnumerateValidItems = function()
		return pairs({ [a] = true, [b] = true })
	end,
}
buttons = Bags.ItemButtons(bank)
local seen = {}
for _, button in ipairs(buttons) do
	check(type(button) == "table", "bank yields buttons, not booleans")
	seen[button] = true
end
check(#buttons == 2 and seen[a] and seen[b], "bank buttons by key")
print("wardrobe bags tests passed")
