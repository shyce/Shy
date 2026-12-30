-- Shy.Chooser: the theme picker, used by setup's Theme page and the /shy window's Theme room. A theme is a look, a
-- color or gradient, a font, the bar fill, the icon frames, the health color and the look's options. A preset sets
-- them all. Changing a part after that makes the theme "own" (shown as Custom). Every pick applies at once.
--
--   Chooser.Gallery(parent, width, opts)     the presets as cards, in groups that fold, with a search
--     opts.perRow   the fewest cards in a row
--     opts.height   makes it a scroll area this tall
--     opts.head     false: no row for the search, the caller places f.search and f.found
--     opts.keep     a table that remembers the scroll position when the gallery is made again
--     opts.cut      true: calls Shy.HubTurn between the steps, so the /shy window can spread the work over frames
--   Chooser.Part(key, parent, width, opts)   the controls of one part (keys: Chooser.PARTS). opts.background adds the
--                                            Background slider to "options"
--   Chooser.Card(parent, width, preset, scene)   the card of one of Theme.PRESETS. scene: the height of its picture
--   Chooser.Words(preset) -> words           the line on that card
--   Chooser.Group(preset) -> title, index    the group it's in, in the order of the gallery
--   Chooser.PARTS                            { key, name } of each part, in tab order
--   Chooser.Room(parent, width, room, opts)  the presets and every part, with tabs
-- Each frame has :Refresh(). It runs when the frame shows, and on any theme change while it's visible.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local Skin, Slot = Shy.Skin, Shy.Slot
local C = UI.colors
local floor, max = math.floor, math.max

local Chooser = {}
Shy.Chooser = Chooser

local CARD_SCENE, CARD_GAP = 64, 12 -- height of a preset card's picture, and the gap between cards
local LOOK_SCENE = 56               -- the same height for the cards of the Look tab
local COLUMN, COL_GAP = 260, 16     -- controls are in two columns, narrower when the page is
local function Column(width) return math.min(COLUMN, floor((width - COL_GAP) / 2)) end
local ROW_GAP = 14
local HUES = 36                     -- swatches along the hue slider

-- Fired when a part of the theme changes. Each one raises `told.stamp`, so a frame can tell whether what it drew is
-- still current.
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

-- A preset's color in words, for use after the look's name. A gradient named like its preset is just "a gradient".
local function PresetColorWords(preset)
	if preset.gradient then
		local named = Named(Theme.GRADIENTS, preset.gradient)
		return (named and named ~= preset.name) and named or "a gradient"
	end
	if preset.accent == "class" then return "your class color" end
	return ((Named(Theme.Picks(), preset.accent, "text") or ""):gsub("^%u", string.lower))
end

-- The name of a theme you've changed, and the tooltips of the first card:
--   on     you're using your changed theme
--   kept   you're using a preset, and the card has the theme you changed before it
--   worn   you're using a preset and haven't changed one yet
local CUSTOM = { name = "Custom", on = "The theme you're using, with your changes.", kept = "The theme you changed. Click to use it again.",
	worn = "The theme you're using. Change a part of it and it's kept here as Custom." }

-- The line under a preset's card. "your" is left out so the line fits.
local function PresetWords(preset)
	return UI.LOOK_NAMES[preset.look] .. ", " .. (PresetColorWords(preset):gsub("^your ", ""))
end

-- The same line for a Chooser.Snapshot.
local function PartsWords(t)
	local color
	if t.pick == "gradient" then
		local key = Theme.GradientKey(t.gradient)
		color = key and key ~= "own" and Named(Theme.GRADIENTS, key) or "a gradient"
	elseif t.pick == "class" then
		color = "class color"
	else
		color = t.pick ~= "custom" and Named(Theme.Picks(), t.pick, "text") or "custom color"
		color = color:gsub("^%u", string.lower)
	end
	return UI.LOOK_NAMES[t.look] .. ", " .. color
end

-- A preset's color as a ramp (a plain color is a ramp with one stop). Not cached until its color is known.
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

