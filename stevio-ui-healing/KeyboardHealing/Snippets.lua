local ns = StevioUI

-- The restricted snippets of keyboard healing (see KeyboardHealing.lua). They
-- use no Lua API beyond what the restricted environment offers, so
-- tests/keyboard_healing_test.lua can run them in plain Lua.

local Snippets = {}
ns.KeyboardHealingSnippets = Snippets

-- An arrow press (the direction is the mouse button). The frames are
-- Blizzard's, referenced as f1..fN; `current` is the frame last targeted
-- through them. Movement goes by where the frames are on screen, so it
-- follows whatever layout Blizzard's options give them: the nearest frame in
-- the pressed direction, a frame straight that way before one off to the
-- side. While the target isn't friendly (an enemy picked with Tab, nothing),
-- a press only returns to the current frame's unit.
Snippets.NAVIGATE = [[
	local count = owner:GetAttribute("frameCount") or 0
	-- Your own frame (f0 here) only counts beside the classic party frames.
	local player
	for index = 1, owner:GetAttribute("classicCount") or 0 do
		local frame = owner:GetFrameRef("classic" .. index)
		if frame and frame:IsVisible() then
			player = owner:GetFrameRef("player")
			break
		end
	end
	local cur = current
	if cur and not (cur:IsVisible() and cur:GetAttribute("unit")) then
		cur = nil
	end
	-- Your own frame left behind when the group became a raid.
	if cur and cur == owner:GetFrameRef("player") and not player then
		cur = nil
	end
	if not cur then
		for index = 0, count do
			local frame = player
			if index > 0 then
				frame = owner:GetFrameRef("f" .. index)
			end
			if frame and frame:IsVisible() and frame:GetAttribute("unit") then
				cur = frame
				break
			end
		end
		if not cur then
			return false
		end
	elseif PlayerCanAssist("target") then
		-- Screen coordinates: the frames may have different scales (your
		-- own frame and the party frames are separate Edit Mode systems).
		local left, bottom, width, height = cur:GetRect()
		if left then
			local scale = cur:GetEffectiveScale()
			local x, y = (left + width / 2) * scale, (bottom + height / 2) * scale
			local best, bestScore
			for index = 0, count do
				local frame = player
				if index > 0 then
					frame = owner:GetFrameRef("f" .. index)
				end
				if frame and frame ~= cur and frame:IsVisible() and frame:GetAttribute("unit") then
					local fLeft, fBottom, fWidth, fHeight = frame:GetRect()
					if fLeft then
						local fScale = frame:GetEffectiveScale()
						local dx = (fLeft + fWidth / 2) * fScale - x
						local dy = (fBottom + fHeight / 2) * fScale - y
						local along, across = dx, dy
						if button == "left" then
							along = -dx
						elseif button == "up" then
							along, across = dy, dx
						elseif button == "down" then
							along, across = -dy, dx
						end
						if along > 1 then
							local score = along + 2 * abs(across)
							if not bestScore or score < bestScore then
								best, bestScore = frame, score
							end
						end
					end
				end
			end
			if best then
				cur = best
			end
		end
	end
	current = cur
	self:SetAttribute("unit", cur:GetAttribute("unit"))
	return "LeftButton"
]]

-- A left click on one of the frames targets its unit; arrows go on from there.
Snippets.SYNC_FROM_CLICK = [[
	if button == "LeftButton" then
		current = self
	end
]]

-- Run with the frame ref "current" set from Lua (out of combat).
Snippets.SET_CURRENT = [[
	current = self:GetFrameRef("current")
]]
