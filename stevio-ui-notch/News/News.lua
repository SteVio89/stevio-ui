local ns = StevioUI

local config = ns.config.news
local News = ns.RegisterModule("news", {})
local Feed = ns.NewsFeed

-- A band below the notch with news running from right to left (#98):
-- "Sold: Linen Cloth +++ Sold: Copper Ore +++". Each item stays as long as
-- its source says (config.auctionSoldDuration). It is never as important as
-- what else hangs there, so it hides while the notch island is open or roll cards show, and
-- its items wait meanwhile. Click-through, no interaction.
--
-- Other modules add items with ns.AddNews(text, duration).
--
-- The band's look (width, font size, speed, separator) follows the settings
-- window at once (#99).

local feed = Feed.New()
local band, line, measure, driver
-- How far the line has moved left past the band's left edge; nil while the
-- band is empty, so the next item comes in from the right edge again.
local offset
-- The width of one copy of the line; the shown string repeats it so that
-- it always fills the band.
local copyWidth = 0
-- The look the band was last built with, to notice settings changes.
local applied = {}

local function Blocked()
	return (ns.NotchOpen and ns.NotchOpen()) or (ns.RollCards and ns.RollCards.Shown())
end

-- Below the notch, or near the screen top without the notch module.
local function Top()
	local _, bottom = (ns.NotchBottom or function() end)()
	if not bottom then
		return -10
	end
	return bottom - UIParent:GetTop() - config.notchGap
end

local function Rebuild()
	local text = feed:Text(config.separator)
	measure:SetText(text)
	copyWidth = measure:GetStringWidth() or 0
	local copies = 1
	if copyWidth > 0 then
		copies = math.ceil(config.width / copyWidth) + 1
	end
	line:SetText(text:rep(copies))
	if offset and copyWidth > 0 and offset >= copyWidth then
		offset = offset % copyWidth
	end
end

-- Picks up changes to its size, font or separator (config.news).
local function ApplyLook()
	if
		applied.width == config.width
		and applied.height == config.height
		and applied.fontSize == config.fontSize
		and applied.separator == config.separator
	then
		return
	end
	if applied.fontSize ~= config.fontSize then
		ns.SetFont(line, config.fontSize)
		ns.SetFont(measure, config.fontSize)
	end
	band:SetSize(config.width, config.height)
	applied.width, applied.height = config.width, config.height
	applied.fontSize, applied.separator = config.fontSize, config.separator
	Rebuild()
end

local function OnUpdate(_, elapsed)
	ApplyLook()
	local visible = not Blocked()
	if feed:Tick(elapsed, visible) then
		Rebuild()
	end
	if feed:Count() == 0 then
		offset = nil
		band:Hide()
		driver:Hide()
		return
	end
	band:SetShown(visible)
	if not visible then
		return
	end
	band:ClearAllPoints()
	band:SetPoint("TOP", UIParent, "TOP", 0, Top())
	offset = Feed.Scroll(offset or -config.width, elapsed, config.speed, copyWidth)
	line:ClearAllPoints()
	line:SetPoint("LEFT", band, "LEFT", -offset, 0)
end

-- Adds an item to the band (plain text, may carry color codes) for
-- `duration` seconds.
function ns.AddNews(text, duration)
	if not News.active then
		return
	end
	feed:Add(text, duration)
	Rebuild()
	driver:Show()
end

local function Label(text)
	return ns.Hex(ns.config.style.palette.textMuted) .. text .. "|r "
end

local function AddSold(item)
	ns.AddNews(Label(ns.T("Sold:", "Verkauft:")) .. item, config.auctionSoldDuration)
end

local function SoldKind()
	return Enum.AuctionHouseNotification and Enum.AuctionHouseNotification.AuctionSold
end

-- The game doesn't send auction house notices as system chat messages:
-- Blizzard's chat window writes "A buyer has been found for your auction of
-- %s." itself when this event comes (#110).
local function OnNotification(_, notification, text)
	local item = Feed.SoldItem(notification, text, SoldKind(), issecretvalue)
	if item then
		AddSold(item)
	end
end

local SAMPLES = {
	{ "Linen Cloth", "Leinenstoff" },
	{ "Copper Ore", "Kupfererz" },
}

-- /sui news: two sample items to check the look.
local function Command()
	for _, sample in ipairs(SAMPLES) do
		AddSold(ns.T(sample[1], sample[2]))
	end
end

local function Create()
	local palette = ns.config.style.palette
	band = CreateFrame("Frame", "StevioUI_NewsBand", UIParent)
	band:SetSize(config.width, config.height)
	band:SetFrameStrata("LOW")
	band:EnableMouse(false)
	band:SetClipsChildren(true)
	ns.CreatePanel(band, { edge = false })
	band:Hide()

	applied.width, applied.height = config.width, config.height
	applied.fontSize, applied.separator = config.fontSize, config.separator

	line = ns.CreateFontString(band, config.fontSize, "LEFT")
	line:SetTextColor(unpack(palette.text))
	-- Measures one copy of the line; never shown.
	measure = ns.CreateFontString(band, config.fontSize, "LEFT")
	measure:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 100)
	measure:Hide()

	-- Runs while there is news, also while the band itself is hidden.
	driver = CreateFrame("Frame")
	driver:Hide()
	driver:SetScript("OnUpdate", OnUpdate)
end

function News:OnEnable()
	Create()
	if config.auctionSold and SoldKind() then
		ns.RegisterEvent("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", OnNotification)
	end
end

ns.RegisterModuleCommand("news", "news", Command)
