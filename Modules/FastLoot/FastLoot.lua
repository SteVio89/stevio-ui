local _, ns = ...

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
-- True while the window is kept invisible; Blizzard's open animation would
-- otherwise fade it back in.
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

-- The invisible window would still catch clicks, so the mouse goes with it.
local function SetWindowShown(shown)
	hiding = not shown
	if LootFrame then
		LootFrame:SetAlpha(shown and 1 or 0)
		LootFrame:EnableMouse(shown)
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

local function Reveal()
	if revealTimer then
		revealTimer:Cancel()
		revealTimer = nil
	end
	SetWindowShown(true)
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
	ns.RegisterEvent("LOOT_READY", OnLootReady)
	ns.RegisterEvent("LOOT_CLOSED", Reveal)
end
