local _, ns = ...

-- Keeps the minimap mail icon in step with the mail (#95, #101).
--
-- Blizzard's mail frame shows its icon texture in only two places: when a
-- mail event finds no animation to play, and when one of its two flipbook
-- animations finishes. Everything else hides it: the animation starting, and
-- OnHide, which also runs when only a parent goes away (the corner toggle
-- hiding the map, Alt-Z, a cinematic). So any path where an animation is
-- stopped instead of finished, or where the frame comes back without a new
-- mail event, leaves the frame there empty while mail is still waiting.
--
-- Instead of fixing single paths, the icon is set again after each of these
-- moments: the frame showing, Blizzard's mail event handler, and either
-- animation finishing or stopping.
local MinimapMail = {}
ns.MinimapMail = MinimapMail

local function IsAnimating(mailFrame)
	local newMail, reminder = mailFrame.NewMailAnim, mailFrame.MailReminderAnim
	return (newMail and newMail:IsPlaying()) or (reminder and reminder:IsPlaying()) or false
end

-- Shows or hides the icon to match HasNewMail(), unless one of Blizzard's
-- flipbook animations is playing: it hides the icon while it runs and sets it
-- itself when it ends.
function MinimapMail.Refresh(mailFrame)
	local icon = mailFrame.MailIcon
	if not icon or IsAnimating(mailFrame) then
		return
	end
	icon:SetShown(HasNewMail() == true)
end

function MinimapMail.Keep(mailFrame)
	if not mailFrame then
		return
	end
	local function Refresh()
		MinimapMail.Refresh(mailFrame)
	end
	mailFrame:HookScript("OnShow", Refresh)
	-- Runs after Blizzard's handler, which shows or hides the frame.
	mailFrame:HookScript("OnEvent", Refresh)
	for _, anim in ipairs({ mailFrame.NewMailAnim or false, mailFrame.MailReminderAnim or false }) do
		if anim then
			anim:HookScript("OnFinished", Refresh)
			-- Stopped (OnHide, Restart) instead of finished: Blizzard's
			-- OnFinished, the one that shows the icon, never runs.
			anim:HookScript("OnStop", Refresh)
		end
	end
	Refresh()
end

-- The state behind the icon, for /sui mail: what to report when the icon is
-- missing although mail is waiting.
function MinimapMail.Describe(mailFrame)
	if not mailFrame then
		return { "no mail frame" }
	end
	local function YesNo(value)
		return value and "yes" or "no"
	end
	local icon = mailFrame.MailIcon
	local parent = mailFrame:GetParent()
	local lines = {
		"HasNewMail: " .. YesNo(HasNewMail()),
		("frame: shown %s, visible %s, alpha %.2f, strata %s, level %d"):format(
			YesNo(mailFrame:IsShown()),
			YesNo(mailFrame:IsVisible()),
			mailFrame:GetEffectiveAlpha(),
			mailFrame:GetFrameStrata(),
			mailFrame:GetFrameLevel()
		),
		"icon shown: " .. YesNo(icon and icon:IsShown()),
		"animating: " .. YesNo(IsAnimating(mailFrame)),
	}
	if parent then
		lines[#lines + 1] = ("indicators: shown %s, level %d, size %.0fx%.0f"):format(
			YesNo(parent:IsShown()),
			parent:GetFrameLevel(),
			parent:GetWidth(),
			parent:GetHeight()
		)
	end
	if Minimap then
		lines[#lines + 1] = ("map: visible %s, strata %s, level %d"):format(
			YesNo(Minimap:IsVisible()),
			Minimap:GetFrameStrata(),
			Minimap:GetFrameLevel()
		)
	end
	return lines
end
