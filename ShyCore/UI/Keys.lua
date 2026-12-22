-- Shy.UI's keys: the family's button faces in every look (the plates, rims, gloss, rings and marks a key
-- wears), and how they light, press and fade.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, abs, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.abs, math.floor, math.max, math.min
local BRACKETS, Blend, Color, KINDS, Kin, LOOK = P.BRACKETS, P.Blend, P.Color, P.KINDS, P.Kin, P.LOOK
local ToneBorder, ToneFill, boxes, fitted, glyphs = P.ToneBorder, P.ToneFill, P.boxes, P.fitted, P.glyphs
local studded = P.studded

-- Buttons
--
-- The keyed piece: a face in the piece's slightly rounded shape and a thin edge over it, all grey art tinted
-- from the theme, so the accent runs through it and a change of look or color repaints it. Every look has its
-- own make of it (UI.KEY_MAKES, "The makes" below): its edge, its finish and what it wears on top, each state
-- shown its own way; the sizes, where the words stand and the states themselves are the same in every look (no
-- look moves a thing), and a change of look dresses every button again at once.
--   UI.Keyed(frame)                    -- the piece on any frame: .fill, .gloss, .edge, .light (unlit)
--   UI.KeyMarks(frame, lit, down, primary, rim, now)   -- its edge and the look's marks for a state (a key of
--                                      -- Talk's paints the rest itself); rim: the edge's color at rest (metal)
--   UI.KEY_MAKES[look] = make, UI.KeyMake(look)   -- a look's make (a look naming none wears the forged one)
--   UI.KeyPress(button, opts)          -- the make and every state on a button of your own (see there)
--   UI.ButtonFace(button, text, fill)  -- the same with words in the middle (a secure button: Finish, Reload)
--   UI.Button(parent, text, width, onClick)
--     b:SetPrimary(on)   b:SetUsable(on, why)   b:SetLabel(text)   b:SetOn(on)   b:SetTone(color)
--   UI.GlyphButton(parent, glyph, size, onClick, opts), UI.Close: a glyph in the make
--   UI.MenuButton with plate = true, UI.Dropdown: the make with words and a caret
-- UI.Press is the quiet one beside these: no plate until hovered (toolbar glyphs, rows).
-- Malleable: any size (the corners shrink to fit a small piece), plated or bare, words, a glyph or both, a
-- meaning tone, on, primary. At rest a face toned by the look in the look's edge. Under the mouse the edge
-- goes hot (or the look lights it its own way), a wash of the accent comes over the face, light rises along
-- its top and the words brighten; held, the face darkens, is pushed below its edge and the words sink a unit.
-- The primary (fill C.fill) is the accent's deep shade in the hot edge with light along its top. UI.SetFill
-- and UI.SetBorder on a button pick its fill and its edge as on any control, and it keeps its make: C.hot
-- lights it as under the mouse, whoever's hover asks.
UI.KEY_FACE, UI.KEY_EDGE, UI.KEY_SLICE = Shy.MEDIA .. "TalkFace", Shy.MEDIA .. "TalkButton", 6
UI.LIGHT = Shy.MEDIA .. "HoverLight"   -- light along a lit piece's top, added
-- A press (the face pushed below its edge), the eclipse's light round a button, a forged button's bracket.
UI.KEY_INSET, UI.KEY_HALO, UI.KEY_BRACKET = Shy.MEDIA .. "KeyInset", Shy.MEDIA .. "KeyHalo", Shy.MEDIA .. "KeyBracket"
-- A box's edge (a checkbox): the buttons' own shape, lit on every side. A button's foot is dark, the shadow under a
-- raised face; round an empty well on a dark page that is a side missing.
UI.KEY_WELL = Shy.MEDIA .. "KeyWell"

-- The makes, by look. A make's fields, all but `edge` left out when not worn:
--   edge = { file, slice }     the edge's nine slice, a texel a unit
--   rim                        its color at rest: "metal" (the control's edge, toned by the look), "white", "dark"
--   hot                        it goes hot while lit, and on the primary
--   gloss                      a gloss on the face's upper half (true: the family's; a number: that strong)
--   rest                       light along its top at rest (Glass: the light in its top edge)
--   lean = { r, g, b, k }      the face leans this far to that color (Glass a cool pane, Frosted frost, Riveted steel);
--                              or a function giving r, g, b, k (UI.KeyLean: a color kin to your accent)
--   clear                      the face this opaque, the scene behind it showing through (Glass)
--   grain / brushed / frost    a texture over the face: the hide's grain at `grain` (or, with `face`, the file
--                              face() names, at `grain`); brushed steel and its sheen; frost at `frost`
--   foot                       a darker band along its foot, this dark (a steel plate's)
--   halo                       the light getting round it while lit (softer on the primary); haloRest: a little of
--                              it at rest too (a dark slab on a dark window still reads as a button)
--   trim                       "bracket": brackets at its corners, in the hot color while lit (dim in the steel at
--                              rest, at `bracketRest`, when given); "rivet": a small rivet in each corner of a piece
--                              big enough for them
--   hover = { color, lift, light, sheen, halo }   its own hover (UI.KeyHover; eased in and out): a wash of color over
--                              the face at lift, the light along its top to light, the sheen and the halo to theirs
--   lift                       how dark the shadow under a glyph on it is (UI.KeyLift; 0.6 when none given)
--   prime, dye                 how the primary wears your color: the accent's fill (none given), "dye" the face
--                              steeped in it (`dye` of it), "light" the face as at rest with your color as light in it,
--                              "halo" the face as at rest in the light round it at full; its words then read on it
--   build(frame), mark(frame, lit, down, primary)   a look's own pieces: build makes them once on a piece the
--                              first time it wears the make and returns them (a list; put away whenever the piece
--                              wears another make); mark shows them for its state (lit, held: false on a bare piece
--                              at rest). A press (the face below its edge) and the words sinking come with every make
--   own                        its own pieces are its face and edge (the game's own button art): ours are put away,
--                              the press with them (its mark shows its own)
--   again(frame)               its own pieces painted again at rest, when the piece changed under a still pointer (a
--                              maximize turned to restore)
--   art                        the look's own button, drawn for it (UI.KEY_ART; a table, or a function of the piece
--                              giving one: a dressing's, a garden's). Its files are Key<name><Part>, each state its
--                              own drawing: Edge the rim and Face the face under it, Form the light on the face, Over
--                              under the mouse, Held pressed, On chosen, Prime the one to press, Off out of use.
--     name                     the files' name
--     rim, hot                 the rim's color and whether it goes hot, when not the make's ("white": as drawn)
--     over = { color, lift, a, rest, blend }   Over's color (yours when none; `lift` toward white), how strong under
--                              the mouse (1) and at rest (0); added unless `blend`
--     on, prime = { color, lift }   On's and Prime's color when not yours, lifted
--     key = { color, lift, rest, lit, add }    Key: your color's part of the rim (the same fields; laid over
--                              unless `add`), at `rest` and `lit`
--     run = { period, thick, sides, color, lift, rest, lit }   RunT, R, B, L: what repeats along the sides named
--                              ("TRBL", "TB"), `period` units long and `thick` deep, a whole number of them between
--                              the corners; colored as a key (white when none: as drawn)
--     halo                     Halo: the make's light round it in its own art
--                              (With it the make names no gloss and no light along its top: Form and Over are those.)
-- A make's lean in a color kin to your accent (Theme.Kin): `color` as its presets (`beside`) wear it, `k` how far.
function UI.KeyLean(color, k, beside)
	local kin = Theme.Kin(color, beside)
	return function()
		local r, g, b = kin()
		return r, g, b, k
	end
