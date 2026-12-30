-- Shy.UI: the widgets, panels, fonts, menus and helpers every addon builds its UI from.
--
-- A few words used throughout: a "look" is the make of a frame's border, ground and buttons (Forged, Glass, Riveted...),
-- a "housing" is a frame dressed in one, a "piece" is a frame on the HUD, and "ground" is the fill behind its content.
--
-- Widgets take get/set callbacks and have :Refresh(). Optional `opts`:
--   desc    = hover text
--   enabled = function() -> bool; the widget dims and ignores input when false
--   width   = width in UI units
--
-- A group refreshes every widget in it after any change (a slider with opts.settle: when its knob is released):
--   local g = UI.Group(function() --[[ apply settings ]] end)
--   g:Checkbox(parent, "Label", get, set, opts)   g:Switch(...)   g:SwitchRow(...)   g:Slider(...)
--   g:Dropdown(...)   g:ColorSwatch(...)   g:Input(...)   g:Add(widget)   g:Refresh()
-- Use a switch row for on/off, and a check box for picking one of several.
--
-- Surfaces:
--   UI.Panel(frame, opts)   -- a window, HUD piece or card. opts:
--                           --   fill; title = title strip height; line = false; brackets = false
--                           --   hud = true: a HUD piece. window = true: a window. Both follow the Background
--                           --     setting (C.hud). The title strip and edge stay solid.
--                           --   read = true: read at a glance over the world (a loot roll). Its ground is never
--                           --     clearer than UI.GROUND.read.
--                           --   glazed = true: a window with a HUD piece's shade and glass (the bags)
--                           --   cap = true: a HUD piece whose `title` is the header's full height, from the top edge
--                           --     to its line (UI.HEAD_STRIP). Adds folds in the bottom corners (facets = false:
--                           --     none). No brackets without a title.
--                           --   cap = "both": also a bar along the foot (UI.CAP_H)
--                           --   look = key: always this look, not the theme's (a sample)
--   UI.SetLook(frame, look)   UI.LookCard(parent, width, look, opts)
--   Shy.Top.Make            -- the plaque used at the top of the screen, for a piece that should match it
--   UI.Skin(frame, bg, border)   -- a control or row: flat, thin border
--   UI.SetFill(frame, color), UI.SetBorder(frame, color)   -- for both a panel and a skinned control
--   UI.Concentric(ring, ...)   -- centers art inside a ring exactly
--
-- Headers and windows (one design in three sizes, UI.HEAD):
--   UI.Head(frame, opts)    -- a panel with a header: title strip, accent line, title, icon, ×, buttons, tabs
--   UI.Window(opts)         -- a Shy.HUD window with a header. Esc closes it. opts.dock: opens beside another window.
--   UI.Body(window)         -- the frame for a window's content, clear of the look's border. The window grows to make
--                              room (UI.BodyFit(f, w, h) for one that sizes itself, UI.BodySize)
--   UI.Close(parent, size, glyph, onClick)   -- the × button
--   UI.Esc(frame, close)    -- Esc for a card that isn't a UI.Window
--
-- Colors: the UI.colors tables change in place with the theme. Color a region with
--   UI.Paint(texture, color, alpha)   UI.Tint(texture, color, alpha)   UI.Ink(fontString, color, alpha)
-- and it follows the theme (UI.Text, UI.Skin and UI.Panel already do). Pass the table, never a copy of its numbers.
--
-- Text and fonts: UI.Text, UI.Header, UI.Lead, UI.NameFont, UI.TextFont, UI.TitleFont, UI.TitleFace, UI.Follow, UI.FontPicker,
-- UI.Money, UI.PlainText
-- Hover text: UI.Tip, UI.TipHide, UI.Help, UI.Lines (Hover.lua)
-- Also: UI.Button, UI.Press, UI.Menu, UI.ContextMenu, UI.TellMenu, UI.Tabs, UI.Rail, UI.GlyphArt, UI.ScrollArea, UI.PageHeader, UI.Spinner,
-- UI.ShowCopyBox, UI.OpenColorPicker, UI.Themed, UI.SecureOver, UI.Glimmer, Shy.Reload, Shy.Queue. Each is documented where it is defined.
-- Gamepad: UI.PadShow, UI.PadHide, UI.PadSkip, UI.PadAt, UI.PadEdge, UI.PadGo and UI.PadStop put a frame in the game's
-- gamepad navigation. Menus, windows and questions are already in it. UI.PadAction gives X, Y and the shoulders an
-- action there and lists it in the footer (UI.Tabs already uses LB and RB).
-- UI.Showing(region, on): SetShown, called only when it changes. For code that runs every frame.
-- UI.ScreenRect(frame): a frame's place on screen, in UIParent units.
-- UI.Mipped(texture, file, wrapH, wrapV): SetTexture for our art, so it scales smoothly.
--
-- Where it all is (the TOC loads them in this order, this file first):
--   UI.lua              pixels, colors, shared sizes, UI.Skin, UI.SetFill, UI.SetBorder, text fields, Shy.Art
--   UI\Looks.lua        the looks: their kinds, inks, metals and grounds, and how a housing is built and dressed
--   UI\LookParts.lua    a look's borders, corners and sides, its head, a row's light, bodies and feet
--   UI\Panels.lua       UI.Panel, its accent, wash and glass, UI.SetLook, UI.LookCard
--   UI\Text.lua         UI.Text and the fonts, money, names and ranks, hovers, headers and leads, UI.Letters/Cut
--   UI\Keys.lua         the button faces of every look ("Buttons"), and how they light, press and fade
--   UI\Buttons.lua      UI.KeyPress, UI.Button, UI.Checkbox, UI.Slider, UI.Press, UI.PadOwn, UI.PadMouse, UI.LetGo
--   UI\Gamepad.lua      our frames in the game's gamepad navigation (UI.Pad*), and windows (PAD.Window)
--   UI\PadScroll.lua    gamepad Up and Down through a scrolling list (UI.PadArea)
--   UI\Footer.lua       the gamepad footer: X, Y and the shoulders on our frames (UI.PadAction, UI.PadTabs), the
--                       pad's glyphs (UI.PadGlyph), a keyboard's legend in its look (UI.KeyLegend)
--   UI\PadLegend.lua    the game's gamepad legend (top left) in our look (UI.PadLegend)
--   UI\Menu.lua         UI.Menu, its rows, flyouts, secure rows and keys, UI.ContextMenu, UI.DropMenu
--   UI\GameMenus.lua    the game's menus in ours (UI.GameEntries), UI.TellMenu, UI.Chats, UI.Whisper, UI.ChatSay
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
-- ns.ui is what the UI\*.lua files share with each other. A file can only read what an earlier one put there.
local _, ns = ...
ns.ui = {}
local P = ns.ui

