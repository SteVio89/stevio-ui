-- Run with: lua tests/toc_test.lua  (from the repo root)
-- The tests load addon files by path, the client only what stevio-ui.toc
-- lists, in its order. Guards against a file missing from the toc (it never
-- loads in the game), a toc entry without its file, and a file that takes
-- `ns.Name` at load before the file defining it has run.
local check, _, fake = dofile("tests/helpers.lua")

-- The toc's files, with the client's backslashes as slashes.
local toc, position = {}, {}
for line in fake.Read("stevio-ui.toc"):gmatch("[^\r\n]+") do
	if not line:match("^%s*#") and line:match("%S") then
		local path = line:match("^%s*(.-)%s*$"):gsub("\\", "/")
		check(not position[path], path .. " is listed once")
		toc[#toc + 1] = path
		position[path] = #toc
	end
end
check(#toc > 0, "the toc lists files")

-- Both ways: every addon file is listed, every listed file exists.
local files = fake.Lines("git ls-files 'Core/*.lua' 'Modules/*.lua' 'Modules/*.xml'")
check(#files > 0, "addon files are listed by git")
local onDisk = {}
for _, path in ipairs(files) do
	onDisk[path] = true
	check(position[path], path .. " is in stevio-ui.toc")
end
for _, path in ipairs(toc) do
	check(onDisk[path], "stevio-ui.toc lists " .. path .. ", which git doesn't know")
	local file = io.open(path)
	check(file, "stevio-ui.toc lists " .. path .. ", which doesn't exist")
	file:close()
end

-- A module's Config.lua comes before its other files: they read its
-- defaults at load.
for _, path in ipairs(toc) do
	local dir = path:match("^(Modules/[^/]+)/")
	local config = dir and dir .. "/Config.lua"
	if config and position[config] and path ~= config then
		check(position[config] < position[path], config .. " comes before " .. path)
	end
end

-- The ns fields each file defines at its top level, and the ones it reads
-- there through `local x = ns.Name`.
local definedBy = {}
local failures = {}
for index, path in ipairs(toc) do
	if path:match("%.lua$") then
		local lineNumber = 0
		for line in fake.Read(path):gmatch("([^\n]*)\n?") do
			lineNumber = lineNumber + 1
			local name = line:match("^function ns%.([%w_]+)") or line:match("^ns%.([%w_]+)%s*=")
			if name and not definedBy[name] then
				definedBy[name] = { index = index, line = lineNumber }
			end
			local values = line:match("^local%s+[%w_,%s]-=%s*(.*)$")
			for read in (values or ""):gmatch("ns%.([%w_]+)") do
				local at = definedBy[read]
				local defined = at and (at.index < index or (at.index == index and at.line < lineNumber))
				if not defined then
					failures[#failures + 1] = ("%s:%d reads ns.%s before it is defined"):format(path, lineNumber, read)
				end
			end
		end
	end
end
check(#failures == 0, "load order:\n" .. table.concat(failures, "\n"))
