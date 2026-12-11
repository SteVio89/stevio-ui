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

-- Runs an addon file the way the client does, with its addon's name (the
-- folder: stevio-ui or a part like stevio-ui-chat) and the namespace, and
-- returns that namespace. The core gets it from the client, the parts from
-- the global StevioUI the core sets, so the namespace is both.
local function loadAddonFile(path, ns)
	ns = ns or {}
	_G.StevioUI = ns
	-- The client loads the core's pure helpers (Text.lua) before any part.
	if path ~= "stevio-ui/Core/Text.lua" and not ns.Trim then
		assert(loadfile("stevio-ui/Core/Text.lua"))("stevio-ui", ns)
	end
	assert(loadfile(path))(path:match("^([^/]+)/"), ns)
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

-- Combat lockdown and ns.RunAfterCombat as stevio-ui/Core/Init.lua has them: in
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

-- A fake widget for the smoke tests: remembers points, sizes, texts and
-- scripts. Any other method of the client's widgets (widget_methods.lua)
-- does nothing; a name that is none is nil, as in the game,
-- so a misspelled or missing method fails the test when called, and a
-- child the code tests for (frame.ScrollBar) is nil until set.
local widgetMethods = {
	GetWidth = function(self)
		return self.width
	end,
	GetHeight = function(self)
		return self.height
	end,
	SetWidth = function(self, width)
		assert(type(width) == "number", "SetWidth needs a number")
		self.width = width
	end,
	SetHeight = function(self, height)
		assert(type(height) == "number", "SetHeight needs a number")
		self.height = height
	end,
	SetSize = function(self, width, height)
		assert(type(width) == "number" and type(height) == "number", "SetSize needs numbers")
		self.width, self.height = width, height
	end,
	GetStringWidth = function(self)
		return #(self.text or "") * 6
	end,
	GetStringHeight = function(self)
		return self.text ~= "" and 14 or 0
	end,
	GetSize = function(self)
		return self.width, self.height
	end,
	SetText = function(self, text)
		self.text = text ~= nil and tostring(text) or ""
	end,
	SetFormattedText = function(self, format, ...)
		self.text = format:format(...)
	end,
	GetText = function(self)
		return self.text
	end,
	Show = function(self)
		self.shown = true
	end,
	Hide = function(self)
		self.shown = false
	end,
	SetShown = function(self, shown)
		self.shown = not not shown
	end,
	IsShown = function(self)
		return self.shown
	end,
	SetScript = function(self, name, fn)
		self.scripts[name] = fn
	end,
	HookScript = function(self, name, fn)
		self.scripts[name] = fn
	end,
	GetScript = function(self, name)
		return self.scripts[name]
	end,
	GetVerticalScroll = function()
		return 0
	end,
	GetMinMaxValues = function()
		return 0, 0
	end,
	GetValue = function()
		return 0
	end,
	HasFocus = function()
		return false
	end,
	GetPoint = function()
		return "CENTER", nil, "CENTER", 0, 0
	end,
	GetParent = function(self)
		return self.parent
	end,
	GetName = function(self)
		return self.name
	end,
	GetFrameLevel = function()
		return 1
	end,
	GetHighlightTexture = function()
		return fake.NewWidget("Texture")
	end,
	CreateTexture = function(self)
		local texture = fake.NewWidget("Texture")
		texture.parent = self
		return texture
	end,
	CreateMaskTexture = function()
		return fake.NewWidget("MaskTexture")
	end,
	CreateFontString = function(self)
		local text = fake.NewWidget("FontString")
		text.parent = self
		return text
	end,
	SetPoint = function(_, point, ...)
		assert(type(point) == "string", "SetPoint needs a point")
		local relative = ...
		assert(relative == nil or type(relative) ~= "string" or relative:match("^[A-Z]+$"), "bad relative point")
	end,
}
local knownMethods = {}
for _, name in ipairs(dofile("tests/widget_methods.lua")) do
	knownMethods[name] = true
end
local function Noop() end
local Widget = {
	__index = function(_, name)
		return widgetMethods[name] or (knownMethods[name] and Noop) or nil
	end,
}

function fake.NewWidget(kind)
	return setmetatable(
		{ kind = kind, scripts = {}, width = 100, height = 20, shown = true, text = "", children = {} },
		Widget
	)
end

-- CreateFrame: a named frame is also a global, as in the game.
function fake.CreateFrame(kind, name, parent)
	local frame = fake.NewWidget(kind)
	frame.parent, frame.name = parent, name
	if name then
		_G[name] = frame
	end
	return frame
end

return check, loadAddonFile, fake
