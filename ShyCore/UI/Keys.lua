-- Shy.UI's button art: how a button is drawn in every look, and how it lights up, presses and fades. Also here: the
-- looks' rings and materials, the resting and combat glows, text colors that read on a background, and paper pages.
-- "Key" in these names means a button drawn this way, and a "make" is how one look draws it.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, abs, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.abs, math.floor, math.max, math.min
local BRACKETS, Blend, Color, KINDS, Kin, LOOK = P.BRACKETS, P.Blend, P.Color, P.KINDS, P.Kin, P.LOOK
local ToneBorder, ToneFill, boxes, fitted, glyphs = P.ToneBorder, P.ToneFill, P.boxes, P.fitted, P.glyphs
local studded = P.studded

-- Buttons
--
-- A button is a grey face with a thin edge, tinted by the theme. How it's drawn depends on the look (its "make"), but
-- sizes and text positions are the same in all of them.
--   UI.Keyed(frame)                    adds the art to any frame: .fill, .gloss, .edge, .light
--   UI.KeyMarks(frame, lit, down, primary, rim, now)   colors the edge and shows the look's marks for a state, on a frame
--                                      that paints the rest itself. lit: hovered or on. rim: the edge's normal color.
--   UI.KEY_MAKES[look] = make          UI.KeyMake(look) returns it, or the default look's if it has none
--   UI.KeyPress(button, opts)          adds the art and every state to your own button
--   UI.ButtonFace(button, text, fill)  the same, with text in the middle (for secure buttons)
--   UI.Button(parent, text, width, onClick)
--     b:SetPrimary(on)   b:SetUsable(on, why)   b:SetLabel(text)   b:SetOn(on)   b:SetTone(color)
--   UI.GlyphButton(parent, glyph, size, onClick, opts), UI.Close: a button with a glyph
--   UI.MenuButton with plate = true, UI.Dropdown: with text and a caret
--   UI.Press: no background until hovered (toolbar glyphs, rows)
-- The primary button is the one with the fill C.fill. UI.SetFill and UI.SetBorder work on buttons too, and the border
-- C.hot makes one look hovered.
UI.KEY_FACE, UI.KEY_EDGE, UI.KEY_SLICE = Shy.MEDIA .. "TalkFace", Shy.MEDIA .. "TalkButton", 6
UI.LIGHT = Shy.MEDIA .. "HoverLight"   -- the light along the top of a hovered button
-- The shadow inside a pressed button, the glow around one, and a corner bracket.
UI.KEY_INSET, UI.KEY_HALO, UI.KEY_BRACKET = Shy.MEDIA .. "KeyInset", Shy.MEDIA .. "KeyHalo", Shy.MEDIA .. "KeyBracket"
-- The edge for a checkbox, light on all four sides. A button's edge is dark at the bottom, which looks like a missing side
-- on an empty box.
UI.KEY_WELL = Shy.MEDIA .. "KeyWell"

-- The fields of a make. Only `edge` is required. "Lit" means hovered or on.
--   edge = { file, slice }     the edge's nine-slice art, one texel per unit
--   rim                        the edge's normal color: "metal" (the theme's), "white" or "dark"
--   hot                        true if the edge takes the hot color while lit and on the primary button
--   gloss                      a gloss on the upper half: true, or its alpha
--   rest                       the alpha of the light along the top when not hovered
--   lean = { r, g, b, k }      blends the face toward a color by k, or a function returning r, g, b, k (UI.KeyLean)
--   clear                      the face's alpha
--   grain / brushed / frost    a texture over the face: leather grain (or the file face(x) returns) at alpha `grain`,
--                              brushed steel with a sheen, or frost at alpha `frost`. x: the button, for UI.LookOption.
--                              nil for UI.LookMaterial.
--   foot                       the alpha of a dark band along the bottom
--   halo                       true for a glow around it while lit. haloRest: its alpha when not hovered.
--   trim                       "bracket": corner brackets while lit (bracketRest: their alpha otherwise). "rivet": a
--                              rivet in each corner, if the button is big enough (KEY.RIVET).
--   hover = { color, lift, light, sheen, halo }   how it looks when hovered (UI.KeyHover): `color` over the face at alpha
--                              `lift`, then the alphas of the top light, the sheen and the glow
--   lift                       the alpha of the shadow under a glyph on it (0.6)
--   prime, dye                 the primary button: nil fills it with the accent color, "dye" blends the face toward it by
--                              `dye`, "light" keeps the face and washes it with the accent, "halo" keeps it and shows
--                              the glow at full
--   inks = { rest, lit, off }  text colors it sets itself: normal, hovered and disabled
--   build(frame)               makes extra textures, once per button, and returns them as a list. They're hidden when the
--                              button changes to another make.
--   mark(frame, lit, down, primary)   shows those for a state
--   own                        true if those textures are the whole button. Our face, edge and pressed shadow are hidden.
--   again(frame)               repaints them when the button changed while hovered (maximize turning into restore)
--   art                        button art drawn for the look (see UI.KEY_ART), or a function(frame) returning it. The
--                              files are Key<name><Part>: Edge, Face, Form (the light on the face), Over (hovered), Held
--                              (pressed), On (chosen), Prime (primary) and Off (disabled). Don't set gloss or rest too.
--     name                     the name in those files
--     rim, hot                 replace the make's
--     over = { color, lift, a, rest, blend }   Over's color (default the accent), how far it's lightened, its alpha
--                              hovered (1) and not (0). It's added unless `blend`.
--     on, prime = { color, lift }              the same for On and Prime
--     key = { color, lift, rest, lit, add }    Key: the part of the edge in the accent color, with its alpha normally and
--                              while lit. It's blended unless `add`.
--     run = { period, thick, sides, color, lift, rest, lit }   RunT, RunR, RunB, RunL: a pattern repeated along `sides`
--                              ("TRBL", "TB"), each repeat `period` units long and `thick` deep
--     halo                     true if it has a glow texture, Halo
-- Returns a function for a make's `lean`: `color` shifted to match the player's accent (Theme.Kin), blended by k. In the
-- presets listed in `beside` the color is used as it is.
function UI.KeyLean(color, k, beside)
	local kin = Theme.Kin(color, beside)
	return function()
		local r, g, b = kin()
		return r, g, b, k
	end
end
-- The built-in looks' makes are in UI.LOOK_BUILT[look].key, below. The looks in Looks/ set UI.KEY_MAKES[look].
-- Read both through UI.KEY_MAKES[look].
UI.KEY_MAKES = setmetatable({}, { __index = function(_, look)
	local meta = look and UI.LookMeta(look)
	return meta and meta.key or nil
end })
local BUILT = UI.LOOK_BUILT
BUILT.forged.key = { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, rim = "metal", hot = true,
	art = { name = "Forged", over = { color = C.hot } },
	hover = { color = { 1, 1, 1 }, lift = 0.05, light = 0 } }
-- Glass
BUILT.steel.key = { edge = { LOOK.EDGE, LOOK.EDGE_SLICE }, rim = "metal", hot = true,
	lean = UI.KeyLean({ 0.62, 0.70, 0.86 }, 0.22, { "emerald", "spellglass" }), clear = 0.55, prime = "light", lift = 0.9,
	art = { name = "Glass", over = { color = Theme.Kin({ 0.85, 0.92, 1 }, { "emerald", "spellglass" }) } },
	hover = { color = Theme.Kin({ 0.85, 0.92, 1 }, { "emerald", "spellglass" }), lift = 0.1, light = 0 } }
-- Frosted
BUILT.clear.key = { edge = { LOOK.PANE, LOOK.EDGE_SLICE }, rim = "white", hot = true, frost = 0.12,
	lean = UI.KeyLean({ 0.30, 0.34, 0.40 }, 0.2, { "arctic", "aurora" }), prime = "dye", dye = 0.45, lift = 0.9,
	art = { name = "Frosted", over = { color = { 1, 1, 1 }, a = 0.85 } },
	hover = { color = { 1, 1, 1 }, lift = 0.1, light = 0 } }
BUILT.eclipse.key = { edge = { LOOK.PANE, LOOK.EDGE_SLICE }, rim = "dark", halo = true, haloRest = 0.32, prime = "halo",
	art = { name = "Eclipse", rim = "white", halo = true, over = { lift = 0.3, a = 0.9 } },
	hover = { lift = 0, light = 0, halo = 0.75 } }
BUILT.riveted.key = { edge = { LOOK.METAL_EDGE, LOOK.METAL_EDGE_SLICE }, rim = "white", hot = true, brushed = true, trim = "rivet",
	lean = UI.KeyLean({ 0.42, 0.44, 0.48 }, 0.32, { "ironclad", "gunmetal", "dwarven", "forgefire" }), prime = "dye", dye = 0.45,
	art = { name = "Riveted", over = { color = { 1, 1, 1 }, a = 0.9 } },
	hover = { color = { 1, 1, 1 }, lift = 0.04, light = 0, sheen = 0.8 } }
function UI.KeyMake(look)
	return UI.KEY_MAKES[look] or UI.KEY_MAKES[Theme.LOOK_DEFAULT]
end

-- Shows part of an atlas on texture `t`: from u0 to u1 across and v0 to v1 down, each 0 to 1. A u1 smaller than u0
-- mirrors it. Returns false if the atlas doesn't exist.
function UI.AtlasCut(t, name, u0, u1, v0, v1)
	local info = C_Texture.GetAtlasInfo(name)
	if not info then return false end
	local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local uv = t.shyUV or {}
	uv[1], uv[2], uv[3], uv[4] = l + (r - l) * u0, l + (r - l) * u1, top + (bottom - top) * v0, top + (bottom - top) * v1
	t.shyUV = uv
	t:SetTexture(info.file or info.filename)
	t:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
	t.shyAtlas = name
	return true
end

-- Sizes, in units, and shared state.
-- HALO: how far the glow reaches past the button.    HALO_SLICE: its art's slice margin.
-- BRACKET: a corner bracket's size.                  FACE_IN: how far a face texture is inset, so the edge hides its
-- corners.                                           FADED: a disabled button's alpha.
-- SHEEN: the sheen's alpha when not hovered.         GLYPH_LC: a glyph's least contrast with the face (APCA Lc).
-- HOVER: used by makes without a `hover`.
-- TONE: for a button with SetTone, the share of the color its face has normally, hovered and pressed, and how far its
-- lit edge is lightened.
-- RIVET: row is its size, sew the distance from its middle to both edges. Smaller buttons than wide x tall have none.
-- FOOT: the dark band's height.
local KEY = { HALO = 6, HALO_SLICE = 12, BRACKET = 4, FACE_IN = 1.5, FADED = 0.4,
	DARK = { 0, 0, 0 }, WHITE = { 1, 1, 1 }, SHEEN = 0.35, GLYPH_LC = 45,
	-- Options for Theme.Letter, by whether the make shades what's on its buttons.
	LETTER = { [true] = { least = "shadow" }, [false] = { least = false } },
	HOVER = { color = { 1, 1, 1 }, lift = 0.06, light = 0.4, halo = 0.6 },
	TONE = { rest = 0.24, hot = 0.42, held = 0.14, edge = 0.7 },
	RIVET = { row = 6, sew = 4.5, wide = 40, tall = 20 }, FOOT = 7,
	-- round: counts theme changes. painted: frame -> the round it was last painted in.
	-- AHEAD: hidden buttons, drawn before they're needed. WAIT: seconds after login, later than the other addons' jobs at
	-- five seconds. SHARE: ms per frame. MOST: buttons per frame.
	round = 0, painted = setmetatable({}, { __mode = "k" }),
	AHEAD = { WAIT = 6, SHARE = 1, MOST = 2, list = {}, first = 1, last = 0, due = setmetatable({}, { __mode = "k" }) } }

local KeyFit   -- updates everything that depends on the size (below)

-- Sets the slice margins, at most half the button's size, so the corners of a small button don't overlap.
local function Corners(f)
	local w, h = f:GetSize()
	if issecretvalue(w) or issecretvalue(h) or not (w and h) or w <= 0 or h <= 0 then return end
	local cap = floor(min(w, h) / 2)
	if cap == f.shyCorners then return end
	f.shyCorners = cap
	for _, t in ipairs(f.shySlices) do
		-- KEY.ArtFit does this for a look's art. t.shyM is the margin set last. Clear it if you set margins elsewhere.
		if not t.shyArt then
			local m = min(t.shyMargin or UI.KEY_SLICE, cap)
			if t.shyM ~= m then
				t.shyM = m
				t:SetTextureSliceMargins(m, m, m, m)
			end
		end
	end
end

