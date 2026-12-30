-- Part of Shy.UI: font strings (UI.Text, UI.Words), money, times, fonts, unit ranks and levels, tooltips (UI.Tip, UI.Lines,
-- UI.Help), headers, building tall pages in pieces (UI.InTurns), and cutting text by letters (UI.Letters, UI.Cut,
-- UI.ShortName). UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, floor = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.floor
local KINDS, Kin = P.KINDS, P.Kin

-- Make every font string with UI.Text or UI.Words. Then it follows the theme's text effect and stays readable in any look.
--   UI.Text(parent, text, size, brand, color)   brand: true for the theme's title font, else the game's plain font
--   UI.Words(parent, font, color, opts)         font: a font object from UI.NameFont (names, numbers, any alphabet),
--                                               UI.TextFont (body text) or UI.TitleFont (follows the theme). Or a number:
--                                               the rounded font at that exact size, for Latin letters and digits only
--       opts.layer ("OVERLAY"), opts.justify ("LEFT"), opts.wrap (false for one line)
--       opts.world: for text over the world, a bar or the map instead of a panel. Give it an outlined font. It gets a thin
--                   shadow, no text effect, and no color unless you pass one
-- For text on a colored background, like a button, set the color with UI.FaceInk or UI.Letter.

-- Replaces SetText so coin icons line up with this string's digits. A price is often written before anyone knows which
-- string it's for. This has to wrap SetText before Theme's text effect does.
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
	if brand then Theme.Face(fs, size or UI.TYPE.title)
	elseif size then fs:SetFont((GameFontHighlight:GetFont()), size, "") end
	if not brand then Theme.Wear(fs) end   -- the text effect, which Theme.Face adds too
	Theme.Ink(fs, color or C.text)
	fs:SetText(text or "")
	fs:SetJustifyH("LEFT")
	return fs
end

-- The size of the game's cursor: UI.CursorPixels() in screen pixels (and the screen's height), UI.CursorSide() in UIParent
-- units. The numbered sizes are the values of the cursorSizePreferred setting. On automatic, it's `picked`, or `pickedLarge`
-- on screens at least `large` pixels high.
UI.CURSOR = { [0] = 32, 48, 64, 96, 128, picked = 32, pickedLarge = 48, large = 2000 }
function UI.CursorPixels()
	local c = UI.CURSOR
	local _, high = GetPhysicalScreenSize()
	return c[tonumber(C_CVar.GetCVar("cursorSizePreferred")) or -1] or (high >= c.large and c.pickedLarge or c.picked), high
end
function UI.CursorSide()
	local pixels, high = UI.CursorPixels()
	return pixels * UIParent:GetHeight() / high
end

local WORLD_SHADOW = 0.8   -- shadow offset for outlined text over the world. A full unit looks like a second outline
UI.WORLD_SHADOW = WORLD_SHADOW

-- UI.WordShade(parent): a soft dark texture to put behind text over the world. Place it yourself around the letters
-- (Theme.Capitals). Its edge fades over `fade` units, so extend it by half of that.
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
		UI.Follow(fs)
		Theme.Wear(fs)
	end
	-- After the font, because setting a font object also sets the color.
	if color or not opts.world then UI.Ink(fs, color or C.text) end
	return fs
end

-- Turns a typed price into copper: "1g 20s 5c", "1g20s", "1.5g". A bare number is copper. Nil for anything else.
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
	-- Anything left over, like the x in "1g 12x", makes it invalid.
	if rest:gsub("%d*%.?%d+[gsc]", "") ~= "" then return nil end
	return math.floor(copper + 0.5)
end

-- Text for how long ago a time() was: "just now", "40 min ago", "3 h ago", "2 days ago". Nil for nil.
function UI.Ago(at)
	if not at then return nil end
	local seconds = time() - at
	if seconds < 120 then return "just now" end
	if seconds < 3600 then return ("%d min ago"):format(math.floor(seconds / 60)) end
	if seconds < 2 * 86400 then return ("%d h ago"):format(math.floor(seconds / 3600)) end
	return ("%d days ago"):format(math.floor(seconds / 86400))
