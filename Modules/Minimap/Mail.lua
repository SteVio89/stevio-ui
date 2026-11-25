local _, ns = ...

-- Keeps the minimap mail icon in step with the mail (#95).
--
-- Blizzard's mail frame hides its icon texture in OnHide, and OnHide also runs
-- when only a parent goes away: the corner toggle hiding the map, Alt-Z, a
-- cinematic. The frame itself stays shown, but nothing shows the icon again
-- until the next UPDATE_PENDING_MAIL, so the frame sits there empty while
-- mail is still waiting. Its OnShow, which runs when the parent comes back,
-- now shows the icon again whenever there is new mail.
local MinimapMail = {}
ns.MinimapMail = MinimapMail

-- Shows or hides the icon to match HasNewMail(), unless one of Blizzard's
-- flipbook animations is playing: it hides the icon while it runs and sets it
-- itself when it ends.
function MinimapMail.Refresh(mailFrame)
	local icon = mailFrame.MailIcon
	if not icon then
		return
	end
	local newMail, reminder = mailFrame.NewMailAnim, mailFrame.MailReminderAnim
	if (newMail and newMail:IsPlaying()) or (reminder and reminder:IsPlaying()) then
		return
	end
	icon:SetShown(HasNewMail() == true)
end

function MinimapMail.Keep(mailFrame)
	if not mailFrame then
		return
	end
	mailFrame:HookScript("OnShow", MinimapMail.Refresh)
	if mailFrame:IsVisible() then
		MinimapMail.Refresh(mailFrame)
	end
end
