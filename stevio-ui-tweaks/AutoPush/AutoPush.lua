local ns = StevioUI

local AutoPush = ns.RegisterModule("autoPush", {})

-- The game puts newly learned spells (a new rank, a talent, the spells of the
-- other spec after a switch) into a free action slot, even when the spell is
-- already on a bar. The AutoPushSpellToActionBar CVar turns that off; the
-- client has no option for it in its menus. It is the one setting the addon
-- writes (#117, the player's choice), and only when it isn't off already.
-- Should the client still push a spell, it is taken off the slot again.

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

function AutoPush:OnEnable()
	if C_CVar.GetCVar(CVAR) ~= "0" then
		C_CVar.SetCVar(CVAR, "0") -- allowed: tests/no_settings_writes_test.lua
	end
	ns.RegisterEvent("SPELL_PUSHED_TO_ACTIONBAR", OnSpellPushed)
end
