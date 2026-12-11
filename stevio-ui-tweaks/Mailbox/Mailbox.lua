local ns = StevioUI

local config = ns.config.mailbox
local Mailbox = ns.RegisterModule("mailbox", {})
local Total = ns.MailTotal

-- A line at the top of the inbox with the gold in all letters together, so
-- you know what's there before opening each one. Clicking it takes only the
-- gold out of the letters, the items stay.

-- Like Blizzard's "Open All": one take at a time, the next one at least this
-- long after the last and only once the server has answered it.
local TAKE_DELAY = 0.15
-- A letter still holding the same gold in an unchanged inbox after this many
-- takes is given up on (e.g. at the gold cap), instead of being asked forever.
local MAX_TAKES = 3

local line, button
local taking = false
local waitLeft
local lastTake, takes

local function Letters()
	local letters = {}
	local shown = GetInboxNumItems()
	for index = 1, shown do
		local _, _, _, _, money, cod, _, _, _, _, _, _, gm = GetInboxHeaderInfo(index)
		letters[index] = { money = money, cod = cod, gm = gm }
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
	button:SetShown(text ~= nil and copper > 0)
end

local function StopTaking()
	taking = false
	waitLeft = nil
	lastTake, takes = nil, 0
end

-- Takes the gold of the next letter, or stops when none is left.
local function TakeNext()
	local letters = Letters()
	local index = Total.NextGoldLetter(letters)
	if not index then
		StopTaking()
		return
	end
	-- Only a take that changed nothing counts as a retry: a letter emptied and
	-- deleted lowers the count (`total` too when `shown` stays at the cap), so
	-- an identical letter moving up to the same index starts afresh.
	local shown, total = GetInboxNumItems()
	local key = table.concat({ index, letters[index].money, shown, total or shown }, ":")
	takes = key == lastTake and takes + 1 or 1
	lastTake = key
	if takes > MAX_TAKES then
		StopTaking()
		return
	end
	TakeInboxMoney(index)
	waitLeft = TAKE_DELAY
end

local function OnUpdate(_, elapsed)
	if not waitLeft then
		return
	end
	waitLeft = waitLeft - elapsed
	if waitLeft <= 0 then
		if C_Mail.IsCommandPending() then
			waitLeft = TAKE_DELAY
		else
			waitLeft = nil
			TakeNext()
		end
	end
end

local function StartTaking()
	if taking or C_Mail.IsCommandPending() then
		return
	end
	StopTaking()
	taking = true
	TakeNext()
end

local function ShowHint(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText(ns.T("Click: take the gold out of all letters", "Klick: Gold aus allen Briefen nehmen"))
	GameTooltip:AddLine(
		ns.T(
			"Items stay in the letters; cash on delivery and GM letters are skipped.",
			"Gegenstände bleiben in den Briefen; Nachnahme- und GM-Briefe werden übersprungen."
		),
		1,
		1,
		1,
		true
	)
	GameTooltip:Show()
end

local function Create()
	-- On the inbox tab only: the send tab hides InboxFrame and the line with it.
	line = ns.CreateFontString(InboxFrame, config.fontSize, "RIGHT")
	line:SetPoint("TOPRIGHT", MailFrame, "TOPRIGHT", -12, -32)
	line:Hide()

	-- Hidden with the line, the inbox or the mailbox, which also ends a run.
	button = CreateFrame("Button", nil, InboxFrame)
	button:SetAllPoints(line)
	button:SetFrameLevel(InboxFrame:GetFrameLevel() + 10)
	button:SetScript("OnClick", StartTaking)
	button:SetScript("OnUpdate", OnUpdate)
	button:SetScript("OnHide", StopTaking)
	button:SetScript("OnEnter", ShowHint)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:Hide()
end

function Mailbox:OnEnable()
	if not (MailFrame and InboxFrame) then
		return
	end
	Create()
	ns.RegisterEvent("MAIL_INBOX_UPDATE", Refresh)
	ns.RegisterEvent("MAIL_SHOW", Refresh)
	-- A failed take (gold cap, server busy) ends the run; click again to retry.
	ns.RegisterEvent("MAIL_FAILED", StopTaking)
	-- Every redraw of the inbox, also turning its pages.
	hooksecurefunc(InboxFrame, "Update", Refresh)
end
