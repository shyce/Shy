-- What an icon is made of, and rows of them (ns.Kit), plus the buffs that never expire (ns.Learn).
-- The game creates a container's buttons ten at a time, sometimes in combat, and calls Kit.Maker's function on each.
-- Everything a button needs is set up there, because afterwards it can't be touched while auras are secret.

local ADDON, ns = ...
local UI, Skin, Theme, Slot = Shy.UI, Shy.Skin, Shy.Theme, Shy.Slot

local K = {}
ns.Kit = K

local TIME_UNDER = 13   -- space under an icon for its timer
local SOON = 30         -- seconds left when a timer turns gold
K.TIME_UNDER = TIME_UNDER

local INK = UI.colors.worldInk

-- Debuff type -> border color, in the form the game wants: keys are dispel names, "None" for the rest.
local harm
local function Harm()
	if not harm then
		harm = {}
		for kind, c in pairs(Theme.HARM) do harm[kind] = CreateColor(c[1], c[2], c[3]) end
	end
	return harm
end

-- In the last BEAT seconds the gold pulses: full on each second, FAINT on each half.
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

-- `words`: the name font. Otherwise the number font, for timers and counts.
local function Label(parent, size, words)
	return UI.Words(parent, (words and UI.NameFont or UI.NumberFont)(size, "OUTLINE"), INK, { world = true, justify = "CENTER" })
end

-- Inside the border's inner edge, at the size its widest text fits, capped at `most` (Shy.Slot's rule).
local function Number(parent, to, point, size, widest, most)
	local face = Slot.Face(size)
	local per = Shy.Per(UIParent)
	local text = Slot.NumberSize(size - 2 * face, widest, most, per)
	local fs = Label(parent, text)
	Slot.SeatNumber(fs, to, point, face + (per and 1 / per or 1), text)
	return fs
end

-- A timer on a frame's row fits the icon's full width, not inside its border: on a small icon that's too little
-- room. Minutes may reach into the gap, never into the next icon. Capped at T.db.frameText. Kept for K.Numbers.
local inTimes = setmetatable({}, { __mode = "k" })   -- font string -> { cell, size, gap }
function K.InTime(fs, cell, size, gap)
	local per = Shy.Per(UIParent)
	local px = per and 1 / per or 1
	local most = ns.T.db.frameText or 11
	local text = math.min(Slot.NumberSize(size, "90s", most, per), Slot.NumberSize(size + gap - px, Slot.WIDEST.time, most, per))
	fs:SetFontObject(UI.NumberFont(text, "OUTLINE"))
	UI.Ink(fs, INK)   -- SetFontObject also sets the color
	Slot.SeatNumber(fs, cell, "BOTTOM", px, text, nil, Slot.Face(size) * 0.5 + px)
	local was = inTimes[fs]
	if was then
		was[1], was[2], was[3] = cell, size, gap
	else
		inTimes[fs] = { cell, size, gap }
	end
end

-- Refits every timer on a frame's row. They sit on the game's buttons, so out of combat only (the caller waits).
function K.Numbers()
	for fs, at in pairs(inTimes) do K.InTime(fs, at[1], at[2], at[3]) end
end

-- Raises a timer beside an icon so the middle of its digits lines up with the icon's middle.
local function Level(fs)
	local file, size = fs:GetFont()
	if type(file) ~= "string" or issecretvalue(file) or type(size) ~= "number" then return 0 end
	local _, _, y = Slot.NumberSeat("CENTER", 0, size, file)
	return y
end

-- Things on an icon are colored directly, not through the theme. The theme reads a region's color back on a
-- change, which fails in combat on a button's regions.
local housed = setmetatable({}, { __mode = "k" })   -- texture -> its piece (Wear)

-- Read once per pass over the icons (Paint).
local paint = { ring = { color = {} } }
local function Paint()
	local p = paint
	-- Matches ShyFrames' risers (UI.PieceTone).
	p.er, p.eg, p.eb = UI.PieceTone.edge()()
	local c = p.ring.color
	c[1], c[2], c[3] = Theme.Accent()
