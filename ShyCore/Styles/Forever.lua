-- The Forever unit styles (Theme.AddStyle): unit frames and nameplates drawn like this client's.
-- The art is this client's, by atlas name. Sizes and offsets are from its frame files and what its Lua changes when a
-- frame shows, at the game's default settings.

local Theme = Shy.Theme
local retail = Theme and Theme.NamedStyle and Theme.NamedStyle("frames", "retail")
if not retail then return end

-- Art by atlas name: { file, left, right, top, bottom, width, height }, as the client answers it now. It answers with
-- the double-size file on large screens, so the cache is emptied when that can change.
local known = {}
local function Art(atlas)
	local a = known[atlas]
	if a == nil then
		local info = C_Texture.GetAtlasInfo(atlas)
		a = info and { info.file or info.filename, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord,
			info.width, info.height } or false
		known[atlas] = a
	end
	return a or nil
end
local watch = CreateFrame("Frame")
watch:RegisterEvent("DISPLAY_SIZE_CHANGED")
watch:RegisterEvent("UI_SCALE_CHANGED")
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:SetScript("OnEvent", function() wipe(known) end)

-- Unit frames. Offsets are from the frame's top left, and y goes down. The fields are explained at L.GAME_ART in
-- ShyFrames' Layout.lua, whose own measures are this client's. This adds what the client's frames also have: the level
-- circle at its place, the dragons, and the places of the marks.
local UF = "UI-HUD-UnitFrame-"
local LEADER, GUIDE = UF .. "Player-Group-LeaderIcon", UF .. "Player-Group-GuideIcon"
local function Crown(x, y) return { x, y, 16, 16, atlas = LEADER, guide = GUIDE } end
local function Circle(x)
	return { x = x, y = 73.5, size = 14, drop = 0.5, own = { 1, 1, 1 }, calm = { 1, 0.82, 0 }, skull = UF .. "Target-HighLevelTarget_Icon" }
end

-- The party frame has the art of your pet's, and the marks and the member's pet of the Retail style.
local squad = retail.over.GAME_ART.RetailParty
local party = { atlas = "Party", frame = { 122, 53 }, box = { 5, 5, 112, 41 },
	health = { 47, 70, y = 20, h = 10, show = { 0.5, 1, 2, 0.5 }, mask = { UF .. "Party-PortraitOn-Bar-Health-Mask", -30, 3 } },
	power = { 44, 74, y = 31, h = 7, show = { 3.5, 1.5, 3, 0.5 }, mask = { UF .. "Party-PortraitOn-Bar-Mana-Mask", -28, 5 } },
	name = { x = 48, w = 55, y = 7, h = 12, v = "MIDDLE", justify = "LEFT" },
	portrait = squad.portrait,
	flash = { UF .. "Party-PortraitOn-InCombat", 1, 1 },
	role = { 103, 7, 12 },
	marks = squad.marks, pvp = squad.pvp, gone = squad.gone, pet = squad.pet }

local RARE = { atlas = UF .. "Target-PortraitOn-Boss-Rare-Silver-Winged", right = 8, top = -7, frame = "Target-Rare" }
local TEXT = { texts = { health = { size = 10 }, power = { size = 10 } } }
Theme.AddStyle("frames", "forever", {
	-- Only the crowns: the frames look up the style's `art` before they change those. Everything else is set by name.
	art = setmetatable({}, { __index = function(_, atlas)
		return (atlas == LEADER or atlas == GUIDE) and Art(atlas) or nil
	end }),
	parts = retail.parts,
	over = {
		GAME_FRAMES = { party = "ForeverParty" },
		GAME_SHAPES = { squad = "ForeverParty" },
		-- Your target's target has its portrait on the left, like your pet.
		UNITS = { targettarget = { mirrored = false } },
		-- The client's names: its font in gold, with a shadow and no outline.
		NAMES = { flags = "", object = "GameFontNormalSmall", ink = { 1, 0.82, 0 } },
		-- The numbers are in the client's font too, and can be a little taller than the mana bar, as in the client.
		NUMBERS = { align = "center", room = 1.3, file = "Fonts\\FRIZQT__.TTF" },
		GAME_ROWS = { squad = { band = { 2, 12 }, health = { 15, 10 }, power = { 26, 7 }, art = 41 } },
		-- A party cell is as large as its art. CELL_ROOM is the space every screen layout reserves for one, so changing to
		-- this style moves nothing else.
		CELL = { squad = { 112, 41 } },
		CELL_ROOM = retail.over.CELL_ROOM,
		ICONS_ACROSS = retail.over.ICONS_ACROSS,
		LAYOUTS = { main = TEXT, small = TEXT, squad = retail.over.LAYOUTS.squad },
		GAME_ART = {
			-- plaque: false puts a name in a separate box, a little under the band's middle, as the client does.
			Player = { circle = Circle(32.5), plaque = false, marks = { leader = Crown(86, 10) } },
			TargetofTarget = { plaque = false },
			ToT = { plaque = false },
			-- right, top: the dragon's top right corner, from the frame's. `frame`: other art for the frame itself.
			Target = { circle = Circle(199.5), plaque = false, marks = { leader = Crown(131, 8), raidTarget = { 164, 6, 26, 26 } },
				ranks = {
					boss = { atlas = UF .. "Target-PortraitOn-Boss-Gold-Winged", right = 11, top = -4 },
					elite = { atlas = UF .. "Target-PortraitOn-Boss-Gold", right = 0, top = 1 },
					rareelite = RARE, rare = RARE,
				} },
			ForeverParty = party,
		},
	},
})

