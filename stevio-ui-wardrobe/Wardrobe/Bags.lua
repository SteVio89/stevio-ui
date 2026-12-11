local ns = StevioUI

-- Set items in Blizzard's bags and bank (#103): a dim cover with the
-- initials of their sets instead of the item (hovering shows the item), a
-- block on selling them and red warnings where they could get lost.

local Bags = {}
ns.WardrobeBags = Bags

local Items = ns.WardrobeItems
local config = ns.config.wardrobe
local style = ns.config.style
local T = ns.T

-- Set by the module once enabled.
Bags.store = nil

-- Open windows that could take an item away for good.
local open = {}

-- "block" at a merchant (selling is blocked), "warn" where an item could get
-- lost (mail, trade, auction house, a spell aimed at an item such as
-- disenchanting), "normal" otherwise.
function Bags.Mode()
	if config.blockSelling and open.merchant then
		return "block"
	end
	if config.warnings and (open.mail or open.trade or open.auction or open.scrapping or SpellIsTargeting()) then
		return "warn"
	end
	return "normal"
end

-- Covers ---------------------------------------------------------------------------

local covers = setmetatable({}, { __mode = "k" })

-- The container and slot an item button of Blizzard's bags or bank shows.
local function ButtonPlace(button)
	if button.GetBankTabID and button.GetContainerSlotID then
		return button:GetBankTabID(), button:GetContainerSlotID()
	end
	if button.GetBagID then
		return button:GetBagID(), button:GetID()
	end
	return nil
end

local function ShowItemTooltip(cover)
	GameTooltip:SetOwner(cover, "ANCHOR_RIGHT")
	GameTooltip:SetBagItem(cover.bag, cover.slot)
	GameTooltip:Show()
end

local function Cover(button)
	local cover = covers[button]
	if cover then
		return cover
	end
	cover = CreateFrame("Button", nil, button)
	cover:SetAllPoints()
	cover:SetFrameLevel(button:GetFrameLevel() + 5)
	cover:EnableMouse(false)
	cover:RegisterForClicks("AnyUp")
	cover.fill = cover:CreateTexture(nil, "ARTWORK")
	cover.fill:SetAllPoints()
	cover.marker = ns.CreateFontString(cover, config.markerSize, "CENTER")
	cover.marker:SetPoint("CENTER")
	cover.edge = ns.CreateInsetBorder(cover, 5, 2)
	-- At a merchant the cover takes the clicks, so the item isn't sold.
	cover:SetScript("OnClick", function(self)
		ns.Print(
			T("%s belongs to %s and is not sold.", "%s gehört zu %s und wird nicht verkauft."):format(
				C_Container.GetContainerItemLink(self.bag, self.slot) or "?",
				Bags.store:Names(self.guid) or "?"
			)
		)
	end)
	cover:SetScript("OnEnter", ShowItemTooltip)
	cover:SetScript("OnLeave", GameTooltip_Hide)
	cover:Hide()
	-- Hovering the item shows it, unless the cover blocks it.
	button:HookScript("OnEnter", function()
		if not cover.blocking then
			cover:SetAlpha(0)
		end
	end)
	button:HookScript("OnLeave", function()
		cover:SetAlpha(1)
	end)
	covers[button] = cover
	return cover
end

local function Decorate(button, mode)
	local bag, slot = ButtonPlace(button)
	local guid = bag and slot and Items.GUIDInBag(bag, slot)
	local marker = guid and Bags.store:Marker(guid)
	local cover = covers[button]
	if not marker then
		if cover then
			cover.blocking = false
			cover:EnableMouse(false)
			cover:Hide()
		end
		return
	end
	cover = Cover(button)
	cover.bag, cover.slot, cover.guid = bag, slot, guid
	local palette = style.palette
	local panel = palette.panel
	cover.fill:SetColorTexture(panel[1], panel[2], panel[3], config.coverSetItems and config.coverAlpha or 0)
	cover.marker:SetText(marker)
	local danger = mode ~= "normal"
	cover.marker:SetTextColor(unpack(danger and palette.danger or palette.textMuted))
	cover.edge:SetColor(unpack(palette.danger))
	cover.edge:SetShown(danger)
	cover.blocking = mode == "block"
	if not (InCombatLockdown() and button:IsProtected()) then
		cover:EnableMouse(cover.blocking)
	end
	cover:SetAlpha(button:IsMouseOver() and not cover.blocking and 0 or 1)
	cover:Show()
end

