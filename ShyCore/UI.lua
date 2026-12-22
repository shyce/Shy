-- Shy.UI: the widgets, panels, fonts, menus and helpers every addon builds its UI from.
--
-- Widgets take get/set callbacks and have :Refresh(). Optional `opts`:
--   desc    = hover text
--   enabled = function() -> bool; the widget dims and ignores input when false
--   width   = width in UI units
--
-- A group refreshes every widget in it after any change (a slider with opts.settle: once its knob is let go):
--   local g = UI.Group(function() --[[ apply settings ]] end)
--   g:Checkbox(parent, "Label", get, set, opts)   g:Switch(...)   g:SwitchRow(...)   g:Slider(...)
--   g:Dropdown(...)   g:ColorSwatch(...)   g:Input(...)   g:Add(widget)   g:Refresh()
-- An on/off row is a switch row (its words, the switch at the right end); a check box is for picking one of several.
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
-- Gamepad: UI.PadShow, UI.PadHide, UI.PadSkip, UI.PadAt, UI.PadEdge, UI.PadGo, UI.PadStop hand a frame of ours to the
-- game's own gamepad navigation (menus, windows and questions already are; docked windows are one place to the d-pad);
-- UI.PadAction gives X, Y and the shoulders something to do there, shown in the footer under it (a window's UI.Tabs
-- already have LB and RB).
-- UI.Showing(region, on): shown or not, told only when that changes (for what is asked at every frame: asking a
-- region whether it shows is itself a call into the game). Whatever shows or hides it goes through here.
-- UI.ScreenRect(frame): where a frame stands on screen, in UIParent units. Every such read goes through here.
-- UI.Mipped(texture, file, wrapH, wrapV): art with every smaller size in it (a BLP of ours, drawn a size a level),
-- laid so the game blends the sizes as it grows and shrinks. Every such piece is laid through here.
--
-- Where it all is (the TOC loads them in this order, this file first):
--   UI.lua              pixels, colors, tones, the theme's inks, UI.Skin, the shared helpers (sounds, dimming, help)
--   UI\Looks.lua        the looks a housing wears ("The looks"): kinds, inks, metals, grounds; how one is built and worn
--   UI\LookParts.lua    a look's borders, corners and sides, its head, a row's light, bodies and feet
--   UI\Panels.lua       UI.Panel, its accent, wash and glass, UI.SetLook, UI.LookCard
--   UI\Text.lua         UI.Text and the fonts, money, names and ranks, hovers, headers and leads, UI.Letters/Cut
--   UI\Keys.lua         the button faces of every look ("Buttons"), and how they light, press and fade
--   UI\Buttons.lua      UI.KeyPress, UI.Button, UI.Checkbox, UI.Slider, UI.Press, UI.PadOwn, UI.PadMouse, UI.LetGo
--   UI\Gamepad.lua      the game's gamepad navigation on frames of ours (UI.Pad*), and the windows' (PAD.Window)
--   UI\PadScroll.lua    the gamepad in what scrolls: Up and Down through a whole list, moved just enough (UI.PadArea)
--   UI\Footer.lua       the gamepad footer: X, Y and the shoulders on our frames (UI.PadAction, UI.PadTabs), the
--                       pad's glyphs (UI.PadGlyph), a keyboard's legend in its look (UI.KeyLegend)
--   UI\PadLegend.lua    the game's gamepad legend (top left) in our look (UI.PadLegend)
--   UI\Menu.lua         UI.Menu, its rows, flyouts, secure rows and keys, UI.ContextMenu, UI.DropMenu
--   UI\GameMenus.lua    the game's menus read into ours (UI.GameEntries, UI.GameMenu), UI.TellMenu, UI.Chats
--   UI\Dropdowns.lua    UI.MenuButton, UI.SplitButton, UI.Dropdown, UI.FontPicker, swatches, the color picker
--   UI\Tabs.lua         UI.Tabs, UI.EdgeArt, UI.GlyphArt
--   UI\Rail.lua         UI.FadeIn, UI.FadeOut, UI.Going, UI.StayIn, UI.Rail
--   UI\Inputs.lua       UI.Settle, UI.Input, UI.Typeahead, UI.Segmented, UI.Switch, UI.SwitchRow
--   UI\Scroll.lua       UI.ThumbGrip, UI.ScrollArea
--   UI\Dialogs.lua      the copy box, the spinner, UI.Confirm, UI.Esc, UI.Group
--   UI\Windows.lua      UI.PageHeader, UI.Close, UI.Head, UI.Window, UI.Themed, UI.Armed, UI.Stepper
--   UI\Reload.lua       Shy.Reload, Shy.ReloadButton, Shy.Queue