end

-- Text for a time left, rounded up. "" if it isn't a number. For times that may be secret, use UI.AuraTime.
--   UI.TimeLeft(seconds)          "45s", "40m", "2h", "3d", to fit on an icon. Like the game, it changes units at one and a
--                                 half: 90 seconds is "90s", 90 minutes is "90m"
--   UI.TimeLeft(seconds, true)    "45 s", "40 min", "1 h 59 min", "2 h", "1 d 4 h"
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

-- Money with coin icons.
--   short   drops silver and copper from 100 gold up
--   size    the text's size (12 if nil)
--   at      the font string it's for, if you have it (see UI.MoneyFit)
function UI.Money(copper, short, size, at)
	if short and copper >= 100 * COPPER_PER_GOLD then copper = copper - copper % COPPER_PER_GOLD end
	return UI.MoneyFit(C_CurrencyInfo.GetCoinTextureString(copper, size), at, size)
end

-- UI.MoneyFit(text, at, size): resizes the coin icons in a text to match its digits. at: the font string it's for. Without
-- one, it assumes our name font at `size` (12) and UIParent's scale. Text without coins comes back unchanged.
--
-- How the game draws an icon in text (measured):
--   - Its size is in twelfths of the text's size, so 12 is as tall as the font size. COIN.tall makes a coin as tall as a
--     capital.
--   - Its offset is in screen pixels, whatever the scale. Positive is up.
--   - It's centered on the line. In our Nunito fonts that's below the middle of the capitals, by COIN.lift of the size.
--   - The font string's line spacing raises it by the same amount.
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

