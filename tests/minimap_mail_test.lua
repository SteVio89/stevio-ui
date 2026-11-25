-- Run with: lua tests/minimap_mail_test.lua  (from the repo root)
-- The mail icon comes back when the map is shown again after Blizzard's
-- OnHide reset it, as long as there is new mail (#95).
local check, loadAddonFile = dofile("tests/helpers.lua")
local Mail = loadAddonFile("Modules/Minimap/Mail.lua").MinimapMail

local newMail = true
_G.HasNewMail = function()
	return newMail
end

local function Anim()
	local anim = { playing = false }
	function anim:IsPlaying()
		return self.playing
	end
	return anim
end

-- Blizzard's mail frame: shown by UPDATE_PENDING_MAIL, its OnHide hides the
-- icon (ResetMailIcon), visible only while its parent is.
local function MailFrame()
	local frame = { scripts = {}, parentShown = true }
	frame.MailIcon = { shown = true }
	function frame.MailIcon:SetShown(shown)
		self.shown = shown
	end
	frame.NewMailAnim, frame.MailReminderAnim = Anim(), Anim()
	function frame:HookScript(name, hook)
		self.scripts[name] = hook
	end
	function frame:IsVisible()
		return self.parentShown
	end
	function frame:HideParent()
		self.parentShown = false
		self.MailIcon:SetShown(false)
	end
	function frame:ShowParent()
		self.parentShown = true
		if self.scripts.OnShow then
			self.scripts.OnShow(self)
		end
	end
	return frame
end

local frame = MailFrame()
Mail.Keep(frame)
frame:HideParent()
check(not frame.MailIcon.shown, "Blizzard's OnHide hides the icon")
frame:ShowParent()
check(frame.MailIcon.shown, "icon back with the map while mail waits")

newMail = false
frame:HideParent()
frame:ShowParent()
check(not frame.MailIcon.shown, "no icon without new mail")

newMail = true
frame.MailReminderAnim.playing = true
frame:HideParent()
frame:ShowParent()
check(not frame.MailIcon.shown, "a playing animation sets the icon itself")
frame.MailReminderAnim.playing = false

-- Enabled while the map is already hidden: the icon comes with the map.
local hiddenAtStart = MailFrame()
hiddenAtStart.parentShown = false
hiddenAtStart.MailIcon.shown = false
Mail.Keep(hiddenAtStart)
check(not hiddenAtStart.MailIcon.shown, "nothing to show while hidden")
hiddenAtStart:ShowParent()
check(hiddenAtStart.MailIcon.shown, "icon shows once the map does")

-- A frame already visible is put right at once.
local stale = MailFrame()
stale.MailIcon.shown = false
Mail.Keep(stale)
check(stale.MailIcon.shown, "a stale empty frame is fixed on enable")

Mail.Keep(nil)

print("minimap mail tests passed")
