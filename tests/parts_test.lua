-- Run with: lua tests/parts_test.lua  (from the repo root)
-- The parts (stevio-ui-chat, ...) share the core's namespace, but each can be
-- turned off on its own, and they load in no known order (#120). So a part
-- uses another part's ns fields only where it checks them for nil first, and
-- never another part's config. Guards against a new link between parts that
-- would break when the other part is off: such a link goes into LINKS once
-- its uses are checked for nil.
local check, _, fake = dofile("tests/helpers.lua")

-- Field -> what may use it, besides its own part.
local LINKS = {
	-- The roll cards hang below the notch, or near the screen top without it.
	NotchBottom = { ["stevio-ui-loot"] = true },
	-- The news band gives way to the roll cards.
	RollCards = { ["stevio-ui-notch"] = true },
	-- The roll cards (setting it) keep the island closed while they show.
	NotchBlocked = { ["stevio-ui-notch"] = true },
}

local files = fake.Lines("git ls-files 'stevio-ui*/*.lua'")
check(#files > 0, "addon files are listed by git")

local function Code(path)
	-- Without comments, which name other parts' things freely.
	return (fake.Read(path) .. "\n"):gsub("%-%-[^\n]*", "")
end

-- The part each ns field and config section is defined in.
local fieldPart, configPart = {}, {}
for _, path in ipairs(files) do
	local addon = path:match("^([^/]+)/")
	local code = Code(path)
	for name in code:gmatch("\nfunction ns%.([%w_]+)") do
		fieldPart[name] = fieldPart[name] or addon
	end
	for name in ("\n" .. code):gmatch("\n%s*ns%.([%w_]+)%s*=") do
		fieldPart[name] = fieldPart[name] or addon
	end
	for name in ("\n" .. code):gmatch("\nns%.config%.([%w_]+)%s*=") do
		configPart[name] = addon
	end
end
check(fieldPart.RollCards == "stevio-ui-loot" and fieldPart.NotchBottom == "stevio-ui-notch", "fields found")
check(configPart.chat == "stevio-ui-chat", "config sections found")

local failures = {}
for _, path in ipairs(files) do
	local addon = path:match("^([^/]+)/")
	local code = Code(path)
	for name in code:gmatch("ns%.([%w_]+)") do
		local owner = fieldPart[name]
		if owner and owner ~= "stevio-ui" and owner ~= addon and not (LINKS[name] and LINKS[name][addon]) then
			failures[#failures + 1] = ("%s uses ns.%s of %s"):format(path, name, owner)
		end
	end
	for name in code:gmatch("config%.([%w_]+)") do
		local owner = configPart[name]
		if owner and owner ~= "stevio-ui" and owner ~= addon then
			failures[#failures + 1] = ("%s reads config.%s of %s"):format(path, name, owner)
		end
	end
end
check(#failures == 0, "links between parts:\n" .. table.concat(failures, "\n"))

-- Each listed link is still in use, and still guarded: its uses test the
-- field before calling it (`ns.Name and`, `ns.Name or`, `ns.Name ~= nil`).
for name, users in pairs(LINKS) do
	for addon in pairs(users) do
		local used, guarded = false, true
		for _, path in ipairs(files) do
			if path:match("^([^/]+)/") == addon then
				local code = Code(path)
				for at in code:gmatch("()ns%." .. name .. "%f[^%w_]") do
					used = true
					local after = code:sub(at + #name + 3, at + #name + 12)
					local isGuard = after:match("^%s*and") or after:match("^%s*or") or after:match("^%s*~=%s*nil")
					local isSet = after:match("^%s*=[^=]")
					local before = code:sub(math.max(1, at - 40), at - 1)
					local guardedBefore = before:match("ns%." .. name .. "%s+and%s*$")
						or before:match("ns%." .. name .. "%s*~=%s*nil%s+and%s*$")
					if not (isGuard or isSet or guardedBefore) then
						guarded = false
					end
				end
			end
		end
		check(used, addon .. " still uses ns." .. name .. " (or drop it from LINKS)")
		check(guarded, addon .. " checks ns." .. name .. " for nil before using it")
	end
end

print("parts tests passed")
