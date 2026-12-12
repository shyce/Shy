-- What an icon is made of, and the rows of them.
-- The game makes a container's buttons ten at a time, sometimes in a fight, and calls Kit.Maker's function for each.
-- Everything a button has is given to it there: afterwards it can't be touched while auras are secret.

local ADDON, ns = ...
local UI, Skin, Theme, Slot = Shy.UI, Shy.Skin, Shy.Theme, Shy.Slot

local K = {}
ns.Kit = K

local TIME_UNDER = 13   -- room under an icon for its time
local SOON = 30         -- seconds left when a time turns gold
K.TIME_UNDER = TIME_UNDER

local INK = UI.colors.worldInk

-- A debuff's kind to its frame color, as the game wants it: keys are its dispel names, "None" for the rest.
local harm
local function Harm()
	if not harm then
		harm = {}
		for kind, c in pairs(Theme.HARM) do harm[kind] = CreateColor(c[1], c[2], c[3]) end
	end
	return harm
end

-- Gold while under SOON seconds are left, the names' ink otherwise; in the last BEAT seconds the gold beats,
-- full on each second and faint on each half.
local BEAT, FAINT = 10, 0.38
local soon
local function Soon()
	if not soon then
		local gold = UI.colors.alert
		soon = C_CurveUtil.CreateColorCurve()
		soon:SetType(Enum.LuaCurveType.Linear)
		for half = 0, BEAT * 2 - 1 do
			soon:AddPoint(half / 2, CreateColor(gold[1], gold[2], gold[3], half % 2 == 0 and 1 or FAINT))
		end
		soon:AddPoint(BEAT, CreateColor(gold[1], gold[2], gold[3], 1))
		soon:AddPoint(SOON, CreateColor(gold[1], gold[2], gold[3], 1))
		soon:AddPoint(SOON + 0.01, CreateColor(INK[1], INK[2], INK[3], 1))
		soon:AddPoint(86400, CreateColor(INK[1], INK[2], INK[3], 1))
	end
	return soon
end

-- A time or a count on an icon, in the number face; words (a name) in the names' face.
local function Label(parent, size, words)
	return UI.Words(parent, (words and UI.NameFont or UI.NumberFont)(size, "OUTLINE"), INK, { world = true, justify = "CENTER" })
end

-- A number on an icon `size` across: inside its frame's inner face, a pixel clear of it, at the size the widest it
-- says fits there, `most` at most (Shy.Slot's rule for every icon).
local function Number(parent, to, point, size, widest, most)
	local face = Slot.Face(size)
	local per = Shy.Per(UIParent)
	local text = Slot.NumberSize(size - 2 * face, widest, most, per)
	local fs = Label(parent, text)
	Slot.SeatNumber(fs, to, point, face + (per and 1 / per or 1), text)
	return fs
end

-- A time over an icon's foot on a frame's row: fitted to the icon's whole width, not inside its frame (on a small icon
-- the face leaves room for too small a time to read). Seconds fit the icon; minutes may reach a hair into the gap
-- either side, never to the next icon. As large as T.db.frameText at most. Each is kept to be fitted again when that
-- changes (K.Numbers).
local inTimes = setmetatable({}, { __mode = "k" })   -- font string -> { cell, size, gap }
function K.InTime(fs, cell, size, gap)
	local per = Shy.Per(UIParent)
	local px = per and 1 / per or 1
	local most = ns.T.db.frameText or 10
	local text = math.min(Slot.NumberSize(size, "90s", most, per), Slot.NumberSize(size + gap - px, Slot.WIDEST.time, most, per))
	fs:SetFontObject(UI.NumberFont(text, "OUTLINE"))
	UI.Ink(fs, INK)   -- (a font object brings its own color)
	Slot.SeatNumber(fs, cell, "BOTTOM", px, text, nil, Slot.Face(size) * 0.5 + px)
	local was = inTimes[fs]
	if was then
		was[1], was[2], was[3] = cell, size, gap
	else
		inTimes[fs] = { cell, size, gap }
	end
end

-- The number size changed: every time on a frame's row fitted again. Ours alone, made on the game's buttons: out of a
-- fight (the caller waits for it).
function K.Numbers()
	for fs, at in pairs(inTimes) do K.InTime(fs, at[1], at[2], at[3]) end
end

-- How far up a time beside an icon stands, so its figures' middle is level with the icon's.
local function Level(fs)
	local file, size = fs:GetFont()
	if type(file) ~= "string" or issecretvalue(file) or type(size) ~= "number" then return 0 end
	local _, _, y = Slot.NumberSeat("CENTER", 0, size, file)
	return y
end

-- What is made on an icon is colored directly, not through the theme: it reads a region's color back on a change,
-- which a button's own regions refuse in a fight.
local housed = setmetatable({}, { __mode = "k" })   -- texture -> its piece (Wear)

-- The look's steel and your color as Wear paints them: read once for a whole pass over the icons (Paint).
local paint = { ring = { color = {} } }
local function Paint()
	local p = paint
	-- (The look's steel, as on ShyFrames' own risers: UI.PieceTone.)
	p.er, p.eg, p.eb = UI.PieceTone.edge()()
	local c = p.ring.color
	c[1], c[2], c[3] = Theme.Accent()
end

-- `painted`: Paint was read for this pass already.
local function Wear(texture, piece, painted)
	local p = paint
	if not painted and (piece == "edge" or piece == "bezel" or piece == "drain") then Paint() end
	if piece == "edge" then
		texture:SetVertexColor(p.er, p.eg, p.eb)
	elseif piece == "bar" then
		local c = UI.colors.fill
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "still" then
		-- A bar for a buff that never runs out: the fill, quieter.
		local c = UI.colors.fill
		texture:SetVertexColor(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 1)
	elseif piece == "steel" then
		local c = Skin.colors.on
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "pill" then
		-- A pill's plate is its own and overlaps none: it is the theme's ground.
		texture:SetVertexColor(UI.GroundColor())
	elseif piece == "bezel" then
		-- The watch's bezel: a cooldown swiping the slot frame's band, in your color.
		Slot.Ring(texture, p.ring)
	elseif piece == "drain" then
		local c = p.ring.color
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "trough" then
		-- A bar's trough: your color, deep, so an empty bar still belongs to the rest.
		local c, k = UI.colors.fill, K.TROUGH.deep
		texture:SetVertexColor(c[1] * k, c[2] * k, c[3] * k, K.TROUGH.alpha)
	end