local function KeySliced(f, file, layer, sub)
	local t = f:CreateTexture(nil, layer, nil, sub)
	UI.Mipped(t, file)
	t:SetAllPoints()
	-- With snapping, a one-pixel edge can vanish when the frame sits between two pixels.
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	if not f.shySlices then
		f.shySlices = {}
		f:HookScript("OnSizeChanged", function(self) KeyFit(self) end)
	end
	f.shySlices[#f.shySlices + 1] = t
	local cap = f.shyCorners
	if not cap then
		Corners(f)
		cap = f.shyCorners
	end
	local m = cap and min(UI.KEY_SLICE, cap) or UI.KEY_SLICE
	if t.shyM ~= m then
		t.shyM = m
		t:SetTextureSliceMargins(m, m, m, m)
	end
	return t
end

-- Whether the current look's title strips are glossy.
function UI.LookGloss()
	return (select(5, UI.LookStrip(Theme.Look(), 0, 0, 0, 1))) == true
end

local function LightBeforeFade(t)
	local r, g, b = Color(Theme.light)
	t:SetVertexColor(r, g, b, 1)
end

-- edge: other art for the edge, such as UI.KEY_WELL.
function UI.Keyed(f, edge)
	f.fill = KeySliced(f, UI.KEY_FACE, "BACKGROUND", 0)
	Theme.Tint(f.fill, C.bg, 0.94)
	f.gloss = f:CreateTexture(nil, "BACKGROUND", nil, 3)
	UI.Mipped(f.gloss, UI.GLOSS)
	f.gloss:SetPoint("TOPLEFT", 3, -2)
	f.gloss:SetPoint("BOTTOMRIGHT", f, "RIGHT", -3, 0)
	f.gloss:SetAlpha(0.18)
	f.edge = KeySliced(f, edge or UI.KEY_EDGE, "BORDER", 0)
	Theme.Tint(f.edge, Theme.skin.metal)
	f.light = f:CreateTexture(nil, "ARTWORK")
	UI.Mipped(f.light, UI.LIGHT)
	f.light:SetBlendMode("ADD")
	Theme.Tint(f.light, Theme.light)
	f.light.shyTintBeforeFade = LightBeforeFade
	f.light:SetPoint("TOPLEFT", 3, 1)
	f.light:SetPoint("TOPRIGHT", -3, 1)
	f.light:SetHeight(9)
	f.light:SetAlpha(0)
	return f
end

-- Draws a frame like a button that can't be clicked, as a background for something else (a reagent, the picked row in a
-- list). `f` must be a Button all the same. It turns the frame's mouse off.
--   UI.KeyPlate(button)
--   button:SetTone(color, lit)   tints it all with a color, or nil for none. lit: shows it as picked.
function UI.KeyPlate(f)
	f.shyKeyPlate = true   -- lets a look draw these another way than real buttons
	UI.KeyPress(f, { fill = C.bg })
	f:EnableMouse(false)
	local tone = f.SetTone
	function f:SetTone(color, lit)
		if self.plateTone == color and self.plateLit == (lit == true) then return end
		self.plateTone, self.plateLit = color, lit == true
		tone(self, color ~= Theme.Accent and color or nil)
		self:SetOn(lit == true)
	end
	return f
end

-- Returns the texture f[key], making it if needed.
local function Mark(f, key, layer, sub)
	local t = f[key]
	if not t then
		t = f:CreateTexture(nil, layer, nil, sub)
		f[key] = t
	end
	return t
end

-- Places the rivets on whole pixels. The file has a drawing for each size in pixels and for centers on and between
-- pixels, so this picks the cell that matches.
-- f.shyPlateOf: the region to place them on, if it isn't f (game buttons skinned with Kit:Key).
local function Studs(f)
	local studs = f.shyStuds
	if not studs then return end
	local to = f.shyPlateOf or f
	local w, h = to:GetSize()
	local per = UI.Per(to)
	local R, RC = KEY.RIVET, LOOK.RIVET_CELLS
	local show = f.shyKeyMake and f.shyKeyMake.trim == "rivet" and per and not issecretvalue(w) and not issecretvalue(h)
		and w and h and w >= R.wide and h >= R.tall or false
	if show then
		local s = min(RC.most, max(RC.least, floor(R.row * per + 0.5)))
		local mid, side = floor(s / 2), s / per
		local u = (s - RC.least) * (s + RC.least + 1) / 2
		local a = floor(2 * R.sew * per + 0.5)                     -- from the edge to the middle, in half pixels
		local v0 = ((a % 2 == 0 and 1 or 0) + (a % 2 == 0 and 2 or 0)) * (RC.most + 1)
		for i, t in ipairs(studs) do
			local top, left = i <= 2, i % 2 == 1
			local x = left and floor(a / 2) - mid or floor((a + 1) / 2) - s + mid
			local y = top and floor(a / 2) - mid or floor((a + 1) / 2) - s + mid
			local corner = (top and "TOP" or "BOTTOM") .. (left and "LEFT" or "RIGHT")
			t:ClearAllPoints()
			t:SetPoint(corner, to, corner, left and x / per or -x / per, top and -y / per or y / per)
			t:SetSize(side, side)
			t:SetTexCoord(u / RC.w, (u + s) / RC.w, v0 / RC.h, (v0 + s) / RC.h)
		end
	end
	for _, t in ipairs(studs) do t:SetShown(show and f.shyPlate ~= false) end
end

function KeyFit(f)
	if f.shySlices then Corners(f) end
	Studs(f)
	KEY.ArtFit(f)
end
UI.KEY_MEASURES = KEY

-- Buttons with rivets or a look's art. They're placed again when the UI scale or their HUD piece's scale changes.
KEY.studded = setmetatable({}, { __mode = "k" })
do
	local function Restud()
		for f in pairs(KEY.studded) do
			Studs(f)
			KEY.ArtFit(f)
		end
	end
	-- When a HUD piece is scaled, only the frames inside it are fitted to the pixels again. GetChildren and GetRegions are
	-- passed on as varargs, so no tables are made.
	local Walk
	local function Again(f) Walk(f, 1) end
	local function Regions(...)
		for i = 1, select("#", ...) do
			local r = select(i, ...)
			if fitted[r] then UI.LineFit(r) end
			local units = glyphs[r]
			if units then UI.GlyphFit(r, units) end
			local box = boxes[r]
			if box then UI.BoxFit(r, box[1], box[2]) end
		end
	end
	local function Kids(depth, ...)
		for i = 1, select("#", ...) do Walk((select(i, ...)), depth) end
	end
	Walk = function(f, depth)
		-- An aura button is fitted once auras can be read again.
		if Shy.Sealed(f) then
			Shy.WhenSeen(f, f, Again)
			return
		end
		if not Shy.CanReach(f) then return end
		local h = Kin.housingOf[f]
		if h and studded[h] then UI.LookFit(h) end
		UI.GroupLay(f)
		if UI.edged[f] then UI.EdgeFit(f) end
		if KEY.studded[f] then
			Studs(f)
			KEY.ArtFit(f)
		end
		Regions(f:GetRegions())
		if depth < 24 then Kids(depth + 1, f:GetChildren()) end
	end
	Shy:On("SHY_HUD_SCALED", Shy.Clocked("ui: fitted again in a piece scaled", function(box)
		if type(box) == "table" and box.GetChildren then Walk(box, 0) end
	end))
	local restud = CreateFrame("Frame")
	restud:RegisterEvent("UI_SCALE_CHANGED")
	restud:RegisterEvent("DISPLAY_SIZE_CHANGED")
	restud:SetScript("OnEvent", Restud)
end
-- Places the rivets and art of a skinned game button, and keeps them right when the scale changes.
-- holder: a table with the fields shyKeyMake, shyStuds, shyPlate and shyPlateOf (see Studs).
function UI.KeyLay(holder)
	if holder.shyStuds or holder.shyArt then KEY.studded[holder] = true end
	Studs(holder)
	KEY.ArtFit(holder)
end

-- A look's button art (a make's `art`). It's scaled so that its texels line up with screen pixels.
-- UI.KEY_ART: SLICE: a corner's size in units. DENSE: texels per unit. REACH: how far a glow reaches past the button, in
-- units. LIT: On's and Prime's color when the art gives none.
-- `holder` is one of our buttons, or the table Kit:Key keeps for a game button, with shyPlateOf naming the region.
--   UI.KeyArt(make, frame) -> the make's art, or nil
--   UI.KeyArtWear(holder, art, new)   creates the textures through new(key, kind, holder) and sets their files. With art
--                                     nil it hides them. kind: a key of KEY.ART_LAYER, or "face".
--   UI.KeyArtSlice(holder, key, art, part, file, margin)   sets texture holder[key] to the art's `part`. With art nil it
--                                     goes back to `file` with slice margin `margin`.
--   UI.KeyArtMark(holder, plate, hov, press, on, primary, off, easing)   shows a state. hov, press: 0 to 1. off: disabled.
--                                     plate false: hides it all. easing: true during a fade, when only alphas change.
--   UI.KeyArtLay(holder, texture)     places one texture made after the others
--   UI.KeyArtFile(art, part)          -> the file's path
UI.KEY_ART = { SLICE = 6, DENSE = 2, REACH = 6, SIDES = { "T", "R", "B", "L" },
	PARTS = { "artFace", "artForm", "artKey", "artOver", "artOn", "artPrime", "artOff" }, LIT = { lift = 0.35 } }
