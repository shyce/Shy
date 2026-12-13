-- Shy.UI: the widgets, panels, fonts, menus and helpers every addon builds its UI from.
--
-- Widgets take get/set callbacks and have :Refresh(). Optional `opts`:
--   desc    = hover text
--   enabled = function() -> bool; the widget dims and ignores input when false
--   width   = width in UI units
--
-- A group refreshes every widget in it after any change (a slider with opts.settle: once its knob is let go):
--   local g = UI.Group(function() --[[ apply settings ]] end)
--   g:Checkbox(parent, "Label", get, set, opts)   g:Switch(...)   g:Slider(...)   g:Dropdown(...)
--   g:ColorSwatch(...)   g:Input(...)   g:Add(widget)   g:Refresh()
--
-- Surfaces:
--   UI.Panel(frame, opts)   -- window, on-screen box or card: fill inside a beveled edge with corner
--                           -- brackets. opts: fill, title = title strip height, line = false,
--                           -- brackets = false.
--                           -- hud = true: a piece on screen. It and a window (window = true) stand on
--                           -- the Background setting's ground (C.hud); the strip, the edge and the head
--                           -- under it stay solid. read = true: one read at a glance over the world (a
--                           -- loot roll): its ground never clearer than UI.GROUND.read, whatever the
--                           -- look and the Background. glazed = true: a window the look wears as a piece
--                           -- (its shade, its glass), its header a window's: the bags.
--                           -- cap = true: a console piece. `title` is then the header's full height
--                           -- from the top edge to its line (UI.HEAD_STRIP); folds in the bottom
--                           -- corners (facets = false for none); no brackets without a title.
--                           -- cap = "both" adds a bar along the foot (UI.CAP_H).
--                           -- A panel with hud or cap wears the theme's look (see "The looks":
--                           -- forged, steel, clear, eclipse); look = one of them fixes it (a sample).
--   UI.SetLook(frame, look)   UI.LookCard(parent, width, look, opts)   -- the looks, picked and shown
--   Shy.Top.Make            -- the top column's plaque (pointed ends on a soft shadow, the weave, the ring),
--                           -- for any piece that should read as the column's; it follows the look too
--   UI.Skin(frame, bg, border)   -- a control or row: flat, thin border
--   UI.SetFill(frame, color), UI.SetBorder(frame, color)   -- work on both
--   UI.Concentric(ring, ...)   -- a ring and what stands in its middle share one middle (see below)
--
-- Headers and windows (one design, three sizes: UI.HEAD):
--   UI.Head(frame, opts)    -- the panel and its header: title strip, accent line, title, icon, ×, buttons, tabs
--   UI.Window(opts)         -- a Shy.HUD window on a panel with a header; Esc closes it (opts.dock: beside another, as HUD's)
--   UI.Body(window)         -- where a window's content stands: clear of its look's work round the edge, the window
--                              that much bigger (UI.BodyFit(f, w, h) for one that sizes itself, UI.BodySize)
--   UI.Close(parent, size, glyph, onClick)   -- the × button
--   UI.Esc(frame, close)    -- Esc for a card that isn't a UI.Window: it does what its × does
--
-- Colors: UI.colors tables change in place with the theme. Color regions through
--   UI.Paint(texture, color, alpha)   UI.Tint(texture, color, alpha)   UI.Ink(fontString, color, alpha)
-- and they follow a theme change (UI.Text, UI.Skin and UI.Panel already do). Pass the table, never
-- a copy of its numbers.
--
-- Text and fonts: UI.Text, UI.Header, UI.Lead, UI.NameFont, UI.TextFont, UI.TitleFont, UI.TitleFace, UI.Follow, UI.FontPicker,
-- UI.Money, UI.PlainText
-- Hover text: UI.Tip, UI.TipHide, UI.Help, UI.Lines (Hover.lua)
-- Also: UI.Button, UI.Press, UI.Menu, UI.ContextMenu, UI.TellMenu, UI.Tabs, UI.Rail, UI.GlyphArt, UI.ScrollArea, UI.PageHeader, UI.Spinner,
-- UI.ShowCopyBox, UI.OpenColorPicker, UI.Themed, UI.SecureOver, UI.Glimmer, Shy.Reload, Shy.Queue. Each is documented where it is defined.
-- UI.Showing(region, on): shown or not, told only when that changes (for what is asked at every frame: asking a
-- region whether it shows is itself a call into the game). Whatever shows or hides it goes through here.
-- UI.Mipped(texture, file, wrapH, wrapV): art with every smaller size in it (a BLP of ours, drawn a size a level),
-- laid so the game blends the sizes as it grows and shrinks. Every such piece is laid through here.

local UI = {}
Shy.UI = UI

local B, Theme = Shy.Brand, Shy.Theme
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

-- Whole pixels: the one place a measure meets the screen's pixels. A unit is rarely a whole number of them (1.875
-- at 1440 high with the UI scale off, 1.41 at 1080), so a measure in units lands between pixels: the game rounds
-- each edge its own way, and art drawn a texel a unit is resampled soft. Whatever is laid to the pixel goes through
-- these, an addon's own pieces too.
--   UI.Per(region) -> pixels a unit where it stands, or nil while that can't be told (a secret or unset scale)
--   UI.Pixels(units, per, least) -> the whole number of pixels nearest `units`, signed as it is (an offset out of a
--                   piece is negative); never under `least` where one is given (a size: 1)
--   UI.Px(units, per, least) -> that, back in units: as given where `per` is nil
--   UI.Step(per) -> how many pixels a texel of art drawn a texel a unit takes: a whole number from one up, or under
--                   one a mip's own share (a half, a quarter), so the texel's edges or the mip's fall on pixels
--   UI.Crisp(per) -> the scale such art is drawn at for that: 1 where `per` isn't known
--   UI.Texels(n, per) -> the units `n` texels of such art take (a look's border), on whole pixels
-- A look's frame is laid by these where its housing is fitted (Kin.Lay, UI.LookBorder, UI.LookFlush, UI.LookBox,
-- UI.HeadLay): what a piece lays inside one asks those, never the screen.
UI.Per = Shy.Per
function UI.Pixels(units, per, least)
	-- (Nearest, a half away from nothing: an offset out and its mirror in land on the same count.)
	local x = units * per
	local n = x < 0 and -floor(0.5 - x) or floor(x + 0.5)
	if least then n = max(least, n) end
	return n
end
function UI.Px(units, per, least)
	if not per then return units end
	return UI.Pixels(units, per, least) / per
end
function UI.Step(per)
	if per >= 1 then return floor(per + 0.5) end
	return 0.5 ^ floor(math.log(1 / per) / math.log(2) + 0.5)
end
function UI.Crisp(per)
	if not per then return 1 end
	return UI.Step(per) / per
end
-- The units `n` texels of a frame's art drawn crisp take (a look's border, written in its art's texels), on whole
-- pixels: at `per`, else at the screen's. As written where neither can be told.
function UI.Texels(n, per)
	per = per or UI.Per(UIParent)
	if not per then return n end
	return UI.Px(n * UI.Crisp(per), per)
end

--   bg, bgHot   controls and cards; buttons        panel   windows, menus
--   row, rowEdge   list rows                       fill    on, selected, primary
--   border      thin edges                         hot     hover, focus
--   text, dim, head   body text, dim text, section headers
--   alert (gold: unread, needs attention), good (done, full, yes), bad (no, declined)
UI.colors = Theme.ui
local C = UI.colors

UI.Paint, UI.Tint, UI.Ink = Theme.Paint, Theme.Tint, Theme.Ink

-- (What it was last told is kept on it: shownAs.)
function UI.Showing(region, on)
	on = on and true or false
	if region.shownAs ~= on then
		region.shownAs = on
		region:SetShown(on)
	end
end

-- UI.Mipped(texture, file, wrapH, wrapV): art that carries every smaller size of itself, laid so the game blends
-- the two sizes nearest the one shown. Laid plainly, the game picks one and the art jumps as it grows or shrinks.
-- How it was laid is kept beside it (Theme.mipped, never on the texture), so the theme lays it the same way again.
-- Only our own art is drawn at every size. A game file (an icon) is laid plainly: blended, an icon can crash the
-- client as it loads.
local MIPPED = Theme.mipped
do
	local ours = setmetatable({}, { __index = function(t, file)
		local yes = type(file) == "string" and file:lower():find("^interface[/\\]addons[/\\]") ~= nil
		t[file] = yes
		return yes
	end })
	function UI.Mipped(texture, file, wrapH, wrapV)
		local filter = file ~= nil and ours[file] and "TRILINEAR" or nil
		local mip = MIPPED[texture]
		if not mip then
			mip = {}
			MIPPED[texture] = mip
		end
		mip[1], mip[2], mip[3], mip[4] = file, wrapH, wrapV, filter
		return texture:SetTexture(file, wrapH, wrapV, filter)
	end
end

-- Shy.Art: the family's painted picture of each subject, the same one on every surface: a marker on a map, a row
-- in a list, a step on the quest card. Each is a square file with every smaller size drawn for that size. What is
-- drawn stands in the middle, `fill` of the square, in its own colors with a dark edge round it and a soft shadow:
-- it is never tinted, and nothing is drawn round it.
--   Art.PICTURE                       subject -> its picture's name; several subjects may wear one picture
--   Art.File(subject) -> file         nil for a subject with no picture
--   Art.Glow(subject) -> file         its own shape, white and soft: tinted and laid under it, 1 / Art.glow its size
--   Art.Side(drawn) -> side           the square that shows `drawn` units of picture (a map's: Shy.Maps.MARKER)
--   Art.Set(texture, subject[, drawn]) -> true, or false with no picture of it: the texture is left as it was
--   Art.TRACKING                      the game's minimap tracking filters (Enum.MinimapTrackingFilter's names) -> subject
--   Art.Tracked(filterID) -> subject  the subject a tracking filter finds, or nil
do
	local Art = { fill = 28 / 32, glow = 0.75 }
	Shy.Art = Art
	Art.PICTURE = {
		["!"] = "Quest", ["?"] = "TurnIn", quest = "Quest", turnin = "TurnIn",
		kill = "Kill", loot = "Loot", farm = "Loot", gather = "Use", use = "Use", talk = "Talk", go = "Go", explore = "Go",
		find = "Find", escort = "Escort", escortLate = "EscortLate", escortDone = "EscortDone",
		sell = "Bag", buy = "Bag", vendor = "Bag", potion = "Potion", herb = "Herb", aid = "Aid", weapon = "Weapon",
		train = "Train", trainer = "Train", trainers = "Train", talent = "Train", reset = "Train",
		skill = "Skill", profession = "Skill", pet = "Paw", stable = "Pet", bank = "Bank", mail = "Mail",
		home = "Home", inn = "Home", hearth = "Home", repair = "Repair", auction = "Auction", food = "Food",
		reagents = "Reagents", poisons = "Poisons", ammo = "Ammo", stone = "Stone", trade = "Trade", spirit = "Spirit", body = "Body",
		flight = "Flight", fly = "Fly", sail = "Sail", boat = "Sail", tram = "Tram", zeppelin = "Zeppelin",
		airboat = "Zeppelin", portal = "Portal", dungeon = "Dungeon", raid = "Raid", rare = "Rare", note = "Note",
		battle = "Battle", under = "Under", lever = "Lever",
	}
	local files = {}

	function Art.File(subject)
		local file = files[subject]
		if file == nil then
			local name = subject ~= nil and Art.PICTURE[subject]
			file = name and (Shy.MEDIA .. "Pin" .. name) or false
			if subject ~= nil then files[subject] = file end
		end
		return file or nil
	end

	function Art.Glow(subject)
		local file = subject ~= "under" and Art.File(subject)
		return file and (file .. "Lit") or nil
	end

	function Art.Side(drawn)
		return drawn / Art.fill
	end

	function Art.Set(texture, subject, drawn)
		local file = Art.File(subject)
		if not file then return false end
		UI.Mipped(texture, file)
		texture:SetTexCoord(0, 1, 0, 1)
		if drawn then texture:SetSize(drawn / Art.fill, drawn / Art.fill) end
		return true
	end

	-- What each kind of the game's tracking finds, so its picture is ours wherever it shows.
	Art.TRACKING = {
		TaxiNode = "flight", Innkeeper = "inn", Repair = "repair", Mailbox = "mail", Banker = "bank",
		Auctioneer = "auction", Stablemaster = "stable", TrainerClass = "trainer", TrainerProfession = "profession",
		VenderFood = "food", VendorReagent = "reagents", VendorPoison = "poisons", VendorAmmo = "ammo",
		Battlemaster = "battle",
	}
	local tracked
	function Art.Tracked(filterID)
		if not tracked then
			local enum = Enum.MinimapTrackingFilter
			if not enum then return nil end
			tracked = {}
			for name, subject in pairs(Art.TRACKING) do
				if enum[name] then tracked[enum[name]] = subject end
			end
		end
		return filterID ~= nil and tracked[filterID] or nil
	end
end

UI.EDGE = Shy.MEDIA .. "PanelEdge"     -- a panel's beveled edge: a nine slice with an empty middle
UI.BRACKET = Shy.MEDIA .. "Bracket"    -- top left corner bracket; mirrored for the other three
UI.GLOSS = Shy.MEDIA .. "Gloss"        -- highlight over a title strip or bar
UI.FROST = Shy.MEDIA .. "Frost"        -- uneven texture over a tooltip's fill (UI.Frost)
UI.GLAZE = Shy.MEDIA .. "Glaze"        -- blurred glass over a glass look's window fill
UI.GLASS = Shy.MEDIA .. "Glass"        -- denser frosted glass: the sheet over a piece in the layout editor
UI.EDGE_SLICE = 8
UI.BRACKET_SIZE = 10                   -- the one bracket size, on every panel
UI.LINE = 2                            -- the accent line's height
-- Headers: one design, every size one row high. `line` is where the accent line starts, down from the panel's
-- top edge; `lip` is what the strip keeps clear at its top, and what stands in the strip is centred
-- between the lip and the line, `pad` in from the sides. Text is the display font at `text`, the same size on every
-- window, so every window's name reads alike. A `window` carries a small icon. A `main` window is a window's row
-- with the addon's emblem in the icon's place, as tall as a control; `after` is what the icon or the emblem keeps
-- to the words after it. `control` is
-- how tall what stands in the strip is (the ×, its buttons, its tabs' words), with as much room over it as under,
-- between the lip and the line; `close` the room each glyph control takes at the strip's right, the ×'s first (the
-- game's windows keep it too): the control and 2, so a row of them (minimize, maximize, ×) stands 2 apart; `glyph`
-- the glyph drawn in one, in whole pixels (UI.GlyphFit). Every window control's glyph fills the same share of its
-- art, so they read as one set at this size. `clear` is the extra inset from the plate rim, so controls and their
-- borders do not touch a thick frame (Shy.Skin). `apart` is what stands between two controls in the row at the
-- strip's right (the ×, a maximize, a text button: one tight cluster, as `close` counts it); `gap` what the title
-- keeps clear of that cluster; `rowPad` the least the cluster keeps from the look's inner face (the × keeps as much
-- room at its right as over it, UI.HeadCloseRight, so its corner is square).
-- A header's tabs stand in the same row, in its title's type (UI.Head). No size is taller than a row: a look with a
-- thick frame adds only what its controls need to clear it (UI.HeadGrow).
UI.HEAD = {
	piece  = { line = 24, lip = 4, pad = 8, text = 12, close = 16, control = 14, glyph = 10, apart = 2, gap = 8, rowPad = 1 },   -- console pieces, cards, prompts
	window = { line = 26, lip = 2, pad = 8, text = 14, icon = 16, after = 6, close = 22, control = 20,
		glyph = 12, clear = 2, apart = 2, gap = 8, rowPad = 1 },  -- windows, and the game's own
	main   = { line = 26, lip = 2, pad = 8, text = 14, emblem = 20, after = 8, close = 22, control = 20,
		glyph = 12, clear = 2, apart = 2, gap = 8, rowPad = 1 },  -- an addon's main window
}
UI.HEAD_STRIP, UI.HEAD_LIP = UI.HEAD.piece.line, UI.HEAD.piece.lip   -- a console piece's header and lip

-- A header size by name, at a height of its owner's choosing: the size's own table, or (a height given) one that reads
-- through to it with its own `line`, the strip's height from the top edge (its words and controls stand on the middle
-- of what lies between the lip and the line, so they follow it). Both header makers take it as `opts.height`
-- (UI.Head, kit:Head); a number of units, at least the control and its rows (so a control never overruns its strip).
--   local size = UI.HeadSize("window", 34)
function UI.HeadSize(name, height)
	local size = UI.HEAD[name or "piece"] or UI.HEAD.piece
	if type(height) ~= "number" or height == size.line then return size end
	local least = (size.control or 0) + 2 * (size.rowPad or 1) + (size.lip or 0) + 2
	return setmetatable({ line = math.max(height, least) }, { __index = size })
end
-- Where a header's words and controls stand: down from its top edge, the middle between its lip and its line
-- (a console piece's; UI.Head's head.mid for each size). Every header's title stands there, none nudged.
UI.HEAD_MID = (UI.HEAD.piece.lip + UI.HEAD.piece.line) / 2

-- The sizes words are set at, by what they are. Every size of ours is one of these; a header's is its UI.HEAD size.
UI.TYPE = {
	micro   = 8,      -- the least: a unit under a figure, a key's small mark
	tiny    = 9,      -- a count or a badge on something, a graph's scale
	small   = 10,     -- fine print: a caption under a control, a row's second line, a foot's words
	detail  = 10.5,   -- a figure at a row's end (the rounded face at this very size: UI.Words with a number)
	note    = 11,     -- secondary words: a description, a quiet line, most list text
	body    = 12,     -- running words, a row's name, a value
	label   = 13,     -- a label that leads: a group's caption, a card's name, a button's word
	title   = 14,     -- a window's name (UI.HEAD.window.text), a strong line
	card    = 15,     -- a card's title
	lead    = 16,     -- a section's heading on a page
	figure  = 17,     -- a big figure beside words (gold made, a clock's line)
	heading = 18,     -- a heading over a page's part
	badge   = 19,     -- a number on a ring (a level), a plaque's mark
	page    = 20,     -- a page's title
	banner  = 22,     -- a sign or a title across a screen
	poster  = 24,     -- the largest sample of a font
	display = 26,     -- a page's subject: your name on setup, the away board's title
	hero    = 40,     -- the largest words: the away board's clock, the family's name on a page
}

-- Shared strengths and measures, each the one value every piece of ours uses for it.
--   HOVER       a wash of your color (C.hot): `row` over a row, a strip or a tile under the mouse; `open` under an
--               open group's rows
--   RULE        C.border's alpha on a hairline: `line` between parts, `faint` a quieter one inside a part, `row`
--               between the rows of a list
--   SEAM_DARK   the dark between two segments of a bar (combo points, ticks, the XP bar's bubbles)
--   ICON_TRIM   an icon's tex coords with its dark rim cut off; FACE_TRIM a portrait's, its round edge cut off
--   MOTION      seconds: `quick` a menu or a tip coming up, `fade` a hover, a press or a piece easing in or out,
--               `slow` a drawer or a side sliding, `linger` how long a thing waits before it eases away. `pull` is
--               screen pixels, not seconds: how far a press goes from where it was pressed before it is a drag
--               (UI.Pull). `slide`: how fast a thing glides, the share of the way left it covers in a second
--               (UI.Lane, HUD.Glide). `aim`: screen pixels the mouse moves between two readings of its heading
--   PRESS      how dark a face held down goes (its color times this)
--   UNDER_WORDS the dark a picture fades to under words over its foot (a card's name on a loading screen)
--   TAB_DIM     a tab's icon while its page isn't the open one
--   FOOT_SHADE  the shade cast over what carries on under a window's foot band
--   GROOVE      a window's foot band, the family's make: a floor of black at `floor`, a groove of black at `groove`
--               along its top, a lip of light at `lip` under that (UI.PaintFoot, UI.FootBand, UI.Groove)
-- Already shared: UI.BRACKET_SIZE, UI.WORLD_SHADOW, UI.GROUND, Shy.HUD.SEAM (the gap between pieces).
UI.HOVER = { row = 0.08, open = 0.045 }
UI.RULE = { line = 0.9, faint = 0.7, row = 0.5 }
UI.SEAM_DARK = 0.6
UI.ICON_TRIM = { 0.08, 0.92, 0.08, 0.92 }
UI.FACE_TRIM = { 0.14, 0.86, 0.14, 0.86 }
UI.MOTION = { quick = 0.1, fade = 0.15, slow = 0.2, linger = 0.6, pull = 4, slide = 16, aim = 4 }
UI.PRESS = 0.7
UI.UNDER_WORDS = 0.85
UI.TAB_DIM = 0.74
UI.FOOT_SHADE = 0.45
UI.GROOVE = { floor = 0.30, groove = 0.85, lip = 0.07 }
UI.CAP = Shy.MEDIA .. "Cap"            -- riveted bar; flipped, it is the housing's foot
UI.CAP_H, UI.CAP_END = 11, 22          -- its height, and the width of each end (of 96 texels)
UI.RIB = Shy.MEDIA .. "Rib"            -- join between two pieces (tiles vertically, 16 x 30)
UI.FACET = Shy.MEDIA .. "Facet"        -- fold rising from a piece's bottom left corner

local function Sound(kit)
	PlaySound(SOUNDKIT[kit])
end

-- Basics

-- r, g, b, a of a fill color: a palette table, any { r, g, b, a } or a function returning them.
local function Color(c)
	if type(c) == "function" then
		local r, g, b, a = c()
		return r, g, b, a or 1
	end
	return c[1], c[2], c[3], c[4] or 1
end
local SLAB = { 0.03, 0.03, 0.035 }   -- the eclipse's slab: its title strip, and the tone its controls lean to
UI.LookSlab = SLAB
-- The riveted look's steel: what its fill leans to (by STEEL_TONE); its strip a darker band of the same plate,
-- thin enough that the plate's sheen shows through it (STRIP_STEEL, at STRIP_STEEL_A of the strip's opacity).
local STEEL, STEEL_TONE, STRIP_STEEL, STRIP_STEEL_A = { 0.15, 0.155, 0.17 }, 0.8, { 0.08, 0.083, 0.092 }, 0.6

local function Blend(r, g, b, tr, tg, tb, k)
	return r + (tr - r) * k, g + (tg - g) * k, b + (tb - b) * k
end
UI.LookBlend = Blend

-- The looks of their own files (Looks/*.lua), by key: UI.LookKind's (see "The looks").
UI.LOOK_KINDS = {}
local KINDS = UI.LOOK_KINDS

-- A title strip by look, from the color it has in the forged make (r, g, b, a: a window's, solid; a piece
-- on screen's, at its look's opacity). Each its own: Forged the strip as it is, under a gloss; Glass no
-- band at all, the header the pane itself, lit along its top edge in your color; Frosted a band of frost,
-- whiter than the pane under it, matte; Eclipse the slab, matte, its line flaring; Riveted a darker band of the
-- plate, its sheen showing through, its line a trim of metal anodized in your color (UI.LOOK_ZONES). A look of its
-- own file says its own (UI.LookKind's `strip`).
-- Returns r, g, b, a and whether the gloss lies on it. `h`: the housing, when there is one (its own accent).
local STRIP_GLASS, STRIP_FROST = 0.18, { 1, 1, 1, 0.09 }
function UI.LookStrip(look, r, g, b, a, h)
	local m = UI.LookMeta(look)
	if not m then return r, g, b, a, true end
	if m.strip then return m.strip(r, g, b, a, h) end
	return r, g, b, a, false
end

-- How far a look's border stands out past a piece's edge, in units (UI.LookKind's `margin`: a garland, a vine, a string
-- of lights growing out of it): what stands beside the piece keeps it clear. 0 for a border inside the edge. `mini`:
-- its mini border's; `x`: the piece, when it has options of its own.
function UI.LookMargin(look, mini, x)
	local kind = KINDS[look]
	local margin = kind and kind.margin
	if type(margin) == "function" then margin = margin(mini == true, x) end
	return type(margin) == "number" and margin or 0
end

-- A housing's fill by look, from its color in the forged make: the riveted look's leans to steel, a look of its own
-- file says its own; the others keep the color (their alpha is UI.LookAlpha's). `h` as UI.LookStrip's.
function UI.LookFill(look, r, g, b, a, h)
	local fill = UI.LookSays("fill", look or Theme.LOOK_DEFAULT)
	if fill then return fill(r, g, b, a, h) end
	return r, g, b, a
end

-- A control's colors toned by the look (resolved as they are painted, so a change of look repaints them):
-- Glass a steel rim; Frosted a lighter fill and a rim of light; Eclipse a darker fill with a hairline of your
-- color; Riveted a fill of steel; a look of its own file its own. Forged is the color itself. Meaning colors (good, bad, alert, the
-- accent's fill) are never toned.
local SLAB_TONE = 0.45
-- (One for each color, kept, as ToneBorder's below: a color made from yours is learned once by the ramp.)
-- (Weak both ways: the function holds its color, and the game's Lua keeps a weak key its own value holds. What wears
-- it holds it, so it stays the same function while anything is painted with it.)
local ToneFill
do
	local made = setmetatable({}, { __mode = "kv" })
	function ToneFill(c)
		local fn = made[c]
		if fn then return fn end
		fn = function()
			local r, g, b, a = Color(c)
			local look = Theme.Look()
			if c == C.good or c == C.bad or c == C.alert or c == C.fill then return r, g, b, a end
			local tone = UI.LookSays("toneFill", look)
			if tone then r, g, b = tone(r, g, b) end
			return r, g, b, a
		end
		made[c] = fn
		return fn
	end
end
-- (One for each color, kept: the same color asked again is the same function, so the theme has nothing new to paint.)
local ToneBorder
do
	local made = setmetatable({}, { __mode = "kv" })   -- (weak both ways, as ToneFill's)
	function ToneBorder(c)
		local fn = made[c]
		if fn then return fn end
		fn = function()
			local r, g, b, a = Color(c)
			local look = Theme.Look()
			if c == C.good or c == C.bad or c == C.alert or c == C.hot then return r, g, b, a end
			local tone = UI.LookSays("toneBorder", look)
			if tone then r, g, b = tone(r, g, b) end
			return r, g, b, a
		end
		made[c] = fn
		return fn
	end
end

function UI.Skin(f, bg, border)
	if not f.shyBg then
		f.shyBg = f:CreateTexture(nil, "BACKGROUND")
		f.shyBg:SetAllPoints()
		local e = {}
		for i = 1, 4 do
			e[i] = f:CreateTexture(nil, "BORDER")
			-- A one-unit line snapped to the pixel grid can fall between two pixels and vanish at some
			-- screen positions (a tile's right edge at one place and not another): drawn sub-pixel instead.
			e[i]:SetSnapToPixelGrid(false)
			e[i]:SetTexelSnappingBias(0)
		end
		e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
		e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
		e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
		e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
		f.shyEdges = e
		f.shyControl = true   -- a control: its colors toned by the look (UI.SetFill, UI.SetBorder)
	end
	UI.SetFill(f, bg or C.bg)
	UI.SetBorder(f, border or C.border)
end

local KeyLook   -- a button's make, painted for its state (see "Buttons")

function UI.SetFill(f, c)
	f.shyFill = c
	if f.shyButton then
		f.shyButton.fill = c
		return KeyLook(f)
	end
	local h = f.shyLook
	if h then
		-- A housing with a look: the fill's color is the look's (UI.LookFill) and its alpha the look's ground
		-- (UI.LookFillAlpha: solved against its shade while that shows), read as it is painted. A window's plate in
		-- a color of its own (not the Background's ground) stays as solid as it is.
		-- (Kept on the housing: a look laying a ground of its own in the fill's color paints it so, told by h.refill.)
		if not h.fillPaint then
			h.fillPaint = function()
				local r, g, b, a = Color(f.shyFill)
				-- (A piece with a strength of its own, UI.SetGlass: that one in place of the Background setting's.)
				if f.shyGlass and f.shyFill == C.hud then a = f.shyGlass end
				if not (h.solid and f.shyFill ~= C.hud) then a = UI.LookFillAlpha(h, a) end
				return UI.LookFill(h.look, r, g, b, a, h)
			end
			h.headPaint = function()
				local r, g, b = Color(f.shyFill)
				return UI.LookFill(h.look, r, g, b, h.solid and 1 or UI.LookFillAlpha(h, 1), h)
			end
			h.repaint = function()
				Theme.Paint(f.shyBg, h.fillPaint)
				if f.shyHeadBack then Theme.Paint(f.shyHeadBack, h.headPaint) end
			end
		end
		-- (Under the head, the same ground as it is at full Background: a header reads the same at any setting.)
		h.repaint()
		if h.refill then h.refill() end
	elseif f.shyControl and type(c) == "table" then
		Theme.Paint(f.shyBg, ToneFill(c))
	else
		Theme.Paint(f.shyBg, c)
	end
end

-- A ring and what stands in its middle (a sign, a picture, a hand), each centred on the same point. Snapped
-- to the pixel grid, each texture's edges go to the nearest pixel by its own size, so a 29 unit ring and a
-- 12 unit sign could each round a different way and the sign stood a pixel off the middle. Drawn where they
-- truly lie, they share one middle at any scale. (At a screen's scale a ring's texels seldom fall one to a
-- pixel, so it is filtered either way: little is lost.)
function UI.Concentric(...)
	for i = 1, select("#", ...) do
		local texture = select(i, ...)
		texture:SetSnapToPixelGrid(false)
		texture:SetTexelSnappingBias(0)
	end
end

-- A ring in the look worn, as the head's circle and the column's rows have: the core's dial `ring` units across (a
-- dark face in a ring of the look's metal, its shadow round it), the look's own ring over its rim where the look has
-- one (UI.LookRing, drawn for the density it's shown at), and a frame on its face for what stands in it (over the
-- face, under the rim).
--   UI.Dial(parent, ring) -> f   f.face (the dial), f.inside, f.rim, f.look, f.ring (across), f.inner (the room
--                                 inside the ring's inner line, across), f.across (the dial's art, its shadow too:
--                                 f's size)
-- The dial's art is one file at every size: SPAN, its canvas across a ring; ROOM, the face inside its inner line.
local DIAL = { SPAN = 56 / 46, ROOM = 0.8 }
function UI.Dial(parent, ring)
	local f = CreateFrame("Frame", nil, parent)
	f.ring, f.inner, f.across = ring, ring * DIAL.ROOM, ring * DIAL.SPAN
	f:SetSize(f.across, f.across)
	local face = f:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(face, Shy.MEDIA .. "Dial")
	face:SetAllPoints()
	UI.Tint(face, Theme.skin.metal)
	UI.Concentric(face)
	f.face = face
	f.inside = CreateFrame("Frame", nil, f)
	f.inside:SetAllPoints()
	f.inside:SetFrameLevel(f:GetFrameLevel() + 1)
	f.rim = CreateFrame("Frame", nil, f)
	f.rim:SetAllPoints()
	f.rim:SetFrameLevel(f:GetFrameLevel() + 3)
	f.look = UI.LookRing(face, ring, f.rim)
	return f
end

-- Stands in for a blur, which the client can't do: a tiled, uneven layer of the fill color (or
-- `color`) over a tooltip's fill, so text behind it is broken up. It only adds opacity.
function UI.Frost(texture, color)
	UI.Mipped(texture, UI.FROST, "REPEAT", "REPEAT")
	texture:SetHorizTile(true)
	texture:SetVertTile(true)
	Theme.Tint(texture, color or C.panel, 1)
end

function UI.SetBorder(f, c)
	if f.shyButton then
		f.shyButton.rim = c
		return KeyLook(f)
	end
	if f.shyEdge then
		Theme.Tint(f.shyEdge, c)   -- a panel's edge is a texture file: tint, not paint
		f.shyMetal = c
		-- (the steel look's thin edge, the same: once it is made; a dress tints it as it makes it)
		local edge = f.shyLook and rawget(f.shyLook, "edge")
		if edge then Theme.Tint(edge, c) end
		return
	end
	local color = (f.shyControl and type(c) == "table") and ToneBorder(c) or c
	for _, e in ipairs(f.shyEdges) do Theme.Paint(e, color) end
end

-- A text field (a search box, an input): skinned as any control (UI.Skin), and in a look that keeps the game's art (the
-- native look) the game's own field in place of our fill and edge, as its bags' search box wears it
-- (InputBoxVisualTemplate: common-search-border, its round ends END across), in the game art's color while that is
-- tinted (UI.NativeMetal), as its buttons are. Its states stay with its lens and its words: the game's field shows
-- none. Worn again as the look changes.
--   UI.Field(f)   on a frame UI.Skin has dressed
local FIELD = { END = 8, ATLAS = { "common-search-border-left", "common-search-border-middle", "common-search-border-right" },
	all = setmetatable({}, { __mode = "k" }) }
function FIELD.Wear(f)
	local on = UI.LookGameArt() == true
	local art = f.shyField
	if on and not art then
		art = {}
		for i, atlas in ipairs(FIELD.ATLAS) do
			art[i] = f:CreateTexture(nil, "BACKGROUND", nil, 1)
			art[i]:SetAtlas(atlas)
		end
		art[1]:SetPoint("TOPLEFT")
		art[1]:SetPoint("BOTTOMLEFT")
		art[1]:SetWidth(FIELD.END)
		art[3]:SetPoint("TOPRIGHT")
		art[3]:SetPoint("BOTTOMRIGHT")
		art[3]:SetWidth(FIELD.END)
		art[2]:SetPoint("TOPLEFT", art[1], "TOPRIGHT")
		art[2]:SetPoint("BOTTOMRIGHT", art[3], "BOTTOMLEFT")
		f.shyField = art
	end
	local metal = on and UI.NativeMetal and UI.NativeMetal() or nil
	for _, t in ipairs(art or {}) do
		t:SetShown(on)
		t:SetDesaturated(metal ~= nil)
		t:SetVertexColor(metal and metal[1] or 1, metal and metal[2] or 1, metal and metal[3] or 1)
	end
	f.shyBg:SetShown(not on)
	for _, e in ipairs(f.shyEdges) do e:SetShown(not on) end
end
function UI.Field(f)
	FIELD.all[f] = true
	FIELD.Wear(f)
end
Shy:On("SHY_THEME", function() Shy.EachSeen(FIELD.all, FIELD.Wear) end)

-- point, then tex coords that mirror the bracket art for that corner.
local BRACKETS = {
	{ "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
	{ "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
}
UI.BRACKETS = BRACKETS

-- A cap bar along the top, or flipped along the foot: fixed ends, stretched middle, overhanging by one unit.
local function Cap(f, foot)
	local e = UI.CAP_END / 96
	local v0, v1 = 0, 1
	if foot then v0, v1 = 1, 0 end
	local side, y = foot and "BOTTOM" or "TOP", foot and -1 or 1
	local left = f:CreateTexture(nil, "BORDER", nil, 2)
	left:SetTexCoord(0, e, v0, v1)
	left:SetPoint(side .. "LEFT", -1, y)
	local right = f:CreateTexture(nil, "BORDER", nil, 2)
	right:SetTexCoord(1 - e, 1, v0, v1)
	right:SetPoint(side .. "RIGHT", 1, y)
	local bar = f:CreateTexture(nil, "BORDER", nil, 2)
	bar:SetTexCoord(e, 1 - e, v0, v1)
	bar:SetPoint("TOPLEFT", left, "TOPRIGHT")
	bar:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	for _, t in ipairs({ left, right, bar }) do
		t:SetTexture(UI.CAP)
		Theme.Tint(t, Theme.skin.metal)
	end
	left:SetSize(UI.CAP_END, UI.CAP_H)
	right:SetSize(UI.CAP_END, UI.CAP_H)
	return { left, bar, right }
end

-- The looks
--
-- Every housing that stays on screen during play (UI.Panel or kit:Plate with `hud` or `cap`) and every window
-- (UI.Head, kit:Head, or `window = true`) wears the look the theme names (Theme.Look()); a window's ground follows
-- the Background as a piece's does, its header and frame solid. Menus, hovers and the layout editor's own pieces
-- keep the forged make. A piece standing inside another housing (a window's inner plate, a card docked in a
-- deck) carries no look of its own (`looks = false`, UI.SetLook(frame, false)): one housing, one shade and one
-- halo; a plate whose housing is wider than its own rect fits the look to that (`looks = { to, inset }`).
-- Four looks, all of the family's graphite, each reaching the Background strength its own way:
--   forged   Forged: the family's frame, the beveled steel edge (PanelEdge) with brackets in your color at
--            the corners, the caps and facets a piece has
--   steel    Glass: a pane in the nameplates' thin beveled rim (PlateEdge, its corners a little rounded),
--            the hover's soft shade round it, your color as light in the top edge itself (HoverLight); the
--            fill solved against the shade so the two together reach the strength, so the world shows through
--   clear    Frosted: frosted glass, the world softened behind it (Frost over a thin tint of graphite), the
--            sky in the top of the pane, a slanted band of light across it when it is wide enough (Sheen),
--            a darker foot (the pane's thickness), its cut edge catching the light (Pane); a lighter shade,
--            the same light. A window (solid) keeps the rim and the light: its content is never under glass
--   eclipse  Eclipse: a dark slab with your color behind it: the light gets round its edge (Halo, a bright
--            line hugging the slab and a soft glow dying away on the world, added to it); a deeper fill
--            under a dark hairline (Pane worn black), a lighter shade; no light in the top edge; a matte
--            header strip, its accent line lit with a glow
--   stitched Stitched: worked leather, its own file (Looks/Stitched.lua)
--   riveted  Riveted: a flat plate of brushed steel riveted along its seams. Metal reads as metal by sheen over
--            most of it, not by a highlight on a dark plate: the fill leans to steel (UI.LookFill), the soft light
--            it reflects lies over nearly all of it (MetalSheen, stretched to the plate, brightest in a band across
--            the brushing), the grooves run one way (Brushed, faint and dark everywhere; BrushedLit, light, masked
--            by the sheen so the grooves show where the light is). Its edge a hairline bevel (MetalEdge), rows of
--            low rivets SEW in from it all round, one at each corner and the rest about PERIOD apart (Rivet, each
--            drawn for its size on screen and laid on whole pixels, so all are alike), each only lightening and
--            darkening the plate. A lighter shade; a darker foot on screen. The
--            strip a darker band of the plate, the sheen through it; the accent line as it is, a painted stripe
-- The title strip and the accent line stay in every look (Frosted etches the line lighter, Eclipse lights it
-- with a glow; a look of its own file lays its own). Every dressed housing is dressed again on SHY_THEME when the look changed; one made with `look`
-- in its opts keeps that look (a sample). The slots every icon stands in (Shy.Slot) and the bars' fill
-- (Skin.HATCH) follow the look too. No look moves a thing: the gaps pieces keep, their insets and their
-- rows are the same in every look (the eclipse's glow dies away under its neighbours).
--   UI.LOOK_NAMES / UI.LOOK_WORDS / UI.LOOK_SHORT   a look's name, its sentence and its few words
--   UI.GroundAlpha(look, h)        how dense the ground is in that look at the Background (its `density`, UI.LookKind)
--   UI.LookGround(look, a, h)      the same at Background `a`; UI.LookAlpha(look, a, h): a shaded piece's fill for it
--   UI.LookFillAlpha(h, a)         a housing's fill: solved against its shade while that shows, else the ground itself
--   UI.SetLook(frame, look)        dress a UI.Panel in a look (nil: the theme's again; false: none, an inner piece)
--   UI.SetAccent(frame, color)     its look's parts in your color wear `color` instead, for what the piece means (a
--                                  yell's red on a chat bubble); nil: the theme's again
--   UI.SetWash(frame, color, alpha)   a wash of a meaning color over the whole piece, content and all (nil: none)
--   UI.LookTail(h), UI.LookEdges(h)   a tail off its foot in the look's own make; the regions drawing its edge
--   UI.LookCard(parent, w, look, opts)   a card showing a housing in that look over a scene (setup, the hub)
--   UI.LookArt                     the files and measures, for whoever draws a housing as a picture
--   UI.LookBuild / UI.LookDress    the regions and their dressing, for Shy.Skin's plates
--   UI.LookContent(h, keep)        where a housing's content stands: a look with a well sinks it there
--   UI.LookHold(h, per)            where a content placed in it stands: inside the frame's art, clear of its corners
--   UI.LookSunk(h)                 the shadow such a content sinks under: depth, dark, tight depth, tight dark
--   UI.LookLine(owner, line, look, strip)   a header's line by look (the eclipse's flare); an inner piece's too
-- More looks live in files of their own (Looks/*.lua), each registered with UI.LookKind (its comment lists the
-- fields) and worn like these; what they share:
--   UI.LookSeed(h, salt)           a housing's own pair 0 to 1 (where a tiling sheet starts on it)
--   UI.LookPool(h, name, layer, sub)   regions laid as many as its size calls for (:Get(i), :Done(used))
--   UI.LookPixel(h), UI.LookStamp(h, t, x, y, size, per, right, bottom)   art drawn a texel a pixel, on whole pixels
--   UI.LookAccent(h or owner)      the accent to tint with (a sample's own, else the theme's)
--   UI.LookOption(h or owner, key, look)   an option as it wears it (a sample's own, else Theme.LookOption): a look
--                                  reads every option through this, and dresses only its own housing's regions
--   UI.LookFace(h, under, behind)  a housing over its content lays its face (and any a look makes later) under it,
--                                  and what lies behind it (its shade, its halo) on `behind`
--   UI.LookZones(h, head, foot), UI.LookContent(h, keep), UI.LookFoot(h, info), UI.LookOwnsFoot(h)
--   UI.LookOptions(parent, opts)   a look's options as controls (Theme.LookOption keeps them)
--   UI.LookUnder(region)           a kind's region moved under a game window's own art
-- Every header is made of the same parts, whoever draws it (UI.Panel, UI.Head, a kit's plate or kit:Head):
--   UI.HeadLine(owner, under)      the accent line, the one make (UI.LINE fitted to the pixel: UI.LineFit)
--   UI.LineAlpha(line, a)          the alpha it is held at through every repaint (never line:SetAlpha)
--   UI.LineMark(owner, line, c)    a lit stretch of it (an open tab); kit:Mark on a game frame
--   UI.TitleText(parent, t, size)  a header's words in the title font; UI.HEAD's sizes
--   UI.OnHead(region, point, house, side, x)   placed on a header's middle (UI.HEAD_MID on a console piece)
--   UI.HeadRail.Pack(house, pack, kit)   a skinned game window's title strip: the × and pack.leading stood on
--                           UI.HeadStripMid, packed right to left from UI.HeadCloseRight (inside the look's
--                           border, UI.LookBorder), each UI.HEAD's `apart` from the one before.
--   UI.LookBorder(look or housing)   the look's border: left, top, right, bottom its frame's inner face stands in
--   UI.HeadLeft(house, size), UI.HeadCloseRight(house, size)   where a header's words begin and its × stands
--   UI.PanelHead(f, shown)         a panel's header put away whole, or shown (a piece docked under another's)
--   UI.FillSwatch / UI.SlotSwatch  a bar's fill, two slots, at true size: a pick seen before it is made

-- The looks' ids are older than their names: `steel` is Glass (a pane in a thin steel rim), `clear` is Frosted.
-- Every look's name, sentence and few words, by key: each look's own (UI.LOOK_BUILT, UI.LookKind), gathered here.
UI.LOOK_NAMES, UI.LOOK_WORDS, UI.LOOK_SHORT = {}, {}, {}

local LOOK = {
	EDGE = Shy.MEDIA .. "PlateEdge", PANE = Shy.MEDIA .. "Pane", HALO = Shy.MEDIA .. "Halo",
	SHADE = Shy.MEDIA .. "HoverShade", LIGHT = Shy.MEDIA .. "HoverLight", SHEEN = Shy.MEDIA .. "Sheen",
	EDGE_SLICE = 4,                    -- PlateEdge's and Pane's nine slice
	-- Every nine slice the looks wear is its two margins and this sliver between, each way: the game shrinks a nine
	-- slice's margins whenever its region is smaller than its file, so a file drawn larger squeezed its border on a
	-- short piece (a piece folded to its header stood wider, its border thicker). UI.LookLeast: how small a piece
	-- a part draws true on.
	SLIVER = 2,
	FILL_IN = 2,                       -- the fill is set this far in, under the edge's band
	-- A content placed in a housing (a map, a picture) stands HOLD in from where the frame's art ends (UI.LookHold), and
	-- sinks under a shadow SUNK[1] deep at its edge, SUNK[2] dark there, and a tight one SUNK[3] deep, SUNK[4] dark.
	HOLD = 2, SUNK = { 7, 0.34, 2, 0.3 },
	-- Halo reaches this far past the piece, at HALO_A; its nine slice. Pieces sit a seam apart, so a glow or a shade
	-- that reached far lay over the next piece.
	HALO_REACH = 12, HALO_SLICE = 20, HALO_A = 0.5,
	SHADE_SLICE = 28, SHADE_REACH = 14, SHADE_DROP = 2,   -- HoverShade's slice; it reaches this far past the piece, dropped a little
	SHADE_MID = 0.5,                   -- how dark the shade is under the whole piece: the steel fill is solved against it
	LIGHT_H = 12, LIGHT_IN = 4,        -- HoverLight's height; it stops this short of each end
	-- The light along the seam over a typing row (a chat window's edit box): its top row the lit seam, a glow
	-- under it, easing away to nothing at its right end. A texel a unit; tinted with the channel's color.
	SEAM = Shy.MEDIA .. "SeamLight", SEAM_H = 12,
	REST = 0.6,                        -- the light's strength at rest
	-- Clear: the shade under the pane is lighter (glass casts less); its ground is `ground[1]` dense at no Background
	-- and `ground[2]` more at full; the sky lies in the top of the pane (white, `sky` at the top edge, gone `down` of
	-- the height down); the band of light crosses it from `at` of its width when there is room; the foot is darker,
	-- `footH` tall at most.
	CLEAR = { shade = 0.7, ground = { 0.35, 0.55 }, sky = 0.16, down = 0.45, sheen = 0.08, at = 0.22, wide = 1.6, band = { 0.19, 0.56 }, foot = 0.30, footH = 10, frost = 0.5 },
	-- A glass look's window: it lets through `clear` of what its ground would (so text behind fades to a ghost), and
	-- the glaze over its fill is the panel's color lifted `lift` toward white and `lean` toward your color.
	GLAZE = { clear = 0.25, lift = 0.10, lean = 0.10 },
	-- Eclipse: the shade under the slab (the light has something dark to fall on); the fill set in under the hairline.
	ECLIPSE = { shade = 0.8, inset = 1 },
	-- A button's face of hide: the grain (a texel a unit, tiled), unless its make names its own face.
	GRAIN = Shy.MEDIA .. "Grain",
	-- Riveted: the edge (a nine slice, a texel a unit), the brushing (a texel a unit, tiled), the sheen (stretched),
	-- the rivet (RIVET: a cell for each size in pixels from RIVET_CELLS.least to .most, left to right a texel
	-- apart; four rows of them, most + 1 apart: the rivet's middle on texel S // 2 of cell S, on its left edge,
	-- on its top edge, on both; the file w x h).
	METAL_EDGE = Shy.MEDIA .. "MetalEdge", METAL_EDGE_SLICE = 4, BRUSHED = Shy.MEDIA .. "Brushed", BRUSHED_LIT = Shy.MEDIA .. "BrushedLit",
	METAL_SHEEN = Shy.MEDIA .. "MetalSheen", RIVET = Shy.MEDIA .. "Rivet", RIVET_CELLS = { least = 4, most = 24, w = 314, h = 99 },
	-- Its shade, lighter (a flat plate casts little); the fill set in under the edge's dark line; a rivet's middle
	-- SEW in from the edge (or, round a content sunk in a well, half way between the edge's bevel, EDGE in, and the
	-- well), the rivets about PERIOD apart, a rivet's cell ROW across, none on a piece under LEAST; the sheen's
	-- strength on screen and in a window (SOLID of it), the lit grooves', the foot's dark.
	RIVETED = { shade = 0.6, inset = 1, sew = 4.5, edge = 2, period = 24, row = 6, least = 24, sheen = 0.85, solid = 0.7, lit = 1, foot = 0.5 },
	-- A content well's edge (a nine slice, a texel a unit), and a head's line worn as a trim of metal (tiling across):
	-- see UI.LOOK_ZONES.
	METAL_WELL = Shy.MEDIA .. "MetalWell", WELL_SLICE = 4, METAL_TRIM = Shy.MEDIA .. "MetalTrim",
}
UI.LookArt = LOOK
-- The ground behind what every window and piece holds: one density by look (its `density`, UI.LookKind), and these
-- shares of it.
--   through   a look's own art over the ground shows at a ^ through (its `through` says otherwise)
--   track     a bar's empty part lays this much of the ground over it (a look's `track` says otherwise)
--   glaze     an empty slot's well on a see-through piece never goes clearer than this
--   focus     the ground of Edit Mode's frame round the piece in hand
--   read      the least ground behind a housing read at a glance over the world (UI.Panel's and kit:Plate's `read`:
--             the loot window, a loot roll), in every look and at every Background
UI.GROUND = { through = 0.5, track = 0.5, glaze = 0.35, focus = 0.9, read = 0.85 }
-- The zones of a housing: its head (from its top edge down to where the title strip's line is), its content (from
-- there down to its foot) and its foot (a band along the bottom some pieces have: chat's typing row). A look may
-- wear each its own way; one that names no zones wears the housing whole. The housing knows its head and foot
-- (h.zoneHead, h.zoneFoot: UI.Panel and kit:Plate set the head from their title strip, an owner sets the rest through
-- UI.LookZones); a housing with no head has no zones, unless its owner says where its content stands
-- (UI.LookContent: the console's buttons): then that content is sunk, GAP round it, and the plate is a rim.
--   trim   the head's accent line worn as a trim of metal anodized in your color (art: lit along its top, darker
--          toward its foot, faintly brushed; tinted): the head itself stays the plate's, the color only in the line
--   well   the content sunk below the plate: a darker fill (color at alpha, following the strength on screen) under
--          an inset bevel (art, its slice), IN in from the sides and the foot, flush under the head: hairlines in
--          the margin a piece already keeps, so nothing moves. A look's own furniture keeps out of the well (the
--          riveted look's rivets stand only along the head, and along the foot when it is tall enough for them)
--   footWell  the foot band sunk the same way (color, alpha, solid, art, slice, IN): from IN over the bottom edge up
--          to a seam under the content's well, IN in from the sides
UI.LOOK_ZONES = {}   -- each look's own `zones`, gathered by key
-- Every region of the looks other than the forged make's (UI.LookBuild), by name: what a kit records and a fade
-- fades. The rivets are made as a housing's size calls for them (h.rivets, recorded as they are made): a fade
-- takes them with the rest from UI.LookParts(h).
UI.LOOK_PARTS = { "shade", "halo", "edge", "pane", "frost", "glaze", "sky", "sheen", "foot", "light",
	"brushed", "plateSheen", "brushedLit", "metalEdge",
	"wellFill", "well", "rimTop", "rimBottom", "rimLeft", "rimRight", "footFill", "footWell" }
-- The parts that lie over the whole of a housing's face, not its edge (the riveted plate's brushing and sheen, a
-- well's dark; a look of its own file adds its own). A housing standing over its content (a map's border frame over the map)
-- lays them on a frame under the content instead; h.litMask goes with brushedLit, which it masks.
UI.LOOK_FACE = { "glaze", "brushed", "plateSheen", "brushedLit", "wellFill" }
-- The parts that lie behind a housing, on the world round it (the shade, the halo; a look of its own file adds its
-- own). A housing standing over its content lays them on a frame of their own under it, never over the content.
UI.LOOK_BEHIND = { "halo", "shade" }
local DARK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }
local looked = setmetatable({}, { __mode = "k" })   -- housing -> function dressing it in the theme's look again

-- A look's `density` that lets `clear` of the world through at no Background and closes toward full as `power`
-- says: 1 - clear * (1 - a) ^ power.
function UI.LookDense(clear, power)
	return function(a) return 1 - clear * (1 - a) ^ power end
end

-- The glaze's tint: the panel's color, a little lighter and a little in your color (milky glass).
function UI.GlazeColor()
	local p, G = C.panel, LOOK.GLAZE
	local r, g, b = Blend(p[1], p[2], p[3], 1, 1, 1, G.lift)
	local ar, ag, ab = Theme.Accent()
	return Blend(r, g, b, ar, ag, ab, G.lean)
end

-- The built-in looks, each described as a look of its own file describes itself (UI.LookKind's fields), so the UI
-- asks every look the same questions (UI.LookMeta, UI.LookSays) and never goes by a look's name. Their regions are
-- the core's shared ones (UI.LOOK_PARTS), made on every housing.
do
	local CL, EC, RV = LOOK.CLEAR, LOOK.ECLIPSE, LOOK.RIVETED
	local function Ring(name, spec)
		return function() return UI.LookRingFiles(Shy.MEDIA .. "Ring" .. name, spec) end
	end
	UI.LOOK_BUILT = {
		forged = {
			name = "Forged", words = "A beveled steel frame with brackets in your color at its corners.", short = "A bracketed steel frame",
			forged = true, crisp = true, border = LOOK.FILL_IN, inset = 0, shade = false, keyShade = 1,
			strip = function(r, g, b, a) return r, g, b, a, true end,
			bar = "hatch", ground = "forged", slot = "bevel", ring = Ring("Forged", { grey = true, fine = true }),
			edgeRim = { lines = { { 2, 0, true } }, corners = "bracket" },
			-- A groove in the steel, the menu's rule on end.
			divider = { lines = { { 0, "dark", 0.55 }, { 1, "text", 0.16 } } },
		},
		steel = {
			name = "Glass", words = "A pane of glass in a thin steel rim, lit along the top in your color.", short = "Glass in a steel rim",
			crisp = true, border = LOOK.FILL_IN, inside = 3, strength = 70,
			-- (The pane is as dense as the Background: its shade alone is half that, so it is never clearer.)
			density = function(a) return max(a, LOOK.SHADE_MID) end,
			window = LOOK.GLAZE.clear,
			strip = function(r, g, b, a) return r, g, b, a * STRIP_GLASS, true end,
			toneBorder = function(r, g, b)
				local m = Theme.skin.metal
				return Blend(r, g, b, m[1], m[2], m[3], 0.3)
			end,
			parts = { edge = true, light = true, glaze = "window" },
			bar = "glass", ground = "glass", slot = "hairline",
			ring = Ring("Glass", { grey = true, key = true, light = true, glow = 0.5, fine = true }),
			edgeRim = { lines = { { 1, 0, true } }, lights = true },
			-- A hairline of its steel rim.
			divider = { lines = { { 0, "metal", 0.45 } }, fade = 0.45 },
		},
		clear = {
			name = "Frosted", words = "Frosted glass that softens the world behind it.", short = "Frosted glass",
			crisp = true, border = LOOK.FILL_IN, strength = 66, shade = CL.shade, lineAlpha = 0.6,
			density = function(a) return CL.ground[1] + CL.ground[2] * a end,
			window = LOOK.GLAZE.clear,
			strip = function() return STRIP_FROST[1], STRIP_FROST[2], STRIP_FROST[3], STRIP_FROST[4], false end,
			toneFill = function(r, g, b) return Blend(r, g, b, 1, 1, 1, 0.08) end,
			toneBorder = function(r, g, b) return Blend(r, g, b, 1, 1, 1, 0.22) end,
			-- (The frost, sky, sheen and foot are a piece's. A window wears the smooth glaze instead, under its content.)
			parts = { pane = true, light = true, frost = "screen", sky = "piece", sheen = "piece", foot = "piece", glaze = "window" },
			bar = "frosted", ground = "frost", slot = "etched", ring = Ring("Frosted", { key = true, fine = true }),
			edgeRim = { lines = { { 1, 0, false, tone = { 1, 1, 1, 0.6 } }, { 1, 2, true } } },
			-- Etched into the frost: the cut catching the light, its shadow beside it.
			divider = { lines = { { 0, "light", 0.24 }, { 1, "dark", 0.18 } } },
		},
		eclipse = {
			name = "Eclipse", words = "A dark slab with your color glowing around its edge.", short = "A dark slab, lit from behind",
			crisp = true, border = EC.inset, inside = 2, inset = EC.inset, strength = 65, shade = EC.shade, keyShade = 0,
			density = UI.LookDense(0.6, 2),
			strip = function(_, _, _, a) return SLAB[1], SLAB[2], SLAB[3], a, false end,
			toneFill = function(r, g, b) return Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], SLAB_TONE) end,
			toneBorder = function(r, g, b)
				local ar, ag, ab = Theme.Accent()
				return Blend(r, g, b, ar, ag, ab, 0.35)
			end,
			parts = { halo = true, pane = true }, pane = DARK, flare = true,
			bar = "backlit", ground = "obsidian", slot = "dark",
			ring = Ring("Eclipse", { key = true, light = true, glow = 0.45, fine = true }),
			edgeRim = { lines = { { 1, 0, true }, { 1, 1, false, tone = { 0, 0, 0, 0.5 } } }, halo = true, glow = 0.75 },
			-- The slab's dark hairline, your light getting round it.
			divider = { lines = { { -1, "accent", 0.16 }, { 0, "dark", 0.8 }, { 1, "accent", 0.16 } }, fade = 0.45 },
		},
		riveted = {
			name = "Riveted", words = "A plate of brushed steel, riveted along its seams.", short = "Riveted brushed steel",
			crisp = true, border = RV.inset, inside = 2, inset = RV.inset, strength = 78, shade = RV.shade,
			density = UI.LookDense(0.7, 2),
			strip = function(_, _, _, a) return STRIP_STEEL[1], STRIP_STEEL[2], STRIP_STEEL[3], a * STRIP_STEEL_A, false end,
			fill = function(r, g, b, a)
				r, g, b = Blend(r, g, b, STEEL[1], STEEL[2], STEEL[3], STEEL_TONE)
				return r, g, b, a
			end,
			toneFill = function(r, g, b) return Blend(r, g, b, STEEL[1], STEEL[2], STEEL[3], STEEL_TONE * 0.6) end,
			zones = { trim = LOOK.METAL_TRIM, well = { color = { 0.035, 0.037, 0.042 }, alpha = 0.62, solid = 0.62, art = LOOK.METAL_WELL, slice = LOOK.WELL_SLICE, IN = 3, GAP = 1 } },
			parts = { brushed = true, plateSheen = true, brushedLit = true, metalEdge = true, foot = "piece" },
			footAlpha = RV.foot, rivets = true,
			bar = "machined", ground = "brushed", slot = "riveted", ring = Ring("Riveted", { fine = true }),
			-- A seam between two plates: its dark gap, the next plate's edge catching the light.
			divider = { lines = { { 0, { 0.02, 0.022, 0.026 }, 0.7 }, { 1, "metal", 0.4 } } },
			edgeRim = { lines = { { 1, 0, false, tone = function()
				local m = Shy.Skin.colors.metal
				return m[1], m[2], m[3], 0.9
			end }, { 1, 1, true } }, corners = "rivet" },
		},
	}
	for key, def in pairs(UI.LOOK_BUILT) do
		UI.LOOK_NAMES[key], UI.LOOK_WORDS[key], UI.LOOK_SHORT[key] = def.name, def.words, def.short
		UI.LOOK_ZONES[key] = def.zones
	end
end

-- What a look says of itself: its own file's description (UI.LookKind), or a built-in look's (UI.LOOK_BUILT); nil for
-- no such look. UI.LookSays(key, look): one thing it says, of the look worn when none is named.
function UI.LookMeta(look)
	return KINDS[look] or UI.LOOK_BUILT[look]
end
function UI.LookSays(key, look)
	local m = UI.LookMeta(look or Theme.Look())
	return m and m[key]
end

-- Whether a housing shows one of the core's shared regions (UI.LOOK_PARTS) in the look it wears: its `parts` say so,
-- "piece" only on one the world shows through (not a window, whose housing may stand over its content), "screen"
-- only on such a piece that isn't a window at all (a glazed window wears none), "window" only on a window.
function UI.LookWindow(h)
	return h ~= nil and not h.tip and h.owner ~= nil and h.owner.shyWindow == true
end
function UI.LookShows(h, part)
	local parts = UI.LookSays("parts", h.look)
	local on = parts and parts[part]
	if on == true then return true end
	if on == "piece" then return not h.solid end
	if on == "screen" then return not h.solid and not UI.LookWindow(h) end
	return on == "window" and UI.LookWindow(h)
end

-- A look of its own file (Looks/*.lua), registered once at load. Every field is optional but `name`:
--   name, words, short     its name, sentence and few words (UI.LOOK_NAMES, LOOK_WORDS, LOOK_SHORT)
--   zones                  its UI.LOOK_ZONES entry: trim, well, footWell (the zones above)
--   options                its options (Theme.AddLook): { key, label, kind = "choice" | "switch" | "slider",
--                          choices = { { value, text, item } } | min, max, step, default, desc }, read with
--                          Theme.LookOption (a choice's item: a game item's ID, its icon shown beside the choice)
--   density(a, h)          the ground behind what a housing holds at Background `a`: how dense it is on screen, 0 to 1,
--                          its shade and its fill together (none: `a`). The one source of every ground's opacity: a
--                          piece showing its shade solves its fill against it (UI.LookAlpha), any other ground is
--                          painted at it (UI.LookGround, UI.GroundAlpha). Still showing at Theme.LEAST, the least
--                          the Background goes to. h only as h.tip (a hover) and h.cap (a housing
--                          on screen): the answer is kept by those (UI.LookDense makes the usual curve)
--   window                 how much of that a window lets through (none: all of it): a glass look's windows are
--                          denser than its pieces, so text behind them fades to a ghost (LOOK.GLAZE.clear)
--   shade                  the shared shade's alpha under a piece on screen (false: none): it lays SHADE_MID of it over
--                          the piece, that much of the density the shade carries; inset the fill's inset
--   through(a)             how strongly its own art over the ground (a grain, a sky, boards) shows at Background `a`
--                          (UI.LookThrough; none: a ^ UI.GROUND.through)
--   fill(r, g, b, a, h)    the fill's color (UI.LookFill); strip(r, g, b, a, h) -> r, g, b, a, gloss (UI.LookStrip);
--                          h the housing when there is one (its accent, UI.LookAccent)
--   toneFill(r, g, b), toneBorder(r, g, b)   a control's fill and edge (UI.Skin)
--   track                  how much of the ground a bar's empty part lays over it (Kit:Track's ground; none:
--                          UI.GROUND.track)
--   surface               { file, alpha, color }: the face a plaque, a card or a nameplate wears in it, for a look
--                          whose buttons lay their face in their own pieces (UI.LookMaterial)
--   miniArt() -> { rim, rimSlice, band, out, run, join, sides = { Top, Foot, Left, Right } }   its mini border (h.mini:
--                          the look's own smaller, simpler make, worn by `mini` housings: UI.Panel's and kit:Plate's
--                          `mini = true`) as files, for a piece that can't wear a housing (a nameplate): the rim's nine
--                          slice, and each side's run BAND across, OUT past the edge, RUN long (tiling), running JOIN on
--                          past each corner (<file>Key what of it is in your color); a look whose border is its rim alone
--                          (a bezel) names no sides. `face`: what lies over the piece's face, in layers laid by its size
--                          (each { file, tile = units a side (none: stretched), alpha, accent = in your color, add =
--                          added, at = { u, v } where it starts in the tile }): a look whose face is its own (a sky)
--   ring(size, tpu) -> { file, key, light, span, glow }   its border round a circle `size` across (UI.LookRing): the art,
--                          what of it is in your color, its light (added, your color lifted `glow` toward white), laid
--                          `span` across on the circle's middle. `tpu`: the texels a unit wanted (none: the HUD's two; 1
--                          on a nameplate, which is shown at about a pixel a unit and an addon's picture has no smaller
--                          copies to shrink to); a look with one set only gives that
--   margin                 how far its border stands out past a piece's edge (UI.LookMargin), in units: what stands
--                          beside the piece (a nameplate's name, a line of words over a bar) keeps that clear. A
--                          number, or margin(mini, x) -> number: mini for its mini border, x the piece when there is
--                          one (its own options). None: its border lies inside the edge
--   rims                   false: no band round a placed content's well (UI.LookContent; drawn in the strip's color)
--   band(h)                the title bar it lays a window's head on (UI.HeadBand), or nil
--   folded(h)              the least height of a window's header plate while it is folded, or nil: its header's own
--                          (a frame that hangs something under its bar, the native look's portrait)
--   titleText(h)           the words it says a window's name in on that bar (UI.TitleWords), nil while the head's own
--                          stand
--   undress(h)             a housing leaves it for another look: give back what it changed of the window's own (its
--                          head's words, its × moved)
--   unfilled(h)            true: the housing's fill is put away, the look laying the whole ground itself (the native
--                          look's windows: the game's own background inside the game's own frame)
--   bar, slot              the bars' fill and the slots' finish it wears ("auto" picks)
--   gilt                   how far a gilt slot follows your color (Theme.Gilt's lean: 1 unless told, 0 keeps the gold)
--   strength, wells       the Background strength and the Icon wells (percents) it is at its best at: a preset in
--                          it puts them on as it goes on (Theme.BestStrength, Theme.BestWells)
--   ground                 its slots' well, under whatever finish frames them (a key of Shy.Slot.GROUNDS)
--   build(h, kit)          its regions on a housing, made the first time the housing is dressed in it: kit.Reg(name,
--                          region) records one (on h[name]; shown, hidden and faded with the look), kit.Out(region,
--                          out, drop) fits one to the housing `out` past its edges, kit.owner, kit.to, kit.inset
--   dress(h, p)            the housing dressed in it (p as UI.LookDress's): show and paint its regions. In any other
--                          look every region it recorded, and its pools', is hidden
--   fit(h, g)              laid out by size while it is worn and the housing shown, only when what it goes by
--                          changed (UI.LookFit; h.dressed counts its dresses, for what a fit sets once a dress):
--                          g = { w, tall, per, head, foot,
--                          inset, to, sunk, cleared (its content stands clear of `content`: a window's body,
--                          UI.Body; lay work inside the edge only then), well = { l, t, r, b } (units in from the
--                          plate) or nil, rim = { pixels
--                          each side } or nil, content, footInfo (UI.LookFoot), title (UI.LookTitle: the head's
--                          title words, or nil), titleOwn (they're ours to ink), texel (units a texel of its edge's
--                          art is drawn at: its `crisp`) }; again when the UI's scale changes or the title's words
--                          change. Lay what runs along the frame with UI.LookBox, on whole pixels
--   crisp                  its frame is its edge's nine slice, laid with kit.Out (Kin.Lay): drawn on whole pixels at
--                          every scale (UI.Crisp), and its border, inside and the work its fit lays along the frame
--                          measured in that art's texels (UI.LookBorder, g.texel). A look whose frame is other art
--                          (a garden, the game's own) leaves it out: its nine slices are drawn crisp all the same
--   line(owner, line, strip) -> regions   what it lays over a header's line, made once a line, shown with the line
--                          while it is worn; lineAlpha the line's own alpha under them (0: put away). A region marked
--                          shyUnder lies under the head's words (the head's own material, over its strip): it stays
--                          on the piece when the line is stood over a window's frames (UI.LineOver). A second return,
--                          lay(): lays them again in the look's options as they are now, once a theme change
--   title(fontString, on)  a header's words dressed in it (on), or given back (on false: the core's ink is put back)
--   titleInk() -> r, g, b  the ink that reads on the ground it sets a title off on (UI.TitleInk: words it doesn't letter)
--   face                   names of its regions and pools that lie over the face (UI.LOOK_FACE): a housing standing
--                          over its content (the world map's border) lays them under that content (UI.LookFace),
--                          with any mask they are cut by (h.faceMasks)
--   edge                   names of the rest: on its edge, its head or its foot band. Every region and pool a look
--                          lays is named in one or the other (a test holds every look to it)
--   corners                its corner accents, what stands at a corner and could be left off it: { TL = { names },
--                          TR =, BL =, BR = }. A corner standing against another piece wears none (UI.Meet), so
--                          pieces side by side keep the corners of their whole shape alone. A look that sizes
--                          them by the piece asks UI.Meet.Reach for the side to go by, and sets h.noCorners in
--                          its fit on a piece it gives none of its frame (one that carries no outline on)
--   sides                  what it lays along each side over its rim, which a side can do without: { T = { names },
--                          B =, L =, R = }. Two pieces side on side wear none down the join (UI.Meet): each
--                          leaves its own off, a long side with a small piece against it alone keeping its
--   behind                 those of its edge's that lie behind the piece, on the world round it (a halo,
--                          UI.LOOK_BEHIND): a housing standing over its content lays them under it (UI.LookFace)
--   text                   its own text effect (a Theme.TEXTS key), worn while the player picks none
--   scroll(area, thumb, track, on)   a scroll area's bar dressed its way (on), or given back (on false): it lays
--                          its own regions round the thumb and the track, keeps them shown as those are, and puts
--                          away what it doesn't wear (the track's alpha); the core keeps the bar's moving parts
--   content                how much further in than the family's own margins a window lays its content, so it
--                          stands clear of the look's work (UI.LookContentIn: a number, a table of four, or a
--                          function(housing))
--   border                 how far in from the piece's edge the frame's inner face stands (UI.LookBorder: a
--                          number for all four sides, { left, top, right, bottom }, or function(housing) for a
--                          frame that sizes itself: Heritage's Frame option). A header's icon and title nest
--                          inside its left, its controls inside its right, native and custom alike; content
--                          on screen inside the widest (UI.LookFillIn). A built-in look's is in UI.LOOK_BUILT.
--   inside                 where its frame's art ends on each side, when that is further in than its border: what is
--                          laid over a housing (a head's alarm, a bar's fill) stands flush there (UI.LookInside: a
--                          number, a table of four, or function(housing)). A built-in look's is in UI.LOOK_BUILT
--   holds                  how far in from where its frame's art ends a content its owner places stands (a map, a
--                          picture: UI.LookHold): a number, or function(housing). None said, LOOK.HOLD
--   reach                  where its frame's art visibly ends, when its border keeps a gap past that (UI.LookReach): a
--                          number, a table of four, or function(housing). None said, its inside
--   flush                  where its frame's art stands over what the housing holds (its owner's shyLineOver): how
--                          far in content that sits flush stands, its edge under the art (UI.LookHold): a number, a
--                          table of four, or function(housing). None said, it stands clear by `holds`
--   sunk                   the shadow such a content sinks under at its edges (UI.LookSunk): { depth, dark, tight
--                          depth, tight dark }, or false for none. None said, LOOK.SUNK
--   under                  how far a fill may run on under its frame, where the frame stands over what the housing
--                          holds (its owner's shyLineOver): a number, a table of four, or function(housing). None
--                          said, a fill stops at its inside (UI.LookBed)
--   out                   how far past the piece's edge the frame is drawn (UI.LookOut: a number, or
--                          function(housing)); none said, it keeps inside the edge
--   gameArt                the game's own art stays where the game draws it while it is worn (UI.LookGameArt): the
--                          gryphons and the bands behind the action bars and the micro menu
--   metal                  { r, g, b } or function() -> it: the metal our rings, dials and frames wear in it (UI.LookMetal,
--                          Theme's skin.metal), where the theme's steel would stand apart from the look's own
--   unlit                  no light of your color on our pieces while it is worn (UI.LookLight: a plaque's top, a
--                          dial's beam): the game lights none of its own
--   letters                { object, title = { r, g, b }, under = { r, g, b } }: how it letters the words on our pieces
--                          at the top of the screen (UI.LookLetters): the game's font object's face at the piece's own
--                          size, a title's ink and the line's under it, where the theme's would stand apart
--   floor(t, to, inset)    lays the ground our plaques' words stand on over `to`, `inset` in (UI.LookFloor): the rock of
--                          the game's own windows
--   inks                   { head = { r, g, b } }: the ink our headings and names wear in it (UI.LookInks, Theme's
--                          ui.head), where the theme's would stand apart from the look's own lettering
--   key                    its buttons' make (UI.KEY_MAKES): a built-in look's; a look of its own file sets
--                          UI.KEY_MAKES[key] beside its kind
--   forged                 it wears the forged make: its edge, brackets, caps and facets, its brackets its corners
--   parts                  the core's shared regions it shows (UI.LOOK_PARTS: halo, edge, pane...), by name: true on
--                          every housing, "piece" on one the world shows through only, "window" on a window only
--                          (UI.LookShows); pane the pane's
--                          tint, footAlpha the foot's
--   flare                  its header line flares from its middle; rivets: rivets along its seams
--   keyShade               the shade under a key in it (UI.LookMaterial), where it isn't its `shade`
--   accentLines            false: no accent lines of ours in it (a header's line, a tab's mark, the brand's lines)
--   foot                   { fill, fillA, rule, ruleA }: a window's foot band its own way (UI.PaintFoot)
--   names                  how many points larger unit frames draw names in it (Theme.NameBoost; none: 1)
--   titleBar               its windows say their name in a title bar and hold the family's mark in a portrait: a
--                          window's own heading and mark over its words stand down
--   chrome() -> metal      the game's own windows keep the game's chrome in it, in this metal ("bronze", "silver")
--   chromeColors           { [metal] = { metal, edge, glyph, lit, idle, strip } }: the game's chrome in each metal `chrome`
--                          names, for our pieces standing in its place (the minimap's rim and tools)
--   caption                the talk stage names who speaks on a caption plaque
--   edgeRim                the screen edge's rim in it (ShyCore's Edge): { lines = { { width, inset, colored, tone =
--                          { r, g, b, a } or function }, ... }, lights (the hover's light along top and foot), corners
--                          ("bracket", "rivet"), halo (the corners' glow at the halo's size), glow (its strength) }.
--                          None: the forged look's
--   divider                the line between two things side by side on one line, its own way (UI.Divider: lines,
--                          tall, fade, dash). None: the family's groove
function UI.LookKind(key, def)
	KINDS[key] = def
	UI.LOOK_NAMES[key], UI.LOOK_WORDS[key], UI.LOOK_SHORT[key] = def.name, def.words or "", def.short or def.name
	UI.LOOK_ZONES[key] = def.zones
	for _, name in ipairs(def.face or {}) do UI.LOOK_FACE[#UI.LOOK_FACE + 1] = name end
	for _, name in ipairs(def.behind or {}) do UI.LOOK_BEHIND[#UI.LOOK_BEHIND + 1] = name end
	Theme.AddLook(key, def.options)
	Theme.SetLookText(key, def.text)   -- its own text effect, worn while none is picked
	return def
end

-- Whether a look keeps the game's own art (its kind's `gameArt`): the worn one when none is named.
function UI.LookGameArt(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.gameArt == true
end

-- A part kept as Forever's or ours (a plate's border, a frame's bars) as it is worn: "look" follows the look, the
-- game's ("game") while it wears the game's art, else ours (`ours`, "theme" unless told). Any other pick stands.
function UI.LookPart(value, ours)
	if value ~= "look" then return value end
	return UI.LookGameArt() and "game" or ours or "theme"
end

-- Whether a look lights nothing of ours in your color (its kind's `unlit`): the worn one when none is named.
function UI.LookUnlit(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.unlit == true
end

-- A light of your color on one of our pieces (a plaque's top, a dial's beam), registered once: put away while an unlit
-- look is worn, whatever its owner shows or hides; back as its owner last wanted it once another look is.
--   UI.LookLight(texture) -> texture
do
	local wanted = setmetatable({}, { __mode = "k" })   -- texture -> shown, as its owner last asked
	local busy = false
	local function Keep(t)
		if busy then return end
		wanted[t] = t:IsShown() and true or false
		if wanted[t] and UI.LookUnlit() then
			busy = true
			t:Hide()
			busy = false
		end
	end
	local function Wanted(t)
		if busy then return end
		wanted[t] = false
	end
	function UI.LookLight(t)
		if wanted[t] ~= nil then return t end
		hooksecurefunc(t, "Show", Keep)
		hooksecurefunc(t, "SetShown", Keep)
		hooksecurefunc(t, "Hide", Wanted)
		Keep(t)
		return t
	end
	local was   -- (Only a look that lights or unlights them changes anything.)
	Shy:On("SHY_THEME", function()
		local unlit = UI.LookUnlit() and true or false
		if unlit == was then return end
		was = unlit
		busy = true
		for t, want in pairs(wanted) do t:SetShown(want and not unlit) end
		busy = false
	end)
end

-- How a look letters the words on our pieces (its kind's `letters`), or nil: the theme's font and inks.
function UI.LookLetters(look)
	local kind = KINDS[look or Theme.Look()]
	local letters = kind and kind.letters
	if not letters then return nil end
	local object = _G[letters.object]
	local file = object and object:GetFont()
	if not file then return nil end
	return { file = file, title = letters.title, under = letters.under }
end

-- The ground a look lays under our plaques' words (its kind's `floor`), on texture `t` over `to`: true when one is
-- laid, else `t` is hidden.
function UI.LookFloor(t, to, inset)
	local kind = KINDS[Theme.Look()]
	if not (kind and kind.floor) then
		t:Hide()
		return false
	end
	kind.floor(t, to, inset or 0)
	t:Show()
	return true
end

-- The inks a look names for our words (its kind's `inks`), or nil: the theme's.
function UI.LookInks(look)
	local kind = KINDS[look or Theme.Look()]
	return kind and kind.inks or nil
end

-- The metal a look names for our own rings and dials (its kind's `metal`), or nil: the theme's steel.
function UI.LookMetal(look)
	local kind = KINDS[look or Theme.Look()]
	local metal = kind and kind.metal
	if type(metal) == "function" then metal = metal() end
	return type(metal) == "table" and metal or nil
end

-- A number pair 0 to 1 of a housing's own (salt: one use's), the same each time it is asked: where a tiling sheet
-- starts on it, so no two pieces are stamped from the same place. From its owner's shySeedKey or name, else its own identity.
-- (Its two sums are stirred into each other and squared round a prime a few times. Else names a letter apart, like
-- glint1 and glint2, land side by side and a look's scattered stars clump. The squares stay whole in a double.)
do
local SEED = { PRIME = 67108859, ROUNDS = 3, MIX = { 3, 5 }, ADD = { 7919, 104729 } }
function UI.LookSeed(h, salt)
	salt = salt or ""
	-- (A housing keeps each pair it was asked: they are asked at every fit.)
	local kept, keptB = h.seeds, h.seedsB
	if kept and kept[salt] then return kept[salt], keptB[salt] end
	local key = h.seedKey
	if not key then
		local owner = h.owner
		-- (An owner that stands for others with it (chat's windows, one a tab) names one key for them all, so each
		-- wears the same: shySeedKey. Else its own name.)
		key = owner.shySeedKey or (owner.GetName and owner:GetName()) or nil
		if type(key) ~= "string" then key = tostring(owner) end
		h.seedKey = key
	end
	local s = key .. salt
	local a, b = 5381, 7
	for i = 1, #s do
		local c = s:byte(i)
		a = (a * 33 + c) % 4294967296
		b = (b * 31 + c * 7) % 2147483647
	end
	local p = SEED.PRIME
	local x, y = (a + SEED.MIX[1] * b) % p, (b + SEED.MIX[2] * a) % p
	for _ = 1, SEED.ROUNDS do
		x, y = (x * x + SEED.ADD[1]) % p, (y * y + SEED.ADD[2]) % p
	end
	x, y = x / p, y / p
	if h.kinds then
		if not kept then
			kept, keptB = {}, {}
			h.seeds, h.seedsB = kept, keptB
		end
		kept[salt], keptB[salt] = x, y
	end
	return x, y
end
end

-- One of a list, a piece's own (salt: one use's), the same each time it is asked: a piece keeps its pick for as long
-- as it keeps its name (UI.LookSeed: a named window's for good, an unnamed frame's for the session). x: a housing, or
-- a frame (a header's owner, a button); nothing: the list's first.
--   local gem = UI.LookPick(h, GEMS, "gem")   -- this housing's gem
function UI.LookPick(x, list, salt)
	if not x or #list == 0 then return list[1] end
	local h = x.owner and x or { owner = x }
	local u = UI.LookSeed(h, salt)
	return list[min(#list, floor(u * #list) + 1)]
end

-- A look's movement, run by the game itself (an animation on the region: no Lua a frame, nothing on a hidden
-- region). Each is made once on a region and set again with every call; UI.LookStill stops them all. A region moving
-- so takes a ramp as one color (Theme's shyFlat: an animated alpha shows a gradient as white); tint it after.
--   UI.LookBreath(t, period, low)            a looping fade from whole to `low` and back over `period` seconds
--   UI.LookTwinkle(t, wait, long)            it comes up and goes over `long` seconds, then rests `wait` seconds; again
--   UI.LookDrift(t, dx, dy, time, rest)      it drifts dx, dy units over `time` seconds, coming up as it starts and
--                                            fading as it goes, rests `rest` seconds (none given: none); again
function UI.LookBreath(t, period, low)
	t.shyFlat = true
	local group = t.shyBreath
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("BOUNCE")
		local fade = group:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetSmoothing("IN_OUT")
		t.shyBreath, t.shyBreathFade = group, fade
	end
	low = low or 0.6
	if t.shyBreathLow ~= low or t.shyBreathPeriod ~= period then
		t.shyBreathLow, t.shyBreathPeriod = low, period
		t.shyBreathFade:SetToAlpha(low)
		t.shyBreathFade:SetDuration(period / 2)
	end
	if not group:IsPlaying() then group:Play() end
end

function UI.LookTwinkle(t, wait, long)
	t.shyFlat = true
	local group = t.shyTwinkle
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("REPEAT")
		local up = group:CreateAnimation("Alpha")
		up:SetFromAlpha(0)
		up:SetToAlpha(1)
		up:SetOrder(1)
		local down = group:CreateAnimation("Alpha")
		down:SetFromAlpha(1)
		down:SetToAlpha(0)
		down:SetOrder(2)
		local rest = group:CreateAnimation("Alpha")
		rest:SetFromAlpha(0)
		rest:SetToAlpha(0)
		rest:SetOrder(3)
		t.shyTwinkle, t.shyTwinkleParts = group, { up, down, rest }
	end
	long, wait = long or 0.9, max(0.01, wait or 0.01)
	-- (Going already at this pace: left to run, not begun again.)
	if t.shyTwinkleLong == long and t.shyTwinkleWait == wait and group:IsPlaying() then return end
	t.shyTwinkleLong, t.shyTwinkleWait = long, wait
	local up, down, rest = unpack(t.shyTwinkleParts)
	up:SetDuration(long * 0.35)
	down:SetDuration(long * 0.65)
	rest:SetDuration(wait)
	t:SetAlpha(0)
	if not group:IsPlaying() then group:Play() end
end

function UI.LookDrift(t, dx, dy, time, rest)
	t.shyFlat = true
	local group = t.shyDrift
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("REPEAT")
		local move = group:CreateAnimation("Translation")
		move:SetOrder(1)
		local up = group:CreateAnimation("Alpha")
		up:SetFromAlpha(0)
		up:SetToAlpha(1)
		up:SetOrder(1)
		local down = group:CreateAnimation("Alpha")
		down:SetFromAlpha(1)
		down:SetToAlpha(0)
		down:SetOrder(1)
		local pause = group:CreateAnimation("Alpha")
		pause:SetFromAlpha(0)
		pause:SetToAlpha(0)
		pause:SetOrder(2)
		t.shyDrift, t.shyDriftParts = group, { move, up, down, pause }
	end
	dx, dy, rest = dx or 0, dy or 0, max(0.01, rest or 0.01)
	local set = t.shyDriftSet
	if set and set[1] == dx and set[2] == dy and set[3] == time and set[4] == rest and group:IsPlaying() then return end
	if not set then
		set = {}
		t.shyDriftSet = set
	end
	set[1], set[2], set[3], set[4] = dx, dy, time, rest
	local move, up, down, pause = unpack(t.shyDriftParts)
	move:SetOffset(dx, dy)
	move:SetDuration(time)
	up:SetDuration(time * 0.3)
	down:SetStartDelay(time * 0.3)
	down:SetDuration(time * 0.7)
	pause:SetDuration(rest)
	t:SetAlpha(0)
	if not group:IsPlaying() then group:Play() end
end

function UI.LookStill(t)
	if t.shyBreath then t.shyBreath:Stop() end
	if t.shyTwinkle then t.shyTwinkle:Stop() end
	if t.shyDrift then t.shyDrift:Stop() end
end

-- A small button that has something for you: a glow in the accent breathing under it and a sheen crossing it now and
-- then, both run by the game (UI.LookBreath, UI.LookDrift); nothing at all while it is off or hidden.
--   UI.Glimmer(button, on, color)   -- color: { r, g, b } for the glow, else the accent
local GLIMMER = { reach = 1.9, breath = 2.4, low = 0.35, cross = 0.8, rest = 4.5 }
function UI.Glimmer(button, on, color)
	on = on and true or false
	if button.shyGlimmer == on and button.shyGlimmerColor == color then return end
	button.shyGlimmer, button.shyGlimmerColor = on, color
	local g = button.shyGlimmerParts
	if on and not g then
		g = {}
		local w, h = button:GetWidth(), button:GetHeight()
		g.glow = button:CreateTexture(nil, "BACKGROUND", nil, 7)
		g.glow:SetTexture(Shy.MEDIA .. "Glow")
		g.glow:SetBlendMode("ADD")
		g.glow:SetPoint("CENTER")
		g.glow:SetSize(w * GLIMMER.reach, h * GLIMMER.reach)
		-- (The sheen crosses inside the button only: a frame of its own clips it.)
		g.clip = CreateFrame("Frame", nil, button)
		g.clip:SetAllPoints()
		g.clip:SetClipsChildren(true)
		g.sheen = g.clip:CreateTexture(nil, "OVERLAY")
		UI.Mipped(g.sheen, Shy.MEDIA .. "Sheen")
		g.sheen:SetBlendMode("ADD")
		g.sheen:SetSize(h, h)
		g.sheen:SetPoint("CENTER", button, "LEFT", -h / 2, 0)
		button.shyGlimmerParts = g
	end
	if not g then return end
	g.glow:SetShown(on)
	g.clip:SetShown(on)
	if on then
		Theme.Tint(g.glow, color or Theme.Accent)
		UI.LookBreath(g.glow, GLIMMER.breath, GLIMMER.low)
		UI.LookDrift(g.sheen, button:GetWidth() + g.sheen:GetWidth(), 0, GLIMMER.cross, GLIMMER.rest)
	else
		UI.LookStill(g.glow)
		UI.LookStill(g.sheen)
	end
end

-- The accent a housing (or a header's owner) wears: a sample's own (UI.Panel's opts.accent: a preset's card shows
-- that preset's color while another is worn), else the theme's; a function either way, giving r, g, b. Tint with it
-- as with Theme.Accent (the theme's, passed as itself, follows a ramp).
function UI.LookAccent(x)
	return x and (x.accent or x.shyAccent) or Theme.Accent
end

-- A look option as a housing (or a header's owner) wears it: a sample's own (UI.Panel's opts.options: a preset's
-- card shows that preset's Frame or Wear while others are worn), else the theme's (Theme.LookOption). `look`: the
-- look it is asked of (the housing's own unless told). A look kind reads every option through this.
function UI.LookOption(x, key, look)
	local own = x and (x.options or x.shyOptions)
	if own and own[key] ~= nil then return own[key] end
	look = look or (x and (x.building or x.look)) or Theme.Look()
	return Theme.LookOption(look, key)
end

-- Pixels a unit where a housing stands, or nil while it can't be told.
function UI.LookPixel(h)
	if h.told then return h.told[3] end
	return UI.Per(h.owner)
end

-- A texture `size` pixels square, `x` and `y` whole pixels in from the plate's left (or right) and top (or foot)
-- edge: a cell of art drawn a texel a pixel lands on whole pixels wherever the housing's edges fall (as the rivets).
function UI.LookStamp(h, t, x, y, size, per, right, bottom)
	local to, inset = h.to, h.inset
	local corner = (bottom and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
	t:ClearAllPoints()
	t:SetPoint(corner, to, corner, right and -inset[3] - x / per or inset[1] + x / per, bottom and inset[4] + y / per or -inset[2] - y / per)
	t:SetSize(size / per, size / per)
end

-- A region `l`, `top`, `r`, `b` units in from a fitted housing's left, top, right and foot (a look kind's fit: its
-- `g`), each edge on a whole pixel where it stands. A look lays what runs along its frame by this, its measures in its
-- edge art's texels times g.texel (the units a texel of that art is drawn at: UI.LookCrisp), so the work round a crisp
-- frame stays where it was drawn to stand on it.
function UI.LookBox(t, g, l, top, r, b)
	local per, inset = g.per, g.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", g.to, "TOPLEFT", UI.Px(inset[1] + l, per), -UI.Px(inset[2] + top, per))
	t:SetPoint("BOTTOMRIGHT", g.to, "BOTTOMRIGHT", -UI.Px(inset[3] + r, per), UI.Px(inset[4] + b, per))
end

-- Whether a housing `w` by `tall` has room for a nine slice of its edge art `texels` across (its two margins), laid
-- `reach` past it. Its slices are drawn h.crisp units a texel (Kin.LayOne), so a floor in texels shrinks with them.
function UI.LookRoom(h, w, tall, texels, reach)
	local least = (h.crisp or 1) * texels - 2 * (reach or 0)
	return w >= least and tall >= least
end

-- A pool of like regions a look lays as many of as a housing's size calls for (rivets, bolts, ember spots): made
-- when first asked, recorded with the housing's parts, hidden with its look.
--   local pool = UI.LookPool(h, "bolt", "BORDER", 2)   -- made once; the same pool when asked again
--   pool:Get(i) -> the i-th texture; pool:Done(used) hides the ones past `used`
-- A pool over the housing's face (named in its look's `face`, or `face` true) is laid under the content on a housing
-- that stands over it (UI.LookFace), as the face's other parts are.
local Kin = { Pool = {}, UNDER = { BACKGROUND = 4, BORDER = 6, ARTWORK = 7, OVERLAY = 7 }, OPTION_GAP = 16, OPTION_ROW = 46 }   -- the kinds' machinery
Kin.Pool.__index = Kin.Pool
Kin.NONE = { 0, 0, 0, 0 }   -- no inset
Kin.NONE_OUTS = {}   -- (a housing with nothing laid past it)
Kin.NONE_LIST = {}

-- A region laid `out` past a housing's edges (`drop` lower: a shade), on whole pixels where the housing stands. A
-- frame's nine slice (art sliced a texel a unit, UI.LookWear's `slice`) is drawn crisp there (UI.Crisp): each texel
-- on whole pixels, or each pixel on a texel of a mip. Recorded, so every fit lays it again at the scale it stands at
-- then (Kin.LayAll). The one way a look lays its edge: kit.Out and the core's own (UI.LookBuild), a plate's edge too
-- (UI.LookLay).
-- `lazy`: a look's own part, shown only by its dress and its fit. It waits to be laid till the housing is fitted and
-- it shows (most of a housing's parts belong to other looks): Kin.LayShown lays it then.
function Kin.Lay(h, region, out, drop, lazy)
	h.outs = h.outs or {}
	local o = h.outs[region]
	if not o then
		o = {}
		h.outs[region] = o
	end
	o[1], o[2], o.lazy = out or 0, drop or 0, lazy
	if lazy and not h.fitted then
		o.stale = true
	else
		Kin.LayLive(h, region, o)
	end
end
-- Laid now, or a lazy part hidden now once it shows.
function Kin.LayLive(h, region, o)
	if o.lazy and not region:IsShown() then
		o.stale = true
	else
		Kin.LayOne(h, region, o)
	end
end
-- The lazy parts shown since they were left: at the end of every fit and every dress (one dressed before it has a size
-- is drawn all the same).
function Kin.LayShown(h)
	for region, o in pairs(h.outs or Kin.NONE_OUTS) do
		if o.stale and region:IsShown() then Kin.LayOne(h, region, o) end
	end
end
function Kin.LayOne(h, region, o)
	local to, inset, per = h.to, h.inset, h.per
	local a = Kin.art[region]
	local k = (a and a[4] and h.crisp) or 1
	o.stale = nil
	-- Its own scale says how big a texel is drawn. A scaled region reads its offsets in its own units, so each is over
	-- k (the game's own party pose divides a scaled shadow's offset so). Kept on it, not read: a nameplate's regions
	-- can't be measured. (A region starts at 1.)
	if (o.k or 1) ~= k then
		o.k = k
		region:SetScale(k)
	end
	local out, drop = o[1], o[2]
	-- (A face across a join reaches to the gap's middle, where the face beside it meets it: UI.LookJoin.)
	local j = h.joinOut and Kin.OfFace(h, region, o) and h.joinOut or Kin.NO_JOIN
	local l, t, r, b = Kin.Reach(inset[1] - out, j[1]), Kin.Reach(inset[2] - out, j[2]), Kin.Reach(inset[3] - out, j[3]), Kin.Reach(inset[4] - out, j[4])
	-- (Its two corners set again replace the last: only this lays it, so nothing else is there to clear.)
	region:SetPoint("TOPLEFT", to, "TOPLEFT", UI.Px(l, per) / k, -UI.Px(t + drop, per) / k)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -UI.Px(r, per) / k, UI.Px(b - drop, per) / k)
end
-- How far in from the housing's frame a side of a region is laid: its own step, or past the edge to a join's middle.
function Kin.Reach(own, join)
	if join > 0 then return -join end
	return own
end
Kin.NO_JOIN = { 0, 0, 0, 0 }
-- Whether a region is one of its look's face (a kind's `face`, by name on the housing). Kept on its lay once found:
-- a region is the same part for good. (Read raw: a part not made yet is not this region, and asking would make it.)
function Kin.OfFace(h, region, o)
	if o.face then return true end
	local kind = KINDS[h.look]
	for _, name in ipairs(kind and kind.face or Kin.NONE_FACE) do
		if rawget(h, name) == region then
			o.face = true
			return true
		end
	end
	return false
end
Kin.NONE_FACE = {}
function Kin.LayAll(h)
	for region, o in pairs(h.outs or Kin.NONE_OUTS) do Kin.LayLive(h, region, o) end
	Kin.LayFill(h)
end
-- A housing's fill, set in under its frame by the look's `inset` (a crisp look's in its art's texels, drawn as its
-- frame is: UI.LookBorder's Fitted), on whole pixels. Laid when dressed and at each new scale.
function Kin.LayFill(h)
	local lay = h.fillLay
	if not lay then return end
	local inset = lay.inset
	local l, t, r, b = inset, inset, inset, inset
	if type(inset) == "table" then l, t, r, b = inset[1], inset[2], inset[3], inset[4] end
	l, t, r, b = Kin.Fitted(h.look, h, l, t, r, b)
	local per, at = h.per, lay.at
	local j = h.joinOut or Kin.NO_JOIN
	l, t = UI.Px(at[1] + Kin.Reach(l, j[1]), per), UI.Px(at[2] + Kin.Reach(t, j[2]), per)
	r, b = UI.Px(at[3] + Kin.Reach(r, j[3]), per), UI.Px(at[4] + Kin.Reach(b, j[4]), per)
	local was = h.fillAt
	if was and was[1] == l and was[2] == t and was[3] == r and was[4] == b then return end
	was = h.fillOwn or {}
	h.fillOwn, h.fillAt = was, was
	was[1], was[2], was[3], was[4] = l, t, r, b
	local fill, to = lay.fill, lay.to
	fill:ClearAllPoints()
	fill:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
	fill:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r, b)
end
function UI.LookLay(h, region, out, drop)
	if h then Kin.Lay(h, region, out, drop) end
end
-- Where a side's border is left off for a join (UI.Meet), the face reaches out over the gap to the piece beside it:
-- left, top, right, bottom in the housing's own units (0: its own edge). Pieces joined read as one ground.
function UI.LookJoin(h, l, t, r, b)
	local was = h.joinOut or Kin.NO_JOIN
	if was[1] == l and was[2] == t and was[3] == r and was[4] == b then return end
	local out = nil
	if l ~= 0 or t ~= 0 or r ~= 0 or b ~= 0 then
		-- (Its own list, filled in place: joins change as pieces move.)
		out = h.joinOwn or {}
		h.joinOwn = out
		out[1], out[2], out[3], out[4] = l, t, r, b
	end
	h.joinOut = out
	Kin.LayAll(h)
end
function Kin.Pool:Get(i)
	local t = self.list[i]
	if t then Theme.Wake(t) else
		t = self.h.owner:CreateTexture(nil, self.layer, nil, self.sublevel)
		self.list[i] = t
		if self.h.make then self.h.make(self.name .. i, t, true) end
		Kin.Claim(t)
		if self.face and self.h.faceOn then t:SetParent(self.h.faceOn) end
	end
	return t
end
function Kin.Pool:Done(used)
	for i = used + 1, #self.list do self.list[i]:Hide() end
end
-- A look option's choice may name a game item (choice.item: its ID): its icon shows beside the choice (the grove's
-- gems), or its own picture (choice.icon).
function Kin.ChoiceIcon(choice)
	if choice.icon then return choice.icon end
	if choice.item then return C_Item.GetItemIconByID(choice.item) end
end
function Kin.Listed(list, name)
	for _, n in ipairs(list or {}) do
		if n == name then return true end
	end
	return false
end
function UI.LookPool(h, name, layer, sublevel, face)
	local pool = h.pools[name]
	if not pool then
		local kind = h.building or h.look
		pool = setmetatable({ h = h, name = name, layer = layer or "BORDER", sublevel = sublevel or 0, list = {},
			kind = kind, face = face == true or Kin.Listed(KINDS[kind] and KINDS[kind].face, name) }, Kin.Pool)
		h.pools[name] = pool
	end
	return pool
end

-- A region of a look kind's (or a pool's) moved under a game window's own art, keeping its order among the others
-- (a housing built round a window of the game's lays the looks' regions in its BACKGROUND layer: `make`'s third
-- argument says a region is a kind's).
function UI.LookUnder(region)
	local layer, sub = region:GetDrawLayer()
	local at = Kin.UNDER[layer] or 6
	if layer == "BACKGROUND" then at = min(5, max(4, at + floor((sub or 0) / 8))) end
	region:SetDrawLayer("BACKGROUND", at)
end

-- The art a look's region wears, set again every time its housing (or its line) is dressed: a region whose picture
-- something else replaced (a skin's sweep over a game frame it stands on, a restore) comes back with the next dress,
-- never drawn as a solid block of its tint until a reload. And it is marked ours, so a skin leaves it be.
--   UI.LookWear(region, file, wrapH, wrapV, slice, tiled)   -- a file: its wrap, a nine slice's margin, tiled both ways
--   UI.LookWear(region, { atlas = name })                   -- an atlas of the game's
-- (UI.LookArt is the looks' files and measures, a table.)
Kin.art = setmetatable({}, { __mode = "k" })   -- region -> its art
function Kin.Again(region)
	local a = region and Kin.art[region]
	if not a then return end
	if a.atlas then
		region:SetAtlas(a.atlas)
	else
		UI.Mipped(region, a[1], a[2], a[3])
		if a[4] then region:SetTextureSliceMargins(a[4], a[4], a[4], a[4]) end
		if a[5] then
			region:SetHorizTile(true)
			region:SetVertTile(true)
		end
	end
end
function Kin.Claim(region)
	local skin = Shy.Skin
	if skin and skin.Claim then skin.Claim(region) end
end
function UI.LookWear(region, file, wrapH, wrapV, slice, tiled)
	local a = Kin.art[region]
	if type(file) == "table" then
		Kin.art[region] = file
	elseif a and not a.atlas then
		a[1], a[2], a[3], a[4], a[5] = file, wrapH, wrapV, slice, tiled   -- (its own list, kept: nothing made at each fit)
	else
		Kin.art[region] = { file, wrapH, wrapV, slice, tiled }
	end
	Kin.Again(region)
	Kin.Claim(region)
	return region
end

-- Every housing a look dresses (the audit's).
Kin.all = setmetatable({}, { __mode = "k" })

-- A housing's art given back without dressing it again (every theme change, when its look and options stay): every
-- part's and its line's, then what goes by size laid on it again.
-- (Only the look worn: another's parts are put away, and take their art as it is worn again, UI.LookDress.)
function Kin.AgainWorn(h)
	for _, key in ipairs(UI.LOOK_PARTS) do Kin.Again(rawget(h, key)) end
	for _, t in ipairs(h.rivets) do Kin.Again(t) end
	for _, t in ipairs(h.kinds[h.look] or Kin.NONE_LIST) do Kin.Again(t) end
	for _, pool in pairs(h.pools) do
		if pool.kind == h.look then
			for _, t in ipairs(pool.list) do Kin.Again(t) end
		end
	end
end
function UI.LookRestore(h)
	if not h then return end
	Kin.AgainWorn(h)
	local line = h.line
	if line then
		for _, t in ipairs(line.shyFlare or {}) do
			Kin.Again(t)
			t:SetTexCoord(0, 1, 1, 0)
		end
		for _, list in pairs(line.shyKinds or {}) do
			for _, t in ipairs(list) do Kin.Again(t) end
		end
	end
	UI.LookFit(h, true)
end

-- What every housing on screen wears, region by region, as text (/shy looks: pasted when something looks wrong).
-- A region shown without the art it should wear (its file or atlas gone: drawn as a block of its tint) is marked "!!".
function UI.LookAudit()
	local out, lost, count = {}, 0, 0
	local function Read(t, method)
		local ok, a, b, c, d = pcall(t[method], t)
		if not ok or issecretvalue(a) then return nil end
		return a, b, c, d
	end
	local function Num(v) return type(v) == "number" and string.format("%.1f", v) or "?" end
	local function Path(p) return (tostring(p):lower():gsub("\\", "/")) end
	for h in pairs(Kin.all) do
		local owner = h.owner
		if Read(owner, "IsVisible") then
			count = count + 1
			local name = Read(owner, "GetName")
			if type(name) ~= "string" then name = tostring(owner) end
			out[#out + 1] = string.format("%s  look %s  options %s/%s%s", name, tostring(h.look), tostring(h.stamp), tostring(Theme.LookStamp()),
				h.options and "  own options" or "")
			local named = {}
			for _, key in ipairs(UI.LOOK_PARTS) do if rawget(h, key) then named[rawget(h, key)] = key end end
			for key, parts in pairs(h.kinds) do
				for i, t in ipairs(parts) do named[t] = named[t] or (key .. i) end
			end
			for pname, pool in pairs(h.pools) do
				for i, t in ipairs(pool.list) do named[t] = pname .. i end
			end
			for i, t in ipairs(h.rivets) do named[t] = "rivet" .. i end
			-- Its line: the housing's own (a kit's plate on a game frame keeps it there, never on the frame), else
			-- the panel's.
			local line = h.line or owner.shyLine
			for _, t in ipairs(line and { line.shyTrim } or {}) do named[t] = "line extra" end
			for key, list in pairs(line and line.shyKinds or {}) do
				for i, t in ipairs(list) do named[t] = key .. " line " .. i end
			end
			for t, part in pairs(named) do
				if Read(t, "IsShown") then
					local art = Kin.art[t]
					local atlas = Read(t, "GetAtlas")
					local file = Read(t, "GetTextureFilePath")
					if type(file) ~= "string" then file = Read(t, "GetTexture") end
					local want = art and (art.atlas or art[1])
					local gone = art and ((art.atlas and atlas ~= art.atlas)
						or (not art.atlas and not (type(file) == "string" and Path(file):find(Path(art[1]), 1, true))))
					if gone then lost = lost + 1 end
					local r, g, b, a = Read(t, "GetVertexColor")
					out[#out + 1] = string.format("  %s%s: %s%s  scale %s  %sx%s  tint %s %s %s %s", gone and "!! " or "", part,
						tostring(atlas or file), want and gone and ("  (should be " .. tostring(want) .. ")") or "",
						Num(Read(t, "GetScale")), Num(Read(t, "GetWidth")), Num(Read(t, "GetHeight")), Num(r), Num(g), Num(b), Num(a))
				end
			end
		end
	end
	table.insert(out, 1, string.format("Looks: %s worn, %d housings on screen, %d regions without their art", Theme.Look(), count, lost))
	return table.concat(out, "\n"), lost
end

-- A housing standing over its content (a map's border frame over the map) lays the parts over its face (UI.LOOK_FACE)
-- on a frame under that content, and those behind it (UI.LOOK_BEHIND) on a frame under that: those it has now and
-- every one a look makes later.
function Kin.Faced(h)
	local behind = h.behindOn
	if behind then
		for _, key in ipairs(UI.LOOK_BEHIND) do
			local t = rawget(h, key)
			if t and t:GetParent() ~= behind then t:SetParent(behind) end
		end
	end
	local under = h.faceOn
	if not under then return end
	for _, key in ipairs(UI.LOOK_FACE) do
		local t = rawget(h, key)
		if t and t:GetParent() ~= under then t:SetParent(under) end
	end
	local mask = rawget(h, "litMask")
	if mask and mask:GetParent() ~= under then mask:SetParent(under) end
	for _, mask in ipairs(h.faceMasks or Kin.NONE_LIST) do
		if mask:GetParent() ~= under then mask:SetParent(under) end
	end
	for _, pool in pairs(h.pools) do
		if pool.face then
			for _, t in ipairs(pool.list) do
				if t:GetParent() ~= under then t:SetParent(under) end
			end
		end
	end
end
function UI.LookFace(h, under, behind)
	if not h then return end
	h.faceOn, h.behindOn = under, behind
	Kin.Faced(h)
end

-- A look kind's regions on a housing, made the first time it is dressed in it.
function Kin.Kindled(h, key, def)
	if h.kinds[key] then return end
	local parts = {}
	h.kinds[key] = parts
	local owner, to, inset = h.owner, h.to, h.inset
	local kit = { owner = owner, to = to, inset = inset }
	function kit.Reg(name, region)
		h[name] = region
		parts[#parts + 1] = region
		if h.make then h.make(name, region, true) end
		Kin.Claim(region)
		return region
	end
	function kit.Out(region, out, drop) Kin.Lay(h, region, out, drop, true) end
	-- A group of its regions made only when the look first shows it (UI.LookMade): build() records them with Reg.
	function kit.Later(group, build)
		local later = h.later
		if not later then
			later = {}
			h.later = later
		end
		later[group] = build
	end
	h.building = key
	if def.build then def.build(h, kit) end
	h.building = nil
	Kin.Faced(h)
end

-- A group a look's build left until it shows (kit.Later), made the first time it is asked for: true then, else false.
-- Its regions are the look's as any other, laid under the content and placed by the outline as the rest are.
function UI.LookMade(h, group)
	local later = h.later
	local build = later and later[group]
	if not build then return false end
	later[group] = nil
	local was = h.building
	h.building = h.look
	build()
	h.building = was
	Kin.Faced(h)
	if UI.Meet and UI.Meet.Made then UI.Meet.Made(h) end
	return true
end

-- Every region of every look kind on a housing but `but` hidden and put away (Theme.Sleep: no theme change paints
-- it meanwhile); the kind `but`'s woken, in the theme's colors now.
-- (A kind put away stays so until it is worn again: h.slept[key]. Only what a dress or a fit of it shows it.)
function Kin.Unkindle(h, but)
	-- (A housing no look kind has made anything on has nothing to put away.)
	if next(h.kinds) == nil and next(h.pools) == nil then return end
	local slept = h.slept
	if not slept then
		slept = {}
		h.slept = slept
	end
	for key, parts in pairs(h.kinds) do
		if key == but then
			slept[key] = nil
			for _, t in ipairs(parts) do Theme.Wake(t) end
		elseif not slept[key] then
			slept[key] = true
			for _, t in ipairs(parts) do
				t:Hide()
				Theme.Sleep(t)
			end
		end
	end
	for _, pool in pairs(h.pools) do
		if pool.kind ~= but and not pool.slept then
			pool.slept = true
			pool:Done(0)
			for _, t in ipairs(pool.list) do Theme.Sleep(t) end
		elseif pool.kind == but then
			pool.slept = nil
		end
	end
end

-- A look's options as controls (a page's theme section): a dropdown for a choice, a switch for on and off, a slider
-- for an amount, in rows of `perRow`, `width` each. It shows the theme's look's (again when that changes), or
-- `opts.look`'s; nothing for a look with none (f.count 0, its height 0). Live unless `get` and `set` are given
-- (a page keeping a plan): get(look, key) -> value, set(look, key, value). `changed(f)` is told when its height
-- changes (another look's options).
--   local f = UI.LookOptions(parent, { width = 190, perRow = 3, changed = Relayout })
--   f:SetLook(look)   -- show another look's (nil: the theme's again); f:Refresh()
function UI.LookOptions(parent, opts)
	opts = opts or {}
	local OPTION_GAP, OPTION_ROW = Kin.OPTION_GAP, Kin.OPTION_ROW
	local width, perRow = opts.width or 190, opts.perRow or 3
	local get = opts.get or Theme.LookOption
	local set = opts.set or Theme.SetLookOption
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(perRow * width + (perRow - 1) * OPTION_GAP, 1)
	f.controls, f.count = {}, 0
	local showing   -- the look whose options are built
	local function Build()
		local look = f.look or Theme.Look()
		if look == showing then return end
		showing = look
		for _, c in ipairs(f.controls) do c:Hide() end
		f.controls = {}
		-- (An option a preset sets, `preset`, is no control of its own: the game's look's metal is two presets.)
		local shown = {}
		for _, o in ipairs(Theme.LookOptions(look)) do
			if not o.preset then shown[#shown + 1] = o end
		end
		for i, o in ipairs(shown) do
			local function Get() return get(look, o.key) end
			local function Set(v) set(look, o.key, v) end
			local c
			if o.kind == "slider" then
				c = UI.Slider(f, o.label, o.min, o.max, o.step or 1, Get, Set, { width = width, desc = o.desc, format = o.format })
			elseif o.kind == "switch" then
				c = CreateFrame("Frame", nil, f)
				c:SetSize(width, OPTION_ROW)
				local label = UI.Text(c, o.label)
				label:SetPoint("TOPLEFT")
				local sw = UI.Switch(c, o.label, Get, Set, { desc = o.desc })
				sw:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
				function c:Refresh() sw:Refresh() end
			else
				local items = {}
				for _, choice in ipairs(o.choices or {}) do
					items[#items + 1] = { value = choice.value, text = choice.text, icon = Kin.ChoiceIcon(choice) }
				end
				c = UI.Dropdown(f, o.label, items, Get, Set, { width = width, desc = o.desc })
			end
			local row, col = floor((i - 1) / perRow), (i - 1) % perRow
			c:SetPoint("TOPLEFT", f, "TOPLEFT", col * (width + OPTION_GAP), -row * OPTION_ROW)
			f.controls[i] = c
		end
		f.count = #f.controls
		local rows = math.ceil(f.count / perRow)
		f:SetHeight(max(1, rows * OPTION_ROW))
		f:SetShown(f.count > 0)
		if opts.changed then opts.changed(f) end
	end
	function f:SetLook(look)
		f.look = look
		Build()
		f:Refresh()
	end
	function f:Refresh()
		Build()
		for _, c in ipairs(f.controls) do
			if c.Refresh then c:Refresh() end
		end
	end
	Shy:On("SHY_THEME", function() if not f.look and not Shy.WhenSeen(f, f, f.Refresh) then f:Refresh() end end)
	Build()
	return f
end

-- How strong the shade a look casts under a piece is (its `shade`): 0 for a look that casts none.
function UI.LookShade(look)
	local shade = UI.LookSays("shade", look or Theme.LOOK_DEFAULT)
	if shade == false then return 0 end
	return shade or 1
end

-- The ground's density and a shaded piece's fill, by look, by the kind of housing (the rest, a hover, a cap) and
-- by Background: asked for every region painted, worked out once. Let go with each change of the theme.
local Grounds = { by = {}, kept = false }
function Grounds.Clear() wipe(Grounds.by) end
function Grounds.Cell(look, h, solved)
	local by = Grounds.by[look]
	if not by then
		by = {}
		Grounds.by[look] = by
		if not Grounds.kept and Shy.Memory then
			Grounds.kept = true
			Shy.Memory.Cache("look grounds", Grounds.Clear, function()
				local n = 0
				for _ in pairs(Grounds.by) do n = n + 1 end
				return n
			end)
		end
	end
	-- (A housing read at a glance has a floor of its own: a window 8, a piece 9.)
	local window = h and UI.LookWindow(h)
	local kind = (h and (h.tip and 2 or h.cap and 3 or h.read and (window and 8 or 9) or window and 7) or 1) + (solved and 3 or 0)
	local cell = by[kind]
	if not cell then
		cell = {}
		by[kind] = cell
	end
	return cell
end
Shy:On("SHY_THEME", Grounds.Clear)

-- The ground behind what a housing holds in a look at Background `a` (its `density`; none: a). A window and every
-- ground with no shade of its own is painted at it. (A fill asked at none is none: a plate laid clear.)
function UI.LookGround(look, a, h)
	look = look or Theme.LOOK_DEFAULT
	local cell = Grounds.Cell(look, h)
	local d = cell[a]
	if d == nil then
		local density = a > 0 and UI.LookSays("density", look)
		d = a > 0 and max(0, min(1, density and density(a, h) or a)) or 0
		-- A window in a look that says how much of that it lets through (its `window`).
		local clear = d > 0 and UI.LookWindow(h) and UI.LookSays("window", look)
		if clear then d = 1 - clear * (1 - d) end
		-- One read at a glance over the world never goes clearer than the floor (a plate laid clear stays clear).
		if d > 0 and h and h.read then d = max(d, UI.GROUND.read) end
		cell[a] = d
	end
	return d
end

-- The same at the Background setting, in the theme's look unless one is named: the reader every ground uses.
function UI.GroundAlpha(look, h)
	return UI.LookGround(look or Theme.Look(), Theme.Strength(), h)
end

-- A plain ground of ours with no housing (a reading page, a pill): the panel's color at the ground's density. A
-- color function for Theme.Paint and Theme.Tint.
function UI.GroundColor()
	local c = C.hud
	return c[1], c[2], c[3], UI.GroundAlpha()
end

-- A piece's fill when its shade shows under it: solved against the shade, so the two together are the ground.
function UI.LookAlpha(look, a, h)
	look = look or Theme.LOOK_DEFAULT
	local cell = Grounds.Cell(look, h, true)
	local fill = cell[a]
	if fill == nil then
		local d, s = UI.LookGround(look, a, h), LOOK.SHADE_MID * UI.LookShade(look)
		fill = max(0, 1 - (1 - d) / (1 - s))
		cell[a] = fill
	end
	return fill
end

-- A housing's fill at `a`: solved against its shade while that shows (UI.LookFit says), else the ground itself.
function UI.LookFillAlpha(h, a)
	if h.shadeOn then return UI.LookAlpha(h.look, a, h) end
	return UI.LookGround(h.look, a, h)
end

-- How strongly a look's own art over its ground shows at the Background (its `through`).
function UI.LookThrough(look)
	local through = UI.LookSays("through", look)
	local a = Theme.Strength()
	if through then return through(a) end
	return a ^ UI.GROUND.through
end

-- A housing's fill painted again: its shade shown or put away changes what it is solved against.
function Kin.Refill(h)
	if h.repaint then h.repaint() end
	if h.refill then h.refill() end
end

-- Every region a housing's look has made so far: its parts and its rivets. `out`: a list to add them to, else a new one.
function UI.LookParts(h, out)
	out = out or {}
	for _, key in ipairs(UI.LOOK_PARTS) do out[#out + 1] = rawget(h, key) end
	for _, t in ipairs(h.rivets) do out[#out + 1] = t end
	for _, parts in pairs(h.kinds) do
		for _, t in ipairs(parts) do out[#out + 1] = t end
	end
	for _, pool in pairs(h.pools) do
		for _, t in ipairs(pool.list) do out[#out + 1] = t end
	end
	return out
end

-- A housing's edges as a region that draws nothing: where its look's border runs, the rect Meet joins by. Every
-- piece lines up, sizes and docks by it (HUD's Face), ours and the game's alike. `t`: the region to stand there,
-- else the housing's own, made the first time it is asked for.
function UI.LookOutline(h, t)
	if not t and h.outline then
		h.outline:Show()
		return h.outline
	end
	if not t then
		t = h.owner:CreateTexture(nil, "BACKGROUND")
		h.outline = t
	end
	local i = h.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", h.to, "TOPLEFT", i[1], -i[2])
	t:SetPoint("BOTTOMRIGHT", h.to, "BOTTOMRIGHT", -i[3], i[4])
	t:Show()
	return t
end

-- The shared parts (UI.LOOK_PARTS), each made the first time a look shows it or anything asks for it: most of a
-- housing's parts belong to looks it never wears. Made hidden; the dress shows it. Kin.PART[name](h) makes one on
-- h[name]. A part made first makes the parts before it that share its layer, so they draw in the order they always did.
do
	local P = {}
	Kin.PART = P
	-- part -> the layer and sublevel it is drawn in, in the order made
	local ORDER = { { "shade", "B-8" }, { "halo", "B-7" }, { "frost", "B-5" }, { "sky", "B-5" }, { "glaze", "B-5" }, { "sheen", "B-4" },
		{ "foot", "B-3" }, { "edge", "R0" }, { "pane", "R0" }, { "light", "A1" }, { "brushed", "B-5" },
		{ "plateSheen", "B-4" }, { "brushedLit", "B-3" }, { "metalEdge", "R0" }, { "wellFill", "B-2" }, { "well", "R1" },
		{ "rims", "B-2" }, { "footFill", "B-2" }, { "footWell", "R1" } }
	Kin.PART_ORDER, Kin.BEFORE = {}, {}
	for i, part in ipairs(ORDER) do
		local before = {}
		for j = 1, i - 1 do
			if ORDER[j][2] == part[2] then before[#before + 1] = ORDER[j][1] end
		end
		Kin.PART_ORDER[i], Kin.BEFORE[part[1]] = part[1], before
	end
	-- What asking for a key makes: the part it belongs to.
	Kin.MADE_BY = { rimTop = "rims", rimBottom = "rims", rimLeft = "rims", rimRight = "rims", litMask = "brushedLit" }
	for _, part in ipairs(ORDER) do Kin.MADE_BY[part[1]] = part[1] end
	local function New(h, name, layer, sublevel)
		local t = h.owner:CreateTexture(nil, layer, nil, sublevel)
		t:Hide()
		h[name] = t
		if h.make then h.make(name, t) end
		return t
	end
	local function Out(h, t, out, drop) Kin.Lay(h, t, out, drop, true) end
	local function Slice(t, slice) t:SetTextureSliceMargins(slice, slice, slice, slice) end
	-- (The art each wears, set again whenever the housing is dressed: UI.LookWear.)
	local function Art(t, file, wrapH, wrapV, slice, tiled) Kin.art[t] = { file, wrapH, wrapV, slice, tiled } end
	local function Tiled(t)
		t:SetHorizTile(true)
		t:SetVertTile(true)
	end
	function P.shade(h)
		local t = New(h, "shade", "BACKGROUND", -8)
		UI.Mipped(t, LOOK.SHADE)
		Slice(t, LOOK.SHADE_SLICE)
		Out(h, t, LOOK.SHADE_REACH, LOOK.SHADE_DROP)
		Art(t, LOOK.SHADE, nil, nil, LOOK.SHADE_SLICE)
	end
	function P.halo(h)
		local t = New(h, "halo", "BACKGROUND", -7)
		UI.Mipped(t, LOOK.HALO)
		Slice(t, LOOK.HALO_SLICE)
		t:SetBlendMode("ADD")
		Out(h, t, LOOK.HALO_REACH)
		Theme.Tint(t, UI.LookAccent(h), 1)
		t:SetAlpha(LOOK.HALO_A)
		Art(t, LOOK.HALO, nil, nil, LOOK.HALO_SLICE)
	end
	-- Frosted: the frost (the hover's uneven layer) over the fill, so what is behind is softened, not seen.
	function P.frost(h)
		local t = New(h, "frost", "BACKGROUND", -5)
		UI.Frost(t, C.panel)
		t:SetAlpha(LOOK.CLEAR.frost)
		Out(h, t, -LOOK.FILL_IN)
		Art(t, UI.FROST, "REPEAT", "REPEAT", nil, true)
	end
	-- A glass look's window: the smooth glaze over its fill, so it reads as a pane of blurred glass.
	function P.glaze(h)
		local t = New(h, "glaze", "BACKGROUND", -5)
		UI.Mipped(t, UI.GLAZE, "REPEAT", "REPEAT")
		Tiled(t)
		Theme.Tint(t, UI.GlazeColor, 1)
		Out(h, t, -LOOK.FILL_IN)
		Art(t, UI.GLAZE, "REPEAT", "REPEAT", nil, true)
	end
	function P.sky(h)
		local t, to, inset = New(h, "sky", "BACKGROUND", -5), h.to, h.inset
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, LOOK.CLEAR.sky)
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + 2, -inset[2] - 2)
		t:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - 2, -inset[2] - 2)
		t:SetHeight(1)
	end
	function P.sheen(h)
		local t = New(h, "sheen", "BACKGROUND", -4)
		UI.Mipped(t, LOOK.SHEEN)
		Theme.Tint(t, WHITE, LOOK.CLEAR.sheen)
		t:SetSize(1, 1)
		Art(t, LOOK.SHEEN)
	end
	function P.foot(h)
		local t, to, inset = New(h, "foot", "BACKGROUND", -3), h.to, h.inset
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", 0, 0, 0, LOOK.CLEAR.foot, 0, 0, 0, 0)
		t:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", inset[1] + 2, inset[4] + 2)
		t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - 2, inset[4] + 2)
		t:SetHeight(1)
	end
	function P.edge(h)
		local t = New(h, "edge", "BORDER")
		UI.Mipped(t, LOOK.EDGE)
		Slice(t, LOOK.EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.EDGE, nil, nil, LOOK.EDGE_SLICE)
	end
	function P.pane(h)
		local t = New(h, "pane", "BORDER")
		UI.Mipped(t, LOOK.PANE)
		Slice(t, LOOK.EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.PANE, nil, nil, LOOK.EDGE_SLICE)
	end
	function P.light(h)
		local t, to, inset = New(h, "light", "ARTWORK", 1), h.to, h.inset
		UI.Mipped(t, LOOK.LIGHT)
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + LOOK.LIGHT_IN, -inset[2])
		t:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - LOOK.LIGHT_IN, -inset[2])
		t:SetHeight(LOOK.LIGHT_H)
		Theme.Tint(t, UI.LookAccent(h), 1)
		t:SetAlpha(LOOK.REST)
		Art(t, LOOK.LIGHT)
	end
	-- Riveted: the brushing over the fill, the sheen over it, the lit grooves where the sheen falls (masked by
	-- it), the edge, and a row of rivets along each side (made and laid by LookFit).
	function P.brushed(h)
		local t = New(h, "brushed", "BACKGROUND", -5)
		UI.Mipped(t, LOOK.BRUSHED, "REPEAT", "REPEAT")
		Tiled(t)
		Out(h, t, -LOOK.RIVETED.inset)
		Art(t, LOOK.BRUSHED, "REPEAT", "REPEAT", nil, true)
	end
	function P.plateSheen(h)
		local t = New(h, "plateSheen", "BACKGROUND", -4)
		UI.Mipped(t, LOOK.METAL_SHEEN)
		Out(h, t, -LOOK.RIVETED.inset)
		Art(t, LOOK.METAL_SHEEN)
	end
	function P.brushedLit(h)
		local t = New(h, "brushedLit", "BACKGROUND", -3)
		UI.Mipped(t, LOOK.BRUSHED_LIT, "REPEAT", "REPEAT")
		Tiled(t)
		Out(h, t, -LOOK.RIVETED.inset)
		local mask = h.owner:CreateMaskTexture()
		UI.Mipped(mask, LOOK.METAL_SHEEN, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		Kin.Lay(h, mask, -LOOK.RIVETED.inset)   -- (a mask isn't shown or hidden: laid at once)
		t:AddMaskTexture(mask)
		h.litMask = mask
		Art(t, LOOK.BRUSHED_LIT, "REPEAT", "REPEAT", nil, true)
	end
	function P.metalEdge(h)
		local t = New(h, "metalEdge", "BORDER")
		UI.Mipped(t, LOOK.METAL_EDGE)
		Slice(t, LOOK.METAL_EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.METAL_EDGE, nil, nil, LOOK.METAL_EDGE_SLICE)
	end
	-- (A well's part made outside a dress is dressed as it is made: the dress dresses those it makes itself.)
	local function Zoned(h, name, t)
		if not h.dressing then Kin.DressWell(h, name, t) end
	end
	-- The content's well (a look's zones; laid by LookFit under the head and over the foot).
	function P.wellFill(h)
		local t = New(h, "wellFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "wellFill", t)
	end
	function P.well(h) Zoned(h, "well", New(h, "well", "BORDER", 1)) end
	-- Round a placed content the rim is the plate as a header is (laid by LookFit): the strip's band of darker
	-- steel at a header strip's strength (the look's, UI.LookAlpha), over the fill, in four pieces round the well.
	local RIMS = { "rimTop", "rimBottom", "rimLeft", "rimRight" }
	function P.rims(h)
		local rims = {}
		for i, name in ipairs(RIMS) do
			local t = New(h, name, "BACKGROUND", -2)   -- where a header's strip stands
			t:SetColorTexture(1, 1, 1, 1)
			rims[i] = t
		end
		h.rims = rims
		Zoned(h, "rims", rims)
	end
	-- A second well along the foot band (a look's zones.footWell): laid by LookFit under the band.
	function P.footFill(h)
		local t = New(h, "footFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "footFill", t)
	end
	function P.footWell(h) Zoned(h, "footWell", New(h, "footWell", "BORDER", 1)) end

	-- Whether some look shows the two parts at once (by its `parts`). The wells and rims go by the zones: always.
	local ZONED, LOOKS = { wellFill = true, well = true, rims = true, footFill = true, footWell = true }, { UI.LOOK_BUILT, KINDS }
	local function Together(a, b)
		if ZONED[a] then return true end
		for _, looks in ipairs(LOOKS) do
			for _, m in pairs(looks) do
				local parts = m.parts
				if parts and parts[a] and parts[b] then return true end
			end
		end
		return false
	end
	-- The part `name` on h, made now if it wasn't (and before it, the parts drawn under it in its layer that a look
	-- shows with it).
	function Kin.Make(h, name)
		local made = rawget(h, name)
		if made then return made end
		for _, before in ipairs(Kin.BEFORE[name]) do
			if rawget(h, before) == nil and Together(name, before) then P[before](h) end
		end
		P[name](h)
		-- (A housing over its content keeps its face's parts and those behind it on frames of their own.)
		if h.faceOn or h.behindOn then Kin.Faced(h) end
		return rawget(h, name)
	end
	-- Asking a housing for a part it hasn't made makes it.
	Kin.LAZY = { __index = function(h, key)
		local name = Kin.MADE_BY[key]
		if not name then return nil end
		Kin.Make(h, name)
		return rawget(h, key)
	end }
	-- A part shown (made if need be) or hidden (only if it was made). Returns it, or nil when there is none.
	function Kin.Show(h, name, on)
		local t
		if on then
			t = Kin.Make(h, name)
			t:Show()
		else
			t = rawget(h, name)
			if t then t:Hide() end
		end
		return t
	end
end

-- The regions of the other looks, on `owner`, fitted to `to` inside `inset` ({ left, top, right, bottom }).
-- Returns them as h; `make(name, region)` is told of each as it is made (a kit records them to restore), the rivets
-- too as LookFit makes them. The shared parts are made as a look first shows them (Kin.Make).
--   h.shade, h.halo, h.edge, h.pane, h.sky, h.sheen, h.foot, h.light; h.look is the look dressed
--   h.rivets            the rivets made so far; h.rivetLayer { layer, sublevel } the ones made later go on
function UI.LookBuild(owner, to, inset, make)
	local h = setmetatable({ owner = owner, to = to, inset = inset, make = make, accent = owner.shyAccent,
		options = owner.shyOptions, outs = {} }, Kin.LAZY)
	h.rivets, h.rivetLayer = {}, { "BORDER", 2 }
	h.zoneHead, h.zoneFoot = 0, 0
	-- The look kinds made on it (key -> their regions) and its pools (UI.LookKind, UI.LookPool).
	h.kinds, h.pools = {}, {}
	Kin.all[h] = true
	-- The parts that go by the piece's size follow it (a plate fitted to a texture, which has no size script,
	-- is fitted again whenever it is dressed).
	-- (Never on a frame the game shows with a secret: a script of ours there makes the game's own show fail.)
	if to.HasScript and not (Shy.IsScriptless and Shy.IsScriptless(to)) and to:HasScript("OnSizeChanged") then
		to:HookScript("OnSizeChanged", function() UI.LookFit(h) end)
	end
	return h
end

-- The least a piece may be, each way, for a nine slice of the looks' with margins `slice` (a texel a unit) laid
-- `reach` past it to draw true: its file is the two margins and the sliver (LookArt.SLIVER), and the game
-- squeezes the margins of a region smaller than its file. Every border a look draws keeps its width down to it.
function UI.LookLeast(slice, reach)
	return 2 * slice + LOOK.SLIVER - 2 * (reach or 0)
end

-- The parts of a housing that go by its size: the clear look's band of light (in from the left end; none when
-- the pane is too narrow for it), the sky in its top and the dark at its foot. The shade needs room for its
-- corners: on a piece smaller than that (a drawer's strip of a pull) the game squeezes them, and the soft shadow
-- turns into a hard dark slab standing out round the piece, so such a piece casts none. (A piece folded to its
-- header, UI.FOLDED, has the room.)
local SHADE_ROOM = UI.LookLeast(LOOK.SHADE_SLICE, LOOK.SHADE_REACH)
-- The rivets go on whole pixels: each is the cell drawn for its size on screen (LOOK.RIVET), a texel to a pixel,
-- its middle a whole number of pixels in from the edges it is laid from, so every rivet of every housing comes
-- out alike wherever the housing's edges fall. Laid again when the UI's scale or a HUD piece's changes.
local studded = setmetatable({}, { __mode = "k" })   -- housing -> true while it wears rivets
Kin.housingOf = setmetatable({}, { __mode = "k" })    -- owner frame -> its housing (a box scaled finds its own)
local function Rivet(h, i)
	local t = h.rivets[i]
	if not t then
		t = h.owner:CreateTexture(nil, h.rivetLayer[1], nil, h.rivetLayer[2])
		h.rivets[i] = t
		if h.make then h.make("rivet" .. i, t) end
		Kin.art[t] = { LOOK.RIVET }
	end
	return t
end
-- A region laid from `point` of `to` at x0, y0 to its bottom right at x1, y1.
function Kin.Span(region, to, point, x0, y0, x1, y1)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", to, point, x0, y0)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", x1, y1)
end
-- The rivets' rows: a row along each side, a rivet at each corner and the rest spread evenly about PERIOD apart.
-- Worked out in one table kept for it (a fit makes nothing). Returns how many it laid.
Kin.RIV = { band = {}, CORNER = { { "BOTTOMRIGHT", "BOTTOMLEFT" }, { "TOPRIGHT", "TOPLEFT" } } }
-- One rivet, its middle `a` half pixels in from the left or right edge and `b` from the top or foot: on a pixel's
-- middle or between two, each way (the cell drawn for it: the file's rows).
function Kin.Rivet(R, top, left, a, b)
	local RC, s, mid, per = LOOK.RIVET_CELLS, R.s, R.mid, R.per
	R.used = R.used + 1
	local rivet = Rivet(R.h, R.used)
	local x = left and floor(a / 2) - mid or floor((a + 1) / 2) - s + mid
	local y = top and floor(b / 2) - mid or floor((b + 1) / 2) - s + mid
	local v = (a % 2 == 0 and 1 or 0) + (b % 2 == 0 and 2 or 0)
	local point = R.CORNER[top and 2 or 1][left and 2 or 1]
	rivet:ClearAllPoints()
	rivet:SetPoint(point, R.to, point, left and R.x0 + x / per or -R.x1 - x / per, top and -R.y0 - y / per or R.y1 + y / per)
	rivet:SetSize(R.size, R.size)
	local v0 = v * (RC.most + 1)
	Kin.Again(rivet)   -- its art as it should be, whatever was done to it
	rivet:SetTexCoord(R.u / RC.w, (R.u + s) / RC.w, v0 / RC.h, (v0 + s) / RC.h)
	rivet:Show()
end
-- Along a side `long` pixels: the first middle `from` half pixels in from its start, the last `upto` in from its
-- end, the rest spread evenly between, each counted from the end it is nearer. Across: the top and foot rows (the
-- foot's when `low`); else the sides' rows, which hold the rivets between the corners'.
function Kin.RivetRow(R, long, from, upto, across, low)
	local band = R.band
	local span = 2 * long - from - upto
	local n = max(1, floor(span / R.step + 0.5))
	for i = 0, n do
		local near = i * 2 <= n
		local p = (near and from or upto) + floor((near and i or n - i) * span / n + 0.5)
		if across then
			Kin.Rivet(R, true, near, p, band[2])
			if low then Kin.Rivet(R, false, near, p, band[4]) end
		elseif i > 0 and i < n then
			Kin.Rivet(R, near, true, band[1], p)
			Kin.Rivet(R, near, false, band[3], p)
		end
	end
end
-- Each row's middle SEW in from its edge, or round a content placed in a well, half way across the rim between the
-- edge's bevel and the well. A well under a head keeps them to the head, and to a foot tall enough for a row.
function Kin.Rivets(h, w, tall, per, rim, around, foot)
	local RV, RC, R = LOOK.RIVETED, LOOK.RIVET_CELLS, Kin.RIV
	local s = min(RC.most, max(RC.least, floor(RV.row * per + 0.5)))
	R.h, R.to, R.per, R.used, R.s = h, h.to, per, 0, s
	R.mid, R.size = floor(s / 2), s / per                      -- the rivet's middle in its cell, in texels
	R.u = (s - RC.least) * (s + RC.least + 1) / 2              -- the cell's left in the file
	local inset = h.inset
	R.x0, R.y0, R.x1, R.y1 = inset[1], inset[2], inset[3], inset[4]
	-- Where a row's middles stand in from each edge { left, top, right, bottom }, in half pixels.
	local band, sew = R.band, floor(2 * RV.sew * per + 0.5)
	for i = 1, 4 do band[i] = rim and floor(RV.edge * per + rim[i] + 0.5) or sew end
	R.step = 2 * RV.period * per
	Kin.RivetRow(R, w * per, band[1], band[3], true, around or foot >= 2 * RV.sew + 1)
	if around then Kin.RivetRow(R, tall * per, band[2], band[4], false) end
	R.h, R.to = nil, nil
	return R.used
end
-- Fitted only when what it goes by changed: the piece's size, the pixels a unit, its head and its foot, or its
-- fill put away or brought back. A housing's size script runs at every step of a glide, a title's words are set
-- again and again, and a new scale anywhere asks every housing: each costs a few readings unless something of
-- its own moved. `again`: fitted whatever it read (it was dressed, or what stands in it changed: its content, its
-- foot's words, its title).
Kin.FIT_HIDES = { "shade", "sheen", "wellFill", "well", "footFill", "footWell" }
Kin.fitClock, Kin.dressClock = Shy.Clock("look: a housing fitted", "ShyCore"), Shy.Clock("look: a housing dressed", "ShyCore")
function UI.LookFit(h, again)
	local to, inset, told = h.to, h.inset, h.told
	local w, tall, per
	if told then
		w, tall, per = told[1], told[2], told[3]
	else
		w, tall = to:GetWidth(), to:GetHeight()
	end
	if not (w and tall) then return end
	w, tall = w - inset[1] - inset[3], tall - inset[2] - inset[4]
	if tall <= 0 then return end
	if not told then per = UI.Per(h.owner) end   -- pixels a unit
	-- Its edge's art on whole pixels at this scale (Kin.Lay): laid again only when the scale changed.
	if h.per ~= per then
		h.per, h.crisp = per, per and UI.Crisp(per) or nil
		Kin.LayAll(h)
		UI.HeadLay(h)
	end
	local away = h.fill ~= nil and not h.fill:IsShown()
	local head, foot = h.zoneHead or 0, h.zoneFoot or 0
	local was = h.fitted
	if not was then
		was = {}
		h.fitted = was
	elseif not again and was[1] == w and was[2] == tall and was[3] == per and was[4] == head and was[5] == foot and was[6] == away then
		return
	end
	was[1], was[2], was[3], was[4], was[5], was[6] = w, tall, per, head, foot, away
	local began = debugprofilestop()
	-- A housing its owner has put away (its fill hidden: chat's panel for a width no longer used) is fitted but
	-- shows nothing: what goes by its size is only shown again when it is dressed again.
	if away then
		for _, key in ipairs(Kin.FIT_HIDES) do Kin.Show(h, key, false) end
		for _, t in ipairs(h.rivets) do t:Hide() end
		for _, t in ipairs(rawget(h, "rims") or Kin.NONE_LIST) do t:Hide() end
		Kin.Unkindle(h)
		if UI.Meet then UI.Meet.Fitted(h) end
		return
	end
	-- (The fill is solved against the shade while it shows: painted again when that changes, so a piece too small
	-- for it is as dense as one with it.)
	local shadeOn = h.shaded == true and w >= SHADE_ROOM and tall >= SHADE_ROOM
	Kin.Show(h, "shade", shadeOn)
	if shadeOn ~= h.shadeOn then
		h.shadeOn = shadeOn
		Kin.Refill(h)
	end
	-- (The sheen's band runs corner to corner of its file: its middle rows alone, so the band leaves the pane through
	-- its top and foot, never cut square at its sides.) Each of these only once its look has made it.
	local at, wide = 2 + w * LOOK.CLEAR.at, tall * LOOK.CLEAR.wide
	local sheen = UI.LookShows(h, "sheen") and at + wide <= w - 2
	local glint = sheen and Kin.Make(h, "sheen") or rawget(h, "sheen")
	if glint then
		glint:ClearAllPoints()
		glint:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + at, -inset[2] - 2)
		glint:SetSize(wide, max(1, tall - 4))
		glint:SetShown(sheen)
		if sheen then glint:SetTexCoord(0, 1, LOOK.CLEAR.band[1], LOOK.CLEAR.band[2]) end
	end
	local sky, low = rawget(h, "sky"), rawget(h, "foot")
	if sky then sky:SetHeight(max(1, tall * LOOK.CLEAR.down)) end
	if low then low:SetHeight(max(1, min(LOOK.CLEAR.footH, tall * 0.3))) end
	-- The content's well, when the look sinks it: under a head, flush under it, IN in from the sides and from the
	-- foot (just over a foot band when there is one); round a content its owner placed (UI.LookContent), GAP
	-- round it, its edges whole pixels in from the plate's (`rim`, { left, top, right, bottom }).
	local zone = UI.LOOK_ZONES[h.look]
	local well = zone and zone.well
	local keep = h.content
	local rim, l, t, r, b
	if well and keep and per then
		rim = h.rimOwn or {}
		h.rimOwn = rim
		for i = 1, 4 do rim[i] = max(0, floor((keep[i] - well.GAP) * per + 0.5)) end
		l, t, r, b = rim[1] / per, rim[2] / per, rim[3] / per, rim[4] / per
	elseif well and head > 0 then
		l, t, r, b = well.IN, head, well.IN, foot > 0 and foot + 1 or well.IN
	end
	local sunk = l ~= nil and w - l - r > 2 * well.slice and tall - t - b > 2 * well.slice
	if sunk then
		Kin.Span(h.wellFill, to, "TOPLEFT", inset[1] + l, -inset[2] - t, -inset[3] - r, inset[4] + b)
		Kin.Span(h.well, to, "TOPLEFT", inset[1] + l, -inset[2] - t, -inset[3] - r, inset[4] + b)
	else
		rim = nil
	end
	Kin.Show(h, "wellFill", sunk)
	Kin.Show(h, "well", sunk)
	-- The foot band's own well (zones.footWell): under the band, IN in from the sides and the foot, a seam's two units
	-- clear of the content's well over it.
	local footWell = zone and zone.footWell
	local floored = footWell ~= nil and foot > 0 and w > 2 * (footWell.IN + footWell.slice) and foot - 1 - footWell.IN > 2 * footWell.slice
	if floored then
		local x0, y0, x1, y1 = inset[1] + footWell.IN, inset[4] + foot - 1, -inset[3] - footWell.IN, inset[4] + footWell.IN
		Kin.Span(h.footFill, to, "BOTTOMLEFT", x0, y0, x1, y1)
		Kin.Span(h.footWell, to, "BOTTOMLEFT", x0, y0, x1, y1)
	end
	Kin.Show(h, "footFill", floored)
	Kin.Show(h, "footWell", floored)
	-- Round a placed content the rim is the plate as a header is: the strip's band of darker steel (h.rims) over
	-- the fill, which stays whole, as a header's strip lies over its piece's fill. A look kind may wear none.
	local kind = KINDS[h.look]
	local rimPx = rim
	if kind and kind.rims == false then rim = nil end
	if rim then
		local n = LOOK.RIVETED.inset
		local x0, y0, x1, y1 = inset[1] + n, inset[2] + n, inset[3] + n, inset[4] + n   -- the plate, in under the edge
		local top, bottom, left, right = h.rims[1], h.rims[2], h.rims[3], h.rims[4]
		for _, region in ipairs(h.rims) do region:ClearAllPoints() end
		top:SetPoint("TOPLEFT", to, "TOPLEFT", x0, -y0)
		top:SetPoint("BOTTOMRIGHT", to, "TOPRIGHT", -x1, -inset[2] - t)
		bottom:SetPoint("TOPLEFT", to, "BOTTOMLEFT", x0, inset[4] + b)
		bottom:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x1, y1)
		left:SetPoint("TOPLEFT", to, "TOPLEFT", x0, -inset[2] - t)
		left:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", inset[1] + l, inset[4] + b)
		right:SetPoint("TOPLEFT", to, "TOPRIGHT", -inset[3] - r, -inset[2] - t)
		right:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x1, inset[4] + b)
	end
	for _, region in ipairs(rawget(h, "rims") or Kin.NONE_LIST) do region:SetShown(rim ~= nil) end
	-- The rivets: a row along each side, a rivet at each corner and the rest spread evenly about PERIOD apart;
	-- the sides' rows hold the rivets between the corners'. Each row's middle SEW in from its edge, or round a
	-- content placed in a well, half way across the rim between the edge's bevel and the well. None on a piece
	-- too small for them, and a well under a head keeps them to the head, and to a foot tall enough for a row.
	local RV = LOOK.RIVETED
	local used = 0
	if per and UI.LookSays("rivets", h.look) and w >= RV.least and tall >= RV.least then
		used = Kin.Rivets(h, w, tall, per, rim, not sunk or rim ~= nil, foot)
	end
	for i = used + 1, #h.rivets do h.rivets[i]:Hide() end
	-- (Fitted again at a new scale: its rivets, and its edge's art laid on the pixels, Kin.Lay.)
	studded[h] = (used > 0 or (h.outs and next(h.outs) ~= nil)) or nil
	Kin.housingOf[h.owner] = h
	-- A look kind lays what goes by size itself (and again when the scale changes: it may lay on whole pixels).
	if kind and kind.fit then
		local g = h.fitting or {}
		h.fitting = g
		g.w, g.tall, g.per, g.head, g.foot, g.inset, g.to = w, tall, per, head, foot, inset, to
		g.texel = kind.crisp and h.crisp or 1   -- units a texel of its edge's art is drawn at (UI.LookBox)
		g.sunk, g.rim, g.content, g.footInfo, g.title, g.titleOwn = sunk, rimPx, keep, h.footInfo, h.titleText, h.titleOwn
		-- Whether its content stands clear of the look's work inside the edge (a window's body: UI.Body). A look
		-- lays that work (an inset band) only where it is: on any other piece it would lie under what the piece holds.
		g.cleared = h.owner.shyBody ~= nil
		if sunk then
			local gw = h.fittingWell or {}
			h.fittingWell = gw
			gw[1], gw[2], gw[3], gw[4] = l, t, r, b
			g.well = gw
		else
			g.well = nil
		end
		kind.fit(h, g)
		studded[h] = true
	end
	Kin.LayShown(h)
	-- (Its corners against another piece's: looked at next frame, with every other fitted in this one.)
	if UI.Meet then UI.Meet.Fitted(h) end
	Kin.fitClock:Lap(debugprofilestop() - began)
end

-- A housing on a piece that can't be measured (a nameplate: UI.Panel's `told`) is told its size instead: `w` by
-- `tall` units, `per` pixels a unit. Fitted again at once.
function UI.LookTell(h, w, tall, per)
	local told = h.told or {}
	h.told = told
	told[1], told[2], told[3] = w, tall, per
	UI.LookFit(h)
end

-- A housing's zones (UI.LOOK_ZONES): how tall its head is (top edge down to its line's foot) and its foot (a band
-- along the bottom: chat's typing row while it is open). nil keeps what it was. Fitted again at once.
function UI.LookZones(h, head, foot)
	if not h then return end
	if head then h.zoneHead = head end
	if foot then h.zoneFoot = foot end
	UI.LookFit(h)
end

-- What stands in a housing's foot band, for a look that wears it its own way (a typing row's voice: { color =
-- { r, g, b }, voice = "say" | "yell" | "whisper" | "emote" | "channel", idle = true while the box isn't focused,
-- field = { left, right, mid } where its words stand: units in from the left and right edges of the housing's rect (its
-- `to`, before any inset) to where they start and end, and down from the band's top to their middle, or nil }), or nil. A look kind reads it as g.footInfo;
-- one with `ownsFoot` draws the band itself, framed round the field (UI.LookOwnsFoot: its owner puts its own seam and
-- light away and keeps its words where they are).
function UI.LookFoot(h, info)
	if not h then return end
	-- (Told at every change of the box, a new list each time: fitted again only for one that says something else.)
	local was = h.footInfo
	if was == info then return end
	if was and info and was.voice == info.voice and was.idle == info.idle then
		local a, b, f, g = was.color, info.color, was.field, info.field
		local same = a == b or (a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3])
		if same and (f == g or (f and g and f.left == g.left and f.right == g.right and f.mid == g.mid)) then
			h.footInfo = info
			return
		end
	end
	h.footInfo = info
	UI.LookFit(h, true)
end

function UI.LookOwnsFoot(h)
	local kind = h and KINDS[h.look]
	return kind ~= nil and kind.ownsFoot == true
end

-- The words a housing's head is titled with (a font string), for a look that sets its title off on a ground of its own
-- (a caption box sized to the words): fitted again whenever the words change. `own`: the words are ours (UI.TitleText),
-- so the look may ink them for its ground; a game window's title is inked by its kit (UI.TitleInk) instead. A head
-- naming none (tabs, toggles, counts) has nothing set off: what stands there keeps the head's plain ground.
UI.LOOK_TITLED = setmetatable({}, { __mode = "k" })   -- font string -> the housing it titles
function UI.LookTitle(h, fs, own)
	if not h then return end
	h.titleText, h.titleOwn = fs, fs ~= nil and own == true
	if fs then
		if not UI.LOOK_TITLED[fs] then
			-- (Words set again as they were, as a piece refreshing itself does, change nothing: only for a look
			-- that sets its title off, and only words that read, show or measure otherwise, are a reason to fit.)
			local function Again()
				local by = UI.LOOK_TITLED[fs]
				if not (by and by.titleText == fs) then return end
				local kind = KINDS[by.look]
				if not (kind and kind.title) then return end
				local said, shown, wide = fs:GetText(), fs:IsShown(), fs:GetUnboundedStringWidth()
				local known = not issecretvalue(said) and not issecretvalue(shown) and not issecretvalue(wide)
				if known and said == by.titleSaid and shown == by.titleShown and wide == by.titleWide then return end
				by.titleSaid, by.titleShown, by.titleWide = nil, nil, nil
				if known then by.titleSaid, by.titleShown, by.titleWide = said, shown, wide end
				UI.LookFit(by, true)
			end
			hooksecurefunc(fs, "SetText", Again)
			hooksecurefunc(fs, "SetFormattedText", Again)
		end
		UI.LOOK_TITLED[fs] = h
	end
	h.titleSaid = nil
	UI.LookFit(h, true)
end

-- The ink of a head's title words in the look worn, resolved now: a look that sets its title off says what reads on
-- that ground (its `titleInk`), else `base` (a palette table or a color function). For words the core doesn't letter
-- (a game window's title through kit:Head, repainted on SHY_THEME as kit paint is).
function UI.TitleInk(base)
	local kind = KINDS[Theme.Look()]
	if kind and kind.titleInk then return kind.titleInk() end
	local r, g, b = Color(base)
	return r, g, b
end

-- Where a housing's content stands (the console's buttons): in from its edges, { left, top, right, bottom } in
-- units, or nil for none said. A look with a well sinks it there and rivets the rim round it (LookFit). Fitted
-- again when it moves.
function UI.LookContent(h, keep)
	if not h then return end
	local was = h.content
	if keep and was and keep[1] == was[1] and keep[2] == was[2] and keep[3] == was[3] and keep[4] == was[4] then return end
	if not keep and not was then return end
	-- (Kept as a copy, the housing's own table written over: a drawer's slide sets it every step.)
	if keep then
		local own = h.contentOwn or {}
		h.contentOwn = own
		own[1], own[2], own[3], own[4] = keep[1], keep[2], keep[3], keep[4]
		h.content = own
	else
		h.content = nil
	end
	UI.LookFit(h, true)
end

-- A header's accent line by look, its height the same in every one: Forged and Glass as it is; Frosted
-- etched, lighter; on the slab lit full, with a flare of your color rising from its middle into the strip
-- (the very light a window's open tab is lit with: the same wash, laid over the slab, brightest at the
-- line and gone before the strip's top), the line itself crisp under it. `strip`: the flare fills it; with
-- none it stands FLARE_H tall. (An inner piece's line is its housing's: Shy.Skin dresses it through this too.)
local FLARE_H, FLARE_ALPHA = 18, 1
local flares = setmetatable({}, { __mode = "k" })   -- flare texture -> { from, to } (its alpha at each end)
local function Flare(t, ends)
	local r, g, b = Color(t.shyAccent or Theme.Accent)
	Shy.Gradient(t, "HORIZONTAL", r, g, b, ends[1] * FLARE_ALPHA, r, g, b, ends[2] * FLARE_ALPHA)
end
do
	local function Reflare(t)
		local ends = flares[t]
		if ends then Flare(t, ends) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(flares, Reflare) end)
end
-- What a look lays over a line (the riveted trim, the eclipse's flare, a look kind's own) and its marks are shown with
-- the line: one hidden by its owner (a docked card's, the line of a panel put away, a kit's restored) takes them with it.
local function Over(line)
	if line.shyTrim then line.shyTrim:SetShown(line.shyTrimmed == true and line:IsShown()) end
	if line.shyMarks then line.shyMarks:SetShown(line:IsShown()) end
	if line.shyFlare then
		for _, t in ipairs(line.shyFlare) do t:SetShown(line.shyFlared == true and line:IsShown()) end
	end
	if line.shyKinds then
		for key, regions in pairs(line.shyKinds) do
			local on = key == line.shyKindOn and line:IsShown()
			for _, t in ipairs(regions) do t:SetShown(on) end
		end
	end
end
local function Follow(line)
	if line.shyFollowed then return end
	line.shyFollowed = true
	local function Again() Over(line) end
	hooksecurefunc(line, "Show", Again)
	hooksecurefunc(line, "Hide", Again)
	hooksecurefunc(line, "SetShown", Again)
end

-- A header's line in whole screen pixels: UI.LINE rounded up. Two units are rarely a whole number of pixels,
-- and the game rounds a line's edges to the pixel grid wherever it falls, so the same line came out two pixels
-- in one header and three in the next. Fitted again when the UI's scale or a HUD piece's changes.
-- UI.LineHeight(region): that height in units where `region` stands (a region of the game's, placed by a kit, takes it
-- once); UI.LineFit(line) gives it to a line of our own and keeps it so.
local fitted = setmetatable({}, { __mode = "k" })
function UI.LineHeight(region)
	local per = UI.Per(region)
	if not per then return UI.LINE end
	return max(1, math.ceil(UI.LINE * per - 0.05)) / per
end
-- UI.LineFit(line, false): let go of it (an owner that sets a line's thickness itself: a list's section rule).
function UI.LineFit(line, fit)
	if fit == false then
		fitted[line] = nil
		return
	end
	fitted[line] = true
	line:SetHeight(UI.LineHeight(line))
end
-- A glyph in whole screen pixels: `units` square, rounded to the nearest pixel where it stands (never under
-- one), and drawn on the pixel grid, so a glyph's edges fall on pixels and two of a size are drawn alike
-- wherever they stand. Fitted again when the UI's scale or a HUD piece's changes.
--   UI.GlyphFit(texture, units)
local glyphs = setmetatable({}, { __mode = "k" })
function UI.GlyphFit(texture, units)
	glyphs[texture] = units
	local side = UI.Px(units, UI.Per(texture), 1)
	texture:SetSize(side, side)
	texture:SetSnapToPixelGrid(true)
	texture:SetTexelSnappingBias(0)
end
-- A small box in whole screen pixels (a talent's rank pip): w by h units, each rounded to the nearest pixel where it
-- stands (never under one), drawn on the pixel grid. A box's units are rarely whole pixels: a 5 by 3 pip at 1.22
-- pixels a unit came out 6 or 7 wide and soft at its edges. UI.BoxPixels(region, units) is that rounding alone, for
-- the gap between boxes laid in a row. Fitted again when the UI's scale or a HUD piece's changes.
--   UI.BoxFit(texture, w, h)
local boxes = setmetatable({}, { __mode = "k" })
function UI.BoxPixels(region, units)
	return UI.Px(units, UI.Per(region), 1)
end
function UI.BoxFit(texture, w, h)
	local box = boxes[texture] or {}
	box[1], box[2] = w, h
	boxes[texture] = box
	texture:SetSize(UI.BoxPixels(texture, w), UI.BoxPixels(texture, h))
	texture:SetSnapToPixelGrid(true)
	texture:SetTexelSnappingBias(0)
end

-- A badge: a count on a faint wash of its meaning color, a glyph before it when one says what is counted (a
-- group head's skill-ups and ready ones, a batch's points so far). Sized to what it says.
--   local b = UI.Badge(parent)    b:Set({ text, color, glyph, turn })    b.fill, b.glyph, b.text
function UI.Badge(parent)
	local b = CreateFrame("Frame", nil, parent)
	b:SetHeight(16)
	b.fill = b:CreateTexture(nil, "ARTWORK")
	b.fill:SetAllPoints()
	b.fill:SetColorTexture(1, 1, 1, 1)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.GlyphFit(b.glyph, 8)
	b.glyph:SetPoint("LEFT", 6, 0)
	b.text = UI.Words(b, UI.NameFont(UI.TYPE.small))
	function b:Set(item)
		self.glyph:SetShown(item.glyph ~= nil)
		if item.glyph then
			UI.Mipped(self.glyph, item.glyph)
			self.glyph:SetRotation(item.turn or 0)
			UI.Tint(self.glyph, item.color)
		end
		self.text:SetText(item.text or "")
		UI.Ink(self.text, item.color)
		self.text:ClearAllPoints()
		self.text:SetPoint("LEFT", item.glyph and 17 or 6, 0)
		UI.Paint(self.fill, item.color, 0.14)
		self:SetWidth(math.ceil(self.text:GetStringWidth()) + (item.glyph and 23 or 12))
	end
	return b
end

-- A group's head: where a group of rows begins in a list (a zone's quests on the quest card, a profession's
-- categories). A band under a hairline, the name over a dim line of what is in it, the fold on the rail, a glow
-- under the mouse. Open, its rows hang under it on a faint wash, with a rail of the hover color from the fold down
-- to the last of them and, when asked, a short branch into each. Rails and branches stand on whole screen pixels,
-- the rail ending where the last branch does, and are fitted again when the UI's scale changes.
--   local h = UI.GroupHead(parent, opts)
--     height (32), rail (23: the rail's middle from the left), gutter (46: where the words begin), right (8),
--     title (12), sub (10), fold (a region of yours, or function(h) making it, on the rail instead of the family's
--     UI.FoldMark; h:SetOpen calls its :Set("open"|"shut") and the hover its :SetHovered(on) when it has them),
--     foldSize (22, the quest card's), branches (where a branch ends, from the left: a branch into each row),
--     line (one line: the name on the band's middle, what is in it as badges at the right), click(h, mouse),
--     tip(h) -> title, text, opts
--   h:Set(name, sub)       h:SetOpen(open)       h:SetAccent(color | nil): a wash of a meaning color from the left
--   h:SetBadges({ { text, color, glyph, turn } ... })   counts at the right, the first rightmost
--   h:Hang(depth, nodes)   its rows: `depth` units under the head (the wash), `nodes` each row's middle down from
--                          the head's top (the rail runs to the last); h:Hang() takes them away
--   h.text, h.sub, h.fold, h.band, h.glow
do
	local heads = setmetatable({}, { __mode = "k" })
	local function Color(c)
		if c.GetRGB then return c:GetRGB() end
		return c[1] or c.r, c[2] or c.g, c[3] or c.b
	end
	local function Snapped(t)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		return t
	end
	local function Lay(h)
		local o, nodes = h.opts, h.nodes
		local thick = UI.BoxPixels(h, 2)
		local railX = o.rail - thick / 2
		local from = o.height / 2 + o.foldSize / 2
		local last = nodes and nodes[#nodes]
		h.wash:SetShown(h.depth ~= nil and h.depth > 0)
		if h.depth and h.depth > 0 then h.wash:SetHeight(h.depth) end
		-- The rail closes on the last branch's foot, so the two meet in a corner and neither runs past the other.
		local foot = last and (last + (o.branches and thick / 2 or 0))
		local long = foot and foot - from or 0
		h.rail:SetShown(long > 0)
		if long > 0 then
			h.rail:ClearAllPoints()
			h.rail:SetPoint("TOPLEFT", h, "TOPLEFT", railX, -from)
			h.rail:SetSize(thick, long)
		end
		local n = (o.branches and nodes) and #nodes or 0
		for i = 1, n do
			local b = h.twigs[i]
			if not b then
				b = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 1))
				UI.Paint(b, C.hot, 0.3)
				h.twigs[i] = b
			end
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", h, "TOPLEFT", railX + thick, -(nodes[i] - thick / 2))
			b:SetSize(max(1, o.branches - railX - thick), thick)
			b:Show()
		end
		for i = n + 1, #h.twigs do h.twigs[i]:Hide() end
		if h.edge:IsShown() then h.edge:SetWidth(thick) end
	end
	local function Hover(h, on)
		h.glow:SetShown(on)
		UI.Ink(h.text, on and C.hot or C.text)
		if h.fold.SetHovered then h.fold:SetHovered(on) end
		if on and h.opts.tip then
			local title, text, opts = h.opts.tip(h)
			if title then UI.Tip(h, title, text, opts or { side = "LEFT" }) end
		elseif not on then
			UI.TipHide(h)
		end
	end
	function UI.GroupHead(parent, opts)
		opts = opts or {}
		local o = { height = opts.height or 32, rail = opts.rail or 23, gutter = opts.gutter or 46, right = opts.right or 8,
			foldSize = opts.foldSize or 22, branches = opts.branches, tip = opts.tip, click = opts.click, line = opts.line }
		local h = CreateFrame("Frame", nil, parent)
		h.opts, h.twigs = o, {}
		h:SetHeight(o.height)
		h.band = h:CreateTexture(nil, "BACKGROUND")
		h.band:SetAllPoints()
		UI.Paint(h.band, C.row, 0.9)
		h.accent = h:CreateTexture(nil, "BACKGROUND", nil, 1)
		h.accent:SetAllPoints()
		h.accent:SetColorTexture(1, 1, 1, 1)
		h.accent:Hide()
		h.edge = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 3))
		h.edge:SetPoint("TOPLEFT")
		h.edge:SetPoint("BOTTOMLEFT")
		h.edge:SetColorTexture(1, 1, 1, 1)
		h.edge:Hide()
		h.rule = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 4))
		h.rule:SetHeight(1)
		h.rule:SetPoint("TOPLEFT")
		h.rule:SetPoint("TOPRIGHT")
		UI.Paint(h.rule, C.border, UI.RULE.line)
		h.glow = h:CreateTexture(nil, "BACKGROUND", nil, 2)
		h.glow:SetAllPoints()
		UI.Paint(h.glow, C.hot, UI.HOVER.row)
		h.glow:Hide()
		-- The group under it: the wash from the head's foot down, the rail and branches on the head (so they move with it).
		h.wash = h:CreateTexture(nil, "BACKGROUND", nil, -1)
		h.wash:SetPoint("TOPLEFT", h, "BOTTOMLEFT")
		h.wash:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT")
		UI.Paint(h.wash, C.hot, UI.HOVER.open)
		h.wash:Hide()
		h.rail = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 1))
		UI.Paint(h.rail, C.hot, 0.55)
		h.rail:Hide()
		-- The fold: the family's fold mark (UI.FoldMark, the quest card's), or yours.
		local fold = opts.fold
		if type(fold) == "function" then fold = fold(h) end
		h.fold = fold or UI.FoldMark(h, o.foldSize)
		h.fold:ClearAllPoints()
		h.fold:SetPoint("CENTER", h, "TOPLEFT", o.rail, -o.height / 2)
		-- The words: the name over what is in it; or, on one line, the name on the band's middle and what is in it as
		-- badges at the right (h:SetBadges).
		h.badges = {}
		h.text = UI.Text(h, "", opts.title or UI.TYPE.body, true)
		h.text:SetJustifyH("LEFT")
		h.text:SetWordWrap(false)
		if o.line then
			h.text:SetPoint("LEFT", h, "LEFT", o.gutter, 0)
		else
			h.text:SetPoint("TOPLEFT", o.gutter, -4)
		end
		h.text:SetPoint("RIGHT", h, "RIGHT", -o.right, 0)
		h.sub = UI.Text(h, "", opts.sub or UI.TYPE.small, false, C.dim)
		h.sub:SetPoint("TOPLEFT", o.gutter, -(o.height - 13))
		h.sub:SetPoint("RIGHT", h, "RIGHT", -o.right, 0)
		h.sub:SetJustifyH("LEFT")
		h.sub:SetWordWrap(false)
		h:EnableMouse(true)
		h:SetScript("OnEnter", function(self) Hover(self, true) end)
		h:SetScript("OnLeave", function(self) Hover(self, false) end)
		h:SetScript("OnMouseUp", function(self, mouse)
			if self.opts.click then self.opts.click(self, mouse) end
		end)

		function h:Set(name, sub)
			self.text:SetText(name or "")
			self.sub:SetText(sub or "")
			self.sub:SetShown(sub ~= nil and sub ~= "")
		end
		function h:SetOpen(open)
			self.open = open == true
			if self.fold.Set then self.fold:Set(self.open and "open" or "shut") end
		end
		-- Badges at the right, the first rightmost: { text, color, glyph } each (a count in a meaning color, a glyph
		-- before it); the name gives way to them.
		function h:SetBadges(list)
			local x = self.opts.right
			for i, item in ipairs(list or {}) do
				local b = self.badges[i]
				if not b then
					b = UI.Badge(self)
					self.badges[i] = b
				end
				b:Set(item)
				b:ClearAllPoints()
				b:SetPoint("RIGHT", self, "RIGHT", -x, 0)
				b:Show()
				x = x + b:GetWidth() + 4
			end
			for i = #(list or {}) + 1, #self.badges do self.badges[i]:Hide() end
			self.text:SetPoint("RIGHT", self, "RIGHT", -(x + 2), 0)
		end
		function h:SetAccent(color)
			if self.accentColor == color then return end
			self.accentColor = color
			self.accent:SetShown(color ~= nil)
			self.edge:SetShown(color ~= nil)
			if not color then return end
			local r, g, b = Color(color)
			Shy.Gradient(self.accent, "HORIZONTAL", r, g, b, 0.14, r, g, b, 0)
			self.edge:SetVertexColor(r, g, b, 0.8)
			self.edge:SetWidth(UI.BoxPixels(self, 2))
		end
		function h:Hang(depth, nodes)
			-- (Laid only when it changes: a list lays its groups out often.)
			local same = depth == self.depth and (nodes == nil) == (self.nodes == nil)
			if same and nodes then
				same = #nodes == #self.nodes
				for i = 1, #nodes do same = same and nodes[i] == self.nodes[i] end
			end
			if same then return end
			self.depth, self.nodes = depth, nodes
			Lay(self)
		end
		h:SetOpen(false)
		heads[h] = true
		return h
	end
	function UI.GroupRefit()
		for h in pairs(heads) do Lay(h) end
	end
	-- One frame laid again if it is a group head (a box scaled: only what stands in it).
	function UI.GroupLay(f)
		if heads[f] then Lay(f) end
	end
end

-- A row of choices, one picked (the pick is the primary): a list's filter, the kinds of a search.
--   local s = UI.Segments(parent, labels, onSelect(i), opts)
--     opts.width: the row spread evenly over it (else each as wide as its words), opts.height (24)
--   s:Select(i)   s:SetLabel(i, text)   s:SetCount(i, n | nil): a dim number after the words   s.buttons
--   s:SetOffered(i, on): a choice with nothing in it leaves the row, and the rest close up   s:Offered(): how many stand
--   s:Add(label): one more choice at the end
do
	local GAP = 4
	local function Fit(s)
		local o = s.opts
		local at, n = 0, 0
		for _, b in ipairs(s.buttons) do
			if not b.out then n = n + 1 end
		end
		local each = o.width and n > 0 and (o.width - GAP * (n - 1)) / n
		for _, b in ipairs(s.buttons) do
			if not b.out then
				local words = b.text:GetStringWidth() + (b.count:IsShown() and b.count:GetStringWidth() + 4 or 0)
				b:SetWidth(each or (words + 22))
				b.text:ClearAllPoints()
				b.text:SetPoint("CENTER", b, "CENTER", -(b.count:IsShown() and (b.count:GetStringWidth() + 4) / 2 or 0), 0)
				b:ClearAllPoints()
				b:SetPoint("LEFT", s, "LEFT", at, 0)
				at = at + b:GetWidth() + GAP
			end
		end
		s.offered = n
		s:SetWidth(max(1, at - GAP))
	end
	function UI.Segments(parent, labels, onSelect, opts)
		local s = CreateFrame("Frame", nil, parent)
		s.opts = opts or {}
		s:SetHeight(s.opts.height or 24)
		s.buttons = {}
		local function Make(label)
			local i = #s.buttons + 1
			local b = UI.Button(s, label, 10, function()
				s:Select(i)
				onSelect(i)
			end)
			b:SetHeight(s.opts.height or 24)
			b.count = UI.Words(b, UI.NameFont(UI.TYPE.small))
			b.count:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
			b.count:Hide()
			s.buttons[i] = b
			return b
		end
		for _, label in ipairs(labels) do Make(label) end
		-- One more choice at the end, the pick kept (a row made a button at a time, over a page's steps).
		function s:Add(label)
			Make(label)
			Fit(self)
			if self.selected then self:Select(self.selected) end
		end
		function s:Select(i)
			self.selected = i
			for j, b in ipairs(self.buttons) do
				b:SetPrimary(j == i)
				UI.Ink(b.text, j == i and C.onFill or C.dim)
				UI.Ink(b.count, j == i and C.onFill or C.dim, 0.7)
			end
		end
		function s:SetLabel(i, text)
			local b = self.buttons[i]
			if not b or b.text:GetText() == text then return end
			b.text:SetText(text)
			Fit(self)
		end
		function s:SetCount(i, n)
			local b = self.buttons[i]
			if not b then return end
			local text = n and tostring(n) or nil
			if b.count:IsShown() == (text ~= nil) and b.count:GetText() == text then return end
			b.count:SetText(text or "")
			b.count:SetShown(text ~= nil)
			Fit(self)
		end
		function s:SetOffered(i, on)
			local b = self.buttons[i]
			on = on and true or false
			if not b or (not b.out) == on then return end
			b.out = not on or nil
			b:SetShown(on)
			Fit(self)
		end
		function s:Offered() return self.offered end
		Fit(s)
		s:Select(1)
		return s
	end
end

local function Refit()
	for line in pairs(fitted) do UI.LineFit(line) end
	for texture, units in pairs(glyphs) do UI.GlyphFit(texture, units) end
	for texture, box in pairs(boxes) do UI.BoxFit(texture, box[1], box[2]) end
	for h in pairs(studded) do UI.LookFit(h) end
	UI.GroupRefit()
end
-- (The whole screen's scale: everything again. A HUD piece's own scale: only what stands in it, walked down from
-- it with the rivets, below.)
local refit = CreateFrame("Frame")
refit:RegisterEvent("UI_SCALE_CHANGED")
refit:RegisterEvent("DISPLAY_SIZE_CHANGED")
refit:SetScript("OnEvent", Shy.Clocked("ui: fitted again for the screen's scale", Refit))

-- What stands in a header (a title, a count, a tab, a button): its `point` on the header's middle (where every
-- header's words stand: between its lip and its line), on `side` of it ("LEFT", "RIGHT" or "CENTER"), `x` along.
-- `house` is any header's owner: a UI.Panel with a title, or a kit plate's set with one (a docked piece places its
-- controls in the header of the housing it stands in this way, whichever that is).
--   UI.OnHead(count, "RIGHT", house, "RIGHT", -PAD)
-- UI.HeadPoint gives the same as an anchor, { point, to, relativePoint, x, y }: for a kit's Place (a region of the
-- game's, put back when the kit lets go).
-- (Kin.HeadAt: the same five as values, for a part stood at once: nothing made.)
Kin.EDGE_OF = { LEFT = "TOPLEFT", RIGHT = "TOPRIGHT", CENTER = "TOP" }
function Kin.HeadAt(point, house, side, x)
	local to, y = house, house.shyHeadMid
	if not y then to, y = house.headTo, house.headY end
	if not y then y = UI.HeadMid(house) end
	side = side or "LEFT"
	return point, to, Kin.EDGE_OF[side] or ("TOP" .. side), x or 0, -y
end
function UI.HeadPoint(point, house, side, x)
	return { Kin.HeadAt(point, house, side, x) }
end

function UI.OnHead(region, point, house, side, x)
	region:SetPoint(Kin.HeadAt(point, house, side, x))
end

-- A header's middle down from its top edge: half way between its lip (UI.HEAD's: a console piece's or a window's)
-- and its line, the line `rim + strip` under that edge.
function UI.HeadMiddle(rim, strip, lip)
	return (lip + rim + strip) / 2
end

-- The border of a look: how far in from a housing's edge the frame's inner face stands on each side, in units
-- { left, top, right, bottom }. Whatever stands in a housing nests inside it (a header's icon and title from the
-- left, its controls from the right, a piece's content all round), so nothing of ours sits on the frame in any
-- look, and a frame that grows (Heritage's Frame option) moves them in with it. Every look names it through its
-- `border` (a number for all four sides, a table of four, or a function(housing) for a frame sized by the piece); a
-- built-in look's is its fill's inset, the edge a hairline. Read it only through UI.LookBorder: the one measure both
-- header makers (UI.Head, kit:Head) nest by.

local function Sides(b)
	if type(b) == "table" then return b[1] or b.left or 0, b[2] or b.top or 0, b[3] or b.right or 0, b[4] or b.bottom or 0 end
	b = tonumber(b) or 0
	return b, b, b, b
end

-- A housing still owed the theme's dress (shut when it changed) puts it on before it is measured. Set with Redress.
local Due

-- The look `x` is in: a look's key, a housing (UI.LookBuild's), or nil for a piece wearing no look (the forged
-- make's measure).
local function LookOf(x)
	local h = type(x) == "table" and x or nil
	if h and h.owed then Due(h) end
	local name = h and (type(h.look) == "string" and h.look or h.building) or x
	if type(name) == "table" then name = name.look end
	return name, h
end

-- A look whose frame is its edge's nine slice (its `crisp`) measures its border and its
-- inside in that art's texels. The art is drawn crisp (Kin.Lay), so each stands where the art's texel does: its texels
-- at the step drawn, a whole number of pixels. On a housing at the scale it stands at (fitted yet or not); asked of a
-- look by name, at the screen's, so a game window's header and ours agree (UI.Texels).
-- Pixels a unit where a housing stands: as last fitted, else read off its owner; nil for none.
function UI.LookPer(h)
	if type(h) ~= "table" then return nil end
	return h.per or (h.owner and h.owner.GetEffectiveScale and UI.Per(h.owner)) or nil
end
local function Fitted(name, h, l, t, r, b)
	if not UI.LookSays("crisp", name or Theme.LOOK_DEFAULT) then return l, t, r, b end
	local per, Texels = UI.LookPer(h), UI.Texels
	return Texels(l, per), Texels(t, per), Texels(r, per), Texels(b, per)
end
Kin.Fitted = Fitted

-- left, top, right, bottom of the border in that look (its `border`).
function UI.LookBorder(x)
	local name, h = LookOf(x)
	local m = name and UI.LookMeta(name)
	local b = m and (m.border or m.headOut) or LOOK.FILL_IN
	if type(b) == "function" then b = b(h) end
	return Fitted(name, h, Sides(b))
end

-- Where a fill, a plate or a background laid over a housing stands flush inside its frame: left, top, right, bottom,
-- in from its edge. A look's own `inside` where its frame's art reaches further in than its border; else its border.
-- Pass the housing: its mini make answers for itself. Nil: the look worn.
function UI.LookInside(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local n = name and UI.LookSays("inside", name)
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookBorder(x)
end

-- Where a look's frame art visibly ends, in from the edge: left, top, right, bottom. A look's own `reach` where its
-- border keeps a clear gap past its art; else UI.LookInside. Content with a margin of its own on both sides (the bags'
-- rail) stands by this, so its room reads the same either side.
function UI.LookReach(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.reach
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookInside(x)
end

-- Where what a piece holds stands flush inside its frame, on whole pixels: left, top, right, bottom in from its edge,
-- each the frame's (UI.LookBorder; `inside` true: where its art ends, UI.LookInside) rounded to the pixel where it
-- stands, and `gap` units more (a whole number of pixels, at least one: the same all round). `per`: pixels a unit
-- (the housing's own when it is one and none is given); without one, the measures as they are. `most`: no side
-- further in than that, so a thick frame's inner work lies under what's laid. What a bar, a fill or a plate's content
-- lays by, so it meets the frame's art on every side alike.
function UI.LookFlush(x, per, gap, inside, most)
	local l, t, r, b = (inside and UI.LookInside or UI.LookBorder)(x)
	if most then
		local min = math.min
		l, t, r, b = min(l, most), min(t, most), min(r, most), min(b, most)
	end
	per = per or (type(x) == "table" and x.per) or nil
	if not per then
		gap = gap or 0
		return l + gap, t + gap, r + gap, b + gap
	end
	local g = gap and gap > 0 and UI.Pixels(gap, per, 1) or 0
	local Pixels = UI.Pixels
	return (Pixels(l, per) + g) / per, (Pixels(t, per) + g) / per, (Pixels(r, per) + g) / per, (Pixels(b, per) + g) / per
end

-- Where a bar, a fill or a run of cells laid over a housing reaches on each side: left, top, right, bottom in from its
-- edge, each a whole number of pixels. Flush with the inside of its frame (UI.LookInside), so it neither runs under
-- the frame nor leaves a strip of ground short of it. A look whose frame stands over what its housing holds (its
-- owner raises it: shyLineOver) may let a fill run on under it (its kind's `under`). `per`: pixels a unit (the
-- housing's own, else the screen's). Every row of cells in a drawer or a tray is laid by this.
function UI.LookBed(x, per)
	x = x or Theme.Look()
	local l, t, r, b = UI.LookInside(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local under = kind and kind.under
	if type(under) == "function" then under = under(h) end
	if under then
		local ul, ut, ur, ub = Sides(under)
		l, t, r, b = l - ul, t - ut, r - ur, b - ub
	end
	per = per or UI.LookPer(h) or UI.Per(UIParent)
	if not per then return max(0, l), max(0, t), max(0, r), max(0, b) end
	local Pixels = UI.Pixels
	return max(0, Pixels(l, per)) / per, max(0, Pixels(t, per)) / per, max(0, Pixels(r, per)) / per,
		max(0, Pixels(b, per)) / per
end

-- Where content that sits flush in a housing (a map, a picture) stands in from its edge: left, top, right, bottom,
-- on whole pixels. Padded content (buttons, words) goes by the border instead (UI.LookBorder, UI.BodyFlush).
-- Inside where the frame's art ends (UI.LookInside) by the look's `holds`, and clear of a cut corner (UI.LookCut), so
-- neither lies over the other however thick the frame. A look that draws its art over what the piece holds (the
-- owner's shyLineOver: UI.LookOver) says where it meets the art instead (its `flush`): its edge hides under it.
-- `per`: pixels a unit (the housing's own, else the screen's).
function UI.LookHold(x, per)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local flush = kind and kind.flush
	if type(flush) == "function" then flush = flush(h) end
	if flush and h and h.owner and h.owner.shyLineOver then
		per = per or UI.LookPer(h) or UI.Per(UIParent)
		local l, t, r, b = Sides(flush)
		if not per then return l, t, r, b end
		local Pixels = UI.Pixels
		return Pixels(l, per) / per, Pixels(t, per) / per, Pixels(r, per) / per, Pixels(b, per) / per
	end
	local gap = kind and kind.holds
	if type(gap) == "function" then gap = gap(h) end
	gap = max(tonumber(gap) or LOOK.HOLD, math.ceil(UI.LookCut(x) / 2))
	return UI.LookFlush(x, per or UI.LookPer(h) or UI.Per(UIParent), gap, true)
end

-- The shadow a content placed in a housing sinks under at its edges (UI.LookHold's): depth, dark, tight depth, tight
-- dark, in units and alphas. Nil where the look sinks none.
function UI.LookSunk(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local sunk = kind and kind.sunk
	if type(sunk) == "function" then sunk = sunk(h) end
	if sunk == false then return nil end
	sunk = type(sunk) == "table" and sunk or LOOK.SUNK
	return sunk[1], sunk[2], sunk[3], sunk[4]
end

-- How far a look's frame cuts into its inside at a corner (45 degrees, that far along each side): its own `cut`, a
-- number or function(housing) giving one; none for a frame whose inside is square. What fills the frame's end (a
-- level's tab) is cut so, to cover none of the frame's corner (UI.LevelTabCut).
function UI.LookCut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local cut = kind and kind.cut
	if type(cut) == "function" then cut = cut(h) end
	return type(cut) == "number" and cut or 0
end

-- How far in from a housing's edges its frame's face stands round a header (left, top, right): the look's own
-- `headIn` (a number for every side, or function(housing) giving one) where its frame keeps a clear gap for content that
-- a header's words and controls needn't (Grove's garland, its bark thinner than its band), else its border
-- (UI.LookBorder). Every header measure nests by this: HeadLeft, HeadMid, HeadInnerTop, HeadCloseRight, HeadGrow,
-- HeadDrop.
function UI.LookHeadSides(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.headIn
	if type(n) == "function" then n = n(h) end
	if type(n) == "number" then return n, n, n end
	local l, t, r = UI.LookBorder(x)
	return l, t, r
end
function UI.LookHeadTop(x)
	local _, top = UI.LookHeadSides(x)
	return top
end

-- left, top, right, bottom: how much further in than the family's own margins a window lays its content in this look
-- (the top's under its head), so nothing it holds stands on the look's work round its edge (a look of its own file's
-- `content`: a number for all four sides, a table of four, or function(housing)); 0 for the core's looks. A window
-- never reads it: it lays its content on its body (UI.Body), which the core keeps there.
function UI.LookContentIn(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local c = kind and kind.content
	if type(c) == "function" then c = c(h) end
	return Sides(c or 0)
end

-- A window's body: the frame its content is laid on, the window's own rect less what its look keeps clear round the
-- edge (UI.LookContentIn), moved whenever the look or its options change. Everything a window holds below its head,
-- its foot included, stands on the body with the family's own margins, never on the window's edge, and the window is
-- that much bigger than its content, so no window measures a look. UI.Head gives every window with a header one.
--   local body = UI.Body(box)
--   list:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -40)
-- Its size is the window's less the clearance (UI.BodySize). A window that flows (a grip with `flow`) is told its
-- body's size, and every size it is made, kept and held at is its body's (Grip.lua); one that sizes itself says how
-- big it is as though its look kept nothing clear (UI.BodyFit), and wears the clearance besides, now and whenever
-- it changes. "SHY_BODY" (window) fires as a body's clearance changes.
-- A window holding a protected frame (a secure button) is protected itself: in a fight its body is placed and its
-- size worn once the fight is over.
UI.BodyWaiting = setmetatable({}, { __mode = "k" })
do
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function()
		for f in pairs(UI.BodyWaiting) do
			UI.BodyWaiting[f] = nil
			UI.PlaceBody(f)
			local fit = f.shyBodyFit
			if fit then UI.BodyFit(f, fit[1], fit[2]) end
		end
	end)
end

function UI.PlaceBody(f)
	local body = f.shyBody
	if not body then return end
	if InCombatLockdown() and f:IsProtected() then
		UI.BodyWaiting[f] = true
		return
	end
	local l, t, r, b
	if f.shyBodyIn then
		l, t, r, b = f.shyBodyIn()   -- (a window standing over its header says where its body stands: UI.WindowFold)
	else
		l, t, r, b = UI.LookContentIn(f.shyLook)
		t = t + (f.shyLook and f.shyLook.headGrow or 0)   -- (under a header grown for its look: UI.HeadFit)
	end
	local was = body.shyIn
	if was[1] == l and was[2] == t and was[3] == r and was[4] == b and body.shyPlaced then return end
	was[1], was[2], was[3], was[4], body.shyPlaced = l, t, r, b, true
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", f, "TOPLEFT", l, -t)
	body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, b)
	local fit = f.shyBodyFit
	if fit then UI.BodyFit(f, fit[1], fit[2]) end
	Shy:Fire("SHY_BODY", f)
end

function UI.Body(f)
	local body = f.shyBody
	if not body then
		body = CreateFrame("Frame", nil, f)
		body.shyIn = { 0, 0, 0, 0 }
		f.shyBody = body
		if f.shyLook then UI.LookFit(f.shyLook, true) end   -- (its look may lay its inset work now: g.cleared)
	end
	UI.PlaceBody(f)
	return body
end

-- left, top, right, bottom the body stands in from its window's edges now; 0 for a window without a body.
function UI.BodyIn(f)
	local body = f and f.shyBody
	if not body then return 0, 0, 0, 0 end
	local i = body.shyIn
	return i[1], i[2], i[3], i[4]
end

-- left, right, bottom: how far in from its body's edges a fill laid across a window stands, so it meets the inside of
-- the look's frame and covers none of its work (UI.LookInside, less what the body stands in already). A window's
-- strips (UI.PlaceFoot, UI.PlaceBand) and the talk's shell lay by it. 0 where the body clears it all.
function UI.BodyFlush(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookInside or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

-- The same to where the look's art visibly ends (UI.LookReach): for content that brings its own margin.
function UI.BodyReach(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookReach or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

-- The body's width and height: the window's less its look's clearance.
function UI.BodySize(f)
	local l, t, r, b = UI.BodyIn(f)
	return f:GetWidth() - l - r, f:GetHeight() - t - b
end

-- The width a window's band and foot stand across (UI.PlaceBand, UI.PlaceFoot): its body's less the look's frame each
-- side (UI.BodyFlush). What a window lays between them goes by it, so nothing runs under a thick frame.
function UI.BodyAcross(f)
	local l, r = UI.BodyFlush(f)
	return UI.BodySize(f) - l - r
end

-- A window that sizes itself to what it holds: `width` and `height` as though its look kept nothing clear round
-- its edge (its body's size plus the family's own margins). The window wears that and the look's clearance (a
-- piece of the HUD through Shy.HUD.Resize), and again whenever the clearance changes.
function UI.BodyFit(f, width, height)
	local fit = f.shyBodyFit
	if not fit then
		fit = {}
		f.shyBodyFit = fit
	end
	fit[1], fit[2] = width, height
	if InCombatLockdown() and f:IsProtected() then
		UI.BodyWaiting[f] = true
		return
	end
	local l, t, r, b = UI.BodyIn(f)
	width, height = width + l + r, height + t + b
	if f.id and Shy.HUD.Resize then Shy.HUD.Resize(f, width, height) else f:SetSize(width, height) end
end

-- How far past a housing's edge its frame is drawn, in units (a look of its own file's `out`: a number, or
-- function(housing) for a frame that differs by piece: its mini); 0 for a look whose frame keeps inside the edge. What
-- stands against a housing from outside keeps this clear of it (the first cell under the head's plate: Shy.Top).
function UI.LookOut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local out = kind and kind.out
	if type(out) == "function" then out = out(h) end
	return tonumber(out) or 0
end

-- A tail off a housing's foot (a chat bubble's) in the look it wears: the look's own foot edge running on down the
-- tail's flanks to its point (Media/Tail<name><layer>, measured in Shy.Tails), over the look's own face laid again
-- inside it. Returns the tail's name, its measures, its edge layers as the look colors its own edge ({ layer =,
-- color = (a table or function), alpha =, blend = }) and its inside as the look lays its face, bottom up ({ fill =
-- true }: the housing's fill; { color =, alpha =, file =, tile = units a repeat, blend = }), cut to
-- Media/Tail<name>Inside. Media/Tail<name>Notch is cut from the housing's own edge (UI.LookEdges). A look of its own
-- file says its own (UI.LookKind's `tail(h) -> name, layers, inside`); the core's are here.
local TAIL = { dark = { 0, 0, 0 }, fill = { { fill = true } } }
function TAIL.Bordered(h)
	return function()
		local metal = h and h.owner and h.owner.shyMetal or Theme.skin.metal
		return Color(metal)
	end
end
TAIL.core = {
	forged = function(h) return "Forged", { { layer = "Edge", color = TAIL.Bordered(h) } } end,
	steel = function(h) return "Steel", { { layer = "Edge", color = TAIL.Bordered(h) } } end,
	clear = function() return "Clear", { { layer = "Edge", color = WHITE } } end,
	eclipse = function() return "Eclipse", { { layer = "Edge", color = TAIL.dark } } end,
	riveted = function()
		return "Riveted", { { layer = "Edge", color = WHITE } }, { { fill = true }, { file = LOOK.BRUSHED, tile = 128, color = WHITE } }
	end,
}
-- The core's parts that draw a housing's edge (not its face, not what lies behind it).
TAIL.edges = { "edge", "pane", "metalEdge", "well", "footWell", "rimTop", "rimBottom", "rimLeft", "rimRight" }
function UI.LookTail(x)
	local name, h = LookOf(x)
	local tails = Shy.Tails or {}
	local kind = name and KINDS[name]
	if kind and kind.tail then
		local tail, layers, inside = kind.tail(h)
		if tails[tail] then return tail, tails[tail], layers, inside or TAIL.fill end
	end
	local tail, layers, inside = (TAIL.core[name] or TAIL.core.forged)(h)
	return tail, tails[tail], layers, inside or TAIL.fill
end

-- The regions that draw a housing's edge in the look it wears now (the forged edge, the core's edge parts, its
-- rivets, a look kind's `edge` regions and pools but what lies behind the piece): what a tail is cut from. Into
-- `out` if given.
function UI.LookEdges(h, out)
	out = out or {}
	if not h then return out end
	local function Add(t)
		if t and t.AddMaskTexture then out[#out + 1] = t end
	end
	if h.owner and h.owner.shyEdge then Add(h.owner.shyEdge) end
	for _, key in ipairs(TAIL.edges) do Add(h[key]) end
	for _, t in ipairs(h.rivets or {}) do Add(t) end
	local kind = KINDS[h.look]
	for _, key in ipairs(kind and kind.edge or {}) do
		if not Kin.Listed(kind.behind, key) then
			Add(h[key])
			local pool = h.pools and h.pools[key]
			if pool then
				for _, t in ipairs(pool.list) do Add(t) end
			end
		end
	end
	return out
end

-- A housing's corner accents in the look it wears now: corner ("TL", "TR", "BL", "BR") -> its regions, by name on
-- the housing or themselves. A look kind's `corners`; the forged make's brackets. nil for a look with none.
Kin.CORNER = { TOPLEFT = "TL", TOPRIGHT = "TR", BOTTOMLEFT = "BL", BOTTOMRIGHT = "BR" }
function UI.LookCorners(h)
	local kind = KINDS[h.look]
	if kind then return kind.corners end
	local brackets = h.brackets
	if not UI.LookSays("forged", h.look) or not (brackets and brackets[1]) then return nil end
	local corners = h.bracketCorners
	if not corners then
		corners = {}
		for i, def in ipairs(BRACKETS) do corners[Kin.CORNER[def[1]]] = { brackets[i] } end
		h.bracketCorners = corners
	end
	return corners
end

-- What a housing's look lays along each side, apart from its rim: side ("T", "B", "L", "R") -> its regions, by name on
-- the housing. A look kind's `sides`. nil for a look whose frame is one piece.
function UI.LookSides(h)
	local kind = KINDS[h.look]
	return kind and kind.sides or nil
end

-- The frame a look's work round the edge stands on over what the housing holds, made the first time it is asked for:
-- over a window's content (`levels` over the window's own), or just over the frame a piece says is drawn over it (its
-- owner's shyLineOver: the minimap's map). nil on any other piece: what it holds stays whole, the work under it.
function UI.LookOver(h, levels)
	local owner = h.owner
	local lined = owner.shyLineOver
	if not (lined or owner.shyWindow == true) then return nil end
	local over = h.over
	if not over then
		over = CreateFrame("Frame", nil, owner)
		over:SetAllPoints(owner)
		over:EnableMouse(false)
		h.over = over
	end
	if lined then
		-- (Over the lined frame's own line too, a level up on its child: flush content's edge hides under the art.)
		over:SetFrameStrata(lined:GetFrameStrata())
		over:SetFrameLevel(lined:GetFrameLevel() + 2)
	else
		over:SetFrameLevel(owner:GetFrameLevel() + (levels or 1))
	end
	-- (The looks that asked for it: UI.LookRaised.)
	if type(h.look) == "string" then
		h.raised = h.raised or {}
		h.raised[h.look] = true
	end
	return over
end

-- The frame a housing's look lays its art on over what the housing holds (UI.LookOver), while the look it wears does
-- that; nil for any other look. What must read through that art washes it from just over this frame (UI.Wash).
function UI.LookRaised(h)
	local name, x = LookOf(h)
	if type(x) ~= "table" or not x.over or not x.raised or not x.raised[name] then return nil end
	return x.over
end

-- A wash: one texture that multiplies all drawn under it where it stands (the game's MOD blend). A bar under a look's
-- raised art (snow, moss, a garland) wears its fill's color on a wash just over that art: all of it there takes the
-- color at once, whatever the look draws, at no cost a frame. A multiply ignores alpha, so it would tint the world
-- through a faded screen: every wash stands down while the HUD fades.
--   UI.Wash(parent, told) -> wash   a texture on a frame of its own; place and size it as you like. told(on): it came or
--                                   went (stood over art, put away, the HUD faded or back)
--   UI.WashOver(wash, over) -> on   stands it just over `over` (UI.LookRaised's frame), or puts it away (nil)
do
	local washes = setmetatable({}, { __mode = "k" })
	local faded = false

	local function Stand(wash)
		local over = wash.over
		local on = over ~= nil and not faded
		if on then
			wash.holder:SetFrameStrata(over:GetFrameStrata())
			wash.holder:SetFrameLevel(over:GetFrameLevel() + 1)
		end
		wash.holder:SetShown(on)
		if on ~= wash.on then
			wash.on = on
			if wash.told then wash.told(on) end
		end
		return on
	end

	function UI.Wash(parent, told)
		local holder = CreateFrame("Frame", nil, parent)
		holder:SetAllPoints()
		holder:Hide()
		local wash = holder:CreateTexture(nil, "OVERLAY", nil, 7)
		wash:SetColorTexture(1, 1, 1, 1)
		wash:SetBlendMode("MOD")
		wash.holder, wash.told, wash.on = holder, told, false
		washes[wash] = true
		return wash
	end

	function UI.WashOver(wash, over)
		wash.over = over
		return Stand(wash)
	end

	Shy:On("SHY_IMMERSION_FADE", function(now)
		faded = now == true
		for wash in pairs(washes) do Stand(wash) end
	end)
end

-- The border's right side alone, as the header makers of old asked it.
function UI.LookHeadIn(look)
	local _, _, right = UI.LookHeadSides(look)
	return right
end

-- How far a look's frame draws past the forged make's hairline on this housing (a look of its own file only).
function UI.LookFrameOut(look)
	local name = LookOf(look)
	if not (name and KINDS[name]) then return 0 end
	local l, t, r, b = UI.LookBorder(look)
	return max(l, t, r, b)
end

-- The look housing on a header: a kit plate's `.look`, a panel's shyLook, or the housing itself.
local function HeadLook(house)
	if not house then return nil end
	if house.shyLook and house.shyLook.look then return house.shyLook end
	local look = house.look
	if type(look) == "table" and look.look then
		if not look.owner then look.owner = house.owner end
		return look
	end
	return house
end

function UI.HeadLookOut(house)
	return UI.LookHeadIn(HeadLook(house))
end

-- A header's inner edges: the plate's inset plus the look's border on that side.
local function HeadInset(house)
	if not house then return 0, 0, 0, 0 end
	local inset = house.bounds and house.bounds.inset or house.inset or { 0, 0, 0, 0 }
	return inset[1] or 0, inset[2] or 0, inset[3] or 0, inset[4] or 0
end

function UI.HeadInnerRight(house)
	local _, _, right = UI.LookHeadSides(HeadLook(house))
	local _, _, inset = HeadInset(house)
	return inset + right
end

function UI.HeadInnerLeft(house)
	local left = UI.LookHeadSides(HeadLook(house))
	local inset = HeadInset(house)
	return inset + left
end

-- How far in from a housing's top-right edge its header's inner margin stands: the inner edge plus the
-- strip's pad and its clear, so a control's border does not sit on the frame.
function UI.HeadEdgeRight(house)
	if not house then return 0 end
	return UI.HeadCloseRight(house)
end

-- Content inset on a HUD piece wearing a look: the forged band plus a thick frame's outreach (Royal, Heritage bold).
function UI.LookFillIn(look)
	return UI.LookArt.FILL_IN + UI.LookFrameOut(look)
end

-- How far in a bar's fill stands inside a plaque's frame in a look (the one worn when nil): its own `fillIn` (a frame
-- whose cut corners would show a square fill's past them), else under the edge's band.
function UI.LookFillInset(look)
	local kind = KINDS[LookOf(look) or Theme.Look()]
	return kind and kind.fillIn or LOOK.FILL_IN
end

-- The bar a look lays a window's head on, its own title bar (the native look's), or nil: the head is its size's.
--   .height  the bar's height (the head's, laid on it)    .mid      its middle, down from the top
--   .left    where its words start (past a portrait)      .right    what its controls keep clear of at the right
--   .after   where what follows the words starts (tabs)  .control  a button's height on it
--   .text    the size of words standing on it (tabs)       .font     its title's font object, for words after it
function UI.HeadBand(house)
	if type(house) ~= "table" then return nil end
	local h = house.shyLook or house
	local kind = type(h.look) == "string" and KINDS[h.look]
	if not (kind and kind.band) then return nil end
	return kind.band(h)
end

-- The words a window's name stands in now: the look's own on a bar of its own (its kind's `titleText`: the native
-- look's middle), else its head's title.
function UI.TitleWords(box)
	local h = box and box.shyLook
	local kind = h and type(h.look) == "string" and KINDS[h.look]
	local own = kind and kind.titleText and kind.titleText(h)
	if own then return own end
	return box and box.head and box.head.title or nil
end

-- Where a header × sits: in from the look's inner face by as much room as the strip leaves over it, so the corner
-- it stands in is square in every size and look; never nearer than the row's pad and the clear, so the control's
-- border does not sit on the frame. (On a look's own bar: where the controls start, less one control and its apart,
-- so what is counted from the × lands clear of it.)
function UI.HeadCloseRight(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.right - size.control - (size.apart or 2) end
	local over = UI.HeadMid(house, size) - size.control / 2 - UI.HeadInnerTop(house)
	return UI.HeadInnerRight(house) + max(over, (size.rowPad or 1) + (size.clear or 0))
end

-- Where a header's words begin from the left (its icon first, when it has one): the strip's pad, counted from the
-- look's inner face as the forged make's pad is from its hairline, so a thick frame moves the title in with it.
function UI.HeadLeft(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.left end
	-- (The pad is from the outside: the forged hairline, as drawn there, is taken back off.)
	return UI.HeadInnerLeft(house) + size.pad - UI.Texels(LOOK.FILL_IN, UI.LookPer(HeadLook(house)))
end

-- The title strip's numbers on a header's owner (a kit plate, a panel, or a panel's shyLook).
local function HeadStrip(house)
	if not house then return nil end
	if house.headStripTop then return house end
	if house.shyLook and house.shyLook.headStripTop then return house.shyLook end
	return house
end

-- The strip's middle down from the piece's top: the stored head mid (lip to line). A look
-- does not move it; titles, OnHead and the × all stand here.
-- (The words keep clear of a look whose frame is thicker over the strip than its lip: its room starts at the frame's
-- inner face then, so a title never sits on the metal.)
function UI.HeadMid(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.mid end
	local strip = HeadStrip(house)
	local mid = (strip and (strip.headY or strip.shyHeadMid)) or UI.HeadMiddle(2, size.line - 2, size.lip)
	local line = strip and strip.headLine or size.line
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local face = (top or 0) + (inset or 0)
	local lip = 2 * mid - line   -- (mid is half way from the lip to the line)
	if face > lip then mid = (face + line) / 2 end
	return mid
end

-- How far down from the piece's top the strip's room begins: its own top, or a thick frame's inner face over it.
function UI.HeadInnerTop(house)
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local strip = HeadStrip(house)
	return max(inset + top, strip and strip.headStripTop or 0)
end

-- How much taller a window's header stands in a look whose frame is thick over its strip: just enough that its
-- controls keep their least gap (its size's `clear`, else 2) to the frame's face over them and to the line under
-- them. 0 where they fit (they stand evenly between the two: UI.HeadMid), on a look's own title bar (UI.HeadBand),
-- and on any header that isn't a window's (a console piece keeps UI.HeadDrop's).
function UI.HeadGrow(house)
	if not (house and house.headGrows and house.headStripH0 and house.headSize) then return 0 end
	if UI.HeadBand(house) then return 0 end
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local face = (top or 0) + (inset or 0)
	if issecretvalue(face) then return 0 end
	return UI.HeadRoomGrow(house.headSize, house.headStripTop + house.headStripH0 - face)
end
-- How much a header of `size` grows to hold its controls in `room` (its frame's face to its line), their least gap
-- (its `clear`, else 2) over and under them: the one rule for every header, ours (UI.HeadGrow) and a game window's
-- (kit:Head, as ShySkin frames one: UI.HeadGrowFor).
function UI.HeadRoomGrow(size, room)
	return max(0, math.ceil(size.control + 2 * (size.clear or 2) - room))
end
-- A header of `size` made on a frame of the game's in `look` (the theme's when nil): how much it grows there.
function UI.HeadGrowFor(size, look)
	local top = UI.LookHeadTop(look or Theme.Look())
	if type(top) ~= "number" or issecretvalue(top) then return 0 end
	return UI.HeadRoomGrow(size, size.line - top)
end

-- A header's strip and line inside its frame's edge, on whole pixels. The edge is drawn crisp (Kin.Lay), so its inner
-- face moves with the scale: the strip starts there (`rim` texels of the edge's art in from `to`'s top and sides) and
-- runs down to the line, `rim` + `height` units under the top; the line runs between the edge's faces. Either may be
-- missing (a piece with no title has a line alone, under the edge). Laid again whenever its housing finds a new scale
-- (UI.LookFit) and when the head grows (UI.HeadFit): every header of ours, a panel's or a kit plate's, sits so.
--   UI.HeadParts(h, { strip, line, to, inset = { l, t, r }, rim, height, under })   `under`: the line hangs from the
--                                                    strip's foot itself (a kit plate's: UI.HeadLine's `under`)
--   UI.HeadLay(h)
function UI.HeadParts(h, parts)
	if not h then return end
	h.headParts = parts
	UI.HeadLay(h)
end
function UI.HeadLay(h)
	local parts = h and h.headParts
	if not parts then return end
	local per, rim = h.per, parts.rim
	local to, inset = parts.to, parts.inset or Kin.NONE
	-- The edge's inner face, in from `to`'s top and sides: its texels as a crisp look draws them (as its border is
	-- measured: Kin.Fitted), else as written; on a whole pixel.
	local e = UI.Px((Kin.Fitted(h.look, h, rim, rim, rim, rim)), per, per and 1 or 0)
	local foot = UI.Px(parts.rim + parts.height, per)          -- the line's top, down from `to`'s top
	local l, t, r = inset[1] + e, inset[2] + e, inset[3] + e
	local strip, line = parts.strip, parts.line
	if strip then
		strip:ClearAllPoints()
		strip:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
		strip:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -t)
		strip:SetHeight(max(1 / (per or 1), inset[2] + foot - t))
	end
	if line and not parts.under then
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", to, "TOPLEFT", l, -(inset[2] + foot))
		line:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -(inset[2] + foot))
	end
end

-- A window's header stood as tall as its look asks (UI.HeadGrow): its strip and line, the head's own height and what
-- it holds, and its body under it (so a window's content moves down with it). The head's own ground is the strip's
-- rect (UI.Panel's shyHeadBack), so it grows with it.
function UI.HeadFit(house)
	local f = house and house.owner
	if not (f and house.headStripH0) then return end
	local grow = UI.HeadGrow(house)
	if house.headGrow == grow then return end
	house.headGrow = grow
	local top, strip = house.headStripTop, house.headStripH0 + grow
	house.headStripH, house.headLine = strip, top + strip
	house.headY = UI.HeadMiddle(top, strip, house.headLip)
	f.shyHeadMid = house.headY
	local parts = house.headParts
	if parts then
		parts.height = strip
		UI.HeadLay(house)
	end
	if house.zoneHead0 == nil then house.zoneHead0 = house.zoneHead or 0 end
	house.zoneHead = house.zoneHead0 + grow
	if f.head and f.head.Place then f.head:Place() end
	if f.shyBody then UI.PlaceBody(f) end
end

-- How far a console piece's words and controls stand under its strip's own middle (UI.HEAD_MID) in the look it wears.
-- A frame thicker than the lip eats room over the words, so they move down half that. They then sit as far from the
-- frame as from the line. 0 on a thin edge, 3 at most. `house`: the piece's housing, or nil for the look worn.
-- A housing not yet dressed in the look worn (its words placed before it is painted again) goes by that look.
function UI.HeadDrop(house)
	local x = house and HeadLook(house)
	local worn = Theme.Look()
	if not (type(x) == "table" and x.look == worn) then x = worn end
	local top = UI.LookHeadTop(x)
	if type(top) ~= "number" or issecretvalue(top) or top <= UI.HEAD.piece.lip then return 0 end
	return min(3, (top - UI.HEAD.piece.lip) / 2)
end

-- A console piece's header, laid one way for every piece (UI.PieceHead uses these; nothing else measures a piece's
-- header). Words and controls stand on the strip's middle, down by UI.HeadDrop in a thick frame. They start at
-- UI.PieceLeft and end at UI.PieceRight, nested in the look's frame the same on both sides. `house`: a UI.Panel with
-- a title, or a kit plate with one. `x` is in from `side`'s edge (- is outward: a button's room round its glyph).
--   UI.PiecePoint(point, house, side, x) -> { point, to, relativePoint, x, y }   an anchor, for a kit's Place
--   UI.OnPiece(region, point, house, side, x)   a part stood so (a piece's tools standing in another's header too)
-- (Kin.PieceAt: the same five as values, for a part stood at once: nothing made.)
function Kin.PieceAt(point, house, side, x)
	side = side or "LEFT"
	x = x or 0
	if side == "LEFT" then
		x = UI.PieceLeft(house) + x
	elseif side == "RIGHT" then
		x = -(UI.PieceRight(house) + x)
	end
	local p, to, rel, ax, y = Kin.HeadAt(point, house, side, x)
	return p, to, rel, ax, y - UI.HeadDrop(house)
end
function UI.PiecePoint(point, house, side, x)
	return { Kin.PieceAt(point, house, side, x) }
end
function UI.OnPiece(region, point, house, side, x)
	region:ClearAllPoints()
	region:SetPoint(Kin.PieceAt(point, house, side, x))
end
-- The strip's middle down from the header's top edge, the drop counted.
function UI.PieceMid(house)
	local _, _, _, _, y = Kin.PieceAt("LEFT", house, "CENTER")
	return -y
end
function UI.PieceLeft(house)
	return UI.HeadLeft(house, UI.HEAD.piece)
end
function UI.PieceRight(house)
	local band = UI.HeadBand(house)
	if band then return band.right end
	return UI.HeadInnerRight(house) + UI.HEAD.piece.pad - UI.Texels(LOOK.FILL_IN, UI.LookPer(HeadLook(house)))
end

-- SetPoint y on TOP* anchors for a title strip (same sign as Kit:Head's mid = -headY).
function UI.HeadStripMid(house, size, _)
	return -UI.HeadMid(house, size)
end

-- Where a header's title and other controls must end before the × and the room it keeps.
function UI.HeadCloseReserve(house, size, closeW)
	size = size or UI.HEAD.window
	closeW = closeW or size.control
	return UI.HeadCloseRight(house, size) + closeW + (size.gap or 8)
end

-- Packed controls on a skinned game window's title strip (a Kit:Head plate set).
UI.HeadRail = {}

local function HeadRailEntry(entry)
	if type(entry) == "table" and (entry[1] or entry.region) then
		return entry[1] or entry.region, entry.y or 0, entry.gap
	end
	return entry, 0, nil
end

-- Width of `leading` on the title strip (`apart` before each control, then the control).
function UI.HeadRail.LeadingReserve(leading, size, packGap)
	size = size or UI.HEAD.window
	local gap, w = packGap or size.apart or 2, 0
	for _, entry in ipairs(leading or {}) do
		local region, _, g = HeadRailEntry(entry)
		if region then
			local rw = region:GetWidth()
			if not rw or issecretvalue(rw) or rw <= 0 then rw = size.control end
			w = w + (g or gap) + rw
		end
	end
	return w
end

-- How far in from `to`'s top-right the title's RIGHT anchor sits (Kit:Head's `right` term).
-- The ×'s reserve (look-aware: Heritage Frame) plus any leading packed beside it, then the title's gap.
function UI.HeadRail.TitleRight(house, pack, size)
	size = size or UI.HEAD.window
	return UI.HeadCloseRight(house, size) + size.control + UI.HeadRail.LeadingReserve(pack and pack.leading, size, pack and pack.gap) + (size.gap or 8)
end

-- pack.close: the game's CloseButton; pack.leading: right-to-left beside it (leading[1] next to the ×).
-- pack.moveClose: false keeps Blizzard's × anchor (only leading are placed); default true on Kit:Head sets.
-- kit: Shy.Skin kit, so anchors restore on Refresh (optional).
-- Same inset as UI.HeadCloseRight: one strip pad inside the look's inner edge.
function UI.HeadRail.CloseSlotRight(house, size)
	return UI.HeadCloseRight(house, size)
end

function UI.HeadRail.RegionSize(region, fallbackW, fallbackH)
	local w, h = region:GetWidth(), region:GetHeight()
	if not w or issecretvalue(w) or w <= 0 then w = fallbackW end
	if not h or issecretvalue(h) or h <= 0 then h = fallbackH or fallbackW end
	return w, h
end

function UI.HeadRail.Pack(house, pack, kit)
	if not (house and house.headTo) then return end
	pack = pack or {}
	local size = UI.HEAD[pack.size or "window"] or UI.HEAD.window
	local to = house.headTo
	local gap = pack.gap or size.apart or 2
	local closeGap = pack.closeGap or gap
	local slot = size.control
	local mid = UI.HeadStripMid(house, size, slot)
	local moveClose = pack.moveClose ~= false
	local function put(region, point, w, h)
		if not region then return end
		if kit then
			kit:Place(region, w, h, point)
		else
			region:ClearAllPoints()
			region:SetPoint(unpack(point))
			if w then region:SetSize(w, h or w) end
		end
	end
	local function stand(region, right, rw, yOff)
		local _, bh = UI.HeadRail.RegionSize(region, rw, slot)
		local y = UI.HeadStripMid(house, size, bh) - (yOff or 0)
		put(region, { "CENTER", to, "TOPRIGHT", -(right + rw / 2), y })
	end
	local right = UI.HeadCloseRight(house, size)
	local close = pack.close
	if close and moveClose then
		put(close, { "CENTER", to, "TOPRIGHT", -(right + slot / 2), mid }, slot, slot)
		right = right + slot + closeGap
	elseif not close then
		right = UI.HeadCloseRight(house, size)
	end
	for _, entry in ipairs(pack.leading or {}) do
		local region, yOff, g = HeadRailEntry(entry)
		if region then
			local rw = UI.HeadRail.RegionSize(region, slot, slot)
			stand(region, right, rw, yOff)
			right = right + rw + (g or gap)
		end
	end
	if house.titleText and kit and house.titleLeft and pack.leading and #pack.leading > 0 then
		local right = UI.HeadRail.TitleRight(house, pack, size)
		kit:Place(house.titleText, nil, size.text + 2,
			{ "LEFT", to, "TOPLEFT", house.titleLeft, mid },
			{ "RIGHT", to, "TOPRIGHT", -right, mid })
	end
end

-- A panel's header shown, or put away whole (a piece docked in a housing whose header it borrows): its strip, its
-- gloss and its line, and with the line what lies over it (the trim, the seam, the flare, its marks). Dressing the
-- panel in a look again keeps it so.
function UI.PanelHead(f, shown)
	f.shyHeadless = not shown or nil
	if f.shyStrip then f.shyStrip:SetShown(shown) end
	if f.shyHeadBack then f.shyHeadBack:SetShown(shown) end
	if f.shyGloss then
		local look = f.shyLook and f.shyLook.look or Theme.Look()
		f.shyGloss:SetShown(shown and (select(5, UI.LookStrip(look, 0, 0, 0, 1))) or false)
	end
	if f.shyLine then UI.LineWanted(f.shyLine, shown) end
end

-- Whether a header's line shows has two halves. Its owner says whether it wants one (a head shown, a fold open). Its
-- look says whether it wears one (the game's own look wears none). Each sets only its half, so neither undoes the
-- other. (They once took turns: a drawer's slide showed the line each step, the look's fit hid it the next frame.)
-- A fold's line is the fold's alone in every look: it shows the piece is open (UI.PieceHead marks it).
--   UI.LineWanted(line, on)   the owner's half
--   UI.LineAway(line, away)   the look's half
function UI.LineWanted(line, on)
	line.shyWanted = on and true or false
	line:SetShown(line.shyWanted and not line.shyAway)
end
function UI.LineAway(line, away)
	line.shyAway = (away and not line.shyFold) or nil
	line:SetShown(line.shyWanted ~= false and not line.shyAway)
end

-- A header's accent line, the one make every header wears (UI.Panel's, a kit plate's, kit:Line's, UI.Header's, a
-- page's tabs'): a texture of its owner's (regions only, so it is safe on a frame of the game's), the accent's ramp
-- along it, UI.LINE fitted to the pixel. `under`: laid along that region's foot; nil, placed by the caller. Its look
-- is UI.LookLine's (the riveted trim, a look kind's own), its lit stretches UI.LineMark's.
--   local line = UI.HeadLine(owner, strip)
local ramped = setmetatable({}, { __mode = "k" })
-- One color: the accent from its deep shade to its light. A ramp worn: the ramp itself (Theme's "The gradient"),
-- the line being painted in the accent.
-- Laid at the alpha the line is held at (UI.LineAlpha), and the colors carry it: a texture's tint and its alpha are
-- one value, so a line its look put away would come back whole as the ramp is laid again. `own`: that alpha even in
-- the game's own look, which wears no accent lines (put away there, given back after; a window's own head line the
-- native look puts away itself, by the look the window wears).
-- (Its two colors made once and filled in place: the game copies them as the gradient is set.)
local LINE_RAMP = { white = { 1, 1, 1, 1 } }
local function Ramp(line, own)
	local a = line.shyLineAlpha or 1
	if line.shyAccent then
		-- A sample's own accent, one color. (A ramp laid before stays in the corners' colors under a paint: gone first.)
		line:SetVertexColor(1, 1, 1, a)
		Theme.Paint(line, line.shyAccent)
	else
		if not own and UI.LookSays("accentLines") == false then a = 0 end
		if Theme.Gradient() then
			Theme.Paint(line, Theme.Accent, a)
		else
			Theme.Paint(line, LINE_RAMP.white)
			local from, to = LINE_RAMP.from, LINE_RAMP.to
			if not from then
				from, to = CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0)
				LINE_RAMP.from, LINE_RAMP.to = from, to
			end
			from.r, from.g, from.b = B.Ramp(0)
			to.r, to.g, to.b = B.Ramp(1)
			from.a, to.a = a, a
			line:SetGradient("HORIZONTAL", from, to)
		end
	end
	-- (Set after the paint too: a ramp is drawn in slices that copy the line's alpha as it is set, and the paint may
	-- have just made them.)
	line:SetAlpha(a)
end
do
	local function Reramp(line)
		if ramped[line] then Ramp(line) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(ramped, Reramp) end)
end

function UI.HeadLine(owner, under)
	local line = owner:CreateTexture(nil, "BORDER", nil, 2)   -- over the edge (0) and the brackets (1)
	if under then
		line:SetPoint("TOPLEFT", under, "BOTTOMLEFT")
		line:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT")
	end
	line:SetColorTexture(1, 1, 1, 1)
	UI.LineFit(line)
	line.shyAccent = owner.shyAccent
	ramped[line] = true
	Ramp(line)
	return line
end

-- The alpha a header's line is held at, kept as the theme changes: its look's (UI.LookLine), or its owner's for a
-- line it keeps put away with its marks still lit. 1 or nil: whole.
function UI.LineAlpha(line, a)
	if a == 1 then a = nil end
	if line.shyLineAlpha ~= a then
		line.shyLineAlpha = a
		if ramped[line] then return Ramp(line, true) end
	end
	line:SetAlpha(a or 1)
end

-- A lit stretch of a header's line: an open tab's. As tall as the line, fitted to the
-- pixel the same way, and dressed by the look as the line is (a trimmed look's: a length of the same trim, lit; the
-- others': a plain bar of light). Marks stand over the line on a frame of their own, so a look that puts the line
-- itself away (Riveted, a look kind's) keeps them, and they go when the line is hidden.
--   local mark = UI.LineMark(owner, line, color)   -- color: Theme.light unless told (a table or a function)
--   mark:Span(from, to, inLeft, inRight)           -- from `from`'s left edge to `to`'s right (`from`'s unless told)
-- The mark is a texture: Show, Hide, SetShown, SetAlpha as any.
local marks = setmetatable({}, { __mode = "k" })
local function DressMark(mark)
	local zone = UI.LOOK_ZONES[Theme.Look()]
	if zone and zone.trim then
		mark:SetTexture(zone.trim, "REPEAT", "CLAMP")
		mark:SetHorizTile(true)
	else
		mark:SetColorTexture(1, 1, 1, 1)
	end
	-- (None in the game's own look: an open tab says so by its words alone.)
	Theme.Tint(mark, mark.shyColor, UI.LookSays("accentLines") == false and 0 or 1)
end
do
	local function Remark(mark)
		if marks[mark] then DressMark(mark) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(marks, Remark) end)
end

local function Span(mark, from, to, inLeft, inRight)
	mark:ClearAllPoints()
	mark:SetPoint("TOP", mark.shyLine, "TOP")
	mark:SetPoint("LEFT", from, "LEFT", inLeft or 0, 0)
	mark:SetPoint("RIGHT", to or from, "RIGHT", -(inRight or inLeft or 0), 0)
end

function UI.LineMark(owner, line, color)
	local holder = line.shyMarks
	if not holder then
		holder = CreateFrame("Frame", nil, owner)
		holder:SetAllPoints(owner)
		holder:EnableMouse(false)
		-- Over the line: above a line that is a frame of its own, else above its owner's regions.
		holder:SetFrameLevel((line:IsObjectType("Frame") and line or owner):GetFrameLevel() + 1)
		line.shyMarks = holder
		if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = holder end
		Follow(line)
		Over(line)
	end
	local mark = holder:CreateTexture(nil, "ARTWORK")
	mark.shyLine, mark.shyColor, mark.Span = line, color or Theme.light, Span
	UI.LineFit(mark)
	marks[mark] = true
	DressMark(mark)
	return mark
end

-- A row or line that opens something, lit the one way the family lights one: under the mouse a pane of the accent
-- with a bar of it down its left; while it is the one being looked at (held: its page open, its ground lit on the
-- map) the bar stays at full strength over a fainter pane, so what you clicked reads as the one shown.
--   light = UI.RowLight(frame [, out [, host]])   out = { left, top, right, bottom }: how far past the frame it
--                                                 reaches. host: the frame whose regions it is (a frame laid over
--                                                 words that are its parent's: the light under them, not over)
--   light:Set(over, held)
--   light:Press(on)   held down by its open menu (UI.ContextMenu's opts.row): the pressed fill, the bar at full
--                     strength. The menu sets and clears it; the row's own Set calls keep it.
--   UI.ROW_INSET   where a lit row's content starts, lit or not: past the bar with a little room after it
local ROW_LIGHT = { over = 0.18, held = 0.10, bar = 2, barOver = 0.7, barHeld = 1, pad = 5 }
UI.ROW_INSET = ROW_LIGHT.bar + ROW_LIGHT.pad
UI.rowLights = setmetatable({}, { __mode = "k" })   -- frame -> its light
function UI.RowLight(frame, out, host)
	out = out or {}
	local back = (host or frame):CreateTexture(nil, "BACKGROUND", nil, 2)
	back:SetColorTexture(1, 1, 1, 1)
	back:SetPoint("TOPLEFT", frame, "TOPLEFT", -(out.left or 0), out.top or 0)
	back:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out.right or 0, -(out.bottom or 0))
	local bar = (host or frame):CreateTexture(nil, "BORDER", nil, 2)
	bar:SetColorTexture(1, 1, 1, 1)
	bar:SetWidth(ROW_LIGHT.bar)
	bar:SetPoint("TOPLEFT", back, "TOPLEFT")
	bar:SetPoint("BOTTOMLEFT", back, "BOTTOMLEFT")
	back:Hide()
	bar:Hide()
	local light = { back = back, bar = bar }
	-- (On a host, the frame's hiding does not hide them: they go with it.)
	if host and host ~= frame and not (Shy.IsScriptless and Shy.IsScriptless(frame)) then
		frame:HookScript("OnHide", function() light:Set(false, false) end)
	end
	function light:Set(over, held)
		self.over, self.held = over and true or false, held and true or false
		local on = self.over or self.held or self.pressed
		back:SetShown(on)
		bar:SetShown(on)
		if not on then return end
		if self.pressed then
			UI.Tint(back, C.pressed, 1)
		else
			UI.Tint(back, Theme.Accent, self.over and ROW_LIGHT.over or ROW_LIGHT.held)
		end
		UI.Tint(bar, Theme.Accent, (self.held or self.pressed) and ROW_LIGHT.barHeld or ROW_LIGHT.barOver)
	end
	function light:Press(on)
		self.pressed = on and true or nil
		self:Set(self.over, self.held)
	end
	UI.rowLights[frame] = light
	return light
end

-- A header's line stood over the frames of the window it is on (a game window's own, which stand over anything drawn on
-- the window itself): the line, and all a look lays on it (a metal trim, its flare, a look's own pieces), on `over`.
function UI.LineOver(line, over)
	line.shyOver = over
	line:SetParent(over)
	if line.shyTrim then line.shyTrim:SetParent(over) end
	for _, t in ipairs(line.shyFlare or {}) do t:SetParent(over) end
	for _, regions in pairs(line.shyKinds or {}) do
		for _, t in ipairs(regions) do if t.SetParent and not t.shyUnder then t:SetParent(over) end end
	end
end

-- The shadow a head casts on the piece under it, for a look whose head stands proud of its piece (a ribbon, a band of
-- leaves): `tall` units down from the strip's foot, `shade` dark under the head and gone by its end. It lies under the
-- head's words (shyUnder); a look's `line` names it among its regions, so it shows with the head.
function UI.HeadCast(strip, tall, shade)
	local t = strip:GetParent():CreateTexture(nil, "BACKGROUND", nil, 0)
	t.shyUnder = true
	t:SetPoint("TOPLEFT", strip, "BOTTOMLEFT")
	t:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT")
	t:SetHeight(tall)
	t:SetColorTexture(1, 1, 1, 1)
	t:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, shade))
	return t
end

-- Theme changes so far: a line's look art is laid again at most once a change (UI.LookLine).
local lineTurn = 0
Shy:On("SHY_THEME", function() lineTurn = lineTurn + 1 end)

function UI.LookLine(owner, line, look, strip)
	UI.LineFit(line)
	local zone = look and UI.LOOK_ZONES[look]
	local trimmed = zone and zone.trim
	local kind = look and KINDS[look]
	local flaring = look and UI.LookSays("flare", look) == true
	UI.LineAlpha(line, (trimmed and 0) or (look and UI.LookSays("lineAlpha", look)) or 1)
	-- A look kind's own regions over the line (UI.LookKind's `line`): made once a line, shown with it while worn.
	-- Its second return lays them in the look's options as they are now. Whoever wears the line (a housing, or
	-- an inner piece whose housing is another frame: the meter's head) gets them laid again as the theme changes.
	local lays = line.shyLays
	if kind and kind.line and line.shyKinds and line.shyKinds[look] then
		local lay = lays and lays[look]
		if lay and line.shyLaid ~= lineTurn then
			line.shyLaid = lineTurn
			lay()
		end
	elseif kind and kind.line then
		line.shyKinds = line.shyKinds or {}
		local regions, lay = kind.line(owner, line, strip)
		regions = regions or {}
		line.shyKinds[look] = regions
		if lay then
			line.shyLays = lays or {}
			line.shyLays[look] = lay
			line.shyLaid = lineTurn
		end
		if line.shyOver then
			for _, t in ipairs(regions) do if t.SetParent and not t.shyUnder then t:SetParent(line.shyOver) end end
		end
		for _, t in ipairs(regions) do
			Kin.Claim(t)   -- on a game frame's line: ours, never taken for the game's art
			if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = t end
		end
	end
	line.shyKindOn = look or nil
	for _, t in ipairs(kind and line.shyKinds and line.shyKinds[look] or {}) do Kin.Again(t) end
	if line.shyKinds then Follow(line) end
	-- A look whose line is a trim of metal (UI.LOOK_ZONES): the trim over the line, the line itself put away.
	local trim = line.shyTrim
	if trimmed and not trim then
		trim = (line.shyOver or owner):CreateTexture(nil, "ARTWORK", nil, -1)
		trim:SetPoint("TOPLEFT", line, "TOPLEFT")
		trim:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT")
		Theme.Tint(trim, UI.LookAccent(owner), 1)
		Kin.Claim(trim)
		line.shyTrim = trim
		if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = trim end
	end
	if trim then
		if trimmed then
			trim:SetTexture(trimmed, "REPEAT", "CLAMP")
			trim:SetHorizTile(true)
		end
		line.shyTrimmed = trimmed and true or false
		Follow(line)
	end
	Over(line)
	local flare = line.shyFlare
	if flaring and not flare then
		flare = {}
		-- Two halves, each fading toward its own end: brightest in the middle, gone at the ends.
		for i = 1, 2 do
			local t = UI.LookWear((line.shyOver or owner):CreateTexture(nil, "ARTWORK", nil, -1), UI.GLOSS)
			t:SetTexCoord(0, 1, 1, 0)   -- flipped: light from below, from the line
			t:SetPoint("BOTTOMLEFT", line, i == 1 and "TOPLEFT" or "TOP")
			t:SetPoint("BOTTOMRIGHT", line, i == 1 and "TOP" or "TOPRIGHT")
			if strip then t:SetPoint("TOP", strip, "TOP") else t:SetHeight(FLARE_H) end
			flares[t] = i == 1 and { 0, 1 } or { 1, 0 }
			t.shyAccent = owner.shyAccent
			Flare(t, flares[t])
			flare[i] = t
		end
		line.shyFlare = flare
	end
	if flare then
		line.shyFlared = flaring
		Follow(line)
		Over(line)
	end
end

-- A housing's own colors, each read from the look it wears now (h.look, h.lookZone): made once a housing.
function LOOK.Tones(h)
	local RV = LOOK.RIVETED
	-- (The plate is the ground: on a window as on a piece, it fades with the Background.)
	local function Through() return min(1, Theme.Strength() * 1.6) end
	local function Well(key)
		return function()
			local w = h.lookZone and h.lookZone[key]
			if not w then return 0, 0, 0, 0 end
			local c = w.color
			return c[1], c[2], c[3], (h.solid and w.solid or w.alpha) * UI.LookThrough(h.look)
		end
	end
	return {
		well = Well("well"),
		foot = Well("footWell"),
		rim = function()
			local c = C.hudStrip
			return UI.LookStrip(h.look, c[1], c[2], c[3], h.solid and 1 or UI.LookAlpha(h.look, c[4]), h)
		end,
		brushed = function() return 1, 1, 1, UI.LookThrough(h.look) end,
		sheen = function() return 1, 1, 1, RV.sheen * (h.solid and RV.solid or 1) * Through() end,
		lit = function() return 1, 1, 1, RV.lit * Through() end,
	}
end
-- A housing's tones, made the first time a part of it asks.
function Kin.Tones(h)
	local tones = h.lookTones
	if not tones then
		tones = LOOK.Tones(h)
		h.lookTones = tones
	end
	return tones
end

-- The shared parts a look shows on h, made now: at a dress, before a look kind's own regions are. A well only where it
-- is sunk now (under a head, round a placed content, over a foot band); one sunk later is made then. The rims are
-- made as a fit lays them (a look kind with a well wears none).
function Kin.Need(h, zone)
	local Shows = UI.LookShows
	local deep = zone and zone.well and ((h.zoneHead or 0) > 0 or h.content ~= nil)
	local low = zone and zone.footWell and (h.zoneFoot or 0) > 0
	for _, name in ipairs(Kin.PART_ORDER) do
		local need
		if name == "shade" then
			need = h.shaded
		elseif name == "wellFill" or name == "well" then
			need = deep
		elseif name == "footFill" or name == "footWell" then
			need = low
		elseif name ~= "rims" then
			need = Shows(h, name)
		end
		if need and rawget(h, name) == nil then Kin.Make(h, name) end
	end
end

-- A well's part (or the rims) in the look's zones: its art and color, or hidden in a look without that well.
Kin.ZONED = { "well", "wellFill", "footWell", "footFill", "rims" }
Kin.WELL_OF = { well = "well", wellFill = "well", footWell = "footWell", footFill = "footWell" }
Kin.TONE_OF = { wellFill = "well", footFill = "foot" }
function Kin.DressWell(h, name, t)
	if name == "rims" then
		local rim = Kin.Tones(h).rim
		for _, region in ipairs(t) do Theme.Paint(region, rim) end
		return
	end
	local zone = h.lookZone
	local w = zone and zone[Kin.WELL_OF[name]]
	if not w then
		t:Hide()
	elseif Kin.TONE_OF[name] then
		Theme.Paint(t, Kin.Tones(h)[Kin.TONE_OF[name]])
	else
		UI.Mipped(t, w.art)
		t:SetTextureSliceMargins(w.slice, w.slice, w.slice, w.slice)
	end
end

-- Dresses a housing in a look. p: fill = its fill texture (fitted to h.to inside h.inset unless p.fitTo and
-- p.fitInset say where), forged = the regions of the forged make alone (the edge, brackets, caps, facets),
-- metal = the color of its edge, gloss / line / strip = its title strip's. look = false: no look at all, every
-- region of the looks put away and the forged make's left as its owner has them (an inner piece).
function UI.LookDress(h, look, p)
	-- (Leaving a look of its own file: it gives back what it changed of the window's own, its `undress`.)
	local was = h.look and KINDS[h.look]
	if was and was.undress and h.look ~= (look or Theme.LOOK_DEFAULT) then
		local ok, err = pcall(was.undress, h)
		if not ok then geterrorhandler()(err) end
	end
	h.look = look or Theme.LOOK_DEFAULT
	if p and p.fill then h.fill = p.fill end
	h.bare = look == false or nil   -- in no look: part of the piece it stands in, with no outline of its own (UI.Meet)
	h.noCorners = nil               -- (a look's fit says so again: a piece it gives none of its frame)
	if look == false then
		h.shaded = false
		if h.shadeOn then
			h.shadeOn = false
			Kin.Refill(h)
		end
		for _, region in ipairs(UI.LookParts(h)) do region:Hide() end
		if p and p.line then UI.LookLine(h.owner, p.line, false, p.strip) end
		if UI.Meet then UI.Meet.Fitted(h) end
		return
	end
	h.stamp = Theme.LookStamp()   -- the look options dressed in (a change of one dresses it again)
	h.dressed = (h.dressed or 0) + 1   -- counts its dresses: what a fit set for one dress it sets again for the next
	local began = debugprofilestop()
	if p and p.line then h.line = p.line end
	local Shows = UI.LookShows
	-- The shade is for a piece the world shows through; a window's housing may stand over its content (a
	-- map's border frame over the map), so a solid one casts none (nor one too small for it: LookFit).
	h.shaded = not h.solid and UI.LookShade(look) > 0
	-- The content's well, in the look's zones (its shape is LookFit's).
	local zone = UI.LOOK_ZONES[h.look]
	h.lookZone = zone
	-- The shared parts this look shows, made before a look kind's own regions: drawn under them, as they always were.
	h.dressing = true
	Kin.Need(h, zone)
	-- A look of its own file: its regions made the first time, every other kind's put away.
	local kind = KINDS[h.look]
	if kind then Kin.Kindled(h, h.look, kind) end
	Kin.Unkindle(h, kind and h.look or nil)
	-- Every part's art as it should be (UI.LookWear), before what goes by size lays its coordinates on it: the parts
	-- the look worn shows (another kind's stay put away, and take theirs as that kind is worn).
	Kin.AgainWorn(h)
	-- The core's shared regions, as the look's `parts` show them; the forged make's own, where it wears that make.
	-- (One it hides is hidden only if it was ever made.)
	for _, region in ipairs(p.forged) do region:SetShown(UI.LookSays("forged", h.look) == true) end
	local t = Kin.Show(h, "shade", h.shaded)
	if t then t:SetAlpha(UI.LookShade(look)) end
	t = Kin.Show(h, "halo", Shows(h, "halo"))
	if t then Theme.Tint(t, UI.LookAccent(h), 1) end
	t = Kin.Show(h, "edge", Shows(h, "edge"))
	if t then Theme.Tint(t, p.metal) end
	t = Kin.Show(h, "pane", Shows(h, "pane"))
	if t then Theme.Tint(t, UI.LookSays("pane", h.look) or WHITE, 1) end
	Kin.Show(h, "frost", Shows(h, "frost"))
	Kin.Show(h, "glaze", Shows(h, "glaze"))
	t = Kin.Show(h, "sky", Shows(h, "sky"))
	if t then t:SetAlpha(1) end
	t = Kin.Show(h, "foot", Shows(h, "foot"))
	if t then t:SetAlpha(UI.LookSays("footAlpha", h.look) or 1) end
	if not Shows(h, "sheen") then Kin.Show(h, "sheen", false) end   -- LookFit shows it when the pane is wide enough
	t = Kin.Show(h, "light", Shows(h, "light"))
	if t then Theme.Tint(t, UI.LookAccent(h), 1) end
	-- The steel: its brushing and sheen fade with the fill (the world through it is never filmed over), the sheen a
	-- little softer in a window, over what is written there.
	local brushed = Kin.Show(h, "brushed", Shows(h, "brushed"))
	local plateSheen = Kin.Show(h, "plateSheen", Shows(h, "plateSheen"))
	local lit = Kin.Show(h, "brushedLit", Shows(h, "brushedLit"))
	Kin.Show(h, "metalEdge", Shows(h, "metalEdge"))
	-- The wells and the rims made so far, in this look's zones (those made later are dressed as they are made).
	for _, name in ipairs(Kin.ZONED) do
		local part = rawget(h, name)
		if part then Kin.DressWell(h, name, part) end
	end
	if brushed then Theme.Tint(brushed, Kin.Tones(h).brushed) end
	if plateSheen then Theme.Tint(plateSheen, Kin.Tones(h).sheen) end
	if lit then Theme.Tint(lit, Kin.Tones(h).lit) end
	h.dressing = nil
	-- The title strip: its gloss where the look has one (UI.LookStrip); its line by look (UI.LookLine).
	if p.gloss then p.gloss:SetShown((select(5, UI.LookStrip(look, 0, 0, 0, 1)))) end
	if p.line then UI.LookLine(h.owner, p.line, look, p.strip) end
	-- The fill is set in under the edge's band (the forged edge covers its own). A look's own `inset`: one number for
	-- every side, or a function of the housing giving that or { left, top, right, bottom } (a frame of the game's whose
	-- border hangs further out one side, as its background sits).
	local inset = UI.LookSays("inset", h.look) or LOOK.FILL_IN
	if type(inset) == "function" then inset = inset(h) end
	local lay = h.fillLay or {}   -- (its own, filled in place at each dress)
	h.fillLay = lay
	lay.fill, lay.to, lay.at, lay.inset = p.fill, p.fitTo or h.to, p.fitInset or h.inset, inset
	h.fillAt = nil
	Kin.LayFill(h)
	UI.HeadLay(h)   -- (its strip inside this look's edge)
	-- (A look that lays a ground of its own on this housing puts our fill away: its `unfilled`.)
	p.fill:SetAlpha((kind and kind.unfilled and kind.unfilled(h)) and 0 or 1)
	if kind and kind.dress then kind.dress(h, p) end
	UI.LookFit(h, true)
	Kin.LayShown(h)
	UI.HeadFit(h)
	Kin.dressClock:Lap(debugprofilestop() - began)
end

-- A UI.Panel's housing, dressed in `look`, or in the theme's when nil (and again whenever that changes);
-- false: in none, as a piece standing inside another housing (a card docked in a deck).
-- A housing's own accent in place of the theme's, for what it means (a chat bubble's yell, in yell red): every part
-- of its look that wears your color wears this one instead, in every look (a galaxy's halo and glow, a grove's gems
-- and leaves, the terminal's phosphor, a leather's neon and stitching), and it is dressed again at once. A table
-- of r, g, b (kept: asking again for the same one changes nothing), or nil for the theme's again.
function UI.SetAccent(f, color)
	if f.shyAccentOf == color then return end
	f.shyAccentOf = color
	local accent = nil
	if type(color) == "table" then
		accent = function() return color[1], color[2], color[3] end
	end
	local was = f.shyAccent or Theme.Accent
	f.shyAccent = accent
	local h = f.shyLook
	if h then h.accent = accent end
	-- What took the accent as it was made (the brackets, a look's own line and trim) wears the new one, and what
	-- asks for it through a function of its own asks again (Theme.Rewear).
	for _, region in ipairs(f.shyHousing or {}) do Theme.Rewear(region, was, accent or Theme.Accent) end
	-- The line under the header: one color, or the theme's ramp (Ramp); a look's flare over it.
	local line = f.shyLine
	if line then
		line.shyAccent = accent
		Ramp(line)
		for _, t in ipairs(line.shyFlare or {}) do
			t.shyAccent = accent
			Flare(t, flares[t])
		end
	end
	if h then UI.SetLook(f, f.shyLookFixed) end
end

-- A wash of a meaning color over the whole of a piece, its content too: a state anyone tells at a glance (the quest
-- card while you've taken a step out of your guide's order). A frame of its own over the piece's, taking no clicks.
-- nil takes it away. Asking again for the color it has changes nothing.
local WASH = { alpha = 0.15, over = 30 }   -- how strong; how many frame levels over the piece it lies
function UI.SetWash(f, color, alpha)
	local wash = f.shyWash
	if not color then
		if wash then wash:Hide() end
		return
	end
	if not wash then
		wash = CreateFrame("Frame", nil, f)
		wash:SetAllPoints()
		wash:EnableMouse(false)
		wash.fill = wash:CreateTexture(nil, "OVERLAY")
		wash.fill:SetAllPoints()
		f.shyWash = wash
	end
	wash:SetFrameLevel(f:GetFrameLevel() + WASH.over)
	if wash.color ~= color or wash.alpha ~= alpha then
		wash.color, wash.alpha = color, alpha
		Theme.Paint(wash.fill, color, alpha or WASH.alpha)
	end
	wash:Show()
end

function UI.SetLook(f, look)
	local h = f.shyLook
	if not h then return end
	f.shyLookFixed = look
	looked[f] = look == nil and Kin.PanelDress or nil
	Kin.PanelDress(f)
end

-- A piece's own background strength, in place of the family's Background setting. For a UI.Panel made with `hud`.
--   UI.SetGlass(f, percent)   0 to 100; nil: the Background setting's again
--   UI.Glass(f)               its own percent, nil while it follows the setting
--   UI.GlassThin(f)           true while its ground is too thin to carry small words: its owner outlines them
-- From 1 to 100 its ground is painted at that strength and its frame stays whole. At 0 it is clear: no ground, no
-- frame, nothing of its look. Only what it holds is drawn. One repaint per change, nothing per frame.
UI.GLASS_THIN = 40   -- percent: under it small words are outlined
function UI.SetGlass(f, percent)
	if percent ~= nil then percent = max(0, min(100, percent)) end
	if f.shyGlassAt == percent then return end
	local was = f.shyGlassAt
	f.shyGlassAt, f.shyGlass = percent, percent and percent / 100 or nil
	local h = f.shyLook
	if not h then return end
	if percent == 0 then
		-- Clear: the look is taken off (every region of it put away) and the forged edge with it.
		f.shyGlassLook = f.shyLookFixed
		UI.SetLook(f, false)
		f.shyEdge:Hide()
	elseif was == 0 then
		-- (Dressed again in the look it had: the dress shows the edge where that look wears it.)
		local look = f.shyGlassLook
		f.shyGlassLook = nil
		UI.SetLook(f, look)
	else
		Kin.Refill(h)
	end
end
function UI.Glass(f)
	return f.shyGlassAt
end
function UI.GlassThin(f)
	local a = f.shyGlass
	if a == nil then a = Theme.Strength() end
	-- (One read at a glance keeps a ground no clearer than UI.GROUND.read.)
	if a > 0 and f.shyLook and f.shyLook.read then return false end
	return a * 100 < UI.GLASS_THIN
end
-- A panel dressed in its look (the one it is fixed to, else the theme's). One function for every panel, and one list
-- of what it is dressed with a panel, filled in place: a theme change dresses many.
function Kin.PanelDress(f)
	local h = f.shyLook
	local wear = f.shyLookFixed
	if wear == nil then wear = Theme.Look() end
	local p = f.shyDressWith or {}
	f.shyDressWith = p
	p.fill, p.fitTo, p.fitInset, p.forged, p.metal = f.shyBg, h.fitTo, h.fitInset, h.forged, f.shyMetal or Theme.skin.metal
	-- (A header put away, UI.PanelHead, stays so: its gloss isn't shown again.)
	p.gloss, p.line, p.strip = not f.shyHeadless and f.shyGloss or nil, f.shyLine, f.shyStrip
	UI.LookDress(h, wear, p)
	UI.PlaceBody(f)   -- its content clear of this look's work round the edge (UI.Body)
	-- (The head's ground goes where the fill goes: a look laying its own ground puts both away.)
	if f.shyHeadBack then f.shyHeadBack:SetAlpha(f.shyBg:GetAlpha()) end
	UI.SetFill(f, f.shyFill)
	if f.shyStrip then
		-- The strip by look (UI.LookStrip), at the look's alpha for a solid strip (a window's as it is).
		local strip = f.shyStripColor
		-- Kept on the panel too: what its tabs' words stand on (UI.Tabs).
		f.shyStripFace = f.shyStripFace or function()
			local r, g, b, a = Color(strip)
			r, g, b, a = UI.LookStrip(h.look, r, g, b, h.solid and a or UI.LookAlpha(h.look, a), h)
			return r, g, b, a
		end
		Theme.Paint(f.shyStrip, f.shyStripFace)
		if f.shyGloss then
			f.shyGloss:SetShown(not f.shyHeadless and (select(5, UI.LookStrip(h.look, 0, 0, 0, 1))) or false)
			if not h.solid then
				f.shyGlossTone = f.shyGlossTone or function()
					return 1, 1, 1, UI.LookAlpha(f.shyLook.look, (select(4, Color(f.shyStripColor))))
				end
				Theme.Tint(f.shyGloss, f.shyGlossTone)
			end
		end
	end
end

-- A housing in the theme's look, dressed again as the theme changes: at once when in sight, else as it comes into sight
-- (a shut window as it opens). Dressed whole for another look or its options, else its art given back and fitted.
local function Redress(f)
	local dress, h = looked[f], f.shyLook
	if not (dress and h and h.owed) then return end
	h.owed = nil
	-- (Same look, same colors and font: only the words' effect changed, and nothing of the housing's.)
	local painted, font = Theme.Painted(), Theme.FontShown()
	if h.look ~= Theme.Look() or h.stamp ~= Theme.LookStamp() then
		dress(f)
	elseif h.painted ~= painted or h.paintedFont ~= font then
		UI.LookRestore(h)
	end
	h.painted, h.paintedFont = painted, font
end
function Due(h)
	h.owed = nil
	local f = h.owner
	if f and f.shyLook == h then
		h.owed = true
		Redress(f)
	end
end
Shy:On("SHY_THEME", function()
	for f in pairs(looked) do
		if f.shyLook then f.shyLook.owed = true end
		if not Shy.WhenSeen(f, f, Redress) then Redress(f) end
	end
end)

local FACET = 30   -- size of a bottom corner fold

function UI.Panel(f, opts)
	opts = opts or {}
	if not f.shyBg then
		-- Every region of the housing (not the content): the faded HUD's watch fades these alone.
		local house = {}
		f.shyHousing = house
		Shy.Skin.NewHome()
		local function House(region)
			house[#house + 1] = region
			return region
		end
		-- A sample's own accent (a preset's card), worn by its brackets, its line and its look's parts: always a
		-- function, as Theme.Accent is (a look may call it).
		local accent = opts.accent
		if type(accent) == "table" then
			local c = accent
			accent = function() return c[1], c[2], c[3] end
		end
		f.shyAccent = accent
		-- Its own look options too (a preset's), read by its look through UI.LookOption.
		f.shyOptions = opts.options
		-- A window, not a piece on screen (a look may frame the two apart: the native look frames windows alone).
		f.shyWindow = opts.window and true or nil
		-- A piece on screen during play, and a window, wears the theme's look: its fill, strip and gloss stand a
		-- few sublevels up, leaving the shade and the halo room under them (BACKGROUND -8 and -7, the sky, sheen
		-- and foot -5 to -3). looks = false: an inner piece, none; looks = { to, inset }: fitted to that rect.
		local looks = opts.looks ~= false and (opts.hud or opts.cap or opts.look or opts.window or opts.looks) and true or false
		local forged = {}   -- the regions of the forged make alone
		f.shyBg = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -6 or -8))
		f.shyBg:SetAllPoints()
		f.shyEdge = House(f:CreateTexture(nil, "BORDER"))
		f.shyEdge:SetAllPoints()
		UI.Mipped(f.shyEdge, UI.EDGE)
		f.shyEdge:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
		forged[#forged + 1] = f.shyEdge
		local top = 2   -- the title strip starts inside the edge
		-- A console piece's `title` is its whole header height, so the strip is that less the edge.
		local strip = opts.title and (opts.cap and opts.title - top or opts.title)
		local brackets = opts.brackets
		if opts.cap then
			f.shyCap = {}   -- always empty: a header has no cap art over it
			-- A console piece has brackets only when it has a title.
			if brackets == nil then brackets = opts.title and UI.BRACKET_SIZE or false end
			local floor = 3
			if opts.cap == "both" then
				f.shyFoot = Cap(f, true)
				for _, t in ipairs(f.shyFoot) do
					House(t)
					forged[#forged + 1] = t
				end
				floor = UI.CAP_H - 1
			end
			if opts.facets ~= false then
				for i = 1, 2 do
					local t = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and 0 or -5))
					t:SetTexture(UI.FACET)
					t:SetSize(FACET, FACET)
					if i == 1 then
						t:SetPoint("BOTTOMLEFT", 3, floor)
					else
						t:SetTexCoord(1, 0, 0, 1)
						t:SetPoint("BOTTOMRIGHT", -3, floor)
					end
					forged[#forged + 1] = t
				end
			end
		end
		if brackets ~= false then
			local size = UI.BRACKET_SIZE   -- always this size; a number in opts.brackets is ignored
			f.shyBrackets = {}
			for i, def in ipairs(BRACKETS) do
				local t = House(f:CreateTexture(nil, "BORDER", nil, 1))
				UI.Mipped(t, UI.BRACKET)
				t:SetTexCoord(def[2], def[3], def[4], def[5])
				t:SetSize(size, size)
				t:SetPoint(def[1])
				-- The bracket art is white, so it is tinted with the accent itself.
				Theme.Tint(t, UI.LookAccent(f))
				f.shyBrackets[i] = t
				forged[#forged + 1] = t
			end
		end
		if opts.title then
			f.shyStrip = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -2 or -7))
			f.shyStrip:SetPoint("TOPLEFT", 2, -top)
			f.shyStrip:SetPoint("TOPRIGHT", -2, -top)
			f.shyStrip:SetHeight(strip)
			f.shyStripColor = (opts.hud or opts.glazed) and C.hudStrip or C.bgHot
			Theme.Paint(f.shyStrip, f.shyStripColor)
			-- Its middle (UI.OnHead): a piece on screen keeps a console piece's lip, a window a window's (opts.lip: UI.Head's).
			f.shyHeadMid = UI.HeadMiddle(top, strip, opts.lip or ((opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip))
			local gloss = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -1 or -6))
			gloss:SetAllPoints(f.shyStrip)
			UI.Mipped(gloss, UI.GLOSS)
			f.shyGloss = gloss
			-- The gloss takes the strip's opacity.
			if opts.hud or opts.glazed then Theme.Tint(gloss, function() return 1, 1, 1, C.hudStrip[4] end) end
		end
		if opts.line ~= false then
			-- Under the title strip, or just inside the top edge without one.
			f.shyLine = House(UI.HeadLine(f))
			local y = strip and -(top + strip) or -top
			f.shyLine:SetPoint("TOPLEFT", 2, y)
			f.shyLine:SetPoint("TOPRIGHT", -2, y)
		end
		if looks then
			local fit = type(opts.looks) == "table" and opts.looks or nil
			f.shyLook = UI.LookBuild(f, fit and fit.to or f, fit and fit.inset or { 0, 0, 0, 0 }, function(_, region) House(region) end)
			f.shyLook.plate = true
			-- The forged make's edge is a frame's nine slice too: drawn crisp with the look's own (Kin.Lay), its
			-- strip and line inside it on the same pixels (UI.HeadLay).
			if not fit then
				Kin.art[f.shyEdge] = { UI.EDGE, nil, nil, UI.EDGE_SLICE }
				Kin.Lay(f.shyLook, f.shyEdge, 0)
			end
			UI.HeadParts(f.shyLook, { strip = f.shyStrip, line = f.shyLine, to = f, rim = top, height = strip or 0 })
			-- Under the strip, the head's own ground at the fill's sublevel (UI.SetFill paints it): in a look whose strip
			-- lets the plate show, the head stays as solid as the frame whatever the Background. (Where it meets the fill
			-- the two are one color, so neither lies over the other.)
			if f.shyStrip then
				f.shyHeadBack = House(f:CreateTexture(nil, "BACKGROUND", nil, -6))
				f.shyHeadBack:SetAllPoints(f.shyStrip)
			end
			f.shyLook.mini = opts.mini == true   -- the look's mini border (its own simpler, smaller make: h.mini)
			-- A bar's housing (h.slim): long, and barely taller than a frame's corners. A look whose frame is sized by
			-- the piece keeps it whole on one while its corners fit at all (Heritage).
			f.shyLook.slim = opts.slim == true
			-- A row of icons on a frame's edge (h.row): a look whose nameplates wear a make of their own wears it here
			-- too (Native: its small line, as a plate's).
			f.shyLook.row = opts.row == true
			-- (A piece that can't be measured tells its size: { w, tall, per }, UI.LookTell.)
			f.shyLook.told = opts.told
			f.shyLook.tip = opts.tip == true   -- a hover's (a look may wear its tooltip's make: Native, the game's own)
			f.shyLook.read = opts.read == true   -- read at a glance over the world: its ground no clearer than UI.GROUND.read
			if strip then
				local lip = (opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip
				f.shyLook.headStripTop = top
				f.shyLook.headStripH = strip
				f.shyLook.headStripH0, f.shyLook.headLip = strip, lip   -- (as made: UI.HeadFit grows it from there)
				f.shyLook.headLine = top + strip
				f.shyLook.headTo = f
				f.shyLook.headY = UI.HeadMiddle(top, strip, lip)
			end
			f.shyLook.forged = forged
			f.shyLook.brackets = f.shyBrackets   -- (the forged make's corner accents: UI.LookCorners)
			-- A window: no shade or glass round it, its ground at the Background itself rather than through the look's curve.
			f.shyLook.solid = not (opts.hud or opts.cap or opts.glazed)
			f.shyLook.cap = opts.cap and true or nil   -- a housing (the console's deck behind the bars): a look may ground it
			f.shyLook.bars = opts.bars and true or nil   -- the action bars' own housing: a look may frame it as the game's bars
			-- (`fill`: the fill's own inset in the panel's rect, when it goes with the look's: a housing standing past it.)
			if fit then f.shyLook.fitTo, f.shyLook.fitInset = f, fit.fill or { 0, 0, 0, 0 } end
			-- Its head (the zones, UI.LOOK_ZONES): its strip down to its line's foot; a look fitted elsewhere says its own.
			f.shyLook.zoneHead = (fit and fit.head) or (strip and not fit and top + strip + UI.LINE) or 0
		end
	end
	-- A window's ground and a piece's are the one Background setting's (a plain plate's, a card's, stay solid).
	UI.SetFill(f, opts.fill or ((opts.hud or opts.glazed or opts.window) and C.hud) or C.panel)
	UI.SetBorder(f, opts.border or Theme.skin.metal)
	if f.shyLook then UI.SetLook(f, opts.look or f.shyLookFixed) end
	return f
end

-- A look's card (the setup window's Theme page, the hub): a scene of dusk sky over dark ground with a
-- housing of that look standing in it, a row of cooldowns riding its top edge and two bars in it (the
-- vessel's silhouette, in the real art at true size), its name and its sentence under. The housing is a
-- UI.Panel in the look, so it carries the accent and the Background strength as the real ones do.
--   UI.LookCard(parent, width, look, { onClick(look), onEnter(look), onLeave(look), scene = height, accent = color })
--   (accent: a color or a function giving one, the card's own: a preset shown in its color while another is worn;
--   options: its look's options, the card's own, read through UI.LookOption)
--   card:Paint(on, inUse)   lit when picked; "in use" at its corner for the look the theme wears
-- The theme cards' scene: its world's colors, and the pieces standing in it.
local STAGE = { badgeIn = 6, badgeLevel = 10,
	sky = { 0.20, 0.26, 0.36 },
	haze = { 0.44, 0.40, 0.36 },
	ground = { 0.17, 0.17, 0.13 },
	deep = { 0.07, 0.07, 0.065 },
	health = { 0.17, 0.76, 0.31 },
	pieceH = 38,
	tile = 16,
	tiles = 4,
}
-- The scene's colors, for whoever draws a housing standing in the same world (the theme chooser's preview).
UI.SCENE = { sky = STAGE.sky, haze = STAGE.haze, ground = STAGE.ground, deep = STAGE.deep, health = STAGE.health }

function UI.LookCard(parent, width, look, opts)
	opts = opts or {}
	local sceneH = opts.scene or 96
	local card = CreateFrame("Button", nil, parent)
	-- Its sentence under the name, or on a narrow card its few words on one line (opts.short).
	card:SetSize(width, sceneH + (opts.short and 44 or 64))
	UI.Skin(card)
	card.look = look
	card.glow = card:CreateTexture(nil, "BORDER", nil, -1)
	card.glow:SetTexture(Shy.MEDIA .. "Glow")
	card.glow:SetTextureSliceMargins(24, 24, 24, 24)
	card.glow:SetPoint("TOPLEFT", -3, 3)
	card.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	Theme.Tint(card.glow, C.hot, 0.6)
	card.glow:Hide()

	-- The scene: sky to a hazy horizon, then the ground falling dark; the world the housing stands over.
	local scene = CreateFrame("Frame", nil, card)
	scene:SetPoint("TOPLEFT", 1, -1)
	scene:SetPoint("TOPRIGHT", -1, -1)
	scene:SetHeight(sceneH)
	scene:SetClipsChildren(true)
	local sky = scene:CreateTexture(nil, "BACKGROUND")
	sky:SetColorTexture(1, 1, 1, 1)
	sky:SetGradient("VERTICAL", CreateColor(STAGE.haze[1], STAGE.haze[2], STAGE.haze[3], 1), CreateColor(STAGE.sky[1], STAGE.sky[2], STAGE.sky[3], 1))
	sky:SetPoint("TOPLEFT")
	sky:SetPoint("TOPRIGHT")
	sky:SetHeight(sceneH * 0.56)
	local ground = scene:CreateTexture(nil, "BACKGROUND")
	ground:SetColorTexture(1, 1, 1, 1)
	ground:SetGradient("VERTICAL", CreateColor(STAGE.deep[1], STAGE.deep[2], STAGE.deep[3], 1), CreateColor(STAGE.ground[1], STAGE.ground[2], STAGE.ground[3], 1))
	ground:SetPoint("TOPLEFT", sky, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT")
	card.scene = scene
	-- The card's hairline stands over the scene and everything in it: under them, the scene (a frame, a unit in)
	-- covered its edge wherever that unit lands between two pixels.
	local rim = CreateFrame("Frame", nil, card)
	rim:SetAllPoints()
	rim:SetFrameLevel(card:GetFrameLevel() + 20)
	for _, edge in ipairs(card.shyEdges) do edge:SetParent(rim) end

	-- The housing, a little under the scene's middle, with the row of cooldowns riding its top edge.
	local piece = CreateFrame("Frame", nil, scene)
	local pieceW = max(60, width - 2 - 2 * 24)
	piece:SetSize(pieceW, STAGE.pieceH)
	piece:SetPoint("CENTER", 0, -(STAGE.tile / 2) + 2)
	-- (In the bars' housing's own make, `bars`: the look's best frame on show. The game's look frames it as the game's bars.)
	UI.Panel(piece, { cap = true, facets = false, line = false, brackets = 10, hud = true, bars = true, look = look, accent = opts.accent,
		options = opts.options })
	card.piece = piece
	local tiles = CreateFrame("Frame", nil, piece)
	tiles:SetFrameLevel(piece:GetFrameLevel() + 2)
	tiles:SetSize(STAGE.tiles * (STAGE.tile + 2) - 2, STAGE.tile)
	tiles:SetPoint("TOP", piece, "TOP", 0, STAGE.tile / 2)
	-- Real slots, in the card's look: they wear the finish the look gives (card:SetSlots(key) another: the one picked).
	card.tiles = {}
	for i = 1, STAGE.tiles do
		local tile = CreateFrame("Frame", nil, tiles)
		tile:SetSize(STAGE.tile, STAGE.tile)
		tile:SetPoint("LEFT", (i - 1) * (STAGE.tile + 2), 0)
		card.tiles[i] = Shy.Slot.New(tile, { look = look, size = STAGE.tile, hover = false })
	end
	function card:SetSlots(key)
		for _, slot in ipairs(self.tiles) do slot:Set({ look = self.look, style = key, size = STAGE.tile, hover = false }) end
	end
	-- Two bars in the housing, in its block: health, then power in your color, filled as the look's bars are
	-- (card:SetBar(file) fills them with another design: the one picked).
	card.fills = {}
	local function Bar(y, h, color)
		local track = piece:CreateTexture(nil, "ARTWORK")
		track:SetPoint("TOPLEFT", 8, -y)
		track:SetPoint("TOPRIGHT", -8, -y)
		track:SetHeight(h)
		UI.Paint(track, C.track)
		local fill = piece:CreateTexture(nil, "ARTWORK", nil, 1)
		fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
		fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1)
		fill:SetWidth((pieceW - 18) * 0.72)
		Theme.Tint(fill, color)
		card.fills[#card.fills + 1] = fill
	end
	Bar(STAGE.tile / 2 + 5, 9, STAGE.health)
	Bar(STAGE.tile / 2 + 16, 6, opts.accent or Theme.Accent)
	function card:SetBar(file)
		for _, fill in ipairs(self.fills) do
			UI.Mipped(fill, file, "REPEAT", "CLAMP")
			fill:SetHorizTile(true)
		end
	end
	card:SetBar(Shy.Skin and Shy.Skin.HatchFor(look) or Shy.MEDIA .. "Bar")

	card.name = UI.Text(card, UI.LOOK_NAMES[look], UI.TYPE.card, true)
	card.name:SetPoint("TOPLEFT", 10, -sceneH - 8)
	-- "In use" on the picture's corner, a badge over it: never on the name's line, which a long name fills.
	card.used = UI.Badge(card)
	card.used:SetFrameLevel(card:GetFrameLevel() + STAGE.badgeLevel)
	card.used:SetPoint("TOPRIGHT", scene, "TOPRIGHT", -STAGE.badgeIn, -STAGE.badgeIn)
	card.used:Set({ text = "In use", color = C.good })
	card.words = UI.Text(card, opts.short and UI.LOOK_SHORT[look] or UI.LOOK_WORDS[look], UI.TYPE.note, false, C.dim)
	card.words:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
	card.words:SetWidth(width - 20)
	card.words:SetWordWrap(not opts.short)
	card.words:SetJustifyH("LEFT")

	function card:Paint(on, inUse)
		self.on = on
		self.used:SetShown(inUse and true or false)
		UI.SetFill(self, on and C.row or C.bg)
		UI.SetBorder(self, (on or self.hover) and C.hot or C.border)
		UI.Ink(self.name, on and C.head or C.text)
		self.glow:SetShown(on and true or false)
	end
	card:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if opts.onClick then opts.onClick(self.look) end
	end)
	card:SetScript("OnEnter", function(self)
		self.hover = true
		UI.SetBorder(self, C.hot)
		if opts.onEnter then opts.onEnter(self.look) end
	end)
	card:SetScript("OnLeave", function(self)
		self.hover = false
		UI.SetBorder(self, self.on and C.hot or C.border)
		if opts.onLeave then opts.onLeave(self.look) end
	end)
	return card
end

-- Shy's own words, the one way they are made: every string of ours on the screen comes from UI.Text or UI.Words (or
-- is a slot's count, Slot:Count, or a game window's own text the skin dresses), so it wears the text effect and
-- reads on any look's ground.
--   UI.Text(parent, text, size, brand, color)   brand: the theme's title font (Theme.Face); else the game's plain one
--   UI.Words(parent, font, color, opts)         any font object: UI.NameFont (names, figures, every alphabet),
--                                               UI.TextFont (running text), UI.TitleFont (kept in the theme's font);
--                                               or a number: the rounded face at that very size (10.5 too), for
--                                               figures and marks of our own (Latin only)
--       opts.layer ("OVERLAY"), opts.justify ("LEFT"), opts.wrap (false: one line)
--       opts.world: words over the world, a bar or the map, not on a housing (a nameplate's, a buff's count, a map
--                   pin's name): the font object brings its outline ("OUTLINE"), a fine shadow under it, no look's
--                   effect, and no ink unless `color` is given (their owner colors them as they change)
-- Words on a face of their own color (a button, a caption, a paper) are inked for it: UI.FaceInk, UI.Letter.
-- Coins sit level with the digits of whichever string of ours they land on (UI.MoneyFit, read off that string
-- as the words are set). A price is often made before its string is known, so the string fits it.
-- (Set first, before any other wrap of SetText: Theme's effect wraps over this one.)
-- (One function for every string: the string keeps the setter it had.)
function UI.CoinsSet(self, text, ...)
	return self.shySet(self, UI.MoneyFit(text, self), ...)
end
local function FitsCoins(fs)
	fs.shySet = fs.SetText
	fs.SetText = UI.CoinsSet
end

function UI.Text(parent, text, size, brand, color)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FitsCoins(fs)
	if brand then Theme.Face(fs, size or UI.TYPE.title)   -- Shy's own words: the theme's font, following it
	elseif size then fs:SetFont((GameFontHighlight:GetFont()), size, "") end
	if not brand then Theme.Wear(fs) end   -- (either way it wears the text effect: Theme.Face letters it too)
	Theme.Ink(fs, color or C.text)
	fs:SetText(text or "")
	fs:SetJustifyH("LEFT")
	return fs
end

-- The game's cursor as large as the game draws it: the size the player chose (cursorSizePreferred), or by the
-- screen where the game picks. UI.CursorPixels() in screen pixels, UI.CursorSide() in UIParent's units. Its point is
-- its top left corner.
UI.CURSOR = { [0] = 32, 48, 64, 96, 128, picked = 32, pickedLarge = 48, large = 2000 }   -- large: screen lines
function UI.CursorPixels()
	local c = UI.CURSOR
	local _, high = GetPhysicalScreenSize()
	return c[tonumber(C_CVar.GetCVar("cursorSizePreferred")) or -1] or (high >= c.large and c.pickedLarge or c.picked), high
end
function UI.CursorSide()
	local pixels, high = UI.CursorPixels()
	return pixels * UIParent:GetHeight() / high
end

local WORLD_SHADOW = 0.8   -- under outlined words over the world: a fine shadow, so the outline isn't doubled
UI.WORLD_SHADOW = WORLD_SHADOW

-- A soft shade under words over the world that no panel holds (a unit's line under its plate): the shade a plaque
-- casts, sliced so its edge stays soft at any size. One texture; its owner lays it round the words' ink
-- (Theme.Capitals), and moves it only when the words change. Its edge fades over `fade` units (two texels a unit):
-- laid half of that past where it should seem to end.
UI.WORD_SHADE = { fade = 6, alpha = 0.7, slice = 12 }
function UI.WordShade(parent)
	local t = parent:CreateTexture(nil, "BACKGROUND", nil, -8)
	local s = UI.WORD_SHADE
	t:SetTexture(Shy.MEDIA .. "PlaqueShade")
	t:SetTextureSliceMargins(s.slice, s.slice, s.slice, s.slice)
	t:SetAlpha(s.alpha)
	return t
end

function UI.Words(parent, font, color, opts)
	opts = opts or {}
	local fs = parent:CreateFontString(nil, opts.layer or "OVERLAY")
	FitsCoins(fs)
	if type(font) == "number" then fs:SetFont(Shy.FONT_ROUNDED, font, "") else fs:SetFontObject(font) end
	fs:SetJustifyH(opts.justify or "LEFT")
	if opts.wrap == false then fs:SetWordWrap(false) end
	if opts.world then
		fs:SetShadowOffset(WORLD_SHADOW, -WORLD_SHADOW)
		fs:SetShadowColor(0, 0, 0, 1)
	else
		UI.Follow(fs)   -- a title keeps up with the theme's font
		Theme.Wear(fs)
	end
	-- (After the font: a font object brings its own color. Words over the world are colored by their owner as they
	-- change, unless a color is given.)
	if color or not opts.world then UI.Ink(fs, color or C.text) end
	return fs
end

-- A price as typed: "1g 20s 5c", "1g20s", "20s", "1.5g"; a bare number is copper. nil for anything else.
local COIN_UNIT = { g = 10000, s = 100, c = 1 }
function UI.ParseMoney(text)
	text = strtrim((text or ""):lower())
	if text == "" then return nil end
	local bare = tonumber(text)
	if bare then return bare >= 0 and math.floor(bare + 0.5) or nil end
	local copper, rest = 0, text:gsub("%s+", "")
	for amount, unit in rest:gmatch("(%d*%.?%d+)([gsc])") do
		copper = copper + tonumber(amount) * COIN_UNIT[unit]
	end
	-- (Every letter must have been a part of a coin: "12x" or "g" alone is no price.)
	if rest:gsub("%d*%.?%d+[gsc]", "") ~= "" then return nil end
	return math.floor(copper + 0.5)
end

-- How long ago a time (time()'s seconds) was, in words: "just now", "40 min ago", "3 h ago", "2 days ago". nil for none.
function UI.Ago(at)
	if not at then return nil end
	local seconds = time() - at
	if seconds < 120 then return "just now" end
	if seconds < 3600 then return ("%d min ago"):format(math.floor(seconds / 60)) end
	if seconds < 2 * 86400 then return ("%d h ago"):format(math.floor(seconds / 3600)) end
	return ("%d days ago"):format(math.floor(seconds / 86400))
end

-- Money with coin icons. size: the size of the text it stands in (12 unless told). at: the font string it is set
-- on, when the caller has it (see UI.MoneyFit).
--   short true    silver and copper are dropped from 100 gold up
function UI.Money(copper, short, size, at)
	if short and copper >= 100 * COPPER_PER_GOLD then copper = copper - copper % COPPER_PER_GOLD end
	return UI.MoneyFit(C_CurrencyInfo.GetCoinTextureString(copper, size), at, size)
end

-- Every coin in a text as tall as the digits beside it and level with them, for the font string it is set on.
-- How the game sets a picture in a line of text (measured, with squares of known size in each kind of text):
--   its size is in twelfths of the text's own size, whatever that is: 12 is as tall as the text is large;
--   its offsets are screen pixels, whatever the scale, and a positive one is up;
--   it stands on the middle of the line, which in the name and text fonts is under the middle of the capitals
--   (COIN.lift of the text's size), and in the title fonts and the game's font is on it;
--   a font string's line spacing raises it by that much; whether the text wraps makes no difference.
-- So a coin is COIN.tall twelfths (its disc as tall as a capital), raised by the lift and lowered by the spacing, in
-- the pixels of where it stands.
--   UI.MoneyFit(text, at, size)   at: the font string (its font, size, spacing and scale are read); with none, the
--                                 name or text font at `size` (12), no spacing, the screen's own scale
-- A text with no coins of the game's in it comes back as it is.
UI.COIN = { tall = 10, lift = 0.075 }
function UI.MoneyFit(text, at, size)
	if issecretvalue(text) or type(text) ~= "string" or not text:find("|TInterface\\MoneyFrame\\UI-", 1, true) then return text end
	local COIN = UI.COIN
	local lift, spacing, scale = COIN.lift, 0, UIParent:GetEffectiveScale()
	size = size or 12
	if at then
		local file, tall = at:GetFont()
		if type(file) == "string" and not issecretvalue(file) and not file:find("Nunito", 1, true) then lift = 0 end
		if type(tall) == "number" and not issecretvalue(tall) and tall > 0 then size = tall end
		local apart, here = at:GetSpacing(), at:GetEffectiveScale()
		if type(apart) == "number" and not issecretvalue(apart) then spacing = apart end
		if type(here) == "number" and not issecretvalue(here) and here > 0 then scale = here end
	end
	if type(scale) ~= "number" or issecretvalue(scale) then scale = 1 end
	local up = floor((lift * size - spacing) * scale / PixelUtil.GetPixelToUIUnitFactor() + 0.5)
	return (text:gsub("(|TInterface\\MoneyFrame\\UI%-%a+Icon):%d+:%d+:(%-?%d+):%-?%d+|t", "%1:" .. COIN.tall .. ":" .. COIN.tall .. ":%2:" .. up .. "|t"))
end

-- Player-made text (names, guilds, chat) can be in any alphabet and the display font is Latin only.
-- UI.NameFont returns a font family: the rounded font for Latin, Cyrillic, Greek, Thai, symbols and
-- emoji (the game falls back between files only per alphabet, so all of that is inside the one file),
-- Blizzard's own for Korean and Chinese (GameFonts.xml). One family per look, size and flags, created once.
--   fs:SetFontObject(UI.NameFont(13))
--   UI.NameFont(size, "OUTLINE", { roman = file, russian = file }, "lookName")
local NAME_FILES = { roman = Shy.FONT_ROUNDED, russian = Shy.FONT_ROUNDED }
local ASIAN_FILES = {
	korean = "Fonts\\2002.TTF",
	simplifiedchinese = "Fonts\\ARKai_T.ttf",
	traditionalchinese = "Fonts\\blei00d.TTF",
}
local families = { asked = {} }   -- by its name; asked: by look, flags and size as they were asked for

function UI.NameFont(size, flags, files, look)
	flags = flags or ""
	-- (Asked for again: found with no name made.)
	local asked = families.asked
	local byLook = asked[look or "shy"]
	if not byLook then
		byLook = {}
		asked[look or "shy"] = byLook
	end
	local bySize = byLook[flags]
	if not bySize then
		bySize = {}
		byLook[flags] = bySize
	end
	if bySize[size] then return bySize[size] end
	local id = ("ShyNames_%s_%d_%s"):format(look or "shy", size, (flags:gsub("%A", "")))
	bySize[size] = families[id]
	if not families[id] then
		local members = {}
		for alphabet, file in pairs(files or NAME_FILES) do
			members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = flags }
		end
		for alphabet, file in pairs(ASIAN_FILES) do
			if not (files and files[alphabet]) then
				members[#members + 1] = { alphabet = alphabet, file = file, height = size, flags = flags }
			end
		end
		families[id] = CreateFontFamily(id, members)
		bySize[size] = families[id]
	end
	return families[id]
end

-- Small numbers on icons (a time, a count, a key): the number face (Shy.FONT_NUMBER, Latin only) for Latin, the
-- rounded face for Cyrillic and the rest, the game's own for Korean and Chinese, as UI.NameFont.
--   fs:SetFontObject(UI.NumberFont(10, "OUTLINE"))
do
	local NUMBER_FILES = { roman = Shy.FONT_NUMBER, russian = Shy.FONT_ROUNDED }
	function UI.NumberFont(size, flags)
		return UI.NameFont(size, flags, NUMBER_FILES, "number")
	end
end

-- Running text (chat lines): two weights of the text font, the heavier one under size 16, with the
-- Korean and Chinese fonts of Blizzard's chat (NumberFont_Shadow_Med).
--   fs:SetFontObject(UI.TextFont(12))
local function TextFiles(file)
	return {
		roman = file, russian = file,
		korean = "Fonts\\2002.TTF",
		simplifiedchinese = "Fonts\\ARHei.ttf",
		traditionalchinese = "Fonts\\arheiuhk_bd.TTF",
	}
end
local TEXT_FILES, TEXT_LARGE_FILES = TextFiles(Shy.FONT_TEXT), TextFiles(Shy.FONT_TEXT_LARGE)

function UI.TextFont(size, flags)
	return UI.NameFont(size, flags, size < 16 and TEXT_FILES or TEXT_LARGE_FILES, "text")
end

-- Headers that show localized game text (a chat tab's name, the zone, a tracker section): the theme's font for
-- Latin (Theme.FONTS), its Cyrillic file or the rounded font for Cyrillic, Blizzard's for Korean and Chinese.
-- `key`: a Theme.FONTS key instead of the font on screen (a sample).
--   UI.TitleFace(fs, 12)                -- the font set and kept in the theme's (Theme.Face): use this
--   UI.Follow(fs)                       -- a string given UI.TitleFont's object another way keeps up (Theme.Follow)
--   fs:SetFontObject(UI.TitleFont(12))  -- the font on screen now, not kept up: call UI.Follow(fs) after
UI.TITLE_SIZE = UI.HEAD.piece.text   -- header text size on a console piece
local madeTitle = {}   -- each title font object -> { size, flags } (UI.TitleFontMade)

-- How far to raise words of `size` centred on something so their capitals stand on its middle: their face's ink
-- (Theme.FONTS' `ink`; names and numbers are Nunito ExtraBold's, NAME_INK) and half their unit of drop shadow, which
-- weighs them down. UI.TitleLift for the theme's font, UI.NameLift for names and numbers.
local NAME_INK, SHADOW_LIFT = -0.021, 0.5   -- Nunito ExtraBold: (1.011 - 0.714 / 2) / 1.364 - 0.5
function UI.TitleLift(size)
	return size * Theme.FontInk(size) + SHADOW_LIFT
end
function UI.NameLift(size)
	return size * NAME_INK + SHADOW_LIFT
end

-- (Each asked once: the text effect asks again for every string it letters.)
Kin.titleFonts = {}   -- font key -> size -> flags -> object
function UI.TitleFont(size, flags, key)
	size = size or UI.TITLE_SIZE
	local fontKey = key or Theme.FontShown()
	local bySize = Kin.titleFonts[fontKey]
	if not bySize then
		bySize = {}
		Kin.titleFonts[fontKey] = bySize
	end
	local byFlags = bySize[size]
	if not byFlags then
		byFlags = {}
		bySize[size] = byFlags
	end
	local object = byFlags[flags or ""]
	if object then return object end
	local files, font = Theme.FontFiles(key, size)   -- a face that cramps small hands small words to its pair
	object = UI.NameFont(size, flags, files, font == Theme.FONT and "title" or "title-" .. font)
	madeTitle[object] = madeTitle[object] or { size = size, flags = flags }
	byFlags[flags or ""] = object
	return object
end

-- The size and flags a title font object was made at, or nil for any other object.
function UI.TitleFontMade(object)
	return object and madeTitle[object]
end

UI.TitleFace, UI.Follow, UI.Letter = Theme.Face, Theme.Follow, Theme.Letter   -- (UI.Letter: the text effect)
UI.Centre = Theme.Centre   -- a number or a letter on a ring's middle, by its ink

-- A header's words (a title, a tab's name): the title font, shadowed as UI.Text's, in the head's ink unless told.
-- Every header's words are made with this, at its UI.HEAD size, so they read the same wherever they stand.
--   UI.TitleText(parent, "Find", UI.HEAD.window.text)
-- A header's words in the theme's look: the core's ink, or a look kind's lettering (UI.LookKind's `title`).
do
	local titled = setmetatable({}, { __mode = "k" })   -- font string -> { size, color, kind dressed in }
	-- The look kind whose lettering titles wear (nil: the core's).
	local function Wanted()
		local look = Theme.Look()
		local kind = KINDS[look]
		return kind and kind.title and look or nil, kind
	end
	local function Letter(fs)
		local t = titled[fs]
		local want, kind = Wanted()
		if t.kind == want then return end
		if t.kind and KINDS[t.kind] then KINDS[t.kind].title(fs, false) end
		Theme.Face(fs, t.size)
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
		Theme.Ink(fs, t.color)
		t.kind = want
		if want then kind.title(fs, true) end
	end
	-- (Only words whose lettering changes, each as it comes into sight.)
	Shy:On("SHY_THEME", function()
		local want = Wanted()
		for fs, t in pairs(titled) do
			if t.kind ~= want and not Shy.WhenSeen(fs, fs, Letter) then Letter(fs) end
		end
	end)

	function UI.TitleText(parent, text, size, color)
		local fs = parent:CreateFontString(nil, "OVERLAY")
		titled[fs] = { size = size, color = color or C.head }
		Theme.Face(fs, size)
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
		Theme.Ink(fs, color or C.head)
		fs:SetText(text or "")
		fs:SetJustifyH("LEFT")
		Letter(fs)
		return fs
	end

	-- Words of the game's, or of a control of ours, standing as a header's title (UI.PieceHead's `words`): in the title
	-- font, the ink and the look's lettering as UI.TitleText's, until UI.TitleRelease. Whoever gives the game's words
	-- back (a kit) keeps their font and color first.
	function UI.TitleAdopt(fs, size, color)
		titled[fs] = { size = size, color = color or C.head }
		Theme.Face(fs, size)
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
		Theme.Ink(fs, color or C.head)
		Letter(fs)
		return fs
	end
	function UI.TitleRelease(fs)
		local t = titled[fs]
		if not t then return end
		titled[fs] = nil
		if t.kind and KINDS[t.kind] then KINDS[t.kind].title(fs, false) end
	end
end

-- Hover text for an addon's own content (Hover.lua documents `opts`). GameTooltip is only for what
-- the game describes (items, spells, units).
--   UI.Tip(owner, "Sort", "Puts the cheapest things first.")
--   local lines = UI.Lines(); lines:AddLine(name); lines:AddDoubleLine("Sold", "12"); UI.Tip(owner, lines)
--   UI.TipHide(owner[, now])       -- now: skip the short grace period
--   UI.Help(frame, title, text)    -- shows on enter, hides on leave; title and text may be functions
-- A player's PvP flag as the crest it wears, the game's own (its player frame's): free for all, else their faction's
-- while they are flagged. nil for anyone else, anyone not flagged, or what the game keeps secret. Wherever a unit's
-- name stands (a nameplate, a tooltip's plate) the crest stands before it, so a flag is seen at a glance.
--   UI.PvPCrest(unit) -> "Alliance" | "Horde" | "FFA" | nil
--   UI.Crest(texture, crest, tall) -> width, height   -- shows it on the texture, `tall` high; hides it for nil
-- The game's art is drawn for a player frame and has no smaller copies; before a name a crest is a few pixels, so
-- the family's (Media\Crest<kind>) holds every smaller size of it. Each is a square, the crest as tall as it in its
-- middle: `shape` is the crest's width, of its height, and only that middle share of the square is shown.
local CREST = { shape = { Alliance = 0.840, Horde = 0.840, FFA = 0.622 } }
function UI.PvPCrest(unit)
	local player = UnitIsPlayer(unit)
	if issecretvalue(player) or not player then return nil end
	local ffa = UnitIsPVPFreeForAll(unit)
	if issecretvalue(ffa) then return nil end
	if ffa then return "FFA" end
	local flagged = UnitIsPVP(unit)
	if issecretvalue(flagged) or not flagged then return nil end
	local faction = UnitFactionGroup(unit)
	if issecretvalue(faction) or not CREST.shape[faction] then return nil end
	return faction
end

function UI.Crest(texture, crest, tall)
	local shape = crest and CREST.shape[crest]
	texture:SetShown(shape ~= nil)
	if not shape then return 0, 0 end
	UI.Mipped(texture, Shy.MEDIA .. "Crest" .. crest)
	texture:SetTexCoord(0.5 - shape / 2, 0.5 + shape / 2, 0, 1)
	texture:SetSize(shape * tall, tall)
	return shape * tall, tall
end

-- A unit's rank, as its dragon frames it: "boss", "rareelite", "elite", "rare", or nil (none, or secret).
function UI.UnitRank(unit)
	local boss = UnitIsBossMob(unit)
	if not issecretvalue(boss) and boss then return "boss" end
	local kind = UnitClassification(unit)
	if issecretvalue(kind) then return nil end
	if kind == "worldboss" then return "boss" end
	if kind == "rareelite" or kind == "elite" or kind == "rare" then return kind end
	return nil
end

-- A unit's level on a tab, the same everywhere (the hover's plate, a nameplate). Its face a deep shade of the tab's
-- color (Theme.Deep at `deep`), lit toward its top by `lift`, the level white on it. A rank's mark on its top corner
-- (RankGlyphs: skull, star, shield, wings across): gold, a rare's silver.
UI.LEVEL_TAB = { deep = 95, lift = 1.4, gold = Theme.CLASSIFICATION.elite, silver = Theme.CLASSIFICATION.rare,
	glyphs = Shy.MEDIA .. "RankGlyphs", marks = { boss = 0, rare = 1, elite = 3, rareelite = 3 } }

-- Paints a tab's face (a texture) for a color: gold for none, or one the game keeps secret. Returns the face's color.
function UI.LevelTabFace(t, color)
	local tab = UI.LEVEL_TAB
	local c = color or tab.gold
	local r, g, b = c[1], c[2], c[3]
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then r, g, b = tab.gold[1], tab.gold[2], tab.gold[3] end
	r, g, b = Theme.Deep(r, g, b, tab.deep)
	local lift = tab.lift
	Shy.Gradient(t, "VERTICAL", r, g, b, 1, math.min(1, r * lift), math.min(1, g * lift), math.min(1, b * lift), 1)
	return r, g, b
end

-- A rank's mark on a texture of the tab's sheet (UI.LEVEL_TAB.glyphs): shown and tinted for a rank, hidden for none.
-- Returns its cell on the sheet.
function UI.LevelTabMark(t, rank)
	local tab = UI.LEVEL_TAB
	local mark = rank and tab.marks[rank] or nil
	t:SetShown(mark ~= nil)
	if mark then
		t:SetTexCoord(mark / 4, (mark + 1) / 4, 0, 1)
		UI.Tint(t, Theme.CLASSIFICATION[rank] or Theme.CLASSIFICATION.elite)   -- (a boss's in the elite's gold)
	end
	return mark
end

-- Cuts a tab's two outer corners (its left ones) at 45 degrees, `cut` along each side (UI.LookCut: the frame's own
-- corner reaching that far inside it), so the tab covers none of the frame's corner. Again: the cut changed; 0: none.
-- (Bevel<corner>: white past the cut's triangle.)
function UI.LevelTabCut(t, owner, cut)
	local cuts = t.shyCuts
	if not cuts then
		if cut <= 0 then return end
		cuts = {}
		t.shyCuts = cuts
		for _, corner in ipairs({ "TOPLEFT", "BOTTOMLEFT" }) do
			local m = owner:CreateMaskTexture()
			UI.Mipped(m, Shy.MEDIA .. (corner == "TOPLEFT" and "BevelTL" or "BevelBL"), "CLAMPTOWHITE", "CLAMPTOWHITE")
			m:SetPoint(corner, t, corner)
			cuts[#cuts + 1] = m
		end
	end
	if cuts.cut == cut then return end
	local was = (cuts.cut or 0) > 0
	cuts.cut = cut
	for _, m in ipairs(cuts) do
		if cut > 0 then m:SetSize(cut, cut) end
		if cut > 0 and not was then t:AddMaskTexture(m) elseif cut <= 0 and was then t:RemoveMaskTexture(m) end
	end
end

-- Whether a unit is really dead (`ghost`: or a ghost). A hunter feigning death is dead to the game's own question.
-- The game says so of one in your group. Any other player counts as dead only once their health reads zero.
-- A death that can't be told (their health secret) isn't believed. Never secret.
function UI.UnitDead(unit, ghost)
	local dead = UnitIsDead(unit)
	if issecretvalue(dead) then return false end
	if not dead then
		if not ghost then return false end
		local gone = UnitIsGhost(unit)
		return not issecretvalue(gone) and gone == true
	end
	local feign = UnitIsFeignDeath(unit)
	if issecretvalue(feign) or feign then return false end
	local player = UnitIsPlayer(unit)
	if issecretvalue(player) then return false end
	if not player then return true end
	local hp = UnitHealth(unit)
	return not issecretvalue(hp) and hp <= 0
end

-- The rank's dragon round a circle `size` across (UI.UnitRank's rank): the game's own target frame dragons (gold an
-- elite's, silver a rare's, winged a rare elite's and a boss's), curled round the circle's left, one file a rank that
-- holds every smaller size of it (Media\Dragon<kind>). -> { file, span } (a square `span` across on the circle's
-- middle), or nil.
-- (Each answer is worked out once and kept: the same list for the same rank and size, not to be written to.)
local DRAGON = { reach = 1.060,
	kinds = { boss = "Boss", rareelite = "RareElite", elite = "Elite", rare = "Rare" }, made = {} }
function UI.RankDragon(rank, size)
	local kind = rank and DRAGON.kinds[rank]
	if not kind then return nil end
	local made = DRAGON.made[kind]
	if not made then
		made = {}
		DRAGON.made[kind] = made
	end
	local art = made[size]
	if not art then
		art = { file = Shy.MEDIA .. "Dragon" .. kind, span = 2 * DRAGON.reach * size }
		made[size] = art
	end
	return art
end

function UI.Tip(owner, title, text, opts)
	if type(title) == "table" then return Shy.Hover.ShowLines(owner, title, text) end
	return Shy.Hover.Tip(owner, title, text, opts)
end

function UI.TipHide(owner, now)
	Shy.Hover.Hide(owner, now)
end

-- Where a hover over a piece of a window stands: past the window's edge, level with the piece, so it never covers
-- what the window shows. On the side asked for (opts.side, "RIGHT" by default) where the screen has room for it, else
-- on the other.
--   Shy.Hover.Show(piece, content, { at = UI.Beside(window, piece) })
-- opts.room: the width the hover wants (280); opts.reach: what stands out past the window's right edge (side tabs);
-- opts.tip: the frame shown, when its scale is its own (offsets are in its units); opts.up: for a piece in the
-- window's foot, the hover stands up from the piece's bottom edge (never hanging under the window).
function UI.Beside(window, piece, opts)
	opts = opts or {}
	local scale = window:GetEffectiveScale()
	local right = (window:GetRight() or 0) + (opts.reach or 0)
	local unit = scale / (opts.tip or UIParent):GetEffectiveScale()
	local toScreen = scale / UIParent:GetEffectiveScale()
	local room = opts.room or 280
	local onRight
	if opts.side == "LEFT" then
		onRight = (window:GetLeft() or 0) * toScreen < room
	else
		onRight = (UIParent:GetWidth() or 0) - right * toScreen >= room
	end
	local edge, y = opts.up and "BOTTOM" or "TOP", opts.up and -2 or 2
	if onRight then
		return { edge .. "LEFT", piece, edge .. "RIGHT", (right - (piece:GetRight() or 0)) * unit + 6, y }
	end
	return { edge .. "RIGHT", piece, edge .. "LEFT", -((piece:GetLeft() or 0) - (window:GetLeft() or 0)) * unit - 6, y }
end

-- The game's tooltip for a piece of a window with a picture (a row, a card, a slot): owned by the piece, standing
-- beside it, its top level with the piece's and growing down, the same place in every window. Beside, never over or
-- above: however tall it grows, the screen only slides it along the piece's side, and what you point at stays in
-- sight. With no room past the piece's right on the screen (GAME_TIP_ROOM), it stands at its left.
--   UI.GameTipAt(row, row.icon):SetItemByID(id)
-- icon: the picture. Inside the piece (a row's), the tooltip stands clear of the whole piece; elsewhere (a bag slot
-- for a row of a list beside the bags), beside the picture alone.
local GAME_TIP_ROOM, GAME_TIP_GAP = 300, 4
-- Whether a picture is part of a piece: the piece's own, or of something it holds.
local function Within(inner, outer)
	local at = inner
	while at do
		if at == outer then return true end
		at = at:GetParent()
	end
	return false
end
function UI.GameTipAt(piece, icon)
	local beside = (icon and not Within(icon, piece)) and icon or piece
	GameTooltip:SetOwner(piece, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	local right, scale = beside:GetRight(), beside:GetEffectiveScale()
	if right and scale and (UIParent:GetWidth() or 0) - right * scale / UIParent:GetEffectiveScale() < GAME_TIP_ROOM then
		GameTooltip:SetPoint("TOPRIGHT", beside, "TOPLEFT", -GAME_TIP_GAP, 0)
	else
		GameTooltip:SetPoint("TOPLEFT", beside, "TOPRIGHT", GAME_TIP_GAP, 0)
	end
	return GameTooltip
end

function UI.Lines()
	return Shy.Hover.Lines()
end

function UI.Help(frame, title, text, opts)
	Shy.Hover.Attach(frame, title, text, opts)
end

local function AttachHelp(frame, label, opts)
	if not (opts and opts.desc) then return end
	frame:HookScript("OnEnter", function(self) UI.Tip(self, label, opts.desc) end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end

local function IsEnabled(opts) return not (opts and opts.enabled) or opts.enabled() end

local function SetDimmed(frame, dimmed)
	frame:SetAlpha(dimmed and 0.4 or 1)
	frame.dimmed = dimmed
end

function UI.Header(parent, text, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width or 260, 22)
	local fs = UI.Text(f, text, UI.TYPE.lead, true, C.head)
	fs:SetPoint("TOPLEFT")
	local accent = UI.HeadLine(f)
	accent:SetWidth(36)
	accent:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", accent, "RIGHT", 0, 0)
	rule:SetPoint("RIGHT", f, "RIGHT")
	return f
end

-- A page's heading, the same over every page of a window: what the page asks or is, in the theme's font over
-- a stub of the accent and a rule, and one quiet sentence under it.
--   local lead = UI.Lead(parent, width)   lead:Set(ask, sentence)   -- UI.LEAD_H: its height, down to the page
UI.LEAD_H = 44

function UI.Lead(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, UI.LEAD_H)
	f.ask = UI.Text(f, "", UI.TYPE.card, true, C.head)
	f.ask:SetPoint("TOPLEFT")
	local accent = B.CreateLine(f, 36, 2, 12, true)
	accent:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -3)
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", accent, "RIGHT", 0, 0)
	rule:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	rule:SetPoint("TOP", accent, "TOP", 0, 0)
	f.words = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	f.words:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -12)
	f.words:SetWidth(width)
	f.words:SetWordWrap(false)
	function f:Set(ask, words)
		self.ask:SetText(ask or "")
		self.words:SetText(words or "")
	end
	return f
end

-- UI.InTurns: something tall in a room of the /shy window, made a piece at a time from the top. What is in sight
-- as it is made (it shows, and the piece starts within the room's height) is made then; the rest in the window's
-- spare frames (Shy.HubWarm), a few ms a frame, and what is in sight as it first shows, if the turns haven't made it.
-- Each piece stands under the last. The frame is as tall as those made and the guesses for the rest.
--   UI.InTurns(f, pieces, at, grew) -> turns
--     pieces[i] = { h = its height, guessed; make = function(y, later) -> its height }   y: down from f's top;
--                 later: made after f was (it paints itself then, if f has been read: f.readAt)
--     at: { page = the room's page, gap = from what stands above }: f stands that far under what the room's sections
--         before it took (page.shyDown, which it tells the next). nil: every piece now
--     grew(): told after a later turn changed f's height
--   page.shyTurns: every section's turns on the page (to make the room whole now, before a glide to its foot)
--   turns.done: every piece made; turns.y: how far down they reach; turns.sight: the room it had in sight as it was
--   made.   turns:Rest(): the rest made now
function UI.InTurns(f, pieces, at, grew)
	local t = { at = 1, y = 0, done = false }
	local sight
	if at then
		local page = at.page
		local down = (page.shyDown or (page.lead and UI.LEAD_H or 0)) + (at.gap or 0)
		sight = page:GetHeight() - down
		t.down, t.sight = down, sight
		page.shyTurns = page.shyTurns or {}
		table.insert(page.shyTurns, t)
	end
	local function Fit()
		local tall = t.y
		for i = t.at, #pieces do tall = tall + pieces[i].h end
		if math.abs(f:GetHeight() - tall) < 0.5 then return false end
		f:SetHeight(tall)
		return true
	end
	-- Made on from where it stopped: all of it, or what is in sight, and at least one until `stop` passes.
	local function Step(stop, all, later)
		local made = 0
		while t.at <= #pieces do
			local seen = sight and t.y < sight and f:IsVisible()
			if not (all or seen or (stop and (made == 0 or debugprofilestop() < stop))) then break end
			local piece = pieces[t.at]
			t.at, made = t.at + 1, made + 1
			t.y = t.y + (piece.make(t.y, later) or piece.h)
		end
		t.done = t.at > #pieces
		return made > 0 and Fit()
	end
	function t:Rest()
		if not self.done and Step(nil, true, true) and grew then grew() end
	end
	if not at then
		Step(nil, true)
		return t
	end
	Step()
	Fit()
	at.page.shyDown = t.down + f:GetHeight()
	if t.done then return t end
	local function Warm(deadline)
		if not t.done and Step(deadline, false, true) and grew then grew() end
		return t.done
	end
	local function Seen()
		if t.done then return end
		if Step(nil, false, true) and grew then grew() end
		if not t.done then Shy.HubWarm(Warm, true) end
	end
	if f:IsVisible() then
		Shy.HubWarm(Warm, true)
	else
		Shy.WhenSeen(f, t, Seen)
		Shy.HubWarm(Warm)
	end
	return t
end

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
local KEY = { HALO = 6, HALO_SLICE = 12, BRACKET = 4, FACE_IN = 1.5,
	DARK = { 0, 0, 0 }, WHITE = { 1, 1, 1 }, SHEEN = 0.35, GLYPH_LC = 45,
	HOVER = { color = { 1, 1, 1 }, lift = 0.06, light = 0.4, halo = 0.6 },
	TONE = { rest = 0.24, hot = 0.42, held = 0.14, edge = 0.7 },
	RIVET = { row = 6, sew = 4.5, wide = 40, tall = 20 }, FOOT = 7,
	-- round: the theme's changes so far; painted: frame -> the round it was last painted whole in.
	-- AHEAD: buttons made out of sight, dressed at rest. WAIT seconds after logging in (past what others begin at
	-- five: a frame never pays for both); SHARE ms a frame.
	round = 0, painted = setmetatable({}, { __mode = "k" }),
	AHEAD = { WAIT = 6, SHARE = 1, list = {}, first = 1, last = 0, due = setmetatable({}, { __mode = "k" }) } }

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
	f.light.shyTintBeforeFade = function()
		local r, g, b = Color(Theme.light)
		f.light:SetVertexColor(r, g, b, 1)
	end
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
			t, made = h.shyArtNew(key, spec[1]), true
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
		local function Part(key, kind, part, wrapH, wrapV)
			local t = h[key]
			if not t then
				t = new(key, kind)
				h[key] = t
			end
			UI.Mipped(t, UI.KeyArtFile(art, part), wrapH, wrapV)
			return t
		end
		-- (A game button's plate is what the rest stands on: its face in the art is a piece of its own.)
		if h.shyPlateOf then Part("artFace", "face", "Face") end
		Part("artForm", "form", "Form")
		-- (a state's pieces made already: in this art now)
		for key in pairs(ART.LATER) do
			if h[key] and (key ~= "artOver" or art.over) then ART.Later(h, key) end
		end
		if art.key then Part("artKey", "key", "Key"):SetBlendMode(art.key.add and "ADD" or "BLEND") end
		local run = art.run
		for _, side in ipairs(ART.SIDES) do
			local key = "artRun" .. side
			local worn = run ~= nil and run.sides:find(side, 1, true) ~= nil
			if worn then
				local flat = side == "T" or side == "B"
				Part(key, "run", "Run" .. side, flat and "REPEAT" or "CLAMP", flat and "CLAMP" or "REPEAT")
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
		for _, side in ipairs(ART.SIDES) do
			local t = h["artRun" .. side]
			if t then
				if run and t.shyWorn and sized then
					Run(t, side, to, k, ((side == "T" or side == "B") and w or tall) / k - 2 * ART.MARGIN, run)
				else
					t.shyRoom = false
				end
			end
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
	s.blend = s.blend or { hov = 0, press = 0 }
	local cur = s.blend[key]
	if now or abs(cur - to) < 0.004 then
		local anims = blendAnims[s]
		if anims then anims[key] = nil end
		s.blend[key] = to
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
		s.blend[key] = f.from + (f.to - f.from) * e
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
function KEY.ArtNew(f)
	return function(_, kind)
		local at = KEY.ART_LAYER[kind]
		local t = f:CreateTexture(nil, at[1], nil, at[2])
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		return t
	end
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
	UI.KeyArtWear(f, art, art and KEY.ArtNew(f))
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
		if s._btn then KeyLook(s._btn, nil, easing) end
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
	-- (one job a piece, the same its own paint waits on: shown, it paints once)
	KEY.round = KEY.round + 1
	for f, repaint in pairs(keyed) do
		if not Shy.WhenSeen(f, f, KEY.Repaint) then repaint(f) end
	end
end)

-- A piece sized to its words measures them again when the font on screen changes (a wider face would run past
-- it), a font hovered in a list as much as one picked.
--   UI.KeyWords(frame, measure, key)   -- measure(frame) when the font changes; one per key ("words" when none)
do
	local worded = setmetatable({}, { __mode = "k" })   -- frame -> { key -> function(frame) that measures it again }
	function UI.KeyWords(f, measure, key)
		worded[f] = worded[f] or {}
		worded[f][key or "words"] = measure
	end
	Shy:On("SHY_FONT", function()
		for f, list in pairs(worded) do
			for _, measure in pairs(list) do measure(f) end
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
		local lift = art.glow or 0.5
		Theme.Tint(self.grey, function() return UI.LookRingTint(art) end, 1)
		Theme.Tint(self.key, art.keyTint or Theme.Accent, 1)
		Theme.Tint(self.light, function()
			local r, g, b = Theme.Accent()
			return r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift
		end, 1)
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
		for ring in pairs(rings) do
			if not Shy.WhenSeen(ring.dial, ring, Redress) then ring:Dress() end
		end
	end)
end

-- A state lit round a piece from behind it, as the game lights its own unit frames: your frame gold while you rest,
-- red while you attack (the palette's rest and fight). Its strength pulses as the game's does, from STATUS.low to
-- whole and back, STATUS.span seconds each way, evenly. The pulse is an animation on the region: no Lua while it
-- runs, nothing while it is out.
--   UI.StatusPulse(t, color, strength)          t lit in color ({ r, g, b }) at strength (STATUS.strength) and
--                                               pulsing; nil puts it out
--   UI.StatusHalo(f, color)                     round housing f, past its frame and never over it: the halo
--                                               (Media\Halo) laid its reach past the frame's outer edge
--                                               (UI.LookOut), under the housing's face, laid again with it
--   UI.StatusCircle(f, at, size, color)         on f too, round a circle `size` across on `at`'s middle (a round
--                                               portrait): Media\RingHalo, STATUS.halo of the circle past it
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

	function UI.StatusHalo(f, color)
		if not (color or f.shyStatusHalo) then return end
		local t = StatusRegion(f, "shyStatusHalo")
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
		UI.StatusPulse(t, color)
	end

	function UI.StatusCircle(f, at, size, color)
		if not (color or f.shyStatusCircle) then return end
		local t = StatusRegion(f, "shyStatusCircle")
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
		UI.StatusPulse(t, color)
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
KEY.faceSets = setmetatable({}, { __mode = "k" })   -- make -> fill -> primary -> its faces
function KEY.FaceSet(make, c, primary)
	local byFill = KEY.faceSets[make]
	if not byFill then
		byFill = setmetatable({}, { __mode = "k" })
		KEY.faceSets[make] = byFill
	end
	local byPart = byFill[c or KEY]
	if not byPart then
		-- (Weak by value: a set holds its make and fill, and the game's Lua keeps a weak key its own value holds.
		-- Every button wearing a set holds it on its state.)
		byPart = setmetatable({}, { __mode = "v" })
		byFill[c or KEY] = byPart
	end
	local f = byPart[primary and true or false]
	if not f then
		f = { make = make, c = c, primary = primary, up = KeyFace(make, c, primary, false), down = KeyFace(make, c, primary, true) }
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
	if lc < 0 then
		local short = max(0, min(1, (S.firm + lc) / S.short))
		local sr, sg, sb = Theme.FromHSL(h, s * S.keep, min(l, S.deep))
		w.shade = { sr, sg, sb, S.least + (S.most - S.least) * short, light = true }
	else
		local pr, pg, pb = Theme.FromHSL(h, s * S.keep, l + (1 - l) * S.pale)
		w.shade = { pr, pg, pb, S.lift, light = false }
	end
	-- (Inked through the theme, so it holds; the shadow through the text effect, so the setting is kept.)
	Theme.Ink(fs, function() return ir, ig, ib, 1 end)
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

-- An aura's time left in one unit with no space before it ("40m", "8s"), so it never wraps. Each unit is kept to
-- half again its range, as the game keeps it: 90 seconds is "90s", 90 minutes "90m". A formatter for a duration's
-- text (a binding's SetFormatter, an aura button's textFormatter), so a secret time is shown too. Made once.
do
	local tight
	function UI.AuraTime()
		if not tight then
			tight = C_StringUtil.CreateNumericRuleFormatter()
			local up, down = Enum.NumericRuleFormatRounding.Up, Enum.NumericRuleFormatRounding.Down
			tight:SetBreakpoints({
				{ threshold = 0, format = "%ds", components = { { step = 1, rounding = up } } },
				{ threshold = 1 + 1.5 * SECONDS_PER_MIN, format = "%dm", components = { { div = SECONDS_PER_MIN, step = 1, rounding = down } } },
				{ threshold = 1 + 1.5 * SECONDS_PER_HOUR, format = "%dh", components = { { div = SECONDS_PER_HOUR, step = 1, rounding = down } } },
				{ threshold = 1 + 1.5 * SECONDS_PER_DAY, format = "%dd", components = { { div = SECONDS_PER_DAY, step = 1, rounding = down } } },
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
		local cut = t.shyCut
		if t.shyAtlas or t.shyFile ~= file or not cut or cut[1] ~= a or cut[2] ~= b or cut[3] ~= c or cut[4] ~= d
			or cut[5] ~= e or cut[6] ~= f or cut[7] ~= g or cut[8] ~= h then
			cut = cut or {}
			cut[1], cut[2], cut[3], cut[4], cut[5], cut[6], cut[7], cut[8] = a, b, c, d, e, f, g, h
			t.shyAtlas, t.shyFile, t.shyCut, t.shyTurn = nil, file, cut, nil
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
	local a = Lift(make)
	for _, glyph in ipairs(glyphs or {}) do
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
	local hb = s and s.blend and s.blend.hov or ((plate and over and not down and not (s and s.on)) and 1 or 0)
	local pb = s and s.blend and s.blend.press or ((plate and down and not make.own) and 1 or 0)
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

-- The colors a button's ink is worked out from, kept on the button by what each was made from: painted again in a
-- state it had, it hands the theme the same color as before (a new one each time is new work for the theme).
function KEY.SeenOf(s, b, face, wash)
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
	local by = s.floorBy
	if not by then
		by = setmetatable({}, { __mode = "k" })
		s.floorBy = by
	end
	local at = by[seen]
	if not at then
		at = {}
		by[seen] = at
	end
	local of = at[ink]
	if not of then
		of = {}
		at[ink] = of
	end
	local key = polar == "light" and lc or -lc
	local fn = of[key]
	if not fn then
		fn = UI.KeyFloor(ink, seen, lc, polar)
		of[key] = fn
	end
	return fn
end

-- A plated button's whole state, painted. Lit: under the mouse (its own hover, or a hot edge someone's hover
-- gave it) or on. The ink: the fill's on the primary, the tone's in a tone, the head's lit; at rest the
-- words keep the text ink (or anyone's own) and a glyph the dim one.
function KeyLook(b, now, easing)
	-- (Never dressed and out of sight: dressed as it first shows, in the state it has then. A button made on a
	-- page not shown yet pays for its make only when it is seen.)
	if not b.shyKeyMake and not KEY.ahead and Shy.WhenSeen(b, b, KEY.Repaint) then
		KEY.Due(b)
		return
	end
	if now then KEY.painted[b] = KEY.round end
	local s = b.shyButton
	local make = KeyDress(b)
	local live = b:IsEnabled() and not b.dimmed
	local over = live and (s.over or s.rim == C.hot)
	-- (s.held: held down by its open menu, MENU.Hold.)
	local lit, down = over or s.on, live and (s.down or s.held)
	local primary, tone = s.fill == C.fill, s.tone
	-- Bare: the plate only while lit or held.
	local plate = not s.bare or lit or down or false
	s.blend = s.blend or { hov = 0, press = 0 }
	-- (A button in a meaning color lifts and sinks as any other: its face stays in its color.)
	local hovTarget = (plate and not make.own and over and not down and not s.on) and 1 or 0
	local pressTarget = (plate and down and not make.own) and 1 or 0
	EaseBlend(s, "hov", hovTarget, now)
	EaseBlend(s, "press", pressTarget, now)
	local hb, pb = s.blend.hov, s.blend.press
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
	if lightTo > 0.004 and b.light.shyTintBeforeFade then b.light.shyTintBeforeFade() end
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
	if s.words and Ours(s.words, s.ink) then
		s.ink = plate and KEY.FloorOf(s, ink or C.text, seen, Theme.LC_LABEL, polar) or (ink or C.text)
		Theme.Ink(s.words, s.ink)
	end
	-- Its words in the theme's text effect, at least a shadow where the look lifts what stands on its buttons
	-- (again only when the look changed).
	if s.words and s.lettered ~= b.shyKeyLook then
		s.lettered = b.shyKeyLook
		Theme.Letter(s.words, { least = UI.KeyLift(make) > 0 and "shadow" or false })
	end
	-- (A bare piece at rest shows no face: its glyphs stand on what is behind them, in the ink their owner gave.)
	for _, glyph in ipairs(s.glyphs) do
		local mark = ink or s.rest or C.dim
		Theme.Tint(glyph, plate and KEY.FloorOf(s, mark, seen, KEY.GLYPH_LC, polar) or mark)
	end
	UI.KeyLifted(make, s.glyphs, plate or not s.bare)
	Sink(s, down)
	if b.OnLook then b:OnLook(s) end
end

-- A piece that waited out of sight: painted as it shows, unless it was painted ahead since the theme last changed.
function KEY.Repaint(f)
	if KEY.painted[f] == KEY.round then return end
	local repaint = keyed[f]
	if repaint then repaint(f) else KeyLook(f, true) end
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
		local ok, err = pcall(KeyLook, b, true)
		KEY.ahead = false
		if not ok then geterrorhandler()(err) end
	end
	local frame = CreateFrame("Frame")
	A.driver = Shy.Driver(frame, "ui: buttons dressed ahead", function()
		if not A.begun or InCombatLockdown() then return false end
		local list, from = A.list, debugprofilestop()
		while A.first <= A.last do
			local b = list[A.first]
			list[A.first] = nil
			A.first = A.first + 1
			if A.due[b] then
				A.due[b] = nil
				if not b.shyKeyMake then Dress(b) end
				if debugprofilestop() - from >= A.SHARE then break end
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

-- UI.KeyPress: the family's button make and its states on a button of your own making: the plated twin of
-- UI.Press, with its interface (b.shyPress, b:SetOn, b:OnLook(state), sink).
--   UI.KeyPress(button, opts)   -- opts: fill (C.bgHot; C.fill is the primary), tone (a meaning color),
--                               --       words = the font string it inks, glyphs = { texture, ... } it tints,
--                               --       sink = { region, ... } held down a unit by a press
--   b:SetOn(on)                 -- lit while on: a choice, made or not (a look may draw an unmade one dark)
--   b:SetOpen(open)             -- lit while its menu is open: no choice is made of it, so shut it is plain again
--   b:SetMouse(over, down)      -- hovered and held through a frame over it that takes the mouse
--   b:SetPrimary(on)   b:SetTone(color or nil)   -- the whole button in a meaning color (a merchant's gold)
--   b:SetMark(color or nil)     -- its words and glyphs alone in a meaning color (bags changed since sorted)
--   b:SetBare(on)               -- the plate only while lit or held (a glyph in a strip)
--   b:SetRest(color)            -- its glyphs' ink at rest (C.dim)
function UI.KeyPress(b, opts)
	opts = opts or {}
	UI.Keyed(b)
	local s = { fill = opts.fill or C.bgHot, rim = C.border, tone = opts.tone, words = opts.words,
		glyphs = opts.glyphs or {}, sink = opts.sink or {}, step = 0, on = false, blend = { hov = 0, press = 0 }, _btn = b }
	s.wash = KeySliced(b, UI.KEY_FACE, "ARTWORK", 1)
	Theme.Tint(s.wash, Theme.AccentSolid)
	s.wash:SetAlpha(0)
	b.shyButton, b.shyPress, b.shyFill, b.shyWash = s, s, s.fill, s.wash
	b:HookScript("OnEnter", function(self) s.over = true; KeyLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; KeyLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; KeyLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; KeyLook(self) end)
	-- Hidden while hovered or held: no OnLeave or OnMouseUp follows, so clear both.
	b:HookScript("OnHide", function(self)
		s.over, s.down = false, false
		EaseBlend(s, "hov", 0, true)
		EaseBlend(s, "press", 0, true)
		KeyLook(self, true)
	end)
	b:HookScript("OnEnable", function(self) KeyLook(self, true) end)
	b:HookScript("OnDisable", function(self) KeyLook(self, true) end)
	-- (Shown where the scale is another than where it was made: its look's art is laid for it.)
	b:HookScript("OnShow", KEY.ArtFit)
	-- (The first call makes it a choice, off as well as on: a look may draw an unchosen one apart from a plain
	-- button. Asked again for what it has, it isn't painted again.)
	function b:SetOn(on)
		on = on == true
		if s.toggle and s.on == on then return end
		s.on, s.toggle = on, true
		KeyLook(self)
	end
	function b:SetOpen(open)
		open = open == true
		if s.on == open then return end
		s.on = open
		KeyLook(self)
	end
	-- Under the mouse, and held, through a frame standing over it (a game's button that takes its clicks).
	function b:SetMouse(over, down)
		s.over, s.down = over == true, down == true
		KeyLook(self)
	end
	-- (Each of these sets only what changes: a button asked again for what it has, as a piece refreshing itself
	-- asks, isn't painted again; painted again it flashes.)
	function b:SetPrimary(on)
		local fill = on and C.fill or C.bgHot
		if s.fill == fill then return end
		UI.SetFill(self, fill)
	end
	function b:SetTone(c)
		s.tone = c
		KeyLook(self)
	end
	function b:SetMark(c)
		s.mark = c
		KeyLook(self)
	end
	function b:SetBare(on)
		s.bare = on == true
		KeyLook(self, true)
	end
	function b:SetRest(c)
		s.rest = c
		KeyLook(self, true)
	end
	keyed[b] = function(self) KeyLook(self, true) end
	KeyLook(b, true)
	return b
end

-- The make on a button of your own with words in the middle (a secure one: Finish, Reload): b.text made
-- here unless the button has its own.
function UI.ButtonFace(b, text, fill)
	if not b.text then
		b.text = UI.Text(b, text, UI.TYPE.label, true)
		b.text:SetPoint("CENTER")
	end
	return UI.KeyPress(b, { fill = fill, words = b.text, sink = { b.text } })
end

function UI.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 120, 24)
	-- Out of use: the reason, where one was given. (Its own scripts first: the make hooks them.)
	b:SetScript("OnEnter", function(self)
		if not self:IsEnabled() and self.why then UI.Tip(self, self.text:GetText(), self.why, { side = "RIGHT" }) end
	end)
	b:SetScript("OnLeave", function(self)
		if self.why then UI.TipHide(self) end
	end)
	b:SetScript("OnClick", function(self)
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		onClick(self)
	end)
	UI.ButtonFace(b, text)
	-- In use or not, and when not, why: a hover on the dimmed button says so.
	function b:SetUsable(on, why)
		on = on and true or false
		self.why = (not on and why) or nil
		if self:IsEnabled() ~= on then self:SetEnabled(on) end
		local alpha = on and 1 or 0.4
		if self:GetAlpha() ~= alpha then self:SetAlpha(alpha) end
		if not self.shyMotion then
			self.shyMotion = true
			self:SetMotionScriptsWhileDisabled(true)
		end
	end
	-- The words fit the button: cut with an ellipsis past its edges, never spilling.
	function b:SetLabel(text)
		text = text or ""
		local wide = self:GetWidth() - 12
		if self.shyLabel == text and self.shyLabelWide == wide and self.text:GetText() == text then return end
		self.shyLabel, self.shyLabelWide = text, wide
		self.text:SetText(text)
		self.text:SetWidth(wide)
		self.text:SetWordWrap(false)
		self.text:SetJustifyH("CENTER")
	end
	-- (Sized after its words were set: they take the room it has now. Kept at the old room, words that fit were cut.)
	b:HookScript("OnSizeChanged", function(self)
		if self.shyLabel then self:SetLabel(self.shyLabel) end
	end)
	-- Its width is its place in a row: in a wider font its words are cut to it, never spilling past.
	UI.KeyWords(b, function(self)
		local room = self:GetWidth() - 12
		local wide = self.text:GetStringWidth()
		if issecretvalue(wide) or issecretvalue(room) or not wide or wide <= room then return end
		self:SetLabel(self.text:GetText())
	end)
	return b
end

-- A click that must be meant: the first shows "Sure?" for a few seconds, the second does it.
function UI.Twice(button, fn)
	local asking = 0
	-- Back to the button's own words, and its own width where "Sure?" needed more.
	local function Settle(self)
		if self.sure then self.text:SetText(self.sure) end
		if self.wasWide then
			self:SetWidth(self.wasWide)
			self.wasWide = nil
		end
	end
	button:SetScript("OnClick", function(self)
		if self.dimmed or not self:IsEnabled() then return end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if GetTime() < asking then
			asking = 0
			Settle(self)
			fn(self)
			return
		end
		self.sure = self.text:GetText()
		asking = GetTime() + 4
		self.text:SetText("Sure?")
		-- A narrow button (an "x") grows to hold the word while it asks (and again in another font).
		local function Hold(b)
			if GetTime() >= asking then return end
			local need = b.text:GetStringWidth() + 12
			if need > b:GetWidth() then
				b.wasWide = b.wasWide or b:GetWidth()
				b:SetWidth(need)
			end
		end
		Hold(self)
		UI.KeyWords(self, Hold, "sure")
		C_Timer.After(4, function()
			if GetTime() >= asking then Settle(self) end
		end)
	end)
end

-- Checkbox

-- A keyed box (UI.Keyed), as a button is made. Empty, a sunk well in a steel edge; checked, the accent's deep
-- shade in the hot edge, lit along its top, the check drawn in light. Under the mouse the edge goes hot and
-- the accent washes over the box. opts.box: the box's size (18); opts.size: the label's text size (the
-- default). A smaller box takes a smaller check and gap, for a checkbox on a plate in a corner.
-- (Its edge is the box's own, UI.KEY_WELL: all four sides read, where the buttons' edge has a dark foot.)
function UI.Checkbox(parent, label, get, set, opts)
	local size = opts and opts.box or 18
	local gap = size < 18 and 6 or 8
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(size + 2)
	local box = CreateFrame("Frame", nil, b)
	box:SetSize(size, size)
	box:SetPoint("LEFT")
	UI.Keyed(box, UI.KEY_WELL)
	local wash = KeySliced(box, UI.KEY_FACE, "ARTWORK", 1)
	Theme.Tint(wash, Theme.AccentSolid)
	wash:SetAlpha(0)
	wash.shyTintBeforeFade = function() WashVertex(wash) end
	local check = box:CreateTexture(nil, "OVERLAY")
	UI.Mipped(check, Shy.MEDIA .. "GlyphCheck")
	check:SetSize(size - 4, size - 4)
	check:SetPoint("CENTER")
	Theme.Tint(check, C.onFill)
	b.check = check
	b.text = UI.Text(b, label, opts and opts.size)
	b.text:SetPoint("LEFT", box, "RIGHT", gap, 0)
	b:SetWidth(size + gap + b.text:GetStringWidth())
	UI.KeyWords(b, function(self) self:SetWidth(size + gap + self.text:GetStringWidth()) end)

	-- on: as get() last answered (made empty: it is asked from the first Refresh on).
	local over, on = false, false
	local function Look(now)
		-- (out of sight: painted as it shows, in the state it has then)
		if now and Shy.WhenSeen(b, b, KEY.Repaint) then return end
		local hot = over and not b.dimmed
		Theme.Tint(box.fill, on and ToneFill(C.fill) or Held(C.bg), 1)
		Theme.Tint(box.edge, (on or hot) and C.hot or ToneBorder(Theme.skin.metal))
		box.gloss:SetAlpha(on and 0.18 or 0.08)
		box.gloss:SetShown(UI.LookGloss())
		-- The light along a checked box's top is shown or hidden, as the check is (below).
		box.light:SetAlpha(0.9)
		box.light:SetShown(on)
		-- A tint sets a texture's alpha with its color: the wash is tinted at the alpha it has, and only the
		-- fade moves it.
		if hot then
			local a = wash:GetAlpha()
			WashVertex(wash)
			wash:SetAlpha(a)
		end
		Fade(wash, hot and (on and 0.1 or 0.16) or 0, now)
		-- The check is shown or hidden, always at full strength: the game drew one brought up from clear only
		-- once the box was drawn again (the mouse over it, or any box of its list ticked). (Ticking is a
		-- Refresh: nothing to ease.)
		Theme.Tint(check, C.onFill, 1)
		check:SetShown(on)
	end
	-- What it is set to shows at once: a page coming up is no change to ease in. Only the mouse eases.
	function b:Refresh()
		on = get() == true
		SetDimmed(self, not IsEnabled(opts))
		Look(true)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		set(not get())
		Sound(get() and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
		self:Refresh()
	end)
	b:SetScript("OnEnter", function()
		over = true
		Look()
	end)
	b:SetScript("OnLeave", function()
		over = false
		Look()
	end)
	AttachHelp(b, label, opts)
	keyed[b] = function() Look(true) end
	Look(true)
	return b
end

-- Slider: a rounded groove the whole width, the amount in the bars' fill in the accent running to the
-- knob's middle, and a round steel knob with the accent's dot in it, which lights and glows under the
-- mouse and glows brighter while held. The label at the left, the value at the right. The wheel steps it.
-- opts.color: a color (or a function giving one) for the fill, the dot and the glow instead of the accent,
-- read again on every Refresh (a color being made, shown as it is dragged).
-- opts.settle(value): called as the knob is let go and after a wheel step. A slider that sizes or lays out a
-- piece of the screen takes its value there, and only remembers it in `set` (with `get` giving that back while
-- the knob is held): a piece laid out again at every step jumps about under the knob, and takes the slider
-- with it where the slider stands by the piece. A slider that only paints (a color, an opacity) stays live.
-- opts.bare: for a row that has the label itself. No label, one line tall: the value at the left in a column
-- opts.says wide (its widest value's: UI.SliderSays, with opts.widest its `also`), the groove the rest of the width.
-- f:SetSays(wide) gives the column another width and keeps the groove's. opts.wheel = false: the wheel is the list's it stands in.

local SLIDER = {
	trackH = 8,
	fillH = 6,
	knob = 18,  -- the groove, the fill in it, the knob's diameter
	knobArt = 26,
	dot = 8,
	halo = 44,
	fillMask = 512,  -- the pictures' sizes (the knob's holds its shadow)
	says = 52,
	gap = 10,   -- a bare one's value: its column at the least, and from the value to the groove
	text = UI.TYPE.label,
	walk = 8,   -- with this many steps at most, every value is read for its width; with more, those at its ends
}

-- The column a bare slider's value needs: its widest value and the gap to the groove, a short number's at the
-- least. A value is measured by its shape, digits as noughts, once for a font: all the family's sliders are a
-- dozen strings laid out. A slider of a few steps (words, perhaps) is read at every one. A longer one is read at
-- its ends and the step beside each, and at `also` where its widest value stands somewhere else (a word for
-- nought in the middle). The settings' audit holds a list to that.
-- It goes by the font on screen: ask again when that changes (SHY_FONT).
--   UI.SliderSays(minV, maxV, step, format, also) -> width
do
	local ruler
	local shapes = {}   -- a value's shape -> its width in the font on screen
	local function Wide(format, v)
		local shape = tostring(format and format(v) or v):gsub("%d", "0")
		local wide = shapes[shape]
		if not wide then
			if not ruler then
				ruler = UI.Text(CreateFrame("Frame"), "", SLIDER.text, true)
				ruler:GetParent():Hide()
			end
			ruler:SetText(shape)
			wide = ruler:GetUnboundedStringWidth() or 0
			shapes[shape] = wide
		end
		return wide
	end
	function UI.SliderSays(minV, maxV, step, format, also)
		local steps = floor((maxV - minV) / step + 0.5)
		local most = 0
		if steps <= SLIDER.walk then
			for i = 0, steps do most = max(most, Wide(format, i * step + minV)) end
		else
			most = max(Wide(format, minV), Wide(format, step + minV), Wide(format, (steps - 1) * step + minV), Wide(format, steps * step + minV))
			if also then most = max(most, Wide(format, also)) end
		end
		return max(SLIDER.says, math.ceil(most) + SLIDER.gap)
	end
	Shy:On("SHY_FONT", function() wipe(shapes) end)
end

function UI.Slider(parent, label, minV, maxV, step, get, set, opts)
	opts = opts or {}
	local width = opts.width or 260
	local fmt = opts.format or function(v) return tostring(v) end

	local f = CreateFrame("Frame", nil, parent)
	local bare = opts.bare
	local says = bare and (opts.says or UI.SliderSays(minV, maxV, step, opts.format, opts.widest)) or 0
	f:SetSize(width, bare and SLIDER.knob or 38)
	f.label = UI.Text(f, label)
	f.label:SetPoint("TOPLEFT")
	f.label:SetShown(not bare)
	f.value = UI.Text(f, "", SLIDER.text, true, C.head)
	if bare then
		f.value:SetPoint("RIGHT", f, "LEFT", says - SLIDER.gap, 0)
		f.value:SetJustifyH("RIGHT")
		width = width - says
		-- (The groove keeps its width and its place at the right: the frame grows or shrinks at its left.)
		function f:SetSays(wide)
			if wide == says then return end
			says = wide
			self:SetWidth(width + says)
			self.value:SetPoint("RIGHT", self, "LEFT", says - SLIDER.gap, 0)
		end
	else
		f.value:SetPoint("TOPRIGHT")
	end

	local s = CreateFrame("Slider", nil, f)
	if bare then s:SetPoint("RIGHT") else s:SetPoint("BOTTOMLEFT", 0, 1) end
	s:SetSize(width, SLIDER.knob)
	s:SetOrientation("HORIZONTAL")
	s:SetMinMaxValues(minV, maxV)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	s:EnableMouseWheel(opts.wheel ~= false)
	f.slider = s

	-- The groove: the slider's whole width, under the label and the value, its ends round.
	local track = CreateFrame("Frame", nil, s)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(SLIDER.trackH)
	local cap = SLIDER.trackH / 2
	local function Groove(l, r)
		local t = track:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(t, Shy.MEDIA .. "SliderTrack")
		t:SetTexCoord(l, r, 0, 1)
		Theme.Tint(t, Theme.skin.inset, 1)
		return t
	end
	local left, right, middle = Groove(0, 0.25), Groove(0.75, 1), Groove(0.25, 0.75)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(cap)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	right:SetWidth(cap)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

	-- The fill: the bars' fill in the accent, a unit in from the groove's edge, round at its left end and
	-- cut at the knob's middle (the knob covers the cut).
	local inset = (SLIDER.trackH - SLIDER.fillH) / 2
	local clip = CreateFrame("Frame", nil, track)
	clip:SetPoint("TOPLEFT", inset, -inset)
	clip:SetPoint("BOTTOMLEFT", inset, inset)
	clip:SetClipsChildren(true)
	local fill = clip:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT")
	fill:SetPoint("BOTTOMLEFT")
	fill:SetWidth(width - 2 * inset)
	Shy.Skin.Hatch(fill)
	Theme.Tint(fill, Theme.Accent, 1)
	local round = clip:CreateMaskTexture()
	UI.Mipped(round, Shy.MEDIA .. "SliderMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetSize(SLIDER.fillMask, SLIDER.fillH)
	round:SetPoint("LEFT", fill, "LEFT")
	fill:AddMaskTexture(round)

	-- The knob: the slider moves an unseen thumb; the knob, its glow and its dot stand on it, above the groove.
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(SLIDER.knob, SLIDER.knob)
	thumb:SetColorTexture(1, 1, 1, 0)
	s:SetThumbTexture(thumb)
	local over = CreateFrame("Frame", nil, s)
	over:SetAllPoints()
	over:SetFrameLevel(track:GetFrameLevel() + 2)
	local function Piece(file, size, layer)
		local t = over:CreateTexture(nil, layer)
		UI.Mipped(t, Shy.MEDIA .. file)
		t:SetSize(size, size)
		t:SetPoint("CENTER", thumb, "CENTER")
		return t
	end
	local halo = Piece("Glow", SLIDER.halo, "BACKGROUND")
	Theme.Tint(halo, Theme.Accent, 1)
	halo:SetAlpha(0)
	local knob = Piece("SliderKnob", SLIDER.knobArt, "ARTWORK")
	Theme.Tint(knob, Theme.skin.metal, 1)
	local dot = Piece("SliderDot", SLIDER.dot, "OVERLAY")
	Theme.Tint(dot, Theme.Accent, 1)
	f.knob, f.dot, f.halo = knob, dot, halo

	local function Snap(v) return floor((v - minV) / step + 0.5) * step + minV end
	local function Show(v)
		f.value:SetText(fmt(v))
		local share = maxV > minV and (v - minV) / (maxV - minV) or 0
		clip:SetWidth(max(1, SLIDER.knob / 2 - inset + share * (width - SLIDER.knob)))
	end
	local hovered, held = false, false
	local function Look()
		local lit = (hovered or held) and not f.dimmed
		Theme.Tint(knob, lit and Theme.skin.lit or Theme.skin.metal, 1)
		halo:SetAlpha(not lit and 0 or (held and 0.7 or 0.45))
	end

	s:SetScript("OnValueChanged", function(_, v)
		v = Snap(v)
		Show(v)
		if not f.refreshing and not f.dimmed and v ~= get() then
			set(v)
		end
	end)
	s:SetScript("OnMouseWheel", function(self, delta)
		if f.dimmed then return end
		self:SetValue(min(maxV, max(minV, get() + delta * step)))
		if opts.settle then opts.settle(Snap(self:GetValue())) end
	end)
	s:SetScript("OnEnter", function() hovered = true; Look() end)
	s:SetScript("OnLeave", function() hovered = false; Look() end)
	-- opts.settle(value): the knob let go (or a wheel step), for a value that is taken once it rests: one whose
	-- taking moves the slider itself or lays a piece of the screen out again, which a knob in the hand must not.
	-- The game doesn't always tell a frame the mouse was let go of off it, so the screen's own word ends a hold
	-- too; whichever comes first settles it, once.
	local settled = false
	local function Let(self)
		self:UnregisterEvent("GLOBAL_MOUSE_UP")
		held = false
		Look()
	end
	local function Settle(self)
		if opts.settle and not f.dimmed then opts.settle(Snap(self:GetValue())) end
	end
	s:SetScript("OnMouseDown", function(self)
		held, settled = true, false
		if opts.settle then self:RegisterEvent("GLOBAL_MOUSE_UP") end
		Look()
	end)
	s:SetScript("OnMouseUp", function(self)
		Let(self)
		if settled then
			settled = false
			return
		end
		Settle(self)
	end)
	s:SetScript("OnEvent", function(self)
		if not held then return end
		Let(self)
		settled = true
		Settle(self)
	end)
	-- Hidden in the hand: nothing was let go of, so nothing is taken.
	s:SetScript("OnHide", function(self)
		if held then Let(self) end
	end)

	-- A color of its own (before Look: a tint sets the glow's alpha, Look sets it back).
	local function Color()
		if not opts.color then return end
		for _, t in ipairs({ fill, halo, dot }) do Theme.Tint(t, opts.color, 1) end
	end
	Color()
	Look()

	function f:Refresh()
		self.refreshing = true
		s:SetValue(get())
		Show(get())
		self.refreshing = false
		SetDimmed(self, not IsEnabled(opts))
		s:EnableMouse(not self.dimmed)
		Color()
		Look()
	end
	AttachHelp(s, label, opts)
	return f
end

-- UI.Press: hover, pressed and on states for a flat button. Each state has its own channel so none
-- hides another: hover lifts the fill and shows an accent line down the left edge, a press darkens
-- the fill and shifts the content by one unit, and "on" keeps the fill and the line.
--
--   UI.Press(button, opts)   -- opts: fill = resting color (C.bg)
--                            --       bare = true: no background unless hovered or on
--                            --       sink = { region, ... }: regions shifted by a press (one anchor point each)
--   button:SetOn(true)
--   button:OnLook(state)     -- optional callback on every change: state.over, .down, .on

local function PressLook(b)
	local s = b.shyPress
	local live = not b.dimmed
	-- (s.held: held down by its open menu, MENU.Hold.)
	local over, down = s.over and live, (s.down or s.held) and live
	local plate = not s.bare or over or s.on or down
	b.shyBg:SetShown(plate)
	for _, e in ipairs(b.shyEdges) do e:SetShown(plate) end
	-- On: a menu's fill and edge, so an open menu reads as one piece with its button.
	if down then
		Theme.Paint(b.shyBg, C.pressed, 1)
	elseif s.on then
		Theme.Paint(b.shyBg, C.panel, 1)
	else
		UI.SetFill(b, over and C.bgHot or s.fill)
	end
	if s.on or over then
		for _, e in ipairs(b.shyEdges) do Theme.Paint(e, Theme.skin.metal, s.on and 0.6 or 0.45) end
	else
		UI.SetBorder(b, C.border)
	end
	s.line:SetShown(s.on or over or false)
	local step = down and 1 or 0
	if step ~= s.step then
		for _, region in ipairs(s.sink) do
			local point, to, toPoint, x, y = region:GetPoint(1)
			region:SetPoint(point, to, toPoint, x + step - s.step, y - step + s.step)
		end
		s.step = step
	end
	if b.OnLook then b:OnLook(s) end
end

function UI.Press(b, opts)
	opts = opts or {}
	local fill = opts.fill or C.bg
	if not b.shyBg then UI.Skin(b, fill) end
	local s = { fill = fill, bare = opts.bare, sink = opts.sink or {}, step = 0, on = false }
	b.shyPress = s
	s.line = b:CreateTexture(nil, "OVERLAY")
	s.line:SetPoint("TOPLEFT", 1, -1)
	s.line:SetPoint("BOTTOMLEFT", 1, 1)
	s.line:SetWidth(2)
	Theme.Paint(s.line, Theme.Accent)
	b:HookScript("OnEnter", function(self) s.over = true; PressLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; PressLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; PressLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; PressLook(self) end)
	-- Hidden while hovered or pressed: no OnLeave or OnMouseUp follows, so clear both.
	b:HookScript("OnHide", function(self) s.over, s.down = false, false; PressLook(self) end)
	function b:SetOn(on)
		s.on = on == true
		PressLook(self)
	end
	b.SetOpen = b.SetOn   -- (a quiet button draws no choice apart: open is on)
	PressLook(b)
	return b
end

-- UI.Menu: the one list every dropdown, picker and context menu opens.
--
--   UI.Menu(owner, items, opts)   -- opens at `owner`; called again by the same owner, it closes
--   UI.CloseMenu()                -- also closed by a click elsewhere, Esc, or the owner hiding
--   UI.MenuOwner()                -- owner of the open menu, or nil
--
-- `items` is a list, or a function returning one (called each time it opens):
--   { text = "Bank", click = function(item, owner) end }
--       detail = "1 free"       dim text at the row's right
--       detailColor = { r, g, b }   the detail in a meaning color instead (C.alert: something you wait on)
--       sub = "Rogue, 24"       second, dimmer line
--       icon = file             on the left. A list of files is layered; { file, color } tints one,
--                               { atlas = name } uses an atlas, { coords = { l, r, t, b } } crops.
--                               iconText is written over it (initials)
--       color = { r, g, b }     text color; iconText takes it too
--       font = file             text font (a list of fonts)
--       on = true               current pick or checked state (may be a function)
--       disabled = true
--       info = true             says something: full strength, but no hover and no click
--       keep = true             the menu stays open after the click
--       tip = "..."             hover text beside the menu
--       enter = function(item, row)   the mouse came onto the row (a pick shown before it is made)
--       items = { ... }         a submenu: it flies out beside the row as the mouse comes onto it (or a click)
--       secure = { ... }        see "Secure rows"
--   { heading = "ShyBags" }
--   { divider = true }
-- `opts`:
--   width    minimum width (it grows to fit its text)
--   fit      true: at least as wide as its owner
--   side     "below" (default; flips above without room), "above", "right", "cursor"
--   align    "RIGHT": right edges aligned. "CENTER": centered over or under it (a list at a piece's foot)
--   join     true: its outline merges with the owner's (a UI.Press button)
--   at       frame to anchor to instead of the owner
--   from     the part of `at` it drops from (a split button's caret): it hangs flush, an accent tab on its edge
--            under that part, so the two read as one
--   rows     rows shown before it scrolls (20)
--   font     font object for the rows (UI.NameFont(11))
--   icon     icon slot size (16); `art`: drawn icon size (the same)
--   foot     a last line under a rule; a function returns left text, right text
--   keepOn   "RightButton": presses of that button elsewhere don't close it
--   refill   true: opened again by its owner, it fills again where it stands instead of closing (a list
--            that follows what you type)
--   onShow, onHide   function(owner)
-- From the keyboard (a field that keeps the focus while its list is open):
--   UI.MenuStep(step)   lights the next row down (1) or up (-1), past headings, dividers and greyed rows,
--                       round at the ends; returns its item
--   UI.MenuTake()       clicks the lit row; false when none is lit

-- The glyphs a menu row wears on its rail (MenuGlyphs: 32px cells, eight across, drawn for a row's
-- 16 units at two texels a unit; this list is the sheet's cells, in their order).
--   UI.MenuGlyph(name, color)   the glyph as an entry's icon (entry:SetIcon): one layer, cropped, in a color
UI.MENU_GLYPHS = { "route", "group", "log", "guide", "shows", "errands", "options", "window",
	"point", "done", "skip", "back", "later", "link", "track", "share",
	"help", "abandon", "first", "hide", "lock", "size", "center", "reset", "info", "sword", "sum", "clock",
	"heal", "action" }
local MENU_CELL, MENU_ACROSS = {}, 8
for index, name in ipairs(UI.MENU_GLYPHS) do MENU_CELL[name] = index - 1 end
local MENU_ROWS = math.ceil(#UI.MENU_GLYPHS / MENU_ACROSS)

function UI.MenuGlyph(name, color)
	local cell = MENU_CELL[name] or MENU_CELL.log
	local col, row = cell % MENU_ACROSS, math.floor(cell / MENU_ACROSS)
	return { { Shy.MEDIA .. "MenuGlyphs", color or C.dim,
		coords = { col / MENU_ACROSS, (col + 1) / MENU_ACROSS, row / MENU_ROWS, (row + 1) / MENU_ROWS } } }
end

local MENU = {
	pad = 3,                          -- inside the edge
	row = 20, tall = 32,              -- row height; with a sub line
	head = 18, rule = 11,             -- section heading; divider
	icon = 16, inset = 8, gap = 7,    -- icon size; padding at a row's ends; between its parts
	-- The right inset. Everything at a menu's right ends this far inside its edge, as seen: a caret, a tool's
	-- glyph, the header's value, a row's value or detail. caretPad and toolPad are the clear margin inside the
	-- caret's art and between a tool's edge and what is drawn of its glyph.
	tail = 10, caretPad = 3, toolPad = 2,
	check = 10, pip = 4,              -- the tick of a row that is on; the mark of a checkbox that is off
	faceSize = 13,                    -- a row in a font of its own (a list of fonts)
	rows = 20, min = 120, max = 440,  -- rows a level shows before its list scrolls; a menu's least and most width
	share = 2 / 3,                    -- the most of the screen's height a level takes
	fade = UI.MOTION.quick,           -- fade-in seconds
	edge = 2,                         -- outline: a black line, then a steel one
	tab = 3,                          -- the accent tab under the part a menu drops from (opts.from)
	rail = 22,                        -- dark rail down the left for icons and ticks (wider for bigger icons)
	foot = 20,                        -- the foot line of a list (opts.foot)
	strip = 24, tool = 18,            -- the foot strip that holds tools; a tool's square button
	header = 24, headerTall = 42,     -- the header block: a name alone; with a picture or a second line
	portrait = 28,                    -- a header's picture (a glyph keeps the rows' icon size)
	nameY = 5,                       -- a header's name and second line, each this far from the block's edge
	dark = 0.38,                      -- how dark the rail, the header and the foot are over the panel
	primary = 0.16,                   -- the accent wash a main action wears at rest
	armed = 0.26,                     -- the warning wash of a confirm row waiting for its second click
	drain = 2,                        -- height of the line that shows how long a confirm row still waits
	seg = 7, segGap = 2,              -- a choice row: room at each end of a segment; between two segments or tools
	typed = 1,                        -- seconds after a typed letter before the next one starts a new word
	rowMost = 100,                    -- a right-clicked owner this tall at most is a row: the menu hangs from it
	still = 0.1,                     -- seconds a mouse that stopped on its way to an open flyout keeps it open
	aimStep = 4,                      -- screen pixels the mouse moves between two readings of where it is heading
	aimSlope = 3,                     -- most it may move up or down for each pixel it moves toward the flyout
	open = 0.10,                      -- the wash of a row whose flyout is open, when the mouse is not on it
	margin = 6,                       -- space kept between a menu and the screen's edge
	off = 3,                          -- space between a menu and an owner it stays clear of (opts.clear, opts.row)
	grow = 6,                         -- how far toward its row a menu starts as it grows out of it (opts.row)
	confirm = 3,                      -- seconds a confirm row waits for its second click
	slider = 110,                     -- width of a slider row's slider
	caret = 14,                       -- room a flyout row's caret takes at its right end
	sliders = {},                     -- slider rows' sliders, by label and range: made once, used by every menu
	none = {},                        -- an empty list
	PLACES = { "row", "at", "from" }, -- the options that name something on the screen (checked as a menu is asked for)
}

-- A row value that may be a function of its item (a live detail or second line).
function MENU.Say(value, item)
	if type(value) == "function" then return value(item) end
	return value
end

-- A row's hover, at its right: its words under the row's name, or a hover's whole content (a table: Shy.Hover.Show).
function MENU.Tip(row, item, tip)
	if type(tip) == "table" then
		Shy.Hover.Show(row, tip, { side = "RIGHT", keep = false })
	else
		UI.Tip(row, item.text or "", tip, { side = "RIGHT" })
	end
end

-- Where a list in columns starts each new column: breaks[index] = true. With headings, a column starts at the
-- heading that leaves the columns nearest to equal height. Without headings, the rows are split in equal counts.
function MENU.Breaks(items, cols, Tall)
	local total, at, heads = 0, {}, {}
	for index, item in ipairs(items) do
		at[index] = total
		if item.heading and index > 1 then heads[#heads + 1] = index end
		total = total + Tall(item)
	end
	local breaks = {}
	if #heads == 0 then
		local per = math.ceil(#items / cols)
		for index = per + 1, #items, per do breaks[index] = true end
		return breaks
	end
	local last = 1
	for k = 1, cols - 1 do
		local want, best = total * k / cols, nil
		for _, index in ipairs(heads) do
			if index > last and (not best or abs(at[index] - want) < abs(at[best] - want)) then best = index end
		end
		if best then breaks[best], last = true, best end
	end
	return breaks
end

-- Places the rows of a list in columns, each `wide` across, and draws a rail down the left of every column after
-- the first (the housing draws the first column's). The rails run from under the header block to the foot.
function MENU.Spread(m, wide)
	local cols, rail = m.columns or 1, m.railWidth or MENU.rail
	local top, foot = MENU.edge + (m.headTall or 0), MENU.edge + (m.footTall or 0)
	m.colRails = m.colRails or {}
	for k = 1, max(cols - 1, #m.colRails) do
		local strip = m.colRails[k]
		local used = k < cols and rail > 0
		if used and not strip then
			strip = m:CreateTexture(nil, "BACKGROUND", nil, -5)
			strip:SetColorTexture(0, 0, 0, MENU.dark)
			strip.rule = m:CreateTexture(nil, "BACKGROUND", nil, -4)
			strip.rule:SetWidth(1)
			Theme.Paint(strip.rule, C.border, 1)
			m.colRails[k] = strip
		end
		if strip then
			strip:SetShown(used)
			strip.rule:SetShown(used)
			if used then
				strip:ClearAllPoints()
				strip:SetPoint("TOPLEFT", MENU.edge + k * wide, -top)
				strip:SetPoint("BOTTOMLEFT", MENU.edge + k * wide, foot)
				strip:SetWidth(rail)
				strip.rule:ClearAllPoints()
				strip.rule:SetPoint("TOPLEFT", strip, "TOPLEFT", -1, 0)
				strip.rule:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", -1, 0)
			end
		end
	end
	if cols == 1 then return end
	for _, row in ipairs(m.rows) do
		if row:IsShown() then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", (row.col or 0) * wide, -row.y)
			row:SetWidth(wide)
		end
	end
end

-- The slider of a slider row (root:CreateSlider). Made once for a label and range, then given the row's get and
-- set each time a menu shows it. The slider keeps no room for its value: the row writes the value at its own right
-- end, in slider.says units of room (the widest value's width).
function MENU.Slider(item)
	local spec = item.slider
	local key = table.concat({ item.text or "", spec.min, spec.max, spec.step }, "|")
	local slider = MENU.sliders[key]
	if not slider then
		local hold = {}
		slider = UI.Slider(UIParent, "", spec.min, spec.max, spec.step,
			function() return hold.get() end, function(value) hold.set(value) end,
			{ bare = true, says = 0, width = MENU.slider, format = spec.format, wheel = false })
		slider.hold = hold
		slider.says = UI.SliderSays(spec.min, spec.max, spec.step, spec.format)
		MENU.sliders[key] = slider
	end
	slider.hold.get, slider.hold.set = spec.get, spec.set
	return slider
end

-- Hides the slider a row held, unless another row has taken it since.
function MENU.Release(row)
	local widget = row.widget
	row.widget = nil
	if widget and widget:GetParent() == row.body then widget:Hide() end
end

-- Sorts a level's items by where they are drawn. The title that leads the list is the header block. Items marked
-- as tools are the buttons of the foot strip. The rest are rows. A divider or a section heading with no row left
-- under it is dropped, and a heading replaces a divider straight above it (a section heading draws its own rule).
-- The list itself is not changed. Returns the rows, the title (or nil) and the tools; each table is the level's
-- own and is filled again on the next call.
function MENU.Flow(m, items)
	local flow, tools = m.flow or {}, m.toolItems or {}
	m.flow, m.toolItems = flow, tools
	wipe(flow)
	wipe(tools)
	local title
	for _, item in ipairs(items) do
		local last = flow[#flow]
		if item.tool then
			tools[#tools + 1] = item
		elseif item.heading and not item.section and not title and not last then
			title = item
		elseif item.divider then
			if last and not last.divider and not last.section then flow[#flow + 1] = item end
		else
			-- (Only the title that leads the list is the header. A title further down heads a group of rows, so
			-- it is drawn as a section: a rule with its name.)
			if item.heading and not item.section and (title or last) then item.section = true end
			if item.heading then
				while last and (last.divider or last.section) do
					flow[#flow] = nil
					last = flow[#flow]
				end
			end
			flow[#flow + 1] = item
		end
	end
	while flow[#flow] and (flow[#flow].divider or flow[#flow].section) do flow[#flow] = nil end
	-- A menu with tools and no row of its own: the tools are written as rows, each with its glyph and its words.
	-- A foot strip under a bare title reads as a row that lost its button.
	local rows = 0
	for _, item in ipairs(flow) do
		if not (item.heading or item.divider) then rows = rows + 1 end
	end
	if rows == 0 and #tools > 0 then
		wipe(flow)
		for index, item in ipairs(tools) do
			item.icon = item.icon or UI.MenuGlyph(item.glyph, C.dim)
			flow[index] = item
		end
		wipe(tools)
	end
	m.title = title
	return flow, title, tools
end

local menu   -- the one menu frame, created on first use (its flyouts hang from it: menu.child, and theirs)
local Fly = {}   -- flyouts (after MenuBuild)

-- The keyboard while a menu is open. Esc closes the menu and not the window under it. The up and down arrows are
-- the menu's. Once one has lit a row, so are Left, Right, Enter and letters (MENU.Key). Every other key goes on to
-- the game: with no row lit, Enter still opens chat and letters still move you. Key propagation can't be changed
-- in combat, so this frame hides there: Esc then closes the window, and the menu with it.
local menuKeys = CreateFrame("Frame", nil, UIParent)
menuKeys:SetSize(1, 1)
menuKeys:SetPoint("TOPLEFT")
menuKeys:Hide()
menuKeys:EnableKeyboard(true)
menuKeys:SetScript("OnKeyDown", function(self, key)
	local taken = key == "ESCAPE" or MENU.Key(key)
	self:SetPropagateKeyboardInput(not taken)
	if key == "ESCAPE" then UI.CloseMenu() end
end)
menuKeys:RegisterEvent("PLAYER_REGEN_DISABLED")
menuKeys:SetScript("OnEvent", function(self) self:Hide() end)

local function IsOn(item)
	local on = item.on
	if type(on) == "function" then on = on(item) end
	return on and true or false
end

-- The value a row shows at its right end: its own (a string, or a function of the item), else the choice that
-- is on among the radios of its flyout. nil: none.
function MENU.Value(item)
	local value = MENU.Say(item.value, item)
	if value ~= nil then return value end
	local list = item.items
	if type(list) ~= "table" or item.later then return nil end
	for _, each in ipairs(list) do
		if each.text and each.on ~= nil and not each.keep and IsOn(each) then return each.text end
	end
	return nil
end

-- A row's look for its state.
--   Hover: a lifted fill and an accent wash fading to the right. Pressed: dark, content shifted one unit.
--   On: its stretch of the left line lit, a fainter wash, and a tick on the rail. A checkbox that is off shows a
--   small mark there instead, so a switch is told from an action.
--   A main action (item.primary): a standing wash and full-strength words.
--   A confirm row waiting for its second click: the warning color's wash, and a line that shrinks as the wait runs out.
local function MenuRowLook(row)
	local item = row.item
	local live = not item.disabled
	-- The hover band is on one row of a level: the row under the mouse, or the row the keys lit. A row whose
	-- flyout is open has a fainter wash and no band (`open`), unless the mouse is on it.
	local opened = row.level.opened == row
	local over, down = (row.over or (row.lit and not opened)) and live, row.down and live
	local open = opened and not over and live
	local armed = item.armed ~= nil
	row.fill:SetShown(over)
	if down then Theme.Paint(row.fill, C.pressed, 1) else Theme.Paint(row.fill, C.bgHot, 1) end
	-- (A checkbox that is on has no wash at rest: in a list of them most rows would wear one.)
	local wash = (armed and MENU.armed) or (down and 0) or (over and row.on and 0.30) or (over and 0.20)
		or (open and MENU.open) or (row.on and not row.ticks and 0.12) or (row.primary and MENU.primary) or 0
	row.wash:SetShown(wash > 0)
	if wash > 0 then
		-- (A danger row's wash is the warning color under the mouse too.)
		local r, g, b
		if armed or item.danger then r, g, b = C.bad[1], C.bad[2], C.bad[3] else r, g, b = Theme.Accent() end
		Shy.Gradient(row.wash, "HORIZONTAL", r, g, b, wash, r, g, b, 0)
	end
	row.light:SetShown(row.on and not row.ticks)
	row.check:SetShown(row.on)
	row.pip:SetShown(row.ticks == true and not row.on)
	row.drain:SetShown(armed)
	row.more:SetShown(item.items ~= nil)
	row.body:SetAlpha(live and 1 or 0.36)
	if live and not item.heading then row.text:SetAlpha((over or open or row.on or row.primary) and 1 or 0.84) end
	-- (The content shifts on a press. It is placed only when that changes.)
	local step = down and 1 or 0
	if step ~= row.step then
		row.step = step
		row.body:SetPoint("TOPLEFT", step, -step)
		row.body:SetPoint("BOTTOMRIGHT", step, -step)
	end
end

-- Shows what a click changed in a level that stays open, without laying it out again. Only what can change is
-- looked at: each row's tick, each segment and tool, and the words that are functions (a live detail: "3 of 7").
-- A row whose state and words are the same gets no call at all.
-- Returns false when the level must be laid out again: its list is written anew each time (a function), a
-- picture or the header is a function (m.whole), or live words no longer fit where they were laid.
function MENU.Repaint(m)
	if m.whole or type(m.source) == "function" then return false end
	for _, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		if not (item.heading or item.divider) then
			if row.live then
				local sub, value, detail = MENU.Say(item.sub, item), MENU.Value(item), MENU.Say(item.detail, item)
				if not (MENU.Resay(row.sub, sub, row.saidSub) and MENU.Resay(row.value, value, row.saidValue, row.roomValue)
					and MENU.Resay(row.detail, detail, row.saidDetail, row.roomDetail)) then
					return false
				end
				row.saidSub, row.saidValue, row.saidDetail = sub, value, detail
			end
			local on = IsOn(item)
			if on ~= row.on then
				row.on = on
				MenuRowLook(row)
			end
			if item.choice then
				for _, seg in ipairs(row.segs) do
					local now = seg:IsShown() and seg.option.on ~= nil and IsOn(seg.option)
					if seg:IsShown() and now ~= seg.on then
						seg.on = now
						MENU.SegmentLook(seg)
					end
				end
			end
		end
	end
	for _, b in ipairs(m.tools or MENU.none) do
		local now = b:IsShown() and b.item.on ~= nil and IsOn(b.item)
		if b:IsShown() and now ~= b.on then
			b.on = now
			MENU.ToolLook(b)
		end
	end
	local title = m.title
	if title and type(title.value) == "function" then
		local value = title.value(title)
		if not MENU.Resay(m.head.value, value, m.saidHead) then return false end
		m.saidHead = value
	end
	return true
end

-- After a click that keeps the menu open (a checkbox, a segment, a tool): shows what changed in its level and in
-- every level it flew out of (a row there may count what was ticked). A level is laid out again only when
-- MENU.Repaint can't show the change.
function MENU.Again(m)
	local level = m
	while level and level:IsShown() do
		if not MENU.Repaint(level) then
			if level == m then Fly.Shut(level) end
			level:Fill()
			MENU.Under(level)
		end
		level = level.parent
	end
end

-- A level was laid out again under a mouse that did not move. The game sends no OnEnter then, so the row under the
-- mouse is found here and given its hover band back.
function MENU.Under(m)
	for _, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		if not (item.heading or item.divider or item.info) and row:IsMouseOver() then
			row.over = true
			MenuRowLook(row)
			break
		end
	end
end

local function MenuRow(m, index)
	local row = m.rows[index]
	if row then return row end
	row = CreateFrame("Button", nil, m.area.content)
	row.level, row.index = m, index
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")   -- the right button only on rows that ask for it (SetRightClick)
	row.fill = row:CreateTexture(nil, "BACKGROUND")
	row.fill:SetAllPoints()
	row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	row.light = row:CreateTexture(nil, "BORDER")
	row.light:SetPoint("TOPLEFT", 0, -3)
	row.light:SetPoint("BOTTOMLEFT", 0, 3)
	row.light:SetWidth(2)
	Theme.Paint(row.light, Theme.light)
	-- The row's content is on its own frame, which shifts on a press.
	local body = CreateFrame("Frame", nil, row)
	row.body = body
	row.rule = UI.MenuRule(body)
	row.art = {}
	row.iconText = body:CreateFontString(nil, "OVERLAY")
	row.iconText:SetFontObject(UI.NameFont(UI.TYPE.tiny))
	row.iconText:SetShadowColor(0, 0, 0, 0)
	row.text = body:CreateFontString(nil, "OVERLAY")
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	Theme.Wear(row.text)
	row.sub = UI.Words(body, UI.NameFont(UI.TYPE.small), nil, { wrap = false })
	Theme.Ink(row.sub, C.dim)
	row.detail = UI.Words(body, UI.TYPE.detail, nil, { justify = "RIGHT" })
	-- The row's value (its current choice), at its right end, brighter than a detail.
	row.value = UI.Words(body, UI.TYPE.detail, C.text, { justify = "RIGHT", wrap = false })
	-- A heading's context, at its right end (what the menu belongs to: see Tidy).
	row.context = UI.Words(body, UI.NameFont(UI.TYPE.tiny), C.dim, { justify = "RIGHT", wrap = false })
	row.check = body:CreateTexture(nil, "ARTWORK")
	UI.Mipped(row.check, Shy.MEDIA .. "GlyphCheck")
	row.check:SetSize(MENU.check, MENU.check)
	Theme.Tint(row.check, Theme.light)
	-- The mark of a checkbox that is off.
	row.pip = body:CreateTexture(nil, "ARTWORK")
	row.pip:SetSize(MENU.pip, MENU.pip)
	Theme.Paint(row.pip, C.dim, 0.5)
	-- The line under a confirm row that shrinks as its wait runs out (MENU.Drain).
	row.drain = row:CreateTexture(nil, "BORDER")
	row.drain:SetPoint("BOTTOMLEFT")
	row.drain:SetHeight(MENU.drain)
	Theme.Paint(row.drain, C.bad, 1)
	row.segs = {}   -- a choice row's segments (MENU.Segments)

	row:SetScript("OnEnter", function(self)
		self.over = true
		local m = self.level
		-- The mouse takes over from the keyboard: its row is the lit one's place, and the keys follow this level.
		MENU.focus = m
		local lit = m.lit and m.rows[m.lit]
		if lit and lit ~= self then
			m.lit, lit.lit = nil, false
			MenuRowLook(lit)
		end
		MenuRowLook(self)
		local item = self.item
		-- (A tooltip may be a function of the item: it is asked as the mouse comes onto the row, never before. Words,
		-- or a hover's whole content: MENU.Tip.)
		local tip = not item.items and MENU.Say(item.tip, item) or nil
		if tip then MENU.Tip(self, item, tip) end
		if item.enter then item.enter(item, self) end
		Fly.Toward(m, self)
	end)
	row:SetScript("OnLeave", function(self)
		self.over, self.down = false, false
		MenuRowLook(self)
		-- The mouse left the row whose flyout is open: the way to that flyout starts at this point (Fly.Intent).
		local m = self.level
		if m.opened == self then m.aimX, m.aimY = GetCursorPosition() end
		local item = self.item
		if item and item.tip then UI.TipHide(self) end
		-- A confirm row waiting for its second click: leaving it cancels, and its own words are back.
		if item and item.armed then
			item.armed, self.level.armed = nil, nil
			if self.level:IsShown() then self.level:Fill() end
		end
	end)
	row:SetScript("OnMouseDown", function(self) self.down = true; MenuRowLook(self) end)
	row:SetScript("OnMouseUp", function(self) self.down = false; MenuRowLook(self) end)
	-- Submenu caret at the right.
	row.more = body:CreateTexture(nil, "ARTWORK")
	UI.Mipped(row.more, Shy.MEDIA .. "GlyphCaret")
	row.more:SetSize(10, 10)
	row.more:SetPoint("RIGHT", -(MENU.tail - MENU.caretPad), 0)
	row.more:SetRotation(math.pi / 2)
	Theme.Tint(row.more, C.dim)

	row:SetScript("OnClick", function(self, mouseButton)
		local item, owner = self.item, menu.owner
		if item.disabled then return end
		if mouseButton == "RightButton" and not item.anyButton then return end
		-- A row with entries of its own flies them out at once (a click doesn't wait, nor put them away).
		if item.items then
			Fly.Open(self.level, self)
			return
		end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		-- A secure row is clicked through the secure button over it. In combat that button is hidden
		-- and the row does nothing.
		if item.secure and not item.click then return end
		-- A confirm row: the first click shows its confirm words, a second click within MENU.confirm runs it.
		if item.confirm and not (item.armed and item.armed > GetTime()) then
			item.armed = GetTime() + MENU.confirm
			self.level.armed = self.index
			self.level:Fill()
			MENU.Under(self.level)
			return
		end
		item.armed, self.level.armed = nil, nil
		if not item.keep then UI.CloseMenu() end
		if item.click then item.click(item, owner, mouseButton or "LeftButton") end
		if item.keep and menu:IsShown() and menu.owner == owner then
			MENU.Again(self.level)
			-- The row under the mouse may say something else now.
			local now = self.item
			local tip = self.over and now and MENU.Say(now.tip, now) or nil
			if tip then
				MENU.Tip(self, now, tip)
			elseif self.over and item.tip then
				UI.TipHide(self)
			end
		end
	end)
	m.rows[index] = row
	return row
end

-- Draws a picture: on a row's rail, in a header block, on a tool. `art` is the holder's list of textures (made on
-- `parent` as they are needed), `x` the picture's middle from the parent's left, `size` its width. An icon is one
-- layer or a list of layers. A layer is a file, { atlas = name }, { file, color }, either with coords = { l, r, t, b }
-- (a crop), or { hover = name, color } (a glyph of Shy.Hover's sheet). { file, { file, color } } is two layers.
-- A color is its numbers or what gives them (Theme.Tint). `glyph`: the size a glyph layer is drawn at instead (a
-- crop or a hover glyph: its art is drawn for the rows' icon size). `trim`: a whole file is cropped of an icon's rim.
function MENU.Art(art, parent, icon, x, size, glyph, trim)
	local second = type(icon) == "table" and icon[2]
	local colored = type(second) == "function" or type(second) == "table" and type(second[1]) == "number"
	local single = type(icon) ~= "table" or icon.atlas ~= nil or icon.coords ~= nil or icon.hover ~= nil
		or (type(icon[1]) ~= "table" and colored)
	local layers = (icon == nil and MENU.none) or (single and { icon }) or icon
	for index, layer in ipairs(layers) do
		local t = art[index]
		if not t then
			t = parent:CreateTexture(nil, "ARTWORK", nil, index)
			art[index] = t
		end
		local file, color, drawn = layer, nil, size
		local set = type(layer) == "table" and layer or MENU.none
		if set ~= MENU.none then file, color = layer[1], layer[2] end
		if set.atlas then
			t:SetAtlas(set.atlas)
		elseif set.hover then
			-- (Shy.Hover's sheet: the glyph's color is the layer's first value.)
			if Shy.Hover then Shy.Hover.Glyph(t, set.hover) end
			color, drawn = layer[1], glyph or size
		else
			UI.Mipped(t, file)
			-- Always set the coords: an atlas shown on this texture earlier leaves its crop behind.
			local crop = set.coords or (trim and UI.ICON_TRIM) or nil
			if crop then t:SetTexCoord(crop[1], crop[2], crop[3], crop[4]) else t:SetTexCoord(0, 1, 0, 1) end
			if set.coords then drawn = glyph or size end
		end
		t:SetSize(drawn, drawn)
		t:ClearAllPoints()
		t:SetPoint("CENTER", parent, "LEFT", x, 0)
		if color then Theme.Tint(t, color) else t:SetVertexColor(1, 1, 1, 1) end
		t:Show()
	end
	for index = #layers + 1, #art do art[index]:Hide() end
end

-- A row's picture and the letters written over it (item.iconText), its middle `x` from the row's left.
local function MenuRowArt(row, item, icon, x, drawn)
	MENU.Art(row.art, row.body, icon, x, drawn)
	row.iconText:SetText(item.iconText or "")
	row.iconText:ClearAllPoints()
	row.iconText:SetPoint("CENTER", row.body, "LEFT", x, 0)
	Theme.Ink(row.iconText, item.color or C.text)
end

-- A font string's width, with a guess by its letters where the engine has none to give yet (a
-- font family not drawn before measures as nothing, and the row would be cut to the menu's least).
local function StringWidth(fs)
	local width = fs:GetStringWidth()
	if (not width or width == 0) then
		local text = fs:GetText()
		-- Generous: the rounded face's capitals and bold letters run near 7.5 at 11 (a guess of 6 cut "Hide Passives").
		if text and text ~= "" then width = #text * 7.5 end
	end
	return width or 0
end

-- Writes words that changed into a string that is already laid out (MENU.Repaint). `old` is what it said. Returns
-- false when the new words don't fit in place: they came or went (the row's other parts are laid beside them), or
-- they are wider.
-- `room`: the width kept for the string (MENU.Room). None: the width of what it said.
function MENU.Resay(fs, new, old, room)
	if new == old then return true end
	if new == nil or old == nil then return false end
	room = room or StringWidth(fs)
	fs:SetText(new)
	return StringWidth(fs) <= room + 0.5
end

-- The width to keep for a string that says `text`. Words that change while the menu is open (`live`: they are a
-- function) get the room of their widest digits, so "11 of 22" turning into "18 of 22" moves nothing beside it.
-- (Words with a color or a picture written into them are measured as they are.)
function MENU.Room(fs, text, live)
	local wide = StringWidth(fs)
	if live and type(text) == "string" and text:find("%d") and not text:find("|", 1, true) then
		fs:SetText((text:gsub("%d", "8")))
		wide = max(wide, StringWidth(fs))
		fs:SetText(text)
	end
	return wide
end

-- A row's words always take a font object. A row once given a font file kept it after the font list, so every
-- later menu showed a font a row.
local menuFaces = { made = 0 }   -- font file -> its object, at a sample's size
local function MenuFace(file)
	local face = menuFaces[file]
	if not face then
		menuFaces.made = menuFaces.made + 1
		face = CreateFont("ShyMenuFace" .. menuFaces.made)
		face:SetFont(file, MENU.faceSize, "")
		menuFaces[file] = face
	end
	return face
end

-- A choice row (root:CreateChoice): its label, and at its right end a few segments side by side. A segment with an
-- `on` is one of a set of choices and shows which is picked: a fill and a lit line under it. One without is an action.
function MENU.SegmentLook(seg)
	local live = not seg.option.disabled
	local lit = (seg.on or seg.over) and live
	seg.fill:SetShown(lit)
	seg.line:SetShown(seg.on == true)
	Theme.Ink(seg.text, lit and C.text or C.dim)
	seg:SetAlpha(live and 1 or 0.36)
end

-- A segment clicked. A choice keeps the menu open and shows the new pick. An action closes the menu unless it
-- asks to stay (keep = true).
function MENU.Pick(seg)
	local option, owner, m = seg.option, menu.owner, seg.row.level
	if option.disabled then return end
	Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	local keep = option.keep == true or (option.keep == nil and option.on ~= nil)
	if not keep then UI.CloseMenu() end
	if option.click then option.click(option, owner) end
	if keep and menu:IsShown() and menu.owner == owner then MENU.Again(m) end
end

function MENU.Segment(row, index)
	local seg = CreateFrame("Button", nil, row.body)
	seg.row = row
	seg.fill = seg:CreateTexture(nil, "BACKGROUND")
	seg.fill:SetAllPoints()
	Theme.Paint(seg.fill, C.bgHot, 1)
	seg.line = seg:CreateTexture(nil, "BORDER")
	seg.line:SetPoint("BOTTOMLEFT")
	seg.line:SetPoint("BOTTOMRIGHT")
	seg.line:SetHeight(1)
	Theme.Paint(seg.line, Theme.light)
	seg.text = UI.Words(seg, UI.NameFont(UI.TYPE.small), C.dim, { justify = "CENTER", wrap = false })
	seg.text:SetPoint("CENTER")
	seg:SetScript("OnEnter", function(self) self.over = true; MENU.SegmentLook(self) end)
	seg:SetScript("OnLeave", function(self) self.over = false; MENU.SegmentLook(self) end)
	seg:SetScript("OnClick", MENU.Pick)
	row.segs[index] = seg
	return seg
end

-- Lays a choice row's segments from the row's right end, `tail` in from it. Returns the width they take.
function MENU.Segments(row, item, tail)
	local options = item.choice or MENU.none
	local x = tail
	for index = #options, 1, -1 do
		local option = options[index]
		local seg = row.segs[index] or MENU.Segment(row, index)
		seg.option, seg.over = option, false
		seg.on = option.on ~= nil and IsOn(option)
		seg.text:SetText(option.text or "")
		local wide = StringWidth(seg.text) + MENU.seg * 2
		seg:ClearAllPoints()
		seg:SetPoint("RIGHT", row.body, "RIGHT", -x, 0)
		seg:SetSize(wide, MENU.row - MENU.segGap * 2)
		MENU.SegmentLook(seg)
		seg:Show()
		x = x + wide + MENU.segGap
	end
	for index = #options + 1, #row.segs do row.segs[index]:Hide() end
	return max(0, x - tail - MENU.segGap)
end

-- The foot strip's tools: square buttons for what belongs to the whole piece or the screen, not to the thing the
-- menu is about (its settings, the screen's lock, Edit Mode). A tool shows its glyph alone. Its name is written at
-- the strip's left while the mouse is on it. A tool that is on (a checkbox) has a lit line under it.
function MENU.ToolLook(b)
	local live = not b.item.disabled
	local lit = (b.over or b.on) and live
	b.fill:SetShown(b.over == true and live)
	b.light:SetShown(b.on == true)
	if b.item.glyph then
		for _, t in ipairs(b.art) do
			if t:IsShown() then Theme.Tint(t, lit and C.text or C.dim) end
		end
	end
	b:SetAlpha(live and 1 or 0.36)
end

-- The words at the left of a level's foot: the tool under the mouse, else the list's own foot text (opts.foot),
-- else what the menu belongs to (the title's context) when the foot holds tools.
function MENU.Says(m)
	local title = m.title
	local context = m.toolItems and #m.toolItems > 0 and title and title.context or nil
	m.footLeft:SetText(m.said or m.footText or context or "")
	Theme.Ink(m.footLeft, m.said and C.text or C.dim)
end

-- A tool clicked: a checkbox tool toggles and the menu stays, any other closes the menu and runs.
function MENU.Use(b)
	local item, owner = b.item, menu.owner
	if item.disabled then return end
	Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	if not item.keep then UI.CloseMenu() end
	if item.click then item.click(item, owner, "LeftButton") end
	if item.keep and menu:IsShown() and menu.owner == owner then MENU.Again(b.level) end
end

function MENU.Tool(m, index)
	local b = CreateFrame("Button", nil, m)
	b.level, b.art = m, {}
	b:SetSize(MENU.tool, MENU.tool)
	b.fill = b:CreateTexture(nil, "BACKGROUND")
	b.fill:SetAllPoints()
	Theme.Paint(b.fill, C.bgHot, 1)
	b.light = b:CreateTexture(nil, "BORDER")
	b.light:SetPoint("BOTTOMLEFT")
	b.light:SetPoint("BOTTOMRIGHT")
	b.light:SetHeight(MENU.drain)
	Theme.Paint(b.light, Theme.light)
	b:SetScript("OnEnter", function(self)
		self.over, m.said = true, self.item.text
		MENU.Says(m)
		MENU.ToolLook(self)
	end)
	b:SetScript("OnLeave", function(self)
		self.over, m.said = false, nil
		MENU.Says(m)
		MENU.ToolLook(self)
	end)
	b:SetScript("OnClick", MENU.Use)
	m.tools[index] = b
	return b
end

-- Lays a level's tools from the strip's right end. Returns the width they take, the strip's padding included.
function MENU.Tools(m, tools)
	m.tools = m.tools or {}
	-- (What is drawn of the last tool's glyph ends at the right inset, under the carets.)
	local x = MENU.edge + MENU.tail - MENU.toolPad
	for index = #tools, 1, -1 do
		local item = tools[index]
		local b = m.tools[index] or MENU.Tool(m, index)
		b.item, b.over = item, false
		b.on = item.on ~= nil and IsOn(item)
		MENU.Art(b.art, b, item.icon or UI.MenuGlyph(item.glyph, C.dim), MENU.tool / 2, MENU.icon)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -x, MENU.edge + (MENU.strip - MENU.tool) / 2)
		MENU.ToolLook(b)
		b:Show()
		x = x + MENU.tool + MENU.segGap
	end
	for index = #tools + 1, #m.tools do m.tools[index]:Hide() end
	return #tools > 0 and x or 0
end

-- Lays a level's header block: the title that leads its list (MENU.Flow). It names what the menu is about: a
-- picture (title.icon), the name, a second line of facts (title.sub), a value at the right (title.value: a
-- distance, a count). What the menu belongs to (title.context: the piece a row is on) is written at the right too,
-- unless the foot strip says it (`strip`). Called after the rows are laid, so a glyph can stand over their rail.
-- Returns the width the block needs; 0 without a title.

-- Whether an icon is a glyph (a crop of a sheet, or a glyph of Shy.Hover's), not a picture of its own.
function MENU.IsGlyph(icon)
	if type(icon) ~= "table" then return false end
	local first = type(icon[1]) == "table" and icon[1] or icon
	return (first.coords or first.hover) ~= nil
end

-- The header block's height: taller with a picture or a second line. 0 without a title. Keeps the title's icon
-- and second line in m.headIcon and m.headSub for MENU.Header (either may be a function of the title).
function MENU.HeadTall(m, title)
	m.headIcon, m.headSub = nil, nil
	if not title then return 0 end
	local icon, sub = MENU.Say(title.icon, title), MENU.Say(title.sub, title)
	m.headIcon, m.headSub = icon, sub
	return (sub or (icon and not MENU.IsGlyph(icon))) and MENU.headerTall or MENU.header
end

function MENU.Header(m, title, strip)
	local head = m.head
	head:SetShown(title ~= nil)
	m.headBand:SetShown(title ~= nil)
	m.headWash:SetShown(title ~= nil)
	head.item = title
	if not title then return 0 end
	local icon, sub = m.headIcon, m.headSub
	local value = MENU.Say(title.value, title)
	m.saidHead = value
	local context = not strip and title.context or nil
	local tall = m.headTall
	-- (The value ends where the rows' values end, and is written in the name's font, at its height, so the two
	-- are on one line.)
	local tail = m.tail or MENU.tail
	-- A picture is as large as the block allows. A glyph keeps the rows' icon size and stands over their rail, with
	-- the name over the rows' words.
	local x = MENU.edge + MENU.inset
	if icon and MENU.IsGlyph(icon) then
		local rail = max(m.railWidth or 0, MENU.rail)
		MENU.Art(head.art, head, icon, rail / 2, MENU.icon)
		x = m.textX or (rail + MENU.inset)
	else
		MENU.Art(head.art, head, icon, MENU.pad + MENU.portrait / 2, MENU.portrait, nil, true)
		if icon then x = MENU.pad + MENU.portrait + MENU.gap end
	end
	local name, facts, worth, belongs = head.text, head.sub, head.value, head.context
	name:SetText(title.heading)
	facts:SetText(sub or "")
	worth:SetText(value or "")
	belongs:SetText(context or "")
	local valueWide = value and StringWidth(worth) + MENU.gap * 2 or 0
	local contextWide = context and StringWidth(belongs) + MENU.gap * 2 or 0
	name:ClearAllPoints()
	facts:ClearAllPoints()
	worth:ClearAllPoints()
	belongs:ClearAllPoints()
	local need
	if sub then
		-- Two lines: the value ends the name's line, the context ends the facts' line.
		name:SetPoint("TOPLEFT", x, -MENU.nameY)
		name:SetPoint("RIGHT", -(tail + valueWide), 0)
		facts:SetPoint("BOTTOMLEFT", x, MENU.nameY)
		facts:SetPoint("RIGHT", -(tail + contextWide), 0)
		worth:SetPoint("TOPRIGHT", -tail, -MENU.nameY)
		belongs:SetPoint("BOTTOMRIGHT", -tail, MENU.nameY)
		need = max(StringWidth(name) + valueWide, StringWidth(facts) + contextWide)
	else
		name:SetPoint("LEFT", x, 0)
		name:SetPoint("RIGHT", -(tail + valueWide + contextWide), 0)
		worth:SetPoint("RIGHT", -tail, 0)
		belongs:SetPoint("RIGHT", -(tail + valueWide), 0)
		need = StringWidth(name) + valueWide + contextWide
	end
	local r, g, b = Theme.Accent()
	Shy.Gradient(head.line, "HORIZONTAL", r, g, b, 0.9, r, g, b, 0)
	Shy.Gradient(m.headWash, "HORIZONTAL", r, g, b, MENU.primary, r, g, b, 0)
	head:SetHeight(tall)
	m.headBand:SetHeight(tall)
	return x + need + tail
end

-- Lays the rows out. Returns total height, needed width, and the y of the first row that is on.
-- `items` is the level's rows (MENU.Flow); `room` the height the screen has for them, or nil when unknown.
local function MenuRows(m, items, opts)
	local size = opts.icon or MENU.icon
	-- What the rows put on the rail. Pictures alone, or ticks alone: the rail holds them. Some row with both a
	-- picture and a state (a checkbox with a picture): the rail holds every tick, and every picture is drawn after
	-- the rail, before the words. No picture and no state anywhere: the level has no rail.
	-- (A row's icon may be a function of its item: it is asked once a layout, and kept in m.icons by row.)
	local icons = m.icons or {}
	m.icons = icons
	wipe(icons)
	local pictured, stated, both = false, false, false
	-- The carets' slot: with a row that opens a flyout, every row keeps the caret's room at its right end, so the
	-- level's values and details end on one line whether their row has a caret or not.
	local slot = 0
	m.secures = 0   -- rows run by a secure button over them (PlaceSecureRows)
	-- m.whole: a picture or the header is a function, so a change is shown by laying the level out (MENU.Repaint).
	local title = m.title
	m.whole = title ~= nil and (type(title.icon) == "function" or type(title.sub) == "function")
	for index, item in ipairs(items) do
		if item.secure then m.secures = m.secures + 1 end
		if type(item.icon) == "function" then m.whole = true end
		icons[index] = MENU.Say(item.icon, item) or false
		if not (item.heading or item.divider) then
			local picture, state = (icons[index] or item.iconText) and true or false, item.on ~= nil
			pictured, stated, both = pictured or picture, stated or state, both or (picture and state)
			if item.items then slot = MENU.caret end
		end
	end
	local rail = (both and MENU.rail) or (pictured and max(MENU.rail, size + 10)) or (stated and MENU.rail) or 0
	-- (A header with a glyph has it over the rail. Rows with nothing for the rail keep one all the same, so the
	-- header's name and the rows' words start at one left edge.)
	if rail == 0 and m.headIcon and MENU.IsGlyph(m.headIcon) then rail = MENU.rail end
	local artX = both and (rail + MENU.inset + size / 2) or rail / 2
	local textX = (rail > 0 and rail + MENU.inset or MENU.edge + MENU.inset) + (both and size + MENU.gap or 0)
	-- `tail`: where the level's values and details end, in from a row's right end. The header's value ends there
	-- too (m.tail).
	local tail = MENU.tail + slot
	local y, wide, onY = 0, 0, nil
	m.railWidth, m.tail, m.textX = rail, tail, textX
	-- How tall a plain row of this level is: what its height cap is counted in.
	m.rowTall = max(MENU.row, pictured and (size + 6) or 0)
	-- Pixels a unit where the menu stands: it wears the scale of what it opens on (MenuPlace).
	local per = UI.Per(opts.at or m.owner)
	local total = 0
	local function Tall(item)
		if item.divider then return MENU.rule end
		if item.heading then return max(MENU.head, item.icon and (size + 4) or 0) end
		return max(item.sub and MENU.tall or MENU.row, pictured and (size + 6) or 0)
	end
	for _, item in ipairs(items) do total = total + Tall(item) end
	-- Columns: the rows run down one column, then the next. Only a list that asks for them has them (its
	-- `columns`, or opts.columns for the menu itself). A list too tall scrolls.
	local list = m.list or items
	local cols = max(1, list.columns or (not m.parent and opts.columns) or 1)
	local breaks = cols > 1 and MENU.Breaks(items, cols, Tall) or nil
	local col, tallest = 0, 0
	m.columns = cols

	for index, item in ipairs(items) do
		local row = MenuRow(m, index)
		local plain = not (item.divider or item.heading)
		if breaks and breaks[index] then col, y = col + 1, 0 end
		row.item, row.over, row.down = item, false, false
		row.lit, row.y, row.col = index == m.lit, y, col
		row.on = plain and IsOn(item)
		-- A checkbox shows a mark on the rail when it is off too. A main action is told apart at rest.
		row.ticks = plain and item.keep == true and item.on ~= nil
		row.primary = plain and item.primary == true and not item.disabled
		local height = Tall(item)
		local lift = item.sub and 6 or 0
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		-- (In columns, Fill gives each row its column's place and width: MENU.Spread.)
		if cols == 1 then row:SetPoint("RIGHT") end
		row:SetHeight(height)
		row:EnableMouse(plain and not item.info)
		row.check:ClearAllPoints()
		row.check:SetPoint("CENTER", row.body, "LEFT", rail / 2, 0)
		row.pip:ClearAllPoints()
		row.pip:SetPoint("CENTER", row.body, "LEFT", rail / 2, 0)

		local text = row.text
		text:ClearAllPoints()
		text:SetAlpha(1)
		-- A confirm row after its first click: its confirm words, in the warning color, until the second click.
		local armed = plain and item.confirm and item.armed and item.armed > GetTime()
		if item.heading then
			-- A section heading is a rule with its name written at the rule's left end, in the dim ink. A title
			-- further down a list (the first one is the header block) is brighter and has no rule.
			text:SetFontObject(UI.NameFont(UI.TYPE.small))
			text:SetPoint("LEFT", textX, 0)
			Theme.Ink(text, item.section and C.dim or C.text)
		else
			text:SetFontObject(item.font and MenuFace(item.font) or opts.font or UI.NameFont(UI.TYPE.note))
			text:SetPoint("LEFT", textX, lift)
			Theme.Ink(text, armed and C.bad or item.color or C.text)
		end
		text:SetText(item.heading or (armed and item.confirm) or item.text or "")
		row.rule:SetShown(item.divider == true or item.section == true)
		if item.divider then
			row.rule:Lay(row.body, rail, per)
		elseif item.section then
			row.rule:Lay(row.body, textX + StringWidth(text) + MENU.gap, per, MENU.tail)
		end
		local sub = plain and MENU.Say(item.sub, item) or nil
		row.sub:SetText(sub or "")
		row.sub:SetPoint("LEFT", textX, -7)
		local context = item.heading and item.context or nil
		row.context:SetText(context or "")
		row.context:ClearAllPoints()
		row.context:SetPoint("RIGHT", -tail, 0)

		if (plain or item.heading) and (icons[index] or item.iconText) then
			MenuRowArt(row, item, icons[index] or nil, artX, opts.art or size)
		else
			for _, t in ipairs(row.art) do t:Hide() end
			row.iconText:SetText("")
		end

		-- The row's right end, from `tail` inwards: the value (what the row is set to now), then the detail. The
		-- caret of a row that opens a flyout is in its slot, right of `tail`. `right` is how far in the next part ends.
		local right = tail
		-- Words that are functions are asked here, once a layout, and again only after a click that keeps the menu
		-- open (MENU.Repaint). Nothing asks them on a frame. What they said is kept, to tell a change by, and the
		-- room they were given (MENU.Room), so a change that fits moves nothing.
		row.live = plain and (type(item.sub) == "function" or type(item.value) == "function"
			or type(item.detail) == "function")
		local value = plain and MENU.Value(item) or nil
		row.saidSub, row.saidValue = sub, value
		row.value:SetText(value or "")
		row.value:ClearAllPoints()
		row.value:SetPoint("RIGHT", -right, lift)
		row.roomValue = value and MENU.Room(row.value, value, type(item.value) == "function") or nil
		if value then right = right + row.roomValue + MENU.gap end
		local detail = plain and MENU.Say(item.detail, item) or nil
		row.saidDetail = detail
		row.detail:SetText(detail or "")
		row.detail:ClearAllPoints()
		row.detail:SetPoint("RIGHT", -right, lift)
		Theme.Ink(row.detail, item.detailColor or C.dim)
		row.roomDetail = detail and MENU.Room(row.detail, detail, type(item.detail) == "function") or nil
		if detail then right = right + row.roomDetail + MENU.gap end

		-- A slider row: the row's words are its label, then the slider, then its value at the row's right end.
		MENU.Release(row)
		if plain and item.slider then
			local slider = MENU.Slider(item)
			slider:SetParent(row.body)
			slider:ClearAllPoints()
			slider:SetPoint("RIGHT", -(tail + slider.says), 0)
			slider.value:ClearAllPoints()
			slider.value:SetPoint("RIGHT", row.body, "RIGHT", -tail, 0)
			slider:Show()
			slider:Refresh()
			row.widget = slider
			right = right + slider.says + MENU.slider + MENU.gap
		end
		-- A choice row: its segments at the right end.
		-- (The last segment's words end where the level's values end: its plate goes MENU.seg past them.)
		local segments = plain and item.choice and MENU.Segments(row, item, max(MENU.pad, tail - MENU.seg)) or 0
		if segments > 0 then
			right = right + segments + MENU.gap
		else
			for _, seg in ipairs(row.segs) do seg:Hide() end
		end

		local need = textX + max(StringWidth(text), StringWidth(row.sub)) + right + (right > tail and MENU.gap or 0)
		if context then need = need + MENU.gap * 2 + StringWidth(row.context) end
		wide = max(wide, need)
		-- The words end before what is at the right.
		if not item.heading then text:SetPoint("RIGHT", -right, lift) end

		if row.on and not onY then onY = y end
		MenuRowLook(row)
		row:Show()
		y = y + height
		tallest = max(tallest, y)
	end
	for index = #items + 1, #m.rows do
		local row = m.rows[index]
		MENU.Release(row)
		row:Hide()
	end
	return tallest, wide * cols, onY
end

-- A row with its menu open (opts.row) is shown held down until the menu closes. One way for every kind of row:
--   a button made by UI.Press, UI.KeyPress or UI.Button wears its own pressed state (its look reads s.held)
--   a row lit by UI.RowLight wears its light pressed (light:Press)
--   any other frame gets the pressed fill behind its content: one texture, lent to the row while it is held
-- Regions listed in row.shySink (one anchor point each) move one unit down and right while such a frame is held,
-- as a pressed button's content does.
function MENU.Hold(row, on)
	local s = row.shyButton or row.shyPress
	local light = UI.rowLights[row]
	if s then
		s.held = on or nil
		if row.shyButton then KeyLook(row) else PressLook(row) end
		return
	elseif light then
		light:Press(on)
		return
	end
	local plate = MENU.plate
	if on and not (row.IsForbidden and row:IsForbidden()) then
		if not plate then
			plate = menu:CreateTexture(nil, "BACKGROUND", nil, 7)
			plate:SetColorTexture(1, 1, 1, 1)
			Theme.Tint(plate, C.pressed, 1)
			MENU.plate = plate
		end
		plate:SetParent(row)
		plate:SetDrawLayer("BACKGROUND", 7)
		plate:ClearAllPoints()
		plate:SetAllPoints(row)
		plate:Show()
	elseif plate then
		plate:Hide()
		plate:SetParent(menu)
		plate:ClearAllPoints()
	end
	local step = on and 1 or 0
	local was = MENU.sunk or 0
	if type(row.shySink) == "table" and step ~= was then
		for _, region in ipairs(row.shySink) do
			local point, to, toPoint, x, y = region:GetPoint(1)
			region:SetPoint(point, to, toPoint, x + step - was, y - step + was)
		end
		MENU.sunk = step
	end
end

-- Plays the short grow of a menu that hangs from a row: from MENU.grow toward the row (menu.towardX, menu.towardY,
-- set as it is placed) to its place, fading in. Played backwards, so it ends as the menu is placed.
function MENU.Grow()
	menu.growMove:SetOffset((menu.towardX or 0) * MENU.grow, (menu.towardY or 0) * MENU.grow)
	menu.grow:Play(true)
end

-- The row the open menu hangs from is `frame`, or holds it. For a hover: a row's own tooltip is not shown while
-- its menu is open.
function UI.MenuHolds(frame)
	local row = menu and menu:IsShown() and menu.held
	while row and frame do
		if frame == row then return true end
		frame = frame.GetParent and frame:GetParent() or nil
	end
	return false
end

-- A menu that belongs to a row (opts.row, opened by a right click) hangs beside the row: its near edge MENU.off
-- from the row's edge, its top level with the row's top. It is on the row's right while the screen has room
-- there, else on its left. With room on neither side (a row as wide as the screen) it is under the row, or above
-- it. It is raised or moved along only as far as the screen forces, and it never covers the row. Nothing here
-- reads the cursor, so a row always opens its menu in the same place. A tab of the accent fills the seam between
-- the row and the menu for as long as the menu is open. (The menu has the row's scale: the two measure alike.)
function MENU.Beside(row)
	local left, right, top, bottom = row:GetLeft(), row:GetRight(), row:GetTop(), row:GetBottom()
	if not (left and right and top and bottom) then return false end
	local toMenu = UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
	local screenWide, screenTall = UIParent:GetRight() * toMenu, UIParent:GetTop() * toMenu
	local wide, tall = menu:GetWidth(), menu:GetHeight()
	local need = wide + MENU.off + MENU.margin
	local tab = menu.tab
	tab:ClearAllPoints()
	menu.gap:Hide()
	if screenWide - right >= need or left >= need then
		local leftward = screenWide - right < need
		-- Raised until its foot is MENU.margin above the screen's foot, lowered until its top is that far under
		-- the screen's top.
		local lift = max(0, MENU.margin - (top - tall))
		lift = lift - max(0, top + lift - (screenTall - MENU.margin))
		menu.leftward = leftward
		menu.towardX, menu.towardY = leftward and 1 or -1, 0
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", row, leftward and "TOPLEFT" or "TOPRIGHT",
			leftward and -MENU.off or MENU.off, lift)
		-- The tab: from the row's edge over the menu's outline, as tall as the part of the row the menu is level with.
		local from, to = min(top, top + lift), max(bottom, top + lift - tall)
		tab:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", row, leftward and "TOPLEFT" or "TOPRIGHT", 0, from - top)
		tab:SetSize(MENU.off + MENU.edge, max(1, from - to))
		tab:SetShown(from > to)
		return true
	end
	local up = bottom - MENU.off - tall < MENU.margin and screenTall - top > bottom
	local shift = min(0, screenWide - MENU.margin - (left + wide))
	shift = shift + max(0, MENU.margin - (left + shift))
	menu.leftward = nil
	menu.towardX, menu.towardY = 0, up and -1 or 1
	menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", row, up and "TOPLEFT" or "BOTTOMLEFT", shift, up and MENU.off or -MENU.off)
	local from, to = max(left, left + shift), min(right, left + shift + wide)
	tab:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", row, up and "TOPLEFT" or "BOTTOMLEFT", from - left, 0)
	tab:SetSize(max(1, to - from), MENU.off + MENU.edge)
	tab:SetShown(to > from)
	return true
end

local function MenuPlace(opts)
	local at = opts.at or opts.row or menu.owner
	menu:SetScale(at:GetEffectiveScale() / UIParent:GetEffectiveScale())
	menu:ClearAllPoints()
	local side, right, center = opts.side or "below", opts.align == "RIGHT", opts.align == "CENTER"
	-- Above or below: the owner's corner on that side, or the middle of its edge.
	local function Corner(edge) return center and edge or edge .. (right and "RIGHT" or "LEFT") end
	local accent = menu.accent
	accent:ClearAllPoints()
	accent:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	accent:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	menu.tab:Hide()
	menu.leftward = nil
	if side == "cursor" and opts.row and MENU.Beside(opts.row) then return end
	if side == "cursor" then
		local x, y = GetCursorPosition()
		local scale = menu:GetEffectiveScale()
		x, y = x / scale, y / scale
		menu.gap:Hide()
		-- Over a row you right-clicked: hung from it, its top on the row's top, from where you clicked. It
		-- covers the row and moves with it. Past the screen's right edge it opens leftwards. (The menu wears
		-- the row's scale, so the two measure alike.)
		local left, top, right = at:GetLeft(), at:GetTop(), at:GetRight()
		local tall = at:GetHeight() or 0
		-- opts.clear: the menu never covers its owner (a thin bar). It opens under the owner at the cursor's x, or
		-- above it when there is no room under it.
		if opts.clear and left and top and tall > 0 then
			local up = top - tall - menu:GetHeight() < MENU.margin
			menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "TOPLEFT" or "BOTTOMLEFT", x - left, up and MENU.off or -MENU.off)
			return
		end
		-- Kept on the screen by its own measures: past the right edge it opens leftwards from the cursor, and
		-- without room under it for its whole height it is raised until its foot is MENU.margin above the screen's.
		local edge = UIParent:GetRight() * UIParent:GetEffectiveScale() / scale
		local leftward = x + menu:GetWidth() > edge - MENU.margin
		if left and top and right and tall > 0 and tall <= MENU.rowMost and x >= left and x <= right then
			local lift = max(0, MENU.margin - (top - menu:GetHeight()))
			menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", at, "TOPLEFT", x - left, lift)
			return
		end
		local lift = max(0, MENU.margin - (y - 2 - menu:GetHeight()))
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", leftward and x - 2 or x + 2, y - 2 + lift)
		return
	end
	local height, below = menu:GetHeight(), at:GetBottom() or 0
	if side == "below" and below < height + 6 and (at:GetTop() or 0) > below then side = "above" end
	-- join: the menu overlaps the button's outline and the stretch between them is covered (menu.gap),
	-- so button and menu read as one piece. Otherwise it sits 3 units clear.
	local join = opts.join and not right and not center
	-- from: flush with the part it drops from, a tab of the accent on its edge under that part (where it opened).
	-- A menu dropped from its row (opts.row) hangs from the row the same way.
	local from = side ~= "right" and (opts.from or (not opts.join and opts.row)) or nil
	local lap, clear = join and MENU.edge or (from and 0 or -3), join and -1 or 0
	local gap, tab = menu.gap, menu.tab
	gap:SetShown(join == true)
	gap:ClearAllPoints()
	tab:SetShown(from ~= nil)
	tab:ClearAllPoints()
	if from then
		local edge = side == "above" and "BOTTOM" or "TOP"
		local onIt = side == "above" and "TOP" or "BOTTOM"
		local y = side == "above" and -lap or lap
		tab:SetHeight(MENU.tab)
		tab:SetPoint(edge .. "LEFT", from, onIt .. "LEFT", 0, y)
		tab:SetPoint(edge .. "RIGHT", from, onIt .. "RIGHT", 0, y)
	end
	-- (The way back to what it opened on, for the grow of a menu dropped from its row.)
	menu.towardX, menu.towardY = side == "right" and -1 or 0, (side == "above" and -1) or (side == "right" and 0) or 1
	if side == "right" then
		-- Down from the owner's top, or up from its bottom when it is low on the screen.
		local up = below < height
		menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "BOTTOMRIGHT" or "TOPRIGHT", -lap, up and clear or -clear)
		gap:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", 0, up and 2 or -2)
		gap:SetSize(MENU.edge, at:GetHeight() - 2)
	elseif side == "above" then
		menu:SetPoint(Corner("BOTTOM"), at, Corner("TOP"), clear, -lap)
		gap:SetPoint("BOTTOMLEFT", 2, 0)
		gap:SetSize(at:GetWidth() - 2, MENU.edge)
		-- Joined, the accent line runs through into the button's own.
		if join then accent:SetPoint("BOTTOMLEFT", MENU.edge, 0) end
	else
		menu:SetPoint(Corner("TOP"), at, Corner("BOTTOM"), clear, lap)
		gap:SetPoint("TOPLEFT", 2, 0)
		gap:SetSize(at:GetWidth() - 2, MENU.edge)
		if join then accent:SetPoint("TOPLEFT", MENU.edge, 0) end
	end
end

-- A press on something that can be clicked and dragged: one rule for the whole family. From the left button going
-- down the press is undecided. It is a drag once the mouse is UI.MOTION.pull screen pixels from where it was
-- pressed (across plus up), and it stays a drag until the button is let go, however the drag ends: no click counts
-- for it. A press that never went that far is a click.
--   UI.Pull.Down(widget)           the left button went down on it (from its OnMouseDown). One press may be told by
--                                  more than one widget in its frame (a header, then its window): each is part of
--                                  the same press
--   UI.Pull.Dragged(widget)        true from the frame its press became a drag until the frame after the button is
--                                  let go. A click handler asks it first and does nothing while it is true
--   UI.Pull.Held()                 the first widget of the press now, decided or not; nil once the button is up
--   UI.Pull.Far(x0, y0, x, y)      whether the mouse at x, y is a drag's distance from a press at x0, y0
--   UI.Pull.On(fn)                 fn(widget, x, y) runs once for each widget of a press as it becomes a drag (x, y:
--                                  where it was pressed, screen pixels)
-- Cost: nothing runs while no button is down. While one is, one cursor read a frame until the press is decided,
-- then one look at the button a frame until it is let go. Nothing is made for a press.
do
	local P = { frame = CreateFrame("Frame") }
	UI.Pull = P
	-- The press now: its widgets (n of them), where and when it was pressed, whether it is a drag, whether the
	-- button is up.
	local now = { n = 0, x = 0, y = 0, at = 0, drag = false, up = false }
	local heard = {}
	local abs = math.abs

	function P.Far(x0, y0, x, y)
		return abs(x - x0) + abs(y - y0) >= UI.MOTION.pull
	end

	local function Tell(widget)
		for i = 1, #heard do
			local ok, err = pcall(heard[i], widget, now.x, now.y)
			if not ok then geterrorhandler()(err) end
		end
	end

	-- Looks at the mouse once, while the press is undecided: a drag's distance away, it is a drag from now on. Its
	-- widgets are told only while the button is still held: nothing is carried once it is let go.
	local function Decide()
		local x, y = GetCursorPosition()
		if not P.Far(now.x, now.y, x, y) then return end
		now.drag = true
		if now.up or not IsMouseButtonDown("LeftButton") then return end
		for i = 1, now.n do Tell(now[i]) end
	end

	local function Step()
		if now.n == 0 then return false end
		if not IsMouseButtonDown("LeftButton") then
			-- (Kept one frame past the release: the click that comes with it still sees the drag.)
			if now.up then
				for i = 1, now.n do now[i] = nil end
				now.n, now.drag, now.up = 0, false, false
				return false
			end
			now.up = true
			return true
		end
		if not now.drag then Decide() end
		return true
	end
	local driver = Shy.Driver(P.frame, "ui: a press, click or drag", Step)

	local function Has(widget)
		for i = 1, now.n do
			if now[i] == widget then return true end
		end
		return false
	end

	function P.Down(widget)
		-- (Another widget told in the same frame as the press, before it is decided: the same press. A widget told
		-- again is a new press: one press reaches a widget once.)
		local at = GetTime()
		if now.n > 0 and not now.up and not now.drag and now.at == at and not Has(widget) then
			now.n = now.n + 1
			now[now.n] = widget
			return
		end
		for i = 1, now.n do now[i] = nil end
		now.n, now[1], now.drag, now.up, now.at = 1, widget, false, false, at
		now.x, now.y = GetCursorPosition()
		driver:Wake()
	end
	function P.Dragged(widget)
		if widget == nil or not Has(widget) then return false end
		-- (Asked before a frame looked: a press that went a drag's distance is no click either.)
		if not now.drag and not now.up then Decide() end
		return now.drag
	end
	function P.Held() return not now.up and now[1] or nil end
	function P.On(fn) heard[#heard + 1] = fn end
end

-- Secure overlays: protected actions (raid markers, pings, an item used on another) are blocked from addon
-- code even on a hardware click, but work from the game's SecureActionButton. A pool of those lies over our
-- own widgets to take the click:
--   local over = UI.SecureOver(prefix, opts)   -- prefix names the buttons (prefix .. n)
--   over:Lay(widget, attrs, area)   a button over widget, set to attrs (the button's attributes; another table
--                                   sets them afresh). area: a frame the widget must lie wholly inside (a list
--                                   that scrolls), or nil. The button, or nil (in a fight, out of the area)
--   over:Done()                     after a round of Lays: puts away the buttons not laid in it
--   over:Clear()                    puts them all away
--   over:Shown()                    the buttons on the screen
--   over:Under(widget, area)        the one button of a pool made with `hover`, over the widget the mouse is on:
--                                   called from the widget's OnEnter, so nothing has to be laid again as a list
--                                   scrolls or a window moves
-- opts: strata, level (where they stand; else just over the widget), click(widget, button, b) once a click
-- is done (sounds and what follows it), again() when a fight ends (lay them again), hover(widget) -> the
-- attributes a button under the mouse has on that widget now, or nil for none (another table when they change).
-- Such a button leaves with the mouse, and at once when its widget moves, goes or answers another table: it
-- never stands on a row with another row's attributes. The widget is told the mouse came and went as before.
-- While a mouse button is down it stays where it is, its attributes taken off once they no longer fit: the game
-- lets a dragged thing go on what the mouse is over only while the button it was dragged from still stands.
-- It acts as the mouse button is let go. A widget that can be dragged tells its presses to UI.Pull: once one is a
-- drag the button over it is spent, and neither its action nor opts.click follows.
--
-- The buttons are children of UIParent placed by coordinates, never parented or anchored to the widget:
-- anything a protected frame is anchored to becomes protected, and our windows must stay free to move and
-- hide in a fight. They are made, placed and hidden only out of combat, and hidden at PLAYER_REGEN_DISABLED
-- (which fires just before lockdown); the widgets under them then do nothing until the fight is over.
--
-- Picking a thing up, or letting it go on something, can be theirs too. The cursor changing makes the game show or
-- hide the action bars' empty buttons inside that very call, and a call of ours can leave the bars' own state
-- tainted until a reload: in a fight the game is then kept from its own bars. A drag from a button laid with
-- these attributes, or something let go on it, is the game's secure code's. It is a layer over a widget that
-- still works by itself (these buttons are away in a fight, and a click on one picks nothing up):
--   pick = kind, pick1, pick2   what a drag from it picks up
--   drop = kind, drop1, drop2   what is done with a thing let go on it
-- kind and its values as the game's secure handlers take them: "bagslot" (bag, slot), "bag" (inventory slot),
-- "inventory" (slot), "item" (id), "spell" (id), "macro" (index), "merchant" (index), "petaction" (index),
-- "action" (slot). With something already held, each puts it down there, as the game's own call does.
--   UI.SecurePick(button)       a protected button of an addon's own picks up and takes by those attributes too
do
	local pools = {}
	local Over = {}
	Over.__index = Over

	local PICK = {
		header = nil,   -- the protected frame the snippets run against
		OnDragStart = [[ local kind = self:GetAttribute("pick") if kind then return kind, self:GetAttribute("pick1"), self:GetAttribute("pick2") end ]],
		OnReceiveDrag = [[ local kind = self:GetAttribute("drop") if kind then return kind, self:GetAttribute("drop1"), self:GetAttribute("drop2") end ]],
	}
	local picking = setmetatable({}, { __mode = "k" })   -- button -> true: wrapped

	-- Once a button, out of a fight (it is protected). A script of its own for either is kept: it runs when the
	-- attribute for it is unset.
	function UI.SecurePick(button)
		if picking[button] then return end
		picking[button] = true
		PICK.header = PICK.header or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
		for _, script in ipairs({ "OnDragStart", "OnReceiveDrag" }) do
			SecureHandlerWrapScript(button, script, PICK.header, PICK[script])
		end
	end

	local function Away(b)
		b:Hide()
		b.widget, b.attrs, b.left, b.foot, b.out, b.spent = nil, nil, nil, nil, nil, nil
		if b.at then b.at.x = nil end   -- (placed again when next laid)
	end

	-- One that no longer fits its widget with the mouse still down: it does nothing more, and stays for the drag.
	local function Spend(b)
		if b.spent then return end
		b.spent = true
		for key in pairs(b.set) do b:SetAttribute(key, nil) end
		wipe(b.set)
	end

	-- A button under the mouse whose widget moved under it (a list scrolled, a window dragged), went, or now
	-- answers other attributes (the list filled again), or which the mouse left: away, once no mouse button is down.
	local Stays = Shy.Clocked("frame: a secure button under the mouse", function(b)
		local widget = b.widget
		if not widget or InCombatLockdown() then return end
		if not widget:IsVisible() then return Away(b) end
		local left, foot = widget:GetLeft(), widget:GetBottom()
		local stale = b.spent or issecretvalue(left) or issecretvalue(foot) or left ~= b.left or foot ~= b.foot
			or b.pool.opts.hover(widget) ~= b.attrs
		if not (stale or b.out) then return end
		if not IsMouseButtonDown() then
			Away(b)
		elseif stale then
			Spend(b)
		end
	end)

	local function Button(pool, index)
		local b = pool.buttons[index]
		if b then return b end
		b = CreateFrame("Button", pool.prefix .. index, UIParent, "SecureActionButtonTemplate")
		b:RegisterForClicks("AnyUp", "AnyDown")
		-- It acts when the button is let go, never as it goes down (SecureActionButton_ShouldUseOnKeyDown): a press
		-- on a widget that can be dragged is a click only once it ends without a drag (UI.Pull).
		b:SetAttribute("useOnKeyDown", false)
		b:Hide()
		b.set, b.pool = {}, pool
		-- Hover and press go to the widget under it, for its look. The press goes with its mouse button.
		local function Tell(script)
			return function(self, ...)
				local widget = self.widget
				local fn = widget and widget:GetScript(script)
				if fn then fn(widget, ...) end
			end
		end
		local came, went = Tell("OnEnter"), Tell("OnLeave")
		if pool.opts.hover then
			-- (Left: put away by Stays, at once unless a drag from it is still on its way.)
			b:SetScript("OnEnter", function(self)
				self.out = nil
				came(self)
			end)
			b:SetScript("OnLeave", function(self)
				went(self)
				self.out = true
			end)
			b:SetScript("OnUpdate", Stays)
		else
			b:SetScript("OnEnter", came)
			b:SetScript("OnLeave", went)
		end
		b:HookScript("OnMouseDown", Tell("OnMouseDown"))
		b:HookScript("OnMouseUp", Tell("OnMouseUp"))
		b:SetScript("PostClick", function(self, button, down)
			if down or not pool.opts.click or UI.Pull.Dragged(self.widget) then return end
			pool.opts.click(self.widget, button, self)
		end)
		UI.SecurePick(b)
		pool.buttons[index] = b
		return b
	end

	function Over:Lay(widget, attrs, area)
		-- (None over a widget whose press is a drag: its release must find nothing to click.)
		if InCombatLockdown() or UI.Pull.Dragged(widget) then return end
		local left, foot, width, height = widget:GetLeft(), widget:GetBottom(), widget:GetWidth(), widget:GetHeight()
		if not (left and foot) then return end
		if area then
			local top, bottom = area:GetTop(), area:GetBottom()
			-- Not over a widget scrolled out of view.
			if not (top and bottom and foot >= bottom - 1 and foot + height <= top + 1) then return end
		end
		self.used = self.used + 1
		local b = Button(self, self.used)
		if b.attrs ~= attrs or b.spent then
			for key in pairs(b.set) do b:SetAttribute(key, nil) end
			wipe(b.set)
			for key, value in pairs(attrs) do
				b:SetAttribute(key, value)
				b.set[key] = true
			end
			-- (Only one that picks something up takes a drag: on the rest a press that slips is still a click.)
			if attrs.pick then b:RegisterForDrag("LeftButton") else b:RegisterForDrag() end
			b.attrs = attrs
		end
		b.widget, b.left, b.foot, b.out, b.spent = widget, left, foot, nil, nil
		local scale = widget:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local strata = self.opts.strata or widget:GetFrameStrata()
		local level = self.opts.level or (widget:GetFrameLevel() + 10)
		-- (Placed again only when it stands elsewhere, to a tenth of a unit.)
		local at = b.at
		if not at then
			at = {}
			b.at = at
		end
		local x, y = floor(left * scale * 10 + 0.5), floor(foot * scale * 10 + 0.5)
		local w, h = floor(width * scale * 10 + 0.5), floor(height * scale * 10 + 0.5)
		if at.x ~= x or at.y ~= y or at.w ~= w or at.h ~= h or at.strata ~= strata or at.level ~= level then
			at.x, at.y, at.w, at.h, at.strata, at.level = x, y, w, h, strata, level
			b:SetFrameStrata(strata)
			b:SetFrameLevel(level)
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, foot * scale)
			b:SetSize(width * scale, height * scale)
		end
		b:Show()
		return b
	end

	function Over:Done()
		if InCombatLockdown() then return end
		for index = self.used + 1, #self.buttons do Away(self.buttons[index]) end
		self.used = 0
	end

	function Over:Clear()
		self.used = 0
		self:Done()
	end

	function Over:Under(widget, area)
		local attrs = self.opts.hover(widget)
		local b = attrs and self:Lay(widget, attrs, area) or nil
		if b or not IsMouseButtonDown() then
			self:Done()
		else
			-- (A drag from the one that stands is still on its way: Stays puts it away when the mouse is let go.)
			self.used = 0
			for _, other in ipairs(self.buttons) do other.out = true end
		end
		return b
	end

	function Over:Shown()
		local shown = {}
		for _, b in ipairs(self.buttons) do
			if b:IsShown() then shown[#shown + 1] = b end
		end
		return shown
	end

	function UI.SecureOver(prefix, opts)
		local pool = setmetatable({ prefix = prefix, opts = opts or {}, buttons = {}, used = 0 }, Over)
		pools[#pools + 1] = pool
		return pool
	end

	-- A press on a widget became a drag: the button over it does nothing more, wherever the mouse is let go.
	UI.Pull.On(function(widget)
		if InCombatLockdown() then return end
		for _, pool in ipairs(pools) do
			for _, b in ipairs(pool.buttons) do
				if b.widget == widget and b:IsShown() then Spend(b) end
			end
		end
	end)

	-- Put away while it is still allowed; laid again once the fight is over.
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:SetScript("OnEvent", function(_, event)
		for _, pool in ipairs(pools) do
			if event == "PLAYER_REGEN_DISABLED" then
				pool.used = 0
				-- (One already away is left be: nothing protected is touched that needn't be.)
				for _, b in ipairs(pool.buttons) do
					if b:IsShown() then Away(b) end
				end
			elseif pool.opts.again then
				pool.opts.again()
			end
		end
	end)
end

-- Secure rows: a menu item may carry the attributes of a secure button laid over its row:
--   secure = { type = "raidtarget", action = "set", marker = 8, unit = "target" }
--   secure = { type = "macro", macrotext = "/ping [@target] 1" }
-- Such rows do nothing in a fight until the menu is opened again after it.
local secureRows = UI.SecureOver("ShyMenuSecureRow", {
	strata = "FULLSCREEN_DIALOG", level = 200,   -- above the menu's rows
	click = function(row)
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		local item = row and row.item
		-- What a secure row does of its own, after the game's action (a tell menu remembering the chat picked).
		if item and item.after then item.after(item, menu and menu.owner) end
		if not (item and item.keep) then UI.CloseMenu() end
	end,
})

-- Lays a secure button over every visible secure row, at the row's current position.
local function PlaceSecureRows()
	if InCombatLockdown() or not (menu and menu:IsShown()) then return end
	-- Only a level that has secure rows (m.secures, counted as it is laid out) is walked. With none in any level,
	-- this frame and the last, there is nothing to lay or to put away.
	local any = false
	local m = menu
	while m and m:IsShown() do
		if (m.secures or 0) > 0 then
			any = true
			for _, row in ipairs(m.rows) do
				local item = row:IsShown() and row.item
				local secure = item and not item.disabled and item.secure
				if secure then secureRows:Lay(row, secure, m.area) end
			end
		end
		m = m.child
	end
	if any or MENU.secured then secureRows:Done() end
	MENU.secured = any
end

-- The secure buttons currently shown.
function UI.MenuSecureRows()
	return secureRows:Shown()
end

-- A menu's housing, the one every menu wears (ours, and the game's own as ShySkin dresses them): a black
-- outline, a steel one inside it, the panel's fill inside that, the dark rail down the left of the fill (for the
-- rows' icons and checks; its width the caller's) with a rule along it, and the accent line, the menu's only
-- accent color, which the caller stands (down the left edge, inside the outline). Textures on `f`'s BACKGROUND
-- layer, painted by the theme. UI.MENU_ROW is a row's measures, for laying one out as ours are.
--   local parts = UI.MenuHousing(f)   -- fill, steel, inside, rail, railRule, accent
-- (rail: the rail's width; railIcons: its width in a menu whose rows wear pictures, `icon` across.)
UI.MENU_ROW = { edge = MENU.edge, pad = MENU.pad, rail = MENU.rail, railIcons = math.max(MENU.rail, MENU.icon + 10),
	inset = MENU.inset, gap = MENU.gap, check = MENU.check, icon = MENU.icon, row = MENU.row, rule = MENU.rule }

function UI.MenuHousing(f)
	local parts = {}
	parts.fill = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	parts.fill:SetAllPoints()
	parts.fill:SetColorTexture(0, 0, 0, 1)
	parts.steel = f:CreateTexture(nil, "BACKGROUND", nil, -7)
	parts.steel:SetPoint("TOPLEFT", 1, -1)
	parts.steel:SetPoint("BOTTOMRIGHT", -1, 1)
	Theme.Paint(parts.steel, Theme.skin.metal, 0.6)
	parts.inside = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	parts.inside:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	parts.inside:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge)
	Theme.Paint(parts.inside, C.panel, 1)
	parts.rail = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	parts.rail:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	parts.rail:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	parts.rail:SetWidth(MENU.rail)
	parts.rail:SetColorTexture(0, 0, 0, 0.38)
	parts.railRule = f:CreateTexture(nil, "BACKGROUND", nil, -4)
	parts.railRule:SetPoint("TOPLEFT", parts.rail, "TOPRIGHT", -1, 0)
	parts.railRule:SetPoint("BOTTOMLEFT", parts.rail, "BOTTOMRIGHT", -1, 0)
	parts.railRule:SetWidth(1)
	Theme.Paint(parts.railRule, C.border, 1)
	parts.accent = f:CreateTexture(nil, "BACKGROUND", nil, -1)
	parts.accent:SetWidth(2)
	Theme.Paint(parts.accent, Theme.Accent)
	return parts
end

-- A menu's divider, the one every menu draws (ours, and the game's own as ShySkin dresses them): a groove, a dark pixel
-- over a lit one, on the screen's pixels, along the middle of a row from `left` in to its right end. The lit one is in
-- the text's color, so it shows on any panel the words read on.
--   local rule = UI.MenuRule(parent)   rule:Lay(row, left, per)   (per: pixels a unit there; nil: the row's own now)
--   rule:SetShown(on)   rule:Hide()
do
local Rule = {}
Rule.__index = Rule
-- (`right`: how far inside the row's right end the rule stops. None: at the end.)
function Rule:Lay(row, left, per, right)
	per = per or UI.Per(row)
	right = right or 0
	local pixel = per and 1 / per or 1
	local dark, lit = self.dark, self.lit
	dark:ClearAllPoints()
	dark:SetPoint("BOTTOMLEFT", row, "LEFT", left, 0)
	dark:SetPoint("BOTTOMRIGHT", row, "RIGHT", -right, 0)
	dark:SetHeight(pixel)
	lit:ClearAllPoints()
	lit:SetPoint("TOPLEFT", row, "LEFT", left, 0)
	lit:SetPoint("TOPRIGHT", row, "RIGHT", -right, 0)
	lit:SetHeight(pixel)
end
function Rule:SetShown(on)
	self.dark:SetShown(on)
	self.lit:SetShown(on)
end
function Rule:Hide() self:SetShown(false) end
function UI.MenuRule(parent)
	local rule = setmetatable({ dark = parent:CreateTexture(nil, "ARTWORK"), lit = parent:CreateTexture(nil, "ARTWORK") }, Rule)
	rule.dark:SetColorTexture(0, 0, 0, 0.6)
	Theme.Paint(rule.lit, C.text, 0.16)
	for _, line in ipairs({ rule.dark, rule.lit }) do
		line:SetSnapToPixelGrid(true)
		line:SetTexelSnappingBias(0)
	end
	return rule
end
end

-- A divider between two things side by side on one line (the info bar's plugins), in the look's own make: its
-- `divider` (UI.LookKind), else the family's groove (the menu's rule stood on end). Each of its lines is a whole
-- pixel wide and fades out toward both ends, so it rises out of the ground and sinks back into it: never a stub.
--   local d = UI.Divider(parent)   d:Dress(look)   d:Lay(x, tall)   d:SetShown(on)   d:Hide()
-- (x: its middle from the parent's left; tall: the parent's height it stands in. Dressed again on a theme change.)
-- A look's `divider`:
--   lines   { { at, color, alpha }, ... }: at, whole pixels from its middle (-1, 0, 1); color { r, g, b }, a function
--           returning r, g, b, or a name: "accent" (yours), "text", "metal" (the look's own), "dark", "light"
--   tall    its share of the height (UI.DIVIDER.tall); fade: the share at each end that fades (UI.DIVIDER.fade)
--   dash    { on, off } in pixels: a row of stitches, each as bright as the line would be where it stands
--   local d = UI.Divider(parent, tone)   -- one that stands on no panel (a drag handle's strips, over the world)
-- With a `tone` (a color as above) the look's lines that are not "dark" are drawn in that color at UI.DIVIDER.tone,
-- so they read on any ground. The dark lines stay as the look has them. A look with only dark lines has all of them
-- in the tone.
UI.DIVIDER = { tall = 0.62, fade = 0.4, tone = 0.9, groove = { lines = { { 0, "dark", 0.55 }, { 1, "text", 0.16 } } } }
do
local Divider = {}
Divider.__index = Divider

local function Color(name, look)
	if type(name) == "function" then return name() end
	if type(name) == "table" then return name[1], name[2], name[3] end
	if name == "accent" then return Theme.Accent() end
	if name == "metal" then
		local m = UI.LookMetal(look) or Theme.skin.metal
		return m[1], m[2], m[3]
	end
	if name == "dark" then return 0, 0, 0 end
	if name == "light" then return 1, 1, 1 end
	return C.text[1], C.text[2], C.text[3]
end

-- How bright it is a share s down its height: full in the middle, easing to nothing at its ends.
local function Fade(s, fade)
	local edge = math.min(s, 1 - s)
	if fade <= 0 or edge >= fade then return 1 end
	local k = math.max(0, edge / fade)
	return k * k * (3 - 2 * k)
end

-- (Its shades kept in place: dressed again in what it wears already, it isn't laid again.)
function Divider:Dress(look)
	look = look or Theme.Look()
	local spec = UI.LookSays("divider", look) or UI.DIVIDER.groove
	local shades = self.shades or {}
	local changed = self.spec ~= spec or self.shades == nil
	self.spec, self.shades = spec, shades
	local n = #spec.lines
	-- (A toned divider: `light` is true if the look has a line that is not dark.)
	local tone, light = self.tone, false
	if tone then
		for i = 1, n do
			if spec.lines[i][2] ~= "dark" then light = true end
		end
	end
	for i = 1, n do
		local line = spec.lines[i]
		local name, a = line[2], line[3] or 1
		if tone and (name ~= "dark" or not light) then name, a = tone, UI.DIVIDER.tone end
		local r, g, b = Color(name, look)
		local s = shades[i]
		if not s then
			s = {}
			shades[i] = s
		end
		if s[1] ~= r or s[2] ~= g or s[3] ~= b or s[4] ~= a then
			s[1], s[2], s[3], s[4] = r, g, b, a
			changed = true
		end
	end
	for i = n + 1, #shades do shades[i] = nil end
	if changed then self.laidAt = nil end
	if self.x then self:Lay(self.x, self.tall) end
end

local function Piece(self, used)
	local t = self.pool[used]
	if not t then
		t = self.parent:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		self.pool[used] = t
	end
	return t
end

-- One stretch of a line: from `top` down `h` in a divider `high` tall, its alpha a0 at its top and a1 at its foot.
-- Its two colors are the divider's own, set again in place.
local function Put(self, cx, top, h, shade, a0, a1, high, pixel)
	if h <= 0 then return end
	local used = self.used + 1
	self.used = used
	local t = Piece(self, used)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", self.parent, "LEFT", cx, high / 2 - top)
	t:SetSize(pixel, h)
	local r, g, b, a = shade[1], shade[2], shade[3], shade[4]
	local foot, head = self.foot, self.head
	if not foot then
		foot, head = CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0)
		self.foot, self.head = foot, head
	end
	-- (A color's four fields, as ColorMixin:SetRGBA writes them.)
	foot.r, foot.g, foot.b, foot.a = r, g, b, a * a1
	head.r, head.g, head.b, head.a = r, g, b, a * a0
	-- (A vertical gradient runs from its foot, the first color, to its top.)
	t:SetGradient("VERTICAL", foot, head)
	t:SetShown(self.shown ~= false)
end

-- (Laid again where it was, at the size and scale it was, in the same shades: nothing is set.)
function Divider:Lay(x, tall)
	self.x, self.tall = x, tall
	if not self.spec then return self:Dress() end
	local spec, per = self.spec, UI.Per(self.parent)
	local at = self.laidAt
	if at and at[1] == x and at[2] == tall and at[3] == per then return end
	if not at then
		at = {}
		self.laidAt = at
	end
	at[1], at[2], at[3] = x, tall, per
	local pixel = (per and per > 0) and 1 / per or 1
	local high = math.floor(tall * (spec.tall or UI.DIVIDER.tall) / pixel + 0.5) * pixel
	local fade = spec.fade or UI.DIVIDER.fade
	local mid = math.floor(x / pixel + 0.5) * pixel
	self.used = 0
	for i, line in ipairs(spec.lines) do
		local cx, shade = mid + (line[1] or 0) * pixel, self.shades[i]
		if spec.dash then
			local on, off = spec.dash[1] * pixel, spec.dash[2] * pixel
			local count = math.max(1, math.floor((high + off) / (on + off)))
			local top = (high - (count * on + (count - 1) * off)) / 2
			for n = 0, count - 1 do
				local y = top + n * (on + off)
				local a = Fade((y + on / 2) / high, fade)
				Put(self, cx, y, on, shade, a, a, high, pixel)
			end
		else
			local ends = math.floor(high * fade / pixel + 0.5) * pixel
			Put(self, cx, 0, ends, shade, 0, 1, high, pixel)
			Put(self, cx, ends, high - 2 * ends, shade, 1, 1, high, pixel)
			Put(self, cx, high - ends, ends, shade, 1, 0, high, pixel)
		end
	end
	for n = self.used + 1, #self.pool do self.pool[n]:Hide() end
end

function Divider:SetShown(on)
	self.shown = on and true or false
	for n = 1, self.used or 0 do self.pool[n]:SetShown(self.shown) end
end
function Divider:Hide() self:SetShown(false) end

function UI.Divider(parent, tone)
	return setmetatable({ parent = parent, pool = {}, tone = tone }, Divider)
end
end

-- The menu, or a flyout of `parent` (a level of it).
local function MenuBuild(parent)
	local f = CreateFrame("Frame", nil, UIParent)
	f.parent = parent
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetClampedToScreen(true)
	-- Keep a margin from the screen's edge, so the menu's outline is visible all round and a scrolling list's
	-- half row at the foot doesn't look cut off by the screen.
	f:SetClampRectInsets(-MENU.margin, MENU.margin, MENU.margin, -MENU.margin)
	f:EnableMouse(true)   -- so a click between rows doesn't fall through
	f:SetIgnoreParentAlpha(true)   -- just asked for: solid over a faded or quiet screen
	f:Hide()
	-- The housing (UI.MenuHousing): its rail as wide as the rows' pictures need (Fill).
	local parts = UI.MenuHousing(f)
	f.accent, f.rail, f.railRule = parts.accent, parts.rail, parts.railRule
	-- Covers the outline where the menu joins its button (MenuPlace).
	f.gap = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	Theme.Paint(f.gap, C.panel, 1)
	-- The tab on its edge under the part it drops from (opts.from), over the outline.
	f.tab = f:CreateTexture(nil, "BORDER")
	f.tab:SetHeight(MENU.tab)
	f.tab:SetSnapToPixelGrid(true)
	f.tab:SetTexelSnappingBias(0)
	Theme.Paint(f.tab, Theme.Accent)
	f.tab:Hide()
	f.area = UI.ScrollArea(f, 100, 100)
	f.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1)
	Theme.Paint(f.area.thumb, Theme.skin.metal, 0.75)
	f.rows = {}
	-- The header block (MENU.Header) and the foot are bands as dark as the rail: with the rail they frame the rows
	-- on three sides. The bands are the level's own textures, under the accent line at its left edge. What is
	-- written on the header is on a frame of its own, with the accent's line along its foot, fading to the right.
	f.headBand = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	f.headBand:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	f.headBand:SetPoint("TOPRIGHT", -MENU.edge, -MENU.edge)
	f.headBand:SetColorTexture(0, 0, 0, MENU.dark)
	f.headBand:Hide()
	-- The accent over the band, strongest at the left and gone at the right: the wash a row wears under the
	-- mouse, here at rest, so the block reads as the lit top of the menu.
	f.headWash = f:CreateTexture(nil, "BACKGROUND", nil, -4)
	f.headWash:SetAllPoints(f.headBand)
	f.headWash:SetColorTexture(1, 1, 1, 1)
	f.headWash:Hide()
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	head:SetPoint("TOPRIGHT", -MENU.edge, -MENU.edge)
	head:Hide()
	head.level, head.body, head.art = f, head, {}
	-- The name wears the theme's font, as a window's title does (it also renders the game's localized names).
	head.text = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.text:SetWordWrap(false)
	head.sub = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	head.value = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.value:SetJustifyH("RIGHT")
	head.value:SetWordWrap(false)
	head.context = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { justify = "RIGHT", wrap = false })
	head.line = head:CreateTexture(nil, "ARTWORK")
	head.line:SetPoint("BOTTOMLEFT")
	head.line:SetPoint("BOTTOMRIGHT")
	head.line:SetHeight(1)
	head.line:SetColorTexture(1, 1, 1, 1)
	f.head = head
	f.footBand = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	f.footBand:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	f.footBand:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge)
	f.footBand:SetColorTexture(0, 0, 0, MENU.dark)
	f.footBand:Hide()
	f.footRule = f:CreateTexture(nil, "ARTWORK")
	f.footRule:SetHeight(1)
	Theme.Paint(f.footRule, C.border, UI.RULE.line)
	f.footLeft = UI.Words(f, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	f.foot = UI.Words(f, UI.TYPE.detail, C.text, { justify = "RIGHT" })
	f.fade = f:CreateAnimationGroup()
	local alpha = f.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(0)
	alpha:SetToAlpha(1)
	alpha:SetDuration(MENU.fade)
	-- A menu that hangs from a row grows out of the row's edge as it fades in. The group is played backwards: it
	-- starts faded out and MENU.grow toward the row, and ends where the menu is placed (MENU.Grow sets the way).
	if not parent then
		f.grow = f:CreateAnimationGroup()
		local out = f.grow:CreateAnimation("Alpha")
		out:SetFromAlpha(1)
		out:SetToAlpha(0)
		out:SetDuration(MENU.fade)
		f.growMove = f.grow:CreateAnimation("Translation")
		f.growMove:SetDuration(MENU.fade)
	end

	-- Lays the level out from its list: the header block, the rows, the foot. Returns how many things it shows,
	-- the height of the rows in view, their whole height, and the y of the first row that is on.
	function f:Fill()
		local owner, opts = self.owner, self.opts
		local items = self.source
		if type(items) == "function" then items = items(owner) end
		self.list = items
		local flow, title, tools = MENU.Flow(self, items)
		local foot, total = opts.foot, nil
		if type(foot) == "function" then foot, total = foot(owner) end
		-- The foot: a strip that holds the tools, or the list's own foot line (opts.foot), or none.
		local footTall = (#tools > 0 and MENU.strip) or (foot and MENU.foot) or 0
		local headTall = MENU.HeadTall(self, title)
		self.headTall, self.footTall, self.footText = headTall, footTall, foot
		-- The screen's height in the menu's own units, and what of the menu is not rows.
		local at = opts.at or opts.row or owner
		local scale = at and at.GetEffectiveScale and at:GetEffectiveScale() or 0
		local screen = scale > 0 and UIParent:GetHeight() * UIParent:GetEffectiveScale() / scale or nil
		local around = 2 * MENU.margin + MENU.edge * 2 + 2 + headTall + footTall
		local height, wide, onY = MenuRows(self, flow, opts)
		local headWide = MENU.Header(self, title, #tools > 0)
		-- The rail runs from under the header to the foot. A level with nothing to put on it has none.
		local rail = self.railWidth
		self.rail:ClearAllPoints()
		self.rail:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - headTall)
		self.rail:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge + footTall)
		self.rail:SetWidth(max(rail, 1))
		self.rail:SetShown(rail > 0)
		self.railRule:SetShown(rail > 0)
		local toolsWide = MENU.Tools(self, tools)
		-- The foot's words at the left are the name of the tool under the mouse, else what the foot says at rest.
		-- The menu is wide enough for the longest of them, so no tool's name is ever cut.
		local saysWide = 0
		for _, tool in ipairs(tools) do
			self.footLeft:SetText(tool.text or "")
			saysWide = max(saysWide, StringWidth(self.footLeft))
		end
		MENU.Says(self)
		saysWide = max(saysWide, StringWidth(self.footLeft))
		self.foot:SetText(total or "")
		self.footRule:SetShown(footTall > 0)
		self.footBand:SetShown(footTall > 0)
		if footTall > 0 then
			wide = max(wide, (self.textX or MENU.inset) + MENU.inset + 12 + saysWide + StringWidth(self.foot) + toolsWide)
		end
		wide = max(wide, headWide)

		-- How tall a level may be, the same for every menu and flyout. Its list shows MENU.rows rows at most (rows
		-- of this level's height), and the whole level is never taller than MENU.share of the screen. A list that
		-- asks for a height of its own (SetScrollMode, opts.rows) has it, held to the screen. A list that fits is
		-- shown whole. A longer one scrolls: by the wheel, by its bar, and by the arrow keys, which bring the lit
		-- row into view. It shows whole rows and half of the next, so you see there is more, and its rows give up
		-- 8 to the bar: the width makes room for that.
		local asked = items.rows or opts.rows
		local rowTall = self.rowTall or MENU.row
		local most = (asked or MENU.rows) * rowTall
		if screen then most = min(most, (asked and screen or screen * MENU.share) - around) end
		local view = height
		if height > most then view = max(3, floor(most / rowTall)) * rowTall - rowTall / 2 end
		local scrolls = height > view
		local cols = self.columns or 1
		local width = max(MENU.min, opts.width or 0, opts.fit and (owner:GetWidth() - MENU.edge * 2 + 2) or 0,
			min(MENU.max * cols, wide + (scrolls and 8 or 0)))
		self:SetSize(width + MENU.edge * 2, headTall + view + MENU.edge * 2 + 2 + footTall)
		self.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1 - headTall)
		self.area:SetSize(width, view)
		self.area.content:SetSize(width - (scrolls and 8 or 0), height)
		MENU.Spread(self, (width - (scrolls and 8 or 0)) / cols)
		if footTall > 0 then
			self.footBand:SetHeight(footTall)
			self.footRule:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge + footTall - 1)
			self.footRule:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge + footTall - 1)
			-- (The foot's words start at the rows' left edge.)
			self.footLeft:SetPoint("LEFT", self.footBand, "LEFT", self.textX or (MENU.edge + MENU.inset), 0)
			self.foot:SetPoint("RIGHT", self.footBand, "RIGHT", -MENU.tail, 0)
		end
		-- A face drawn for the first time can measure short as the rows are laid out ("Invite to gro..."). Once it
		-- is drawn, a row cut short lays the menu out again, once.
		if not self.again then C_Timer.After(0, function() self:Refit() end) end
		return #flow + #tools + (title and 1 or 0), view, height, onY
	end

	function f:Refit()
		if not self:IsShown() then return end
		local function Cut(holder)
			local cut = holder:IsShown() and holder.text:IsTruncated()
			return not issecretvalue(cut) and cut
		end
		local short = Cut(self.head)
		for _, row in ipairs(self.rows) do short = short or Cut(row) end
		if not short then return end
		self.again = true
		self:Fill()
		self.again = nil
		self.area:Update()
	end

	-- (The menu itself hears clicks for all its levels; a level going takes its flyouts with it.)
	f:SetScript("OnShow", function(self)
		if not self.parent then self:RegisterEvent("GLOBAL_MOUSE_DOWN") end
	end)
	f:SetScript("OnHide", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		Fly.Shut(self)
		if not self.parent then
			secureRows:Clear()
			-- The row it hung from is let go, whatever closed the menu.
			local held = self.held
			self.held = nil
			if held then MENU.Hold(held, false) end
		end
	end)
	f:SetScript("OnEvent", function(self, _, button)
		-- opts.keepOn: that button elsewhere doesn't close the menu (the right button turns the camera).
		if button ~= nil and self.opts.keepOn == button then return end
		-- A click on the owner is left to the owner, which toggles the menu. A menu at the cursor has no owner
		-- button. A menu that hangs from a row leaves a click on that row to the row.
		local row = self.opts.row
		local onOwner
		if row then
			onOwner = row:IsMouseOver()
		else
			onOwner = self.opts.side ~= "cursor" and self.owner:IsMouseOver()
		end
		if not Fly.Over(self) and not onOwner then UI.CloseMenu() end
	end)
	f:SetScript("OnUpdate", Shy.Clocked("ui: a menu open", function(self)
		if not self.parent then
			-- (The row it hangs from, or its owner, went out of sight: a list scrolled, a window closed.)
			if not (self.held or self.owner):IsVisible() then
				UI.CloseMenu()
				return
			end
			PlaceSecureRows()   -- every frame: the list may have scrolled or been refilled
		end
		Fly.Intent(self)
		MENU.Drain(self)
	end))
	return f
end

-- Flyouts. A row with entries of its own opens them in a menu beside it as the mouse comes onto it. That menu
-- stays while the mouse is on its way to it, across other rows on the way. A row the mouse comes onto any other
-- way takes over at once (Fly.Intent). The mouse leaving the menu leaves it all open; a
-- pick, a click elsewhere or Esc puts it away. A flyout opens on the side its parent did while that side has room
-- (the right at first), else on the other, and is kept on the screen.
function Fly.Shut(m)
	m.want = nil
	local row = m.opened
	m.opened = nil
	if m.child and m.child:IsShown() then m.child:Hide() end
	if row then MenuRowLook(row) end
end

-- The mouse is over the level m or a flyout of it.
function Fly.Over(m)
	while m and m:IsShown() do
		if m:IsMouseOver() then return true end
		m = m.child
	end
	return false
end

-- Beside its row, the row's top level with its first row, over its parent's outline (no gap to cross). Without
-- room under the row for the whole flyout, it is raised until its foot is MENU.margin above the screen's foot.
function Fly.Place(m, child, row)
	child.gap:Hide()
	child.tab:Hide()
	local accent = child.accent
	accent:ClearAllPoints()
	accent:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	accent:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	local scale = child:GetEffectiveScale()
	local screen = UIParent:GetRight() * UIParent:GetEffectiveScale()
	local need = (child:GetWidth() - MENU.edge) * scale
	local roomLeft, roomRight = (m:GetLeft() or 0) * scale, screen - (m:GetRight() or 0) * scale
	local leftward
	if m.leftward then
		leftward = roomLeft >= need or roomLeft > roomRight
	else
		leftward = roomRight < need and roomLeft > roomRight
	end
	child.leftward = leftward
	child:ClearAllPoints()
	local y = MENU.edge + 1
	local top = row:GetTop()
	if top then y = y + max(0, MENU.margin - (top + y - child:GetHeight())) end
	if leftward then
		child:SetPoint("TOPRIGHT", row, "TOPLEFT", (m:GetLeft() - row:GetLeft()) + MENU.edge, y)
	else
		child:SetPoint("TOPLEFT", row, "TOPRIGHT", (m:GetRight() - row:GetRight()) - MENU.edge, y)
	end
end

function Fly.Open(m, row)
	m.want = nil
	local child = m.child
	if child and child:IsShown() and m.opened == row then return end
	Fly.Shut(m)
	m.aimX = nil
	local item = row.item
	if item.later then
		local rows, columns = item.items.rows, item.items.columns
		item.items = item.later()
		item.items.rows = item.items.rows or rows
		item.items.columns = item.items.columns or columns
	end
	child = child or MenuBuild(m)
	m.child = child
	local opts = menu.opts
	child.owner, child.source, child.lit = menu.owner, item.items, nil
	child.opts = { font = opts.font, icon = opts.icon, art = opts.art, at = row }
	child:SetScale(m:GetScale())
	child:SetFrameLevel(m:GetFrameLevel() + 20)
	if child:Fill() == 0 then return end
	Fly.Place(m, child, row)
	child.area:SetVerticalScroll(0)
	child:Show()
	child.area:Update()
	child.fade:Stop()
	child.fade:Play()
	m.opened = row
	MenuRowLook(row)
end

-- The mouse came onto a row of level m. With no flyout open, the row's own opens at once. With one open, the row
-- waits (m.want) while the mouse is on its way to that flyout, and takes over the moment it is not (Fly.Intent).
-- The row is looked at here too, so one the mouse is not heading past takes over as the mouse arrives.
function Fly.Toward(m, row)
	local open = m.child and m.child:IsShown()
	if open and m.opened == row then
		m.want = nil
		return
	end
	if not open then
		if row.item.items and not row.item.disabled then Fly.Open(m, row) end
		return
	end
	local x, y = GetCursorPosition()
	m.want, m.stillAt = row, GetTime() + MENU.still
	m.sampleX, m.sampleY = x, y
	-- No leave point was recorded (a key opened the flyout, or the mouse came back out of it). The cursor's
	-- position is used as the leave point, so Fly.Intent treats the mouse as not heading to the flyout.
	if not m.aimX then m.aimX, m.aimY = x, y end
	Fly.Intent(m)
end

-- Whether the point (px, py) is inside the triangle a, b, c. A point on an edge is outside.
function Fly.Inside(px, py, ax, ay, bx, by, cx, cy)
	local d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
	local d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
	local d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
	return (d1 > 0 and d2 > 0 and d3 > 0) or (d1 < 0 and d2 < 0 and d3 < 0)
end

-- Every frame a row waits to take over from the open flyout (m.want). It is decided by where the mouse is and
-- where it is heading, not by how long it has been there:
--   The mouse is on its way to the flyout while it is inside the triangle from the point where it left the open
--   row (m.aimX, m.aimY) to the two near corners of the flyout, and each MENU.aimStep pixels it moved took it
--   toward the flyout, no steeper than MENU.aimSlope. The flyout stays and the row waits.
--   Anywhere else, or moving any other way, the row takes over at once: its flyout opens, or the open one shuts.
--   A mouse that stops inside the triangle keeps the flyout for MENU.still seconds, then the row takes over.
-- The heading is read by distance moved, so the frame rate does not change it. The same for a flyout on the left.
function Fly.Intent(m)
	-- (With no row waiting, the mouse is not read: an open menu does nothing on a frame.)
	local row = m.want
	if not row then return end
	local child = m.child
	if not (child and child:IsShown()) or child:IsMouseOver() then
		m.want, m.aimX = nil, nil
		return
	end
	-- The mouse left the waiting row for no other row (a heading, the gap between columns, off the menu): the
	-- flyout stays as it is.
	if not row.over then
		m.want = nil
		return
	end
	local x, y = GetCursorPosition()
	local scale = child:GetEffectiveScale()
	local top, bottom = child:GetTop(), child:GetBottom()
	local edge = child.leftward and child:GetRight() or child:GetLeft()
	if edge and top and bottom
		and Fly.Inside(x, y, m.aimX, m.aimY, edge * scale, top * scale, edge * scale, bottom * scale) then
		local dx, dy = x - m.sampleX, y - m.sampleY
		if dx * dx + dy * dy < MENU.aimStep * MENU.aimStep then
			if GetTime() < m.stillAt then return end
		else
			local gain = child.leftward and -dx or dx
			if gain > 0 and abs(dy) <= gain * MENU.aimSlope then
				m.sampleX, m.sampleY, m.stillAt = x, y, GetTime() + MENU.still
				return
			end
		end
	end
	m.want = nil
	if row.item.items and not row.item.disabled then Fly.Open(m, row) else Fly.Shut(m) end
end

-- A confirm row waiting for its second click: every frame the line under it shrinks with the time left. When the
-- wait is over the row shows its own words again.
function MENU.Drain(m)
	local row = m.armed and m.rows[m.armed]
	if not row then return end
	local item = row.item
	local left = item and item.armed and item.armed - GetTime() or 0
	if left <= 0 or not row:IsShown() then
		if item then item.armed = nil end
		m.armed = nil
		m:Fill()
		return
	end
	row.drain:SetWidth(max(1, row:GetWidth() * left / MENU.confirm))
end

-- The keyboard (menuKeys). MENU.focus is the level the keys act on: the menu itself when it opens, a flyout once
-- the right arrow or the mouse went into it. m.lit is the index of the row the keyboard lit in level m.

-- Lights row `index` of a level, puts out the one lit before, and scrolls the row into view.
function MENU.Light(m, index)
	m.lit = index
	for at, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local lit = at == index
		if row.lit ~= lit then
			row.lit = lit
			MenuRowLook(row)
		end
	end
	local row = m.rows[index]
	m.area:Reveal(row.y, row.y + row:GetHeight())
end

-- Lights the next row of a level down (1) or up (-1), past headings, dividers, greyed rows and rows that only say
-- something, round at the ends. Returns its item, or nil when the level has no row to light.
function MENU.Step(m, step)
	local rows, count = m.rows, 0
	while rows[count + 1] and rows[count + 1]:IsShown() do count = count + 1 end
	local at = m.lit or (step > 0 and 0 or count + 1)
	for _ = 1, count do
		at = at + step
		if at < 1 then at = count elseif at > count then at = 1 end
		local item = rows[at].item
		if not (item.divider or item.heading or item.disabled or item.info) then
			MENU.Light(m, at)
			return item
		end
	end
	return nil
end

-- A letter typed while the keyboard has a row lit: lights the first row whose words begin with what was typed.
-- Letters typed within MENU.typed seconds of each other are one word.
function MENU.Type(m, key)
	local now = GetTime()
	local typed = ((m.typedAt and now - m.typedAt < MENU.typed and m.typed) or "") .. key:lower()
	m.typed, m.typedAt = typed, now
	for index, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		local text = item.text
		if text and not (item.disabled or item.info) and text:lower():sub(1, #typed) == typed then
			MENU.Light(m, index)
			break
		end
	end
end

-- A key pressed while a menu is open. True when the menu took it; false lets the game have it.
--   Up, Down     light the row above or below
--   Right        open the lit row's flyout and go into it; Left: close the flyout and go back
--   Enter        run the lit row. With no row lit it stays the game's (it opens chat)
--   a letter     with a row lit by the arrows: find a row by its first letters (MENU.Type). With no row lit,
--                letters stay the game's, so the keys you move with keep working while a menu is open
function MENU.Key(key)
	if not (menu and menu:IsShown()) then return false end
	local m = MENU.focus
	if not (m and m:IsShown()) then m = menu end
	MENU.focus = m
	local row = m.lit and m.rows[m.lit]
	if not (row and row:IsShown()) then row = nil end
	if key == "DOWN" or key == "UP" then
		return MENU.Step(m, key == "DOWN" and 1 or -1) ~= nil
	elseif key == "RIGHT" then
		if not (row and row.item.items and not row.item.disabled) then return false end
		Fly.Open(m, row)
		local child = m.child
		if child and child:IsShown() then
			MENU.focus = child
			MENU.Step(child, 1)
		end
		return true
	elseif key == "LEFT" then
		local up = m.parent
		if not up then return false end
		Fly.Shut(up)
		MENU.focus = up
		return true
	elseif key == "ENTER" then
		if not row then return false end
		row:GetScript("OnClick")(row, "LeftButton")
		return true
	elseif row and #key == 1 then
		MENU.Type(m, key)
		return true
	end
	return false
end

function UI.MenuOwner()
	return menu and menu:IsShown() and menu.owner or nil
end

-- True when frame is part of the menu (one of its rows).
function UI.InMenu(frame)
	while frame do
		local m = menu
		while m do
			if frame == m then return true end
			m = m.child
		end
		frame = frame:GetParent()
	end
	return false
end

function UI.CloseMenu()
	if not (menu and menu:IsShown()) then return end
	local owner, opts = menu.owner, menu.opts
	menu:Hide()
	menuKeys:Hide()
	if Shy.Hover then
		Shy.Hover.Close()
		Shy.Hover.Restack()
	end
	if opts.onHide then opts.onHide(owner) end
end

function UI.Menu(owner, items, opts)
	opts = opts or {}
	-- Asked again by the owner it is open on, it closes. A menu at the cursor opens again instead. One that hangs
	-- from a row closes when asked by the same row, and moves when asked by another row of the same owner.
	local again = UI.MenuOwner() == owner
	if again and opts.row then
		again = menu.held == opts.row
	elseif again then
		again = opts.side ~= "cursor"
	end
	if again then
		if not opts.refill then
			UI.CloseMenu()
			return
		end
		-- A list that follows what you type: filled again where it stands, nothing lit. (Or one kept up to date:
		-- the row under the mouse stays lit.)
		local hovered
		for index, row in ipairs(menu.rows) do
			if row.over and row:IsShown() then hovered = index end
		end
		Fly.Shut(menu)
		menu.opts, menu.source, menu.lit = opts, items, nil
		if menu:Fill() == 0 then
			UI.CloseMenu()
			return
		end
		local row = hovered and menu.rows[hovered]
		local item = row and row.item
		if item and row:IsShown() and not (item.divider or item.heading or item.info) and row:IsMouseOver() then
			row.over = true
			MenuRowLook(row)
		end
		MenuPlace(opts)
		menu.area:SetVerticalScroll(0)
		menu.area:Update()
		return menu
	end
	UI.CloseMenu()
	menu = menu or MenuBuild()
	menu.owner, menu.opts, menu.source, menu.lit = owner, opts, items, nil
	-- (The keyboard acts on the menu itself until it goes into a flyout: MENU.Key.)
	MENU.focus = menu
	local count, view, height, onY = menu:Fill()
	if count == 0 then return end
	MenuPlace(opts)
	-- A long list opens scrolled to its current pick.
	menu.area:SetVerticalScroll(max(0, min(height - view, (onY or 0) - (view - MENU.row) / 2)))
	menu:Show()
	-- The hover of what it was opened on goes: the menu is what you read now. One kept up slips under it.
	if Shy.Hover then
		Shy.Hover.Close()
		Shy.Hover.Restack()
	end
	menu.area:Update()
	menu.fade:Stop()
	menu.grow:Stop()
	-- The row it hangs from is held down, and the menu grows out of the row's edge.
	local row = opts.row
	menu.held = row
	if row then
		MENU.Hold(row, true)
		MENU.Grow(opts)
	else
		menu.fade:Play()
	end
	menuKeys:SetShown(not InCombatLockdown())
	if opts.onShow then opts.onShow(owner) end
	return menu
end

function UI.MenuStep(step)
	if not (menu and menu:IsShown()) then return nil end
	return MENU.Step(menu, step)
end

function UI.MenuTake()
	local row = menu and menu:IsShown() and menu.lit and menu.rows[menu.lit]
	if not (row and row:IsShown()) then return false end
	row:GetScript("OnClick")(row, "LeftButton")
	return true
end

-- How many checkboxes of a row's submenu are on, and how many it has. For a row that says so at its right end:
--   entry:SetDetail(function(item) return ("%d of %d"):format(UI.MenuTicked(item)) end)
function UI.MenuTicked(item)
	local on, all = 0, 0
	for _, each in ipairs(type(item.items) == "table" and item.items or MENU.none) do
		if each.keep and each.on ~= nil and not each.slider then
			all = all + 1
			if IsOn(each) then on = on + 1 end
		end
	end
	return on, all
end

-- Gives the open menu a key, as its own keyboard does (MENU.Key lists the keys). True when the menu took it.
-- For an edit box that has the keyboard while its menu is open.
function UI.MenuKey(key) return MENU.Key(key) end

-- Menus built entry by entry, with the method names of Blizzard's MenuUtil descriptions.
--
--   UI.ContextMenu(owner, function(root) ... end, opts)   -- at the cursor; opts as UI.Menu's
--   UI.DropMenu(owner, function(root) ... end, opts)      -- under the owner
--   opts.clear (UI.ContextMenu)               -- the menu never covers the owner: under it at the cursor's x, or
--                                             -- above it when there is no room under it
--   opts.row = frame (both)                   -- the menu belongs to that row (a list's row, a tab, a button):
--                                             -- UI.ContextMenu hangs it beside the row, level with it, on the side
--                                             -- with room (MENU.Beside), never from the cursor and never over the
--                                             -- row. UI.DropMenu drops it from the row, flush. The row is shown
--                                             -- held down while the menu is open (MENU.Hold), an accent tab joins
--                                             -- the two, and the menu grows out of the row's edge. The row's own
--                                             -- tooltip is not shown while its menu is open. Asked again by the
--                                             -- same row the menu closes; asked by another row it moves there.
--                                             -- row.shySink = { region, ... }: moved a unit while it is held
--   root:CreateTitle(text)                    root:CreateDivider()
--   root:CreateSection(text)                  -- a heading over what follows; left out when nothing follows it
--   root:CreateButton(text, onClick)          -- returns the entry; entries created on it form a submenu
--   root:CreateCheckbox(text, isOn, toggle)   -- the menu stays open
--   root:CreateRadio(text, isOn, pick)
--   root:Count()                              -- entries written here so far (headings and dividers not counted)
--   entry:SetEnabled(false)                   entry:SetTooltip("hover text")
--                                             -- or a function(item) -> text: asked only as the mouse comes
--                                             -- onto the row (what a thing says now goes here, not on the row).
--                                             -- Either may give a hover's whole content (a table: Shy.Hover.Show)
--   entry:SetSub("a second line, dim")        entry:SetDetail("at the right, dim")
--   entry:SetValue("its current choice")      -- at the right, bright. A row whose submenu is radios shows the
--                                             -- picked one by itself.
--                                             -- each may be a function(item) -> words: asked once as the menu
--                                             -- is laid out, and once after a click that keeps the menu open.
--                                             -- Never on a frame: keep such a function cheap all the same.
--   entry:SetIcon(icon)                       -- a picture before the words (MENU.Art lists the forms; or a
--                                             -- function(item) -> icon)
--   entry:SetPrimary()                        -- the menu's main action: lit at rest
--   entry:SetColor(color)  entry:SetDanger()  -- the words' color; SetDanger: the warning color
--   entry:SetConfirm("Really abandon?")       -- asks before it acts: a second click runs it
--   entry:SetTool("options")                  -- not a row: a square button in the foot strip, with that glyph.
--                                             -- For the piece's settings, the screen's lock, Edit Mode.
--   entry:SetColumns(2)                       -- its submenu in columns (a long list of checkboxes)
--   root:CreateInfo(text, detail)             -- a row that only says something
--   root:CreateSlider(text, min, max, step, get, set, opts)   -- a slider on a row; opts.format(value)
--   root:CreateChoice(text, options)          -- a few choices or actions side by side on one row
--   opts.columns (UI.ContextMenu, UI.DropMenu)                -- the menu itself in columns
--   entry:SetRightClick()                     -- a right click runs it too: onClick(item, owner, mouseButton)
--   entry:SetScrollMode(height)               -- submenu height before it scrolls
--   entry:SetLater(function(entry) ... end)   -- the submenu is written as it opens (one costly to work out)
--
-- How a menu is laid out (the same for every menu):
--   The header block. The title that leads the list names what the menu is about: title:SetIcon (its picture),
--     title:SetSub (a line of facts), title:SetValue (a value at its right). A title with a heading straight under
--     it (a piece's title, then its writer's own) becomes one header: the lower one is the name, and the upper one
--     its context (title:SetDetail sets a context directly). The context is written in the foot strip when the
--     menu has tools, else at the header's right.
--   The rows. Ticks and pictures are on a dark rail down the left. A list with both puts the ticks on the rail and
--     the pictures after it. A list with neither has no rail. A section is a rule with its name at its left end.
--   The foot strip. Tools, at its right. At its left: the context, or the name of the tool under the mouse.
--   Long lists. A menu or a submenu shows 20 rows of its list at most, and is never taller than two thirds of the
--     screen, whichever is less. A longer list scrolls: by the wheel, by its bar, and by Up and Down, which bring
--     the lit row into view. A scrolling list ends on half a row, so you see there is more. SetScrollMode (or
--     opts.rows) gives a list a height of its own, held to the screen. Columns are only for a list that asks for
--     them (SetColumns). A menu people open often should not scroll: keep it under 16 rows, and put a long or
--     secondary list in a submenu.
--   Sections. CreateSection heads a group of rows: a rule with its name. A CreateTitle further down than the top
--     of the list is drawn the same way. A section with no row under it is left out.
--   Keys, out of a fight: Up and Down light a row, Right opens its submenu, Left goes back, Enter runs the lit
--     row, Esc closes. With a row lit, letters find a row by its first letters.
--   The mouse. The row under the mouse has the hover band, and no other row of its level. A row whose submenu is
--     open has a fainter wash. An open submenu stays while the mouse travels to it; a row the mouse comes onto any
--     other way takes over at once (Fly.Intent).
--   Cost. A row is made once and kept. An open menu does nothing on a frame. A click that keeps the menu open
--     (a checkbox) repaints the rows that changed and lays nothing out (MENU.Repaint).
--
-- A menu written by several hands (a window's rows, then the addon's, then the box's) is tidied before it
-- opens: a section heading with nothing under it goes, and so do dividers that would stand at an end or
-- against another. So every writer may close its part with a divider and open it with a section, and
-- the menu reads as one.

local Entries = {}
Entries.__index = Entries

local function Entry(list, item)
	list[#list + 1] = item
	return setmetatable({ item = item }, Entries)
end

local function ListOf(self)
	if self.list then return self.list end
	self.item.items = self.item.items or {}
	return self.item.items
end

function Entries:CreateTitle(text) return Entry(ListOf(self), { heading = text }) end
function Entries:CreateSection(text) return Entry(ListOf(self), { heading = text, section = true }) end
function Entries:CreateDivider() return Entry(ListOf(self), { divider = true }) end
function Entries:Count()
	local n = 0
	for _, item in ipairs(ListOf(self)) do
		if not (item.heading or item.divider) then n = n + 1 end
	end
	return n
end
function Entries:CreateButton(text, onClick)
	return Entry(ListOf(self), { text = text, click = onClick })
end
function Entries:CreateCheckbox(text, isOn, toggle)
	return Entry(ListOf(self), { text = text, on = isOn, click = toggle, keep = true })
end
function Entries:CreateRadio(text, isOn, pick)
	return Entry(ListOf(self), { text = text, on = isOn, click = pick })
end
function Entries:SetEnabled(enabled) self.item.disabled = not enabled end
-- The row runs a protected action through a secure button (see "Secure rows" above); `after` runs once
-- the game has (not in a fight: the row is hidden there).
function Entries:SetSecure(attributes, after)
	self.item.secure, self.item.after = attributes, after
end
function Entries:SetTooltip(text) self.item.tip = text end
-- On a row: SetSub is a second, dimmer line, SetDetail dim words at the right, SetValue the row's current choice at
-- the right (brighter). On a title, they fill the header block: SetSub its line of facts, SetValue a value at its
-- right, SetDetail its context (what the menu belongs to). Each may be a function(item) -> words.
function Entries:SetSub(text) self.item.sub = text end
function Entries:SetDetail(text)
	if self.item.heading then self.item.context = text else self.item.detail = text end
end
function Entries:SetValue(text) self.item.value = text end
-- The menu's main action: it has a wash at rest and full-strength words, so it is read first.
function Entries:SetPrimary() self.item.primary = true end
-- The entry is a tool: a square button in the menu's foot strip with the glyph `glyph` (a UI.MenuGlyph name), not
-- a row. For what belongs to the whole piece or the screen (its settings, the lock, Edit Mode).
function Entries:SetTool(glyph) self.item.tool, self.item.glyph = true, glyph end
-- A choice row: `text` is its label, and each of `options` a segment at its right end:
--   { text = "Up", click = function(option, owner) end, on = isOn, keep = true, disabled = true }
-- With `on` (a value or a function), the segments are choices: the one that is on is marked, and the menu stays
-- open after a pick. Without it they are actions: a click runs one and closes the menu, unless it has keep = true.
function Entries:CreateChoice(text, options)
	return Entry(ListOf(self), { text = text, choice = options, info = true, keep = true })
end
function Entries:SetColor(color) self.item.color = color end
-- A row that can't be undone: its words and its wash under the mouse are the warning color.
function Entries:SetDanger() self.item.color, self.item.danger = C.bad, true end
-- The row asks before it acts: the first click shows `words` in the warning color and keeps the menu open, a
-- second click within MENU.confirm seconds runs it. Moving the mouse off the row cancels.
function Entries:SetConfirm(words) self.item.confirm = words end
-- The entries created on this one are laid out in `count` columns.
function Entries:SetColumns(count) ListOf(self).columns = count end
-- A row that only says something: no hover, no click.
function Entries:CreateInfo(text, detail)
	return Entry(ListOf(self), { text = text, detail = detail, info = true })
end
-- A slider on a row: `text` is its label, get() gives its value and set(value) takes one. The menu stays open.
-- opts.format(value) -> the words for a value.
function Entries:CreateSlider(text, minV, maxV, step, get, set, opts)
	return Entry(ListOf(self), { text = text, keep = true, info = true,
		slider = { min = minV, max = maxV, step = step, get = get, set = set, format = opts and opts.format } })
end
-- A picture before the words, as UI.Menu's item.icon (MENU.Art lists its forms). On a title it is the header
-- block's picture. A tick is always on the rail: in a list where a row has both a picture and a tick, the
-- pictures are drawn after the rail.
function Entries:SetIcon(icon) self.item.icon = icon end
-- The row answers a right click too; onClick is told which button (its third argument).
function Entries:SetRightClick(on) self.item.anyButton = on ~= false end
function Entries:SetScrollMode(height)
	ListOf(self).rows = max(4, floor(height / MENU.row))
end

-- A section heading with no entry straight under it (the next thing a heading, a divider or the end)
-- goes; a divider at either end, or straight after another or a section, goes too. Submenus the same.
-- (A title, CreateTitle, is the writer's own and stays as written.)
local function Tidy(list)
	local out = {}
	for index, item in ipairs(list) do
		local keep = true
		if item.section then
			-- (A section is kept for the rows under it. Tools are not rows: they go to the foot.)
			local at = index + 1
			while list[at] and list[at].tool do at = at + 1 end
			local next_ = list[at]
			keep = next_ ~= nil and not next_.heading and not next_.divider
		elseif item.divider then
			local last = out[#out]
			keep = last ~= nil and not last.divider and not last.section
		end
		-- A title with a heading straight under it: the two become one header. The lower one names what the
		-- menu is about and stays. The title above it becomes its context, at the header's right end.
		local above = keep and item.heading and out[#out] or nil
		if above and above.heading and not above.section then
			if above.heading ~= item.heading then item.context = item.context or above.heading end
			item.icon, item.section = item.icon or above.icon, nil
			out[#out] = nil
		end
		if keep then
			if item.items then Tidy(item.items) end
			out[#out + 1] = item
		end
	end
	while out[#out] and out[#out].divider do out[#out] = nil end
	for index = 1, #list do list[index] = out[index] end
	return list
end

-- A submenu written as it opens: write(entry) fills it as it would be filled at once, each time it is opened.
-- For one that is costly to work out, so the menu it stands in opens at once.
function Entries:SetLater(write)
	ListOf(self)
	self.item.later = function()
		local list = {}
		write(setmetatable({ list = list }, Entries))
		return Tidy(list)
	end
end

local function Written(owner, write, side, opts)
	local list = {}
	write(setmetatable({ list = list }, Entries))
	Tidy(list)
	local menuOpts = { side = side }
	for key, value in pairs(opts or {}) do menuOpts[key] = value end
	-- A row or a place that is not something on the screen is dropped here, once. The menu then opens as one
	-- without it, and nothing further in has to ask.
	for _, key in ipairs(MENU.PLACES) do
		local value = menuOpts[key]
		if value ~= nil and not (type(value) == "table" and type(value.GetEffectiveScale) == "function") then menuOpts[key] = nil end
	end
	return UI.Menu(owner, list, menuOpts)
end

function UI.ContextMenu(owner, write, opts)
	return Written(owner, write, "cursor", opts)
end

function UI.DropMenu(owner, write, opts)
	return Written(owner, write, "below", opts)
end

-- The game's own menus, in ours. A game dropdown (a DropdownButton) is written by a generator into a menu
-- description of the game's; this reads one back entry by entry into a writer of ours: titles, dividers,
-- buttons, checkboxes, radios and submenus, each row's pick the game's own (the description's Pick), so it
-- does what the game's row does, and a picture the game keeps with a row (its data's texture: tracking's) is
-- shown before its words. Only for menus whose rows do nothing protected: a pick runs in our code, and the
-- game refuses a protected action from it (Edit Mode's layouts and the unit menus stay the game's).
--   UI.GameEntries(root, description)   a description's entries, written into a writer (root or an entry)
--   UI.GameDescription(dropdown)        a game dropdown's menu as a description, or nil
--   UI.GameMenu(dropdown, opts)         from now on the dropdown opens ours: opts.when() false lets the game's
--                                       open; opts.menu is UI.Menu's opts; opts.icons gives rows a glyph on the
--                                       rail (a checkbox's state is then its light and wash). A dropdown on the
--                                       right of the screen opens its menu leftwards, right edges aligned,
--                                       unless opts.menu says.
--   UI.GameEntries(root, description, icons)   the same, with icons as above
--   icons: { [row's words] = a UI.MenuGlyph name }, or function(words, description) -> a name or nil (a row known by
--          its data: the description's GetData). UI.MenuIcon(icons, words, description) reads either. ShySkin's
--          dress for the game's own menus reads the same.
function UI.MenuIcon(icons, words, description)
	if type(icons) == "function" then return icons(words, description) end
	return icons and words and icons[words]
end
local function GameIcon(data)
	if type(data) ~= "table" then return "" end
	local texture = data.texture
	if issecretvalue(texture) or (type(texture) ~= "number" and type(texture) ~= "string") then return "" end
	-- Cropped of an icon's dark rim, as the game's own menu shows a spell's.
	return ("|T%s:16:16:0:0:64:64:5:57:5:57|t "):format(tostring(texture))
end

function UI.GameEntries(root, description, icons)
	for _, desc in description:EnumerateElementDescriptions() do
		local text = MenuUtil.GetElementText(desc)
		local nested = desc:HasElements()
		local entry
		if type(text) ~= "string" or text == "" then
			if not nested then root:CreateDivider() end   -- a divider or a spacer
		else
			local label = GameIcon(desc:GetData()) .. text
			local function Pick() desc:Pick(MenuInputContext.MouseButton, "LeftButton") end
			local function Selected() return desc:IsSelected() end
			if desc:IsCheckbox() then
				entry = root:CreateCheckbox(label, Selected, Pick)
			elseif desc:IsRadio() then
				entry = root:CreateRadio(label, Selected, Pick)
			elseif desc:HasResponder() or nested then
				entry = root:CreateButton(label, (not nested or desc:ShouldRespondIfSubmenu()) and Pick or nil)
			else
				entry = root:CreateTitle(text)
			end
			if nested then UI.GameEntries(entry, desc, icons) end
			if entry and not desc:IsEnabled() then entry:SetEnabled(false) end
			local glyph = UI.MenuIcon(icons, text, desc)
			if entry and glyph then entry:SetIcon(UI.MenuGlyph(glyph)) end
		end
	end
end

function UI.GameDescription(dropdown)
	local generator = dropdown and dropdown.menuGenerator
	if type(generator) ~= "function" then return nil end
	local description = MenuUtil.CreateRootMenuDescription(dropdown.menuMixin or MenuVariants.GetDefaultMenuMixin())
	Menu.PopulateDescription(generator, dropdown, description)
	return description
end

local gameMenus = setmetatable({}, { __mode = "k" })   -- dropdown -> its opts

function UI.GameMenu(dropdown, opts)
	if not dropdown or type(dropdown.OpenMenu) ~= "function" then return end
	local hooked = gameMenus[dropdown] ~= nil
	gameMenus[dropdown] = opts or {}
	if hooked then return end
	-- The game's opens first (the same click): it is closed at once and ours opened from the same button.
	-- With a gamepad the game's stays: the gamepad drives it, and closing it from here taints the gamepad's
	-- focus, after which the game blocks its action bar's interact button.
	hooksecurefunc(dropdown, "OpenMenu", function(self)
		local o = gameMenus[self]
		if not o or (o.when and not o.when()) then return end
		if InputUtil and InputUtil.IsGamepadUIEnabled() then return end
		local description = UI.GameDescription(self)
		if not description then return end
		Menu.GetManager():CloseMenus()
		-- On the right of the screen, the menu opens leftwards under its button, toward the window it serves.
		local menuOpts = o.menu or {}
		if menuOpts.align == nil and (self:GetRight() or 0) > UIParent:GetRight() / 2 then
			local aligned = { align = "RIGHT" }
			for key, value in pairs(menuOpts) do aligned[key] = value end
			menuOpts = aligned
		end
		UI.DropMenu(self, function(root) UI.GameEntries(root, description, o.icons) end, menuOpts)
	end)
end

-- Telling chat: a menu entry over every chat the player can speak in, which sends a line there ending in
-- the game's map pin link.
--
--   UI.TellMenu(root, label, line, where, opts)   line(): the words; where(): map, x, y (shares) or nil, for the pin
--                                           opts.usual: a chat's key (see UI.Chats) that stands first, marked
--                                           "usual"; opts.remember(key): told which chat was picked;
--                                           opts.tag: the line ends in the family's mark (UI.CHAT_TAG)
--   UI.Chats()                             every chat the player can speak in now: { { label, key, kind,
--                                           target } }, key "SAY", "YELL", "GROUP", "GUILD" or a channel's own name
--   UI.PinLink(map, x, y)                   the game's map pin link there, the one its map shares
--   UI.PinBorrowed()                        true while UI.PinLink holds the player's pin: a waypoint
--                                           change then is not theirs
--   UI.ChatLocked()                         the game lets no macro or addon send chat now
--
-- The game blocks an addon's own send to these chats, even from a click: each chat is a secure row whose
-- macro ("/2 the line") the game sends itself, so the line and its pin are made when the menu opens. The
-- game gives a map pin link only for the player's own pin, so it is borrowed and put back. Secure rows
-- are no use in a fight, and opening the chat box for the player would spoil their own send too (the
-- box's OnShow sets its chat type in the caller's taint): the entry waits for the fight's end.

local borrowing = false

function UI.PinBorrowed() return borrowing end

function UI.PinLink(map, x, y)
	-- (Borrowing the pin in a fight with the world map open is blocked: Shy.Waypoint.)
	if not (map and C_Map.CanSetUserWaypointOnMap(map)) or Shy.Waypoint.Held() then return nil end
	local had = C_Map.GetUserWaypoint()
	borrowing = true
	local ok, link = pcall(function()
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
		return C_Map.GetUserWaypointHyperlink()
	end)
	if had then C_Map.SetUserWaypoint(had) else C_Map.ClearUserWaypoint() end
	borrowing = false
	if not ok then
		geterrorhandler()(link)
		return nil
	end
	return link
end

function UI.ChatLocked()
	return C_ChatInfo.InChatMessagingLockdown() or InCombatLockdown()
end

-- Say, yell, the group, the guild and every channel joined. A chat's key names it across sessions: the
-- group's is one key whether it is a party or a raid, a channel's is its own name without the zone.
function UI.Chats()
	local out = { { label = SAY, kind = "SAY", key = "SAY" }, { label = YELL, kind = "YELL", key = "YELL" } }
	if IsInRaid() then
		out[#out + 1] = { label = RAID, kind = "RAID", key = "GROUP" }
	elseif IsInGroup() then
		out[#out + 1] = { label = PARTY, kind = "PARTY", key = "GROUP" }
	end
	if IsInGuild() then out[#out + 1] = { label = GUILD, kind = "GUILD", key = "GUILD" } end
	local list = { GetChannelList() }
	for i = 1, #list, 3 do
		if not list[i + 2] then
			-- "LocalDefense - Elwynn Forest" -> "LocalDefense", shown as "Local Defense"
			local key = list[i + 1]:gsub("%s+%-%s+.*$", "")
			local name = key:gsub("(%l)(%u)", "%1 %2")
			out[#out + 1] = { label = name, kind = "CHANNEL", target = list[i], key = key }
		end
	end
	return out
end
local Chats = UI.Chats

-- The slash that speaks in each kind of chat; a channel's is its number.
local SLASH = { SAY = SLASH_SAY1, YELL = SLASH_YELL1, PARTY = SLASH_PARTY1, RAID = SLASH_RAID1, GUILD = SLASH_GUILD1 }
local LONGEST = 255   -- a chat message's length
-- The family's mark at the end of a line it says for you (opts.tag): who killed you, asking for help.
UI.CHAT_TAG = "<<ShyUI>>"

function UI.TellMenu(root, label, line, where, opts)
	opts = opts or {}
	local text = line()
	local link = where and UI.PinLink(where())
	local tag = opts.tag and (" " .. UI.CHAT_TAG) or ""
	local said = (link and (text .. " " .. link) or text) .. tag
	-- (Too long for one message: the pin goes first, then the words are cut. The mark stays.)
	if #said > LONGEST then said = text .. tag end
	if #said > LONGEST then said = text:sub(1, LONGEST - #tag) .. tag end
	local tell = root:CreateButton(label)
	tell:SetTooltip(said)
	if UI.ChatLocked() then
		tell:SetEnabled(false)
		tell:SetSub("After the fight")
	end
	-- The usual chat first, then the rest in their order.
	local chats, usual = Chats(), nil
	for index, chat in ipairs(chats) do
		if chat.key == opts.usual then usual = table.remove(chats, index) break end
	end
	if usual then
		table.insert(chats, 1, usual)
		usual.usual = true
	end
	for index, chat in ipairs(chats) do
		if index == 2 and usual then tell:CreateDivider() end
		local slash = chat.kind == "CHANNEL" and ("/" .. chat.target) or SLASH[chat.kind]
		local entry = tell:CreateButton(chat.label)
		entry:SetSecure({ type = "macro", macrotext = slash .. " " .. said },
			opts.remember and function() opts.remember(chat.key) end or nil)
		if chat.usual then
			entry:SetDetail("usual")
		elseif chat.kind == "CHANNEL" then
			entry:SetDetail(tostring(chat.target))
		end
	end
	return tell
end

-- UI.MenuButton: a button that opens a UI.Menu and stays on while it is open: plated, a button of the
-- family's make (UI.KeyPress) whose menu opens just under it; else a quiet UI.Press one, its menu joined.
--
--   local b = UI.MenuButton(parent, {
--       items = list or function(button) return list end,   -- as UI.Menu's
--       menu = { ... },      -- UI.Menu's opts
--       plate = true,        -- background always shown (default: only hovered or open)
--       width = 260,         -- fixed width with the caret at the right end (default: fits its text)
--       font = fontObject,   -- default UI.TextFont(12)
--       height = 18, tip = "Choose a character",
--       inset = 9,           -- where its words begin (default 9: clear of the accent line on the left)
--       caretY = -1,         -- the caret's place against the middle of the words' line (default -1, for UI.TextFont)
--       drag = box,          -- it stands on that Shy.HUD box's title bar: pressed and moved a few pixels it
--                            -- drags the window and opens nothing (Shy.HUD.Carry)
--   })
--   b:SetLabel(text, color, most)   -- sizes the button to the text, up to `most`
--   b:SetIcon(file)                 -- a 12 unit glyph before the words (nil: none), counted in its width
--   b:SetChoices(false)             -- nothing to choose: no caret, no mouse
--   b:SetGlyph(file)                -- a glyph and its caret, no words (a settings cog), evenly spaced
--   b:Open()                        -- opens its menu (or closes it, when it is up)

local MENU_ROOM = {
	icon = 12,  -- a menu button's icon, and the room it takes before the words
	pad = 5,
	gap = 3,  -- a glyph-only menu button (SetGlyph): room at each end; glyph to caret
	split = 8,  -- words to caret on a split button: the hairline stands halfway, room either side
}
-- A menu button's measures, for a dropdown of the game's dressed as one (ShySkin's ns.Dropdown, "chooser"): room at
-- each end, the glyph, glyph (or words) to caret, the caret, and the caret's place against the words' middle.
UI.MENU_BUTTON = { pad = MENU_ROOM.pad, glyph = MENU_ROOM.icon, gap = MENU_ROOM.gap, caret = 10, caretY = -1 }

function UI.MenuButton(parent, opts)
	opts = opts or {}
	local inset = opts.inset or 9
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(opts.height or 18)
	b.text = UI.Words(b, opts.font or UI.TextFont(UI.TYPE.body), C.text, { wrap = false })
	b.text:SetPoint("LEFT", inset, 0)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.caret, Shy.MEDIA .. "GlyphCaret")
	b.caret:SetSize(10, 10)
	-- The caret stands on the middle of the words' small letters, which is not the middle of their line:
	-- a face with tall lines (one with every alphabet) has its letters high in it, and takes opts.caretY.
	local caretY = opts.caretY or -1
	local gap = opts.caretGap or 4   -- between the words and the caret (a split button's hairline stands in it)
	if opts.width then
		b:SetWidth(opts.width)
		b.text:SetWidth(opts.width - 27 - gap)
		b.caret:SetPoint("RIGHT", -7, caretY)
	else
		b.caret:SetPoint("LEFT", b.text, "RIGHT", gap, caretY)
	end
	-- Plated: a button of the family's make (UI.KeyPress); else the quiet one (UI.Press).
	local sink = opts.width and { b.text, b.caret } or { b.text }
	if opts.plate then
		UI.KeyPress(b, { words = b.text, sink = sink })
	else
		UI.Press(b, { fill = C.bg, bare = true, sink = sink })
	end
	function b:OnLook(state)
		Theme.Tint(self.caret, (state.over or state.on) and C.text or C.dim)
		-- Open: the caret flips.
		if state.on then self.caret:SetTexCoord(0, 1, 1, 0) else self.caret:SetTexCoord(0, 1, 0, 1) end
	end
	b:OnLook(b.shyPress)

	local menuOpts = {}
	for key, value in pairs(opts.menu or {}) do menuOpts[key] = value end
	-- A quiet button's menu joins it, one outline; a plated one's rounded make opens it just under.
	menuOpts.join = not opts.plate
	local shown, hidden = menuOpts.onShow, menuOpts.onHide
	menuOpts.onShow = function(self) self:SetOpen(true); if shown then shown(self) end end
	menuOpts.onHide = function(self) self:SetOpen(false); if hidden then hidden(self) end end
	function b:Open()
		local items = opts.items
		-- opts.write builds the menu entry by entry each time, as UI.DropMenu's writer does.
		if opts.write then
			items = {}
			opts.write(setmetatable({ list = items }, Entries))
		end
		UI.Menu(self, items, menuOpts)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		-- The press dragged the window it stands on: no click.
		if opts.drag and Shy.HUD.WasDragged(opts.drag) then return end
		-- (self.act: a split button's words have a click of their own, UI.SplitButton. Its menu, if up, goes.)
		if self.act then
			if UI.MenuOwner() == self then UI.CloseMenu() end
			self.act(self)
		else
			self:Open()
		end
	end)
	if opts.tip then
		b:HookScript("OnEnter", function(self)
			if UI.MenuOwner() == self then return end
			UI.Tip(self, opts.tip, nil, { side = "TOP" })
		end)
		b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		b:HookScript("OnMouseDown", function(self) UI.TipHide(self) end)
	end
	if opts.drag then Shy.HUD.Carry(opts.drag, b) end

	local lead, most = inset, nil   -- where the words begin (past the icon, if any); SetLabel's last `most`
	function b:SetLabel(text, color, widest)
		most = widest
		if color then Theme.Ink(self.text, color) end
		if opts.width then
			self.text:SetText(text or "")
			return
		end
		self.text:SetWidth(0)
		self.text:SetText(text or "")
		local tail = self.caret:IsShown() and gap + 16 or 6
		local width = math.ceil(self.text:GetStringWidth())   -- whole units: what is laid after it stays on them
		-- The words are only held to a width when they must be cut. Held to the width they measure, a face
		-- not loaded yet when they were measured (or a pixel's rounding) cuts them short ("Lay...").
		if most and width > most - lead - tail then
			width = max(10, most - lead - tail)
			self.text:SetWidth(width)
		end
		self:SetWidth(lead + width + tail)
	end
	-- Sized to its words: measured again in another font (one of a set width is cut to it as before).
	if not opts.width then
		UI.KeyWords(b, function(self) self:SetLabel(self.text:GetText(), nil, most) end)
	end
	-- A glyph before its words (nil: none). The words move past it and the button grows to hold both, so
	-- the caret and anything laid after the button keep their room. The caller tints b.icon with the words.
	function b:SetIcon(file)
		local step = self.shyPress.step   -- pressed: the sunk regions are a unit down and right
		if file and not self.icon then
			self.icon = self:CreateTexture(nil, "OVERLAY")
			self.icon:SetSize(MENU_ROOM.icon, MENU_ROOM.icon)
			self.icon:SetPoint("CENTER", self, "LEFT", inset + 1 + step, -step)
			Theme.Tint(self.icon, C.text)
			table.insert(self.shyPress.sink, self.icon)
		end
		if self.icon then
			self.icon:SetShown(file ~= nil)
			if file then UI.Mipped(self.icon, file) end
		end
		lead = file and inset + MENU_ROOM.icon or inset
		self.text:SetPoint("LEFT", lead + step, -step)
		if not opts.width then self:SetLabel(self.text:GetText(), nil, most) end
	end
	function b:SetChoices(any)
		self.caret:SetShown(any)
		self:EnableMouse(any)
	end
	-- A glyph and its caret without words (a settings cog): the same room each side of the pair, a little
	-- between the two, and the button just as wide as that.
	function b:SetGlyph(file)
		self:SetIcon(file)
		self.text:SetText("")
		local pad, gap = MENU_ROOM.pad, MENU_ROOM.gap
		local step = self.shyPress.step
		self.icon:ClearAllPoints()
		self.icon:SetPoint("LEFT", pad + step, -step)
		self.caret:ClearAllPoints()
		self.caret:SetPoint("LEFT", pad + MENU_ROOM.icon + gap, caretY)
		self:SetWidth(pad + MENU_ROOM.icon + gap + self.caret:GetWidth() + pad)
	end
	return b
end

-- UI.SplitButton: a UI.MenuButton in two parts. Its words do something of their own; its caret opens
-- the menu. One button to the eye: one plate under the mouse, a hairline between the two parts, and the
-- caret answering the mouse only on its own part.
--
--   local b = UI.SplitButton(parent, {
--       click = function(button) end,   -- the words' own click. nil: they open the menu too
--       ...                             -- UI.MenuButton's opts
--   })
--   b:SetAction(fn)        -- the words' click from now on (nil: they open the menu, as a menu button's)
--   b:SetChoices(false)    -- nothing to choose: no caret; the words still click while they have an action
--   b.drop                 -- the caret's own button
--   b:OnLook(state)        -- as UI.Press's, with state.tail: the mouse is on the caret's part


function UI.SplitButton(parent, opts)
	opts = opts or {}
	local b = UI.MenuButton(parent, setmetatable({ caretGap = MENU_ROOM.split }, { __index = opts }))
	local state = b.shyPress
	b.act = opts.click

	-- The caret's part: the button's tail, from the hairline halfway between the words and the caret.
	local drop = CreateFrame("Button", nil, b)
	b.drop = drop
	drop:SetPoint("TOPRIGHT")
	drop:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", -(opts.width and 22 or 16 + MENU_ROOM.split / 2), 0)
	b.split = b:CreateTexture(nil, "OVERLAY")
	b.split:SetWidth(1)
	b.split:SetPoint("TOPLEFT", drop, "TOPLEFT", 0, -3)
	b.split:SetPoint("BOTTOMLEFT", drop, "BOTTOMLEFT", 0, 3)
	Theme.Paint(b.split, C.border, 1)

	local look = b.OnLook
	function b:OnLook(s)
		look(self, s)
		local both = self.act ~= nil and self.caret:IsShown()
		self.split:SetShown(both and (s.over or s.on) or false)
		if both then Theme.Tint(self.caret, (s.tail or s.on) and C.text or C.dim) end
	end

	-- The mouse on the caret's part has left the button, to the game: the button is told it is still on
	-- it, so its plate stays, and which part it is on.
	local telling = false
	local function Tell(script, tail)
		return function()
			telling, state.tail = true, tail
			local fn = b:GetScript(script)
			if fn then fn(b) end
			telling = false
		end
	end
	drop:SetScript("OnEnter", Tell("OnEnter", true))
	drop:SetScript("OnLeave", Tell("OnLeave", false))
	drop:SetScript("OnMouseDown", Tell("OnMouseDown", true))
	drop:SetScript("OnMouseUp", Tell("OnMouseUp", true))
	drop:SetScript("OnClick", function()
		if not b.dimmed then b:Open() end
	end)
	b:HookScript("OnEnter", function(self)
		if telling then return end
		state.tail = false
		self:OnLook(state)
	end)

	function b:SetAction(fn)
		self.act = fn
		self:EnableMouse(fn ~= nil or self.caret:IsShown())
		self:OnLook(state)
	end
	function b:SetChoices(any)
		self.caret:SetShown(any)
		drop:SetShown(any)
		self:EnableMouse(any or self.act ~= nil)
		self:OnLook(state)
	end
	b:OnLook(state)
	return b
end

-- Dropdown. items = { { value = v, text = "Label", font = optionalFontPath, icon = optionalIcon, sub = optionalLine }, ... }; f:SetItems(items)
-- (icon: a picture beside the words in the open list, as UI.Menu's item.icon. sub: what the choice does, a dim
-- line under it, as UI.Menu's; or a function giving it, read as the list opens)
-- { heading = "Paths" } and { divider = true } stand in the list as UI.Menu's. on = function() ... end: the row's own
-- check, for a list that holds more than one choice (else the row whose value is the pick is checked).
-- opts.preview(value): the value the mouse is on in the open list, shown before it is picked; nil as the list
-- closes (a pick has been set by then). label may be nil: the button alone, for a row that has the label itself.
-- The small one, for a corner of the HUD (the floor you're on, at the minimap's foot):
--   opts.small = true    shorter, and as wide as its words
--   opts.bare = true     just its words until the mouse is on it or its list is open; then the whole control
--   opts.side            where its list opens (UI.Menu's)
--   opts.align           UI.Menu's ("CENTER": the list centered over its words)
--   opts.foot            a last line under the list (UI.Menu's)
--   opts.say(value, item) -> text, color   the words shown for the pick, in a meaning color (nil: the text's)
local DROP = { tall = 24, small = 18, labelled = 22 }

function UI.Dropdown(parent, label, items, get, set, opts)
	opts = opts or {}
	local small = opts.small
	local width = not small and (opts.width or 260) or nil
	local tall = small and DROP.small or DROP.tall
	local font = small and UI.TextFont(UI.TYPE.body) or GameFontHighlight

	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width or 1, label and tall + DROP.labelled or tall)
	if label then
		f.label = UI.Text(f, label)
		f.label:SetPoint("TOPLEFT")
	end

	local preview = opts.preview
	local btn = UI.MenuButton(f, {
		plate = true, width = width, height = tall, font = font,
		menu = { fit = true, font = font, side = opts.side, align = opts.align, foot = opts.foot, onHide = preview and function() preview(nil) end },
		items = function()
			local current, list = get(), {}
			for i, item in ipairs(items) do
				local sub = item.sub
				if type(sub) == "function" then sub = sub() end
				local on = item.on
				if on == nil then on = item.value == current end
				list[i] = (item.heading or item.divider) and { heading = item.heading, divider = item.divider } or {
					text = item.text, font = item.font, icon = item.icon, sub = sub, on = on,
					enter = preview and function() preview(item.value) end,
					click = function()
						set(item.value)
						f:Refresh()
					end,
				}
			end
			return list
		end,
	})
	btn:SetPoint("BOTTOMLEFT")
	if small then
		-- As wide as its words: the frame follows the button (measured again in another font too).
		btn:HookScript("OnSizeChanged", function(self) f:SetWidth(self:GetWidth()) end)
	end
	if opts.bare then
		btn:SetBare(true)
		-- Bare, the caret alone says it opens: at rest it wears the words' ink, not the dim one.
		local look = btn.OnLook
		function btn:OnLook(s)
			look(self, s)
			if not (s.over or s.on) then Theme.Tint(self.caret, s.mark or C.text) end
		end
	end

	local function ApplyFont(fs, item)
		if small then return end
		local base, size = GameFontHighlight:GetFont()
		fs:SetFont(item and item.font or base, item and item.font and size + 2 or size, "")
	end

	function f:Refresh()
		local current, found = get(), nil
		for _, item in ipairs(items) do
			if item.value == current and not (item.heading or item.divider) then found = item end
		end
		local text, color
		if opts.say then
			text, color = opts.say(current, found)
		elseif found then
			text = found.text
		end
		btn:SetChoices(#items > 0)   -- nothing to pick from: no caret, no empty menu
		-- (nothing picked, or the pick is no longer in the list: no words)
		btn:SetLabel(text or "")
		if btn.shyPress.mark ~= color then btn:SetMark(color) end
		ApplyFont(btn.text, found)
		if small then self:SetWidth(btn:GetWidth()) end
		SetDimmed(self, not IsEnabled(opts))
		btn.dimmed = self.dimmed
	end
	function f:SetItems(other)
		items = other
		if UI.MenuOwner() == btn then UI.CloseMenu() end
		self:Refresh()
	end
	-- A dropdown is picked by clicking alone: it takes no keys (the arrow keys are chat's history) and no wheel
	-- (the wheel scrolls the page it stands on).
	AttachHelp(btn, label or "", opts)
	f.button = btn
	return f
end

-- The theme's font (Theme.FONTS), each named in its own face. The font the mouse is on in the open list is on
-- screen at once (Theme.PreviewFont); the list closed without a pick puts the worn one back. It shows the font
-- worn whenever a preset or anything else changes it.
--   UI.FontPicker(parent, opts)   -- opts: UI.Dropdown's (width, desc, disabled), label ("Font"), onPick(key)
local pickers = setmetatable({}, { __mode = "k" })

function UI.FontPicker(parent, opts)
	opts = opts or {}
	local items = {}
	for _, font in ipairs(Theme.FONTS) do items[#items + 1] = { value = font.key, text = font.name, font = font.file } end
	local o = {}
	for key, value in pairs(opts) do o[key] = value end
	o.preview = Theme.PreviewFont
	o.desc = opts.desc or "The lettering of every title, header and button."
	local f = UI.Dropdown(parent, opts.label or "Font", items, Theme.Font, function(key)
		Theme.SetFont(key)
		if opts.onPick then opts.onPick(key) end
	end, o)
	f:Refresh()
	pickers[f] = true
	return f
end

Shy:On("SHY_THEME", function()
	for picker in pairs(pickers) do picker:Refresh() end
end)

-- A swatch of a bar's fill: a bar as the HUD's, filled with `file` in your color (the Bar fill pick's preview).
--   local swatch = UI.FillSwatch(parent, width, height); swatch:SetFill(file)
function UI.FillSwatch(parent, width, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	UI.Skin(f, C.bg, Theme.skin.metal)
	f.fill = f:CreateTexture(nil, "ARTWORK")
	f.fill:SetPoint("TOPLEFT", 1, -1)
	f.fill:SetPoint("BOTTOMLEFT", 1, 1)
	f.fill:SetWidth((width - 2) * 0.72)
	f.fill:SetHorizTile(true)
	Theme.Tint(f.fill, Theme.Accent)
	function f:SetFill(file)
		UI.Mipped(self.fill, file, "REPEAT", "CLAMP")
		self.fill:SetHorizTile(true)
	end
	return f
end

-- Two slots at their true size, one empty and one holding a picture (your attack's), in a finish and a look
-- of their own: the pick seen before it is made. f:SetStyle(key, look); nil: the pick's, the theme's.
local SWATCH_SPELL = 6603   -- Attack
function UI.SlotSwatch(parent)
	local Slot = Shy.Slot
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(2 * Slot.SIZE + Slot.GAP, Slot.SIZE)
	f.slots, f.icons = {}, {}
	local picture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(SWATCH_SPELL) or "Interface\\Icons\\INV_Misc_QuestionMark"
	for i = 1, 2 do
		local tile = CreateFrame("Frame", nil, f)
		tile:SetSize(Slot.SIZE, Slot.SIZE)
		tile:SetPoint("LEFT", (i - 1) * (Slot.SIZE + Slot.GAP), 0)
		tile:EnableMouse(true)   -- a finish's light under the mouse shows here too
		local icon = tile:CreateTexture(nil, "BORDER")
		icon:SetAllPoints()
		if i == 2 then icon:SetTexture(picture) end
		f.icons[i] = icon
		f.slots[i] = Slot.New(tile, { icon = icon, size = Slot.SIZE })
	end
	f.slots[1]:Empty(true)
	function f:SetStyle(key, look)
		for i, slot in ipairs(self.slots) do slot:Set({ icon = self.icons[i], size = Slot.SIZE, style = key, look = look }) end
	end
	return f
end

-- Color swatch. get() -> r, g, b ; set(r, g, b)

function UI.OpenColorPicker(r, g, b, callback)
	local function picked() callback(ColorPickerFrame:GetColorRGB()) end
	local function cancel() callback(r, g, b) end
	ColorPickerFrame:SetupColorPickerAndShow({
		r = r, g = g, b = b, hasOpacity = false,
		swatchFunc = picked, cancelFunc = cancel,
	})
end

function UI.ColorSwatch(parent, label, get, set, opts)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(20)
	local swatch = CreateFrame("Frame", nil, b)
	swatch:SetSize(30, 18)
	swatch:SetPoint("LEFT")
	UI.Skin(swatch)
	b.text = UI.Text(b, label)
	b.text:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
	b:SetWidth(38 + b.text:GetStringWidth())
	UI.KeyWords(b, function(self) self:SetWidth(38 + self.text:GetStringWidth()) end)

	function b:Refresh()
		local r, g, bb = get()
		UI.SetFill(swatch, { r, g, bb, 1 })
		SetDimmed(self, not IsEnabled(opts))
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		UI.OpenColorPicker(get(), function(r, g, bb) set(r, g, bb); self:Refresh() end)
	end)
	b:SetScript("OnEnter", function() UI.SetBorder(swatch, C.hot) end)
	b:SetScript("OnLeave", function() UI.SetBorder(swatch, C.border) end)
	AttachHelp(b, label, opts)
	return b
end

-- Tabs. Returns a frame with :Select(i); onSelect(i) is called on change.
--
-- On a page the tabs sit on a thin rule with an accent line under the open one. In a window's title
-- strip, pass the window's UI.Panel as `strip` and anchor the tabs to the strip's foot: they then sit
-- on the panel's own accent line, and the open tab is the lit stretch of it.
--   local tabs = UI.Tabs(header, labels, onSelect, nil, 17, box)   -- box: a UI.Panel with a title
--   tabs:SetPoint("BOTTOMLEFT", 230, 0)
-- opts, the seventh: `tall`, the tabs' height (30), and `mid`, where their words stand down from their top (a
-- piece's strip: UI.HEAD_MID); the open tab's glow rises no higher than the tabs.
-- A strip whose tabs come and go (a window's conversations):
--   tabs:SetLabels(labels)   other tabs in place of these; returns the tabs, for scripts of the caller's own
--   tabs:SetTint(i, color)   tab i's lit stretch and glow in this color (nil: the theme's)
--   tabs:SetInk(i, open, rest)  tab i's words in colors of their own, open (or under the mouse) and at rest (nil: the strip's)
--   tabs:SetCount(i, n)      a quiet dim count after tab i's words (nil: none); SetBadge is the gold one, for attention
--   tabs:SetMark(i, glyph, color)  a small glyph right after tab i's words (the spec you're in: a tick); nil: none
--   tabs:SetLocked(i, why)   tab i shut: its words dim, a click does nothing, its hover says `why`. nil: open again
--   tabs:SetRoom(width)      the most they take: past it they scroll (the wheel; the open tab is kept in view),
--                            and an edge they run past is shaded, the strip's face thickening over them, a click
--                            there scrolling that way. tabs.overflow says whether they do
--   tabs:ScrollBy(dx)        scrolls them dx along (held within what there is)
--   tabs:Reveal(i)           scrolls tab i into view

-- An edge that tabs run past (a strip scrolled along): the strip's own face thickening over them, and at the very edge
-- a glint in your color, held to read on that face (drawn lighter on a dark strip, darker on a light one, just far
-- enough: Theme.Legible), so it shows there is more that way. UI.EdgeArt makes the two on a frame along its `side`;
-- UI.PaintEdge paints them for a face of r, g, b (again as the theme changes).
-- The face's and the glint's alpha at the edge, and how far it stands off the face. The glint reaches half way
-- across: to the frame's middle, whatever size the frame takes (nothing is measured, at build or after).
local EDGE = { face = 0.95, glint = 0.5, ratio = 3, OTHER = { LEFT = "RIGHT", RIGHT = "LEFT" } }

function UI.EdgeArt(frame, side)
	local fill = frame:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetColorTexture(1, 1, 1, 1)
	local glint = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	glint:SetPoint("TOP" .. side)
	glint:SetPoint("BOTTOM" .. EDGE.OTHER[side], frame, "BOTTOM")
	glint:SetColorTexture(1, 1, 1, 1)
	return fill, glint
end

function UI.PaintEdge(fill, glint, side, r, g, b)
	local ar, ag, ab = Theme.AccentSolid()
	local ir, ig, ib = Theme.Legible(ar, ag, ab, r, g, b, EDGE.ratio)
	if side == "LEFT" then
		Shy.Gradient(fill, "HORIZONTAL", r, g, b, EDGE.face, r, g, b, 0)
		Shy.Gradient(glint, "HORIZONTAL", ir, ig, ib, EDGE.glint, ir, ig, ib, 0)
	else
		Shy.Gradient(fill, "HORIZONTAL", r, g, b, 0, r, g, b, EDGE.face)
		Shy.Gradient(glint, "HORIZONTAL", ir, ig, ib, 0, ir, ig, ib, EDGE.glint)
	end
end

-- GLOW the height of the open tab's glow in a title strip; FADE how much of the room tabs that run past it fade
-- out over; WHEEL how far a notch of the wheel scrolls them; WASH how much of the accent the open tab's glow lays
-- under its words. MARK: a mark's size after a tab's words; SHUT: a locked tab's alpha.
local TAB = { GLOW = 28, FADE = 24, WHEEL = 40, WASH = 0.35, MARK = 12, SHUT = 0.55 }
-- A tab clicked: its page opens (what the page builds is timed with it).
TAB.Picked = Shy.Clocked("ui: a tab picked", function(self)
	if self.locked then return end
	Sound("IG_CHARACTER_INFO_TAB")
	self.shyTabs:Select(self.shyTab)
end)

-- What a tab's words stand on: the window's strip as its look paints it, or the panel on a page.
local function PanelFace()
	local p = C.panel
	return p[1], p[2], p[3], 1
end

local function StripLight(tab, panel, tall)
	local glow = tab:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(glow, UI.GLOSS)
	glow:SetTexCoord(0, 1, 1, 0)   -- flipped: light from below
	glow:SetPoint("BOTTOMLEFT", 0, 2)
	glow:SetPoint("BOTTOMRIGHT", 0, 2)
	glow:SetHeight(math.min(TAB.GLOW, tall - 2))
	Theme.Tint(glow, C.hot)
	local mark = UI.LineMark(panel, panel.shyLine)
	mark:Span(tab)
	return glow, mark
end

UI.ROOM_TABS = 14   -- the words' size on a room's tabs (the /shy window's, the theme's)
function UI.Tabs(parent, labels, onSelect, width, size, strip, opts)
	opts = opts or {}
	local tall = opts.tall or 30
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(tall)
	f.shyTall = tall   -- (its own height: a look's title bar may hold it shorter, UI.HeadBand)
	f.tabs = {}
	f.scroll = 0
	local sides = opts.sides or (size and size < 17 and 20 or 28)
	local gap = opts.gap or 4   -- between one tab and the next
	local face = PanelFace
	if strip then
		face = strip.shyStripFace or function() return Color(strip.shyStripColor or C.panel) end
	end
	-- (`mid` may be a function: a piece's strip whose words move with the look, UI.HeadDrop. f:Restand after.)
	local function Mid()
		if type(opts.mid) == "function" then return opts.mid() end
		return opts.mid
	end
	local function Make(i, label)
		local t = CreateFrame("Button", nil, f)
		t.text = UI.TitleText(t, label, size or UI.TYPE.figure, C.text)
		-- Its words held to read on what they stand on (the contrast floor), the open one's on its glow too:
		-- made once, worked out again only as the theme or the look changes.
		t.inkRest = UI.KeyFloor(C.dim, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkHot = UI.KeyFloor(C.text, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkOpen = UI.KeyFloor(C.text, UI.KeySeen(t, face, strip and TAB.WASH or 0), Theme.LC_LABEL)
		if opts.mid then
			t.text:SetPoint("CENTER", t, "TOP", 0, -Mid())
		else
			t.text:SetPoint("CENTER", 0, 2)
		end
		t:SetSize(t.text:GetStringWidth() + sides, tall)
		if strip then
			t.glow, t.bar = StripLight(t, strip, tall)
			strip.shyLine.shyMarks:SetFrameLevel(f:GetFrameLevel() + 3)   -- the open tab's mark over the tabs
		else
			t.bar = UI.HeadLine(t)
			t.bar:SetPoint("BOTTOMLEFT")
			t.bar:SetPoint("BOTTOMRIGHT")
		end
		t.shyTabs, t.shyTab = f, i
		t:SetScript("OnClick", TAB.Picked)
		t:SetScript("OnEnter", function(self)
			if self.locked then
				UI.Tip(self, self.text:GetText(), self.locked, { side = "TOP" })
				return
			end
			if f.selected ~= i then Theme.Ink(self.text, self.inkHot) end
		end)
		t:SetScript("OnLeave", function(self)
			UI.TipHide(self)
			if f.selected ~= i and not self.locked then Theme.Ink(self.text, self.inkRest) end
		end)
		f.tabs[i] = t
		return t
	end
	-- Each shown tab after the one before it, less the scroll; with a room, cut to it and faded where cut.
	local Shade
	local function Line()
		local total = 0
		for _, t in ipairs(f.tabs) do
			if t:IsShown() then total = total + t:GetWidth() + gap end
		end
		local room = f.room
		f.overflow = room ~= nil and total - gap > room + 0.5
		f.scroll = f.overflow and math.max(0, math.min(f.scroll, total - gap - room)) or 0
		local at = -f.scroll
		for _, t in ipairs(f.tabs) do
			if t:IsShown() then
				t:ClearAllPoints()
				t:SetPoint("LEFT", at, 0)
				at = at + t:GetWidth() + gap
			end
		end
		if not room then
			f:SetWidth(math.max(1, total))
			Shade(false, false)
			return
		end
		f:SetWidth(math.max(1, math.min(total, room)))
		f:EnableMouseWheel(f.overflow)
		Shade(f.scroll > 0.5, f.overflow and total - gap - f.scroll > room + 0.5)
	end
	-- The edges the tabs run past: the strip's own face thickening over them, a click scrolling that way.
	function Shade(left, right)
		if not (left or right or f.shades) then return end
		if not f.shades then
			f.shades = {}
			for i, side in ipairs({ "LEFT", "RIGHT" }) do
				local s = CreateFrame("Button", nil, f)
				s:SetPoint("TOP" .. side)
				s:SetPoint("BOTTOM" .. side)
				s:SetWidth(TAB.FADE)
				s:SetFrameLevel(f:GetFrameLevel() + 6)
				s.fill, s.glint = UI.EdgeArt(s, side)
				s.way = i == 1 and -1 or 1
				s:SetScript("OnClick", function(self) f:ScrollBy(self.way * TAB.WHEEL * 2) end)
				s:Hide()
				f.shades[i] = s
			end
			Shy:On("SHY_THEME", function() if f.room and not Shy.WhenSeen(f, f, Line) then Line() end end)
		end
		local r, g, b = face()
		for i, on in ipairs({ left == true, right == true }) do
			local s = f.shades[i]
			s:SetShown(on)
			if on then UI.PaintEdge(s.fill, s.glint, i == 1 and "LEFT" or "RIGHT", r, g, b) end
		end
	end
	function f:ScrollBy(dx)
		self.scroll = self.scroll + dx
		Line()
	end
	-- Their words at another size (a look's title bar holds smaller ones), each tab as wide as its words; nil: their own.
	f.shyText = size or 17
	function f:SetTextSize(px)
		px = px or self.shyText
		if self.shyTextNow == px then return end
		self.shyTextNow = px
		for _, t in ipairs(self.tabs) do
			local font, _, flags = t.text:GetFont()
			if font then t.text:SetFont(font, px, flags) end
			t:SetWidth(t.text:GetStringWidth() + sides)
		end
		Line()
	end
	-- Each tab as wide as its words again: the UI's font changed under them.
	function f:Measure()
		for _, t in ipairs(self.tabs) do t:SetWidth(t.text:GetStringWidth() + sides) end
		Line()
	end
	f:SetScript("OnMouseWheel", function(self, delta) self:ScrollBy(-delta * TAB.WHEEL) end)
	for i, label in ipairs(labels) do Make(i, label) end
	if not strip then
		local rule = f:CreateTexture(nil, "BACKGROUND")
		Theme.Paint(rule, C.border, UI.RULE.faint)
		rule:SetSize(width or 580, 1)
		rule:SetPoint("BOTTOMLEFT")
		f.rule = rule   -- (its owner may run it to another width)
	end
	Line()

	-- A strip's marks stand on the panel's line, not on the tabs: they show for the open tab alone, and only while the
	-- tabs are shown (tabs put away leave no lines behind).
	local function TabMarks()
		local shown = f:IsShown()
		for j, t in ipairs(f.tabs) do
			if strip then t.bar:SetShown(shown and t:IsShown() and j == f.selected) end
		end
	end
	f:HookScript("OnShow", TabMarks)
	f:HookScript("OnHide", TabMarks)
	TabMarks()
	function f:Select(i)
		self.selected = i
		for j, t in ipairs(self.tabs) do
			t.bar:SetShown(j == i and (not strip or self:IsShown()))
			if t.glow then t.glow:SetShown(j == i) end
			Theme.Ink(t.text, j == i and t.inkOpen or t.inkRest)
		end
		if self.room then self:Reveal(i) end
		onSelect(i)
	end
	function f:Reveal(i)
		local t = self.tabs[i]
		if not (t and t:IsShown() and self.overflow) then return end
		local x = 0
		for j = 1, i - 1 do
			if self.tabs[j]:IsShown() then x = x + self.tabs[j]:GetWidth() + gap end
		end
		-- Clear of the fade on either side, unless it is the first or last.
		local w = t:GetWidth()
		if x - self.scroll < (x > 0 and TAB.FADE or 0) then
			self.scroll = x - (x > 0 and TAB.FADE or 0)
		elseif x + w - self.scroll > self.room - TAB.FADE then
			self.scroll = x + w - self.room + TAB.FADE
		end
		Line()
	end
	function f:SetRoom(room)
		if self.room == room then return end
		self.room = room
		self:SetClipsChildren(room ~= nil)
		Line()
		if self.selected then self:Reveal(self.selected) end
	end
	-- Tab i's words in a color of their own (a whisper's): `open` while it is the open one or under the mouse, `rest`
	-- otherwise. nil: the strip's inks again.
	function f:SetInk(i, open, rest)
		local t = self.tabs[i]
		if not t then return end
		if not t.made then t.made = { t.inkRest, t.inkHot, t.inkOpen } end
		if open then
			t.inkRest, t.inkHot, t.inkOpen = rest or open, open, open
		else
			t.inkRest, t.inkHot, t.inkOpen = t.made[1], t.made[2], t.made[3]
		end
		Theme.Ink(t.text, self.selected == i and t.inkOpen or t.inkRest)
	end
	function f:SetTint(i, color)
		local t = self.tabs[i]
		if not (t and t.glow) then return end
		t.bar.shyColor = color or Theme.light
		Theme.Tint(t.bar, t.bar.shyColor, 1)
		Theme.Tint(t.glow, color or C.hot)
	end
	-- Other tabs in place of these (a window's conversations come and go): a tab is made for each label
	-- beyond those made before, the rest are hidden. Nothing is selected again: Select once they are set.
	-- Returns the tabs, so the caller can give a new one scripts of its own.
	function f:SetLabels(list)
		for i, label in ipairs(list) do
			local t = self.tabs[i] or Make(i, label)
			t.text:SetText(label)
			t.badgeWidth = nil
			t:SetWidth(t.text:GetStringWidth() + sides + (t.badge and t.badge:IsShown() and 24 or 0))
			t:Show()
		end
		for i = #list + 1, #self.tabs do
			self.tabs[i]:Hide()
			if self.tabs[i].badge then self.tabs[i].badge:Hide() end
		end
		if self.selected and self.selected > #list then self.selected = nil end
		Line()
		TabMarks()
		return self.tabs
	end
	-- Each tab as wide as its words: measured again in another font, the ones after it moved along.
	UI.KeyWords(f, function(self)
		for _, t in ipairs(self.tabs) do
			t.badgeWidth = nil
			t:SetWidth(t.text:GetStringWidth() + sides + (t.badge and t.badge:IsShown() and 24 or 0))
		end
		Line()
	end)
	-- A count on a tab (unread replies): gold, after the words. The tab grows to hold it and the
	-- tabs after it move along; nothing is shown for zero.
	-- A quiet count after a tab's words (how many it holds), dim; the tab grows for it. nil: none.
	-- A tab's room for what follows its words (a quiet count, a badge): the tab grows by it and the words step left by
	-- half of it, so words and all sit in the tab's middle. One place for both, so neither undoes the other's room.
	local function Fit(t)
		if t.badge then
			-- The badge after the count when there is one, else after the words.
			t.badge:ClearAllPoints()
			t.badge:SetPoint("LEFT", (t.count and t.count:IsShown()) and t.count or (t.mark and t.mark:IsShown() and t.mark)
				or t.text, "RIGHT", 6, 0)
		end
		-- (Words, then the mark, then the count, then the badge.)
		local after = t.text
		local room = 0
		if t.mark and t.mark:IsShown() then
			room = room + TAB.MARK + 4
			after = t.mark
		end
		if t.count then
			t.count:ClearAllPoints()
			t.count:SetPoint("LEFT", after, "RIGHT", 4, 0)
		end
		if t.count and t.count:IsShown() then room = room + t.count:GetStringWidth() + 4 end
		if t.badge and t.badge:IsShown() then room = room + 24 end
		local want = t.text:GetStringWidth() + sides + room
		if t.fitted == want and t.fittedRoom == room then return end
		t.fitted, t.fittedRoom = want, room
		t.text:ClearAllPoints()
		if opts.mid then
			t.text:SetPoint("CENTER", t, "TOP", -room / 2, -Mid())
		else
			t.text:SetPoint("CENTER", -room / 2, 2)
		end
		t:SetWidth(want)
		Line()
	end
	-- The words stood again where `mid` says now (the look changed).
	function f:Restand()
		for _, t in ipairs(self.tabs) do
			t.fitted = nil
			Fit(t)
		end
	end
	function f:SetMark(i, glyph, color)
		local t = self.tabs[i]
		if not t then return end
		if not t.mark then
			t.mark = t:CreateTexture(nil, "OVERLAY")
			t.mark:SetPoint("LEFT", t.text, "RIGHT", 4, 0)
		end
		if glyph then
			UI.Mipped(t.mark, glyph)
			UI.GlyphFit(t.mark, TAB.MARK)
			Theme.Tint(t.mark, color or C.text)
		end
		if t.mark:IsShown() ~= (glyph ~= nil) or glyph then
			t.mark:SetShown(glyph ~= nil)
			Fit(t)
		end
	end
	function f:SetLocked(i, why)
		local t = self.tabs[i]
		if not t then return end
		t.locked = why
		t:SetAlpha(why and TAB.SHUT or 1)
		if why then Theme.Ink(t.text, t.inkRest) end
	end
	function f:SetCount(i, n)
		local t = self.tabs[i]
		if not t then return end
		if not t.count then
			t.count = UI.Words(t, UI.NameFont(UI.TYPE.small), C.dim)
			t.count:SetPoint("LEFT", t.text, "RIGHT", 4, 0)
		end
		local text = n and tostring(n) or ""
		if t.count:GetText() == text and t.count:IsShown() == (n ~= nil) then return end
		t.count:SetText(text)
		t.count:SetShown(n ~= nil)
		Fit(t)
	end
	function f:SetBadge(i, n)
		local t = self.tabs[i]
		if not t then return end
		if not t.badge then
			local badge = CreateFrame("Frame", nil, t)
			badge:SetSize(18, 18)
			badge.bg = badge:CreateTexture(nil, "BACKGROUND")
			badge.bg:SetAllPoints()
			Theme.Paint(badge.bg, C.alert)
			badge.text = UI.Text(badge, "", UI.TYPE.note, true, C.onAlert)
			badge.text:SetShadowColor(0, 0, 0, 0)   -- no shadow under dark text on gold
			Theme.Centre(badge.text, badge)
			t.badge = badge
		end
		local shown = (n or 0) > 0
		t.badge:SetShown(shown)
		t.badge.text:SetText(shown and n or "")
		Fit(t)
	end
	return f
end

-- Rail: a window's rooms down its left side, one open at a time: a column flush with the window's edge (the
-- caller draws the rule down its right), the rows edge to edge. A row is its glyph, its name and a few words
-- under that (what it holds now), with a check at its right end once it is done. Rows may stand in groups, each
-- under a quiet caption. The open one is lifted: a bar of your color down the column's edge with the color
-- washing in from there, its glyph lit and glowing. Under the mouse a row lifts a little. A click opens a row.
--   local rail = UI.Rail(parent, onSelect, opts)   -- opts.width (220), opts.height;
--                                                  -- opts.again: a click on the open row tells onSelect again
--   rail:SetItems({ { key = "theme", label = "Theme", sub = "Forged", glyph = "star" }, { caption = "Your screen" }, ... })
--                              -- top down, made as needed; an item with a caption alone heads a group. An item's
--                              -- step (a number) stands in its glyph's place as the family's numbered pin
--                              -- (UI.NumberMark), lit in your color while the row is open: a walk's pages in order
--   rail:SetSubs({ theme = "Forged", ... })   -- the words under each again, by key (a pick changed)
--   rail:Select(key, quiet)    -- open it, and onSelect(key) unless quiet
--   rail:SetDone(key, done)    -- checked off, or not
--   rail:SetFlag(key, n, color)   -- a number on the family's pin at the row's right end (UI.NumberMark), lit in
--                              -- color (C.bad unless told): something there wants a look. nil or 0 takes it away
--   rail:SetKids(key, { { key = "moving", label = "How you move" }, ... })   -- what a row holds, a line each: they
--                              -- hang under it on a fine branch while it is open (unfolding as it opens, folding
--                              -- as another does; a click on the open row folds or unfolds them, a caret at its
--                              -- right turning with them); a click on one tells opts.onKid(key, kid). A third
--                              -- argument, held: not laid out yet, as a SetItems follows that lays it out
--   rail:SetKid(kid)           -- the one in view: marked on the branch, its words lit
--   rail.selected              -- the open row's key;   rail.tall: how far down its rows reach
--   UI.GlyphArt(texture, name) -- a glyph by name on a texture, sized as it was drawn for: a hover glyph
--                              -- (Shy.Hover.GLYPHS), a menu glyph (UI.MENU_GLYPHS), else a file's path (sized by
--                              -- the caller). Returns the size it gave, or nil for a file
-- A row, a caption, the glyph's middle and where the words begin from a row's left; a glyph's size by its sheet.
-- KID: a held line's height; TICK: its branch's length; FOLD: seconds to unfold or fold; CARET: the caret's size.
local RAIL = { ROW = 40, CAPTION = 26, MID = 24, WORDS = 46, HOVER = 14, MENU = 16, KID = 26, TICK = 12, FOLD = 0.22, PIN = 22,
	CARET = 10, lists = setmetatable({}, { __mode = "k" }) }

function UI.GlyphArt(texture, name)
	local Hover = Shy.Hover
	if not RAIL.hovers and Hover then
		RAIL.hovers = { check = true }
		for _, glyph in ipairs(Hover.GLYPHS) do RAIL.hovers[glyph] = true end
	end
	if RAIL.hovers and RAIL.hovers[name] then
		Hover.Glyph(texture, name, RAIL.HOVER)
		texture:SetSize(RAIL.HOVER, RAIL.HOVER)
		return RAIL.HOVER
	elseif MENU_CELL[name] then
		local layer = UI.MenuGlyph(name)[1]
		UI.Mipped(texture, layer[1])
		texture:SetTexCoord(layer.coords[1], layer.coords[2], layer.coords[3], layer.coords[4])
		texture:SetSize(RAIL.MENU, RAIL.MENU)
		return RAIL.MENU
	end
	UI.Mipped(texture, name)
	texture:SetTexCoord(0, 1, 0, 1)
end

-- A page coming up: its alpha from none to what it had over `seconds`, in a straight line. One driver steps
-- every page fading in: one alpha set a frame on each, whatever it holds, and it rests when none is. (An
-- animation begun on a page went through all it holds, the pages out of sight too: 40 ms on a full room.)
-- frame.shyFade is its fade: { spent, span, to }, kept for the next.
local FADE_IN = { going = {} }
function FADE_IN.Step(elapsed)
	local left = false
	for frame, fade in pairs(FADE_IN.going) do
		fade.spent = fade.spent + elapsed
		if fade.spent >= fade.span then
			FADE_IN.going[frame] = nil
			frame:SetAlpha(fade.to)
		else
			frame:SetAlpha(fade.to * fade.spent / fade.span)
			left = true
		end
	end
	return left
end
-- A fade cut short: the page whole at once.
function FADE_IN.Done(frame)
	local fade = FADE_IN.going[frame]
	if not fade then return end
	FADE_IN.going[frame] = nil
	frame:SetAlpha(fade.to)
end
function UI.FadeIn(frame, seconds)
	if frame.shyOut and frame.shyOut:IsPlaying() then frame.shyOut:Stop() end
	local fade = frame.shyFade
	if not fade then
		fade = {}
		frame.shyFade = fade
	end
	-- (Begun again while it fades: to where it was going.)
	if not FADE_IN.going[frame] then
		-- A secret alpha (a range fade on it or a parent) can't be stepped: it just shows.
		local to = frame:GetAlpha()
		if issecretvalue(to) then return end
		fade.to = to
	end
	fade.spent, fade.span = 0, math.max(seconds or 0, 0.01)
	FADE_IN.going[frame] = fade
	frame:SetAlpha(0)
	if not FADE_IN.driver then
		FADE_IN.driver = Shy.Driver(CreateFrame("Frame"), "ui: a page faded in", FADE_IN.Step)
	end
	FADE_IN.driver:Wake()
end

-- A piece going: its alpha to none over `seconds`, then hidden, then `done()`. Shown again first (UI.FadeIn or
-- UI.StayIn), it stays. Already going, it goes on as it was.
function UI.FadeOut(frame, seconds, done)
	frame.shyGone = done
	FADE_IN.Done(frame)
	if not frame:IsShown() then
		if done then done() end
		return
	end
	local out = frame.shyOut
	if not out then
		out = frame:CreateAnimationGroup()
		local alpha = out:CreateAnimation("Alpha")
		alpha:SetFromAlpha(1)
		alpha:SetToAlpha(0)
		alpha:SetDuration(seconds)
		out:SetScript("OnFinished", function()
			frame:Hide()
			local gone = frame.shyGone
			frame.shyGone = nil
			if gone then gone() end
		end)
		frame.shyOut = out
	end
	if not out:IsPlaying() then out:Play() end
end

-- Whether a piece is going (UI.FadeOut).
function UI.Going(frame)
	return frame.shyOut ~= nil and frame.shyOut:IsPlaying()
end

-- A piece that was going stays: whole again at once.
function UI.StayIn(frame)
	if frame.shyOut and frame.shyOut:IsPlaying() then
		frame.shyGone = nil
		frame.shyOut:Stop()
	end
	frame:Show()
end

function UI.Rail(parent, onSelect, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(opts.width or 220, opts.height or 400)
	f.rows, f.captions, f.done, f.byKey, f.tall = {}, {}, {}, {}, 0
	f.order = {}             -- what stands down the rail, top down: { row = } or { caption = }
	f.kids, f.share, f.goal = {}, {}, {}   -- by row's key: its held lines; how far they are unfolded (0 to 1); where to

	local function Row()
		local row = CreateFrame("Button", nil, f)
		row:SetHeight(RAIL.ROW)
		-- The lift under the open row and the one under the mouse; over it the open row's wash, your color in
		-- from its left edge, and the bar of it there.
		row.lift = row:CreateTexture(nil, "BACKGROUND")
		row.lift:SetAllPoints()
		row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		row.wash:SetAllPoints()
		row.wash:SetColorTexture(1, 1, 1, 1)
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetWidth(3)
		row.bar:SetPoint("TOPLEFT")
		row.bar:SetPoint("BOTTOMLEFT")
		row.bar:SetColorTexture(1, 1, 1, 1)
		row.glow = row:CreateTexture(nil, "ARTWORK")
		row.glow:SetTexture(B.GLOW)
		row.glow:SetBlendMode("ADD")
		row.glow:SetSize(RAIL.ROW + 6, RAIL.ROW + 6)
		row.glow:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
		row.glyph = row:CreateTexture(nil, "OVERLAY")
		row.glyph:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
		row.check = row:CreateTexture(nil, "OVERLAY")
		UI.Mipped(row.check, Shy.MEDIA .. "GlyphCheck")
		row.check:SetSize(12, 12)
		row.check:SetPoint("RIGHT", -12, 0)
		-- The caret of a row that holds lines: across while they are folded, down once they hang.
		row.caret = row:CreateTexture(nil, "OVERLAY")
		UI.Mipped(row.caret, Shy.Skin.GLYPH.caret)
		row.caret:SetSize(RAIL.CARET, RAIL.CARET)
		row.caret:SetPoint("RIGHT", -12, 0)
		row.label = UI.TitleText(row, "", UI.TYPE.title, C.dim)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.sub:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
		row.sub:SetPoint("RIGHT", row, "RIGHT", -10, 0)
		row.sub:SetJustifyH("LEFT")
		row.sub:SetWordWrap(false)
		-- What it holds: a frame under it that cuts its lines to how far they are unfolded.
		row.hold = CreateFrame("Frame", nil, f)
		row.hold:SetClipsChildren(true)
		row.hold:SetPoint("TOPLEFT", row, "BOTTOMLEFT")
		row.hold:SetPoint("RIGHT", f, "RIGHT")
		row.hold:SetHeight(1)
		row.hold:Hide()
		row.hold.lines = {}
		row.hold.trunk = row.hold:CreateTexture(nil, "ARTWORK")
		row.hold.trunk:SetWidth(1)
		row:SetScript("OnClick", function(self)
			if f.selected == self.key and f.kids[self.key] then   -- the open row: what it holds folds or unfolds
				Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
				f:Fold(self.key, f.goal[self.key] == 1)
				return
			end
			if f.selected == self.key and not opts.again then return end
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			f:Select(self.key)
		end)
		-- (f.over: the key of the row under the mouse, for whoever does work ahead for what you may pick)
		row:SetScript("OnEnter", function(self)
			self.hover = true
			f.over = self.key
			f:Paint()
		end)
		row:SetScript("OnLeave", function(self)
			self.hover = false
			if f.over == self.key then f.over = nil end
			f:Paint()
		end)
		f.rows[#f.rows + 1] = row
		return row
	end

	-- A held line: its words where a row's begin, a tick from the branch to them, a mark on the branch while it is
	-- the one in view.
	local function Line(row, i)
		local line = row.hold.lines[i]
		if line then return line end
		line = CreateFrame("Button", nil, row.hold)
		line:SetHeight(RAIL.KID)
		line:SetPoint("TOPLEFT", 0, -(i - 1) * RAIL.KID)
		line:SetPoint("RIGHT")
		line.lift = line:CreateTexture(nil, "BACKGROUND")
		line.lift:SetAllPoints()
		line.tick = line:CreateTexture(nil, "ARTWORK")
		line.tick:SetHeight(1)
		line.tick:SetWidth(RAIL.TICK)
		line.tick:SetPoint("LEFT", RAIL.MID, 0)
		line.mark = line:CreateTexture(nil, "OVERLAY")
		line.mark:SetSize(3, RAIL.KID - 10)
		line.mark:SetPoint("CENTER", line, "LEFT", RAIL.MID, 0)
		line.mark:SetColorTexture(1, 1, 1, 1)
		line.label = UI.Text(line, "", UI.TYPE.body)
		line.label:SetPoint("LEFT", RAIL.WORDS, 0)
		line.label:SetPoint("RIGHT", -12, 0)
		line.label:SetJustifyH("LEFT")
		line.label:SetWordWrap(false)
		line:SetScript("OnClick", function(self)
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			f.kid = self.key
			f:Paint()
			if opts.onKid then opts.onKid(row.key, self.key) end
		end)
		line:SetScript("OnEnter", function(self)
			self.hover = true
			f:Paint()
		end)
		line:SetScript("OnLeave", function(self)
			self.hover = false
			f:Paint()
		end)
		row.hold.lines[i] = line
		return line
	end

	local function Caption()
		local fs = UI.Text(f, "", UI.TYPE.note, true, C.dim)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs.rule = f:CreateTexture(nil, "ARTWORK")
		fs.rule:SetHeight(1)
		Theme.Paint(fs.rule, C.border, UI.RULE.faint)
		f.captions[#f.captions + 1] = fs
		return fs
	end

	-- Every row as it stands: open, done, under the mouse, or none of them; and the lines it holds.
	-- (Asked at every coming and going of the mouse: only a row, or a line, that stands otherwise than it was
	-- last painted is painted. Every row painted each time was some fifteen colors a row through the theme
	-- and two color objects for its wash, for one row's change.)
	function f:Paint()
		local r, g, b = Theme.Accent()
		for _, row in ipairs(self.rows) do
			local on, done = self.selected == row.key, row.key and self.done[row.key]
			local holds = row.key and self.kids[row.key] ~= nil
			local state = (on and 1 or 0) + (row.hover and 2 or 0) + (done and 4 or 0) + (holds and 8 or 0)
			local was = row.painted
			if not was then
				was = {}
				row.painted = was
			end
			local same = was.state == state and was.key == row.key and was.r == r and was.g == g and was.b == b
			if row.key then
				for _, line in ipairs(row.hold.lines) do
					local lit = line.key ~= nil and line.key == self.kid and on
					local stands = (lit and 1 or 0) + (line.hover and 2 or 0)
					if line.painted ~= stands then
						line.painted = stands
						line.lift:SetShown(line.hover or false)
						Theme.Paint(line.lift, C.row, 0.5)
						Theme.Paint(line.tick, C.border, UI.RULE.line)
						line.mark:SetShown(lit)
						Theme.Tint(line.mark, Theme.Accent)
						Theme.Ink(line.label, lit and C.head or line.hover and C.text or C.dim)
					end
				end
			end
			if row.key and not same then
				was.state, was.key, was.r, was.g, was.b = state, row.key, r, g, b
				row.lift:SetShown(on or row.hover or false)
				Theme.Paint(row.lift, C.row, on and 1 or 0.5)
				row.wash:SetShown(on)
				Shy.Gradient(row.wash, "HORIZONTAL", r, g, b, 0.18, r, g, b, 0.02)
				row.bar:SetShown(on)
				Theme.Tint(row.bar, Theme.Accent)
				Theme.Tint(row.glow, Theme.Accent, 0.4)
				row.glow:SetShown(on)
				Theme.Tint(row.glyph, on and Theme.light or row.hover and C.text or C.dim)
				if row.step then row.number:Set(row.step, on) end
				Theme.Ink(row.label, on and C.head or (done or row.hover) and C.text or C.dim)
				Theme.Ink(row.sub, on and C.text or C.dim)
				Theme.Tint(row.check, C.good)
				row.check:SetShown(done and not on and not holds or false)
				row.caret:SetShown(holds)
				Theme.Tint(row.caret, (on or row.hover) and C.text or C.dim, on and 1 or 0.7)
				Theme.Paint(row.hold.trunk, C.border, UI.RULE.line)
			end
		end
	end

	-- A row's words: its name alone on the row's middle, or over the few words under it.
	local function Words(row, sub)
		-- (Kept up several times a second: re-anchored only when the words change.)
		if row.said == (sub or "") then return end
		row.said = sub or ""
		row.sub:SetText(sub or "")
		row.sub:SetShown(sub ~= nil and sub ~= "")
		row.label:ClearAllPoints()
		-- (Both sides at one height: two sides at two heights leave which one holds to the game.)
		local up = row.sub:IsShown() and 7 or 0
		row.label:SetPoint("LEFT", row, "LEFT", RAIL.WORDS, up)
		row.label:SetPoint("RIGHT", row, "RIGHT", -26, up)
	end

	-- Down the rail as it stands now: each row, the lines it holds as far as they are unfolded, each caption.
	-- (Asked again by every change to the rows, several in a row as the window's rooms are told again: each row and
	-- caption is placed only where it stands otherwise than it was last placed. laid: where; folded: how far open.)
	local function Ease(t) return t * t * (3 - 2 * t) end
	function f:Layout()
		local y = 0
		for _, item in ipairs(self.order) do
			local row, fs = item.row, item.caption
			if row then
				if row.laid ~= y then
					row.laid = y
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", 0, -y)
					row:SetPoint("RIGHT", f, "RIGHT", 0, 0)
				end
				y = y + RAIL.ROW
				local kids = self.kids[row.key]
				local share = kids and Ease(self.share[row.key] or 0) or 0
				local full = kids and #kids * RAIL.KID or 0
				local open = math.floor(full * share + 0.5)
				if row.folded ~= share or row.foldedTo ~= open then
					row.folded, row.foldedTo = share, open
					row.hold:SetShown(open > 0)
					row.hold:SetHeight(math.max(open, 1))
					row.hold:SetAlpha(share)
					row.caret:SetRotation((1 - share) * math.pi / 2)
				end
				y = y + open
			elseif fs then
				if fs.laid ~= y then
					fs.laid = y
					fs:ClearAllPoints()
					fs:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 14, -(y + RAIL.CAPTION) + 5)
					fs.rule:ClearAllPoints()
					fs.rule:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y - 4)
					fs.rule:SetPoint("RIGHT", f, "RIGHT", 0, 0)
					fs.rule:SetShown(y > 0)
				end
				y = y + RAIL.CAPTION
			end
		end
		self.tall = y
	end

	-- The folding: each row's share moves to its goal over RAIL.FOLD, eased; the clock stops once all arrive.
	local function Step(self, elapsed)
		local moving = false
		for key, goal in pairs(self.goal) do
			local share = self.share[key] or 0
			if share ~= goal then
				local step = elapsed / RAIL.FOLD
				share = goal > share and math.min(goal, share + step) or math.max(goal, share - step)
				self.share[key] = share
				moving = moving or share ~= goal
			end
		end
		self:Layout()
		if not moving then self:SetScript("OnUpdate", nil) end
	end

	-- What a row holds unfolds (open) or folds; at once with `now`.
	function f:Fold(key, shut, now)
		if not self.kids[key] then return end
		self.goal[key] = shut and 0 or 1
		if now then
			self.share[key] = self.goal[key]
			self:Layout()
		else
			self:SetScript("OnUpdate", Step)
		end
	end

	function f:SetItems(items)
		local rows, captions = 0, 0
		wipe(self.byKey)
		wipe(self.order)
		for _, item in ipairs(items) do
			if item.key then
				rows = rows + 1
				local row = self.rows[rows] or Row()
				if row.key ~= item.key then
					row.flagged = nil
					if row.flag then row.flag:Hide() end
				end
				row.key = item.key
				self.byKey[item.key] = row
				row.label:SetText(item.label or "")
				local sized = UI.GlyphArt(row.glyph, item.glyph or "note")
				if not sized then row.glyph:SetSize(RAIL.MENU, RAIL.MENU) end
				-- A numbered row: the pin in the glyph's place (made the first time a row is one).
				row.step = item.step
				if row.step and not row.number then
					row.number = UI.NumberMark(row, RAIL.PIN)
					row.number:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
				end
				row.glyph:SetShown(not row.step)
				if row.number then row.number:SetShown(row.step ~= nil) end
				if row.painted then row.painted.state = nil end
				Words(row, item.sub)
				row:Show()
				self.order[#self.order + 1] = { row = row }
			else
				captions = captions + 1
				local fs = self.captions[captions] or Caption()
				fs:SetText((item.caption or ""):upper())
				fs:Show()
				self.order[#self.order + 1] = { caption = fs }
			end
		end
		-- (Put away: placed and folded again as they next stand.)
		for i = rows + 1, #self.rows do
			local row = self.rows[i]
			row.key, row.laid, row.folded = nil, nil, nil
			row:Hide()
			row.hold:Hide()
		end
		for i = captions + 1, #self.captions do
			self.captions[i].laid = nil
			self.captions[i]:Hide()
			self.captions[i].rule:Hide()
		end
		if self.selected and not self.byKey[self.selected] then self.selected = nil end
		self:Layout()
		self:Paint()
	end

	function f:SetKids(key, kids, held)
		local row = self.byKey[key]
		if not row then return end
		if kids and #kids == 0 then kids = nil end
		-- (None held, and none told: nothing changes. Every row is told so as the rooms are told again.)
		if not kids and not self.kids[key] then return end
		self.kids[key] = kids
		for i, kid in ipairs(kids or {}) do
			local line = Line(row, i)
			line.key = kid.key
			line.label:SetText(kid.label or "")
			line:Show()
		end
		for i = #(kids or {}) + 1, #row.hold.lines do
			row.hold.lines[i].key = nil
			row.hold.lines[i]:Hide()
		end
		-- (the branch: from under the row's glyph to the middle of its last line)
		row.hold.trunk:ClearAllPoints()
		row.hold.trunk:SetPoint("TOP", row.hold, "TOPLEFT", RAIL.MID, 0)
		row.hold.trunk:SetHeight(math.max(1, (#(kids or {}) - 0.5) * RAIL.KID))
		if not kids then
			self.goal[key], self.share[key] = nil, nil
		elseif self.selected == key and self.goal[key] == nil then
			self:Fold(key, false)
		end
		if held then return end
		self:Layout()
		self:Paint()
	end

	function f:SetKid(kid)
		if self.kid == kid then return end
		self.kid = kid
		self:Paint()
	end

	function f:SetSubs(subs)
		for key, row in pairs(self.byKey) do Words(row, subs[key]) end
	end

	-- Opening a row unfolds what it holds and folds every other's.
	function f:Select(key, quiet)
		if self.selected ~= key then
			self.kid = nil
			for other in pairs(self.kids) do
				if other ~= key then self:Fold(other, true) end
			end
			self:Fold(key, false)
		end
		self.selected = key
		self:Paint()
		if not quiet and onSelect then onSelect(key) end
	end

	function f:SetDone(key, done)
		done = done and true or nil
		if self.done[key] == done then return end
		self.done[key] = done
		self:Paint()
	end

	-- A number on the family's pin at a row's right end, lit in `color` (a stuck way's red, issues' gold); nil or 0
	-- takes it away. The mark is made the first time a row carries one.
	function f:SetFlag(key, n, color)
		local row = self.byKey[key]
		if not row then return end
		n = tonumber(n)
		local on = n ~= nil and n > 0
		row.flagged = on and n or nil
		if on and not row.flag and UI.NumberMark then
			row.flag = UI.NumberMark(row, RAIL.PIN)
			row.flag:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		end
		if not row.flag then return end
		row.flag:SetShown(on)
		if on then row.flag:Set(n, true, color or C.bad) end
	end

	RAIL.lists[f] = true
	return f
end
do
	local function PaintList(list) list:Paint() end
	Shy:On("SHY_THEME", function() Shy.EachSeen(RAIL.lists, PaintList) end)
end

-- What is typed into an edit box, told once the keys rest (REST seconds), not at every key. One look a frame
-- serves every field, and only while one waits; a field keeps one due time, nothing is made per key. A click
-- anywhere tells what waits first: a button pressed right after typing reads what you typed.
--   local Typed, Now, Waits = UI.Settle(edit, tell[, seconds][, current])
--       Typed()   a key changed the text: told once the keys rest (emptied: at once; seconds 0: at once)
--       Now()     told at once if it differs;   Waits() -> whether a text waits
--       tell(text): never twice the same running;  current() -> what was last told, where the field keeps it itself
local settle = { REST = 0.2, at = setmetatable({}, { __mode = "k" }), waiting = {}, heard = false,
	ears = CreateFrame("Frame") }
UI.settling = CreateFrame("Frame")
UI.settling.ears = settle.ears   -- (its own frame: the driver's has no events)
settle.driver = Shy.Driver(UI.settling, "search: what you type settles", function()
	local now, any = GetTime(), false
	for edit, tell in pairs(settle.waiting) do
		if now >= settle.at[edit] then tell() else any = true end
	end
	if not any and settle.heard then
		settle.heard = false
		settle.ears:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end
	return any
end)
settle.ears:SetScript("OnEvent", Shy.Clocked("search: a click tells what you typed", function()
	for _, tell in pairs(settle.waiting) do tell() end
end))

function UI.Settle(edit, tell, seconds, current)
	local wait = seconds or settle.REST
	local told = edit:GetText()
	local function Now()
		settle.waiting[edit] = nil
		local text = edit:GetText()
		if text == (current and (current() or "") or told) then return end
		told = text
		tell(text)
	end
	local function Typed()
		if wait <= 0 or edit:GetText() == "" then return Now() end
		settle.at[edit] = GetTime() + wait
		settle.waiting[edit] = Now
		settle.driver:Wake()
		if not settle.heard then
			settle.heard = true
			settle.ears:RegisterEvent("GLOBAL_MOUSE_DOWN")
		end
	end
	local function Waits() return settle.waiting[edit] ~= nil end
	return Typed, Now, Waits
end

-- Text input. Commits on Enter or when focus leaves; Escape reverts. label may be nil.
-- opts.placeholder = function() -> text shown while empty
-- opts.live = true -> call set as you type, once your keys rest (UI.Settle; opts.settle = 0: at every key)
-- opts.maxLetters

function UI.Input(parent, label, get, set, opts)
	opts = opts or {}
	local width = opts.width or 260

	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, label and 46 or 24)
	if label then
		f.label = UI.Text(f, label)
		f.label:SetPoint("TOPLEFT")
	end

	-- (As wide as the frame: it flows when the frame does.)
	local box = CreateFrame("EditBox", nil, f)
	box:SetHeight(24)
	box:SetPoint("BOTTOMLEFT")
	box:SetPoint("BOTTOMRIGHT")
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlight)
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(opts.maxLetters or 200)
	UI.Skin(box)
	UI.Field(box)
	f.box = box

	local placeholder = UI.Text(box, "", nil, false, C.dim)
	placeholder:SetPoint("LEFT", 8, 0)
	placeholder:SetPoint("RIGHT", -8, 0)
	placeholder:SetJustifyH("LEFT")
	placeholder:SetWordWrap(false)
	f.placeholder = placeholder
	-- (Said from the first, not only once the field is refreshed: a filter box nobody refreshes still says what it's for.)
	local function Hint()
		placeholder:SetText(opts.placeholder and opts.placeholder() or "")
		placeholder:SetShown(box:GetText() == "")
	end
	Hint()

	-- (Live: what you type is told once your keys rest, and at once on Enter, Esc, a click or the field put away.)
	local Typed, Now, Waits
	if opts.live then
		Typed, Now, Waits = UI.Settle(box, set, opts.settle, get)
		f:HookScript("OnHide", function() if Waits() then Now() end end)
	end
	local function Commit(self)
		if Now then return Now() end
		if self:GetText() ~= (get() or "") then set(self:GetText()) end
	end
	box:SetScript("OnEnterPressed", function(self) Commit(self); self:ClearFocus() end)
	-- Esc puts back what was there when editing began, which a live box has long since overwritten.
	box:SetScript("OnEscapePressed", function(self)
		local was = self.was or get() or ""
		self:SetText(was)
		if opts.live then Now() end
		self:ClearFocus()
	end)
	box:SetScript("OnEditFocusGained", function(self)
		self.was = self:GetText()
		UI.SetBorder(self, C.hot)
	end)
	box:SetScript("OnEditFocusLost", function(self)
		UI.SetBorder(self, C.border)
		Commit(self)
	end)
	box:SetScript("OnTextChanged", function(_, userInput)
		Hint()
		if Typed and userInput then Typed() end
	end)

	function f:Refresh()
		if not box:HasFocus() then box:SetText(get() or "") end
		Hint()
		SetDimmed(self, not IsEnabled(opts))
		box:EnableMouse(not self.dimmed)
	end
	AttachHelp(box, label or "", opts)
	return f
end

-- A field that offers what you might mean as you type: UI.Input's, with a list under it (UI.Menu) as wide as the
-- field. A click anywhere on it opens the whole list; its caret closes it again. The top row is lit as the list opens
-- or narrows, so Enter or Tab takes it; Up and Down light another, a click takes any. Esc closes the list, then the field.
-- Once something is written, a cross beside the caret clears it and offers everything again.
--   UI.Typeahead(parent, get, set, opts) -> f (f.box: its edit box; f:Refresh(); f:Close())
--   opts.list(text) -> UI.Menu items for what is typed ("" for all of them). A row's `value` is what it writes.
--   opts.picked(value)   after a row is taken (the next field takes the focus)
--   opts.tab()           Tab with no row lit
--   opts.placeholder, opts.maxLetters, opts.width as UI.Input's; opts.rows before the list scrolls (8)
-- caret, cross: each glyph's square to click, from the field's right end; art: the glyphs' size (drawn for it, whole
-- pixels on screen: UI.GlyphFit)
local TYPEAHEAD = { caret = 24, cross = 20, art = 16, inset = 8 }
function UI.Typeahead(parent, get, set, opts)
	opts = opts or {}
	-- (At every key: its list follows what is written, and what you write is the value taken.)
	local f = UI.Input(parent, nil, get, set, {
		live = true, settle = 0, maxLetters = opts.maxLetters, placeholder = opts.placeholder, width = opts.width,
	})
	local box = f.box
	box:ClearAllPoints()
	box:SetAllPoints()
	local shape = { fit = true, rows = opts.rows or 8, refill = true }
	-- Typed since the last pick: only then does what is written narrow the list. A name taken offers everyone.
	local typing = false

	local caret = CreateFrame("Button", nil, f)
	caret:SetPoint("TOPRIGHT")
	caret:SetPoint("BOTTOMRIGHT")
	caret:SetWidth(TYPEAHEAD.caret)
	caret:SetFrameLevel(box:GetFrameLevel() + 2)
	caret.glyph = caret:CreateTexture(nil, "ARTWORK")
	UI.Mipped(caret.glyph, Shy.MEDIA .. "FieldCaret")
	caret.glyph:SetPoint("CENTER")
	UI.GlyphFit(caret.glyph, TYPEAHEAD.art)
	f.caret = caret
	local cross = CreateFrame("Button", nil, f)
	cross:SetPoint("TOPRIGHT", caret, "TOPLEFT")
	cross:SetPoint("BOTTOMRIGHT", caret, "BOTTOMLEFT")
	cross:SetWidth(TYPEAHEAD.cross)
	cross:SetFrameLevel(box:GetFrameLevel() + 2)
	cross.glyph = cross:CreateTexture(nil, "ARTWORK")
	UI.Mipped(cross.glyph, Shy.MEDIA .. "FieldClear")
	cross.glyph:SetPoint("CENTER")
	UI.GlyphFit(cross.glyph, TYPEAHEAD.art)
	Theme.Tint(cross.glyph, C.dim)
	cross:SetScript("OnEnter", function(self) Theme.Tint(self.glyph, C.head) end)
	cross:SetScript("OnLeave", function(self) Theme.Tint(self.glyph, C.dim) end)
	f.cross = cross
	-- The cross only while something is written; the words stop short of it.
	local function Crossed()
		local any = box:GetText() ~= ""
		cross:SetShown(any)
		box:SetTextInsets(TYPEAHEAD.inset, TYPEAHEAD.caret + (any and TYPEAHEAD.cross or 0) + 2, 0, 0)
	end
	local refresh = f.Refresh
	function f:Refresh()
		refresh(self)
		-- (Written from outside, as a reply's name is: picked, not typed.)
		if not box:HasFocus() then typing = false end
		Crossed()
	end
	local function Look()
		local open = UI.MenuOwner() == f
		Theme.Tint(caret.glyph, (open or caret:IsMouseOver()) and C.text or C.dim)
		-- Open: the caret flips, as a dropdown's does.
		if open then caret.glyph:SetTexCoord(0, 1, 1, 0) else caret.glyph:SetTexCoord(0, 1, 0, 1) end
	end
	shape.onShow, shape.onHide = Look, Look

	local function Take(item)
		local value = item.value
		box:SetText(value)
		box:SetCursorPosition(#value)
		typing = false
		set(value)
		f:Refresh()
		if opts.picked then opts.picked(value) end
	end
	-- text: what to match; nil for what is typed. The name already written is checked and lit, else the top row.
	local function Offer(text)
		local items = opts.list(text or (typing and box:GetText()) or "")
		local now, at = (box:GetText() or ""):lower(), nil
		for index, item in ipairs(items) do
			if item.value ~= nil and not item.click then item.click = Take end
			if not at and item.value ~= nil and now ~= "" and item.value:lower() == now then
				at = index
				item.on = true
			end
		end
		if #items == 0 then return f:Close() end
		UI.Menu(f, items, shape)
		local lit = UI.MenuStep(1)
		if at then
			for _ = 1, #items do
				if lit == items[at] then break end
				lit = UI.MenuStep(1)
			end
		end
	end
	function f:Close()
		if UI.MenuOwner() == self then UI.CloseMenu() end
	end

	caret:SetScript("OnClick", function()
		if UI.MenuOwner() == f then return f:Close() end
		box:SetFocus()
		Offer("")
	end)
	caret:SetScript("OnEnter", Look)
	caret:SetScript("OnLeave", Look)
	cross:SetScript("OnClick", function()
		box:SetText("")
		typing = false
		set("")
		f:Refresh()
		box:SetFocus()
		Offer("")
	end)
	-- The whole field is the dropdown's button: a click on it offers everything, whatever is written.
	box:HookScript("OnMouseDown", function()
		if UI.MenuOwner() ~= f then Offer("") end
	end)
	box:HookScript("OnTextChanged", function(_, typed)
		Crossed()
		if typed then
			typing = true
			Offer()
		end
	end)
	-- An empty field opens its list as you come to it. In one already filled the name is chosen, so typing
	-- writes over it.
	box:HookScript("OnEditFocusGained", function(self)
		if self:GetText() == "" then return Offer("") end
		if not typing then self:HighlightText() end
	end)
	box:SetScript("OnArrowPressed", function(_, key)
		if key ~= "UP" and key ~= "DOWN" then return end
		if UI.MenuOwner() ~= f then return Offer() end
		UI.MenuStep(key == "DOWN" and 1 or -1)
	end)
	local enter, escape = box:GetScript("OnEnterPressed"), box:GetScript("OnEscapePressed")
	box:SetScript("OnEnterPressed", function(self)
		if UI.MenuOwner() == f and UI.MenuTake() then return end
		f:Close()
		enter(self)
	end)
	box:SetScript("OnTabPressed", function()
		if UI.MenuOwner() == f and UI.MenuTake() then return end
		f:Close()
		if opts.tab then opts.tab() end
	end)
	box:SetScript("OnEscapePressed", function(self)
		if UI.MenuOwner() == f then return f:Close() end
		escape(self)
	end)
	Look()
	Crossed()
	return f
end

-- Segmented: a pill of two or more choices, one lit by a pill of the accent that glides to whichever is
-- picked. Rests on a dark groove with a steel rim; the lit choice's words take the ink that reads on the accent,
-- the others are quiet until the mouse is over them.
-- The choices share the width evenly while every word fits with room either side. A longer word takes what it
-- needs and the rest stay even. Where even that is short, the whole pill grows: words never touch an edge.
-- It measures them again when the font changes.
--   UI.Segmented(parent, labels, get, set, opts) -> frame
--   get() -> the lit choice's index (false: none lit, the pill put away); set(index) when another is clicked;
--   f:Refresh() reads get again
--   opts.width (120: the least it takes), opts.height (22), opts.tips = { [index] = "hover text" }
--   opts.again(index) -> true: the lit choice takes a click too, and set(index) runs again (one that opens something)
--   UI.SegmentedNeeds(labels) -> the least width at which the choices are all one width and every word fits: a
--   pill given that much never grows. A word is measured once for a font. By the font on screen: ask again when
--   that changes (SHY_FONT)
UI.SEGMENTED = { inset = 2, air = 6, text = UI.TYPE.note }   -- the groove's margin round the lit pill; the least room either side of a choice's words

do
	local ruler
	local words = {}   -- a choice's word -> its width in the font on screen
	function UI.SegmentedNeeds(labels)
		local S, widest = UI.SEGMENTED, 0
		for i = 1, #labels do
			local label = labels[i]
			local wide = words[label]
			if not wide then
				if not ruler then
					ruler = UI.Text(CreateFrame("Frame"), "", S.text, true)
					ruler:GetParent():Hide()
				end
				ruler:SetText(label)
				wide = ruler:GetUnboundedStringWidth() or 0
				words[label] = wide
			end
			if wide > widest then widest = wide end
		end
		return #labels * (math.ceil(widest) + S.air * 2) + S.inset * 2
	end
	Shy:On("SHY_FONT", function() wipe(words) end)
end

function UI.Segmented(parent, labels, get, set, opts)
	opts = opts or {}
	local n = #labels
	local width, height = opts.width or 120, opts.height or 22
	local inset, ease = UI.SEGMENTED.inset, 16   -- how fast the lit pill glides (per second)
	local air = UI.SEGMENTED.air
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	f.groove = f:CreateTexture(nil, "BACKGROUND")
	f.groove:SetAllPoints()
	Theme.Paint(f.groove, C.bg, 0.9)
	UI.Skin(f)
	UI.SetBorder(f, Theme.skin.metal)
	f.pill = f:CreateTexture(nil, "ARTWORK")
	f.pill:SetHeight(height - inset * 2)
	Theme.Paint(f.pill, Theme.Accent)
	f.at = nil                                -- where the pill stands now, in choices from the first (nil: not placed)
	local over = nil                          -- the choice under the mouse
	local left, wide = {}, {}                 -- each choice's left edge in the pill, and its width (Lay)

	-- Between two choices the lit pill takes the width of each in turn, as it glides.
	local function Place(at)
		f.at = at
		local k = math.floor(at) + 1
		local j, t = math.min(k + 1, n), at - (k - 1)
		f.pill:ClearAllPoints()
		f.pill:SetPoint("LEFT", f, "LEFT", left[k] + (left[j] - left[k]) * t, 0)
		f.pill:SetWidth(wide[k] + (wide[j] - wide[k]) * t)
	end
	-- The lit choice; nil when none is (get() said false).
	local function Lit()
		local at = get()
		if at == false then return nil end
		return at or 1
	end
	local function Glide(self, elapsed)
		local goal = (Lit() or 1) - 1
		local gap = goal - self.at
		if math.abs(gap) < 0.01 then
			Place(goal)
			self:SetScript("OnUpdate", nil)
		else
			Place(self.at + gap * math.min(1, elapsed * ease))
		end
	end
	local buttons = {}
	local function Inks()
		local lit = Lit()
		for i, b in ipairs(buttons) do
			Theme.Ink(b.text, i == lit and C.onAccent or (over == i and C.text) or C.dim)
		end
	end
	for i, label in ipairs(labels) do
		local b = CreateFrame("Button", nil, f)
		b:SetHeight(height)
		b:SetFrameLevel(f:GetFrameLevel() + 2)
		b.text = UI.Text(b, label, UI.SEGMENTED.text, true)
		b.text:SetPoint("CENTER")
		b:SetScript("OnEnter", function()
			over = i
			Inks()
			if opts.tips and opts.tips[i] then UI.Tip(b, label, opts.tips[i]) end
		end)
		b:SetScript("OnLeave", function()
			over = nil
			Inks()
			UI.TipHide(b)
		end)
		b:SetScript("OnClick", function()
			if Lit() == i and not (opts.again and opts.again(i)) then return end
			set(i)
			f:Refresh()
		end)
		buttons[i] = b
	end
	f.buttons = buttons

	-- Each choice's width. Choices whose words don't fit an even share take what they need. The rest share
	-- what is left, so a long word costs the others no more than it must.
	local function Lay()
		local need, total = {}, 0
		for i, b in ipairs(buttons) do
			need[i] = math.ceil(b.text:GetStringWidth()) + air * 2
			total = total + need[i]
		end
		local room = math.max(width - inset * 2, total)
		local own, spare, free = {}, room, n
		local share = spare / free
		local again = true
		while again do
			again = false
			for i = 1, n do
				if not own[i] and need[i] > share then
					own[i], spare, free, again = true, spare - need[i], free - 1, true
				end
			end
			share = free > 0 and spare / free or 0
		end
		local x = inset
		for i, b in ipairs(buttons) do
			left[i], wide[i] = x, own[i] and need[i] or share
			b:SetWidth(wide[i])
			b:ClearAllPoints()
			b:SetPoint("LEFT", f, "LEFT", x, 0)
			x = x + wide[i]
		end
		f:SetWidth(room + inset * 2)
		if f.at then Place(f.at) end
	end
	Lay()
	UI.KeyWords(f, Lay)
	-- (Another least width: the choices share it again. A narrow card's switch takes its whole row.)
	function f:SetLeast(w)
		if math.abs(w - width) < 0.5 then return end
		width = w
		Lay()
	end

	function f:Refresh()
		local lit = Lit()
		local goal = (lit or 1) - 1
		-- (None lit: the pill goes, and comes back at the one picked next without gliding from where it stood.)
		self.pill:SetShown(lit ~= nil)
		if not lit then self.at = nil end
		if not self.at or not self:IsVisible() then
			Place(goal)
			self:SetScript("OnUpdate", nil)
		elseif self.at ~= goal then
			self:SetScript("OnUpdate", Glide)
		end
		Inks()
	end
	f:Refresh()
	return f
end

-- Switch: an on/off pill made of the slider's pieces. Its groove fills with the accent as the steel knob
-- slides across, the knob carries the accent's dot while on, and it lights and glows under the mouse as the
-- slider's does. Off, it is grey all through: groove, knob and glow carry none of the accent's hue. Dimmed (not
-- to be changed now) it carries none either way: on is a pale grey fill, so it reads as locked in any accent,
-- a ramp's too. The label is only used as the hover title.
-- The pill, and the knob's diameter; SPEED: it runs across in a seventh of a second.
local SWITCH = { W = 36, H = 18, KNOB = 14, SPEED = 7 }

function UI.Switch(parent, label, get, set, opts)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(SWITCH.W, SWITCH.H)
	local cap = SWITCH.H / 2
	-- The slider's groove in three pieces, its ends round.
	local function Groove(sub, color)
		local parts = {}
		for i, u in ipairs({ { 0, 0.25 }, { 0.75, 1 }, { 0.25, 0.75 } }) do
			local t = b:CreateTexture(nil, "BACKGROUND", nil, sub)
			UI.Mipped(t, Shy.MEDIA .. "SliderTrack")
			t:SetTexCoord(u[1], u[2], 0, 1)
			Theme.Tint(t, color, 1)
			parts[i] = t
		end
		local left, right, middle = parts[1], parts[2], parts[3]
		left:SetPoint("TOPLEFT")
		left:SetPoint("BOTTOMLEFT")
		left:SetWidth(cap)
		right:SetPoint("TOPRIGHT")
		right:SetPoint("BOTTOMRIGHT")
		right:SetWidth(cap)
		middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
		return parts
	end
	-- Off, the pill is the theme's steel with the accent's hue taken out, so it reads as off in any accent.
	-- run: the hue comes back as the knob runs across (the groove is under the fill by then, and stays grey).
	local function Hueless(color, run)
		return function()
			local r, g, bl = color[1], color[2], color[3]
			local y = 0.299 * r + 0.587 * g + 0.114 * bl
			return Blend(y, y, y, r, g, bl, (run and not b.dimmed) and b.pos or 0)
		end
	end
	local tone = {
		inset = Hueless(Theme.skin.inset), glow = Hueless(Theme.light),
		metal = Hueless(Theme.skin.metal, true), lit = Hueless(Theme.skin.lit, true),
		locked = Hueless(Theme.skin.lit),
	}
	local groove = Groove(0, tone.inset)
	local fill = Groove(1, Theme.Accent)
	-- The knob, its glow and its dot, at the slider's proportions.
	local function Piece(file, size, layer)
		local t = b:CreateTexture(nil, layer)
		UI.Mipped(t, Shy.MEDIA .. file)
		local s = floor(size * SWITCH.KNOB / SLIDER.knob + 0.5)
		t:SetSize(s, s)
		return t
	end
	local halo = Piece("Glow", SLIDER.halo, "BORDER")
	local knob = Piece("SliderKnob", SLIDER.knobArt, "ARTWORK")
	local dot = Piece("SliderDot", SLIDER.dot, "OVERLAY")
	Theme.Tint(dot, Theme.Accent, 1)
	halo:SetPoint("CENTER", knob, "CENTER")
	dot:SetPoint("CENTER", knob, "CENTER")
	UI.Concentric(knob, dot)
	b.groove, b.fill, b.knob, b.halo = groove[3], fill[3], knob, halo

	-- glow: the side the glow is tinted for (the accent once the knob is past the middle, grey light before).
	local over, held, glow = false, false, nil
	local function Look()
		local lit = (over or held) and not b.dimmed
		Theme.Tint(knob, lit and tone.lit or tone.metal, 1)
		-- (A tint sets the glow's alpha: tinted before it, and only when its side changes.)
		local on = b.pos >= 0.5
		if on ~= glow then
			glow = on
			Theme.Tint(halo, on and Theme.Accent or tone.glow, 1)
		end
		halo:SetAlpha(not lit and 0 or (held and 0.7 or 0.45))
	end
	-- The fill and the dot: the accent, or the pale grey while dimmed. (A tint sets the alpha: Place sets it after.)
	local worn
	local function Wear()
		local locked = b.dimmed and true or false
		if locked == worn then return end
		worn = locked
		local color = locked and tone.locked or Theme.Accent
		for _, t in ipairs(fill) do Theme.Tint(t, color, 1) end
		Theme.Tint(dot, color, 1)
	end
	local function Place(pos)
		Wear()
		b.pos = pos
		knob:SetPoint("CENTER", b, "LEFT", cap + pos * (SWITCH.W - 2 * cap), 0)
		for _, t in ipairs(fill) do t:SetAlpha(pos) end
		dot:SetAlpha(pos)
		Look()
	end
	Place(get() and 1 or 0)
	keyed[b] = function(self) Place(self.pos) end

	-- Run across to where get() says, then stop.
	local Run = Shy.Clocked("ui: a switch running", function(self, dt)
		local target = self.target
		local step = dt * SWITCH.SPEED
		Place(target > self.pos and min(target, self.pos + step) or max(target, self.pos - step))
		if self.pos == target then self:SetScript("OnUpdate", nil) end
	end)

	function b:Refresh()
		self.target = get() and 1 or 0
		if self.pos ~= self.target then
			if self:IsVisible() then self:SetScript("OnUpdate", Run) else Place(self.target) end
		end
		SetDimmed(self, not IsEnabled(opts))
		if (self.dimmed and true or false) ~= worn then Place(self.pos) end
		Look()
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		set(not get())
		Sound(get() and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
		self:Refresh()
	end)
	b:SetScript("OnEnter", function() over = true; Look() end)
	b:SetScript("OnLeave", function() over = false; Look() end)
	b:SetScript("OnMouseDown", function() held = true; Look() end)
	b:SetScript("OnMouseUp", function() held = false; Look() end)
	-- Hidden while held, or while running: no OnMouseUp follows, and it stands where it was going.
	b:SetScript("OnHide", function(self)
		held = false
		self:SetScript("OnUpdate", nil)
		if self.target then Place(self.target) end
		Look()
	end)
	AttachHelp(b, label or "", opts)
	return b
end

-- UI.ThumbGrip(parent, thumb, opts) -> bar: a slim thumb on parent's right edge, made something to take
-- hold of. A bar down that edge takes the mouse: the thumb drags, a press elsewhere on the bar brings the
-- thumb's middle there and drags on from it, and the wheel over it is the parent's own. Under the mouse
-- and while held the thumb (and opts.track) widen. Show the bar only while there is something to scroll.
--   opts.drag(share)   called as it moves: 0 at the top, 1 at the foot
--   opts.width         the bar's width (10); opts.out: how far it reaches past the edge (0)
local GRIP = {
	w = 10,
	hot = 5,
}

function UI.ThumbGrip(parent, thumb, opts)
	local bar = CreateFrame("Button", nil, parent)
	local out = opts.out or 0
	bar:SetPoint("TOPRIGHT", out, 0)
	bar:SetPoint("BOTTOMRIGHT", out, 0)
	bar:SetWidth(opts.width or GRIP.w)
	bar:SetFrameLevel(parent:GetFrameLevel() + 10)   -- over the rows beside it
	local thin = thumb:GetWidth()
	local grab, over   -- where the thumb is held, down from its top; the mouse on the bar

	local function Wide()
		local w = (grab or over) and GRIP.hot or thin
		thumb:SetWidth(w)
		if opts.track then opts.track:SetWidth(w) end
	end
	local function CursorY()
		local _, y = GetCursorPosition()
		return y / bar:GetEffectiveScale()
	end
	local function Follow()
		local top, height, size = bar:GetTop(), bar:GetHeight(), thumb:GetHeight()
		if issecretvalue(top) or issecretvalue(height) or issecretvalue(size) or height <= size then return end
		opts.drag(max(0, min(1, (top - CursorY() - grab) / (height - size))))
	end
	local function Let()
		grab = nil
		bar:SetScript("OnUpdate", nil)
		Wide()
	end

	bar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local y, top, size = CursorY(), thumb:GetTop(), thumb:GetHeight()
		if issecretvalue(top) or issecretvalue(size) then return end
		grab = (y <= top and y >= top - size) and top - y or size / 2
		Wide()
		Follow()
		-- Followed every frame while held; a release anywhere lets go.
		self:SetScript("OnUpdate", function()
			if IsMouseButtonDown("LeftButton") then Follow() else Let() end
		end)
	end)
	bar:SetScript("OnMouseUp", Let)
	bar:SetScript("OnHide", function()
		over = nil
		Let()
	end)
	bar:SetScript("OnEnter", function()
		over = true
		Wide()
	end)
	bar:SetScript("OnLeave", function()
		over = nil
		Wide()
	end)
	bar:EnableMouseWheel(true)
	bar:SetScript("OnMouseWheel", function(_, delta)
		local wheel = parent:GetScript("OnMouseWheel")
		if wheel then wheel(parent, delta) end
	end)
	return bar
end

-- Scroll area: wheel scrolling and a slim thumb to drag. Put widgets on area.content, set its height,
-- and call area:Update() after changing it. It may be re-anchored to stretch.
-- Use area:Range() and area:At() instead of the raw getters when comparing (see below).
-- opts (all optional):
--   smooth = true    the wheel glides to where it is going, eased, instead of jumping
--   shades = color   a soft shade at the top and the bottom while there is more that way, fading from
--                    `color` (the surface the area stands on: C.hud for a HUD piece, C.tip for a hover)
--   quiet = true     the wheel is the area's only while it has something to scroll (a HUD piece leaves the
--                    wheel to the camera otherwise)
--   onScroll = f     f(area, offset) after every change of where it is, and of its range
--   range = f        f() -> how far it scrolls, for an area that knows (a list that places its own rows). The
--                    game tells its own count a frame after the content changes
--   held = f         while f() is true the area stays where it is: the wheel, the bar and Reveal do nothing, and
--                    content that grew shorter is not scrolled back (keep it tall enough: what it holds may be
--                    buttons that can't move in a fight)
-- area:Reveal(top, bottom)  brings that stretch of the content into view (gliding with smooth)
-- area:Overflows()          whether the content is taller than the area
-- area:Rest(on)             stands still: no bar, no wheel, at its top, whatever it holds (what it holds
--                           scrolls by itself, and two bars side by side are one too many)

local SCROLL = { step = 48, ease = 14, shade = 18, least = 1 }

-- A look's own scroll bar (UI.LookKind's `scroll`): told when an area starts wearing it and when it is put away.
SCROLL.looks = setmetatable({}, { __mode = "k" })   -- area -> the look it wears its bar in
function SCROLL.Look(area)
	local look = Theme.Look()
	if SCROLL.looks[area] == look then return end
	local was = KINDS[SCROLL.looks[area] or ""]
	if was and was.scroll then was.scroll(area, area.thumb, area.track, false) end
	SCROLL.looks[area] = look
	local kind = KINDS[look]
	if kind and kind.scroll then kind.scroll(area, area.thumb, area.track, true) end
end
Shy:On("SHY_THEME", function()
	local look = Theme.Look()
	for area, wore in pairs(SCROLL.looks) do
		if wore ~= look and not Shy.WhenSeen(area, area, SCROLL.Look) then SCROLL.Look(area) end
	end
end)

function UI.ScrollArea(parent, width, height, opts)
	opts = opts or {}
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetSize(width, height)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(width - 14, 1)
	scroll:SetScrollChild(content)
	scroll.content = content

	local track = scroll:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("TOPRIGHT")
	track:SetPoint("BOTTOMRIGHT")
	track:SetWidth(3)
	Theme.Paint(track, C.border, 0.5)
	local thumb = scroll:CreateTexture(nil, "ARTWORK")
	thumb:SetWidth(3)
	Theme.Paint(thumb, C.hot, 0.9)
	scroll.thumb, scroll.track = thumb, track
	SCROLL.Look(scroll)

	-- Scroll range and offset become secret numbers while the content holds text sized by a secret
	-- value (chat or names in combat or instances), and secrets can't be compared. These keep the
	-- last readable value.
	-- (Under a unit is none: content a hair taller than its area, from rounding, shows no bar.)
	local range, at = 0, 0
	function scroll:Range()
		if opts.range then return opts.range() end
		local now = self:GetVerticalScrollRange()
		if not issecretvalue(now) then range = now >= SCROLL.least and now or 0 end
		return range
	end
	function scroll:At()
		local now = self:GetVerticalScroll()
		if not issecretvalue(now) then at = now end
		return at
	end

	-- Where a smooth wheel is gliding to (nil: still).
	local goal
	local function Still()
		goal = nil
		scroll:SetScript("OnUpdate", nil)
	end

	local function Held() return opts.held ~= nil and opts.held() end
	local bar = UI.ThumbGrip(scroll, thumb, { track = track, drag = function(share)
		if Held() then return end
		Still()
		at = share * scroll:Range()
		scroll:SetVerticalScroll(at)
		scroll:Update()
	end })
	bar:Hide()
	scroll.bar = bar

	-- The shades: over the content, under the bar.
	local top, foot
	if opts.shades then
		local over = CreateFrame("Frame", nil, scroll)
		over:SetAllPoints()
		over:SetFrameLevel(scroll:GetFrameLevel() + 8)
		top = over:CreateTexture(nil, "OVERLAY")
		top:SetPoint("TOPLEFT")
		top:SetPoint("TOPRIGHT")
		foot = over:CreateTexture(nil, "OVERLAY")
		foot:SetPoint("BOTTOMLEFT")
		foot:SetPoint("BOTTOMRIGHT")
		for _, shade in ipairs({ top, foot }) do
			shade:SetHeight(SCROLL.shade)
			shade:SetColorTexture(1, 1, 1, 1)
			shade:Hide()
		end
	end
	-- (Painted when shown: the surface's color and its strength follow the theme and the Background setting,
	-- so the shade is the surface itself thickening, never a band on a glassy piece.)
	-- (Each shade keeps its two colors, filled in place: painted again only when the surface changed.)
	local function Shade(shade, on, up)
		shade:SetShown(on)
		if not on then return end
		local c = opts.shades
		local r, g, b, a = c[1], c[2], c[3], (c[4] or 1) * 0.95
		local solid, clear = shade.shySolid, shade.shyClear
		if not solid then
			solid, clear = CreateColor(r, g, b, a), CreateColor(r, g, b, 0)
			shade.shySolid, shade.shyClear = solid, clear
		elseif solid.r == r and solid.g == g and solid.b == b and solid.a == a then
			return
		else
			solid.r, solid.g, solid.b, solid.a = r, g, b, a
			clear.r, clear.g, clear.b = r, g, b
		end
		if up then shade:SetGradient("VERTICAL", clear, solid) else shade:SetGradient("VERTICAL", solid, clear) end
	end

	function scroll:Overflows()
		return self:Range() > 0
	end

	function scroll:Rest(on)
		on = on and true or false
		if self.rested == on then return end
		self.rested = on
		Still()
		self:Update()
	end

	function scroll:Update()
		local far, now = self.rested and 0 or self:Range(), self:At()
		if now > far and not Held() then
			self:SetVerticalScroll(far)
			now, at = far, far
		end
		track:SetShown(far > 0)
		thumb:SetShown(far > 0)
		bar:SetShown(far > 0)
		if far > 0 then
			local view = self:GetHeight()
			local h = max(24, view * view / (view + far))
			thumb:SetHeight(h)
			thumb:SetPoint("TOPRIGHT", 0, -(view - h) * now / far)
		end
		if top then
			Shade(top, far > 0 and now > 0.5, true)
			Shade(foot, far > 0 and now < far - 0.5, false)
		end
		if opts.quiet then self:EnableMouseWheel(far > 0) end
		-- (What it holds moved: the ramp finds it where it stands.)
		if now ~= self.stirredAt then
			self.stirredAt = now
			Theme.Stir(self)
		end
		if opts.onScroll then opts.onScroll(self, now) end
	end

	-- Eased toward the goal a frame at a time, and still once there.
	local function Glide(self, elapsed)
		if not goal then return Still() end
		local now = self:At()
		local gap = goal - now
		if math.abs(gap) < 0.5 then
			now = goal
			Still()
		else
			now = now + gap * min(1, elapsed * SCROLL.ease)
		end
		at = now
		self:SetVerticalScroll(now)
		self:Update()
	end
	local function Go(to)
		if Held() then return Still() end
		to = max(0, min(scroll:Range(), to))
		if opts.smooth and scroll:IsVisible() then
			goal = to
			scroll:SetScript("OnUpdate", Glide)
		else
			Still()
			at = to
			scroll:SetVerticalScroll(to)
			scroll:Update()
		end
	end

	function scroll:Reveal(from, to)
		local view, now = self:GetHeight(), goal or self:At()
		to = to or from
		if from < now then
			Go(from)
		elseif to > now + view then
			Go(min(from, to - view))
		end
	end

	scroll:EnableMouseWheel(not opts.quiet)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		if self.rested then return end
		Go((goal or self:At()) - delta * SCROLL.step)
	end)
	scroll:SetScript("OnScrollRangeChanged", function(self) self:Update() end)
	scroll:HookScript("OnHide", Still)
	return scroll
end

-- Text counted in letters, not bytes: a name comes in any alphabet.
--   UI.Letters(text)               how many letters it has
--   UI.Cut(text, first, last)      its letters first..last, counted from 1
--   UI.ShortName(name, limit)      a name in `limit` letters: one longer, of several words, keeps its last word and
--                                  the initials of the rest ("Lieutenant General Andorov" -> "LG. Andorov"); a single
--                                  long word is cut to the limit
do
	local function Step(text, at)
		local b = text:byte(at)
		if not b then return nil end
		if b <= 127 then return 1 elseif b <= 223 then return 2 elseif b <= 239 then return 3 end
		return 4
	end

	function UI.Letters(text)
		local at, count = 1, 0
		while true do
			local step = Step(text, at)
			if not step then return count end
			at, count = at + step, count + 1
		end
	end

	function UI.Cut(text, first, last)
		local at, index, from = 1, 0, nil
		while index < last do
			local step = Step(text, at)
			if not step then break end
			index = index + 1
			if index == first then from = at end
			at = at + step
		end
		if not from then return "" end
		return text:sub(from, at - 1)
	end

	function UI.ShortName(name, limit)
		if UI.Letters(name) <= limit or not name:find(" ") then return UI.Cut(name, 1, limit) end
		local initials = name:gsub(" *([^ ]+) *", function(word) return UI.Cut(word, 1, 1) end)
		initials = UI.Cut(initials, 1, UI.Letters(initials) - 1)
		-- Padding each space to 28 leaves the last 15 characters holding only the last word.
		local padded = name:gsub(" ", (" "):rep(28))
		local length = UI.Letters(padded)
		local last = UI.Cut(padded, math.max(1, length - 14), length):gsub(" ", "")
		return initials .. ". " .. UI.Cut(last, 1, limit)
	end
end

-- Copy box: a movable popup of lines to select and copy with Ctrl+C.
--
-- An edit box's own selection highlight is misplaced on lines with Chinese, Korean or Cyrillic
-- text, so the lines are drawn as font strings, one row each, with our own row highlight. Ctrl+C
-- copies from a hidden edit box that always holds the selected rows, fully selected.

-- Strips chat markup: links keep their label; colors and icons are removed.
function UI.PlainText(text)
	text = text:gsub("|H.-|h(.-)|h", "%1")
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
	return text
end

local COPY_BOX = {
	w = 640,
	h = 420,
	padX = 6,
	padY = 2,  -- padding around each row's text
}

local CopyBox = {}

function CopyBox:Row(i)
	local row = self.rows[i]
	if row then return row end
	local content = self.scroll.content
	row = CreateFrame("Button", nil, content)
	row.lit = row:CreateTexture(nil, "BACKGROUND")
	row.lit:SetAllPoints()
	Theme.Paint(row.lit, C.fill, 0.4)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Theme.Paint(hover, C.hot, UI.HOVER.row)
	row.text = UI.Words(row, ChatFontNormal, C.text)
	row.text:SetPoint("TOPLEFT", COPY_BOX.padX, -COPY_BOX.padY)
	row.text:SetWidth(content:GetWidth() - 2 * COPY_BOX.padX)
	row.text:SetNonSpaceWrap(true)
	row:SetScript("OnMouseDown", function() self:Press(i) end)
	self.rows[i] = row
	return row
end

function CopyBox:Fill(text)
	local content = self.scroll.content
	self.lines, self.tops = {}, {}
	for line in (text .. "\n"):gmatch("(.-)\n") do self.lines[#self.lines + 1] = line end
	local top = 0
	for i, line in ipairs(self.lines) do
		local row = self:Row(i)
		row.text:SetText(line)
		local height = max(row.text:GetStringHeight(), 12) + 2 * COPY_BOX.padY
		row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
		row:SetSize(content:GetWidth(), height)
		row:Show()
		self.tops[i] = top
		top = top + height
	end
	for i = #self.lines + 1, #self.rows do self.rows[i]:Hide() end
	content:SetHeight(max(1, top))
end

function CopyBox:Status(copied)
	local total, picked = #self.lines, abs(self.last - self.anchor) + 1
	local what = picked == total and (total == 1 and "This line" or ("All " .. total .. " lines"))
		or (picked == 1 and "1 line" or (picked .. " lines"))
	Theme.Ink(self.status, copied and C.good or C.dim)
	self.status:SetText(copied and ("Copied: " .. what:lower() .. ".") or (what .. " selected."))
end

-- from and to in either order.
function CopyBox:Select(from, to)
	self.anchor, self.last = from, to
	local first, final = min(from, to), max(from, to)
	for i = 1, #self.lines do self.rows[i].lit:SetShown(i >= first and i <= final) end
	self.edit:SetText(table.concat(self.lines, "\n", first, final))
	self.edit:SetFocus()
	self.edit:HighlightText()
	self:Status()
end

-- Shift extends the current selection.
function CopyBox:Press(i)
	self:Select(IsShiftKeyDown() and self.anchor or i, i)
	self.dragging = true
end

-- The row at this offset below the top of the first (binary search).
function CopyBox:RowAt(offset)
	local low, high = 1, #self.lines
	while low < high do
		local mid = floor((low + high + 1) / 2)
		if self.tops[mid] <= offset then low = mid else high = mid - 1 end
	end
	return low
end

-- Extends the selection to the row under the mouse; scrolls when dragged past the top or bottom.
function CopyBox:Drag(elapsed)
	if not IsMouseButtonDown("LeftButton") then
		self.dragging = nil
		return
	end
	local scroll = self.scroll
	local _, y = GetCursorPosition()
	y = y / scroll:GetEffectiveScale()
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if y > top or y < bottom then
		local step = (y > top and top - y or bottom - y) * elapsed * 12
		scroll:SetVerticalScroll(max(0, min(scroll:Range(), scroll:At() + step)))
		scroll:Update()
	end
	local row = self:RowAt(scroll:At() + top - max(bottom, min(top, y)))
	if row ~= self.last then self:Select(self.anchor, row) end
end

-- UI.Spinner(parent, size) -> frame: something is on its way. A comet of the accent turning round a
-- faint ring of it, a spark of light at its head; it turns while shown (the game turns it, so it costs
-- nothing a frame). Follows the theme. size: units square (24 if nil).
local SPIN = {
	art = Shy.MEDIA .. "Spinner",
	seconds = 0.9,  -- a turn
	track = 0.18,  -- the ring under the comet
}
function UI.Spinner(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size or 24, size or 24)
	local track = f:CreateTexture(nil, "ARTWORK")
	track:SetAllPoints()
	UI.Mipped(track, SPIN.art .. "Track")
	UI.Tint(track, Theme.skin.on, SPIN.track)
	local turning = {}
	for i, part in ipairs({ { "Arc", Theme.skin.on, 1 }, { "Head", Theme.light, 0.9 } }) do
		local t = f:CreateTexture(nil, "ARTWORK", nil, i)
		t:SetAllPoints()
		UI.Mipped(t, SPIN.art .. part[1])
		UI.Tint(t, part[2], part[3])
		local group = t:CreateAnimationGroup()
		local turn = group:CreateAnimation("Rotation")
		turn:SetDegrees(-360)
		turn:SetDuration(SPIN.seconds)
		group:SetLooping("REPEAT")
		turning[i] = group
	end
	-- (Both started together, of one length: the spark stays on the head.)
	local function Turn()
		for _, group in ipairs(turning) do group:Play() end
	end
	f:SetScript("OnShow", Turn)
	f:SetScript("OnHide", function()
		for _, group in ipairs(turning) do group:Stop() end
	end)
	if f:IsVisible() then Turn() end
	return f
end

local function CreateCopyBox()
	local f = Mixin(CreateFrame("Frame", nil, UIParent), CopyBox)
	f:SetSize(COPY_BOX.w, COPY_BOX.h)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	local head = UI.Head(f, { size = "window", title = "", close = function() f:Hide() end })
	-- What it holds stands on its body, clear of the look's work round the edge, the box that much bigger (UI.Body).
	local body = UI.Body(f)
	UI.BodyFit(f, COPY_BOX.w, COPY_BOX.h)
	f.rows = {}
	f.title = head.title
	local hint = UI.Text(head, "Click or drag to select  \194\183  Ctrl+A for all  \194\183  Ctrl+C to copy", UI.TYPE.body, false, C.dim)
	hint:SetPoint("RIGHT", head.close, "LEFT", -10, 0)
	f.status = UI.Text(body, "", UI.TYPE.body, false, C.dim)
	f.status:SetPoint("BOTTOMLEFT", 14, 10)

	local top = head:GetHeight() + 10
	f.scroll = UI.ScrollArea(body, COPY_BOX.w - 28, COPY_BOX.h - top - 32)
	f.scroll:SetPoint("TOPLEFT", 14, -top)

	-- The edit box Ctrl+C copies from. It has keyboard focus while the box is open, so it also
	-- handles Ctrl+A and Esc. It sits invisible in a 1x1 scroll frame.
	local holder = CreateFrame("ScrollFrame", nil, f)
	holder:SetSize(1, 1)
	holder:SetPoint("BOTTOMRIGHT")
	holder:SetAlpha(0)
	local edit = CreateFrame("EditBox", nil, holder)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject(ChatFontNormal)
	edit:SetWidth(COPY_BOX.w)
	holder:SetScrollChild(edit)
	edit:SetScript("OnEscapePressed", function() f:Hide() end)
	edit:SetScript("OnKeyDown", function(_, key)
		if not (IsControlKeyDown() or IsMetaKeyDown()) then return end
		if key == "A" then
			f:Select(1, #f.lines)
		elseif key == "C" then
			f:Status(true)
		end
	end)
	-- Typing would replace the selection: restore it.
	edit:SetScript("OnTextChanged", function(_, typed)
		if typed then f:Select(f.anchor, f.last) end
	end)
	f.edit = edit

	f:SetScript("OnUpdate", function(self, elapsed)
		if self.dragging then self:Drag(elapsed) end
	end)
	f:SetScript("OnHide", function(self) self.dragging = nil end)
	return f
end

function UI.ShowCopyBox(title, text)
	local f = UI.copyBox
	if not f then
		f = CreateCopyBox()
		UI.copyBox = f
	end
	f.title:SetText(title)
	f:Show()
	f:Fill(text)
	f:Select(1, #f.lines)
	-- Scroll to the newest lines, one frame later: the range isn't known until the rows are laid out.
	C_Timer.After(0, function()
		f.scroll:SetVerticalScroll(f.scroll:GetVerticalScrollRange())
		f.scroll:Update()
	end)
end

-- A copy field: a word, a link or a few lines to copy, laid over the piece that shows them with all of it selected,
-- so Ctrl+C takes it (an addon is given no clipboard of its own to write). It says so at its end, says "Copied" as
-- the keys are pressed and goes a moment after; Escape, a click anywhere else, the keyboard taken elsewhere or its
-- piece going out of sight put it away too.
--   UI.CopyField(owner, text, opts) -> the field   -- owner: the frame or region it lies over, from its top left
--       opts.width   at least this wide (the owner's width, and never under COPY.least)
--       opts.cursor  it stands at the cursor, not on the owner (a link in a line of chat); the owner going out of
--                    sight still puts it away
--   UI.CopyFieldOf() -> the field while one is up (.owner, .text), else nil;   UI.CopyFieldClose()
do
	local COPY = { hint = "Ctrl+C to copy", done = "Copied", least = 170, row = 22, pad = 7, gap = 10, stay = 0.7, size = UI.TYPE.body }
	local field

	local function Close()
		if not (field and field.owner) then return end
		field.owner, field.text = nil, nil
		field:Hide()
	end
	UI.CopyFieldClose = Close

	function UI.CopyFieldOf()
		return field and field.owner and field or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		-- (Solid under its field's fill: what it lies over must not show through.)
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.hint = UI.Text(f, COPY.hint, UI.TYPE.small, false, C.dim)
		f.measure = f:CreateFontString(nil, "BACKGROUND")
		f.measure:SetFontObject(UI.TextFont(COPY.size))
		f.measure:SetJustifyH("LEFT")
		f.measure:SetAlpha(0)
		local edit = CreateFrame("EditBox", nil, f)
		edit:SetMultiLine(true)
		edit:SetAutoFocus(false)
		edit:SetFontObject(UI.TextFont(COPY.size))
		edit:SetJustifyH("LEFT")
		Theme.Ink(edit, C.head)
		edit:SetScript("OnEscapePressed", Close)
		edit:SetScript("OnEditFocusLost", Close)
		edit:SetScript("OnKeyDown", function(_, key)
			if key ~= "C" or not (IsControlKeyDown() or IsMetaKeyDown()) then return end
			f.hint:SetText(COPY.done)
			Theme.Ink(f.hint, C.good)
			local text = f.text
			C_Timer.After(COPY.stay, function()
				if f.text == text then Close() end
			end)
		end)
		-- Typing would replace what is selected: it is put back, selected.
		edit:SetScript("OnTextChanged", function(self, typed)
			if not typed or not f.text then return end
			self:SetText(f.text)
			self:HighlightText()
		end)
		f.edit = edit
		f:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnEvent", function(self)
			if not self:IsMouseOver() then Close() end
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then Close() end
		end)
		f:Hide()
		return f
	end

	function UI.CopyField(owner, text, opts)
		opts = opts or {}
		field = field or Make()
		local f = field
		f.owner, f.text = owner, text
		local wide, tall = owner:GetWidth(), owner:GetHeight()
		if issecretvalue(wide) or not wide then wide = COPY.least end
		if issecretvalue(tall) or not tall then tall = COPY.row end
		if opts.cursor then wide, tall = 0, COPY.row end
		wide = max(COPY.least, opts.width or 0, wide)
		f.hint:SetText(COPY.hint)
		Theme.Ink(f.hint, C.dim)
		local hint = math.ceil(f.hint:GetStringWidth())
		-- On one line where it fits beside the hint; else its lines down the field, the hint under them.
		f.measure:SetWidth(0)
		f.measure:SetWordWrap(false)
		f.measure:SetText(text)
		local line = math.ceil(f.measure:GetStringWidth())
		local one = not text:find("\n", 1, true) and line + hint + 2 * COPY.pad + COPY.gap <= max(wide, COPY.least * 2)
		f.edit:ClearAllPoints()
		f.hint:ClearAllPoints()
		if one then
			wide = max(wide, line + hint + 2 * COPY.pad + COPY.gap)
			tall = max(tall, COPY.row)
			f.edit:SetPoint("LEFT", COPY.pad, 0)
			f.edit:SetWidth(line + 4)
			f.hint:SetPoint("RIGHT", -COPY.pad, 0)
		else
			f.measure:SetWidth(wide - 2 * COPY.pad)
			f.measure:SetWordWrap(true)
			f.measure:SetText(text)
			tall = max(tall, math.ceil(f.measure:GetStringHeight()) + 2 * COPY.pad + 14)
			f.edit:SetPoint("TOPLEFT", COPY.pad, -COPY.pad)
			f.edit:SetWidth(wide - 2 * COPY.pad)
			f.hint:SetPoint("BOTTOMRIGHT", -COPY.pad, 5)
		end
		f:SetSize(wide, tall)
		f:ClearAllPoints()
		if opts.cursor then
			local x, y = GetCursorPosition()
			local s = UIParent:GetEffectiveScale()
			f:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s - COPY.pad, y / s)
		else
			f:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
		end
		f:Show()
		f:Raise()
		f.edit:SetText(text)
		f.edit:SetFocus()
		f.edit:HighlightText()
		return f
	end
end

-- A write field: a line to type, laid over the piece it is for (a note's pin), in the copy field's look, what is
-- there now selected. Enter keeps it (done(text), trimmed); Escape, a click elsewhere or the piece going out of
-- sight let it go (done(nil)). One at a time: another closes the first as let go.
--   UI.WriteField(owner, text, done, opts) -> the field   opts.width (WRITE.wide), opts.hint ("Enter to keep"),
--       opts.most (letters, WRITE.most); UI.WriteFieldOf() -> the field while one is up, else nil
do
	local WRITE = { hint = "Enter to keep", wide = 240, most = 120, row = 24, pad = 7, size = UI.TYPE.body }
	local field

	local function Finish(text)
		local f = field
		if not (f and f.owner) then return end
		local done = f.done
		f.owner, f.done = nil, nil
		f:Hide()
		if done then done(text) end
	end

	function UI.WriteFieldOf()
		return field and field.owner and field or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.hint = UI.Text(f, WRITE.hint, UI.TYPE.small, false, C.dim)
		f.hint:SetPoint("RIGHT", -WRITE.pad, 0)
		local edit = CreateFrame("EditBox", nil, f)
		edit:SetAutoFocus(false)
		edit:SetFontObject(UI.TextFont(WRITE.size))
		edit:SetJustifyH("LEFT")
		edit:SetPoint("LEFT", WRITE.pad, 0)
		edit:SetPoint("RIGHT", f.hint, "LEFT", -WRITE.pad, 0)
		edit:SetHeight(WRITE.row)
		Theme.Ink(edit, C.head)
		edit:SetScript("OnEnterPressed", function(self) Finish(strtrim(self:GetText() or "")) end)
		edit:SetScript("OnEscapePressed", function() Finish(nil) end)
		f.edit = edit
		f:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnEvent", function(self)
			if not self:IsMouseOver() then Finish(nil) end
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then Finish(nil) end
		end)
		f:Hide()
		return f
	end

	function UI.WriteField(owner, text, done, opts)
		opts = opts or {}
		Finish(nil)
		field = field or Make()
		local f = field
		f.owner, f.done = owner, done
		f.hint:SetText(opts.hint or WRITE.hint)
		f.edit:SetMaxLetters(opts.most or WRITE.most)
		f:SetSize(opts.width or WRITE.wide, WRITE.row + 4)
		f:ClearAllPoints()
		f:SetPoint("LEFT", owner, "RIGHT", 6, 0)
		f:Show()
		f:Raise()
		f.edit:SetText(text or "")
		f.edit:SetFocus()
		f.edit:HighlightText()
		return f
	end
end

-- A question to be sure of, laid under the piece it is about: a sentence or two, the button that does it and
-- Cancel. Enter does it; Escape, Cancel, a click elsewhere, a fight or the piece going out of sight let it go.
-- One at a time: another lets the first go.
--   UI.Confirm(owner, text, yes, done, opts) -> the card   yes: the button's words; done(): on yes only
--       opts.width (ASK.wide), opts.no ("Cancel"), opts.cancel(): called when it is let go
--   UI.ConfirmOf() -> the card while one is up, else nil;   UI.ConfirmClose() lets it go
do
	local ASK = { wide = 300, pad = 12, gap = 10, button = 24, least = 90, size = UI.TYPE.body, apart = 6 }
	local card

	local function Finish(yes)
		local f = card
		if not (f and f.owner) then return end
		local done, cancel = f.done, f.cancel
		f.owner, f.done, f.cancel = nil, nil, nil
		f:Hide()
		if yes then
			if done then done() end
		elseif cancel then
			cancel()
		end
	end
	UI.ConfirmClose = function() Finish(false) end

	function UI.ConfirmOf()
		return card and card.owner and card or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.text = UI.Text(f, "", ASK.size, false, C.text)
		f.text:SetPoint("TOPLEFT", ASK.pad, -ASK.pad)
		f.text:SetJustifyH("LEFT")
		f.text:SetWordWrap(true)
		f.no = UI.Button(f, "Cancel", ASK.least, function() Finish(false) end)
		f.no:SetPoint("BOTTOMRIGHT", -ASK.pad, ASK.pad)
		f.yes = UI.Button(f, "", ASK.least, function() Finish(true) end)
		f.yes:SetPoint("RIGHT", f.no, "LEFT", -ASK.apart, 0)
		-- (a modal: it has the keyboard while it is up, Enter and Escape its own)
		f:SetScript("OnKeyDown", function(_, key)
			if key == "ENTER" then
				Finish(true)
			elseif key == "ESCAPE" then
				Finish(false)
			end
		end)
		f:SetScript("OnShow", function(self)
			self:RegisterEvent("GLOBAL_MOUSE_DOWN")
			self:RegisterEvent("PLAYER_REGEN_DISABLED")
		end)
		f:SetScript("OnHide", function(self)
			self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
			self:UnregisterEvent("PLAYER_REGEN_DISABLED")
			self:EnableKeyboard(false)
		end)
		f:SetScript("OnEvent", function(self, event)
			-- (the click that asked, heard the same frame, is not a click elsewhere)
			if event == "GLOBAL_MOUSE_DOWN" and (self.at == GetTime() or self:IsMouseOver()) then return end
			Finish(false)
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then Finish(false) end
		end)
		f:Hide()
		return f
	end

	function UI.Confirm(owner, text, yes, done, opts)
		opts = opts or {}
		Finish(false)
		card = card or Make()
		local f = card
		f.owner, f.done, f.cancel, f.at = owner, done, opts.cancel, GetTime()
		local wide = opts.width or ASK.wide
		f.text:SetWidth(wide - 2 * ASK.pad)
		f.text:SetText(text)
		f.no:SetLabel(opts.no or "Cancel")
		-- (the button as wide as its words, never under the least)
		f.yes.text:SetWidth(0)
		f.yes.text:SetText(yes)
		f.yes:SetWidth(max(ASK.least, math.ceil(f.yes.text:GetStringWidth()) + 24))
		f.yes:SetLabel(yes)
		local tall = math.ceil(f.text:GetStringHeight())
		f:SetSize(wide, ASK.pad + tall + ASK.gap + ASK.button + ASK.pad)
		f:ClearAllPoints()
		f:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -ASK.apart)
		f:Show()
		f:Raise()
		f:EnableKeyboard(true)
		return f
	end
end

-- Esc for a card that isn't a UI.Window (the welcome, the send-off): it goes the way its × does. A menu or a
-- question open over it goes first. Every other key passes through to the game. Key propagation can't be changed
-- in a fight, so there it doesn't listen and Esc is the game's.
--   UI.Esc(frame, close) -> the frame that listens (frame.esc)   close(): what Esc does
function UI.Esc(frame, close)
	local keys = CreateFrame("Frame", nil, frame)
	keys:SetAllPoints(frame)
	keys:SetScript("OnKeyDown", function(self, key)
		if key ~= "ESCAPE" then
			self:SetPropagateKeyboardInput(true)
			return
		end
		self:SetPropagateKeyboardInput(false)
		if UI.MenuOwner() then
			UI.CloseMenu()
		elseif UI.ConfirmOf() then
			UI.ConfirmClose()
		else
			close()
		end
	end)
	keys:SetScript("OnShow", function(self) self:EnableKeyboard(not InCombatLockdown()) end)
	keys:RegisterEvent("PLAYER_REGEN_DISABLED")
	keys:RegisterEvent("PLAYER_REGEN_ENABLED")
	keys:SetScript("OnEvent", function(self, event) self:EnableKeyboard(event == "PLAYER_REGEN_ENABLED") end)
	keys:EnableKeyboard(not InCombatLockdown())
	frame.esc = keys
	return keys
end

-- Groups

local Group = {}
Group.__index = Group

function UI.Group(onChange)
	return setmetatable({ widgets = {}, onChange = onChange }, Group)
end

function Group:Add(w)
	table.insert(self.widgets, w)
	return w
end

function Group:Changed()
	if self.onChange then self.onChange() end
	self:Refresh()
end

function Group:Refresh()
	for _, w in ipairs(self.widgets) do w:Refresh() end
end

for _, kind in ipairs({ "Checkbox", "Switch", "Slider", "Dropdown", "ColorSwatch", "Input" }) do
	Group[kind] = function(self, parent, label, ...)
		local args = { ... }
		-- The setter is the argument just before opts; wrap it to notify the group.
		local setIndex = kind == "Slider" and 5 or (kind == "Dropdown" and 3 or 2)
		local set = args[setIndex]
		local opts = args[setIndex + 1]
		if kind == "Slider" and opts and opts.settle then
			-- A slider whose value is taken once its knob is let go (opts.settle): its steps change nothing
			-- yet, so the group hears of it when it settles.
			local own = {}
			for key, value in pairs(opts) do own[key] = value end
			own.settle = function(...) opts.settle(...); self:Changed() end
			args[setIndex + 1] = own
		else
			args[setIndex] = function(...) set(...); self:Changed() end
		end
		return self:Add(UI[kind](parent, label, unpack(args, 1, setIndex + 1)))
	end
end

-- Page header: emblem, title, accent line and tagline. Returns the emblem.

function UI.PageHeader(parent, addon, titleSize)
	local emblem = B.CreateEmblem(parent, addon.mark, 64)
	emblem:SetPoint("TOPLEFT", 24, -22)

	local title = B.CreateTitle(parent, addon.internal and "" or addon.suffix, titleSize or UI.TYPE.hero)
	title:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 22, 8)

	local bar = B.CreateLine(parent, 300, 2)
	bar:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, 0)

	local sub = UI.Text(parent, (addon.tagline or "") ..
		(addon.version and ("   |cff888888v" .. addon.version .. "|r") or ""), 13)
	sub:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -7)
	return emblem
end

-- UI.GlyphButton: a button holding a glyph rather than words, in the family's make (UI.KeyPress): the glyph
-- dim at rest, in the head's ink lit (under the mouse, or on), in the fill's on the primary.
--   UI.GlyphButton(parent, glyph, size, onClick, opts)   -- size: its height, and width unless opts.width
--       opts.glyph   the glyph's size (size - 8)          opts.fill   C.bgHot; C.fill for the primary
--       opts.tip     { title, text }: its hover
-- .glyph is the glyph's texture; b:SetOn, b:SetPrimary as UI.KeyPress's.
function UI.GlyphButton(parent, glyph, size, onClick, opts)
	opts = opts or {}
	-- (secure: a secure button, named `name`; its click is its attributes', set by the caller out of a fight.)
	local b = CreateFrame("Button", opts.name, parent, opts.secure and "SecureActionButtonTemplate" or nil)
	b:SetSize(opts.width or size, size)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.Mipped(b.glyph, glyph)
	b.glyph:SetPoint("CENTER")
	UI.GlyphFit(b.glyph, opts.glyph or size - 8)
	if opts.secure then
		b:RegisterForClicks("AnyUp")
	else
		b:SetScript("OnClick", function(self)
			if self.dimmed then return end
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			onClick(self)
		end)
	end
	if opts.tip then UI.Help(b, opts.tip[1], opts.tip[2]) end
	-- (A window's ×, known as one before its first paint: a look may dress it as the game's own close button.)
	if opts.cross then b.cross = b.glyph end
	if opts.maxi then b.maxi = true end   -- (a window's maximize: likewise, the game's own expand button)
	if opts.mini then b.mini = true end   -- (a window's minimize: the game's own hide button)
	return UI.KeyPress(b, { fill = opts.fill, glyphs = { b.glyph }, sink = { b.glyph } })
end

-- The × that closes a window or card: a square glyph button of `size`, the cross drawn `glyph` across.
UI.CLOSE_GLYPH = Shy.MEDIA .. "GlyphClose"

-- A secure one (`secure` = its name) presses the button its attributes name, in a fight too: the caller sets them.
function UI.Close(parent, size, glyph, onClick, secure)
	return UI.GlyphButton(parent, UI.CLOSE_GLYPH, size, onClick, { glyph = glyph, fill = C.bg, cross = true,
		secure = secure ~= nil, name = secure })
end

-- Custom headers stand their × once; a look option (Heritage Frame) moves the inner edge, so they
-- are stood again on SHY_THEME. Native windows go through kit:HeadRail on the same event.
local heads = setmetatable({}, { __mode = "k" })

local PlaceTabs
local function PlaceHead(head)
	local f, opts, size = head._house, head._opts, head.size
	local house = f and f.shyLook
	if house then house.owner = f end
	local mid = house and UI.HeadStripMid(house, size) or -head.mid
	head.mid = -mid
	-- (On a look's own title bar the head is the bar: as tall as it, its buttons as tall as it holds.)
	local band = house and UI.HeadBand(house)
	head:SetHeight(band and band.height or ((head.shyDesignH or (size.line + UI.LINE)) + (house and house.headGrow or 0)))
	-- From the left: the icon, then the words, nested inside the look's border (UI.HeadLeft).
	local x = UI.HeadLeft(house, size)
	if head.icon then
		head.icon:ClearAllPoints()
		head.icon:SetPoint("LEFT", head, "TOPLEFT", x, mid)
		x = x + (size.emblem or size.icon) + size.after
	end
	head.x = x
	local lift = opts and opts.lift or 0
	if head.title then
		head.title:ClearAllPoints()
		head.title:SetPoint("LEFT", head, "TOPLEFT", x, mid + lift)
	end
	-- The controls, one tight cluster from the right: the ×, then each shown button `apart` from the one before.
	local apart, right = size.apart or 2, UI.HeadCloseRight(house, size)
	local any = false
	if head.close then
		-- (A secure × stays where it stood through a fight.)
		if not (head.close:IsProtected() and InCombatLockdown()) then
			head.close:ClearAllPoints()
			head.close:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
		end
		right = right + size.control + apart
		any = true
	end
	for i, b in ipairs(head.buttons or {}) do
		local def = opts.buttons[i]
		if not def.glyph then b:SetHeight(band and math.min(band.control, size.control) or size.control) end
		-- (The maximize and minimize on a look's bar stand beside the ×, where the bar's right already counts them.)
		if band and (def.maxi or def.mini) then
			b:ClearAllPoints()
			b:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
		elseif not (def.hidden and not b:IsShown()) then
			b:ClearAllPoints()
			b:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
			right = right + (def.glyph and size.control or def.width or def[2]) + apart
			any = true
		end
	end
	-- Past the cluster the title's gap; with no controls, the strip's pad.
	right = any and right - apart + (size.gap or 8) or right + size.pad
	head.right = right
	if head.title then
		head.title:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid + lift)
	end
	-- (A look that seats the × its own way seats it again: one the window was given after it was dressed too.)
	if house and UI.OnHeadPlaced then UI.OnHeadPlaced(house) end
end

-- A header's tabs: after the title's words (a title stands to the controls, so its own width is the strip's), as far as
-- the controls, scrolling past that.
PlaceTabs = function(head)
	local tabs = head.tabs
	if not tabs then return end
	local title, words = head.title, 0
	if title then
		words = title.GetUnboundedStringWidth and title:GetUnboundedStringWidth() or title:GetWidth()
		if issecretvalue(words) or not words then words = 0 end
	end
	local left = head.x + (title and words + 30 or 0)
	tabs:ClearAllPoints()
	-- (On a look's own title bar: after its words, as tall as the bar.)
	local band = UI.HeadBand(head._house)
	local tall = band and band.height or tabs.shyTall
	tabs:SetTextSize(band and band.text or nil)
	if tabs:GetHeight() ~= tall then
		tabs:SetHeight(tall)
		for _, t in ipairs(tabs.tabs) do t:SetHeight(tall) end
	end
	if band then
		left = band.after
		tabs:SetPoint("LEFT", head, "TOPLEFT", left, -band.mid)
	else
		tabs:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", left, 0)
	end
	local wide = head:GetWidth()
	if not issecretvalue(wide) and wide and wide > 0 and head.right then tabs:SetRoom(math.max(60, wide - left - head.right)) end
end

-- (A head out of sight is laid as it comes into sight.)
local function Replace(head)
	PlaceHead(head)
	PlaceTabs(head)
end
Shy:On("SHY_THEME", function()
	for head in pairs(heads) do
		if not Shy.WhenSeen(head, head, Replace) then Replace(head) end
	end
end)
Shy:On("SHY_FONT", function()
	for head in pairs(heads) do PlaceTabs(head) end
end)

-- A header: the title strip, the accent line and what stands in the strip, in one of the three
-- sizes of UI.HEAD. Draws the panel too, unless opts.panel is false.
--   local head = UI.Head(frame, {
--       size = "piece" | "window" | "main",   -- "piece" unless told
--       title = "Find",                       -- words in the display font, or
--       brand = "Quest",                      -- an addon's own name (ShyQuest), as words like any title
--       height = 34,                         -- the strip's height (UI.HeadSize): taller than its size's own, for a header that
--                                            -- holds more (a search box, tabs); never under what its controls need
--       lift = 7,                             -- the title stands this far above the middle (a line under it)
--       icon = path,                         -- before the title: a small icon (window) or the glowing emblem (main)
--       close = function() end,               -- the × at the right
--       buttons = { { "Options", 76, fn }, { "Who", 54, fn } },   -- right to left, after the ×; a glyph control is
--                                            -- { glyph = path, tip = { title, words }, click = fn, hidden = true|nil };
--                                            -- a search box { search = { placeholder, onChange }, width = 160 } (UI.SearchBox).
--                                            -- One made `hidden` comes and goes, keeping no room while away:
--                                            -- show or hide it, then head:Place()
--       tabs = { labels, onSelect },          -- standing on the accent line, after the title, in the same row
--       drag = box,                           -- a Shy.HUD box the header drags
--       bare = true,                          -- a splash's: no strip and no title, only its controls at the top right
--                                            -- over the content, which starts at the top (the header still drags it)
--       panel = { hud, brackets, fill, cap, facets, line } or false,
--       body = true,                          -- a piece on screen (panel.hud) whose content can step in by the
--                                            -- look's clearance inside the size its plan gives it: it gets a body
--                                            -- (UI.Body) too. A window always has one; false: none
--   })
-- Returns the header frame, the panel's width and as tall as the header down to the line's foot:
-- .title, .icon, .close, .buttons, .tabs, .size (its UI.HEAD entry), .x (where the title starts),
-- .mid (the strip's middle, down from the top) and .right (how far in from the right edge the
-- controls end).
function UI.Head(f, opts)
	opts = opts or {}
	local size = UI.HeadSize(opts.size, opts.height)
	if opts.panel ~= false then
		local panel = opts.panel or {}
		-- A console piece's `title` is the whole header; a window's is the strip inside the edge. A bare one has none:
		-- its accent line runs just inside the top edge and its content starts under it.
		if not opts.bare then panel.title = panel.cap and size.line or size.line - 2 end
		panel.lip = size.lip
		-- A window wears the theme's look as the pieces on screen do.
		if panel.window == nil and panel.looks == nil then panel.window = true end
		UI.Panel(f, panel)
		-- Where its content stands, clear of the look's work (UI.Body): every window's; a piece on screen's only where
		-- it says so (opts.body), since a piece keeps the size the screen's plan gives it and its content must have
		-- room to step in. (A piece without one wears no work inside its edge: g.cleared.)
		if opts.body or (opts.body == nil and not panel.hud) then UI.Body(f) end
	end
	-- (A window's header grows in a look with a thick frame: UI.HeadGrow. A piece's words drop instead: UI.HeadDrop.)
	if f.shyLook and (opts.size == "window" or opts.size == "main") then f.shyLook.headGrows, f.shyLook.headSize = true, size end
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(size.line + UI.LINE)
	head.shyDesignH = size.line + UI.LINE   -- (the height it is made for: a look's title bar may hold it shorter)
	-- (Where its window's content starts under it: a bare one's starts at the top, its controls over it.)
	head.shyUnder = opts.bare and 0 or head.shyDesignH
	head.size, head.mid = size, UI.HeadMiddle(2, size.line - 2, size.lip)   -- the middle every header's words stand on
	if opts.brand then head.brandWords = B.Plain(opts.brand) end   -- (its name, for a look that titles it)
	if opts.drag then Shy.HUD.DragHandle(opts.drag, head) end

	local x = size.pad
	if opts.icon then
		if size.emblem then
			head.icon = B.CreateEmblem(head, opts.icon, size.emblem)
			head.icon:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid)
			x = x + size.emblem + size.after
		else
			head.icon = head:CreateTexture(nil, "ARTWORK")
			head.icon:SetSize(size.icon, size.icon)
			head.icon:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid)
			Theme.Icon(head.icon, opts.icon)
			x = x + size.icon + size.after
		end
	end
	head.x = x
	local words = opts.brand and B.Plain(opts.brand) or opts.title
	if words then
		head.title = UI.TitleText(head, words, size.text)
		head.title:SetWordWrap(false)
		head.title:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid + (opts.lift or 0))
	end
	-- Its words are the head's title (a look may set them off: UI.LookTitle).
	if head.title and f.shyLook then UI.LookTitle(f.shyLook, head.title, true) end

	head._house, head._opts = f, opts
	if not f.head then f.head = head end
	if opts.close then
		head.close = UI.Close(head, size.control, size.glyph, opts.close)
	end
	head.buttons = {}
	for i, def in ipairs(opts.buttons or {}) do
		local b
		if def.glyph then
			b = UI.GlyphButton(head, def.glyph, size.control, def.click, { glyph = size.glyph, fill = C.bg, tip = def.tip, maxi = def.maxi,
				mini = def.mini })
		elseif def.search then
			b = UI.SearchBox(head, def.width, { height = size.control, placeholder = def.search.placeholder,
				onChange = def.search.onChange, onEnter = def.search.onEnter })
		else
			b = UI.Button(head, def[1], def[2], def[3])
			b:SetHeight(size.control)
			UI.SetFill(b, C.bg)
		end
		if def.hidden then b:Hide() end
		head.buttons[i] = b
	end
	head.Place = function(self)
		PlaceHead(self)
		PlaceTabs(self)
	end
	PlaceHead(head)
	heads[head] = true
	if opts.tabs then
		-- (In the header's own row: in its title's type and as tall as its strip.)
		head.tabs = UI.Tabs(head, opts.tabs[1], opts.tabs[2], nil, size.text, f, { tall = size.line - size.lip })
		PlaceTabs(head)
	end
	-- Its window's look fitted again now its head is here (a look may title it, or lay the head on a bar of its own),
	-- the body placed for the head's height, and the head laid on what the look made of it.
	if f.shyLook then UI.LookFit(f.shyLook, true) end
	if f.shyLook then UI.HeadFit(f.shyLook) end
	if f.shyBody then UI.PlaceBody(f) end
	head:Place()
	return head
end

-- A window: a Shy.HUD box (window = true) on a panel with a header, over what is under it,
-- closed by Esc. opts are Shy.HUD.Create's (id, title, width, height, point, shown, secure, inCombat, hang, free, grip:
-- every corner and side scales a window unless `grip` says it flows) and:
--   name      a global name for the box, so Esc closes it (UISpecialFrames)
--   strata    frame strata
--   onClose   called when the window is hidden by Esc, its × or its own Hide, never by a parent's
--   close     what the × does (hides the window, unless told; a hide runs onClose)
--   head      UI.Head's opts; "main" unless told. The header drags the window.
--   maximize  true: a glyph in the header fills the screen with the window and puts it back (UI.Maximize)
--   portrait  false: no round portrait in a look that shows one (the native look); its content starts under the bar.
--             A picture (a game icon's path or file): what that portrait shows.
--   fold      true: a window that stays up while you play (the map, its quests). A click on its header folds it to the
--             header and opens it again, and it turns over its header where there's no room under it (UI.WindowFold)
-- Returns the box, with .head.

-- UI.Maximize(box, on, follow): a window fills the screen, over what is under it, or goes back to its own size and
-- place (follow: under the cursor, held at the same share of its width, as a maximized window dragged comes away).
-- A window flows, never scales: its grip's flow is told the new width and height each time, and it lays itself out
-- for them. box.maxed while it fills the screen; box.maxButton, if it has one, wears Maximize or Restore. A window
-- made with `maximize` that is dragged or sized while maximized is put back first.
function UI.Maximize(box, on, follow)
	on = on and true or false
	if on == (box.maxed ~= nil) then return end
	if InCombatLockdown() and box:IsProtected() then return end   -- (a protected window stays as it is in a fight)
	if on and UI.IsFolded and UI.IsFolded(box) then UI.SetFolded(box, false) end   -- (folded, it opens first)
	if on then
		box.maxed = { box:GetWidth(), box:GetHeight(), box:GetFrameStrata() }
		box:ClearAllPoints()
		box:SetAllPoints(UIParent)
		box:SetFrameStrata("HIGH")
		box:Raise()
	else
		local size = box.maxed
		box.maxed = nil
		box:ClearAllPoints()
		box:SetSize(size[1], size[2])
		if follow then
			local s = box:GetEffectiveScale()
			local x, y = GetCursorPosition()
			x, y = x / s, y / s
			local share = (x - (box:GetLeft() or x)) / math.max(1, UIParent:GetWidth())
			box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x - share * size[1], y + (box.head and box.head.mid or 0))
		else
			Shy.HUD.Apply(box)
		end
		box:SetFrameStrata(size[3])
	end
	if box.maxButton then
		UI.Mipped(box.maxButton.glyph, Shy.MEDIA .. (on and "GlyphRestore" or "GlyphMaximize"))
		box.maxButton.maxed = on and true or nil
		-- (Only while it wears the game's button: its red art stays built after another look is worn.)
		local wears = box.maxButton.shyKeyMake
		if wears and wears.again then wears.again(box.maxButton) end
	end
	if box.shyFlow then
		-- (told its body's size, as the grip tells it: UI.Body)
		local l, t, r, b = UI.BodyIn(box)
		local w, h = box:GetWidth(), box:GetHeight()
		if on then w, h = UIParent:GetWidth(), UIParent:GetHeight() end
		box.shyFlow(box, w - l - r, h - t - b)
	end
	UI.FoldLookAgain(box)   -- (filling the screen it hangs under its header; given back, it may turn again)
end
-- A maximized window whose look's clearance changes is laid out again for the room its body has now.
Shy:On("SHY_BODY", function(box)
	if type(box) == "table" and box.maxed and box.shyFlow then box.shyFlow(box, UI.BodySize(box)) end
end)
Shy:On("SHY_HUD_MOVING", function(box)
	if type(box) == "table" and box.shyMaximize and box.maxed then UI.Maximize(box, false, true) end
end)

-- A window's foot band (a strip holding its buttons): a look's own `foot` where it gives one (the game's own look: its
-- frame's title band under a line of its bronze), so the foot reads as part of the frame; else the family's make
-- (UI.GROOVE): a floor a little darker than the window, a groove along its top and a lip of light under the groove.
-- Every foot of ours is one of these, painted here, so a look's foot reaches them all.
--   UI.FootBand(frame)          the band on a frame: frame.floor, frame.groove, frame.lip, painted now and on every
--                               change of theme. Returns the frame
--   UI.Groove(frame, side)      the groove alone along a frame's "TOP" (the default) or "BOTTOM" edge, the lip inside
--                               it: a seam between two parts. Returns groove, lip
--   UI.PaintFoot(fill, rule, lip)   textures of your own painted for the look worn now (any may be nil; a look's own
--                               foot puts the lip away); call again on SHY_THEME
local FOOT_INKS = { dark = { 0, 0, 0 }, light = { 1, 1, 1 } }
function UI.PaintFoot(fill, rule, lip)
	local foot = UI.LookSays("foot")
	local G = UI.GROOVE
	if foot then
		if fill then UI.Paint(fill, foot.fill, foot.fillA) end
		if rule then UI.Paint(rule, foot.rule, foot.ruleA) end
	else
		if fill then UI.Paint(fill, FOOT_INKS.dark, G.floor) end
		if rule then UI.Paint(rule, FOOT_INKS.dark, G.groove) end
	end
	if lip then
		UI.Paint(lip, FOOT_INKS.light, G.lip)
		lip:SetShown(not foot)
	end
end

do
	local function Line(frame, side)
		local top = side ~= "BOTTOM"
		local groove = frame:CreateTexture(nil, "BORDER")
		groove:SetHeight(1)
		groove:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT")
		groove:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT")
		local lip = frame:CreateTexture(nil, "BORDER")
		lip:SetHeight(1)
		lip:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", 0, top and -1 or 1)
		lip:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT", 0, top and -1 or 1)
		return groove, lip
	end
	-- (Every groove and band dyed again by one listener, as each comes into sight.)
	local grooves = setmetatable({}, { __mode = "k" })   -- groove -> its lip
	local bands = setmetatable({}, { __mode = "k" })
	local function DyeGroove(groove) UI.PaintFoot(nil, groove, grooves[groove]) end
	local function DyeBand(frame) UI.PaintFoot(frame.floor, frame.groove, frame.lip) end
	Shy:On("SHY_THEME", function()
		Shy.EachSeen(grooves, DyeGroove)
		Shy.EachSeen(bands, DyeBand)
	end)
	function UI.Groove(frame, side)
		local groove, lip = Line(frame, side)
		grooves[groove] = lip
		DyeGroove(groove)
		return groove, lip
	end
	function UI.FootBand(frame)
		frame.floor = frame:CreateTexture(nil, "BACKGROUND")
		frame.floor:SetAllPoints()
		frame.groove, frame.lip = Line(frame, "TOP")
		bands[frame] = true
		DyeBand(frame)
		return frame
	end
end

-- A strip across a window, inside its look's frame and its work (UI.BodyFlush): a foot on its body's bottom, or a
-- band `y` under its body's top. A look whose frame lies inside the window's edge (the terminal look's line, the
-- native frame, the tooled leather's carving) keeps it in sight beside the strip. `x` more in from each side, the
-- strip's own. `tall`: a foot's top stays that far over the body's bottom, whatever the frame takes under it (what
-- stands over the foot ends there). Placed again as the look or the body's clearance changes.
--   UI.PlaceFoot(foot, box [, x [, tall]])
--   UI.PlaceBand(band, box, y [, x])
local feet = setmetatable({}, { __mode = "k" })
local stripsWaiting = setmetatable({}, { __mode = "k" })   -- protected strips to place once a fight is over
local function FootAgain(strip, box, at)
	if InCombatLockdown() and strip:IsProtected() then
		stripsWaiting[strip] = true
		return
	end
	local body = box.shyBody or box
	local x, y, tall = at[2], at[3], at[4]
	local l, r, b = UI.BodyFlush(box)
	strip:ClearAllPoints()
	if y then
		strip:SetPoint("TOPLEFT", body, "TOPLEFT", l + x, -y)
		strip:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(r + x), -y)
	else
		strip:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", l + x, b)
		strip:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -(r + x), b)
		if tall then strip:SetHeight(max(1, tall - b)) end
	end
end
function UI.PlaceFoot(foot, box, x, tall)
	feet[foot] = { box, x or 0, nil, tall }
	FootAgain(foot, box, feet[foot])
end
function UI.PlaceBand(band, box, y, x)
	feet[band] = { box, x or 0, y or 0 }
	FootAgain(band, box, feet[band])
end
do
	local function Refoot(strip)
		local at = feet[strip]
		if at then FootAgain(strip, at[1], at) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(feet, Refoot) end)
end
Shy:On("SHY_BODY", function(box)
	for strip, at in pairs(feet) do
		if at[1] == box then FootAgain(strip, box, at) end
	end
end)
do
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function()
		for strip in pairs(stripsWaiting) do
			stripsWaiting[strip] = nil
			local at = feet[strip]
			if at then FootAgain(strip, at[1], at) end
		end
	end)
end

-- A window's name said anew (its words change: a greeting by name), for a look that titles windows its own way (the
-- native look's title bar: UI.OnWindowTitle, which it sets).
function UI.WindowTitle(box, text)
	box.shyTitle = text
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- A window's head holding more than its words now (what it is doing, its steps), or not: a look's title bar stands
-- its words at its left then, and the rest after them (UI.HeadBand's `after`).
function UI.HeadBusy(box, on)
	box.shyHeadBusy = on and true or nil
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

function UI.Window(opts)
	local box
	box = Shy.HUD.Create({
		id = opts.id, title = opts.title, name = opts.name, width = opts.width, height = opts.height,
		point = opts.point, shown = opts.shown, secure = opts.secure, inCombat = opts.inCombat, hang = opts.hang, grip = opts.grip, window = true,
		dock = opts.dock,   -- (beside another window: Shy.HUD's `dock`)
		free = opts.free,
	})
	box:SetToplevel(true)
	box:EnableMouse(true)   -- so clicks don't fall through to the world
	if opts.strata then box:SetFrameStrata(opts.strata) end
	if opts.name then
		_G[opts.name] = box
		table.insert(UISpecialFrames, opts.name)
	end
	if opts.onClose or opts.secure then
		-- OnHide also fires when a parent hides; only the window's own hide counts as closing.
		box:HookScript("OnHide", function(self)
			if self:IsShown() then return end
			-- A secure window hidden in a fight (its state driver) is only away: it comes back after.
			if opts.secure and InCombatLockdown() then return end
			if opts.onClose then opts.onClose(self) end
			-- Closed (Esc, its ×): its state driver is told, or it shows the window again within a moment.
			if opts.secure then Shy.HUD.Update(self) end
		end)
	end
	local head = opts.head or {}
	head.size = head.size or "main"
	head.drag = box
	if head.close == nil then head.close = opts.close or function() box:Hide() end end
	-- (a flow of its own lays the window out for a size; `true` is the HUD's own: it is only resized)
	box.shyFlow = opts.grip and type(opts.grip.flow) == "function" and opts.grip.flow or nil
	if opts.maximize then
		-- (the first of the header's controls after the ×)
		head.buttons = head.buttons or {}
		table.insert(head.buttons, 1, { glyph = Shy.MEDIA .. "GlyphMaximize", maxi = true,
			click = function() UI.Maximize(box, not box.maxed) end })
	end
	-- (`portrait = false`: no round portrait where a look would show one, the native look's. Before it is dressed.)
	box.shyPortraitless = opts.portrait == false or nil
	if opts.portrait then box.shyPortraitIcon = opts.portrait end
	box.head = UI.Head(box, head)
	box.shyIcon = head.icon   -- (its mark, for a look that shows it large: the native look's portrait)
	-- (A look seats the maximize as it fits the window, the native one beside its × at the game's size: fitted again now
	-- it is known, or it stood at its own size until something laid the window out again.)
	if opts.maximize then
		box.shyMaximize = true
		box.maxButton = box.head.buttons[1]
		if box.shyLook then UI.LookFit(box.shyLook, true) end
	end
	-- One that stays up while you play folds to its header, and turns over it where there's no room under it.
	if opts.fold then UI.WindowFold(box) end
	-- Its content laid on its body (UI.Body), and the window as big as it was made with its look's clearance besides:
	-- one that flows through its grip, which counts it from here on (its made size is its body's: box.shyMade).
	if opts.grip and opts.grip.flow then
		box.shyMade = { opts.width, opts.height }
		local l, t, r, b = UI.BodyIn(box)
		-- (Docked `tall` beside a window that is there already: as tall as it from the first frame, before its grip
		-- has hold of it.)
		Shy.HUD.Resize(box, opts.width + l + r, Shy.HUD.DockTall(box) or opts.height + t + b)
	else
		UI.BodyFit(box, opts.width, opts.height)
	end
	return box
end

-- Text with the accent in escape codes (B.Name, UI.Hex) keeps the color it was written in.
-- UI.Themed writes it now and again on every theme change.
--   UI.Themed(fontString, function() return B.Name("Tip") end)

local themed = setmetatable({}, { __mode = "k" })

function UI.Themed(fontString, write)
	themed[fontString] = write
	fontString:SetText(write())
end

do
	local function Rewrite(fontString)
		local write = themed[fontString]
		if write then fontString:SetText(write()) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(themed, Rewrite) end)
end

UI.Hex, UI.Wrap = Theme.Hex, Theme.Wrap

-- UI.Armed: an attention mark on a frame. Colored brackets on its corners and a light that crosses its
-- top edge, pauses, and repeats. Flat color bars a whole number of screen pixels thick; no art files.
--
--   local mark = UI.Armed(frame, opts)   -- a child frame over `frame`, hidden until armed
--       opts.arm     bracket arm length (9)
--       opts.thick   thickness in units (1.6: two pixels on most screens)
--       opts.out     distance outside the frame's edge (0; negative: inside)
--       opts.light   width of the light (40)
--   mark:Arm(color, cycle, crossing)     -- { r, g, b }; the light starts every `cycle` seconds (2.6)
--                                        -- and takes `crossing` seconds to cross (1.4)
--   mark:Disarm()

do
	local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

	local function Lit(c, white)
		return c[1] + (1 - c[1]) * white, c[2] + (1 - c[2]) * white, c[3] + (1 - c[3]) * white
	end

	local function Run(self)
		local t = (GetTime() - self.since) % self.cycle
		local span = self.clip:GetWidth() + self.wide
		self.light:SetPoint("LEFT", self.clip, "LEFT", min(t / self.crossing, 1) * span - self.wide, 0)
	end

	local function Arm(self, color, cycle, crossing)
		local r, g, b = Lit(color, 0.3)
		for _, t in ipairs(self.brackets) do t:SetColorTexture(r, g, b) end
		r, g, b = Lit(color, 0.6)
		Shy.Gradient(self.rise, "HORIZONTAL", color[1], color[2], color[3], 0, r, g, b, 1)
		Shy.Gradient(self.fall, "HORIZONTAL", r, g, b, 1, color[1], color[2], color[3], 0)
		self.cycle, self.crossing = cycle or 2.6, crossing or 1.4
		-- Re-arming while shown doesn't restart the light.
		if not self:IsShown() then self.since = GetTime() end
		self:Show()
	end

	function UI.Armed(frame, opts)
		opts = opts or {}
		local arm, out, wide = opts.arm or 9, opts.out or 0, opts.light or 40
		local m = CreateFrame("Frame", nil, frame)
		m:SetPoint("TOPLEFT", frame, "TOPLEFT", -out, out)
		m:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out, -out)
		local thick = PixelUtil.GetNearestPixelSize(opts.thick or 1.6, frame:GetEffectiveScale(), 1)   -- whole screen pixels
		m.brackets = {}
		for _, corner in ipairs(CORNERS) do
			local across, down = m:CreateTexture(nil, "OVERLAY"), m:CreateTexture(nil, "OVERLAY")
			across:SetSize(arm, thick)
			down:SetSize(thick, arm)
			across:SetPoint(corner)
			down:SetPoint(corner)
			m.brackets[#m.brackets + 1] = across
			m.brackets[#m.brackets + 1] = down
		end
		-- A clipping strip between the top two brackets holds the light.
		m.clip = CreateFrame("Frame", nil, m)
		m.clip:SetPoint("TOPLEFT", arm, 0)
		m.clip:SetPoint("TOPRIGHT", -arm, 0)
		m.clip:SetHeight(thick)
		m.clip:SetClipsChildren(true)
		m.light = CreateFrame("Frame", nil, m.clip)
		m.light:SetSize(wide, thick)
		m.light:SetPoint("LEFT", m.clip, "LEFT", -wide, 0)   -- off-strip; Run moves it
		-- Two gradients: up to the bright middle, and down again.
		m.rise, m.fall = m.light:CreateTexture(nil, "OVERLAY"), m.light:CreateTexture(nil, "OVERLAY")
		m.rise:SetPoint("TOPLEFT")
		m.rise:SetPoint("BOTTOMRIGHT", m.light, "BOTTOM")
		m.fall:SetPoint("TOPLEFT", m.light, "TOP")
		m.fall:SetPoint("BOTTOMRIGHT")
		for _, t in ipairs({ m.rise, m.fall }) do
			t:SetColorTexture(1, 1, 1)
			t:SetBlendMode("ADD")
		end
		m.wide, m.cycle, m.crossing, m.since = wide, 2.6, 1.4, 0
		m.Arm, m.Disarm = Arm, m.Hide
		m:Hide()
		m:SetScript("OnUpdate", Run)
		return m
	end
end

-- Steps in a header: a numbered dot and a name each, a rule between. Those done are checked in a ring (and, with
-- onClick, a way back to them), the one up is lit, those to come dim. The welcome's and the guided walk's.
--   UI.Stepper(parent, compact)   st:Set(names, at, onClick)  names: { "Play as", ... }; none hides it. st.items: one
--                                 a step. compact: only the one up is named, the others dots a short rule apart (a long
--                                 walk: setup's). Under the mouse a dot lights and its name eases out beside it, the
--                                 steps after it making room; a click on any but the one up goes there (onClick(i))
-- EASE: seconds a name takes to come out or go back in.
UI.STEPPER = { DOT = 18, GAP = 6, RULE = 18, BETWEEN = 30, SHORT = 8, CLOSE = 16, EASE = 0.14 }
function UI.Stepper(parent, compact)
	local K = UI.STEPPER
	local st = CreateFrame("Frame", nil, parent)
	st:SetSize(1, K.DOT)
	st.items = {}
	st.count = 0
	local between, rule = compact and K.CLOSE or K.BETWEEN, compact and K.SHORT or K.RULE

	-- How far out each name stands (0 in, 1 out): the one up always out; with compact, one under the mouse eases out.
	local function Out(item)
		if not compact or item.up then return 1 end
		return item.open or 0
	end

	-- Every step where it stands now: a name out as far as it is, the steps after it that much further on.
	local function Lay()
		local x = 0
		for i = 1, st.count do
			local item = st.items[i]
			if i > 1 then x = x + between end
			item:ClearAllPoints()
			item:SetPoint("LEFT", st, "LEFT", x, 0)
			local out = Out(item)
			local wide = math.ceil(item.name:GetStringWidth())
			local shown = out > 0
			item.clip:SetShown(shown)
			item.clip:SetWidth(math.max(1, wide * out))
			item.name:SetAlpha(out)
			local w = K.DOT + (shown and (K.GAP + wide * out) or 0)
			item:SetWidth(w)
			x = x + w
		end
		st:SetWidth(math.max(x, 1))
	end

	-- (Eased toward where each wants to be, a frame at a time, and still once all are there.)
	local function Ease(_, elapsed)
		local moving = false
		for i = 1, st.count do
			local item = st.items[i]
			local want = item.want or 0
			local now = item.open or 0
			if now ~= want then
				local step = elapsed / K.EASE
				now = want > now and math.min(want, now + step) or math.max(want, now - step)
				item.open = now
				moving = moving or now ~= want
			end
		end
		Lay()
		if not moving then st:SetScript("OnUpdate", nil) end
	end
	local function Move()
		st:SetScript("OnUpdate", Ease)
	end

	-- A dot's colors: done a mint ring round the check, the one up lit, those to come dim; under the mouse a step that
	-- can be gone to lights a little more.
	local function Paint(item)
		local over = item.over and item.go
		UI.Tint(item.dot, item.done and C.good or item.up and C.hot or over and C.text or C.border)
		UI.Ink(item.name, item.up and C.head or (item.done or over) and C.text or C.dim)
		UI.Ink(item.num, item.up and C.bg or over and C.bg or C.dim)
	end

	function st:Set(names, at, onClick)
		names = names or {}
		for i, name in ipairs(names) do
			local item = self.items[i]
			if not item then
				item = CreateFrame("Button", nil, self)
				item:SetHeight(K.DOT)
				item.dot = item:CreateTexture(nil, "ARTWORK")
				UI.Mipped(item.dot, Shy.Skin.GLYPH.dot)
				item.dot:SetSize(K.DOT, K.DOT)
				item.dot:SetPoint("LEFT")
				item.ring = item:CreateTexture(nil, "ARTWORK", nil, 1)
				UI.Mipped(item.ring, Shy.Skin.GLYPH.dot)
				item.ring:SetSize(K.DOT - 3, K.DOT - 3)
				item.ring:SetPoint("CENTER", item.dot)
				item.num = UI.Text(item, "", UI.TYPE.small, true, C.bg)
				Theme.Centre(item.num, item.dot)
				item.check = item:CreateTexture(nil, "OVERLAY")
				UI.Mipped(item.check, Shy.MEDIA .. "GlyphCheck")
				item.check:SetSize(10, 10)
				item.check:SetPoint("CENTER", item.dot)
				-- (The name in a frame that shows only as much of it as is out: it comes out from the dot.)
				item.clip = CreateFrame("Frame", nil, item)
				item.clip:SetPoint("LEFT", item.dot, "RIGHT", K.GAP, 0)
				item.clip:SetHeight(K.DOT)
				item.clip:SetClipsChildren(true)
				item.name = UI.Text(item.clip, "", UI.TYPE.body, false, C.text)
				item.name:SetPoint("LEFT")
				item.name:SetWordWrap(false)
				item.rule = item:CreateTexture(nil, "ARTWORK")
				item.rule:SetSize(rule, 1)
				item.rule:SetPoint("RIGHT", item, "LEFT", -(compact and (between - rule) / 2 or K.GAP), 0)
				UI.Paint(item.rule, C.border, 1)
				item:SetScript("OnClick", function(b)
					if b.go and b.onClick then
						PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
						b.onClick(b.index)
					end
				end)
				item:SetScript("OnEnter", function(b)
					b.over = true
					Paint(b)
					if compact and not b.up then
						b.want = 1
						Move()
					end
				end)
				item:SetScript("OnLeave", function(b)
					b.over = nil
					Paint(b)
					if compact then
						b.want = 0
						Move()
					end
				end)
				self.items[i] = item
			end
			local done, up = i < at, i == at
			-- (Compact: any step but the one up can be gone to. Else only back, to one done.)
			local go = onClick ~= nil and not up and (compact or done)
			item.index, item.onClick, item.go, item.done, item.up = i, onClick, go, done, up
			item.name:SetText(name)
			item.num:SetText(i)
			item.num:SetShown(not done)
			item.ring:SetShown(done)
			UI.Tint(item.ring, C.bg)
			item.check:SetShown(done)
			UI.Tint(item.check, C.good)
			item.rule:SetShown(i > 1)
			if up then item.open, item.want = 1, 1 elseif not item.over then item.want = 0 end
			Paint(item)
			item:Show()
		end
		for i = #names + 1, #self.items do self.items[i]:Hide() end
		self.count = #names
		Lay()
		self:SetShown(#names > 0)
		Move()
	end
	return st
end

-- Shy.Reload("Why, in a sentence.")
--
-- This client blocks C_UI.Reload() from addon code, even on a hardware click ("Interface action failed
-- because of an AddOn"). A secure macro button running /reload works, so this shows a small panel with
-- that button. The button is protected, so the panel waits until combat ends.
--
-- Shy.HoldReload(true) ... Shy.HoldReload(false): for a caller that reloads itself with a secure button
-- of its own (the setup window's Finish). Meanwhile Shy.Reload only notes it was asked; the second call
-- returns whether it was.
-- From a button, a timer or an event, call this. ReloadUI() does work from a typed slash command (/rl).
--
-- Every reason asked for is kept until the reload: one reload answers them together. The panel says one alone as it
-- is, and several as one plain line. Shy.Reload(words, patient, key): `key` names what asked, so Shy.Unreload(key)
-- takes the reason back once that is undone (a part turned on, then put back to sleep). Shy.Reload(words, true): one that can wait. A character about to be offered setup (Shy.Setup.Pending) is shown
-- no panel for it: setup's own reload is that reload. While setup is up (Shy.Setup.Holding) none is shown at all:
-- its Finish reloads.
--   Shy.ReloadOwed()   whether a reason waits       Shy.ReloadAsk()   the panel now, if one does (setup put away)
--   Shy.ReloadAway()   the panel put away, its reasons kept
-- Bus SHY_RELOAD when a new reason waits.

local reload = { frame = nil, waiting = nil, reasons = {}, keys = {} }

-- The panel: its headline under a line, what waits in a sentence, and its foot: Later, and Reload (a secure macro
-- button: the click runs /reload). W: its width; GAP: under the sentence; BAND: the foot. MANY: several reasons.
local RELOAD = { W = 400, PAD = 16, GAP = 18, BAND = 48, MANY = "One quick reload and you're all set." }

local function BuildReload()
	local K = RELOAD
	local f = CreateFrame("Frame", "ShyReloadPrompt", UIParent)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	f:SetFrameStrata("DIALOG")
	f:EnableMouse(true)   -- so clicks don't fall through to the world
	f:Hide()
	UI.Head(f, { size = "window", brand = "" })
	-- Its words and buttons on its body: clear of the look's work round the edge, the prompt that much bigger.
	local body = UI.Body(f)
	local inner = K.W - 2 * K.PAD
	local top = 36
	f.title = UI.Text(body, "Almost done", UI.TYPE.page, true, C.hot)
	f.title:SetPoint("TOPLEFT", K.PAD, -top)
	f.rule = B.CreateLine(body, 72, 2, 16, true)
	f.rule:SetPoint("TOPLEFT", K.PAD, -(top + 28))
	f.top = top + 40
	f.lead = UI.Text(body, "", UI.TYPE.label, false, C.text)
	f.lead:SetPoint("TOPLEFT", K.PAD, -f.top)
	f.lead:SetWidth(inner)
	f.lead:SetJustifyH("LEFT")
	f.lead:SetWordWrap(true)

	-- (inside the look's frame and its work round the edge, its top where the lines' room ends: UI.PlaceFoot)
	f.band = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(f.band, f, 0, K.BAND)
	local fill = f.band:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints()
	UI.Paint(fill, C.bg, 0.55)
	local seam = f.band:CreateTexture(nil, "BORDER")
	seam:SetPoint("TOPLEFT")
	seam:SetPoint("TOPRIGHT")
	seam:SetHeight(1)
	UI.Paint(seam, C.border, UI.RULE.line)
	f.later = UI.Button(f.band, "Later", 86, function()
		if InCombatLockdown() then return end
		f:Hide()
	end)
	f.later:SetPoint("LEFT", K.PAD, 0)
	f.when = UI.Text(f.band, "Takes a few seconds.", UI.TYPE.note, false, C.dim)
	f.when:SetPoint("LEFT", f.later, "RIGHT", 12, 0)
	local go = CreateFrame("Button", nil, f.band, "SecureActionButtonTemplate")
	go:SetSize(120, 24)
	go:SetPoint("RIGHT", -K.PAD, 0)
	go:RegisterForClicks("AnyUp", "AnyDown")
	go:SetAttribute("type", "macro")
	go:SetAttribute("macrotext", SLASH_RELOAD1)
	UI.ButtonFace(go, "Reload", C.fill)
	go:SetScript("OnEnter", function(self) UI.SetBorder(self, C.hot) end)
	go:SetScript("OnLeave", function(self) UI.SetBorder(self, C.border) end)
	f.go = go
	return f
end

-- The panel: one reason as it is, several as one plain line. Nobody reads a list to press one button.
local function ShowReload()
	local K = RELOAD
	local f = reload.frame or BuildReload()
	reload.frame = f
	local n = #reload.reasons
	f.lead:SetText(n == 1 and reload.reasons[1] or K.MANY)
	UI.BodyFit(f, K.W, f.top + f.lead:GetStringHeight() + K.GAP + K.BAND)
	f:Show()
end

-- What the panel says, a reason a line (for whoever asks what it holds).
function Shy.ReloadSaid()
	local f = reload.frame
	if not (f and f:IsShown()) then return nil end
	return table.concat(reload.reasons, "\n")
end

function Shy.ReloadOwed() return #reload.reasons > 0 end

-- The panel put away, its reasons kept (setup came up: its Finish reloads).
function Shy.ReloadAway()
	local f = reload.frame
	if f and f:IsShown() and not InCombatLockdown() then f:Hide() end
end

function Shy.ReloadAsk()
	if #reload.reasons == 0 or reload.held then return end
	-- (Setup is up: its Finish reloads. Put away without it, it asks then.)
	local setup = Shy.Setup
	if setup and setup.Holding and setup.Holding() then return end
	if InCombatLockdown() then
		if not reload.waiting then Shy.core:Print("you need to reload to finish. The Reload button shows up after combat.") end
		reload.waiting = true
		return
	end
	ShowReload()
end

-- A reason taken back: what asked for it (`key`) was undone. With none left the panel goes.
function Shy.Unreload(key)
	if key == nil then return end
	local reasons = reload.reasons
	for i = #reasons, 1, -1 do
		if reload.keys[reasons[i]] == key then
			reload.keys[reasons[i]] = nil
			table.remove(reasons, i)
		end
	end
	local f = reload.frame
	if not (f and f:IsShown()) or InCombatLockdown() then return end
	if #reasons == 0 then f:Hide() else ShowReload() end
end

function Shy.Reload(words, patient, key)
	words = words or "A reload is needed to apply this."
	local known = false
	for _, reason in ipairs(reload.reasons) do
		if reason == words then known = true end
	end
	if key ~= nil then reload.keys[words] = key end
	if not known then
		reload.reasons[#reload.reasons + 1] = words
		Shy:Fire("SHY_RELOAD")
	end
	if reload.held then
		reload.asked = true
		return
	end
	local setup = Shy.Setup
	if patient and setup and setup.Pending and setup.Pending() then return end
	Shy.ReloadAsk()
end

function Shy.HoldReload(on)
	local asked = reload.asked and true or false
	reload.held, reload.asked = on and true or nil, nil
	return asked
end

local reloadWait = CreateFrame("Frame")
reloadWait:RegisterEvent("PLAYER_REGEN_ENABLED")
reloadWait:SetScript("OnEvent", function()
	if not reload.waiting then return end
	reload.waiting = nil
	Shy.ReloadAsk()
end)

-- Shy.Queue: the windows that come up by themselves once you're in (the send-off, Your addons, What's new), one
-- at a time. Each asks for its turn; the next comes when the one up is closed, never in a fight.
--   Shy.Queue.Ask(key, order, open, isOpen)   lower order first. open(): show it, true when it did (false: it has
--                                             nothing to show, and its turn is over). isOpen(): whether it is up
--   Shy.Queue.Hold(fn)                        nothing comes up while fn() says so (setup about to be offered, or open)
--   Shy.Queue.Up()                            the key of the one up, or nil
-- WAIT: seconds after logging in before the first. STEP: how often it looks, while one waits.
local queue = { list = {}, holds = {}, run = 0, WAIT = 4, STEP = 0.5 }
Shy.Queue = {}

local Serve
local function Arm(after)
	queue.run = queue.run + 1
	local mine = queue.run
	C_Timer.After(after or queue.STEP, function()
		if mine == queue.run then Serve() end
	end)
end

local function Held()
	if InCombatLockdown() then return true end
	for _, held in ipairs(queue.holds) do
		if held() then return true end
	end
	return false
end

-- (Rests while nothing waits: the one up is looked at again when the next asks.)
Serve = Shy.Clocked("ShyCore queue", function()
	if #queue.list == 0 then return end
	local up = queue.up
	if (up and up.isOpen()) or not queue.from or GetTime() < queue.from or Held() then return Arm() end
	queue.up = nil
	-- (One with nothing to show gives its turn to the next at once.)
	while #queue.list > 0 and not queue.up do
		local entry = table.remove(queue.list, 1)
		local ok, shown = pcall(entry.open)
		if not ok then geterrorhandler()(shown) end
		if ok and shown then queue.up = entry end
	end
	if #queue.list > 0 then Arm() end
end)

function Shy.Queue.Ask(key, order, open, isOpen)
	for i = #queue.list, 1, -1 do
		if queue.list[i].key == key then table.remove(queue.list, i) end
	end
	queue.list[#queue.list + 1] = { key = key, order = order, open = open, isOpen = isOpen }
	table.sort(queue.list, function(a, b) return a.order < b.order end)
	Arm(queue.from and math.max(queue.from - GetTime(), queue.STEP) or queue.STEP)
end

function Shy.Queue.Hold(fn) queue.holds[#queue.holds + 1] = fn end

function Shy.Queue.Up()
	local up = queue.up
	return up and up.isOpen() and up.key or nil
end

Shy:On("SHY_LOGIN", function()
	queue.from = GetTime() + queue.WAIT
	if #queue.list > 0 then Arm(queue.WAIT) end
end)

-- (A new session owes nothing, and nothing waits.)
Shy:On("SHY_ADDON_LOADED", function(a)
	if a == Shy.core then
		wipe(reload.reasons)
		reload.waiting = nil
		wipe(queue.list)
		queue.up, queue.from = nil, nil
	end
end)
