-- Reads the written places of a screen layout (Data/Places.lua) and answers every question about where a piece goes.
--
-- Nothing is worked out here. A set of places is looked up by the layout's key, its size and the screen's class, and the
-- same set is used until the player picks a layout or size, or the screen's class changes. What is shown, the group, a
-- fight and the theme are never read.
--
-- A set comes from the first of these that has one:
--   ns.char.places[key]   the places saved for this character when the layout was picked, so new numbers in an update
--                         only show once the layout is picked again
--   ns.PLACES             the shipped ones
-- What the player moves in Edit Mode is saved by the HUD and Edit Mode, over these.
--
-- Packed text, one set a line: "<class><size>=<parent>|<record>;<record>...". A record is the piece's letter (its index in
-- ns.PLACES.pieces), the point's digit, "x,y,w,h" and ",key=value" for each option. A letter alone removes the parent's
-- piece. The "bars" record has options only.
--   class   s, m, t or h, for screens from CLASS[i][2] units tall. A capital is for screens narrower than NARROW
--   parent  "<class><size>" or "<layout>.<class><size>"
--
-- PL.For(now) returns the pieces as { l, b, r, t, <options> }: x from the middle of the screen, y up from its bottom.
--
-- The functions listed at the end of this file replace the ones in Console.lua and Parts.lua that calculated places. PL.was
-- has the old ones. They only run for `now.alone` (our cooldown manager on a layout of the game's) and inside
-- PL.Before (Before.lua).

local ADDON, ns = ...
local T = ns.T
local Console, Parts = ns.Console, ns.Parts
local C = Console
local floor, max, min = math.floor, math.max, math.min

local PL = { was = {} }
ns.Places = PL

local LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
-- Each point's share of the width and height, by its digit.
local POINTS = { { 0, 0 }, { 0.5, 0 }, { 1, 0 }, { 0, 0.5 }, { 0.5, 0.5 }, { 1, 0.5 }, { 0, 1 }, { 0.5, 1 }, { 1, 1 } }
local CLASS = { { "s", 0 }, { "m", 900 }, { "t", 1080 }, { "h", 1200 } }
local NARROW = 1.7   -- width by height
local HAIR = 1       -- a screen this close under a class's height is in it (UI scales aren't exact)
local BAR_KEYS = { "main", "bar2", "bar3" }
local SIDE_KEYS = { "right", "left" }
local UNIT_KEYS = { "player", "target", "targettarget", "focus" }

local pieces = {}   -- letter -> piece
do
	local i = 0
	for name in ns.PLACES.pieces:gmatch("%S+") do
		i = i + 1
		pieces[LETTERS:sub(i, i)] = name
	end
end

---------------------------------------------------------------------------
-- Looking a set up
---------------------------------------------------------------------------

-- Fills `into` with the records in `text`: piece -> { point, x, y, w, h, <options> }. Returns `into`.
local function Read(text, into)
	for record in text:gmatch("[^;]+") do
		local name = pieces[record:sub(1, 1)]
		local rest = record:sub(2)
		if name and rest == "" then
			into[name] = nil
		elseif name then
			local entry = {}
			for key, value in rest:gmatch(",(%a+)=([^,]+)") do entry[key] = tonumber(value) or value end
			if name ~= "bars" then
				entry.point = tonumber(rest:sub(1, 1))
				local x, y, w, h = rest:match("^%d([^,]+),([^,]+),([^,]+),([^,]+)")
				entry.x, entry.y, entry.w, entry.h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
			end
			into[name] = entry
		end
	end
	return into
end

-- The records of one shipped set, without its parent's, and the parent's code. nil if the layout has no such set.
local function Line(style, code)
	local text = ns.PLACES[style]
	if not text then return nil end
	local parent, records = ("\n" .. text):match("\n" .. code .. "=([^|]*)|([^\n]*)")
	return records, parent
end
local function Shipped(style, code, into)
	local records, parent = Line(style, code)
	if not records then return nil end
	if parent ~= "" then
		local from, of = parent:match("^(%a+)%.(%a+)$")
		Shipped(from or style, of or parent, into)
	end
	return Read(records, into)
end

-- Which set a screen gets: the class of its height, or the nearest one written above it, and its narrow one if there is
-- one. Returns the set's code, or nil if the layout has no places.
function PL.Code(style, size, width, height)
	local letter = (C.SIZES[size] and size or C.DEFAULT):sub(1, 1)
	local own = 1
	for i, class in ipairs(CLASS) do
		if height >= class[2] - HAIR then own = i end
	end
	for i = own, #CLASS do
		local class = CLASS[i][1]
		if width / height < NARROW and Line(style, class:upper() .. letter) then return class:upper() .. letter end
		if Line(style, class .. letter) then return class .. letter end
	end
	return nil
