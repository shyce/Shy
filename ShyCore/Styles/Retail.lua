-- The Retail unit styles: unit frames and nameplates as the modern game draws them (Theme.AddStyle).
-- The art comes from Shy.RetailArt by file and rect, never by atlas name: a plain name is answered with Forever's art.
-- The measures are the modern game's frame files', in its units, as its Lua leaves them once a frame is shown.

local Theme, data = Shy.Theme, Shy.RetailArt
if not (Theme and Theme.AddStyle and data) then return end

-- Each piece at its own size and twice as large: { file, left, right, top, bottom, width, height }.
local once, twice = {}, {}
for atlas, a in pairs(data.art) do
	once[atlas] = { a[3], a[6] / a[4], a[7] / a[4], a[8] / a[5], a[9] / a[5], a[1], a[2] }
	if a[10] then twice[atlas] = { a[10], a[13] / a[11], a[14] / a[11], a[15] / a[12], a[16] / a[12], a[1], a[2] } end
end

-- Whether the game draws its art twice as large now. It answers the probe atlas with its larger file then.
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

-- Art by atlas name, at the size the game draws at.
local art = setmetatable({}, { __index = function(_, atlas)
	return Large() and twice[atlas] or once[atlas]
end })

-- Asks for every file the styles draw from, at the size in use, so none is late when a piece first shows.
-- A mask's file is held as a mask.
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

-- Unit frames. Each measure is from the frame's top left, y down, as Layout.lua's L.GAME_ART has them.
-- A frame's art is laid on its middle. `box` is the art's solid border, without the soft shadow past it.
local UF = "UI-HUD-UnitFrame-"
local PARTY_HEALTH, PARTY_MANA = UF .. "Party-PortraitOn-Bar-Health-Mask", UF .. "Party-PortraitOn-Bar-Mana-Mask"
-- Your pet's frame and your target's target's are one drawing.
local function Small(name)
	return { atlas = "TargetofTarget", frame = { 120, 49 }, box = { 5, 3, 111, 39.5 }, plain = true,
		health = { 44, 70, y = 17, h = 10, mask = { PARTY_HEALTH, -29, 3 } },
		power = { 40, 74, y = 28, h = 7, mask = { PARTY_MANA, -27, 4 } },
		name = name,
		portrait = { 5, 5, 37, "CircleMask" } }
end
local pet = Small({ x = 44, w = 68, y = 5, h = 10, v = "BOTTOM", justify = "LEFT" })
pet.flash = { UF .. "TargetofTarget-PortraitOn-InCombat", 1, 0 }
pet.status = { UF .. "TargetofTarget-PortraitOn-Status", 0, -1, add = true }
-- The faction badges, at their own size.
local function Badges(point, x, y, scale)
	return { ffa = UF .. "Player-PVP-FFAIcon", Horde = UF .. "Player-PVP-HordeIcon", Alliance = UF .. "Player-PVP-AllianceIcon",
		scale = scale or 1, point = point, x = x, y = y }
