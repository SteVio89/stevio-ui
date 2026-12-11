local _, ns = ...

-- The addon's keys (the modules' toggleKey, the healing's keys) are override
-- bindings: they last for the session only and are never saved, so the
-- player's own keybindings stay as they are in Blizzard's menu (#117). While the addon runs, they take
-- precedence over a saved binding of the same key. The commands are also in
-- Blizzard's keybinding menu (Bindings.xml) for other keys.

local owner

-- Binds `key` to the binding `command` (or, with `button`, to a click on the
-- named button with `mouseButton`). Override bindings can't change in combat.
local function Bind(key, command, button, mouseButton)
	if not key or key == "" then
		return
	end
	ns.RunAfterCombat(function()
		owner = owner or CreateFrame("Frame")
		if button then
			SetOverrideBindingClick(owner, false, key, button, mouseButton)
		else
			SetOverrideBinding(owner, false, key, command)
		end
	end)
end

function ns.BindSessionKey(key, command)
	Bind(key, command)
end

function ns.BindSessionKeyClick(key, button, mouseButton)
	Bind(key, nil, button, mouseButton)
end