end

-- Entries with a plate, and what colors its edge and tab (below, by K.Mark).
local trimmed = setmetatable({}, { __mode = "k" })
local Trim

-- The theme changed: what is made on the icons is colored again, once the buttons may be touched.
local function Rehouse()
	Paint()
	for texture, piece in pairs(housed) do Wear(texture, piece, true) end
	for e in pairs(trimmed) do Trim(e) end
end
Shy:On("SHY_THEME", function()
	ns.WhenFree("housing", Rehouse)
end)

local SOLID = "Interface\\Buttons\\WHITE8X8"
K.DRAIN = 4                          -- what a drain takes under an icon: its gap and its hair
local ARRIVE_X, ARRIVE_TIME = 10, 0.3   -- how far one arriving slides in, and how long it takes
local SWEEP_W, SWEEP_TIME, SWEEP_DELAY = 22, 0.5, 0.12   -- the light across one arriving
local GOLDEN = {}   -- the time's binding, gold when nearly out (made on first use: the theme is ready then)

-- The time as "40m" or "8s" (UI.AuraTime), gold when nearly out.
local function Timed(label)
	label:SetWordWrap(false)
	if not GOLDEN.textColor then
		GOLDEN.textColor = { curve = Soon(), property = Enum.DurationTextBindingProperty.RemainingDuration }
		GOLDEN.textFormatter = UI.AuraTime()
	end
	return GOLDEN
end

-- A debuff's piece takes its kind's color from the game, never your color: what it is reads at a glance.
local function Kind(button, texture)
	button:AddDispelTypeTexture(texture, {
		style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
		showWithoutDispelType = true,
		customDispelColorMap = Harm(),
	})
end

-- A hair of your color running out with the time (a debuff's in its kind's); `cell`: a pill's icon, the hair
-- underlining the time beside it. `foot`: in the foot of the housing it stands in (`foot` high), in your color
-- whatever it is: on a frame's row, what is yours among everyone's.
local function Drain(button, cell, debuff, foot)
	local bar = CreateFrame("StatusBar", nil, button)
	if cell then
		bar:SetPoint("BOTTOMLEFT", cell, "BOTTOMRIGHT", K.PILL_PAD + 1, 0)
		bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -(K.PILL_PAD + 1), K.PILL_PAD)
	elseif foot then
		bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, -foot)
		bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, -foot)
		debuff = false
	else
		bar:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
		bar:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -2)
	end
	bar:SetHeight(foot or 2)
	bar:SetStatusBarTexture(SOLID)
	bar:SetReverseFill(not foot)   -- the shelf's runs out away from the minimap, a row's toward its start
	local trough = bar:CreateTexture(nil, "BACKGROUND")
	trough:SetAllPoints()
	trough:SetColorTexture(0, 0, 0, 0.55)
	local fill = bar:GetStatusBarTexture()
	if debuff then
		Kind(button, fill)
	else
		housed[fill] = "drain"
		Wear(fill, "drain")
	end
	bar:SetMinMaxValues(0, 1)
	button:SetDurationBar(bar, { direction = Enum.StatusBarTimerDirection.RemainingTime, interpolation = Enum.StatusBarInterpolation.Immediate })
end

K.PILL_PAD = 2   -- round the icon inside a pill

-- A pill's plate: its own, the family's beveled edge round a fill at the Background setting; a debuff's edge
-- in its kind's color, a coating's in your color. The icon in it stands bare: the pill's is its one edge.
-- On a frame of its own under the icon: the game draws no texture made on its button itself.
local function Pill(button, debuff, steel)
	local plate = CreateFrame("Frame", nil, button)
	plate:SetAllPoints()
	plate:SetFrameLevel(button:GetFrameLevel())
	local fill = plate:CreateTexture(nil, "BACKGROUND")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	fill:SetTexture(SOLID)
	housed[fill] = "pill"
	Wear(fill, "pill")
	local edge = plate:CreateTexture(nil, "BORDER")
	edge:SetAllPoints()
	edge:SetTexture(Skin.FRAME)
	edge:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
	if debuff then
		Kind(button, edge)
	else
		local piece = steel and "steel" or "edge"
		housed[edge] = piece
		Wear(edge, piece)
	end
	plate.edge = edge
	return plate
end

-- Every arrival made, so they can be hushed (below): { from, back, fade, sheen, shelf }.
local arrivals = {}
local shelfFrom = {}  -- row -> the side its arrivals come from: 1 from the right, -1 from the left (K.ArriveFrom)

