-- Run with: lua tests/text_test.lua  (from the repo root)
-- stevio-ui/Core/Text.lua: trimming, dates, item links and shortcut texts.
local check, loadAddonFile = dofile("tests/helpers.lua")

_G.date = os.date
local ns = { isGerman = false }
function ns.T(english, german)
	return ns.isGerman and german or english
end
loadAddonFile("stevio-ui/Core/Text.lua", ns)

-- IsOwnAddon: the core and its parts, nothing else.
check(ns.IsOwnAddon("stevio-ui") and ns.IsOwnAddon("stevio-ui-chat"), "own addons")
check(not ns.IsOwnAddon("stevio-uix") and not ns.IsOwnAddon("DBM-Core") and not ns.IsOwnAddon(nil), "other addons")
print("own addon ok")

-- Trim, TrimOrNil, FirstLine.
check(ns.Trim("  a b \n") == "a b" and ns.Trim(nil) == "" and ns.Trim("   ") == "", "trim")
check(ns.TrimOrNil(" x ") == "x" and ns.TrimOrNil("  ") == nil and ns.TrimOrNil(nil) == nil, "trim or nil")
check(ns.FirstLine("Shopping\nlinen") == "Shopping", "first line")
check(ns.FirstLine("\n  Title  \nrest") == "Title", "blank lines and spaces skipped")
check(ns.FirstLine("only") == "only" and ns.FirstLine("") == "" and ns.FirstLine(nil) == "", "single line")
print("trim ok")

-- FormatDate: day and month in the client language's order.
local stamp = os.time({ year = 2025, month = 12, day = 24, hour = 18, min = 5 })
check(ns.FormatDate(stamp) == "12/24", "English day and month")
check(ns.FormatDate(stamp, true) == "12/24/25", "English with year")
ns.isGerman = true
check(ns.FormatDate(stamp) == "24.12.", "German day and month")
check(ns.FormatDate(stamp, true) == "24.12.25", "German with year")
ns.isGerman = false
print("dates ok")

-- Links: name, color, and the color's parts.
local link = "|cff0070dd|Hitem:2589::::::::1:::::::|h[Linen Cloth]|h|r"
check(ns.LinkName(link) == "Linen Cloth", "name without brackets")
check(ns.LinkName("|Hplayer:Anna|hAnna|h") == "Anna", "name without brackets in the link")
check(ns.LinkName("plain") == "plain", "plain text stays")
check(ns.LinkColor(link) == "ff0070dd" and ns.LinkColor("plain") == nil and ns.LinkColor(nil) == nil, "link color")
local r, g, b = ns.HexToRGB("ff0070dd")
check(r == 0 and math.abs(g - 0x70 / 255) < 1e-9 and math.abs(b - 0xdd / 255) < 1e-9, "hex to rgb")
r, g, b = ns.HexToRGB("FFFFFFFF")
check(r == 1 and g == 1 and b == 1, "upper case hex")
print("links ok")

-- ShortcutKey: Cmd on a Mac, Ctrl (Strg) elsewhere.
check(ns.ShortcutKey("C") == "Ctrl+C", "no IsMacClient: Ctrl")
ns.isGerman = true
check(ns.ShortcutKey("A") == "Strg+A", "German Strg")
_G.IsMacClient = function()
	return true
end
check(ns.ShortcutKey("C") == "Cmd+C", "Mac: Cmd")
_G.IsMacClient = nil
print("shortcuts ok")

print("text tests passed")
