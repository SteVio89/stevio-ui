local _, ns = ...

local config = ns.config.news
local News = ns.RegisterModule("news", {})
local Feed = ns.NewsFeed
local LootFeed = ns.LootFeed

-- A band below the notch with news running from right to left (#98):
-- "Sold: Linen Cloth +++ Sold: Copper Ore +++". Each item stays as long as
-- its source says (config.auctionSoldDuration). It is never as important as
-- what else hangs there, so it hides while the notch island is open or roll cards show, and
-- its items wait meanwhile. Click-through, no interaction.
--
-- Other modules add items with ns.AddNews(text, duration).
--
-- The band's look (width, font size, speed, separator) follows the settings
-- window at once (#99), and /sui news test makes up a sale every
-- config.testInterval seconds until it is run again.

local feed = Feed.New()
local band, line, measure, driver
-- How far the line has moved left past the band's left edge; nil while the
-- band is empty, so the next item comes in from the right edge again.
local offset
-- The width of one copy of the line; the shown string repeats it so that
-- it always fills the band.
local copyWidth = 0
local soldPattern
local pending = {}
-- The look the band was last built with, to notice settings changes.
local applied = {}
local testTicker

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

-- Picks up changes from the settings window.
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

local function ReadSystem(text)
	local item = Feed.Match(text, soldPattern)
	if item then
		ns.AddNews(Label(ns.T("Sold:", "Verkauft:")) .. item, config.auctionSoldDuration)
	end
end

-- Message contents can be secret during the chat lockdown (boss fights):
-- those are kept by their chat line id and read once it is over, like the
-- loot ticker does.
local function OnSystem(_, text, _, ...)
	if not issecretvalue(text) then
		ReadSystem(text)
		return
	end
	local lineID = select(9, ...)
	if C_ChatInfo.GetChatLineText and not issecretvalue(lineID) and type(lineID) == "number" and lineID > 0 then
		pending[#pending + 1] = { event = "CHAT_MSG_SYSTEM", lineID = lineID }
	end
end

local function ReadPending()
	if #pending == 0 or C_ChatInfo.InChatMessagingLockdown() then
		return
	end
	local lines = pending
	pending = {}
	LootFeed.ReadPending(lines, C_ChatInfo.GetChatLineText, function(_, text)
		ReadSystem(text)
	end, issecretvalue)
end

local function ReadSoon()
	if #pending > 0 then
		C_Timer.After(0, ReadPending)
	end
end

local SAMPLES = {
	{ "Linen Cloth", "Leinenstoff" },
	{ "Copper Ore", "Kupfererz" },
	{ "Peacebloom", "Friedensblume" },
	{ "Light Leather", "Leichtes Leder" },
	{ "Rough Stone", "Rauer Stein" },
}

-- A made-up sale, as the game would announce it, through the same path as a
-- real one (the pattern, the label and config.auctionSoldDuration).
local function FakeSale()
	local sample = SAMPLES[math.random(#SAMPLES)]
	ReadSystem(ERR_AUCTION_SOLD_S:format(ns.T(sample[1], sample[2])))
end

local function StopTest()
	if testTicker then
		testTicker:Cancel()
		testTicker = nil
	end
end

-- Runs a made-up sale every config.testInterval seconds; the interval is
-- read again before each one, so settings changes apply at once.
local function ScheduleTest()
	testTicker = C_Timer.NewTimer(math.max(config.testInterval, 1), function()
		if not testTicker then
			return
		end
		FakeSale()
		ScheduleTest()
	end)
end

local function ToggleTest()
	if testTicker then
		StopTest()
		ns.Print(ns.T("News test mode off", "Nachrichten-Testmodus aus"))
		return
	end
	if not soldPattern then
		ns.Print(
			ns.T(
				'The news test mode needs "Auction sold" turned on',
				'Der Nachrichten-Testmodus braucht "Auktion verkauft"'
			)
		)
		return
	end
	ns.Print(
		ns.T(
			"News test mode on: a made-up sale every %d s, /sui news test again to stop",
			"Nachrichten-Testmodus an: alle %d s ein erfundener Verkauf, nochmal /sui news test zum Beenden"
		):format(config.testInterval)
	)
	FakeSale()
	ScheduleTest()
end

-- /sui news: two sample items to check the look; /sui news test: the test
-- mode.
local function Command(input)
	if (input or ""):lower() == "test" then
		ToggleTest()
		return
	end
	ns.AddNews(Label(ns.T("Sold:", "Verkauft:")) .. ns.T("Linen Cloth", "Leinenstoff"), config.auctionSoldDuration)
	ns.AddNews(Label(ns.T("Sold:", "Verkauft:")) .. ns.T("Copper Ore", "Kupfererz"), config.auctionSoldDuration)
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
	if config.auctionSold and ERR_AUCTION_SOLD_S then
		soldPattern = LootFeed.PatternFromFormat(ERR_AUCTION_SOLD_S)
		ns.RegisterEvent("CHAT_MSG_SYSTEM", OnSystem)
		ns.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", ReadSoon)
		ns.RegisterEvent("PLAYER_REGEN_ENABLED", ReadSoon)
	end
end

ns.RegisterModuleCommand("news", "news", Command)
