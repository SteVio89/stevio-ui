local ns = StevioUI

local Layout = ns.RegisterModule("layout", {})

-- For now only the dump (#122): the player's own layout, saved so the
-- layout's start values can be imported from it (docs/layout-design.md).

function Layout:OnEnable()
	ns.RegisterModuleCommand("layout", "layout", function(input)
		if input ~= "dump" then
			ns.Print("/sui layout dump")
			return
		end
		local key = ns.LayoutDump()
		ns.Print(
			ns.T(
				"layout saved as %s – /reload, then send WTF/Account/<account>/SavedVariables/stevio-ui-layout.lua",
				"Layout als %s gespeichert – /reload, dann WTF/Account/<Account>/SavedVariables/stevio-ui-layout.lua schicken"
			):format(key)
		)
	end)
end