local B, Theme = Shy.Brand, Shy.Theme
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

-- Whole pixels. A UI unit is rarely a whole number of pixels (1.875 at 1440 high with the UI scale off, 1.41 at 1080),
-- so sizes in units come out uneven and art drawn one texel per unit comes out soft. These round to pixels:
--   UI.Per(region) -> pixels per unit at that region's scale, or nil if it's secret or not set yet
--   UI.Pixels(units, per, least) -> the nearest whole number of pixels, negative if `units` is. Never under `least`
--                   (pass 1 for a size).
--   UI.Px(units, per, least) -> the same, back in units. Returns `units` unchanged if `per` is nil.
--   UI.Step(per) -> how many pixels one texel should cover, for art drawn one texel per unit: a whole number, or a
--                   half, quarter and so on below one, to match a mip level
--   UI.Crisp(per) -> the scale to draw such art at. 1 if `per` is nil.
--   UI.Texels(n, per) -> the units `n` texels of such art take up, on whole pixels
-- To place something inside a look's border, use UI.LookBorder, UI.LookFlush, UI.LookBox or UI.HeadLay instead.
UI.Per = Shy.Per
function UI.Pixels(units, per, least)
	-- Halves round away from zero, so an offset and its mirror image come out the same size.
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
-- `per` defaults to UIParent's. Returns `n` if that isn't known either.
function UI.Texels(n, per)
	per = per or UI.Per(UIParent)
	if not per then return n end
	return UI.Px(n * UI.Crisp(per), per)
end

-- What each color is for:
--   bg, bgHot   controls and cards; buttons        panel   windows, menus
--   row, rowEdge   list rows                       fill    on, selected, primary
--   border      thin edges                         hot     hover, focus
--   text, dim, head   body text, dim text, section headers
--   alert (gold: unread, needs attention), good (done, full, yes), bad (no, declined)
UI.colors = Theme.ui
local C = UI.colors

UI.Paint, UI.Tint, UI.Ink = Theme.Paint, Theme.Tint, Theme.Ink

