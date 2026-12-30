-- The Classic unit styles (Theme.AddStyle): unit frames and nameplates as in Classic Era.
-- The art comes from Shy.ClassicArt, by file and rect. Sizes and offsets are from Classic Era's frame files.

local Theme, data = Shy.Theme, Shy.ClassicArt
if not (Theme and Theme.AddStyle and data) then return end

-- Each piece is { file, left, right, top, bottom, width, height, color }. color is optional.
local art = {}
for name, a in pairs(data.unit) do
	art[name] = { a[3], a[6] / a[4], a[7] / a[4], a[8] / a[5], a[9] / a[5], a[1], a[2] }
end
-- Every bar uses the same file, colored by what it shows.
do
	local FILL = "UI-HUD-UnitFrame-%s-PortraitOn-Bar-%s"
	local plain = art["classic bar fill"]
	for kind, color in pairs({ Health = { 0, 1, 0 }, Mana = { 0, 0, 1 }, Rage = { 1, 0, 0 }, Focus = { 1, 0.5, 0.25 }, Energy = { 1, 1, 0 } }) do
		local piece = { plain[1], plain[2], plain[3], plain[4], plain[5], plain[6], plain[7], color }
		for _, frame in ipairs({ "Player", "Target", "TargetofTarget", "Party" }) do art[FILL:format(frame, kind)] = piece end
	end
	-- A nameplate's cast bar. locked: a cast you can't interrupt. stopped: one that was interrupted.
	for kind, color in pairs({ cast = { 1, 0.7, 0 }, channel = { 0, 1, 0 }, locked = { 0.7, 0.7, 0.7 }, stopped = { 1, 0, 0 } }) do
		art["classic cast " .. kind] = { plain[1], plain[2], plain[3], plain[4], plain[5], plain[6], plain[7], color }
	end
end

-- Returns a cast bar's fill: the whole file, because a status bar can't show part of one, tinted for the kind of cast.
local function Filled(kind)
	local piece = art["classic cast " .. kind]
	return { fill = piece[1], tint = piece[8] }
end

-- Loads the styles' files once, so nothing shows with parts missing.
local held = false
local function Hold()
	if held then return end
	held = true
	for _, a in pairs(art) do Shy.Load.Art(a[1]) end
end

-- Unit frames. Offsets are from the frame's top left, and y goes down. The fields are explained at L.GAME_ART in
-- ShyFrames' Layout.lua.
local FACE = "classic face mask"
local HEALTH_Y, POWER_Y, BAR = 46.5, 57.5, 8

-- The faction badges. scale: over their normal size of 64.
local function Badges(x, y, scale)
	return { ffa = "classic badge ffa", Horde = "classic badge horde", Alliance = "classic badge alliance",
		scale = scale or 1, point = "TOPLEFT", x = x, y = y }
end

-- The frames of your pet and your target's target have the same art.
local function Small()
	return { atlas = "TargetofTarget", frame = { 128, 53 }, box = { 3, 4, 114, 41 },
		health = { 46, 68, y = 23, h = 6 },
		power = { 46, 68, y = 31, h = 6 },
		name = { x = 52, w = 64, y = 10, h = 10, v = "BOTTOM", justify = "LEFT" },
		portrait = { 7, 6, 37, FACE } }
end
local pet = Small()
pet.flash = { "classic pet flash", -4, -11 }
-- Classic Era has a dark background behind these bars, but not behind your pet's.
local targets = Small()
targets.ground = { 45, 22, 72, 16 }

local party = { atlas = "Party", frame = { 128, 53 }, box = { 4, 0, 114, 46 },
	health = { 47, 68, y = 14, h = 5 },
	power = { 47, 68, y = 22, h = 5 },
	name = { x = 50, w = 64, y = 0, h = 10, v = "BOTTOM", justify = "LEFT" },
	portrait = { 7, 6, 37, FACE },
	ground = { 45, 11, 70, 20 },
	flash = { "classic party flash", -3, -2 },
	marks = {
		leader = { 0, 0, 16, 16 }, masterLooter = { 32, 0, 16, 16 },
		readyCheck = { 7.5, 8.5, 36, 36 },
		raidTarget = { 18.5, -1, 14, 14 }, voice = { 121, 12, 16, 16 },
	},
	pvp = Badges(-9, 15, 0.5),
	gone = { "Interface\\CharacterFrame\\Disconnect-Icon", -7, -4.5, 64 },
	-- A party member's pet has the same art and health bar at half size.
	pet = { 23, 43, 64, 26, reach = 23,
		art = { "UI-HUD-UnitFrame-Party-PortraitOn", 0, 1, 0.5 },
		flash = { "classic party flash", -1, -1, 0.5 },
		portrait = { 3, 3, 18, FACE },
		health = { 23.5, 7, 34, 2.5, fill = "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health" } } }