local UI = {}
Shy.UI = UI
-- What the parts of Shy.UI (UI\*.lua, each after this file) share among themselves: each part takes what
-- it needs from here as a local at its top, and gives here what the parts after it need.
local _, ns = ...
ns.ui = {}
local P = ns.ui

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

-- UI.ScreenRect(frame, always) -> left, bottom, right, top   where a frame stands, in UIParent units. Nil while it
-- isn't seen (always = true: hidden ones too), false while any of it is secret. The one reader of a frame's place
-- on screen: a frame scaled or parented anywhere reads the same.
local function Secret4(a, b, c, d)
	return issecretvalue(a) or issecretvalue(b) or issecretvalue(c) or issecretvalue(d)
end
function UI.ScreenRect(frame, always)
	if not always then
		local seen = frame:IsVisible()
		if issecretvalue(seen) then return false end
		if not seen then return nil end
	end
	local left, bottom, width, height = frame:GetScaledRect()
	if Secret4(left, bottom, width, height) then return false end
	if left == nil or bottom == nil or width == nil or height == nil then return nil end
	local ox, oy = UIParent:GetScaledRect()
	local k = UIParent:GetEffectiveScale()
	left, bottom = (left - (ox or 0)) / k, (bottom - (oy or 0)) / k
	return left, bottom, left + width / k, bottom + height / k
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
--   Art.Seat(texture, file, ring, at[, lift])  one that stands inside a ring `ring` units across, on region `at`'s middle:
--                                     its middle to the eye on the ring's, all of it inside any look's ring. file: a
--                                     picture's (Art.File), or a head sign's name. lift: units up from the middle
--   Art.TRACKING                      the game's minimap tracking filters (Enum.MinimapTrackingFilter's names) -> subject
--   Art.Tracked(filterID) -> subject  the subject a tracking filter finds, or nil
do
	-- (room: the circle a picture in a ring fills, a share of the ring: what the widest look's ring leaves clear.)
	local Art = { fill = 28 / 32, glow = 0.75, room = 0.72 }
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
	local files, names = {}, {}

	function Art.File(subject)
		local file = files[subject]
		if file == nil then
			local name = subject ~= nil and Art.PICTURE[subject]
			file = name and (Shy.MEDIA .. "Pin" .. name) or false
			if file then names[file] = name end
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

	local PLAIN = { 0, 0, 0.5 }
	function Art.Seat(texture, file, ring, at, lift)
		local seat = Shy.PictureSeats and Shy.PictureSeats[names[file] or file] or PLAIN
		local side = ring * Art.room / 2 / seat[3]
		texture:SetSize(side, side)
		texture:ClearAllPoints()
		texture:SetPoint("CENTER", at, "CENTER", -seat[1] * side, seat[2] * side + (lift or 0))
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

-- Per-surface chrome opacity multipliers (0..1): { headBg, headBorder, bodyBg, bodyBorder, role }.
-- Stored in a weak-key table so Blizzard frames are never written to; values hold only primitives.
local chromeOf = setmetatable({}, { __mode = "k" })
UI.chromeOf = chromeOf
function UI.ChromeOf(frame)
	return frame and chromeOf[frame] or nil
end
function UI.ChromeScale(frame, part)
	local ch = frame and chromeOf[frame]
	return ch and ch[part] or 1
end

-- P.KeyLook(b, now, easing): a button's make, painted for its state (see "Buttons"; made with the keys)

function UI.SetFill(f, c)
	f.shyFill = c
	if f.shyButton then
		f.shyButton.fill = c
		return P.KeyLook(f)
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
				r, g, b, a = UI.LookFill(h.look, r, g, b, a, h)
				local ch = chromeOf[f]
				if ch then a = a * (ch.role == "header" and ch.headBg or ch.bodyBg) end
				return r, g, b, a
			end
			h.headPaint = function()
				local r, g, b, a = Color(f.shyFill)
				r, g, b, a = UI.LookFill(h.look, r, g, b, h.solid and 1 or UI.LookFillAlpha(h, 1), h)
				local ch = chromeOf[f]
				if ch then a = a * ch.headBg end
				return r, g, b, a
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
		return P.KeyLook(f)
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
-- tinted (UI.NativeMetal), as its buttons are. A look with art of its own under those names wears that. Its states
-- stay with its lens and its words: the game's field shows none. Worn again as the look changes.
--   UI.Field(f)   on a frame UI.Skin has dressed
local FIELD = { END = 8, ATLAS = { "common-search-border-left", "common-search-border-middle", "common-search-border-right" },
	all = setmetatable({}, { __mode = "k" }) }
function FIELD.Wear(f)
	local on = UI.LookGameArt() == true
	local art = f.shyField
	if on and not art then
		art = {}
		for i in ipairs(FIELD.ATLAS) do art[i] = f:CreateTexture(nil, "BACKGROUND", nil, 1) end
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
	-- (The art of the look worn, where it has its own for these names. Set as the look changes only.)
	local look = on and Theme.Look() or nil
	if look and f.shyFieldLook ~= look then
		f.shyFieldLook = look
		for i, atlas in ipairs(FIELD.ATLAS) do Shy.Slot.GameWear(art[i], atlas, look) end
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

-- A search field's lens and its cross: the family's glyph in the theme's inks, or the art of a look that has its own
-- under the game's names, as the game's search box wears it (SearchBoxTemplate: SIZE a side, the lens grey until
-- the field is in use, the cross half there until pointed at). Worn again as the look changes.
--   UI.FieldGlyph(t, kind, file, size, fit)   kind: "lens" or "clear". file, size: the family's glyph and how big
--                                        it is. fit: in whole screen pixels (UI.GlyphFit)
--   UI.FieldGlyphLit(t, on)              the field in use, or the cross pointed at
FIELD.GLYPH = { SIZE = 10, REST = 0.6, FADED = 0.5, lens = "common-search-magnifyingglass", clear = "common-search-clearbutton",
	all = setmetatable({}, { __mode = "k" }) }
function FIELD.GlyphWear(t)
	local G = FIELD.GLYPH
	local g = G.all[t]
	local look = Theme.Look()
	if g.look ~= look then
		g.look = look
		local own = UI.GamePiece and UI.GamePiece(G[g.kind], look)
		g.own = own ~= nil
		if own then
			UI.Mipped(t, own.file)
			t:SetTexCoord(own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord)
			if g.fit then UI.GlyphFit(t, G.SIZE) else t:SetSize(G.SIZE, G.SIZE) end
		else
			UI.Mipped(t, g.file)
			t:SetTexCoord(0, 1, 0, 1)
			if g.fit then UI.GlyphFit(t, g.size) else t:SetSize(g.size, g.size) end
		end
	end
	if not g.own then return Theme.Tint(t, g.on and C.head or C.dim) end
	if g.kind == "clear" then return Theme.Tint(t, 1, 1, 1, g.on and 1 or G.FADED) end
	local k = g.on and 1 or G.REST
	Theme.Tint(t, k, k, k, 1)
end
function UI.FieldGlyph(t, kind, file, size, fit)
	FIELD.GLYPH.all[t] = { kind = kind, file = file, size = size, fit = fit, on = false }
	FIELD.GlyphWear(t)
end
function UI.FieldGlyphLit(t, on)
	local g = FIELD.GLYPH.all[t]
	on = on and true or false
	if g.on == on then return end
	g.on = on
	FIELD.GlyphWear(t)
end
Shy:On("SHY_THEME", function() Shy.EachSeen(FIELD.GLYPH.all, FIELD.GlyphWear) end)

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

-- (For the parts after this one.)
P.BRACKETS, P.Blend, P.Cap, P.Color, P.KINDS, P.SLAB = BRACKETS, Blend, Cap, Color, KINDS, SLAB
P.SLAB_TONE, P.STEEL, P.STEEL_TONE, P.STRIP_FROST = SLAB_TONE, STEEL, STEEL_TONE, STRIP_FROST
P.STRIP_GLASS, P.STRIP_STEEL, P.STRIP_STEEL_A, P.Sound = STRIP_GLASS, STRIP_STEEL, STRIP_STEEL_A, Sound
P.ToneBorder, P.ToneFill = ToneBorder, ToneFill
