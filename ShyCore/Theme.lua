-- Shy.Theme: the accent color (class color or a picked hue), the palettes derived from it, and panel opacity.
--
--   Theme.Accent()               -> r, g, b
--   Theme.AccentSolid()          -> r, g, b (same color, not drawn in the ramp)
--   Theme.Set(mode, hue)         -- "class", or "hue" with 0-360; saved and applied at once
--   Theme.Mode()                 -> mode, hue as saved
--   Theme.HueColor(hue)          -> r, g, b of a picked hue
--   Theme.ClassRGB(class)        -> r, g, b of a class's color (a class token), asked of the game once; nil for none
--   Theme.Ramp(u)                -> r, g, b: deep shade (0), accent (0.5), light (1)
--   Theme.Combo(i, count)        -> r, g, b: i-th of count combo points, gold to crimson
--   Theme.Threat(margin)         -> r, g, b: threat held (1) through slipping (0.5) to lost (0); Theme.THREAT
--   Theme.Harm(kind)             -> r, g, b by debuff type ("Poison", "Curse", ...; red without one)
--   Theme.School(mask)           -> r, g, b by damage school mask (1 physical, 4 fire, ...)
--   Theme.Power(kind)            -> r, g, b by Enum.PowerType (0 mana, 1 rage, 3 energy)
--   Theme.Hex(color)             -> "rrggbb", for |cff escapes
--   Theme.Wrap(color, text)      -> the text in that color
--   Theme.Lc(r, g, b, r2, g2, b2) -> APCA lightness contrast of words (r, g, b) on (r2, g2, b2): about -108
--                                   to 106; |Lc| wants Theme.LC_BODY (75) for text, LC_LABEL (60) for labels
--   Theme.InkOn(r, g, b, lc)     -> r, g, b: the ink that reads on that color by APCA (a near-black of its hue
--                                   or a near-white of it, pushed to pure as far as `lc` needs)
--   Theme.OnColor(r, g, b)       -> Theme.InkOn at LC_LABEL
--   Theme.FaceFor(r, g, b, lc)   -> r, g, b: the color as a face for words: itself while an ink reads on it at
--                                   `lc` (LC_LABEL), else lighter or darker just far enough, its hue kept
--   Theme.Deep(r, g, b, lc)      -> r, g, b: the color as the ground white words stand on: itself while white
--                                   reads on it at `lc` (LC_BODY), else a deeper shade of it (a white's silver,
--                                   a yellow's gold)
--   Theme.Sink(r, g, b, t)       -> r, g, b: the color t (0 to 1) of the way to black, sinking as Theme.Deep's does
--   Theme.Veil(r, g, b, ir, ig, ib, lc) -> 0 to 1: how much of an ink laid over the color white words need to
--                                   read on it at `lc` (LC_BODY); 0 where they read already
--   Theme.AccentHolds()          -> whether words read on the accent itself (UI.colors.face is the accent)
--   Theme.Readable(r, g, b, sr, sg, sb, lc, ir, ig, ib) -> r, g, b: the color, drawn toward the surface's ink
--                                   (or toward `ir, ig, ib`, an ink already chosen for it) just far enough to
--                                   read at `lc`
--   Theme.Quiet(r, g, b, sr, sg, sb, least) -> r, g, b: the color a tad quieter on the surface: Theme.QUIET.keep of
--                                   its contrast (never under `least`), by lightness, its chroma held and eased
--   Theme.Vivid(r, g, b, sr, sg, sb, lc) -> r, g, b: the color kept a color where it must read at `lc` on the
--                                   surface: its hue made vivid, its lightness moved just far enough (a lit word
--                                   among white words; Theme.Readable would wash it to a near-white)
--   Theme.Chroma(r, g, b)        -> 0 to 1: how much color it carries (a pale tint little, unlike HSL saturation)
--   Theme.Contrast(r, g, b, r2, g2, b2) -> 1 to 21: the WCAG 2.x ratio (text wants 4.5)
--   Theme.Legible(r, g, b, sr, sg, sb, ratio) -> r, g, b: the color, drawn toward the surface's ink just
--                                   far enough to stand `ratio` apart from it
--   Theme.Kin(color, beside, accent) -> a function giving r, g, b: a look's own color (a paint, a rust, a lean)
--                                   moved with the accent; itself beside the accents it was drawn for (below)
--   Theme.PresetAccent(key)      -> r, g, b: the accent a preset wears (a ramp's key for a ramp), or nil
--   Theme.Gilt(accent, lean)     -> r, g, b: gilt, as it lies on dark leather, in the metal your color gilds in
--                                   (below). accent: a function giving r, g, b (Theme.Accent unless told); lean:
--                                   how far it follows it (1 unless told; 0 keeps the gold)
--   Theme.Rich(r, g, b, most, deepen) -> r, g, b: the color's strength held to `most` (OKLab chroma), its hue
--                                   kept, a little deeper for what it gave up (a wide surface in a vivid accent)
--   Theme.Wide(r, g, b)          -> r, g, b: a color a whole surface is dyed in (a leather, a body behind words),
--                                   held calmer than a button's fill: every look dyes its wide surfaces through it
--
-- Color tables change in place when the accent changes: keep the table, never copy its numbers.
--   Theme.ui     (Shy.UI.colors)     bg, bgHot, panel, row, rowEdge, fill, border, hot, text, dim, head, alert, onAlert,
--                                    quiet and quietAlert (the text and the gold a tad quieter on the panel, Theme.Quiet),
--                                    onAccent (the ink on a face in the accent), face and onFace (the accent
--                                    held where words read on it, Theme.FaceFor, and their ink), onFill (the ink on the fill:
--                                    a primary button's words, a checked box's mark), pick (a picked row) with
--                                    onPick and onPickDim (its text and quiet text, lifted to read), good, bad
--   Theme.skin   (Shy.Skin.colors)   metal, lit, inset, glyph, hover, on, panel, well, idle, strip, edge, text
--   Theme.light, Theme.icon          near-white highlight; the tint for addon icons
--   ui.track, ui.pressed, ui.worldInk   fixed: a bar's empty track, a row held down, words over the world
-- Fixed colors by meaning, each the one set the family paints that meaning in (keep the table, as above):
--   Theme.MARK           steel (skin.metal, so a look's own metal), graphite, white, slate: marks and pins
--   Theme.CLASSIFICATION elite, rare, rareelite, worldboss: a unit's rank
--   Theme.REACTION       hostile, neutral, friendly, tapped: how a unit stands toward you
--   Theme.SIGN           spirit, breath, sky, dead, trace: what a thing is known by wherever it shows
--   Theme.SWIPE          a cooldown's dark sweep, as the game's own
--   Theme.PLACES         a dungeon's or a raid's color and look, by instance map (Shy.Instances.Theme)
--   Theme.COMBO, THREAT, HARM, SCHOOL, POWER, TRAVEL, TRAVEL_STOPS, NOTE (each below)
--
-- A region colored through these follows the theme:
--   Theme.Paint(texture, color, alpha)     -- SetColorTexture
--   Theme.Tint(texture, color, alpha)      -- SetVertexColor
--   Theme.Ink(fontString, color, alpha)    -- SetTextColor
--   Theme.Scope(frame, r, g, b)            -- the frame's regions take the palette of that color instead (nil: the
--                                          -- theme's again); Theme.Scoped(frame) -> its r, g, b, or nil
--   Theme.Inks(frame, map)                 -- under the frame, a color table that `map` names wears the map's color
--                                          -- (nil: the theme's again)
-- color: a table above (by reference), any { r, g, b, a }, a function returning r, g, b, or plain numbers.
-- A later direct SetVertexColor/SetTextColor is detected and wins; a direct SetColorTexture can't be.
-- Art tinted in the accent while a ramp is worn takes it as a gradient across itself; art whose alpha an
-- animation runs (a breathing glow) shows that gradient as white, so mark it `texture.shyFlat = true` before
-- tinting it and it takes one color instead, the ramp's where it stands.
--
--   Theme.Icon(texture, path[, units])  -- shows <path>Mono tinted with the accent; an addon's mark (a.mark) from
--                                the size of it drawn for where it stands, a texel a pixel (units: the texture's
--                                size where it fills a frame; none: its own, set to the art's). Theme.Plain(texture)
--                                before such a texture shows anything else
--   Theme.MarkArt(path, units)   -- a mark as a menu row's picture
--   Theme.IconMarkup(path, size) -- the same as an inline |T...|t
--
-- Background: one setting for how see-through the ground behind words is, on every window and every piece on
-- screen (HUD boxes, the console, chat, the tracker). Only that ground follows it: headers, edges, a look's
-- frame and everything written stay solid. How dense the ground is at a setting is the look's to say (its
-- `density`, with its `shade`: UI.LookKind), read through UI.GroundAlpha alone; a look's `strength` (or a
-- preset's) is the setting it puts on as it goes on. The setting goes no lower than Theme.LEAST, where every look's
-- ground still shows.
--   Theme.Strength()             -> Theme.LEAST / 100 to 1, the setting (a ground is painted at UI.GroundAlpha)
--   Theme.SetStrength(percent)   -- 0 to 100; saved and applied at once
--   Theme.StrengthSoon(percent)  -- the same from a slider: applied once it rests (as Theme.SetSoon)
--   ui.hud                       -- the panel color at the setting: what a housing's fill is told, its alpha the
--                                -- look's ground once painted (UI.LookFillAlpha); a plain ground: UI.GroundColor
--   ui.hudStrip, skin.hudMetal   -- a piece's title strip and edge: solid, as a window's
--   Theme.TipStrength()          -> Theme.OVER to 1: tooltips and hovers carry text over text, so stay darker
--   ui.tip                       -- panel color at that opacity
--
-- The look: the make every housing on screen wears (UI.Panel and kit:Plate dress it; UI\Looks.lua, "The looks").
--   Theme.LOOKS                  -- "forged", "steel", "clear", "eclipse", "stitched", "riveted", in the order offered
--   Theme.Look()                 -> the look in use (Theme.LOOK_DEFAULT, "forged", unless another is saved)
--   Theme.GAME_LOOK              -- the game's own look ("native"): its windows, buttons and frames as it ships them
--   Theme.LookChosen()           -> the look as saved, or nil when none was ever picked
--   Theme.SetLook(look)          -- saved and applied at once
--   Theme.AddLook(look, options) -- a look of its own file (UI.LookKind): offered after these, its options kept
-- A look's options (UI.LookKind's `options`: { key, label, kind = "choice" | "switch" | "slider", choices | min, max,
-- step, default, desc }), saved per look in db.theme.looks; changing one dresses every housing again, live.
--   Theme.LookOptions(look)      -> its option list ({} for none)
--   Theme.LookOption(look, key)  -> the value worn (its default unless one was set)
--   Theme.SetLookOption(look, key, value)   -- saved and applied at once; nil: back to the default
--   Theme.LookStamp()            -> a number that changes whenever a look option does (housings dressed under an
--                                -- older stamp are dressed again)
--
-- Presets: a whole theme at once, its look, accent, bars' fill, slots' finish and health's color picked to go
-- together (the setup's theme section and the hub offer them). Nothing of a preset is kept but its parts: the
-- preset worn is the one whose parts are all worn now, else "own".
--   Theme.PRESETS                -- { key, name, desc, look, accent, bar, slot, health, gradient, options, house }; accent a
--                                -- Theme.Picks() value, bar a Skin.BARS key, slot a Slot.STYLES key ("auto": the look's
--                                -- own), gradient a Theme.GRADIENTS key (with accent "gradient"), nil for one color;
--                                -- options its look's options (the rest at their defaults); house the family's
--                                -- own, named by Shy.Brand; names: points larger unit frames draw names in it
--                                -- frames, plates: its unit frame and nameplate styles (Unit styles, below), or none
--   Theme.NameBoost()            -> those points for the theme worn (its preset's, else its look's)
--   Theme.AddStyle(kind, key, def), Theme.Style(kind), Theme.StyleKey(kind), Theme.SetStyle(kind, key)
--   Theme.StylePart(kind, part), Theme.StyleArt(kind, atlas), Theme.StyleWear(kind, root)   -- see Unit styles
--   Theme.PresetPicks()          -> the dropdown's items: every preset, then "Your own"
--   Theme.PresetWorn(parts)      -> the key of the preset `parts` (or what is worn now) matches, or "own"
--   Theme.PresetParts(key)       -> a copy of that preset's parts, nil for none
--   Theme.SetPreset(key)         -- puts every part on at once
--
-- The gradient: the accent as a ramp of colors instead of one ("The gradient" below).
--   Theme.Grad                   -- the ramp's model: Clean, Sample, Bends, Breaks, Add, Move, Remove, Reverse, Key
--   Theme.GRADIENTS              -- { key, name, desc, stops, spread }: the ramps offered, Rainbow Road first
--   Theme.Gradient()             -> the ramp in use (read only: Grad.Clean it to change it), or nil for one color
--   Theme.GradientPick()         -> the GRADIENTS key the ramp in use is, "own", or nil for one color
--   Theme.GradientKey(g)         -> the same for any ramp
--   Theme.SolidPick()            -> the one color picked under any ramp (Theme.Pick says "gradient" while one is worn)
--   Theme.SetGradient(g)         -- saved and applied at once; nil: one color again
--   Theme.SetGradientSoon(g)     -- the same from a drag: applied once it rests (as Theme.SetSoon)
--   Theme.SetGradientPick(key)   -- a GRADIENTS key, "kept" (the last ramp worn), or nil for one color
--   Theme.Stops()                -> the ramp in use, one color being a ramp of one stop
--   Theme.At(u)                  -> r, g, b of the ramp in use at u (0 to 1)
--
-- The font: the lettering of Shy's own words (titles, headers, tabs, buttons, labels), a part of the theme ("The
-- font" below). Names and numbers and running text (chat) keep their readable faces.
--   Theme.FONTS                  -- { key, name, desc, file, russian, least, pair }: the fonts offered, Lilita One
--                                -- (Theme.FONT) first; under `least` units a face cramps and its `pair` (the
--                                -- default unless named) sets the words instead
--   Theme.Font()                 -> the key worn; Theme.FontShown() -> the one on screen (a preview's, else that)
--   Theme.FontLine(size, file)   -> base, cap: the baseline's share of a line down from its top and the capitals'
--                                -- height, as shares of the size, for the font on screen (or the face of `file`)
--   Theme.FontFiles(key, size)   -> { roman, russian }, key: the files by alphabet of the face words of that size are
--                                -- set in (nil key: the font on screen; nil size: the font itself)
--   Theme.SetFont(key)           -- saved and applied at once: every string set through Theme.Face changes font
--   Theme.PreviewFont(key)       -- everything on screen in `key` for now, nothing saved; nil: the worn one again
--   Theme.Face(fs, size, flags, key)  -- UI.TitleFace: sets Shy's own words in the theme's font and keeps them in
--                                -- it (keeping the string's alignment, color and shadow); with `key`, that font for good
--   Theme.Follow(fs)             -- a string given UI.TitleFont's object another way follows the font from now on
-- A preset's `font` is a Theme.FONTS key; none means Theme.FONT.
--
-- The text effect: what Shy's own words wear to stand off their ground ("The text effect" below).
--   Theme.TEXTS                  -- { key, name, desc }: "plain", "shadow" (Theme.TEXT, the default), "outline"
--   Theme.TextEffect()           -> the effect on screen (a preview's, the one picked, the look's own, or a shadow)
--   Theme.TextChosen()           -> the one picked, or nil (the look's own: UI.LookKind's `text`)
--   Theme.SetTextEffect(key)     -- saved and worn at once; nil: the look's own
--   Theme.PreviewTextEffect(key) -- worn for now, nothing saved; nil: the one worn again
--   Theme.TextStrength()         -> 0 to 1, how deep a shadow is (1 to 2 units); Theme.SetTextStrength(v)
--   Theme.Letter(fs, opts)       -- UI.Letter: a string of Shy's own not set through Theme.Face wears it too;
--                                -- opts.least (an effect worn at the least), opts.ground (the color it stands on:
--                                -- its ink the readable one on it); false lets either go
--   Theme.HoldPlain(fs, on)     -- plain words whatever the effect, while on (found words on badges); false: a
--                                -- string that wears no effect
--   Theme.Centre(fs, to, x, y, point)  -- UI.Centre: a number or a letter with its ink's middle on to's middle (a ring, a
--                                -- mark), in any face, kept there as it changes ("Words on a point")
--   Theme.Lead(fs), Theme.Run(fs)  -- where a string's letters begin and how long they run ("Where letters stand")
--   Theme.InkIn(file, size, flags, scale, capitals) -> lead, trail, under, tall  -- where a face's ink lies in a string
-- A preset's `text` is a Theme.TEXTS key (none: the look's own) and `textStrength` 0 to 1 (none: 0).
--
-- "SHY_THEME" fires on every change of accent, opacity, look, gradient or font; "SHY_FONT" (key) after the words
-- on screen changed font (a preview's too): re-measure anything sized to its text.
--   Theme.Painted()              -> a count that goes up each time the colors are made again: a listener that
--                                   kept the count it last worked for knows when only the words changed

local Shy = Shy
local core = Shy.core
local Theme = {}
Shy.Theme = Theme

local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local format = string.format

Theme.SAPPHIRE = 212   -- the original hue; TOC titles and AddOns-list icons use it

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

-- A piece's state shown in its own colors rather than a light laid over it (a light washes the art under it out):
-- the color `k` (0 to 1: the mouse over it part way, your target all the way) more saturated and a little lighter,
-- SAT of the way to full saturation and LIGHT of the way to white. A grey only lightens: it has no hue to make more
-- of (a cool grey would come out blue), so the saturation comes in from GREY, whole by HUED.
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

-- How far a color's lighter shades lean: toward yellow or cyan, whichever is nearer; a grey has no hue.
local function Lean(h, s)
	if s < 0.08 then return 0 end
	local toYellow, toCyan = Turn(h, 60), Turn(h, 180)
	local nearest = abs(toYellow) < abs(toCyan) and toYellow or toCyan
	return max(-10, min(10, nearest))
end

-- A color's light, as the accent's is (the palette's `hot`): what the head's circle and its arrow are lit in.
function Theme.Hot(r, g, b)
	local h, s, l = ToHSL(r, g, b)
	local hotL = max(l, 0.66)
	return FromHSL(h + Lean(h, s), s, hotL + (1 - hotL) * 0.25)
end

-- Words on a color: APCA, the Accessible Perceptual Contrast Algorithm (APCA-W3 0.0.98G-4g, the contrast
-- of the WCAG 3 draft). It reads two colors as a lightness contrast, Lc, from about -108 to 106: positive
-- for dark words on a light color, negative for light words on a dark one. Unlike the 2.x ratio below it
-- weighs the two the way the eye does: light words on a mid tone (white on a mid blue, on an orange) are
-- judged as they read, and dark colors near black aren't overrated. Its levels, by what the words are:
Theme.LC_BODY  = 75   -- running text: the least for it
Theme.LC_LABEL = 60   -- labels, buttons, other short words
Theme.LC_LARGE = 45   -- large or heavy words (a title)
Theme.LC_MARK  = 30   -- a mark that isn't words (a glyph, a divider)

-- A color's screen luminance for APCA (its own simple 2.4 power), soft-clamped near black, where the eye
-- tells little apart.
local function ScreenY(r, g, b)
	r, g, b = max(0, min(1, r)), max(0, min(1, g)), max(0, min(1, b))
	local y = 0.2126729 * r ^ 2.4 + 0.7151522 * g ^ 2.4 + 0.0721750 * b ^ 2.4
	if y < 0.022 then y = y + (0.022 - y) ^ 1.414 end
	return y
end

-- Lc of words in (tr, tg, tb) on (br, bg, bb).
function Theme.Lc(tr, tg, tb, br, bg, bb)
	local words, back = ScreenY(tr, tg, tb), ScreenY(br, bg, bb)
	if abs(back - words) < 0.0005 then return 0 end
	if back > words then
		local c = (back ^ 0.56 - words ^ 0.57) * 1.14
		return c < 0.1 and 0 or (c - 0.027) * 100
	end
	local c = (back ^ 0.65 - words ^ 0.62) * 1.14
	return c > -0.1 and 0 or (c + 0.027) * 100
end

-- The ink for words on a color. Of a light ink and a dark one, each a neutral of the color's own hue (it
-- sits with the color better than plain white or black), the one APCA reads better; then, should even that
-- fall short of `lc` (Theme.LC_LABEL unless told), drawn on toward pure white or black just far enough.
-- So a yellow, a cyan or a priest's white take the dark ink, a blue, a brown or an orange the light.
local INK_DEEP = 0.14     -- the dark ink: this much of the color
local INK_PALE = 0.88     -- the light ink: this far from the color toward white

function Theme.InkOn(r, g, b, lc)
	lc = lc or Theme.LC_LABEL
	local Lc = Theme.Lc
	local ir, ig, ib = r + (1 - r) * INK_PALE, g + (1 - g) * INK_PALE, b + (1 - b) * INK_PALE
	local dr, dg, db = r * INK_DEEP, g * INK_DEEP, b * INK_DEEP
	local got, to = -Lc(ir, ig, ib, r, g, b), 1
	local dark = Lc(dr, dg, db, r, g, b)
	if dark > got then ir, ig, ib, got, to = dr, dg, db, dark, 0 end
	if got >= lc then return ir, ig, ib end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		if abs(Lc(ir + (to - ir) * t, ig + (to - ig) * t, ib + (to - ib) * t, r, g, b)) >= lc then hi = t else lo = t end
	end
	return ir + (to - ir) * hi, ig + (to - ig) * hi, ib + (to - ib) * hi
end

function Theme.OnColor(r, g, b)
	return Theme.InkOn(r, g, b)
end

-- A color as a face words sit on: the color itself while its ink reads on it at `lc` (Theme.LC_LABEL unless
-- told), else moved in lightness, its hue and saturation kept, toward the side its better ink reads on, just
-- far enough. Some colors hold neither ink at a label's contrast (a warrior's tan: black on it reaches 55).
-- (Its steps as functions of their own, not made at each call: the palette is made for every sample of a ramp.)
local function FaceReads(fr, fg, fb, lc)
	local ir, ig, ib = Theme.InkOn(fr, fg, fb, lc)
	return abs(Theme.Lc(ir, ig, ib, fr, fg, fb)) >= lc
end
local function FaceAt(h, s, l, lighter, t)
	return FromHSL(h, s, lighter and l + (1 - l) * t or l * (1 - t))
end
function Theme.FaceFor(r, g, b, lc)
	lc = lc or Theme.LC_LABEL
	local Lc = Theme.Lc
	if FaceReads(r, g, b, lc) then return r, g, b end
	local h, s, l = ToHSL(r, g, b)
	-- Dark words read better: the face goes lighter; light words: darker.
	local lighter = Lc(0, 0, 0, r, g, b) >= -Lc(1, 1, 1, r, g, b)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local fr, fg, fb = FaceAt(h, s, l, lighter, t)
		if FaceReads(fr, fg, fb, lc) then hi = t else lo = t end
	end
	return FaceAt(h, s, l, lighter, hi)
end

-- A color as the ground white words stand on (a name on a health bar in a class's color): the color itself while
-- white reads on it at `lc` (Theme.LC_BODY unless told), else brought down in lightness just far enough. As it sinks
-- its hue leans off yellow toward amber and off cyan toward blue (a yellow's shade is gold, not olive), and its chroma
-- is held near its own (a pastel's shade stays a pastel's, not a neon). A priest's white comes to silver, a rogue's
-- yellow to gold; a shaman's blue is deep enough as it is.
local SINK = { warm = 30, cool = 14, within = 30, past = 6, chroma = 1.25 }

-- How far a color's hue turns as it sinks all the way: off yellow toward amber, off cyan toward blue; a grey not at all.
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

-- The color `t` of the way down to black (0 to 1), sinking as Theme.Deep's does.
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

-- Quiet words or a mark (a row you may pass by): the color a tad quieter on its surface, never greyed out. It keeps
-- QUIET.keep of its own contrast there (APCA), never under `least` (Theme.LC_LABEL unless told), and gets there by
-- lightness alone, moved toward the surface's: its hue held (a yellow leaning to gold as it sinks, as Theme.Deep's)
-- and its saturation worked out from its chroma, held to its own and eased by QUIET.fade the further it goes, since
-- the eye takes a vivid color for a brighter one than APCA, which reads lightness alone, does.
Theme.QUIET = { keep = 0.7, fade = 0.25 }
local function QuietAt(h, lean, l, ground, chroma, t)
	local nl = l + (ground - l) * t
	local room = 1 - abs(2 * nl - 1)
	return FromHSL(h + lean * t, room > 0 and min(1, chroma * (1 - Theme.QUIET.fade * t) / room) or 0, nl)
end
function Theme.Quiet(r, g, b, sr, sg, sb, least)
	least = least or Theme.LC_LABEL
	local Lc, Q = Theme.Lc, Theme.QUIET
	local own = abs(Lc(r, g, b, sr, sg, sb))
	local want = max(least, own * Q.keep)
	if own <= want then return r, g, b end
	local h, s, l = ToHSL(r, g, b)
	local _, _, ground = ToHSL(sr, sg, sb)
	local chroma = (1 - abs(2 * l - 1)) * s
	local lean = SinkLean(h, s) * (ground < l and 1 or 0)
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		local qr, qg, qb = QuietAt(h, lean, l, ground, chroma, t)
		if abs(Lc(qr, qg, qb, sr, sg, sb)) >= want then lo = t else hi = t end
	end
	return QuietAt(h, lean, l, ground, chroma, lo)
end

-- A shade laid over a color for white words (a name on a health bar that keeps its own color and its bar's make
-- under it): how much of the ink `ir, ig, ib` over the color they need to read at `lc` (Theme.LC_BODY unless told),
-- none where they read on the color as it is.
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

-- Words of a color of their own on a surface: kept as they are while they read at `lc`, else drawn toward the
-- surface's ink (Theme.InkOn) just far enough. The quiet ink of a row stays quieter than its text that way.
-- `ir, ig, ib`: the ink to draw toward instead, where the surface's is already chosen (white on a shaded bar).
function Theme.Readable(r, g, b, sr, sg, sb, lc, ir, ig, ib)
	local Lc = Theme.Lc
	if abs(Lc(r, g, b, sr, sg, sb)) >= lc then return r, g, b end
	if not ir then ir, ig, ib = Theme.InkOn(sr, sg, sb, lc) end
	local lo, hi = 0, 1
	for _ = 1, 12 do
		local t = (lo + hi) / 2
		if abs(Lc(r + (ir - r) * t, g + (ig - g) * t, b + (ib - b) * t, sr, sg, sb)) >= lc then hi = t else lo = t end
	end
	return r + (ir - r) * hi, g + (ig - g) * hi, b + (ib - b) * hi
end

-- A color kept a color where words of it must read on a surface and stand apart from the plain words round them (a
-- word lit in running text): itself while it reads at `lc`, else its hue made as vivid as it goes and moved in
-- lightness toward the side that reads, just far enough. Drawn toward the surface's ink instead (Theme.Readable), a
-- pink, a blue or a violet on a dark ground comes out a near-white, lost among white words; this way it keeps
-- several times the color. A grey has no hue to keep: it stays a grey.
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

-- How much color a color carries, 0 (a grey) to 1: its strongest channel less its weakest. Unlike HSL saturation it
-- falls as a color nears white or black (a pale pink is nearly a white).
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

-- How far apart two colors stand in brightness: 1 (alike) to 21 (black on white). Text wants 4.5.
function Theme.Contrast(r1, g1, b1, r2, g2, b2)
	local a, b = Luminance(r1, g1, b1), Luminance(r2, g2, b2)
	if a < b then a, b = b, a end
	return (a + 0.05) / (b + 0.05)
end

-- A color that reads on a surface: the color itself when it stands `ratio` apart from it already, else
-- drawn toward the surface's ink (Theme.OnColor) just far enough, so it keeps as much of its hue as it can.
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

-- Colors kin to the accent. A look's own color (its paint, its rust, a lean) is drawn beside an accent, or a few
-- (its presets'). Beside another it moves with it, in OKLab, where steps look as big as they are: its lightness
-- kept, its strength following the accent's, its hue turning with the accent's. Its lean from the accent it was
-- drawn beside fades as the accent turns away from that one, so a far accent wears the material in its own hue.
-- Beside the accents it was drawn for it is the color itself; between them each one's answer counts as it is near.
--   color   { r, g, b }
--   beside  the accents it was drawn for: a preset's key ("grunge"), or { r, g, b }; one or a list
--   accent  the accent it follows (a function giving r, g, b): Theme.Accent unless told
do
	-- FAR: degrees the accent turns before a lean has faded (WIDE times a lean wider than that); MOST: the most a
	-- strength is multiplied by; NEAR: how close an accent counts as the one it was drawn for.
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
	-- Linear light, unclamped (a color the screen can't show reads outside 0 to 1).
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
	-- The color at L leaning a, b: its strength taken down until the screen can show it.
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

	-- The accents it was drawn for, in OKLab: { L, a, b, strength, hue } each.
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
		local last = {}   -- the accent last asked of, and its answer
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

	-- Gilt: the metal each accent gilds in, by its hue (OKLab degrees), a blend between two; silver under a grey (its
	-- strength under GREY, its own metal from HUED). Reds through yellows wear the gold itself (Oxblood's, Saddle's).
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
	local gilt = {}   -- the accent and lean last asked of, and the answer
	-- One of L, a, b (i: 2 to 4 in a metal): t of the way from one metal to the next, k of the way from silver, lean of
	-- the way from the gold.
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

	-- A color's strength held to `most` (OKLab chroma), its hue kept. It sinks `deepen` of each step it gives up,
	-- so it reads rich, not milky.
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
	bg = {}, bgHot = {}, panel = {}, row = {}, rowEdge = {},   -- graphite surfaces
	hud = {}, hudStrip = {},                                    -- panel at the Background setting; bgHot, solid
	tip = {},                                                   -- panel for tooltips and hovers: darker
	fill = {}, border = {}, hot = {},                           -- on / selected, edges, hover / focus
	text = {}, dim = {}, head = {},
	quiet = {}, quietAlert = {},      -- the text and the gold a tad quieter (Theme.Quiet): a row you may pass by
	alert   = { 1.00, 0.81, 0.38 },   -- gold: unread, waiting on you
	onAlert = { 0.16, 0.11, 0.02 },   -- text on gold
	onAccent = {},                    -- text on the accent: dark or light, whichever reads (Theme.InkOn)
	face = {}, onFace = {},           -- the accent as a face for words (Theme.FaceFor), and their ink
	onFill = {},                      -- text and marks on the fill (a primary button, a checked box)
	pick = {}, onPick = {}, onPickDim = {},   -- a picked row: the fill steeped into a row; its text, quiet text
	good  = { 0.40, 1.00, 0.78 },   -- done, full, yes
	bad     = { 1.00, 0.42, 0.38 },   -- no, declined
	rest    = { 1.00, 0.88, 0.25 },   -- you're resting: the game's gold round your frame (UI.StatusPulse)
	fight   = { 1.00, 0.10, 0.06 },   -- you're attacking: the game's red round it
	track   = { 0.02, 0.02, 0.025, 1 },   -- a bar's empty track, a trough under a fill
	pressed = { 0.03, 0.03, 0.03, 1 },    -- a row or a button held down
	worldInk = { 0.925, 0.910, 0.870 },   -- words over the world, a bar or the map: a warm white
}
-- Tints multiply grey art, so these are lighter than the flat colors above.
local skin = {
	metal = {}, lit = {}, inset = {}, on = {}, well = {}, idle = {}, hudMetal = {},
	glyph = ui.head, hover = ui.hot, panel = ui.panel, strip = ui.bgHot, edge = ui.border, text = ui.head,
	hud = ui.hud, hudStrip = ui.hudStrip,
}
local ramp = { {}, {}, {} }
Theme.ui, Theme.skin, Theme.ramp = ui, skin, ramp
-- The grey each surface leans from toward your color. (Made once: the palette is made for every sample of a ramp.)
local GREY = { border = { 0.23, 0.23, 0.25 }, rowEdge = { 0.17, 0.17, 0.19 }, bg = { 0.072, 0.072, 0.078 },
	bgHot = { 0.125, 0.125, 0.135 }, panel = { 0.055, 0.055, 0.060 }, row = { 0.105, 0.105, 0.115 }, dim = { 0.56, 0.57, 0.60 },
	metal = { 0.74, 0.74, 0.78 }, lit = { 0.93, 0.93, 0.95 }, inset = { 0.34, 0.34, 0.37 }, well = { 0.16, 0.16, 0.17 },
	idle = { 0.40, 0.40, 0.43 } }
-- In a look with a metal of its own (UI.LookMetal), each edge leaning that far from its grey to the metal:
-- { edge, its grey, how far, alpha }.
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
-- The most color the fill and the light (hot) carry (OKLab chroma), and how much deeper each goes for what it
-- gives up: a vivid accent (rose, a paladin's pink, a warlock's violet) fills a button rich, not loud, and an
-- open tab glows rose, not candy. A calm accent carries less than this and is left as it is. A whole surface dyed
-- in your color (wide) carries the least: crimson leather behind a chat reads oxblood, not paint.
local RICH = { fill = 0.13, fillDeepen = 0.6, hot = 0.08, hotDeepen = 1.0, wide = 0.06, wideDeepen = 0.5 }

function Theme.Wide(r, g, b)
	return Theme.Rich(r, g, b, RICH.wide, RICH.wideDeepen)
end
local PICK = 0.38        -- how much of the fill a picked row takes
local DIM_MORE = 8       -- contrast the quiet grey keeps above a label's, for housings that let the world through

Theme.STRENGTH = 55      -- default Background, in percent
Theme.LEAST = 30         -- the least it goes to: every look's ground still shows there
local glazed = -1        -- the Background the palette was last built at

function Theme.Strength()
	local db = core.db
	local percent = db and db.strength
	if type(percent) ~= "number" then percent = Theme.STRENGTH end
	return max(Theme.LEAST, min(100, percent)) / 100
end

-- Minimum opacity of tooltips and hovers, whatever the setting.
Theme.OVER = 0.88

function Theme.TipStrength()
	return Theme.OVER + (1 - Theme.OVER) * Theme.Strength()
end

-- Only the ground goes see-through. A strip and an edge are solid whatever the setting, so a header and a frame
-- read the same on a window and a piece at any Background.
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
	-- Lighter shades lean toward yellow or cyan, deeper ones away; a grey (priest white) has no hue.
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

	-- White text sits on the fill, so cap its perceived brightness (a rogue's yellow becomes old gold).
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
	-- The quiet grey of captions and counts: lifted until it reads as a label on the panel (a housing at low opacity
	-- shows the world through, so it needs this much to start with).
	Blend(ui.dim, GREY.dim, accent, 0.10)
	Put(ui.dim, Theme.Readable(ui.dim[1], ui.dim[2], ui.dim[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_LABEL + DIM_MORE))
	-- The text and the gold a tad quieter on the panel (a row you may pass by): words still a label's, the gold a mark's.
	Put(ui.quiet, Theme.Quiet(ui.text[1], ui.text[2], ui.text[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_LABEL))
	Put(ui.quietAlert, Theme.Quiet(ui.alert[1], ui.alert[2], ui.alert[3], ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_MARK))
	-- The fill itself is too bright for two kinds of text; steeped into a row, the text and the quiet text
	-- are lifted until they read on it, whatever the color.
	Blend(ui.pick, ui.panel, ui.fill, PICK, 1)
	Put(ui.onPick, Theme.Readable(ui.text[1], ui.text[2], ui.text[3], ui.pick[1], ui.pick[2], ui.pick[3], Theme.LC_BODY))
	Put(ui.onPickDim, Theme.Readable(ui.dim[1], ui.dim[2], ui.dim[3], ui.pick[1], ui.pick[2], ui.pick[3], Theme.LC_LABEL))

	Blend(skin.metal, GREY.metal, accent, 0.16)
	Blend(skin.lit, GREY.lit, accent, 0.22)
	-- A look that names its own metal (UI.LookMetal: the game's own, bronze or silver) has our rings and dials in it,
	-- lit toward white as the steel is, so they stand beside its frames as one.
	-- A look that names its own inks (UI.LookInks: the game's own, its gold) letters our headings in them.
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
	-- ... and our edges in it too (a card's border, a row's, a switch at rest, an inset): the game's bronze or its
	-- silver, never a steel grey beside its frames. (METAL_EDGE: how far each leans from its grey to the metal.)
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

function Theme.AccentHolds()
	local face = ui.face
	return face[1] == accent[1] and face[2] == accent[2] and face[3] == accent[3]
end

-- The accent at a point, not in the ramp (a button's wash, a grip's stroke): buttons stay one color while a
-- gradient is worn; fading a wash must not pass through white from LayRamp's base texture. Worn as a color (Paint,
-- Tint, Ink) it is never made again from the ramp where it stands (Auto); a frame's own colors still take it (Scope).
function Theme.AccentSolid()
	return accent[1], accent[2], accent[3]
end

-- Fixed colors: a rogue's accent and energy are already yellow.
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

-- Fixed colors for threat in a group, on every piece that shows it (nameplates, the threat meter): a margin
-- (Shy.Threat's) runs from held through slipping to lost; another tank's mob is theirs.
Theme.THREAT = {
	held     = { 0.24, 0.84, 0.40 },   -- as it should be, with room to spare
	slipping = { 0.98, 0.58, 0.16 },   -- halfway: about to change hands
	lost     = { 0.90, 0.20, 0.18 },   -- lost, or on you and you are no tank
	theirs   = { 0.42, 0.58, 0.76 },   -- another tank holds it
}

-- The threat color at a margin from 0 (lost) through 0.5 (slipping) to 1 (held).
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

-- Fixed colors by debuff type; keys are the game's dispel names (AuraUtil).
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

-- Fixed colors by school mask (Enum.Damageclass.MaskPhysical ... MaskArcane); a multi-school mask averages.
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

-- Fixed colors by Enum.PowerType, lighter than the default bar colors so a thin line reads on dark art.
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

-- Fixed colors by way of getting about (Shy.Way's: "flight", "boat", ...), for their lines, marks and signs
-- wherever they are shown: teal where the way gets shorter, the sea's for a boat, ember for a zeppelin. An
-- airboat flies and the tram is the way's own: the flight's teal.
Theme.TRAVEL = {
	flight   = { 0.30, 0.86, 0.80 },   -- teal
	boat     = { 0.24, 0.48, 1.00 },   -- the sea's
	zeppelin = { 1.00, 0.44, 0.24 },   -- ember
}
Theme.TRAVEL.airboat, Theme.TRAVEL.tram, Theme.TRAVEL.portal = Theme.TRAVEL.flight, Theme.TRAVEL.flight, Theme.TRAVEL.flight

-- Where a dock's boats go, told apart on the map: the first stop, the second, the third, each a color of its
-- own that reads on the sea and the land, clear of the meaning colors; and the way home, faint.
Theme.TRAVEL_STOPS = {
	{ 0.36, 0.72, 1.00 },   -- sky
	{ 0.80, 0.55, 1.00 },   -- lilac
	{ 1.00, 0.60, 0.74 },   -- rose
	home = { 0.70, 0.74, 0.82 },
}

function Theme.Travel(by)
	local c = Theme.TRAVEL[by] or Theme.TRAVEL.flight
	return c[1], c[2], c[3]
end

-- The inks a note on the map (and what is drawn there) may wear, by name and in the order they are offered:
-- clear colors that read on the drawn map's parchment and on the terrain's darker ground.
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

-- The family's marks and pins (a map's pin, a numbered mark, a fold's chevron, the lock on the minimap's rim): their
-- metal is ours (skin.metal, which takes a look's own: UI.LookMetal), their signs white or graphite, an unlit pin slate.
Theme.MARK = {
	steel    = skin.metal,              -- a plate's rim, an unlit round plate's bezel
	graphite = { 0.08, 0.08, 0.09 },    -- a number or a sign on a lit plate
	white    = { 0.96, 0.96, 0.98 },    -- a number or a sign on an unlit one, the route's white
	slate    = { 0.26, 0.31, 0.42 },    -- an unlit pin: a cool deep slate that wears no meaning's color
}

-- A unit's rank, wherever it is shown (a level's tab, a nameplate's edge, a frame, a tooltip): fixed colors.
Theme.CLASSIFICATION = {
	elite     = { 1.00, 0.88, 0.29 },   -- gold
	rare      = { 0.86, 0.87, 0.90 },   -- silver
	worldboss = { 1.00, 0.45, 0.10 },   -- ember
}
Theme.CLASSIFICATION.rareelite = Theme.CLASSIFICATION.rare

-- How a unit stands toward you, as a name or a bar: fixed colors.
Theme.REACTION = {
	hostile  = { 1.00, 0.27, 0.27 },
	neutral  = { 1.00, 0.85, 0.25 },
	friendly = { 0.35, 1.00, 0.40 },
	tapped   = { 0.55, 0.55, 0.55 },   -- tagged by someone else
}

-- Colors a thing is known by wherever it shows, fixed.
Theme.SIGN = {
	spirit = { 0.70, 0.88, 1.00 },   -- a spirit healer's light
	breath = { 0.50, 0.82, 1.00 },   -- your breath under water
	sky    = { 0.44, 0.80, 1.00 },   -- ice blue: somewhere to explore, an objective of no kind of its own
	dead   = { 0.55, 0.55, 0.58 },   -- a dead unit's name and level
	trace  = { 1.00, 0.18, 0.78 },   -- magenta: a developer's tool on the route (its wash, trail and arrow)
}
Theme.SWIPE = { 0, 0, 0, 0.80 }   -- a cooldown's dark sweep, darker than the game's own so the boundary reads at a glance

-- A dungeon's or a raid's own color and look, by instance map (Shy.Instances.Theme).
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
-- The accent can be a ramp of colors instead of one. A ramp is stops along 0 to 1, each a hue, a saturation and
-- a lightness (any color: white and black too), and between two stops a midpoint, where the two are half and
-- half. Between stops the color runs straight in the screen's RGB, as a texture's SetGradient blends its
-- corners, so a region drawn a straight piece at a time shows the ramp exactly. Every region painted in the accent
-- itself (Theme.Paint, Tint or Ink with Theme.Accent) takes it ("Regions that follow the theme"):
--   spread "across"  the screen is one ramp: a region takes the colors where its two ends stand on it
--   spread "along"   each piece runs the whole ramp, left to right across the frame the region is on
-- Flow drifts the ramp slowly (off unless set, FLOW steps), running back from its end so it never jumps. What
-- stays one color (buttons, fills, the palettes, the icons) takes the ramp's key: its most colorful stop, held to
-- what reads as an accent. One color is a ramp of one stop, so with no ramp nothing changes.
--   g = { stops = { { at, h, s, l }, ... }, mids = { m, ... }, spread = "across" | "along", flow = 0 to FLOW }
local Grad = {}
Theme.Grad = Grad
Grad.MIN, Grad.MAX = 2, 8          -- stops in a ramp
Grad.MID = { 0.05, 0.95 }          -- how far a midpoint may lean toward either stop
Grad.FLOW = 10                     -- the flow's steps (0: still)
local SPREADS = { across = true, along = true }

local function Num(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v then return default end
	return max(lo, min(hi, v))
end

-- A sound ramp from anything saved or given (a copy): 2 to MAX stops in order, each in range, a midpoint between
-- each two. nil when there is no ramp in it.
function Grad.Clean(g)
	if type(g) ~= "table" or type(g.stops) ~= "table" then return nil end
	local stops = {}
	for _, s in ipairs(g.stops) do
		if type(s) == "table" and #stops < Grad.MAX then
			stops[#stops + 1] = { at = Num(s.at, 0, 1, 0), h = Num(s.h, -1e6, 1e6, 0) % 360, s = Num(s.s, 0, 1, 0), l = Num(s.l, 0, 1, 0.5) }
		end
	end
	if #stops < Grad.MIN then return nil end
	for i = 2, #stops do   -- in order, stops at one place keeping theirs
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

-- The ramp's color at u (0 to 1): the first stop's before it, the last's after; between two, eased by their midpoint
-- so that it is half and half there. A ramp of one stop is that stop's color everywhere.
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

-- Where the ramp bends, in order: every stop, and every midpoint off the middle.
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

-- The flow's turn: past 1 the ramp runs back, so it never jumps from its end to its start.
function Grad.Fold(u)
	local v = u % 2
	return v <= 1 and v or 2 - v
end

-- The places strictly inside (u0, u1) where a region must be cut so each piece is one straight blend: where the
-- ramp bends (and its ends, where the flow turns), carried through the flow's `phase` (a bend p stands at
-- p - phase + 2k and at 2 - p - phase + 2k). In order, none twice.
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

-- A new stop at `at`, in the color the ramp has there; its two midpoints at the middle. Returns its index, or nil
-- when the ramp holds MAX already.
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
	-- The segment it falls in becomes two (before the first stop or past the last: one more).
	if i == 1 then table.insert(g.mids, 1, 0.5)
	elseif i > #g.mids + 1 then g.mids[#g.mids + 1] = 0.5
	else
		g.mids[i - 1] = 0.5
		table.insert(g.mids, i, 0.5)
	end
	return i
end

-- Stop i moved to `at`: the stops kept in order. Returns where it stands now.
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

-- Stop i taken out (never below MIN): the two segments round it become one, its midpoint at the middle. True when
-- it was.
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

-- The ramp turned end for end.
function Grad.Reverse(g)
	local stops, mids = {}, {}
	for i = #g.stops, 1, -1 do
		local s = g.stops[i]
		stops[#stops + 1] = { at = 1 - s.at, h = s.h, s = s.s, l = s.l }
	end
	for i = #g.mids, 1, -1 do mids[#mids + 1] = 1 - g.mids[i] end
	g.stops, g.mids = stops, mids
end

-- The key: the hue, saturation and lightness of the stop with the most color in it, the one nearest the middle on a
-- tie (Theme.HueColor holds it to what reads as an accent).
function Grad.Key(g)
	local best, score
	for _, s in ipairs(g.stops) do
		local value = s.s * (1 - abs(2 * s.l - 1)) - abs(s.at - 0.5) * 1e-3
		if not score or value > score then best, score = s, value end
	end
	return best.h, best.s, best.l
end

-- One string for a ramp, the same for two that look the same (`shape`: its stops and midpoints alone).
function Grad.Sign(g, shape)
	if not g then return "" end
	local parts = {}
	for _, s in ipairs(g.stops) do parts[#parts + 1] = format("%.3f:%.1f:%.3f:%.3f", s.at, s.h, s.s, s.l) end
	for _, m in ipairs(g.mids) do parts[#parts + 1] = format("%.3f", m) end
	if not shape then parts[#parts + 1] = g.spread .. g.flow end
	return table.concat(parts, " ")
end

-- The ramps offered. A stop: { at, hue, saturation, lightness }.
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

local grad          -- the ramp in use (Grad.Clean's), nil for one color
local phase = 0     -- the flow's place along the ramp
-- Tones (Theme.Tone): `of` a tone's own fine samples, by its color function; `along` the piece a region is watched with
-- and runs the ramp across (Theme.Along).
local TONE = { of = setmetatable({}, { __mode = "k" }), along = setmetatable({}, { __mode = "k" }) }

-- Regions that follow the theme

-- region -> { kind, color, alpha, r, g, b, scope }; r, g, b are the values last applied.
local worn = setmetatable({}, { __mode = "k" })
local unframed = setmetatable({}, { __mode = "k" })   -- region -> it stands on no frame (a font object), asked once
-- texture -> how UI.Mipped laid it: { file, wrapH, wrapV, filter }, kept current there. Kept here, never on the
-- texture: a game texture dressed in place takes no field of ours.
local mipped = setmetatable({}, { __mode = "k" })
Theme.mipped = mipped

-- Scopes: a frame whose regions take a palette of their own (Theme.Scope), made by Compute from its color as the
-- theme's is from the accent. A scope's `map` takes each of the theme's color tables (and Theme.Accent and
-- Theme.AccentSolid) to its own; a region worn under the frame is laid in those. Nothing in a scope wears the
-- ramp. Rebuilt in place when the theme changes (its opacity, the palette rules), so a region keeps its scope.
local scopes = setmetatable({}, { __mode = "k" })   -- frame -> scope
local scoped = 0                                     -- how many frames have one: none, and nothing is walked
local SCOPE_DEPTH = 24                               -- parents looked up for one
local colorTables                                    -- every table Compute writes (made on first use)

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

-- The palette of a color, into `into` (a scope) or a new one. The theme's own is computed again after.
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

-- The scope a region stands in: its nearest ancestor's. (A region on a restricted frame can't be asked: none.)
-- Every region painted anywhere is asked while a scope is worn, so the walk is guarded once, not at each step.
local function Climb(frame)
	for _ = 1, SCOPE_DEPTH do
		local parent = frame:GetParent()
		if not parent then return nil end
		local scope = scopes[parent]
		-- (Reached through a part the scope spares, its housing: the theme's own.)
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

-- Inks: a frame whose regions take other colors for some of the theme's (Theme.Inks). A map from a color table of
-- the theme's (or Theme.Accent) to the color worn in its place under that frame. Nearer than a scope's palette.
-- (by: frame -> map. count: how many have one.)
local Inky = { by = setmetatable({}, { __mode = "k" }), count = 0 }
function Inky.Climb(frame)
	local by = Inky.by
	for _ = 1, SCOPE_DEPTH do
		local parent = frame:GetParent()
		if not parent then return nil end
		local map = by[parent]
		if map then return map end
		frame = parent
	end
end
local function InksOf(region)
	if Inky.count == 0 then return nil end
	-- (A region's own map, over its frame's.)
	local own = Inky.by[region]
	if own then return own end
	local ok, map = pcall(Inky.Climb, region)
	return ok and map or nil
end

-- r, g, b, a, and whether the alpha is the color's own (a palette's opacity, which follows the theme).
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
-- A SetColorTexture color can't be read back.
local READ = { tint = "GetVertexColor", ink = "GetTextColor" }

-- In the ramp (The gradient). A region painted in the accent itself takes the ramp where it stands: words the color
-- at their middle, made to read on graphite; art (a tint) a straight blend between the colors at its two ends; a
-- flat stripe (a paint) the same, cut into pieces where the ramp bends (its slices: textures of their own on its
-- frame, laid over it while it stands clear, following its showing and its alpha). Marks are lifted just far
-- enough to show on graphite: a black stop is a dark grey line, never none. A region whose owner then sets its color
-- itself is let go (its hooks below), as one recolored directly always was. Where a region stands is looked at a
-- few times a second (Watch): one moved, or one laid out only now, takes the ramp where it is.
local painting = false   -- our own writes, which the hooks let by
local hooked = setmetatable({}, { __mode = "k" })
local sliced = setmetatable({}, { __mode = "k" })   -- region -> its slices, kept for when it is in the ramp again

-- False for a region the game won't measure: one on a nameplate is restricted, and measuring it is an error.
function Theme.Measurable(region)
	local restricted = region:IsAnchoringRestricted()
	return not (issecretvalue(restricted) or restricted)
end
local Measurable = Theme.Measurable

-- The watch's pace (Watch): a tick in seconds; how often a second a frame that stirred is looked at for where it
-- stands, and for how many seconds; how often a second one at rest is; of those looks at rest, every which one
-- measures all of it; how many seconds apart a frame that can't tell us it shows is asked; how long a turn of
-- laying may take, in ms; and how far the ramp flows a second, for each step of the flow.
local PACE = { tick = 0.125, looks = 4, awake = 1, calm = 2, rest = 2, slow = 1, turn = 3, flow = 0.008 }

-- The regions in the ramp, listed by the frame they are on (a group: { frame, n, turn, regions, [1..n] = a worn
-- entry, regions[i] its region }). The watch goes round the groups whose frame shows (`groups`, the round) and no
-- others. One whose frame is hidden waits for it to show (Shy.WhenSeen: the frame it waits on tells), off the round;
-- one on a frame that can't tell (a frame the game shows with a secret) is asked once in a while (`slow`); one on a
-- frame we may not touch now (an aura's button in a fight) waits for the fight to end (`barred`); one on a frame
-- that is forbidden is let go. A region the game won't measure (a nameplate's) has no place in the ramp to find:
-- it wears the key color and isn't held. An entry is listed once (its `held`); one that left the ramp (no `ramped`)
-- is taken off as the watch comes by. A group is awake until the pass in its `wake`; one asked to be measured (just
-- shown, a region given to it, moved or shown) waits in `due`, laid a few ms a frame (Held.Serve) in the order asked.
-- `tops`: the groups on the round by the frame under UIParent they stand in, so a piece let go lays only its own.
-- `waits`: the groups that would have been measured while a piece was in hand, measured once it is let go.
local Held = { groups = {}, made = 0, pass = 0, asked = 0, of = setmetatable({}, { __mode = "k" }),
	awake = floor(PACE.awake / PACE.tick + 0.5), slow = { n = 0, at = 0 }, barred = { n = 0 }, due = { first = 1, last = 0 },
	tops = setmetatable({}, { __mode = "k" }), waits = setmetatable({}, { __mode = "k" }), events = CreateFrame("Frame") }

-- A list of groups that knows where each stands in it: in and out at once.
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

-- The frame under UIParent a frame stands in (itself at the top), or nil.
function Held.TopOf(frame)
	for _ = 1, SCOPE_DEPTH do
		local parent = frame:GetParent()
		if not parent or issecretvalue(parent) then return nil end
		if parent == UIParent then return frame end
		frame = parent
	end
end

-- Measured as soon as there is room: whole, its every region asked where it stands.
function Held.Due(group)
	if group.queued or group.list ~= Held.round then return end
	group.queued = true
	local due = Held.due
	due.last = due.last + 1
	due[due.last] = group
	if Held.driver then Held.driver:Wake() end
end

-- On the round: looked at as it comes by, and measured now.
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

-- The one gate before the theme touches a region or a frame it holds. A frame the game shows with a secret (an
-- aura's button, Shy.Scriptless) is shut to us while auras are secret: any call into it, or into a region on it,
-- is refused. A region on one (its `sealed`, found as it is first worn) is passed by then, and laid again once
-- auras are told (Held.Unbar); a group holding one is set aside, untouched, and measured whole then.
Held.later = setmetatable({}, { __mode = "k" })   -- regions passed by while shut
Held.Then = {}                                     -- and what else waits for auras to be told, run then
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
-- Whether a region sits on a frame the game shows with a secret: asked once, as it is first worn. (Nothing to ask
-- until a frame is said to be one: until then no region is.)
function Held.Sealed(region)
	if not Shy.AnyScriptless() then return false end
	local parent = region.GetParent and region:GetParent()
	return parent and not issecretvalue(parent) and Shy.IsScriptless(parent) or false
end

-- Let go for good (a frame the game won't let us ask): its regions keep the colors they have.
function Held.Drop(group)
	Held.Delist(group)
	if Held.of[group.frame] == group then Held.of[group.frame] = nil end
	for i = 1, group.n do group[i].held = nil end
	group.n, group.gone = 0, true
end

-- Its frame is hidden: off the round until it shows. (WhenSeen waits on a hidden frame above it that takes a
-- script; with none, it is asked now and then.)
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
	-- (No place to find: nothing to watch.)
	if not Measurable(region) then return end
	local frame = TONE.along[region] or region:GetParent()
	if not frame or issecretvalue(frame) then return end
	local group = Held.of[frame]
	if not group then
		-- (On a button the game shows with a secret: the whole group waits while auras are secret.)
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

-- The piece a region belongs to, when not its own frame (a slot's well: the bar its button stands in): it is watched
-- with that piece, one look for all of them, and along it the ramp runs across that piece. nil: its own frame.
function Theme.Along(region, frame)
	if TONE.along[region] == frame then return end
	TONE.along[region] = frame
	local w = worn[region]
	if w and w.held then
		Unhold(w)
		Hold(region, w)
	end
end

-- The slices a flat stripe has been cut into (shown or not), in order along it.
function Theme.SlicesOf(region)
	return sliced[region] or {}
end

local function Mark(r, g, b)
	return Theme.Readable(r, g, b, ui.panel[1], ui.panel[2], ui.panel[3], Theme.LC_MARK)
end

-- The ramp sampled once each time it (or the palette a mark must read on) changes: LUT.N + 1 places from 0 to 1,
-- each its color, that color lifted to read as a mark on graphite and as a label, so a region's colors are read
-- from the table (a lerp between two samples) and never worked out again as the ramp flows. Filled by Refresh,
-- which lays every region again after: that makes the fine samples each reads (FINE) before the flow needs them.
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

-- The color at v (0 to 1) along one of the samples' tables: LUT.r the ramp's own, LUT.m lifted for a mark, LUT.l
-- for a label.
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

-- The ramp's color at u along it (the flow's phase added, folded back at its ends).
local function At(u)
	local v = (u + phase) % 2
	if v > 1 then v = 2 - v end
	return Lerp(v, LUT.r)
end

-- The samples made fine, for what the watch colors: FINE.N + 1 places from 0 to 1, each the color a mark (m) or a
-- label (l) takes there and that color as one number (k: a 255th of each channel). A region keeps its ends as
-- places among them, so as the ramp flows its colors are looked up and told apart as numbers: nothing is worked
-- out. `s` is how far the flow has carried the ramp, in places. A table is filled when first read after the
-- samples changed.
local FINE = { N = 2048, s = 0, m = { {}, {}, {}, k = {}, from = "m" }, l = { {}, {}, {}, k = {}, from = "l" } }
-- A tone's own samples (Theme.Tone, and every color made from your color: Auto) are made only where they are read:
-- a region reads a few of the fine places, and there may be hundreds of tones. A place is worked out the first time it
-- is asked, from the two of the ramp's samples round it; each of those the first time it is asked, held to 0 to 1.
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
-- A fine place of a tone's: its color and its number.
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
-- Kept in the tone's four tables the first time it is read while a ramp flows: they were given room for every place.
function TONE.Fill(fine, j)
	local r, g, b, k = TONE.Work(fine, j)
	rawset(fine[1], j, r)
	rawset(fine[2], j, g)
	rawset(fine[3], j, b)
	rawset(fine.k, j, k)
end
-- A ramp that doesn't flow reads a place only as a region is laid: worked out each time, the last two kept, nothing
-- stored. (Stored, every piece moved grew four tables a tone.) Returns where in `fine.near` the place's four are.
function TONE.Near(fine, j)
	local near = fine.near
	if near[1] == j then return 1 end
	if near[6] == j then return 6 end
	local at = near.last == 1 and 6 or 1
	near.last = at
	near[at], near[at + 1], near[at + 2], near[at + 3], near[at + 4] = j, TONE.Work(fine, j)
	return at
end
-- (Each table knows its tone and its channel: one metatable serves them all, nothing is made per tone or per ramp.)
TONE.FILLED = { __index = function(t, j)
	if type(j) ~= "number" then return nil end
	local fine = t.tone
	if not fine.sized then return fine.near[TONE.Near(fine, j) + t.channel] end
	TONE.Fill(fine, j)
	return rawget(t, j)
end }
-- Made again for each ramp: the tables kept, emptied.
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
	-- A flowing ramp reads every place in time: room for all of them made at once, kept for every ramp after,
	-- rather than grown a place at a time. (Emptied, it keeps its room.)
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
-- The place u along the ramp stands at, before the flow carries it (FINE.s added, folded back at the ends).
local function Place(u)
	return floor(u * FINE.N + 0.5)
end

-- A tone: a color made from your color (a well sunk or lifted from it). `plain()` -> r, g, b: the color in one color
-- (it reads the accent itself). `ramped(r, g, b)` -> r, g, b: the color made from the ramp's own color at a place.
-- Returns `plain`, to wear as a color (Paint, Tint): a region in it takes the ramp where it stands as the accent's
-- regions do. Make each once, never per call: each keeps its own samples.
function Theme.Tone(plain, ramped)
	TONE.of[plain] = { from = "r", tone = ramped }
	return plain
end

-- Everything else made from your color (a header's ribbon, a button's face, the primary's fill, a hover's wash, a
-- look's own color function): while a ramp is worn it is made again from the ramp's color where it stands, as the
-- theme is made from the accent. The palette for one of the ramp's samples is made the first time it is read, and
-- keeps only the tables that color changes; a color function is asked in it by putting those in the theme's own
-- tables for the moment it is asked, then the theme's own values back (copied, never made again). Words keep the
-- theme's: they must read. A color your color hardly touches (a panel's 2%, a border's 14%) stays as it is: `lean` is
-- how far it must move for each step your color moves. Made again for each ramp (LUT.made).
local AUTO = { lean = 0.17, of = -1, at = {}, fines = setmetatable({}, { __mode = "k" }), base = {}, keys = {}, n = 0,
	far = { { 0.90, 0.25, 0.20 }, { 0.20, 0.40, 0.90 } } }   -- far: the two colors a test is made in, the one further from yours
-- The theme's own palette as it stands: every color table (keys) and its values (base), to put back.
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
-- The palette made from r, g, b: the tables it changes (t), their values in it (v) and the theme's (w), and of[t].
-- The theme's own is put back table by table as it is read. `p`: one made before, filled again in place (its value
-- tables kept for the next ramp: nothing is made once each sample has been).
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
	-- (Each sample's palette is made again as it is next read: TONE.Under.)
	-- (A color found to follow yours keeps its samples' tables, filled again as read: ToneFine. One found not to is
	-- asked again, against the new accent.)
	for color, fine in pairs(AUTO.fines) do
		if not fine then AUTO.fines[color] = nil end
	end
end
-- A color function asked in palette p: r, g, b, or nil if it failed.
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
-- A color made from the ramp's sample i, as the theme would make it from that color.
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
-- The samples a color takes in the ramp: its own, false (kept) for one your color doesn't make. Told by one test:
-- the color in a palette made far from yours against the color as it is.
local function Auto(color)
	local kind = type(color)
	if kind ~= "table" and kind ~= "function" then return nil end
	-- (The accent at a point stays one color: Theme.AccentSolid.)
	if color == Theme.AccentSolid then return nil end
	Fresh()
	local fine = AUTO.fines[color]
	if fine ~= nil then return fine or nil end
	local r1, g1, b1, r2, g2, b2
	if kind == "table" then
		local own = AUTO.probe.of[color]
		if own then r1, g1, b1, r2, g2, b2 = own[1], own[2], own[3], color[1], color[2], color[3] end
	else
		r1, g1, b1 = Asked(AUTO.probe, color)
		local ok
		ok, r2, g2, b2 = pcall(color)
		if not (ok and type(r2) == "number" and type(g2) == "number" and type(b2) == "number") then r2 = nil end
	end
	local lean = AUTO.lean * AUTO.span
	if not (r1 and r2) or (abs(r1 - r2) < lean and abs(g1 - g2) < lean and abs(b1 - b2) < lean) then
		AUTO.fines[color] = false
		return nil
	end
	fine = { color = color }
	AUTO.fines[color] = fine
	return fine
end

-- Where the ramp bends as it runs on and back (its stops, its midpoints off the middle, its ends), once round: 0
-- to 2, in order, none twice, each with its place among the fine samples (turns.at). Worked out once a ramp. The
-- flow only moves them along, so the cuts a region needs are read off this list (Grad.Breaks without its tables:
-- nothing is made as the ramp flows). turns.first: for each sixteenth round, the first that could lie past it.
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

-- The places strictly inside (u0, u1) where a region is cut, into `cuts`, in order, and the ramp's place at each
-- into `cutAt`; returns how many.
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

-- A blend between the colors at two places, nothing made (Shy.Gradient). (Written only when it differs from the one
-- there: the texture's shyK0 and shyK1, the two colors' numbers with the alpha's share added.)
local function Blend(t, fine, j0, j1, a)
	local R, G, B = fine[1], fine[2], fine[3]
	Shy.Gradient(t, "HORIZONTAL", R[j0], G[j0], B[j0], a, R[j1], G[j1], B[j1], a)
end

-- A frame's two ends (false: none to go by). A group's are asked once a pass of the watch.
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

-- Where a region stands in the ramp: its two ends, 0 to 1 across the screen (or across its frame, along), and
-- its left and right as measured. nil while it has no place (not laid out, restricted, or measured as a secret).
local function Span(region)
	if not Measurable(region) then return nil end
	local left, right = region:GetLeft(), region:GetRight()
	if issecretvalue(left) or issecretvalue(right) or not (left and right) or right <= left then return nil end
	if grad.spread == "along" then
		local fl, fr = Ends(TONE.along[region] or region:GetParent())
		if not fl then return nil end
		return (left - fl) / (fr - fl), (right - fl) / (fr - fl), left, right
	end
	local scale, screen = region:GetEffectiveScale(), Theme.ScreenWide()
	if issecretvalue(scale) or not (scale and screen and screen > 0) then return nil end
	return left * scale / screen, right * scale / screen, left, right
end

-- The screen's width in pixels: measured once a watch's pass (and whenever asked outside one).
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
		-- (A thin edge drawn off the pixel grid keeps that in its slices: snapped, a box's sides could vanish.)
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

-- The slices shown as the region is, at its alpha; none beyond the `used` it has. Each is told only what changed.
local function Mirror(region, w)
	local list = sliced[region]
	if not list then return end
	local shown, alpha = region:IsShown(), region:GetAlpha()
	-- (A showing the game keeps to itself can't be handed on: taken as shown.)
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

-- A tint on atlas art (a button's face slice): LayRamp uses SetGradient; leaving the ramp must put the file
-- back before SetVertexColor tints it, or the gradient and the tint fight and flash wrong for a frame.
-- The game tells only the file: art laid through UI.Mipped keeps how it was laid, its file kept up to date there.
-- (Art cut from one of the game's sheets, an atlas, tells its sheet's file: that is put back by its name, Unramp.)
-- (A file's record is one for every region laid with it, never changed: shared, and let go with the last.)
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

-- A tint leaving the ramp: its art put back as it was laid, the blend gone with it. Art off one of the game's sheets
-- goes back by its name, as it stands now: its file alone is the whole sheet, every piece on it shown at once.
local function Unramp(region, w)
	local tex = w.kind == "tint" and w.tex
	if not tex then return end
	local atlas = region.GetAtlas and region:GetAtlas()
	if issecretvalue(atlas) then return end   -- (the game's own, and unreadable: left as it is)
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

-- The hooks a region in the ramp wears: one function each, shared by every region (each is told its region).
local Hooks = {}
-- Its owner set its color itself: theirs from now on, its slices put away. (A flat color set on it keeps the
-- corners' blend under it, so that is put back to none; any other write set the corners itself.)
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
-- Shown or hidden by its owner: its slices follow, and one that comes into sight is measured (it may have been
-- moved while out of it).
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
-- Anchored or sized again by its owner: its frame is awake, measured at every look for a while. (Not at once: a
-- bar's fill is sized every frame.)
function Hooks.Placed(region)
	local w = worn[region]
	local group = w and w.held
	if group then group.wake = Held.pass + Held.awake end
end
-- Faded by its owner: a tint's blend carries its alpha (a texture's tint and its alpha are one value), so it is
-- laid again at that alpha, kept for every lay after.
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
-- On another frame: listed under that one.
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

-- A region in the ramp's colors, from where it was last found to stand (its places among the fine samples: w.i0
-- and w.i1 its ends, w.im its middle): all there is to do as the ramp flows. Nothing is measured or worked out,
-- and only what changed is written. One for each way a region takes the ramp; a region keeps its own (w.flow).
local Flow = {}

-- Words: the color at their middle, made to read.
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

-- Art: a blend between the colors at its two ends.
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

-- Art whose alpha an animation runs: one color, the ramp's at its middle (a gradient shows as white).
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

-- A flat stripe: a blend while the ramp runs straight across it, else cut into slices where it bends.
function Flow.stripe(region, w)
	local n = Cuts(w.u0, w.u1)
	if n == 0 then
		if w.used ~= 0 or w.cut ~= false then
			-- Whole again (or the first time): its own fill back, written afresh, its slices put away.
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
	-- The region stands clear; a slice a straight piece, each from where the one before it ends.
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
		-- An end is set again only when it moved by a part of a unit (or the slice came into use).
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
	-- (Its slices shown as it is, and at its alpha: an animation may run that, which nothing tells of.)
	Mirror(region, w)
end

-- A region laid in the ramp where it was just found to stand: the way it takes it chosen, the samples it reads
-- made, its slices told its showing.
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
				-- The first time: written afresh.
				w.used, w.cut = 0, false
				region.shyK0, region.shyK1 = nil, nil
			end
			w.flow = w.flat and Flow.flat or Flow.blend
		end
	end
	w.flow(region, w)
	Mirror(region, w)
end

local function LayRamp(region, w)
	Hook(region)
	RememberTex(region, w)
	local u0, u1, left, right = Span(region)
	w.ramped, w.left, w.right = true, left, right
	-- (Its alpha: the one it was given, else its color's own: a strip's follows the Background.)
	local _, _, _, ra = Resolve(w.color, w.alpha)
	w.ra = ra
	Hold(region, w)
	-- (A place off any screen there could be is none: its colors couldn't be looked up.)
	if u0 and abs(u0) < 1e6 and abs(u1) < 1e6 then
		-- (A place found: something is afoot on its frame, which the watch measures at every look for a while.)
		if w.held then w.held.wake = Held.pass + Held.awake end
		w.u0, w.u1 = u0, u1
		w.i0, w.i1, w.im = Place(u0), Place(u1), Place((u0 + u1) / 2)
		w.ak, w.flat = floor(w.ra * 255 + 0.5) * 16777216, region.shyFlat
		return Color(region, w)
	end
	-- No place yet: the key color, until the watch finds it on screen.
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
-- The same color, not only one close to it: a step too small to see is still set.
local function Same(a, b)
	return type(a) == "number" and not issecretvalue(a) and abs(a - b) < 1e-5
end

-- A region in its color: in the ramp when it is painted in the accent and a ramp is worn, else as it always was.
-- `a`: the alpha it has now, kept when its color carries none (Repaint's). r0, g0, b0: the color it has now, read
-- back (Again's): one that has the color already is not set again.
local function Lay(region, w, a, r0, g0, b0)
	w.due = nil
	local scope = w.scope
	local mine = w.inks and w.inks[w.color]
	if grad and not scope and not mine then
		-- (In the ramp: the accent itself, a tone made for it, or a color made from your color: Auto.)
		local tone = w.own
		if not (tone or w.accent) and w.kind ~= "ink" then tone = Auto(w.color) end
		w.tone = tone
		if w.accent or tone then return LayRamp(region, w) end
	end
	local r, g, b, na, own = Resolve(mine or (scope and scope.map[w.color]) or w.color, w.alpha)
	w.ownA = own and na or nil   -- (the alpha a color of its own carries, for Repaint's compare)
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

local function Wear(kind, region, color, g, b, a)
	local alpha = g
	local w = worn[region]
	if not w then
		-- (Whether it sits on a frame shut to us now and then: asked once.)
		w = { due = false, sealed = Held.Sealed(region) }
		worn[region] = w
	end
	-- Plain numbers: kept in the region's own list, filled in place (regions are painted often: nothing is made).
	if type(color) == "number" then
		local own = w.numbers or {}
		w.numbers = own
		own[1], own[2], own[3], own[4] = color, g, b, a
		color, alpha = own, nil
	end
	w.kind, w.color, w.alpha, w.accent, w.own = kind, color, alpha, color == Theme.Accent, TONE.of[color]
	-- (Shut to us now: laid as auras are told.)
	if w.sealed and Held.Shut(region, w) then return end
	w.scope = ScopeOf(region)
	w.inks = InksOf(region)
	-- (Its art is remembered as a ramp is first laid on it, LayRamp: a tint never ramped reads nothing.)
	Lay(region, w)
end

-- A frame's own inks: a region under it worn in one of the theme's color tables that `map` names (or in
-- Theme.Accent) wears the map's color in its place, now and when it is worn later. nil gives them back. For a
-- piece dressed in inks that aren't the theme's (the game's own greys and gold). What the map doesn't name keeps
-- the theme's color, or its scope's (Theme.Scope). Nothing so inked wears the ramp.
-- alone: `frame` is one region, and the map its own in place of its frame's.
-- Asking again for the map it has changes nothing.
function Inky.Lay(region, w)
	if w.sealed and Held.Shut(region, w) then return end
	local inks = InksOf(region)
	if inks == w.inks then return end
	local changed = (inks and inks[w.color]) ~= (w.inks and w.inks[w.color])
	w.inks = inks
	if not changed then return end
	-- (The alpha it has now kept, as a scope's change keeps it.)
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
	for region, w in pairs(worn) do Inky.Lay(region, w) end
end

-- A frame's own colors: every region under it worn through the theme (Paint, Tint, Ink in a palette table or the
-- accent) takes the palette made from r, g, b as the theme's is made from the accent, now and when it is worn
-- later; nil gives the frame back to the theme. (Words colored in markup, and numbers read off the tables, stay
-- the theme's.)
-- Asking again for the color it has changes nothing: it returns at once (a frame may ask at every layout).
-- spare(part): true for a part of the frame (a region or frame of its own) that keeps the theme's colors, and all under
-- it: its housing, say, so only what it holds takes the color.
function Theme.Scope(frame, r, g, b, spare)
	if r then
		local scope = scopes[frame]
		if scope and scope.r == r and scope.g == g and scope.b == b and scope.spare == spare then return end
		if not scope then scoped = scoped + 1 end
		-- (A new table: what stood in the old one is laid again below.)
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
			-- The alpha it has now kept, as Repaint keeps it: a texture's tint and its alpha are one value, so a
			-- button's wash faded out would come back whole over its glyph.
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

-- A region worn again as it is: a color it was worn in by a function is asked again. One worn in `from` (a
-- color, or the accent function a piece took as it was made) wears `to` in its place, its alpha kept: what a
-- housing took its accent from follows UI.SetAccent. Nothing for a region the theme doesn't wear.
function Theme.Rewear(region, from, to)
	local w = worn[region]
	if not w then return end
	if from ~= nil and w.color == from then w.color, w.accent, w.own = to, to == Theme.Accent, TONE.of[to] end
	if w.sealed and Held.Shut(region, w) then return end
	Lay(region, w)
end

-- One region in the theme's colors again.
local function Again(region, w)
	local reader = not w.ramped and READ[w.kind]
	local ok, r, g, b, a = true, nil, nil, nil, nil
	-- A region that can't be read (nameplate, secret color) is dropped, like one recolored directly. (One in
	-- the ramp can't be read either: its hooks tell when its owner takes it.)
	if reader then ok, r, g, b, a = pcall(region[reader], region) end
	if reader and not (ok and Near(r, w.r) and Near(g, w.g) and Near(b, w.b)) then
		worn[region] = nil
	else
		-- A texture's tint and its alpha are one value: a new color keeps the alpha it has now (a button's
		-- wash faded out stays out), unless the color carries its own.
		Lay(region, w, a, r, g, b)
	end
end

-- What stands on a frame out of sight (a shut window's) takes the colors as the frame comes into sight
-- (Shy.WhenSeen); the rest at once. Each frame keeps its list: filled again at every repaint, made only once.
local waiting = setmetatable({}, { __mode = "k" })   -- frame -> { n = due, region, ... }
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
-- A region put away for now (a look's part while its housing wears another look) is passed by, and takes the
-- colors as it is woken (Theme.Wake).
local asleep = setmetatable({}, { __mode = "k" })
local inSight = {}   -- frame -> in sight, asked once a repaint
-- One region as the theme changes: painted now, or once its frame is in sight.
local function RepaintOne(region, w)
	-- (A font object has no frame: every text wearing it may be in sight, so it is painted now. One shut to us now
	-- waits for auras to be told.)
	local frame = not asleep[region] and not (w.sealed and Held.Shut(region, w))
	if frame then
		-- (Only words can wear a font object: art is always on a frame.)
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
		-- (A frame the game refuses us is passed by: its regions keep their colors.)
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
		-- (A region in plain numbers keeps them whatever the theme: nothing to paint, nothing to ask.)
		if w.color ~= w.numbers then
			-- A region whose color resolves to what it was last given is skipped: nothing would be written, so its
			-- frame and its color are not read. A region its owner recolored is dropped later, at the first repaint
			-- that changes its color. (A region waiting to be painted, or in the ramp, is never skipped.)
			local kept = false
			if not (w.due or w.ramped or w.r == nil or (ramp and not w.scope)) then
				local scope = w.scope
				local r, g, b, na, own = Resolve((w.inks and w.inks[w.color]) or (scope and scope.map[w.color]) or w.color, w.alpha)
				-- (The theme's colors are never secret, and the same color gives the same numbers: compared exactly.)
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

-- Auras told again: what was passed by while shut to us takes its colors, and each group set aside is measured
-- whole.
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

-- The watch: every tick (PACE) it goes round the frames that show and hold a region in the ramp (Held's round); a
-- frame found hidden leaves the round until it shows. A look asks whether the frame itself moved. One that did, one
-- a region was given a place on, and one in a piece being moved or sized is awake for PACE.awake seconds: looked at
-- PACE.looks times a second, every region on it measured each time. One at rest is looked at PACE.calm times a
-- second, and measured whole at every PACE.rest'th look: what moves without a word (a region anchored to another
-- that moved) is found then. The frames take turns, so no tick looks at them all. What says it moved (a region
-- anchored, sized or shown again, a frame just shown, a piece let go) is measured at once (Held.Due). A region
-- found moved (or laid out only now) is laid again. With the flow on, every region shown is colored again each
-- tick from where it was last found, as the ramp drifts: its colors looked up, and only what changed written. Made
-- once, the first time a ramp is worn; it does nothing while none is.
local watching
local function Moved(region, w, group)
	local restricted = region:IsAnchoringRestricted()
	if issecretvalue(restricted) or restricted then return w.u0 ~= nil end
	local left, right = region:GetLeft(), region:GetRight()
	if issecretvalue(left) or issecretvalue(right) then return false end
	if not (left and right) then return w.u0 ~= nil end
	-- (One with no width has no place to find.)
	if not w.u0 then return right > left end
	if grad.spread == "along" then
		local u0, u1
		if group.frame then
			local fl, fr = GroupEnds(group)
			if fl and right > left then u0, u1 = (left - fl) / (fr - fl), (right - fl) / (fr - fl) end
		else
			u0, u1 = Span(region)
		end
		return not u0 or abs(u0 - w.u0) > 1e-3 or abs(u1 - w.u1) > 1e-3
	end
	return abs(left - (w.left or 0)) > 0.25 or abs(right - (w.right or 0)) > 0.25
end

-- Whether a frame has moved since it was last asked. (One the game won't measure never says so: its regions are
-- measured as a frame at rest's are.)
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

-- One frame's regions, on a tick that colors them (the flow) or looks at the frame (`look`). `whole`: every region
-- is measured.
local function Pass(group, flowing, look, whole)
	-- (A frame the game guards, out of reach now: set aside, or let go.)
	if not Held.Reach(group) then return end
	local frame, pass = group.frame, Held.pass
	local visible = frame:IsVisible()
	if not (issecretvalue(visible) or visible) then
		-- Hidden: off the round until it shows.
		group.seen = false
		Held.Park(group)
		return
	end
	if not group.seen then
		-- Just shown: measured now, whoever's turn it is.
		group.seen, group.wake, whole = true, pass + Held.awake, true
		Stirred(group)
	elseif look then
		if Stirred(group) then group.wake = pass + Held.awake end
		-- (Awake: measured at every look.)
		whole = whole or group.wake >= pass
	end
	local regions = group.regions
	if not whole then
		-- The flow alone: each region that shows, from where it was last found. Whether it shows is known from its
		-- owner showing or hiding it (its hooks): on a frame that shows, nothing else changes it.
		if not flowing then return end
		for i = 1, group.n do
			local w = group[i]
			-- (One with no place has nothing to drift: only a place found lays it again. One that left the
			-- ramp has none.)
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
			-- It left the ramp: off the list.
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

-- Nothing left on it: the frame off every list.
function Held.Empty(group)
	if group.n > 0 then return end
	Held.Delist(group)
	if Held.of[group.frame] == group then Held.of[group.frame] = nil end
end

-- One group looked at. A frame the game refuses us that no one told us of (a button of its own we were handed) is
-- said once and let go: the rest of the round goes on.
function Held.Look(group, flowing, look, whole)
	local ok, err = pcall(Pass, group, flowing, look, whole)
	if ok then
		Held.Empty(group)
	else
		Held.Drop(group)
		geterrorhandler()(err)
	end
end

-- What is due, measured whole in the order asked, a turn of PACE.turn ms a frame: a window opened lays what it
-- holds over a frame or two, never in one long one. (Until laid a region keeps the colors it last had, or the
-- key color one has before it is first found: what it always showed until the watch came by.)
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
		group.queued = false   -- (kept a key: a group made due again grows no table)
		-- (While a piece is in hand nothing is measured: its own waits for its drop (Held.Land), any other (what shows
		-- as it goes, the guides it lands on) until then too.)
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

-- The groups whose frame can't tell us it shows, a few a tick: each asked once in PACE.slow seconds.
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

-- The groups standing in a piece (its frame under UIParent), awake for a while: it is being moved or sized.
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
		-- (The next frame: the game says a restriction ended while it still holds.)
		C_Timer.After(0, Held.Unbar)
	else
		-- The screen's size or the UI's scale: everything shown stands somewhere else.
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
	local every = max(1, floor(1 / (PACE.tick * PACE.looks) + 0.5))   -- ticks from one look at a stirred frame to the next
	local calm = max(every, floor(1 / (PACE.tick * PACE.calm) + 0.5))   -- ... and at one at rest
	local whole = calm * PACE.rest                                        -- and between two that measure one at rest
	local ticker
	ticker = C_Timer.NewTicker(PACE.tick, Shy.Clocked("theme: the ramp's watch", function()
		local now = GetTime()
		local dt = now - last
		last = now
		-- (No ramp worn: the watch stops, and starts again with the next one.)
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
		-- (What is due and not yet laid: a turn here too.)
		if Held.due.first <= Held.due.last then Held.Serve() end
		local pass = Held.pass + 1
		Held.pass = pass
		Held.asked = Held.asked + 1
		-- (A piece said to be in hand that no longer is: set down here, as its drop would.)
		if Held.carried and not Held.InHand() then Held.Land(Held.carried) end
		local carried = Held.carried
		-- (Only frames that show are on the round. The list may shrink as it is gone round: from its end.)
		local round = Held.round
		for i = round.n, 1, -1 do
			local group = round[i]
			if group and carried and group.top == carried then
				-- In hand: nothing measured or laid until it is dropped. A flowing ramp drifts on from where it was.
				if flowing and group.seen then Held.Look(group, true, false, false) end
			-- (One due is laid in its turn: Held.Serve.)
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
					-- (A piece in hand: nothing else is measured either. Each drifts on from where it was. One just shown
					-- or awake is measured once the piece is let go; one at rest at its next look after.)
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

-- A piece taken in hand (SHY_HUD_MOVING: dragged, or sized by a handle) holds what it has in the ramp as it was,
-- carried with it, until it is dropped (SHY_HUD_MOVED): then laid where it now stands, once, the groups in it alone
-- (found by the frame under UIParent it stands in). Nothing on another piece goes by where it stands.
function Held.Land(top)
	if Held.carried == top then Held.carried = nil end
	-- (What waited on the drop, measured in turns from now: Held.Serve.)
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
		group.wake = 0   -- (laid where it stands: at rest, not woken by its own lay)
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
-- (No ramp worn: nothing to hold or lay.)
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

-- A frame whose content moved on it without anyone saying so (a list scrolled): what stands in its piece in the
-- ramp is measured at every look for a while.
function Theme.Stir(frame)
	if grad and frame then Held.Stir(frame) end
end

-- How many groups the watch holds, and where: on its round (their frames show), waiting to be shown, asked now and
-- then, out of reach; and how many are due to be measured.
function Theme.Watched()
	local due = Held.due
	return { round = Held.round.n, parked = Held.parked.n, slow = Held.slow.n, barred = Held.barred.n,
		due = due.last - due.first + 1, made = Held.made }
end

-- Icons: each addon icon has a grey copy (<name>Mono) that is tinted with the accent.

-- An addon's mark (a.mark, <Addon>Mark: its picture alone) is grey already and shows as it is. A mark also has a
-- sheet of itself drawn at each of FIT.sizes pixels (<Addon>MarkFit; laid left to right in rows a texel apart, as
-- FIT.cells): it is shown from the size nearest its own on screen, a texel a pixel, so it is never shrunk or
-- stretched (at a size between two the game's filtering breaks curves and slanted edges up). Larger than the
-- sheet holds, it is the mark's own file.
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

-- Pixels a unit where a region stands, or nil while it can't be told.
local function PerUnit(region)
	return Shy.Per(region)
end

-- The sheet's size nearest `units` where `region` stands, and where it is on the sheet: size, x, y (texels), and
-- the pixels a unit there; nil where that can't be told or the mark is larger than the sheet holds.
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
	-- (Its own size, where it has one: as large as the art, so a texel is a pixel.)
	if f.sized then
		local side = size and size / per or f.units
		texture:SetSize(side, side)
	end
end

-- units: how large the texture is where it fills something (an emblem); none: the texture's own size, which is
-- then set to the nearest the art is drawn at. Theme.Mark: the same, left for its owner to tint.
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

-- A texture that showed a mark, before it shows something else: the whole picture again, at the size it is given.
function Theme.Plain(texture)
	if not FIT.fitted[texture] then return end
	FIT.fitted[texture] = nil
	texture:SetTexCoord(0, 1, 0, 1)
end

-- A mark as a menu row's picture (UI.Menu's item.icon), `units` large in a menu on `region`'s scale.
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
	-- The 64x64 is only for cropping; with the whole picture shown, any size works.
	return format("|T%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t", Grey(path), size, size, r, g, b)
end

-- Accent source

-- A custom accent is a hue, a saturation and a lightness (0..1, the last two held to what reads as an accent
-- on graphite: never grey, never black, never white). The defaults are the family's original sapphire's.
Theme.SATURATION, Theme.LIGHTNESS = 0.85, 0.62
Theme.SAT_RANGE, Theme.LIGHT_RANGE = { 0.25, 1 }, { 0.40, 0.80 }
local function InRange(v, range, default)
	if type(v) ~= "number" then return default end
	return max(range[1], min(range[2], v))
end

function Theme.HueColor(hue, sat, light)
	return FromHSL(hue, InRange(sat, Theme.SAT_RANGE, Theme.SATURATION), InRange(light, Theme.LIGHT_RANGE, Theme.LIGHTNESS))
end

-- A class's color, asked of the game once a class (it makes a new color each time it is asked). nil for none, or
-- for a class or color the game keeps secret (never kept).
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

-- The accents to pick from: your class's color (mode "class": it follows the character), any class's, a
-- few of our own, or a color made on the sliders (mode "hue", no preset). A preset is its own exact color;
-- the sliders show it, and moving one makes the color your own from there (Custom).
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
	-- The metal of the game's own HUD, as its player and target frames' rings have it (their lit half).
	{ key = "bronze", name = "Bronze", hsl = { 42, 0.55, 0.59 } },
	-- (And as the game's look has it in silver: greyed and lit a cool white.)
	{ key = "silver", name = "Silver", hsl = { 210, 0.10, 0.78 } },
	-- (The steel of retail's window frames: their line's own hue, lit.)
	{ key = "steel", name = "Steel", hsl = { 40, 0.05, 0.66 } },
	{ key = "hazard", name = "Hazard", hsl = { 48, 0.95, 0.55 } },
	{ key = "phosphor", name = "Phosphor", hsl = { 128, 0.95, 0.52 } },
}
local CURATED = {}
for _, c in ipairs(Theme.CURATED) do CURATED[c.key] = c end

-- A preset's color: "class:WARRIOR" or a curated key. nil for none known.
local function PresetColor(key)
	if type(key) ~= "string" then return nil end
	local class = key:match("^class:(%u+)$")
	if class then return ClassColor(class) end
	local c = CURATED[key]
	if c then return FromHSL(c.hsl[1], c.hsl[2], c.hsl[3]) end
end

-- The ramp saved (Grad.Clean's), or nil for one color. Cleaned once while the saved table stays the same one: a
-- new ramp is always saved whole. Read only.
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
	if saved then return Theme.HueColor(Grad.Key(saved)) end   -- a ramp's key
	if db and db.mode == "hue" then
		local r, g, b = PresetColor(db.preset)
		if r then return r, g, b end
		return Theme.HueColor(db.hue, db.sat, db.light)
	end
	local r, g, b = ClassColor()
	if r then return r, g, b end
	return Theme.HueColor(Theme.SAPPHIRE)   -- before the player's class is known
end

Theme.PresetColor = PresetColor

-- The choices for a dropdown: { value, text } — your class, every class, ours, then Custom.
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

-- The one color picked, under any ramp worn: "class", a preset's key, or "custom".
function Theme.SolidPick()
	local db = core.db.theme
	if db.mode ~= "hue" then return "class" end
	if PresetColor(db.preset) then return db.preset end
	return "custom"
end

-- What the dropdown shows: "gradient" while a ramp is worn, else the one color (Theme.SolidPick).
function Theme.Pick()
	if Saved() then return "gradient" end
	return Theme.SolidPick()
end

-- The look

Theme.LOOKS = { "forged", "steel", "clear", "eclipse", "stitched", "riveted" }
local LOOKS = { forged = true, steel = true, clear = true, eclipse = true, stitched = true, riveted = true }
Theme.LOOK_DEFAULT = "forged"   -- the look worn until another is picked, and the make a look naming none wears
Theme.GAME_LOOK = "native"      -- the game's own windows, buttons and frames
local looked = Theme.LOOK_DEFAULT   -- the look the theme was last applied with

function Theme.LookChosen()
	local db = core.db and core.db.theme
	local look = db and db.look
	return LOOKS[look] and look or nil
end

function Theme.Look()
	return Theme.LookChosen() or Theme.LOOK_DEFAULT
end

-- A look of its own file, offered after the others; `options` its option list (Theme.LookOption).
local OPTIONS = {}     -- look -> its options, as declared
local stamp = 0        -- moves on whenever a look option changes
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

-- A value an option can't take (a choice no longer offered, a slider's out of range) is its default.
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

-- Saved without telling anyone (a preset sets several, then applies once).
local function KeepOption(look, key, value)
	local db = core.db.theme
	db.looks = db.looks or {}
	db.looks[look] = db.looks[look] or {}
	local o = Option(look, key)
	if o and Fits(o, value) and value ~= o.default then
		db.looks[look][key] = value
	else
		db.looks[look][key] = nil   -- (a switch's false is a value: never `and value or nil`)
	end
	if not next(db.looks[look]) then db.looks[look] = nil end
	stamp = stamp + 1
end

-- False when neither the accent, the opacity, the look, its options nor the ramp changed.
local worePlan = ""   -- the ramp the theme was last applied with (Grad.Sign)
local woreStamp = 0   -- the look options' stamp the theme was last applied with
local function Refresh()
	local r, g, b = Chosen()
	local look = Theme.Look()
	local saved = Saved()
	local plan = Grad.Sign(saved)
	if Near(r, accent[1]) and Near(g, accent[2]) and Near(b, accent[3]) and Near(Theme.Strength(), glazed) and look == looked
		and plan == worePlan and stamp == woreStamp then return false end
	looked, worePlan, grad, woreStamp = look, plan, saved, stamp
	if grad then Watch() end
	Theme.painted = Theme.painted + 1
	Compute(r, g, b)
	Sampled()   -- the ramp sampled on the palette just made
	-- (A scope's palette follows the theme's opacity: made again in place.)
	for _, scope in pairs(scopes) do Palette(scope.r, scope.g, scope.b, scope) end
	-- (The info bars' tones are made from the palette: made again before what wears them is painted.)
	if Shy.Panel and Shy.Panel.Retone then Shy.Panel.Retone() end
	Repaint()
	return true
end

-- SHY_THEME is fired inside Shy.Turns.Gather: the jobs its listeners queue are served by rank, as much as fits this
-- frame's turn at once and the rest in the next frames.
local function FireTheme() Shy:Fire("SHY_THEME") end
local function TellTheme() Shy.Turns.Gather(FireTheme) end

function Theme.Apply()
	if Refresh() then TellTheme() end
end

-- Several changes made as one (a preset worn): Theme.Batch(fn) runs fn, and what its changes would each have told
-- is told once at its end. The palette is made once, SHY_THEME fires once, then what else was asked for
-- (Theme.Later: the bar's, the slots', the health's), each once with the last it was given.
--   Theme.Batching()          -- true inside one: a setter saves and leaves the telling to its end
--   Theme.Touch()             -- something the theme's listeners read changed: SHY_THEME fires at the end
--   Theme.Later(event, ...)   -- fired after SHY_THEME at the end; false outside a batch (fire it now)
local batch   -- nil, or { depth, touched, font, later = { event -> args }, order = { event } }
function Theme.Batching() return batch ~= nil end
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

-- Themed regions change at once; SHY_THEME (skins repainting) is throttled to 10/s so a slider drags smoothly.
-- One told since (a batch's end) makes the wait's own needless.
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

local Reface   -- the theme's words set again in the font shown (made with the font, below)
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
		owed = false   -- (a wait begun before the batch has nothing left to tell)
		TellTheme()
	end
	for _, event in ipairs(b.order) do
		local args = b.later[event]
		Shy:Fire(event, unpack(args, 1, args.n))
	end
	if not ok then error(err, 0) end
end

local gradAsked = 0   -- Theme.SetGradientSoon's asks: a ramp or a color set at once outdates them

-- mode "class" or "hue"; hue 0..359, sat and light 0..1 (nil: kept as they are). Any of the three given
-- makes the color your own (a preset is let go of). A color set is one color: a ramp worn is put away.
function Theme.Set(mode, hue, sat, light)
	local db = core.db.theme
	gradAsked = gradAsked + 1
	db.gradient = nil
	db.mode = mode
	if hue then db.hue = hue end
	if sat then db.sat = InRange(sat, Theme.SAT_RANGE, Theme.SATURATION) end
	if light then db.light = InRange(light, Theme.LIGHT_RANGE, Theme.LIGHTNESS) end
	if hue or sat or light then db.preset = nil end
	Changed()
end

-- Picks one of Theme.Picks(): your class (it follows the character), a preset, "custom" (your own color, from
-- the one in use now) or "gradient" (the ramp you wore last, Rainbow Road the first time). The sliders are given
-- the color's hue, saturation and lightness. Any pick but the gradient is one color: a ramp worn is put away.
function Theme.SetPick(value)
	local db = core.db.theme
	if value == "gradient" then return Theme.SetGradientPick("kept") end
	local _, h, s, l = Theme.Mode()
	gradAsked = gradAsked + 1
	db.gradient = nil
	if value == "class" then
		db.mode, db.preset = "class", nil
	elseif value == "custom" then
		db.mode, db.preset = "hue", nil
	elseif PresetColor(value) then
		db.mode, db.preset = "hue", value
		h, s, l = ToHSL(PresetColor(value))
	else
		return
	end
	db.hue, db.sat, db.light = floor(h + 0.5) % 360, InRange(s, Theme.SAT_RANGE, Theme.SATURATION), InRange(l, Theme.LIGHT_RANGE, Theme.LIGHTNESS)
	Changed()
end

local strengthAsked = 0   -- Theme.StrengthSoon's asks: one set at once outdates them
function Theme.SetStrength(percent)
	strengthAsked = strengthAsked + 1
	core.db.strength = max(Theme.LEAST, min(100, percent))
	Changed()
end

-- A color picked as a slider is dragged: every paint on screen follows a change, so none is applied while the
-- drag goes on. The last asked for goes on once the slider has rested REST seconds (let go, or held still).
local REST = 0.3
local pending
local asked = 0
function Theme.SetSoon(mode, hue, sat, light)
	pending = pending or {}
	pending.mode = mode
	pending.hue, pending.sat, pending.light = hue or pending.hue, sat or pending.sat, light or pending.light
	asked = asked + 1
	local mine = asked
	C_Timer.After(REST, function()
		if mine ~= asked then return end   -- moved again since
		local p = pending
		pending = nil
		Theme.Set(p.mode, p.hue, p.sat, p.light)
	end)
end

-- The Background strength the same way: the last asked for goes on once the slider has rested.
function Theme.StrengthSoon(percent)
	strengthAsked = strengthAsked + 1
	local mine = strengthAsked
	C_Timer.After(REST, function()
		if mine == strengthAsked then Theme.SetStrength(percent) end
	end)
end

-- The ramp. A ramp set is saved as Grad.Clean makes it (nil: one color), and kept as the one worn last.
function Theme.Gradient()
	return Saved()
end

-- Which of Theme.GRADIENTS the ramp in use is (its stops and midpoints, whatever its spread and flow), "own"
-- for one of your own, nil for one color.
function Theme.GradientPick()
	return Theme.GradientKey(Saved())
end

-- The same for any ramp `g` (a page's plan): its GRADIENTS key, "own", or nil for none.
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
	gradAsked = gradAsked + 1
	SaveGradient(g)
end

-- A ramp being made in the editor: none is applied while a drag goes on; the last asked for goes on once it has
-- rested REST seconds. (The editor draws its own ramp as it moves.)
function Theme.SetGradientSoon(g)
	gradAsked = gradAsked + 1
	local mine, copy = gradAsked, Grad.Clean(g)
	C_Timer.After(REST, function()
		if mine == gradAsked then SaveGradient(copy) end
	end)
end

-- key: one of Theme.GRADIENTS (as it is offered: its spread too), "kept" (the ramp worn last, Rainbow Road the
-- first time) or nil for one color.
function Theme.SetGradientPick(key)
	if key == nil then return Theme.SetGradient(nil) end
	if key == "kept" then return Theme.SetGradient(Grad.Clean(core.db.theme.kept) or GRADIENT.rainbow.ramp) end
	local item = GRADIENT[key]
	if item then Theme.SetGradient(item.ramp) end
end

-- The ramp in use; one color is a ramp of one stop.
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

-- The accent's source: its mode, then the hue, saturation and lightness of the color in use (a class's or a
-- preset's read off its color, a ramp's key, held to the sliders' ranges; your own as you made it).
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
-- How unit frames ("frames") and nameplates ("plates") are built in a theme, as metadata. A style is a named table.
-- A preset names one of each kind (`frames`, `plates`). Naming none wears none: each piece builds itself as ever.
-- The pieces ask here. They never name a look or a preset.
--   over:  values laid over the piece's own layout tables (Theme.StyleWear)
--   parts: what a setting left on "look" stands for (Theme.StylePart). Any other pick is the player's and stands.
--   art:   its own art by atlas name, { file, left, right, top, bottom, width, height } (Theme.StyleArt)
--   Hold:  a function that asks for its files (Shy.Load.Art), run as the style goes on
do
	Theme.STYLE_KINDS = { "frames", "plates" }
	local STYLES = { frames = {}, plates = {} }
	local laid = {}   -- [root] = { key, undo = { { table, key, old value } } }
	local held = {}   -- [kind] = the style its piece laid last, false for none

	function Theme.AddStyle(kind, key, def)
		def.key = key
		STYLES[kind][key] = def
		return def
	end

	-- Whether this client has the style.
	function Theme.HasStyle(kind, key)
		return key ~= nil and STYLES[kind] ~= nil and STYLES[kind][key] ~= nil
	end

	-- The key of the style worn, or nil.
	function Theme.StyleKey(kind)
		local key = core.db.theme[kind]
		return key and STYLES[kind][key] and key or nil
	end

	function Theme.Style(kind)
		local key = Theme.StyleKey(kind)
		return key and STYLES[kind][key] or nil
	end

	-- Saved and applied at once. nil: none.
	function Theme.SetStyle(kind, key)
		key = key and STYLES[kind][key] and key or nil
		if core.db.theme[kind] == key then return end
		core.db.theme[kind] = key
		if batch then batch.touched = true else TellTheme() end
	end

	-- The style a piece shows: the one it laid last (Theme.StyleWear), which in a fight may not be the one worn yet.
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

	-- A table of named values goes into the table already there. A list, or a value, replaces what is there.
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

	-- Lays the worn style's `over` on a piece's tables (`root`), in place, the last style's taken off first.
	-- True when the tables changed. The piece then lays itself out again.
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
		if style and style.Hold then style.Hold() end   -- its files asked for before its pieces draw
		return true
	end
end

-- Presets

Theme.PRESETS = {
	{ key = "shy", house = true, desc = "The default: forged steel in your class color.",
		look = "forged", accent = "class", bar = "auto", slot = "auto", health = "class" },
	-- (The game's own look, the starter: offered next to the house's, in sight on the first row. Its metal two ways.)
	{ key = "bronze", name = "Native Bronze", desc = "The game's own window frame, metal and font. What's yours looks like part of the game.",
		look = "native", accent = "bronze", bar = "auto", slot = "band", health = "game", font = "friz", options = { metal = "bronze", tint = false } },
	{ key = "silver", name = "Native Silver", desc = "The game's own frames, font and bars, in silver.",
		look = "native", accent = "silver", bar = "auto", slot = "band", health = "game", font = "friz", options = { metal = "silver", tint = false } },
	-- (Windows in retail's frame: the look "retail". Unit frames and nameplates in retail's art: the unit styles "retail".)
	{ key = "retail", name = "Retail", desc = "Your windows, unit frames and nameplates the way retail draws them.",
		look = "retail", accent = "steel", bar = "auto", slot = "band", health = "game", font = "friz",
		frames = "retail", plates = "retail" },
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
	-- The starter: what's ours in the game's own frame, metal and font, so it looks like part of the game (Theme.Starter).
	{ key = "heritage", name = "Heritage", desc = "The game's own bronze frame, just as the login screen shows it.",
		look = "heritage", accent = "gold", bar = "auto", slot = "band", health = "game", font = "friz", options = { color = "game" } },
	{ key = "royal", name = "Royal", desc = "The game's own frame in polished crimson.",
		look = "heritage", accent = "crimson", bar = "auto", slot = "band", health = "class", font = "friz", options = { shine = 75, frame = "bold" } },
	-- In a ramp (accent "gradient", gradient a Theme.GRADIENTS key).
	{ key = "rainbowroad", name = "Rainbow Road", desc = "A dark slab glowing in every color of the rainbow, across your screen.",
		look = "eclipse", accent = "gradient", gradient = "rainbow", bar = "auto", slot = "trail", ground = "road", health = "class", text = "shadow", textStrength = 1 },
	{ key = "aurora", name = "Aurora", desc = "Frosted glass lit by the northern lights.",
		look = "clear", accent = "gradient", gradient = "aurora", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1,
		strength = 72 },   -- (a ramp's light through the glass: what a piece holds wants a little more behind it)
	{ key = "dusk", name = "Dusk", desc = "Forged steel in the colors of a sunset, with rounded bars.",
		look = "forged", accent = "gradient", gradient = "dusk", bar = "classic", slot = "band", health = "class", text = "shadow", textStrength = 1 },
	{ key = "forgefire", name = "Forgefire", desc = "Riveted steel trimmed in gold running to red on every piece.",
		look = "riveted", accent = "gradient", gradient = "molten", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1 },
	{ key = "felfire", name = "Felfire", desc = "Black hide glowing at its edges in fel green flaring to yellow.",
		look = "stitched", accent = "gradient", gradient = "fel", bar = "auto", slot = "auto", health = "accent", text = "shadow", textStrength = 1,
		options = { leather = "seared" } },
	{ key = "spellglass", name = "Spellglass", desc = "Glass in a steel rim, lit from frost blue to rose.",
		look = "steel", accent = "gradient", gradient = "arcane", bar = "auto", slot = "auto", health = "class", text = "shadow", textStrength = 1,
		strength = 72 },   -- (a ramp's light through the glass: what a piece holds wants a little more behind it)
}
local PRESET = {}
for _, preset in ipairs(Theme.PRESETS) do PRESET[preset.key] = preset end
local PARTS = { "look", "accent", "bar", "slot", "ground", "health", "gradient", "font", "text", "textStrength", "frames", "plates" }

-- The Background strength and the Icon wells a look is at its best at (percents): a preset puts its look's on as it
-- goes on (or its own, `strength` and `wells` on the preset), so a theme is seen as it was made to be seen; the
-- sliders are yours from there (neither is part of what makes a preset the one worn). Every look names its own
-- (`strength`, `wells`: UI.LookMeta). Forged names none: the default is its own.
local function Best(look, what)
	return Shy.UI and Shy.UI.LookSays and Shy.UI.LookSays(what, look) or nil
end
function Theme.BestStrength(look) return Best(look or Theme.Look(), "strength") end
function Theme.BestWells(look) return Best(look or Theme.Look(), "wells") end

function Theme.PresetPicks()
	local list = {}
	for _, preset in ipairs(Theme.PRESETS) do list[#list + 1] = { value = preset.key, text = preset.name } end
	list[#list + 1] = { value = "own", text = "Your own" }
	return list
end

-- Its look's options as a preset would have them: what it says, the rest at their defaults.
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
	parts.font = parts.font or Theme.FONT   -- a preset naming no font wears the default
	parts.text = parts.text or false        -- naming no text effect: the look's own
	parts.textStrength = parts.textStrength or 0
	for _, kind in ipairs(Theme.STYLE_KINDS) do parts[kind] = parts[kind] or false end   -- naming no style: none
	parts.options = PresetOptions(preset)
	return parts
end

-- The accent a preset wears: its color, or its ramp's key. (Your class's color has none to tell.)
function Theme.PresetAccent(key)
	local preset = PRESET[key]
	if not preset then return nil end
	local ramp = preset.accent == "gradient" and GRADIENT[preset.gradient]
	if ramp then return Theme.HueColor(Grad.Key(ramp.ramp)) end
	return PresetColor(preset.accent)
end

-- What is worn now, as a preset's parts.
local function Worn()
	return { look = Theme.Look(), accent = Theme.Pick(), bar = Shy.Skin.Bar(), slot = Shy.Slot.Style(), ground = Shy.Slot.Ground(),
		health = Shy.Skin.HealthColor(),
		gradient = Theme.GradientPick(), font = Theme.Font(), text = Theme.TextChosen() or false, textStrength = Theme.TextStrength(),
		frames = Theme.StyleKey("frames") or false, plates = Theme.StyleKey("plates") or false }
end

-- `parts.options` (the look's option values) is matched when given; else the options worn now. So are `parts.font`,
-- `parts.text` and `parts.textStrength`: else what is worn now. A preset naming no font wears the default, one naming
-- no text effect the look's own (false), at no strength.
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
			-- (A preset naming no icon background wears its look's own.)
			if part == "ground" then have, want = have or Shy.Slot.Ground(), want or "auto" end
			-- (A preset naming no unit style wears none.)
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

-- The theme a profile starts in, until one is picked: the game's own bronze (the "bronze" preset). Worn once, on a
-- profile that has never had a look picked. True when it put it on.
Theme.STARTER = "bronze"
function Theme.Starter()
	if Theme.LookChosen() then return false end
	Theme.SetPreset(Theme.STARTER)
	return true
end

-- How many points larger unit frames draw names in the theme worn, for its letters to read well: the preset's own
-- `names`, else its look's (the game's own look as the game draws them; our looks' faces a point larger). ShyFrames'
-- Name size setting can override it.
function Theme.NameBoost()
	local preset = PRESET[Theme.PresetWorn()]
	if preset and preset.names then return preset.names end
	return Shy.UI and Shy.UI.LookSays and Shy.UI.LookSays("names") or 1
end

-- Worn as one change: everything on screen is dressed once.
-- Everything in the ramp written whole again, as it is on a reload: nothing skipped as already there. (Another look
-- worn in between may have put its own art on a region and left the colors it had on our list.)
local Afresh = {}   -- (also the empty list of a region with no slices)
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
	if preset.gradient then Theme.SetGradientPick(preset.gradient) else Theme.SetPick(preset.accent) end
	Shy.Skin.SetBar(preset.bar)
	Shy.Slot.SetStyle(preset.slot)
	Shy.Slot.SetGround(preset.ground or "auto")
	Shy.Skin.SetHealthColor(preset.health)
	Theme.SetFont(preset.font or Theme.FONT)
	for _, kind in ipairs(Theme.STYLE_KINDS) do Theme.SetStyle(kind, preset[kind]) end
	core.db.theme.textStrength = (preset.textStrength or 0) > 0 and preset.textStrength or nil
	Theme.SetTextEffect(preset.text)   -- nil: the look's own
	-- Seen as it was made to be seen: its Background and its Icon wells.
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
-- Shy's own words (titles, headers, tabs, buttons, labels: Theme.Face) are set in the theme's font, a part of it as
-- the look and the accent are. Names and numbers and running text (chat) keep their readable faces whatever is
-- picked. A font has the Latin alphabet; Cyrillic falls back to its own `russian` file or the rounded font, Korean
-- and Chinese to Blizzard's (UI.TitleFont's family). The game's own fonts are used from the client, never shipped.
-- A lettering face cramps under `least` units (each judged at 9 to 16 at 1.22 pixels a unit): smaller words
-- (a button, a tab, a caption under a title) are set in its `pair` instead, the default unless it names one.
-- `ink`: how far its capitals' middle stands under the middle of the line the game sets it on, a share of its size.
-- The game puts a line's baseline at its ascender's share of the line (the font's hhea ascender and descender), so
-- ink = (ascender - cap height / 2) / (ascender + descender) - 0.5, from each file's own metrics (the game's two fonts,
-- read nowhere here, are taken as centred). Words centred on something are raised by it (UI.TitleLift).
Theme.FONT = "lilita"
Theme.FONTS = {
	{ key = "lilita", name = "Lilita One", desc = "Round and bold, the default lettering.", file = Shy.FONT, ink = 0.001 },
	{ key = "bangers", name = "Bangers", desc = "Comic book lettering, all in capitals.", file = Shy.MEDIA .. "Bangers.ttf", least = 14, ink = -0.018 },
	{ key = "stencil", name = "Saira Stencil", desc = "Sprayed through a stencil, like crates and hazard signs.", file = Shy.MEDIA .. "SairaStencilOne.ttf", least = 12,
		ink = 0.003 },
	{ key = "staatliches", name = "Staatliches", desc = "Tall capitals, like plates stamped in a foundry.", file = Shy.MEDIA .. "Staatliches.ttf", least = 13,
		ink = -0.018 },
	{ key = "rocker", name = "New Rocker", desc = "Rough-cut gothic, like a sign burnt into wood.", file = Shy.MEDIA .. "NewRocker.ttf", least = 13, ink = -0.031 },
	{ key = "rye", name = "Rye", desc = "Old western wood type, like a saddle maker's sign.", file = Shy.MEDIA .. "Rye.ttf", least = 13, ink = -0.014 },
	{ key = "friz", name = "Friz Quadrata", desc = "The game's own lettering.", file = "Fonts\\FRIZQT__.TTF", russian = "Fonts\\FRIZQT___CYR.TTF" },
	{ key = "morpheus", name = "Morpheus", desc = "The lettering of the game's quest titles.", file = "Fonts\\MORPHEUS.ttf", russian = "Fonts\\MORPHEUS_CYR.ttf",
		least = 14, pair = "friz" },
}
local FONT = {}
for _, f in ipairs(Theme.FONTS) do FONT[f.key] = f end
local previewing   -- the font shown for now (Theme.PreviewFont); nil: the one worn

function Theme.Font()
	local db = core.db and core.db.theme
	local key = db and db.font
	return FONT[key] and key or Theme.FONT
end

-- The font on screen: the one previewed, else the one worn.
function Theme.FontShown()
	return previewing or Theme.Font()
end

-- The `ink` of the face words of `size` are set in (the one on screen, or its pair under its `least`).
function Theme.FontInk(size)
	local f = FONT[Theme.FontShown()] or FONT[Theme.FONT]
	if size and f.least and size < f.least then f = FONT[f.pair or Theme.FONT] end
	return f.ink or 0
end

-- Where words stand on their line, as shares of their size, from the face's own measures (Shy.Faces): its baseline
-- down from the line's top (the game puts it at the ascender's share of the line) and how tall its capitals stand.
-- For the theme's font on screen at `size` (its pair under its `least`), or for the face of `file` (the rounded one
-- for names and numbers). A face not measured is taken as Lilita One.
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

-- A font's files by alphabet ({ roman, russian }) and the key of the face they are; nil: the one on screen. With a
-- size: under the font's `least`, its pair's.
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

-- Every font string set in the theme's font: font string -> { size, flags, the font object it was given }.
local faced = setmetatable({}, { __mode = "k" })
local Effect = {}   -- the text effect's state and steps ("The text effect" below)

-- A font object brings its own alignment, color and shadow: the string keeps its own.
local function Dress(fs, object)
	local h, v = fs:GetJustifyH(), fs:GetJustifyV()
	local r, g, b, a = fs:GetTextColor()
	local sx, sy = fs:GetShadowOffset()
	local sr, sg, sb, sa = fs:GetShadowColor()
	fs:SetFontObject(object)
	-- (Each put back only when it was read whole.)
	if type(h) == "string" then fs:SetJustifyH(h) end
	if type(v) == "string" then fs:SetJustifyV(v) end
	if type(r) == "number" and type(g) == "number" and type(b) == "number" then fs:SetTextColor(r, g, b, a) end
	if type(sx) == "number" and type(sy) == "number" then fs:SetShadowOffset(sx, sy) end
	if type(sr) == "number" and type(sg) == "number" and type(sb) == "number" then fs:SetShadowColor(sr, sg, sb, sa) end
end

-- Sets Shy's own words in the theme's font at `size` and `flags`, and keeps them in it when it changes. With `key`:
-- in that font, for good (a sample of it). Returns the font string.
function Theme.Face(fs, size, flags, key)
	local f = not key and faced[fs]
	if f and f.size == size and f.flags == flags and not f.owed then
		-- (Asked again as it is worn: the effect may have outlined it. Nothing set, nothing lettered again.)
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

-- A font string given a title font another way (UI.TitleFont's object through a kit or a helper) follows the
-- theme's font from now on; any other font string is left alone.
function Theme.Follow(fs)
	local made = fs and Shy.UI.TitleFontMade(fs:GetFontObject())
	if made then
		faced[fs] = { size = made.size, flags = made.flags, object = fs:GetFontObject() }
		Effect.Mark(fs, false)
	end
end

-- Every followed string in the font on screen now. One given another font since keeps it and is let go.
-- (One shut to us now, on an aura's button, is dressed as auras are told: Effect.later.)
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
	Effect.All()   -- a font outlined by the client is chosen again with the effect
	Shy:Fire("SHY_FONT", Theme.FontShown())
end

-- Saved and on screen at once (a preview is let go of). In a batch, set at its end.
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

-- Everything on screen in `key` for now, nothing saved (a font hovered in a list); nil: the one worn again.
function Theme.PreviewFont(key)
	local was = Theme.FontShown()
	previewing = FONT[key] and key or nil
	if Theme.FontShown() ~= was then Refont() end
end

-- The text effect
--
-- What Shy's own words wear to stand off what is behind them: nothing, a shadow, or an outline as comics letter
-- (light words outlined in black). Every string set through Theme.Face or Theme.Follow wears it, any other of Shy's
-- own (a button's label) through Theme.Letter. A shadow is black under light words and a soft white under dark ones,
-- cast 1 to 2 units by its strength. The effect never changes a string's ink, but for words an owner letters for
-- their ground (a caption). The client outlines in black only (a font's OUTLINE flag): light words in the title font
-- take it; dark words take a shadow. A caption's words (Theme.Letter with a ground) take the ink that reads on it:
-- dark ones stand plain there, as letterers leave them; light ones not in the title font, at 14 units and up, are
-- outlined in copies: four black copies a pixel off each diagonal, under them, kept in step with the words (their
-- text, font, alignment, wrapping, alpha and showing), for Effect.MAX strings at most. A control's words (a button's,
-- a dropdown's value: Theme.Letter with no ground) wear a shadow at the most. A string is lettered the frame after it
-- is set, so what its owner gives it as it is made (a shadow of its own) is worn over; a later change of its own is
-- too.
Theme.TEXT = "shadow"
Theme.TEXTS = {
	{ key = "plain", name = "Plain", desc = "Plain letters." },
	{ key = "shadow", name = "Shadow", desc = "A shadow under the letters, for bright or busy backgrounds." },
	{ key = "outline", name = "Outline", desc = "Light letters outlined in black, like a comic." },
}
Effect.MAX = 256
Effect.COPY_LEAST = 14   -- under this size four copies read as a blur, not an outline
Effect.rank = {}
for i, t in ipairs(Theme.TEXTS) do Effect.rank[t.key] = i end
Effect.lettered = setmetatable({}, { __mode = "k" })   -- font string -> { own, least, ground, copies, hooked }
Effect.shades = setmetatable({}, { __mode = "k" })     -- font string -> its own shadow (Theme.ShadeOn)
Effect.byLook = {}   -- look -> the effect it is lettered in unless one is picked
Effect.copied = 0    -- sets of copies made
Effect.dirty = {}
Effect.DIAGONALS = { { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }
-- A string's own calls the copies follow at once; and those after which it is lettered again.
Effect.SYNC = { "SetText", "SetFormattedText", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetAlpha", "Show", "Hide", "SetShown" }
Effect.AGAIN = { "SetTextColor", "SetFontObject", "SetFont", "SetShadowOffset", "SetShadowColor" }

-- The effect picked, or nil when none is (the look's own is worn).
function Theme.TextChosen()
	local db = core.db and core.db.theme
	return db and Effect.rank[db.text] and db.text or nil
end

-- The effect on screen: a preview's, the one picked, the look's own, or a shadow.
function Theme.TextEffect()
	return Effect.preview or Theme.TextChosen() or Effect.byLook[Theme.Look()] or Theme.TEXT
end

-- How deep a shadow is, 0 (1 unit) to 1 (2 units).
function Theme.TextStrength()
	local db = core.db and core.db.theme
	local v = db and tonumber(db.textStrength)
	return v and max(0, min(1, v)) or 0
end

-- A look's own effect (UI.LookKind's `text`), worn while none is picked.
function Theme.SetLookText(look, key)
	Effect.byLook[look] = Effect.rank[key] and key or nil
end

-- Light ink wants a dark outline and shadow; dark ink a light one. Dark is near black (the ink on a bright caption):
-- a saturated color of middling brightness (an epic's purple, a rare's blue) is light here, since a pale shadow
-- under it reads as a second copy of the words, not as a shadow.
Effect.DARK = 0.06   -- linear luminance under which ink counts as dark
function Effect.Light(fs)
	local r, g, b = fs:GetTextColor()
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or type(r) ~= "number" then return true end
	return Luminance(r, g, b) > Effect.DARK
end

Effect.outlined = {}   -- flags -> the same, outlined (asked for every string lettered)
function Effect.Outlined(flags)
	flags = flags or ""
	local done = Effect.outlined[flags]
	if done then return done end
	done = flags
	if not flags:find("OUTLINE", 1, true) then done = flags == "" and "OUTLINE" or flags .. ", OUTLINE" end
	Effect.outlined[flags] = done
	return done
end

-- The copies take the words' make: text, font, alignment, wrapping, alpha and showing; in their own ink, unshadowed.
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

-- Four copies a screen pixel off each diagonal, under the words, in `ink` (0 black, 1 white).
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

-- The size its words are set at (a title font's, else its own font's).
function Effect.Size(fs)
	local f = faced[fs]
	if f then return f.size end
	local _, size = fs:GetFont()
	return type(size) == "number" and not issecretvalue(size) and size or 0
end

-- What a lettered string wears: the effect, whether its ink is light, and whether the client outlines it.
function Effect.Worn(fs, l)
	-- Held plain by its owner (found words on badges: Theme.HoldPlain).
	if l.plain then return "plain", Effect.Light(fs), false end
	local effect = Theme.TextEffect()
	-- A control's words (a button's, a dropdown's value: lettered with no ground) wear a shadow at the most.
	if l.control then effect = (effect ~= "plain" or l.least) and "shadow" or "plain" end
	if not l.control and l.least and Effect.rank[l.least] > Effect.rank[effect] then effect = l.least end
	local light = Effect.Light(fs)
	-- Dark words on their caption stand plain, as a letterer leaves them: the face is held for their ink
	-- (Theme.FaceFor), and anything round them only thickens them (white copies swamp words at a title's size).
	if l.ground and not light then effect = "plain" end
	-- A string in the title font with light words is outlined by the client: its font with the OUTLINE flag.
	return effect, light, effect == "outline" and light and faced[fs] ~= nil
end

local function Letter(fs, l)
	local effect, light, native = Effect.Worn(fs, l)
	l.light = light
	local f = faced[fs]
	-- (Its font asked for again only when it or the outline changed: a font of the theme's is made by name.)
	if f and fs:GetFontObject() == f.object and (l.fontFor ~= f.object or l.native ~= native) then
		local want = Shy.UI.TitleFont(f.size, native and Effect.Outlined(f.flags) or f.flags)
		if want ~= f.object then
			f.object = want
			Dress(fs, want)
		end
		l.fontFor, l.native = f.object, native
	end
	-- Any other outline is copied only round words an owner letters for their ground (a caption), large enough
	-- for four copies to read as an outline, while there is room; else the words wear a shadow.
	local copied = effect == "outline" and not native and l.own and l.ground ~= nil and Effect.Size(fs) >= Effect.COPY_LEAST
		and (l.copies ~= nil or Effect.copied < Effect.MAX)
	if effect == "outline" and not native and not copied then effect = "shadow" end
	local shade = effect == "shadow" and Effect.shades[fs]
	if shade then
		-- Words on a face of their own: the shadow it asks for (Theme.ShadeOn), as deep as the strength says.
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

-- Words on a frame the game shows with a secret (an aura's button) are shut to us while auras are secret: lettered
-- once auras are told again (Held.Unbar).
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

-- Lettered now. (Its own calls made here are the effect's: the hooks let them be.)
function Effect.Apply(fs)
	local l = Effect.lettered[fs]
	if not l or (l.sealed and Effect.Shut(fs, l)) then return end
	-- (A string whose calls are wrapped reports every later change itself: a lettering already asked for is done here.)
	if l.hooked then Effect.dirty[fs] = nil end
	Effect.busy = true
	local ok, err = pcall(Letter, fs, l)
	Effect.busy = false
	if not ok then geterrorhandler()(err) end
end

-- Words out of sight wait for their nearest hidden ancestor, all together: one wait per hidden window or tab
-- (Shy.WhenSeen), not one per string or row, so a page of hidden rows costs a single list.
-- Effect.Unseen(fs, l, mode) -> true while it waits; false: its frame is in sight.
Effect.unseen = setmetatable({}, { __mode = "k" })   -- hidden ancestor -> weak-value list of waiting strings
Effect.lists = {}       -- emptied lists, used again
Effect.LISTS = 64       -- emptied lists kept at the most
Effect.LIST_MT = { __mode = "v" }
Effect.visAt = nil
Effect.vis = setmetatable({}, { __mode = "k" })
Effect.shut = setmetatable({}, { __mode = "k" })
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
	-- Font objects (like ObjectiveTrackerHeaderFont) have no GetParent or visibility; apply immediately.
	if type(fs.GetParent) ~= "function" then return false end
	-- (A string of a frame the game shuts to us may refuse even this: it waits on its own, as Shy.WhenSeen says.)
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

-- (Words out of sight are lettered as they come into sight. Words in sight are lettered in turns, in the first
-- rank: the effect decides whether they read on the new ground, which changed at once.)
Effect.wore = {}   -- the effect, strength, look and font every string was last lettered for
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

-- Lettered the next frame (once, however often it is asked); words out of sight as they come into sight. (A title
-- is lettered at once all the same: its outline is a font of its own, wider, and its owner may measure it.) The two
-- lists take turns: one is lettered while the other gathers.
Effect.spare = {}
Effect.Late = Shy.Clocked("theme: words lettered", function()
	Effect.waiting = false
	local list = Effect.dirty
	Effect.dirty, Effect.spare = Effect.spare, list
	local lettered = Effect.lettered
	for fs in pairs(list) do
		list[fs] = nil
		local l = lettered[fs]
		-- (Shut to us now: lettered as auras are told.)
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

-- (Shy's own strings only: their methods are wrapped where they stand, nothing of the game's is hooked.) A method
-- is wrapped once for every string that has it: the wrapper is told its string, so thousands of strings share a
-- few dozen. A method it lacks is left out (an edit box formats and wraps nothing): nil.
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
-- Its ink changed: lettered again only when it turned light or dark (all the effect reads of it).
function Effect.Inked(fs)
	local l = Effect.lettered[fs]
	if l and l.light ~= nil and Effect.Light(fs) == l.light then return end
	Effect.Soon(fs)
end

-- A string wears the effect from the next frame; one of Shy's own (`own`) is kept in it as it changes.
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

-- Words of Shy's own that are no title and no caption (a name, a figure, a line of a list: UI.Words and UI.Text
-- make them) wear the effect, at the least a shadow, so they read on any look's ground (a galaxy's sky, a bright
-- accent). Laid the frame after and again as the theme changes; nothing of the string is wrapped, so words set every
-- frame cost nothing more. Returns the font string.
function Theme.Wear(fs)
	Effect.Mark(fs, false)
	Effect.lettered[fs].least = "shadow"
	return fs
end

-- A string of Shy's own words wears the effect too, from now. Lettered with no ground it is a control's words (a
-- button's label, a dropdown's value): its ink is never touched and it wears a shadow at the most, never an outline.
-- opts.least: an effect it wears at the least ("shadow" on see-through ground), false: none again. opts.ground: the
-- color it stands on (a palette table or a function: a caption behind a title), its ink then the readable one on it
-- (Theme.OnColor): dark words stand plain on it, light ones are outlined in black, in copies where the client can't
-- (14 units and up); false lets go (its owner inks it again; a title is a title again). Returns the font string.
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

-- Lettered now rather than the next frame, for whoever measures the words (a hover's title): an outlined title wears
-- another font, wider than the plain one. Returns the font string.
function Theme.LetterNow(fs)
	Effect.Apply(fs)
	return fs
end

-- Words held plain for a while, whatever the effect: found words on badges, where a shadow or outline would muddy
-- the ink on them (UI.Marks). One effect serves a string's every word, so the whole string stands plain. on false:
-- the effect again. False for a string that wears no effect (its owner sets its shadow itself).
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

-- Words that stand on a face of their own (a button's) wear the shadow it asks for wherever the effect is a shadow:
-- shade(fs, strength) -> dx, dy, r, g, b, a (strength the setting's, 0 to 1); nil lets go. Lettered again at once.
function Theme.ShadeOn(fs, shade)
	Effect.shades[fs] = shade
	Effect.Mark(fs, true)
	Effect.Apply(fs)
end

-- Saved and worn at once; nil: the look's own again (a preview is let go of).
function Theme.SetTextEffect(key)
	core.db.theme.text = Effect.rank[key] and key or nil
	Effect.preview = nil
	if batch then return Theme.Touch() end   -- (lettered by SHY_THEME at its end)
	Effect.All()
	TellTheme()
end

-- Every string in `key` for now, nothing saved (an effect hovered in a list); nil: the one worn again.
function Theme.PreviewTextEffect(key)
	Effect.preview = Effect.rank[key] and key or nil
	Effect.All()
end

-- 0 to 1, saved and on screen at once (from a slider: everything else is told once it rests).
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

-- A look's, an effect's or a font's change: every string lettered again. A change of colors alone letters only what it can
-- turn: words whose ink turned light or dark, and words on a face of their own (its shadow is that face's). Our own
-- strings hear their ink change themselves (Effect.Hook).
-- (Asked as it comes into sight: its ink may be worn only then.)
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

-- Where letters stand
--
-- How the client stands a string's letters in the string's box (measured in game: strings in every font of the
-- theme's, with and without the outline, each on its box):
--   an outlined string's box is wider than the same words plain by the outline's room, half of it at each end, and,
--   set from the left in a box wider than its words, its letters begin that half in (a plain string's begin at its
--   left);
--   a box is wider than its letters' own run (their advances) by that room and by what the last letter leans past
--   its advance (a slanted face: 3 or 4 pixels after a digit), which is all at its right end;
--   so a string as wide as its words, set by its centre, stands its letters left of the point (1 to 2 pixels).
-- Words that must stand on a point are seated by their ink (Theme.Centre, below); an outlined line that must begin
-- where a plain one does is set its lead to the left (Theme.Lead).
--   Theme.Lead(fs) -> units             -- how far in from the string's left its letters begin, lettered as it is worn
--   Theme.Run(fs) -> run, wide          -- how long its letters' run is, and the string itself; nil where it can't be told
Effect.rulers = setmetatable({}, { __mode = "k" })   -- a parent -> its hidden string, to measure with
Effect.ROOM = 8   -- a centred string's box, wider than its words by this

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
	-- A title is lettered the frame after it is set: taken as it will be worn, not as it is this frame.
	local l, f = Effect.lettered[fs], faced[fs]
	local outlined
	if l and f then
		local _, _, native = Effect.Worn(fs, l)
		outlined = native or (f.flags or ""):find("OUTLINE", 1, true) ~= nil
	else
		outlined = flags:find("OUTLINE", 1, true) ~= nil
	end
	if not outlined then return 0 end
	-- Half of what the outline widens a string by, measured where the string stands (its parent's scale).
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

-- The words twice over are wider than the words once by their run alone: whatever room the client adds to a box
-- is in both.
function Theme.Run(fs)
	local text = fs:GetText()
	if text == nil or issecretvalue(text) or text == "" then return nil end
	local once, twice = fs:GetUnboundedStringWidthForText(text), fs:GetUnboundedStringWidthForText(text .. text)
	if type(once) ~= "number" or type(twice) ~= "number" or issecretvalue(once) or issecretvalue(twice) or twice <= once then return nil end
	return twice - once, once
end

-- Words on a point (a number in a ring, a letter on a mark): the one way, for any face at any size.
--   Theme.Centre(fs, to, x, y, point, unasked)   -- the middle of its ink on to's middle (or its `point`), (x, y)
--                                -- off, and kept there as its words or its font change (the string's own
--                                -- setters are wrapped where it stands). unasked: a string on a nameplate, which
--                                -- may not be asked its scale (the screen's is taken)
-- Across, by the ink itself: the letters' run (Theme.Run's way) from where the game says the first letter's box
-- begins (its own answer, asked of a string of ours set the same way; the outline's lead where it gives none),
-- less the empty room the face leaves beside its first and last letters (Shy.Faces). Down, by the face's figures (all digits) or its
-- capitals: the game centres a face's ascender and descender on the line, so their middle lies off the line's by
-- the face's own measures. No shadow is counted: in a ring the ink is what is seen. Everything is asked of a ruler
-- of ours, never of the string, so a string on a nameplate is seated too. Words the game keeps to itself are set by
-- the string's middle, moved as a figure of that face would be.
local Seat = {
	seated = setmetatable({}, { __mode = "k" }),   -- font string -> { to, x, y, what it was last seated as }
	kept = {}, count = 0, MOST = 600,              -- what was measured, by face, size, flags, scale and words
	faces = {},                                    -- a font's file -> its measures (Shy.Faces), false for none
	SLACK = 1,                                     -- units past the string's ends the game's answer may lie and be believed
	STAND = "8",                                   -- measured for words that can't be read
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

-- The ruler: a string of ours at the scale the words stand at, set from the left in a box wider than its words, as
-- a seated string is.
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

-- The same string, at the screen's scale, for anything of ours that measures words: set its font before each use.
function Theme.Ruler()
	return Seat.Ruler(UIParent:GetEffectiveScale())
end

-- Where the game stands these words in a string: { run, wide, left (the run's start in the string), mid (the line's
-- middle over the string's), told (the game's own answer) }, or nil where it can't be measured.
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
	local once, twice = ruler:GetUnboundedStringWidthForText(text), ruler:GetUnboundedStringWidthForText(text .. text)
	if not Seat.Number(once) or not Seat.Number(twice) or twice <= once then
		ruler:SetText("")
		return nil
	end
	m = { run = twice - once, wide = once, left = 0, mid = 0, told = false }
	ruler:SetWidth(m.wide + Effect.ROOM)
	-- The game's own answer, for plain letters (a color or a picture in the words has no place of its own): where
	-- the first one's box begins, and the line. Believed while the run fits in the string from there.
	if not Seat.mute and not text:find("[|\128-\255]") and ruler.CalculateScreenAreaFromCharacterSpan then
		local ok, areas = pcall(ruler.CalculateScreenAreaFromCharacterSpan, ruler, 1, 2)
		if not ok then
			Seat.mute = true   -- (said once, never asked again)
			geterrorhandler()(areas)
		elseif type(areas) == "table" and not issecretvalue(areas) then
			local a, tall = areas[1], ruler:GetStringHeight()
			if type(a) == "table" and Seat.Number(a.left) and Seat.Number(a.bottom) and Seat.Number(a.height) and Seat.Number(tall)
				and a.height > 0 and a.left >= -Seat.SLACK and a.left <= m.wide - m.run + Seat.SLACK then
				m.left, m.told = a.left, true
				m.mid = a.bottom + a.height / 2 - tall / 2
			end
		end
	end
	if not m.told and flags:find("OUTLINE", 1, true) then
		-- An outline's room: half of what it widens a string by.
		local with = ruler:GetUnboundedStringWidthForText("0")
		ruler:SetFont(file, size, Effect.Plain(flags))
		local without = ruler:GetUnboundedStringWidthForText("0")
		if Seat.Number(with) and Seat.Number(without) then m.left = max(0, (with - without) / 2) end
	end
	ruler:SetText("")   -- (nothing of anyone's words is left standing on it)
	Seat.kept[key] = m
	return m
end

-- A face's ink in its letters' boxes: how far right of the run's middle (by its first and last letters) and how
-- far under the line's (by its figures or its capitals) its middle lies. `text` nil: figures that can't be read.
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

-- Where a one-line string's capitals stand in it: how far under its top their top and their foot lie, by its face's
-- measures (the game centres a face's ascender and descender on the line, as Seat.Ink has it). For laying something
-- round words by their ink, not their box (which keeps room for descenders). nil where it can't be told.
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

-- Where a line's ink lies in its string, without reading its words: for words laid by their ink against an edge or
-- on a middle (a number at a bar's end, a name on its band).
--   Theme.InkIn(file, size, flags, scale, capitals) -> lead, trail, under, tall
-- lead: how far in from the string's left its letters begin. trail: how far short of its right they end. under: how
-- far under the line's middle the middle of its figures lies (`capitals`: of its capitals). tall: how tall they
-- stand. Measured once a face, size, flags and scale, with a figure standing in. 0 where a face isn't measured.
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
		-- (A figure's own empty room inside its advance. Letters differ too much to count one for all.)
		if not capitals then
			local at = Seat.STAND:byte(1) - 32
			lead, trail = lead + (face.l[at] or 0) * size / 1000, trail + (face.r[at] or 0) * size / 1000
		end
	end
	return lead, trail, under, tall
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
		-- (Words the game keeps to itself, or a font it does: by the string's own middle.)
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

-- A change of scale: every seated string measured again where it stands.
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

-- For finding faults: what the game says of each face's letters, and the ink a seated string counts on.
function Theme.LettersTold()
	local lines = { "face, size, flags, words: wide, run, left, mid (the game's own answer or not), ink across, ink under" }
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

-- The rest of the core needs colors at file load, before saved settings and the class are known.
Compute(Chosen())

Shy:On("SHY_ADDON_LOADED", function(addon)
	if addon ~= core then return end
	-- (The terminal look went by another key once: worn, and its options, carried over. Once, every profile.)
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
	-- (A window's content had a see-through setting of its own once. The two are one now: the more see-through of
	-- the two is kept. Once, every profile.)
	core:Once("oneBackground", function(db)
		local sheet = db.sheet
		db.sheet = nil
		if type(sheet) ~= "number" then return end
		local strength = type(db.strength) == "number" and db.strength or Theme.STRENGTH
		db.strength = max(0, min(100, min(strength, sheet)))
	end)
	-- (The Retail preset wore the game's own look in bronze once. A profile left exactly as it put things wears it as
	-- it is now: its look, its color, its Background where that was never moved. Once, every profile.)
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
	Theme.Apply()
end)
Shy:On("SHY_LOGIN", Theme.Apply)