end

-- Crops the border baked into an icon, unless its slot has no frame to replace it. aura: it's in an `aura` slot.
function K.Crop(icon, aura)
	if aura and Slot.AuraFrameless() then
		icon:SetTexCoord(0, 1, 0, 1)
	else
		icon:SetTexCoord(unpack(UI.ICON_TRIM))
	end
end

-- `painted`: Paint was already read for this pass.
local function Wear(texture, piece, painted)
	local p = paint
	if not painted and (piece == "edge" or piece == "bezel" or piece == "drain") then Paint() end
	if piece == "edge" then
		texture:SetVertexColor(p.er, p.eg, p.eb)
	elseif piece == "bar" then
		local c = UI.colors.fill
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "still" then
		local c = UI.colors.fill
		texture:SetVertexColor(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 1)
	elseif piece == "steel" then
		local c = Skin.colors.on
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "pill" then
		-- A pill's plate overlaps nothing, so it uses the theme's ground color.
		texture:SetVertexColor(UI.GroundColor())
	elseif piece == "bezel" then
		Slot.Ring(texture, p.ring)
	elseif piece == "drain" then
		local c = p.ring.color
		texture:SetVertexColor(c[1], c[2], c[3], 1)
	elseif piece == "trough" then
		-- A deep shade of your color, so an empty bar still matches the rest.
		local c, k = UI.colors.fill, K.TROUGH.deep
		texture:SetVertexColor(c[1] * k, c[2] * k, c[3] * k, K.TROUGH.alpha)
	elseif piece == "icon" then
		K.Crop(texture, true)
	end
end

-- Entries with a plate, and what colors their edge and tab (K.Mark).
local trimmed = setmetatable({}, { __mode = "k" })
local Trim

-- Recolors what's on the icons, and crops them again.
local function Rehouse()
	Paint()
	for texture, piece in pairs(housed) do Wear(texture, piece, true) end
	for e in pairs(trimmed) do Trim(e) end
end
local function Recrop()
	for texture, piece in pairs(housed) do
		if piece == "icon" then K.Crop(texture, true) end
	end
end
-- WhenFree waits for the end of combat. A theme change can send both events, and colors only depend on the first.
Shy:On("SHY_THEME", function() ns.WhenFree("housing", Rehouse) end)
Shy:On("SHY_SLOT_STYLE", function() ns.WhenFree("housing crop", Recrop) end)

local SOLID = "Interface\\Buttons\\WHITE8X8"
K.DRAIN = 4                          -- space a drain line takes under an icon: its gap and the line
local ARRIVE_TIME = 0.3   -- how long a new icon takes to fade in
local SWEEP_W, SWEEP_TIME, SWEEP_DELAY = 22, 0.5, 0.12   -- the light sweep across a new icon
local GOLDEN = {}   -- the timer's gold binding when nearly out (made on first use, once the theme is ready)

local function Timed(label)
	label:SetWordWrap(false)
	if not GOLDEN.textColor then
		GOLDEN.textColor = { curve = Soon(), property = Enum.DurationTextBindingProperty.RemainingDuration }
		GOLDEN.textFormatter = UI.AuraTime()
	end
	return GOLDEN
end

-- Never your color, so you can tell a debuff's type at a glance.
local function Kind(button, texture)
	button:AddDispelTypeTexture(texture, {
		style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
		showWithoutDispelType = true,
		customDispelColorMap = Harm(),
	})
end

-- A thin line that drains with the time, in your color or a debuff's type color. `cell`: a pill's icon, underlining
-- the timer beside it. `foot`: in the bottom of a housing `foot` high, always your color, marking yours on a frame.
local function Drain(button, cell, debuff, foot)
	local bar = CreateFrame("StatusBar", nil, button)
	Shy.Scriptless(bar)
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
	bar:SetReverseFill(not foot)   -- the shelf's drains away from the minimap, a row's toward its start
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

K.PILL_PAD = 2   -- padding around the icon inside a pill