-- Calls SetShown only when `on` changes. Don't mix with Show or Hide on the same region: it wouldn't notice them.
function UI.Showing(region, on)
	on = on and true or false
	if region.shownAs ~= on then
		region.shownAs = on
		region:SetShown(on)
	end
end

-- UI.ScreenRect(frame, always) -> left, bottom, right, top   in UIParent units, whatever the frame's scale or parent.
-- Returns nil if it isn't visible (always = true reads hidden frames too) or has no position, false if that is secret.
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

-- UI.Mipped(texture, file, wrapH, wrapV): SetTexture with trilinear filtering, for our art, whose files hold every
-- mip level. Without it the art jumps between levels as it changes size. Theme.mipped remembers the arguments, so the
-- theme can set the same texture again.
-- Game files are set without the filter: with it, an icon can crash the client while it loads.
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

-- Shy.Art: one painted picture per subject ("flight", "vendor", "kill"), used for map markers, list rows and quest steps.
-- Each file is a square with the picture in the middle, `Art.fill` of its width. Never tint them or add a border.
--   Art.PICTURE                       subject -> picture name. Several subjects can share one.
--   Art.File(subject) -> file         nil for a subject with no picture
--   Art.Glow(subject) -> file         the same shape in soft white, to tint and put underneath at 1 / Art.glow the size
--   Art.Side(drawn) -> side           the texture size that shows the picture `drawn` units wide
--   Art.Set(texture, subject[, drawn]) -> true, or false if there's no picture (the texture is left alone)
--   Art.Seat(texture, file, ring, at[, lift])   centers a picture on region `at`, sized to fit inside a ring `ring` units
--                                     wide in any look. file: from Art.File, or a head sign's name. lift: units up.
--   Art.TRACKING                      names in Enum.MinimapTrackingFilter -> subject
--   Art.Tracked(filterID) -> subject  for a tracking filter, or nil
do
	-- room: the share of a ring's width that is clear inside it, in the look with the thickest ring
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
		water = "Water", arrows = "Ammo", bullets = "Bullets", quiver = "Quiver",
		fire = "Fire", statue = "Statue", crest = "Crest", key = "Key", book = "Book", rune = "Rune", gong = "Gong", bell = "Bell",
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

	-- Shy.PictureSeats: how far right and down of the file's middle the drawing's is, and its radius. Shares of the side.
	local PLAIN = { 0, 0, 0.5 }
	function Art.Seat(texture, file, ring, at, lift)
		local seat = Shy.PictureSeats and Shy.PictureSeats[names[file] or file] or PLAIN
		local side = ring * Art.room / 2 / seat[3]
		texture:SetSize(side, side)
		texture:ClearAllPoints()
		texture:SetPoint("CENTER", at, "CENTER", -seat[1] * side, seat[2] * side + (lift or 0))
	end

	-- "Vender" is the game's spelling.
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
UI.GLASS = Shy.MEDIA .. "Glass"        -- denser frosted glass
UI.EDGE_SLICE = 8                      -- PanelEdge's nine slice margin
UI.BRACKET_SIZE = 10                   -- the same on every panel
UI.LINE = 2                            -- the height of the accent line under a header
-- Header sizes. All in units:
--   line      from the panel's top edge down to the accent line
--   lip       kept clear at the top. Text and controls are centered between the lip and the line.
--   pad       from the sides to the content
--   text      title font size
--   icon, emblem   the picture before the title: a small icon, or an addon's emblem on its main window
--   after     between that picture and the title
--   control   the height of buttons and tabs in the strip, and the × button's size
--   close     the width one glyph button takes, gap included (control + 2)
--   glyph     the size of the drawing in a glyph button (rounded to pixels by UI.GlyphFit)
--   apart     between two controls at the right of the strip
--   gap       between the title and those controls
--   rowPad    the least room between those controls and the look's border
--   clear     added to rowPad on windows, so controls don't touch a thick border
-- A look with a thick border makes a window's header taller if its controls need it (UI.HeadGrow).
UI.HEAD = {
	piece  = { line = 24, lip = 4, pad = 8, text = 12, close = 16, control = 14, glyph = 10, apart = 2, gap = 8, rowPad = 1 },   -- HUD pieces, cards, prompts
	window = { line = 26, lip = 2, pad = 8, text = 14, icon = 16, after = 6, close = 22, control = 20,
		glyph = 12, clear = 2, apart = 2, gap = 8, rowPad = 1 },  -- windows, and the game's
	main   = { line = 26, lip = 2, pad = 8, text = 14, emblem = 20, after = 8, close = 22, control = 20,
		glyph = 12, clear = 2, apart = 2, gap = 8, rowPad = 1 },  -- an addon's main window
}
UI.HEAD_STRIP, UI.HEAD_LIP = UI.HEAD.piece.line, UI.HEAD.piece.lip   -- a HUD piece's

