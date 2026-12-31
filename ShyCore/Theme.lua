-- Shy.Theme: the accent color (class color or a picked hue), the palettes derived from it, and panel opacity.
--
--   Theme.Accent()               -> r, g, b
--   Theme.AccentSolid()          -> r, g, b (the same as a plain color, never drawn as a gradient)
--   Theme.Set(mode, hue)         -- "class", or "hue" with 0-360; saved and applied at once
--   Theme.Mode()                 -> mode, hue as saved
--   Theme.HueColor(hue)          -> r, g, b of a picked hue
--   Theme.ClassRGB(class)        -> r, g, b of a class's color (by class token), cached; nil for an unknown class
--   Theme.Ramp(u)                -> r, g, b: deep shade (0), accent (0.5), light (1)
--   Theme.Combo(i, count)        -> r, g, b: i-th of count combo points, gold to crimson
--   Theme.Threat(margin)         -> r, g, b: threat held (1), slipping (0.5), lost (0); from Theme.THREAT
--   Theme.Harm(kind)             -> r, g, b by debuff type ("Poison", "Curse", ...; red for nil)
--   Theme.School(mask)           -> r, g, b by damage school mask (1 physical, 4 fire, ...)
--   Theme.Power(kind)            -> r, g, b by Enum.PowerType (0 mana, 1 rage, 3 energy)
--   Theme.Hex(color)             -> "rrggbb", for |cff escapes
--   Theme.Wrap(color, text)      -> the text in that color
-- Contrast. "Ink" is the text color, `lc` the APCA contrast it needs.
--   Theme.Lc(r, g, b, r2, g2, b2) -> APCA contrast of text (r, g, b) on (r2, g2, b2), about -108 to 106.
--                                   Aim for |Lc| of Theme.LC_BODY (75) for text, LC_LABEL (60) for labels
--   Theme.InkOn(r, g, b, lc)     -> r, g, b: the ink that reads on that color, near-black or near-white
--   Theme.OnColor(r, g, b)       -> Theme.InkOn at LC_LABEL
--   Theme.FaceFor(r, g, b, lc)   -> r, g, b: the color, made lighter or darker if no ink reads on it at `lc`
--                                   (default LC_LABEL)
--   Theme.Deep(r, g, b, lc)      -> r, g, b: the color, darkened if white text doesn't read on it at `lc`
--                                   (default LC_BODY)
--   Theme.Sink(r, g, b, t)       -> r, g, b: the color darkened by t, 0 to 1 (black), the way Theme.Deep does it
--   Theme.Veil(r, g, b, ir, ig, ib, lc) -> 0 to 1: the alpha a shade (ir, ig, ib) over the color needs for white
--                                   text to read at `lc` (default LC_BODY); 0 when it already does
--   Theme.Readable(r, g, b, sr, sg, sb, lc, ir, ig, ib) -> r, g, b: the color, moved toward the ink of the surface
--                                   (sr, sg, sb) until it reads at `lc`. ir, ig, ib: use this ink instead
--   Theme.Quiet(r, g, b, sr, sg, sb, least) -> r, g, b: the color with Theme.QUIET.keep of its contrast on the
--                                   surface, never under `least` (default LC_LABEL)
--   Theme.Vivid(r, g, b, sr, sg, sb, lc) -> r, g, b: like Theme.Readable, but keeps the hue strong. For a colored
--                                   word among white ones, which Theme.Readable would make nearly white
--   Theme.Chroma(r, g, b)        -> 0 to 1: how colorful it is. Low for a pale tint, unlike HSL saturation
--   Theme.Contrast(r, g, b, r2, g2, b2) -> 1 to 21: the WCAG 2.x ratio (text needs 4.5)
--   Theme.Legible(r, g, b, sr, sg, sb, ratio) -> r, g, b: Theme.Readable by that ratio
-- Colors that follow the accent.
--   Theme.Kin(color, beside, accent) -> a function returning r, g, b: a look's fixed color (paint, rust), shifted to
--                                   suit the accent. Unchanged for the accents in `beside` (see "Kin" below)
--   Theme.PresetAccent(key)      -> r, g, b: a preset's accent (for a gradient, its main color), or nil
--   Theme.Gilt(accent, lean)     -> r, g, b: gold trim, shifted to suit the accent. accent: a function returning
--                                   r, g, b (default Theme.Accent). lean: how much it shifts (default 1, 0 is gold)
--   Theme.Rich(r, g, b, most, deepen) -> r, g, b: the color with its OKLab chroma capped at `most`, and slightly
--                                   darker the more it lost
--   Theme.Wide(r, g, b)          -> r, g, b: the color toned down for a large surface. Every look uses it for these
--
-- Color tables change in place when the accent changes: keep the table, never copy its numbers.
--   Theme.ui     (Shy.UI.colors)     bg, bgHot, panel, row, rowEdge, fill, border, hot, text, dim, head, alert,
--                                    onAlert, quiet and quietAlert (text and alert, quieter on the panel),
--                                    onAccent (ink on the accent), face and onFace (the accent from Theme.FaceFor, and
--                                    its ink), onFill (ink on the fill: primary buttons, checked boxes), pick (a
--                                    picked row), onPick and onPickDim (its text and dim text), good, bad
--   Theme.skin   (Shy.Skin.colors)   metal, lit, inset, glyph, hover, on, panel, well, idle, strip, edge, text
--   Theme.light, Theme.icon          near-white highlight; the tint for addon icons
--   ui.track, ui.pressed, ui.worldInk   fixed: a bar's empty track, a pressed row, text over the world
-- Fixed colors by meaning. Every addon uses these (keep the table here too):
--   Theme.MARK           steel (skin.metal, so it follows the look), graphite, white, slate: marks and pins
--   Theme.CLASSIFICATION elite, rare, rareelite, worldboss
--   Theme.REACTION       hostile, neutral, friendly, tapped
--   Theme.SIGN           spirit, breath, sky, dead, trace
--   Theme.SWIPE          a cooldown's dark sweep, the same as the game's
--   Theme.PLACES         a dungeon's or raid's color and look, by instance map ID (see Shy.Instances.Theme)
--   Theme.COMBO, THREAT, HARM, SCHOOL, POWER, TRAVEL, TRAVEL_STOPS, NOTE (each below)
--
-- A region colored through these follows the theme:
--   Theme.Paint(texture, color, alpha)     -- SetColorTexture
--   Theme.Tint(texture, color, alpha)      -- SetVertexColor
--   Theme.Ink(fontString, color, alpha)    -- SetTextColor
--   Theme.Scope(frame, r, g, b)            -- colors everything under the frame from that accent instead (nil: back to
--                                          -- the theme's); Theme.Scoped(frame) -> its r, g, b, or nil
--   Theme.Inks(frame, map)                 -- under the frame, swaps each color table that is a key in `map` for the
--                                          -- map's color (nil: back to the theme's)
--   Theme.InksOnce(fn)                     -- fn makes many Theme.Inks calls; the regions are checked once, at its end
-- color: a table above (by reference), any { r, g, b, a }, a function returning r, g, b, or plain numbers.
-- A later direct SetVertexColor/SetTextColor is detected and wins; a direct SetColorTexture can't be.
-- With a gradient on, art tinted in the accent gets it across its width. If an animation changes the art's alpha, the
-- gradient shows as white. Set `texture.shyFlat = true` before tinting to give it one color instead.
--
--   Theme.Icon(texture, path[, units])  -- shows <path>Mono tinted with the accent. An addon's mark (a.mark) uses the
--                                file drawn for its size on screen. units: the texture's size if it fills a frame;
--                                nil: its set size, adjusted to the art. Call Theme.Plain(texture) before showing
--                                anything else on that texture
--   Theme.MarkArt(path, units)   -- a mark as the picture on a menu row
--   Theme.IconMarkup(path, size) -- the same as an inline |T...|t
--
-- Background: one setting for how see-through the background behind text is, on every window and HUD piece. Headers,
-- edges, frames and text stay solid. Each look sets how dense its background is (`density` and `shade` in
-- UI.LookKind), so always read the alpha from UI.GroundAlpha. A look's or preset's `strength` sets this setting when
-- you pick it. It can't go below Theme.LEAST, where every look's background still shows.
--   Theme.Strength()             -> the setting, Theme.LEAST / 100 to 1 (not the alpha to paint: see above)
--   Theme.SetStrength(percent)   -- raised to Theme.LEAST if lower; saved and applied at once
--   Theme.StrengthSoon(percent)  -- the same for a slider: applied once you stop dragging
--   ui.hud                       -- the panel color at the setting, for a housing's fill (UI.LookFillAlpha turns it
--                                -- into the look's alpha). For a plain background use UI.GroundColor
--   ui.hudStrip, skin.hudMetal   -- a HUD piece's title strip and edge: solid, like a window's
--   Theme.TipStrength()          -> Theme.OVER to 1: tooltips cover other text, so they stay darker
--   ui.tip                       -- the panel color at that opacity
--
-- The look: the art style of every housing (a panel's or window's frame and background). See UI\Looks.lua.
--   Theme.LOOKS                  -- the looks' keys, in the order shown
--   Theme.Look()                 -> the current look (Theme.LOOK_DEFAULT if none is saved)
--   Theme.GAME_LOOK              -- "native", the game's standard look
--   Theme.LookChosen()           -> the saved look, or nil if you never picked one
--   Theme.SetLook(look)          -- saved and applied at once
--   Theme.AddLook(look, options) -- adds a look to the end of Theme.LOOKS (called by UI.LookKind)
-- A look's options (UI.LookKind's `options`: { key, label, kind = "choice" | "switch" | "slider", choices | min, max,
-- step, default, desc }) are saved per look in db.theme.looks. Changing one redraws every housing.
--   Theme.LookOptions(look)      -> its option list ({} for none)
--   Theme.LookOption(look, key)  -> the value in use (the default if none is saved)
--   Theme.SetLookOption(look, key, value)   -- saved and applied at once; nil: back to the default
--   Theme.LookStamp()            -> a number that changes with every look option. A housing drawn at an older one is
--                                -- redrawn
--
-- Presets: a whole theme in one pick. Only the parts are saved, not the preset. Theme.PresetWorn compares them to
-- tell which preset you have.
--   Theme.PRESETS                -- { key, name, desc, look, accent, bar, slot, health, gradient, options, house, ... }
--                                -- accent: a Theme.Picks() value. bar: a Skin.BARS key. slot: a Slot.STYLES key.
--                                -- Both can be "auto": from the look. gradient: a Theme.GRADIENTS key, with accent
--                                -- "gradient". spread: the ramp's spread, if not its default. options: the look's options,
--                                -- defaults for the rest. house: named by Shy.Brand. frames, plates: the unit frame and
--                                -- nameplate styles ("Unit styles" below), or none
--   Theme.NameBoost()            -> the look's extra points for names on unit frames
--   Theme.AddStyle(kind, key, def), Theme.Style(kind), Theme.StyleKey(kind), Theme.SetStyle(kind, key)
--   Theme.NamedStyle(kind, key)  -> that style, in use or not, or nil
--   Theme.StylePart(kind, part), Theme.StyleArt(kind, atlas), Theme.StyleWear(kind, root)   -- see "Unit styles"
--   Theme.PresetWorn(parts)      -> the key of the preset that matches `parts` (default: your theme), or "own"
--   Theme.PresetParts(key)       -> a copy of that preset's parts, nil for an unknown key
--   Theme.SetPreset(key)         -- sets every part at once
--
-- The gradient ("ramp"): several colors as the accent instead of one ("The gradient" below).
--   Theme.Grad                   -- functions on a ramp: Clean, Sample, Bends, Breaks, Add, Move, Remove, Reverse, Key
--   Theme.GRADIENTS              -- { key, name, desc, stops, spread }: the built-in ramps, in the order shown
--   Theme.Gradient()             -> the ramp in use, or nil for one color. Read only: copy it with Grad.Clean first
--   Theme.GradientPick()         -> the GRADIENTS key of the ramp in use, "own", or nil for one color
--   Theme.GradientKey(g)         -> the same for any ramp
--   Theme.SolidPick()            -> the single color picked, even under a ramp (Theme.Pick returns "gradient" then)
--   Theme.SetGradient(g)         -- saved and applied at once; nil: back to one color
--   Theme.SetGradientSoon(g)     -- the same for a drag: applied once you stop
--   Theme.SetGradientPick(key, spread)   -- a GRADIENTS key, "kept" (your last ramp), or nil for one color
--   Theme.Stops()                -> the ramp in use; one color comes back as a ramp with one stop
--   Theme.At(u)                  -> r, g, b of the ramp in use at u (0 to 1)
--
-- The font: the lettering of Shy's titles, headers, tabs, buttons and labels ("The font" below). Names, numbers and
-- chat keep their readable fonts.
--   Theme.FONTS                  -- { key, name, file, russian, least, pair, ink }. Below `least` units a font is hard
--                                -- to read, and `pair` (default Theme.FONT) is used instead
--   Theme.Font()                 -> the saved key; Theme.FontShown() -> the one on screen, previews included
--   Theme.FontLine(size, file)   -> base, cap: the baseline's distance from the top of the line and the capitals'
--                                -- height, as shares of the size. file: that font instead of the one on screen
--   Theme.FontFiles(key, size)   -> { roman, russian }, key: the files and font used at that size (nil key: the font on
--                                -- screen; nil size: no `least` check)
--   Theme.SetFont(key)           -- saved and applied at once to every string set through Theme.Face
--   Theme.PreviewFont(key)       -- shows `key` everywhere without saving; nil: back to the saved one
--   Theme.Face(fs, size, flags, key)  -- UI.TitleFace: sets a string in the theme's font and keeps it updated. Its
--                                -- alignment, color and shadow stay. key: always that font
--   Theme.Follow(fs)             -- keeps a string updated that already uses UI.TitleFont's font object
-- A preset's `font` is a Theme.FONTS key; none means Theme.FONT.
--
-- The text effect: a shadow or outline on Shy's text ("The text effect" below).
--   Theme.TEXTS                  -- { key, name }: "plain", "shadow" (Theme.TEXT, the default), "outline"
--   Theme.TextEffect()           -> the effect on screen (previewed, picked, the look's, or a shadow, in that order)
--   Theme.TextChosen()           -> the one picked, or nil (uses the look's: UI.LookKind's `text`)
--   Theme.SetTextEffect(key)     -- saved and applied at once; nil: the look's
--   Theme.PreviewTextEffect(key) -- shown without saving; nil: back to the saved one
--   Theme.TextStrength()         -> 0 to 1, how deep a shadow is (1 to 2 units); Theme.SetTextStrength(v)
--   Theme.Letter(fs, opts)       -- UI.Letter: gives the effect to a string not set through Theme.Face.
--                                -- opts.least: the weakest effect it may have. opts.ground: the color behind it, to
--                                -- pick a readable ink. false clears either one
--   Theme.HoldPlain(fs, on)     -- no effect on this string while on. false: it follows the effect again
--   Theme.Centre(fs, to, x, y, point)  -- UI.Centre: centers a number or letter on `to` by its visible ink, and
--                                -- keeps it there as it changes ("Centering text on a point")
--   Theme.Lead(fs)              -- where a string's letters begin ("Where a string's letters are")
--   Theme.InkIn(file, size, flags, scale, capitals) -> lead, trail, under, tall  -- where a font's ink is in a string
-- A preset's `text` is a Theme.TEXTS key (none: the look's) and `textStrength` 0 to 1 (none: 0).
--
-- "SHY_THEME" fires on every change of accent, opacity, look, gradient or font. "SHY_FONT" (key) fires after the font
-- on screen changed, previews included: re-measure anything sized to its text.
--   Theme.Painted()              -> a count that goes up when the colors are remade. If it's the same as at your last
--                                   SHY_THEME, no color changed

local Shy = Shy
local core = Shy.core
local Theme = {}
Shy.Theme = Theme

local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local format = string.format

Theme.SAPPHIRE = 212   -- the brand's blue, as in the TOC titles and the AddOns list icons

-- Color maths

local function ToHSL(r, g, b)
	local hi, lo = max(r, g, b), min(r, g, b)
	local l, d = (hi + lo) / 2, hi - lo
	if d < 0.0001 then return 0, 0, l end
	local s = d / (1 - abs(2 * l - 1))
	local h
	if hi == r then h = ((g - b) / d) % 6
	elseif hi == g then h = (b - r) / d + 2
	else h = (r - g) / d + 4 end
	return h * 60, min(1, s), l
end

local function FromHSL(h, s, l)
	s, l = max(0, min(1, s)), max(0, min(1, l))
	local c = (1 - abs(2 * l - 1)) * s
	local hp = (h % 360) / 60
	local x = c * (1 - abs(hp % 2 - 1))
	local m = l - c / 2
	local r, g, b = 0, 0, 0
	if hp < 1 then r, g = c, x
	elseif hp < 2 then r, g = x, c
	elseif hp < 3 then g, b = c, x
	elseif hp < 4 then g, b = x, c
	elseif hp < 5 then r, b = x, c
	else r, b = c, x end
	return r + m, g + m, b + m
end
Theme.FromHSL, Theme.ToHSL = FromHSL, ToHSL

-- Shows a hovered or targeted piece in a stronger version of its color, since a light laid over it would wash the art
-- out. k: 0 to 1. At 1 it goes SAT of the way to full saturation and LIGHT of the way to white. Greys only lighten, or
-- a cool grey would turn blue: the saturation starts at GREY and is full at HUED.
Theme.LIFT = { SAT = 0.5, LIGHT = 0.16, GREY = 0.08, HUED = 0.16 }
function Theme.Lift(r, g, b, k)
	if not k or k <= 0 then return r, g, b end
	local LIFT = Theme.LIFT
	local h, s, l = ToHSL(r, g, b)
	local hued = max(0, min(1, (s - LIFT.GREY) / (LIFT.HUED - LIFT.GREY)))
	return FromHSL(h, s + (1 - s) * LIFT.SAT * k * hued, l + (1 - l) * LIFT.LIGHT * k)
end

-- Signed shortest turn from one hue to another.
local function Turn(from, to)
	return (to - from + 540) % 360 - 180
end

-- Degrees to turn the hue of a color's lighter shades, toward the nearer of yellow and cyan. 0 for a grey.
local function Lean(h, s)
	if s < 0.08 then return 0 end
	local toYellow, toCyan = Turn(h, 60), Turn(h, 180)
	local nearest = abs(toYellow) < abs(toCyan) and toYellow or toCyan
	return max(-10, min(10, nearest))
end

-- The bright version of a color, made the way the palette makes `hot` from the accent.
function Theme.Hot(r, g, b)
	local h, s, l = ToHSL(r, g, b)
	local hotL = max(l, 0.66)
	return FromHSL(h + Lean(h, s), s, hotL + (1 - hotL) * 0.25)
end

-- Text contrast by APCA, the Accessible Perceptual Contrast Algorithm (APCA-W3 0.0.98G-4g, from the WCAG 3 draft).
-- Lc goes from about -108 to 106: positive for dark text on a light color, negative for light text on a dark one.
-- It's better than the WCAG 2.x ratio for white text on mid tones, and for colors near black. The least |Lc| for:
Theme.LC_BODY  = 75   -- running text
Theme.LC_LABEL = 60   -- labels, buttons, other short text
Theme.LC_LARGE = 45   -- large or heavy text (a title)
Theme.LC_MARK  = 30   -- anything that isn't text (a glyph, a divider)

-- A color's luminance as APCA defines it: a plain 2.4 power, soft-clamped near black.
local function ScreenY(r, g, b)
	r, g, b = max(0, min(1, r)), max(0, min(1, g)), max(0, min(1, b))
	local y = 0.2126729 * r ^ 2.4 + 0.7151522 * g ^ 2.4 + 0.0721750 * b ^ 2.4
	if y < 0.022 then y = y + (0.022 - y) ^ 1.414 end
	return y
end

-- Lc of text of luminance `words` on a surface of luminance `back`. A search for a color works out its surface's once.
local BLACK_Y, WHITE_Y = ScreenY(0, 0, 0), ScreenY(1, 1, 1)
local function LcOf(words, back)
	if abs(back - words) < 0.0005 then return 0 end
	if back > words then
		local c = (back ^ 0.56 - words ^ 0.57) * 1.14
		return c < 0.1 and 0 or (c - 0.027) * 100
	end
	local c = (back ^ 0.65 - words ^ 0.62) * 1.14
	return c > -0.1 and 0 or (c + 0.027) * 100
end

-- Lc of text in (tr, tg, tb) on (br, bg, bb).
function Theme.Lc(tr, tg, tb, br, bg, bb)
	return LcOf(ScreenY(tr, tg, tb), ScreenY(br, bg, bb))
end

-- LcOf turned round: on a surface of luminance `back`, |Lc| >= lc for text of at most the first luminance returned (dark
-- text), or at least the second (light text). -1 and more than 1: no such text.
local function Reach(back, lc)
	if lc <= 0 then return 2, -1 end
	local c = max(0.1, lc / 100 + 0.027) / 1.14   -- LcOf returns 0 below 0.1
	local dark = back ^ 0.56 - c
	return dark > 0 and dark ^ (1 / 0.57) or -1, (back ^ 0.65 + c) ^ (1 / 0.62)
end

-- Picks the better of a dark and a light ink, both slightly tinted with the color. If it still falls short of `lc`
-- (default Theme.LC_LABEL), it's moved toward pure black or white until it reads.
local INK_DEEP = 0.14     -- the dark ink: this share of the color
local INK_PALE = 0.88     -- the light ink: this far from the color toward white

-- back: the luminance of the color.
local function InkAt(r, g, b, lc, back)
	local ir, ig, ib = r + (1 - r) * INK_PALE, g + (1 - g) * INK_PALE, b + (1 - b) * INK_PALE
	local dr, dg, db = r * INK_DEEP, g * INK_DEEP, b * INK_DEEP
	local got, to = -LcOf(ScreenY(ir, ig, ib), back), 1
	local dark = LcOf(ScreenY(dr, dg, db), back)
	if dark > got then ir, ig, ib, got, to = dr, dg, db, dark, 0 end
	if got >= lc then return ir, ig, ib end
	local below, above = Reach(back, lc)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local y = ScreenY(ir + (to - ir) * t, ig + (to - ig) * t, ib + (to - ib) * t)
		if y <= below or y >= above then hi = t else lo = t end
	end
	return ir + (to - ir) * hi, ig + (to - ig) * hi, ib + (to - ib) * hi
end

function Theme.InkOn(r, g, b, lc)
	return InkAt(r, g, b, lc or Theme.LC_LABEL, ScreenY(r, g, b))
end

function Theme.OnColor(r, g, b)
	return Theme.InkOn(r, g, b)
end

