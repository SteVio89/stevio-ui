local _, ns = ...

-- Game-independent part of the news band (#98): the items with the time
-- they have left, the line they make together and its scroll position.
-- Tested in tests/news_feed_test.lua.
local Feed = {}
ns.NewsFeed = Feed
Feed.__index = Feed

function Feed.New()
	return setmetatable({ items = {} }, Feed)
end

-- A new item at the end of the line, for `duration` seconds.
function Feed:Add(text, duration)
	self.items[#self.items + 1] = { text = text, left = duration }
end

function Feed:Count()
	return #self.items
end

-- Lets `elapsed` seconds pass, but only while the band is `visible`, and
-- drops the items whose time is up. True if any was dropped.
function Feed:Tick(elapsed, visible)
	if not visible then
		return false
	end
	local dropped = false
	for i = #self.items, 1, -1 do
		local item = self.items[i]
		item.left = item.left - elapsed
		if item.left <= 0 then
			table.remove(self.items, i)
			dropped = true
		end
	end
	return dropped
end

-- The items as one line, each followed by the separator so the line can run
-- around without a seam: "A +++ B +++ ".
function Feed:Text(separator)
	local parts = {}
	for i, item in ipairs(self.items) do
		parts[i] = item.text .. "  " .. separator .. "  "
	end
	return table.concat(parts)
end

-- The next scroll offset: how far the line has moved left past the band's
-- left edge. A new line starts at -bandWidth, just outside the right edge.
-- Once one whole copy has passed, it continues with the next one, which
-- follows right behind it.
function Feed.Scroll(offset, elapsed, speed, textWidth)
	offset = offset + elapsed * speed
	if textWidth > 0 and offset >= textWidth then
		offset = offset % textWidth
	end
	return offset
end

-- The item in a system message: `pattern` comes from a format string such
-- as ERR_AUCTION_SOLD_S (ns.LootFeed.PatternFromFormat).
function Feed.Match(text, pattern)
	if not pattern or type(text) ~= "string" then
		return nil
	end
	return text:match(pattern)
end