Theme.AddStyle("frames", "vanilla", {
	art = art,
	Hold = Hold,
	parts = { border = "game", fill = "game", ["portrait.style"] = "blizzard", ["portrait.pair"] = "face",
		["portrait.small"] = "face", ["portrait.party"] = "face" },
	over = {
		GAME_FRAMES = { player = "VanillaPlayer", target = "VanillaTarget", focus = "VanillaTarget", pet = "VanillaPet",
			targettarget = "VanillaToT", party = "VanillaParty", boss = "VanillaTarget" },
		-- The cast row under a boss's frame.
		BOSS_CAST = { ground = "classic plate ground", stopped = "classic cast stopped", rim = false,
			spark = { "classic cast spark", 3.2, 3.2 },
			fills = { cast = Filled("cast"), channel = Filled("channel"), locked = Filled("locked") } },
		GAME_SHAPES = { main = "VanillaPlayer", target = "VanillaTarget", small = "VanillaPet", squad = "VanillaParty" },
		-- Your target's target has its portrait on the left, like your pet.
		UNITS = { targettarget = { mirrored = false } },
		HEIGHTS = { game = 64 },
		-- The numbers on the bars can be a little taller than the bar. Classic Era's size of 14 would make them overlap,
		-- as the bars are 11 apart, so `room` stops them before that.
		NUMBERS = { align = "center", room = 1.3, file = "Fonts\\ARIALN.TTF" },
		GAME_ROWS = {
			main = { band = { 11.5, 12 }, health = { 29, BAR }, power = { 40, BAR }, druid = { 54.5, 4 }, art = 64 },
			small = { band = { 6, 10 }, health = { 19, 6 }, power = { 27, 6 }, art = 41 },
			squad = { band = { 0, 10 }, health = { 14, 5 }, power = { 22, 5 }, art = 46 },
		},
		-- A party cell is as large as its art. CELL_ROOM is the space every screen layout reserves for one, so changing to
		-- this style moves nothing else.
		CELL = { squad = { 114, 46 } },
		CELL_ROOM = { squad = { 150, 50 } },
		ICONS_ACROSS = { squad = true },
		LAYOUTS = { main = { texts = { health = { size = 14 }, power = { size = 14 } } },
			small = { texts = { health = { size = 14 }, power = { size = 14 } } }, squad = { marks = {
			{ id = "leader", location = "edge_top_left", position = 29, size = 1 },
			{ id = "raidTarget", location = "edge_top_left", position = 3, size = 1 },
			{ id = "masterLooter", location = "edge_top_left", position = 33, size = 1 },
			{ id = "readyCheck", location = "center", position = 5, size = 1 },
			{ id = "voice", location = "edge_top_right", position = 28, size = 0.9 },
		} } },
		GAME_BAND = { atlas = "classic band", right = 90, top = 26 },
		GAME_ART = {
			VanillaPlayer = { atlas = "Player", frame = { 232, 100 }, box = { 22.5, 17.5, 188, 64 }, round = true,
				health = { 91.5, 116, y = HEALTH_Y, h = BAR },
				power = { 91.5, 116, y = POWER_Y, h = BAR },
				name = { x = 100, w = 100, y = 29, h = 12, v = "MIDDLE" }, plaque = { x = 91.5, w = 116, y = 27.5, h = 15 },
				levelText = { point = "CENTER", x = 37, y = 69.5, size = 10 },   -- the middle of the ring's opening
				portrait = { 24, 16, 64, FACE },
				ground = { 89.5, 26, 119, 41 },
				flash = { "classic flash", -3, 4 },
				status = { "classic status", 19, 12, add = true },
				pvp = Badges(2, 24),
				marks = { leader = { 28, 14, 16, 16 } } },
			VanillaTarget = { atlas = "Target", frame = { 232, 100 }, box = { 21.5, 17.5, 188, 64 }, round = true, band = true,
				health = { 24.5, 116, y = HEALTH_Y, h = BAR },
				power = { 24.5, 116, y = POWER_Y, h = BAR },
				name = { x = 32, w = 100, y = 29, h = 12, v = "MIDDLE" }, plaque = { x = 24.5, w = 116, y = 27.5, h = 15 },
				levelText = { point = "CENTER", x = 195, y = 69.5, size = 10 },
				portrait = { 144, 16, 64, FACE },
				-- In Classic Era too, this ends partway down the health bar.
				ground = { 23.5, 26, 119, 25 },
				flash = { "classic flash turned", -6, 3 },
				pvp = Badges(187, 24),
				marks = { leader = { 188, 14, 16, 16 }, raidTarget = { 162, 5, 26, 26 } } },
			VanillaPet = pet,
			VanillaToT = targets,
			VanillaParty = party,
		},
	},
})