end
-- A party member's frame is 120 by 53, its art 1 right of and 2 under its top left. Measured here in a frame 2
-- wider, whose middle is the art's. Health is 70 by 10 at (45, -19), its mask (-29, 3) from it. Mana is 74 by 7 at
-- (41, -30), its mask at (14, -26). The name is 57 by 12 at (46, -6). The portrait is 37 across at (7, -6).
-- The role icon is 12 across, 5 in from the top right. The crown's foot is 6 under the top, 10 left of the middle.
-- The faction badge is at three fifths, its middle at (24, -68) of its own units. The offline sign is 64 across,
-- 7 past the left middle and 1 under. The ready mark is 36 across on the portrait's middle, 2 under.
-- The raid mark, the looter's and the speaker are ours: the modern game's frame has none.
local party = { atlas = "Party", frame = { 122, 53 }, box = { 6, 5, 111, 39.5 }, plain = true,
	health = { 45, 70, y = 19, h = 10, mask = { PARTY_HEALTH, -29, 3 } },
	power = { 41, 74, y = 30, h = 7, mask = { PARTY_MANA, -27, 4 } },
	name = { x = 46, w = 57, y = 6, h = 12, v = "MIDDLE", justify = "LEFT" },
	portrait = { 7, 6, 37, "CircleMask" },
	flash = { UF .. "Party-PortraitOn-InCombat", 1, 2 },
	role = { 103, 5, 12 },
	marks = {
		leader = { 42, -10, 16, 16, atlas = UF .. "Player-Group-LeaderIcon", guide = UF .. "Player-Group-GuideIcon" },
		readyCheck = { 7.5, 8.5, 36, 36 },
		raidTarget = { 18.5, -1, 14, 14 }, masterLooter = { 60, -7, 12, 12 }, voice = { 121, 12, 16, 16 },
	},
	pvp = Badges("CENTER", 14.4, 40.8, 0.6),
	gone = { "Interface\\CharacterFrame\\Disconnect-Icon", -7, -4.5, 64 },
	-- A member's pet: a frame 64 by 23 at (23, -43), the party's art and its health bar at half size in it.
	pet = { 23, 43, 64, 23, reach = 21.75,
		art = { UF .. "Party-PortraitOn", 0, 0.5, 0.5 },
		flash = { UF .. "Party-PortraitOn-InCombat", 0, 0.5, 0.5 },
		portrait = { 3, 3, 18, "CircleMask" },
		health = { 21.5, 9, 35.5, 5, fill = UF .. "Party-PortraitOn-Bar-Health" } } }