-- The font for anything players write (names, guilds, chat), in any alphabet: the rounded font, with the game's for
-- Korean and Chinese. The game only switches files by alphabet, so the rounded font's file also has the Cyrillic, Greek,
-- Thai, symbols and emoji. Returns a cached font object.
--   fs:SetFontObject(UI.NameFont(13))
--   UI.NameFont(size, flags, files, look)   for other fonts: files = { roman = file, russian = file, ... }, and `look`, a
--                                           name of your own for that set of files (they're cached by it)
local NAME_FILES = { roman = Shy.FONT_ROUNDED, russian = Shy.FONT_ROUNDED }
local ASIAN_FILES = {
	korean = "Fonts\\2002.TTF",
	simplifiedchinese = "Fonts\\ARKai_T.ttf",
	traditionalchinese = "Fonts\\blei00d.TTF",
}
-- By font name. asked: the same by look, flags and size, so a repeat call builds no string.
local families = { asked = {} }

function UI.NameFont(size, flags, files, look)
	flags = flags or ""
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

-- UI.NumberFont(size, flags): for small text on icons (a time, a count, a key). Like UI.NameFont, with a number font for
-- Latin.
do
	local NUMBER_FILES = { roman = Shy.FONT_NUMBER, russian = Shy.FONT_ROUNDED }
	function UI.NumberFont(size, flags)
		return UI.NameFont(size, flags, NUMBER_FILES, "number")
	end
end

-- UI.TextFont(size, flags): for body text and chat. Heavier below size 16. Korean and Chinese use the fonts of Blizzard's
-- chat (NumberFont_Shadow_Med).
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

-- The theme's title font, for headers. It covers other alphabets too, so it's safe for the game's text.
--   UI.TitleFace(fs, 12)              sets it and follows theme changes. Use this one
--   UI.TitleFont(size, flags, key)    the font object for the theme's current font, which doesn't follow. Call UI.Follow(fs)
--                                     after setting it. key: another font from Theme.FONTS, for a sample
UI.TITLE_SIZE = UI.HEAD.piece.text   -- header text size on a HUD piece
local madeTitle = {}   -- title font object -> { size, flags }

-- How far to raise centered text of `size` so its capitals look centered: UI.TitleLift for the theme's font, UI.NameLift for
-- names and numbers. It corrects for where the font puts its capitals (`ink` in Theme.FONTS) and for the shadow, which makes
-- text look half a unit lower.
local NAME_INK, SHADOW_LIFT = -0.021, 0.5   -- Nunito ExtraBold: (1.011 - 0.714 / 2) / 1.364 - 0.5
function UI.TitleLift(size)
	return size * Theme.FontInk(size) + SHADOW_LIFT
end
function UI.NameLift(size)
	return size * NAME_INK + SHADOW_LIFT
end

Kin.titleFonts = {}   -- cache: font key -> size -> flags -> object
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
	local files, font = Theme.FontFiles(key, size)   -- some fonts swap to another one at small sizes
	object = UI.NameFont(size, flags, files, font == Theme.FONT and "title" or "title-" .. font)
	madeTitle[object] = madeTitle[object] or { size = size, flags = flags }
	byFlags[flags or ""] = object
	return object
end

-- Returns { size, flags } for a font object from UI.TitleFont, or nil for any other.
function UI.TitleFontMade(object)
	return object and madeTitle[object]
end

UI.TitleFace, UI.Follow, UI.Letter = Theme.Face, Theme.Follow, Theme.Letter

-- Text on bars, such as a damage meter's rows: outlined, unless the look sets a font for it (`rows`), which gets a shadow.
--   UI.BarFont(size) -> font object
--   UI.BarShadow(fs)     call after setting the font
function UI.BarFont(size)
	local rows = UI.LookSays("rows")
	if not (rows and rows.font) then return UI.NameFont(size, "OUTLINE") end
	local files, key = Theme.FontFiles(rows.font)
	return UI.NameFont(size, "", files, "bar-" .. key)
end
function UI.BarShadow(fs)
	local rows = UI.LookSays("rows")
	local on = rows and rows.font and true or false
	fs:SetShadowOffset(on and 1 or 0, on and -1 or 0)
	fs:SetShadowColor(0, 0, 0, on and 1 or 0)
end
UI.Centre = Theme.Centre   -- centers a number or letter by its visible shape

-- UI.TitleText(parent, text, size, color): the text of a header, such as a window's title or a tab. Use a size from UI.HEAD.
-- It follows the theme's font, and any title style a look adds (`title` in UI.LookKind).
do
	local titled = setmetatable({}, { __mode = "k" })   -- font string -> { size, color, kind = the look whose style it has }
	-- Returns the current look and its kind if it has a title style, else nil.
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
	-- Hidden titles wait until they're shown.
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

	-- Styles an existing font string like UI.TitleText, until UI.TitleRelease. Release doesn't restore its old font and color,
	-- so save those first.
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

-- The crest in front of a PvP-flagged player's name.
--   UI.PvPCrest(unit) -> "Alliance", "Horde", "FFA" (free for all), or nil: not a flagged player, or secret
--   UI.Crest(texture, crest, tall) -> width, height   sets the texture, or hides it for a nil crest
-- The art is square with the crest in the middle. shape: the crest's width divided by its height.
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

-- Returns "boss", "rareelite", "elite", "rare", or nil (none, or secret).
function UI.UnitRank(unit)
	local boss = UnitIsBossMob(unit)
	if not issecretvalue(boss) and boss then return "boss" end
	local kind = UnitClassification(unit)
	if issecretvalue(kind) then return nil end
	if kind == "worldboss" then return "boss" end
	if kind == "rareelite" or kind == "elite" or kind == "rare" then return kind end
	return nil
end

-- The level tab on tooltips and nameplates: a dark shade of a color, lighter at the top, with a mark for the unit's rank.
--   deep    how dark (Theme.Deep)
--   lift    how much brighter the top is
--   marks   each rank's cell in the glyph sheet: 0 skull, 1 star, 2 shield, 3 wings
UI.LEVEL_TAB = { deep = 95, lift = 1.4, gold = Theme.CLASSIFICATION.elite, silver = Theme.CLASSIFICATION.rare,
	glyphs = Shy.MEDIA .. "RankGlyphs", marks = { boss = 0, rare = 1, elite = 3, rareelite = 3 } }

-- Paints the tab's texture and returns the dark color it used. A nil or secret color becomes gold.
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

-- Shows a rank's mark on a texture that uses UI.LEVEL_TAB.glyphs, or hides it for nil. Returns its cell, or nil.
function UI.LevelTabMark(t, rank)
	local tab = UI.LEVEL_TAB
	local mark = rank and tab.marks[rank] or nil
	t:SetShown(mark ~= nil)
	if mark then
		t:SetTexCoord(mark / 4, (mark + 1) / 4, 0, 1)
		UI.Tint(t, Theme.CLASSIFICATION[rank] or Theme.CLASSIFICATION.elite)   -- bosses have no color there
	end
	return mark
end

-- Cuts the tab's two left corners at 45 degrees so it doesn't cover the frame's corner art. cut: the length along each side
-- (from UI.LookCut), 0 for none. Safe to call again with another cut.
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

-- Whether a unit is dead, or with `ghost`, dead or a ghost. UnitIsDead is also true for a hunter's Feign Death, and
-- UnitIsFeignDeath only knows about your group. So another player only counts as dead at zero health. False when any of it
-- is secret.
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

-- The dragon around the portrait of an elite, rare or boss. rank: from UI.UnitRank. size: the portrait's diameter.
-- Returns { file, span }, or nil without a rank. Center the art on the portrait, span by span. The table is cached: don't
-- change it.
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

-- Tooltips for our text. Hover.lua explains `opts`. For items, spells and units, use GameTooltip.
--   UI.Tip(owner, "Sort", "Puts the cheapest things first.")
--   local lines = UI.Lines(); lines:AddLine(name); lines:AddDoubleLine("Sold", "12"); UI.Tip(owner, lines)
--   UI.TipHide(owner, now)         now: skip the short delay
--   UI.Help(frame, title, text)    shows it whenever the mouse is on the frame. title and text can be functions
function UI.Tip(owner, title, text, opts)
	if type(title) == "table" then return Shy.Hover.ShowLines(owner, title, text) end
	return Shy.Hover.Tip(owner, title, text, opts)
end

function UI.TipHide(owner, now)
	Shy.Hover.Hide(owner, now)
end

-- The anchor for a tooltip next to a window, level with `piece`, so it doesn't cover the window.
--   Shy.Hover.Show(piece, content, { at = UI.Beside(window, piece) })
--   opts.side    "LEFT" or "RIGHT" (default). It goes to the other side if the screen has no room
--   opts.room    the tooltip's width (280)
--   opts.reach   how far things like side tabs stick out past the window's right edge
--   opts.tip     the tooltip frame, if its scale isn't UIParent's
--   opts.up      line up the bottom edges instead of the top, for a piece at the window's bottom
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

-- Puts GameTooltip beside a row, card or slot, and returns it. Top edges level, on the right, or on the left if there's no
-- room. However tall it gets, it never covers what you point at.
--   UI.GameTipAt(row, row.icon):SetItemByID(id)
--   icon   if it's inside `piece`, the tooltip clears the whole piece. If it's somewhere else, like the bag slot of a list
--          row, the tooltip goes beside the icon
local GAME_TIP_ROOM, GAME_TIP_GAP = 300, 4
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

-- Under a heading there's a short accent line (the stub), and then a thin rule. Looks without accent lines hide the stub, so
-- the rule starts where the stub would.
local STUBS = setmetatable({}, { __mode = "k" })
local function AfterStub(rule, stub)
	stub = stub or STUBS[rule]
	STUBS[rule] = stub
	rule:SetPoint("LEFT", stub, UI.LookSays("accentLines") == false and "LEFT" or "RIGHT", 0, 0)
end
-- UI.HeadInk(fs, kind, ink): colors a heading and follows the look. kind: "lead" (a page's) or "header" (a section's). A look
-- can name one of the game's fonts for each kind (`heads`) and that font's color is used. Otherwise it's `ink`.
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

-- A section's heading.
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

-- A page's heading: a title, or a question the page asks, with one sentence below it.
--   local lead = UI.Lead(parent, width, large)   large: a larger title, without the line under it
--   lead:Set(ask, sentence, must)   must: the sentence matters, so a brief heading shows it instead of `ask`
--   lead:Brief(on)                  for short windows: one line, UI.LEAD_BRIEF high
--   UI.LeadTall(width)              its height. Below LEAD_WIDE there's always room for a second line, so the page under
--                                   it never moves
UI.LEAD_H, UI.LEAD_LINE, UI.LEAD_WIDE, UI.LEAD_BRIEF = 44, 15, 700, 30

function UI.LeadTall(width)
	return UI.LEAD_H + (width < UI.LEAD_WIDE and UI.LEAD_LINE or 0)
end

function UI.Lead(parent, width, large)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, UI.LeadTall(width))
	local under = large and 7 or 12
	f.ask = UI.Text(f, "", large and UI.TYPE.page or UI.TYPE.card, true, C.head)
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
	accent:SetShown(not large)
	rule:SetShown(not large)
	f.words = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	f.words:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -under)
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
			f.words:SetPoint("TOPLEFT", f.ask, "BOTTOMLEFT", 0, -under)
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

