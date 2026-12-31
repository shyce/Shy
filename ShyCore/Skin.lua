-- Shy.Skin restyles Blizzard's frames and can put them back. Shy.Slot is the square frame around every icon.
--
-- A kit only changes regions (alpha, color, art, font) and adds textures. It never shows, hides or reparents a Blizzard
-- frame, and only kit:Place can move one, so it's safe on protected buttons and in combat. It saves how each region was
-- first, and kit:Restore() puts everything back.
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
--   kit:ButtonFont(button, object)      -- the font of a button's text, in all its states
--   kit:Justify(fontString, side)
--   kit:Unmask(texture, mask)           -- remove an icon's round mask
--   kit:Crop(texture, l, r, t, b)       -- tex coords (an icon's dark rim is its outer 8%)
--   kit:Place(region, w, h, ...)        -- move and resize a region. See Kit:Place
--   kit:Bar(statusBar, opts)            -- the bar fill (keeps the bar's color) over a dark track.
--                                       -- opts.track = false or a color. Returns the track's parts
--   kit:Track(statusBar, color)         -- only the track, for a cast bar whose fill Blizzard keeps changing.
--                                       -- color "ground": part of the panel's background (Skin.GroundTrack)
--   kit:Art(texture, art, opts)         -- replace the art of a texture Blizzard shows and hides itself.
--                                       -- art: a file or a color. opts: fit = region (x, y insets),
--                                       -- slice, color, blend, coords = { l, r, t, b }, tile = true
--
--   Skin.Hatch(texture)                 -- the bar fill on one of our textures (see "Bars")
--   Skin.DrainClip(d)                   -- makes d.fill, cut off on the right where the invisible bar d.measure ends
--   Skin.BarDrain(bar, tall)            -- the bar fill cut off where a status bar's fill ends; :AttachPip(pip, y)
--   Skin.Housing(frame, out)            -- the plate art on a frame, from kits and Skin.House. Added to `out` if given.
--                                       -- Immersion fades only this art
--   Skin.House(frame, regions)          -- adds art drawn without a kit to Skin.Housing. regions: a list, or a
--                                       -- function that returns one
--
--   kit:Tile(owner, opts)               -- a Shy.Slot on a Blizzard frame. opts as in Slot.New. Returns the slot
--   kit:Seat(owner, regions, k, dx, dy) -- draws a button's art at k times its size (see Slot.Seat)
--   kit:Frame(owner, opts)              -- only the square frame, for a bar. opts: x, y, to, color
--   kit:Lit(texture, button, color)     -- turns a pushed or checked texture into the slot's glow
--   kit:Piece(texture, piece, to, opts) -- turns a texture that Blizzard colors into a slot piece ("mark")
--   kit:Swipe(cooldown, opts)           -- cooldown swipe over the slot (opts as in Slot.Swipe)
--   kit:Plate(owner, opts)              -- flat panel with a thin border, for buttons, tabs, edit boxes. opts:
--                                       -- key          to have more than one per frame
--                                       -- x, y or inset = { left, top, right, bottom }
--                                       -- to           the region to cover, else the owner
--                                       -- fill, border, hover = true
--                                       -- title        height of a title strip; label, labelSize
--                                       -- band         height of an accent-colored band along the top
--                                       -- icon         a Skin.GLYPH; iconSize
--                                       -- over = true  the border goes above the frame's art
--                                       -- panel = true a UI.Panel instead, for windows; brackets = false for none
--                                       -- sunk = true  the look's shadow over the edges of the content, as for a map
--                                       --              (UI.LookSunk)
--                                       -- cap = true   with panel: a panel on the screen with a header `title` high.
--                                       --              "both" adds a bar along the bottom
--                                       -- hud = true or window = true: the fill follows the Background setting
--                                       --              (C.hud). Strip and edge stay solid (C.hudStrip, C.hudMetal)
--                                       -- read = true  never more transparent than UI.GROUND.read
--                                       -- A panel with hud or cap has the theme's look (UI\Looks.lua) and is redrawn
--                                       -- when the look changes.
--   kit:Head(owner, opts)               -- a Plate with a header in one of UI.HEAD's sizes, with Blizzard's title in
--                                       -- it (see Kit:Head)
--   kit:HeadRail(set, pack)             -- UI.HeadRail.Pack for a :Head (the × and the buttons on the left)
--   kit:Line(owner, under)              -- the accent line along the bottom of a region
--   kit:Mark(owner, line, color)        -- lights part of a plate's line (UI.LineMark), as under an open tab. The
--                                       -- caller sizes and shows .mark
--
--   kit:Has(region)
--   kit:Restore()
--   kit:Repaint(paint, ...)             -- runs paint(...) over the current art after a theme change. Only what it
--                                       -- doesn't touch is restored (Kit:Begin)
--
-- Colors are { r, g, b } or { r, g, b, a }. A tint never changes alpha, because Blizzard fades many textures itself.
-- Skin.colors changes in place with the theme, but painted regions keep their color: repaint on "SHY_THEME".
-- A texture whose color is secret can't be read back, so the kit leaves it alone.
-- Never draw on a frame that lays itself out (action bars, the bag bar, the micro menu). Blizzard measures every
-- region on those to size them. Draw on their buttons instead.
--
-- Shy.Slot
--
--   local slot = Shy.Slot.New(owner, opts)   -- see Slot.New
--   slot:Set(opts)
--   slot:Mark(r, g, b) / slot:Mark()    -- a color with a meaning (a debuff's type, a state), or none
--   slot:Quality(quality) / slot:Quality()  -- the item's Enum.ItemQuality, or none: a colored line and glow. Grey
--                                       -- items get a dull frame
--   slot:Dim(bool)                      -- fades the frame and quality, for an item a search doesn't match
--   slot:Drop(shown, lit)               -- a small dropdown arrow on the bottom, in the mark's color or your accent.
--                                       -- lit: its list is open
--   Shy.Slot.Pin(host, anchor, corner)  -- a pin on a slot's corner (quest item, junk, upgrade): pin:Set(kind)
--   slot:Empty(empty)                   -- dim frame
--   slot:SetShown(shown), :Show(), :Hide()  -- all pieces. Their state is kept while hidden
--   slot:Bare(bare)                     -- no frame, only the well
--   slot:Steel(color)                   -- frame color override
--   slot:Fresh(fresh)                   -- the "new item" line of light
--   slot:Light(texture, color)          -- turns a pushed texture into the frame's glow
--   slot:Count(fontString)              -- styles, places and sizes a stack count (Slot.COUNT). Two digits fit at the
--                                       -- normal size, more get a smaller one
--   Slot.CountSize(units), Slot.CountSeat()  -- the same for one of Blizzard's counts, set through a kit: the text size
--                                       -- on a slot that wide, and its offsets from the bottom right
--   Numbers on an icon (a count, a time left) always go inside its inner face, never on the frame:
--   Slot.Face(units, slim)              -- the distance from the edge of a slot `units` wide to its inner face
--                                       -- (Slot.FACE, or 1 / Slot.SLIM of that for a slim slot)
--   Slot.NumberSize(room, widest, most, per, file, flags)   -- the largest whole font size up to `most` at which
--                                       -- `widest` (Slot.WIDEST: "99", "90m") fits in `room` units, with a pixel each
--                                       -- side for the outline. per: pixels per unit, nil for the screen's
--   Slot.SeatNumber(fs, to, point, inset, size, file, up)   -- places the digits `inset` inside `to` at `point` (TOP,
--                                       -- BOTTOM, TOPRIGHT, RIGHT...). up: the vertical inset if it differs. Measured
--                                       -- from the drawn digits, not the string's box
--   Slot.NumberSeat(point, inset, size, file, up) -> side, x, y   -- the same as an anchor, for kit:Place
--   Slot.NumberWidth(widest, size, file, flags)   -- the width of `widest` at `size`
--   Slot.RoundRise(r, width)            -- how far above the bottom of a circle a line `width` wide first fits in it
--   slot.well, .frame, .lip, .new, .hover   -- pieces: you can fade them, but don't color them. .lip and .new are made
--                                       -- when first needed
--
--   Slot.Style() / Slot.SetStyle(key)   -- the finish: "auto" (the look's) or a key of Slot.STYLES (for a dropdown)
--   Slot.StyleFor(look, pick, x)        -- the finish a look gets. x: the sample it's for, or nil
--   opts.style, opts.look               -- a fixed finish or look, for the sample slots of a picker
--   Slot.Follow(texture, piece, to, x, y)    -- turns a texture into a slot piece ("glow", "frame", "well", "mark", or
--                                       -- "mask" for a mask texture); Slot.Unfollow(texture)
--   Slot.Seat(region, k, dx, dy)        -- draws the slot over `region` at k times its size. The region's size, place,
--                                       -- clicks and text stay the same. nil k: normal size
--   Slot.Swipe(cooldown, { color, square }) / Slot.Unswipe(cooldown)
--   Slot.Ring(cooldown, { color })      -- the cooldown runs around the frame instead of over the icon
--   Slot.WellArt() / Slot.SetWellArt(percent)   -- how opaque the wells are (the Icon wells setting), 0 to 1
--   Slot.MarkApart()                    -- true if a mark colors a separate piece and the frame keeps its color (Inked)
--
-- Each piece is one file with mipmaps drawn for each size, so the lines stay at least a texel wide at any size.
-- "SHY_SLOT_STYLE" fires after a finish change.
--
-- Bars: every bar that shows an amount uses Skin.HATCH. It tiles horizontally at one texel per unit (about 6.1 units a
-- weave) and stretches vertically, so the weave looks the same on every bar. A status bar crops its fill instead of
-- squeezing it, so fill and track stay aligned. Put no gloss on it. A bar 34 units high (the bar on your character)
-- uses Skin.HATCH_TALL, the same weave drawn for that height (Skin.Hatch(t, true)). Skin.BAR is a plain fill, for bars
-- too thin for the weave.

local Shy = Shy
local B, UI = Shy.Brand, Shy.UI
local Skin = {}
Shy.Skin = Skin

Skin.FRAME = Shy.MEDIA .. "Frame"       -- beveled frame, grey: tint it
Skin.GLOW = Shy.MEDIA .. "FrameGlow"    -- the same frame as an inward glow
Skin.WELL = Shy.MEDIA .. "Well"         -- recessed background, grey: tint it
Skin.HATCH = Shy.MEDIA .. "Hatch"       -- bar fill. Refile sets it to the file in use (Skin.HatchFor)
Skin.HATCH_TALL = Shy.MEDIA .. "HatchTall"   -- the same for a bar 34 units high
Skin.BAR = Shy.MEDIA .. "Bar"           -- plain fill, lit along the top
-- Every addon's small icons, white to be tinted. The number is the size in units each is drawn for. Add new ones here,
-- not in an addon's media.
Skin.GLYPH = {
	caret    = Shy.MEDIA .. "GlyphCaret",     -- opens a menu (10). Rotated for a submenu or a page
	gear     = Shy.MEDIA .. "GlyphGear",      -- settings (12)
	minus    = Shy.MEDIA .. "GlyphMinus",     -- collapse
	plus     = Shy.MEDIA .. "GlyphPlus",      -- expand
	tick     = Shy.MEDIA .. "GlyphCheck",     -- a menu row's check
	funnel   = Shy.MEDIA .. "GlyphFunnel",    -- filters (12)
	pin      = Shy.MEDIA .. "GlyphPin",       -- your own pin on a map (14)
	pinned   = Shy.MEDIA .. "GlyphPinned",    -- the window stays open (12)
	unpinned = Shy.MEDIA .. "GlyphUnpinned",  -- click to keep the window open (12)
	maximize = Shy.MEDIA .. "GlyphMaximize",  -- fill the screen (8)
	restore  = Shy.MEDIA .. "GlyphRestore",   -- back to a window (9)
	chevron  = Shy.MEDIA .. "GlyphChevron",   -- an arrow to the right (7)
	pageBack = Shy.MEDIA .. "GlyphPageBack",  -- previous step (12)
	pageSkip = Shy.MEDIA .. "GlyphPageSkip",  -- skip this step (12)
	sword    = Shy.MEDIA .. "GlyphSword",     -- the damage meter's current fight (12)
	sum      = Shy.MEDIA .. "GlyphSum",       -- the damage meter's total (12)
	clock    = Shy.MEDIA .. "GlyphClock",     -- a past fight in the damage meter (12)
	lock     = Shy.MEDIA .. "GlyphLock",      -- not unlocked yet, as a talent row (10)
	invite   = Shy.MEDIA .. "GlyphInvite",    -- invite to your group or as a friend (13)
	block    = Shy.MEDIA .. "GlyphBlock",     -- the ignore list (11)
	dot      = Shy.MEDIA .. "GlyphDot",       -- online, away or busy (8)
	star     = Shy.MEDIA .. "GlyphStar",      -- a favorite (12)
	voice    = Shy.MEDIA .. "GlyphVoice",     -- reads a quest aloud (12)
	lens     = Shy.MEDIA .. "GlyphLens",      -- tracking on the minimap, with nothing tracked (12)
	calendar = Shy.MEDIA .. "GlyphCalendar",  -- (12)
	sun      = Shy.MEDIA .. "GlyphSun",       -- day on the minimap (12)
	moon     = Shy.MEDIA .. "GlyphMoon",      -- night on the minimap (12)
	locked   = Shy.MEDIA .. "GlyphLocked",    -- the screen is locked: pieces only move in Edit Mode (12)
	unlocked = Shy.MEDIA .. "GlyphUnlocked",  -- pieces can be moved at any time (12)
	mail     = Shy.MEDIA .. "GlyphMail",      -- new mail (16)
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

-- Returns true and up to four results of region:method(), or false if the call fails or a result is secret. `one`: only
-- the first result matters.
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
-- Files in Skin.WHOLE are darker at one end, so they're stretched over the bar instead.
Skin.WHOLE = { ["Interface\\TargetingFrame\\UI-StatusBar"] = true }
local function Tile(texture, file)
	local whole = Skin.WHOLE[file] == true
	UI.Mipped(texture, file, whole and "CLAMP" or "REPEAT", "CLAMP")
	texture:SetHorizTile(not whole)
end

-- The bar fill designs. The player picks one (core.db.bar), or "auto" for the one the look has (its `bar`). Skin.HATCH
-- and Skin.HATCH_TALL are the files in use. Everything that got its fill from Skin.Hatch, Skin.HatchBar or kit:Bar gets
-- the new one when the pick or the look changes.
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
	{ key = "comic", name = "Cel", file = Shy.MEDIA .. "BarComic" },
	{ key = "inked", name = "Inked", file = Shy.MEDIA .. "BarInked" },
	{ key = "glass", name = "Glass", file = Shy.MEDIA .. "BarGlass" },
	{ key = "backlit", name = "Backlit", file = Shy.MEDIA .. "BarBacklit" },
	{ key = "machined", name = "Machined", file = Shy.MEDIA .. "BarMachined" },
	{ key = "classic", name = "Classic", file = Shy.MEDIA .. "BarClassic" },
	{ key = "chipped", name = "Chipped", file = Shy.MEDIA .. "BarChipped" },
	{ key = "ember", name = "Ember", file = Shy.MEDIA .. "BarEmber" },
	{ key = "scaled", name = "Scaled", file = Shy.MEDIA .. "BarScaled" },
	{ key = "polished", name = "Polished", file = Shy.MEDIA .. "BarPolished" },
	{ key = "phosphor", name = "Phosphor", file = Shy.MEDIA .. "BarPhosphor" },
	{ key = "gem", name = "Gem", file = Shy.MEDIA .. "BarGem" },
	{ key = "bark", name = "Bark", file = Shy.MEDIA .. "BarBark" },
	{ key = "galaxy", name = "Galaxy", file = Shy.MEDIA .. "BarGalaxy" },
	{ key = "cane", name = "Candy", file = Shy.MEDIA .. "BarCane" },
	{ key = "road", name = "Lit tiles", file = Shy.MEDIA .. "BarRoad" },
	{ key = "original", name = "Original", file = "Interface\\TargetingFrame\\UI-StatusBar" },
}
local BAR_BY_KEY = {}
for _, bar in ipairs(Skin.BARS) do BAR_BY_KEY[bar.key] = bar end
-- Returns the key a look names in `field` ("bar", "ground", "slot"...), or nil if it names none that's in `known`. The
-- field is a key or a function(x) that returns one. Every bar and slot calls this, so it's cached until a look option
-- changes (Theme.LookStamp).
-- x (optional): the frame it's for. A sample of another preset has separate look options (see UI.LookOption). Those are
-- cached separately, by their table.
local picked, pickedAt = setmetatable({}, { __mode = "k" }), -1   -- field or sample's options -> picks
local function LookPick(look, field, known, x)
	look = look or Shy.Theme.Look()
	local stamp = Shy.Theme.LookStamp()
	if stamp ~= pickedAt then
		wipe(picked)
		pickedAt = stamp
	end
	local kept, own = picked, x and (x.options or x.shyOptions)
	if own then
		kept = picked[own]
		if not kept then
			kept = {}
			picked[own] = kept
		end
	end
	local by = kept[field]
	if not by then
		by = {}
		kept[field] = by
	end
	local pick = by[look]
	if pick == nil then
		pick = Shy.UI.LookSays(field, look)
		if type(pick) == "function" then pick = pick(x) end
		pick = known[pick] and pick or false
		by[look] = pick
	end
	return pick or nil
end
local hatched = setmetatable({}, { __mode = "k" })   -- texture -> whether it's tall; status bar -> "bar"

-- Returns the player's pick: a key of Skin.BARS, or "auto".
function Skin.Bar()
	local db = Shy.core.db
	local key = db and db.bar
	return BAR_BY_KEY[key] and key or "auto"
end

-- Returns the entry of Skin.BARS in use for a look. In this file a nil `look` is always the current one, and `x` is the
-- sample it's for (see LookPick).
function Skin.BarFor(look, x)
	local key = Skin.Bar()
	if key == "auto" then key = LookPick(look, "bar", BAR_BY_KEY, x) or "hatch" end
	return BAR_BY_KEY[key]
end

function Skin.HatchFor(look, tall, x)
	local bar = Skin.BarFor(look, x)
	return tall and (bar.tall or bar.file) or bar.file
end

-- Returns the file that `pick` would give a look, for a preview.
function Skin.BarFile(pick, look, x)
	local key = pick
	if key == nil or key == "auto" or not BAR_BY_KEY[key] then key = LookPick(look, "bar", BAR_BY_KEY, x) or "hatch" end
	return BAR_BY_KEY[key].file
end

-- Gives every bar the design in use now, if it changed.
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
	-- During a batch of changes Theme.Later fires the event at the end and returns true. SHY_THEME runs Refile then.
	if Shy.Theme.Later("SHY_BAR", Skin.Bar()) then return end
	Refile()
	Shy:Fire("SHY_BAR", Skin.Bar())
end

function Skin.Hatch(texture, tall)
	hatched[texture] = tall and true or false
	Tile(texture, tall and Skin.HATCH_TALL or Skin.HATCH)
end

-- Stops updating a status bar or texture. Call it when you give one other art.
function Skin.Unhatch(region)
	if hatched[region] == "bar" then
		local fill = region:GetStatusBarTexture()
		if fill then hatched[fill] = nil end
	end
	hatched[region] = nil
end

function Skin.HatchBar(statusBar)
	statusBar:SetStatusBarTexture(Skin.HATCH)
	hatched[statusBar] = "bar"
	Skin.Hatch(statusBar:GetStatusBarTexture())
end

Shy:On("SHY_THEME", Refile)
-- The saved settings are only loaded now.
Shy:On("SHY_ADDON_LOADED", function(addon)
	if addon == Shy.core then Refile() end
end)

-- The damage your DoTs still have to deal, drawn on a health bar: one segment per spell in its school's color, from the
-- end of the health fill back toward the bar's start, and a check mark beside the health number once the total is
-- enough to kill. Nameplates and unit frames both use this, so the marks are the same on each.
--
-- Health can be secret, so status bars do the comparing:
-- - A segment fills from the right. Its maximum is the unit's maximum health, its value the damage.
-- - The check mark is anchored to the end of the fill of a very long bar (`meter`): maximum is the health left, value
--   the total damage. A clipping frame (`gate`) shows only the end of that bar, so the check mark is visible only when
--   the damage reaches the health left. Lua can't tell whether it's visible, so nothing may move to make room for it.
--
--   Skin.DotMarks(bar, opts) -> marks   bar.fill is the health fill's texture. The bar must clip its children. opts:
--                                       level   the segments' frame level
--                                       over    the frame the check mark is drawn on, above the bar's text or level with it
--                                       dress   optional function(texture, ...) called with each segment's textures, to
--                                               mask them to the bar's shape
--   marks:Fit(width)                    the width of the health bar's full fill
--   marks:Place(size, to, point, x, y)  anchors the check mark's right edge to `point` of the region `to`. size: the
--                                       health number's font size. To level it with digits, y is the offset from the
--                                       middle of `to` to the middle of the digits
--   marks:Draw(unit, list, count, total)   list[i] = { school, coming }, oldest first; only the first `count` are read
--   marks:Clear()                       hides everything
--   marks.shown                         true between Draw and Clear. Never secret
--   Skin.DotColor(school) -> r, g, b
do
	local SOLID = "Interface\\Buttons\\WHITE8X8"
	local MARKS = {
		SEGS = 4,        -- segments per bar. The last one adds up any other spells
		-- Share of the school color, so white text stays readable on it. The segments are opaque: a see-through one takes
		-- on the color of the health fill behind it, which is red on one bar and green on another.
		DEEP = 0.8,
		SHADE = 0.32,    -- alpha of the black at a segment's bottom edge, fading to none at its top
		SEAM = 1,        -- width of the dark line at a segment's far end
		REACH = 2000,    -- width of `meter`. The longer it is, the closer to lethal the check mark first shows
		CHECK = 1.35,    -- the check mark's texture size over the number's font size. The glyph fills about half of it
		LINE = 1,        -- offset of the black copies that outline the check mark
		LINE_ALPHA = 0.85,
	}
	local OUTLINE = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }
	local Marks = {}
	Marks.__index = Marks

	function Skin.DotColor(school)
		local r, g, b = Shy.Theme.School(school)
		return r * MARKS.DEEP, g * MARKS.DEEP, b * MARKS.DEEP
	end

	local function Segment(bar, opts, after)
		local seg = CreateFrame("StatusBar", nil, bar)
		seg:SetStatusBarTexture(SOLID)
		seg:SetReverseFill(true)
		seg:SetFrameLevel(opts.level)
		seg:SetPoint("TOPRIGHT", after, after == bar.fill and "TOPRIGHT" or "TOPLEFT", 0, 0)
		seg:SetPoint("BOTTOMRIGHT", after, after == bar.fill and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, 0)
		seg:SetMinMaxValues(0, 1)
		seg:SetValue(0)
		seg.fill = seg:GetStatusBarTexture()
		seg.shade = seg:CreateTexture(nil, "OVERLAY", nil, 0)
		seg.shade:SetTexture(SOLID)
		seg.shade:SetAllPoints(seg.fill)
		Shy.Gradient(seg.shade, "VERTICAL", 0, 0, 0, MARKS.SHADE, 0, 0, 0, 0)
		seg.seam = seg:CreateTexture(nil, "OVERLAY", nil, 1)
		seg.seam:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
		seg.seam:SetWidth(MARKS.SEAM)
		seg.seam:SetPoint("TOPLEFT", seg.fill, "TOPLEFT", 0, 0)
		seg.seam:SetPoint("BOTTOMLEFT", seg.fill, "BOTTOMLEFT", 0, 0)
		if opts.dress then opts.dress(seg.fill, seg.shade, seg.seam) end
		seg:Hide()
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(seg, true)
		return seg
	end

	local function Glyph(meter, layer)
		local t = meter:CreateTexture(nil, layer)
		UI.Mipped(t, Shy.MEDIA .. "GlyphCheck")
		return t
	end

	function Skin.DotMarks(bar, opts)
		local marks = setmetatable({ segs = {}, outline = {}, shown = false, used = 0 }, Marks)
		local after = bar.fill
		for i = 1, MARKS.SEGS do
			local seg = Segment(bar, opts, after)
			marks.segs[i], after = seg, seg.fill
		end

		local gate = CreateFrame("Frame", nil, opts.over)
		gate:SetClipsChildren(true)
		gate:Hide()
		local meter = CreateFrame("StatusBar", nil, gate)
		meter:SetPoint("RIGHT", gate, "RIGHT", 0, 0)
		meter:SetStatusBarTexture(SOLID)
		meter:SetStatusBarColor(0, 0, 0, 0)
		meter:SetMinMaxValues(0, 1)
		meter:SetValue(0)
		for i = 1, #OUTLINE do
			local t = Glyph(meter, "ARTWORK")
			t:SetVertexColor(0, 0, 0, MARKS.LINE_ALPHA)
			marks.outline[i] = t
		end
		marks.gate, marks.meter, marks.check = gate, meter, Glyph(meter, "OVERLAY")
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(gate, true)
		return marks
	end

	function Marks:Fit(width)
		for _, seg in ipairs(self.segs) do seg:SetWidth(width) end
	end

	function Marks:Place(size, to, point, x, y)
		size = math.floor(size * MARKS.CHECK + 0.5)
		local gate, fill = self.gate, self.meter:GetStatusBarTexture()
		if size ~= self.size then
			self.size = size
			local room = size + 2 * MARKS.LINE   -- for the outline, so the gate doesn't clip it
			gate:SetSize(room, room)
			self.meter:SetSize(MARKS.REACH, room)
			self.check:SetSize(size, size)
			self.check:SetPoint("RIGHT", fill, "RIGHT", -MARKS.LINE, 0)
			for i, t in ipairs(self.outline) do
				t:SetSize(size, size)
				t:SetPoint("RIGHT", fill, "RIGHT", (OUTLINE[i][1] - 1) * MARKS.LINE, OUTLINE[i][2] * MARKS.LINE)
			end
		end
		gate:ClearAllPoints()
		gate:SetPoint("RIGHT", to, point, x, y)
	end

	-- Runs on every health change, so frames are shown or hidden only when that changes.
	local function Show(self, shown, used)
		if shown ~= self.shown then
			self.shown = shown
			self.gate:SetShown(shown)
		end
		if used ~= self.used then
			self.used = used
			for i, seg in ipairs(self.segs) do seg:SetShown(i <= used) end
		end
	end

	function Marks:Draw(unit, list, count, total)
		local max, health = UnitHealthMax(unit), UnitHealth(unit)
		if not issecretvalue(max) and max == 0 then max, health, total = 1, 1, 0 end   -- dead or not loaded: draw empty
		local segs = self.segs
		local used = math.min(count, #segs)
		for i = 1, used do
			local coming = list[i].coming
			if i == used then
				for j = used + 1, count do coming = coming + list[j].coming end
			end
			local seg = segs[i]
			seg:SetStatusBarColor(Skin.DotColor(list[i].school))
			seg:SetMinMaxValues(0, max)
			seg:SetValue(total == 0 and 0 or coming)
		end
		self.meter:SetMinMaxValues(0, health)
		self.meter:SetValue(total)
		local good = UI.colors.good
		self.check:SetVertexColor(good[1], good[2], good[3])
		Show(self, true, used)
	end

	function Marks:Clear()
		Show(self, false, 0)
	end
end

-- The color of your health, on your unit frame and on the bar under your character. A pick is "class" (the default),
-- "accent", "game" (green), "custom", or any of Theme.Picks. "SHY_HEALTH" fires on a change.
--   Skin.HealthPicks()             the dropdown's list
--   Skin.HealthColor()             the pick
--   Skin.SetHealthColor(pick)      "custom" starts from the color in use
--   Skin.HealthHSL()               the color in use, limited to the sliders' ranges
--   Skin.SetHealthHSL(h, s, l)     sets "custom". Fires the event at most every 0.08 seconds during a drag
--   Skin.HealthRGB(pick)           the color of a pick, or of the one in use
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

-- The caller sets the value on d.measure, an invisible status bar. d.window clips d.fill where that bar's fill ends, so
-- a secret value works too. The caller gives d.fill its art.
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

-- The same for one of Blizzard's status bars. It's anchored to the bar's fill texture, so it never reads the value, which
-- can be secret.
--   d = Skin.BarDrain(bar, tall)
--   d:AttachPip(pip, y)   keeps `pip` at the end of the fill, `y` units up (-1)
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

-- The bars' crosshatch for round icons, as a disc that fades toward the rim. It's drawn for 40 units, so don't make it
-- larger. Color it with Skin.WeaveTint.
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

-- kit.seen[region] is an "entry". For each property the kit changed (`prop`) it has the original value, or false if it
-- couldn't be read. While the kit repaints (Kit:Begin), each change also marks its property with the number of that
-- repaint (kit.sweep).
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

-- Calls fn(kit, region, prop) before any kit changes the region. nil stops it.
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

-- Whether the kit changed `region`, or during a repaint, whether this repaint did. `prop` asks about one property
-- ("alpha", "art", "color", "points"...).
function Kit:Has(region, prop)
	local e = self.seen[region]
	if not e then return false end
	if prop then
		if not e[prop] then return false end
		return not self.sweep or (e.marks ~= nil and e.marks[prop] == self.sweep)
	end
	return not self.sweep or e.at == self.sweep
end

-- Changing Blizzard's regions

-- A texture's alpha, to pass on with a new tint: the two are one value. nil if it's secret.
local function OwnAlpha(texture)
	local a = texture:GetAlpha()
	if issecretvalue(a) then return nil end
	return a
end

function Kit:Tint(texture, color, keepColors)
	if not texture then return end
	local e = Entry(self, texture, "color")
	if e.color == false then return end   -- secret color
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
	-- Restoring sets a plain color, which takes the texture out of the gradient again.
	if Shy.Theme.Ramps(color) then return Shy.Theme.Tint(texture, color, OwnAlpha(texture)) end
	local SAME, abs = 0.002, math.abs
	if abs(r - color[1]) < SAME and abs(g - color[2]) < SAME and abs(b - color[3]) < SAME then return end
	texture:SetVertexColor(color[1], color[2], color[3], a)
end

function Kit:Button(button, normal, pushed, hover, keepColors)
	if normal then self:Tint(button:GetNormalTexture(), normal, keepColors) end
	if pushed then self:Tint(button:GetPushedTexture(), pushed, keepColors) end
	if hover then self:Tint(button:GetHighlightTexture(), hover, keepColors) end
end

-- Skips our textures (Skin.IsOwn), as HideRegions does.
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

-- More than one kit can fade the same region, as ShyDock and ShySkin do with the art behind the bars. The second kit
-- would save the faded alpha as the original, so they share the first one, and it's restored when the last kit is done.
local fading = setmetatable({}, { __mode = "k" })   -- region -> { alpha = the original, kits = { [kit] = true } }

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

-- Returns a region's alpha before the kit faded it, or nil if it didn't or couldn't read it.
function Kit:AlphaWas(region)
	local e = self.seen[region]
	return e and e.alpha or nil
end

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

-- The font methods skip frames that have a font (edit box, message frame). Those return themselves from GetFontObject,
-- and setting that again when restoring crashes the game with a stack overflow.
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
	UI.Follow(fontString)   -- a title font changes with the theme's
end

-- Gives text on a bar the look's bar font (its `rows`). Returns false and does nothing in a look without one. `size`
-- defaults to the current one. Restoring the font removes the shadow too.
function Kit:BarWords(fontString, size)
	local rows = UI.LookSays("rows")
	if not (fontString and rows and rows.font) then return false end
	if not size then
		local _, now = fontString:GetFont()
		size = now or UI.TYPE.body
	end
	self:FontObject(fontString, UI.BarFont(math.floor(size + 0.5)))
	UI.BarShadow(fontString)
	return true
end

-- A button sets its text to its state's font each time the state changes, so the fonts of the states change too.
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

-- Gives a font string the theme's title font, now and when it changes. `size` defaults to the current one.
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

-- Turns the results of GetPoint into arguments for SetPoint. For an anchor without a relative point
-- (<Anchor point="RIGHT" x="-8"/>), GetPoint returns the offset where that point should be. Returns nil for a secret
-- anchor, which can't be set again.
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
	e.late = nil   -- the kit places it again, so don't put it back after combat (Kit.late)
	if e.points then return end
	e.points = ReadPoints(region) or false
	-- A font string without a set size is as large as its text. true: GetSize returns the set size, 0 for none. The drawn
	-- size would later be restored as a fixed one and cut off longer text.
	local words = region:IsObjectType("FontString")
	local ok, w, h = pcall(region.GetSize, region, words)
	local known = ok and type(w) == "number" and type(h) == "number" and not issecretvalue(w) and not issecretvalue(h)
	e.size = known and { w, h } or { 0, 0 }
	e.words = known and words   -- restore a size of 0 too
end

function Kit:HeadRail(set, pack)
	pack = pack or {}
	if pack.moveClose == nil and set.headTo then pack.moveClose = true end
	UI.HeadRail.Pack(set, pack, self)
end

-- True if the region can't be moved now: it's protected and there's combat.
local function Held(region)
	return region.IsProtected ~= nil and InCombatLockdown() and region:IsProtected() == true
end

-- Moves and resizes a region, mostly textures and font strings. A nil width or height keeps the current one. The rest
-- are the new anchors, each { point, relativeTo, relativePoint, x, y }:
--   kit:Place(icon, 16, 16, { "LEFT", button, "LEFT", 4, 0 })
-- It saves the original place first, for Restore. If it can't be moved now (Held), it stays where it is. Call
-- Place again after combat.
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
	-- Blizzard may have changed the atlas since the last call, so save the current one to restore.
	local atlas = AtlasOf(texture)
	if atlas then
		local was = e.art
		if was and was.atlas and Skin.FirstArt[texture] ~= was then was.atlas = atlas else e.art = { atlas = atlas } end
	elseif not e.art then
		-- The original is shared between kits. A second kit would save the first one's art instead.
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
-- The sizes to build slots at
Slot.SIZES = { tiny = 18, small = 22, compact = 26, medium = 30, bag = 37, button = 45 }
-- The font size of a stack count for each of those sizes
Slot.COUNT = { [18] = 9, [22] = 9, [26] = 10, [30] = 11, [37] = 12, [45] = 13 }
local COUNTED = { 18, 22, 26, 30, 37, 45 }
Slot.HALO = 3                 -- how far the halo reaches past a bag slot. It scales with other sizes

-- Returns the count size of the nearest slot size, by ratio.
function Slot.CountSize(units)
	local best, off = Slot.SIZE, math.huge
	for _, size in ipairs(COUNTED) do
		local d = math.abs(math.log(units / size))
		if d < off then best, off = size, d end
	end
	return Slot.COUNT[best]
end

-- Numbers on icons
--   REF     the font size text is measured at
--   LEAST   the smallest font size used
--   EM      a digit's width at font size 1, for when the game can't measure it
--   em      font, flags and text -> the measured width at font size 1
local NUMBER = { REF = 20, LEAST = 6, EM = 0.62, em = {} }
Slot.FACE = 4.5 / 37                           -- the frame's width as a share of the slot, in the widest finish
Slot.SLIM = 1.6                                -- a slim slot's frame is this many times thinner
Slot.WIDEST = { stack = "99", time = "90m" }   -- the widest text of each kind (times are UI.AuraTime's)
Slot.COUNT_DIGITS, Slot.COUNT_MOST = 2, 6      -- the least and most digits a count is sized for

function Slot.Face(units, slim)
	return units * Slot.FACE / (slim and Slot.SLIM or 1)
end

-- Returns the width of `widest` at font size 1.
local function NumberEm(widest, file, flags)
	local key = file .. "\n" .. flags .. "\n" .. widest
	local em = NUMBER.em[key]
	if em then return em end
	local ruler = Shy.Theme.Ruler()
	ruler:SetFont(file, NUMBER.REF, flags)
	local w = ruler:GetUnboundedStringWidthForText(widest)
	if type(w) ~= "number" or issecretvalue(w) or w <= 0 then return #widest * NUMBER.EM end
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
	-- The game centers the font's ascender and descender, so the middle of the digits is `under` off the string's.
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

-- Finishes (Slot.STYLES) are the designs of a slot's frame. The colors and color functions for them come first. The
-- area under the icon, the "well", is separate. Its designs are in GROUNDS.
--   piece           the frame's art (DRAWN_PIECES), or false for no frame
--   color, empty    the frame's color, normally and in an empty slot: a name in Skin.colors, "accent", a color, or a
--                   function that returns one
--   well            the well's color, if the look has no design for it
--   halo            when a glow in your color shows around the slot: "rest" (always), "hover", or nil for never
--   mark            the piece that gets a mark's color, for frames that can't be tinted or are too thin
--   own             the frame's art is already colored
--   frameKey        the color of the frame's second layer
--   frameTone       the same as a tone of your color, so a gradient runs across a row of slots
--   added           the second layer is drawn with ADD
--   game            Blizzard's button design. atlas, item: Blizzard's art for it
local SLAB_WELL = { 0.05, 0.05, 0.06 }
-- The art of these two is nearly black with a light rim, so a grey tint is enough.
local OBSIDIAN, OBSIDIAN_IDLE = { 0.62, 0.62, 0.68 }, { 0.42, 0.42, 0.46 }
local PLAIN_STEEL, PLAIN_STEEL_IDLE = { 0.80, 0.81, 0.84 }, { 0.52, 0.53, 0.56 }
local TRAIL = { glass = { 0.86, 0.88, 0.94 }, idle = { 0.62, 0.63, 0.68 } }   -- the glass bevel
-- Returns a function that gives the accent's hue with a saturation of at most `s` and lightness `l`.
local function Hued(s, l)
	return function()
		local Theme = Shy.Theme
		local h, sat = Theme.ToHSL(Theme.Accent())
		local r, g, b = Theme.FromHSL(h, math.min(sat, s), l)
		return { r, g, b }
	end
end
-- A darker accent, since the full one is too much around every icon of a bar.
local function Laced()
	local r, g, b = Shy.Theme.Accent()
	return { r * 0.7, g * 0.7, b * 0.7 }
end
-- Gilt's color is a metal close to your accent (Theme.Gilt). IDLE dims each channel for an empty slot.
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
-- Vine's art is already colored, so it's tinted white. A second layer over the thin strands (VINE_KEY) has a muted accent.
local VINED, VINED_IDLE = { 1, 1, 1 }, { 0.72, 0.72, 0.72 }
local VINE_KEY = Hued(0.36, 0.42)
-- Inked's art is white ink tinted black, so an item's quality can color it. It has to be pure black: at 0.03 it already
-- showed as grey. `deep` is how far its well goes toward black (Theme.Sink).
local INKED = { 0, 0, 0 }
local INK_WELL = { deep = 0.45 }
-- The colors of the wells. Each is a Theme.Tone, so with a gradient accent every slot of a row gets the color of its
-- place in the gradient.
--   wash        how far a grey well goes toward the gradient's color
--   fillLight   the brightest channel of a color given for a special bag, on a well with `fillKey`
local WELL = { wash = 0.6, fillLight = 0.85 }
-- A mostly grey color. `base` is a color or a function that returns one, and `k` multiplies it. In a gradient it takes
-- the gradient's hue but keeps its brightness.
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
-- Like Hued above.
function WELL.Hued(s, l)
	local function Of(r, g, b)
		local Theme = Shy.Theme
		local h, sat = Theme.ToHSL(r, g, b)
		return Theme.FromHSL(h, sat < s and sat or s, l)
	end
	return Shy.Theme.Tone(function() return Of(Shy.Theme.Accent()) end, Of)
end
WELL.ink = Shy.Theme.Tone(function()
	local r, g, b = Shy.Theme.Accent()
	return Shy.Theme.Sink(r, g, b, INK_WELL.deep)
end, function(r, g, b) return Shy.Theme.Sink(r, g, b, INK_WELL.deep) end)
WELL.key = Shy.Theme.Tone(function() return Shy.Theme.Accent() end, function(r, g, b) return r, g, b end)
WELL.slab = WELL.Wash(SLAB_WELL, 1)
WELL.plain = WELL.Wash(C.well, 1)
-- Blizzard's button designs. There are two ways to draw them:
--   The "game" finish and well are our copies of Blizzard's action button, in the theme's metal (Slot.GameMetal). They
--   have small sizes and show up on dark panels, which Blizzard's art doesn't.
--   The "native" ones are Blizzard's files: GAME.atlas on action buttons, GAME.item on all other slots.
-- This table is the first way: our pieces for the frame, a well with an icon and an empty well.
local GAME = { frame = "forever", full = "foreverWell", empty = "foreverEmpty",
	-- Bag slots (opts.bag) use Blizzard's bag art instead (ContainerFrame.lua). bagFrame is tinted by quality.
	bagFull = "bags-item-slot64", bagEmpty = "bags-item-slot-blank", bagFrame = "Interface\\Common\\WhiteIconFrame" }
-- The art of an action button (ActionButtonTemplate.xml). full and slot are both drawn under the icon. frame, pushed,
-- lit, flash and border are 46 by 45 at the top left of a 45-unit button.
--   wide       their width as a share of the button's
--   maskSize   the icon's mask, centered, as a share of the button
GAME.atlas = { kind = "action", frame = "UI-HUD-ActionBar-IconFrame", full = "UI-HUD-ActionBar-IconFrame-Background",
	empty = "UI-HUD-ActionBar-IconFrame-Background", slot = "UI-HUD-ActionBar-IconFrame-Slot",
	pushed = "UI-HUD-ActionBar-IconFrame-Down", lit = "UI-HUD-ActionBar-IconFrame-Mouseover",
	flash = "UI-HUD-ActionBar-IconFrame-Flash", border = "UI-HUD-ActionBar-IconFrame-Border",
	mask = "UI-HUD-ActionBar-IconFrame-Mask", wide = 46 / 45, maskSize = 64 / 45 }
-- The same for a bar without art behind it (opts.row), as in Blizzard's UpdateButtonArt (ActionButtonOverrides.lua): no
-- `slot` art, and a frame and pushed art 51 units square. square: that size as a share of the button.
GAME.row = setmetatable({ row = true, frame = "UI-HUD-ActionBar-IconFrame-AddRow",
	pushed = "UI-HUD-ActionBar-IconFrame-AddRow-Down", square = { frame = 51 / 45, pushed = 51 / 45 } },
	{ __index = GAME.atlas })
-- The art of an item button (ItemButtonTemplate.xml). The frame is 64 units square on a 37-unit button, centered and
-- one unit down (frameK, frameY, as shares of the slot). lit is drawn with ADD. border is tinted by the item's quality.
-- empty is for a slot that shows its bag's icon.
GAME.item = { kind = "item", frame = "Interface\\Buttons\\UI-Quickslot2", frameK = 64 / 37, frameY = 1 / 37,
	pushed = "Interface\\Buttons\\UI-Quickslot-Depress", lit = "Interface\\Buttons\\ButtonHilight-Square",
	border = "Interface\\Common\\WhiteIconFrame", full = "bags-item-slot64", empty = "bags-item-slot-blank" }
-- The art behind Blizzard's main bar (MainActionBar.xml), for a button size of 45.
--   frame     a nine-slice atlas, reaching past the buttons by `out` (left, top, right, bottom)
--   divider   drawn between two buttons of a row no further apart than `gap`. It's `width` wide and reaches `over` into
--             the next button. top, bottom and center are its three slices
GAME.bar = { frame = "UI-HUD-ActionBar-Frame", out = { 6, 6, 4, 5 }, button = 45, divider = {
	top = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeTop", bottom = "UI-HUD-ActionBar-Frame-Divider-ThreeSlice-EdgeBottom",
	center = "!UI-HUD-ActionBar-Frame-Divider-ThreeSlice-Center", width = 12, over = 5, gap = 2 } }
local BAG_ICON = { 0.5, 0.5, 0.5, 0.6 }
local WHITE = { 1, 1, 1 }
WELL.game = WELL.Wash(function() return (Slot.GameMetal("well")) end, 1)
-- The well designs
--   file      the art. hands: how many versions there are. Each slot gets one, so a grid of empty slots looks less even
--   body      how bright the art's main area is, 0 to 1. The colors make up for it (Lifted), so every well is about
--             as bright as the plain one
--   color     its color
--   key       the color of a second layer on top. added: that layer is drawn with ADD. fillKey: a special bag's color
--             goes on it too
--   game      Blizzard's design. native: Blizzard's files, never colored (see GAME)
local GROUNDS = {
	native = { name = "The game's", hands = 0, body = 1, game = true, native = true },
	game = { name = "Forever", hands = 0, body = 1, game = true },
	forged = { file = "WellForged", hands = 1, body = 0.5, color = Lifted(2.0) },
	glass = { file = "WellGlass", hands = 1, body = 0.45, color = Lifted(2.2) },
	frost = { file = "WellFrost", hands = 2, body = 0.42, color = Lifted(2.4) },
	obsidian = { file = "WellObsidian", hands = 1, body = 0.12, color = Deepened(0.62) },
	hide = { file = "WellHide", hands = 1, body = 0.38, color = Lifted(2.6) },
	brushed = { file = "WellBrushed", hands = 1, body = 0.5, color = Lifted(2.0) },
	bronze = { file = "WellBronze", hands = 2, body = 0.5, color = Lifted(2.0) },
	rust = { file = "WellRust", hands = 3, body = 0.36, color = { 0.50, 0.49, 0.48 }, key = WELL.key },
	char = { file = "WellChar", hands = 3, body = 0.15, color = Deepened(0.55) },
	ink = { file = "WellInk", hands = 3, body = 0.29, color = WELL.ink },
	scales = { file = "WellScales", hands = 1, body = 0.42, color = Lifted(2.6) },
	bound = { file = "WellBound", hands = 1, body = 0.42, color = Deepened(0.5) },
	rain = { file = "WellRain", hands = 3, body = 0.12, color = Deepened(0.6) },
	moss = { file = "WellMoss", hands = 3, body = 0.16, color = WELL.Hued(0.265, 0.49) },
	lichen = { file = "WellMoss", hands = 3, body = 0.16, color = WELL.Hued(0.5, 0.62) },
	galaxy = { file = "WellGalaxy", hands = 3, body = 0.5, color = { 0.5, 0.5, 0.5 }, key = WELL.key },
	road = { file = "WellRoad", hands = 1, body = 1, color = { 1, 1, 1 }, key = WELL.key, added = true, fillKey = true },
	tile = { file = "WellTile", hands = 2, body = 1, color = { 1, 1, 1 }, key = WELL.key, added = true, fillKey = true },
}
Slot.GROUNDS = GROUNDS
-- The names and the order of the wells in the theme's picker (Slot.SetGround)
local GROUND_NAMES = { forged = "Knurled steel", glass = "Dark glass", frost = "Frosted glass", obsidian = "Obsidian",
	hide = "Padded leather", brushed = "Brushed steel", bronze = "Hammered bronze", rust = "Scrap steel", char = "Char",
	ink = "Brushed ink", scales = "Reptile hide", bound = "Polished leather", rain = "Rain", moss = "Moss", lichen = "Lichen",
	galaxy = "Deep space", road = "Glass pane", tile = "Lit tile" }
Slot.GROUND_ORDER = { "native", "game", "forged", "glass", "frost", "obsidian", "hide", "brushed", "bronze", "rust", "char", "ink", "scales",
	"bound", "rain", "moss", "lichen", "galaxy", "road", "tile" }
for key, name in pairs(GROUND_NAMES) do GROUNDS[key].name = name end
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
	{ key = "tile", name = "Glass tile", piece = "tile", color = TRAIL.glass, empty = TRAIL.idle, well = SLAB_WELL, halo = "hover",
		frameTone = WELL.key, added = true },
	{ key = "game", name = "Forever", piece = "forever", game = true, own = true },
	{ key = "native", name = "The game's", piece = "forever", game = true, own = true, atlas = GAME.atlas, item = GAME.item },
	{ key = "none", name = "No frame", piece = false, color = "metal", empty = "idle" },
}
local STYLE_BY_KEY = {}
for _, style in ipairs(Slot.STYLES) do STYLE_BY_KEY[style.key] = style end

local MEDIA = Shy.MEDIA
local SOLID = "Interface\\Buttons\\WHITE8X8"
local SHADE = Shy.Theme.SWIPE   -- the default swipe color (CooldownFrameTemplate)

-- The pieces of a slot. Each is a file SlotNow<name in FILES>.
--   frame, well, glow   the beveled frame, the plain well, the frame as light
--   flat                a thin flat frame, for slots that only show something
--   new                 the "new item" line inside the frame
--   ring                only the frame's band, for Slot.Ring
--   drop                the dropdown arrow on the bottom (slot:Drop)
--   halo                a glow around the slot (Slot.HALO)
--   band, glass, obsidian, double, corners, inset, stitch, plate, ink, lace, saddle, gilt, neon, phosphor, vine, trail,
--   tile, forever       the frames of the finishes
--   inkTone, markBand   for a mark's color (a finish's `mark`): the flat area inside the ink, and a glowing band
--                       inside the outline
--   quality, glint      an item's quality: a line around the outer edge, and a highlight on it
--   vineKey, trailKey, tileKey   the second layers of the vine, glass bevel and glass tile frames
--   foreverWell, foreverEmpty   the "game" wells (GAME)
local DRAWN_PIECES = { "frame", "well", "glow", "flat", "new", "ring", "drop", "halo", "band", "glass", "obsidian", "double", "corners",
	"inset", "stitch", "plate", "ink", "inkTone", "lace", "saddle", "gilt", "neon", "phosphor", "vine", "vineKey", "trail", "trailKey", "tile", "tileKey", "markBand", "quality", "glint",
	"forever", "foreverWell", "foreverEmpty" }
local FILES = { frame = "Frame", well = "Well", glow = "Glow", flat = "Flat", new = "New", ring = "Ring", drop = "Drop", halo = "Halo",
	band = "Band", glass = "Glass", obsidian = "Obsidian", double = "Double", corners = "Corners", inset = "Inset", stitch = "Stitch",
	plate = "Plate", ink = "Ink", inkTone = "InkTone", lace = "Lace", saddle = "Saddle", gilt = "Gilt", neon = "Neon",
	phosphor = "Phosphor", vine = "Vine", vineKey = "VineKey", trail = "Trail", trailKey = "TrailKey", tile = "Tile", tileKey = "TileKey", markBand = "MarkBand", quality = "Quality", glint = "Glint",
	forever = "Forever", foreverWell = "WellForever", foreverEmpty = "WellForeverEmpty" }
-- Returns the piece name of a well design: "ground<key>", with a number for the second version up (`hand`), and with
-- "Key" for its second layer.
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
-- Piece -> file. count: a stack count's offsets from the bottom right of a 37-unit slot.
local SQUARE = { count = { 3, 2 } }
for _, piece in ipairs(DRAWN_PIECES) do SQUARE[piece] = MEDIA .. "SlotNow" .. FILES[piece] end
-- Slim slots (action buttons) have thinner frames, in files SlotSlim<name>. Pieces without one use the normal file.
--   files   piece -> file
--   on      region -> true if it has a slim slot. Textures that follow it there (Slot.Follow) are slim too
local SLIM = { files = {}, on = setmetatable({}, { __mode = "k" }), pieces = { "frame", "glow", "new", "markBand", "inkTone",
	"vineKey", "band", "glass", "obsidian", "double", "corners", "inset", "stitch", "plate", "ink", "lace", "saddle", "gilt",
	"neon", "phosphor", "vine", "trail", "trailKey", "tile", "tileKey", "forever" } }
for _, piece in ipairs(SLIM.pieces) do SLIM.files[piece] = MEDIA .. "SlotSlim" .. FILES[piece] end

local slots = setmetatable({}, { __mode = "k" })       -- every slot
-- Well texture -> slot. The game never frees a texture, so this keeps the slot alive even if its owner doesn't.
local heldBy = setmetatable({}, { __mode = "k" })
local following = setmetatable({}, { __mode = "k" })   -- texture -> { piece, to, x, y, size }
local followingOn = setmetatable({}, { __mode = "k" }) -- region -> { texture -> its entry in following }
local shaded = setmetatable({}, { __mode = "k" })      -- cooldown -> its swipe settings

-- Returns the player's pick: a key of Slot.STYLES, or "auto".
function Slot.Style()
	local db = Shy.core.db
	local key = db and db.slotStyle
	return STYLE_BY_KEY[key] and key or "auto"
end

-- Returns the entry of Slot.STYLES for a look. `pick` replaces the player's pick, for a preview.
function Slot.StyleFor(look, pick, x)
	local key = pick or Slot.Style()
	if key == "auto" or not STYLE_BY_KEY[key] then key = LookPick(look, "slot", STYLE_BY_KEY, x) or "bevel" end
	return STYLE_BY_KEY[key]
end

-- Returns the player's pick: a key of Slot.GROUNDS, "plain" for the plain well, or "auto".
function Slot.Ground()
	local db = Shy.core.db
	local key = db and db.slotGround
	if key == "plain" or GROUNDS[key] then return key end
	return "auto"
end

-- Returns the key of the well in use for a look, or nil for the plain well.
function Slot.GroundFor(look, x)
	local pick = Slot.Ground()
	if pick == "plain" then return nil end
	if pick ~= "auto" then return pick end
	return LookPick(look, "ground", GROUNDS, x)
end

-- Returns the color for Blizzard-style art, and whether to desaturate the art first. It's your accent as a metal
-- (UI.NativeMetal) in a look that keeps the game's art, else the theme's metal.
--   part      "bag": the border of a bag slot, which stays uncolored so it doesn't look like an item's quality.
--             "well": a weaker tint
--   gameArt   UI.LookGameArt()'s answer, if you have it already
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

-- Returns the well art for a slot with a "game" or "native" well: an atlas name or one of our pieces.
local function GameWell(slot)
	local ground = slot.ground and GROUNDS[slot.ground]
	if ground and ground.native then
		if slot.button then return slot.empty and GAME.atlas.empty or GAME.atlas.full end
		return slot.empty and slot.bagFile ~= nil and GAME.Pictures(slot.look) and GAME.item.empty or GAME.item.full
	end
	if slot.bag then return slot.empty and GAME.Pictures(slot.look) and GAME.bagEmpty or GAME.bagFull end
	return slot.empty and GAME.empty or GAME.full
end

-- Whether empty bag slots show the bag's icon in a look.
function GAME.Pictures(look)
	return Shy.UI.LookSays("bagPicture", look) ~= false
end

-- Sets one of Blizzard's atlases on a texture, or the look's art for that atlas (UI.GamePiece). Returns that art's
-- table, or nil if it's Blizzard's. A nil `look` never replaces it.
function GAME.Wear(texture, atlas, look)
	local own = look and Shy.UI.GamePiece and Shy.UI.GamePiece(atlas, look)
	if own then
		texture:SetTexture(own.file)
		texture:SetTexCoord(own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord)
		return own
	end
	-- A look can also use a different atlas of Blizzard's (its `gameNames`).
	local names = look and Shy.UI.LookSays and Shy.UI.LookSays("gameNames", look)
	texture:SetAtlas(names and names[atlas] or atlas, false, nil, true)   -- true: resets the tex coords
end
-- The same for other addons, in the current look by default. The returned table has the file, its tex coords, `per`
-- (texels per unit) and `slice` (nine-slice margins in units: left, top, right, bottom).
function Slot.GameWear(texture, atlas, look)
	return GAME.Wear(texture, atlas, look or Shy.Theme.Look())
end
-- Slot.Seat draws a slot's art at another size. The art is then anchored to an empty texture, the "seat". GAME.At gives
-- what the art over `to` is anchored to, and its scale (1 without a seat).
GAME.seats = setmetatable({}, { __mode = "kv" })   -- region -> its seat
GAME.slotOf = setmetatable({}, { __mode = "kv" })  -- region -> the slot over it
function GAME.At(to)
	local seat = to and GAME.seats[to]
	if seat then return seat, seat.shyK end
	return to, 1
end

-- Lays one of Blizzard's atlases over the whole slot, inset by x, y. Here and below, a nil `to` keeps the anchors.
local function GameLay(texture, atlas, to, x, y, look)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	GAME.Wear(texture, atlas, look)
	if not to then return end
	to = GAME.At(to)
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	texture:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end

-- Lays an atlas at the slot's top left, `size` high and `wide` times that wide, as Blizzard's action button does.
function GAME.Top(texture, atlas, to, x, y, size, wide, look)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	GAME.Wear(texture, atlas, look)
	if not to then return end
	local at, k = GAME.At(to)
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", at, "TOPLEFT", x, -y)
	texture:SetSize(size * (wide or 1) * k, size * k)
end
-- Lays the piece `name` of `art` (GAME.atlas or GAME.row) with the size that art gives it.
function GAME.Piece(texture, art, name, to, x, y, size, look)
	local square = art.square and art.square[name]
	if square then return GAME.Top(texture, art[name], to, x, y, size * square, nil, look) end
	GAME.Top(texture, art[name], to, x, y, size, art.wide, look)
end
-- on       region -> its slot, if that slot has Blizzard's button art
-- follow   what a texture that follows such a slot (Slot.Follow) shows: piece -> key of the art
-- plain    the same for all other slots: piece -> our piece
GAME.on = setmetatable({}, { __mode = "k" })
GAME.follow = { pushed = "pushed", checked = "lit", flash = "flash", border = "border" }
GAME.plain = { pushed = "glow", checked = "glow", flash = "glow", border = "frame" }
function GAME.Blend(texture, mode)
	if texture.shyBlend == mode then return end
	texture.shyBlend = mode
	texture:SetBlendMode(mode)
end

function Slot.CountSeat()
	local at = SQUARE.count
	return at[1], at[2]
end

-- Returns the piece that gets a mark's color, or nil for the frame.
local function MarkPiece(style, flat)
	if flat or style.piece == false then return nil end
	return style.mark
end

function Slot.MarkApart()
	return MarkPiece(Slot.StyleFor()) ~= nil
end

local function Over(region, to, x, y)
	if not to then return end
	to = GAME.At(to)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end

-- Returns a slot's width: `size` if given, else measured, else a bag slot's. The region may have no size yet when the
-- slot is made, so callers that know it should pass it.
local function SizeOf(to, x, size)
	if size then return size end
	local ok, width = Read(to, "GetWidth", true)
	width = (ok and width or 0) - 2 * (x or 0)
	return width > 0 and width or Slot.SIZE
end

-- Sets a file with mipmaps. UI.Mipped stores fields on the texture, so don't use it on one of Blizzard's
-- (`theirs`).
local function Mip(texture, file, theirs)
	if theirs then return texture:SetTexture(file, nil, nil, "TRILINEAR") end
	return UI.Mipped(texture, file)
end

-- Lay stretches a piece over a region. For our textures it only sets what changed since the last time (`laid`), so
-- drawing a slot again is cheap. Any other code that sets a piece's art or place has to call Slot.Unlaid. Blizzard's
-- textures (`theirs`) are set in full each time, since Blizzard may have changed them.
local laid = setmetatable({}, { __mode = "k" })   -- texture -> { to, x, y, file }
function Slot.Unlaid(texture) laid[texture] = nil end
local function Lay(texture, piece, to, x, y, theirs)
	local style = (piece == "mark" or piece == "frame") and Slot.StyleFor() or nil
	if piece == "mark" then piece = MarkPiece(style) or "frame" end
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
	local at = GAME.At(to)
	if to and (was.to ~= at or was.x ~= x or was.y ~= y) then
		was.to, was.x, was.y = at, x, y
		Over(texture, to, x, y)
	end
	if was.file ~= file then
		was.file = file
		Mip(texture, file)
		if not was.clean then
			was.clean = true
			texture:ClearTextureSlice()
			texture:SetTexCoord(0, 1, 0, 1)
		end
	end
end

local function LayGameWell(slot, to, x, y)
	local art = GameWell(slot)
	slot.wellArt = art
	local ground = slot.ground and GROUNDS[slot.ground]
	if slot.bag or (ground and ground.native) then return GameLay(slot.well, art, to, x, y, slot.look) end
	Lay(slot.well, art, to, x, y)
end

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
		-- Only Blizzard's button art needs the icon masked.
		if not (game and game.gameArt.mask) then return end
		texture:SetAtlas(game.gameArt.mask)
		local at, k = GAME.At(f.to)
		texture:ClearAllPoints()
		texture:SetPoint("CENTER", at, "CENTER", 0, 0)
		local side = game.size * game.gameArt.maskSize * k
		texture:SetSize(side, side)
	elseif f.piece == "mask" then
		LayMask(texture, f.to, f.x, f.y)
	else
		Lay(texture, GAME.plain[f.piece] or f.piece, f.to, f.x, f.y, true)   -- true: most are Blizzard's textures
	end
end

-- Keeps a texture looking like a piece of the slot when the finish changes.
--   piece   "glow", "frame", "well", "mark" (the piece a mark's color goes on) or "mask" for a mask texture. For
--           buttons: "pushed", "checked", "flash", "border" and "iconMask", which use Blizzard's art if the slot has it
--   to      the region to cover, inset by x, y. nil keeps the texture's anchors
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

local WHOLE, ORIGIN = nil, nil
-- Applies swipe settings: a ring, other art (f.square) or only the color. f.ours: it has a texture of ours.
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

-- Stores a cooldown's color and returns its settings.
local function Shaded(cooldown, opts)
	local f = shaded[cooldown] or {}
	shaded[cooldown] = f
	local color = opts.color or SHADE
	f[1], f[2], f[3], f[4] = color[1], color[2], color[3], color[4] or 1
	return f
end

-- Sets the cooldown swipe over a slot. opts (all optional):
--   color   { r, g, b, a }, the game's dark one by default
--   square  the swipe's art, a solid square by default
-- A swipe texture can't be read back, so Unswipe sets the solid one.
function Slot.Swipe(cooldown, opts)
	opts = opts or {}
	local f = Shaded(cooldown, opts)
	f.ring, f.square = nil, opts.square
	Shade(cooldown, f)
end

-- Runs the cooldown around the slot's frame. To show the time left, don't reverse the cooldown. opts: color.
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

-- Colors one of a slot's pieces and keeps its alpha. Only sets a color that changed (shyR, shyG, shyB).
-- over: for a color made from the accent, the frame a gradient runs across.
local function Tinted(region, c, over)
	if Shy.Theme.Ramps(c) then
		Shy.Theme.Along(region, over)
		if region.shyRamp == c then return end
		region.shyRamp = c
		return Shy.Theme.Tint(region, c, OwnAlpha(region))
	end
	local r, g, b = c[1], c[2], c[3]
	if not region.shyRamp and region.shyR == r and region.shyG == g and region.shyB == b then return end
	region.shyRamp = nil
	region.shyR, region.shyG, region.shyB = r, g, b
	local alpha = region:GetAlpha()
	region:SetVertexColor(r, g, b)
	region:SetAlpha(alpha)
end

-- Colors a piece with a color or a Theme.Tone, at alpha `a`. It goes through the theme so a tone follows a gradient.
-- Does nothing if neither changed.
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

local HALO_ALPHA, HALO_REST = 0.7, 0.32   -- under the mouse, and always shown (a finish with halo = "rest")

local function Look()
	return Shy.Theme.Look()
end

local function StyleOf(slot)
	return slot.style or Slot.StyleFor(slot.lookFixed, slot.styleKey, slot.sample)
end

-- Returns the piece for the frame, or nil for no frame.
local function FrameFor(slot, style)
	if style.piece == false then return nil end
	if slot.flat then return "flat" end
	return style.piece
end

-- Returns a finish's color as a table. "accent" returns a table that's reused, as Calm does, so don't keep it.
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

-- The least alpha of a well with opts.glazed, whose alpha follows the Background setting
local GLAZE = UI.GROUND.glaze

-- Limits how colorful a frame without a mark is, so it never looks like an item's quality. CALM is the most chroma.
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

-- How a slot shows an item's quality (slot:Quality). There are two ways, by finish (QUALITY.Way):
--   "frame"   the frame gets the quality's color
--   "edge"    a line around the outer edge gets it, with a highlight (glint) and a glow (halo). The frame is only mixed
--             a little with it. For frames whose art is already colored, or slots without a frame
-- For poor and common items the frame is metal: dull and dark for poor, a little darker than normal for common.
--   glint          the highlight's alpha. light: how far its color goes toward white
--   tone, depth    how far the frame's color goes toward the quality's, and its brightness after that
--   white          the brightness of a common item's frame
--   dull, worn     a poor item's frame: how much color it keeps, and how far it goes toward `pewter`
--   bloom          the glow's alpha, from uncommon up
local QUALITY = {
	glint = 0.55, light = 0.55, tone = 0.55, depth = 0.78, white = 0.8, dull = 0.5, worn = 0.9, pewter = { 0.15, 0.15, 0.17 },
	bloom = { 0.16, 0.30, 0.42, 0.55 },
	faint = 0.42, faintNew = 0.22,   -- alphas in a dimmed slot (slot:Dim)
	colors = {},                     -- quality -> { line = its color, light = the glint's }
}

-- Returns { line, light } for a quality, or nil if the game has no color for it. It's the game's color (players can
-- change it) made as bright as possible, so the dark blue of rare shows up too.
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

-- Returns the frame's color for a quality with the color `line`, a common item (`white`) or a poor one (neither).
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

-- A finish can choose with a `quality` field.
function QUALITY.Way(style)
	return style.quality or ((style.own or style.piece == false) and "edge" or "frame")
end
Slot.QualityWay = QUALITY.Way

-- Lays the line (slot.gem) and its glint, and makes them the first time.
function QUALITY.Lay(slot)
	if not slot.gem then
		slot.gem = slot.owner:CreateTexture(nil, "OVERLAY", nil, -8)
		slot.glint = slot.owner:CreateTexture(nil, "OVERLAY", nil, -7)
		slot.glint:SetBlendMode("ADD")
		slot[#slot + 1], slot[#slot + 2] = slot.gem, slot.glint
	end
	-- With Blizzard's item art, the line is its white icon border.
	local art = slot.gameArt
	if art and art.kind == "item" then
		GAME.Over(slot.gem, art.border, slot.to, slot.x, slot.y)
		return
	end
	Lay(slot.gem, "quality", slot.to, slot.x, slot.y)
	Lay(slot.glint, "glint", slot.to, slot.x, slot.y)
end

local function Grey(region, on)
	on = on and true or false
	if region.shyGrey == on then return end
	region.shyGrey = on
	region:SetDesaturated(on)
end
-- Shows or hides a piece if that changed. Code that calls Show or Hide directly has to clear shyShown (Own, LetGo).
local function Shown(region, on)
	on = on and true or false
	if region.shyShown == on then return end
	region.shyShown = on
	region:SetShown(on)
end
-- The halo is created with the slot, to be under other textures on its sublevel (a button's light). It's only laid when
-- it first shows.
local function LayHalo(slot)
	slot.haloLaid = true
	local reach = Slot.HALO * slot.size / Slot.SIZE
	Lay(slot.halo, "halo", slot.to, slot.x - reach, slot.y - reach)
end
-- Pieces that are only created when first needed, by SlotPiece. `lip` shows a mark's color on finishes with a `mark`
-- piece.
local LATE_PIECES = { lip = { "OVERLAY", -8 }, new = { "OVERLAY", -7 } }
local function SlotPiece(slot, name)
	local t = rawget(slot, name)
	if t then return t end
	local p = LATE_PIECES[name]
	t = slot.owner:CreateTexture(nil, p[1], nil, p[2])
	slot[#slot + 1], slot[name] = t, t
	Skin.Claim(t)
	laid[t] = { clean = true }
	t.shyShown = true
	if name == "new" then
		Lay(t, "new", slot.to, slot.x, slot.y)
		if slot.dim then t:SetAlpha(QUALITY.faintNew) end
	else
		if slot.markPiece then Lay(t, slot.markPiece, slot.to, slot.x, slot.y) end
		if slot.dim then t:SetAlpha(QUALITY.faint) end
	end
	return t
end
-- Creates a late piece hidden. On the same sublevel, textures draw in the order they're created, so this comes before
-- creating a piece that has to be above it.
local function Under(slot, name)
	if not rawget(slot, name) then Shown(SlotPiece(slot, name), false) end
end
-- Reading slot.lip or slot.new creates it.
SlotMixin.__index = function(slot, key)
	local v = SlotMixin[key]
	if v ~= nil or not LATE_PIECES[key] or not rawget(slot, "owner") then return v end
	Under(slot, key)
	return rawget(slot, key)
end

-- A well's second layer (WellKey) shows, hides and fades with the well, through hooks. They use the arguments of each
-- call and don't read the well, because on an aura button its state is secret in combat.
local function KeyFollows(well, shown, alpha)
	local slot = heldBy[well]
	local key = slot and slot.wellKey
	if not key then return end
	if shown ~= nil then slot.wellShown = shown end
	Shown(key, slot.keyed == true and slot.wellShown ~= false)
	if alpha ~= nil then key:SetAlpha(alpha) end   -- a secret alpha works too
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

-- Returns the frame's second layer, created the first time. Colors shows it.
local function FrameKey(slot)
	local key = slot.frameKey
	if key then return key end
	Under(slot, "lip")
	key = slot.owner:CreateTexture(nil, "OVERLAY", nil, -8)
	slot.frameKey = key
	return key
end

-- Colors all of a slot's pieces and shows the right ones. `tones`: only the accent changed, so the well, the frame, the
-- lip and the new line aren't shown or hidden.
local function Colors(slot, tones)
	local mark, off = slot.mark, slot.off or slot.hidden
	local style = StyleOf(slot)
	local gameArt = (UI.LookGameArt and UI.LookGameArt()) or false
	local metal, grey = Slot.GameMetal(slot.bag and "bag" or nil, gameArt)
	local _, wellGrey = Slot.GameMetal("well", gameArt)
	-- A mark replaces the quality.
	local quality = not mark and not slot.bare and not off and slot.quality or nil
	local jewel = quality and quality > Enum.ItemQuality.Common and QUALITY.Jewel(quality) or nil
	local edged = QUALITY.Way(style) == "edge"
	local lined = jewel ~= nil and not slot.flat and edged
	-- Blizzard's item art shows the quality on its icon border, in the game's color.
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
	-- The well's color: the one asked for (slot.fill, as for a special bag), else its design's, else the finish's, else
	-- the theme's.
	local ground = slot.ground and GROUNDS[slot.ground]
	local gameWell = ground ~= nil and ground.game == true
	if gameWell and slot.wellArt ~= GameWell(slot) then LayGameWell(slot) end
	local alpha = (slot.glazed and GLAZE + (1 - GLAZE) * UI.GroundAlpha(not slot.lookFixed and slot.look or nil) or 1) * Slot.WellArt()
	local well, keyFill = slot.fill, nil
	-- Blizzard's well isn't colored if the player picked it, or on a bag slot. If the look picked it, it is.
	local untouched = gameWell and ground.native and (slot.untouched or slot.bag or Slot.Ground() == "native")
	if untouched then
		well, alpha = WHITE, 1
	elseif well then
		if type(well) == "function" then well = well() end
		if ground and ground.fillKey then
			-- The color goes on the second layer only, brightened to WELL.fillLight.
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
	-- No icon covers an empty slot's well, so it fades with the frame.
	if slot.dim and slot.empty then alpha = alpha * QUALITY.faint end
	Toned(slot.well, well, alpha)
	Grey(slot.well, gameWell and not untouched and (wellGrey or slot.fill ~= nil))
	-- The well's second layer. slot.keyed: whether it's in use.
	if slot.wellKey then
		if gameWell and ground.native and slot.button and not slot.row then
			-- Here it's Blizzard's `slot` art (GAME.atlas).
			slot.keyed = true
			Toned(slot.wellKey, well, alpha)
			Grey(slot.wellKey, not untouched and (wellGrey or slot.fill ~= nil))
		else
			slot.keyed = ground ~= nil and ground.key ~= nil and (not slot.fill or keyFill ~= nil)
			if slot.keyed then Toned(slot.wellKey, keyFill or ground.key, alpha) end
			Grey(slot.wellKey, false)
		end
	end
	-- An empty bag slot shows its bag's icon in your accent, as faint as in the game's combined bags
	-- (EMPTY_BAG_SLOT_EFFECT_COLOR).
	local bagIcon = slot.bagIcon
	if bagIcon then
		local show = slot.bag and slot.empty and slot.bagFile ~= nil and not off and GAME.Pictures(slot.look)
		if show then
			local c = rawget(_G, "EMPTY_BAG_SLOT_EFFECT_COLOR")
			local alpha = c and c.GetRGBA and select(4, c:GetRGBA()) or BAG_ICON[4]
			local r, g, b = Shy.Theme.Accent()
			if itemArt and c and c.GetRGBA then r, g, b, alpha = c:GetRGBA() end
			bagIcon:SetVertexColor(r, g, b, alpha)
		end
		Shown(bagIcon, show)
	end
	local frame =(mark and not lipped and mark) or slot.steel
	-- Blizzard's art that the player picked only gets a mark's color.
	if slot.untouched and not (mark and not lipped) then frame = WHITE end
	-- A bag slot never gets your accent, which would look like a quality.
	local bagSteel = slot.bag and Shy.UI.NativeGameMetal and Shy.UI.NativeGameMetal() or nil
	if not frame then
		local worn = (bagSteel and style.color == "metal") and bagSteel or Hue(style.color)
		frame = style.game and metal or Calm((slot.empty and Hue(style.empty)) or worn)
		if quality ~= nil and not slot.empty and not itemArt then
			-- An item's frame starts from the theme's metal, not from the finish's color (Inked's black).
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
	Tinted(slot.frame, frame, slot.rampOver)
	Grey(slot.frame, style.game and frame ~= WHITE and (grey or frame ~= metal))
	-- The frame's second layer, darker in an empty slot. Not with slot:Steel.
	local frameKey = slot.frameKey
	if frameKey then
		local keyed = slot.frameKeyed and not slot.steel and not off and not slot.bare
		if keyed and style.frameTone then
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
	Tinted(slot.hover, slot.gameArt and WHITE or C.hover)
	local lip, new = not off and lipped and not slot.bare, not off and slot.fresh == true
	local hasLip, hasNew = rawget(slot, "lip"), rawget(slot, "new")
	if new or hasNew then hasNew = SlotPiece(slot, "new") Tinted(hasNew, UI.colors.hot) end
	if lipped and (lip or hasLip) then hasLip = SlotPiece(slot, "lip") Tinted(hasLip, mark) end
	if not tones then
		slot.well:SetShown(not off and slot.showWell)
		if slot.wellKey then KeyFollows(slot.well) end
		Shown(slot.frame, not off and not slot.bare and style.piece ~= false)
		Shown(slot.hover, not off and slot.showHover)
		if hasLip then Shown(hasLip, lip) end
		if hasNew then Shown(hasNew, new) end
	end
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
	-- The halo shows the quality's glow, else the finish's halo in slot:Steel's color or your accent. A "hover" halo is
	-- on the HIGHLIGHT layer.
	local bloom = lit and not itemArt and not slot.dim and QUALITY.bloom[math.min(quality - Enum.ItemQuality.Common, #QUALITY.bloom)] or nil
	local halo = style.halo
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
	-- The dropdown arrow (slot:Drop)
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

local COUNTED = setmetatable({}, { __mode = "k" })   -- a count's font string -> its slot
-- Sizes the count to fit its digits and puts it at the bottom right, a pixel inside the frame.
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

-- Runs when a count's text changes. Only a different number of digits needs work.
local function Recount(fs)
	local slot = COUNTED[fs]
	if not (slot and slot.count == fs) then return end
	local digits = Digits(fs)
	if digits == slot.countDigits then return end
	slot.countDigits = digits
	PlaceCount(slot)
end

-- Whether buffs have no frame in the current look, so their icons should be shown uncropped.
GAME.buff = { aura = true }
function Slot.AuraFrameless()
	return Shy.UI.LookSays("auraSlot") ~= nil and GAME.StyleOf(GAME.buff, Look()).piece == false
end

-- Returns a slot's finish in a look, Blizzard's art if the finish uses it (GAME.atlas, GAME.row or GAME.item), and
-- whether that art stays uncolored because the slot or the player picked it.
-- The order is: the slot's finish (styleKey), the player's pick if it's "native", the look's `bagSlot` for bag slots,
-- the look's `buttonSlot` for buttons and everything in the bags (`kin`: a bag's button), the look's `auraSlot` for
-- buffs, then Slot.StyleFor.
function GAME.StyleOf(slot, look)
	local key = slot.styleKey
	local picked = key == "native" or (not key and Slot.Style() == "native")
	if not key and not picked then
		if slot.aura then key = LookPick(look, "auraSlot", STYLE_BY_KEY, slot.sample) end
		if slot.bag then key = LookPick(look, "bagSlot", STYLE_BY_KEY, slot.sample) end
		if not key and (slot.button or slot.bag or slot.kin) then key = LookPick(look, "buttonSlot", STYLE_BY_KEY, slot.sample) end
	end
	local style = Slot.StyleFor(look, key, slot.sample)
	local art = not slot.flat and (slot.button and style.atlas or style.item) or nil
	if art == GAME.atlas and slot.row then art = GAME.row end
	return style, art, art ~= nil and picked
end

-- Lays the frame of Blizzard's item button (GAME.item).
function GAME.Item(texture, file, to, size, art)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	texture:SetTexture(file)
	texture:SetTexCoord(0, 1, 0, 1)
	if not to then return end
	local at, k = GAME.At(to)
	size = size * k
	texture:ClearAllPoints()
	texture:SetPoint("CENTER", at, "CENTER", 0, -size * art.frameY)
	texture:SetSize(size * art.frameK, size * art.frameK)
end
-- Like GameLay, for a file.
function GAME.Over(texture, file, to, x, y)
	Slot.Unlaid(texture)
	texture:ClearTextureSlice()
	texture:SetTexture(file)
	texture:SetTexCoord(0, 1, 0, 1)
	if not to then return end
	to = GAME.At(to)
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
	texture:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x, y)
end
-- Returns the game's border color for an item's quality, or nil for none.
function GAME.QualityColor(quality)
	local manager = rawget(_G, "ColorManager")
	local color = manager and manager.GetColorDataForBagItemQuality and manager.GetColorDataForBagItemQuality(quality)
	if not color then
		local colors = rawget(_G, "BAG_ITEM_QUALITY_COLORS")
		color = colors and colors[quality]
	end
	return color
end
-- Applies the look's `slotMask` to the frame and icon (slot:Icon) of a slot with Blizzard's item art, or removes it.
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

-- The frame a gradient runs across for a slot: its bar. That's normally the button's parent. Blizzard puts the buttons of
-- its pet and stance bars in a container each, and the bag slots in a frame without a size. Looks with `slotRow` use the
-- bar around those. Nil: the slot itself.
function GAME.RampOver(slot, look)
	local owner = slot.owner
	local bar = owner:GetParent()
	if issecretvalue(bar) then return nil end
	if bar and Shy.UI.LookSays("slotRow", look) then
		if owner.container == bar and owner.bar then return owner.bar end
		if bar == BagSlotCluster then return bar:GetParent() end
	end
	return bar
end

-- Lays and colors all of a slot's pieces for its finish. `look` saves looking up the current one.
local function Dress(slot, look)
	slot.owesDress = nil
	local to, x, y, size = slot.to, slot.x, slot.y, slot.size
	look = look or slot.lookFixed or Look()
	local style, gameArt, untouched = GAME.StyleOf(slot, look)
	slot.look, slot.style = look, style
	slot.gameArt, slot.untouched = gameArt, untouched or nil
	local wasGame = GAME.on[to]
	GAME.on[to] = gameArt and slot or nil
	-- Blizzard's action button art always uses Blizzard's well. Its item art does unless the player picked another.
	if gameArt and (gameArt.kind == "action" or Slot.Ground() == "auto") then
		slot.ground = "native"
	else
		slot.ground = Slot.GroundFor(look, slot.sample)
	end
	local ground = slot.ground and GROUNDS[slot.ground]
	-- Theme.Along: a gradient runs across the whole bar, not each slot.
	local bar = GAME.RampOver(slot, look)
	slot.rampOver = bar   -- for Colors
	Shy.Theme.Along(slot.well, bar)
	if ground and ground.game then
		LayGameWell(slot, to, x, y)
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
		GAME.Blend(slot.frameKey, style.added and "ADD" or "BLEND")
		Shy.Theme.Along(slot.frameKey, bar)
	end
	local new, lip = rawget(slot, "new"), rawget(slot, "lip")
	if new then Lay(new, "new", to, x, y) end
	if gameArt and gameArt.kind == "item" then
		GAME.Over(slot.hover, gameArt.lit, to, x, y)
	elseif gameArt then
		GAME.Top(slot.hover, gameArt.lit, to, x, y, size, gameArt.wide, look)
	else
		Lay(slot.hover, "glow", to, x, y)
	end
	GAME.Blend(slot.hover, gameArt and gameArt.kind == "item" and "ADD" or "BLEND")
	-- Textures that follow the slot switch between Blizzard's art and ours with it.
	if (gameArt or wasGame) and followingOn[to] then
		for texture, f in pairs(followingOn[to]) do LayFollower(texture, f) end
	end
	if slot.haloLaid then LayHalo(slot) end
	slot.markPiece = MarkPiece(style, slot.flat)
	if slot.markPiece and lip then Lay(lip, slot.markPiece, to, x, y) end
	if slot.gem then QUALITY.Lay(slot) end
	if slot.dropTab then Lay(slot.dropTab, "drop", to, x, y) end
	PlaceCount(slot)
	Colors(slot)
end

--   local slot = Shy.Slot.New(owner, opts)
-- Only creates textures, so the owner can be a protected Blizzard button. opts (all optional; slot:Set takes the same):
--   to           region to cover instead of the owner (an icon inside a bigger button)
--   x, y         inset
--   size         its width in units, if the region doesn't have its size yet
--   flat         a thin flat frame, for slots that only show something
--   well, hover  false for none
--   color        frame color override
--   fill         well color
--   style        a fixed finish (a key of Slot.STYLES)
--   look         a fixed look. On a sample (a UI.Panel with opts.options) it uses the sample's look options
--   button      an action button: uses the look's `buttonSlot` finish
--   row          with button: its bar has no art behind it (GAME.row)
--   kin          not an action button, but uses the same finish (a bag's button)
--   bag          a slot in the bags: uses the look's `bagSlot` finish
--   aura         a buff on you: uses the look's `auraSlot` finish
--   glazed      the well's opacity follows the Background setting (never below GLAZE), as in the bags window
--   slim         a thinner frame (SLIM), for buttons close together

-- Picks which version of a well a new slot gets (GROUNDS' `hands`). It's a Park-Miller random generator with a fixed
-- seed, so slots in a grid don't show a pattern.
local HANDS = { seed = 20261108, a = 16807, m = 2147483647, of = 6 }
local function NextHand()
	HANDS.seed = HANDS.seed * HANDS.a % HANDS.m
	return HANDS.seed % HANDS.of + 1
end

-- The pieces every slot has: name, layer, sublevel, and whether Lay can skip resetting its slices and tex coords.
-- The frame is above the icon and below Blizzard's overlays (quality, equipped, new).
local PIECES = { { "well", "BACKGROUND", -8 }, { "frame", "ARTWORK", 7, true }, { "hover", "HIGHLIGHT", 0, true },
	{ "halo", "ARTWORK", 6, true } }
-- Creates a slot without drawing it. slot:Set has to come next.
local function Made(owner)
	local slot = setmetatable({ owner = owner, hand = NextHand() }, SlotMixin)
	for i, p in ipairs(PIECES) do
		local t = owner:CreateTexture(nil, p[2], nil, p[3])
		slot[i] = t   -- the array part is for a kit, which shows and hides all pieces in it (Own, LetGo)
		slot[p[1]] = t
		t.shyShown = true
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

-- Returns the sample a frame is on (the nearest parent with shyOptions), or nil.
local function SampleOf(frame)
	while frame and not frame.shyOptions do frame = frame:GetParent() end
	return frame
end

-- Does nothing if no option changed. The skins call it on every update of Blizzard's buttons.
function SlotMixin:Set(opts)
	opts = opts or NO_OPTS
	local to, x, y = opts.to or self.owner, opts.x or 0, opts.y or 0
	local flat = opts.flat and true or false
	local size = SizeOf(to, x, opts.size)
	local showWell, showHover = opts.well ~= false, opts.hover ~= false
	local look = opts.look or Look()
	local glazed = opts.glazed and true or false
	local bag = opts.bag and true or false
	local slim = opts.slim and true or nil
	local button = opts.button and true or nil
	local row = button and opts.row and true or nil
	local kin = opts.kin and true or nil
	local aura = opts.aura and true or nil
	local same = self.dressed and not self.off and self.look == look and self.to == to and self.x == x and self.y == y
		and self.flat == flat and self.size == size and self.showWell == showWell and self.showHover == showHover
		and self.steel == opts.color and self.fill == opts.fill
		and self.lookFixed == opts.look and self.styleKey == opts.style and self.glazed == glazed and (self.bag or false) == bag
		and self.slim == slim and self.button == button and self.row == row and self.kin == kin
		and self.aura == aura
	if same then return end
	-- Textures that follow the slot become slim or normal with it.
	local thinned = SLIM.on[to] ~= slim
	if self.to and self.to ~= to and SLIM.on[self.to] then SLIM.on[self.to] = nil end
	SLIM.on[to], self.slim = slim, slim
	if thinned and followingOn[to] then
		for texture, f in pairs(followingOn[to]) do pcall(LayFollower, texture, f) end
	end
	self.to, self.x, self.y, self.flat, self.size, self.glazed = to, x, y, flat, size, glazed
	self.bag = bag or nil
	self.button = button
	self.row = row
	self.kin = kin
	self.aura = aura
	self.showWell, self.showHover = showWell, showHover
	self.steel, self.fill = opts.color, opts.fill
	self.lookFixed, self.styleKey = opts.look, opts.style
	self.sample = opts.look and SampleOf(self.owner) or nil   -- only for a fixed look: our frame, so GetParent is safe
	self.off = false
	GAME.slotOf[to] = self
	Dress(self, look)
	self.dressed = true
	if self.iconKept or GAME.seats[to] then GAME.SeatIcon(self) end
end

-- Scales the icon with the slot's art when it has a seat (Slot.Seat), and restores its anchors when it doesn't. Only
-- anchors on the slot's region change.
function GAME.SeatIcon(slot)
	local icon = slot.icon or slot.told
	local seat = not slot.off and GAME.seats[slot.to] or nil
	local kept = slot.iconKept
	if kept and (kept.icon ~= icon or kept.seat ~= seat or kept.k ~= (seat and seat.shyK)) then
		kept.icon:ClearAllPoints()
		for _, p in ipairs(kept.points) do kept.icon:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
		if #kept.points == 1 then kept.icon:SetSize(kept.size[1], kept.size[2]) end
		slot.iconKept, kept = nil, nil
	end
	if kept or not (icon and seat) then return end
	kept = { icon = icon, seat = seat, k = seat.shyK }
	KeepPlace(kept, icon)
	if not kept.points or #kept.points == 0 then return end
	slot.iconKept = kept
	icon:ClearAllPoints()
	for _, p in ipairs(kept.points) do
		local on = p[2] == slot.to
		local k = on and seat.shyK or 1
		icon:SetPoint(p[1], on and seat or p[2], p[3], p[4] * k, p[5] * k)
	end
	if #kept.points == 1 then icon:SetSize(kept.size[1] * seat.shyK, kept.size[2] * seat.shyK) end
end

-- Draws the art of the slot over `to` at k times its size, with its middle moved by dx, dy. A nil k undoes it.
-- Only textures change, so it's safe on a protected button. Returns false if there's no slot. For a button with
-- Blizzard's art, use kit:Seat.
function Slot.Seat(to, k, dx, dy)
	local slot = GAME.slotOf[to]
	if not slot then return false end
	if k and slot.off then
		GAME.seats[to] = nil
		return false
	end
	local seat, on = slot.seat, GAME.seats[to]
	if not k then
		if not on then return true end
		GAME.seats[to] = nil
	else
		local w, h = to:GetSize()
		if issecretvalue(w) or issecretvalue(h) then return false end
		dx, dy = dx or 0, dy or 0
		local x, y = w * (1 - k) / 2, h * (1 - k) / 2
		if on and on.shyK == k and on.shyX == x and on.shyY == y and on.shyDX == dx and on.shyDY == dy then return true end
		if not seat then
			seat = slot.owner:CreateTexture(nil, "BACKGROUND")
			slot.seat = seat
			Skin.Claim(seat)
		end
		local same = on and on.shyK == k
		seat.shyK, seat.shyX, seat.shyY, seat.shyDX, seat.shyDY = k, x, y, dx, dy
		seat:ClearAllPoints()
		seat:SetPoint("TOPLEFT", to, "TOPLEFT", x + dx, dy - y)
		seat:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", dx - x, dy + y)
		GAME.seats[to] = seat
		-- Only moved: the art is anchored to the seat.
		if same then return true end
	end
	-- A slot with owesDress is drawn again soon anyway.
	if slot.dressed and not slot.off and not slot.owesDress then
		Dress(slot, slot.lookFixed)
		if not slot.gameArt and followingOn[to] then
			for texture, f in pairs(followingOn[to]) do LayFollower(texture, f) end
		end
	end
	GAME.SeatIcon(slot)
	return true
end
-- Returns what a slot's art is anchored to (the seat, or `to` itself) and its scale.
function Slot.SeatOf(to) return GAME.At(to) end

-- Returns Blizzard's button art if the slot uses it (GAME.atlas, GAME.row or GAME.item), else nil. The owner shouldn't
-- tint its lights then. It's right even if a hidden slot hasn't been redrawn yet for a new look.
function SlotMixin:GameArt()
	local _, art = GAME.StyleOf(self, self.lookFixed or Look())
	return art
end

-- Returns the art for behind the main bar (GAME.bar) if the look's action buttons use Blizzard's art, or nil. Also nil
-- for the current look (no `look` given) while the main bar is in a slab, which already draws a frame (Slab.lua).
GAME.button = { button = true }
function Slot.GameBar(look)
	local Housings = Shy.Housings
	if not look and Housings and Housings.SlabHolds and Housings.SlabHolds("bar1") then return nil end
	local _, art = GAME.StyleOf(GAME.button, look or Look())
	return art and GAME.bar or nil
end
-- Returns whether Blizzard's main bar is set to hide its art, and whether the bars are drawn like Blizzard's: on the
-- game's layouts, and on Edit Mode layouts you made while the look uses the game's art. Always without ShyDock.
function Slot.GameWay()
	local main = rawget(_G, "MainActionBar")
	local hidden = main and rawget(main, "hideBarArt")
	if issecretvalue(hidden) then hidden = false end
	local console = Shy.Console
	return hidden and true or false, not console.Present() or console.GameLayout() == true
		or (Shy.UI.LookGameArt() and not console.Active())
end
-- Colors Blizzard's bar art with the look's metal. It stays uncolored without ShySkin or if the player picked "native".
-- over: the frame a gradient runs across. nil: the texture's parent.
function Slot.BarMetal(texture, over)
	local color, grey = Slot.GameMetal()
	if not Shy.addons.Skin or Slot.Style() == "native" then color, grey = WHITE, false end
	texture:SetDesaturated(grey)
	if Shy.Theme.Ramps(color) then
		Shy.Theme.Along(texture, over)
		return Shy.Theme.Tint(texture, color)
	end
	texture:SetVertexColor(color[1], color[2], color[3])
end
-- Draws a look's bar art as a nine-slice.
--   nine      a table for the nine textures. They're created on `frame` the first time
--   own       the art, from Slot.GameWear
--   x0, y0    offsets from the top left corner of `to`. x1, y1: from its bottom right corner
--   k         the scale of the corners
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

-- Sets the icon of the bag a bag slot belongs to (file ID, path or nil). It shows while the slot is empty.
function SlotMixin:BagIcon(file)
	if self.bagFile == file then return end
	self.bagFile = file
	if file and not self.bagIcon then
		local t = self.owner:CreateTexture(nil, "BACKGROUND", nil, -6)   -- above the well, below the icon
		t:SetPoint("TOPLEFT", self.to or self.owner, "TOPLEFT", 3, -3)
		t:SetPoint("BOTTOMRIGHT", self.to or self.owner, "BOTTOMRIGHT", -3, 3)
		t:SetDesaturated(true)
		self.bagIcon = t
	end
	if self.bagIcon and file then self.bagIcon:SetTexture(file) end
	Colors(self)
end

-- Tells the slot its icon texture, so it can mask it (the look's `slotMask`) and scale it (Slot.Seat).
function SlotMixin:Icon(texture)
	if self.icon == texture then return end
	self.icon = texture
	if self.dressed and not self.owesDress then GAME.IconMask(self, self.to, self.x, self.y) end
	if self.to and (self.iconKept or GAME.seats[self.to]) then GAME.SeatIcon(self) end
end

function SlotMixin:Mark(r, g, b)
	local mark = self.mark
	if r == nil then
		if mark == nil then return end
		self.mark = nil
	elseif mark and mark[1] == r and mark[2] == g and mark[3] == b then
		return
	elseif mark then
		mark[1], mark[2], mark[3] = r, g, b
	else
		self.mark = { r, g, b }
	end
	Colors(self)
end

-- See QUALITY. A secret value counts as none.
function SlotMixin:Quality(quality)
	if quality ~= nil and (issecretvalue(quality) or type(quality) ~= "number") then quality = nil end
	if self.quality == quality then return end
	self.quality = quality
	Colors(self)
end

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

Slot.DROP_LIT = 0.45   -- how far toward white the dropdown arrow goes while its list is open
function SlotMixin:Drop(shown, lit)
	shown, lit = shown and true or false, lit and true or false
	if (self.drops or false) == shown and (self.dropLit or false) == lit then return end
	self.drops, self.dropLit = shown, lit
	if shown and not self.dropTab then
		-- Above the frame and the new line, below the pins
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

function SlotMixin:Count(fontString)
	self.count, self.countFor, self.countDigits = fontString, nil, Digits(fontString)
	if not COUNTED[fontString] then
		hooksecurefunc(fontString, "SetText", Recount)
		hooksecurefunc(fontString, "SetFormattedText", Recount)
	end
	COUNTED[fontString] = self
	PlaceCount(self)
end

function SlotMixin:SetShown(shown)
	local hidden = not shown
	if (self.hidden or false) == hidden then return end
	self.hidden = hidden
	Colors(self)
end
function SlotMixin:Show() self:SetShown(true) end
function SlotMixin:Hide() self:SetShown(false) end

-- Called by a kit when it lets go of the slot (LetGo). Hides all pieces and clears the state.
function SlotMixin:Undress()
	self.off = true
	self.mark, self.quality, self.empty, self.bare, self.fresh = nil, nil, false, false, false
	self.drops, self.dropLit = false, false
	if self.slim and self.to then SLIM.on[self.to] = nil end
	self.slim = nil
	if self.iconKept then GAME.SeatIcon(self) end
	Colors(self)
end

-- Pins: small pictures on a slot's corner that say something about the item. Every addon uses these. Each is a file
-- SlotPin<name>, never tinted. The three quest pins differ in shape too, not only in color.
--   local pin = Shy.Slot.Pin(host, anchor, corner, size)
--       host     the frame to create the texture on. No frame is created, since a bag slot is a protected button
--       anchor   the region whose corner it's on, `host` by default
--       corner   the kind's corner in Slot.PINS by default
--       size     in units, Slot.PIN by default
--   pin:Set(kind)   a key of Slot.PINS, or nil for none
--   pin.parts       its textures, to set their alpha
Slot.PIN, Slot.PIN_SEAT = 16, 7   -- a pin's size, and the distance of its middle from both sides of the corner
Slot.PINS = {
	quest = { "Quest", "TOPRIGHT" },        -- a quest item
	needed = { "Quest", "TOPRIGHT" },       -- another item that a quest needs
	starter = { "Starter", "TOPRIGHT" },    -- starts a quest
	over = { "Over", "TOPRIGHT" },          -- no quest needs it anymore
	junk = { "Junk", "BOTTOMLEFT" },
	boe = { "Boe", "BOTTOMLEFT" },          -- binds when equipped
	upgrade = { "Upgrade", "TOPLEFT" },     -- better than what you wear
	later = { "Later", "TOPLEFT" },         -- better, but your level is too low
	spec = { "Spec", "TOPLEFT" },           -- better for your other spec
	sell = { "Sell", "BOTTOMLEFT" },        -- the reward that sells for the most
	ahead = { "Ahead", "TOPRIGHT" },        -- a later quest needs it
}
-- x, y: which way is inward from each corner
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

-- Redraws the slots when the theme or a slot setting changes. It uses pcall so one failing slot doesn't stop the rest.
-- Slots on aura buttons can't be touched while auras are secret (Shy.Sealed). They're redrawn after that.
do
	local wore = { Shy.Theme.LOOK_DEFAULT }   -- what the slots were last drawn for: look, LookStamp, finish, well
	-- Does what a slot still needs: owesDress is a full redraw, owesColor only the colors.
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
	-- Returns true if the slot can't be touched now, and redraws it later. `dress`: in full.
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

	Slot.WELL_ART = 100   -- the default of the Icon wells setting, in percent
	function Slot.WellArt()
		local db = Shy.core.db
		local v = db and db.wellArt
		return (type(v) == "number" and v >= 0 and v <= 100 and v or Slot.WELL_ART) / 100
	end

	function Slot.SetWellArt(percent)
		percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
		if percent == math.floor(Slot.WellArt() * 100 + 0.5) then return end
		Shy.core.db.wellArt = percent ~= Slot.WELL_ART and percent or nil
		if Shy.Theme.Later("SHY_SLOT_WELL", percent) then return end   -- SHY_THEME follows and does the rest
		for slot in pairs(slots) do
			if not Sealed(slot) then pcall(Colors, slot) end
		end
		Shy:Fire("SHY_SLOT_WELL", percent)
	end

	function Slot.SetStyle(key)
		if key ~= "auto" and not STYLE_BY_KEY[key] then return end
		if key == Slot.Style() then return end
		Shy.core.db.slotStyle = key ~= "auto" and key or nil
		if Shy.Theme.Later("SHY_SLOT_STYLE", key) then return end
		Redress()
		Shy:Fire("SHY_SLOT_STYLE", key)
	end

	-- `key` is "auto" (the look's), "plain" or a key of Slot.GROUNDS.
	function Slot.SetGround(key)
		if key ~= "auto" and key ~= "plain" and not GROUNDS[key] then return end
		if key == Slot.Ground() then return end
		Shy.core.db.slotGround = key ~= "auto" and key or nil
		if Shy.Theme.Later("SHY_SLOT_STYLE", key) then return end
		Redress()
		Shy:Fire("SHY_SLOT_STYLE", key)
	end

	-- The saved settings are only loaded now.
	Shy:On("SHY_ADDON_LOADED", function(addon)
		if addon ~= Shy.core then return end
		-- db.slot is an old setting for the shape of icons. Clear it once on every profile.
		addon:Once("slotSquare", function(db) db.slot = nil end)
		Redress()
	end)
	-- On SHY_THEME every slot is recolored, or redrawn if the look, its options, finish or well changed. Visible
	-- slots are spread over several frames (Shy.Turns). Hidden ones wait until they show. They wait for their nearest
	-- hidden ancestor, so a hidden window with many slots needs only one hook.
	local slotUnseen = setmetatable({}, { __mode = "k" })   -- hidden frame -> the slots waiting for it
	local slotWait = setmetatable({}, { __mode = "kv" })    -- slot -> the frame it waits for
	local slotCant = setmetatable({}, { __mode = "k" })     -- frames that can't be hooked
	local slotLists = {}                                    -- unused lists for slotUnseen
	local LIST_MT = { __mode = "v" }
	local shutCache = setmetatable({}, { __mode = "k" })    -- HiddenAncestor's answers during one SHY_THEME

	-- Returns the nearest hidden frame from `frame` upward, or nil. Here and in ParkSlot, `hidden` means auras are
	-- secret now, so every read of a frame can fail and needs a pcall.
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

	-- Makes a hidden slot wait. Returns false if the slot is visible or can't wait, so it's redrawn now.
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

-- Our art on Blizzard's frames. A "set" is the table with all textures of one plate, slot or label. It's created
-- once per frame and key, and used again after a Restore.
local made = setmetatable({}, { __mode = "k" })    -- frame -> { key -> set }

local owned = setmetatable({}, { __mode = "k" })   -- our regions (Skin.IsOwn)

function Skin.IsOwn(region)
	return owned[region] == true
end

-- Marks a region as ours if we created it on a Blizzard frame without a kit. kit:HideRegions and kit:Regions skip it.
function Skin.Claim(region)
	owned[region] = true
end

-- Texture -> the art it had before any kit changed it (Kit:Art).
Skin.FirstArt = setmetatable({}, { __mode = "k" })

-- "Housing" here is the art of plates, without their icons and labels. Immersion fades only this.
local HOUSE = { "fill", "edge", "strip", "gloss", "line" }
local housed = setmetatable({}, { __mode = "k" })   -- frame -> what Skin.House was given

-- Goes up when a frame gets housing: a new set, Skin.House, or a panel (Skin.NewHome). Immersion searches the frames
-- again only when it changed.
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

-- Immersion calls this ten times a second with the same `out`.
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
			-- A plate that lacks one of these lacks the ones after it too.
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

-- Plates with the theme's look. Most owners repaint them on SHY_THEME. After all listeners ran, the ones nobody
-- repainted are redrawn here, or when they next show. A plate whose fill is hidden was put away by its owner, so it's
-- left alone: redrawing would show it.
--   looked          the sets
--   themed          how many SHY_THEMEs there were
--   set.paintedAt   the value of `themed` when the set was last painted
local looked = setmetatable({}, { __mode = "k" })
local themed = 0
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
end)
Shy:After("SHY_THEME", function()
	local first = Shy.Turns.RANK.first
	for set in pairs(looked) do
		if set.paintedAt ~= themed and set.fill:IsShown() then
			Shy.Turns.Seen(set.fill, Unpainted, set, first)
		end
	end
end)

-- Returns a frame's set for `key` and shows its regions. build(owner) creates it the first time, with the regions in
-- its array part.
--   born        true: a new set doesn't need its regions shown
--   set.shows   the set shows and hides its regions itself
--   set.kept    a plate whose look already shows the right ones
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
	if set.kept and not set.fill:IsShown() then set.kept = nil end
	if not set.kept and not set.shows and not (fresh and born) then
		for _, region in ipairs(set) do
			region.shyShown = nil
			region:Show()
		end
		-- That also shows the parts of looks worn before. The plate has to be dressed again to hide them, even if
		-- showing its fill just dressed it (Shy.Turns.Seen), and Kin.Unkindle skips the ones it hid earlier.
		set.kept = nil
		local h = set.look
		if h and h.pools then
			if h.slept then wipe(h.slept) end
			for _, pool in pairs(h.pools) do pool.slept = nil end
		end
	end
	return set
end

-- Turns one of Blizzard's textures into a slot piece (Slot.Follow) and saves its art, place and blend mode. It's like
-- Kit:Art but creates no tables, since it runs for every button on each paint.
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
	if e.tiled ~= nil then texture:SetHorizTile(false) end   -- tiled by an earlier call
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

-- Uses BLEND instead of Blizzard's ADD, so the color still shows over a bright icon.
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

-- opts.icon is the button's icon texture, for Slot.Seat. Calling this again keeps the slot's state (mark, empty, bare).
-- Restore clears it.
function Kit:Tile(owner, opts)
	local sets = made[owner]
	local slot = sets and sets.tile
	-- The kit has it already. Own would show pieces that the slot hid.
	if slot and (self.own[slot] or (self.held and self.held[slot])) then
		self.own[slot] = true
		slot.told = opts and opts.icon
		slot:Set(opts)
		return slot
	end
	local fresh = not slot
	slot = Own(self, owner, "tile", function() return Made(owner) end, true)
	-- Own showed every piece, so draw it in full.
	if not fresh then slot.dressed = false end
	slot.told = opts and opts.icon
	slot:Set(opts)
	return slot
end

-- Like Slot.Seat, for a button with Blizzard's art: draws `regions` of `owner` at k times their size around its middle,
-- moved by dx, dy.
function Kit:Seat(owner, regions, k, dx, dy)
	local w, h = owner:GetSize()
	if issecretvalue(w) or issecretvalue(h) then return end
	local seat = Own(self, owner, "seat", function() return { owner:CreateTexture(nil, "BACKGROUND") } end)[1]
	local x, y = w * (1 - k) / 2, h * (1 - k) / 2
	seat:ClearAllPoints()
	seat:SetPoint("TOPLEFT", owner, "TOPLEFT", x + dx, dy - y)
	seat:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", dx - x, dy + y)
	for _, region in ipairs(regions) do
		local e = Entry(self, region, "points")
		KeepPlace(e, region)
		local points, size = e.points, e.size
		if points then
			region:ClearAllPoints()
			for _, p in ipairs(points) do
				local on = p[2] == owner or p[2] == nil
				local by = on and k or 1
				region:SetPoint(p[1], on and seat or p[2], p[3], p[4] * by, p[5] * by)
			end
			if #points == 0 then region:SetAllPoints(seat) end   -- no anchors: it filled the button
			if #points == 1 then region:SetSize(size[1] * k, size[2] * k) end
		end
	end
end

-- Returns a binding key as short text for a button ("SHIFT-BUTTON4" gives "sM4", with the modifier dimmed), or nil.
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

-- Returns the frame for text on a button: an action button's TextOverlayContainer, which is above all its art, else the
-- button.
local function WordsOn(owner)
	local over = owner.TextOverlayContainer
	return type(over) == "table" and over or owner
end

-- The size of the text on a button: its key, a macro's name, the numbers.
--   share             the font size as a share of the button's width
--   px                the least size in screen pixels
--   least, most       the limits in units
--   fit, smallest     a name that's too long shrinks to `fit` pixels, but not below `smallest` units. Then it's cut
--   inset             the least distance from the button's edge
--   gap               the space between a name and the count
--   foot, footAlpha   the shade behind a name and count: its height as a share of the button, its alpha at the bottom
Skin.WORDS = {
	key = { share = 0.3, px = 12, least = UI.TYPE.small, most = UI.TYPE.title, inset = 3 },
	name = { share = 0.26, px = 11, least = UI.TYPE.note, most = UI.TYPE.body, fit = 10, smallest = UI.TYPE.small,
		inset = 2, gap = 3,
		foot = 0.44, footAlpha = 0.65 },
	numbers = { share = 0.42, px = 13, least = UI.TYPE.small, most = UI.TYPE.page },
}

-- Returns the font size in units for `word` (an entry of Skin.WORDS) on `owner`. least = true: the smallest size it can
-- shrink to.
function Skin.WordSize(word, owner, least)
	local width = owner:GetWidth()
	if issecretvalue(width) then width = nil end
	return Skin.WordUnits(word, width, Shy.Per(owner), least)
end
-- The same from the width and the pixels per unit. Either can be nil.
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

-- Text on buttons is only measured again after `stamp` went up.
local Words = { stamp = 0 }

-- Call this when you resize a button. The text gets its new size on the next paint.
function Skin.Reword()
	Words.stamp = Words.stamp + 1
end
Words.events = CreateFrame("Frame")
Words.events:RegisterEvent("UI_SCALE_CHANGED")
Words.events:RegisterEvent("DISPLAY_SIZE_CHANGED")
Words.events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
Words.events:SetScript("OnEvent", Skin.Reword)
Shy:On("SHY_HUD_SCALED", Skin.Reword)

-- Returns a label's font size, the smallest one it can shrink to, and the button's width (nil if secret).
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

-- Kit:KeyLabel shows a key's text (Skin.KeyCaption) at a button's top right and returns the font string. nil hides it.
function Words.KeySet(owner)
	local s = { shows = true }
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
		-- Slot.Face: not on the slot's frame.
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

-- Sets the label's text at `size` and returns whether it fits in `room`. A secret width counts as fitting.
local function Fits(label, text, size, room)
	label:SetFontObject(UI.NumberFont(size, "OUTLINE"))
	label:SetText(text)
	local width = label:GetUnboundedStringWidth()
	return issecretvalue(width) or width <= room
end
-- Returns whether an action can show a count: items, consumables and anything that stacks. This is never secret, unlike
-- the count, so a spell's name can use the full width even when its count is secret.
function Skin.Counted(action)
	if not action then return false end
	return C_ActionBar.IsItemAction(action) or C_ActionBar.IsConsumableAction(action)
		or C_ActionBar.IsStackableAction(action)
end

-- Returns the width of a button's count, or nil if none shows. A secret count gets the width of the longest stack
-- (Slot.WIDEST.stack). `said` is the count's text if the caller has it, `wide` the button's width.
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
-- shyShown can't get out of date: Own clears it when it shows a region.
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

-- Returns the gradient behind a button's name and count, so they stay readable on any icon.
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
	local s = { shows = true }
	local label = Add(s, "label", WordsOn(owner):CreateFontString(nil, "OVERLAY"))
	label:SetFontObject(UI.NumberFont(UI.TYPE.body, "OUTLINE"))
	return s
end
-- Shows a macro's name at the bottom of a button, on one line. Call it again when the count changes.
--   text    nil or "" hides it. A secret text can't be measured, so it's cut at the edge
--   count   the button's count, which has to fit beside the name. Without a count the name is centered
--   said    the count's text if you have it ("" for none), so it isn't read again
-- If the name is too long: first several words are shortened (UI.ShortName: "S. Kick"), then the font shrinks to the
-- word's `fit`, then letters are cut from the end. Returns the font string.
function Kit:NameLabel(owner, text, count, said)
	local set = Own(self, owner, "namelabel", Words.NameSet, true)
	local label = set.label
	local words = issecretvalue(text) or (type(text) == "string" and text ~= "")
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
		-- Slot.Face: not on the slot's frame.
		shade.shyWide = wide
		local inset = Slot.Face(wide)
		shade:ClearAllPoints()
		shade:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", inset, inset)
		shade:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)
		shade:SetHeight(wide * Skin.WORDS.name.foot)   -- buttons are square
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
		label.shyFit = true
		label:SetFontObject(UI.NumberFont(size, "OUTLINE"))
		label:SetText(text)
		return label
	end
	if label.shyFit == text and label.shyFitSize == size and label.shyFitLeast == least then return label end
	label.shyFit, label.shyFitSize, label.shyFitLeast = text, size, least
	if Fits(label, text, size, room) then return label end
	local words = text:match("%S%s+%S") and text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	local short = words and UI.ShortName(words, UI.Letters(words) - 1) or text
	for s = size, least, -1 do
		if Fits(label, short, s, room) then return label end
	end
	local letters = UI.Letters(short)
	local cut = UI.Cut(short, 1, letters)
	while letters > 1 and not Fits(label, cut, least, room) do
		letters = letters - 1
		cut = UI.Cut(short, 1, letters)
	end
	if letters == 1 then Fits(label, cut, least, room) end
	local clean = cut:gsub("[%s%-%.:]+$", "")   -- spaces and punctuation left at the end
	if clean ~= "" and clean ~= cut then label:SetText(clean) end
	return label
end

---------------------------------------------------------------------------
-- The states of an action button, for ShyBars' buttons and the cooldown manager's icons. They only add textures.
--
--   Skin.BUTTON                  numbers and colors of the states
--   Skin.Armed(frame, size)      a gold light for an ability that's queued, casting or repeating
--                                art:Lit(on), art:Size(size)
--   Skin.Afford(frame, size)     shows how close you are to having the power for an ability
--                                a:Dress(style, color, power): style "fill" darkens the part of the icon you're short,
--                                "bar" draws a slim bar at the bottom. color "theme" (the accent) or "power"
--                                a:Show(on), a:Most(cost), a:Value(power, smooth), a:Size(size)
--   Skin.Cost(spell)             returns the amount and power type of one cast, your main power first. nil if it's
--                                free or secret
---------------------------------------------------------------------------

--   size                the button size the art is drawn for. Other sizes scale it
--   rim, slim           how much of the icon the frame covers, normal and slim
--   crop                cuts the dark border off the icon
--   gloss               alpha
--   keyEmpty            alpha of the key on an empty button
--   lost                the loss of control swipe (ActionButtonTemplate.xml)
--   unusable, lacking   Blizzard's icon tints if you can't use it or lack the power (ActionButton.lua, UpdateUsable)
--   far                 icon tint out of range
--   equipped            the border of an equipped item
--   blink               seconds on, then off, while attacking (ATTACK_BUTTON_FLASH_TIME)
--   proc, procStart     sizes of the proc light and its first burst (ActionButtonSpellAlerts)
Skin.BUTTON = {
	size = 45, rim = 3, slim = 2, crop = 0.08, gloss = 0.8, keyEmpty = 0.6,
	lost = { 0.17, 0, 0, 0.64 },
	unusable = { 0.4, 0.4, 0.4 },
	lacking = { 0.5, 0.5, 1.0 },
	far = { 1.00, 0.33, 0.30 },
	equipped = { 0, 1, 0, 0.5 },
	blink = 0.4,
	proc = 1.4, procStart = 150,
	-- glow, wash, sheen, flash: alphas. heavy: the scale of the gold frame. sweep, rest, flashTime: seconds the sheen
	-- moves, pauses between two runs, and the flash fades.
	armed = { glow = 0.75, wash = 0.12, sheen = 0.5, heavy = 1.4, bracketInk = { 1.00, 0.98, 0.90 },
		sweep = 0.7, rest = 0.4, flash = 0.75, flashTime = 0.28 },
	-- shade: the color over the part you're short. line: the width of the line at the fill's end. foot: the bar's
	-- height. track: the alpha behind the bar. floor: the gauge's minimum. It's below 0 because a status bar hides its
	-- fill at the minimum, and the shade is anchored to the fill.
	afford = { shade = { 0.024, 0.024, 0.031, 0.74 }, line = 2, foot = 5, track = 0.82, floor = -0.001 },
}

do   -- a separate scope, since the file is near Lua's limit of 200 locals
local BTN = { masks = setmetatable({}, { __mode = "k" }) }

-- Returns the mask that keeps the states inside the button's frame. Each button has one. k: the button's scale.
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

-- piece: "glow" or "frame" (Slot.Follow)
function BTN.Piece(frame, layer, sublevel, piece)
	local t = frame:CreateTexture(nil, layer, nil, sublevel)
	Slot.Follow(t, piece, frame)
	return t
end

local Armed = {}
Armed.__index = Armed

local CORNERS = { { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }

-- It uses gold because a grey accent would be hard to see on the frame.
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
	-- These are on the button instead of the gauge, so they're below its frame, cooldown and key.
	a.lack = frame:CreateTexture(nil, "ARTWORK", nil, 2)
	a.lack:SetColorTexture(F.shade[1], F.shade[2], F.shade[3], F.shade[4])
	a.lack:SetPoint("TOPLEFT", a.fill, "TOPRIGHT")
	a.lack:SetPoint("BOTTOMRIGHT", gauge, "BOTTOMRIGHT")
	-- The line at the fill's end, with a wider dark one behind it for bright icons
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

-- In the "fill" style the gauge is invisible. It's only there to anchor the shade and the line. All buttons share these
-- two colors, since SetGradient copies them.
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

-- power can be secret, so don't compare it.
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

-- Draws the inner shadows of a sunken plate as the look has them (UI.LookSunk). Each side has a deep and a tight one.
-- They're dark at the plate's edge and fade inward.
--   SINK_TURN   for each side in EDGES: the gradient's direction, and whether the dark end is first. VERTICAL goes from
--               bottom to top, HORIZONTAL from left to right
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

-- Adds a header line (UI.HeadLine) along the bottom of `under`, the header's strip. The set's .line is the line. The
-- caller can anchor it elsewhere. To set its thickness, call UI.LineFit(line, false) first.
function Kit:Line(owner, under)
	local set = Own(self, owner, "line", function()
		local s = {}
		Add(s, "line", UI.HeadLine(owner, under))
		return s
	end)
	UI.LookLine(owner, set.line, Shy.Theme.Look(), under)
	return set
end

-- Adds a highlight on a plate's line (UI.LineMark), for the open tab. Returns the set: .mark is the highlight, shown
-- until the caller hides it.
function Kit:Mark(owner, line, color)
	return Own(self, owner, line, function()
		local s = {}
		Add(s, "mark", UI.LineMark(line:GetParent(), line, color))
		return s
	end)
end

-- Adds a dark hatched track behind a status bar's fill. It has to be in the fill's draw layer, one sublevel lower. That
-- layer isn't always ARTWORK: a unit frame's health bar uses BACKGROUND.
-- `color` is a color or "ground", which makes it as opaque as the Background setting. nil: the well color.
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

-- The tracks with the color "ground", as in the damage meter's rows. A look can set the share (`track`).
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
		t:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)   -- a number in opts.brackets is ignored
		Corner(t, def[1], to, inset)
		s.brackets[i] = t
	end
end

-- A cap bar along the top of `to`, one unit outside the insets. Its ends keep their size and the middle stretches.
-- foot = true: flipped, along the bottom.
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

-- Kit:Plate's functions.
--   set.plating        the options, look and fill of the plate's last paint, for a repaint
--   Plating.building   the arguments for Plating.Build
local Plating = { building = {} }

-- Returns the alpha for a part of the plate. a: the part's base alpha. isGround: it's the fill, which follows the Background.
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

-- Creates a plate's regions. HUD panels and windows get the theme's look (b.looks). Their fill, strip and gloss are
-- some sublevels higher, with room for the look's shade and halo below them (UI/Looks.lua).
-- opts.looks:
--   false                       no look, for a part inside a bigger plate
--   { to, inset, fill, head }   the look is drawn on `to` with `inset`, for a plate that's only part of the window.
--                               fill: the fill's inset. head: the header's height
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
	s.bounds = { owner = owner, to = to, inset = inset }   -- for Kit:Outline
	if opts.panel then
		-- With a cap, it only has brackets if it has a title too.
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
		-- The border's width, which has to match UI.Panel.
		local rim = opts.panel and 2 or 1
		strip:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + rim, -inset[2] - rim)
		strip:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - rim, -inset[2] - rim)
		-- opts.title is the strip's height. With a cap it includes the border.
		strip:SetHeight((opts.panel and opts.cap) and opts.title - rim or opts.title)
		-- Where the header is, measured from the top of `to`. headY is the middle for its content (UI.OnHead).
		s.headTo = to
		local stripH = strip:GetHeight()
		s.headStripTop = inset[2] + rim
		s.headStripH = stripH
		s.headLine = s.headStripTop + stripH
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
	if looks then
		local fit = type(opts.looks) == "table" and opts.looks or nil
		s.look = UI.LookBuild(owner, fit and fit.to or to, fit and fit.inset or inset, function(name, region)
			Add(s, "look" .. name, region)
			owned[region] = true   -- some are created later than the set (rivets, when the plate grows)
		end)
		-- What the look needs to know:
		--   forged     the regions of the default look (edge, brackets, caps)
		--   solid      a window: its background is solid
		--   cap        a HUD panel. Some looks give it another ground
		--   mini       uses the look's smaller border
		--   read       has text to read over the world, so its background is never too clear
		--   is         the kind of piece, as in UI.Panel
		--   notice     has the tooltip's background
		--   zoneHead   the header's height with its line
		local forged = { s.edge }
		for _, t in ipairs(s.brackets) do forged[#forged + 1] = t end
		for _, t in ipairs(s.caps) do forged[#forged + 1] = t end
		s.look.forged = forged
		s.look.brackets = s.brackets
		s.look.solid = not (opts.hud or opts.cap)
		s.look.cap = (opts.cap and opts.hud) and true or nil
		s.look.mini = opts.mini == true
		s.look.read = opts.read == true
		s.look.is = opts.is
		s.look.notice = opts.fill ~= nil and opts.fill == UI.colors.tip
		if fit then s.look.fitTo, s.look.fitInset = to, fit.fill or inset end
		local rim = opts.panel and 2 or 1
		s.look.zoneHead = (fit and fit.head) or (opts.title and not fit and ((opts.panel and opts.cap) and opts.title or rim + opts.title) + UI.LINE) or 0
		-- UI.LookLay and UI.HeadParts keep the edge and the strip on the same whole pixels.
		if s.edge and not fit then
			UI.LookWear(s.edge, UI.EDGE, nil, nil, UI.EDGE_SLICE)
			UI.LookLay(s.look, s.edge, 0)
		end
		if s.strip then
			-- The original size, for looks that make this kind of header taller (UI.HeadFit)
			if opts.is then
				s.look.headStripTop, s.look.headStripH0 = s.headStripTop, s.headStripH
				s.look.headLip = opts.lip or ((opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip)
			end
			UI.HeadParts(s.look, { strip = s.strip, to = to, inset = inset, rim = rim, height = s.headStripH, under = true })
			-- A second background under the strip, so the header stays solid at a low Background setting
			local back = Add(s, "headBack", owner:CreateTexture(nil, "BACKGROUND", nil, -6))
			back:SetAllPoints(s.strip)
		end
		-- For the look, which repaints the fill when its shade shows or hides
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
	local hud = opts.hud and true or false
	set.paintedAt = themed
	if set.look then set.look.owed = nil end
	-- inner: a part inside a bigger HUD panel, such as the damage meter's header. Its opacity follows the look too.
	local inner = hud and opts.panel and opts.looks == false
	local look = (set.look or inner) and Shy.Theme.Look() or Shy.Theme.LOOK_DEFAULT
	local fill = opts.fill or ((hud or opts.window) and C.hud) or (opts.panel and C.panel) or UI.colors.bg
	local ground = fill == C.hud
	local p = set.plating
	p.kit, p.owner, p.opts, p.look, p.fill, p.ground, p.inner = self, owner, opts, look, fill, ground, inner
	Plating.Repaint(set)
	if set.look and set.look.refill then set.look.refill() end
	for _, t in ipairs(set.edges) do Paint(t, opts.border or C.edge) end
	if set.edge then
		local c = opts.border or (hud and C.hudMetal) or C.metal
		set.edge:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
		local r, g, b = Shy.Theme.Accent()
		for _, t in ipairs(set.brackets) do t:SetVertexColor(r, g, b, c[4] or 1) end
		for _, t in ipairs(set.caps) do t:SetVertexColor(C.metal[1], C.metal[2], C.metal[3], c[4] or 1) end
		if set.look then
			-- If only colors changed since the last paint, UI.LookRestore is enough. Otherwise draw the whole look.
			local h, font = set.look, Shy.Theme.FontShown()
			local painted = Shy.Theme.Painted()
			if set.kept and h.look == look and h.stamp == Shy.Theme.LookStamp() and h.plateMetal == c and h.plateFont == font then
				if h.platePainted ~= painted then UI.LookRestore(h) end
			else
				local with = set.dressWith or {}
				set.dressWith = with
				with.fill, with.fitTo, with.fitInset, with.forged, with.metal = set.fill, h.fitTo, h.fitInset, h.forged, c
				with.gloss, with.line, with.strip = set.gloss, set.line, set.strip
				UI.LookDress(h, look, with)
				h.plateMetal, h.plateFont = c, font
			end
			h.platePainted = painted
			-- A look that draws the background itself hides the fill, so hide the header's too.
			if set.headBack then set.headBack:SetAlpha(set.fill:GetAlpha()) end
			set.kept = true
			looked[set] = true
		elseif opts.panel and opts.looks == false then
			-- A part inside a bigger plate only keeps its edge, brackets and caps in the default look. Its strip and
			-- line follow the look.
			local wear = Shy.Theme.Look()
			if not UI.LookSays("forged", wear) then
				set.edge:Hide()
				for _, t in ipairs(set.brackets) do t:Hide() end
				for _, t in ipairs(set.caps) do t:Hide() end
			end
			if set.line then UI.LookLine(owner, set.line, wear, set.strip) end
			set.wore = wear
			looked[set] = true
		end
	end
	for _, t in ipairs(set.hot) do Paint(t, C.hover) end
	if set.sunk then SinkPlate(set, owner) end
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
	-- A plate without a look still has the look's line.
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

-- Applies the opacity the player set for this piece's header, background and border (UI.ChromeOf) to a plate.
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

-- Returns whether a kit drew a plate with a look or a sunken one. includePlain: any plate.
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

-- Kit:Key gives a Blizzard button the look of our buttons (UI.Button). Here "key" means such a button, and its "make"
-- is the look's button style (UI.KEY_MAKES). What shows under the mouse is in the HIGHLIGHT layer, which the game shows
-- by itself while the button is enabled. The set's regions are fill (the face), gloss, edge, hot (the edge under the
-- mouse), wash, lift, glow, light (along the top) and inset (pressed). opts:
--   inset             { left, top, right, bottom }
--   size              a square of this size in the middle of the inset's rect, so all buttons in a row match
--   key               to have more than one per button
--   primary = true    the main button of a window
--   on = true         lit all the time, for a tool that's in use
--   own = true        may use a look's complete button art, such as Heritage's red button
--   icon, iconSize    a glyph in the middle, 12 by default. The set then has :Turn(radians) and :Stand(point, ...)
--                     to rotate and move it
--   label, labelSize  or text in the middle
local KEY_LIGHT, KEY_ON, KEY_WASH = 0.9, 0.3, 0.08   -- alphas: the top light of a primary and an "on" button, the wash
local KEY_SUB = { UNDER = -8, FACE = -7, TEXTURE = -6, SHEEN = -5, GLOSS = -4 }   -- sublevels in BACKGROUND
-- Theme.Letter's options, by whether the look puts a shadow under text on buttons
KEY_SUB.LETTER = { [true] = { least = "shadow" }, [false] = { least = false } }
-- Layer and sublevel of each piece of a look's button art (UI.KEY_ART)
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
	local face = UI.KeyFaceOf(s, make, fill, s.primary, s.held)
	Shy.Theme.Tint(s.fill, face)
	if s.artFace and s.shyArt then Shy.Theme.Tint(s.artFace, face) end
	s.fill:SetAlpha(s.shyArt and 0 or 1)
	-- The strength goes in the vertex color, since the region's alpha is used to fade it.
	local gloss = type(make.gloss) == "number" and make.gloss or 0.18
	s.gloss:SetVertexColor(1, 1, 1, s.held and gloss / 3 or gloss)
	s.gloss:SetShown(make.gloss and true or false)
	s.inset:SetShown(s.held == true)
	if s.halo and make.halo then
		local hover = UI.KeyHover(make)
		local a = (s.held and 0.3) or (s.over and (hover.halo or 0.6)) or ((s.on or s.primary) and 0.35) or make.haloRest or 0
		if s.primary and make.prime == "halo" then a = 1 end
		s.halo:SetAlpha(a)
	end
	if s.artForm then
		local live = not s.owner.IsEnabled or s.owner:IsEnabled()
		UI.KeyArtMark(s, true, (s.over and not s.held and live) and 1 or 0, s.held and 1 or 0, s.on == true, s.primary == true, not live)
	end
end

local keys = setmetatable({}, { __mode = "k" })   -- set -> the kit holding it

-- Colors the corner brackets: bright under the mouse and on a primary or "on" button, otherwise a dim metal.
local function KeyBrackets(set)
	local make = set.shyKeyMake
	local owner = set.owner
	local hot = (set.over and (not owner.IsEnabled or owner:IsEnabled())) or set.primary or set.on
	for _, t in ipairs(set.brackets or {}) do
		t:SetShown(make ~= nil and make.trim == "bracket" and (hot or make.bracketRest ~= nil))
		if hot then Shy.Theme.Tint(t, UI.colors.hot, 1) else Shy.Theme.Tint(t, Shy.Theme.skin.metal, make and make.bracketRest or 0) end
	end
end

-- Buttons lit under the mouse. While there are any, this checks every frame if the mouse left. OnLeave isn't enough:
-- Blizzard's menus set a button's scripts again when they fill, which removes our hooks.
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

-- Extra regions that only some makes need. They're created the first time and belong to the set, so Restore hides them.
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
	-- The halo is behind the face, so you only see it around the edge.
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

-- Colors a button's glyph and text so they have enough contrast with its face, normally and under the mouse.
local function KeyInks(set)
	local Theme, M = Shy.Theme, UI.KEY_MEASURES
	local make = set.shyKeyMake or UI.KeyMake(Theme.Look())
	local face = UI.KeyFaceOf(set, make, set.primary and UI.colors.fill or UI.colors.bgHot, set.primary, false)
	local rest = UI.KeySeenOf(set, set.owner, face, 0)
	local hot = UI.KeySeenOf(set, set.owner, face, KEY_WASH + (UI.KeyHover(make).lift or 0))
	-- Whether the ink is light or dark is decided for the normal state, so it doesn't flip under the mouse.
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
		local least = KEY_SUB.LETTER[UI.KeyLift(make) > 0]
		Theme.Letter(set.label, least)
		Theme.Letter(set.labelHot, least)
	end
end

-- A make can add regions with its `build` function (Grove's light in the vine, Heritage's red button). `build` gets a
-- frame of ours over the button (the host) and keeps its state there, so nothing is written to Blizzard's button. The
-- regions are then reparented to the button, to be below its text. Each make is built once.
local function KeyHost(set)
	if set.host then return set.host end
	local owner = set.owner
	local host = CreateFrame("Frame", nil, owner)
	host:SetAllPoints(set.fill)
	-- A make asks this to choose the disabled art.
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
			-- `build` is written for our buttons, whose face is at sublevel 0. Keep what's below it below this face.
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

-- Lets the make draw the button's state (make.mark).
local function KeyMarks(set)
	local make = set.shyKeyMake
	if make and make.mark and set.host then make.mark(set.host, set.over or set.on, set.held, set.primary) end
end

-- Draws a make that's complete button art (make.own), as Heritage's red button, and hides our regions. It's only used
-- with opts.own. Without it the button gets the default look's make.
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
	if make.own and not set.allowOwn then make = UI.KeyMake(Theme.LOOK_DEFAULT) end
	set.shyKeyMake, set.keyLook, set.keyStamp = make, Theme.Look(), Theme.LookStamp()
	if make.own and set.allowOwn then
		KeyOwnArt(set, make)
		return
	end
	-- KeyOwnArt may have hidden these.
	KeyBuilt(set, make)
	set.fill:Show()
	set.edge:Show()
	set.wash:Show()
	local M = UI.KEY_MEASURES
	local m = make.edge[2]
	local w, h = set.fill:GetSize()
	if w and h and not issecretvalue(w) and not issecretvalue(h) and w > 0 and h > 0 then m = math.min(m, math.floor(math.min(w, h) / 2)) end
	-- The look's button art, or nil for the plain textures
	local art = UI.KeyArt(make)
	UI.KeyArtSlice(set, "edge", art, "Edge", make.edge[1], m)
	UI.KeyArtSlice(set, "hot", art, "Edge", make.edge[1], m)
	UI.KeyArtSlice(set, "inset", art, "Held", UI.KEY_INSET, UI.KEY_SLICE)
	UI.KeyArtSlice(set, "lift", art, "Face", UI.KEY_FACE, UI.KEY_SLICE)
	UI.KeyArtSlice(set, "wash", art, "Face", UI.KEY_FACE, UI.KEY_SLICE)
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
	-- make.rest: some makes always have a light along the top (Glass).
	if not lit then
		set.light:SetShown((make.rest or 0) > 0)
		Theme.Tint(set.light, Theme.light, make.rest or 0)
	else
		set.light:Show()
	end
	if art then set.light:Hide() end   -- the art has its light painted in
	set.shyPlate = true
	UI.KeyLay(set)
	KeyFace(set)
	KeyInks(set)
	KeyMarks(set)
end
-- Redraws the buttons no kit repainted after SHY_THEME: visible ones spread over several frames, hidden ones when they
-- show.
local function Unmade(set)
	local kit = keys[set]
	if kit and kit.own[set] and (set.keyLook ~= Shy.Theme.Look() or set.keyStamp ~= Shy.Theme.LookStamp()) then KeyMake(set) end
end
Shy:After("SHY_THEME", function()
	local look, stamp, rank = Shy.Theme.Look(), Shy.Theme.LookStamp(), Shy.Turns.RANK.piece
	for set, kit in pairs(keys) do
		if (set.keyLook ~= look or set.keyStamp ~= stamp) and kit.own[set] then
			-- Aura buttons can't be touched while auras are secret.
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
		-- The gloss covers the upper half.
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
		Piece("inset", UI.KEY_INSET, "ARTWORK", 1)
		s.inset:Hide()
		s.owner, s.kit, s.shyPlateOf = owner, kit, fill
		-- Some frames are shown with a secret value. The game refuses to show them if they have a script of ours.
		s.scriptless = Shy.IsScriptless and Shy.IsScriptless(owner) or nil
		if not s.scriptless then
			-- The fill's size can still be the old one inside OnSizeChanged, so do it again a frame later.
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
			-- The glyph's shadow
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
		-- The mouse has left.
		function s.Rest()
			s.over = false
			hovered[s] = nil
			if kit.own[s] then
				OwnLook()
				KeyBrackets(s)
			end
		end
		-- Hooks OnEnter and OnLeave. Kit:Key does this again if Blizzard set the scripts again and removed the hooks
		-- (s.armed).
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
		-- A button that hides while hovered or pressed gets no OnLeave or OnMouseUp, for example if the click closes
		-- its window.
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
		-- Redraws the button when it's enabled or disabled. Don't hook OnEnable and OnDisable for this: if a button
		-- has no such script, HookScript makes our function the script. Blizzard's gamepad code reads those scripts
		-- from pop-up buttons, so it would be tainted and its action bars blocked.
		local function Usable()
			if kit.own[s] and (s.shyArt or (s.allowOwn and s.shyKeyMake and s.shyKeyMake.own)) then OwnLook() end
		end
		for _, method in ipairs({ "Enable", "Disable", "SetEnabled" }) do
			if type(owner[method]) == "function" then hooksecurefunc(owner, method, Usable) end
		end
		return s
	end)
	if not set.scriptless and owner:GetScript("OnEnter") ~= set.armed then
		set.over, hovered[set] = false, nil
		set.Arm()
	end
	set.primary, set.held, set.allowOwn = opts.primary == true, false, opts.own == true
	local Theme = Shy.Theme
	local on = opts.on == true
	set.on = on
	Theme.Tint(set.light, Theme.light, set.primary and KEY_LIGHT or KEY_ON)
	set.light:SetShown(set.primary or on)
	keys[set] = kit
	KeyMake(set)
	Theme.Tint(set.hot, UI.colors.hot)
	if set.icon and opts.icon then
		local size = opts.iconSize or 12
		for _, t in ipairs({ set.icon, set.iconHot, set.iconShade }) do
			UI.Mipped(t, opts.icon)
			Shy.UI.GlyphFit(t, size)   -- whole pixels
		end
	end
	if set.label and opts.label then
		set.label:SetText(opts.label)
		set.labelHot:SetText(opts.label)
	end
	KeyInks(set)
	return set
end

-- Returns an invisible texture that matches the border the player sees. Grips are anchored to it. Snapping, resizing
-- and docking measure it. The fill can't be used for that, since in most looks it's smaller than the border.
-- `set` is what Kit:Plate returned. Returns nil if the kit doesn't show the plate now. Ask again after a theme change.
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

-- Draws a panel plate with a header on a Blizzard frame. Returns the plate's set, with .headLeft: where the header's
-- content starts. opts are Kit:Plate's to, inset (or x, y), key, cap, hud, read, brackets, fill and border, and:
--   size     a key of UI.HEAD, "window" by default
--   height   the header's height (UI.HeadSize)
--   text     Blizzard's title font string. It gets our font and goes to the left, after the icon
--   icon     a texture to place first, or true to only keep the space
--   right    the space to keep at the right, by default what the header's buttons need
--   leading  passed to UI.HeadRail.TitleRight for that default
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
	local left = UI.HeadLeft(set, size)
	set.headLeft = left
	if opts.icon then
		if opts.icon ~= true then self:Place(opts.icon, size.icon, size.icon, { "LEFT", to, "TOPLEFT", left, mid }) end
		left = left + size.icon + size.after
	end
	if opts.text then
		-- The color comes first too: a font object changes it, and the kit has to save Blizzard's.
		self:Text(opts.text, C.text)
		self:FontObject(opts.text, UI.TitleFont(size.text))
		self:Text(opts.text, { UI.TitleInk(C.text) })
		if set.look then UI.LookTitle(set.look, opts.text) end
		set.titleText, set.titleLeft = opts.text, left
		local house = { bounds = set.bounds, look = set.look, plate = set.plate, strip = set.strip,
			headY = set.headY, headTo = set.headTo, headStripTop = set.headStripTop, headLine = set.headLine,
			titleText = opts.text, titleLeft = left }
		local right = opts.right or UI.HeadRail.TitleRight(house, { leading = opts.leading }, size)
		-- Set the height too, since some windows size the title for Blizzard's smaller font.
		self:Place(opts.text, nil, size.text + 2, { "LEFT", to, "TOPLEFT", left, mid }, { "RIGHT", to, "TOPRIGHT", -right, mid })
		self:Justify(opts.text, "LEFT")
	end
	return set
end

-- Putting a region back. e is its entry in kit.seen: property name -> Blizzard's value.
--   PUT_ORDER              the order matters: a font changes the color and justify, so it comes first
--   PUT_WITH               properties saved together with another one
--   PUT[prop](kit, region, e)   puts one property back. Returns true if it can't in combat, so keep the entry
local PUT_ORDER = { "follows", "shaded", "sliced", "art", "bar", "blend", "points", "mask", "crop", "color", "states", "font",
	"justify", "text", "alpha" }
local PUT_WITH = { art = "tiled", bar = "barTiled", points = "size", color = "gray" }
local PUT = {}
function PUT.follows(_, region) Slot.Unfollow(region) end
function PUT.shaded(_, region) Slot.Unswipe(region) end
function PUT.sliced(_, region) region:ClearTextureSlice() end
function PUT.art(_, region, e)
	if e.art.atlas then
		-- true: reset the tex coords. SetAtlas keeps ours otherwise.
		region:SetAtlas(e.art.atlas, false, nil, true)
	else
		region:SetTexture(e.art.file)
		region:SetTexCoord(unpack(e.art.coords))
	end
	if e.tiled ~= nil then region:SetHorizTile(e.tiled) end
end
function PUT.bar(_, region, e)
	region:SetStatusBarTexture(e.bar)
	region:GetStatusBarTexture():SetHorizTile(e.barTiled)
end
function PUT.blend(_, region, e) region:SetBlendMode(e.blend) end
function PUT.points(kit, region, e)
	if Held(region) then
		e.late, Kit.late[e] = kit, region
		return true
	end
	region:ClearAllPoints()
	if #e.points == 0 and region:IsObjectType("Frame") then
		-- A frame without anchors hadn't been placed yet.
		if e.size[1] > 0 and e.size[2] > 0 then region:SetSize(e.size[1], e.size[2]) end
	elseif #e.points == 0 then
		region:SetAllPoints()   -- a texture without anchors fills its frame
	else
		for _, point in ipairs(e.points) do
			region:SetPoint(point[1], point[2], point[3], point[4], point[5])
		end
		if e.words or (e.size[1] > 0 and e.size[2] > 0) then region:SetSize(e.size[1], e.size[2]) end
	end
end
function PUT.mask(_, region, e) region:AddMaskTexture(e.mask) end
function PUT.crop(_, region, e) region:SetTexCoord(unpack(e.crop)) end
function PUT.color(_, region, e)
	-- Keep the current alpha, since Blizzard may have faded it. The same goes for PUT.text.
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
	-- If another kit still fades it, leave it. The last kit puts the alpha back.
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

-- Places that couldn't be put back in combat: entry -> region. e.late is the kit. They're put back when combat ends,
-- unless the kit placed the region again by then.
Kit.late = {}
do
	local fight = CreateFrame("Frame")
	fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	fight:SetScript("OnEvent", function()
		for e, region in pairs(Kit.late) do
			local kit = e.late
			e.late = nil
			if kit and kit.seen[region] == e and e.points then
				kit.putting = true
				PUT.points(kit, region, e)
				kit.putting = nil
				Forget(e, "points")
				local more = false
				for _, prop in ipairs(PUT_ORDER) do more = more or e[prop] ~= nil end
				if not more then kit.seen[region] = nil end
			end
		end
		wipe(Kit.late)
	end)
end

-- Hides one of our sets that the kit no longer uses.
local function LetGo(set)
	set.kept = nil
	for _, region in ipairs(set) do
		region.shyShown = nil
		region:Hide()
	end
	if set.Undress then set:Undress() end   -- a slot, or a plate's outline
end

-- Restores a texture's original color and removes the saved one, for a texture that other code tints from now on.
-- Otherwise the kit would put the color back after this paint, over the new tint.
function Kit:Untint(texture)
	local e = texture and self.seen[texture]
	if not (e and e.color) then return end
	PUT.color(self, texture, e)
	Forget(e, "color")
end

-- Puts everything back and hides our art. A protected frame can't be moved back in combat, so its entry stays until
-- combat ends. kit.putting is true meanwhile, so a hook on a region can tell it's the kit.
function Kit:Restore()
	self.putting = true
	local seen = self.seen
	for region, e in pairs(seen) do
		local kept = false
		for _, prop in ipairs(PUT_ORDER) do
			if e[prop] and PUT[prop](self, region, e) == true then
				kept = true
			else
				Forget(e, prop)
			end
		end
		if not kept then seen[region] = nil end
	end
	self.putting = nil
	for set in pairs(self.own) do LetGo(set) end
	wipe(self.own)
	if self.held then
		for set in pairs(self.held) do LetGo(set) end
		self.held, self.sweep = nil, nil
	end
end

-- Repainting without a Restore first, so Blizzard's art doesn't show in between: kit:Begin(), the paint, kit:Finish().
-- Finish puts back only what this paint didn't change again, and hides our sets it didn't use again. A paint that
-- changes nothing has the same result as kit:Restore().
--   kit.sweep   the number of the current paint. Mark() notes it for each property the paint changes
--   kit.held    our sets from before the paint
local sweeps = 0
function Kit:Begin()
	sweeps = sweeps + 1
	local held = self.held
	if held then
		for set in pairs(self.own) do held[set] = true end   -- the last Begin had no Finish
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
					kept = true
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

-- kit:Begin(), paint(...), kit:Finish(). If the paint fails, it still finishes before raising the error.
function Kit:Repaint(paint, ...)
	self:Begin()
	local ok, err = pcall(paint, ...)
	self:Finish()
	if not ok then error(err, 0) end
end