-- Returns a function that gives a preset's accent color: the middle of its ramp.
local function PresetAccent(preset)
	local cached = presetAccents[preset]
	if cached then return cached end
	local ramp = PresetRamp(preset)
	local r, g, b = Theme.Grad.Sample(ramp, 0.5)
	local fn = function() return r, g, b end
	if presetRamps[preset] then presetAccents[preset] = fn end
	return fn
end

-- The strip of color on a card. solid: one flat color, which is also used without the gradient editor.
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

-- The presets

-- The theme you changed (a Chooser.Snapshot), saved when you pick a preset so the Custom card can bring it back.
local ownMix

-- Every part of the current theme. Chooser.Wear puts it back on.
function Chooser.Snapshot()
	local _, hue, sat, light = Theme.Mode()
	local look = Theme.Look()
	local options = {}
	for _, o in ipairs(Theme.LookOptions(look)) do options[o.key] = Theme.LookOption(look, o.key) end
	return { look = look, bar = Skin.Bar(), slot = Slot.Style(), ground = Slot.Ground(), pick = Theme.Pick(), hue = hue, sat = sat, light = light,
		health = Skin.HealthColor(), healthHSL = { Skin.HealthHSL() }, strength = floor(Theme.Strength() * 100 + 0.5), wells = floor(Slot.WellArt() * 100 + 0.5),
		gradient = Theme.Gradient(), font = Theme.Font and Theme.Font() or nil, options = options,
		text = Theme.TextChosen() or false, textStrength = Theme.TextStrength(),   -- text false: the look's effect
		frames = Theme.StyleKey("frames") or false, plates = Theme.StyleKey("plates") or false }   -- false: no unit style
end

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

-- Applies a snapshot. Unchanged parts are skipped, so putting back the current theme costs nothing.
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

-- ShyDock's background behind the action bars, the micro menu and the bags (its "housing" setting). Framed: the setting
-- exists, so ShyDock is on.
local function Framed()
	local settings = Shy.Settings
	return settings ~= nil and settings.Entry ~= nil and settings.Entry("Dock", "housing") ~= nil
end
local function BarFrame(on)
	if Framed() then Shy.Settings.Change("Dock", "housing", on and true or false) end
end
-- Calls fn(...), which changes the look. The new look can hide the game's bar background, so ShyDock's is turned on then.
-- Between two looks without the game's art the setting stays as it is, because the player may have turned it off.
local function ChangeLook(fn, ...)
	local game = UI.LookGameArt()
	fn(...)
	if game and not UI.LookGameArt() then BarFrame(true) end
end

-- key: a preset's key, or "own" for the theme you changed.
function Chooser.Pick(key)
	if key == "own" then
		-- ownMix can be older than what you've changed since, so don't put it over a theme that's already yours.
		if ownMix and Theme.PresetWorn() ~= "own" then ChangeLook(Chooser.Wear, ownMix) end
		return
	end
	if Theme.PresetWorn() == "own" then ownMix = Chooser.Snapshot() end
	ChangeLook(Theme.SetPreset, key)
end

local cardOpts = { scene = CARD_SCENE, short = true }   -- reused for every preset card
local function PresetCard(parent, width, preset, scene)
	-- The card shows the preset's look options, not the ones you use.
	local parts = Theme.PresetParts(preset.key)
	cardOpts.scene = scene or CARD_SCENE
	cardOpts.accent = PresetAccent(preset)
	cardOpts.options = parts and parts.options or nil
	cardOpts.onClick = function() Chooser.Pick(preset.key) end
	local card = UI.LookCard(parent, width, preset.look, cardOpts)
	card.key = preset.key
	card.name:SetText(preset.name)
	if UI.TitleFace then UI.TitleFace(card.name, UI.TYPE.card, "", preset.font or Theme.FONT) end
	card.words:SetText(PresetWords(preset))
	card:SetBar(Skin.BarFile(preset.bar, preset.look, card))
	card:SetSlots(preset.slot)
	card.ramp = Swatch(card, width - 2, 3, preset.gradient == nil)
	card.ramp:SetPoint("TOPLEFT", card.scene, "BOTTOMLEFT", 0, 0)
	card.ramp:SetRamp(PresetRamp(preset))
	UI.Help(card, preset.name, preset.desc)
	return card
end
Chooser.Card, Chooser.Words = PresetCard, PresetWords

