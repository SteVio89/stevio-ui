local _, ns = ...

-- Text helpers shared by the modules: trimming, dates, item links and
-- keyboard shortcuts. Kept free of WoW API calls (IsMacClient is optional),
-- so the stores and their tests under plain Lua can use them;
-- tests/text_test.lua checks them.

-- Whether an addon name is stevio-ui or one of its parts (stevio-ui-chat, ...),
-- as the client names addons in events and frame owners.
function ns.IsOwnAddon(name)
	return name == "stevio-ui" or (type(name) == "string" and name:sub(1, 10) == "stevio-ui-")
end

-- The text without leading and trailing whitespace; "" for nil.
function ns.Trim(text)
	return (text or ""):match("^%s*(.-)%s*$")
end

-- Like ns.Trim, but nil instead of an empty text, for optional fields.
function ns.TrimOrNil(text)
	local trimmed = ns.Trim(text)
	return trimmed ~= "" and trimmed or nil
end

-- The first non-empty line of a text, trimmed, for lists.
function ns.FirstLine(text)
	return (text or ""):match("^%s*([^\n]-)%s*\n") or ns.Trim(text)
end

-- A date as the client's language writes it: "24.12." or "12/24", with the
-- year "24.12.25" or "12/24/25". Times are added by the caller, which keeps
-- its own separator.
function ns.FormatDate(time, withYear)
	if withYear then
		return date(ns.T("%m/%d/%y", "%d.%m.%y"), time)
	end
	return date(ns.T("%m/%d", "%d.%m."), time)
end

-- The display name of a hyperlink ("[Linen Cloth]" without the brackets), or
-- the text itself when it holds no hyperlink.
function ns.LinkName(link)
	return link:match("|h%[(.-)%]|h") or link:match("|h(.-)|h") or link
end

-- Color of the link text as "ffrrggbb", nil when it has none.
function ns.LinkColor(link)
	return link and link:match("|c(%x%x%x%x%x%x%x%x)")
end

-- Red, green and blue (0 to 1) of a color as "ffrrggbb".
function ns.HexToRGB(hex)
	return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

-- A shortcut with `key` as the player presses it: "Cmd+C" on a Mac,
-- "Ctrl+C" ("Strg+C" in German) elsewhere.
function ns.ShortcutKey(key)
	if IsMacClient and IsMacClient() then
		return "Cmd+" .. key
	end
	return ns.T("Ctrl+", "Strg+") .. key
end