-- A debuff's edge uses its type's color, a weapon enchant's your color. The icon inside has no border.
-- The plate is a separate frame under the icon, because the game won't draw a texture made on its button.
local function Pill(button, debuff, steel)
	local plate = CreateFrame("Frame", nil, button)
	Shy.Scriptless(plate)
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

-- Every arrival animation made, so they can be muted: { fade, sheen }.
local arrivals = {}

-- The game plays both when the aura first shows, before it lays out the row. Never move the button itself, or its
-- text flies from the old slot to the new one while the container repositions it.
local function Arrive(button, cell)
	local motion = CreateFrame("Frame", nil, button)
	Shy.Scriptless(motion)
	local appear = motion:CreateAnimationGroup()
	local fade = appear:CreateAnimation("Alpha")
	fade:SetTarget(button)
	fade:SetFromAlpha(0)
	fade:SetToAlpha(1)
	fade:SetDuration(ARRIVE_TIME)
	button:AddAuraShownAnimation(appear)
	local clip = CreateFrame("Frame", nil, button)
	Shy.Scriptless(clip)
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
	arrivals[#arrivals + 1] = { fade = fade, sheen = sheen }
end

-- The game reshows every icon when it rebuilds a container: on your UNIT_FLAGS and UNIT_FACTION (watched for any
-- group filtered by spell) and when a group's filters change. That replays each arrival, so around those rebuilds
-- arrivals are muted and restored a moment later. Only changed while auras are readable.
local HUSH = 0.6
local hushed, hushes = false, 0
local function Voice(on)
	for _, a in ipairs(arrivals) do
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

function K.ArriveFrom() end

-- When combat ends, flags and regen clear while auras are still secret, so we mute again as restrictions lift.
local rebuilds = CreateFrame("Frame")
rebuilds:RegisterUnitEvent("UNIT_FLAGS", "player")
rebuilds:RegisterUnitEvent("UNIT_FACTION", "player")
rebuilds:RegisterEvent("PLAYER_REGEN_ENABLED")
rebuilds:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
rebuilds:SetScript("OnEvent", function() K.Hush() end)

-- A button belongs to the game: it runs none of our scripts, and lines can't be added to its tooltip (see K.Tip).
-- spec:
--   size      the icon, square
--   time      "in" (over the icon's bottom), "foot" (in the icon's bottom on a fade), "under" (below it),
--             "beside" (right of a pill's icon) or nil. All but "in" turn gold when nearly out
--   drain     a thin draining line in your color under the icon (under the timer, if "under")
--   pill      a pill this wide: a plate, the icon on the left, its bottom draining
--   watch     a bezel border, its band lit in your color for the time left
--   plain     no shade over the icon
--   arrive    fades in with a light sweep
--   shelf     the shelf row it sits in ("buffs", "harm"), so it arrives from that row's start (K.ArriveFrom)
--   harm      a debuff: its border takes its type's color
--   cancel    right click removes it
--   steel     a custom border color
--   aura      uses the look's `auraSlot` finish, which may have no frame
--   mine      a thin line in your color under it (`foot` high), draining with the time
--   through   a mark inside a clickable frame. It ignores the mouse and has no tooltip
function K.Maker(spec)
	local size = spec.size
	return function(button)
		Shy.Scriptless(button)
		local pad = spec.pill and K.PILL_PAD or 0
		button:SetSize(spec.pill or size, size + 2 * pad)
		if spec.pill then Pill(button, spec.harm, spec.steel) end
		local cell = button
		if spec.pill then
			cell = CreateFrame("Frame", nil, button)
			Shy.Scriptless(cell)
			cell:SetSize(size, size)
			cell:SetPoint("LEFT", button, "LEFT", pad, 0)
			cell:SetFrameLevel(button:GetFrameLevel() + 1)
		end
		local icon = cell:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(unpack(UI.ICON_TRIM))   -- crops the border baked into the icon
		if spec.aura then
			housed[icon] = "icon"
			Wear(icon, "icon")
		end
		local slot = Slot.New(button, { to = spec.pill and cell or nil, icon = icon, size = size, color = spec.steel, aura = spec.aura })
		if spec.pill then slot:Bare(true) end   -- only the pill's plate has an edge
		local cooldown
		if not spec.plain then
			cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
			Shy.Scriptless(cooldown)
			cooldown:SetAllPoints(icon)
			cooldown:SetDrawBling(false)
			cooldown:SetDrawEdge(false)
			cooldown:SetHideCountdownNumbers(true)   -- we draw the timer
			if spec.watch then
				-- A debuff's band is in the text color: its border shows its type, and a swipe can't recolor it.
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
		Shy.Scriptless(over)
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
			-- Centered beside the icon by the digits' actual ink, so a timer is never cut off.
			local time = Label(over, 12)
			time:SetPoint("CENTER", button, "RIGHT", -(spec.pill - size - pad) / 2, Level(time))
			button:SetDurationText(time, Timed(time))
		elseif spec.time == "foot" then
			local fade = over:CreateTexture(nil, "BACKGROUND")
			fade:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT")
			fade:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT")
			fade:SetHeight(size * 0.52)
			fade:SetColorTexture(1, 1, 1)
			Shy.Gradient(fade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
			local time = Number(over, icon, "BOTTOM", size, Slot.WIDEST.time, math.max(10, math.floor(size * 0.42 + 0.5)))
			button:SetDurationText(time, Timed(time))
		elseif spec.time == "in" then
			-- So a timer over a bright icon still reads.
			local fade = over:CreateTexture(nil, "BACKGROUND")
			fade:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT")
			fade:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT")
			fade:SetHeight(size * 0.44)
			fade:SetColorTexture(1, 1, 1)
			Shy.Gradient(fade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
			local time = Label(over, 10)
			K.InTime(time, cell, size, spec.gap or 2)
			button:SetDurationText(time, Timed(time))   -- "19m", not the game's "19 m"
		end
		local count = Number(over, cell, "TOPRIGHT", size, Slot.WIDEST.stack, Slot.CountSize(size))
		button:SetApplicationCount(count)
		if spec.arrive then Arrive(button, cell, spec.shelf) end

		-- A pill's edge already has the type's color.
		if spec.harm and not spec.pill then
			local mark = over:CreateTexture(nil, "ARTWORK")
			Slot.Follow(mark, "mark", cell)
			Kind(button, mark)
		end
		if spec.cancel then button:SetCancelAuraButtons("RightButtonUp") end
		if spec.through then
			-- Requested, not relied on. Where the game refuses, the mark keeps its tooltip and a few units of the frame.
			if not pcall(button.EnableMouse, button, false) then K.leaky = true end
		else
			K.Tip(button, "ANCHOR_BOTTOMLEFT")
		end
	end
end

-- For recipes that add another piece to a button.
K.Kind = Kind

-- An icon's built-in tooltip is a forbidden frame: lines can't be added to it and it can't be hooked. Out of combat,
-- Caster.lua shows GameTooltip instead and the built-in one is left unanchored, so it never draws.
-- In combat its anchor is restored (K.Tips). A container whose icons Caster.lua can't read keeps the built-in tooltip
-- out of combat too (K.Native).
local plans = {}       -- container -> its plan, described above K.Plans
local tips = {}        -- button -> its built-in tooltip's anchor point
local homes = {}       -- button -> its container, for the buttons of aura groups and weapon enchants
local owning = false   -- whether GameTooltip is used, so the built-in tooltips have no anchor
local whole = true     -- whether every icon gave up its anchor last time (none refused)

-- The anchor point a button's built-in tooltip should have now.
local function TipAnchor(button)
	local home = homes[button]
	if owning and not (home and plans[home].native) then return "ANCHOR_NONE" end
	return tips[button]
end

function K.Tip(button, anchor)
	tips[button] = anchor
	button:SetTooltipAnchorPoint(TipAnchor(button))
end

-- Turns the icons' built-in tooltip off (true) or on (false). Returns how many icons couldn't be changed.
function K.Tips(own)
	owning = own and true or false
	local refused = 0
	for button in pairs(tips) do
		-- The game's buttons are locked while auras are secret, so don't even ask then.
		if Shy.Sealed(button) or not pcall(button.SetTooltipAnchorPoint, button, TipAnchor(button)) then
			refused = refused + 1
		end
	end
	whole = refused == 0
	return refused
end

-- Sets whether a container's icons keep their built-in tooltip while GameTooltip replaces the others'. Only out of
-- combat. Returns true if that changed.
function K.Native(c, native)
	local plan = plans[c]
	if (plan.native or false) == native then return false end
	plan.native = native
	for button, home in pairs(homes) do
		if home == c and tips[button] and not Shy.Sealed(button) then
			pcall(button.SetTooltipAnchorPoint, button, TipAnchor(button))
		end
	end
	return true
end

function K.Owning()
	return owning
end

-- Whether every icon's built-in tooltip is off, so GameTooltip can replace it. `whole` is false when an icon refused,
-- and K.leaky is true when one kept the mouse instead of letting it through.
function K.Hidden()
	if not owning or not whole or K.leaky then return false end
	for _, plan in pairs(plans) do
		if plan.on and plan.native then return false end
	end
	return true
end

local hits = setmetatable({}, { __mode = "k" })   -- a group's options -> { width, height } of its hover area

-- Options for AddAuraGroup. spec is Kit.Maker's, plus:
--   most      max icons (nil: unlimited)
--   filters   candidate filters
--   sort      an AuraContainerSortMethod
--   gap       between two icons, and to the group before it
--   after     gap to the group before instead (0: one continuous spacing through both)
--   line      gap to the row before; newLine starts a new row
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

-- A bar: icon at the left, name along the bar, timer at the right. The game fills all of it.
-- spec:
--   width     the bar's width. height (default K.BAR) is its height and the icon's size
--   time      true: the bar and a timer drain. Otherwise the bar stays full
--   cancel    right click removes it
--   steel     a custom border and fill color
--   harm      a debuff: its fill and icon border use its type's color
--   arrive    fades in with a light sweep across its icon
--   shelf     the shelf row it sits in, so it arrives from that row's start (K.ArriveFrom)
K.BAR = 18
K.SEAM = 2                               -- gap between a bar's icon and the bar
K.TROUGH = { deep = 0.24, alpha = 0.9 }  -- a trough: how much of your color, and how opaque

function K.BarMaker(spec)
	local height = spec.height or K.BAR
	return function(button)
		Shy.Scriptless(button)
		button:SetSize(spec.width, height)
		local cell = CreateFrame("Frame", nil, button)
		Shy.Scriptless(cell)
		cell:SetSize(height, height)
		cell:SetPoint("LEFT", button, "LEFT", 0, 0)
		local icon = cell:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(unpack(UI.ICON_TRIM))
		Slot.New(button, { to = cell, icon = icon, size = height, color = spec.steel })
		button:SetIcon(icon)
		local bar = CreateFrame("StatusBar", nil, button)
		Shy.Scriptless(bar)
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
			-- A debuff drains in its type's color, so it never looks like one of your buffs.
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
		Shy.Scriptless(over)
		over:SetAllPoints()
		over:SetFrameLevel(bar:GetFrameLevel() + 1)
		local time
		if spec.time then
			time = Label(over, 11)
			time:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
			button:SetDurationText(time, Timed(time))
		end
		local name = Label(over, 11, true)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(false)
		name:SetPoint("LEFT", bar, "LEFT", 4, 0)
		if time then name:SetPoint("RIGHT", time, "LEFT", -4, 0) else name:SetPoint("RIGHT", bar, "RIGHT", -4, 0) end
		button:SetSpellName(name)
		local count = Number(over, cell, "BOTTOMRIGHT", height, Slot.WIDEST.stack, Slot.CountSize(height))
		button:SetApplicationCount(count)
		if spec.harm then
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

-- Bars for AddAuraGroup, one per line. spec is Kit.BarMaker's, plus most, filters, sort, gap, line and newLine.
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

-- An icon past the buffs (missing, give, offer), in the shelf's style: an icon, an icon on a pill plate, or a bar.
-- It's an addon frame and not an aura button, so it can change any time out of combat.
--   local e = K.Entry(parent, inset)   -- inset: picture inset by that share of the icon (a glyph)
--   K.Shape(e, shape)                  -- the shelf's shape (Shelf.Shape). Call again when the look changes
--   K.Say(e, name, note, timed, k)     -- its name (e.label) and a count or timer. k: text brightness, 0 to 1
--   K.Run(e, value, color)             -- a bar's fill, 0 to 1, in `color` (default yours). nil: an empty trough
--   K.Mark(e, r, g, b) / K.Mark(e)     -- a meaning color, or none: the slot's border, a pill's edge
--   K.Drop(e, shown, lit)              -- a click opens a list: the slot's tab. lit: it's open
--   e.cell                             -- the icon's square, with e.picture and e.slot
--   e.width, e.height                  -- the space it takes, as shaped

-- Centered in the icon's bottom on a fade, like the shelf's buffs.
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
		UI.Ink(e.time, INK)   -- SetFontObject also sets the color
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
		-- Centered beside the icon by the digits' ink, like a pill's timer.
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

-- A pill's icon has no border, so its slot shows no color and no tab. The plate's edge and bottom carry them.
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
	e.slot:Bare(shape.kind == "pill")   -- only the pill's plate has an edge
	Trim(e)
	e.slot:Count(e.count)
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

-- A frame over `frame` at UIParent's scale. A menu takes its anchor's scale (UI.Menu), and the Size setting
-- should make the row bigger, not the menu.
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

-- The settings each container was given. The game never says where an icon sits or which aura it shows, but it places
-- them by rules, so Caster.lua works both out from these:
--   plan = { parent, flow, at = { frame, corner, x, y }, scale, unit, on,
--            groups = { { key, filter, options, filters, hit, on }, ... },
--            coating = { order = { slot, ... }, on = { [slot] = bool }, hit, layout }, made, native }
-- `made` counts changes to a plan's icons, so a cached read stays valid until it changes. `native`: see K.Native.
local function Remade(c)
	local plan = plans[c]
	plan.made = plan.made + 1
end

function K.Plans()
	return plans
end

-- Every button a container hands us is flagged as taking none of our scripts. The game shows and hides it based on
-- a secret value, and a script on it makes that fail (Shy.Scriptless). Every recipe passes through here.
-- Weak both ways: the wrapper holds its recipe, and the game's Lua keeps a weak key alive through its value.
local handed = setmetatable({}, { __mode = "kv" })   -- recipe -> wrapped recipe that flags the button first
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

-- Wraps a recipe so that every button it gets is listed as one of `c`'s. The game makes more buttons when it needs them.
local function Housed(c, make)
	return function(button)
		homes[button] = c
		return make(button)
	end
end

-- A new container, hidden and off until K.Watch gives it a unit.
-- flow: { point (where the first icon sits), across, up ("Left" | "Right", "Up" | "Down"), line (a row's width) }
function K.Container(parent, flow)
	local c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
	Shy.Scriptless(c)
	c:SetFlowLayoutAnchorPoint(flow.point)
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[flow.across], AnchorUtil.FlowDirection[flow.up])
	if flow.line then c:SetFlowLayoutMaximumLineSize(flow.line) end
	c:SetEnabled(false)
	c:Hide()
	plans[c] = { parent = parent, flow = flow, scale = 1, groups = {}, coating = { order = {}, on = {} }, made = 0 }
	return c
end

-- The first icon sits at `corner` of `frame`, offset by x, y.
function K.Place(c, frame, corner, x, y)
	c:ClearAllPoints()
	c:SetPoint(plans[c].flow.point, frame, corner, x or 0, y or 0)
	plans[c].at = { frame = frame, corner = corner, x = x or 0, y = y or 0 }
end

-- The first icon at `point`, rows running `across` ("Left" | "Right") and wrapping `up` ("Down" | "Up"). Call Place
-- again after.
function K.Flow(c, point, across, up)
	local flow = plans[c].flow
	up = up or flow.up
	if flow.point == point and flow.across == across and flow.up == up then return end
	flow.point, flow.across, flow.up = point, across, up
	Remade(c)
	c:SetFlowLayoutAnchorPoint(point)
	c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection[across], AnchorUtil.FlowDirection[up])
end

-- Updates a row's max line length.
function K.Line(c, line)
	local flow = plans[c].flow
	if flow.line == line then return end
	c:SetFlowLayoutMaximumLineSize(line)
	flow.line = line
	Remade(c)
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
	-- The game copies the options, so they get the shared recipe back for the next container that uses them.
	local make = Handed(options.initializeFrame)
	options.initializeFrame = Housed(c, make)
	c:AddAuraGroup(key, filter, options)
	options.initializeFrame = make
	table.insert(plans[c].groups, { key = key, filter = filter, options = options, filters = options.candidateFilters,
		hit = hits[options], on = true })
	Remade(c)
end

-- A container that's never watched anything shows nothing worth keeping, so it's changed without muting.
function K.Filters(c, key, filters)
	if plans[c].on ~= nil then K.Hush() end   -- new filters rebuild the container, so keep what's showing as is
	c:SetAuraGroupCandidateFilters(key, filters)
	GroupOf(c, key).filters = filters
	Remade(c)
end

-- The game hands its icons out again, so this is muted like filters.
function K.Most(c, key, most)
	local group = GroupOf(c, key)
	if group.options.maxFrameCount == most then return end
	if plans[c].on ~= nil then K.Hush() end
	c:SetAuraGroupMaxFrameCount(key, most)
	group.options.maxFrameCount = most
	Remade(c)
end

-- One aura in a fixed spot (the first the filter and `filters` match). The game makes its button right away
-- and passes it to `make`, which must place it, since the container doesn't lay out slots. Returns the button.
function K.AddSlot(c, key, filter, make, filters)
	local button = c:AddAuraSlot(key, filter, { initializeFrame = Handed(make), candidateFilters = filters })
	local plan = plans[c]
	plan.slots = plan.slots or {}
	plan.slots[key] = { filter = filter, filters = filters, button = button }
	return button
end

-- The game rebuilds the whole container and reshows every icon on every SetAuraGroupEnabled and
-- SetItemEnchantmentEnabled, changed or not. So only call them when something changed.
function K.Enable(c, key, on)
	local group = GroupOf(c, key)
	if group.on == on then return end
	c:SetAuraGroupEnabled(key, on)
	group.on = on
	Remade(c)
end

-- A weapon enchant. `maker`: Kit.Maker's or Kit.BarMaker's function. `hit`: { width, height } of its button.
function K.AddCoating(c, slot, maker, hit)
	c:AddItemEnchantment(slot, { initializeFrame = Housed(c, Handed(maker)) })
	local coating = plans[c].coating
	table.insert(coating.order, slot)
	coating.on[slot], coating.hit = true, hit
	Remade(c)
end

function K.CoatingLayout(c, layout)
	c:SetItemEnchantmentLayout(layout)
	plans[c].coating.layout = layout
	Remade(c)
end

function K.EnableCoating(c, slot, on)
	local coating = plans[c].coating
	if coating.on[slot] == on then return end
	c:SetItemEnchantmentEnabled(slot, on)
	coating.on[slot] = on
	Remade(c)
end

function K.Watch(c, unit, on)
	plans[c].unit, plans[c].on = unit, on and true or false
	Remade(c)
	if on then
		c:SetUnit(unit)
		c:SetEnabled(true)
		c:Show()
	else
		c:SetEnabled(false)
		c:Hide()
	end
end

-- A length snapped to whole screen pixels where `frame` sits. Unchanged where the screen can't be read.
function K.Whole(frame, length)
	return Shy.UI.Px(length, Shy.UI.Per(frame))
end

-- Buffs that never expire, learned by spell while auras are readable. The game has no filter for them, but it can
-- filter by spell.

local Learn = {}
ns.Learn = Learn

Learn.SHORT = 60   -- buffs this short or shorter also show on your frame, where you watch in combat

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
