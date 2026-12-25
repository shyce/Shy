-- Everything drawn on one nameplate. Driver.lua creates plates and gives them units.
--
--          [ 8 ][ 6 ][11 ]        auras                         (Auras.lua)
--        14 Defias Pillager       level, name, rank glyph
--    [==========    62%][<> 5]   ( )   housing (health), tag cell, raid mark
--      \ / / / / /       /             keel: combo points
--      \[#][==Fireball 1.4]/           keel: cast row           (Cast.lua)
--       `----------------'
--
-- A plate has two modes: "full", as above, and "name", which is only the name and the line under it.
--
-- Names used here:
--   housing  the frame around the health bar. `shell` is the theme's version of it.
--   keel     the tray under the housing
--   tag      an icon with an optional count, set by another addon (Shy.addons.Plates:Tag). `lead` is one you're being
--            sent to. A full plate shows it in a compartment right of the bar. A name-only plate shows it left of the
--            name, in the "seat", and a lead also gets a "plaque" behind the name:  (?)= Innkeeper Farley =>
--   seal     a round badge with the level of an elite, rare or boss, at the bar's left end
--   marks    what shows a plate is your target or focus
--   bounds   the click area
--   berth    the space it keeps clear of other nameplates
--
-- Measuring anything on a nameplate errors (GetWidth, GetPoint, GetTextColor...). So offsets come from Layout.lua,
-- pieces that follow the name are anchored to it, and colors are set directly, without theme helpers that read them
-- back. Secret values go straight to setters. If no setter takes one, that piece is left out.

local ADDON, ns = ...
local L, U = ns.Layout, ns.Units
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local Secret = ns.Secret
local C = L.COLORS

local P = {}
ns.Plate = P

local Plate = {}
Plate.__index = Plate

P.all = setmetatable({}, { __mode = "k" })   -- every finished plate, spares included
-- Counts of theme and settings changes. A plate without a unit catches up when it next gets one (P.Fresh).
P.styled, P.arranged = 0, 0
-- Sets that let Driver.lua update only the plates a change can affect.
P.aimed = setmetatable({}, { __mode = "k" })     -- your target and focus, and plates where that answer is secret
P.hovered = setmetatable({}, { __mode = "k" })   -- under the mouse
P.mine = setmetatable({}, { __mode = "k" })      -- your pet, totems and guardians

-- The time budget for creating plates and debuff rows: `slice` ms per frame, the rest waits for later frames. The
-- first job in a frame always runs. GetTime doesn't change within a frame, so it identifies one.
P.MAKE = { slice = 3, frame = nil, spent = 0 }
-- Returns true if there is budget left this frame.
function P.Room()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then
		make.frame, make.spent = now, 0
		return true
	end
	return make.spent < make.slice
end
-- Budget left this frame, in ms.
function P.Left()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then make.frame, make.spent = now, 0 end
	return make.slice - make.spent
end
-- Time spent this frame, in ms.
function P.Spent()
	local make, now = P.MAKE, GetTime()
	if make.frame ~= now then make.frame, make.spent = now, 0 end
	return make.spent
end
-- Returns true if a job of about `ms` fits this frame, or is its first.
function P.Fits(ms)
	local spent = P.Spent()
	return spent == 0 or P.MAKE.slice - spent >= ms
end
-- Adds the time since `from` (a debugprofilestop value). Pass `was`, P.Spent() at `from`, if something inside the job
-- may have called Spend too, so its time isn't counted twice.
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
local ACTIVE = {}           -- scratch: the edge's color on a marked plate (UpdateEdge)
-- Times in seconds.
local LOCK = 0.3            -- the target mark's flash on a new target
local GAIN = 0.35           -- a pip's flash when its combo point arrives
local GLEAM = 2.4           -- between gleams at full combo points
local SHINE = 0.16          -- white added to every lit pip
local GLIDE = 0.3           -- the bar's change between threat colors
local HOLD = 0.6            -- the bar's flash when threat becomes secure
local HOLD_LIGHT = 0.4      -- how bright that flash is
local SMOOTH = Enum.StatusBarInterpolation.ExponentialEaseOut
-- Darkness of the empty part of a bar. Nearly opaque, so the theme's art behind it can't be mistaken for health.
local TROUGH = 0.85

local FONTS = {
	shy = nil,   -- UI.NameFont's default
	game = { roman = "Fonts\\FRIZQT__.TTF", russian = "Fonts\\FRIZQT___CYR.TTF" },
}

-- Settings. "look" means you haven't picked anything, so the nameplate style decides, or else the theme.

-- `part` is "border", "bar" or "font", `value` its setting. Returns "game", "theme" ("shy" for the font) or "none".
-- A theme with the game's art (UI.LookGameArt) always gets the game's bar and border, unless you picked no border.
local OURS = { border = "theme", bar = "theme", font = "shy" }
function P.PartOf(part, value)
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

-- `look` is the settings table for the unit's kind (Plate:Look). Without it, enemies'.
function P.Width(look)
	local width = (look or ns.T.db).width
	if width == "look" then return L.WIDTH end
	return width
end
function P.Level()
	local level = ns.T.db.level
	if level == "look" then return L.LEVEL end
	return level
end

-- Whether your target's plate is larger.
function P.Grows()
	local grow = ns.T.db.grow
	if grow == "look" then return L.GROW end
	return grow
end
-- Whether minor mobs' plates are smaller.
function P.Small()
	local small = ns.T.db.small
	if small == "look" then return L.SMALL end
	return small
end

function P.NameSize(look)
	local size = (look or ns.T.db).nameSize
	if size == "look" then return L.NAME_SIZE end
	return size
end

-- The nameplate style picked in the game's options.
local function Style()
	return tonumber(GetCVar(NamePlateConstants.STYLE_CVAR))
end
-- Which of the game's bar art goes with it: all but Classic use the same.
function P.GameStyle()
	return Style() == Enum.NamePlateStyle.Classic and "classic" or "modern"
end

-- The game's health bar height for that style, by the same rules as Blizzard's GetHealthBarHeight.
local LARGE = { "Modern", "Block", "HealthFocus" }
function P.GameBar()
	local style, C = Style(), NamePlateConstants
	if style == Enum.NamePlateStyle.Classic then return C.CLASSIC_HEALTH_BAR_HEIGHT end
	for _, name in ipairs(LARGE) do
		if style == Enum.NamePlateStyle[name] then return C.LARGE_HEALTH_BAR_HEIGHT end
	end
	return C.SMALL_HEALTH_BAR_HEIGHT
end

-- The game's bar fill by P.GameStyle.
local GAME = {
	classic = { fill = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill" },
	modern = { fill = "UI-HUD-CoolDownManager-Bar" },
}
-- The "game" border is our drawing of the game's thin line (UI.NativeLine), so it can take the theme's color.
-- GROUND  color of the dark fill inside the line, so the world doesn't show between line and bar
-- MEET    how far the line overlaps the bar's right and bottom ends. Without it a full bar looks a pixel short there.
local LINE = { GROUND = { 0.04, 0.04, 0.04, 0.9 }, MEET = 1 }

-- Applies the nameplate style's sizes to L and works out the housing's height. The game's bar and border art needs
-- the game's bar height: squeezed, its fine lines flicker as the camera moves. Returns true if anything changed, and
-- then every plate needs laying out.
function P.Measure()
	local styled = Theme.StyleWear("plates", L)   -- first, because it changes the values read below
	local game = P.Part("bar") == "game" or P.Part("border") == "game"
	local bar = (L.ART and L.ART.tall) or P.GameBar()
	local tall = game and bar + 2 * L.INSET or L.HOUSING
	if tall == L.HEALTH and not styled then return false end
	L.HEALTH = tall
	return true
end

-- Sets a bar's texture. `part` is "game" or "theme".
function P.Fill(bar, part)
	if bar.owned then return end   -- Cast.lua sets the fills of a style's cast row
	local style = part == "game" and P.GameStyle() or "theme"
	-- A theme with the game's art uses the theme's fill, the same as on unit frames.
	if UI.LookGameArt() then style = "theme" end
	-- A nameplate style can set a fill for the health bar (the one with a `wash`). That art also covers the
	-- empty part, so the track is transparent then.
	local art = part == "game" and L.ART or nil
	if art then style = bar.wash and "art" or "modern" end
	local worn = style == "art" and art.fill or style   -- two nameplate styles can both be "art", with other fills
	if bar.worn == worn then return end
	bar.worn = worn
	bar.toned = nil   -- the new texture needs its color set (Plate:Paint)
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
	-- Only our hatch tiles. An atlas set to tile draws nothing.
	bar.fill:SetHorizTile(style == "theme")
end

-- Returns the plates' font at a size, cached. It covers Cyrillic, Korean and Chinese names.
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

-- Returns how far above the middle of a bar `room` tall to pin text of `size`, so its digits look centered
-- (Theme.InkRise). `per` is pixels per unit. Cached by font, pixels and height.
local rises = {}
function P.Rise(size, room, per)
	local font = P.Font(size)
	local byPer = rises[font]
	if not byPer then
		byPer = {}
		rises[font] = byPer
	end
	local byRoom = byPer[per or 0]
	if not byRoom then
		byRoom = {}
		byPer[per or 0] = byRoom
	end
	local rise = byRoom[room]
	if not rise then
		-- Digits always use the family's Latin file.
		local files = FONTS[P.Part("font")]
		rise = Theme.InkRise(files and files.roman or Shy.FONT_ROUNDED, math.floor(size + 0.5), "OUTLINE", per and UIParent:GetEffectiveScale() * per / (UI.Per(UIParent) or per), room, per)
		byRoom[room] = rise
	end
	return rise
end

-- The height of a plate's housing and of the bar in it, in whole pixels.
function P.Tall(per)
	return L.Px(L.HEALTH, per)
end
function P.BarTall(per)
	return P.Tall(per) - 2 * L.Px(L.INSET, per)
end

-- Measures the tag count's font into L.TAG_DIGIT (the widest digit). It uses a string on UIParent because those on a
-- nameplate can't be measured.
local digits, measured
function P.MeasureDigit()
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

local MINI_SIDES = { "Top", "Foot", "Left", "Right" }
-- Some themes have separate art for small pieces (miniArt in ShyCore's Looks.lua). Its `face` is a background picture
-- of up to this many layers.
local FACE_LAYERS = 5
-- The layers of a theme's ring, bottom to top, and the UI.LookRingArt field that has each one's file.
local RING = { PARTS = { "grey", "base", "key", "light" }, FILES = { grey = "grey", base = "file", key = "key", light = "light" } }

-- Creates hidden textures for a face, from sublevel `sub` up.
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

-- The target mark's color, a lighter accent.
local function MarkColor()
	local r, g, b = Theme.Accent()
	local hot = UI.colors.hot
	return r + (hot[1] - r) * 0.35, g + (hot[2] - g) * 0.35, b + (hot[3] - b) * 0.35
end

-- Building

local playerClass

-- Called between the steps of P.Create. When Driver.lua is building a spare plate, this may pause until next frame.
local function Pace()
	if P.Pace then P.Pace() end
end

P.NONE = {}   -- a shared empty list, never write to it

-- The steps of building a plate, timed separately for the task manager.
P.PARTS = {
	housing = Shy.Clocked("plates: a plate built, its housing", function(self, shell, span, per)
		UI.Panel(shell, { hud = true, mini = true, brackets = false, line = false, fill = UI.colors.panel,
			told = { span or P.Width(), L.HEALTH, per or self:Pixel() } })
	end),
	tag = Shy.Clocked("plates: a plate built, its tag", function(self) self:BuildTag() end),
	seal = Shy.Clocked("plates: a plate built, its seal", function(self)
		self:BuildSeal()
		self.pieces = P.NONE   -- the target mark's textures, created by Plate:SetTargetMark
	end),
	keel = Shy.Clocked("plates: a plate built, its keel", function(self) self:BuildKeel() end),
	cast = Shy.Clocked("plates: a cast row made", function(self) ns.Cast.Build(self) end),
	laid = Shy.Clocked("plates: a plate built, laid out", function(self) self:Arrange() end),
	painted = Shy.Clocked("plates: a plate built, painted", function(self) self:Paint() end),
}

-- Makes a frame usable for the game's nameplate stacking. That goes by what is drawn on it, so an empty frame would
-- take no space.
function P.Staked(frame)
	local fill = frame:CreateTexture()
	fill:SetAllPoints()
	fill:SetColorTexture(0, 0, 0, 0)
	return frame
end

-- `reader` returns data about the unit, with the functions of Units.lua (the default). Sample plates pass another one.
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

	-- The root is the size of the housing, which fills it. A nameplate moves with the camera by fractions of a pixel.
	-- Rounding the root makes the whole plate move by full pixels, so its edges don't shimmer.
	local root = CreateFrame("Frame", nil, parent)
	root:SetRoundLayoutToNearestPixel(true)
	-- The game fades nameplates that are far away or behind walls. Our layers would show through each other, so the
	-- plate ignores that alpha and we set the root's instead.
	root:SetIgnoreParentAlpha(true)
	-- Plate:Size sets the scale, so the size of a pixel is known without measuring the nameplate.
	root:SetIgnoreParentScale(true)
	self.root = root
	self.layer = root:GetFrameStrata()   -- kept when the plate moves to a nameplate, whose strata is WORLD
	local house = CreateFrame("Frame", nil, root)
	house:SetAllPoints()
	self.house = house
	-- With the theme's border, build the panel now at its final width, so it doesn't have to be built in combat.
	-- Otherwise LayShell builds it if it's ever needed.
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
	-- The theme's surface texture, inside the edge.
	self.surface = UI.LookSurface(house, "BACKGROUND", 1)
	self.surface:SetPoint("TOPLEFT", L.INSET, -L.INSET)
	self.surface:SetPoint("BOTTOMRIGHT", -L.INSET, L.INSET)
	-- Shifts the theme's background picture (LayMini), so plates don't all look the same.
	self.seed = { math.random(), math.random() }
	Pace()

	local health = Bar(house)
	self.health = health
	-- A faint tint of the bar's color on its empty part.
	health.wash = health:CreateTexture(nil, "BACKGROUND", nil, 1)
	health.wash:SetAllPoints()
	-- Flashes when threat becomes secure (UpdateColor).
	health.light = health:CreateTexture(nil, "OVERLAY")
	health.light:SetAllPoints()
	health.light:SetColorTexture(1, 1, 1, 1)
	health.light:SetBlendMode("ADD")
	health.light:SetAlpha(0)
	health.light:Hide()
	-- The line at your finisher's health threshold. On a separate frame, so nothing on the bar covers it.
	local executeLayer = CreateFrame("Frame", nil, house)
	executeLayer:SetAllPoints(health)
	executeLayer:SetFrameLevel(house:GetFrameLevel() + 4)
	self.executeLayer = executeLayer
	self.execute = executeLayer:CreateTexture(nil, "OVERLAY")
	self.execute:SetColorTexture(1, 1, 1, 0.55)
	self.execute:SetWidth(1)
	self.execute:Hide()

	-- `rim` holds the edge, above the bars. `over` further down holds the text, above the edge.
	local rim = CreateFrame("Frame", nil, house)
	rim:SetAllPoints()
	rim:SetFrameLevel(house:GetFrameLevel() + 4)
	self.rim = rim
	self.edge = Sliced(rim, "BORDER", 0, L.EDGE, L.EDGE_SLICE)
	self.edge:SetAllPoints()
	self:Shiny(self.edge, rim, "BORDER", 1)
	-- The "game" border (LayGame).
	self.gameBack = house:CreateTexture(nil, "BACKGROUND", nil, 3)
	self.gameBack:Hide()
	self.gameLine = CreateFrame("Frame", nil, rim)
	self.gameLine:Hide()
	Pace()
	-- A theme's mini border, either a strip of art per side or one rim (LayMini). Created on first use.
	self.mini = {}
	local over = CreateFrame("Frame", nil, house)
	over:SetAllPoints()
	over:SetFrameLevel(house:GetFrameLevel() + 5)
	self.over = over
	local marks = CreateFrame("Frame", nil, root)
	marks:SetAllPoints()
	marks:SetFrameLevel(house:GetFrameLevel() + 5)
	self.marks = marks
	self:Levels()
	self.healthText = Text(over, L.TEXT, "RIGHT")
	self.healthText:SetPoint("RIGHT", health, "RIGHT", -L.TEXT_INSET, 0)

	-- The name has only one anchor, so its width follows its text and its neighbors can anchor to its ends.
	self.name = Text(root, P.NameSize())
	-- The faction crest of a player flagged for PvP.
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

	self.bounds = CreateFrame("Frame", nil, root)
	self.berth = P.Staked(CreateFrame("Frame", nil, root))
	Pace()

	local parts = P.PARTS
	-- The tag, cast row and debuff row are created on first use (Plate:Tagged, Cast.lua, Auras.Attach).
	parts.seal(self)
	Pace()
	parts.keel(self)
	Pace()
	if ns.Doom then ns.Doom.Build(self) end
	self:Levels()   -- again, for the seal and keel

	-- Runs the animations. It has an OnUpdate only while one is active.
	self.lights = CreateFrame("Frame", nil, root)
	self.lights.plate = self
	Pace()
	parts.laid(self)
	Pace()
	parts.painted(self)
	-- Snap the housing and everything in it to pixels. The tag's and seal's rings aren't in it: rounded separately,
	-- their layers would drift off center.
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(house, true)
	self.styled, self.arranged = P.styled, P.arranged
	P.all[self] = true
	return self
end

-- Applies settings and theme changes the plate missed while it had no unit.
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

-- Pieces few plates need, created on first use.

-- The pulse on the bar when threat is about to change hands.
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

-- A glow behind the housing when your finisher can be used.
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

-- The text for your threat on your target (Threat.lua).
function Plate:ThreatWords()
	if not self.threatText then
		self.threatText = Text(self.over, L.TEXT - 1, "LEFT")
		self:ThreatAt()
	end
	return self.threatText
end

-- Returns the region at the left end of the health number, and how far its middle is above the bar's. That's the health
-- text, or the DoT check mark's frame left of it (Doom.lua) while a mob has your DoTs. Lua can't tell whether the check
-- mark is visible, so its room is kept for as long as the DoTs last.
function Plate:NumberStart()
	local doom = self.doom
	if doom and doom.shown then return doom.gate, 0 end
	return self.healthText, self:Rise(L.HEALTH_TEXT or L.TEXT)
end

-- Call when NumberStart's result changes.
function Plate:NumberMoved()
	if not (self.nameInside and L.NAME_IN) then return end
	self:ThreatAt()
	self:NameEnd()
end

-- Places it at the bar's left end, or before the health text when the name is there.
function Plate:ThreatAt()
	local text = self.threatText
	if not text then return end
	text:ClearAllPoints()
	if self.nameInside and L.NAME_IN then
		local start, rise = self:NumberStart()
		text:SetPoint("RIGHT", start, "LEFT", -L.NAME_IN.threat, self:Rise(L.TEXT - 1) - rise)
	else
		text:SetPoint("LEFT", self.health, "LEFT", L.THREAT_TEXT, self:Rise(L.TEXT - 1))
	end
end

-- P.Rise for text of `size` on this plate's health bar.
function Plate:Rise(size)
	local per = self:Pixel()
	return P.Rise(size, self.barTall or P.BarTall(per), per)
end

-- Ends a name inside the bar at your threat number, or at the health text without one.
function Plate:NameEnd()
	local inside = L.NAME_IN
	if not (inside and self.nameInside) then return end
	local to, rise = self.threatSaid and self.threatText, nil
	if to then rise = self:Rise(L.TEXT - 1) else to, rise = self:NumberStart() end
	if to == self.nameEnds then return end
	self.nameEnds = to
	-- Both ends of the name must ask for the same height.
	self.name:SetPoint("RIGHT", to, "LEFT", -inside.right, self:Rise(self.nameSized or self.nameSize) - rise)
end

-- Creates the compartment and the seat. The icon has optional textures behind it (`back`, `face`) and on top (`over`).
function Plate:BuildTag()
	local tag = CreateFrame("Frame", nil, self.root)
	tag:SetPoint("TOPLEFT", self.root, "TOPRIGHT", L.CELL_GAP, 0)
	tag:SetHeight(L.HEALTH)
	tag:Hide()
	tag.art = self:Shiny(tag:CreateTexture(nil, "ARTWORK"), tag, "ARTWORK", 1)
	tag.art:SetPoint("LEFT", L.INSET, 0)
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
	-- On a full plate the housing is widened to hold the tag, with a dark groove and a line between bar and tag.
	tag.groove = tag:CreateTexture(nil, "BORDER")
	tag.groove:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
	tag.groove:SetSnapToPixelGrid(true)   -- one unit isn't a whole pixel here, so it would blur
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

-- Returns self.tag, created on the plate's first tag.
function Plate:Tagged()
	if not self.tag then
		P.PARTS.tag(self)
		self:Levels()
		self.tag.count:SetFontObject(P.Font(L.TEXT))
		local c = self.ringColor
		if c then self.tag.seam:SetVertexColor(c[1], c[2], c[3], 0.3) end
		self:Reshine()
	end
	return self.tag
end

-- Gives textures created since the last UpdateLift the plate's current shine.
function Plate:Reshine()
	local shine = self.shine or 0
	if shine == 0 then return end
	for _, t in ipairs(self.shines) do UI.SetShine(t, shine) end
end

-- The functions below also create pieces on first use. By then the plate can be on a nameplate, so they can't measure
-- anything.

-- Returns `set` with the textures of a theme's mini border: one strip per side (`sides`) and its accent-colored parts
-- (`keys`). `set` is self.mini or plaque.mini.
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
		self:Reshine()
	end
	return set
end

-- For a theme whose mini border is one rim around the plate, without strips.
function Plate:LookRim()
	local t = self.lookRim
	if not t then
		t = self:Shiny(self.rim:CreateTexture(nil, "BORDER", nil, 2), self.rim, "BORDER", 3)
		t:SetAllPoints()
		t:Hide()
		self.lookRim = t
		self:Reshine()
	end
	return t
end

-- Stretches a plaque texture from the ring's center to just past the name, `inset` inside the plaque's edge.
local function OnPlaque(self, t, inset)
	local def = L.PLAQUE
	local tall = self.nameSize + def.rise
	local rank = self.rank:IsShown() and L.RANK + 1 or 0
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", self.tag, "CENTER", 0, tall / 2 - inset)
	t:SetPoint("BOTTOMRIGHT", self.name, "RIGHT", def.reach + rank - inset, -tall / 2 + inset)
end

-- Creates the plaque, in the plate's current theme and colors: a background with the theme's border, and a ring around
-- the tag's icon. ArrangeMode places it. self.plaque is nil until a lead needs it.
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
	-- The theme's ring, over the plain one. UI.LookRing does the same, but reads colors back.
	tag.look = {}
	for i, name in ipairs(RING.PARTS) do
		local t = tag:CreateTexture(nil, "BACKGROUND", nil, i)
		-- The light is already additive, so it gets no shine.
		if name ~= "light" then self:Shiny(t, tag, "BACKGROUND", math.min(6, 4 + i)) end
		t:SetPoint("CENTER")
		if name == "light" then t:SetBlendMode("ADD") end
		t:Hide()
		tag.look[name] = t
	end
	-- The dragon around the ring of an elite or rare lead.
	tag.dragon = tag:CreateTexture(nil, "BACKGROUND", nil, 7)
	tag.dragon:SetPoint("CENTER")
	tag.dragon:Hide()
	-- The ring's shadow, at the lowest sublevel of the root so it doesn't cover the name.
	plaque.shade = root:CreateTexture(nil, "BACKGROUND", nil, -8)
	plaque.shade:SetTexture(def.shade)
	plaque.shade:SetPoint("TOPLEFT", tag, "TOPLEFT", -def.shadow, def.shadow - 1)
	plaque.shade:SetPoint("BOTTOMRIGHT", tag, "BOTTOMRIGHT", def.shadow, -def.shadow - 1)
	plaque.shade:Hide()
	plaque.surface:SetShown(false)
	plaque.surface:Dress(1)
	self.plaque = plaque
	self:Reshine()
	self:PaintPlaque()
	local art = self.miniArt
	if art then
		plaque.rim:SetTexture(art.rim)
		plaque.rim:SetTextureSliceMargins(art.rimSlice, art.rimSlice, art.rimSlice, art.rimSlice)
		plaque.rim:SetVertexColor(1, 1, 1, 1)
	end
	return plaque
end

-- Gives the plaque the housing's colors and edge art.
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

-- The textures for the theme's background picture (`face`), on the housing and on the plaque.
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

-- Every plate gets the seal's empty frame, because it needs the housing's frame level, and that can't be read later on
-- a nameplate. Sealed fills it for the first unit with a rank.
function Plate:BuildSeal()
	local seal = CreateFrame("Frame", nil, self.root)
	seal:SetFrameLevel(self.house:GetFrameLevel() + 6)
	seal:SetSize(L.SEAL, L.SEAL)
	seal:SetPoint("CENTER", self.root, "LEFT", L.SEAL_AT, 0)
	seal:Hide()
	self.seal = seal
end
-- Returns the seal, complete: a face in the level's color with a ring, the level or a skull on it, and the rank's
-- dragon around it.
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
		-- Snapped to pixels separately, these could end up a pixel off center.
		UI.Concentric(seal.face, seal.ring, seal.dragon, seal.skull)
		local e = self.ringColor or Skin.colors.metal
		seal.ring:SetVertexColor(e[1], e[2], e[3])
	end
	return seal
end

-- Shows the rank's dragon on `t`, around a circle `size` across. Hides it if the rank has none.
local function Dragon(t, rank, size)
	local art = UI.RankDragon(rank, size)
	t:SetShown(art ~= nil)
	if not art then return end
	UI.Mipped(t, art.file)
	t:SetSize(art.span, art.span)
end

-- Creates the textures for the "corners" and "line" target marks. `pieces` has them all.
local LINE_KEYS = { "left", "right", "mid" }
function Plate:BuildTarget()
	local corner, line, over = L.CORNER, L.LINE, self.marks
	self.corners, self.line, self.pieces = {}, {}, {}
	for i = 1, 4 do   -- top left, top right, bottom left, bottom right
		local t = over:CreateTexture(nil, "ARTWORK")
		UI.Mipped(t, i <= 2 and corner.top or corner.bottom)
		if i % 2 == 0 then t:SetTexCoord(1, 0, 0, 1) end   -- mirrored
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

-- Places them around the housing, including the tag's compartment (self.reach is its width past the bar).
function Plate:LayTarget()
	local corners = self.corners
	if not corners then return end
	local root, right, corner, line = self.root, self.reach or 0, L.CORNER, L.LINE
	local out = corner.gap + corner.t   -- from the plate to a corner mark's outer edge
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

-- Resolves the target mark setting: "lift" (brighter colors), "line", "corners" or "none".
function P.MarkOf(mark)
	if mark == "look" then return Theme.StylePart("plates", "target") or "lift" end
	return mark
end
local function MarkStyle()
	return P.MarkOf(ns.T.db.target)
end

-- Creates the keel and its combo point row. Stack sets the keel's height.
function Plate:BuildKeel()
	local K, def = L.KEEL, L.COMBO
	local keel = CreateFrame("Frame", nil, self.house)
	keel:SetFrameLevel(self.house:GetFrameLevel() + 2)
	keel:SetPoint("TOP", self.root, "BOTTOM", 0, 1)   -- overlaps the housing by 1, so they share an edge
	keel:SetSize(L.WIDTH - 2 * K.side, K.foot)   -- Arrange sets the width
	keel:Hide()
	keel.art = keel:CreateTexture(nil, "BACKGROUND")
	keel.art:SetAllPoints()
	keel.art:SetTexture(K.art)
	keel.art:SetTextureSliceMargins(K.slice, K.top, K.slice, K.slice)
	-- On the root, so the shadow is under the housing too.
	keel.shade = Sliced(self.root, "BACKGROUND", -8, L.SHADE, L.SHADE_SLICE)
	keel.shade:SetPoint("TOPLEFT", keel, "TOPLEFT", -L.SHADE_REACH, L.SHADE_REACH - 1)
	keel.shade:SetPoint("BOTTOMRIGHT", keel, "BOTTOMRIGHT", L.SHADE_REACH, -L.SHADE_REACH - 1)
	keel.shade:Hide()
	self.keel = keel
	self.castTall, self.footTall, self.comboTall = L.CAST, K.foot, def.row   -- Arrange rounds them

	local combo = CreateFrame("Frame", nil, keel)
	combo:SetPoint("TOPLEFT")
	combo:SetPoint("TOPRIGHT")
	combo:SetHeight(def.row)
	combo:Hide()
	combo.pips, combo.flashes, combo.gleam, combo.wide = {}, {}, 0, L.WIDTH - 2 * K.side
	self.combo = combo
	-- For other classes the pips are created if the row ever shows (UpdateCombo).
	if P.COMBO_CLASSES[playerClass] then
		Pace()
		P.Pips(combo)
	end
end

P.COMBO_CLASSES = { ROGUE = true, DRUID = true }

-- Places the pips in the middle of a keel this wide, narrower if they wouldn't fit.
function P.LayPips(combo, wide)
	if wide then combo.wide = wide end
	if not combo.pips[1] or combo.laid == combo.wide then return end
	combo.laid = combo.wide
	local def = L.COMBO
	local gaps = (def.count - 1) * def.gap
	local w = math.min(def.w, (combo.wide - 2 * def.edge - gaps) / def.count)
	local first = (combo.wide - def.count * w - gaps) / 2
	for i, pip in ipairs(combo.pips) do
		pip.well:SetPoint("TOPLEFT", first + (i - 1) * (w + def.gap), -def.top)
		pip.well:SetSize(w, def.h)
	end
end

-- Creates the pips. Each has a dark well, a fill and glow that show with a point, and a white flash.
function P.Pips(combo)
	local def = L.COMBO
	for i = 1, def.count do
		local r, g, b = Theme.Combo(i, def.count)
		local pip = {}
		pip.well = combo:CreateTexture(nil, "ARTWORK")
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
	P.LayPips(combo)
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(combo, true)
end

-- Layout and theme colors

-- Whose settings the plate uses: "enemy" (anything you can attack, or no unit yet), "player" (friendly players), "npc"
-- (friendly NPCs, pets and totems) or "pet" (yours, if db.ownPet is on).
function Plate:Kind()
	local R, unit = self.read, self.unit
	if not unit or not self:IsFriend() then return "enemy" end
	if R.IsPlayer(unit) == true then return "player" end
	if ns.T.db.ownPet and R.Minion(unit) == "mine" then return "pet" end
	return "npc"
end

-- Returns the settings table with the kind's scale, width, nameSize and health. For enemies that's db itself.
function Plate:Look()
	local db, kind = ns.T.db, self.kind
	return kind and kind ~= "enemy" and db[kind] or db
end

-- Updates the plate's kind and size, and lays it out again if they changed. If it's protected in combat, that waits
-- until combat ends (P.fitting).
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
	-- Animate the scale from the old size when you target it or stop targeting it.
	if swell and swell ~= self.swell and was and not self.fresh then
		self.swelling = { from = was / self.scaled, at = 0 }
		self:Animate()
	end
end

-- Works out the size changes for your target and for minor mobs. Sets:
--   swell  scale factor now
--   rest   scale factor while it isn't your target
--   minor  the unit is a minor mob, which gets a small plate
--   bare   it's small right now, showing only the bar
function Plate:Swell()
	local R, unit = self.read, self.unit
	if not unit then
		self.swell, self.rest, self.minor, self.bare = 1, 1, false, false
		return
	end
	local info = self.tagInfo
	-- The last part leaves out plates that will be name-only.
	local minor = self.kind == "enemy" and P.Small() and R.Minor(unit) and not (info and info.lead)
		and not ((ns.T.db.calm or self.behind) and not R.Fighting(unit)) or false
	local rest = minor and ns.Game.Simple() or 1
	local target, secret = R.IsTarget(unit)
	target = not secret and target
	self.swell = target and (P.Grows() and ns.Game.Selected() or 1) or rest
	self.rest, self.minor, self.bare = rest, minor, minor and not target
end

-- Hides the name, health text and debuffs of a bare plate. Call it after the mode is set.
function Plate:Strip()
	local stripped = self.bare and self.mode == "full" or false
	if stripped == (self.stripped or false) then return end
	self.stripped = stripped
	self.name:SetShown(not stripped)
	self.rank:SetAlpha(stripped and 0 or 1)
	if self.unit and self.mode == "full" then self:WriteHealth(self.healthText) end
	if self.unit and not self.fresh then ns.Auras.Attach(self) end
end

-- Your size setting for the kind, times the game's nameplate size, times swell.
function Plate:Scale()
	return self:Look().scale * ns.Game.Size() * (self.swell or 1)
end

-- Applies the scale. The root ignores its parent's, so the UI scale is included. `share` is an extra factor while the
-- size is animating.
function Plate:Size(share)
	self.root:SetScale(UIParent:GetEffectiveScale() * self:Scale() * (share or 1))
end

-- Returns the plate's width and height. `per` is pixels per unit. With a nameplate style's border art, the bar is
-- rounded to whole pixels to fit it (LayArt).
local function Across(width, per)
	local barW, barH = P.ArtBar(width, per)
	if not (barW and P.Part("border") == "game") then return width, P.Tall(per) end
	local inset = L.Px(L.INSET, per)
	return barW / per + 2 * inset, barH / per + 2 * inset
end

-- Colors the name and title again. SetFontObject resets a text's color. The name's can be secret.
function Plate:Reink()
	local ink, title = self.nameInk, self.titleInk
	if ink then self.name:SetTextColor(ink[1], ink[2], ink[3]) end
	if title then self.title:SetTextColor(title[1], title[2], title[3]) end
end

-- Applies every setting that affects size, position or font.
function Plate:Arrange()
	local look = self:Look()
	local root, health = self.root, self.health
	local width = P.Width(look)
	self.width, self.nameSize, self.scaled = width, P.NameSize(look), self:Scale()
	self.font, self.bordered = P.Part("font"), P.Part("border")   -- Paint compares these
	self:Size()
	-- The inset is in whole pixels, so the edge is equally thick on all sides. Anchored to the root, not the housing,
	-- which gets wider for a tag.
	local per = self:Pixel()
	local inset = L.Px(L.INSET, per)
	root:SetSize(Across(width, per))
	health:ClearAllPoints()
	health:SetPoint("TOPLEFT", root, "TOPLEFT", inset, -inset)
	health:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -inset, inset)
	local wide, high = Across(width, per)
	local keel = wide - 2 * L.Px(L.KEEL.side, per)
	self.keel:SetWidth(keel)
	P.LayPips(self.combo, keel)
	self.barTall = high - 2 * inset
	-- The keel and its rows, in whole pixels like the housing above.
	self.castTall, self.footTall, self.comboTall = L.Px(L.CAST, per), L.Px(L.KEEL.foot, per), L.Px(L.COMBO.row, per)
	self.keel:SetPoint("TOP", root, "BOTTOM", 0, L.Px(1, per))
	self.combo:SetHeight(self.comboTall)
	self:LayMini()
	self:LayGame()

	self.name:SetFontObject(P.Font(self.nameSize))
	self.nameSized = self.nameSize   -- the size applied; UpdateName uses a smaller one for pets
	self.title:SetFontObject(P.Font(L.TITLE))
	self:Reink()
	self.healthText:SetFontObject(P.Font(L.HEALTH_TEXT or L.TEXT))
	self.healthText:ClearAllPoints()
	self.healthText:SetPoint("RIGHT", health, "RIGHT", -L.TEXT_INSET, self:Rise(L.HEALTH_TEXT or L.TEXT))
	if self.tag then self.tag.count:SetFontObject(P.Font(L.TEXT)) end
	if self.threatText then
		self.threatText:SetFontObject(P.Font(L.TEXT - 1))
		self:ThreatAt()
	end
	local ranked = self.seal.level
	if ranked then
		ranked:SetFontObject(P.Font(L.SEAL_TEXT))
		ranked:SetTextColor(C.name[1], C.name[2], C.name[3])
	end
	P.MeasureDigit()

	self.execute:ClearAllPoints()
	local share = self.read.Finisher() or L.EXECUTE
	self.execute:SetPoint("TOP", health, "TOPLEFT", L.Fill(width, per) * share, 0)
	self.execute:SetPoint("BOTTOM", health, "BOTTOMLEFT", L.Fill(width, per) * share, 0)

	self:NameIn(self.mode == "full" and L.NAME_IN)   -- before the auras, which are placed by the name
	ns.Cast.Arrange(self)
	ns.Auras.Arrange(self)
	if ns.Doom then ns.Doom.Arrange(self) end
	-- Clear what ArrangeMode uses to skip work.
	if self.shape then self.shape.mode = nil end
	self.moved = false
	self:ArrangeMode()
	ns.Cast.Paint(self)   -- db.casts may have changed
end

-- Sizes the keel to its rows, or hides it when it has none. castGrow is how far the cast row has opened (Cast.lua).
-- Runs on every target change and each frame of that opening, so it only touches what changed.
function Plate:Stack()
	local keel = self.keel
	local up = self.combo.up == true
	local holding = (up or self.casting) and true or false
	local rows = up and self.comboTall or 0
	-- A nameplate style's cast row is parented to the keel but hangs below it, so the tray shows only for combo points.
	local own = L.CAST_ROW ~= nil
	if self.casting and not own then rows = rows + self.castTall * (self.castGrow or 1) end
	local tray = not own or up
	local shade = holding and tray and self.mode == "full"
	local height = rows + self.footTall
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

-- Whether to use the tag's square art (info.flat), which is only for the compartment on a full plate.
local function Boxed(self, info)
	return info.flat ~= nil and self.mode == "full"
end

-- Records everything ArrangeMode's layout depends on. Returns true if nothing changed since the last call, which is
-- common when a plate goes from one mob to a similar one.
local function Shape(self, info)
	local shape = self.shape or {}
	self.shape = shape
	local wide = info and L.TagWidth(info.count) or -1
	local lead, back = info ~= nil and info.lead == true, info ~= nil and info.back ~= nil
	local face, over = info ~= nil and info.face ~= nil, info ~= nil and info.over ~= nil
	local rank, title = self.rank:IsShown() and true or false, self.title:IsShown() and true or false
	local same = shape.mode == self.mode and shape.wide == wide and shape.lead == lead and shape.back == back
		and shape.face == face and shape.over == over and shape.rank == rank and shape.title == title
		and shape.size == self.nameSize and shape.width == self.width and shape.box == self:LevelBox()
	shape.box = self:LevelBox()
	shape.mode, shape.wide, shape.lead, shape.back, shape.face, shape.over = self.mode, wide, lead, back, face, over
	shape.rank, shape.title, shape.size, shape.width = rank, title, self.nameSize, self.width
	return same
end

-- Space between the housing and the name. lookMargin is how far the theme's border sticks out.
function Plate:NameGap()
	return L.NAME_GAP + (self.lookMargin or 0)
end

-- Sizes the berth, the frame the game stacks nameplates by. It depends only on settings and the kind of unit, not on
-- what shows right now, so plates don't move when a cast or debuff starts. With db.room "all" it includes the debuffs
-- and cast row, with "bar" only the name and bar. A plate without a unit counts as an enemy.
function Plate:Berth()
	local db, pad, berth = ns.T.db, L.BERTH, self.berth
	local kept = self.berthAt
	if not kept then
		kept = {}
		self.berthAt = kept
	end
	-- Makes the berth taller by this factor, because the game lets plates overlap at steep camera angles.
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
	-- A small plate has only a bar and a cast row until you target it.
	local minor = self.minor
	local top, foot = ((self.nameInside or minor) and 0 or self:NameGap() + self.nameSize) + pad.air, pad.foot
	if self.title:IsShown() then top = top + L.TITLE + L.TITLE_GAP end
	local side = 0
	if db.room == "all" then
		local foe = not minor and (db.auras or db.steal or db.control) and not (self.unit ~= nil and self:IsFriend())
		if foe and (db.auras or db.steal) then top = top + ns.Game.Rise() + L.AURA_H * ns.Auras.Scale() end
		local row = L.CAST_ROW
		-- What the style's cast row has below its bar: the border's bottom edge, or the icon.
		local under = row and (row.border and -row.border.at[4] or row.icon)
		if db.casts then foot = (row and row.gap + row.bar + under or L.CAST + L.KEEL.foot - 1) + pad.air end
		-- Crowd control is left of the bar and can be taller than it.
		if foe and db.control then
			local wide, high = self:Side()
			side = self:Reach() + L.AURA_GAP + wide
			local over, drop = (high - L.HEALTH) / 2 + pad.air, self:SideDrop()
			top, foot = math.max(top, over - drop), math.max(foot, over + drop)
		end
	end
	local grow = (top + L.HEALTH + foot) * (tall - 1) / 2
	top, foot = top + grow, foot + grow
	local right = math.max(self.reach or 0, self:BoxPast())
	local more = (self.width + 2 * pad.side + right + side) * (pad.wide - 1) / 2
	local left = pad.side + side + more
	right = right + pad.side + more
	-- Your target's plate keeps the berth it had before it grew. The berth scales with the plate, so `f` undoes that.
	-- L.LIFT, the plate's height above the nameplate's bottom, scales too.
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

-- Switches the name between inside the bar and above it. Inside, it's parented to `over`, or the bar would cover it.
-- A name above the bar is too when it reaches into the border's art (L.NAME_AT.over).
function Plate:NameIn(inside)
	inside = inside and true or false
	local at = L.NAME_AT
	local on = (inside or (at and at.over and self.mode == "full")) and self.over or self.root
	if on ~= (self.nameOn or self.root) then
		self.nameOn = on
		self.name:SetParent(on)
	end
	if inside == (self.nameInside or false) then return end
	self.nameInside = inside
	if not inside then self.nameLift, self.nameEnds = nil, nil end
	self.name:SetJustifyH(inside and "LEFT" or "CENTER")
	self:ThreatAt()
	-- The debuff row is placed by the name.
	if self.auras or self.auraSample then ns.Auras.Arrange(self) end
end

-- Places the raid mark, seal and PvP crest of a full plate. A nameplate style can line them up left of the bar
-- (L.BESIDE), from the bar outward: raid mark or rank badge, seal, crest. Call it when one of them shows or hides.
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
			if self.badge then self.badge:Hide() end
			ns.Auras.Side(self)
		end
		return
	end
	local from = def.from and def.from * self:ArtUnit() or 0
	self.besided = true
	local to, reach = self.health, 0
	mark:SetSize(def.mark, def.mark)
	mark:ClearAllPoints()
	mark:SetPoint("RIGHT", to, "LEFT", -from, 0)
	if self.marked then to, reach, from = mark, from + def.mark, 0 end
	local badge = self.badge
	if badge then
		-- The badge may be from the style worn before, and this one may have no size for it.
		local up = def.rank ~= nil and self.badged ~= nil and not self.marked
		badge:SetShown(up)
		if up then
			badge:SetSize(def.rank, def.rank)
			badge:ClearAllPoints()
			badge:SetPoint("RIGHT", to, "LEFT", -from, 0)
			to, reach, from = badge, from + def.rank, 0
		end
	end
	local scale = def.seal or 1
	-- How far the dragon sticks out past the seal's ring.
	local past = self.sealReach and math.max(0, self.sealReach - L.SEAL / 2) * scale or 0
	seal:SetScale(scale)
	seal:ClearAllPoints()
	seal:SetPoint("RIGHT", to, "LEFT", -(def.gap + past) / scale, 0)
	crest:ClearAllPoints()
	if self.sealRank then
		to, reach = seal, reach + def.gap + L.SEAL * scale + 2 * past
		crest:SetPoint("RIGHT", to, "LEFT", -def.gap - past, 0)
	else
		crest:SetPoint("RIGHT", to, "LEFT", -def.gap - from, 0)
		if self.crestShown then reach = reach + from end
	end
	if self.crestShown then reach = reach + def.gap + L.CREST end
	-- Measured from the bar so far, but besideReach is from the housing.
	reach = reach > 0 and reach - L.INSET or nil
	if reach ~= self.besideReach then
		self.besideReach = reach
		ns.Auras.Side(self)
		if self.berthAt then self:Berth() end
	end
end

-- Lays out what depends on the mode and the tag: name, tag, plaque, raid mark, click area, shadow and target marks.
function Plate:ArrangeMode()
	local root, house = self.root, self.house
	local full = self.mode == "full"
	local info = self.tagInfo
	if full and self.unit ~= nil and P.Part("border") == "theme" and not self.shell.shyLook then self:LayMini() end
	self:LayGame()   -- shown only on a full plate
	if Shape(self, info) then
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

	-- The name's height can't be measured, so the plaque's comes from the font size.
	local plaque, def = self.plaque, L.PLAQUE
	local tall = self.nameSize + def.rise
	local round = tall + def.round
	self.round = round
	self:LayPlaque()

	-- self.tag is the compartment on a full plate and the ring on a plaque. A plain name has the seat instead.
	local tag, seat = self.tag, self.seat
	local celled = info ~= nil and (full or plaqued)
	self.celled = celled
	-- The art has to change when the icon goes from square to round or back.
	if info ~= nil and Boxed(self, info) ~= self.boxed then self:PaintTag() else self:TintTag() end
	local past = self:BoxPast()
	local right = 0
	if tag then
		tag:SetShown(celled)
		-- With a style's border art the tag is outside the border, so it has no seam.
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
			OnPlaque(self, plaque.fill, 0)
			OnPlaque(self, plaque.strip, 0)
			OnPlaque(self, plaque.rim, 0)
			OnPlaque(self, plaque.surface, L.INSET)
			if plaque.sky then
				for _, t in ipairs(plaque.sky) do OnPlaque(self, t, L.INSET) end
			end
		else
			-- All sizes are in whole pixels, so the icon and count stay sharp.
			local per = self:Pixel()
			local count = info and info.count and tostring(info.count)
			local gap, art, _, width = L.TagParts(count, per)
			local edge = L.Px(L.CELL_GAP, per)
			tag:SetPoint("TOPLEFT", root, "TOPRIGHT", past, 0)
			tag:SetSize(width + edge, P.Tall(per))
			tag.art:SetPoint("TOPLEFT", gap, -L.Px((P.Tall(per) - art) / 2, per))
			tag.art:SetSize(art, art)
			if info and full then right = past + width + edge end
			self:PlaceCount()
		end
	end

	-- Widen the housing to hold the tag.
	if right ~= self.reach then
		self.reach = right
		house:ClearAllPoints()
		house:SetPoint("TOPLEFT", root, "TOPLEFT")
		house:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", right, 0)
		self:LayHousing()
	end
	right = math.max(right, past)

	local out = L.CORNER.gap + L.CORNER.t   -- from the plate to a corner mark's outer edge

	self.name:ClearAllPoints()
	self.mark:ClearAllPoints()
	self.bounds:ClearAllPoints()
	if full then
		-- A friendly player's guild goes between the name and the bar.
		local rise = 0
		if self.title:IsShown() then
			rise = L.TITLE + L.TITLE_GAP
			self.title:ClearAllPoints()
			self.title:SetPoint("BOTTOM", root, "TOP", 0, self:NameGap())
		end
		-- A nameplate style can move the name (L.NAME_AT is { point, relativePoint, x, y }) or put it inside the bar.
		local at, inside = L.NAME_AT, L.NAME_IN
		self:NameIn(inside)
		if inside then
			self.name:SetPoint("LEFT", self.health, "LEFT", inside.left, self:Rise(self.nameSized or self.nameSize))
			self.nameEnds = nil
			self:NameEnd()
			-- The debuff row is above the plate then, and has to clear the guild line.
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
		-- Always leaves room for the "corners" target mark, so it doesn't move when you target the unit.
		self.mark:SetPoint("LEFT", root, "RIGHT", right + out + L.MARK_GAP, 0)
		if inside then
			local x, y = inside.click[1], inside.click[2]
			self.bounds:SetPoint("TOPLEFT", self.health, "TOPLEFT", -x, y + rise)
			self.bounds:SetPoint("BOTTOMRIGHT", self.health, "BOTTOMRIGHT", x + right, -y)
		else
			self.bounds:SetPoint("TOPLEFT", root, "TOPLEFT", -4, self:NameGap() + rise + self.nameSize + 2)
			self.bounds:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 4 + right, -3)
		end
	else
		self:NameIn(false)
		-- How far the plaque sticks out above the name, and its ring below. The title has to clear the ring.
		local over = plaqued and math.ceil(def.rise / 2) or 0
		local foot = plaqued and math.ceil((def.rise + def.round) / 2) or 0
		-- The plaque has the theme's border too, and that can stick out further.
		local clear = plaqued and (self.lookMargin or 0) or 0
		local rise = self.title:IsShown() and (L.TITLE + L.TITLE_GAP + foot + clear) or 0
		self.name:SetPoint("BOTTOM", root, "BOTTOM", 0, L.NAME_LIFT - L.LIFT + rise)
		self.title:ClearAllPoints()
		self.title:SetPoint("TOP", self.name, "BOTTOM", 0, -L.TITLE_GAP - foot - clear)
		self.mark:SetPoint("BOTTOM", self.name, "TOP", 0, 2 + over + clear)
		-- The name's width can't be measured, so the click area has a fixed width.
		self.bounds:SetPoint("BOTTOM", root, "BOTTOM", 0, L.NAME_LIFT - L.LIFT - 2)
		self.bounds:SetSize(math.min(self.width, 96), self.nameSize + 6 + rise)
	end
	self:Beside()

	local reach = L.SHADE_REACH
	self.shade:ClearAllPoints()
	if plaqued then
		-- The ring has a separate shadow.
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

-- Applies the theme's art and colors, again on every theme change. If only colors changed, it skips the layout.
function Plate:Paint()
	-- Theme colors change inside the same tables, so clear the caches that would skip setting them again.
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
		self:TintArt()
		local ink = self.titleInk or UI.colors.head
		self.titleInk = ink
		self.title:SetTextColor(ink[1], ink[2], ink[3])
		if (self.quiet or self.minion == "mine") and self.unit and self.read.Exists(self.unit) then self:UpdateName() end
		self:TintTag()
		ns.Cast.Paint(self)
		ns.Auras.Paint(self)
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
	-- Changing only the font or the border doesn't call Arrange (Driver.lua's Restyle), but text and the level box
	-- depend on them.
	local there = self.unit ~= nil and self.read.Exists(self.unit)
	if self.font ~= font or self.bordered ~= border then
		self:Arrange()
		if there then self:UpdateName() end
	end
	P.Fill(self.health, bar)
	if there and not self.health.toned then
		self.tone = nil   -- makes UpdateColor set the color on a new fill
		self:UpdateColor()
	end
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
	if self.unit then
		self:UpdateEdge()
		self:UpdateTarget()
	end
end

-- Tags (Shy.addons.Plates:Tag)

local function Picture(art, file, coords)
	UI.Mipped(art, file)
	if coords then art:SetTexCoord(unpack(coords)) else art:SetTexCoord(0, 1, 0, 1) end
end
local function Tint(art, color, lift)
	art:SetVertexColor(Theme.Lift(color[1], color[2], color[3], lift))
end

-- The theme's mini border (miniArt in ShyCore's Looks.lua). Each side is a repeating strip of art `band` thick, of
-- which `out` is outside the line it frames. Only that part is drawn, and it runs `join` past the corners, so the
-- sides cross there.

-- Places one side's strip around `box`. `share` is out / band.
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

-- Places all four around `box`, a region of `wide` by `tall`, framing a line `inset` inside its edge. TintAccent colors
-- the "Key" parts.
local function LaySides(self, set, art, box, wide, tall, inset)
	if not art.sides then return end
	Runs(self, set)
	local band, out, join = art.band, art.out, art.join or 0
	local share = out / band
	wide = wide - 2 * inset + 2 * join
	tall = tall - 2 * inset + 2 * join
	for _, side in ipairs(MINI_SIDES) do
		local file = art.sides[side]
		LaySide(set.sides[side], file, side, box, wide, tall, inset, join, out, share, art.run)
		LaySide(set.keys[side], file .. "Key", side, box, wide, tall, inset, join, out, share, art.run)
	end
end

-- Applies a theme's `face` to a FaceSet of `wide` by `tall`. A layer with `tile` repeats at that size, starting at
-- `seed` plus the layer's `at`. Others are stretched. TintAccent colors the layers marked `accent`.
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

-- Refits the theme's art after the housing's width changed. LayMini does the rest.
function Plate:LayHousing()
	self:LayShell()
	local art = self.miniArt
	if not art or self.housed then return end
	local span = (self.width or P.Width()) + (self.reach or 0)
	if art.face then LayFace(self:Sky(), art.face, span - 2 * L.INSET, L.HEALTH - 2 * L.INSET, self.seed) end
	LaySides(self, self.mini, art, self.house, span, L.HEALTH, L.INSET)
end

-- Pixels per unit on this plate, or nil if unknown. Calculated, because the plate can't be measured.
function Plate:Pixel()
	local per = UI.Per(UIParent)
	return per and per * self:Scale()
end

-- Thickness of the housing's right edge. A theme's frame can be thinner than L.INSET.
function Plate:Inside()
	local h = self.shell and self.shell.shyLook
	if not (h and P.Part("border") == "theme") then return L.INSET end
	local _, _, r = UI.LookBorder(h)
	return math.min(r, L.INSET)
end

-- Centers the tag's count between its icon and the housing's inner edge. The text's width can't be measured, so it's
-- anchored by its center.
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
	text:SetPoint("CENTER", self.tag, "LEFT", gap + art + shows / 2, P.Rise(L.TEXT, P.Tall(per), per))
end

-- Frame levels above the housing's, by field of the plate. Apply them again whenever the plate gets a new parent,
-- because that can put two frames on the same level.
local LEVELS = { aggro = -1, shell = 1, health = 2, keel = 2, executeLayer = 4, rim = 4, gameLine = 4, over = 5, marks = 5, tag = 5,
	auras = 5, auraSide = 5, seal = 6 }
function Plate:Levels()
	local base = self.house:GetFrameLevel()
	for key, up in pairs(LEVELS) do
		local f = self[key]
		if f then f:SetFrameLevel(base + up) end
	end
	if self.cast then ns.Cast.Levels(self) end
end

-- Shows the theme's frame (`shell`) around a full plate while the border setting is "theme", and hides it otherwise.
-- self.housed is true while it shows. self.shellAt remembers the last layout.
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
		-- UI.Panel measures, so build it before the shell is parented to the nameplate.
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
	-- The frame's inside should meet the bar, so the shell is larger than the plate by its border's thickness minus the
	-- inset. That thickness depends on the scale, so LookTell gets a new scale before LookFlush is read.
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

local function WearRim(t, art)
	t:SetTexture(art.rim)
	t:SetTextureSliceMargins(art.rimSlice, art.rimSlice, art.rimSlice, art.rimSlice)
	t:SetVertexColor(1, 1, 1, 1)
end

-- Applies the theme's border and background to the housing and plaque. The theme's frame (LayShell) goes first.
-- Where that isn't shown, the mini art or the plain surface is used.
function Plate:LayMini()
	local kind = UI.LOOK_KINDS[Theme.Look()]
	local themed = P.Part("border") == "theme"
	self.themed = themed
	local art = (themed and kind and kind.miniArt) and kind.miniArt() or false
	self.miniArt = art
	-- How far the theme's border sticks out (NameGap). If it changed, `moved` makes Paint redo the layout.
	local margin = themed and UI.LookMargin(Theme.Look(), true) or 0
	self.moved = self.moved or (self.lookMargin ~= nil and margin ~= self.lookMargin)
	self.lookMargin = margin
	local plaque = self.plaque
	if art then
		if plaque then WearRim(plaque.rim, art) end
		if not art.sides and not self.housed then WearRim(self:LookRim(), art) end
	end
	self:LayShell()
	local housed = self.housed
	-- A theme's `face` replaces the plain surface.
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
		plaque.surface:SetShown(not (art and art.face) and self.plaqued == true)
		plaque.on = self.plaqued == true
	end
	local span = (self.width or P.Width()) + (self.reach or 0)   -- including the tag's compartment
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

-- A nameplate style's art around the health bar (L.ART):
--   fill                fill atlas
--   tall                the bar height the art is made for
--   ground, rim, veil   { atlas, dense, slice = { left, top, right, bottom }, at = { x, y, x2, y2 } }
-- `metal = true` tints one in the theme's metal color. `at` is the offset from the bar's top left and bottom right
-- corners. The ground is under the bar, the rim around your target or focus, and the veil over the bar of every other
-- plate.
-- Each of the three is drawn as nine textures (LayNine). They can't be on the bar itself, because it clips its children.
local ART = { PARTS = { "ground", "rim", "veil" },
	ON = { ground = "house", rim = "over", veil = "over" }, LAYERS = { ground = "BACKGROUND", rim = "BORDER", veil = "BORDER" },
	-- Column and row of each slice. X, Y, U and V are scratch tables for LayNine.
	COLS = { 1, 2, 3, 1, 2, 3, 1, 2, 3 }, ROWS = { 1, 1, 1, 2, 2, 2, 3, 3, 3 }, MID = 5, X = {}, Y = {}, U = {}, V = {} }
P.artIn = 0   -- goes up when an art file finishes loading, so LayArt runs again

local function ArtIn()
	P.artIn = P.artIn + 1
	P.arranged = P.arranged + 1
	if ns.Driver and ns.Driver.Restyle then ns.Driver.Restyle() end
end

P.ArtIn = ArtIn

-- Shows or hides nine slices, except the ones LayNine had no room for (`gone`).
local function NineShown(set, shown)
	shown = shown and true or false
	if set.shown == shown then return end
	set.shown = shown
	local gone = set.gone
	for i = 1, #set do
		if set[i] then set[i]:SetShown(shown and not gone[i]) end
	end
end

-- Fits two end slices of `a` and `b` pixels into `room` by shortening the longer one.
local function Ends(a, b, room)
	if a + b <= room then return a, b end
	local short = math.min(a, b, math.floor(room / 2))
	if a > b then return room - short, short end
	return short, room - short
end

-- Tints nine slices that are a metal border (`metal` in their def) in the theme's metal, or restores their original
-- colors. AimArt colors the rim again after this for your focus.
local function MetalNine(set)
	local metal = set.metal and UI.ForeverMetal() or nil
	if not metal and not set.grey then return end
	local r, g, b = 1, 1, 1
	if metal then r, g, b = metal[1], metal[2], metal[3] end
	local grey = metal ~= nil
	if set.color == nil and set.grey == grey and set.r == r and set.g == g and set.b == b then return end
	set.color, set.grey, set.r, set.g, set.b = nil, grey, r, g, b
	for i = 1, #set do
		if set[i] then
			set[i]:SetDesaturated(grey)
			set[i]:SetVertexColor(r, g, b)
		end
	end
end

-- The bar's width and height in pixels when it has a style's art, else nil. `width` is the plate's, in units.
function P.ArtBar(width, per)
	if not (per and L.ART) then return nil end
	return UI.Pixels(width - 2 * L.INSET, per, 1), UI.Pixels(L.ART.tall, per, 1)
end

-- Lays out the nine textures of `set` around `to`, which is `wide` by `tall` pixels. `def` is an entry like L.ART.rim.
-- One unit of the art takes `step` whole pixels, so thin lines look the same on every side. Returns false while the
-- file is loading, and ArtIn runs once it's there.
local function LayNine(set, def, to, wide, tall, per)
	local step = def.real and per or math.max(1, math.floor(per + 0.5))
	local art = (step > 1 and def.dense and Theme.StyleArt("plates", def.dense)) or Theme.StyleArt("plates", def.atlas)
	if not art or not Shy.Load.Art(art[1], nil, ArtIn) then return false end
	local at, slice = def.at, def.slice
	local from = def.past and wide or 0   -- `past`: both ends are measured from the bar's right end
	local w, h = wide - from + (at[3] - at[1]) * step, tall + (at[2] - at[4]) * step
	if w < 1 or h < 1 then return false end
	-- The four cut lines each way: X, Y in pixels from `to`'s top left, U, V as texture coordinates.
	local X, Y, U, V = ART.X, ART.Y, ART.U, ART.V
	X[1], Y[1] = from + at[1] * step, -at[2] * step
	X[4], Y[4] = X[1] + w, Y[1] + h
	local a, b = Ends(slice[1] * step, slice[3] * step, w)
	X[2], X[3] = X[1] + a, X[4] - b
	a, b = Ends(slice[2] * step, slice[4] * step, h)
	Y[2], Y[3] = Y[1] + a, Y[4] - b
	local du, dv = (art[3] - art[2]) / (art[6] * step), (art[5] - art[4]) / (art[7] * step)
	U[1], U[4], V[1], V[4] = art[2], art[3], art[4], art[5]
	U[2], U[3] = U[1] + (X[2] - X[1]) * du, U[4] - (X[4] - X[3]) * du
	V[2], V[3] = V[1] + (Y[2] - Y[1]) * dv, V[4] - (Y[4] - Y[3]) * dv
	if def.real then
		-- The cuts go to whole pixels only after the art's coordinates are known, so the art isn't shifted.
		for i = 1, 4 do X[i], Y[i] = math.floor(X[i] + 0.5), math.floor(Y[i] + 0.5) end
	end
	local gone = set.gone
	for i = 1, 9 do
		local t = set[i]
		if t then
			local c, r = ART.COLS[i], ART.ROWS[i]
			local none = X[c + 1] <= X[c] or Y[r + 1] <= Y[r] or (i == ART.MID and def.middle == false)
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
	set.metal = def.metal
	MetalNine(set)
	return true
end

P.LayNine, P.NineShown = LayNine, NineShown   -- for the cast row's border

-- Lays out the style's art (L.ART) around a full plate's bar. Only shown while the border setting is "game". Returns
-- early if nothing it depends on changed.
function Plate:LayArt()
	local gm = self.game
	local art = (L.ART and self.mode == "full" and P.Part("border") == "game") and L.ART or false
	local per = art and self:Pixel() or false
	local wide = art and self.width or false
	if art == gm.art and per == gm.artPer and wide == gm.artWide and gm.artIn == P.artIn then return end
	gm.art, gm.artPer, gm.artWide, gm.artIn = art, per, wide, P.artIn
	if self.cast then ns.Cast.Fit(self) end   -- the cast row's border depends on the same values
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
				-- `middle = false` means the center slice is empty, so it gets no texture.
				local t = (i ~= ART.MID or art[id].middle ~= false) and on:CreateTexture(nil, ART.LAYERS[id]) or false
				if t then
					t:SetRoundLayoutToNearestPixel(true)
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
	-- If the pixel size isn't known, treat one unit as one pixel.
	local barW, barH = P.ArtBar(wide, per)
	if not barW then barW, barH = wide - 2 * L.INSET, art.tall end
	for _, id in ipairs(ART.PARTS) do
		-- The style that made the set may have had no middle here.
		if not sets[id][ART.MID] and art[id].middle ~= false then
			local t = self[ART.ON[id]]:CreateTexture(nil, ART.LAYERS[id])
			t:SetRoundLayoutToNearestPixel(true)
			t:Hide()
			sets[id][ART.MID] = t
		end
		gm[id] = LayNine(sets[id], art[id], self.health, barW, barH, per or 1)
	end
	if self.boxSets then self:BoxArt(self.levelIn) end
	self:AimArt()
end

-- Shows the level box's rim (Plate:BoxArt) on your target and focus.
function Plate:AimBox()
	local sets = self.boxSets
	local rim = sets and sets.rim
	if not (rim and sets.def) then return end
	local secret = self.aimSecret and true or false
	if secret or sets.told then
		for i = 1, 9 do
			if secret then rim[i]:SetAlphaFromBoolean(self.aimTarget, 1, 0) else rim[i]:SetAlpha(1) end
		end
		sets.told = secret
	end
	NineShown(rim, rim.ready and (secret or self.aimTarget or self.aimFocus))
	local inks = NamePlateConstants
	local color = not secret and self.aimFocus and inks.FOCUS_TARGET_BORDER_COLOR or inks.TARGET_BORDER_COLOR
	if color ~= rim.color then
		rim.color = color
		for i = 1, 9 do rim[i]:SetVertexColor(color.r, color.g, color.b) end
	end
end

-- Shows the rim on your target and focus and the veil on the rest. If aimTarget is a secret value, both are shown and
-- SetAlphaFromBoolean hides one of them.
function Plate:AimArt()
	local sets, gm = self.artSets, self.game
	if not (sets and gm.arted) then return end
	NineShown(sets.ground, gm.ground)
	local rim, veil = sets.rim, sets.veil
	self:AimBox()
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
	local focus = not self.aimSecret and self.aimFocus
	if rim.grey and not focus then return MetalNine(rim) end
	local color = focus and NAMEPLATE_BORDER_FOCUS_TARGET_COLOR or NAMEPLATE_BORDER_TARGET_COLOR
	if color ~= rim.color then
		rim.color = color
		for i = 1, 9 do
			if rim[i] then rim[i]:SetVertexColor(color.r, color.g, color.b) end
		end
	end
end

-- Colors a style's metal borders again after the theme's color changed: the bar's and the cast bar's.
function Plate:TintArt()
	local sets = self.artSets
	if sets then
		MetalNine(sets.veil)
		MetalNine(sets.rim)
		self:AimArt()
	end
	local cast = self.cast and self.cast.art
	if cast and cast.border then MetalNine(cast.border) end
end

-- Lays out Blizzard's border around the housing of a full plate, tag included, while the border setting is "game". A
-- style with L.ART has that instead.
function Plate:LayGame()
	self:LayArt()
	ns.Aggro.Refresh(self)
	local lined = P.Part("border") == "game" and self.mode == "full" and not L.ART
	local gm = self.game
	-- UI.NativeLine uses the theme's metal color, if it has one.
	local metal = UI.LookMetal() or false
	if metal ~= gm.metal then
		gm.metal = metal
		if self.gameLined then self:TintGame() end
	end
	if lined ~= gm.shown then
		gm.shown = lined
		self:ShowEdge()
	end
	-- The offsets are whole pixels, so they change with the scale.
	local per = lined and self:Pixel() or false
	local tall = lined and L.HEALTH or false
	if tall == gm.tall and per == gm.per then return end
	gm.tall, gm.per = tall, per
	local back, line = self.gameBack, self.gameLine
	back:SetShown(lined)
	line:SetShown(lined)
	self.gameLined = lined
	if not lined then return end
	-- Rounded down, so there's never a gap between the line and the bar. It may cover up to a pixel of the bar's edge.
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

-- Colors Blizzard's border: `game.meaning` for your target or a ranked mob, else the default.
function Plate:TintGame()
	if self.gameLined then UI.NativeLine(self.gameLine, self.game.meaning or nil, self.game.lineTall) end
end

-- Turns a format pattern with one %s for the name into one for first name and surname. The names can be secret, so
-- they can't be concatenated, only formatted. The results are cached.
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

-- Lays out the theme's mini border and face on the plaque. That needs the name's width, which `ruler` measures because
-- text on a nameplate can't be. A secret name can't be measured at all: then plaque.wide is nil and only the rim shows.
local ruler
function Plate:LayPlaque()
	local plaque, art = self.plaque, self.miniArt
	if not plaque then return end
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
		if art.face then
			LayFace(self:PlaqueSky(), art.face, (plaque.wide or def.usual) - 2 * L.INSET, tall - 2 * L.INSET, self.seed)
		end
	end
	self:ShowPlaque()
end

-- Shows or hides the plain metal edge. If the plate has another border, or the border is off, the edge only shows when
-- it has a color with a meaning (your target, a ranked mob). Blizzard's border and L.ART show the target themselves.
function Plate:ShowEdge()
	local own = self.housed or self.miniArt or self.themed == false
	local shown = not self.game.shown and not self.game.arted
		and (not own or (self.rimColor ~= nil and self.rimColor ~= Skin.colors.metal))
	if shown ~= self.edgeShown then
		self.edgeShown = shown
		self.edge:SetShown(shown)
	end
end

-- Shows or hides the theme's mini border and face on the housing.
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

-- Shows or hides the plaque's textures. As in ShowEdge, a plaque with the theme's mini border only shows the plain
-- edge (`strip`) in a color with a meaning. The theme's ring is hidden when the ring has a rank's color.
function Plate:ShowPlaque()
	local plaque, on = self.plaque, self.plaqued == true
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
	-- TintAccent skips a hidden plaque.
	if came then self:TintAccent() end
end

-- Puts the theme's ring art over the tag's ring, or removes it if `on` is false. Its three textures are `grey` (the
-- theme's tint), `key` (the accent color) and `light` (a lighter accent).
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
	-- Darken the plain ring underneath, so there don't seem to be two.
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

-- Colors the tag's ring and the seal's ring like the edge.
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

-- Colors the accent parts of the theme's border, face and ring. They get brighter with self.lift (UpdateLift).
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
		-- A theme can give the ring's key another color (`keyTint`).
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

-- The optional layers of a tag's icon, and the plate's field for the same layer on the seat.
local LAYERED = { back = "seatBack", face = "seatFace", over = "seatOver" }

-- Sets the tag's icon and count. In a full plate's compartment, info.flat replaces the icon and all its layers.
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

-- Colors the icon that is showing: the tag's if self.celled, else the seat's.
function Plate:TintTag()
	local info = self.tagInfo
	if not info or not self.tag then return end
	local hot, lift = UI.colors.hot, self.lift   -- `hot` is for tags without a color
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

-- Tags are compared by value, because callers pass a new table each time, often with nothing changed.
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

-- Returns false if changing from one tag to the other needs a new layout.
local function SameTagShape(a, b)
	if a == nil and b == nil then return true end
	if a == nil or b == nil then return false end
	return L.TagWidth(a.count) == L.TagWidth(b.count)
		and (a.lead == true) == (b.lead == true)
		and (a.back ~= nil) == (b.back ~= nil)
		and (a.face ~= nil) == (b.face ~= nil)
		and (a.over ~= nil) == (b.over ~= nil)
end

-- Sets the plate's tag. nil removes it. Fields of `info`, all optional but `texture`:
--   texture, coords = { left, right, top, bottom }, color = { r, g, b }
--   count   number or text after the icon
--   back, face, over   more layers, each { texture, coords, color }: under the icon, over `back`, over the icon
--   flat    another such layer: a square icon used instead of all these in a full plate's compartment
--   lead    true shows the plate as a name on a plaque until you target the unit or it fights
--   mark    raid mark index the icon already shows, so the raid mark is hidden
function Plate:SetTag(info)
	local was = self.tagInfo
	self.tagInfo = info
	if was == info or SameTag(was, info) then return end
	self:PaintTag()
	local led = (was ~= nil and was.lead == true) ~= (info ~= nil and info.lead == true)
	local mode = self.mode
	if led and self.unit then self:UpdateTarget() end   -- `lead` can change the mode
	if self.mode == mode and not SameTagShape(was, info) then
		self:ArrangeMode()
		if led and self.unit then self:UpdateName() end   -- on a plaque the name has a title and no level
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

-- ColorSoon batches color updates. In a pull, several threat and target events can hit one plate in a single frame.
local soon = {}   -- plates waiting for UpdateColor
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

-- Each unit token has one event frame, kept for good, because the client reuses the same few nameplate tokens. That way
-- a new plate doesn't have to register events.
--   ears    event frame by unit token
--   heard   the plate showing that unit now
--   casts   set of the cast events
-- A plate with another reader than Units.lua (`read`) only gets the cast events.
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

-- Unregisters all unit events, for when nameplates are turned off. Ear registers them again.
function P.Deafen()
	for _, ear in pairs(ears) do
		if ear.on then
			ear.on = nil
			ear:UnregisterAllEvents()
		end
	end
end

-- Fading plates behind walls. plate.veil is an extra alpha factor, used in Plate:Fade.
local veiling = {}   -- the alpha each fading plate is going to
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

-- Finishes all of these fades at once.
function P.Settle()
	for plate, to in pairs(veiling) do
		veiling[plate] = nil
		plate.veil = to
		plate:Fade()
	end
	if veilDriver then veilDriver:Rest() end
end

-- Starts fading to `to` and returns the factor to use now. A new unit's first value applies without a fade.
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

-- The steps of SetUnit and Clear, timed separately. Update's steps are in WHOLE.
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
	-- `lifted` was for the last unit's nameplate, so Layer has to set everything again.
	if self.lifted then self.lifted, self.relayer = nil, true end
	if self.read == U then   -- not for Test.lua's samples
		Ear(unit)
		heard[unit] = self
	end
	self.locked, self.lock = nil, nil
	self.tone, self.glide, self.hold, self.margin = nil, nil, nil, nil
	self.warned, self.breath, self.threatSaid = nil, nil, nil
	ns.Aggro.Clear(self)
	if self.threatText then self.threatText:Hide() end
	self:NameEnd()
	-- Keep what's cached about the unit if this plate showed the same one last.
	if guid == nil or guid ~= self.shown then
		self.shown = guid
		self.guild, self.guildLine, self.guildKin = nil, nil, nil
		self.kin = nil
		self.tagInfo = nil
		self.seal.said = nil
	end
	self.minion = nil
	DRESSED.forget(self)
	self.stale = true   -- the layout is still the last unit's; UpdateMode redoes it
	DRESSED.show(self)
	DRESSED.cast(self)
	self:Update()
	if self.stale then   -- the unit doesn't exist, so Update did nothing
		self.stale = false
		self:ArrangeMode()
	end
	self.fresh = false
end

function Plate:Clear()
	if self.unit and heard[self.unit] == self then heard[self.unit] = nil end
	-- Leaves what SetUnit can reuse if the same unit comes back.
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
	soon[self] = nil
	if self.animating then
		self.animating = nil
		self.lights:SetScript("OnUpdate", nil)
	end
	DRESSED.off(self)
	-- After DRESSED.off, because stopping a cast calls Fade, which sets `veil`.
	self.veil, self.veilTo, veiling[self] = false, false, nil
	if veilDriver and not next(veiling) then veilDriver:Rest() end
	if self.tether then self.tether:Hide() end   -- it's anchored to a nameplate that will show another unit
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
		-- UNIT_FACTION and UNIT_FLAGS. Call StanceMoved even if lineWaits is set, so its cached values stay current.
		local moved = self:StanceMoved()
		if moved == "stance" or self.lineWaits then
			self:UpdateStance()
		elseif moved == "fight" then
			self:Remode()
		end
	end
end

-- Most UNIT_FLAGS events in a pull change nothing the plate shows, so these reads are compared with the last ones.
-- StanceMoved returns "stance" if UpdateStance is needed, "fight" if only the mode can change, or nil.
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

-- Update without the parts these events can't change: rank, raid mark, hover, target and focus.
function Plate:UpdateStance()
	local mode = self.mode
	self:UpdateMode(true)
	self:UpdateName()
	self:UpdateHealth()
	self:UpdateColor()
	if self.mode ~= mode then self:UpdateTarget(true) end   -- the target mark depends on the mode
	ns.Auras.Attach(self)
	self:Berth()   -- friends have no debuff row to leave room for
end

-- The steps of Update, timed separately. The mode has to be first, because the others depend on it.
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
	-- Store the current values, so the next event is compared with them.
	if self.read == U then self:StanceMoved() end
end

-- Also true for bystanders, who you can't fight either.
function Plate:IsFriend()
	local R, unit = self.read, self.unit
	return (R.Stance(unit) == "friendly" and not R.CanAttack(unit)) or R.Bystander(unit)
end

-- Sets self.mode to "full" (health bar) or "name", and redoes the layout if it changed. If the client hides whether
-- the unit is your target, the plate stays full.
-- Behind a wall, a unit that isn't fighting is only a name, or hidden (self.gone) if db.walls is "hide". self.chosen is
-- the mode it would have in sight.
-- `told` means the caller will update the name, health and debuffs itself.
function Plate:UpdateMode(told)
	local R, unit, db = self.read, self.unit, ns.T.db
	self:Fit()
	local kind = self.kind
	local mode = "full"
	local isTarget, secret = R.IsTarget(unit)
	if not secret and not isTarget then
		local info = self.tagInfo
		if info and info.lead and not R.Fighting(unit) then
			mode = "name"
		elseif kind ~= "enemy" then
			-- Your own pet always has a health bar if db.ownPet is on (kind "pet").
			if (kind == "player" and db.friendPlayers == "name") or (kind == "npc" and db.friendNames) then mode = "name" end
		elseif db.calm and not R.Fighting(unit) then
			mode = "name"
		end
	end
	self.chosen = mode
	-- The mode was just picked with these, so StanceMoved doesn't have to report them.
	local kept = self.stanceKept
	if kept then kept.Fighting, kept.Threatens = R.Fighting(unit), R.Threatens(unit) end
	-- With db.wallFoes, a player who can attack you counts as fighting, so they can't ambush you from behind a tree.
	local fighting = self.behind and (R.Fighting(unit) or (db.wallFoes and R.Threatens(unit)))
	local gone = (self.behind and db.walls == "hide" and not fighting) or nil
	-- A hidden plate keeps its mode, so only its alpha changes and there's no new layout.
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
			self:UpdateName()
			ns.Auras.Attach(self)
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

-- Returns the format pattern for a level and a name, like "|cff40c04014|r %s". The level has its difficulty color, or a
-- neutral one if `quiet`. Cached until your level (`at`) or the theme's color (`ink`) changes.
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

-- Cached "<Guild>" strings.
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

-- Returns `"<Guild>", yours`; `yours` is true for your own guild. While the guild is secret (in a fight, say), it
-- returns the last known one and sets lineWaits.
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

-- Returns the line that says whose pet or totem this is, or nil. Cached in self.kin (false if there's none), because
-- R.Owner builds a tooltip. If it's secret, lineWaits is set and it's read again later.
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

-- How many units one unit of a style's art takes up on the plate, because LayNine rounds it to whole pixels.
function Plate:ArtUnit()
	local per = self:Pixel()
	return per and math.max(1, math.floor(per + 0.5)) / per or 1
end

-- How far the level box sticks out past the housing's right end, or 0 without one.
function Plate:BoxPast()
	local box = self:LevelBox()
	return box and math.max(0, box.out * (box.art and 1 or self:ArtUnit()) - L.Px(L.INSET, self:Pixel())) or 0
end

-- Returns L.LEVEL_BOX if the border art showing now has a box for the level, else nil.
function Plate:LevelBox()
	return self.mode == "full" and L.LEVEL_BOX and P.Part("border") == "game" and L.LEVEL_BOX or nil
end

-- Draws a style's level box (`art`, `rim` and `skull` in L.LEVEL_BOX), or hides it when `box` has none or is nil.
-- The rim shows on your target and focus, like the bar's (AimArt).
local BOX = { "art", "rim" }
function Plate:BoxArt(box)
	local def = box and box.art and box or nil
	local sets, per = self.boxSets, self:Pixel()
	if not def then
		if sets and sets.def then
			sets.def = nil
			for _, id in ipairs(BOX) do NineShown(sets[id], false) end
		end
		return
	end
	if not sets then
		sets = {}
		self.boxSets = sets
		for k, id in ipairs(BOX) do
			local set = { gone = {}, shown = false }
			for i = 1, 9 do
				local t = self.over:CreateTexture(nil, "BORDER", nil, k)
				t:SetRoundLayoutToNearestPixel(true)
				t:Hide()
				set[i] = t
			end
			sets[id] = set
		end
	end
	if sets.def == def and sets.per == per and sets.width == self.width and sets.artIn == P.artIn then return end
	sets.def, sets.per, sets.width, sets.artIn = def, per, self.width, P.artIn
	local barW, barH = P.ArtBar(self.width, per or 1)
	for _, id in ipairs(BOX) do
		sets[id].ready = LayNine(sets[id], def[id], self.health, barW, barH, per or 1)
	end
	NineShown(sets.art, sets.art.ready)
	self:AimArt()
end

-- Places the background behind the level (`shade` in L.LEVEL_BOX), or hides it when `shade` is nil. x, y: its middle, from
-- the bar's right end. It's above the border's art and below the level.
function Plate:BoxShade(shade, x, y, unit)
	local t = self.boxShade
	if not shade then
		if t then t:Hide() end
		return
	end
	if not t then
		t = self.over:CreateTexture(nil, "BORDER", nil, 3)
		self.boxShade = t
	end
	t:SetColorTexture(0, 0, 0, shade[3])
	t:SetSize(shade[1] * unit, shade[2] * unit)
	t:ClearAllPoints()
	t:SetPoint("CENTER", self.health, "RIGHT", x, y)
end

-- Writes the level in the box, or a skull if the level is hidden (0). A nil `box` or `level` empties it.
function Plate:BoxLevel(box, level, attackable)
	local fs = self.boxLevel
	self.levelIn = level and box or nil   -- the L.LEVEL_BOX in use. `boxed` is the tag's (Plate:PaintTag)
	self:BoxArt(self.levelIn)
	if not (box and level) then
		if fs and self.boxSaid then
			self.boxSaid = nil
			fs:Hide()
			self.boxSkull:Hide()
			if self.boxShade then self.boxShade:Hide() end
		end
		return
	end
	if not fs then
		fs = Text(self.over, box.size, "CENTER")
		self.boxLevel, self.boxSkull = fs, Glyph(self.over, "skull", L.RANK)
	end
	local unit = box.art and 1 or self:ArtUnit()
	local font = P.Font(box.size * unit)
	if self.boxAt ~= box or self.boxUnit ~= unit or self.boxFont ~= font then
		self.boxAt, self.boxUnit, self.boxFont, self.boxSaid = box, unit, font, nil
		fs:SetFontObject(font)   -- resets the color, which is set again below
		fs:ClearAllPoints()
		fs:SetPoint("CENTER", self.health, "RIGHT", box.x * unit, box.y * unit)
		local skull, own = self.boxSkull, box.skull
		if own then
			skull:SetAtlas(own.atlas)
			skull:SetSize(own.size, own.size)
		elseif skull.shyOwn then
			UI.Mipped(skull, L.GLYPHS)
			skull:SetTexCoord(L.GlyphCoords("skull"))
			skull:SetSize(L.RANK, L.RANK)
		end
		skull.shyOwn = own ~= nil
		skull:ClearAllPoints()
		skull:SetPoint("CENTER", self.health, "RIGHT", box.x * unit, box.y * unit)
		self:BoxShade(box.shade, box.x * unit, box.y * unit, unit)
	end
	if self.boxSaid == nil and box.shade then self.boxShade:Show() end
	local hidden = level <= 0
	if self.boxSaid ~= level then
		self.boxSaid = level
		fs:SetShown(not hidden)
		self.boxSkull:SetShown(hidden)
		if not hidden then fs:SetText(level) end
	end
	if hidden then return end
	if attackable then
		fs:SetTextColor(self.read.LevelColor(level))
	else
		fs:SetTextColor(box.calm[1], box.calm[2], box.calm[3])
	end
end

-- Sets or removes (nil) the style's rank icon left of the bar. Plate:Beside places it.
function Plate:Badge(atlas)
	if atlas == self.badged then return end
	self.badged = atlas
	if atlas then
		if not self.badge then self.badge = self.over:CreateTexture(nil, "OVERLAY") end
		self.badge:SetAtlas(atlas)
	end
	if self.besided then self:Beside() end
end

-- Updates the name and what goes with it: level, seal, PvP crest, rank icon, and the title line below (guild, NPC title
-- or pet's owner).
-- self.lineWaits means the title line hit a secret value, so OnEvent tries again on the next flag or faction event.
function Plate:UpdateName()
	local R, unit, db = self.read, self.unit, ns.T.db
	self.lineWaits = nil
	local name, _, surname, both = R.Name(unit)
	local full = self.mode == "full"
	local attackable = R.CanAttack(unit)
	local player = R.IsPlayer(unit)
	local rank = R.Rank(unit)
	-- "mine" or "theirs" for a player's pet, totem or guardian, else nil.
	local minion = not player and R.Minion(unit) or nil
	self.minion = minion
	Mine(self, minion == "mine")
	self:Layer()
	-- Minions have a smaller name, unless the client already draws their nameplates smaller. Not on a plaque: its length
	-- is calculated from nameSize.
	local size = self.nameSize
	if minion and not full and not self.plaqued and not R.Simplified() then
		size = math.max(math.min(size, L.PET.least), size - L.PET.step)
	end
	if size ~= self.nameSized then
		self.nameSized = size
		self.name:SetFontObject(P.Font(size))
		self:Reink()
	end
	-- Full plates of ranked mobs and enemy players have a seal, which shows the level. A level box replaces the seal.
	local foe = full and rank == nil and player == true and R.Stance(unit) ~= "friendly"
	local box = self:LevelBox()
	local sealed = full and not box and (rank ~= nil or foe)
	self:BoxLevel(box, box and P.Level() and R.Level(unit) or nil, attackable)
	local badge = box and rank and L.BESIDE and L.BESIDE.ranks and L.BESIDE.ranks[rank] or nil
	self:Badge(badge)
	-- Everywhere else but on a plaque, the level goes before the name of players and of anything you can attack.
	local level = (attackable or player) and P.Level() and not self.plaqued and not sealed and not box and R.Level(unit) or nil
	local quiet = (level and level > 0 and not attackable) and true or false
	self.quiet = quiet or nil

	-- The name can be secret, so it can't be concatenated with the level: the level goes into the pattern. `said` holds
	-- what was written last, to skip writing it again. Secret names can't be compared, so they're always written.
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
	-- From here on, `level` only decides the skull for a hidden level, and friends don't get one.
	if not attackable then level = nil end
	-- LayPlaque measures these. nil if secret.
	local text = (not Secret(name) and type(name) == "string") and name or nil
	local second = (text and both and not Secret(surname) and type(surname) == "string") and surname or nil
	if text ~= self.nameText or second ~= self.surnameText then
		self.nameText, self.surnameText = text, second
		if self.plaqued then self:LayPlaque() end
	end

	-- The name's color:
	--   with a health bar      white, or the class color for players (if that's on)
	--   without one            the color the bar would have
	--   in the bar (NAME_IN)   white, because the bar can have the class color itself
	-- An enemy player without a bar has the reaction color, or you couldn't tell they're an enemy. If you picked class
	-- colors for enemies' bars (db.enemyColors), the name has the class color there too.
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
		-- Your minions have the accent color, and friends' minions a paler green than the friends.
		local c = C[stance]
		if minion == "mine" then
			c = UI.colors.hot
		elseif minion and stance == "friendly" then
			c = C.pet
		end
		r, g, b = c[1], c[2], c[3]
	end
	local hidden = Secret(r) or Secret(g) or Secret(b)
	if hidden or said.r ~= r or said.g ~= g or said.b ~= b then
		if hidden then said.r = nil else said.r, said.g, said.b = r, g, b end
		local kept = self.nameInk or {}
		self.nameInk = kept
		kept[1], kept[2], kept[3] = r, g, b
		self.name:SetTextColor(r, g, b)
	end

	-- PvP flag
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
		local dragon = self.tag and self.tag.dragon
		if dragon then Dragon(dragon, leadRank, self.round or L.TAG) end
	end

	-- Rank icon after the name, unless a seal, badge or plaque already shows the rank.
	local glyph, color
	if sealed or badge or (self.plaqued and rank ~= nil) then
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

	-- The title line: a player's guild, an NPC's title, or the owner of someone else's pet. On a full plate only friendly
	-- players have one. A plate that is a name only because it's behind a wall counts as full here (`chosen`).
	-- R.Title and R.Owner build a tooltip. For a unit you haven't seen yet, that waits until you do (titleWaits, Fade).
	local title, ink = nil, UI.colors.head
	local named = not full and self.chosen ~= "full"
	if player and ns.guilds and (named or self.kind == "player") then
		local yours
		title, yours = self:Guild()
		ink = yours and UI.colors.hot or C.guild
	elseif named and minion then
		if db.titles and minion == "theirs" and (self.plaqued or self:IsFriend()) then
			if self.kin == nil and self.unseen and R.OwnerKnown and not R.OwnerKnown(unit) then
				self.titleWaits = true
			else
				title = self:Kin()
			end
			ink = C.kin   -- `head` would be brighter than the pet's name
		end
	elseif named and not player and db.titles and (self.plaqued or self:IsFriend()) then
		if self.unseen and R.TitleKnown and not R.TitleKnown(name) then
			self.titleWaits = true
		else
			title = R.Title(unit, name)
		end
		if Secret(name) then self.lineWaits = true end   -- R.Title can't look up a secret name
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
	-- The title line moves the name, and the rank icon makes a plaque longer.
	if had ~= (title ~= nil) or (not full and self.plaqued and ranked ~= (glyph ~= nil)) then self:ArrangeMode() end
end

-- Returns a darker shade of a color as a table, for a seal's background, so white numbers are readable on it. `deep` is
-- how dark (Theme.Deep), L.SEAL_DEEP by default. Cached, because there are only a few level and class colors.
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

-- Shows the seal with the unit's level, or a skull if the level is hidden. `rank` is a creature's rank or "player", and
-- nil hides the seal. A player's seal has no dragon and a background in the class color instead of the level's.
function Plate:UpdateSeal(rank)
	local seal = self.seal
	if rank ~= self.sealRank then
		self.sealRank = rank
		seal:SetShown(rank ~= nil)
		if rank then self:Sealed() end
		if seal.dragon then Dragon(seal.dragon, rank, L.SEAL) end
		-- From the seal's center to the dragon's outer edge.
		local art = UI.RankDragon(rank, L.SEAL)
		self.sealReach = rank and (art and art.span / 2 or L.SEAL / 2) or nil
		seal.said = nil
		if self.besided then self:Beside() end
		-- Both leave room for the dragon.
		ns.Auras.Side(self)
		if self.berthAt then self:Berth() end
	end
	if not rank then return end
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

-- Colors the edge of the housing, tag, plaque, seal and keel. With the "lift" target mark, your target's is the mark
-- color and your focus's gold. Elites and bosses are gold, rares silver.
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
			-- The theme can tint plain metal.
			local rr, rg, rb = UI.LookRim()
			r, g, b = r * rr, g * rg, b * rb
		end
		r, g, b = Theme.Lift(r, g, b, self.lift)
		self.edge:SetVertexColor(r, g, b)
		if self.tag then self.tag.seam:SetVertexColor(r, g, b, 0.3) end
		-- Blizzard's border keeps its default color unless this one has a meaning.
		local meaning = color ~= Skin.colors.metal and (self.gameMeaningColor or {}) or false
		if meaning then
			self.gameMeaningColor = meaning
			meaning[1], meaning[2], meaning[3] = r, g, b
		end
		self.game.meaning = meaning
		self:TintGame()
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
	-- No bar to fill. healthStale makes UpdateMode update it, without smoothing, when the bar shows again.
	if self.mode == "name" then
		self.healthStale = true
		return
	end
	local stale = self.healthStale
	self.healthStale = nil
	local R, unit, db = self.read, self.unit, ns.T.db
	R.FillHealth(self.health, unit, not (self.fresh or stale) and SMOOTH or nil)
	self:WriteHealth(self.healthText)
	-- A line at the health where your finisher (like Execute) can be used, and a glow below that. Health can be secret,
	-- so R.Finish returns the glow's alpha, which can be secret too.
	local share = (db.execute and R.CanAttack(unit) and R.Finisher()) or nil
	if share ~= self.executeAt then
		self.executeAt = share
		self.execute:SetShown(share ~= nil)
		if share or self.finish then self:FinishGlow():SetShown(share ~= nil) end
	end
	if share then self.finish:SetAlpha(R.Finish(unit, share)) end
	if ns.Doom then ns.Doom.Update(self) end
end

-- Writes the health text in the format picked for this kind of plate.
function Plate:WriteHealth(text)
	local R, unit, mode = self.read, self.unit, self:Look().health
	if self.stripped then mode = "off" end
	local shown = mode ~= "off"
	if text.shyShown ~= shown then
		text.shyShown = shown
		text:SetShown(shown)
		if not shown then text:SetText("") end   -- a name inside the bar ends where this text starts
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
		-- "hurt" hides the text at full health. The curve returns alpha 0 there, and that can be secret.
		if mode == "hurt" then
			text.shyAlpha = nil
			text:SetAlpha(R.HealthThrough(unit, ns.Curves().hurt))
		elseif text.shyAlpha ~= 1 then
			text.shyAlpha = 1
			text:SetAlpha(1)
		end
	end
end

-- Sets the bar's color. self.tone is the color without `lift`, for UpdateColor to glide from, or nil if it's secret.
function Plate:SetTone(r, g, b)
	if Secret(r) or Secret(g) or Secret(b) then
		self.tone, self.health.toned = nil, nil
		self.health:SetStatusBarColor(r, g, b)
		self.health.wash:SetColorTexture(r, g, b, 0.10)
		return
	end
	local tone = self.toneKept or {}
	self.toneKept, self.tone = tone, tone
	tone[1], tone[2], tone[3] = r, g, b
	r, g, b = Theme.Lift(r, g, b, self.lift)
	-- health.toned is the color as drawn.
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

-- Updates the bar's color. `margin` is your threat from 0 (bad) to 1 (safe), or nil if the color isn't about threat.
function Plate:UpdateColor()
	soon[self] = nil   -- no need for the queued update
	local r, g, b, margin, tanking, flip = U.Color(self.unit, ns.T.db, self.read)
	local was = self.margin
	self.margin = margin
	-- The bar pulses while threat is close to going bad. With the style's threat art, that pulses instead.
	local warned = (ns.T.db.threatWarn and type(margin) == "number" and margin > 0 and margin < L.WARN.under) or nil
	if ns.Aggro.Update(self, margin, warned, tanking, flip) then warned = nil end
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
	if Close(tone[1], r) and Close(tone[2], g) and Close(tone[3], b) then
		self.glide = nil   -- one to another color may have just started
		return
	end
	-- Only a change of threat glides. Anything else, like a tap, changes the color at once.
	if type(margin) ~= "number" or type(was) ~= "number" then
		self.glide = nil
		self:SetTone(r, g, b)
		return
	end
	local glide = self.glided or {}   -- { from r, g, b, to r, g, b, at = seconds so far }, reused
	self.glided = glide
	glide[1], glide[2], glide[3], glide[4], glide[5], glide[6], glide.at = tone[1], tone[2], tone[3], r, g, b, 0
	self.glide = glide
	-- Flash the bar once when threat becomes safe.
	if margin == 1 and was < 1 then self.hold = HOLD end
	self:Animate()
end

function Plate:UpdateMark()
	local index, there = self.read.RaidMark(self.unit)
	-- Skip the raid mark when the tag already shows it.
	local info = self.tagInfo
	if there and info and info.mark and not Secret(index) and index == info.mark then there = false end
	self.marked = there == true
	-- Skip it if nothing changed. A secret mark can't be compared, so it's always set.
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

-- For addons that draw next to a plate, like ShyHits. Returns, in UI units with the plate's scale included:
--   full               whether the plate has a health bar
--   left, right, top   how far things stick out past the housing. For a plate that is only a name, `top` is the top of
--                      the name measured from where the housing's top would be, so it can be negative.
--   half               half the housing's width
--   lift               from the bottom of the nameplate to the bottom of the housing
--   tall               the housing's height
function Plate:Room()
	local db = ns.T.db
	local s, full = self:Scale(), self.mode == "full"
	local out = L.CORNER.gap + L.CORNER.t
	local right = out + self:BoxPast()
	if self.tagInfo then
		local per = self:Pixel()
		right = right + L.TagWidth(self.tagInfo.count, per) + L.Px(L.CELL_GAP, per)
	end
	if self.marked and not self.besided then right = right + L.MARK_GAP + L.MARK end
	local left, top = self:Reach(), nil
	if full then
		-- Friends and small plates have no debuffs, and a small plate has no name either.
		local bare = self.stripped
		local foe = not bare and not (self.unit ~= nil and self:IsFriend())
		top = (self.nameInside or bare) and 0 or self:NameGap() + self.nameSize + 2
		if self.title:IsShown() then top = top + L.TITLE + L.TITLE_GAP end
		if foe and (db.auras or db.steal) then top = top + ns.Game.Rise() + L.AURA_H * ns.Auras.Scale() end
		if foe and db.control then
			local wide, high = self:Side()
			left, top = left + L.AURA_GAP + wide, math.max(top, (high - L.HEALTH) / 2 - self:SideDrop())
		end
	else
		top = L.NAME_LIFT - L.LIFT + self.nameSize + 2 - L.HEALTH
		-- Same heights as in ArrangeMode.
		if self.title:IsShown() then
			top = top + L.TITLE + L.TITLE_GAP
			if self.plaqued then top = top + math.ceil((L.PLAQUE.rise + L.PLAQUE.round) / 2) end
		end
		if self.plaqued then top = top + math.ceil(L.PLAQUE.rise / 2) end
		if self.marked then top = top + L.MARK + 2 end
	end
	return full, left * s, right * s, top * s, self.width * s / 2, L.LIFT * s, L.HEALTH * s
end

-- How far the plate sticks out past the housing's left end, without crowd control icons.
function Plate:Reach()
	local left = L.CORNER.gap + L.CORNER.t
	if self.besided then return math.max(left, self.besideReach or 0) end
	if self.sealReach then left = math.max(left, -L.SEAL_AT + self.sealReach) end
	return left
end

-- Width and height of the crowd control icons left of the bar when all db.controlMost are showing.
function Plate:Side()
	local db = ns.T.db
	local n, size = db.controlMost or 1, ns.Auras.Scale()
	return (L.AURA_W * L.CONTROL * n + L.AURA_GAP * (n - 1)) * size, L.AURA_H * L.CONTROL * size
end

-- How far below the bar's middle the crowd control icons are centered. They can be taller than the bar, so with the name
-- above it their top is level with the bar's: a long name would run into them otherwise.
function Plate:SideDrop()
	if self.nameInside then return 0 end
	local _, high = self:Side()
	return math.max(0, high - L.HEALTH) / 2
end

-- Target

-- Shows the "corners" or "line" mark in this color, or hides it. markShown is -1 when it has to be set again anyway.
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

-- Marks your target and focus, and dims all other plates while you have a target. `picked` means UpdateMode just ran.
-- Sets, among others:
--   aimed     the plate is your target or focus, or the client won't say. Driver.lua updates these on a change.
--   locked    it's your target
--   marking   "target" or "focus" with the "lift" mark, which colors the plate's edge
--   alone     your own pet's plate (Layer), which is never dimmed
function Plate:UpdateTarget(picked)
	local R, unit, db = self.read, self.unit, ns.T.db
	if not picked then self:UpdateMode() end
	local isTarget, secret = R.IsTarget(unit)
	local dim = (R.Exists("target") and not self.alone) and db.dim or 1
	local full = self.mode == "full"
	local was = self.locked

	if secret then
		-- Show the mark on every plate, and let SetAlphaFromBoolean hide it on all but the target.
		self.aimed = true
		P.aimed[self] = true
		self.locked = nil
		self.marking = nil   -- the "lift" mark would need to know the target
		self.aimSecret, self.aimTarget, self.aimFocus = true, isTarget, nil
		self:AimArt()
		self:UpdateLift()
		self:SetTargetMark(full, MarkColor())
		for _, t in ipairs(self.pieces) do t:SetAlphaFromBoolean(isTarget, 1, 0) end
		self.markShown = -1   -- the alphas above have to be reset next time
		local alphas = self.alphas or {}
		self.alphas = alphas
		alphas[1], alphas[2], alphas.secret = dim, isTarget, true
		self:Fade()
		self:UpdateCombo(false)
		return
	end

	local isFocus, focusSecret = R.IsFocus(unit)
	local focused = not focusSecret and isFocus and not isTarget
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
	-- Flash the mark white on a new target.
	if isTarget and not was and not self.fresh and full and MarkStyle() ~= "none" then
		self.lock = LOCK
		self:Animate()
	end
end

-- Sets whether the unit is behind a wall. `again` updates the plate even if that didn't change, for when a setting did.
function Plate:Wall(behind, again)
	behind = behind or nil
	if behind == self.behind and not again then return end
	self.behind = behind
	if not self.unit or not self.read.Exists(self.unit) then return end
	if not self:Remode() then self:Fade() end
end

-- Picks the mode again. If it changed, updates everything that depends on it and returns true.
function Plate:Remode()
	local mode = self.mode
	self:UpdateMode()
	if self.mode == mode then return false end
	self:UpdateColor()
	self:UpdateTarget(true)
	self:Berth()
	return true
end

-- A cheap UpdateTarget for plates that aren't your target or focus: only sets the alpha. Falls back to UpdateTarget if
-- that isn't certain.
function Plate:Redim(dim)
	local alphas = self.alphas
	if not alphas or alphas.secret or self.aimed then
		self:UpdateTarget()
		return
	end
	alphas[1] = self.alone and 1 or dim
	self:Fade()
end

-- Your own pet's plate is drawn above all other plates (`lifted`), so a mob in front can't cover it. Nameplates are
-- drawn in the world, so no strata or level on a child can lift it over another nameplate. Its root is parented to
-- `over` instead and stays anchored to the nameplate.
--   over     a frame on WorldFrame, below windows. WorldFrame has the nameplates' scale and stays if the UI is hidden.
--   tether   a child of the nameplate that shows and hides the plate along with it
--   pin      a child of the tether with the berth's size, which the client can use for stacking
-- A protected root can't be moved in combat. P.layering tells Driver.lua to call Layer again after the fight.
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

-- Lifts the plate if it's your pet's, or puts it back.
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
		self.depth = self.depth or root:GetFrameLevel()   -- restored when it goes back
		root:SetParent(over)
		root:SetFrameStrata(L.PET_OVER.strata)
		root:SetFrameLevel(L.PET_OVER.level + 1)
		self:Levels()
		self:Size()
		tether = tether or Tether(self)
		tether:SetParent(nameplate)
		tether:Show()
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

-- Returns the frame for SetStackingBoundsFrame.
function Plate:Stake()
	return self.lifted and self.pin or self.berth
end

-- Sets the plate's alpha: dimmed for units other than your target, faded or hidden behind walls, and faded during a
-- dialog (ns.quiet, 0 to 1). self.alphas is { dim, isTarget, secret }, with isTarget only set if it's secret.
function Plate:Fade()
	local shade, quiet = self.alphas, ns.quiet or 1
	if not shade then return end
	if self.titleWaits and not (self.unseen or self.gone) then
		self.titleWaits = false
		self:UpdateName()
	end
	-- A new plate is hidden until its first wall check (`unseen`). Don't call Veiled for that, or a unit in plain sight
	-- would fade in from 0.
	local wall = self.unseen and 0 or Veiled(self, self.gone and 0 or self.behind and L.WALL.alpha or 1)
	-- Units that are casting aren't dimmed, so you can see what to interrupt.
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

-- Highlights the plate under the mouse. Returns true if this is the one.
function Plate:UpdateHover()
	local over, secret = self.read.IsMouseover(self.unit)
	local hovered = not secret and over
	P.hovered[self] = hovered or nil
	if hovered == self.hovered then return hovered end
	self.hovered = hovered
	self:UpdateLift()
	return hovered
end

-- Registers a texture that UpdateLift makes shine (see UI.Shine for the arguments) and returns it.
function Plate:Shiny(texture, owner, layer, sub)
	UI.Shine(texture, owner, layer, sub)
	self.shines[#self.shines + 1] = texture
	return texture
end

-- Brightens the plate when it's marked or under the mouse (L.STATE). `lift` lightens colors, `shine` adds a glow to the
-- art. A secret bar color can't be lightened and stays as it is.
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
	if lifted then
		local tone = self.tone
		if tone then self:SetTone(tone[1], tone[2], tone[3]) end
		self:TintAccent()
		self:TintTag()
	end
end

-- Combo points

-- Colors the keel like the edge, or gold at full combo points.
function Plate:PaintKeel()
	local color = self.rimColor or Skin.colors.metal
	if self.combo.points == L.COMBO.count or (color == ACTIVE and self.marking == "focus") then
		color = UI.colors.alert
	end
	local r, g, b
	if color == ACTIVE then r, g, b = MarkColor() else r, g, b = color[1], color[2], color[3] end
	r, g, b = Theme.Lift(r, g, b, self.lift)
	local was = self.keelColor
	if was and was[1] == r and was[2] == g and was[3] == b then return end
	was = was or {}
	self.keelColor = was
	was[1], was[2], was[3] = r, g, b
	self.keel.art:SetVertexColor(r, g, b)
end

-- Updates the combo points on your target's plate. Energy users see the row even without points. If the number is
-- secret, each point's alpha comes from R.ComboLit and there are no flashes. Leave out `isTarget` to look it up.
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
		if combo.points then
			combo.points = nil
			self:PaintKeel()   -- a cast can keep the keel up, and it may still be gold
		end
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

-- Animation

-- Runs every frame while something on the plate moves, and turns itself off once nothing does.
local function Lights(self, elapsed)
	local busy = false

	-- Growing or shrinking when targeted
	local swelling = self.swelling
	if swelling then
		swelling.at = swelling.at + elapsed
		local t = math.min(1, swelling.at / L.SWELL.glide)
		if t >= 1 then self.swelling = nil else busy = true end
		self:Size(swelling.from + (1 - swelling.from) * t * (2 - t))
	end

	-- Bar color following your threat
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

	-- Flash when threat becomes safe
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

	if ns.Aggro.Step(self, elapsed) then busy = true end

	-- Threat warning pulse
	if self.warned then
		local breath = ((self.breath or 0) + elapsed) % L.WARN.period
		self.breath = breath
		self:WarnLight():SetAlpha(L.WARN.light * (0.5 - 0.5 * math.cos(breath / L.WARN.period * 2 * math.pi)))
		busy = true
	elseif self.breath then
		self.breath = nil
		self.health.warn:SetAlpha(0)
	end

	-- Flash of the target mark
	if self.lock then
		local left = self.lock - elapsed
		self.lock = left > 0 and left or nil
		local t = left > 0 and left / LOCK or 0
		local r, g, b = MarkColor()
		r, g, b = r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
		for _, piece in ipairs(self.pieces) do piece:SetVertexColor(r, g, b) end
		busy = busy or left > 0
	end

	-- Flash for each new combo point, and a shine that sweeps over a full row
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

-- Starts Lights. The first call here shows the change in this frame already.
function Plate:Animate()
	Lights(self, 0)
	if self.swelling or self.lock or self.glide or self.hold or self.warned or ns.Aggro.Busy(self) or next(self.combo.flashes) or self.combo.points == L.COMBO.count then
		self.animating = true
		self.lights:SetScript("OnUpdate", Lit)
	end
end

-- Call with the name of a CVar that changed. Blizzard's nameplate style decides the art and height of our "game" parts.
function P.Styled(name)
	if type(name) ~= "string" or name:lower() ~= "nameplatestyle" then return end
	if ns.Driver and ns.Driver.Restyle then ns.Driver.Restyle() end
end
