-- Shy.UI's words: UI.Text and UI.Words, money, fonts and faces, unit names and ranks, hovers (UI.Tip,
-- UI.Lines, UI.Help), headers and leads, and text counted in letters (UI.Letters, UI.Cut, UI.ShortName).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, floor = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.floor
local KINDS, Kin = P.KINDS, P.Kin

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

-- Time left, never less than there is: a 2 hour buff reads "2h" until it is down to 90 minutes. Each unit is kept to
-- half again its range, as the game keeps it (90 seconds is "90s", 90 minutes "90m"), and every unit rounds up. The
-- aura buttons' own formatter (UI.AuraTime) keeps the same rules, for times that may be secret.
--   UI.TimeLeft(seconds)          "45s", "40m", "2h", "3d": fits on an icon. "" for none
--   UI.TimeLeft(seconds, true)    "45 s", "40 min", "1 h 59 min", "2 h", "1 d 4 h": for words on a card
UI.TIME_LEFT = { min = 1 + 1.5 * 60, hour = 1 + 1.5 * 3600, day = 1 + 1.5 * 86400 }
function UI.TimeLeft(seconds, long)
	if type(seconds) ~= "number" or seconds ~= seconds then return "" end
	seconds = math.max(0, seconds)
	if long then
		local s = math.ceil(seconds)
		if s < 60 then return ("%d s"):format(s) end
		local m = math.ceil(seconds / 60)
		if m < 60 then return ("%d min"):format(m) end
		if m < 1440 then
			local h, rest = math.floor(m / 60), m % 60
			return rest == 0 and ("%d h"):format(h) or ("%d h %d min"):format(h, rest)
		end
		local h = math.ceil(seconds / 3600)
		local d, rest = math.floor(h / 24), h % 24
		return rest == 0 and ("%d d"):format(d) or ("%d d %d h"):format(d, rest)
	end
	local at = UI.TIME_LEFT
	if seconds >= at.day then return ("%dd"):format(math.ceil(seconds / 86400)) end
	if seconds >= at.hour then return ("%dh"):format(math.ceil(seconds / 3600)) end
	if seconds >= at.min then return ("%dm"):format(math.ceil(seconds / 60)) end
	return ("%ds"):format(math.ceil(seconds))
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

-- A rule after a heading's accent stub: from the stub's end, or from its start in a look that shows no accent lines,
-- so the rule starts under the words. Laid again as the look changes.
local STUBS = setmetatable({}, { __mode = "k" })
local function AfterStub(rule, stub)
	stub = stub or STUBS[rule]
	STUBS[rule] = stub
	rule:SetPoint("LEFT", stub, UI.LookSays("accentLines") == false and "LEFT" or "RIGHT", 0, 0)
end
-- A heading's ink: the theme's, or the color of the game's font a look names for that kind of heading (its `heads`).
-- Worn again as the look changes.
--   UI.HeadInk(fs, kind, ink)   kind: "lead" (a page's title) or "header" (a section's). ink: the theme's for it
local HEADS = setmetatable({}, { __mode = "k" })
local function HeadInk(fs)
	local of = HEADS[fs]
	local heads = UI.LookSays("heads")
	local font = heads and heads[of.kind] and _G[heads[of.kind]]
	if font then return Theme.Ink(fs, font:GetTextColor()) end
	Theme.Ink(fs, of.ink)
end
function UI.HeadInk(fs, kind, ink)
	HEADS[fs] = { kind = kind, ink = ink or C.head }
	HeadInk(fs)
end
Shy:On("SHY_THEME", function()
	for rule in pairs(STUBS) do AfterStub(rule) end
	for fs in pairs(HEADS) do HeadInk(fs) end
end)

function UI.Header(parent, text, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width or 260, 22)
	local fs = UI.Text(f, text, UI.TYPE.lead, true, C.head)
	UI.HeadInk(fs, "header")
	fs:SetPoint("TOPLEFT")
	local accent = UI.HeadLine(f)
	accent:SetWidth(36)
	accent:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	AfterStub(rule, accent)
	rule:SetPoint("RIGHT", f, "RIGHT")
	return f
end

-- A page's heading, the same over every page of a window: what the page asks or is, in the theme's font over
-- a stub of the accent and a rule, and one quiet sentence under it.
--   local lead = UI.Lead(parent, width)   lead:Set(ask, sentence)
--   UI.LeadTall(width): its height, down to the page. On a page narrower than LEAD_WIDE the sentence may take two
--   lines, and has the room for both whatever it says: the page under it never moves.
--   lead:Brief(on): in a short window, what the page asks alone (UI.LEAD_BRIEF tall). lead:Set(ask, sentence, true):
--   the sentence must be read, so a brief one shows it in place of the ask.
UI.LEAD_H, UI.LEAD_LINE, UI.LEAD_WIDE, UI.LEAD_BRIEF = 44, 15, 700, 30

function UI.LeadTall(width)
	return UI.LEAD_H + (width < UI.LEAD_WIDE and UI.LEAD_LINE or 0)
end

function UI.Lead(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, UI.LeadTall(width))
	f.ask = UI.Text(f, "", UI.TYPE.card, true, C.head)
	UI.HeadInk(f.ask, "lead")
	f.ask:SetPoint("TOPLEFT")
	local accent = B.CreateLine(f, 36, 2, 12, true)
	accent:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -3)
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	AfterStub(rule, accent)
	rule:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	rule:SetPoint("TOP", accent, "TOP", 0, 0)
	f.rule = rule
	f.words = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	f.words:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -12)
	f.words:SetWidth(width)
	local narrow = width < UI.LEAD_WIDE
	f.words:SetWordWrap(narrow)
	f.words:SetMaxLines(narrow and 2 or 1)
	local vital, brief = false, false
	local function Stand()
		f.ask:SetShown(not (brief and vital))
		f.words:SetShown(vital or not brief)
		f.words:ClearAllPoints()
		if brief then
			f.words:SetPoint("LEFT", f.ask, "LEFT")
		else
			f.words:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -12)
		end
	end
	function f:Set(ask, words, must)
		self.ask:SetText(ask or "")
		self.words:SetText(words or "")
		if vital ~= (must and true or false) then
			vital = not vital
			Stand()
		end
	end
	function f:Brief(on)
		if brief == on then return end
		brief = on
		self:SetHeight(on and UI.LEAD_BRIEF or UI.LeadTall(width))
		Stand()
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
		local down = (page.shyDown or page.leadTall or 0) + (at.gap or 0)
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
			if not later and Shy.HubTurn then Shy.HubTurn() end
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

-- (For the parts after this one.)
P.AttachHelp, P.IsEnabled, P.SetDimmed = AttachHelp, IsEnabled, SetDimmed