end
-- A built-in look's make is its UI.LOOK_BUILT entry's `key`; a look of its own file sets UI.KEY_MAKES[look].
-- UI.KEY_MAKES[look] reads either.
UI.KEY_MAKES = setmetatable({}, { __index = function(_, look)
	local meta = look and UI.LookMeta(look)
	return meta and meta.key or nil
end })
local BUILT = UI.LOOK_BUILT
-- Forged: struck steel, a bevel round a face a little rounded. The bevel goes hot and its top catches fire.
BUILT.forged.key = { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, rim = "metal", hot = true,
	art = { name = "Forged", over = { color = C.hot } },
	hover = { color = { 1, 1, 1 }, lift = 0.05, light = 0 } }
-- Glass: a polished hairline round a clear pane. The pane brightens and its top edge flares.
BUILT.steel.key = { edge = { LOOK.EDGE, LOOK.EDGE_SLICE }, rim = "metal", hot = true,
	lean = UI.KeyLean({ 0.62, 0.70, 0.86 }, 0.22, { "emerald", "spellglass" }), clear = 0.55, prime = "light", lift = 0.9,
	art = { name = "Glass", over = { color = Theme.Kin({ 0.85, 0.92, 1 }, { "emerald", "spellglass" }) } },
	hover = { color = Theme.Kin({ 0.85, 0.92, 1 }, { "emerald", "spellglass" }), lift = 0.1, light = 0 } }
-- Frosted: a pane of cool frosted glass in a white hairline, frost grown in from its corners. The frost thickens.
BUILT.clear.key = { edge = { LOOK.PANE, LOOK.EDGE_SLICE }, rim = "white", hot = true, frost = 0.12,
	lean = UI.KeyLean({ 0.30, 0.34, 0.40 }, 0.2, { "arctic", "aurora" }), prime = "dye", dye = 0.45, lift = 0.9,
	art = { name = "Frosted", over = { color = { 1, 1, 1 }, a = 0.85 } },
	hover = { color = { 1, 1, 1 }, lift = 0.1, light = 0 } }
-- Eclipse: the light in your color comes up round the slab and over its lip; the slab itself stays dark.
BUILT.eclipse.key = { edge = { LOOK.PANE, LOOK.EDGE_SLICE }, rim = "dark", halo = true, haloRest = 0.32, prime = "halo",
	art = { name = "Eclipse", rim = "white", halo = true, over = { lift = 0.3, a = 0.9 } },
	hover = { lift = 0, light = 0, halo = 0.75 } }
-- Riveted: a brushed plate, darker to its foot. The sheen comes up across it.
BUILT.riveted.key = { edge = { LOOK.METAL_EDGE, LOOK.METAL_EDGE_SLICE }, rim = "white", hot = true, brushed = true, trim = "rivet",
	lean = UI.KeyLean({ 0.42, 0.44, 0.48 }, 0.32, { "ironclad", "gunmetal", "dwarven", "forgefire" }), prime = "dye", dye = 0.45,
	art = { name = "Riveted", over = { color = { 1, 1, 1 }, a = 0.9 } },
	hover = { color = { 1, 1, 1 }, lift = 0.04, light = 0, sheen = 0.8 } }
function UI.KeyMake(look)
	return UI.KEY_MAKES[look] or UI.KEY_MAKES[Theme.LOOK_DEFAULT]
end

