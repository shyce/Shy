-- Shy.Skin: restyle Blizzard's frames and restore them, and Shy.Slot, the frame around every icon.
--
-- A kit only changes regions (alpha, color, art, font) and adds textures. It never moves, resizes,
-- shows, hides or reparents a Blizzard frame, so it is safe on protected buttons and in combat.
-- It records each region's original state; kit:Restore() puts everything back.
--
--   local kit = Shy.Skin.NewKit()
--
--   kit:Hide(region)                    -- alpha 0
--   kit:HideRegions(frame)              -- every texture directly on a frame
--   kit:Fade(region, alpha)
--   kit:Tint(texture, color)            -- desaturate, then tint
--   kit:Tint(texture, color, true)      -- tint only
--   kit:Button(button, normal, pushed, hover)   -- tint a button's three textures (any may be nil)
--   kit:Regions(frame, color)           -- tint every texture directly on a frame
--   kit:Text(fontString, color)
--   kit:Font(fontString, file, size, flags)     -- size and flags default to the current ones
--   kit:FontObject(fontString, object)
--   kit:ButtonFont(button, object)      -- a game button's words, and the fonts its states give them back
--   kit:Justify(fontString, side)
--   kit:Unmask(texture, mask)           -- remove an icon's round mask
--   kit:Crop(texture, l, r, t, b)       -- tex coords (an icon's dark rim is its outer 8%)
--   kit:Place(region, w, h, point, ...) -- re-anchor a region (never a frame); each point is
--                                       -- { point, relativeTo, relativePoint, x, y }; w, h may be nil
--   kit:Bar(statusBar, opts)            -- hatch fill (keeps the bar's color) over a dark hatched track.
--                                       -- opts.track = false or a color. Returns the track's parts
--   kit:Track(statusBar, color)         -- the track alone (a cast bar, whose fill Blizzard keeps changing); color
--                                       -- "ground": a share of the piece's ground (Skin.GroundTrack)
--   kit:Art(texture, art, opts)         -- replace the art of a texture Blizzard shows and hides itself.
--                                       -- art: a file or a color. opts: fit = region (x, y insets),
--                                       -- slice, color, blend, coords = { l, r, t, b }, tile = true
--
--   Skin.Hatch(texture)                 -- the hatch on our own texture (see "Bars")
--   Skin.DrainClip(d)                   -- d.fill clipped from the right by an unseen bar's edge (d.measure)
--   Skin.BarDrain(bar, tall)            -- a hatch clipped to a status bar's own fill; :AttachPip(pip, y)
--   Skin.Housing(frame, out)            -- the plate art a kit drew on a frame (Immersion fades it alone), and
--                                          what an owner reported with Skin.House; added to `out` when given
--   Skin.House(frame, regions)          -- plate art an owner drew on a frame outside a kit (ShySkin's spine):
--                                          housing too. regions: a list, or a function returning one when asked
--
--   kit:Tile(owner, opts)               -- a Shy.Slot on a Blizzard frame; opts are Slot.New's. Returns the slot
--   kit:Frame(owner, opts)              -- the square steel frame alone, for a bar. opts: x, y, to, color
--   kit:Lit(texture, button, color)     -- a pushed / checked texture of Blizzard's as the slot's glow
--   kit:Piece(texture, piece, to, opts) -- a texture Blizzard colors itself as a slot piece ("mark")
--   kit:Swipe(cooldown, opts)           -- cooldown swipe over the slot (opts as Slot.Swipe's)
--   kit:Plate(owner, opts)              -- flat panel with a thin border, for buttons, tabs, edit boxes.
--                                       -- opts: key (more than one per frame), x, y or
--                                       -- inset = { left, top, right, bottom }, to = region to cover
--                                       -- instead of the owner, fill, border, hover = true,
--                                       -- title = strip height, label, labelSize,
--                                       -- band = height of a band of the accent's light along the
--                                       -- top, inside the border (a calendar page's head),
--                                       -- icon = a Skin.GLYPH (iconSize), over = true (border above
--                                       -- the frame's art).
--                                       -- panel = true: a UI.Panel look instead (windows);
--                                       -- brackets = false for none.
--                                       -- sunk = true: what it frames sinks under the look's shadow at
--                                       -- its edges, inside its line (UI.LookSunk: a map in its panel)
--                                       -- cap = true as well: a console piece; `title` is then the
--                                       -- header's full height; cap = "both" adds a bar along the foot.
--                                       -- hud = true (a piece) or window = true: the fill follows the
--                                       -- Background (C.hud); strip and edge stay solid (C.hudStrip, C.hudMetal)
--                                       -- read = true: no clearer than UI.GROUND.read (UI.Panel's `read`)
--                                       -- A panel plate with hud or cap wears the theme's look (UI\Looks.lua, "The
--                                       -- looks") and is dressed again when the look changes.
--   kit:Head(owner, opts)               -- a Plate with the header of one of UI.HEAD's sizes, Blizzard's
--                                       -- title font string dressed and stood in its strip (see Kit:Head)
--   kit:HeadRail(set, pack)             -- UI.HeadRail.Pack on a :Head set (× and leading controls)
--   kit:Line(owner, under)              -- the accent line along the foot of a region
--   kit:Mark(owner, line, color)        -- a lit stretch of a plate's line (UI.LineMark) for a frame of the
--                                       -- game's (an open tab); .mark, spanned and shown by the caller
--
--   kit:Has(region)
--   kit:Restore()
--   kit:Repaint(paint, ...)             -- paint(...) over what it wears (the theme changed): only what it leaves
--                                       -- alone goes back (Kit:Begin)
--
-- Colors are { r, g, b } or { r, g, b, a }. A tint never changes alpha: Blizzard fades many textures itself.
-- Skin.colors changes in place with the theme, but painted regions keep their color: repaint on "SHY_THEME".
-- A texture whose color is secret can't be read back, so the kit leaves it alone.
-- Never draw on a frame that lays itself out (action bars, the bag bar, the micro menu): Blizzard
-- measures every region on those to size them. Draw on their buttons instead.
--
-- Shy.Slot: the square frame every icon stands in.
--
--   local slot = Shy.Slot.New(owner, opts)   -- see Slot.New
--   slot:Set(opts)
--   slot:Mark(r, g, b) / slot:Mark()    -- a meaning color (a debuff's kind, a state), or none
--   slot:Quality(quality) / slot:Quality()  -- the quality of the item in it (Enum.ItemQuality): a line of its color
--                                       -- round the rim and a light round the slot, a grey item's frame dull
--   slot:Dim(bool)                      -- not what is looked for: frame and quality faint
--   slot:Drop(shown, lit)               -- a choice behind it: a tab on its foot with a dropdown's vee, in the mark's
--                                       -- color (else your accent); lit while the list it opens is open
--   Shy.Slot.Pin(host, anchor, corner)  -- a pin on a slot's corner (a quest's item, junk, an upgrade): pin:Set(kind)
--   slot:Empty(empty)                   -- dim frame
--   slot:SetShown(shown), :Show(), :Hide()  -- every piece, kept as set for when it shows
--   slot:Bare(bare)                     -- no frame, well only
--   slot:Steel(color)                   -- frame color override
--   slot:Fresh(fresh)                   -- the "new item" line of light
--   slot:Light(texture, color)          -- a pushed texture as the frame's glow
--   slot:Count(fontString)              -- style and place a stack count, its text sized for the slot (Slot.COUNT)
--   Slot.CountSize(units), Slot.CountSeat()  -- a count of the game's on a slot, set through a kit: its text size for a
--                                       -- slot that wide, and where it stands (in from the right, up)
--   Numbers on an icon (a count, a time left) stand inside its inner face at every size, never on its frame:
--   Slot.Face(units, slim)              -- how far in a slot `units` across has its inner face (Slot.FACE of it;
--                                       -- a slim slot's Slot.SLIM times less)
--   Slot.NumberSize(room, widest, most, per, file, flags)   -- the largest whole size, `most` at most, at which
--                                       -- `widest` (Slot.WIDEST: "99", "90m") fits `room` units with a pixel clear
--                                       -- each side for its outline (`per`: pixels a unit, the screen's when nil)
--   Slot.SeatNumber(fs, to, point, inset, size, file, up)   -- its figures `inset` inside `to` at `point` (TOP,
--                                       -- BOTTOM, TOPRIGHT, RIGHT...; `up` the inset up or down, if not the same), by
--                                       -- their ink rather than the string's box
--   Slot.NumberSeat(point, inset, size, file, up) -> side, x, y   -- the same as an anchor, for a kit's Place
--   Slot.NumberWidth(widest, size, file, flags)   -- how wide `widest` stands at `size`
--   Slot.RoundRise(r, width)            -- how far up from a circle's foot a line `width` across first fits inside it
--   slot:Count seats its count so, a pixel clear of the frame, and sizes it for the digits it says: two always fit
--                                       -- at the slot's size, more take a smaller one
--   slot.well, .frame, .lip, .new, .hover   -- pieces: fade them, never color them (.lip and .new are made as a
--                                       -- state first shows them, or hidden as they are first asked for)
--
--   Slot.Style() / Slot.SetStyle(key)   -- the finish: "auto" (the look's own) or a key of Slot.STYLES (for a
--                                       -- dropdown); Slot.StyleFor(look, pick) the finish a look wears
--   opts.style, opts.look               -- a sample slot in a finish, or a look, of its own (a picker's card)
--   Slot.Follow(texture, piece, to, x, y)    -- any texture as a slot piece ("glow", "frame", "well", "mark", or
--                                       -- "mask" for a mask texture); Slot.Unfollow(texture)
--   Slot.Swipe(cooldown, { color, square }) / Slot.Unswipe(cooldown)
--   Slot.Ring(cooldown, { color })      -- the cooldown swipes the frame's band: a bezel running out
--   Slot.WellArt() / Slot.SetWellArt(percent)   -- how opaque the wells are (the Icon wells setting), 0 to 1
--   Slot.MarkApart()                    -- does a mark color go on a piece of its own (an inked slot's tone), the
--                                       -- frame keeping its color
--
-- Every drawn piece is one file holding each smaller size of itself, each drawn for its size with its lines at least
-- a texel, laid so the game blends the two nearest the size shown: a slot of any size wears it over its whole region.
-- "SHY_SLOT_STYLE" fires after a finish change.
--
-- Bars: every bar that shows an amount uses Skin.HATCH. It tiles horizontally at one texel per unit
-- (about 6.1 units a weave) and stretches vertically, so the weave is the same on every bar; a status bar
-- crops its fill rather than squeezing it, so fill and track stay aligned. No gloss goes on it. A bar on
-- the head's 34 unit plaque uses Skin.HATCH_TALL, the same weave drawn for that height (Skin.Hatch(t, true)).
-- Skin.BAR is the plain fill, for strips too thin for the weave.

local Shy = Shy
local B, UI = Shy.Brand, Shy.UI
local Skin = {}
Shy.Skin = Skin

Skin.FRAME = Shy.MEDIA .. "Frame"       -- beveled frame, grey: tint it
Skin.GLOW = Shy.MEDIA .. "FrameGlow"    -- the same frame as an inward glow
Skin.WELL = Shy.MEDIA .. "Well"         -- recessed background, grey: tint it
Skin.HATCH = Shy.MEDIA .. "Hatch"       -- bar fill: a crosshatch over a lit wave (Media\SOURCE.txt), seamless where it repeats;
                                        -- the look's file (Skin.HatchFor), kept current here
Skin.HATCH_TALL = Shy.MEDIA .. "HatchTall"   -- the same for the tall plaque: its weave at its own size
Skin.BAR = Shy.MEDIA .. "Bar"           -- plain fill, lit along the top
-- The family's single glyphs, one registry for every addon: white, tinted in game, each drawn for the units it is
-- shown at (in brackets). A glyph a new piece needs is drawn with these and named here, never kept in an addon's
-- own media.
Skin.GLYPH = {
	caret    = Shy.MEDIA .. "GlyphCaret",     -- opens a menu (10); turned, a submenu or a page
	gear     = Shy.MEDIA .. "GlyphGear",      -- settings (12)
	minus    = Shy.MEDIA .. "GlyphMinus",     -- collapse
	plus     = Shy.MEDIA .. "GlyphPlus",      -- expand
	tick     = Shy.MEDIA .. "GlyphCheck",     -- a menu row's check
	funnel   = Shy.MEDIA .. "GlyphFunnel",    -- what is shown: filters (12)
	pin      = Shy.MEDIA .. "GlyphPin",       -- a pin of your own on a map (14)
	pinned   = Shy.MEDIA .. "GlyphPinned",    -- a pin pressed in: the window is kept up (12)
	unpinned = Shy.MEDIA .. "GlyphUnpinned",  -- a pin lifted and tipped: click to keep the window up (12)
	maximize = Shy.MEDIA .. "GlyphMaximize",  -- fill the screen (8)
	restore  = Shy.MEDIA .. "GlyphRestore",   -- back into its window (9)
	chevron  = Shy.MEDIA .. "GlyphChevron",   -- points onward (7)
	pageBack = Shy.MEDIA .. "GlyphPageBack",  -- a step back: a header's pager (12)
	pageSkip = Shy.MEDIA .. "GlyphPageSkip",  -- past this step: a header's pager (12)
	sword    = Shy.MEDIA .. "GlyphSword",     -- a fight: the damage meter's current segment (12)
	sum      = Shy.MEDIA .. "GlyphSum",       -- everything added up: the meter's overall segment (12)
	clock    = Shy.MEDIA .. "GlyphClock",     -- a time gone by: a fight picked from the meter's list (12)
	lock     = Shy.MEDIA .. "GlyphLock",      -- shut until something is met: a talent row's gate (10)
	invite   = Shy.MEDIA .. "GlyphInvite",    -- ask someone in: to your group, to be your friend (13)
	block    = Shy.MEDIA .. "GlyphBlock",     -- someone shut out: the ignore list (11)
	dot      = Shy.MEDIA .. "GlyphDot",       -- a status: online, away, busy (8)
	star     = Shy.MEDIA .. "GlyphStar",      -- a favorite (12)
	voice    = Shy.MEDIA .. "GlyphVoice",     -- a voice speaking: the quest window's voice key (12)
	lens     = Shy.MEDIA .. "GlyphLens",      -- looking for something: the minimap's tracking with nothing found (12)
	calendar = Shy.MEDIA .. "GlyphCalendar",  -- the days ahead: the minimap's calendar (12)
	sun      = Shy.MEDIA .. "GlyphSun",       -- day: the minimap's dial (12)
	moon     = Shy.MEDIA .. "GlyphMoon",      -- night: the minimap's dial (12)
	locked   = Shy.MEDIA .. "GlyphLocked",    -- the screen locked: nothing is dragged out of layout mode (12)
	unlocked = Shy.MEDIA .. "GlyphUnlocked",  -- the screen open: pieces move by their headers and handles (12)
	mail     = Shy.MEDIA .. "GlyphMail",      -- mail waits for you: the minimap's letter (16)
}

-- Nine-slice margins, in texels.
local FRAME_SLICE, GLOW_SLICE = 5, 12
Skin.FRAME_SLICE, Skin.GLOW_SLICE = FRAME_SLICE, GLOW_SLICE

-- Tints multiply grey art, so these are lighter than the flat palette in UI.colors.
--   metal   borders and frames                  lit     the same, pressed or highlighted
--   inset   plates behind buttons, bar backgrounds
--   glyph   line-art icons                      hover   mouseover
--   on      checked, open, selected             panel   flat window backgrounds
--   well    behind an icon, and an empty slot (tints Skin.WELL)
--   idle    frame of an empty slot
--   strip   a window's title strip              edge    thin flat borders
--   text    titles that were gold
Skin.colors = Shy.Theme.skin
local C = Skin.colors

local NINE_SLICE = {
	"TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
	"TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

-- False when the call errors or any result is secret. `one`: only the first is asked for, and only it is looked at.
local function Read(region, method, one)
	local ok, a, b, c, d = pcall(region[method], region)
	if not ok or issecretvalue(a) or a == nil then return false end
	if not one and (issecretvalue(b) or issecretvalue(c) or issecretvalue(d)) then return false end
	return true, a, b, c, d
end

local function Fit(region, owner, x, y)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", owner, "TOPLEFT", x, -y)
	region:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -x, y)
end

local function Paint(texture, c)
	texture:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

local function AtlasOf(texture)
	local atlas = texture:GetAtlas()
	if atlas ~= "" then return atlas end
end

-- Tiles horizontally, stretches vertically. A file only tiles when loaded with "REPEAT" wrap.
local function Tile(texture, file)
	UI.Mipped(texture, file, "REPEAT", "CLAMP")
	texture:SetHorizTile(true)
end

-- The bars' fill: a design picked on /shy (core.db.bar: Skin.Bar / Skin.SetBar), or with none picked ("auto")
-- the look's own, in its material as its slots' wells are: Forged the hatch (the weave is the forge's), Glass liquid
-- in a glass tube, Frosted a soft frosted fill, Eclipse a dark slab lit from behind, Stitched tooled leather (the
-- hide's grain pressed into a padded fill), Riveted machined steel; a look of its own file names its own
-- (UI.LookKind's `bar`): Heritage the game's own kind of rounded bar, Salvage chipped paint, Charred char still
-- burning, Comic inked by hand. Every fill is our own and tiles across. Skin.HATCH and Skin.HATCH_TALL name the
-- files in use; every texture or bar given the fill through Skin.Hatch, Skin.HatchBar or kit:Bar is given the new
-- one when the pick or the look changes.
Skin.BARS = {
	{ key = "hatch", name = "Hatch", file = Shy.MEDIA .. "Hatch", tall = Shy.MEDIA .. "HatchTall" },
	{ key = "smooth", name = "Smooth", file = Shy.MEDIA .. "Bar" },
	{ key = "frosted", name = "Frosted", file = Shy.MEDIA .. "BarFrost" },
	{ key = "slab", name = "Slab", file = Shy.MEDIA .. "BarSlab" },
	{ key = "gloss", name = "Glossy", file = Shy.MEDIA .. "BarGloss" },
	{ key = "flat", name = "Flat", file = Shy.MEDIA .. "BarFlat" },
	{ key = "stripe", name = "Striped", file = Shy.MEDIA .. "BarStripe" },
	{ key = "brushed", name = "Brushed", file = Shy.MEDIA .. "BarBrushed" },
	{ key = "grain", name = "Leather", file = Shy.MEDIA .. "BarGrain" },
	{ key = "grit", name = "Worn", file = Shy.MEDIA .. "BarGrit" },
	{ key = "comic", name = "Cel", file = Shy.MEDIA .. "BarComic" },        -- one flat tone, lighter along its top third
	{ key = "inked", name = "Inked", file = Shy.MEDIA .. "BarInked" },      -- brushed by hand: ink along top and foot, a dry brush
	{ key = "glass", name = "Glass", file = Shy.MEDIA .. "BarGlass" },      -- liquid in a glass tube
	{ key = "backlit", name = "Backlit", file = Shy.MEDIA .. "BarBacklit" },   -- a dark core, light breaking round its edges
	{ key = "machined", name = "Machined", file = Shy.MEDIA .. "BarMachined" },   -- brushed steel, beveled, a groove along it
	{ key = "classic", name = "Classic", file = Shy.MEDIA .. "BarClassic" },   -- rounded: lit high, falling to its foot
	{ key = "chipped", name = "Chipped", file = Shy.MEDIA .. "BarChipped" },   -- paint chipped to the steel, rust run from it
	{ key = "ember", name = "Ember", file = Shy.MEDIA .. "BarEmber" },      -- char, fire in its cracks
	{ key = "scaled", name = "Scaled", file = Shy.MEDIA .. "BarScaled" },   -- reptile hide pressed into a padded fill
	{ key = "polished", name = "Polished", file = Shy.MEDIA .. "BarPolished" },   -- polished leather, a band of polish high on it
	{ key = "phosphor", name = "Phosphor", file = Shy.MEDIA .. "BarPhosphor" },   -- lit phosphor, scanlines across it
	{ key = "gem", name = "Gem", file = Shy.MEDIA .. "BarGem" },            -- a rod of cut gem, step facets along it
	{ key = "bark", name = "Bark", file = Shy.MEDIA .. "BarBark" },         -- a length of branch, its bark grooved along it
	{ key = "galaxy", name = "Galaxy", file = Shy.MEDIA .. "BarGalaxy" },   -- black glass, a highlight along its top, stars in it
	{ key = "cane", name = "Candy", file = Shy.MEDIA .. "BarCane" },        -- a stick of candy, stripes wound round it
}
local BAR_BY_KEY = {}
for _, bar in ipairs(Skin.BARS) do BAR_BY_KEY[bar.key] = bar end
-- Every look says its own (its `bar`, `ground`, `slot`: a key, or a function giving one by its options). Asked by
-- every bar and slot as it is painted: each answer kept by look until a look option changes (Theme.LookStamp, moved
-- on before anyone is told, so no painter reads one gone stale). false: the look names none that is known.
local picked, pickedAt = {}, -1
local function LookPick(look, field, known)
	local stamp = Shy.Theme.LookStamp()
	if stamp ~= pickedAt then
		wipe(picked)
		pickedAt = stamp
	end
	local by = picked[field]
	if not by then
		by = {}
		picked[field] = by
	end
	local pick = by[look]
	if pick == nil then
		pick = Shy.UI.LookSays(field, look)
		if type(pick) == "function" then pick = pick() end
		pick = known[pick] and pick or false
		by[look] = pick
	end
	return pick or nil
end
local BAR_BY_LOOK = setmetatable({}, { __index = function(_, look) return LookPick(look, "bar", BAR_BY_KEY) end })
local hatched = setmetatable({}, { __mode = "k" })   -- texture -> tall?; status bar -> "bar"

-- The pick: a design's key, or "auto" (the look's own).
function Skin.Bar()
	local db = Shy.core.db
	local key = db and db.bar
	return BAR_BY_KEY[key] and key or "auto"
end

-- The design in use for a look (nil: the look worn): the pick, or the look's own.
function Skin.BarFor(look)
	local key = Skin.Bar()
	if key == "auto" then key = BAR_BY_LOOK[look or Shy.Theme.Look()] or "hatch" end
	return BAR_BY_KEY[key]
end

function Skin.HatchFor(look, tall)
	local bar = Skin.BarFor(look)
	return tall and (bar.tall or bar.file) or bar.file
end

-- The file a pick would give a look (a page showing a pick before it is made; nil: the look worn): "auto" is the
-- look's own.
function Skin.BarFile(pick, look)
	local key = pick
	if key == nil or key == "auto" or not BAR_BY_KEY[key] then key = BAR_BY_LOOK[look or Shy.Theme.Look()] or "hatch" end
	return BAR_BY_KEY[key].file
end

-- Every fill given the design in use for the look, when it differs from the one they wear.
local function Refile()
	local look = Shy.Theme.Look()
	local file = Skin.HatchFor(look)
	if file == Skin.HATCH then return end
	Skin.HATCH, Skin.HATCH_TALL = file, Skin.HatchFor(look, true)
	for region, tall in pairs(hatched) do
		if tall == "bar" then
			region:SetStatusBarTexture(Skin.HATCH)
			local fill = region:GetStatusBarTexture()
			if fill then
				hatched[fill] = false
				Tile(fill, Skin.HATCH)
			end
		else
			Tile(region, tall and Skin.HATCH_TALL or Skin.HATCH)
		end
	end
end

function Skin.SetBar(key)
	if key ~= "auto" and not BAR_BY_KEY[key] then return end
	Shy.core.db.bar = key ~= "auto" and key or nil
	if Shy.Theme.Later("SHY_BAR", Skin.Bar()) then return end   -- (refiled by SHY_THEME at the batch's end)
	Refile()
	Shy:Fire("SHY_BAR", Skin.Bar())
end

function Skin.Hatch(texture, tall)
	hatched[texture] = tall and true or false
	Tile(texture, tall and Skin.HATCH_TALL or Skin.HATCH)
end

-- A status bar (or a texture) that wears other art now: the hatch is no longer laid on it at a change of look.
function Skin.Unhatch(region)
	if hatched[region] == "bar" then
		local fill = region:GetStatusBarTexture()
		if fill then hatched[fill] = nil end
	end
	hatched[region] = nil
end

-- A status bar's fill: the hatch, tiled.
function Skin.HatchBar(statusBar)
	statusBar:SetStatusBarTexture(Skin.HATCH)
	hatched[statusBar] = "bar"
	Skin.Hatch(statusBar:GetStatusBarTexture())
end

Shy:On("SHY_THEME", Refile)
-- The saved pick is only known once the core's settings have loaded.
Shy:On("SHY_ADDON_LOADED", function(addon)
	if addon == Shy.core then Refile() end
end)

-- Your own health's color, on both your health bars (your frame's and the cockpit's under your character), picked
-- as the accent is: your class's (the default), your accent, the game's green, any class's, one of the theme's
-- own (Theme.CURATED), or one of your own made on hue, saturation and lightness sliders (a pick fills them;
-- moving one makes it Custom). "SHY_HEALTH" fires on a change; a drag is applied a few times a second.
--   Skin.HealthPicks() / Skin.HealthColor() / Skin.SetHealthColor(pick)   the dropdown's
--   Skin.HealthHSL() / Skin.SetHealthHSL(h, s, l)                         the sliders' (sets Custom)
--   Skin.HealthRGB(pick)                                                  the color
local GAME_GREEN = { 0.2, 0.85, 0.2 }

function Skin.HealthPicks()
	local list = { { value = "class", text = "Class color (" .. (UnitClass("player") or "yours") .. ")" },
		{ value = "accent", text = "Your accent" }, { value = "game", text = "The game's green" } }
	for _, item in ipairs(Shy.Theme.Picks()) do
		if item.value ~= "class" then list[#list + 1] = item end
	end
	return list
end

local function Known(key)
	return key == "class" or key == "accent" or key == "game" or key == "custom" or Shy.Theme.PresetColor(key) ~= nil
end

function Skin.HealthColor()
	local db = Shy.core.db
	local key = db and db.health
	return Known(key) and key or "class"
end

function Skin.HealthRGB(key)
	key = key or Skin.HealthColor()
	if key == "accent" then return Shy.Theme.Accent() end
	if key == "game" then return GAME_GREEN[1], GAME_GREEN[2], GAME_GREEN[3] end
	if key == "custom" then
		local own = Shy.core.db.healthHSL or {}
		return Shy.Theme.HueColor(own[1] or 120, own[2], own[3])
	end
	if key == "class" then
		local r, g, b = Shy.Theme.ClassRGB(UnitClassBase("player"))
		if r then return r, g, b end
		return GAME_GREEN[1], GAME_GREEN[2], GAME_GREEN[3]
	end
	return Shy.Theme.PresetColor(key)
end

-- The hue, saturation and lightness of the color in use, held to the sliders' ranges.
function Skin.HealthHSL()
	local h, s, l = Shy.Theme.ToHSL(Skin.HealthRGB())
	local own = Skin.HealthColor() == "custom" and Shy.core.db.healthHSL
	if own then h, s, l = own[1], own[2], own[3] end
	local SR, LR = Shy.Theme.SAT_RANGE, Shy.Theme.LIGHT_RANGE
	return math.floor(h + 0.5) % 360, math.max(SR[1], math.min(SR[2], s)), math.max(LR[1], math.min(LR[2], l))
end

local function Told()
	if not Shy.Theme.Later("SHY_HEALTH", Skin.HealthColor()) then Shy:Fire("SHY_HEALTH", Skin.HealthColor()) end
end

function Skin.SetHealthColor(key)
	if not Known(key) then return end
	local db = Shy.core.db
	if key == "custom" then db.healthHSL = { Skin.HealthHSL() } end
	db.health = key ~= "class" and key or nil
	Told()
end

local healthSoon
function Skin.SetHealthHSL(h, s, l)
	local db = Shy.core.db
	db.health, db.healthHSL = "custom", { h, s, l }
	if healthSoon then return end
	healthSoon = true
	C_Timer.After(0.08, function()
		healthSoon = nil
		Told()
	end)
end

-- A clipped hatch fill: an invisible status bar's edge narrows a window from the right (Top.Make.Drain).
function Skin.DrainClip(d)
	d.measure = CreateFrame("StatusBar", nil, d)
	d.measure:EnableMouse(false)
	d.measure:SetAllPoints()
	d.measure:SetStatusBarTexture(Skin.BAR)
	d.measureFill = d.measure:GetStatusBarTexture()
	d.measureFill:SetAlpha(0)
	d.window = CreateFrame("Frame", nil, d)
	d.window:SetClipsChildren(true)
	d.window:EnableMouse(false)
	d.window:SetPoint("TOPLEFT")
	d.window:SetPoint("BOTTOMRIGHT", d.measureFill, "BOTTOMRIGHT")
	d.fill = d.window:CreateTexture(nil, "ARTWORK")
	d.fill:SetPoint("TOPLEFT", d, "TOPLEFT")
	d.fill:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT")
end

-- A hatch clipped to a status bar's own fill. The game moves that texture (a secret timer included);
-- the weave and the pip share it, so nothing here reads or copies the value.
--   d = Skin.BarDrain(bar, tall); d:AttachPip(pip [, y])
function Skin.BarDrain(bar, tall)
	local d = CreateFrame("Frame", nil, bar)
	d:SetAllPoints(bar)
	d:EnableMouse(false)
	d.window = CreateFrame("Frame", nil, d)
	d.window:SetClipsChildren(true)
	d.window:EnableMouse(false)
	d.fill = d.window:CreateTexture(nil, "ARTWORK")
	d.fill:SetPoint("TOPLEFT", d, "TOPLEFT")
	d.fill:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT")
	Skin.Hatch(d.fill, tall)
	function d:Bind()
		local edge = bar:GetStatusBarTexture()
		if not edge then return end
		self.edge = edge
		self.window:ClearAllPoints()
		self.window:SetPoint("TOPLEFT", self, "TOPLEFT")
		self.window:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT")
		if self.pip then
			self.pip:ClearAllPoints()
			self.pip:SetPoint("CENTER", edge, "RIGHT", 0, self.pipY or -1)
		end
	end
	function d:AttachPip(pip, yOff)
		if not pip then return self end
		self.pip, self.pipY = pip, yOff or -1
		self:Bind()
		return self
	end
	d:Bind()
	hooksecurefunc(bar, "SetStatusBarTexture", Shy.Clocked("skin: a bar's fill set by the game", function() d:Bind() end))
	return d
end

-- The weave on a round face: the bars' crosshatch as a disc, strongest in the middle and fading evenly to
-- the rim, on the face's own middle. One face's weave is the one look every circle wears, in the color of
-- what it holds: Skin.Weave makes it (the one disc, drawn for a face 40 across, holding each smaller size of itself),
-- Skin.WeaveTint colors it as its face.
function Skin.Weave(parent, diameter, layer, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
	UI.Mipped(t, Shy.MEDIA .. "HatchDisc")
	t:SetSize(diameter, diameter)
	t:SetPoint("CENTER")
	return t
end

function Skin.WeaveTint(t, color)
	UI.Tint(t, color, 0.9)
end

local Kit = {}
Kit.__index = Kit

function Skin.NewKit()
	return setmetatable({ seen = {}, own = {} }, Kit)
end

-- An entry keeps, for each thing the kit changed on a region (`prop`), the game's own to put back. While a kit paints
-- over itself (Kit:Begin), each change also marks its thing with that paint's number.
local function Mark(kit, e, prop)
	local sweep = kit.sweep
	if not sweep then return end
	local marks = e.marks
	if not marks then
		marks = {}
		e.marks = marks
	end
	marks[prop] = sweep
	e.at = sweep
end

-- Skin.Watch(region, fn): fn(kit, region, prop) runs before any kit changes `prop` on the region. nil: no longer.
local watched = setmetatable({}, { __mode = "k" })
function Skin.Watch(region, fn) watched[region] = fn end

local function Entry(kit, region, prop)
	local e = kit.seen[region]
	if not e then
		e = {}
		kit.seen[region] = e
	end
	if prop then
		Mark(kit, e, prop)
		local told = watched[region]
		if told then told(kit, region, prop) end
	end
	return e
end

-- Whether the kit changed `region`; while it paints over itself, whether this paint has yet. prop: that one thing
-- of it ("alpha", "art", "color", "points"...).
function Kit:Has(region, prop)
	local e = self.seen[region]
	if not e then return false end
	if prop then
		if not e[prop] then return false end   -- (false: one it could not read, and left)
		return not self.sweep or (e.marks ~= nil and e.marks[prop] == self.sweep)
	end
	return not self.sweep or e.at == self.sweep
end

-- Changing Blizzard's regions

function Kit:Tint(texture, color, keepColors)
	if not texture then return end
	local e = Entry(self, texture, "color")
	if e.color == false then return end   -- secret color: left alone
	local ok, r, g, b, a = Read(texture, "GetVertexColor")
	if not ok then
		if e.color == nil then e.color = false end
		return
	end
	if e.color == nil then
		if not keepColors then
			local okGray, wasGray = Read(texture, "IsDesaturated", true)
			if not okGray then
				e.color = false
				return
			end
			e.gray = wasGray
		end
		e.color = { r, g, b }
	end
	if e.gray ~= nil then texture:SetDesaturated(true) end
	-- (A color it holds already is not set again: a bar's every button is tinted at each paint.)
	local SAME, abs = 0.002, math.abs
	if abs(r - color[1]) < SAME and abs(g - color[2]) < SAME and abs(b - color[3]) < SAME then return end
	texture:SetVertexColor(color[1], color[2], color[3], a)
end

function Kit:Button(button, normal, pushed, hover, keepColors)
	if normal then self:Tint(button:GetNormalTexture(), normal, keepColors) end
	if pushed then self:Tint(button:GetPushedTexture(), pushed, keepColors) end
	if hover then self:Tint(button:GetHighlightTexture(), hover, keepColors) end
end

-- Every texture of the game's on the frame; ours (a kit's, a look's) keep their own colors.
function Kit:Regions(frame, color, keepColors)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("Texture") and not Skin.IsOwn(region) then self:Tint(region, color, keepColors) end
	end
end

function Kit:NineSlice(nine, color)
	for _, piece in ipairs(NINE_SLICE) do self:Tint(nine[piece], color) end
end

function Kit:Text(fontString, color)
	if not fontString then return end
	local e = Entry(self, fontString, "text")
	if e.text == false then return end
	local ok, r, g, b, a = Read(fontString, "GetTextColor")
	if not ok then
		if e.text == nil then e.text = false end
		return
	end
	if e.text == nil then e.text = { r, g, b } end
	fontString:SetTextColor(color[1], color[2], color[3], a)
end

function Kit:Justify(fontString, side)
	if not fontString then return end
	local e = Entry(self, fontString, "justify")
	if not e.justify then e.justify = fontString:GetJustifyH() end
	fontString:SetJustifyH(side)
end

-- A region of the game's faded by more than one kit (the bars' band: ShyDock's frame and ShySkin's bars both put it
-- away) keeps the alpha it had before the first, and has it back only once the last lets go: a kit that came second
-- would otherwise remember it faded, and leave it so.
local fading = setmetatable({}, { __mode = "k" })   -- region -> { alpha = before the first, kits = { [kit] = true } }

function Kit:Fade(region, alpha)
	if not region then return end
	local e = Entry(self, region, "alpha")
	if e.alpha == false then return end
	if e.alpha == nil then
		local shared = fading[region]
		if not shared then
			local ok, was = Read(region, "GetAlpha", true)
			if not ok then
				e.alpha = false
				return
			end
			shared = { alpha = was, kits = {} }
			fading[region] = shared
			if was == alpha then
				shared.kits[self] = true
				e.alpha = was
				return
			end
		end
		shared.kits[self] = true
		e.alpha = shared.alpha
	end
	region:SetAlpha(alpha)
end

function Kit:Hide(region)
	self:Fade(region, 0)
end

-- The alpha the game had on a region before the kit faded it. nil: the kit doesn't hold it, or couldn't read it.
function Kit:AlphaWas(region)
	local e = self.seen[region]
	return e and e.alpha or nil
end

-- Every texture of Blizzard's directly on the frame; a kit's own art (Own) is left alone, so a repaint
-- doesn't fade the plate it drew the time before.
function Kit:HideRegions(frame)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("Texture") and not Skin.IsOwn(region) then self:Fade(region, 0) end
	end
end

local function KeepFont(kit, fontString)
	local e = Entry(kit, fontString, "font")
	if not e.font then
		local file, size, flags = fontString:GetFont()
		e.font = { object = fontString:GetFontObject(), file = file, size = size, flags = flags }
	end
	return e.font
end

-- Font strings only. A font-carrying frame (edit box, message frame) returns itself from
-- GetFontObject; restoring that makes it its own parent and the client crashes with a stack overflow.
local function HasOwnFont(fontString)
	return fontString:IsObjectType("Frame") == true
end

function Kit:Font(fontString, file, size, flags)
	if not fontString or HasOwnFont(fontString) then return end
	local was = KeepFont(self, fontString)
	fontString:SetFont(file, size or was.size, flags or was.flags)
end

function Kit:FontObject(fontString, object)
	if not fontString or HasOwnFont(fontString) then return end
	KeepFont(self, fontString)
	fontString:SetFontObject(object)
	UI.Follow(fontString)   -- a title font keeps up with the theme's (Theme.Follow)
end

-- A game button's words in a font object for good: its text's font and the font its states put back (a button
-- with a NormalFont gives its text that font again as it is let go of, over whatever was set on the text).
function Kit:ButtonFont(button, object)
	local text = button and button:GetFontString()
	if not text then return end
	local e = Entry(self, button, "states")
	if not e.states then e.states = { button:GetNormalFontObject(), button:GetHighlightFontObject(), button:GetDisabledFontObject() } end
	if e.states[1] then button:SetNormalFontObject(object) end
	if e.states[2] then button:SetHighlightFontObject(object) end
	if e.states[3] then button:SetDisabledFontObject(object) end
	self:FontObject(text, object)
end

-- Shy's own words on a game region: the theme's font at `size` (its own size when nil) and `flags`, kept up.
function Kit:Title(fontString, size, flags)
	if not fontString or HasOwnFont(fontString) then return end
	local was = KeepFont(self, fontString)
	size = math.floor((size or was.size or UI.TITLE_SIZE) + 0.5)
	self:FontObject(fontString, UI.TitleFont(size, flags))
end

function Kit:Unmask(texture, mask)
	if not (texture and mask) then return end
	Entry(self, texture, "mask").mask = mask
	texture:RemoveMaskTexture(mask)
end

function Kit:Crop(texture, left, right, top, bottom)
	if not texture then return end
	local e = Entry(self, texture, "crop")
	if not e.crop then e.crop = { texture:GetTexCoord() } end
	texture:SetTexCoord(left, right, top, bottom)
end

-- GetPoint of an anchor that named no relative point (<Anchor point="RIGHT" x="-8"/>) returns the
-- offset where the relative point belongs. SetPoint then refuses it: the offset is not a point name.
-- A secret anchor can't be put back either. Nil: leave the region where it is.
local function NormalizePoint(region, point, relativeTo, relativePoint, x, y)
	if not canaccessvalue(point, relativeTo, relativePoint, x, y) then return nil end
	if issecretvalue(point) or issecretvalue(relativeTo) or issecretvalue(relativePoint)
		or issecretvalue(x) or issecretvalue(y) then
		return nil
	end
	if type(point) ~= "string" then return nil end
	if type(relativeTo) == "number" then
		y, x = relativePoint, relativeTo
		relativeTo, relativePoint = region:GetParent(), point
	elseif type(relativePoint) == "number" then
		y, x = x, relativePoint
		relativePoint = point
	end
	if type(relativePoint) ~= "string" then relativePoint = point end
	if type(x) ~= "number" then x = 0 end
	if type(y) ~= "number" then y = 0 end
	return { point, relativeTo, relativePoint, x, y }
end

local function ReadPoints(region)
	local n = region:GetNumPoints()
	if issecretvalue(n) or type(n) ~= "number" then return nil end
	local points = {}
	for i = 1, n do
		local ok, point, to, rel, x, y = pcall(region.GetPoint, region, i)
		if not ok then return nil end
		local anchor = NormalizePoint(region, point, to, rel, x, y)
		if not anchor then return nil end
		points[i] = anchor
	end
	return points
end

local function KeepPlace(e, region)
	if e.points then return end
	e.points = ReadPoints(region) or false   -- false: unreadable, so nothing was moved to put back
	local ok, w, h = pcall(region.GetSize, region)
	e.size = (ok and type(w) == "number" and type(h) == "number" and not issecretvalue(w) and not issecretvalue(h)) and { w, h } or { 0, 0 }
end

function Kit:HeadRail(set, pack)
	pack = pack or {}
	if pack.moveClose == nil and set.headTo then pack.moveClose = true end
	UI.HeadRail.Pack(set, pack, self)
end

-- A protected frame can't be moved in a fight. It stays where it is, and the kit still holds the game's place for it.
local function Held(region)
	return region.IsProtected ~= nil and InCombatLockdown() and region:IsProtected() == true
end

-- Regions only (textures, font strings): never a Blizzard frame.
function Kit:Place(region, width, height, ...)
	if not region then return end
	KeepPlace(Entry(self, region, "points"), region)
	if Held(region) then return end
	region:ClearAllPoints()
	for i = 1, select("#", ...) do region:SetPoint(unpack((select(i, ...)))) end
	if width then region:SetWidth(width) end
	if height then region:SetHeight(height) end
end

function Kit:Bar(statusBar, opts)
	if not statusBar then return end
	local e = Entry(self, statusBar, "bar")
	if not e.bar then
		local fill = statusBar:GetStatusBarTexture()   -- nil on a bar that has none yet
		if fill then
			e.bar = AtlasOf(fill) or fill:GetTexture()
			e.barTiled = fill:GetHorizTile()
		end
	end
	Skin.HatchBar(statusBar)
	local track = opts and opts.track
	if track ~= false then return self:Track(statusBar, track) end
end

local NO_OPTS = {}   -- read only
function Kit:Art(texture, art, opts)
	if not texture then return end
	opts = opts or NO_OPTS
	local e = Entry(self, texture, "art")
	-- Blizzard may have changed the atlas since the last call: restore to the current one. (The entry's own
	-- record of an atlas is written again in place: art the game sets anew at every refresh makes nothing here.)
	local atlas = AtlasOf(texture)
	if atlas then
		local was = e.art
		if was and was.atlas and Skin.FirstArt[texture] ~= was then was.atlas = atlas else e.art = { atlas = atlas } end
	elseif not e.art then
		-- The game's own, as the first kit to change it found it: a second kit finds it already painted (a flat color
		-- has no file), and putting that back would leave the game's art a block of its tint.
		e.art = Skin.FirstArt[texture] or { file = texture:GetTexture(), coords = { texture:GetTexCoord() } }
		Skin.FirstArt[texture] = e.art
	end
	if type(art) == "table" then
		Paint(texture, art)
	else
		if opts.tile then
			if e.tiled == nil then e.tiled = texture:GetHorizTile() end
			Tile(texture, art)
		else
			UI.Mipped(texture, art)
			if e.tiled ~= nil then texture:SetHorizTile(false) end   -- tiled by an earlier call
		end
		if opts.coords then
			texture:SetTexCoord(unpack(opts.coords))
		else
			texture:SetTexCoord(0, 1, 0, 1)
		end
	end
	if opts.slice then
		Mark(self, e, "sliced")
		e.sliced = true
		texture:SetTextureSliceMargins(opts.slice, opts.slice, opts.slice, opts.slice)
	end
	if opts.blend then
		Mark(self, e, "blend")
		if not e.blend then e.blend = texture:GetBlendMode() end
		texture:SetBlendMode(opts.blend)
	end
	if opts.fit then
		Mark(self, e, "points")
		KeepPlace(e, texture)
		Fit(texture, opts.fit, opts.x or 0, opts.y or 0)
	end
	if opts.color then self:Tint(texture, opts.color, true) end
end

-- Shy.Slot

local Slot = {}
Shy.Slot = Slot

Slot.SIZE, Slot.GAP = 37, 5   -- a bag slot and the gap between two
-- The sizes a slot is built at, by name. Build with these, never a number of your own.
Slot.SIZES = { tiny = 18, small = 22, compact = 26, medium = 30, bag = 37, button = 45 }
-- A stack count's text by the size a slot is nearest: read on the picture without covering it (Slot.CountSize,
-- slot:Count).
Slot.COUNT = { [18] = 9, [22] = 9, [26] = 10, [30] = 11, [37] = 12, [45] = 13 }
local COUNTED = { 18, 22, 26, 30, 37, 45 }
Slot.HALO = 3                 -- how far the halo reaches past a bag slot, in units: the same share of any slot

-- A stack count's text size for a slot `units` across (a count of your own, beside a slot): the nearest size's, by
-- ratio.
function Slot.CountSize(units)
	local best, off = Slot.SIZE, math.huge
	for _, size in ipairs(COUNTED) do
		local d = math.abs(math.log(units / size))
		if d < off then best, off = size, d end
	end
	return Slot.COUNT[best]
end

-- A number on an icon (a count, a time left) stands inside the icon's inner face at every size the icon is shown:
-- never on its frame, never past it. REF: the size a number is measured at; LEAST: the smallest it is ever made;
-- EM: a figure's share of its size where the game can't be asked (the rounded face's).
local NUMBER = { REF = 20, LEAST = 6, EM = 0.62, em = {} }
Slot.FACE = 4.5 / 37                           -- the frame's share of a slot's side, in the widest finish
Slot.SLIM = 1.6                                -- a slim slot's frame is drawn for a slot this many times as wide
Slot.WIDEST = { stack = "99", time = "90m" }   -- the widest each says (a time: UI.AuraTime's)
Slot.COUNT_DIGITS, Slot.COUNT_MOST = 2, 6      -- a slot's count is fitted for two digits at least, six at most

function Slot.Face(units, slim)
	return units * Slot.FACE / (slim and Slot.SLIM or 1)
end

-- How wide `widest` stands at a size of one, in that face.
local function NumberEm(widest, file, flags)
	local key = file .. "\n" .. flags .. "\n" .. widest
	local em = NUMBER.em[key]
	if em then return em end
	local ruler = Shy.Theme.Ruler()
	ruler:SetFont(file, NUMBER.REF, flags)
	local w = ruler:GetUnboundedStringWidthForText(widest)
	if type(w) ~= "number" or issecretvalue(w) or w <= 0 then return #widest * NUMBER.EM end   -- (asked again next time)
	em = w / NUMBER.REF
	NUMBER.em[key] = em
	return em
end

function Slot.NumberSize(room, widest, most, per, file, flags)
	file, flags = file or Shy.FONT_NUMBER, flags or "OUTLINE"
	per = per or Shy.Per(UIParent) or 1
	local fit = math.floor((room - 2 / per) / NumberEm(widest, file, flags))
	return math.max(NUMBER.LEAST, math.min(most, fit))
end

function Slot.NumberWidth(widest, size, file, flags)
	return NumberEm(widest, file or Shy.FONT_NUMBER, flags or "OUTLINE") * size
end

function Slot.NumberSeat(point, inset, size, file, up)
	local face = Shy.Faces and Shy.Faces[((file or Shy.FONT_NUMBER):lower():match("[^\\/]+$"))]
	local fig = face and face.fig or 716
	local under = face and ((face.up - face.down) / 2 - fig / 2) * size / 1000 or 0
	local half = fig * size / 2000
	up = up or inset
	local y = point:find("TOP") and -(up + half) or point:find("BOTTOM") and up + half or 0
	local side = point:find("LEFT") and "LEFT" or point:find("RIGHT") and "RIGHT" or "CENTER"
	local x = side == "LEFT" and inset or side == "RIGHT" and -inset or 0
	-- (The game centres a face's ascender and descender on the string's middle: its figures' middle lies `under` off.)
	return side, x, y + under
end

function Slot.SeatNumber(fs, to, point, inset, size, file, up)
	local side, x, y = Slot.NumberSeat(point, inset, size, file, up)
	fs:ClearAllPoints()
	fs:SetPoint(side, to, point, x, y)
end

function Slot.RoundRise(r, width)
	local half = math.min(r, width / 2)
	return r - math.sqrt(r * r - half * half)
end

-- The slot's finish: the look's own (Slot.Style() "auto"), or one picked from these on /shy or in the setup's
-- theme section (Slot.SetStyle). Each its own make, told apart at a glance: the frame piece (the beveled frame, a glass rim, an obsidian bezel, an engraved line, a polished bezel, beveled
-- brackets, a sunken socket, or none), its color at rest and when the slot is empty (a name in Skin.colors,
-- "accent", a color, or a function giving one), the well's color when not the theme's, and when the halo of your color hugs the slot
-- ("rest", "hover": under the mouse alone, or never). Every one is modelled (lit from the top left), none a flat
-- line. By look: Forged the beveled steel frame, Glass a glass rim in steel, Frosted the engraved line in steel,
-- Eclipse dark through and through (an obsidian bezel and a dark well, a filled slot the one bright thing; the
-- halo under the mouse), Stitched by its leather (a neon line in black hide, a saddle stitch, a gilt rule), Riveted a bezel of brushed steel with a
-- rivet at each corner (plain steel: the color is the icon's), Comic inked round by hand as its panels are (a
-- stroke a side, swelling and thinning, heavier down the shadow sides, crossing at the corners; your color's halo
-- under the mouse), Grove three vines braided round it in their own colors. Rainbow Road wears Glass bevel: a bevel
-- of black glass round its glass pane, lit at its inner edge (`frameTone`: its second layer worn in a tone of your
-- color, so a gradient runs through a bar of them; `added`: as light). A finish whose frame can't carry a mark
-- color (Inked's black ink a tint can't color; the Phosphor, Neon and Gilt frames' lines too fine to read, the Vine
-- frame's own colors) names the piece its mark goes on instead (`mark`: Inked's flat tone
-- inside the ink, the others' glowing band just inside the outline). The well under any finish is the look's own (GROUNDS).
local SLAB_WELL = { 0.05, 0.05, 0.06 }
-- Obsidian's tint: the art keeps its body near black and its rim light, so the tint is a mid grey.
local OBSIDIAN, OBSIDIAN_IDLE = { 0.62, 0.62, 0.68 }, { 0.42, 0.42, 0.46 }
local PLAIN_STEEL, PLAIN_STEEL_IDLE = { 0.80, 0.81, 0.84 }, { 0.52, 0.53, 0.56 }
-- Glass bevel's black glass: the art keeps its body near black and its lip bright, so the tint is a pale cool grey.
-- Your color is its second layer, the glass's glow at its inner edge.
local TRAIL = { glass = { 0.86, 0.88, 0.94 }, idle = { 0.62, 0.63, 0.68 } }
-- A shade of your color: its hue, `s` of saturation at most, lightness `l`.
local function Hued(s, l)
	return function()
		local Theme = Shy.Theme
		local h, sat = Theme.ToHSL(Theme.Accent())
		local r, g, b = Theme.FromHSL(h, math.min(sat, s), l)
		return { r, g, b }
	end
end
-- Laced: the cord your color deepened, as the housings' lace is (it would crowd a bar of icons at full strength).
local function Laced()
	local r, g, b = Shy.Theme.Accent()
	return { r * 0.7, g * 0.7, b * 0.7 }
end
-- Gilt: the art's hide is dark and its rule light, so the tint is the gilt itself (Theme.Gilt: the metal your color
-- gilds in, as far as the look lets it: UI.LookKind's `gilt`); dimmer round an empty slot (IDLE of each channel).
local GILT = { IDLE = { 0.55 / 0.88, 0.44 / 0.70, 0.22 / 0.34 } }
function GILT.Leaf(idle)
	local Theme = Shy.Theme
	local kind = Shy.UI.LOOK_KINDS[Theme.Look()]
	local r, g, b = Theme.Gilt(nil, kind and kind.gilt)
	if idle then
		local k = GILT.IDLE
		r, g, b = r * k[1], g * k[2], b * k[3]
	end
	return { r, g, b }
end
local function Gilt() return GILT.Leaf(false) end
local function GiltIdle() return GILT.Leaf(true) end
-- Vine: drawn in its own colors (tinted white), a little dimmer round an empty slot. Its fine strands have a second
-- layer over them (the frame's key), white and tinted a muted shade of your color: a row of icons stays calm in a
-- bright accent, and a green one gives the vines' own green.
local VINED, VINED_IDLE = { 1, 1, 1 }, { 0.72, 0.72, 0.72 }
local VINE_KEY = Hued(0.36, 0.42)
-- Inked: the art is the ink alone, white, and its tint is the ink's own black (full or empty), so an item's
-- quality can color it as it does any frame. Black itself, nothing near it: the screen shows a dark tint lighter
-- than its number (0.03 came out a tenth, a grey line where the ink was black). Its well is your color sunk DEEP of
-- the way to black in its own hue (Theme.Sink: a gold goes amber, not the olive a grey night made of it), so the ink
-- reads round an empty slot as round a full one.
local INKED = { 0, 0, 0 }
local INK_WELL = { deep = 0.45 }
-- The wells, each the floor of a look's own material as its bars are (GROUND_BY_LOOK: whatever finish frames it).
-- Each is drawn in `hands` hands (a slot wears one, picked when it is made, so a grid of empty slots never repeats a
-- mark). Its art's body stands at `body` of its color, so the color is the theme's well lifted (lift) to put the body
-- where the plain well was and let the material's light show over it, or a color of its own: Eclipse's and
-- Charred's your color deepened (light leaking round a dark slab, fire in the cracks of char), Comic's your
-- color sunk in its own hue, Moss's and Lichen's soft shades of your color (its saturation at most, a lightness of
-- their own), as each grows in any color. A well of two materials has a second layer (`key`: its color), drawn white
-- over the first: Salvage's rust in your color over steel in a neutral grey, deep space's light round its glass in
-- your color (its nebula keeps its own colors).
-- Every well is a tone of your color (Theme.Tone), so in a gradient each takes the ramp where its slot stands. One
-- of a grey material (Wash) takes the ramp's hue at its own lightness, WASH of the way, so a row of icons reads as one
-- gradient; in one color it is as it always was.
-- fillLight: a color asked for (a special bag's, deep) lighting a well whose color is its light, raised to this at
-- its brightest channel, as bright as a theme color.
local WELL = { wash = 0.6, fillLight = 0.85 }
-- base: the well's color in one color (a table, or a function giving one), lifted by k.
function WELL.Wash(base, k)
	local fn = type(base) == "function"
	return Shy.Theme.Tone(function()
		local c = fn and base() or base
		local r, g, b = c[1] * k, c[2] * k, c[3] * k
		return r > 1 and 1 or r, g > 1 and 1 or g, b > 1 and 1 or b
	end, function(r, g, b)
		local c = fn and base() or base
		local cr, cg, cb = c[1], c[2], c[3]
		local y = 0.299 * r + 0.587 * g + 0.114 * b
		if y > 0.001 then
			local s, w = (0.299 * cr + 0.587 * cg + 0.114 * cb) / y, WELL.wash
			cr, cg, cb = cr + (r * s - cr) * w, cg + (g * s - cg) * w, cb + (b * s - cb) * w
		end
		return cr * k, cg * k, cb * k
	end)
end
local function Lifted(k)
	return WELL.Wash(C.well, k)
end
local function Deepened(k)
	return Shy.Theme.Tone(function()
		local r, g, b = Shy.Theme.Accent()
		return r * k, g * k, b * k
	end, function(r, g, b) return r * k, g * k, b * k end)
end
-- A shade of your color for a well: its hue, `s` of saturation at most, lightness `l`.
function WELL.Hued(s, l)
	local function Of(r, g, b)
		local Theme = Shy.Theme
		local h, sat = Theme.ToHSL(r, g, b)
		return Theme.FromHSL(h, sat < s and sat or s, l)
	end
	return Shy.Theme.Tone(function() return Of(Shy.Theme.Accent()) end, Of)
end
-- Inked's well: your color sunk (INK_WELL).
WELL.ink = Shy.Theme.Tone(function()
	local r, g, b = Shy.Theme.Accent()
	return Shy.Theme.Sink(r, g, b, INK_WELL.deep)
end, function(r, g, b) return Shy.Theme.Sink(r, g, b, INK_WELL.deep) end)
-- A well's second layer in your color itself, the ramp's own where it stands.
WELL.key = Shy.Theme.Tone(function() return Shy.Theme.Accent() end, function(r, g, b) return r, g, b end)
-- The slab under a finish with no well of the look's, and the plain well.
WELL.slab = WELL.Wash(SLAB_WELL, 1)
WELL.plain = WELL.Wash(C.well, 1)
-- The game's own action button (ActionButtonTemplate.xml), drawn again as a frame and a well of the kit like any
-- other: worn by the game's own look and yours to pick in any. The game's art is a texel a unit with no smaller sizes,
-- made to stand over the world: on a dark ground its line goes faint and its slot vanishes. Ours keeps its make, at
-- every size, for any ground: the frame (piece "forever"), and the wells under an icon and of an empty slot (pieces).
-- Its color is the theme's metal (Slot.GameMetal), as the game's bars are.
local GAME = { frame = "forever", full = "foreverWell", empty = "foreverEmpty",
	-- A slot of your bags (opts.bag) wears the game's bags' own (ContainerFrame.lua): an empty one its blank slot (its
	-- bag's icon over it, as in every look: slot:BagIcon), a filled one its slot under the item, and round it the white
	-- frame the game colors by the item's quality.
	bagFull = "bags-item-slot64", bagEmpty = "bags-item-slot-blank", bagFrame = "Interface\\Common\\WhiteIconFrame" }
-- The game's own button art itself (ActionButtonTemplate.xml's atlases), worn by the native looks on what stands over
-- the world (a button of ours), as Forever draws every action button (it keeps the template's art on every bar): the
-- slot's background and its slot art over it, both under the icon and over the button whole (full, slot); the frame
-- (NormalTexture), pushed, mouseover (highlight and checked), flash and equipped border, each 46 by 45 at the
-- button's top left (wide: that width over the button's); the icon's mask, 64 square on its middle (mask). A slot of
-- your bags keeps the bags' own.
GAME.atlas = { kind = "action", frame = "UI-HUD-ActionBar-IconFrame", full = "UI-HUD-ActionBar-IconFrame-Background",
	empty = "UI-HUD-ActionBar-IconFrame-Background", slot = "UI-HUD-ActionBar-IconFrame-Slot",
	pushed = "UI-HUD-ActionBar-IconFrame-Down", lit = "UI-HUD-ActionBar-IconFrame-Mouseover",
	flash = "UI-HUD-ActionBar-IconFrame-Flash", border = "UI-HUD-ActionBar-IconFrame-Border",
	mask = "UI-HUD-ActionBar-IconFrame-Mask", wide = 46 / 45, maskSize = 64 / 45 }
-- A button on a bar with no bar art (opts.row: the bars over the main bar, the side bars), as the game's retail
-- template lays it (ActionButtonOverrides.lua, UpdateButtonArt): its slot background alone under the icon, and the
-- add-row frame and its pushed art, each 51 square at the top left (square: of the button's 45). The rest is the same.
GAME.row = setmetatable({ row = true, frame = "UI-HUD-ActionBar-IconFrame-AddRow",
	pushed = "UI-HUD-ActionBar-IconFrame-AddRow-Down", square = { frame = 51 / 45, pushed = 51 / 45 } },
	{ __index = GAME.atlas })
-- The game's item button (ItemButtonTemplate.xml), worn by every other slot in the same finish: its frame a file 64
-- square for its 37-unit button on its middle, a unit low (frameK, frameY: of the slot's size); pushed, and its light
-- added; the white frame round the icon tinted by the item's quality (border); under the icon the bags' slot, or the
-- blank one where an empty slot shows its bag's picture (ContainerFrame.lua's GetItemButtonBackgroundTexture).
GAME.item = { kind = "item", frame = "Interface\\Buttons\\UI-Quickslot2", frameK = 64 / 37, frameY = 1 / 37,
	pushed = "Interface\\Buttons\\UI-Quickslot-Depress", lit = "Interface\\Buttons\\ButtonHilight-Square",
	border = "Interface\\Common\\WhiteIconFrame", full = "bags-item-slot64", empty = "bags-item-slot-blank" }
-- The game's main bar behind buttons wearing that art (MainActionBar.xml): its frame (a nine-slice atlas) past the
-- buttons by `out` (left, top, right, bottom) at the game's 45-unit button, and a divider between two buttons in one
-- row standing close (no further apart than `gap`): `width` wide, its right edge `over` into the next button, its
-- caps and middle (the game's ThreeSliceVertical layout of its divider kit).
GAME.bar = { frame = "UI-HUD-ActionBar-Frame", out = { 6, 6, 4, 5 }, button = 45, divider = {
	top = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeTop", bottom = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeBottom",
	center = "!UI-HUD-ActionBar-Frame-Divider-ThreeSlice-Center", width = 12, over = 5, gap = 2 } }
local BAG_ICON = { 0.5, 0.5, 0.5, 0.6 }
local WHITE = { 1, 1, 1 }
-- The game's well, in the theme's metal (Slot.GameMetal).
WELL.game = WELL.Wash(function() return (Slot.GameMetal("well")) end, 1)
local GROUNDS = {
	-- the game's own art itself: an action button's background and slot art, an item's bag slot (GAME.atlas, GAME.item)
	-- (Untouched: as the client draws it, in no color of a look's.)
	native = { name = "The game's", hands = 0, body = 1, game = true, native = true },
	game = { name = "Forever", hands = 0, body = 1, game = true },                  -- the game's own slot, as its buttons have it
	forged = { file = "WellForged", hands = 1, body = 0.5, color = Lifted(2.0) },      -- a knurled steel floor
	glass = { file = "WellGlass", hands = 1, body = 0.45, color = Lifted(2.2) },       -- dark glass, a sheen across it
	frost = { file = "WellFrost", hands = 2, body = 0.42, color = Lifted(2.4) },       -- frosted glass, lit from the top
	obsidian = { file = "WellObsidian", hands = 1, body = 0.12, color = Deepened(0.62) },   -- a dark slab, your color round its edge
	hide = { file = "WellHide", hands = 1, body = 0.38, color = Lifted(2.6) },         -- padded leather, its grain pressed in
	brushed = { file = "WellBrushed", hands = 1, body = 0.5, color = Lifted(2.0) },    -- brushed steel, sunk under its bezel
	bronze = { file = "WellBronze", hands = 2, body = 0.5, color = Lifted(2.0) },      -- hammered bronze
	rust = { file = "WellRust", hands = 3, body = 0.36, color = { 0.50, 0.49, 0.48 }, key = WELL.key },   -- scrap steel, rust blooming on it
	char = { file = "WellChar", hands = 3, body = 0.15, color = Deepened(0.55) },      -- char, fire in its cracks
	ink = { file = "WellInk", hands = 3, body = 0.64, color = WELL.ink },        -- brushed, a dry glint across it
	scales = { file = "WellScales", hands = 1, body = 0.42, color = Lifted(2.6) },     -- black reptile hide
	bound = { file = "WellBound", hands = 1, body = 0.42, color = Deepened(0.5) },     -- polished leather, dyed deep
	rain = { file = "WellRain", hands = 3, body = 0.12, color = Deepened(0.6) },       -- a dark screen, a little rain in it
	moss = { file = "WellMoss", hands = 3, body = 0.4, color = WELL.Hued(0.265, 0.49) },  -- dark loam, moss in your color grown over it
	lichen = { file = "WellMoss", hands = 3, body = 0.4, color = WELL.Hued(0.5, 0.62) },  -- the same loam, lichen in your color over it
	galaxy = { file = "WellGalaxy", hands = 3, body = 0.5, color = { 0.5, 0.5, 0.5 }, key = WELL.key },  -- deep space in black glass
	-- a sleek pane of glass, slightly rounded, lit through in your color (added: it is light; fillKey: a special
	-- bag's color lights it too)
	road = { file = "WellRoad", hands = 1, body = 1, color = { 1, 1, 1 }, key = WELL.key, added = true, fillKey = true },
}
Slot.GROUNDS = GROUNDS
-- The wells to pick from (Slot.SetGround), in the order the theme's picker lists them, each by its name.
local GROUND_NAMES = { forged = "Knurled steel", glass = "Dark glass", frost = "Frosted glass", obsidian = "Obsidian",
	hide = "Padded leather", brushed = "Brushed steel", bronze = "Hammered bronze", rust = "Scrap steel", char = "Char",
	ink = "Brushed ink", scales = "Reptile hide", bound = "Polished leather", rain = "Rain", moss = "Moss", lichen = "Lichen",
	galaxy = "Deep space", road = "Glass pane" }
Slot.GROUND_ORDER = { "native", "game", "forged", "glass", "frost", "obsidian", "hide", "brushed", "bronze", "rust", "char", "ink", "scales",
	"bound", "rain", "moss", "lichen", "galaxy", "road" }
for key, name in pairs(GROUND_NAMES) do GROUNDS[key].name = name end
-- Every look says its own (its `ground`).
local GROUND_BY_LOOK = setmetatable({}, { __index = function(_, look) return LookPick(look, "ground", GROUNDS) end })
Slot.STYLES = {
	{ key = "bevel", name = "Beveled", piece = "frame", color = "metal", empty = "idle" },
	{ key = "hairline", name = "Glass rim", piece = "glass", color = "metal", empty = "idle" },
	{ key = "etched", name = "Etched", piece = "double", color = "metal", empty = "idle" },
	{ key = "dark", name = "Dark", piece = "obsidian", color = OBSIDIAN, empty = OBSIDIAN_IDLE, well = SLAB_WELL, halo = "hover" },
	{ key = "lit", name = "Lit", piece = "obsidian", color = OBSIDIAN, empty = OBSIDIAN_IDLE, well = SLAB_WELL, halo = "rest" },
	{ key = "band", name = "Steel band", piece = "band", color = "metal", empty = "idle" },
	{ key = "corners", name = "Corners", piece = "corners", color = "accent", empty = "accent" },
	{ key = "sunken", name = "Sunken", piece = "inset", color = "metal", empty = "idle", well = SLAB_WELL },
	{ key = "stitched", name = "Stitched", piece = "stitch", color = "accent", empty = "accent", well = SLAB_WELL },
	{ key = "laced", name = "Laced", piece = "lace", color = Laced, empty = Laced, well = SLAB_WELL },
	{ key = "saddle", name = "Saddle stitch", piece = "saddle", color = "accent", empty = "accent", well = SLAB_WELL },
	{ key = "gilt", name = "Gilt", piece = "gilt", color = Gilt, empty = GiltIdle, well = SLAB_WELL, mark = "markBand" },
	{ key = "neon", name = "Neon", piece = "neon", color = "accent", empty = Laced, well = SLAB_WELL, mark = "markBand" },
	{ key = "phosphor", name = "Phosphor", piece = "phosphor", color = "accent", empty = Laced, well = SLAB_WELL, mark = "markBand" },
	{ key = "vine", name = "Vine", piece = "vine", color = VINED, empty = VINED_IDLE, well = SLAB_WELL, mark = "markBand", own = true,
		frameKey = VINE_KEY },
	{ key = "riveted", name = "Riveted", piece = "plate", color = PLAIN_STEEL, empty = PLAIN_STEEL_IDLE },
	{ key = "inked", name = "Inked", piece = "ink", color = INKED, empty = INKED, well = WELL.ink, halo = "hover", mark = "inkTone" },
	{ key = "trail", name = "Glass bevel", piece = "trail", color = TRAIL.glass, empty = TRAIL.idle, well = SLAB_WELL, halo = "hover",
		frameTone = WELL.key, added = true },
	{ key = "game", name = "Forever", piece = "forever", game = true, own = true },
	-- (The game's own art itself, as the client draws it in any look, in no color of a look's: an action button's on a
	-- button of ours, an item button's on every other slot.)
	{ key = "native", name = "The game's", piece = "forever", game = true, own = true, atlas = GAME.atlas, item = GAME.item },
	{ key = "none", name = "No frame", piece = false, color = "metal", empty = "idle" },
}
local STYLE_BY_KEY = {}
for _, style in ipairs(Slot.STYLES) do STYLE_BY_KEY[style.key] = style end
-- Every look says its own (its `slot`), and may say another for an action button of ours (its `buttonSlot`), each
-- worn by look.
local STYLE_BY_LOOK = setmetatable({}, { __index = function(_, look) return LookPick(look, "slot", STYLE_BY_KEY) end })
local BUTTON_BY_LOOK = setmetatable({}, { __index = function(_, look) return LookPick(look, "buttonSlot", STYLE_BY_KEY) end })
-- And another for a slot of your bags (its `bagSlot`).
GAME.BAG_BY_LOOK = setmetatable({}, { __index = function(_, look) return LookPick(look, "bagSlot", STYLE_BY_KEY) end })

local MEDIA = Shy.MEDIA
local SOLID = "Interface\\Buttons\\WHITE8X8"
local SHADE = Shy.Theme.SWIPE   -- the default swipe color (CooldownFrameTemplate)

-- The slot's pieces, each a file holding every smaller size of itself (SlotNow<File>):
--   frame, well, glow   the beveled steel frame, the plain well, the frame as light
--   flat                hairline frame, for display-only slots (a remembered slot: a print of the hardware)
--   new                 the "new item" line inside the frame
--   ring                the frame's band alone: a bezel that runs out
--   drop                a tab on the frame's foot with a dropdown's vee (slot:Drop)
--   halo                light round the slot, past it by Slot.HALO on a bag slot (the same share of any)
--   band, glass, obsidian, double, corners, inset, stitch, plate, ink, lace, saddle, gilt, neon, phosphor, vine, trail
--                       the finishes' frames (Slot.STYLES)
--   inkTone             the flat color inside the ink, where an inked slot's mark (a debuff's kind) shows
--   markBand            a glowing band just inside the outline, where a fine-lined finish's mark shows
--   quality, glint      an item's quality (slot:Quality): a line of its color round the slot's outer edge, and the
--                       light that line catches
--   vineKey             the vine finish's second layer, over its fine strands
--   trailKey            the glass bevel finish's second layer: the glass's glow at its inner edge, added in your color
--   forever, foreverWell, foreverEmpty   Forever's frame, and its wells under an icon and of an empty slot (GAME)
local DRAWN_PIECES = { "frame", "well", "glow", "flat", "new", "ring", "drop", "halo", "band", "glass", "obsidian", "double", "corners",
	"inset", "stitch", "plate", "ink", "inkTone", "lace", "saddle", "gilt", "neon", "phosphor", "vine", "vineKey", "trail", "trailKey", "markBand", "quality", "glint",
	"forever", "foreverWell", "foreverEmpty" }
local FILES = { frame = "Frame", well = "Well", glow = "Glow", flat = "Flat", new = "New", ring = "Ring", drop = "Drop", halo = "Halo",
	band = "Band", glass = "Glass", obsidian = "Obsidian", double = "Double", corners = "Corners", inset = "Inset", stitch = "Stitch",
	plate = "Plate", ink = "Ink", inkTone = "InkTone", lace = "Lace", saddle = "Saddle", gilt = "Gilt", neon = "Neon",
	phosphor = "Phosphor", vine = "Vine", vineKey = "VineKey", trail = "Trail", trailKey = "TrailKey", markBand = "MarkBand", quality = "Quality", glint = "Glint",
	forever = "Forever", foreverWell = "WellForever", foreverEmpty = "WellForeverEmpty" }
-- A themed well's hands: pieces "ground<key>", "ground<key>2", ... (files SlotNow<file>, SlotNow<file>2, ...), and a
-- well of two materials its second layer "ground<key>Key", ... (files SlotNow<file>Key, SlotNow<file>2Key, ...).
local function GroundPiece(key, hand, second)
	return "ground" .. key .. (hand > 1 and hand or "") .. (second and "Key" or "")
end
for key, ground in pairs(GROUNDS) do
	for hand = 1, ground.hands do
		for _, second in ipairs(ground.key and { false, true } or { false }) do
			local piece = GroundPiece(key, hand, second)
			DRAWN_PIECES[#DRAWN_PIECES + 1] = piece
			FILES[piece] = ground.file .. (hand > 1 and hand or "") .. (second and "Key" or "")
		end
	end
end
-- Piece -> its file. count: where a stack count stands, in from the bottom right of a 37-unit slot.
local SQUARE = { count = { 3, 2 } }
for _, piece in ipairs(DRAWN_PIECES) do SQUARE[piece] = MEDIA .. "SlotNow" .. FILES[piece] end
-- The slim set (SlotSlim<File>): what a button's frame wears, drawn for a slot Slot.SLIM times as wide, so its every
-- band is that much thinner. A slim slot wears these over the region it covers (on: region -> true), and so does art
-- following it there. What has no slim drawing (a quality's line, the drop tab) wears the square's.
local SLIM = { files = {}, on = setmetatable({}, { __mode = "k" }), pieces = { "frame", "glow", "new", "markBand", "inkTone",
	"vineKey", "band", "glass", "obsidian", "double", "corners", "inset", "stitch", "plate", "ink", "lace", "saddle", "gilt",
	"neon", "phosphor", "vine", "trail", "trailKey", "forever" } }
for _, piece in ipairs(SLIM.pieces) do SLIM.files[piece] = MEDIA .. "SlotSlim" .. FILES[piece] end

local slots = setmetatable({}, { __mode = "k" })       -- every slot, dressed again when the finish changes
-- A slot lives as long as its pieces do: a caller may keep no hold of the slot it made, and the game never
-- collects a texture, so the slot is kept by its well (weak keys; the slot itself is held).
local heldBy = setmetatable({}, { __mode = "k" })
local following = setmetatable({}, { __mode = "k" })   -- texture -> { piece, to, x, y, size }
local followingOn = setmetatable({}, { __mode = "k" }) -- region -> { texture -> its entry in following }
local shaded = setmetatable({}, { __mode = "k" })      -- cooldown -> its swipe settings

-- The finish picked: a key of Slot.STYLES, or "auto" (the look's own).
function Slot.Style()
	local db = Shy.core.db
	local key = db and db.slotStyle
	return STYLE_BY_KEY[key] and key or "auto"
end

-- The finish a look wears: the pick (or `pick`, one shown before it is made), or with "auto" the look's own.
function Slot.StyleFor(look, pick)
	local key = pick or Slot.Style()
	if key == "auto" or not STYLE_BY_KEY[key] then key = STYLE_BY_LOOK[look or Shy.Theme.Look()] or "bevel" end
	return STYLE_BY_KEY[key]
end

-- The well picked (core.db.slotGround): a key of Slot.GROUNDS, "plain" for the plain well, or "auto" (the look's own).
function Slot.Ground()
	local db = Shy.core.db
	local key = db and db.slotGround
	if key == "plain" or GROUNDS[key] then return key end
	return "auto"
end

-- The well a look's slots have under whatever finish frames them: the pick, else the look's own; a key of Slot.GROUNDS,
-- or nil for the plain well.
function Slot.GroundFor(look)
	local pick = Slot.Ground()
	if pick == "plain" then return nil end
	if pick ~= "auto" then return pick end
	return GROUND_BY_LOOK[look or Shy.Theme.Look()]
end

-- The theme's metal, which the game's art wears as the game's own bars and gryphons do: in a look that keeps the game's
-- art (the native look) greyed and lit in your color (UI.NativeMetal); in any other the look's steel. Returns the
-- color, and whether the art is greyed first. `part`: "bag", a bag slot's border, stays the game's in the native look
-- (in your color it would read as an item's quality); "well" is lit only halfway, as the game's grounds are.
-- `gameArt`: whether the look keeps the game's art, when the caller has asked already.
function Slot.GameMetal(part, gameArt)
	local UI = Shy.UI
	if gameArt == nil then gameArt = UI.LookGameArt and UI.LookGameArt() end
	if gameArt then
		local metal = part ~= "bag" and UI.NativeMetal and UI.NativeMetal(part == "well" and UI.NATIVE_GROUND_LIT or nil)
		if metal then return metal, true end
		return WHITE, false
	end
	return C.metal, true
end

-- The game's well for a slot, as it stands: a bag's (the game's atlas) or a button's (our piece), empty or holding
-- something.
-- The game's own (the native well): an action button's background, or an item's bag slot, blank under a bag's
-- picture.
local function GameWell(slot)
	local ground = slot.ground and GROUNDS[slot.ground]
	if ground and ground.native then
		if slot.button then return slot.empty and GAME.atlas.empty or GAME.atlas.full end
		return slot.empty and slot.bagFile ~= nil and GAME.Pictures(slot.look) and GAME.item.empty or GAME.item.full
	end
	if slot.bag then return slot.empty and GAME.Pictures(slot.look) and GAME.bagEmpty or GAME.bagFull end
	return slot.empty and GAME.empty or GAME.full
end

-- Whether a look shows a bag's picture in its empty slots (its `bagPicture`).
function GAME.Pictures(look)
	return Shy.UI.LookSays("bagPicture", look) ~= false
end

-- The game's art by its name on a texture, whole. `look`: the look's own art for that name where it has one
-- (UI.GamePiece), by its file and rect.
function GAME.Wear(texture, atlas, look)
	local own = look and Shy.UI.GamePiece and Shy.UI.GamePiece(atlas, look)
	if own then
		texture:SetTexture(own.file)
		texture:SetTexCoord(own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord)
		return own
	end
	-- (A piece the look wears under another of the client's names: its `gameNames`.)
	local names = look and Shy.UI.LookSays and Shy.UI.LookSays("gameNames", look)
	texture:SetAtlas(names and names[atlas] or atlas, false, nil, true)   -- (whole: a crop set before it would stay)
end
-- The same on a texture of any addon's, in the look worn unless told. Answers the look's own piece where it wears one:
-- its file and rect, `per` texels a unit, `slice` its nine-slice margins (left, top, right, bottom) in units.
function Slot.GameWear(texture, atlas, look)
	return GAME.Wear(texture, atlas, look or Shy.Theme.Look())
end
-- The game's art on a slot's texture: its atlas over the slot's region (inset x, y).
local function GameLay(texture, atlas, to, x, y, look)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	GAME.Wear(texture, atlas, look)
	if not to then return end
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	texture:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end

-- The game's button art as its template lays it: at the slot's top left (inset x, y), `wide` times the slot's width
-- and its height (`size` units square). `look`: the look's own art for that name where it has one.
function GAME.Top(texture, atlas, to, x, y, size, wide, look)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	GAME.Wear(texture, atlas, look)
	if not to then return end
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	texture:SetSize(size * (wide or 1), size)
end
-- One piece of the game's button art (`name`, a key of `art`) laid as its template lays it: square where the art says
-- (GAME.row's frame), else `wide` by one.
function GAME.Piece(texture, art, name, to, x, y, size, look)
	local square = art.square and art.square[name]
	if square then return GAME.Top(texture, art[name], to, x, y, size * square, nil, look) end
	GAME.Top(texture, art[name], to, x, y, size, art.wide, look)
end
-- A slot wearing the game's button art, by the region it covers (its followers wear it too); and the art a follower
-- piece wears there, else on any other slot.
GAME.on = setmetatable({}, { __mode = "k" })
GAME.follow = { pushed = "pushed", checked = "lit", flash = "flash", border = "border" }
GAME.plain = { pushed = "glow", checked = "glow", flash = "glow", border = "frame" }
-- A slot's own piece's blend mode, set only when it changes (only the slot's dress sets it).
function GAME.Blend(texture, mode)
	if texture.shyBlend == mode then return end
	texture.shyBlend = mode
	texture:SetBlendMode(mode)
end

-- Where a stack count stands in a slot: in from its right edge, up from its foot (slot:Count seats its own there; a
-- count of the game's is placed there through a kit).
function Slot.CountSeat()
	local at = SQUARE.count
	return at[1], at[2]
end

-- The piece a mark color goes on when it isn't the frame: the finish's own (nil: the frame). A slot showing only a
-- print of itself (flat) or no frame at all keeps it on the frame.
local function MarkPiece(style, flat)
	if flat or style.piece == false then return nil end
	return style.mark
end

-- Does a mark color go on a piece of its own (an inked slot's tone), the frame keeping its own color?
function Slot.MarkApart()
	return MarkPiece(Slot.StyleFor()) ~= nil
end

-- Without `to` the region keeps its anchors.
local function Over(region, to, x, y)
	if not to then return end
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end

-- The width of a slot covering `to` inset by x, in units: the size it was told (its caller knows it before the game
-- has laid the region out), else its measured width, else a bag slot's.
local function SizeOf(to, x, size)
	if size then return size end
	local ok, width = Read(to, "GetWidth", true)
	width = (ok and width or 0) - 2 * (x or 0)
	return width > 0 and width or Slot.SIZE
end

-- A drawn piece: one file holding each smaller size of itself, laid so the game blends the two sizes nearest the
-- one shown. On a region of the game's (theirs) nothing of ours is written: the file is laid as it is.
local function Mip(texture, file, theirs)
	if theirs then return texture:SetTexture(file, nil, nil, "TRILINEAR") end
	return UI.Mipped(texture, file)
end

-- A piece is stretched over the region whole: each of its sizes is drawn with the slot's proportions, its lines their
-- width.
-- A slot's own piece keeps what it was last laid with (where and which file): only what changed is set again, so a
-- slot dressed afresh as it stands costs a few reads. (The game's own regions are laid in full every time: the game
-- may have moved them or set their art.) Something else that lays one of the pieces lets this go (Slot.Unlaid).
local laid = setmetatable({}, { __mode = "k" })   -- texture -> { to, x, y, file }
function Slot.Unlaid(texture) laid[texture] = nil end
local function Lay(texture, piece, to, x, y, theirs)
	local style = (piece == "mark" or piece == "frame") and Slot.StyleFor() or nil
	if piece == "mark" then piece = MarkPiece(style) or "frame" end
	-- Art following a slot's frame wears the finish's own frame (none for no frame).
	if piece == "frame" then
		local finish = style.piece
		if not finish then
			laid[texture] = nil
			texture:SetTexture(nil)
			return
		end
		piece = finish
	end
	local file = (to and SLIM.on[to] and SLIM.files[piece]) or SQUARE[piece]
	if theirs then
		Over(texture, to, x, y)
		Mip(texture, file, true)
		texture:ClearTextureSlice()
		texture:SetTexCoord(0, 1, 0, 1)
		return
	end
	local was = laid[texture]
	if not was then
		was = {}
		laid[texture] = was
	end
	if to and (was.to ~= to or was.x ~= x or was.y ~= y) then
		was.to, was.x, was.y = to, x, y
		Over(texture, to, x, y)
	end
	if was.file ~= file then
		was.file = file
		Mip(texture, file)
		-- (Slices and coordinates are cleared once, the first time Lay lays the piece. Only Lay writes them after that,
		-- and whatever else lays the piece calls Slot.Unlaid, which clears the record.)
		if not was.clean then
			was.clean = true
			texture:ClearTextureSlice()
			texture:SetTexCoord(0, 1, 0, 1)
		end
	end
end

-- The game's well on a slot as it stands (GameWell): a bag's atlas, or a button's piece. Without `to` it keeps its
-- anchors.
local function LayGameWell(slot, to, x, y)
	local art = GameWell(slot)
	slot.wellArt = art
	local ground = slot.ground and GROUNDS[slot.ground]
	if slot.bag or (ground and ground.native) then return GameLay(slot.well, art, to, x, y, slot.look) end
	Lay(slot.well, art, to, x, y)
end

-- A mask over the slot: the whole of it, solid.
local function LayMask(mask, to, x, y)
	mask:SetTexture(Skin.WELL, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetTexCoord(0, 1, 0, 1)
	Over(mask, to, x, y)
end

local function LayFollower(texture, f)
	local game = GAME.on[f.to]
	local name = game and GAME.follow[f.piece]
	local art = name and game.gameArt[name]
	if art and game.gameArt.kind == "item" then
		GAME.Over(texture, art, f.to, f.x, f.y)
	elseif art then
		GAME.Piece(texture, game.gameArt, name, f.to, f.x, f.y, game.size, game.look)
	elseif f.piece == "iconMask" then
		-- (The game's mask on a slot wearing its button art; elsewhere the icon is shown whole, so it is never put on.)
		if not (game and game.gameArt.mask) then return end
		texture:SetAtlas(game.gameArt.mask)
		texture:ClearAllPoints()
		texture:SetPoint("CENTER", f.to, "CENTER", 0, 0)
		local side = game.size * game.gameArt.maskSize
		texture:SetSize(side, side)
	elseif f.piece == "mask" then
		LayMask(texture, f.to, f.x, f.y)
	else
		Lay(texture, GAME.plain[f.piece] or f.piece, f.to, f.x, f.y, true)   -- (most are the game's own: a button's light)
	end
end

-- piece: "glow", "frame", "well", "mark" (whichever piece takes a color: the frame, a lip, an inked slot's tone) or
-- "mask"; on a button, "pushed", "checked", "flash" (lights: the glow), "border" (the frame) and "iconMask": on a slot
-- wearing the game's button art (slot:GameArt) each is the game's own for it.
-- to: region to cover, inset by x, y; nil keeps the texture's anchors.
function Slot.Follow(texture, piece, to, x, y)
	local f = following[texture]
	if not f then
		f = {}
		following[texture] = f
	end
	if f.to ~= to then
		local was = f.to and followingOn[f.to]
		if was then was[texture] = nil end
		if to then
			local set = followingOn[to]
			if not set then
				set = setmetatable({}, { __mode = "k" })
				followingOn[to] = set
			end
			set[texture] = f
		end
	end
	f.piece, f.to, f.x, f.y = piece, to, x or 0, y or 0
	LayFollower(texture, f)
end

function Slot.Unfollow(texture)
	local f = following[texture]
	local set = f and f.to and followingOn[f.to]
	if set then set[texture] = nil end
	following[texture] = nil
end

-- The swipe: the game's solid shade, the art asked for, or the frame's band (a ring).
local WHOLE, ORIGIN = nil, nil
local function Shade(cooldown, f)
	local file = f.ring and SQUARE.ring or f.square
	if not file and not f.ours then
		cooldown:SetSwipeColor(f[1], f[2], f[3], f[4])
		return
	end
	f.ours = file ~= nil
	ORIGIN = ORIGIN or CreateVector2D(0, 0)
	WHOLE = WHOLE or CreateVector2D(1, 1)
	cooldown:SetSwipeTexture(file or SOLID, f[1], f[2], f[3], f[4])
	cooldown:SetTexCoordRange(ORIGIN, WHOLE)
end

-- What a cooldown was told, kept for the next dress.
local function Shaded(cooldown, opts)
	local f = shaded[cooldown] or {}
	shaded[cooldown] = f
	local color = opts.color or SHADE
	f[1], f[2], f[3], f[4] = color[1], color[2], color[3], color[4] or 1
	return f
end

-- The cooldown's shade over the slot. opts (all optional):
--   color   { r, g, b, a } (the game's own dark)
--   square  the swipe's art (else a solid one)
-- A swipe texture can't be read back, so restoring sets the solid default.
function Slot.Swipe(cooldown, opts)
	opts = opts or {}
	local f = Shaded(cooldown, opts)
	f.ring, f.square = nil, opts.square
	Shade(cooldown, f)
end

-- A bezel: the cooldown swipes the slot frame's band alone, so the frame itself runs out round the icon
-- (for the time left, leave the cooldown unreversed). opts: color { r, g, b, a }.
function Slot.Ring(cooldown, opts)
	local f = Shaded(cooldown, opts or {})
	f.ring = true
	Shade(cooldown, f)
end

function Slot.Unswipe(cooldown)
	local f = shaded[cooldown]
	if not f then return end
	shaded[cooldown] = nil
	if f.ours then
		cooldown:SetSwipeTexture(SOLID, f[1], f[2], f[3], f[4])
		cooldown:SetTexCoordRange(CreateVector2D(0, 0), CreateVector2D(1, 1))
	end
end

-- Keeps the region's alpha. Only a slot's own pieces come here: what each was last given is kept on it,
-- and the same color isn't set twice.
local function Tinted(region, c)
	local r, g, b = c[1], c[2], c[3]
	if region.shyR == r and region.shyG == g and region.shyB == b then return end
	region.shyR, region.shyG, region.shyB = r, g, b
	local alpha = region:GetAlpha()
	region:SetVertexColor(r, g, b)
	region:SetAlpha(alpha)
end

-- A well's color (a tone of yours, or a color of its own) at its alpha, through the theme so a tone follows a gradient;
-- written only when it changes or something else faded it. (Its tint and its alpha are one value: the alpha rides on
-- the tint.)
local function Toned(region, c, a)
	if region.shyTone == c and region.shyA == a then
		local now = region:GetAlpha()
		if (issecretvalue(now) or math.abs(now - a) < 0.004)
			and (type(c) == "function" or (region.shyR == c[1] and region.shyG == c[2] and region.shyB == c[3])) then return end
	end
	region.shyTone, region.shyA = c, a
	if type(c) == "function" then
		region.shyR, region.shyG, region.shyB = c()
		Shy.Theme.Tint(region, c, a)
	else
		region.shyR, region.shyG, region.shyB = c[1], c[2], c[3]
		Shy.Theme.Tint(region, c[1], c[2], c[3], a)
	end
	region:SetAlpha(a)
end

local SlotMixin = {}
SlotMixin.__index = SlotMixin

-- The slot wears the finish (Slot.STYLES: the look's own, or the one picked). The mark and the steel colors
-- still go on the frame. The halo is light round the outside of the slot (its own piece, reaching Slot.HALO past
-- it, nothing over the picture), added to what is under it: on the slot's own layer when the finish has it at
-- rest, on the highlight layer when under the mouse alone. At rest it is a faint glow: a bar of icons stays calm.
local HALO_ALPHA, HALO_REST = 0.7, 0.32

local function Look()
	return Shy.Theme.Look()
end

local function StyleOf(slot)
	return slot.style or Slot.StyleFor(slot.lookFixed or Look(), slot.styleKey)
end

-- The frame's piece for the finish: nil for none.
local function FrameFor(slot, style)
	if style.piece == false then return nil end
	if slot.flat then return "flat" end
	return style.piece
end

-- A finish's color: a name in the theme's colors, your accent, or a color of its own. The accent comes in one shared
-- table filled in place, as Calm's: every user reads its numbers at once (Tinted, QUALITY.Frame) and keeps none.
local Hue
do
	local accentNow = {}
	function Hue(c)
		if c == "accent" then
			accentNow[1], accentNow[2], accentNow[3] = Shy.Theme.Accent()
			return accentNow
		end
		if type(c) == "function" then return c() end
		if type(c) == "string" then return C[c] end
		return c
	end
end

-- A glazed slot's well (opts.glazed) is as clear as the Background setting makes the pieces round it, never
-- clearer than GLAZE (UI.GROUND.glaze): an empty slot still reads on a clear piece.
local GLAZE = UI.GROUND.glaze

-- A frame wearing no mark carries no more color than the steel does (CALM: the most chroma it keeps, the steel's
-- share of your color at most), drawn toward its own grey: hues belong to the marks, so a plain item never reads as
-- a green, blue or gold one whatever your color or the finish.
local CALM = 0.16
local calm = {}
local function Calm(c)
	local r, g, b = c[1], c[2], c[3]
	local chroma = math.max(r, g, b) - math.min(r, g, b)
	if chroma <= CALM then return c end
	local y, k = 0.299 * r + 0.587 * g + 0.114 * b, CALM / chroma
	calm[1], calm[2], calm[3] = y + (r - y) * k, y + (g - y) * k, y + (b - y) * k
	return calm
end

-- An item's quality (slot:Quality). The picture is the star, so a quality is said at the slot's rim. From uncommon up
-- a finish that takes a color wears its own frame in the quality's color, and nothing is drawn over it (QUALITY.Way).
-- A finish in its own colors says it with a line of the color round the outer edge (the `quality` piece) with the
-- light it catches (`glint`, added, in a lighter tint), the frame inside it leaning to the quality's color a shade
-- deeper (tone, depth), and a soft light round the slot (the halo, in the color), stronger the rarer (bloom). A white item's
-- frame is the theme's steel a little under its full light (white: the share it keeps, so the frame stands back
-- from the picture); a grey one's that steel gone dull and dark (dull: the color it keeps; worn: how far it goes
-- to pewter). So a border says white, grey, green, blue in every look alike: an item's frame wears its
-- quality over steel whatever the finish wears empty (the Comic look's ink is black round an empty slot, light
-- round a white item). Every finish's frame takes it: a frame is art in one color (a finish drawn in several,
-- `own`, keeps them under the line). A print (flat) carries the color on its hairline.
local QUALITY = {
	glint = 0.55, light = 0.55, tone = 0.55, depth = 0.78, white = 0.8, dull = 0.5, worn = 0.9, pewter = { 0.15, 0.15, 0.17 },
	bloom = { 0.16, 0.30, 0.42, 0.55 },
	faint = 0.42, faintNew = 0.22,   -- a dimmed slot's pieces (slot:Dim)
	colors = {},                     -- quality -> { line = the color as worn, light = the glint's tint }
}

-- The game's color for a quality (the player's own, if they changed it) as the line wears it: its hue, its
-- strongest channel whole, so rare's deep blue reads on graphite. Nil for a quality with no color of its own.
function QUALITY.Jewel(quality)
	local data = ColorManager.GetColorDataForBagItemQuality(quality)
	if not data then return nil end
	local r, g, b = data.r, data.g, data.b
	local c = QUALITY.colors[quality]
	if not c then
		c = { line = {}, light = {} }
		QUALITY.colors[quality] = c
	end
	if c.r ~= r or c.g ~= g or c.b ~= b then
		c.r, c.g, c.b = r, g, b
		local most = math.max(r, g, b)
		local k = most > 0 and 1 / most or 1
		local line, light = c.line, c.light
		line[1], line[2], line[3] = r * k, g * k, b * k
		for i = 1, 3 do light[i] = line[i] + (1 - line[i]) * QUALITY.light end
	end
	return c
end

-- The frame's color under a quality: leaning to the line's color and deeper; (white) a white item's, the steel a
-- little under its light; or (neither: a grey item's) dull and dark.
function QUALITY.Frame(slot, base, line, white)
	local out = slot.toned or {}
	slot.toned = out
	if line then
		for i = 1, 3 do out[i] = (base[i] + (line[i] - base[i]) * QUALITY.tone) * QUALITY.depth end
	elseif white then
		for i = 1, 3 do out[i] = base[i] * QUALITY.white end
	else
		local y = 0.299 * base[1] + 0.587 * base[2] + 0.114 * base[3]
		for i = 1, 3 do
			local c = y + (base[i] - y) * QUALITY.dull
			out[i] = c + (QUALITY.pewter[i] - c) * QUALITY.worn
		end
	end
	return out
end

-- How a finish says an item's quality (its `quality` field): "frame", its own frame worn in the quality's color and
-- nothing over it; "edge", the line of the color at its edge with its light, the frame leaning to it. A finish drawn in
-- its own colors (`own`) or with no frame (`piece = false`) says it on the edge unless it says otherwise.
function QUALITY.Way(style)
	return style.quality or ((style.own or style.piece == false) and "edge" or "frame")
end
Slot.QualityWay = QUALITY.Way

-- The line and its glint, made when a slot first has a quality to show, and laid again with the slot.
function QUALITY.Lay(slot)
	if not slot.gem then
		slot.gem = slot.owner:CreateTexture(nil, "OVERLAY", nil, -8)
		slot.glint = slot.owner:CreateTexture(nil, "OVERLAY", nil, -7)
		slot.glint:SetBlendMode("ADD")
		slot[#slot + 1], slot[#slot + 2] = slot.gem, slot.glint
	end
	-- (On the game's item art: its white frame round the icon, as its IconBorder is.)
	local art = slot.gameArt
	if art and art.kind == "item" then
		GAME.Over(slot.gem, art.border, slot.to, slot.x, slot.y)
		return
	end
	Lay(slot.gem, "quality", slot.to, slot.x, slot.y)
	Lay(slot.glint, "glint", slot.to, slot.x, slot.y)
end

-- The mark color goes on a piece of its own when the finish has one (an inked slot's tone, a fine-lined finish's band;
-- slot.lip wears it), else on the frame.
-- Greyed or not (the game's art, worn in a color): set only when it changes.
local function Grey(region, on)
	on = on and true or false
	if region.shyGrey == on then return end
	region.shyGrey = on
	region:SetDesaturated(on)
end
-- Shown or not, set only when it changes. Only the slot and its kit show and hide these pieces (a kit's own show and
-- hide forget what was set: Own, LetGo).
local function Shown(region, on)
	on = on and true or false
	if region.shyShown == on then return end
	region.shyShown = on
	region:SetShown(on)
end
-- The halo is made with the slot, hidden, so it draws under whatever else stands on its sublevel (a button's light
-- shares it), as it always has; it is laid the first time it shows.
local function LayHalo(slot)
	slot.haloLaid = true
	local reach = Slot.HALO * slot.size / Slot.SIZE
	Lay(slot.halo, "halo", slot.to, slot.x - reach, slot.y - reach)
end
-- A piece only some states show (a mark's lip, the new line), made and laid the first time one asks for it. Nothing
-- else on the button shares their sublevels. (Our own texture on the button: made the same in a fight.)
local LATE_PIECES = { lip = { "OVERLAY", -8 }, new = { "OVERLAY", -7 } }
local function SlotPiece(slot, name)
	local t = rawget(slot, name)
	if t then return t end
	local p = LATE_PIECES[name]
	t = slot.owner:CreateTexture(nil, p[1], nil, p[2])
	slot[#slot + 1], slot[name] = t, t
	Skin.Claim(t)
	laid[t] = { clean = true }
	t.shyShown = true   -- (made shown)
	if name == "new" then
		Lay(t, "new", slot.to, slot.x, slot.y)
		if slot.dim then t:SetAlpha(QUALITY.faintNew) end
	else
		if slot.markPiece then Lay(t, slot.markPiece, slot.to, slot.x, slot.y) end
		if slot.dim then t:SetAlpha(QUALITY.faint) end
	end
	return t
end
-- Made hidden ahead of a piece on its layer that must draw over it, as it always has (the frame's second layer over
-- the lip, the quality's glint over the new line).
local function Under(slot, name)
	if not rawget(slot, name) then Shown(SlotPiece(slot, name), false) end
end
-- (Asked for from outside before any state showed it: made then, hidden, so slot.lip and .new are always there.)
SlotMixin.__index = function(slot, key)
	local v = SlotMixin[key]
	if v ~= nil or not LATE_PIECES[key] or not rawget(slot, "owner") then return v end
	Under(slot, key)
	return rawget(slot, key)
end

-- A well's second layer, made the first time a slot wears a well of two materials. It follows the well: shown, hidden
-- and faded with it, by whoever does so. It goes by what each call said, never by reading the well back: on an aura's
-- button in a fight the well's state reads secret, and a secret can't say whether to show.
local function KeyFollows(well, shown, alpha)
	local slot = heldBy[well]
	local key = slot and slot.wellKey
	if not key then return end
	if shown ~= nil then slot.wellShown = shown end
	-- (Its showing is set only when it changes: only this shows and hides it.)
	Shown(key, slot.keyed == true and slot.wellShown ~= false)
	if alpha ~= nil then key:SetAlpha(alpha) end   -- (a secret alpha may be handed on)
end
local FOLLOWS = {
	Show = function(well) KeyFollows(well, true) end,
	Hide = function(well) KeyFollows(well, false) end,
	SetShown = function(well, shown)
		if issecretvalue(shown) then return end
		KeyFollows(well, shown and true or false)
	end,
	SetAlpha = function(well, alpha) KeyFollows(well, nil, alpha) end,
}
for method, fn in pairs(FOLLOWS) do FOLLOWS[method] = Shy.Clocked("slot: a well's second layer", fn) end
local function WellKey(slot)
	local key = slot.wellKey
	if key then return key end
	key = slot.owner:CreateTexture(nil, "BACKGROUND", nil, -7)
	slot.wellKey = key
	key:SetAlpha(slot.well:GetAlpha())
	local shown = slot.well:IsShown()
	if not issecretvalue(shown) then slot.wellShown = shown end
	for method, fn in pairs(FOLLOWS) do hooksecurefunc(slot.well, method, fn) end
	return key
end

-- A frame's second layer, made the first time a slot wears a finish of two layers (over the frame). Colors shows it.
local function FrameKey(slot)
	local key = slot.frameKey
	if key then return key end
	Under(slot, "lip")
	key = slot.owner:CreateTexture(nil, "OVERLAY", nil, -8)
	slot.frameKey = key
	return key
end

local function Colors(slot, tones)
	local mark, off = slot.mark, slot.off or slot.hidden
	local style = StyleOf(slot)
	-- (The game's art, a frame or a well, wears the theme's metal: Slot.GameMetal.)
	local gameArt = (UI.LookGameArt and UI.LookGameArt()) or false
	local metal, grey = Slot.GameMetal(slot.bag and "bag" or nil, gameArt)
	local _, wellGrey = Slot.GameMetal("well", gameArt)
	-- A mark speaks first; a quality only on a slot that shows its frame.
	local quality = not mark and not slot.bare and not off and slot.quality or nil
	local jewel = quality and quality > Enum.ItemQuality.Common and QUALITY.Jewel(quality) or nil
	-- (A finish that takes a color wears the quality on its frame alone; one in its own colors on a line at its edge.)
	local edged = QUALITY.Way(style) == "edge"
	local lined = jewel ~= nil and not slot.flat and edged
	-- (The game's item art: its quality is the white frame round the icon in the game's color for it, nothing else.)
	local itemArt = slot.gameArt ~= nil and slot.gameArt.kind == "item"
	if itemArt then
		local c = quality and not slot.empty and GAME.QualityColor(quality) or nil
		if c then
			local rgb = slot.gameQuality or {}
			slot.gameQuality = rgb
			rgb[1], rgb[2], rgb[3] = c.r, c.g, c.b
		end
		jewel, lined = nil, c ~= nil
	end
	local lipped = mark ~= nil and slot.markPiece ~= nil
	-- The look's well in its own color; a color the caller asked for lifted as the art's body asks (the body where
	-- that color would be); with no well of the look's, the finish's or the theme's.
	local ground = slot.ground and GROUNDS[slot.ground]
	local gameWell = ground ~= nil and ground.game == true
	-- (The game's slot, empty or holding something: its own art for each.)
	if gameWell and slot.wellArt ~= GameWell(slot) then LayGameWell(slot) end
	-- (A well is a tone of your color, following a gradient where it stands; one in a color asked for, a special bag's,
	-- keeps that.) As opaque as the Icon wells setting asks (Slot.WellArt), a glazed one as clear as the Background
	-- makes it: the alpha rides on the tint.
	local alpha = (slot.glazed and GLAZE + (1 - GLAZE) * UI.GroundAlpha(not slot.lookFixed and slot.look or nil) or 1) * Slot.WellArt()
	local well, keyFill = slot.fill, nil
	-- (The game's own art as the client draws it, when "The game's" is picked by name: whole, in no color of ours. Worn
	-- by look it wears the look's metal.)
	-- (A slot of your bags wears it as the game's bags do in their own look: untinted.)
	local untouched = gameWell and ground.native and (slot.untouched or slot.bag or Slot.Ground() == "native")
	if untouched then
		well, alpha = WHITE, 1
	elseif well then
		if type(well) == "function" then well = well() end
		if ground and ground.fillKey then
			-- (A well whose color is its light: the color asked for lights it, raised to WELL.fillLight at its
			-- brightest, and its glass keeps its own.)
			local k = WELL.fillLight / math.max(well[1], well[2], well[3], 1e-3)
			slot.keyFill = slot.keyFill or {}
			slot.keyFill[1], slot.keyFill[2], slot.keyFill[3] = math.min(1, well[1] * k), math.min(1, well[2] * k), math.min(1, well[3] * k)
			keyFill, well = slot.keyFill, ground.color
		elseif ground then
			local k = 1 / ground.body
			slot.lifted = slot.lifted or {}
			slot.lifted[1], slot.lifted[2], slot.lifted[3] = math.min(1, well[1] * k), math.min(1, well[2] * k), math.min(1, well[3] * k)
			well = slot.lifted
		end
	elseif gameWell then
		well = WELL.game
	elseif ground then
		well = ground.color
	elseif style.well == SLAB_WELL then
		well = WELL.slab
	else
		well = style.well or WELL.plain
	end
	Toned(slot.well, well, alpha)
	Grey(slot.well, gameWell and not untouched and (wellGrey or slot.fill ~= nil))
	-- A well of two materials: its second layer in its own color over the first, unless the well wears one asked for
	-- (a well whose color is its light wears it there). (It is shown with the well: WellKey; faded with it here.)
	if slot.wellKey then
		if gameWell and ground.native and slot.button and not slot.row then
			-- (The game's slot art over its background, in the same color.)
			slot.keyed = true
			Toned(slot.wellKey, well, alpha)
			Grey(slot.wellKey, not untouched and (wellGrey or slot.fill ~= nil))
		else
			slot.keyed = ground ~= nil and ground.key ~= nil and (not slot.fill or keyFill ~= nil)
			if slot.keyed then Toned(slot.wellKey, keyFill or ground.key, alpha) end
			Grey(slot.wellKey, false)
		end
	end
	-- An empty slot of your bags, in any look: its bag's icon greyed over the well, as the game's combined bags show it,
	-- and lit in your accent, as faint as the game has it (EMPTY_BAG_SLOT_EFFECT_COLOR's alpha; BAG_ICON's while that
	-- can't be read).
	local bagIcon = slot.bagIcon
	if bagIcon then
		local show = slot.bag and slot.empty and slot.bagFile ~= nil and not off and GAME.Pictures(slot.look)
		if show then
			local c = rawget(_G, "EMPTY_BAG_SLOT_EFFECT_COLOR")
			local alpha = c and c.GetRGBA and select(4, c:GetRGBA()) or BAG_ICON[4]
			local r, g, b = Shy.Theme.Accent()
			-- (The game's own item art: its own color for it.)
			if itemArt and c and c.GetRGBA then r, g, b, alpha = c:GetRGBA() end
			bagIcon:SetVertexColor(r, g, b, alpha)
		end
		Shown(bagIcon, show)
	end
	local frame =(mark and not lipped and mark) or slot.steel
	-- (The game's own art picked by name, as the client draws it: in no color of ours, a mark's alone.)
	if slot.untouched and not (mark and not lipped) then frame = WHITE end
	-- (A bag slot's steel is the game's metal, never your color: in it a plain item would read as another quality.)
	local bagSteel = slot.bag and Shy.UI.NativeGameMetal and Shy.UI.NativeGameMetal() or nil
	if not frame then
		local worn = (bagSteel and style.color == "metal") and bagSteel or Hue(style.color)
		frame = style.game and metal or Calm((slot.empty and Hue(style.empty)) or worn)
		if quality ~= nil and not slot.empty and not itemArt then
			-- A slot holding an item says its quality on its frame, in every finish alike: the frame wears the theme's
			-- steel (a white item's: a little under its light), that steel dull and dark (a grey one's) or leaning to the quality's color,
			-- whatever color the finish wears empty (the ink's black, a look's own color). A finish drawn in several
			-- colors keeps them, dulled for a grey item.
			local steel = style.own and frame or bagSteel or C.metal
			if jewel and (slot.flat or not edged) then
				frame = jewel.line
			elseif jewel and not style.own then
				frame = QUALITY.Frame(slot, steel, jewel.line)
			elseif quality == Enum.ItemQuality.Poor then
				frame = QUALITY.Frame(slot, steel)
			elseif style.own then
				frame = steel
			else
				frame = QUALITY.Frame(slot, steel, nil, true)
			end
		end
	end
	Tinted(slot.frame, frame)
	-- (The game's frame greyed for silver or steel, and for any color it wears: a mark's, a quality's.)
	Grey(slot.frame, style.game and frame ~= WHITE and (grey or frame ~= metal))
	-- A frame of two layers: its second in its own color (dimmer round an empty slot), unless the frame wears one asked
	-- for.
	local frameKey = slot.frameKey
	if frameKey then
		local keyed = slot.frameKeyed and not slot.steel and not off and not slot.bare
		if keyed and style.frameTone then
			-- (A tone of your color, worn through the theme: it follows a gradient where the slot stands.)
			Toned(frameKey, style.frameTone, (slot.empty and VINED_IDLE[1] or 1) * (slot.dim and QUALITY.faint or 1))
		elseif keyed then
			local c, k = style.frameKey(), slot.empty and VINED_IDLE[1] or 1
			local tint = slot.keyTint or {}
			slot.keyTint = tint
			tint[1], tint[2], tint[3] = c[1] * k, c[2] * k, c[3] * k
			Tinted(frameKey, tint)
			frameKey:SetAlpha(slot.dim and QUALITY.faint or 1)
		end
		Shown(frameKey, keyed)
	end
	-- (The game's mouseover is its own art, untinted.)
	Tinted(slot.hover, slot.gameArt and WHITE or C.hover)
	-- (The lip and the new line are made the first time a slot shows them.)
	local lip, new = not off and lipped and not slot.bare, not off and slot.fresh == true
	local hasLip, hasNew = rawget(slot, "lip"), rawget(slot, "new")
	if new or hasNew then hasNew = SlotPiece(slot, "new") Tinted(hasNew, UI.colors.hot) end
	if lipped and (lip or hasLip) then hasLip = SlotPiece(slot, "lip") Tinted(hasLip, mark) end
	-- (Colors alone, as an accent changes: what shows stays as it is.)
	if not tones then
		slot.well:SetShown(not off and slot.showWell)
		if slot.wellKey then KeyFollows(slot.well) end
		Shown(slot.frame, not off and not slot.bare and style.piece ~= false)
		Shown(slot.hover, not off and slot.showHover)
		if hasLip then Shown(hasLip, lip) end
		if hasNew then Shown(hasNew, new) end
	end
	-- The quality's line and the light on it.
	local lit = lined
	if lit and not slot.gem then
		Under(slot, "new")
		QUALITY.Lay(slot)
	end
	if slot.gem then
		if lit and itemArt then
			Tinted(slot.gem, slot.gameQuality)
			slot.gem:SetAlpha(slot.dim and QUALITY.faint or 1)
		elseif lit then
			Tinted(slot.gem, jewel.line)
			Tinted(slot.glint, jewel.light)
			slot.gem:SetAlpha(slot.dim and QUALITY.faint or 1)
			slot.glint:SetAlpha(slot.dim and 0 or QUALITY.glint)
		end
		Shown(slot.gem, lined)
		Shown(slot.glint, lit and not itemArt)
	end
	-- The halo: the finish's, in your color; a quality's light round the slot comes before it, in the quality's.
	local bloom = lit and not itemArt and not slot.dim and QUALITY.bloom[math.min(quality - Enum.ItemQuality.Common, #QUALITY.bloom)] or nil
	local halo = style.halo
	-- (Your color worn through the theme, so it follows a gradient where the slot stands. A quality's is its own, and so
	-- is a color asked for the slot: a herb bag's slot glows green.)
	local haloShown = not off and not slot.bare and (bloom ~= nil or (halo ~= nil and (halo ~= "hover" or slot.showHover)))
	if haloShown or slot.haloLaid then
		local t = slot.halo
		if not slot.haloLaid then LayHalo(slot) end
		Toned(t, bloom and jewel.line or slot.steel or Shy.Theme.Accent, bloom or (halo == "rest" and HALO_REST) or HALO_ALPHA)
		local high = halo == "hover" and not bloom
		if slot.haloHigh ~= high then
			slot.haloHigh = high
			if high then t:SetDrawLayer("HIGHLIGHT", 1) else t:SetDrawLayer("ARTWORK", 6) end
		end
		Shown(t, haloShown)
	else
		Shown(slot.halo, false)
	end
	-- The drop tab (slot:Drop): the mark's color, else your accent; lit, a step toward white.
	local tab = slot.dropTab
	if tab then
		local show = slot.drops == true and not off and not slot.bare
		if show then
			local r, g, b
			if mark then r, g, b = mark[1], mark[2], mark[3] else r, g, b = Shy.Theme.Accent() end
			if slot.dropLit then
				local k = Slot.DROP_LIT
				r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
			end
			tab:SetVertexColor(r, g, b)
			tab:SetAlpha(slot.dim and QUALITY.faint or 1)
		end
		Shown(tab, show)
	end
end

-- Its text the size a slot this wide gives a count (Slot.CountSize), smaller where the digits it says wouldn't fit
-- inside its face (two always fit); its figures a pixel clear of the frame's inner face, in from the bottom right
-- (Slot.SeatNumber).
local COUNTED = setmetatable({}, { __mode = "k" })   -- font string -> the slot it counts for
local function PlaceCount(slot)
	local count, size = slot.count, slot.size
	if not count then return end
	local digits = slot.countDigits or Slot.COUNT_DIGITS
	if slot.countFor ~= size or slot.countFitted ~= digits or slot.countSlim ~= slot.slim then
		slot.countFor, slot.countFitted, slot.countSlim = size, digits, slot.slim
		slot.countSize = Slot.NumberSize(size - 2 * Slot.Face(size, slot.slim), ("9"):rep(digits), Slot.CountSize(size))
		count:SetFont(Shy.FONT_NUMBER, slot.countSize, "OUTLINE")
	end
	local per = Shy.Per(slot.to) or Shy.Per(UIParent)
	local face = Slot.Face(size, slot.slim) + (per and 1 / per or 1)
	Slot.SeatNumber(count, slot.to, "BOTTOMRIGHT", slot.x + face, slot.countSize, nil, slot.y + face)
end

local function Digits(fs)
	local said = fs:GetText()
	if type(said) ~= "string" or issecretvalue(said) then return Slot.COUNT_DIGITS end
	return math.min(Slot.COUNT_MOST, math.max(Slot.COUNT_DIGITS, #said))
end

-- Its words changed: fitted again only when they say more or fewer digits than it was fitted for.
local function Recount(fs)
	local slot = COUNTED[fs]
	if not (slot and slot.count == fs) then return end
	local digits = Digits(fs)
	if digits == slot.countDigits then return end
	slot.countDigits = digits
	PlaceCount(slot)
end

-- The finish a slot wears in a look: its own; for a button of ours the look's button finish where it has one (its
-- buttonSlot: the look's own art for its buttons, whatever finish the rest wear), for a slot of your bags its bag
-- finish (bagSlot) the same way, else the buttons'; a bag's button (`kin`) the buttons' too; else the one picked or the
-- look's. So every button on the screen and every slot of your bags wear one finish.
-- "The game's" picked by name wins over a look's button finish. Returns the style, the game's art when that finish is
-- the game's own (an action button's on a button of ours, an item button's on any other slot; nil for a print), and
-- whether that art is shown untouched (picked by name: in no color of the look's).
function GAME.StyleOf(slot, look)
	local key = slot.styleKey
	local picked = key == "native" or (not key and Slot.Style() == "native")
	if not key and not picked then
		if slot.bag then key = GAME.BAG_BY_LOOK[look] end
		if not key and (slot.button or slot.bag or slot.kin) then key = BUTTON_BY_LOOK[look] end
	end
	local style = Slot.StyleFor(look, key)
	local art = not slot.flat and (slot.button and style.atlas or style.item) or nil
	-- (A button on a bar with no bar art wears the game's add-row frame.)
	if art == GAME.atlas and slot.row then art = GAME.row end
	return style, art, art ~= nil and picked
end

-- The game's item frame as its template lays it: on the slot's middle, frameK times its size, frameY of it low.
function GAME.Item(texture, file, to, size, art)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	texture:SetTexture(file)
	texture:SetTexCoord(0, 1, 0, 1)
	if not to then return end
	texture:ClearAllPoints()
	texture:SetPoint("CENTER", to, "CENTER", 0, -size * art.frameY)
	texture:SetSize(size * art.frameK, size * art.frameK)
end
-- A file of the game's over the slot whole (inset x, y): an item button's pushed art, its light, its quality frame.
function GAME.Over(texture, file, to, x, y)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	texture:SetTexture(file)
	texture:SetTexCoord(0, 1, 0, 1)
	if not to then return end
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	texture:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end
-- The game's color for an item's quality round its button (its bag colors; none for a poor item's).
function GAME.QualityColor(quality)
	local manager = rawget(_G, "ColorManager")
	local color = manager and manager.GetColorDataForBagItemQuality and manager.GetColorDataForBagItemQuality(quality)
	if not color then
		local colors = rawget(_G, "BAG_ITEM_QUALITY_COLORS")
		color = colors and colors[quality]
	end
	return color
end
-- The mask a look's item button wears (its `slotMask`, a file), over the slot whole: on the slot's frame and on the
-- icon it was told (slot:Icon), while the slot wears that button's art. Off with the art.
function GAME.IconMask(slot, to, x, y)
	local art = slot.gameArt
	local file = art and art.kind == "item" and Shy.UI.LookSays("slotMask", slot.look) or nil
	local mask = slot.iconMask
	if not file then
		if slot.masked then
			slot.frame:RemoveMaskTexture(mask)
			if slot.maskedIcon then slot.maskedIcon:RemoveMaskTexture(mask) end
			Shy.Load.Unmask(mask)
			slot.masked, slot.maskedIcon = nil, nil
		end
		return
	end
	if not mask then
		mask = slot.owner:CreateMaskTexture()
		slot.iconMask = mask
	end
	if slot.masked ~= file then
		Shy.Load.Mask(mask, file, "CLAMPTOBLACKADDITIVE")
		if not slot.masked then slot.frame:AddMaskTexture(mask) end
		slot.masked = file
	end
	Over(mask, to, x, y)
	local icon = slot.icon
	if slot.maskedIcon ~= icon then
		if slot.maskedIcon then slot.maskedIcon:RemoveMaskTexture(mask) end
		if icon then icon:AddMaskTexture(mask) end
		slot.maskedIcon = icon
	end
end

-- `look`: the one it wears, when the caller has it.
local function Dress(slot, look)
	slot.owesDress = nil
	local to, x, y, size = slot.to, slot.x, slot.y, slot.size
	look = look or slot.lookFixed or Look()
	local style, gameArt, untouched = GAME.StyleOf(slot, look)
	slot.look, slot.style = look, style
	-- The game's own button art (a finish with an atlas): its frame and lights laid as its template lays them.
	slot.gameArt, slot.untouched = gameArt, untouched or nil
	local wasGame = GAME.on[to]
	GAME.on[to] = gameArt and slot or nil
	-- The well: the one picked or the look's own, in the slot's hand, else the plain one; the game's for what it holds.
	-- (The game's action button art is a frame and a slot together: its own well under it. The game's item art takes
	-- its own well unless another is picked.)
	if gameArt and (gameArt.kind == "action" or Slot.Ground() == "auto") then
		slot.ground = "native"
	else
		slot.ground = Slot.GroundFor(look)
	end
	local ground = slot.ground and GROUNDS[slot.ground]
	-- (Its wells belong to the bar it stands in: watched with it in a gradient, and along it.)
	local bar = slot.owner:GetParent()
	if issecretvalue(bar) then bar = nil end
	Shy.Theme.Along(slot.well, bar)
	if ground and ground.game then
		LayGameWell(slot, to, x, y)
		-- (The game's action button: its slot art over its background, both under the icon; on a bar with no bar art,
		-- its background alone.)
		if ground.native and slot.button and not slot.row then
			GameLay(WellKey(slot), GAME.atlas.slot, to, x, y, look)
			GAME.Blend(slot.wellKey, "BLEND")
		end
	else
		slot.wellArt = nil
		local hand = ground and (slot.hand - 1) % ground.hands + 1
		Lay(slot.well, ground and GroundPiece(slot.ground, hand) or "well", to, x, y)
		if ground and ground.key then
			Lay(WellKey(slot), GroundPiece(slot.ground, hand, true), to, x, y)
			GAME.Blend(slot.wellKey, ground.added and "ADD" or "BLEND")
		end
	end
	if slot.wellKey then Shy.Theme.Along(slot.wellKey, bar) end
	local piece = FrameFor(slot, style)
	if piece and gameArt and gameArt.kind == "item" then
		GAME.Item(slot.frame, gameArt.frame, to, size, gameArt)
	elseif piece and gameArt then
		GAME.Piece(slot.frame, gameArt, "frame", to, x, y, size, look)
	elseif piece == GAME.frame and slot.bag then
		-- (A bag's: the white frame the game colors by quality, a file and not an atlas, over the slot whole.)
		laid[slot.frame] = nil
		slot.frame:ClearTextureSlice()
		slot.frame:SetTexture(GAME.bagFrame)
		slot.frame:SetTexCoord(0, 1, 0, 1)
		Over(slot.frame, to, x, y)
	elseif piece then
		Lay(slot.frame, piece, to, x, y)
	end
	GAME.IconMask(slot, to, x, y)
	slot.frameKeyed = piece ~= nil and piece == style.piece and (style.frameKey ~= nil or style.frameTone ~= nil)
	if slot.frameKeyed then
		Lay(FrameKey(slot), piece .. "Key", to, x, y)
		-- (Light in your color, as its well's is: added, and watched with the bar in a gradient.)
		GAME.Blend(slot.frameKey, style.added and "ADD" or "BLEND")
		Shy.Theme.Along(slot.frameKey, bar)
	end
	local new, lip = rawget(slot, "new"), rawget(slot, "lip")
	if new then Lay(new, "new", to, x, y) end
	-- (An item button's light is added, as its template has it.)
	if gameArt and gameArt.kind == "item" then
		GAME.Over(slot.hover, gameArt.lit, to, x, y)
	elseif gameArt then
		GAME.Top(slot.hover, gameArt.lit, to, x, y, size, gameArt.wide, look)
	else
		Lay(slot.hover, "glow", to, x, y)
	end
	GAME.Blend(slot.hover, gameArt and gameArt.kind == "item" and "ADD" or "BLEND")
	-- (What follows it over the region wears the game's lights while the slot wears the game's art, ours else.)
	if (gameArt or wasGame) and followingOn[to] then
		for texture, f in pairs(followingOn[to]) do LayFollower(texture, f) end
	end
	if slot.haloLaid then LayHalo(slot) end
	-- The piece a mark goes on, when not the frame: the finish's own (under Blizzard's overlays).
	slot.markPiece = MarkPiece(style, slot.flat)
	if slot.markPiece and lip then Lay(lip, slot.markPiece, to, x, y) end
	if slot.gem then QUALITY.Lay(slot) end
	if slot.dropTab then Lay(slot.dropTab, "drop", to, x, y) end
	PlaceCount(slot)
	Colors(slot)
end

--   local slot = Shy.Slot.New(owner, opts)
-- Textures only, so a protected Blizzard button is a safe owner. opts (all optional; slot:Set takes the same):
--   to           region to cover instead of the owner (an icon inside a bigger button)
--   x, y         inset
--   size         its width in units (else measured from the region): how far its halo reaches, its count's size
--   flat         hairline frame, for display-only slots
--   well, hover  false for none
--   color        frame color override
--   fill         well color
--   style        a finish of its own (a key of Slot.STYLES) whatever the look's
--   button       an action button of ours: the look's button finish where it has one (its buttonSlot)
--   row          (with button) on a bar with no bar art: where it wears the game's button art, the game's add-row
--                frame over its slot background alone, as the game's template has it on such a bar
--   kin          not an action button, but wears the buttons' finish (a bag's button)
--   glazed     the well as clear as the Background setting makes the pieces round it (a slot on a piece that
--                follows that setting: the bags), never clearer than GLAZE
--   slim         its frame Slot.SLIM times thinner, for buttons standing close (the game's own bar layouts); art
--                following it (Slot.Follow on the same region) wears the slim set too
-- The hand a new slot's well is drawn in: a sequence that wanders (Park and Miller's), so neighbours made one after
-- another in a grid don't fall into a pattern.
local HANDS = { seed = 20261108, a = 16807, m = 2147483647, of = 6 }
local function NextHand()
	HANDS.seed = HANDS.seed * HANDS.a % HANDS.m
	return HANDS.seed % HANDS.of + 1
end

-- Its pieces made, not yet dressed (Kit:Tile shows them all first, then dresses it once).
-- name, layer, sublevel, and whether Lay lays its art (a texture made now holds no slices and its whole art: the first
-- lay sets neither). The frame above the icon, below Blizzard's own overlays (quality, equipped, new).
-- The halo made hidden and laid as it first shows (LayHalo); a lip and the new line made as a state first shows them
-- (SlotPiece).
local PIECES = { { "well", "BACKGROUND", -8 }, { "frame", "ARTWORK", 7, true }, { "hover", "HIGHLIGHT", 0, true },
	{ "halo", "ARTWORK", 6, true } }
local function Made(owner)
	local slot = setmetatable({ owner = owner, hand = NextHand() }, SlotMixin)
	for i, p in ipairs(PIECES) do
		local t = owner:CreateTexture(nil, p[2], nil, p[3])
		slot[i] = t   -- array part: a kit shows and hides the pieces through it
		slot[p[1]] = t
		t.shyShown = true   -- (made shown)
		if p[4] then laid[t] = { clean = true } end
	end
	GAME.Blend(slot.hover, "BLEND")
	local halo = slot.halo
	halo:SetBlendMode("ADD")
	halo:Hide()
	halo.shyShown = false
	slots[slot] = true
	heldBy[slot.well] = slot
	return slot
end

function Slot.New(owner, opts)
	local slot = Made(owner)
	slot:Set(opts)
	return slot
end

-- Set again as it stands (the skins set every slot again on each update of the game's buttons), it lays
-- nothing out again.
function SlotMixin:Set(opts)
	opts = opts or NO_OPTS
	local to, x, y = opts.to or self.owner, opts.x or 0, opts.y or 0
	local flat = opts.flat and true or false
	-- Its width: the size it was told, else measured.
	local size = SizeOf(to, x, opts.size)
	local showWell, showHover = opts.well ~= false, opts.hover ~= false
	local look = opts.look or Look()
	local glazed = opts.glazed and true or false
	local bag = opts.bag and true or false
	local slim = opts.slim and true or nil
	local button = opts.button and true or nil
	local row = button and opts.row and true or nil
	local kin = opts.kin and true or nil
	local same =self.dressed and not self.off and self.look == look and self.to == to and self.x == x and self.y == y
		and self.flat == flat and self.size == size and self.showWell == showWell and self.showHover == showHover
		and self.steel == opts.color and self.fill == opts.fill
		and self.lookFixed == opts.look and self.styleKey == opts.style and self.glazed == glazed and (self.bag or false) == bag
		and self.slim == slim and self.button == button and self.row == row and self.kin == kin
	if same then return end
	-- (Slim or not, the art following it over the region goes with it.)
	local thinned = SLIM.on[to] ~= slim
	if self.to and self.to ~= to and SLIM.on[self.to] then SLIM.on[self.to] = nil end
	SLIM.on[to], self.slim = slim, slim
	if thinned and followingOn[to] then
		for texture, f in pairs(followingOn[to]) do pcall(LayFollower, texture, f) end
	end
	self.to, self.x, self.y, self.flat, self.size, self.glazed = to, x, y, flat, size, glazed
	self.bag = bag or nil   -- (a slot of your bags: the game's bags' own art in Forever's well and frame)
	self.button = button   -- (an action button of ours: the look's button finish, its `buttonSlot`)
	self.row = row         -- (on a bar with no bar art: the game's add-row art, GAME.row)
	self.kin = kin         -- (not a button, but wears the buttons' finish: a bag's button)
	self.showWell, self.showHover = showWell, showHover
	self.steel, self.fill = opts.color, opts.fill
	self.lookFixed, self.styleKey = opts.look, opts.style
	self.off = false
	Dress(self, look)
	self.dressed = true
end

-- The game's button art the slot wears in the look worn now (GAME.atlas: its pieces by name), nil while it wears
-- another finish. (Asked of the look, so it holds while a slot out of sight still owes its dress.) Its owner colors
-- its own lights by it: the game's are its own art, untinted.
function SlotMixin:GameArt()
	local _, art = GAME.StyleOf(self, self.lookFixed or Look())
	return art
end

-- The game's main bar art (GAME.bar) where a look's action buttons wear the game's own (`look`: the one worn now);
-- nil else.
GAME.button = { button = true }
function Slot.GameBar(look)
	local _, art = GAME.StyleOf(GAME.button, look or Look())
	return art and GAME.bar or nil
end
-- Whether the game's main bar hides its art, and whether the layout in use is one of the game's (with the console here;
-- without it, every layout is).
function Slot.GameWay()
	local main = rawget(_G, "MainActionBar")
	local hidden = main and rawget(main, "hideBarArt")
	if issecretvalue(hidden) then hidden = false end
	local console = Shy.Console
	return hidden and true or false, not console.Present() or console.GameLayout() == true
end
-- The game's bar frames in the look's metal. (Without the skin, or in "The game's" frames picked by name: as the client
-- draws them.)
function Slot.BarMetal(texture)
	local color, grey = Slot.GameMetal()
	if not Shy.addons.Skin or Slot.Style() == "native" then color, grey = WHITE, false end
	texture:SetDesaturated(grey)
	texture:SetVertexColor(color[1], color[2], color[3])
end
-- A look's own bar frame (`own`: its piece, with its margins), cut in nine from x0, y0 to x1, y1 off the corners of
-- `to`. The corners keep their size, times k; the sides and the middle stretch. `nine`: a list to keep the textures in,
-- made on `frame` the first time.
GAME.nine = { xs = { {}, {}, {}, {} }, ys = { {}, {}, {}, {} }, us = {}, vs = {} }
function Slot.BarNine(nine, frame, to, own, x0, y0, x1, y1, k)
	for i = #nine + 1, 9 do nine[i] = frame:CreateTexture(nil, "BACKGROUND", nil, -3) end
	local s, xs, ys, us, vs = own.slice, GAME.nine.xs, GAME.nine.ys, GAME.nine.us, GAME.nine.vs
	local u0, u1, v0, v1 = own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord
	us[1], us[2], us[3], us[4] = u0, u0 + (u1 - u0) * s[1] / own.width, u1 - (u1 - u0) * s[3] / own.width, u1
	vs[1], vs[2], vs[3], vs[4] = v0, v0 + (v1 - v0) * s[2] / own.height, v1 - (v1 - v0) * s[4] / own.height, v1
	xs[1][1], xs[1][2], xs[2][1], xs[2][2] = "LEFT", x0, "LEFT", x0 + s[1] * k
	xs[3][1], xs[3][2], xs[4][1], xs[4][2] = "RIGHT", x1 - s[3] * k, "RIGHT", x1
	ys[1][1], ys[1][2], ys[2][1], ys[2][2] = "TOP", y0, "TOP", y0 - s[2] * k
	ys[3][1], ys[3][2], ys[4][1], ys[4][2] = "BOTTOM", y1 + s[4] * k, "BOTTOM", y1
	for i, t in ipairs(nine) do
		local row, col = math.floor((i - 1) / 3) + 1, (i - 1) % 3 + 1
		t:SetTexture(own.file)
		t:SetTexCoord(us[col], us[col + 1], vs[row], vs[row + 1])
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", to, ys[row][1] .. xs[col][1], xs[col][2], ys[row][2])
		t:SetPoint("BOTTOMRIGHT", to, ys[row + 1][1] .. xs[col + 1][1], xs[col + 1][2], ys[row + 1][2])
		Slot.BarMetal(t)
		t:Show()
	end
end

-- The bag a slot of your bags is in, by its icon (a file id or path; nil for none): an empty one shows it greyed and lit
-- in your accent, in any look, as the game's own combined bags show it.
function SlotMixin:BagIcon(file)
	if self.bagFile == file then return end
	self.bagFile = file
	if file and not self.bagIcon then
		local t = self.owner:CreateTexture(nil, "BACKGROUND", nil, -6)   -- (over the well and its second layer, under the icon)
		t:SetPoint("TOPLEFT", self.to or self.owner, "TOPLEFT", 3, -3)
		t:SetPoint("BOTTOMRIGHT", self.to or self.owner, "BOTTOMRIGHT", -3, 3)
		t:SetDesaturated(true)
		self.bagIcon = t
	end
	if self.bagIcon and file then self.bagIcon:SetTexture(file) end
	Colors(self)
end

-- The icon it frames, a texture of the caller's own: it wears the mask the look's item button puts on its icon.
function SlotMixin:Icon(texture)
	if self.icon == texture then return end
	self.icon = texture
	if self.dressed and not self.owesDress then GAME.IconMask(self, self.to, self.x, self.y) end
end

function SlotMixin:Mark(r, g, b)
	local mark = self.mark
	if r == nil then
		if mark == nil then return end
		self.mark = nil
	elseif mark and mark[1] == r and mark[2] == g and mark[3] == b then
		return
	elseif mark then
		mark[1], mark[2], mark[3] = r, g, b   -- its own list, written in place
	else
		self.mark = { r, g, b }
	end
	Colors(self)
end

-- An item's quality (Enum.ItemQuality), or nil for none: see QUALITY. A value the game keeps back says nothing.
function SlotMixin:Quality(quality)
	if quality ~= nil and (issecretvalue(quality) or type(quality) ~= "number") then quality = nil end
	if self.quality == quality then return end
	self.quality = quality
	Colors(self)
end

-- Dimmed: what the slot holds is not what is looked for (a search, a bag in focus). Its frame goes grey and
-- faint, its quality keeps a faint line and gives up its light.
function SlotMixin:Dim(dim)
	dim = dim and true or false
	if self.dim == dim then return end
	self.dim = dim
	local faint = dim and QUALITY.faint or 1
	self.frame:SetDesaturated(dim)
	if self.frameKey then self.frameKey:SetDesaturated(dim) end
	self.frame:SetAlpha(faint)
	local lip, new = rawget(self, "lip"), rawget(self, "new")
	if lip then lip:SetAlpha(faint) end
	if new then new:SetAlpha(dim and QUALITY.faintNew or 1) end
	Colors(self)
end

-- A choice behind the slot: a click opens a list to pick from (ShyBuffs: whom to ask, when several could give it).
-- A tab on the frame's foot with a dropdown's vee, made the first time it shows. lit: the list is open.
Slot.DROP_LIT = 0.45   -- how far toward white the tab goes while its list is open
function SlotMixin:Drop(shown, lit)
	shown, lit = shown and true or false, lit and true or false
	if (self.drops or false) == shown and (self.dropLit or false) == lit then return end
	self.drops, self.dropLit = shown, lit
	if shown and not self.dropTab then
		-- (Over the frame and the new line, under the pins.)
		self.dropTab = self.owner:CreateTexture(nil, "OVERLAY", nil, -6)
		self[#self + 1] = self.dropTab
		Lay(self.dropTab, "drop", self.to, self.x, self.y)
	end
	Colors(self)
end

function SlotMixin:Steel(color)
	if self.steel == color then return end
	self.steel = color
	Colors(self)
end

function SlotMixin:Empty(empty)
	empty = empty and true or false
	if self.empty == empty then return end
	self.empty = empty
	Colors(self)
end

function SlotMixin:Bare(bare)
	bare = bare and true or false
	if self.bare == bare then return end
	self.bare = bare
	Colors(self)
end

function SlotMixin:Fresh(fresh)
	fresh = fresh and true or false
	if self.fresh == fresh then return end
	self.fresh = fresh
	Colors(self)
end

function SlotMixin:Light(texture, color)
	texture:SetBlendMode("BLEND")
	Slot.Follow(texture, "glow", self.to, self.x, self.y)
	if color then UI.Tint(texture, color) end
end

-- Its count, sized and seated for the slot and the digits it says (PlaceCount).
function SlotMixin:Count(fontString)
	self.count, self.countFor, self.countDigits = fontString, nil, Digits(fontString)
	if not COUNTED[fontString] then
		hooksecurefunc(fontString, "SetText", Recount)
		hooksecurefunc(fontString, "SetFormattedText", Recount)
	end
	COUNTED[fontString] = self
	PlaceCount(self)
end

-- Shown or not, every piece of it (a row that wears a picture only sometimes), kept as it was set for when it shows.
function SlotMixin:SetShown(shown)
	local hidden = not shown
	if (self.hidden or false) == hidden then return end
	self.hidden = hidden
	Colors(self)
end
function SlotMixin:Show() self:SetShown(true) end
function SlotMixin:Hide() self:SetShown(false) end

-- Called by Kit:Restore: hides every piece.
function SlotMixin:Undress()
	self.off = true
	self.mark, self.quality, self.empty, self.bare, self.fresh = nil, nil, false, false, false
	self.drops, self.dropLit = false, false
	if self.slim and self.to then SLIM.on[self.to] = nil end
	self.slim = nil
	Colors(self)
end

-- Pins: what stands on a slot's corner to say something of the thing in it. Each is one small picture in its own
-- colors with nothing under it (SlotPin<Kind>, a file each), so the picture shows all round it; every addon's marks
-- on an icon are these. A quest's stone is one mark in three states, each a shape of its own (never told apart by
-- color alone): whole and gold (quest, needed), gold in outline (ahead), broken and red (over).
--   local pin = Shy.Slot.Pin(host, anchor, corner, size)   -- a texture on `host` (never a frame: a bag's slot is a
--                                       -- protected button), on that corner of `anchor` (the host's own);
--                                       -- corner nil: the kind's own. size: Slot.PIN units by default
--   pin:Set(kind)                       -- a key of Slot.PINS, or nil for none
--   pin.parts                           -- its textures, for a caller's alpha
Slot.PIN, Slot.PIN_SEAT = 16, 7   -- a pin's size in units, and its middle in from the corner's two sides
Slot.PINS = {
	quest = { "Quest", "TOPRIGHT" },        -- a quest's item
	needed = { "Quest", "TOPRIGHT" },       -- no quest item, but a quest needs it
	starter = { "Starter", "TOPRIGHT" },    -- it starts a quest
	over = { "Over", "TOPRIGHT" },          -- no quest wants it any more: the stone broken, in red
	junk = { "Junk", "BOTTOMLEFT" },        -- a vendor's
	boe = { "Boe", "BOTTOMLEFT" },          -- binds once worn: still to trade or sell
	upgrade = { "Upgrade", "TOPLEFT" },     -- better than what you wear
	later = { "Later", "TOPLEFT" },         -- better, at a level to come
	spec = { "Spec", "TOPLEFT" },           -- better for your other spec: two arrows
	sell = { "Sell", "BOTTOMLEFT" },        -- worth the most to sell
	ahead = { "Ahead", "TOPRIGHT" },        -- a quest will want it later: the stone in outline
}
local PIN = { file = MEDIA .. "SlotPin", x = { TOPLEFT = 1, BOTTOMLEFT = 1, TOPRIGHT = -1, BOTTOMRIGHT = -1 },
	y = { TOPLEFT = -1, TOPRIGHT = -1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 } }
local PinMixin = {}
PinMixin.__index = PinMixin

function PinMixin:Set(kind)
	local cell = kind and Slot.PINS[kind]
	if self.kind == kind then return end
	self.kind = cell and kind or nil
	local texture = self.texture
	if cell then
		local corner = self.corner or cell[2]
		if self.at ~= corner then
			self.at = corner
			local seat = Slot.PIN_SEAT * self.size / Slot.PIN
			texture:ClearAllPoints()
			texture:SetPoint("CENTER", self.anchor, corner, PIN.x[corner] * seat, PIN.y[corner] * seat)
		end
		Mip(texture, PIN.file .. cell[1])
	end
	texture:SetShown(cell ~= nil)
end

function Slot.Pin(host, anchor, corner, size)
	local texture = host:CreateTexture(nil, "OVERLAY", nil, 6)
	texture:SetSize(size or Slot.PIN, size or Slot.PIN)
	texture:Hide()
	return setmetatable({ texture = texture, parts = { texture }, anchor = anchor or host, corner = corner, size = size or Slot.PIN }, PinMixin)
end

-- Under pcall: a slot that fails must not stop the rest. One on an aura's button shut to us while auras are secret
-- (Shy.Sealed) isn't touched: it is dressed as auras are told again (Shy.WhenSeen waits for that).
do
	local wore = { Shy.Theme.LOOK_DEFAULT }   -- what the slots were last dressed for: the look, its options' stamp, the finish, the well
	-- One callback for both full redress and recolor so hidden slots keep a single wait entry.
	local function Owed(slot)
		if slot.owesDress then
			slot.owesColor = nil
			pcall(Dress, slot)
		elseif slot.owesColor then
			slot.owesColor = nil
			pcall(Colors, slot, true)
		else
			pcall(Colors, slot)
		end
	end
	local function FollowSlot(texture)
		local f = following[texture]
		if f then pcall(LayFollower, texture, f) end
	end
	local function ShadeSlot(cooldown)
		local f = shaded[cooldown]
		if f then pcall(Shade, cooldown, f) end
	end
	local function Sealed(slot, dress)
		if not Shy.Sealed(slot.owner) then return false end
		if dress then slot.owesDress = true end
		Shy.WhenSeen(slot.owner, slot, Owed)
		return true
	end
	local function Redress()
		wore[1], wore[2], wore[3], wore[4] = Look(), Shy.Theme.LookStamp(), Slot.Style(), Slot.Ground()
		for slot in pairs(slots) do
			if not Sealed(slot, true) then pcall(Dress, slot) end
		end
		for texture, f in pairs(following) do pcall(LayFollower, texture, f) end
		for cooldown, f in pairs(shaded) do pcall(Shade, cooldown, f) end
	end

	-- How opaque the wells are, 0 to 1 (core.db.wellArt, a percent: the Icon wells setting): its art whole at 100, what
	-- is behind showing through it lower.
	Slot.WELL_ART = 100
	function Slot.WellArt()
		local db = Shy.core.db
		local v = db and db.wellArt
		return (type(v) == "number" and v >= 0 and v <= 100 and v or Slot.WELL_ART) / 100
	end

	function Slot.SetWellArt(percent)
		percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
		if percent == math.floor(Slot.WellArt() * 100 + 0.5) then return end
		Shy.core.db.wellArt = percent ~= Slot.WELL_ART and percent or nil
		if Shy.Theme.Later("SHY_SLOT_WELL", percent) then return end   -- (colored by SHY_THEME at the batch's end)
		for slot in pairs(slots) do
			if not Sealed(slot) then pcall(Colors, slot) end
		end
		Shy:Fire("SHY_SLOT_WELL", percent)
	end

	function Slot.SetStyle(key)
		if key ~= "auto" and not STYLE_BY_KEY[key] then return end
		if key == Slot.Style() then return end
		Shy.core.db.slotStyle = key ~= "auto" and key or nil
		if Shy.Theme.Later("SHY_SLOT_STYLE", key) then return end   -- (dressed by SHY_THEME at the batch's end)
		Redress()
		Shy:Fire("SHY_SLOT_STYLE", key)
	end

	-- The well under every icon: "auto" (the look's own), "plain", or a key of Slot.GROUNDS (the game's among them).
	function Slot.SetGround(key)
		if key ~= "auto" and key ~= "plain" and not GROUNDS[key] then return end
		if key == Slot.Ground() then return end
		Shy.core.db.slotGround = key ~= "auto" and key or nil
		if Shy.Theme.Later("SHY_SLOT_STYLE", key) then return end
		Redress()
		Shy:Fire("SHY_SLOT_STYLE", key)
	end

	-- The saved finish and well are only known once the core's settings have loaded.
	Shy:On("SHY_ADDON_LOADED", function(addon)
		if addon ~= Shy.core then return end
		-- (Icons came in three shapes once. The one picked goes, once, on every profile.)
		addon:Once("slotSquare", function(db) db.slot = nil end)
		Redress()
	end)
	-- The accent: colors again. The look, its options, the finish or the well: every slot dressed again (its frame or its
	-- well another piece). One out of sight waits on its nearest hidden ancestor (one wait per hidden window, not one per
	-- slot); one in sight runs in turns (Shy.Turns); a dress it still owes outlasts a later accent's colors.
	local slotUnseen = setmetatable({}, { __mode = "k" })   -- hidden ancestor -> weak-value list of waiting slots
	local slotWait = setmetatable({}, { __mode = "kv" })    -- slot -> hidden ancestor it currently waits on
	local slotCant = setmetatable({}, { __mode = "k" })     -- unhookable/protected hidden frame -> true
	local slotLists = {}
	local LIST_MT = { __mode = "v" }
	local shutCache = setmetatable({}, { __mode = "k" })

	local function HiddenAncestor(frame, hidden)
		if not frame then return nil end
		local cached = shutCache[frame]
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
		shutCache[frame] = found or false
		return found
	end

	local function SlotSeenOn(shut)
		local list = slotUnseen[shut]
		if not list then return end
		slotUnseen[shut] = nil
		for i = 1, #list do
			local slot = list[i]
			list[i] = nil
			if slot and slotWait[slot] == shut then
				slotWait[slot] = nil
				if slot.owesDress or slot.owesColor then
					if not Shy.WhenSeen(slot.owner, slot, Owed) then Owed(slot) end
				end
			end
		end
		if #slotLists < 32 then slotLists[#slotLists + 1] = list end
	end

	local function ParkSlot(slot, hidden)
		local was = slotWait[slot]
		if was then
			local ok, shown = true, nil
			if hidden then ok, shown = pcall(was.IsShown, was) else shown = was:IsShown() end
			if ok and not issecretvalue(shown) and not shown then return true end
			slotWait[slot] = nil
		end
		local owner = slot.owner
		if not owner then return false end
		local shown
		if hidden then
			local ok, s = pcall(owner.IsShown, owner)
			if not ok then return Shy.WhenSeen(owner, slot, Owed) end
			shown = s
		else
			shown = owner:IsShown()
		end
		if issecretvalue(shown) then return false end
		local shut
		if not shown then
			shut = owner
		else
			local vis
			if hidden then
				local ok, v = pcall(owner.IsVisible, owner)
				if not ok then return Shy.WhenSeen(owner, slot, Owed) end
				vis = v
			else
				vis = owner:IsVisible()
			end
			if issecretvalue(vis) or vis then return false end
			local parent
			if hidden then
				local ok, up = pcall(owner.GetParent, owner)
				if ok then parent = up end
			else
				parent = owner:GetParent()
			end
			shut = HiddenAncestor(parent, hidden) or owner
		end
		local list = slotUnseen[shut]
		if not list then
			if slotCant[shut] then return false end
			if not Shy.WhenSeen(shut, shut, SlotSeenOn) then
				slotCant[shut] = true
				return false
			end
			local n = #slotLists
			if n > 0 then
				list = slotLists[n]
				slotLists[n] = nil
			else
				list = setmetatable({}, LIST_MT)
			end
			slotUnseen[shut] = list
		end
		list[#list + 1] = slot
		slotWait[slot] = shut
		return true
	end

	Shy:On("SHY_THEME", function()
		local look, stamp, style, ground = Look(), Shy.Theme.LookStamp(), Slot.Style(), Slot.Ground()
		local again = look ~= wore[1] or stamp ~= wore[2] or style ~= wore[3] or ground ~= wore[4]
		wore[1], wore[2], wore[3], wore[4] = look, stamp, style, ground
		local rank = Shy.Turns.RANK.piece
		local hidden = C_Secrets.ShouldAurasBeSecret()
		wipe(shutCache)
		for slot in pairs(slots) do
			if again then slot.owesDress = true else slot.owesColor = true end
			if ParkSlot(slot, hidden) then
				Shy.Turns.Drop(Owed, slot)
			else
				Shy.Turns.Do(Owed, slot, rank)
			end
		end
		if again then
			for texture in pairs(following) do Shy.Turns.Seen(texture, FollowSlot, texture, rank) end
			for cooldown in pairs(shaded) do Shy.Turns.Seen(cooldown, ShadeSlot, cooldown, rank) end
		end
	end)
end

-- Our own art on Blizzard's frames

-- Created once per frame and reused: skin, restore and skin again returns the same textures.
local made = setmetatable({}, { __mode = "k" })

local owned = setmetatable({}, { __mode = "k" })   -- every region a kit made (Skin.IsOwn)

function Skin.IsOwn(region)
	return owned[region] == true
end

-- A region of ours made on a frame of the game's outside a kit (a look's line extras, UI.LookWear): a kit's sweep
-- over that frame's regions never takes it for the game's art.
function Skin.Claim(region)
	owned[region] = true
end

-- The game's art on a texture as the first kit to change it found it (Kit:Art), for every kit after.
Skin.FirstArt = setmetatable({}, { __mode = "k" })

-- The housing a kit drew on a frame: every plate's art (fill, edges, brackets, caps, strip, gloss,
-- line, hover), not a plate's glyph or label. The faded HUD's watch (Immersion) fades these alone.
local HOUSE = { "fill", "edge", "strip", "gloss", "line" }

-- Art an owner drew on a frame outside a kit, reported as housing (Skin.House): frame -> lists or functions.
local housed = setmetatable({}, { __mode = "k" })

-- How many times a frame was given housing it didn't have: a kit's new piece, an owner's report, a panel
-- (Skin.NewHome). The watch walks its frames' trees again only when this moves; housing that grows on a frame
-- it already knows it reads again at every look.
local homes = 0
function Skin.Homes() return homes end
function Skin.NewHome() homes = homes + 1 end

function Skin.House(frame, regions)
	local list = housed[frame]
	if not list then
		list = {}
		housed[frame] = list
	end
	list[#list + 1] = regions
	homes = homes + 1
end

-- `out`: a list to add them to (the immersion's watch gathers them ten times a second and keeps one list);
-- else a new one.
local HOUSE_LISTS = { "edges", "hot", "brackets", "caps" }
function Skin.Housing(frame, out)
	out = out or {}
	local own, sets = housed[frame], made[frame]
	if own then
		for _, regions in ipairs(own) do
			if type(regions) == "function" then regions = regions() end
			for _, region in ipairs(regions) do out[#out + 1] = region end
		end
	end
	if not sets then return out end
	for _, set in pairs(sets) do
		if set.plate then
			for _, key in ipairs(HOUSE) do
				if set[key] then out[#out + 1] = set[key] end
			end
			-- In this order, up to the first the plate doesn't have.
			for _, name in ipairs(HOUSE_LISTS) do
				local list = set[name]
				if not list then break end
				for _, t in ipairs(list) do out[#out + 1] = t end
			end
			if set.line and set.line.shyTrim then out[#out + 1] = set.line.shyTrim end
			if set.look then UI.LookParts(set.look, out) end
		end
	end
	return out
end

-- Plates wearing the theme's look, dressed again when it changes (a set is dropped with its owner). A plate its
-- owner has put away (its fill hidden: ShyChat's wing for a width no longer used) is left so: dressing it would
-- show it again, a dark slab past the housing in use. Brought back (kit:Plate), it is dressed in the look then.
-- Its colors follow every change of the theme (the Background strength, the accent): most owners paint their plates
-- again on SHY_THEME, so once every listener has had its turn, a plate none painted for this theme (set.paintedAt) is
-- dressed again: at once when in sight, else as it comes into sight (Shy.WhenSeen). Each is dressed once a change.
local looked = setmetatable({}, { __mode = "k" })
local themed = 0   -- SHY_THEMEs so far: a plate painted since the last one is in its colors
local function Unpainted(set)
	Shy.Turns.Drop(Unpainted, set)
	if set.look then set.look.owed = nil end
	if set.paintedAt ~= themed and set.fill:IsShown() then set.redress() end
end
local function PlateDue(h)
	local set = h.plateSet
	if set then Unpainted(set) end
end
Shy:On("SHY_THEME", function()
	themed = themed + 1
	for set in pairs(looked) do
		if set.look then set.look.owed = PlateDue end
	end
end)   -- (first: a plate any listener paints is counted painted)
Shy:After("SHY_THEME", function()
	local first = Shy.Turns.RANK.first
	for set in pairs(looked) do
		if set.paintedAt ~= themed and set.fill:IsShown() then
			Shy.Turns.Seen(set.fill, Unpainted, set, first)
		end
	end
end)

-- born: the set's pieces are made shown and dressed after (a slot): nothing to show the first time. build(owner) makes
-- the set. A set marked `shows` shows and hides its own pieces (a button's words): Own leaves them as they are.
local function Own(kit, owner, key, build, born)
	local sets = made[owner]
	if not sets then
		sets = {}
		made[owner] = sets
	end
	local set = sets[key]
	local fresh = not set
	if fresh then
		set = build(owner)
		sets[key] = set
		homes = homes + 1
		for _, region in ipairs(set) do owned[region] = true end
	end
	kit.own[set] = true
	-- (A plate its look dressed shows as its look left it while the kit holds it and its owner leaves it out: Kit:Plate.)
	if set.kept and not set.fill:IsShown() then set.kept = nil end
	if not set.kept and not set.shows and not (fresh and born) then
		for _, region in ipairs(set) do
			region.shyShown = nil   -- (a slot's pieces: shown again by the slot as it is dressed)
			region:Show()
		end
	end
	return set
end

-- A slot's piece over a region of the game's: its art, its place and its blend kept to put back (as Kit:Art keeps
-- them), then the piece laid over it whole (Slot.Follow). Nothing is laid twice and no table is made: a bar's every
-- button comes here at each paint.
local function Laid(kit, texture, piece, to, x, y, color, blend)
	local e = Entry(kit, texture, "art")
	local atlas = AtlasOf(texture)
	if atlas then
		local was = e.art
		if was and was.atlas and Skin.FirstArt[texture] ~= was then was.atlas = atlas else e.art = { atlas = atlas } end
	elseif not e.art then
		e.art = Skin.FirstArt[texture] or { file = texture:GetTexture(), coords = { texture:GetTexCoord() } }
		Skin.FirstArt[texture] = e.art
	end
	if e.tiled ~= nil then texture:SetHorizTile(false) end   -- (tiled by an earlier call)
	if blend then
		Mark(kit, e, "blend")
		if not e.blend then e.blend = texture:GetBlendMode() end
		texture:SetBlendMode(blend)
	end
	if to then
		Mark(kit, e, "points")
		KeepPlace(e, texture)
	end
	if color then kit:Tint(texture, color, true) end
	Entry(kit, texture, "follows").follows = true
	Slot.Follow(texture, piece, to, x, y)
end

-- Blended, not additive like Blizzard's, so the color holds over a bright icon.
function Kit:Lit(texture, button, color, x, y)
	if texture then Laid(self, texture, "glow", button, x, y, color, "BLEND") end
end

-- piece and to as in Slot.Follow. opts: x, y, color, blend.
function Kit:Piece(texture, piece, to, opts)
	if not texture then return end
	opts = opts or NO_OPTS
	Laid(self, texture, piece, to, opts.x, opts.y, opts.color, opts.blend)
end

function Kit:Number(fontString)
	self:Font(fontString, Shy.FONT_ROUNDED, nil, "OUTLINE")
end

-- opts as Slot.Swipe's.
function Kit:Swipe(cooldown, opts)
	if not cooldown then return end
	Entry(self, cooldown, "shaded").shaded = true
	Slot.Swipe(cooldown, opts)
end

local function Add(set, name, region)
	set[#set + 1] = region
	set[name] = region
	return region
end

local function Sliced(owner, layer, sublevel, file, margin)
	local t = owner:CreateTexture(nil, layer, nil, sublevel)
	t:SetTexture(file)
	t:SetTextureSliceMargins(margin, margin, margin, margin)
	return t
end

-- Repainting keeps the slot's state (mark, empty, bare); Restore clears it.
-- A tile the kit already holds is only set again (Own would show the pieces its colors hid).
function Kit:Tile(owner, opts)
	local sets = made[owner]
	local slot = sets and sets.tile
	-- (Held already, or before this paint over itself, Kit:Begin: set again as it stands, dressed only if it changed.)
	if slot and (self.own[slot] or (self.held and self.held[slot])) then
		self.own[slot] = true
		slot:Set(opts)
		return slot
	end
	local fresh = not slot
	slot = Own(self, owner, "tile", function() return Made(owner) end, true)
	-- (Every piece just shown: dressed again in full. A slot made now is dressed here, once.)
	if not fresh then slot.dressed = false end
	slot:Set(opts)
	return slot
end

-- A key as a button's corner says it: the key, after a dim letter for each modifier ("sQ", "cM4"), the long ones
-- short ("M4", "WU", "N5"), the game's own short name for the rest. nil for no key.
local KEY_NAMES = {
	MOUSEWHEELUP = "WU", MOUSEWHEELDOWN = "WD", MIDDLEMOUSE = "M3", SPACE = "Sp", BACKSPACE = "Bs", ESCAPE = "Esc",
	TAB = "Tab", ENTER = "Ent", CAPSLOCK = "Cap", INSERT = "Ins", DELETE = "Del", HOME = "Hm", END = "End",
	PAGEUP = "PU", PAGEDOWN = "PD", UP = "Up", DOWN = "Dn", LEFT = "Lt", RIGHT = "Rt", NUMPADPLUS = "N+",
	NUMPADMINUS = "N-", NUMPADMULTIPLY = "N*", NUMPADDIVIDE = "N/", NUMPADDECIMAL = "N.",
}
local KEY_MODS = { { "ALT", "a" }, { "CTRL", "c" }, { "SHIFT", "s" }, { "META", "m" } }
local KEY_MOD_INK = "|cff8c8c8c"
function Skin.KeyCaption(key)
	if type(key) ~= "string" or key == "" then return nil end
	local mods, base = "", key
	local found = true
	while found do
		found = false
		for _, mod in ipairs(KEY_MODS) do
			local rest = base:match("^" .. mod[1] .. "%-(.+)$")
			if rest then mods, base, found = mods .. mod[2], rest, true end
		end
	end
	local name = KEY_NAMES[base]
	if not name then
		local mouse, pad = base:match("^BUTTON(%d+)$"), base:match("^NUMPAD(%d)$")
		name = mouse and ("M" .. mouse) or pad and ("N" .. pad) or (#base <= 3 and base) or GetBindingText(base, 1)
	end
	return mods == "" and name or (KEY_MOD_INK .. mods .. "|r" .. name)
end

-- The words a kit lays on a game button stand on its words' own layer when it has one (an action button's
-- TextOverlayContainer), over every piece of art on it.
local function WordsOn(owner)
	local over = owner.TextOverlayContainer
	return type(over) == "table" and over or owner
end

-- How big the words on a button are, for every button in the family: a share of its width, but never fewer than
-- `px` pixels on the screen where it stands (a small UI scale or a small button shrinks a unit), within `least` and
-- `most` units. A macro name shrinks to `fit` pixels (never under `smallest` units) before it is shortened: a
-- whole word a little smaller reads better than a cut one. `inset`: the least a word stands off
-- the button's edge; `gap`: between a name and the count; `foot`, `footAlpha`: the shade under a name and count,
-- its share of the button's height and its darkness at the foot.
Skin.WORDS = {
	key = { share = 0.3, px = 12, least = UI.TYPE.small, most = UI.TYPE.title, inset = 3 },
	name = { share = 0.26, px = 11, least = UI.TYPE.note, most = UI.TYPE.body, fit = 10, smallest = UI.TYPE.small,
		inset = 2, gap = 3,
		foot = 0.44, footAlpha = 0.65 },
	numbers = { share = 0.42, px = 13, least = UI.TYPE.small, most = UI.TYPE.page },
}

-- The size in units for `word` (a Skin.WORDS entry) on `owner`. least: the smallest it may shrink to (a name's `fit`).
function Skin.WordSize(word, owner, least)
	local width = owner:GetWidth()
	if issecretvalue(width) then width = nil end
	return Skin.WordUnits(word, width, Shy.Per(owner), least)
end
-- The same from a width and pixels a unit already read (nil: not known).
function Skin.WordUnits(word, width, per, least)
	local units
	if least then
		units = math.max(word.smallest or word.least, per and word.fit / per or word.least)
		return math.floor(math.min(word.most, units) + 0.5)
	else
		if not width or width <= 0 then width = Slot.SIZES.button end
		units = width * word.share
		if per then units = math.max(units, word.px / per) end
	end
	return math.floor(math.max(word.least, math.min(word.most, units)) + 0.5)
end

-- The labels' own helpers. stamp: goes up when any button's words must be sized again (a button resized, the UI
-- scale or the game's layout changed), so a paint in between measures nothing.
local Words = { stamp = 0 }

-- Every button's words sized again at its next paint: call it when a button is resized.
function Skin.Reword()
	Words.stamp = Words.stamp + 1
end
Words.events = CreateFrame("Frame")
Words.events:RegisterEvent("UI_SCALE_CHANGED")
Words.events:RegisterEvent("DISPLAY_SIZE_CHANGED")
Words.events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
Words.events:SetScript("OnEvent", Skin.Reword)
Shy:On("SHY_HUD_SCALED", Skin.Reword)   -- (a piece drawn at another scale: its buttons' words keep their pixels)

-- A label's size (and a name's least), worked out again only after Skin.Reword. Its button's width, nil while
-- secret.
function Words.Size(label, word, owner)
	if label.shyStamp ~= Words.stamp or label.shyWord ~= word then
		local wide, per = owner:GetWidth(), Shy.Per(owner)
		if issecretvalue(wide) then wide = nil end
		label.shyStamp, label.shyWord, label.shyWide = Words.stamp, word, wide
		label.shyWant = Skin.WordUnits(word, wide, per)
		label.shyLeast = word.fit and math.min(label.shyWant, Skin.WordUnits(word, wide, per, true)) or label.shyWant
	end
	return label.shyWant, label.shyLeast, label.shyWide
end

-- A key's label on a button, at its top right: a font string of the kit's, in the number face sized by
-- Skin.WORDS.key (Skin.KeyCaption says the key). One per button, put away with the kit's other art. text nil: hidden.
-- Returns the font string.
-- (A label is made with its font, the game taking no words before one; it is laid out the first time it has words
-- to show: a button with no key or no macro pays for no more.)
function Words.KeySet(owner)
	local s = { shows = true }   -- (shown or hidden by KeyLabel)
	local label = Add(s, "label", WordsOn(owner):CreateFontString(nil, "OVERLAY"))
	label:SetFontObject(UI.NumberFont(UI.TYPE.body, "OUTLINE"))
	label.shySize = UI.TYPE.body
	return s
end
function Kit:KeyLabel(owner, text)
	local set = Own(self, owner, "keylabel", Words.KeySet, true)
	local label = set.label
	if text == nil or text == "" then
		if label.shyText then
			label.shyText = nil
			label:SetText("")
		end
		Words.Hide(label)
		return label
	end
	if not label.shyLaid then
		label.shyLaid = true
		label:SetJustifyH("RIGHT")
		label:SetWordWrap(false)
	end
	local size, _, wide = Words.Size(label, Skin.WORDS.key, owner)
	if label.shyAt ~= (wide or false) then
		-- (Inside the picture: never on the slot's frame.)
		label.shyAt = wide or false
		local least = Skin.WORDS.key.inset
		local inset = wide and math.max(least, Slot.Face(wide)) or least
		label:SetPoint("TOPRIGHT", owner, "TOPRIGHT", -inset, -inset)
	end
	if label.shySize ~= size then
		label.shySize = size
		label:SetFontObject(UI.NumberFont(size, "OUTLINE"))
	end
	if label.shyText ~= text then
		label.shyText = text
		label:SetText(text)
	end
	Words.Show(label)
	return label
end

-- A macro's name along a button's foot, on one line: whole at its size (Skin.WORDS.name) if it fits; a name of
-- several words then short as a nameplate has it (UI.ShortName: "S. Kick"), smaller down to its `fit` until it fits;
-- a single word smaller; and only then cut. In the keys' condensed face, so whole words fit (UI.NumberFont: any
-- alphabet a player types). text nil: hidden.
-- `count`: the button's count, which shares the foot. With a count up, the name stands left of it and never under
-- it; without one, the name is centred. A soft shade rises from the foot under whichever words are there, so they
-- read on any picture and the rest of the picture stays clear. Call it again when the count changes. `said`: what
-- the count says, where the caller knows it ("" for nothing), so it isn't read back. Returns the font string.
-- (Nothing is measured between Skin.Reword calls unless the words change; nothing hidden is hidden again.)
local function Fits(label, text, size, room)
	label:SetFontObject(UI.NumberFont(size, "OUTLINE"))
	label:SetText(text)
	local width = label:GetUnboundedStringWidth()
	return issecretvalue(width) or width <= room
end
-- Can an action show a count at all: an item, or something used up or stacked (reagents). A spell can't, so its
-- name keeps the whole foot even while the game hides its count behind a secret. These answers are never secret.
function Skin.Counted(action)
	if not action then return false end
	return C_ActionBar.IsItemAction(action) or C_ActionBar.IsConsumableAction(action)
		or C_ActionBar.IsStackableAction(action)
end

-- How wide a count stands: nil with no count up. Measured again only when its words or its button's width change
-- (the slot sizes the count by the button). A secret count takes the widest a stack says (Slot.WIDEST.stack).
function Words.CountWidth(count, said, wide)
	if not count then return nil end
	local text = said
	if not issecretvalue(text) and text == nil then
		if not count:IsShown() then return nil end
		text = count:GetText()
	end
	if issecretvalue(text) then
		local _, tall = count:GetFont()
		return not issecretvalue(tall) and tall and tall * #Slot.WIDEST.stack * NUMBER.EM or nil
	end
	if text == nil or text == "" then return nil end
	if count.shyMeasured ~= text or count.shyMeasuredOn ~= wide then
		local width = count:GetUnboundedStringWidth()
		count.shyMeasured, count.shyMeasuredOn = text, wide
		count.shyMeasure = not issecretvalue(width) and width or nil
	end
	return count.shyMeasure
end
-- (Shown or hidden only when that changes. The kit's Own shows its pieces again and forgets shyShown, so the mark
-- is never stale.)
function Words.Hide(region)
	if region.shyShown == false then return end
	region.shyShown = false
	region:Hide()
end
function Words.Show(region)
	if region.shyShown == true then return end
	region.shyShown = true
	region:Show()
end

-- The soft shade under a button's foot words, made the first time there are words to put it under.
function Words.Shade(set, owner)
	local shade = set.shade
	if shade then return shade end
	shade = Add(set, "shade", WordsOn(owner):CreateTexture(nil, "BACKGROUND"))
	owned[shade] = true
	shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(shade, "VERTICAL", 0, 0, 0, Skin.WORDS.name.footAlpha, 0, 0, 0, 0)
	return shade
end
function Words.NameSet(owner)
	local s = { shows = true }   -- (shown or hidden by NameLabel, its shade too)
	local label = Add(s, "label", WordsOn(owner):CreateFontString(nil, "OVERLAY"))
	label:SetFontObject(UI.NumberFont(UI.TYPE.body, "OUTLINE"))
	return s
end
function Kit:NameLabel(owner, text, count, said)
	local set = Own(self, owner, "namelabel", Words.NameSet, true)
	local label = set.label
	local words = issecretvalue(text) or (type(text) == "string" and text ~= "")
	-- (Nothing on the foot: nothing measured.)
	if not words and not issecretvalue(said) and said == "" then
		if set.shade then Words.Hide(set.shade) end
		if label.shyFit then
			label.shyFit = nil
			label:SetText("")
		end
		Words.Hide(label)
		return label
	end
	local word = Skin.WORDS.name
	local size, least, wide = Words.Size(label, word, owner)
	local beside = Words.CountWidth(count, said, wide)
	local shade = (words or beside ~= nil) and Words.Shade(set, owner) or set.shade
	if shade and wide and shade.shyWide ~= wide then
		-- (Inside the picture, off the slot's frame.)
		shade.shyWide = wide
		local inset = Slot.Face(wide)
		shade:ClearAllPoints()
		shade:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", inset, inset)
		shade:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)
		shade:SetHeight(wide * Skin.WORDS.name.foot)   -- (buttons are square)
	end
	if shade then
		if words or beside ~= nil then Words.Show(shade) else Words.Hide(shade) end
	end
	if not words then
		if label.shyFit then
			label.shyFit = nil
			label:SetText("")
		end
		Words.Hide(label)
		return label
	end
	if not label.shyLaid then
		label.shyLaid = true
		label:SetJustifyV("BOTTOM")
		label:SetWordWrap(false)
		label:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", word.inset, word.inset)
	end
	Words.Show(label)
	if not wide then return label end
	-- (Laid again only when the room changes: a count comes, goes or widens, or the button is resized. Inside the
	-- picture, as the count is: never on the slot's frame.)
	local inset = math.max(word.inset, Slot.Face(wide))
	local room = math.floor(wide - 2 * inset - (beside and beside + word.gap or 0))
	if label.shyRoom ~= room or label.shyBeside ~= (beside ~= nil) then
		label.shyRoom, label.shyBeside = room, beside ~= nil
		label:SetJustifyH(beside and "LEFT" or "CENTER")
		label:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", inset, inset)
		label:SetPoint("BOTTOMRIGHT", owner, "BOTTOMLEFT", inset + room, inset)
		label.shyFit = nil
	end
	if issecretvalue(text) then
		-- (Unmeasured: the game's own words, as they are, cut at the room's edge.)
		label.shyFit = true
		label:SetFontObject(UI.NumberFont(size, "OUTLINE"))
		label:SetText(text)
		return label
	end
	-- (Fitted again only when the words, their size or the room change.)
	if label.shyFit == text and label.shyFitSize == size and label.shyFitLeast == least then return label end
	label.shyFit, label.shyFitSize, label.shyFitLeast = text, size, least
	if Fits(label, text, size, room) then return label end
	local words = text:match("%S%s+%S") and text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	local short = words and UI.ShortName(words, UI.Letters(words) - 1) or text
	for s = size, least, -1 do
		if Fits(label, short, s, room) then return label end
	end
	-- (A letter at a time from the end, trimming trailing punctuation or spaces left by the cut.)
	local letters = UI.Letters(short)
	local cut = UI.Cut(short, 1, letters)
	while letters > 1 and not Fits(label, cut, least, room) do
		letters = letters - 1
		cut = UI.Cut(short, 1, letters)
	end
	if letters == 1 then Fits(label, cut, least, room) end
	local clean = cut:gsub("[%s%-%.:]+$", "")
	if clean ~= "" and clean ~= cut then label:SetText(clean) end
	return label
end

---------------------------------------------------------------------------
-- Action buttons: how each state of an ability's button looks, one way for every button of the family (ShyBars'
-- buttons, the cooldown manager's icons). Each is our own textures on the button; nothing of the game's is touched.
--
--   Skin.BUTTON                  the numbers and colors of a button's states (below)
--   Skin.Armed(frame, size)      the gold an ability wears while it is queued, casting or on repeat: a glow, a
--                                heavy frame, a wash with a sheen crossing it, and a flash as it lights.
--                                art:Lit(on), art:Size(size)
--   Skin.Afford(frame, size)     an ability you can't afford yet, filling as your power comes in.
--                                a:Dress(style, color, power): "fill" (the picture fills, dark where you're short)
--                                or "bar" (a slim bar under it), in "theme" (your color) or "power" (the power's).
--                                a:Show(on), a:Most(cost), a:Value(power, smooth), a:Size(size)
--   Skin.Cost(spell)             amount, power type: what one cast costs, your main power first; nil when free
---------------------------------------------------------------------------

-- size: the button the art is drawn for; a button of another size scales it. rim, slim: how far its frame covers the
-- picture, full and slim. crop: the picture's own dark rim. gloss: its alpha. keyEmpty: an empty button's key, dim.
-- lost: loss of control's sweep (ActionButtonTemplate.xml). unusable, lacking: the game's tints of a picture you
-- can't use and one you lack the power for (ActionButton.lua, UpdateUsable). far: out of range, multiplied into
-- the picture. equipped: the game's green round an item you wear. blink: the game's auto-attack blink, lit then dark
-- (ATTACK_BUTTON_FLASH_TIME). proc: the proc light over the button, and its first burst (ActionButtonSpellAlerts).
-- armed and afford: below.
Skin.BUTTON = {
	size = 45, rim = 3, slim = 2, crop = 0.08, gloss = 0.8, keyEmpty = 0.6,
	lost = { 0.17, 0, 0, 0.64 },
	unusable = { 0.4, 0.4, 0.4 },
	lacking = { 0.5, 0.5, 1.0 },
	far = { 1.00, 0.33, 0.30 },
	equipped = { 0, 1, 0, 0.5 },
	blink = 0.4,
	proc = 1.4, procStart = 150,
	-- glow, wash, sheen: alphas. heavy: the gold frame over the slot's. bracket: a corner's stroke. sweep, rest: the
	-- sheen's crossing and its pause. flash, flashTime: the light as it comes on, and its fade.
	armed = { glow = 0.75, wash = 0.12, sheen = 0.5, heavy = 1.4, bracketInk = { 1.00, 0.98, 0.90 },
		sweep = 0.7, rest = 0.4, flash = 0.75, flashTime = 0.28 },
	-- shade: over the part not yet filled. line: the fill's leading edge. foot: the bar's height. track: under the bar.
	-- floor: a status bar hides its fill at its minimum, and the shade anchors to that fill: just under nought is never
	-- reached.
	afford = { shade = { 0.024, 0.024, 0.031, 0.74 }, line = 2, foot = 5, track = 0.82, floor = -0.001 },
}

do   -- (its own scope: the file's top is near the game's limit of locals)
local BTN = { masks = setmetatable({}, { __mode = "k" }) }

-- One mask a button over its picture, inside its frame, shared by every state that clips to it.
function BTN.Mask(frame, k)
	local mask = BTN.masks[frame]
	if not mask then
		mask = frame:CreateMaskTexture()
		BTN.masks[frame] = mask
	end
	local rim = Skin.BUTTON.rim * k
	if mask.shyRim ~= rim then
		mask.shyRim = rim
		Slot.Follow(mask, "mask", frame, rim, rim)
	end
	return mask
end

function BTN.Inside(region, frame, inset)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
	region:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
end

-- A slot piece ("glow", "frame") over the whole button, following the slot's finish.
function BTN.Piece(frame, layer, sublevel, piece)
	local t = frame:CreateTexture(nil, layer, nil, sublevel)
	Slot.Follow(t, piece, frame)
	return t
end

local Armed = {}
Armed.__index = Armed

local CORNERS = { { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }

-- Gold (UI.colors.alert), not the accent: an accent near steel would hide the state.
function Skin.Armed(frame, size)
	local A = Skin.BUTTON.armed
	local gold = UI.colors.alert
	local art = setmetatable({ frame = frame, parts = {}, brackets = {} }, Armed)
	local function Part(region)
		art.parts[#art.parts + 1] = region
		return region
	end
	art.glow = Part(BTN.Piece(frame, "ARTWORK", 6, "glow"))
	art.glow:SetBlendMode("ADD")
	UI.Tint(art.glow, gold, A.glow)
	art.wash = Part(frame:CreateTexture(nil, "ARTWORK", nil, 6))
	art.wash:SetBlendMode("ADD")
	UI.Paint(art.wash, gold, A.wash)
	-- A looping, masked animation: no script runs while it sweeps.
	art.sheen = Part(frame:CreateTexture(nil, "ARTWORK", nil, 6))
	art.sheen:SetTexture(B.SHEEN)
	art.sheen:SetBlendMode("ADD")
	art.sheen:SetAlpha(A.sheen)
	art.sweep = art.sheen:CreateAnimationGroup()
	art.sweep:SetLooping("REPEAT")
	art.cross = art.sweep:CreateAnimation("Translation")
	art.cross:SetDuration(A.sweep)
	art.cross:SetEndDelay(A.rest)
	art.lit = Part(BTN.Piece(frame, "OVERLAY", 2, "frame"))
	UI.Tint(art.lit, gold)
	for _ = 1, #CORNERS * 2 do
		local t = Part(frame:CreateTexture(nil, "OVERLAY", nil, 3))
		t:SetColorTexture(A.bracketInk[1], A.bracketInk[2], A.bracketInk[3])
		art.brackets[#art.brackets + 1] = t
	end
	art.flash = Part(frame:CreateTexture(nil, "OVERLAY", nil, 4))
	art.flash:SetColorTexture(1, 1, 1)
	art.flash:SetBlendMode("ADD")
	art.flash:SetAlpha(0)
	art.anim = art.flash:CreateAnimationGroup()
	local fade = art.anim:CreateAnimation("Alpha")
	fade:SetFromAlpha(A.flash)
	fade:SetToAlpha(0)
	fade:SetDuration(A.flashTime)
	fade:SetSmoothing("OUT")
	art:Size(size)
	for _, region in ipairs(art.parts) do region:Hide() end
	return art
end

-- Laid for a button `size` across: the art is drawn for Skin.BUTTON.size and scales with it.
function Armed:Size(size)
	if self.size == size then return end
	self.size = size
	local A, frame = Skin.BUTTON.armed, self.frame
	local k = size / Skin.BUTTON.size
	local mask = BTN.Mask(frame, k)
	local rim = Skin.BUTTON.rim * k
	self.glow:SetScale(k)
	self.lit:SetScale(k * A.heavy)
	BTN.Inside(self.wash, frame, rim)
	local inner = size - 2 * rim
	self.sheen:SetSize(inner, inner)
	self.sheen:ClearAllPoints()
	self.sheen:SetPoint("CENTER", frame, "CENTER", -inner, 0)
	self.cross:SetOffset(2 * inner, 0)
	local long, thick = UI.BRACKET_SIZE * k, math.max(1.5, 2 * k)
	for i, corner in ipairs(CORNERS) do
		for stroke = 1, 2 do
			local t = self.brackets[(i - 1) * 2 + stroke]
			t:ClearAllPoints()
			t:SetPoint(corner[1], frame, corner[1], corner[2] * k, corner[3] * k)
			if stroke == 1 then t:SetSize(long, thick) else t:SetSize(thick, long) end
		end
	end
	BTN.Inside(self.flash, frame, 2 * k)
	if not self.masked then
		self.masked = true
		self.wash:AddMaskTexture(mask)
		self.sheen:AddMaskTexture(mask)
		self.flash:AddMaskTexture(mask)
	end
end

function Armed:Lit(on)
	on = on and true or false
	if self.on == on then return end
	self.on = on
	for _, region in ipairs(self.parts) do region:SetShown(on) end
	self.anim:Stop()
	self.sweep:Stop()
	if on then
		self.anim:Play()
		self.sweep:Play()
	end
end

local Afford = {}
Afford.__index = Afford

function Skin.Afford(frame, size)
	local F = Skin.BUTTON.afford
	local a = setmetatable({ frame = frame }, Afford)
	local gauge = CreateFrame("StatusBar", nil, frame)
	gauge:SetStatusBarTexture(Skin.BAR)
	gauge:Hide()
	a.gauge, a.fill = gauge, gauge:GetStatusBarTexture()
	a.track = gauge:CreateTexture(nil, "BACKGROUND")
	a.track:SetAllPoints(gauge)
	a.track:SetColorTexture(0, 0, 0, F.track)
	-- (On the button, not the gauge: they stay under its frame, its cooldown and its key.)
	a.lack = frame:CreateTexture(nil, "ARTWORK", nil, 2)
	a.lack:SetColorTexture(F.shade[1], F.shade[2], F.shade[3], F.shade[4])
	a.lack:SetPoint("TOPLEFT", a.fill, "TOPRIGHT")
	a.lack:SetPoint("BOTTOMRIGHT", gauge, "BOTTOMRIGHT")
	-- The leading line, with a dark edge either side so it reads over a bright picture.
	a.edge = frame:CreateTexture(nil, "ARTWORK", nil, 3)
	a.edge:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
	a.line = frame:CreateTexture(nil, "ARTWORK", nil, 4)
	a.line:SetColorTexture(1, 1, 1)
	for _, t in ipairs({ a.edge, a.line }) do
		t:SetPoint("TOP", a.fill, "TOPRIGHT")
		t:SetPoint("BOTTOM", a.fill, "BOTTOMRIGHT")
		t:Hide()
	end
	a.lack:Hide()
	a.style = "fill"
	a:Size(size)
	return a
end

function Afford:Size(size)
	if self.size == size then return end
	self.size = size
	local k = size / Skin.BUTTON.size
	self.k = k
	local width = math.max(1.5, Skin.BUTTON.afford.line * k)
	self.edge:SetWidth(width + 2)
	self.line:SetWidth(width)
	if not self.masked then
		self.masked = true
		self.lack:AddMaskTexture(BTN.Mask(self.frame, k))
	else
		BTN.Mask(self.frame, k)
	end
	self.laid = nil
	if self.style then self:Lay() end
end

function Afford:Lay()
	local gauge, frame = self.gauge, self.frame
	local rim = Skin.BUTTON.rim * self.k
	local bar = self.style == "bar"
	if self.laid == self.style then return end
	self.laid = self.style
	gauge:ClearAllPoints()
	gauge:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", rim, rim)
	if bar then
		gauge:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -rim, rim + Skin.BUTTON.afford.foot * self.k)
	else
		gauge:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -rim, -rim)
	end
	self.track:SetShown(bar)
end

-- In the fill style the gauge is clear and only places the shade and the line. (The gradient reads the colors as it
-- is set: one pair for every button.)
local lineFrom, lineTo = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)
function Afford:Dress(style, color, power)
	self.style = style == "bar" and "bar" or "fill"
	self:Lay()
	local alpha = self.style == "bar" and 1 or 0
	if color == "power" then
		local r, g, b = Shy.Theme.Power(power)
		self.gauge:SetStatusBarColor(r, g, b, alpha)
		lineFrom.r, lineFrom.g, lineFrom.b = r, g, b
		self.line:SetGradient("VERTICAL", lineFrom, lineFrom)
	else
		local r, g, b = Shy.Theme.Accent()
		self.gauge:SetStatusBarColor(r, g, b, alpha)
		lineFrom.r, lineFrom.g, lineFrom.b = B.Ramp(0)
		lineTo.r, lineTo.g, lineTo.b = B.Ramp(1)
		self.line:SetGradient("VERTICAL", lineFrom, lineTo)
	end
end

function Afford:Most(cost)
	if self.most == cost then return end
	self.most = cost
	self.gauge:SetMinMaxValues(Skin.BUTTON.afford.floor, cost)
end

-- power may be secret: handed to the bar, never compared.
function Afford:Value(power, smooth)
	self.gauge:SetValue(power, smooth)
end

function Afford:Show(on)
	on = on and true or false
	local picture = on and self.style ~= "bar"
	if self.on == on and self.picture == picture then return end
	self.on, self.picture = on, picture
	self.gauge:SetShown(on)
	self.lack:SetShown(picture)
	self.edge:SetShown(picture)
	self.line:SetShown(picture)
end

-- With two costs (energy and combo points) your main power wins.
function Skin.Cost(spell)
	if spell == nil or issecretvalue(spell) or not spell then return nil end
	local costs = C_Spell.GetSpellPowerCost(spell)
	if costs == nil or issecretvalue(costs) then return nil end
	local main = UnitPowerType("player")
	local need, kind
	for _, c in ipairs(costs) do
		if not canaccessvalue(c.minCost, c.cost, c.type, c.requiredAuraID, c.hasRequiredAura) then return nil end
		local amount = c.minCost > 0 and c.minCost or c.cost
		if amount > 0 and (c.requiredAuraID == 0 or c.hasRequiredAura) then
			if not issecretvalue(main) and c.type == main then return amount, c.type end
			if not need then need, kind = amount, c.type end
		end
	end
	return need, kind
end
end

function Kit:Frame(owner, opts)
	opts = opts or {}
	local set = Own(self, owner, "frame", function()
		local s = {}
		Add(s, "frame", Sliced(owner, "ARTWORK", 7, Skin.FRAME, FRAME_SLICE))
		return s
	end)
	Fit(set.frame, opts.to or owner, opts.x or 0, opts.y or 0)
	local c = opts.color or C.metal
	set.frame:SetVertexColor(c[1], c[2], c[3])
	return set
end

local EDGES = {
	{ "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
	{ "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" },
}

-- A plate's sunk shadows in the look worn (UI.LookSunk), each its depth on whole pixels, dark at the side it runs along
-- and clear at its inner end. None where the look sinks none.
local SINK_TURN = { { "VERTICAL", false }, { "VERTICAL", true }, { "HORIZONTAL", true }, { "HORIZONTAL", false } }
local function SinkPlate(set, owner)
	local depth, dark, tight, tightDark = UI.LookSunk(set.look or Shy.Theme.Look())
	local per = UI.Per(owner)
	for i, def in ipairs(EDGES) do
		local turn = SINK_TURN[i]
		for j = 1, 2 do
			local t = set.sunk[(i - 1) * 2 + j]
			local d, a = depth, dark
			if j == 2 then d, a = tight, tightDark end
			t:SetShown(d ~= nil)
			if d then
				t[def[3]](t, UI.Px(d, per, 1))
				-- (VERTICAL runs bottom to top, HORIZONTAL left to right: `turn[2]` where the dark end comes first.)
				if turn[2] then Shy.Gradient(t, turn[1], 0, 0, 0, a, 0, 0, 0, 0) else Shy.Gradient(t, turn[1], 0, 0, 0, 0, 0, 0, 0, a) end
			end
		end
	end
end

-- inset: { left, top, right, bottom }.
local function Corner(region, point, owner, inset)
	local x = point:find("LEFT") and inset[1] or -inset[3]
	local y = point:find("TOP") and -inset[2] or inset[4]
	region:SetPoint(point, owner, point, x, y)
end

local function Border(owner, layer, inset, to)
	local edges = {}
	for i, def in ipairs(EDGES) do
		local t = owner:CreateTexture(nil, layer)
		Corner(t, def[1], to, inset)
		Corner(t, def[2], to, inset)
		t[def[3]](t, 1)
		edges[i] = t
	end
	return edges
end

local function LightLine(band)
	local r, g, b = B.Ramp(0)
	local r2, g2, b2 = B.Ramp(1)
	Shy.Gradient(band, "HORIZONTAL", r, g, b, 1, r2, g2, b2, 1)
end

-- The header's line along `under`'s foot: every header's make (UI.HeadLine), worn by the look as every header's
-- line is (UI.LookLine: the riveted trim, a look kind's own, `under` its strip). An owner may lay it elsewhere,
-- or set its thickness itself (UI.LineFit(line, false) first).
function Kit:Line(owner, under)
	local set = Own(self, owner, "line", function()
		local s = {}
		Add(s, "line", UI.HeadLine(owner, under))
		return s
	end)
	UI.LookLine(owner, set.line, Shy.Theme.Look(), under)
	return set
end

-- A lit stretch of a plate's line (UI.LineMark) for a frame of the game's: an open tab's. One per frame and
-- line, put away with the kit's other art. Returns the set; .mark is the mark (shown: the caller says when).
function Kit:Mark(owner, line, color)
	return Own(self, owner, line, function()
		local s = {}
		Add(s, "mark", UI.LineMark(line:GetParent(), line, color))
		return s
	end)
end

-- A dark hatch over the whole bar, aligned with the fill. It is put one sublevel under the fill in
-- the fill's own draw layer, which varies (ARTWORK by default; a unit frame's health bar uses BACKGROUND).
function Kit:Track(statusBar, color)
	local set = Own(self, statusBar, "track", function()
		local s = {}
		local track = Add(s, "track", statusBar:CreateTexture(nil, "ARTWORK", nil, -1))
		track:SetAllPoints(statusBar)
		Skin.Hatch(track)
		return s
	end)
	local fill = statusBar:GetStatusBarTexture()
	if fill then
		local ok, layer, sublevel = Read(fill, "GetDrawLayer")
		if ok then set.track:SetDrawLayer(layer, math.max(-8, sublevel - 1)) end
	end
	if color == "ground" then
		Skin.grounded[set.track] = true
		Skin.GroundTrack(set.track)
		return set
	end
	Skin.grounded[set.track] = nil
	local c = color or C.well
	set.track:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
	return set
end

-- A track on a piece's ground (kit:Track's "ground": the meter's rows): the bar's empty part lays the look's share of
-- the ground over it (its `track`), so a piece full of bars is no more solid than one without. Painted again with the
-- theme.
Skin.grounded = setmetatable({}, { __mode = "k" })
function Skin.GroundTrack(track)
	local c = C.well
	track:SetVertexColor(c[1], c[2], c[3], UI.GroundAlpha() * (UI.LookSays("track") or UI.GROUND.track))
end
Shy:On("SHY_THEME", function()
	for track in pairs(Skin.grounded) do Skin.GroundTrack(track) end
end)

-- A panel's beveled edge and four corner brackets.
local function PanelArt(s, owner, layer, inset, to, brackets)
	local edge = Add(s, "edge", owner:CreateTexture(nil, layer))
	UI.Mipped(edge, UI.EDGE)
	edge:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
	Corner(edge, "TOPLEFT", to, inset)
	Corner(edge, "BOTTOMRIGHT", to, inset)
	s.brackets = {}
	if brackets == false then return end
	for i, def in ipairs(UI.BRACKETS) do
		local t = Add(s, "bracket" .. i, owner:CreateTexture(nil, layer, nil, 1))
		UI.Mipped(t, UI.BRACKET)
		t:SetTexCoord(def[2], def[3], def[4], def[5])
		t:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)   -- always this size; a number in opts.brackets is ignored
		Corner(t, def[1], to, inset)
		s.brackets[i] = t
	end
end

-- A cap bar along the top of `to` (or flipped along its foot): fixed ends, stretched middle,
-- one unit outside the insets.
local function CapArt(s, owner, layer, inset, to, foot)
	local e = UI.CAP_END / 96
	local v0, v1 = 0, 1
	if foot then v0, v1 = 1, 0 end
	local side = foot and "BOTTOM" or "TOP"
	local name = foot and "foot" or "cap"
	local left = Add(s, name .. "Left", owner:CreateTexture(nil, layer, nil, 2))
	left:SetTexCoord(0, e, v0, v1)
	local right = Add(s, name .. "Right", owner:CreateTexture(nil, layer, nil, 2))
	right:SetTexCoord(1 - e, 1, v0, v1)
	local bar = Add(s, name .. "Bar", owner:CreateTexture(nil, layer, nil, 2))
	bar:SetTexCoord(e, 1 - e, v0, v1)
	local proud = { inset[1] - 1, inset[2] - 1, inset[3] - 1, inset[4] - 1 }
	Corner(left, side .. "LEFT", to, proud)
	Corner(right, side .. "RIGHT", to, proud)
	bar:SetPoint("TOPLEFT", left, "TOPRIGHT")
	bar:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	for _, t in ipairs({ left, right, bar }) do
		t:SetTexture(UI.CAP)
		s.caps[#s.caps + 1] = t
	end
	left:SetSize(UI.CAP_END, UI.CAP_H)
	right:SetSize(UI.CAP_END, UI.CAP_H)
end

-- A plate's work is kept on its set (set.plating: what it was last asked, and in what look), so painting it again
-- makes nothing: its alpha, its fill's paint and its redress read from there. One plate is built at a time
-- (Plating.building: its owner, options and whether it wears a look).
local Plating = { building = {} }

function Plating.Alpha(set, a, isGround)
	local p, h = set.plating, set.look
	if h then
		if h.solid and not isGround then return a end
		if h.shadeOn then return UI.LookAlpha(p.look, a, h) end
		return UI.LookGround(p.look, a, h)
	end
	if p.inner then return UI.LookAlpha(p.look, a) end
	if isGround then return UI.GroundAlpha() end
	return a
end

function Plating.Fill(set)
	local p = set.plating
	local fill = p.fill
	local r, g, b, a = UI.LookFill(p.look, fill[1], fill[2], fill[3], Plating.Alpha(set, fill[4] or 1, p.ground))
	local ch = UI.ChromeOf(p.owner)
	if ch then a = a * (ch.role == "header" and ch.headBg or ch.bodyBg) end
	return r, g, b, a
end

function Plating.Repaint(set)
	local p = set.plating
	set.fill:SetColorTexture(Plating.Fill(set))
	if set.headBack then
		local fill = p.fill
		local r, g, b, a = UI.LookFill(p.look, fill[1], fill[2], fill[3], Plating.Alpha(set, 1))
		local ch = UI.ChromeOf(p.owner)
		if ch then a = a * ch.headBg end
		set.headBack:SetColorTexture(r, g, b, a)
	end
end

function Plating.Redress(set)
	local p = set.plating
	if p.kit.own[set] then p.kit:Plate(p.owner, p.opts) end
end

-- A panel plate on screen during play, or a window's (window = true), wears the theme's look: its fill, strip
-- and gloss stand a few sublevels up, leaving the look's shade and halo room under them (UI\Looks.lua, "The
-- looks"). looks = false: an inner piece of a housing, none; looks = { to, inset, fill, head }: fitted to that rect (a
-- plate whose housing is the whole window; `fill` the fill's own inset when it stops short of the edge's). A
-- window's fill and a piece's follow the Background; strip, edge and head stay solid.
function Plating.Build()
	local b = Plating.building
	local owner, opts, looks = b.owner, b.opts, b.looks
	local x, y = opts.x or 0, opts.y or 0
	local inset = opts.inset or { x, y, x, y }
	local s = { edges = {}, hot = {}, brackets = {}, caps = {}, plate = true, plating = {} }
	local to = opts.to or owner
	local fill = Add(s, "fill", owner:CreateTexture(nil, "BACKGROUND", nil, looks and -6 or -8))
	Corner(fill, "TOPLEFT", to, inset)
	Corner(fill, "BOTTOMRIGHT", to, inset)
	local layer = opts.over and "OVERLAY" or "BORDER"
	s.bounds = { owner = owner, to = to, inset = inset }   -- for Kit.Outline
	if opts.panel then
		-- A console piece has brackets only when it has a title.
		local brackets = opts.brackets
		if opts.cap and brackets == nil then brackets = opts.title and UI.BRACKET_SIZE or false end
		PanelArt(s, owner, layer, inset, to, brackets)
		if opts.cap == "both" then CapArt(s, owner, layer, inset, to, true) end
	else
		for i, t in ipairs(Border(owner, layer, inset, to)) do s.edges[i] = Add(s, "edge" .. i, t) end
	end
	if opts.hover then
		for i, t in ipairs(Border(owner, "HIGHLIGHT", inset, to)) do s.hot[i] = Add(s, "hot" .. i, t) end
	end
	-- (Sunk: a soft shadow and a tight one along each side, inside its line, under it.)
	if opts.sunk then
		s.sunk = {}
		local within = { inset[1] + 1, inset[2] + 1, inset[3] + 1, inset[4] + 1 }
		for i, def in ipairs(EDGES) do
			for j = 1, 2 do
				local t = Add(s, "sunk" .. i .. j, owner:CreateTexture(nil, "ARTWORK", nil, j - 2))
				Corner(t, def[1], to, within)
				Corner(t, def[2], to, within)
				t:SetColorTexture(1, 1, 1, 1)
				s.sunk[#s.sunk + 1] = t
			end
		end
	end
	if opts.title then
		local strip = Add(s, "strip", owner:CreateTexture(nil, "BACKGROUND", nil, looks and -2 or -7))
		-- Inside the border: 1 for the thin line, 2 for a panel's rim (must match UI.Panel).
		local rim = opts.panel and 2 or 1
		strip:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + rim, -inset[2] - rim)
		strip:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - rim, -inset[2] - rim)
		-- A console piece's `title` is its whole header height, top edge to line.
		strip:SetHeight((opts.panel and opts.cap) and opts.title - rim or opts.title)
		-- Its middle (UI.OnHead), from `to`'s top: a piece on screen keeps a console piece's lip, a window a
		-- window's (opts.lip: kit:Head's).
		s.headTo = to
		local stripH = strip:GetHeight()
		s.headStripTop = inset[2] + rim
		s.headStripH = stripH
		s.headLine = s.headStripTop + stripH
		-- (From the plate's own top edge, which stands inset[2] under `to`'s: above it where the plate grows up.)
		s.headY = inset[2] + UI.HeadMiddle(rim, stripH,
			opts.lip or ((opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip))
		if opts.panel then
			local gloss = Add(s, "gloss", owner:CreateTexture(nil, "BACKGROUND", nil, looks and -1 or -6))
			gloss:SetAllPoints(strip)
			UI.Mipped(gloss, UI.GLOSS)
		end
		Add(s, "line", UI.HeadLine(owner, strip))
	end
	if opts.band then
		local band = Add(s, "band", owner:CreateTexture(nil, "BACKGROUND", nil, looks and -2 or -7))
		band:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + 1, -inset[2] - 1)
		band:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - 1, -inset[2] - 1)
		band:SetHeight(opts.band)
		band:SetColorTexture(1, 1, 1, 1)
	end
	if opts.icon then
		local icon = Add(s, "icon", owner:CreateTexture(nil, "ARTWORK"))
		icon:SetPoint("CENTER", fill, "CENTER", 0, 0)
	end
	if opts.label then
		local label = Add(s, "label", owner:CreateFontString(nil, "OVERLAY"))
		UI.TitleFace(label, opts.labelSize or UI.TYPE.title)
		label:SetPoint("CENTER", fill, "CENTER", 0, 0)
		label:SetText(opts.label)
	end
	-- The other looks' regions last, after the forged make's (whose places in the set are kept).
	if looks then
		local fit = type(opts.looks) == "table" and opts.looks or nil
		s.look = UI.LookBuild(owner, fit and fit.to or to, fit and fit.inset or inset, function(name, region)
			Add(s, "look" .. name, region)
			owned[region] = true   -- (a rivet is made when the plate's size calls for it, after the set is owned)
		end)
		local forged = { s.edge }
		for _, t in ipairs(s.brackets) do forged[#forged + 1] = t end
		for _, t in ipairs(s.caps) do forged[#forged + 1] = t end
		s.look.forged = forged
		s.look.brackets = s.brackets   -- (the forged make's corner accents: UI.LookCorners)
		s.look.solid = not (opts.hud or opts.cap)
		-- A housing on screen, as UI.Panel's `cap`: a look may ground it (the game's own stands it on its rock).
		s.look.cap = (opts.cap and opts.hud) and true or nil
		s.look.mini = opts.mini == true   -- the look's mini border (its own simpler, smaller make: h.mini)
		s.look.read = opts.read == true   -- read at a glance over the world (UI.Panel's `read`)
		-- (What the piece is, and whether it asked for the tooltip's fill: UI.Panel's `is` and its notice.)
		s.look.is = opts.is
		s.look.notice = opts.fill ~= nil and opts.fill == UI.colors.tip
		-- (`fill`: the fill's own inset in the plate's rect, when it stops short of the edge's: under a head.)
		if fit then s.look.fitTo, s.look.fitInset = to, fit.fill or inset end
		-- Its head (the zones, UI.LOOK_ZONES): its strip down to its line's foot (a console piece's `title` is
		-- the whole header, edge to line); a plate fitted to another rect says its own (`looks.head`).
		local rim = opts.panel and 2 or 1
		s.look.zoneHead = (fit and fit.head) or (opts.title and not fit and ((opts.panel and opts.cap) and opts.title or rim + opts.title) + UI.LINE) or 0
		-- The forged make's edge drawn crisp with the look's own, the strip inside it on the same pixels (its line
		-- hangs from the strip's foot): UI.LookLay, UI.HeadParts.
		if s.edge and not fit then
			UI.LookWear(s.edge, UI.EDGE, nil, nil, UI.EDGE_SLICE)
			UI.LookLay(s.look, s.edge, 0)
		end
		if s.strip then
			-- (A piece of a kind, as made: a header its kind's dress makes taller grows from here, UI.HeadFit.)
			if opts.is then
				s.look.headStripTop, s.look.headStripH0 = s.headStripTop, s.headStripH
				s.look.headLip = opts.lip or ((opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip)
			end
			UI.HeadParts(s.look, { strip = s.strip, to = to, inset = inset, rim = rim, height = s.headStripH, under = true })
			-- The head's own ground under the strip, at the fill's sublevel: as solid as at full Background
			-- (UI.Panel's). Made last, so the places in the set stay as they were.
			local back = Add(s, "headBack", owner:CreateTexture(nil, "BACKGROUND", nil, -6))
			back:SetAllPoints(s.strip)
		end
		-- (Its fill painted again from what it was last asked: Kin.Refill, a shade showing or going.)
		s.look.plateSet = s
		s.look.fillPaint = function() return Plating.Fill(s) end
		s.look.repaint = function() Plating.Repaint(s) end
	end
	s.redress = function() Plating.Redress(s) end
	return s
end

function Kit:Plate(owner, opts)
	opts = opts or NO_OPTS
	local b = Plating.building
	b.owner, b.opts = owner, opts
	b.looks = opts.panel and opts.looks ~= false and (opts.hud or opts.cap or opts.window or opts.looks) and true or false
	local set = Own(self, owner, opts.key or "plate", Plating.Build)
	-- hud: fill at the Background; edge, strip and gloss solid (Theme.lua).
	local hud = opts.hud and true or false
	set.paintedAt = themed
	if set.look then set.look.owed = nil end
	-- With a look, the fill takes the look's ground (UI.LookFillAlpha: solved against its shade while that shows), the
	-- strip and gloss its opacity, each dressed again when it changes. An inner piece on screen (the damage meter's
	-- head) takes its housing's, the theme's look, as every header does.
	local inner = hud and opts.panel and opts.looks == false
	local look = (set.look or inner) and Shy.Theme.Look() or Shy.Theme.LOOK_DEFAULT
	local fill = opts.fill or ((hud or opts.window) and C.hud) or (opts.panel and C.panel) or UI.colors.bg
	local ground = fill == C.hud
	local p = set.plating
	p.kit, p.owner, p.opts, p.look, p.fill, p.ground, p.inner = self, owner, opts, look, fill, ground, inner
	-- (Its color kept on the housing, as UI.SetFill keeps a panel's: a look laying a ground in it paints it so; painted
	-- again when its shade shows or goes, Kin.Refill.)
	Plating.Repaint(set)
	if set.look and set.look.refill then set.look.refill() end
	for _, t in ipairs(set.edges) do Paint(t, opts.border or C.edge) end
	if set.edge then
		local c = opts.border or (hud and C.hudMetal) or C.metal
		set.edge:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
		-- The bracket art is white, so the accent is used untinted (as in UI.Panel).
		local r, g, b = Shy.Theme.Accent()
		for _, t in ipairs(set.brackets) do t:SetVertexColor(r, g, b, c[4] or 1) end
		for _, t in ipairs(set.caps) do t:SetVertexColor(C.metal[1], C.metal[2], C.metal[3], c[4] or 1) end
		if set.look then
			-- Held since its look dressed it, in the same look, options, metal and font (only the colors changed): its
			-- art given back, as a housing's is. Else dressed whole.
			local h, font = set.look, Shy.Theme.FontShown()
			local painted = Shy.Theme.Painted()
			if set.kept and h.look == look and h.stamp == Shy.Theme.LookStamp() and h.plateMetal == c and h.plateFont == font then
				-- (Painted again with nothing of the theme's changed: nothing to give back.)
				if h.platePainted ~= painted then UI.LookRestore(h) end
			else
				-- (Its options filled in place: a swap dresses every plate.)
				local with = set.dressWith or {}
				set.dressWith = with
				with.fill, with.fitTo, with.fitInset, with.forged, with.metal = set.fill, h.fitTo, h.fitInset, h.forged, c
				with.gloss, with.line, with.strip = set.gloss, set.line, set.strip
				UI.LookDress(h, look, with)
				h.plateMetal, h.plateFont = c, font
			end
			h.platePainted = painted
			-- (A look laying its own ground puts the head's away with the fill.)
			if set.headBack then set.headBack:SetAlpha(set.fill:GetAlpha()) end
			set.kept = true
			looked[set] = true
		elseif opts.panel and opts.looks == false then
			-- An inner piece of a housing wearing a look: its forged make (edge, brackets, caps) is the housing's,
			-- put away with it in the other looks; in Forged its owner says what shows.
			local wear = Shy.Theme.Look()
			if not UI.LookSays("forged", wear) then
				set.edge:Hide()
				for _, t in ipairs(set.brackets) do t:Hide() end
				for _, t in ipairs(set.caps) do t:Hide() end
			end
			-- Its strip and its line are the housing's too (painted below, by the housing's look).
			if set.line then UI.LookLine(owner, set.line, wear, set.strip) end
			set.wore = wear
			-- Dressed again with the look, as the housing is (set.redress).
			looked[set] = true
		end
	end
	for _, t in ipairs(set.hot) do Paint(t, C.hover) end
	if set.sunk then SinkPlate(set, owner) end
	-- The title strip by look (UI.LookStrip): a plate wearing one, or an inner piece of a housing wearing one.
	local stripLook = set.look and look or (opts.panel and opts.looks == false and Shy.Theme.Look()) or Shy.Theme.LOOK_DEFAULT
	local headBg = UI.ChromeScale(owner, "headBg")
	if set.strip then
		local c = hud and C.hudStrip or C.strip
		local r, g, b, a = UI.LookStrip(stripLook, c[1], c[2], c[3], Plating.Alpha(set, c[4] or 1))
		set.strip:SetColorTexture(r, g, b, a * headBg)
	end
	if set.gloss then
		set.gloss:SetAlpha(Plating.Alpha(set, hud and C.hudStrip[4] or 1) * headBg)
		set.gloss:SetShown((select(5, UI.LookStrip(stripLook, 0, 0, 0, 1))))
	end
	-- A plate wearing no look of its own (a list's panel) still wears the theme's line.
	if set.line and not set.look and not (opts.panel and opts.looks == false) then
		UI.LookLine(owner, set.line, Shy.Theme.Look(), set.strip)
	end
	if set.band then LightLine(set.band) end
	if set.label then set.label:SetTextColor(C.text[1], C.text[2], C.text[3]) end
	if set.icon then
		UI.Mipped(set.icon, opts.icon)
		set.icon:SetSize(opts.iconSize or 12, opts.iconSize or 12)
		set.icon:SetVertexColor(C.glyph[1], C.glyph[2], C.glyph[3])
	end
	if UI.ChromeOf(owner) then Skin.ApplyPlateChrome(set) end
	return set
end

-- Applies per-piece chrome opacity multipliers to a Kit:Plate set (never touches Kit:Key buttons).
function Skin.ApplyPlateChrome(set)
	local p = set and set.plating
	if not p then return end
	local owner, opts = p.owner, p.opts
	local ch = UI.ChromeOf(owner)
	local isHeader = ch and ch.role == "header"
	local borderM = ch and (isHeader and ch.headBorder or ch.bodyBorder) or 1
	local headBg = ch and ch.headBg or 1
	Plating.Repaint(set)
	if set.look then
		if set.look.refill then set.look.refill() end
		UI.LookChrome(set.look)
	else
		UI.ScaleChrome(set.edge, borderM)
		for _, t in ipairs(set.edges or {}) do UI.ScaleChrome(t, borderM) end
		for _, t in ipairs(set.brackets or {}) do UI.ScaleChrome(t, borderM) end
		for _, t in ipairs(set.caps or {}) do UI.ScaleChrome(t, borderM) end
		for _, t in ipairs(set.sunk or {}) do UI.ScaleChrome(t, borderM) end
		if set.band then UI.ScaleChrome(set.band, headBg) end
	end
	local hud = opts and opts.hud and true or false
	local stripLook = set.look and p.look or (opts and opts.panel and opts.looks == false and Shy.Theme.Look()) or Shy.Theme.LOOK_DEFAULT
	if set.strip then
		local c = hud and C.hudStrip or C.strip
		local r, g, b, a = UI.LookStrip(stripLook, c[1], c[2], c[3], Plating.Alpha(set, c[4] or 1))
		set.strip:SetColorTexture(r, g, b, a * headBg)
	end
	if set.gloss then
		set.gloss:SetAlpha(Plating.Alpha(set, hud and C.hudStrip[4] or 1) * headBg)
	end
	if set.line then UI.LineChrome(set.line) end
end

function Skin.ApplyChrome(owner)
	local sets = owner and made[owner]
	if not sets then return end
	for _, set in pairs(sets) do
		if set.plating then
			Skin.ApplyPlateChrome(set)
		elseif set.line then
			UI.LineChrome(set.line)
		end
	end
end

function Skin.HasPlate(owner, includePlain)
	local sets = owner and made[owner]
	if not sets then return false end
	for _, set in pairs(sets) do
		if set.plating and (set.look ~= nil or set.sunk ~= nil or includePlain) then return true end
	end
	return false
end

function Skin.PlateHasHeader(owner)
	local sets = owner and made[owner]
	if not sets then return false end
	for _, set in pairs(sets) do
		if set.plating and set.strip ~= nil then return true end
	end
	return false
end

-- A button of the game's in the family's make (UI.Button's): the face, gloss and edge under its words, and in
-- its HIGHLIGHT layer, which the game shows under the mouse while it is in use, the hot edge, the accent's
-- wash and light along its top. Held, the face darkens (a post-hook, idle once the kit lets it go).
-- primary = true: the accent's deep shade in the hot edge, lit along its top; on = true: lit at rest (a tool in
-- use), the hot edge and a softer light. opts: inset, key, primary, on,
-- size = the plate a square this size whatever the button's own (the game's are 24, 28, 32 or a frame's width), its
-- middle at the middle of the inset's rect: the inset then only places it. Buttons standing together (a header's) take
-- one size this way, never one worked out from each button's art.
-- icon = a glyph's file in the middle (iconSize, 12): dim at rest, the head's ink under the mouse (a twin in
-- the HIGHLIGHT layer). The set's .icon and .iconHot are those two; set:Turn(radians) turns both and
-- set:Stand(point, ...) stands both elsewhere. label = words in the middle instead (labelSize, 12), the same way.
-- (Its stack is our own button's, a few sublevels down: the face at FACE, what lies under it at UNDER.)
local KEY_LIGHT, KEY_ON, KEY_WASH = 0.9, 0.3, 0.08   -- light along its top: the primary's, on; the hover's wash
local KEY_SUB = { UNDER = -8, FACE = -7, TEXTURE = -6, SHEEN = -5, GLOSS = -4 }
-- (Theme.Letter's two asks for a key's words, by whether the look lifts them: read at once, never kept.)
KEY_SUB.LETTER = { [true] = { least = "shadow" }, [false] = { least = false } }
-- A look's own art (UI.KEY_ART): where each of its pieces is drawn.
KEY_SUB.ART = { face = { "BACKGROUND", KEY_SUB.FACE }, form = { "BACKGROUND", KEY_SUB.GLOSS }, prime = { "BACKGROUND", -3 }, on = { "BACKGROUND", -2 },
	key = { "BORDER", 1 }, run = { "BORDER", 2 }, off = { "BORDER", 4 }, over = { "ARTWORK", 2 } }

local function KeyLight(s, name, owner, layer, sub, plate)
	local t = Add(s, name, owner:CreateTexture(nil, layer, nil, sub))
	UI.Mipped(t, UI.LIGHT)
	t:SetBlendMode("ADD")
	t:SetPoint("TOPLEFT", plate, "TOPLEFT", 3, 1)
	t:SetPoint("TOPRIGHT", plate, "TOPRIGHT", -3, 1)
	t:SetHeight(9)
	return t
end

local function KeyFace(s)
	local make = s.shyKeyMake or UI.KeyMake(Shy.Theme.Look())
	local fill = s.primary and UI.colors.fill or UI.colors.bgHot
	-- The face in the look's make (leaning, clear, the primary its own way), held darker. (Kept on the set: a hover or
	-- a press makes nothing.)
	local face = UI.KeyFaceOf(s, make, fill, s.primary, s.held)
	Shy.Theme.Tint(s.fill, face)
	-- (In a look's own art the face is the art's: the plate under it stays where it is, unseen.)
	if s.artFace and s.shyArt then Shy.Theme.Tint(s.artFace, face) end
	s.fill:SetAlpha(s.shyArt and 0 or 1)
	-- (The gloss's strength in its tint: the region's own alpha is what fades it.)
	local gloss = type(make.gloss) == "number" and make.gloss or 0.18
	s.gloss:SetVertexColor(1, 1, 1, s.held and gloss / 3 or gloss)
	s.gloss:SetShown(make.gloss and true or false)   -- the look's finish: glossed or matte
	s.inset:SetShown(s.held == true)                 -- held: the face pushed below its edge
	-- The light round it (Eclipse's): a little at rest, up under the mouse, steadier on, as on our own.
	if s.halo and make.halo then
		local hover = UI.KeyHover(make)
		local a = (s.held and 0.3) or (s.over and (hover.halo or 0.6)) or ((s.on or s.primary) and 0.35) or make.haloRest or 0
		if s.primary and make.prime == "halo" then a = 1 end
		s.halo:SetAlpha(a)
	end
	-- The look's own art for the state: no easing here, the game shows a hover at once.
	if s.artForm then
		local live = not s.owner.IsEnabled or s.owner:IsEnabled()
		UI.KeyArtMark(s, true, (s.over and not s.held and live) and 1 or 0, s.held and 1 or 0, s.on == true, s.primary == true, not live)
	end
end

-- The look's button make on a game button's set (UI.KEY_MAKES): the edge and its hot twin in the make's art, its
-- face's texture, the light round it (the eclipse's) and its brackets in the HIGHLIGHT layer the game shows under
-- the mouse, its seam and rivets at rest; the edge's color at rest the make's. Again whenever the look changes.
local keys = setmetatable({}, { __mode = "k" })   -- set -> the kit holding it

-- A forged button's brackets: in the hot color under the mouse and on the primary or a button on, at rest dim in
-- the steel (as its make keeps them).
local function KeyBrackets(set)
	local make = set.shyKeyMake
	local owner = set.owner
	local hot = (set.over and (not owner.IsEnabled or owner:IsEnabled())) or set.primary or set.on
	for _, t in ipairs(set.brackets or {}) do
		t:SetShown(make ~= nil and make.trim == "bracket" and (hot or make.bracketRest ~= nil))
		if hot then Shy.Theme.Tint(t, UI.colors.hot, 1) else Shy.Theme.Tint(t, Shy.Theme.skin.metal, make and make.bracketRest or 0) end
	end
end

-- Keys lit under the mouse, looked at every frame while any is: one the mouse has left, or hidden, goes back to rest
-- even when no OnLeave told it. (The game's menus set a button's hover scripts again as they fill; a hook can be
-- lost there.) Resting as soon as none is lit.
local hovered = {}
local hoverWatch = CreateFrame("Frame")
hoverWatch:Hide()
hoverWatch:SetScript("OnUpdate", Shy.Clocked("skin: a key under the mouse", function(self)
	for set in pairs(hovered) do
		local owner = set.owner
		local here = owner:IsVisible() and owner:IsMouseOver()
		if issecretvalue(here) then here = true end
		if not set.over then
			hovered[set] = nil
		elseif not here then
			hovered[set] = nil
			set.Rest()
		end
	end
	if not next(hovered) then self:Hide() end
end))

-- A make's pieces on a set, made the first time a make wears them: a texture over the face and the riveted sheen,
-- the eclipse's light round it and the forged brackets (in the HIGHLIGHT layer: under the mouse), a seam, rivets.
-- Each is the set's own (put away with it on Restore, shown again when the kit takes it back).
local function KeyPiece(set, name, layer, sub)
	local t = set[name]
	if not t then
		t = Add(set, name, set.owner:CreateTexture(nil, layer, nil, sub))
		owned[t] = true
	end
	return t
end
local function KeyPieces(set, make)
	local M, fill = UI.KEY_MEASURES, set.fill
	if (make.grain or make.brushed or make.frost) and not set.face then
		local face = KeyPiece(set, "face", "BACKGROUND", KEY_SUB.TEXTURE)
		face:SetPoint("TOPLEFT", fill, "TOPLEFT", M.FACE_IN, -M.FACE_IN)
		face:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -M.FACE_IN, M.FACE_IN)
	end
	if make.brushed and not set.sheen then
		local sheen = KeyPiece(set, "sheen", "BACKGROUND", KEY_SUB.SHEEN)
		sheen:SetAllPoints(set.face)
		UI.Mipped(sheen, UI.LookArt.METAL_SHEEN)
		sheen:SetVertexColor(1, 1, 1, 0.35)
	end
	-- (Behind the face, as on our own: only what gets round its edge is seen.)
	if make.halo and not set.halo then
		local halo = KeyPiece(set, "halo", "BACKGROUND", KEY_SUB.UNDER)
		UI.Mipped(halo, UI.KEY_HALO)
		halo:SetTextureSliceMargins(M.HALO_SLICE, M.HALO_SLICE, M.HALO_SLICE, M.HALO_SLICE)
		halo:SetPoint("TOPLEFT", fill, "TOPLEFT", -M.HALO, M.HALO)
		halo:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", M.HALO, -M.HALO)
		halo:SetBlendMode("ADD")
		Shy.Theme.Tint(halo, Shy.Theme.Accent, 1)
	end
	if make.trim == "bracket" and not set.brackets then
		set.brackets = {}
		for i, corner in ipairs(UI.BRACKETS) do
			local t = KeyPiece(set, "bracket" .. i, "BORDER", 3)
			UI.Mipped(t, UI.KEY_BRACKET)
			t:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
			t:SetSize(M.BRACKET, M.BRACKET)
			t:SetPoint(corner[1], fill, corner[1])
			set.brackets[i] = t
		end
		-- (Lit under the mouse, dim in the steel at rest: KeyBrackets, from the key's own hover.)
	end
	if make.foot and not set.footBand then
		local band = KeyPiece(set, "footBand", "BACKGROUND", KEY_SUB.SHEEN)
		band:SetColorTexture(1, 1, 1, 1)
		band:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", M.FACE_IN, M.FACE_IN)
		band:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -M.FACE_IN, M.FACE_IN)
		band:SetHeight(M.FOOT)
	end
	if make.trim == "rivet" and not set.shyStuds then
		set.shyStuds = {}
		for i = 1, 4 do
			local t = KeyPiece(set, "stud" .. i, "BORDER", 2)
			t:SetTexture(UI.LookArt.RIVET)
			set.shyStuds[i] = t
		end
	end
end

-- A game button's glyph and words held to read on its face (the contrast floor: at rest the dim ink on the face,
-- under the mouse the head's on the face under the accent's wash and the hover's lift, the color where it stands),
-- its glyph's shadow as dark as the look lifts it.
local function KeyInks(set)
	local Theme, M = Shy.Theme, UI.KEY_MEASURES
	local make = set.shyKeyMake or UI.KeyMake(Theme.Look())
	-- (Each color function kept on the set: a look worn again makes nothing.)
	local face = UI.KeyFaceOf(set, make, set.primary and UI.colors.fill or UI.colors.bgHot, set.primary, false)
	local rest = UI.KeySeenOf(set, set.owner, face, 0)
	local hot = UI.KeySeenOf(set, set.owner, face, KEY_WASH + (UI.KeyHover(make).lift or 0))
	-- (The ink keeps the side, light or dark, its face wants at rest: under the mouse it never flips.)
	local polar = UI.KeyPolar(rest)
	if set.icon then
		Theme.Tint(set.icon, UI.KeyFloorOf(set, UI.colors.dim, rest, M.GLYPH_LC, polar))
		Theme.Tint(set.iconHot, UI.KeyFloorOf(set, UI.colors.head, hot, M.GLYPH_LC, polar))
		local lift = UI.KeyLift(make)
		set.iconShade:SetVertexColor(0, 0, 0, lift)
		set.iconShade:SetShown(lift > 0 and set.icon:GetTexture() ~= nil)
	end
	if set.label then
		Theme.Ink(set.label, UI.KeyFloorOf(set, UI.colors.dim, rest, Theme.LC_LABEL, polar))
		Theme.Ink(set.labelHot, UI.KeyFloorOf(set, UI.colors.head, hot, Theme.LC_LABEL, polar))
		-- Its words in the theme's text effect, at least a shadow where the look lifts what stands on its buttons.
		local least = KEY_SUB.LETTER[UI.KeyLift(make) > 0]
		Theme.Letter(set.label, least)
		Theme.Letter(set.labelHot, least)
	end
end

-- What a look's make adds to a button (its `build`: Grove's light inside the vine, Heritage's red button) is laid on
-- a frame of ours over the plate, its host: the make keeps its pieces and state there, sizes them by it and hooks
-- its size, so nothing of ours is written on the game's button. Each piece is then drawn by the button itself
-- (re-parented), under its words and over the plate's face. Built once a make; another make's put away.
local function KeyHost(set)
	if set.host then return set.host end
	local owner = set.owner
	local host = CreateFrame("Frame", nil, owner)
	host:SetAllPoints(set.fill)
	-- (Out of use as the button is: a make draws the game's disabled art from this.)
	function host.IsEnabled() return not owner.IsEnabled or owner:IsEnabled() end
	set.host = host
	return host
end

local function KeyHideOwn(set)
	local built = set.host and set.host.shyBuilt
	if not built then return end
	for _, regions in pairs(built) do
		for _, t in ipairs(regions) do t:Hide() end
	end
end

local function KeyBuilt(set, make)
	if not make.build then
		KeyHideOwn(set)
		return
	end
	local host = KeyHost(set)
	host.shyKeyMake = make
	host.shyBuilt = host.shyBuilt or {}
	if not host.shyBuilt[make] then
		local parts = make.build(host) or {}
		host.shyBuilt[make] = parts
		for _, t in ipairs(parts) do
			t:SetParent(set.owner)
			-- (Laid for our own button, whose face is at sublevel 0: what goes under that face goes under this one.)
			local layer, sub = t:GetDrawLayer()
			if layer == "BACKGROUND" and (sub or 0) < 0 then t:SetDrawLayer("BACKGROUND", KEY_SUB.UNDER) end
			set.built = (set.built or 0) + 1
			Add(set, "built" .. set.built, t)
		end
	end
	for other, regions in pairs(host.shyBuilt) do
		for _, t in ipairs(regions) do t:SetShown(other == make) end
	end
end

-- The make's marks for the state the button is in (under the mouse or on, held, the primary).
local function KeyMarks(set)
	local make = set.shyKeyMake
	if make and make.mark and set.host then make.mark(set.host, set.over or set.on, set.held, set.primary) end
end

-- A look whose button is all its own art (Heritage's red button): the plate put away, the make's art worn and
-- marked for hover and press. Only on a text button that asks (opts.own): other kit:Key buttons wear forged there.
local function KeyOwnArt(set, make)
	KeyBuilt(set, make)
	for _, name in ipairs({ "fill", "edge", "gloss", "light", "lift", "wash", "hot", "glow", "inset", "face", "sheen", "halo" }) do
		if set[name] then set[name]:Hide() end
	end
	UI.KeyArtWear(set, nil)
	KeyMarks(set)
end

local function KeyMake(set)
	local Theme = Shy.Theme
	local make = UI.KeyMake(Theme.Look())
	-- A make all of the game's own art: on a header close (opts.own) it is worn; other game buttons keep forged.
	if make.own and not set.allowOwn then make = UI.KeyMake(Theme.LOOK_DEFAULT) end
	set.shyKeyMake, set.keyLook, set.keyStamp = make, Theme.Look(), Theme.LookStamp()
	if make.own and set.allowOwn then
		KeyOwnArt(set, make)
		return
	end
	-- (Back from a look whose own art it wore: the plate's pieces it hid shown again.)
	KeyBuilt(set, make)
	set.fill:Show()
	set.edge:Show()
	set.wash:Show()
	local M = UI.KEY_MEASURES
	local m = make.edge[2]
	local w, h = set.fill:GetSize()
	if w and h and not issecretvalue(w) and not issecretvalue(h) and w > 0 and h > 0 then m = math.min(m, math.floor(math.min(w, h) / 2)) end
	-- The look's own art (its edge and the hot twin, the light on its face, its hover, its press), or an edge a
	-- texel a unit.
	local art = UI.KeyArt(make)
	UI.KeyArtSlice(set, "edge", art, "Edge", make.edge[1], m)
	UI.KeyArtSlice(set, "hot", art, "Edge", make.edge[1], m)
	UI.KeyArtSlice(set, "inset", art, "Held", UI.KEY_INSET, UI.KEY_SLICE)
	UI.KeyArtSlice(set, "lift", art, "Face", UI.KEY_FACE, UI.KEY_SLICE)
	UI.KeyArtSlice(set, "wash", art, "Face", UI.KEY_FACE, UI.KEY_SLICE)
	-- (Its maker of art pieces made once and kept on it.)
	local new = set.shyKeyArtNew
	if art and not new then
		new = function(key, kind)
			local at = KEY_SUB.ART[kind]
			return KeyPiece(set, key, at[1], at[2])
		end
		set.shyKeyArtNew = new
	end
	UI.KeyArtWear(set, art, art and new)
	local lit = set.primary or set.on
	Theme.Tint(set.edge, UI.KeyRim(make, lit, Theme.skin.metal, art))
	local hot = make.hot == true
	if art and art.hot ~= nil then hot = art.hot == true end
	set.hot:SetShown(hot)
	-- Its hover as the make has it (UI.KeyHover): a lift of its color over the face, light along its top, the
	-- accent's wash (none where the make says none: paper isn't lit, a slab stays dark).
	local hover = UI.KeyHover(make)
	Theme.Tint(set.lift, hover.color or UI.KEY_MEASURES.WHITE, 1)
	set.lift:SetAlpha(hover.lift or 0)
	set.lift:SetShown((hover.lift or 0) > 0)
	Theme.Tint(set.glow, Theme.light, hover.light or 0.4)
	set.glow:SetShown(not art and not set.primary and (hover.light or 0.4) > 0)
	Theme.Tint(set.wash, Theme.AccentSolid, set.primary and KEY_WASH * 0.7 or KEY_WASH)
	KeyPieces(set, make)
	if set.halo then
		if art and art.halo then
			UI.KeyArtSlice(set, "halo", art, "Halo")
		elseif set.halo.shyArt then
			UI.KeyArtSlice(set, "halo", nil, nil, UI.KEY_HALO, M.HALO_SLICE)
			set.halo:ClearAllPoints()
			set.halo:SetPoint("TOPLEFT", set.fill, "TOPLEFT", -M.HALO, M.HALO)
			set.halo:SetPoint("BOTTOMRIGHT", set.fill, "BOTTOMRIGHT", M.HALO, -M.HALO)
		end
	end
	local file = (make.face and make.face()) or (make.grain and UI.LookArt.GRAIN) or (make.brushed and UI.LookArt.BRUSHED) or (make.frost and UI.FROST) or nil
	if file then
		UI.Mipped(set.face, file, "REPEAT", "REPEAT")
		set.face:SetHorizTile(true)
		set.face:SetVertTile(true)
		set.face:SetVertexColor(1, 1, 1, make.grain and make.grain * (set.primary and 0.5 or 1) or make.frost or 1)
	end
	if set.face then set.face:SetShown(file ~= nil) end
	if set.sheen then set.sheen:SetShown(make.brushed == true) end
	if set.halo then set.halo:SetShown(make.halo == true) end
	if set.footBand then
		set.footBand:SetShown(make.foot ~= nil)
		if make.foot then Shy.Gradient(set.footBand, "VERTICAL", 0, 0, 0, make.foot, 0, 0, 0, 0) end
	end
	KeyBrackets(set)
	-- At rest a light along its top where the make keeps one (Glass), unless lit already.
	if not lit then
		set.light:SetShown((make.rest or 0) > 0)
		Theme.Tint(set.light, Theme.light, make.rest or 0)
	else
		set.light:Show()
	end
	-- (A look's own art lights itself.)
	if art then set.light:Hide() end
	set.shyPlate = true
	UI.KeyLay(set)
	KeyFace(set)
	KeyInks(set)
	KeyMarks(set)
end
-- A key made for another look, that no listener made again (its kit's paint does), once they all have had their turn:
-- in turns when in sight (Shy.Turns), else as it comes into sight.
local function Unmade(set)
	local kit = keys[set]
	if kit and kit.own[set] and (set.keyLook ~= Shy.Theme.Look() or set.keyStamp ~= Shy.Theme.LookStamp()) then KeyMake(set) end
end
Shy:After("SHY_THEME", function()
	local look, stamp, rank = Shy.Theme.Look(), Shy.Theme.LookStamp(), Shy.Turns.RANK.piece
	for set, kit in pairs(keys) do
		if (set.keyLook ~= look or set.keyStamp ~= stamp) and kit.own[set] then
			-- (On an aura's button shut to us now: made again once auras are told, nothing asked of it meanwhile.)
			if set.scriptless and Shy.Sealed(set.owner) then
				Shy.WhenSeen(set.owner, set, Unmade)
			else
				Shy.Turns.Seen(set.fill, Unmade, set, rank)
			end
		end
	end
end)

function Kit:Key(owner, opts)
	opts = opts or {}
	local inset = opts.inset or { 0, 0, 0, 0 }
	local kit = self
	local set = Own(self, owner, opts.key or "key", function()
		local s = { plate = true }
		-- The face is the plate: every other piece stands on it.
		local fill = Add(s, "fill", Sliced(owner, "BACKGROUND", KEY_SUB.FACE, UI.KEY_FACE, UI.KEY_SLICE))
		if opts.size then
			fill:SetPoint("CENTER", owner, "CENTER", (inset[1] - inset[3]) / 2, (inset[4] - inset[2]) / 2)
			fill:SetSize(opts.size, opts.size)
		else
			Corner(fill, "TOPLEFT", owner, inset)
			Corner(fill, "BOTTOMRIGHT", owner, inset)
		end
		local function Piece(name, file, layer, sub)
			local t = Add(s, name, Sliced(owner, layer, sub, file, UI.KEY_SLICE))
			t:SetAllPoints(fill)
			return t
		end
		-- The gloss from just under the top edge to the middle.
		local gloss = Add(s, "gloss", owner:CreateTexture(nil, "BACKGROUND", nil, KEY_SUB.GLOSS))
		UI.Mipped(gloss, UI.GLOSS)
		gloss:SetPoint("TOPLEFT", fill, "TOPLEFT", 3, -2)
		gloss:SetPoint("BOTTOMRIGHT", fill, "RIGHT", -3, 0)
		Piece("edge", UI.KEY_EDGE, "BORDER", 0)
		KeyLight(s, "light", owner, "ARTWORK", 0, fill)
		Piece("lift", UI.KEY_FACE, "HIGHLIGHT", -1)
		Piece("wash", UI.KEY_FACE, "HIGHLIGHT", 0)
		Piece("hot", UI.KEY_EDGE, "HIGHLIGHT", 1)
		KeyLight(s, "glow", owner, "HIGHLIGHT", 2, fill)
		-- A press (every make); what else a look's make wears is made the first time it is worn (KeyMake).
		Piece("inset", UI.KEY_INSET, "ARTWORK", 1)
		s.inset:Hide()
		s.owner, s.kit, s.shyPlateOf = owner, kit, fill
		-- (A frame the game shows with a secret takes no script of ours: the game would refuse to show it.)
		s.scriptless = Shy.IsScriptless and Shy.IsScriptless(owner) or nil
		if not s.scriptless then
			-- Laid again a frame later too: a game menu lays its buttons after they show, and the plate's size
			-- read inside this script can still be the old one.
			local function Relay()
				s.relayOwed = nil
				if kit.own[s] then UI.KeyLay(s) end
			end
			owner:HookScript("OnSizeChanged", function()
				if not kit.own[s] then return end
				UI.KeyLay(s)
				if not s.relayOwed then
					s.relayOwed = true
					C_Timer.After(0, Relay)
				end
			end)
		end
		if opts.icon then
			for _, piece in ipairs({ { "icon", "OVERLAY" }, { "iconHot", "HIGHLIGHT" } }) do
				local t = Add(s, piece[1], owner:CreateTexture(nil, piece[2], nil, 3))
				t:SetPoint("CENTER", s.fill, "CENTER")
				UI.Concentric(t)
			end
			-- Its glyph lifted off the face: a dark copy under it, a unit down and right, following it.
			local shade = Add(s, "iconShade", owner:CreateTexture(nil, "OVERLAY", nil, 2))
			shade:SetPoint("TOPLEFT", s.icon, "TOPLEFT", 1, -1)
			shade:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 1, -1)
			function s:Turn(radians)
				self.icon:SetRotation(radians)
				self.iconHot:SetRotation(radians)
				self.iconShade:SetRotation(radians)
			end
			function s:Stand(...)
				for _, t in ipairs({ self.icon, self.iconHot }) do
					t:ClearAllPoints()
					t:SetPoint(...)
				end
			end
		elseif opts.label then
			for _, piece in ipairs({ { "label", "OVERLAY" }, { "labelHot", "HIGHLIGHT" } }) do
				local t = Add(s, piece[1], owner:CreateFontString(nil, piece[2]))
				UI.TitleFace(t, opts.labelSize or UI.TYPE.body)
				t:SetPoint("CENTER", s.fill, "CENTER")
			end
		end
		local function OwnLook()
			if s.allowOwn and s.shyKeyMake and s.shyKeyMake.own then
				KeyOwnArt(s, s.shyKeyMake)
			else
				KeyFace(s)
				KeyMarks(s)
			end
		end
		-- Back at rest: not under the mouse.
		function s.Rest()
			s.over = false
			hovered[s] = nil
			if kit.own[s] then
				OwnLook()
				KeyBrackets(s)
			end
		end
		-- Under the mouse. The game's menus set a button's hover scripts again as they fill, which can drop a hook:
		-- they are hooked again whenever the button is dressed after that (below), and a lit key is watched till
		-- the mouse leaves it (hovered), whether OnLeave comes or not.
		function s.Arm()
			if s.scriptless then return end
			owner:HookScript("OnEnter", function()
				if kit.own[s] then
					s.over = true
					hovered[s] = true
					hoverWatch:Show()
					OwnLook()
					KeyBrackets(s)
				end
			end)
			owner:HookScript("OnLeave", s.Rest)
			s.armed = owner:GetScript("OnEnter")
		end
		s.Arm()
		if s.scriptless then return s end
		-- Hidden while hovered or held: no OnLeave or OnMouseUp follows (a click that closes its window), so it
		-- would come back lit. Both cleared.
		owner:HookScript("OnHide", function()
			if not (s.over or s.held) then return end
			s.held = false
			s.Rest()
		end)
		owner:HookScript("OnMouseDown", function(b)
			if kit.own[s] and b:IsEnabled() then
				s.held = true
				OwnLook()
			end
		end)
		owner:HookScript("OnMouseUp", function()
			if s.held then
				s.held = false
				OwnLook()
			end
		end)
		-- Out of use and back: a look's own art draws that state. Followed through the button's own methods, not its
		-- OnEnable and OnDisable scripts. A game button often has none, and a hook into an empty script becomes the
		-- script itself. The game reads those scripts back (its gamepad icons on a pop-up's buttons), and from then
		-- on its gamepad code runs as ours and its bars are refused.
		local function Usable()
			if kit.own[s] and s.shyArt then OwnLook() end
		end
		for _, method in ipairs({ "Enable", "Disable", "SetEnabled" }) do
			if type(owner[method]) == "function" then hooksecurefunc(owner, method, Usable) end
		end
		return s
	end)
	-- (Its hover hooks dropped since it was last dressed: hooked again, and nothing it showed then is under the mouse now.)
	if not set.scriptless and owner:GetScript("OnEnter") ~= set.armed then
		set.over, hovered[set] = false, nil
		set.Arm()
	end
	set.primary, set.held, set.allowOwn = opts.primary == true, false, opts.own == true
	local Theme = Shy.Theme
	-- on: lit at rest (a tool in use): the hot edge and a softer light along its top.
	local on = opts.on == true
	set.on = on
	Theme.Tint(set.light, Theme.light, set.primary and KEY_LIGHT or KEY_ON)
	set.light:SetShown(set.primary or on)
	-- The look's make (its edge's color at rest among it), and again when the look changes.
	keys[set] = kit
	KeyMake(set)
	Theme.Tint(set.hot, UI.colors.hot)
	if set.icon and opts.icon then
		local size = opts.iconSize or 12
		for _, t in ipairs({ set.icon, set.iconHot, set.iconShade }) do
			UI.Mipped(t, opts.icon)
			Shy.UI.GlyphFit(t, size)   -- whole pixels, as the family's own glyph buttons
		end
	end
	if set.label and opts.label then
		set.label:SetText(opts.label)
		set.labelHot:SetText(opts.label)
	end
	KeyInks(set)
	return set
end

-- A plate's outline, drawing nothing, made the first time it is asked for: what a grip stands on, since a
-- look other than the forged one sets the fill in from the edge (or under a head). Nil while the kit
-- doesn't hold the plate; it goes with the plate's art when the kit lets it go.
-- Its edges are the border the look draws. A plate whose look is fitted to another rect (`looks = { to, inset }`)
-- has them there, where Meet joins it (UI.LookOutline). The forged make draws its edge on the plate. Snap, size and
-- dock go by the same. (Laid again on every ask: the look may have changed since.)
function Kit:Outline(set)
	if not self.own[set] then
		if set.outline then set.outline:Hide() end
		return nil
	end
	local t = set.outline
	if not t then
		t = set.bounds.owner:CreateTexture(nil, "BACKGROUND")
		set.outline = t
		set.Undress = function() t:Hide() end
	end
	local h = set.look
	if h and not h.bare and not UI.LookSays("forged", h.look) then
		UI.LookOutline(h, t)
	else
		local b = set.bounds
		t:ClearAllPoints()
		Corner(t, "TOPLEFT", b.to, b.inset)
		Corner(t, "BOTTOMRIGHT", b.to, b.inset)
		t:Show()
	end
	return t
end

-- A header on a frame of the game's: the panel plate with the title strip of one of UI.HEAD's sizes
-- ("window" unless told), Blizzard's title in the display font of that size, left in the strip past
-- the icon. Returns the plate's parts.
--   kit:Head(frame, { size, height (the strip's height: UI.HeadSize), to, inset (or x, y), key, cap, hud, read, brackets, fill, border,
--                     text = the title font string, icon = a texture (true: room kept for one),
--                     right = room kept at the right (the × button's, unless told) })
function Kit:Head(owner, opts)
	opts = opts or {}
	local size = UI.HeadSize(opts.size or "window", opts.height)
	local x, y = opts.x or 0, opts.y or 0
	local inset = opts.inset or { x, y, x, y }
	local set = self:Plate(owner, { key = opts.key, panel = true, to = opts.to, inset = inset, cap = opts.cap,
		hud = opts.hud, brackets = opts.brackets, fill = opts.fill, border = opts.border, window = true, read = opts.read,
		title = opts.cap and size.line or size.line - 2, lip = size.lip })
	local to = opts.to or owner
	local mid = UI.HeadStripMid(set, size)
	-- From the left, nested inside the look's border (UI.HeadLeft): the icon, then the title. `headLeft` is where
	-- the strip's content begins, for an owner that stands its own icon there.
	local left = UI.HeadLeft(set, size)
	set.headLeft = left
	if opts.icon then
		if opts.icon ~= true then self:Place(opts.icon, size.icon, size.icon, { "LEFT", to, "TOPLEFT", left, mid }) end
		left = left + size.icon + size.after
	end
	if opts.text then
		-- Color first, so the kit records Blizzard's: a font object brings its own. The ink the look's title ground
		-- reads in (UI.TitleInk), and the words named the head's title (a look may set them off: UI.LookTitle).
		self:Text(opts.text, C.text)
		self:FontObject(opts.text, UI.TitleFont(size.text))
		self:Text(opts.text, { UI.TitleInk(C.text) })
		if set.look then UI.LookTitle(set.look, opts.text) end
		set.titleText, set.titleLeft = opts.text, left
		local house = { bounds = set.bounds, look = set.look, plate = set.plate, strip = set.strip,
			headY = set.headY, headTo = set.headTo, headStripTop = set.headStripTop, headLine = set.headLine,
			titleText = opts.text, titleLeft = left }
		local right = opts.right or UI.HeadRail.TitleRight(house, { leading = opts.leading }, size)
		-- Some windows size their title for Blizzard's smaller font.
		self:Place(opts.text, nil, size.text + 2, { "LEFT", to, "TOPLEFT", left, mid }, { "RIGHT", to, "TOPRIGHT", -right, mid })
		self:Justify(opts.text, "LEFT")
	end
	return set
end

-- What a kit puts back of a region, each thing it changed, in this order (a font brings its own color and side).
-- PUT[prop](kit, region, e) runs only for a thing it holds; Forget lets go of the thing and what goes with it.
local PUT_ORDER = { "follows", "shaded", "sliced", "art", "bar", "blend", "points", "mask", "crop", "color", "states", "font",
	"justify", "text", "alpha" }
local PUT_WITH = { art = "tiled", bar = "barTiled", points = "size", color = "gray" }
local PUT = {}
function PUT.follows(_, region) Slot.Unfollow(region) end
function PUT.shaded(_, region) Slot.Unswipe(region) end
function PUT.sliced(_, region) region:ClearTextureSlice() end
function PUT.art(_, region, e)
	if e.art.atlas then
		-- (Told to drop our crop: an atlas keeps the one set before it, and would show a piece of itself.)
		region:SetAtlas(e.art.atlas, false, nil, true)
	else
		region:SetTexture(e.art.file)
		region:SetTexCoord(unpack(e.art.coords))
	end
	if e.tiled ~= nil then region:SetHorizTile(e.tiled) end
end
-- A hatched fill handed back to Blizzard must be un-tiled.
function PUT.bar(_, region, e)
	region:SetStatusBarTexture(e.bar)
	region:GetStatusBarTexture():SetHorizTile(e.barTiled)
end
function PUT.blend(_, region, e) region:SetBlendMode(e.blend) end
function PUT.points(_, region, e)
	if Held(region) then return true end   -- (put back after the fight, by a later paint)
	region:ClearAllPoints()
	if #e.points == 0 and region:IsObjectType("Frame") then
		-- A frame with no anchors was not placed yet (one of ours, stood on a header by a rail): it keeps its
		-- size, never stretched over its parent.
		if e.size[1] > 0 and e.size[2] > 0 then region:SetSize(e.size[1], e.size[2]) end
	elseif #e.points == 0 then
		region:SetAllPoints()   -- it had no anchors: it filled its frame
	else
		-- (Each was made whole when it was read, ReadPoints: put back as it is.)
		for _, point in ipairs(e.points) do
			region:SetPoint(point[1], point[2], point[3], point[4], point[5])
		end
		if e.size[1] > 0 and e.size[2] > 0 then region:SetSize(e.size[1], e.size[2]) end
	end
end
function PUT.mask(_, region, e) region:AddMaskTexture(e.mask) end
function PUT.crop(_, region, e) region:SetTexCoord(unpack(e.crop)) end
function PUT.color(_, region, e)
	-- Keep the current alpha: Blizzard may have faded it since.
	local ok, _, _, _, a = Read(region, "GetVertexColor")
	if ok then region:SetVertexColor(e.color[1], e.color[2], e.color[3], a) end
	if e.gray ~= nil then region:SetDesaturated(e.gray) end
end
function PUT.states(_, region, e)
	if e.states[1] then region:SetNormalFontObject(e.states[1]) end
	if e.states[2] then region:SetHighlightFontObject(e.states[2]) end
	if e.states[3] then region:SetDisabledFontObject(e.states[3]) end
end
function PUT.font(_, region, e)
	if e.font.object then
		region:SetFontObject(e.font.object)
	else
		region:SetFont(e.font.file, e.font.size, e.font.flags)
	end
end
function PUT.justify(_, region, e) region:SetJustifyH(e.justify) end
function PUT.text(_, region, e)
	local ok, _, _, _, a = Read(region, "GetTextColor")
	if ok then region:SetTextColor(e.text[1], e.text[2], e.text[3], a) end
end
function PUT.alpha(kit, region, e)
	-- (Another kit still fading it: it stays as that one has it. The last to let go gives it back.)
	local shared = fading[region]
	if shared then shared.kits[kit] = nil end
	if not (shared and next(shared.kits)) then
		fading[region] = nil
		region:SetAlpha(e.alpha)
	end
end
local function Forget(e, prop)
	e[prop] = nil
	local with = PUT_WITH[prop]
	if with then e[with] = nil end
end

-- Its own pieces it no longer holds put away (a slot undressed).
local function LetGo(set)
	set.kept = nil   -- (shown whole and dressed again as the kit takes it back)
	for _, region in ipairs(set) do
		region.shyShown = nil
		region:Hide()
	end
	if set.Undress then set:Undress() end   -- a slot
end

-- kit.putting: true while it puts the game's own back, for what follows a region it dressed (a hook on its art).
function Kit:Restore()
	self.putting = true
	for region, e in pairs(self.seen) do
		for _, prop in ipairs(PUT_ORDER) do
			if e[prop] then PUT[prop](self, region, e) end
		end
	end
	self.putting = nil
	wipe(self.seen)
	for set in pairs(self.own) do LetGo(set) end
	wipe(self.own)
	if self.held then
		for set in pairs(self.held) do LetGo(set) end
		self.held, self.sweep = nil, nil
	end
end

-- Painted again over what it wears, never put back first: kit:Begin(), the paint, kit:Finish(), or kit:Repaint(paint,
-- ...) for all three. What the paint changes again stays changed, the game's own still kept to put back. Only what it
-- left alone this time goes back as the game had it, and its own pieces it didn't ask for again are put away. Nothing
-- is laid out twice, and the game's art never shows between. A paint that puts nothing on ends as kit:Restore() does.
local sweeps = 0
function Kit:Begin()
	sweeps = sweeps + 1
	local held = self.held
	if held then
		for set in pairs(self.own) do held[set] = true end   -- (one begun and never finished: its pieces still held)
	else
		held = self.own
	end
	self.sweep, self.held, self.own = sweeps, held, {}
end

function Kit:Finish()
	local sweep = self.sweep
	if not sweep then return end
	self.sweep = nil
	local seen = self.seen
	self.putting = true
	for region, e in pairs(seen) do
		local marks, kept = e.marks, false
		for _, prop in ipairs(PUT_ORDER) do
			local v = e[prop]
			if v ~= nil then
				if marks and marks[prop] == sweep then
					kept = true
				elseif v and PUT[prop](self, region, e) == true then
					kept = true   -- held where it is: the game's own still kept to put back
				else
					Forget(e, prop)
				end
			end
		end
		if not kept then seen[region] = nil end
	end
	self.putting = nil
	for set in pairs(self.held) do
		if not self.own[set] then LetGo(set) end
	end
	self.held = nil
end

-- kit:Begin(), paint(...), kit:Finish(). A paint that fails is still finished, then its error raised.
function Kit:Repaint(paint, ...)
	self:Begin()
	local ok, err = pcall(paint, ...)
	self:Finish()
	if not ok then error(err, 0) end
end
