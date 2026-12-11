local ns = StevioUI

local config = ns.config.chat
local C = ns.ChatInternal

-- WoW's message frames can't select text, so "Copy" shows the channel as plain
-- text in an edit box: select with the mouse (all of it is pre-selected) and Ctrl+C.

local function ToggleCopy()
	local copy = C.ui.copy
	if copy:IsShown() then
		copy:Hide()
		return
	end
	local channel = C.Selected()
	if not channel then
		return
	end
	copy.text = ns.ChatHistory.Transcript(channel, C.Time, C.Day)
	copy:Show()
	copy.edit:SetText(copy.text)
	copy.edit:SetFocus()
	copy.edit:HighlightText()
end

-- Covers the message area of the channel view; the "Copy" button sits in its header row.
function C.CreateCopyView(frame)
	local ui = C.ui
	local copy = CreateFrame("Frame", nil, frame)
	copy:SetFrameLevel(frame:GetFrameLevel() + 10)
	copy:SetPoint("TOPLEFT", ui.messages)
	copy:SetPoint("BOTTOMRIGHT", ui.messages)
	copy:Hide()
	local panel = ns.config.style.palette.panel
	ns.CreateBackground(copy, { panel[1], panel[2], panel[3], 1 })

	local scroll = CreateFrame("ScrollFrame", nil, copy)
	scroll:SetAllPoints()
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local target = self:GetVerticalScroll() - delta * config.scrollStep * config.fontSize
		self:SetVerticalScroll(Clamp(target, 0, self:GetVerticalScrollRange()))
	end)

	local edit = CreateFrame("EditBox", nil, scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	C.ApplyFont(edit)
	edit:SetMaxLetters(0)
	edit:SetWidth(C.ChatWidth() - config.sidebarWidth - 12)
	scroll:SetScrollChild(edit)
	scroll:SetScript("OnSizeChanged", function(_, width)
		edit:SetWidth(width)
	end)
	-- Read-only: any edit snaps back to the transcript.
	edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput and self:GetText() ~= copy.text then
			self:SetText(copy.text)
			self:HighlightText()
		end
	end)
	edit:SetScript("OnEscapePressed", function()
		copy:Hide()
	end)
	-- Keep the caret in view while selecting with the mouse.
	edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
		local top, height = scroll:GetVerticalScroll(), scroll:GetHeight()
		y = -y
		if y < top then
			scroll:SetVerticalScroll(y)
		elseif y + h > top + height then
			scroll:SetVerticalScroll(y + h - height)
		end
	end)
	-- Ctrl+C (Cmd+C on a Mac) is the end of the job: close once copied.
	edit:SetScript("OnKeyDown", function(_, key)
		if key == "C" and (IsControlKeyDown() or IsMetaKeyDown()) then
			C_Timer.After(0, function()
				copy:Hide()
			end)
		end
	end)
	copy:SetScript("OnHide", function()
		edit:ClearFocus()
	end)
	-- Hiding the chat closes it: a child frame stays "shown" while its parent
	-- is hidden, which kept the chat from hiding by itself and laid the old
	-- transcript over new lines when it showed again.
	frame:HookScript("OnHide", function()
		copy:Hide()
	end)
	copy.edit = edit
	ui.copy = copy

	local button = CreateFrame("Button", nil, frame)
	button:SetPoint("TOPRIGHT", -6, 0)
	button.text = ns.CreateFontString(button, config.sidebarFontSize - 3, "CENTER")
	button.text:SetAllPoints()
	button.text:SetText(ns.T("Copy", "Kopieren"))
	button.text:SetTextColor(unpack(ns.config.style.palette.textMuted))
	button:SetWidth(button.text:GetStringWidth() + 12)
	-- A small frame, inside the header row.
	button:SetHeight(config.rowHeight - 6)
	ns.CreateInsetBorder(button):SetColor(unpack(config.buttonBorderColor))
	button:SetScript("OnClick", ToggleCopy)
	ui.header:SetPoint("TOPRIGHT", button, "TOPLEFT", -6, 0)
end
