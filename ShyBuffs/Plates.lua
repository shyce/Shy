-- Buffs and debuffs on ShyFrames' unit frames, over each frame's top edge.
--
--   you         your debuffs, then your short buffs (a heal over time, a shield)
--   target      its buffs (half a row at most), then every debuff on it, yours first
--   party       debuffs on the cell, then its buffs, up to the reminders at the cell's other end
--   focus       the target's row again, smaller and on one line
--
-- Each row is set in T.db.rows and passed to the game's container as groups and filters, so it holds in combat.
-- Filters can always match an aura type, yours or not, and a count. Matching by spell only works where the game
-- exposes spells: buffs on you and your group, debuffs on enemies.
--
-- Each row grows from the portrait end of its frame (ShyFrames' T:IconStart), in the space ShyFrames leaves above it
-- (T:Riser): two rows at most, one on a party cell. Each group's cap is the room the groups before it left (`caps`),
-- so nothing overflows. Each row is one container, a child of its secure button, so it shows, hides, scales and
-- fades with it.

local ADDON, ns = ...
local T, K, Learn = ns.T, ns.Kit, ns.Learn

local P = {}
ns.Plates = P

local GAP = 2
local MINE = 5             -- max of your own debuffs on your target
local SHORT = 5            -- max short buffs on your frame
local HARM_CELL = 3        -- max debuffs on a party cell
local LEVEL = 8            -- container frame level over the frame's art, marks and text (which sit at +7)
-- Icon size relative to the frames. Large takes the space of two rows and fills it with one.
local SIZES = { small = 0.8, normal = 1, large = 1.5 }
local MAGIC = { Magic = true }                                              -- a buff that can be dispelled
local TYPED = { Magic = true, Curse = true, Disease = true, Poison = true } -- a debuff someone can remove
local NONE = {}

local rows = {}          -- unit -> { button, room, list = { { c, rows, line(), caps(cols) }, ... } }
local bands = {}           -- unit -> our frame over the rows' area, since a container's size is hidden from us
local room = {}            -- unit -> what sits at the row's far end (the reminders' tray), by width
local frames               -- ShyFrames

local function Fit(line, size)
	return math.max(1, math.floor((line + GAP) / (size + GAP)))
end

-- The exact line length for `cols` icons, so the next one wraps.
local function Long(cols, size)
	return cols * (size + GAP) - GAP
end

local function Room(r, lift, lines)
	return lift + r.foot + lines * r.size + (lines - 1) * GAP + r.pad
end

-- A container on `button`, flowing from its `side` top corner (Seat places it).
local function Stand(button, side, line)
	local right = side == "RIGHT"
	local c = K.Container(button, { point = right and "BOTTOMRIGHT" or "BOTTOMLEFT", across = right and "Left" or "Right", up = "Up", line = line })
	c:SetFrameLevel(button:GetFrameLevel() + LEVEL)
	return c
end

-- One group of a row. Its cap keeps it inside the row's space when it wraps.
local function Group(r, spec)
	spec.size, spec.gap, spec.after, spec.line = r.size, GAP, 0, GAP
	return K.Group(spec)
end

