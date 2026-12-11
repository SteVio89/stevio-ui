local ns = StevioUI

ns.config.cooldownProfiles = {
	-- Switches the Cooldown Manager profile with the talent group (Forever
	-- has one specialization per class, so Blizzard's own per-spec switch
	-- never tells the two groups apart). Which profile belongs to which
	-- group is picked under Blizzard's Cooldown Manager window and saved
	-- per character; a group without a pick is left alone.
	enabled = true,
}