do
	local ART = UI.KEY_ART
	ART.MARGIN, ART.OUT = ART.SLICE * ART.DENSE, ART.REACH * ART.DENSE
	for _, side in ipairs(ART.SIDES) do ART.PARTS[#ART.PARTS + 1] = "artRun" .. side end

	function UI.KeyArt(make, f)
		local art = make.art
		if type(art) == "function" then return art(f) end
		return art
	end
	ART.files = setmetatable({}, { __mode = "k" })   -- art -> part -> file
	function UI.KeyArtFile(art, part)
		local files = ART.files[art]
		if not files then
			files = {}
			ART.files[art] = files
		end
		local file = files[part]
		if not file then
			file = Shy.MEDIA .. "Key" .. art.name .. part
			files[part] = file
		end
		return file
	end

	-- The size of one texel in units, so that it covers whole pixels, or a pixel covers a texel of a smaller mipmap.
	local function Scale(region)
		local per = UI.Per(region)
		if not per then return 1 / ART.DENSE end
		local p = UI.Step(per) / ART.DENSE
		if p > 1 and p ~= floor(p) then p = UI.Step(per / ART.DENSE) end
		return p / per
	end
	ART.Scale = Scale

	-- Places texture `t` over `to`, `out` texels larger on each side. k: its scale (Scale). texels: its slice margins,
	-- capped at `room` + out. Because of SetScale, its offsets and margins are in texels.
	local function Lay(t, to, k, texels, out, room)
		if t.shyArtK ~= k then
			t.shyArtK = k
			t:SetScale(k)
		end
		if t.shyArtOut ~= out or t.shyArtTo ~= to then
			t.shyArtOut, t.shyArtTo = out, to
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", to, "TOPLEFT", -out, out)
			t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", out, -out)
		end
		local m = room and min(texels, room + out) or texels
		if t.shyArtM ~= m then
			t.shyArtM = m
			t:SetTextureSliceMargins(m, m, m, m)
		end
	end

	function UI.KeyArtSlice(h, key, art, part, file, margin)
		local t = h[key]
		if not t then return end
		local to = h.shyPlateOf or h
		if art then
			UI.Mipped(t, UI.KeyArtFile(art, part))
			t.shyArt, t.shyM = true, nil
			return
		end
		UI.Mipped(t, file)
		if t.shyArt then
			t.shyArt, t.shyArtK, t.shyArtOut, t.shyArtTo, t.shyArtM = nil, nil, nil, nil, nil
			t:SetScale(1)
			t:ClearAllPoints()
			t:SetAllPoints(to)
		end
		if margin then
			t.shyM = nil
			t:SetTextureSliceMargins(margin, margin, margin, margin)
		end
	end

	-- The textures only one state needs are made when that state first shows. Most buttons never need them.
	-- key -> { kind, file part, blend mode }
	ART.LATER = { artOn = { "on", "On", "ADD" }, artPrime = { "prime", "Prime" }, artOff = { "off", "Off" }, artOver = { "over", "Over" } }
	function ART.Later(h, key)
		local art, spec = h.shyArt, ART.LATER[key]
		local t, made = h[key], false
		if not t then
			t, made = h.shyArtNew(key, spec[1], h), true
			h[key] = t
		end
		UI.Mipped(t, UI.KeyArtFile(art, spec[2]))
		if key == "artOver" then t:SetBlendMode(art.over.blend and "BLEND" or "ADD")
		elseif spec[3] then t:SetBlendMode(spec[3]) end
		if made then UI.KeyArtLay(h, t) end
		return t
	end
	-- Does nothing if the others haven't been placed yet. KEY.ArtFit then places it with them.
	function UI.KeyArtLay(h, t)
		local w, tall, k = h.shyArtW, h.shyArtH, h.shyArtAt
		if w then Lay(t, h.shyPlateOf or h, k, ART.MARGIN, 0, w > 0 and tall > 0 and floor(min(w, tall) / k / 2) or nil) end
	end

	-- Returns the texture h[key], made if needed, with the file for `part`.
	local function Part(h, key, kind, part, wrapH, wrapV)
		local t = h[key]
		if not t then
			t = h.shyArtNew(key, kind, h)
			h[key] = t
		end
		UI.Mipped(t, UI.KeyArtFile(h.shyArt, part), wrapH, wrapV)
		return t
	end
	function UI.KeyArtWear(h, art, new)
		local was = h.shyArt
		h.shyArt, h.shyArtW, h.shyArtNew = art, nil, new
		if not art then
			if was then
				for _, key in ipairs(ART.PARTS) do
					if h[key] then h[key]:Hide() end
				end
			end
			return
		end
		-- Our buttons use f.fill for the face.
		if h.shyPlateOf then Part(h, "artFace", "face", "Face") end
		Part(h, "artForm", "form", "Form")
		for key in pairs(ART.LATER) do
			if h[key] and (key ~= "artOver" or art.over) then ART.Later(h, key) end
		end
		if art.key then Part(h, "artKey", "key", "Key"):SetBlendMode(art.key.add and "ADD" or "BLEND") end
		local run = art.run
		for _, side in ipairs(ART.SIDES) do
			local key = "artRun" .. side
			local worn = run ~= nil and run.sides:find(side, 1, true) ~= nil
			if worn then
				local flat = side == "T" or side == "B"
				Part(h, key, "run", "Run" .. side, flat and "REPEAT" or "CLAMP", flat and "CLAMP" or "REPEAT")
			end
			if h[key] then h[key].shyWorn = worn end
		end
	end

	-- Places a pattern along one side, stretched to a whole number of repeats. `long`: the length in texels. A side too
	-- short for one repeat gets t.shyRoom = false.
	local function Run(t, side, to, k, long, run)
		local period = run.period * ART.DENSE
		local n = floor(long / period + 0.5)
		t.shyRoom = n >= 1
		if n < 1 then return end
		if t.shyArtK ~= k then
			t.shyArtK = k
			t:SetScale(k)
		end
		local m, thick = ART.MARGIN, run.thick * ART.DENSE
		t:ClearAllPoints()
		if side == "T" or side == "B" then
			local at = side == "T" and "TOP" or "BOTTOM"
			t:SetPoint(at .. "LEFT", to, at .. "LEFT", m, 0)
			t:SetPoint(at .. "RIGHT", to, at .. "RIGHT", -m, 0)
			t:SetHeight(thick)
			t:SetTexCoord(0, n, 0, 1)
		else
			t:SetPoint("TOP" .. (side == "L" and "LEFT" or "RIGHT"), to, "TOP" .. (side == "L" and "LEFT" or "RIGHT"), 0, -m)
			t:SetPoint("BOTTOM" .. (side == "L" and "LEFT" or "RIGHT"), to, "BOTTOM" .. (side == "L" and "LEFT" or "RIGHT"), 0, m)
			t:SetWidth(thick)
			t:SetTexCoord(0, 1, 0, n)
		end
	end

	-- Places all the art. Call it after a change of size or scale. It does nothing if neither changed.
	function KEY.ArtFit(h)
		local art = h.shyArt
		if not art then return end
		-- GetTime is the same through a whole frame, so UI.KeyArtMark can skip measuring again.
		h.shyArtWhen = GetTime()
		local to = h.shyPlateOf or h
		local w, tall = to:GetSize()
		local sized = w and tall and not issecretvalue(w) and not issecretvalue(tall) and w > 0 and tall > 0 or false
		local k = Scale(to)
		if not sized then w, tall = 0, 0 end
		if h.shyArtW == w and h.shyArtH == tall and h.shyArtAt == k then return end
		h.shyArtW, h.shyArtH, h.shyArtAt = w, tall, k
		local room = sized and floor(min(w, tall) / k / 2) or nil
		for _, key in ipairs(ART.OWN) do
			local t = h[key]
			if t and t.shyArt then Lay(t, to, k, ART.MARGIN, 0, room) end
		end
		for _, key in ipairs(ART.SLICES) do
			if h[key] then Lay(h[key], to, k, ART.MARGIN, 0, room) end
		end
		if h.halo and h.halo.shyArt then Lay(h.halo, to, k, ART.MARGIN + ART.OUT, ART.OUT, room) end
		local run = art.run
		local moved = false
		for _, side in ipairs(ART.SIDES) do
			local t = h["artRun" .. side]
			if t then
				local had = t.shyRoom
				if run and t.shyWorn and sized then
					Run(t, side, to, k, ((side == "T" or side == "B") and w or tall) / k - 2 * ART.MARGIN, run)
				else
					t.shyRoom = false
				end
				if t.shyRoom ~= had then moved = true end
			end
		end
		-- A side's pattern now fits, or no longer does: show it or hide it.
		if moved and h.shyMarked then
			UI.KeyArtMark(h, h.shyMarkPlate, h.shyMarkHov, h.shyMarkPress, h.shyMarkOn, h.shyMarkPrime, h.shyMarkOff)
		end
	end
	-- OWN: the button's textures that UI.KeyArtSlice can switch to the art. SLICES: those only the art has.
	ART.OWN = { "fill", "lift", "wash", "shyWash", "edge", "hot", "inset" }
	ART.SLICES = { "artFace", "artForm", "artKey", "artOver", "artOn", "artPrime", "artOff" }

	-- Colors `t` with spec.color, lightened by spec.lift. The default is the accent, which our frames can override
	-- (UI.LookAccent).
	local function Ink(t, spec, h)
		local r, g, b = Color(spec.color or UI.LookAccent(not h.shyPlateOf and h or nil))
		local k = spec.lift
		if k then r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k end
		t:SetVertexColor(r, g, b, 1)
	end

	function UI.KeyArtMark(h, plate, hov, press, on, primary, off, easing)
		-- Saved for KEY.ArtFit.
		h.shyMarked = true
		h.shyMarkPlate, h.shyMarkHov, h.shyMarkPress = plate, hov, press
		h.shyMarkOn, h.shyMarkPrime, h.shyMarkOff = on, primary, off
		-- If the size changes again this frame, OnSizeChanged runs KEY.ArtFit before anything is drawn.
		if not easing and h.shyArtWhen ~= GetTime() then KEY.ArtFit(h) end
		local art = h.shyArt
		local show = plate and art ~= nil
		local live = show and not off
		local up = hov * (1 - press)
		local lit = (on or primary) and 1 or hov
		-- A texture made just now needs its color even during a fade.
		if live and on and not h.artOn then Ink(ART.Later(h, "artOn"), art.on or ART.LIT, h) end
		if live and primary and not h.artPrime then Ink(ART.Later(h, "artPrime"), art.prime or ART.LIT, h) end
		if show and off and not h.artOff then ART.Later(h, "artOff") end
		local o = show and not off and not h.artOver and art.over or nil
		if o and (o.rest or 0) * (1 - 0.5 * press) + ((o.a or 1) - (o.rest or 0)) * up > 0.004 then Ink(ART.Later(h, "artOver"), o, h) end
		if h.artFace then h.artFace:SetShown(show) end
		if h.artForm then
			h.artForm:SetShown(live)
			if live then h.artForm:SetAlpha(1 / (1 + 1.5 * press)) end
		end
		if h.artOff then h.artOff:SetShown(show and off or false) end
		if h.artOn then
			local shown = live and on or false
			h.artOn:SetShown(shown)
			if shown then
				if not easing then Ink(h.artOn, art.on or ART.LIT, h) end
				h.artOn:SetAlpha(1 - 0.5 * press)
			end
		end
		if h.artPrime then
			local shown = live and primary or false
			h.artPrime:SetShown(shown)
			if shown then
				if not easing then Ink(h.artPrime, art.prime or ART.LIT, h) end
				h.artPrime:SetAlpha(1 - 0.4 * press)
			end
		end
		if off then lit, up = 0, 0 end
		local key = show and art.key or nil
		if h.artKey then
			h.artKey:SetShown(key ~= nil)
			if key then
				if not easing then Ink(h.artKey, key, h) end
				local rest = key.rest or 1
				h.artKey:SetAlpha((rest + ((key.lit or 1) - rest) * lit) * (1 - 0.4 * press))
			end
		end
		local run = show and art.run or nil
		for _, side in ipairs(ART.SIDES) do
			local t = h["artRun" .. side]
			if t then
				local worn = run ~= nil and t.shyWorn and t.shyRoom or false
				t:SetShown(worn)
				if worn then
					if not easing then Ink(t, run, h) end
					local rest = run.rest or 1
					t:SetAlpha((rest + ((run.lit or 1) - rest) * lit) * (1 - 0.4 * press))
				end
			end
		end
		local over = show and art.over or nil
		if h.artOver then
			local a = 0
			if over and not off then
				local peak, rest = over.a or 1, over.rest or 0
				a = rest + (peak - rest) * up - rest * 0.5 * press
			end
			if over and not easing then Ink(h.artOver, over, h) end
			h.artOver:SetShown(a > 0.004)
			h.artOver:SetAlpha(a)
		end
	end
end

-- Sets a color during a fade. Don't use Theme.Tint there: it can show the texture untinted for a frame.
local function HoverVertex(t, color)
	local r, g, b = Color(color)
	t:SetVertexColor(r, g, b, 1)
end

local function WashVertex(wash)
	local r, g, b = Theme.AccentSolid()
	wash:SetVertexColor(r, g, b, 1)
end

-- Each button has one hover level and one press level, 0 to 1. All its layers fade by these two, so they stay in step.
-- `s` is the button's state table (b.shyButton). now: skips the fade.
local blendAnims = setmetatable({}, { __mode = "k" })   -- s -> { hov = { from, to, t }, press = ... }
local fader, FadeStep
local FADE = UI.MOTION.fade   -- seconds

local function EaseBlend(s, key, to, now)
	local field = key == "hov" and "blendHov" or "blendPress"
	local cur = s[field] or 0
	if now or abs(cur - to) < 0.004 then
		local anims = blendAnims[s]
		if anims then anims[key] = nil end
		s[field] = to
		return
	end
	local anims = blendAnims[s]
	if not anims then
		anims = {}
		blendAnims[s] = anims
	end
	local f = anims[key]
	if f and f.to == to then return end
	anims[key] = { from = cur, to = to, t = 0 }
	fader:SetScript("OnUpdate", FadeStep)
end

-- Returns true while either is still moving.
local function BlendStep(s, dt)
	local anims = blendAnims[s]
	if not anims then return false end
	local moved = false
	for key, f in pairs(anims) do
		f.t = f.t + dt
		local k = min(1, f.t / FADE)
		local e = 1 - (1 - k) ^ 3
		s[key == "hov" and "blendHov" or "blendPress"] = f.from + (f.to - f.from) * e
		if k >= 1 then
			anims[key] = nil
		else
			moved = true
		end
	end
	if not next(anims) then blendAnims[s] = nil end
	return moved
end

-- kind -> draw layer and sublevel
KEY.ART_LAYER = { form = { "BACKGROUND", 4 }, prime = { "BACKGROUND", 5 }, on = { "BACKGROUND", 6 }, key = { "BORDER", 1 }, run = { "BORDER", 2 },
	off = { "BORDER", 3 }, over = { "ARTWORK", 3 } }
function KEY.ArtMake(_, kind, f)
	local at = KEY.ART_LAYER[kind]
	local t = f:CreateTexture(nil, at[1], nil, at[2])
	t:SetSnapToPixelGrid(true)
	t:SetTexelSnappingBias(0)
	return t
end
-- Sets up a button's art for the current look and returns the make. Textures are made when first needed. It does the work
-- only if the look or one of its options changed. f.shyKeyFixed: a look to use whatever the theme's is.
local function KeyDress(f)
	local look, stamp = f.shyKeyFixed or Theme.Look(), Theme.LookStamp()
	if f.shyKeyLook == look and f.shyKeyStamp == stamp then return f.shyKeyMake end
	local make = UI.KeyMake(look)
	f.shyKeyLook, f.shyKeyStamp, f.shyKeyMake = look, stamp, make
	local art = UI.KeyArt(make, f)
	f.edge.shyMargin = make.edge[2]
	UI.KeyArtSlice(f, "edge", art, "Edge", make.edge[1])
	UI.KeyArtWear(f, art, art and KEY.ArtMake)
	if art then KEY.studded[f] = true end
	local file = (make.face and make.face(f)) or (make.grain and LOOK.GRAIN) or (make.brushed and LOOK.BRUSHED) or (make.frost and UI.FROST) or nil
	if file then
		local t = Mark(f, "face", "BACKGROUND", 1)
		UI.Mipped(t, file, "REPEAT", "REPEAT")
		t:SetHorizTile(true)
		t:SetVertTile(true)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", KEY.FACE_IN, -KEY.FACE_IN)
		t:SetPoint("BOTTOMRIGHT", -KEY.FACE_IN, KEY.FACE_IN)
	end
	if f.face then f.face:SetShown(file ~= nil) end
	if make.brushed then
		local t = Mark(f, "sheen", "BACKGROUND", 2)
		UI.Mipped(t, LOOK.METAL_SHEEN)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", KEY.FACE_IN, -KEY.FACE_IN)
		t:SetPoint("BOTTOMRIGHT", -KEY.FACE_IN, KEY.FACE_IN)
		t:SetVertexColor(1, 1, 1, 1)
		t:SetAlpha(KEY.SHEEN)
	end
	if f.sheen then f.sheen:SetShown(make.brushed == true) end
	if make.foot then
		local t = Mark(f, "footBand", "BACKGROUND", 2)
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", 0, 0, 0, make.foot, 0, 0, 0, 0)
		t:ClearAllPoints()
		t:SetPoint("BOTTOMLEFT", KEY.FACE_IN, KEY.FACE_IN)
		t:SetPoint("BOTTOMRIGHT", -KEY.FACE_IN, KEY.FACE_IN)
		t:SetHeight(KEY.FOOT)
	end
	if f.footBand then f.footBand:SetShown(make.foot ~= nil) end
	-- "lift" and "inset" only exist once the button has been hovered and pressed (KEY.Lift, KEY.Inset).
	UI.KeyArtSlice(f, "inset", art, "Held", UI.KEY_INSET)
	UI.KeyArtSlice(f, "fill", art, "Face", UI.KEY_FACE)
	UI.KeyArtSlice(f, "lift", art, "Face", UI.KEY_FACE)
	UI.KeyArtSlice(f, "shyWash", art, "Face", UI.KEY_FACE)
	if make.halo then
		local t = Mark(f, "halo", "BACKGROUND", -2)
		if not t.shyLaid then
			t.shyLaid = true
			t:SetBlendMode("ADD")
			Theme.Tint(t, Theme.Accent, 1)
			t:SetAlpha(0)
		end
		if art and art.halo then
			UI.KeyArtSlice(f, "halo", art, "Halo")
		else
			UI.KeyArtSlice(f, "halo", nil, nil, UI.KEY_HALO, KEY.HALO_SLICE)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", -KEY.HALO, KEY.HALO)
			t:SetPoint("BOTTOMRIGHT", KEY.HALO, -KEY.HALO)
		end
	end
	-- With a look's art, snap every slice to pixels so the face ends where the edge does.
	if f.shySnapped ~= (art ~= nil) then
		f.shySnapped = art ~= nil
		for _, t in ipairs(f.shySlices) do t:SetSnapToPixelGrid(art ~= nil) end
	end
	if f.halo then f.halo:SetShown(make.halo == true) end
	if make.trim == "bracket" and not f.shyBrackets then
		f.shyBrackets = {}
		for i, corner in ipairs(BRACKETS) do
			local t = f:CreateTexture(nil, "BORDER", nil, 2)
			UI.Mipped(t, UI.KEY_BRACKET)
			t:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
			t:SetSize(KEY.BRACKET, KEY.BRACKET)
			t:SetPoint(corner[1])
			f.shyBrackets[i] = t
		end
	end
	if f.shyBrackets then
		for _, t in ipairs(f.shyBrackets) do t:SetShown(make.trim == "bracket") end
	end
	if make.trim == "rivet" and not f.shyStuds then
		f.shyStuds = {}
		for i = 1, 4 do
			local t = f:CreateTexture(nil, "BORDER", nil, 2)
			t:SetTexture(LOOK.RIVET)
			f.shyStuds[i] = t
		end
		KEY.studded[f] = true
	end
	if make.build and not (f.shyBuilt and f.shyBuilt[make]) then
		f.shyBuilt = f.shyBuilt or {}
		f.shyBuilt[make] = make.build(f) or {}
	end
	if f.shyBuilt then
		for other, regions in pairs(f.shyBuilt) do
			if other ~= make then
				for _, region in ipairs(regions) do region:Hide() end
			end
		end
	end
	f.shyCorners = nil
	KeyFit(f)
	return make
end
UI.KeyDress = KeyDress

-- Makes a texture in the button's shape after KeyDress has run, with alpha 0. It uses the look's art (`part`) or `file`.
local function LateSlice(f, key, sub, file, part)
	local t = Mark(f, key, "ARTWORK", sub)
	t:SetAllPoints()
	t.shyMargin = UI.KEY_SLICE
	f.shySlices[#f.shySlices + 1] = t
	t:SetSnapToPixelGrid(f.shySnapped == true)
	UI.KeyArtSlice(f, key, f.shyArt, part, file)
	if t.shyArt then
		UI.KeyArtLay(f, t)
	else
		local cap = f.shyCorners
		local m = cap and min(UI.KEY_SLICE, cap) or UI.KEY_SLICE
		t.shyM = m
		t:SetTextureSliceMargins(m, m, m, m)
	end
	t:SetAlpha(0)
	return t
end
-- Lift: the hover color over the face. Inset: the shadow inside a pressed button.
function KEY.Lift(f, make)
	local t = LateSlice(f, "lift", 0, UI.KEY_FACE, "Face")
	Theme.Tint(t, UI.KeyHover(make).color or KEY.WHITE, 1)
	t:SetAlpha(0)
	return t
end
function KEY.Inset(f) return LateSlice(f, "inset", 2, UI.KEY_INSET, "Held") end

-- One OnUpdate runs every fade, only while there are any: the buttons' hover and press levels, and the textures given to
-- UI.KeyFade.
local fades = {}   -- texture -> { from, to, t }
fader = CreateFrame("Frame")
FadeStep = Shy.Clocked("ui: a button's light", function(_, dt)
	for s, _ in pairs(blendAnims) do
		local easing = BlendStep(s, dt)
		if s._btn then P.KeyLook(s._btn, nil, easing) end
	end
	for t, f in pairs(fades) do
		f.t = f.t + dt
		local k = min(1, f.t / FADE)
		t:SetAlpha(f.from + (f.to - f.from) * (1 - (1 - k) ^ 3))
		if k >= 1 then fades[t] = nil end
	end
	if not next(fades) and not next(blendAnims) then fader:SetScript("OnUpdate", nil) end
end)

-- Fades a texture's alpha to `to`. It jumps there with `now`, or if the texture isn't visible.
local function Fade(t, to, now)
	local f = fades[t]
	if f and f.to == to and not now then return end
	if now or not t:IsVisible() or abs(t:GetAlpha() - to) < 0.004 then
		fades[t] = nil
		t:SetAlpha(to)
		return
	end
	fades[t] = { from = t:GetAlpha(), to = to, t = 0 }
	fader:SetScript("OnUpdate", FadeStep)
end
UI.KeyFade = Fade

-- After a theme change every button is repainted, spread over several frames. Hidden ones wait until they show.
local keyed = setmetatable({}, { __mode = "k" })   -- frame -> function(frame) that repaints it
Shy:On("SHY_THEME", function()
	KEY.round = KEY.round + 1
	local rank = Shy.Turns.RANK.piece
	for f in pairs(keyed) do Shy.Turns.Seen(f, KEY.Repaint, f, rank) end
end)

-- UI.KeyWords(frame, measure, key): runs measure(frame) whenever the font changes, for frames sized to their text. That
-- includes a font being previewed. A frame can have one function per key (default "words").
do
	local worded = setmetatable({}, { __mode = "k" })   -- frame -> { key -> function(frame) }
	local function MeasureWorded(f)
		local list = worded[f]
		if not list then return end
		for _, measure in pairs(list) do measure(f) end
	end
	function UI.KeyWords(f, measure, key)
		worded[f] = worded[f] or {}
		worded[f][key or "words"] = measure
	end
	Shy:On("SHY_FONT", function()
		local turns = Shy.Turns
		local rank = turns and turns.RANK.piece
		for f in pairs(worded) do
			if turns then
				turns.Seen(f, MeasureWorded, f, rank)
			elseif not Shy.WhenSeen(f, f, MeasureWorded) then
				MeasureWorded(f)
			end
		end
	end)
end

-- A color function for fill `c`, darkened for a pressed button. The same one is returned each time.
KEY.held = setmetatable({}, { __mode = "kv" })
local function Held(c)
	local fn = KEY.held[c]
	if fn then return fn end
	local tone = ToneFill(c)
	fn = function()
		local r, g, b, a = tone()
		local k = UI.PRESS
		return r * k, g * k, b * k, a
	end
	KEY.held[c] = fn
	return fn
end

-- Each takes a color and returns the color function a button uses for it.
UI.KeyTone = { fill = ToneFill, held = Held, edge = function(c) return ToneBorder(c or Theme.skin.metal) end }

-- The current look's colors for something attached to a HUD piece, like a tab on top of a unit frame.
--   UI.PieceTone.fill(solid)   the piece's background color. solid: opaque, for parts that overlap.
--   UI.PieceTone.edge(c)       the edge color, or `c` if given
-- Both return a color function (r, g, b, a) for Theme.Tint.
UI.PieceTone = {
	fill = function(solid)
		return function()
			local look = Theme.Look()
			local r, g, b, a = Color(C.hud)
			return UI.LookFill(look, r, g, b, solid and 1 or UI.LookAlpha(look, a))
		end
	end,
	edge = function(c) return ToneBorder(c or Theme.skin.metal) end,
}

-- Whether the text still has color `c`, the one we set. If not, someone else colored it and we leave it.
local function Ours(fs, c)
	if not c then return true end
	local r, g, b = fs:GetTextColor()
	local cr, cg, cb = Color(c)
	return abs(r - cr) < 0.006 and abs(g - cg) < 0.006 and abs(b - cb) < 0.006
end

-- Color functions for a button with SetTone(c): Shade darkens c to k of it, Pale lightens it by k. They're cached because
-- a fade needs them every frame, and never freed. So pass SetTone a palette color, not a new table each time.
KEY.shades, KEY.pales = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function Shade(c, k)
	local by = KEY.shades[c]
	if not by then
		by = {}
		KEY.shades[c] = by
	end
	local fn = by[k]
	if not fn then
		fn = function()
			local r, g, b = Color(c)
			return r * k, g * k, b * k, 1
		end
		by[k] = fn
	end
	return fn
end
local function Pale(c, k)
	local by = KEY.pales[c]
	if not by then
		by = {}
		KEY.pales[c] = by
	end
	local fn = by[k]
	if not fn then
		fn = function()
			local r, g, b = Color(c)
			return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k, 1
		end
		by[k] = fn
	end
	return fn
end

-- Moves the text and glyphs one unit down and right while the button is pressed. Only their first anchor is moved.
local function Sink(s, down)
	local step = down and 1 or 0
	if step == s.step then return end
	for _, region in ipairs(s.sink) do
		local point, to, toPoint, x, y = region:GetPoint(1)
		if point then region:SetPoint(point, to, toPoint, x + step - s.step, y - step + s.step) end
	end
	s.step = step
end

-- Returns a color function for a button's face with fill `c`, following the make's lean, clear and prime. down: pressed.
local function KeyFace(make, c, primary, down)
	local own = primary and make.prime
	local tone = ToneFill(own and C.bgHot or c)
	local lean, clear = make.lean, make.clear
	-- The fill color's alpha is ignored.
	return function()
		local r, g, b
		local a = 1
		if primary and not own then
			r, g, b = Color(C.fill)
		else
			r, g, b = tone()
			if lean then
				local lr, lg, lb, lk = Color(lean)
				r, g, b = Blend(r, g, b, lr, lg, lb, lk)
			end
			if own == "dye" then
				local fr, fg, fb = Color(C.fill)
				r, g, b = Blend(r, g, b, fr, fg, fb, make.dye or 0.5)
			end
			a = clear or 1
		end
		if down then r, g, b = r * UI.PRESS, g * UI.PRESS, b * UI.PRESS end
		return r, g, b, a
	end
end

-- What the look's buttons are made of, for things with a different shape and edge (nameplates, tooltip cards). They
-- keep those and only take the look's color and texture. In Forged they stay as they are.
--   UI.LookMaterial(look) -> m   look: default the current one. Don't change the table you get.
--        m.tone          a color function for the background, or nil to keep yours
--        m.clear         its alpha, or nil
--        m.face, m.faceAlpha, m.faceColor   a texture over it, if any. A look can set it with `surface` (UI.LookKind).
--        m.sheen         the brushed sheen's alpha, or nil
--        m.rim           { r, g, b } to tint your edge with. UI.LookRim(look) returns the same as three numbers.
--        m.halo          true if the look has a glow in the accent color
--        m.shade         the share of your shadow to keep, 0 to 1
--   UI.LookSurface(owner, layer, sub) -> s   the background as textures, on sublevels `sub` and sub + 1. Place it with
--                        s:SetPoint, s:SetAllPoints and s:ClearAllPoints, and mask it with s:AddMaskTexture.
--   s:Dress(alpha, look) shows it. After that it follows theme changes by itself.
--   s:SetShown(on)       hides or shows it
do
	local RIM = { metal = { 1, 1, 1 }, white = { 1, 1, 1 }, dark = { 0.32, 0.32, 0.35 } }
	local NONE = {}
	local cache = {}   -- look -> its material. Cleared on SHY_THEME, since a look's options can change it.

	function UI.LookMaterial(look)
		look = look or Theme.Look()
		local m = cache[look]
		if m then return m end
		local make = UI.KEY_MAKES[look]
		local kind = KINDS[look]
		local own = kind and kind.surface or NONE
		m = { look = look, rim = RIM[make and make.rim or "metal"] or RIM.metal, halo = make ~= nil and make.halo == true }
		if make and not UI.LookSays("forged", look) then
			m.tone, m.clear = KeyFace(make, C.panel, false, false), make.clear
			if own.file then m.face, m.faceAlpha, m.faceColor = own.file, own.alpha or 1, own.color
			elseif make.face and make.grain then m.face, m.faceAlpha = make.face(), make.grain
			elseif make.grain then m.face, m.faceAlpha = LOOK.GRAIN, make.grain
			elseif make.brushed then m.face, m.faceAlpha, m.sheen = LOOK.BRUSHED, 1, KEY.SHEEN
			elseif make.frost then m.face, m.faceAlpha = UI.FROST, make.frost end
		end
		local shade = UI.LookSays("keyShade", look)
		if shade == nil then shade = UI.LookSays("shade", look) end
		m.shade = shade == false and 0 or type(shade) == "number" and shade or 1
		cache[look] = m
		return m
	end

	function UI.LookRim(look)
		local rim = UI.LookMaterial(look).rim
		return rim[1], rim[2], rim[3]
	end

	local surfaces = setmetatable({}, { __mode = "k" })
	local Surface = {}
	Surface.__index = Surface
	function Surface:SetPoint(...) for _, t in ipairs(self.list) do t:SetPoint(...) end end
	function Surface:SetAllPoints(...) for _, t in ipairs(self.list) do t:SetAllPoints(...) end end
	function Surface:ClearAllPoints() for _, t in ipairs(self.list) do t:ClearAllPoints() end end
	function Surface:AddMaskTexture(mask) for _, t in ipairs(self.list) do t:AddMaskTexture(mask) end end
	function Surface:SetShown(on)
		self.off = on == false
		if self.alpha then self:Dress(self.alpha, self.fixed) end
	end
	function Surface:Dress(alpha, look)
		self.alpha, self.fixed = alpha or 1, look
		alpha = self.alpha
		local m = UI.LookMaterial(look)
		local on = not self.off
		if on and m.tone then
			local r, g, b = m.tone()
			self.tone:SetVertexColor(r, g, b, alpha * (m.clear or 1))
		end
		self.tone:SetShown(on and m.tone ~= nil)
		if on and m.face then
			if self.file ~= m.face then
				self.file = m.face
				UI.Mipped(self.face, m.face, "REPEAT", "REPEAT")
				self.face:SetHorizTile(true)
				self.face:SetVertTile(true)
			end
			local ink = m.faceColor or RIM.white
			self.face:SetVertexColor(ink[1], ink[2], ink[3], m.faceAlpha * alpha)
		end
		self.face:SetShown(on and m.face ~= nil)
		if on and m.sheen then self.sheen:SetVertexColor(1, 1, 1, m.sheen * alpha) end
		self.sheen:SetShown(on and m.sheen ~= nil)
	end

	function UI.LookSurface(owner, layer, sub)
		sub = sub or 0
		local s = setmetatable({ owner = owner }, Surface)
		s.tone = owner:CreateTexture(nil, layer, nil, sub)
		s.tone:SetColorTexture(1, 1, 1, 1)
		s.face = owner:CreateTexture(nil, layer, nil, min(7, sub + 1))
		s.sheen = owner:CreateTexture(nil, layer, nil, min(7, sub + 1))
		UI.Mipped(s.sheen, LOOK.METAL_SHEEN)
		s.list = { s.tone, s.face, s.sheen }
		for _, t in ipairs(s.list) do t:Hide() end
		surfaces[s] = true
		return s
	end

	local function Redress(s)
		if s.alpha then s:Dress(s.alpha, s.fixed) end
	end
	Shy:On("SHY_THEME", function()
		wipe(cache)
		for s in pairs(surfaces) do
			if s.alpha and not Shy.WhenSeen(s.owner, s, Redress) then Redress(s) end
		end
	end)
end

-- Each look has a ring, the border of everything round (portraits, dials, the round part of a nameplate). It has up to
-- four layers, each one file with mipmaps, so it works at any size:
--   file    <prefix>        not tinted
--   grey    <prefix>Grey    under it, tinted with `tint`
--   key     <prefix>Key     in the accent color, or `keyTint`
--   light   <prefix>Light   the accent color as light, added
-- A look gives its ring as `ring`, a function that returns UI.LookRingFiles(...).
--   UI.LookRingFiles(prefix, spec) -> art   spec.grey, spec.key, spec.light: true for each layer it has. base: false if
--                           there's no plain file. fine: true if it has a thin ring too (<prefix>Fine...). pad: how far
--                           the art reaches past the circle, as a share of its width (RING_PAD). glow: how far the
--                           light is lightened, 0 to 1 (0.5). tint, keyTint: a color or color function.
--   UI.LookRingArt(look, size, fine, x) -> art, or nil if the look has none   for a circle `size` wide. look: default the
--                           current one. fine: the thin ring, if it has one. x: the frame it's on, for UI.LookOption. art
--                           has the layers' files, glow, tint and keyTint, and `span`, the size to draw it at. Don't
--                           change the table you get.
--   UI.LookRingTint(art) -> r, g, b   the grey layer's color (default the theme's metal)
UI.RING_PAD = 0.125

function UI.LookRingFiles(prefix, spec, fine)
	local art = {
		file = spec.base ~= false and prefix or nil, grey = spec.grey and prefix .. "Grey" or nil,
		key = spec.key and prefix .. "Key" or nil, light = spec.light and prefix .. "Light" or nil,
		pad = spec.pad or UI.RING_PAD, glow = spec.glow, tint = spec.tint, keyTint = spec.keyTint,
	}
	-- The `fine` parameter is only for this call.
	if spec.fine and not fine then art.fine = UI.LookRingFiles(prefix .. "Fine", spec, true) end
	return art
end

-- A look's ring function -> its art, or a sample's options -> a table of the same. Cleared when a look's options change.
Kin.ringArt = setmetatable({}, { __mode = "k" })
function UI.LookRingArt(look, size, fine, x)
	look = look or Theme.Look()
	local ring = UI.LookSays("ring", look)
	if not ring then return nil end
	local stamp = Theme.LookStamp()
	if Kin.ringStamp ~= stamp then
		Kin.ringStamp = stamp
		for k in pairs(Kin.ringArt) do Kin.ringArt[k] = nil end
	end
	-- Art for a sample with separate options is cached apart from the shared art.
	local kept, own = Kin.ringArt, x and (x.options or x.shyOptions)
	if own then
		kept = Kin.ringArt[own] or {}
		Kin.ringArt[own] = kept
	end
	local art = kept[ring]
	if art == nil then
		art = ring(x) or false
		kept[ring] = art
	end
	if not art then return nil end
	if fine and art.fine then art = art.fine end
	local sized = art.sized
	if not sized then
		sized = {}
		art.sized = sized
	end
	local out = sized[size]
	if not out then
		out = {}
		for k, v in pairs(art) do
			if k ~= "sized" then out[k] = v end
		end
		out.span = size * (1 + 2 * art.pad)
		sized[size] = out
	end
	return out
end

function UI.LookRingTint(art)
	local c = art and art.tint or Theme.skin.metal
	if type(c) == "function" then return c() end
	return c[1], c[2], c[3]
end

-- Puts the current look's ring around a round texture (`dial`). It shows and hides with the dial and follows the theme.
--   UI.LookRing(dial, size, owner, fine) -> ring   size: the circle's width. owner: the frame to draw it on, if the dial's
--                         own would put it under something. fine: the thin ring.
--   ring:Plain(plain)     false hides the ring, for a dial whose rim shows a color that means something. true shows it.
--   ring:Worn()           true while the look's ring shows. The dial's owner then hides the dial's rim.
do
	local rings = setmetatable({}, { __mode = "k" })
	local Ring = {}
	Ring.__index = Ring
	local PARTS = { "grey", "base", "key", "light" }   -- bottom to top
	local FILES = { grey = "grey", base = "file", key = "key", light = "light" }

	function Ring:Dress()
		local art = UI.LookRingArt(Theme.Look(), self.size, self.fine, self.owner)
		local on = art ~= nil and self.plain and self.dial:IsShown()
		self.on = on and true or false
		-- UI.LookRingArt returns the same table until the look or its options change, and Theme.Tint keeps the colors right,
		-- so the same table means nothing to do.
		local key = on and art or false
		if key == self.worn then return end
		self.worn = key
		for _, name in ipairs(PARTS) do
			local t = self[name]
			local file = on and art[FILES[name]] or nil
			t:SetShown(file ~= nil)
			if file then
				if t.shyRingFile ~= file then
					t.shyRingFile = file
					UI.Mipped(t, file)
				end
				t:SetSize(art.span, art.span)
			end
		end
		if not on then return end
		local tints = art.tints
		if not tints then
			local lift = art.glow or 0.5
			tints = {
				grey = function() return UI.LookRingTint(art) end,
				light = function()
					local r, g, b = Theme.Accent()
					return r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift
				end,
			}
			art.tints = tints
		end
		Theme.Tint(self.grey, tints.grey, 1)
		Theme.Tint(self.key, art.keyTint or Theme.Accent, 1)
		Theme.Tint(self.light, tints.light, 1)
	end

	function Ring:Worn()
		return self.on == true
	end

	function Ring:Plain(plain)
		plain = plain ~= false
		if self.plain == plain then return end
		self.plain = plain
		self:Dress()
	end

	function UI.LookRing(dial, size, owner, fine)
		local layer, sub = "ARTWORK", 0
		if not owner then
			owner = dial:GetParent()
			layer, sub = dial:GetDrawLayer()
			layer, sub = layer or "ARTWORK", sub or 0
		end
		local ring = setmetatable({ dial = dial, owner = owner, size = size, fine = fine == true, plain = true, parts = {} }, Ring)
		for i, name in ipairs(PARTS) do
			local t = owner:CreateTexture(nil, layer, nil, min(7, sub + i))
			t:SetPoint("CENTER", dial, "CENTER")
			if name == "light" then t:SetBlendMode("ADD") end
			t:SetSnapToPixelGrid(false)   -- keeps it centered on the dial
			t:SetTexelSnappingBias(0)
			t:Hide()
			ring[name] = t
			ring.parts[i] = t
		end
		local function Follow() ring:Dress() end
		hooksecurefunc(dial, "Show", Follow)
		hooksecurefunc(dial, "Hide", Follow)
		hooksecurefunc(dial, "SetShown", Follow)
		rings[ring] = true
		ring:Dress()
		return ring
	end

	local function Redress(ring) ring:Dress() end
	Shy:On("SHY_THEME", function()
		local rank = Shy.Turns.RANK.piece
		for ring in pairs(rings) do
			Shy.Turns.Seen(ring.dial, Redress, ring, rank)
		end
	end)
end

-- The pulsing glow around a unit frame: gold while you rest, red while you attack, as on the default frames.
--   UI.StatusPulse(t, color, strength)   shows texture t in color ({ r, g, b }) at alpha `strength`, pulsing. nil hides it.
--   UI.StatusHalo(f, color, steady)      a glow around frame f, outside its border
--   UI.StatusCircle(f, at, size, color, steady)   a glow around a circle `size` wide, centered on `at`, drawn on f
-- steady: a second glow in the same place that doesn't pulse (your pet's threat). The two are hidden separately, each by
-- passing a nil color.
-- span: seconds from dim to bright. low: the dimmest, as a share of `strength`. halo: how far the round glow reaches past
-- the circle, as a share of its width. reach: how far the glow around a frame reaches past it, in units.
UI.STATUS = { span = 0.5, low = 55 / 255, strength = 0.85, halo = 0.2, reach = 12 }

