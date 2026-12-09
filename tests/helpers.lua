-- Shared by the tests: `local check, loadAddonFile = dofile("tests/helpers.lua")`.

-- WoW's xpcall passes extra arguments on to the function (ns.SafeCall relies
-- on it); plain Lua 5.1's doesn't, so they go through a closure here.
if not rawget(_G, "stevioXpcallShim") then
	_G.stevioXpcallShim = true
	local nativeXpcall = xpcall
	_G.xpcall = function(fn, handler, ...)
		local args, count = { ... }, select("#", ...)
		return nativeXpcall(function()
			return fn(unpack(args, 1, count))
		end, handler)
	end
end

-- Fails the test at the caller's line.
local function check(cond, msg)
	if not cond then
		error("FAIL: " .. msg, 2)
	end
end

-- Runs an addon file the way the client does, with the addon name and a
-- namespace table, and returns that namespace.
local function loadAddonFile(path, ns)
	ns = ns or {}
	-- The client loads Core/Text.lua's pure helpers before any module.
	if path ~= "Core/Text.lua" and not ns.Trim then
		assert(loadfile("Core/Text.lua"))("stevio-ui", ns)
	end
	assert(loadfile(path))("stevio-ui", ns)
	return ns
end

return check, loadAddonFile
