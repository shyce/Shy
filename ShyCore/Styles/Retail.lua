-- The Retail unit styles (Theme.AddStyle): unit frames and nameplates as in the modern game (retail WoW).
-- The art comes from Shy.RetailArt, by file and rect. Atlas names would show this client's version of it.
-- Sizes and offsets are the modern game's, from its frame files and what its Lua changes when a frame shows.

local Theme, data = Shy.Theme, Shy.RetailArt
if not (Theme and Theme.AddStyle and data) then return end

-- Each piece is { file, left, right, top, bottom, width, height }. `twice` has the double-size art, for pieces that
-- have it.
local once, twice = {}, {}
for atlas, a in pairs(data.art) do
	once[atlas] = { a[3], a[6] / a[4], a[7] / a[4], a[8] / a[5], a[9] / a[5], a[1], a[2] }
	if a[10] then twice[atlas] = { a[10], a[13] / a[11], a[14] / a[11], a[15] / a[12], a[16] / a[12], a[1], a[2] } end
end

-- Returns true if the game uses its double-size art now. No API says so, but GetAtlasInfo then returns the larger file.
local large
local function Large()
	if large == nil then
		local info = C_Texture.GetAtlasInfo(data.twice.atlas)
		large = info ~= nil and info.file == data.twice.file
	end
	return large
end
local watch = CreateFrame("Frame")
watch:RegisterEvent("DISPLAY_SIZE_CHANGED")
watch:RegisterEvent("UI_SCALE_CHANGED")
watch:RegisterEvent("PLAYER_ENTERING_WORLD")
watch:SetScript("OnEvent", function() large = nil end)

-- Art by atlas name, at the size the game uses now.
local art = setmetatable({}, { __index = function(_, atlas)
	return Large() and twice[atlas] or once[atlas]
end })

-- Loads the styles' files at the size in use, once, so nothing shows with parts missing. Masks need their wrap mode.
local MASK_WRAP = "CLAMPTOBLACKADDITIVE"
local held = {}
local function Hold()
	local size = Large() and 2 or 1
	if held[size] then return end
	held[size] = true
	for atlas in pairs(once) do
		local a = art[atlas]
		Shy.Load.Art(a[1], atlas:lower():find("mask", 1, true) and MASK_WRAP or nil)
	end
end

local Retail = { once = once, twice = twice, slice = data.slice, Large = Large, Hold = Hold }
Shy.Retail = Retail

-- Unit frames. Offsets are from the frame's top left, and y goes down. The fields are explained at L.GAME_ART in
-- ShyFrames' Layout.lua.
local UF = "UI-HUD-UnitFrame-"
local PARTY_HEALTH, PARTY_MANA = UF .. "Party-PortraitOn-Bar-Health-Mask", UF .. "Party-PortraitOn-Bar-Mana-Mask"
-- The frames of your pet and your target's target have the same art.
local function Small(name)
	return { atlas = "TargetofTarget", frame = { 120, 49 }, box = { 5, 3, 111, 39.5 },
		health = { 44, 70, y = 17, h = 10, mask = { PARTY_HEALTH, -29, 3 } },
		power = { 40, 74, y = 28, h = 7, mask = { PARTY_MANA, -27, 4 } },
		name = name,
		portrait = { 5, 5, 37, "CircleMask" } }
end
local pet = Small({ x = 44, w = 68, y = 5, h = 10, v = "BOTTOM", justify = "LEFT" })
pet.flash = { UF .. "TargetofTarget-PortraitOn-InCombat", 1, 0 }
pet.status = { UF .. "TargetofTarget-PortraitOn-Status", 0, -1, add = true }
-- The faction badges. x, y: in the frame's units. scale: over their normal size.
local function Badges(point, x, y, scale)
	return { ffa = UF .. "Player-PVP-FFAIcon", Horde = UF .. "Player-PVP-HordeIcon", Alliance = UF .. "Player-PVP-AllianceIcon",
		scale = scale or 1, point = point, x = x, y = y }
end
-- The leader's crown at x, y, with the guide's icon for a group the finder made.
local function Crown(x, y)
	return { x, y, 16, 16, atlas = UF .. "Player-Group-LeaderIcon", guide = UF .. "Player-Group-GuideIcon" }
