-- A plate: everything drawn on one unit frame, on the secure unit buttons and the options preview.
-- It never touches the host frame's position, size or visibility, so it is safe on a secure button in combat.
-- Positions come from Layout.lua. With secret values the combo blades skip flash and gleam, and the mana spark hides.
-- P.LEVELS: frame levels of a plate's pieces over its host frame.

local ADDON, ns = ...
local L, Texts, Units = ns.Layout, ns.Texts, ns.Units
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local Secret = Units.Secret

local P = {}
ns.Plate = P

local Plate = {}
Plate.__index = Plate

local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local LEADER_ICON = "Interface\\GroupFrame\\UI-Group-LeaderIcon"
-- Not used by Blizzard's code on this client. Unverified in game.
local LOOTER_ICON = "Interface\\GroupFrame\\UI-Group-MasterLooter"
local SPEAKER, SPEAKING = "Interface\\Common\\VoiceChat-Speaker", "Interface\\Common\\VoiceChat-On"

local READY_LINGER = 8.5   -- seconds the marks stay after a ready check ends
local FLASH = 0.7          -- seconds per pulse of the voice mark
local GLOW = 0.55          -- strength of a lit combo blade's glow
local GAIN = 0.35          -- seconds a blade flashes when its combo point arrives
local GLEAM = 2.4          -- seconds between gleams at full combo points
local POLL = 0.25          -- seconds between updates of a unit with no events (target's target)

local EMBER = { 0.96, 0.40, 0.22 }    -- edge color on a party member who has aggro
-- The game's shield art from its nameplates and raid frames. The stripes tile every `tile` units.
local SHIELD = { fill = "Interface\\RaidFrame\\Shield-Fill", stripes = "Interface\\RaidFrame\\Shield-Overlay",
	tile = 20, alpha = 0.9, stripe = 0.85 }
local LEVELS = { heal = 2, own = 3, shield = 3, fold = 4, stripes = 5, doom = 5, stop = 5, marks = 6, texts = 7 }
P.LEVELS = LEVELS
-- STOP lights the bar's end gold once more than `half` of your own heal would be wasted.
local OWN = { lands = 0.9, wasted = 0.85 }
local STOP = { half = 0.5, width = 12, line = 3, glow = 0.6 }
local SOLID = "Interface\\Buttons\\WHITE8X8"

-- With the game's letters (L.Letters), names take the game's face at its smaller size.
local GAME_NAME = 0.78   -- the game's name size to ours
-- Extra points on names and numbers from the settings. P.Reboost works them out on a change, not per string.
local OUTLINE_FLAGS = { outline = "OUTLINE", shadow = "", thick = "THICKOUTLINE" }
local boost, numBoost, numFlags
function P.Reboost()
	local db = ns.T.db
	local own = db.nameSize
	local was, wasNum, wasFlags = boost, numBoost, numFlags
	if type(own) == "number" then
		boost = own
	else
		boost = Shy.Theme.NameBoost and Shy.Theme.NameBoost() or 0
	end
	numBoost = type(db.numberSize) == "number" and db.numberSize or 0
	numFlags = OUTLINE_FLAGS[db.numberOutline] or "OUTLINE"
	return boost ~= was or numBoost ~= wasNum or numFlags ~= wasFlags
end
function P.NameBoost()
	if boost == nil then P.Reboost() end
	return boost
end
function P.NumberBoost()
	if numBoost == nil then P.Reboost() end
	return numBoost
end
function P.NumberFlags()
	if numFlags == nil then P.Reboost() end
	return numFlags
end

-- `band`: a name in its band over the bars. The plates' titling face only reads large, so a band uses the family's
-- name face. `cap`: the largest size a tight cell's numbers take.
local function Font(kind, size, exact, cap)
	if kind == "name" or kind == "band" then
		size = size + P.NameBoost()
		local letters, flags = L.Letters(), L.NAMES.flags
		if letters then
			if not exact then size = math.floor(size * GAME_NAME + 0.5) end
			return UI.NameFont(size, flags, { roman = letters.file, russian = Shy.FONT_ROUNDED }, "plateGame")
		end
		if kind == "band" then return UI.NameFont(size, flags) end
		return UI.NameFont(size, flags, { roman = L.NAME_FONT, russian = Shy.FONT_ROUNDED }, "plate")
	end
	local numSize = math.max(6, size + P.NumberBoost())
	if cap and numSize > cap then numSize = cap end
	return UI.NameFont(numSize, P.NumberFlags())
end

-- The face a name wears in its band, at an exact size (Portrait.lua's level words).
function P.BandFont(size) return Font("band", size, true) end

-- Gives a name or level its font. Where the style takes its names from one of the game's font objects (L.NAMES), it gets
-- that object's shadow too. Our font objects have none.
function P.Letter(fs, font)
	fs:SetFontObject(font)
	fs.fitOf, fs.shyPoints = nil, nil   -- Plate:FitCell measured with the old font
	local object = L.NAMES.object and _G[L.NAMES.object]
	if object then
		fs.shyShade = true
		fs:SetShadowOffset(object:GetShadowOffset())
		fs:SetShadowColor(object:GetShadowColor())
	elseif fs.shyShade then
		fs.shyShade = nil
		fs:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
		fs:SetShadowColor(0, 0, 0, 1)
	end
end

local function NewText(parent, def, cap)
	local fs = UI.Words(parent, Font(def.font, def.size, nil, cap), nil, { world = true, justify = "CENTER" })
	fs:SetNonSpaceWrap(false)
	return fs
end

-- Words are placed by their ink, not their string's box, which also holds the outline and the room under the line.
-- Numbers go by their figures, names by capitals (Theme.InkIn). EDGE: outline width in screen pixels.
local Ink = { LEAST = 6, EDGE = { OUTLINE = 1, THICKOUTLINE = 2 } }

function Ink.File(kind)
	if kind == "name" or kind == "band" then
		local letters = L.Letters()
		if letters and letters.file then return letters.file end
		return kind == "band" and Shy.FONT_ROUNDED or L.NAME_FONT
	end
	return Shy.FONT_ROUNDED
end

-- Theme.InkIn results cached by file, flags, scale and size. Capitals are keyed under the negative size.
Ink.kept = {}
function Ink.Of(file, size, flags, scale, capitals)
	if type(scale) ~= "number" or Secret(scale) then return Theme.InkIn(file, size, flags, nil, capitals) end
	scale = math.floor(scale * 1000 + 0.5) / 1000
	local by = Ink.kept
	for i = 1, 3 do
		local key = i == 1 and file or i == 2 and flags or scale
		local nextBy = by[key]
		if not nextBy then
			nextBy = {}
			by[key] = nextBy
		end
		by = nextBy
	end
	local slot = capitals and -size or size
	local m = by[slot]
	if not m then
		m = { Theme.InkIn(file, size, flags, scale, capitals) }
		by[slot] = m
	end
	return m[1], m[2], m[3], m[4]
end

-- Measured at four pixels a unit, where rounding to whole pixels matters little.
function L.Capitals(size)
	size = size + P.NameBoost()
	if L.Letters() then size = math.floor(size * GAME_NAME + 0.5) end
	local _, _, _, tall = Ink.Of(Ink.File("name"), size, L.NAMES.flags, 4, true)
	return tall > 0 and tall or size * L.RAID.cap
end

-- The largest size up to `want` whose ink and outline fit `room`, in whole pixels when `per` is known.
-- Returns the size and whether it fits. If none fits, returns the smallest size.
function Ink.Fit(want, tall, flags, room, per)
	if tall <= 0 then return want, true end
	local edge, each = Ink.EDGE[flags] or 0, tall / want
	for size = want, Ink.LEAST, -1 do
		if per then
			if UI.Pixels(each * size, per) + 2 * edge <= UI.Pixels(room, per) then return size, true end
		elseif each * size + 2 * edge <= room then
			return size, true
		end
	end
	return math.min(want, Ink.LEAST), false
end

-- Moves a line's ink middle (`middle` below the frame's top) so the ink's top is on a whole pixel. An odd pixel
-- of room goes below the ink. `from`: how far below the pixel grid's origin the frame's top is.
function Ink.Snap(middle, from, tall, per)
	if not per or tall <= 0 then return middle end
	local ink = UI.Pixels(tall, per, 1)
	local top = math.ceil((from + middle) * per - ink / 2 - 0.5 - 1e-4)
	return (top + ink / 2) / per - from
end

-- Returns how far above a bar's middle to pin a line so its ink centres in the bar's window (`rect.show`).
function Ink.Rise(rect, from, lift, under, tall, per)
	local show = rect.show
	local top, foot = show and show[2] or 0, show and show[4] or 0
	local middle = Ink.Snap(rect[2] + top + (rect[4] - top - foot) / 2 - lift, from, tall, per)
	return rect[2] + rect[4] / 2 - middle + under
end

-- Returns left and right insets so a line's ink stops L.TEXT_INSET inside the bar's window, plus ring room.
function Ink.Ends(rect, clearL, clearR, lead, trail, per)
	local show = rect.show
	local inset = UI.Px(L.TEXT_INSET, per)
	return inset + (show and show[1] or 0) + clearL - lead, inset + (show and show[3] or 0) + clearR - trail
end

local function NewBar(owner)
	local bar = CreateFrame("StatusBar", nil, owner)
	Shy.Skin.HatchBar(bar)
	bar.fill = bar:GetStatusBarTexture()
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	Shy.Skin.Hatch(bar.trough)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	return bar
end

-- value and max can be secret, so they go straight to the bar. `glide` uses the game's easing, which takes secrets.
local function Fill(bar, value, max, glide)
	if not Secret(max) and max == 0 then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
	else
		bar:SetMinMaxValues(0, max)
		if glide then
			bar:SetValue(value, Enum.StatusBarInterpolation.ExponentialEaseOut)
		else
			bar:SetValue(value)
		end
	end
end

-- Fill for a bar nothing else writes (health, power). Skips plain numbers it already shows.
local function Tell(bar, value, max, glide)
	if value ~= nil and not Secret(value, max) then
		if bar.shyValue == value and bar.shyMax == max then return end
		bar.shyValue, bar.shyMax = value, max
	else
		bar.shyValue = nil
	end
	Fill(bar, value, max, glide)
end

-- A new fill clears the cached color (Plate:FillWith, Plate:DressFill).
local function Hue(bar, r, g, b)
	if bar.shyR == r and bar.shyG == g and bar.shyB == b then return end
	bar.shyR, bar.shyG, bar.shyB = r, g, b
	bar:SetStatusBarColor(r, g, b)
	if bar.owned then bar.own:SetVertexColor(r, g, b) end
end

-- A bar in game art isn't tinted. A style may give its fill one color instead (Plate:FillOwn).
local function Plain(bar)
	local tint = bar.owned and bar.tint
	if tint then Hue(bar, tint[1], tint[2], tint[3]) else Hue(bar, 1, 1, 1) end
end

local powerFills = {}
local function PowerFill(name, token)
	local byArt = powerFills[name]
	if not byArt then
		byArt = {}
		powerFills[name] = byArt
	end
	local atlas = byArt[token]
	if atlas then return atlas end
	local info = PowerBarColor[token]
	local kind = info and info.atlasElementName
	atlas = kind and L.GAME_FILL:format(name, kind)
	if not (atlas and L.AtlasSize(atlas)) then atlas = L.GAME_FILL:format(name, "Mana") end
	byArt[token] = atlas
	return atlas
end

-- Pin sets a point only on a change, so laying out an unchanged frame makes no API calls.
local function Pin(region, point, to, toPoint, x, y)
	local pins = region.shyPins
	if not pins then
		pins = {}
		region.shyPins = pins
	end
	local pin = pins[point]
	if not pin then
		pin = {}
		pins[point] = pin
	elseif pin[1] == to and pin[2] == toPoint and pin[3] == x and pin[4] == y then
		return
	end
	pin[1], pin[2], pin[3], pin[4] = to, toPoint, x, y
	region:SetPoint(point, to, toPoint, x, y)
end

local function Hung(region, way)
	if region.shyWay == way then return end
	region.shyWay = way
	region:ClearAllPoints()
	local pins = region.shyPins
	if pins then
		for _, pin in pairs(pins) do pin[1] = nil end
	end
end

local function Sized(region, width, height)
	if region.shyW == width and region.shyH == height then return end
	region.shyW, region.shyH = width, height
	region:SetSize(width, height)
end

-- A plate listens only while its frame is shown. Group and target events go through one listener (Plate.World).
local plates = {}   -- every plate and sliver, in the order made
local Heard = Shy.Clocked("frames: a unit's events", function(events, event, ...)
	events.plate:OnEvent(event, ...)
end)

local playerClass

function P.Create(owner, kind, defer)
	local self = setmetatable({ owner = owner, kind = kind, memory = {}, present = {}, marks = {} }, Plate)
	owner.shyPlate = self
	local layout = L.Of(kind)
	self.layout, self.width = layout, (L.Size(kind))
	playerClass = playerClass or UnitClassBase("player")

	-- The housing sits on a separate frame under the bars, so a game-style portrait can push it behind its circle
	-- (Portrait.lua). It uses the look's mini make, as a nameplate does. A full window frame leaves the bars no room.
	local house = CreateFrame("Frame", nil, owner)
	house:SetAllPoints()
	house:SetFrameLevel(owner:GetFrameLevel())
	self.house = house
	UI.Panel(house, { brackets = false, line = false, hud = true, mini = true })

	local shapes = { L.Of(kind) }
	self.bars = {}
	for _, shape in ipairs(shapes) do
		for _, bar in ipairs(shape.bars) do
			if not self.bars[bar.id] and (bar.id ~= "druid" or (kind == "player" and playerClass == "DRUID")) then
				self.bars[bar.id] = NewBar(owner)
			end
		end
	end
	local health, power = self.bars.health, self.bars.power
	local track = UI.colors.track
	health.trough:SetVertexColor(track[1], track[2], track[3], 0.9)
	self:BuildChip()
	if power and layout.powerLine then
		UI.Tint(power.trough, UI.colors.track, 0.9)
	elseif power then
		UI.Tint(power.fill, Theme.Accent)
		UI.Tint(power.trough, UI.colors.fill, 0.7)
	end
	if self.bars.druid then
		local r, g, b = Units.ManaColor()
		self.bars.druid.fill:SetVertexColor(r, g, b)
		self.bars.druid.trough:SetVertexColor(r * 0.3, g * 0.3, b * 0.3, 0.8)
	end
	health:SetClipsChildren(true)   -- an incoming heal stops at the bar's end
	local level = owner:GetFrameLevel()

	-- The fold clips to the health's fill. It holds the twins of the incoming heal bars (NewHeal).
	local fold = CreateFrame("Frame", nil, health)
	fold:SetAllPoints(health.fill)
	fold:SetClipsChildren(true)
	fold:SetFrameLevel(level + LEVELS.fold)
	self.fold = fold

	self.heals = {}
	for i = 1, 2 do self.heals[i] = self:NewHeal() end
	local others, mine = self.heals[1], self.heals[2]
	self:ToneHeal(others, 0.40, 1.00, 0.78, 0.40)
	mine:SetFrameLevel(level + LEVELS.own)
	mine.stops = true
	self:ToneOwn()

	-- A shield sits over the end of the health fill, not past it, because shields are mostly worn at full health.
	-- The numbers may be secret, so the bar takes them unread and hangs from the fill's corners.
	local shield = CreateFrame("StatusBar", nil, health)
	shield:SetStatusBarTexture(SHIELD.fill)
	shield:SetReverseFill(true)
	shield:SetStatusBarColor(1, 1, 1, SHIELD.alpha)
	-- As wide as the health bar (Arrange), so a shield is on the same scale. The bar clips what reaches past its start.
	shield:SetPoint("TOPRIGHT", health.fill, "TOPRIGHT", 0, 0)
	shield:SetPoint("BOTTOMRIGHT", health.fill, "BOTTOMRIGHT", 0, 0)
	shield:SetFrameLevel(level + LEVELS.shield)
	shield:SetMinMaxValues(0, 1)
	shield:SetValue(0)
	shield:Hide()
	-- Stripes and the edge line are drawn bar-sized and clipped to the shield's fill, whose extent can't be read.
	local window = CreateFrame("Frame", nil, shield)
	window:SetAllPoints(shield:GetStatusBarTexture())
	window:SetClipsChildren(true)
	window:SetFrameLevel(level + LEVELS.stripes)   -- over the fold, so incoming healing doesn't tint the stripes
	local stripes = window:CreateTexture(nil, "ARTWORK")
	stripes:SetTexture(SHIELD.stripes, true, true)
	stripes:SetAllPoints(health)
	stripes:SetAlpha(SHIELD.stripe)
	local lead = window:CreateTexture(nil, "OVERLAY")
	lead:SetPoint("TOPLEFT", shield:GetStatusBarTexture(), "TOPLEFT", 0, 0)
	lead:SetPoint("BOTTOMLEFT", shield:GetStatusBarTexture(), "BOTTOMLEFT", 0, 0)
	lead:SetWidth(2)
	lead:SetColorTexture(1, 1, 1, 0.9)
	P.Over(health, shield:GetStatusBarTexture(), stripes, lead)
	shield.stripes = stripes
	self.shield = shield

	local marks = CreateFrame("Frame", nil, owner)
	marks:SetAllPoints()
	marks:SetFrameLevel(level + LEVELS.marks)
	self.markLayer = marks
	local overlay = CreateFrame("Frame", nil, owner)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(level + LEVELS.texts)
	self.overlay = overlay

	self.texts = {}
	-- The health texts are on a separate frame so one alpha hides them all at full health (HurtOnly).
	local said = CreateFrame("Frame", nil, overlay)
	said:SetAllPoints()
	said:SetFrameLevel(level + LEVELS.texts)
	self.said = said
	for _, shape in ipairs(shapes) do
		for id, def in pairs(shape.texts) do
			if id == "health" then
				if not self.healthSegs then
					self.healthSegs = {}
					for i = 1, Texts.SEGMENTS do self.healthSegs[i] = NewText(said, def) end
				end
			elseif not self.texts[id] and (id ~= "druid" or self.bars.druid) then
				self.texts[id] = NewText(overlay, def)
			end
		end
	end
	for _, id in ipairs({ "name", "class" }) do
		if self.texts[id] then
			self.texts[id]:SetWordWrap(false)
			self.texts[id]:SetJustifyH("LEFT")
		end
	end
	self.wants, self.wantsFor = {}, layout.marks   -- the marks this layout has a place for
	for _, mark in ipairs(layout.marks) do self.wants[mark.id] = true end
	if #layout.marks > 0 then self:BuildMarks() end
	if layout.signals then self:BuildSignals() end
	if layout.role then self:BuildRole() end
	if kind == "player" and self.bars.power then
		local level = owner:GetFrameLevel()
		local function Wear(piece, at)
			if piece then piece.frame:SetFrameLevel(level + at) end
			return piece
		end
		if Shy.Regen then
			self.spark = Wear(Shy.Regen.Spark(self.bars.power), LEVELS.texts)
			if self.bars.druid then
				self.druidSpark = Wear(Shy.Regen.Spark(self.bars.druid, { mana = function() return true end }), LEVELS.texts)
			end
		end
		if Shy.Cost then
			self.cost = Wear(Shy.Cost.Mark(self.bars.power), LEVELS.marks)
			if self.bars.druid then
				self.druidCost = Wear(Shy.Cost.Mark(self.bars.druid, { power = Enum.PowerType.Mana }), LEVELS.marks)
			end
		end
	end

	self.events = CreateFrame("Frame", nil, owner)
	self.events.plate = self
	self.events:SetScript("OnEvent", Heard)
	plates[#plates + 1] = self
	if defer then
		self.stale = true
	else
		self:Arrange()
	end
	return self
end

function Plate:BuildMarks()
	local layer, m = self.markLayer, self.marks
	local function Icon(file)
		local t = layer:CreateTexture(nil, "ARTWORK")
		if file then t:SetTexture(file) end
		t:Hide()
		return t
	end
	m.raidTarget = Icon(RAID_ICONS)
	m.masterLooter = Icon(LOOTER_ICON)
	m.masterLooter:SetTexCoord(0.15, 0.9, 0.15, 0.9)
	m.readyCheck = Icon()
	-- A raid cell stops here. Its leader shows through the role icon (UpdateRole).
	if self.layout.cell then return end
	m.leader = Icon(LEADER_ICON)
	m.leader:SetTexCoord(0.1, 0.84, 0.14, 0.88)
	local voice = CreateFrame("Frame", nil, layer)
	voice:Hide()
	voice.base = voice:CreateTexture(nil, "ARTWORK")
	voice.base:SetAllPoints()
	voice.base:SetTexture(SPEAKER)
	voice.base:SetTexCoord(0.04, 0.96, 0.04, 0.96)
	voice.noise = voice:CreateTexture(nil, "ARTWORK", nil, 1)
	voice.noise:SetAllPoints()
	voice.noise:SetTexture(SPEAKING)
	voice.noise:SetTexCoord(0.04, 0.96, 0.04, 0.96)
	voice:SetScript("OnShow", function(f) f.elapsed = 0 end)
	voice:SetScript("OnUpdate", function(f, elapsed)
		f.elapsed = (f.elapsed or 0) + elapsed
		local alpha = (f.elapsed % FLASH) / (FLASH / 2)
		f.noise:SetAlpha(alpha > 1 and 2 - alpha or alpha)
	end)
	m.voice = voice
	if self.kind == "target" then self.combo = self:BuildCombo(layer) end
end

-- A riser sits a level under the plate and reaches under its edge by the look's border, so its foot is hidden.
local risers = {}   -- every riser made: { frame, owner, rise }, laid again on a change of look

-- `again`: ask the look's border again (a full layout or a new look).
local MINI = { mini = true }
local ASKED = {}   -- the current look's answer (under: its border below a riser's top). Cleared with the theme.
local function Seat(riser, again)
	local frame = riser.frame
	if again or not riser.under then
		-- Asked by look name with the mini flag, because an undressed housing doesn't know its look. Cached per look.
		local look = Theme.Look()
		if ASKED.look ~= look or not ASKED.under then
			MINI.look = look
			local _, _, _, under = UI.LookBorder(MINI)
			ASKED.look, ASKED.under = look, math.max(1, under)
		end
		riser.under = ASKED.under
	end
	local under = riser.under
	local plate = riser.plate
	local y = -under - (plate and plate.drop or 0)
	local left = plate and plate.comboL or 0
	local right = plate and plate.comboR and (plate.width - plate.comboR) or 0
	if riser.left ~= left or riser.leftY ~= y then
		riser.left, riser.leftY = left, y
		frame:SetPoint("BOTTOMLEFT", riser.owner, "TOPLEFT", left, y)
	end
	if riser.right ~= right or riser.rightY ~= y then
		riser.right, riser.rightY = right, y
		frame:SetPoint("BOTTOMRIGHT", riser.owner, "TOPRIGHT", -right, y)
	end
	if riser.tall ~= riser.rise + under then
		riser.tall = riser.rise + under
		frame:SetHeight(riser.tall)
	end
end

local function Riser(frame, owner, rise, plate)
	frame:SetFrameLevel(math.max(0, owner:GetFrameLevel() - 1))
	UI.Panel(frame, { hud = true, mini = true, brackets = false, line = false })
	local riser = { frame = frame, owner = owner, rise = rise, plate = plate }
	if plate then plate.riser = riser end
	risers[#risers + 1] = riser
	if not plate then Seat(riser, true) end   -- a plate's riser is seated when the plate is laid out
end

Shy:On("SHY_THEME", function()
	P.Reboost()   -- the name size can change with the theme
	ASKED.under = nil
	-- A plate's riser is seated when the plate is laid out. Only lone risers are seated here.
	for _, riser in ipairs(risers) do
		if not riser.plate then Seat(riser, true) end
	end
	-- A new look has another border, so the bars' room changes (Plate:Pad).
	if ns.Frames and ns.Frames.list then
		for _, frame in ipairs(ns.Frames.list) do
			local plate = ns.Frames.Built(frame)
			if plate then plate:ArrangeSeen() end
		end
	end
	if ns.Raid then ns.Raid.Redraw() end
end)

function Plate:SeatRiser()
	if self.riser then Seat(self.riser) end
end

function P.ComboDull(i)
	local r, g, b = Theme.Combo(i, L.COMBO.count)
	return 0.04 + r * 0.24, 0.04 + g * 0.24, 0.04 + b * 0.24
end

-- Each blade has a well, a fill and glow lit by a point, and a white flash on top.
function Plate:BuildCombo(layer)
	local def = L.COMBO
	local combo = CreateFrame("Frame", nil, layer)
	combo:Hide()
	Riser(combo, self.owner, def.rise, self)
	combo.segs, combo.flashes, combo.gleam = {}, {}, 0
	for i = 1, def.count do
		local r, g, b = Theme.Combo(i, def.count)
		local seg = {}
		seg.well = combo:CreateTexture(nil, "ARTWORK")
		UI.Mipped(seg.well, L.BLADE_WELL)
		seg.well:SetVertexColor(P.ComboDull(i))
		seg.glow = combo:CreateTexture(nil, "ARTWORK", nil, 1)
		seg.glow:SetPoint("TOPLEFT", seg.well, "TOPLEFT", -def.glow, def.glow)
		seg.glow:SetPoint("BOTTOMRIGHT", seg.well, "BOTTOMRIGHT", def.glow, -def.glow)
		UI.Mipped(seg.glow, L.BLADE_GLOW)
		seg.glow:SetBlendMode("ADD")
		seg.glow:SetVertexColor(r * GLOW, g * GLOW, b * GLOW)   -- ADD blend: darker means fainter
		seg.glow:SetAlpha(0)
		seg.fill = combo:CreateTexture(nil, "ARTWORK", nil, 2)
		seg.fill:SetAllPoints(seg.well)
		UI.Mipped(seg.fill, L.BLADE)
		seg.fill:SetVertexColor(r, g, b)
		seg.fill:SetAlpha(0)
		seg.flash = combo:CreateTexture(nil, "OVERLAY")
		seg.flash:SetAllPoints(seg.well)
		UI.Mipped(seg.flash, L.BLADE)
		seg.flash:SetBlendMode("ADD")
		seg.flash:SetAlpha(0)
		combo.segs[i] = seg
	end
	return combo   -- blades are laid with the plate (Plate:LayCombo)
end

-- Returns the combo row's span over the bars, so a portrait at either end keeps its room.
function Plate:ComboSpan()
	local left, right
	for _, rect in pairs(self.rects or {}) do
		if type(rect) == "table" and rect[1] and rect[3] then
			left = math.min(left or rect[1], rect[1])
			right = math.max(right or (rect[1] + rect[3]), rect[1] + rect[3])
		end
	end
	return left or 0, right or self.width
end

-- Blades sit inside the riser's frame and gap (UI.LookFlush), at least L.COMBO's inset, at most its height.
function Plate:LayCombo(combo)
	combo = combo or self.combo
	if not combo then return end
	local def = L.COMBO
	local span = (self.comboR or self.width) - (self.comboL or 0)
	MINI.look = Theme.Look()
	local l, t, r = UI.LookFlush(MINI, UI.Per(self.owner), L.GAP, true, L.EDGE)
	local _, frame = UI.LookInside(MINI)
	frame = math.min(frame, L.EDGE)
	local inset, top = math.max(def.inset, l, r), math.max(def.top, t)
	-- Clear of the gap under the riser's frame: t less the frame's width.
	local height = math.min(def.height, def.rise - top - (t - frame))
	if combo.laidSpan == span and combo.laidInset == inset and combo.laidTop == top and combo.laidHeight == height then return end
	combo.laidSpan, combo.laidInset, combo.laidTop, combo.laidHeight = span, inset, top, height
	local width = (span - inset * 2 - def.gap * (def.count - 1)) / def.count
	for i, seg in ipairs(combo.segs) do
		seg.well:SetPoint("TOPLEFT", combo, "TOPLEFT", inset + (i - 1) * (width + def.gap), -top)   -- its only anchor
		seg.well:SetSize(width, height)
	end
end

-- The bars' inset: where the look's frame ends (at most L.EDGE, so a mini look's wider border leaves no gap), plus
-- L.GAP in whole screen pixels on every side. Falls back to the layout's inset when pixels can't be read.
local PIXEL_PAD = {}
local BAR_IDS = { "health", "power" }   -- the bars the game's art has windows for
function Plate:Pad(layout)
	local per = UI.Per(self.owner)   -- screen pixels per unit
	if not per then return L.Pad(layout) end
	local l, t, r, b = UI.LookFlush(self.house.shyLook, per, L.GAP, true, L.EDGE)
	local key = Theme.Look() .. ":" .. per .. ":" .. l .. ":" .. t .. ":" .. r .. ":" .. b
	local pad = PIXEL_PAD[key]
	if not pad then
		pad = { top = t, bottom = b, side = math.max(l, r) }
		PIXEL_PAD[key] = pad
	end
	return pad
end

-- The druid mana bar comes and goes with the form.
function Plate:Present()
	local present, bars = self.present, self.bars
	present.health = true
	present.power = self:Earned()
	present.druid = bars.druid ~= nil and UnitPowerType("player") ~= Enum.PowerType.Mana
	return present
end

-- A group cell's power line follows T.db.cell.power: all, none, or "auto" for healers only. Healers come from the
-- group role, else a healing class. Only `cell` layouts (the raid) limit it on "auto".
local HEALS = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }
function Plate:Earned()
	if not self.bars.power then return false end
	local layout = self.layout
	if not layout.short then return true end
	local rule = ns.T.db.cell.power
	if rule == "all" then return true end
	if rule == "none" then return false end
	if not layout.cell then return true end
	local unit, s = self.unit, self.sample
	if s and not (unit and UnitExists(unit)) then return s.role == "HEALER" end
	if not unit then return false end
	local role = UnitGroupRolesAssigned(unit)
	if not Secret(role) and (role == "TANK" or role == "HEALER" or role == "DAMAGER") then return role == "HEALER" end
	local _, class = UnitClass(unit)
	return not Secret(class) and HEALS[class] == true
end

-- Returns which art a frame uses for `part` ("border" or "fill", the settings in T.db): "game", "theme" or "none".
-- Always "theme" if the game has no art for this kind of frame. Also returns the name of the game's art, or nil.
function P.Worn(kind, part)
	local name = L.GAME_FRAMES[kind]
	-- Only frames shaped like the game's get the choice: a kind with art, in a layout with the art's rows.
	if not (name and L.GAME_ROWS[L.Of(kind).key]) then return "theme", nil end
	return UI.StylePart("frames", part, ns.T.db[part]), name   -- "look" is the unit frame style's choice, else the look's
end
function Plate:Worn(part)
	return P.Worn(self.kind, part)
end

-- Returns the game frame's art (L.GameArt, mirrored where ours is), our units per game unit, and its rows. It uses
-- the frame's current shape, because frames are measured at login before they draw in the game's shapes.
function Plate:GameScale()
	local layout = L.Of(self.kind)
	local rows = L.GAME_ROWS[layout.key]
	return L.GameArt(self.kind), layout.height / rows.art, rows
end

-- All game art is measured from one origin, the game's whole frame laid out to whole pixels as the game's is.
-- That keeps the art's fine lines crisp. Measuring from our frame's corner blurs them.
function Plate:Origin(art, k)
	if not art then
		self.useOrigin = false
		return
	end
	local origin = self.gameOrigin
	if not origin then
		origin = CreateFrame("Frame", nil, self.owner)
		self.gameOrigin = origin
	end
	origin:SetRoundLayoutToNearestPixel(art.round == true)
	origin:ClearAllPoints()
	origin:SetPoint("TOPLEFT", self.owner, "TOPLEFT", -art.at[1] * k, art.at[2] * k)
	origin:SetSize(art.frame[1] * k, art.frame[2] * k)
	self.originX, self.originY, self.useOrigin = art.at[1] * k, art.at[2] * k, true
end

-- Sets a region's `point` at (x, y) from our top left, or from the game frame's origin when set (Plate:Origin).
function Plate:At(region, point, x, y)
	if self.useOrigin then
		region:SetPoint(point, self.gameOrigin, "TOPLEFT", x + self.originX, y - self.originY)
	else
		region:SetPoint(point, self.owner, "TOPLEFT", x, y)
	end
end

-- Like Plate:At for a region hung by that point alone. Skips unchanged places (Pin).
function Plate:PinAt(region, point, x, y)
	if self.useOrigin then
		Pin(region, point, self.gameOrigin, "TOPLEFT", x + self.originX, y - self.originY)
	else
		Pin(region, point, self.owner, "TOPLEFT", x, y)
	end
end

-- Lays out now if shown, else when it shows (Plate:Seen). Secret visibility counts as shown. Returns whether it did.
function Plate:ArrangeSeen()
	local shown = self.owner:IsVisible()
	if not Secret(shown) and not shown then
		self.stale = true
		return false
	end
	self:Arrange()
	return true
end

-- Lays out if that waited for the frame to show. Returns whether it did.
function Plate:Seen()
	if not self.stale then return false end
	self:Arrange()
	return true
end

-- Full layout. Size-only changes go through Plate:LayBars and Plate:HangWords, which Plate:Flow uses too.
function Plate:Arrange()
	self.stale = nil
	local layout, owner, bars, texts = L.Of(self.kind), self.owner, self.bars, self.texts
	local letters = L.Letters()
	-- The names' font and outline in one key.
	local lettered = (letters and letters.file or "") .. L.NAMES.flags
	local boost, nBoost, nFlags = P.NameBoost(), P.NumberBoost(), P.NumberFlags()
	local numCap = layout.cell and (layout.texts.name.size + 1) or nil
	-- A resized raid cell changes fonts through its layout's `stamp`.
	if layout ~= self.layout or lettered ~= self.lettered or boost ~= self.boost or nBoost ~= self.numBoost
		or nFlags ~= self.numFlags or layout.stamp ~= self.stamp then
		if layout ~= self.layout then self.rects = nil end
		self.layout, self.lettered, self.boost, self.stamp = layout, lettered, boost, layout.stamp
		self.numBoost, self.numFlags = nBoost, nFlags
		-- A bar's numbers get their font where they're hung, sized to the bar's room (Plate:Lettered).
		for id, def in pairs(layout.texts) do
			if id ~= "health" and id ~= "power" and texts[id] then
				local font = Font(def.font, def.size, nil, id ~= "name" and numCap or nil)
				if id == "name" then P.Letter(texts[id], font) else texts[id]:SetFontObject(font) end
			end
		end
		if texts.name then texts.name.shyBand = nil end
		wipe(self.memory)   -- texts were truncated to the old room
		if self.role then self.role:Hide() end   -- seated and shown again by UpdateRole
	end
	-- A unit frame style may give a layout other marks.
	if layout.marks ~= self.wantsFor then
		self.wantsFor = layout.marks
		wipe(self.wants)
		for _, mark in ipairs(layout.marks) do self.wants[mark.id] = true end
	end
	-- Plate:Flow reads these.
	self.nameSize, self.healthSize = layout.texts.name.size, layout.texts.health.size
	-- A party cell's width follows the plates under it. A lone frame uses its box's width (Place's Fit).
	local size, fitted = (L.Size(self.kind)), self.owner:GetWidth()
	self.width = (fitted > 0 and math.abs(fitted - size) < 1) and fitted or size
	local trim = self:PetTrim()
	self.trim, self.trimmed = trim, trim ~= nil
	self.pad = self:Pad(layout)
	local on, give, mirrored, inset, ring = false, 0, false, 0, 0
	if ns.Portrait then on, give, mirrored, inset, ring = ns.Portrait.Room(self) end
	local rects = L.Bars(layout, self.width, self:Present(), trim, give, mirrored, inset, ring, self.pad, self.rects)
	self.rects = rects
	-- With a look's frame the bars snap to whole pixels. With the game's art they go where the art has room for them.
	-- Pixels per unit are read here and cached for Plate:Flow, which calls no game API.
	local border, game = self:Worn("border")
	self.per = UI.Per(owner)
	if border ~= "game" then self:SnapBars(rects, self.per) end
	if self.combo then
		local l, r = 0, self.width
		if on then l, r = self:ComboSpan() end
		if l ~= self.comboL or r ~= self.comboR then
			self.comboL, self.comboR = l, r
			if self.riser then Seat(self.riser, true) end
		end
		self:LayCombo()   -- does nothing unless the width or border changed
	end
	self:Origin(nil)
	if border == "game" then
		local art, k = self:GameScale()
		self:Origin(art, k)
		for _, id in ipairs(BAR_IDS) do
			local rect, at = rects[id], art[id]
			if rect and at then
				rect[1], rect[2], rect[3], rect[4], rect.clear = (at[1] - art.at[1]) * k, (at.y - art.at[2]) * k, at[2] * k, at.h * k, 0
				local s, show = at.show, rect.window or {}
				rect.window = show
				if s then
					show[1], show[2], show[3], show[4] = s[1] * k, s[2] * k, s[3] * k, s[4] * k
					rect.show = show
				end
			end
		end
		local n, band = art.plaque or art.name, self.artBand or {}
		self.artBand = band
		band.x, band.w, band.y, band.h, band.v = (n.x - art.at[1]) * k, n.w * k, (n.y - art.at[2]) * k, n.h * k, nil
		band.font, band.inset = L.GAME_NAME * k, art.plaque and L.BAND_INSET * k or 0
		band.justify = n.justify
		rects.band = band
	end
	self:LayBars()
	self:HangWords(mirrored)
	if ns.Portrait then ns.Portrait.Arrange(self, on, mirrored) end
	self:DressGame(border, game)
	if ns.Rest then ns.Rest.Seat(self) end
	self:LaySignals()
	self.markBits = nil   -- makes ArrangeMarks lay out again
	self:ArrangeMarks()
end

-- Snaps bars to whole screen pixels with even gaps. Any overflow comes off the health bar. `per` nil skips it.
function Plate:SnapBars(rects, per)
	if not per then return end
	local order = self.layout.bars
	local foot, was, limit
	for _, bar in ipairs(order) do
		local rect = rects[bar.id]
		if rect then
			local top = UI.Pixels(rect[2], per)
			if foot then top = foot + UI.Pixels(rect[2] - was, per, 1) end
			local tall = UI.Pixels(rect[4], per, 1)
			local left, right = UI.Pixels(rect[1], per), UI.Pixels(rect[1] + rect[3], per)
			was, limit, foot = rect[2] + rect[4], UI.Pixels(rect[2] + rect[4], per), top + tall
			rect[1], rect[2], rect[3], rect[4] = left / per, top / per, math.max(1, right - left) / per, tall / per
		end
	end
	local health = rects.health
	local over = foot and foot - limit or 0
	if over > 0 and health and health[4] * per - over >= 1 then
		health[4] = health[4] - over / per
		for _, bar in ipairs(order) do
			local rect = rects[bar.id]
			if rect and rect ~= health then rect[2] = rect[2] - over / per end
		end
	end
	if rects.band and health then rects.band.x, rects.band.w = health[1], health[3] end
end

-- Fonts a bar's numbers at the largest size its window fits (Ink.Fit). Returns the ink metrics (Theme.InkIn).
function Plate:Lettered(id, rect)
	local layout = self.layout
	local want = math.max(Ink.LEAST, layout.texts[id].size + P.NumberBoost())
	local cap = layout.cell and (layout.texts.name.size + 1) or nil
	if cap and want > cap then want = cap end
	local says = L.NUMBERS
	local file, flags = says.file or Ink.File("value"), P.NumberFlags()
	-- A group's cell fills with the class color, and red reads on few of them. A bold edge puts it on black everywhere.
	if layout.first and flags == "OUTLINE" and not self.rects.band then flags = "THICKOUTLINE" end
	-- Scale from the pixels per unit read at layout, so no game call here.
	local per = self.per
	local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
	local show = rect.show
	local room = (rect[4] - (show and show[2] + show[4] or 0)) * (layout.short and 1 or says.room)
	local lead, trail, under, tall = Ink.Of(file, want, flags, scale)
	local size, fits = Ink.Fit(want, tall, flags, room, per)
	-- Too low for the outline at any size: a thin one stays, since pale figures don't read on a bright bar. It reaches a
	-- pixel into the dark line around the bar.
	if not fits and flags ~= "" then flags = "OUTLINE" end
	if size ~= want or not fits then lead, trail, under, tall = Ink.Of(file, size, flags, scale) end
	local health = id == "health"
	if health then self.healthPoints, self.healthUnder = size, under end   -- for the DoT check mark beside it (Dots.lua)
	local kept = health and "healthFont" or "powerFont"
	local font = says.file and UI.NameFont(size, flags, { roman = says.file, russian = says.file }, says.file) or UI.NameFont(size, flags)
	if self[kept] ~= font then
		self[kept] = font
		local segs, split = self.healthSegs, self.healthSplit
		if not health then segs, split = self.powerSegs, self.powerSplit end
		if segs then
			for _, seg in ipairs(segs) do seg:SetFontObject(font) end
		elseif self.texts[id] then
			self.texts[id]:SetFontObject(font)
		end
		if split then split:SetFontObject(font) end
	end
	return lead, trail, under, tall
end

-- Places the bars and sizes the incoming heals and shield. Skips unchanged places and sizes.
function Plate:LayBars()
	local rects = self.rects
	for id, bar in pairs(self.bars) do
		local rect = rects[id]
		local on = rect ~= nil
		if bar.shyOn ~= on then
			bar.shyOn = on
			bar:SetShown(on)
		end
		if rect then
			self:PinAt(bar, "TOPLEFT", rect[1], -rect[2])
			Sized(bar, rect[3], rect[4])
		end
	end
	for _, heal in ipairs(self.heals) do self:SizeHeal(heal, rects.health) end
	self:SizeShield()
	self:Fitted()
end

-- Hook for anything else that matches the health bar's width (Hots.lua, Dots.lua).
function Plate:Fitted()
end

-- Resolves T.db.barAlign ("look", "right", "center", "left", "outer", "inner", "split") into the primary side and
-- whether a secondary split string sits at the opposite end. Group cells with names on the bar stay right-aligned.
local function ResolveAlign(layout, mirrored)
	if layout.short then return "right", false end
	local pick = ns.T.db.barAlign or "right"
	if pick == "look" then pick = L.NUMBERS.align end
	if pick == "split" then return mirrored and "left" or "right", true end
	if pick == "outer" then return mirrored and "left" or "right", false end
	if pick == "inner" then return mirrored and "right" or "left", false end
	if pick == "left" or pick == "center" then return pick, false end
	return "right", false
end

local function Justify(fs, way)
	if fs.shyJustify == way then return end
	fs.shyJustify = way
	fs:SetJustifyH(way)
end

local function AnchorSegs(segs, bar, side, leftInset, rightInset, lift)
	local was = segs.way
	if was and was ~= side then
		for i = 1, #segs do Hung(segs[i], side) end
	end
	segs.way = side
	if side == "left" then
		Justify(segs[1], "LEFT")
		Pin(segs[1], "LEFT", bar, "LEFT", leftInset, lift)
		for i = 2, #segs do
			Justify(segs[i], "LEFT")
			Pin(segs[i], "LEFT", segs[i - 1], "RIGHT", 0, 0)
		end
	elseif side == "center" then
		Justify(segs[1], "CENTER")
		Pin(segs[1], "CENTER", bar, "CENTER", (leftInset - rightInset) / 2, lift)
		for i = 2, #segs do
			Justify(segs[i], "RIGHT")
			Pin(segs[i], "RIGHT", segs[i - 1], "LEFT", 0, 0)
		end
	else
		if was and was ~= "right" then Justify(segs[1], "RIGHT") end
		Pin(segs[1], "RIGHT", bar, "RIGHT", -rightInset, lift)
		for i = 2, #segs do
			if was and was ~= "right" then Justify(segs[i], "RIGHT") end
			Pin(segs[i], "RIGHT", segs[i - 1], "LEFT", 0, 0)
		end
	end
end

local function AnchorSingle(fs, bar, side, leftInset, rightInset, lift)
	local was = fs.shyWay
	if was and was ~= side then Hung(fs, side) else fs.shyWay = side end
	if side == "left" then
		Justify(fs, "LEFT")
		Pin(fs, "LEFT", bar, "LEFT", leftInset, lift)
	elseif side == "center" then
		Justify(fs, "CENTER")
		Pin(fs, "CENTER", bar, "CENTER", (leftInset - rightInset) / 2, lift)
	else
		if was and was ~= "right" then Justify(fs, "RIGHT") end
		Pin(fs, "RIGHT", bar, "RIGHT", -rightInset, lift)
	end
end

-- Extra segments on the power bar, built only if a secret multi-part power mode ever asks for them.
function Plate:EnsurePowerSegs()
	if self.powerSegs then return self.powerSegs end
	local def = self.layout.texts.power
	if not (def and self.texts.power and self.bars.power) then return nil end
	local segs = { self.texts.power }
	local numCap = self.layout.cell and (self.layout.texts.name.size + 1) or nil
	local font = self.powerFont   -- sized to the bar's room by Plate:Lettered
	for i = 2, Texts.SEGMENTS do
		segs[i] = NewText(self.overlay, def, numCap)
		if font then segs[i]:SetFontObject(font) end
	end
	self.powerSegs = segs
	segs.way = self.texts.power.shyWay
	AnchorSegs(segs, self.bars.power, self.powerSide or "right", self:Seated("power", L.Mirrored(self.kind)))
	return segs
end

-- Returns how far above the health bar's middle the name is, and the missing health if it's on a second line (else nil).
-- A raid cell's lines are measured from the bar's top (L.RaidCell).
function Plate:Lifts()
	local layout, health = self.layout, self.rects and self.rects.health
	local folds = layout.folds
	if folds and health and not self.rects.band and health[3] < folds[1] and health[4] >= folds[2] then
		local caps, figures = L.Capitals(layout.texts.name.size), layout.texts.health.size * L.RAID.cap
		local gap = math.min(L.RAID.apart, (health[4] - caps - figures) / 3)
		return (figures + gap) / 2, -(caps + gap) / 2
	end
	if not (layout.line and health) then return layout.lift or 0, nil end
	local middle = health[4] / 2
	return middle - layout.line, layout.second and middle - layout.second or nil
end

-- Returns a bar's number insets and rise (Ink.Ends, Ink.Rise). `ringRight`: a ring covers the bar's right end.
function Plate:Seated(id, ringRight)
	local rect = self.rects and self.rects[id]
	local clear = rect and rect.clear or 0
	local clearL, clearR = ringRight and 0 or clear, ringRight and clear or 0
	if not (rect and self.layout.texts[id]) then return L.TEXT_INSET + clearL, L.TEXT_INSET + clearR, 0 end
	local per, from = self.per, self.useOrigin and self.originY or 0
	local lead, trail, under, tall = self:Lettered(id, rect)
	local left, right = Ink.Ends(rect, clearL, clearR, lead, trail, per)
	local lift, second = 0, nil
	if id == "health" then lift, second = self:Lifts() end
	if second then right = right + (self.layout.clear or 0) end
	return left, right, Ink.Rise(rect, from, second or lift, under, tall, per)
end

function Plate:EnsureSplit(which, mirrored)
	local isHealth = which == "health"
	local field = isHealth and "healthSplit" or "powerSplit"
	local fs = self[field]
	if not fs then
		local def = self.layout.texts[which]
		if not def then return nil end
		fs = NewText(isHealth and self.said or self.overlay, def)
		self[field] = fs
		local font = self.powerFont   -- sized to the bar's room by Plate:Lettered
		if isHealth then font = self.healthFont end
		if font then fs:SetFontObject(font) end
	end
	local bar = self.bars[which]
	local side = (isHealth and self.healthSide or self.powerSide) == "left" and "right" or "left"
	AnchorSingle(fs, bar, side, self:Seated(which, mirrored))
	fs:Show()
	return fs
end

-- Hangs the words from the bars so they follow them, clear of a ring over a bar's end (`clear`). Numbers sit by
-- their ink on whole pixels (Plate:Seated), as do strings made later (Plate:EnsureSplit, Plate:EnsurePowerSegs).
function Plate:HangWords(mirrored)
	local layout, rects, bars, texts = self.layout, self.rects, self.bars, self.texts
	local segs = self.healthSegs
	local health, power = rects.health, rects.power
	local healthClear, powerClear = health.clear, power and power.clear or 0
	local lift, second = self:Lifts()
	local frameMirrored = L.Mirrored(self.kind)
	self.clearL = mirrored and 0 or healthClear
	self.hungLift, self.hungSecond, self.hungClear, self.hungPower = lift, second, healthClear, powerClear
	local side, split = ResolveAlign(layout, frameMirrored)
	self.healthSide, self.powerSide, self.splitOn = side, side, split

	local left, right, rise = self:Seated("health", mirrored)
	self.healthRight, self.healthRise = right, rise   -- for the DoT check mark at the bar's right end (Dots.lua)
	AnchorSegs(segs, bars.health, side, left, right, rise)
	if split then
		self:EnsureSplit("health", mirrored)
	elseif self.healthSplit then
		self.healthSplit:SetText("")
		self.healthSplit:Hide()
	end
	self:ArrangeName()

	for id, text in pairs(texts) do
		local seen = layout.texts[id] ~= nil
		if text.shySeen ~= seen then
			text.shySeen = seen
			text:SetAlpha(seen and 1 or 0)
		end
	end
	local pLeft, pRight, pRise = L.TEXT_INSET + (mirrored and 0 or powerClear), L.TEXT_INSET + (mirrored and powerClear or 0), 0
	if power and texts.power then pLeft, pRight, pRise = self:Seated("power", mirrored) end
	if texts.power and bars.power then
		if self.powerSegs then
			AnchorSegs(self.powerSegs, bars.power, side, pLeft, pRight, pRise)
		else
			AnchorSingle(texts.power, bars.power, side, pLeft, pRight, pRise)
		end
		if split and not layout.powerLine then
			self:EnsureSplit("power", mirrored)
		elseif self.powerSplit then
			self.powerSplit:SetText("")
			self.powerSplit:Hide()
		end
	end
	if texts.class and bars.power then
		-- The game's art has no class line, as in the game's frame.
		local classShown = not rects.band and layout.texts.class ~= nil
		texts.class:SetAlpha(classShown and 1 or 0)
		if classShown then
			Hung(texts.class, side == "left" and "right" or "left")
			if side == "left" then
				Pin(texts.class, "LEFT", texts.power, "RIGHT", L.TEXT_SPACING, 0)
				Pin(texts.class, "RIGHT", bars.power, "RIGHT", -pRight, 0)
			else
				Pin(texts.class, "LEFT", bars.power, "LEFT", pLeft, 0)
				Pin(texts.class, "RIGHT", texts.power, "LEFT", -L.TEXT_SPACING, 0)
			end
		end
	end
	if texts.druid and bars.power then
		-- On the power row: the druid mana bar is too thin for text. Keeps clear of the power readout in any alignment.
		texts.druid:SetShown(rects.druid ~= nil)
		local druidSide = "center"
		if side == "center" then
			druidSide = "left"
		elseif side == "left" and not split then
			druidSide = "right"
		end
		AnchorSingle(texts.druid, bars.power, druidSide, pLeft, pRight, pRise)
	end
end

-- A size change and nothing else, as when a handle sizes the party or raid. Rects are reworked in place. Words and
-- marks follow by their anchors. Nothing is made or read from the game. Plate:Arrange lays it whole once settled.
function Plate:Flow()
	local layout = self.layout
	if not self.rects or layout ~= L.Of(self.kind) or self.useOrigin then return self:Relay() end
	local words = layout.texts
	if words.name.size ~= self.nameSize or words.health.size ~= self.healthSize then return self:Relay() end
	self.width = (L.Size(self.kind))
	local on, give, mirrored, inset, ring = false, 0, false, 0, 0
	if ns.Portrait then on, give, mirrored, inset, ring = ns.Portrait.Room(self) end
	local rects = L.Bars(layout, self.width, self.present, self.trim, give, mirrored, inset, ring, self.pad, self.rects)
	self:SnapBars(rects, self.per)
	self:LayBars()
	-- The words' pixel seat is found again once the size settles (Plate:Arrange).
	local lift, second = self:Lifts()
	if lift ~= self.hungLift or second ~= self.hungSecond or rects.health.clear ~= self.hungClear
		or (rects.power and rects.power.clear or 0) ~= self.hungPower then
		self:HangWords(mirrored)
	elseif layout.first then
		self:FitCell()
	end
	if ns.Portrait then ns.Portrait.Flow(self, on, mirrored) end
	if self.alarm and self.alarm.on then self:SpanAlarm() end
end

function Plate:Relay()
	self:Arrange()
	self:Update()
	if self.sample then self:Sample(self.sample) end
end

-- Mirrors a texture or mask left for right. Set it before the atlas, which keeps it, as NineSlice does.
function P.Turn(t, flip)
	if flip then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
end

-- The game's art is at the frame's level, under the bars and the portrait picture.
function Plate:DressGame(border, game)
	self.house:SetAlpha(border == "theme" and 1 or 0)
	local framed = border == "game"
	if framed then
		local atlas = L.GAME_FRAME:format(L.Atlas(game))
		local width, height = L.AtlasSize(atlas)
		if width then
			local art, k, rows = self:GameScale()
			local t = self.gameArt
			if not t then
				local holder = CreateFrame("Frame", nil, self.owner)
				holder:SetAllPoints()
				holder:SetFrameLevel(self.owner:GetFrameLevel())
				t = holder:CreateTexture(nil, "ARTWORK")
				self.gameArt, self.gameHolder = t, holder
			end
			P.Turn(t, art.flip)
			L.SetAtlas(t, atlas, art.flip)
			t:SetSize(width * k, height * k)
			if UI.ForeverTint then UI.ForeverTint(t) end
			-- Snapped as the game snaps its art. Round art (yours, your target's) is unsnapped, as its file sets it.
			if art.round then
				t:SetSnapToPixelGrid(false)
				t:SetTexelSnappingBias(0)
			end
			t:ClearAllPoints()
			self:At(t, "CENTER", (art.frame[1] / 2 - art.at[1]) * k, -(art.frame[2] / 2 - art.at[2]) * k)
		else
			framed = false
		end
	end
	if self.gameArt then self.gameArt:SetShown(framed) end
	local def = framed and self:GameScale()
	if def and (def.level or def.pvp) and UnitFrameUtil and UnitFrameUtil.UpdateUnitPvPIndicator then
		if not self.gamePvp then self.gamePvp = self.gameHolder:CreateTexture(nil, "OVERLAY", nil, 2) end
		self.gamePvpAt = def
	elseif self.gamePvp then
		self.gamePvpAt = nil
		self.gamePvp:Hide()
	end
	-- The sign over someone who is offline, where the art's frame has it (`gone`: file, left, top, size).
	local gone = def and def.gone
	if gone then
		local _, k = self:GameScale()
		if not self.gameGone then
			self.gameGone = self.overlay:CreateTexture(nil, "OVERLAY", nil, 3)
			self.gameGone:Hide()
		end
		local t = self.gameGone
		t:SetTexture(gone[1])
		t:SetSize(gone[4] * k, gone[4] * k)
		t:ClearAllPoints()
		self:At(t, "TOPLEFT", (gone[2] - def.at[1]) * k, -(gone[3] - def.at[2]) * k)
	end
	self.gameGoneOn = gone and true or false
	local bandW, bandH
	if def and def.band then bandW, bandH = L.AtlasSize(L.GAME_BAND.atlas) end
	if bandW then
		local _, k = self:GameScale()
		if not self.gameBand then self.gameBand = self.gameHolder:CreateTexture(nil, "BACKGROUND") end
		local band = self.gameBand
		P.Turn(band, def.flip)
		L.SetAtlas(band, L.GAME_BAND.atlas, def.flip)
		band:SetSize(bandW * k, bandH * k)
		band:ClearAllPoints()
		local top = -(L.GAME_BAND.top - def.at[2]) * k
		if def.flip then
			self:At(band, "TOPLEFT", (L.GAME_BAND.right - def.at[1]) * k, top)
		else
			self:At(band, "TOPRIGHT", (def.frame[1] - L.GAME_BAND.right - def.at[1]) * k, top)
		end
		band:Show()
	elseif self.gameBand then
		self.gameBand:Hide()
	end
	-- The dark behind the name and the bars, where the style's frame has it.
	local ground = def and def.ground
	if ground then
		local _, k = self:GameScale()
		if not self.gameGround then self.gameGround = self.gameHolder:CreateTexture(nil, "BACKGROUND", nil, -1) end
		local t = self.gameGround
		t:SetColorTexture(0, 0, 0, ground[5] or 0.5)
		t:SetSize(ground[3] * k, ground[4] * k)
		t:ClearAllPoints()
		self:At(t, "TOPLEFT", (ground[1] - def.at[1]) * k, -(ground[2] - def.at[2]) * k)
		t:Show()
	elseif self.gameGround then
		self.gameGround:Hide()
	end
	-- Art over the portrait's foot, where the style's frame has it.
	local corner = def and def.corner
	local cornerW, cornerH
	if corner then cornerW, cornerH = L.AtlasSize(corner[1]) end
	if cornerW then
		local _, k = self:GameScale()
		if not self.gameCorner then self.gameCorner = self.gameHolder:CreateTexture(nil, "OVERLAY", nil, 1) end
		local t = self.gameCorner
		P.Turn(t, def.flip)
		L.SetAtlas(t, corner[1], def.flip)
		if UI.ForeverTint then UI.ForeverTint(t) end
		t:SetSize(cornerW * k, cornerH * k)
		t:ClearAllPoints()
		self:At(t, corner.right and "TOPRIGHT" or "TOPLEFT", (corner[2] - def.at[1]) * k, -(corner[3] - def.at[2]) * k)
		t:Show()
	elseif self.gameCorner then
		self.gameCorner:Hide()
	end
	-- Each bar is clipped to its window by the game's mask. Without it, the bar would cover the art's lines.
	local art, k = nil, 1
	if framed then art, k = self:GameScale() end
	self.gameDef, self.gameK = art, k   -- Portrait.Framed reads them
	for _, id in ipairs(BAR_IDS) do
		local bar = self.bars[id]
		if bar then self:MaskBar(bar, art and art[id], k, art and art.flip) end
	end
	local was = self.gameFramed
	self.gameFramed = framed
	if self.cost then self.cost:SetShown(not framed) end   -- (the game's art has no room for the mark)
	if was ~= framed and self.unit then self:UpdateName() end   -- the game's art writes names as the game does
	if ns.Portrait then ns.Portrait.Framed(self) end
	if ns.Glow then ns.Glow.Dress(self, framed, art, k) end
	self:DressFill()
	self.ranked = false   -- the frame's art was set again above
	self:UpdateRank()
end

-- The dragon around an elite's, rare's or boss's portrait, where a unit frame style has them (`ranks` in L.GAME_ART).
function Plate:UpdateRank()
	local def = self.gameFramed and self.gameDef or nil
	local ranks = def and def.ranks
	local unit = self.unit
	local at = ranks and unit and UnitExists(unit) and ranks[UI.UnitRank(unit) or false] or nil
	if self.ranked == at then return end
	local was = self.ranked
	self.ranked = at
	local t = self.gameRank
	if ranks then
		local k = self.gameK
		-- The frame's default art, or the rank's.
		if (at and at.frame) or (was and was.frame) then
			local atlas = L.GAME_FRAME:format(at and at.frame or L.Atlas(L.GAME_FRAMES[self.kind]))
			local width, height = L.AtlasSize(atlas)
			if width then
				L.SetAtlas(self.gameArt, atlas)
				self.gameArt:SetSize(width * k, height * k)
			end
		end
		local width, height
		if at then width, height = L.AtlasSize(at.atlas) end
		if width then
			if not t then
				t = self.gameHolder:CreateTexture(nil, "ARTWORK", nil, 2)
				self.gameRank = t
			end
			L.SetAtlas(t, at.atlas)
			t:SetSize(width * k, height * k)
			t:ClearAllPoints()
			self:At(t, "TOPRIGHT", (def.frame[1] + at.right - def.at[1]) * k, (at.top + def.at[2]) * k)
			t:Show()
			return
		end
	end
	if t then t:Hide() end
end

-- Turns pixel snapping off for a texture or a mask, or back on as it was made.
local function Loose(t, on)
	if (t.shyBias ~= nil) == (on == true) then return end
	local bias = 0
	if on then t.shyBias = t:GetTexelSnappingBias() else bias, t.shyBias = t.shyBias, nil end
	t:SetSnapToPixelGrid(not on)
	t:SetTexelSnappingBias(bias)
end

-- Clips a bar with the game's mask, or removes it (`at` nil). `k`: our units per game unit.
-- On mirrored art the mask isn't mirrored, because a mirrored mask cut the whole bar away in game. A rectangle
-- window gets a plain rectangle at the mirrored spot. Else the game's mask is as far in from the right end.
function Plate:MaskBar(bar, at, k, flip)
	local def = at and at.mask
	local width, height, file
	if def then width, height, file = L.AtlasSize(def[1]) end
	local mask = bar.gameMask
	if width then
		if not mask then
			mask = bar:CreateMaskTexture()
			bar.gameMask = mask
		end
		local w, window = def.w or width, def.window
		Loose(mask, def.loose == true)
		mask:ClearAllPoints()
		if flip and window then
			-- Mirrored rectangle window: use a plain rectangle. The game's file there cut the health bar short in game.
			Shy.Load.Unmask(mask)
			mask:SetTexture(SOLID, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetTexCoord(0, 1, 0, 1)
			mask:SetSize((window[2] - window[1]) * k, (window[4] - window[3]) * k)
			mask:SetPoint("TOPLEFT", bar, "TOPLEFT", (at[2] - def[2] - window[2]) * k, (def[3] - window[3]) * k)
		else
			-- As the game makes masks: CLAMPTOBLACKADDITIVE with the file, then the atlas.
			-- L.SetAtlas sets a style's file, once it is loaded.
			if not L.OwnArt(def[1]) then mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") end
			L.SetAtlas(mask, def[1], false, "CLAMPTOBLACKADDITIVE")
			mask:SetSize(w * k, (def.h or height) * k)
			mask:SetPoint("TOPLEFT", bar, "TOPLEFT", (flip and at[2] - def[2] - w or def[2]) * k, def[3] * k)
		end
		if not bar.masked then
			bar.masked = true
			bar.fill:AddMaskTexture(mask)
			bar.trough:AddMaskTexture(mask)
			for _, t in ipairs(bar.over or {}) do t:AddMaskTexture(mask) end
		end
	elseif mask and bar.masked then
		bar.masked = false
		Shy.Load.Unmask(mask)
		bar.fill:RemoveMaskTexture(mask)
		bar.trough:RemoveMaskTexture(mask)
		for _, t in ipairs(bar.over or {}) do t:RemoveMaskTexture(mask) end
	end
end

-- Textures over a bar share its mask, as the game's heal prediction does, so they never cover the art's lines.
function P.Over(bar, ...)
	local list = bar.over or {}
	bar.over = list
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		list[#list + 1] = t
		if bar.masked then t:AddMaskTexture(bar.gameMask) end
	end
end

-- Uses a unit frame style's art as a bar's fill. A status bar can't show part of a file, so the bar's real fill is
-- made transparent, and the art is drawn over the whole bar inside a frame clipped to that fill. This works with secret
-- values, since Lua never reads them. The 8th value of the art's entry is an optional tint.
function Plate:FillOwn(bar, atlas, flip)
	local own = bar.own
	if not own then
		local clip = CreateFrame("Frame", nil, bar)
		clip:SetFrameLevel(bar:GetFrameLevel())
		clip:SetClipsChildren(true)
		own = clip:CreateTexture(nil, "ARTWORK")
		own:SetAllPoints(bar)
		own.clip = clip
		bar.own = own
		P.Over(bar, own)   -- cut by the bar's mask, as its fill is
	end
	bar:SetStatusBarTexture(SOLID)
	bar.fill = bar:GetStatusBarTexture()
	bar.fill:SetHorizTile(false)
	bar.fill:SetAlpha(0)
	own.clip:ClearAllPoints()
	own.clip:SetAllPoints(bar.fill)
	L.SetAtlas(own, atlas, flip)
	local tint = Theme.StyleArt("frames", atlas)[8]
	bar.tint = tint
	if tint then own:SetVertexColor(tint[1], tint[2], tint[3]) else own:SetVertexColor(1, 1, 1) end
	own.clip:Show()
	bar.owned = true
end

-- Undoes Plate:FillOwn.
function P.Disown(bar)
	if not bar.owned then return end
	bar.owned = false
	bar.own.clip:Hide()
	bar:GetStatusBarTexture():SetAlpha(1)
end

-- Sets a bar's fill. If a style's fill isn't loaded yet, the bar gets the game's fill and `bar.late` is set, and
-- Plate:Refill sets the right one later.
function Plate:FillWith(bar, atlas)
	if bar.atlas == atlas then return end
	local own = Theme.StyleArt("frames", atlas)
	if own then
		local refill = self.refill
		if not refill then
			refill = function() self:Refill() end
			self.refill = refill
		end
		if Shy.Load.Art(own[1], nil, refill) then
			bar.atlas, bar.late, bar.shyR = atlas, nil, nil
			local art = self.gameDef
			return self:FillOwn(bar, atlas, art and art.flip)
		end
		if bar.late == atlas then return end
		bar.late = atlas
	else
		bar.atlas, bar.late = atlas, nil
	end
	bar.shyR = nil
	P.Disown(bar)
	bar:SetStatusBarTexture(atlas)
	bar.fill = bar:GetStatusBarTexture()
	bar.fill:SetHorizTile(false)
	local art = self.gameDef
	Loose(bar.fill, art ~= nil and art.round == true)   -- the client does it on your frame and your target's
end

-- Runs when a fill's file has loaded. Sets the fill again on the bars that waited for it.
function Plate:Refill()
	local waited = false
	for _, id in ipairs(BAR_IDS) do
		local bar = self.bars[id]
		if bar and bar.late then
			bar.late, waited = nil, true
		end
	end
	if not waited then return end
	self.gameFill = nil
	self:DressFill()
end

function Plate:DressFill()
	local fill, game = self:Worn("fill")
	local want = fill == "game" and game or false
	if self.gameFill == want then return end
	self.gameFill = want
	for _, id in ipairs(BAR_IDS) do
		local bar = self.bars[id]
		if bar then
			bar.atlas, bar.late, bar.shyR = nil, nil, nil
			P.Disown(bar)
			-- The game's bars have no track. The art's window shows behind what's missing.
			bar.trough:SetShown(not want)
			if want then
				Skin.Unhatch(bar)
				if id == "health" then self:FillWith(bar, L.GAME_FILL:format(L.Atlas(want), "Health")) end
			else
				Skin.HatchBar(bar)
				bar.fill = bar:GetStatusBarTexture()
				Loose(bar.fill, false)
				if id == "power" and not self.layout.powerLine then UI.Tint(bar.fill, Theme.Accent) end
			end
		end
	end
	if self.toned then self.toned[1] = nil end   -- a new fill needs its color set again
	if self.unit and UnitExists(self.unit) then
		self:UpdateTone()
		self:UpdatePower()
	end
end

local ON_COMBO = { raidTarget = L.COMBO.rise }   -- lifts the raid mark onto the combo riser
local MARK_BITS = { raidTarget = 1, leader = 2, masterLooter = 4, readyCheck = 8, voice = 16 }
-- Angles on a round portrait's ring (Portrait.Spot), mirroring the level circle at its foot.
local ON_RING = { leader = 135, raidTarget = 90, masterLooter = 45 }
local NO_RING = {}
-- A location's point and its share across and down the frame. Ring marks go by the top left, as the ring does.
local CORNER = {
	edge_top = { "TOP", 0.5, 0 }, edge_top_left = { "TOPLEFT", 0, 0 }, edge_top_right = { "TOPRIGHT", 1, 0 },
	edge_bottom = { "BOTTOM", 0.5, 1 }, edge_bottom_left = { "BOTTOMLEFT", 0, 1 }, edge_bottom_right = { "BOTTOMRIGHT", 1, 1 },
	edge_right = { "RIGHT", 1, 0.5 }, center = { "CENTER", 0.5, 0.5 }, ring = { "TOPLEFT", 0, 0 },
}

-- Lays out only when the shown marks, the combo riser or the width changed.
function Plate:ArrangeMarks()
	local m, owner = self.marks, self.owner
	if not m.raidTarget then return end
	local combo = self.combo ~= nil and self.combo:IsShown()
	local bits = combo and 32 or 0
	for id, mark in pairs(m) do
		if mark:IsShown() then bits = bits + (MARK_BITS[id] or 64) end
	end
	if bits == self.markBits and self.width == self.markWidth then return end
	self.markBits, self.markWidth = bits, self.width
	local present = self.markPresent or {}
	self.markPresent = present
	wipe(present)
	for id, mark in pairs(m) do
		if mark:IsShown() then present[id] = mark.aspect or 1 end
	end
	local spots = L.Marks(self.layout, self.width, present, nil, combo and ON_COMBO or nil)
	-- On a round portrait these marks sit on its ring, as in the game's frames. The combo riser still lifts the raid mark.
	local spot = ns.Portrait and ns.Portrait.Spot
	for id, degrees in pairs(spot and ON_RING or NO_RING) do
		local at = spots[id]
		local x, y = nil, nil
		if at then x, y = spot(self, degrees, true) end
		if x then at[1], at[2], at.ring = x, y - (combo and ON_COMBO[id] or 0), true end
	end
	-- On a frame in the game's art, marks go by that art (L.MarkIn).
	local art, k
	if self.useOrigin then art, k = self:GameScale() end
	-- Each anchors to its nearest corner, so it keeps its place as the frame is sized.
	local width, height = self.width, self.layout.height
	for _, def in ipairs(self.layout.marks) do
		local at, mark = spots[def.id], m[def.id]
		local left, top, w, h
		if art and at and mark then left, top, w, h = L.MarkIn(art, def.id) end
		if left then
			mark:ClearAllPoints()
			self:At(mark, "TOPLEFT", (left - art.at[1]) * k, -(top - art.at[2]) * k)
			mark:SetSize(w * k, h * k)
		elseif at and mark then
			local corner = at.ring and CORNER.ring or CORNER[def.location]
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", owner, corner[1], at[1] - corner[2] * width, corner[3] * height - at[2])
			mark:SetSize(at[3], at[4])
		end
	end
end

-- UNIT_AURA is registered only where the class line can show a form (Plate:WatchAuras).
-- Power events are registered only on plates that have a power bar (POWER_EVENTS), using UNIT_POWER_UPDATE like
-- Blizzard's unit frames. UNIT_POWER_FREQUENT is registered only on the target, for your combo points.
local UNIT_EVENTS = {
	"UNIT_HEALTH", "UNIT_MAXHEALTH",
	"UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_FACTION", "UNIT_CONNECTION",
	"UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_FLAGS", "INCOMING_RESURRECT_CHANGED",
}
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local SIGNAL_EVENTS = { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_IN_RANGE_UPDATE" }
-- A raid cell's health text shows who is away.
local CELL_EVENTS = { "PLAYER_FLAGS_CHANGED" }
local WORLD_EVENTS = {
	"PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_PET", "GROUP_ROSTER_UPDATE",
	"PARTY_LEADER_CHANGED", "PARTY_LOOT_METHOD_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_LEVEL_CHANGED",
	"PLAYER_ROLES_ASSIGNED", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED",
	"VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
}
-- After these the unit may be someone else, so per-unit memory is cleared.
local NEW_UNIT = {
	PLAYER_ENTERING_WORLD = true, PLAYER_TARGET_CHANGED = true, PLAYER_FOCUS_CHANGED = true, UNIT_PET = true,
	GROUP_ROSTER_UPDATE = true,
}
-- A new target or focus only changes the frames that follow it. On the others only the target brackets change.
local FOLLOWS = {
	PLAYER_TARGET_CHANGED = { target = true, targettarget = true },
	PLAYER_FOCUS_CHANGED = { focus = true },
	UNIT_TARGET = { targettarget = true },   -- your target changed targets
	INSTANCE_ENCOUNTER_ENGAGE_UNIT = {},     -- the bosses, filled in below
}
for i = 1, L.BOSS.seats do FOLLOWS.INSTANCE_ENCOUNTER_ENGAGE_UNIT["boss" .. i] = true end

-- The plates whose name depends on the others in your group (`first` in the layout).
local named = setmetatable({}, { __mode = "k" })
function Units.SharedChanged()
	for plate in pairs(named) do
		if plate.unit and UnitExists(plate.unit) then plate:WriteName() end
	end
end

-- One listener for all plates. UNIT_PET goes only to its owner's plate and the pet's (`master`).
local world
local World = Shy.Clocked("frames: your group and target", function(_, event, arg1, arg2, arg3)
	if event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then P.Heard(arg1, arg2, arg3) end
	if event == "GROUP_ROSTER_UPDATE" and next(named) then Units.Recount() end
	local whose = event == "UNIT_PET" and not Secret(arg1) and arg1 or nil
	for i = 1, #plates do
		local plate = plates[i]
		if plate.awake and (not whose or plate.unit == whose or plate.master == whose) then
			plate:OnEvent(event, arg1, arg2, arg3)
		end
	end
	if event == "GROUP_ROSTER_UPDATE" then P.Agree() end   -- somebody whose name was too long may have left
end)

-- "targettarget" fires no unit events, so its frame polls health and power. UNIT_TARGET reports most changes.
local function Poll(self)
	local unit = self.unit
	if not (self.awake and unit and UnitExists(unit)) then return end
	-- With a secret GUID it redraws whole once, then only the numbers. UNIT_TARGET still reports a change.
	local guid = UnitGUID(unit)
	if Secret(guid) then guid = false end
	if guid ~= self.polledAs then
		self.polledAs = guid
		self:Update()
		return
	end
	self:UpdateHealth()
	self:UpdatePower()
end

-- `unit` nil means nobody, as for a raid cell the game hasn't assigned. It listens to nothing until set.
function Plate:SetUnit(unit, defer)
	self:Sleep()
	self.unit = unit
	self.guid, self.me = nil, nil
	if not unit then
		self.petUnit, self.master = nil, nil
		return
	end
	local seat = unit:match("^party(%d)$")
	self.petUnit = seat and "partypet" .. seat or nil
	self.master = unit == "pet" and "player" or nil
	if not world then
		world = CreateFrame("Frame")
		for _, event in ipairs(WORLD_EVENTS) do world:RegisterEvent(event) end
		world:SetScript("OnEvent", World)
		Shy.Entered(world)
	end
	local shown = self.owner:IsVisible()
	if Secret(shown) or shown then self:Wake() end
	if not defer then self:Update(true) end
end

function Plate:Wake()
	local unit = self.unit
	if self.awake or not unit then return end
	self.awake = true
	local events = self.events
	for _, event in ipairs(UNIT_EVENTS) do events:RegisterUnitEvent(event, unit) end
	if self.bars.power or self.bars.druid then
		for _, event in ipairs(POWER_EVENTS) do events:RegisterUnitEvent(event, unit) end
	end
	if self.layout.signals then
		for _, event in ipairs(SIGNAL_EVENTS) do events:RegisterUnitEvent(event, unit) end
	end
	if self.layout.cell then
		for _, event in ipairs(CELL_EVENTS) do events:RegisterUnitEvent(event, unit) end
	end
	if unit == "target" and self.combo then
		-- Combo points are the player's power, shown on the target.
		events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
		events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "target", "player")   -- a druid entering or leaving cat form
	end
	-- UNIT_TARGET on your target reports a new target's target at once.
	if unit == "targettarget" then
		events:RegisterUnitEvent("UNIT_TARGET", "target")
		local read = self.pollRead
		if not read then
			read = Shy.Clocked("frames: your target's target", function() Poll(self) end)
			self.pollRead = read
		end
		self.polledAs = nil
		self.poll = C_Timer.NewTicker(POLL, read)
	end
	self.aurasHeard = nil
	self:WatchAuras()
end

function Plate:Sleep()
	if self.hoveredBar then self:SetHoveredBar(nil) end
	if not self.awake then return end
	self.awake = nil
	self.aurasHeard = nil
	self.events:UnregisterAllEvents()
	if self.poll then
		self.poll:Cancel()
		self.poll = nil
	end
end

-- A druid's form is a buff shown in the class line, so UNIT_AURA is registered only for druids.
function Plate:WatchAuras()
	if not self.awake then return end
	local want = false
	if self.texts.class then
		local _, class = UnitClass(self.unit)
		want = not Secret(class) and class == "DRUID"   -- a secret class shows no form (Units.DruidForm)
	end
	if want == (self.aurasHeard == true) then return end
	self.aurasHeard = want
	if want then
		self.events:RegisterUnitEvent("UNIT_AURA", self.unit)
	else
		self.events:UnregisterEvent("UNIT_AURA")
	end
end

-- Called from OnShow after drawing, so the game's event for the same unit a moment later is skipped.
function Plate:Shown()
	local guid = self.unit and UnitGUID(self.unit)
	self.shownAt = GetTime()
	if Secret(guid) then self.shownAs = nil else self.shownAs = guid end
end

local HANDLERS = {
	UNIT_HEALTH = "UpdateHealth", UNIT_MAXHEALTH = "UpdateHealth", UNIT_CONNECTION = "UpdateHealth",
	UNIT_FLAGS = "UpdateHealth", INCOMING_RESURRECT_CHANGED = "UpdateHealth", PLAYER_FLAGS_CHANGED = "UpdateHealth",
	UNIT_HEAL_PREDICTION = "UpdateHeals", UNIT_ABSORB_AMOUNT_CHANGED = "UpdateShield",
	UNIT_THREAT_SITUATION_UPDATE = "UpdateEdge", UNIT_IN_RANGE_UPDATE = "UpdateReach",
	UNIT_POWER_UPDATE = "UpdatePower", UNIT_POWER_FREQUENT = "UpdatePower", UNIT_MAXPOWER = "UpdatePower",
	UNIT_NAME_UPDATE = "Renamed",
	UNIT_LEVEL = "UpdateClass", UNIT_CLASSIFICATION_CHANGED = "UpdateClass",
}

function Plate:OnEvent(event, arg1, arg2, arg3)
	local unit = self.unit
	if event == "READY_CHECK" or event == "READY_CHECK_CONFIRM" then
		self:ReadReady()
		if UnitExists(unit) then self:UpdateMarks() end
	elseif event == "READY_CHECK_FINISHED" then
		C_Timer.After(READY_LINGER, function()
			if not self.unit then return end
			self:ReadReady()
			if UnitExists(self.unit) then self:UpdateMarks() end
		end)
	elseif event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then
		-- The speaking state is stored once for all plates (World). A raid cell has no voice mark.
		if self.marks.voice and UnitExists(unit) then self:UpdateMarks() end
	elseif not UnitExists(unit) then
		-- The unit left, so the test party's member takes the seat again.
		if self.sample then self:Sample(self.sample) end
		return
	elseif event == "UNIT_POWER_FREQUENT" and arg1 == "player" and unit == "target" then
		-- Your energy or mana changes nothing on the target. Only combo points do.
		if Secret(arg2) or arg2 == "COMBO_POINTS" then self:UpdateMarks() end
	elseif FOLLOWS[event] then
		if FOLLOWS[event][unit] then
			-- The frame drew this unit on show during this same frame. Once is enough.
			local drawn = false
			if self.shownAt == GetTime() then
				local guid = UnitGUID(unit)
				drawn = not Secret(guid) and guid ~= nil and guid == self.shownAs
			end
			self.shownAt = nil
			if not drawn then self:Update(true) end
		elseif event == "PLAYER_TARGET_CHANGED" then
			self:UpdateBrackets()
		end
	elseif event == "RAID_TARGET_UPDATE" then
		self:UpdateMarks()
	elseif event == "PLAYER_LEVEL_CHANGED" then
		-- Level colors depend on your level. During PLAYER_LEVEL_UP the client still returns the old one.
		self:UpdateClass()
	elseif HANDLERS[event] then
		self[HANDLERS[event]](self)
		if event == "UNIT_CLASSIFICATION_CHANGED" then self:UpdateEdge() end
	elseif event == "UNIT_DISPLAYPOWER" then
		self:UpdateForm()
		self:UpdatePower()
		self:UpdateClass()
		if unit == "target" then self:UpdateMarks() end
	elseif event == "UNIT_FACTION" then
		self:Update()   -- friend or foe changed: colors, health text format
	elseif event == "UNIT_AURA" then
		self:Soon()
	elseif event == "GROUP_ROSTER_UPDATE" and self:Same() then
		-- The roster changes often. A cell holding the same unit reads only what the roster can change.
		self:UpdateRole()
		if not self.layout.cell then self:UpdateName() end
		self:UpdateMarks()
		if self.petUnit and (self:PetTrim() ~= nil) ~= (self.trimmed == true) then self:Arrange() end
		if (self.layout.short or self.layout.cell) and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	else
		self:Update(NEW_UNIT[event])
	end
end

-- Whether the cell holds who it last drew. Always false for a secret GUID.
function Plate:Same()
	local guid = UnitGUID(self.unit)
	return not Secret(guid) and guid ~= nil and guid == self.guid
end

-- UNIT_AURA fires in bursts, so the class line is read once on the next frame. The callback is made once per plate
-- because combat brings a burst every frame.
function Plate:Soon()
	if self.soon or not self.texts.class then return end
	self.soon = true
	local read = self.soonRead
	if not read then
		read = Shy.Clocked("frames: a druid's form", function()
			self.soon = nil
			if UnitExists(self.unit) then self:UpdateClass() end
		end)
		self.soonRead = read
	end
	C_Timer.After(0, read)
end

function Plate:Update(newUnit)
	local unit = self.unit
	if not unit or not UnitExists(unit) then return end
	if newUnit then
		wipe(self.memory)
		self:WatchAuras()
		self:ReadReady()
		if self.combo then self.combo.points = nil end   -- so points already on a new target don't flash
		if self.portrait and ns.Portrait then ns.Portrait.Draw(self) end
		-- For a raid cell, also whether it's you. You're never out of your own range.
		local guid = UnitGUID(unit)
		self.guid = not Secret(guid) and guid or nil
		if self.layout.cell then
			local me = UnitIsUnit(unit, "player")
			self.me = not Secret(me) and me == true
		end
		local frames = ns.Frames
		if frames and frames.hovered == self.owner and frames.hovered:IsMouseOver() then frames.SyncHover() end
	end
	self:UpdateForm()
	-- A pet's bar takes the end of its owner's health bar, or gives it back.
	if self.petUnit and (self:PetTrim() ~= nil) ~= (self.trimmed == true) then self:Arrange() end
	-- A group member's power line depends on who they are (Plate:Earned).
	if self.layout.short and self.bars.power and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	self:UpdateRole()
	self:UpdateName()
	self:UpdateHealth()
	self:UpdatePower()
	self:UpdateClass()
	self:UpdateEdge()
	self:UpdateReach()
	self:UpdateMarks()
end

-- A name in a band is written whole, in a smaller font if it's long (Plate:FitName). One that doesn't fit at the smallest
-- size is shortened, except on a frame in the game's art, where its box cuts it as in the game. A group's cell picks from
-- the names it was offered in either place (Plate:FitCell).
function Plate:WriteName()
	local name, unit, layout = self.texts.name, self.unit, self.layout
	local band = self.rects and self.rects.band
	if layout.first and not named[self] then
		local none = next(named) == nil
		named[self] = true
		if none then Units.Recount() end
	end
	Texts.WriteName(name, unit, not band and layout.nameLimit or nil, layout.first, self.gameFramed)
	self.secretName = layout.first == true and name.shyWhole == nil or nil
	if layout.first and not band then
		if self.secretName then self:WriteSecret() end
		return self:FitCell()
	end
	if not band or (name.shySaid ~= nil and name.shySaid == name.fitTo) then return end
	self:ArrangeName()
	if name.fitTight and not self.gameFramed and not layout.first then
		Texts.WriteName(name, unit, layout.nameLimit, layout.first, false)
		self:ArrangeName()
	end
end

-- A member's name can arrive after the member.
function Plate:Renamed()
	if self.layout.first then Units.Recount() end
	self:UpdateName()
end

function Plate:UpdateName()
	self:WriteName()
	self:UpdatePvP()
	local band = self.gameBand
	if band and band:IsShown() then
		local unit = self.unit
		-- As the game does, the color updates only on a new unit or faction, so a unit that dies keeps its color.
		local guid = unit and UnitGUID(unit)
		local same = guid ~= nil and not issecretvalue(guid) and guid == band.guid
		band.guid = (guid ~= nil and not issecretvalue(guid)) and guid or nil
		local dead = same and UI.UnitDead(unit, true)
		local tapped = unit and not dead and UnitIsTapDenied(unit)
		if dead then
			-- A dead unit keeps its color.
		elseif tapped and not issecretvalue(tapped) then
			local c = L.GAME_BAND.tapped
			band:SetVertexColor(c[1], c[2], c[3])
		elseif UnitSelectionColor and unit and UnitExists(unit) then
			local r, g, b = UnitSelectionColor(unit)
			if not issecretvalue(r) then band:SetVertexColor(r, g, b) end
		end
	end
end

-- The faction badge as the game's frame shows it (L.GAME_PVP). The game's call picks the art and visibility.
function Plate:UpdatePvP()
	local t, def = self.gamePvp, self.gamePvpAt
	if not (t and def and self.gameFramed and self.unit and UnitExists(self.unit)) then
		if t then t:Hide() end
		return
	end
	local _, k = self:GameScale()
	local unit, own = self.unit, def.pvp
	-- The art's badges (`pvp`: `ffa`, `Horde` and `Alliance` by atlas, its `scale`, and its `point` at x, y).
	-- Picking one here needs values that aren't secret. With secret ones the game picks one of Blizzard's badges.
	local picked = false
	if own then
		local ffa, faction, flagged = UnitIsPVPFreeForAll(unit), UnitFactionGroup(unit), UnitIsPVP(unit)
		if not Secret(ffa, faction, flagged) then
			picked = true
			local atlas = (ffa and own.ffa) or (flagged and faction and own[faction]) or nil
			local width, height
			if atlas then width, height = L.AtlasSize(atlas) end
			if width then
				L.SetAtlas(t, atlas)
				t:SetSize(width * own.scale * k, height * own.scale * k)
			end
			t:SetShown(width ~= nil)
		end
	end
	local scale = own and own.scale or L.GAME_PVP.scale
	if not picked then
		local elements = self.gamePvpElements
		if not elements or elements.pvpIcon ~= t then
			elements = { pvpIcon = t }
			self.gamePvpElements = elements
		end
		UnitFrameUtil.UpdateUnitPvPIndicator(elements, unit)
		-- Sized from the atlas the game picked. A secret atlas keeps the size the call gave it.
		local atlas = t:GetAtlas()
		local width, height
		if atlas and not issecretvalue(atlas) then width, height = L.AtlasSize(atlas) end
		if width then t:SetSize(width * scale * k, height * scale * k) end
	end
	t:ClearAllPoints()
	if own then
		self:At(t, own.point, (own.x - def.at[1]) * k, -(own.y - def.at[2]) * k)
		return
	end
	local G = L.GAME_PVP
	local x = def.level == "left" and G.side.left * G.scale or def.frame[1] - G.side.right * G.scale
	self:At(t, "TOP", (x - def.at[1]) * k, -(G.top * G.scale - def.at[2]) * k)
end

-- The offline sign on a frame whose art has one, and its picture greyed, as the game's party frame does.
function Plate:UpdateGone()
	local t = self.gameGone
	if not t then return end
	local unit = self.unit
	local gone = self.gameGoneOn and self.gameFramed and unit ~= nil and UnitExists(unit) and Units.Offline(unit) or false
	if t.on == gone then return end
	t.on = gone
	t:SetShown(gone)
	if self.gamePic then self.gamePic:SetDesaturated(gone) end
end

-- Hover state per bar (health, power, druid, or "frame" when hoverScope == "frame").
local HEALTH_OPTS, POWER_OPTS = {}, {}

local function MouseOverRegion(region)
	if not region then return false end
	local shown = region:IsShown()
	if Secret(shown) or not shown then return false end
	local over = region:IsMouseOver()
	return not Secret(over) and over == true
end

function Plate:HealthHovered()
	local bar = self.hoveredBar
	return bar == "health" or bar == "frame"
end

function Plate:PowerHovered()
	local bar = self.hoveredBar
	return bar == "power" or bar == "frame"
end

function Plate:DruidHovered()
	local bar = self.hoveredBar
	return bar == "druid" or bar == "frame"
end

function Plate:SyncHover()
	local rects, bars = self.rects, self.bars
	local bar = nil
	if rects then
		if ns.T.db.hoverScope == "frame" then
			if MouseOverRegion(self.owner) or (rects.health and MouseOverRegion(bars.health))
				or (rects.power and MouseOverRegion(bars.power)) or (rects.druid and MouseOverRegion(bars.druid)) then
				bar = "frame"
			end
		else
			if rects.druid and MouseOverRegion(bars.druid) then
				bar = "druid"
			elseif rects.power and MouseOverRegion(bars.power) then
				bar = "power"
			elseif rects.health and MouseOverRegion(bars.health) then
				bar = "health"
			end
		end
	end
	self:SetHoveredBar(bar)
end

function Plate:SetHoveredBar(bar)
	local was = self.hoveredBar
	if bar == was then return end
	self.hoveredBar = bar
	local unit, s = self.unit, self.sample
	if (s and not (unit and UnitExists(unit))) or self.layout.short or was == "frame" or bar == "frame" then
		self:RefreshTexts()
		return
	end
	if not (unit and UnitExists(unit)) then return end
	if was == "health" or bar == "health" then
		self:WriteHealthWords()
		self:HurtOnly()
	end
	if was == "power" or bar == "power" or was == "druid" or bar == "druid" then
		self:WritePowerWords()
	end
end

-- What a frame shows for health, for a unit or a sample. On a frame that's Health text, or healthHover while hovered.
-- In a group cell it's T.db.cell.text and cell.hover.
function Plate:Says()
	local db = ns.T.db
	local short, mode = self.layout.short == true, db.healthText
	if short then
		if self:HealthHovered() and db.cell.hover and db.cell.hover ~= "off" then
			return false, self:Shorter(db.cell.hover)
		end
		local text = self:Shorter(db.cell.text)
		if text ~= "missing" then short, mode = false, text end
		return short, mode
	end
	if self:HealthHovered() and db.healthHover and db.healthHover ~= "off" then
		mode = db.healthHover
	end
	return false, mode
end

function Plate:WriteHealthWords()
	local unit = self.unit
	local db = ns.T.db
	local powerPreview = self.layout.short == true and self.hoveredBar == "power" and db.powerHover ~= "off" and not self.spent
	if powerPreview ~= (self.powerInHealth == true) then
		self.powerInHealth = powerPreview
		if self.healthSegs.told then self.healthSegs.told.hp = nil end
		self.healthSegs[1].shyPower = nil
	end
	if powerPreview then
		local opts = POWER_OPTS
		opts.mode, opts.hovered, opts.idle = self:Shorter(db.powerHover), true, false
		opts.inkMode, opts.side, opts.splitFs, opts.restingMode, opts.segsFn = "power", "right", nil, nil, nil
		Texts.WritePower(self.healthSegs, unit, opts)
		return
	end
	local short, mode = self:Says()
	local opts = HEALTH_OPTS
	opts.side = self.healthSide or "right"
	opts.brief = self.layout.brief == true
	opts.style = opts.brief and "veryshort" or nil
	opts.splitFs = self.splitOn and self.healthSplit or nil
	opts.restingMode = db.healthText
	Texts.WriteHealth(self.healthSegs, unit, short, mode, self.layout.cell, opts)
end

function Plate:WritePowerWords()
	local unit = self.unit
	local db = ns.T.db
	if self.spent then
		local texts = self.texts
		if texts.power then Texts.ClearPower(self.powerSegs or texts.power, self.splitOn and self.powerSplit or nil) end
		if texts.druid then Texts.ClearPower(texts.druid) end
		return
	end
	if self.rects and self.rects.power and not self.layout.powerLine and self.texts.power then
		local hovered = self:PowerHovered() and db.powerHover ~= "off"
		local opts = POWER_OPTS
		opts.mode = hovered and db.powerHover or db.powerText
		opts.hovered = hovered
		opts.idle = db.powerIdle
		opts.inkMode = db.powerInk
		opts.side = self.powerSide or "right"
		opts.splitFs = self.splitOn and self.powerSplit or nil
		opts.restingMode = db.powerText
		opts.segsFn = self.powerSegsFn
		if not opts.segsFn then
			opts.segsFn = function() return self:EnsurePowerSegs() end
			self.powerSegsFn = opts.segsFn
		end
		Texts.WritePower(self.powerSegs or self.texts.power, unit, opts)
	end
	if self.rects and self.rects.druid and self.texts.druid then
		Texts.WriteDruid(self.texts.druid, self:DruidHovered())
	end
end

function Plate:RefreshTexts()
	local unit, s = self.unit, self.sample
	if s and not (unit and UnitExists(unit)) then
		local db = ns.T.db
		if self.layout.first then self:FitCell() end
		if self.layout.short and self.hoveredBar == "power" and db.powerHover ~= "off" and not s.dead then
			Texts.WriteSamplePower(self.healthSegs, s, self:Shorter(db.powerHover))
			if self.saidHidden ~= false then
				self.said:SetAlpha(1)
				self.saidHidden = false
			end
		else
			local short, mode = self:Says()
			Texts.WriteSampleHealth(self.healthSegs, s, short, mode, self.layout.cell, self.layout.brief and P.BRIEF or nil)
			local hovered = self:HealthHovered() and (self.layout.short and db.cell.hover ~= "off" or db.healthHover ~= "off")
			local hidden = db.hurtOnly == true and not hovered and not self.layout.short and s.hp >= s.max
			if self.saidHidden ~= hidden then
				self.said:SetAlpha(hidden and 0 or 1)
				self.saidHidden = hidden
			end
		end
		return
	end
	if not (unit and UnitExists(unit)) then return end
	if self.layout.first then self:FitCell() end   -- the number beside the name can be a longer one now
	self:WriteHealthWords()
	self:HurtOnly()
	self:WritePowerWords()
end

-- Incoming heals and the shield update with it, because waste is measured against the health.
function Plate:UpdateHealth()
	local unit = self.unit
	local hp, max = UnitHealth(unit), UnitHealthMax(unit)
	-- spent: dead or a ghost. The power bars are empty and have no number then. No power event comes with a death.
	local spent = UI.UnitDead(unit, true)
	if spent ~= (self.spent == true) then
		self.spent = spent
		self:UpdatePower()
	end
	-- Never glide from the previous unit. `shown` is cleared with the plate's memory.
	Tell(self.bars.health, hp, max, self.layout.smooth and self.memory.shown == true)
	self.memory.shown = true
	self:UpdateTone()
	self:Flash(hp, max)
	Texts.InkName(self.texts.name, unit, self.gameFramed)
	self:WriteHealthWords()
	self:HurtOnly()
	self:UpdateHeals()
	self:UpdateShield()
end

function Plate:UpdatePower()
	local unit, bar = self.unit, self.bars.power
	if bar and self.rects.power then
		if self.spent then Tell(bar, 0, 1) else Tell(bar, UnitPower(unit), UnitPowerMax(unit)) end
		if self.gameFill then
			-- The game's fill for the power kind. A secret kind uses mana's.
			local _, token = UnitPowerType(unit)
			if Secret(token) or not token then token = "MANA" end
			self:FillWith(bar, PowerFill(L.Atlas(self.gameFill), token))
			Plain(bar)
		elseif self.layout.powerLine then
			local kind = UnitPowerType(unit)
			if Secret(kind) then kind = nil end
			Hue(bar, Theme.Power(kind))
		end
	end
	if self.rects.druid then
		if self.spent then
			Tell(self.bars.druid, 0, 1)
		else
			Tell(self.bars.druid, UnitPower("player", Enum.PowerType.Mana), UnitPowerMax("player", Enum.PowerType.Mana))
		end
	end
	self:WritePowerWords()
	if self.layout.short and self.hoveredBar == "power" and not self.spent then self:WriteHealthWords() end
end

function Plate:UpdateForm()
	if self.bars.druid and self:Present().druid ~= (self.rects.druid ~= nil) then self:Arrange() end
end

function Plate:UpdateClass()
	-- A portrait that shows the level in a separate circle keeps it off the class line.
	local apart = ns.Portrait and ns.Portrait.Level and ns.Portrait.Level(self) or false
	if self.texts.class then Texts.WriteClass(self.texts.class, self.unit, apart) end
end

-- T.db.hurtOnly: the alpha comes from health unread, since it may be secret. Dead and offline always show.
function Plate:HurtOnly()
	local unit, said = self.unit, self.said
	local db = ns.T.db
	local hovered = (self:HealthHovered() and db.healthHover ~= "off")
		or (self.layout.short and self.hoveredBar == "power" and db.powerHover ~= "off")
	local hide = db.hurtOnly and not hovered and not self.layout.short and unit ~= nil
	if hide then
		local dead, offline = UI.UnitDead(unit, true), Units.Offline(unit)
		hide = not (Secret(dead) or dead or Secret(offline) or offline)
	end
	if hide then
		local hp, max, secret = Units.Health(unit)
		if secret then
			said:SetAlpha(UnitHealthPercent(unit, true, UI.HurtCurve()))
			self.saidHidden = true
		else
			local hidden = type(hp) == "number" and type(max) == "number" and max > 0 and hp >= max
			if self.saidHidden ~= hidden then
				said:SetAlpha(hidden and 0 or 1)
				self.saidHidden = hidden
			end
		end
	elseif self.saidHidden ~= false then
		said:SetAlpha(1)
		self.saidHidden = false
	end
	-- In the game's art the dead show DEAD on the health bar, as TargetFrame's DeadText does. Dead is never secret.
	local dead = self.gameFramed and unit ~= nil and UI.UnitDead(unit, true)
	if dead then
		local word = self.gameDead
		if not word then
			word = self.overlay:CreateFontString(nil, "OVERLAY")
			word:SetPoint("CENTER", self.bars.health, "CENTER")
			self.gameDead = word
		end
		-- Styled on first show and again only on a scale change, since every health event while dead lands here.
		local k = self.gameK or 1
		if not word.on or word.k ~= k then
			local font = GameFontNormalSmall
			local file, size, flags
			if font then file, size, flags = font:GetFont() end
			if file and size then word:SetFont(file, size * k, flags or "") end
			word:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
			word:SetText(DEAD)
			word:Show()
			word.on, word.k = true, k
		end
		said:SetAlpha(0)
		self.saidHidden = nil   -- the next HurtOnly sets it again
	elseif self.gameDead and self.gameDead.on then
		self.gameDead.on = false
		self.gameDead:Hide()
	end
	self:UpdateGone()
end

-- Edge color: the rank's (gold elite or boss, silver rare), or ember with a moving light when they have aggro.
function Plate:UpdateEdge()
	self:UpdateRank()
	local kind = UnitClassification(self.unit)
	local color = Theme.CLASSIFICATION[kind == "worldboss" and "elite" or kind] or Skin.colors.metal
	if self.alarm then
		local hunted = self:Hunted()
		if hunted then color = EMBER end
		-- A raid's tank has aggro all fight. The edge still shows it, but the light is kept for those who shouldn't.
		-- Art with a `flash` shows aggro with that instead (Glow.lua).
		local lit = self.gameFramed and self.gameDef.flash ~= nil
		self:Alarm((hunted and not lit and not (self.layout.cell and self.tank)) and true or false)
	end
	-- Palette tables change in place with the theme, so the same table needs no update.
	if color == self.edgeColor then return end
	self.edgeColor = color
	UI.SetBorder(self.house, color)
	if self.combo then UI.SetBorder(self.combo, color) end
end

-- Incoming healing: a bar past the health's end, and a twin in the fold. What has no room past the end shows back
-- over the health, where it would be wasted. The numbers may be secret, so the bars take them unread.
-- `texture`: nil for the hatch.

function Plate:NewHeal(texture)
	local level = self.owner:GetFrameLevel()
	local bar = CreateFrame("StatusBar", nil, self.bars.health)
	local back = CreateFrame("StatusBar", nil, self.fold)
	for _, b in ipairs({ bar, back }) do
		if texture then b:SetStatusBarTexture(texture) else Skin.HatchBar(b) end
		b.fill = b:GetStatusBarTexture()
		b:SetMinMaxValues(0, 1)
		b:SetValue(0)
		b:Hide()
		P.Over(self.bars.health, b.fill)
	end
	back:SetReverseFill(true)
	bar:SetFrameLevel(level + LEVELS.heal)
	back:SetFrameLevel(level + LEVELS.fold)
	bar.back = back
	return bar
end

-- A hidden bar waits and is sized when it shows (`now`: Plate:FillHeal).
function Plate:SizeHeal(bar, rect, now)
	if not (bar.on or now) then return end
	local width, height = rect[3], rect[4]
	if bar.shyW == width and bar.shyH == height then return end
	bar.shyW, bar.shyH = width, height
	bar:SetSize(width, height)
	bar.back:SetSize(width, height)
	if bar.half then bar.half:SetSize(width * STOP.half, height) end
end

-- Hangs a bar on the end of `after` (nil: the health's end). Its twin hangs from the far end or the previous twin.
function Plate:HangHeal(bar, after)
	local was = bar.after
	if was == (after or false) then return end
	bar.after = after or false
	local health = self.bars.health
	bar:ClearAllPoints()
	bar:SetPoint("LEFT", after and after.fill or health.fill, "RIGHT", 0, 0)
	bar.back:ClearAllPoints()
	bar.back:SetPoint("RIGHT", after and after.back.fill or health, after and "LEFT" or "RIGHT", 0, 0)
	if bar.half then self:HangHalf(bar) end
end

function Plate:HangHalf(bar)
	local after = bar.after
	bar.half:ClearAllPoints()
	bar.half:SetPoint("LEFT", after and after.fill or self.bars.health.fill, "RIGHT", 0, 0)
end

-- `glide` uses the game's easing, which takes secrets. `on` makes refilling a shown bar cheap.
function Plate:FillHeal(bar, value, max, glide)
	if bar.stops and not bar.half then self:BuildStop(bar) end
	Fill(bar, value, max, glide)
	Fill(bar.back, value, max, glide)
	if bar.half then Fill(bar.half, value, max, glide) end
	if bar.on then return end
	bar.on = true
	self:SizeHeal(bar, self.rects.health, true)
	bar:Show()
	bar.back:Show()
end

function Plate:ToneHeal(bar, r, g, b, a)
	bar:SetStatusBarColor(r, g, b, a)
	bar.back:SetStatusBarColor(r, g, b, a)
end

function Plate:ToneOwn()
	local mine, good, bad = self.heals[2], UI.colors.good, UI.colors.bad
	mine:SetStatusBarColor(good[1], good[2], good[3], OWN.lands)
	mine.back:SetStatusBarColor(bad[1], bad[2], bad[3], OWN.wasted)
end

function Plate:DropHeal(bar)
	if not bar.on then return end
	bar.on = false
	bar:Hide()
	bar.back:Hide()
	if bar.half then bar.half:SetValue(0) end
end

-- Lights the bar's end gold when over half your heal would be wasted, with no Lua comparison, so secrets work.
-- A bar `half` as wide as your heal ends halfway along it. A window up to that end shows a light on the bar's end.
-- Built on your heal's first landing (`stops`), so unhealed frames pay nothing.
local function Gate(self, half, short)
	local health = self.bars.health
	local gate = CreateFrame("Frame", nil, health)
	gate:SetClipsChildren(true)
	gate:SetFrameLevel(self.owner:GetFrameLevel() + LEVELS.stop)
	gate:SetPoint("TOPRIGHT", half:GetStatusBarTexture(), "TOPRIGHT", -short, 0)
	-- From before the bar's start, so the window never turns inside out.
	gate:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT", -(short + 1), 0)
	return gate
end

local function Light(gate, health, width)
	local light = gate:CreateTexture(nil, "ARTWORK")
	light:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
	light:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 0, 0)
	light:SetWidth(width)
	return light
end

function Plate:BuildStop(mine)
	local health = self.bars.health
	local half = CreateFrame("StatusBar", nil, health)
	half:SetStatusBarTexture(SOLID)
	half:SetAlpha(0)
	half:SetMinMaxValues(0, 1)
	half:SetValue(0)
	mine.half = half
	local rect = self.rects and self.rects.health
	if rect then half:SetSize(rect[3] * STOP.half, rect[4]) end
	self:HangHalf(mine)
	local gold = UI.colors.alert
	local line = Light(Gate(self, half, STOP.line + 1), health, STOP.line)
	line:SetColorTexture(gold[1], gold[2], gold[3], 1)
	local glowGate = Gate(self, half, STOP.width + 1)
	local glow = Light(glowGate, health, STOP.width)
	glow:SetColorTexture(1, 1, 1, 1)
	glow:SetGradient("HORIZONTAL", CreateColor(gold[1], gold[2], gold[3], 0), CreateColor(gold[1], gold[2], gold[3], STOP.glow))
	P.Over(health, line, glow)
	self.stop, self.stopGlow = line:GetParent(), glowGate
end

-- Builds what sample `s` needs at rest (Frames.lua), so arranging the screen later builds nothing.
function Plate:SampleAhead(s)
	local mine = self.heals and self.heals[2]
	if s.mine and mine and mine.stops and not mine.half then self:BuildStop(mine) end
	if s.hots and self.MendAhead then self:MendAhead() end
end

-- Others' heal hangs first, then yours. They start at `healStart`: the end of the last heal-over-time segment
-- (Hots.lua), or nil for the health's end. `healChain`: yours starts on the end of others', else where theirs does.

function Plate:HangHeals()
	local others, mine = self.heals[1], self.heals[2]
	local start = self.healStart
	self:HangHeal(others, start)
	self:HangHeal(mine, self.healChain and others or start)
end

-- The game splits incoming heals into yours and others', even when the numbers are secret. No arithmetic here.
local predict
local function Coming(unit)
	if not predict then
		predict = CreateUnitHealPredictionCalculator()
		predict:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MaximumHealth)
	end
	UnitGetDetailedHealPrediction(unit, "player", predict)
	local _, own, rest = predict:GetIncomingHeals()
	return own, rest
end

function Plate:UpdateHeals()
	local unit = self.unit
	local others, mine = self.heals[1], self.heals[2]
	local own, rest = Coming(unit)
	local max = UnitHealthMax(unit)
	if Secret(own, rest, max) then
		-- Secret amounts are filled as they are. A heal of nothing draws nothing.
		self.healChain = true
		self:HangHeals()
		self:FillHeal(others, rest, max)
		self:FillHeal(mine, own, max)
		return
	end
	self.healChain = rest > 0
	if max <= 0 or own + rest <= 0 then
		self:DropHeal(others)
		self:DropHeal(mine)
		return
	end
	self:HangHeals()
	if rest > 0 then self:FillHeal(others, rest, max) else self:DropHeal(others) end
	if own > 0 then self:FillHeal(mine, own, max) else self:DropHeal(mine) end
end

-- Both numbers may be secret, so they go to the bar unread.
local function Shield(shield, value, most)
	shield:SetMinMaxValues(0, most)
	shield:SetValue(value)
	shield.on = Secret(value) or value > 0
	shield:SetShown(shield.on)
end

function Plate:SizeShield()
	local shield, rect = self.shield, self.rects and self.rects.health
	if not (shield.on and rect) then return end
	local width, height = rect[3], rect[4]
	if shield.shyW == width and shield.shyH == height then return end
	shield.shyW, shield.shyH = width, height
	shield:SetWidth(width)
	shield.stripes:SetTexCoord(0, width / SHIELD.tile, 0, height / SHIELD.tile)
end

function Plate:TellShield(value, most)
	Shield(self.shield, value, most)
	self:SizeShield()
end

function Plate:UpdateShield()
	local unit, shield = self.unit, self.shield
	local absorb, max = UnitGetTotalAbsorbs(unit), UnitHealthMax(unit)
	if Secret(absorb, max) then
		self.shieldAt, self.shieldOf = nil, nil
		self:TellShield(absorb, max)
		return
	end
	if absorb == nil or max == nil or max <= 0 then absorb, max = 0, 1 end
	if absorb == self.shieldAt and max == self.shieldOf then return end
	self.shieldAt, self.shieldOf = absorb, max
	self:TellShield(absorb, max)
end

local speaking = {}   -- GUID -> speaking in voice chat now

function P.Heard(member, channel, isSpeaking)
	if Secret(member, channel, isSpeaking) then return end
	local guid = C_VoiceChat.GetMemberGUID(member, channel)
	if not Secret(guid) and guid then speaking[guid] = isSpeaking or nil end
end

-- Ready check marks show only to a leader or assistant.
function Plate:ReadReady()
	self.ready = nil
	local leads, assists = UnitIsGroupLeader("player"), UnitIsGroupAssistant("player")
	if not Secret(leads, assists) and (leads or assists) then
		local status = GetReadyCheckStatus(self.unit)
		if not Secret(status) then self.ready = status end
	end
end

local READY_ART = { ready = READY_CHECK_READY_TEXTURE, notready = READY_CHECK_NOT_READY_TEXTURE, waiting = READY_CHECK_WAITING_TEXTURE }

-- 0 for you, 1-4 for party members, nil for anyone else (matches GetLootMethod's party index).
local function GroupSeat(unit)
	if unit == "player" then return 0 end
	return tonumber(unit:match("^party(%d)$"))
end

-- Returns 0 below the i-th point and 1 from it on. Lights blade i when the count is secret.
local comboCurves = {}
local function ComboCurve(i)
	if not comboCurves[i] then
		local curve = C_CurveUtil.CreateCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		local at = (i - 0.5) / L.COMBO.count
		curve:AddPoint(0, 0)
		curve:AddPoint(at - 0.001, 0)
		curve:AddPoint(at, 1)
		curve:AddPoint(1, 1)
		comboCurves[i] = curve
	end
	return comboCurves[i]
end

-- OnUpdate while animating: a fading flash on a new point, and a gleam across the row at full points.
local function ComboLight(combo, elapsed)
	local count = L.COMBO.count
	local full = combo.points == count
	local busy = full
	local at
	if full then
		combo.gleam = (combo.gleam + elapsed) % GLEAM
		at = combo.gleam / GLEAM * count * 3 - 1   -- crosses in the first third of the cycle
	end
	for i, seg in ipairs(combo.segs) do
		local light = 0
		local left = combo.flashes[i]
		if left then
			left = left - elapsed
			combo.flashes[i] = left > 0 and left or nil
			if left > 0 then
				light = 0.8 * left / GAIN
				busy = true
			end
		end
		if full then
			local off = (at - (i - 0.5)) / 0.7
			light = math.max(light, 0.5 * math.exp(-off * off))
		end
		seg.flash:SetAlpha(light)
	end
	if not busy then combo:SetScript("OnUpdate", nil) end
end

-- Shows with points on the target, or empty on an attackable target while your power is energy, or on any target
-- while ShyBuffs' icons sit on it (ns.Plinth). A druid's shows only in cat form, or with points in a vehicle.
-- A secret count lights the blades through a curve.
function Plate:UpdateCombo(points, source)
	local combo = self.combo
	local secret = Secret(points)
	local ready = self.unit == "target" and (ns.Plinth()
		or UnitPowerType("player") == Enum.PowerType.Energy and UnitCanAttack("player", "target"))
	local counts = source == "vehicle" or ns.Builds()
	local up = (counts and (secret or points > 0) or ready) and true or false
	if up ~= combo.up then
		combo.up = up
		combo:SetShown(up)
		Shy:Fire("SHY_COMBO", up)
	end
	for i, seg in ipairs(combo.segs) do
		-- Branch written out: `secret and x or y` would truth-test a secret percent.
		if secret then
			local lit = UnitPowerPercent(source, Enum.PowerType.ComboPoints, false, ComboCurve(i))
			seg.fill:SetAlpha(lit)
			seg.glow:SetAlpha(lit)
			seg.lit = nil
		else
			local lit = i <= points and 1 or 0
			if lit ~= seg.lit then
				seg.lit = lit
				seg.fill:SetAlpha(lit)
				seg.glow:SetAlpha(lit)
			end
		end
	end
	local was = combo.points
	combo.points = not secret and points or nil
	if secret then return end
	if was and points > was then
		for i = was + 1, points do combo.flashes[i] = GAIN end
	end
	if next(combo.flashes) or points == L.COMBO.count then
		combo:SetScript("OnUpdate", ComboLight)
	end
end

-- The answer may be secret, so the game sets the brackets' alpha.
function Plate:UpdateBrackets()
	local brackets = self.brackets
	if not brackets then return end
	-- The game's art has no brackets round it.
	if self.gameFramed then
		if self.bracketLit ~= false then
			self.bracketLit = false
			for _, bracket in ipairs(brackets) do bracket:SetAlpha(0) end
		end
		return
	end
	local mine = UnitIsUnit(self.unit, "target")
	-- A plain answer already shown is skipped. A secret one is always applied.
	if Secret(mine) then
		self.bracketLit = nil
		for _, bracket in ipairs(brackets) do bracket:SetAlphaFromBoolean(mine, 1, 0) end
		return
	end
	mine = mine == true
	if self.bracketLit == mine then return end
	self.bracketLit = mine
	for _, bracket in ipairs(brackets) do bracket:SetAlpha(mine and 1 or 0) end
end

local function Mark(region, on)
	if region.on == on then return end
	region.on = on
	region:SetShown(on)
end

-- The crown as the frame's art draws it (`marks.leader` in L.GAME_ART: its `atlas`, and `guide` for the one who
-- leads a group the finder made), or ours.
function Plate:Crown()
	local t = self.marks.leader
	if not t then return end
	local def = self.gameFramed and self.gameDef.marks and self.gameDef.marks.leader
	local atlas = def and def.atlas or false
	if def and def.guide and HasLFGRestrictions() then atlas = def.guide end
	if atlas and not L.OwnArt(atlas) then atlas = false end
	if t.shyCrown == atlas then return end
	t.shyCrown = atlas
	if atlas then
		L.SetAtlas(t, atlas)
	else
		t.shyOwnArt = nil
		t:SetTexture(LEADER_ICON)
		t:SetTexCoord(0.1, 0.84, 0.14, 0.88)
	end
end

function Plate:UpdateMarks()
	local m, unit = self.marks, self.unit
	if not m.raidTarget then return end
	local seat = GroupSeat(unit)

	local index = GetRaidTargetIndex(unit)
	local marked = Secret(index) or index ~= nil
	Mark(m.raidTarget, marked)
	-- The raid mark is set only on a change. A secret index is always applied.
	if Secret(index) then
		self.markIndex = nil
		SetRaidTargetIconTexture(m.raidTarget, index)
	elseif marked and self.markIndex ~= index then
		self.markIndex = index
		SetRaidTargetIconTexture(m.raidTarget, index)
	end

	self:UpdateBrackets()

	-- Leader and master looter go on your frame and your party's. A party cell shows the leader through the role icon.
	if m.leader then
		self:Crown()
		local leads = self.wants.leader and seat ~= nil and IsInGroup() and UnitIsGroupLeader(unit)
		if Secret(leads) then
			m.leader:Show()
			m.leader:SetAlphaFromBoolean(leads)
		else
			m.leader:SetAlpha(1)
			m.leader:SetShown(leads and true or false)
		end
	end
	if self.layout.cell then
		local _, loots = Units.Standing(unit)
		Mark(m.masterLooter, loots)
	else
		local method, looter = C_PartyInfo.GetLootMethod()
		Mark(m.masterLooter, seat ~= nil and method == Enum.LootMethod.Masterlooter and looter == seat)
	end

	local art = READY_ART[self.ready]
	Mark(m.readyCheck, art ~= nil)
	if art and m.readyCheck.art ~= art then
		m.readyCheck.art = art
		m.readyCheck:SetAtlas(art)
	end

	if m.voice then
		local guid = UnitGUID(unit)
		m.voice:SetShown(not Secret(guid) and guid ~= nil and speaking[guid] == true)
	end

	if self.combo then
		local source = UnitHasVehicleUI("player") and "vehicle" or "player"
		self:UpdateCombo(unit == "target" and GetComboPoints(source, "target") or 0, source)
	end
	self:ArrangeMarks()
end

local MISSING = UI.colors.track         -- the missing part when the fill's color can't be worked out
local MISSING_ALPHA = 0.9
local CHIP, CHIP_LIGHT = 0.6, 0.85      -- seconds the part just lost stays lit, and how bright it starts

-- Your frame uses your chosen health color (Shy.Skin.HealthRGB), as does the cockpit bar (T:HealthFill). It's
-- cached because the game returns a new color on every class color read.
local own = {}
function P.ForgetTone() own[1] = nil end
local function OwnTone()
	if not own[1] then own[1], own[2], own[3] = Shy.Skin.HealthRGB() end
	return own[1], own[2], own[3]
end

function Plate:UpdateTone()
	local health = self.bars.health
	local r, g, b, mr, mg, mb
	if self.unit == "player" then
		r, g, b, mr, mg, mb = Units.Tone(OwnTone())
	else
		r, g, b, mr, mg, mb = Units.BarColors(self.unit)
	end
	-- Plain colors the bar already has are skipped (self.toned). A secret one is always applied.
	local toned, game = self.toned, self.gameFill and true or false
	local dark = self:Dark()
	if Secret(r, g, b) then
		if toned then toned[1] = nil end
	else
		if not toned then
			toned = {}
			self.toned = toned
		end
		if toned[1] == r and toned[2] == g and toned[3] == b and toned[4] == mr and toned[5] == mg and toned[6] == mb
			and toned[7] == game and toned[8] == dark then return end
		toned[1], toned[2], toned[3], toned[4], toned[5], toned[6], toned[7], toned[8] = r, g, b, mr, mg, mb, game, dark
	end
	if dark then
		self:WearDark(r, g, b)
		return
	end
	if self.gameFill then health:SetStatusBarColor(1, 1, 1) else health:SetStatusBarColor(r, g, b) end
	if mr then
		health.trough:SetVertexColor(mr, mg, mb, MISSING_ALPHA)
	else
		health.trough:SetVertexColor(MISSING[1], MISSING[2], MISSING[3], MISSING_ALPHA)
	end
end

-- A dark group cell (T.db.cell.fill): health is graphite and missing health is the class color, so the hurt light up.
local DARK = { 0.17, 0.17, 0.185 }
P.DARK = DARK   -- the raid's arrangement cards use it too
function Plate:Dark()
	return self.layout.short == true and ns.T.db.cell.fill == "dark"
end

function Plate:WearDark(r, g, b)
	local health = self.bars.health
	health:SetStatusBarColor(DARK[1], DARK[2], DARK[3])
	health.trough:SetVertexColor(r, g, b, 1)
end

function Plate:BuildChip()
	local health = self.bars.health
	local chip = health:CreateTexture(nil, "ARTWORK", nil, 3)
	chip:SetColorTexture(1, 1, 1)
	chip:SetPoint("TOPLEFT", health.fill, "TOPRIGHT", 0, 0)
	chip:SetPoint("BOTTOMLEFT", health.fill, "BOTTOMRIGHT", 0, 0)
	chip:Hide()
	P.Over(health, chip)
	chip.fade = chip:CreateAnimationGroup()
	local alpha = chip.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(CHIP_LIGHT)
	alpha:SetToAlpha(0)
	alpha:SetDuration(CHIP)
	alpha:SetSmoothing("OUT")
	chip.fade:SetScript("OnFinished", function() chip:Hide() end)
	self.chip = chip
end

-- The part just lost flashes before it goes. Secret health can't be compared, so nothing flashes.
function Plate:Flash(hp, max)
	local memory = self.memory
	local was = memory.health
	if Secret(hp, max) then
		memory.health = nil
		return
	end
	memory.health = hp
	if not was or hp >= was or max <= 0 then return end
	local chip = self.chip
	chip:SetWidth(math.max(1, (was - hp) / max * self.rects.health[3]))
	chip:Show()
	chip.fade:Stop()
	chip.fade:Play()
end

local FAR = 0.42                     -- alpha of a member out of range
-- ALARM: seconds to cross, width, glow height, visible strip height, color. BRACKET.off: brackets past the frame.
local ALARM = { cross = 2.2, width = 60, glow = 10, tall = 2, color = { 1, 0.89, 0.77 } }
local BRACKET = { off = 2 }
local GLYPH = 10                     -- role icon size
local GOLD = UI.colors.alert
local WHITE = { 1, 1, 1 }
-- A test member: its power kind's name, and the threat a hunted one shows.
local SAMPLE = { power = { [0] = "MANA", "RAGE", "FOCUS", "ENERGY" }, threat = 3 }
local ROLE_ART = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local DUTY_ART = { MAINTANK = "RaidFrame-Icon-MainTank", MAINASSIST = "RaidFrame-Icon-MainAssist" }
local ASSIST_ICON = "Interface\\GroupFrame\\UI-Group-AssistantIcon"

function Plate:BuildSignals()
	local owner = self.owner
	-- A raid cell has a neighbour a seam away, so it gets an inner line instead of corner brackets.
	self.brackets = {}
	if self.layout.cell then
		local t = self.markLayer:CreateTexture(nil, "OVERLAY")
		t:SetAllPoints(self.house)
		t:SetTexture(Skin.FRAME)
		t:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
		UI.Tint(t, Theme.Accent)
		t:SetAlpha(0)
		self.brackets[1] = t
	end
	for i, def in ipairs(self.layout.cell and {} or UI.BRACKETS) do
		local t = self.markLayer:CreateTexture(nil, "OVERLAY")
		UI.Mipped(t, UI.BRACKET)
		t:SetTexCoord(def[2], def[3], def[4], def[5])
		t:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)
		UI.Tint(t, Theme.Accent)
		t:SetAlpha(0)
		self.brackets[i] = t
	end
	-- The game runs the alarm's looping animation, so no OnUpdate of ours runs while it shows.
	local alarm = CreateFrame("Frame", nil, self.house)
	alarm:SetHeight(ALARM.tall)
	alarm:SetFrameLevel(owner:GetFrameLevel() + LEVELS.stripes)
	alarm:SetClipsChildren(true)
	alarm:Hide()
	local light = alarm:CreateTexture(nil, "OVERLAY")
	light:SetTexture(Shy.Brand.GLOW)
	light:SetBlendMode("ADD")
	light:SetVertexColor(ALARM.color[1], ALARM.color[2], ALARM.color[3])
	light:SetSize(ALARM.width, ALARM.glow)
	light:SetPoint("CENTER", alarm, "LEFT", -ALARM.width / 2, 0)
	local run = light:CreateAnimationGroup()
	run:SetLooping("REPEAT")
	alarm.move = run:CreateAnimation("Translation")
	alarm.move:SetDuration(ALARM.cross)
	alarm:SetScript("OnShow", function() run:Play() end)
	alarm:SetScript("OnHide", function() run:Stop() end)
	alarm.run, alarm.light = run, light
	self.alarm = alarm
end

function Plate:LaySignals()
	if not self.brackets then return end
	local out = BRACKET.off + UI.LookOut(self.house.shyLook)
	if self.bracketOut ~= out and not self.layout.cell then
		self.bracketOut = out
		for i, def in ipairs(UI.BRACKETS) do
			local t = self.brackets[i]
			t:ClearAllPoints()
			t:SetPoint(def[1], self.house, def[1], (def[2] == 0) and -out or out, (def[4] == 0) and out or -out)
		end
	end
	local alarm, health = self.alarm, self.bars.health
	if not alarm.hung then
		alarm.hung = true
		alarm:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 0)
		alarm:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
	end
	self:SpanAlarm()
end

function Plate:SpanAlarm()
	local alarm, span = self.alarm, self.rects.health[3]
	if alarm.span == span then return end
	alarm.span = span
	alarm.move:SetOffset(span + ALARM.width, 0)
end

-- Plate:Flow resizes it only while it shows, so it gets its span when it comes on.
function Plate:Alarm(on)
	local alarm = self.alarm
	alarm.on = on
	if on and self.rects then self:SpanAlarm() end
	alarm:SetShown(on)
end

function Plate:BuildRole()
	local glyph = self.overlay:CreateTexture(nil, "OVERLAY")
	Sized(glyph, GLYPH, GLYPH)
	glyph:Hide()
	self.role = glyph
end

-- Some art has a place for the role icon (`role` in L.GAME_ART). Returns that { left, top, size }, the art and its
-- scale, or nil when the icon goes before the name. In the art's place, the icon isn't tinted and the leader's crown
-- is a separate mark, so a change sets the icon again.
function Plate:RoleSpot()
	local art, k
	if self.useOrigin then art, k = self:GameScale() end
	local spot = art and art.role or nil
	if self.roleSpot ~= spot then
		self.roleSpot = spot
		if self.role then self.role.art, self.role.r = nil, nil end
	end
	return spot, art, k
end

-- Sets the font of a name in its band, if it changed. narrow: the face of the cells' names, which is a third narrower.
local function LetterBand(plate, name, size, narrow)
	narrow = narrow or false
	if name.shyBand == size and name.shyBandLettered == plate.lettered and name.shyBandNarrow == narrow then return end
	name.shyBand, name.shyBandLettered, name.shyBandNarrow = size, plate.lettered, narrow
	P.Letter(name, Font(narrow and "name" or "band", size - P.NameBoost(), true))
	name.shyInk = nil   -- setting the font object also set its color
	if plate.unit then Texts.InkName(name, plate.unit, true) end
end

-- The largest font size up to `size` at which a string's whole text fits `room`, never under Ink.LEAST. Returns the size,
-- whether the text fits, and its width. letter(size) sets the string's font. A secret text can't be measured, so it gets
-- the size at which L.SECRET_TEXT letters fit, and no width.
function P.FitWidth(fs, size, room, letter)
	letter(size)
	local width = fs:GetUnboundedStringWidth()
	if Secret(width) then
		size = math.max(Ink.LEAST, math.min(size, math.floor(room / L.SECRET_TEXT)))
		letter(size)
		return size, true
	end
	while width > room and size > Ink.LEAST do
		size = math.max(Ink.LEAST, math.min(size - 1, math.floor(size * room / width)))
		letter(size)
		width = fs:GetUnboundedStringWidth()
	end
	return size, width <= room, width
end

P.CLEAR = 8      -- a name in a band that would be smaller than this gets the narrow face, if it is larger in that
P.SMALL = 8      -- the smallest font size of a first name. Only one that is still too long loses letters
P.LETTERS = 3    -- the fewest letters of a name

-- Writes the best of a cell's names (Texts.WriteName) that fits `room`: the whole one down to the size `least`, else the
-- short one down to `low`, else that one's first letters. letter(size) sets the string's font. `face`: a key for the
-- font. only: leave the whole one out if there is a short one. Returns the size, and the range of rooms (from, below)
-- with the same outcome.
-- A name is measured once at `size`. Its width at another size follows from that, and is only checked.
function P.Pick(name, size, room, least, low, letter, face, only)
	local whole, short, below = name.shyWhole, name.shyShort, math.huge
	local kept = name.shyWide
	if not kept then
		kept = {}
		name.shyWide = kept
	end
	if kept.whole ~= whole or kept.size ~= size or kept.face ~= face then
		kept.whole, kept.size, kept.face, kept[1], kept[2] = whole, size, face, nil, nil
	end
	if short == whole then short = nil end
	local text, last
	for i = only and short and 2 or 1, short and 2 or 1 do
		text = i == 1 and whole or short
		last = math.min(size, i == 1 and short and least or low)
		local wide = kept[i]
		if not wide or (i == 2 and kept.short ~= short) then
			letter(size)
			Texts.Say(name, text)
			wide = name:GetUnboundedStringWidth()
			if Secret(wide) then return size, 0, math.huge end
			-- A width of 0 is the game's answer while the font isn't loaded. It isn't kept, and the empty range of rooms
			-- makes the caller ask again.
			if wide == 0 and text ~= "" then
				kept[i] = nil
				return size, math.huge, 0
			end
			kept[i] = wide
			if i == 2 then kept.short = short end
		end
		local points = wide <= room and size or math.min(size - 1, math.floor(size * room / wide))
		if points >= last then
			letter(points)
			Texts.Say(name, text)
			local width = points == size and wide or name:GetUnboundedStringWidth()
			while width > room and points > last do
				points = points - 1
				letter(points)
				width = name:GetUnboundedStringWidth()
			end
			if width <= room then
				if points < size then below = math.min(below, wide * (points + 1) / size) end
				return points, width, math.max(below, room + 0.01)
			end
		end
		below = math.min(below, wide * last / size)
	end
	letter(last)
	-- The letters of a surname stay: they tell two members with the same first name apart.
	local tail = name.shyTail or ""
	if tail ~= "" and text:sub(-#tail) == tail then text = text:sub(1, -#tail - 1) else tail = "" end
	for letters = UI.Letters(text) - 1, P.LETTERS, -1 do
		Texts.Say(name, Units.Sub(text, 1, letters) .. tail)
		local width = name:GetUnboundedStringWidth()
		if width <= room then return last, width, math.max(below, room + 0.01) end
		below = math.min(below, width)
	end
	return last, 0, math.max(below, room + 0.01)
end

-- P.FitWidth for the name in its band. The result is kept until the text, the font or the room changes.
-- name.fitTight: the name doesn't fit at the smallest size either.
function Plate:FitName(size, room)
	local name = self.texts.name
	local cell = self.layout.first and name.shyWhole or nil
	local said = cell or name.shySaid   -- nil for a secret name
	if said ~= nil and name.fitSaid == said and name.fitShort == name.shyShort and name.shySaid == name.fitTo
		and name.fitForm == P.group.form
		and name.fitFrom == size and name.fitRoom == room and name.fitLettered == self.lettered then
		size = name.fitSize
		LetterBand(self, name, size, name.fitNarrow)
		return size
	end
	local letter = name.fitLetter
	if not letter then
		letter = function(points) LetterBand(self, name, points) end
		name.fitLetter = letter
	end
	local fit, whole, wide
	local narrow = false
	if cell then
		-- The game writes the whole name in this art, so it gets as small as any text may before the group loses its
		-- surnames.
		local only = false
		if self.layout.first == true then
			if self:VoteBand(size, room, letter) then P.Agree() end
			only = self.vote ~= nil and P.group.form == 4
		end
		fit, whole = P.Pick(name, size, room, Ink.LEAST, Ink.LEAST, letter, self.lettered, only), true
	else
		fit, whole, wide = P.FitWidth(name, size, room, letter)
		-- The game's art keeps the game's letters, and a look that sets letters keeps those.
		if said ~= nil and wide and (not whole or fit < math.min(size, P.CLEAR)) and not self.gameFramed and not L.Letters() then
			local narrower = name.narrowLetter
			if not narrower then
				narrower = function(points) LetterBand(self, name, points, true) end
				name.narrowLetter = narrower
			end
			local small, fits, across = P.FitWidth(name, size, room, narrower)
			if fits and (not whole or small > fit) then
				fit, whole, wide, narrow = small, true, across, true
			else
				letter(fit)
			end
		end
		if wide == 0 and said ~= "" then said = nil end   -- the font isn't loaded yet: measured again at the next call
	end
	name.fitNarrow = narrow
	name.fitTo, name.fitShort, name.fitForm = said and name.shySaid, name.shyShort, P.group.form
	name.fitSaid, name.fitFrom, name.fitRoom, name.fitLettered = said, size, room, self.lettered
	name.fitSize, name.fitTight = fit, not whole
	return fit
end

-- The name starts after its lead (role icon or pet mood, Mood.lua) when that shows.
function Plate:ArrangeName()
	local name, segs = self.texts.name, self.healthSegs
	local layout = self.layout
	local lift, second = self:Lifts()
	local lead = self.lead or self.role
	-- Your pet's mood sits past the frame's right end, as the game's does, in the room its box keeps (ns.MoodOut).
	local outside = self.rects ~= nil and self.moodHit ~= nil and lead == self.lead and ns.MoodOut()
	local spot, art, k
	if self.role then spot, art, k = self:RoleSpot() end
	if self.role and lead == self.role then
		local side = spot and spot[3] * k or layout.line and L.RAID.sign or GLYPH
		Sized(lead, side, side)
	end
	if lead == self.role and spot then
		Hung(lead, "art")
		self:PinAt(lead, "TOPLEFT", (spot[1] - art.at[1]) * k, -(spot[2] - art.at[2]) * k)
	elseif lead then
		Hung(lead, outside and "out" or "in")
		if outside then
			local rows = L.GAME_ROWS.small
			local k = self.layout.height / rows.art
			local bars = (rows.health[1] + rows.power[1] + rows.power[2]) / 2   -- the middle of its two bars
			ns.Mood.Seat(lead, true)
			-- The ring's outer edge sits `gap` past the housing. Its centre is half the ring and a line further.
			Pin(lead, "CENTER", self.owner, "RIGHT", L.MOOD_OUT.gap * k + lead.ring / 2 + L.MOOD_OUT.line, (rows.art / 2 - bars) * k)
		else
			if self.moodHit and lead == self.lead then ns.Mood.Seat(lead, false) end
			local at = lead == self.role and not layout.gutter and second or lift
			Pin(lead, "LEFT", self.bars.health, "LEFT", L.TEXT_INSET + (self.clearL or 0), at)
		end
	end
	local band = self.rects and self.rects.band
	Hung(name, band and "band" or "line")
	if band then
		self:DropSurname()
		-- The game's name size, scaled with the frame. Smaller where capitals and outline won't fit the band (Ink.Fit).
		local boost = P.NameBoost()
		local per, file = self.per, Ink.File("band")
		local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
		local want = math.max(Ink.LEAST, math.floor(band.font + 0.5) + boost)
		local flags = L.NAMES.flags
		local inkLead, trail, under, tall = Ink.Of(file, want, flags, scale, true)
		local inset = band.inset or L.TEXT_INSET
		local size = self:FitName(Ink.Fit(want, tall, flags, band.h, per), band.w - 2 * inset)
		if name.fitNarrow then file = Ink.File("name") end
		if size ~= want or name.fitNarrow then inkLead, trail, under, tall = Ink.Of(file, size, flags, scale, true) end
		-- Capitals centred on the band in whole pixels. Shifted across because a string's box keeps more room after its
		-- letters than before.
		local from = self.useOrigin and self.originY or 0
		local y = under - Ink.Snap(band.y + band.h / 2, from, tall, per)
		local across = (trail - inkLead) / 2
		local justify = band.justify or "CENTER"
		-- The shift is only for centered names.
		if justify ~= "CENTER" then across = 0 end
		self:At(name, "LEFT", band.x + inset + across, y)
		self:At(name, "RIGHT", band.x + band.w - inset + across, y)
		if name.shyJustify ~= justify then
			name.shyJustify = justify
			name:SetJustifyH(justify)
			name:SetJustifyV("MIDDLE")
		end
		return
	end
	if name.shyBand then
		name.shyBand = nil
		self:LetterName()
	end
	-- A raid cell's icon has a fixed place, so its name starts at the same one with and without it.
	self.nameLead = layout.gutter or 0
	local after = lead ~= nil and lead:IsShown() and not outside and not layout.line
	if after then self.nameLead = lead:GetWidth() + 3 end
	self.nameAfter = after and lead or nil
	self:SeatOne()
	name.wornForm = nil   -- two lines are seated again
	if name.shyJustify ~= "LEFT" then
		name.shyJustify = "LEFT"
		name:SetJustifyH("LEFT")
	end
	if layout.first then self:FitCell() end
end

-- Puts a line of a name on its bar by its capitals, as the numbers are by their figures (Plate:Seated), so the two are
-- level. It is as wide as the bar, so the game never ends it in dots. Plate:FitCell keeps it clear of the number.
-- lift: its middle over the bar's. under: it starts at the bar's end, under the icon before the first line.
function Plate:SeatLine(fs, points, lift, under)
	local rect, bar, per = self.rects.health, self.bars.health, self.per
	if L.Letters() then points = math.floor(points * GAME_NAME + 0.5) end
	local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
	local _, _, foot, tall = Ink.Of(Ink.File("name"), points, L.NAMES.flags, scale, true)
	local rise = Ink.Rise(rect, self.useOrigin and self.originY or 0, lift, foot, tall, per)
	local clear = self.clearL or 0
	Pin(fs, "LEFT", bar, "LEFT", L.TEXT_INSET + clear + (under and 0 or self.nameLead or 0), rise)
	Pin(fs, "RIGHT", bar, "RIGHT", -L.TEXT_INSET - math.max(0, (rect.clear or 0) - clear), rise)
end

function Plate:SeatName()
	local name = self.texts.name
	self:SeatLine(name, name.shyPoints or self.layout.texts.name.size + P.NameBoost(), (self:Lifts()))
end

-- Moves the role icon in front of a party's name to a line. A raid's has a fixed place, as has one in the game's art.
function Plate:SeatRole(lift)
	local role = self.role
	if role and self.nameAfter == role and self.layout.first == true and not self.roleSpot then
		Pin(role, "LEFT", self.bars.health, "LEFT", L.TEXT_INSET + (self.clearL or 0), lift)
	end
end

-- Seats a name that is on one line. self.nameAfter: the icon it starts after, or nil.
function Plate:SeatOne()
	local name, segs = self.texts.name, self.healthSegs
	local lift, second = self:Lifts()
	-- The role icon is beside the number on a second line, unless the group's names have two lines.
	if second then self:SeatRole(P.group.form ~= 2 and second or lift) end
	if self.layout.cell or second then return self:SeatName() end
	self:SeatRole(lift)
	if self.nameAfter then
		Pin(name, "LEFT", self.nameAfter, "RIGHT", 3, 0)
	else
		Pin(name, "LEFT", self.bars.health, "LEFT", L.TEXT_INSET + (self.clearL or 0), lift)
	end
	Pin(name, "RIGHT", segs[#segs], "LEFT", -L.TEXT_SPACING, 0)
end

-- The width kept beside a cell's name for the number, as a factor of its font size: about "-1.4K" in the raid, "-3200" in
-- the party, and "5,200/6,100" while a party's cell shows more than the missing health.
P.LOSS, P.LOST, P.LONG = 2.9, 3.1, 6.2
P.BRIEF = { brief = true, style = "veryshort" }   -- the text options of a sample in a `brief` cell (L.RaidCell)
-- The health texts that are one number.
P.ONE = { missing = true, percent = true, current = true, exactcur = true, smart = true, none = true }

-- The single number a cell shows instead of a longer health or power text.
P.ONLY = { exact = "exactcur", exactall = "exactcur", exactmiss = "missing", both = "current", bothpct = "current", curpct = "current",
	full = "current" }
P.NAMED = 36   -- the least width a party cell keeps for its name beside a long text

-- The room for a cell's name and number together, or nil before the first layout.
function Plate:LineRoom()
	local health = self.rects and self.rects.health
	if not health or self.rects.band then return nil end
	return health[3] - 2 * L.TEXT_INSET - (health.clear or 0) - (self.nameLead or 0)
end

-- `mode`, or one number instead where a longer text would cover the name: in every raid cell, and in a party cell that is
-- too narrow for both.
function Plate:Shorter(mode)
	local only = P.ONLY[mode]
	if not only then return mode end
	local layout, room = self.layout, self:LineRoom()
	if layout.cell then return only end
	local _, second = self:Lifts()
	local long = P.LONG * (self.healthPoints or layout.texts.health.size)
	return room and room < long + (second and 0 or P.NAMED) and only or mode
end

-- The width a cell's name can take, then the width a surname under it can take. They depend on what the number can be,
-- not on the number shown, so a name doesn't change with every hit.
function Plate:NameRoom()
	local layout, room = self.layout, self:LineRoom()
	if not room then return nil end
	local _, second = self:Lifts()
	local kept = P.LOSS
	if not layout.cell then
		local short, mode = self:Says()
		local hover = ns.T.db.powerHover
		if self.hoveredBar == "power" and hover ~= "off" then short, mode = false, self:Shorter(hover) end
		kept = (short or P.ONE[mode]) and P.LOST or P.LONG
	end
	local beside = room - L.TEXT_SPACING - kept * (self.healthPoints or layout.texts.health.size)
	-- With the number on a second line, the first one is free. A surname starts under the icon, not after it.
	return second and room or beside, beside + (self.nameAfter and self.nameLead or 0)
end

-- Sets the font of a name on its bar, at `points` (default: its layout's size), if it changed.
function Plate:LetterName(points)
	local name, def = self.texts.name, self.layout.texts.name
	points = points or def.size + P.NameBoost()
	if name.shyPoints == points then return end
	P.Letter(name, Font(def.font, points - P.NameBoost()))
	name.shyPoints = points
	-- Setting the font object also set its color.
	local unit = self.unit
	name.shyInk = nil
	if self.sample and not (unit and UnitExists(unit)) then
		name.shyInk = Texts.INK
		name:SetTextColor(Texts.INK[1], Texts.INK[2], Texts.INK[3])
	elseif unit then
		Texts.InkName(name, unit, self.gameFramed)
	end
end

-- One rule for the names in a party's cells: surnames show in every cell or in none. Every cell with a surname votes for
-- the forms in which its whole name fits, and the first form that fits them all is used by all:
--   1  the whole name on one line, about as large as a first name alone
--   2  the first name over the surname, where the bar is high enough. The bar's height sets both sizes. A name that is
--      too wide for them is smaller, in its cell only
--   3  the whole name on one line, smaller, where the bar is too low for two
--   4  the first name alone, each at the size that fits it (P.Pick)
-- A member without a surname doesn't vote and only takes the size. A secret name can't be measured: it takes the form and
-- the size of the others. A vote depends on the cell and its name alone, never on the form in use, so it settles at once.
-- The room for the missing health is always kept, so no name moves when somebody is hurt.
-- P.group: the form in use. points: the size of a name on one line. upper, lower: the sizes of two lines.
P.group = { form = 4 }
-- WHOLE, SMALLER: the least sizes of forms 1 and 3, as factors of the layout's. UPPER: the same for the first line of
-- form 2. LOWER: the second line's size as a factor of the first's. HIGH: the least height of the second line's capitals.
-- NARROWEST: the least size of a line that is too wide.
-- APART, EDGE: the least room between two lines, and over and under them. MOST: the most between them. SPARE: a font's
-- width doesn't follow its size exactly.
P.WHOLE, P.SMALLER, P.UPPER, P.LOWER, P.NARROWEST = 0.88, 0.7, 0.75, 0.72, 11
P.APART, P.EDGE, P.MOST, P.SPARE, P.HIGH = 1.2, 0.8, 3, 0.98, 8.9

-- The largest size up to `most` at which a text `wide` at `size` fits `room`.
function P.Largest(wide, size, room, most)
	if wide <= room and most >= size then return size end
	return math.min(most, math.floor(size * room * P.SPARE / wide))
end

-- How far the middles of two lines are over the health bar's, or nil where they don't fit.
function Plate:TwoLines(upper, lower)
	local health = self.rects and self.rects.health
	if not health or self.rects.band or self.layout.cell then return nil end
	local lift, boost = self.layout.lift or 0, P.NameBoost()
	local high, low = L.Capitals(upper - boost), L.Capitals(lower - boost)
	local free = health[4] - 2 * math.abs(lift) - high - low
	if free < P.APART + 2 * P.EDGE then return nil end
	local gap = math.min(P.MOST, math.max(P.APART, free * 0.4))
	return lift + (low + gap) / 2, lift - (high + gap) / 2
end

-- The largest sizes of two lines for the bar's height, or nil if it is too low. Kept until the height or a font changes.
function Plate:TwoSizes(size)
	local health = self.rects and self.rects.health
	local tall = health and health[4]
	if self.twoTall ~= tall or self.twoSize ~= size or self.twoFace ~= self.lettered then
		self.twoTall, self.twoSize, self.twoFace, self.twoUpper, self.twoLower = tall, size, self.lettered, nil, nil
		for upper = size, math.ceil(size * P.UPPER), -1 do
			local lower, boost = math.floor(upper * P.LOWER + 0.5), P.NameBoost()
			while lower < upper and L.Capitals(lower - boost) < P.HIGH do lower = lower + 1 end
			if self:TwoLines(upper, lower) then
				self.twoUpper, self.twoLower = upper, lower
				break
			end
		end
	end
	return self.twoUpper, self.twoLower
end

-- Measures the parts of a name once at `size`. Returns false if a width is secret, or 0 because the font isn't loaded.
function Plate:MeasureName(size, letter)
	local name = self.texts.name
	local parts = name.shyParts
	if not parts then
		parts = {}
		name.shyParts = parts
	end
	if parts.whole == name.shyWhole and parts.size == size and parts.face == self.lettered then return parts end
	letter(size)
	local wides = {}
	for i, text in ipairs({ name.shyWhole, name.shyGiven, name.shyLast }) do
		Texts.Say(name, text)
		wides[i] = name:GetUnboundedStringWidth()
		if Secret(wides[i]) or wides[i] == 0 then
			Texts.Say(name, name.shyWhole)
			return false
		end
	end
	parts.whole, parts.size, parts.face = name.shyWhole, size, self.lettered
	parts.wide, parts.given, parts.last = wides[1], wides[2], wides[3]
	return parts
end

-- Stores a cell's vote: for form 1 and 3 its largest size, for form 2 the sizes of both lines, or false where the name
-- doesn't fit. Returns whether it changed.
function Plate:Cast(one, two, three, upper, lower)
	local vote = self.vote
	if vote and vote[1] == one and vote[2] == two and vote[3] == three and vote.upper == upper and vote.lower == lower then return false end
	if not vote then
		vote = {}
		self.vote = vote
	end
	vote[1], vote[2], vote[3], vote.upper, vote.lower = one, two, three, upper, lower
	return true
end

function Plate:Vote(size, letter)
	-- The number under the mouse can be longer. That is for this cell alone (Plate:WearName).
	local hovered = self.hoveredBar
	self.hoveredBar = nil
	local room, under = self:NameRoom()
	self.hoveredBar = hovered
	local parts = self:MeasureName(size, letter)
	if not parts then return false end
	local points = P.Largest(parts.wide, size, room, size)
	local upper, lower = self:TwoSizes(size)
	local two = upper ~= nil and P.Largest(parts.given, size, room, upper) >= P.NARROWEST
		and P.Largest(parts.last, size, under, lower) >= P.NARROWEST
	return self:Cast(points >= math.floor(size * P.WHOLE + 0.5) and points, two, points >= math.floor(size * P.SMALLER + 0.5) and points,
		two and upper, two and lower)
end

-- The vote of a cell in the game's art, whose name is on one line at any size.
function Plate:VoteBand(size, room, letter)
	if not self.texts.name.shyLast then
		local had = self.vote ~= nil
		self.vote = nil
		return had
	end
	local parts = self:MeasureName(size, letter)
	if not parts then return false end
	local points = P.Largest(parts.wide, size, room, size)
	return self:Cast(points >= Ink.LEAST and points, false, false, false, false)
end

-- Counts the votes, and writes the names again if the form or a size changed.
function P.Agree()
	local group = P.group
	local form, points, upper, lower = 4, nil, nil, nil
	local voters, secret = 0, false
	local fits1, fits2, fits3 = true, true, true
	local one, three = math.huge, math.huge
	for plate in pairs(named) do
		if plate.awake and plate.layout.first == true and plate.unit and UnitExists(plate.unit) then
			local vote = plate.vote
			if vote then
				voters = voters + 1
				if vote[1] then one = math.min(one, vote[1]) else fits1 = false end
				if vote[3] then three = math.min(three, vote[3]) else fits3 = false end
				if vote[2] then
					upper, lower = math.min(upper or math.huge, vote.upper), math.min(lower or math.huge, vote.lower)
				else
					fits2 = false
				end
			elseif plate.secretName then
				secret = true
			end
		end
	end
	if voters == 0 then
		if secret then return end   -- only secret names now: they keep the form they had
	elseif fits1 then
		form, points = 1, one
	elseif fits2 then
		form = 2
	elseif fits3 then
		form, points = 3, three
	end
	if form ~= 2 then upper, lower = nil, nil end
	if group.form == form and group.points == points and group.upper == upper and group.lower == lower then return end
	group.form, group.points, group.upper, group.lower = form, points, upper, lower
	for plate in pairs(named) do
		-- After a theme change a cell can still be laid out for the game's art, whose rows are gone. Plate:Arrange follows for
		-- each of them and writes the name in the new form.
		local stale = plate.useOrigin and not L.GAME_ROWS[plate.layout.key]
		if plate.awake and not stale and plate.layout.first == true and plate.unit and UnitExists(plate.unit) then
			if plate.rects and plate.rects.band then
				plate:ArrangeName()
			elseif plate.secretName then
				plate:WriteName()
			else
				plate:FitCell()
			end
		end
	end
end

-- The string for a surname under its first name. Made when one is needed.
function Plate:Below()
	local name = self.texts.name
	local fs = name.shyBelow
	if not fs then
		fs = NewText(name:GetParent(), self.layout.texts.name)
		fs:SetWordWrap(false)
		fs:SetJustifyH("LEFT")
		fs:SetAlpha(0.85)
		name.shyBelow = fs
	end
	return fs
end

function Plate:DropSurname()
	local fs = self.texts.name.shyBelow
	if fs and fs:IsShown() then fs:Hide() end
end

-- Sets the font of the surname under a first name, if it changed.
function Plate:LetterSurname(fs, points)
	if fs.shyPoints == points and fs.shyFace == self.lettered then return end
	P.Letter(fs, Font(self.layout.texts.name.font, points - P.NameBoost()))
	fs.shyPoints, fs.shyFace = points, self.lettered
	local ink = self.texts.name.shyInk or Texts.INK   -- setting the font object also set its color
	fs:SetTextColor(ink[1], ink[2], ink[3])
end

-- Seats a name on two lines. The surname's text is already written.
function Plate:SeatTwo(fs, high, low, upper, lower)
	self:LetterName(upper)
	self:LetterSurname(fs, lower)
	self:SeatLine(self.texts.name, upper, high)
	self:SeatLine(fs, lower, low, true)
	self:SeatRole(high)
	fs:Show()
end

-- Writes a party's name as its first name alone.
function Plate:WearFirst(size, room)
	local name = self.texts.name
	if name.wornForm ~= 4 then
		name.wornForm, name.fitOf = 4, nil
		self:DropSurname()
		self:SeatOne()
	end
	return self:PickName(size, room, true)
end

-- Writes a name with a surname in the group's form. Under the mouse the number can be too long for that. Then this cell
-- has the first name alone, until the mouse leaves. Nothing is written or measured while nothing changed, because this
-- runs at every hit and at every step of a resize.
function Plate:WearName(size, room, under)
	local name, group, parts = self.texts.name, P.group, self.texts.name.shyParts
	local form = group.form
	local high, low, upper, lower
	if form == 2 then
		-- The lines are where they are in the other cells, also with a smaller name.
		high, low = self:TwoLines(group.upper, group.lower)
		upper, lower = P.Largest(parts.given, size, room, group.upper), P.Largest(parts.last, size, under, group.lower)
		local over = name.shyOver
		if not high or upper < P.NARROWEST or lower < P.NARROWEST or over and over.whole == name.shyWhole and over.room == room
			and over.under == under and over.upper == group.upper and over.face == self.lettered then form = 4 end
	elseif form ~= 4 and P.Largest(parts.wide, size, room, group.points) < group.points then
		form = 4
	end
	if form == 4 then return self:WearFirst(size, room) end
	local text, points = name.shyWhole, group.points
	if form == 2 then text, points = name.shyGiven, upper end
	if name.wornForm == form and name.wornPoints == points and name.shyPoints ~= nil and name.shySaid == text
		and (form ~= 2 or name.wornLast == name.shyLast and name.wornLow == low and name.wornLower == lower) then
		return
	end
	name.wornForm, name.wornPoints, name.wornLast, name.wornLow, name.wornLower = form, points, name.shyLast, low, lower
	name.fitOf = nil
	Texts.Say(name, text)
	if form == 2 then
		local fs = self:Below()
		Texts.Say(fs, name.shyLast)
		-- The sizes were worked out from ones measured at another size.
		self:LetterName(upper)
		while upper > P.NARROWEST and name:GetUnboundedStringWidth() > room do
			upper = upper - 1
			self:LetterName(upper)
		end
		self:LetterSurname(fs, lower)
		while lower > P.NARROWEST and fs:GetUnboundedStringWidth() > under do
			lower = lower - 1
			self:LetterSurname(fs, lower)
		end
		if name:GetUnboundedStringWidth() > room or fs:GetUnboundedStringWidth() > under then
			-- Kept, so that it isn't measured again at every hit.
			local over = name.shyOver or {}
			name.shyOver = over
			over.whole, over.room, over.under, over.upper, over.face = name.shyWhole, room, under, group.upper, self.lettered
			return self:WearFirst(size, room)
		end
		return self:SeatTwo(fs, high, low, upper, lower)
	end
	self:DropSurname()
	self:LetterName(points)
	-- The size was worked out from one measured at another size.
	while points > Ink.LEAST and name:GetUnboundedStringWidth() > room do
		points = points - 1
		self:LetterName(points)
	end
	self:SeatOne()
end

-- Writes both parts of a secret name if the group shows surnames. Texts.WriteName has written the first name.
function Plate:WriteSecret()
	local name, group = self.texts.name, P.group
	self.vote, name.wornForm = nil, nil
	self:DropSurname()
	self:LetterName(group.upper or group.points)
	self:SeatOne()
	if group.form == 4 then return end
	local given, last = UnitName(self.unit)
	if not Secret(last) and (last == nil or last == "") then return end
	if group.form == 2 then
		local high, low = self:TwoLines(group.upper, group.lower)
		if not high then return end
		local fs = self:Below()
		Texts.SayFormatted(fs, "%s", last)
		return self:SeatTwo(fs, high, low, group.upper, group.lower)
	end
	Texts.SayFormatted(name, "%s" .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. "%s", given, last)
end

-- P.Pick for the name on its bar. The outcome is kept for the range of rooms in which it is the same.
function Plate:PickName(size, room, only)
	local name = self.texts.name
	local whole = name.shyWhole
	if name.fitOf == whole and name.fitWith == name.shyShort and name.pickSize == size and name.shySaid == name.fitTo
		and room >= name.fitLeast and room < name.fitBelow then
		return
	end
	local _, from, below = P.Pick(name, size, room, P.SMALL, P.SMALL, self:Letterer(), self.lettered, only)
	name.fitOf, name.fitWith, name.fitTo, name.fitLeast, name.fitBelow = whole, name.shyShort, name.shySaid, from, below
	name.pickSize = size
	local _, second = self:Lifts()
	if self.layout.cell or second then self:SeatName() end   -- another size has its capitals elsewhere
end

function Plate:Letterer()
	local name = self.texts.name
	local letter = name.pickLetter
	if not letter then
		letter = function(points) self:LetterName(points) end
		name.pickLetter = letter
	end
	return letter
end

-- Fits a name of a group's cell to its room. A raid's cell has the first name alone, at the size that fits. A party's
-- follows P.Agree.
function Plate:FitCell()
	local name, group = self.texts.name, P.group
	local room, under = self:NameRoom()
	if not room then return end
	local party = self.layout.first == true
	if not name.shyWhole then return self:LetterName(party and (group.upper or group.points) or nil) end
	local size = self.layout.texts.name.size + P.NameBoost()
	if party and name.shyLast then
		if self:Vote(size, self:Letterer()) then P.Agree() end
		if self.vote then self:WearName(size, room, under) end
		return
	end
	if self.vote then
		self.vote = nil
		P.Agree()
	end
	if name.shyBelow then self:DropSurname() end
	-- SeatOne puts the role icon elsewhere while the group's names have two lines.
	local worn = party and group.form == 2 and 0 or nil
	if name.wornForm ~= worn then
		name.wornForm, name.fitOf = worn, nil
		self:SeatOne()
	end
	self:PickName(party and math.min(size, group.upper or group.points or size) or size, room)
end

function Plate:UpdateRole()
	local glyph = self.role
	if not glyph then return end
	local unit = self.unit
	local role, leads = UnitGroupRolesAssigned(unit), UnitIsGroupLeader(unit)
	if Secret(role) then role = nil end
	if Secret(leads) then leads = false end
	local art = role and ROLE_ART[role]
	-- A layout may limit the icon to some roles (`roles`). The rest, and a leader with none, get nothing.
	local only = self.layout.roles
	local cell = self.layout.cell
	if only then
		if not (role and only[role]) then art = nil end
		if not art and not cell then leads = false end
	end
	-- A raid cell's main tank and main assist get the game's icon. Else a leader gets the crown, an assistant its mark.
	local assists = false
	if cell then
		local duty = Units.Standing(unit)
		if duty then art = DUTY_ART[duty] end
		self.tank = duty == "MAINTANK" or role == "TANK"
		if not art and not leads then
			assists = UnitIsGroupAssistant(unit)
			if Secret(assists) then assists = false end
		end
		if self.layout.brief then art, leads, assists = nil, false, false end   -- the name needs the room
	end
	-- In the art's place the icon isn't tinted, and the crown is a mark (Plate:UpdateMarks).
	local plain = self.roleSpot ~= nil
	if plain then leads, assists = false, false end
	-- Skips an icon and tint already set, since the raid roster updates every cell often.
	if art then
		local ink = (plain and WHITE) or (leads and GOLD) or Texts.INK
		if glyph.art ~= art then
			glyph.art = art
			L.SetAtlas(glyph, art)
			glyph:SetDesaturated(not plain)
		end
		if glyph.r ~= ink[1] or glyph.g ~= ink[2] or glyph.b ~= ink[3] then
			glyph.r, glyph.g, glyph.b = ink[1], ink[2], ink[3]
			glyph:SetVertexColor(ink[1], ink[2], ink[3])
		end
	elseif leads or assists then
		local icon = leads and LEADER_ICON or ASSIST_ICON
		if glyph.art ~= icon then
			glyph.art, glyph.r = icon, nil
			glyph:SetTexture(icon)
			glyph:SetTexCoord(0.1, 0.84, 0.14, 0.88)
			glyph:SetDesaturated(false)
			glyph:SetVertexColor(1, 1, 1)
		end
	end
	local shown = (art ~= nil or leads or assists) and true or false
	if shown ~= glyph:IsShown() then
		glyph:SetShown(shown)
		self:ArrangeName()
	end
end

-- Faded while out of range. In combat the game answers with a secret and sets the alpha itself.
function Plate:UpdateReach()
	if not self.layout.signals then return end
	local owner = self.owner
	-- You're never out of your own range, though the game answers "not in range" for you.
	if self.unit == "player" or self.me then
		owner:SetAlpha(1)
		return
	end
	local near, checked = UnitInRange(self.unit)
	if Secret(near, checked) then
		owner:SetAlphaFromBoolean(near, 1, FAR)
	else
		owner:SetAlpha((checked and not near) and FAR or 1)
	end
end

-- Aggro: the game's threat situation 2 or 3.
function Plate:Hunted()
	if not self.alarm then return false end
	local threat = UnitThreatSituation(self.unit)
	return not Secret(threat) and threat ~= nil and threat >= 2
end

-- The test party: an empty seat shows sample member `s` (Frames.lua's F.SAMPLES; nil ends it), drawn with the
-- plate's regions. A seat with a real member shows that member. Only our regions change, so it's safe in combat.
function Plate:Sample(s)
	self.sample = s
	if not s or (self.unit and UnitExists(self.unit)) then return end
	local bars, cell = self.bars, self.layout.cell
	if cell and bars.power and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	Tell(bars.health, s.hp, s.max)
	local r, g, b, mr, mg, mb = Units.Tone(Units.ClassRGB(s.class))
	if self.toned then self.toned[1] = nil end   -- the next unit sets its colors again
	if self:Dark() then
		self:WearDark(r, g, b)
	else
		if self.gameFill then bars.health:SetStatusBarColor(1, 1, 1) else bars.health:SetStatusBarColor(r, g, b) end
		bars.health.trough:SetVertexColor(mr, mg, mb, MISSING_ALPHA)
	end
	if bars.power and self.rects.power then
		Tell(bars.power, not s.dead and s.power or 0, s.powerMax or 1)
		if self.gameFill then
			self:FillWith(bars.power, PowerFill(L.Atlas(self.gameFill), SAMPLE.power[s.powerType or 0] or "MANA"))
			Plain(bars.power)
		else
			Hue(bars.power, Theme.Power(s.powerType or 0))
		end
	end
	self.shieldAt, self.shieldOf = nil, nil   -- the next unit sets its shield again
	self:TellShield(s.shield or 0, s.max)
	if self.role then
		local only = self.layout.roles
		local art = s.role and (not only or only[s.role]) and ROLE_ART[s.role] or nil
		local plain = self.roleSpot ~= nil
		local leads = not plain and s.leads and (art or not only or cell) and true or false
		if self.layout.brief then art, leads = nil, false end
		if art then
			L.SetAtlas(self.role, art)
			self.role:SetDesaturated(not plain)
			local ink = (plain and WHITE) or (leads and GOLD) or Texts.INK
			self.role:SetVertexColor(ink[1], ink[2], ink[3])
		elseif leads then
			self.role:SetTexture(LEADER_ICON)
			self.role:SetTexCoord(0.1, 0.84, 0.14, 0.88)
			self.role:SetDesaturated(false)
			self.role:SetVertexColor(1, 1, 1)
		end
		local shown = art ~= nil or leads
		self.role.art, self.role.r = nil, nil   -- the next unit sets its icon again
		if shown ~= self.role:IsShown() then
			self.role:SetShown(shown)
			self:ArrangeName()
		end
	end
	self.tank = cell and s.role == "TANK" or nil
	local short, mode = self:Says()
	Texts.WriteSample(self.texts.name, self.healthSegs, s, not self.layout.first and self.layout.nameLimit or nil, short, mode, cell,
		self.layout.brief and P.BRIEF or nil)
	if self.layout.first then self:FitCell() end
	if self.layout.short and self.hoveredBar == "power" and ns.T.db.powerHover ~= "off" and not s.dead then
		Texts.WriteSamplePower(self.healthSegs, s, self:Shorter(ns.T.db.powerHover))
	end
	-- Hurt-only health text, as in Plate:HurtOnly. Hovering reveals it.
	local hovered = (self:HealthHovered() and (self.layout.short and ns.T.db.cell.hover ~= "off" or ns.T.db.healthHover ~= "off"))
		or (self.layout.short and self.hoveredBar == "power" and ns.T.db.powerHover ~= "off")
	local hidden = ns.T.db.hurtOnly == true and not hovered and not self.layout.short and s.hp >= s.max
	if self.saidHidden ~= hidden then
		self.said:SetAlpha(hidden and 0 or 1)
		self.saidHidden = hidden
	end
	local others, mine = self.heals[1], self.heals[2]
	self.healChain = s.heal ~= nil
	self:HangHeals()
	if s.heal then self:FillHeal(others, s.heal, s.max) else self:DropHeal(others) end
	if s.mine then
		self:FillHeal(mine, s.mine, s.max)
	else
		self:DropHeal(mine)
	end
	self.chip:Hide()
	self.memory.health, self.memory.shown = nil, nil
	for _, mark in pairs(self.marks) do
		mark.on = false
		mark:Hide()
	end
	self.markIndex = nil
	-- A raid sample may show what combat brings: a raid mark, aggro, out of range.
	local m = self.marks
	if cell and m.raidTarget and s.mark then
		SetRaidTargetIconTexture(m.raidTarget, s.mark)
		m.raidTarget.on = true
		m.raidTarget:Show()
	end
	-- In art with a separate crown mark, show it on the sample group leader.
	local crowned = self.roleSpot ~= nil and s.leads and m.leader and self.wants.leader
	if crowned then
		self:Crown()
		m.leader:SetAlpha(1)
		m.leader:Show()
	end
	if (cell or crowned) and m.raidTarget then
		self.markBits = nil
		self:ArrangeMarks()
	end
	local hunted = s.threat == true
	-- Art with a `flash` shows aggro with that instead.
	local lit = self.gameFramed and self.gameDef.flash ~= nil
	if lit and ns.Glow then ns.Glow.Sample(self, hunted and SAMPLE.threat or 0) end
	if self.alarm then self:Alarm(hunted and not self.tank and not lit) end
	local edge = hunted and EMBER or Skin.colors.metal
	if self.edgeColor ~= edge then
		self.edgeColor = edge
		UI.SetBorder(self.house, edge)
	end
	if self.brackets then
		self.bracketLit = nil
		for _, bracket in ipairs(self.brackets) do bracket:SetAlpha(0) end
	end
	self.owner:SetAlpha(s.far and FAR or 1)
	if self.portrait and ns.Portrait then ns.Portrait.Draw(self) end
end

-- Returns the room at the health bar's end for a party member's pet, or nil.
function Plate:PetTrim()
	local pet = self.petUnit
	if pet and ns.T.db.units.partypet and UnitExists(pet) then
		local sliver = L.LAYOUTS.sliver
		return sliver.width + sliver.gap
	end
	return nil
end

-- A party member's pet: a bar of its health at the end of its owner's cell, and a button to target it.

local Sliver = {}
Sliver.__index = Sliver

local PET = Units.FRIENDLY   -- a friendly unit's color

function P.CreateSliver(owner)
	local self = setmetatable({ owner = owner }, Sliver)
	local bar = CreateFrame("StatusBar", nil, owner)
	bar:SetAllPoints()
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture(SOLID)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local r, g, b, mr, mg, mb = Units.Tone(PET[1], PET[2], PET[3])
	bar:SetStatusBarColor(r, g, b)
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	bar.trough:SetColorTexture(mr, mg, mb, MISSING_ALPHA)
	self.bar = bar
	self.owner = owner
	self.events = CreateFrame("Frame", nil, owner)
	self.events.plate = self
	self.events:SetScript("OnEvent", Heard)
	plates[#plates + 1] = self
	return self
end

local SLIVER = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_PET = true, GROUP_ROSTER_UPDATE = true }

-- L.PetFrame's values if the party uses game art with a pet frame. nil if pets are a bar at the end of the cell.
function P.PetFrame()
	if P.Worn("party", "border") ~= "game" then return nil end
	return L.PetFrame()
end
-- The room that frame takes under every party cell while party pets are on, in layout units.
function P.PetFoot()
	if not ns.T.db.units.partypet or P.Worn("party", "border") ~= "game" then return 0 end
	return L.PetFoot()
end

-- Sets the bar's fill: the art's fill if there is one and its file is loaded, else a plain color.
function Sliver:Fill()
	local bar, def = self.bar, self.dressed
	local atlas = def and def.health.fill
	local own = atlas and Theme.StyleArt("frames", atlas)
	if own then
		local refill = self.refill
		if not refill then
			refill = function() self:Fill() end
			self.refill = refill
		end
		if Shy.Load.Art(own[1], nil, refill) then return Plate.FillOwn(self, bar, atlas, false) end
	end
	P.Disown(bar)
	if atlas and not own then
		bar:SetStatusBarTexture(atlas)
		bar:SetStatusBarColor(1, 1, 1)
	else
		bar:SetStatusBarTexture(SOLID)
		bar:SetStatusBarColor(Units.Tone(PET[1], PET[2], PET[3]))
	end
end

-- Updates the pet's portrait. Only the game's art has one.
function Sliver:Picture()
	local pic, unit = self.pic, self.unit
	if pic and self.dressed and unit and UnitExists(unit) then SetPortraitTexture(pic, unit, true) end
end

-- Sets the pet up as a small frame with the game's art, or as a bar at the end of the cell if `def` is nil.
-- `def` is the art's `pet` table, `k` our units per game unit (both from L.PetFrame).
function Sliver:Dress(def, k)
	local owner, bar = self.owner, self.bar
	self.dressed, self.dressedK = def, k
	bar:ClearAllPoints()
	if not def then
		bar:SetAllPoints()
		bar:SetOrientation("VERTICAL")
		bar.trough:Show()
		if self.holder then self.holder:Hide() end
		return self:Fill()
	end
	local holder = self.holder
	if not holder then
		holder = CreateFrame("Frame", nil, owner)
		holder:SetAllPoints()
		holder:SetFrameLevel(owner:GetFrameLevel())
		self.holder = holder
		self.art = holder:CreateTexture(nil, "ARTWORK")
		local pic = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
		pic.back = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
		pic.back:SetColorTexture(0, 0, 0, 1)
		pic.back:SetAllPoints(pic)
		pic.mask = holder:CreateMaskTexture()
		pic:AddMaskTexture(pic.mask)
		pic.back:AddMaskTexture(pic.mask)
		self.pic = pic
	end
	holder:Show()
	local a, p, h = def.art, def.portrait, def.health
	local art = self.art
	local width, height = L.AtlasSize(a[1])
	art:SetShown(width ~= nil)
	if width then
		L.SetAtlas(art, a[1])
		if UI.ForeverTint then UI.ForeverTint(art) end
		art:SetSize(width * a[4] * k, height * a[4] * k)
		art:ClearAllPoints()
		art:SetPoint("TOPLEFT", owner, "TOPLEFT", a[2] * k, -a[3] * k)
	end
	local pic = self.pic
	pic:ClearAllPoints()
	pic:SetPoint("TOPLEFT", owner, "TOPLEFT", p[1] * k, -p[2] * k)
	pic:SetSize(p[3] * k, p[3] * k)
	local _, _, file = L.AtlasSize(p[4])
	if file and not L.OwnArt(p[4]) then pic.mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") end
	L.SetAtlas(pic.mask, p[4], false, "CLAMPTOBLACKADDITIVE")
	pic.mask:SetAllPoints(pic)
	bar:SetPoint("TOPLEFT", owner, "TOPLEFT", h[1] * k, -h[2] * k)
	bar:SetSize(h[3] * k, h[4] * k)
	bar:SetOrientation("HORIZONTAL")
	bar.trough:Hide()
	self:Fill()
	self:Picture()
end

function Sliver:SetUnit(unit)
	self:Sleep()
	self.unit = unit
	local seat = unit:match("^partypet(%d)$")
	self.master = seat and "party" .. seat or nil
	local shown = self.owner:IsVisible()
	if Secret(shown) or shown then self:Wake() end
	self:Update()
end

function Sliver:Wake()
	local unit = self.unit
	if self.awake or not unit then return end
	self.awake = true
	self.events:RegisterUnitEvent("UNIT_HEALTH", unit)
	self.events:RegisterUnitEvent("UNIT_MAXHEALTH", unit)
	self.events:RegisterUnitEvent("UNIT_PORTRAIT_UPDATE", unit)
end

function Sliver:Sleep()
	if not self.awake then return end
	self.awake = nil
	self.events:UnregisterAllEvents()
end

function Sliver:Shown()
	self:Picture()
end

function Sliver:OnEvent(event)
	if event == "UNIT_PORTRAIT_UPDATE" then return self:Picture() end
	if SLIVER[event] then self:Update() end
end

function Sliver:Update()
	local unit = self.unit
	if not unit or not UnitExists(unit) then return end
	Tell(self.bar, UnitHealth(unit), UnitHealthMax(unit))
end

function Sliver:Arrange()
	local _, _, _, _, def, k = P.PetFrame()
	if def ~= self.dressed or k ~= self.dressedK then self:Dress(def, k) end
end

function Sliver:ArrangeSeen()
	self:Arrange()
	return true
end

function Sliver:Seen()
end
