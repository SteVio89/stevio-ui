-- Run with: lua tests/news_feed_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/LootTicker/Feed.lua")
loadAddonFile("Modules/News/Feed.lua", ns)
local Feed = ns.NewsFeed

-- Items run out after their time, but only while the band is visible.
local feed = Feed.New()
feed:Add("Sold: Linen Cloth", 60)
feed:Add("Sold: Copper Ore", 60)
check(feed:Count() == 2, "two items")
check(feed:Text("+++") == "Sold: Linen Cloth  +++  Sold: Copper Ore  +++  ", "joined line")
check(not feed:Tick(30, true), "nothing dropped yet")
check(not feed:Tick(100, false), "hidden time doesn't count")
check(feed:Count() == 2, "still both after hidden time")
feed:Add("Sold: Tin Ore", 60)
check(feed:Tick(30, true), "first two dropped")
check(feed:Count() == 1 and feed:Text("+++") == "Sold: Tin Ore  +++  ", "the newer one stays")
check(feed:Tick(30, true) and feed:Count() == 0, "all gone")
check(feed:Text("+++") == "", "empty line")
print("feed ok")

-- Scrolling: from the right edge leftwards, around once a whole copy passed.
check(Feed.Scroll(-420, 1, 40, 300) == -380, "moves left")
check(Feed.Scroll(290, 0.5, 40, 300) == 10, "runs around")
check(Feed.Scroll(10, 1, 40, 0) == 50, "no text yet")
print("scroll ok")

-- The sold message, from the client's format string.
local pattern = ns.LootFeed.PatternFromFormat("A buyer has been found for your auction of %s.")
check(Feed.Match("A buyer has been found for your auction of Linen Cloth.", pattern) == "Linen Cloth", "sold")
check(Feed.Match("Your auction of Linen Cloth has expired.", pattern) == nil, "other message")
check(Feed.Match("anything", nil) == nil, "client without the string")
check(Feed.Match(nil, pattern) == nil, "no text")
print("match ok")

print("news feed tests passed")
