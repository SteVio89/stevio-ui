-- Run with: lua tests/news_feed_test.lua  (from the repo root)
local check, loadAddonFile = dofile("tests/helpers.lua")
local ns = loadAddonFile("Modules/News/Feed.lua")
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

-- The sold item from an auction house notice (#110).
local SOLD, EXPIRED = 4, 5
local function notSecret()
	return false
end
check(Feed.SoldItem(SOLD, "Linen Cloth", SOLD, notSecret) == "Linen Cloth", "sold")
check(Feed.SoldItem(EXPIRED, "Linen Cloth", SOLD, notSecret) == nil, "other notice")
check(Feed.SoldItem(SOLD, nil, SOLD, notSecret) == nil, "no item")
check(Feed.SoldItem(SOLD, "", SOLD, notSecret) == nil, "empty item")
check(Feed.SoldItem(SOLD, "Linen Cloth", nil, notSecret) == nil, "client without the enum")
check(Feed.SoldItem(SOLD, "Linen Cloth", SOLD, function(v)
	return v == "Linen Cloth"
end) == nil, "secret item")
print("match ok")

print("news feed tests passed")
