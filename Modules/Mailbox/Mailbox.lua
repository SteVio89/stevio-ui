local _, ns = ...

local config = ns.config.mailbox
local Mailbox = ns.RegisterModule("mailbox", {})
local Total = ns.MailTotal

-- A line at the top of the inbox with the gold in all letters together, so
-- you know what's there before opening each one.

local line

local function Letters()
	local letters = {}
	local shown = GetInboxNumItems()
	for index = 1, shown do
		local money = select(5, GetInboxHeaderInfo(index))
		letters[index] = { money = money }
	end
	return letters
end

local function FormatMoney(copper)
	return GetMoneyString(copper, true)
end

local function Refresh()
	if not line then
		return
	end
	local shown, total = GetInboxNumItems()
	local copper, count = Total.Sum(Letters())
	local text = Total.Text(copper, count, shown, total, FormatMoney, ns.T)
	line:SetText(text or "")
	line:SetShown(text ~= nil)
end

local function Create()
	-- On the inbox tab only: the send tab hides InboxFrame and the line with it.
	line = ns.CreateFontString(InboxFrame, config.fontSize, "RIGHT")
	line:SetPoint("TOPRIGHT", MailFrame, "TOPRIGHT", -12, -32)
	line:Hide()
end

function Mailbox:OnEnable()
	if not (MailFrame and InboxFrame) then
		return
	end
	Create()
	ns.RegisterEvent("MAIL_INBOX_UPDATE", Refresh)
	ns.RegisterEvent("MAIL_SHOW", Refresh)
	if InboxFrame_Update then
		hooksecurefunc("InboxFrame_Update", Refresh)
	end
end