function UI.StatusPulse(t, color, strength)
	local group = t.shyPulse
	if not color then
		if group then group:Stop() end
		t:Hide()
		return
	end
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("BOUNCE")
		local fade = group:CreateAnimation("Alpha")
		fade:SetFromAlpha(UI.STATUS.low)
		fade:SetToAlpha(1)
		fade:SetDuration(UI.STATUS.span)
		fade:SetSmoothing("NONE")
		t.shyPulse = group
	end
	t:SetVertexColor(color[1], color[2], color[3], strength or UI.STATUS.strength)
	t:Show()
	if not group:IsPlaying() then group:Play() end
end

do
	-- Sublevel -7 puts it above the frame's shadow and below its background.
	local function StatusRegion(f, key)
		local t = f[key]
		if not t then
			t = f:CreateTexture(nil, "BACKGROUND", nil, -7)
			t:SetBlendMode("ADD")
			t:Hide()
			f[key] = t
		end
		return t
	end

	local function StatusLit(t, color, steady)
		if not steady then return UI.StatusPulse(t, color) end
		if color then t:SetVertexColor(color[1], color[2], color[3], UI.STATUS.strength) end
		t:SetShown(color ~= nil)
	end

	function UI.StatusHalo(f, color, steady)
		local key = steady and "shySteadyHalo" or "shyStatusHalo"
		if not (color or f[key]) then return end
		local t = StatusRegion(f, key)
		if color then
			if not t.shyHalo then
				t.shyHalo = true
				UI.Mipped(t, LOOK.HALO)
				t:SetTextureSliceMargins(LOOK.HALO_SLICE, LOOK.HALO_SLICE, LOOK.HALO_SLICE, LOOK.HALO_SLICE)
			end
			local h = f.shyLook
			local out = UI.STATUS.reach + UI.LookOut(h or Theme.Look())
			if h and h.to then
				Kin.Lay(h, t, out)
			else
				t:SetPoint("TOPLEFT", f, "TOPLEFT", -out, out)
				t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", out, -out)
			end
		end
		StatusLit(t, color, steady)
	end

	function UI.StatusCircle(f, at, size, color, steady)
		local key = steady and "shySteadyCircle" or "shyStatusCircle"
		if not (color or f[key]) then return end
		local t = StatusRegion(f, key)
		if color then
			if not t.shyRing then
				t.shyRing = true
				UI.Mipped(t, Shy.MEDIA .. "RingHalo")
				t:SetSnapToPixelGrid(false)   -- keeps it centered
				t:SetTexelSnappingBias(0)
			end
			local span = size * (1 + 2 * UI.STATUS.halo)
			t:SetSize(span, span)
			t:ClearAllPoints()
			t:SetPoint("CENTER", at, "CENTER")
		end
		StatusLit(t, color, steady)
	end