end
-- ShyBuffs' icon row covers the modern place, so with it the crown is on the portrait's corner.
local PartyCrown = Crown(42, -10)
PartyCrown.beside = { 1, 5 }
-- The modern party frame is 120 wide, with its art 1 off center. Here it's 122, which centers the art. The badge's
-- (24, -68) is there in the badge's units, at a scale of 0.6. The modern game doesn't show the raid mark, the master
-- looter and the voice icon on this frame, so their places are ours.
local party = { atlas = "Party", frame = { 122, 53 }, box = { 6, 5, 111, 39.5 },
	health = { 45, 70, y = 19, h = 10, mask = { PARTY_HEALTH, -29, 3 } },
	power = { 41, 74, y = 30, h = 7, mask = { PARTY_MANA, -27, 4 } },
	name = { x = 46, w = 57, y = 6, h = 12, v = "MIDDLE", justify = "LEFT" },
	portrait = { 7, 6, 37, "CircleMask" },
	flash = { UF .. "Party-PortraitOn-InCombat", 1, 2 },
	role = { 103, 5, 12 },
	marks = {
		leader = PartyCrown,
		readyCheck = { 7.5, 8.5, 36, 36 },
		raidTarget = { 20, 5, 14, 14 }, masterLooter = { 31, 31, 12, 12 }, voice = { 121, 12, 16, 16 },
	},
	pvp = Badges("CENTER", 14.4, 40.8, 0.6),
	gone = { "Interface\\CharacterFrame\\Disconnect-Icon", -7, -4.5, 64 },
	-- A party member's pet has the same art and health bar at half size.
	pet = { 23, 43, 64, 23, reach = 21.75,
		art = { UF .. "Party-PortraitOn", 0, 0.5, 0.5 },
		flash = { UF .. "Party-PortraitOn-InCombat", 0, 0.5, 0.5 },
		portrait = { 3, 3, 18, "CircleMask" },
		health = { 21.5, 9, 35.5, 5, fill = UF .. "Party-PortraitOn-Bar-Health" } } }

