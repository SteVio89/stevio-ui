-- Shared by the tests:
-- `local check, loadAddonFile, fake = dofile("tests/helpers.lua")`.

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

-- Blizzard's color helper (Blizzard_SharedXML/ColorUtil.lua), which addon
-- files may take at load.
if not rawget(_G, "RGBToColorCode") then
	_G.RGBToColorCode = function(r, g, b)
		return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255)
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

-- Fakes of the client shared by the tests. Each behaves like the real thing
-- where a test could tell the difference, so a test can't pass or fail for a
-- reason that can't happen in the game.
local fake = {}

-- The output lines of a shell command.
function fake.Lines(command)
	local list = {}
	local pipe = io.popen(command)
	for line in pipe:lines() do
		list[#list + 1] = line
	end
	pipe:close()
	return list
end

-- A file's whole text.
function fake.Read(path)
	local file = assert(io.open(path))
	local text = file:read("*a")
	file:close()
	return text
end

local function Pack(...)
	return { n = select("#", ...), ... }
end

-- hooksecurefunc([table,] name, hook): the hook runs after the original with
-- the same arguments, and the caller gets the original's results. Without a
-- table it hooks the global function of that name.
function fake.HookSecureFunc(target, name, hook)
	if type(target) == "string" then
		target, name, hook = _G, target, name
	end
	local original = target[name]
	assert(type(original) == "function", "hooksecurefunc: " .. tostring(name) .. " is not a function")
	target[name] = function(...)
		local results = Pack(original(...))
		hook(...)
		return unpack(results, 1, results.n)
	end
end

-- Combat lockdown and ns.RunAfterCombat as Core/Init.lua has them: in
-- combat a function waits, and one queued again only runs once, at its
-- latest position. `combat.active` is the lockdown, `combat.queue` what
-- waits, and End() leaves combat and runs it.
function fake.Combat()
	local combat = { active = false, queue = {} }
	function combat.InCombatLockdown()
		return combat.active
	end
	function combat.RunAfterCombat(fn)
		if not combat.active then
			fn()
			return
		end
		for i, queued in ipairs(combat.queue) do
			if queued == fn then
				table.remove(combat.queue, i)
				break
			end
		end
		combat.queue[#combat.queue + 1] = fn
	end
	function combat.End()
		combat.active = false
		local pending = combat.queue
		combat.queue = {}
		for _, fn in ipairs(pending) do
			fn()
		end
	end
	return combat
end

-- Secret values (combat, encounters): code may hold them and pass them on,
-- and issecretvalue() tells them apart, but comparing them, calculating,
-- indexing, taking the length or calling one raises an error in the client,
-- so code that does so without asking issecretvalue() fails the test too.
-- Joining one into a string gives a secret string, and type() tells the
-- type of the hidden value. Plain Lua can't refuse a secret compared with
-- a value of another type (`secret == "x"` is just false) or used as a table
-- key; the client refuses those as well.
local secrets = setmetatable({}, { __mode = "k" })
local secretPrototype = newproxy(true)
local secretMeta = getmetatable(secretPrototype)
local function Refuse()
	error("attempt to use a secret value", 2)
end
for _, event in ipairs({ "eq", "lt", "le", "add", "sub", "mul", "div", "mod", "pow", "unm", "len" }) do
	secretMeta["__" .. event] = Refuse
end
secretMeta.__index = Refuse
secretMeta.__newindex = Refuse
secretMeta.__call = Refuse
local function Unwrap(value)
	if value ~= nil and secrets[value] then
		return secrets[value].value
	end
	return value
end
secretMeta.__concat = function(left, right)
	return fake.Secret(Unwrap(left) .. Unwrap(right))
end
secretMeta.__tostring = function()
	return "<secret>"
end

function fake.Secret(value)
	local secret = newproxy(secretPrototype)
	secrets[secret] = { value = value }
	return secret
end

-- issecretvalue
function fake.IsSecret(value)
	return value ~= nil and secrets[value] ~= nil
end

-- What a secret stands for, for the test's own checks.
function fake.Reveal(secret)
	assert(fake.IsSecret(secret), "not a secret")
	return secrets[secret].value
end

local rawType = type
_G.type = function(value)
	return rawType(Unwrap(value))
end

return check, loadAddonFile, fake
