local ns = StevioUI

ns.config.keyboardHealing = {
	enabled = true,

	-- Move between Blizzard's raid or party frames and target the unit there.
	-- Bound for the session only; while the addon runs they replace what these
	-- keys do otherwise (turning, by default). Empty: no key.
	keys = { up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT" },
}
