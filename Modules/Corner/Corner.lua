local _, ns = ...

-- The lower right corner hides and shows as one, by key: the minimap with the
-- icons on it (mail, tracking, looking-for-group eye), the mark toolbar on its
-- top edge and the micro menu below it. The vehicle leave button stays, as
-- it's only there when it's needed. Whether the corner is hidden is kept in
-- StevioUIState, so it stays that way across sessions.
-- Loaded after the modules that build these frames (see stevio-ui.toc).
local Corner = ns.RegisterModule("corner", {})

-- Set up once the module is enabled (ns.ManageShown).
local corner
-- The secure button the corner key clicks while the mark toolbar exists.
local toggle

local BINDING = "STEVIOUI_TOGGLE_CORNER"

-- The mark toolbar holds secure buttons, so addon code can't hide it in
-- combat, and at alpha 0 its buttons would still take clicks. The corner key
-- therefore clicks a secure button whose snippet hides and shows the toolbar
-- in combat too; the rest follows in its OnClick (Corner.Toggled).
local TOGGLE_SNIPPET = [=[
	local hidden = not self:GetAttribute("cornerHidden")
	self:SetAttribute("cornerHidden", hidden)
	local bar = self:GetFrameRef("markBar")
	if hidden then
		bar:Hide()
	else
		bar:Show()
	end
]=]

local function SetHidden(hidden)
	StevioUIState.cornerHidden = hidden or nil
	corner:SetHidden(hidden)
end

-- The secure button's state follows a change made without it (out of combat).
local function SyncToggle()
	if toggle then
		toggle:SetAttribute("cornerHidden", corner:IsHidden())
	end
end

-- Bound to a key even before the module is enabled; then there is nothing to
-- toggle. With the toolbar the key normally clicks the secure button
-- instead (BindKeys); this path remains for when that binding isn't set yet.
function ns.ToggleCorner()
	if not corner then
		return
	end
	SetHidden(not corner:IsHidden())
	ns.RunAfterCombat(SyncToggle)
end

-- The keys bound now, joined, so a change of an override binding (which
-- fires UPDATE_BINDINGS itself) doesn't bind them again.
local boundKeys

-- The player's keys for the corner click the secure button; set again when
-- the keybindings change. Override bindings can't change in combat.
local function BindKeys()
	local keys = { GetBindingKey(BINDING) }
	local joined = table.concat(keys, " ")
	if joined == boundKeys then
		return
	end
	boundKeys = joined
	ClearOverrideBindings(toggle)
	for _, key in ipairs(keys) do
		SetOverrideBindingClick(toggle, false, key, toggle:GetName())
	end
end

local function CreateToggle(markBar)
	toggle = CreateFrame("Button", "StevioUI_CornerToggle", UIParent, "SecureHandlerClickTemplate")
	toggle:SetFrameRef("markBar", markBar)
	toggle:SetAttribute("_onclick", TOGGLE_SNIPPET)
	toggle:SetAttribute("cornerHidden", corner:IsHidden())
	-- After the snippet: the frames that may change in combat, and the saved state.
	toggle:HookScript("OnClick", function(button)
		SetHidden(button:GetAttribute("cornerHidden") == true)
	end)
	BindKeys()
	ns.RegisterEvent("UPDATE_BINDINGS", function()
		ns.RunAfterCombat(BindKeys)
	end)
end

function Corner:OnEnable()
	-- The mark toolbar is missing while the marks module is off. The micro
	-- menu is the buttons' own frame rather than their Edit Mode container,
	-- so it stays hidden wherever Blizzard reparents it.
	local markBar = _G.StevioUI_MarkBar
	local frames = {}
	for _, frame in pairs({ Minimap, markBar, MicroMenu }) do
		frames[#frames + 1] = frame
	end
	-- The mark toolbar holds secure buttons, so only it waits for the end of
	-- combat (unless the secure button hides it); the other frames hide at
	-- once. Blizzard re-shows the map on its own (minimap cluster, tutorials),
	-- which is undone.
	corner = ns.ManageShown(frames, { immediate = true })
	if StevioUIState.cornerHidden == true then
		corner:SetHidden(true)
	end
	if markBar then
		ns.RunAfterCombat(function()
			CreateToggle(markBar)
		end)
	end
end
