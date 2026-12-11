-- Run with: lua tests/toc_test.lua  (from the repo root)
-- The tests load addon files by path, the client only what each addon's toc
-- lists, in its order. Guards against a file missing from its toc (it never
-- loads in the game), a toc entry without its file, a part that doesn't
-- depend on the core, and a file that takes `ns.Name` at load before the
-- file defining it has run.
local check, _, fake = dofile("tests/helpers.lua")

local CORE = "stevio-ui"

-- An addon's toc: its metadata and its files as repo paths, in load order.
local function ReadToc(addon)
	local tocPath = addon .. "/" .. addon .. ".toc"
	local meta, files, position = {}, {}, {}
	for line in fake.Read(tocPath):gmatch("[^\r\n]+") do
		local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
		if key then
			meta[key] = value
		elseif not line:match("^%s*#") and line:match("%S") then
			local path = addon .. "/" .. line:match("^%s*(.-)%s*$"):gsub("\\", "/")
			check(not position[path], path .. " is listed once in " .. tocPath)
			files[#files + 1] = path
			position[path] = #files
		end
	end
	check(#files > 0, tocPath .. " lists files")
	return { meta = meta, files = files, position = position, path = tocPath }
end

-- The addons: every top-level folder named stevio-ui*, each with its toc.
local addons, tocs = {}, {}
for _, path in ipairs(fake.Lines("git ls-files 'stevio-ui*/*.toc'")) do
	local addon, name = path:match("^([^/]+)/([^/]+)%.toc$")
	check(addon and addon == name, path .. " is named after its folder and lies at its top")
	addons[#addons + 1] = addon
	tocs[addon] = ReadToc(addon)
end
check(tocs[CORE], "the core has a toc")
check(#addons > 1, "the parts have tocs")

-- Every addon file is listed in its addon's toc, every listed file exists.
local files = fake.Lines("git ls-files 'stevio-ui*/*.lua' 'stevio-ui*/*.xml'")
check(#files > 0, "addon files are listed by git")
local onDisk = {}
for _, path in ipairs(files) do
	onDisk[path] = true
	local addon = path:match("^([^/]+)/")
	local toc = tocs[addon]
	-- The client reads Bindings.xml by itself.
	if not path:match("^[^/]+/Bindings%.xml$") then
		check(toc and toc.position[path], path .. " is in " .. addon .. ".toc")
	end
end
for _, addon in ipairs(addons) do
	for _, path in ipairs(tocs[addon].files) do
		check(onDisk[path], tocs[addon].path .. " lists " .. path .. ", which git doesn't know")
		local file = io.open(path)
		check(file, tocs[addon].path .. " lists " .. path .. ", which doesn't exist")
		file:close()
	end
end

-- The same metadata everywhere, and the parts load after the core.
local core = tocs[CORE].meta
check(core["X-Curse-Project-ID"], "the core carries the CurseForge project")
for _, addon in ipairs(addons) do
	local meta = tocs[addon].meta
	check(meta.Title == addon, addon .. " is titled after its folder")
	check(meta.Interface == core.Interface, addon .. " has the core's interface version")
	check(meta.Version == "@project-version@", addon .. " gets the release's version")
	check(meta.IconTexture == core.IconTexture, addon .. " shows the core's icon")
	if addon ~= CORE then
		check(meta.Dependencies == CORE, addon .. " depends on the core")
	end
end

-- A module's Config.lua comes before its other files: they read its
-- defaults at load. (The core's Config.lua fills in the table Init.lua makes.)
for _, addon in ipairs(addons) do
	local toc = tocs[addon]
	for _, path in ipairs(toc.files) do
		local dir = path:match("^([^/]+/[^/]+)/")
		local config = dir and dir .. "/Config.lua"
		if addon ~= CORE and config and toc.position[config] and path ~= config then
			check(toc.position[config] < toc.position[path], config .. " comes before " .. path)
		end
	end
end

-- The ns fields each file defines at its top level, and the ones it reads
-- there through `local x = ns.Name`. A part loads after the core, but in no
-- known order to the other parts: it may only read the core's fields and
-- its own at load.
local function Definitions(definedBy, toc, order, failures)
	for _, path in ipairs(toc.files) do
		if path:match("%.lua$") then
			order = order + 1
			local lineNumber = 0
			for line in fake.Read(path):gmatch("([^\n]*)\n?") do
				lineNumber = lineNumber + 1
				local name = line:match("^function ns%.([%w_]+)") or line:match("^ns%.([%w_]+)%s*=")
				if name and not definedBy[name] then
					definedBy[name] = { index = order, line = lineNumber }
				end
				local values = line:match("^local%s+[%w_,%s]-=%s*(.*)$")
				for read in (values or ""):gmatch("ns%.([%w_]+)") do
					local at = definedBy[read]
					local defined = at and (at.index < order or (at.index == order and at.line < lineNumber))
					if not defined then
						failures[#failures + 1] = ("%s:%d reads ns.%s before it is defined"):format(
							path,
							lineNumber,
							read
						)
					end
				end
			end
		end
	end
	return order
end

local failures = {}
local coreDefined = {}
local coreFiles = Definitions(coreDefined, tocs[CORE], 0, failures)
for _, addon in ipairs(addons) do
	if addon ~= CORE then
		local definedBy = {}
		for name, at in pairs(coreDefined) do
			definedBy[name] = at
		end
		Definitions(definedBy, tocs[addon], coreFiles, failures)
	end
end
check(#failures == 0, "load order:\n" .. table.concat(failures, "\n"))

print("toc tests passed")
