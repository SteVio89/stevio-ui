local ns = StevioUI

-- Applying an Edit Mode layout or switching a Cooldown Manager profile runs
-- Blizzard's own code. Run from an addon, that code and everything it
-- writes is tainted, and the Cooldown Manager bars then fail on secret
-- values in combat until the next reload (#125: "attempt to perform
-- arithmetic on field 'startTime' (a secret number value, while execution
-- tainted by 'stevio-ui-layout')"). So the layout is only saved, for
-- Blizzard to apply at the next reload, and after a profile switch a reload
-- clears the taint. This asks for that reload: a line in the chat, once per
-- reason and session, and a small window with a button.

local window
local reasons = {}

local function Build()
	window = ns.CreateWindow("StevioUILayoutReload")
	window:SetSize(340, 110)
	window:SetPoint("TOP", UIParent, "TOP", 0, -140)
	window:Hide()

	window.text = ns.CreateFontString(window, 12, "CENTER")
	window.text:SetPoint("TOPLEFT", 14, -14)
	window.text:SetPoint("TOPRIGHT", -14, -14)
	window.text:SetWordWrap(true)
	window.text:SetSpacing(2)

	local function Button(text, onClick)
		local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
		button:SetSize(120, 22)
		button:SetText(text)
		button:SetScript("OnClick", onClick)
		return button
	end
	local reload = Button(ns.T("Reload now", "Jetzt neu laden"), function()
		ReloadUI()
	end)
	reload:SetPoint("BOTTOMRIGHT", window, "BOTTOM", -4, 12)
	local later = Button(ns.T("Later", "Später"), function()
		window:Hide()
	end)
	later:SetPoint("BOTTOMLEFT", window, "BOTTOM", 4, 12)
end

-- `key` names the reason (one chat line per reason and session), `text`
-- says what a reload does.
function ns.RequestLayoutReload(key, text)
	if not reasons[key] then
		reasons[key] = true
		ns.Notify(text .. " " .. ns.T("Type /reload.", "Tippe /reload."))
	end
	if not window then
		Build()
	end
	window.text:SetText(text)
	window:Show()
end

-- Whether a reload was asked for this session (the layout waits for it).
function ns.LayoutReloadRequested(key)
	return reasons[key] == true
end
