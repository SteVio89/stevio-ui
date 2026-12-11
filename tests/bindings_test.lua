-- Run with: lua tests/bindings_test.lua  (from the repo root)
-- Each part's Bindings.xml, its names (the part's Bindings.lua, .luacheckrc)
-- and the functions it calls fit together: a renamed function or binding
-- would otherwise only fail when the key is pressed in game.
local check, _, fake = dofile("tests/helpers.lua")
local Read = fake.Read

local luacheckrc = Read(".luacheckrc")

-- Every function defined on ns anywhere in the addons: the parts share the
-- core's namespace, StevioUI.
local defined = {}
for _, path in ipairs(fake.Lines("git ls-files 'stevio-ui*/*.lua'")) do
	for name in Read(path):gmatch("function ns%.([%w_]+)%(") do
		defined[name] = true
	end
end

local files = fake.Lines("git ls-files 'stevio-ui*/Bindings.xml'")
check(#files > 0, "the parts have bindings")
local seen = {}
for _, path in ipairs(files) do
	local addon = path:match("^([^/]+)/Bindings%.xml$")
	check(addon, path .. " lies at the top of its addon, where the client reads it")
	local xml = Read(path)
	local names = Read(addon .. "/Bindings.lua")
	local toc = Read(addon .. "/" .. addon .. ".toc")
	check(toc:find("\nBindings.lua\n", 1, true), addon .. ".toc loads Bindings.lua")

	local bindings, headers = {}, 0
	for attributes, body in xml:gmatch("<Binding ([^>]*)>(.-)</Binding>") do
		local name = attributes:match('name="([%w_]+)"')
		check(name, "binding without a name: " .. attributes)
		-- The names are the ones from before the split (#120), so the
		-- players' own keys for them still work.
		check(not seen[name], name .. " is bound in one part only")
		seen[name] = true
		bindings[name] = true
		local header = attributes:match('header="([%w_]+)"')
		if header then
			headers = headers + 1
			check(names:find("BINDING_HEADER_" .. header .. " = ", 1, true), header .. " is named in " .. addon)
			check(luacheckrc:find('"BINDING_HEADER_' .. header .. '"', 1, true), header .. " is allowed in .luacheckrc")
		end
		check(attributes:find('category="ADDONS"', 1, true), name .. " is listed under AddOns")
		check(names:find("BINDING_NAME_" .. name .. "%s*="), name .. " is named in " .. addon .. "/Bindings.lua")
		check(luacheckrc:find('"BINDING_NAME_' .. name .. '"', 1, true), name .. " is allowed in .luacheckrc")
		local fn = body:match("StevioUI%.([%w_]+)%(%)")
		check(fn, name .. " calls a StevioUI function")
		check(defined[fn], name .. " calls ns." .. fn .. ", which no file defines")
	end
	check(next(bindings), path .. " has bindings")
	check(headers == 1, path .. ": only the first binding opens the header")

	-- Names in Bindings.lua without a binding would show up empty.
	for name in names:gmatch("BINDING_NAME_([%w_]+)%s*=") do
		check(bindings[name], "BINDING_NAME_" .. name .. " has a binding in " .. path)
	end
end

print("bindings tests passed")
