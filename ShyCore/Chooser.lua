-- Shy.Chooser: choosing a theme, one flow wherever it is asked (the setup window's Theme page, the /shy
-- window's Theme room). A theme is its parts: a look, a color (one, or a gradient), a font, the bars'
-- fill and the icons' frames, your health's color and the look's own options. A preset is all of them picked to
-- go together; a part changed after makes the theme your own. Every pick goes on at once, so the screen, the
-- window and everything drawn here show it as it is made.
--
--   Chooser.Preview(parent, width, height)   the HUD in what is worn, standing in the looks' scene: a unit's plate,
--                                            a bar of buttons, two buttons and a chat window with its typing row
--   Chooser.Summary(parent, width)           the theme worn, in words: its preset (or your own) and every part
--   Chooser.Gallery(parent, width, opts)     the presets as cards, each in its own look, color, bars, frames and
--                                            font, your own mix first, in kinds that fold; found by words and by
--                                            look:, group: and color:; opts.perRow, opts.height (a scroll area)
--   Chooser.Part(key, parent, width, opts)   one part's controls, keys in Chooser.PARTS; opts.background: the
--                                            Background slider with the look's options
--   Chooser.PARTS                            { key, name } in the order they are asked
--   Chooser.Room(parent, width, room, opts)  the whole flow in one place: the presets and every part, a tab each
-- Every frame has :Refresh() and refreshes itself when any part changes while it shows, and as it comes up.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local Skin, Slot = Shy.Skin, Shy.Slot
local C = UI.colors
local floor, max = math.floor, math.max

local Chooser = {}
Shy.Chooser = Chooser

local CARD_SCENE, CARD_GAP = 64, 12 -- a preset card's scene, and between cards
local CARD_WIDE = 190                -- the widest a preset card grows: past it, a row takes another
local LOOK_SCENE = 56               -- a look card's scene in the Look part
local COLUMN, COL_GAP = 260, 16     -- a part's controls: two columns (narrower on a page without the room for both)
local function Column(width) return math.min(COLUMN, floor((width - COL_GAP) / 2)) end
local NARROW = 600                  -- a page under that wide: the presets three to a row
local ROW_GAP = 14                  -- between rows of controls
local HUES = 36                     -- swatches along the hue slider
local TRACK = UI.colors.track   -- a bar's empty track

-- Every part's change, as the core tells it. `told.stamp` moves on at each: what was drawn for a stamp holds
-- until it moves.
local EVENTS = { "SHY_THEME", "SHY_BAR", "SHY_SLOT_STYLE", "SHY_HEALTH", "SHY_FONT" }
local told = { stamp = 0 }
for _, event in ipairs(EVENTS) do
	Shy:On(event, function()
		told.stamp = told.stamp + 1
		if Shy.HubBriefStale then Shy.HubBriefStale("theme") end
	end)
end
local function Follow(f)
	for _, event in ipairs(EVENTS) do
		Shy:On(event, function()
			if f:IsVisible() then f:Refresh() end
		end)
	end
	f:HookScript("OnShow", function(self) self:Refresh() end)
end

-- Words

local function Named(list, key, field)
	for _, item in ipairs(list) do
		if (item.key or item.value) == key then return item[field or "name"] end
	end
end

local function FontName(key)
	return Theme.FONTS and Named(Theme.FONTS, key or (Theme.Font and Theme.Font())) or nil
end

-- The color worn, in a few words.
local function ColorWords()
	if Theme.Gradient() then
		local key = Theme.GradientPick()
		return key ~= "own" and Named(Theme.GRADIENTS, key) or "A gradient of your own"
	end
	local pick = Theme.Pick()
	if pick == "custom" then return "Your own color" end
	return Named(Theme.Picks(), pick, "text") or "Your own color"
end

-- A preset's color in a few words, as they follow its look's name: a gradient by its name, a color in lower case.
local function PresetColorWords(preset)
	if preset.gradient then
		local named = Named(Theme.GRADIENTS, preset.gradient)
		return (named and named ~= preset.name) and named or "a gradient"
	end
	if preset.accent == "class" then return "your class color" end
	return ((Named(Theme.Picks(), preset.accent, "text") or ""):gsub("^%u", string.lower))
end

-- A preset's color as a ramp (one stop for one color), cached per preset.
local presetRamps, presetAccents = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })

local function PresetRamp(preset)
	local cached = presetRamps[preset]
	if cached then return cached end
	if preset.gradient then
		for _, item in ipairs(Theme.GRADIENTS) do
			if item.key == preset.gradient then
				presetRamps[preset] = item.ramp
				return item.ramp
			end
		end
	end
	local r, g, b
	if preset.accent == "class" then
		local class = UnitClassBase("player")
		local color = class and Shy.ClassColor(class)
		if color then r, g, b = color.r, color.g, color.b end
	else
		r, g, b = Theme.PresetColor(preset.accent)
	end
	local fallback = not r
	if fallback then r, g, b = Theme.Accent() end
	local h, s, l = Theme.ToHSL(r, g, b)
	local ramp = { stops = { { at = 0, h = h, s = s, l = l } }, mids = {} }
	if not fallback then presetRamps[preset] = ramp end
	return ramp
end

-- A preset's own accent for a card drawn in it: its color, a ramp's middle, cached per preset.
local function PresetAccent(preset)
	local cached = presetAccents[preset]
	if cached then return cached end
	local ramp = PresetRamp(preset)
	local r, g, b = Theme.Grad.Sample(ramp, 0.5)
	local fn = function() return r, g, b end
	if presetRamps[preset] then presetAccents[preset] = fn end
	return fn
end

-- A ramp shown as a swatch: the gradient editor's ramp, or one flat color where it isn't loaded or for solid presets.
local function SolidSetRamp(self, ramp)
	local stop = ramp.stops[1]
	self.tex:SetColorTexture(Theme.HueColor(stop.h, stop.s, stop.l))
end
local function Swatch(parent, width, height, solid)
	if not solid and UI.GradientRamp then return UI.GradientRamp(parent, width, height) end
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	local t = f:CreateTexture(nil, "ARTWORK")
	t:SetAllPoints()
	f.tex = t
	f.SetRamp = SolidSetRamp
	return f
end

-- The preview

-- A bar in a piece: its dark track, its fill the bars' design in use, tinted by `color` (a function).
local function Bar(owner, y, h, value)
	local track = owner:CreateTexture(nil, "ARTWORK")
	track:SetPoint("TOPLEFT", 8, -y)
	track:SetPoint("TOPRIGHT", -8, -y)
	track:SetHeight(h)
	track:SetColorTexture(TRACK[1], TRACK[2], TRACK[3], TRACK[4])
	local bar = CreateFrame("StatusBar", nil, owner)
	bar:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", -1, 1)
	Skin.HatchBar(bar)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(value)
	return bar
end

-- A piece's words on its header's middle, named its title as a real piece's are (a look may set them off).
local function Title(panel, text)
	local fs = UI.TitleText(panel, text, UI.HEAD.piece.text)
	UI.OnHead(fs, "LEFT", panel, "LEFT", UI.HEAD.piece.pad)
	if panel.shyLook then UI.LookTitle(panel.shyLook, fs, true) end
	return fs
end

local CHAT_LINES = {
	{ "[Trade] ", "Selling Linen Cloth x20" },
	{ "[Guild] ", "Anyone for Ragefire?" },
	{ "Kaito: ", "lfg Wailing Caverns" },
	{ "", "You receive loot: Copper Ore x3" },
	{ "[Party] ", "Pulling after this drink" },
}
local CHAT_FOOT = 24   -- the chat window's typing row

