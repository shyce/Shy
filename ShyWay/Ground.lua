-- Shy.Way, on foot: how long it takes to get somewhere over the ground itself, and the way there.
--
-- A straight line says little about how far a place is: a mountain, a river or a cliff may lie
-- between. The ground of each world is kept as nodes, one every 33.33 yards, each with the seconds it
-- takes to reach the eight round it: walked at a runner's pace, swum slower, a cliff come down but not
-- climbed, a wall no link at all (each world's in its own addon, ShyWay_Ground_<world>\Nodes.lua, below). Each node also says where it stands in its body
-- of ground (a continent, an island), so most places with no way between them are known at once.
-- Where a node's ground lies at more than one height (a bridge over a moat, a road over a valley, a city
-- inside the mountain over it) each height is a tier of its own, with its own place and links: to the
-- tiers round it it joins, and to the node's other tiers by a stair. Whoever stands somewhere is on the
-- tier of the floor under them. Where the quickest way between two places goes well round (down a ledge,
-- up a ravine), the points it bends by are kept with the link, and a way is drawn through them, not over
-- the cliff.
--
-- A way is searched from where it ends, toward whoever asks, and the search is kept: asked again from
-- a few yards on, as someone walking there does, it has the answer or is a little short of it. A long
-- search is spread over the frames that follow, never done in one.
--
--   Shy.Way.Has(world)                                     -- is there ground kept for this world
--   Shy.Way.Ask(world, north, west, toNorth, toWest)       -- how long from a place to another
--   Shy.Way.Ask(world, north, west, toNorth, toWest, level, up)   -- ... to the floor on that level, that high (AskWay)
--   Shy.Way.Ask(world, north, west, goals)                 -- ... or to the quickest reached of several
--        -> seconds, goal                 known; goal: which of the goals (1 for the only one)
--        -> nil, "working"                being worked out: SHY_TERRAIN is sent when it is known (or waiting
--                                         its turn for room among the searches kept: Tier.Room.WAIT at most)
--        -> nil, "far", seconds           too long a way to work out: at least that many seconds
--        -> nil                           no way known: no ground there, or none that leads between
--        goals: { north, west, north, west, ... }, a table that is kept and not changed afterwards
--   Shy.Way.Ask(world, north, west, toNorth, toWest, level, up, done)   -- ... and where it is "working", done(...)
--        is called once with what asking again gives, as soon as that is anything but "working" (WAIT seconds
--        on at the most): no asking again each frame for it. One function waits once (pass the same one)
--   Shy.Way.AskWay(world, north, west, toNorth, toWest [, reach [, level]])   -- the way itself, as asked above
--   Shy.Way.AskWay(world, north, west, goals, nil [, reach [, level]])
--   Shy.Way.AskWay(world, north, west, toNorth, toWest, reach, level, lead, up [, done])
--        lead "nodes": led along as lead is (worked out however long, served first), but over the nodes alone:
--        no beginning found floor by floor. For a line drawn too small to show it.
--        An ask is answered where it is asked only out of a fight and while the frame's share for asks lasts (with
--        it spent, a goal asked for already is still looked up in what its search holds); else it is queued and
--        worked out in the frame's share. A way found is kept as the answer to the same
--        ask until the ground has news. The ways handed out are kept and handed out again: never write into one.
--        -> way, or nil until it is known (nil, "far": not within the search's reach, not that there is none);
--           then, while it is worked out anew from a few yards on, the
--           way as it was last known and "working"; led along (lead) where the floors are known but
--           nothing was found floor by floor from there, the way over nodes and "rough" (ask again on)
--        lead: the way the player is being led along now (the trail, a route's legs): never refused a search for
--        want of room, never taken as too far for having been asked from many other places first, and worked
--        out however long it is (LONG); and,
--        asked for whole, begun floor by floor from where they stand (as far as a beginning was last
--        asked for), not from their node's place, which may be up a cliff they stand at the foot of
--        reach: only the first so many yards of it (way.cut is true where that stops short of the
--        goal): quick to make, for a minimap that shows no more and asks at every step
--        level: where the goal has floors on more than one level (a cave under a hill), the one to
--        lead to (T.UNDER, T.ABOVE); else the one reached the quickest. A floor beside that place
--        counts only when it stands about as high: the lake under a cliff is not the cliff
--        up: the height in yards the goal stands at, where that is known: of its floors over each other,
--        the one that high (the top of a tower, not the hall at its foot)
--        way = { seconds =, yards =, goal =, n = points, [1] = north, [2] = west, [3] = swum, ... }: three
--        numbers a point, from the first place to the last: one wherever the way turns, either side
--        of a shore, and where it goes under ground or up a level; swum is true where that point is
--        in water. way.look[point]: the level that point is on (T.GROUND, T.UNDER: under ground,
--        T.ABOVE: a level up: a bridge, an upper floor). way.up[point]: its height in yards, where known.
--        way.fine[point]: true where that point is on the floors' own way (found up close, or a bend of a
--        link round a cliff): to be drawn as closely as a way found up close (way.close) is
--   Shy.Way.Seconds(world, north, west, toNorth, toWest [, level, up])   -- as Ask, worked out on the spot
--   Shy.Way.Way(world, north, west, toNorth, toWest)       -- as AskWay, worked out on the spot
--        way.lift[point]: the stretch that ends at that point is a lift's ride
--        way.drop[point]: the stretch that ends at that point is a drop off a cliff, slowed by way.fall (a
--        spell); way.water: the spell water is walked on by, where the way crosses any
--        way.deadly: it crosses ground that would kill the character, the way round being too long to send them
--   Shy.Way.Without(world, north, west, toNorth, toWest [, soon])   -- the seconds with no fall slowed and no water walked
--   Shy.Way.With(world, north, west, toNorth, toWest, fall, glide, water [, soon])   -- ... as though so (yards, yards, bool)
--        soon: as Ask (nil and "working" while it is worked out, a frame's share at a time); else on the spot
--   Shy.Way.Moves()                                        -- yards a drop may be now, its spell; water walked, its spell
--   Shy.Way.Paths(), Shy.Way.SetPaths(mode)                -- how this character's ways keep to the roads: "high" (as it
--                                                              -- comes: where what lives off them is 6 levels above them
--                                                              -- or more), "auto" (... is 5 under them or higher), "always",
--                                                              -- "never" (the shortest); near the goal a way leaves them
--   Shy.Way.PATHS                                          -- those, as offered: { value, text, sub }
--   Shy.Way.Roads()                                        -- false where ways don't keep to roads now, else the mode
--   Shy.Way.Up(world)                                      -- the height (yards) of the floor the player is on, as
--                                                              -- followed (T.Saw); nil while not known there
--   Shy.Way.Levels(world, north, west)                    -- the levels there are at a place
--        -> ground, under, above          true for each there is a floor on (nil: nothing is known there)
--   Shy.Way.Danger(world, north, west)                     -- the level of what ordinarily lives round a place and
--                                                              -- attacks your side (0: nothing; nil: not known), and
--                                                              -- "weighed", "heavy" or "shunned" where that is 10, 15
--                                                              -- or 20 levels over you or more (false: less) (Roads)
--   Shy.Way.Ledge(world, north, west)                     -- true where a place has no floor under it and the floors
--                                                              -- round it stand well apart in height: a ledge over a drop,
--                                                              -- hopped down onto from the edge the way ends at
--   Shy.Way.Water(world, north, west)                      -- true where every floor at a place is swum, false
--                                                              -- where one is walked (a pier, a bridge); nil unknown
--   Shy.Way.Report()                                       -- what is kept and what it cost, as text
--
-- Bus: SHY_TERRAIN (why, world), when something that was being worked out is known, or what ways there are
-- changes: why "found" (ways worked out; world: theirs, where all were of one), "ground" (a world's ground came
-- in), "moves" (a fall slowed, water walked on, dead or alive, a door's key gained or lost), "roads" (kept to or not, a level gained),
-- "flights" (a flight point learned). world nil: any.
--
-- world: the game's own number for it (what C_Map.GetWorldPosFromMapPos gives first: 0 the Eastern
-- Kingdoms, 1 Kalimdor). north, west: yards, as that function's vector has them.
--
-- The ground is three-dimensional: the terrain and every building, bridge, tunnel and cave that stands
-- on it, and every tree, fence, tent and rock the game doesn't let anyone walk through. Where those are,
-- a spot has more than one floor (the street and the hall over it, the hill and the mine under it), each
-- with its own height and its own steps to the floors round it, and a way climbs a stair, goes down a
-- tunnel or round a fence as someone walking does.
--
-- nil means "not known", never "no way". A boat and a door that opens are not ground, so a caller falls
-- back on what it reckoned before (the straight line) rather than tell a player they can't get there. A door
-- that only a key opens is a wall, but for whoever can open it (Doors, below).

local Shy = Shy
local T = Shy.Way
-- T.data.nodes[world] = { col, row, cols, rows, shared = {}, tiles = { [n] = text } } (Way.lua)

local TILE = 1600 / 3          -- yards a tile
local NODES = 16               -- nodes a tile, each way
local SIZE = TILE / NODES      -- yards a node
local CELL = SIZE / 8          -- yards a cell: a node's place is one of its 8 by 8
local TICK = 0.25              -- seconds a link is kept to
local RECORD = 14              -- bytes a node: its place, what it is, a link to each of the eight round it, its level, its height (two)
                               -- and which of its place's cell's floors it stands on
local NO_NODE = 255
T.GROUND, T.UNDER, T.ABOVE = 0, 1, 2   -- the level a place is on: the ground, under it, a level up
T.NOWHERE = 3                          -- ... or on no floor that is known (over the roof of what is): no way is known there
-- What a node is: in water; reached from its body's heart; the heart reached from it; the body's
-- number (up to 15) times BODY; and rough. A body is ground that hangs together (a continent, an
-- island), its heart the most of it, where anywhere is walked to from anywhere. Off the heart are the
-- heights a cliff lets down from and not back up, and the hollows dropped into and not left. Rough: some
-- of the node can't be walked (a rock face, a ledge's edge), so a way goes through it from its place to
-- the next node's and is never drawn straight across it.
local SWUM, REACHED, LEAVES, BODY, ROUGH = 1, 2, 4, 8, 128
local WALK = 7                 -- yards a second, the quickest anyone goes on foot
local MOST = 30000             -- nodes one search looks at for a place it is asked from before the way is too far to work out
local WORN = 4 * MOST          -- nodes a search looks at in all before a place it hasn't reached yet is too far as well
-- The way someone is led along (lead: the trail, a route's legs) is worked out however long it is: more than the
-- longest walk on either continent (Booty Bay to Light's Hope Chapel looks at some 134,000).
local LONG = 200000
local HELD = 400000            -- nodes kept in all the searches together at the most (two of the longest, and room): Tier.KEPT once let be
local SEARCHES = 240           -- searches kept
local IDLE = 60                -- seconds a search is unasked before it may make room for another
local NOW = 1                  -- milliseconds a frame spent on answering at once what is asked in it
local BUDGET = 1.5             -- milliseconds a frame spent on what is left, at 60 frames a second (Tier.Shares)
local NEAR = 3                 -- nodes round a place with nowhere to stand in which one that has is looked for
local SLACK = 1.42             -- nodes: how much nearer two nodes' places can be than the nodes themselves (Guess)
-- The eight ways out of a node, north first and on round by east: rows grow southward, columns eastward.
local ROW = { -1, -1, 0, 1, 1, 1, 0, -1 }
local COL = { 0, 1, 1, 1, 0, -1, -1, -1 }
local BACK = { 5, 6, 7, 8, 1, 2, 3, 4 }
local LIFT = 9                 -- the way out of a node that is a lift's ride (search.via says where to)
local STRIDE = 4096            -- a node's number is its row * STRIDE + its column (a tier's: + its tier * Tier.SPAN)
local SPAN = 2 ^ 26            -- a heap's entry is a tier's rank * SPAN + its number
-- What is kept of a node in a search, as one number: the ticks from it to the goal * KEPT, the way out
-- of it that leads there * 2 (none at a goal), and 1 once it is done with.
local KEPT = 32
local PACE = SIZE / WALK / TICK * 0.97   -- ticks a node of straight line, a little under (Guess)
local SLOW = SIZE / WALK / TICK * 1.5    -- ticks a link to the next node takes at most where it is walked straight (Straight)

local byte, floor, ceil, sqrt, max = string.byte, math.floor, math.ceil, math.sqrt, math.max

local stats = { asked = 0, waited = 0, searches = 0, refused = 0, restarted = 0, nodes = 0, cells = 0, tiles = 0, ms = 0, broken = 0, unpackMs = 0, unpackMost = 0, closes = 0, closeMs = 0, closeMost = 0, shapeMost = 0, ins = 0, outs = 0,
	-- (Texts inflated; the longest single step of a search, and since the last mark. Reads: texts inflated and rows
	-- of a tile's lists read, for a search that looks at the stopwatch after one.)
	inflates = 0, stepMost = 0, stepMark = 0, reads = 0,
	-- (Asks by kind, for the report: a time, a way, a time worked out on the spot, a time as though a fall were slowed.)
	by = { seconds = 0, ways = 0, now = 0, supposing = 0 } }

-- A tile's text as the bytes it stands for: base64 of the bytes deflated; or, after a "~", of runs
-- deflated (a byte and how many times it comes, up to 255, pair after pair), for a tile that is mostly
-- the same byte over and over (open sea, open plain): the game won't inflate what grows that much. nil
-- for one that doesn't unpack.
local char, rep, concat = string.char, string.rep, table.concat
local runs = {}
local Rinsing                  -- (below: what was read is let go in time)
local function Unpacked(text)
	local inRuns = byte(text, 1) == 126
	local packed = C_EncodingUtil.DecodeBase64(inRuns and text:sub(2) or text)
	if not packed then return nil end
	local ok, out = pcall(C_EncodingUtil.DecompressString, packed, Enum.CompressionMethod.Deflate)
	if not ok or not out then
		stats.broken = stats.broken + 1
		return nil
	end
	if inRuns then
		wipe(runs)
		for at = 1, #out - 1, 2 do
			local value, times = byte(out, at, at + 1)
			runs[#runs + 1] = rep(char(value), times)
		end
		out = concat(runs)
	end
	stats.inflates, stats.reads = stats.inflates + 1, stats.reads + 1
	if Rinsing and not Rinsing.ticker then Rinsing.Arm() end
	return out
end

-- A tile's nodes as the string they are kept in, unpacked the first time it is asked for; false for a
-- tile with no ground. Then the tile's number (what the tables of tiles are keyed by). data.plain: the
-- tiles are kept unpacked already (a test's).
local function Tile(data, tileRow, tileCol)
	if tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return false end
	local index = tileRow * data.cols + tileCol + 1
	local open = data.open
	if not open then
		open = {}
		data.open = open
	end
	local tile = open[index]
	if tile == nil then
		local kept = data.tiles[index]
		-- A number is another tile's: many are the same (open sea).
		if type(kept) == "number" then kept = data.shared[kept] end
		if kept and not data.plain then kept = Unpacked(kept) end
		tile = (kept and #kept == NODES * NODES * RECORD) and kept or false
		open[index] = tile
		if tile then stats.tiles = stats.tiles + 1 end
	end
	return tile, index
end

-- The tile a node is in, where its record starts there, and the tile's number (nil for no ground).
local function Record(data, row, col)
	if row < 0 or col < 0 then return nil end
	local tile, index = Tile(data, floor(row / NODES), floor(col / NODES))
	if not tile then return nil end
	local at = ((row % NODES) * NODES + col % NODES) * RECORD
	if byte(tile, at + 1) == NO_NODE then return nil end
	return tile, at, index
end

-- The node a place is in: its row and column from the north-west corner of the world's first tile.
local function NodeAt(data, north, west)
	return floor((32 - data.row) * NODES - north / SIZE), floor((32 - data.col) * NODES - west / SIZE)
end

-- Where a node's place is, in yards north and west, and whether it is in water; then the level it is
-- on and its height in yards.
local function Place(data, row, col, tile, at)
	local place = byte(tile, at + 1)
	local swum = byte(tile, at + 2) % 2 == SWUM
	local north = (32 - data.row) * TILE - (row * 8 + floor(place / 8) + 0.5) * CELL
	local west = (32 - data.col) * TILE - (col * 8 + place % 8 + 0.5) * CELL
	return north, west, swum, byte(tile, at + 11), (byte(tile, at + 12) + byte(tile, at + 13) * 256 - 20000) / 2
end

-- Tiers ------------------------------------------------------------------------------------------
-- A node's ground at more than one height (a bridge over a moat, a road over a valley, a city inside the
-- mountain over it) is a tier for each height, each a place of its own with links of its own. A tier is
-- searched for by its key: its tier * Tier.SPAN + its node's number, so a node's tier 0 is the node's own
-- number, and ground of one tier a node (most of it) is searched as it always was. Tier 0 is the node's
-- record (RECORD) and its links to the tiers 0 round it; data.tiers, by tile: each node of more than one,
-- its number in the tile and how many, then ten bytes a tier (its place, what it is, its look, which floor
-- of its place's cell, its height, the low and the high of its span: two bytes each), then sixteen bytes,
-- the tier of each of its cells' floor 0 (two bits a cell, the first lowest); data.joins, by tile: every
-- other link, four bytes each (the node's number in the tile, its tier * data.tiered + the tier it leads
-- to, the way: 0 to 7 round by north, 8 its own node's other tier; the ticks); data.storeys, by tile: the
-- tiers of the floors over those floor 0s (Tier.Storeys). Ground kept without tiers is all tier 0.
-- (All on one table: the file's main chunk is at Lua's limit of 200 locals.)
local Tier = {
	NEWS = 1,                  -- seconds between two SHY_TERRAIN while more is being worked out (each has whoever listens
	                           -- work everything out again)
	SPAN = 2 ^ 24,             -- a tier's key: its tier * SPAN + its node's number
	JOIN = 11,                 -- the way out of a tier that is a link to another tier (search.via says where to)
	SLACK = 1.5,               -- yards: a floor this near a tier's span is on it
	UP_NEAR = 8,               -- yards: a floor this near the height a walk starts at is the one it starts on (Tier.At)
	BESIDE = 8,                -- yards: a floor this near one of the place's own is still that place (a step,
	                           -- a counter). The lake under a cliff is not
	UP_NEAR = 6,               -- yards: of a goal's floors, those this near the height it stands at are it
	-- A fall: down steeper than any slide (70 degrees, as the floors are made), or steeper than any stair
	-- (62) off an edge, from ground that isn't steep onto ground that isn't (a hillside is slid down
	-- unharmed). The same rule the ground's links were made by, where each yard of one costs a second. Up
	-- close, where the way is drawn and walked, each costs two (128ths): a narrow walkway's every step is
	-- dearer (TIGHT), and at one a second a way led down from Tyrande's balcony dropped 23 yards off the
	-- walkway's edge to save three seconds. Into deep water it costs nothing more (Stormwind's gryphon tower,
	-- into the canal).
	FALL_STRAIGHT = CELL * 1.8807, FALL_CORNER = CELL * 1.4142 * 1.8807, FALL_TICKS = 128,
	SLIDE_STRAIGHT = CELL * 2.7475, SLIDE_CORNER = CELL * 1.4142 * 2.7475,
	RECORD = 10,               -- bytes a tier of a node of more than one
	MAP = 16,                  -- bytes of a node's map of its cells' tiers
	floors = {},               -- (the floors at a place, as Tier.At finds them)
	into = {},                 -- (the links of a node, as Tier.Ins and Tier.Outs give them: read at once)
	intoToll = {},             -- (what each of those costs a search kept to the roads, Tier.Ins: by the link's second entry)
	empty = {},                -- (no tile read yet)
	QUARTERS = {},             -- (the bit of each quarter-cell in a floor's mask: 2 ^ (quarter), quarter 0 first)
}
for quarter = 0, 15 do Tier.QUARTERS[quarter + 1] = 2 ^ quarter end

-- A tile's tiers, read the first time: { text, [node's number in the tile] = where its count is }; false for
-- a tile with no node of more than one.
function Tier.Tile(data, tileRow, tileCol)
	local tiers = data.tiers
	if not tiers or tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return false end
	local index = tileRow * data.cols + tileCol + 1
	local opened = data.tiersOpen
	if not opened then
		opened = {}
		data.tiersOpen = opened
	end
	local open = opened[index]
	if open == nil then
		open = false
		local text = tiers[index]
		if text and not data.plain then text = Unpacked(text) end
		if text then
			open = { text = text }
			local at = 1
			while at < #text do
				local here, n = byte(text, at, at + 1)
				open[here] = at + 1
				at = at + 2 + n * Tier.RECORD + Tier.MAP
			end
		end
		opened[index] = open
	end
	return open
end

-- How many tiers a node has (0: no ground); for more than one, the tiers' text and where their count is.
function Tier.Of(data, row, col)
	if not Record(data, row, col) then return 0 end
	local open = Tier.Tile(data, floor(row / NODES), floor(col / NODES))
	local at = open and open[(row % NODES) * NODES + col % NODES]
	if not at then return 1 end
	return byte(open.text, at), open.text, at
end

-- A key's node, its row and column, and its tier.
function Tier.Node(key)
	local tier = floor(key / Tier.SPAN)
	local node = key - tier * Tier.SPAN
	return node, floor(node / STRIDE), node % STRIDE, tier
end

-- Where a key's place is: north, west, whether it is swum, its look, its height, and which floor of its
-- cell it is; then what it is (SWUM, REACHED, LEAVES, BODY, ROUGH). nil for no such tier.
function Tier.Place(data, key)
	local _, row, col, tier = Tier.Node(key)
	if tier == 0 then
		local tile, at = Record(data, row, col)
		if not tile then return nil end
		local north, west, swum, look, up = Place(data, row, col, tile, at)
		return north, west, swum, look, up, byte(tile, at + 14), byte(tile, at + 2)
	end
	local n, text, at = Tier.Of(data, row, col)
	if tier >= n then return nil end
	local from = at + 1 + tier * Tier.RECORD
	local place, what, look, which, low, high = byte(text, from, from + 5)
	return (32 - data.row) * TILE - (row * 8 + floor(place / 8) + 0.5) * CELL, (32 - data.col) * TILE - (col * 8 + place % 8 + 0.5) * CELL,
		what % 2 == SWUM, look, (low + high * 256 - 20000) / 2, which, what
end

-- What a key is: the byte of SWUM, REACHED, LEAVES, BODY and ROUGH (0 for no such tier).
function Tier.What(data, key)
	local _, row, col, tier = Tier.Node(key)
	if tier == 0 then
		local tile, at = Record(data, row, col)
		return tile and byte(tile, at + 2) or 0
	end
	local n, text, at = Tier.Of(data, row, col)
	if tier >= n then return 0 end
	return byte(text, at + 2 + tier * Tier.RECORD)
end

-- The tier a node of more than one has its cell's floor 0 on (cell: 0 to 63 in the node), by its map.
function Tier.Mapped(text, at, n, cell)
	local packed = byte(text, at + 1 + n * Tier.RECORD + floor(cell / 4))
	return floor(packed / 4 ^ (cell % 4)) % 4
end

-- A tile's tiers of the floors over its cells' floor 0s (data.storeys), read the first time: { text, [node's
-- number in the tile] = where its byte of floors is }; false for none. A node's is its number in the tile, a
-- byte with bit k - 1 set for each floor k some cell of it has, then sixteen bytes for each of those floors,
-- the lowest first: the tier of each cell's floor k, as the map has floor 0's.
function Tier.Storeys(data, tileRow, tileCol)
	local storeys = data.storeys
	if not storeys or tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return false end
	local index = tileRow * data.cols + tileCol + 1
	local opened = data.storeysOpen
	if not opened then
		opened = {}
		data.storeysOpen = opened
	end
	local open = opened[index]
	if open == nil then
		open = false
		local text = storeys[index]
		if text and not data.plain then text = Unpacked(text) end
		if text then
			open = { text = text }
			local at = 1
			while at < #text do
				local here, has = byte(text, at, at + 1)
				open[here] = at + 1
				local count = 0
				while has > 0 do
					count, has = count + has % 2, floor(has / 2)
				end
				at = at + 2 + count * Tier.MAP
			end
		end
		opened[index] = open
	end
	return open
end

-- The tier a node of more than one (row, col) has floor k (1 and up) of a cell (0 to 63 in the node) on, as
-- the ground tells it; nil where it tells none.
function Tier.Storey(data, row, col, k, cell)
	local open = Tier.Storeys(data, floor(row / NODES), floor(col / NODES))
	local at = open and open[(row % NODES) * NODES + col % NODES]
	if not at then return nil end
	local has = byte(open.text, at)
	if floor(has / 2 ^ (k - 1)) % 2 == 0 then return nil end
	local before = 0
	for bit = 0, k - 2 do before = before + floor(has / 2 ^ bit) % 2 end
	local packed = byte(open.text, at + 1 + before * Tier.MAP + floor(cell / 4))
	return floor(packed / 4 ^ (cell % 4)) % 4
end

-- The tier a node of more than one has a floor of `height` on, for ground that tells no floor's own
-- (Tier.Storey): the first whose span holds it (within SLACK), else the nearest (the first of those as near).
function Tier.Spanned(text, at, n, height)
	local best, gap
	for tier = 0, n - 1 do
		local from = at + 1 + tier * Tier.RECORD + 6
		local lowL, lowH, highL, highH = byte(text, from, from + 3)
		local low, high = (lowL + lowH * 256 - 20000) / 2, (highL + highH * 256 - 20000) / 2
		local off = max(low - height, height - high, 0)
		if off <= Tier.SLACK then return tier end
		if not gap or off < gap then best, gap = tier, off end
	end
	return best
end

-- A tile's links between tiers (data.joins), read the first time: { text, [node's number in the tile] = where
-- its records begin }; false for none. A record is four bytes: the node's number in the tile, its tier * many
-- + the tier it leads to, the way (0 to 7 round by north, 8 to another tier of the node), and the ticks. The
-- records are kept in the text they came in, in order of node: a node's are read where they lie. (What is
-- kept of a tile is its text and one number a node that has any, not a table a node.)
-- Lazy unpack of data.joins[index] only when Tier.Outs or open.text needs forward links;
-- Step and Tier.Ins read only data.ins[index] (offs/ins/insAt).
function Tier.JoinsOut(data, open)
	local index = open._index
	if not index then return end
	open._data, open._index = nil, nil
	setmetatable(open, nil)
	local text = data.joins and data.joins[index]
	if text and not data.plain then text = Unpacked(text) end
	if not text then
		open.text = ""
		return
	end
	local last, sorted = -1, true
	for at = 1, #text - 3, 4 do
		local here = byte(text, at)
		if here < last then
			sorted = false
			break
		end
		if here ~= last then open[here] = at end
		last = here
	end
	if not sorted then
		local records = {}
		for at = 1, #text - 3, 4 do records[#records + 1] = text:sub(at, at + 3) end
		table.sort(records, function(a, b) return byte(a) < byte(b) end)
		text = table.concat(records)
		for k = 0, 255 do open[k] = nil end
		last = -1
		for at = 1, #text - 3, 4 do
			local here = byte(text, at)
			if here ~= last then open[here] = at end
			last = here
		end
	end
	open.text = text
end
Tier.joinsMeta = { __index = function(self, key)
	if key == "text" and self._data then
		Tier.JoinsOut(self._data, self)
		return rawget(self, "text")
	end
end }
function Tier.Joins(data, tileRow, tileCol)
	local joins = data.joins
	if not joins or tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return false end
	local index = tileRow * data.cols + tileCol + 1
	local opened = data.joinsOpen
	if not opened then
		opened = {}
		data.joinsOpen = opened
	end
	local open = opened[index]
	if open == nil then
		open = false
		local size = (Tier.WINDOW * Tier.WINDOW * (data.tiered or 4) + 1) * 2
		local turned = data.ins and data.ins[index]
		if turned then
			if not data.plain then turned = Unpacked(turned) end
			if turned and #turned >= size and (#turned - size) % 2 == 0 then
				open = setmetatable({ offs = turned, ins = turned, insAt = size, _data = data, _index = index }, Tier.joinsMeta)
				stats.reads = stats.reads + 1
			end
		end
		if not open then
			local text = joins[index]
			if text and not data.plain then text = Unpacked(text) end
			if text then
				open = { text = text }
				local last = -1
				local sorted = true
				for at = 1, #text - 3, 4 do
					local here = byte(text, at)
					if here < last then
						sorted = false
						break
					end
					if here ~= last then open[here] = at end
					last = here
				end
				if not sorted then
					local records = {}
					for at = 1, #text - 3, 4 do records[#records + 1] = text:sub(at, at + 3) end
					table.sort(records, function(a, b) return byte(a) < byte(b) end)
					text = table.concat(records)
					open = { text = text }
					last = -1
					for at = 1, #text - 3, 4 do
						local here = byte(text, at)
						if here ~= last then open[here] = at end
						last = here
					end
				end
				open.offs, open.ins = Tier.InsOf(data, text)
				open.insAt = 0
				stats.reads = stats.reads + 1
			end
		end
		opened[index] = open
	end
	return open
end

-- A tile's links turned round, for Tier.Ins: by the tier each leads into (a slot: the tier's node's row and
-- column in the tile, -1 to NODES for the ring of nodes round it, times the tiers a node), two texts. offs:
-- two bytes a slot (and one past the last), where the slot's links begin in ins, counted in links; ins: two
-- bytes a link, the tier it leaves from * 16 + the way in (0 to 7 round by north, 8 the node's own other
-- tier: where it leaves from follows from those) and its ticks, each slot's as the records lie. Some 3 KB a
-- tile and 2 bytes a link, against the scan of nine nodes' records for every node looked at, which was a
-- third of what a search cost (a search's nodes mostly have links in: 8 a node where the ground is tiered).
-- (The order of a tier's links in changes nothing a search finds: each leads from a tier of its own, and the
-- heap gives them back by rank and key, however they went in. A city's tile has 6,000 links: two passes
-- over them, and no more.)
Tier.WINDOW = NODES + 2
do
	local counts, cursor, parts, slotOf = {}, {}, {}, {}
	-- (The slot of the tier 0 a record's link leads into, by its node and its way: node * 16 + way. Worked out
	-- once for the number of tiers a node may have: read a record a time, it was most of reading a tile.)
	local into, intoFor = {}, nil
	function Tier.InsOf(data, text)
		local many, window = data.tiered or 4, Tier.WINDOW
		if intoFor ~= many then
			intoFor = many
			for here = 0, NODES * NODES - 1 do
				for way = 0, 15 do
					local toRow, toCol = floor(here / NODES) + 1, here % NODES + 1
					if way < 8 then toRow, toCol = toRow + ROW[way + 1], toCol + COL[way + 1] end
					into[here * 16 + way] = (toRow * window + toCol) * many + 1
				end
			end
		end
		local slots = window * window * many
		for slot = 1, slots do counts[slot] = 0 end
		local size = #text
		local records = 0
		for at = 1, size - 3, 4 do
			local here, tiers, way = byte(text, at, at + 2)
			local slot = into[here * 16 + way] + tiers % many
			counts[slot] = counts[slot] + 1
			records = records + 1
			slotOf[records] = slot
		end
		local run = 0
		for slot = 1, slots + 1 do
			parts[slot * 2 - 1], parts[slot * 2] = run % 256, (run - run % 256) / 256
			cursor[slot] = run
			run = run + (slot <= slots and counts[slot] or 0)
		end
		local offs = char(unpack(parts, 1, (slots + 1) * 2))
		-- (Each link into its slot, as the records lie.)
		local record = 0
		for at = 2, size - 2, 4 do
			local tiers, way, ticks = byte(text, at, at + 2)
			record = record + 1
			local slot = slotOf[record]
			local place = cursor[slot]
			cursor[slot] = place + 1
			parts[place * 2 + 1], parts[place * 2 + 2] = (tiers - tiers % many) / many * 16 + way, ticks
		end
		-- Build in 4000-byte chunks for string.char using a reusable scratch array.
		local pieces, pn, n = Tier.joinPieces, 0, run * 2
		if not pieces then
			pieces = {}
			Tier.joinPieces = pieces
		end
		for from = 1, n, 4000 do
			pn = pn + 1
			pieces[pn] = char(unpack(parts, from, from + 3999 < n and from + 3999 or n))
		end
		return offs, concat(pieces, "", 1, pn)
	end
end

-- The links out of a node (a key), into `list` as { to key, ticks, ... }: how many entries.
function Tier.Outs(data, key, list)
	local _, row, col, tier = Tier.Node(key)
	local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
	local joins = Tier.Joins(data, tileRow, tileCol)
	if joins and joins._index then Tier.JoinsOut(data, joins) end
	local n = 0
	local at = joins and joins[(row - tileRow * NODES) * NODES + col - tileCol * NODES]
	if at then
		local text, here, many, span = joins.text, byte(joins.text, at), data.tiered or 4, Tier.SPAN
		local size = #text
		while at + 3 <= size do
			local this, tiers, way, ticks = byte(text, at, at + 3)
			if this ~= here then break end
			if floor(tiers / many) == tier then
				n = n + 2
				list[n - 1] = tiers % many * span + (way == 8 and row * STRIDE + col or (row + ROW[way + 1]) * STRIDE + col + COL[way + 1])
				list[n] = ticks
			end
			at = at + 4
		end
	end
	return n
end

-- The links into a node (a key), into `list` as { from key, ticks, ... }: how many entries. They are kept
-- with the node they leave from: this one (to another of its tiers) or one of the eight round it.
-- search, tolls, tollList: for a search kept to the roads (its tiles of tolls, Tier.Tolls), what a step off
-- each link's tier costs (1 or Tier.ROAD_OFF) into tollList[n], beside the link's ticks.
function Tier.Ins(data, key, list, search, tolls, tollList)
	local tier = floor(key / Tier.SPAN)
	local node = key - tier * Tier.SPAN
	local row, col = floor(node / STRIDE), node % STRIDE
	local many, span = data.tiered or 4, Tier.SPAN
	-- (The links in are kept with the node they leave from: this one or one of the eight round it, in this
	-- tile or, at a tile's edge, one beside it.)
	local firstRow, lastRow = floor((row - 1) / NODES), floor((row + 1) / NODES)
	local firstCol, lastCol = floor((col - 1) / NODES), floor((col + 1) / NODES)
	local window = Tier.WINDOW
	local free = search and search.free
	local n = 0
	for tileRow = firstRow, lastRow do
		for tileCol = firstCol, lastCol do
			local joins = Tier.Joins(data, tileRow, tileCol)
			if joins then
				-- (The tier's slot in the tile's turned-round links: Tier.InsOf.)
				local slot = ((row - tileRow * NODES + 1) * window + col - tileCol * NODES + 1) * many + tier
				local a, b, c, d = byte(joins.offs, slot * 2 + 1, slot * 2 + 4)
				local ins, insAt = joins.ins, joins.insAt
				local first, last = insAt + (a + b * 256) * 2 + 1, insAt + (c + d * 256) * 2
				local tollTile
				if search and last >= first then
					local index = tileRow * data.cols + tileCol + 1
					tollTile = tolls[index] or Tier.TollTile(search, index)
				end
				for at = first, last, 2 do
					local from, ticks = byte(ins, at, at + 1)
					local way = from % 16
					local fromRow, fromCol = row, col
					if way < 8 then fromRow, fromCol = row - ROW[way + 1], col - COL[way + 1] end
					local fromNode, fromTier = fromRow * STRIDE + fromCol, floor(from / 16)
					n = n + 2
					list[n - 1] = fromTier * span + fromNode
					list[n] = ticks
					if tollTile then
						-- (The link leaves from a node of this tile: its byte of tolls, as Tier.TollOf reads it.)
						local bits = byte(tollTile, (fromRow - tileRow * NODES) * NODES + fromCol - tileCol * NODES + 1)
						local isFree
						if free.r then
							local dr, dc = fromRow - free.r, fromCol - free.c
							isFree = dr * dr + dc * dc <= free.r2
						else
							isFree = free[fromNode]
						end
						tollList[n] = (isFree or (fromTier == 0 and bits % 2 == 1) or (fromTier > 0 and (floor(bits / 2) % 2 == 1
							or floor(bits / 2 ^ (1 + fromTier)) % 2 == 1))) and 1 or Tier.ROAD_OFF
					end
				end
			end
		end
	end
	return n
end

-- What a key is, apart from wet: its body's number (0 for a pocket of ground too small for one), whether
-- it is reached from that body's heart, and whether the heart is reached from it.
local function What(data, key)
	local what = Tier.What(data, key)
	return floor(what / BODY) % 16, floor(what / REACHED) % 2 == 1, floor(what / LEAVES) % 2 == 1
end

-- What a key is, as one number for the rule below: its body's number * 4, + 2 where it is reached from
-- the heart, + 1 where the heart is reached from it.
local function Kind(data, key)
	local body, reached, leaves = What(data, key)
	return body * 4 + (reached and 2 or 0) + (leaves and 1 or 0)
end

-- Whether the ground itself lets there be a way from a node of one kind to a node of another.
local function Walks(kind, toKind)
	local body = floor(kind / 4)
	if body ~= floor(toKind / 4) then return false end
	if body == 0 then return true end
	local reached, leaves = floor(kind / 2) % 2 == 1, kind % 2 == 1
	local toReached, toLeaves = floor(toKind / 2) % 2 == 1, toKind % 2 == 1
	-- Down to the heart, across it and off its far edge: a way for sure.
	if leaves and toReached then return true end
	-- A height nothing climbs to, from somewhere that isn't one; or out of a hollow nothing leaves.
	if reached and not toReached then return false end
	if toLeaves and not leaves then return false end
	return true
end

-- Whether there can be a way from one node to another: false where the ground itself says there is none,
-- and no lift leads round that (data.liftKinds: the kinds of each lift's two ends, a pair after pair; a
-- lift joins a mesa to the plain under it). What a kind gets to by walking and riding is worked out once
-- (data.liftReach[kind]: the kinds got to).
-- (Walks, on the way to a lift: two pockets of ground (body 0) are never taken for one. Walks can't tell them
-- apart, and through a lift with an end on one every pocket of the world was joined to everything: someone on
-- a rock had every search run its whole reach for them.)
local function Hops(kind, toKind)
	if kind < 4 and toKind < 4 then return false end
	return Walks(kind, toKind)
end
local function Joined(data, key, toKey)
	local toKind = Kind(data, toKey)
	if Tier.Reaches(data, Kind(data, key), toKind) then return true end
	-- (A ride out of the node itself: a door's lever in a tunnel too small to be a body. Joined as where it leads.)
	local rides = data.liftOut and data.liftOut[key]
	for index = 1, rides and #rides or 0 do
		if Tier.Reaches(data, Kind(data, rides[index]), toKind) then return true end
	end
	return false
end
-- The same by kinds (Kind): whether walking and riding lifts gets from ground of one kind to ground of another.
function Tier.Reaches(data, kind, toKind)
	if Walks(kind, toKind) then return true end
	local ends = data.liftKinds
	if not ends then return false end
	local reach = data.liftReach[kind]
	if not reach then
		reach = { [kind] = true }
		local grew = true
		while grew do
			grew = false
			for index = 1, #ends - 1, 2 do
				local a, b = ends[index], ends[index + 1]
				for got in pairs(reach) do
					if not reach[b] and Hops(got, a) then reach[b], grew = true, true end
					if not reach[a] and Hops(got, b) then reach[a], grew = true, true end
				end
			end
		end
		data.liftReach[kind] = reach
	end
	for got in pairs(reach) do
		if Hops(got, toKind) then return true end
	end
	return false
end

-- The node to start or end at for a place: its own, or the nearest round it with somewhere to stand.
local function Stand(data, north, west)
	local row, col = NodeAt(data, north, west)
	if Record(data, row, col) then return row, col end
	local best, bestRow, bestCol
	for reach = 1, NEAR do
		for dr = -reach, reach do
			for dc = -reach, reach do
				if max(dr < 0 and -dr or dr, dc < 0 and -dc or dc) == reach then
					local tile, at = Record(data, row + dr, col + dc)
					if tile then
						local n, w = Place(data, row + dr, col + dc, tile, at)
						local far = (n - north) ^ 2 + (w - west) ^ 2
						if not best or far < best then best, bestRow, bestCol = far, row + dr, col + dc end
					end
				end
			end
		end
		if best then return bestRow, bestCol end
	end
end
Tier.Stand = Stand

-- Lifts --------------------------------------------------------------------------------------------
-- A lift is no ground: it is a thing that moves, and the game's files don't say where one stands. The
-- mesa over the plain and the city under the ruins are walked between by riding one. A lift is known
-- where someone rode it: on this account (noticed as it happens, "Riding a lift" below, and kept in
-- ShyWayDB.lifts) or by whoever rode it before the ground shipped (Data\Lifts.lua). Each joins the node
-- at its foot to the node at its head, both ways, in the seconds a ride took with the wait for it.
-- T.data.lifts[world] = { footNorth, footWest, headNorth, headWest, seconds, ... }

local liftsKnown = 0           -- how many lifts have been learned: a world's are worked out again when it grows

-- A world's lifts as links: data.liftsAt[key] = { key, ticks, key, ticks, ... }; and the kinds of tier
-- each joins (data.liftKinds, for Joined: the ground alone no longer says two places aren't). A lift's
-- foot is on the tier of the lowest floor there, its head on the highest's.
-- A door a key opens is joined the same way, for whoever can open it (Doors, below): its two sides at their
-- heights. One with a lever is joined for anyone from the lever's side, that way only: you pull it and walk
-- through. (data.liftsFor counts the doors opened too: a key gained or lost works them out again.)
local function Lifts(world, data)
	local learned = T.Saved().lifts
	local shipped = T.data.lifts[world]
	local version = liftsKnown + (learned and #learned or 0) + (shipped and #shipped or 0) * 1000 + (Tier.doorsSerial or 0) * 1000000
	if data.liftsFor == version then return end
	data.liftsFor = version
	-- (out[key]: the keys a node's rides lead to. A pocket of ground with one is no dead end: Joined, Pocket.Places.)
	local at, any, kinds, out = {}, false, {}, {}
	local ground = Tier.GroundOf(world, data)
	local function Join(footNorth, footWest, headNorth, headWest, seconds, footUp, headUp, oneWay)
		local footRow, footCol = Stand(data, footNorth, footWest)
		local headRow, headCol = Stand(data, headNorth, headWest)
		if not footRow or not headRow then return end
		local foot = Tier.At(data, ground, footRow, footCol, footNorth, footWest, footUp or "low")
		local head = Tier.At(data, ground, headRow, headCol, headNorth, headWest, headUp or "high")
		if foot == head then return end
		kinds[#kinds + 1], kinds[#kinds + 2] = Kind(data, foot), Kind(data, head)
		local ticks = max(1, floor(seconds / TICK + 0.5))
		at[foot], at[head] = at[foot] or {}, at[head] or {}
		local down, up = at[foot], at[head]
		-- (A node's list: the nodes that lead to it. One way, the foot leads to the head only.)
		if not oneWay then down[#down + 1], down[#down + 2] = head, ticks end
		up[#up + 1], up[#up + 2] = foot, ticks
		out[foot] = out[foot] or {}
		out[foot][#out[foot] + 1] = head
		if not oneWay then
			out[head] = out[head] or {}
			out[head][#out[head] + 1] = foot
		end
		any = true
	end
	if shipped then
		for index = 1, #shipped - 4, 5 do Join(shipped[index], shipped[index + 1], shipped[index + 2], shipped[index + 3], shipped[index + 4]) end
	end
	-- A lift learned in play counts only where a lift's model stands (Tier.LiftAt).
	for _, lift in ipairs(learned or {}) do
		if lift[1] == world and Tier.LiftAt(world, lift[2], lift[3]) then Join(lift[2], lift[3], lift[4], lift[5], lift[6]) end
	end
	local doors = T.data.doors and T.data.doors[world]
	for index = 1, doors and #doors - Tier.DOOR + 1 or 0, Tier.DOOR do
		if Tier.Opens(doors[index + 7], doors[index + 8]) then
			Join(doors[index], doors[index + 1], doors[index + 3], doors[index + 4], doors[index + 6], doors[index + 2], doors[index + 5])
		elseif doors[index + 9] > 0 then
			-- (From the lever's side to the other: the lever's own side first.)
			local from = doors[index + 9] == 1 and index or index + 3
			local to = doors[index + 9] == 1 and index + 3 or index
			Join(doors[from], doors[from + 1], doors[to], doors[to + 1], doors[index + 6] + Tier.LEVER, doors[from + 2], doors[to + 2], true)
		end
	end
	data.liftsAt, data.liftKinds, data.liftReach, data.liftOut = any and at or nil, any and kinds or nil, {}, any and out or nil
end

-- Doors ------------------------------------------------------------------------------------------
-- A door the server sets down closed across a way, that a key opens (the gates between Loch Modan and the
-- Searing Gorge), is a wall in the ground. Whoever holds its key, or picks a lock that hard, is joined
-- through it as by a lift (Lifts, above). Data\Doors.lua: T.data.doors[world] = { north, west, height of one
-- side, the same of the other, seconds through, the key, the Lockpicking it takes (0: none), the side a lever
-- opens it from for anyone (1, 2; 0: none), the lever's north and west, ... }; T.data.picking: the skill line
-- that picks a lock. SHY_TERRAIN "moves" when the doors you can open change.
Tier.DOOR = 12                 -- numbers a door
Tier.LEVER = 5                 -- seconds to step to a door's lever and pull it
Tier.doorsSerial = 0           -- counts the changes to the doors you can open
Tier.doorsHeld = nil           -- which doors you could open when last looked (Tier.Doorways)

-- Whether you hold a key: in the bags, or on the keyring.
function Tier.HasKey(item)
	if C_Item.GetItemCount(item) > 0 then return true end
	local ring = Enum.BagIndex.Keyring
	for slot = 1, C_Container.GetContainerNumSlots(ring) do
		if C_Container.GetContainerItemID(ring, slot) == item then return true end
	end
	return false
end

-- Your Lockpicking, with what adds to it (0: none).
function Tier.Picking()
	local line = T.data.picking
	local info = line and C_SkillInfo.GetSkillLineInfoByID(line)
	if not info then return 0 end
	return (info.rank or 0) + (info.modifier or 0)
end

-- Whether you can open a door of this key and lock, as last looked (Tier.Doorways).
function Tier.Opens(key, pick)
	local held = Tier.doorsHeld
	return held ~= nil and (held[key] == true or (pick > 0 and held.picking >= pick))
end

-- Looks again at the keys the doors take, and at your Lockpicking where `skills` (it changes only with the skill
-- lines: a loot reads the keys alone). True if the doors you can open changed: the searches are worked out
-- again (Lifts), and SHY_TERRAIN "moves" said.
function Tier.Doorways(skills)
	local all = T.data.doors
	if not all or next(all) == nil then return false end
	local held = Tier.doorsHeld or { picking = 0 }
	local was = Tier.doorsHeld and Tier.DoorsSaid(held) or nil
	if skills then held.picking = Tier.Picking() end
	for _, doors in pairs(all) do
		for index = 1, #doors - Tier.DOOR + 1, Tier.DOOR do
			local key = doors[index + 7]
			held[key] = Tier.HasKey(key)
		end
	end
	Tier.doorsHeld = held
	local now = Tier.DoorsSaid(held)
	if now == (was or 0) then return false end
	Tier.doorsSerial = Tier.doorsSerial + 1
	return true
end

-- The doors you can open, as one number: a bit a door.
function Tier.DoorsSaid(held)
	local said, bit = 0, 1
	for _, doors in pairs(T.data.doors) do
		for index = 1, #doors - Tier.DOOR + 1, Tier.DOOR do
			if held[doors[index + 7]] == true or (doors[index + 8] > 0 and held.picking >= doors[index + 8]) then said = said + bit end
			bit = bit * 2
		end
	end
	return said
end

-- True if a lift's model stands at a place. T.data.liftRooms lists them by world: north low, north high,
-- west low, west high. A ride noticed in play is only a lift there. A mine under a hill was once taken
-- for one. true if the rooms aren't known.
function Tier.LiftAt(world, north, west)
	local rooms = T.data.liftRooms
	if not rooms then return true end
	local list = rooms[world]
	for at = 1, list and #list - 3 or 0, 4 do
		if north >= list[at] and north <= list[at + 1] and west >= list[at + 2] and west <= list[at + 3] then return true end
	end
	return false
end

-- Slowed falls -----------------------------------------------------------------------------------
-- A mage's Slow Fall, a priest's Levitate, the Skyborne's Walk on Air: who can fall slowly is a glide away
-- from what lies far below a cliff. Data\Falls.lua has the spells as the client does (each: the spell, the
-- seconds it lasts, the level it is learned at, its reagent, its cooldown, and the spells that do away
-- with the reagent); each world's data.drops the drops, kept with their landings' tiles (five bytes a
-- drop: the landing node in its tile, the way back to where it is fallen from + 128 each way, how far down
-- in twos of yards, the ticks it takes). A drop is gone by only as deep as a fall that can be slowed now
-- is safe: `speed` yards a second while it lasts (FALL_MARGIN of it), and `safe` yards after.
-- (T.data.falls: Way.lua's until Data\Falls.lua loads.)
local FALL = 10                -- the way out of a node that is a drop (search.via says where to)
Tier.FALL_MARGIN = 0.9
local fallDeep, fallSpell, fallSet = 0, nil, nil   -- yards a drop may be now (0: none) and by which spell; set: as T.SetFall says
-- A glide steered on the way down (the Skyborne's Walk on Air; a spell row's seventh field) comes down where
-- a fall that isn't steered can't: nearly straight under the cliff, or bent round what is in the straight
-- line's way. Such a drop (+128 on its depth) is gone by only as deep as a glide can be had now.
local glideDeep, glideSpell, glideSet = 0, nil, nil
-- And who can walk on water (a shaman's Water Walking, a priest's Levitate: T.data.falls.water) swims
-- nowhere: water is walked at a runner's pace, so a lake is crossed where the way round it is longer.
local waterOn, waterSpell, waterSet = false, nil, nil
local WATER = 4.7222 / 7       -- what a swum link takes, walked on the water: a swimmer's pace over a runner's

-- Whether a spell that slows a fall can be cast now: known, its reagent in the bags or done away with,
-- and off its cooldown (a global cooldown is none). cooldown: its own, in seconds (the data's); a spell
-- with none is never kept back. In a fight the game keeps a cooldown's length secret: what it says
-- outright (on the global cooldown or not) is taken, and where it says nothing the last answer stands.
-- A change here drops every search kept, so it must not turn with each spell cast.
local Usable
do
	local last = {}          -- spell -> the last answer, for when the game says nothing
	function Usable(spell, reagent, waivers, cooldown)
		if not C_SpellBook.IsSpellKnown(spell) then return false end
		if reagent > 0 and C_Item.GetItemCount(reagent) == 0 then
			local waived = false
			for _, waiver in ipairs(waivers) do
				local aura = C_UnitAuras.GetPlayerAuraBySpellID(waiver)
				if C_SpellBook.IsSpellKnown(waiver) or (not issecretvalue(aura) and aura ~= nil) then
					waived = true
					break
				end
			end
			if not waived then return false end
		end
		if cooldown == 0 then return true end
		local info = C_Spell.GetSpellCooldown(spell)
		local usable = true
		if info and info.isActive and not info.isOnGCD then
			if not issecretvalue(info.duration) then
				usable = info.duration <= 1.5
				-- (Looked at again when it is over: the game says so of no spell in particular, at times.)
				if not usable and not issecretvalue(info.startTime) then
					local over = info.startTime + info.duration
					if not Tier.wake or over < Tier.wake then Tier.wake = over end
				end
			elseif info.isOnGCD == nil then
				usable = last[spell] ~= false
			else
				usable = false
			end
		end
		last[spell] = usable
		return usable
	end
end

-- How deep a drop may be now, and by which spell: the deepest of the slowed falls that can be had; then
-- the same of those that are steered.
local function FallDeep()
	local falls, deepest, by, glide, glider = T.data.falls, 0, nil, 0, nil
	-- (Whether a fall may be slowed at all, now or as reagents and cooldowns come and go: the searches note
	-- every drop they look at only then, Step.)
	Tier.mayFall = fallSet ~= nil or glideSet ~= nil
	for _, each in ipairs(falls.spells) do
		local spell, seconds, reagent, waivers, steered = each[1], each[2], each[4], each[6], each[7] == 1
		if C_SpellBook.IsSpellKnown(spell) then Tier.mayFall = true end
		if Usable(spell, reagent, waivers, each[5]) then
			local deep = floor(falls.speed * seconds * Tier.FALL_MARGIN + falls.safe)
			if deep > deepest then deepest, by = deep, spell end
			if steered and deep > glide then glide, glider = deep, spell end
		end
	end
	if fallSet then deepest, by = fallSet, nil end
	if glideSet then glide, glider = glideSet, nil end
	return deepest, by, glide, glider
end

-- Whether water can be walked on now, and by which spell.
local function WaterWalk()
	if waterSet ~= nil then return waterSet, nil end
	for _, each in ipairs(T.data.falls.water or {}) do
		if Usable(each[1], each[4], each[6], each[5]) then return true, each[1] end
	end
	return false, nil
end

-- The drops that land at a key, as entries first to last of a list: { from key, yards down, ticks, steered,
-- ... }; a tile's are read the first time one of its nodes is asked for, into one list for the tile, each
-- landing's together ([landing] = where its run begins * 65536 + where it ends). data.falls: six bytes a
-- drop, kept with its landing's tile (the landing node in its tile, the tier fallen from * data.tiered +
-- the tier landed on, the way back to where it is fallen from, rows and columns + 128, how far down, the
-- ticks); ground kept without tiers has data.drops, the same but for the tiers (all 0).
-- (index: the key's tile's number, where the caller has it from Record.)
local function DropsTo(data, key, index)
	local falls = data.falls or data.drops
	if not falls then return nil end
	local DROP_RUN = 1048576
	data.dropsOpen = data.dropsOpen or {}
	local open = index and data.dropsOpen[index]
	if open == nil then
		local width = data.falls and 6 or 5
		local _, row, col = Tier.Node(key)
		local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
		if tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return nil end
		index = tileRow * data.cols + tileCol + 1
		open = data.dropsOpen[index]
		if open == nil then
			open = false
			local text = falls[index]
			if text and not data.plain then text = Unpacked(text) end
			if text then
				-- Two passes: count drops per landing, allocate the flat list once, then fill each run.
				local many, span = data.tiered or 4, Tier.SPAN
				open = {}
				local list, n = nil, 0
				for pass = 1, 2 do
					for at = 1, #text - width + 1, width do
						local here, tiers, dr, dc, deep, ticks
						if width == 6 then
							here, tiers, dr, dc, deep, ticks = byte(text, at, at + 5)
						else
							here, dr, dc, deep, ticks = byte(text, at, at + 4)
							tiers = 0
						end
						local spot = (tileRow * NODES + floor(here / NODES)) * STRIDE + tileCol * NODES + here % NODES
						local landing = tiers % many * span + spot
						if pass == 1 then
							open[landing] = (open[landing] or 0) + 4
						else
							local where = open[landing]
							local put = where % DROP_RUN
							list[put], list[put + 1], list[put + 2], list[put + 3] = floor(tiers / many) * span + spot + (dr - 128) * STRIDE + dc - 128,
								deep % 128 * 4, ticks, deep >= 128
							open[landing] = where + 4
						end
					end
					if pass == 1 then
						for landing, entries in pairs(open) do
							open[landing] = (n + 1) * DROP_RUN + n + 1
							n = n + entries
						end
						list = table.create(n)
					end
				end
				-- Now where each run begins * DROP_RUN + where its last entry begins.
				for landing, where in pairs(open) do open[landing] = where - 4 end
				open.list = list
				stats.reads = stats.reads + 1
			end
			data.dropsOpen[index] = open
			stats.drops = (stats.drops or 0) + 1
		end
	end
	local at = open and open[key]
	if not at then return nil end
	local last = at % DROP_RUN
	return open.list, (at - last) / DROP_RUN, last
end

-- Whether a search holds as it is where a fall may now be slowed `deep` yards (and steered `glide`): every
-- drop it looked at would be gone down, or not, as it was. It noted the deepest gone down and the shallowest
-- not, of each kind (search.uPass, uSkip; gPass, gSkip for those steered), where a fall could be slowed at
-- all when it began (search.noted); else it is begun again.
function Tier.DeepHolds(pass, skip, dropping, limit)
	if pass and not (dropping and pass <= limit) then return false end
	return not (skip and dropping and skip <= limit)
end
function Tier.Deep(search, deep, glide)
	if not search.noted then return false end
	local dropping = deep > 0 or glide > 0
	return Tier.DeepHolds(search.uPass, search.uSkip, dropping, deep)
		and Tier.DeepHolds(search.gPass, search.gSkip, dropping, glide)
end

-- The search --------------------------------------------------------------------------------------
-- A* from the goals backward over the links that lead to them, steered toward the node that asks. A
-- search is kept with all it has found (CostAt), so it answers for any node it is done with, and
-- is steered anew and carried on for one it isn't.

-- The least ticks there can be between two nodes: the straight line walked. A node's place may be
-- anywhere in it, so two nodes' places are up to SLACK nodes nearer than the nodes are; and a link is
-- kept to the tick, which may be half of one under. Guessing over would find a way that is not the
-- quickest.
local function Guess(row, col, toRow, toCol)
	local far = sqrt((row - toRow) ^ 2 + (col - toCol) ^ 2) - SLACK
	return far > 0 and floor(far * PACE) or 0
end

-- The heap: a plain array of entries, the least first; heap.n of them. (Popped where it is searched, Step and
-- CloseStep, in place.)
local function Push(heap, entry)
	local at = heap.n + 1
	heap.n = at
	while at > 1 do
		local up = floor(at / 2)
		local above = heap[up]
		if above <= entry then break end
		heap[at] = above
		at = up
	end
	heap[at] = entry
end

-- What a search keeps of a node (ticks * KEPT + way * 2 + 1 once done with), or nil; and keeping it. Every reader and
-- writer goes through these two (Step has them inline). It is kept in chunks, one for each row of a tile's nodes
-- on one tier: NODES slots, false where nothing is kept. A node's key is tier * Tier.SPAN + row * STRIDE + col, so
-- its slot is its key % NODES + 1, and its chunk is found by its key less its slot. A row with nothing kept yet
-- reads as Tier.EMPTY, never written into: a write there takes a chunk first.
local function CostAt(search, node)
	local slot = node % NODES + 1
	return search.chunks[node - slot][slot] or nil
end
local function SetCost(search, node, value)
	local slot = node % NODES + 1
	local key = node - slot
	local chunk = search.chunks[key]
	if chunk == Tier.EMPTY then chunk = Tier.Chunk(search, key) end
	chunk[slot] = value
end
-- The chunks are lent from a pool and given back the frame after their search is let go (whatever still holds
-- it reads it till then; then it keeps nothing). So are the tables that hold them, and the heaps. The pool keeps
-- MOST chunks; past that they are let go. (4096 chunks is about 1.3 MB.)
Tier.pool = { n = 0, kits = {}, cooling = {}, MOST = 4096, made = 0 }
Tier.KITS = 16
Tier.EMPTY = {}
for slot = 1, NODES do Tier.EMPTY[slot] = false end
Tier.ROWS = { __index = function() return Tier.EMPTY end }
-- Shared read-only sentinels assigned to dropped searches after their tables return to the pool.
Tier.DEAD_CHUNKS, Tier.DEAD_HEAP, Tier.DEAD_EMPTY = setmetatable({}, Tier.ROWS), { n = 0 }, {}
-- (Where each way's neighbour's record is in a tile's text, from the node's own.)
Tier.AT = {}
for way = 1, 8 do Tier.AT[way] = (ROW[way] * NODES + COL[way]) * RECORD end
function Tier.Chunk(search, key)
	local pool, chunk = Tier.pool, nil
	if pool.n > 0 then
		chunk = pool[pool.n]
		pool[pool.n] = nil
		pool.n = pool.n - 1
	else
		-- (Made its size at once: grown a slot at a time, it threw away as much again.)
		chunk = table.create(NODES)
		for slot = 1, NODES do chunk[slot] = false end
		pool.made = pool.made + 1
	end
	search.chunks[key] = chunk
	return chunk
end
-- A search's tables: what holds its chunks, its heap, and where its links in lead (via, steered). The ones a
-- larger search grew are lent first, so a long search finds room it doesn't have to grow.
function Tier.Lend()
	Tier.Cool()
	local kits = Tier.pool.kits
	local kit = kits[#kits]
	if kit then
		kits[#kits] = nil
		return kit.chunks, kit.heap, kit.via, kit.steered
	end
	return setmetatable({}, Tier.ROWS), { n = 0 }, {}, {}
end
-- (Let go: given back the frame after.)
function Tier.Unlend(search)
	if search.cooledAt then return end
	search.cooledAt = GetTime()
	local cooling = Tier.pool.cooling
	cooling[#cooling + 1] = search
end
-- A search let go gives its tables back, until the stopwatch reads `till` (looked at every Tier.BACK things
-- given). A long one holds thousands of chunks: given back all at once, that held up the search begun after it
-- by many milliseconds. Returns true once all are back.
Tier.BACK = 64
function Tier.Back(search, till)
	local pool, map, every = Tier.pool, search.chunks, Tier.BACK
	local given = 0
	-- (Taken out as they are walked, which a walk allows; a walk begun again goes on from what is left.)
	for key, chunk in next, map do
		given = given + 1
		if given % every == 0 and debugprofilestop() >= till then return false end
		map[key] = nil
		if pool.n < pool.MOST then
			-- (Its NODES (16) slots written out: half the work of a loop, for thousands of chunks a long search.)
			chunk[1] = false; chunk[2] = false; chunk[3] = false; chunk[4] = false
			chunk[5] = false; chunk[6] = false; chunk[7] = false; chunk[8] = false
			chunk[9] = false; chunk[10] = false; chunk[11] = false; chunk[12] = false
			chunk[13] = false; chunk[14] = false; chunk[15] = false; chunk[16] = false
			pool.n = pool.n + 1
			pool[pool.n] = chunk
		end
	end
	local heap = search.heap
	local n = heap.n
	while n > 0 do
		given = given + 1
		if given % every == 0 and debugprofilestop() >= till then
			heap.n = n
			return false
		end
		heap[n], n = nil, n - 1
	end
	heap.n = 0
	local via, steered = search.via, search.steered
	for key in pairs(via) do
		given = given + 1
		if given % every == 0 and debugprofilestop() >= till then return false end
		via[key] = nil
	end
	for key in pairs(steered) do
		given = given + 1
		if given % every == 0 and debugprofilestop() >= till then return false end
		steered[key] = nil
	end
	return true
end
-- What was let go before this frame, given back to the pool: for `ms` (Tier.COOL_MS), the rest at the next call.
-- Returns true once nothing is left to give back now.
Tier.COOL_MS = 1
function Tier.Cool(ms)
	local pool = Tier.pool
	local cooling, now = pool.cooling, GetTime()
	local index, till = 1, debugprofilestop() + (ms or Tier.COOL_MS)
	while cooling[index] do
		local search = cooling[index]
		if search.cooledAt ~= now then
			if not Tier.Back(search, till) then return false end
			-- (Kept in order of the size they grew to, the largest last; past KITS the smallest is let go.)
			local kits = pool.kits
			local kit, at = { chunks = search.chunks, heap = search.heap, via = search.via, steered = search.steered, size = search.looked },
				#kits + 1
			while at > 1 and kits[at - 1].size > kit.size do
				kits[at] = kits[at - 1]
				at = at - 1
			end
			kits[at] = kit
			if #kits > Tier.KITS then table.remove(kits, 1) end
			search.chunks, search.heap, search.via, search.steered = Tier.DEAD_CHUNKS, Tier.DEAD_HEAP, Tier.DEAD_EMPTY, Tier.DEAD_EMPTY
			cooling[index] = cooling[#cooling]
			cooling[#cooling] = nil
		else
			index = index + 1
		end
	end
	return true
end
-- Each node a search keeps something of, with it: for node, have in Tier.Costs(search).
function Tier.Costs(search)
	local map = search.chunks
	local key, chunk, slot = nil, nil, NODES
	return function()
		while true do
			slot = slot + 1
			if slot > NODES then
				key, chunk = next(map, key)
				if not key then return nil end
				slot = 1
			end
			local have = chunk[slot]
			if have then return key + slot, have end
		end
	end
end
-- The ticks from a node to the search's goal, once the search is done with that node.
local function Known(search, node)
	local have = CostAt(search, node)
	if have and have % 2 == 1 then return floor(have / KEPT) end
end

-- The same, once it is sure to be the quickest; else nil. The guess is never over, but it can run ahead of the
-- links between two nodes whose places lie close, so a node done with while the search was steered at another
-- place may still have a quicker way through what is left to look at. It is sure once nothing left could lead
-- there quicker: the search done, or the node taken off the heap while steered at it, or, steered at it, the
-- least of what is left no less than its ticks. (Sure once, sure for good: what is kept only grows quicker where
-- a way into a cut-off spot comes in, Pocket.Enter, which forgets them. Tier.SURE_MOST kept a search: past that
-- they are forgotten, and one asked again is made sure again.)
Tier.SURE_MOST = 512
function Tier.Proven(search, node)
	local sure = search.sure
	if not sure[node] then
		if sure.n >= Tier.SURE_MOST then
			wipe(sure)
			sure.n = 0
		end
		sure[node], sure.n = true, sure.n + 1
	end
end
local function Sure(search, node)
	local ticks = Known(search, node)
	if not ticks or search.done or search.sure[node] then return ticks end
	if search.ranked == node then
		local least = search.heap[1]
		if not least or least >= ticks * SPAN then
			Tier.Proven(search, node)
			return ticks
		end
	end
end

-- Whether a search has more to do for the tier it is steered toward. (Not steered anywhere: nothing, until it is.)
local function Wanted(search)
	return search.toKey ~= nil and not search.done and not search.far and not Sure(search, search.toKey)
end

-- Looks at up to `nodes` tiers more. (A tier is looked at by its key: a node's tier 0 by its number.)
-- (The heap is popped and pushed here in place, heap.n kept in `hn` meanwhile; what is kept of a tier,
-- ticks * KEPT + the rest, is taken apart by arithmetic, not floor: in the game a call costs far more than
-- a sum. A link is looked at only where it could make a way quicker: its ticks are the least it can come
-- to, but on the water, where it is at least 1, and the toll of the roads only adds.)
local function Step(search, nodes, till)
	local data, chunks, heap = search.data, search.chunks, search.heap
	local toRow, toCol = search.toRow, search.toCol
	local target = search.toKey
	-- (How many nodes the place it is steered at may cost before it is too far: Steer.)
	local reach = search.reach or MOST
	local tierSpan, join, joined, window, many = Tier.SPAN, Tier.JOIN, data.joins ~= nil, Tier.WINDOW, data.tiered or 4
	local roads, free, roadOff = search.roads, search.free, Tier.ROAD_OFF
	local fr, fc, fr2 = free and free.r, free and free.c, free and free.r2
	-- (Kept to the roads: what a step onto a tier 0 costs, a byte a node by tile, Tier.TollTile.)
	local tolls = roads and Tier.Tolls(search)
	local deep, glide = search.fall, search.glide
	local dropping = (deep > 0 or glide > 0) and (data.falls or data.drops) ~= nil
	-- (The drops looked at: those a fall may go down now, and, where one may be slowed at all, every one,
	-- noted: Tier.Deep.)
	local hasDrops, dropsOpen = (data.falls or data.drops) ~= nil and (dropping or search.noted == true), data.dropsOpen
	local water, via = search.water, search.via
	local byte, sqrt, max, Record, TollTile, What = byte, sqrt, max, Record, Tier.TollTile, Tier.What
	local ROW, COL, BACK, KEPT, SPAN, STRIDE, SLACK, PACE = ROW, COL, BACK, KEPT, SPAN, STRIDE, SLACK, PACE
	local AT, EMPTY = Tier.AT, Tier.EMPTY
	-- (Walled off: no step from ground as dangerous as search.wall, a byte of its tile, Tier.DangerTile. search.limit:
	-- the ticks past which a way is too long to be taken, Tier.Guarded. The rank of what is left only grows.)
	local wall, calm, DangerTile = search.wall, search.calm, Tier.DangerTile
	local cr, cc, cr2 = calm and calm.r, calm and calm.c, calm and calm.r2
	local walls = wall and Tier.Dangers(search)
	local limit = search.limit and (search.limit + 1) * SPAN
	local hn = heap.n
	local looked = 0
	-- (The place steered at, done with already: sure once the least left is no less than its ticks. Sure.)
	local sureAt
	if target and search.ranked == target then
		local have = CostAt(search, target)
		if have and have % 2 == 1 then sureAt = (have - have % KEPT) / KEPT * SPAN end
	end
	-- Check the frame deadline after any tile unpack/parse.
	local read = till and stats.reads
	while looked < nodes do
		if read and stats.reads ~= read then
			if debugprofilestop() >= till then break end
			read = stats.reads
		end
		if hn == 0 then
			search.done = true
			break
		end
		if sureAt and heap[1] >= sureAt then
			Tier.Proven(search, target)
			break
		end
		if limit and heap[1] >= limit then
			search.far = true
			break
		end
		-- (Pop: the least, and the last sunk from the top.)
		local top, last = heap[1], heap[hn]
		heap[hn] = nil
		hn = hn - 1
		if hn > 0 then
			local at = 1
			while true do
				local down = at + at
				if down > hn then break end
				local child = heap[down]
				if down < hn then
					local right = heap[down + 1]
					if right < child then down, child = down + 1, right end
				end
				if child >= last then break end
				heap[at] = child
				at = down
			end
			heap[at] = last
		end
		local node = top % SPAN
		-- (Where it is kept: CostAt, inline.)
		local slotN = node % NODES + 1
		local chunkN = chunks[node - slotN]
		local have = chunkN[slotN]
		if have % 2 == 0 then
			chunkN[slotN] = have + 1
			looked = looked + 1
			local sofar = (have - have % KEPT) / KEPT
			local base = node % tierSpan
			local col = base % STRIDE
			local row = (base - col) / STRIDE
			-- (The node's own tile: its eight neighbours are mostly in it, read from its text with no lookup.)
			local tile0, at0, index0 = Record(data, row, col)
			local wall0 = wall and tile0 and (walls[index0] or DangerTile(search, index0))
			-- (Walking on water: whether this tier is swum, for the links into it that are.)
			local wet = false
			if water then wet = What(data, node) % 2 == SWUM end
			-- (Kept to the roads: what a step onto or off this tier costs, Tier.Toll.)
			local toll, tollTile0
			if roads then
				if tile0 then
					-- (Its tile's byte of tolls: bit 1 its tier 0, bit 2 safe, bit 2 ^ (1 + k) its tier k a level up.)
					tollTile0 = tolls[index0] or TollTile(search, index0)
					local tier, bits = (node - base) / tierSpan, byte(tollTile0, at0 / RECORD + 1)
					local baseFree = fr and ((row - fr) * (row - fr) + (col - fc) * (col - fc) <= fr2) or (not fr and free[base])
					toll = (baseFree or (tier == 0 and bits % 2 == 1) or (tier > 0 and (floor(bits / 2) % 2 == 1 or floor(bits / 2 ^ (1 + tier)) % 2 == 1)))
						and 1 or roadOff
				else
					toll = Tier.Toll(search, node)
				end
			end
			-- The links from the tiers 0 round it, into a tier 0.
			if node == base then
				-- (lc: the slot in its row's chunk, from 1. Inside: all eight are in its own tile.)
				local inRow, inCol = row % NODES, slotN
				local inside = tile0 and inRow > 0 and inRow < NODES - 1 and inCol > 1 and inCol < NODES
				for way = 1, 8 do
					local dr, dc = ROW[way], COL[way]
					local nr, nc = row + dr, col + dc
					local tile, at, index
					local lc = inCol + dc
					if inside then
						tile, at, index = tile0, at0 + AT[way], index0
					else
						local lr = inRow + dr
						if tile0 and lr >= 0 and lr < NODES and lc > 0 and lc <= NODES then
							tile, at, index = tile0, at0 + AT[way], index0
						else
							tile, at, index = Record(data, nr, nc)
							lc = nc % NODES + 1
						end
					end
					if tile then
						-- The link that leads here from there.
						local back = BACK[way]
						local link = byte(tile, at + 2 + back)
						if link > 0 then
							local next = nr * STRIDE + nc
							local key = next - lc
							local chunk = chunks[key]
							local had = chunk[lc]
							-- A tier done with is looked at again when a quicker way from it turns up: the
							-- guess can run ahead of the links between two nodes whose places lie close.
							if not had or (sofar + (water and 1 or link) + 1) * KEPT <= had then
								if tile == tile0 and byte(tile0, at + 1) == NO_NODE then link = 0 end
								-- Walked on the water: a swum link at a runner's pace (half of it where one end is the shore).
								if water and link > 0 then
									local wetThere = byte(tile, at + 2) % 2 == SWUM
									if wet or wetThere then link = max(1, floor(link * ((wet and wetThere) and WATER or (1 + WATER) / 2) + 0.5)) end
								end
								-- (Tier.Toll of the tier there: its tile's byte.)
								if roads and link > 0 then
									local isFree = fr and ((nr - fr) * (nr - fr) + (nc - fc) * (nc - fc) <= fr2) or (not fr and free[next])
									local there = (isFree or byte(index == index0 and tollTile0 or tolls[index] or TollTile(search, index), at / RECORD + 1) % 2 == 1)
										and 1 or roadOff
									link = link * (toll + there) / 2 + 0.5
									link = link - link % 1
									if link < 1 then link = 1 end
								end
								if wall and link > 0 then
									local isCalm = cr and ((nr - cr) * (nr - cr) + (nc - cc) * (nc - cc) <= cr2) or (not cr and calm[next])
									if not isCalm and byte(index == index0 and wall0 or walls[index] or DangerTile(search, index), at / RECORD + 1) >= wall then
										link = 0
									end
								end
								local reached = sofar + link
								if link > 0 and (not had or (reached + 1) * KEPT <= had) then
									if chunk == EMPTY then chunk = Tier.Chunk(search, key) end
									chunk[lc] = reached * KEPT + back * 2
									local dr, dc = nr - toRow, nc - toCol
									local far = sqrt(dr * dr + dc * dc) - SLACK
									if far > 0 then
										far = far * PACE
										reached = reached + far - far % 1
									end
									-- (Push: risen from the end.)
									local entry, up = reached * SPAN + next, hn + 1
									hn = up
									while up > 1 do
										local parent = (up - up % 2) / 2
										local above = heap[parent]
										if above <= entry then break end
										heap[up] = above
										up = parent
									end
									heap[up] = entry
								end
							end
						end
					end
				end
			end
			-- Every other link into it (from another tier, or to one): kept with the tiles of the node it leads
			-- from, this one or one round it. The way out of there is JOIN, and where it leads is in search.via.
			if joined then
				local into, intoToll = Tier.into, Tier.intoToll
				-- (A node inside its tile, the tile's links read: its links in are the tile's own, read here where
				-- they lie, as Tier.Ins reads them, with no call and no tile looked up; and each one's toll from the
				-- same tile's bytes. Else Tier.Ins lists them, with their tolls.)
				local first, last, ins, listed = 1, 0, nil, false
				local inRow, inCol = row % NODES, col % NODES
				if tile0 and inRow > 0 and inRow < NODES - 1 and inCol > 0 and inCol < NODES - 1 then
					local opened = data.joinsOpen
					local joins = opened and opened[index0]
					if joins then
						local slot = ((inRow + 1) * window + inCol + 1) * many + (node - base) / tierSpan
						local a, b, c, d = byte(joins.offs, slot * 2 + 1, slot * 2 + 4)
						local insAt = joins.insAt
						ins, first, last = joins.ins, insAt + (a + b * 256) * 2 + 1, insAt + (c + d * 256) * 2
					elseif joins == nil then
						listed, last = true, Tier.Ins(data, node, into, roads and search, tolls, intoToll)
					end
				else
					listed, last = true, Tier.Ins(data, node, into, roads and search, tolls, intoToll)
				end
				for index = first, last, 2 do
					local next, link, fromRow, fromCol, tier
					if listed then
						next, link = into[index], into[index + 1]
					else
						local from
						from, link = byte(ins, index, index + 1)
						local way = from % 16
						fromRow, fromCol = row, col
						if way < 8 then fromRow, fromCol = row - ROW[way + 1], col - COL[way + 1] end
						tier = (from - way) / 16
						next = tier * tierSpan + fromRow * STRIDE + fromCol
					end
					local slot = next % NODES + 1
					local chunk = chunks[next - slot]
					local had = chunk[slot]
					if (not had or (sofar + ((water and link > 0) and 1 or link) + 1) * KEPT <= had)
						and not (wall and Tier.DangerAt(search, next % tierSpan) >= wall) then
						if water then
							local wetThere = What(data, next) % 2 == SWUM
							if wet or wetThere then link = max(1, floor(link * ((wet and wetThere) and WATER or (1 + WATER) / 2) + 0.5)) end
						end
						if roads then
							local there
							if listed then
								there = intoToll[index + 1]
							else
								local bits = byte(tollTile0, (fromRow - row + inRow) * NODES + fromCol - col + inCol + 1)
								local fromFree = fr and ((fromRow - fr) * (fromRow - fr) + (fromCol - fc) * (fromCol - fc) <= fr2) or (not fr and free[next % tierSpan])
								there = (fromFree or (tier == 0 and bits % 2 == 1) or (tier > 0 and (floor(bits / 2) % 2 == 1
									or floor(bits / 2 ^ (1 + tier)) % 2 == 1))) and 1 or roadOff
							end
							link = link * (toll + there) / 2 + 0.5
							link = link - link % 1
							if link < 1 then link = 1 end
						end
						local reached = sofar + link
						if not had or (reached + 1) * KEPT <= had then
							if chunk == EMPTY then chunk = Tier.Chunk(search, next - slot) end
							chunk[slot] = reached * KEPT + join * 2
							via[next] = node
							local from = next % tierSpan
							local fromCol = from % STRIDE
							local dr, dc = (from - fromCol) / STRIDE - toRow, fromCol - toCol
							local far = sqrt(dr * dr + dc * dc) - SLACK
							if far > 0 then
								far = far * PACE
								reached = reached + far - far % 1
							end
							local entry, up = reached * SPAN + next, hn + 1
							hn = up
							while up > 1 do
								local parent = (up - up % 2) / 2
								local above = heap[parent]
								if above <= entry then break end
								heap[up] = above
								up = parent
							end
							heap[up] = entry
						end
					end
				end
			end
			-- A lift that leads here from another tier (lifts go both ways): the way out of there is
			-- LIFT, and where it leads is kept in search.via.
			local ride = search.lifts and search.lifts[node]
			if ride then
				heap.n = hn
				for index = 1, #ride, 2 do
					local next = ride[index]
					local reached = sofar + ride[index + 1]
					local had = CostAt(search, next)
					if not had or reached < floor(had / KEPT) then
						SetCost(search, next, reached * KEPT + LIFT * 2)
						via[next] = node
						local from = next % tierSpan
						Push(heap, (reached + Guess(floor(from / STRIDE), from % STRIDE, toRow, toCol)) * SPAN + next)
					end
				end
				hn = heap.n
			end
			-- A drop that lands here from over a cliff, no deeper than a fall can be slowed now: the way out
			-- of there is FALL, and where it leads is kept in search.via. (Every drop looked at is noted, gone
			-- down or not, the deepest and the shallowest of each: Tier.Deep. Most nodes have none: their tile's
			-- drops are looked up here, with no call.)
			local drops = hasDrops and dropsOpen and index0 and dropsOpen[index0]
			if hasDrops and (drops == nil or (drops and drops[node])) then
				local falls, first, last = DropsTo(data, node, index0)
				dropsOpen = data.dropsOpen
				if falls then
					heap.n = hn
					for index = first, last, 4 do
						local steered, depth = falls[index + 3], falls[index + 1]
						local gone = dropping and depth <= (steered and glide or deep)
						if steered then
							if gone then
								if not search.gPass or depth > search.gPass then search.gPass = depth end
							elseif not search.gSkip or depth < search.gSkip then
								search.gSkip = depth
							end
						elseif gone then
							if not search.uPass or depth > search.uPass then search.uPass = depth end
						elseif not search.uSkip or depth < search.uSkip then
							search.uSkip = depth
						end
						if gone then
							local next = falls[index]
							local reached = sofar + falls[index + 2]
							local had = CostAt(search, next)
							if not had or reached < floor(had / KEPT) then
								SetCost(search, next, reached * KEPT + FALL * 2)
								via[next] = node
								search.steered[next] = steered or nil
								local from = next % tierSpan
								Push(heap, (reached + Guess(floor(from / STRIDE), from % STRIDE, toRow, toCol)) * SPAN + next)
							end
						end
					end
					hn = heap.n
				end
			end
			-- (Taken off the heap while steered at it: nothing left leads there quicker.)
			if node == target then
				if search.ranked == target then Tier.Proven(search, target) end
				break
			end
			if search.spent + looked >= reach then
				search.far = true
				-- (With the reach it was too far for: a walk led along from there has more.)
				if target then
					local farFrom = search.farFrom
					if not farFrom then
						farFrom = {}
						search.farFrom = farFrom
					end
					farFrom[target] = reach
				end
				-- (Led along, and its whole reach wasn't enough from here: nor is it from near here. Tier.Spent.)
				if reach >= LONG then Tier.Spend(search, toRow, toCol) end
				break
			end
		end
	end
	heap.n = hn
	search.looked = search.looked + looked
	search.spent = search.spent + looked
	stats.nodes = stats.nodes + looked
end

-- Steers a search toward another tier: what is still to look at is ranked anew by how near it is.
-- A search is asked from many places (the player, the stop before, a flight master), and each has MOST
-- tiers of its own to be found in: one too far to work out leaves the next as free as the first. Only
-- once the search has looked at WORN in all is a place it hasn't reached too far as well.
-- (The heap is ranked anew where it stands: no new table for every place asked. A place too far is looked
-- at no more, and the heap stays ranked for the place it was, search.ranked, which toRow and toCol name.)
-- A walk led along that is too far even for its whole reach (LONG) is too far from near there as well: the search
-- looks at the same ground from the goal out whichever of those places it is steered at. So where one gave up is
-- kept, by its goal, apart from the search (which may be let go and begun again): asked from within AGAIN nodes of
-- there, the answer is "far" with nothing looked at. Walked on past that, toward the goal or away, it is worked
-- out anew. (Without it a search was begun anew at every node walked, 200,000 nodes each.)
Tier.AGAIN = 30
Tier.spent = { n = 0 }
function Tier.Spend(search, row, col)
	local spent = Tier.spent
	local at = spent[search.key]
	if not at then
		-- (Seldom more than a few: the lot let go rather than grow.)
		if spent.n >= 64 then
			wipe(spent)
			spent.n = 0
		end
		at = {}
		spent[search.key], spent.n = at, spent.n + 1
	end
	at.row, at.col = row, col
end
-- (What can be walked changed, a lift, a fall, the roads kept to: nothing is too far for having been so before.)
function Tier.Unspend()
	wipe(Tier.spent)
	Tier.spent.n = 0
end
function Tier.Spent(search, key)
	local at = Tier.spent[search.key]
	if not at then return false end
	local _, row, col = Tier.Node(key)
	return (row - at.row) ^ 2 + (col - at.col) ^ 2 <= Tier.AGAIN * Tier.AGAIN
end
local function Steer(search, key)
	if search.toKey == key then return end
	search.toKey, search.steeredAt = key, GetTime()
	search.spent = 0
	-- The reach is the asking's, not the search's: the way someone is led along (search.leading, set for that one
	-- asking) is worked out however long, and anything else asked of the same search stays within MOST nodes a
	-- place and WORN in all, as of any other. A place too far for the short reach isn't for the long one.
	local led = search.leading
	local short = search.farFrom and search.farFrom[key]
	search.reach = led and LONG or MOST
	search.far = (short ~= nil and (not led or short >= LONG)) or search.looked >= (led and LONG or WORN) or (led and Tier.Spent(search, key)) or false
	if search.far or search.ranked == key then return end
	search.ranked = key
	local _, row, col = Tier.Node(key)
	search.toRow, search.toCol = row, col
	local heap, chunks, tierSpan = search.heap, search.chunks, Tier.SPAN
	local n = 0
	-- Mark already-ranked open nodes in place with (-1 - have) to deduplicate the heap without a scratch table.
	for index = 1, heap.n do
		local node = heap[index] % SPAN
		local slot = node % NODES + 1
		local chunk = chunks[node - slot]
		local have = chunk[slot]
		if have % 2 == 0 then
			chunk[slot] = -1 - have
			n = n + 1
			local base = node % tierSpan
			local bc = base % STRIDE
			local dr, dc = (base - bc) / STRIDE - row, bc - col
			local far = sqrt(dr * dr + dc * dc) - SLACK
			local g = far > 0 and far * PACE or 0
			heap[n] = ((have - have % KEPT) / KEPT + g - g % 1) * SPAN + node
		end
	end
	for index = 1, n do
		local node = heap[index] % SPAN
		local slot = node % NODES + 1
		local chunk = chunks[node - slot]
		chunk[slot] = -1 - chunk[slot]
	end
	Tier.Heapify(heap, n)
end

-- A heap's first n entries put in heap order, the rest let go: from the last parent up, each sinks below the
-- lesser of its children.
function Tier.Heapify(heap, n)
	for index = n + 1, heap.n do heap[index] = nil end
	heap.n = n
	for start = floor(n / 2), 1, -1 do
		local at, entry = start, heap[start]
		while true do
			local down = at * 2
			if down > n then break end
			local child = heap[down]
			if down < n and heap[down + 1] < child then
				down = down + 1
				child = heap[down]
			end
			if entry <= child then break end
			heap[at] = child
			at = down
		end
		heap[at] = entry
	end
end

-- The searches kept: by their goal (one goal: a number; several: a text), and by a caller's goals table.
local searches, count = {}, 0
local byGoals = setmetatable({}, { __mode = "k" })
local pending = {}             -- [search] = true: has more to do for whoever asked last
local closePending = {}        -- [job] = true: a search up close (below) with more to do for whoever asked last
local CloseStep                -- (below)
-- Places the nodes don't stand for (below): their ways in and out, found floor by floor.
--   ROUND: nodes round a place in which they are looked for. SPARE: 64ths of a second past the nearest
--   that another is still taken. WAYS: the most taken. MOST: floors looked at before giving up.
local Pocket = { ROUND = 6, SPARE = 10 * 64, WAYS = 6, MOST = 20000, ins = {}, kept = 0, pending = {}, places = {}, fixed = {}, fine = {},
	rode = {} }
local driver = CreateFrame("Frame")
driver:Hide()

local function Drop(search)
	searches[search.key] = nil
	pending[search] = nil
	if search.job then closePending[search.job] = nil end
	-- (Its goals still going in: its planter is let go with it, paused where it was.)
	if search.plant then Tier.Halt(search.plant) end
	search.dropped = true
	count = count - 1
	Tier.Unlend(search)
	-- Wake waiters only if not mid-settle, or if a waiter was waiting directly on this dropped search.
	if next(Tier.waiting) ~= nil then
		local wake = not Tier.settling
		if not wake then
			for _, entry in pairs(Tier.waiting) do
				if entry.on == search then
					wake = true
					break
				end
			end
		end
		if wake then
			Tier.settled = true
			driver:Show()
		end
	end
end

-- Makes room for one more search; false when everything kept was asked for a moment ago. lead: for the
-- way someone is being led along now, which is never refused: the least lately asked makes room.
local function Room(lead)
	local held, now = 0, GetTime()
	for _, search in pairs(searches) do held = held + search.looked end
	while count >= SEARCHES or held >= HELD do
		-- Evict walled searches first, then idle finished searches, and active/wanted searches only as a last resort.
		local oldest, walled, active
		for _, search in pairs(searches) do
			if search.wall then
				if not walled or Tier.Sooner(walled, search, true) then walled = search end
			elseif pending[search] or Tier.Wanted(search, now) then
				if not active or Tier.Sooner(active, search, true) then active = search end
			elseif not oldest or Tier.Sooner(oldest, search, true) then
				oldest = search
			end
		end
		if walled and (lead or now - walled.asked >= IDLE or not oldest) then oldest = walled end
		if not oldest and lead then oldest = active end
		if not oldest or (not lead and now - oldest.asked < IDLE) then
			stats.refused = stats.refused + 1
			return false
		end
		held = held - oldest.looked
		Drop(oldest)
	end
	return true
end

-- The search for a world's goals: { north, west, ... }. nil for no ground under any of them. Each goal is
-- reached on any tier of its node a floor round it is on (Tier.Goals).
-- level: the goals are on that level and their nodes on another (a cave under the hill its node stands
-- for, too small a one to be a tier of its own: Pocket.Split): each is gone into by its ways in on that
-- level, as a pocket is, not to its node. on: only the tiers of that look count (Tier.Levelled).
local nowhere = {}             -- [key] = true: goals with no ground under them
local frame, spent             -- the frame being answered in, and its milliseconds spent on asks so far
-- A search refused for want of room is asked for again (T.Ask answers "working"). After WAIT seconds of that it
-- is given room as a led one is: the search least lately asked makes way. So a refusal ends, however full the
-- room stays. (by: when each key was first refused; let go all at once past KEPT. first: the earliest of them, for
-- T.Work, which asks again those waiting to be told.)
Tier.Room = { WAIT = 1, KEPT = 64, by = {}, n = 0 }
-- free: the goals' surroundings (Tier.Free) a search for the same goals made already, shared.
local function Begin(data, key, goals, lead, level, world, on, up, free)
	if nowhere[key] then return nil end
	-- (An ask that only looks up what is held begins nothing: no answer yet, T.AskWay. For its frame only.)
	if Tier.lookOnly == GetTime() then
		Tier.refused = true
		return nil
	end
	-- (Room first: a search refused builds nothing to throw away, and one is asked again every pulse.)
	local wait = Tier.Room
	local since = wait.by[key]
	-- (Asked on the spot, Tier.now: answered on the spot, never refused.)
	if not Room(lead or Tier.now or (since ~= nil and GetTime() - since >= wait.WAIT)) then
		if not since then
			if wait.n >= wait.KEPT then
				wipe(wait.by)
				wait.n, wait.first = 0, nil
			end
			wait.by[key], wait.n = GetTime(), wait.n + 1
			wait.first = wait.first or GetTime()
		end
		Tier.refused = true
		return nil
	end
	if since then
		wait.by[key], wait.n = nil, wait.n - 1
		if wait.n == 0 then wait.first = nil end
	end
	local chunks, heap, via, steered = Tier.Lend()
	local search = { data = data, key = key, chunks = chunks, heap = heap, goalAt = {}, sure = { n = 0 }, looked = 0, spent = 0, asked = GetTime(),
		toRow = -1, toCol = -1, lifts = data.liftsAt, via = via, fall = fallDeep, glide = glideDeep, steered = steered, water = waterOn, level = level,
		noted = Tier.mayFall == true }
	-- (Kept to the roads: Tier.Toll.)
	local kept = Tier.Kept()
	local shipped = Tier.RoadsOf(world, data)
	local roads = kept and shipped
	-- (What lives round each place, for the character's side; nil where the world tells nothing of it.)
	local side = shipped and shipped.levels and shipped.levels[UnitFactionGroup("player") or ""]
	if side and next(side) == nil then side = nil end
	-- (Only where it's dangerous: by what lives there. A world that tells nothing of it: everywhere for whoever
	-- asked to be kept to them there ("auto"), nowhere as it comes ("high": nothing is known to be too high).)
	local lives = roads and kept ~= "always" and side
	-- (The goals' surroundings, read only: one table for the roads and the danger both.)
	if roads and (lives or kept ~= "high") then
		free = free or Tier.Free(data, goals)
		search.roads, search.free = roads, free
		-- (search.me: the level from which what lives there is a danger: ROAD_NEAR under the character's, or as it
		-- comes ROAD_ABOVE over it. Never under 1: a 0 is nothing living there.)
		if lives then search.lives, search.me = lives, Tier.Danger(kept) end
	end
	-- (Danger, for Tier.Guarded: nothing for a ghost. The floor: the worst the goals stand among.)
	if side and not Tier.dead then
		local mine = UnitLevel("player") or 1
		free = free or Tier.Free(data, goals)
		search.danger, search.dangerRoads, search.calm = side, shipped, free
		search.weigh, search.heavy, search.shun = mine + Tier.WEIGH_ABOVE, mine + Tier.HEAVY_ABOVE, mine + Tier.SHUN_ABOVE
		local least = Tier.CALM
		for index = 1, #goals - 1, 2 do
			local row, col = NodeAt(data, goals[index], goals[index + 1])
			local tile = row >= 0 and col >= 0 and floor(col / NODES) < shipped.cols
				and Tier.LivesTile(shipped, side, floor(row / NODES) * shipped.cols + floor(col / NODES) + 1)
			if tile then least = max(least, Tier.DangerCode(search, byte(tile, (row % NODES) * NODES + col % NODES + 1))) end
		end
		search.dangerFloor = least
		search.begun = { goals = { unpack(goals) }, lead = lead, level = level, world = world, on = on, up = up }
	end
	-- The goals go in (Tier.Sow). Where that runs past the frame's share (a city's floors read for the first time),
	-- the search is kept and they go on in turns: it answers "working" meanwhile.
	search.plant = { fn = Tier.Sow, after = Tier.Sown, failed = Tier.Unsown, search = search,
		goals = search.begun and search.begun.goals or { unpack(goals) }, level = level, on = on, up = up,
		ground = world and Tier.GroundOf(world, data) }
	searches[key] = search
	count = count + 1
	stats.searches = stats.searches + 1
	Rinsing.Arm()
	-- (Which was begun when: of searches asked for at the same moment, T.Work serves the latest begun first.)
	Tier.begun = (Tier.begun or 0) + 1
	search.serial = Tier.begun
	-- (Asked on the spot: all of them now.)
	Tier.Run(search.plant, Tier.now)
	if search.nowhere then return nil end
	return search
end

-- Each goal of a search on the tiers round it (Tier.Goals), or to be gone into as a pocket (search.off). Run in a
-- planter (Tier.Run): it pauses between goals, and in Pocket.Joined, once its turn is out.
function Tier.Sow(plant)
	local search = plant.search
	local data = search.data
	local goals, level, on, up, ground = plant.goals, plant.level, plant.on, plant.up, plant.ground
	for index = 1, #goals, 2 do
		if index > 1 then Tier.Pause() end
		local row, col = Stand(data, goals[index], goals[index + 1])
		if row and level then
			local off = search.off or {}
			search.off = off
			off[#off + 1], off[#off + 2], off[#off + 3], off[#off + 4], off[#off + 5] = (index + 1) / 2, goals[index], goals[index + 1], row, col
		elseif row then
			local keys, reached = Tier.Goals(data, ground, row, col, goals[index], goals[index + 1], on, up), false
			for _, node in ipairs(keys) do
				if not search.goalAt[node] then
					search.goalAt[node] = (index + 1) / 2
					SetCost(search, node, 0)
					Push(search.heap, node)
				end
				reached = reached or select(2, What(data, node))
			end
			-- (A place whose tiers the heart doesn't reach: a cave under a hill, a pocket. Its ways in: Pocket.)
			if not reached then
				local off = search.off or {}
				search.off = off
				off[#off + 1], off[#off + 2], off[#off + 3], off[#off + 4], off[#off + 5] = (index + 1) / 2, goals[index], goals[index + 1], row, col
			end
		end
	end
end

-- Its goals in: one with no ground under any is let go (nowhere).
function Tier.Sown(plant)
	local search = plant.search
	search.plant = nil
	if search.heap.n == 0 and not search.off then
		nowhere[search.key], search.nowhere = true, true
		stats.searches = stats.searches - 1
		Drop(search)
	end
end
-- (An error sowing them: the search goes, and answers nothing.)
function Tier.Unsown(plant)
	local search = plant.search
	search.plant, search.nowhere = nil, true
	Drop(search)
end

-- Work that can run long the first time a place is looked at (a city's floors read): run in a planter, a thread
-- of its own, it pauses once its turn is out (Tier.Pause) and goes on at the next ask or in the frames' share
-- (T.Work). A task: fn(task) does it, after(task) once it is done, failed(task) after an error. A planter keeps a
-- job of its own for Pocket.Joined, which a paused one holds on to. Those done with are kept for the next.
Tier.planters, Tier.turns, Tier.taskList, Tier.closeList = {}, {}, {}, {}   -- turns: [task] = true while it goes on in turns
function Tier.ByOrder(a, b) return a._seq < b._seq end
Tier.PLANT_LEAST = 0.5               -- ms a task gets when asked, the frame's share spent or not
function Tier.Planter()
	local job = {}
	for name, value in pairs(Pocket.joinJob) do job[name] = value end
	job.near, job.heap, job.wanted = {}, { n = 0 }, {}
	job.goalKeys, job.goalSeen, job.goalMine, job.goalHeights = {}, {}, {}, {}
	local planter = { job = job }
	planter.thread = coroutine.create(function(task)
		while true do
			task.fn(task)
			task = coroutine.yield(true)
		end
	end)
	return planter
end
-- In a planter's turn, past its time: paused, to go on at the next.
function Tier.Pause()
	local till = Tier.plantTill
	if till and debugprofilestop() > till then coroutine.yield(false) end
end
-- A task goes on until `till` (debugprofilestop(); by default what is left of the frame's share for asks, or
-- task.least, else PLANT_LEAST). now: to its end, now. True once it is done; false while it goes on.
function Tier.Run(task, now, till)
	if task.over then return true end
	local planter = task.planter
	if not planter then
		local planters = Tier.planters
		planter = planters[#planters] or Tier.Planter()
		planters[#planters] = nil
		task.planter = planter
	end
	-- (Its own thread asking for it again: it goes on where it is.)
	if coroutine.status(planter.thread) ~= "suspended" then
		Tier.waitTask = task
		return false
	end
	local clock = GetTime()
	if clock ~= frame then frame, spent = clock, 0 end
	-- (Paused before, and asked again with no time to give it: it goes on in the frames' share.)
	if not now and not till and task.least == 0 and spent >= NOW and Tier.turns[task] then
		Tier.waitTask = task
		return false
	end
	local began = debugprofilestop()
	local hadTill, hadJob = Tier.plantTill, Tier.plantJob
	Tier.plantTill = not now and (till or began + max(NOW - spent, task.least or Tier.PLANT_LEAST)) or nil
	Tier.plantJob = planter.job
	local ok, done = coroutine.resume(planter.thread, task)
	Tier.plantTill, Tier.plantJob = hadTill, hadJob
	local took = debugprofilestop() - began
	if not till then spent = spent + took end
	stats.ms = stats.ms + took
	if ok and not done then
		if not Tier.turns[task] then
			Tier.turnSeq = (Tier.turnSeq or 0) + 1
			task._seq = Tier.turnSeq
			Tier.turns[task] = true
		end
		Tier.waitTask = task
		driver:Show()
		return false
	end
	task.over, task.planter = true, nil
	if Tier.turns[task] then
		Tier.turns[task] = nil
		Tier.settled = true
	end
	if not ok then
		-- (Its thread is gone with the error.)
		task.failed(task)
		geterrorhandler()(done)
		return true
	end
	Tier.planters[#Tier.planters + 1] = planter
	task.after(task)
	return true
end
-- A task let go before it is done: its planter goes with it, paused where it was.
function Tier.Halt(task)
	task.over, task.planter = true, nil
	Tier.turns[task] = nil
end

local one = {}
-- level: the level a single goal is to be reached on, where it has floors on more than one. up: the height
-- it stands at, where that is known (the top of a tower, of the floors over each other there). kept: only a
-- search already made, none begun.
local function SearchFor(world, a, b, lead, level, up, kept)
	local data = T.data.nodes[world]
	if not data then return nil end
	-- A lift learned since, or a fall slowed deeper or less deep (a spell learned, a reagent bought or used
	-- up, a cooldown begun or done), or the roads kept to or no longer: what was searched otherwise is out of date.
	local had, hadFall, hadDeep = data.liftsFor, data.fallFor, data.deepFor
	Lifts(world, data)
	data.fallFor = (waterOn and 1 or 0) * 1024 + select(2, Tier.Kept())
	data.deepFor = fallDeep * 1024 + glideDeep
	if (had and had ~= data.liftsFor) or (hadFall and hadFall ~= data.fallFor) then
		for _, search in pairs(searches) do
			if search.data == data then Drop(search) end
		end
		wipe(nowhere)
		Tier.Unspend()
	elseif hadDeep and hadDeep ~= data.deepFor then
		-- (Only how deep a fall may be: a search every drop of whose was gone down, or not, as it would be now
		-- (none, mostly: a loot of a feather where no cliff was) goes on as it was. Tier.Deep.)
		for _, search in pairs(searches) do
			if search.data == data and not search.supposed then
				if Tier.Deep(search, fallDeep, glideDeep) then
					if search.uPass or search.gPass then search.near, search.whole = nil, nil end
					search.fall, search.glide, search.joinedNode = fallDeep, glideDeep, nil
				else
					Drop(search)
				end
			end
		end
		wipe(nowhere)
		Tier.Unspend()
	end
	if type(a) == "table" then
		local search = byGoals[a]
		if search and not search.dropped then return search end
		local nodes = {}
		for index = 1, #a, 2 do
			local row, col = NodeAt(data, a[index], a[index + 1])
			nodes[#nodes + 1] = row * STRIDE + col
		end
		local key = world .. ":" .. table.concat(nodes, ",")
		search = searches[key] or Begin(data, key, a, lead, nil, world)
		if search then search.world = world end
		byGoals[a] = search
		return search
	end
	local row, col = NodeAt(data, a, b)
	local key = world * SPAN + row * STRIDE + col
	-- (On a level its node isn't on: a search of its own, that goes in on that level. On a level only some
	-- of its tiers are on: a search of its own, to those.)
	local split = level ~= nil and Pocket.Split(world, data, a, b, level)
	-- (Not known yet, the place's floors still being read: no answer yet, as for a search refused room.)
	if split == nil then
		Tier.refused = true
		return nil
	end
	-- (At a height on none of its node's tiers: gone into as a pocket on that floor's level.)
	if not split and up then
		local look = Pocket.SplitUp(world, data, a, b, up)
		if look then split, level = true, look end
	end
	-- On the level asked for even when every tier shares that look: two of them can still be a cliff and
	-- the lake under it, and only the floors of that look, standing about as high, are the place.
	local on = nil
	if level ~= nil and not split then on = level end
	if split or on ~= nil then key = key .. "/" .. level end
	if up then
		up = floor(up + 0.5)
		key = key .. "^" .. up
	end
	one[1], one[2] = a, b
	local search = searches[key]
	if not search and kept then return nil end
	search = search or Begin(data, key, one, lead, split and level or nil, world, on, up)
	-- (The place itself, for the way's last yards up close: NearWay.)
	if search then search.world, search.north, search.west, search.up = world, a, b, up end
	return search
end

-- The node and the tier asked from: the same place is asked from many times a frame. (The tier: of the
-- floor stood on there, Tier.At.)
local fromData, fromNorth, fromWest, fromRow, fromCol, fromKey, fromStood, fromOn
local function From(data, north, west, world)
	local ground = world and Tier.GroundOf(world, data)
	local stood_ = ground and Tier.stood[ground]
	-- (And the floor you're taken to be on: picked or seen standing still, the same spot starts on another tier.)
	local on = Tier.rider.floor
	if fromData ~= data or fromNorth ~= north or fromWest ~= west or fromStood ~= stood_ or fromOn ~= on then
		fromData, fromNorth, fromWest, fromStood, fromOn = data, north, west, stood_, on
		fromRow, fromCol = Stand(data, north, west)
		fromKey = fromRow and Tier.At(data, ground, fromRow, fromCol, north, west)
	end
	return fromRow, fromCol, fromKey
end

-- The tier a way goes on to from a tier, by the way out of it (a lift's, a drop's or a link to another
-- tier's: where search.via says).
local function Onward(search, node, way)
	if way == LIFT or way == FALL or way == Tier.JOIN then return search.via[node] end
	return node + ROW[way] * STRIDE + COL[way]
end

-- Which goal a node's way ends at.
local function GoalFrom(search, node)
	if search.goalNode ~= node then
		local at = node
		while true do
			local way = floor(CostAt(search, at) / 2) % 16
			if way == 0 then break end
			at = Onward(search, at, way)
		end
		search.goalNode, search.goal = node, search.goalAt[at]
	end
	return search.goal
end

-- seconds and the goal; or nil and "working", or "far" and the least seconds it can be; or nil. Then
-- the search and the tier asked from, for the way. wait: worked out here and now. key: the tier asked from,
-- where it is known (the place of one: a pocket's way out ends there).
local function Answer(search, north, west, wait, key)
	-- (Its goals still going in: on with them, as far as this asking's share reaches.)
	if search.plant and not Tier.Run(search.plant, wait) then return nil, "working" end
	if search.nowhere then return nil end
	local data = search.data
	local row, col, node = From(data, north, west, search.world)
	if key then row, col, node = floor(key % Tier.SPAN / STRIDE), key % STRIDE, key end
	if not row then return nil end
	-- (From someone on one of several floors, not yet known which: from whichever is the quickest, once each is
	-- known.)
	local unsure = not key and search.world and Tier.Unsure(data, search.world, north, west)
	if unsure then
		local bestS, bestG, bestM, bestN, bestO, working
		for index = 1, #unsure do
			local s, g, m, n, o = Answer(search, north, west, wait, unsure[index])
			if s and (not bestS or s < bestS) then bestS, bestG, bestM, bestN, bestO = s, g, m, n, o end
			if not s and g == "working" then working = true end
		end
		if working then return nil, "working" end
		if bestS then return bestS, bestG, bestM, bestN, bestO end
	end
	search.asked = GetTime()
	-- (Asked by someone who waits to be told: its work, and its floors', has the whole share. Tier.Wanted.)
	if Tier.wanting then search.wanted = search.asked end
	local ticks = Sure(search, node)
	-- (Known but not yet sure to be the quickest: steered at, and gone on with until it is. Sure.)
	if not ticks and not Known(search, node) then
		if search.joinedNode ~= node then
			-- (A drop off a cliff joins what the ground alone doesn't: with a fall to slow, nothing is ruled out.)
			search.joinedNode, search.joined = node, (search.fall > 0 or search.glide > 0) and (data.falls or data.drops) ~= nil
			for goal in pairs(search.goalAt) do
				if search.joined then break end
				if Joined(data, node, goal) then
					search.joined = true
					break
				end
			end
		end
		-- Nothing leads there from here; or everything that does has been looked at. A place the nodes don't
		-- stand for is gone into floor by floor (once), and someone standing in one is led out (Pocket). A
		-- sealed place has no way in to look for: its floors lead nowhere the heart reaches (Tier.SealedOf).
		if not search.joined or search.done then
			local entered = not Tier.SealedOf(search) and Pocket.Enter(search, wait)
			if entered == "working" then return nil, entered end
			if entered then return Answer(search, north, west, wait, key) end
			local seconds, state, more, at, out = Pocket.Out(search, north, west, row, col, wait, node)
			if seconds or state then return seconds, state, more, at, out end
			-- (No way out either: they aren't on that floor. From the one they're likely on, Tier.Reseat.)
			return Tier.Stranded(search, north, west, wait, key)
		end
	end
	if not ticks then
		Steer(search, node)
		if wait then
			-- (On the spot, as far as this asking reaches: not a led way's whole reach.)
			while Wanted(search) and (search.leading or search.spent < MOST) do Step(search, 256) end
		else
			-- What a frame can spare, shared by all that is asked in it.
			local now = GetTime()
			if now ~= frame then frame, spent = now, 0 end
			local till = Tier.workTill
			while spent < NOW and Wanted(search) do
				local began = debugprofilestop()
				if till and began >= till then break end
				local left = NOW - spent
				if till and till - began < left then left = till - began end
				Step(search, 32, began + left)
				local took = debugprofilestop() - began
				spent = spent + took
				stats.ms = stats.ms + took
				if took > stats.stepMost then stats.stepMost = took end
				if took > stats.stepMark then stats.stepMark = took end
			end
		end
		ticks = Sure(search, node)
		-- (Too far for this asking: the search's own end, or, where a way led along steered it here, past the
		-- reach of anything else asked. The led way goes on; whoever asked plainly isn't held to its reach.)
		local far = search.far or (not search.leading and (search.reach or MOST) > MOST and search.spent >= MOST)
		-- (Known, and nothing more is looked at for this asking: the way it has, a real one, if not sure the quickest.)
		if not ticks and far then ticks = Known(search, node) end
		if not ticks then
			-- (Not reached at all: into a pocket by its ways in. Too far, or not reached, from a pocket: by its way out.)
			if search.done then
				local entered = not Tier.SealedOf(search) and Pocket.Enter(search, wait)
				if entered == "working" then return nil, entered end
				if entered then return Answer(search, north, west, wait, key) end
			end
			if far or search.done then
				local seconds, state, more, at, out = Pocket.Out(search, north, west, row, col, wait, node)
				if seconds or state == "working" then return seconds, state, more, at, out end
			end
			if far then
				local least = search.heap[1]
				if least then return nil, "far", floor(least / SPAN) * TICK / (search.roads and Tier.ROAD_OFF or 1) end
				return nil
			end
			if search.done then return Tier.Stranded(search, north, west, wait, key) end
			pending[search] = true
			driver:Show()
			-- Asked from a step further on than it is known from, as someone walking does: by way of the
			-- tier beside this one that it is known from, once that is sure to be the quickest: nothing left to
			-- look at leads there quicker (as Sure, of a way the search hasn't kept). (No SHY_TERRAIN for the
			-- little that is left to work out: the next asking has it.)
			local least, by
			if node < Tier.SPAN and not Known(search, node) then
				local tile, at = Record(data, row, col)
				for way = 1, 8 do
					local link = byte(tile, at + 2 + way)
					local beside = node + ROW[way] * STRIDE + COL[way]
					local known = link > 0 and Known(search, beside)
					if known and (not least or known + link < least) then least, by = known + link, beside end
				end
			end
			local out = Tier.into
			for index = 1, Known(search, node) and 0 or Tier.Outs(data, node, out), 2 do
				local known = Known(search, out[index])
				if known and (not least or known + out[index + 1] < least) then least, by = known + out[index + 1], out[index] end
			end
			local heap = search.heap
			if least and not (search.ranked == node and (heap.n == 0 or heap[1] >= least * SPAN)) then least = nil end
			if least then
				if search.roads then least = least - Known(search, by) + Tier.Real(search, by) end
				return least * TICK, GoalFrom(search, by), search, by
			end
			search.waited = true
			stats.waited = stats.waited + 1
			-- (What a waiter on this answer waits on: Tier.WaitsOn.)
			Tier.waitOn, Tier.waitOnKey = search, node
			return nil, "working"
		end
	end
	return Tier.Seconds(search, node), GoalFrom(search, node), search, node
end

-- The worst danger a found way goes through from a node to its goal (Tier.DangerAt), kept by node: what a search
-- is done with stays as it is.
function Tier.Worst(search, node)
	local worst = search.worst
	if not worst then
		worst = {}
		search.worst = worst
	end
	if worst[node] then return worst[node] end
	local chain, n, at, most = Tier.chain, 0, node, Tier.CALM
	while true do
		if worst[at] then
			most = worst[at]
			break
		end
		local have = CostAt(search, at)
		if not have then break end
		n = n + 1
		chain[n] = at
		local way = floor(have / 2) % 16
		if way == 0 then break end
		at = Onward(search, at, way)
	end
	for index = n, 1, -1 do
		local each = chain[index]
		most = max(most, Tier.DangerAt(search, each % Tier.SPAN))
		worst[each] = most
	end
	return worst[node] or most
end

-- A search like this one with ground of a danger and worse walled off (Tier.Guarded), begun the first time.
function Tier.Walled(search, code)
	local begun = search.begun
	if not begun then return nil end
	local key = search.key .. "|" .. code
	local walled = searches[key]
	if not walled then
		walled = Begin(search.data, key, begun.goals, begun.lead, begun.level, begun.world, begun.on, begun.up, search.calm)
		if not walled then return nil end
		walled.wall = code
	end
	walled.world, walled.north, walled.west, walled.up = search.world, search.north, search.west, search.up
	return walled
end

-- Answer, kept off danger (Tier.WEIGH_ABOVE): where the quickest way goes through ground well over the character,
-- the way with that ground walled off, if it is short enough (Tier.Limit). One way round is looked for; the ground
-- they stand on is never walled. Returns the search the answer is of, then Answer's. While a way round is worked
-- out: this search and "working", so whoever shows its last way meanwhile still can. Asked to wait (an answer on
-- the spot), a way round is never worked out then and there: it is begun in the frames' share, and the quickest
-- way is the answer until it is known.
function Tier.Guarded(search, north, west, wait, key)
	local seconds, state, more, node, out = Answer(search, north, west, wait, key)
	if not seconds or not search.danger or not node or Tier.dead then return search, seconds, state, more, node, out end
	local worst = Tier.Worst(search, node)
	-- (One way round: off what would kill them where the quick way crosses any, else off what is well over them.
	-- Never off ground no worse than they stand on.)
	local code = max(worst >= Tier.HEAVY and Tier.HEAVY or Tier.WEIGHED, Tier.DangerAt(search, node % Tier.SPAN) + 1)
	local walled = code <= worst and Tier.Walled(search, code)
	if walled then
		local most = Tier.Limit(code, seconds)
		walled.limit = floor(most / TICK * (walled.roads and Tier.ROAD_OFF or 1))
		if search.leading then
			walled.lead = true
			if walled.reach ~= LONG then walled.toKey = nil end
		end
		walled.leading = search.leading
		local round, roundState, roundMore, roundNode, roundOut = Answer(walled, north, west, nil, key)
		walled.leading = nil
		if round and round <= most then return walled, round, roundState, roundMore, roundNode, roundOut end
		if not round and roundState == "working" and not wait then return search, nil, "working" end
	end
	return search, seconds, state, more, node, out
end

-- What is left, a little a frame: each search with more to do gets SLICE nodes in turn, the way being led
-- along first, then those asked for most lately, round after round while the frame has time, so a few long
-- searches never starve the rest (served in no order, one of 64 nodes stood still for a minute behind two
-- of 20,000). A search nobody has asked for in STALE seconds stops costing frames; asked again, it goes on
-- from where it was.
local news, told = false, 0
T.STALE = 15
T.SLICE = 64
-- (On the Tier table: the file's main chunk is at Lua's limit of 200 locals.)
Tier.queue = {}
-- Whether a is to be served before b; asked: by when they were asked alone (and begun), not by the lead.
function Tier.Sooner(a, b, asked)
	if not asked and (a.lead or false) ~= (b.lead or false) then return a.lead == true end
	if a.asked ~= b.asked then return a.asked > b.asked end
	return (a.serial or 0) > (b.serial or 0)
end
-- (A search done that someone waited on: news, for its world.)
function Tier.Told(search)
	search.waited = nil
	news = true
	Tier.newsFrom[search.world or search.data] = true
	Tier.settled = true
end
-- A way that its asker only reads now came to be known, or was given up on (Trail.lua): news with the next,
-- as for a search done.
function Tier.Settled(world)
	news = true
	Tier.newsFrom[world] = true
end
Tier.newsFrom = {}
-- The way led along now: of the searches with more to do and the searches up close still going, the one asked
-- for as a way led along most lately (Tier.Sooner). Only it is served past the spare share; nil for none.
function Tier.Focus()
	local focus, Sooner = nil, Tier.Sooner
	for search in pairs(pending) do
		if search.lead and (not focus or Sooner(search, focus)) then focus = search end
	end
	for job in pairs(closePending) do
		local search = job.search
		if search.lead and not search.dropped and (not focus or Sooner(search, focus)) then focus = search end
	end
	return focus
end
-- Whether someone waits to be told of a search (Shy.Way.Ask's `done`; a journey's walk is asked so): it has the
-- frame's whole share, as the way led along has, for as long as they wait (Tier.WAIT). Marked as it is asked.
-- ASKS: the part of a frame's share the asks queued for the way led along may take while such a search is still going
-- (T.Work). They took all of it for as long as a way's beginning was found floor by floor, and the search stood still.
-- Tier.waited: whether one was still going at the last frame's work (Close.Now).
Tier.held, Tier.ASKS, Tier.waited = {}, 0.5, false
function Tier.Wanted(search, now)
	return search.wanted ~= nil and now - search.wanted <= Tier.WAIT
end
-- Whether the way led along has nothing known yet where it is steered: no line shows. It has the frame alone
-- then, for ALONE seconds at the most from when it was steered there; the rest wait. (The rest took a quarter
-- of each frame while a trail waited on its first line.)
Tier.ALONE = 5
function Tier.Alone(focus, now)
	return focus ~= nil and focus.toKey ~= nil and focus.steeredAt ~= nil and now - focus.steeredAt <= Tier.ALONE
		and not Known(focus, focus.toKey)
end
-- What is left, for up to `ms` milliseconds for the way led along now (Tier.Focus) and `spare` for the rest (ms
-- where not told). Returns the share it kept to, and the milliseconds its own work took (what it tells after
-- is the listeners').
-- most: the share the way led along has instead while no line shows (Tier.Alone); ms where not told.
function T.Work(ms, spare, most)
	spare = spare and spare < ms and spare or ms
	local began = debugprofilestop()
	local now, n, queue, Sooner = GetTime(), 0, Tier.queue, Tier.Sooner
	-- (Set only while an ask is made: one that failed may have left it.)
	Tier.wanting = nil
	-- Read at most one queued bend tile per frame so bends never stack with asks and searches into a hitch.
	local readBends = false
	if next(Tier.bendsWanted) ~= nil then
		Tier.ReadBends(0)
		readBends = true
	end
	-- (Whether a search still going has someone waiting to be told of it: the asks leave it a part of the frame. One
	-- whose goals are still going in, a turn of Tier.Run's below, isn't asked toward anywhere yet, and counts. So does
	-- a journey still planning, Tier.GoOn.)
	local waited = next(Tier.goOn) ~= nil or (next(Tier.turns) ~= nil and next(Tier.waiting) ~= nil)
	for search in pairs(pending) do
		if Tier.Wanted(search, now) and Wanted(search) then
			waited = true
			break
		end
	end
	Tier.waited = waited
	-- Advance queued way asks whose underlying dependency is ready or unstarted.
	if Tier.asks.queued > 0 then Tier.AsksWork(waited and ms * Tier.ASKS or ms, spare, began, readBends) end
	-- (What searches let go hold, given back in the frame's spare share.)
	if Tier.pool.cooling[1] then Tier.Cool(max(0, began + spare - debugprofilestop())) end
	-- What goes on in turns (a search's goals going in, Tier.Run): on with it. (Listed first: a task's turn may
	-- begin another.)
	local tasks, listed = Tier.taskList, 0
	for task in pairs(Tier.turns) do
		listed = listed + 1
		tasks[listed] = task
	end
	if listed > 1 then table.sort(tasks, Tier.ByOrder) end
	for index = 1, listed do
		if debugprofilestop() - began < ms then Tier.Run(tasks[index], nil, began + ms) end
		tasks[index] = nil
	end
	-- (Emptied first: a step that failed last time left its searches here.)
	wipe(queue)
	-- Expire stale unwaited searches per search so one waiter does not keep unrelated stale searches running.
	for search in pairs(pending) do
		if not Wanted(search) then
			pending[search] = nil
			if search.waited then Tier.Told(search) end
		elseif now - search.asked > T.STALE and not Tier.Wanted(search, now) then
			pending[search] = nil
		else
			n = n + 1
			queue[n] = search
		end
	end
	if n > 1 then table.sort(queue, Sooner) end
	local focus = Tier.Focus()
	-- (What someone waits to be told of has the whole share too, served with the way led along: Tier.Wanted.)
	local wanted = false
	for index = 1, n do
		if Tier.Wanted(queue[index], now) then wanted = true end
	end
	-- (And its floors: the way in to a place the nodes don't stand for, the way up close. Below.)
	for job in pairs(closePending) do
		if Tier.Wanted(job.search, now) then wanted = true end
	end
	for job in pairs(Pocket.pending) do
		local search = searches[job.key]
		if search and Tier.Wanted(search, now) then wanted = true end
	end
	-- (The way led along with no line yet: the frame is its alone. Tier.Alone.)
	local alone = Tier.Alone(focus, now)
	if alone then spare, wanted, ms = 0, false, most and most > ms and most or ms end
	local share = (focus or wanted) and ms or spare
	-- (Where the rest have a share of their own, they are served first in each round and the way led along last. One
	-- slice of the way led along can run past the rest's share, which would leave them nothing while it lasts.)
	if focus and spare < ms then
		for index = 1, n - 1 do
			if queue[index] == focus then
				table.remove(queue, index)
				queue[n] = focus
				break
			end
		end
	end
	-- (So too what someone waits on: after the rest, before the way led along.)
	if wanted and spare < ms then
		local last = queue[n] == focus and n - 1 or n
		local held, at = Tier.held, 0
		for index = 1, last do
			local search = queue[index]
			if Tier.Wanted(search, now) and search ~= focus then
				held[#held + 1] = search
			else
				at = at + 1
				queue[at] = search
			end
		end
		-- (A different one first each frame. One slice can take a short frame's whole share: in the same order every
		-- frame, only the first was ever served.)
		local count = #held
		Tier.turn = (Tier.turn or 0) + 1
		for index = 1, count do queue[at + index] = held[(index + Tier.turn) % count + 1] end
		for index = 1, count do held[index] = nil end
		-- (The way led along has its turn at the front of them too.)
		if count > 0 and queue[n] == focus and Tier.turn % (count + 1) == 0 then
			table.remove(queue, n)
			table.insert(queue, at + 1, focus)
		end
	end
	-- (A short share is served a few nodes at a time: a slice may not run far past it.)
	local slice = spare < Tier.SHORT and T.SLICE / 4 or T.SLICE
	local left, at = n, began
	while left > 0 do
		at = debugprofilestop()
		if at - began >= ms then break end
		local served = false
		for index = 1, n do
			local search = queue[index]
			local whole = search and (search == focus or (wanted and Tier.Wanted(search, now)))
			if search and (whole or at - began < spare) then
				served = true
				Step(search, whole and T.SLICE or slice, began + (whole and ms or spare))
				-- (The one read of the clock a slice: it ends this one, begins the next, and says if the frame's time is out.)
				local clock = debugprofilestop()
				local took = clock - at
				at = clock
				if took > stats.stepMost then stats.stepMost = took end
				if took > stats.stepMark then stats.stepMark = took end
				if not Wanted(search) then
					pending[search] = nil
					queue[index] = false
					left = left - 1
					if search.waited then Tier.Told(search) end
				end
				if at - began >= ms then break end
			end
		end
		if not served then break end
	end
	for index = 1, n do queue[index] = nil end
	T.worked = (T.worked or 0) + 1
	-- (Each part of a frame's work on its own clock: the monitor says which one runs past the budget.)
	local laps = Tier.laps
	local mark = debugprofilestop()
	laps.searches:Lap(mark - began)
	-- Clean up finished, dropped, or stale close searches, then step active ones only while frame budget remains.
	if next(closePending) ~= nil then
		local jobs, count = Tier.closeList, 0
		for job in pairs(closePending) do
			local search = job.search
			if search.dropped or search.job ~= job or job.found or job.done then
				closePending[job] = nil
				Tier.settled = true
			elseif now - (job.asked or search.asked) > T.STALE and not Tier.Wanted(search, now) then
				closePending[job] = nil
			else
				count = count + 1
				jobs[count] = job
			end
		end
		if count > 0 and ms - (debugprofilestop() - began) > 0 then
			local focusJob = focus and focus.job
			if focusJob and closePending[focusJob] then Tier.CloseWork(focusJob, ms - (debugprofilestop() - began)) end
			if count > 1 then table.sort(jobs, Tier.ByOrder) end
			for index = 1, count do
				local job = jobs[index]
				jobs[index] = nil
				if closePending[job] then
					local whole = job.search == focus or (not alone and Tier.Wanted(job.search, now))
					local left = (whole and ms or spare) - (debugprofilestop() - began)
					if left > 0 then Tier.CloseWork(job, left) end
				end
			end
			local nowMark = debugprofilestop()
			laps.close:Lap(nowMark - mark)
			mark = nowMark
		else
			for index = 1, count do jobs[index] = nil end
		end
	end
	-- Ways into and out of pockets (each changes seconds: SHY_TERRAIN when one is done).
	if next(Pocket.pending) ~= nil then
		local gone = debugprofilestop() - began
		if Pocket.Work(ms - gone, spare - gone, focus, not alone and now or nil) then
			news = true
			Tier.settled = true
		end
		local nowMark = debugprofilestop()
		laps.pockets:Lap(nowMark - mark)
		mark = nowMark
	end
	-- What else goes on in the frame's share (Tier.GoOn).
	if next(Tier.goOn) ~= nil then
		-- (GO_ON of the share each, at the least, however much the rest took: a journey planning its way stood still
		-- for as long as a trail's way was worked out. What that runs past the share is paid back, Tier.debt.)
		for fn in pairs(Tier.goOn) do
			if not fn(max(share - (debugprofilestop() - began), share * Tier.GO_ON)) then Tier.goOn[fn] = nil end
		end
	end
	-- Read one bend tile if none was read at the top of the frame and budget remains.
	if not readBends and next(Tier.bendsWanted) ~= nil then
		local left = share - (debugprofilestop() - began)
		if left > 0 then Tier.ReadBends(0) end
	end
	local worked = debugprofilestop() - began
	stats.ms = stats.ms + worked
	-- Notify waiters when dependencies settled, or defer to next frame if this frame already spent its share.
	local more = next(pending) ~= nil or next(closePending) ~= nil or next(Pocket.pending) ~= nil or Tier.asks.queued > 0
		or next(Tier.turns) ~= nil or next(Tier.goOn) ~= nil or next(Tier.bendsWanted) ~= nil
	local room = Tier.Room
	local roomDue = room.first ~= nil and now - room.first >= room.WAIT
	if next(Tier.waiting) ~= nil and (Tier.settled or Tier.unfinished or not more or roomDue or now - Tier.oldest > Tier.WAIT) then
		if worked >= share and worked > 0.1 and not Tier.unfinished and not roomDue and more then
			Tier.unfinished = true
		else
			Tier.Tell(began + share)
			if roomDue then room.first = room.n > 0 and now or nil end
			Tier.unfinished = Tier.settled or nil
			more = next(pending) ~= nil or next(closePending) ~= nil or next(Pocket.pending) ~= nil or Tier.asks.queued > 0
				or next(Tier.turns) ~= nil or next(Tier.goOn) ~= nil or next(Tier.bendsWanted) ~= nil
			local nowMark = debugprofilestop()
			laps.told:Lap(nowMark - mark)
			mark = nowMark
		end
	end
	Tier.settled = nil
	if Tier.unfinished then more = true end
	-- (Searches let go still hold room to give back: a frame or two more.)
	if Tier.pool.cooling[1] then more = true end
	-- (One refused for room is waiting its turn: the frames go on until it has it.)
	if room.first ~= nil and next(Tier.waiting) ~= nil then more = true end
	if not more then driver:Hide() end
	-- Not for every search that ends while others go on: whoever listens works the lot out again.
	if news and (not more or GetTime() - told >= Tier.NEWS) then
		news, told = false, GetTime()
		-- (The world the searches done were of, where they were all of one.)
		local world, worlds = nil, 0
		for each in pairs(Tier.newsFrom) do
			worlds = worlds + 1
			world = type(each) == "number" and each or nil
		end
		wipe(Tier.newsFrom)
		Tier.News("found", worlds == 1 and world or nil)
		laps.news:Lap(debugprofilestop() - mark)
	end
	return share, worked
end
-- Work of another file's that goes on in turns in the frame's share, after the ground's own (a journey that paused
-- on its own time): fn(ms) goes on for about that long, and returns true while it has more.
Tier.goOn, Tier.GO_ON = {}, 0.2
function Tier.GoOn(fn)
	Tier.goOn[fn] = true
	driver:Show()
end
-- A search up close goes on for up to `ms`, or is let go once it is found, done with or replaced.
function Tier.CloseWork(job, ms)
	if job.search.job == job and not job.found and not job.done then
		if ms <= 0 then return end
		CloseStep(job, ms)
	end
	if job.search.job ~= job or job.found or job.done then
		closePending[job] = nil
		Tier.settled = true
	end
end
Tier.laps = { searches = Shy.Clock("ground: searches, a frame's share"), close = Shy.Clock("ground: ways up close, a frame's share"),
	pockets = Shy.Clock("ground: ways into cut-off spots, a frame's share"), told = Shy.Clock("ground: those waiting, asked again"),
	news = Shy.Clock("ground: the news told") }

-- SHY_TERRAIN (why, world): what changed, and the world it is of (nil: any, or every). why: "found" (ways
-- being worked out are known), "ground" (a world's ground came in), "moves" (a fall that can be slowed, water
-- walked on, being dead), "roads" (keeping to them, or a level gained while that depends on it), "flights" (a
-- flight point learned). Whoever waits to be told (Tier.Wait) is asked again too.
function Tier.News(why, world)
	Tier.settled = true
	if next(Tier.waiting) ~= nil then driver:Show() end
	Shy:Fire("SHY_TERRAIN", why, world)
end
T.News = Tier.News

-- Told when known: Shy.Way.Ask's and AskWay's `done`. A call that answers "working" with one is made again
-- whenever something it may wait on has settled (a search done, a way up close found, a way into a cut-off
-- spot, SHY_TERRAIN), and done gets what that call gives, once it is anything but "working" (or WAIT seconds
-- on, whatever it is then). A function waits once: given again while it waits, it waits for the latest call.
-- (The call to make again is kept as its arguments on the entry, not as a closure: a route asks every pulse
-- while a walk is worked out, and each closure was thrown away at the next.) way: AskWay's, else Ask's.
Tier.waiting, Tier.WAIT, Tier.oldest = {}, 60, 0
function Tier.Wait(done, way, world, north, west, a, b, level, up, from, reach, lead, short)
	local entry = Tier.waiting[done]
	if not entry then
		if next(Tier.waiting) == nil then Tier.oldest = GetTime() end
		Tier.waitSeq = (Tier.waitSeq or 0) + 1
		entry = { since = GetTime(), done = done, _seq = Tier.waitSeq }
		Tier.waiting[done] = entry
	end
	entry.way, entry.world, entry.north, entry.west, entry.a, entry.b = way, world, north, west, a, b
	entry.level, entry.up, entry.from, entry.reach, entry.lead = level, up, from, reach, lead
	Tier.WaitsOn(entry, short)
	driver:Show()
end
-- Clear and record the active work dependency (node search, close search, task, pocket, bends, room)
-- so both Tier.Tell and Tier.AsksWork skip entries whose dependency is still running.
function Tier.ClearWait()
	Tier.refused, Tier.waitOn, Tier.waitOnKey, Tier.waitTask, Tier.waitClose, Tier.waitPocket = false, nil, nil, nil, nil, nil
end
function Tier.CaptureWait(holder, short)
	holder.bends = short or nil
	holder.on, holder.onKey = Tier.waitOn, Tier.waitOnKey
	holder.waitTask, holder.waitClose, holder.waitPocket = Tier.waitTask, Tier.waitClose, Tier.waitPocket
	holder.waitRefused = (not short and not Tier.waitOn and not Tier.waitTask and not Tier.waitClose and not Tier.waitPocket and Tier.refused) or nil
end
function Tier.StillWaiting(holder, now)
	if holder.bends then
		if next(Tier.bendsWanted) ~= nil then return true end
		holder.bends = nil
		return false
	end
	local task = holder.waitTask
	if task then return Tier.turns[task] == true end
	local closeJob = holder.waitClose
	if closeJob then
		return closePending[closeJob] == true and not closeJob.found and not closeJob.done
			and closeJob.search.job == closeJob and not closeJob.search.dropped
	end
	local pocketJob = holder.waitPocket
	if pocketJob then
		return Pocket.pending[pocketJob] == true and not pocketJob.finished and not pocketJob.found and not pocketJob.done
	end
	local search = holder.on
	if search then
		return pending[search] == true and not search.dropped and not Sure(search, holder.onKey)
	end
	if holder.waitRefused then
		local room = Tier.Room
		return room.first ~= nil and now - room.first < room.WAIT
	end
	return false
end
function Tier.WaitsOn(entry, short)
	Tier.CaptureWait(entry, short)
end
function Tier.Unchanged(entry, now)
	if now - entry.since > Tier.WAIT then return false end
	return Tier.StillWaiting(entry, now)
end
-- An entry's call made again.
function Tier.Asks(entry)
	if entry.way then
		return T.AskWay(entry.world, entry.north, entry.west, entry.a, entry.b, entry.reach, entry.level, entry.lead, entry.up)
	end
	return T.Ask(entry.world, entry.north, entry.west, entry.a, entry.b, entry.level, entry.up, nil, entry.from)
end
do
	local told = {}
	-- stop: debugprofilestop() past which the rest wait for the next frame (they stay waiting, and are
	-- asked again then): each one asked may go on with a search, and a frame has only its budget.
	function Tier.Tell(stop)
		if Tier.settling then return end
		Tier.settling, Tier.settled = true, nil
		local now, asked, hadTill = GetTime(), 0, Tier.workTill
		for _, entry in pairs(Tier.waiting) do told[#told + 1] = entry end
		if #told > 1 then table.sort(told, Tier.ByOrder) end
		for index = 1, #told do
			local entry = told[index]
			local done = entry.done
			if Tier.waiting[done] ~= entry or Tier.Unchanged(entry, now) then
				-- (Gone, or nothing it waits on has moved: not asked. It is asked once that search is done or let go,
				-- or the bends are read; each of those settles.)
			elseif stop and debugprofilestop() > stop and asked > 0 then
				-- (Not reached this frame: still waiting, asked at the next. Settled again so it is.)
				Tier.settled = true
			else
				asked = asked + 1
				Tier.ClearWait()
				Tier.wanting, Tier.workTill = true, stop or Tier.workTill
				local shorts = Tier.Bend.shorts
				local ok, a, b, c, d = pcall(Tier.Asks, entry)
				Tier.wanting, Tier.workTill = nil, hadTill
				local short = Tier.Bend.shorts ~= shorts
				if not ok then
					Tier.waiting[done] = nil
					geterrorhandler()(a)
				elseif now - entry.since > Tier.WAIT or (b ~= "working" and not short) then
					Tier.waiting[done] = nil
					local fine, err = pcall(done, a, b, c, d)
					if not fine then geterrorhandler()(err) end
				else
					Tier.WaitsOn(entry, short)
					Tier.waitSeq = Tier.waitSeq + 1
					entry._seq = Tier.waitSeq
				end
			end
			told[index] = nil
		end
		Tier.oldest = now
		for _, entry in pairs(Tier.waiting) do
			if entry.since < Tier.oldest then Tier.oldest = entry.since end
		end
		Tier.settling = nil
	end
end
-- The searches with more to do, for the report and the tests: { { key, looked, asked, lead, pending }, ... },
-- those being worked (pending) and those paused unasked (T.STALE), by their goal.
function T.Pending()
	local out = {}
	for _, search in pairs(searches) do
		if not search.done and not search.far and search.toKey and not Sure(search, search.toKey) then
			out[#out + 1] = { key = search.key, looked = search.looked, asked = search.asked, lead = search.lead == true, pending = pending[search] == true,
				north = search.north, west = search.west }
		end
	end
	return out
end

-- A frame's milliseconds on the ground in all, whatever they go to (what is asked at once, the searches up
-- close, what is left): NOW + BUDGET, shared in the order they come. Of what is left, BUDGET goes to the way
-- led along now and SPARE to the rest: nobody waits on those, and they finish a little later. A frame's
-- work that ran past its share (one long step) is paid back by the frames after it, DEBT at the most.
Tier.SPARE, Tier.SHORT, Tier.DEBT, Tier.debt = 0.4, 1, 8, 0
-- On a flight nobody walks till it lands, and what is asked is asked from where it lands. A frame's share then is MS
-- while more than SOON seconds of the flight are left, and SPARE in its last SOON seconds or where its time isn't
-- known, so a short hop is still ready as it lands.
Tier.ALOFT = { MS = 0.15, SOON = 20 }
-- The share a frame on a flight; nil on the ground.
function Tier.Aloft()
	if not (Shy.Carried and Shy.Carried()) then return nil end
	local flight = T.Flight and T.Flight.Now and T.Flight.Now()
	local seconds = flight and not flight.early and flight.seconds
	if seconds and seconds - (GetTime() - flight.started) > Tier.ALOFT.SOON then return Tier.ALOFT.MS end
	return Tier.SPARE
end
-- The shares are for a frame of FRAME seconds. A shorter frame gets less in proportion, LEAST of it at the least, so
-- the ground takes the same part of each second at any frame rate and a way is known as soon. A longer frame gets no
-- more: it is slow already.
Tier.FRAME, Tier.LEAST = 1 / 60, 0.25
-- The shares of a frame that took `elapsed` seconds, `used` milliseconds of it spent already:
--   ms     what is left for the way led along now, and for what someone waits to be told of
--   spare  what the rest may take of it
--   most   what the way led along may take while no line shows (Tier.Alone): all that is left of NOW + BUDGET
function Tier.Shares(elapsed, used)
	local part = elapsed and math.max(Tier.LEAST, math.min(1, elapsed / Tier.FRAME)) or 1
	-- (In a fight, half: the way can wait for the fight, the frame can't.)
	local fight = InCombatLockdown()
	if fight then part = part * 0.5 end
	-- (On a flight, the way led along, the first stop after landing, has the share; the rest half of it.)
	local aloft = Tier.Aloft()
	local budget = (aloft or BUDGET) * part
	local ms = math.min(budget, NOW + budget - used)
	local most = ms
	if not fight and not aloft then most = math.max(ms, (NOW + BUDGET) * part - used) end
	return ms, (aloft and aloft / 2 or Tier.SPARE) * part, most
end
driver:SetScript("OnUpdate", Shy.Clocked("ground: a frame's work", function(_, elapsed)
	-- (Held: nothing is worked out. Way.lua.)
	if T.Held() then return end
	local now = GetTime()
	if now ~= frame then frame, spent = now, 0 end
	local ms, spare, most = Tier.Shares(elapsed, spent)
	local paid = math.min(Tier.debt, math.max(ms, 0))
	Tier.debt = Tier.debt - paid
	ms = ms - paid
	if ms <= 0 then return end
	local began = debugprofilestop()
	-- (The frame's share held while it works: those asked again in it read what is known, with no search of
	-- their own on top.)
	spent = spent + ms
	local share, worked = T.Work(ms, spare, most - paid)
	-- (Nothing left to do: nothing to pay back, the next way asked starts afresh.)
	if not driver:IsShown() then
		Tier.debt = 0
	elseif worked > share then
		Tier.debt = math.min(Tier.DEBT, Tier.debt + worked - share)
	end
	spent = spent - ms + debugprofilestop() - began
end))
Shy.Clock("ground: a frame's work").idle = true   -- (standing still, nothing should be worked out)

function T.Has(world)
	return T.data.nodes[world] ~= nil
end

-- Shy.Way.Mark(into) -> into: what the ground has cost so far, for a caller timing a piece of work of its
-- own by what it took between two marks: into.tiles (tiles read), .inflates (texts unpacked), .floorMs (floor
-- tiles unpacked, ms), .step (the longest single step of a search since the last mark, ms).
function T.Mark(into)
	into.tiles, into.inflates, into.floorMs = stats.tiles, stats.inflates, stats.unpackMs
	into.step, stats.stepMark = stats.stepMark, 0
	return into
end

-- from: the height the walk starts at. Pass it when the walk starts at a stop, not where you stand.
function T.Ask(world, north, west, a, b, level, up, done, from)
	if level == T.NOWHERE then return nil end
	if type(a) == "table" then level, up = nil, nil else level = Tier.Asked(world, a, b, level, up) end
	Tier.ClearWait()
	local search = SearchFor(world, a, b, nil, level, up)
	if not search then
		-- (Refused for want of room is no answer yet, not "no way": a journey took that for none and went round
		-- by every stop of the continent. It is asked again once there is room.)
		if not Tier.refused then return nil end
		if done then Tier.Wait(done, false, world, north, west, a, b, level, up, from) end
		return nil, "working"
	end
	stats.asked = stats.asked + 1
	stats.by.seconds = stats.by.seconds + 1
	local wanting = Tier.wanting
	if done then Tier.wanting = true end
	local _, seconds, goal, least = Tier.Guarded(search, north, west, nil, from and Tier.Start(world, north, west, from) or nil)
	Tier.wanting = wanting
	if seconds then return seconds, goal end
	if done and goal == "working" then
		Tier.Wait(done, false, world, north, west, a, b, level, up, from)
	end
	return nil, goal, least
end

-- Whether the straight line between two places can be walked as it is drawn: every node it crosses is
-- ground all over (none of it rough) and leads on to the next (so no wall, and no cliff climbed) in
-- about the time the step takes. wet: it may cross water.
local WAY = { [-1] = { [-1] = 8, [0] = 1, [1] = 2 }, [0] = { [-1] = 7, [1] = 3 }, [1] = { [-1] = 6, [0] = 5, [1] = 4 } }
local function Straight(data, north, west, toNorth, toWest, wet)
	local steps = ceil(sqrt((toNorth - north) ^ 2 + (toWest - west) ^ 2) / (SIZE / 2))
	local row, col = NodeAt(data, north, west)
	local tile, at = Record(data, row, col)
	if not tile or byte(tile, at + 2) >= ROUGH then return false end
	local slow = wet and SLOW * 1.5 or SLOW
	for step = 1, steps do
		local along = step / steps
		local nr, nc = NodeAt(data, north + (toNorth - north) * along, west + (toWest - west) * along)
		if nr ~= row or nc ~= col then
			local dr, dc = nr - row, nc - col
			if dr < -1 or dr > 1 or dc < -1 or dc > 1 then return false end
			local link = byte(tile, at + 2 + WAY[dr][dc])
			if link == 0 or link > ((dr ~= 0 and dc ~= 0) and slow * 1.42 or slow) then return false end
			tile, at = Record(data, nr, nc)
			local what = tile and byte(tile, at + 2) or ROUGH
			if what >= ROUGH or (not wet and what % 2 == SWUM) then return false end
			row, col = nr, nc
		end
	end
	return true
end

-- Whether the straight line between two places stays off a walled search's wall (Tier.DangerAt).
function Tier.Clear(search, north, west, toNorth, toWest)
	local data = search.data
	local row, col = NodeAt(data, north, west)
	local steps = ceil(sqrt((toNorth - north) ^ 2 + (toWest - west) ^ 2) / (SIZE / 2))
	for step = 1, steps - 1 do
		local along = step / steps
		local nr, nc = NodeAt(data, north + (toNorth - north) * along, west + (toWest - west) * along)
		if nr ~= row or nc ~= col then
			if Tier.DangerAt(search, nr * STRIDE + nc) >= search.wall then return false end
			row, col = nr, nc
		end
	end
	return true
end

-- Where a link's way bends: the points it goes by over the floors between the two places, kept where it
-- strays from the straight line between them (round a cliff's foot, up a ravine to the top). data.bent: by
-- tile, the links from its nodes that bend: the node's number in the tile, the way (0 to 7 round by north,
-- 8 to another tier of the node), its tier * data.tiered + the tier it leads to, how many points, then
-- three bytes a point: its cell's row and column in the tile, counted from data.bendEdge cells north and
-- west of it, and what it is (1 swum, + 2 * its level). Ground kept without tiers has data.bends: the
-- node's number, the way * 32 + how many, then the points, counted from Bend.EDGE cells off. The tile's
-- bytes, where the link's points begin and how many; nil for a link walked straight. (Bend.Begun, below,
-- is the way led along begun floor by floor.)
local Bend = {
	EDGE = 8,                  -- cells round a tile the bends of ground kept without tiers may stray into
	LEAD = 4000,               -- yards (as the crow flies) of a way led along that are found floor by floor: all of a walk, near
	                           -- enough (a way over nodes goes by node places tens of yards off the floors' own way; so led
	                           -- along it turns under the walker where the floors take over). Through the lane of nodes it goes
	                           -- by (Pocket.Lane) it costs some 13 floors a yard
	MOST = 80000,              -- floors the search up close for such a way looks at before it gives up (Close.MOST's 16 times:
	                           -- down Teldrassil's winding ramps it takes some 40,000)
	NEAR = 150,                -- yards of it found floor by floor where that gives up (Bend.Begun)
	HEADS = NODES * NODES,     -- a tile's nodes, each with its last record (Bend.At)
	LINK = 65536,              -- records a tile has at the most (some 6,000)
	wanted = setmetatable({}, { __mode = "k" }),   -- the tiles to read in the frame's work, by the ground they are of
	rate = 0,                  -- milliseconds a byte of a tile's text takes to read (Bend.Open)
	shorts = 0,                -- counts the links left straight for a tile not read yet (Bend.short)
}
Tier.Bend = Bend
-- Compact CSR bend index: offs is a 514-byte string (2-byte LE start record per node 0..255 plus sentinel),
-- links stores 2-byte LE offsets when #text <= 65535 (most tiles) or 3-byte LE offsets otherwise.
Bend.counts, Bend.offs, Bend.nodes, Bend.parts, Bend.pieces = {}, {}, {}, {}, {}
function Bend.Open(data, index)
	local opened = data.bendsOpen
	if not opened then
		opened = {}
		data.bendsOpen = opened
	end
	local open = opened[index]
	if open ~= nil then return open end
	open = false
	local tiered = data.bent ~= nil
	local text = (data.bent or data.bends)[index]
	local began, packed = debugprofilestop(), text and #text
	if text and not data.plain then text = Unpacked(text) end
	if text then
		local HEADS, counts, offs, nodes, parts, pieces = Bend.HEADS, Bend.counts, Bend.offs, Bend.nodes, Bend.parts, Bend.pieces
		for node = 1, HEADS do counts[node] = 0 end
		local at, record, size = 1, 0, #text
		while at < size do
			local here = byte(text, at) + 1
			record = record + 1
			counts[here] = counts[here] + 1
			offs[record], nodes[record] = at, here
			if tiered then
				at = at + 4 + byte(text, at + 3) * 3
			else
				at = at + 2 + byte(text, at + 1) % 32 * 3
			end
		end
		local run = 0
		for node = 1, HEADS + 1 do
			local r1 = run % 256
			parts[node * 2 - 1], parts[node * 2] = r1, (run - r1) / 256
			local c = node <= HEADS and counts[node] or 0
			counts[node] = run
			run = run + c
		end
		local offsStr = char(unpack(parts, 1, (HEADS + 1) * 2))
		local wide = size <= 65535 and 2 or 3
		local pn = record * wide
		if wide == 2 then
			for i = 1, record do
				local here = nodes[i]
				local pos = counts[here]
				counts[here] = pos + 1
				local o = offs[i]
				local a1 = o % 256
				local p = pos * 2
				parts[p + 1], parts[p + 2] = a1, (o - a1) / 256
			end
		else
			for i = 1, record do
				local here = nodes[i]
				local pos = counts[here]
				counts[here] = pos + 1
				local o = offs[i]
				local a1 = o % 256
				local rem = (o - a1) / 256
				local a2 = rem % 256
				local p = pos * 3
				parts[p + 1], parts[p + 2], parts[p + 3] = a1, a2, (rem - a2) / 256
			end
		end
		local linksStr
		if pn == 0 then
			linksStr = ""
		elseif pn <= 7000 then
			linksStr = char(unpack(parts, 1, pn))
		else
			local linkPieces = 0
			for from = 1, pn, 7000 do
				linkPieces = linkPieces + 1
				pieces[linkPieces] = char(unpack(parts, from, from + 6999 < pn and from + 6999 or pn))
			end
			linksStr = concat(pieces, "", 1, linkPieces)
		end
		open = { text = text, offs = offsStr, links = linksStr, wide = wide }
		Bend.rate = max(Bend.rate * 0.9, (debugprofilestop() - began) / packed)
		stats.reads = stats.reads + 1
	end
	opened[index] = open
	return open
end
-- Read queued bend tiles up to `ms` (at least one tile). Recycles empty per-data tile sets.
Tier.bendsWanted = Bend.wanted
Tier.ReadBends = Shy.Clocked("ground: bends read", function(ms)
	local till, read = debugprofilestop() + ms, false
	for data, tiles in pairs(Bend.wanted) do
		for index in pairs(tiles) do
			if read and debugprofilestop() >= till then return true end
			read = true
			Bend.Open(data, index)
			tiles[index] = nil
		end
		Bend.wanted[data] = nil
		Bend.freeTiles = tiles
	end
	if read then Tier.settled = true end
	return false
end)
function Bend.At(data, from, to, step)
	local tiered = data.bent ~= nil
	local bends = data.bent or data.bends
	if not bends or not to or step == LIFT or step == FALL then return nil end
	local _, row, col, tier = Tier.Node(from)
	local _, toRow, toCol, toTier = Tier.Node(to)
	local dr, dc = toRow - row, toCol - col
	local way = (dr == 0 and dc == 0) and 8 or (WAY[dr] and WAY[dr][dc] and WAY[dr][dc] - 1)
	if not way or (not tiered and (way == 8 or tier > 0 or toTier > 0)) then return nil end
	local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
	if tileRow < 0 or tileCol < 0 or tileRow >= data.rows or tileCol >= data.cols then return nil end
	local index = tileRow * data.cols + tileCol + 1
	local opened = data.bendsOpen
	local open = opened and opened[index]
	if open == nil then
		local till, text = Tier.workTill, bends[index]
		if till and text then
			local tiles = Bend.wanted[data]
			if tiles and tiles[index] then
				Bend.short, Bend.shorts = true, Bend.shorts + 1
				return nil
			end
			if debugprofilestop() + #text * Bend.rate >= till then
				Bend.short, Bend.shorts = true, Bend.shorts + 1
				if not tiles then
					tiles = Bend.freeTiles or {}
					Bend.freeTiles = nil
					Bend.wanted[data] = tiles
				end
				tiles[index] = true
				driver:Show()
				return nil
			end
		end
		open = Bend.Open(data, index)
	end
	if not open then return nil end
	local text, links, wide = open.text, open.links, open.wide
	local tiers = tiered and tier * (data.tiered or 4) + toTier
	local nodeOff = ((row % NODES) * NODES + col % NODES) * 2
	local f1, f2, l1, l2 = byte(open.offs, nodeOff + 1, nodeOff + 4)
	local firstRec = f1 + f2 * 256
	local lastRec = l1 + l2 * 256 - 1
	if wide == 2 then
		for record = lastRec, firstRec, -1 do
			local p1, p2 = byte(links, record * 2 + 1, record * 2 + 2)
			local at = p1 + p2 * 256
			if tiered then
				local out, told, count = byte(text, at + 1, at + 3)
				if out == way and told == tiers then return text, at + 4, count, data.bendEdge or Bend.EDGE end
			else
				local told = byte(text, at + 1)
				if floor(told / 32) == way then return text, at + 2, told % 32, data.bendEdge or Bend.EDGE end
			end
		end
	else
		for record = lastRec, firstRec, -1 do
			local p1, p2, p3 = byte(links, record * 3 + 1, record * 3 + 3)
			local at = p1 + p2 * 256 + p3 * 65536
			if tiered then
				local out, told, count = byte(text, at + 1, at + 3)
				if out == way and told == tiers then return text, at + 4, count, data.bendEdge or Bend.EDGE end
			else
				local told = byte(text, at + 1)
				if floor(told / 32) == way then return text, at + 2, told % 32, data.bendEdge or Bend.EDGE end
			end
		end
	end
	return nil
end

-- The way from a node a search is done with, to its goal: its nodes' places, with every stretch that
-- is walked straight as quickly made one (a way over nodes steps like a staircase, which nobody
-- walks), and between two places the points a link bends by (Bend.At). A point is kept wherever it turns,
-- and where it enters or leaves water. way.fine[point]: it is on the floors' own way (a bend, and the
-- places either side of one), which a map rounds as little as a way found up close.
--   reach: only its first so many yards (way.cut: it stops short of the goal), for whoever shows no more
--   and asks often. Each kind is kept apart, for the node it was last asked from.
local norths, wests, swims, looks, ups, fell, steeredAt = {}, {}, {}, {}, {}, {}, {}
local function WayOf(search, node, reach)
	local kept = reach and search.near or search.whole
	if not kept then
		kept = {}
		search[reach and "near" or "whole"] = kept
	end
	if kept.node ~= node or kept.reach ~= reach then
		local data = search.data
		local last, at, gone, cut, bent = 0, node, 0, false, false
		-- (fixed: a point of a way in's floors, or of a link's bends, kept as it is. fine: on the floors' way.)
		local fixed, fine = Pocket.fixed, Pocket.fine
		-- (Kept to the roads: by each road's own cells, not the node's place yards off it, and never
		-- straightened off it.)
		local roads = search.roads
		Bend.short = false
		while true do
			local _, row, col, tier = Tier.Node(at)
			last = last + 1
			norths[last], wests[last], swims[last], looks[last], ups[last] = Tier.Place(data, at)
			fixed[last], fine[last] = false, bent
			local onRoad = roads and tier == 0 and looks[last] == T.GROUND and Tier.RoadNode(roads, row, col)
			if onRoad then
				norths[last] = (32 - data.row) * TILE - (row * 8 + floor(onRoad / 8) + 0.5) * CELL
				wests[last] = (32 - data.col) * TILE - (col * 8 + onRoad % 8 + 0.5) * CELL
				fixed[last] = true
			end
			if last > 1 then gone = gone + sqrt((norths[last] - norths[last - 1]) ^ 2 + (wests[last] - wests[last - 1]) ^ 2) end
			local step = floor(CostAt(search, at) / 2) % 16
			fell[last] = step == FALL
			Pocket.rode[last] = step == LIFT
			steeredAt[last] = step == FALL and search.steered[at] or false
			if step == 0 then
				-- A way in to a place the nodes don't stand for: on along its floors to the place itself.
				local inside = search.inside and search.inside[at]
				if inside then
					for point = 2, inside.n do
						last = last + 1
						norths[last], wests[last], swims[last] = inside[point * 3 - 2], inside[point * 3 - 1], inside[point * 3]
						looks[last], ups[last], fell[last], steeredAt[last], fixed[last], fine[last] = inside.look[point], inside.up[point], false, false, true, false
						Pocket.rode[last] = false
					end
				end
				break
			end
			if reach and gone >= reach then
				cut = true
				break
			end
			-- (The link's bends, between this place and the next: where its way strays from the straight line.)
			local next = Onward(search, at, step)
			local text, first, count, edge = Bend.At(data, at, next, step)
			bent = text ~= nil
			if text then
				fine[last] = true
				local cellRow, cellCol = floor(row / NODES) * NODES * 8 - edge, floor(col / NODES) * NODES * 8 - edge
				for point = first, first + (count - 1) * 3, 3 do
					local r, c, what = byte(text, point, point + 2)
					last = last + 1
					norths[last] = (32 - data.row) * TILE - (cellRow + r + 0.5) * CELL
					wests[last] = (32 - data.col) * TILE - (cellCol + c + 0.5) * CELL
					swims[last], looks[last], ups[last] = what % 2 == 1, floor(what / 2) % 4, nil
					fell[last], steeredAt[last], fixed[last], fine[last] = false, false, true, true
					Pocket.rode[last] = false
					gone = gone + sqrt((norths[last] - norths[last - 1]) ^ 2 + (wests[last] - wests[last - 1]) ^ 2)
				end
			end
			at = next
		end
		local way = { seconds = Tier.Seconds(search, node), yards = 0, n = 0, goal = GoalFrom(search, node), cut = cut, look = {}, up = {} }
		-- (way.deadly: on to its end it crosses ground that would kill them, the way round being too long:
		-- Tier.Guarded.)
		if search.danger and not Tier.dead and Tier.Worst(search, node) >= Tier.HEAVY then way.deadly = true end
		local from = 1
		for index = 1, last do
			-- Kept: the first and the last, the two either side of a shore or of a change of level or of a
			-- drop, and the one before the first that can't be walked to straight from the last kept.
			local rode = Pocket.rode
			local keep = index == 1 or index == last or fixed[index] or fixed[index + 1] or swims[index] ~= swims[index - 1] or swims[index] ~= swims[index + 1]
				or looks[index] ~= looks[index - 1] or looks[index] ~= looks[index + 1] or fell[index] or fell[index - 1]
				or rode[index] or rode[index - 1]
			if not keep and not Straight(data, norths[from], wests[from], norths[index + 1], wests[index + 1], swims[from]) then keep = true end
			if not keep and search.wall and not Tier.Clear(search, norths[from], wests[from], norths[index + 1], wests[index + 1]) then keep = true end
			if keep then
				local spot = way.n * 3
				way[spot + 1], way[spot + 2], way[spot + 3] = norths[index], wests[index], swims[index]
				way.n = way.n + 1
				way.look[way.n], way.up[way.n] = looks[index], ups[index]
				if fine[index] then
					way.fine = way.fine or {}
					way.fine[way.n] = true
				end
				-- (way.drop[point]: the stretch that ends at that point is a drop off a cliff, a fall slowed by
				-- way.fall, the spell.)
				if index > 1 and fell[index - 1] then
					way.drop = way.drop or {}
					way.drop[way.n] = true
					-- (Steered there: the glide's spell, and way.steer; else the slowed fall's.)
					way.fall = steeredAt[index - 1] and glideSpell or fallSpell
					way.steer = way.steer or steeredAt[index - 1] or nil
				end
				-- (way.lift[point]: the stretch that ends at that point is a lift's ride.)
				if index > 1 and rode[index - 1] then
					way.lift = way.lift or {}
					way.lift[way.n] = true
				end
				-- (way.water: the spell it walks on water by, where it crosses any.)
				if search.water and swims[index] then way.water = waterSpell end
				if index > 1 then way.yards = way.yards + sqrt((norths[index] - norths[from]) ^ 2 + (wests[index] - wests[from]) ^ 2) end
				from = index
			end
		end
		-- (A link left straight for a tile still to read: this time's, made again at the next asking.)
		if Bend.short then return way end
		kept.node, kept.reach, kept.way = node, reach, way
	end
	return kept.way
end

-- The ground up close ---------------------------------------------------------------------------
-- A node is 33 yards of ground: a way over nodes says which side of the mountain, not where to put
-- one's feet. For the stretch just ahead of someone (what a minimap shows) the ground is also kept cell
-- by cell, a cell 4.17 yards, and floor by floor (ShyWay_Ground_<world>\Floors.lua, T.data.floors[world], tiles as the
-- nodes' are). Most cells are one floor. Where a building, a bridge or a cave stands a cell has several:
-- the street and the room over it, either side of a wall. Each floor knows which of the eight ways a
-- step leads from it and onto which floor of the next cell, whether it is swum, the level it is on,
-- its height, and which quarter-cells of its cell are it. The beginning of a way is searched over
-- those, from the floor the player stands on to where the way over nodes is `reach` yards on: up a
-- winding stair a floor at a time, through the door and not the wall.
-- T.data.floors[world] = { col, row, cols, rows, tiles = { [n] = text, or 1 (open ground), or 2 (open water) } }

local CELLS = 128              -- cells a tile, each way
local CSTRIDE = 32768          -- a cell's number is its row * CSTRIDE + its column
-- The search up close, measured (what its inner steps read stays a local of its own, below).
local Close = {
	LAYOUT = 3,                -- how a tile's floors are kept (Unpack): a world's ground kept otherwise isn't read
	PLAIN = CELLS * CELLS + CELLS * CELLS / 8,   -- bytes a tile of one floor a cell
	MOST = 5000,               -- floors one search up close looks at before it gives up (each is some hundredths of a millisecond)
	NOW = 2.5,                 -- milliseconds a frame spent at once on the searches up close asked in it, with what else was
	                           -- asked at once in it (Answer's `spent`: one frame's share of the ground in all is NOW +
	                           -- BUDGET); most are done in less, the rest go on over the frames that follow
	JOBS = 16,                 -- searches up close kept, for the goals asked last (enough for all visible map trails)
	GOAL = 250,                -- yards: a goal nearer than this is searched for up close all the way
	FLOOR_ONLY = 600,          -- ... and one the nodes know no way to, nearer than this (a bridge they miss)
	FAILED_AGAIN = 6,          -- cells a search up close that found nothing is not tried again within, for the same goal
	GOAL_ROUND = 2,            -- cells round a goal with no floor under it in which the nearest with one is looked for
	LEVEL_ROUND = 6,           -- cells round a goal asked for on a level no floor there is on in which the nearest on it
	                           -- are looked for (25 yards: as far as a place's level is told by what stands round it)
	OPENED = 32,               -- tiles of cells kept unpacked (a search up close crosses more than 16: each came back
	                           -- unpacked anew, three times over, and what that threw away was most of the ground's)
}

-- A world's ground up close, where it is kept the way it is read and lines up with its nodes.
local function GroundOf(world, data)
	local ground = T.data.floors[world]
	if data and ground and ground.layout == Close.LAYOUT and ground.col == data.col and ground.row == data.row then return ground end
end
local FSTRIDE = 2 ^ 28         -- a floor's number is which of its cell's it is * FSTRIDE + its cell's
local CSPAN = 2 ^ 31           -- a heap's entry is a floor's rank * CSPAN + its number
local CKEPT = 256              -- what is kept of a floor in the search up close: 64ths of a second to the goal * CKEPT, the floor
                               -- the way leads to * 32, the way out * 2, and 1 once it is done with
local STEP, SLANT = 38, 54     -- what a step to the next cell takes at a walk, straight and cornerwise: 64ths of a second
local WADE = 1.48              -- ... times this in water
local TIGHT = 1.25             -- ... and times this from a floor that hasn't every step open: a way keeps clear of an edge where it
                               -- can. (Under WADE: a bridge is all edge, and is still taken before the river is swum.)
Close.EAGER = 1.35             -- how much more the search up close makes of what is left than of what is behind it
Close.AHEAD = STEP * Close.EAGER   -- ... so a cell of straight line still to go counts this many 64ths (Least)
local SUB = 4                  -- quarter-cells a cell, each way: what a floor says it is of its cell
local BIT = { 1, 2, 4, 8, 16, 32, 64, 128 }

-- Roads -------------------------------------------------------------------------------------------
-- Whoever keeps to the roads (Shy.Way.SetPaths) is led along them: to a search every step off a road takes
-- ROAD_OFF times as long, so a way leaves a road only where going round by it takes that much longer, or
-- within ROAD_FREE yards of where it goes (the quest is off the road). A level up (a bridge, an upper
-- floor) is never off one. Kept to them only where it's dangerous, a step off a road costs that only where
-- something that would attack the character lives within reach (Tier.Safe), elsewhere the way is the shortest:
-- as it comes ("high") something ROAD_ABOVE levels over them or more, land they have no business crossing;
-- asked for ("auto"), something ROAD_NEAR levels under them or higher. The seconds a way is said to
-- take are those it takes (Tier.Real). T.data.roads[world] (ShyWay_Ground_<world>\Roads.lua): { col, row,
-- cols, rows, tiles = { [n] = text }, levels = { Alliance = { [n] = text }, Horde = ... } }, tiles numbered as
-- the nodes'; a road tile a bit a cell, row after row from the north-west, the lowest bit of a byte first;
-- a levels tile a byte a node, row after row: the average level of what lives within reach and attacks that side
-- (0: nothing; a tile left out: nothing anywhere in it).
Tier.ROAD_OFF = 2.5
Tier.ROAD_ABOVE = 6            -- levels over the character: what is this far above them or more is a danger as it comes ("high")
Tier.ROAD_NEAR = 5             -- levels under the character: what is no further below them is a danger, asked for ("auto")
-- The level from which what lives off a road is a danger in that mode ("high" or "auto"). Never under 1: a 0 is
-- nothing living there.
function Tier.Danger(mode)
	return max(1, (UnitLevel("player") or 1) + (mode == "high" and Tier.ROAD_ABOVE or -Tier.ROAD_NEAR))
end
Tier.ROAD_FREE = 250           -- yards round a goal (Close.GOAL's: what is that near is gone to floor by floor)
Tier.ROAD_LEAST = 4            -- road cells of a node's 64, at the least, for a road to run through it
Tier.chain = {}                -- (the keys of a way, Tier.Real)
-- Danger, by the character's level, in every mode: ground where something that attacks them lives within reach,
-- WEIGH_ABOVE, HEAVY_ABOVE or SHUN_ABOVE levels or more over them. The search finds the quickest way as ever. Where
-- that runs through such ground, it is found once more with that ground walled off (Tier.Guarded): what would
-- kill them (HEAVY_ABOVE and over) where the way crosses any, else what is WEIGH_ABOVE over. The way round is
-- taken where it adds WEIGH_MORE or HEAVY_MORE seconds at the most. Seconds, never a share of the walk: twice as
-- long as a walk across a continent was a swim round its coast. Ground no worse than where the goal stands or
-- where you stand is never walled off, nor water. Ghosts go anywhere. A wall keeps a search small, and its
-- guess stays honest, where weighing each step had it look all round.
Tier.WEIGH_ABOVE, Tier.HEAVY_ABOVE, Tier.SHUN_ABOVE = 10, 15, 20
Tier.WEIGH_MORE, Tier.HEAVY_MORE = 60, 180
Tier.CALM, Tier.WEIGHED, Tier.HEAVY, Tier.SHUNNED = 1, 2, 3, 4   -- (a danger tile's bytes)

-- A world's roads, where they ship and line up with its nodes.
function Tier.RoadsOf(world, data)
	local roads = world and T.data.roads[world]
	if roads and data and roads.col == data.col and roads.row == data.row and roads.cols == data.cols then return roads end
end

-- A tile's road cells (CELLS * CELLS / 8 bytes), unpacked the first time; false for a tile with none.
function Tier.RoadTile(roads, tileRow, tileCol)
	if tileRow < 0 or tileCol < 0 or tileRow >= roads.rows or tileCol >= roads.cols then return false end
	local index = tileRow * roads.cols + tileCol + 1
	local open = roads.open
	if not open then
		open = {}
		roads.open = open
	end
	local tile = open[index]
	if tile == nil then
		local kept = roads.tiles[index]
		if kept and not roads.plain then kept = Unpacked(kept) end
		tile = (kept and #kept == CELLS * CELLS / 8) and kept or false
		open[index] = tile
	end
	return tile
end

-- Whether a cell is road.
function Tier.OnRoad(roads, row, col)
	if row < 0 or col < 0 then return false end
	local tile = Tier.RoadTile(roads, floor(row / CELLS), floor(col / CELLS))
	if not tile then return false end
	local at = (row % CELLS) * CELLS + col % CELLS
	return floor(byte(tile, floor(at / 8) + 1) / BIT[at % 8 + 1]) % 2 == 1
end

-- A tile's nodes a road runs through, read the first time: [the node's number in the tile] = its road cell
-- nearest the middle of the road's cells in it (0 to 63, as a node's place), where the way is drawn by; false
-- for a tile with none. (A node's row of 8 cells is one byte of its tile's.)
-- Precomputed popcount and column-sum tables for 8-bit road masks (avoids 64-bit inner loops per node).
Tier.BIT_COUNT, Tier.BIT_COLS, Tier.roadBytes, Tier.roadNodeBytes = {}, {}, {}, {}
for b = 0, 255 do
	local bits, cnt, colSum = b, 0, 0
	for c = 0, 7 do
		if bits % 2 == 1 then cnt, colSum = cnt + 1, colSum + c end
		bits = floor(bits / 2)
	end
	Tier.BIT_COUNT[b], Tier.BIT_COLS[b] = cnt, colSum
end
function Tier.RoadNodes(roads, tileRow, tileCol)
	local index = tileRow * roads.cols + tileCol + 1
	roads.nodesOpen = roads.nodesOpen or {}
	local nodes = roads.nodesOpen[index]
	if nodes == nil then
		nodes = false
		local tile = Tier.RoadTile(roads, tileRow, tileCol)
		if tile then
			local out = Tier.roadNodeBytes
			local bitCount, bitCols, rb = Tier.BIT_COUNT, Tier.BIT_COLS, Tier.roadBytes
			local rowStep = CELLS / 8
			for n = 0, NODES * NODES - 1 do
				local nodeRow, nodeCol = floor(n / NODES), n % NODES
				local first = nodeRow * 8 * rowStep + nodeCol + 1
				local b0, b1, b2, b3, b4, b5, b6, b7 = byte(tile, first), byte(tile, first + rowStep), byte(tile, first + 2 * rowStep),
					byte(tile, first + 3 * rowStep), byte(tile, first + 4 * rowStep), byte(tile, first + 5 * rowStep),
					byte(tile, first + 6 * rowStep), byte(tile, first + 7 * rowStep)
				local cell = 255
				if b0 + b1 + b2 + b3 + b4 + b5 + b6 + b7 > 0 then
					rb[0], rb[1], rb[2], rb[3], rb[4], rb[5], rb[6], rb[7] = b0, b1, b2, b3, b4, b5, b6, b7
					local count, rows, cols = 0, 0, 0
					for r = 0, 7 do
						local c = bitCount[rb[r]]
						if c > 0 then count, rows, cols = count + c, rows + c * r, cols + bitCols[rb[r]] end
					end
					if count >= Tier.ROAD_LEAST then
						local midRow, midCol, best, least = rows / count, cols / count, nil, nil
						for r = 0, 7 do
							local bits = rb[r]
							if bits > 0 then
								local dr2 = (r - midRow) ^ 2
								for c = 0, 7 do
									if bits % 2 == 1 then
										local far = dr2 + (c - midCol) ^ 2
										if not least or far < least then best, least = r * 8 + c, far end
									end
									bits = floor(bits / 2)
								end
							end
						end
						cell = best
					end
				end
				out[n + 1] = cell
			end
			nodes = char(unpack(out, 1, NODES * NODES))
			stats.reads = stats.reads + 1
		end
		roads.nodesOpen[index] = nodes
	end
	return nodes
end

-- The road cell a node is drawn by (0 to 63), where a road runs through it; else nil.
function Tier.RoadNode(roads, row, col)
	if row < 0 or col < 0 then return nil end
	local nodes = Tier.RoadNodes(roads, floor(row / NODES), floor(col / NODES))
	if not nodes then return nil end
	local cell = byte(nodes, (row % NODES) * NODES + col % NODES + 1)
	return cell < 255 and cell or nil
end

-- The nodes within ROAD_FREE of any of a search's goals ({ north, west, ... }).
-- Single-goal searches store the circle center and squared radius instead of a 256-slot hash table.
function Tier.Free(data, goals)
	local reach = ceil(Tier.ROAD_FREE / SIZE)
	if #goals == 2 then
		local row, col = NodeAt(data, goals[1], goals[2])
		return { r = row, c = col, r2 = reach * reach }
	end
	local free = table.create(0, floor(3.15 * reach * reach + 4 * reach + 1))
	for index = 1, #goals - 1, 2 do
		local row, col = NodeAt(data, goals[index], goals[index + 1])
		for dr = -reach, reach do
			for dc = -reach, reach do
				if dr * dr + dc * dc <= reach * reach then free[(row + dr) * STRIDE + col + dc] = true end
			end
		end
	end
	return free
end

-- Whether a node is no danger to a search kept to the roads only where it's dangerous (search.lives: the
-- levels tiles of the character's side; search.me: the level a danger begins at): nothing there that attacks
-- them is that level or higher. Kept to the roads everywhere (no search.lives), never.
function Tier.Safe(search, row, col)
	local lives = search.lives
	if not lives then return false end
	if row < 0 or col < 0 then return true end
	local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
	local roads = search.roads
	if tileRow >= roads.rows or tileCol >= roads.cols then return true end
	local tile = Tier.LivesTile(roads, lives, tileRow * roads.cols + tileCol + 1)
	return not tile or byte(tile, (row % NODES) * NODES + col % NODES + 1) < search.me
end

-- A tile of what lives round each node (a side's levels, roads.levels), unpacked the first time; false where
-- nothing lives in it.
function Tier.LivesTile(roads, lives, index)
	local open = lives.open
	if not open then
		open = {}
		lives.open = open
	end
	local tile = open[index]
	if tile == nil then
		local kept = lives[index]
		if kept and not roads.plain then kept = Unpacked(kept) end
		tile = (kept and #kept == NODES * NODES) and kept or false
		open[index] = tile
	end
	return tile
end

-- The danger at a place (T.Danger): the average level of what lives round it and attacks your side, over the
-- nodes within AROUND yards where anything does. A camp is judged by the land round it, not by the one spot it
-- stands on, where nothing may live. The levels data leaves out guards, rares, bosses and roamers already.
-- Kept by node in the side's levels (lives.around), at most KEPT places in all: they are towns and the people in them.
Tier.Around = { AROUND = 300, KEPT = 512, count = 0 }
function Tier.Around.Forget()
	for _, roads in pairs(T.data.roads or {}) do
		for _, lives in pairs(roads.levels or {}) do lives.around = nil end
	end
	Tier.Around.count = 0
end
function Tier.Around.Level(roads, lives, north, west)
	local A = Tier.Around
	local row, col = NodeAt(roads, north, west)
	local key = row * STRIDE + col
	local kept = lives.around
	local level = kept and kept[key]
	if level then return level end
	local reach = ceil(A.AROUND / SIZE)
	local sum, count = 0, 0
	for dr = -reach, reach do
		local r = row + dr
		for dc = -reach, reach do
			local c = col + dc
			if dr * dr + dc * dc <= reach * reach and r >= 0 and c >= 0 then
				local tileRow, tileCol = floor(r / NODES), floor(c / NODES)
				if tileRow < roads.rows and tileCol < roads.cols then
					local tile = Tier.LivesTile(roads, lives, tileRow * roads.cols + tileCol + 1)
					local here = tile and byte(tile, (r % NODES) * NODES + c % NODES + 1) or 0
					if here > 0 then sum, count = sum + here, count + 1 end
				end
			end
		end
	end
	level = count > 0 and floor(sum / count + 0.5) or 0
	if A.count >= A.KEPT then A.Forget() end
	kept = lives.around or {}
	lives.around = kept
	kept[key], A.count = level, A.count + 1
	return level
end
if Shy.Memory then
	Shy.Memory.Cache("Terrain: danger at places", Tier.Around.Forget, function() return Tier.Around.count end)
end

-- Shy.Way.Danger(world, north, west) -> level, danger: the level of what ordinarily lives round a place and
-- attacks your side (0: nothing does; nil: nothing is known of that world's ground yet); and how far that is
-- over you, by the levels the ways go round: "weighed" (WEIGH_ABOVE over you or more: the game shows them as
-- skulls), "heavy" (HEAVY_ABOVE: they would kill you), "shunned" (SHUN_ABOVE); false under that.
function T.Danger(world, north, west)
	local roads = world and T.data.roads[world]
	local lives = roads and roads.levels and roads.levels[UnitFactionGroup("player") or ""]
	if not (lives and north and west) then return nil end
	local level = Tier.Around.Level(roads, lives, north, west)
	local over = level - (UnitLevel("player") or 1)
	if level == 0 or over < Tier.WEIGH_ABOVE then return level, false end
	return level, over >= Tier.SHUN_ABOVE and "shunned" or over >= Tier.HEAVY_ABOVE and "heavy" or "weighed"
end

-- A tile's danger, a byte a node (Tier.CALM, WEIGHED, HEAVY, SHUNNED): how far over the character what attacks
-- them lives within reach there (search.danger, their side's levels; search.weigh, search.heavy, search.shun: the
-- levels each begins at). What is no worse than where the goal stands (search.dangerFloor) is CALM: going there is
-- going among it. So is water: what lives in it seldom comes after you, and it is the way to a boat. Kept with the
-- world's roads by side, level and floor. index: the tile's number, as Record gives it.
function Tier.Dangers(search)
	local roads = search.dangerRoads
	local open = roads.dangerOpen
	if not open or roads.dangerLives ~= search.danger or roads.dangerAt ~= search.weigh then
		open = {}
		roads.dangerOpen, roads.dangerLives, roads.dangerAt = open, search.danger, search.weigh
	end
	local floored = open[search.dangerFloor]
	if not floored then
		floored = {}
		open[search.dangerFloor] = floored
	end
	return floored
end

function Tier.DangerCode(search, level)
	if level >= search.shun then return Tier.SHUNNED end
	if level >= search.heavy then return Tier.HEAVY end
	if level >= search.weigh then return Tier.WEIGHED end
	return Tier.CALM
end

do
	local bytes = {}
	function Tier.DangerTile(search, index)
		local open = Tier.Dangers(search)
		local tile = open[index]
		if tile then return tile end
		local lives = Tier.LivesTile(search.dangerRoads, search.danger, index)
		local calm = Tier.CALM
		if not lives then
			tile = rep(char(calm), NODES * NODES)
		else
			local least, DangerCode, data = search.dangerFloor, Tier.DangerCode, search.data
			local ground = Tile(data, floor((index - 1) / data.cols), (index - 1) % data.cols)
			for n = 1, NODES * NODES do
				local code = DangerCode(search, byte(lives, n))
				if code <= least or (ground and byte(ground, (n - 1) * RECORD + 1) ~= NO_NODE and byte(ground, (n - 1) * RECORD + 2) % 2 == SWUM) then
					code = calm
				end
				bytes[n] = code
			end
			tile = char(unpack(bytes, 1, NODES * NODES))
		end
		open[index] = tile
		stats.reads = stats.reads + 1
		return tile
	end
end

-- A node's danger (its tier 0's), as Tier.DangerTile keeps it: CALM near a goal (search.calm) or off the ground.
function Tier.DangerAt(search, node)
	local row, col = floor(node / STRIDE), node % STRIDE
	local calm = search.calm
	if calm.r then
		local dr, dc = row - calm.r, col - calm.c
		if dr * dr + dc * dc <= calm.r2 then return Tier.CALM end
	elseif calm[node] then
		return Tier.CALM
	end
	local data = search.data
	local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
	if row < 0 or col < 0 or tileRow >= data.rows or tileCol >= data.cols then return Tier.CALM end
	return byte(Tier.DangerTile(search, tileRow * data.cols + tileCol + 1), (row - tileRow * NODES) * NODES + col - tileCol * NODES + 1)
end

-- How much longer a way round danger of a kind may be than the quickest, at the most: seconds.
function Tier.Limit(code, seconds)
	return seconds + (code == Tier.WEIGHED and Tier.WEIGH_MORE or Tier.HEAVY_MORE)
end

-- What a step onto or off a tier costs, as a share of its time: 1 on a road, a level up, near a goal or
-- where it's safe; else ROAD_OFF. (A node's other tiers by their look alone: the tunnel under a road is no road.)
function Tier.Toll(search, key)
	return Tier.TollOf(search, Tier.Tolls(search), key)
end

-- The same, with the tiles of tolls at hand (Tier.Tolls): a key's toll is its node's byte of them (Tier.TollTile).
function Tier.TollOf(search, tolls, key)
	local tierSpan = Tier.SPAN
	local tier = floor(key / tierSpan)
	local node = key - tier * tierSpan
	local row, col = floor(node / STRIDE), node % STRIDE
	local free = search.free
	if free.r then
		local dr, dc = row - free.r, col - free.c
		if dr * dr + dc * dc <= free.r2 then return 1 end
	elseif free[node] then
		return 1
	end
	local data = search.data
	local tileRow, tileCol = floor(row / NODES), floor(col / NODES)
	if row < 0 or col < 0 or tileRow >= data.rows or tileCol >= data.cols then
		-- (Off the world's ground: no record, no tiers.)
		if Tier.Safe(search, row, col) then return 1 end
		return (tier == 0 and Tier.RoadNode(search.roads, row, col)) and 1 or Tier.ROAD_OFF
	end
	local index = tileRow * data.cols + tileCol + 1
	local bits = byte(tolls[index] or Tier.TollTile(search, index), (row - tileRow * NODES) * NODES + col - tileCol * NODES + 1)
	if tier == 0 then return bits % 2 == 1 and 1 or Tier.ROAD_OFF end
	return (floor(bits / 2) % 2 == 1 or floor(bits / 2 ^ (1 + tier)) % 2 == 1) and 1 or Tier.ROAD_OFF
end

-- The tiles of tolls a search kept to the roads reads (roads.tollOpen): for the character's side and level
-- (roads.tollLives, roads.tollMe; a change of either starts them again). Searches share them: every search
-- going at a time is for the one character.
function Tier.Tolls(search)
	local roads = search.roads
	local open = roads.tollOpen
	if not open or roads.tollLives ~= search.lives or roads.tollMe ~= search.me then
		open = {}
		roads.tollOpen, roads.tollLives, roads.tollMe = open, search.lives, search.me
	end
	return open
end

-- A tile's nodes as a search kept to the roads sees them, a byte a node (as the tile's records lie): 1 where
-- a step onto its tier 0 costs nothing more (a road runs through it, it is a level up, or nothing there is a
-- danger to the character: Tier.Safe); 2 where nothing there is a danger; 2 ^ (1 + k) where its tier k (1 and
-- up) is a level up. Made once a tile (256 nodes) and read a byte a step, in place of three lookups and a
-- division a neighbour; search.free (the goal's surroundings) is looked at beside it. index: the tile's
-- number, as Record gives it.
do
	local bytes = {}
	function Tier.TollTile(search, index)
		local roads, data = search.roads, search.data
		local open = Tier.Tolls(search)
		local tile = open[index]
		if tile then return tile end
		local tileRow, tileCol = floor((index - 1) / data.cols), (index - 1) % data.cols
		local lives, me = search.lives, search.me
		local livesTile, allSafe
		if lives then
			if tileRow >= roads.rows or tileCol >= roads.cols then
				allSafe = true
			else
				livesTile = Tier.LivesTile(roads, lives, tileRow * roads.cols + tileCol + 1)
				if not livesTile then allSafe = true end
			end
		end
		local nodes
		local text = not allSafe and Tile(data, tileRow, tileCol) or nil
		local tiers = Tier.Tile(data, tileRow, tileCol)
		for n = 0, NODES * NODES - 1 do
			local safe = allSafe or (livesTile ~= nil and byte(livesTile, n + 1) < me)
			local bits
			if safe then
				bits = 3
			else
				if nodes == nil then
					nodes = (Tier.RoadTile(roads, tileRow, tileCol) and Tier.RoadNodes(roads, tileRow, tileCol)) or false
				end
				bits = ((nodes and byte(nodes, n + 1) < 255) or (text and byte(text, n * RECORD + 11) == T.ABOVE)) and 1 or 0
			end
			local at = tiers and tiers[n]
			if at then
				-- (Its tiers' looks, as Tier.Place reads them: the third byte of each tier's record.)
				local count, tiersText = byte(tiers.text, at), tiers.text
				for tier = 1, count - 1 do
					if byte(tiersText, at + 1 + tier * Tier.RECORD + 2) == T.ABOVE then bits = bits + (BIT[tier + 2] or 2 ^ (1 + tier)) end
				end
			end
			bytes[n + 1] = bits
		end
		tile = char(unpack(bytes, 1, NODES * NODES))
		open[index] = tile
		stats.reads = stats.reads + 1
		return tile
	end
end

-- Whether a floor up close (its cell and level) is off a road where that counts, for a search up close kept
-- to them (a job: its roads, free, lives and me, as its search's).
-- (Asked for every step up close: Tier.OnRoad read here, and each floor by arithmetic, with no call.)
-- Check free and cached node safety before reading road tiles (skips road lookups in safe zones).
function Tier.Off(job, row, col, level)
	if level == T.ABOVE then return false end
	local nodeRow, nodeCol = (row - row % 8) / 8, (col - col % 8) / 8
	local nodeKey = nodeRow * STRIDE + nodeCol
	local free = job.free
	if free.r then
		local dr, dc = nodeRow - free.r, nodeCol - free.c
		if dr * dr + dc * dc <= free.r2 then return false end
	elseif free[nodeKey] then
		return false
	end
	local safe
	if job._sNode == nodeKey then
		safe = job._sVal
	else
		safe = Tier.Safe(job, nodeRow, nodeCol)
		job._sNode, job._sVal = nodeKey, safe
	end
	if safe then return false end
	if row >= 0 and col >= 0 then
		local tr, tc = (row - row % CELLS) / CELLS, (col - col % CELLS) / CELLS
		local rKey = tr * 256 + tc
		local tile
		if job._rKey == rKey then
			tile = job._rTile
		else
			tile = Tier.RoadTile(job.roads, tr, tc)
			job._rKey, job._rTile = rKey, tile
		end
		if tile then
			local at = (row % CELLS) * CELLS + col % CELLS
			local bit = BIT[at % 8 + 1]
			if byte(tile, (at - at % 8) / 8 + 1) % (bit + bit) >= bit then return false end
		end
	end
	return true
end

-- What a step onto or off a floor up close costs, as Tier.Toll.
function Tier.CellToll(job, row, col, level)
	return Tier.Off(job, row, col, level) and Tier.ROAD_OFF or 1
end

-- How this character's ways keep to the roads now: false (they don't, or they are dead), "always", or "high" or
-- "auto" (where it's dangerous, Tier.Safe: what is too high for them, or their level and higher); then a number
-- that changes with it and with their level (danger counts by it whatever the mode).
function Tier.Kept()
	if Tier.dead then return false, 0 end
	local mode = T.Paths()
	local level = (UnitLevel("player") or 0) * 4
	if mode == "never" then return false, level end
	if mode == "always" then return "always", 1 + level end
	return mode, (mode == "high" and 3 or 2) + level
end

-- The ticks a way from a key to the goal takes, where its search keeps to roads and so knows only what its
-- steps cost: each step's over its toll, along the way, a goal's own as it was seeded (a way into a
-- pocket). Kept for each key gone by, for as long as what the search holds of it is the same.
function Tier.Real(search, key)
	local real, held, chain = search.real, search.realFor, Tier.chain
	if not real then
		real, held = {}, {}
		search.real, search.realFor = real, held
	end
	local n, at, after = 0, key, nil
	while true do
		local have = CostAt(search, at)
		if not have then
			after = 0
			break
		end
		if held[at] == have then
			after = real[at]
			break
		end
		n = n + 1
		chain[n] = at
		local way = floor(have / 2) % 16
		if way == 0 then break end
		at = Onward(search, at, way)
	end
	for index = n, 1, -1 do
		local each = chain[index]
		local have = CostAt(search, each)
		local ticks
		if not after then
			ticks = floor(have / KEPT)
		else
			-- (chain is shared. Past n it still holds nodes from an earlier, longer way.)
			local onto = index < n and chain[index + 1] or at
			local step = floor(have / KEPT) - floor((CostAt(search, onto) or 0) / KEPT)
			local way = floor(have / 2) % 16
			if way ~= LIFT and way ~= FALL then step = step * 2 / (Tier.Toll(search, each) + Tier.Toll(search, onto)) end
			ticks = after + step
		end
		real[each], held[each], after = ticks, have, ticks
	end
	return after
end

-- The seconds from a key a search is done with to its goal.
function Tier.Seconds(search, key)
	if search.roads then return Tier.Real(search, key) * TICK end
	return floor(CostAt(search, key) / KEPT) * TICK
end

-- A tile as it is kept unpacked: a text for one of one floor a cell (the steps from each cell, then
-- which are swum), or for one with more to say a table that reads its floors from the text where they
-- lie, nothing copied out: .s the text; .told[cell] where the cell's floors are told (the first's number *
-- 16 + how many: a cell's are together, floor 0 first), .records where they begin and .n how many there
-- are; .leads[cell] where the steps to floors other than 0 from the cell's floors are (the first's number
-- * 1024 + how many), .steps where they begin and .m how many. Floors and steps are kept field by field
-- (every one's first byte, then every one's second...): a field's bytes are much alike, and pack small.
-- false for one that doesn't unpack.
-- Where each cell's entries begin in a list of `count` kept field by field from `at` (the cells' low bytes
-- first, then their high bytes), into[cell] = the first's number * scale + how many. (Read a few hundred
-- bytes a call: a call a byte is most of what unpacking a city's tile costs; read into two tables kept for
-- it, not a new pair each time: a tile is unpacked again whenever it comes back into use, and the pairs were
-- most of what the ground threw away.)
-- (In turns: from the entry `from`, `last` the cell read last before it, until debugprofilestop() passes `till`.
-- Then where to go on from and that cell; nil once it is all read. It stops only where a cell begins: a cell
-- read is never left half counted.)
Close.LOOK = 256               -- entries read between looks at the clock
-- The milliseconds a frame spends at once on the searches up close asked in it: Close.NOW; NOW, as for anything else
-- asked, while a search someone waits on is still going. (At Close.NOW a way asked every frame left the frame's
-- work no time at all.)
function Close.Now()
	return Tier.waited and NOW or Close.NOW
end
-- The milliseconds a search up close asked now may take: what is left of the frame's Close.Now, and of the frame
-- work's share where it is asked in that (Tier.workTill, Tier.AsksWork's).
function Close.Left()
	local left, till = Close.Now() - spent, Tier.workTill
	if till then left = math.min(left, till - debugprofilestop()) end
	return left
end
local Index
do
	local lows, highs = {}, {}
	function Index(kept, at, count, into, scale, from, last, till)
		from = from or 1
		local looked = from
		for first = from, count, 16 do
			local final = first + 15 < count and first + 15 or count
			local a, b = at + first, at + count + first
			lows[1], lows[2], lows[3], lows[4], lows[5], lows[6], lows[7], lows[8], lows[9], lows[10], lows[11], lows[12], lows[13],
				lows[14], lows[15], lows[16] = byte(kept, a, a + final - first)
			highs[1], highs[2], highs[3], highs[4], highs[5], highs[6], highs[7], highs[8], highs[9], highs[10], highs[11], highs[12],
				highs[13], highs[14], highs[15], highs[16] = byte(kept, b, b + final - first)
			for index = first, final do
				local cell = lows[index - first + 1] + highs[index - first + 1] * 256
				if cell == last then
					into[cell] = into[cell] + 1
				else
					if till and index - looked >= Close.LOOK then
						looked = index
						if debugprofilestop() >= till then return index, last end
					end
					-- (A list not in the order of its cells: none is read a row at a time from then on, Close.Peek.)
					if last and cell < last then Close.whole = true end
					into[cell], last = (index - 1) * scale + 1, cell
				end
			end
		end
	end
end

-- A list looked into a row of cells at a time. Most tiles are unpacked for a place or two (where a way is asked
-- from, where it leads: a few cells of a tile of sixteen thousand), and a town's list is tens of thousands long:
-- read whole for one cell, it was most of what asking the ground of a new place cost. A list is in the order of
-- its cells (as the ground is made; Index says where one isn't), so a row's entries are found by halving and
-- read when a cell of that row is first asked of; past PEEKS rows (a search up close is crossing the tile) the
-- whole of it is read in the frames' work (Close.Work, a turn at a time: a town's list is a few milliseconds),
-- rows still read one at a time meanwhile, and then the table is a plain one again, as quick to read as it ever was.
Close.PEEKS = 24               -- rows of a list read one at a time before the whole of it is
Close.PEEK_LEAST = 512         -- a list shorter than this is read whole at once
Close.peeks = setmetatable({}, { __mode = "k" })   -- [told or leads] = { s, at, count, scale, rows = {}, n }
Close.reading = setmetatable({}, { __mode = "k" })   -- [told or leads] = its peek, while the whole of it is read in turns
Close.lazy = { __index = function(into, cell)
	local peek = Close.peeks[into]
	if not peek or type(cell) ~= "number" then return nil end
	local row = floor(cell / CELLS)
	if peek.rows[row] then return nil end
	stats.reads = stats.reads + 1
	local kept, at, count, scale = peek.s, peek.at, peek.count, peek.scale
	if Close.whole then
		Close.peeks[into], Close.reading[into] = nil, nil
		setmetatable(into, nil)
		Index(kept, at, count, into, scale)
		return into[cell]
	end
	if peek.n >= Close.PEEKS and not Close.reading[into] then
		Close.reading[into] = peek
		Tier.GoOn(Close.Work)
	end
	local from, stop = row * CELLS, (row + 1) * CELLS
	local low, high = 1, count + 1
	while low < high do
		local mid = floor((low + high) / 2)
		if byte(kept, at + mid) + byte(kept, at + count + mid) * 256 < from then low = mid + 1 else high = mid end
	end
	local last, at0, countAt = nil, at, at + count
	for index = low, count do
		local c = byte(kept, at0 + index) + byte(kept, countAt + index) * 256
		if c >= stop then break end
		if c == last then
			into[c] = into[c] + 1
		else
			into[c], last = (index - 1) * scale + 1, c
		end
	end
	peek.rows[row], peek.n = true, peek.n + 1
	return rawget(into, cell)
end }
function Close.Peek(kept, at, count, into, scale)
	if count < Close.PEEK_LEAST or Close.whole then return Index(kept, at, count, into, scale) end
	Close.peeks[into] = { s = kept, at = at, count = count, scale = scale, rows = {}, n = 0 }
	setmetatable(into, Close.lazy)
end
-- The lists past PEEKS rows read whole, for about `ms`, a turn at a time. (Each cell read whole says what its row
-- read alone says, so the two may meet in any order.) True while any is left.
function Close.Work(ms)
	local till = debugprofilestop() + ms
	for into, peek in pairs(Close.reading) do
		if debugprofilestop() >= till then return true end
		local from, last = Index(peek.s, peek.at, peek.count, into, peek.scale, peek.from, peek.last, till)
		if from then
			peek.from, peek.last = from, last
			return true
		end
		Close.peeks[into], Close.reading[into] = nil, nil
		setmetatable(into, nil)
	end
	return next(Close.reading) ~= nil
end
Tier.Close = Close   -- (for a test of how a tile's lists are read)

local function Unpack(kept)
	local plain = Close.PLAIN
	if not kept or #kept < plain then return false end
	if #kept == plain then return kept end
	local at = plain
	if #kept < at + 3 then return false end
	local floors = byte(kept, at + 1) + byte(kept, at + 2) * 256 + byte(kept, at + 3) * 65536
	at = at + 3
	if #kept < at + floors * 11 + 3 then return false end
	local told, leads = {}, {}
	local tile = { s = kept, told = told, leads = leads, records = at, n = floors }
	Close.Peek(kept, at, floors, told, 16)
	at = at + floors * 11
	local steps = byte(kept, at + 1) + byte(kept, at + 2) * 256 + byte(kept, at + 3) * 65536
	at = at + 3
	if #kept < at + steps * 4 then return false end
	tile.steps, tile.m = at, steps
	Close.Peek(kept, at, steps, leads, 1024)
	return tile
end

-- A tile that made room for another is kept a while as it was unpacked (ground.older, the OLDER let go of
-- last, each with when it was last used), until a rinse: a way led along goes back and forth over more tiles
-- than are kept, and each unpacked again was a few milliseconds and as much thrown away.
Tier.OLDER = 16
function Tier.Older(ground, index, tile, stamp)
	if type(tile) ~= "table" and type(tile) ~= "string" then return end
	local older, used = ground.older, ground.olderUsed
	if not older then
		older, used = {}, {}
		ground.older, ground.olderUsed = older, used
	end
	local n, oldest, least = 0, nil, nil
	for other, at in pairs(used) do
		n = n + 1
		if not least or at < least then oldest, least = other, at end
	end
	if n >= Tier.OLDER then older[oldest], used[oldest] = nil, nil end
	older[index], used[index] = tile, stamp
end

-- A tile's cells; 1 or 2 for one that is open all over; false for none. The Close.OPENED a player was last
-- near are kept unpacked; the one asked for longest ago makes room for another.
local clock = 0
local function CellTile(ground, tileRow, tileCol)
	if tileRow < 0 or tileCol < 0 or tileRow >= ground.rows or tileCol >= ground.cols then return false end
	local index = tileRow * ground.cols + tileCol + 1
	local open = ground.open
	if not open then
		open = {}
		ground.open, ground.opened, ground.used = open, 0, {}
	end
	local tile = open[index]
	if tile == nil then
		-- (Let go of lately: back as it was, not unpacked again.)
		local older = ground.older
		if older and older[index] ~= nil then
			tile, older[index], ground.olderUsed[index] = older[index], nil, nil
		else
			local kept = ground.tiles[index]
			if type(kept) == "string" then
				local began = debugprofilestop()
				if not ground.plain then kept = Unpacked(kept) end
				kept = Unpack(kept)
				local took = debugprofilestop() - began
				stats.unpackMs = stats.unpackMs + took
				if took > stats.unpackMost then stats.unpackMost = took end
			end
			tile = kept or false
			stats.tiles = stats.tiles + 1
		end
		if ground.opened >= Close.OPENED then
			local oldest, stamp
			for other, used in pairs(ground.used) do
				if not stamp or used < stamp then oldest, stamp = other, used end
			end
			Tier.Older(ground, oldest, open[oldest], stamp)
			open[oldest], ground.used[oldest] = nil, nil
			ground.opened = ground.opened - 1
		end
		open[index] = tile
		ground.opened = ground.opened + 1
	end
	clock = clock + 1
	ground.used[index] = clock
	return tile
end

-- The tile a cell is in and its number there (false for no ground).
local function CellIn(ground, row, col)
	if row < 0 or col < 0 then return false end
	local tile = CellTile(ground, floor(row / CELLS), floor(col / CELLS))
	return tile, (row % CELLS) * CELLS + col % CELLS
end

-- How many floors a cell has.
local function Floors(tile, at)
	if not tile then return 0 end
	if tile == 1 or tile == 2 then return 1 end
	local text = tile
	if type(tile) == "table" then
		local told = tile.told[at]
		if told then return told % 16 end
		text = tile.s
	end
	return byte(text, at + 1) > 0 and 1 or 0
end

-- A floor of a cell: the steps from it to the next cells' floor 0 (a byte: BIT[way] where that way can
-- be stepped), whether it is swum, whether a step leads every way, the level it is on, and where they
-- are told: its height, which quarter-cells of the cell are it, whether it is water deep enough to fall
-- into unharmed, whether it is steep ground (slid down), and its room (a number for the building's room
-- it is in, as the game names its rooms indoors: a shop, a hall, a cave; 0 the open air).
local function Floor(tile, at, k)
	if tile == 1 then return 255, false, true, 0 end
	if tile == 2 then return 255, true, true, 0 end
	local text = tile
	if type(tile) == "table" then
		text = tile.s
		local told = tile.told[at]
		if told then
			if k >= told % 16 then return 0, false, false, 0 end
			local n = tile.n
			local from = tile.records + floor(told / 16) + k + 1
			local steps, what = byte(text, from + 3 * n), byte(text, from + 4 * n)
			local mask = byte(text, from + 5 * n) + byte(text, from + 6 * n) * 256
			return steps, what % 2 == 1, floor(what / 8) % 2 == 1, floor(what / 2) % 4,
				(byte(text, from + 7 * n) + byte(text, from + 8 * n) * 256 - 20000) / 2, mask, floor(what / 16) % 2 == 1,
				floor(what / 32) % 2 == 1, byte(text, from + 9 * n) + byte(text, from + 10 * n) * 256
		end
	end
	if k > 0 or not text then return 0, false, false, 0 end
	local steps = byte(text, at + 1)
	return steps, floor(byte(text, CELLS * CELLS + floor(at / 8) + 1) / BIT[at % 8 + 1]) % 2 == 1, steps == 255, 0
end

-- The floors of the next cell a step leads to, that way from a floor whose steps to floor 0 are
-- `steps`: 2 ^ floor for each (0: none).
local function Leads(tile, at, k, way, steps)
	local onto = floor(steps / BIT[way]) % 2
	if type(tile) == "table" then
		local leads = tile.leads[at]
		if leads then
			local text, want, m = tile.s, k * 8 + way - 1, tile.m
			local from = tile.steps + floor(leads / 1024) + 1
			for spot = from, from + leads % 1024 - 1 do
				if byte(text, spot + 2 * m) == want then onto = onto + BIT[byte(text, spot + 3 * m) + 1] end
			end
		end
	end
	return onto
end

-- The cell a place is in, and where a cell's middle is.
local function CellAt(data, north, west)
	return floor(((32 - data.row) * TILE - north) / CELL), floor(((32 - data.col) * TILE - west) / CELL)
end
local function CellPlace(data, row, col)
	return (32 - data.row) * TILE - (row + 0.5) * CELL, (32 - data.col) * TILE - (col + 0.5) * CELL
end

-- Where a floor is: the middle of the quarter-cells that are it (its cell's middle where they aren't told).
local function FloorPlace(data, ground, row, col, k)
	local north, west = CellPlace(data, row, col)
	local tile, at = CellIn(ground, row, col)
	if type(tile) ~= "table" then return north, west end
	local _, _, _, _, _, mask = Floor(tile, at, k)
	if not mask or mask == 0 or mask == 65535 then return north, west end
	local rows, cols, count = 0, 0, 0
	for bit = 0, 15 do
		if mask % 2 == 1 then
			rows, cols, count = rows + floor(bit / 4), cols + bit % 4, count + 1
		end
		mask = floor(mask / 2)
	end
	return north + (1.5 - rows / count) * CELL / 4, west + (1.5 - cols / count) * CELL / 4
end

-- The floors a place may be on, as their numbers in `into`: those of its cell whose quarter-cell it is
-- in, else all of its cell's. Returns how many.
local function FloorsAt(data, ground, north, west, into)
	local row, col = CellAt(data, north, west)
	local tile, at = CellIn(ground, row, col)
	local count = Floors(tile, at)
	if count == 0 then return 0 end
	local cell = row * CSTRIDE + col
	if type(tile) ~= "table" or not tile.told[at] then
		into[1] = cell
		return 1
	end
	local quarter = floor(((32 - data.row) * TILE - north) / (CELL / 4)) % 4 * 4 + floor(((32 - data.col) * TILE - west) / (CELL / 4)) % 4
	local found = 0
	for k = 0, count - 1 do
		local _, _, _, _, _, mask = Floor(tile, at, k)
		if mask and floor(mask / 2 ^ quarter) % 2 == 1 then
			found = found + 1
			into[found] = k * FSTRIDE + cell
		end
	end
	if found == 0 then
		for k = 0, count - 1 do into[k + 1] = k * FSTRIDE + cell end
		found = count
	end
	return found
end

-- The search up close: as the one over nodes, from the floors the way leads to back toward the floors
-- asked from. It is kept for its goals as a job (job.near: what it found, as a search's CostAt; job.heap), so
-- asked again from a few steps on, where it has been already, it has the answer there and then; and where
-- it hasn't, it is steered there and goes on. What a frame can't spare is done over the frames that follow.
local jobs = {}                -- the jobs kept, the one asked for longest ago first

-- What is left from a cell to the cell aimed at, at the least: the straight line; weighed over what it is
-- (Close.EAGER), so the search heads for the player and finds a way within a little of the quickest after looking
-- at far less. (The line, not the steps a cell at a time, cornerwise then straight: of the many ways of as
-- many steps over open ground, that led along the one furthest from the line, an elbow nobody walks; by the
-- line the way found keeps beside it, and what turns it is what stands in the way.)
local function Least(r, c, row, col)
	local dr, dc = r - row, c - col
	return (dr * dr + dc * dc) ^ 0.5 * Close.AHEAD
end

-- A job for a search's goals (goals[1 .. goalCount]; costs: the 64ths of a second from each to the place, none
-- for 0): the Close.JOBS asked for last are kept. (The one that makes room gives the new one its floors and heap,
-- emptied: a search up close for a way led along holds tens of thousands of floors, and each thrown away was
-- most of what the ground threw away. Nothing holds a job once it has made room. Tier.spare is let go at a rinse.)
-- Evict the oldest idle close job first (FIFO, falling back to oldest pending only when all slots are active)
-- and recycle its tables through Tier.spare.
Tier.spare = {}
local function CloseBegin(search, ground, goals, goalCount, costs)
	if #jobs >= Close.JOBS then
		local evictIdx
		for idx = 1, #jobs do
			if not closePending[jobs[idx]] then
				evictIdx = idx
				break
			end
		end
		local oldest = table.remove(jobs, evictIdx or 1)
		closePending[oldest] = nil
		if oldest.search.job == oldest then oldest.search.job = nil end
		local spare = Tier.spare
		if #spare < 4 then
			local heap = oldest.heap
			for index = 1, heap.n do heap[index] = nil end
			heap.n = 0
			wipe(oldest.near)
			wipe(oldest.goals)
			wipe(oldest.wanted)
			spare[#spare + 1] = { near = oldest.near, heap = heap, goals = oldest.goals, wanted = oldest.wanted }
			Rinsing.Arm()
		end
		oldest.near, oldest.heap = nil, nil
	end
	local reuse = table.remove(Tier.spare)
	local jobGoals = reuse and reuse.goals or {}
	jobGoals.n = goalCount
	local job = { search = search, ground = ground, goals = jobGoals, near = reuse and reuse.near or {}, heap = reuse and reuse.heap or { n = 0 },
		wanted = reuse and reuse.wanted or {}, looked = 0, most = Close.MOST,
		wade = search.water and 1 or WADE, roads = search.roads, free = search.free, lives = search.lives,
		me = search.me, asked = GetTime() }
	for index = 1, goalCount do
		job.goals[index] = goals[index]
		local cost = costs and costs[index] or 0
		job.near[goals[index]] = cost * CKEPT
		Push(job.heap, cost * CSPAN + goals[index])
	end
	jobs[#jobs + 1] = job
	search.job = job
	return job
end

-- Whether a job is for these goals (goals[1 .. goalCount]), in this order.
local function CloseFor(job, goals, goalCount)
	local own = job.goals
	if own.n ~= goalCount then return false end
	for index = 1, goalCount do
		if own[index] ~= goals[index] then return false end
	end
	return true
end

-- The floor asked from (starts[1 .. startCount]) that a job is done with already, the quickest; nil for none.
local function CloseKnown(job, starts, startCount)
	local near, best, least = job.near, nil, nil
	for index = 1, startCount do
		local have = near[starts[index]]
		if have and have % 2 == 1 and (not least or have < least) then best, least = starts[index], have end
	end
	return best
end

-- Aims a job at the floors asked from: what it has still to look at is ranked anew by how near it is to
-- them (they are a cell of each other: the first is aimed at).
local function CloseAim(job, starts, startCount)
	local wanted = job.wanted
	wipe(wanted)
	for index = 1, startCount do wanted[starts[index]] = true end
	job.found = nil
	local aim = starts[1] % FSTRIDE
	local row, col = floor(aim / CSTRIDE), aim % CSTRIDE
	if job.row == row and job.col == col then return end
	local steer = job.row ~= nil
	job.row, job.col = row, col
	if not steer then return end
	-- (Ranked anew where it stands, as Steer does: no new heap each time someone takes a step.)
	local near, heap = job.near, job.heap
	local n = 0
	-- (Those already ranked marked where they are kept, as Steer does.)
	for index = 1, heap.n do
		local id = heap[index] % CSPAN
		local have = near[id]
		if have % 2 == 0 then
			near[id] = -1 - have
			n = n + 1
			local cell = id % FSTRIDE
			heap[n] = floor(floor(have / CKEPT) + Least(floor(cell / CSTRIDE), cell % CSTRIDE, row, col)) * CSPAN + id
		end
	end
	for index = 1, n do
		local id = heap[index] % CSPAN
		near[id] = -1 - near[id]
	end
	Tier.Heapify(heap, n)
end

-- Looks at floors for up to `ms` milliseconds (or until it finds one asked from: job.found; or has nothing
-- more to look at, or has looked at as many as it may: job.done).
function CloseStep(job, ms)
	local ground, near, heap, wanted, row, col, wade = job.ground, job.near, job.heap, job.wanted, job.row, job.col, job.wade
	-- (Aimed at the floors asked from; or, lean 0, nearest first all round: Pocket's ways in.)
	local ahead = Close.AHEAD * (job.lean or 1)
	-- (Only through the nodes job.corridor has, where it has any: a way led along, the way over nodes and round it.)
	local corridor = job.corridor
	-- (Kept to the roads: Tier.CellToll.)
	local roads, jfree = job.roads, job.free
	local jfr, jfc, jfr2 = jfree and jfree.r, jfree and jfree.c, jfree and jfree.r2
	local began = debugprofilestop()
	-- The tile the last cell looked round was in: most of a cell's neighbours are in it too.
	local lastRow, lastCol, lastTile, lastKind = -1, -1, false, -1
	local looked, most = job.looked, job.most
	-- (Nearest first all round, lean 0: nothing past job.cap, 64ths of a second. Pocket.Joined.)
	local cap = job.cap and job.cap * CKEPT
	-- (As Step: the heap popped and pushed in place, Least worked out here, and a step looked at only where it
	-- could make a way quicker: no step is quicker than a walk on open ground, STEP or SLANT.)
	local byte, floor, sqrt, Leads, CellTile, CellToll = byte, floor, sqrt, Leads, CellTile, Tier.CellToll
	local ROW, COL, BACK, BIT, CKEPT, CSPAN, FSTRIDE, CSTRIDE = ROW, COL, BACK, BIT, CKEPT, CSPAN, FSTRIDE, CSTRIDE
	local hn = heap.n
	local read = stats.reads
	while true do
		if hn == 0 or looked >= most then
			job.done = true
			break
		end
		-- (The stopwatch every so many floors, and after anything was read of the ground (a tile unpacked, a row of
		-- one's lists): looking at it costs too.)
		if (looked % 32 == 0 or stats.reads ~= read) and debugprofilestop() - began >= ms then break end
		read = stats.reads
		local top, last = heap[1], heap[hn]
		heap[hn] = nil
		hn = hn - 1
		if hn > 0 then
			local at = 1
			while true do
				local down = at + at
				if down > hn then break end
				local child = heap[down]
				if down < hn then
					local right = heap[down + 1]
					if right < child then down, child = down + 1, right end
				end
				if child >= last then break end
				heap[at] = child
				at = down
			end
			heap[at] = last
		end
		local id = top % CSPAN
		local have = near[id]
		if cap and have > cap then
			job.done, job.capped = true, true
			break
		end
		if have % 2 == 0 then
			near[id] = have + 1
			looked = looked + 1
			if wanted[id] then
				job.found = id
				break
			end
			local sofar = (have - have % CKEPT) / CKEPT
			local cell = id % FSTRIDE
			local k = (id - cell) / FSTRIDE
			local c = cell % CSTRIDE
			local r = (cell - c) / CSTRIDE
			local pr, pc = (r - r % CELLS) / CELLS, (c - c % CELLS) / CELLS
			if pr ~= lastRow or pc ~= lastCol then
				lastRow, lastCol, lastTile = pr, pc, CellTile(ground, pr, pc)
				lastKind = not lastTile and -1 or (lastTile == 1 or lastTile == 2) and 0 or (type(lastTile) == "string" and 1 or 2)
			end
			local wet, levelHere, upHere, deep, steepHere
			local pat = (r % CELLS) * CELLS + c % CELLS
			if lastKind == 0 then
				wet, levelHere = lastTile == 2, 0
			elseif lastKind == 1 then
				wet, levelHere = floor(byte(lastTile, CELLS * CELLS + (pat - pat % 8) / 8 + 1) / BIT[pat % 8 + 1]) % 2 == 1, 0
			elseif lastKind == 2 then
				local ptold = lastTile.told[pat]
				if ptold and k < ptold % 16 then
					local n, ps = lastTile.n, lastTile.s
					local from = lastTile.records + (ptold - ptold % 16) / 16 + k + 1
					local what = byte(ps, from + 4 * n)
					wet = what % 2 == 1
					levelHere = floor(what / 2) % 4
					upHere = (byte(ps, from + 7 * n) + byte(ps, from + 8 * n) * 256 - 20000) / 2
					deep = floor(what / 16) % 2 == 1
					steepHere = floor(what / 32) % 2 == 1
				elseif k == 0 then
					wet, levelHere = floor(byte(lastTile.s, CELLS * CELLS + (pat - pat % 8) / 8 + 1) / BIT[pat % 8 + 1]) % 2 == 1, 0
				else
					wet, levelHere = false, 0
				end
			else
				wet, levelHere = false, 0
			end
			local wetW = wet and wade or 1
			local toll, pSafe, pnr8, pnc8
			if roads then
				pnr8, pnc8 = r - r % 8, c - c % 8
				local pnr, pnc = pnr8 / 8, pnc8 / 8
				local pnode = pnr * STRIDE + pnc
				if jfr and ((pnr - jfr) * (pnr - jfr) + (pnc - jfc) * (pnc - jfc) <= jfr2) or (not jfr and jfree[pnode]) then
					pSafe = true
				elseif job._sNode == pnode then
					pSafe = job._sVal
				else
					pSafe = Tier.Safe(job, pnr, pnc)
					job._sNode, job._sVal = pnode, pSafe
				end
				toll = pSafe and 1 or CellToll(job, r, c, levelHere)
			end
			local fallCheck = upHere and not deep
			local k32 = k * 32
			for way = 1, 8 do
				local nr, nc = r + ROW[way], c + COL[way]
				if nr >= 0 and nc >= 0 and (not corridor or corridor[(nr - nr % 8) / 8 * STRIDE + (nc - nc % 8) / 8]) then
					local tileRow, tileCol = (nr - nr % CELLS) / CELLS, (nc - nc % CELLS) / CELLS
					if tileRow ~= lastRow or tileCol ~= lastCol then
						lastRow, lastCol, lastTile = tileRow, tileCol, CellTile(ground, tileRow, tileCol)
						lastKind = not lastTile and -1 or (lastTile == 1 or lastTile == 2) and 0 or (type(lastTile) == "string" and 1 or 2)
					end
					if lastKind >= 0 and (k == 0 or lastKind == 2) then
						local tile = lastTile
						local at = (nr % CELLS) * CELLS + nc % CELLS
						local back = BACK[way]
						local walk = way % 2 == 1 and STEP or SLANT
						local cellId = nr * CSTRIDE + nc
						local sameSafe = pSafe and nr >= pnr8 and nr < pnr8 + 8 and nc >= pnc8 and nc < pnc8 + 8
						if k == 0 then
							-- Floor 0: tile.leads only holds steps to floors > 0, so steps bit alone decides reachability.
							local ntold = lastKind == 2 and tile.told[at] or nil
							if not ntold then
								local steps, swum, open
								if lastKind == 0 then
									steps, swum, open = 255, tile == 2, true
								else
									local text = lastKind == 1 and tile or tile.s
									steps = byte(text, at + 1)
									if floor(steps / BIT[back]) % 2 == 1 then
										open = steps == 255
										swum = floor(byte(text, CELLS * CELLS + (at - at % 8) / 8 + 1) / BIT[at % 8 + 1]) % 2 == 1
									else
										steps = nil
									end
								end
								if steps then
									local had = near[cellId]
									if not had or (sofar + walk + 1) * CKEPT <= had then
										local step = walk * (wetW + (swum and wade or 1)) / 2
										if not open then step = step * TIGHT end
										if roads and not sameSafe then
											step = step * (toll + CellToll(job, nr, nc, T.GROUND)) / 2
										end
										local reached = sofar + floor(step + 0.5)
										if not had or (reached + 1) * CKEPT <= had then
											near[cellId] = reached * CKEPT + back * 2
											local entry
											if ahead == 0 then
												entry = reached * CSPAN + cellId
											else
												local dr, dc = nr - row, nc - col
												entry = floor(reached + sqrt(dr * dr + dc * dc) * ahead) * CSPAN + cellId
											end
											local up = hn + 1
											hn = up
											while up > 1 do
												local parent = (up - up % 2) / 2
												local above = heap[parent]
												if above <= entry then break end
												heap[up] = above
												up = parent
											end
											heap[up] = entry
										end
									end
								end
							else
								local floors = ntold % 16
								local tn, ts = tile.n, tile.s
								local recBase = tile.records + (ntold - floors) / 16 + 1
								local backBit = BIT[back]
								local heur
								for from = 0, floors - 1 do
									local rec = recBase + from
									if floor(byte(ts, rec + 3 * tn) / backBit) % 2 == 1 then
										local next = from * FSTRIDE + cellId
										local had = near[next]
										if not had or (sofar + walk + 1) * CKEPT <= had then
											local what = byte(ts, rec + 4 * tn)
											local swum = what % 2 == 1
											local open = floor(what / 8) % 2 == 1
											local step = walk * (wetW + (swum and wade or 1)) / 2
											if not open then step = step * TIGHT end
											if roads and not sameSafe then
												step = step * (toll + CellToll(job, nr, nc, floor(what / 2) % 4)) / 2
											end
											if fallCheck then
												local upThere = (byte(ts, rec + 7 * tn) + byte(ts, rec + 8 * tn) * 256 - 20000) / 2
												local fall, straight = upThere - upHere, way % 2 == 1
												local steepThere = floor(what / 32) % 2 == 1
												if fall > (straight and Tier.SLIDE_STRAIGHT or Tier.SLIDE_CORNER)
													or (not steepHere and not steepThere and fall > (straight and Tier.FALL_STRAIGHT or Tier.FALL_CORNER)) then
													step = step + fall * Tier.FALL_TICKS
												end
											end
											local reached = sofar + floor(step + 0.5)
											if not had or (reached + 1) * CKEPT <= had then
												near[next] = reached * CKEPT + back * 2
												if not heur then
													if ahead == 0 then
														heur = 0
													else
														local dr, dc = nr - row, nc - col
														heur = sqrt(dr * dr + dc * dc) * ahead
													end
												end
												local entry = floor(reached + heur) * CSPAN + next
												local up = hn + 1
												hn = up
												while up > 1 do
													local parent = (up - up % 2) / 2
													local above = heap[parent]
													if above <= entry then break end
													heap[up] = above
													up = parent
												end
												heap[up] = entry
											end
										end
									end
								end
							end
						else
							-- Floor > 0: scan tile.leads once per neighbor for entries targeting k along back.
							local tleads = tile.leads[at]
							if tleads then
								local ts, tm = tile.s, tile.m
								local lcount = tleads % 1024
								local lfrom = tile.steps + (tleads - lcount) / 1024 + 1
								local wantWay = back - 1
								local ntold, ntoldRead, heur
								for spot = lfrom, lfrom + lcount - 1 do
									if byte(ts, spot + 3 * tm) == k then
										local wb = byte(ts, spot + 2 * tm)
										if wb % 8 == wantWay then
											local from = (wb - wantWay) / 8
											if not ntoldRead then ntold, ntoldRead = tile.told[at], true end
											local valid
											if ntold then
												valid = from < ntold % 16
											else
												valid = from == 0 and byte(ts, at + 1) > 0
											end
											if valid then
												local next = from * FSTRIDE + cellId
												local had = near[next]
												if not had or (sofar + walk + 1) * CKEPT <= had then
													local swum, open, levelThere, upThere, steepThere
													if ntold then
														local tn = tile.n
														local rec = tile.records + (ntold - ntold % 16) / 16 + from + 1
														local what = byte(ts, rec + 4 * tn)
														swum = what % 2 == 1
														open = floor(what / 8) % 2 == 1
														levelThere = floor(what / 2) % 4
														if fallCheck then
															upThere = (byte(ts, rec + 7 * tn) + byte(ts, rec + 8 * tn) * 256 - 20000) / 2
															steepThere = floor(what / 32) % 2 == 1
														end
													else
														local steps = byte(ts, at + 1)
														open = steps == 255
														swum = floor(byte(ts, CELLS * CELLS + (at - at % 8) / 8 + 1) / BIT[at % 8 + 1]) % 2 == 1
													end
													local step = walk * (wetW + (swum and wade or 1)) / 2
													if not open then step = step * TIGHT end
													if roads and not sameSafe then
														step = step * (toll + CellToll(job, nr, nc, levelThere or T.GROUND)) / 2
													end
													if upThere then
														local fall, straight = upThere - upHere, way % 2 == 1
														if fall > (straight and Tier.SLIDE_STRAIGHT or Tier.SLIDE_CORNER)
															or (not steepHere and not steepThere and fall > (straight and Tier.FALL_STRAIGHT or Tier.FALL_CORNER)) then
															step = step + fall * Tier.FALL_TICKS
														end
													end
													local reached = sofar + floor(step + 0.5)
													if not had or (reached + 1) * CKEPT <= had then
														near[next] = reached * CKEPT + k32 + back * 2
														if not heur then
															if ahead == 0 then
																heur = 0
															else
																local dr, dc = nr - row, nc - col
																heur = sqrt(dr * dr + dc * dc) * ahead
															end
														end
														local entry = floor(reached + heur) * CSPAN + next
														local up = hn + 1
														hn = up
														while up > 1 do
															local parent = (up - up % 2) / 2
															local above = heap[parent]
															if above <= entry then break end
															heap[up] = above
															up = parent
														end
														heap[up] = entry
													end
												end
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
	heap.n = hn
	stats.cells = stats.cells + looked - job.looked
	job.looked = looked
end

-- The floor a player is taken to be on, of those a place may be on: the one a few steps lead to from the
-- floor they were last seen on (Tier.rider: T.Saw follows them every second), so that a balcony walked up
-- to isn't left for the hall under it; else the one walked onto from where the last way began (a step off
-- it, or the same), so that a bridge isn't left for the road under it by crossing it. Just off a flight
-- (Tier.landed), it is the one nearest the flight master's height (Tier.LandedAt). A flight lands beside
-- its master. With no master known nearby, it is the topmost. Where that says nothing (a first look, a
-- lift), all of them. With the place (north, west), and nothing said: its halls first on Ironforge's or the
-- Undercity's map (Tier.HallsFirst).
local stood = {}               -- [ground] = the floor the last way began on
local function Standing(ground, starts, count, north, west)
	if count > 1 and Tier.landed then
		local at = type(Tier.landed) == "number" and Tier.landed
		local best, high
		for index = 1, count do
			local cell = starts[index] % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local height = select(5, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(starts[index] / FSTRIDE)))
			local rank = height and (at and -math.abs(height - at) or height)
			if rank and (not high or rank > high) then best, high = index, rank end
		end
		if best then
			starts[1] = starts[best]
			return 1
		end
	end
	local rider = Tier.rider
	-- (First seen and not yet known which: of those indoors or not, as the game says they are. T.Saw.)
	if count > 1 and rider and rider.ground == ground and not rider.floor and rider.choices then
		local kept = 0
		for index = 1, count do
			if rider.choices[starts[index]] then
				kept = kept + 1
				starts[index], starts[kept] = starts[kept], starts[index]
			end
		end
		if kept > 0 then count = kept end
	end
	-- (A floor of the same cell they are known to stand on, though the spot's quarter isn't of it.)
	if count > 0 and rider and rider.ground == ground and rider.floor and rider.floor % FSTRIDE == starts[1] % FSTRIDE then
		local among = false
		for index = 1, count do among = among or starts[index] == rider.floor end
		if not among then
			starts[1] = rider.floor
			return 1
		end
	end
	if count > 1 and rider and rider.ground == ground and rider.floor then
		local reach = Tier.Reach(ground, rider.floor)
		-- (Nearest in steps first: of a ramp's turns over each other, the one they are on.)
		local best, least
		for index = 1, count do
			local steps = reach[starts[index]]
			if steps and (not least or steps < least) then best, least = starts[index], steps end
		end
		if best then
			starts[1] = best
			return 1
		end
	end
	local was = stood[ground]
	if count < 2 or not was then return Tier.HallsFirst(ground, starts, count, north, west) end
	local wasK, wasCell = floor(was / FSTRIDE), was % FSTRIDE
	local wasRow, wasCol = floor(wasCell / CSTRIDE), wasCell % CSTRIDE
	local tile, at = CellIn(ground, wasRow, wasCol)
	local kept = 0
	for index = 1, count do
		local id = starts[index]
		local cell = id % FSTRIDE
		local dr, dc = floor(cell / CSTRIDE) - wasRow, cell % CSTRIDE - wasCol
		local on = id == was
		if not on and tile and dr >= -1 and dr <= 1 and dc >= -1 and dc <= 1 and (dr ~= 0 or dc ~= 0) then
			on = floor(Leads(tile, at, wasK, WAY[dr][dc], (Floor(tile, at, wasK))) / 2 ^ floor(id / FSTRIDE)) % 2 == 1
		end
		if on then
			kept = kept + 1
			starts[kept] = id
		end
	end
	return kept > 0 and kept or Tier.HallsFirst(ground, starts, count, north, west)
end

-- A place nobody is known to stand on, on a map you can only be inside of (T.data.insideAreas): its halls
-- first, not the mountain or the ruins above. A route's line from Ironforge's flight master began on the
-- peak and walked down the mountain's outside. Returns how many are kept first.
Tier.worldOf = setmetatable({}, { __mode = "k" })   -- [ground] = its world
function Tier.HallsFirst(ground, starts, count, north, west)
	local areas = T.data.insideAreas
	if count < 2 or not north or not areas then return count end
	local world = Tier.worldOf[ground]
	if world == nil then
		world = false
		for each, floors in pairs(T.data.floors) do
			if floors == ground then world = each end
		end
		Tier.worldOf[ground] = world
	end
	local inside = false
	for _, area in pairs(areas) do
		if area[1] == world and north >= area[2] and north <= area[3] and west >= area[4] and west <= area[5] then
			inside = true
			break
		end
	end
	if not inside then return count end
	local kept = 0
	for index = 1, count do
		local id = starts[index]
		if Tier.LookOf(ground, id) == T.UNDER then
			kept = kept + 1
			starts[index], starts[kept] = starts[kept], id
		end
	end
	return kept > 0 and kept or count
end

-- Which tier a place is on (Tiers, above) -------------------------------------------------------------
Tier.GroundOf, Tier.stood = GroundOf, stood

-- The tier node (row, col) of `n` tiers (text, at: Tier.Of's) has floor `id` on: floor 0's by the node's
-- map, another's as the ground tells it (Tier.Storey), else by its height (a cell of one floor keeps none).
function Tier.OfFloor(data, ground, row, col, n, text, at, id)
	local k, cell = floor(id / FSTRIDE), id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	if k > 0 then
		local told = Tier.Storey(data, row, col, k, (r % 8) * 8 + c % 8)
		if told then return told end
		local _, _, _, _, height = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, k)
		if height then return Tier.Spanned(text, at, n, height) end
	end
	return Tier.Mapped(text, at, n, (r % 8) * 8 + c % 8)
end

-- The key of whoever is at a place, on node (row, col): the tier of the floor they stand on, of those there
-- (FloorsAt; the one walked onto from where they last stood: Standing), else of the first there. pick:
-- "low" the lowest floor there (a lift's foot), "high" the highest (its head). Tier 0 for a node of one
-- tier, a place off the node (no node where it is: the nearest's), or ground up close not kept.
function Tier.At(data, ground, row, col, north, west, pick)
	local node = row * STRIDE + col
	local n, text, at = Tier.Of(data, row, col)
	if n <= 1 or not ground then return node end
	-- (A height asked for: the node's tier whose span holds it, where no floor at the place is near it. A stop a
	-- few yards off its floor, in a doorway, is still on that floor: Ironforge's tram, whose only floor at the
	-- spot itself is the mountain's top, over two hundred yards above the hall.)
	local spanned = type(pick) == "number" and Tier.Spanned(text, at, n, pick) * Tier.SPAN + node
	local cellRow, cellCol = CellAt(data, north, west)
	if floor(cellRow / 8) ~= row or floor(cellCol / 8) ~= col then return spanned or node end
	local floors = Tier.floors
	local count = FloorsAt(data, ground, north, west, floors)
	if count == 0 then return spanned or node end
	local id = floors[1]
	if pick == "high" then
		id = floors[count]
	elseif spanned then
		-- A height: the floor nearest it, if it is near.
		local least
		for index = 1, count do
			local cell = floors[index] % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local height = select(5, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(floors[index] / FSTRIDE)))
			if height and (not least or math.abs(height - pick) < least) then id, least = floors[index], math.abs(height - pick) end
		end
		if not least or least > Tier.UP_NEAR then return spanned end
	elseif not pick then
		Standing(ground, floors, count, north, west)
		id = floors[1]
	end
	return Tier.OfFloor(data, ground, row, col, n, text, at, id) * Tier.SPAN + node
end

-- The tier a walk starts on, from a height. Used when a walk starts at a stop, not where you stand.
-- Ironforge's flight master is in the hall. Without his height the walk would start on the mountain's top.
-- nil if there's no ground there.
function Tier.Start(world, north, west, height)
	local data = T.data.nodes[world]
	if not data then return nil end
	local row, col = Tier.Stand(data, north, west)
	if not row then return nil end
	return Tier.At(data, GroundOf(world, data), row, col, north, west, height)
end

-- Someone first seen where there are several floors (a login, a hearthstone: Ironforge's halls under the
-- mountain's top, a camp in a cave under a mesa) stands on one nothing says yet (Tier.rider.floor nil). Asked
-- from there (within Tier.SAME yards), the keys of the tiers of those floors, when more than one: the way is
-- worked out from each and the quickest taken (Answer); nil otherwise.
Tier.SAME, Tier.here = 3, {}
Tier.LED = 12                  -- yards from where someone was last seen within which a way found is the way they are led along
Tier.BACK = 3                  -- floors of that way behind the one they were on that they may still be taken to have gone back to
Tier.unsureKeys, Tier.unsureSeen = {}, {}
function Tier.Unsure(data, world, north, west)
	local rider = Tier.rider
	if rider.floor or rider.world ~= world or not rider.north
		or (north - rider.north) ^ 2 + (west - rider.west) ^ 2 > Tier.SAME * Tier.SAME then
		return nil
	end
	local ground = GroundOf(world, data)
	if not ground or rider.ground ~= ground then return nil end
	local row, col = Stand(data, north, west)
	if not row then return nil end
	local n, text, at = Tier.Of(data, row, col)
	local cellRow, cellCol = CellAt(data, north, west)
	if n <= 1 or floor(cellRow / 8) ~= row or floor(cellCol / 8) ~= col then return nil end
	local floors = Tier.here
	local count = Standing(ground, floors, FloorsAt(data, ground, north, west, floors))
	local keys, seen_, kn = Tier.unsureKeys, Tier.unsureSeen, 0
	wipe(seen_)
	for index = 1, count do
		local key = Tier.OfFloor(data, ground, row, col, n, text, at, floors[index]) * Tier.SPAN + row * STRIDE + col
		if not seen_[key] then
			seen_[key] = true
			kn = kn + 1
			keys[kn] = key
		end
	end
	for index = #keys, kn + 1, -1 do keys[index] = nil end
	return kn > 1 and keys or nil
end

-- The floors of a key's node that are on its tier, into into[1 ...]: how many.
function Tier.FloorsOf(data, ground, key, into)
	local _, row, col, tier = Tier.Node(key)
	local n, text, at = Tier.Of(data, row, col)
	local count = 0
	for r = row * 8, row * 8 + 7 do
		for c = col * 8, col * 8 + 7 do
			local tile, cell = CellIn(ground, r, c)
			for k = 0, Floors(tile, cell) - 1 do
				local id = k * FSTRIDE + r * CSTRIDE + c
				if (n > 1 and Tier.OfFloor(data, ground, row, col, n, text, at, id) or 0) == tier then
					count = count + 1
					into[count] = id
				end
			end
		end
	end
	return count
end

-- A way found from floor `id`: where it isn't known which floor someone stands on, and `id` is one of those at
-- their place, it is the one.
function Tier.Settle(data, ground, id)
	local rider = Tier.rider
	if rider.floor or rider.ground ~= ground or not rider.north then return end
	local floors = Tier.here
	for index = 1, FloorsAt(data, ground, rider.north, rider.west, floors) do
		if floors[index] == id then
			rider.floor, rider.choices = id, nil
			return
		end
	end
end

-- The floors on `level` nearest a cell that has none on it, into into[1 ...]: those of the nearest ring of
-- cells round it that has any which lead anywhere, Close.LEVEL_ROUND cells off at the most. How many (0 for
-- none that near). The last answer is kept: a way being worked out asks it again in every frame.
Pocket.levelled, Pocket.levelFor = {}, {}
function Pocket.Level(ground, row, col, level, into)
	local kept = Pocket.levelFor
	if kept.ground == ground and kept.row == row and kept.col == col and kept.level == level then
		for index = 1, kept.n do into[index] = kept[index] end
		return kept.n
	end
	local count = 0
	for ring = 1, Close.LEVEL_ROUND do
		for r = row - ring, row + ring do
			-- (A ring's cells: all of its top and bottom rows, the two ends of those between.)
			local edge = r == row - ring or r == row + ring
			for c = col - ring, col + ring, edge and 1 or 2 * ring do
				local tile, cell = CellIn(ground, r, c)
				for k = 0, Floors(tile, cell) - 1 do
					local _, _, _, look = Floor(tile, cell, k)
					if look == level and Pocket.Leads(tile, cell, k) then
						count = count + 1
						into[count] = k * FSTRIDE + r * CSTRIDE + c
					end
				end
			end
		end
		if count > 0 then break end
	end
	kept.ground, kept.row, kept.col, kept.level, kept.n = ground, row, col, level, count
	for index = 1, count do kept[index] = into[index] end
	return count
end

-- The keys a goal at a place is reached on: the tiers of every floor of its cell and of the cells round it,
-- whichever node they are in (a place has no height, and whoever stands there may be a yard from a wall,
-- or behind a counter that is spoken to over); else every tier of its node (row, col: Stand's). on: of
-- those, the ones of that look where there are any. A floor of a cell round it counts only when it stands
-- about as high as one of the place's own (Tier.BESIDE), and water never does round a place on land: the
-- sea under a pier's end is not a way of arriving on the pier. Nor does one past a wall from theirs: in a room,
-- one of another room (Pocket.Theirs); outdoors, one theirs aren't a short walk from, unless theirs are shut in
-- (Pocket.Joined): the grass outside a hall whose floor is barely above it would be reached for nothing, and the
-- walk round to the door never priced. up: the height the goal stands at, where it is known; of the place's own floors,
-- only those that near it (Tier.UP_NEAR) where there are any: the top of a tower, not the hall at its foot.
Tier.goalScratch = { goalKeys = {}, goalSeen = {}, goalMine = {}, goalHeights = {} }
function Tier.Goals(data, ground, row, col, north, west, on, up)
	-- Use per-planter scratch tables when running inside a coroutine so concurrent paused planters never alias.
	local holder = Tier.plantJob or Tier.goalScratch
	local keys, seen, mine, heights = holder.goalKeys, holder.goalSeen, holder.goalMine, holder.goalHeights
	wipe(keys)
	wipe(seen)
	if ground then
		local cellRow, cellCol = CellAt(data, north, west)
		local land, wet
		wipe(mine)
		wipe(heights)
		local joined, shut, room = nil, false, nil
		local aimed = up ~= nil and Tier.Near(ground, cellRow, cellCol, up)
		-- (Stood on dry, that high: no water is the place, under it or round it. The sea under a pier's end
		-- may be as near its height as the deck.)
		local dry = aimed and Tier.Near(ground, cellRow, cellCol, up, true)
		-- (None of the place's own floors that high, but one of a cell round it: someone behind a counter,
		-- spoken to from the floor in front of it; someone in a shop the floors don't know, two cells from the
		-- hall's. Of all those cells, as far out as the nearest that has one (Tier.NearRound, as Pocket.Floors
		-- looks), only the floors that high are the place.)
		local round_ = up ~= nil and not aimed and Tier.NearRound(ground, cellRow, cellCol, up)
		local span = round_ or 1
		-- (No floor under it at all, and no height told: it stands on something the floors don't know, a
		-- ledge on a dam's face. The floors round it as far as Close.GOAL_ROUND, but none more than a safe
		-- drop under the highest: Tier.Unfloored.)
		local low = up == nil and Tier.Unfloored(data, ground, cellRow, cellCol)
		if low then span = Close.GOAL_ROUND end
		-- The place's own cell first, so a floor round it is kept only beside one of those.
		for pass = 1, 2 do
			for r = cellRow - span, cellRow + span do
				for c = cellCol - span, cellCol + span do
					local own = r == cellRow and c == cellCol
					if (pass == 1) == own then
						local nodeRow, nodeCol = floor(r / 8), floor(c / 8)
						local n, text, at = Tier.Of(data, nodeRow, nodeCol)
						if n > 0 then
							local tile, cell = CellIn(ground, r, c)
							for k = 0, Floors(tile, cell) - 1 do
								local _, swum, _, look, height = Floor(tile, cell, k)
								local high = height and up and math.abs(height - up) <= Tier.UP_NEAR
								local off = (aimed and own and not high) or (round_ and not high) or (dry and swum)
									or (low and (Tier.FloorUp(data, ground, k * FSTRIDE + r * CSTRIDE + c) or low) < low)
								if not (on ~= nil and look ~= on) and not off then
									local beside = true
									if not own and heights and #heights > 0 then
										local near = false
										if height then
											for _, each in ipairs(heights) do
												if each and math.abs(each - height) <= Tier.BESIDE then near = true end
											end
										end
										-- Water round a place on land is not the place, however near its height:
										-- the sea under a pier's end, the lake at a cliff's foot. Nothing climbs
										-- out of it there.
										if swum and land and not wet then beside = false
										elseif height then beside = near end
										if beside and #mine > 0 then
											if room == nil then room = Pocket.Theirs(ground, mine, #mine) or false end
											if room then
												beside = Pocket.Room(ground, k * FSTRIDE + r * CSTRIDE + c) == room
											else
												if not joined then joined, shut = Pocket.Joined(ground, mine, #mine, cellRow, cellCol) end
												local walk = joined[k * FSTRIDE + r * CSTRIDE + c]
												if not shut and (not walk or floor(walk / CKEPT) > Pocket.JOIN) then beside = false end
											end
										end
									end
									if beside then
										if own then
											mine[#mine + 1] = k * FSTRIDE + r * CSTRIDE + c
											if height then
												heights = heights or {}
												heights[#heights + 1] = height
											end
											if swum then wet = true else land = true end
										end
										local tier = n > 1 and Tier.OfFloor(data, ground, nodeRow, nodeCol, n, text, at, k * FSTRIDE + r * CSTRIDE + c) or 0
										local key = tier * Tier.SPAN + nodeRow * STRIDE + nodeCol
										if not seen[key] then
											seen[key] = true
											keys[#keys + 1] = key
										end
									end
								end
							end
						end
					end
				end
			end
		end
		-- (A tier may hold a few cells of a pier and the sea round them, its place in the sea: reached by a
		-- swim. Stood on dry, a tier whose place is dry is the place where there is one.)
		if dry then
			local kept = 0
			for index = 1, #keys do
				local key = keys[index]
				if not select(3, Tier.Place(data, key)) then
					kept = kept + 1
					keys[index], keys[kept] = keys[kept], key
				end
			end
			if kept > 0 then
				for index = #keys, kept + 1, -1 do keys[index] = nil end
			end
		end
	end
	-- A level asked for that no floor of the place or round it is on: what stands there is on that level in
	-- something the floors don't know (a room off a hall inside a mountain, whose cells have only the
	-- mountain's top). It is reached from the nearest floors on that level (Pocket.Level), on their tiers:
	-- never by the mountain's top for want of a hall floor under it.
	if #keys == 0 and ground and on ~= nil and on ~= T.ABOVE then
		local floors = Pocket.levelled
		local cellRow, cellCol = CellAt(data, north, west)
		for index = 1, Pocket.Level(ground, cellRow, cellCol, on, floors) do
			local id = floors[index]
			local cell = id % FSTRIDE
			local nodeRow, nodeCol = floor(floor(cell / CSTRIDE) / 8), floor(cell % CSTRIDE / 8)
			local n, text, at = Tier.Of(data, nodeRow, nodeCol)
			if n > 0 then
				local key = (n > 1 and Tier.OfFloor(data, ground, nodeRow, nodeCol, n, text, at, id) or 0) * Tier.SPAN + nodeRow * STRIDE + nodeCol
				if not seen[key] then
					seen[key] = true
					keys[#keys + 1] = key
				end
			end
		end
		if #keys > 0 then return keys end
	end
	-- (The tiers of the place's own floors on that level are the place, whatever level each tier's own place
	-- is on: a street's tier may have its place on a ramp over it, and a tier told by that was left out for
	-- another whose place was on the level asked: a roof, the terrain left lying under the street. Only where
	-- no floor says, every tier of the node, are those told apart by their places.)
	if #keys > 0 then return keys end
	for tier = 0, max(1, (Tier.Of(data, row, col))) - 1 do keys[tier + 1] = tier * Tier.SPAN + row * STRIDE + col end
	if on then
		local kept = 0
		for index = 1, #keys do
			local key = keys[index]
			if select(4, Tier.Place(data, key)) == on then
				kept = kept + 1
				keys[index], keys[kept] = keys[kept], key
			end
		end
		if kept > 0 then
			for index = #keys, kept + 1, -1 do keys[index] = nil end
		end
	end
	return keys
end

-- Whether a cell has a floor within Tier.UP_NEAR yards of the height `up` (dry: one that is walked).
function Tier.Near(ground, row, col, up, dry)
	local tile, cell = CellIn(ground, row, col)
	for k = 0, Floors(tile, cell) - 1 do
		local _, swum, _, _, height = Floor(tile, cell, k)
		if height and math.abs(height - up) <= Tier.UP_NEAR and not (dry and swum) then return true end
	end
	return false
end

-- ... or one of the cells round it, Close.GOAL_ROUND cells off at the most (as far as Pocket.Floors looks for
-- the floors a way ends on: the tiers a goal is reached on and the floors its way ends on are the same
-- ones): how many cells off the nearest is, false for none.
function Tier.NearRound(ground, row, col, up)
	for ring = 1, Close.GOAL_ROUND do
		for r = row - ring, row + ring do
			for c = col - ring, col + ring do
				local off = max(r < row and row - r or r - row, c < col and col - c or c - col)
				if off == ring and Tier.Near(ground, r, c, up) then return ring end
			end
		end
	end
	return false
end

-- A place whose cell has no floor at all stands on something the floors don't know: a ledge on a dam's
-- face, a beam, a rock's top. Something walked to that is jumped down onto, or reached over. Whoever
-- stands on the floors round it far under the highest is at the foot of what it stands on, and no way
-- up is known: at Stonewrought Dam that was the valley seventy yards under the ledge, and a way of half
-- a mile round to it. So the place is the floors round it (Close.GOAL_ROUND cells) a safe drop under the
-- highest of them or higher. The least height kept; nil where its cell has a floor or none is round it.
-- Then the highest, and the lowest of them all.
function Tier.Unfloored(data, ground, row, col)
	local falls = T.data.falls
	local tile, cell = CellIn(ground, row, col)
	if not falls or Floors(tile, cell) > 0 then return nil end
	local top, bottom
	for r = row - Close.GOAL_ROUND, row + Close.GOAL_ROUND do
		for c = col - Close.GOAL_ROUND, col + Close.GOAL_ROUND do
			local round, at = CellIn(ground, r, c)
			for k = 0, Floors(round, at) - 1 do
				local height = Pocket.Leads(round, at, k) and Tier.FloorUp(data, ground, k * FSTRIDE + r * CSTRIDE + c)
				if height and (not top or height > top) then top = height end
				if height and (not bottom or height < bottom) then bottom = height end
			end
		end
	end
	if not top then return nil end
	return top - falls.safe, top, bottom
end

-- Whether a goal asked for on `level` is reached on only some of its node's tiers: those of that look, a
-- search of their own (a cave under a hill big enough to be a tier of its own).
function Tier.Levelled(world, data, north, west, level)
	local row, col = Stand(data, north, west)
	if not row or Tier.Of(data, row, col) <= 1 then return false end
	local with, without = false, false
	for _, key in ipairs(Tier.Goals(data, GroundOf(world, data), row, col, north, west)) do
		if select(4, Tier.Place(data, key)) == level then with = true else without = true end
	end
	return with and without
end

-- Where in its cell a floor is, as shares of the cell (down its rows, along its columns): the middle of the
-- quarter-cells that are it (the cell's middle where they aren't told). As FloorPlace.
function Pocket.Spot(tile, at, k)
	if type(tile) ~= "table" then return 0.5, 0.5 end
	local _, _, _, _, _, mask = Floor(tile, at, k)
	if not mask or mask == 0 or mask == 65535 then return 0.5, 0.5 end
	local down, across, count = 0, 0, 0
	for bit = 0, 15 do
		if mask % 2 == 1 then
			down, across, count = down + (bit - bit % 4) / 4, across + bit % 4, count + 1
			mask = mask - 1
		end
		mask = mask / 2
	end
	return (down / count + 0.5) / 4, (across / count + 0.5) / 4
end

-- Whether the straight line from a spot on one floor to a spot on another can be walked, and what walking it
-- takes: each floor it crosses steps on to one floor of the next cell and no other, in water only where
-- `wet`, and it ends on the floor it is drawn to. The spots: (row, col) and (toRow, toCol), in cells and
-- shares of one (Pocket.Spot). Returns the 64ths of a second it takes as the search up close counts them
-- (CloseStep: from a floor that hasn't every step open TIGHT times as long, in water `wade` times, off a road
-- ROAD_OFF times, each yard of a fall FALL_TICKS), or nil where it can't be walked; then, for a job kept to
-- the roads (`kept`), how many cells of it are off one where that counts (Tier.Off).
-- (A stretch of it is counted from the middle of its run over one floor to the middle of its run over the
-- next, the line's own ends for the first and the last, at what a step from the first of the two takes: so a
-- line that runs as the way found does takes what that took, and one that cuts across is held to the same.)
function Pocket.Straight(ground, row, col, k, toRow, toCol, toK, wet, wade, kept)
	-- (Looked at a quarter-cell at a time: in a tunnel two yards wide a line between two cells' middles
	-- may cross rock in a cell that steps on to the next.)
	-- (Every place on the line is past 0, so x - x % 1 is its floor, with no call; a quarter's bit is read from
	-- Tier.QUARTERS.)
	local dr, dc = toRow - row, toCol - col
	local steps = ceil(max(dr < 0 and -dr or dr, dc < 0 and -dc or dc) * SUB * 2)
	local r, c = row - row % 1, col - col % 1
	if steps == 0 then return k == toK and 0 or nil, 0 end
	local tile, at = CellIn(ground, r, c)
	local here, _, open, level, up, mask, _, steep = Floor(tile, at, k)
	local quarters = Tier.QUARTERS
	local tight, toll = open and 1 or TIGHT, 1
	local away = kept and Tier.Off(kept, r, c, level) and 1 or 0
	if away == 1 then toll = Tier.ROAD_OFF end
	-- (rate: what the stretch into the floor the line is over takes, a step; share: how much of it is off a
	-- road; from: where that stretch began; entered: where the line came over this floor. In steps along it.)
	local cost, falls, off, rate, share, from, entered = 0, 0, 0, nil, 0, 0, 0
	for step = 1, steps do
		local along = step / steps
		local fr, fc = row + dr * along, col + dc * along
		local nr, nc = fr - fr % 1, fc - fc % 1
		if nr ~= r or nc ~= c then
			local onto = Leads(tile, at, k, WAY[nr - r][nc - c], here)
			-- One floor and no other: 2 ^ its number.
			local next = onto == 1 and 0 or onto == 2 and 1 or onto == 4 and 2 or onto == 8 and 3
				or onto == 16 and 4 or onto == 32 and 5 or onto == 64 and 6 or onto == 128 and 7
			if not next then return nil end
			tile, at = CellIn(ground, nr, nc)
			local wasUp, wasSteep = up, steep
			local swum, deep
			here, swum, open, level, up, mask, deep, steep = Floor(tile, at, next)
			if swum ~= wet then return nil end
			-- (A fall, as the search counts one.)
			if up and wasUp and not deep then
				local fall, straight = wasUp - up, nr == r or nc == c
				if fall > (straight and Tier.SLIDE_STRAIGHT or Tier.SLIDE_CORNER)
					or (not steep and not wasSteep and fall > (straight and Tier.FALL_STRAIGHT or Tier.FALL_CORNER)) then
					falls = falls + fall * Tier.FALL_TICKS
				end
			end
			local middle = rate and (entered + step) / 2 or 0
			if rate then cost, off = cost + rate * (middle - from), off + share * (middle - from) end
			local awayThere = kept and Tier.Off(kept, nr, nc, level) and 1 or 0
			local tollThere = awayThere == 1 and Tier.ROAD_OFF or 1
			rate, share, from, entered = tight * (toll + tollThere) / 2, (away + awayThere) / 2, middle, step
			tight, toll, away = open and 1 or TIGHT, tollThere, awayThere
			r, c, k = nr, nc, next
		end
		-- The quarter-cell the line is in must be the floor's, where the floor says which are.
		if mask and mask ~= 65535 then
			local qr, qc = (fr - nr) * SUB, (fc - nc) * SUB
			local bit = quarters[(qr - qr % 1) * SUB + qc - qc % 1 + 1]
			if mask % (bit + bit) < bit then return nil end
		end
	end
	if k ~= toK then return nil end
	if rate then cost, off = cost + rate * (steps - from), off + share * (steps - from) end
	local cells = sqrt(dr * dr + dc * dc) / steps
	return cost * cells * STEP * (wet and wade or 1) + falls, off * cells
end

-- The floors of a way found up close (a search's `near`), from floor `id` on to where it ends, as the
-- points of `way` (way.n of them, three numbers a point; way.look, way.up, way.yards; way.water where it
-- is swum and `water` is walked on): a point wherever it turns, and one either side of a shore and of a
-- change of level. Returns the floor it ends on. led: a table each floor it goes by is set in, to its turn
-- along it (1, 2 ...: Tier.led). kept: the job it was found by, where that keeps to the roads.
--
-- The search steps from a cell to one of the eight round it, so the way it finds runs along the grid and
-- cornerwise across it, which nobody walks. Between two of its floors the straight line is taken wherever it
-- can be walked (Pocket.Straight) and takes no longer than the way found did between them, by the search's
-- own count: past an edge only where that is still the quicker, over a fall never (it was found keeping
-- clear of both), and for a job kept to the roads off one no further than the way found went. The whole of a
-- stretch is tried first; where that can't be, it is parted at the floor furthest off the line (where what
-- stands in the way turns it) and each part tried; then every turn left is dropped that the floors either
-- side of it don't need. (Tried whole, a stretch of open ground is looked along once: looked along anew from
-- its start at every floor, it cost its length squared, and was cut every so many floors at a floor of the
-- way found, off the line, to bound that.)
Pocket.PASSES = 3              -- times the turns of a way are gone over for one that isn't needed
-- What a trace goes along (Pocket.Scratch): the floors of the way found, each one's cell, which of its cell's
-- floors it is, whether it is swum, its level; took, the 64ths from each to the end, as the search has them;
-- away, the cells off a road so far; where in its cell each is; and the turns and stretches being tried.
function Pocket.Scratch()
	return { rows = {}, cols = {}, floorsOf = {}, wets = {}, levels = {}, took = {}, away = {}, spotRow = {}, spotCol = {}, turns = {},
		parts = {} }
end
Pocket.traced = Pocket.Scratch()
-- stop: the floor it is traced to and no further, where the rest is known (Pocket.Joins). way.ids, way.ran:
-- where the way has them, each point's floor and the yards to it. scratch: a trace's own (Pocket.Scratch), where
-- it goes on in turns (Pocket.TraceLook): it pauses between the stretches it tries. With none, at once.
function Pocket.Trace(data, ground, near, id, way, water, led, kept, stop, scratch)
	local pause = scratch and Tier.Pause
	scratch = scratch or Pocket.traced
	local rows, cols, floorsOf, wets, levels = scratch.rows, scratch.cols, scratch.floorsOf, scratch.wets, scratch.levels
	local took, away, spotRow, spotCol, turns, parts = scratch.took, scratch.away, scratch.spotRow, scratch.spotCol, scratch.turns, scratch.parts
	local Straight = Pocket.Straight
	local ids, ran = way.ids, way.ran
	local last, off, wasOff = 0, 0, 0
	while true do
		local k, cell = floor(id / FSTRIDE), id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		local tile, at = CellIn(ground, r, c)
		local _, swum, _, level = Floor(tile, at, k)
		local down, across = Pocket.Spot(tile, at, k)
		local have = near[id]
		if led then led[id] = last + 1 end
		last = last + 1
		rows[last], cols[last], floorsOf[last], wets[last], levels[last] = r, c, k, swum, level
		took[last], spotRow[last], spotCol[last] = (have - have % CKEPT) / CKEPT, r + down, c + across
		if kept then
			-- (A step's cells off a road: its length, by how many of its two floors are off one.)
			local isOff = Tier.Off(kept, r, c, level) and 0.5 or 0
			if last > 1 then
				off = off + (isOff + wasOff) * ((rows[last - 1] ~= r and cols[last - 1] ~= c) and 1.4142 or 1)
			end
			wasOff, away[last] = isOff, off
		end
		local step = floor(have / 2) % 16
		if step == 0 or id == stop then break end
		id = floor(have / 32) % 8 * FSTRIDE + (r + ROW[step]) * CSTRIDE + c + COL[step]
	end
	local wade = water and 1 or WADE
	-- Whether the straight line from the way's floor a to its floor b is taken for the way between them.
	-- (Half a 64th a step: what the search rounds each step's time by.)
	-- (The floors are all read by now: the search may go on meanwhile, its `near` not read again.)
	local function Fits(a, b)
		if pause then pause() end
		local cost, cut = Straight(ground, spotRow[a], spotCol[a], floorsOf[a], spotRow[b], spotCol[b], floorsOf[b], wets[a], wade, kept)
		return cost ~= nil and cost <= took[a] - took[b] + (b - a) * 0.5 + 0.001 and (not kept or cut <= away[b] - away[a] + 0.001)
	end
	-- The floors that stay whatever is straight (2): the first and the last, and either side of a shore and of
	-- a change of level. The stretches between them, to be tried (parts: two floors each).
	local top, before = 0, 1
	for index = 1, last do
		local stays = index == 1 or index == last or wets[index] ~= wets[index - 1] or wets[index] ~= wets[index + 1]
			or levels[index] ~= levels[index - 1] or levels[index] ~= levels[index + 1]
		turns[index] = stays and 2 or false
		if stays then
			if index - before > 1 then
				parts[top + 1], parts[top + 2] = before, index
				top = top + 2
			end
			before = index
		end
	end
	while top > 0 do
		local a, b = parts[top - 1], parts[top]
		top = top - 2
		if not Fits(a, b) then
			-- (The floor furthest off the line; a stretch that runs along it and still can't be taken, its middle.)
			local fromRow, fromCol = spotRow[a], spotCol[a]
			local dr, dc = spotRow[b] - fromRow, spotCol[b] - fromCol
			local far, at = 0.01, floor((a + b) / 2)
			for index = a + 1, b - 1 do
				local aside = (spotRow[index] - fromRow) * dc - (spotCol[index] - fromCol) * dr
				if aside < 0 then aside = -aside end
				if aside > far then far, at = aside, index end
			end
			turns[at] = 1
			if at - a > 1 then
				parts[top + 1], parts[top + 2] = a, at
				top = top + 2
			end
			if b - at > 1 then
				parts[top + 1], parts[top + 2] = at, b
				top = top + 2
			end
		end
	end
	-- The turns, in their order; each that the way does without (from the turn before it straight to the one
	-- after) is dropped, until none is.
	local count = 0
	for index = 1, last do
		if turns[index] then
			count = count + 1
			parts[count] = index
		end
	end
	for _ = 1, Pocket.PASSES do
		local held = 1
		for turn = 2, count - 1 do
			local index = parts[turn]
			if turns[index] == 1 and Fits(parts[held], parts[turn + 1]) then
				turns[index] = false
			else
				held = held + 1
				parts[held] = index
			end
		end
		if count > 1 then
			held = held + 1
			parts[held] = parts[count]
		end
		if held == count then break end
		count = held
	end
	local from = 1
	for turn = 1, count do
		local index = parts[turn]
		local spot = way.n * 3
		way[spot + 1], way[spot + 2] = FloorPlace(data, ground, rows[index], cols[index], floorsOf[index])
		way[spot + 3] = wets[index]
		if water and wets[index] then way.water = waterSpell end
		way.n = way.n + 1
		-- (A floor that tells no height has none here: its node's is yards off, past a porch's edge.)
		local _, _, _, _, up = Floor(CellIn(ground, rows[index], cols[index]), (rows[index] % CELLS) * CELLS + cols[index] % CELLS, floorsOf[index])
		way.look[way.n], way.up[way.n] = levels[index], up
		if index > 1 then way.yards = way.yards + sqrt((spotRow[index] - spotRow[from]) ^ 2 + (spotCol[index] - spotCol[from]) ^ 2) * CELL end
		if ids then ids[way.n], ran[way.n] = floorsOf[index] * FSTRIDE + rows[index] * CSTRIDE + cols[index], way.yards end
		from = index
	end
	return id
end

-- A way traced whole in turns: a long one tries thousands of stretches, more than a frame spares. (A task of
-- Tier.Run's: task.way, task.order, then task.last. Each has scratch of its own while it goes on; two are kept
-- for the next.)
Pocket.scratches = {}
function Pocket.TraceTask(job, data, ground, id, way, water)
	local scratch = table.remove(Pocket.scratches) or Pocket.Scratch()
	return { fn = Pocket.TraceLook, after = Pocket.Traced, failed = Pocket.Traced, job = job, data = data, ground = ground, id = id,
		way = way, water = water, order = {}, scratch = scratch, least = 0 }
end
function Pocket.TraceLook(task)
	local job = task.job
	task.last = Pocket.Trace(task.data, task.ground, job.near, task.id, task.way, task.water, task.order, job.roads and job, nil, task.scratch)
end
function Pocket.Traced(task)
	local scratches = Pocket.scratches
	if #scratches < 2 then scratches[#scratches + 1] = task.scratch end
	task.scratch = nil
end

-- A way asked again from beside the one last traced for the same goals (a step aside, a few yards on) runs
-- into that one within a few floors and is the same from there. Shaping a way is most of what asking costs
-- (every stretch of it tried for a straight line), so only its new beginning is shaped: to the first point of
-- the old way it comes to, and on from there by the old way's own points.
-- job.shape: the way last traced whole for a job: { way, at = its points by their floors (all but the last),
-- last = the floor it ends on, order = its floors' turns along it (Tier.led), extra = the floors a beginning
-- since added to those }.
Pocket.REJOIN = 160            -- floors a new beginning may run before it comes to a point of the old way
-- The point of a traced way (`at`: its points by their floors) that the way from floor `id` comes to first.
function Pocket.Joins(near, id, at)
	for _ = 1, Pocket.REJOIN do
		local point = at[id]
		if point then return point end
		local have = near[id]
		local step = floor(have / 2) % 16
		if step == 0 then return nil end
		local cell = id % FSTRIDE
		id = floor(have / 32) % 8 * FSTRIDE + (floor(cell / CSTRIDE) + ROW[step]) * CSTRIDE + cell % CSTRIDE + COL[step]
	end
end
-- A beginning traced to point `point` of the way `base`, then that way's points from there on.
function Pocket.Tail(way, base, point, water)
	local from, had = base.ran[point], way.yards
	for each = point + 1, base.n do
		local spot, to = (each - 1) * 3, way.n * 3
		way[to + 1], way[to + 2], way[to + 3] = base[spot + 1], base[spot + 2], base[spot + 3]
		way.n = way.n + 1
		way.look[way.n], way.up[way.n] = base.look[each], base.up[each]
		way.ids[way.n], way.ran[way.n] = base.ids[each], had + base.ran[each] - from
		if water and base[spot + 3] then way.water = waterSpell end
	end
	way.yards = had + base.yards - from
end
-- The floors of a beginning (`first`: each one's turn along it, to the floor `joined` of the old way) put among
-- a shape's own, in their order before that floor; those of the beginning before it taken out.
function Pocket.Ordered(shape, first, joined)
	local order, extra = shape.order, shape.extra
	for index = 1, #extra do
		order[extra[index]] = nil
		extra[index] = nil
	end
	local shift = order[joined] - first[joined]
	for id, turn in pairs(first) do
		if not order[id] then
			order[id] = turn + shift
			extra[#extra + 1] = id
		end
	end
	return order
end

-- The beginning of the way from a node a search is done with: `reach` yards of it, from the very floor
-- that (north, west) is on, floor by floor. nil where the ground up close isn't kept or leads nowhere:
-- the way over nodes does then. node nil: the way over nodes knows none, and the goal is near enough
-- (Close.FLOOR_ONLY) to be looked for floor by floor all the way, as far again as a search up close may look
-- four times over (a rope bridge whose nodes stand on the valley floor under it, a ledge).
local starts, goals = {}, {}
-- A floor's height in yards: its own where it is told, else that of the node it is in.
local function FloorHeight(data, ground, id)
	local k, cell = floor(id / FSTRIDE), id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local _, _, _, _, up = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, k)
	if up then return up end
	local north, west = CellPlace(data, r, c)
	local row, col = NodeAt(data, north, west)
	local tile, at = Record(data, row, col)
	if tile then return select(5, Place(data, row, col, tile, at)) end
end
-- ... where it tells none, the height of the tier it is on (FloorHeight takes its node's first, which on a dam's
-- top may be the valley under it).
function Tier.FloorUp(data, ground, id)
	local k, cell = floor(id / FSTRIDE), id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local _, _, _, _, up = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, k)
	if up then return up end
	local row, col = floor(r / 8), floor(c / 8)
	local n, text, at = Tier.Of(data, row, col)
	if n == 0 then return nil end
	local tier = n > 1 and Tier.OfFloor(data, ground, row, col, n, text, at, id) or 0
	return select(5, Tier.Place(data, tier * Tier.SPAN + row * STRIDE + col))
end

-- A node a way over nodes goes by, and the eight round it, as lane[row * STRIDE + col] = true.
function Pocket.Lane(lane, key)
	local _, row, col = Tier.Node(key)
	for dr = -1, 1 do
		for dc = -1, 1 do lane[(row + dr) * STRIDE + col + dc] = true end
	end
end

-- The nodes a way over nodes went by (Pocket.walked, n of them) laid into a lane, a new one where none is given.
-- (Kept as a list while it is walked: most asks find their job already begun and want no lane.)
Pocket.walked = {}
function Pocket.Lanes(lane, n)
	lane = lane or {}
	local walked = Pocket.walked
	for index = 1, n do Pocket.Lane(lane, walked[index]) end
	return lane
end

-- A search up close for `goal` (its first floor) that gave up, asked from a floor (its cell, its height):
-- not tried again from there (Tier.GaveUp), each goal kept apart (a way led along tries far, then near).
function Pocket.GaveUp(search, goal, cell, up)
	search.gaveUp = search.gaveUp or {}
	search.gaveUp[goal] = { cell = cell, up = up }
end

-- Whether a search's way over nodes from `node` rides a lift or drops off a cliff anywhere on to its goal;
-- here: right there, its first step.
function Pocket.Rides(search, node, here)
	local at = node
	for _ = 1, here and 1 or 4096 do
		local have = CostAt(search, at)
		local step = have and floor(have / 2) % 16 or 0
		if step == 0 then return false end
		if step == LIFT or step == FALL then return true end
		at = Onward(search, at, step)
	end
	return false
end

-- Whether a floor asked from (its cell, its height) is where a search up close already gave up (`from`: the
-- cell and height that search was aimed from): within Close.FAILED_AGAIN cells of it and about as high (BESIDE). A
-- floor well over or under it is another place, of which that search said nothing (the ruins over a city's
-- halls).
function Tier.GaveUp(from, cell, up)
	return from ~= nil and math.abs(floor(from.cell / CSTRIDE) - floor(cell / CSTRIDE)) < Close.FAILED_AGAIN
		and math.abs(from.cell % CSTRIDE - cell % CSTRIDE) < Close.FAILED_AGAIN
		and (from.up == nil) == (up == nil) and (up == nil or math.abs(from.up - up) <= Tier.BESIDE)
end

local function NearWay(search, node, north, west, reach, level)
	local data = search.data
	local ground = GroundOf(search.world, data)
	if not ground then return nil end
	-- Where the way over nodes is `reach` yards from here as the crow flies (so that it runs off whatever
	-- shows so much, however it winds; or three times that long): the node, and whether that is short of
	-- the goal.
	local at, gone, cut, far = node, 0, false, false
	local lastNorth, lastWest, lastFloor
	-- (A goal this near is gone to floor by floor all the way: in a city the way over nodes would only
	-- lead the search up close to a place on the way, and to another a few steps on.)
	local direct = not node or (search.north and (search.north - north) ^ 2 + (search.west - west) ^ 2 <= Close.GOAL * Close.GOAL)
	-- (Nor where the way over nodes rides a lift or drops off a cliff on the way: the floors know neither, and
	-- would lead the long way round. Up close to where it does, then on over nodes.)
	if direct and node and Pocket.Rides(search, node) then direct = false end
	-- (A way led along is looked for floor by floor only through the nodes the way over nodes goes by and those
	-- round them, Pocket.Lane: in a forest or a city, a search all round looks at tens of thousands of floors.)
	local lane = not direct and reach > Close.GOAL
	local walked, walks = Pocket.walked, 0
	while not direct do
		if lane then
			walks = walks + 1
			walked[walks] = at
		end
		local placeNorth, placeWest, _, _, _, which = Tier.Place(data, at)
		if lastNorth then gone = gone + sqrt((placeNorth - lastNorth) ^ 2 + (placeWest - lastWest) ^ 2) end
		lastNorth, lastWest, lastFloor = placeNorth, placeWest, which
		local step = floor(CostAt(search, at) / 2) % 16
		if step == 0 then break end
		if (placeNorth - north) ^ 2 + (placeWest - west) ^ 2 >= reach * reach or gone >= reach * 3 then
			cut, far = true, true
			break
		end
		-- (A lift or a drop is no way up close: the way there is, and the way over nodes shows the rest. Right
		-- at one, the way over nodes alone.)
		if step == LIFT or step == FALL then
			if at == node then return nil end
			cut = true
			break
		end
		at = Onward(search, at, step)
	end
	-- The floors it ends on: the goal's own where the way gets that far (whichever of them is reached
	-- the quickest: the place itself doesn't say which it is on), else the node's place.
	local goalCount = 0
	local costs, own
	if not cut and search.north then
		goalCount = Pocket.Floors(data, ground, search.north, search.west, goals, level, search.up)
		own = goalCount
		-- (And every floor round them from where they are within reach: Pocket.Reach.)
		if goalCount > 0 then
			goalCount = Pocket.Reach(data, ground, search.north, search.west, goals, goalCount, level, search.up)
			-- (Its floors still read in turns: the way is worked out meanwhile.)
			if not goalCount then return nil, true end
			costs = Pocket.costs
		end
	end
	if goalCount == 0 then
		if direct then return nil end
		-- (Cut where it has gone far enough: at whichever floor of that node's tier the way over the floors comes
		-- into it, not bent off to the node's place, which may be tens of yards to one side; the way over nodes
		-- goes on from the node after it, Pocket.Then. Each such floor costs the steps from it to the node's place,
		-- so none is come to by a way the place itself wouldn't be (a drop off a balcony onto the tier's floor
		-- under it). Cut at a lift or a drop: at its place, where it is ridden.)
		if far then
			goalCount = Tier.FloorsOf(data, ground, at, goals)
			local row, col = CellAt(data, lastNorth, lastWest)
			costs = Pocket.costs
			for index = 1, goalCount do
				local cell = goals[index] % FSTRIDE
				local dr, dc = math.abs(floor(cell / CSTRIDE) - row), math.abs(cell % CSTRIDE - col)
				costs[index] = dr < dc and dr * SLANT + (dc - dr) * STEP or dc * SLANT + (dr - dc) * STEP
			end
		end
		if goalCount == 0 then
			local row, col = CellAt(data, lastNorth, lastWest)
			goals[1] = lastFloor * FSTRIDE + row * CSTRIDE + col
			goalCount = 1
		end
	end
	-- The floors it starts on: the player's, or those of a cell beside theirs.
	local startCount = FloorsAt(data, ground, north, west, starts)
	if startCount == 0 then
		for way = 1, 8 do
			if startCount == 0 then startCount = FloorsAt(data, ground, north - ROW[way] * CELL, west - COL[way] * CELL, starts) end
		end
		if startCount == 0 then return nil end
	end
	startCount = Standing(ground, starts, startCount, north, west)
	-- A search up close that found nothing is the most it costs: not asked again for the same goal
	-- until the player is somewhere else (Tier.GaveUp).
	local startCell = starts[1] % FSTRIDE
	local startUp = FloorHeight(data, ground, starts[1])
	local failed = search.gaveUp and search.gaveUp[goals[1]]
	if failed and Tier.GaveUp(failed, startCell, startUp) then
		return nil, nil, true
	end
	-- The job for these goals: where it has been already, the way from there is known; else it is aimed
	-- here and goes on for what the frame can spare. One that gave up after going on from another place
	-- is begun anew from here.
	local job = search.job
	if job and (job.ground ~= ground or not CloseFor(job, goals, goalCount)) then job = nil end
	if job then job.asked = GetTime() end
	local id = job and CloseKnown(job, starts, startCount)
	if not id then
		if job and job.done then
			-- (One begun from here that gave up is a way not found; from elsewhere, it is begun anew.)
			if job.fresh and Tier.GaveUp(job.from, startCell, startUp) then
				Pocket.GaveUp(search, goals[1], startCell, startUp)
				return nil, nil, true
			end
			job = nil
		end
		if not job then
			job = CloseBegin(search, ground, goals, goalCount, costs)
			local from = job.from
			if not from then
				from = {}
				job.from = from
			end
			from.cell, from.up = startCell, startUp
			job.fresh = true
			-- (Floor by floor all the way, or to one floor of several at the place: a balcony up a hall's
			-- winding walkway is found by going all round it. As far as a way led along is, Bend.MOST: a search
			-- that gives up short of a long winding way is asked again, and again, from each place on it, each
			-- costing as much, where one that goes on finds it once.)
			if reach > Close.GOAL then
				job.most = Bend.MOST
			elseif not node or search.up then
				job.most = Close.MOST * 4
			end
			job.corridor = lane and Pocket.Lanes(nil, walks) or nil
			stats.closes = stats.closes + 1
		elseif job.found then
			-- (Going on from another place: as far again as one begun here may look, along this way too.)
			job.fresh, job.most = false, job.looked + (reach > Close.GOAL and Bend.MOST or search.up and Close.MOST * 4 or Close.MOST)
			if job.corridor and lane then Pocket.Lanes(job.corridor, walks) end
		end
		CloseAim(job, starts, startCount)
		local now = GetTime()
		if now ~= frame then frame, spent = now, 0 end
		local left = Close.Left()
		if left > 0 then
			local began = debugprofilestop()
			CloseStep(job, left)
			local took = debugprofilestop() - began
			spent = spent + took
			stats.closeMs = stats.closeMs + took
			if took > stats.closeMost then stats.closeMost = took end
		end
		id = job.found
		if not id then
			if job.done then
				closePending[job] = nil
				if job.fresh then Pocket.GaveUp(search, goals[1], startCell, startUp) end
				return nil, nil, true
			end
			if not closePending[job] then
				Tier.closeSeq = (Tier.closeSeq or 0) + 1
				job._seq = Tier.closeSeq
				closePending[job] = true
			end
			Tier.waitClose = job
			driver:Show()
			return nil, true
		end
		closePending[job] = nil
	end
	stood[ground] = id
	Tier.landed = nil
	-- (Whoever it isn't yet known which floor they stand on, of several, stands on the one their way begins on.)
	Tier.Settle(data, ground, id)
	local began = debugprofilestop()
	-- (Its seconds are the way over nodes'; with none, the floors' own: 64ths of a second.)
	local seconds = node and Tier.Seconds(search, node) or floor(job.near[id] / CKEPT) / 64
	-- (way.node: where it is cut, the node at whose place it ends.)
	local way = { seconds = seconds, yards = 0, n = 0, goal = node and GoalFrom(search, node) or 1, cut = cut, close = true, look = {}, up = {},
		node = cut and at or nil, ids = {}, ran = {} }
	-- (Found from where someone stands: its floors are the ones they will be on, Tier.led, for T.Saw.)
	local rider = Tier.rider
	local stands = rider.ground == ground and rider.north and (north - rider.north) ^ 2 + (west - rider.west) ^ 2 <= Tier.LED * Tier.LED
	-- (From beside the way last traced whole for these goals: its beginning to where it comes to that one, then
	-- that one's points. Pocket.Joins.)
	local shape = job.shape
	local joined = shape and Pocket.Joins(job.near, id, shape.at)
	local last
	-- (Traced whole: in turns, Pocket.TraceTask, as a long way takes more than a frame spares. Once traced, it is
	-- the way those asked from on it are joined to; this ask's own, where it was asked from where that began.)
	local task = not joined and job.tracing
	if not joined then
		if not task then
			task = Pocket.TraceTask(job, data, ground, id, way, search.water)
			job.tracing = task
		end
		if not Tier.Run(task, Tier.now) then return nil, true end
		job.tracing = nil
		if not task.last then return nil end
		local traced = task.way
		local points = {}
		for point = 1, traced.n - 1 do points[traced.ids[point]] = point end
		shape = { way = traced, at = points, last = task.last, order = task.order, extra = {} }
		job.shape = shape
		if task.id == id then
			traced.seconds, traced.goal, traced.cut, traced.node = way.seconds, way.goal, way.cut, way.node
			way, last = traced, task.last
			if stands then Tier.led = task.order end
		else
			-- (Asked since from a step on: joined to it, or traced anew where it doesn't come to it.)
			joined = Pocket.Joins(job.near, id, points)
			if not joined then
				task = Pocket.TraceTask(job, data, ground, id, { seconds = way.seconds, yards = 0, n = 0, goal = way.goal, cut = cut, close = true,
					look = {}, up = {}, node = way.node, ids = {}, ran = {} }, search.water)
				job.tracing = task
				if not Tier.turns[task] then
					Tier.turnSeq = (Tier.turnSeq or 0) + 1
					task._seq = Tier.turnSeq
					Tier.turns[task] = true
				end
				Tier.waitTask = task
				driver:Show()
				return nil, true
			end
		end
	end
	if joined then
		local first = stands and {} or nil
		local to = shape.way.ids[joined]
		Pocket.Trace(data, ground, job.near, id, way, search.water, first, job.roads and job, to)
		Pocket.Tail(way, shape.way, joined, search.water)
		last = shape.last
		if first then Tier.led = Pocket.Ordered(shape, first, to) end
	end
	-- (On a floor within reach of the place, not its own: at its spot nearest the place.)
	local reached = false
	for index = 1, costs and goalCount or 0 do
		if goals[index] == last then
			reached = not joined and costs[index] > 0
			-- (Past a wall from them, Pocket.Reach: the floors' own seconds leave out what made it the last resort.)
			if not node and costs[index] >= Pocket.WALLED then way.seconds = max(way.seconds - Pocket.WALLED / 64, 0) end
		end
	end
	if reached and way.n >= 2 then
		local cell = last % FSTRIDE
		local spotNorth, spotWest = Pocket.Nearest(data, ground, floor(cell / CSTRIDE), cell % CSTRIDE, floor(last / FSTRIDE), search.north, search.west)
		local spot = way.n * 3
		local fromNorth, fromWest = way[spot - 5], way[spot - 4]
		way.yards = way.yards - sqrt((way[spot - 2] - fromNorth) ^ 2 + (way[spot - 1] - fromWest) ^ 2) + sqrt((spotNorth - fromNorth) ^ 2 + (spotWest - fromWest) ^ 2)
		way[spot - 2], way[spot - 1] = spotNorth, spotWest
		way.ran[way.n] = way.yards
	end
	-- (On the place's own floor, one that tells no height (the one floor of open ground): the place's.)
	if search.up ~= nil and way.n >= 1 and way.up[way.n] == nil then
		for index = 1, own or 0 do
			if goals[index] == last then way.up[way.n] = search.up end
		end
	end
	local took = debugprofilestop() - began
	if took > stats.shapeMost then stats.shapeMost = took end
	return way
end

-- Places the nodes don't stand for -----------------------------------------------------------------
-- A node is one place, the most of its ground: in the cells over a cave its place is the hill, so a cave
-- deep under one is a pocket of nodes no link leads into or out of (a mine, a hollow under a cliff), and
-- the way over nodes knows none to anything in it. Where the ground up close is kept, the way in is found
-- floor by floor, once for each search: from the place (on the level its node is on) out to the nearest
-- places of the nodes round it that the heart reaches, its ways in. The search over nodes goes on to
-- those, each with the seconds from it to the place and its floors there (search.inside: WayOf goes on
-- along them). Someone standing in a pocket is led out the same way: from where they are to the nearest
-- place of a node round them that leads to the heart (Pocket.Exit), and on from there as anyone else.

-- The floors a place may be on, as FloorsAt; where none is under it (a crate, a counter), those of the
-- nearest cell round it that has any, Close.GOAL_ROUND cells off at the most. Of floors on more than one level,
-- those on `level` where there are any; of those, the ones near the height `up` where there are any.
function Pocket.FilterLevel(ground, into, n, level)
	local kept = 0
	for index = 1, n do
		local id = into[index]
		local cell = id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		local _, _, _, on = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
		if on == level then
			kept = kept + 1
			into[kept] = id
		end
	end
	return kept
end
function Pocket.IsHigh(ground, id, up)
	local cell = id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local height = select(5, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE)))
	if height == nil then return nil end
	return math.abs(height - up) <= Tier.UP_NEAR
end
function Pocket.Floors(data, ground, north, west, into, level, up)
	local count = FloorsAt(data, ground, north, west, into)
	-- (No floor under it, no height told: the same floors round it as its goals, Tier.Goals.)
	local row, col = CellAt(data, north, west)
	local low = count == 0 and up == nil and Tier.Unfloored(data, ground, row, col)
	if low then
		for r = row - Close.GOAL_ROUND, row + Close.GOAL_ROUND do
			for c = col - Close.GOAL_ROUND, col + Close.GOAL_ROUND do
				local tile, at = CellIn(ground, r, c)
				for k = 0, Floors(tile, at) - 1 do
					local id = k * FSTRIDE + r * CSTRIDE + c
					if (Tier.FloorUp(data, ground, id) or low) >= low then
						count = count + 1
						into[count] = id
					end
				end
			end
		end
	end
	for ring = 1, Close.GOAL_ROUND do
		if count > 0 then break end
		for dr = -ring, ring do
			for dc = -ring, ring do
				if count == 0 and max(dr < 0 and -dr or dr, dc < 0 and -dc or dc) == ring then
					count = FloorsAt(data, ground, north - dr * CELL, west - dc * CELL, into)
				end
			end
		end
	end
	if level ~= nil and count > 0 then
		local kept = Pocket.FilterLevel(ground, into, count, level)
		if kept == 0 then
			local id = into[1]
			local cell = id % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local tile, at = CellIn(ground, r, c)
			local n = Floors(tile, at)
			for k = 0, n - 1 do into[k + 1] = k * FSTRIDE + r * CSTRIDE + c end
			kept = Pocket.FilterLevel(ground, into, n, level)
			if kept == 0 and level ~= T.ABOVE then
				kept = Pocket.Level(ground, r, c, level, into)
				if kept == 0 then
					for k = 0, n - 1 do into[k + 1] = k * FSTRIDE + r * CSTRIDE + c end
				end
			end
		end
		if kept > 0 then count = kept end
	end
	if up ~= nil and count > 0 then
		local kept = 0
		for index = 1, count do
			local id = into[index]
			if Pocket.IsHigh(ground, id, up) then
				kept = kept + 1
				into[index], into[kept] = into[kept], id
			end
		end
		if kept == 0 then
			for index = 1, count do
				local id = into[index]
				if Pocket.IsHigh(ground, id, up) == nil then
					kept = kept + 1
					into[index], into[kept] = into[kept], id
				end
			end
		end
		-- None that high: someone behind a counter. The floors that high in the cells round theirs, where
		-- they are spoken to from.
		if kept == 0 then
			local round_ = Pocket.round
			for ring = 1, Close.GOAL_ROUND do
				for dr = -ring, ring do
					for dc = -ring, ring do
						if max(dr < 0 and -dr or dr, dc < 0 and -dc or dc) == ring then
							for index = 1, FloorsAt(data, ground, north - dr * CELL, west - dc * CELL, round_) do
								if Pocket.IsHigh(ground, round_[index], up) then
									kept = kept + 1
									into[kept] = round_[index]
								end
							end
						end
					end
				end
				if kept > 0 then break end
			end
		end
		-- Of those, the ones stood on dry where there are any: not the sea under a pier's end (Tier.Goals).
		local dry = 0
		for index = 1, kept do
			local id = into[index]
			local cell = id % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local _, swum = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
			if not swum then
				dry = dry + 1
				into[index], into[dry] = into[dry], id
			end
		end
		if dry > 0 then kept = dry end
		if kept > 0 then count = kept end
	end
	return count
end
Pocket.round = {}

-- The spot of a floor (cell r, c; floor k) nearest a place: the place itself where it is on the floor, else the
-- middle of the floor's quarter-cell nearest it; then how many yards the place is from the floor's edge.
function Pocket.Nearest(data, ground, r, c, k, north, west)
	local cellNorth, cellWest = CellPlace(data, r, c)
	local tile, at = CellIn(ground, r, c)
	local mask = type(tile) == "table" and select(6, Floor(tile, at, k)) or nil
	if not mask or mask == 0 then mask = 65535 end
	local quarter, best, bestNorth, bestWest = CELL / 4, nil, nil, nil
	for bit = 0, 15 do
		if mask % 2 == 1 then
			local spotNorth, spotWest = cellNorth + (1.5 - floor(bit / 4)) * quarter, cellWest + (1.5 - bit % 4) * quarter
			local offNorth, offWest = max(math.abs(spotNorth - north) - quarter / 2, 0), max(math.abs(spotWest - west) - quarter / 2, 0)
			local far = sqrt(offNorth * offNorth + offWest * offWest)
			if not best or far < best then
				best, bestNorth, bestWest = far, spotNorth, spotWest
				if far == 0 then bestNorth, bestWest = north, west end
			end
		end
		mask = floor(mask / 2)
	end
	return bestNorth, bestWest, best
end

-- Whether a floor steps anywhere at all (a floor inside a wall, under the balcony it holds up, is nowhere).
function Pocket.Leads(tile, at, k)
	local steps = Floor(tile, at, k)
	for way = 1, 8 do
		if Leads(tile, at, k, way, steps) > 0 then return true end
	end
	return false
end

-- Where someone at a place is spoken to from, besides the floors they stand on (into[1 .. count], Pocket.Floors's):
-- the other floors of their cell and of the cells round it (Close.GOAL_ROUND) within Pocket.REACH yards of them, on `level`
-- where it is asked for, never water under a place on land. The yards are from the floor's edge (Pocket.Nearest)
-- and up or down to the height they stand at (`up`; with none, the nearest of their cell's floors that lead
-- anywhere: a place has no height). An auctioneer behind an invisible wall, a banker over a counter, someone in
-- a cave whose spot's own floor is the hilltop over it: the way ends within reach of them, on whichever such floor
-- it comes to first. Each is added after the others, and costs[index] is what the steps from it to the place
-- would take along an edge (64ths of a second; 0 for their own), so a floor of theirs that is walked to is the
-- end. A floor past a wall costs Pocket.WALLED more, so it is the end only where nothing else is: in a room (a
-- shop, a hall, a cave: Pocket.Theirs), any floor of another room, the street past a shop's wall; outdoors, a
-- floor from which their own isn't a short walk (Pocket.Joined), the grass outside a hall whose floor is barely
-- above it. In a room, the room says which floors are theirs: `level` asks nothing more there. Kept by place. Returns the new count.
Pocket.REACH = 5.5             -- yards: the game's reach for speaking to someone (five yards between the two, and their size)
Pocket.JOIN = floor(24 / CELL * STEP * TIGHT)   -- 64ths: a floor in reach is theirs when their own is walked to in this (24 yards)
Pocket.WALLED = 90 * 64        -- 64ths: what a floor in reach past a wall costs more (a walk round to the door is quicker)
Pocket.costs, Pocket.had, Pocket.heights = {}, {}, {}
Pocket.reached = setmetatable({}, { __mode = "k" })   -- [ground] = { [place] = { n, id, cost, id, cost, ... } }, Pocket.Reach's
Pocket.joinJob = { near = {}, heap = { n = 0 }, wanted = {}, most = 4000, wade = WADE, lean = 0, cap = Pocket.JOIN }
-- (Looked at in a planter, Tier.Run: the first time, the floors round a place are read and walked, which can take
-- a while. nil while that goes on.)
Pocket.reaching = setmetatable({}, { __mode = "k" })   -- [ground] = { [place] = its task }
Pocket.reachedMod = setmetatable({}, { __mode = "k" })
function Pocket.Reach(data, ground, north, west, into, count, level, up)
	local costs = Pocket.costs
	local posKey = (floor(north * 10 + 0.5) + 262144) * 524288 + floor(west * 10 + 0.5) + 262144
	local byGround, key
	if level == nil and up == nil then
		byGround = Pocket.reached[ground]
		if not byGround then
			byGround = { n = 0 }
			Pocket.reached[ground] = byGround
		end
		key = posKey
	else
		local modRoot = Pocket.reachedMod[ground]
		if not modRoot then
			modRoot = { n = 0 }
			Pocket.reachedMod[ground] = modRoot
		end
		local modKey = (level or 4) * 16384 + (up and (floor(up + 0.5) + 4096) or 0)
		byGround = modRoot[modKey]
		if not byGround then
			if modRoot.n >= 32 then
				wipe(modRoot)
				modRoot.n = 0
			end
			byGround = { n = 0 }
			modRoot[modKey], modRoot.n = byGround, modRoot.n + 1
		end
		key = posKey
	end
	local kept = byGround[key]
	if not kept then
		local tasks = Pocket.reaching[ground]
		if not tasks then
			tasks = {}
			Pocket.reaching[ground] = tasks
		end
		local taskKey = (level == nil and up == nil) and posKey or (posKey .. ":" .. tostring(level) .. ":" .. tostring(up))
		local task = tasks[taskKey]
		if not task then
			task = { fn = Pocket.ReachLook, after = Pocket.Reached, failed = Pocket.Reached, data = data, ground = ground, north = north,
				west = west, level = level, up = up, key = key, taskKey = taskKey, tasks = tasks, byGround = byGround, into = {}, count = count, costs = {},
				had = {}, heights = {}, least = 0 }
			for index = 1, count do task.into[index] = into[index] end
			tasks[taskKey] = task
		end
		if not Tier.Run(task, Tier.now) then return nil end
		kept = byGround[key]
		if not kept then return 0 end
	end
	for index = 1, kept.n do into[index], costs[index] = kept[index * 2 - 1], kept[index * 2] end
	return kept.n
end
function Pocket.ReachLook(task)
	local into, costs = task.into, task.costs
	local count = Pocket.Within(task.data, task.ground, task.north, task.west, into, task.count, task.level, task.up, task)
	local kept = { n = count }
	for index = 1, count do kept[index * 2 - 1], kept[index * 2] = into[index], costs[index] end
	local byGround = task.byGround
	if byGround.n >= 64 then
		wipe(byGround)
		byGround.n = 0
	end
	byGround[task.key], byGround.n = kept, byGround.n + 1
end
function Pocket.Reached(task)
	task.tasks[task.taskKey] = nil
end

-- The room a floor is in (Floor's: 0 the open air, or a floor whose room isn't told).
function Pocket.Room(ground, id)
	local cell = id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local room = select(9, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE)))
	return room or 0
end

-- The room someone's own floors (into[1 .. count]) are all in: a shop, a hall, a cave. nil outdoors, or where
-- they are in more than one. Someone in a room is spoken to from that room: across a counter, never through
-- its wall from the street outside, however near.
function Pocket.Theirs(ground, into, count)
	local room
	for index = 1, count do
		local each = Pocket.Room(ground, into[index])
		if each == 0 or (room and each ~= room) then return nil end
		room = each
	end
	return room
end

-- The floors from which someone's own (into[1 .. count], in cell row, col) are walked to in Pocket.JOIN at the
-- most: what that takes, as a job's near has it (nil: not a short walk). Then true where their floors are shut
-- in, every floor that leads to them that near (behind an invisible wall, in a booth).
function Pocket.Joined(ground, into, count, row, col)
	-- (A planter's own, sowing a search's goals: it may pause in here, Tier.Run.)
	local job = Tier.plantJob or Pocket.joinJob
	local near, heap = job.near, job.heap
	wipe(near)
	for index = 1, heap.n do heap[index] = nil end
	heap.n = 0
	job.ground, job.looked, job.done, job.capped, job.found, job.row, job.col = ground, 0, nil, nil, nil, row, col
	for index = 1, count do
		near[into[index]] = 0
		Push(heap, into[index])
	end
	if Tier.plantTill then
		repeat
			local till = Tier.plantTill
			CloseStep(job, till and max(0, till - debugprofilestop()) or math.huge)
			if not job.done then coroutine.yield(false) end
		until job.done
	else
		CloseStep(job, math.huge)
	end
	return near, not job.capped and job.looked < job.most
end

-- scratch: { costs, had, heights } of its own, where it may pause (Pocket.Reach); else Pocket's.
function Pocket.Within(data, ground, north, west, into, count, level, up, scratch)
	scratch = scratch or Pocket
	local costs, had, heights = scratch.costs, scratch.had, scratch.heights
	wipe(had)
	wipe(heights)
	local joined, own = nil, count
	local land = false
	for index = 1, count do
		local id = into[index]
		costs[index], had[id] = 0, true
		local cell = id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		land = land or not select(2, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE)))
	end
	local row, col = CellAt(data, north, west)
	-- (With no height asked for, a floor that tells none of its own stands at its node's: FloorHeight.)
	if up ~= nil then
		heights[1] = up
	else
		local own, ownAt = CellIn(ground, row, col)
		for k = 0, Floors(own, ownAt) - 1 do
			local height = Pocket.Leads(own, ownAt, k) and FloorHeight(data, ground, k * FSTRIDE + row * CSTRIDE + col)
			if height then heights[#heights + 1] = height end
		end
	end
	local reach = Pocket.REACH
	local round = Close.GOAL_ROUND
	-- (In a room, the room says what is past a wall, and which floors are theirs: their level is the room's.)
	local room = own > 0 and Pocket.Theirs(ground, into, own)
	for r = row - round, row + round do
		for c = col - round, col + round do
			local tile, at = CellIn(ground, r, c)
			for k = 0, Floors(tile, at) - 1 do
				local id = k * FSTRIDE + r * CSTRIDE + c
				local _, swum, _, look = Floor(tile, at, k)
				local edge = select(3, Pocket.Nearest(data, ground, r, c, k, north, west))
				local ok = not had[id] and edge <= reach and (level == nil or room or look == level) and not (swum and land) and Pocket.Leads(tile, at, k)
				if ok and #heights > 0 then
					-- (At a height asked for, only a floor that tells its own, as Pocket.Floors.)
					local height, rise = up == nil and FloorHeight(data, ground, id) or select(5, Floor(tile, at, k)), nil
					for _, each in ipairs(heights) do
						if height and (not rise or math.abs(each - height) < rise) then rise = math.abs(each - height) end
					end
					ok = rise ~= nil and edge * edge + rise * rise <= reach * reach
				end
				if ok then
					-- (No less than the steps from it to their cell, past an edge: a floor of theirs that is walked to
					-- is never left for one round it.)
					local dr, dc = math.abs(r - row), math.abs(c - col)
					local steps = (dr == 0 and dc == 0) and STEP or (dr < dc and dr * SLANT + (dc - dr) * STEP or dc * SLANT + (dr - dc) * STEP)
					-- (Past a wall from theirs: only where nothing else is. In a room, any floor of another room
					-- is; outdoors, one their own floors aren't a short walk from.)
					local walled
					if room then
						walled = Pocket.Room(ground, id) ~= room
					else
						joined = joined or Pocket.Joined(ground, into, own, row, col)
						local walk = joined[id]
						walled = not walk or floor(walk / CKEPT) > Pocket.JOIN
					end
					count = count + 1
					into[count], costs[count], had[id] = id, floor(steps * TIGHT + 0.5) + (walled and Pocket.WALLED or 0), true
				end
			end
		end
	end
	return count
end

-- Whether a place asked for on `level` is gone into as a pocket (Begin): it has a floor on that level,
-- and the node it stands at is on another, with no tier on it (a cave under the hill its node stands for,
-- too small to be a tier of its own). Kept by place. Looked at in a planter (Tier.Run): the place's floors read for
-- the first time can take a while. nil while that goes on.
Pocket.splits, Pocket.splitsUp, Pocket.splitCount, Pocket.splitUpCount, Pocket.splitFloors, Pocket.splitting = {}, {}, 0, 0, {}, {}
function Pocket.Split(world, data, north, west, level)
	local splits = Pocket.splits[world]
	local key = ((floor(north) + 32768) * 65536 + floor(west) + 32768) * 8 + level
	local split = splits and splits[key]
	if split ~= nil then return split end
	local ground = GroundOf(world, data)
	if not ground then return false end
	if not splits then
		splits = {}
		Pocket.splits[world] = splits
	end
	local byWorld = Pocket.splitting[world]
	if not byWorld then
		byWorld = {}
		Pocket.splitting[world] = byWorld
	end
	local task = byWorld[key]
	if not task then
		task = { fn = Pocket.SplitLook, after = Pocket.SplitDone, failed = Pocket.SplitDone, world = world, key = key, splits = splits,
			byWorld = byWorld, data = data, ground = ground, north = north, west = west, level = level }
		byWorld[key] = task
	end
	if not Tier.Run(task, Tier.now) then return nil end
	return splits[key] or false
end
function Pocket.SplitDone(task)
	task.byWorld[task.key] = nil
end
function Pocket.SplitLook(task)
	local data, ground, north, west, level, key = task.data, task.ground, task.north, task.west, task.level, task.key
	local splits = task.splits
	local split = false
	local row, col = Stand(data, north, west)
	local tile, at = Record(data, row or -1, col or -1)
	local tiered = false
	if tile and Tier.Of(data, row, col) > 1 then
		for _, each in ipairs(Tier.Goals(data, ground, row, col, north, west)) do
			if select(4, Tier.Place(data, each)) == level then tiered = true end
		end
	end
	if tile and not tiered and byte(tile, at + 11) ~= level then
		local into = Pocket.splitFloors
		local count = FloorsAt(data, ground, north, west, into)
		for index = 1, count do
			local id = into[index]
			local cell = id % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local _, _, _, on = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
			if on == level then
				split = true
				break
			end
		end
	end
	if Pocket.splitCount > 200 then
		wipe(Pocket.splits)
		Pocket.splitCount = 0
		Pocket.splits[task.world] = splits
		wipe(splits)
	end
	splits[key], Pocket.splitCount = split, Pocket.splitCount + 1
end

Tier.SPLIT_UP = 12             -- yards a floor may be from a tier of one floor's place height and still be on it
function Pocket.SplitUp(world, data, north, west, up)
	local splits = Pocket.splitsUp[world]
	local key = ((floor(north) + 32768) * 65536 + floor(west) + 32768) * 16384 + floor(up + 0.5) + 4096
	local split = splits and splits[key]
	if split ~= nil then return split end
	split = false
	local ground = GroundOf(world, data)
	local into = Pocket.splitFloors
	local count = ground and Pocket.Floors(data, ground, north, west, into, nil, up) or 0
	for index = 1, count do
		local id = into[index]
		local cell = id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		local _, _, _, look, height = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
		if height and math.abs(height - up) <= Tier.UP_NEAR then
			local row, col = floor(r / 8), floor(c / 8)
			local n, text, at = Tier.Of(data, row, col)
			local on = false
			if n > 1 then
				for tier = 0, n - 1 do
					local from = at + 1 + tier * Tier.RECORD + 6
					local lowL, lowH, highL, highH = byte(text, from, from + 3)
					local low, high = (lowL + lowH * 256 - 20000) / 2, (highL + highH * 256 - 20000) / 2
					if max(low - height, height - high, 0) <= Tier.SLACK then on = true end
				end
			elseif n == 1 then
				local placeUp = select(5, Tier.Place(data, row * STRIDE + col))
				on = placeUp ~= nil and math.abs(placeUp - height) <= Tier.SPLIT_UP
			end
			if not on then split = look end
			break
		end
	end
	if Pocket.splitUpCount > 200 then
		wipe(Pocket.splitsUp)
		Pocket.splitUpCount, splits = 0, nil
	end
	if not splits then
		splits = {}
		Pocket.splitsUp[world] = splits
	end
	splits[key], Pocket.splitUpCount = split, Pocket.splitUpCount + 1
	return split
end

-- The level a place is asked for on, held to the height it is asked for at. A height is where something
-- stands, to the yard; a level is a word about the floors, and whoever tells it may have read it off the
-- wrong one: someone in a shop the floors don't know has only the mountain's top in their cell, 130 yards
-- over the hall they stand in (Ironforge), and asked for "on the ground" at the hall's height the way went
-- out of the gate and round over the mountain. So where the place has floors that high (its own, or the
-- nearest round it: Tier.Near, Tier.NearRound, as Tier.Goals reaches them), none of them on `level`, and no
-- floor of its own on `level` that may be that high (one that tells no height stands about at its node's:
-- within Tier.FAR_UP, a node being 33 yards of hillside), the level is theirs.
-- Asked by every map in every frame: kept by place, level and height as one number (no text is made), a
-- table a world; what is asked with no level or no height costs two comparisons.
Tier.FAR_UP = 40               -- yards a floor that tells no height of its own may stand from its node's
Tier.asked, Tier.askedCount = {}, 0
function Tier.Asked(world, north, west, level, up)
	if level == nil or up == nil then return level end
	local kept = Tier.asked[world]
	local key = (((floor(north) + 32768) * 65536 + floor(west) + 32768) * 16384 + floor(up + 0.5) + 4096) * 4 + level
	local asked = kept and kept[key]
	if asked ~= nil then return asked end
	local data = T.data.nodes[world]
	local ground = data and GroundOf(world, data)
	if not ground then return level end
	asked = level
	local row, col = CellAt(data, north, west)
	local ring = Tier.Near(ground, row, col, up) and 0 or Tier.NearRound(ground, row, col, up)
	if ring then
		local mine, theirs = false, nil
		local own, ownAt = CellIn(ground, row, col)
		for k = 0, Floors(own, ownAt) - 1 do
			local _, _, _, look, height = Floor(own, ownAt, k)
			if look == level then
				local slack = Tier.UP_NEAR
				if height == nil then height, slack = FloorHeight(data, ground, k * FSTRIDE + row * CSTRIDE + col), Tier.FAR_UP end
				if height == nil or math.abs(height - up) <= slack then mine = true end
			end
		end
		for r = row - ring, mine and row - ring - 1 or row + ring do
			for c = col - ring, col + ring do
				if max(r < row and row - r or r - row, c < col and col - c or c - col) == ring then
					local tile, cell = CellIn(ground, r, c)
					for k = 0, Floors(tile, cell) - 1 do
						local _, _, _, look, height = Floor(tile, cell, k)
						if height and math.abs(height - up) <= Tier.UP_NEAR then
							if look == level then mine = true else theirs = theirs or look end
						end
					end
				end
			end
		end
		if not mine and theirs ~= nil then asked = theirs end
	end
	if Tier.askedCount > 400 then
		wipe(Tier.asked)
		Tier.askedCount, kept = 0, nil
	end
	if not kept then
		kept = {}
		Tier.asked[world] = kept
	end
	kept[key], Tier.askedCount = asked, Tier.askedCount + 1
	return asked
end

-- The places of a node's tiers (none for no node): for each, the floor its place is on, its key, whether
-- the heart reaches it, and whether it leads to the heart, as Pocket.places' n-th four.
Pocket.found = {}
function Pocket.Places(data, row, col)
	local found, count = Pocket.found, 0
	for tier = 0, Tier.Of(data, row, col) - 1 do
		local key = tier * Tier.SPAN + row * STRIDE + col
		local north, west, _, _, _, which, what = Tier.Place(data, key)
		if north then
			local cellRow, cellCol = CellAt(data, north, west)
			found[count * 4 + 1], found[count * 4 + 2] = which * FSTRIDE + cellRow * CSTRIDE + cellCol, key
			-- (A ride out of it leads on too: a door's lever side, out of a tunnel shut at both ends.)
			found[count * 4 + 3] = floor(what / REACHED) % 2 == 1
			found[count * 4 + 4] = floor(what / LEAVES) % 2 == 1 or (data.liftOut ~= nil and data.liftOut[key] ~= nil)
			count = count + 1
		end
	end
	return count
end

-- The search up close for a search's ways in: from the floors of each of its places the heart doesn't
-- reach (search.off), nearest first all round, toward the places of the nodes round them that it does.
-- From the floors on the level asked for (search.level), else on the level of each place's node; any: from
-- all of them (a hilltop nothing climbs to over the cave the place is in). nil where there is nothing to
-- look from or for.
function Pocket.InJob(search, ground, any)
	local data, off, into, round = search.data, search.off, Pocket.places, Pocket.ROUND
	local job = { key = search.key, data = data, ground = ground, water = search.water, near = {}, heap = { n = 0 }, wanted = {}, looked = 0,
		most = Pocket.MOST, wade = search.water and 1 or WADE, lean = 0, row = 0, col = 0, goalOf = {}, ways = {}, nodes = {}, any = any }
	for index = 1, #off, 5 do
		local row, col = off[index + 3], off[index + 4]
		local tile, at = Record(data, row, col)
		local level = search.level or byte(tile, at + 11)
		local count = Pocket.Floors(data, ground, off[index + 1], off[index + 2], into, not any and level or nil, not any and search.up or nil)
		if count > 0 then job.had = true end
		for k = 1, count do
			local id = into[k]
			if not job.near[id] then
				job.near[id], job.goalOf[id] = 0, off[index]
				Push(job.heap, id)
			end
		end
		local found = Pocket.found
		for dr = -round, round do
			for dc = -round, round do
				for n = 0, Pocket.Places(data, row + dr, col + dc) - 1 do
					if found[n * 4 + 3] then job.wanted[found[n * 4 + 1]] = found[n * 4 + 2] end
				end
			end
		end
	end
	if job.heap.n == 0 or next(job.wanted) == nil then return nil end
	stats.closes = stats.closes + 1
	return job
end

-- Goes on with a search for ways in for up to `ms` milliseconds: each floor it comes to that it looks for
-- is a way in (job.ways; its node job.nodes), until there are WAYS of them, or what is left to look at is
-- SPARE further than the first, or there is nothing more (job.finished).
function Pocket.Run(job, ms)
	local began = debugprofilestop()
	while not job.finished do
		local left = ms - (debugprofilestop() - began)
		if left <= 0 then break end
		job.found = nil
		CloseStep(job, left)
		local id, ways = job.found, job.ways
		if id then
			local n = #ways + 1
			ways[n], job.nodes[n] = id, job.wanted[id]
			job.wanted[id] = nil
			if n == 1 then job.limit = floor(job.near[id] / CKEPT) + Pocket.SPARE end
		end
		local top = job.heap[1]
		if job.done or #ways >= Pocket.WAYS or (job.limit and (not top or floor(top / CSPAN) > job.limit)) then job.finished = true end
	end
	local took = debugprofilestop() - began
	stats.closeMs = stats.closeMs + took
	if took > stats.closeMost then stats.closeMost = took end
end

-- A finished search's ways in, kept for its goals (Pocket.ins[key]): { node, ticks, goal, way (its
-- floors, from the node's place to the goal's) }, or false for none.
function Pocket.Done(job)
	if job.kept ~= nil then return job.kept end
	local kept = false
	for index, id in ipairs(job.ways) do
		local way = { n = 0, yards = 0, look = {}, up = {} }
		local last = Pocket.Trace(job.data, job.ground, job.near, id, way, job.water)
		kept = kept or {}
		kept[#kept + 1] = { node = job.nodes[index], ticks = max(1, floor(floor(job.near[id] / CKEPT) / 64 / TICK + 0.5)), goal = job.goalOf[last] or 1, way = way }
	end
	job.kept = kept
	if Pocket.kept >= 200 then
		wipe(Pocket.ins)
		Pocket.kept = 0
	end
	Pocket.ins[job.key], Pocket.kept = kept, Pocket.kept + 1
	return kept
end

-- A search's ways in, once: true when it was given some now (to be asked again), "working" while they are
-- found, nil for none. wait: found here and now.
function Pocket.Enter(search, wait)
	if search.entered or not search.off then return nil end
	local data = search.data
	local ground = search.world and GroundOf(search.world, data)
	if not ground then return nil end
	local kept = Pocket.ins[search.key]
	if kept == nil then
		local job = search.entering
		if not job then
			job = Pocket.InJob(search, ground)
			if not job then
				search.entered = true
				return nil
			end
			search.entering = job
		end
		if not job.finished then
			if wait then
				Pocket.Run(job, math.huge)
			else
				local now = GetTime()
				if now ~= frame then frame, spent = now, 0 end
				local left = Close.Left()
				if left > 0 then
					local began = debugprofilestop()
					Pocket.Run(job, left)
					spent = spent + debugprofilestop() - began
				end
			end
		end
		if not job.finished then
			job.asked = GetTime()
			if not Pocket.pending[job] then
				Pocket.seq = (Pocket.seq or 0) + 1
				job._seq = Pocket.seq
				Pocket.pending[job] = true
			end
			Tier.waitPocket = job
			driver:Show()
			return "working"
		end
		Pocket.pending[job] = nil
		-- (None from the floors on its node's level: from all of the place's.)
		-- Don't try the other floors when this level had some and none of them led out: the other floor
		-- of a cliff is the lake under it, and that way in is a swim to a wall.
		if #job.ways == 0 and not job.any and not job.had then
			search.entering = Pocket.InJob(search, ground, true)
			if search.entering then return Pocket.Enter(search, wait) end
		end
		kept = Pocket.Done(job)
	end
	search.entered, search.entering = true, nil
	if not kept then return nil end
	local inside = search.inside or {}
	search.inside = inside
	for _, entry in ipairs(kept) do
		local node, ticks = entry.node, entry.ticks
		local had = CostAt(search, node)
		if not had or ticks < floor(had / KEPT) then
			SetCost(search, node, ticks * KEPT)
			search.goalAt[node], inside[node] = entry.goal, entry.way
			local base = node % Tier.SPAN
			Push(search.heap, (ticks + Guess(floor(base / STRIDE), base % STRIDE, search.toRow, search.toCol)) * SPAN + node)
		end
	end
	stats.ins = stats.ins + 1
	search.done, search.joinedNode, search.goalNode = false, nil, nil
	-- (Quicker ways in: what was sure may not be. Sure.)
	wipe(search.sure)
	search.sure.n = 0
	return true
end

-- The way out for someone standing at north, west in a pocket node (row, col): from the floor they are on
-- to the nearest place round them of a node that leads to the heart. { seconds, north, west (that node's
-- place), and the floors as a way's points } (kept for that floor); "working" while it is found; nil for
-- none. One search is kept, for the node last asked from.
function Pocket.Exit(data, ground, world, north, west, row, col, wait)
	local starts = Pocket.places
	local count = Pocket.Floors(data, ground, north, west, starts)
	if count == 0 then return nil end
	-- (From the floor you stand on, as a way over nodes starts: never from the mountain's top over the tunnel
	-- you're in. Its way down ran through the tunnel's wall.)
	count = Standing(ground, starts, count, north, west)
	if count == 0 then return nil end
	local key = world * SPAN + row * STRIDE + col
	local job = Pocket.exit
	if not job or job.key ~= key or job.ground ~= ground then
		if job then Pocket.pending[job] = nil end
		job = { key = key, data = data, ground = ground, near = {}, heap = { n = 0 }, wanted = {}, looked = 0, most = Pocket.MOST,
			wade = waterOn and 1 or WADE, lean = 1, nodeOf = {}, outs = {} }
		local round, found = Pocket.ROUND, Pocket.found
		for dr = -round, round do
			for dc = -round, round do
				for n = 0, Pocket.Places(data, row + dr, col + dc) - 1 do
					local id = found[n * 4 + 1]
					if found[n * 4 + 4] and not job.near[id] then
						job.near[id], job.nodeOf[id] = 0, found[n * 4 + 2]
						Push(job.heap, id)
					end
				end
			end
		end
		-- (Nothing round them leads to the heart: no way out.)
		job.none = job.heap.n == 0
		Pocket.exit = job
		stats.closes = stats.closes + 1
	end
	if job.none then return nil end
	local id = CloseKnown(job, starts, count)
	if not id then
		if job.done then return nil end
		CloseAim(job, starts, count)
		if wait then
			while not job.found and not job.done do CloseStep(job, math.huge) end
		else
			local now = GetTime()
			if now ~= frame then frame, spent = now, 0 end
			local most = Close.Now()
			if spent < most then
				local began = debugprofilestop()
				CloseStep(job, most - spent)
				spent = spent + debugprofilestop() - began
			end
		end
		id = job.found
		if not id then
			if job.done then return nil end
			job.asked = GetTime()
			if not Pocket.pending[job] then
				Pocket.seq = (Pocket.seq or 0) + 1
				job._seq = Pocket.seq
				Pocket.pending[job] = true
			end
			Tier.waitPocket = job
			driver:Show()
			return "working"
		end
	end
	local out = job.outs[id]
	if not out then
		out = { n = 0, yards = 0, look = {}, up = {}, leds = setmetatable({}, { __mode = "k" }) }
		local node = job.nodeOf[Pocket.Trace(data, ground, job.near, id, out, waterOn)]
		out.seconds = floor(job.near[id] / CKEPT) / 64
		out.north, out.west = Tier.Place(data, node)
		out.key = node
		out.ride = data.liftOut ~= nil and data.liftOut[node] ~= nil
		job.outs[id] = out
		stats.outs = stats.outs + 1
	end
	return out
end

-- How long from someone standing in a pocket of nodes to a search's goals: by their way out, then as from
-- where it leads. As Answer, with the way out last (for Pocket.Lead); nil where they aren't in one, or no
-- way out is known.
function Pocket.Out(search, north, west, row, col, wait, key)
	local data = search.data
	-- (Not from a way out itself: one that leads to the heart, or a ride out of the pocket. Asked from it, the way
	-- out found was itself, and was asked from again without end: the game stalled on a stack overflow.)
	local from = key or row * STRIDE + col
	if select(3, What(data, from)) or (data.liftOut and data.liftOut[from]) then return nil end
	local ground = search.world and GroundOf(search.world, data)
	if not ground then return nil end
	local out = Pocket.Exit(data, ground, search.world, north, west, row, col, wait)
	if out == "working" then return nil, "working" end
	if not out or out.key == key then return nil end
	-- (Out by a ride from the pocket itself, a gate's lever in the tunnel: the pocket is joined to where it leads,
	-- and the tunnel's own links lead there. Asked again from where you stand: the way by the far gate is found
	-- too, not only by the nearest. Once: then it is joined.)
	if out.ride and not search.done and not search.joined and search.joinedNode == key then
		search.joined = true
		return Answer(search, north, west, wait)
	end
	local seconds, goal, more, node = Answer(search, out.north, out.west, wait, out.key)
	if seconds then return seconds + out.seconds, goal, more, node, out end
	if goal == "far" then return nil, goal, more + out.seconds end
	return nil, goal
end

-- A way found floor by floor (`first`: a way out, a beginning), then a way over nodes on from the place it
-- ends at, as one way taking `seconds`. first's points are way.fine: on the floors' own way.
-- (Kept on the first way, the last one made from it: asked again each frame while the rest is worked out, the
-- same one is handed back. Nobody writes into a way handed out.)
function Pocket.Then(first, way, seconds)
	local kept = first.thenLed
	if kept and first.thenOf == way and kept.seconds == seconds then return kept end
	local led = Pocket.Onto(first, way, seconds)
	first.thenOf, first.thenLed = way, led
	return led
end
function Pocket.OntoAdd(led, from, point)
	local spot = led.n * 3
	led[spot + 1], led[spot + 2], led[spot + 3] = from[point * 3 - 2], from[point * 3 - 1], from[point * 3]
	led.n = led.n + 1
	led.look[led.n], led.up[led.n] = from.look[point], from.up[point]
end
function Pocket.Onto(first, way, seconds)
	local led = { seconds = seconds, yards = first.yards + way.yards, goal = way.goal, cut = way.cut, close = way.close,
		n = 0, look = {}, up = {}, fine = {}, fall = way.fall, steer = way.steer, water = way.water or first.water }
	for point = 1, first.n do
		Pocket.OntoAdd(led, first, point)
		led.fine[led.n] = true
	end
	for point = 2, way.n do
		Pocket.OntoAdd(led, way, point)
		if way.drop and way.drop[point] then
			led.drop = led.drop or {}
			led.drop[led.n] = true
		end
		if way.lift and way.lift[point] then
			led.lift = led.lift or {}
			led.lift[led.n] = true
		end
		if way.fine and way.fine[point] then led.fine[led.n] = true end
	end
	return led
end

-- A way over nodes led on from a way out (Pocket.Exit): one way, from where they stand; kept while the way
-- is the same. way as it is without one.
function Pocket.Lead(out, way)
	if not out or not way then return way end
	local led = out.leds[way]
	if led then return led end
	led = Pocket.Then(out, way, way.seconds + out.seconds)
	out.leds[way] = led
	return led
end

-- What is left of the searches for ways in and out, for up to `ms` milliseconds for the way led along now's
-- (focus: its ways in, and the way out of where you stand) and `spare` for the rest (T.Work). True when one
-- is done that was waited for.
Pocket.list = {}
function Pocket.Work(ms, spare, focus, now)
	local began, any, clockNow = debugprofilestop(), false, now or GetTime()
	spare = spare or ms
	local list, count = Pocket.list, 0
	for job in pairs(Pocket.pending) do
		local search = searches[job.key]
		if job.asked and clockNow - job.asked > T.STALE and not (search and Tier.Wanted(search, clockNow)) then
			Pocket.pending[job] = nil
		else
			count = count + 1
			list[count] = job
		end
	end
	if count > 1 then table.sort(list, Tier.ByOrder) end
	for index = 1, count do
		local job = list[index]
		list[index] = nil
		if Pocket.pending[job] then
			-- (The way led along's, or one someone waits to be told of: Tier.Wanted.)
			local search = searches[job.key]
			local mine = focus ~= nil and (job.outs ~= nil or search == focus) or (now and search and Tier.Wanted(search, now))
			local left = (mine and ms or spare) - (debugprofilestop() - began)
			if left > 0 then
				if job.outs then
					CloseStep(job, left)
					if job.found or job.done then Pocket.pending[job] = nil end
				else
					Pocket.Run(job, left)
					if job.finished then
						-- (Kept for its goals, but none from its node's level only: Enter looks again from all floors.)
						if #job.ways > 0 or job.any then Pocket.Done(job) end
						Pocket.pending[job] = nil
					end
				end
				if not Pocket.pending[job] then any = true end
			end
		end
	end
	return any
end

-- The levels there are floors on at a place: ground, under, above (true each); nil where nothing is kept.
function T.Levels(world, north, west)
	local data = T.data.nodes[world]
	local ground = GroundOf(world, data)
	if not ground then return nil end
	local count = FloorsAt(data, ground, north, west, goals)
	if count == 0 then return nil end
	local onGround, under, above = false, false, false
	for index = 1, count do
		local id = goals[index]
		local cell = id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		local _, _, _, level = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
		if level == T.UNDER then under = true elseif level == T.ABOVE then above = true else onGround = true end
	end
	return onGround, under, above
end

-- Whether a place stands on a ledge over a drop: no floor under it at all, and the floors round it stand well
-- apart in height (Tier.Unfloored). The way ends on the highest of them, and the rest is a hop down.
function T.Ledge(world, north, west)
	local data = T.data.nodes[world]
	local ground = data and GroundOf(world, data)
	if not ground then return false end
	local row, col = CellAt(data, north, west)
	local _, top, bottom = Tier.Unfloored(data, ground, row, col)
	return top ~= nil and top - bottom > Tier.UP_NEAR
end

-- Whether a place is water: true where every floor there is swum (the open sea, a lake), false where any
-- floor there is walked (a shore, a bridge over a river, a pier); nil where nothing is kept.
function T.Water(world, north, west)
	local data = T.data.nodes[world]
	local ground = GroundOf(world, data)
	if not ground then return nil end
	local count = FloorsAt(data, ground, north, west, goals)
	if count == 0 then return nil end
	for index = 1, count do
		local id = goals[index]
		local cell = id % FSTRIDE
		local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
		local _, swum = Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))
		if not swum then return false end
	end
	return true
end

-- Riding a lift ---------------------------------------------------------------------------------
-- A ride is noticed as it happens: someone stands still (waiting for the lift and riding it: Ridden.STILL_FOR
-- seconds within Ridden.STILL yards), then steps off onto a floor a few yards away (Ridden.OFF) that no few steps
-- lead to from the floor they stood on, Ridden.RISE yards or more above it. Down is the same lift, so only a ride
-- up is noticed: a fall off a cliff is never one. Not on a flight, nor dead (a spirit goes anywhere).
-- What is noticed is kept (ShyWayDB.lifts: { world, foot north, foot west, head north, head west,
-- seconds }) and found ways go by it at once. (Data\Lifts.lua holds those ridden before it shipped.)
local NEAR_STEPS = 6
local Ridden = { STILL = 1.5, STILL_FOR = 5, OFF = 15, RISE = 12, MOST = 90 }   -- yards, seconds, yards, yards, seconds kept at most
local rider = {}               -- where someone was last seen: world, ground, floor, north, west, since (when they came to stand there),
                               -- seen (when they were last looked at)
local seen, near, todo = {}, {}, {}
Tier.rider, Tier.NEAR_STEPS, Tier.wanted = rider, NEAR_STEPS, {}
Tier.PEAK = 60                 -- yards a floor out of doors is over one under ground at the same spot from which the game's
                               -- "out of doors" doesn't say which of the two someone first seen there is on
Tier.JUMP = 40                 -- yards: further than a few steps lead (NEAR_STEPS) ...
Tier.FASTEST = 80              -- ... and quicker than this many yards a second is no walk or ride but a jump (Ride.lua's)

-- The floors a few steps lead to from a floor: near[floor] = the fewest steps there.
-- walking: only steps that are walked, none that falls off an edge (steeper than any stair: Tier.FALL_*).
-- targets[1 .. count]: only these are wanted, and the look stops once it has come to each (they have the steps
-- a whole look gives them; the rest of near is what was come to by then).
local function NearFloors(ground, from, steps, walking, targets, count)
	wipe(near)
	wipe(todo)
	near[from], todo[1] = 0, from
	local left = 0
	for index = 1, count or 0 do
		local id, again = targets[index], false
		for other = 1, index - 1 do
			if targets[other] == id then
				again = true
				break
			end
		end
		if not again and id ~= from then left = left + 1 end
	end
	if count and left == 0 then return near end
	local first, last = 1, 1
	while first <= last do
		local id = todo[first]
		first = first + 1
		local depth = near[id]
		if depth < steps then
			local k, cell = floor(id / FSTRIDE), id % FSTRIDE
			local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
			local tile, at = CellIn(ground, r, c)
			local leads, _, _, _, here = Floor(tile, at, k)
			for way = 1, 8 do
				local onto = Leads(tile, at, k, way, leads)
				local floorOf = 0
				local thereTile, thereAt
				if walking and here then thereTile, thereAt = CellIn(ground, r + ROW[way], c + COL[way]) end
				while onto > 0 do
					if onto % 2 == 1 then
						local next = floorOf * FSTRIDE + (r + ROW[way]) * CSTRIDE + c + COL[way]
						if not near[next] and thereTile then
							local there = select(5, Floor(thereTile, thereAt, floorOf))
							if there and here - there > (way % 2 == 1 and Tier.FALL_STRAIGHT or Tier.FALL_CORNER) then next = nil end
						end
						if next and not near[next] then
							near[next] = depth + 1
							last = last + 1
							todo[last] = next
							if count then
								for index = 1, count do
									if targets[index] == next then
										left = left - 1
										break
									end
								end
								if left == 0 then return near end
							end
						end
					end
					onto, floorOf = floor(onto / 2), floorOf + 1
				end
			end
		end
	end
	return near
end
Tier.NearFloors = NearFloors
-- The floors a few steps lead to from the floor the player stands on, kept while they stand on it: whichever
-- floor a way begins on is asked at every place a build asks the ground from, in a town a dozen times a build,
-- and each was a look round a hundred floors.
Tier.reached = { map = {} }
function Tier.Reach(ground, from)
	local kept = Tier.reached
	if kept.ground ~= ground or kept.from ~= from then
		local map = kept.map
		wipe(map)
		for id, depth in pairs(NearFloors(ground, from, NEAR_STEPS)) do map[id] = depth end
		kept.ground, kept.from = ground, from
	end
	return kept.map
end

-- A lift ridden between two places: kept, and the ways go by it. Two of the same lift are one.
-- Returns true if it was a lift. It isn't one where no lift's model stands (Tier.LiftAt).
function T.Rode(world, footNorth, footWest, headNorth, headWest, seconds)
	if not Tier.LiftAt(world, footNorth, footWest) then return false end
	local saved = T.Saved()
	saved.lifts = saved.lifts or {}
	for _, lift in ipairs(saved.lifts) do
		if lift[1] == world and (lift[2] - footNorth) ^ 2 + (lift[3] - footWest) ^ 2 < Ridden.OFF * Ridden.OFF
			and (lift[4] - headNorth) ^ 2 + (lift[5] - headWest) ^ 2 < Ridden.OFF * Ridden.OFF then
			return true
		end
	end
	local lifts = saved.lifts
	lifts[#lifts + 1] = { world, floor(footNorth * 10 + 0.5) / 10, floor(footWest * 10 + 0.5) / 10,
		floor(headNorth * 10 + 0.5) / 10, floor(headWest * 10 + 0.5) / 10, floor(math.min(Ridden.MOST, seconds) + 0.5) }
	liftsKnown = liftsKnown + 1
	return true
end

-- Of the floors at a place (into[1 .. count]), those someone indoors (or not) may be on: a floor under ground is
-- indoors (Ironforge's halls under the mountain's top, the city under the ruins), any other is not; all of them
-- where none is. Returns how many.
function Tier.Indoors(ground, into, count, indoors)
	local kept = 0
	for index = 1, count do
		local id = into[index]
		if (Tier.LookOf(ground, id) == T.UNDER) == indoors then
			kept = kept + 1
			into[index], into[kept] = into[kept], id
		end
	end
	return kept > 0 and kept or count
end

-- Someone on a floor no way leaves, with no way out of it found, isn't on it. It's the terrain under a
-- city's streets showing through a gap, or a scrap of a shop the nodes cut off. The game tells no height,
-- so the floor they're likely on is picked from those a few yards round them that lead somewhere. What
-- stands round them says how high (Tier.guess). In a city you're inside of, it's the halls. Otherwise the
-- height of the floor they were taken for, then the nearest. Returns its tier's key, or nil.
Tier.RESEAT = 3                -- cells round the spot looked in, each way (some 12 yards)
Tier.RESEAT_PULL = 2           -- yards along the ground one yard of height off the guess weighs
Tier.RESEAT_WEAK = 0.25        -- ... off the height they were taken for, where nothing is guessed
Tier.RESEAT_HALLS = 40         -- yards a floor that isn't the halls weighs, in a city you're inside of
Tier.reseated = {}
function Tier.Reseat(world, data, north, west)
	local last = Tier.reseated
	if last.world == world and last.north == north and last.west == west and last.data == data then return last.key end
	local ground = GroundOf(world, data)
	if not ground then return nil end
	local guess = Tier.guess and Tier.guess(world, north, west)
	local inside = Tier.Inside()
	local taken = not guess and rider.world == world and rider.floor and FloorHeight(data, ground, rider.floor)
	local row, col = CellAt(data, north, west)
	local best, onto
	for r = row - Tier.RESEAT, row + Tier.RESEAT do
		for c = col - Tier.RESEAT, col + Tier.RESEAT do
			local tile, at = CellIn(ground, r, c)
			local count = Floors(tile, at)
			if count > 0 then
				local nodeRow, nodeCol = floor(r / 8), floor(c / 8)
				local n, text, spot = Tier.Of(data, nodeRow, nodeCol)
				local cellNorth, cellWest = CellPlace(data, r, c)
				local far = sqrt((cellNorth - north) ^ 2 + (cellWest - west) ^ 2)
				for k = 0, count - 1 do
					local _, swum, _, look, _, _, _, steep = Floor(tile, at, k)
					local id = k * FSTRIDE + r * CSTRIDE + c
					local key = (n > 1 and Tier.OfFloor(data, ground, nodeRow, nodeCol, n, text, spot, id) or 0) * Tier.SPAN
						+ nodeRow * STRIDE + nodeCol
					local up = not swum and not steep and n > 0 and select(3, What(data, key)) and FloorHeight(data, ground, id)
					if up then
						local weight = far + (guess and math.abs(up - guess) * Tier.RESEAT_PULL or 0)
							+ (taken and math.abs(up - taken) * Tier.RESEAT_WEAK or 0)
							+ (inside and look ~= T.UNDER and Tier.RESEAT_HALLS or 0)
						if not best or weight < best then best, onto = weight, key end
					end
				end
			end
		end
	end
	last.world, last.north, last.west, last.data, last.key = world, north, west, data, onto
	return onto
end

-- A way asked from someone on a floor that leads nowhere: as from the floor they're likely on (Tier.Reseat).
-- Not again from that one (key: it was a floor already). Not where you stand on a floor that is surely yours:
-- you picked it, or a creature by you stands on it. Then you're shut in, and there is no way: moved up onto the
-- mountain over the tunnel, the line ran through its wall. (Not "walked": a first look at a spot of one floor is
-- that too, a scrap of a Stormwind shop no way leaves. Nor "kept": back to life in the pass, that was the mountain.)
Tier.SURE = { seen = true }
function Tier.Stranded(search, north, west, wait, key)
	if key or not search.world then return nil end
	local rider = Tier.rider
	if rider.floor and rider.world == search.world and rider.north
		and (north - rider.north) ^ 2 + (west - rider.west) ^ 2 <= Tier.LED * Tier.LED
		and (Tier.pick ~= nil or Tier.SURE[rider.how]) then
		return nil
	end
	local onto = Tier.Reseat(search.world, search.data, north, west)
	if not onto then return nil end
	return Answer(search, north, west, wait, onto)
end

-- The gate lever your way out goes by: a gate shut to you that its lever opens, where the walk from you is the
-- walk to the gate and on from its far side, and you are on the lever's side of it. { north, west (the lever's),
-- yards (to it), pull (near enough to pull it), wrong (you stand by another gate's lever, one your way doesn't go
-- through) }, a table used again; nil where no way goes by a lever, or none is known yet. The way goes through by
-- it (Lifts); you open it by pulling it.
Tier.LEVER_NEAR = 30           -- yards from a lever within which you're told to pull it
Tier.LEVER_LOOK = 600          -- yards from a lever within which a way is looked at for it
Tier.LEVER_SLACK = 20          -- seconds the walk to the gate may take over a straight walk to it
Tier.lever, Tier.leverFeet = {}, {}
function T.Lever(world, north, west, toNorth, toWest)
	local doors = T.data.doors and T.data.doors[world]
	local total, on, wrong
	for index = 1, doors and #doors - Tier.DOOR + 1 or 0, Tier.DOOR do
		local side = doors[index + 9]
		if side > 0 and not Tier.Opens(doors[index + 7], doors[index + 8]) then
			local ln, lw = doors[index + 10], doors[index + 11]
			local yards = sqrt((ln - north) ^ 2 + (lw - west) ^ 2)
			-- (On the lever's side: the walk to that side of the gate is about a straight one. Through the gate, its
			-- lever is behind you, and the gate shut that way.)
			local near = side == 1 and index or index + 3
			local inside = false
			if yards <= Tier.LEVER_LOOK then
				local to = T.Ask(world, north, west, doors[near], doors[near + 1])
				inside = to ~= nil and to <= yards / WALK * 1.5 + Tier.LEVER_SLACK
			end
			if inside then
				if not total then
					-- (A place nobody walks up to, a ledge: to its foot, as the route goes. Kept by place.)
					local key = world .. ":" .. toNorth .. ":" .. toWest
					local foot = Tier.leverFeet[key]
					if foot == nil then
						local sealed, footNorth, footWest = T.Sealed(world, north, west, toNorth, toWest)
						if sealed ~= nil then
							foot = sealed and footNorth and { footNorth, footWest } or false
							Tier.leverFeet[key] = foot
						end
					end
					if foot then toNorth, toWest = foot[1], foot[2] end
					total = T.Ask(world, north, west, toNorth, toWest)
					if not total then return nil end
				end
				-- (On the way: from its far side it is the rest of the walk, and the walk to it is about straight.)
				local far = side == 1 and index + 3 or index
				local beyond = T.Ask(world, doors[far], doors[far + 1], toNorth, toWest, nil, nil, nil, doors[far + 2])
				if beyond and beyond < total and total - beyond <= yards / WALK + doors[index + 6] + Tier.LEVER + Tier.LEVER_SLACK then
					if not on or yards < on.yards then on = { north = ln, west = lw, yards = yards } end
				elseif yards <= Tier.LEVER_NEAR then
					wrong = true
				end
			end
		end
	end
	if not on then return nil end
	local out = Tier.lever
	out.north, out.west, out.yards, out.pull, out.wrong = on.north, on.west, on.yards, on.yards <= Tier.LEVER_NEAR, wrong == true
	return out
end

-- No path found: the best guess at why, for the guide to say, from where you stand (north, west) to a place.
-- { shut = true } where you stand surely on a floor nothing leads out of on foot (a ledge you fell to, a room
-- whose door locks behind you). door: the locked door you can't open nearest you when shut, else nearest the
-- place, within Tier.DOOR_NEAR yards: { key, pick, lever (a lever opens it from one side) }. nil while it is
-- still looked into, and where no ground is known.
Tier.DOOR_NEAR = 300
function T.NoWay(world, north, west, toNorth, toWest)
	local data = T.data.nodes[world]
	if not data or not T.Has(world) then return nil end
	local shut = Tier.Shut(world, data, north, west)
	if shut == "working" then return nil end
	local why = { shut = shut or nil }
	local doors = T.data.doors and T.data.doors[world]
	local nearN, nearW = north, west
	if not shut then nearN, nearW = toNorth, toWest end
	local least = Tier.DOOR_NEAR * Tier.DOOR_NEAR
	for index = 1, doors and #doors - Tier.DOOR + 1 or 0, Tier.DOOR do
		if not Tier.Opens(doors[index + 7], doors[index + 8]) then
			for _, at in ipairs({ index, index + 3 }) do
				local far = (doors[at] - nearN) ^ 2 + (doors[at + 1] - nearW) ^ 2
				if far < least then
					least = far
					why.door = { key = doors[index + 7], pick = doors[index + 8], lever = doors[index + 9] > 0 }
				end
			end
		end
	end
	return why
end

-- Whether you stand surely on a floor of a pocket nothing leads out of on foot: true, false, or "working".
-- Surely: picked, or a creature by you stands on it (Tier.SURE), where you were last seen.
function Tier.Shut(world, data, north, west)
	local rider = Tier.rider
	if not rider.floor or rider.world ~= world or not rider.north
		or (north - rider.north) ^ 2 + (west - rider.west) ^ 2 > Tier.LED * Tier.LED
		or not (Tier.pick ~= nil or Tier.SURE[rider.how]) then
		return false
	end
	local ground = GroundOf(world, data)
	local row, col = Stand(data, north, west)
	if not ground or not row then return false end
	local key = Tier.At(data, ground, row, col, north, west)
	if select(3, What(data, key)) or (data.liftOut and data.liftOut[key]) then return false end
	local out = Pocket.Exit(data, ground, world, north, west, row, col)
	if out == "working" then return "working" end
	return out == nil
end

-- The level a floor is on (T.GROUND, T.UNDER, T.ABOVE).
function Tier.LookOf(ground, id)
	local cell = id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	return (select(4, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE))))
end

-- True when the game's map for the player is one you can only be inside of (T.data.inside: Ironforge, the
-- Undercity). No terrain belongs to those maps. So you're in the halls, not on the mountain or the ruins
-- above. "Out of doors" doesn't help here. The game lets you ride in Ironforge.
function Tier.Inside()
	local inside = T.data.inside
	if not inside then return false end
	local map = C_Map.GetBestMapForUnit("player")
	if map == nil or (issecretvalue and issecretvalue(map)) then return false end
	return inside[map] == true
end

-- The floors under ground at a place, into into[1 ...]. The spot's own come first. If it has none, its
-- cell's do. That happens beside a wall or a counter. Returns how many.
function Tier.Halls(data, ground, north, west, into)
	local count, kept = FloorsAt(data, ground, north, west, into), 0
	for index = 1, count do
		local id = into[index]
		if Tier.LookOf(ground, id) == T.UNDER then
			kept = kept + 1
			into[index], into[kept] = into[kept], id
		end
	end
	if kept > 0 then return kept end
	local row, col = CellAt(data, north, west)
	for k = 0, Floors(CellIn(ground, row, col)) - 1 do
		local id = k * FSTRIDE + row * CSTRIDE + col
		if Tier.LookOf(ground, id) == T.UNDER then
			kept = kept + 1
			into[kept] = id
		end
	end
	return kept
end

-- The height to land at off a flight. It is the flight master's, if one is known within LAND_NEAR yards
-- (Journey.lua's stops). A flight lands beside its master. That is a tower's top in most cities. In
-- Ironforge it is the hall under the mountain. true if no master is known that near.
Tier.LAND_NEAR = 60
function Tier.LandedAt(world, north, west)
	local best, least = true, Tier.LAND_NEAR * Tier.LAND_NEAR
	for _, stop in ipairs(T.Stops and T.Stops() or Tier.empty) do
		if stop.by == "flight" and stop.world == world and stop.up then
			local far = (stop.north - north) ^ 2 + (stop.west - west) ^ 2
			if far <= least then best, least = stop.up, far end
		end
	end
	return best
end

-- Shy.Way.SetGuess(fn): fn(world, north, west) -> a height someone may stand at there, or nil. Asked when
-- the floor someone is on isn't known and several are there (T.Saw).
function T.SetGuess(fn)
	Tier.guess = fn
end

-- The game's word on the floors at a place (ids[1 .. count]): indoors, the ones under ground; out of doors,
-- the others. Those first in ids. Returns how many, and whether the word said anything. It says nothing
-- where every floor agrees with it, or out of doors over a hall Tier.PEAK yards or more under: the game
-- calls a city inside a mountain out of doors. A hill over a mine is no such height, and stays the hill.
function Tier.Heard(data, ground, ids, count)
	local indoors = IsIndoors()
	local kept = Tier.Indoors(ground, ids, count, indoors)
	if kept == count then return count, false end
	if not indoors then
		for index = kept + 1, count do
			local under = FloorHeight(data, ground, ids[index])
			for top = 1, kept do
				local high = FloorHeight(data, ground, ids[top])
				if high and under and high - under >= Tier.PEAK then return count, false end
			end
		end
	end
	return kept, true
end

-- Onto the floor of that level among ids[1 .. count], the one nearest `height` (else the height of the floor
-- they were on). Returns it, or nil where there is none of that level.
function Tier.Seat(data, ground, ids, count, look, height)
	local from = height or (rider.floor and FloorHeight(data, ground, rider.floor))
	local best, least
	for index = 1, count do
		local id = ids[index]
		if Tier.LookOf(ground, id) == look then
			local high = FloorHeight(data, ground, id)
			local off = (from and high) and math.abs(high - from) or 0
			if not least or off < least then best, least = id, off end
		end
	end
	if best then rider.floor, rider.choices = best, nil end
	return best
end

-- How sure the floor someone is on is (rider.how), and what put them there:
--   "walked"  walked onto it from a place with one floor, or a height told
--   "flight"  landed by the flight master
--   "seen"    a creature near them stands on it (T.Sighted; rider.by: its name)
--   "game"    the game's indoors or out picked it from the floors there (Tier.Heard)
--   "guess"   nothing above: what most things round them stand at, or the quickest
--   "kept"    the floor they were on as they died or left, back at the same spot (Tier.Unkeep)
-- Walking on keeps it. Walking through a wall of it (no step leads on) puts it in doubt again.
-- Over a guess or a kept floor the game's word wins once it holds Tier.DOUBT looks in a row; over anything surer it
-- doesn't: some caves the game calls out of doors. A creature's word wins over all but yours (T.Pick).
Tier.DOUBT = 4                 -- looks (seconds) the game's word has to hold to put a guess right
Tier.SIGHT_NEAR = 45           -- yards: a creature's word counts this near where it was seen
Tier.floorsHere = {}
Tier.sight = {}                -- the last creature's word: world, north, west, look, up, name, used

-- After each look: which levels are at the spot, then your word, a creature's, the game's (Tier.Heard).
function Tier.SettleFloor(world, north, west, data, ground)
	local here = Tier.floorsHere
	local count = FloorsAt(data, ground, north, west, here)
	local onGround, under, above = false, false, false
	for index = 1, count do
		local look = Tier.LookOf(ground, here[index])
		onGround, under, above = onGround or look == T.GROUND, under or look == T.UNDER, above or look == T.ABOVE
	end
	rider.hasGround, rider.hasUnder, rider.hasAbove = onGround, under, above
	rider.many = (onGround and 1 or 0) + (under and 1 or 0) + (above and 1 or 0) > 1
	if not rider.many then
		-- (Out of the overlap: one floor, no question. What you picked was for back there.)
		Tier.pick, rider.doubt = nil, 0
		if rider.floor and count > 0 then rider.how, rider.by = "walked", nil end
		return
	end
	local pick = Tier.pick
	if pick ~= nil then
		if not rider.floor or Tier.LookOf(ground, rider.floor) ~= pick then Tier.Seat(data, ground, here, count, pick) end
		rider.doubt = 0
		return
	end
	local sight = Tier.sight
	if sight.used == false then
		sight.used = true
		if sight.world == world and (sight.north - north) ^ 2 + (sight.west - west) ^ 2 <= Tier.SIGHT_NEAR * Tier.SIGHT_NEAR
			and (rider.floor and Tier.LookOf(ground, rider.floor) == sight.look or Tier.Seat(data, ground, here, count, sight.look, sight.up)) then
			rider.how, rider.by, rider.choices, rider.doubt = "seen", sight.name, nil, 0
			return
		end
	end
	-- (A guess, or a floor kept from before you died or left: the game's word, heard a while, puts it right.)
	if (rider.how ~= "guess" and rider.how ~= "kept") or not rider.floor or Tier.Inside() then
		rider.doubt = 0
		return
	end
	local kept, heard = Tier.Heard(data, ground, here, count)
	local agrees = false
	for index = 1, kept do agrees = agrees or here[index] == rider.floor end
	if not heard or agrees then
		rider.doubt = 0
		return
	end
	rider.doubt = (rider.doubt or 0) + 1
	if rider.doubt < Tier.DOUBT then return end
	rider.doubt = 0
	if Tier.Seat(data, ground, here, kept, Tier.LookOf(ground, here[1])) then rider.how = "game" end
end

-- Where someone is now (world, north, west) at a time (seconds): a lift is noticed here. up: the height they
-- stand at, where it is known (the game tells none: a test's walker does). SHY_TERRAIN "floor" when the
-- level they are taken to be on changes, or how sure that is.
function T.Saw(world, north, west, now, up)
	local look = rider.floor and rider.ground and Tier.LookOf(rider.ground, rider.floor)
	local how, many = rider.how, rider.many
	local data = Tier.Follow(world, north, west, now, up)
	if data and rider.ground then Tier.SettleFloor(world, north, west, data, rider.ground) else rider.many = false end
	local after = rider.floor and rider.ground and Tier.LookOf(rider.ground, rider.floor)
	if after ~= look or rider.how ~= how or rider.many ~= many then Tier.News("floor", world) end
end

function Tier.Follow(world, north, west, now, up)
	local data = T.data.nodes[world]
	local ground = GroundOf(world, data)
	if not ground then
		rider.floor = nil
		return
	end
	local count = FloorsAt(data, ground, north, west, seen)
	if count == 0 then return end
	-- (Somewhere else all at once, quicker than anyone goes: a hearthstone, a portal. The floor they stood on
	-- says nothing of the one they are on now: as though first seen.)
	local last, gone = rider.seen, rider.north and sqrt((north - rider.north) ^ 2 + (west - rider.west) ^ 2) or 0
	rider.seen = now
	local jumped = last and now and gone > Tier.JUMP and gone > (now - last) * Tier.FASTEST
	local fresh = rider.world ~= world or rider.ground ~= ground or jumped
	-- The game's map says you're inside a city under the ground. Only its floors count. If you were taken
	-- for the mountain's top, look again.
	if not up and Tier.Inside() then
		local halls = Tier.Halls(data, ground, north, west, seen)
		if halls > 0 then
			count = halls
			if rider.floor and Tier.LookOf(ground, rider.floor) ~= T.UNDER then rider.floor = nil end
		else
			count = FloorsAt(data, ground, north, west, seen)
		end
	end
	if fresh or not rider.floor or up then
		-- First seen, or not yet known on which floor: where there is one, that; at a height told, the floor
		-- nearest it; off a flight, the top floor where it landed; once a way has been found from here, the floor
		-- it began on (Standing). Else of those indoors or not, as the game says they are (Tier.Indoors), the one;
		-- of several, it isn't known (nil, rider.choices): a way asked from here begins on whichever of them is
		-- the quickest (Answer), and that is the one.
		local first, best
		local how = "walked"
		if up then
			-- (Of the floors at the spot itself, else of its cell's: a floor whose part of the cell isn't the spot.)
			for index = 1, count do
				local height = FloorHeight(data, ground, seen[index])
				if height and math.abs(height - up) <= Tier.UP_NEAR and (not best or math.abs(height - up) < best) then
					best, first = math.abs(height - up), seen[index]
				end
			end
			local cellRow, cellCol = CellAt(data, north, west)
			for k = 0, first and -1 or Floors(CellIn(ground, cellRow, cellCol)) - 1 do
				local id = k * FSTRIDE + cellRow * CSTRIDE + cellCol
				local height = FloorHeight(data, ground, id)
				if height and (not best or math.abs(height - up) < best) then best, first = math.abs(height - up), id end
			end
		elseif count == 1 then
			first = seen[1]
		end
		-- (Back where you died or left: the floor you were on then. Let go at the first look, used or not.)
		if not up then
			local kept, keptHow = Tier.Unkeep(data, ground, world, north, west, seen, count)
			if kept and not first then
				-- (Where the game's word names one floor, that one: what was kept may have been wrong.)
				local named, heard = Tier.Heard(data, ground, seen, count)
				if heard and named == 1 and seen[1] ~= kept then
					first, how = seen[1], "game"
				else
					first, how = kept, keptHow
				end
			end
		end
		if first or up then
			-- (Known above.)
		elseif Tier.landed then
			-- Nearest the flight master's height (Tier.LandedAt). The topmost if none is known.
			local at = type(Tier.landed) == "number" and Tier.landed
			for index = 1, count do
				local height = FloorHeight(data, ground, seen[index])
				local rank = height and (at and -math.abs(height - at) or height)
				if rank and (not best or rank > best) then best, first = rank, seen[index] end
			end
			how = "flight"
		elseif not fresh and stood[ground] then
			local reach = NearFloors(ground, stood[ground], NEAR_STEPS, false, seen, count)
			for index = 1, count do
				if not first and reach[seen[index]] then first = seen[index] end
			end
			how = rider.how or "guess"
		end
		-- (Still not known, of several: the game's word first, indoors or out (Tier.Heard). It's about you.
		-- Where it leaves more than one, the height most of what stands round them is at (T.SetGuess) picks
		-- among those. That's about the place: a cave full of wendigos says nothing of the hill over it.)
		local choices = nil
		if not first then
			local kept, heard = Tier.Heard(data, ground, seen, count)
			how = heard and "game" or "guess"
			if kept == 1 then
				first = seen[1]
			else
				local guess = not up and Tier.guess and Tier.guess(world, north, west) or nil
				if guess then
					best = nil
					for index = 1, kept do
						local height = FloorHeight(data, ground, seen[index])
						if height and (not best or math.abs(height - guess) < best) then best, first = math.abs(height - guess), seen[index] end
					end
				end
				if not first then
					choices = {}
					for index = 1, kept do choices[seen[index]] = true end
				end
			end
		end
		rider.world, rider.ground, rider.floor, rider.north, rider.west, rider.since, rider.choices = world, ground, first, north, west, now, choices
		rider.how, rider.by, rider.doubt = how, nil, 0
		return data
	end
	if (north - rider.north) ^ 2 + (west - rider.west) ^ 2 <= Ridden.STILL * Ridden.STILL then return data end
	-- The floor they are on now: one a few steps walked lead to from the one they stood on, the fewest (of a
	-- ramp's turns over each other, the one they walk up, not the turn under it a step off its edge falls to),
	-- of any floor of the cell they are in (someone on a bridge a yard off its edge's quarter-cells is on the
	-- bridge, not in the river under it), one of the spot's own before another as near. Else one a few steps
	-- lead to, a fall off an edge too (they jumped down), of the spot's own.
	-- (Of those, one the way they are led along goes by first, Tier.led, and not one it went by well before the
	-- floor they were on (Tier.BACK turns): off a ramp's side the floor beside it is as few steps away as the
	-- ramp on, and a way winding up goes by the turn under it too.)
	-- (The floors weighed: the spot's own, then its cell's. The look round stops once it has come to them all.)
	local onto, least
	local cellRow, cellCol = CellAt(data, north, west)
	local wanted, n = Tier.wanted, count
	for index = 1, count do wanted[index] = seen[index] end
	for k = 0, Floors(CellIn(ground, cellRow, cellCol)) - 1 do
		n = n + 1
		wanted[n] = k * FSTRIDE + cellRow * CSTRIDE + cellCol
	end
	local reach = NearFloors(ground, rider.floor, NEAR_STEPS, true, wanted, n)
	local led = Tier.led or Tier.empty
	local turn = led[rider.floor]
	for pass = 1, 2 do
		for index = 1, n do
			local id = wanted[index]
			local steps = reach[id]
			if steps and (pass == 2 or (led[id] and (not turn or led[id] >= turn - Tier.BACK))) and (not least or steps < least) then
				onto, least = id, steps
			end
		end
		if onto then break end
	end
	if not onto then
		reach = NearFloors(ground, rider.floor, NEAR_STEPS, false, seen, count)
		for index = 1, count do
			local steps = reach[seen[index]]
			if steps and (not least or steps < least) then onto, least = seen[index], steps end
		end
	end
	if not onto then
		-- None a few steps lead to. Off a lift (they stood waiting, and one is well above): the highest.
		-- Else the one nearest the height they were at: someone walking under Ironforge's mountain is
		-- still in its halls, not on the peak over them.
		local high, highest, near, nearest
		local low = FloorHeight(data, ground, rider.floor)
		for index = 1, count do
			local up = FloorHeight(data, ground, seen[index])
			if up then
				if not high or up > high then high, highest = up, seen[index] end
				if low and (not near or math.abs(up - low) < near) then near, nearest = math.abs(up - low), seen[index] end
			end
		end
		if high and low and high - low >= Ridden.RISE and now - rider.since >= Ridden.STILL_FOR
			and (north - rider.north) ^ 2 + (west - rider.west) ^ 2 <= Ridden.OFF * Ridden.OFF
			and T.Rode(world, rider.north, rider.west, north, west, now - rider.since) then
			onto = highest
		else
			-- Through a wall of the floor they were taken for: it's in doubt now. The game's word picks
			-- among the floors here first (Tier.Heard), then the one nearest the height they were at.
			local kept, heard = Tier.Heard(data, ground, seen, count)
			near, nearest = nil, nil
			for index = 1, kept do
				local up = FloorHeight(data, ground, seen[index])
				if up and low and (not near or math.abs(up - low) < near) then near, nearest = math.abs(up - low), seen[index] end
			end
			onto = nearest or (kept < count and seen[1]) or highest
			rider.how, rider.by, rider.doubt = heard and "game" or "guess", nil, 0
		end
	end
	rider.floor, rider.north, rider.west, rider.since = onto or seen[1], north, west, now
	return data
end

function T.Up(world)
	if rider.world ~= world or not rider.floor then return nil end
	return FloorHeight(T.data.nodes[world], rider.ground, rider.floor)
end

-- Where floors stand over each other where you are: the level you're taken to be on (nil: not known yet),
-- how sure that is (rider.how, or "yours" while you picked it), what said so (a creature's name, for "seen"),
-- then true for each level there is (ground, under, above). Nothing where there is one level.
function T.Floor()
	if not rider.many or not rider.ground then return nil end
	local look = rider.floor and Tier.LookOf(rider.ground, rider.floor)
	return look, Tier.pick ~= nil and "yours" or rider.how or "guess", rider.by, rider.hasGround, rider.hasUnder, rider.hasAbove
end

-- The level of the floor you're on (T.GROUND, T.UNDER, T.ABOVE), wherever you are, and how sure that is
-- (as T.Floor); nil while it isn't known. (Cheap: asked by the maps whenever they lay what they show.)
function T.Level()
	if not rider.floor or not rider.ground then return nil end
	return Tier.LookOf(rider.ground, rider.floor), Tier.pick ~= nil and "yours" or rider.how or "guess"
end

-- True where you stand has floors on more than one level. (Cheap: asked on every creature you point at.)
function T.Many()
	return rider.many == true
end

-- You say which level you're on (T.GROUND, T.UNDER, T.ABOVE), kept while floors stand over each other where
-- you walk; nil: let it be worked out again. Looked at at once.
function T.Pick(look)
	if Tier.pick == look then return end
	Tier.pick = look
	-- (Let go: picked again as on a first look, not from where your last way began, which was your pick.)
	if look == nil then
		rider.floor = nil
		if rider.ground then stood[rider.ground] = nil end
	end
	Tier.Again()
	Tier.News("floor")
end

-- A creature you pointed at or picked stands on that level (and that high, where known), here. A word the
-- same as the last one near the same place changes nothing.
function T.Sighted(world, north, west, look, up, name)
	local sight = Tier.sight
	if sight.used ~= nil and sight.world == world and sight.look == look and rider.how == "seen"
		and (sight.north - north) ^ 2 + (sight.west - west) ^ 2 <= Tier.SIGHT_NEAR * Tier.SIGHT_NEAR then
		return
	end
	sight.world, sight.north, sight.west, sight.look, sight.up, sight.name, sight.used = world, north, west, look, up, name, false
	Tier.Again()
end

-- The floor you were on, kept as you die and as you log out or reload (ShyWayDB.floors, by character: { world,
-- north, west, look, up, how, pick }). Nothing moves you meanwhile, or not far: you come back where you died, or
-- where you left. So the first look back within KEPT_NEAR yards of it takes that level again, nearest its height,
-- and what you picked. Used once, near there or not. (A reload in a tunnel stays in the tunnel.)
Tier.KEPT_NEAR = 40            -- yards: a body is taken back within some 40 of where it fell
local function Kept()
	local saved = T.Saved()
	if type(saved.floors) ~= "table" then saved.floors = {} end
	return saved.floors, UnitGUID("player") or "?"
end
function Tier.Keep()
	local data = rider.world and T.data.nodes[rider.world]
	if not (rider.floor and rider.ground and rider.many and data) then return end
	local floors, who = Kept()
	floors[who] = { world = rider.world, north = rider.north, west = rider.west, look = Tier.LookOf(rider.ground, rider.floor),
		up = FloorHeight(data, rider.ground, rider.floor), how = rider.how, pick = Tier.pick }
end
-- The floor kept for this spot among ids[1 .. count], and how it was known; nil where none is. Let go either way.
function Tier.Unkeep(data, ground, world, north, west, ids, count)
	local floors, who = Kept()
	local kept = floors[who]
	-- (Not while dead: a creature pointed at looks before you're back.)
	if not kept or UnitIsDeadOrGhost("player") then return nil end
	floors[who] = nil
	if kept.world ~= world or (kept.north - north) ^ 2 + (kept.west - west) ^ 2 > Tier.KEPT_NEAR * Tier.KEPT_NEAR then return nil end
	local best, least
	for index = 1, count do
		local id = ids[index]
		if Tier.LookOf(ground, id) == kept.look then
			local high = FloorHeight(data, ground, id)
			local off = (high and kept.up) and math.abs(high - kept.up) or 0
			if not least or off < least then best, least = id, off end
		end
	end
	if best and kept.pick ~= nil then Tier.pick = kept.pick end
	return best, kept.how == "guess" and "guess" or "kept"
end
local keeping = CreateFrame("Frame")
keeping:RegisterEvent("PLAYER_DEAD")
keeping:RegisterEvent("PLAYER_LOGOUT")
keeping:SetScript("OnEvent", function() Tier.Keep() end)

-- Looked at again where you were last seen (a second ago at the most): what you said, or a creature, shows at once.
function Tier.Again()
	if rider.world and rider.north then T.Saw(rider.world, rider.north, rider.west, GetTime()) end
end

-- Each world's ground ------------------------------------------------------------------------------
-- A world's ground is some megabytes: it ships in an addon of its own (ShyWay_Ground_<world>), loaded
-- when someone first comes into that world, so only what is walked on is held. Until it is, nothing is
-- known there (callers keep the straight line), and SHY_TERRAIN says when it is. It loads as the loading
-- screen comes down, once the world is the one you're in, never in the middle of the screen.
local GROUND_ADDON = "ShyWay_Ground_"
local function LoadGround()
	local world = select(8, GetInstanceInfo())
	if not world or T.data.nodes[world] then return end
	local name = GROUND_ADDON .. world
	if not C_AddOns.DoesAddOnExist(name) or C_AddOns.IsAddOnLoaded(name) then return end
	if C_AddOns.LoadAddOn(name) and T.data.nodes[world] then
		if Shy.Memory then Shy.Memory.Keeps(("ground: world %d"):format(world), T.data.nodes[world]) end
		Tier.News("ground", world)
	end
end
-- Shy.Way.Grounds() -> true where some world's ground is installed (Shy Ground, a download of its own).
-- Without it no way follows the land, and the roads are no choice.
function T.Grounds()
	if Tier.grounds == nil then
		Tier.grounds = false
		for i = 1, C_AddOns.GetNumAddOns() do
			local name = C_AddOns.GetAddOnInfo(i)
			if name and name:find("^" .. GROUND_ADDON) then
				Tier.grounds = true
				break
			end
		end
	end
	return Tier.grounds
end
local arrivals = CreateFrame("Frame")
arrivals:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(arrivals)
arrivals:SetScript("OnEvent", function() Shy.AfterLoading(LoadGround) end)

-- What the player can do now to come down a cliff or cross water (Slowed falls, above): worked out again
-- whenever a spell, a reagent or a cooldown may have changed, and SHY_TERRAIN sent when the ways change.
-- (A ghost runs over water as on land, with no spell: Tier.dead. And keeps to no road: nothing attacks it.)
local function Moves()
	Tier.wake = nil
	local deep, by, glide, glider = FallDeep()
	-- (A spell kept back by its cooldown: looked at again as it ends, once.)
	local wake = Tier.wake
	if wake and wake ~= Tier.woken and wake > GetTime() then
		Tier.woken = wake
		C_Timer.After(wake - GetTime() + 0.05, Moves)
	end
	local water, on = WaterWalk()
	local dead = UnitIsDeadOrGhost("player") == true
	if dead then water, on = true, nil end
	fallSpell, glideSpell, waterSpell = by, glider, on
	if deep ~= fallDeep or glide ~= glideDeep or water ~= waterOn or dead ~= (Tier.dead == true) then
		fallDeep, glideDeep, waterOn, Tier.dead = deep, glide, water, dead
		Tier.News("moves")
	end
end
local moves = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP",
	"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
	moves:RegisterEvent(event)
end
Shy.Entered(moves)
-- (A cooldown the game says is another spell's changes nothing here: in a fight that is every cast. It names
-- none, or a secret one, when it may be any. The spells with a cooldown of their own: Tier.Cooled.)
function Tier.Cooled(spell)
	local falls = T.data.falls
	if Tier.cooledFor ~= falls then
		Tier.cooledFor, Tier.cooled = falls, {}
		for _, list in ipairs({ falls.spells or {}, falls.water or {} }) do
			for _, each in ipairs(list) do
				if (each[5] or 0) > 0 then Tier.cooled[each[1]] = true end
			end
		end
	end
	return Tier.cooled[spell] == true
end
local movesSoon
moves:SetScript("OnEvent", function(_, event, spell, base)
	if event == "BAG_UPDATE_DELAYED" then
		-- A loot. Whether a reagent came or went can wait a frame, off the loot itself.
		if movesSoon then return end
		movesSoon = true
		C_Timer.After(0, function()
			movesSoon = nil
			Moves()
			if Tier.Doorways() then Tier.News("moves") end
		end)
		return
	end
	if event == "SPELL_UPDATE_COOLDOWN" and spell ~= nil and not issecretvalue(spell) and not Tier.Cooled(spell)
		and (base == nil or (not issecretvalue(base) and not Tier.Cooled(base))) then
		return
	end
	Moves()
	if (event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LEVEL_UP") and Tier.Doorways(true) then Tier.News("moves") end
end)
-- A fall or water spell learned (the spellbook, said by ShyCore only when it really changed).
Shy:On("SHY_SPELLS", function() Moves() end)
-- A key comes with a loot or a mail (above); Lockpicking with practice.
Tier.picks = CreateFrame("Frame")
Tier.picks:RegisterEvent("SKILL_LINES_CHANGED")
Tier.picks:SetScript("OnEvent", function()
	if Tier.Doorways(true) then Tier.News("moves") end
end)

-- Shy.Way.Moves() -> the yards a drop may be now (0: none) and the spell that slows the fall; whether
-- water is walked on and by which spell; the yards a steered glide may come down and its spell.
-- Shy.Way.SetFall(yards, glideYards), Shy.Way.SetWater(on): say so instead (nil: as the spells say).
function T.Moves() return fallDeep, fallSpell, waterOn, waterSpell, glideDeep, glideSpell end
function T.SetFall(yards, glide)
	fallSet, glideSet = yards, glide
	Moves()
end
function T.SetWater(on)
	waterSet = on
	Moves()
end

-- Shy.Way.Paths() -> how this character's ways keep to the roads (Roads, above): "high" (as it comes: where
-- what lives off them is too high for the character, the shortest elsewhere), "auto" (where it is 5 levels under
-- theirs or higher), "always" or "never" (the shortest everywhere). Shy.Way.SetPaths(mode): so (ShyWayDB.roads, by
-- character; nothing kept for as it comes). Shy.Way.Roads() -> false where they don't now, else "high", "auto"
-- or "always". SHY_TERRAIN when it changes, and at a level gained while it goes by their level. Setup puts it
-- back to as it comes.
-- T.PATHS: the choices, as Settings and the minimap's foot offer them, from the boldest to the most careful.
-- sub: what each does, under its name. The two by danger name the level it starts at, yours as the list opens.
function Tier.Past(mode)
	local from = Tier.Danger(mode)
	return from > 1 and ("Roads past level %d+ mobs"):format(from) or "Roads past every mob"
end
T.PATHS = {
	{ value = "never", text = "Shortest way", sub = "Straight there, roads or not" },
	{ value = "high", text = "Avoid tough mobs", sub = function() return Tier.Past("high") end },
	{ value = "auto", text = "Avoid most mobs", sub = function() return Tier.Past("auto") end },
	{ value = "always", text = "Always roads", sub = "Roads until you're close" },
}
local MODES = {}
for _, path in ipairs(T.PATHS) do MODES[path.value] = true end
function T.Paths()
	local kept, guid = T.Saved().roads, UnitGUID("player")
	local mode = type(kept) == "table" and guid ~= nil and kept[guid] or nil
	if mode == true then return "always" end
	return MODES[mode] and mode or "high"
end
function T.SetPaths(mode)
	if not MODES[mode] then mode = "high" end
	if mode == T.Paths() then return end
	local saved, guid = T.Saved(), UnitGUID("player")
	if not guid then return end
	if type(saved.roads) ~= "table" then saved.roads = {} end
	saved.roads[guid] = mode ~= "high" and mode or nil
	Tier.News("roads")
end
-- (A step of setup with no page of its own: run, the character is led as it comes.)
if Shy.Setup then
	Shy.Setup.Step({ id = "paths", order = 90, title = "Paths", Run = function() T.SetPaths("high") end })
end
function T.Roads()
	return (Tier.Kept())
end
Tier.levelled = CreateFrame("Frame")
Tier.levelled:RegisterEvent("PLAYER_LEVEL_UP")
Tier.levelled:SetScript("OnEvent", function()
	-- (A moment on: the level the game says is the new one by then. Danger counts by it in every mode.)
	C_Timer.After(1, function() Tier.News("roads") end)
end)

-- Every second while you move: where the player is, unless on a flight or dead. (A lift and a boat carry someone
-- standing still: ShyCore's motion sees that too.) Once more as you stop, and as a world's ground comes in. No
-- ticker while you stand, while no world's ground is held, or while ShyWay is off.
Tier.Look = Shy.Clocked("ground: which floor you stand on", function()
	if T.asleep or next(T.data.floors) == nil then return end
	local now = GetTime()
	Tier.lookedAt = now
	if UnitOnTaxi("player") or UnitIsDeadOrGhost("player") then
		if not UnitOnTaxi("player") and rider.floor then Tier.Keep() end
		rider.floor = nil
		Tier.flying = UnitOnTaxi("player") or nil
		return
	end
	-- Off a flight you stand where the flight master does, until a way begins from there (Standing).
	local landed = Tier.flying
	Tier.flying = nil
	local world, north, west = Shy.Here(true)
	if landed then Tier.landed = world and Tier.LandedAt(world, north, west) or true end
	if world then T.Saw(world, north, west, now) end
	if Shy.Moving and not Shy.Moving() then
		Tier.stillLooks = Tier.stillLooks + 1
		Tier.Watch()
	end
end)
Tier.LOOK = 1                  -- seconds between looks while you move
-- (A look just taken, as you stopped or the ground came in: the ticker's waits its second.)
function Tier.Looking()
	if GetTime() - (Tier.lookedAt or -math.huge) >= Tier.LOOK * 0.95 then Tier.Look() end
end
-- The ticker on while there is something to look at, off while there isn't.
-- (On a flight there is no floor to stand on: it rests from take-off to landing, SHY_FLIGHT.)
-- (Standing still on a floor that is a guess where floors stand over each other, a few looks more: the game's
-- word puts it right only once it holds Tier.DOUBT looks. Back to life in a tunnel, nobody walked.)
Tier.stillLooks = 0
function Tier.Watch()
	local moving = not Shy.Moving or Shy.Moving()
	if moving then Tier.stillLooks = 0 end
	local doubting = rider.many and (rider.how == "guess" or rider.how == "kept") and Tier.stillLooks <= Tier.DOUBT
	local want = (moving or doubting) and not T.asleep and next(T.data.floors) ~= nil and not UnitOnTaxi("player")
	if want and not Tier.looking then
		Tier.looking = C_Timer.NewTicker(Tier.LOOK, Tier.Looking)
	elseif not want and Tier.looking then
		Tier.looking:Cancel()
		Tier.looking = nil
	end
end
Shy:On("SHY_MOVING", function(moving)
	-- (Stopped: where you came to stand.)
	if not moving then Tier.Look() end
	Tier.Watch()
end)
-- (ShyWay turned off or on, a world's ground come in. The floor you're on in doubt, or no more.)
Shy:On("SHY_TERRAIN", function(why)
	if why == "ground" then Tier.Look() end
	if why == "ground" or why == "way" or why == "floor" then Tier.Watch() end
end)
-- (Back to life, or the game's indoors changed: where you stand, looked at again. A moment on: the game's
-- indoors is the new one by then.)
Tier.woke = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST", "ZONE_CHANGED_INDOORS" }) do Tier.woke:RegisterEvent(event) end
Tier.woke:SetScript("OnEvent", function()
	C_Timer.After(1, function()
		Tier.stillLooks = 0
		Tier.Look()
		Tier.Watch()
	end)
end)
-- (Taken off: in the air, and nothing more to look at. Landed: where you stand, and on as you move.)
Shy:On("SHY_FLIGHT", function()
	Tier.Look()
	Tier.Watch()
end)

-- A way over nodes as it is from where someone stands: its first point is the place of the node they
-- are in, which may be behind them. Where they are already nearer the second point than the first is,
-- the way begins at them instead (a copy: the way kept is the search's).
local function Ahead(way, north, west)
	if not way or way.n < 3 then return way end
	local dn, dw = way[4] - way[1], way[5] - way[2]
	if (north - way[4]) ^ 2 + (west - way[5]) ^ 2 >= dn * dn + dw * dw then return way end
	-- (The last one made from it, for the same place, is handed back: asked from there every frame.)
	local kept = way.ahead
	if kept and kept[1] == north and kept[2] == west then return kept end
	local copy = { seconds = way.seconds, goal = way.goal, cut = way.cut, close = way.close, yards = way.yards, n = way.n, look = {}, up = {},
		drop = way.drop, lift = way.lift, fall = way.fall, steer = way.steer, water = way.water, fine = way.fine }
	copy[1], copy[2], copy[3], copy.look[1], copy.up[1] = north, west, way[3], way.look[1], way.up[1]
	for point = 2, way.n do
		local spot = (point - 1) * 3
		copy[spot + 1], copy[spot + 2], copy[spot + 3] = way[spot + 1], way[spot + 2], way[spot + 3]
		copy.look[point], copy.up[point] = way.look[point], way.up[point]
	end
	way.ahead = copy
	return copy
end

-- The whole way for whoever is led along it: its beginning floor by floor, Bend.LEAD yards of it (or as far
-- as a beginning asked for went, where that was further); then on over nodes from the place it ends at. A
-- node's place may be on a ledge up a cliff it stands by, which the way over nodes goes by and nobody
-- standing at the foot should be led at. As NearWay: nil where nothing is found up close, and true while it
-- is worked out.
function Bend.Begun(search, node, north, west, level)
	-- (Where the floors give up short of that, Bend.NEAR yards of it from then on: the floors may not join
	-- where the way over nodes does, and the beginning, through a door, is still worth finding exactly.)
	local reach = search.leadNear and Bend.NEAR or max(search.nearReach or 0, Bend.LEAD)
	local near, working, gave = NearWay(search, node, north, west, reach, level)
	if gave and reach > Bend.NEAR then
		search.leadNear = true
		near, working = NearWay(search, node, north, west, Bend.NEAR, level)
	end
	if not near or not near.node then return near, working end
	return Pocket.Then(near, WayOf(search, near.node), near.seconds)
end

-- way; or, while it is being worked out from where it is asked, the way from where it was last known
-- (a step or two back) and "working"; or nil. split: the level the goal is gone into on, where its node
-- is on another (SearchFor).
function Pocket.AskWay(world, north, west, a, b, reach, level, lead, split, up)
	-- split is the level when the goal is gone into as a pocket; otherwise the level asked for.
	local asked = split or level
	Tier.refused = false
	local search = SearchFor(world, a, b, lead, asked, up)
	-- (Refused for want of room: no answer yet, asked again once there is. T.Ask.)
	if not search then return nil, Tier.refused and "working" or nil end
	-- The way someone is led along now, from a place a search worn out by everyone else's asking hasn't
	-- reached: that search is begun anew, so it is worked out rather than taken as too far.
	if lead and search.looked >= (search.lead and LONG or WORN) then
		local _, _, node = From(search.data, north, west, world)
		-- (Not where its whole reach was already too short, or near there: begun anew it would say the same.)
		local short = node and search.farFrom and search.farFrom[node]
		if node and not Known(search, node) and not (short and short >= LONG) and not Tier.Spent(search, node) then
			Drop(search)
			stats.restarted = stats.restarted + 1
			Tier.refused = false
			search = SearchFor(world, a, b, lead, asked, up)
			if not search then return nil, Tier.refused and "working" or nil end
		end
	end
	stats.asked = stats.asked + 1
	stats.by.ways = stats.by.ways + 1
	-- (The way being led along: served first of what is left to work out, T.Work. Where it was last steered for
	-- someone else it is steered anew, with the whole reach: what it gave up on as too far before is worked out now.)
	if lead then
		search.lead = true
		if search.reach ~= LONG then search.toKey = nil end
	end
	search.leading = lead and true or nil
	local quickest = search
	local seconds, state, node, out, _
	search, seconds, state, _, node, out = Tier.Guarded(search, north, west)
	quickest.leading = nil
	if seconds and reach then
		search.nearReach = reach
		local way, working = NearWay(search, node, north, west, reach, level)
		-- (Up close to a lift or a drop, and on over nodes from there: the ride or the fall is in sight.)
		if way and way.node and Pocket.Rides(search, way.node, true) then return Pocket.Then(way, WayOf(search, way.node, reach), way.seconds) end
		if way then return way end
		-- (While the way up close is worked out, the way over nodes, for whoever shows something meanwhile.)
		if working then return out and Pocket.Lead(out, WayOf(search, node, reach)) or Ahead(WayOf(search, node, reach), north, west), "working" end
	end
	-- The whole way someone is led along: its beginning floor by floor (Bend.Begun). (Not one asked over the
	-- nodes alone, lead "nodes": a line on a continent's map, where floor by floor shows nothing.)
	if seconds and lead == true and not reach and not out then
		local way, working = Bend.Begun(search, node, north, west, level)
		if way then return way end
		if working then return Ahead(WayOf(search, node), north, west), "working" end
		-- Nothing found floor by floor from here where the floors are known (just off a flight in a city,
		-- the search up close gave up): the way over nodes, which runs through whatever stands between,
		-- told as "rough". Whoever leads someone along it asks again from a little further on (Trail.lua).
		if GroundOf(world, search.data) then return Ahead(WayOf(search, node), north, west), "rough" end
	end
	-- (From a pocket: its way out, then the way over nodes from where that leads.)
	if seconds then return out and Pocket.Lead(out, WayOf(search, node, reach)) or Ahead(WayOf(search, node, reach), north, west) end
	-- No way over nodes to a place this near: floor by floor all the way, where the nodes miss one
	-- (a board up a cliff the nodes' links never climb). The way someone is led takes the same search
	-- when it was asked whole.
	local floorReach = reach or lead and Close.FLOOR_ONLY
	if state ~= "working" and floorReach and search.north and GroundOf(world, search.data)
		and (search.north - north) ^ 2 + (search.west - west) ^ 2 <= Close.FLOOR_ONLY * Close.FLOOR_ONLY then
		local way, working = NearWay(search, nil, north, west, floorReach, level)
		if way then return way end
		if working then return nil, "working" end
	end
	if state == "working" then
		local kept = reach and search.near or search.whole
		return kept and kept.way, state
	end
	-- (Not found within the search's reach, which everyone else's asking may have worn out: "far", so whoever
	-- asks can tell it from no way at all, and ask again as the way led along, which begins it anew.)
	return nil, state == "far" and "far" or nil
end

-- On the level asked for, into a cave under the hill the goal's node stands for; where there is no way in
-- on it, as the node has it. Worked out on the spot, as far as the frame's share reaches (T.AskWay asks it).
function Tier.AskWayNow(world, north, west, a, b, reach, level, lead, up)
	-- (On no floor that is known: not known. A level that the height asked for gainsays is the height's
	-- floor's: Tier.Asked.)
	if level == T.NOWHERE then return nil end
	if type(a) == "table" then up = nil else level = Tier.Asked(world, a, b, level, up) end
	local way, state
	local data = level and type(a) ~= "table" and T.data.nodes[world]
	if data and Pocket.Split(world, data, a, b, level) then
		way, state = Pocket.AskWay(world, north, west, a, b, reach, level, lead, level, up)
	end
	if not way and not state then way, state = Pocket.AskWay(world, north, west, a, b, reach, level, lead, nil, up) end
	return way, state
end

-- An ask of a way is a lookup or a queueing. What isn't known yet is worked out in the frame's share (T.Work, the
-- way led along first); meanwhile the asker has what was last known of it and "working", and is told (done) or
-- asks again. An answer stays until the ground has news. Kept: MOST asks, the oldest let go first.
-- Then true where the same goal was asked for already, from here or anywhere: its search is held.
Tier.asks = { MOST = 32, n = 0, queued = 0 }
function Tier.AskOf(world, north, west, a, b, reach, level, lead, up)
	local asks, oldest, held = Tier.asks, nil, false
	for index = 1, asks.n do
		local ask = asks[index]
		if ask.a == a and ask.b == b and ask.world == world and ask.reach == reach and ask.level == level and ask.lead == lead
			and ask.up == up then
			if ask.north == north and ask.west == west then return ask, true end
			held = true
		end
		if not ask.queued and (not oldest or ask.at < oldest.at) then oldest = ask end
	end
	local ask
	if asks.n < asks.MOST or not oldest then
		ask = {}
		asks.n = asks.n + 1
		asks[asks.n] = ask
	else
		ask = oldest
	end
	ask.world, ask.north, ask.west, ask.a, ask.b, ask.reach, ask.level, ask.lead, ask.up = world, north, west, a, b, reach, level, lead, up
	ask.way, ask.state, ask.answered, ask.queued, ask.tried, ask.at = nil, nil, nil, nil, nil, GetTime()
	ask.bends, ask.on, ask.onKey, ask.waitTask, ask.waitClose, ask.waitPocket, ask.waitRefused = nil, nil, nil, nil, nil, nil, nil
	return ask, held
end
-- Advance queued way asks whose underlying dependency is ready or unstarted.
function Tier.AsksWork(ms, spare, began, ranOther)
	local asks, served, now = Tier.asks, 0, GetTime()
	for pass = 1, 2 do
		for index = 1, asks.n do
			local ask = asks[index]
			if ask.queued and now - ask.at > T.STALE then
				ask.queued = nil
				asks.queued = asks.queued - 1
			end
			if ask.queued and not Tier.StillWaiting(ask, now) and (pass == 1) == (ask.lead == true) then
				if (served > 0 or ranOther) and debugprofilestop() - began >= (pass == 1 and ms or spare) then return end
				served = served + 1
				Tier.ClearWait()
				Tier.workTill = began + (pass == 1 and ms or spare)
				local shorts = Bend.shorts
				local ok, way, state = pcall(Tier.AskWayNow, ask.world, ask.north, ask.west, ask.a, ask.b, ask.reach, ask.level, ask.lead, ask.up)
				Tier.workTill = nil
				ask.tried = now
				if not ok then
					geterrorhandler()(way)
					way, state = nil, nil
				end
				local short = Bend.shorts ~= shorts
				Tier.Answered(ask, way, state, short)
				if state == "working" then
					Tier.CaptureWait(ask, short)
				else
					Tier.settled = true
				end
			end
		end
	end
end
-- Record an ask result; clear queued state and wait fields once answered.
function Tier.Answered(ask, way, state, short)
	if way or state ~= "working" then ask.way = way end
	if state == "working" then return end
	if ask.queued then
		ask.queued = nil
		Tier.asks.queued = Tier.asks.queued - 1
	end
	ask.bends, ask.on, ask.onKey, ask.waitTask, ask.waitClose, ask.waitPocket, ask.waitRefused = nil, nil, nil, nil, nil, nil, nil
	if way and state == nil and not short then ask.state, ask.answered = nil, true end
end
-- (Whatever the ground learns may answer an ask otherwise: each is asked again when next asked. Searches done
-- elsewhere change no answer. Heard before those who listen after: the ground's file loads first.)
function Tier.Unanswer()
	local asks = Tier.asks
	for index = 1, asks.n do asks[index].answered = nil end
end
Shy:On("SHY_TERRAIN", function(why) if why ~= "found" then Tier.Unanswer() end end)
function T.AskWay(world, north, west, a, b, reach, level, lead, up, done)
	if level == T.NOWHERE then return nil end
	local ask, held = Tier.AskOf(world, north, west, a, b, reach, level, lead, up)
	local now = GetTime()
	if not Tier.settling or not ask.at then ask.at = now end
	if ask.answered then return ask.way, ask.state end
	if now ~= frame then frame, spent = now, 0 end
	local short = false
	Tier.ClearWait()
	if not InCombatLockdown() and (spent < NOW or held) then
		local look, had, hadTill, hadLook, wanting = spent >= NOW, spent, Tier.workTill, Tier.lookOnly, Tier.wanting
		if done then Tier.wanting = true end
		if look then
			spent, Tier.lookOnly = math.huge, now
		elseif not hadTill then
			Tier.workTill = debugprofilestop() + max(0, Close.Now() - spent)
		end
		local shorts = Bend.shorts
		local way, state = Tier.AskWayNow(world, north, west, a, b, reach, level, lead, up)
		Tier.workTill, Tier.wanting = hadTill, wanting
		if look then spent, Tier.lookOnly = had, hadLook else ask.tried = now end
		short = Bend.shorts ~= shorts
		Tier.Answered(ask, way, state, short)
		if state ~= "working" then return way, state end
		if look and Tier.refused and not Tier.waitOn and not Tier.waitTask and not Tier.waitClose and not Tier.waitPocket then
			Tier.refused = false
		end
		Tier.CaptureWait(ask, short)
	end
	if not ask.queued then
		ask.queued = true
		Tier.asks.queued = Tier.asks.queued + 1
		driver:Show()
	end
	if done then
		Tier.Wait(done, true, world, north, west, a, b, level, up, nil, reach, lead, short)
	end
	return ask.way, "working"
end

-- How long a way takes as though a fall could be slowed `fall` yards deep (and steered `glide` yards) and
-- water were walked on or not, whatever the player can do now: for whoever says what those save, or would.
-- nil: not known, or no way at all so (a mesa only a drop comes off).
-- soon: as Ask, out of a frame's share (nil and "working" until it is known); else worked out on the spot.
local function Supposing(world, north, west, toNorth, toWest, fall, glide, water, soon)
	local data = T.data.nodes[world]
	if not data then return nil end
	SearchFor(world, toNorth, toWest)
	local row, col = NodeAt(data, toNorth, toWest)
	-- (Kept to the roads as the ways are: what a spell saves is of the way the character is led.)
	local key = ("as %d %d %d %d "):format(fall, glide, water and 1 or 0, select(2, Tier.Kept())) .. (world * SPAN + row * STRIDE + col)
	one[1], one[2] = toNorth, toWest
	Tier.refused, Tier.now = false, not soon or nil
	local search = searches[key] or Begin(data, key, one, nil, nil, Tier.RoadsOf(world, data) and world or nil)
	Tier.now = nil
	-- (Refused for want of room, asked out of a frame's share: no answer yet. T.Ask.)
	if not search then return nil, Tier.refused and "working" or nil end
	search.world, search.fall, search.glide, search.water, search.supposed = world, fall, glide, water, true
	stats.by.supposing = stats.by.supposing + 1
	local seconds, state = Answer(search, north, west, not soon)
	return seconds, state
end

-- With no fall slowed and no water walked on.
function T.Without(world, north, west, toNorth, toWest, soon)
	return Supposing(world, north, west, toNorth, toWest, 0, 0, false, soon)
end

-- As though a fall could be slowed `fall` yards deep, steered `glide` yards, and water walked on (`water`).
function T.With(world, north, west, toNorth, toWest, fall, glide, water, soon)
	return Supposing(world, north, west, toNorth, toWest, fall or 0, glide or 0, water and true or false, soon)
end

-- from: the height the walk starts at. Pass it when the walk starts at a stop, not where you stand.
function T.Seconds(world, north, west, toNorth, toWest, level, up, from)
	if level == T.NOWHERE then return nil end
	level = Tier.Asked(world, toNorth, toWest, level, up)
	Tier.now = true
	local search = SearchFor(world, toNorth, toWest, nil, level, up)
	Tier.now = nil
	if not search then return nil end
	stats.asked = stats.asked + 1
	stats.by.now = stats.by.now + 1
	local _, seconds, state, least = Tier.Guarded(search, north, west, true, from and Tier.Start(world, north, west, from) or nil)
	if seconds then return seconds end
	return nil, state, least
end

function T.Way(world, north, west, toNorth, toWest)
	Tier.now = true
	local search = SearchFor(world, toNorth, toWest)
	Tier.now = nil
	if not search then return nil end
	stats.by.now = stats.by.now + 1
	local seconds, node, out, _
	search, seconds, _, _, node, out = Tier.Guarded(search, north, west, true)
	return seconds and Pocket.Lead(out, WayOf(search, node)) or nil
end

-- Sealed places -----------------------------------------------------------------------------------
-- A place the ground says nobody can walk to: a ledge whose path up it calls too steep. The ground can be
-- left from it and not come back to (a node off its body's heart: not REACHED). So no search is run for it
-- (Joined), and there was no way: the maps drew a line straight through whatever sealed it.
-- The search from the place is run here all the same. It runs dry on the little ground that does reach
-- the place. Its rim is where that ground can be left: each step off it that can't be taken back. Where you
-- come down is where you most likely go up. So the lowest of those steps, near whoever asks, is taken for
-- the foot of the way up, and they are led there (Trail.lua).
--   Tier.Foot(world, north, west, toNorth, toWest, level, up, idle) -> north, west of the foot; nil, "working"
--     while the search from the place has more to do (a little a call; none with idle, which only reads what
--     the ground's own turns have done); nil where the place is on too
--     much ground to be a ledge (Rim.MOST), or nothing leaves it.
--   Tier.Sealed(world, toNorth, toWest, level, up, kept, idle) -> true where nobody can walk to the place: every
--     floor it is on is ground its land's heart doesn't reach, and no lift leads there. false where someone can;
--     nil while that isn't known yet (its search still taking in its floors, or no room for one). kept: only
--     from a search already made (nil where there is none). idle: its floors not taken in here.
function Tier.Sealed(world, toNorth, toWest, level, up, kept, idle)
	Tier.refused = false
	local search = SearchFor(world, toNorth, toWest, nil, level, up, kept)
	if not search then return nil end
	if search.nowhere or search.wall then return false, true end
	if search.plant and (idle or not Tier.Run(search.plant)) then return nil end
	return Tier.SealedOf(search), search.sealed ~= nil
end
-- The same of a search whose goals are in. Once its search is done the answer stands (search.sealed): what
-- leads there is all known.
function Tier.SealedOf(search)
	if search.sealed ~= nil then return search.sealed end
	if search.nowhere or search.wall or search.plant then return false end
	local data, any = search.data, false
	-- (Its search done: sealed where none of what leads there is ground anyone can walk to. A ledge's kind is
	-- shared by every such ledge of its body, so a lift onto one would open them all below. A way in found
	-- floor by floor leads from such ground: not sealed.)
	if search.done and not search.far and search.looked < Tier.Rim.MOST then
		for key, have in Tier.Costs(search) do
			if have % 2 == 1 then
				local body, reached = What(data, key)
				-- (A pocket's floor, a hollow under the rock a ledge is on: walked to only by a way in found floor
				-- by floor, which would have led from ground that is. Not known until those are looked for.)
				if body == 0 and not reached and not search.entered then return false end
				if reached then
					search.sealed = false
					return false
				end
				any = true
			end
		end
		search.sealed = any
		return any
	end
	for goal in pairs(search.goalAt) do
		local body, reached = What(data, goal)
		-- (Ground the heart reaches: not sealed. A pocket too small to be a body: not yet, till its search is done.)
		if reached then
			search.sealed = false
			return false
		end
		if body == 0 then return false end
		if Tier.Reaches(data, body * 4 + 3, Kind(data, goal)) then return false end
		any = true
	end
	return any
end
Tier.Rim = {
	MOST = 12000,              -- nodes a place may be walked to from and still be a ledge (the widest known, a mountain's
	                           -- whole top: some 3,600)
	STEP = 768,                -- nodes of its search looked at a call
	CLIMB = 4 / TICK,          -- ticks a yard of height counts for in choosing a step: a low step before a near one
}
-- The steps off what a done search reached, by the key each leads onto: { key, north, west, up, drop, on, row,
-- col }, `on` the ticks from the step to the place, `drop` the yards it goes down (the least of both where many
-- lead onto one). In three lists: onto ground anyone can walk to (REACHED), onto other ground nobody can (another
-- ledge: it leads nowhere), into water.
-- Every tier's links out count, not only a tier 0's to the tiers 0 round it: a knob may be a tier of its own,
-- left only by a link to the ground under it.
Tier.rimOuts = {}
function Tier.RimOff(search, data, rim, climb, beside, up, on)
	if CostAt(search, beside) ~= nil then return end
	local north, west, swum, _, low, _, what = Tier.Place(data, beside)
	if not north then return end
	local list = swum and rim.wet or (floor(what / REACHED) % 2 == 1 and rim.open or rim.shut)
	local drop = max(0, (up or 0) - (low or 0))
	local step = list[beside]
	if step and step.on + step.drop * climb <= on + drop * climb then return end
	if not step then
		local base = beside % Tier.SPAN
		step = { key = beside, north = north, west = west, up = low, row = floor(base / STRIDE), col = base % STRIDE }
		list[beside] = step
	end
	step.on, step.drop = on, drop
end
function Tier.RimOf(search)
	local rim = { open = {}, shut = {}, wet = {} }
	local data, outs, climb = search.data, Tier.rimOuts, Tier.Rim.CLIMB
	for node, have in Tier.Costs(search) do
		if have % 2 == 1 then
			local on = floor(have / KEPT)
			local _, _, _, _, up = Tier.Place(data, node)
			if node < Tier.SPAN then
				local row, col = floor(node / STRIDE), node % STRIDE
				local tile, at = Record(data, row, col)
				for way = 1, tile and 8 or 0 do
					if byte(tile, at + 2 + way) > 0 then Tier.RimOff(search, data, rim, climb, node + ROW[way] * STRIDE + COL[way], up, on) end
				end
			end
			for index = 1, Tier.Outs(data, node, outs), 2 do Tier.RimOff(search, data, rim, climb, outs[index], up, on) end
		end
	end
	return rim
end

-- The best of a list of steps for someone at node (row, col): the least ticks to the place by it, the walk to
-- the step reckoned as the search's own guess does. nil for none.
function Tier.RimBest(list, row, col)
	local best, least
	local climb = Tier.Rim.CLIMB
	for key, step in pairs(list) do
		local ticks = step.on + step.drop * climb + Guess(step.row, step.col, row, col)
		if not least or ticks < least or (ticks == least and key < best.key) then best, least = step, ticks end
	end
	return best
end

function Tier.Foot(world, north, west, toNorth, toWest, level, up, idle)
	Tier.refused = false
	local search = SearchFor(world, toNorth, toWest, nil, level, up)
	-- (Refused room, or the place still being read: no answer yet.)
	if not search then return nil, Tier.refused and "working" or nil end
	if search.wall then return nil end
	if search.plant and not Tier.Run(search.plant) then return nil, "working" end
	if search.nowhere then return nil end
	local Rim = Tier.Rim
	local row, col, node = From(search.data, north, west, world)
	if not node or search.looked >= Rim.MOST then return nil end
	if not search.done then
		if idle then return nil, (not search.far) and "working" or nil end
		Steer(search, node)
		if search.far then return nil end
		-- (As far as the frame's share for asks reaches, PLANT_LEAST at the least: ground read for the first time is slow.)
		local clock = GetTime()
		if clock ~= frame then frame, spent = clock, 0 end
		local began = debugprofilestop()
		Step(search, Rim.STEP, began + max(NOW - spent, Tier.PLANT_LEAST))
		spent = spent + debugprofilestop() - began
		if not search.done then return nil, (not search.far and search.looked < Rim.MOST) and "working" or nil end
	end
	local rim = search.rim
	if not rim then
		rim = Tier.RimOf(search)
		search.rim = rim
	end
	local best = Tier.RimBest(rim.open, row, col) or Tier.RimBest(rim.shut, row, col) or Tier.RimBest(rim.wet, row, col)
	if not best then return nil end
	return best.north, best.west
end

-- Shy.Way.Sealed(world, north, west, toNorth, toWest, level, up) -> nil where someone can walk to the place, or
-- that isn't known yet; else true, then the foot of the way up nearest north, west (Tier.Foot: nil, "working"
-- while it is looked for; nil where there is none). The place as T.Ask takes it, on the same search. Begins no
-- search: known once a walk there has been asked (T.Ask). idle: no step of that search either, only what it has.
function T.Sealed(world, north, west, toNorth, toWest, level, up, idle)
	if level == T.NOWHERE then return nil, true end
	level = Tier.Asked(world, toNorth, toWest, level, up)
	local sealed, sure = Tier.Sealed(world, toNorth, toWest, level, up, true, idle)
	if not sealed then return nil, sure end
	return true, Tier.Foot(world, north, west, toNorth, toWest, level, up, idle)
end

-- What finding ways over the ground has cost, as numbers: the counters, with what is kept now worked out
-- (searches kept, nodes held, searches still going, tiles of ground by world). For the task manager's
-- counters below, and the tests.
function T.Stats()
	local held, working = 0, 0
	for _, search in pairs(searches) do held = held + search.looked end
	for _ in pairs(pending) do working = working + 1 end
	stats.kept, stats.held, stats.working = count, held, working
	stats.ground = stats.ground or {}
	for world in pairs(stats.ground) do stats.ground[world] = nil end
	for world, data in pairs(T.data.nodes) do
		local tiles = 0
		for _ in pairs(data.tiles) do tiles = tiles + 1 end
		stats.ground[world] = tiles
	end
	return stats
end

if Shy.Counters then
local ROADS = { high = "kept to where mobs off them are " .. Tier.ROAD_ABOVE .. " levels above you or more",
	auto = "kept to where mobs off them are " .. Tier.ROAD_NEAR .. " levels below you or higher", always = "kept to", never = "not kept to" }
local groundLabels = {}
Shy.Counters("Ground", function(row)
	local s = T.Stats()
	-- (Standing still, nothing marked idle should move.)
	row("Ways asked", s.asked, "idle")
	row("Not answered right away", s.waited)
	row("Asked for a time", s.by.seconds)
	row("Asked for a way", s.by.ways)
	row("Answered on the spot", s.by.now)
	row("Assuming Slow Fall", s.by.supposing)
	row("Searches begun", s.searches, "idle")
	row("Searches kept", s.kept, "of", SEARCHES)
	row("Nodes held", s.held, "of", HELD)
	row("Still going", s.working, "idle")
	row("Refused, no room", s.refused)
	row("Restarted for the trail", s.restarted)
	row("Nodes searched", s.nodes, "idle")
	row("Searching, ms", s.ms, "idle")
	row("Node tiles read again", s.tiles, "idle")
	row("Drop tiles read again", s.drops or 0, "idle")
	row("Tiles that wouldn't unpack", s.broken)
	row("Up close: searches", s.closes, "idle")
	row("Up close: floors looked at", s.cells)
	row("Up close: ms", s.closeMs)
	row("Up close: longest in a frame, ms", s.closeMost)
	row("Unpacking floors, ms", s.unpackMs)
	row("Unpacking, longest, ms", s.unpackMost)
	row("Texts inflated", s.inflates, "idle")
	row("A search's longest step, ms", s.stepMost)
	row("Drawing a way, longest, ms", s.shapeMost)
	row("Ways into cut-off spots", s.ins)
	row("Ways out of cut-off spots", s.outs)
	local lifts = T.Saved().lifts
	row("Lifts ridden on this account", lifts and #lifts or 0)
	row("Drops off a cliff", fallDeep > 0 and ("up to %d yards (spell %s)"):format(fallDeep, tostring(fallSpell)) or "none now")
	row("Water", waterOn and ("walked on (spell %s)"):format(tostring(waterSpell)) or "swum")
	row("Roads", Tier.dead and "not kept to while dead" or ROADS[T.Paths()])
	for world, tiles in pairs(s.ground) do
		local label = groundLabels[world]
		if not label then
			label = ("Tiles of ground kept, world %d"):format(world)
			groundLabels[world] = label
		end
		row(label, tiles)
	end
end, { idle = true, reset = function()
	for key, value in pairs(stats) do
		if type(value) == "number" then stats[key] = 0 end
	end
	for key in pairs(stats.by) do stats.by[key] = 0 end
end })
end

-- Where the game says the player is, as text: what an addon is told here (some places, an instance
-- among them, tell it nothing), and whether the minimap is there to be drawn on.
local function Said(value)
	if value == nil then return "nothing" end
	if issecretvalue and issecretvalue(value) then return "hidden" end
	return type(value) == "number" and ("%.1f"):format(value) or tostring(value)
end
if Shy.Counters then Shy.Counters("Where", function(row)
	local name, kind, _, _, _, _, _, world = GetInstanceInfo()
	row("Instance", ("%s (%s), map %s"):format(Said(name), Said(kind), Said(world)))
	local map = C_Map.GetBestMapForUnit("player")
	local info = map and C_Map.GetMapInfo(map)
	row("Map", ("%s (%s)"):format(Said(map), info and info.name or "no name"))
	local position = map and C_Map.GetPlayerMapPosition(map, "player")
	if position then
		local x, y = position:GetXY()
		row("On the map", ("%s, %s"):format(Said(x), Said(y)))
		local continent, spot = C_Map.GetWorldPosFromMapPos(map, position)
		if spot then
			local north, west = spot:GetXY()
			row("In the world", ("%s, north %s, west %s"):format(Said(continent), Said(north), Said(west)))
		else
			row("In the world", "nothing")
		end
	else
		row("On the map", "nothing")
	end
	local px, py, pz, pmap = UnitPosition("player")
	row("Unit position", ("%s, %s, %s on map %s"):format(Said(px), Said(py), Said(pz), Said(pmap)))
	row("Minimap", ("%s, %s yards across"):format(Minimap:IsShown() and "shown" or "hidden", Said(C_Minimap.GetViewRadius() * 2)))
	row("Ground for this world", world and T.data.nodes[world] and "loaded" or "none")
end) end

-- The tiles read from the ground's text are kept in two generations: those used within the last RINSE
-- seconds, and those used the RINSE before. A tile in the older one that is asked for moves to the newer;
-- the rest are let go at the next rinse. So what is kept is the ground in use, not all that was ever near.
T.Tier = Tier   -- (for a test of how tiles are kept)
Tier.Pocket = Pocket   -- (... and of how a way is shaped)
Tier.searches, Tier.Steer = searches, Steer   -- (... and of what steering a search costs)
T.RINSE = 30
T.OPEN_KEPT = { "open", "tiersOpen", "joinsOpen", "dropsOpen", "bendsOpen", "storeysOpen" }
T.ROADS_KEPT = { "open", "nodesOpen", "tollOpen", "dangerOpen" }   -- (a world's roads: its road cells, the nodes they run through, the tolls, the danger)
function Tier.Generation(holder, field)
	local older = holder[field]
	if not older then return end
	setmetatable(older, nil)
	holder[field] = setmetatable({}, { __index = function(newer, index)
		local tile = older[index]
		if tile ~= nil then rawset(newer, index, tile) end
		return tile
	end })
end
function T.Rinse()
	Tier.rinsed = GetTime()
	wipe(Tier.spare)
	for _, ground in pairs(T.data.floors) do ground.older, ground.olderUsed = nil, nil end
	for _, data in pairs(T.data.nodes) do
		for _, field in ipairs(T.OPEN_KEPT) do Tier.Generation(data, field) end
	end
	for _, roads in pairs(T.data.roads or {}) do
		for _, field in ipairs(T.ROADS_KEPT) do Tier.Generation(roads, field) end
		for _, lives in pairs(roads.levels or {}) do Tier.Generation(lives, "open") end
	end
	Tier.Trim()
end
-- Nodes the searches keep between them once they are let be: the working set. A long walk led along looks at more
-- than that by itself, and is kept past it (up to HELD) for as long as it is asked for.
Tier.KEPT = 160000
function Tier.Held()
	local held = 0
	for _, search in pairs(searches) do held = held + search.looked end
	return held
end
-- Over KEPT nodes in all, searches nobody has asked for since the last rinse go, the biggest first: what put
-- them over is a long walk or two, and the many small ones round where you are stay.
function Tier.Trim()
	local held, now = Tier.Held(), GetTime()
	while held > Tier.KEPT do
		local most
		for _, search in pairs(searches) do
			if not pending[search] and not Tier.Wanted(search, now) and now - search.asked >= T.RINSE and (not most or search.looked > most.looked) then most = search end
		end
		if not most then break end
		held = held - most.looked
		Drop(most)
	end
	for index = #jobs, 1, -1 do
		if #jobs <= 4 then break end
		local job = jobs[index]
		local asked = job.asked or (job.search and job.search.asked) or 0
		if not closePending[job] and now - asked >= T.RINSE then
			table.remove(jobs, index)
			if job.search and job.search.job == job then job.search.job = nil end
			job.near, job.heap = nil, nil
		end
	end
end
-- Whether anything has been read or grown since the last rinse: a tile read anew or used again (it is in the
-- newer generation), searches over HELD, a job's tables kept to give again. Standing about with nothing
-- asked, nothing is: the ground in use is kept as it is, and not read again cold when the next way is asked.
function Tier.Grown()
	if next(Tier.spare) ~= nil then return true end
	local held = 0
	for _, search in pairs(searches) do held = held + search.looked end
	if held > HELD then return true end
	for _, data in pairs(T.data.nodes) do
		for _, field in ipairs(T.OPEN_KEPT) do
			if data[field] and next(data[field]) ~= nil then return true end
		end
	end
	for _, roads in pairs(T.data.roads or {}) do
		for _, field in ipairs(T.ROADS_KEPT) do
			if roads[field] and next(roads[field]) ~= nil then return true end
		end
		for _, lives in pairs(roads.levels or {}) do
			if lives.open and next(lives.open) ~= nil then return true end
		end
	end
	for _, ground in pairs(T.data.floors) do
		if ground.older and next(ground.older) ~= nil then return true end
	end
	return false
end
Tier.Rinse = Shy.Clocked("ground: a rinse", T.Rinse)
Tier.Trimmed = Shy.Clocked("ground: searches let go", Tier.Trim)
-- Whether a generation has had its RINSE seconds. Two rinses close together (the ticker's, then a fight's
-- tidy) let go of everything not read between them: the ground in use, read again cold a moment later.
function Tier.Due()
	return GetTime() - (Tier.rinsed or -math.huge) >= T.RINSE - 1
end
-- Every RINSE seconds while anything was read, grown or held past KEPT; off once nothing is, until the ground is
-- read again or a search begun.
Rinsing = {}
Rinsing.Tick = Shy.Clocked("ground: tidying what was read", function()
	-- (Nothing read or grown, but a long walk's searches still held: those alone are looked at.)
	if Tier.Grown() and Tier.Due() then Tier.Rinse() elseif Tier.Held() > Tier.KEPT then Tier.Trimmed() end
	if not Tier.Grown() and Tier.Held() <= Tier.KEPT and Rinsing.ticker then
		Rinsing.ticker:Cancel()
		Rinsing.ticker = nil
	end
end)
function Rinsing.Arm()
	if not Rinsing.ticker then Rinsing.ticker = C_Timer.NewTicker(T.RINSE, Rinsing.Tick) end
end
Tier.Rinsing = Rinsing
-- Time to spare (a fight): a rinse where one is due, else only what no generation keeps.
function Tier.Tidy()
	if Tier.Due() then return T.Rinse() end
	wipe(Tier.spare)
	Tier.Trim()
end

-- The task manager: what the ground keeps, each cache with how to empty it and how big it is now, and what
-- the searches hold as counters. (A fight is time to let go of the tiles not used lately, and of what the
-- searches made that no one asks for.)
if Shy.Memory and Shy.Counters then
Shy.Memory.OnTidy(Tier.Tidy)
local function OpenTiles(grounds)
	local tiles = 0
	for _, ground in pairs(grounds) do
		if ground.open then for _ in pairs(ground.open) do tiles = tiles + 1 end end
	end
	return tiles
end
Shy.Memory.Cache("Terrain: tiles read (tiers, links, drops, bends, roads)", function()
	for _, data in pairs(T.data.nodes) do
		data.tiersOpen, data.joinsOpen, data.dropsOpen, data.bendsOpen, data.storeysOpen = nil, nil, nil, nil, nil
	end
	for _, roads in pairs(T.data.roads or {}) do
		roads.open, roads.nodesOpen, roads.tollOpen, roads.dangerOpen = nil, nil, nil, nil
		for _, lives in pairs(roads.levels or {}) do lives.open = nil end
	end
end, function()
	local n = 0
	for _, data in pairs(T.data.nodes) do
		for _, field in ipairs(T.OPEN_KEPT) do
			if data[field] then for _ in pairs(data[field]) do n = n + 1 end end
		end
	end
	return n
end)
Shy.Memory.Cache("Terrain: searches over nodes", function()
	for _, search in pairs(searches) do Drop(search) end
	wipe(nowhere)
	Tier.Unspend()
end, function() return count end)
Shy.Memory.Cache("Terrain: room kept for the next searches", function()
	local pool = Tier.pool
	for index = pool.n, 1, -1 do pool[index] = nil end
	pool.n = 0
	wipe(pool.kits)
end, function() return Tier.pool.n end)
Shy.Memory.Cache("Terrain: searches up close", function()
	wipe(jobs)
	wipe(closePending)
	wipe(Tier.spare)
	for _, search in pairs(searches) do search.job = nil end
end, function() return #jobs end)
Shy.Memory.Cache("Terrain: ways in", function()
	wipe(Pocket.ins)
	Pocket.kept = 0
end, function() return Pocket.kept end)
Shy.Memory.Cache("Terrain: unpacked node tiles", function()
	for _, data in pairs(T.data.nodes) do data.open = nil end
end, function() return OpenTiles(T.data.nodes) end)
Shy.Memory.Cache("Terrain: unpacked floor tiles", function()
	for _, ground in pairs(T.data.floors) do ground.open, ground.older, ground.olderUsed = nil, nil, nil end
end, function() return OpenTiles(T.data.floors) end)
Shy.Counters("Searches", function(row)
	local costs, heaps, goals, vias, kept = 0, 0, 0, 0, 0
	for _, search in pairs(searches) do
		kept = kept + 1
		heaps = heaps + search.heap.n
		for _ in Tier.Costs(search) do costs = costs + 1 end
		for _ in pairs(search.via) do vias = vias + 1 end
		for _ in pairs(search.goalAt) do goals = goals + 1 end
	end
	row("Searches", kept)
	row("Their costs", costs)
	row("Their heaps", heaps)
	row("Their vias", vias)
	row("Their goals", goals)
	row("Rows of room kept for the next", Tier.pool.n)
	row("Rows of room made", Tier.pool.made)
	local near, wide = 0, 0
	for _, job in ipairs(jobs) do
		for _ in pairs(job.near) do near = near + 1 end
		wide = wide + job.heap.n
	end
	row("Searches up close", #jobs)
	row("Their floors", near)
	row("Their heaps", wide)
	local nowhereCount = 0
	for _ in pairs(nowhere) do nowhereCount = nowhereCount + 1 end
	row("Goals with no ground", nowhereCount)
end)
end
