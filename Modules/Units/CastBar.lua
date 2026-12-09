local _, ns = ...

local config = ns.config.units.castBar

-- Created with the first cast bar: the options panel's overrides only reach
-- the config once the saved variables are loaded, after this file ran.
local castColor, notInterruptibleColor

-- How often the remaining time text is redrawn.
local TIME_INTERVAL = 0.05

local startEvents = {
	UNIT_SPELLCAST_START = false,
	UNIT_SPELLCAST_DELAYED = false,
	UNIT_SPELLCAST_CHANNEL_START = true,
	UNIT_SPELLCAST_CHANNEL_UPDATE = true,
}

-- Fired for casts and channels alike, so they refresh whichever is running.
local refreshEvents = {
	UNIT_SPELLCAST_INTERRUPTIBLE = true,
	UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}

local stopEvents = {
	UNIT_SPELLCAST_STOP = true,
	UNIT_SPELLCAST_FAILED = true,
	UNIT_SPELLCAST_INTERRUPTED = true,
	UNIT_SPELLCAST_CHANNEL_STOP = true,
}

-- The pure part is kept on ns.CastBar for tests/cast_bar_test.lua.
local CastBar = {}
ns.CastBar = CastBar

-- What an event means for the bar: "stop", "start" (plus whether it is a
-- channel) or, for unit changes and interruptible changes, "refresh".
function CastBar.CastAction(event)
	if stopEvents[event] then
		return "stop"
	elseif startEvents[event] ~= nil then
		return "start", startEvents[event]
	end
	return "refresh"
end

-- Whether a stop event ends what the bar shows. Like Blizzard's casting bar, a
-- channel ends only with its own stop event: casting something else during it
-- (on cooldown, say) fires STOP or FAILED for that attempt, not for the
-- channel. A cast's stop, failure or interruption must carry its castID, for
-- the same reason; without both IDs (secret values) every stop counts.
function CastBar.EndsShownCast(event, eventCastID, shownCastID, isChannel)
	if isChannel then
		return event == "UNIT_SPELLCAST_CHANNEL_STOP"
	elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
		return false
	end
	if eventCastID == nil or shownCastID == nil then
		return true
	end
	if issecretvalue(eventCastID) or issecretvalue(shownCastID) then
		return true
	end
	return eventCastID == shownCastID
end

-- Whether the unit still casts (or channels) at all. isTradeskill is never
-- secret, which makes it the one safe "is there a cast" check.
function CastBar.IsCasting(unit, isChannel)
	local info = isChannel and UnitChannelInfo or UnitCastingInfo
	return select(6, info(unit)) ~= nil
end

-- The notInterruptible flag may be secret, and secret booleans can't be branched on;
-- the FromBoolean setter lets the client resolve the color instead.
local function ApplyColor(texture, notInterruptible)
	if issecretvalue(notInterruptible) then
		texture:SetVertexColorFromBoolean(notInterruptible, notInterruptibleColor, castColor)
	else
		local color = notInterruptible and notInterruptibleColor or castColor
		texture:SetVertexColor(color:GetRGB())
	end
end

-- Spell name and remaining seconds may be secret; the font strings take them as they are.
local function Start(castBar, isChannel)
	local unit = castBar.unit
	local name, isTradeskill, notInterruptible, duration, castID, _
	if isChannel then
		-- name, displayName, texture, startTime, endTime, isTradeskill, notInterruptible, ...
		name, _, _, _, _, isTradeskill, notInterruptible = UnitChannelInfo(unit)
		duration = UnitChannelDuration(unit)
	else
		-- name, displayName, texture, startTime, endTime, isTradeskill, castID, notInterruptible, ...
		name, _, _, _, _, isTradeskill, castID, notInterruptible = UnitCastingInfo(unit)
		duration = UnitCastingDuration(unit)
	end

	-- See CastBar.IsCasting.
	if isTradeskill == nil then
		castBar:Hide()
		return
	end
	castBar.castID = castID
	castBar.isChannel = isChannel

	ApplyColor(castBar:GetStatusBarTexture(), notInterruptible)
	local direction = isChannel and Enum.StatusBarTimerDirection.RemainingTime
		or Enum.StatusBarTimerDirection.ElapsedTime
	castBar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, direction)
	castBar.duration = duration
	castBar.spellName:SetText(name)
	castBar.elapsed = TIME_INTERVAL
	castBar:Show()
end

local function Refresh(castBar)
	Start(castBar, false)
	if not castBar:IsShown() then
		Start(castBar, true)
	end
end

local function OnEvent(castBar, event, _, castID)
	local action, isChannel = CastBar.CastAction(event)
	if action == "stop" then
		if CastBar.EndsShownCast(event, castID, castBar.castID, castBar.isChannel) then
			castBar:Hide()
		end
	elseif action == "start" then
		Start(castBar, isChannel)
	else
		Refresh(castBar)
	end
end

-- A missed stop event (the unit left the visible range mid-cast) would leave
-- the bar standing at 0.0, so it also hides once the unit casts nothing.
-- The remaining time may be secret and is never compared.
local function OnUpdate(castBar, elapsed)
	castBar.elapsed = castBar.elapsed + elapsed
	if castBar.elapsed < TIME_INTERVAL or not castBar.duration then
		return
	end
	castBar.elapsed = 0
	if not CastBar.IsCasting(castBar.unit, castBar.isChannel) then
		castBar:Hide()
		return
	end
	castBar.time:SetFormattedText("%.1f", castBar.duration:GetRemainingDuration())
end

-- `options`: height and fontSize (default: the castBar config).
function ns.CreateCastBar(unit, sizeFrame, anchor, align, options)
	options = options or {}
	-- Casts are the one bar in the theme's accent.
	castColor = castColor or CreateColor(unpack(ns.config.style.palette.accent))
	notInterruptibleColor = notInterruptibleColor or CreateColor(unpack(config.notInterruptibleColor))
	local castBar = ns.CreateStatusBar(UIParent)
	castBar.unit = unit
	castBar:SetSize(sizeFrame:GetWidth(), options.height or config.height)
	castBar:SetPoint("TOP" .. align, anchor, "BOTTOM" .. align, 0, -config.gap)
	ns.CreatePanel(castBar)
	ns.CreateBarShade(castBar)

	local fontSize = options.fontSize or config.fontSize
	castBar.time = ns.CreateFontString(castBar, fontSize, "RIGHT")
	castBar.time:SetPoint("RIGHT", -3, 0)
	castBar.time:SetAlpha(0.8)
	castBar.spellName = ns.CreateFontString(castBar, fontSize, "LEFT")
	castBar.spellName:SetPoint("LEFT", 3, 0)
	castBar.spellName:SetPoint("RIGHT", castBar.time, "LEFT", -4, 0)
	castBar:Hide()

	for event in pairs(startEvents) do
		castBar:RegisterUnitEvent(event, unit)
	end
	for event in pairs(refreshEvents) do
		castBar:RegisterUnitEvent(event, unit)
	end
	for event in pairs(stopEvents) do
		castBar:RegisterUnitEvent(event, unit)
	end
	-- A unit change starts over with whatever the new unit is casting.
	if ns.UNIT_CHANGE_EVENTS[unit] then
		castBar:RegisterEvent(ns.UNIT_CHANGE_EVENTS[unit])
	end
	castBar:SetScript("OnEvent", OnEvent)
	castBar:SetScript("OnUpdate", OnUpdate)
end
