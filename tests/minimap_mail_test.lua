-- Run with: lua tests/minimap_mail_test.lua  (from the repo root)
-- The mail icon is set again whenever Blizzard's frame may have left it
-- hidden while mail waits: the frame showing, after the mail event, and when
-- an animation finishes or is stopped (#95, #101).
local check, loadAddonFile = dofile("tests/helpers.lua")
local Mail = loadAddonFile("stevio-ui-notch/Minimap/Mail.lua").MinimapMail

local newMail = true
_G.HasNewMail = function()
	return newMail
end

local function Scripted(object)
	object.scripts = {}
	function object:HookScript(name, hook)
		self.scripts[name] = hook
	end
	function object:Fire(name)
		if self.scripts[name] then
			self.scripts[name](self)
		end
	end
	return object
end

-- Blizzard's animations: OnPlay hides the icon, OnFinished shows it with new
-- mail, Stop runs only the hooks (Blizzard has no OnStop of its own).
local function Anim(icon)
	local anim = Scripted({ playing = false })
	function anim:IsPlaying()
		return self.playing
	end
	function anim:Play()
		self.playing = true
		icon:SetShown(false)
	end
	function anim:Finish()
		self.playing = false
		icon:SetShown(HasNewMail())
		self:Fire("OnFinished")
	end
	function anim:Stop()
		self.playing = false
		self:Fire("OnStop")
	end
	return anim
end

-- Blizzard's mail frame: its OnHide stops the animations and hides the icon
-- (ResetMailIcon), visible only while its parent is.
local function MailFrame()
	local frame = Scripted({ parentShown = true })
	frame.MailIcon = { shown = false }
	function frame.MailIcon:SetShown(shown)
		self.shown = shown
	end
	frame.NewMailAnim, frame.MailReminderAnim = Anim(frame.MailIcon), Anim(frame.MailIcon)
	function frame:IsVisible()
		return self.parentShown
	end
	function frame:HideParent()
		self.parentShown = false
		self.NewMailAnim:Stop()
		self.MailReminderAnim:Stop()
		self.MailIcon:SetShown(false)
	end
	function frame:ShowParent()
		self.parentShown = true
		self:Fire("OnShow")
	end
	-- UPDATE_PENDING_MAIL with new mail: (re)starts the reminder.
	function frame:MailEvent()
		self.MailReminderAnim:Stop()
		self.MailReminderAnim:Play()
		self:Fire("OnEvent")
	end
	return frame
end

-- The icon is put right as soon as the frame is kept.
local frame = MailFrame()
Mail.Keep(frame)
check(frame.MailIcon.shown, "a stale empty frame is fixed on enable")

-- Hiding the map: Blizzard's OnHide hides the icon after stopping the
-- animations, so it stays hidden until the map is back.
frame:HideParent()
check(not frame.MailIcon.shown, "Blizzard's OnHide hides the icon")
frame:ShowParent()
check(frame.MailIcon.shown, "icon back with the map while mail waits")

-- A playing animation sets the icon itself.
frame:MailEvent()
check(not frame.MailIcon.shown, "hidden while the animation plays")
frame:ShowParent()
check(not frame.MailIcon.shown, "showing doesn't cut into the animation")
frame.MailReminderAnim:Finish()
check(frame.MailIcon.shown, "icon after the animation")

-- An animation stopped instead of finished, e.g. by the map hiding while it
-- plays: Blizzard's OnFinished never runs, the icon comes back with the map.
frame:MailEvent()
frame:HideParent()
check(not frame.MailIcon.shown, "nothing while the map is hidden")
frame:ShowParent()
check(frame.MailIcon.shown, "icon back after a stopped animation")

-- An animation stopped while the frame stays visible.
frame:MailEvent()
frame.MailReminderAnim:Stop()
check(frame.MailIcon.shown, "icon back after an animation is stopped")

-- No new mail: the icon goes, whichever path runs.
newMail = false
frame:Fire("OnEvent")
check(not frame.MailIcon.shown, "no icon without new mail after the event")
frame:HideParent()
frame:ShowParent()
check(not frame.MailIcon.shown, "no icon without new mail")
newMail = true

-- Enabled while the map is already hidden: the icon comes with the map.
local hiddenAtStart = MailFrame()
hiddenAtStart.parentShown = false
Mail.Keep(hiddenAtStart)
hiddenAtStart:ShowParent()
check(hiddenAtStart.MailIcon.shown, "icon shows once the map does")

-- A frame without animations (older clients) still gets its icon.
local plain = Scripted({ MailIcon = { shown = false } })
function plain.MailIcon:SetShown(shown)
	self.shown = shown
end
Mail.Keep(plain)
check(plain.MailIcon.shown, "icon without animations")

Mail.Keep(nil)

print("minimap mail tests passed")
