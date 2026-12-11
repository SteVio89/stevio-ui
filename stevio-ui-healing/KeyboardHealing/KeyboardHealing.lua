local ns = StevioUI

local KeyboardHealing = ns.RegisterModule("keyboardHealing", {})
local config = ns.config.keyboardHealing

-- Healing by keyboard on Blizzard's own raid and party frames: the arrow
-- keys move from frame to frame and target the unit there, so spells work as
-- usual and Blizzard's target highlight shows where you are. Nothing of the
-- frames is changed; their clicks are only watched.
--
-- It has to keep working in combat, so the moving lives in restricted
-- snippets (Snippets.lua); Lua only hands them the frames, out of combat.
-- Frames Blizzard creates in combat (a raid growing mid-fight) join after it.

local Snippets = ns.KeyboardHealingSnippets

local TARGETER_NAME = "StevioUI_KeyTarget"
local MAX_RAID_FRAMES = 80

local controller
local frames = {}
local known, wrapped = {}, {}

-- Blizzard's classic party frames (the default for a party), its
-- raid-style party frames, its raid frames by group (keep groups together)
-- and its raid frames as one list (otherwise); those not made yet are left
-- out. Only the shown ones count when moving. The classic party frames
-- leave out the player, so your own frame (PlayerFrame) joins them while
-- they show; it is no part of the raid frames' grid.
local classic = {}
local function CollectFrames()
	local function Add(frame)
		if frame and frame:IsProtected() and not known[frame] then
			known[frame] = true
			frames[#frames + 1] = frame
			return true
		end
	end
	for index = 1, MAX_PARTY_MEMBERS or 4 do
		local frame = PartyFrame and PartyFrame["MemberFrame" .. index]
		if Add(frame) then
			classic[#classic + 1] = frame
		end
	end
	for index = 1, MEMBERS_PER_RAID_GROUP or 5 do
		Add(_G["CompactPartyFrameMember" .. index])
	end
	for group = 1, NUM_RAID_GROUPS or 8 do
		for index = 1, MEMBERS_PER_RAID_GROUP or 5 do
			Add(_G["CompactRaidGroup" .. group .. "Member" .. index])
		end
	end
	for index = 1, MAX_RAID_FRAMES do
		Add(_G["CompactRaidFrame" .. index])
	end
end

-- Out of combat: new frames get referenced and their clicks watched.
local function Refresh()
	local before = #frames
	CollectFrames()
	for index = before + 1, #frames do
		local frame = frames[index]
		SecureHandlerSetFrameRef(controller, "f" .. index, frame)
		if not wrapped[frame] then
			wrapped[frame] = true
			SecureHandlerWrapScript(frame, "OnClick", controller, Snippets.SYNC_FROM_CLICK)
		end
	end
	for index, frame in ipairs(classic) do
		SecureHandlerSetFrameRef(controller, "classic" .. index, frame)
	end
	controller:SetAttribute("classicCount", #classic)
	if PlayerFrame and PlayerFrame:IsProtected() then
		SecureHandlerSetFrameRef(controller, "player", PlayerFrame)
		if not wrapped[PlayerFrame] then
			wrapped[PlayerFrame] = true
			SecureHandlerWrapScript(PlayerFrame, "OnClick", controller, Snippets.SYNC_FROM_CLICK)
		end
	end
	controller:SetAttribute("frameCount", #frames)
end

-- PlayerFrame, while it is part of the classic party frames.
local function PlayerFrameInParty()
	for _, frame in ipairs(classic) do
		if frame:IsVisible() then
			return PlayerFrame
		end
	end
end

-- The shown frame whose unit is `which`. A secret answer counts as no.
local function FrameOf(which)
	local list = { PlayerFrameInParty() }
	for _, frame in ipairs(frames) do
		list[#list + 1] = frame
	end
	for _, frame in ipairs(list) do
		local unit = frame:IsVisible() and frame:GetAttribute("unit")
		if unit then
			local isUnit = UnitIsUnit(unit, which)
			if not (issecretvalue and issecretvalue(isUnit)) and isUnit then
				return frame
			end
		end
	end
end

-- Out of combat: a group member targeted another way (in the world, a
-- party key) becomes the current frame. Otherwise the current frame stays;
-- before the first press there is none, and arrows start on the first shown
-- frame (in a party, your own).
local function SyncCurrent()
	local frame = FrameOf("target")
	if frame then
		SecureHandlerSetFrameRef(controller, "current", frame)
		SecureHandlerExecute(controller, Snippets.SET_CURRENT)
	end
end

local function Update()
	Refresh()
	SyncCurrent()
end

-- Blizzard lays out its frames in its own GROUP_ROSTER_UPDATE handler.
local function RequestUpdate()
	C_Timer.After(0, function()
		ns.RunAfterCombat(Update)
	end)
end

local function CreateTargeter()
	local targeter = CreateFrame("Button", TARGETER_NAME, UIParent, "SecureActionButtonTemplate")
	targeter:SetAttribute("type", "target")
	-- Bindings deliver the direction as the mouse button; only the down press counts.
	targeter:SetAttribute("useOnKeyDown", true)
	targeter:RegisterForClicks("AnyDown")
	SecureHandlerWrapScript(targeter, "OnClick", controller, Snippets.NAVIGATE)
end

function KeyboardHealing:OnEnable()
	-- Blizzard creates its party and raid frames on demand.
	if C_AddOns and C_AddOns.LoadAddOn and not CompactRaidFrameContainer then
		C_AddOns.LoadAddOn("Blizzard_CompactRaidFrames")
	end
	controller = CreateFrame("Frame", "StevioUI_KeyTargetController", UIParent, "SecureHandlerBaseTemplate")
	CreateTargeter()
	for direction, key in pairs(config.keys) do
		ns.BindSessionKeyClick(key, TARGETER_NAME, direction)
	end
	ns.RegisterEvent("GROUP_ROSTER_UPDATE", RequestUpdate)
	ns.RegisterEvent("PLAYER_ENTERING_WORLD", RequestUpdate)
	ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
		-- Queued once however often the target changes in combat.
		ns.RunAfterCombat(SyncCurrent)
	end)
	RequestUpdate()
end