end

-- A set as one packed line without a parent, for ns.char.places. set: piece -> entry.
function PL.Pack(set)
	local out = {}
	for i = 1, #LETTERS do
		local letter = LETTERS:sub(i, i)
		local entry = set[pieces[letter]]
		if entry then
			local text, keys = letter, {}
			if entry.point then
				text = ("%s%d%.7g,%.7g,%.7g,%.7g"):format(letter, entry.point, entry.x, entry.y, entry.w, entry.h)
			end
			for key in pairs(entry) do
				if key ~= "point" and #key > 1 then keys[#keys + 1] = key end
			end
			table.sort(keys)
			for _, key in ipairs(keys) do text = text .. "," .. key .. "=" .. tostring(entry[key]) end
			out[#out + 1] = text
		end
	end
	return table.concat(out, ";")
end

-- The key a character's copy of a set is saved under.
local function Key(style, size, code) return style .. ":" .. size .. ":" .. code:sub(1, 1) end

-- Saves the places for a layout the player just picked. own: the copies from PL.Own for a player's version of it, used
-- instead of the shipped set where they have this screen's class. fit: the same layout on another screen, so a copy the
-- character already has stays.
function PL.Take(style, size, width, height, own, fit)
	size = C.SIZES[size] and size or C.DEFAULT
	local code = PL.Code(style, size, width, height)
	if not (code and ns.char) then return end
	if type(ns.char.places) ~= "table" then ns.char.places = {} end
	local key = Key(style, size, code)
	if fit and ns.char.places[key] then return end
	ns.char.places[key] = type(own) == "table" and own[key] or PL.Pack(Shipped(style, code, {}))
	PL.Forget()
end
-- The character's copies for a layout in one size, for every screen class it has one for. nil if there are none.
function PL.Own(style, size)
	local out
	local start = style .. ":" .. size .. ":"
	for key, text in pairs(ns.char and type(ns.char.places) == "table" and ns.char.places or {}) do
		if key:sub(1, #start) == start then
			out = out or {}
			out[key] = text
		end
	end
	return out
end
-- Saves `set` (piece -> entry) as this character's places for a layout.
function PL.Keep(style, size, width, height, set)
	local code = PL.Code(style, size, width, height)
	if not code then return end
	if type(ns.char.places) ~= "table" then ns.char.places = {} end
	ns.char.places[Key(style, size, code)] = PL.Pack(set)
	PL.Forget()
end

-- The last sets looked up, newest first: { style, size, width, height, fresh, set, ns.char.places }.
local held = { MOST = 6 }
function PL.Forget()
	for i = #held, 1, -1 do held[i] = nil end
	PL.gen = (PL.gen or 0) + 1
end
if Shy.Memory then Shy.Memory.Cache("ShyDock: written places", PL.Forget, function() return #held end) end

-- Turns the entries of a set into rectangles on a screen, in place. The entry's fields stay.
local function Laid(set, width, height)
	for _, e in pairs(set) do
		if e.point then
			local at = POINTS[e.point]
			local l, b = (at[1] - 0.5) * width + e.x - at[1] * e.w, at[2] * height + e.y - at[2] * e.h
			e[1], e[2], e[3], e[4] = l, b, l + e.w, b + e.h
		end
	end
	return set
end

-- Returns the set for a layout, size and screen. fresh: the shipped one, even if the character has a copy. Read only: the
-- table is shared.
function PL.Set(style, size, width, height, fresh)
	size = C.SIZES[size] and size or C.DEFAULT
	fresh = fresh and true or false
	local kept = ns.char and ns.char.places or false   -- another table once a tried layout is put back
	for i, e in ipairs(held) do
		if e[1] == style and e[2] == size and e[3] == width and e[4] == height and e[5] == fresh and e[7] == kept then
			if i > 1 then
				table.remove(held, i)
				table.insert(held, 1, e)
			end
			return e[6]
		end
	end
	local code = PL.Code(style, size, width, height)
	if not code then return nil end
	local own = not fresh and ns.char and type(ns.char.places) == "table" and ns.char.places[Key(style, size, code)]
	local set = own and Read(own, {}) or Shipped(style, code, {})
	Laid(set, width, height)
	PL.made = (PL.made or 0) + 1
	set.width, set.height, set.serial = width, height, PL.made
	table.insert(held, 1, { style, size, width, height, fresh, set, kept })
	held[held.MOST + 1] = nil
	return set
end

-- The set for the measurements `now` (Layout.lua). nil while the old rules are used: see the top of this file.
-- now.shipped: a picture of a layout to pick, so the character's copy isn't used.
function PL.For(now)
	if PL.old or not now or now.alone then return nil end
	local style = C.STYLES[now.style] and now.style or C.STYLE
	return PL.Set(style, now.size, now.screen, now.height, now.shipped)
end

---------------------------------------------------------------------------
-- The bars, chat and the damage meter (Console.Build)
---------------------------------------------------------------------------

-- A window's rectangle with the border the look draws around it. reach: { left, top, right, bottom } or nil.
local function Art(e, reach)
	local l, t, r, b = 0, 0, 0, 0
	if reach then l, t, r, b = reach[1] or 0, reach[2] or 0, reach[3] or 0, reach[4] or 0 end
	return { e[1] - l, e[2] - b, e[3] + r, e[4] + t }
end

-- The side bars. A bar that's off leaves its place empty. A housing both share (joined) is only as large as the bars on.
local function Sides(g, set, now)
	local flags, h = set.bars, g.housing
	local on = { [1] = now.rackRight and true or false, [-1] = now.rackLeft and true or false }
	local first = set.right
	local rack = { left = on[-1], right = on[1], rects = {}, slots = {} }
	g.rack = rack
	if flags.rows then
		rack.kind, rack.flat, rack.columns, rack.rows = "row", true, C.BUTTONS, 1
		rack.percent, rack.lines, rack.icons = C.ICON, 1, C.BUTTONS
		rack.width, rack.bottom, rack.foot, rack.top = h.right - h.left, g.floor + C.RIM, h.bottom, h.top
		rack.slots[1], rack.slots[-1] = { set.right[1], set.right[2] }, { set.left[3], set.left[2] }
		return
	end
	rack.kind, rack.by = flags.side, flags.by
	rack.flat = first.flat == 1
	rack.columns, rack.rows, rack.lines = first.cols, first.rows, first.lines
	rack.icons, rack.percent = first.cols * first.rows, first.icon
	rack.bottom, rack.block = first[2], first[4] - first[2]
	rack.joined = flags.joined == 1 and on[1] and on[-1] or false
	rack.slots[1], rack.slots[-1] = { set.right[1], set.right[2] }, { set.left[3], set.left[2] }
	if flags.joined == 1 then
		local whole = set.rackright
		rack.width = whole[3] - whole[1]
		if rack.joined then
			rack.rects[1] = { whole[1], whole[2], whole[3], whole[4] }
		else
			for side, key in pairs({ [1] = "right", [-1] = "left" }) do
				local e = set[key]
				if on[side] then rack.rects[side] = { C.Wrap(e[1], e[2], e[3], e[4]) } end
			end
		end
	else
		for side, key in pairs({ [1] = "rackright", [-1] = "rackleft" }) do
			local e = set[key]
			if e then rack.width = e[3] - e[1] end
			if on[side] and e then rack.rects[side] = { e[1], e[2], e[3], e[4] } end
		end
	end
	local e = set.rackright or set.rackleft
	-- "stand": the racks aren't beside the bars, so these are the housing's.
	if flags.side == "stand" or flags.by then rack.foot, rack.top = h.bottom, h.top else rack.foot, rack.top = e[2], e[4] end
end

-- The plan `g` (described above C.Build in Console.lua) from the written places.
function PL.Build(now, set)
	local style = C.STYLES[now.style] and now.style or C.STYLE
	local role, flags = C.ROLE[style], set.bars
	local g = { style = style, role = role, set = set, plates = role and 0 or now.plates or 0 }
	g.scale = C.ICON / 100
	g.button, g.gap = C.BUTTON * g.scale, C.SPACING * g.scale
	g.width = set.main[3] - set.main[1]
	g.between, g.pitch, g.lane = g.gap, g.button + g.gap, g.button + g.gap
	g.under, g.lift = 0, 0
	g.k = role and C.RoleScale(now.height) or nil

	-- The rows. A bar that's off keeps its row, and the housing goes round the ones that are on.
	local on = { main = true, bar2 = now.bar2 and true or false, bar3 = now.bar3 and true or false }
	-- g.apart: bar 3 when it isn't a row above or under the main bar. It has a housing to itself.
	--   bar, on          its row key, and whether it's on
	--   x, y             its bottom middle, from the bottom middle of the screen
	--   columns, lines   how its buttons stand
	--   rect             its housing
	local third = set.bar3
	if third.cols then
		on.bar3 = nil
		g.apart = { bar = "bar3", on = now.bar3 and true or false, x = (third[1] + third[3]) / 2, y = third[2],
			columns = third.cols, lines = third.rows, rect = { C.Wrap(third[1], third[2], third[3], third[4]) } }
	end
	g.sideRows = flags.rows == 1 or nil
	if g.sideRows then on.right, on.left = now.rackRight and true or false, now.rackLeft and true or false end
	g.rows, g.order, g.stacked = {}, {}, {}
	for bar in pairs(on) do
		g.rows[bar] = set[bar][2]
		g.order[#g.order + 1] = bar
	end
	table.sort(g.order, function(a, b) return g.rows[a] < g.rows[b] end)
	local low, high, lowest
	for _, bar in ipairs(g.order) do
		local e = set[bar]
		lowest = lowest or e[2]
		if on[bar] then
			g.stacked[#g.stacked + 1] = bar
			low, high = low or e[2], e[4]
		end
	end
	g.shown, g.block = #g.stacked, high - low
	local left, bottom, right, top = C.Wrap(set.main[1], low, set.main[3], high)
	g.housing = { left = left, bottom = bottom, right = right, top = top }
	g.head, g.floor, g.topAll = C.LIP, lowest - C.RIM, set[g.order[#g.order]][4] + C.LIP
	local middle = (set.main[1] + set.main[3]) / 2
	g.x = math.abs(middle) > C.HAIR and middle or nil
	g.capsOff = flags.caps ~= 1 or nil
	g.cap = (now.gryphons and flags.caps == 1) and max(0, C.GryphonReach() - C.PAD) or 0

	g.petRow = set.pet[2]
	g.pet = { left = set.pet[1] - C.PAD, bottom = set.pet[2] - C.RIM, right = set.pet[3] + C.PAD, top = set.pet[4] + C.LIP }
	g.xp = set.xp[2]
	g.span = { left = set.xp[1], right = set.xp[3] }

	local chat, meter, second = set.chat, now.meter and set.meter or nil, set.second
	g.wingTop, g.line, g.leftTop = flags.roof, flags.line, flags.lefttop
	-- The game's button column is left of ChatFrame1. While it always shows, the frame is narrower by its width, so the
	-- chat's border stays in the written place and doesn't cover the side bar there.
	local column = ns.char and ns.char.chatColumn and Shy.wings.chatColumn or 0
	g.chat = { width = chat.w - column, height = chat.h, right = chat[3], bottom = chat[2],
		art = Art({ chat[1] + column, chat[2], chat[3], chat[4] }, now.chat) }
	if meter then
		g.meter = { width = meter.w, height = meter.h, left = meter[1], bottom = meter[2], art = Art(meter, now.meter) }
	end
	if second then
		local art = Art(second, now.chat)
		g.second = { left = second[1], bottom = second[2], width = second.w, height = second.h, art = art }
	end
	g.threatRows = set.threat.rows
	if now.low then g.low = { set.map[1], set.map[2], set.map[3], set.map[4] } end

	Sides(g, set, now)
	local rects = g.rack.rects
	-- What's in the bottom right corner.
	local art = g.second and g.second.art or g.meter and not (role and role.meter == "chat") and g.meter.art or nil
	if art then
		g.corner = { art[1], art[2], art[3], g.second and g.meter and g.meter.art[4] or art[4] }
		if g.rack.by == "roofs" and rects[1] then g.corner[4] = rects[1][4] end
	elseif role and role.map == "low" then
		g.corner = g.low
	end
	local half = now.screen / 2
	g.wings = { left = g.chat.art[1], right = g.corner and g.corner[3] or right + g.cap }
	g.cornerLeft = g.corner and g.corner[1] or half - C.CORNER
	g.left, g.right = left - g.cap, right + g.cap
	if g.rack.kind == "flank" or g.rack.kind == "rack" and not g.rack.by then
		if rects[-1] then g.left = min(g.left, rects[-1][1]) end
		if rects[1] then g.right = max(g.right, rects[1][3]) end
	end
	g.stand = g.rack.by
	g.deck = { left = g.chat.art[1], beside = false }
	return g
end

---------------------------------------------------------------------------
-- Everything around them (Parts.lua)
---------------------------------------------------------------------------

-- The group, threat meter and unit frames of a set, with the fields of P.Role's result.
local function Role(set)
	local out = set.role
	if out then return out end
	out = { written = true, threat = set.threat, rows = set.threat.rows, strip = set.strip, stripGrow = "right", bars = set.tracked,
		barsGrow = set.tracked.grow, barsRows = nil, pet = set.petunit, group = set.raid, partyAt = set.party,
		partyColumn = set.partycolumn, party = set.party.shape, partyLow = set.party.shape == "row" or nil,
		raid = set.raid.rows == 1 and "SeparateGroupsHorizontal" or "SeparateGroupsVertical" }
	for _, key in ipairs(UNIT_KEYS) do out[key] = set[key] end
	set.role = out
	return out
end
PL.Role = Role

-- Where the unit frames, group and threat meter go, for every layout. nil while the old rules are used.
function PL.Around(now)
	local set = PL.For(now)
	return set and Role(set) or nil
end

---------------------------------------------------------------------------
-- The functions that now read the written places
---------------------------------------------------------------------------

-- Replaces owner[name] with `new`, which gets the set and then the arguments. at: which argument is `now`.
local function Route(owner, name, at, new)
	local was = PL.was
	was[name] = owner[name]
	owner[name] = function(...)
		local set = PL.For((select(at, ...)))
		if set then return new(set, ...) end
		return was[name](...)
	end
end

do
	local was = PL.was
	was.Build = C.Build
	function C.Build(want)
		if C.pass.g and want == C.pass.now then return C.pass.g end
		if C.kept.g and want == C.kept.now then return C.kept.g end
		local over = ns.Layout and ns.Layout.ShownOf and ns.Layout.ShownOf(want)
		if over then return C.Build(over) end
		local set = PL.For(want)
		if set then return PL.Build(want, set) end
		return was.Build(want)
	end
end
-- How much the map has to shrink to fit. Never, since the map's size is written.
Route(C, "ColumnShort", 1, function() return 0 end)
Route(Parts, "Role", 2, function(set, g) return g.role and Role(set) or nil end)
Route(Parts, "Stand", 1, function(set)
	local r = set.stand
	return r[1], r[2], r[3], r[4]
end)
Route(Parts, "Threat", 2, function(set)
	local r = set.threat
	return r[1], r[2], r[3], r[4], r.rows
end)
Route(Parts, "ClassicParty", 2, function(set, _, _, _, upright)
	local r = upright and set.partycolumn or set.party
	return { r[1], r[2], r[3], r[4], shape = upright and "column" or r.shape }
end)
Route(Parts, "ClassicBars", 2, function(set) return set.tracked end)
Route(Parts, "ColumnClear", 2, function(set) return set.guide[2] end)
Route(Parts, "StackFloor", 2, function(set) return set.poisons[2] end)
Route(Parts, "CornerTop", 2, function(set, _, now) return set.farm[4] - now.height end)
Route(Parts, "Loot", 2, function(set, _, _, _, _, rolls, loot)
	local out = {}
	-- Both hold their rooms' top edge: the rolls fill down from it, and the loot window grows down.
	if rolls then out.rolls = set.rolls end
	if loot then out.loot = set.loot end
	return out
end)

-- The boss frames' top right corner in `set` from the screen's, and their scale.
local function BossOf(set)
	local r = set.boss
	return r[3] - set.width / 2, r[4] - set.height, r.scale
end
function PL.Boss(now)
	local set = PL.For(now)
	if not set then return nil end
	return BossOf(set)
end

---------------------------------------------------------------------------
-- The game's layouts, and the ones you make from them
---------------------------------------------------------------------------

-- One set for all of them, with only the pieces the game doesn't place. The rest have their places from Edit Mode.
PL.GAME = "modern"

-- Starts using that set. Called when you switch to such a layout, and never at login: a character who was on one before
-- keeps the old rules (Meter.lua, and docking beside the map) until the next switch.
-- fit: the character's copy stays if there is one.
function PL.TakeGame(fit)
	if not ns.char or ns.Layout.Pad() then return end
	ns.char.gameSet = true
	PL.Take(PL.GAME, nil, UIParent:GetWidth(), UIParent:GetHeight(), nil, fit)
end

-- The set for the layout in use. nil on our layouts, in gamepad mode, and before the first switch.
function PL.Game()
	local L = ns.Layout
	if not (ns.char and ns.char.gameSet and T.db.arrange) or ns.Left() or L.IsActive() or L.Pad() then return nil end
	return PL.Set(PL.GAME, nil, UIParent:GetWidth(), UIParent:GetHeight())
end
-- PL.Boss for that set.
function PL.GameBoss()
	local set = PL.Game()
	if not set then return nil end
	return BossOf(set)
end
