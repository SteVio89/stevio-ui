-- Run with: lua tests/notes_window_test.lua  (from the repo root)
-- The notes window's item drop target: it only takes the mouse while an
-- item is held, from the very first open on, so the Items list stays
-- clickable.
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

-- Frames start shown, and Show/Hide run OnShow/OnHide as in the game.
_G.CreateFrame = function(kind, name, parent)
	local frame = fake.CreateFrame(kind, name, parent)
	frame.mouse = kind == "Button"
	function frame:EnableMouse(enable)
		self.mouse = not not enable
	end
	function frame:Show()
		if not self.shown then
			self.shown = true
			if self.scripts.OnShow then
				self.scripts.OnShow(self)
			end
		end
	end
	function frame:Hide()
		if self.shown then
			self.shown = false
			if self.scripts.OnHide then
				self.scripts.OnHide(self)
			end
		end
	end
	return frame
end
_G.UIParent = fake.NewWidget("Frame")
_G.UISpecialFrames = {}
_G.tinsert = table.insert
_G.time = function()
	return 1000
end
_G.date = os.date
_G.issecretvalue = fake.IsSecret
_G.CreateColor = function(r, g, b, a)
	return { r = r, g = g, b = b, a = a }
end
_G.PixelUtil = {
	ConvertPixelsToUIForRegion = function()
		return 1
	end,
}
_G.STANDARD_TEXT_FONT = "font"
_G.ChatFontNormal = {}
_G.GameTooltip = fake.NewWidget("GameTooltip")
_G.GameTooltip_Hide = function() end
local cursor
_G.GetCursorInfo = function()
	return cursor
end
_G.ClearCursor = function()
	cursor = nil
end
_G.C_Item = {
	GetItemNameByID = function() end,
	RequestLoadItemDataByID = function() end,
	GetItemQualityByID = function() end,
	GetItemIconByID = function() end,
}

local registered = {}
local ns = {
	config = {},
	name = "stevio-ui",
	T = function(english)
		return english
	end,
	RegisterModule = function(name, module)
		module.name = name
		return module
	end,
	RegisterModuleCommand = function() end,
	RegisterEvent = function(event, handler)
		registered[event] = handler
	end,
	UnregisterEvent = function(event)
		registered[event] = nil
	end,
	Print = function() end,
}
loadAddonFile("Core/Config.lua", ns)
loadAddonFile("Core/Theme.lua", ns)
loadAddonFile("Core/Util.lua", ns)
loadAddonFile("Core/Kit.lua", ns)
for _, file in ipairs({ "Config", "Store", "Widgets", "Window" }) do
	loadAddonFile("Modules/Notes/" .. file .. ".lua", ns)
end
ns.Notes = { store = ns.NotesStore.New(nil) }
local Window = ns.NotesWindow

-- First open of the session, on the Items tab.
Window.Open("items")
local drop = StevioUI_Notes.drop
check(StevioUI_Notes.shown and drop.shown, "open on the items tab with the drop target")
check(not drop.mouse, "the drop target lets clicks through to the list")
check(registered.CURSOR_CHANGED, "the cursor is watched")
cursor = "item"
registered.CURSOR_CHANGED()
check(drop.mouse, "takes the mouse while an item is held")
cursor = nil
registered.CURSOR_CHANGED()
check(not drop.mouse, "lets go once the item is put down")
Window.Toggle()
check(not StevioUI_Notes.shown and not registered.CURSOR_CHANGED, "closed, the cursor isn't watched")
print("drop target ok")

print("notes window tests passed")