function Chooser.Preview(parent, width, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	UI.Skin(f)
	-- The world: dusk sky to a hazy horizon, the ground falling dark, as the looks' cards have it.
	local SC = UI.SCENE
	local scene = CreateFrame("Frame", nil, f)
	scene:SetPoint("TOPLEFT", 1, -1)
	scene:SetPoint("BOTTOMRIGHT", -1, 1)
	scene:SetClipsChildren(true)
	local sky = scene:CreateTexture(nil, "BACKGROUND")
	sky:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(sky, "VERTICAL", SC.haze[1], SC.haze[2], SC.haze[3], 1, SC.sky[1], SC.sky[2], SC.sky[3], 1)
	sky:SetPoint("TOPLEFT")
	sky:SetPoint("TOPRIGHT")
	sky:SetHeight(height * 0.5)
	local ground = scene:CreateTexture(nil, "BACKGROUND")
	ground:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(ground, "VERTICAL", SC.deep[1], SC.deep[2], SC.deep[3], 1, SC.ground[1], SC.ground[2], SC.ground[3], 1)
	ground:SetPoint("TOPLEFT", sky, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT")
	-- The card's hairline over the scene and everything in it.
	local rim = CreateFrame("Frame", nil, f)
	rim:SetAllPoints()
	rim:SetFrameLevel(f:GetFrameLevel() + 30)
	for _, edge in ipairs(f.shyEdges) do edge:SetParent(rim) end

	local m = 14
	local colW = floor((width - 3 * m) / 2)
	local strip = UI.HEAD_STRIP

	-- A unit's plate: your name on its header, health and power under.
	local plate = CreateFrame("Frame", nil, scene)
	plate:SetSize(colW, strip + 34)
	plate:SetPoint("TOPLEFT", m, -m)
	UI.Panel(plate, { title = strip, cap = true, facets = false, hud = true })
	f.name = Title(plate, UnitName("player") or "")
	local health = Bar(plate, strip + 6, 12, 0.78)
	local power = Bar(plate, strip + 20, 7, 0.55)

	-- A bar of buttons in the console's housing, sunk where the look sinks content.
	local PAD, SLOTS, SLOT_GAP = 8, 6, 4
	local each = floor((colW - 2 * PAD - (SLOTS - 1) * SLOT_GAP) / SLOTS)
	local console = CreateFrame("Frame", nil, scene)
	console:SetSize(colW, each + 2 * PAD)
	console:SetPoint("TOPLEFT", plate, "BOTTOMLEFT", 0, -12)
	UI.Panel(console, { cap = true, facets = false, hud = true })
	if console.shyLook then UI.LookContent(console.shyLook, { PAD, PAD, PAD, PAD }) end
	f.slots = {}
	for i = 1, SLOTS do
		local holder = CreateFrame("Frame", nil, console)
		holder:SetSize(each, each)
		holder:SetPoint("TOPLEFT", PAD + (i - 1) * (each + SLOT_GAP), -PAD)
		local icon = holder:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		local picture = GetActionTexture(i)
		if picture then icon:SetTexture(picture) else icon:Hide() end
		f.slots[i] = Slot.New(holder, { icon = picture and icon or nil, hover = false })
	end

	-- Two buttons in the look's make: the one that goes ahead, and the other.
	local half = floor((colW - 8) / 2)
	f.yes = UI.Button(scene, "Accept", half, function() end)
	f.yes:SetPoint("TOPLEFT", console, "BOTTOMLEFT", 0, -14)
	if f.yes.SetPrimary then f.yes:SetPrimary(true) end
	f.no = UI.Button(scene, "Decline", half, function() end)
	f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)

	-- A chat window: its tab's name on the header, a few lines, and the typing row along its foot.
	local chat = CreateFrame("Frame", nil, scene)
	chat:SetPoint("TOPLEFT", plate, "TOPRIGHT", m, 0)
	chat:SetPoint("BOTTOMRIGHT", -m, m)
	UI.Panel(chat, { title = strip, cap = true, facets = false, hud = true })
	Title(chat, "General")
	if chat.shyLook then UI.LookZones(chat.shyLook, nil, CHAT_FOOT) end
	local y = strip + 8
	for _, line in ipairs(CHAT_LINES) do
		local fs = UI.Words(chat, UI.TextFont(UI.TYPE.note), C.text, { wrap = false })
		fs:SetPoint("TOPLEFT", 9, -y)
		fs:SetPoint("RIGHT", chat, "RIGHT", -8, 0)
		fs:SetText(line[1] == "" and line[2] or (UI.Wrap(C.dim, line[1]) .. line[2]))
		y = y + 15
	end
	local seam = chat:CreateTexture(nil, "ARTWORK")
	seam:SetHeight(1)
	seam:SetPoint("BOTTOMLEFT", 4, CHAT_FOOT)
	seam:SetPoint("BOTTOMRIGHT", -4, CHAT_FOOT)
	Theme.Paint(seam, C.border, UI.RULE.line)
	local typing = UI.Words(chat, UI.TextFont(UI.TYPE.note), C.text)
	typing:SetPoint("BOTTOMLEFT", 9, (CHAT_FOOT - 11) / 2)
	typing:SetText("Say: on my way|")
	f.plate, f.console, f.chat = plate, console, chat

	function f:Refresh()
		-- The bars' colors: your health's and your accent (a gradient's, where the bar stands).
		Theme.Tint(health:GetStatusBarTexture(), function() return Skin.HealthRGB() end)
		Theme.Tint(power:GetStatusBarTexture(), Theme.Accent)
	end
	Follow(f)
	f:Refresh()
	return f
end

-- The summary

local SUMMARY_ROWS = { { "look", "Look" }, { "color", "Color" }, { "font", "Font" }, { "text", "Text" }, { "bar", "Bars" }, { "slot", "Icon frames" },
	{ "health", "Your health" } }

local function PartWords(key)
	local look = Theme.Look()
	if key == "look" then return UI.LOOK_NAMES[look] end
	if key == "color" then return ColorWords() end
	if key == "font" then return FontName() end
	if key == "text" then return Named(Theme.TEXTS, Theme.TextEffect(), "name") end
	if key == "bar" then return Skin.BarFor(look).name end
	if key == "slot" then return Slot.StyleFor(look).name end
	if key == "health" then return Named(Skin.HealthPicks(), Skin.HealthColor(), "text") or "Your own color" end
end

function Chooser.Summary(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	-- (The brand's words in the theme's font, not a header's: a look's header lettering is for its own strip.)
	f.title = UI.Text(f, "", UI.TYPE.heading, true, C.head)
	UI.HeadInk(f.title, "lead")
	f.title:SetPoint("TOPLEFT")
	f.words = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	f.words:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
	f.words:SetWidth(width)
	f.words:SetWordWrap(true)
	f.rows = {}
	local labelW = 96
	for i, row in ipairs(SUMMARY_ROWS) do
		local label = UI.Text(f, row[2], UI.TYPE.body, false, C.dim)
		local value = UI.Text(f, "", UI.TYPE.body, false, C.text)
		value:SetWidth(width - labelW)
		value:SetWordWrap(false)
		f.rows[i] = { key = row[1], label = label, value = value }
	end
	function f:Refresh()
		local worn = Theme.PresetWorn()
		local preset = worn ~= "own" and Named(Theme.PRESETS, worn, "desc") and worn
		self.title:SetText(preset and Named(Theme.PRESETS, worn) or "Your own")
		self.words:SetText(preset and Named(Theme.PRESETS, worn, "desc") or "Your own mix of a look, a color and a finish.")
		local y = -(self.title:GetStringHeight() + 5 + self.words:GetStringHeight() + 12)
		for _, row in ipairs(self.rows) do
			local said = PartWords(row.key)
			row.label:SetShown(said ~= nil)
			row.value:SetShown(said ~= nil)
			if said then
				row.label:ClearAllPoints()
				row.label:SetPoint("TOPLEFT", 0, y)
				row.value:ClearAllPoints()
				row.value:SetPoint("TOPLEFT", labelW, y)
				row.value:SetText(said)
				y = y - 18
			end
		end
		self:SetSize(width, -y)
	end
	Follow(f)
	f:Refresh()
	return f
end

-- The presets

-- The mix you made, kept when a preset goes on over it, so your own card can put it back.
local ownMix

-- What is worn now, every part: what a page plans, what the window puts back, your own mix.
function Chooser.Snapshot()
	local _, hue, sat, light = Theme.Mode()
	local look = Theme.Look()
	local options = {}
	for _, o in ipairs(Theme.LookOptions(look)) do options[o.key] = Theme.LookOption(look, o.key) end
	return { look = look, bar = Skin.Bar(), slot = Slot.Style(), ground = Slot.Ground(), pick = Theme.Pick(), hue = hue, sat = sat, light = light,
		health = Skin.HealthColor(), healthHSL = { Skin.HealthHSL() }, strength = floor(Theme.Strength() * 100 + 0.5), wells = floor(Slot.WellArt() * 100 + 0.5),
		gradient = Theme.Gradient(), font = Theme.Font and Theme.Font() or nil, options = options,
		text = Theme.TextChosen() or false, textStrength = Theme.TextStrength(),   -- (text false: the look's own)
		frames = Theme.StyleKey("frames") or false, plates = Theme.StyleKey("plates") or false }   -- (false: no unit style)
end

-- Two parts alike, tables by what they hold (a ramp's stops, a color's three numbers).
local function Alike(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not Alike(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- Every part of `t` (Chooser.Snapshot's shape) put on, as one change (Theme.Batch): the screen is restyled once.
-- Only the parts that differ from what is worn go on: putting back a look nobody changed costs nothing.
local function Put(t)
	local now = Chooser.Snapshot()
	for key, value in pairs(t.options or {}) do
		if Theme.LookOption(t.look, key) ~= value then Theme.SetLookOption(t.look, key, value) end
	end
	if t.look and t.look ~= now.look then Theme.SetLook(t.look) end
	if t.bar and t.bar ~= now.bar then Skin.SetBar(t.bar) end
	if t.slot then Slot.SetStyle(t.slot) end
	if t.ground then Slot.SetGround(t.ground) end
	if t.health == "custom" and t.healthHSL then
		if now.health ~= "custom" or not Alike(t.healthHSL, now.healthHSL) then
			Skin.SetHealthHSL(t.healthHSL[1], t.healthHSL[2], t.healthHSL[3])
		end
	elseif t.health and t.health ~= now.health then
		Skin.SetHealthColor(t.health)
	end
	-- The accent: a pick as it is, your own color, or a gradient.
	if t.pick == "custom" then
		if now.pick ~= "custom" or t.hue ~= now.hue or t.sat ~= now.sat or t.light ~= now.light then
			Theme.Set("hue", t.hue, t.sat, t.light)
		end
	elseif t.pick == "gradient" then
		if now.pick ~= "gradient" or not Alike(t.gradient, now.gradient) then Theme.SetGradient(t.gradient) end
	elseif t.pick and t.pick ~= now.pick then
		Theme.SetPick(t.pick)
	end
	if t.strength and t.strength ~= now.strength then Theme.SetStrength(t.strength) end
	if t.wells then Slot.SetWellArt(t.wells) end
	if t.font and Theme.SetFont then Theme.SetFont(t.font) end
	if t.textStrength and t.textStrength ~= now.textStrength then Theme.SetTextStrength(t.textStrength) end
	if t.text ~= nil and t.text ~= now.text then Theme.SetTextEffect(t.text or nil) end
	for _, kind in ipairs(Theme.STYLE_KINDS) do
		if t[kind] ~= nil and t[kind] ~= now[kind] then Theme.SetStyle(kind, t[kind] or nil) end
	end
end
function Chooser.Wear(t)
	Theme.Batch(Put, t)
end

-- A preset put on; the mix worn before it is kept when it was your own.
function Chooser.Pick(key)
	if key == "own" then
		if ownMix then Chooser.Wear(ownMix) end
		return
	end
	if Theme.PresetWorn() == "own" then ownMix = Chooser.Snapshot() end
	Theme.SetPreset(key)
end

-- A card: the preset's look in the scene, its bars, frames and color, its name in its own font.
local cardOpts = { scene = CARD_SCENE, short = true }
local function PresetCard(parent, width, preset)
	-- (Its look's options as the preset has them, not the worn ones: a frame drawn as the preset draws it.)
	local parts = Theme.PresetParts(preset.key)
	cardOpts.accent = PresetAccent(preset)
	cardOpts.options = parts and parts.options or nil
	cardOpts.onClick = function() Chooser.Pick(preset.key) end
	local card = UI.LookCard(parent, width, preset.look, cardOpts)
	card.key = preset.key
	card.name:SetText(preset.name)
	if UI.TitleFace then UI.TitleFace(card.name, UI.TYPE.card, "", preset.font or Theme.FONT) end
	-- (One short line under its name: "your" left out, so it never runs past the card.)
	card.words:SetText(UI.LOOK_NAMES[preset.look] .. ", " .. (PresetColorWords(preset):gsub("^your ", "")))
	card:SetBar(Skin.BarFile(preset.bar, preset.look))
	card:SetSlots(preset.slot)
	card.ramp = Swatch(card, width - 2, 3, preset.gradient == nil)
	card.ramp:SetPoint("TOPLEFT", card.scene, "BOTTOMLEFT", 0, 0)
	card.ramp:SetRamp(PresetRamp(preset))
	UI.Help(card, preset.name, preset.desc)
	return card
end

-- The welcome's picture of your theme (the step's Picture): a card's scene, as the gallery draws it, in what you
-- wear, scaled to `height`. Picks go on as they are made, so what you wear is what the plan holds.
-- The housing's look reaches past its frame by about PICTURE_RIM at its foot; the cooldowns ride PICTURE_OVER over its top.
local PICTURE_RIM, PICTURE_OVER = 6, 10
function Chooser.Picture(parent, width, height)
	local scale = height / CARD_SCENE
	local card = UI.LookCard(parent, floor(width / scale + 0.5), nil, { scene = CARD_SCENE, short = true })
	card:SetScale(scale)
	card:EnableMouse(false)
	card:SetPoint("TOPLEFT")
	card.name:Hide()
	card.words:Hide()
	card.used:Hide()
	-- The housing whole in its well: its foot (and the look's border under it, PICTURE_RIM) clear of the well's
	-- foot, lifted as far as that takes and no further than the cooldowns over it allow. Measured as drawn, a frame
	-- after it is laid out.
	local lift = 0
	local function Seat()
		local pb, pt, wb, wt = card.piece:GetBottom(), card.piece:GetTop(), parent:GetBottom(), parent:GetTop()
		if not (pb and pt and wb and wt) or issecretvalue(pb) or issecretvalue(wb) then return end
		local ps, ws = card.piece:GetEffectiveScale(), parent:GetEffectiveScale()
		local short = (wb * ws + PICTURE_RIM * ps) - pb * ps                  -- how far the foot is under where it should be
		local room = wt * ws - (pt + PICTURE_OVER) * ps                       -- how far it can go up, the cooldowns still in
		local up = math.max(0, math.min(short, room)) / card:GetEffectiveScale()
		if math.abs(up) < 0.5 then return end
		lift = lift + up
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", 0, lift)
	end
	function card:Refresh()
		self.look = Theme.Look()
		UI.SetLook(self.piece, nil)
		self:SetBar(Skin.BarFile(Skin.Bar(), self.look))
		self:SetSlots(Slot.Style())
		C_Timer.After(0, Seat)
	end
	return card
end

-- Your own card: the scene in what you wear (or wore before a preset), first in the gallery.
local function OwnCard(parent, width)
	local card = UI.LookCard(parent, width, nil, { scene = CARD_SCENE, short = true, onClick = function() Chooser.Pick("own") end })
	card.key = "own"
	card.name:SetText("Your own")
	card.ramp = Swatch(card, width - 2, 3)
	card.ramp:SetPoint("TOPLEFT", card.scene, "BOTTOMLEFT", 0, 0)
	UI.Help(card, "Your own", "Your own mix. It stays here when you pick a preset, so you can come back to it.")
	return card
end

-- opts.perRow: the fewest to a row. A wider room (the window maximized) takes more, each no wider than CARD_WIDE:
-- it shows more presets, never the same ones larger.
-- A card is a look's housing with its art: the ones in sight are made as the gallery first shows, CARD_TURN ms of
-- them in that frame and the rest in the frames after, then the row under them a few at a time (CARD_TURN ms a
-- frame, while it shows). Any card that scrolls into sight first is made as it does.
-- Every card is the same size, so where each stands is known before it is made. f.cards[i] makes the one asked for.
local CARD_TURN, CARD_LIMIT = 2, 2
-- The presets' kinds, in order, each by the looks it holds. Your own card and the house's lead.
local GROUPS = {
	{ title = "Yours", house = true },
	{ title = "Default", looks = { native = true, retail = true, heritage = true } },
	{ title = "Metal and leather", looks = { forged = true, riveted = true, stitched = true } },
	{ title = "Scrap and fire", looks = { salvage = true, charred = true } },
	{ title = "Glass and light", looks = { eclipse = true, clear = true, steel = true, terminal = true } },
	{ title = "Comic books", looks = { comic = true } },
	{ title = "Gardens", looks = { grove = true } },
	{ title = "Space", looks = { galaxy = true } },
	{ title = "Holidays", looks = { yule = true, valentine = true, newyear = true } },
	{ title = "More" },
}
local function GroupOf(preset)
	if not preset or preset.house then return 1 end
	for i, group in ipairs(GROUPS) do
		if group.looks and group.looks[preset.look] then return i end
	end
	return #GROUPS
end

local GAL = UI.GALLERY
function Chooser.Gallery(parent, width, opts)
	opts = opts or {}
	local usable = width - (opts.height and 14 or 0)
	local perRow = max(opts.perRow or 3, floor((usable + CARD_GAP) / (CARD_WIDE + CARD_GAP)))
	local each = floor((usable - (perRow - 1) * CARD_GAP) / perRow)
	local step = each + CARD_GAP
	local f = CreateFrame("Frame", nil, parent)
	-- The search at the top right, the cards under it. (opts.head = false: no row of its own, f.search and f.found
	-- the host's to place, as on its tabs' row.)
	local top = opts.head == false and 0 or GAL.SEARCH + GAL.UNDER
	-- (Each caption's caret hangs left of the cards, as every fold's does: the cards' frame starts that far left.)
	local LEAD = UI.FoldHang()
	local area, holder
	local tall, view = 0, opts.height and max(1, opts.height - top)
	-- (settling: sized again or put back where you were, not scrolled by you: what comes into sight is made in turns)
	local InSight, Appear, settling
	if opts.height then
		-- (How far it scrolls, from its own cards: known at once, so a place kept can be put back as it is made.)
		area = UI.ScrollArea(f, width + LEAD, view, { range = function() return max(0, tall - view) end,
			onScroll = function()
				if settling then
					if Appear then Appear() end
				elseif InSight then
					InSight()
				end
			end })
		area:SetPoint("TOPLEFT", -LEAD, -top)
		holder = area.content
	else
		holder = CreateFrame("Frame", nil, f)
		holder:SetPoint("TOPLEFT", -LEAD, -top)
	end
	-- (A preset of a look that isn't there can't be put on, so it isn't offered.) By place: false is your own.
	local offered = { false }
	for _, preset in ipairs(Theme.PRESETS) do
		if UI.LOOK_NAMES[preset.look] then offered[#offered + 1] = preset end
	end
	local groups = {}
	for _, group in ipairs(GROUPS) do groups[#groups + 1] = { title = group.title, all = {}, now = {}, n = 0 } end
	for i, preset in ipairs(offered) do
		local group = groups[GroupOf(preset)]
		group.all[#group.all + 1] = i
	end
	local made, painted = {}, nil   -- painted: the preset the made cards are lit for
	local rows, where, wherePool, strips, count = {}, {}, {}, {}, 0   -- where[i]: { row, col } of a card listed
	made[1] = OwnCard(holder, each)
	local high = made[1]:GetHeight()
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	local folds   -- (made with the list, under; a card placed asks it whether its category just opened)
	-- A card in its place: its row's top, under the row's captions.
	local function Place(i, card)
		local at = where[i]
		card:ClearAllPoints()
		if not at then
			card:Hide()
			return
		end
		card:SetPoint("TOPLEFT", LEAD + at.col * step, -(at.row.y + UI.GalleryCardsAt(at.row)))
		card:Show()
		UI.GalleryFade(folds, at.row, card)
	end
	local function Make(i)
		local card = made[i]
		if card or not offered[i] then return card end
		card = PresetCard(holder, each, offered[i])
		Place(i, card)
		made[i] = card
		if painted ~= nil then card:Paint(card.key == painted) end
		return card
	end
	-- What it is found by: built as something is first typed.
	local index
	local function Index()
		if index then return index end
		index = Shy.Search.New()
		for _, group in ipairs(groups) do
			for _, i in ipairs(group.all) do
				local preset = offered[i]
				if preset then
					index:Add(i, { { preset.name or "", 8 }, { UI.LOOK_NAMES[preset.look] or "", 4 }, { PresetColorWords(preset), 4 },
						{ group.title, 4 }, { preset.desc or "", 2 } })
				else
					index:Add(i, { { "Your own", 8 }, { "mix custom", 2 }, { group.title, 4 } })
				end
			end
		end
		return index
	end
	-- What `look:`, `group:` and `color:` find: a preset's look (its name and key), its kind, its color's words.
	local query = { names = { "look", "group", "color" }, tags = function(i)
		local preset = offered[i]
		if not preset then return nil end
		return { look = (UI.LOOK_NAMES[preset.look] or "") .. " " .. preset.look, group = groups[GroupOf(preset)].title,
			color = PresetColorWords(preset) }
	end }
	-- Everything, or what the words typed find: cards are moved, shown and hidden, never made again. A kind folded
	-- is its caption alone, kept for the account.
	local found
	local Say = UI.GalleryNone(f, "No preset has all of that.", holder)
	f.found = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	folds = UI.GalleryFolds("themes", f)
	local function List(cut)
		local n = 0
		for _, group in ipairs(groups) do
			group.n = 0
			for _, i in ipairs(group.all) do
				if not found or found[i] then
					group.n = group.n + 1
					group.now[group.n] = i
					n = n + 1
				end
			end
		end
		count = UI.GalleryFlow(groups, perRow, rows, nil, folds, step)
		wipe(where)
		local y = 0
		for r = 1, count do
			local row = rows[r]
			row.y = y
			row.h = UI.GalleryRowTall(row, high, r < count and rows[r + 1] or nil)
			y = y + row.h
			for j = 1, row.n do
				local id = row.ids[j]
				local at = wherePool[id]
				if not at then
					at = {}
					wherePool[id] = at
				end
				at.row, at.col = row, row.cols[j]
				where[id] = at
			end
			local strip = strips[r]
			local madeStrip = false
			if not strip then
				strip = CreateFrame("Frame", nil, holder)
				strips[r] = strip
				madeStrip = true
			end
			strip:SetSize(perRow * step - CARD_GAP, GAL.CAPTION)
			strip:ClearAllPoints()
			strip:SetPoint("TOPLEFT", LEAD, -y + row.h)
			UI.GalleryCaptions(strip, row, step, nil, folds, high)
			strip:Show()
			if cut and madeStrip and Shy.HubTurn then Shy.HubTurn() end
		end
		for r = count + 1, #strips do strips[r]:Hide() end
		tall = y
		for i, card in pairs(made) do Place(i, card) end
		f.found:SetText(found and (n .. " of " .. #offered) or "")
		f.found:SetShown(found ~= nil)
		Say(count)
		if area then
			holder:SetHeight(max(1, tall))
			area:Update()
		else
			holder:SetSize(width + LEAD, max(1, tall))
			f:SetSize(width, top + max(tall, count == 0 and GAL.NONE + 40 or 0))
		end
		if InSight then InSight() end
	end
	-- The cards on the rows in sight, if only a sliver of one.
	local function Sight()
		local from = area and area:At() or 0
		local to = from + (area and view or tall)
		local first, last
		for r = 1, count do
			local row = rows[r]
			if row.y + row.h > from and row.y < to then
				first = first or r
				last = r
			end
		end
		return first, last
	end
	local function MakeRows(first, last, stop, limit)
		local madeAny, built = false, 0
		for r = first or 1, last or 0 do
			local row = rows[r]
			for j = 1, row.n do
				if not made[row.ids[j]] then
					if (limit and built >= limit) or (stop and madeAny and debugprofilestop() >= stop) then return false, true end
					Make(row.ids[j])
					madeAny, built = true, built + 1
					if (limit and built >= limit) or (stop and debugprofilestop() >= stop) then return false, true end
				end
			end
		end
		return true, madeAny
	end
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	List(opts.cut)
	folds.onChange = function() List() end
	-- As it first shows, the cards in sight not made yet: as many as CARD_TURN ms allow in that frame, the rest
	-- by the driver in the frames after, in reading order. Every card's place is known first, so nothing moves.
	-- Deduplicate per frame via madeAt so Gallery, Fit, and OnShow do not stack multiple batches in one frame.
	local driver, madeAt
	function Appear()
		if Shy.WhenSeen(f, f, Appear) then return end
		local now = GetTime()
		if madeAt == now then
			if driver then driver:Wake() end
			return
		end
		madeAt = now
		local first, last = Sight()
		MakeRows(first, last, debugprofilestop() + CARD_TURN)
		if driver then driver:Wake() end
	end
	function InSight()
		if Shy.WhenSeen(f, f, Appear) then return end
		MakeRows(Sight())
		if driver then driver:Wake() end
	end
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	Appear()
	-- Then the row under those in sight, in turns while it shows (from the frame after it shows, which is busy
	-- enough): there before you scroll to it. The rest wait to be scrolled near.
	local fresh = false
	f:HookScript("OnShow", function() fresh = true end)
	driver = Shy.Driver(f, "theme: the presets' cards made", function()
		local first, last = Sight()
		if not first then return false end
		local now = GetTime()
		if madeAt == now then return true end
		madeAt = now
		local stop = debugprofilestop() + CARD_TURN
		local done, built = MakeRows(first, last, stop, CARD_LIMIT)
		if not done then return true end
		if fresh or built then
			fresh = false
			return last < count
		end
		return not MakeRows(first, math.min(count, last + 1), stop, CARD_LIMIT)
	end)
	-- Those in sight made in the /shy window's turns while it is open: the room comes up with them.
	if Shy.HubWarm then
		Shy.HubWarm(function(deadline)
			local first, last = Sight()
			return (MakeRows(first, last, deadline))
		end, false, "theme")
	end
	-- The search, at the top right; how many it finds beside it. (The same presets found again: nothing laid again.)
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	local typed = ""
	f.search = UI.SearchBox(f, math.min(GAL.SEARCH_MOST, width), { height = GAL.SEARCH,
		placeholder = { "Search, or look:comic", "Search presets", "Search" },
		onChange = function(text)
			local said = strtrim(text)
			local now = said:lower()
			if now == typed then return end
			typed = now
			local changed
			found, changed = UI.GalleryQuery(Index(), said, query)
			folds:Aside(found ~= nil)
			if not changed then return end
			List()
			if area then
				area:SetVerticalScroll(0)
				area:Update()
				InSight()
			end
		end })
	f.search:SetPoint("TOPRIGHT")
	f.found:SetPoint("RIGHT", f.search, "LEFT", -8, 0)
	-- (A row of its own on a narrow page: the field takes the whole of it, what it found at its end.)
	if opts.head ~= false and width < NARROW then
		f.search:ClearAllPoints()
		f.search:SetPoint("TOPLEFT")
		f.search:SetWidth(usable)
		f.found:SetParent(f.search)
		f.found:ClearAllPoints()
		f.found:SetPoint("RIGHT", f.search, "RIGHT", -GAL.SEARCH - 2, 0)
	end
	f.found:Hide()
	-- (Read from outside, a card asked for is there: made then if it wasn't yet. f.count is how many: the game's
	-- Lua counts no table by its __len, so walk it by number.)
	f.count = #offered
	f.cards = setmetatable({}, { __index = function(_, i)
		if type(i) == "number" then return Make(i) end
	end, __len = function() return #offered end })
	f.area = area
	if area then
		f.handlesScroll = true
		f:SetSize(width, opts.height)
	end
	-- Where a card stands in the list (nil: not listed), and the row it heads.
	function f:At(i)
		local at = where[i]
		return at and at.row.y + UI.GalleryCardsAt(at.row) or nil
	end
	-- How many cards stand on the rows in sight (more: and on that many rows under them).
	function f:InSight(more)
		local first, last = Sight()
		local n = 0
		for r = first or 1, first and math.min(count, last + (more or 0)) or 0 do n = n + rows[r].n end
		return n
	end
	function f:Fit(height)
		if not area then return end
		view = max(1, height - top)
		settling = true
		area:SetHeight(view)
		self:SetHeight(height)
		area:Update()
		settling = false
		Appear()
	end
	function f:Type(text) self.search:SetText(text) end
	-- Where it stands is kept by the card at its top (opts.keep, a table its room hands every gallery it makes): the
	-- window makes the room again for another width when a look's border changes its own, and you are still where
	-- you were in the list.
	local keep = area and opts.keep
	if keep then
		local function Stand()
			local at = keep.card and where[keep.card]
			if not at then return end
			settling = true
			area:SetVerticalScroll(math.min(at.row.y + keep.off, area:Range()))
			area:Update()
			settling = false
			Appear()
		end
		f:HookScript("OnHide", function()
			local first = Sight()
			local row = first and rows[first]
			if not row then return end
			keep.card, keep.off = row.ids[1], area:At() - row.y
		end)
		f:HookScript("OnShow", Stand)
		Stand()
	end
	-- (Drawn again only when the theme moved on since: a room shown again, or read again as it shows, asks often.)
	local drawn
	function f:Refresh()
		if drawn == told.stamp then return end
		drawn = told.stamp
		local worn = Theme.PresetWorn()
		painted = worn
		local own = made[1]
		-- Your own card shows what you wear while it is yours, else the mix kept for you; none yet: dimmed.
		local mix = worn == "own" and Chooser.Snapshot() or ownMix
		own.look = mix and mix.look or Theme.Look()
		own:SetAlpha(mix and 1 or 0.5)
		if worn == "own" then
			local said = ColorWords()
			own.words:SetText(UI.LOOK_NAMES[own.look] .. ", " .. (Theme.Gradient() and said or said:gsub("^%u", string.lower)))
		else
			own.words:SetText(mix and (UI.LOOK_NAMES[own.look] .. ", as you left it") or "Mix your own")
		end
		-- Worn, it is the theme's housing; kept, the look you left (in the color on screen: a card has one accent).
		UI.SetLook(own.piece, worn ~= "own" and own.look or nil)
		own:SetBar(Skin.BarFile(mix and mix.bar or Skin.Bar(), own.look))
		own:SetSlots(mix and mix.slot or Slot.Style())
		if worn == "own" or not mix then
			own.ramp:SetRamp(Theme.Stops())
		else
			own.ramp:SetRamp(mix.gradient or { stops = { { at = 0, h = mix.hue, s = mix.sat, l = mix.light } }, mids = {} })
		end
		for _, card in pairs(made) do
			card:Paint(card.key == worn)
		end
	end
	Follow(f)
	f:Refresh()
	return f
end

-- The parts

Chooser.PARTS = {
	{ key = "look", name = "Look" },
	{ key = "color", name = "Color" },
	{ key = "font", name = "Font" },
	{ key = "finish", name = "Bars and icons" },
	{ key = "options", name = "Options" },
}

-- Whether a part can be offered here (the font needs its picker).
function Chooser.Offered(key)
	if key == "font" then return UI.FontPicker ~= nil end
	return true
end

local Parts = {}

-- The looks as cards, each a housing of its make in the scene, in your color, font, bars and frames.
function Parts.look(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local perRow = max(1, floor((width + 12) / (176 + 12)))
	local each = floor((width - (perRow - 1) * 12) / perRow)
	local cards = {}
	local tall = 0
	for i, look in ipairs(Theme.LOOKS) do
		local card = UI.LookCard(f, each, look, { scene = LOOK_SCENE, short = true, onClick = function(pick) Theme.SetLook(pick) end })
		local column, row = (i - 1) % perRow, floor((i - 1) / perRow)
		card:SetPoint("TOPLEFT", column * (each + 12), -row * (card:GetHeight() + 12))
		cards[look] = card
		tall = (row + 1) * card:GetHeight() + row * 12
	end
	f.cards = cards
	f:SetSize(width, tall)
	function f:Refresh()
		local now = Theme.Look()
		for look, card in pairs(cards) do
			card:Paint(now == look)
			card:SetBar(Skin.BarFile(Skin.Bar(), look))
			card:SetSlots(Slot.Style())
		end
	end
	return f
end

-- Your color: one, picked or made on the sliders, or a gradient made in the editor.
function Parts.color(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local ramped = UI.GradientEditor ~= nil
	-- One color or a gradient: the choice that decides what stands under it.
	local one = UI.Button(f, "One color", 130, function()
		if Theme.Gradient() then Theme.SetGradientPick(nil) end
	end)
	one:SetPoint("TOPLEFT")
	local many = UI.Button(f, "Gradient", 130, function()
		if not Theme.Gradient() then Theme.SetGradientPick("kept") end
	end)
	many:SetPoint("LEFT", one, "RIGHT", 8, 0)
	many:SetShown(ramped)
	local top = -(24 + ROW_GAP)

	-- One color: your class's, any class's, one of ours, or your own. A pick fills the sliders; moving one makes the
	-- color your own, put on once the slider rests (`own` holds it meanwhile, so the sliders never jump back).
	local solid = CreateFrame("Frame", nil, f)
	solid:SetPoint("TOPLEFT", 0, top)
	local own
	Shy:On("SHY_THEME", function() own = nil end)
	local function HSL()
		if own then return own[1], own[2], own[3] end
		local _, h, s, l = Theme.Mode()
		return h, s, l
	end
	local function Move(i, v)
		own = { HSL() }
		own[i] = v
		Theme.SetSoon("hue", own[1], own[2], own[3])
		solid:Refresh()
	end
	local function Making()
		if own then return Theme.HueColor(own[1], own[2], own[3]) end
		return Theme.Accent()
	end
	local picks = {}
	for _, item in ipairs(Theme.Picks()) do
		if item.value ~= "gradient" then picks[#picks + 1] = item end
	end
	local mode = UI.Dropdown(solid, "Color", picks, function() return own and "custom" or Theme.SolidPick() end, function(v)
		own = nil
		Theme.SetPick(v)
	end, { width = COL, desc = "The color on every window, bar and title. Use your class color, another class's, a ready-made one, or your own." })
	mode:SetPoint("TOPLEFT")
	local hue = UI.Slider(solid, "Hue", 0, 359, 1, function() return (HSL()) end, function(v) Move(1, v) end,
		{ width = COL, format = function(v) return v .. "\194\176" end, color = Making,
			desc = "Your accent color's hue. " .. Theme.SAPPHIRE .. "\194\176 matches the logo." })
	hue:SetPoint("TOPLEFT", COL + COL_GAP, 0)
	-- Under the hue, every hue at the saturation and lightness in use.
	local strip = CreateFrame("Frame", nil, solid)
	strip:SetSize(COL, 5)
	strip:SetPoint("TOPLEFT", hue, "BOTTOMLEFT", 0, -2)
	strip.cells = {}
	for i = 1, HUES do
		local t = strip:CreateTexture(nil, "ARTWORK")
		t:SetSize(COL / HUES + 0.5, 5)
		t:SetPoint("LEFT", (i - 1) * COL / HUES, 0)
		strip.cells[i] = t
	end
	local SR, LR = Theme.SAT_RANGE, Theme.LIGHT_RANGE
	local function Percent(v) return v .. "%" end
	local sat = UI.Slider(solid, "Saturation", SR[1] * 100, SR[2] * 100, 1, function() return floor(select(2, HSL()) * 100 + 0.5) end,
		function(v) Move(2, v / 100) end, { width = COL, format = Percent, color = Making, desc = "How strong the color is. Low is muted, high is vivid." })
	sat:SetPoint("TOPLEFT", mode, "BOTTOMLEFT", 0, -ROW_GAP - 8)
	local light = UI.Slider(solid, "Lightness", LR[1] * 100, LR[2] * 100, 1, function() return floor(select(3, HSL()) * 100 + 0.5) end,
		function(v) Move(3, v / 100) end, { width = COL, format = Percent, color = Making, desc = "How light the color is. Low is deep, high is pale." })
	light:SetPoint("TOPLEFT", sat, "TOPRIGHT", COL_GAP, 0)
	solid:SetSize(width, 46 + ROW_GAP + 8 + 46)
	local strung
	function solid:Refresh()
		mode:Refresh()
		hue:Refresh()
		sat:Refresh()
		light:Refresh()
		local _, s, l = HSL()
		local key = s .. " " .. l
		if strung ~= key then
			strung = key
			for i, t in ipairs(strip.cells) do t:SetColorTexture(Theme.HueColor((i - 0.5) * 360 / HUES, s, l)) end
		end
	end

	-- A gradient: the editor, put on once a drag rests.
	local editor
	if ramped then
		editor = UI.GradientEditor(f, width, { get = Theme.Gradient, set = Theme.SetGradientSoon })
		editor:SetPoint("TOPLEFT", 0, top)
	end

	function f:Refresh()
		local grad = ramped and Theme.Gradient() ~= nil
		one:SetPrimary(not grad)
		many:SetPrimary(grad)
		solid:SetShown(not grad)
		if editor then editor:SetShown(grad) end
		if grad then
			editor:Refresh()
			self:SetSize(width, -top + UI.GRADIENT_EDITOR_H)
		else
			solid:Refresh()
			self:SetSize(width, -top + solid:GetHeight())
		end
	end
	f:Refresh()
	return f
end

-- The font of every title, header, tab and button.
function Parts.font(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local picker = UI.FontPicker(f, { width = COL })
	picker:SetPoint("TOPLEFT")
	local words = UI.Text(f, "Your font is on every title, header, tab and button. Chat and names keep a font made for reading.", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", COL + COL_GAP, -4)
	words:SetWidth(width - COL - COL_GAP)
	words:SetWordWrap(true)
	-- What the words wear to stand off their ground: the look's own, or one picked (hovering one shows it), and how
	-- deep a shadow is.
	local effects = { { value = "look", text = "By look" } }
	for _, t in ipairs(Theme.TEXTS) do effects[#effects + 1] = { value = t.key, text = t.name } end
	local text = UI.Dropdown(f, "Text", effects, function() return Theme.TextChosen() or "look" end,
		function(v) Theme.SetTextEffect(v ~= "look" and v or nil) end,
		{ width = COL, preview = function(v) Theme.PreviewTextEffect(v ~= "look" and v or nil) end,
			desc = "A shadow or an outline keeps text readable over bright or busy backgrounds. By look uses the one your look comes with." })
	text:SetPoint("TOPLEFT", picker, "BOTTOMLEFT", 0, -ROW_GAP)
	local deep = UI.Slider(f, "Shadow", 0, 100, 5, function() return floor(Theme.TextStrength() * 100 + 0.5) end,
		function(v) Theme.SetTextStrength(v / 100) end,
		{ width = COL, format = function(v) return v .. "%" end, enabled = function() return Theme.TextEffect() == "shadow" end,
			desc = "How deep the shadow under text is." })
	deep:SetPoint("TOPLEFT", text, "TOPRIGHT", COL_GAP, 0)
	-- The worn font at a few sizes, as headers and titles show it.
	local big = UI.TitleText(f, "Shyce Cream", UI.TYPE.poster, C.head)
	big:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -ROW_GAP - 6)
	local mid = UI.TitleText(f, "General   Trade   Guild   Party", UI.HEAD.window.text, C.text)
	mid:SetPoint("TOPLEFT", big, "BOTTOMLEFT", 0, -10)
	local small = UI.TitleText(f, "Accept  Decline  Options  Close", UI.HEAD.piece.text, C.dim)
	small:SetPoint("TOPLEFT", mid, "BOTTOMLEFT", 0, -8)
	f:SetSize(width, 46 + ROW_GAP + 46 + ROW_GAP + 6 + 24 + 10 + 16 + 8 + 14)
	function f:Refresh()
		picker:Refresh()
		text:Refresh()
		deep:Refresh()
	end
	return f
end

-- The bars' fill and the icons' frames, each with a sample at true size, and your health's color.
function Parts.finish(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local fills = { { value = "auto", text = "By look" } }
	for _, bar in ipairs(Skin.BARS) do fills[#fills + 1] = { value = bar.key, text = bar.name } end
	local bars = UI.Dropdown(f, "Bar fill", fills, Skin.Bar, Skin.SetBar,
		{ width = COL, desc = "The texture that fills every health, power and cast bar. By look uses the one your look comes with." })
	bars:SetPoint("TOPLEFT")
	local swatch = UI.FillSwatch(f, COL, 18)
	swatch:SetPoint("LEFT", bars, "RIGHT", COL_GAP, -11)
	local finishes = { { value = "auto", text = "By look" } }
	for _, style in ipairs(Slot.STYLES) do finishes[#finishes + 1] = { value = style.key, text = style.name } end
	local slots = UI.Dropdown(f, "Icon frames", finishes, Slot.Style, Slot.SetStyle,
		{ width = COL, desc = "The frame around every icon on action buttons, bags, buffs and cooldowns. By look uses the one your look comes with." })
	slots:SetPoint("TOPLEFT", bars, "BOTTOMLEFT", 0, -ROW_GAP)
	local tiles = UI.SlotSwatch(f)
	tiles:SetPoint("LEFT", slots, "RIGHT", COL_GAP, -11)
	-- The art behind every icon: the look's own, the plain one, the game's, or any look's material.
	local grounds = { { value = "auto", text = "By look" }, { value = "plain", text = "Plain" } }
	for _, key in ipairs(Slot.GROUND_ORDER) do grounds[#grounds + 1] = { value = key, text = Slot.GROUNDS[key].name } end
	local backs = UI.Dropdown(f, "Icon backgrounds", grounds, Slot.Ground, Slot.SetGround,
		{ width = COL, desc = "The art behind every icon. Forever is the game's own slot, in your metal. By look uses the one your look comes with." })
	backs:SetPoint("TOPLEFT", slots, "BOTTOMLEFT", 0, -ROW_GAP)
	local wells = UI.Slider(f, "Icon wells", 0, 100, 5, function() return floor(Slot.WellArt() * 100 + 0.5) end, Slot.SetWellArt,
		{ width = COL, format = function(v) return v .. "%" end, desc = "How solid the art behind empty icons is. Lower lets more show through." })
	wells:SetPoint("TOPLEFT", backs, "BOTTOMLEFT", 0, -ROW_GAP)
	-- Your health's color, made as the accent is: a pick fills the sliders; moving one makes it your own.
	local health = UI.Dropdown(f, "Your health", Skin.HealthPicks(), Skin.HealthColor, Skin.SetHealthColor,
		{ width = COL, desc = "The color of your own health bars, on your frame and under your character." })
	health:SetPoint("TOPLEFT", wells, "BOTTOMLEFT", 0, -ROW_GAP - 8)
	local own
	Shy:On("SHY_HEALTH", function() own = nil end)
	local function HSL()
		if own then return own[1], own[2], own[3] end
		return Skin.HealthHSL()
	end
	local function Move(i, v)
		own = { HSL() }
		own[i] = v
		Skin.SetHealthHSL(own[1], own[2], own[3])
	end
	local SR, LR = Theme.SAT_RANGE, Theme.LIGHT_RANGE
	local function Percent(v) return v .. "%" end
	local hHue = UI.Slider(f, "Hue", 0, 359, 1, function() return (HSL()) end, function(v) Move(1, v) end,
		{ width = COL, format = function(v) return v .. "\194\176" end, desc = "Hue of your health bar." })
	hHue:SetPoint("TOPLEFT", health, "TOPRIGHT", COL_GAP, 0)
	local hSat = UI.Slider(f, "Saturation", SR[1] * 100, SR[2] * 100, 1, function() return floor(select(2, HSL()) * 100 + 0.5) end,
		function(v) Move(2, v / 100) end, { width = COL, format = Percent, desc = "How strong your health bar's color is." })
	hSat:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, -ROW_GAP)
	local hLight = UI.Slider(f, "Lightness", LR[1] * 100, LR[2] * 100, 1, function() return floor(select(3, HSL()) * 100 + 0.5) end,
		function(v) Move(3, v / 100) end, { width = COL, format = Percent, desc = "How light your health bar's color is." })
	hLight:SetPoint("TOPLEFT", hSat, "TOPRIGHT", COL_GAP, 0)
	f:SetSize(width, 6 * 46 + 5 * ROW_GAP + 8)
	function f:Refresh()
		for _, c in ipairs({ bars, slots, backs, wells, health, hHue, hSat, hLight }) do c:Refresh() end
		swatch:SetFill(Skin.HATCH)
		tiles:SetStyle(nil, nil)
	end
	return f
end

-- The look's own options (none for some looks), and with opts.background the Background strength.
function Parts.options(parent, width, opts)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local Lay
	local options = UI.LookOptions(f, { width = COL, perRow = 2, changed = function() if Lay then Lay() end end })
	options:SetPoint("TOPLEFT")
	local none = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	none:SetPoint("TOPLEFT")
	local strength, through
	if opts and opts.background then
		strength = UI.Slider(f, "Background", Theme.LEAST, 100, 5, function() return floor(Theme.Strength() * 100 + 0.5) end, Theme.StrengthSoon,
			{ width = COL, format = function(v) return v .. "%" end,
				desc = "How solid the ground behind your windows, chat, tracker and HUD boxes is." })
		through = UI.Text(f, "Lower shows more of the world. Headers, frames and words stay solid.", UI.TYPE.body, false, C.dim)
		through:SetPoint("LEFT", strength, "RIGHT", COL_GAP, -9)
		through:SetWidth(width - COL - COL_GAP)
		through:SetWordWrap(true)
	end
	function Lay()
		local y = 0
		if options.count > 0 then
			none:Hide()
			y = options:GetHeight() + ROW_GAP + 8
		else
			none:SetText(UI.LOOK_NAMES[Theme.Look()] .. " has no options of its own.")
			none:Show()
			y = 18 + ROW_GAP
		end
		if strength then
			strength:ClearAllPoints()
			strength:SetPoint("TOPLEFT", 0, -y)
			y = y + 46
		end
		f:SetSize(width, max(1, y))
	end
	function f:Refresh()
		options:Refresh()
		if strength then strength:Refresh() end
		Lay()
	end
	f:Refresh()
	return f
end

function Chooser.Part(key, parent, width, opts)
	local f = Parts[key](parent, width, opts)
	f.key = key
	Follow(f)
	f:Refresh()
	return f
end

-- The whole flow in one place (the /shy window's Theme room, the setup window's Theme page): the presets, then
-- each part, a tab each. The presets scroll in the room they are given (f:Fit(height) as it changes); a part
-- taller than it makes f taller. opts.perRow: presets to a row (4).
-- opts.keep: a table the presets' place in their list is kept in (Chooser.Gallery), the same one each time the room
-- is made.
--   f.tabs, f.gallery, f.parts[key]
-- A part is made the first time its tab is opened, or it is asked for (f.parts[key]): the presets alone show
-- as the room comes up, and making all five parts with them was most of the room's 170 ms.

local TABS_H = 30

function Chooser.Room(parent, width, room, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	local labels, offered, frames, parts, open = { "Presets" }, {}, {}, {}, 1
	local body = TABS_H + 18
	for _, part in ipairs(Chooser.PARTS) do
		if Chooser.Offered(part.key) then
			offered[#offered + 1] = part
			labels[#labels + 1] = part.name
		end
	end
	-- The part of tab `index` (the presets are the first): made when first asked for.
	local function Made(index)
		local frame, part = frames[index], offered[index - 1]
		if frame or not part then return frame end
		frame = Chooser.Part(part.key, f, width, { background = true })
		frame:SetPoint("TOPLEFT", 0, -body)
		frame:SetShown(open == index)
		frames[index] = frame
		rawset(parts, part.key, frame)
		return frame
	end
	setmetatable(parts, { __index = function(_, key)
		for i, part in ipairs(offered) do
			if part.key == key then return Made(i + 1) end
		end
	end })
	local tabs = UI.Tabs(f, labels, function(i)
		open = i
		Made(i)
		for j = 1, #labels do
			if frames[j] then frames[j]:SetShown(j == i) end
		end
		if f.Refresh then f:Refresh() end
	end, width, UI.ROOM_TABS)
	tabs:SetPoint("TOPLEFT")
	-- The search on the tabs' row, in what they leave of it, as Screens has it; with too little there, over the cards.
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	local beside = UI.GallerySearchBeside(tabs, width)
	local gallery = Chooser.Gallery(f, width, { perRow = width < NARROW and 3 or opts.perRow or 4, height = room - body, keep = opts.keep,
		head = beside == nil, cut = opts.cut })
	gallery:SetPoint("TOPLEFT", 0, -body)
	frames[1] = gallery
	if beside then UI.GallerySearchOnTabs(gallery, f, tabs, width, 0, gallery.found) end
	function f:Refresh()
		local shown = frames[open] or Made(open)
		shown:Refresh()
		self:SetSize(width, max(room, body + shown:GetHeight()))
	end
	function f:Fit(height)
		room = height
		gallery:Fit(height - body)
		self:Refresh()
	end
	f.tabs, f.gallery, f.parts = tabs, gallery, parts
	tabs:Select(1)
	return f
end

if Shy.HubSection then
	local stood = {}   -- where the presets stand in their list, whichever width the room is made for
	Shy.HubSection("theme", function(page, top)
		local room = Chooser.Room(page, page.width, page:GetHeight() - page.leadTall - 6, { keep = stood, cut = true })
		Shy.HubPlace(page, room, top)
		if Shy.HubSized then Shy.HubSized(room) end
		-- The presets scroll in the room: the page takes the window's height, and gives it on.
		function page:Fit(height) room:Fit(height - 6) end
		page.theme = room
		return room, function() room:Refresh() end
	end)
	-- (Made while the window is open, its presets a card a turn: it comes up at once.)
	if Shy.HubAhead then Shy.HubAhead("theme") end
	-- The preset worn (or that it is your own mix), and the look: asked again once the theme moved on (EVENTS).
	local briefed = {}
	Shy.HubBrief("theme", function()
		if briefed.stamp == told.stamp then return briefed.words end
		briefed.stamp = told.stamp
		local worn = Theme.PresetWorn()
		local preset = worn ~= "own" and Named(Theme.PRESETS, worn) or nil
		local look = UI.LOOK_NAMES[Theme.Look()]
		if briefed.made and briefed.preset == preset and briefed.look == look then return briefed.words end
		briefed.made, briefed.preset, briefed.look = true, preset, look
		-- (A preset named for its look says it once: "Native Silver", not "Native Silver, Native".)
		if preset and look and not preset:find(look, 1, true) then
			briefed.words = preset .. ", " .. look
		else
			briefed.words = preset or (look and ("Your own, " .. look)) or nil
		end
		return briefed.words
	end, true)
end

-- The setup window's step: the same room as its page, the presets and every part a tab each. Its picks are the
-- plan's `theme`, read from what is worn as they go on (every pick is put on at once), and what was worn is
-- put back when the window closes without Finish.

local S = Shy.Setup
if not (S and S.Step) then return end

local planned   -- the plan the window is showing
local stood = setmetatable({}, { __mode = "k" })   -- by plan: where its presets stand in their list

local function Capture()
	if not (planned and planned.theme and S.IsOpen and S.IsOpen()) then return end
	local was, wasWells = planned.theme.wasStrength, planned.theme.wasWells
	planned.theme = Chooser.Snapshot()
	planned.theme.wasStrength, planned.theme.wasWells = was, wasWells
end
for _, event in ipairs(EVENTS) do Shy:On(event, Capture) end

-- The page is the whole width: the screen behind the window shows every pick as it goes on.
-- The setup's page: the room, its presets first and every part on the tabs beside them.
local function ThemePage(parent, width, plan, room)
	planned = plan
	stood[plan] = stood[plan] or {}
	return Chooser.Room(parent, width, room or 494, { perRow = 5, keep = stood[plan] })
end

-- The plan's lines on the last page: the preset (or your own), the look, the color, and any part apart from them.
local function Lines(plan)
	local t = plan.theme
	local lines = { { text = "The " .. UI.LOOK_NAMES[t.look] .. " look", sub = (UI.LOOK_WORDS[t.look]:gsub("%.$", ""):gsub("^%u", string.lower)) } }
	local worn = Theme.PresetWorn({ look = t.look, accent = t.pick, bar = t.bar, slot = t.slot, ground = t.ground, health = t.health,
		gradient = Theme.GradientKey(t.gradient), font = t.font, options = t.options,
			frames = t.frames, plates = t.plates })
	local desc = Named(Theme.PRESETS, worn, "desc")
	if desc then table.insert(lines, 1, { text = "The " .. Named(Theme.PRESETS, worn) .. " preset", sub = (desc:gsub("%.$", ""):gsub("^%u", string.lower)) }) end
	if t.pick == "custom" then
		lines[#lines + 1] = { text = "In a color of your own",
			sub = ("%d\194\176, %d%% saturated, %d%% light"):format(t.hue, floor(t.sat * 100 + 0.5), floor(t.light * 100 + 0.5)) }
	elseif t.pick == "class" then
		lines[#lines + 1] = { text = "In your class color", sub = UnitClass("player") }
	elseif t.pick == "gradient" then
		local key = Theme.GradientKey(t.gradient)
		lines[#lines + 1] = { text = "In a gradient", sub = key and Named(Theme.GRADIENTS, key) or "of your own" }
	else
		local said = Named(Theme.Picks(), t.pick, "text")
		if said then lines[#lines + 1] = { text = "In " .. said } end
	end
	if t.font and t.font ~= Theme.FONT and FontName(t.font) then lines[#lines + 1] = { text = "The " .. FontName(t.font) .. " font" } end
	if t.bar ~= "auto" then
		local said = Named(Skin.BARS, t.bar)
		if said then lines[#lines + 1] = { text = said .. " bars", sub = "on every look" } end
	end
	if t.slot ~= "auto" then
		local said = Named(Slot.STYLES, t.slot)
		if said then lines[#lines + 1] = { text = said .. " icon frames", sub = "on every look" } end
	end
	if t.strength ~= t.wasStrength then lines[#lines + 1] = { text = "Background " .. t.strength .. "%", sub = "on everything on screen" } end
	if t.wells and t.wells ~= t.wasWells then lines[#lines + 1] = { text = "Icon wells " .. t.wells .. "%", sub = "the art under every icon" } end
	return lines
end

-- Every look dresses the action bars (UI.Panel's `bars`; the game's own look in the game's bar frame), so a theme picked
-- here brings the bar frame with it: ShyDock's housing, a setting of its own that Settings turns off again.
-- (Its setting told: ShyDock on.)
local function Framed()
	local settings = Shy.Settings
	return settings ~= nil and settings.Entry ~= nil and settings.Entry("Dock", "housing") ~= nil
end
local function BarFrame(on)
	if Framed() then Shy.Settings.Change("Dock", "housing", on and true or false) end
end
local function Worn()
	local kept = Chooser.Snapshot()
	if Framed() then kept.barFrame = Shy.Settings.Value("Dock", "housing") == true end
	return kept
end
local function WearWithFrame(theme)
	Chooser.Wear(theme)
	BarFrame(true)
end

S.Step({
	id = "theme", order = 15, title = "Theme", glyph = "star", guided = true,
	why = function(plan) return plan.theme.pick == "class" and "in your class color" or nil end,
	ask = "Pick a theme",
	lead = "Pick a ready-made theme, or change the parts you want. You'll see it on your screen right away.",
	brief = function(plan)
		local t = plan.theme
		local worn = Theme.PresetWorn({ look = t.look, accent = t.pick, bar = t.bar, slot = t.slot, ground = t.ground, health = t.health,
			gradient = Theme.GradientKey(t.gradient), font = t.font, options = t.options,
			frames = t.frames, plates = t.plates })
		local preset, look = Named(Theme.PRESETS, worn), UI.LOOK_NAMES[t.look]
		-- (A preset named for its look says it once: "Native Silver", not "Native Silver, Native".)
		if preset and look and not preset:find(look, 1, true) then return preset .. ", " .. look end
		return preset or ("Your own, " .. look)
	end,
	Plan = function(plan)
		plan.theme = Chooser.Snapshot()
		plan.theme.wasStrength, plan.theme.wasWells = plan.theme.strength, plan.theme.wells
		planned = plan
	end,
	Build = ThemePage,
	-- (Walked on to the game's windows while the restyle's addon is here: which windows are made new, each a tick. Next
	-- goes there after the theme, in the guided walk too.)
	walks = function(plan) return plan ~= nil and plan.skin ~= nil end,
	-- The tabs inside its page, in the room's order (the presets, then each part on offer): the welcome links each.
	tabs = function()
		local out = { { key = "presets", name = "Presets" } }
		for _, part in ipairs(Chooser.PARTS) do
			if Chooser.Offered(part.key) then out[#out + 1] = { key = part.key, name = part.name } end
		end
		return out
	end,
	OpenTab = function(room, key)
		local i = 1
		for _, part in ipairs(Chooser.PARTS) do
			if Chooser.Offered(part.key) then
				i = i + 1
				if part.key == key then return room.tabs:Select(i) end
			end
		end
		room.tabs:Select(1)
	end,
	Lines = Lines,
	Run = function(plan)
		local answers = plan.theme
		if S.Act(plan) == "stay" then WearWithFrame(answers) else S.Wait("theme", answers) end
		return false
	end,
	Later = WearWithFrame,
	Wear = function(plan) WearWithFrame(plan.theme) end,
	-- (The page up: the frame shows behind your bars in the theme it wears, as its picks do.)
	Shown = function() BarFrame(true) end,
	Picture = Chooser.Picture,
	-- Live: what was worn before the window opened, the bar frame too, put back when it closes without Finish.
	Worn = Worn,
	PutBack = function(kept)
		Chooser.Wear(kept)
		if kept.barFrame ~= nil then BarFrame(kept.barFrame) end
	end,
})

-- The starter theme on a profile that has never had a look picked, for a character that hasn't started setup or is
-- just starting it: what's ours looks like part of the game until a theme is picked.
local function Start()
	if Shy.Bare and Shy.Bare() then Theme.Starter() end
end
Shy:On("SHY_LOGIN", Start)
Shy:On("SHY_JOINED", function() Theme.Starter() end)