-- Blizzard's frames holding item buttons: the bags (combined or single) and
-- the bank (one panel for the character and the warband bank).
local function Frames()
	local frames = { ContainerFrameCombinedBags, BankPanel }
	for index = 1, NUM_CONTAINER_FRAMES or 13 do
		frames[#frames + 1] = _G["ContainerFrame" .. index]
	end
	return frames
end

-- The item buttons a frame shows. Blizzard's two enumerators differ: the
-- bags yield (index, button), the bank's pool yields (button, true).
function Bags.ItemButtons(frame)
	local buttons = {}
	for key, value in frame:EnumerateValidItems() do
		buttons[#buttons + 1] = type(key) == "table" and key or value
	end
	return buttons
end

-- IsVisible, not IsShown: the bank panel stays "shown" inside the closed bank.
local function DecorateFrame(frame, mode)
	if frame and frame:IsVisible() and frame.EnumerateValidItems then
		for _, button in ipairs(Bags.ItemButtons(frame)) do
			Decorate(button, mode)
		end
	end
end

function Bags.Refresh()
	local mode = Bags.Mode()
	for _, frame in ipairs(Frames()) do
		DecorateFrame(frame, mode)
	end
end

-- Blizzard refills its buttons on its own updates; the covers follow.
local UPDATES =
	{ "UpdateItems", "RefreshBankPanel", "GenerateItemSlotsForSelectedTab", "RefreshAllItemsForSelectedTab" }

local function HookFrames()
	for _, frame in ipairs(Frames()) do
		if frame then
			for _, method in ipairs(UPDATES) do
				if frame[method] then
					hooksecurefunc(frame, method, function(self)
						DecorateFrame(self, Bags.Mode())
					end)
				end
			end
			frame:HookScript("OnShow", function(self)
				DecorateFrame(self, Bags.Mode())
			end)
		end
	end
end

-- Tooltips and deleting ----------------------------------------------------------

local function AddTooltipLine(tooltip, data)
	local guid = data and data.guid
	if issecretvalue(guid) or not guid then
		return
	end
	local names = Bags.store:Names(guid)
	if not names then
		return
	end
	local mode = Bags.Mode()
	local palette = style.palette
	if mode == "block" then
		tooltip:AddLine(
			T("Wardrobe: %s – not sold", "Garderobe: %s – wird nicht verkauft"):format(names),
			unpack(palette.danger)
		)
	elseif mode == "warn" then
		tooltip:AddLine(
			T("Wardrobe: %s – careful, keep it!", "Garderobe: %s – Vorsicht, behalten!"):format(names),
			unpack(palette.danger)
		)
	else
		tooltip:AddLine(T("Wardrobe: %s", "Garderobe: %s"):format(names), unpack(palette.accent))
	end
end

-- Blizzard's delete confirmation for an item on the cursor.
local function WarnOnDelete(which)
	if not config.warnings or type(which) ~= "string" or not which:find("^DELETE") then
		return
	end
	local item = Items.Cursor()
	local names = item and Bags.store:Names(item.guid)
	if names then
		ns.Print(
			ns.Hex(style.palette.danger)
				.. T("Careful: %s belongs to %s.", "Vorsicht: %s gehört zu %s."):format(item.link, names)
				.. "|r"
		)
	end
end

-- Setup -----------------------------------------------------------------------------

local WINDOWS = {
	merchant = { "MERCHANT_SHOW", "MERCHANT_CLOSED" },
	mail = { "MAIL_SHOW", "MAIL_CLOSED" },
	trade = { "TRADE_SHOW", "TRADE_CLOSED" },
	auction = { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" },
	scrapping = { "SCRAPPING_MACHINE_SHOW", "SCRAPPING_MACHINE_CLOSE" },
}

-- Not every client has every window (the scrapping machine); registering
-- an event it doesn't know would fail.
local function IsEvent(event)
	return not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event)
end

function Bags.Install(store)
	Bags.store = store
	HookFrames()
	for key, events in pairs(WINDOWS) do
		if IsEvent(events[1]) and IsEvent(events[2]) then
			ns.RegisterEvent(events[1], function()
				open[key] = true
				Bags.Refresh()
			end)
			ns.RegisterEvent(events[2], function()
				open[key] = false
				Bags.Refresh()
			end)
		end
	end
	-- A spell aimed at an item (disenchanting) starts or ends.
	ns.RegisterEvent("CURRENT_SPELL_CAST_CHANGED", Bags.Refresh)
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddTooltipLine)
	hooksecurefunc("StaticPopup_Show", WarnOnDelete)
end
