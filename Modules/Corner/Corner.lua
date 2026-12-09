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

-- Bound to a key even before the module is enabled; then there is nothing to toggle.
function ns.ToggleCorner()
	if not corner then
		return
	end
	local hidden = not corner:IsHidden()
	StevioUIState.cornerHidden = hidden or nil
	corner:SetHidden(hidden)
end

function Corner:OnEnable()
	-- The mark toolbar is missing while the marks module is off. The micro
	-- menu is the buttons' own frame rather than their Edit Mode container,
	-- so it stays hidden wherever Blizzard reparents it.
	local frames = {}
	for _, frame in pairs({ Minimap, _G.StevioUI_MarkBar, MicroMenu }) do
		frames[#frames + 1] = frame
	end
	-- The mark toolbar holds secure buttons, so only it waits for the end of
	-- combat; the other frames hide at once. Blizzard re-shows the map on its
	-- own (minimap cluster, tutorials), which is undone.
	corner = ns.ManageShown(frames, { immediate = true })
	if StevioUIState.cornerHidden == true then
		corner:SetHidden(true)
	end
end