-- Where a frame's row starts: the side it grows from, how far in, how far down the housing sits, and the room to keep
-- at the other end (ShyFrames' T:IconStart). Falls back to the left, the frame's ends and no drop when it can't tell.
local function Start(kind, r)
	local side, past, drop, whole = "LEFT", 0, 0, false
	if frames.IconStart then side, past, drop, whole = frames:IconStart(kind) end
	local ends = whole and 0 or r.ends
	return side, past > 0 and past + GAP or ends, drop, ends
end

-- A row: its container, how many rows it may take, its line length (`line()`, from where it starts), and each
-- group's cap at so many icons per row (`caps(cols)`). It sits `lift` above the frame's line.
local function Row(button, r, kind, lift, lines, line, caps)
	local side, inset, drop, ends = Start(kind, r)
	local row = { rows = lines, line = line, caps = caps, side = side, inset = inset, ends = ends, rise = lift, lift = lift - drop,
		kind = kind, scale = 1, lines = lines, none = {}, told = {} }
	row.cols = Fit(line(row), r.size)
	row.c = Stand(button, side, Long(row.cols, r.size))
	return row
end

-- Places a row's icons `foot` above its frame's line, from its starting corner, on whole pixels. A scaled container's
-- offsets are in its scaled units.
local function Seat(button, r, row)
	local right = row.side == "RIGHT"
	local inset = K.Whole(button, row.inset) / row.scale
	local y = K.Whole(button, row.lift + r.foot)
	if row.base then row.step = K.Whole(button, row.lift + r.combo + r.foot) - y end
	K.Place(row.c, row.base or button, right and "TOPRIGHT" or "TOPLEFT", right and -inset or inset, y / row.scale)
end

-- The frame a target's row is anchored to when your class builds combo points: the unit frame's top edge, or
-- `row.step` above it while the combo point housing shows (Raise). The container is only touched out of combat, but
-- this is a plain frame that nothing protected is anchored to, so it can move in combat.
local function Base(button)
	local base = CreateFrame("Frame", nil, button)
	base:SetHeight(1)
	base:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
	base:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
	base.y = 0
	return base
end

-- How a kind of row is shaped (T.db.rows), and the size and line count that gives it.
local function Shape(kind)
	return T.db.rows[kind] or NONE
end

local function Sized(kind, lines)
	if kind == "focus" then return SIZES.small, 1 end
	local scale = SIZES[Shape(kind).size or "normal"] or 1
	return scale, scale > 1 and 1 or lines
end

local BUILD = {}

function BUILD.player(unit, button, r)
	-- Each fit refills the same table, since it's asked every time.
	local caps = {}
	local row = Row(button, r, "player", 0, r.lines, function(row) return button:GetWidth() - row.inset - r.ends end, function(cols)
		caps.harm, caps.short = cols, math.min(SHORT, (r.lines - 1) * cols)
		return caps
	end)
	local most = row.caps(row.cols)
	K.AddGroup(row.c, "harm", "HARMFUL", Group(r, { most = most.harm, time = "in", harm = true }))
	K.AddGroup(row.c, "short", "HELPFUL", Group(r, {
		most = most.short, time = "in", cancel = true,
		filters = { maxDuration = Learn.SHORT }, sort = AuraContainerSortMethod.ExpirationOnly,
	}))
	Seat(button, r, row)
	return { room = Room(r, 0, r.lines), list = { row } }
end

-- Your target's or focus's row. An unwanted group is switched off, never left with zero room.
local function Aimed(kind)
	return function(unit, button, r)
		local caps = {}
		local row = Row(button, r, kind, 0, r.lines, function(row) return button:GetWidth() - row.inset - r.ends end,
			function(cols, row)
				local shape = Shape(kind)
				local room = row.lines * cols
				local buffs = shape.buffs ~= "off" and math.floor(cols / 2) or 0
				local most = math.min(shape.most or room, room - buffs)
				local lead = shape.lead or "mine"
				local mine = lead == "only" and most or lead == "mine" and math.min(MINE, cols, most) or 0
				caps.buffs, caps.mine = buffs, mine
				caps.theirs, caps.all = lead == "mine" and most - mine or 0, lead == "all" and most or 0
				return caps
			end)
		local most = row.caps(row.cols, row)
		K.AddGroup(row.c, "buffs", "HELPFUL", Group(r, { most = math.max(1, most.buffs) }))
		K.AddGroup(row.c, "mine", "HARMFUL|PLAYER", Group(r, { most = math.max(1, most.mine), time = "in", harm = true, mine = true }))
		K.AddGroup(row.c, "theirs", "HARMFUL|!PLAYER", Group(r, { most = math.max(1, most.theirs), time = "in", harm = true }))
		-- "All in order" is a separate group, built the first time it's needed (Dress).
		if kind == "target" and r.stacked then row.base = Base(button) end
		Seat(button, r, row)
		return { room = Room(r, 0, r.lines), list = { row } }
	end
end
BUILD.target, BUILD.focus = Aimed("target"), Aimed("focus")

function BUILD.party(unit, button, r)
	local caps = {}
	local row = Row(button, r, "party", 0, 1, function(row)
		local far = room[unit] or 0
		return button:GetWidth() - row.inset - row.ends - (far > 0 and far + GAP or 0)
	end, function(cols)
		-- From three icons on, one place is for a buff.
		local harm = math.min(HARM_CELL, cols)
		if cols == HARM_CELL and Shape("party").buffs ~= false then harm = harm - 1 end
		caps.harm, caps.buffs = harm, cols - harm
		return caps
	end)
	local most = row.caps(row.cols)
	K.AddGroup(row.c, "harm", "HARMFUL", Group(r, { most = most.harm, time = "in", harm = true }))
	K.AddGroup(row.c, "buffs", "HELPFUL", Group(r, { most = most.buffs }))
	Seat(button, r, row)
	return { room = Room(r, 0, 1), list = { row } }
end

-- Each group makes the game create ten icons at once, so a row is built when its frame first needs it: at login
-- for frames on the first screen, else on SHY_PLATE or in its turn after the frames (ShyFrames' T:Later).
-- Out of combat only, like anything that configures a container.
local waiting = {}   -- unit -> { kind, button }: rows not made yet
local built = false
local Fitted         -- defined below: fits every row to its frame, shown or not, and draws the test party
local Refit          -- defined below: fits the rows to their frames' current sizes

-- Moves the target's row onto the combo point housing while that shows, else to the frame's edge. The band covers
-- both. Safe in combat.
local function Raise()
	local made = rows.target
	local row = made and made.list[1]
	local base = row and row.base
	if not base then return end
	local up = frames:ComboShown()
	local y = up and row.step or 0
	if base.y == y then return end
	if InCombatLockdown() and base:IsProtected() then
		ns.WhenFree("plates-fit", Refit)
		return
	end
	base.y = y
	base:SetPoint("TOPLEFT", made.button, "TOPLEFT", 0, y)
	base:SetPoint("TOPRIGHT", made.button, "TOPRIGHT", 0, y)
	bands.target:SetHeight(made.room + (up and frames:Riser().combo or 0))
	-- The icons moved under a still mouse.
	if ns.Caster and ns.Caster.Stir then ns.Caster.Stir() end
end

local function Make(unit, kind, button, r)
	local made = BUILD[kind](unit, button, r)
	made.button, made.kind = button, kind
	rows[unit] = made
	local band = CreateFrame("Frame", nil, button)
	band:SetHeight(made.room)
	bands[unit] = band
	P.Band(unit, made.list[1].lift - made.list[1].rise)
	if unit == "target" then Raise() end
end

-- Builds the rows still waiting: `unit`'s, every one of `kind`, or all. Then fits them all together. Out of combat.
local function Grow(unit, kind)
	if not next(waiting) or not ns.Free() then return end
	local r = frames:Riser()
	local grew = false
	for u, w in pairs(waiting) do
		if (not unit and not kind) or u == unit or w.kind == kind then
			waiting[u] = nil
			Make(u, w.kind, w.button, r)
			grew = true
		end
	end
	if grew then Fitted() end
end

local function Needed(unit, button)
	local shown = button:IsShown()
	if issecretvalue(shown) or shown then return true end
	return UnitExists(unit) and true or false
end

local function Build()
	built = true
	local r = frames:Riser()
	frames:EachFrame(function(_, kind, unit, button)
		if not BUILD[kind] or rows[unit] or waiting[unit] then return end
		if not frames.Later or Needed(unit, button) then
			Make(unit, kind, button, r)
		else
			waiting[unit] = { kind = kind, button = button }
			frames:Later("buffs " .. unit, function() ns.WhenFree("plates grow " .. unit, function() Grow(unit) end) end)
		end
	end)
end

-- What a group lets through, only sent when it changes: a type of aura (`types`), never the spells on your list,
-- and for your short buffs their duration.
local function Filter(row, key, types, short)
	local never = ns.Never and ns.Never.Set() or nil
	local stamp = never and ns.Never.Stamp() or false
	local told = row.told[key]
	if not told then
		told = {}
		row.told[key] = told
	elseif told.types == types and told.stamp == stamp then
		return
	end
	told.types, told.stamp = types, stamp
	K.Filters(row.c, key, { includeDispelTypes = types, excludeSpellIDs = never, maxDuration = short })
end

local function Dress(made, r)
	local kind = made.kind
	local shape = Shape(kind)
	for _, row in ipairs(made.list) do
		local c, none = row.c, row.none
		if kind == "target" or kind == "focus" then
			local lead = shape.lead or "mine"
			if lead == "all" and not row.all then
				row.all = true
				K.AddGroup(c, "all", "HARMFUL", Group(r, { most = math.max(1, row.caps(row.cols, row).all), time = "in", harm = true }))
			end
			K.Enable(c, "buffs", shape.buffs ~= "off" and not none.buffs)
			K.Enable(c, "mine", lead ~= "all" and not none.mine)
			K.Enable(c, "theirs", lead == "mine" and not none.theirs)
			Filter(row, "buffs", shape.buffs == "magic" and MAGIC or nil)
			Filter(row, "mine")
			Filter(row, "theirs")
			if row.all then
				K.Enable(c, "all", lead == "all" and not none.all)
				Filter(row, "all")
			end
		elseif kind == "player" then
			K.Enable(c, "short", shape.short ~= false and not none.short)
			Filter(row, "harm")
			Filter(row, "short", nil, Learn.SHORT)
		elseif kind == "party" then
			K.Enable(c, "buffs", shape.buffs ~= false and not none.buffs)
			Filter(row, "harm", shape.removable and TYPED or nil)
			Filter(row, "buffs")
		end
	end
end

-- The test party's rows. Sample members have no auras for the game to draw, so the row's recipes (K.Maker) run on
-- our buttons (Grid.lua's stand-ins), parented to the cell.
local EXAMPLE = {
	{ harm = { { 2818, "Poison" } }, buffs = { 1243, 1126, 139 } },
	{ buffs = { 1459, 1243 } },
	{ harm = { { 172, "Magic" }, { 11196, "None" } }, buffs = { 1243, 774 } },
	{ buffs = { 1126, 19740, 467 } },
}

-- Places one stand-in `at` slots along its example's row, built the first time with its group's recipe (`harm` for
-- a debuff). The caller passes the corner, direction (`right`) and the row's spacing.
local function Lay(ex, list, i, harm, size, picture, kind, corner, right, at)
	local b = list[i]
	if not b then
		b = ns.Grid.Button(ex)
		K.Maker(harm and { size = size, time = "in", harm = true, through = true } or { size = size, through = true })(b)
		list[i] = b
	end
	ns.Grid.Tell(b, picture, 0.6, nil, kind)
	b:ClearAllPoints()
	b:SetPoint(corner, ex, corner, (right and -1 or 1) * at * (size + GAP), 0)
	b:Show()
end

local function Examples()
	local sampling = frames and frames.Sampling and frames:Sampling()
	local grid = ns.Grid ~= nil and ns.Grid.On()
	local r
	for unit, made in pairs(rows) do
		local index = made.kind == "party" and tonumber(unit:match("^party(%d)$"))
		local plan = index and EXAMPLE[index]
		local show = plan and sampling and T.db.frames and not grid and not UnitExists(unit)
		local ex = made.example
		if show then
			r = r or frames:Riser()
			local row, shape = made.list[1], Shape("party")
			if not ex then
				ex = CreateFrame("Frame", nil, made.button)
				ex:SetSize(1, 1)
				ex:SetFrameLevel(made.button:GetFrameLevel() + LEVEL)
				ex.harm, ex.buffs = {}, {}
				made.example = ex
			end
			local right = row.side == "RIGHT"
			local corner = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
			ex:SetScale(row.scale)
			ex:ClearAllPoints()
			-- Where the row's first icon sits relative to the frame. The game lays out its aura row
			-- itself and won't let us anchor anything to it.
			local at = K.Plans()[row.c].at
			ex:SetPoint(corner, at.frame, at.corner, at.x, at.y)
			-- Debuffs first, up to their cap. One you can't remove stays out while the row only keeps removable ones.
			local caps, at = row.caps(row.cols), 0
			local laid = 0
			for _, def in ipairs(plan.harm or NONE) do
				if laid < caps.harm and (not shape.removable or TYPED[def[2]]) then
					laid = laid + 1
					Lay(ex, ex.harm, laid, true, r.size, C_Spell.GetSpellTexture(def[1]), def[2], corner, right, at)
					at = at + 1
				end
			end
			for i = laid + 1, #ex.harm do ex.harm[i]:Hide() end
			laid = 0
			if shape.buffs ~= false then
				for _, spell in ipairs(plan.buffs) do
					if laid < caps.buffs and at < row.cols then
						laid = laid + 1
						Lay(ex, ex.buffs, laid, false, r.size, C_Spell.GetSpellTexture(spell), nil, corner, right, at)
						at = at + 1
					end
				end
			end
			for i = laid + 1, #ex.buffs do ex.buffs[i]:Hide() end
			ex:Show()
		elseif ex then
			ex:Hide()
		end
	end
end
P.Examples = Examples

-- For tests: a test party member's stand-ins, { harm = { buttons }, buffs = { buttons } }, on a frame shown while
-- they're up.
function P.Example(unit)
	if waiting[unit] then Grow(unit) end
	return rows[unit] and rows[unit].example
end

function Refit()
	if not next(rows) then return end
	local r = frames:Riser()
	for unit, made in pairs(rows) do
		local _, inset, drop, ends = Start(made.kind, r)
		for _, row in ipairs(made.list) do
			local scale, lines = Sized(made.kind, row.rows)
			local moved = inset ~= row.inset or row.rise - drop ~= row.lift or scale ~= row.scale
			row.inset, row.ends, row.lift, row.scale, row.lines = inset, ends, row.rise - drop, scale, lines
			K.Scale(row.c, scale)
			if moved then Seat(made.button, r, row) end
			local line = row.line(row)
			if not issecretvalue(line) and line then
				local cols = Fit(line / scale, r.size)
				row.cols = cols
				K.Line(row.c, Long(cols, r.size))
				for key, most in pairs(row.caps(cols, row)) do
					-- Dress switches off a group with no room. The count passed to the game is never under 1.
					row.none[key] = most <= 0 or nil
					if key ~= "all" or row.all then K.Most(row.c, key, math.max(1, most)) end
				end
			end
		end
		Dress(made, r)
		P.Band(unit, -drop)
	end
	Raise()
	Examples()
end

function P.Under()
	if not P.On() then return nil end
	for unit, band in pairs(bands) do
		if band:IsVisible() then
			local over = band:IsMouseOver()
			if not issecretvalue(over) and over then return unit end
		end
	end
end

-- The frame over a unit's rows (for the mouse). With `y`, placed that far above its frame's top.
function P.Band(unit, y)
	local band = bands[unit]
	if band and y and band.y ~= y then
		band.y = y
		local button = rows[unit].button
		band:ClearAllPoints()
		band:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, y)
		band:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, y)
	end
	return band
end

-- A unit's rows: { { c, cols, rows, side, inset, lift }, ... }, for tests and the tooltip.
-- A row still waiting its turn is built for whoever asks, out of combat.
function P.Rows(unit)
	if waiting[unit] then Grow(unit) end
	return rows[unit] and rows[unit].list
end

function P.On()
	return frames ~= nil and T.db.frames
end

-- Something `width` wide sits at the far end of `unit`'s row (0 for nothing), so the row stops short of it.
function P.Room(unit, width)
	if (room[unit] or 0) == width then return end
	room[unit] = width
	ns.WhenFree("plates-fit", Refit)
end

function Fitted()
	Refit()
	-- A healing grid cell shows its marks inside it (Grid.lua), so no row goes over it.
	local grid = ns.Grid ~= nil and ns.Grid.On()
	for unit, made in pairs(rows) do
		local on = T.db.frames and not (grid and made.kind == "party")
			and not (made.kind == "focus" and Shape("focus").lead == "off")
		for _, row in ipairs(made.list) do K.Watch(row.c, unit, on) end
	end
	Examples()
end

function P.Apply()
	if not frames then return end
	ns.WhenFree("plates", function()
		if not built then Build() end
		Fitted()
	end)
	Shy:Fire("SHY_BUFFS_ROWS")
end

-- A row whose unit is someone else now. The game refreshes on aura events, not on this.
local function Refresh(prefix)
	for unit, made in pairs(rows) do
		if unit:find(prefix, 1, true) == 1 then
			for _, row in ipairs(made.list) do ns.Try(row.c.UpdateAllAuras, row.c) end
		end
	end
end

function P.Start()
	frames = Shy.addons.Frames
	if not (frames and frames.EachFrame) then
		frames = nil
		return
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_TARGET_CHANGED")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_FOCUS_CHANGED")
	events:SetScript("OnEvent", function(_, event)
		Refresh(event == "PLAYER_TARGET_CHANGED" and "target" or event == "PLAYER_FOCUS_CHANGED" and "focus" or "party")
		-- A seat the test party held may belong to a real player now, or be empty.
		if event == "GROUP_ROSTER_UPDATE" then Examples() end
	end)
	Shy:On("SHY_COMBO", Raise)
	Shy:On("SHY_BUFFS_NEVER", function() ns.WhenFree("plates-fit", Refit) end)
	-- SHY_FRAMES_FIT and SHY_FRAMES fire together when the party is laid out, so we fit once, on the next frame.
	local due = false
	local function Due()
		due = false
		ns.WhenFree("plates-fit", Refit)
	end
	local function Soon()
		if due then return end
		due = true
		C_Timer.After(0, Due)
	end
	Shy:On("SHY_FRAMES_FIT", Soon)
	Shy:On("SHY_FRAMES", Soon)
	Shy:On("SHY_PLATE", function(kind, shown)
		if shown and waiting and next(waiting) then ns.WhenFree("plates grow " .. kind, function() Grow(nil, kind) end) end
	end)
end