Theme.AddStyle("frames", "retail", {
	art = art,
	Hold = Hold,
	-- The game's frame and fills, and its flat portrait in the art's own ring.
	parts = { border = "game", fill = "game", ["portrait.style"] = "blizzard", ["portrait.pair"] = "face",
		["portrait.small"] = "face", ["portrait.party"] = "face" },
	over = {
		GAME_FRAMES = { player = "RetailPlayer", target = "RetailTarget", focus = "RetailTarget", pet = "RetailPet",
			targettarget = "RetailToT", party = "RetailParty" },
		GAME_SHAPES = { main = "RetailPlayer", target = "RetailTarget", small = "RetailPet", squad = "RetailParty" },
		-- Your target's target has its portrait on the left, as your pet has.
		UNITS = { targettarget = { mirrored = false } },
		HEIGHTS = { game = 63 },
		GAME_ROWS = {
			main = { band = { 9.5, 12 }, health = { 23.5, 19 }, power = { 43.5, 10 }, druid = { 54.5, 4 }, art = 63 },
			small = { band = { 2, 10 }, health = { 14, 10 }, power = { 25, 7 }, art = 39.5 },
			squad = { band = { 1, 12 }, health = { 14, 10 }, power = { 25, 7 }, art = 39.5 },
		},
		-- A party member's cell is its art's size, with its marks where the art has them.
		CELL = { squad = { 111, 39.5 } },
		-- It stands in the cell every screen layout plans for, so the style moves nothing else.
		CELL_ROOM = { squad = { 150, 50 } },
		LAYOUTS = { squad = { marks = {
			{ id = "leader", location = "edge_top_left", position = 29, size = 1 },
			{ id = "raidTarget", location = "edge_top_left", position = 3, size = 1 },
			{ id = "masterLooter", location = "edge_top_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "center", position = 5, size = 1 },
			{ id = "voice", location = "edge_top_right", position = 28, size = 0.9 },
		} } },
		GAME_BAND = { right = 75, top = 25 },
		GAME_ART = {
			-- Your frame: 232 by 100, its art 198 by 71. Health is 124 by 19 at (85, -41), its mask 31 tall at (-2, 6).
			-- Mana is 124 by 10 at (85, -61). The name is 96 by 12 at (88, -27). The level's top right is at (-24.5, -28).
			RetailPlayer = { atlas = "Player", frame = { 232, 100 }, box = { 22, 17.5, 189, 63 }, round = true, plain = true,
				health = { 85, 124, y = 41, h = 19, mask = { UF .. "Player-PortraitOn-Bar-Health-Mask", -2, 6, h = 31 } },
				power = { 85, 124, y = 61, h = 10, mask = { UF .. "Player-PortraitOn-Bar-Mana-Mask", -2, 2 } },
				name = { x = 88, w = 96, y = 27, h = 12, v = "MIDDLE", justify = "LEFT" },
				levelText = { point = "TOPRIGHT", x = 207.5, y = 28, size = 12 },
				portrait = { 24, 19, 60, UF .. "Player-Portrait-Mask" },
				corner = { UF .. "Player-PortraitOn-CornerEmbellishment", 58.5, 53.5 },
				flash = { UF .. "Player-PortraitOn-InCombat", center = { -1.5, 1 } },
				status = { UF .. "Player-PortraitOn-Status", 18, 14 } },
			-- Your target's and your focus's: art 192 by 67. Health is 126 by 20, its bottom right at (149, -60).
			-- Mana is 134 by 10, its top right 8 past and 1 under that. The colored strip's top right is at (-75, -25).
			-- The name is 90 by 12, 106 left of that corner and 1 under. The level starts 133 left of it and 2 under.
			RetailTarget = { atlas = "Target", frame = { 232, 100 }, box = { 21.5, 18, 186, 60 }, round = true, band = true,
				plain = true,
				health = { 23, 126, y = 40, h = 20, mask = { UF .. "Target-PortraitOn-Bar-Health-Mask", -1, 6 } },
				power = { 23, 134, y = 61, h = 10, mask = { UF .. "Target-PortraitOn-Bar-Mana-Mask", -61, 3 } },
				name = { x = 51, w = 90, y = 26, h = 12, v = "MIDDLE", justify = "LEFT" },
				levelText = { point = "TOPLEFT", x = 24, y = 27, size = 12 },
				portrait = { 148, 19, 58, "CircleMask", inset = { 0, 1, 1, 0 } },
				flash = { UF .. "Target-PortraitOn-InCombat", center = { 0, 2 } } },
			-- Your pet's: 120 by 49. Health is 70 by 10, its bottom left 2 past the portrait's right middle and 3.5
			-- under. Mana is 74 by 7, 4 left of and 1 under health's bottom left. The name is 68 by 10 at the portrait's
			-- top right, 2 past it.
			RetailPet = pet,
			RetailToT = Small({ x = 44, w = 68, y = 5, h = 10, v = "MIDDLE", justify = "LEFT" }),
			RetailParty = party,
		},
	},
})

-- Nameplates. The modern game's bar at its Small size (a nameplate 230 wide and its bar 12 in from each side, both at
-- three quarters; the bar 20 tall at four fifths), with its ground under it, its rim round your target and its veil
-- over the rest. The fill is the atlas itself: Forever's is the same drawing. The others are cut from the modern
-- game's own files. Each stands from the bar's top left to its bottom right as the game's nameplate file anchors it,
-- at any size.
-- A plate picks a piece's drawing by its own pixels, not the screen's: the name for the one a texel a unit, the name
-- and DENSE for the one twice as fine (`dense`, where the piece has one).
local DENSE = "@2"
local plateArt = setmetatable({}, { __index = function(_, atlas)
	if atlas:sub(-#DENSE) == DENSE then return twice[atlas:sub(1, -#DENSE - 1)] end
	return once[atlas]
end })
local PIECES = { "UI-HUD-CoolDownManager-Bar-BG", "UI-HUD-Nameplates-Selected", "ui-hud-nameplates-deselected-overlay" }
local function Piece(atlas, x, y, x2, y2, middle)
	return { atlas = atlas, dense = twice[atlas] and atlas .. DENSE or nil, slice = data.slice[atlas], at = { x, y, x2, y2 },
		middle = middle }
end
-- The cast bar's pieces: its ground, its fill for a cast, a channel, one nobody can stop and one that was stopped,
-- the light at the fill's end, and the shield.
local CAST = { "UI-CastingBar-Background", "UI-CastingBar-Filling-Standard", "UI-CastingBar-Filling-Channel",
	"UI-CastingBar-Uninterruptable", "UI-CastingBar-Interrupted", "UI-CastingBar-Pip", "nameplates-InterruptShield" }
local function Drawn(atlas)
	return { atlas = atlas, dense = twice[atlas] and atlas .. DENSE or nil }
end
local function HoldPlates()
	for _, list in ipairs({ PIECES, CAST }) do
		for _, atlas in ipairs(list) do
			Shy.Load.Art(once[atlas][1])
			if twice[atlas] then Shy.Load.Art(twice[atlas][1]) end
		end
	end
end
-- The modern game's own colors for a unit's bar: an enemy, one that won't attack first, a friend, one another player
-- tagged. Threat as it colors the bar: nothing to say is the enemy's red, close to changing hands, and on the wrong one.
local RED, CLOSE, WRONG = { 1, 0, 0 }, { 248 / 255, 181 / 255, 0 }, { 1, 69 / 255, 11 / 255 }
Theme.AddStyle("plates", "retail", {
	art = plateArt,
	Hold = HoldPlates,
	-- Your target is marked by the rim alone.
	parts = { border = "game", bar = "game", font = "game", target = "none" },
	over = {
		ART = { fill = "UI-HUD-CoolDownManager-Bar", tall = 16,
			ground = Piece(PIECES[1], -2, 3, 6, -6),
			rim = Piece(PIECES[2], -3, 4, 3, -3, false),
			veil = Piece(PIECES[3], 0, 1, 0, -1) },
		-- The name stands in the bar, 4 inside its left end, and stops 2 short of the health text, which ends 4 inside
		-- the right end. Both at the game's 12 at four fifths, in whole points. A click lands 10 past the bar's ends
		-- and half its height over and under it. The name is white, half grey on a mob someone else has tapped.
		NAME_IN = { left = 4, right = 2, threat = 4, click = { 10, 8 }, tapped = { 0.5, 0.5, 0.5 } },
		NAME_SIZE = 10, HEALTH_TEXT = 10, TEXT_INSET = 4,
		-- Your target's plate grows. A minion's or a weak mob's is small, its bar alone, until you target it.
		-- An elite's is no bigger: its dragon says it.
		GROW = true, SMALL = true,
		-- No level before a name, unless you switch it on.
		LEVEL = false,
		-- The raid mark stands against the bar's left end, 22 across. A rank's seal stands left of that, at four fifths.
		BESIDE = { mark = 22, seal = 0.8, gap = 0 },
		-- A line over the bar stands 2 over it, which is the housing's edge under the plate's top.
		NAME_GAP = 0,
		-- The bar is 154.5 wide, in a housing of the edge round it.
		WIDTH = 158.5,
		COLORS = { hostile = RED, neutral = { 1, 1, 0 }, friendly = { 0, 1, 0 }, tapped = { 0.9, 0.9, 0.9 },
			held = RED, slipping = CLOSE, lost = WRONG, theirs = WRONG },
		-- The mouse over a plate changes nothing of its bar.
		STATE = { hover = { lift = 0, shine = 0 } },
		-- The cast bar, all at four fifths: 10 tall and 2 under the health bar, as wide as it. Under its left end the
		-- icon, 12 across, and beside that the spell's name, 2 on, in words of 10. Who it is aimed at ends 4 inside
		-- the bar's right end. A cast nobody can stop has the shield, 10 by 12, in the icon's place. The ground lies 1
		-- in from each end, and the light at the fill's end is 4 wide and 8 taller than the bar.
		CAST_ROW = { gap = 1.6, bar = 8, icon = 9.6, shield = { 8, 9.6 }, text = 8, words = 2, aim = { 2, 4 },
			ground = { art = Drawn(CAST[1]), inset = 1 },
			fills = { cast = Drawn(CAST[2]), channel = Drawn(CAST[3]), locked = Drawn(CAST[4]), stopped = Drawn(CAST[5]) },
			spark = { art = Drawn(CAST[6]), wide = 4, over = 8 },
			badge = Drawn(CAST[7]) },
		-- No seconds on it, unless you switch them on.
		CAST_TIME = false,
		-- The debuff row: icons 25 at three quarters, from the bar's left end, on the bar's top.
		AURA_ROW = { size = 18.75, left = true },
		AURA_RISE = 0,
	},
})
