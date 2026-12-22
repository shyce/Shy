-- One plate: everything drawn for one unit, on its nameplate (Driver.lua).
--
--          [ 8 ][ 6 ][11 ]        auras                         (Auras.lua)
--        14 Defias Pillager       level, name, rank glyph
--    [==========    62%][<> 5]   ( )   housing (health), tag cell, raid mark
--      \ / / / / /       /             keel: combo points
--      \[#][==Fireball 1.4]/           keel: cast row           (Cast.lua)
--       `----------------'
--
-- Modes: "full" (above), "name" (name only, plus the line under it: an NPC's title, a player's <guild>).
-- A player's level stands before their name as a creature's does: an enemy's by difficulty, a friend's in the
-- quiet ink of an NPC's title. Their guild is green, in your color when it is yours too.
-- A player's pet (totem, guardian) is quieter than whoever it belongs to: as a name a size smaller, a friend's in a
-- soft green with whose it is under it, quieter still; yours in your color with nothing under it.
-- A name-only plate whose tag is a lead gets a plaque:  (?)= Innkeeper Farley =>
-- A lead is name only whatever it is to you (friend, wary, enemy) until it is targeted or fights.
--
-- Nameplate regions are restricted: measuring one (GetWidth, GetPoint, GetTextColor...) errors. So every
-- offset is a number from Layout.lua, pieces that follow the name are anchored to it, and colors are set
-- directly instead of through the theme helpers (which read colors back), then repainted on SHY_THEME.
-- Secret values (Units.lua) are passed straight to setters; where no setter takes one, the piece is left out.

local ADDON, ns = ...
local L, U = ns.Layout, ns.Units
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local Secret = ns.Secret
local C = L.COLORS

local P = {}
ns.Plate = P

local Plate = {}
Plate.__index = Plate

P.all = setmetatable({}, { __mode = "k" })   -- every plate, the spares too
-- The theme's changes and the settings' layouts so far: a plate out of sight since either is in step again as it is
-- given a unit (P.Fresh).
P.styled, P.arranged = 0, 0
-- The plates a change of target or focus can change (your target, your focus, or a secret answer), and those
-- under the mouse: kept as each plate learns it, so Driver.lua walks these alone.
P.aimed = setmetatable({}, { __mode = "k" })
P.hovered = setmetatable({}, { __mode = "k" })
-- The plates of what is yours (your pet, a totem, a guardian).
P.mine = setmetatable({}, { __mode = "k" })
-- What is made on the spot (a plate, a debuff row) has `slice` ms of a frame: past it the rest waits for the frames
-- after. The first of a frame is always made. (GetTime is one value through a frame.)
P.MAKE = { slice = 3, frame = nil, spent = 0 }
function P.Room()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then
		make.frame, make.spent = now, 0
		return true
	end
	return make.spent < make.slice
end
-- What is left of this frame's share, in ms.
function P.Left()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then make.frame, make.spent = now, 0 end
	return make.slice - make.spent
end
-- What this frame has spent so far, in ms.
function P.Spent()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then make.frame, make.spent = now, 0 end
	return make.spent
end
-- Whether work that takes about `ms` goes in this frame: the first of a frame always does, the rest while the share
-- has that much left.
function P.Fits(ms)
	local spent = P.Spent()
	return spent == 0 or P.MAKE.slice - spent >= ms
end
-- Time spent making since `from` (a debugprofilestop), this frame's. `was`: P.Spent() at `from`, for work that
-- may have counted some of its own time already (a plate put on that was built on the spot): that part isn't
-- counted twice.
function P.Spend(from, was)
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then make.frame, make.spent = now, 0 end
	local took = debugprofilestop() - from
	if was then
		make.spent = math.max(make.spent, was + took)
	else
		make.spent = make.spent + took
	end
end
local function Mine(self, mine)
	mine = mine or nil
	if P.mine[self] == mine then return end
	P.mine[self] = mine
end

local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
-- The plate's states, in its own colors and art (no light laid round it: that washes the art out). Under the mouse
-- its colors lift part way (Theme.Lift) and its art shines (UI.Shine: the art added over itself); your target's or
-- focus's plate, marked by "lift", all the way and brighter, its edge in your color (gold for your focus). How far:
-- L.STATE.
local ACTIVE = {}          -- the edge's color while the plate is marked (UpdateEdge)
local LOCK = 0.3            -- seconds the target mark flashes on a new target
local GAIN = 0.35           -- seconds a pip flashes when its combo point arrives
local GLEAM = 2.4           -- seconds between gleams at full combo points
local SHINE = 0.16          -- white added to every lit pip
local GLIDE = 0.3           -- seconds the bar takes to move between threat colors
local HOLD = 0.6            -- seconds the bar lights when threat becomes secure
local HOLD_LIGHT = 0.4      -- how bright
local SMOOTH = Enum.StatusBarInterpolation.ExponentialEaseOut
-- A bar's empty part: a dark well, so what is left reads at a glance in every look (a look's face, a sky, stays in the
-- housing round it and never shows through the bar to look like health).
local TROUGH = 0.85

local FONTS = {
	shy = nil,   -- UI.NameFont's default
	game = { roman = "Fonts\\FRIZQT__.TTF", russian = "Fonts\\FRIZQT___CYR.TTF" },
}

-- The plate's parts (db.border, db.bar, db.font): each Forever's or ours, or "look": Forever's while the look wears
-- the game's art (UI.LookGameArt), ours otherwise. -> "game", or "theme" ("shy" for the font), or "none".
-- A look that wears the game's art is Forever's own, drawn again to take a color: its border and its bar are
-- Forever's whatever was picked (no border is still no border). Its font stays a pick.
local OURS = { border = "theme", bar = "theme", font = "shy" }
function P.PartOf(part, value)
	-- Left on "look", the nameplate style worn says first.
	if value == "look" then
		local says = Theme.StylePart("plates", part)
		if says ~= nil then return says end
	end
	if part ~= "font" and value ~= "none" and UI.LookGameArt() then return "game" end
	return UI.LookPart(value, OURS[part])
end
function P.Part(part)
	return P.PartOf(part, ns.T.db[part])
end

-- A kind's width (Plate:Look's table; an enemy's with none): its own, or the look's while left on "look" (L.WIDTH).
function P.Width(look)
	local width = (look or ns.T.db).width
	if width == "look" then return L.WIDTH end
	return width
end
-- The level before a name: on or off once you set it, your theme's until then (L.LEVEL).
function P.Level()
	local level = ns.T.db.level
	if level == "look" then return L.LEVEL end
	return level
end

-- Your target's plate grows, and a minor mob's is small: the same way (L.GROW, L.SMALL).
function P.Grows()
	local grow = ns.T.db.grow
	if grow == "look" then return L.GROW end
	return grow
end
function P.Small()
	local small = ns.T.db.small
	if small == "look" then return L.SMALL end
	return small
end

-- Its name's size, the same way (L.NAME_SIZE).
function P.NameSize(look)
	local size = (look or ns.T.db).nameSize
	if size == "look" then return L.NAME_SIZE end
	return size
end

-- The game's nameplate style (its setting, NamePlateConstants.STYLE_CVAR), as its art goes: "classic" (its old border
-- and fill) or "modern" (every other style's bar).
local function Style()
	return tonumber(GetCVar(NamePlateConstants.STYLE_CVAR))
end
function P.GameStyle()
	return Style() == Enum.NamePlateStyle.Classic and "classic" or "modern"
end

-- The game's bar height for its style, from its own constants (as its GetHealthBarHeight): Classic its classic
-- height; Modern, Block and Health Focus its large one; the rest its small one.
local LARGE = { "Modern", "Block", "HealthFocus" }
function P.GameBar()
	local style, C = Style(), NamePlateConstants
	if style == Enum.NamePlateStyle.Classic then return C.CLASSIC_HEALTH_BAR_HEIGHT end
	for _, name in ipairs(LARGE) do
		if style == Enum.NamePlateStyle[name] then return C.LARGE_HEALTH_BAR_HEIGHT end
	end
	return C.SMALL_HEALTH_BAR_HEIGHT
end

-- The game's fill for each style, as its nameplates fill a bar (Blizzard_NamePlateUnitFrame): greyed, so the unit's
-- color tints it.
local GAME = {
	classic = { fill = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill" },
	modern = { fill = "UI-HUD-CoolDownManager-Bar" },
}
-- Forever's border is our own drawing of the game's thin line (UI.NativeLine), so it takes the theme's color: over
-- the bar, its inside meeting the bar on every side. (With air between them, the line's inner shadow hid it top and
-- left, but right and foot a full bar stopped short of its frame.) A dark ground fills the line's inside, from under
-- its keyline (UI.NATIVE_GROUND): nothing of the world shows between the line and the bar, none of the ground past
-- the line's cut corners.
-- MEET: the line's right and foot that much further in, over the bar's: its inside keyline there lets the ground
-- through, and a bar ending at it read a pixel short.
local LINE = { GROUND = { 0.04, 0.04, 0.04, 0.9 }, MEET = 1 }
-- In the look that wears the game's art the bar is filled as its unit frames fill theirs (greyed, so it takes the
-- unit's color): a plate and your target's frame are one family.

-- The housing's height for the parts worn: round the game's bar at its own height for its style while the plate
-- wears the game's bar or border (its art is drawn for that height: squeezed, its fine lines come and go as a plate
-- changes size with the camera), else ours. True when it changed: every plate is laid out again (Driver's Restyle).
function P.Measure()
	local styled = Theme.StyleWear("plates", L)   -- the nameplate style's measures first, laid on Layout.lua's
	local game = P.Part("bar") == "game" or P.Part("border") == "game"
	-- (A style with art of its own round the bar says how tall that art's bar is.)
	local bar = (L.ART and L.ART.tall) or P.GameBar()
	local tall = game and bar + 2 * L.INSET or L.HOUSING
	if tall == L.HEALTH and not styled then return false end
	L.HEALTH, L.DOOM = tall, L.DoomFor(tall)
	return true
end

-- A bar's fill as `part` has it: the game's (its style's fill, a plain dark track) or ours (the hatch). A bar with no
-- track takes the fill alone.
function P.Fill(bar, part)
	local style = part == "game" and P.GameStyle() or "theme"
	-- (In the look that wears the game's art, its own fill, as a unit's tooltip wears it, so the two read as one. The
	-- game's nameplate fill is for one who picks Forever in another look.)
	if UI.LookGameArt() then style = "theme" end
	-- (A style with art of its own names its fill. The health bar's empty part is that art's ground: no track.)
	local art = part == "game" and L.ART or nil
	if art then style = bar.wash and "art" or "modern" end
	if bar.worn == style then return end
	bar.worn = style
	bar.toned = nil   -- (another fill: its color told again, Plate:SetTone)
	local trough = bar.trough
	if style == "theme" then
		Skin.HatchBar(bar)
		if trough then
			Skin.Hatch(trough)
			trough:SetVertexColor(0, 0, 0, TROUGH)
		end
	else
		Skin.Unhatch(bar)
		bar:SetStatusBarTexture(style == "art" and art.fill or GAME[style].fill)
		if trough then
			Skin.Unhatch(trough)
			trough:SetColorTexture(0, 0, 0, style == "art" and 0 or TROUGH)
			trough:SetVertexColor(1, 1, 1, 1)
			trough:SetHorizTile(false)
		end
	end
	bar.fill = bar:GetStatusBarTexture()
	-- (The hatch tiles across; the game's fill is one picture, and an atlas that tiles draws nothing.)
	bar.fill:SetHorizTile(style == "theme")
end

-- A font family, so Cyrillic, Korean and Chinese names render. Kept by the part and the size: every plate asks for
-- four as it is laid out.
local families = { shy = {}, game = {} }
function P.Font(size)
	local look = P.Part("font")
	size = math.floor(size + 0.5)
	local kept = families[look]
	local font = kept and kept[size]
	if font then return font end
	font = UI.NameFont(size, "OUTLINE", FONTS[look], look == "game" and "game" or nil)
	if kept then kept[size] = font end
	return font
end

-- A digit's width at the count's size, read off a font string of our own (a nameplate's can't be measured): the widest
-- of the ten, to the quarter unit, into L.TAG_DIGIT for the tag's compartment; the line's height into L.TAG_LINE.
local digits, measured
function P.MeasureDigit()
	-- Once a font: every plate the pool makes asks.
	local font = P.Font(L.TEXT)
	if font == measured then return end
	measured = font
	if not digits then
		digits = UIParent:CreateFontString(nil, "OVERLAY")
		digits:Hide()
	end
	digits:SetFontObject(font)
	local most = 0
	for d = 0, 9 do
		digits:SetText(tostring(d))
		local w = digits:GetUnboundedStringWidth()
		if w and not issecretvalue(w) and w > most then most = w end
	end
	if most > 0 then L.TAG_DIGIT = math.ceil(most * 4) / 4 end
	local line = digits:GetStringHeight()
	if line and not issecretvalue(line) and line > 0 then L.TAG_LINE = line end
end

local TEXT_OPTS = {
	CENTER = { world = true, wrap = false, justify = "CENTER" },
	LEFT = { world = true, wrap = false, justify = "LEFT" },
	RIGHT = { world = true, wrap = false, justify = "RIGHT" },
}
local function Text(parent, size, justify)
	return UI.Words(parent, P.Font(size), nil, TEXT_OPTS[justify or "CENTER"] or TEXT_OPTS.CENTER)
end
P.Text = Text

local function Sliced(owner, layer, sublevel, file, margin)
	local t = owner:CreateTexture(nil, layer, nil, sublevel or 0)
	t:SetTexture(file)
	t:SetTextureSliceMargins(margin, margin, margin, margin)
	return t
end
P.Sliced = Sliced

local MINI_SIDES = { "Top", "Foot", "Left", "Right" }
local FACE_LAYERS = 5       -- the most layers a look's face lays (its miniArt's `face`)
-- A look's ring (UI.LookRingArt): its layers, laid in this order, and the file each wears.
local RING = { PARTS = { "grey", "base", "key", "light" }, FILES = { grey = "grey", base = "file", key = "key", light = "light" } }

-- A look's face in layers (miniArt's `face`) on `owner`, from sublevel `sub` up, hidden.
local function FaceSet(owner, sub)
	local set = {}
	for i = 1, FACE_LAYERS do
		local t = owner:CreateTexture(nil, "BACKGROUND", nil, sub + i - 1)
		t:Hide()
		set[i] = t
	end
	return set
end

local function Glyph(owner, name, size)
	local t = owner:CreateTexture(nil, "OVERLAY")
	UI.Mipped(t, L.GLYPHS)
	t:SetTexCoord(L.GlyphCoords(name))
	t:SetSize(size, size)
	return t
end
P.Glyph = Glyph

-- A hatched status bar with a dark track.
local function Bar(owner)
	local bar = CreateFrame("StatusBar", nil, owner)
	Skin.HatchBar(bar)
	bar.fill = bar:GetStatusBarTexture()
	Skin.Hatch(bar.fill)
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	Skin.Hatch(bar.trough)
	bar.trough:SetVertexColor(0, 0, 0, TROUGH)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	return bar
end
P.Bar = Bar

-- Target mark color: the accent, 35% toward its light shade.
local function MarkColor()
	local r, g, b = Theme.Accent()
	local hot = UI.colors.hot
	return r + (hot[1] - r) * 0.35, g + (hot[2] - g) * 0.35, b + (hot[3] - b) * 0.35
end

-- Building

local playerClass

-- reader: what the plate reads its unit through (Units.lua unless given).
-- A spare is built a slice at a time (Driver.lua): between its parts it may wait for the next frame (P.Pace). It is
-- one of every plate (P.all) only once it is whole.
local function Pace()
	if P.Pace then P.Pace() end
end

P.NONE = {}   -- an empty list shared by every plate: never written to

-- A plate's parts, each under its own clock: the monitor splits what a plate costs to build.
P.PARTS = {
	housing = Shy.Clocked("plates: a plate built, its housing", function(self, shell, span, per)
		UI.Panel(shell, { hud = true, mini = true, brackets = false, line = false, fill = UI.colors.panel,
			told = { span or P.Width(), L.HEALTH, per or self:Pixel() } })
	end),
	tag = Shy.Clocked("plates: a plate built, its tag", function(self) self:BuildTag() end),
	seal = Shy.Clocked("plates: a plate built, its seal", function(self)
		self:BuildSeal()
		self.pieces = P.NONE   -- (the target mark's pieces: made the first time one shows, Plate:SetTargetMark)
	end),
	keel = Shy.Clocked("plates: a plate built, its keel", function(self) self:BuildKeel() end),
	cast = Shy.Clocked("plates: a cast row made", function(self) ns.Cast.Build(self) end),
	laid = Shy.Clocked("plates: a plate built, laid out", function(self) self:Arrange() end),
	painted = Shy.Clocked("plates: a plate built, painted", function(self) self:Paint() end),
}

-- A frame the game can stack by. The game measures it by what is drawn on it: an empty frame stacks as nothing.
function P.Staked(frame)
	local fill = frame:CreateTexture()
	fill:SetAllPoints()
	fill:SetColorTexture(0, 0, 0, 0)
	return frame
end

function P.Create(parent, reader)
	local self = setmetatable({
		parent = parent, read = reader or U, mode = "full", casting = false, shines = {},
		unseen = false, veil = false, veilTo = false, titleWaits = false, fresh = false, stale = false,
		edgeColor = false, markShown = -1, moved = false, miniArt = false, gameLined = false,
		paintCache = { false, false, false, false, false, false, false },
		shellAt = { false, false, false, false, false, false, false, false, false },
		game = { tall = false, per = false, lineTall = 0, meaning = false, metal = false, shown = false },
	}, Plate)
	playerClass = playerClass or UnitClassBase("player")

	-- The root has the housing's position and size; the housing fills it. A nameplate moves with the camera by
	-- fractions of a pixel: the root alone is laid out to whole pixels, so the plate moves a pixel at a time and each
	-- piece keeps its own offset in it (every edge rounds the same way each frame: none shimmers, and what shares a
	-- middle, UI.Concentric, still does).
	local root = CreateFrame("Frame", nil, parent)
	root:SetRoundLayoutToNearestPixel(true)
	-- Clear of the game's own fading (far off, behind a wall): a plate is layers over each other, and faded they show
	-- through one another (the ground through the bar, the frame through the seal). It dims itself, beside your target.
	root:SetIgnoreParentAlpha(true)
	-- Clear of its nameplate's scale too: its size is the interface's times its own (Plate:Size). So a pixel on it is
	-- known without measuring a nameplate, and stays the same wherever it hangs (your pet's, lifted off its
	-- nameplate) and whatever the game does to its nameplates' size.
	root:SetIgnoreParentScale(true)
	self.root = root
	-- The layer every plate is drawn in. (Nameplates are in the game's own WORLD layer: a frame of ours on one
	-- keeps the layer it was made in.)
	self.layer = root:GetFrameStrata()
	local house = CreateFrame("Frame", nil, root)
	house:SetAllPoints()
	self.house = house
	-- The look's small housing round the bar, built at full bar width when themed border is active so Arrange never
	-- resizes it from a placeholder width and combat spawns never pay UI.Panel construction on a fight frame.
	-- When border is not "theme", shell stays unbuilt on parent (unrestricted) until LayShell builds it lazily.
	local themed = P.Part("border") == "theme"
	local shell = CreateFrame("Frame", nil, themed and house or parent)
	if themed then
		P.PARTS.housing(self, shell, P.Width(), self:Pixel())
	else
		shell:Hide()
	end
	self.shell = shell
	Pace()

	self.shade = Sliced(root, "BACKGROUND", -8, L.SHADE, L.SHADE_SLICE)

	self.bg = house:CreateTexture(nil, "BACKGROUND")
	self.bg:SetAllPoints()
	-- The look's material over the fill, inside the edge: it shows through the bar's empty part.
	self.surface = UI.LookSurface(house, "BACKGROUND", 1)
	self.surface:SetPoint("TOPLEFT", L.INSET, -L.INSET)
	self.surface:SetPoint("BOTTOMRIGHT", -L.INSET, L.INSET)
	-- A look whose face is its own (a sky) lays it in layers instead (LayMini), from a place of the plate's own: the
	-- layers are made when a look first lays one (Plate:Sky).
	self.seed = { math.random(), math.random() }
	Pace()

	local health = Bar(house)   -- (laid by Arrange)
	self.health = health
	-- Faint fill color on the empty part of the bar.
	health.wash = health:CreateTexture(nil, "BACKGROUND", nil, 1)
	health.wash:SetAllPoints()
	-- Lights up once when threat becomes secure (UpdateColor).
	health.light = health:CreateTexture(nil, "OVERLAY")
	health.light:SetAllPoints()
	health.light:SetColorTexture(1, 1, 1, 1)
	health.light:SetBlendMode("ADD")
	health.light:SetAlpha(0)
	health.light:Hide()
	-- The execute line on a frame of its own over the bar and all that is drawn on it (Plate:Levels): no fill, flash
	-- or mask of the bar's covers it.
	local executeLayer = CreateFrame("Frame", nil, house)
	executeLayer:SetAllPoints(health)
	executeLayer:SetFrameLevel(house:GetFrameLevel() + 4)
	self.executeLayer = executeLayer
	self.execute = executeLayer:CreateTexture(nil, "OVERLAY")
	self.execute:SetColorTexture(1, 1, 1, 0.55)
	self.execute:SetWidth(1)
	self.execute:Hide()

	-- Edge above the bars, text above the edge.
	local rim = CreateFrame("Frame", nil, house)
	rim:SetAllPoints()
	rim:SetFrameLevel(house:GetFrameLevel() + 4)
	self.rim = rim
	self.edge = Sliced(rim, "BORDER", 0, L.EDGE, L.EDGE_SLICE)
	self.edge:SetAllPoints()
	self:Shiny(self.edge, rim, "BORDER", 1)
	-- Forever's border round the bar (LayGame): our line over it, a dark ground under it.
	self.gameBack = house:CreateTexture(nil, "BACKGROUND", nil, 3)
	self.gameBack:Hide()
	self.gameLine = CreateFrame("Frame", nil, rim)
	self.gameLine:Hide()
	Pace()
	-- A look's mini border as files (its miniArt), laid by the plate's own numbers (LayMini): nothing on a nameplate
	-- may be measured, so no housing of the look's. Each side's run stands round the bar itself, on the root (under
	-- the bar, which cuts it clean at its own edge, and under the name over the plate): nothing dark between the two.
	-- A look whose mini border is its rim alone (a bezel: no runs) lays it round the plate, over the bar. Either is
	-- made when a look first lays it (Runs, Plate:LookRim): most looks have neither.
	self.mini = {}
	local over = CreateFrame("Frame", nil, house)
	over:SetAllPoints()
	over:SetFrameLevel(house:GetFrameLevel() + 5)
	self.over = over
	-- The target mark's pieces.
	local marks = CreateFrame("Frame", nil, root)
	marks:SetAllPoints()
	marks:SetFrameLevel(house:GetFrameLevel() + 5)
	self.marks = marks
	self:Levels()
	self.healthText = Text(over, L.TEXT, "RIGHT")
	self.healthText:SetPoint("RIGHT", health, "RIGHT", -L.TEXT_INSET, 0)
	self.over = over

	-- The name has a single anchor so it sizes to its text; neighbors anchor to its ends.
	self.name = Text(root, P.NameSize())
	-- A PvP flag's crest before a player's name (UpdateName): flagged is seen at a glance.
	self.crest = root:CreateTexture(nil, "OVERLAY")
	self.crest:SetPoint("RIGHT", self.name, "LEFT", -L.CREST_GAP, 0)
	self.crest:Hide()
	self.rank = Glyph(root, "wings", L.RANK)
	self.rank:SetPoint("LEFT", self.name, "RIGHT", 1, 0)
	self.rank:Hide()
	self.title = Text(root, L.TITLE)
	self.title:SetPoint("TOP", self.name, "BOTTOM", 0, -L.TITLE_GAP)
	self.title:Hide()

	self.mark = root:CreateTexture(nil, "OVERLAY")
	self.mark:SetTexture(RAID_ICONS)
	self.mark:SetSize(L.MARK, L.MARK)
	self.mark:Hide()

	-- The nameplate's click area, and the room it keeps among other nameplates (Driver.lua).
	self.bounds = CreateFrame("Frame", nil, root)
	self.berth = P.Staked(CreateFrame("Frame", nil, root))
	Pace()

	local parts = P.PARTS
	-- Tag cell and seat textures are built lazily in Plate:Tagged() the first time a tag is assigned.
	parts.seal(self)
	Pace()
	parts.keel(self)
	Pace()
	-- (The cast row is made the first time a cast shows, Cast.lua; the debuff row the first time it is to show,
	-- Auras.Attach.)
	if ns.Doom then ns.Doom.Build(self) end
	self:Levels()   -- (the tag and the seal, made since: over the housing too)

	-- Runs flashes and the gleam; its OnUpdate is set only while one is active.
	self.lights = CreateFrame("Frame", nil, root)
	self.lights.plate = self
	Pace()
	parts.laid(self)
	Pace()
	parts.painted(self)
	-- The housing and all in it (the bars, their art and border) laid out to whole pixels, as the game's plate is:
	-- as a plate grows and shrinks with the camera each edge keeps its pixel. (What shares a middle, the tag's and the
	-- seal's rings, stands outside it.)
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(house, true)
	self.styled, self.arranged = P.styled, P.arranged
	P.all[self] = true
	return self
end

-- Laid out and painted again if the settings or the theme changed while it was out of sight.
function P.Fresh(plate)
	if plate.arranged ~= P.arranged then
		plate.arranged = P.arranged
		plate:Arrange()
	end
	if plate.styled ~= P.styled then
		plate.styled = P.styled
		plate:Paint()
	end
end


-- The tag cell (icon, optional `back` and `face` textures under it and `over` over it, optional count) and
-- the "seat" (the same icon left of a name-only plate's name). A lead's plaque and its ring: BuildPlaque.
-- Three pieces few plates ever wear, each made the first time one does.

-- Breathes while threat is about to change hands (UpdateColor): its alpha alone moves.
function Plate:WarnLight()
	local health = self.health
	if not health.warn then
		health.warn = health:CreateTexture(nil, "OVERLAY", nil, 1)
		health.warn:SetAllPoints()
		health.warn:SetColorTexture(1, 1, 1, 1)
		health.warn:SetBlendMode("ADD")
		health.warn:SetAlpha(0)
	end
	return health.warn
end

-- In range of your finisher: a glow behind the housing (UpdateHealth).
function Plate:FinishGlow()
	if not self.finish then
		local house = self.house
		self.finish = house:CreateTexture(nil, "BACKGROUND", nil, -7)
		self.finish:SetTexture(Shy.Brand.GLOW)
		self.finish:SetBlendMode("ADD")
		self.finish:SetPoint("TOPLEFT", house, "TOPLEFT", -L.FINISH.reach, L.FINISH.rise)
		self.finish:SetPoint("BOTTOMRIGHT", house, "BOTTOMRIGHT", L.FINISH.reach, -L.FINISH.rise)
		self.finish:SetVertexColor(UI.colors.alert[1], UI.colors.alert[2], UI.colors.alert[3], L.FINISH.alpha)
	end
	return self.finish
end

-- Your threat on your target as a number (Threat.lua), past the seal at the bar's left end.
function Plate:ThreatWords()
	if not self.threatText then
		self.threatText = Text(self.over, L.TEXT - 1, "LEFT")
		self:ThreatAt()
	end
	return self.threatText
end

-- Where the number stands: at the bar's left end, or before the health text while the name is in the bar.
function Plate:ThreatAt()
	local text = self.threatText
	if not text then return end
	text:ClearAllPoints()
	if self.nameInside and L.NAME_IN then
		text:SetPoint("RIGHT", self.healthText, "LEFT", -L.NAME_IN.threat, 0)
	else
		text:SetPoint("LEFT", self.health, "LEFT", L.THREAT_TEXT, 0)
	end
end

-- Where a name in the bar ends: short of your threat's number while that shows, else of the health text.
function Plate:NameEnd()
	local inside = L.NAME_IN
	if not (inside and self.nameInside) then return end
	local to = self.threatSaid and self.threatText or self.healthText
	if to == self.nameEnds then return end
	self.nameEnds = to
	self.name:SetPoint("RIGHT", to, "LEFT", -inside.right, 0)
end

function Plate:BuildTag()
	local tag = CreateFrame("Frame", nil, self.root)
	tag:SetPoint("TOPLEFT", self.root, "TOPRIGHT", L.CELL_GAP, 0)
	tag:SetHeight(L.HEALTH)
	tag:Hide()
	tag.art = self:Shiny(tag:CreateTexture(nil, "ARTWORK"), tag, "ARTWORK", 1)
	tag.art:SetPoint("LEFT", L.INSET, 0)   -- inside the edge, like the bar
	tag.art:SetSize(L.TAG - 2 * L.INSET, L.TAG - 2 * L.INSET)
	tag.back = tag:CreateTexture(nil, "BORDER")
	tag.back:SetAllPoints(tag.art)
	tag.back:Hide()
	tag.face = self:Shiny(tag:CreateTexture(nil, "BORDER", nil, 1), tag, "BORDER", 2)
	tag.face:SetAllPoints(tag.art)
	tag.face:Hide()
	tag.over = self:Shiny(tag:CreateTexture(nil, "OVERLAY", nil, 1), tag, "OVERLAY", 2)
	tag.over:SetAllPoints(tag.art)
	tag.over:Hide()
	tag.count = Text(tag, L.TEXT, "LEFT")   -- placed in ArrangeMode
	-- On a full plate the tag is a compartment of the housing, which runs on past the bar to hold it: no fill or edge
	-- of its own, only a seam where the bar's end was (its edge's room), a dark groove and a line of the edge's color,
	-- inside the housing's edge top and foot.
	tag.groove = tag:CreateTexture(nil, "BORDER")
	tag.groove:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
	tag.groove:SetSnapToPixelGrid(true)   -- (a unit is not a whole pixel on a plate: kept to whole ones, it never smears)
	tag.groove:SetTexelSnappingBias(0)
	tag.groove:SetPoint("TOPLEFT", self.root, "TOPRIGHT", -L.INSET, -L.INSET)
	tag.groove:SetPoint("BOTTOMRIGHT", self.root, "BOTTOMRIGHT", -L.INSET + 1, L.INSET)
	tag.seam = self:Shiny(tag:CreateTexture(nil, "BORDER", nil, 1), tag, "BORDER", 2)
	tag.seam:SetColorTexture(1, 1, 1, 1)
	tag.seam:SetSnapToPixelGrid(true)
	tag.seam:SetTexelSnappingBias(0)
	tag.seam:SetPoint("TOPLEFT", tag.groove, "TOPRIGHT")
	tag.seam:SetPoint("BOTTOMRIGHT", tag.groove, "BOTTOMRIGHT", 1, 0)
	tag.groove:Hide()
	tag.seam:Hide()
	self.tag = tag
	self.seat = self.root:CreateTexture(nil, "OVERLAY")
	self.seat:SetSize(L.SEAT, L.SEAT)
	self.seat:SetPoint("RIGHT", self.name, "LEFT", -L.SEAT_GAP, 0)
	self.seat:Hide()
	self.seatBack = self.root:CreateTexture(nil, "OVERLAY", nil, -2)
	self.seatBack:SetAllPoints(self.seat)
	self.seatBack:Hide()
	self.seatFace = self.root:CreateTexture(nil, "OVERLAY", nil, -1)
	self.seatFace:SetAllPoints(self.seat)
	self.seatFace:Hide()
	self.seatOver = self.root:CreateTexture(nil, "OVERLAY", nil, 1)
	self.seatOver:SetAllPoints(self.seat)
	self.seatOver:Hide()
end

-- Lazily constructs the tag cell and name-only seat textures on first tag assignment.
function Plate:Tagged()
	if not self.tag then
		P.PARTS.tag(self)
		self:Levels()
		self.tag.count:SetFontObject(P.Font(L.TEXT))
		local c = self.ringColor
		if c then self.tag.seam:SetVertexColor(c[1], c[2], c[3], 0.3) end
		local shine = self.shine or 0
		if shine > 0 then
			for i = 1, #self.shines do UI.SetShine(self.shines[i], shine) end
		end
	end
	return self.tag
end

-- What few plates ever wear is made the first time one does, not with every plate: a plate is built in the middle of
-- a pull, a frame apiece, and a pull's plates are plain housings. Each maker reads nothing off the plate (it may be
-- on a nameplate by then) and leaves its pieces hidden, as the plate's own are until they are shown.

-- A mini border's eight runs (each side's, and what of it is in your color) for a look that has them as files, on
-- the root: `set` is the housing's (self.mini) or the plaque's (plaque.mini).
local function Runs(self, set)
	if not set.sides then
		local root = self.root
		set.sides, set.keys = {}, {}
		for _, side in ipairs(MINI_SIDES) do
			set.sides[side] = self:Shiny(root:CreateTexture(nil, "BORDER", nil, 0), root, "BORDER", 2)
			set.keys[side] = self:Shiny(root:CreateTexture(nil, "BORDER", nil, 1), root, "BORDER", 3)
			set.sides[side]:Hide()
			set.keys[side]:Hide()
		end
	end
	return set
end

-- A look's rim alone (a bezel: no runs) round the plate, over the bar.
function Plate:LookRim()
	local t = self.lookRim
	if not t then
		t = self:Shiny(self.rim:CreateTexture(nil, "BORDER", nil, 2), self.rim, "BORDER", 3)
		t:SetAllPoints()
		t:Hide()
		self.lookRim = t
	end
	return t
end

-- A plaque's piece: from the ring's middle to past the name's right end, `inset` in from the plaque's edge (anchored
-- to the name's two ends, so it spans the name without measuring it).
local function OnPlaque(self, t, inset)
	local def = L.PLAQUE
	local tall = self.nameSize + def.rise
	local rank = self.rank:IsShown() and L.RANK + 1 or 0
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", self.tag, "CENTER", 0, tall / 2 - inset)
	t:SetPoint("BOTTOMRIGHT", self.name, "RIGHT", def.reach + rank - inset, -tall / 2 + inset)
end

-- The plaque (self.plaque: nil until a plate is a lead's name on one) is a housing as the plate's is, in the look
-- worn: its fill, the look's face over it and the look's edge round it (a look's mini rim, where it has one as
-- files), square in every look, and the ring its mark stands in. On the root, under the name; laid in ArrangeMode,
-- on the ring's middle and the name's right end, so it is never measured. Made in the colors and the look the plate
-- wears now (PaintPlaque).
function Plate:BuildPlaque()
	local plaque, def, root, tag = { mini = {} }, L.PLAQUE, self.root, self:Tagged()
	plaque.fill = root:CreateTexture(nil, "BACKGROUND", nil, -7)
	plaque.surface = UI.LookSurface(root, "BACKGROUND", -6)
	plaque.strip = self:Shiny(Sliced(root, "BORDER", -4, L.EDGE, L.EDGE_SLICE), root, "BORDER", -3)
	plaque.rim = self:Shiny(root:CreateTexture(nil, "BORDER", nil, -2), root, "BORDER", -1)
	plaque.fill:Hide()
	plaque.strip:Hide()
	plaque.rim:Hide()
	tag.ring = self:Shiny(tag:CreateTexture(nil, "BACKGROUND", nil, -2), tag, "BACKGROUND", -1)
	UI.Mipped(tag.ring, def.ring)
	tag.ring:SetAllPoints()
	tag.ring:Hide()
	-- The look's own ring over the steel one's rim (UI.LookRingArt: as UI.LookRing lays it, but colored directly).
	tag.look = {}
	for i, name in ipairs(RING.PARTS) do
		local t = tag:CreateTexture(nil, "BACKGROUND", nil, i)
		-- (Its light is added already: the rest shine over all of it.)
		if name ~= "light" then self:Shiny(t, tag, "BACKGROUND", math.min(6, 4 + i)) end
		t:SetPoint("CENTER")
		if name == "light" then t:SetBlendMode("ADD") end
		t:Hide()
		tag.look[name] = t
	end
	-- A lead's rank: its dragon round the ring.
	tag.dragon = tag:CreateTexture(nil, "BACKGROUND", nil, 7)
	tag.dragon:SetPoint("CENTER")
	tag.dragon:Hide()
	-- The ring's shadow is on the root at the lowest sublevel, so it never covers the name.
	plaque.shade = root:CreateTexture(nil, "BACKGROUND", nil, -8)
	plaque.shade:SetTexture(def.shade)
	plaque.shade:SetPoint("TOPLEFT", tag, "TOPLEFT", -def.shadow, def.shadow - 1)
	plaque.shade:SetPoint("BOTTOMRIGHT", tag, "BOTTOMRIGHT", def.shadow, -def.shadow - 1)
	plaque.shade:Hide()
	plaque.surface:SetShown(false)
	plaque.surface:Dress(1)
	self.plaque = plaque
	-- (A plate that shines already: what is made now shines with it.)
	local shine = self.shine or 0
	if shine > 0 then
		for _, t in ipairs(self.shines) do UI.SetShine(t, shine) end
	end
	self:PaintPlaque()
	local art = self.miniArt
	if art then
		plaque.rim:SetTexture(art.rim)
		plaque.rim:SetTextureSliceMargins(art.rimSlice, art.rimSlice, art.rimSlice, art.rimSlice)
		plaque.rim:SetVertexColor(1, 1, 1, 1)
	end
	return plaque
end

-- The plaque's theme colors and its edge's art, as the housing's (Paint); its edge in the color the housing's wears.
function Plate:PaintPlaque()
	local plaque = self.plaque
	local panel = UI.colors.panel
	plaque.fill:SetColorTexture(panel[1], panel[2], panel[3], 1)
	if self.edgeFile then
		plaque.strip:SetTexture(self.edgeFile)
		plaque.strip:SetTextureSliceMargins(self.edgeSlice, self.edgeSlice, self.edgeSlice, self.edgeSlice)
	end
	local c = self.ringColor
	if c then plaque.strip:SetVertexColor(c[1], c[2], c[3]) end
end

-- The housing's sky, and the plaque's: a look's own face in layers.
function Plate:Sky()
	local sky = self.sky
	if not sky then
		sky = FaceSet(self.house, 3)
		for _, t in ipairs(sky) do
			t:SetPoint("TOPLEFT", L.INSET, -L.INSET)
			t:SetPoint("BOTTOMRIGHT", -L.INSET, L.INSET)
		end
		self.sky = sky
	end
	return sky
end
function Plate:PlaqueSky()
	local plaque = self.plaque
	local sky = plaque.sky
	if not sky then
		sky = FaceSet(self.root, -4)
		for _, t in ipairs(sky) do OnPlaque(self, t, L.INSET) end
		plaque.sky = sky
	end
	return sky
end

-- A rank's seal (L.SEAL): on a frame over the housing, a ring with the level in it and the rank's dragon round it.
-- Its frame with every plate (its level is the housing's, read while the plate is no nameplate's); what stands in
-- it the first time a ranked unit has the plate (Plate:Sealed).
-- The face under the rim wears the level's color (UpdateSeal) and the level is white on it. Face, rim, dragon and
-- skull share one middle (UI.Concentric: snapped to the pixel grid each by its own size, they can stand a pixel
-- apart). The level has no drop shadow, and its ink stands on the seal's middle (Theme.Centre).
function Plate:BuildSeal()
	local seal = CreateFrame("Frame", nil, self.root)
	seal:SetFrameLevel(self.house:GetFrameLevel() + 6)
	seal:SetSize(L.SEAL, L.SEAL)
	seal:SetPoint("CENTER", self.root, "LEFT", L.SEAL_AT, 0)
	seal:Hide()
	self.seal = seal
end
function Plate:Sealed()
	local seal = self.seal
	if not seal.ring then
		seal.face = seal:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(seal.face, L.SEAL_FACE)
		seal.face:SetAllPoints()
		seal.ring = seal:CreateTexture(nil, "BORDER")
		UI.Mipped(seal.ring, L.SEAL_RIM)
		seal.ring:SetAllPoints()
		seal.dragon = seal:CreateTexture(nil, "ARTWORK")
		seal.dragon:SetPoint("CENTER")
		seal.level = Text(seal, L.SEAL_TEXT, "CENTER")
		seal.level:SetShadowOffset(0, 0)
		seal.level:SetShadowColor(0, 0, 0, 0)
		seal.level:SetTextColor(C.name[1], C.name[2], C.name[3])
		Theme.Centre(seal.level, seal, 0, 0, nil, true)
		seal.skull = Glyph(seal, "skull", L.RANK)
		seal.skull:SetPoint("CENTER")
		UI.Concentric(seal.face, seal.ring, seal.dragon, seal.skull)
		local e = self.ringColor or Skin.colors.metal
		seal.ring:SetVertexColor(e[1], e[2], e[3])
	end
	return seal
end

-- The rank's dragon on a texture round a circle `size` across; hides it for no rank.
local function Dragon(t, rank, size)
	local art = UI.RankDragon(rank, size)
	t:SetShown(art ~= nil)
	if not art then return end
	UI.Mipped(t, art.file)
	t:SetSize(art.span, art.span)
end

-- Target mark pieces: four corner brackets and the three parts of the top line (db.target picks which). Made the
-- first time a mark in either style shows on the plate.
local LINE_KEYS = { "left", "right", "mid" }
function Plate:BuildTarget()
	local corner, line, over = L.CORNER, L.LINE, self.marks
	self.corners, self.line, self.pieces = {}, {}, {}
	for i = 1, 4 do   -- top left, top right, bottom left, bottom right
		local t = over:CreateTexture(nil, "ARTWORK")
		UI.Mipped(t, i <= 2 and corner.top or corner.bottom)
		if i % 2 == 0 then t:SetTexCoord(1, 0, 0, 1) end   -- right side: mirrored
		t:SetSize(corner.size, corner.size)
		t:Hide()
		self.corners[i] = t
		self.pieces[#self.pieces + 1] = t
	end
	for i = 1, 3 do
		local key = LINE_KEYS[i]
		local t = over:CreateTexture(nil, "ARTWORK")
		UI.Mipped(t, key == "mid" and line.mid or line.ending)
		if key == "right" then t:SetTexCoord(1, 0, 0, 1) end
		if key ~= "mid" then t:SetSize(line.w, line.h) end
		t:Hide()
		self.line[key] = t
		self.pieces[#self.pieces + 1] = t
	end
	self.line.mid:SetPoint("TOPLEFT", self.line.left, "TOPRIGHT")
	self.line.mid:SetPoint("BOTTOMRIGHT", self.line.right, "BOTTOMLEFT")
	self:LayTarget()
end

-- The mark's pieces round the housing and its run past the bar (self.reach). Laid with the plate (Arrange).
function Plate:LayTarget()
	local corners = self.corners
	if not corners then return end
	local root, right, corner, line = self.root, self.reach or 0, L.CORNER, L.LINE
	local out = corner.gap + corner.t   -- a bracket's outer edge, measured from the plate
	for _, t in ipairs(corners) do t:ClearAllPoints() end
	corners[1]:SetPoint("TOPLEFT", root, "TOPLEFT", -out, out)
	corners[2]:SetPoint("TOPRIGHT", root, "TOPRIGHT", right + out, out)
	corners[3]:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", -out, -out)
	corners[4]:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", right + out, -out)
	self.line.left:ClearAllPoints()
	self.line.right:ClearAllPoints()
	self.line.left:SetPoint("BOTTOMLEFT", root, "TOPLEFT", line.inset, -1)
	self.line.right:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", right - line.inset, -1)
end

-- The mark (db.target). Left on "look" it is the nameplate style's say, else your target's colors lifted.
function P.MarkOf(mark)
	if mark == "look" then return Theme.StylePart("plates", "target") or "lift" end
	return mark
end
local function MarkStyle()
	return P.MarkOf(ns.T.db.target)
end

-- The keel and its combo pips. Each pip is four textures: well (always shown), fill and glow (lit by a
-- point), and an additive white flash. Colors come from Theme.Combo. Stack sets the keel's height.
function Plate:BuildKeel()
	local K, def = L.KEEL, L.COMBO
	local keel = CreateFrame("Frame", nil, self.house)
	keel:SetFrameLevel(self.house:GetFrameLevel() + 2)   -- (over the look's housing: Plate:Levels)
	keel:SetPoint("TOP", self.root, "BOTTOM", 0, 1)   -- overlaps the housing's edge by 1 so they share it (under the bar)
	keel:SetSize(K.width, K.foot)
	keel:Hide()
	keel.art = keel:CreateTexture(nil, "BACKGROUND")
	keel.art:SetAllPoints()
	keel.art:SetTexture(K.art)
	keel.art:SetTextureSliceMargins(K.slice, K.top, K.slice, K.slice)
	-- On the root, so the keel's shadow lies under the housing too.
	keel.shade = Sliced(self.root, "BACKGROUND", -8, L.SHADE, L.SHADE_SLICE)
	keel.shade:SetPoint("TOPLEFT", keel, "TOPLEFT", -L.SHADE_REACH, L.SHADE_REACH - 1)
	keel.shade:SetPoint("BOTTOMRIGHT", keel, "BOTTOMRIGHT", L.SHADE_REACH, -L.SHADE_REACH - 1)
	keel.shade:Hide()
	self.keel = keel

	local combo = CreateFrame("Frame", nil, keel)
	combo:SetPoint("TOPLEFT")
	combo:SetPoint("TOPRIGHT")
	combo:SetHeight(def.row)
	combo:Hide()
	combo.pips, combo.flashes, combo.gleam = {}, {}, 0
	self.combo = combo
	-- (A class that builds points has them from the start, so a change of target makes nothing. Anyone else's are
	-- made the first time the row shows: UpdateCombo.)
	if P.COMBO_CLASSES[playerClass] then
		Pace()
		P.Pips(combo)
	end
end

-- The combo row's pips, made once, laid to whole pixels as the rest of the housing is (Create).
P.COMBO_CLASSES = { ROGUE = true, DRUID = true }
function P.Pips(combo)
	local K, def = L.KEEL, L.COMBO
	local first = (K.width - (def.count * def.w + (def.count - 1) * def.gap)) / 2
	for i = 1, def.count do
		local r, g, b = Theme.Combo(i, def.count)
		local pip = {}
		pip.well = combo:CreateTexture(nil, "ARTWORK")
		pip.well:SetPoint("TOPLEFT", first + (i - 1) * (def.w + def.gap), -def.top)
		pip.well:SetSize(def.w, def.h)
		UI.Mipped(pip.well, def.well)
		pip.well:SetVertexColor(0.05 + r * 0.26, 0.05 + g * 0.26, 0.05 + b * 0.26)
		pip.glow = combo:CreateTexture(nil, "ARTWORK", nil, 1)
		pip.glow:SetPoint("TOPLEFT", pip.well, "TOPLEFT", -def.glow, def.glow)
		pip.glow:SetPoint("BOTTOMRIGHT", pip.well, "BOTTOMRIGHT", def.glow, -def.glow)
		pip.glow:SetTexture(def.light)
		pip.glow:SetBlendMode("ADD")
		pip.glow:SetVertexColor(r * 0.6, g * 0.6, b * 0.6)   -- additive blend: darker means fainter
		pip.glow:SetAlpha(0)
		pip.fill = combo:CreateTexture(nil, "ARTWORK", nil, 2)
		pip.fill:SetAllPoints(pip.well)
		UI.Mipped(pip.fill, def.pip)
		pip.fill:SetVertexColor(r, g, b)
		pip.fill:SetAlpha(0)
		pip.flash = combo:CreateTexture(nil, "OVERLAY")
		pip.flash:SetAllPoints(pip.well)
		UI.Mipped(pip.flash, def.pip)
		pip.flash:SetBlendMode("ADD")
		pip.flash:SetAlpha(0)
		combo.pips[i] = pip
	end
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(combo, true)
end

-- Layout and theme colors

-- Which settings a plate goes by: "enemy" (anything you can fight, and a plate with no unit yet), "player" (a
-- friendly player), "npc" (a friendly NPC, pet or totem) or "pet" (your own, while it has its plate: db.ownPet).
function Plate:Kind()
	local R, unit = self.read, self.unit
	if not unit or not self:IsFriend() then return "enemy" end
	if R.IsPlayer(unit) == true then return "player" end
	if ns.T.db.ownPet and R.Minion(unit) == "mine" then return "pet" end
	return "npc"
end

-- The kind's size, width, name size and health text: db itself for an enemy, else db.player, db.npc or db.pet.
function Plate:Look()
	local db, kind = ns.T.db, self.kind
	return kind and kind ~= "enemy" and db[kind] or db
end

-- The plate's kind read again (a new unit, or one that changed sides), and laid out again where its sizes
-- differ. A plate the game guards in a fight waits for its end (P.fitting).
function Plate:Fit()
	self.kind = self:Kind()
	local swell, was = self.swell, self.scaled
	self:Swell()
	local look = self:Look()
	if P.Width(look) == self.width and P.NameSize(look) == self.nameSize and self:Scale() == self.scaled then return end
	if InCombatLockdown() and self.root:IsProtected() then
		P.fitting = true
		return
	end
	self:Arrange()
	-- Targeted or let go in plain sight: it glides to its new size. (Laid out for that already: only the scale moves.)
	if swell and swell ~= self.swell and was and not self.fresh then
		self.swelling = { from = was / self.scaled, at = 0 }
		self:Animate()
	end
end

-- How the plate is sized for its unit and your target (P.Grows, P.Small). `swell`: its size now, as a share. `rest`:
-- the same while it isn't your target. `minor`: its unit has a small plate. `bare`: it is small now, its bar alone.
-- A name is never small. A target the game keeps secret isn't grown.
function Plate:Swell()
	local R, unit = self.read, self.unit
	if not unit then
		self.swell, self.rest, self.minor, self.bare = 1, 1, false, false
		return
	end
	local info = self.tagInfo
	local minor = self.kind == "enemy" and P.Small() and R.Minor(unit) and not (info and info.lead)
		and not ((ns.T.db.calm or self.behind) and not R.Fighting(unit)) or false
	local rest = minor and ns.Game.Simple() or 1
	local target, secret = R.IsTarget(unit)
	target = not secret and target
	self.swell = target and (P.Grows() and ns.Game.Selected() or 1) or rest
	self.rest, self.minor, self.bare = rest, minor, minor and not target
end

-- A small plate has no name, number or debuffs until you target it. (Told once the mode is picked: UpdateMode.)
function Plate:Strip()
	local stripped = self.bare and self.mode == "full" or false
	if stripped == (self.stripped or false) then return end
	self.stripped = stripped
	self.name:SetShown(not stripped)
	self.rank:SetAlpha(stripped and 0 or 1)
	if self.unit and self.mode == "full" then self:WriteHealth(self.healthText) end
	if self.unit and not self.fresh then ns.Auras.Attach(self) end
end

-- The whole plate's size: the kind's, times the game's own Size setting (Game.Size), and its swell.
function Plate:Scale()
	return self:Look().scale * ns.Game.Size() * (self.swell or 1)
end

-- The interface's scale times the plate's (it doesn't take its nameplate's: Create). `share`: part of the way there.
function Plate:Size(share)
	self.root:SetScale(UIParent:GetEffectiveScale() * self:Scale() * (share or 1))
end

-- A plate's width and height at `per` pixels a unit. (Round a style's art the bar itself is whole pixels: the art is
-- laid to it by the pixel, LayArt.)
local function Across(width, per)
	local barW, barH = P.ArtBar(width, per)
	if not (barW and P.Part("border") == "game") then return width, L.HEALTH end
	local inset = L.Px(L.INSET, per)
	return barW / per + 2 * inset, barH / per + 2 * inset
end

-- Applies every setting that affects size, position or font.
function Plate:Arrange()
	local look = self:Look()
	local root, health = self.root, self.health
	local width = P.Width(look)
	self.width, self.nameSize, self.scaled = width, P.NameSize(look), self:Scale()
	self:Size()
	-- The bar by two corners, each the edge's whole pixels in from the plate's (laid to whole pixels: Create), so
	-- the frame meets it alike on every side. (Its end by the root's: a tag's compartment runs the housing on past it.)
	local per = self:Pixel()
	local inset = L.Px(L.INSET, per)
	root:SetSize(Across(width, per))
	health:ClearAllPoints()
	health:SetPoint("TOPLEFT", root, "TOPLEFT", inset, -inset)
	health:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -inset, inset)
	self:LayMini()
	self:LayGame()

	self.name:SetFontObject(P.Font(self.nameSize))
	self.nameSized = self.nameSize   -- (a pet's name is smaller: UpdateName)
	self.title:SetFontObject(P.Font(L.TITLE))
	self.healthText:SetFontObject(P.Font(L.HEALTH_TEXT or L.TEXT))
	self.healthText:ClearAllPoints()
	self.healthText:SetPoint("RIGHT", health, "RIGHT", -L.TEXT_INSET, 0)
	if self.tag then self.tag.count:SetFontObject(P.Font(L.TEXT)) end
	P.MeasureDigit()

	self.execute:ClearAllPoints()
	local share = self.read.Finisher() or L.EXECUTE
	self.execute:SetPoint("TOP", health, "TOPLEFT", L.Fill(width, per) * share, 0)
	self.execute:SetPoint("BOTTOM", health, "BOTTOMLEFT", L.Fill(width, per) * share, 0)

	self:NameIn(self.mode == "full" and L.NAME_IN)   -- (before the debuff row, which stands over the name)
	ns.Cast.Arrange(self)
	ns.Auras.Arrange(self)
	if ns.Doom then ns.Doom.Arrange(self) end
	-- Laid out again whatever it shows. (What was kept is forgotten in place: a new table each time is garbage.)
	if self.shape then self.shape.mode = nil end
	self.moved = false
	self:ArrangeMode()
	ns.Cast.Paint(self)   -- db.casts may have changed
end

-- Sizes the keel to its rows: combo points, plus the cast row scaled by self.castGrow (Cast.lua). Hidden when empty.
-- Only what changed is told: every plate is stacked again on a target change and each frame of a cast's reveal.
function Plate:Stack()
	local keel = self.keel
	local up = self.combo.up == true
	local holding = (up or self.casting) and true or false
	local rows = up and L.COMBO.row or 0
	-- (A nameplate style's own cast row hangs under the keel, not in it: the keel's tray is for the combo points.)
	local own = L.CAST_ROW ~= nil
	if self.casting and not own then rows = rows + L.CAST * (self.castGrow or 1) end
	local tray = not own or up
	local shade = holding and tray and self.mode == "full"
	local height = rows + L.KEEL.foot
	if holding ~= self.keelHolds then
		self.keelHolds = holding
		keel:SetShown(holding)
	end
	if tray ~= self.keelTray then
		self.keelTray = tray
		keel.art:SetShown(tray)
	end
	if own and self.cast then ns.Cast.Place(self) end
	if shade ~= self.keelShades then
		self.keelShades = shade
		keel.shade:SetShown(shade)
	end
	if height ~= self.keelHeight then
		self.keelHeight = height
		keel:SetHeight(height)
	end
end

-- Whether a tag is drawn in its square form (info.flat): in the compartment of a full plate's housing, where it has
-- one. A ring and a plain name keep the round mark.
local function Boxed(self, info)
	return info.flat ~= nil and self.mode == "full"
end

-- Layout that depends on the mode and the tag: name, tag, plaque, raid mark, bounds, shadow, target marks.
-- What ArrangeMode lays out goes by these alone: a plate given a unit like the last one's (every plate a pull
-- brings) keeps its layout. Arrange forgets it.
local function Shape(self, info, db)
	local shape = self.shape or {}
	self.shape = shape
	-- (A tag's shape: its width, and which of its pieces it has. -1: no tag.)
	local wide = info and L.TagWidth(info.count) or -1
	local lead, back = info ~= nil and info.lead == true, info ~= nil and info.back ~= nil
	local face, over = info ~= nil and info.face ~= nil, info ~= nil and info.over ~= nil
	local rank, title = self.rank:IsShown() and true or false, self.title:IsShown() and true or false
	local same = shape.mode == self.mode and shape.wide == wide and shape.lead == lead and shape.back == back
		and shape.face == face and shape.over == over and shape.rank == rank and shape.title == title
		and shape.size == self.nameSize and shape.width == self.width
	shape.mode, shape.wide, shape.lead, shape.back, shape.face, shape.over = self.mode, wide, lead, back, face, over
	shape.rank, shape.title, shape.size, shape.width = rank, title, self.nameSize, self.width
	return same
end

-- The room the plate keeps among other nameplates, for the game's stacking. Steady: it goes by the settings and
-- by what the unit is, never by what shows this moment, so a cast, a debuff or a new target moves no plate.
-- A full plate's is all of it (db.room "all"): the row of debuffs over the name where the unit gets one (a plate
-- with no unit yet is taken for an enemy's, as most are) and the cast row under the housing; or its name and
-- bar alone ("bar"), as the click area. A name's is its click area. Told only when it changes.
-- From the housing's top to the foot of the name: past what the theme's border grows out of the plate's edge (a string
-- of lights, a vine: UI.LookMargin, kept by LayMini), so the name never stands in it.
function Plate:NameGap()
	return L.NAME_GAP + (self.lookMargin or 0)
end

function Plate:Berth()
	local db, pad, berth = ns.T.db, L.BERTH, self.berth
	local kept = self.berthAt
	if not kept then
		kept = {}
		self.berthAt = kept
	end
	-- (db.stackTall: the room made taller by that share, half over and half under. The game's stacking lets plates
	-- pile up from steep camera angles; a taller room holds them further apart.)
	local tall = db.stackTall or 1
	if self.mode ~= "full" then
		local more = (self.nameSize + 2 * pad.air) * (tall - 1) / 2
		if kept.full == false and kept[1] == more then return end
		kept.full, kept[1] = false, more
		berth:ClearAllPoints()
		berth:SetPoint("TOPLEFT", self.bounds, "TOPLEFT", 0, more)
		berth:SetPoint("BOTTOMRIGHT", self.bounds, "BOTTOMRIGHT", 0, -more)
		return
	end
	-- (A small plate's is its bar's and its cast row's: the rest comes only while you target it.)
	local minor = self.minor
	local top, foot = ((self.nameInside or minor) and 0 or self:NameGap() + self.nameSize) + pad.air, pad.foot
	if self.title:IsShown() then top = top + L.TITLE + L.TITLE_GAP end   -- (a friend's guild under the name)
	local side = 0
	if db.room == "all" then
		-- (Asked once: whether a unit is a friend takes several calls to the game.)
		local foe = not minor and (db.auras or db.steal or db.control) and not (self.unit ~= nil and self:IsFriend())
		if foe and (db.auras or db.steal) then top = top + ns.Game.Rise() + L.AURA_H * ns.Auras.Scale() end
		local row = L.CAST_ROW
		if db.casts then foot = (row and row.gap + row.bar + row.icon or L.CAST + L.KEEL.foot - 1) + pad.air end
		-- Crowd control left of the bar, on its middle: its width, and its height over and under the bar.
		if foe and db.control then
			local wide, high = self:Side()
			side = self:Reach() + L.AURA_GAP + wide
			local over = (high - L.HEALTH) / 2 + pad.air
			top, foot = math.max(top, over), math.max(foot, over)
		end
	end
	local grow = (top + L.HEALTH + foot) * (tall - 1) / 2
	top, foot = top + grow, foot + grow
	local right = self.reach or 0
	local more = (self.width + 2 * pad.side + right + side) * (pad.wide - 1) / 2
	local left = pad.side + side + more
	right = right + pad.side + more
	-- Grown for your target, it keeps the room it had: `f` takes the growth back out of each reach. (The plate
	-- stands L.LIFT over its nameplate's foot in its own scale, so that grows too.)
	local f = (self.rest or 1) / (self.swell or 1)
	if f ~= 1 then
		local per = self:Pixel()
		local w, h = Across(self.width, per)
		local restW, restH = Across(self.width, per and per * f)
		left, right = (left + restW / 2) * f - w / 2, (right + restW / 2) * f - w / 2
		top = (L.LIFT + restH + top) * f - L.LIFT - h
		foot = L.LIFT - (L.LIFT - foot) * f
	end
	if kept.full and kept[1] == left and kept[2] == right and kept[3] == top and kept[4] == foot then return end
	kept.full, kept[1], kept[2], kept[3], kept[4] = true, left, right, top, foot
	berth:ClearAllPoints()
	berth:SetPoint("TOPLEFT", self.root, "TOPLEFT", -left, top)
	berth:SetPoint("BOTTOMRIGHT", self.root, "BOTTOMRIGHT", right, -foot)
end

-- The name in the bar is the frame's over the bar: the bar would cover one of the plate's own.
function Plate:NameIn(inside)
	inside = inside and true or false
	if inside == (self.nameInside or false) then return end
	self.nameInside = inside
	if not inside then self.nameLift, self.nameEnds = nil, nil end
	self.name:SetParent(inside and self.over or self.root)
	self.name:SetJustifyH(inside and "LEFT" or "CENTER")
	self:ThreatAt()
	-- (The debuff row stands over the name: over the plate now, or over the name again.)
	if self.auras or self.auraSample then ns.Auras.Arrange(self) end
end

-- Where the raid mark, a rank's seal and a PvP flag's crest stand on a full plate: the mark right of everything, the
-- seal on the housing's left end, the crest before the name. A nameplate style may stand them in a row left of the
-- bar instead (L.BESIDE): the mark against the bar, the seal against that, then the crest. Told when one comes or goes.
function Plate:Beside()
	local def = self.mode == "full" and L.BESIDE or nil
	local seal, crest, mark = self.seal, self.crest, self.mark
	if not def then
		if self.besided then
			self.besided, self.besideReach = nil, nil
			seal:SetScale(1)
			seal:ClearAllPoints()
			seal:SetPoint("CENTER", self.root, "LEFT", L.SEAL_AT, 0)
			crest:ClearAllPoints()
			crest:SetPoint("RIGHT", self.name, "LEFT", -L.CREST_GAP, 0)
			mark:SetSize(L.MARK, L.MARK)
			ns.Auras.Side(self)
		end
		return
	end
	self.besided = true
	local to, reach = self.health, 0
	mark:SetSize(def.mark, def.mark)
	mark:ClearAllPoints()
	mark:SetPoint("RIGHT", to, "LEFT", 0, 0)
	if self.marked then to, reach = mark, def.mark end
	-- (The seal at the style's size. Its dragon reaches past its ring: the dragon meets what is before it.)
	local scale = def.seal or 1
	local past = self.sealReach and math.max(0, self.sealReach - L.SEAL / 2) * scale or 0
	seal:SetScale(scale)
	seal:ClearAllPoints()
	seal:SetPoint("RIGHT", to, "LEFT", -(def.gap + past) / scale, 0)
	crest:ClearAllPoints()
	if self.sealRank then
		to, reach = seal, reach + def.gap + L.SEAL * scale + 2 * past
		crest:SetPoint("RIGHT", to, "LEFT", -def.gap - past, 0)
	else
		crest:SetPoint("RIGHT", to, "LEFT", -def.gap, 0)
	end
	if self.crestShown then reach = reach + def.gap + L.CREST end
	-- (From the housing's end, which is its edge past the bar's.)
	reach = reach > 0 and reach - L.INSET or nil
	if reach ~= self.besideReach then
		self.besideReach = reach
		ns.Auras.Side(self)
		if self.berthAt then self:Berth() end
	end
end

function Plate:ArrangeMode()
	local db = ns.T.db
	local root, house = self.root, self.house
	local full = self.mode == "full"
	local info = self.tagInfo
	if full and self.unit ~= nil and P.Part("border") == "theme" and not self.shell.shyLook then self:LayMini() end
	self:LayGame()   -- (the game's art: a full plate's only)
	if Shape(self, info, db) then
		self:Berth()
		self:Stack()
		return
	end
	local plaqued = not full and info ~= nil and info.lead == true
	self.plaqued = plaqued
	if plaqued and not self.plaque then self:BuildPlaque() end
	if info and not self.tag then self:Tagged() end
	house:SetShown(full)
	self.shade:SetShown(full or plaqued)
	self:ShowMini()

	-- Plaque height comes from the name's font size: the text's height can't be measured.
	local plaque, def = self.plaque, L.PLAQUE
	local tall = self.nameSize + def.rise
	local round = tall + def.round
	self.round = round
	self:LayPlaque()

	-- The tag is a cell on a full plate, the ring on a plaque, and only the seat icon on a plain name.
	local tag, seat = self.tag, self.seat
	local celled = info ~= nil and (full or plaqued)
	self.celled = celled
	-- (Square in a compartment, round in a ring: painted again where the mode changed which.)
	if info ~= nil and Boxed(self, info) ~= self.boxed then self:PaintTag() else self:TintTag() end
	local right = 0
	if tag then
		tag:SetShown(celled)
		-- (No seam beside a style's art round the bar: the tag stands outside it.)
		local seamed = not plaqued and not (L.ART and P.Part("border") == "game")
		tag.groove:SetShown(seamed)
		tag.seam:SetShown(seamed)
		tag.count:SetShown(not plaqued)
		if tag.ring then tag.ring:SetShown(plaqued) end
		seat:SetShown(info ~= nil and not celled)
		self.seatBack:SetShown(info ~= nil and not celled and info.back ~= nil)
		self.seatFace:SetShown(info ~= nil and not celled and info.face ~= nil)
		self.seatOver:SetShown(info ~= nil and not celled and info.over ~= nil)
		tag:ClearAllPoints()
		tag.art:ClearAllPoints()
		if plaqued then
			tag:SetPoint("CENTER", self.name, "LEFT", -(def.gap + round / 2), 0)
			tag:SetSize(round, round)
			tag.art:SetPoint("CENTER")
			local across = info.back and def.face or def.art   -- a two-texture icon fills the ring
			tag.art:SetSize(across, across)
			-- From the ring's middle to past the name's right end.
			OnPlaque(self, plaque.fill, 0)
			OnPlaque(self, plaque.strip, 0)
			OnPlaque(self, plaque.rim, 0)
			OnPlaque(self, plaque.surface, L.INSET)
			if plaque.sky then
				for _, t in ipairs(plaque.sky) do OnPlaque(self, t, L.INSET) end
			end
		else
			-- Whole pixels through it all, so the picture and the count stand sharp whatever the count's digits.
			local per = self:Pixel()
			local count = info and info.count and tostring(info.count)
			local gap, art, _, width = L.TagParts(count, per)
			local edge = L.Px(L.CELL_GAP, per)
			-- The compartment: from the bar's end, the tag's width and the housing's edge past it.
			tag:SetPoint("TOPLEFT", root, "TOPRIGHT", 0, 0)
			tag:SetSize(width + edge, L.HEALTH)
			tag.art:SetPoint("TOPLEFT", gap, -L.Px((L.HEALTH - art) / 2, per))   -- a gap past the seam, on the middle
			tag.art:SetSize(art, art)
			if info and full then right = width + edge end
			self:PlaceCount()
		end
	end

	-- The housing runs on past the bar to hold a tag (its compartment); laid again only when that changes.
	if right ~= self.reach then
		self.reach = right
		house:ClearAllPoints()
		house:SetPoint("TOPLEFT", root, "TOPLEFT")
		house:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", right, 0)
		self:LayHousing()
	end

	local corner, line = L.CORNER, L.LINE
	local out = corner.gap + corner.t   -- a bracket's outer edge, measured from the plate

	self.name:ClearAllPoints()
	self.mark:ClearAllPoints()
	self.bounds:ClearAllPoints()
	if full then
		-- A friend's guild between the name and the bar (UpdateName), raising the name.
		local rise = 0
		if self.title:IsShown() then
			rise = L.TITLE + L.TITLE_GAP
			self.title:ClearAllPoints()
			self.title:SetPoint("BOTTOM", root, "TOP", 0, self:NameGap())
		end
		-- (A nameplate style may say where the name stands: L.NAME_AT = { point, the plate's point, x, y }, or in the
		-- bar, L.NAME_IN: from its left end to the health text, cut short there.)
		local at, inside = L.NAME_AT, L.NAME_IN
		self:NameIn(inside)
		if inside then
			self.name:SetPoint("LEFT", self.health, "LEFT", inside.left, 0)
			self.nameEnds = nil
			self:NameEnd()
			-- (The debuff row stands over the plate then, and over a friend's guild on it.)
			local lift = rise > 0 and rise + self:NameGap() or 0
			if lift ~= (self.nameLift or 0) then
				self.nameLift = lift
				if self.auras or self.auraSample then ns.Auras.Arrange(self) end
			end
		elseif at then
			self.name:SetPoint(at[1], root, at[2], at[3], at[4] + rise)
		else
			self.name:SetPoint("BOTTOM", root, "TOP", 0, self:NameGap() + rise)
		end
		-- The raid mark leaves room for a bracket, so it doesn't move when the unit is targeted.
		self.mark:SetPoint("LEFT", root, "RIGHT", right + out + L.MARK_GAP, 0)
		if inside then
			-- (A click lands on the bar and a little round it.)
			local x, y = inside.click[1], inside.click[2]
			self.bounds:SetPoint("TOPLEFT", self.health, "TOPLEFT", -x, y + rise)
			self.bounds:SetPoint("BOTTOMRIGHT", self.health, "BOTTOMRIGHT", x + right, -y)
		else
			self.bounds:SetPoint("TOPLEFT", root, "TOPLEFT", -4, self:NameGap() + rise + self.nameSize + 2)
			self.bounds:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 4 + right, -3)
		end
	else
		self:NameIn(false)
		-- Name only: the name sits low, raised by the title line when there is one.
		local over = plaqued and math.ceil(def.rise / 2) or 0   -- plaque overhang above and below the name
		-- The ring reaches lower than the strip, and a title wider than the name must clear it.
		local foot = plaqued and math.ceil((def.rise + def.round) / 2) or 0
		-- (A plaque wears the look's border too: the line under it and the mark over it keep clear of that.)
		local clear = plaqued and (self.lookMargin or 0) or 0
		local rise = self.title:IsShown() and (L.TITLE + L.TITLE_GAP + foot + clear) or 0
		self.name:SetPoint("BOTTOM", root, "BOTTOM", 0, L.NAME_LIFT - L.LIFT + rise)
		self.title:ClearAllPoints()
		self.title:SetPoint("TOP", self.name, "BOTTOM", 0, -L.TITLE_GAP - foot - clear)
		self.mark:SetPoint("BOTTOM", self.name, "TOP", 0, 2 + over + clear)
		-- The name's width can't be measured, so the click area is a fixed size: the name, and the line under it.
		self.bounds:SetPoint("BOTTOM", root, "BOTTOM", 0, L.NAME_LIFT - L.LIFT - 2)
		self.bounds:SetSize(math.min(self.width, 96), self.nameSize + 6 + rise)
	end
	self:Beside()

	local reach = L.SHADE_REACH
	self.shade:ClearAllPoints()
	if plaqued then
		-- Under the strip only; the ring has its own shadow.
		local rank = self.rank:IsShown() and L.RANK + 1 or 0
		self.shade:SetPoint("TOPLEFT", tag, "RIGHT", -reach, tall / 2 + reach - 1)
		self.shade:SetPoint("BOTTOMRIGHT", self.name, "RIGHT", def.reach + rank + reach, -tall / 2 - reach - 1)
	else
		self.shade:SetPoint("TOPLEFT", root, "TOPLEFT", -reach, reach - 1)
		self.shade:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", right + reach, -reach - 1)
	end

	self:LayTarget()

	self:Berth()
	self:Stack()
end

-- Sets every theme color; called again on SHY_THEME. On a color-only change (look, look options, parts and scale
-- unchanged), repaints colors in place without re-laying the housing or reading UI.LookBorder.
function Plate:Paint()
	-- The palette's tables changed in place: what was told last is told again. (The keel's kept color is forgotten in
	-- place, its table kept.)
	self.edgeColor, self.markShown = false, -1
	if self.keelColor then self.keelColor[1] = nil end
	if self.said then self.said.glyphColor = nil end
	local panel = UI.colors.panel
	self.bg:SetColorTexture(panel[1], panel[2], panel[3], 1)
	if not self.faced then
		self.faced = true
		self.surface:Dress(1)
	end
	local look, stamp = Theme.Look(), Theme.LookStamp()
	local border, bar, font = P.Part("border"), P.Part("bar"), P.Part("font")
	local gameStyle = (bar == "game" or border == "game") and (L.ART or P.GameStyle()) or false
	local per = self:Pixel()
	local pc = self.paintCache
	local colorOnly = pc[1] == look and pc[2] == stamp and pc[3] == border
		and pc[4] == bar and pc[5] == font and pc[6] == gameStyle and pc[7] == per
	if colorOnly then
		if self.plaque then self:PaintPlaque() end
		self:TintAccent()
		if self.gameLined then self:TintGame() end
		local ink = self.titleInk or UI.colors.head
		self.titleInk = ink
		self.title:SetTextColor(ink[1], ink[2], ink[3])
		if (self.quiet or self.minion == "mine") and self.unit and self.read.Exists(self.unit) then self:UpdateName() end
		self:TintTag()
		ns.Cast.Paint(self)
		ns.Auras.Paint(self)
		if ns.Doom then ns.Doom.Paint(self) end
		if self.unit then
			self:UpdateEdge()
			self:UpdateTarget()
		end
		return
	end
	pc[1], pc[2], pc[3], pc[4], pc[5], pc[6], pc[7] = look, stamp, border, bar, font, gameStyle, per
	local file, slice = L.EDGE, L.EDGE_SLICE
	if not UI.LookSays("forged", look) and not UI.LookSays("miniArt", look) then
		local edge = UI.KeyMake(look).edge
		file, slice = edge[1], math.min(edge[2], L.EDGE_MOST)
	end
	if file ~= self.edgeFile or slice ~= self.edgeSlice then
		self.edgeFile, self.edgeSlice = file, slice
		self.edge:SetTexture(file)
		self.edge:SetTextureSliceMargins(slice, slice, slice, slice)
	end
	if self.plaque then self:PaintPlaque() end
	if self.font ~= nil and self.font ~= font then self:Arrange() end
	self.font = font
	P.Fill(self.health, bar)
	if self.cast then P.Fill(self.cast, bar) end
	self.shadeAlpha = border == "theme" and UI.LookMaterial(look).shade or 0
	self.shade:SetAlpha(self.housed and 0 or self.shadeAlpha)
	self:LayMini()
	if self.moved then
		self.moved = false
		if self.shape then self.shape.mode = nil end
		self:ArrangeMode()
	end
	self:LayGame()
	local ink = self.titleInk or UI.colors.head
	self.titleInk = ink
	self.title:SetTextColor(ink[1], ink[2], ink[3])
	if (self.quiet or self.minion == "mine") and self.unit and self.read.Exists(self.unit) then self:UpdateName() end
	self:PaintTag()
	ns.Cast.Paint(self)
	ns.Auras.Paint(self)
	if ns.Doom then ns.Doom.Paint(self) end
	if self.unit then
		self:UpdateEdge()
		self:UpdateTarget()
	end
end

-- Tags (Shy.addons.Plates:Tag)

-- A tag's texture: its file and cell (PaintTag), and its color, lifted with the plate (TintTag).
local function Picture(art, file, coords)
	UI.Mipped(art, file)
	if coords then art:SetTexCoord(unpack(coords)) else art:SetTexCoord(0, 1, 0, 1) end
end
local function Tint(art, color, lift)
	art:SetVertexColor(Theme.Lift(color[1], color[2], color[3], lift))
end

-- The look's mini border, when it has one as files: each side's run round the bar (the band's outer part, its edge's
-- line on the bar's own edge, INSET in from the plate's: the plate's dark backing then lies under the bar alone),
-- running `join` on past each corner so two sides cross there; laid by the plate's width and HEALTH (never measured),
-- what is in your color tinted (set straight, as every color on a plate). The plate's own steel edge then shows only
-- in a meaning's color (a rank's, the mouse's: UpdateEdge). A look with none wears its buttons' edge (Paint).
-- One side's run (or what of it is in your color) round `box`.
local function LaySide(t, file, side, box, wide, tall, inset, join, out, share, run)
	t:ClearAllPoints()
	if side == "Top" then
		UI.Mipped(t, file, "REPEAT", "CLAMP")
		t:SetPoint("BOTTOMLEFT", box, "TOPLEFT", inset - join, -inset)
		t:SetSize(wide, out)
		t:SetTexCoord(0, wide / run, 0, share)
	elseif side == "Foot" then
		UI.Mipped(t, file, "REPEAT", "CLAMP")
		t:SetPoint("TOPLEFT", box, "BOTTOMLEFT", inset - join, inset)
		t:SetSize(wide, out)
		t:SetTexCoord(0, wide / run, 1 - share, 1)
	elseif side == "Left" then
		UI.Mipped(t, file, "CLAMP", "REPEAT")
		t:SetPoint("TOPRIGHT", box, "TOPLEFT", inset, join - inset)
		t:SetSize(out, tall)
		t:SetTexCoord(0, share, 0, tall / run)
	else
		UI.Mipped(t, file, "CLAMP", "REPEAT")
		t:SetPoint("TOPLEFT", box, "TOPRIGHT", -inset, join - inset)
		t:SetSize(out, tall)
		t:SetTexCoord(1 - share, 1, 0, tall / run)
	end
end

-- One mini border round `box` (a region), `wide` by `tall` (numbers: never measured): each side's run, its edge's
-- line `inset` in from the box's edge, running `join` on past each corner. (What is in your color: TintAccent.)
local function LaySides(self, set, art, box, wide, tall, inset)
	if not art.sides then return end
	Runs(self, set)
	local band, out, join = art.band, art.out, art.join or 0
	local share = out / band                                   -- the band's part outside the edge's line
	wide = wide - 2 * inset + 2 * join
	tall = tall - 2 * inset + 2 * join
	for _, side in ipairs(MINI_SIDES) do
		local file = art.sides[side]
		LaySide(set.sides[side], file, side, box, wide, tall, inset, join, out, share, art.run)
		LaySide(set.keys[side], file .. "Key", side, box, wide, tall, inset, join, out, share, art.run)
	end
end

-- A look's face (miniArt's `face`) on a set of layers `wide` by `tall` (numbers): each layer's tile from a place of the
-- plate's own (and the layer's own `at`), a layer with no tile stretched over it; what is in your color: TintAccent.
local function LayFace(set, face, wide, tall, seed)
	for i, t in ipairs(set) do
		local layer = face[i]
		if layer then
			local tile = layer.tile
			UI.Mipped(t, layer.file, tile and "REPEAT" or "CLAMP", tile and "REPEAT" or "CLAMP")
			t:SetBlendMode(layer.add and "ADD" or "BLEND")
			if tile then
				local at = layer.at
				local u, v = (seed[1] + (at and at[1] or 0)) % 1, (seed[2] + (at and at[2] or 0)) % 1
				t:SetTexCoord(u, u + wide / tile, v, v + tall / tile)
			else
				t:SetTexCoord(0, 1, 0, 1)
			end
			if not layer.accent then t:SetVertexColor(1, 1, 1, layer.alpha or 1) end
		end
	end
end

-- What of the look goes by the housing's width (its runs, its face's tiles), laid again when a tag's compartment
-- comes or goes; the rest of the look stays as LayMini dressed it.
function Plate:LayHousing()
	self:LayShell()
	local art = self.miniArt
	if not art or self.housed then return end
	local span = (self.width or P.Width()) + (self.reach or 0)
	if art.face then LayFace(self:Sky(), art.face, span - 2 * L.INSET, L.HEALTH - 2 * L.INSET, self.seed) end
	LaySides(self, self.mini, art, self.house, span, L.HEALTH, L.INSET)
end

-- Pixels a unit on a plate, for its housing's whole-pixel art: the interface's at the plate's own scale, which is all
-- its scale is (Plate:Size). Worked out, never read off the plate: a nameplate's frames may refuse to be measured.
function Plate:Pixel()
	local per = UI.Per(UIParent)
	return per and per * self:Scale()
end

-- Where the housing's inside ends, in from its outer edge: the plate's edge, or a look's frame where that is thinner.
function Plate:Inside()
	local h = self.shell and self.shell.shyLook
	if not (h and P.Part("border") == "theme") then return L.INSET end
	local _, _, r = UI.LookBorder(h)
	return math.min(r, L.INSET)
end

-- A full plate's count on the middle of what shows past the tag's picture, to the housing's inside (a look's frame
-- thinner than the plate's edge leaves it wider than the count's room). Its middle is anchored there, so the game
-- centers it by the width it really draws (a width read off the plate can't be had); its line in whole pixels.
-- Again when the look's frame changes (LayShell).
function Plate:PlaceCount()
	if not self.tag then return end
	local count = self.tagInfo and self.tagInfo.count and tostring(self.tagInfo.count)
	local text = self.tag.count
	text:ClearAllPoints()
	local inside = self:Inside()
	self.countInside = inside
	if not count then return end
	local per = self:Pixel()
	local gap, art, _, width = L.TagParts(count, per)
	local shows = width + L.Px(L.CELL_GAP, per) - L.Px(inside, per) - gap - art
	text:SetPoint("TOP", self.tag, "TOPLEFT", gap + art + shows / 2, -L.Px((L.HEALTH - L.TAG_LINE) / 2 - L.COUNT_LIFT, per))
end

-- The look's housing round the bar while the border is your theme's: its shell out past the plate by the look's
-- border less the plate's own edge, told its size (the plate's width, a tag's compartment and all).
-- The plate's layers, over its house's level: the look's housing on it, under the bar (a sky or a pane of the look's
-- would cover it), then the bar, its edge and what stands over the edge. Set again whenever the plate is moved
-- (over the world and back): a change of level may leave two at one, and either may draw first.
local LEVELS = { shell = 1, health = 2, keel = 2, executeLayer = 4, rim = 4, gameLine = 4, over = 5, marks = 5, tag = 5,
	auras = 5, auraSide = 5, seal = 6 }
function Plate:Levels()
	local base = self.house:GetFrameLevel()
	for key, up in pairs(LEVELS) do
		local f = self[key]
		if f then f:SetFrameLevel(base + up) end
	end
end

function Plate:LayShell()
	local housed = P.Part("border") == "theme" and self.mode == "full"
	local shell = self.shell
	if not housed then
		if housed ~= self.housed then
			self.housed = false
			shell:SetShown(false)
			self.shade:SetAlpha(self.shadeAlpha or 0)
		end
		if self.countInside ~= nil and self:Inside() ~= self.countInside then self:PlaceCount() end
		return
	end
	local per = self:Pixel()
	local span = (self.width or P.Width()) + (self.reach or 0)
	local look, stamp = Theme.Look(), Theme.LookStamp()
	local was = self.shellAt
	if not shell.shyLook then
		-- Built while shell still hangs from self.parent (unrestricted) so UI.Panel never measures a nameplate.
		local from = debugprofilestop()
		P.PARTS.housing(self, shell, span, per)
		P.Spend(from)
		shell:SetParent(self.house)
		self:Levels()
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(shell, true)
	elseif self.housed and was[5] == look and was[6] == stamp and was[7] == span
		and was[8] == L.HEALTH and was[9] == per then
		return
	end
	if not self.housed then
		self.housed = true
		shell:SetShown(true)
		self.shade:SetAlpha(0)
	end
	was[5], was[6], was[7], was[8], was[9] = look, stamp, span, L.HEALTH, per
	if self.countInside ~= nil and self:Inside() ~= self.countInside then self:PlaceCount() end
	local h = shell.shyLook
	-- The frame's inner face on the bar's edge, each a whole number of pixels in (UI.LookFlush): the shell stands out
	-- past the plate by the difference. Its border is measured at the scale it is told (a crisp frame's art is drawn
	-- at a whole step there), so a new scale is told first, then the shell laid by the border it gives.
	if h.per ~= per then UI.LookTell(h, span, L.HEALTH, per) end
	local l, t, r, b = UI.LookFlush(h, per)
	local i = UI.Px(L.INSET, per)
	l, t, r, b = math.max(0, l - i), math.max(0, t - i), math.max(0, r - i), math.max(0, b - i)
	local w, tall = span + l + r, L.HEALTH + t + b
	if was[1] ~= l or was[2] ~= t or was[3] ~= r or was[4] ~= b then
		was[1], was[2], was[3], was[4] = l, t, r, b
		shell:ClearAllPoints()
		shell:SetPoint("TOPLEFT", self.house, "TOPLEFT", -l, t)
		shell:SetPoint("BOTTOMRIGHT", self.house, "BOTTOMRIGHT", r, -b)
	end
	local told = h.told
	if told and told[1] == w and told[2] == tall and told[3] == per then return end
	UI.LookTell(h, w, tall, per)
end

-- The look's rim on one of the plate's rims (the housing's, the plaque's).
local function WearRim(t, art)
	t:SetTexture(art.rim)
	t:SetTextureSliceMargins(art.rimSlice, art.rimSlice, art.rimSlice, art.rimSlice)
	t:SetVertexColor(1, 1, 1, 1)
end

function Plate:LayMini()
	local kind = UI.LOOK_KINDS[Theme.Look()]
	-- (The look's border only while the plate wears your theme's: the game's, or none, wears none of it.)
	local themed = P.Part("border") == "theme"
	self.themed = themed
	local art = (themed and kind and kind.miniArt) and kind.miniArt() or false
	self.miniArt = art
	-- How far the look's border stands out past the plate: the name keeps clear of it (NameGap). Another margin lays
	-- the plate out again (Paint; a plate being laid out is on its way there already).
	local margin = themed and UI.LookMargin(Theme.Look(), true) or 0
	self.moved = self.moved or (self.lookMargin ~= nil and margin ~= self.lookMargin)
	self.lookMargin = margin
	local plaque = self.plaque
	if art then
		if plaque then WearRim(plaque.rim, art) end
		if not art.sides and not self.housed then WearRim(self:LookRim(), art) end
	end
	-- ShyUI's border is the look's own housing round the bar (LayShell): its face, fill and shadow with it.
	self:LayShell()
	local housed = self.housed
	-- A look that lays its own face wears it in place of its material's.
	local face = (art and not housed) and art.face or nil
	local plain = face == nil and themed and not housed
	if plain ~= self.plain then
		self.plain = plain
		self.surface:SetShown(plain)
	end
	local bg = themed and not housed
	if bg ~= self.bgThemed then
		self.bgThemed = bg
		self.bg:SetShown(bg)
	end
	if plaque then
		-- (The plaque wears the look's mini art whatever the bar wears: its face too.)
		plaque.surface:SetShown(not (art and art.face) and self.plaqued == true)
		plaque.on = self.plaqued == true
	end
	local span = (self.width or P.Width()) + (self.reach or 0)   -- the housing, a tag's compartment and all
	if face then LayFace(self:Sky(), face, span - 2 * L.INSET, L.HEALTH - 2 * L.INSET, self.seed) end
	if art and not housed then LaySides(self, self.mini, art, self.house, span, L.HEALTH, L.INSET) end
	self:ShowMini()
	local inset = art and L.INSET or 0
	if inset ~= self.bgInset then
		self.bgInset = inset
		self.bg:ClearAllPoints()
		self.bg:SetPoint("TOPLEFT", inset, -inset)
		self.bg:SetPoint("BOTTOMRIGHT", -inset, inset)
	end
	self:LayPlaque()
	self:TintAccent()
	self.edgeColor = false
	if self.unit then self:UpdateEdge() end
end

-- A nameplate style's own art round the bar (L.ART, laid there by the style worn):
--   fill: the bar's fill, an atlas. tall: the bar's height that art is drawn for.
--   ground, rim, veil: { atlas, slice = { left, top, right, bottom }, at = { x, y, x2, y2 } }: a piece of the style's
--   art (Theme.StyleArt) from the bar's top left (x, y) to its bottom right (x2, y2). The ground lies under the bar,
--   the rim round your target's or your focus's, the veil over every other plate's bar.
-- Each piece is cut by its rect in its file and laid in nine parts: the corners at their own size, the sides and the
-- middle stretched between them. A piece smaller than its two ends cuts the longer short where they meet.
-- The bar clips what it holds, so no part is the bar's own: the ground is the housing's, under the bar, the rim and
-- the veil stand on the frame over it.
local ART = { PARTS = { "ground", "rim", "veil" },
	ON = { ground = "house", rim = "over", veil = "over" }, LAYERS = { ground = "BACKGROUND", rim = "BORDER", veil = "BORDER" },
	-- Each part's column and row of the three: 1 the start, 2 the middle, 3 the end.
	COLS = { 1, 2, 3, 1, 2, 3, 1, 2, 3 }, ROWS = { 1, 1, 1, 2, 2, 2, 3, 3, 3 }, MID = 5, X = {}, Y = {}, U = {}, V = {} }
P.artIn = 0   -- counts the art files that came late: a plate lays its art again

-- A late file is in: every plate on screen is laid out again.
local function ArtIn()
	P.artIn = P.artIn + 1
	P.arranged = P.arranged + 1
	if ns.Driver and ns.Driver.Restyle then ns.Driver.Restyle() end
end

-- (A part with no room is `gone`: it stays hidden.)
local function NineShown(set, shown)
	shown = shown and true or false
	if set.shown == shown then return end
	set.shown = shown
	local gone = set.gone
	for i = 1, #set do
		if set[i] then set[i]:SetShown(shown and not gone[i]) end
	end
end

-- Two ends of `a` and `b` pixels in `room`: as they are, or the longer cut to fill it (the shorter keeps its line).
local function Ends(a, b, room)
	if a + b <= room then return a, b end
	local short = math.min(a, b, math.floor(room / 2))
	if a > b then return room - short, short end
	return short, room - short
end

-- The bar's size in whole pixels under a style's art, for a plate `width` wide: nil where a pixel isn't known.
function P.ArtBar(width, per)
	if not (per and L.ART) then return nil end
	return UI.Pixels(width - 2 * L.INSET, per, 1), UI.Pixels(L.ART.tall, per, 1)
end

-- Lays `set` round `to` by `def`. `wide` by `tall` is `to`'s size in pixels, `per` pixels a unit. A unit of the art
-- takes a whole number of pixels and every part stands whole pixels from `to`'s top left, so a line one texel wide
-- is whole on every side at any size. False while the piece's file is loading.
local function LayNine(set, def, to, wide, tall, per)
	local step = math.max(1, math.floor(per + 0.5))
	-- (Drawn larger than a pixel a unit: the piece's finer drawing, where it has one.)
	local art = (step > 1 and def.dense and Theme.StyleArt("plates", def.dense)) or Theme.StyleArt("plates", def.atlas)
	if not art or not Shy.Load.Art(art[1], nil, ArtIn) then return false end
	local at, slice = def.at, def.slice
	local w, h = wide + (at[3] - at[1]) * step, tall + (at[2] - at[4]) * step
	if w < 1 or h < 1 then return false end
	-- The cuts across and down the piece: in pixels from `to`'s top left, and as shares of its file.
	local X, Y, U, V = ART.X, ART.Y, ART.U, ART.V
	X[1], Y[1] = at[1] * step, -at[2] * step
	X[4], Y[4] = X[1] + w, Y[1] + h
	local a, b = Ends(slice[1] * step, slice[3] * step, w)
	X[2], X[3] = X[1] + a, X[4] - b
	a, b = Ends(slice[2] * step, slice[4] * step, h)
	Y[2], Y[3] = Y[1] + a, Y[4] - b
	local du, dv = (art[3] - art[2]) / (art[6] * step), (art[5] - art[4]) / (art[7] * step)
	U[1], U[4], V[1], V[4] = art[2], art[3], art[4], art[5]
	U[2], U[3] = U[1] + (X[2] - X[1]) * du, U[4] - (X[4] - X[3]) * du
	V[2], V[3] = V[1] + (Y[2] - Y[1]) * dv, V[4] - (Y[4] - Y[3]) * dv
	local gone = set.gone
	for i = 1, 9 do
		local t = set[i]
		if t then
			local c, r = ART.COLS[i], ART.ROWS[i]
			local none = X[c + 1] <= X[c] or Y[r + 1] <= Y[r]
			gone[i] = none
			if not none then
				t:SetTexture(art[1])
				t:SetTexCoord(U[c], U[c + 1], V[r], V[r + 1])
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", to, "TOPLEFT", X[c] / per, -Y[r] / per)
				t:SetSize((X[c + 1] - X[c]) / per, (Y[r + 1] - Y[r]) / per)
			end
			if set.shown then t:SetShown(not none) end
		end
	end
	return true
end

-- The style's art round the bar of a full plate that wears the game's border. Laid again only when it, the plate's
-- size or a late file changed.
function Plate:LayArt()
	local gm = self.game
	local art = (L.ART and self.mode == "full" and P.Part("border") == "game") and L.ART or false
	local per = art and self:Pixel() or false
	local wide = art and self.width or false
	if art == gm.art and per == gm.artPer and wide == gm.artWide and gm.artIn == P.artIn then return end
	gm.art, gm.artPer, gm.artWide, gm.artIn = art, per, wide, P.artIn
	local sets = self.artSets
	self.health.wash:SetShown(not art)
	if not art then
		if gm.arted then
			gm.arted = false
			self:ShowEdge()
		end
		if sets then
			for _, id in ipairs(ART.PARTS) do NineShown(sets[id], false) end
		end
		return
	end
	if not sets then
		sets = {}
		self.artSets = sets
		for _, id in ipairs(ART.PARTS) do
			local set, on = { gone = {} }, self[ART.ON[id]]
			for i = 1, 9 do
				-- (The rim's middle is clear: no part.)
				local t = (i ~= ART.MID or art[id].middle ~= false) and on:CreateTexture(nil, ART.LAYERS[id]) or false
				if t then
					t:SetRoundLayoutToNearestPixel(true)   -- (as the rest of the housing is: Create)
					t:Hide()
				end
				set[i] = t
			end
			set.shown = false
			sets[id] = set
		end
	end
	if not gm.arted then
		gm.arted = true
		self:ShowEdge()
	end
	-- (A pixel not known: a unit taken as one.)
	local barW, barH = P.ArtBar(wide, per)
	if not barW then barW, barH = wide - 2 * L.INSET, art.tall end
	for _, id in ipairs(ART.PARTS) do
		gm[id] = LayNine(sets[id], art[id], self.health, barW, barH, per or 1)
	end
	self:AimArt()
end

-- Which of the art shows: the rim round your target or focus in the game's own color for each, the veil on the rest.
-- A target the game keeps secret: both are up and the game picks by alpha.
function Plate:AimArt()
	local sets, gm = self.artSets, self.game
	if not (sets and gm.arted) then return end
	NineShown(sets.ground, gm.ground)
	local rim, veil = sets.rim, sets.veil
	if self.aimSecret then
		NineShown(rim, gm.rim)
		NineShown(veil, gm.veil)
		for i = 1, 9 do
			if rim[i] then rim[i]:SetAlphaFromBoolean(self.aimTarget, 1, 0) end
			if veil[i] then veil[i]:SetAlphaFromBoolean(self.aimTarget, 0, 1) end
		end
		sets.told = true
	else
		if sets.told then
			sets.told = nil
			for i = 1, 9 do
				if rim[i] then rim[i]:SetAlpha(1) end
				if veil[i] then veil[i]:SetAlpha(1) end
			end
		end
		local marked = (self.aimTarget or self.aimFocus) and true or false
		NineShown(rim, gm.rim and marked)
		NineShown(veil, gm.veil and not marked)
	end
	local color = (not self.aimSecret and self.aimFocus) and NAMEPLATE_BORDER_FOCUS_TARGET_COLOR or NAMEPLATE_BORDER_TARGET_COLOR
	if color ~= rim.color then
		rim.color = color
		for i = 1, 9 do
			if rim[i] then rim[i]:SetVertexColor(color.r, color.g, color.b) end
		end
	end
end

-- Forever's border round the bar while the plate wears it: our line (LINE), laid by the plate's own numbers (a
-- nameplate can't be measured), round the housing and a tag's compartment with it.
function Plate:LayGame()
	self:LayArt()
	-- (A style's own art round the bar stands in the line's place.)
	local lined = P.Part("border") == "game" and self.mode == "full" and not L.ART
	local gm = self.game
	-- (Lit in the look's metal where it has one: lit again when that changes.)
	local metal = UI.LookMetal() or false
	if metal ~= gm.metal then
		gm.metal = metal
		if self.gameLined then self:TintGame() end
	end
	-- (Its line is the plate's one outline: the plate's own edge stands down over it, ShowEdge.)
	if lined ~= gm.shown then
		gm.shown = lined
		self:ShowEdge()
	end
	-- (The line stands off the housing by whole pixels, so it, its ground and the bar round alike: laid again at
	-- another size.)
	local per = lined and self:Pixel() or false
	local tall = lined and L.HEALTH or false   -- (none, or a name: no line)
	if tall == gm.tall and per == gm.per then return end
	gm.tall, gm.per = tall, per
	local back, line = self.gameBack, self.gameLine
	back:SetShown(lined)
	line:SetShown(lined)
	self.gameLined = lined
	if not lined then return end
	-- (Whole pixels, rounded down: its inside never falls short of the bar, at most a pixel over its edge.)
	local out = math.floor((UI.NATIVE_LINE - L.INSET) * per) / per
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", self.house, "TOPLEFT", -out, out)
	line:SetPoint("BOTTOMRIGHT", self.house, "BOTTOMRIGHT", out - LINE.MEET, LINE.MEET - out)
	gm.lineTall = L.HEALTH + 2 * out - LINE.MEET
	back:SetColorTexture(LINE.GROUND[1], LINE.GROUND[2], LINE.GROUND[3], LINE.GROUND[4])
	back:SetSnapToPixelGrid(true)
	back:SetTexelSnappingBias(0)
	back:ClearAllPoints()
	local inside = UI.NATIVE_GROUND - out
	back:SetPoint("TOPLEFT", self.house, "TOPLEFT", inside, -inside)
	back:SetPoint("BOTTOMRIGHT", self.house, "BOTTOMRIGHT", -inside, inside)
	self:TintGame()
end

-- Forever's line lit in its own color, or a meaning's while the plate carries one (your target, a rank): it is then
-- the plate's one outline, as a look's own border carries it.
function Plate:TintGame()
	if self.gameLined then UI.NativeLine(self.gameLine, self.game.meaning or nil, self.game.lineTall) end
end

-- A player's first name and surname written together (U.Name gives both): the game's own separator between them, in
-- the format pattern (a secret can't be joined, and a plain pair joined would be a new string a player). Kept by
-- pattern: there are a few of them, one a level's color.
local SURNAME = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR:gsub("%%", "%%%%")
local BOTH = { held = 0, most = 200 }
local function Both(pattern)
	local out = BOTH[pattern]
	if not out then
		if BOTH.held >= BOTH.most then
			wipe(BOTH)
			BOTH.held, BOTH.most = 0, 200
		end
		out = pattern:gsub("%%s", "%%s" .. SURNAME:gsub("%%", "%%%%") .. "%%s", 1)
		BOTH[pattern], BOTH.held = out, BOTH.held + 1
	end
	return out
end

-- The plaque's mini border, laid by its length: the name's width, read off a font string of our own (a nameplate's
-- can't be measured), and the ring's and the end's room. A secret name has no width: then the rim alone.
local ruler
function Plate:LayPlaque()
	local plaque, art = self.plaque, self.miniArt
	if not plaque then return end   -- (never a lead's yet)
	plaque.wide = nil
	if self.plaqued and art then
		local def = L.PLAQUE
		local tall = self.nameSize + def.rise
		if self.nameText then
			if not ruler then
				ruler = UIParent:CreateFontString(nil, "OVERLAY")
				ruler:Hide()
			end
			ruler:SetFontObject(P.Font(self.nameSize))
			if self.surnameText then
				ruler:SetFormattedText(Both("%s"), self.nameText, self.surnameText)
			else
				ruler:SetText(self.nameText)
			end
			local rank = self.rank:IsShown() and L.RANK + 1 or 0
			plaque.wide = (self.round or tall + def.round) / 2 + def.gap + ruler:GetUnboundedStringWidth() + rank + def.reach
			LaySides(self, plaque.mini, art, plaque.fill, plaque.wide, tall, L.INSET)
		end
		-- (A secret name's length isn't known: its face is laid for a name of a usual length.)
		if art.face then
			LayFace(self:PlaqueSky(), art.face, (plaque.wide or def.usual) - 2 * L.INSET, tall - 2 * L.INSET, self.seed)
		end
	end
	self:ShowPlaque()
end

-- The plate's own steel edge: whole in a look with no mini border of its own; in one, only to carry a meaning (a
-- rank's gold or silver, your color on your target: a fine line along the look's border).
function Plate:ShowEdge()
	-- (Over the game's frame, or none, only a meaning's: your target, a rank.)
	-- (Round the game's art its frame carries the meaning itself: TintGame.)
	local own = self.housed or self.miniArt or self.themed == false
	-- (A style's art has a rim of its own for your target.)
	local shown = not self.game.shown and not self.game.arted
		and (not own or (self.rimColor ~= nil and self.rimColor ~= Skin.colors.metal))
	if shown ~= self.edgeShown then
		self.edgeShown = shown
		self.edge:SetShown(shown)
	end
end

-- The mini's pieces seen with the housing they frame (a name-only plate has none). Only what changed is told: every
-- plate is asked at each change of its mode and its tag.
function Plate:ShowMini()
	local mini, art = self.mini, self.miniArt
	local full = (art and true or false) and self.mode == "full" and not self.housed
	local runs = full and art.sides ~= nil
	if runs ~= mini.runs then
		mini.runs = runs
		if runs then Runs(self, mini) end
		if mini.sides then
			for _, side in ipairs(MINI_SIDES) do
				mini.sides[side]:SetShown(runs)
				mini.keys[side]:SetShown(runs)
			end
		end
	end
	local rim = full and not runs
	if rim ~= mini.rim then
		mini.rim = rim
		local t = rim and self:LookRim() or self.lookRim
		if t then t:SetShown(rim) end
	end
	local face = (art and not self.housed) and art.face or nil
	if face ~= mini.face then
		mini.face = face
		local sky = face and self:Sky() or self.sky
		if sky then
			for i, t in ipairs(sky) do t:SetShown(face ~= nil and face[i] ~= nil) end
		end
	end
	self:ShowEdge()
end

-- The plaque's pieces, seen while the plate is a lead's name on it: in a look's mini border its rim, the plate's own
-- steel edge then only to carry a meaning (as ShowMini); the look's ring on the steel one unless that wears a rank's
-- color.
function Plate:ShowPlaque()
	local plaque, on = self.plaque, self.plaqued == true
	-- (None yet, or put away already: every plate asks at each change of its edge and its shape, and few are a lead's.)
	if not plaque or (not on and plaque.shows == false) then return end
	local came = on and plaque.shows ~= true
	plaque.shows = on
	local art = on and self.miniArt or false
	local mini = art and true or false
	local plain = self.rimColor == nil or self.rimColor == Skin.colors.metal
	plaque.fill:SetShown(on)
	if plaque.on ~= on then
		plaque.on = on
		plaque.surface:SetShown(on and not (self.miniArt and self.miniArt.face))
	end
	plaque.rim:SetShown(mini)
	local face = art and art.face or nil
	local sky = face and self:PlaqueSky() or plaque.sky
	if sky then
		for i, t in ipairs(sky) do t:SetShown(face ~= nil and face[i] ~= nil) end
	end
	local runs = mini and plaque.wide ~= nil and art.sides ~= nil
	local set = plaque.mini
	if set.sides then
		for _, side in ipairs(MINI_SIDES) do
			set.sides[side]:SetShown(runs)
			set.keys[side]:SetShown(runs)
		end
	end
	plaque.strip:SetShown(on and (not mini or not plain))
	plaque.shade:SetShown(on)
	self:DressRing(on and (plain or self.rimColor == ACTIVE))
	-- (What is in your color on it was left as it was while it was put away.)
	if came then self:TintAccent() end
end

-- The look's ring over the plaque's (UI.LookRingArt), colored directly: its grey in the look's tint, its key in your
-- color, its light a lift of it. None while the ring carries a meaning's color.
function Plate:DressRing(on)
	local tag = self.tag
	if not tag then return end
	local parts = tag.look
	local art = on and self.round and UI.LookRingArt(Theme.Look(), self.round) or nil
	local worn = art ~= nil
	local id = art and ((art.file or "") .. (art.grey or "")) or nil
	if worn ~= tag.lookOn or id ~= tag.lookFile then
		tag.lookOn, tag.lookFile = worn, id
		for name, t in pairs(parts) do
			local file = art and art[RING.FILES[name]]
			t:SetShown(file ~= nil)
			if file then UI.Mipped(t, file) end
		end
	end
	-- The plaque's own steel ring under a look's: dark glass, so the look's is the one ring that shows.
	tag.ringDark = worn
	self:TintRing()
	if not art then return end
	tag.lookGlow, tag.lookKey = art.glow or 0.5, art.keyTint
	if tag.lookSpan ~= art.span then
		tag.lookSpan = art.span
		for _, t in pairs(parts) do t:SetSize(art.span, art.span) end
	end
	parts.grey:SetVertexColor(UI.LookRingTint(art))
	self:TintAccent()
end

-- The plaque's steel ring: the edge's color, or the dark of glass under a look's own ring (DressRing). A seal's ring
-- wears the edge's color too, an enemy player's as well: every seal is the plate's own metal.
local RING_GLASS = { 0.10, 0.10, 0.12 }
function Plate:TintRing()
	local tag, e = self.tag, self.ringColor or Skin.colors.metal
	if tag and tag.ring then
		local c = tag.ringDark and RING_GLASS or e
		tag.ring:SetVertexColor(c[1], c[2], c[3])
	end
	local ring = self.seal.ring
	if ring then ring:SetVertexColor(e[1], e[2], e[3]) end
end

-- What is in your color in the look's art (the mini border's keys, the ring's key and its light), lifted with the
-- plate (UpdateLift): the look's gems and leaves come up in color under the mouse and on your target. Only what the
-- look worn lays is told (a look with no border of its own: nothing), and the plaque's only while the plate is on
-- one: it is told when it comes (ShowPlaque).
function Plate:TintAccent()
	local art, tag = self.miniArt, self.tag
	local lookOn = tag and tag.lookOn
	if not (art or lookOn) then return end
	local ar, ag, ab = Theme.Accent()
	local r, g, b = Theme.Lift(ar, ag, ab, self.lift)
	if art then
		local plaque = self.plaqued == true and self.plaque or nil
		if art.sides then
			local keys, theirs = self.mini.keys, plaque and plaque.mini.keys
			if keys then
				for _, t in pairs(keys) do t:SetVertexColor(r, g, b, 1) end
			end
			if theirs then
				for _, t in pairs(theirs) do t:SetVertexColor(r, g, b, 1) end
			end
		end
		local face = art.face
		if face then
			local sky, over = self.sky, plaque and plaque.sky or nil
			for i, layer in ipairs(face) do
				if layer.accent then
					local a = layer.alpha or 1
					if sky then sky[i]:SetVertexColor(r, g, b, a) end
					if over then over[i]:SetVertexColor(r, g, b, a) end
				end
			end
		end
	end
	if lookOn then
		local parts, glow = tag.look, tag.lookGlow or 0.5
		-- (A key in a color of its own, kin to yours: the look's rust or gilt.)
		local kin = tag.lookKey
		if kin then
			local kr, kg, kb = kin()
			parts.key:SetVertexColor(Theme.Lift(kr, kg, kb, self.lift))
		else
			parts.key:SetVertexColor(r, g, b, 1)
		end
		parts.light:SetVertexColor(r + (1 - r) * glow, g + (1 - g) * glow, b + (1 - b) * glow, 1)
	end
end

-- A tag's textures besides its picture, and the seat's texture for each.
local LAYERED = { back = "seatBack", face = "seatFace", over = "seatOver" }

-- A tag's pictures; their colors with them (TintTag). In a full plate's compartment a tag with a square form
-- (info.flat) is that picture alone: nothing under it, nothing over it.
function Plate:PaintTag()
	local info = self.tagInfo
	if not info then return end
	local tag = self:Tagged()
	local flat = Boxed(self, info) and info.flat or nil
	self.boxed = flat ~= nil
	if flat then
		Picture(tag.art, flat.texture or info.texture, flat.coords)
	else
		Picture(tag.art, info.texture, info.coords)
	end
	Picture(self.seat, info.texture, info.coords)
	for key, seat in pairs(LAYERED) do
		local layer = info[key]
		tag[key]:SetShown(layer ~= nil and not flat)
		if layer then
			Picture(tag[key], layer.texture or info.texture, layer.coords)
			Picture(self[seat], layer.texture or info.texture, layer.coords)
		end
	end
	tag.count:SetText(info.count and tostring(info.count) or "")
	self:TintTag()
end

-- A tag's colors, lifted with the plate: all that a change of the plate's state changes of it. Only the pictures
-- that show are told, the cell's or the seat's (self.celled: ArrangeMode, which tells them again as it changes).
function Plate:TintTag()
	local info = self.tagInfo
	if not info or not self.tag then return end
	local hot, lift = UI.colors.hot, self.lift   -- (hot: for want of a color of its own)
	local flat = self.boxed and info.flat or nil
	if flat then
		Tint(self.tag.art, flat.color or info.color or hot, lift)
		return
	end
	local celled = self.celled
	Tint(celled and self.tag.art or self.seat, info.color or hot, lift)
	for key, seat in pairs(LAYERED) do
		local layer = info[key]
		if layer then Tint(celled and self.tag[key] or self[seat], layer.color or hot, lift) end
	end
end

-- Whether two tags draw the same: the same pictures, cells, colors, count, lead and mark. Whoever tags the plates
-- gives every plate its tag again at each change of anything (a quest's count, a route built), a new list each time.
local function SameLayer(a, b)
	if a == b then return true end
	if not (a and b) or a.texture ~= b.texture then return false end
	local c, d = a.coords, b.coords
	if c ~= d and not (c and d and c[1] == d[1] and c[2] == d[2] and c[3] == d[3] and c[4] == d[4]) then return false end
	c, d = a.color, b.color
	return c == d or (c ~= nil and d ~= nil and c[1] == d[1] and c[2] == d[2] and c[3] == d[3])
end
local function SameTag(a, b)
	return a ~= nil and b ~= nil and a.count == b.count and (a.lead == true) == (b.lead == true) and a.mark == b.mark
		and SameLayer(a, b) and SameLayer(a.back, b.back) and SameLayer(a.face, b.face) and SameLayer(a.over, b.over)
		and SameLayer(a.flat, b.flat)
end

-- Compares tag fields that affect layout or piece visibility without allocating strings.
local function SameTagShape(a, b)
	if a == nil and b == nil then return true end
	if a == nil or b == nil then return false end
	return L.TagWidth(a.count) == L.TagWidth(b.count)
		and (a.lead == true) == (b.lead == true)
		and (a.back ~= nil) == (b.back ~= nil)
		and (a.face ~= nil) == (b.face ~= nil)
		and (a.over ~= nil) == (b.over ~= nil)
end

-- info: { texture =, coords = { l, r, t, b }, color = { r, g, b }, count = n }, or nil to clear. Optional:
-- back = { coords =, color =, texture = } drawn under the icon; face = the same, over back; over = the same,
-- drawn over the icon; flat = the same: the icon's square form, drawn alone in a full plate's compartment in place
-- of the icon and its layers (a round mark gives its picture without its disc);
-- lead = true makes the plate a name on its plaque until the unit is targeted or fights; mark = the raid
-- mark index the icon stands for, so that raid mark isn't shown twice.
function Plate:SetTag(info)
	local was = self.tagInfo
	self.tagInfo = info
	if was == info or SameTag(was, info) then return end
	self:PaintTag()
	local led = (was ~= nil and was.lead == true) ~= (info ~= nil and info.lead == true)
	local mode = self.mode
	if led and self.unit then self:UpdateTarget() end   -- a lead picks the mode; the marks follow it
	if self.mode == mode and not SameTagShape(was, info) then
		self:ArrangeMode()
		if led and self.unit then self:UpdateName() end   -- a plaque's name has no level, and a title
	end
	if self.unit and ((was and was.mark) or (info and info.mark)) then self:UpdateMark() end
end

-- Showing a unit

local UNIT_EVENTS = {
	"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED",
	"UNIT_FACTION", "UNIT_FLAGS", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "UNIT_TARGET",
}
local HANDLERS = {
	UNIT_HEALTH = "UpdateHealth", UNIT_MAXHEALTH = "UpdateHealth",
	UNIT_NAME_UPDATE = "UpdateName", UNIT_LEVEL = "UpdateName",
	UNIT_THREAT_LIST_UPDATE = "ColorSoon", UNIT_THREAT_SITUATION_UPDATE = "ColorSoon", UNIT_TARGET = "ColorSoon",
}

-- A plate's color told once a frame, however often it's asked for: in a pull one plate hears its threat list, its
-- standing and its target, and the group's news on top, all before the frame is drawn. `soon`: the plates waiting.
-- (One timer a frame at most: the first plate to wait asks for it.)
local soon = {}
local Paint = Shy.Clocked("plates: colors told this frame", function()
	for plate in pairs(soon) do
		soon[plate] = nil
		local unit = plate.unit
		if unit and plate.read.Exists(unit) then plate:UpdateColor() end
	end
end)
function Plate:ColorSoon()
	if soon[self] then return end
	if not next(soon) then C_Timer.After(0, Paint) end
	soon[self] = true
end

-- A unit's events come through one listener a unit, registered once and kept: the game hands the same few
-- nameplate units round, so a plate that comes or goes registers nothing. `heard`: the plate on each unit now.
-- A plate read through another reader than the game's hears its casts alone.
local ears, heard, casts = {}, {}, nil
local Hear = Shy.Clocked("plates: a unit's events", function(ear, event, _, _, _, by)
	local plate = heard[ear.unit]
	if not plate then return end
	if casts[event] then
		ns.Cast.OnEvent(plate, event, by)
	elseif plate.read == U then
		plate:OnEvent(event)
	end
end)
local function Ear(unit)
	local ear = ears[unit]
	if not ear then
		if not casts then
			casts = {}
			for _, event in ipairs(ns.Cast.EVENTS) do casts[event] = true end
		end
		ear = CreateFrame("Frame")
		ear.unit = unit
		ear:SetScript("OnEvent", Hear)
		ears[unit] = ear
	end
	if not ear.on then
		ear.on = true
		for _, event in ipairs(UNIT_EVENTS) do ear:RegisterUnitEvent(event, unit) end
		for _, event in ipairs(ns.Cast.EVENTS) do ear:RegisterUnitEvent(event, unit) end
	end
end

-- Every listener let go (the plates switched off): none hears a thing until a plate comes again.
function P.Deafen()
	for _, ear in pairs(ears) do
		if ear.on then
			ear.on = nil
			ear:UnregisterAllEvents()
		end
	end
end

-- Behind-wall alpha glide (Plate:Fade). Runs via a paced Shy.Driver (30 Hz) only while at least one
-- plate is actively transitioning; rests completely when veiling is empty.
local veiling = {}
local veilDriver
local function VeilStep(elapsed)
	if not next(veiling) then return false end
	local step = elapsed / L.WALL.glide
	for plate, to in pairs(veiling) do
		local now = plate.veil or to
		now = now < to and math.min(to, now + step) or math.max(to, now - step)
		plate.veil = now
		if now == to then veiling[plate] = nil end
		plate:Fade()
	end
	return next(veiling) ~= nil
end

-- Immediately finishes every active behind-wall fade (used by tests and screenshots).
function P.Settle()
	for plate, to in pairs(veiling) do
		veiling[plate] = nil
		plate.veil = to
		plate:Fade()
	end
	if veilDriver then veilDriver:Rest() end
end

-- Returns the current behind-wall alpha multiplier, gliding toward `to` (immediate on first read).
local function Veiled(self, to)
	if not self.veil then
		self.veil, self.veilTo = to, to
		return to
	end
	if self.veilTo ~= to then
		self.veilTo = to
		if self.veil ~= to then
			veiling[self] = to
			if not veilDriver then
				veilDriver = Shy.Driver(CreateFrame("Frame"), "plates: behind walls, fading", VeilStep, nil, 1 / 30)
			else
				veilDriver:Wake()
			end
		else
			veiling[self] = nil
			if veilDriver and not next(veiling) then veilDriver:Rest() end
		end
	end
	return self.veil
end

-- The rest of a dress, each part under its own clock (Update's parts have theirs: WHOLE).
local DRESSED = {
	forget = Shy.Clocked("plates: dressed, the last unit's marks put out", function(self)
		self.health.light:Hide()
		if self.health.warn then self.health.warn:SetAlpha(0) end
		self.combo.points = nil
		wipe(self.combo.flashes)
		self:SetTargetMark(false)
	end),
	show = Shy.Clocked("plates: dressed, shown", function(self) self.root:Show() end),
	cast = Shy.Clocked("plates: dressed, its cast read", function(self) ns.Cast.Attach(self) end),
	hide = Shy.Clocked("plates: put away, hidden", function(self) self.root:Hide() end),
	off = Shy.Clocked("plates: put away, its cast, debuffs and dots let go", function(self)
		ns.Cast.Detach(self)
		ns.Auras.Detach(self)
		if ns.Doom then ns.Doom.Clear(self) end
	end),
}

function Plate:SetUnit(unit)
	if self.unit and heard[self.unit] == self then heard[self.unit] = nil end
	P.Fresh(self)
	self.unit = unit
	local guid = self.read.Guid(unit)
	self.guid = guid
	self.fresh = true   -- first update: no smoothing, no flashes
	-- (Lifted for the last unit: its nameplate is another now, so the layer is told again.)
	if self.lifted then self.lifted, self.relayer = nil, true end
	if self.read == U then   -- (a sample hears nothing: Test.lua tells it)
		Ear(unit)
		heard[unit] = self
	end
	self.locked, self.lock = nil, nil
	self.tone, self.glide, self.hold, self.margin = nil, nil, nil, nil
	self.warned, self.breath, self.threatSaid = nil, nil, nil
	if self.threatText then self.threatText:Hide() end
	self:NameEnd()
	-- What is known of the unit is kept while it is the one this plate last showed (back in sight); another forgets
	-- it. (A GUID the game keeps can't be told apart: forgotten.)
	if guid == nil or guid ~= self.shown then
		self.shown = guid
		self.guild, self.guildLine, self.guildKin = nil, nil, nil
		self.kin = nil
		self.tagInfo = nil
		self.seal.said = nil   -- (the next unit's level is written whatever this one's was)
	end
	self.minion = nil
	DRESSED.forget(self)
	self.stale = true   -- the last unit's tag layout: cleared as the mode is picked (UpdateMode)
	DRESSED.show(self)
	DRESSED.cast(self)
	self:Update()
	if self.stale then   -- (no such unit yet: nothing was picked)
		self.stale = false
		self:ArrangeMode()
	end
	self.fresh = false
end

function Plate:Clear()
	if self.unit and heard[self.unit] == self then heard[self.unit] = nil end
	-- (What is known of the unit stays, for its return: SetUnit.)
	self.unit = nil
	self.guid = nil
	self.aimed, self.hovered = nil, nil
	P.aimed[self], P.hovered[self] = nil, nil
	Mine(self, false)
	self.locked, self.lock = nil, nil
	self.tone, self.glide, self.hold, self.margin = nil, nil, nil, nil
	self.warned, self.breath = nil, nil
	if self.health.warn then self.health.warn:SetAlpha(0) end
	if self.swelling then
		self.swelling = nil
		self:Size()
	end
	self.minion = nil
	self.behind, self.wallReads, self.gone, self.unseen = nil, nil, nil, false
	self.titleWaits = false
	self.veil, self.veilTo, veiling[self] = false, false, nil
	if veilDriver and not next(veiling) then veilDriver:Rest() end
	soon[self] = nil
	if self.animating then
		self.animating = nil
		self.lights:SetScript("OnUpdate", nil)
	end
	DRESSED.off(self)
	if self.tether then self.tether:Hide() end   -- (the nameplate it hangs from is another unit's now)
	DRESSED.hide(self)
end

function Plate:OnEvent(event)
	local unit = self.unit
	if not unit or not self.read.Exists(unit) then return end
	local handler = HANDLERS[event]
	if event == "UNIT_NAME_UPDATE" then
		self.kin = nil
		if self.guid and self.read.ForgetOwner then self.read.ForgetOwner(self.guid) end
	end
	if handler then
		self[handler](self)
	elseif event == "UNIT_CLASSIFICATION_CHANGED" then
		self:UpdateName()
		self:UpdateEdge()
	else
		-- UNIT_FACTION, UNIT_FLAGS. (Always read first: what is kept stays what the plate was laid by.)
		local moved = self:StanceMoved()
		if moved == "stance" or self.lineWaits then
			self:UpdateStance()
		elseif moved == "fight" then
			self:Remode()
		end
	end
end

-- What a unit's flags or its faction can change on its plate, read cheaply. Most UNIT_FLAGS in a pull change none
-- of it, and then nothing shown changes. Kept as the plate was last laid by it (Update reads it all, UpdateMode the
-- fight). "stance": how it stands with you, whether you can fight it, a tap, a PvP flag, whose minion it is; the
-- plate is told whole. "fight": a fight begun or ended, or a player who can attack you now; that only picks the
-- mode. nil: nothing moved.
local STANCE = { "Stance", "CanAttack", "Bystander", "Tapped", "Crest", "Minion" }
local FIGHT = { "Fighting", "Threatens" }
local function Moved(R, unit, kept, reads)
	local moved = false
	for _, read in ipairs(reads) do
		local now = R[read](unit)
		if now ~= kept[read] then
			kept[read], moved = now, true
		end
	end
	return moved
end
function Plate:StanceMoved()
	local R, unit = self.read, self.unit
	local kept = self.stanceKept or {}
	self.stanceKept = kept
	local stance = Moved(R, unit, kept, STANCE)
	local fight = Moved(R, unit, kept, FIGHT)
	return stance and "stance" or fight and "fight" or nil
end

-- A fight begun or ended, tapped, attackable, another reaction: these fire for every mob a pull wakes. What
-- they decide is the mode, the name, the bar and its color, and what follows the mode; not the unit's rank,
-- raid mark, hover, or whether it is your target or focus.
function Plate:UpdateStance()
	local mode = self.mode
	self:UpdateMode(true)
	self:UpdateName()
	self:UpdateHealth()
	self:UpdateColor()
	if self.mode ~= mode then self:UpdateTarget(true) end   -- the target's mark needs a housing
	ns.Auras.Attach(self)
	self:Berth()   -- a friend has no row of debuffs to keep room for
end

-- The whole plate, each part once: the mode is picked first, and what follows it is told here.
-- Each part under its own clock: the monitor says which of them a plate that comes pays for.
local WHOLE = {
	mode = Shy.Clocked("plates: told whole, its mode and layout", function(self) self:UpdateMode(true) end),
	name = Shy.Clocked("plates: told whole, its name", function(self) self:UpdateName() end),
	bar = Shy.Clocked("plates: told whole, its edge and bar", function(self)
		self:UpdateEdge()
		self:UpdateHealth()
		self:UpdateColor()
	end),
	marks = Shy.Clocked("plates: told whole, its marks and alpha", function(self)
		self:UpdateMark()
		self:UpdateTarget(true)
		self:UpdateHover()
	end),
	debuffs = Shy.Clocked("plates: told whole, its debuffs", function(self) ns.Auras.Attach(self) end),
}
function Plate:Update()
	local unit = self.unit
	if not unit or not self.read.Exists(unit) then return end
	WHOLE.mode(self)
	WHOLE.name(self)
	WHOLE.bar(self)
	WHOLE.marks(self)
	WHOLE.debuffs(self)
	-- (Told whole on what the unit is now: a flag that changes nothing of it is passed over, OnEvent.)
	if self.read == U then self:StanceMoved() end
end

-- A friend, or a bystander you can't fight: a health bar says nothing about either.
function Plate:IsFriend()
	local R, unit = self.read, self.unit
	return (R.Stance(unit) == "friendly" and not R.CanAttack(unit)) or R.Bystander(unit)
end

-- Picks "full" or "name". A secret IsTarget keeps the plate full. self.chosen: the mode it has in sight. Behind a
-- wall it is a name unless it's in a fight, and says no more than it does in sight (UpdateName). Hidden behind
-- walls (db.walls "hide"), it is gone unless it's in a fight (self.gone; your target shows anyway, Fade), in the mode
-- it has in sight.
-- told: the caller tells the name and the debuffs itself right after, so a change of mode doesn't tell them twice.
function Plate:UpdateMode(told)
	local R, unit, db = self.read, self.unit, ns.T.db
	self:Fit()
	local kind = self.kind
	local mode = "full"
	local isTarget, secret = R.IsTarget(unit)
	if not secret and not isTarget then
		local info = self.tagInfo
		if info and info.lead and not R.Fighting(unit) then
			-- The one being headed for is a name on its plaque, whatever it is to you.
			mode = "name"
		elseif kind ~= "enemy" then
			-- A friendly player has a health bar unless they are to be a name (db.friendPlayers); an NPC, a pet or
			-- a totem is a name while friendly NPCs are (db.friendNames). Your own pet with its plate keeps its bar.
			if (kind == "player" and db.friendPlayers == "name") or (kind == "npc" and db.friendNames) then mode = "name" end
		elseif db.calm and not R.Fighting(unit) then
			mode = "name"
		end
	end
	self.chosen = mode
	-- (The mode picked by the fight as it is now: StanceMoved.)
	local kept = self.stanceKept
	if kept then kept.Fighting, kept.Threatens = R.Fighting(unit), R.Threatens(unit) end
	-- (A player who can attack you counts as in a fight: no one jumps you from behind a tree.)
	local fighting = self.behind and (R.Fighting(unit) or (db.wallFoes and R.Threatens(unit)))
	local gone = (self.behind and db.walls == "hide" and not fighting) or nil
	-- (Hidden, it keeps the mode it has in sight: going and coming back is its alpha alone, nothing laid again.)
	if self.behind and not gone and mode == "full" and not secret and not isTarget and not fighting then mode = "name" end
	if gone ~= self.gone then
		self.gone = gone
		self:Fade()
	end
	local stale, changed = self.stale, mode ~= self.mode
	self.stale = false
	self.mode = mode
	self:Strip()
	if changed then
		if mode == "name" then ns.Cast.Stop(self) else ns.Cast.Read(self) end
		self:ArrangeMode()
		if not told then
			self:UpdateName()   -- name color and position depend on the mode
			ns.Auras.Attach(self)
			-- (Its bar back: the health it missed as a name. A caller that tells it all tells the health itself.)
			if mode == "full" and self.healthStale then self:UpdateHealth() end
		end
		if ns.Doom then ns.Doom.Update(self) end
	elseif stale then
		self:ArrangeMode()
	end
end

local function Hex(r, g, b)
	return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- A level's colored pattern ("|cff..14|r %s"). By difficulty for what you can attack, kept until your own level
-- moves its color; `quiet`, for a player you can't, in the ink of an NPC's title, kept until the theme changes it.
local LEVELS = { hard = {}, at = nil, quiet = {}, ink = {} }
local function LevelPattern(R, level, quiet)
	if quiet then
		local ink, was = UI.colors.head, LEVELS.ink
		if ink[1] ~= was[1] or ink[2] ~= was[2] or ink[3] ~= was[3] then
			LEVELS.quiet = {}
			was[1], was[2], was[3] = ink[1], ink[2], ink[3]
		end
		local pattern = LEVELS.quiet[level]
		if not pattern then
			pattern = "|cff" .. Hex(ink[1], ink[2], ink[3]) .. level .. "|r %s"
			LEVELS.quiet[level] = pattern
		end
		return pattern
	end
	local mine = UnitLevel("player")
	if mine ~= LEVELS.at then
		LEVELS.hard, LEVELS.at = {}, mine
	end
	local pattern = LEVELS.hard[level]
	if not pattern then
		pattern = "|cff" .. Hex(R.LevelColor(level)) .. level .. "|r %s"
		LEVELS.hard[level] = pattern
	end
	return pattern
end

-- Formatted "<Guild>" strings cached across plates (bounded and registered with Shy.Memory.Cache).
local GUILDS = { held = 0, most = 400 }
local function GuildLine(guild)
	if not guild then return nil end
	local line = GUILDS[guild]
	if not line then
		if GUILDS.held >= GUILDS.most then
			wipe(GUILDS)
			GUILDS.held, GUILDS.most = 0, 400
		end
		line = "<" .. guild .. ">"
		GUILDS[guild], GUILDS.held = line, GUILDS.held + 1
	end
	return line
end
if Shy.Memory then
	Shy.Memory.Cache("Guild lines on nameplates", function()
		wipe(GUILDS)
		GUILDS.held, GUILDS.most = 0, 400
	end, function() return GUILDS.held end)
end

-- A player's guild as the line under their name says it: `"<Guild>", yours`. A secret answer is never read: the
-- last plain one this unit gave stands, so the line doesn't come and go with a fight. (Then it waits for a plain one:
-- lineWaits.)
function Plate:Guild()
	local guild, yours, secret = self.read.Guild(self.unit)
	if secret then
		self.lineWaits = true
		return self.guildLine, self.guildKin
	end
	if guild ~= self.guild then
		self.guild = guild
		self.guildLine = GuildLine(guild)
	end
	self.guildKin = yours
	return self.guildLine, yours
end

-- Whose a minion is, as the line under its name says it. Asked once a unit (the game builds a tooltip's lines to
-- answer), and again when the unit's name is told anew; a secret answer is never read, and is asked again
-- (lineWaits).
function Plate:Kin()
	if self.kin == nil then
		local line, secret = self.read.Owner(self.unit)
		if secret then
			self.lineWaits = true
			return nil
		end
		self.kin = line or false
	end
	return self.kin or nil
end

-- lineWaits: the line under the name met a secret, so the next flags or faction news tells the plate whole, in case
-- it lifted (OnEvent).
function Plate:UpdateName()
	local R, unit, db = self.read, self.unit, ns.T.db
	self.lineWaits = nil
	local name, _, surname, both = R.Name(unit)
	local full = self.mode == "full"
	local attackable = R.CanAttack(unit)
	local player = R.IsPlayer(unit)
	local rank = R.Rank(unit)
	-- A player's pet, totem or guardian: "mine", "theirs", or nil for anything else.
	local minion = not player and R.Minion(unit) or nil
	self.minion = minion
	Mine(self, minion == "mine")
	self:Layer()
	-- As a name it is a size smaller than a player's: it is someone's, and quieter than they are. (Not on a plaque,
	-- whose length goes by the name's size, nor where the game draws a minion's nameplate smaller already.)
	local size = self.nameSize
	if minion and not full and not self.plaqued and not R.Simplified() then
		size = math.max(math.min(size, L.PET.least), size - L.PET.step)
	end
	if size ~= self.nameSized then
		self.nameSized = size
		self.name:SetFontObject(P.Font(size))
	end
	-- A ranked unit's full plate wears its seal: its level in it, its dragon round it. So does an enemy player's, its
	-- face in their class color: their bar says the side (red flagged, yellow not), the seal their class and level.
	local foe = full and rank == nil and player == true and R.Stance(unit) ~= "friendly"
	local sealed = full and (rank ~= nil or foe)
	-- A plaque says who, and what they do: the level comes with the plate. A player's level is said whoever
	-- they are to you: a friend's quietly, an enemy's by difficulty as a creature's.
	local level = (attackable or player) and P.Level() and not self.plaqued and not sealed and R.Level(unit) or nil
	local quiet = (level and level > 0 and not attackable) and true or false
	self.quiet = quiet or nil

	-- The level goes into the format pattern because the name may be secret (no concatenation). Written only when it
	-- reads otherwise: a unit back in sight, a stance or a fight tells the name again. A secret is always written.
	local pattern = (level and level > 0) and LevelPattern(R, level, quiet) or nil
	local said = self.said
	if Secret(name) or Secret(surname) or not said or said.name ~= name or said.surname ~= surname
		or said.pattern ~= pattern or said.both ~= both then
		if pattern then
			if both then
				self.name:SetFormattedText(Both(pattern), name, surname)
			else
				self.name:SetFormattedText(pattern, name)
			end
		elseif both then
			self.name:SetFormattedText(Both("%s"), name, surname)
		else
			self.name:SetText(name)
		end
		said = said or {}
		self.said = said
		if Secret(name) or Secret(surname) then
			said.name = nil
		else
			said.name, said.surname, said.pattern, said.both = name, surname, pattern, both
		end
	end
	-- (Only what you can attack has a level the game may hide: no skull after a friend's name.)
	if not attackable then level = nil end
	-- The plain name and surname, for the plaque's length (LayPlaque); a secret one is never read.
	local text = (not Secret(name) and type(name) == "string") and name or nil
	local second = (text and both and not Secret(surname) and type(surname) == "string") and surname or nil
	if text ~= self.nameText or second ~= self.surnameText then
		self.nameText, self.surnameText = text, second
		if self.plaqued then self:LayPlaque() end
	end

	-- White above a health bar; without a bar the name takes the color the bar would have had. A player's name is
	-- in their class color, friend or foe: an enemy's bar is red or yellow (U.Color), so the bar says which side, the
	-- name who. An enemy player with no bar is named in that red or yellow: the name says the side then. (Unless
	-- enemies' bars take their class color too, db.enemyColors: the name does as well.) A name in the bar (L.NAME_IN)
	-- stays white, so it reads on a bar in the same class color.
	local r, g, b = C.name[1], C.name[2], C.name[3]
	local stance = R.Stance(unit)
	local inBar = full and L.NAME_IN
	if inBar then
		if inBar.tapped and R.Tapped(unit) then r, g, b = inBar.tapped[1], inBar.tapped[2], inBar.tapped[3] end
	elseif R.Tapped(unit) then
		r, g, b = C.tapped[1], C.tapped[2], C.tapped[3]
	elseif R.IsPlayer(unit) and not full and stance ~= "friendly" and not db.enemyColors then
		local c = C[stance]
		r, g, b = c[1], c[2], c[3]
	elseif R.IsPlayer(unit) and (db.classColors or (db.enemyColors and stance ~= "friendly")) then
		local cr, cg, cb = R.ClassColor(unit)
		if Secret(cr) or cr then r, g, b = cr, cg, cb end
	elseif not full then
		-- Your own pet in your color; a friend's in a quieter green than the friend's own; anything else by what it
		-- is to you.
		local c = C[stance]
		if minion == "mine" then
			c = UI.colors.hot
		elseif minion and stance == "friendly" then
			c = C.pet
		end
		r, g, b = c[1], c[2], c[3]
	end
	if Secret(r) or Secret(g) or Secret(b) then
		said.r = nil
		self.name:SetTextColor(r, g, b)
	elseif said.r ~= r or said.g ~= g or said.b ~= b then
		said.r, said.g, said.b = r, g, b
		self.name:SetTextColor(r, g, b)
	end

	-- Their PvP flag's crest.
	local crest = R.Crest and R.Crest(unit) or nil
	if crest ~= self.crestShown then
		self.crestShown = crest
		UI.Crest(self.crest, crest, L.CREST)
		if self.besided then self:Beside() end
	end

	self:UpdateSeal(sealed and (rank or "player") or nil)
	local leadRank = self.plaqued and rank or nil
	if leadRank ~= self.leadRank or (leadRank and self.round ~= self.leadRound) then
		self.leadRank, self.leadRound = leadRank, self.round
		-- (A lead's rank is a plaque's: no plaque yet, no dragon to put away.)
		local dragon = self.tag and self.tag.dragon
		if dragon then Dragon(dragon, leadRank, self.round or L.TAG) end
	end

	-- Rank glyph: skull for a boss or hidden level, wings for an elite, star for a rare; none where a dragon says it
	-- (a seal, a lead's ring).
	local glyph, color
	if sealed or (self.plaqued and rank ~= nil) then
		glyph = nil
	elseif rank == "boss" or (level and level == 0) then
		glyph, color = "skull", C.unknown
	elseif rank == "elite" then
		glyph, color = "wings", C.gold
	elseif rank == "rareelite" then
		glyph, color = "wings", C.silver
	elseif rank == "rare" then
		glyph, color = "star", C.silver
	end
	local ranked = self.rank:IsShown()
	if glyph ~= said.glyph or color ~= said.glyphColor then
		said.glyph, said.glyphColor = glyph, color
		self.rank:SetShown(glyph ~= nil)
		if glyph then
			self.rank:SetTexCoord(L.GlyphCoords(glyph))
			self.rank:SetVertexColor(color[1], color[2], color[3])
		end
	end

	-- The line under a name: a player's guild (green, in your color when it is yours too), what an NPC does, whose
	-- a pet is (yours needs no saying). A friendly player's guild is there on their full plate too, between the name
	-- and the bar; anyone else's line only on a name. Behind a wall a plate says what it says in sight (chosen).
	local title, ink = nil, UI.colors.head
	local named = not full and self.chosen ~= "full"
	if player and ns.guilds and (named or self.kind == "player") then
		local yours
		title, yours = self:Guild()
		ink = yours and UI.colors.hot or C.guild
	elseif named and minion then
		-- (Quieter than the name over it: a pet's name is soft already, and an NPC's title's ink would outshine it.)
		if db.titles and minion == "theirs" and (self.plaqued or self:IsFriend()) then
			-- (Not seen yet, behind walls: asked once it is, as an NPC's title.)
			if self.kin == nil and self.unseen and R.OwnerKnown and not R.OwnerKnown(unit) then
				self.titleWaits = true
			else
				title = self:Kin()
			end
			ink = C.kin
		end
	elseif named and not player and db.titles and (self.plaqued or self:IsFriend()) then
		-- (Not seen yet, behind walls: the game's tooltip is built once it is, Fade. Most never are.)
		if self.unseen and R.TitleKnown and not R.TitleKnown(name) then
			self.titleWaits = true
		else
			title = R.Title(unit, name)
		end
		if Secret(name) then self.lineWaits = true end   -- (no title read off a secret name)
	end
	local had = self.title:IsShown()
	if had ~= (title ~= nil) then self.title:SetShown(title ~= nil) end
	if title and title ~= self.titleText then
		self.titleText = title
		self.title:SetText(title)
	end
	if title and ink ~= self.titleInk then
		self.titleInk = ink
		self.title:SetTextColor(ink[1], ink[2], ink[3])
	end
	-- A title moves the name; a rank glyph widens a plaque.
	if had ~= (title ~= nil) or (not full and self.plaqued and ranked ~= (glyph ~= nil)) then self:ArrangeMode() end
end

-- A seal's face for a level's color: a deep shade of it that white digits read on (`deep`: how deep, L.SEAL_DEEP
-- unless told). Kept by color and depth: the game has a handful of each.
LEVELS.faces = {}
function LEVELS.Face(r, g, b, deep)
	deep = deep or L.SEAL_DEEP
	local key = (math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5)) * 128 + deep
	local face = LEVELS.faces[key]
	if not face then
		face = { Theme.Deep(r, g, b, deep) }
		LEVELS.faces[key] = face
	end
	return face
end

-- The seal for a rank (nil: none): the level in it (a skull for one the game hides), its dragon round it, its face
-- in the level's color. An enemy player's ("player"): no dragon, its face a lighter shade of their class color
-- (L.SEAL_CLASS_DEEP), the level white on it (a class the game keeps secret: as a creature's).
function Plate:UpdateSeal(rank)
	local seal = self.seal
	if rank ~= self.sealRank then
		self.sealRank = rank
		seal:SetShown(rank ~= nil)
		if rank then self:Sealed() end
		if seal.dragon then Dragon(seal.dragon, rank, L.SEAL) end
		-- (How far its dragon reaches past the seal's middle, for the room the plate takes: Room.)
		local art = UI.RankDragon(rank, L.SEAL)
		self.sealReach = rank and (art and art.span / 2 or L.SEAL / 2) or nil
		seal.said = nil
		if self.besided then self:Beside() end
		-- (Crowd control stands past the dragon, and the plate's room takes it.)
		ns.Auras.Side(self)
		if self.berthAt then self:Berth() end
	end
	if not rank then return end
	-- (The level again only when it is another: the name is told again at every change of the unit's stance.)
	local level = self.read.Level(self.unit)
	local said = (not level or level <= 0) and 0 or level
	if said == seal.said then return end
	seal.said = said
	local hidden = said == 0
	seal.skull:SetShown(hidden)
	seal.level:SetShown(not hidden)
	local R, face = self.read, nil
	local r, g, b
	if rank == "player" then r, g, b = R.ClassColor(self.unit) end
	local classed = r ~= nil and not (Secret(r) or Secret(g) or Secret(b))
	if classed then
		face = LEVELS.Face(r, g, b, L.SEAL_CLASS_DEEP)
	elseif hidden then
		face = LEVELS.Face(C.unknown[1], C.unknown[2], C.unknown[3])
	end
	if not hidden then
		seal.level:SetText(level)
		face = face or LEVELS.Face(R.LevelColor(level))
	end
	seal.face:SetVertexColor(face[1], face[2], face[3])
end

-- Edge color for the housing, tag, plaque and keel: your color while the plate is marked (gold for your focus), else
-- gold for elite or boss, silver for rare; lifted with the plate.
function Plate:UpdateEdge()
	local rank = self.read.Rank(self.unit)
	local color = Skin.colors.metal
	if self.marking then
		color = ACTIVE
	elseif rank == "elite" or rank == "boss" then
		color = C.gold
	elseif rank == "rare" or rank == "rareelite" then
		color = C.silver
	end
	self.rimColor = color
	if color ~= self.edgeColor then
		self.edgeColor = color
		-- Plain steel is the look's rim (ink in a comic, the dark of a screen); a rank's stays.
		local r, g, b
		if color == ACTIVE then
			if self.marking == "focus" then
				local gold = UI.colors.alert
				r, g, b = gold[1], gold[2], gold[3]
			else
				r, g, b = MarkColor()
			end
		else
			r, g, b = color[1], color[2], color[3]
		end
		if color == Skin.colors.metal then
			local rr, rg, rb = UI.LookRim()
			r, g, b = r * rr, g * rg, b * rb
		end
		r, g, b = Theme.Lift(r, g, b, self.lift)
		self.edge:SetVertexColor(r, g, b)
		if self.tag then self.tag.seam:SetVertexColor(r, g, b, 0.3) end
		-- (Plain metal leaves the game's art its own metal.)
		local meaning = color ~= Skin.colors.metal and (self.gameMeaningColor or {}) or false
		if meaning then
			self.gameMeaningColor = meaning
			meaning[1], meaning[2], meaning[3] = r, g, b
		end
		self.game.meaning = meaning
		self:TintGame()
		-- In a look's mini border the plate's own edge shows only to carry a meaning (a rank's gold or silver, your
		-- color on your target: a fine line along the look's border): plain, the look's rim is its edge.
		self:ShowEdge()
		local ring = self.ringColor or {}
		self.ringColor = ring
		ring[1], ring[2], ring[3] = r, g, b
		self:TintRing()
		if self.plaque then self.plaque.strip:SetVertexColor(r, g, b) end
		self:ShowPlaque()
	end
	self:PaintKeel()
end

function Plate:UpdateHealth()
	-- A name has no bar to fill: its health is read when the bar shows again (UpdateMode), at once, not glided.
	if self.mode == "name" then
		self.healthStale = true
		return
	end
	local stale = self.healthStale
	self.healthStale = nil
	local R, unit, db = self.read, self.unit, ns.T.db
	R.FillHealth(self.health, unit, not (self.fresh or stale) and SMOOTH or nil)
	self:WriteHealth(self.healthText)
	-- Your finisher: a line where it opens, and under it the plate lights. The light's alpha is the game's own
	-- answer (health may be kept): handed over, never read.
	local share = (db.execute and R.CanAttack(unit) and R.Finisher()) or nil
	if share ~= self.executeAt then
		self.executeAt = share
		self.execute:SetShown(share ~= nil)
		if share or self.finish then self:FinishGlow():SetShown(share ~= nil) end
	end
	if share then self.finish:SetAlpha(R.Finish(unit, share)) end
	if ns.Doom then ns.Doom.Update(self) end
end

-- Writes the health text as the plate's kind has it (Plate:Look).
function Plate:WriteHealth(text)
	local R, unit, mode = self.read, self.unit, self:Look().health
	-- Every health event: the shown state and a plain alpha are told only when they change.
	if self.stripped then mode = "off" end
	local shown = mode ~= "off"
	if text.shyShown ~= shown then
		text.shyShown = shown
		text:SetShown(shown)
		if not shown then text:SetText("") end   -- (a name in the bar runs to it: none, no room kept)
	end
	if mode == "value" or mode == "both" then
		if mode == "both" then
			text:SetFormattedText("%s · %.0f%%", R.HealthValue(unit), R.HealthThrough(unit))
		else
			text:SetText(R.HealthValue(unit))
		end
		if text.shyAlpha ~= 1 then
			text.shyAlpha = 1
			text:SetAlpha(1)
		end
	elseif mode ~= "off" then
		text:SetFormattedText("%.0f%%", R.HealthThrough(unit))
		-- "hurt": the curve gives alpha 0 at full health. The result may be secret: pass it on, never test it.
		if mode == "hurt" then
			text.shyAlpha = nil
			text:SetAlpha(R.HealthThrough(unit, ns.Curves().hurt))
		elseif text.shyAlpha ~= 1 then
			text.shyAlpha = 1
			text:SetAlpha(1)
		end
	end
end

-- The bar's color. A plain color is kept (self.tone) so the next one is glided to; a secret one (a class
-- color, a threat the game answers only as a boolean) goes straight to the setters.
function Plate:SetTone(r, g, b)
	if Secret(r) or Secret(g) or Secret(b) then
		self.tone, self.health.toned = nil, nil
		self.health:SetStatusBarColor(r, g, b)
		self.health.wash:SetColorTexture(r, g, b, 0.10)
		return
	end
	-- (One table a plate, kept through every unit it shows.)
	local tone = self.toneKept or {}
	self.toneKept, self.tone = tone, tone
	tone[1], tone[2], tone[3] = r, g, b
	r, g, b = Theme.Lift(r, g, b, self.lift)
	-- (The bar's color as drawn: a plate that comes on a unit of the same color, or the same unit back, asks nothing.)
	local toned = self.health.toned
	if toned and toned[1] == r and toned[2] == g and toned[3] == b then return end
	toned = toned or {}
	self.health.toned = toned
	toned[1], toned[2], toned[3] = r, g, b
	self.health:SetStatusBarColor(r, g, b)
	self.health.wash:SetColorTexture(r, g, b, 0.10)
end

local function Close(a, b)
	return math.abs(a - b) < 1 / 255
end

function Plate:UpdateColor()
	soon[self] = nil   -- (told now: not again at the frame's end)
	local r, g, b, margin = U.Color(self.unit, ns.T.db, self.read)
	local was = self.margin
	self.margin = margin
	-- About to change hands, not yet lost: the bar's light breathes until it is safe again or gone.
	local warned = (ns.T.db.threatWarn and type(margin) == "number" and margin > 0 and margin < L.WARN.under) or nil
	if warned ~= self.warned then
		self.warned = warned
		if warned then self:Animate() end
	end
	local tone = self.tone
	if self.fresh or not tone or Secret(r) or Secret(g) or Secret(b) then
		self.glide = nil
		self:SetTone(r, g, b)
		return
	end
	if Close(tone[1], r) and Close(tone[2], g) and Close(tone[3], b) then return end
	-- Threat moves along its run; anything else (a tap, a fight begun) is a change of state and jumps.
	if type(margin) ~= "number" or type(was) ~= "number" then
		self.glide = nil
		self:SetTone(r, g, b)
		return
	end
	local glide = self.glided or {}   -- (one list a plate, written over)
	self.glided = glide
	glide[1], glide[2], glide[3], glide[4], glide[5], glide[6], glide.at = tone[1], tone[2], tone[3], r, g, b, 0
	self.glide = glide
	-- Threat becoming secure is good news: the bar lights once.
	if margin == 1 and was < 1 then self.hold = HOLD end
	self:Animate()
end

function Plate:UpdateMark()
	local index, there = self.read.RaidMark(self.unit)
	-- Skip the raid mark when the tag already shows it.
	local info = self.tagInfo
	if there and info and info.mark and not Secret(index) and index == info.mark then there = false end
	self.marked = there == true
	-- (Told again only when it changed: every plate that comes asks. A secret mark is always told.)
	if Secret(there) or Secret(index) then
		self.markSaid = nil
	elseif self.markSaid == (there and index or false) then
		return
	else
		self.markSaid = there and index or false
	end
	self.mark:SetShown(there)
	if there then SetRaidTargetIconTexture(self.mark, index) end
	if self.besided then self:Beside() end
end

-- For addons that draw beside a plate (ShyHits). Returns `full, left, right, top, half, lift, tall`:
-- whether there is a housing; how far the plate's pieces reach past the housing's left end, right end
-- and top (for a name-only plate, the name's top relative to the housing's position; may be negative);
-- then the housing's half width, its height above the nameplate's bottom, and its height.
-- In UI units at the plate's size: computed, not measured (the game's own nameplate scaling never reaches a plate).
function Plate:Room()
	local db = ns.T.db
	local s, full = self:Scale(), self.mode == "full"
	local out = L.CORNER.gap + L.CORNER.t
	local right = out
	if self.tagInfo then
		local per = self:Pixel()
		right = right + L.TagWidth(self.tagInfo.count, per) + L.Px(L.CELL_GAP, per)
	end
	if self.marked and not self.besided then right = right + L.MARK_GAP + L.MARK end
	-- (A seal's dragon reaches past the housing's left end; crowd control stands past that.)
	local left, top = self:Reach(), nil
	if full then
		top = self.nameInside and 0 or self:NameGap() + self.nameSize + 2
		if self.title:IsShown() then top = top + L.TITLE + L.TITLE_GAP end
		if db.auras or db.steal then top = top + ns.Game.Rise() + L.AURA_H * ns.Auras.Scale() end
		if db.control and not (self.unit ~= nil and self:IsFriend()) then
			local wide, high = self:Side()
			left, top = left + L.AURA_GAP + wide, math.max(top, (high - L.HEALTH) / 2)
		end
	else
		top = L.NAME_LIFT - L.LIFT + self.nameSize + 2 - L.HEALTH
		-- (The line under a name raises it: over a plaque's ring by the ring's foot as well. ArrangeMode.)
		if self.title:IsShown() then
			top = top + L.TITLE + L.TITLE_GAP
			if self.plaqued then top = top + math.ceil((L.PLAQUE.rise + L.PLAQUE.round) / 2) end
		end
		if self.plaqued then top = top + math.ceil(L.PLAQUE.rise / 2) end
		if self.marked then top = top + L.MARK + 2 end
	end
	return full, left * s, right * s, top * s, self.width * s / 2, L.LIFT * s, L.HEALTH * s
end

-- How far the plate's own pieces reach past the housing's left end: the target's corners, a seal's dragon.
function Plate:Reach()
	local left = L.CORNER.gap + L.CORNER.t
	-- (A style's row left of the bar: Beside.)
	if self.besided then return math.max(left, self.besideReach or 0) end
	if self.sealReach then left = math.max(left, -L.SEAL_AT + self.sealReach) end
	return left
end

-- Crowd control's room left of the bar (Auras.Side), at its most: width and height.
function Plate:Side()
	local db = ns.T.db
	local n, size = db.controlMost or 1, ns.Auras.Scale()
	return (L.AURA_W * L.CONTROL * n + L.AURA_GAP * (n - 1)) * size, L.AURA_H * L.CONTROL * size
end

-- Target

-- Every plate is told on every target change: one already showing what it is asked to show is left alone.
-- (A flash in progress ends on the mark's own color; a mark whose alpha the game picked is always told again.)
function Plate:SetTargetMark(shown, r, g, b)
	local style = MarkStyle()
	shown = shown and true or false
	if shown == self.markShown and (not shown or (style == self.markStyle and r == self.markR and g == self.markG and b == self.markB)) then
		return
	end
	self.markShown, self.markStyle, self.markR, self.markG, self.markB = shown, style, r, g, b
	local corners, line = shown and style == "corners", shown and style == "line"
	if (corners or line) and not self.corners then self:BuildTarget() end
	if self.corners then
		for _, t in ipairs(self.corners) do t:SetShown(corners) end
		for _, t in pairs(self.line) do t:SetShown(line) end
	end
	if shown then
		for _, t in ipairs(self.pieces) do
			t:SetVertexColor(r, g, b)
			t:SetAlpha(1)
		end
	end
end

-- Marks the target (accent) or the focus (gold), and dims the others.
-- picked: the mode was picked just now (Update), and is not picked again.
function Plate:UpdateTarget(picked)
	local R, unit, db = self.read, self.unit, ns.T.db
	if not picked then self:UpdateMode() end   -- the target is never name only
	local isTarget, secret = R.IsTarget(unit)
	local dim = (R.Exists("target") and not self.alone) and db.dim or 1
	local full = self.mode == "full"   -- has a housing to mark
	local was = self.locked

	if secret then
		-- IsTarget is secret: show the mark on every plate and let SetAlphaFromBoolean pick the target's.
		self.aimed = true   -- not known: the next change of target or focus tells it again (Driver.lua)
		P.aimed[self] = true
		self.locked = nil
		self.marking = nil   -- (no color can be picked by a secret: the alpha alone tells it)
		self.aimSecret, self.aimTarget, self.aimFocus = true, isTarget, nil
		self:AimArt()
		self:UpdateLift()
		self:SetTargetMark(full, MarkColor())
		for _, t in ipairs(self.pieces) do t:SetAlphaFromBoolean(isTarget, 1, 0) end
		self.markShown = -1   -- the pieces' alpha is the game's now: the next mark is told whole
		local alphas = self.alphas or {}
		self.alphas = alphas
		alphas[1], alphas[2], alphas.secret = dim, isTarget, true
		self:Fade()
		self:UpdateCombo(false)
		return
	end

	local isFocus, focusSecret = R.IsFocus(unit)
	local focused = not focusSecret and isFocus and not isTarget
	-- Your target, your focus, or not known: the plates a change of target or focus can change (Driver.lua).
	self.aimed = (isTarget or focusSecret or isFocus) and true or nil
	P.aimed[self] = self.aimed
	self.locked = isTarget or nil
	if not isTarget then self.lock = nil end   -- cancel a flash in progress
	self.marking = MarkStyle() == "lift" and (isTarget and "target" or focused and "focus") or nil
	self.aimSecret, self.aimTarget, self.aimFocus = nil, isTarget, focused
	self:AimArt()
	self:UpdateLift()
	if focused then
		local gold = UI.colors.alert
		self:SetTargetMark(full, gold[1], gold[2], gold[3])
	else
		self:SetTargetMark(full and isTarget, MarkColor())
	end
	local alphas = self.alphas or {}
	self.alphas = alphas
	alphas[1], alphas[2], alphas.secret = isTarget and 1 or dim, nil, nil
	self:Fade()
	self:UpdateCombo(isTarget)
	-- Newly targeted: the mark flashes white, then settles to the accent.
	if isTarget and not was and not self.fresh and full and MarkStyle() ~= "none" then
		self.lock = LOCK
		self:Animate()
	end
end

-- Behind a wall or in sight again (Driver.lua): its mode and its alpha. again: told even if it stays behind (the
-- setting changed).
function Plate:Wall(behind, again)
	behind = behind or nil
	if behind == self.behind and not again then return end
	self.behind = behind
	if not self.unit or not self.read.Exists(self.unit) then return end
	if not self:Remode() then self:Fade() end
end

-- The mode picked again (a wall, a fight begun or ended). A plate that changes it is told what goes with it, as a
-- change of stance does: the bar back with its health (UpdateMode), its color, the alpha with the target's mark,
-- its berth. True if it changed.
function Plate:Remode()
	local mode = self.mode
	self:UpdateMode()
	if self.mode == mode then return false end
	self:UpdateColor()
	self:UpdateTarget(true)
	self:Berth()
	return true
end

-- A target came or went and this plate is neither (Driver.lua): only its alpha changes. One whose last answer
-- was secret, or never given, is told whole.
function Plate:Redim(dim)
	local alphas = self.alphas
	if not alphas or alphas.secret or self.aimed then
		self:UpdateTarget()
		return
	end
	alphas[1] = self.alone and 1 or dim
	self:Fade()
end

-- Your own pet's plate stands out. It isn't dimmed beside your target (UpdateTarget). And it is drawn over every
-- other plate, so a mob in front can't cover it.
-- Nameplates are drawn in the world, each with what is on it: no layer of a frame on one lifts it over another. So
-- your pet's plate leaves its nameplate for a frame over them all and over hit numbers (under windows), anchored to
-- it. That frame hangs from the world's frame, as nameplates do: the plate keeps their size, not the UI's, and
-- stays when the UI is hidden. A frame of ours left on the nameplate (the tether) shows and hides it with it.
-- A protected plate can't move in a fight: it waits for the end (Driver.lua).
local over
local function Tether(self)
	local tether = CreateFrame("Frame")
	tether:SetScript("OnShow", function()
		if self.lifted and self.unit then self.root:Show() end
	end)
	tether:SetScript("OnHide", function()
		if self.lifted and self.unit then self.root:Hide() end
	end)
	self.tether = tether
	return tether
end

function Plate:Layer()
	local own = self.minion == "mine"
	local root = self.root
	if own ~= (self.alone == true) then
		self.alone = own or nil
		if self.alphas then self:Redim(self.read.Exists("target") and ns.T.db.dim or 1) end
	end
	if own == (self.lifted == true) and not self.relayer then return end
	local nameplate = self.nameplate
	if not nameplate then return end
	if InCombatLockdown() and root:IsProtected() then
		P.layering = true
		return
	end
	self.lifted, self.relayer = own or nil, nil
	local tether = self.tether
	if own then
		if not over then
			over = CreateFrame("Frame", nil, WorldFrame)
			over:SetAllPoints()
			over:SetFrameStrata(L.PET_OVER.strata)
			over:SetFrameLevel(L.PET_OVER.level)
		end
		self.depth = self.depth or root:GetFrameLevel()   -- (its level on a nameplate, for when it goes back)
		root:SetParent(over)
		root:SetFrameStrata(L.PET_OVER.strata)
		root:SetFrameLevel(L.PET_OVER.level + 1)
		self:Levels()
		self:Size()
		tether = tether or Tether(self)
		tether:SetParent(nameplate)
		tether:Show()
		-- Its berth left with it: the game stacks it by a stand-in on the tether, over the same spot.
		if not self.pin then
			self.pin = P.Staked(CreateFrame("Frame", nil, tether))
			self.pin:SetAllPoints(self.berth)
		end
	else
		if tether then tether:Hide() end
		root:SetParent(nameplate)
		root:SetFrameStrata(self.layer)
		if self.depth then root:SetFrameLevel(self.depth) end
		self:Levels()
		self:Size()
	end
	nameplate:SetStackingBoundsFrame(self:Stake())
end

-- The frame the game stacks this plate by: its berth, or the stand-in while it is lifted off its nameplate.
function Plate:Stake()
	return self.lifted and self.pin or self.berth
end

-- The plate's alpha: dimmed beside a target, faded or gone behind a wall unless it is your target, and quieted while
-- a dialog has the screen (ns.quiet, 0 to 1).
-- alphas = { alpha, isTarget }: a target known only as a secret (isTarget given) picks full or alpha itself.
function Plate:Fade()
	local shade, quiet = self.alphas, ns.quiet or 1
	if not shade then return end
	if self.titleWaits and not (self.unseen or self.gone) then
		self.titleWaits = false
		self:UpdateName()
	end
	-- Unseen plates wait at alpha 0 until the first wall check without seeding self.veil = 0, so a unit that
	-- spawns in sight appears immediately at full alpha instead of running a fade-in transition.
	local wall = self.unseen and 0 or Veiled(self, self.gone and 0 or self.behind and L.WALL.alpha or 1)
	-- (A mob that casts is never dimmed beside your target: its cast is yours to answer.)
	local dim = self.casting and 1 or shade[1]
	if shade.secret then
		self.faded = nil
		self.root:SetAlphaFromBoolean(shade[2], quiet, dim * quiet * wall)
	else
		local alpha = dim * quiet * (self.locked and 1 or wall)
		if alpha == self.faded then return end
		self.faded = alpha
		self.root:SetAlpha(alpha)
	end
end

-- Mouseover highlight on the bar and edge. Returns whether the unit is hovered.
function Plate:UpdateHover()
	local over, secret = self.read.IsMouseover(self.unit)
	local hovered = not secret and over
	P.hovered[self] = hovered or nil
	if hovered == self.hovered then return hovered end
	self.hovered = hovered
	self:UpdateLift()
	return hovered
end

-- A texture of the plate's art that shines with its state (UI.Shine), its shine made in `layer` at `sub`.
function Plate:Shiny(texture, owner, layer, sub)
	UI.Shine(texture, owner, layer, sub)
	self.shines[#self.shines + 1] = texture
	return texture
end

-- The plate's state (see L.STATE): marked, under the mouse, or at rest. Every color that is ours is told again; a
-- secret one (a class color) is left as it is.
function Plate:UpdateLift()
	local k, shine = 0, 0
	local state = (self.marking and L.STATE.active) or (self.hovered and L.STATE.hover) or nil
	if state then k, shine = state.lift, state.shine end
	local edge = self.marking ~= self.edgeMarked
	local lifted, shone = k ~= (self.lift or 0), shine ~= (self.shine or 0)
	if not (lifted or shone or edge) then return end
	self.lift, self.shine, self.edgeMarked = k, shine, self.marking
	if shone then
		for _, t in ipairs(self.shines) do UI.SetShine(t, shine) end
	end
	self.edgeColor = false
	if self.unit then self:UpdateEdge() end
	-- (Its colors only where they are lifted another way: a target under the mouse keeps the target's.)
	if lifted then
		local tone = self.tone
		if tone then self:SetTone(tone[1], tone[2], tone[3]) end
		self:TintAccent()
		self:TintTag()
	end
end

-- Combo points

-- The keel takes the housing's edge color, or gold at full combo points. A palette table changes in place
-- with the theme, so Paint forgets the one told last.
function Plate:PaintKeel()
	local color = self.rimColor or Skin.colors.metal
	if self.combo.points == L.COMBO.count or (color == ACTIVE and self.marking == "focus") then
		color = UI.colors.alert
	end
	local r, g, b
	if color == ACTIVE then r, g, b = MarkColor() else r, g, b = color[1], color[2], color[3] end
	r, g, b = Theme.Lift(r, g, b, self.lift)
	-- (Told only in another color: it is asked at every combo point and every change of the edge.)
	local was = self.keelColor
	if was and was[1] == r and was[2] == g and was[3] == b then return end
	was = was or {}
	self.keelColor = was
	was[1], was[2], was[3] = r, g, b
	self.keel.art:SetVertexColor(r, g, b)
end

-- Shown on the target while there are points, or empty when R.BuildsCombo. A secret count lights the
-- pips through a curve (R.ComboLit) and skips the flashes.
function Plate:UpdateCombo(isTarget)
	local R, combo, def = self.read, self.combo, L.COMBO
	if isTarget == nil then
		local secret
		isTarget, secret = R.IsTarget(self.unit)
		if secret then isTarget = false end
	end
	if not isTarget or not ns.T.db.combo or self.mode ~= "full" then
		if combo.up ~= false then
			combo.up = false
			combo:Hide()
		end
		combo.points = nil
		self:Stack()
		return
	end
	local points, source = R.Combo()
	local secret = Secret(points)
	local up = (secret or points > 0 or R.BuildsCombo(self.unit)) and true or false
	if up ~= combo.up then
		combo.up = up
		if up and not combo.pips[1] then P.Pips(combo) end
		combo:SetShown(up)
	end
	self:Stack()
	for i, pip in ipairs(combo.pips) do
		if secret then
			local lit = R.ComboLit(source, i, def.count)
			pip.fill:SetAlpha(lit)
			pip.glow:SetAlpha(lit)
			pip.lit = nil
		else
			local lit = i <= points and 1 or 0
			if lit ~= pip.lit then
				pip.lit = lit
				pip.fill:SetAlpha(lit)
				pip.glow:SetAlpha(lit)
			end
		end
	end
	local was = combo.points
	combo.points = not secret and points or nil
	self:PaintKeel()
	if secret then
		for _, pip in ipairs(combo.pips) do pip.flash:SetAlpha(0) end
		return
	end
	if was and points > was and not self.fresh then
		for i = was + 1, points do combo.flashes[i] = GAIN end
	end
	self:Animate()
end

-- Animation: the target flash, pip flashes and the full-combo gleam

local function Lights(self, elapsed)
	local busy = false

	local swelling = self.swelling
	if swelling then
		swelling.at = swelling.at + elapsed
		local t = math.min(1, swelling.at / L.SWELL.glide)
		if t >= 1 then self.swelling = nil else busy = true end
		self:Size(swelling.from + (1 - swelling.from) * t * (2 - t))
	end

	local glide = self.glide
	if glide then
		glide.at = glide.at + elapsed
		local t = glide.at / GLIDE
		if t >= 1 then
			self.glide = nil
			self:SetTone(glide[4], glide[5], glide[6])
		else
			t = t * (2 - t)   -- eases out
			self:SetTone(glide[1] + (glide[4] - glide[1]) * t, glide[2] + (glide[5] - glide[2]) * t, glide[3] + (glide[6] - glide[3]) * t)
			busy = true
		end
	end

	local hold = self.hold
	if hold then
		hold = hold - elapsed
		local light = self.health.light
		if hold <= 0 then
			self.hold = nil
			light:Hide()
		else
			self.hold = hold
			light:SetAlpha(HOLD_LIGHT * hold / HOLD)
			light:Show()
			busy = true
		end
	end

	if self.warned then
		local breath = ((self.breath or 0) + elapsed) % L.WARN.period
		self.breath = breath
		self:WarnLight():SetAlpha(L.WARN.light * (0.5 - 0.5 * math.cos(breath / L.WARN.period * 2 * math.pi)))
		busy = true
	elseif self.breath then
		self.breath = nil
		self.health.warn:SetAlpha(0)
	end

	if self.lock then
		local left = self.lock - elapsed
		self.lock = left > 0 and left or nil
		local t = left > 0 and left / LOCK or 0
		local r, g, b = MarkColor()
		r, g, b = r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
		for _, piece in ipairs(self.pieces) do piece:SetVertexColor(r, g, b) end
		busy = busy or left > 0
	end

	local combo, count = self.combo, L.COMBO.count
	local points = combo.points
	if points and combo:IsShown() then
		local full = points == count
		local at
		if full then
			combo.gleam = (combo.gleam + elapsed) % GLEAM
			at = combo.gleam / GLEAM * count * 3 - 1   -- crosses the pips in the first third of the cycle
			busy = true
		end
		for i, pip in ipairs(combo.pips) do
			local light = i <= points and SHINE or 0
			local left = combo.flashes[i]
			if left then
				left = left - elapsed
				combo.flashes[i] = left > 0 and left or nil
				if left > 0 then
					light = math.max(light, 0.85 * left / GAIN)
					busy = true
				end
			end
			if full then
				local off = (at - (i - 0.5)) / 0.7
				light = math.max(light, 0.55 * math.exp(-off * off))
			end
			pip.flash:SetAlpha(light)
		end
	end

	if not busy then
		self.animating = nil
		self.lights:SetScript("OnUpdate", nil)
	end
end

local Lit = Shy.Clocked("plates: flashes", function(lights, elapsed) Lights(lights.plate, elapsed) end)

function Plate:Animate()
	Lights(self, 0)
	if self.swelling or self.lock or self.glide or self.hold or self.warned or next(self.combo.flashes) or self.combo.points == L.COMBO.count then
		self.animating = true
		self.lights:SetScript("OnUpdate", Lit)
	end
end

-- The game's nameplate style changed (Driver.lua hears the game's settings change): a plate wearing the game's art
-- or fill wears that style's now, at its height.
function P.Styled(name)
	if type(name) ~= "string" or name:lower() ~= "nameplatestyle" then return end
	if ns.Driver and ns.Driver.Restyle then ns.Driver.Restyle() end
end