-- UI.InTurns(f, pieces, at, grew) -> turns: builds a tall section of a /shy page piece by piece, top down, to avoid a freeze.
-- Pieces in view are built right away. The rest are built over the next frames (Shy.HubWarm). Until then, f's height uses
-- the guessed heights.
--   pieces[i]   { h = the guessed height, make = function(y, later) -> the real height }. y: distance from f's top. later:
--               it's being built after f was, so if f was already painted (f.readAt) it has to paint itself
--   at          { page = , gap = }: the page, and the space above f. page.shyDown is how far down the sections so far reach.
--               Nil builds everything now
--   grew()      called when a later piece changed f's height
-- Returned: turns.done, turns.y (the height built so far), turns.sight (the height that was in view), and turns:Rest(),
-- which builds the rest now. page.shyTurns lists the turns of all sections.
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
	-- Builds the next pieces: all of them, or those in view. With `stop` (a debugprofilestop time), also at least one, and more
	-- until then. Returns whether f's height changed.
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

-- Like #text and text:sub, but in letters instead of bytes, for names in any alphabet.
--   UI.Letters(text) -> count
--   UI.Cut(text, first, last)
--   UI.ShortName(name, limit)      shortens a name over `limit` letters. Of several words, only the last is kept, after the
--                                  initials of the others: "Lieutenant General Andorov" -> "LG. Andorov". The limit then
--                                  counts for the last word only. A single word is cut
do
	-- Returns the length in bytes of the letter at this byte (UTF-8), or nil past the end.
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

-- Scales one line of text down until it fits `room` units, but not below `least` (default UI.FIT_LEAST). Text that still
-- doesn't fit is cut by the string's width. Uses the text scale, so the font and later theme changes are unaffected. Call
-- it after setting the text or the room. Secret text can't be measured and keeps its full size.
UI.FIT_LEAST = 0.8
function UI.FitWords(fs, room, least)
	fs:SetTextScale(1)
	local width = fs:GetUnboundedStringWidth()
	if issecretvalue(width) or room <= 0 or width <= room then return end
	fs:SetTextScale(math.max(least or UI.FIT_LEAST, room / width))
end

P.AttachHelp, P.IsEnabled, P.SetDimmed = AttachHelp, IsEnabled, SetDimmed
