-- Buffs and debuffs on ShyFrames' unit frames, standing over each one's top edge with nothing round them: a small gap
-- apart, and that gap over the frame's line.
--
--   you         your debuffs, then your short buffs (a heal over time, a shield): what a fight puts on you
--   target      as the game orders them: its buffs (half a row at most), then every debuff on it, yours first (a hair of your
--               color under each), everyone's with its time: a raid boss's whole set, so a raid leader sees what is up
--               and a warlock whose curse is on
--   party       debuffs on the cell, then its buffs, up to the reminders at the cell's other end
--   focus       the target's row again, smaller and in one line: by default only what you put on it
--
-- A row is yours to shape (T.db.rows): whose debuffs lead, how many, its buffs, its size, and which spells never
-- show (Never.lua). All of it is told to the game's container as groups and filters, so it holds in a fight too.
-- What the game lets a filter do: a kind of debuff or buff (magic, curse...), yours or not, and a count, anywhere.
-- A spell by name only where the game hands spells over: buffs on you and your group, debuffs on what you can
-- attack. A debuff on you or a buff on an enemy can't be picked out by spell in a fight, so it stays.
--
-- Each frame's row grows from its portrait's end (ShyFrames' T:IconStart): yours from the left, your target's from
-- the right, so the pair mirrors. Past a round portrait it starts after the circle, on the housing's top edge.
--
-- A plate's icons stand in two rows at most, a party cell's in one: the room ShyFrames makes over each (T:Riser),
-- with the party's row, the target's target or the cooldown manager above it. One pitch for every icon. Each group's
-- cap is what its rows hold after the groups before it (`caps`), so nothing ever passes the room: the order of the
-- groups says what goes first, and your own auras come first within each (the game's order).
-- Each row is one container, a child of its secure button: it shows, hides, scales and fades with it.

local ADDON, ns = ...
local T, K, Learn = ns.T, ns.Kit, ns.Learn

local P = {}
ns.Plates = P

local GAP = 2
local MINE = 5             -- your own debuffs on your target at most
local SHORT = 5            -- your short buffs on your frame at most
local HARM_CELL = 3        -- a party member's debuffs at most
local LEVEL = 8            -- a container over its frame's own art, marks and words (seven over the frame)
-- An icon's size against the frames' own. A large one takes the room of two rows: it stands in one.
local SIZES = { small = 0.8, normal = 1, large = 1.5 }
local MAGIC = { Magic = true }                                              -- a buff that can be taken off
local TYPED = { Magic = true, Curse = true, Disease = true, Poison = true } -- a debuff someone can take off
local NONE = {}

local rows = {}          -- unit -> { button, room, list = { { c, rows, line(), caps(cols) }, ... } }
local bands = {}           -- unit -> a frame of ours over the rows' place: a container's size is kept from us
local room = {}            -- unit -> what stands at the row's far end (the reminders' tray), its width
local frames               -- ShyFrames

-- How many icons a line `line` long holds.
local function Fit(line, size)
	return math.max(1, math.floor((line + GAP) / (size + GAP)))
end

-- A row's line for `cols` icons, exactly: the next one wraps.
local function Long(cols, size)
	return cols * (size + GAP) - GAP
end

-- The room a frame's icons have over it.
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

-- A group of a row, at one pitch with the group before it; on to the next row inside the room (its cap keeps it).
local function Group(r, spec)
	spec.size, spec.gap, spec.after, spec.line = r.size, GAP, 0, GAP
	return K.Group(spec)
end

-- Where a frame's row starts: the side it grows from, how far in, and how far down the frame's housing stands
-- (ShyFrames' T:IconStart; the left, the plate's own ends and no drop where it can't tell).
local function Start(kind, r)
	local side, past, drop = "LEFT", 0, 0
	if frames.IconStart then side, past, drop = frames:IconStart(kind) end
	return side, past > 0 and past + GAP or r.ends, drop
end

-- A row: its container, how many rows it may take, its line's room (`line()`, from where it starts), and each group's
-- cap for so many icons a row (`caps(cols)`). It stands `lift` over the frame's line.
local function Row(button, r, kind, lift, lines, line, caps)
	local side, inset, drop = Start(kind, r)
	local row = { rows = lines, line = line, caps = caps, side = side, inset = inset, rise = lift, lift = lift - drop,
		kind = kind, scale = 1, lines = lines, none = {}, told = {} }
	row.cols = Fit(line(row), r.size)
	row.c = Stand(button, side, Long(row.cols, r.size))
	return row
end

-- A row's icons `foot` over its frame's line, from the corner it starts at, on whole pixels. (A container laid
-- bigger or smaller counts its place in its own units.)
local function Seat(button, r, row)
	local right = row.side == "RIGHT"
	local inset = K.Whole(button, row.inset) / row.scale
	K.Place(row.c, button, right and "TOPRIGHT" or "TOPLEFT", right and -inset or inset,
		K.Whole(button, row.lift + r.foot) / row.scale)
end

-- How a kind of row is shaped (T.db.rows), and the size and lines that gives it.
local function Shape(kind)
	return T.db.rows[kind] or NONE
end

local function Sized(kind, lines)
	if kind == "focus" then return SIZES.small, 1 end
	local scale = SIZES[Shape(kind).size or "normal"] or 1
	return scale, scale > 1 and 1 or lines
end

local BUILD = {}

-- Your debuffs a row, your short buffs after them.
function BUILD.player(unit, button, r)
	-- (Each row's room fills the same table again: it is asked at every fit.)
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

-- Someone you aim at, your target or your focus. As the game orders them: its buffs, half a row at most, then its
-- debuffs through the rest. Whose debuffs: yours first then everyone's ("mine"), yours alone ("only"), or all as
-- they come ("all"). A group that isn't wanted is switched off, never left with no room.
local function Aimed(kind)
	return function(unit, button, r)
		-- Combo points have the edge itself on a rogue's or a druid's target: the rows stand on their housing.
		local lift = kind == "target" and r.stacked and r.combo or 0
		local caps = {}
		local row = Row(button, r, kind, lift, r.lines, function(row) return button:GetWidth() - row.inset - r.ends end,
			function(cols, row)
				local shape = Shape(kind)
				local room = row.lines * cols
				-- (Half a row of buffs at most: the rest of the room is the debuffs'.)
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
		-- (Everyone's as they come is a group of its own, made the first time it's asked for: Dress.)
		Seat(button, r, row)
		return { room = Room(r, lift, r.lines), list = { row } }
	end
end
BUILD.target, BUILD.focus = Aimed("target"), Aimed("focus")

-- Debuffs, then buffs, in one row up to the reminders at the cell's other end.
function BUILD.party(unit, button, r)
	local caps = {}
	local row = Row(button, r, "party", 0, 1, function(row)
		local far = room[unit] or 0
		return button:GetWidth() - row.inset - r.ends - (far > 0 and far + GAP or 0)
	end, function(cols)
		local harm = math.min(HARM_CELL, cols)
		caps.harm, caps.buffs = harm, cols - harm
		return caps
	end)
	local most = row.caps(row.cols)
	K.AddGroup(row.c, "harm", "HARMFUL", Group(r, { most = most.harm, time = "in", harm = true }))
	K.AddGroup(row.c, "buffs", "HELPFUL", Group(r, { most = most.buffs }))
	Seat(button, r, row)
	return { room = Room(r, 0, 1), list = { row } }
end

-- A frame's row, made. Each group of it has the game make ten icons at once, so a frame's row is made when the frame
-- first needs it: at login for the frames the first screen shows, else as one of them comes (SHY_PLATE) or in its
-- turn after the frames (ShyFrames' T:Later), whichever is first. Out of a fight only, as everything that tells a
-- container anything.
local waiting = {}   -- unit -> { kind, button }: rows not made yet
local built = false
local Fitted         -- (below: every row fitted to its frame, watched or not, and the test party's drawn)

local function Make(unit, kind, button, r)
	local made = BUILD[kind](unit, button, r)
	made.button, made.kind = button, kind
	rows[unit] = made
	local band = CreateFrame("Frame", nil, button)
	band:SetHeight(made.room)
	bands[unit] = band
	P.Band(unit, made.list[1].lift - made.list[1].rise)
end

-- The rows still waiting made: `unit`'s, every one of `kind`'s, or all. Then all are fitted together. Out of a fight.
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

-- What a group lets through, told only when it changes: a kind of aura (`types`), never the spells on your list,
-- and for your short buffs their length.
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

-- A row's groups as its settings have them: which are on, and what each lets through.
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

-- The test party's rows. A sample member has no auras for the game to draw: the row's own recipes (K.Maker) are run
-- on buttons of ours (the grid's stand-ins, Grid.lua) and told what a member would carry, in the row's place, at its
-- pitch and size, as many as its room and its settings let through. Ours alone, children of the cell: gone with it.
-- By seat: debuffs (a kind each; one you can take off lights its kind), then buffs (one a heal over time).
local EXAMPLE = {
	{ harm = { { 2818, "Poison" } }, buffs = { 1243, 1126, 139 } },
	{ buffs = { 1459, 1243 } },
	{ harm = { { 172, "Magic" }, { 11196, "None" } }, buffs = { 1243, 774 } },
	{ buffs = { 1126, 19740, 467 } },
}

-- One stand-in laid `at` places along its example's row, made the first time with its group's recipe (a debuff's:
-- `harm`). The example's corner and way (`right`) and the row's pitch are the caller's.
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
			-- (Where the row's first icon stands, from the frame: the game lays its aura row out itself and lets
			-- nothing of ours hang from it.)
			local at = K.Plans()[row.c].at
			ex:SetPoint(corner, at.frame, at.corner, at.x, at.y)
			-- (Debuffs first, up to their cap; one you can't take off stays away while the row keeps only those.)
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

-- For tests: a test party member's stand-ins, { harm = { buttons }, buffs = { buttons } } on a frame shown while they stand.
function P.Example(unit)
	if waiting[unit] then Grow(unit) end
	return rows[unit] and rows[unit].example
end

-- Each row fitted to its frame as it stands now: where it starts, its size, its line, its caps, its housings.
local function Refit()
	if not next(rows) then return end
	local r = frames:Riser()
	for unit, made in pairs(rows) do
		local _, inset, drop = Start(made.kind, r)
		for _, row in ipairs(made.list) do
			local scale, lines = Sized(made.kind, row.rows)
			local moved = inset ~= row.inset or row.rise - drop ~= row.lift or scale ~= row.scale
			row.inset, row.lift, row.scale, row.lines = inset, row.rise - drop, scale, lines
			K.Scale(row.c, scale)
			if moved then Seat(made.button, r, row) end
			local line = row.line(row)
			if not issecretvalue(line) and line then
				local cols = Fit(line / scale, r.size)
				row.cols = cols
				K.Line(row.c, Long(cols, r.size))
				for key, most in pairs(row.caps(cols, row)) do
					-- (A group with no room is switched off by Dress: the game is never told "none".)
					row.none[key] = most <= 0 or nil
					if key ~= "all" or row.all then K.Most(row.c, key, math.max(1, most)) end
				end
			end
		end
		Dress(made, r)
		P.Band(unit, -drop)
	end
	Examples()
end

-- The unit whose rows the mouse is over.
function P.Under()
	if not P.On() then return nil end
	for unit, band in pairs(bands) do
		if band:IsVisible() then
			local over = band:IsMouseOver()
			if not issecretvalue(over) and over then return unit end
		end
	end
end

-- The frame over a unit's rows (the mouse's), and, with `y`, laid that far up from its frame's top.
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
-- (A row still waiting its turn is made for whoever asks, out of a fight.)
function P.Rows(unit)
	if waiting[unit] then Grow(unit) end
	return rows[unit] and rows[unit].list
end

-- Whether the unit frames carry buffs and debuffs: ShyFrames is there, and the setting is on.
function P.On()
	return frames ~= nil and T.db.frames
end

-- Something `width` wide stands at the far end of `unit`'s row (0: nothing): the row stops short of it.
function P.Room(unit, width)
	if (room[unit] or 0) == width then return end
	room[unit] = width
	ns.WhenFree("plates-fit", Refit)
end

function Fitted()
	Refit()
	-- A cell of the healing grid carries its marks inside it (Grid.lua): no row over it.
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

-- A row whose unit became someone else: the game refreshes on aura events, not on this.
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
		-- (A seat the test party held may be someone's now, or free again.)
		if event == "GROUP_ROSTER_UPDATE" then Examples() end
	end)
	-- Your "Never show" list changed: every row takes it.
	Shy:On("SHY_BUFFS_NEVER", function() ns.WhenFree("plates-fit", Refit) end)
	-- ShyFrames sized its frames again (a layout's party cells are narrower or wider), or laid them out again (a round
	-- portrait came or went: where each row starts).
	-- (The two come together as the party is laid: fitted once, at the next frame.)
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
	-- One of the frames came on screen: its kind's rows still waiting are made now (the frame shows them at once).
	Shy:On("SHY_PLATE", function(kind, shown)
		if shown and waiting and next(waiting) then ns.WhenFree("plates grow " .. kind, function() Grow(nil, kind) end) end
	end)
end