-- Returns a UI.HEAD entry by name ("piece" by default). With `height`, returns one whose `line` is that height, but
-- never too short for its controls. UI.Head and kit:Head take the height as opts.height.
--   local size = UI.HeadSize("window", 34)
function UI.HeadSize(name, height)
	local size = UI.HEAD[name or "piece"] or UI.HEAD.piece
	if type(height) ~= "number" or height == size.line then return size end
	local least = (size.control or 0) + 2 * (size.rowPad or 1) + (size.lip or 0) + 2
	return setmetatable({ line = math.max(height, least) }, { __index = size })
end
-- The middle of a HUD piece's header, down from its top edge. Titles and controls are centered on it. For other sizes
-- use UI.Head's head.mid.
UI.HEAD_MID = (UI.HEAD.piece.lip + UI.HEAD.piece.line) / 2

-- Font sizes by use. Use one of these for all text except header titles (UI.HEAD's `text`).
UI.TYPE = {
	micro   = 8,      -- the smallest: a unit under a number, a small mark on a key
	tiny    = 9,      -- a count or badge on something, a graph's scale
	small   = 10,     -- fine print: a caption under a control, a row's second line, a window's foot
	detail  = 10.5,   -- a number at the end of a row
	note    = 11,     -- secondary text: descriptions, most list text
	body    = 12,     -- running text, a row's name, a value
	label   = 13,     -- a group's caption, a card's name, a button's text
	title   = 14,     -- a window's title (UI.HEAD.window.text), a strong line
	card    = 15,     -- a card's title
	lead    = 16,     -- a section heading on a page
	figure  = 17,     -- a big number beside text (gold made, a clock)
	heading = 18,     -- a heading over part of a page
	badge   = 19,     -- a number in a ring (a level), a mark on a plaque
	page    = 20,     -- a page's title
	banner  = 22,     -- a sign or title across the screen
	poster  = 24,     -- the largest font sample
	display = 26,     -- a page's subject: your name in setup, the away screen's title
	hero    = 40,     -- the largest: the away screen's clock
}

-- Shared opacities, times and distances.
--   HOVER       alpha of C.hot: `row` over a row or tile under the mouse, `open` under the rows of an open group
--   RULE        alpha of C.border on a hairline: `line` between parts, `faint` inside a part, `row` between list rows
--   SEAM_DARK   alpha of the black line between two segments of a bar (combo points, XP bubbles)
--   ICON_TRIM   tex coords that cut off an icon's dark rim. FACE_TRIM does the same for a portrait's round edge.
--   MOTION      in seconds: `quick` a menu or tooltip opening, `fade` a hover, press or piece fading, `slow` a drawer
--               sliding, `linger` the wait before something fades out.
--               In screen pixels: `pull` how far you move while pressing before it's a drag (UI.Pull), `aim` how far
--               the mouse moves between two checks of its direction.
--               `slide` is a rate: each frame covers elapsed * slide of the distance left (UI.Lane, HUD.Glide).
--   PRESS       a pressed button's color is multiplied by this
--   UNDER_WORDS alpha of the black fade over a picture, behind the text on it
--   TAB_DIM     brightness of a tab's icon while another tab is open
--   FOOT_SHADE  alpha of the shade over content that scrolls under a window's foot
--   GROOVE      alphas for a window's foot band: a black `floor`, a black `groove` along its top, and a white `lip`
--               under that (UI.PaintFoot, UI.FootBand, UI.Groove)
-- See also UI.WORLD_SHADOW, UI.GROUND and Shy.HUD.SEAM (the gap between pieces).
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
UI.CAP = Shy.MEDIA .. "Cap"            -- riveted bar, flipped for a panel's foot
UI.CAP_H, UI.CAP_END = 11, 22          -- its height, and the width of each end (the file is 96 texels wide)
UI.RIB = Shy.MEDIA .. "Rib"            -- join between two pieces (tiles vertically, 16 x 30)
UI.FACET = Shy.MEDIA .. "Facet"        -- fold rising from a piece's bottom left corner

local function Sound(kit)
	PlaySound(SOUNDKIT[kit])
end

-- Basics

-- Returns r, g, b, a. `c` is { r, g, b, a } or a function returning them.
local function Color(c)
	if type(c) == "function" then
		local r, g, b, a = c()
		return r, g, b, a or 1
	end
	return c[1], c[2], c[3], c[4] or 1
end
local SLAB = { 0.03, 0.03, 0.035 }   -- the Eclipse look's title strip, also blended into its controls
UI.LookSlab = SLAB
-- The Riveted look: STEEL is blended into its fill by STEEL_TONE. STRIP_STEEL is its title strip, drawn at STRIP_STEEL_A
-- of the usual opacity so the plate's sheen shows through.
local STEEL, STEEL_TONE, STRIP_STEEL, STRIP_STEEL_A = { 0.15, 0.155, 0.17 }, 0.8, { 0.08, 0.083, 0.092 }, 0.6

local function Blend(r, g, b, tr, tg, tb, k)
	return r + (tr - r) * k, g + (tg - g) * k, b + (tb - b) * k
end
UI.LookBlend = Blend

-- The looks from Looks/*.lua, by key. UI.LookKind adds them. The built-in ones are in UI.LOOK_BUILT.
UI.LOOK_KINDS = {}
local KINDS = UI.LOOK_KINDS

-- A title strip's color in `look`, given its color in Forged (the look's `strip` function).
-- Returns r, g, b, a and whether the gloss goes over it. `h`: the housing, for its accent. Can be nil.
-- STRIP_GLASS: the Glass strip's share of the usual opacity. STRIP_FROST: the Frosted strip's color.
local STRIP_GLASS, STRIP_FROST = 0.18, { 1, 1, 1, 0.09 }
function UI.LookStrip(look, r, g, b, a, h)
	local m = UI.LookMeta(look)
	if not m then return r, g, b, a, true end
	if m.strip then return m.strip(r, g, b, a, h) end
	return r, g, b, a, false
end

-- How far a look's border sticks out past the frame's edge, in units (vines, garlands). Leave that much room beside it.
-- 0 for most looks. `mini`: for the small border on nameplates. `x`: the piece, if it has separate look options.
function UI.LookMargin(look, mini, x)
	local kind = KINDS[look]
	local margin = kind and kind.margin
	if type(margin) == "function" then margin = margin(mini == true, x) end
	return type(margin) == "number" and margin or 0
end

-- A housing's fill color in `look`, given its color in Forged. Most looks don't change it. The alpha comes from
-- UI.LookFillAlpha. `h` as in UI.LookStrip.
function UI.LookFill(look, r, g, b, a, h)
	local fill = UI.LookSays("fill", look or Theme.LOOK_DEFAULT)
	if fill then return fill(r, g, b, a, h) end
	return r, g, b, a
end

local SLAB_TONE = 0.45   -- how much of SLAB goes into an Eclipse control's fill

-- ToneFill(c) and ToneBorder(c) return a function giving color `c` as the look tints it (toneFill, toneBorder in
-- UI.LookKind), so repainting picks up a new look. Colors with a meaning (good, bad, alert) and the accent aren't tinted.
-- One function is cached per color, so the theme sees the same one each time. Both keys and values are weak: each
-- function holds its color, and Lua 5.1 never frees a weak key that the entry's value refers to.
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
local ToneBorder
do
	local made = setmetatable({}, { __mode = "kv" })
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

-- UI.EdgeFit(f): makes the four lines of a UI.Skin border one unit thick in whole pixels, so all four look the same. UI/Looks.lua
-- and UI/Keys.lua call it again when the scale changes, for every frame in UI.edged.
-- The game rounds a line's two sides to pixels separately. OVER, in pixels, keeps a line of exactly one pixel from being
-- rounded to none.
local OVER = 0.01
UI.edged = setmetatable({}, { __mode = "k" })
function UI.EdgeFit(f)
	local per = UI.Per(f)
	if not per or UI.edged[f] == per then return end
	UI.edged[f] = per
	local e, thick = f.shyEdges, UI.Px(1, per, 1) + OVER / per
	e[1]:SetHeight(thick)
	e[2]:SetHeight(thick)
	e[3]:SetWidth(thick)
	e[4]:SetWidth(thick)
end

-- Gives a control or row a flat fill and a thin border. Call it again to change only the colors.
function UI.Skin(f, bg, border)
	if not f.shyBg then
		f.shyBg = f:CreateTexture(nil, "BACKGROUND")
		f.shyBg:SetAllPoints()
		local e = {}
		for i = 1, 4 do
			e[i] = f:CreateTexture(nil, "BORDER")
			e[i]:SetSnapToPixelGrid(true)
			e[i]:SetTexelSnappingBias(0)
		end
		e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
		e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
		e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
		e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
		f.shyEdges = e
		UI.EdgeFit(f)
		f.shyControl = true  -- UI.SetFill and UI.SetBorder tint its colors for the look
	end
	UI.SetFill(f, bg or C.bg)
	UI.SetBorder(f, border or C.border)
end

-- The player's opacity settings per frame, set by Shy.Chrome: { headBg, headBorder, bodyBg, bodyBorder } from 0 to 1,
-- and role ("header" for a frame that is all header). Kept here so nothing is written on Blizzard's frames.
local chromeOf = setmetatable({}, { __mode = "k" })
UI.chromeOf = chromeOf
function UI.ChromeOf(frame)
	return frame and chromeOf[frame] or nil
end
-- The multiplier for one part ("headBg" and so on). 1 when the player hasn't changed it.
function UI.ChromeScale(frame, part)
	local ch = frame and chromeOf[frame]
	return ch and ch[part] or 1
end

-- Sets the fill color of a UI.Panel, a UI.Skin control or a UI.Button. `c`: a color table or a function returning one.
-- P.KeyLook (UI\Keys.lua) paints a button for its state.
function UI.SetFill(f, c)
	f.shyFill = c
	if f.shyButton then
		f.shyButton.fill = c
		return P.KeyLook(f)
	end
	local h = f.shyLook
	if h then
		-- Color functions, so repainting picks up a new look. The look sets the color and the opacity, except on a
		-- window with a custom fill (not C.hud), which keeps its opacity. A look that draws its ground itself uses
		-- h.fillPaint for the color and sets h.refill to be called when it changes.
		if not h.fillPaint then
			h.fillPaint = function()
				local r, g, b, a = Color(f.shyFill)
				-- UI.SetGlass overrides the Background setting for this piece.
				if f.shyGlass and f.shyFill == C.hud then a = f.shyGlass end
				if not (h.solid and f.shyFill ~= C.hud) then a = UI.LookFillAlpha(h, a) end
				r, g, b, a = UI.LookFill(h.look, r, g, b, a, h)
				local ch = chromeOf[f]
				if ch then a = a * (ch.role == "header" and ch.headBg or ch.bodyBg) end
				return r, g, b, a
			end
			-- Under the header, always as if Background were 100%, so titles stay readable.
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
		h.repaint()
		if h.refill then h.refill() end
	elseif f.shyControl and type(c) == "table" then
		Theme.Paint(f.shyBg, ToneFill(c))
	else
		Theme.Paint(f.shyBg, c)
	end
end

-- Turns off pixel snapping for a ring and the art inside it. Snapped, textures of different sizes round differently, so
-- the art can end up a pixel off center.
function UI.Concentric(...)
	for i = 1, select("#", ...) do
		local texture = select(i, ...)
		texture:SetSnapToPixelGrid(false)
		texture:SetTexelSnappingBias(0)
	end
end

-- A dark round face in a ring of the look's metal, for a picture or number. `ring` is the ring's width in units.
--   UI.Dial(parent, ring) -> f
--     f.inside   the frame for your content: over the face, under the rim
--     f.face     the face's texture        f.rim    the frame over the content, holding the look's ring
--     f.look     the ring (UI.LookRing)
--     f.ring, f.inner, f.across   widths: the ring, the clear room inside it, and f itself with its shadow
-- As shares of the ring's width: SPAN is the whole texture, ROOM the clear room inside.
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

-- Tiles an uneven layer of the panel color (or `color`) over a tooltip's fill, so text behind it is harder to see.
-- The client can't blur.
function UI.Frost(texture, color)
	UI.Mipped(texture, UI.FROST, "REPEAT", "REPEAT")
	texture:SetHorizTile(true)
	texture:SetVertTile(true)
	Theme.Tint(texture, color or C.panel, 1)
end

-- Sets the border color of a UI.Panel, a UI.Skin control or a UI.Button.
function UI.SetBorder(f, c)
	if f.shyButton then
		f.shyButton.rim = c
		return P.KeyLook(f)
	end
	if f.shyEdge then
		Theme.Tint(f.shyEdge, c)   -- a panel's edge is a texture file: tint, not paint
		f.shyMetal = c
		-- The Glass look's edge, if it exists yet. rawget, because reading h.edge would create it.
		local edge = f.shyLook and rawget(f.shyLook, "edge")
		if edge then Theme.Tint(edge, c) end
		return
	end
	local color = (f.shyControl and type(c) == "table") and ToneBorder(c) or c
	for _, e in ipairs(f.shyEdges) do Theme.Paint(e, color) end
end

-- UI.Field(f): makes a frame that UI.Skin has dressed look like a text field. In a look that uses the game's art, the
-- game's search box border replaces the fill and edges (InputBoxVisualTemplate, round ends END wide), tinted if the
-- player tints that art (UI.NativeMetal). It follows the look.
local FIELD = { END = 8, PLAIN = { 1, 1, 1 }, ATLAS = { "common-search-border-left", "common-search-border-middle", "common-search-border-right" },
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
	-- A look can replace the art for these atlas names (Slot.GameWear).
	local look = on and Theme.Look() or nil
	if look and f.shyFieldLook ~= look then
		f.shyFieldLook = look
		for i, atlas in ipairs(FIELD.ATLAS) do Shy.Slot.GameWear(art[i], atlas, look) end
	end
	local metal = on and UI.NativeMetal and UI.NativeMetal() or nil
	for _, t in ipairs(art or {}) do
		t:SetShown(on)
		t:SetDesaturated(metal ~= nil)
		Theme.Tint(t, metal or FIELD.PLAIN)
	end
	f.shyBg:SetShown(not on)
	for _, e in ipairs(f.shyEdges) do e:SetShown(not on) end
end
function UI.Field(f)
	FIELD.all[f] = true
	FIELD.Wear(f)
end
Shy:On("SHY_THEME", function() Shy.EachSeen(FIELD.all, FIELD.Wear) end)

-- A search field's magnifying glass and clear button: our glyph in the theme's colors, or the look's art if it has
-- some for the game's atlas names, sized and dimmed as in the game's SearchBoxTemplate. They follow the look.
--   UI.FieldGlyph(t, kind, file, size, fit)   kind: "lens" or "clear". file, size: our glyph.
--                                             fit: size it in whole pixels (UI.GlyphFit)
--   UI.FieldGlyphLit(t, on)                   lights the lens while the field is in use, or the clear button on hover
-- SIZE: the look's art. REST: the lens's grey when not lit. FADED: the clear button's alpha when not lit.
FIELD.GLYPH = { SIZE = 10, REST = 0.6, FADED = 0.5, lens = "common-search-magnifyingglass", clear = "common-search-clearbutton",
	all = setmetatable({}, { __mode = "k" }) }
function FIELD.GlyphWear(t)
	local G = FIELD.GLYPH
	local g = G.all[t]
	local look = Theme.Look()
	if g.look ~= look then
		g.look = look
		local own = UI.GamePiece and UI.GamePiece(G[g.kind], look)
		local client = not own and UI.LookSays("searchArt", look) == true
		g.own = own ~= nil or client
		if g.own then
			if client then
				t:SetAtlas(G[g.kind], false, nil, true)
			else
				UI.Mipped(t, own.file)
				t:SetTexCoord(own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord)
			end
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

-- Point, then the tex coords that mirror the bracket art for that corner.
local BRACKETS = {
	{ "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
	{ "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
}
UI.BRACKETS = BRACKETS

-- A bar along the top, or flipped along the foot. Fixed ends and a stretched middle, one unit past the frame's edge.
-- Returns its textures: left, middle, right.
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

P.BRACKETS, P.Blend, P.Cap, P.Color, P.KINDS, P.SLAB = BRACKETS, Blend, Cap, Color, KINDS, SLAB
P.SLAB_TONE, P.STEEL, P.STEEL_TONE, P.STRIP_FROST = SLAB_TONE, STEEL, STEEL_TONE, STRIP_FROST
P.STRIP_GLASS, P.STRIP_STEEL, P.STRIP_STEEL_A, P.Sound = STRIP_GLASS, STRIP_STEEL, STRIP_STEEL_A, Sound
P.ToneBorder, P.ToneFill = ToneBorder, ToneFill