-- Some colors are too mid-toned for either ink (black on the warrior's tan only reaches 55), so FaceFor changes their
-- lightness until one reads. The helpers aren't closures because a gradient calls this for each of its samples.
-- FaceReads: whether Theme.InkOn finds an ink that reads. InkOn can go as far as pure black or white, so it's enough to
-- test its first ink and the pure one on the same side.
local function FaceReads(r, g, b, lc)
	local back = ScreenY(r, g, b)
	local light = -LcOf(ScreenY(r + (1 - r) * INK_PALE, g + (1 - g) * INK_PALE, b + (1 - b) * INK_PALE), back)
	local dark = LcOf(ScreenY(r * INK_DEEP, g * INK_DEEP, b * INK_DEEP), back)
	if dark > light then return dark >= lc or LcOf(BLACK_Y, back) >= lc end
	return light >= lc or -LcOf(WHITE_Y, back) >= lc
end
local function FaceAt(h, s, l, lighter, t)
	return FromHSL(h, s, lighter and l + (1 - l) * t or l * (1 - t))
end
function Theme.FaceFor(r, g, b, lc)
	lc = lc or Theme.LC_LABEL
	if FaceReads(r, g, b, lc) then return r, g, b end
	local h, s, l = ToHSL(r, g, b)
	-- Lighter when dark text reads better on it, darker when light text does.
	local back = ScreenY(r, g, b)
	local lighter = LcOf(BLACK_Y, back) >= -LcOf(WHITE_Y, back)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local fr, fg, fb = FaceAt(h, s, l, lighter, t)
		if FaceReads(fr, fg, fb, lc) then hi = t else lo = t end
	end
	return FaceAt(h, s, l, lighter, hi)
end

-- Darkening a color so white text reads on it (Theme.Deep, Theme.Sink). Near yellow the hue turns toward amber and near
-- cyan toward blue, so a dark yellow is gold instead of olive. The chroma is capped so a pastel doesn't turn neon.
--   warm, cool   degrees the hue turns at full dark, from yellow and from cyan
--   within       degrees from yellow or cyan where that stops
--   past         degrees on the green side of yellow that still count as yellow
--   chroma       cap, as a multiple of the color's chroma
local SINK = { warm = 30, cool = 14, within = 30, past = 6, chroma = 1.25 }

local function SinkLean(h, s)
	if s < 0.08 then return 0 end
	local toYellow, toCyan = Turn(h, 60), Turn(h, 180)
	if abs(toYellow) < SINK.within and toYellow >= -SINK.past then
		return -SINK.warm * (1 - abs(toYellow) / SINK.within)
	elseif abs(toCyan) < SINK.within then
		return SINK.cool * (1 - abs(toCyan) / SINK.within)
	end
	return 0
end

-- t: 0 (unchanged) to 1 (black).
function Theme.Sink(r, g, b, t)
	local h, s, l = ToHSL(r, g, b)
	local chroma = (1 - abs(2 * l - 1)) * s
	local nl = l * (1 - t)
	local room = 1 - abs(2 * nl - 1)
	return FromHSL(h + SinkLean(h, s) * t, room > 0 and min(s, chroma * SINK.chroma / room) or 0, nl)
end

function Theme.Deep(r, g, b, lc)
	lc = lc or Theme.LC_BODY
	local Lc, Sink = Theme.Lc, Theme.Sink
	if -Lc(1, 1, 1, r, g, b) >= lc then return r, g, b end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local dr, dg, db = Sink(r, g, b, t)
		if -Lc(1, 1, 1, dr, dg, db) >= lc then hi = t else lo = t end
	end
	return Sink(r, g, b, hi)
end

-- Theme.Quiet moves a color's lightness toward the surface's until QUIET.keep of its contrast is left. It isn't greyed
-- out, but loses up to QUIET.fade of its chroma, because APCA only reads lightness and vivid colors look brighter.
Theme.QUIET = { keep = 0.7, fade = 0.25 }
local function QuietAt(h, lean, l, ground, chroma, t)
	local nl = l + (ground - l) * t
	local room = 1 - abs(2 * nl - 1)
	return FromHSL(h + lean * t, room > 0 and min(1, chroma * (1 - Theme.QUIET.fade * t) / room) or 0, nl)
end
function Theme.Quiet(r, g, b, sr, sg, sb, least)
	least = least or Theme.LC_LABEL
	local back = ScreenY(sr, sg, sb)
	local own = abs(LcOf(ScreenY(r, g, b), back))
	local want = max(least, own * Theme.QUIET.keep)
	if own <= want then return r, g, b end
	local h, s, l = ToHSL(r, g, b)
	local _, _, ground = ToHSL(sr, sg, sb)
	local chroma = (1 - abs(2 * l - 1)) * s
	local lean = SinkLean(h, s) * (ground < l and 1 or 0)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		if abs(LcOf(ScreenY(QuietAt(h, lean, l, ground, chroma, t)), back)) >= want then lo = t else hi = t end
	end
	return QuietAt(h, lean, l, ground, chroma, lo)
end

-- For white text on a health bar whose color shouldn't change: returns the alpha of the shade to put under the text.
function Theme.Veil(r, g, b, ir, ig, ib, lc)
	lc = lc or Theme.LC_BODY
	local Lc = Theme.Lc
	if -Lc(1, 1, 1, r, g, b) >= lc then return 0 end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local a = (lo + hi) / 2
		if -Lc(1, 1, 1, r + (ir - r) * a, g + (ig - g) * a, b + (ib - b) * a) >= lc then hi = a else lo = a end
	end
	return hi
end

-- Moves a text color toward the surface's ink only until it reads, so dim text stays dimmer than the rest.
-- ir, ig, ib: the ink to move toward, when it isn't Theme.InkOn's (white on a shaded bar).
function Theme.Readable(r, g, b, sr, sg, sb, lc, ir, ig, ib)
	local back = ScreenY(sr, sg, sb)
	local below, above = Reach(back, lc)
	local y = ScreenY(r, g, b)
	if y <= below or y >= above then return r, g, b end
	if not ir then ir, ig, ib = InkAt(sr, sg, sb, lc, back) end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		y = ScreenY(r + (ir - r) * t, g + (ig - g) * t, b + (ib - b) * t)
		if y <= below or y >= above then hi = t else lo = t end
	end
	return r + (ir - r) * hi, g + (ig - g) * hi, b + (ib - b) * hi
end

-- For a colored word in white text. Theme.Readable turns a pink, blue or violet on a dark surface nearly white. This
-- raises the saturation to full and only then changes the lightness. A grey stays grey.
function Theme.Vivid(r, g, b, sr, sg, sb, lc)
	local Lc = Theme.Lc
	if abs(Lc(r, g, b, sr, sg, sb)) >= lc then return r, g, b end
	local h, s, l = ToHSL(r, g, b)
	local vivid = s >= 0.08 and 1 or s
	local lighter = -Lc(1, 1, 1, sr, sg, sb) >= Lc(0, 0, 0, sr, sg, sb)
	local function At(t)
		return FromHSL(h, vivid, lighter and l + (1 - l) * t or l * (1 - t))
	end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local vr, vg, vb = At(t)
		if abs(Lc(vr, vg, vb, sr, sg, sb)) >= lc then hi = t else lo = t end
	end
	return At(hi)
end

function Theme.Chroma(r, g, b)
	return max(r, g, b) - min(r, g, b)
end

-- WCAG 2.x relative luminance, for Theme.Contrast.
local function Linear(c)
	return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

local function Luminance(r, g, b)
	return 0.2126 * Linear(r) + 0.7152 * Linear(g) + 0.0722 * Linear(b)
end

function Theme.Contrast(r1, g1, b1, r2, g2, b2)
	local a, b = Luminance(r1, g1, b1), Luminance(r2, g2, b2)
	if a < b then a, b = b, a end
	return (a + 0.05) / (b + 0.05)
end

-- Theme.Readable by WCAG ratio instead of APCA.
function Theme.Legible(r, g, b, sr, sg, sb, ratio)
	local Contrast = Theme.Contrast
	if Contrast(r, g, b, sr, sg, sb) >= ratio then return r, g, b end
	local ir, ig, ib = Theme.OnColor(sr, sg, sb)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		if Contrast(r + (ir - r) * t, g + (ig - g) * t, b + (ib - b) * t, sr, sg, sb) >= ratio then hi = t else lo = t end
	end
	return r + (ir - r) * hi, g + (ig - g) * hi, b + (ib - b) * hi
end

-- Kin: fits a look's fixed color (paint, rust) to any accent. The color was chosen to go with some accents (`beside`)
-- and stays the same for those. For another accent, its hue turns and its chroma scales as the accent's do, in OKLab;
-- its lightness stays. The further the accent's hue is from `beside`, the closer the result gets to the accent's hue.
-- With several `beside`, the results are averaged, the nearest accent counting most.
--   color   { r, g, b }
--   beside  a preset's key ("grunge") for its accent, or { r, g, b }; one or a list
--   accent  a function returning r, g, b (default Theme.Accent)
do
	-- FAR: degrees of accent hue until the color's hue offset is gone, or WIDE times the offset if that's more.
	-- MOST: the chroma's largest multiplier. NEAR: squared OKLab distance at which two accents count as the same.
	local KIN = { FAR = 120, WIDE = 1.25, MOST = 1.6, NEAR = 1e-8, STEPS = 16 }
	local cos, sin, rad, deg, atan2, sqrt = math.cos, math.sin, math.rad, math.deg, math.atan2, math.sqrt

	local function Lin(c) return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
	local function Unlin(c)
		c = max(0, min(1, c))
		return c <= 0.0031308 and c * 12.92 or 1.055 * c ^ (1 / 2.4) - 0.055
	end
	local function Cbrt(x) return x < 0 and -((-x) ^ (1 / 3)) or x ^ (1 / 3) end
	local function Lab(r, g, b)
		r, g, b = Lin(r), Lin(g), Lin(b)
		local l = Cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
		local m = Cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
		local s = Cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
		return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
			1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
			0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
	end
	-- OKLab to linear RGB, unclamped: outside 0 to 1 for a color the screen can't show.
	local function Light(L, a, b)
		local l = L + 0.3963377774 * a + 0.2158037573 * b
		local m = L - 0.1055613458 * a - 0.0638541728 * b
		local s = L - 0.0894841775 * a - 1.2914855480 * b
		l, m, s = l * l * l, m * m * m, s * s * s
		return 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
			-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
			-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
	end
	local function Fits(L, a, b)
		local r, g, bl = Light(L, a, b)
		return r >= -1e-6 and r <= 1 + 1e-6 and g >= -1e-6 and g <= 1 + 1e-6 and bl >= -1e-6 and bl <= 1 + 1e-6
	end
	-- OKLab to RGB. Lowers the chroma until the screen can show the color.
	local function Screen(L, a, b)
		if not Fits(L, a, b) then
			local lo, hi = 0, 1
			for _ = 1, KIN.STEPS do
				local mid = (lo + hi) / 2
				if Fits(L, a * mid, b * mid) then lo = mid else hi = mid end
			end
			a, b = a * lo, b * lo
		end
		local r, g, bl = Light(L, a, b)
		return Unlin(r), Unlin(g), Unlin(bl)
	end
	local function Polar(a, b) return sqrt(a * a + b * b), deg(atan2(b, a)) end

	-- The `beside` accents in OKLab: { L, a, b, chroma, hue } each. Unknown presets are skipped.
	local function Bases(beside)
		local list = type(beside) == "table" and type(beside[1]) ~= "number" and beside or { beside }
		local out = {}
		for _, base in ipairs(list) do
			local r, g, b
			if type(base) == "string" then r, g, b = Theme.PresetAccent(base) else r, g, b = base[1], base[2], base[3] end
			if r then
				local L, A, B = Lab(r, g, b)
				local C, h = Polar(A, B)
				out[#out + 1] = { L, A, B, C, h }
			end
		end
		return out
	end

	function Theme.Kin(color, beside, accent)
		accent = accent or Theme.Accent
		local cr, cg, cb = color[1], color[2], color[3]
		local L, CA, CB = Lab(cr, cg, cb)
		local C, h = Polar(CA, CB)
		local bases
		local last = {}   -- cache: the last accent and its result
		return function()
			local r, g, b = accent()
			if r == last[1] and g == last[2] and b == last[3] then return last[4], last[5], last[6] end
			bases = bases or Bases(beside)
			local AL, Aa, Ab = Lab(r, g, b)
			local AC, Ah = Polar(Aa, Ab)
			local sw, sa, sb, exact = 0, 0, 0, #bases == 0
			for _, base in ipairs(bases) do
				local d = (AL - base[1]) ^ 2 + (Aa - base[2]) ^ 2 + (Ab - base[3]) ^ 2
				if d < KIN.NEAR then
					exact = true
					break
				end
				local lean = Turn(base[5], h)
				local far = max(KIN.FAR, abs(lean) * KIN.WIDE)
				local hue = Ah + lean * max(0, 1 - abs(Turn(base[5], Ah)) / far)
				local strength = base[4] > 0 and C * min(KIN.MOST, AC / base[4]) or 0
				local w = 1 / d
				sw, sa, sb = sw + w, sa + w * strength * cos(rad(hue)), sb + w * strength * sin(rad(hue))
			end
			local kr, kg, kb = cr, cg, cb
			if not exact then kr, kg, kb = Screen(L, sa / sw, sb / sw) end
			last[1], last[2], last[3], last[4], last[5], last[6] = r, g, b, kr, kg, kb
			return kr, kg, kb
		end
	end

	-- Gilt: the metal trim that suits each accent, by OKLab hue in degrees, blended between two entries. An accent with
	-- chroma below GREY gets silver, blending into the hue's metal up to HUED.
	local GILT = { GOLD = { 0.88, 0.70, 0.34 }, SILVER = { 0.82, 0.82, 0.84 }, GREY = 0.02, HUED = 0.07,
		METALS = {
			{ 18, "gold" }, { 96, "gold" },
			{ 140, { 0.85, 0.83, 0.54 } },   -- green gold
			{ 168, { 0.70, 0.85, 0.78 } },   -- white gold, a cast of jade
			{ 215, { 0.70, 0.84, 0.90 } },   -- ice
			{ 255, { 0.72, 0.79, 0.93 } },   -- platinum, a cast of blue
			{ 300, { 0.83, 0.74, 0.93 } },   -- lilac
			{ 355, { 0.90, 0.62, 0.56 } },   -- rose gold
		} }
	local metals, gold, silver
	local gilt = {}   -- cache: the last accent and lean, and the result
	-- Blends one channel (i: 2 to 4 for L, a, b). t: from metal lo to hi. k: from silver to that. lean: from gold to
	-- that. All 0 to 1.
	local function Metal(lo, hi, i, t, k, lean)
		local v = lo[i] + (hi[i] - lo[i]) * t
		v = silver[i - 1] + (v - silver[i - 1]) * k
		return gold[i - 1] + (v - gold[i - 1]) * lean
	end
	function Theme.Gilt(accent, lean)
		local r, g, b = (accent or Theme.Accent)()
		lean = lean or 1
		if r == gilt[1] and g == gilt[2] and b == gilt[3] and lean == gilt[4] then return gilt[5], gilt[6], gilt[7] end
		local G = GILT.GOLD
		if not metals then
			gold, silver, metals = { Lab(G[1], G[2], G[3]) }, { Lab(GILT.SILVER[1], GILT.SILVER[2], GILT.SILVER[3]) }, {}
			for i, m in ipairs(GILT.METALS) do
				local c = m[2] == "gold" and G or m[2]
				local L, A, B = Lab(c[1], c[2], c[3])
				metals[i] = { m[1], L, A, B, gold = m[2] == "gold" }
			end
		end
		local _, A, B = Lab(r, g, b)
		local C, h = Polar(A, B)
		h = h % 360
		local n = #metals
		local lo, hi = metals[n], metals[1]
		for i = 1, n do
			if h < metals[i][1] then
				lo, hi = metals[i - 1] or metals[n], metals[i]
				break
			end
		end
		local k = max(0, min(1, (C - GILT.GREY) / (GILT.HUED - GILT.GREY)))
		local kr, kg, kb
		if lean <= 0 or (lo.gold and hi.gold and k >= 1) then
			kr, kg, kb = G[1], G[2], G[3]
		else
			local span = (hi[1] - lo[1]) % 360
			local t = span > 0 and ((h - lo[1]) % 360) / span or 0
			lean = min(1, lean)
			kr, kg, kb = Screen(Metal(lo, hi, 2, t, k, lean), Metal(lo, hi, 3, t, k, lean), Metal(lo, hi, 4, t, k, lean))
		end
		gilt[1], gilt[2], gilt[3], gilt[4], gilt[5], gilt[6], gilt[7] = r, g, b, lean, kr, kg, kb
		return kr, kg, kb
	end

	-- deepen: how much lightness to lose per unit of chroma lost (default 0). Without it the color looks milky.
	function Theme.Rich(r, g, b, most, deepen)
		local L, A, B = Lab(r, g, b)
		local C = sqrt(A * A + B * B)
		if C <= most then return r, g, b end
		local k = most / C
		return Screen(L - (deepen or 0) * (C - most), A * k, B * k)
	end
end

local function Put(t, r, g, b, a)
	t[1], t[2], t[3] = r, g, b
	if a then t[4] = a end
end

local function Blend(t, grey, accent, amount, a)
	Put(t, grey[1] + (accent[1] - grey[1]) * amount, grey[2] + (accent[2] - grey[2]) * amount,
		grey[3] + (accent[3] - grey[3]) * amount, a)
end

-- The palettes

local ui = {
	bg = {}, bgHot = {}, panel = {}, row = {}, rowEdge = {},   -- near-black surfaces
	hud = {}, hudStrip = {},                                    -- panel at the Background setting; bgHot, solid
	tip = {},                                                   -- panel for tooltips, more solid than hud
	fill = {}, border = {}, hot = {},                           -- on / selected, edges, hover / focus
	text = {}, dim = {}, head = {},
	quiet = {}, quietAlert = {},      -- text and alert for less important rows (Theme.Quiet)
	alert   = { 1.00, 0.81, 0.38 },   -- gold: unread, waiting on you
	onAlert = { 0.16, 0.11, 0.02 },   -- text on gold
	onAccent = {},                    -- text on the accent (Theme.InkOn)
	face = {}, onFace = {},           -- the accent, adjusted so text reads on it (Theme.FaceFor), and that text
	onFill = {},                      -- text and marks on the fill (a primary button, a checked box)
	pick = {}, onPick = {}, onPickDim = {},   -- a picked row, its text and its dim text
	good  = { 0.40, 1.00, 0.78 },   -- done, full, yes
	bad     = { 1.00, 0.42, 0.38 },   -- no, declined
	rest    = { 1.00, 0.88, 0.25 },   -- the glow round your frame while resting (UI.StatusPulse)
	fight   = { 1.00, 0.10, 0.06 },   -- the same while attacking
	track   = { 0.02, 0.02, 0.025, 1 },   -- a bar's empty track
	pressed = { 0.03, 0.03, 0.03, 1 },    -- a pressed row or button
	worldInk = { 0.925, 0.910, 0.870 },   -- text over the world, a bar or the map: a warm white
}
-- Tints multiply grey art, so these are lighter than the flat colors above.
local skin = {
	metal = {}, lit = {}, inset = {}, on = {}, well = {}, idle = {}, hudMetal = {},
	glyph = ui.head, hover = ui.hot, panel = ui.panel, strip = ui.bgHot, edge = ui.border, text = ui.head,
	hud = ui.hud, hudStrip = ui.hudStrip,
}
local ramp = { {}, {}, {} }
Theme.ui, Theme.skin, Theme.ramp = ui, skin, ramp
-- Compute mixes a little of the accent into each of these.
local GREY = { border = { 0.23, 0.23, 0.25 }, rowEdge = { 0.17, 0.17, 0.19 }, bg = { 0.072, 0.072, 0.078 },
	bgHot = { 0.125, 0.125, 0.135 }, panel = { 0.055, 0.055, 0.060 }, row = { 0.105, 0.105, 0.115 }, dim = { 0.56, 0.57, 0.60 },
	metal = { 0.74, 0.74, 0.78 }, lit = { 0.93, 0.93, 0.95 }, inset = { 0.34, 0.34, 0.37 }, well = { 0.16, 0.16, 0.17 },
	idle = { 0.40, 0.40, 0.43 } }
-- For looks that set a metal (UI.LookMetal), how much of it each edge gets: { edge, its grey, share, alpha }.
local METAL_EDGE = {
	{ ui.border, GREY.border, 0.45, 1 },
	{ ui.rowEdge, GREY.rowEdge, 0.35, 1 },
	{ skin.idle, GREY.idle, 0.40 },
	{ skin.inset, GREY.inset, 0.30 },
}
Theme.light, Theme.icon = {}, {}

local accent = { 0, 0, 0 }
local WHITE = { 1, 1, 1 }
local FILL_LUMA = 0.30   -- brightness cap for the fill
-- Limits for Theme.Rich, so a vivid accent doesn't get loud on buttons and tabs: the chroma cap for each color, and how
-- much it darkens for the chroma it loses. `wide` is for whole surfaces, so its cap is the lowest.
local RICH = { fill = 0.13, fillDeepen = 0.6, hot = 0.08, hotDeepen = 1.0, wide = 0.06, wideDeepen = 0.5 }

function Theme.Wide(r, g, b)
	return Theme.Rich(r, g, b, RICH.wide, RICH.wideDeepen)
end
local PICK = 0.38        -- share of the fill in a picked row
local DIM_MORE = 8       -- extra Lc for dim text, because see-through panels let the world show behind it

Theme.STRENGTH = 55      -- default Background, in percent
Theme.LEAST = 30         -- lowest Background: below it some looks' backgrounds disappear
local glazed = -1        -- the Background the palette was last built at, 0 to 1

function Theme.Strength()
	local db = core.db
	local percent = db and db.strength
	if type(percent) ~= "number" then percent = Theme.STRENGTH end
	return max(Theme.LEAST, min(100, percent)) / 100
end

-- Lowest opacity of tooltips at any Background setting.
Theme.OVER = 0.88

function Theme.TipStrength()
	return Theme.OVER + (1 - Theme.OVER) * Theme.Strength()
end

-- Updates the colors that depend on the Background setting. Title strips and edges stay solid.
local function Glaze()
	glazed = Theme.Strength()
	Put(ui.tip, ui.panel[1], ui.panel[2], ui.panel[3], Theme.TipStrength())
	Put(ui.hud, ui.panel[1], ui.panel[2], ui.panel[3], glazed)
	Put(ui.hudStrip, ui.bgHot[1], ui.bgHot[2], ui.bgHot[3], 1)
	Put(skin.hudMetal, skin.metal[1], skin.metal[2], skin.metal[3], skin.metal[4] or 1)
end

local function Compute(r, g, b)
	Put(accent, r, g, b)
	local h, s, l = ToHSL(r, g, b)
	-- Lighter shades turn toward yellow or cyan, darker ones away from it.
	local lean = Lean(h, s)
	local hLight, hDeep = h + lean, h - lean / 2

	Put(ramp[1], FromHSL(hDeep, min(1, s * 1.05), l * 0.80))
	Put(ramp[2], r, g, b)
	Put(ramp[3], FromHSL(hLight, s, l + (1 - l) * 0.42))
	Blend(Theme.light, ramp[3], WHITE, 0.72)
	Blend(Theme.icon, accent, WHITE, 0.30)
	Put(ui.onAccent, Theme.OnColor(r, g, b))
	ui.onAccent[4] = 1
	Put(ui.face, Theme.FaceFor(r, g, b))
	ui.face[4] = 1
	Put(ui.onFace, Theme.InkOn(ui.face[1], ui.face[2], ui.face[3]))
	ui.onFace[4] = 1

	-- Text goes on the fill, so cap its perceived brightness (a rogue's yellow becomes old gold).
	local fr, fg, fb = FromHSL(hDeep, min(s, 0.85), max(0.24, min(0.40, l * 0.62)))
	local glare = (0.299 * fr + 0.587 * fg + 0.114 * fb) / FILL_LUMA
	if glare > 1 then fr, fg, fb = fr / glare, fg / glare, fb / glare end
	fr, fg, fb = Theme.Rich(fr, fg, fb, RICH.fill, RICH.fillDeepen)
	Put(ui.fill, fr, fg, fb, 1)
	Put(ui.onFill, Theme.InkOn(fr, fg, fb, Theme.LC_LABEL))
	ui.onFill[4] = 1
	local hr, hg, hb = Theme.Hot(r, g, b)
	Put(ui.hot, Theme.Rich(hr, hg, hb, RICH.hot, RICH.hotDeepen))
	ui.hot[4] = 1
	Blend(ui.head, ramp[3], WHITE, 0.45)
	Blend(ui.text, WHITE, accent, 0.06)
	Blend(ui.border, GREY.border, accent, 0.14, 1)
	Blend(ui.rowEdge, GREY.rowEdge, accent, 0.10, 1)
	Blend(ui.bg, GREY.bg, accent, 0.025, 0.90)
	Blend(ui.bgHot, GREY.bgHot, accent, 0.04, 0.95)
	Blend(ui.panel, GREY.panel, accent, 0.02, 0.96)
	Blend(ui.row, GREY.row, accent, 0.03, 0.78)
	Blend(ui.dim, GREY.dim, accent, 0.10)
	Put(ui.dim, Theme.Readable(ui.dim[1], ui.dim[2], ui.dim[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_LABEL + DIM_MORE))
	-- The alert color marks things rather than being text here, so it may go lower.
	Put(ui.quiet, Theme.Quiet(ui.text[1], ui.text[2], ui.text[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_LABEL))
	Put(ui.quietAlert, Theme.Quiet(ui.alert[1], ui.alert[2], ui.alert[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_MARK))
	-- The plain fill is too bright for both text and dim text to read on, so a picked row only gets part of it.
	Blend(ui.pick, ui.panel, ui.fill, PICK, 1)
	Put(ui.onPick, Theme.Readable(ui.text[1], ui.text[2], ui.text[3], ui.pick[1], ui.pick[2], ui.pick[3], Theme.LC_BODY))
	Put(ui.onPickDim, Theme.Readable(ui.dim[1], ui.dim[2], ui.dim[3], ui.pick[1], ui.pick[2], ui.pick[3], Theme.LC_LABEL))

	Blend(skin.metal, GREY.metal, accent, 0.16)
	Blend(skin.lit, GREY.lit, accent, 0.22)
	-- Some looks set a heading color (UI.LookInks) or a metal (UI.LookMetal), so our headings, rings and edges match
	-- the game's gold text and its bronze or silver frames.
	local inks = Shy.UI and Shy.UI.LookInks and Shy.UI.LookInks()
	if inks and inks.head then Put(ui.head, inks.head[1], inks.head[2], inks.head[3]) end
	local own = Shy.UI and Shy.UI.LookMetal and Shy.UI.LookMetal()
	if own then
		Put(skin.metal, own[1], own[2], own[3])
		Put(skin.lit, own[1] + (1 - own[1]) * 0.6, own[2] + (1 - own[2]) * 0.6, own[3] + (1 - own[3]) * 0.6)
	end
	Blend(skin.inset, GREY.inset, accent, 0.10)
	Blend(skin.well, GREY.well, accent, 0.05)
	Blend(skin.idle, GREY.idle, accent, 0.08)
	if own then
		for _, e in ipairs(METAL_EDGE) do Blend(e[1], e[2], own, e[3], e[4]) end
	end
	Blend(skin.on, accent, Theme.light, 0.15)
	Glaze()
end

function Theme.Ramp(u)
	u = max(0, min(1, u)) * 2
	local i = min(2, floor(u) + 1)
	local a, b, f = ramp[i], ramp[i + 1], u - (i - 1)
	return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
end

function Theme.Accent()
	return accent[1], accent[2], accent[3]
end

-- The same numbers as Theme.Accent, but a separate function: passed as a color to Paint, Tint or Ink, it never gets the
-- gradient (see Auto). Use it for buttons, and for anything that fades, since a gradient's texture would flash white.
-- Theme.Scope still applies.
function Theme.AccentSolid()
	return accent[1], accent[2], accent[3]
end

-- Fixed, not from the accent: a rogue's accent and energy are both yellow already.
Theme.COMBO = {
	{ 1.00, 0.84, 0.32 },   -- gold
	{ 1.00, 0.66, 0.20 },   -- amber
	{ 1.00, 0.47, 0.14 },   -- orange
	{ 0.98, 0.29, 0.13 },   -- vermilion
	{ 0.92, 0.12, 0.16 },   -- crimson
}

function Theme.Combo(i, count)
	local heat = Theme.COMBO
	local u = count > 1 and (i - 1) / (count - 1) * (#heat - 1) or 0
	local low = max(1, min(#heat - 1, floor(u) + 1))
	local a, b, f = heat[low], heat[low + 1], u - (low - 1)
	return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
end

-- Threat colors for nameplates and the threat meter. The meaning depends on your role (see Shy.Threat).
Theme.THREAT = {
	held     = { 0.24, 0.84, 0.40 },   -- safe
	slipping = { 0.98, 0.58, 0.16 },   -- about to change
	lost     = { 0.90, 0.20, 0.18 },   -- a tank lost it, or it's on you and you're not a tank
	theirs   = { 0.42, 0.58, 0.76 },   -- another tank has it
}

function Theme.Threat(margin)
	local c = Theme.THREAT
	local lo, hi, t
	if margin < 0.5 then
		lo, hi, t = c.lost, c.slipping, margin * 2
	else
		lo, hi, t = c.slipping, c.held, (margin - 0.5) * 2
	end
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
end

-- By debuff type. The keys are the game's dispel names (AuraUtil).
Theme.HARM = {
	None    = { 1.00, 0.20, 0.17 },   -- red
	Bleed   = { 1.00, 0.20, 0.17 },
	Poison  = { 0.25, 0.95, 0.35 },   -- green
	Curse   = { 0.74, 0.38, 1.00 },   -- purple
	Magic   = { 0.25, 0.62, 1.00 },   -- blue
	Disease = { 1.00, 0.66, 0.20 },   -- amber
}

function Theme.Harm(kind)
	local c = Theme.HARM[kind] or Theme.HARM.None
	return c[1], c[2], c[3]
end

-- By school mask (Enum.Damageclass.MaskPhysical ... MaskArcane). Theme.School averages them for several schools.
Theme.SCHOOL = {
	[1]  = { 1.00, 0.97, 0.90 },   -- physical: white
	[2]  = { 1.00, 0.90, 0.50 },   -- holy: pale gold
	[4]  = { 1.00, 0.52, 0.16 },   -- fire: orange
	[8]  = { 0.45, 0.95, 0.40 },   -- nature: green
	[16] = { 0.50, 0.86, 1.00 },   -- frost: ice blue
	[32] = { 0.72, 0.52, 1.00 },   -- shadow: violet
	[64] = { 1.00, 0.52, 0.94 },   -- arcane: pink
}

function Theme.School(mask)
	local one = Theme.SCHOOL[mask]
	if one then return one[1], one[2], one[3] end
	local r, g, b, n = 0, 0, 0, 0
	for bit, c in pairs(Theme.SCHOOL) do
		if mask % (bit * 2) >= bit then r, g, b, n = r + c[1], g + c[2], b + c[3], n + 1 end
	end
	if n == 0 then one = Theme.SCHOOL[1] return one[1], one[2], one[3] end
	return r / n, g / n, b / n
end

-- By Enum.PowerType. Lighter than the default bar colors so a thin line shows on dark art.
Theme.POWER = {
	[0] = { 0.38, 0.64, 1.00 },   -- mana
	[1] = { 1.00, 0.29, 0.22 },   -- rage
	[2] = { 1.00, 0.62, 0.30 },   -- focus
	[3] = { 1.00, 0.88, 0.30 },   -- energy
}

function Theme.Power(kind)
	local c = Theme.POWER[kind] or Theme.POWER[0]
	return c[1], c[2], c[3]
end

-- By kind of transport, as Shy.Way names them, for lines and marks on the map.
Theme.TRAVEL = {
	flight   = { 0.30, 0.86, 0.80 },   -- teal
	boat     = { 0.24, 0.48, 1.00 },   -- blue
	zeppelin = { 1.00, 0.44, 0.24 },   -- orange
}
Theme.TRAVEL.airboat, Theme.TRAVEL.tram, Theme.TRAVEL.portal = Theme.TRAVEL.flight, Theme.TRAVEL.flight, Theme.TRAVEL.flight

-- For a dock with several destinations: the first, second and third stop, and the way back (home).
Theme.TRAVEL_STOPS = {
	{ 0.36, 0.72, 1.00 },   -- sky
	{ 0.80, 0.55, 1.00 },   -- lilac
	{ 1.00, 0.60, 0.74 },   -- rose
	home = { 0.70, 0.74, 0.82 },
}

-- The colors you can pick for map notes and drawings, in menu order. Each shows on both the parchment and terrain maps.
Theme.NOTE = {
	{ key = "gold",   name = "Gold",   color = { 1.00, 0.80, 0.30 } },
	{ key = "red",    name = "Red",    color = { 1.00, 0.36, 0.30 } },
	{ key = "green",  name = "Green",  color = { 0.45, 0.95, 0.40 } },
	{ key = "teal",   name = "Teal",   color = { 0.30, 0.86, 0.80 } },
	{ key = "violet", name = "Violet", color = { 0.74, 0.56, 1.00 } },
	{ key = "white",  name = "White",  color = { 0.96, 0.96, 0.94 } },
}

function Theme.Note(key)
	for _, ink in ipairs(Theme.NOTE) do
		if ink.key == key then return ink.color end
	end
	return Theme.NOTE[1].color
end

-- Map pins, numbered marks and other small signs.
Theme.MARK = {
	steel    = skin.metal,              -- rims. The same table, so it follows the look's metal
	graphite = { 0.08, 0.08, 0.09 },    -- a number or sign on a lit mark
	white    = { 0.96, 0.96, 0.98 },    -- a number or sign on an unlit mark, and the route
	slate    = { 0.26, 0.31, 0.42 },    -- an unlit pin
}

Theme.CLASSIFICATION = {
	elite     = { 1.00, 0.88, 0.29 },   -- gold
	rare      = { 0.86, 0.87, 0.90 },   -- silver
	worldboss = { 1.00, 0.45, 0.10 },   -- orange
}
Theme.CLASSIFICATION.rareelite = Theme.CLASSIFICATION.rare

Theme.REACTION = {
	hostile  = { 1.00, 0.27, 0.27 },
	neutral  = { 1.00, 0.85, 0.25 },
	friendly = { 0.35, 1.00, 0.40 },
	tapped   = { 0.55, 0.55, 0.55 },   -- tagged by someone else
}

Theme.SIGN = {
	spirit = { 0.70, 0.88, 1.00 },   -- spirit healers
	breath = { 0.50, 0.82, 1.00 },   -- your breath under water
	sky    = { 0.44, 0.80, 1.00 },   -- somewhere to explore, or an objective of no other kind
	dead   = { 0.55, 0.55, 0.58 },   -- a dead unit's name and level
	trace  = { 1.00, 0.18, 0.78 },   -- magenta: a developer's traced route
}
Theme.SWIPE = { 0, 0, 0, 0.80 }   -- a cooldown's dark sweep, darker than the game's so its edge is easy to see

-- By instance map ID (see Shy.Instances.Theme).
Theme.PLACES = {
	[389] = { color = { 0.95, 0.42, 0.14 }, look = "forged" },     -- Ragefire Chasm: lava under the city
	[3065] = { color = { 0.90, 0.70, 0.28 }, look = "forged" },    -- The Hall of Thanes: dwarven gold
	[2999] = { color = { 0.52, 0.78, 0.32 }, look = "eclipse" },   -- Ruins of Lordaeron: the blight
	[43] = { color = { 0.30, 0.80, 0.50 }, look = "clear" },       -- Wailing Caverns: venom
	[36] = { color = { 0.82, 0.20, 0.17 }, look = "riveted" },     -- The Deadmines: Defias red, mine iron
	[33] = { color = { 0.60, 0.45, 0.90 }, look = "eclipse" },     -- Shadowfang Keep: moonlight
	[48] = { color = { 0.18, 0.66, 0.74 }, look = "clear" },       -- Blackfathom Deeps: deep water
	[34] = { color = { 0.66, 0.68, 0.72 }, look = "steel" },       -- The Stockade: prison iron
	[2998] = { color = { 0.86, 0.62, 0.30 }, look = "riveted" },   -- Excavation Site: lantern light
	[2959] = { color = { 0.82, 0.38, 0.88 }, look = "eclipse" },   -- City of Dalaran: the arcane
	[90] = { color = { 0.68, 0.88, 0.20 }, look = "riveted" },     -- Gnomeregan: radiation
	[47] = { color = { 0.78, 0.54, 0.24 }, look = "forged" },      -- Razorfen Kraul: thorns and earth
	[189] = { color = { 0.86, 0.16, 0.20 }, look = "steel" },      -- Scarlet Monastery: the crusade's red
	[129] = { color = { 0.56, 0.62, 0.48 }, look = "eclipse" },    -- Razorfen Downs: bone and rot
	[70] = { color = { 0.84, 0.68, 0.40 }, look = "forged" },      -- Uldaman: titan stone
	[209] = { color = { 0.94, 0.76, 0.34 }, look = "clear" },      -- Zul'Farrak: sand
	[349] = { color = { 0.74, 0.44, 0.84 }, look = "clear" },      -- Maraudon: crystal
	[109] = { color = { 0.24, 0.72, 0.42 }, look = "eclipse" },    -- Sunken Temple: jade
	[230] = { color = { 0.96, 0.46, 0.12 }, look = "forged" },     -- Blackrock Depths: the forge
	[429] = { color = { 0.50, 0.76, 0.30 }, look = "clear" },      -- Dire Maul: overgrown halls
	[229] = { color = { 0.90, 0.30, 0.14 }, look = "riveted" },    -- Blackrock Spire: ember
	[289] = { color = { 0.52, 0.80, 0.70 }, look = "eclipse" },    -- Scholomance: ghost light
	[329] = { color = { 0.92, 0.52, 0.18 }, look = "steel" },      -- Stratholme: the burning city
	[531] = { color = { 0.80, 0.66, 0.30 }, look = "eclipse" },    -- Ahn'Qiraj Temple: old gold
	[509] = { color = { 0.92, 0.74, 0.36 }, look = "clear" },      -- Ruins of Ahn'Qiraj: sand
	[469] = { color = { 0.86, 0.18, 0.16 }, look = "forged" },     -- Blackwing Lair: dragon red
	[409] = { color = { 0.98, 0.50, 0.10 }, look = "forged" },     -- Molten Core: fire
	[533] = { color = { 0.44, 0.74, 0.90 }, look = "steel" },      -- Naxxramas: frost
	[249] = { color = { 0.70, 0.30, 0.86 }, look = "forged" },     -- Onyxia's Lair: the broodmother
	[309] = { color = { 0.30, 0.76, 0.36 }, look = "clear" },      -- Zul'Gurub: jungle
}

function Theme.Hex(c)
	return format("%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end

function Theme.Wrap(c, text)
	return "|cff" .. Theme.Hex(c) .. text .. "|r"
end

-- The gradient
--
-- A ramp is the accent as several colors. Its stops sit between 0 and 1. A midpoint says where two stops mix evenly.
--   g = { stops = { { at, h, s, l }, ... }, mids = { m, ... }, spread = "across" | "along", flow = 0 to FLOW }
--   spread "across"  one ramp over the whole screen: a region gets the part at its position
--   spread "along"   the whole ramp over each frame, left to right
--   flow             how fast the ramp drifts. At the end it runs back, so there's no jump
--
-- Colors blend in RGB between stops, the same as a texture's SetGradient. That's why a texture cut at every bend shows
-- the ramp exactly. Only regions colored with Theme.Accent through Theme.Paint, Tint or Ink get the ramp ("Regions that
-- follow the theme"). Buttons, fills, palettes and icons use one color, the ramp's key (Grad.Key).
local Grad = {}
Theme.Grad = Grad
Grad.MIN, Grad.MAX = 2, 8          -- stops in a ramp
Grad.MID = { 0.05, 0.95 }          -- range of a midpoint, as a share of the way between its stops
Grad.FLOW = 10                     -- the fastest flow (0: still)
local SPREADS = { across = true, along = true }

local function Num(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v then return default end
	return max(lo, min(hi, v))
end

-- Returns a valid copy of a ramp from saved or shared data: stops sorted, values in range, missing midpoints added.
-- nil with fewer than MIN stops.
function Grad.Clean(g)
	if type(g) ~= "table" or type(g.stops) ~= "table" then return nil end
	local stops = {}
	for _, s in ipairs(g.stops) do
		if type(s) == "table" and #stops < Grad.MAX then
			stops[#stops + 1] = { at = Num(s.at, 0, 1, 0), h = Num(s.h, -1e6, 1e6, 0) % 360, s = Num(s.s, 0, 1, 0), l = Num(s.l, 0, 1, 0.5) }
		end
	end
	if #stops < Grad.MIN then return nil end
	for i = 2, #stops do   -- a stable sort, unlike table.sort: stops at the same place keep their order
		local j = i
		while j > 1 and stops[j].at < stops[j - 1].at do
			stops[j], stops[j - 1] = stops[j - 1], stops[j]
			j = j - 1
		end
	end
	local mids = {}
	for i = 1, #stops - 1 do mids[i] = Num(type(g.mids) == "table" and g.mids[i], Grad.MID[1], Grad.MID[2], 0.5) end
	return { stops = stops, mids = mids, spread = SPREADS[g.spread] and g.spread or "across", flow = floor(Num(g.flow, 0, Grad.FLOW, 0) + 0.5) }
end

function Grad.Color(stop)
	return FromHSL(stop.h, stop.s, stop.l)
end

-- The ramp's color at u (0 to 1). Before the first stop and after the last, it's that stop's color.
function Grad.Sample(g, u)
	local stops, mids = g.stops, g.mids
	u = max(0, min(1, u))
	local first = stops[1]
	if u <= first.at or #stops == 1 then return Grad.Color(first) end
	for i = 1, #stops - 1 do
		local a, b = stops[i], stops[i + 1]
		if u <= b.at then
			local span = b.at - a.at
			local t = span > 1e-9 and (u - a.at) / span or 1
			local m = mids and mids[i] or 0.5
			if t <= m then t = 0.5 * t / m else t = 0.5 + 0.5 * (t - m) / (1 - m) end
			local ar, ag, ab = Grad.Color(a)
			local br, bg, bb = Grad.Color(b)
			return ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t
		end
	end
	return Grad.Color(stops[#stops])
end

-- Where the blend changes slope, sorted: every stop, and every midpoint that isn't in the middle.
function Grad.Bends(g)
	local out = {}
	for _, s in ipairs(g.stops) do out[#out + 1] = s.at end
	for i, m in ipairs(g.mids or {}) do
		if abs(m - 0.5) > 1e-3 then
			local a, b = g.stops[i].at, g.stops[i + 1].at
			out[#out + 1] = a + (b - a) * m
		end
	end
	table.sort(out)
	return out
end

-- Maps any u to 0 to 1, going up to 1 and back down again.
function Grad.Fold(u)
	local v = u % 2
	return v <= 1 and v or 2 - v
end

-- Where to cut a region that shows u0 to u1, so each piece is one straight blend. Sorted, without u0 and u1. These are
-- the bends and both ends of the ramp. With the flow, a bend p is at p - phase + 2k and at 2 - p - phase + 2k.
function Grad.Breaks(g, u0, u1, phase)
	phase = phase or 0
	local points = Grad.Bends(g)
	points[#points + 1], points[#points + 2] = 0, 1
	local out, seen = {}, {}
	local lo, hi = floor((u0 + phase) / 2) - 1, floor((u1 + phase) / 2) + 1
	for _, p in ipairs(points) do
		for k = lo, hi do
			for _, x in ipairs({ p - phase + 2 * k, 2 - p - phase + 2 * k }) do
				local key = floor(x * 1e6 + 0.5)
				if x > u0 + 1e-6 and x < u1 - 1e-6 and not seen[key] then
					seen[key] = true
					out[#out + 1] = x
				end
			end
		end
	end
	table.sort(out)
	return out
end

-- Adds a stop at `at` in the color the ramp has there. Returns its index, or nil at MAX stops.
function Grad.Add(g, at)
	if #g.stops >= Grad.MAX then return nil end
	at = max(0, min(1, at))
	local h, s, l = ToHSL(Grad.Sample(g, at))
	local i = #g.stops + 1
	for k, stop in ipairs(g.stops) do
		if at < stop.at then
			i = k
			break
		end
	end
	table.insert(g.stops, i, { at = at, h = h, s = s, l = l })
	-- Between two stops it splits their midpoint in two. At either end it adds one.
	if i == 1 then table.insert(g.mids, 1, 0.5)
	elseif i > #g.mids + 1 then g.mids[#g.mids + 1] = 0.5
	else
		g.mids[i - 1] = 0.5
		table.insert(g.mids, i, 0.5)
	end
	return i
end

-- Moves stop i to `at`, past other stops if needed. Returns its new index.
function Grad.Move(g, i, at)
	local stop = g.stops[i]
	if not stop then return i end
	stop.at = max(0, min(1, at))
	while i > 1 and g.stops[i - 1].at > stop.at do
		g.stops[i], g.stops[i - 1] = g.stops[i - 1], stop
		i = i - 1
	end
	while i < #g.stops and g.stops[i + 1].at < stop.at do
		g.stops[i], g.stops[i + 1] = g.stops[i + 1], stop
		i = i + 1
	end
	return i
end

-- Returns false, and does nothing, at MIN stops.
function Grad.Remove(g, i)
	if #g.stops <= Grad.MIN or not g.stops[i] then return false end
	table.remove(g.stops, i)
	if i > #g.mids then
		table.remove(g.mids)
	else
		table.remove(g.mids, i)
		if i > 1 then g.mids[i - 1] = 0.5 end
	end
	return true
end

function Grad.Reverse(g)
	local stops, mids = {}, {}
	for i = #g.stops, 1, -1 do
		local s = g.stops[i]
		stops[#stops + 1] = { at = 1 - s.at, h = s.h, s = s.s, l = s.l }
	end
	for i = #g.mids, 1, -1 do mids[#mids + 1] = 1 - g.mids[i] end
	g.stops, g.mids = stops, mids
end

-- The one color that represents the ramp: h, s, l of its most colorful stop, the one nearest the middle on a tie. Pass
-- it through Theme.HueColor, which keeps it readable as an accent.
function Grad.Key(g)
	local best, score
	for _, s in ipairs(g.stops) do
		local value = s.s * (1 - abs(2 * s.l - 1)) - abs(s.at - 0.5) * 1e-3
		if not score or value > score then best, score = s, value end
	end
	return best.h, best.s, best.l
end

-- A string to compare ramps by. shape: true leaves out spread and flow.
function Grad.Sign(g, shape)
	if not g then return "" end
	local parts = {}
	for _, s in ipairs(g.stops) do parts[#parts + 1] = format("%.3f:%.1f:%.3f:%.3f", s.at, s.h, s.s, s.l) end
	for _, m in ipairs(g.mids) do parts[#parts + 1] = format("%.3f", m) end
	if not shape then parts[#parts + 1] = g.spread .. g.flow end
	return table.concat(parts, " ")
end

-- list: { at, hue, saturation, lightness } for each stop.
local function Ramp(spread, list)
	local stops = {}
	for i, s in ipairs(list) do stops[i] = { at = s[1], h = s[2], s = s[3], l = s[4] } end
	return Grad.Clean({ stops = stops, spread = spread })
end
Theme.GRADIENTS = {
	{ key = "rainbow", name = "Rainbow Road", desc = "Every color of the rainbow, across your whole screen.",
		ramp = Ramp("across", { { 0, 352, 0.86, 0.64 }, { 0.17, 24, 0.92, 0.62 }, { 0.33, 48, 0.92, 0.60 }, { 0.5, 138, 0.62, 0.56 },
			{ 0.67, 192, 0.78, 0.60 }, { 0.83, 228, 0.86, 0.66 }, { 1, 282, 0.70, 0.68 } }) },
	{ key = "aurora", name = "Aurora", desc = "Jade into frost into violet, like the northern lights.",
		ramp = Ramp("across", { { 0, 158, 0.66, 0.54 }, { 0.5, 192, 0.74, 0.64 }, { 1, 274, 0.62, 0.70 } }) },
	{ key = "dusk", name = "Dusk", desc = "Gold, ember and crimson fading into violet.",
		ramp = Ramp("across", { { 0, 42, 0.88, 0.60 }, { 0.35, 18, 0.86, 0.58 }, { 0.7, 348, 0.72, 0.56 }, { 1, 274, 0.56, 0.62 } }) },
	{ key = "molten", name = "Molten", desc = "Gold running into ember and red on every piece.",
		ramp = Ramp("along", { { 0, 48, 0.95, 0.62 }, { 0.5, 20, 0.90, 0.56 }, { 1, 356, 0.80, 0.50 } }) },
	{ key = "fel", name = "Felfire", desc = "Deep green flaring into venom and yellow.",
		ramp = Ramp("along", { { 0, 150, 0.70, 0.40 }, { 0.5, 94, 0.92, 0.50 }, { 1, 66, 0.92, 0.62 } }) },
	{ key = "arcane", name = "Arcane", desc = "Frost blue through amethyst into rose.",
		ramp = Ramp("along", { { 0, 196, 0.80, 0.66 }, { 0.5, 274, 0.66, 0.68 }, { 1, 330, 0.76, 0.70 } }) },
	{ key = "valentine", name = "Valentine", desc = "Red, white, black, white and pink on every piece.",
		ramp = Ramp("along", { { 0, 354, 0.80, 0.54 }, { 0.25, 0, 0, 0.96 }, { 0.5, 0, 0, 0.06 }, { 0.75, 0, 0, 0.96 }, { 1, 334, 0.78, 0.74 } }) },
	{ key = "titan", name = "Titan", desc = "Gold warming to pale light and cooling to frost.",
		ramp = Ramp("along", { { 0, 42, 0.85, 0.60 }, { 0.5, 46, 0.40, 0.84 }, { 1, 192, 0.70, 0.68 } }) },
}
local GRADIENT = {}
for _, item in ipairs(Theme.GRADIENTS) do GRADIENT[item.key] = item end

local grad          -- the ramp in use, nil for one color
local phase = 0     -- how far the flow has moved it
-- of: a tone's color function (Theme.Tone) -> its samples. along: region -> the frame it runs the ramp across, if that
-- isn't its parent (Theme.Along).
local TONE = { of = setmetatable({}, { __mode = "k" }), along = setmetatable({}, { __mode = "k" }) }

-- Regions that follow the theme

-- region -> { kind, color, alpha, r, g, b, scope }; r, g, b are the values last applied. "Worn" regions are the ones
-- colored through Theme.Paint, Tint or Ink.
local worn = setmetatable({}, { __mode = "k" })
local unframed = setmetatable({}, { __mode = "k" })   -- region -> true if it's on no frame (a font object)
-- texture -> what UI.Mipped set: { file, wrapH, wrapV, filter }. Not stored on the texture, since it can be one of the
-- game's.
local mipped = setmetatable({}, { __mode = "k" })
Theme.mipped = mipped

-- Scopes (Theme.Scope): everything under a frame is colored from another accent. A scope's `map` goes from each of the
-- theme's color tables, Theme.Accent and Theme.AccentSolid to the scope's version. Regions in a scope never get the
-- ramp. A theme change updates the scope in place.
local scopes = setmetatable({}, { __mode = "k" })   -- frame -> scope
local scoped = 0                                     -- how many scopes. At 0, ScopeOf skips the search
local SCOPE_DEPTH = 24                               -- how many parents to search
local colorTables                                    -- every table Compute writes to

local function ColorTables()
	if colorTables then return colorTables end
	colorTables = {}
	local seen = {}
	local function Add(t)
		if type(t) == "table" and not seen[t] then
			seen[t] = true
			colorTables[#colorTables + 1] = t
		end
	end
	for _, t in pairs(ui) do Add(t) end
	for _, t in pairs(skin) do Add(t) end
	for _, t in ipairs(ramp) do Add(t) end
	Add(Theme.light)
	Add(Theme.icon)
	Add(accent)
	return colorTables
end

-- Builds a scope's palette, in `into` or a new scope. Compute only writes the theme's tables, so this runs it with the
-- scope's color, copies the tables, then runs it again with the accent.
local function Palette(r, g, b, into)
	local keep1, keep2, keep3 = accent[1], accent[2], accent[3]
	Compute(r, g, b)
	into = into or { map = {} }
	into.r, into.g, into.b = r, g, b
	local map = into.map
	for _, t in ipairs(ColorTables()) do
		local own = map[t] or {}
		own[1], own[2], own[3], own[4] = t[1], t[2], t[3], t[4]
		map[t] = own
	end
	local mine = map[accent]
	if not map[Theme.Accent] then
		local function Mine() return mine[1], mine[2], mine[3] end
		map[Theme.Accent], map[Theme.AccentSolid] = Mine, Mine
	end
	Compute(keep1, keep2, keep3)
	return into
end

-- The scope of a region's nearest ancestor that has one. GetParent errors on a restricted frame, so ScopeOf wraps the
-- whole search in one pcall and returns nil then.
local function Climb(frame)
	for _ = 1, SCOPE_DEPTH do
		local parent = frame:GetParent()
		if not parent then return nil end
		local scope = scopes[parent]
		-- spare(frame) is true for a child the scope leaves in the theme's colors.
		if scope then
			if scope.spare and scope.spare(frame) then return nil end
			return scope
		end
		frame = parent
	end
end
local function ScopeOf(region)
	if scoped == 0 then return nil end
	local ok, scope = pcall(Climb, region)
	return ok and scope or nil
end

-- Theme.Inks: swaps single theme colors under a frame. Wins over a scope. by: frame -> map. count: how many maps.
local Inky = { by = setmetatable({}, { __mode = "k" }), count = 0 }
-- near: an optional cache for looking up many regions at once: parent -> the map its regions get (false: none).
function Inky.Climb(region, near)
	local by = Inky.by
	local first = region:GetParent()
	if not first then return nil end
	local known = near and near[first]
	if known ~= nil then return known or nil end
	local parent, map = first, nil
	for depth = 1, SCOPE_DEPTH do
		map = by[parent]
		if map or depth == SCOPE_DEPTH then break end
		parent = parent:GetParent()
		if not parent then break end
	end
	if near then near[first] = map or false end
	return map
end
local function InksOf(region, near)
	if Inky.count == 0 then return nil end
	-- The map can also be on the region itself.
	local own = Inky.by[region]
	if own then return own end
	local ok, map = pcall(Inky.Climb, region, near)
	return ok and map or nil
end

-- Returns r, g, b, a, and true if the alpha came from the color (so it changes with the theme).
local function Resolve(color, alpha)
	if type(color) == "function" then
		local r, g, b, a = color()
		return r, g, b, alpha or a or 1, alpha == nil and a ~= nil
	end
	return color[1], color[2], color[3], alpha or color[4] or 1, alpha == nil and color[4] ~= nil
end

local APPLY = {
	paint = function(region, r, g, b, a) region:SetColorTexture(r, g, b, a) end,
	tint = function(region, r, g, b, a) region:SetVertexColor(r, g, b, a) end,
	ink = function(region, r, g, b, a) region:SetTextColor(r, g, b, a) end,
}
-- No `paint`: a SetColorTexture color can't be read back.
local READ = { tint = "GetVertexColor", ink = "GetTextColor" }

-- How a region shows the ramp, by how it was colored:
--   ink     one color, the ramp's at the middle of the text
--   tint    one blend, from the ramp's color at its left end to the one at its right
--   paint   several blends, cut where the ramp bends. The pieces ("slices") are extra textures over the region, which
--           is transparent meanwhile. They follow its alpha and whether it's shown
-- Dark parts of the ramp are lightened so they show on the dark panels. If the region's owner sets a color directly,
-- the hooks below take it out of the ramp. Watch checks positions a few times a second, for regions that move.
local painting = false   -- true during our writes, so the hooks ignore them
local hooked = setmetatable({}, { __mode = "k" })
local sliced = setmetatable({}, { __mode = "k" })   -- region -> its slices, kept for reuse

-- False on a nameplate, for example: its regions are restricted, and measuring them is an error.
function Theme.Measurable(region)
	local restricted = region:IsAnchoringRestricted()
	return not (issecretvalue(restricted) or restricted)
end
local Measurable = Theme.Measurable

-- How often Watch checks positions:
--   tick    seconds between passes
--   looks   checks per second for a frame that moved, for `awake` seconds
--   calm    checks per second for a still frame. Every `rest`-th one measures all its regions
--   slow    seconds between checks of a frame that can't tell us when it's shown
--   turn    ms per frame spent on laying out the ramp
--   flow    how far the ramp drifts per second, per flow step
local PACE = { tick = 0.125, looks = 4, awake = 1, calm = 2, rest = 2, slow = 1, turn = 3, flow = 0.008 }

-- The regions in the ramp, grouped by their frame. A group is { frame, n, turn, regions, wake, [1..n] = worn entries },
-- with regions[i] the region of entry i. Each group is in one of these lists:
--   groups    its frame is shown. Watch only checks these
--   slow      its frame can't tell us when it's shown (the game shows it with a secret value), so it's polled
--   barred    its frame can't be touched in combat (an aura button). It waits for combat to end
--   none      its frame is hidden, and Shy.WhenSeen brings it back
-- A group on a forbidden frame is dropped. A region that can't be measured isn't grouped: it gets the key color.
-- Also:
--   due       groups to lay out next, a few ms per frame (Held.Serve), first come first served
--   tops      the shown groups by their topmost frame under UIParent, so dropping a piece only updates that piece
--   waits     groups to lay out once the piece you're dragging is dropped
--   wake      the pass until which a group counts as moving
-- An entry has `held` set while it's in a group. One without `ramped` left the ramp, and Watch removes it.
local Held = { groups = {}, made = 0, pass = 0, asked = 0, of = setmetatable({}, { __mode = "k" }),
	awake = floor(PACE.awake / PACE.tick + 0.5), slow = { n = 0, at = 0 }, barred = { n = 0 }, due = { first = 1, last = 0 },
	tops = setmetatable({}, { __mode = "k" }), waits = setmetatable({}, { __mode = "k" }), events = CreateFrame("Frame") }

-- Each group stores its list and index, so removing it doesn't need a search. It swaps places with the last.
function Held.Enlist(list, group)
	local n = list.n + 1
	list.n, list[n] = n, group
	group.list, group.at = list, n
end
function Held.Delist(group)
	local list = group.list
	if not list then return end
	local i, n = group.at, list.n
	local last = list[n]
	list[i], last.at = last, i
	list[n] = nil
	list.n = n - 1
	group.list, group.at = nil, nil
	if list == Held.round then
		local top = group.top and Held.tops[group.top]
		if top then top[group] = nil end
	end
end
Held.round = Held.groups
Held.round.n = 0

-- A frame's topmost ancestor below UIParent (can be the frame itself), or nil.
function Held.TopOf(frame)
	for _ = 1, SCOPE_DEPTH do
		local parent = frame:GetParent()
		if not parent or issecretvalue(parent) then return nil end
		if parent == UIParent then return frame end
		frame = parent
	end
end

-- Queues a shown group to have all its regions measured and colored.
function Held.Due(group)
	if group.queued or group.list ~= Held.round then return end
	group.queued = true
	local due = Held.due
	due.last = due.last + 1
	due[due.last] = group
	if Held.driver then Held.driver:Wake() end
end

-- Puts a group on the watched list and queues it.
function Held.Light(group)
	if group.list then Held.Delist(group) end
	Held.Enlist(Held.round, group)
	group.seen = false
	if not group.top and not ((group.sealed or Shy.IsScriptless(group.frame)) and C_Secrets.ShouldAurasBeSecret()) then
		local ok, top = pcall(Held.TopOf, group.frame)
		group.top = ok and top or false
	end
	if group.top then
		local set = Held.tops[group.top]
		if not set then
			set = {}
			Held.tops[group.top] = set
		end
		set[group] = true
	end
	Held.Due(group)
end

-- Some frames are shown by the game with a secret value (aura buttons: Shy.Scriptless). While auras are secret, a call
-- on such a frame or its regions is an error. So check Held.Shut(region, w) before touching a region, and
-- Held.Reach(group) before touching a group's frame. What they turn away is done later by Held.Unbar. `sealed` marks
-- regions and groups on such a frame.
Held.later = setmetatable({}, { __mode = "k" })   -- regions to color then
Held.Then = {}                                     -- functions to run then
function Held.Wait()
	Held.events:RegisterEvent("PLAYER_REGEN_ENABLED")
	Held.events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end
function Held.Shut(region, w)
	if not (w.sealed and C_Secrets.ShouldAurasBeSecret()) then return false end
	w.due = true
	Held.later[region] = true
	Held.Wait()
	return true
end
function Held.Reach(group)
	if not (group.sealed or Shy.IsScriptless(group.frame)) then return true end
	group.sealed = true
	if not C_Secrets.ShouldAurasBeSecret() then return true end
	if group.list ~= Held.barred then
		Held.Delist(group)
		Held.Enlist(Held.barred, group)
		Held.Wait()
	end
	return false
end
-- True if the region is on such a frame. Only checked when the region is first colored.
function Held.Sealed(region)
	if not Shy.AnyScriptless() then return false end
	local parent = region.GetParent and region:GetParent()
	return parent and not issecretvalue(parent) and Shy.IsScriptless(parent) or false
end

-- Drops the group of a forbidden frame. Its regions keep their current colors.
function Held.Drop(group)
	Held.Delist(group)
	if Held.of[group.frame] == group then Held.of[group.frame] = nil end
	for i = 1, group.n do group[i].held = nil end
	group.n, group.gone = 0, true
end

-- Park takes a hidden group off the watched list until its frame shows. WhenSeen returns false when no frame above it
-- can take a script. The group is polled then.
function Held.Unpark(group)
	if group.list == Held.parked then Held.Light(group) end
end
Held.parked = { n = 0 }
function Held.Park(group)
	Held.Delist(group)
	if Shy.WhenSeen(group.frame, group, Held.Unpark) then
		Held.Enlist(Held.parked, group)
	else
		Held.Enlist(Held.slow, group)
	end
end

local function Hold(region, w)
	if w.held then return end
	if not Measurable(region) then return end
	local frame = TONE.along[region] or region:GetParent()
	if not frame or issecretvalue(frame) then return end
	local group = Held.of[frame]
	if not group then
		group = { frame = frame, n = 0, turn = Held.made, regions = {}, wake = 0, sealed = w.sealed or nil }
		Held.made = Held.made + 1
		Held.of[frame] = group
		Held.Light(group)
	elseif w.sealed then
		group.sealed = true
	end
	local n = group.n + 1
	group.n = n
	group[n], group.regions[n] = w, region
	w.held, w.seen = group, nil
	group.wake = Held.pass + Held.awake
	Held.Due(group)
end

local function Unhold(w)
	local group = w.held
	if not group then return end
	w.held = nil
	local n = group.n
	for i = 1, n do
		if group[i] == w then
			group[i], group.regions[i] = group[n], group.regions[n]
			group[n], group.regions[n] = nil, nil
			group.n = n - 1
			break
		end
	end
end

-- Makes a region run the ramp across `frame` instead of its parent, so a bar's slots share one ramp. They're also
-- watched together. nil: its parent again.
function Theme.Along(region, frame)
	if TONE.along[region] == frame then return end
	TONE.along[region] = frame
	local w = worn[region]
	if w and w.held then
		Unhold(w)
		Hold(region, w)
	end
end

-- A painted region's slices from left to right, hidden ones included.
function Theme.SlicesOf(region)
	return sliced[region] or {}
end

local function Mark(r, g, b)
	return Theme.Readable(r, g, b, ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_MARK)
end

-- The ramp as a lookup table of N + 1 samples, so nothing is computed while it flows. Refresh rebuilds it when the ramp
-- or the panel color changes. r: the ramp's colors. m and l: the same, lightened to read on the panel as a mark and as
-- a label. made: goes up with every rebuild, so caches can tell they're old.
local LUT = { N = 256, made = 0, r = { {}, {}, {} }, m = { {}, {}, {} }, l = { {}, {}, {} } }
local function Sampled()
	if not grad then return end
	local p, N = ui.panel, LUT.N
	local own, mark, label = LUT.r, LUT.m, LUT.l
	for i = 0, N do
		local r, g, b = Grad.Sample(grad, i / N)
		own[1][i], own[2][i], own[3][i] = r, g, b
		mark[1][i], mark[2][i], mark[3][i] = Theme.Readable(r, g, b, p[1], p[2], p[3], Theme.LC_MARK)
		label[1][i], label[2][i], label[3][i] = Theme.Readable(r, g, b, p[1], p[2], p[3], Theme.LC_LABEL)
	end
	LUT.made = LUT.made + 1
end

-- The color at v (0 to 1) in LUT.r, LUT.m or LUT.l.
local function Lerp(v, from)
	local N = LUT.N
	v = v * N
	local i = floor(v)
	if i >= N then i = N - 1 end
	local f = v - i
	local R, G, B = from[1], from[2], from[3]
	local r, g, b = R[i], G[i], B[i]
	return r + (R[i + 1] - r) * f, g + (G[i + 1] - g) * f, b + (B[i + 1] - b) * f
end

-- The ramp's color at u, with the flow included.
local function At(u)
	local v = (u + phase) % 2
	if v > 1 then v = 2 - v end
	return Lerp(v, LUT.r)
end

-- Finer tables for the regions Watch colors, with N + 1 entries ("places") for 0 to 1. A region stores its ends as
-- places, so a flow step is only a lookup. Filled by Fine() on first use after a change.
--   s      how far the flow has moved the ramp, in places
--   m, l   for marks and labels: { R, G, B, k = keys }, each indexed by place. A key is the 24-bit color, to quickly
--          tell whether a color changed
local FINE = { N = 2048, s = 0, m = { {}, {}, {}, k = {}, from = "m" }, l = { {}, {}, {}, k = {}, from = "l" } }
-- The same tables for tones: colors made from the ramp's by a function (Theme.Tone, Auto). There can be hundreds, each
-- read at only a few places, so entries are computed on first read. This one is a tone's color at LUT sample i.
local function ToneAt(fine, i)
	local own = fine.lut
	local r = own[1][i]
	if r then return r, own[2][i], own[3][i] end
	local g, b
	if fine.color ~= nil then
		r, g, b = TONE.Under(i, fine.color)
	else
		local from = LUT.r
		r, g, b = fine.tone(from[1][i], from[2][i], from[3][i])
	end
	r = r < 0 and 0 or r > 1 and 1 or r
	g = g < 0 and 0 or g > 1 and 1 or g
	b = b < 0 and 0 or b > 1 and 1 or b
	own[1][i], own[2][i], own[3][i] = r, g, b
	return r, g, b
end
-- A tone at place j: r, g, b and the key.
function TONE.Work(fine, j)
	local N, M = FINE.N, LUT.N
	local v = j / N * M
	local i = floor(v)
	if i >= M then i = M - 1 end
	local f = v - i
	local r0, g0, b0 = ToneAt(fine, i)
	local r1, g1, b1 = ToneAt(fine, i + 1)
	local r, g, b = r0 + (r1 - r0) * f, g0 + (g1 - g0) * f, b0 + (b1 - b0) * f
	return r, g, b, floor(r * 255 + 0.5) * 65536 + floor(g * 255 + 0.5) * 256 + floor(b * 255 + 0.5)
end
-- With a flowing ramp, the result is stored: ToneFine already made the tables full size.
function TONE.Fill(fine, j)
	local r, g, b, k = TONE.Work(fine, j)
	rawset(fine[1], j, r)
	rawset(fine[2], j, g)
	rawset(fine[3], j, b)
	rawset(fine.k, j, k)
end
-- With a still ramp, only the last two places are kept (a region's two ends). Storing them all would grow the tables
-- every time a piece moves. Returns the place's index in `fine.near`; r, g, b and the key follow it.
function TONE.Near(fine, j)
	local near = fine.near
	if near[1] == j then return 1 end
	if near[6] == j then return 6 end
	local at = near.last == 1 and 6 or 1
	near.last = at
	near[at], near[at + 1], near[at + 2], near[at + 3], near[at + 4] = j, TONE.Work(fine, j)
	return at
end
-- One metatable for every tone's tables. Each table has its `tone` and `channel` (1 to 3 for r, g, b; 4 for the key).
TONE.FILLED = { __index = function(t, j)
	if type(j) ~= "number" then return nil end
	local fine = t.tone
	if not fine.sized then return fine.near[TONE.Near(fine, j) + t.channel] end
	TONE.Fill(fine, j)
	return rawget(t, j)
end }
-- Empties a tone's tables if the ramp changed since they were filled.
local function ToneFine(fine)
	if fine.of == LUT.made then return fine end
	local fresh = fine.of == nil
	fine.of = LUT.made
	local lut = fine.lut
	if not lut then
		lut = { {}, {}, {} }
		fine.lut = lut
	end
	for c = 1, 3 do wipe(lut[c]) end
	if fresh or getmetatable(fine.k) ~= TONE.FILLED then
		fine[1], fine[2], fine[3] = setmetatable({}, TONE.FILLED), setmetatable({}, TONE.FILLED), setmetatable({}, TONE.FILLED)
		fine.k = setmetatable({}, TONE.FILLED)
		fine.sized = nil
	else
		wipe(fine[1])
		wipe(fine[2])
		wipe(fine[3])
		wipe(fine.k)
	end
	-- A flowing ramp reads every place sooner or later. Fill the tables once and wipe them: wipe keeps the memory, so
	-- they never have to grow while it flows.
	if grad and grad.flow > 0 and not fine.sized then
		fine.sized = true
		local N = FINE.N
		for c = 1, 4 do
			local t = c < 4 and fine[c] or fine.k
			for j = 1, N do rawset(t, j, false) end
			wipe(t)
		end
	end
	fine[1].tone, fine[2].tone, fine[3].tone, fine.k.tone = fine, fine, fine, fine
	fine[1].channel, fine[2].channel, fine[3].channel, fine.k.channel = 1, 2, 3, 4
	local near = fine.near or { last = 6 }
	fine.near = near
	near[1], near[6] = nil, nil
	return fine
end

local function Fine(fine)
	if fine.tone or fine.color ~= nil then return ToneFine(fine) end
	if fine.of == LUT.made then return fine end
	fine.of = LUT.made
	local N, from = FINE.N, LUT[fine.from]
	local R, G, B, K = fine[1], fine[2], fine[3], fine.k
	for j = 0, N do
		local r, g, b = Lerp(j / N, from)
		R[j], G[j], B[j] = r, g, b
		K[j] = floor(r * 255 + 0.5) * 65536 + floor(g * 255 + 0.5) * 256 + floor(b * 255 + 0.5)
	end
	return fine
end
-- The place of u, without the flow.
local function Place(u)
	return floor(u * FINE.N + 0.5)
end

-- Makes a color derived from the accent that also follows a ramp.
--   plain            a function returning r, g, b without a ramp, or a { r, g, b } table that its owner keeps up to date
--   ramped(r, g, b)  -> r, g, b made from the ramp's color at one place
-- Returns `plain`, to pass to Paint or Tint. Create each tone once: every one has a cache.
function Theme.Tone(plain, ramped)
	TONE.of[plain] = { from = "r", tone = ramped }
	return plain
end
-- Whether Theme.Tint would draw this color as a ramp now. Only true for Theme.Accent and tones, not for a palette table
-- or another function, which Tint has to test first.
function Theme.Ramps(color)
	return grad ~= nil and (color == Theme.Accent or TONE.of[color] ~= nil)
end

-- Auto makes every other color that comes from the accent follow the ramp too: palette tables (ui.fill) and color
-- functions. For each LUT sample it builds the palette that color would give as the accent. A color function reads the
-- theme's tables, so those get the sample's values while it runs, then the old values back. Text keeps the theme's colors,
-- because it has to be readable. Everything is rebuilt when LUT.made changes.
--   lean    a color counts as made from the accent if it changes by at least this share of the accent's change
--   far     test accents. The one further from yours is used to find that out
--   at      LUT sample -> its palette
--   fines   color -> its tables for the ramp (see Fine), and what Auto found:
--             plain     true: it isn't made from the accent
--             tested    the LUT.made of that test
--             r, g, b   a color function's result then. A function can also read something else, such as a panel's look,
--                       which changes a few frames after the ramp. With another result it's tested and sampled again.
local AUTO = { lean = 0.17, of = -1, at = {}, fines = setmetatable({}, { __mode = "k" }), base = {}, keys = {}, n = 0,
	far = { { 0.90, 0.25, 0.20 }, { 0.20, 0.40, 0.90 } } }
-- Copies the theme's palette, to restore it after: keys[n] is a color table, base[n] its values.
local function Snapshot()
	local base, keys, n = AUTO.base, AUTO.keys, 0
	for _, t in ipairs(ColorTables()) do
		n = n + 1
		keys[n] = t
		local own = base[n] or {}
		own[1], own[2], own[3], own[4] = t[1], t[2], t[3], t[4]
		base[n] = own
	end
	AUTO.n = n
end
-- Builds the palette for an accent and restores the theme's. It only keeps the tables that differ: t (the theme's
-- table), v (the values here), w (the theme's values), and of[table] = values. p: an old palette to reuse.
local function Made(r, g, b, p)
	Compute(r, g, b)
	local keys, base = AUTO.keys, AUTO.base
	p = p or { t = {}, v = {}, w = {}, of = {}, n = 0 }
	local T, V, W, of = p.t, p.v, p.w, p.of
	wipe(of)
	local n = 0
	for i = 1, AUTO.n do
		local t, was = keys[i], base[i]
		local r1, g1, b1, a1 = t[1], t[2], t[3], t[4]
		if r1 ~= was[1] or g1 ~= was[2] or b1 ~= was[3] or a1 ~= was[4] then
			n = n + 1
			local own = V[n]
			if own then
				own[1], own[2], own[3], own[4] = r1, g1, b1, a1
			else
				own = { r1, g1, b1, a1 }
				V[n] = own
			end
			T[n], W[n], of[t] = t, was, own
			t[1], t[2], t[3], t[4] = was[1], was[2], was[3], was[4]
		end
	end
	for i = n + 1, p.n do T[i], W[i] = nil, nil end
	p.n = n
	return p
end
local function Fresh()
	if AUTO.of == LUT.made then return end
	AUTO.of = LUT.made
	Snapshot()
	local r, g, b = accent[1], accent[2], accent[3]
	local far, span = nil, -1
	for _, c in ipairs(AUTO.far) do
		local d = max(abs(c[1] - r), abs(c[2] - g), abs(c[3] - b))
		if d > span then far, span = c, d end
	end
	AUTO.probe, AUTO.span = Made(far[1], far[2], far[3], AUTO.probe), span
end
-- Runs a color function with palette p in place. Returns r, g, b, or nil on an error.
local function Asked(p, color)
	local T, V, n = p.t, p.v, p.n
	for i = 1, n do
		local t, v = T[i], V[i]
		t[1], t[2], t[3], t[4] = v[1], v[2], v[3], v[4]
	end
	local ok, r, g, b = pcall(color)
	local W = p.w
	for i = 1, n do
		local t, v = T[i], W[i]
		t[1], t[2], t[3], t[4] = v[1], v[2], v[3], v[4]
	end
	if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
end
-- A color as it would be if LUT sample i were the accent.
function TONE.Under(i, color)
	local p = AUTO.at[i]
	if not p or p.made ~= LUT.made then
		Fresh()
		local from = LUT.r
		p = Made(from[1][i], from[2][i], from[3][i], p)
		p.made = LUT.made
		AUTO.at[i] = p
	end
	if type(color) == "table" then
		local own = p.of[color] or color
		return own[1], own[2], own[3]
	end
	local r, g, b = Asked(p, color)
	if r then return r, g, b end
	r, g, b = color()
	return r, g, b
end
-- Returns a color's ramp tables, or nil if it isn't made from the accent. To find out, it compares the color under the
-- test accent with the color now.
local function Auto(color)
	local kind = type(color)
	if kind ~= "table" and kind ~= "function" then return nil end
	if color == Theme.AccentSolid then return nil end
	Fresh()
	local fine = AUTO.fines[color]
	local r2, g2, b2
	if kind == "function" then
		local ok
		ok, r2, g2, b2 = pcall(color)
		if not (ok and type(r2) == "number" and type(g2) == "number" and type(b2) == "number") then r2, g2, b2 = nil, nil, nil end
	end
	if fine and (kind == "table" or (fine.r == r2 and fine.g == g2 and fine.b == b2)) then
		if not fine.plain then return fine end
		-- A color that didn't follow the old accent may follow the new one.
		if fine.tested == LUT.made then return nil end
	end
	local r1, g1, b1
	if kind == "table" then
		local own = AUTO.probe.of[color]
		if own then r1, g1, b1, r2, g2, b2 = own[1], own[2], own[3], color[1], color[2], color[3] end
	else
		r1, g1, b1 = Asked(AUTO.probe, color)
	end
	if not fine then
		fine = {}
		AUTO.fines[color] = fine
	end
	if kind == "function" then
		fine.r, fine.g, fine.b = r2, g2, b2
		-- Its samples are of the old result. -1 matches no LUT.made, so Fine empties the tables.
		if fine.of then fine.of = -1 end
	end
	local lean = AUTO.lean * AUTO.span
	fine.tested = LUT.made
	fine.plain = not (r1 and r2) or (abs(r1 - r2) < lean and abs(g1 - g2) < lean and abs(b1 - b2) < lean)
	if fine.plain then return nil end
	-- Set only here: Lua 5.1 never frees a weak key that its value refers to, and most colors are plain.
	fine.color = color
	return fine
end

-- Cuts does the same as Grad.Breaks without creating tables. The ramp repeats every 2 units (there and back), so its
-- bends in that range are found once per ramp, sorted.
--   turns[1..n]    where the bends are, 0 to 2
--   turns.at       the place of each
--   turns.first    [b] = the first bend at or past b / 16, to start the search from
local turns = { n = 0, at = {}, first = {} }
local function Turns()
	turns.of = grad
	local n = 0
	local bends = Grad.Bends(grad)
	bends[#bends + 1], bends[#bends + 2] = 0, 1
	for _, p in ipairs(bends) do
		for side = 1, 2 do
			local v = (side == 1 and p or 2 - p) % 2
			if v > 2 - 1e-6 then v = 0 end
			local at, twice = n + 1, false
			for j = 1, n do
				if abs(turns[j] - v) < 1e-6 then twice = true break end
				if turns[j] > v then at = j break end
			end
			if not twice then
				for j = n, at, -1 do turns[j + 1] = turns[j] end
				turns[at] = v
				n = n + 1
			end
		end
	end
	turns.n = n
	for j = 1, n do
		local v = turns[j]
		turns.at[j] = Place(v <= 1 and v or 2 - v)
	end
	local j = 1
	for b = 0, 31 do
		while j <= n and turns[j] < b / 16 do j = j + 1 end
		turns.first[b] = j
	end
end

-- Writes where to cut a region showing u0 to u1 into `cuts`, and the ramp's place at each cut into `cutAt`. Returns how
-- many.
local cuts, cutAt = {}, {}
local function Cuts(u0, u1)
	if turns.of ~= grad then Turns() end
	local lo, hi = u0 + phase + 1e-6, u1 + phase - 1e-6
	if not (hi > lo) or hi - lo == math.huge then return 0 end
	local list, count, n = turns, turns.n, 0
	local base = floor(lo / 2) * 2
	local j = turns.first[floor((lo - base) * 16)] or 1
	while true do
		while j <= count do
			local x = base + list[j]
			if x >= hi then return n end
			if x > lo then
				n = n + 1
				cuts[n], cutAt[n] = x - phase, turns.at[j]
			end
			j = j + 1
		end
		base, j = base + 2, 1
	end
end

-- Blends a texture from the color at place j0 to the one at j1. Shy.Gradient avoids creating Color objects.
local function Blend(t, fine, j0, j1, a)
	local R, G, B = fine[1], fine[2], fine[3]
	Shy.Gradient(t, "HORIZONTAL", R[j0], G[j0], B[j0], a, R[j1], G[j1], B[j1], a)
end

-- A frame's left and right, or false, false if it has none or they're secret. GroupEnds caches them for one pass.
local function Ends(frame)
	if issecretvalue(frame) or not frame then return false, false end
	local fl, fr = frame:GetLeft(), frame:GetRight()
	if issecretvalue(fl) or issecretvalue(fr) or not (fl and fr) or fr <= fl then return false, false end
	return fl, fr
end
local function GroupEnds(group)
	if group.asked ~= Held.asked then
		group.asked = Held.asked
		group.fl, group.fr = Ends(group.frame)
	end
	return group.fl, group.fr
end

-- Returns a region's two ends on the ramp (0 to 1 across the screen, or its frame for "along"), then its left and
-- right, and for "along" its scale over that frame's. nil if it isn't laid out yet, is restricted, or its position is
-- secret.
local function Span(region)
	if not Measurable(region) then return nil end
	local left, right = region:GetLeft(), region:GetRight()
	if issecretvalue(left) or issecretvalue(right) or not (left and right) or right <= left then return nil end
	if grad.spread == "along" then
		local frame = TONE.along[region] or region:GetParent()
		local fl, fr = Ends(frame)
		if not fl then return nil end
		-- Each position is in the region's or frame's scale.
		local k, per = region:GetEffectiveScale(), frame:GetEffectiveScale()
		if issecretvalue(k) or issecretvalue(per) or not (k and per and per > 0) then return nil end
		k = k / per
		return (left * k - fl) / (fr - fl), (right * k - fl) / (fr - fl), left, right, k
	end
	local scale, screen = region:GetEffectiveScale(), Theme.ScreenWide()
	if issecretvalue(scale) or not (scale and screen and screen > 0) then return nil end
	return left * scale / screen, right * scale / screen, left, right
end

-- UIParent's width in screen units, cached for the frame.
local screenWide, screenAt = 0, -1
function Theme.ScreenWide()
	local now = GetTime()
	if now ~= screenAt then
		screenAt = now
		screenWide = UIParent:GetWidth() * UIParent:GetEffectiveScale()
	end
	return screenWide
end

local function Slices(region, n)
	local list = sliced[region]
	if not list then
		list = {}
		sliced[region] = list
	end
	if #list < n then
		local frame = region:GetParent()
		local layer, sublevel = region:GetDrawLayer()
		-- Copy the region's snapping: a thin edge that doesn't snap can vanish if its slices do.
		local loose = not region:IsSnappingToPixelGrid()
		for i = #list + 1, n do
			local t = frame:CreateTexture(nil, layer, nil, sublevel)
			t:SetColorTexture(1, 1, 1, 1)
			if loose then
				t:SetSnapToPixelGrid(false)
				t:SetTexelSnappingBias(0)
			end
			list[i] = t
		end
	end
	return list
end

-- Copies the region's shown state and alpha to its slices. Slices after w.used are hidden.
local function Mirror(region, w)
	local list = sliced[region]
	if not list then return end
	local shown, alpha = region:IsShown(), region:GetAlpha()
	-- `shown and` below would be an error on a secret, so treat it as shown.
	if issecretvalue(shown) then shown = true end
	local secret, used = issecretvalue(alpha), w.used or 0
	for i = 1, #list do
		local t = list[i]
		local on = (shown and i <= used) or false
		if t.shyOn ~= on then
			t.shyOn = on
			t:SetShown(on)
		end
		if secret then
			t.shyAlpha = nil
			t:SetAlpha(alpha)
		elseif t.shyAlpha ~= alpha then
			t.shyAlpha = alpha
			t:SetAlpha(alpha)
		end
	end
end

-- A tint that leaves the ramp needs its texture set again to clear SetGradient, or the gradient and the new tint show
-- together for a frame. So remember the file in w.tex: { file, wrapH, wrapV, filter }. GetTexture only returns the
-- file. For the rest it uses what UI.Mipped stored. Regions with the same file share one table: don't change it.
local texOf = setmetatable({}, { __mode = "v" })
local function RememberTex(region, w)
	if w.tex or w.kind ~= "tint" or not region.GetTexture then return end
	local mip = mipped[region]
	if mip then
		w.tex = mip
	else
		local path = region:GetTexture()
		if not path or issecretvalue(path) then return end
		local tex = texOf[path]
		if not tex then
			tex = { path }
			texOf[path] = tex
		end
		w.tex = tex
	end
	if region.GetHorizTile then w.tiled, w.tileH, w.tileV = true, region:GetHorizTile(), region:GetVertTile() end
end

-- Sets a tint's texture again as it leaves the ramp. Atlas art needs SetAtlas too, since its file is the whole sheet.
local function Unramp(region, w)
	-- SetColorTexture leaves a blend on, and the next color would be multiplied by it.
	if w.kind == "paint" then return region:SetVertexColor(1, 1, 1, 1) end
	if w.kind ~= "tint" then return end
	-- The owner may have changed the texture since, so read it again.
	local was = w.tex
	w.tex = nil
	RememberTex(region, w)
	local tex = w.tex or was
	w.tex = tex
	if not tex then return end
	local atlas = region.GetAtlas and region:GetAtlas()
	if issecretvalue(atlas) then return end
	if atlas and atlas ~= "" then
		region:SetTexture(tex[1], tex[2], tex[3], tex[4])
		region:SetAtlas(atlas)
		return
	end
	region:SetTexture(tex[1], tex[2], tex[3], tex[4])
	if w.tiled and region.SetHorizTile then
		region:SetHorizTile(w.tileH)
		region:SetVertTile(w.tileV)
	end
end

-- Hooks on every region that has been in the ramp (hooksecurefunc can't be undone, so each checks `worn` first).
local Hooks = {}
-- The owner set a color directly, so stop coloring this region. flat: it was SetColorTexture, which leaves the old
-- gradient on, so clear that.
function Hooks.Taken(region, flat)
	if painting then return end
	local w = worn[region]
	if not (w and w.ramped) then return end
	worn[region] = nil
	w.ramped, w.used, w.u0, w.u1 = nil, 0, nil, nil
	region.shyK0, region.shyK1 = nil, nil
	Mirror(region, w)
	if flat then
		painting = true
		region:SetVertexColor(1, 1, 1, 1)
		painting = false
	end
end
function Hooks.Colored(region) Hooks.Taken(region, false) end
function Hooks.Painted(region) Hooks.Taken(region, true) end
-- Shown or hidden. A region that appears is measured again, in case it moved while hidden.
function Hooks.Follow(region)
	local w = worn[region]
	if not w then return end
	local shown = region:IsShown()
	if issecretvalue(shown) then
		w.seen = nil
	elseif shown ~= w.seen then
		w.seen = shown
		local group = w.held
		if shown and group then Held.Due(group) end
	end
	Mirror(region, w)
end
-- Moved or resized. Watch measures it soon, not this hook: a bar's fill resizes every frame.
function Hooks.Placed(region)
	local w = worn[region]
	local group = w and w.held
	if group then group.wake = Held.pass + Held.awake end
end
-- SetAlpha. On a texture, that's the same value as the tint's alpha, so a tint's blend has to be set again with it.
function Hooks.Faded(region, a)
	local w = worn[region]
	if not w then return end
	if not painting and w.ramped and w.kind == "tint" and not issecretvalue(a) and type(a) == "number" and a ~= (w.ra or 1) then
		w.alpha, w.ra, w.ak = a, a, floor(a * 255 + 0.5) * 16777216
		if w.u0 then
			painting = true
			w.flow(region, w)
			painting = false
		end
	end
	Mirror(region, w)
end
-- SetParent.
function Hooks.Moved(region)
	local w = worn[region]
	if not w then return end
	Unhold(w)
	w.sealed = Held.Sealed(region)
	if w.ramped then Hold(region, w) end
end
Hooks.BY = { SetVertexColor = Hooks.Colored, SetTextColor = Hooks.Colored, SetGradient = Hooks.Colored,
	SetColorTexture = Hooks.Painted, Show = Hooks.Follow, Hide = Hooks.Follow, SetShown = Hooks.Follow,
	SetPoint = Hooks.Placed, SetAllPoints = Hooks.Placed, ClearAllPoints = Hooks.Placed, SetSize = Hooks.Placed,
	SetWidth = Hooks.Placed, SetHeight = Hooks.Placed, SetAlpha = Hooks.Faded, SetParent = Hooks.Moved }

local function Hook(region)
	if hooked[region] then return end
	hooked[region] = true
	for method, fn in pairs(Hooks.BY) do
		if region[method] then hooksecurefunc(region, method, fn) end
	end
end

-- Color a region from its last known position. These run on every flow step, so they don't measure anything or create
-- tables. w.flow is the function a region uses. w.i0, w.i1 and w.im are the places of its ends and middle.
-- shyK0 and shyK1, on the region or a slice, are the keys of the colors it has now, plus the alpha (w.ak). Nothing is
-- set while they're the same.
local Flow = {}

function Flow.ink(region, w)
	local fine, N = w.fine, FINE.N
	local j = (w.im + FINE.s) % (N + N)
	if j > N then j = N + N - j end
	local k = fine.k[j]
	if region.shyK0 ~= k then
		region.shyK0 = k
		painting = true
		region:SetTextColor(fine[1][j], fine[2][j], fine[3][j])
		painting = false
	end
end

function Flow.blend(region, w)
	local fine, N, s = w.fine, FINE.N, FINE.s
	local N2 = N + N
	local j0 = (w.i0 + s) % N2
	if j0 > N then j0 = N2 - j0 end
	local j1 = (w.i1 + s) % N2
	if j1 > N then j1 = N2 - j1 end
	local K, ak = fine.k, w.ak
	local k0, k1 = K[j0] + ak, K[j1] + ak
	if region.shyK0 ~= k0 or region.shyK1 ~= k1 then
		region.shyK0, region.shyK1 = k0, k1
		painting = true
		Blend(region, fine, j0, j1, w.ra or 1)
		painting = false
	end
end

-- For art with an animated alpha (region.shyFlat): one color, since a gradient would show as white.
function Flow.flat(region, w)
	local fine, N = w.fine, FINE.N
	local j = (w.im + FINE.s) % (N + N)
	if j > N then j = N + N - j end
	local k = fine.k[j] + w.ak
	if region.shyK0 ~= k or region.shyK1 ~= false then
		region.shyK0, region.shyK1 = k, false
		painting = true
		region:SetVertexColor(fine[1][j], fine[2][j], fine[3][j], w.ra or 1)
		painting = false
	end
end

-- For painted regions: one blend, or slices if the ramp bends inside the region.
function Flow.stripe(region, w)
	local n = Cuts(w.u0, w.u1)
	if n == 0 then
		if w.used ~= 0 or w.cut ~= false then
			-- It had slices, or this is the first time.
			w.used, w.cut = 0, false
			region.shyK0, region.shyK1 = nil, nil
			painting = true
			region:SetColorTexture(1, 1, 1, 1)
			painting = false
			Mirror(region, w)
		end
		if w.flat then return Flow.flat(region, w) end
		return Flow.blend(region, w)
	end
	local fine, N, s = w.fine, FINE.N, FINE.s
	local N2 = N + N
	local K, a, ak = fine.k, w.ra or 1, w.ak
	painting = true
	-- The region goes transparent. Each slice starts where the last one ends.
	if w.cut ~= true then
		w.cut = true
		region.shyK0, region.shyK1 = nil, nil
		region:SetColorTexture(1, 1, 1, 0)
	end
	local list = Slices(region, n + 1)
	local u0, u1 = w.u0, w.u1
	local wide = w.right - w.left
	local x0 = 0
	local j0 = (w.i0 + s) % N2
	if j0 > N then j0 = N2 - j0 end
	for i = 1, n + 1 do
		local t = list[i]
		-- Only move an end that's off by more than 0.05 units. shyX1 is true when it's anchored to the region's right.
		if not t.shyX0 or abs(t.shyX0 - x0) > 0.05 then
			t.shyX0 = x0
			t:SetPoint("TOPLEFT", region, "TOPLEFT", x0, 0)
		end
		local x1, j1
		if i > n then
			x1 = wide
			j1 = (w.i1 + s) % N2
			if j1 > N then j1 = N2 - j1 end
			if t.shyX1 ~= true then
				t.shyX1 = true
				t:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
			end
		else
			x1, j1 = (cuts[i] - u0) / (u1 - u0) * wide, cutAt[i]
			if not t.shyX1 or t.shyX1 == true or abs(t.shyX1 - x1) > 0.05 then
				t.shyX1 = x1
				t:SetPoint("BOTTOMRIGHT", region, "BOTTOMLEFT", x1, 0)
			end
		end
		local k0, k1 = K[j0] + ak, K[j1] + ak
		if t.shyK0 ~= k0 or t.shyK1 ~= k1 then
			t.shyK0, t.shyK1 = k0, k1
			Blend(t, fine, j0, j1, a)
		end
		x0, j0 = x1, j1
	end
	w.used = n + 1
	painting = false
	-- Every time, because an animation can change the region's alpha without running a hook.
	Mirror(region, w)
end

-- Colors a region at a new position (w.u0 and the rest are set): picks its Flow function and tables.
local function Color(region, w)
	local kind = w.kind
	if kind == "ink" then
		w.fine = Fine(w.tone or FINE.l)
		w.flow = Flow.ink
	else
		w.fine = Fine(w.tone or FINE.m)
		if kind == "paint" then
			w.flow = Flow.stripe
		else
			if w.used ~= 0 or w.cut ~= false then
				-- The first time. The alpha of the last tint is reset, so only the blend's alpha counts.
				w.used, w.cut = 0, false
				region.shyK0, region.shyK1 = nil, nil
				painting = true
				region:SetVertexColor(1, 1, 1, 1)
				painting = false
			end
			w.flow = w.flat and Flow.flat or Flow.blend
		end
	end
	w.flow(region, w)
	Mirror(region, w)
end

-- a: the region's alpha now, if known. It replaces the one it was tinted with, since the hooks that follow SetAlpha only
-- run on regions that have been in the ramp.
local function LayRamp(region, w, a)
	Hook(region)
	RememberTex(region, w)
	local u0, u1, left, right, k = Span(region)
	w.ramped, w.left, w.right, w.k = true, left, right, k
	local _, _, _, ra, own = Resolve(w.color, w.alpha)
	if not own and type(a) == "number" and not issecretvalue(a) then
		-- Stored even for a tint without an alpha, if its owner has faded it. The next LayRamp doesn't get `a`.
		if w.alpha ~= nil or a ~= ra then w.alpha = a end
		ra = a
	end
	w.ra = ra
	Hold(region, w)
	-- The limit is for frames parked far off screen: such a number is too large for the lookups.
	if u0 and abs(u0) < 1e6 and abs(u1) < 1e6 then
		-- Its frame may still be moving into place, so check it often for a while.
		if w.held then w.held.wake = Held.pass + Held.awake end
		w.u0, w.u1 = u0, u1
		w.i0, w.i1, w.im = Place(u0), Place(u1), Place((u0 + u1) / 2)
		w.ak, w.flat = floor(w.ra * 255 + 0.5) * 16777216, region.shyFlat
		return Color(region, w)
	end
	-- No position yet: one color until Watch finds it.
	w.u0, w.u1, w.used, w.cut = nil, nil, 0, nil
	region.shyK0, region.shyK1 = nil, nil
	painting = true
	if w.kind ~= "ink" then region:SetVertexColor(1, 1, 1, 1) end
	if w.tone then
		local r, g, b = Resolve(w.color)
		APPLY[w.kind](region, r, g, b, ra)
	else
		APPLY[w.kind](region, accent[1], accent[2], accent[3], ra)
	end
	painting = false
	Mirror(region, w)
end

local function Near(a, b)
	return type(a) == "number" and not issecretvalue(a) and abs(a - b) < 0.006
end
-- Stricter than Near, so a change too small to see is still applied.
local function Same(a, b)
	return type(a) == "number" and not issecretvalue(a) and abs(a - b) < 1e-5
end

-- Colors a region, in the ramp if there is one and its color comes from the accent.
--   a            its alpha now, kept if the color has none
--   r0, g0, b0   its color now, if known. Nothing is set when it already matches
local function Lay(region, w, a, r0, g0, b0)
	w.due = nil
	local scope = w.scope
	local mine = w.inks and w.inks[w.color]
	if grad and not scope and not mine then
		local tone = w.own
		if not (tone or w.accent) and w.kind ~= "ink" then tone = Auto(w.color) end
		w.tone = tone
		if w.accent or tone then return LayRamp(region, w, a) end
	end
	local r, g, b, na, own = Resolve(mine or (scope and scope.map[w.color]) or w.color, w.alpha)
	w.ownA = own and na or nil   -- the alpha that came from the color, for Repaint to compare
	if not own and type(a) == "number" and not issecretvalue(a) then na = a end
	w.r, w.g, w.b = r, g, b
	if r0 and not w.ramped and Same(r0, r) and Same(g0, g) and Same(b0, b) and Same(a, na) then return end
	painting = true
	if w.ramped then
		w.ramped, w.used, w.u0, w.u1, w.cut = nil, 0, nil, nil, nil
		region.shyK0, region.shyK1 = nil, nil
		Mirror(region, w)
		Unramp(region, w)
	end
	APPLY[w.kind](region, r, g, b, na)
	painting = false
end

-- Arguments after region: color, alpha, or r, g, b, a.
local function Wear(kind, region, color, g, b, a)
	local alpha = g
	local w = worn[region]
	if not w then
		w = { due = false, sealed = Held.Sealed(region) }
		worn[region] = w
	end
	-- Plain numbers go in one table per region, reused each time.
	if type(color) == "number" then
		local own = w.numbers or {}
		w.numbers = own
		own[1], own[2], own[3], own[4] = color, g, b, a
		color, alpha = own, nil
	end
	w.kind, w.color, w.alpha, w.accent, w.own = kind, color, alpha, color == Theme.Accent, TONE.of[color]
	if w.sealed and Held.Shut(region, w) then return end
	w.scope = ScopeOf(region)
	w.inks = InksOf(region)
	Lay(region, w)
end

-- Theme.Inks(frame, map, alone): under the frame, colors that are a key in `map` (one of the theme's color tables, or
-- Theme.Accent) are replaced by the map's value, now and for regions colored later. nil undoes it. Replaced colors
-- don't get the ramp. alone: `frame` is a single region, and only it changes.
function Inky.Lay(region, w, near)
	if w.sealed and Held.Shut(region, w) then return end
	local inks = InksOf(region, near)
	if inks == w.inks then return end
	local changed = (inks and inks[w.color]) ~= (w.inks and w.inks[w.color])
	w.inks = inks
	if not changed then return end
	-- Keep its alpha (see Theme.Scope).
	local reader, a = not w.ramped and READ[w.kind], nil
	if reader then
		local ok, _, _, _, now = pcall(region[reader], region)
		if ok then a = now end
	end
	Lay(region, w, a)
end
function Theme.Inks(frame, map, alone)
	local by = Inky.by
	if by[frame] == map then return end
	if map and not by[frame] then Inky.count = Inky.count + 1 end
	if not map then Inky.count = Inky.count - 1 end
	by[frame] = map
	if alone then
		local w = worn[frame]
		if w then Inky.Lay(frame, w) end
		return
	end
	Inky.All()
end
-- Checks every colored region against the maps.
function Inky.All()
	if Inky.held then
		Inky.owed = true
		return
	end
	local near = {}
	for region, w in pairs(worn) do Inky.Lay(region, w, near) end
end
-- Theme.InksOnce(fn): fn makes many Theme.Inks calls. They check every colored region once at the end, not each time.
function Theme.InksOnce(fn)
	Inky.held, Inky.owed = true, false
	local ok, err = pcall(fn)
	Inky.held = false
	if Inky.owed then Inky.All() end
	if not ok then error(err, 0) end
end

-- Colors every region under the frame as if r, g, b were the accent, now and for regions colored later. nil undoes it.
-- Text colored with |c codes, and numbers you copied from a palette table, don't change.
-- spare(child): return true for a direct child (frame or region) that keeps the theme's colors, with all under it.
-- Cheap to call again with the same color, but pass the same `spare` function then.
function Theme.Scope(frame, r, g, b, spare)
	if r then
		local scope = scopes[frame]
		if scope and scope.r == r and scope.g == g and scope.b == b and scope.spare == spare then return end
		if not scope then scoped = scoped + 1 end
		-- Always a new table, so the loop below sees that its regions' scope changed.
		scopes[frame] = Palette(r, g, b)
		scopes[frame].spare = spare
	elseif scopes[frame] then
		scopes[frame] = nil
		scoped = scoped - 1
	else
		return
	end
	for region, w in pairs(worn) do
		local scope = not (w.sealed and Held.Shut(region, w)) and ScopeOf(region)
		if scope ~= false and scope ~= w.scope then
			w.scope = scope
			-- Keep its alpha. A texture's tint and alpha are one value, so a faded-out highlight would come back.
			local reader, a = not w.ramped and READ[w.kind], nil
			if reader then
				local ok, _, _, _, now = pcall(region[reader], region)
				if ok then a = now end
			end
			Lay(region, w, a)
		end
	end
end

function Theme.Scoped(frame)
	local scope = scopes[frame]
	if scope then return scope.r, scope.g, scope.b end
end

function Theme.Paint(texture, ...) Wear("paint", texture, ...) end
function Theme.Tint(texture, ...) Wear("tint", texture, ...) end
function Theme.Ink(fontString, ...) Wear("ink", fontString, ...) end

-- Colors a region again, for a color function whose result changed. from, to (optional): if its color is `from`, it's
-- replaced by `to` (UI.SetAccent swaps accent functions this way). Does nothing for a region the theme didn't color.
function Theme.Rewear(region, from, to)
	local w = worn[region]
	if not w then return end
	if from ~= nil and w.color == from then w.color, w.accent, w.own = to, to == Theme.Accent, TONE.of[to] end
	if w.sealed and Held.Shut(region, w) then return end
	Lay(region, w)
end

-- Updates one region after a theme change.
local function Again(region, w)
	local reader = not w.ramped and READ[w.kind]
	local ok, r, g, b, a = true, nil, nil, nil, nil
	-- Its owner set another color, or it can't be read (nameplate, secret color): stop coloring it. In the ramp, the
	-- hooks do this instead.
	if reader then ok, r, g, b, a = pcall(region[reader], region) end
	if reader and not (ok and Near(r, w.r) and Near(g, w.g) and Near(b, w.b)) then
		worn[region] = nil
	else
		Lay(region, w, a, r, g, b)
	end
end

-- On a theme change, regions on hidden frames wait until their frame shows (Shy.WhenSeen).
local waiting = setmetatable({}, { __mode = "k" })   -- frame -> { n = how many, region, ... }
local function Caught(frame)
	local list = waiting[frame]
	if not list then return end
	local n = list.n
	list.n = 0
	for i = 1, n do
		local region = list[i]
		local w = worn[region]
		if w and w.due then Again(region, w) end
	end
end
-- Theme.Sleep(region): skip it on theme changes until Theme.Wake, for the hidden parts of a look not in use.
local asleep = setmetatable({}, { __mode = "k" })
local inSight = {}   -- frame -> visible, cached for one Repaint. 0: the frame can't be read
local function RepaintOne(region, w)
	local frame = not asleep[region] and not (w.sealed and Held.Shut(region, w))
	if frame then
		-- A font object has no frame and can be used anywhere, so it's never put off.
		local none = w.kind == "ink" and unframed[region]
		if none == nil then
			none = not region.GetParent
			unframed[region] = none
		end
		if none then frame = nil else frame = region:GetParent() end
	end
	if issecretvalue(frame) then frame = nil end
	local shown = frame and inSight[frame]
	if frame and shown == nil then
		-- An error means a forbidden frame. Its regions keep their colors.
		local ok, visible = pcall(frame.IsVisible, frame)
		if not ok then
			shown = 0
		elseif issecretvalue(visible) then
			shown = true
		else
			shown = visible and true or false
		end
		inSight[frame] = shown
	end
	if frame == false or shown == 0 then
		w.due = true
	elseif shown == false then
		w.due = true
		local list = waiting[frame]
		if not list then
			list = { n = 0 }
			waiting[frame] = list
		end
		local n = list.n + 1
		list.n, list[n] = n, region
	else
		Again(region, w)
	end
end
local function Repaint()
	for _, list in pairs(waiting) do list.n = 0 end
	local ramp = grad
	for region, w in pairs(worn) do
		-- Plain numbers never change with the theme.
		if w.color ~= w.numbers then
			-- Skip a region whose color didn't change. So a color the owner set directly is only detected at the
			-- next repaint that changes the region's color.
			local kept = false
			if not (w.due or w.ramped or w.r == nil or (ramp and not w.scope)) then
				local scope = w.scope
				local r, g, b, na, own = Resolve((w.inks and w.inks[w.color]) or (scope and scope.map[w.color]) or w.color, w.alpha)
				kept = r == w.r and g == w.g and b == w.b and (not own or na == w.ownA)
			end
			if not kept then RepaintOne(region, w) end
		end
	end
	wipe(inSight)
	for frame, list in pairs(waiting) do
		if list.n > 0 and not Shy.WhenSeen(frame, frame, Caught) then Caught(frame) end
	end
end
function Theme.Sleep(region) asleep[region] = true end
function Theme.Wake(region)
	if not asleep[region] then return end
	asleep[region] = nil
	local w = worn[region]
	if w and w.due and not (w.sealed and Held.Shut(region, w)) then Again(region, w) end
end

-- Auras are readable again: does everything Held.Shut and Held.Reach put off.
function Held.Unbar()
	if C_Secrets.ShouldAurasBeSecret() then return end
	Held.events:UnregisterEvent("PLAYER_REGEN_ENABLED")
	Held.events:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	for region in pairs(Held.later) do
		Held.later[region] = nil
		local w = worn[region]
		if w and w.due and not asleep[region] then
			w.scope = ScopeOf(region)
			w.inks = InksOf(region)
			Lay(region, w)
		end
	end
	local barred = Held.barred
	while barred.n > 0 do Held.Light(barred[barred.n]) end
	for i = 1, #Held.Then do Held.Then[i]() end
end

-- Watch: nothing tells us when a region moves because something it's anchored to moved, so positions are checked on a
-- timer while there's a ramp (see PACE for how often). A frame that moved lately has all its regions measured at every
-- check, a still one only now and then. Frames take turns, so one tick never checks them all. What we do hear about
-- (a region shown, a piece dropped) is measured right away through Held.Due. With the flow on, every shown region also
-- gets its next color each tick, from its last known position.
local watching
-- True if a region has to be laid out again.
local function Moved(region, w, group)
	local restricted = region:IsAnchoringRestricted()
	if issecretvalue(restricted) or restricted then return w.u0 ~= nil end
	local left, right = region:GetLeft(), region:GetRight()
	if issecretvalue(left) or issecretvalue(right) then return false end
	if not (left and right) then return w.u0 ~= nil end
	-- No position yet. Without a width it can't get one either.
	if not w.u0 then return right > left end
	if grad.spread == "along" then
		local u0, u1
		if group.frame then
			local fl, fr = GroupEnds(group)
			local k = w.k or 1
			if fl and right > left then u0, u1 = (left * k - fl) / (fr - fl), (right * k - fl) / (fr - fl) end
		else
			u0, u1 = Span(region)
		end
		return not u0 or abs(u0 - w.u0) > 1e-3 or abs(u1 - w.u1) > 1e-3
	end
	return abs(left - (w.left or 0)) > 0.25 or abs(right - (w.right or 0)) > 0.25
end

-- True if the frame moved since the last call. Always false for one that can't be measured.
local function Stirred(group)
	local frame = group.frame
	local restricted = frame:IsAnchoringRestricted()
	if issecretvalue(restricted) or restricted then return false end
	local left, right = frame:GetLeft(), frame:GetRight()
	if issecretvalue(left) or issecretvalue(right) then return false end
	local was, wasRight = group.left, group.right
	group.left, group.right = left, right
	if not (left and right) then return false end
	return not (was and wasRight) or abs(left - was) > 0.25 or abs(right - wasRight) > 0.25
end

-- One group's turn. flowing: move the colors along. look: check whether the frame moved. whole: measure every region.
local function Pass(group, flowing, look, whole)
	if not Held.Reach(group) then return end
	local frame, pass = group.frame, Held.pass
	local visible = frame:IsVisible()
	if not (issecretvalue(visible) or visible) then
		group.seen = false
		Held.Park(group)
		return
	end
	if not group.seen then
		-- Just shown: measure it now. Stirred is only called to store its position.
		group.seen, group.wake, whole = true, pass + Held.awake, true
		Stirred(group)
	elseif look then
		if Stirred(group) then group.wake = pass + Held.awake end
		whole = whole or group.wake >= pass
	end
	local regions = group.regions
	if not whole then
		-- Only the flow. w.seen can be cached because the frame is visible, and the hooks update it when the region
		-- itself is shown or hidden.
		if not flowing then return end
		for i = 1, group.n do
			local w = group[i]
			-- nil without a position, or after leaving the ramp.
			if w.u0 then
				local visible = w.seen
				if visible == nil then
					visible = regions[i]:IsVisible()
					if issecretvalue(visible) then visible = true end
					w.seen = visible
				end
				if visible then w.flow(regions[i], w) end
			end
		end
		return
	end
	local i = 1
	while i <= group.n do
		local w = group[i]
		if not w.ramped then
			-- It left the ramp: remove it.
			local n = group.n
			w.held = nil
			group[i], regions[i] = group[n], regions[n]
			group[n], regions[n] = nil, nil
			group.n = n - 1
		else
			local region = regions[i]
			local visible = region:IsVisible()
			if issecretvalue(visible) then visible = true end
			w.seen = visible
			if visible then
				if Moved(region, w, group) then
					LayRamp(region, w)
				elseif w.u0 then
					if flowing then
						w.flow(region, w)
					elseif w.used and w.used > 0 then
						Mirror(region, w)
					end
				end
			end
			i = i + 1
		end
	end
end

-- Removes a group that has no regions left.
function Held.Empty(group)
	if group.n > 0 then return end
	Held.Delist(group)
	if Held.of[group.frame] == group then Held.of[group.frame] = nil end
end

-- Pass with a pcall: a forbidden frame reports one error and is dropped, and the other groups go on.
function Held.Look(group, flowing, look, whole)
	local ok, err = pcall(Pass, group, flowing, look, whole)
	if ok then
		Held.Empty(group)
	else
		Held.Drop(group)
		geterrorhandler()(err)
	end
end

-- Lays out the groups in `due`, for up to PACE.turn ms per frame so opening a window doesn't cause a hitch. Returns
-- true while some are left, which keeps the driver running.
function Held.Serve()
	local due = Held.due
	if not grad then
		for i = due.first, due.last do
			due[i].queued = false
			due[i] = nil
		end
		due.first, due.last = 1, 0
		return false
	end
	local start, flowing, carried = debugprofilestop(), grad.flow > 0, Held.carried
	Held.asked = Held.asked + 1
	while due.first <= due.last do
		local i = due.first
		local group = due[i]
		due[i], due.first = nil, i + 1
		group.queued = false   -- false, not nil, so the table never has to grow again
		-- Nothing is measured while you drag a piece. That piece's groups are done by Held.Land, the others go in `waits`.
		if group.list == Held.round then
			if not carried then
				Held.Look(group, flowing, true, true)
			elseif group.top ~= carried then
				Held.waits[group] = true
			end
		end
		if debugprofilestop() - start >= PACE.turn then break end
	end
	if due.first <= due.last then return true end
	due.first, due.last = 1, 0
	return false
end

-- Checks a few of the `slow` groups per tick, each once every PACE.slow seconds.
function Held.Poll()
	local slow = Held.slow
	for _ = 1, math.ceil(slow.n * PACE.tick / PACE.slow) do
		if slow.n == 0 then return end
		local i = slow.at % slow.n + 1
		slow.at = i
		local group = slow[i]
		if group.n == 0 then
			Held.Empty(group)
		elseif Held.Reach(group) then
			local ok, visible = pcall(group.frame.IsVisible, group.frame)
			if not ok then
				Held.Drop(group)
				geterrorhandler()(visible)
			elseif issecretvalue(visible) or visible then
				Held.Light(group)
			end
		end
	end
end

-- Marks every group in the same piece as `frame` as moving. Returns them, or nil for none.
function Held.Stir(frame)
	local ok, top = pcall(Held.TopOf, frame)
	local set = ok and top and Held.tops[top]
	if not set then return nil end
	local wake = Held.pass + Held.awake
	for group in pairs(set) do group.wake = wake end
	return set
end

Held.events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
		-- A frame later: when the event fires, the restriction still applies.
		C_Timer.After(0, Held.Unbar)
	else
		-- The screen size or UI scale changed, so everything moved.
		local round = Held.round
		for i = 1, round.n do Held.Due(round[i]) end
	end
end)

local function Watch()
	if watching then return end
	watching = true
	if not Held.driver then
		Held.driver = Shy.Driver(CreateFrame("Frame"), "theme: the ramp laid where it shows", Held.Serve)
		Held.events:RegisterEvent("UI_SCALE_CHANGED")
		Held.events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	end
	Held.driver:Wake()
	local last = GetTime()
	-- In ticks: between checks of a moving frame, checks of a still one, and full measures of a still one.
	local every = max(1, floor(1 / (PACE.tick * PACE.looks) + 0.5))
	local calm = max(every, floor(1 / (PACE.tick * PACE.calm) + 0.5))
	local whole = calm * PACE.rest
	local ticker
	ticker = C_Timer.NewTicker(PACE.tick, Shy.Clocked("theme: the ramp's watch", function()
		local now = GetTime()
		local dt = now - last
		last = now
		-- The next ramp starts it again.
		if not grad then
			if ticker then
				ticker:Cancel()
				watching = false
			end
			return
		end
		local flowing = grad.flow > 0
		if flowing then
			phase = (phase + dt * grad.flow * PACE.flow) % 2
			FINE.s = Place(phase)
		end
		if Held.due.first <= Held.due.last then Held.Serve() end
		local pass = Held.pass + 1
		Held.pass = pass
		Held.asked = Held.asked + 1
		-- In case a drag ended without SHY_HUD_MOVED.
		if Held.carried and not Held.InHand() then Held.Land(Held.carried) end
		local carried = Held.carried
		-- Backwards, because Look can remove groups from the list.
		local round = Held.round
		for i = round.n, 1, -1 do
			local group = round[i]
			if group and carried and group.top == carried then
				-- You're dragging it: only the flow goes on, until Held.Land.
				if flowing and group.seen then Held.Look(group, true, false, false) end
			-- Held.Serve does the queued ones.
			elseif group and not group.queued then
				local beat, look, measure = pass + group.turn, false, false
				if group.wake >= pass then
					look = beat % every == 0
					measure = look
				else
					look = beat % calm == 0
					measure = look and beat % whole == 0
				end
				if carried then
					-- You're dragging another piece. Groups that need measuring wait for the drop.
					if not group.seen or group.wake >= pass then Held.waits[group] = true end
					if flowing and group.seen then Held.Look(group, true, false, false) end
				elseif flowing or look then
					Held.Look(group, flowing, look, measure)
				end
			end
		end
		Held.Poll()
	end))
end

-- While you drag or resize a HUD piece (SHY_HUD_MOVING), its colors stay as they were. Land runs when you drop it
-- (SHY_HUD_MOVED), and lays out that piece once. top: the piece's topmost frame, kept in Held.carried meanwhile.
function Held.Land(top)
	if Held.carried == top then Held.carried = nil end
	if not Held.carried then
		local waits = Held.waits
		for group in pairs(waits) do
			waits[group] = nil
			Held.Due(group)
		end
	end
	local set = top and Held.tops[top]
	if not (grad and set) then return end
	Held.asked = Held.asked + 1
	local flowing = grad.flow > 0
	for group in pairs(set) do
		Held.Look(group, flowing, true, true)
		group.wake = 0   -- laying it out marked it as moving, but it's done
	end
end
function Held.InHand()
	local HUD = Shy.HUD
	return HUD and HUD.InHand and HUD.InHand() or false
end
local function TopOf(box)
	local ok, top = pcall(Held.TopOf, box)
	return ok and top or nil
end
Shy:On("SHY_HUD_MOVING", function(box) if grad and box then Held.carried = TopOf(box) end end)
Shy:On("SHY_HUD_MOVED", function(box)
	if not grad then
		Held.carried = nil
		return
	end
	local top = box and TopOf(box)
	if top then Held.Land(top) end
	if Held.carried and not Held.InHand() then Held.Land(Held.carried) end
end)
for _, event in ipairs({ "SHY_HUD_SIZING", "SHY_HUD_RESIZED", "SHY_HUD_SCALED" }) do
	Shy:On(event, function(box)
		if grad and box and not (Held.carried and TopOf(box) == Held.carried) then Held.Stir(box) end
	end)
end

-- Call this when a frame's content moves inside it (a list scrolls), so its gradient colors catch up quickly.
function Theme.Stir(frame)
	if grad and frame then Held.Stir(frame) end
end

-- How many groups are in each of Held's lists, for measuring performance.
function Theme.Watched()
	local due = Held.due
	return { round = Held.round.n, parked = Held.parked.n, slow = Held.slow.n, barred = Held.barred.n,
		due = due.last - due.first + 1, made = Held.made }
end

-- Icons: each addon icon has a grey copy (<name>Mono) that is tinted with the accent.

-- An addon's mark (a.mark, <Addon>Mark) is grey already. It also has a sheet, <Addon>MarkFit, with the mark drawn at
-- each of FIT.sizes pixels, because scaled art gets jagged curves and edges. The size closest to the one on screen is
-- used, at one texel per pixel. Above the largest size it uses the mark's file.
--   cells    size -> { x, y } on the sheet. Rows from left to right, one texel apart
--   past     how far above the largest size the sheet is still used
--   fitted   texture -> { path, units, sized }. sized: also set the texture's size to match the art
local FIT = { sizes = { 64, 56, 48, 44, 40, 36, 32, 30, 28, 26, 24, 22, 20, 18, 16, 14, 12 }, wide = 256, tall = 128,
	past = 1.12, cells = {}, fitted = setmetatable({}, { __mode = "k" }) }
do
	local x, y, row = 0, 0, 0
	for _, size in ipairs(FIT.sizes) do
		if x + size > FIT.wide then x, y, row = 0, y + row + 1, 0 end
		if row == 0 then row = size end
		FIT.cells[size] = { x, y }
		x = x + size + 1
	end
end

local function IsMark(path) return path:sub(-4) == "Mark" end
local function Grey(path) return IsMark(path) and path or path .. "Mono" end

-- Pixels per unit at the region's scale, or nil if that isn't known yet.
local function PerUnit(region)
	return Shy.Per(region)
end

-- The size on the sheet closest to `units` at the region's scale. Returns size, x, y (in texels) and pixels per unit.
-- nil if the scale isn't known or the mark is too large for the sheet.
local function Cell(units, region)
	local per = PerUnit(region)
	if not per or units * per > FIT.sizes[1] * FIT.past then return nil end
	local best
	for _, size in ipairs(FIT.sizes) do
		if not best or math.abs(size - units * per) < math.abs(best - units * per) then best = size end
	end
	return best, FIT.cells[best][1], FIT.cells[best][2], per
end

local function Fit(texture)
	local f = FIT.fitted[texture]
	local size, x, y, per = Cell(f.units, texture)
	if size then
		Shy.UI.Mipped(texture, f.path .. "Fit")
		texture:SetTexCoord(x / FIT.wide, (x + size) / FIT.wide, y / FIT.tall, (y + size) / FIT.tall)
	else
		Shy.UI.Mipped(texture, f.path)
		texture:SetTexCoord(0, 1, 0, 1)
	end
	if f.sized then
		local side = size and size / per or f.units
		texture:SetSize(side, side)
	end
end

-- Theme.Icon without the tint. units: the texture's size if its anchors set it. nil: uses the texture's width, and
-- changes its size to match the art.
function Theme.Mark(texture, path, units)
	local was = FIT.fitted[texture]
	local own = units or (was and was.sized and was.units) or texture:GetWidth()
	if IsMark(path) and own and own > 0 then
		FIT.fitted[texture] = { path = path, units = own, sized = units == nil }
		Fit(texture)
	else
		Theme.Plain(texture)
		Shy.UI.Mipped(texture, Grey(path))
	end
end

function Theme.Icon(texture, path, units)
	Theme.Mark(texture, path, units)
	Theme.Tint(texture, Theme.icon)
end

-- Call before a texture that showed a mark shows other art: resets its texture coordinates.
function Theme.Plain(texture)
	if not FIT.fitted[texture] then return end
	FIT.fitted[texture] = nil
	texture:SetTexCoord(0, 1, 0, 1)
end

-- For UI.Menu's item.icon. region: a region at the menu's scale (default UIParent).
function Theme.MarkArt(path, units, region)
	local size, x, y = Cell(units, region or UIParent)
	if not size then return { path, Theme.icon } end
	return { path .. "Fit", Theme.icon,
		coords = { x / FIT.wide, (x + size) / FIT.wide, y / FIT.tall, (y + size) / FIT.tall } }
end

local refit = CreateFrame("Frame")
refit:RegisterEvent("UI_SCALE_CHANGED")
refit:RegisterEvent("DISPLAY_SIZE_CHANGED")
refit:SetScript("OnEvent", function()
	for texture in pairs(FIT.fitted) do Fit(texture) end
end)

function Theme.IconMarkup(path, size)
	size = size or 0
	local c = Theme.icon
	local r, g, b = floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)
	if IsMark(path) and size > 0 then
		local cell, x, y = Cell(size, UIParent)
		if cell then
			return format("|T%sFit:%d:%d:0:0:%d:%d:%d:%d:%d:%d:%d:%d:%d|t", path, size, size, FIT.wide, FIT.tall,
				x, x + cell, y, y + cell, r, g, b)
		end
	end
	-- The 64s are the file's size and the crop. The whole picture is shown, so they needn't be the real size.
	return format("|T%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t", Grey(path), size, size, r, g, b)
end

-- Accent source

-- Defaults for a custom accent, and the ranges its sliders allow, so it never gets too grey, dark or pale.
Theme.SATURATION, Theme.LIGHTNESS = 0.85, 0.62
Theme.SAT_RANGE, Theme.LIGHT_RANGE = { 0.25, 1 }, { 0.40, 0.80 }
local function InRange(v, range, default)
	if type(v) ~= "number" then return default end
	return max(range[1], min(range[2], v))
end

function Theme.HueColor(hue, sat, light)
	return FromHSL(hue, InRange(sat, Theme.SAT_RANGE, Theme.SATURATION), InRange(light, Theme.LIGHT_RANGE, Theme.LIGHTNESS))
end

-- Cached because the game creates a new Color object each time. nil for an unknown class, or a secret class or color.
local classRGB = {}
function Theme.ClassRGB(class)
	if class == nil or issecretvalue(class) then return nil end
	local c = classRGB[class]
	if c then return c[1], c[2], c[3] end
	local color = Shy.ClassColor(class)
	if not color then return nil end
	local r, g, b = color:GetRGB()
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then return nil end
	classRGB[class] = { r, g, b }
	return r, g, b
end

local function ClassColor(class)
	return Theme.ClassRGB(class or UnitClassBase("player"))
end

-- The saved accent is mode "class" (your class color, on every character) or mode "hue". With "hue", `preset` holds a
-- CURATED key or "class:WARRIOR". Without `preset` it's a custom color: hue, sat and light.
Theme.CURATED = {
	{ key = "sapphire", name = "Sapphire", hsl = { Theme.SAPPHIRE, 0.85, 0.62 } },
	{ key = "frost", name = "Frost", hsl = { 192, 0.70, 0.66 } },
	{ key = "jade", name = "Jade", hsl = { 158, 0.58, 0.52 } },
	{ key = "sage", name = "Sage", hsl = { 96, 0.32, 0.58 } },
	{ key = "gold", name = "Gold", hsl = { 42, 0.85, 0.58 } },
	{ key = "ember", name = "Ember", hsl = { 18, 0.86, 0.58 } },
	{ key = "crimson", name = "Crimson", hsl = { 354, 0.74, 0.56 } },
	{ key = "rose", name = "Rose", hsl = { 338, 0.72, 0.70 } },
	{ key = "amethyst", name = "Amethyst", hsl = { 274, 0.62, 0.68 } },
	{ key = "slate", name = "Slate", hsl = { 214, 0.25, 0.66 } },
	{ key = "venom", name = "Venom", hsl = { 94, 0.92, 0.50 } },
	{ key = "rust", name = "Rust", hsl = { 21, 0.62, 0.50 } },
	{ key = "tan", name = "Tan", hsl = { 34, 0.52, 0.60 } },
	-- These three match game art: the rings of the player and target frames, the same in silver, and retail's window
	-- frames.
	{ key = "bronze", name = "Bronze", hsl = { 42, 0.55, 0.59 } },
	{ key = "silver", name = "Silver", hsl = { 210, 0.10, 0.78 } },
	{ key = "steel", name = "Steel", hsl = { 40, 0.05, 0.66 } },
	{ key = "hazard", name = "Hazard", hsl = { 48, 0.95, 0.55 } },
	{ key = "phosphor", name = "Phosphor", hsl = { 128, 0.95, 0.52 } },
}
local CURATED = {}
for _, c in ipairs(Theme.CURATED) do CURATED[c.key] = c end

-- key: "class:WARRIOR" or a CURATED key. nil for an unknown one.
local function PresetColor(key)
	if type(key) ~= "string" then return nil end
	local class = key:match("^class:(%u+)$")
	if class then return ClassColor(class) end
	local c = CURATED[key]
	if c then return FromHSL(c.hsl[1], c.hsl[2], c.hsl[3]) end
end

-- The saved ramp, or nil for one color. Read only. The cache relies on every new ramp being saved as a new table.
local Saved
do
	local kept = {}
	function Saved()
		local db = core.db and core.db.theme
		local raw = db and db.gradient
		local stops, mids = type(raw) == "table" and raw.stops, type(raw) == "table" and raw.mids
		if kept.raw ~= raw or kept.stops ~= stops or kept.mids ~= mids then
			kept.raw, kept.stops, kept.mids, kept.g = raw, stops, mids, Grad.Clean(raw)
		end
		return kept.g
	end
end

local function Chosen()
	local db = core.db and core.db.theme
	local saved = Saved()
	if saved then return Theme.HueColor(Grad.Key(saved)) end
	if db and db.mode == "hue" then
		local r, g, b = PresetColor(db.preset)
		if r then return r, g, b end
		return Theme.HueColor(db.hue or Theme.SAPPHIRE, db.sat, db.light)
	end
	local r, g, b = ClassColor()
	if r then return r, g, b end
	return Theme.HueColor(Theme.SAPPHIRE)   -- before the player's class is known
end

Theme.PresetColor = PresetColor

-- Dropdown items: { value, text }.
function Theme.Picks()
	local list = { { value = "class", text = "Class color (" .. (UnitClass("player") or "yours") .. ")" } }
	local names = LOCALIZED_CLASS_NAMES_MALE or {}
	for _, file in ipairs(CLASS_SORT_ORDER or {}) do
		if names[file] and Shy.ClassColor(file) then list[#list + 1] = { value = "class:" .. file, text = names[file] } end
	end
	for _, c in ipairs(Theme.CURATED) do list[#list + 1] = { value = c.key, text = c.name } end
	list[#list + 1] = { value = "gradient", text = "Gradient" }
	list[#list + 1] = { value = "custom", text = "Custom" }
	return list
end

-- The single color picked, even while a ramp is on: "class", a CURATED key, "class:WARRIOR" or "custom".
function Theme.SolidPick()
	local db = core.db.theme
	if db.mode ~= "hue" then return "class" end
	if PresetColor(db.preset) then return db.preset end
	return "custom"
end

-- The value for the dropdown: "gradient" while a ramp is on, else Theme.SolidPick.
function Theme.Pick()
	if Saved() then return "gradient" end
	return Theme.SolidPick()
end

-- The look

Theme.LOOKS = { "forged", "steel", "clear", "eclipse", "stitched", "riveted" }
local LOOKS = { forged = true, steel = true, clear = true, eclipse = true, stitched = true, riveted = true }
Theme.LOOK_DEFAULT = "forged"   -- used until you pick one, and for anything a look doesn't define
Theme.GAME_LOOK = "native"
local looked = Theme.LOOK_DEFAULT   -- the look the theme was last applied with

function Theme.LookChosen()
	local db = core.db and core.db.theme
	local look = db and db.look
	return LOOKS[look] and look or nil
end

function Theme.Look()
	return Theme.LookChosen() or Theme.LOOK_DEFAULT
end

local OPTIONS = {}     -- look -> its option list
local stamp = 0        -- goes up when a look option changes
function Theme.AddLook(look, options)
	if not LOOKS[look] then Theme.LOOKS[#Theme.LOOKS + 1] = look end
	LOOKS[look] = true
	OPTIONS[look] = options or {}
end

function Theme.LookOptions(look)
	return OPTIONS[look] or {}
end

local function Option(look, key)
	for _, o in ipairs(OPTIONS[look] or {}) do
		if o.key == key then return o end
	end
end

-- False for a saved value that isn't valid anymore (a removed choice, a slider out of range). The default is used then.
local function Fits(o, value)
	if value == nil then return false end
	if o.kind == "switch" then return type(value) == "boolean" end
	if o.kind == "slider" then return type(value) == "number" and value >= o.min and value <= o.max end
	for _, c in ipairs(o.choices or {}) do
		if c.value == value then return true end
	end
	return false
end

function Theme.LookOption(look, key)
	local o = Option(look, key)
	if not o then return nil end
	local db = core.db and core.db.theme
	local value = db and db.looks and db.looks[look] and db.looks[look][key]
	if Fits(o, value) then return value end
	return o.default
end

Theme.painted = 0
function Theme.Painted() return Theme.painted end

function Theme.LookStamp()
	return stamp
end

-- Saves an option without applying it, since a preset sets several at once.
local function KeepOption(look, key, value)
	local db = core.db.theme
	db.looks = db.looks or {}
	db.looks[look] = db.looks[look] or {}
	local o = Option(look, key)
	if o and Fits(o, value) and value ~= o.default then
		db.looks[look][key] = value
	else
		db.looks[look][key] = nil   -- an if, not `and value or nil`: a switch's value can be false
	end
	if not next(db.looks[look]) then db.looks[look] = nil end
	stamp = stamp + 1
end

-- Remakes the palette and recolors every region. Returns false if nothing changed since the last time.
local worePlan = ""   -- the ramp last applied (Grad.Sign)
local woreStamp = 0   -- the `stamp` last applied
local function Refresh()
	local r, g, b = Chosen()
	local look = Theme.Look()
	local saved = Saved()
	local plan = Grad.Sign(saved)
	if Near(r, accent[1]) and Near(g, accent[2]) and Near(b, accent[3]) and Near(Theme.Strength(), glazed) and look == looked
		and plan == worePlan and stamp == woreStamp then return false end
	looked, worePlan, grad, woreStamp = look, plan, saved, stamp
	-- Without flow the ramp starts at 0, not where the last flow left it.
	if not (grad and grad.flow > 0) then phase, FINE.s = 0, 0 end
	if grad then Watch() end
	Theme.painted = Theme.painted + 1
	Compute(r, g, b)
	Sampled()   -- after Compute: it uses the new panel color
	-- Scopes keep their accent, but their opacity and metal follow the theme.
	for _, scope in pairs(scopes) do Palette(scope.r, scope.g, scope.b, scope) end
	-- The info bars calculate extra colors from the palette. That has to be done before Repaint.
	if Shy.Panel and Shy.Panel.Retone then Shy.Panel.Retone() end
	Repaint()
	return true
end

-- Shy.Turns.Gather spreads the work SHY_THEME's listeners queue over several frames, most important first.
local function FireTheme() Shy:Fire("SHY_THEME") end
local function TellTheme() Shy.Turns.Gather(FireTheme) end

function Theme.Apply()
	if Refresh() then TellTheme() end
end

-- Theme.Batch(fn, ...) runs fn(...) and applies all its theme changes once at the end, with one SHY_THEME. Can nest.
-- Setters in other files that fire events use these:
--   Theme.Touch()             -- fire SHY_THEME at the end even if no color changed
--   Theme.Later(event, ...)   -- fire this event after SHY_THEME, once, with the last arguments given. Returns false
--                                outside a batch: fire it yourself
local batch   -- nil, or { depth, touched, font, later = { event -> args }, order = { event } }
function Theme.Touch()
	if batch then batch.touched = true end
end
function Theme.Later(event, ...)
	if not batch then return false end
	if not batch.later[event] then batch.order[#batch.order + 1] = event end
	batch.later[event] = { n = select("#", ...), ... }
	batch.touched = true
	return true
end

-- Regions change color at once, but SHY_THEME fires at most 10 times a second. owed: false if a batch fired it since.
local telling, owed
local function Changed()
	if batch then
		batch.touched = true
		return
	end
	if not Refresh() then return end
	owed = true
	if telling then return end
	telling = true
	C_Timer.After(0.1, function()
		telling = false
		if not owed then return end
		owed = false
		TellTheme()
	end)
end

local Reface   -- sets every string's font again (defined with the font, below)
function Theme.Batch(fn, ...)
	if batch then
		batch.depth = batch.depth + 1
	else
		batch = { depth = 1, later = {}, order = {} }
	end
	local ok, err = pcall(fn, ...)
	batch.depth = batch.depth - 1
	if batch.depth > 0 then
		if not ok then error(err, 0) end
		return
	end
	local b = batch
	batch = nil
	local refreshed = Refresh()
	if b.font then Reface() end
	if refreshed or b.touched or b.font then
		owed = false
		TellTheme()
	end
	for _, event in ipairs(b.order) do
		local args = b.later[event]
		Shy:Fire(event, unpack(args, 1, args.n))
	end
	if not ok then error(err, 0) end
end

-- Theme.SetSoon and Theme.SetGradientSoon apply a drag late. Every color or ramp that's set calls ColorAsked, which
-- cancels a drag still waiting, so the last pick wins. Returns a number for a timer to compare with `colorAsked`.
local colorAsked = 0
local pending   -- the { mode, hue, sat, light } Theme.SetSoon is waiting to set
local function ColorAsked()
	colorAsked = colorAsked + 1
	pending = nil
	return colorAsked
end

-- mode "class" or "hue"; hue 0 to 359, sat and light 0 to 1 (nil: unchanged). Setting any of the three makes it a
-- custom color. Turns a ramp off.
function Theme.Set(mode, hue, sat, light)
	local db = core.db.theme
	ColorAsked()
	db.gradient = nil
	db.mode = mode
	if hue then db.hue = hue end
	if sat then db.sat = InRange(sat, Theme.SAT_RANGE, Theme.SATURATION) end
	if light then db.light = InRange(light, Theme.LIGHT_RANGE, Theme.LIGHTNESS) end
	if hue or sat or light then db.preset = nil end
	Changed()
end

-- value: one of Theme.Picks(). "custom" starts from the color you have now, "gradient" brings back your last ramp. The
-- picked color's hue, sat and light are saved too, so the sliders start from it. Any other value does nothing.
function Theme.SetPick(value)
	local db = core.db.theme
	if value == "gradient" then return Theme.SetGradientPick("kept") end
	if value ~= "class" and value ~= "custom" and not PresetColor(value) then return end
	local _, h, s, l = Theme.Mode()
	ColorAsked()
	db.gradient = nil
	if value == "class" then
		db.mode, db.preset = "class", nil
	elseif value == "custom" then
		db.mode, db.preset = "hue", nil
	else
		db.mode, db.preset = "hue", value
		h, s, l = ToHSL(PresetColor(value))
	end
	db.hue, db.sat, db.light = floor(h + 0.5) % 360, InRange(s, Theme.SAT_RANGE, Theme.SATURATION), InRange(l, Theme.LIGHT_RANGE, Theme.LIGHTNESS)
	Changed()
end

local strengthAsked = 0   -- the same as colorAsked, for Theme.StrengthSoon
function Theme.SetStrength(percent)
	strengthAsked = strengthAsked + 1
	core.db.strength = max(Theme.LEAST, min(100, percent))
	Changed()
end

-- Theme.Set for a slider. Changing the color recolors everything on screen, which is too slow to do during a drag, so
-- it waits until the slider hasn't moved for REST seconds.
local REST = 0.3
function Theme.SetSoon(mode, hue, sat, light)
	local p = pending or {}
	p.mode, p.hue, p.sat, p.light = mode, hue or p.hue, sat or p.sat, light or p.light
	local mine = ColorAsked()
	pending = p
	C_Timer.After(REST, function()
		if mine == colorAsked then Theme.Set(p.mode, p.hue, p.sat, p.light) end
	end)
end

function Theme.StrengthSoon(percent)
	strengthAsked = strengthAsked + 1
	local mine = strengthAsked
	C_Timer.After(REST, function()
		if mine == strengthAsked then Theme.SetStrength(percent) end
	end)
end

-- The ramp
function Theme.Gradient()
	return Saved()
end

function Theme.GradientPick()
	return Theme.GradientKey(Saved())
end

-- The GRADIENTS key of a ramp, "own" if it's none of those, nil for nil. Ignores spread and flow.
function Theme.GradientKey(g)
	g = Grad.Clean(g)
	if not g then return nil end
	local shape = Grad.Sign(g, true)
	for _, item in ipairs(Theme.GRADIENTS) do
		if Grad.Sign(item.ramp, true) == shape then return item.key end
	end
	return "own"
end

local function SaveGradient(g)
	local db = core.db.theme
	db.gradient = Grad.Clean(g)
	if db.gradient then db.kept = Grad.Clean(db.gradient) end
	Changed()
end

function Theme.SetGradient(g)
	ColorAsked()
	SaveGradient(g)
end

-- Theme.SetGradient for dragging in the gradient editor: waits REST seconds, like Theme.SetSoon.
function Theme.SetGradientSoon(g)
	local mine, copy = ColorAsked(), Grad.Clean(g)
	C_Timer.After(REST, function()
		if mine == colorAsked then SaveGradient(copy) end
	end)
end

-- key: a Theme.GRADIENTS key, "kept" for your last ramp (Rainbow Road if you never had one), or nil for one color.
-- spread: "across" or "along". nil: the ramp's default.
function Theme.SetGradientPick(key, spread)
	if key == nil then return Theme.SetGradient(nil) end
	if key == "kept" then return Theme.SetGradient(Grad.Clean(core.db.theme.kept) or GRADIENT.rainbow.ramp) end
	local item = GRADIENT[key]
	if not item then return end
	local g = Grad.Clean(item.ramp)
	g.spread = SPREADS[spread] and spread or g.spread
	Theme.SetGradient(g)
end

function Theme.Stops()
	local g = Saved()
	if g then return g end
	local h, s, l = ToHSL(accent[1], accent[2], accent[3])
	return { stops = { { at = 0, h = h, s = s, l = l } }, mids = {}, spread = "across", flow = 0 }
end

function Theme.At(u)
	if grad then return At(u) end
	return accent[1], accent[2], accent[3]
end

-- Returns the saved mode ("class" or "hue"), then the current color's hue, saturation and lightness for the sliders,
-- whatever it came from.
function Theme.Mode()
	local db = core.db.theme
	if db.mode == "hue" and not PresetColor(db.preset) and not Saved() then
		return db.mode, db.hue or Theme.SAPPHIRE, InRange(db.sat, Theme.SAT_RANGE, Theme.SATURATION), InRange(db.light, Theme.LIGHT_RANGE, Theme.LIGHTNESS)
	end
	local h, s, l = ToHSL(Chosen())
	return db.mode, floor(h + 0.5) % 360, InRange(s, Theme.SAT_RANGE, Theme.SATURATION), InRange(l, Theme.LIGHT_RANGE, Theme.LIGHTNESS)
end

function Theme.SetLook(look)
	core.db.theme.look = LOOKS[look] and look or nil
	Changed()
end

function Theme.SetLookOption(look, key, value)
	if not Option(look, key) then return end
	KeepOption(look, key, value)
	Changed()
end

-- Unit styles
--
-- Lets a preset change how unit frames (kind "frames") and nameplates (kind "plates") are built. Without a style they
-- use their normal layout. The addons that draw them ask here and never check for a look or preset by name.
-- A style, added with Theme.AddStyle:
--   over    values to write into the addon's layout tables (Theme.StyleWear)
--   parts   what a setting left on "look" means (Theme.StylePart). A setting you picked yourself wins
--   art     replacement art by atlas name: { file, left, right, top, bottom, width, height } (Theme.StyleArt). For a
--           bar's fill, an optional eighth value { r, g, b } is the only color it's drawn in
--   Hold    a function that preloads its files (Shy.Load.Art), run when the style is applied
do
	Theme.STYLE_KINDS = { "frames", "plates" }
	local STYLES = { frames = {}, plates = {} }
	local laid = {}   -- [root] = { key, undo = { { table, key, old value } } }
	local held = {}   -- [kind] = the style applied last, false for none

	function Theme.AddStyle(kind, key, def)
		def.key = key
		STYLES[kind][key] = def
		return def
	end

	function Theme.HasStyle(kind, key)
		return key ~= nil and STYLES[kind] ~= nil and STYLES[kind][key] ~= nil
	end

	-- nil without a style, or if the saved one doesn't exist.
	function Theme.StyleKey(kind)
		local key = core.db.theme[kind]
		return key and STYLES[kind][key] and key or nil
	end

	function Theme.Style(kind)
		local key = Theme.StyleKey(kind)
		return key and STYLES[kind][key] or nil
	end

	-- Any style by key, for previews.
	function Theme.NamedStyle(kind, key)
		return STYLES[kind] and STYLES[kind][key]
	end

	-- key nil: no style.
	function Theme.SetStyle(kind, key)
		key = key and STYLES[kind][key] and key or nil
		if core.db.theme[kind] == key then return end
		core.db.theme[kind] = key
		if batch then batch.touched = true else TellTheme() end
	end

	-- The style on screen. In combat that can still be the old one, because StyleWear runs after the fight.
	local function Shown(kind)
		local style = held[kind]
		if style == nil then return Theme.Style(kind) end
		return style or nil
	end

	function Theme.StylePart(kind, part)
		local style = Shown(kind)
		return style and style.parts and style.parts[part]
	end

	function Theme.StyleArt(kind, atlas)
		local style = Shown(kind)
		return style and style.art and atlas and style.art[atlas] or nil
	end

	local function Copy(v)
		if type(v) ~= "table" then return v end
		local out = {}
		for k, x in pairs(v) do out[k] = Copy(x) end
		return out
	end

	-- Tables with named keys are merged. Lists and single values replace the old ones.
	local function Lay(t, over, undo)
		for k, v in pairs(over) do
			local have = t[k]
			if type(v) == "table" and type(have) == "table" and v[1] == nil then
				Lay(have, v, undo)
			else
				undo[#undo + 1] = { t, k, have }
				t[k] = Copy(v)
			end
		end
	end

	-- Undoes the last style's values in `root`, an addon's layout tables, and writes the current style's. Returns true if
	-- the style changed: lay out your frames again then.
	function Theme.StyleWear(kind, root)
		local style = Theme.Style(kind)
		local key = style and style.key or false
		local was = laid[root]
		held[kind] = style or false
		if (was and was.key or false) == key then return false end
		if was then
			for i = #was.undo, 1, -1 do
				local u = was.undo[i]
				u[1][u[2]] = u[3]
			end
		end
		local undo = {}
		if style and style.over then Lay(root, style.over, undo) end
		laid[root] = style and { key = key, undo = undo } or nil
		if style and style.Hold then style.Hold() end
		return true
	end
end

-- Presets

Theme.PRESETS = {
	{ key = "shy", house = true, desc = "Forged steel in your class color.",
		look = "forged", accent = "class", bar = "auto", slot = "auto", health = "class" },
	-- Kept near the top so they show on the first row.
	{ key = "forever", name = "Forever", desc = "Your windows, unit frames and nameplates just the way you know them.",
		look = "forever", accent = "bronze", bar = "auto", slot = "band", health = "game", font = "friz",
		frames = "forever", plates = "forever", options = { tint = false } },
	{ key = "bronze", name = "Native Bronze", desc = "The game's window frame, metal and font, so everything matches the game.",
		look = "native", accent = "bronze", bar = "auto", slot = "band", health = "game", font = "friz", options = { metal = "bronze", tint = false } },
	{ key = "silver", name = "Native Silver", desc = "The game's frames, font and bars, in silver.",
		look = "native", accent = "silver", bar = "auto", slot = "band", health = "game", font = "friz", options = { metal = "silver", tint = false } },
	{ key = "retail", name = "Retail", desc = "Your windows, unit frames and nameplates the way retail draws them.",
		look = "retail", accent = "steel", bar = "auto", slot = "band", health = "game", font = "friz",
		frames = "retail", plates = "retail", options = { tint = false } },
	{ key = "vanilla", name = "Classic", desc = "Your windows, unit frames and nameplates the way classic draws them.",
		look = "vanilla", accent = "steel", bar = "auto", slot = "auto", health = "game", font = "friz",
		frames = "vanilla", plates = "vanilla", options = { tint = false } },
	{ key = "monster", name = "Monster", desc = "Black hide, venom veins creeping in from its corners, a scar under every title.",
		look = "stitched", accent = "venom", bar = "auto", slot = "auto", health = "accent", options = { leather = "scaled" } },
	{ key = "grunge", name = "Grunge", desc = "Scrap steel streaked with rust, its paint chipped to the metal.",
		look = "salvage", accent = "rust", bar = "auto", slot = "sunken", health = "game", font = "stencil", options = { wear = "battered" } },
	{ key = "saddle", name = "Saddle", desc = "Tooled saddle leather sewn in tan, with a braided lace.",
		look = "stitched", accent = "tan", bar = "auto", slot = "auto", health = "class", font = "rye", options = { leather = "tooled" } },
	{ key = "oxblood", name = "Oxblood", desc = "Polished leather dyed crimson and tooled in gold, like a fine binding.",
		look = "stitched", accent = "crimson", bar = "auto", slot = "auto", health = "class", options = { leather = "bound" } },
	{ key = "ironclad", name = "Ironclad", desc = "Riveted brushed steel with a slate stripe.",
		look = "riveted", accent = "slate", bar = "auto", slot = "auto", health = "class", font = "staatliches" },
	{ key = "gunmetal", name = "Gunmetal", desc = "Riveted steel with an ember stripe, like a hot forge's door.",
		look = "riveted", accent = "ember", bar = "auto", slot = "auto", health = "class" },
	{ key = "dwarven", name = "Dwarven", desc = "Riveted steel trimmed in gold.",
		look = "riveted", accent = "gold", bar = "auto", slot = "auto", health = "class" },
	{ key = "midnight", name = "Midnight", desc = "A dark slab with an amethyst glow around it.",
		look = "eclipse", accent = "amethyst", bar = "auto", slot = "auto", health = "class" },
	{ key = "molten", name = "Molten", desc = "A dark slab backlit in ember, with glowing icons.",
		look = "eclipse", accent = "ember", bar = "auto", slot = "lit", health = "class" },
	{ key = "arctic", name = "Arctic", desc = "Frosted glass in pale frost blue.",
		look = "clear", accent = "frost", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "emerald", name = "Emerald", desc = "Clear glass in a steel rim, lit in jade.",
		look = "steel", accent = "jade", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "gilded", name = "Gilded", desc = "Forged steel in gold, rounded bars and banded icons.",
		look = "forged", accent = "gold", bar = "classic", slot = "band", health = "class" },
	{ key = "hellfire", name = "Hellfire", desc = "Charred wood smouldering in ember, with glowing icons.",
		look = "charred", accent = "ember", bar = "auto", slot = "lit", health = "class", font = "rocker", options = { embers = "few" } },
	{ key = "felwood", name = "Felwood", desc = "Wood scorched by fel fire, still burning green in the cracks.",
		look = "charred", accent = "venom", bar = "auto", slot = "sunken", health = "accent", font = "rocker", options = { embers = "many" } },
	{ key = "cinder", name = "Cinder", desc = "Burnt timber gone cold, a frost-blue fire deep in the char.",
		look = "charred", accent = "frost", bar = "auto", slot = "sunken", health = "class", font = "rocker", options = { embers = "few", glow = 40 } },
	{ key = "junkyard", name = "Junkyard", desc = "Bolted scrap plates with hazard paint worn half away.",
		look = "salvage", accent = "hazard", bar = "auto", slot = "sunken", health = "class", font = "stencil" },
	{ key = "toxic", name = "Toxic", desc = "Rusted scrap daubed in venom green.",
		look = "salvage", accent = "venom", bar = "auto", slot = "auto", health = "accent", font = "stencil" },
	{ key = "comic", name = "Comic", desc = "Inked panels with crimson caption boxes and speech balloons.",
		look = "comic", accent = "crimson", bar = "auto", slot = "auto", health = "class", font = "bangers", text = "outline" },
	{ key = "noir", name = "Noir", desc = "Fine ink and silver on black, like a crime comic after midnight.",
		look = "comic", accent = "silver", bar = "auto", slot = "auto", health = "class", font = "staatliches", text = "shadow", textStrength = 1,
		options = { halftone = "heavy", ink = "fine", caption = "dark", rim = "color" } },
	{ key = "hero", name = "Hero", desc = "Bold ink and bright captions, straight off a hero's page.",
		look = "comic", accent = "sapphire", bar = "auto", slot = "auto", health = "accent", font = "bangers", text = "outline" },
	{ key = "terminal", name = "Terminal", desc = "Glyphs raining down a dark phosphor screen.",
		look = "terminal", accent = "phosphor", bar = "auto", slot = "auto", health = "class" },
	{ key = "grove", name = "Grove", desc = "A wild grove in morning sun, a huge emerald in each corner.",
		look = "grove", accent = "jade", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "wild", gem = "Emerald", light = "sun" } },
	{ key = "deepwood", name = "Deepwood", desc = "Deep in the woods at dusk: bark and branches, toadstools, tigerseye in the knotholes.",
		look = "grove", accent = "tan", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "woods", gem = "Tigerseye", light = "dusk" } },
	{ key = "bloom", name = "Bloom", desc = "A flower garden in the evening glow, crystals in your color among the roses.",
		look = "grove", accent = "rose", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "flowers", gem = "accent", light = "evening" } },
	{ key = "geode", name = "Geode", desc = "A cave of rare gems: crystals of sapphire blue crusting the rock, gems set in gold.",
		look = "grove", accent = "sapphire", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "cave", gem = "Sapphire" } },
	{ key = "moonwell", name = "Moonwell", desc = "A night garden by still water, moonstones among its blossoms.",
		look = "grove", accent = "frost", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "flowers", gem = "Moonstone", light = "moon", head = "moonflower" } },
	{ key = "arcanegarden", name = "Arcane Garden", desc = "A grove in golden haze, arcane crystals glowing in its corners.",
		look = "grove", accent = "gold", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "wild", gem = "Arcane", light = "haze", head = "orchid" } },
	{ key = "twilight", name = "Twilight", desc = "A cave of amethyst dusk, a shadowgem geode in every corner.",
		look = "grove", accent = "amethyst", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { garden = "cave", gem = "Shadowgem", head = "druse" } },
	{ key = "felbloom", name = "Felbloom", desc = "Woods gone wild with fel, its mist rising green between the trunks.",
		look = "grove", accent = "venom", bar = "auto", slot = "auto", health = "accent", text = "shadow", textStrength = 1, options = { garden = "woods", gem = "Fel", light = "mist", head = "deadwood" } },
	{ key = "galaxy", name = "Galaxy", desc = "A violet nebula inside glossy black glass, its edge lit in oil-slick colors.",
		look = "galaxy", accent = "amethyst", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "supernova", name = "Supernova", desc = "A supernova in ember and gold, the glass glowing rose around it.",
		look = "galaxy", accent = "rose", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { sky = "bright", space = "ember" } },
	{ key = "cosmos", name = "Cosmos", desc = "A deep blue spiral galaxy turning in the glass, sapphire at its edge.",
		look = "galaxy", accent = "sapphire", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { space = "deep" } },
	{ key = "winterveil", name = "Winter Veil", desc = "A garland buried in snow: clumps of it on the boughs, little snowballs, icicles, warm lights glowing through.",
		look = "yule", accent = "frost", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "garland", lights = "warm", bauble = "glass", glow = true, snow = true } },
	{ key = "fairylights", name = "Fairy Lights", desc = "Fat colored lights on a string round every piece, each fading in its turn. Snow lies along the top.",
		look = "yule", accent = "jade", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "lights", lights = "classic", glow = true, snow = true } },
	{ key = "glassbaubles", name = "Glass Baubles", desc = "A Christmas tree's boughs round every piece, hung with glass baubles and gold tinsel. No two baubles are alike.",
		look = "yule", accent = "sapphire", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "baubles", lights = "warm", bauble = "mixed", glow = true, snow = false } },
	{ key = "candycane", name = "Candy Cane", desc = "Red and white candy round every piece, snow on top, two canes crossed over holly in each corner.",
		look = "yule", accent = "crimson", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "canes", lights = "accent", glow = true, snow = true } },
	{ key = "deckthehalls", name = "Deck the Halls", desc = "All of it, each in its place: snow and fat lights on top, baubles down the sides, candy canes along the foot.",
		look = "yule", accent = "crimson", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "trimmings", lights = "classic", bauble = "mixed", glow = true, snow = true } },
	{ key = "sweetheart", name = "Sweetheart", desc = "Red roses round every piece, thorns and all, a glass heart in each top corner. Petals drift past.",
		look = "valentine", accent = "crimson", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "roses", heart = "glass", glow = true, petals = true } },
	{ key = "heartstrings", name = "Heartstrings", desc = "Little glass hearts on a satin ribbon, a big one on every corner.",
		look = "valentine", accent = "rose", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "hearts", heart = "mixed", glow = true, petals = false } },
	{ key = "fireworks", name = "Fireworks", desc = "Fireworks in your color going off behind your words, gold sunbursts at the corners. Confetti in the air.",
		look = "newyear", accent = "sapphire", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "fireworks", lights = "accent", glow = true, confetti = true } },
	{ key = "bubbly", name = "Bubbly", desc = "Gold tinsel and curled ribbon, two glasses raised in each top corner, bubbles rising behind.",
		look = "newyear", accent = "gold", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "champagne", glow = true, confetti = true } },
	{ key = "countdown", name = "Countdown", desc = "Crepe paper swags, streamers and balloons, a mirror ball in each top corner.",
		look = "newyear", accent = "amethyst", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1, options = { style = "party", ball = "mixed", glow = true, confetti = true } },
	{ key = "heritage", name = "Heritage", desc = "The bronze frame you know from the login screen.",
		look = "heritage", accent = "gold", bar = "auto", slot = "band", health = "game", font = "friz", options = { color = "game" } },
	{ key = "royal", name = "Royal", desc = "The login screen's frame in polished crimson.",
		look = "heritage", accent = "crimson", bar = "auto", slot = "band", health = "class", font = "friz", options = { shine = 75, frame = "bold" } },
	-- With a ramp.
	{ key = "rainbowroad", name = "Rainbow Road", desc = "Glowing glass tiles in every color of the rainbow, laid over the stars.",
		look = "road", accent = "gradient", gradient = "rainbow", spread = "along", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "aurora", name = "Aurora", desc = "Frosted glass lit by the northern lights.",
		look = "clear", accent = "gradient", gradient = "aurora", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1,
		strength = 72 },   -- higher than its look's: a ramp behind glass makes text harder to read
	{ key = "dusk", name = "Dusk", desc = "Forged steel in the colors of a sunset, with rounded bars.",
		look = "forged", accent = "gradient", gradient = "dusk", bar = "classic", slot = "band", health = "class", text = "shadow", textStrength = 1 },
	{ key = "forgefire", name = "Forgefire", desc = "Riveted steel trimmed in gold running to red on every piece.",
		look = "riveted", accent = "gradient", gradient = "molten", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "felfire", name = "Felfire", desc = "Black hide glowing at its edges in fel green flaring to yellow.",
		look = "stitched", accent = "gradient", gradient = "fel", bar = "auto", slot = "auto", health = "accent", text = "shadow", textStrength = 1,
		options = { leather = "seared" } },
	{ key = "spellglass", name = "Spellglass", desc = "Glass in a steel rim, lit from frost blue to rose.",
		look = "steel", accent = "gradient", gradient = "arcane", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1,
		strength = 72 },   -- as for Aurora
}
local PRESET = {}
for _, preset in ipairs(Theme.PRESETS) do PRESET[preset.key] = preset end
local PARTS = { "look", "accent", "bar", "slot", "ground", "health", "gradient", "font", "text", "textStrength", "frames", "plates" }

-- The Background and Icon wells settings (in percent) that suit a look, or nil: `strength` and `wells` in UI.LookMeta.
-- Picking a preset sets them, or the preset's `strength` and `wells` if it has them. Changing them later doesn't count
-- as leaving the preset (Theme.PresetWorn ignores them).
local function Best(look, what)
	return Shy.UI and Shy.UI.LookSays and Shy.UI.LookSays(what, look) or nil
end
function Theme.BestStrength(look) return Best(look or Theme.Look(), "strength") end
function Theme.BestWells(look) return Best(look or Theme.Look(), "wells") end

-- Every option of the preset's look: the preset's values, defaults for the rest.
local function PresetOptions(preset)
	local out = {}
	for _, o in ipairs(Theme.LookOptions(preset.look)) do
		local value = preset.options and preset.options[o.key]
		if value == nil then value = o.default end
		out[o.key] = value
	end
	return out
end

function Theme.PresetParts(key)
	local preset = PRESET[key]
	if not preset then return nil end
	local parts = {}
	for _, part in ipairs(PARTS) do parts[part] = preset[part] end
	parts.font = parts.font or Theme.FONT
	parts.text = parts.text or false        -- false: the look's effect
	parts.textStrength = parts.textStrength or 0
	for _, kind in ipairs(Theme.STYLE_KINDS) do parts[kind] = parts[kind] or false end
	parts.options = PresetOptions(preset)
	return parts
end

-- nil for a preset that uses your class color.
function Theme.PresetAccent(key)
	local preset = PRESET[key]
	if not preset then return nil end
	local ramp = preset.accent == "gradient" and GRADIENT[preset.gradient]
	if ramp then return Theme.HueColor(Grad.Key(ramp.ramp)) end
	return PresetColor(preset.accent)
end

-- Your current theme as a preset's parts.
local function Worn()
	return { look = Theme.Look(), accent = Theme.Pick(), bar = Shy.Skin.Bar(), slot = Shy.Slot.Style(), ground = Shy.Slot.Ground(),
		health = Shy.Skin.HealthColor(),
		gradient = Theme.GradientPick(), font = Theme.Font(), text = Theme.TextChosen() or false, textStrength = Theme.TextStrength(),
		frames = Theme.StyleKey("frames") or false, plates = Theme.StyleKey("plates") or false }
end

-- parts (optional): compares these instead of your theme. These may be left out, and your current value is used:
-- options, font, text, textStrength, ground, frames and plates. What a preset leaves out counts as its default.
function Theme.PresetWorn(parts)
	parts = parts or Worn()
	for _, preset in ipairs(Theme.PRESETS) do
		local all = true
		for _, part in ipairs(PARTS) do
			local have, want = parts[part], preset[part]
			if part == "font" then have, want = have or Theme.Font(), want or Theme.FONT end
			if part == "text" then
				if have == nil then have = Theme.TextChosen() or false end
				want = want or false
			end
			if part == "textStrength" then have, want = have or Theme.TextStrength(), want or 0 end
			if part == "ground" then have, want = have or Shy.Slot.Ground(), want or "auto" end
			if part == "frames" or part == "plates" then
				if have == nil then have = Theme.StyleKey(part) or false end
				want = want or false
			end
			if have ~= want then
				all = false
				break
			end
		end
		if all then
			for key, value in pairs(PresetOptions(preset)) do
				local now = parts.options and parts.options[key]
				if now == nil then now = Theme.LookOption(preset.look, key) end
				if now ~= value then
					all = false
					break
				end
			end
		end
		if all then return preset.key end
	end
	return "own"
end

-- Sets the preset a new profile starts with. Returns false, and does nothing, if a look was ever picked.
Theme.STARTER = "forever"
function Theme.Starter()
	if Theme.LookChosen() then return false end
	Theme.SetPreset(Theme.STARTER)
	return true
end

-- How many points larger unit frames draw names: the look's `names`, else 1. ShyFrames' Name size setting can override
-- it.
function Theme.NameBoost()
	return Shy.UI and Shy.UI.LookSays and Shy.UI.LookSays("names") or 1
end

-- Forgets the cached colors and anchors, so every region is set again. Another look may have changed a region's art
-- while our cache still has its old colors.
local Afresh = {}   -- also used below as the empty list
function Afresh.All()
	for region, w in pairs(worn) do
		region.shyK0, region.shyK1 = nil, nil
		if w.ramped then w.cut = nil end
		for _, t in ipairs(sliced[region] or Afresh) do
			t.shyK0, t.shyK1, t.shyX0, t.shyX1, t.shyOn, t.shyAlpha = nil, nil, nil, nil, nil, nil
		end
	end
end
local function Wear(preset)
	Afresh.All()
	for k, value in pairs(PresetOptions(preset)) do KeepOption(preset.look, k, value) end
	Theme.SetLook(preset.look)
	if preset.gradient then Theme.SetGradientPick(preset.gradient, preset.spread) else Theme.SetPick(preset.accent) end
	Shy.Skin.SetBar(preset.bar)
	Shy.Slot.SetStyle(preset.slot)
	Shy.Slot.SetGround(preset.ground or "auto")
	Shy.Skin.SetHealthColor(preset.health)
	Theme.SetFont(preset.font or Theme.FONT)
	for _, kind in ipairs(Theme.STYLE_KINDS) do Theme.SetStyle(kind, preset[kind]) end
	core.db.theme.textStrength = (preset.textStrength or 0) > 0 and preset.textStrength or nil
	Theme.SetTextEffect(preset.text)   -- nil: the look's
	local strength = preset.strength or Theme.BestStrength(preset.look)
	if strength then Theme.SetStrength(strength) end
	local wells = preset.wells or Theme.BestWells(preset.look)
	if wells and Shy.Slot and Shy.Slot.SetWellArt then Shy.Slot.SetWellArt(wells) end
end
function Theme.SetPreset(key)
	local preset = PRESET[key]
	if preset then Theme.Batch(Wear, preset) end
end

-- The font
--
-- The fonts below only have Latin letters. Russian uses `russian`, or the rounded font without one. Korean and Chinese
-- use the game's (see UI.TitleFont).
--   least   smallest size in units at which it's readable. Smaller text uses `pair`, or Theme.FONT without one
--   ink     how far the middle of its capitals is below the middle of the line, as a share of the size. UI.TitleLift
--           raises centered text by it. From the file's hhea metrics:
--           (ascender - cap height / 2) / (ascender + descender) - 0.5. Not known for the game's two fonts: 0
Theme.FONT = "lilita"
Theme.FONTS = {
	{ key = "lilita", name = "Lilita One", file = Shy.FONT, ink = 0.001 },
	{ key = "bangers", name = "Bangers", file = Shy.MEDIA .. "Bangers.ttf", least = 14, ink = -0.018 },
	{ key = "stencil", name = "Saira Stencil", file = Shy.MEDIA .. "SairaStencilOne.ttf", least = 12, ink = 0.003 },
	{ key = "staatliches", name = "Staatliches", file = Shy.MEDIA .. "Staatliches.ttf", least = 13, ink = -0.018 },
	{ key = "rocker", name = "New Rocker", file = Shy.MEDIA .. "NewRocker.ttf", least = 13, ink = -0.031 },
	{ key = "rye", name = "Rye", file = Shy.MEDIA .. "Rye.ttf", least = 13, ink = -0.014 },
	{ key = "friz", name = "Friz Quadrata", file = "Fonts\\FRIZQT__.TTF", russian = "Fonts\\FRIZQT___CYR.TTF" },
	{ key = "morpheus", name = "Morpheus", file = "Fonts\\MORPHEUS.ttf", russian = "Fonts\\MORPHEUS_CYR.ttf", least = 14, pair = "friz" },
}
local FONT = {}
for _, f in ipairs(Theme.FONTS) do FONT[f.key] = f end
local previewing   -- the previewed font's key, nil without a preview

function Theme.Font()
	local db = core.db and core.db.theme
	local key = db and db.font
	return FONT[key] and key or Theme.FONT
end

function Theme.FontShown()
	return previewing or Theme.Font()
end

-- The `ink` of the font on screen, or of its `pair` if `size` is below its `least`.
function Theme.FontInk(size)
	local f = FONT[Theme.FontShown()] or FONT[Theme.FONT]
	if size and f.least and size < f.least then f = FONT[f.pair or Theme.FONT] end
	return f.ink or 0
end

-- Returns two shares of the font size: the baseline's distance from the top of the line, and the capitals' height.
-- file: a font file instead of the one on screen. Without metrics in Shy.Faces it returns Lilita One's.
local LINE_KNOWN = { base = 0.923 / (0.923 + 0.220), cap = 0.701 }
local fontLineByFile = {}
function Theme.FontLine(size, file)
	if not file then
		local f = FONT[Theme.FontShown()] or FONT[Theme.FONT]
		if size and f.least and size < f.least then f = FONT[f.pair or Theme.FONT] end
		file = f.file
	end
	local cached = fontLineByFile[file]
	if cached then return cached[1], cached[2] end
	local m = Shy.Faces and type(file) == "string" and Shy.Faces[(file:lower():match("[^\\/]+$"))]
	if not m then return LINE_KNOWN.base, LINE_KNOWN.cap end
	local base, cap = m.up / (m.up + m.down), m.cap / 1000
	fontLineByFile[file] = { base, cap }
	return base, cap
end

-- Returns { roman, russian } and the font's key. That's the `pair` if `size` is below the font's `least`.
function Theme.FontFiles(key, size)
	local f = FONT[key or Theme.FontShown()] or FONT[Theme.FONT]
	if size and f.least and size < f.least then f = FONT[f.pair or Theme.FONT] end
	local files = f.files
	if not files then
		files = { roman = f.file, russian = f.russian or Shy.FONT_ROUNDED }
		f.files = files
	end
	return files, f.key
end

-- Every string in the theme's font -> { size, flags, object, owed }. owed: its font changed while it was off limits.
local faced = setmetatable({}, { __mode = "k" })
local Effect = {}   -- see "The text effect" below

-- SetFontObject also changes the alignment, color and shadow, so put those back.
local function Dress(fs, object)
	local h, v = fs:GetJustifyH(), fs:GetJustifyV()
	local r, g, b, a = fs:GetTextColor()
	local sx, sy = fs:GetShadowOffset()
	local sr, sg, sb, sa = fs:GetShadowColor()
	fs:SetFontObject(object)
	if type(h) == "string" then fs:SetJustifyH(h) end
	if type(v) == "string" then fs:SetJustifyV(v) end
	if type(r) == "number" and type(g) == "number" and type(b) == "number" then fs:SetTextColor(r, g, b, a) end
	if type(sx) == "number" and type(sy) == "number" then fs:SetShadowOffset(sx, sy) end
	if type(sr) == "number" and type(sg) == "number" and type(sb) == "number" then fs:SetShadowColor(sr, sg, sb, sa) end
end

-- Sets a string in the theme's font and updates it when the font changes. key: always use that font. Returns fs.
function Theme.Face(fs, size, flags, key)
	local f = not key and faced[fs]
	if f and f.size == size and f.flags == flags and not f.owed then
		-- It already has this font. The object can differ from TitleFont's because the effect may have outlined it.
		local l = Effect.lettered[fs]
		local worn = fs:GetFontObject()
		if l and worn == f.object and l.fontFor == worn then return fs end
	end
	local object = Shy.UI.TitleFont(size, flags, key)
	Dress(fs, object)
	if key then
		faced[fs] = nil
	elseif f then
		f.size, f.flags, f.object = size, flags, object
	else
		faced[fs] = { size = size, flags = flags, object = object }
	end
	Effect.Mark(fs, true)
	return fs
end

-- For a string that got UI.TitleFont's object through SetFontObject: updates it from now on. Does nothing for a string
-- with any other font.
function Theme.Follow(fs)
	local made = fs and Shy.UI.TitleFontMade(fs:GetFontObject())
	if made then
		faced[fs] = { size = made.size, flags = made.flags, object = fs:GetFontObject() }
		Effect.Mark(fs, false)
	end
end

-- Gives a string the font on screen now. If its owner set another font, stop updating it. A string on an aura button
-- in combat has to wait (Effect.Shut).
function Effect.Reface(fs, f)
	local l = Effect.lettered[fs]
	if l and l.sealed and Effect.Shut(fs, l) then
		f.owed = true
	elseif fs:GetFontObject() ~= f.object then
		faced[fs] = nil
	else
		f.owed = nil
		f.object = Shy.UI.TitleFont(f.size, f.flags)
		Dress(fs, f.object)
	end
end
function Reface()
	for fs, f in pairs(faced) do Effect.Reface(fs, f) end
end
local function Refont()
	Reface()
	Effect.All()   -- the outline is part of the font object, so it has to be set again
	Shy:Fire("SHY_FONT", Theme.FontShown())
end

-- Also ends a preview.
function Theme.SetFont(key)
	if not FONT[key] then key = Theme.FONT end
	local was = Theme.FontShown()
	core.db.theme.font = key ~= Theme.FONT and key or nil
	previewing = nil
	if Theme.FontShown() == was then return end
	if batch then
		batch.font = true
		Theme.Later("SHY_FONT", Theme.FontShown())
		return
	end
	Refont()
	TellTheme()
end

function Theme.PreviewFont(key)
	local was = Theme.FontShown()
	previewing = FONT[key] and key or nil
	if Theme.FontShown() ~= was then Refont() end
end

-- The text effect
--
-- Plain, a shadow or an outline, for every string set through Theme.Face, Theme.Follow or Theme.Letter.
--   Shadow    1 to 2 units, black under light text, soft white under dark text.
--   Outline   The game's OUTLINE flag is always black, so only light text in the title font gets it, and dark text gets
--             a shadow. Light captions (Theme.Letter with a ground) in another font, from COPY_LEAST units up, are
--             outlined with four black copies of the string, a pixel off on each diagonal. At most Effect.MAX strings.
-- Two exceptions: dark text on a ground is always plain, and controls (Theme.Letter without a ground) never get more
-- than a shadow.
-- The effect is applied a frame after a string is set, and again after its owner changes it, so it always replaces a
-- shadow the owner sets.
Theme.TEXT = "shadow"
Theme.TEXTS = {
	{ key = "plain", name = "Plain" },
	{ key = "shadow", name = "Shadow" },
	{ key = "outline", name = "Outline" },
}
Effect.MAX = 256
Effect.COPY_LEAST = 14   -- below this size the copies look blurry
Effect.rank = {}         -- effect -> 1 to 3, weakest first
for i, t in ipairs(Theme.TEXTS) do Effect.rank[t.key] = i end
Effect.lettered = setmetatable({}, { __mode = "k" })   -- font string -> { own, least, ground, copies, hooked }
Effect.shades = setmetatable({}, { __mode = "k" })     -- font string -> its shadow function (Theme.ShadeOn)
Effect.byLook = {}   -- look -> its default effect
Effect.copied = 0    -- how many strings have copies
Effect.dirty = {}    -- strings to update next frame
Effect.DIAGONALS = { { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }
-- Hooked methods: after SYNC the copies are updated at once, after AGAIN the effect is applied again.
Effect.SYNC = { "SetText", "SetFormattedText", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetAlpha", "Show", "Hide", "SetShown" }
Effect.AGAIN = { "SetTextColor", "SetFontObject", "SetFont", "SetShadowOffset", "SetShadowColor" }

function Theme.TextChosen()
	local db = core.db and core.db.theme
	return db and Effect.rank[db.text] and db.text or nil
end

function Theme.TextEffect()
	return Effect.preview or Theme.TextChosen() or Effect.byLook[Theme.Look()] or Theme.TEXT
end

-- 0 is a shadow of 1 unit, 1 is 2 units.
function Theme.TextStrength()
	local db = core.db and core.db.theme
	local v = db and tonumber(db.textStrength)
	return v and max(0, min(1, v)) or 0
end

-- Sets a look's default effect (UI.LookKind's `text`).
function Theme.SetLookText(look, key)
	Effect.byLook[look] = Effect.rank[key] and key or nil
end

-- Light text gets a dark shadow, dark text a light one. Only near-black text counts as dark: under a purple or blue
-- item name, a pale shadow looks like a second copy of the text.
Effect.DARK = 0.06   -- linear luminance
function Effect.Light(fs)
	local r, g, b = fs:GetTextColor()
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or type(r) ~= "number" then return true end
	return Luminance(r, g, b) > Effect.DARK
end

Effect.outlined = {}   -- font flags -> the same with OUTLINE added
function Effect.Outlined(flags)
	flags = flags or ""
	local done = Effect.outlined[flags]
	if done then return done end
	done = flags
	if not flags:find("OUTLINE", 1, true) then done = flags == "" and "OUTLINE" or flags .. ", OUTLINE" end
	Effect.outlined[flags] = done
	return done
end

-- Makes the outline copies match their string. A secret text can't be copied, so they're hidden then.
function Effect.Sync(fs)
	local l = Effect.lettered[fs]
	local copies = l and l.copies
	if not (copies and copies.on) then return end
	local object = fs:GetFontObject()
	local file, size, flags = fs:GetFont()
	local h, v = fs:GetJustifyH(), fs:GetJustifyV()
	local text = fs:GetText()
	local shown = fs:IsShown() and not issecretvalue(text)
	for _, c in ipairs(copies) do
		if object then c:SetFontObject(object) elseif type(file) == "string" then c:SetFont(file, size, flags) end
		if type(h) == "string" then c:SetJustifyH(h) end
		if type(v) == "string" then c:SetJustifyV(v) end
		c:SetWordWrap(fs:CanWordWrap() and true or false)
		c:SetTextColor(copies.ink, copies.ink, copies.ink, 1)
		c:SetShadowOffset(0, 0)
		c:SetText(shown and text or "")
		c:SetAlpha(fs:GetAlpha())
		c:SetShown(shown)
	end
end

-- ink: 0 for black copies, 1 for white.
function Effect.Copy(fs, l, ink)
	local copies = l.copies
	if not copies then
		copies = {}
		local parent = fs:GetParent()
		local layer, sub = fs:GetDrawLayer()
		layer = type(layer) == "string" and layer or "OVERLAY"
		sub = type(sub) == "number" and sub or 0
		for i = 1, #Effect.DIAGONALS do
			local c = parent:CreateFontString(nil, layer)
			c:SetDrawLayer(layer, max(-8, sub - 1))
			copies[i] = c
		end
		l.copies = copies
		Effect.copied = Effect.copied + 1
	end
	copies.on, copies.ink = true, ink
	local per = Shy.Per(fs)
	local px = per and 1 / per or 1
	for i, c in ipairs(copies) do
		local d = Effect.DIAGONALS[i]
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", fs, "TOPLEFT", d[1] * px, d[2] * px)
		c:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", d[1] * px, d[2] * px)
	end
	Effect.Sync(fs)
end

function Effect.Uncopy(l)
	local copies = l.copies
	if not (copies and copies.on) then return end
	copies.on = false
	for _, c in ipairs(copies) do c:Hide() end
end

function Effect.Size(fs)
	local f = faced[fs]
	if f then return f.size end
	local _, size = fs:GetFont()
	return type(size) == "number" and not issecretvalue(size) and size or 0
end

-- Returns the effect a string should have, whether its text is light, and whether to use the font's OUTLINE flag.
function Effect.Worn(fs, l)
	if l.plain then return "plain", Effect.Light(fs), false end   -- Theme.HoldPlain
	local effect = Theme.TextEffect()
	if l.control then effect = (effect ~= "plain" or l.least) and "shadow" or "plain" end
	if not l.control and l.least and Effect.rank[l.least] > Effect.rank[effect] then effect = l.least end
	local light = Effect.Light(fs)
	-- Dark text on a caption already reads (Theme.FaceFor), and an effect would only make it look thick.
	if l.ground and not light then effect = "plain" end
	return effect, light, effect == "outline" and light and faced[fs] ~= nil
end

local function Letter(fs, l)
	local effect, light, native = Effect.Worn(fs, l)
	l.light = light
	local f = faced[fs]
	-- TitleFont builds a name to look the font up by, so only call it when something changed.
	if f and fs:GetFontObject() == f.object and (l.fontFor ~= f.object or l.native ~= native) then
		local want = Shy.UI.TitleFont(f.size, native and Effect.Outlined(f.flags) or f.flags)
		if want ~= f.object then
			f.object = want
			Dress(fs, want)
		end
		l.fontFor, l.native = f.object, native
	end
	-- An outline that can't use the flag or copies becomes a shadow.
	local copied = effect == "outline" and not native and l.own and l.ground ~= nil and Effect.Size(fs) >= Effect.COPY_LEAST
		and (l.copies ~= nil or Effect.copied < Effect.MAX)
	if effect == "outline" and not native and not copied then effect = "shadow" end
	local shade = effect == "shadow" and Effect.shades[fs]
	if shade then
		local dx, dy, r, g, b, a = shade(fs, Theme.TextStrength())
		fs:SetShadowOffset(dx, dy)
		fs:SetShadowColor(r, g, b, a)
	elseif effect == "shadow" then
		local o = 1 + Theme.TextStrength()
		fs:SetShadowOffset(o, -o)
		if light then fs:SetShadowColor(0, 0, 0, 1) else fs:SetShadowColor(1, 1, 1, 0.5) end
	else
		fs:SetShadowOffset(0, 0)
		fs:SetShadowColor(0, 0, 0, 0)
	end
	if copied then Effect.Copy(fs, l, light and 0 or 1) else Effect.Uncopy(l) end
end

-- Strings on frames the game shows with a secret value, such as aura buttons, can't be changed while auras are secret.
-- They're updated once auras aren't secret any more (Held.Then).
Effect.later = setmetatable({}, { __mode = "k" })
function Effect.Shut(fs, l)
	if not (l.sealed and C_Secrets.ShouldAurasBeSecret()) then return false end
	Effect.later[fs] = true
	Held.Wait()
	return true
end
Held.Then[#Held.Then + 1] = function()
	for fs in pairs(Effect.later) do
		Effect.later[fs] = nil
		local f = faced[fs]
		if f and f.owed then Effect.Reface(fs, f) end
		Effect.Apply(fs)
	end
end

function Effect.Apply(fs)
	local l = Effect.lettered[fs]
	if not l or (l.sealed and Effect.Shut(fs, l)) then return end
	-- A hooked string queues itself again if it changes later, so an update already queued isn't needed.
	if l.hooked then Effect.dirty[fs] = nil end
	Effect.busy = true   -- the hooks ignore our calls
	local ok, err = pcall(Letter, fs, l)
	Effect.busy = false
	if not ok then geterrorhandler()(err) end
end

-- Hidden strings are updated when they show. They wait on their nearest hidden ancestor, so a hidden window needs one
-- Shy.WhenSeen, not one per string.
--   Effect.Unseen(fs, l, mode)   true if the string now waits, false if it's visible and can be updated now.
--                                mode: "again" updates it only if needed (Effect.Again), "all" always.
Effect.unseen = setmetatable({}, { __mode = "k" })   -- hidden ancestor -> weak list of waiting strings
Effect.lists = {}       -- empty lists to reuse
Effect.LISTS = 64       -- most empty lists to keep
Effect.LIST_MT = { __mode = "v" }
Effect.visAt = nil      -- GetTime() of the two caches below, which last one frame
Effect.vis = setmetatable({}, { __mode = "k" })    -- frame -> visible
Effect.shut = setmetatable({}, { __mode = "k" })   -- frame -> its nearest hidden ancestor, or false
-- hidden: auras are secret now, so calls on a frame may fail.
local function HiddenAncestor(frame, hidden)
	local cached = Effect.shut[frame]
	if cached ~= nil then return cached or nil end
	local f = frame
	local found = nil
	while f do
		local shown
		if hidden then
			local ok, s = pcall(f.IsShown, f)
			if not ok then break end
			shown = s
		else
			shown = f:IsShown()
		end
		if issecretvalue(shown) then break end
		if not shown then
			found = f
			break
		end
		if hidden then
			local ok, up = pcall(f.GetParent, f)
			if not ok then break end
			f = up
		else
			f = f:GetParent()
		end
	end
	Effect.shut[frame] = found or false
	return found
end
function Effect.SeenOn(frame)
	local list = Effect.unseen[frame]
	if not list then return end
	Effect.unseen[frame] = nil
	Effect.visAt = nil
	local lettered = Effect.lettered
	for i = 1, #list do
		local fs = list[i]
		list[i] = nil
		local l = fs and lettered[fs]
		if l and l.waits and l.waitOn == frame then
			local mode = l.waits
			l.waits, l.waitOn = nil, nil
			if not Effect.Unseen(fs, l, mode) then
				if mode == "again" then Effect.Again(fs) else Effect.Apply(fs) end
			end
		end
	end
	if #Effect.lists < Effect.LISTS then Effect.lists[#Effect.lists + 1] = list end
end
function Effect.Unseen(fs, l, mode)
	local hidden = C_Secrets.ShouldAurasBeSecret()
	local was = l.waitOn
	if was and l.waits then
		local ok, shown = true, nil
		if hidden then ok, shown = pcall(was.IsShown, was) else shown = was:IsShown() end
		if ok and not issecretvalue(shown) and not shown then
			if mode == "all" then l.waits = "all" end
			return true
		end
		l.waits, l.waitOn = nil, nil
	end
	-- fs can also be a font object, like ObjectiveTrackerHeaderFont, which has no parent.
	if type(fs.GetParent) ~= "function" then return false end
	-- If GetParent fails, wait on the string itself.
	local frame
	if hidden then
		local ok, parent = pcall(fs.GetParent, fs)
		if ok then frame = parent end
	else
		frame = fs:GetParent()
	end
	if not frame then return Shy.WhenSeen(fs, fs, mode == "again" and Effect.Again or Effect.Apply) end
	local now = GetTime()
	if Effect.visAt ~= now then
		Effect.visAt = now
		wipe(Effect.vis)
		wipe(Effect.shut)
	end
	local vis = Effect.vis[frame]
	if vis == nil then
		local isVisible = frame.IsVisible
		if type(isVisible) ~= "function" then
			vis = true
		elseif hidden then
			local ok, v = pcall(isVisible, frame)
			if not ok then
				vis = "sealed"
			else
				vis = (issecretvalue(v) or v) and true or false
			end
		else
			local v = isVisible(frame)
			vis = (issecretvalue(v) or v) and true or false
		end
		Effect.vis[frame] = vis
	end
	if vis == "sealed" then return Shy.WhenSeen(fs, fs, mode == "again" and Effect.Again or Effect.Apply) end
	if vis then
		l.waits, l.waitOn = nil, nil
		if Effect.unseen[frame] then Effect.SeenOn(frame) end
		return false
	end
	local shut = HiddenAncestor(frame, hidden) or frame
	if not Shy.WhenSeen(shut, shut, Effect.SeenOn) then
		l.waits, l.waitOn = nil, nil
		if Effect.unseen[shut] then Effect.SeenOn(shut) end
		return false
	end
	mode = mode or "all"
	if l.waits and l.waitOn == shut then
		if mode == "all" then l.waits = "all" end
		return true
	end
	local list = Effect.unseen[shut]
	if not list then
		local n = #Effect.lists
		if n > 0 then
			list = Effect.lists[n]
			Effect.lists[n] = nil
		else
			list = setmetatable({}, Effect.LIST_MT)
		end
		Effect.unseen[shut] = list
	end
	list[#list + 1] = fs
	l.waits, l.waitOn = mode, shut
	return true
end

-- Updates every string. Visible ones are spread over frames by Shy.Turns, first in line because the background behind
-- them has already changed and they may be hard to read until then.
Effect.wore = {}   -- the effect, strength, look and font of the last Effect.All
function Effect.All()
	local w = Effect.wore
	w.effect, w.strength, w.look, w.font = Theme.TextEffect(), Theme.TextStrength(), Theme.Look(), Theme.FontShown()
	local first = Shy.Turns.RANK.first
	for fs, l in pairs(Effect.lettered) do
		if not (l.sealed and Effect.Shut(fs, l)) then
			if not Effect.Unseen(fs, l, "all") then Shy.Turns.Do(Effect.Apply, fs, first) end
		end
	end
end

-- Updates the queued strings next frame. Strings in the title font are updated even when hidden: the outlined font is
-- wider, and their owner may measure them. The two lists swap, so one can fill while the other is worked through.
Effect.spare = {}
Effect.Late = Shy.Clocked("theme: words lettered", function()
	Effect.waiting = false
	local list = Effect.dirty
	Effect.dirty, Effect.spare = Effect.spare, list
	local lettered = Effect.lettered
	for fs in pairs(list) do
		list[fs] = nil
		local l = lettered[fs]
		local shut = l and l.sealed and Effect.Shut(fs, l)
		if l and not shut and (faced[fs] or not Effect.Unseen(fs, l, "all")) then Effect.Apply(fs) end
	end
end)
function Effect.Soon(fs)
	Effect.dirty[fs] = true
	if Effect.waiting then return end
	Effect.waiting = true
	C_Timer.After(0, Effect.Late)
end

-- Replaces a method on our strings (never the game's) with one that also calls after(self). Strings with the same
-- original share one wrapper. Returns nil if there's no original: edit boxes lack some of these methods.
Effect.wraps = {}   -- name -> the method it wraps -> its wrapper
function Effect.Wrapper(name, original, after)
	if not original then return nil end
	local of = Effect.wraps[name]
	if not of then
		of = setmetatable({}, { __mode = "k" })
		Effect.wraps[name] = of
	end
	local wrapper = of[original]
	if not wrapper then
		wrapper = function(self, ...)
			local a, b = original(self, ...)
			if not Effect.busy then after(self) end
			return a, b
		end
		of[original] = wrapper
	end
	return wrapper
end
function Effect.Hook(fs, l)
	if l.hooked then return end
	l.hooked = true
	for _, name in ipairs(Effect.SYNC) do fs[name] = Effect.Wrapper(name, fs[name], Effect.Sync) end
	for _, name in ipairs(Effect.AGAIN) do
		fs[name] = Effect.Wrapper(name, fs[name], name == "SetTextColor" and Effect.Inked or Effect.Soon)
	end
end
-- After SetTextColor. The effect only depends on whether the text is light or dark.
function Effect.Inked(fs)
	local l = Effect.lettered[fs]
	if l and l.light ~= nil and Effect.Light(fs) == l.light then return end
	Effect.Soon(fs)
end

-- Gives a string the effect from the next frame. own: hook its methods, so it's updated when its owner changes it.
function Effect.Mark(fs, own)
	local l = Effect.lettered[fs]
	if not l then
		l = { sealed = Held.Sealed(fs), least = false, waits = false, waitOn = false, own = false }
		Effect.lettered[fs] = l
	end
	if own then l.own = true end
	if l.own then Effect.Hook(fs, l) end
	Effect.Soon(fs)
end

-- For ordinary text, such as a name, a number or a list row (UI.Words and UI.Text call it): at least a shadow, so it
-- reads on any look. Nothing is hooked, so text set every frame costs nothing extra. It's updated only when the theme
-- changes, not when its owner changes it. Returns fs.
function Theme.Wear(fs)
	Effect.Mark(fs, false)
	Effect.lettered[fs].least = "shadow"
	return fs
end

-- Gives one of our strings the effect now, and hooks it so it's updated when it changes. Returns fs. opts (optional):
--   ground   the color behind the text (a palette table or a function). Also colors the text to read on it
--            (Theme.OnColor). false: no ground any more, and the caller colors the text again.
--            nil: the text is a control's (a button, a dropdown). Its color is left alone and it's never outlined.
--   least    the weakest effect it may have, such as "shadow" on a see-through background. false: no minimum.
function Theme.Letter(fs, opts)
	Effect.Mark(fs, true)
	local l = Effect.lettered[fs]
	if opts and opts.least ~= nil then l.least = Effect.rank[opts.least] and opts.least or nil end
	l.control = not (opts and opts.ground ~= nil)
	if opts and opts.ground ~= nil then
		l.ground = opts.ground or nil
		local ground = l.ground
		if ground then
			Theme.Ink(fs, function()
				local r, g, b = Resolve(ground)
				return Theme.OnColor(r, g, b)
			end)
		end
	end
	Effect.Apply(fs)
	return fs
end

-- Applies the effect now instead of next frame. Call it before measuring a title: the outlined font is wider.
function Theme.LetterNow(fs)
	Effect.Apply(fs)
	return fs
end

-- Keeps the whole string plain while on is true, for search matches on badges (UI.Marks). Returns false if the string
-- has no effect from here, so its owner has to handle the shadow.
function Theme.HoldPlain(fs, on)
	local l = Effect.lettered[fs]
	if not l then return false end
	on = on and true or nil
	if l.plain ~= on then
		l.plain = on
		Effect.Apply(fs)
	end
	return true
end

-- Replaces the shadow of the Shadow effect, for text on a button.
--   shade(fs, strength) -> dx, dy, r, g, b, a   strength: Theme.TextStrength(). nil: the usual shadow again
function Theme.ShadeOn(fs, shade)
	Effect.shades[fs] = shade
	Effect.Mark(fs, true)
	Effect.Apply(fs)
end

-- key: nil for the look's default. Also ends a preview.
function Theme.SetTextEffect(key)
	core.db.theme.text = Effect.rank[key] and key or nil
	Effect.preview = nil
	if batch then return Theme.Touch() end   -- SHY_THEME at the end of the batch updates the strings
	Effect.All()
	TellTheme()
end

function Theme.PreviewTextEffect(key)
	Effect.preview = Effect.rank[key] and key or nil
	Effect.All()
end

-- v: 0 to 1. Text changes at once. SHY_THEME waits REST seconds, so dragging a slider doesn't fire it every step.
function Theme.SetTextStrength(v)
	v = max(0, min(1, tonumber(v) or 0))
	core.db.theme.textStrength = v > 0 and v or nil
	if batch then return Theme.Touch() end
	Effect.All()
	Effect.asked = (Effect.asked or 0) + 1
	local mine = Effect.asked
	C_Timer.After(REST, function()
		if mine == Effect.asked then TellTheme() end
	end)
end

-- After a color change only two kinds of string need an update: text that turned light or dark, and text with a
-- Theme.ShadeOn shadow. Hooked strings notice their color changes themselves. A new look, effect, strength or font
-- updates every string.
function Effect.Again(fs)
	local l = Effect.lettered[fs]
	if l and (Effect.shades[fs] or l.light == nil or Effect.Light(fs) ~= l.light) then Effect.Apply(fs) end
end
Shy:On("SHY_THEME", function()
	local w = Effect.wore
	if w.effect ~= Theme.TextEffect() or w.strength ~= Theme.TextStrength() or w.look ~= Theme.Look() or w.font ~= Theme.FontShown() then
		return Effect.All()
	end
	local shades, first = Effect.shades, Shy.Turns.RANK.first
	for fs, l in pairs(Effect.lettered) do
		if (shades[fs] or not l.hooked) and not (l.sealed and Effect.Shut(fs, l)) then
			if not Effect.Unseen(fs, l, "again") then Shy.Turns.Do(Effect.Again, fs, first) end
		end
	end
end)

-- Where a string's letters are
--
-- A string's box is wider than its letters. Measured in game, in every font above:
--   Outlined text has extra space for the outline, half on each side. Left-aligned text starts after that half.
--   A slanted font has 3 or 4 pixels extra on the right, where the last letter leans over.
-- So text centered by its box looks 1 to 2 pixels too far left. Use Theme.Centre to center it by its letters, and
-- Theme.Lead to line outlined text up with plain text.
--   Theme.Lead(fs) -> units       from the string's left edge to its first letter, 0 if it isn't outlined
Effect.rulers = setmetatable({}, { __mode = "k" })   -- parent -> a hidden string to measure with
Effect.ROOM = 8   -- how much wider than its text a string is made by Theme.Centre

function Effect.Plain(flags)
	local kept = {}
	for flag in (flags or ""):gmatch("[^,%s]+") do
		if not flag:find("OUTLINE", 1, true) then kept[#kept + 1] = flag end
	end
	return table.concat(kept, ", ")
end

function Theme.Lead(fs)
	local file, size, flags = fs:GetFont()
	if type(file) ~= "string" or issecretvalue(file) or type(size) ~= "number" or issecretvalue(size) then return 0 end
	flags = (type(flags) == "string" and not issecretvalue(flags)) and flags or ""
	-- The outline is applied a frame late, so ask whether it will have one.
	local l, f = Effect.lettered[fs], faced[fs]
	local outlined
	if l and f then
		local _, _, native = Effect.Worn(fs, l)
		outlined = native or (f.flags or ""):find("OUTLINE", 1, true) ~= nil
	else
		outlined = flags:find("OUTLINE", 1, true) ~= nil
	end
	if not outlined then return 0 end
	-- Measure on the same parent, since the scale changes the result.
	local parent = fs:GetParent()
	local ruler = Effect.rulers[parent]
	if not ruler then
		ruler = parent:CreateFontString(nil, "BACKGROUND")
		ruler:Hide()
		Effect.rulers[parent] = ruler
	end
	local plain = Effect.Plain(flags)
	ruler:SetFont(file, size, Effect.Outlined(plain))
	ruler:SetText("0")
	local with = ruler:GetStringWidth()
	ruler:SetFont(file, size, plain)
	local without = ruler:GetStringWidth()
	if type(with) ~= "number" or type(without) ~= "number" or issecretvalue(with) or issecretvalue(without) then return 0 end
	return max(0, (with - without) / 2)
end

-- Centering text on a point: a number in a ring, a letter on a mark.
--   Theme.Centre(fs, to, x, y, point, unasked)   centers the visible letters on the middle of `to` (or its `point`),
--                                moved by (x, y), and again when the text or font changes
--                                (it replaces the string's setters, see WRAPPED).
--                                unasked: use the screen's scale. For nameplates, where reading the scale isn't allowed
-- Horizontally: the letters' width, from where the first letter's box starts, less the empty space the font has beside
-- the first and last letter (Shy.Faces). Vertically: the middle of the digits if the text is all digits, else of the
-- capitals. Shadows aren't counted. Everything is measured on a separate hidden string, so this works on nameplates.
-- Text we can't read is centered by its box, corrected as if it were a digit.
local Seat = {
	seated = setmetatable({}, { __mode = "k" }),   -- font string -> { to, x, y, and what it was last placed with }
	kept = {}, count = 0, MOST = 600,              -- cached measurements by font, size, flags, scale and text
	faces = {},                                    -- font file -> its metrics from Shy.Faces, or false
	SLACK = 1,                                     -- how far outside the string (units) the game's result may be
	OFF = 0.25,                                    -- the most `mid` may be, as a share of the font size
	STAND = "8",                                   -- measured in place of text we can't read
	WRAPPED = { "SetText", "SetFormattedText", "SetFont", "SetFontObject" },
}

function Seat.Clear()
	Seat.kept, Seat.count = {}, 0
end

function Seat.Face(file)
	local face = Seat.faces[file]
	if face == nil then
		if not Shy.Faces then return nil end
		face = Shy.Faces[(file:lower():match("[^\\/]+$"))] or false
		Seat.faces[file] = face
	end
	return face or nil
end

function Seat.Number(v)
	return type(v) == "number" and not issecretvalue(v)
end

-- The hidden string to measure with, at the given effective scale.
function Seat.Ruler(scale)
	local ruler = Seat.ruler
	if not ruler then
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:SetSize(1, 1)
		frame:SetPoint("BOTTOMLEFT")
		frame:SetAlpha(0)
		ruler = frame:CreateFontString(nil, "BACKGROUND")
		ruler:SetPoint("BOTTOMLEFT")
		ruler:SetJustifyH("LEFT")
		ruler:SetWordWrap(false)
		Seat.ruler, Seat.frame = ruler, frame
		if Shy.Memory then Shy.Memory.Cache("letters seated", Seat.Clear, function() return Seat.count end) end
	end
	local base = UIParent:GetEffectiveScale()
	local want = (Seat.Number(base) and base > 0) and scale / base or 1
	if Seat.scaled ~= want then
		Seat.scaled = want
		Seat.frame:SetScale(want)
	end
	return ruler
end

-- A hidden string for measuring text, at the screen's scale. It's shared, so set its font before each use.
function Theme.Ruler()
	return Seat.Ruler(UIParent:GetEffectiveScale())
end

-- Returns where the letters are in their string, or nil if that can't be measured:
--   run    the letters' width
--   wide   the string's width
--   left   from the string's left edge to the first letter
--   mid    how far the middle of the line is above the middle of the string
--   told   true if left and mid come from the game, false if they're estimated
function Seat.Measure(file, size, flags, text, scale)
	local key = file .. "\n" .. size .. "\n" .. flags .. "\n" .. scale .. "\n" .. text
	local m = Seat.kept[key]
	if m ~= nil then return m or nil end
	if Seat.count >= Seat.MOST then Seat.Clear() end
	Seat.count = Seat.count + 1
	Seat.kept[key] = false
	local ruler = Seat.Ruler(scale)
	ruler:SetFont(file, size, flags)
	ruler:SetWidth(0)
	ruler:SetText(text)
	-- The extra space is only there once, so the text written twice is wider by exactly the letters' width.
	local once, twice = ruler:GetUnboundedStringWidthForText(text), ruler:GetUnboundedStringWidthForText(text .. text)
	if not Seat.Number(once) or not Seat.Number(twice) or twice <= once then
		ruler:SetText("")
		return nil
	end
	m = { run = twice - once, wide = once, left = 0, mid = 0, told = false }
	ruler:SetWidth(m.wide + Effect.ROOM)
	-- Ask the game for the first letter's box. Only for plain ASCII text without color codes or icons, and only trusted
	-- if the letters then fit in the string.
	if not Seat.mute and not text:find("[|\128-\255]") and ruler.CalculateScreenAreaFromCharacterSpan then
		local ok, areas = pcall(ruler.CalculateScreenAreaFromCharacterSpan, ruler, 1, 2)
		if not ok then
			Seat.mute = true   -- report the error once and stop asking
			geterrorhandler()(areas)
		elseif type(areas) == "table" and not issecretvalue(areas) then
			local a, tall = areas[1], ruler:GetStringHeight()
			if type(a) == "table" and Seat.Number(a.left) and Seat.Number(a.bottom) and Seat.Number(a.height) and Seat.Number(tall)
				and a.height > 0 and a.left >= -Seat.SLACK and a.left <= m.wide - m.run + Seat.SLACK then
				m.left, m.told = a.left, true
				-- The line is about in the middle of its string. An answer far from there doesn't fit this font size, and
				-- would put every number of this size too high or too low.
				local mid = a.bottom + a.height / 2 - tall / 2
				if math.abs(mid) <= size * Seat.OFF then m.mid = mid end
			end
		end
	end
	if not m.told and flags:find("OUTLINE", 1, true) then
		-- Half the space the outline adds.
		local with = ruler:GetUnboundedStringWidthForText("0")
		ruler:SetFont(file, size, Effect.Plain(flags))
		local without = ruler:GetUnboundedStringWidthForText("0")
		if Seat.Number(with) and Seat.Number(without) then m.left = max(0, (with - without) / 2) end
	end
	ruler:SetText("")
	Seat.kept[key] = m
	return m
end

-- Returns how far the middle of the visible letters is to the right of, and below, the middle of their boxes.
-- text: nil if it can't be read, then it counts as digits.
function Seat.Ink(file, size, text)
	local face = Seat.Face(file)
	if not face then return 0, 0 end
	local figures = not text or not text:find("%D")
	local under = ((face.up - face.down) / 2 - (figures and face.fig or face.cap) / 2) * size / 1000
	local across = 0
	if text and not text:find("|", 1, true) then
		local l, r = face.l[text:byte(1) - 32], face.r[text:byte(-1) - 32]
		if l and r then across = (l - r) / 2 * size / 1000 end
	end
	return across, under
end

-- Returns how far the top and bottom of the capitals are below the top of a one-line string. nil if it can't be
-- measured. For placing something around the letters: the string's box also has space for descenders.
function Theme.Capitals(fs)
	local file, size = fs:GetFont()
	local tall = fs:GetStringHeight()
	if type(file) ~= "string" or issecretvalue(file) or not Seat.Number(size) or size <= 0 or not Seat.Number(tall) then
		return nil
	end
	local face = Seat.Face(file)
	if not face then return nil end
	local _, under = Seat.Ink(file, size, "H")
	local middle, half = tall / 2 + under, face.cap * size / 2000
	return middle - half, middle + half
end

-- Where the visible letters are in a string, without reading its text. For placing a number at a bar's end, say.
--   Theme.InkIn(file, size, flags, scale, capitals) -> lead, trail, under, tall
--     capitals      measure capitals instead of digits
--     lead, trail   empty space left and right of the letters
--     under         how far their middle is below the middle of the line
--     tall          their height
-- Measured with the digit 8. tall is 0 if Shy.Faces doesn't have the font, and all four are 0 without a font.
function Theme.InkIn(file, size, flags, scale, capitals)
	if type(file) ~= "string" or issecretvalue(file) or not Seat.Number(size) or size <= 0 then return 0, 0, 0, 0 end
	flags = type(flags) == "string" and flags or ""
	if not Seat.Number(scale) or scale <= 0 then scale = UIParent:GetEffectiveScale() end
	scale = (Seat.Number(scale) and scale > 0) and floor(scale * 1000 + 0.5) / 1000 or 1
	local lead, trail, under, tall = 0, 0, 0, 0
	local m = Seat.Measure(file, size, flags, Seat.STAND, scale)
	if m then lead, trail, under = m.left, max(0, m.wide - m.left - m.run), -m.mid end
	local face = Seat.Face(file)
	if face then
		local ink = capitals and face.cap or face.fig
		under, tall = under + ((face.up - face.down) / 2 - ink / 2) * size / 1000, ink * size / 1000
		-- The empty space beside a digit is about the same for all of them. For letters it varies too much to use.
		if not capitals then
			local at = Seat.STAND:byte(1) - 32
			lead, trail = lead + (face.l[at] or 0) * size / 1000, trail + (face.r[at] or 0) * size / 1000
		end
	end
	return lead, trail, under, tall
end

-- Returns how far above a box's middle to pin a line's middle, so its digits (or `capitals`) look centered in the box.
--   room   the box's height
--   per    screen pixels per unit. With it everything lands on whole pixels, and an odd one goes below the digits
-- The game draws a line at a whole pixel size, with its baseline at the ascender's share of it, rounded, and one pixel
-- below the top of a string whose height comes from its text.
function Theme.InkRise(file, size, flags, scale, room, per, capitals)
	local _, _, under, tall = Theme.InkIn(file, size, flags, scale, capitals)
	if tall <= 0 then return 0 end
	if not Seat.Number(per) or per <= 0 then return under end
	local face = Seat.Face(file)
	local line = max(1, floor(size * per + 0.5))
	local base = floor(line * face.up / (face.up + face.down) + 0.5)
	local ink, box = max(1, floor(tall * per + 0.5)), max(1, floor(room * per + 0.5))
	local top = floor((box - ink) / 2) + ink - base   -- the line's top, below the box's
	-- What InkIn measured beyond the font file: where the game puts the line in its string.
	local off = under - ((face.up - face.down) / 2 - (capitals and face.cap or face.fig) / 2) * size / 1000
	return ((box - line) / 2 - top + 1) / per + off
end

function Seat.Place(fs, s)
	local text = fs:GetText()
	local file, size, flags = fs:GetFont()
	local read = text ~= nil and not issecretvalue(text)
	if read and type(text) ~= "string" then text = tostring(text) end
	if read and text == "" then return end
	local fonted = type(file) == "string" and not issecretvalue(file) and Seat.Number(size) and size > 0
	flags = (type(flags) == "string" and not issecretvalue(flags)) and flags or ""
	local scale = not s.unasked and fs:GetEffectiveScale()
	if not Seat.Number(scale) or scale <= 0 then scale = UIParent:GetEffectiveScale() end
	scale = (Seat.Number(scale) and scale > 0) and floor(scale * 1000 + 0.5) / 1000 or 1
	local to, x, y, point = s.to, s.x, s.y, s.point
	if read and fonted and s.text == text and s.file == file and s.size == size and s.flags == flags and s.scale == scale
		and s.at == to and s.ax == x and s.ay == y and s.on == point then
		return
	end
	s.text, s.file, s.size, s.flags, s.scale = read and text or nil, file, size, flags, scale
	s.at, s.ax, s.ay, s.on = to, x, y, point
	local m = fonted and Seat.Measure(file, size, flags, read and text or Seat.STAND, scale) or nil
	local across, under = 0, 0
	if fonted then across, under = Seat.Ink(file, size, read and text or nil) end
	fs:ClearAllPoints()
	if m and read then
		fs:SetJustifyH("LEFT")
		fs:SetWidth(m.wide + Effect.ROOM)
		fs:SetPoint("LEFT", to, point, x - (m.left + m.run / 2 + across), y + under - m.mid)
	else
		-- The text or font can't be read: center the box and correct it as for a digit.
		fs:SetWidth(0)
		fs:SetJustifyH("CENTER")
		fs:SetPoint("CENTER", to, point, x + (m and m.wide / 2 - (m.left + m.run / 2) or 0), y + under - (m and m.mid or 0))
	end
end

function Theme.Centre(fs, to, x, y, point, unasked)
	local s = Seat.seated[fs]
	if not s then
		s = {}
		Seat.seated[fs] = s
		for _, name in ipairs(Seat.WRAPPED) do
			local original = fs[name]
			fs[name] = function(self, ...)
				local a, b = original(self, ...)
				Seat.Place(self, s)
				return a, b
			end
		end
	end
	s.to, s.x, s.y, s.point, s.unasked = to, x or 0, y or 0, point or "CENTER", unasked
	Seat.Place(fs, s)
end

-- After the UI scale or screen size changes.
function Seat.All()
	for fs, s in pairs(Seat.seated) do
		s.scale = nil
		Seat.Place(fs, s)
	end
end
Seat.watch = CreateFrame("Frame")
Seat.watch:RegisterEvent("UI_SCALE_CHANGED")
Seat.watch:RegisterEvent("DISPLAY_SIZE_CHANGED")
Seat.watch:SetScript("OnEvent", Shy.Clocked("theme: words seated again", Seat.All))

-- For debugging: every font's measurements as text.
function Theme.LettersTold()
	local lines = { "face, size, flags, words: wide, run, left, mid (the game's answer or not), ink across, ink under" }
	local scale = UIParent:GetEffectiveScale()
	scale = (Seat.Number(scale) and scale > 0) and floor(scale * 1000 + 0.5) / 1000 or 1
	local files, seen = {}, {}
	local function Add(file)
		if type(file) == "string" and not seen[file] then
			seen[file] = true
			files[#files + 1] = file
		end
	end
	Add(Shy.FONT_ROUNDED)
	Add(Shy.FONT_TEXT)
	for _, f in ipairs(Theme.FONTS) do Add(f.file) end
	for _, file in ipairs(files) do
		for _, size in ipairs({ 10, 12, 19 }) do
			for _, flags in ipairs({ "", "OUTLINE" }) do
				for _, text in ipairs({ "1", "8", "25", "A" }) do
					local m = Seat.Measure(file, size, flags, text, scale)
					local across, under = Seat.Ink(file, size, text)
					lines[#lines + 1] = ("%s, %d, %s, %s: "):format(file:match("[^\\/]+$"), size, flags == "" and "plain" or flags, text)
						.. (m and ("%.2f, %.2f, %.2f, %.2f (%s), %.2f, %.2f"):format(m.wide, m.run, m.left, m.mid,
							m.told and "told" or "not told", across, under) or "not measured")
				end
			end
		end
	end
	lines[#lines + 1] = ("scale %.3f, a pixel is %.4f units"):format(scale, PixelUtil.GetPixelToUIUnitFactor() / scale)
	return table.concat(lines, "\n")
end

-- Other ShyCore files need colors while loading, before saved settings and your class are known.
Compute(Chosen())

Shy:On("SHY_ADDON_LOADED", function(addon)
	if addon ~= core then return end
	-- Old settings, converted once per profile.
	-- The terminal look was called "matrix".
	core:Once("lookTerminal", function(db)
		local theme = type(db.theme) == "table" and db.theme
		if not theme then return end
		if theme.look == "matrix" then theme.look = "terminal" end
		local looks = type(theme.looks) == "table" and theme.looks
		if looks and looks.matrix then
			looks.terminal = looks.terminal or looks.matrix
			looks.matrix = nil
		end
	end)
	-- Window content had a separate Background setting. Keep the more see-through of the two.
	core:Once("oneBackground", function(db)
		local sheet = db.sheet
		db.sheet = nil
		if type(sheet) ~= "number" then return end
		local strength = type(db.strength) == "number" and db.strength or Theme.STRENGTH
		db.strength = max(0, min(100, min(strength, sheet)))
	end)
	-- The Retail preset used the native look in bronze. A profile that still matches it exactly gets the new one. Its
	-- Background only changes if it was never moved.
	core:Once("retailLook", function(db)
		local theme = type(db.theme) == "table" and db.theme
		local was, now = Theme.GAME_LOOK, PRESET.retail
		if not theme or theme.look ~= was or theme.frames ~= "retail" or theme.plates ~= "retail" then return end
		if theme.mode ~= "hue" or theme.preset ~= "bronze" or theme.gradient ~= nil or theme.font ~= "friz" then return end
		if theme.text ~= nil or theme.textStrength ~= nil or (type(theme.looks) == "table" and theme.looks[was] ~= nil) then return end
		if db.bar ~= nil or db.slotStyle ~= "band" or db.slotGround ~= nil or db.health ~= "game" then return end
		local h, s, l = ToHSL(PresetColor(now.accent))
		theme.look, theme.preset = now.look, now.accent
		theme.hue, theme.sat, theme.light = floor(h + 0.5) % 360, InRange(s, Theme.SAT_RANGE, Theme.SATURATION), InRange(l, Theme.LIGHT_RANGE, Theme.LIGHTNESS)
		local best = Theme.BestStrength(was)
		if best and db.strength == best then db.strength = Theme.BestStrength(now.look) or best end
	end)
	-- Retail and Classic couldn't be tinted. Turn the tint on if the profile's color isn't the preset's.
	core:Once("gameTint", function(db)
		local theme = type(db.theme) == "table" and db.theme
		local look = theme and theme.look
		if look ~= "retail" and look ~= "vanilla" then return end
		if theme.mode == "hue" and theme.preset == PRESET[look].accent and theme.gradient == nil then return end
		if type(theme.looks) ~= "table" then theme.looks = {} end
		if type(theme.looks[look]) ~= "table" then theme.looks[look] = {} end
		theme.looks[look].tint = true
		stamp = stamp + 1
	end)
	-- The Rainbow Road preset used the Eclipse look with the glass bevel and glass pane slots. A profile that still
	-- matches it exactly gets the new one. The Background setting, the layout and the ramp's flow stay as they are.
	core:Once("roadLook", function(db)
		local theme = type(db.theme) == "table" and db.theme
		if not theme or theme.look ~= "eclipse" or Theme.GradientKey(theme.gradient) ~= "rainbow" then return end
		if db.slotStyle ~= "trail" or db.slotGround ~= "road" or db.bar ~= nil or db.health ~= nil then return end
		if theme.text ~= "shadow" or theme.textStrength ~= 1 or theme.font ~= nil or theme.frames ~= nil or theme.plates ~= nil then return end
		local now = PRESET.rainbowroad
		theme.look, theme.gradient.spread = now.look, now.spread
		db.slotStyle, db.slotGround = nil, nil
	end)
	Theme.Apply()
end)
Shy:On("SHY_LOGIN", Theme.Apply)