end

-- Brightens a texture by drawing a copy of it on top, added. Unlike a glow, nothing is drawn outside its shape.
--   UI.Shine(texture, owner, layer, sub) -> texture   prepares it. owner: the texture's frame. layer, sub: where to draw
--                                       the copy, just above the texture. Call it before giving the texture its art.
--   UI.SetShine(texture, k)             how bright, 0 to 1
--   UI.ShineOf(texture) -> k
-- The copy repeats the calls in FORWARD, so SetAtlas isn't copied. UI.Shine replaces those methods on the texture. That's
-- because nameplate textures can't be read back, so the values have to be remembered as they're set. Only use it on
-- textures we made. The copy itself is only made when it's first needed.
do
	local FORWARD = { "SetTexture", "SetTexCoord", "SetTextureSliceMargins", "SetTextureSliceMode", "SetVertexColor",
		"SetHorizTile", "SetVertTile" }
	local METHODS = { "SetShown", "Show", "Hide" }   -- every method that's replaced: these and FORWARD
	for _, name in ipairs(FORWARD) do METHODS[#METHODS + 1] = name end
	-- texture -> { owner, layer, sub, k, alpha,
	--   base    the original methods
	--   shown   whether the texture shows (nil: not checked yet)
	--   kept    method name -> its last arguments
	--   twin    the copy, once made. up: whether it shows. stale: it missed some calls. }
	local shines = setmetatable({}, { __mode = "k" })
	local bases = setmetatable({}, { __mode = "k" })    -- a texture's metatable -> the original methods
	local Shared = {}                                    -- method name -> our replacement

	-- Shows or hides the copy, making and updating it first if needed.
	local function Up(s, texture)
		local shown = s.shown
		if shown == nil and s.k > 0 then
			shown = texture:IsShown() and true or false
			s.shown = shown
		end
		if shown and s.k > 0 then
			local twin = s.twin
			if not twin then
				twin = s.owner:CreateTexture(nil, s.layer, nil, s.sub)
				twin:SetAllPoints(texture)
				twin:SetBlendMode("ADD")
				s.twin, s.stale = twin, true
			end
			if s.stale then
				s.stale = false
				local kept = s.kept
				for _, name in ipairs(FORWARD) do
					local given = kept[name]
					if given then twin[name](twin, unpack(given, 1, given.n)) end
				end
			end
			if s.alpha ~= s.k then
				s.alpha = s.k
				twin:SetAlpha(s.k)
			end
			if not s.up then
				s.up = true
				twin:Show()
			end
		elseif s.up then
			s.up = false
			s.twin:Hide()
		end
	end

	for _, name in ipairs(FORWARD) do
		Shared[name] = function(self, ...)
			local s = shines[self]
			local own = s.base[name]
			own(self, ...)
			local given = s.kept[name]
			if not given then
				given = {}
				s.kept[name] = given
			end
			given.n = select("#", ...)
			given[1], given[2], given[3], given[4], given[5], given[6], given[7], given[8] = ...
			local twin = s.up and s.twin
			if twin then twin[name](twin, ...) else s.stale = true end
		end
	end
	local function Shows(self, s, shown)
		if shown == s.shown then return end
		s.shown = shown
		if s.k > 0 then Up(s, self) end
	end
	function Shared.SetShown(self, shown)
		local s = shines[self]
		s.base.SetShown(self, shown)
		Shows(self, s, shown and true or false)
	end
	function Shared.Show(self)
		local s = shines[self]
		s.base.Show(self)
		Shows(self, s, true)
	end
	function Shared.Hide(self)
		local s = shines[self]
		s.base.Hide(self)
		Shows(self, s, false)
	end

	function UI.Shine(texture, owner, layer, sub)
		if shines[texture] then return texture end
		local meta = getmetatable(texture) or bases
		local base = bases[meta]
		if not base then
			base = {}
			bases[meta] = base
		end
		-- A method set on the texture itself is a hook. Keep it for this texture only.
		local own
		for _, name in ipairs(METHODS) do
			local has = rawget(texture, name)
			if has ~= nil then
				own = own or setmetatable({}, { __index = base })
				own[name] = has
			elseif base[name] == nil then
				base[name] = texture[name]
			end
			texture[name] = Shared[name]
		end
		shines[texture] = { owner = owner, layer = layer, sub = sub, base = own or base, kept = {}, k = 0, up = false,
			stale = false }
		return texture
	end

	function UI.ShineOf(texture)
		local s = shines[texture]
		return s and s.k or 0
	end

	function UI.SetShine(texture, k)
		local s = shines[texture]
		if not s then return end
		k = k or 0
		if k == s.k then return end
		s.k = k
		Up(s, texture)
	end
end

-- The color functions for a button's face, from not pressed to pressed in PRESS_STEPS steps. Buttons with the same make,
-- fill and primary share a set, so a fade makes no new functions.
KEY.PRESS_STEPS = 16
-- make -> fill -> primary -> its set. The values are weak, and each set refers back to the tables above it (_byFill,
-- _byPart). So the whole path lives as long as a button uses the set, and is freed after. A strong table with weak keys
-- would never free them in Lua 5.1.
KEY.faceSets = setmetatable({}, { __mode = "kv" })
function KEY.FaceSet(make, c, primary)
	local byFill = KEY.faceSets[make]
	if not byFill then
		byFill = setmetatable({}, { __mode = "kv" })
		KEY.faceSets[make] = byFill
	end
	local byPart = byFill[c or KEY]
	if not byPart then
		byPart = setmetatable({}, { __mode = "v" })
		byFill[c or KEY] = byPart
	end
	local f = byPart[primary and true or false]
	if not f then
		f = { make = make, c = c, primary = primary, _byFill = byFill, _byPart = byPart,
			up = KeyFace(make, c, primary, false), down = KeyFace(make, c, primary, true) }
		byPart[primary and true or false] = f
	end
	return f
end
-- press: 0 to 1. The set is kept in s.faces.
local function KeyFacePress(s, make, c, primary, press)
	local f = s.faces
	if not (f and f.make == make and f.c == c and f.primary == primary) then
		f = KEY.FaceSet(make, c, primary)
		s.faces = f
	end
	local step = floor(press * KEY.PRESS_STEPS + 0.5)
	if step <= 0 then return f.up end
	if step >= KEY.PRESS_STEPS then return f.down end
	local fn = f[step]
	if not fn then
		local k, up, down = step / KEY.PRESS_STEPS, f.up, f.down
		fn = function()
			local r0, g0, b0, a0 = up()
			local r1, g1, b1, a1 = down()
			return r0 + (r1 - r0) * k, g0 + (g1 - g0) * k, b0 + (b1 - b0) * k, a0 + (a1 - a0) * k
		end
		f[step] = fn
	end
	return fn
end
UI.KeyFace = KeyFace

-- Text and glyph colors that read on a button, and the parts of a make: UI.KeySeen, UI.KeyFloor, UI.KeyPolar, UI.FaceInk,
-- UI.KeyLift, UI.KeyLifted, UI.KeyGloss, UI.KeyRim, UI.KeyHover. Also here: UI.HurtCurve, UI.ControlFilters, UI.AuraTime
-- and UI.PaperPage.
do
-- The accent color at the middle of frame f. It depends on the position only when the accent is a gradient.
local function AccentAt(f)
	local g = Theme.Gradient()
	if not g or not Theme.Measurable(f) then return Theme.Accent() end
	local left, right = f:GetLeft(), f:GetRight()
	if issecretvalue(left) or issecretvalue(right) or not (left and right) or right < left then return Theme.Accent() end
	local mid = (left + right) / 2
	if g.spread == "along" then
		local frame = f:GetParent()
		local fl, fr = frame and frame:GetLeft(), frame and frame:GetRight()
		if issecretvalue(fl) or issecretvalue(fr) or not (fl and fr) or fr <= fl then return Theme.Accent() end
		return Theme.At((mid - fl) / (fr - fl))
	end
	local scale, screen = f:GetEffectiveScale(), UIParent:GetWidth() * UIParent:GetEffectiveScale()
	if issecretvalue(scale) or not (scale and screen and screen > 0) then return Theme.Accent() end
	return Theme.At(mid * scale / screen)
end

-- UI.KeySeen(f, face, wash) -> a color function: how `face` looks on screen, blended over the panel color if it's see-
-- through, with the accent over it at alpha `wash`. f can be nil when wash is 0.
local function Seen(f, face, wash)
	return function()
		local r, g, b, a = face()
		if a and a < 1 then
			local p = C.panel
			r, g, b = Blend(p[1], p[2], p[3], r, g, b, a)
		end
		if wash and wash > 0 then
			local ar, ag, ab = AccentAt(f)
			r, g, b = Blend(r, g, b, ar, ag, ab, wash)
		end
		return r, g, b, 1
	end
end
UI.KeySeen = Seen

-- UI.KeyFloor(ink, seen, lc, polar) -> a color function: `ink`, changed only as much as it takes to read on `seen`
-- (UI.KeySeen) with a contrast of at least lc (APCA, default Theme.LC_LABEL).
-- polar: "light" only lets it get lighter and "dark" only darker (UI.KeyPolar). Without it, a brighter background on
-- hover could turn light text dark for a frame.
local function Floor(ink, seen, lc, polar)
	local want = lc or Theme.LC_LABEL
	return function()
		local ir, ig, ib = Color(ink)
		local fr, fg, fb = seen()
		if not polar then
			local r, g, b = Theme.Readable(ir, ig, ib, fr, fg, fb, want)
			return r, g, b, 1
		end
		local Lc = Theme.Lc
		if abs(Lc(ir, ig, ib, fr, fg, fb)) >= want then return ir, ig, ib, 1 end
		local to = polar == "light" and 1 or 0
		local lo, hi = 0, 1
		for _ = 1, 12 do
			local t = (lo + hi) / 2
			if abs(Lc(ir + (to - ir) * t, ig + (to - ig) * t, ib + (to - ib) * t, fr, fg, fb)) >= want then hi = t else lo = t end
		end
		return ir + (to - ir) * hi, ig + (to - ig) * hi, ib + (to - ib) * hi, 1
	end
end
UI.KeyFloor = Floor

-- "light" if white text reads better on `seen`, "dark" if black does. Pass the button's color when it's not hovered.
function UI.KeyPolar(seen)
	local r, g, b = seen()
	return abs(Theme.Lc(1, 1, 1, r, g, b)) >= abs(Theme.Lc(0, 0, 0, r, g, b)) and "light" or "dark"
end

-- UI.FaceInk(fs, piece, face, ink) colors a font string, and its shadow if text shadows are on, to read on a background.
--   piece: the frame with that background. face: its color, or a color function (Theme.Accent for the accent color).
--   ink: the color you'd like (C.text). If it doesn't read there, Theme.InkOn picks another.
-- Light text gets a dark shadow in the background's hue, stronger the lower the contrast. Dark text gets a faint light
-- one below it. It follows theme changes. Call it again when the background changes, or when `piece` moves and the accent
-- is a gradient.
-- FACE_SHADE: least, most: the dark shadow's alpha. It's strongest at a contrast (APCA Lc) `short` below `firm`.
-- deep: its highest lightness. keep: the share of the background's saturation it keeps. lift: the light shadow's alpha.
-- pale: how far that's lightened toward white. reach: how much the text shadow strength setting adds to its offset and
-- alpha.
local FACE_SHADE = { least = 0.2, most = 0.7, firm = 90, short = 30, deep = 0.09, keep = 0.6, lift = 0.22, pale = 0.6,
	reach = 0.5 }
local faced = setmetatable({}, { __mode = "k" })   -- font string -> { piece, face, ink, shade, and the result }

local function FaceColor(piece, face)
	if face == Theme.Accent then return AccentAt(piece) end
	local r, g, b, a = Color(face)
	if a < 1 then
		local p = C.panel
		r, g, b = Blend(p[1], p[2], p[3], r, g, b, a)
	end
	return r, g, b
end

-- For Theme.ShadeOn. Returns dx, dy, r, g, b, a.
local function FaceShade(fs, strength)
	local w = faced[fs]
	local S = FACE_SHADE
	if not (w and w.shade) then return 1, -1, 0, 0, 0, S.least end
	local sh = w.shade
	if sh.light then
		local o = 1 + S.reach * strength
		return o, -o, sh[1], sh[2], sh[3], min(1, sh[4] * (1 + S.reach * strength))
	end
	return 0, -1, sh[1], sh[2], sh[3], sh[4]
end

local function FaceDress(fs)
	local w = faced[fs]
	if not w then return end
	local S = FACE_SHADE
	local fr, fg, fb = FaceColor(w.piece, w.face)
	local ir, ig, ib = Color(w.ink)
	local Lc = Theme.Lc
	if abs(Lc(ir, ig, ib, fr, fg, fb)) < Theme.LC_LABEL then ir, ig, ib = Theme.InkOn(fr, fg, fb) end
	local lc = Lc(ir, ig, ib, fr, fg, fb)
	local h, s, l = Theme.ToHSL(fr, fg, fb)
	local shade = w.shade
	if not shade then
		shade = {}
		w.shade = shade
	end
	if lc < 0 then
		local short = max(0, min(1, (S.firm + lc) / S.short))
		local sr, sg, sb = Theme.FromHSL(h, s * S.keep, min(l, S.deep))
		shade[1], shade[2], shade[3], shade[4], shade.light = sr, sg, sb, S.least + (S.most - S.least) * short, true
	else
		local pr, pg, pb = Theme.FromHSL(h, s * S.keep, l + (1 - l) * S.pale)
		shade[1], shade[2], shade[3], shade[4], shade.light = pr, pg, pb, S.lift, false
	end
	w.ir, w.ig, w.ib = ir, ig, ib
	local inkFn = w.inkFn
	if not inkFn then
		inkFn = function() return w.ir, w.ig, w.ib, 1 end
		w.inkFn = inkFn
	end
	Theme.Ink(fs, inkFn)
	Theme.ShadeOn(fs, FaceShade)
end

function UI.FaceInk(fs, piece, face, ink)
	local w = faced[fs] or {}
	faced[fs] = w
	w.piece, w.face, w.ink = piece, face, ink or C.text
	FaceDress(fs)
end

Shy:On("SHY_THEME", function() Shy.EachSeen(faced, FaceDress) end)

-- A curve that turns a unit's health into an alpha: 0 at full health, 1 otherwise. Health can be a secret value, so it
-- can't be compared in Lua, but this result can go straight to SetAlpha.
--   region:SetAlpha(UnitHealthPercent(unit, true, UI.HurtCurve()))
local hurt
function UI.HurtCurve()
	if not hurt then
		hurt = C_CurveUtil.CreateCurve()
		hurt:SetType(Enum.LuaCurveType.Linear)
		hurt:AddPoint(0, 1)
		hurt:AddPoint(0.9999, 1)
		hurt:AddPoint(1, 0)
	end
	return hurt
end

-- Adds a longest duration to a set of aura filters for crowd control and returns them. The game also counts some long
-- auras as crowd control, such as a bonus experience buff. maxDuration leaves out auras that never expire too.
UI.CONTROL_LONGEST = 300   -- seconds
function UI.ControlFilters(filters)
	filters = filters or {}
	filters.maxDuration = UI.CONTROL_LONGEST
	return filters
end

-- A formatter for an aura's time left, like "40m" or "8s". It rounds up, so a new 2 hour buff shows "2h", not "1h".
-- Give it to a duration text (SetFormatter) or an aura button (textFormatter). The game does the formatting, so it works
-- with secret times.
do
	local tight
	function UI.AuraTime()
		if not tight then
			tight = C_StringUtil.CreateNumericRuleFormatter()
			local up, at = Enum.NumericRuleFormatRounding.Up, UI.TIME_LEFT
			tight:SetBreakpoints({
				{ threshold = 0, format = "%ds", components = { { step = 1, rounding = up } } },
				{ threshold = at.min, format = "%dm", components = { { div = SECONDS_PER_MIN, step = 1, rounding = up } } },
				{ threshold = at.hour, format = "%dh", components = { { div = SECONDS_PER_HOUR, step = 1, rounding = up } } },
				{ threshold = at.day, format = "%dd", components = { { div = SECONDS_PER_DAY, step = 1, rounding = up } } },
			})
		end
		return tight
	end
end

-- UI.PaperPage: a page for a quest's text or a letter. It's either a plain card or one of the game's paper textures,
-- scaled to cover the page and cropped at the bottom or sides, with its edges faded. It clips its children.
--   local page = UI.PaperPage(parent, { feather = 22 })   feather: the width of the faded edge
--   page:Lay(paper) -> face, ink, title   call it for every new paper and after every resize
--     paper: nil for the card, or one of:
--       { atlas = name, material = "Parchment" }              one picture
--       { atlas = name, material = ..., fit = true, crop = { u0, u1, v0, v1 } }   one picture stretched to the page, with
--                                                            its top and bottom kept in shape. No faded edge. crop: the
--                                                            part of the atlas to use, 0 to 1.
--       { material = "Stone", pieces = true }                 the four textures of an item text material
--       { files = { { file, x, y, w, h }, ... }, spread = { w, h }, material = "Parchment" }   several pictures
--     face: the background's color, for UI.FaceInk(fs, page, face, ink)
--     ink, title: the game's text and title colors for that paper. On the card ink is C.text and title is nil.
--   page.on: the current paper, or nil
UI.PAPER_TONE = {   -- the average color of each paper
	Parchment = { 0.80, 0.70, 0.52 }, ParchmentLarge = { 0.80, 0.70, 0.52 }, Stone = { 0.20, 0.19, 0.21 },
	Marble = { 0.76, 0.77, 0.77 }, Silver = { 0.27, 0.29, 0.31 }, Bronze = { 0.82, 0.55, 0.18 },
	Valentine = { 0.91, 0.88, 0.80 }, Progenitor = { 0.22, 0.21, 0.19 },
}
UI.PAPER_PIECES = {   -- where a material's four textures go. spread: their total size, without the empty bottom.
	files = { { "TopLeft", 0, 0, 256, 256 }, { "TopRight", 256, 0, 64, 256 }, { "BotLeft", 0, 256, 256, 128 }, { "BotRight", 256, 256, 64, 128 } },
	spread = { 320, 356 },
}

local function PaperCard()
	return C.bg[1], C.bg[2], C.bg[3], 0.55
end

local function PaperLay(page, paper)
	local function PaperSnap(region)
		region:SetSnapToPixelGrid(true)
		region:SetTexelSnappingBias(0)
	end
	local wide, tall = page:GetWidth(), page:GetHeight()
	if issecretvalue(wide) or issecretvalue(tall) then wide, tall = 1, 1 end
	local per = UI.Per(page)
	page.on = paper
	page.paper:Hide()
	for _, piece in ipairs(page.pieces) do piece:Hide() end
	local fitted = paper ~= nil and paper.fit == true
	for _, f in ipairs(page.feather) do f:SetShown(paper ~= nil and not fitted) end
	for _, edge in ipairs(page.line) do edge:SetShown(paper == nil) end
	if not paper then
		UI.Paint(page.card, C.bg, 0.55)
		page.card:Show()
		return PaperCard, C.text
	end
	page.card:Hide()
	local textInk, titleInk = GetMaterialTextColors(paper.material)
	local tone = UI.PAPER_TONE[paper.material]
	if not tone then
		local lum = textInk and (0.2126 * textInk[1] + 0.7152 * textInk[2] + 0.0722 * textInk[3]) or 0
		tone = lum > 0.5 and UI.PAPER_TONE.Stone or UI.PAPER_TONE.Parchment
	end
	if paper.atlas and fitted then
		local info = C_Texture.GetAtlasInfo(paper.atlas)
		local crop, file = paper.crop, info and (info.file or info.filename)
		if crop and info and wide > 4 and tall > 4 then
			-- Three strips. Only the middle one stretches, so the paper's corners keep their shape at any height.
			local l0, r0 = info.leftTexCoord or 0, info.rightTexCoord or 1
			local t0, b0 = info.topTexCoord or 0, info.bottomTexCoord or 1
			local u0, u1 = l0 + (r0 - l0) * crop[1], l0 + (r0 - l0) * crop[2]
			local vt0, vt1 = t0 + (b0 - t0) * crop[3], t0 + (b0 - t0) * crop[4]
			local sw = max(1, (info.width or wide) * (crop[2] - crop[1]))
			local sh = max(1, (info.height or tall) * (crop[4] - crop[3]))
			local cap = UI.Px(min(84, tall / 3), per, 1)
			local vf = min(0.33, (cap / wide) * (sw / sh))
			local vm0, vm1 = vt0 + (vt1 - vt0) * vf, vt1 - (vt1 - vt0) * vf
			local top, mid, bot = page.pieces[1], page.pieces[2], page.pieces[3]
			for _, p in ipairs({ top, mid, bot }) do
				if file then p:SetTexture(file) else p:SetAtlas(paper.atlas) end
				p:ClearAllPoints()
				PaperSnap(p)
				p:Show()
			end
			top:SetPoint("TOPLEFT", page, "TOPLEFT")
			top:SetPoint("TOPRIGHT", page, "TOPRIGHT")
			top:SetHeight(cap)
			top:SetTexCoord(u0, u1, vt0, vm0)
			bot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT")
			bot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT")
			bot:SetHeight(cap)
			bot:SetTexCoord(u0, u1, vm1, vt1)
			mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
			mid:SetPoint("BOTTOMRIGHT", bot, "TOPRIGHT")
			mid:SetTexCoord(u0, u1, vm0, vm1)
		else
			page.paper:ClearAllPoints()
			page.paper:SetAllPoints(page)
			if crop and file then
				local l0, r0 = info.leftTexCoord or 0, info.rightTexCoord or 1
				local t0, b0 = info.topTexCoord or 0, info.bottomTexCoord or 1
				page.paper:SetTexture(file)
				page.paper:SetTexCoord(l0 + (r0 - l0) * crop[1], l0 + (r0 - l0) * crop[2],
					t0 + (b0 - t0) * crop[3], t0 + (b0 - t0) * crop[4])
			else
				page.paper:SetTexCoord(0, 1, 0, 1)
				page.paper:SetAtlas(paper.atlas)
			end
			PaperSnap(page.paper)
			page.paper:Show()
		end
		return tone, textInk, titleInk
	end
	local files, spread = paper.files, paper.spread
	if paper.pieces then
		files, spread = {}, UI.PAPER_PIECES.spread
		for i, def in ipairs(UI.PAPER_PIECES.files) do
			files[i] = { "Interface\\ItemTextFrame\\ItemText-" .. paper.material .. "-" .. def[1], def[2], def[3], def[4], def[5] }
		end
	end
	local w, h
	if paper.atlas then
		local info = C_Texture.GetAtlasInfo(paper.atlas)
		w, h = info.width, info.height
	else
		w, h = spread[1], spread[2]
	end
	local k = max(wide / w, tall / h)
	local left = UI.Px((wide - w * k) / 2, per)
	if paper.atlas then
		page.paper:SetTexCoord(0, 1, 0, 1)
		page.paper:SetAtlas(paper.atlas)
		page.paper:ClearAllPoints()
		page.paper:SetPoint("TOPLEFT", page, "TOPLEFT", left, 0)
		page.paper:SetSize(UI.Px(w * k, per, 1), UI.Px(h * k, per, 1))
		PaperSnap(page.paper)
		page.paper:Show()
	else
		for i, def in ipairs(files) do
			local piece = page.pieces[i]
			if not piece then
				piece = page:CreateTexture(nil, "BACKGROUND", nil, -6)
				page.pieces[i] = piece
			end
			local x0, y0 = UI.Px(left + def[2] * k, per), UI.Px(def[3] * k, per)
			local x1, y1 = UI.Px(left + (def[2] + def[4]) * k, per), UI.Px((def[3] + def[5]) * k, per)
			piece:SetTexture(def[1])
			piece:SetTexCoord(0, 1, 0, 1)   -- `fit` crops these same textures
			piece:ClearAllPoints()
			piece:SetPoint("TOPLEFT", page, "TOPLEFT", x0, -y0)
			piece:SetSize(max(1, x1 - x0), max(1, y1 - y0))
			PaperSnap(piece)
			piece:Show()
		end
	end
	-- The faded edge, in a darker shade of the paper.
	local r, g, b = tone[1] * 0.45, tone[2] * 0.45, tone[3] * 0.45
	for _, f in ipairs(page.feather) do
		Shy.Gradient(f, f.way, r, g, b, 0.55 * f.from, r, g, b, 0.55 * f.to)
	end
	return tone, textInk, titleInk
end

function UI.PaperPage(parent, opts)
	local feather = opts and opts.feather or 22
	local page = CreateFrame("Frame", nil, parent)
	page:SetClipsChildren(true)
	page.card = page:CreateTexture(nil, "BACKGROUND", nil, -8)
	page.card:SetAllPoints()
	page.line = {}
	for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local edge = page:CreateTexture(nil, "BORDER")
		edge:SetPoint(side[1])
		edge:SetPoint(side[2])
		if i <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
		edge:SetColorTexture(1, 1, 1, i == 1 and 0.08 or 0.05)
		page.line[i] = edge
	end
	page.paper = page:CreateTexture(nil, "BACKGROUND", nil, -6)
	page.pieces = {}
	for i = 1, 4 do page.pieces[i] = page:CreateTexture(nil, "BACKGROUND", nil, -6) end
	page.feather = {}
	for i, way in ipairs({ { "TOP", "VERTICAL", 0, 1 }, { "BOTTOM", "VERTICAL", 1, 0 }, { "LEFT", "HORIZONTAL", 1, 0 }, { "RIGHT", "HORIZONTAL", 0, 1 } }) do
		local f = page:CreateTexture(nil, "BACKGROUND", nil, -4)
		f:SetColorTexture(1, 1, 1, 1)
		f:SetPoint(way[1])
		if i <= 2 then
			f:SetPoint("LEFT")
			f:SetPoint("RIGHT")
			f:SetHeight(feather)
		else
			f:SetPoint("TOP")
			f:SetPoint("BOTTOM")
			f:SetWidth(feather)
		end
		f.way, f.from, f.to = way[2], way[3], way[4]
		page.feather[i] = f
	end
	page.Lay = PaperLay
	return page
end

-- The alpha of the shadow under a make's text and glyphs. 0 for none.
local function Lift(make)
	return make.lift or 0.6
end
UI.KeyLift = Lift

-- Makes or updates a glyph's shadow, a copy of its picture one unit down and right.
local function GlyphShade(glyph)
	local t = glyph.shyShade
	if not t then
		local layer, sub = glyph:GetDrawLayer()
		t = glyph:GetParent():CreateTexture(nil, layer, nil, max(-8, (sub or 0) - 1))
		t:SetPoint("TOPLEFT", glyph, "TOPLEFT", 1, -1)
		t:SetPoint("BOTTOMRIGHT", glyph, "BOTTOMRIGHT", 1, -1)
		glyph.shyShade = t
	end
	-- What was copied last is kept on the shadow, so only a change is copied.
	local atlas = glyph:GetAtlas()
	if type(atlas) == "string" and atlas ~= "" then
		if t.shyAtlas ~= atlas then
			t.shyAtlas, t.shyFile, t.shyTurn = atlas, nil, nil
			t:SetAtlas(atlas)
		end
	else
		local file = glyph:GetTexture()
		local a, b, c, d, e, f, g, h = glyph:GetTexCoord()
		if t.shyAtlas or t.shyFile ~= file or t.shyC1 ~= a or t.shyC2 ~= b or t.shyC3 ~= c or t.shyC4 ~= d
			or t.shyC5 ~= e or t.shyC6 ~= f or t.shyC7 ~= g or t.shyC8 ~= h then
			t.shyC1, t.shyC2, t.shyC3, t.shyC4, t.shyC5, t.shyC6, t.shyC7, t.shyC8 = a, b, c, d, e, f, g, h
			t.shyAtlas, t.shyFile, t.shyTurn = nil, file, nil
			UI.Mipped(t, file)
			t:SetTexCoord(a, b, c, d, e, f, g, h)
		end
	end
	local turn = glyph:GetRotation()
	if type(turn) == "number" and t.shyTurn ~= turn then
		t.shyTurn = turn
		t:SetRotation(turn)
	end
	return t
end

-- UI.KeyLifted(make, glyphs, shown): updates the shadows under a button's glyphs. shown false: hides them.
local function Lifted(make, glyphs, shown)
	if not glyphs then return end
	local a = Lift(make)
	for _, glyph in ipairs(glyphs) do
		if a > 0 or glyph.shyShade then
			local t = GlyphShade(glyph)
			if t.shyLift ~= a then
				t.shyLift = a
				t:SetVertexColor(0, 0, 0, a)
			end
			local on = (a > 0 and glyph:IsShown() and shown ~= false) and true or false
			if t.shyOn ~= on then
				t.shyOn = on
				t:SetShown(on)
			end
		end
	end
end
UI.KeyLifted = Lifted

-- The alpha of a make's gloss.
function UI.KeyGloss(make)
	return type(make.gloss) == "number" and make.gloss or 0.18
end

-- The color of a make's edge, as a color table or function for Theme.Tint.
-- hot: whether the button is lit. rim: the normal color for a "metal" edge (the theme's metal). art: the make's art, if
-- any, which can replace rim and hot.
function UI.KeyRim(make, hot, rim, art)
	local kind, goes = make.rim, make.hot
	if art then
		if art.rim ~= nil then kind = art.rim end
		if art.hot ~= nil then goes = art.hot end
	end
	if hot and goes then return C.hot end
	if kind == "white" then return KEY.WHITE end
	if kind == "dark" then return KEY.DARK end
	if kind and kind ~= "metal" then return kind end
	return ToneBorder(rim or Theme.skin.metal)
end

-- A make's `hover` (described at the top).
function UI.KeyHover(make)
	return make.hover or KEY.HOVER
end
end

-- Shows a make's extras (texture, sheen, glow, brackets, rivets, art) for a state. plate false: hides them, for a button
-- without a background. lit: hovered or on. over: hovered. easing: during a fade, when only the alphas change.
local function Marks(f, make, plate, lit, down, primary, now, over, easing, off)
	f.shyPlate = plate
	local hover = UI.KeyHover(make)
	local s = f.shyButton
	local hb = s and s.blendHov or ((plate and over and not down and not (s and s.on)) and 1 or 0)
	local pb = s and s.blendPress or ((plate and down and not make.own) and 1 or 0)
	local liftA = (hover.lift or 0) * hb * (1 - pb)
	if primary and liftA > 0 then liftA = min(0.22, liftA * 1.35) end
	if liftA > 0 and not f.lift and f.shySlices then KEY.Lift(f, make) end
	if f.lift then
		if liftA > 0 then HoverVertex(f.lift, hover.color or KEY.WHITE) end
		f.lift:SetShown(plate and not make.own and liftA > 0.004)
		f.lift:SetAlpha(liftA)
	end
	if f.face then
		f.face:SetShown(plate and f.shyKeyMake == make and (make.grain or make.brushed or make.frost) ~= nil)
		if make.grain then f.face:SetVertexColor(1, 1, 1, make.grain * (primary and 0.5 or 1))
		elseif make.frost then f.face:SetVertexColor(1, 1, 1, make.frost)
		else f.face:SetVertexColor(1, 1, 1, 1) end
	end
	if f.sheen then
		local sheenRest, sheenPeak = KEY.SHEEN, hover.sheen or KEY.SHEEN
		local sheenA = sheenRest + (sheenPeak - sheenRest) * hb * (1 - pb)
		f.sheen:SetShown(plate and make.brushed == true)
		f.sheen:SetAlpha(sheenA)
	end
	if f.footBand then f.footBand:SetShown(plate and make.foot ~= nil) end
	if (down or pb > 0.004) and not f.inset and f.shySlices then KEY.Inset(f) end
	if f.inset then
		f.inset:SetShown(plate and not make.own and (down or pb > 0.004))
		f.inset:SetAlpha(down and pb or 0)
	end
	if f.halo then
		f.halo:SetShown(make.halo == true)
		local full = primary and make.prime == "halo"
		local haloA = 0
		if plate and make.halo then
			if full then
				haloA = 1
			else
				local idle = (lit and not down and 0.35) or (primary and 0.35) or (down and 0.3) or make.haloRest or 0
				local peak = hover.halo or 0.6
				haloA = idle + (peak - idle) * hb * (1 - pb) + (0.3 - idle) * pb
			end
		end
		f.halo:SetAlpha(haloA)
	end
	if f.artForm then UI.KeyArtMark(f, plate, hb, pb, lit and s ~= nil and s.on or false, primary, off, easing) end
	if easing then
		if make.mark then make.mark(f, plate and lit, plate and down, primary) end
		return
	end
	if f.shyBrackets then
		local hot = lit or primary
		for _, t in ipairs(f.shyBrackets) do
			t:SetShown(plate and make.trim == "bracket" and (hot or make.bracketRest ~= nil))
			if hot then Theme.Tint(t, C.hot, 1) else Theme.Tint(t, Theme.skin.metal, make.bracketRest or 0) end
		end
	end
	Studs(f)
	if make.mark then make.mark(f, plate and lit, plate and down, primary) end
end

-- `now` does nothing.
function UI.KeyMarks(f, lit, down, primary, rim, now)
	local make = KeyDress(f)
	Theme.Tint(f.edge, UI.KeyRim(make, lit or primary, rim, f.shyArt))
	f.gloss:SetShown(make.gloss and not make.own and true or false)
	f.gloss:SetAlpha(UI.KeyGloss(make))
	f.fill:SetShown(not make.own)
	f.edge:SetShown(not make.own)
	Marks(f, make, true, lit, down, primary, now, lit)
end

-- Cached versions of KeyFace, UI.KeySeen and UI.KeyFloor, which make a new function at each call. The theme keeps every
-- color function it's given, so a button must reuse them.
--   UI.KeyFaceOf(s, make, fill, primary, down)   UI.KeySeenOf(s, f, face, wash)   UI.KeyFloorOf(s, ink, seen, lc, polar)
-- s: a table you keep for the button. With a wash the color depends on where the button is, so those are kept in `s`. All
-- others are shared.
KEY.seenZero = setmetatable({}, { __mode = "k" })
KEY.floorGlobal = setmetatable({}, { __mode = "k" })
function KEY.SeenOf(s, b, face, wash)
	if not wash or wash <= 0 then
		local fn = KEY.seenZero[face]
		if not fn then
			fn = UI.KeySeen(nil, face, 0)
			KEY.seenZero[face] = fn
		end
		return fn
	end
	wash = floor(wash * 100 + 0.5) / 100   -- a fade can be cut off at any value, and a function is kept for each
	local by = s.seenBy
	if not by then
		by = setmetatable({}, { __mode = "k" })
		s.seenBy = by
	end
	local at = by[face]
	if not at then
		at = {}
		by[face] = at
	end
	local fn = at[wash]
	if not fn then
		fn = UI.KeySeen(b, face, wash)
		at[wash] = fn
	end
	return fn
end
function KEY.FloorOf(s, ink, seen, lc, polar)
	local at = KEY.floorGlobal[seen]
	if not at then
		at = setmetatable({}, { __mode = "k" })
		KEY.floorGlobal[seen] = at
	end
	local of = at[ink]
	if not of then
		of = {}
		at[ink] = of
	end
	local key = (polar == "light" and 1 or polar == "dark" and -1 or 0) * 1000 + (lc or 0)
	local fn = of[key]
	if not fn then
		fn = UI.KeyFloor(ink, seen, lc, polar)
		of[key] = fn
	end
	return fn
end
function UI.KeyFaceOf(s, make, c, primary, down) return KeyFacePress(s, make, c, primary, down and 1 or 0) end
UI.KeySeenOf = KEY.SeenOf
UI.KeyFloorOf = KEY.FloorOf

-- Fades a disabled button, unless the make has a text color for that (inks.off).
function KEY.Fade(b, make)
	local alpha = (not b.dimmed or (make.inks and make.inks.off)) and 1 or KEY.FADED
	if b:GetAlpha() ~= alpha then b:SetAlpha(alpha) end
end

-- Paints a button for its current state (b.shyButton, set up by UI.KeyPress).
-- now: skips the fades. easing: called for each frame of a fade, when only the face and alphas change.
function P.KeyLook(b, now, easing)
	-- A button nobody has seen yet isn't painted until it shows, or until KEY.AHEAD gets to it.
	if not b.shyKeyMake and not KEY.ahead and Shy.WhenSeen(b, b, KEY.Repaint) then
		KEY.Due(b)
		return
	end
	if now then KEY.painted[b] = KEY.round end
	local s = b.shyButton
	if KEY.ahead then s.unseen = true end   -- paints it again when it shows
	local make = KeyDress(b)
	local live = b:IsEnabled() and not b.dimmed
	if b.shyFades then KEY.Fade(b, make) end
	local over = live and (s.over or s.rim == C.hot)
	-- s.held: its menu is open.
	local lit, down = over or s.on, live and (s.down or s.held)
	local primary, tone = s.fill == C.fill, s.tone
	-- A bare button has a background only while hovered, on or pressed.
	local plate = not s.bare or lit or down or false
	-- shyUnplated: the button's owner draws a background itself.
	if b.shyUnplated then plate = false end
	local hovTarget = (plate and not make.own and over and not down and not s.on) and 1 or 0
	local pressTarget = (plate and down and not make.own) and 1 or 0
	EaseBlend(s, "hov", hovTarget, now)
	EaseBlend(s, "press", pressTarget, now)
	local hb, pb = s.blendHov or 0, s.blendPress or 0
	if tone then
		local rest, hot, held = Shade(tone, s.on and KEY.TONE.hot or KEY.TONE.rest), Shade(tone, KEY.TONE.hot), Shade(tone, KEY.TONE.held)
		local r0, g0, b0 = Color(rest)
		local r1, g1, b1 = Color(hot)
		local r2, g2, b2 = Color(held)
		local up = hb * (1 - pb)
		local r, g, bl = r0 + (r1 - r0) * up, g0 + (g1 - g0) * up, b0 + (b1 - b0) * up
		b.fill:SetVertexColor(r + (r2 - r) * pb, g + (g2 - g) * pb, bl + (b2 - bl) * pb, 1)
		if not easing then Theme.Tint(b.edge, lit and Pale(tone, KEY.TONE.edge) or tone) end
	else
		local face = KeyFacePress(s, make, s.fill, primary, pb)
		if not easing or s.pressed ~= face then
			s.pressed = face
			Theme.Tint(b.fill, face)
		end
		if not easing then
			local rim = (s.rim == C.border or s.rim == C.hot) and Theme.skin.metal or s.rim
			Theme.Tint(b.edge, UI.KeyRim(make, lit or primary, rim, b.shyArt))
		end
	end
	b.gloss:SetAlpha(UI.KeyGloss(make) / (1 + 2 * pb))
	local ours = plate and not make.own
	b.fill:SetShown(ours)
	b.gloss:SetShown(ours and make.gloss and true or false)
	b.edge:SetShown(ours)
	Marks(b, make, plate, lit and not tone, down, primary and not tone, now, over and not tone, easing, not live)
	local prime = primary and not tone and make.prime
	local hover = UI.KeyHover(make)
	-- The alpha of the accent color over the face: normally, hovered and pressed.
	local washIdle, washHov, washPress = 0, 0, 0
	if not (tone or make.own) then
		if not primary then washIdle = s.on and 0.14 or 0
		elseif prime == "light" then washIdle = 0.4
		elseif prime == "halo" then washIdle = 0
		else washIdle = s.on and 0.1 or 0 end
		-- "light" and "halo" need a clearly stronger hover, or you can't see it with a gradient accent.
		if primary and prime == "light" then washHov = 0.52
		elseif primary and prime == "halo" then washHov = 0.12
		else washHov = max(washIdle, 0.08) end
		washPress = 0.08
	end
	local washTo = washIdle + (washHov - washIdle) * hb * (1 - pb) + (washPress - washIdle) * pb
	if washTo > 0.004 and not tone and not make.own then WashVertex(s.wash) end
	s.wash:SetAlpha(washTo)
	local rest = plate and not down and not tone and make.rest or 0
	local top = prime == "halo" and 0 or 0.9
	-- The alpha of the light along the top, the same way. Complete button art (make.own) already includes it.
	local lightIdle, lightHov, lightPress = 0, 0, 0
	if not make.own then
		if primary and not tone then
			if prime == "halo" then lightHov, lightPress = 0.38, 0.45 else lightIdle, lightHov, lightPress = top, top, 0.45 end
		else
			lightIdle = (s.on and not tone) and 0.3 or rest
			lightHov, lightPress = max(rest, hover.light or 0.4), rest
		end
	end
	local lightTo = lightIdle + (lightHov - lightIdle) * hb * (1 - pb) + (lightPress - lightIdle) * pb
	if b.shyArt then lightTo = 0 end
	if lightTo > 0.004 and b.light.shyTintBeforeFade then b.light.shyTintBeforeFade(b.light) end
	b.light:SetAlpha(lightTo)
	-- Text colors are only set when a fade starts and when it ends.
	if easing then
		if b.OnLook then b:OnLook(s) end
		return
	end
	-- Text and glyph colors, adjusted to read on the face.
	local face = tone and Shade(tone, (down and KEY.TONE.held) or (lit and KEY.TONE.hot) or KEY.TONE.rest) or KeyFacePress(s, make, s.fill, primary, down and 1 or 0)
	local seen = KEY.SeenOf(s, b, face, washTo + (over and not down and (hover.lift or 0) or 0))
	-- Light or dark text is chosen for the normal state, and the others keep it.
	local still = tone and Shade(tone, KEY.TONE.rest) or KeyFacePress(s, make, s.fill, primary, 0)
	local polar = UI.KeyPolar(KEY.SeenOf(s, b, still, prime == "light" and 0.4 or 0))
	local dyed = prime and prime ~= "fill" and KEY.FloorOf(s, C.head, face, Theme.LC_LABEL, polar) or nil
	local ink = (primary and (dyed or C.onFill)) or tone or s.mark or (lit and C.head) or nil
	-- The make's text color (make.inks), if the button has no color set by its owner.
	local said = make.inks and plate and not (tone or s.mark) and ((not live and make.inks.off) or (over and make.inks.lit) or make.inks.rest) or nil
	if s.words and Ours(s.words, s.ink) then
		s.ink = said or (plate and KEY.FloorOf(s, ink or C.text, seen, Theme.LC_LABEL, polar)) or (ink or C.text)
		Theme.Ink(s.words, s.ink)
	end
	-- The text gets at least a shadow, whatever the text effect setting, in makes that shade what's on their buttons.
	if s.words and s.lettered ~= b.shyKeyLook then
		s.lettered = b.shyKeyLook
		Theme.Letter(s.words, KEY.LETTER[UI.KeyLift(make) > 0])
	end
	-- Next to text in the make's color, glyphs take the same one, except that s.rest, if set, wins in the normal state.
	local beside = said and s.words and ((over or not live or not s.rest) and said or s.rest) or nil
	for _, glyph in ipairs(s.glyphs) do
		local mark = ink or s.rest or C.dim
		Theme.Tint(glyph, beside or (plate and KEY.FloorOf(s, mark, seen, KEY.GLYPH_LC, polar)) or mark)
	end
	UI.KeyLifted(make, s.glyphs, plate or not s.bare)
	Sink(s, down)
	if b.OnLook then b:OnLook(s) end
end

-- Repaints a button unless that was done since the last theme change.
function KEY.Repaint(f)
	if KEY.painted[f] == KEY.round then return end
	local repaint = keyed[f]
	if repaint then repaint(f) else P.KeyLook(f, true) end
end

-- Paints hidden buttons ahead of time, a few per frame, so a window opens faster. It starts KEY.AHEAD.WAIT seconds after
-- login and pauses in combat.
do
	local A = KEY.AHEAD
	function KEY.Due(b)
		if A.due[b] then return end
		A.due[b] = true
		A.last = A.last + 1
		A.list[A.last] = b
		if A.begun then A.driver:Wake() end
	end
	local function Dress(b)
		KEY.ahead = true
		local ok, err = pcall(P.KeyLook, b, true)
		KEY.ahead = false
		if not ok then geterrorhandler()(err) end
	end
	local frame = CreateFrame("Frame")
	A.driver = Shy.Driver(frame, "ui: buttons dressed ahead", function()
		if not A.begun or InCombatLockdown() then return false end
		local list, from, done = A.list, debugprofilestop(), 0
		while A.first <= A.last do
			local b = list[A.first]
			list[A.first] = nil
			A.first = A.first + 1
			if A.due[b] then
				A.due[b] = nil
				if not b.shyKeyMake then
					Dress(b)
					done = done + 1
				end
				if done >= A.MOST or debugprofilestop() - from >= A.SHARE then break end
			end
		end
		if A.first <= A.last then return true end
		A.first, A.last = 1, 0
		return false
	end)
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:SetScript("OnEvent", function() if A.begun then A.driver:Wake() end end)
	Shy:On("SHY_LOGIN", function()
		C_Timer.After(A.WAIT, function()
			A.begun = true
			A.driver:Wake()
		end)
	end)
end

-- For the UI files loaded after this one.
P.EaseBlend, P.Fade, P.Held, P.KEY, P.KeySliced, P.WashVertex = EaseBlend, Fade, Held, KEY, KeySliced, WashVertex
P.keyed = keyed
