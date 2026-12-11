local _, ns = ...

-- The colors live in style.palette (stevio-ui/Core/Config.lua), the only place modules
-- read theme colors from.

local style = ns.config.style

style.backgroundColor = style.palette.panel

-- "|cffRRGGBB" for colored parts of a text, e.g. a muted separator.
function ns.Hex(color)
	local function Byte(value)
		return math.floor(value * 255 + 0.5)
	end
	return ("|cff%02x%02x%02x"):format(Byte(color[1]), Byte(color[2]), Byte(color[3]))
end
