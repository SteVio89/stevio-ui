local ns = StevioUI

local config = ns.config.fastLoot
local FastLoot = ns.RegisterModule("fastLoot", {})

-- With auto loot on (the client setting, inverted while the auto loot modifier
-- is held) every slot is taken at once as soon as the loot is ready, instead of
-- one by one through Blizzard's loot window. The window stays invisible while
-- that happens and only appears if something is left after `revealDelay`.

-- LOOT_READY can fire twice for the same loot within a few frames; a gap this
-- short never swallows a second corpse looted on purpose.
local REPEAT_GAP = 0.2

local lastLoot = 0
local revealTimer
-- True while the window is kept invisible; Blizzard's open and close fades would
-- otherwise show it.
local hiding = false

-- Testable without the game: the slots to take, last first (taking a slot can
-- move the ones behind it), skipping locked ones (master loot, someone else's).
-- `slots` lists one { locked = bool } per loot slot.
function FastLoot.SlotsToLoot(slots)
	local list = {}
	for index = #slots, 1, -1 do
		if not slots[index].locked then
			list[#list + 1] = index
		end
	end
	return list
end

-- LOOT_READY can fire twice for the same loot; the second one finds the slots
-- already requested.
function FastLoot.IsRepeat(now, last, gap)
	return now - last < gap
end

-- Hidden on its own the panel would still catch clicks: its item rows and
-- close button are children with their own mouse. They are hidden with it;
-- the rows Blizzard's Open creates later sit in the hidden scroll box. The
-- scroll bar (shown only with more rows than fit) is left to Blizzard.
local function SetWindowShown(shown)
	hiding = not shown
	if LootFrame then
		LootFrame:SetAlpha(shown and 1 or 0)
		LootFrame:EnableMouse(shown)
		if LootFrame.ScrollBox then
			LootFrame.ScrollBox:SetShown(shown)
		end
		if LootFrame.ClosePanelButton then
			LootFrame.ClosePanelButton:SetShown(shown)
		end
	end
end

-- LOOT_OPENED (after LOOT_READY) opens the window with a fade from alpha 0 to
-- 1 that ends fully visible; stop it while the window is meant to stay hidden.
local function KeepHidden(frame)
	if hiding then
		frame.ShowAnim:Stop()
		frame:SetAlpha(0)
	end
end

-- The Alpha animations of the close fade set to start at 0.
local fadedFrom = {}

local function RestoreCloseFade()
	for _, anim in ipairs(fadedFrom) do
		anim:SetFromAlpha(1)
	end
	fadedFrom = {}
end

-- LOOT_CLOSED closes the window with a fade from alpha 1 to 0, which would
-- show the hidden window for its length. It still plays (Blizzard's own
-- OnFinished hides the panel, so the panel manager stays untainted), from 0.
local function KeepHiddenOnClose(frame)
	if not hiding then
		-- Left at 0 when the next loot's open stopped the fade: from 1 again.
		if #fadedFrom > 0 then
			frame.HideAnim:Stop()
			RestoreCloseFade()
			frame.HideAnim:Play()
		end
		return
	end
	frame.HideAnim:Stop()
	RestoreCloseFade()
	for _, anim in ipairs({ frame.HideAnim:GetAnimations() }) do
		if anim:GetObjectType() == "Alpha" then
			anim:SetFromAlpha(0)
			fadedFrom[#fadedFrom + 1] = anim
		end
	end
	frame.HideAnim:Play()
	frame:SetAlpha(0)
end

-- True from LOOT_READY to LOOT_CLOSED of auto loot.
local looting = false

-- Once the window is really gone the close fade and the window are reset,
-- unless the next corpse's loot is already being taken.
local function OnWindowHidden()
	RestoreCloseFade()
	if not looting then
		SetWindowShown(true)
	end
end

local function Reveal()
	if revealTimer then
		revealTimer:Cancel()
		revealTimer = nil
	end
	SetWindowShown(true)
end

-- Loot gone before `revealDelay`: the window stays hidden through its close
-- fade and is reset when hidden. A window that never opened is reset now.
local function OnLootClosed()
	looting = false
	if revealTimer then
		revealTimer:Cancel()
		revealTimer = nil
	end
	if not (LootFrame and LootFrame:IsShown()) then
		SetWindowShown(true)
	end
end

local function OnLootReady(_, autoLoot)
	if not autoLoot then
		return
	end
	local now = GetTime()
	if FastLoot.IsRepeat(now, lastLoot, REPEAT_GAP) then
		return
	end
	lastLoot = now
	looting = true

	local slots = {}
	for index = 1, GetNumLootItems() do
		slots[index] = { locked = select(6, GetLootSlotInfo(index)) }
	end
	SetWindowShown(false)
	for _, index in ipairs(FastLoot.SlotsToLoot(slots)) do
		LootSlot(index)
	end
	if revealTimer then
		revealTimer:Cancel()
	end
	revealTimer = C_Timer.NewTimer(config.revealDelay, Reveal)
end

function FastLoot:OnEnable()
	if LootFrame and LootFrame.PlayOpenAnimation then
		hooksecurefunc(LootFrame, "PlayOpenAnimation", KeepHidden)
	end
	if LootFrame and LootFrame.PlayCloseAnimation then
		hooksecurefunc(LootFrame, "PlayCloseAnimation", KeepHiddenOnClose)
		LootFrame:HookScript("OnHide", OnWindowHidden)
	end
	ns.RegisterEvent("LOOT_READY", OnLootReady)
	ns.RegisterEvent("LOOT_CLOSED", OnLootClosed)
end