Theme.AddStyle("frames", "retail", {
	art = art,
	Hold = Hold,
	parts = { border = "game", fill = "game", ["portrait.style"] = "blizzard", ["portrait.pair"] = "face",
		["portrait.small"] = "face", ["portrait.party"] = "face" },
	over = {
		GAME_FRAMES = { player = "RetailPlayer", target = "RetailTarget", focus = "RetailTarget", pet = "RetailPet",
			targettarget = "RetailToT", party = "RetailParty", boss = "RetailTarget" },
		GAME_SHAPES = { main = "RetailPlayer", target = "RetailTarget", small = "RetailPet", squad = "RetailParty" },
		-- Your target's target has its portrait on the left, like your pet.
		UNITS = { targettarget = { mirrored = false } },
		HEIGHTS = { game = 63 },
		GAME_ROWS = {
			main = { band = { 9.5, 12 }, health = { 23.5, 19 }, power = { 43.5, 10 }, druid = { 54.5, 4 }, art = 63 },
			small = { band = { 2, 10 }, health = { 14, 10 }, power = { 25, 7 }, art = 39.5 },
			squad = { band = { 1, 12 }, health = { 14, 10 }, power = { 25, 7 }, art = 39.5 },
		},
		-- A party cell is as large as its art. CELL_ROOM is the space every screen layout reserves for one, so changing to
		-- this style moves nothing else.
		CELL = { squad = { 111, 39.5 } },
		CELL_ROOM = { squad = { 150, 50 } },
		ICONS_ACROSS = { squad = true },
		LAYOUTS = { squad = { marks = {
			{ id = "leader", location = "edge_top_left", position = 29, size = 1 },
			{ id = "raidTarget", location = "edge_top_left", position = 3, size = 1 },
			{ id = "masterLooter", location = "edge_top_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "center", position = 5, size = 1 },
			{ id = "voice", location = "edge_top_right", position = 28, size = 0.9 },
		} } },
		GAME_BAND = { right = 75, top = 25 },
		GAME_ART = {
			RetailPlayer = { atlas = "Player", frame = { 232, 100 }, box = { 22, 17.5, 189, 63 }, round = true,
				health = { 85, 124, y = 41, h = 19, mask = { UF .. "Player-PortraitOn-Bar-Health-Mask", -2, 6, h = 31 } },
				power = { 85, 124, y = 61, h = 10, mask = { UF .. "Player-PortraitOn-Bar-Mana-Mask", -2, 2 } },
				name = { x = 88, w = 96, y = 27, h = 12, v = "MIDDLE", justify = "LEFT" },
				levelText = { point = "TOPRIGHT", x = 207.5, y = 28, size = 12 },
				portrait = { 24, 19, 60, UF .. "Player-Portrait-Mask" },
				corner = { UF .. "Player-PortraitOn-CornerEmbellishment", 58.5, 53.5 },
				flash = { UF .. "Player-PortraitOn-InCombat", center = { -1.5, 1 } },
				status = { UF .. "Player-PortraitOn-Status", 18, 14 },
				marks = { leader = Crown(86, 10) } },
			-- The modern game anchors these to each other and to the colored band (GAME_BAND), from the right. Here every
			-- offset is worked out from the top left.
			RetailTarget = { atlas = "Target", frame = { 232, 100 }, box = { 21.5, 18, 186, 60 }, round = true, band = true,
				health = { 23, 126, y = 40, h = 20, mask = { UF .. "Target-PortraitOn-Bar-Health-Mask", -1, 6 } },
				power = { 23, 134, y = 61, h = 10, mask = { UF .. "Target-PortraitOn-Bar-Mana-Mask", -61, 3 } },
				name = { x = 51, w = 90, y = 26, h = 12, v = "MIDDLE", justify = "LEFT" },
				levelText = { point = "TOPLEFT", x = 24, y = 27, size = 12 },
				portrait = { 148, 19, 58, "CircleMask", inset = { 0, 1, 1, 0 } },
				flash = { UF .. "Target-PortraitOn-InCombat", center = { 0, 2 } },
				marks = { leader = Crown(131, 8), raidTarget = { 164, 6, 26, 26 } } },
			RetailPet = pet,
			RetailToT = Small({ x = 44, w = 68, y = 5, h = 10, v = "MIDDLE", justify = "LEFT" }),
			RetailParty = party,
		},
	},
})

-- Nameplates, at the modern game's Small size. The bar there is 206 wide at a scale of 0.75 and 20 high at 0.8, which
-- is 154.5 by 16 here. It has a background (`ground`), a border around your target's (`rim`) and one over the others
-- (`veil`), all cut from the modern files. The fill is this client's atlas, because its art is the same.
-- A nameplate picks a piece's art by the nameplate's size on screen: the normal one by its name, the double-size one by its
-- name and DENSE (`dense`, nil if there is none).
local DENSE = "@2"
local plateArt = setmetatable({}, { __index = function(_, atlas)
	if atlas:sub(-#DENSE) == DENSE then return twice[atlas:sub(1, -#DENSE - 1)] end
	return once[atlas]
end })
local PIECES = { "UI-HUD-CoolDownManager-Bar-BG", "UI-HUD-Nameplates-Selected", "ui-hud-nameplates-deselected-overlay" }
-- x, y and x2, y2: offsets from the bar's top left and bottom right. middle: false leaves the art's middle out.
local function Piece(atlas, x, y, x2, y2, middle)
	return { atlas = atlas, dense = twice[atlas] and atlas .. DENSE or nil, slice = data.slice[atlas], at = { x, y, x2, y2 },
		middle = middle }
end
-- The cast bar's pieces, in order: the background, the fills for a cast, a channel, a cast you can't interrupt and an
-- interrupted one, the spark at the fill's end, the shield and the glow.
local CAST = { "UI-CastingBar-Background", "UI-CastingBar-Filling-Standard", "UI-CastingBar-Filling-Channel",
	"UI-CastingBar-Uninterruptable", "UI-CastingBar-Interrupted", "UI-CastingBar-Pip", "nameplates-InterruptShield",
	"UI-CastingBar-Full-Glow-Standard" }
local function Drawn(atlas)
	return { atlas = atlas, dense = twice[atlas] and atlas .. DENSE or nil }
end
local FLAMES, FLAMES_MASK = "UI-HUD-Nameplates-Aggro-Flare", "UI-HUD-Nameplates-Aggro-Mask"
local function HoldPlates()
	for _, list in ipairs({ PIECES, CAST }) do
		for _, atlas in ipairs(list) do
			Shy.Load.Art(once[atlas][1])
			if twice[atlas] then Shy.Load.Art(twice[atlas][1]) end
		end
	end
	Shy.Load.Art(once[FLAMES][1])
	Shy.Load.Art(once[FLAMES_MASK][1], MASK_WRAP)
end
-- The modern game's threat colors. CLOSE: threat is about to change hands. WRONG: the enemy is on the wrong player.
local RED, CLOSE, WRONG = { 1, 0, 0 }, { 248 / 255, 181 / 255, 0 }, { 1, 69 / 255, 11 / 255 }
Theme.AddStyle("plates", "retail", {
	art = plateArt,
	Hold = HoldPlates,
	-- target "none": the border is all that marks your target.
	parts = { border = "game", bar = "game", font = "game", target = "none" },
	over = {
		ART = { fill = "UI-HUD-CoolDownManager-Bar", tall = 16,
			ground = Piece(PIECES[1], -2, 3, 6, -6),
			rim = Piece(PIECES[2], -3, 4, 3, -3, false),
			veil = Piece(PIECES[3], 0, 1, 0, -1) },
		-- The name is inside the bar. left: its inset. right: its gap to the health text. click: how far past the bar's
		-- ends, and above and below it, you can still click it. The text size is the modern game's 12 at 0.8, rounded.
		NAME_IN = { left = 4, right = 2, threat = 4, click = { 10, 8 }, tapped = { 0.5, 0.5, 0.5 } },
		NAME_SIZE = 10, HEALTH_TEXT = 10, TEXT_INSET = 4,
		-- GROW: your target's nameplate gets bigger. SMALL: a minion's or weak mob's is only a small bar until you
		-- target it. An elite's isn't bigger, because it has the dragon.
		GROW = true, SMALL = true,
		-- No level before a name, unless you turn it on.
		LEVEL = false,
		-- The raid mark is at the bar's left end, with the rank's icon left of it at a scale of 0.8 (`seal`).
		BESIDE = { mark = 22, seal = 0.8, gap = 0 },
		-- Text above the bar is 2 over it, and the frame's edge already makes that gap.
		NAME_GAP = 0,
		-- The bar's 154.5 and the frame's edge.
		WIDTH = 158.5,
		COLORS = { hostile = RED, neutral = { 1, 1, 0 }, friendly = { 0, 1, 0 }, tapped = { 0.9, 0.9, 0.9 },
			held = RED, slipping = CLOSE, lost = WRONG },
		-- The bar looks the same under the mouse.
		STATE = { hover = { lift = 0, shine = 0 } },
		-- The modern game's flames over the bar and its yellow flash, in its colors for threat.
		AGGRO = { flare = FLAMES, mask = FLAMES_MASK, scale = 0.8, up = 0,
			ink = { near = { 1, 0.6, 0 }, bad = RED }, flash = { 1, 1, 0 } },
		-- The cast bar, with the modern game's sizes at a scale of 0.8. gap: from the health bar. The icon is below the
		-- bar's left end, and the spell's name is `words` after it. aim: the offset of the cast's target. shield: its
		-- size, in the icon's place on a cast you can't interrupt. spark: over is how much taller than the bar it is.
		CAST_ROW = { gap = 1.6, bar = 8, icon = 9.6, shield = { 8, 9.6 }, text = 8, words = 2, aim = { 2, 4 },
			ground = { art = Drawn(CAST[1]), inset = 1 },
			-- Moving fills are set by atlas name, because a status bar can't show a part of a file. This client's
			-- atlases are the modern art with square ends.
			fills = { cast = { fill = CAST[2] }, channel = { fill = CAST[3] }, locked = { fill = CAST[4] }, stopped = Drawn(CAST[5]) },
			spark = { art = Drawn(CAST[6]), wide = 4, over = 8 },
			badge = Drawn(CAST[7]),
			-- The modern game shows this glow on a finished cast. We show it on a cast you can interrupt.
			glow = { atlas = CAST[8], dense = twice[CAST[8]] and CAST[8] .. DENSE or nil, at = { -2, 2, 2, -2 } } },
		-- No seconds on the cast bar, unless you turn them on.
		CAST_TIME = false,
		-- Debuff icons, the modern game's 25 at a scale of 0.75, starting at the bar's left end.
		AURA_ROW = { size = 18.75, left = true },
		AURA_RISE = 0,
	},
})