-- The first card in the gallery. It shows the theme you changed, as Custom. If you haven't changed one, it shows the
-- preset you're using.
local function OwnCard(parent, width)
	local card = UI.LookCard(parent, width, nil, { scene = CARD_SCENE, short = true, onClick = function() Chooser.Pick("own") end })
	card.key = "own"
	card.name:SetText(CUSTOM.name)
	card.ramp = Swatch(card, width - 2, 3)
	card.ramp:SetPoint("TOPLEFT", card.scene, "BOTTOMLEFT", 0, 0)
	UI.Help(card, function() return card.name:GetText() end, function() return card.says end)
	return card
end

-- Cards are slow to make, so they're made over several frames: the visible ones first, then the row below them. A card
-- scrolled into view before that is made right away. Every card is the same size, so its place is known before it's
-- made. CARD_TURN: ms per frame. CARD_LIMIT: cards per frame after the first.
local CARD_TURN, CARD_LIMIT = 2, 2
-- The groups in the gallery, by look. The first has your card and the presets marked `house`.
local GROUPS = {
	{ title = "Yours", house = true },
	{ title = "Default", looks = { forever = true, native = true, retail = true, vanilla = true, heritage = true } },
	{ title = "Metal and leather", looks = { forged = true, riveted = true, stitched = true } },
	{ title = "Scrap and fire", looks = { salvage = true, charred = true } },
	{ title = "Glass and light", looks = { eclipse = true, clear = true, steel = true, terminal = true } },
	{ title = "Comic books", looks = { comic = true } },
	{ title = "Gardens", looks = { grove = true } },
	{ title = "Space", looks = { galaxy = true, road = true } },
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
function Chooser.Group(preset)
	local i = GroupOf(preset)
	return GROUPS[i].title, i
end

local GAL = UI.GALLERY
function Chooser.Gallery(parent, width, opts)
	opts = opts or {}
	local usable = width - (opts.height and 14 or 0)
	local perRow = max(opts.perRow or width < GAL.NARROW and GAL.PER_ROW_NARROW or GAL.PER_ROW,
		floor((usable + CARD_GAP) / (GAL.CARD_WIDE + CARD_GAP)))
	local each = floor((usable - (perRow - 1) * CARD_GAP) / perRow)
	local step = each + CARD_GAP
	local f = CreateFrame("Frame", nil, parent)
	local top = opts.head == false and 0 or GAL.SEARCH + GAL.UNDER
	-- The fold arrows are left of the cards, so the holder starts this much further left.
	local LEAD = UI.FoldHang()
	local area, holder
	local tall, view = 0, opts.height and max(1, opts.height - top)
	-- settling: true while our code scrolls or resizes. Cards then come over several frames, not all at once.
	local InSight, Appear, settling
	if opts.height then
		-- The range comes from `tall`, which is right before the game has laid the frame out.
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
	-- The list of cards by index: false for your card, then the presets whose look is loaded and offered.
	local offered = { false }
	for _, preset in ipairs(Theme.PRESETS) do
		if UI.LOOK_NAMES[preset.look] and UI.LookSays("offered", preset.look) ~= false then offered[#offered + 1] = preset end
	end
	local groups = {}
	for _, group in ipairs(GROUPS) do groups[#groups + 1] = { title = group.title, all = {}, now = {}, n = 0 } end
	for i, preset in ipairs(offered) do
		local group = groups[GroupOf(preset)]
		group.all[#group.all + 1] = i
	end
	local made, painted = {}, nil   -- painted: the key of the lit card
	local rows, where, wherePool, strips, count = {}, {}, {}, {}, 0   -- where[i]: { row, col } of card i, nil if not listed
	made[1] = OwnCard(holder, each)
	local high = made[1]:GetHeight()
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	local folds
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
	-- The search index, built when you first type. The numbers are weights.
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
					index:Add(i, { { CUSTOM.name, 8 }, { "your own changed wearing", 2 }, { group.title, 4 } })
				end
			end
		end
		return index
	end
	-- For searches like look:comic.
	local query = { names = { "look", "group", "color" }, tags = function(i)
		local preset = offered[i]
		if not preset then return nil end
		return { look = (UI.LOOK_NAMES[preset.look] or "") .. " " .. preset.look, group = groups[GroupOf(preset)].title,
			color = PresetColorWords(preset) }
	end }
	-- The search result by card index, nil without a search. List lays out the rows and moves or hides the cards made.
	local found
	local Say = UI.GalleryNone(f, "No preset has all of that.", holder)
	f.found = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	folds = UI.GalleryFolds("themes")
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
		count = UI.GalleryFlow(groups, perRow, rows, folds)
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
			UI.GalleryCaptions(strip, row, step, folds, high)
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
	-- The first and last visible row, nil if none is.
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
	-- Makes the missing cards of these rows, until the time `stop` (debugprofilestop) or `limit` cards. Returns whether
	-- all are made, and whether it made any.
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
	-- Makes some of the visible cards now, and the driver makes the rest. madeAt is the time of the last batch, so calls
	-- from several places in one frame make only one.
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
	-- Makes all visible cards now, for when you scroll.
	function InSight()
		if Shy.WhenSeen(f, f, Appear) then return end
		MakeRows(Sight())
		if driver then driver:Wake() end
	end
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	Appear()
	-- Makes the rest of the visible cards, then the row below them. fresh: just shown, so that row waits a frame.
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
	-- The /shy window can make the visible cards ahead of time, before you open the room.
	if Shy.HubWarm then
		Shy.HubWarm(function(deadline)
			local first, last = Sight()
			return (MakeRows(first, last, deadline))
		end, false, "theme")
	end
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
	-- On a narrow page the search fills its row, with the count inside it.
	if opts.head ~= false and width < GAL.NARROW then
		f.search:ClearAllPoints()
		f.search:SetPoint("TOPLEFT")
		f.search:SetWidth(usable)
		f.found:SetParent(f.search)
		f.found:ClearAllPoints()
		f.found:SetPoint("RIGHT", f.search, "RIGHT", -GAL.SEARCH - 2, 0)
	end
	f.found:Hide()
	-- f.cards[i] makes the card if needed. Loop to f.count: Lua 5.1 ignores __len on tables, so #f.cards is 0.
	f.count = #offered
	f.cards = setmetatable({}, { __index = function(_, i)
		if type(i) == "number" then return Make(i) end
	end, __len = function() return #offered end })
	f.area = area
	if area then
		f.handlesScroll = true
		f:SetSize(width, opts.height)
	end
	-- How far down the list a card is, nil if it's not listed.
	function f:At(i)
		local at = where[i]
		return at and at.row.y + UI.GalleryCardsAt(at.row) or nil
	end
	-- How many cards are in the visible rows, plus `more` rows below them.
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
	-- A new look can change the window's width, and the window then makes the gallery again. opts.keep remembers the
	-- first visible card, so the new gallery scrolls to it.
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
	-- Refresh is called often, so it only draws after a theme change.
	local drawn
	function f:Refresh()
		if drawn == told.stamp then return end
		drawn = told.stamp
		local worn = Theme.PresetWorn()
		painted = worn
		local own = made[1]
		-- The first card. While it shows the preset you're using, both that card and this one are lit.
		local mix = worn == "own" and Chooser.Snapshot() or ownMix
		own.look = mix and mix.look or Theme.Look()
		if mix then
			own.name:SetText(CUSTOM.name)
			own.words:SetText(PartsWords(mix))
			own.says = worn == "own" and CUSTOM.on or CUSTOM.kept
		else
			for _, preset in ipairs(Theme.PRESETS) do
				if preset.key == worn then
					own.name:SetText(preset.name)
					own.words:SetText(PresetWords(preset))
				end
			end
			own.says = CUSTOM.worn
		end
		-- nil follows your current theme. A saved theme shows its look, but in your current accent color.
		own:SetOptions(worn ~= "own" and mix and mix.options or nil)
		own:SetScene(worn ~= "own" and own.look or nil)
		own:SetBar(Skin.BarFile(mix and mix.bar or Skin.Bar(), own.look, own))
		own:SetSlots(mix and mix.slot or Slot.Style())
		if worn == "own" or not mix then
			own.ramp:SetRamp(Theme.Stops())
		else
			own.ramp:SetRamp(mix.gradient or { stops = { { at = 0, h = mix.hue, s = mix.sat, l = mix.light } }, mids = {} })
		end
		for _, card in pairs(made) do
			local first = card == own and (worn == "own" or not mix)
			card:Paint(first or card.key == worn, first)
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

function Chooser.Offered(key)
	if key == "font" then return UI.FontPicker ~= nil end
	return true
end

local Parts = {}

-- A card for each look, in your color, bars and frames.
function Parts.look(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local perRow = max(1, floor((width + 12) / (176 + 12)))
	local each = floor((width - (perRow - 1) * 12) / perRow)
	local cards = {}
	local tall = 0
	local looks = {}
	for _, look in ipairs(Theme.LOOKS) do
		if UI.LookSays("offered", look) ~= false then looks[#looks + 1] = look end
	end
	for i, look in ipairs(looks) do
		local card = UI.LookCard(f, each, look, { scene = LOOK_SCENE, short = true, onClick = function(pick)
			ChangeLook(Theme.Batch, function()
				if pick ~= Theme.Look() and UI.GameUntinted(pick) then Theme.SetLookOption(pick, "tint", true) end
				Theme.SetLook(pick)
			end)
		end })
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

function Parts.color(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local ramped = UI.GradientEditor ~= nil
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

	-- Moving a slider makes the color your own. It's applied when the slider stops. Until then `own` has the { h, s, l }
	-- you're setting, so the sliders don't jump back.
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
	-- The strip of hues under the Hue slider.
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

function Parts.font(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	local COL = Column(width)
	local picker = UI.FontPicker(f, { width = COL })
	picker:SetPoint("TOPLEFT")
	local words = UI.Text(f, "Your font is on every title, header, tab and button. Chat and names keep a font made for reading.", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", COL + COL_GAP, -4)
	words:SetWidth(width - COL - COL_GAP)
	words:SetWordWrap(true)
	-- The effect behind text (shadow, outline). Pointing at one in the list shows it on screen.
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
	-- Samples of the font.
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
	local grounds = { { value = "auto", text = "By look" }, { value = "plain", text = "Plain" } }
	for _, key in ipairs(Slot.GROUND_ORDER) do grounds[#grounds + 1] = { value = key, text = Slot.GROUNDS[key].name } end
	local backs = UI.Dropdown(f, "Icon backgrounds", grounds, Slot.Ground, Slot.SetGround,
		{ width = COL, desc = "The art behind every icon. Forever is the game's slot, colored to match your frames. By look uses the one your look comes with." })
	backs:SetPoint("TOPLEFT", slots, "BOTTOMLEFT", 0, -ROW_GAP)
	local wells = UI.Slider(f, "Icon wells", 0, 100, 5, function() return floor(Slot.WellArt() * 100 + 0.5) end, Slot.SetWellArt,
		{ width = COL, format = function(v) return v .. "%" end, desc = "How solid the art behind empty icons is. Lower lets more show through." })
	wells:SetPoint("TOPLEFT", backs, "BOTTOMLEFT", 0, -ROW_GAP)
	-- The health color. `own` works as it does in Parts.color.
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

-- The current look's options, if it has any.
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
				desc = "How solid the background of your windows, chat, tracker and more is." })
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
			none:SetText(UI.LOOK_NAMES[Theme.Look()] .. " has no options.")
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

-- The presets and the parts, a tab each. room: the height to fill; call f:Fit(height) when it changes. The presets
-- scroll in it, and a taller part makes f taller. opts: perRow, keep and cut go to the gallery.
--   f.tabs, f.gallery, f.parts[key]
-- A part is made when its tab first opens, or when f.parts[key] is read. Making all five at once is slow.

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
	-- The page of tab `index`, made if needed. Tab 1 is the presets.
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
	-- The search goes beside the tabs if it fits, else in a row above the cards.
	if opts.cut and Shy.HubTurn then Shy.HubTurn() end
	local beside = UI.GallerySearchBeside(tabs, width)
	local gallery = Chooser.Gallery(f, width, { perRow = opts.perRow, height = room - body, keep = opts.keep,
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
	local stood = {}   -- the gallery's opts.keep
	Shy.HubSection("theme", function(page, top)
		local room = Chooser.Room(page, page.width, page:GetHeight() - page.leadTall - 6, { keep = stood, cut = true })
		Shy.HubPlace(page, room, top)
		if Shy.HubSized then Shy.HubSized(room) end
		function page:Fit(height) room:Fit(height - 6) end
		page.theme = room
		return room, function() room:Refresh() end
	end)
	-- Makes the room ahead of time while the window is open, so it opens at once.
	if Shy.HubAhead then Shy.HubAhead("theme") end
	-- The words on the window's Theme entry, cached until the theme changes.
	local briefed = {}
	Shy.HubBrief("theme", function()
		if briefed.stamp == told.stamp then return briefed.words end
		briefed.stamp = told.stamp
		local worn = Theme.PresetWorn()
		local preset = worn ~= "own" and Named(Theme.PRESETS, worn) or nil
		local look = UI.LOOK_NAMES[Theme.Look()]
		if briefed.made and briefed.preset == preset and briefed.look == look then return briefed.words end
		briefed.made, briefed.preset, briefed.look = true, preset, look
		-- "Native Silver", not "Native Silver, Native".
		if preset and look and not preset:find(look, 1, true) then
			briefed.words = preset .. ", " .. look
		else
			briefed.words = preset or (look and (CUSTOM.name .. ", " .. look)) or nil
		end
		return briefed.words
	end, true)
end

-- Setup's Theme page: the same room. A pick applies at once, and plan.theme is a snapshot taken after each one. If you
-- close setup without finishing, your old theme comes back.

local S = Shy.Setup
if not (S and S.Step) then return end

local planned   -- setup's current plan
local stood = setmetatable({}, { __mode = "k" })   -- by plan: the gallery's opts.keep

local function Capture()
	if planned and planned.theme and S.IsOpen and S.IsOpen() then planned.theme = Chooser.Snapshot() end
end
for _, event in ipairs(EVENTS) do Shy:On(event, Capture) end

local function ThemePage(parent, width, plan, room)
	planned = plan
	stood[plan] = stood[plan] or {}
	return Chooser.Room(parent, width, room or 494, { keep = stood[plan] })
end

-- Setup always turns on ShyDock's bar background with a theme, since every look has art for it.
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
	id = "theme", order = 15, title = "Theme", guided = true,
	ask = "Pick a theme",
	lead = "Pick a ready-made theme, or change the parts you want. You'll see it on your screen right away.",
	brief = function(plan)
		local t = plan.theme
		local worn = Theme.PresetWorn({ look = t.look, accent = t.pick, bar = t.bar, slot = t.slot, ground = t.ground, health = t.health,
			gradient = Theme.GradientKey(t.gradient), font = t.font, options = t.options,
			frames = t.frames, plates = t.plates })
		local preset, look = Named(Theme.PRESETS, worn), UI.LOOK_NAMES[t.look]
		-- "Native Silver", not "Native Silver, Native".
		if preset and look and not preset:find(look, 1, true) then return preset .. ", " .. look end
		return preset or (CUSTOM.name .. ", " .. look)
	end,
	Plan = function(plan)
		plan.theme = Chooser.Snapshot()
		planned = plan
	end,
	Build = ThemePage,
	-- With ShySkin on, Next goes to its page about the game's windows.
	walks = function(plan) return plan ~= nil and plan.skin ~= nil end,
	Run = function(plan)
		local answers = plan.theme
		if S.Act(plan) == "stay" then WearWithFrame(answers) else S.Wait("theme", answers) end
		return false
	end,
	Later = WearWithFrame,
	Shown = function() BarFrame(true) end,
	Worn = Worn,
	PutBack = function(kept)
		Chooser.Wear(kept)
		if kept.barFrame ~= nil then BarFrame(kept.barFrame) end
	end,
})

-- Before setup, and when it starts, a profile that never picked a theme gets one that matches the game's look.
local function Start()
	if Shy.Bare and Shy.Bare() then Theme.Starter() end
end
Shy:On("SHY_LOGIN", Start)
Shy:On("SHY_JOINED", function() Theme.Starter() end)
