local _, ns = ...

ns.config.maps = {
	-- The map key (keys.map) switches between the minimap, Blizzard's zone
	-- map (the one Shift-M opens) and neither; the choice is kept across
	-- sessions.
	enabled = true,

	-- The zone map, restyled: no frame art, the theme's border, this size.
	-- Where it sits is Blizzard's (drag its tab once unlocked in its menu).
	zoneMap = {
		width = 300,
		height = 300,
		-- Mouse wheel zoom, centred on you once zoomed in: each step adds this
		-- to the zoom factor, up to maxZoom (1 is the whole zone).
		zoomStep = 0.5,
		maxZoom = 4,
		-- Seconds between updates of the position while zoomed in.
		followInterval = 0.1,
	},
}