-- Nameplates: the old border around a thin bar, with the level in the border's box and the name above it. The cast bar
-- has the same border mirrored, with the spell's icon in the box.
local BORDER = { atlas = "classic plate border", slice = data.unitSlice["classic plate border"],
	at = { -4, 3, 21, -3 }, middle = false, metal = true }
local CAST_BORDER = { atlas = "classic cast border", slice = data.unitSlice["classic cast border"],
	at = { -21, 3, 4, -3 }, middle = false, clear = { 2, 1, 1, 2 }, metal = true }
local PLATE = { "classic plate border", "classic plate glow", "classic cast border", "classic plate ground", "classic cast cast", "classic cast shield",
	"classic cast spark" }
local function HoldPlates()
	for _, name in ipairs(PLATE) do Shy.Load.Art(art[name][1]) end
end
local RED, YELLOW, GREEN, AMBER = { 1, 0, 0 }, { 1, 1, 0 }, { 0, 1, 0 }, { 1, 0.6, 0 }
Theme.AddStyle("plates", "vanilla", {
	art = art,
	Hold = HoldPlates,
	parts = { border = "game", bar = "game", font = "game", target = "lift" },
	over = {
		ART = { fill = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill", tall = 10,
			ground = { atlas = "classic plate ground", slice = { 1, 1, 1, 1 }, at = { 0, 0, 0, 0 } },
			rim = BORDER, veil = BORDER },
		NAME_SIZE = 10, NAME_GAP = 2, LEVEL = true,
		-- This makes the bar 103 wide, and the border's art isn't stretched.
		WIDTH = 107,
		-- The bar's red is the same with good and bad threat, as in the classic game. The glow tells them apart.
		COLORS = { hostile = RED, neutral = YELLOW, friendly = GREEN, tapped = { 0.5, 0.5, 0.5 }, held = RED,
			slipping = AMBER, lost = RED },
		-- The classic game's threat glow, drawn for this border.
		AGGRO = { glow = { atlas = "classic plate glow", slice = data.unitSlice["classic plate glow"],
			at = { -9, 10.5, 27, -10.5 }, middle = false }, ink = { near = AMBER, bad = RED }, flash = { 1, 1, 0 } },
		CAST_TIME = false,
		-- shade: the border's box is gold inside, and so is the level of most mobs.
		LEVEL_BOX = { x = 10, y = 0, size = 10, out = 21, calm = { 1, 0.82, 0 }, shade = { 14, 10, 0.72 } },
		-- Left of the plate: the raid mark, or without one the rank's icon.
		BESIDE = { mark = 22, seal = 0.8, gap = 0, from = 4, rank = 20, ranks = {
			elite = "nameplates-icon-elite-gold", boss = "nameplates-icon-elite-gold",
			rareelite = "nameplates-icon-elite-silver", rare = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" } },
		CAST_ROW = { gap = 4, bar = 10, icon = 14, text = 10, words = 2, aim = { 4, -10 },
			light = { 1, 0.9, 0.55 }, border = CAST_BORDER, inset = { 17, 17 }, inside = -16,
			shield = { at = { -20, 11, 13, -13 } }, badge = { atlas = "classic cast shield" },
			ground = { art = { atlas = "classic plate ground" }, inset = 1 },
			fills = { cast = Filled("cast"), channel = Filled("channel"), locked = Filled("locked"),
				stopped = { atlas = "classic cast stopped" } },
			spark = { art = { atlas = "classic cast spark" }, wide = 32, over = 22 } },
	},
})
