local ns = StevioUI

local PlayerFrameModule = ns.RegisterModule("playerFrame", {})

-- Blizzard's player frame is reduced to its portrait (#119): the portrait is
-- what you right-click for your own menu, the bars and the frame art around
-- them aren't needed. PlayerFrame itself is an Edit Mode system and a secure
-- unit button, so it is left alone (it keeps its place, its size and its
-- clicks, and can still be moved); only parts inside it fade out. Clicks on
-- the invisible bars reach PlayerFrame like clicks on the portrait.

-- Paths from _G. Frames fade and stop taking the mouse; textures and texts
-- only fade. Missing ones are skipped (they differ between client versions).
local FRAMES = {
	{ "PlayerFrame", "PlayerFrameContent", "PlayerFrameContentMain", "HealthBarsContainer" },
	{ "PlayerFrame", "PlayerFrameContent", "PlayerFrameContentMain", "ManaBarArea" },
	{ "AlternatePowerBar" },
	-- The class resources Blizzard hangs under the frame.
	{ "PlayerFrameBottomManagedFramesContainer" },
	{ "PlayerBottomManagedFrameContainer" },
	-- The older player frame's names.
	{ "PlayerFrameHealthBar" },
	{ "PlayerFrameManaBar" },
	{ "PlayerFrameAlternateManaBar" },
}
local REGIONS = {
	{ "PlayerFrame", "PlayerFrameContainer", "FrameTexture" },
	{ "PlayerFrame", "PlayerFrameContainer", "AlternatePowerFrameTexture" },
	{ "PlayerFrame", "PlayerFrameContainer", "VehicleFrameTexture" },
	-- The rest and combat glow, shaped like the frame art.
	{ "PlayerFrame", "PlayerFrameContent", "PlayerFrameContentMain", "StatusTexture" },
	{ "PlayerName" },
	{ "PlayerLevelText" },
	{ "PlayerFrameTexture" },
	{ "PlayerStatusTexture" },
}

local function Resolve(path)
	local value = _G
	for _, key in ipairs(path) do
		value = type(value) == "table" and value[key] or nil
	end
	return value
end

-- Blizzard sets the alpha of some of these itself (the status glow pulses);
-- it goes straight back to 0.
local function KeepInvisible(region)
	local setting = false
	region:SetAlpha(0)
	hooksecurefunc(region, "SetAlpha", function(self, alpha)
		if alpha ~= 0 and not setting then
			setting = true
			self:SetAlpha(0)
			setting = false
		end
	end)
end

function PlayerFrameModule:OnEnable()
	local done = {}
	for _, path in ipairs(FRAMES) do
		local frame = Resolve(path)
		if frame and not done[frame] then
			done[frame] = true
			ns.FadeAndMute(frame):SetHidden(true)
			KeepInvisible(frame)
		end
	end
	for _, path in ipairs(REGIONS) do
		local region = Resolve(path)
		if region and not done[region] then
			done[region] = true
			KeepInvisible(region)
		end
	end
end
