-- Run with: lua tests/fast_loot_test.lua  (from the repo root)
local check, loadAddonFile, fake = dofile("tests/helpers.lua")
local FastLoot
loadAddonFile("stevio-ui-loot/FastLoot/FastLoot.lua", {
	config = { fastLoot = {} },
	RegisterModule = function(_, module)
		FastLoot = module
		return module
	end,
})

-- Slots: last first, locked ones left in the window.
local slots = FastLoot.SlotsToLoot({ {}, { locked = true }, { locked = false }, {} })
check(#slots == 3, "locked slot skipped")
check(slots[1] == 4 and slots[2] == 3 and slots[3] == 1, "last slot first")
check(#FastLoot.SlotsToLoot({}) == 0, "empty loot")

-- A second LOOT_READY right after the first is ignored.
check(FastLoot.IsRepeat(10.1, 10, 0.3), "repeat within the gap")
check(not FastLoot.IsRepeat(10.5, 10, 0.3), "new loot after the gap")
check(not FastLoot.IsRepeat(10, 0, 0.3), "first loot")

-- The window with the game faked: kept invisible and out of the way of
-- clicks while the loot is taken, through Blizzard's open and close fades.
local events, timers, slotsLeft, looted = {}, {}, 0, {}
local now = 100
_G.GetTime = function()
	return now
end
_G.GetNumLootItems = function()
	return slotsLeft
end
_G.GetLootSlotInfo = function()
	return nil, nil, nil, nil, nil, false
end
_G.LootSlot = function(index)
	looted[#looted + 1] = index
end
_G.C_Timer = {
	NewTimer = function(_, fn)
		local timer = { fn = fn }
		function timer.Cancel()
			timer.cancelled = true
		end
		timers[#timers + 1] = timer
		return timer
	end,
}
_G.hooksecurefunc = fake.HookSecureFunc
local function Child()
	return {
		shown = true,
		SetShown = function(self, shown)
			self.shown = shown
		end,
	}
end
local function Group(fromAlpha)
	local alpha = { fromAlpha = fromAlpha }
	function alpha.GetObjectType()
		return "Alpha"
	end
	function alpha.SetFromAlpha(_, value)
		alpha.fromAlpha = value
	end
	local translation = {
		GetObjectType = function()
			return "Translation"
		end,
	}
	local group = { alpha = alpha }
	-- Playing applies the Alpha animation's start alpha at once.
	function group.Play()
		group.playing = true
		_G.LootFrame.alpha = alpha.fromAlpha
	end
	function group.Stop()
		group.playing = false
	end
	function group.GetAnimations()
		return translation, alpha
	end
	return group
end
local scripts = {}
local frame = {
	alpha = 0,
	mouse = true,
	shown = false,
	ScrollBox = Child(),
	ClosePanelButton = Child(),
	ShowAnim = Group(0),
	HideAnim = Group(1),
}
_G.LootFrame = frame
function frame.SetAlpha(_, alpha)
	frame.alpha = alpha
end
function frame.EnableMouse(_, enabled)
	frame.mouse = enabled
end
function frame.IsShown()
	return frame.shown
end
function frame.HookScript(_, name, fn)
	scripts[name] = fn
end
-- Blizzard's ScrollingFlatPanelMixin.
function frame.PlayOpenAnimation(self)
	self.HideAnim:Stop()
	self.ShowAnim:Play()
end
function frame.PlayCloseAnimation(self)
	self.ShowAnim:Stop()
	self.HideAnim:Play()
end
local function Open()
	frame.shown = true
	frame:PlayOpenAnimation()
end
local function CloseFinished()
	frame.shown = false
	scripts.OnHide(frame)
end

-- Loaded again with the events and the window in place.
local module
loadAddonFile("stevio-ui-loot/FastLoot/FastLoot.lua", {
	config = { fastLoot = { revealDelay = 0.3 } },
	RegisterModule = function(_, m)
		module = m
		return m
	end,
	RegisterEvent = function(event, fn)
		events[event] = fn
	end,
})
module:OnEnable()

-- Everything fits in the bags: never visible, not even while closing.
slotsLeft = 2
events.LOOT_READY(nil, true)
check(#looted == 2, "both slots taken")
check(frame.alpha == 0 and not frame.mouse, "hidden and no mouse")
check(not frame.ScrollBox.shown and not frame.ClosePanelButton.shown, "rows and close button hidden")
Open()
check(frame.alpha == 0, "open fade stopped")
events.LOOT_CLOSED()
check(timers[1].cancelled, "reveal timer cancelled")
frame:PlayCloseAnimation()
check(frame.alpha == 0 and frame.HideAnim.playing, "close fade plays from 0")
check(frame.HideAnim.alpha.fromAlpha == 0, "fade starts at 0")
CloseFinished()
check(frame.HideAnim.alpha.fromAlpha == 1, "fade from 1 again once hidden")
check(frame.alpha == 1 and frame.mouse and frame.ScrollBox.shown, "reset once hidden")

-- Something left: appears after the delay, closes with the normal fade.
now = now + 1
events.LOOT_READY(nil, true)
Open()
check(frame.alpha == 0, "hidden until the delay")
timers[#timers].fn()
check(frame.alpha == 1 and frame.mouse and frame.ClosePanelButton.shown, "revealed")
events.LOOT_CLOSED()
frame:PlayCloseAnimation()
check(frame.alpha == 1 and frame.HideAnim.alpha.fromAlpha == 1, "normal close fade")
CloseFinished()

-- Loot gone before the window ever opened: reset at once.
now = now + 1
events.LOOT_READY(nil, true)
events.LOOT_CLOSED()
check(frame.alpha == 1 and frame.mouse, "never opened, reset on close")

print("fast loot tests passed")
