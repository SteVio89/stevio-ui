local ns = StevioUI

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

-- The sold item of an auction house notice (AUCTION_HOUSE_SHOW_FORMATTED_
-- NOTIFICATION: the kind of notice and its item), or nil for other kinds and
-- for contents that can't be read. `sold` is the kind for a sale
-- (Enum.AuctionHouseNotification.AuctionSold).
function Feed.SoldItem(notification, text, sold, isSecret)
	if isSecret(notification) or isSecret(text) then
		return nil
	end
	if sold == nil or notification ~= sold or type(text) ~= "string" or text == "" then
		return nil
	end
	return text
end