-- One that comes in slides from the minimap's side as it shows, and a light crosses its icon. The game plays
-- both when the aura is first shown; they must belong to a child of the button, and may move the button.
-- `shelf`: the shelf's row it stands in, which it comes in from the start of.
local function Arrive(button, cell, shelf)
	local x = ARRIVE_X * (shelf and shelfFrom[shelf] or 1)
	local motion = CreateFrame("Frame", nil, button)
	local slide = motion:CreateAnimationGroup()
	local from = slide:CreateAnimation("Translation")
	from:SetTarget(button)
	from:SetOffset(x, 0)
	from:SetDuration(0)
	from:SetOrder(1)
	local back = slide:CreateAnimation("Translation")
	back:SetTarget(button)
	back:SetOffset(-x, 0)
	back:SetDuration(ARRIVE_TIME)
	back:SetSmoothing("OUT")
	back:SetOrder(2)
	local fade = slide:CreateAnimation("Alpha")
	fade:SetTarget(button)
	fade:SetFromAlpha(0)
	fade:SetToAlpha(1)
	fade:SetDuration(ARRIVE_TIME)
	fade:SetOrder(2)
	button:AddAuraShownAnimation(slide)
	local clip = CreateFrame("Frame", nil, button)
	clip:SetAllPoints(cell)
	clip:SetClipsChildren(true)
	local sheen = clip:CreateTexture(nil, "OVERLAY")
	sheen:SetTexture(Shy.Brand.SHEEN)
	sheen:SetBlendMode("ADD")
	sheen:SetAlpha(0.8)
	sheen:SetPoint("TOPRIGHT", clip, "TOPLEFT")
	sheen:SetPoint("BOTTOMRIGHT", clip, "BOTTOMLEFT")
	sheen:SetWidth(SWEEP_W)
	local sweep = sheen:CreateAnimationGroup()
	local cross = sweep:CreateAnimation("Translation")
	cross:SetOffset(cell:GetWidth() + SWEEP_W, 0)
	cross:SetDuration(SWEEP_TIME)
	cross:SetStartDelay(SWEEP_DELAY)
	cross:SetSmoothing("OUT")
	button:AddAuraShownAnimation(sweep)
	arrivals[#arrivals + 1] = { from = from, back = back, fade = fade, sheen = sheen, shelf = shelf }
end

-- The game shows every icon again when it rebuilds a container: on UNIT_FLAGS and UNIT_FACTION of yours (it
-- watches those for any group filtered by spell, as the shelf's never-ending buffs are), and when a group's
-- filters change. It hides each icon and shows it again, which plays its arrival as though the aura had just come:
-- every buff slid in again on leaving a fight or looting. Around those rebuilds the arrivals are hushed (they play
-- with nothing moving and no light) and given back a moment later, so only an aura that comes slides in.
-- They are our own animations, told only while auras can be read.
local HUSH = 0.6
local hushed, hushes = false, 0
local function Voice(on)
	for _, a in ipairs(arrivals) do
		local x = on and ARRIVE_X * (a.shelf and shelfFrom[a.shelf] or 1) or 0
		pcall(a.from.SetOffset, a.from, x, 0)
		pcall(a.back.SetOffset, a.back, -x, 0)
		pcall(a.fade.SetFromAlpha, a.fade, on and 0 or 1)
		pcall(a.sheen.SetAlpha, a.sheen, on and 0.8 or 0)
	end
end
local function Unhush()
	if not hushed then return end
	if not ns.Free() then
		ns.WhenFree("arrivals", Unhush)
		return
	end
	hushed = false
	Voice(true)
end
function K.Hush()
	if not ns.Free() then return false end
	if not hushed then
		hushed = true
		Voice(false)
	end
	hushes = hushes + 1
	local mine = hushes
	C_Timer.After(HUSH, function()
		if mine == hushes then Unhush() end
	end)
	return true
end
function K.Hushed() return hushed end

-- A shelf row's arrivals come from the right (1) or the left (-1): the side its pull is on.
function K.ArriveFrom(row, sign)
	if sign == (shelfFrom[row] or 1) then return end
	shelfFrom[row] = sign
	ns.WhenFree("arrive-from", function()
		if not hushed then Voice(true) end
	end)
end

-- The rebuilds the game makes on its own. At a fight's end the flags may change while auras are still kept from
-- us: the end of the fight hushes too, before the container's next frame redraws.
local rebuilds = CreateFrame("Frame")
rebuilds:RegisterUnitEvent("UNIT_FLAGS", "player")
rebuilds:RegisterUnitEvent("UNIT_FACTION", "player")
rebuilds:RegisterEvent("PLAYER_REGEN_ENABLED")
rebuilds:SetScript("OnEvent", function() K.Hush() end)

-- A button is the game's: it runs no script of ours and its own tooltip takes no lines (see K.Tip).
--
-- spec:
--   size      the icon, square
--   time      "in" (over the icon's foot), "foot" (in the icon's foot on a fade), "under" (below it),
--             "beside" (a pill's, right of its icon) or nil; all but "in" gold when nearly out, beating at the last
--   drain     a hair of your color under the icon running out with the time (the time, if under, under it)
--   pill      a pill this wide: a plate of its own, the icon at its left, its foot draining
--   watch     the frame a bezel: its band lit in your color for the time left, running out round the icon
--   plain     no shade over the icon at all
--   arrive    one that comes slides in from the minimap's side with a light across it
--   shelf     the shelf's row it stands in ("buffs", "harm"): it arrives from that row's start (K.ArriveFrom)
--   harm      a debuff: its frame takes its kind's color
--   cancel    a right click removes it (your own buffs)
--   steel     a frame color of its own (a weapon's coating: your color)
--   mine      yours among everyone's: a hair of your color under it (`foot` high), running out with the time
--   through   a mark inside a frame you click (a cell of the healing grid): it takes no mouse, so every click
--             lands on the frame under it, and it has no tooltip
function K.Maker(spec)
	local size = spec.size
	return function(button)
		local pad = spec.pill and K.PILL_PAD or 0
		button:SetSize(spec.pill or size, size + 2 * pad)
		if spec.pill then Pill(button, spec.harm, spec.steel) end
		local cell = button
		if spec.pill then
			cell = CreateFrame("Frame", nil, button)
			cell:SetSize(size, size)
			cell:SetPoint("LEFT", button, "LEFT", pad, 0)
			cell:SetFrameLevel(button:GetFrameLevel() + 1)
		end
		local icon = cell:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(unpack(UI.ICON_TRIM))   -- crops the icon's built-in border
		local slot = Slot.New(button, { to = spec.pill and cell or nil, icon = icon, size = size, color = spec.steel })
		if spec.pill then slot:Bare(true) end   -- one edge to a pill: its own
		local cooldown
		if not spec.plain then
			cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
			cooldown:SetAllPoints(icon)
			cooldown:SetDrawBling(false)
			cooldown:SetDrawEdge(false)
			cooldown:SetHideCountdownNumbers(true)   -- the time is our own text
			if spec.watch then
				-- The frame itself runs out round the icon: its band lit for the time left, nothing over the
				-- picture. A debuff's in ink: its frame wears its kind already, and a swipe can't take it.
				cooldown:SetReverse(false)
				if spec.harm then
					Slot.Ring(cooldown, { color = { INK[1], INK[2], INK[3], 0.9 } })
				else
					housed[cooldown] = "bezel"
					Slot.Ring(cooldown, { color = { Theme.Accent() } })
				end
			else
				cooldown:SetDrawEdge(true)
				cooldown:SetReverse(true)                -- the shade grows as time runs out
				Slot.Swipe(cooldown)
			end
		end
		local over = CreateFrame("Frame", nil, button)
		over:SetAllPoints()
		over:SetFrameLevel((cooldown or cell):GetFrameLevel() + 1)

		button:SetIcon(icon)
		if cooldown then button:SetDurationCooldown(cooldown) end
		if spec.drain or (spec.pill and spec.time) then Drain(button, spec.pill and cell, spec.harm) end
		if spec.mine then Drain(button, nil, spec.harm, spec.foot or 2) end
		if spec.time == "under" then
			local time = Label(over, 11)
			time:SetPoint("TOP", button, "BOTTOM", 0, spec.drain and -(K.DRAIN + 2) or -2)
			button:SetDurationText(time, Timed(time))
		elseif spec.time == "beside" then
			-- Centred on the room beside the icon, by its figures' ink: a time is never cut short.
			local time = Label(over, 12)
			time:SetPoint("CENTER", button, "RIGHT", -(spec.pill - size - pad) / 2, Level(time))
			button:SetDurationText(time, Timed(time))
		elseif spec.time == "foot" then
			local fade = over:CreateTexture(nil, "BACKGROUND")
			fade:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT")
			fade:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT")
			fade:SetHeight(size * 0.52)
			fade:SetColorTexture(1, 1, 1)
			fade:SetGradient("VERTICAL", CreateColor(0, 0, 0, UI.UNDER_WORDS), CreateColor(0, 0, 0, 0))
			local time = Number(over, icon, "BOTTOM", size, Slot.WIDEST.time, math.max(10, math.floor(size * 0.42 + 0.5)))
			button:SetDurationText(time, Timed(time))
		elseif spec.time == "in" then
			-- The same fade under it as "foot": a time over a bright icon must still read.
			local fade = over:CreateTexture(nil, "BACKGROUND")
			fade:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT")
			fade:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT")
			fade:SetHeight(size * 0.44)
			fade:SetColorTexture(1, 1, 1)
			fade:SetGradient("VERTICAL", CreateColor(0, 0, 0, UI.UNDER_WORDS), CreateColor(0, 0, 0, 0))
			local time = Label(over, 10)
			K.InTime(time, cell, size, spec.gap or 2)
			button:SetDurationText(time, Timed(time))   -- "19m", not the game's "19 m"
		end
		local count = Number(over, cell, "TOPRIGHT", size, Slot.WIDEST.stack, Slot.CountSize(size))
		button:SetApplicationCount(count)
		if spec.arrive then Arrive(button, cell, spec.shelf) end

		-- A debuff's icon framed in its kind's color; a pill's edge is that already.
		if spec.harm and not spec.pill then
			local mark = over:CreateTexture(nil, "ARTWORK")
			Slot.Follow(mark, "mark", cell)
			Kind(button, mark)
		end
		if spec.cancel then button:SetCancelAuraButtons("RightButtonUp") end
		if spec.through then
			-- (Asked for, not relied on: where the game refuses, the mark keeps its own tooltip and its few units
			-- of the frame.)
			pcall(button.EnableMouse, button, false)
		else
			K.Tip(button, "ANCHOR_BOTTOMLEFT")
		end
	end
end

-- A debuff's piece in its kind's color, for what a recipe adds to a button of its own.
K.Kind = Kind

-- An icon's own tooltip is the game's forbidden one: it takes no lines and is no hover of ours. Out of a fight
-- Caster.lua works out which icon the mouse is on and shows the game's ordinary tooltip for it, so the icon's
-- own is given no place (an unanchored tooltip never draws). In a fight it has its place back (K.Tips).
local tips = {}        -- button -> where its own tooltip stands when it has a place
local owning = false   -- ours is the tooltip: the icons' own have no place

function K.Tip(button, anchor)
	tips[button] = anchor
	button:SetTooltipAnchorPoint(owning and "ANCHOR_NONE" or anchor)
end

-- Takes the icons' own tooltip away (true) or gives it back (false). Returns how many icons refused.
function K.Tips(own)
	owning = own and true or false
	local refused = 0
	for button, anchor in pairs(tips) do
		-- (A button of the game's is shut to us while auras are secret: not asked at all then.)
		if Shy.Sealed(button) or not pcall(button.SetTooltipAnchorPoint, button, owning and "ANCHOR_NONE" or anchor) then
			refused = refused + 1
		end
	end
	return refused
end

function K.Owning()
	return owning
end

local hits = setmetatable({}, { __mode = "k" })   -- a group's options -> { width, height } of the part the mouse can be on

-- A group's options for AddAuraGroup. spec is Kit.Maker's, and:
--   most      how many icons at most (any number when nil)
--   filters   candidate filters
--   sort      an AuraContainerSortMethod
--   gap       between two icons, and to the group before it
--   after     between this group and the one before it instead (0: one pitch through both)
--   line      to the row before it; newLine starts a row of its own
function K.Group(spec)
	local tall = spec.size + (spec.drain and K.DRAIN or 0) + (spec.time == "under" and TIME_UNDER or 0)
		+ (spec.pill and 2 * K.PILL_PAD or 0)
	local wide = spec.pill or spec.size
	local options = {
		maxFrameCount = spec.most,
		initializeFrame = K.Maker(spec),
		candidateFilters = spec.filters,
		sortMethod = spec.sort or AuraContainerSortMethod.Default,
		layout = {
			elementSpacing = spec.gap, groupSpacing = spec.after or spec.gap,
			lineSpacing = spec.line or spec.gap, groupLineSpacing = spec.line or spec.gap,
			forceNewLine = spec.newLine and true or false,
			elementWidth = wide, elementHeight = tall,
		},
	}
	hits[options] = { wide, spec.size + (spec.pill and 2 * K.PILL_PAD or 0) }
	return options
end

-- A bar: the icon at the left end, the name along the bar, the time at the right end, the bar itself running
-- down as the time does. The game fills every one of them; who cast it is the tooltip's to say.
--
-- spec:
--   width     the bar's width; height (default K.BAR) its height and the icon's size
--   time      true: the bar and a time run down; otherwise the bar stands full (a buff that never runs out)
--   cancel    a right click removes it
--   steel     a frame and fill color of its own (a weapon's coating: your color)
--   harm      a debuff: its bar filled and its icon framed in its kind's color, never your color
--   arrive    one that comes slides in from the minimap's side with a light across its icon
--   shelf     the shelf's row it stands in: it arrives from that row's start (K.ArriveFrom)
K.BAR = 18
K.SEAM = 2                               -- between a bar's icon and the bar
K.TROUGH = { deep = 0.24, alpha = 0.9 }  -- a trough: how much of your color, and how solid

function K.BarMaker(spec)
	local height = spec.height or K.BAR
	return function(button)
		button:SetSize(spec.width, height)
		-- The icon, in a slot of its own at the left end.
		local cell = CreateFrame("Frame", nil, button)
		cell:SetSize(height, height)
		cell:SetPoint("LEFT", button, "LEFT", 0, 0)
		local icon = cell:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(unpack(UI.ICON_TRIM))
		Slot.New(button, { to = cell, icon = icon, size = height, color = spec.steel })
		button:SetIcon(icon)
		-- The bar, from the icon to the right end.
		local bar = CreateFrame("StatusBar", nil, button)
		bar:SetPoint("TOPLEFT", cell, "TOPRIGHT", K.SEAM, 0)
		bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
		Skin.HatchBar(bar)
		local fill = bar:GetStatusBarTexture()
		local trough = bar:CreateTexture(nil, "BACKGROUND")
		trough:SetAllPoints()
		Skin.Hatch(trough)
		housed[trough] = "trough"
		Wear(trough, "trough")
		if spec.harm then
			-- A debuff runs down in its kind's color, so it never reads as one of your buffs.
			button:AddDispelTypeTexture(fill, {
				style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
				showWithoutDispelType = true,
				customDispelColorMap = Harm(),
			})
		else
			local piece = (spec.steel and "steel") or (spec.time and "bar") or "still"
			housed[fill] = piece
			Wear(fill, piece)
		end
		bar:SetMinMaxValues(0, 1)
		if spec.time then
			button:SetDurationBar(bar, { direction = Enum.StatusBarTimerDirection.RemainingTime, interpolation = Enum.StatusBarInterpolation.Immediate })
		else
			bar:SetValue(1)
		end
		local over = CreateFrame("Frame", nil, button)
		over:SetAllPoints()
		over:SetFrameLevel(bar:GetFrameLevel() + 1)
		local time
		if spec.time then
			time = Label(over, 11)
			time:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
			button:SetDurationText(time, Timed(time))
		end
		-- The name takes the bar up to the time.
		local name = Label(over, 11, true)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(false)
		name:SetPoint("LEFT", bar, "LEFT", 4, 0)
		if time then name:SetPoint("RIGHT", time, "LEFT", -4, 0) else name:SetPoint("RIGHT", bar, "RIGHT", -4, 0) end
		button:SetSpellName(name)
		local count = Number(over, cell, "BOTTOMRIGHT", height, Slot.WIDEST.stack, Slot.CountSize(height))
		button:SetApplicationCount(count)
		if spec.harm then
			-- A debuff's bar: its icon framed in its kind's color, as an icon of the row is.
			local mark = over:CreateTexture(nil, "ARTWORK")
			Slot.Follow(mark, "mark", cell)
			button:AddDispelTypeTexture(mark, {
				style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
				showWithoutDispelType = true,
				customDispelColorMap = Harm(),
			})
		end
		if spec.arrive then Arrive(button, cell, spec.shelf) end
		if spec.cancel then button:SetCancelAuraButtons("RightButtonUp") end
		K.Tip(button, "ANCHOR_LEFT")
	end
end

-- A group of bars for AddAuraGroup, one to a line. spec is Kit.BarMaker's, and most, filters, sort, gap, line,
-- newLine as Kit.Group's.
function K.BarGroup(spec)
	local options = {
		maxFrameCount = spec.most,
		initializeFrame = K.BarMaker(spec),
		candidateFilters = spec.filters,
		sortMethod = spec.sort or AuraContainerSortMethod.Default,
		layout = {
			elementSpacing = spec.gap, groupSpacing = spec.gap,
			lineSpacing = spec.gap, groupLineSpacing = spec.line or spec.gap,
			forceNewLine = spec.newLine and true or false,
			elementWidth = spec.width, elementHeight = spec.height or K.BAR,
		},
	}
	hits[options] = { spec.width, spec.height or K.BAR }
	return options
end

-- What stands past the buffs (what you give, what you lack, what you could give your target) wears the shelf's
-- look, so it reads as more of the same row: an icon in the icon looks, the icon in a pill's plate in pills (a time
-- beside it), a bar with its name in bars. Ours alone, never the game's: it may change at any time out of a fight.
--   local e = K.Entry(parent, inset)   -- inset: the picture that far in, a share of the icon (a glyph, not an icon)
--   K.Shape(e, shape)                  -- the shelf's shape (Shelf.Shape): again whenever the look changes
--   K.Say(e, name, note, timed, k)     -- its name (e.label: a bar's words) and a count or time: a count on the icon's corner, a
--                                      -- time centred in its foot, beside it in a pill, at a bar's end. k: how bright the words, 0 to 1
--   K.Run(e, value, color)             -- a bar's fill, 0 to 1, in `color` (else your color); nil: an empty trough
--   K.Mark(e, r, g, b) / K.Mark(e)     -- a meaning color, or none: the slot's frame, a pill's edge
--   K.Drop(e, shown, lit)              -- a click opens a list: the slot's tab, on a pill's foot too. lit: it's open
--   e.cell                             -- the icon's square, with e.picture and e.slot: what glimmers and has a tab
--   e.width, e.height                  -- what it takes, as shaped
-- The bar and the plate are made the first time they're needed.

-- A time on an icon: centred in its foot on a fade, as the shelf's own buffs say it. Fitted again as the size changes.
local function Foot(e, size)
	if not e.time then
		e.shade = e.cell:CreateTexture(nil, "OVERLAY", nil, 1)
		e.shade:SetPoint("BOTTOMLEFT", e.picture, "BOTTOMLEFT")
		e.shade:SetPoint("BOTTOMRIGHT", e.picture, "BOTTOMRIGHT")
		e.shade:SetColorTexture(1, 1, 1)
		e.shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, UI.UNDER_WORDS), CreateColor(0, 0, 0, 0))
	end
	if e.timeFor == size then return end
	e.timeFor = size
	e.shade:SetHeight(size * 0.52)
	local face = Slot.Face(size)
	local per = Shy.Per(UIParent)
	local text = Slot.NumberSize(size - 2 * face, Slot.WIDEST.time, math.max(10, math.floor(size * 0.42 + 0.5)), per)
	if e.time then
		e.time:SetFontObject(UI.NumberFont(text, "OUTLINE"))
		UI.Ink(e.time, INK)   -- (a font object brings its own color)
	else
		e.time = Label(e.over, text)
	end
	Slot.SeatNumber(e.time, e.picture, "BOTTOM", face + (per and 1 / per or 1), text)
end

local function Lay(e)
	local shape = e.shape
	if not shape then return end
	local size, kind = shape.size, shape.kind
	local beside = kind == "pill" and e.timed and (e.said or "") ~= ""
	local pad = kind == "pill" and K.PILL_PAD or 0
	e.width = kind == "bar" and shape.width or beside and shape.pill or size + 2 * pad
	e.height = size + 2 * pad
	e:SetSize(e.width, e.height)
	e.cell:ClearAllPoints()
	if kind == "icon" then
		e.cell:SetPoint("CENTER")
	else
		e.cell:SetPoint("LEFT", e, "LEFT", pad, 0)
	end
	if e.plate then e.plate:SetShown(kind == "pill") end
	if e.bar then e.bar:SetShown(kind == "bar") end
	e.label:SetShown(kind == "bar")
	e.note:ClearAllPoints()
	if kind == "bar" then
		e.note:SetPoint("RIGHT", e.bar, "RIGHT", -4, 0)
		e.label:SetPoint("RIGHT", e.note, "LEFT", -4, 0)
	else
		-- (Centred on the room beside the icon, by its figures' ink, as a pill's time is.)
		e.note:SetPoint("CENTER", e, "RIGHT", -(e.width - size - pad) / 2, Level(e.note))
	end
	local inCorner = kind == "icon" or not (beside or kind == "bar")
	local inFoot = kind == "icon" and e.timed and (e.said or "") ~= ""
	if inFoot then Foot(e, size) end
	if e.time then
		e.time:SetShown(inFoot)
		e.shade:SetShown(inFoot)
		e.time:SetText(inFoot and e.said or "")
	end
	e.note:SetShown(not inCorner)
	e.note:SetText(inCorner and "" or e.said or "")
	e.count:SetText(inCorner and not inFoot and e.said or "")
end

local function Plate(e)
	if e.plate then return end
	e.plate = Pill(e)
	trimmed[e] = true
end

-- A pill's icon stands bare, so its slot shows no color and no tab: the plate does. Its edge wears the entry's color
-- (else the look's steel), and the slot's own tab stands on its foot, colored as the slot colors it.
Trim = function(e)
	local plate = e.plate
	if not plate then return end
	local mark, edge = e.mark, plate.edge
	if mark then
		housed[edge] = nil
		edge:SetVertexColor(mark[1], mark[2], mark[3])
	elseif housed[edge] ~= "edge" then
		housed[edge] = "edge"
		Wear(edge, "edge")
	end
	local show = e.drops == true and e.shape ~= nil and e.shape.kind == "pill"
	local tab = e.tab
	if show and not tab then
		-- (On the icon's square, over the picture, reaching out to the plate's edge.)
		tab = e.cell:CreateTexture(nil, "OVERLAY", nil, -6)
		e.tab = tab
		Slot.Follow(tab, "drop", e.cell, -K.PILL_PAD, -K.PILL_PAD)
	end
	if not tab then return end
	tab:SetShown(show)
	if not show then return end
	local r, g, b
	if mark then r, g, b = mark[1], mark[2], mark[3] else r, g, b = Theme.Accent() end
	if e.dropLit then
		local k = Slot.DROP_LIT
		r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
	end
	tab:SetVertexColor(r, g, b)
end

function K.Mark(e, r, g, b)
	e.slot:Mark(r, g, b)
	local mark = e.mark
	if r == nil then
		if not mark then return end
		e.mark = nil
	elseif mark and mark[1] == r and mark[2] == g and mark[3] == b then
		return
	else
		e.mark = { r, g, b }
	end
	Trim(e)
end

function K.Drop(e, shown, lit)
	e.slot:Drop(shown, lit)
	shown, lit = shown and true or false, lit and true or false
	if (e.drops or false) == shown and (e.dropLit or false) == lit then return end
	e.drops, e.dropLit = shown, lit
	Trim(e)
end

local function Bar(e)
	if e.bar then return end
	local bar = CreateFrame("StatusBar", nil, e)
	bar:SetFrameLevel(e:GetFrameLevel() + 1)
	bar:SetPoint("TOPLEFT", e.cell, "TOPRIGHT", K.SEAM, 0)
	bar:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 0, 0)
	Skin.HatchBar(bar)
	local trough = bar:CreateTexture(nil, "BACKGROUND")
	trough:SetAllPoints()
	Skin.Hatch(trough)
	housed[trough] = "trough"
	Wear(trough, "trough")
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	e.bar = bar
	e.label:SetPoint("LEFT", bar, "LEFT", 4, 0)
end

function K.Entry(parent, inset)
	local e = CreateFrame("Frame", nil, parent)
	e:SetSize(1, 1)
	-- The icon's square over the plate and the bar; its words over all.
	local cell = CreateFrame("Frame", nil, e)
	cell:SetFrameLevel(e:GetFrameLevel() + 2)
	cell:SetSize(1, 1)
	local picture = cell:CreateTexture(nil, "ARTWORK")
	if not inset then picture:SetTexCoord(unpack(UI.ICON_TRIM)) end
	e.cell, e.picture, e.inset = cell, picture, inset
	e.slot = Slot.New(cell, { icon = picture, size = 1, hover = false })
	local over = CreateFrame("Frame", nil, e)
	over:SetAllPoints()
	over:SetFrameLevel(e:GetFrameLevel() + 4)
	e.over = over
	e.count = cell:CreateFontString(nil, "OVERLAY")
	e.label = Label(over, 11, true)
	e.label:SetJustifyH("LEFT")
	e.label:SetWordWrap(false)
	e.note = Label(over, 12)
	return e
end

function K.Shape(e, shape)
	if e.shape == shape then return end
	e.shape = shape
	local size = shape.size
	if shape.kind == "pill" then Plate(e) end
	if shape.kind == "bar" then Bar(e) end
	e.cell:SetSize(size, size)
	e.picture:ClearAllPoints()
	local inset = (e.inset or 0) * size
	e.picture:SetPoint("TOPLEFT", inset, -inset)
	e.picture:SetPoint("BOTTOMRIGHT", -inset, inset)
	e.slot:Set({ icon = e.picture, size = size, hover = false })
	e.slot:Bare(shape.kind == "pill")   -- one edge to a pill: its own
	Trim(e)
	e.slot:Count(e.count)
	-- (A count sized for the icon's own size; a note as the shelf's own words are.)
	Lay(e)
end

function K.Say(e, name, note, timed, k)
	e.label:SetText(name or "")
	k = k or 1
	e.label:SetAlpha(k)
	e.note:SetAlpha(k)
	if e.said ~= note or e.timed ~= (timed or false) then
		e.said, e.timed = note, timed or false
		Lay(e)
	end
	if e.time then e.time:SetAlpha(k) end
end

-- What a menu opened from `frame` hangs from: a frame over it at the screen's own scale. A menu wears the scale of what
-- it hangs from (UI.Menu); the Size setting makes the row larger, never what opens from it.
function K.MenuAt(frame)
	local at = frame.menuAt
	if not at then
		at = CreateFrame("Frame", nil, frame)
		at:SetAllPoints()
		frame.menuAt = at
	end
	at:SetScale(UIParent:GetEffectiveScale() / frame:GetEffectiveScale())
	return at
end

function K.Run(e, value, color)
	if not e.bar then return end
	e.bar:SetValue(value or 0)
	local fill = e.bar:GetStatusBarTexture()
	if color then
		housed[fill] = nil
		fill:SetVertexColor(color[1], color[2], color[3], 1)
	elseif housed[fill] ~= "bar" then
		housed[fill] = "bar"
		Wear(fill, "bar")
	end
end

-- What each container was told. The game tells nobody where an icon stands or which aura it shows, but it
-- places them by rules that can be followed (Caster.lua), given what is kept here:
--   plan = { parent, flow, at = { frame, corner, x, y }, scale, unit, on,
--            groups = { { key, filter, options, filters, hit, on }, ... },
--            coating = { order = { slot, ... }, on = { [slot] = bool }, hit, layout } }
local plans = {}

function K.Plans()
	return plans
end

-- Every button a container hands us, whatever recipe dresses it, is said to take no script of ours: the game shows
-- and hides it with a value kept from us, and a script on it makes that refused (Shy.Scriptless). Said here, the
-- one door every recipe passes through.
-- (Weak both ways: the wrapper holds its recipe, and the game's Lua keeps a weak key its own value holds. A container
-- holds the wrapper while it is wanted.)
local handed = setmetatable({}, { __mode = "kv" })   -- a recipe -> the same, saying so first
local function Handed(make)
	local wrapped = handed[make]
	if wrapped then return wrapped end
	wrapped = function(button)
		Shy.Scriptless(button)
		return make(button)
	end
	handed[make], handed[wrapped] = wrapped, wrapped
	return wrapped
end

-- A container on `parent`, not yet watching anyone.
-- flow: { point (where the first icon stands), across, up ("Left" | "Right", "Up" | "Down"), line (a row's width) }
function K.Container(parent, flow)
	local c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
	c:SetFlowLayoutAnchorPoint(flow.point)
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[flow.across], AnchorUtil.FlowDirection[flow.up])
	if flow.line then c:SetFlowLayoutMaximumLineSize(flow.line) end
	c:SetEnabled(false)
	c:Hide()
	plans[c] = { parent = parent, flow = flow, scale = 1, groups = {}, coating = { order = {}, on = {} } }
	return c
end

-- The container's first icon stands at `corner` of `frame`, moved by x, y. The point is its flow's.
function K.Place(c, frame, corner, x, y)
	c:ClearAllPoints()
	c:SetPoint(plans[c].flow.point, frame, corner, x or 0, y or 0)
	plans[c].at = { frame = frame, corner = corner, x = x or 0, y = y or 0 }
end

-- The flow turned: the first icon at `point`, the rows running `across` ("Left" | "Right"). Place it again after.
function K.Flow(c, point, across)
	local flow = plans[c].flow
	if flow.point == point and flow.across == across then return end
	flow.point, flow.across = point, across
	c:SetFlowLayoutAnchorPoint(point)
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[across], AnchorUtil.FlowDirection[flow.up])
end

-- A row's longest line, told again (its frame's width changed, or what stands at its end).
function K.Line(c, line)
	local flow = plans[c].flow
	if flow.line == line then return end
	c:SetFlowLayoutMaximumLineSize(line)
	flow.line = line
end

function K.Scale(c, scale)
	if plans[c].scale == scale and plans[c].scaled then return end
	c:SetScale(scale)
	plans[c].scale, plans[c].scaled = scale, true
end

local function GroupOf(c, key)
	for _, group in ipairs(plans[c].groups) do
		if group.key == key then return group end
	end
end

-- `options`: Kit.Group's or Kit.BarGroup's.
function K.AddGroup(c, key, filter, options)
	options.initializeFrame = Handed(options.initializeFrame)
	c:AddAuraGroup(key, filter, options)
	table.insert(plans[c].groups, { key = key, filter = filter, options = options, filters = options.candidateFilters,
		hit = hits[options], on = true })
end

-- (A container never watched yet shows nothing to keep as it is: it is told without a hush. A row made after the
-- rest, as its frame first needs it, stills nobody's arrivals.)
function K.Filters(c, key, filters)
	if plans[c].on ~= nil then K.Hush() end   -- new filters rebuild the container: what shows stays as it is
	c:SetAuraGroupCandidateFilters(key, filters)
	GroupOf(c, key).filters = filters
end

-- How many icons a group shows at most, told again. The game hands its icons out afresh: hushed, as for filters.
function K.Most(c, key, most)
	local group = GroupOf(c, key)
	if group.options.maxFrameCount == most then return end
	if plans[c].on ~= nil then K.Hush() end
	c:SetAuraGroupMaxFrameCount(key, most)
	group.options.maxFrameCount = most
end

-- A slot: one aura in one place of its own (the first the filter and `filters` let through), where a group is a
-- row of them. The game makes its button at once and hands it to `make` (a Kit.Maker's function, or one that
-- calls it and places the button: a slot's button stands where it is put, the container lays out none of them).
-- Returns the button.
function K.AddSlot(c, key, filter, make, filters)
	local button = c:AddAuraSlot(key, filter, { initializeFrame = Handed(make), candidateFilters = filters })
	local plan = plans[c]
	plan.slots = plan.slots or {}
	plan.slots[key] = { filter = filter, filters = filters, button = button }
	return button
end

-- The game rebuilds the whole container on every SetAuraGroupEnabled and SetItemEnchantmentEnabled, changed or
-- not, showing every icon again: told only when it changes.
function K.Enable(c, key, on)
	local group = GroupOf(c, key)
	if group.on == on then return end
	c:SetAuraGroupEnabled(key, on)
	group.on = on
end

-- A weapon's coating. `maker`: Kit.Maker's or Kit.BarMaker's function; `hit`: { width, height } of its button.
function K.AddCoating(c, slot, maker, hit)
	c:AddItemEnchantment(slot, { initializeFrame = Handed(maker) })
	local coating = plans[c].coating
	table.insert(coating.order, slot)
	coating.on[slot], coating.hit = true, hit
end

function K.CoatingLayout(c, layout)
	c:SetItemEnchantmentLayout(layout)
	plans[c].coating.layout = layout
end

function K.EnableCoating(c, slot, on)
	local coating = plans[c].coating
	if coating.on[slot] == on then return end
	c:SetItemEnchantmentEnabled(slot, on)
	coating.on[slot] = on
end

-- Starts or stops a container watching `unit`.
function K.Watch(c, unit, on)
	plans[c].unit, plans[c].on = unit, on and true or false
	if on then
		c:SetUnit(unit)
		c:SetEnabled(true)
		c:Show()
	else
		c:SetEnabled(false)
		c:Hide()
	end
end

-- A length in whole screen pixels where `frame` stands (the nearest); as it is where the screen can't be read.
function K.Whole(frame, length)
	return Shy.UI.Px(length, Shy.UI.Per(frame))
end

-- Buffs learned by spell while auras can be read: the ones that never run out. The game has no filter for
-- them, but it filters by spell.

local Learn = {}
ns.Learn = Learn

Learn.SHORT = 60   -- a buff lasting no longer stands on your frame too, where you watch in a fight

local function Read()
	if not ns.Free() then return end
	local known = ns.T.db.known
	local changed = false
	for i = 1, 255 do
		local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
		if not aura then break end
		local id, duration = aura.spellId, aura.duration
		if not issecretvalue(id) and not issecretvalue(duration) and id and duration == 0 and not known.forever[id] then
			known.forever[id] = true
			changed = true
		end
	end
	if changed then Shy:Fire("SHY_BUFFS_KNOWN") end
end

function Learn.Start()
	local pending
	local function Due()
		pending = nil
		Read()
	end
	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_AURA", "player")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:SetScript("OnEvent", function()
		if pending then return end
		pending = true
		C_Timer.After(0.2, Due)
	end)
	Read()
end
