local _, ns = ...

-- The color theme: style.theme picks one of style.themes, whose colors land in
-- style.palette, the only place modules read theme colors from.

local style = ns.config.style

-- Fills `palette` (a new table if nil) with the colors of `style.theme`.
-- Unknown names (a typo in Core/Config.lua) fall back to themes.dusk; the
-- other theme is themes.violet. The table is filled in place, so code holding
-- on to it sees the colors if the theme is applied again. Pure, tested
-- in tests/theme_test.lua.
function ns.ResolveTheme(styleConfig, palette)
	local theme = styleConfig.themes[styleConfig.theme] or styleConfig.themes.dusk
	palette = palette or {}
	for key in pairs(palette) do
		palette[key] = nil
	end
	for key, color in pairs(theme) do
		palette[key] = color
	end
	return palette
end

-- "|cffRRGGBB" for colored parts of a text, e.g. a muted separator.
function ns.Hex(color)
	local function Byte(value)
		return math.floor(value * 255 + 0.5)
	end
	return ("|cff%02x%02x%02x"):format(Byte(color[1]), Byte(color[2]), Byte(color[3]))
end

-- Relative luminance (WCAG) of a color that is not secret: 0 for black, 1
-- for white. Decides dark or light text on a class color.
function ns.Luminance(r, g, b)
	local function Linear(value)
		if value <= 0.03928 then
			return value / 12.92
		end
		return ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * Linear(r) + 0.7152 * Linear(g) + 0.0722 * Linear(b)
end

function ns.ApplyTheme()
	style.palette = ns.ResolveTheme(style, style.palette)
	style.backgroundColor = style.palette.panel
end

ns.ApplyTheme()