-- UI.AtlasCut(t, name, u0, u1, v0, v1): a slice of an atlas, as the game's NineSlice crops one: its file, and the
-- part of it from u0 to u1 across and v0 to v1 down (0 to 1 of the atlas's own picture); u1 before u0 mirrors it.
-- False: no such atlas.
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

-- The marks' measures (units): the eclipse's light reaches HALO past the piece (its art's slice HALO_SLICE); a
-- bracket is BRACKET a side; a face's texture stands FACE_IN in, its corners hidden under the edge; a rivet ROW
-- across, its middle SEW in from both its edges, none on a piece under WIDE x TALL.
-- DARK and WHITE: an edge worn black or white; SHEEN the brushed sheen at rest; GLYPH_LC the contrast a glyph on a
-- button keeps with its face (between a mark's and a label's); HOVER a make's hover when it names none; TONE a
-- button in a meaning color: how deep its face is at rest, under the mouse and held, and how pale its lit edge.
local KEY = { HALO = 6, HALO_SLICE = 12, BRACKET = 4, FACE_IN = 1.5, FADED = 0.4,   -- FADED: a button out of use
	DARK = { 0, 0, 0 }, WHITE = { 1, 1, 1 }, SHEEN = 0.35, GLYPH_LC = 45,
	-- (Theme.Letter's two asks for a button's words: read at once, never kept.)
	LETTER = { [true] = { least = "shadow" }, [false] = { least = false } },
	HOVER = { color = { 1, 1, 1 }, lift = 0.06, light = 0.4, halo = 0.6 },
	TONE = { rest = 0.24, hot = 0.42, held = 0.14, edge = 0.7 },
	RIVET = { row = 6, sew = 4.5, wide = 40, tall = 20 }, FOOT = 7,
	-- round: the theme's changes so far; painted: frame -> the round it was last painted whole in.
	-- AHEAD: buttons made out of sight, dressed at rest. WAIT seconds after logging in (past what others begin at
	-- five: a frame never pays for both); SHARE ms and MOST buttons a frame.
	round = 0, painted = setmetatable({}, { __mode = "k" }),
	AHEAD = { WAIT = 6, SHARE = 1, MOST = 2, list = {}, first = 1, last = 0, due = setmetatable({}, { __mode = "k" }) } }

local KeyFit   -- what goes by a piece's size: its corners, its rivets (below)

-- The corners fit the piece: a piece under twice their size (a narrow segment, a small stepper) takes
-- corners of half its own, so they never overlap; at any size it stays the one make. Each slice keeps its own
-- margin (its art's: the looks' edges differ).
local function Corners(f)
	local w, h = f:GetSize()
	if issecretvalue(w) or issecretvalue(h) or not (w and h) or w <= 0 or h <= 0 then return end
	local cap = floor(min(w, h) / 2)
	if cap == f.shyCorners then return end
	f.shyCorners = cap
	for _, t in ipairs(f.shySlices) do
		-- (One in a look's own art is laid with it: KEY.ArtFit. shyM: what it was given here, forgotten by
		-- whatever else gives it margins.)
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
	-- (Its edge is a line a pixel thin: snapped to the grid where the box stands between two pixels, a checkbox in a
	-- row of an odd height, its bottom line vanished. Drawn where it truly lies, as UI.Skin's edges are.)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	if not f.shySlices then
		f.shySlices = {}
		f:HookScript("OnSizeChanged", function(self) KeyFit(self) end)
	end
	f.shySlices[#f.shySlices + 1] = t
	-- Its corners as the piece's fit: this one alone where they are known, else every slice once it has a size.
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

-- Whether the look in use lays a gloss on a face (Forged and Glass do; Frosted and Eclipse are matte), as
-- on its title strips (UI.LookStrip).
function UI.LookGloss()
	return (select(5, UI.LookStrip(Theme.Look(), 0, 0, 0, 1))) == true
end

local function LightBeforeFade(t)
	local r, g, b = Color(Theme.light)
	t:SetVertexColor(r, g, b, 1)
end

-- edge: its edge's art when not the buttons' (UI.KEY_WELL, a box).
function UI.Keyed(f, edge)
	f.fill = KeySliced(f, UI.KEY_FACE, "BACKGROUND", 0)
	Theme.Tint(f.fill, C.bg, 0.94)
	-- The gloss from just under the top edge to the middle, at any height (over a make's face texture).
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

-- A keyed plate that is no control of its own (a reagent's card, what a recipe needs, the row picked in a list):
-- the family's make as each look draws it (UI.KeyPress), its face the panel's well, the mouse left to what is on it
-- or under it. A meaning color tones the whole of it, as a button's (UI.KeyPress's SetTone); lit is the make's own
-- lit state (the accent: what is picked). It must be a Button (the make follows a button's states).
--   UI.KeyPlate(button)   button:SetTone(color | nil, lit)   (Theme.Accent: lit in your color, untoned)
function UI.KeyPlate(f)
	f.shyKeyPlate = true   -- (a surface, not a button: a look may dress the two apart)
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

-- A look's piece on a keyed piece, made the first time a make wears it.
local function Mark(f, key, layer, sub)
	local t = f[key]
	if not t then
		t = f:CreateTexture(nil, layer, nil, sub)
		f[key] = t
	end
	return t
end

-- The rivets go on whole pixels, as a housing's do (UI.LookFit): each the atlas cell drawn for its size on
-- screen, its middle a whole number of half pixels in from the corner it stands by. (A holder whose plate is
-- another region, a game button's under Kit:Key, names it: shyPlateOf.)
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
		local a = floor(2 * R.sew * per + 0.5)                     -- the middle, in half pixels in from each edge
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
-- For a make on a game button (Kit:Key): its measures, and its rivets laid on a holder (shyStuds, shyKeyMake,
-- shyPlate, shyPlateOf: the plate they stand on); studded ones laid again on a new scale.
UI.KEY_MEASURES = KEY

-- Rivets and a look's own art are laid again when the UI's scale or a HUD piece's changes (KEY.studded: the pieces
-- wearing them).
KEY.studded = setmetatable({}, { __mode = "k" })
do
	local function Restud()
		for f in pairs(KEY.studded) do
			Studs(f)
			KEY.ArtFit(f)
		end
	end
	-- A HUD piece given a new scale moves only what stands in it on the pixel grid: its own frames and regions
	-- are fitted again, walked down from it, and nothing else on the screen is touched. (Nothing is made: the
	-- game's lists are read as they come.)
	local Walk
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
		-- A frame the game keeps from addons (a nameplate's insides) can't be read: it and what is in it are skipped.
		if f:IsForbidden() then return end
		local h = Kin.housingOf[f]
		if h and studded[h] then UI.LookFit(h) end
		UI.GroupLay(f)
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
function UI.KeyLay(holder)
	if holder.shyStuds or holder.shyArt then KEY.studded[holder] = true end
	Studs(holder)
	KEY.ArtFit(holder)
end

-- A look's own button (a make's `art`): drawn DENSE texels a unit, a corner SLICE units, and laid crisp as a
-- housing's frame is (Kin.LayOne): a texel on a whole pixel, or a pixel on a texel of a smaller level. A halo
-- reaches REACH units past the plate. Its pieces stand on a holder: a button of ours, or a game button's set
-- (Kit:Key), which names its plate (shyPlateOf) and its frame (owner).
--   UI.KeyArt(make, piece) -> the art the make wears on it (no piece: as the theme has it), or nil
--   UI.KeyArtWear(holder, art, new)   -- its pieces made (new(key, kind) -> a texture: "form", "key", "run",
--                                     -- "over") and given their files; nil puts them away
--   UI.KeyArtSlice(holder, key, art, part, file, margin)   -- one of the holder's own slices (its edge, its press)
--                                     -- in the art's `part`, or back in `file` at `margin`
--   UI.KeyArtMark(holder, plate, hov, press, on, primary, off, easing)   -- shown for a state: how far under the
--                                     -- mouse and held (0 to 1), chosen, the primary, out of use. Every piece is made
--                                     -- when the art is first worn: a state only shows, hides and fades them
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
	-- (Each art's files named once: a look worn asks for every part of every key.)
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

	-- The scale a texel of it is drawn at where `region` stands: a whole number of pixels, or a level's share.
	local function Scale(region)
		local per = UI.Per(region)
		if not per then return 1 / ART.DENSE end
		local p = UI.Step(per) / ART.DENSE
		if p > 1 and p ~= floor(p) then p = UI.Step(per / ART.DENSE) end
		return p / per
	end
	ART.Scale = Scale

	-- A slice of it on the plate, `out` texels past it, its corners `texels` (never over half the piece: `room`).
	-- (A scaled region reads its offsets in its own units: a texel each.)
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
		-- (shyM: the corners' margin it was given, forgotten here: the art's are its own, and one told goes as told)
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

	-- The pieces only a state wears (chosen, the primary, out of use, under the mouse): made the first time it shows,
	-- laid where the rest stand. Most buttons are never chosen, the primary or out of use.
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
	-- One piece made after the rest were laid: laid where they are (none yet: KEY.ArtFit lays it with them).
	function UI.KeyArtLay(h, t)
		local w, tall, k = h.shyArtW, h.shyArtH, h.shyArtAt
		if w then Lay(t, h.shyPlateOf or h, k, ART.MARGIN, 0, w > 0 and tall > 0 and floor(min(w, tall) / k / 2) or nil) end
	end

	-- One piece of the art on h (made the first time it is worn), in the art's file for `part`.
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
		-- (A game button's plate is what the rest stands on: its face in the art is a piece of its own.)
		if h.shyPlateOf then Part(h, "artFace", "face", "Face") end
		Part(h, "artForm", "form", "Form")
		-- (a state's pieces made already: in this art now)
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

	-- What repeats along a side: a whole number of its periods between the corners, none on a side too short.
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

	-- Its pieces laid where the plate stands now: again at every new size and scale.
	function KEY.ArtFit(h)
		local art = h.shyArt
		if not art then return end
		-- (When it was last measured: a mark in the same frame needn't measure again. GetTime stands still through a frame.)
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
		-- A side that gained or lost room shows its run in the state last marked, not at the next hover.
		if moved and h.shyMarked then
			UI.KeyArtMark(h, h.shyMarkPlate, h.shyMarkHov, h.shyMarkPress, h.shyMarkOn, h.shyMarkPrime, h.shyMarkOff)
		end
	end
	-- A holder's own slices that wear the art's files (UI.KeyArtSlice), and the art's own.
	ART.OWN = { "fill", "lift", "wash", "shyWash", "edge", "hot", "inset" }
	ART.SLICES = { "artFace", "artForm", "artKey", "artOver", "artOn", "artPrime", "artOff" }

	-- (A game button's set wears the theme's color: only a piece of ours may carry its own.)
	local function Ink(t, spec, h)
		local r, g, b = Color(spec.color or UI.LookAccent(not h.shyPlateOf and h or nil))
		local k = spec.lift
		if k then r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k end
		t:SetVertexColor(r, g, b, 1)
	end

	function UI.KeyArtMark(h, plate, hov, press, on, primary, off, easing)
		-- (Kept so a new size can show the runs again in this state: KEY.ArtFit.)
		h.shyMarked = true
		h.shyMarkPlate, h.shyMarkHov, h.shyMarkPress = plate, hov, press
		h.shyMarkOn, h.shyMarkPrime, h.shyMarkOff = on, primary, off
		-- (Laid for the size it has now before a state shows, unless it was measured this frame. A size changed
		-- since then fires OnSizeChanged before the frame is drawn, and that fit marks it again.)
		if not easing and h.shyArtWhen ~= GetTime() then KEY.ArtFit(h) end
		local art = h.shyArt
		local show = plate and art ~= nil
		local live = show and not off
		local up = hov * (1 - press)
		local lit = (on or primary) and 1 or hov
		-- (a state's own piece, the first time it is worn: inked now, whatever is easing)
		if live and on and not h.artOn then Ink(ART.Later(h, "artOn"), art.on or ART.LIT, h) end
		if live and primary and not h.artPrime then Ink(ART.Later(h, "artPrime"), art.prime or ART.LIT, h) end
		if show and off and not h.artOff then ART.Later(h, "artOff") end
		local o = show and not off and not h.artOver and art.over or nil
		if o and (o.rest or 0) * (1 - 0.5 * press) + ((o.a or 1) - (o.rest or 0)) * up > 0.004 then Ink(ART.Later(h, "artOver"), o, h) end
		if h.artFace then h.artFace:SetShown(show) end
		-- Out of use: the light on its face gone, its own drawing over it.
		if h.artForm then
			h.artForm:SetShown(live)
			if live then h.artForm:SetAlpha(1 / (1 + 1.5 * press)) end
		end
		if h.artOff then h.artOff:SetShown(show and off or false) end
		-- Chosen, and the one to press: each its own drawing, dimmer held.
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
			-- (Its color before it rises: a state is laid before it eases.)
			if over and not easing then Ink(h.artOver, over, h) end
			h.artOver:SetShown(a > 0.004)
			h.artOver:SetAlpha(a)
		end
	end
end

-- Hover atlases (KEY_FACE and the like): vertex tint before alpha rises, without Theme.Tint's Lay (SetTexture
-- or SetGradient restore there can show the file untinted for a frame).
local function HoverVertex(t, color)
	local r, g, b = Color(color)
	t:SetVertexColor(r, g, b, 1)
end

local function WashVertex(wash)
	local r, g, b = Theme.AccentSolid()
	wash:SetVertexColor(r, g, b, 1)
end

-- One eased hover and press level per button (0 to 1): every hover layer reads these instead of snapping on
-- mouse down or up, so lift, wash, light and the pressed inset crossfade smoothly.
local blendAnims = setmetatable({}, { __mode = "k" })   -- s -> { hov = { from, to, t }, press = ... }
local fader, FadeStep
local FADE = UI.MOTION.fade   -- hover/press blend and texture fades (seconds)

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

-- A keyed piece dressed in its look's make: its edge's art, its face's texture and the marks the make wears,
-- made the first time they're worn and put away when another make doesn't wear them. Again only when the look
-- or one of its options changed. Returns the make.
KEY.ART_LAYER = { form = { "BACKGROUND", 4 }, prime = { "BACKGROUND", 5 }, on = { "BACKGROUND", 6 }, key = { "BORDER", 1 }, run = { "BORDER", 2 },
	off = { "BORDER", 3 }, over = { "ARTWORK", 3 } }
function KEY.ArtMake(_, kind, f)
	local at = KEY.ART_LAYER[kind]
	local t = f:CreateTexture(nil, at[1], nil, at[2])
	t:SetSnapToPixelGrid(true)
	t:SetTexelSnappingBias(0)
	return t
end
local function KeyDress(f)
	local look, stamp = f.shyKeyFixed or Theme.Look(), Theme.LookStamp()
	if f.shyKeyLook == look and f.shyKeyStamp == stamp then return f.shyKeyMake end
	local make = UI.KeyMake(look)
	f.shyKeyLook, f.shyKeyStamp, f.shyKeyMake = look, stamp, make
	-- The look's own art (its edge, the light on its face, its hover and its press), or an edge a texel a unit.
	local art = UI.KeyArt(make, f)
	f.edge.shyMargin = make.edge[2]
	UI.KeyArtSlice(f, "edge", art, "Edge", make.edge[1])
	UI.KeyArtWear(f, art, art and KEY.ArtMake)
	if art then KEY.studded[f] = true end   -- (laid again at a new scale)
	-- The face's texture: the make's own, the hide's grain, brushed steel, frost.
	local file = (make.face and make.face()) or (make.grain and LOOK.GRAIN) or (make.brushed and LOOK.BRUSHED) or (make.frost and UI.FROST) or nil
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
		t:SetAlpha(KEY.SHEEN)   -- (its strength in its alpha: the hover eases it up)
	end
	if f.sheen then f.sheen:SetShown(make.brushed == true) end
	-- A plate's darker foot (FOOT tall, dying away upward).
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
	-- The hover's lift and the press's inset are made as it is first hovered and held (KEY.Lift, KEY.Inset).
	UI.KeyArtSlice(f, "inset", art, "Held", UI.KEY_INSET)
	-- Its face in the art's own shape, and what washes over it in that shape.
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
	-- (Every slice on the pixel grid with the art, so its face ends where its rim does; as it lies without.)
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
	-- A make's own pieces: built once on a piece, and put away whenever it wears another make.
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

-- A slice of the face's own shape over a dressed piece, made the first time its state shows: as the dress
-- would have made it, in the art worn now or in `file`.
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
-- The hover's lift: a wash of the make's hover color over the face. A press: the face below its edge.
function KEY.Lift(f, make)
	local t = LateSlice(f, "lift", 0, UI.KEY_FACE, "Face")
	Theme.Tint(t, UI.KeyHover(make).color or KEY.WHITE, 1)
	t:SetAlpha(0)
	return t
end
function KEY.Inset(f) return LateSlice(f, "inset", 2, UI.KEY_INSET, "Held") end

-- A texture's alpha eased to `to` over FADE seconds (now, or unseen: at once). One driver for every fade,
-- running only while one moves. Keyed buttons also ease hover and press blends here, then dress again.
local fades = {}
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
UI.KeyFade = Fade   -- (for a make's own pieces: their hover eased as the family's is)

-- Every keyed piece paints its whole state again on a change of theme, as a hover does: its layers aren't
-- left to follow one by one. One out of sight paints as it comes into sight.
local keyed = setmetatable({}, { __mode = "k" })   -- frame -> function(frame) that repaints it
Shy:On("SHY_THEME", function()
	-- (one job a piece, the same its own paint waits on: shown, it paints once; in sight, in turns)
	KEY.round = KEY.round + 1
	local rank = Shy.Turns.RANK.piece
	for f in pairs(keyed) do Shy.Turns.Seen(f, KEY.Repaint, f, rank) end
end)

-- A piece sized to its words measures them again when the font on screen changes (a wider face would run past
-- it), a font hovered in a list as much as one picked.
--   UI.KeyWords(frame, measure, key)   -- measure(frame) when the font changes; one per key ("words" when none)
do
	local worded = setmetatable({}, { __mode = "k" })   -- frame -> { key -> function(frame) that measures it again }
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

-- A fill's tone, held down. (One for each color, kept, as ToneFill's, and weak both ways as it is.)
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

-- A button's tones, for a make on a frame of the game's (Kit:Key): each a color function for Theme.Tint.
UI.KeyTone = { fill = ToneFill, held = Held, edge = function(c) return ToneBorder(c or Theme.skin.metal) end }

-- A piece standing on a housing's edge (a tab rising off a unit frame's top): no frame of the look's own, but its
-- colors. The fill the housing's own in the look in use (UI.LookFill at the look's alpha; `solid`: at full
-- strength, for pieces that overlap one another), the rim the look's steel as its controls wear it (`c`: a color
-- of meaning instead, kept). Each a color function for Theme.Tint, or to call for r, g, b, a.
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

-- The words still in the ink this make gave them: anyone else's ink (a dim choice, a good one) is kept.
local function Ours(fs, c)
	if not c then return true end
	local r, g, b = fs:GetTextColor()
	local cr, cg, cb = Color(c)
	return abs(r - cr) < 0.006 and abs(g - cg) < 0.006 and abs(b - cb) < 0.006
end

-- A meaning color's own shades for a button in it (a merchant's gold): its face deep, its edge pale.
-- (Each made once for a color and a share: a button eased in a meaning color paints every frame.)
-- (Kept for the session: an ease reads them each frame without wearing them, so nothing else holds them. The keys
-- are the palette's meaning colors. A color table made anew for each ask would stay here.)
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

-- Its content held down a unit, or let up: each region by its first anchor.
local function Sink(s, down)
	local step = down and 1 or 0
	if step == s.step then return end
	for _, region in ipairs(s.sink) do
		local point, to, toPoint, x, y = region:GetPoint(1)
		if point then region:SetPoint(point, to, toPoint, x + step - s.step, y - step + s.step) end
	end
	s.step = step
end

-- A face's color in its make: the fill toned by the look, leaning as the make says (Glass to a cool pane, Frosted to
-- frost, Riveted to bright steel) and as clear as it says (Glass); the primary the accent's fill, or the make's own
-- way of wearing it (`prime`): "dye" the face steeped in it, "light" and "halo" the face as at rest (the color is
-- its light). Held, darker. A color function.
local function KeyFace(make, c, primary, down)
	local own = primary and make.prime
	local tone = ToneFill(own and C.bgHot or c)
	local lean, clear = make.lean, make.clear
	-- (Its alpha whole, or the pane's: a face is never as faint as the fill's own color.)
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

-- A look's material on a piece of the family's own shape that no housing and no key dresses (the column's plaques,
-- the hovers' cards, the nameplates): what the look's buttons are made of, so every surface on screen reads as the
-- look chosen. The piece keeps its shape, its size and its own edge art in every look; only what it is made of
-- changes: its face toned and leaning as the make's (UI.KEY_MAKES), the make's texture over it (its own face, the
-- hide's grain, brushed steel and its sheen, frost) kept inside the piece's edge, and the edge itself in the make's
-- rim at rest. Forged is the family's own make: the piece as its art is. A look of its own file whose buttons lay
-- their face in their own pieces names the face here (UI.LookKind's `surface = { file, alpha, color }`).
--   UI.LookMaterial(look) -> m   { look, tone = color function or nil (the piece's own fill), clear, face, faceAlpha, faceColor,
--                                  sheen, rim = { r, g, b }, halo (your color's light round it), shade (share of the
--                                  piece's shadow) }
--   UI.LookRim(look) -> r, g, b  the tint a piece's own steel edge takes at rest
--   UI.LookSurface(owner, layer, sub) -> s   the face on any piece (s.tone, s.face, s.sheen: textures on `sub` and the
--                                  sublevel over it); place it with s:SetPoint / s:SetAllPoints / s:ClearAllPoints, keep
--                                  it inside with s:AddMaskTexture
--   s:Dress(alpha, look)         worn for the look (the theme's when nil) at the piece's strength; dressed again on
--                                  SHY_THEME at the strength last given. s:SetShown(on) puts it away or back
do
	local RIM = { metal = { 1, 1, 1 }, white = { 1, 1, 1 }, dark = { 0.32, 0.32, 0.35 } }
	local NONE = {}
	local cache = {}   -- look -> its material (made again on SHY_THEME: a look's options change its face)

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
		-- (A key's shade: the look's `keyShade`, else its piece's.)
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

-- Every look has a ring: its own frame bent round a circle (its edge out and in, its face between, what it sets along
-- its edges), the one border every round piece of ours wears in it (a dial, the head, a portrait, a nameplate's lead).
-- Each layer is one file shown at any size, every smaller size of it in the file, each drawn for its own circle; its
-- art reaches RING_PAD of the circle past it all round. Ring<Name> holds what keeps its own colors, <file>Grey what the
-- look tints (under it: its metal, or a tint of its own, a leather's dye), <file>Key what is in your color,
-- <file>Light your color's light, added. A look of its own file gives its own through its `ring` (UI.LookRingFiles
-- makes the answer from its files); so does every built-in look (UI.LOOK_BUILT).
--   UI.LookRingArt(look, size, fine) -> { file, grey, key, light, span, glow, tint, keyTint } or nil
--                                     the look's ring round a circle `size` across (nil: the look worn); any layer
--                                     it doesn't have is nil. `fine`: its fine make, about half as wide, where it has
--                                     one (a unit frame's portrait: as thin as the frame beside it)
--   UI.LookRingFiles(prefix, spec) -> art   its files: true in spec for each layer it has (base: false when it has
--                                     only its others), fine (it has a fine make too, <prefix>Fine...), pad (its art
--                                     past the circle, a share of it: RING_PAD when none), glow, tint (a color or a
--                                     function: the grey's, the theme's metal when none), keyTint (the key's, when it
--                                     isn't your color itself: a color kin to it)
--   UI.LookRingTint(art) -> r, g, b   the color its grey wears
UI.RING_PAD = 0.125

function UI.LookRingFiles(prefix, spec, fine)
	local art = {
		file = spec.base ~= false and prefix or nil, grey = spec.grey and prefix .. "Grey" or nil,
		key = spec.key and prefix .. "Key" or nil, light = spec.light and prefix .. "Light" or nil,
		pad = spec.pad or UI.RING_PAD, glow = spec.glow, tint = spec.tint, keyTint = spec.keyTint,
	}
	-- (Its fine make: the same files, Fine after the look's name. `fine` true: this is it.)
	if spec.fine and not fine then art.fine = UI.LookRingFiles(prefix .. "Fine", spec, true) end
	return art
end

-- (A look's ring is asked of it once while its options stand, and each size of it made once: the same answer, the
-- same table. Don't change what it hands back.)
Kin.ringArt = setmetatable({}, { __mode = "k" })   -- the look's ring function -> its art, as it stands at ringStamp
function UI.LookRingArt(look, size, fine)
	look = look or Theme.Look()
	local ring = UI.LookSays("ring", look)
	if not ring then return nil end
	local stamp = Theme.LookStamp()
	if Kin.ringStamp ~= stamp then
		Kin.ringStamp = stamp
		for k in pairs(Kin.ringArt) do Kin.ringArt[k] = nil end
	end
	local art = Kin.ringArt[ring]
	if art == nil then
		art = ring() or false
		Kin.ringArt[ring] = art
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

-- A circle's border in the look worn: the look's ring (UI.LookRingArt) laid over the rim of a circle of ours (a dial:
-- the steel ring a sign, a level or an arrow stands in). It goes where its dial goes (shown and hidden with it) and is
-- dressed again on SHY_THEME. A dial in a meaning's color (a danger, a thing done) shows its own rim, which carries that
-- color: its owner says so (ring:Plain(false)) and the look's ring stands down for as long.
--   UI.LookRing(dial, size, owner, fine) -> ring   dial: the circle's own texture; size: the circle across (units);
--                                     owner: the frame its art is made on (the dial's own when none: one above it
--                                     where something else is drawn over the dial's rim); fine: the look's fine ring
--   ring:Plain(plain)                 false while the dial wears a meaning's color
--   ring:Worn()                       whether the look's ring is on it now (its owner puts the dial's rim to glass)
do
	local rings = setmetatable({}, { __mode = "k" })
	local Ring = {}
	Ring.__index = Ring
	local PARTS = { "grey", "base", "key", "light" }   -- (laid in this order, each over the one before)
	local FILES = { grey = "grey", base = "file", key = "key", light = "light" }

	function Ring:Dress()
		-- (One file shown at any size: the game draws it from the smaller size of it nearest the one shown.)
		local art = UI.LookRingArt(Theme.Look(), self.size, self.fine)
		local on = art ~= nil and self.plain and self.dial:IsShown()
		self.on = on and true or false
		-- (Worn as it was: nothing to tell its parts. Their colors follow the theme by themselves: Theme.Tint.)
		-- (The look's art for this size is one table while the look's options stand: the same one, worn as it was.)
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
		-- (The art's two tints are made once and kept on it: every ring of that art and size shares them.)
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

	-- Whether the look's ring is on the dial now: its owner may put the dial's own rim to glass under it, so one ring
	-- shows.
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
		local ring = setmetatable({ dial = dial, size = size, fine = fine == true, plain = true, parts = {} }, Ring)
		for i, name in ipairs(PARTS) do
			local t = owner:CreateTexture(nil, layer, nil, min(7, sub + i))
			t:SetPoint("CENTER", dial, "CENTER")
			if name == "light" then t:SetBlendMode("ADD") end
			t:SetSnapToPixelGrid(false)   -- (on the dial's own middle: UI.Concentric)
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

-- A state lit round a piece from behind it, as the game lights its own unit frames: your frame gold while you rest,
-- red while you attack (the palette's rest and fight). Its strength pulses as the game's does, from STATUS.low to
-- whole and back, STATUS.span seconds each way, evenly. The pulse is an animation on the region: no Lua while it
-- runs, nothing while it is out.
--   UI.StatusPulse(t, color, strength)          t lit in color ({ r, g, b }) at strength (STATUS.strength) and
--                                               pulsing; nil puts it out
--   UI.StatusHalo(f, color, steady)             round housing f, past its frame and never over it: the halo
--                                               (Media\Halo) laid its reach past the frame's outer edge
--                                               (UI.LookOut), under the housing's face, laid again with it
--   UI.StatusCircle(f, at, size, color, steady) on f too, round a circle `size` across on `at`'s middle (a round
--                                               portrait): Media\RingHalo, STATUS.halo of the circle past it
-- steady: a second light in the same place that doesn't pulse (your pet's threat). Each is put out by itself.
UI.STATUS = { span = 0.5, low = 55 / 255, strength = 0.85, halo = 0.2 }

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
	-- (Over the housing's shade, under its fill and frame: BACKGROUND -7, as the eclipse's own halo.)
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
			local out = LOOK.HALO_REACH + UI.LookOut(h or Theme.Look())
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
				t:SetSnapToPixelGrid(false)   -- (on the circle's own middle)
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

-- A texture's shine: its own art laid over it a second time, added, so the art itself grows lighter in its own
-- colors with nothing spread past it (a glow's light reaches round the art and washes it out). The shine hangs on
-- the texture's own points and takes every picture, cut, slice, color and showing the texture is given after this;
-- nothing is read back, so it serves a frame that can't be measured (a nameplate) too.
-- A texture that isn't shining costs nothing more than itself: what it is given is only kept, and its second copy
-- is made, and told all of it, the first time it shines while it shows. While it shines the copy is told as the
-- texture is.
--   UI.Shine(texture, owner, layer, sub) -> texture   the shine made on owner (the texture's frame), in the layer and
--                                          sublevel it is drawn in (just over the texture's own)
--   UI.SetShine(texture, k)                0 to 1: how much of the art is added again (0: none); UI.ShineOf(texture)
do
	local FORWARD = { "SetTexture", "SetTexCoord", "SetTextureSliceMargins", "SetTextureSliceMode", "SetVertexColor",
		"SetHorizTile", "SetVertTile" }
	local METHODS = { "SetShown", "Show", "Hide" }   -- every method a shining texture has of ours: these and FORWARD
	for _, name in ipairs(FORWARD) do METHODS[#METHODS + 1] = name end
	-- texture -> { owner, layer, sub, base (the widget's own methods), shown (nil: not asked yet), k, kept (name ->
	-- what it was last given), twin (once made), up (the twin shows), stale (the twin was not told something kept),
	-- alpha }
	local shines = setmetatable({}, { __mode = "k" })
	local bases = setmetatable({}, { __mode = "k" })    -- a widget kind (its metatable) -> its own methods, by name
	local Shared = {}                                    -- name -> the one function every shining texture has for it

	-- The twin made if it wasn't, told what it missed, and shown while its texture shows and shines.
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
			-- (The copy is a texture like any other: told by its own method, never through a hook on this one's.)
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
		-- (A method the texture has of its own already, another's hook on it, is kept as it is: this one's alone.)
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
		-- (Whether it shows is asked when its shine is first wanted, or learned as it is shown or hidden.)
		shines[texture] = { owner = owner, layer = layer, sub = sub, base = own or base, kept = {}, k = 0, up = false,
			stale = false }
		return texture
	end

	-- How much of a texture's art is added again now (0: none, or no shine).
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

-- A button's face `press` of the way down, in KEY.PRESS_STEPS steps. Its faces are made once for its make, its
-- fill and whether it is the primary, kept on its state `s`: a press eased paints every frame and makes nothing.
KEY.PRESS_STEPS = 16
-- (Shared by every button of a make, a fill and a part: the ramp learns each color made from yours once.)
-- (Weak values down the chain and back-refs on `f` keep the path live while any button holds `f`, and let Lua 5.1
-- collect `make`, `c` and `f` once none does.)
KEY.faceSets = setmetatable({}, { __mode = "kv" })   -- make -> fill -> primary -> its faces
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

-- What stands on a button against its face: the contrast floor, the glyphs' lift, the make's gloss, edge and
-- hover (UI.KeySeen, UI.KeyFloor, UI.KeyLift, UI.KeyLifted, UI.KeyGloss, UI.KeyRim, UI.KeyHover).
do
-- The accent where a piece stands (a gradient's color at its middle: across the screen, or along its frame).
local function AccentAt(f)
	-- (One color: the same wherever it stands, nothing measured.)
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

-- The face as it is seen: its color, the accent's wash over it at `wash` (the color where the piece stands), a
-- clear pane over the panel it stands on. What the words and glyphs on it are read against.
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

-- An ink made to read on what it stands on (the contrast floor): kept while it reads at `lc`, else drawn toward
-- the face's own ink just far enough. Whatever the accent or the ramp, a glyph or a word never sinks into its face.
-- `polar` ("light" or "dark", the button's at rest: UI.KeyPolar) holds it to one side: drawn only toward white, or
-- only toward black, so a hover's lighter face never flips light words dark (and their shadow white) for a frame.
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

-- Which ink a face wants, light or dark, as seen at rest: what reads better on it, white or black.
function UI.KeyPolar(seen)
	local r, g, b = seen()
	return abs(Theme.Lc(1, 1, 1, r, g, b)) >= abs(Theme.Lc(0, 0, 0, r, g, b)) and "light" or "dark"
end

-- Words on a face, worked out from the face's color where it stands (a gradient's color there):
--   the ink    the owner's own while it reads on the face (APCA, Theme.LC_LABEL), else the face's own ink
--              (Theme.InkOn: a neutral of its hue, light or dark, whichever reads), never a half-way grey
--   the shadow (worn wherever the text effect is a shadow, through Theme.ShadeOn) light words take one of the face's
--              own hue, deep (its HSL lightness brought down, some of its saturation kept, so it sits in the face
--              rather than smudging it), only as dark as the contrast falls short: a mid green a firm one, near
--              black a whisper; dark words no dark shadow at all, but a faint pale lift under them, as letterpress.
--              The strength setting deepens it a little, never to a hard double.
-- Kept up as the theme changes; asked again by the owner when the piece moves or its state changes.
--   UI.FaceInk(fs, piece, face, ink)   face: a palette table or color function (Theme.Accent: the ramp where the
--                                       piece stands); ink: the owner's own (C.text unless told)
local FACE_SHADE = { least = 0.2, most = 0.7, firm = 90, short = 30, deep = 0.09, keep = 0.6, lift = 0.22, pale = 0.6,
	reach = 0.5 }
local faced = setmetatable({}, { __mode = "k" })

local function FaceColor(piece, face)
	if face == Theme.Accent then return AccentAt(piece) end
	local r, g, b, a = Color(face)
	if a < 1 then
		local p = C.panel
		r, g, b = Blend(p[1], p[2], p[3], r, g, b, a)
	end
	return r, g, b
end

-- The shadow worked out for a string (Theme.ShadeOn's): dx, dy, r, g, b, a.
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
	-- (Inked through the theme, so it holds; the shadow through the text effect, so the setting is kept.)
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

-- A unit's health through this curve is 1 while any is missing and 0 at full: an alpha for what shows only once
-- they are hurt (a percent), passed straight to SetAlpha, since the health itself may be secret. Made once.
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

-- Crowd control never lasts long: what the game files under it and runs past five minutes, or never runs out, is
-- something else (a server's Bonus XP aura took a party member's picture). Candidate filters for crowd control.
UI.CONTROL_LONGEST = 300
function UI.ControlFilters(filters)
	filters = filters or {}
	filters.maxDuration = UI.CONTROL_LONGEST   -- (the game's maxDuration also leaves out what never runs out)
	return filters
end

-- An aura's time left in one unit with no space before it ("40m", "8s"), so it never wraps: UI.TimeLeft's rules,
-- every unit rounded up, so a 2 hour buff reads "2h" and never "1h". A formatter for a duration's text (a binding's
-- SetFormatter, an aura button's textFormatter), so a secret time is shown too. Made once.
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

-- A page to read on (a quest's words, a letter): a card a shade off the ground with hairline edges, or a paper of the
-- game's laid to cover it at whatever size it is given (scaled by the side that asks more, cropped at the other, its
-- top kept), its edges feathered into the page so a crop never shows a cut. It clips what stands on it.
--   local page = UI.PaperPage(parent, { feather = 22 })
--   page:Lay(paper) -> face, ink    on every new paper and new size; ink the words with UI.FaceInk(fs, page, face, ink)
--     paper nil: the card. Else one of:
--       { atlas = name, material = "Parchment" }                       one picture
--       { material = "Stone", pieces = true }                           an item text material's four pieces
--       { files = { { file, x, y, w, h }, ... }, spread = { w, h }, material = "Parchment" }   pictures laid as one
--     face: what the words stand on (a function on the card, so a theme change reads it again); ink: the game's for
--     that paper (GetMaterialTextColors), the theme's text on the card.
--   page.on: the paper laid, or nil
UI.PAPER_TONE = {   -- each paper's tone as words see it (measured off the game's art)
	Parchment = { 0.80, 0.70, 0.52 }, ParchmentLarge = { 0.80, 0.70, 0.52 }, Stone = { 0.20, 0.19, 0.21 },
	Marble = { 0.76, 0.77, 0.77 }, Silver = { 0.27, 0.29, 0.31 }, Bronze = { 0.82, 0.55, 0.18 },
	Valentine = { 0.91, 0.88, 0.80 }, Progenitor = { 0.22, 0.21, 0.19 },
}
UI.PAPER_PIECES = {   -- a material's four pieces as one picture, and the height their art reaches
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
			-- Three horizontal strips (top cap, middle, bottom cap) snapped to whole pixels, so top and bottom burnt
			-- corners keep their 1:1 aspect ratio whether the quest page is short or tall, with zero seam between them.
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
			piece:ClearAllPoints()
			piece:SetPoint("TOPLEFT", page, "TOPLEFT", x0, -y0)
			piece:SetSize(max(1, x1 - x0), max(1, y1 - y0))
			PaperSnap(piece)
			piece:Show()
		end
	end
	-- The feather: the paper's own tone darkened, from the page's edge in.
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
	-- The paper: one picture (an atlas), or pieces laid as one.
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

-- How a look lifts what stands on its buttons off the face (make.lift): a shadow under the words and a dark copy
-- under each glyph, a unit down and right, this dark; 0: none. Panes over the world (Glass, Frosted) lift most.
local function Lift(make)
	return make.lift or 0.6
end
UI.KeyLift = Lift

-- A glyph's shadow: a dark copy of it under it, following it wherever it stands (its sink too).
local function GlyphShade(glyph)
	local t = glyph.shyShade
	if not t then
		local layer, sub = glyph:GetDrawLayer()
		t = glyph:GetParent():CreateTexture(nil, layer, nil, max(-8, (sub or 0) - 1))
		t:SetPoint("TOPLEFT", glyph, "TOPLEFT", 1, -1)
		t:SetPoint("BOTTOMRIGHT", glyph, "BOTTOMRIGHT", 1, -1)
		glyph.shyShade = t
	end
	-- Its picture as the glyph's is now (a file, or an atlas), turned and cut as it is. Copied only once it changed:
	-- what was copied is kept on the shade.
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

-- The glyphs on a keyed piece lifted off its face as its make says: each its dark copy. (Its words take the
-- theme's text effect, as all words do.)
local function Lifted(make, glyphs, shown)
	if not glyphs then return end
	local a = Lift(make)
	for _, glyph in ipairs(glyphs) do
		if a > 0 or glyph.shyShade then
			local t = GlyphShade(glyph)
			-- (Only what changed: a state flipped touches nothing here.)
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

-- The gloss's strength in a make (true: the family's own).
function UI.KeyGloss(make)
	return type(make.gloss) == "number" and make.gloss or 0.18
end

-- The edge's color in a make, lit or at rest (rim: the control's edge at rest, toned by the look).
-- art: the look's own art it wears, whose rim may be its own (a color, too).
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

-- A make's hover (make.hover), its own way of saying "live, click me": a wash of `color` coming over the face at
-- `lift` (the frost whitening, the leather lifting, the pane brightening), the light along its top rising to
-- `light`, the brushed sheen to `sheen`, the halo to `halo`. Each eased in and out (Fade). Pressed and on are
-- their own: held pushes the face in, on is lit steady (the hot edge, the accent's wash) and not lifted.
function UI.KeyHover(make)
	return make.hover or KEY.HOVER
end
end

-- The marks a make wears for a state, on a plated piece (plate false: a bare one at rest, none shown): lit (under
-- the mouse or on), over (under the mouse), held, the primary. A tone (a meaning color) keeps its own edge: the
-- caller tints it.
local function Marks(f, make, plate, lit, down, primary, now, over, easing, off)
	f.shyPlate = plate
	local hover = UI.KeyHover(make)
	local s = f.shyButton
	local hb = s and s.blendHov or ((plate and over and not down and not (s and s.on)) and 1 or 0)
	local pb = s and s.blendPress or ((plate and down and not make.own) and 1 or 0)
	-- The hover's lift over the face (a slice of the face's own shape), eased: made as it is first hovered.
	local liftA = (hover.lift or 0) * hb * (1 - pb)
	if primary and not tone and liftA > 0 then liftA = min(0.22, liftA * 1.35) end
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
	-- The brushed sheen: moving up as the light catches it under the mouse.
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
	-- The light round it: up under the mouse, steadier while on, full on a primary that wears it.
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
	-- The look's own art: the light on its face, your color's part of it, what lights under the mouse.
	if f.artForm then UI.KeyArtMark(f, plate, hb, pb, lit and s ~= nil and s.on or false, primary, off, easing) end
	-- (On its way between two states only what eases is set: the rest is the state's, laid as it changed.)
	if easing then
		if make.mark then make.mark(f, plate and lit, plate and down, primary) end
		return
	end
	-- Brackets: lit in the hot color, at rest (a make that keeps them) dim in the steel.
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

-- A keyed piece's edge and marks for a state, whoever paints the rest (a key of Talk's): lit (under the mouse or
-- chosen), held, the primary; rim its edge's color at rest.
function UI.KeyMarks(f, lit, down, primary, rim, now)
	local make = KeyDress(f)
	Theme.Tint(f.edge, UI.KeyRim(make, lit or primary, rim, f.shyArt))
	f.gloss:SetShown(make.gloss and not make.own and true or false)
	f.gloss:SetAlpha(UI.KeyGloss(make))
	-- A make of the game's own art is its face and edge.
	f.fill:SetShown(not make.own)
	f.edge:SetShown(not make.own)
	Marks(f, make, true, lit, down, primary, now, lit)
end

-- The colors a button's ink is worked out from: shared globally whenever they do not depend on a button's
-- screen position (resting Seen with wash == 0, and every Floor), and kept on the button only for washed states.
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
-- The same for a button dressed elsewhere (the kit's keys): its face, the face as seen and an ink on it, kept on its
-- state `s` (a table of the owner's). Asked again in a state it had, the same function comes back: the theme does no
-- new work and nothing is made.
--   UI.KeyFaceOf(s, make, fill, primary, down)   UI.KeySeenOf(s, f, face, wash)   UI.KeyFloorOf(s, ink, seen, lc, polar)
function UI.KeyFaceOf(s, make, c, primary, down) return KeyFacePress(s, make, c, primary, down and 1 or 0) end
UI.KeySeenOf = KEY.SeenOf
UI.KeyFloorOf = KEY.FloorOf

-- A button out of use fades (b.shyFades), but not in a make that shows that itself, by its art and its ink.
function KEY.Fade(b, make)
	local alpha = (not b.dimmed or (make.inks and make.inks.off)) and 1 or KEY.FADED
	if b:GetAlpha() ~= alpha then b:SetAlpha(alpha) end
end

-- A plated button's whole state, painted. Lit: under the mouse (its own hover, or a hot edge someone's hover
-- gave it) or on. The ink: the fill's on the primary, the tone's in a tone, the head's lit; at rest the
-- words keep the text ink (or anyone's own) and a glyph the dim one.
function P.KeyLook(b, now, easing)
	-- (Never dressed and out of sight: dressed as it first shows, in the state it has then. A button made on a
	-- page not shown yet pays for its make only when it is seen.)
	if not b.shyKeyMake and not KEY.ahead and Shy.WhenSeen(b, b, KEY.Repaint) then
		KEY.Due(b)
		return
	end
	if now then KEY.painted[b] = KEY.round end
	local s = b.shyButton
	-- (Dressed ahead, out of sight: painted again as it shows.)
	if KEY.ahead then s.unseen = true end
	local make = KeyDress(b)
	local live = b:IsEnabled() and not b.dimmed
	if b.shyFades then KEY.Fade(b, make) end
	local over = live and (s.over or s.rim == C.hot)
	-- (s.held: held down by its open menu, MENU.Hold.)
	local lit, down = over or s.on, live and (s.down or s.held)
	local primary, tone = s.fill == C.fill, s.tone
	-- Bare: the plate only while lit or held.
	local plate = not s.bare or lit or down or false
	-- (shyUnplated: its owner draws the look's own control in the plate's place, a chooser's holder.)
	if b.shyUnplated then plate = false end
	-- (A button in a meaning color lifts and sinks as any other: its face stays in its color.)
	local hovTarget = (plate and not make.own and over and not down and not s.on) and 1 or 0
	local pressTarget = (plate and down and not make.own) and 1 or 0
	EaseBlend(s, "hov", hovTarget, now)
	EaseBlend(s, "press", pressTarget, now)
	local hb, pb = s.blendHov or 0, s.blendPress or 0
	if tone then
		-- At rest dark in its color, brighter under the mouse (steady while on), darkest held.
		local rest, hot, held = Shade(tone, s.on and KEY.TONE.hot or KEY.TONE.rest), Shade(tone, KEY.TONE.hot), Shade(tone, KEY.TONE.held)
		local r0, g0, b0 = Color(rest)
		local r1, g1, b1 = Color(hot)
		local r2, g2, b2 = Color(held)
		local up = hb * (1 - pb)
		local r, g, bl = r0 + (r1 - r0) * up, g0 + (g1 - g0) * up, b0 + (b1 - b0) * up
		b.fill:SetVertexColor(r + (r2 - r) * pb, g + (g2 - g) * pb, bl + (b2 - bl) * pb, 1)
		if not easing then Theme.Tint(b.edge, lit and Pale(tone, KEY.TONE.edge) or tone) end
	else
		-- (On its way its face is tinted only as the press moves; its edge is the state's.)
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
	-- (A make of the game's own art is its face and edge: ours stand down, its wash with them.)
	local ours = plate and not make.own
	b.fill:SetShown(ours)
	b.gloss:SetShown(ours and make.gloss and true or false)
	b.edge:SetShown(ours)
	Marks(b, make, plate, lit and not tone, down, primary and not tone, now, over and not tone, easing, not live)
	-- The primary's own way: its color as light in a clear pane (a stronger wash), or as the light round a slab
	-- (no wash, no light along its top: the slab stays dark). On: the accent's wash steady; under the mouse a lighter
	-- one, the hover's lift and light doing the rest; held, a little.
	local prime = primary and not tone and make.prime
	local hover = UI.KeyHover(make)
	-- The wash at rest, under the mouse and held (none on a tone or a make of the game's own art).
	local washIdle, washHov, washPress = 0, 0, 0
	if not (tone or make.own) then
		if not primary then washIdle = s.on and 0.14 or 0
		elseif prime == "light" then washIdle = 0.4
		elseif prime == "halo" then washIdle = 0
		else washIdle = s.on and 0.1 or 0 end
		-- Primary (Setup's Next, and the like): resting wash must not swallow hover; halo slabs and glass panes
		-- both need a clear under-mouse read on gradient themes.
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
	-- The light along its top, the same three ways.
	-- (a make of the game's own art lights itself, its highlight: ours would lie on its bevel as a second rim)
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
	-- (A look's own art lights itself: what comes up under the mouse is drawn for it.)
	if b.shyArt then lightTo = 0 end
	if lightTo > 0.004 and b.light.shyTintBeforeFade then b.light.shyTintBeforeFade(b.light) end
	b.light:SetAlpha(lightTo)
	-- (On its way between two states only its face and lights move: the ink is laid as the state changes, and
	-- again as it gets there.)
	if easing then
		if b.OnLook then b:OnLook(s) end
		return
	end
	-- The ink, held to read on the face as it is seen (the contrast floor): the words at a label's, a glyph at a
	-- glyph's, whatever the accent or the ramp where the button stands.
	local face = tone and Shade(tone, (down and KEY.TONE.held) or (lit and KEY.TONE.hot) or KEY.TONE.rest) or KeyFacePress(s, make, s.fill, primary, down and 1 or 0)
	local seen = KEY.SeenOf(s, b, face, washTo + (over and not down and (hover.lift or 0) or 0))
	-- The side its ink keeps (light or dark), as its face is seen at rest: every state keeps it.
	local still = tone and Shade(tone, KEY.TONE.rest) or KeyFacePress(s, make, s.fill, primary, 0)
	local polar = UI.KeyPolar(KEY.SeenOf(s, b, still, prime == "light" and 0.4 or 0))
	local dyed = prime and prime ~= "fill" and KEY.FloorOf(s, C.head, face, Theme.LC_LABEL, polar) or nil
	local ink = (primary and (dyed or C.onFill)) or tone or s.mark or (lit and C.head) or nil
	-- (A make that letters its buttons itself, as the game's templates do: its ink at rest, under the mouse and out
	-- of use, on a plate with no meaning's color and no mark of its owner's.)
	local said = make.inks and plate and not (tone or s.mark) and ((not live and make.inks.off) or (over and make.inks.lit) or make.inks.rest) or nil
	if s.words and Ours(s.words, s.ink) then
		s.ink = said or (plate and KEY.FloorOf(s, ink or C.text, seen, Theme.LC_LABEL, polar)) or (ink or C.text)
		Theme.Ink(s.words, s.ink)
	end
	-- Its words in the theme's text effect, at least a shadow where the look lifts what stands on its buttons
	-- (again only when the look changed).
	if s.words and s.lettered ~= b.shyKeyLook then
		s.lettered = b.shyKeyLook
		Theme.Letter(s.words, KEY.LETTER[UI.KeyLift(make) > 0])
	end
	-- (A bare piece at rest shows no face: its glyphs stand on what is behind them, in the ink their owner gave.)
	-- (Beside such words a glyph wears their ink, or its owner's at rest.)
	local beside = said and s.words and ((over or not live or not s.rest) and said or s.rest) or nil
	for _, glyph in ipairs(s.glyphs) do
		local mark = ink or s.rest or C.dim
		Theme.Tint(glyph, beside or (plate and KEY.FloorOf(s, mark, seen, KEY.GLYPH_LC, polar)) or mark)
	end
	UI.KeyLifted(make, s.glyphs, plate or not s.bare)
	Sink(s, down)
	if b.OnLook then b:OnLook(s) end
end

-- A piece that waited out of sight: painted as it shows, unless it was painted ahead since the theme last changed.
function KEY.Repaint(f)
	if KEY.painted[f] == KEY.round then return end
	local repaint = keyed[f]
	if repaint then repaint(f) else P.KeyLook(f, true) end
end

-- A button made out of sight is dressed ahead, at rest: a few a frame within a share, a while after you log in,
-- never in a fight. One shown before its turn is dressed as it shows.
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

-- (For the parts after this one.)
P.EaseBlend, P.Fade, P.Held, P.KEY, P.KeySliced, P.WashVertex = EaseBlend, Fade, Held, KEY, KeySliced, WashVertex
P.keyed = keyed
