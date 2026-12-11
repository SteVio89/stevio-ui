-- Run with: lua tests/theme_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")

_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
local ns = { config = {} }
loadAddonFile("stevio-ui/Core/Config.lua", ns)
loadAddonFile("stevio-ui/Core/Theme.lua", ns)
local style = ns.config.style

-- One theme, violet: the panel color is the background.
check(style.palette.accent and style.palette.panel, "palette holds the colors")
check(style.backgroundColor == style.palette.panel, "background is the panel color")
print("palette ok")

-- Hex: color codes for text, rounded to the nearest byte.
check(ns.Hex({ 1, 0, 0 }) == "|cffff0000", "red")
check(ns.Hex({ 0.54, 0.56, 0.60, 0.5 }) == "|cff8a8f99", "muted, alpha ignored")
print("hex ok")

print("theme tests passed")