-- Nameplates, at the client's default size and style (Small, Thin). It draws them at a scale of 0.75 across and 0.8
-- down, so its bar of 129.5 by 13 is 97.1 by 10.4 here.
local BAR, GROUND, RIM, VEIL = "UI-HUD-CoolDownManager-Bar", "UI-HUD-CoolDownManager-Bar-BG", "UI-HUD-CoolDownManager-Selected-yellow",
	"ui-hud-nameplates-deselected-overlay"
local LEVEL, LEVEL_RIM, SKULL = "ui-hud-nameplates-levelindicator", "ui-hud-nameplates-levelindicator-rectangle-selected",
	"ui-hud-nameplates-levelindicator-skull"
-- The cast bar's pieces, in order: the background, the fills for a cast, a channel, a cast you can't interrupt and an
-- interrupted one, the spark at the fill's end, the shield and the glow.
local CAST = { "UI-CastingBar-Background", "UI-CastingBar-Filling-Standard", "UI-CastingBar-Filling-Channel",
	"UI-CastingBar-Uninterruptable", "UI-CastingBar-Interrupted", "UI-CastingBar-Pip", "nameplates-InterruptShield",
	"UI-CastingBar-Full-Glow-Standard" }
-- x, y and x2, y2: offsets from the bar's top left and bottom right. middle: false leaves the art's middle out.
-- past: both are from the bar's right end instead.
-- real: the art keeps the plate's scale. Without it, one unit of the art is a whole number of pixels.
local function Piece(atlas, slice, x, y, x2, y2, middle, past)
	return { atlas = atlas, slice = slice, at = { x, y, x2, y2 }, middle = middle, past = past, real = true }
end
local function HoldPlates()
	for _, list in ipairs({ { GROUND, RIM, VEIL, LEVEL, LEVEL_RIM, SKULL }, CAST }) do
		for _, atlas in ipairs(list) do
			local a = Art(atlas)
			if a then Shy.Load.Art(a[1]) end
		end
	end
end
local plates = Theme.NamedStyle("plates", "retail")
Theme.AddStyle("plates", "forever", {
	art = setmetatable({}, { __index = function(_, atlas) return Art(atlas) end }),
	Hold = HoldPlates,
	-- target "none": the border is all that marks your target.
	parts = plates.parts,
	over = {
		ART = { fill = BAR, tall = 10.4,
			ground = Piece(GROUND, { 121, 7, 10, 11 }, -2, 3, 6, -6),
			rim = Piece(RIM, { 8, 7, 8, 7 }, -5, 5, 6, -4, false),
			veil = Piece(VEIL, { 5, 5, 5, 5 }, 0, 1, 0, -1) },
		-- The name is above the bar, centered over the bar and the level box together. The client's is 2.6 lower, where it
		-- covers the border around your target.
		-- over: letters that reach below the line are drawn over the border.
		NAME_AT = { "BOTTOM", "TOP", 13.7, 2.2, over = true },
		NAME_SIZE = 11, NAME_GAP = 0, HEALTH_TEXT = 11, TEXT_INSET = 4,
		-- The bar's 97.1 and the frame's edge.
		WIDTH = 101.1,
		-- GROW: your target's nameplate gets bigger. SMALL: the client makes no kind of mob smaller by default.
		GROW = true, SMALL = false, LEVEL = true,
		-- x: from the bar's right end to the middle of the box. art, rim: the box, and what is around it on your target.
		LEVEL_BOX = { x = 16.2, y = 0.5, size = 8, out = 27.4, calm = { 1, 0.82, 0 },
			art = Piece(LEVEL, { 6, 6, 5, 5 }, 5, 3, 27.4, -2, nil, true),
			rim = Piece(LEVEL_RIM, { 7, 7, 7, 7 }, 2, 6, 30.4, -6, false, true),
			skull = { atlas = SKULL, size = 12.8 } },
		-- Left of the plate: the raid mark, or without one the rank's icon.
		BESIDE = { mark = 22, seal = 0.8, gap = 0, rank = 16, ranks = {
			elite = "nameplates-icon-elite-gold", boss = "nameplates-icon-elite-gold",
			rareelite = "nameplates-icon-elite-silver", rare = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" } },
		COLORS = plates.over.COLORS,
		-- The bar looks the same under the mouse.
		STATE = plates.over.STATE,
		AGGRO = plates.over.AGGRO,
		-- inset: the cast bar ends where the level box does.
		CAST_ROW = { gap = 1.6, bar = 4.8, icon = 8, shield = { 8, 9.6 }, text = 8, words = 2, aim = { 2, 4 }, inset = { 0, 27.4 },
			ground = { art = { atlas = CAST[1] }, inset = 1 },
			fills = { cast = { fill = CAST[2] }, channel = { fill = CAST[3] }, locked = { fill = CAST[4] }, stopped = { atlas = CAST[5] } },
			spark = { art = { atlas = CAST[6] }, wide = 4, over = 8 },
			badge = { atlas = CAST[7] },
			-- The client shows this glow on a finished cast. We show it on a cast you can interrupt.
			glow = { atlas = CAST[8], at = { -2, 2, 2, -2 } } },
		-- No seconds on the cast bar, unless you turn them on.
		CAST_TIME = false,
		-- Debuff icons, the client's 25 at a scale of 0.75, starting at the bar's left end.
		AURA_ROW = { size = 18.75, left = true },
		AURA_RISE = 0,
	},
})
