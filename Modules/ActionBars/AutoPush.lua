local _, ns = ...

-- The game puts newly learned spells (a new rank, a talent, the spells of the
-- other spec after a switch) into a free action slot, even when the spell is
-- already on a bar. The profile turns that off with the AutoPushSpellToActionBar
-- CVar (Modules/Settings/Profile.lua). Should the client still push a spell
-- while that CVar is off, or not know the CVar at all, the spell is taken off
-- the slot again. With the CVar on (the player wants it) nothing is undone.

local CVAR = "AutoPushSpellToActionBar"

-- Removes `spellID` from `slot` if it is still there; leaves anything else alone.
local function TakeOff(spellID, slot)
	if GetCursorInfo() then
		-- Picking up the slot would put the cursor's action into it.
		return
	end
	local actionType, id = GetActionInfo(slot)
	if actionType == "spell" and id == spellID then
		PickupAction(slot)
		ClearCursor()
	end
end

local function OnSpellPushed(_, spellID, slot)
	if C_CVar.GetCVarBool(CVAR) or not spellID or not slot then
		return
	end
	-- Action slots can't be changed in combat.
	ns.RunAfterCombat(function()
		TakeOff(spellID, slot)
	end)
end

function ns.KeepPushedSpellsOffBars()
	ns.RegisterEvent("SPELL_PUSHED_TO_ACTIONBAR", OnSpellPushed)
end
