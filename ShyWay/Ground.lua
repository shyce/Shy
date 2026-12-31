-- Finds walking routes over the terrain, and how long they take.
--
-- How it works
--   Each world's ground is in a separate addon, ShyWay_Ground_<world>. It has nodes 33.33 yards apart, with the
--   seconds to walk to each of the eight round them. Swimming is slower, a cliff only goes down, a wall has no link.
--   Routes are first searched over these nodes, from the goal towards you. The search is kept, so as you walk on, the
--   next ask is already answered or nearly.
--   Near you and near the goal the route is found floor by floor instead ("up close"), in cells of 4.17 yards. That
--   gets you through doors, up stairs and round fences.
--   Long searches are spread over many frames. The time per frame is limited: see T.Work and Tier.Shares.
--
-- Terms
--   floor        a surface you can stand on. A cell has several where there is a bridge, a building or a cave.
--   level        T.GROUND, T.UNDER or T.ABOVE. "look" in the code.
--   tier         a node's ground at one height. A node with a bridge over a valley has two, each with separate links.
--   place        the one spot that stands for a tier, where links start and end
--   key          a tier and its node packed in one number: tier * Tier.SPAN + row * STRIDE + column
--   body, heart  a body is connected ground (a continent, an island). Its heart is the part where every place can reach
--                every other.
--   bend         a point a link goes through when its walk isn't straight
--   pocket       ground cut off from the heart over nodes, like a cave. See "Pockets".
--   sealed       a place you can leave but not walk to, like a ledge. See "Sealed places".
--   lead         the route being followed now ("led along" it). It gets time first.
--
-- Arguments
--   world        the number C_Map.GetWorldPosFromMapPos returns first: 0 Eastern Kingdoms, 1 Kalimdor
--   north, west  yards, as in that function's vector
--   level, up    which floor of the goal is meant, by level or by height in yards. Without them it's the one reached
--                quickest.
--   goals        { north, west, north, west, ... }. It is kept, so don't change it afterwards.
-- nil always means "not known" and never "you can't get there". Boats and doors aren't ground, for example. Use a
-- straight line then. A locked door is a wall unless you can open it.
--
-- API (other functions are described where they are defined)
--   Shy.Way.Has(world)         whether that world's ground is loaded
--   Shy.Way.Ask(world, north, west, toNorth, toWest [, level, up, done, from])   how long a route takes
--   Shy.Way.Ask(world, north, west, goals)                                       to the quickest of several goals
--        -> seconds, goal      goal: the number of the goal reached (1 if there is one)
--        -> nil, "working"     ask again after SHY_TERRAIN
--        -> nil, "far", seconds   too far to work out; it takes at least that long
--        -> nil                no ground data there, or no known route
--        done                  called once with the answer when it is no longer "working", or after Tier.WAIT seconds.
--                              A function can only wait for one ask, so pass the same function every time.
--   Shy.Way.AskWay(world, north, west, toNorth, toWest [, reach, level, lead, up, done])   the route itself
--   Shy.Way.AskWay(world, north, west, goals, nil [, reach])
--        -> way                see below. It is cached and shared, so never change it.
--        -> way, "working"     the last known one, while a new one is worked out from where you are now
--        -> way, "rough"       lead only: over nodes and maybe through walls. Ask again a little further on.
--        -> nil, "working" or "far"
--        reach                 only the first so many yards, which is quick. way.cut is true if it stops short.
--        lead                  true if you're being led along this route now. It gets time first, is never refused, may
--                              be any length, and starts floor by floor from where you are. "nodes": the same but only
--                              over nodes, for a line too small to show the difference.
--   Shy.Way.Seconds, Shy.Way.Way   Ask and AskWay (nodes only), answered at once. Slow for long routes.
--   Shy.Way.Danger(world, north, west)
--        -> level              of the mobs round a place that attack you. 0: none. nil: not known.
--        -> how bad            false, "weighed", "heavy" or "shunned": see Tier.WEIGH_ABOVE
--
-- way
--   seconds, yards, goal, n    n is the number of points
--   [1], [2], [3], ...         three values per point: north, west, and true if it is in water. There is one at every
--                              turn, on both sides of a shore, and where the level changes.
--   look[point], up[point]     its level, and its height in yards if known
--   fine[point]                true if the point must be drawn exactly (found up close, or a bend)
--   lift[point], drop[point]   true if the stretch ending here is a lift ride, or a drop off a cliff
--   fall, steer, water         the spell for the drops, whether you have to steer, and the spell for walking on water
--   close                      true if it was found floor by floor
--   deadly                     true if it goes past mobs that would kill you, because the way round is too long
--   fine, lift and drop may be nil.
--
-- SHY_TERRAIN (why, world) is sent when answers may have changed. world nil: any.
--   "found"    something that was "working" is done
--   "ground"   a world's ground was loaded
--   "moves"    your falling or water spells changed, you died or came back, or a door can now be opened
--   "roads"    the road mode changed, or you levelled up
--   "floor"    your level, or how sure it is, changed
--   "flights"  a flight point was learned (Journey.lua)

local Shy = Shy
local T = Shy.Way
-- T.data.nodes[world] = { col, row, cols, rows, shared = {}, tiles = { [n] = text } } (Way.lua)

local TILE = 1600 / 3          -- yards a tile
local NODES = 16               -- nodes along each side of a tile
local SIZE = TILE / NODES      -- yards per node (33.33)
local CELL = SIZE / 8          -- yards per cell (4.17). A node is 8 by 8 cells
local TICK = 0.25              -- seconds. Links store their time in ticks
-- Bytes per node: the cell its place is in, its flags (below), the ticks of its eight links (0: no link), its
-- level, its height (two bytes), and which of that cell's floors it's on.
local RECORD = 14
local NO_NODE = 255            -- in the first byte of a record: no ground here
T.GROUND, T.UNDER, T.ABOVE = 0, 1, 2   -- levels: on the ground, under it, or above it (a bridge, an upper floor)
T.NOWHERE = 3                          -- not on any known floor (above the known roof), so there's no route from it
-- A node's flags. A "body" is connected ground (a continent, an island), numbered up to 15 and stored times BODY.
-- Its "heart" is the largest part where every place can reach every other. REACHED: the heart leads here. LEAVES:
-- this leads to the heart. A cliff top you can only drop from has LEAVES alone, and a pit you can't climb out of
-- has REACHED alone. ROUGH: part of the node can't be walked, so never draw a straight line across it.
local SWUM, REACHED, LEAVES, BODY, ROUGH = 1, 2, 4, 8, 128
local WALK = 7                 -- running speed, yards a second
local MOST = 30000             -- nodes a search may look at per starting place before it answers "far"
local WORN = 4 * MOST          -- the same, for all starting places of one search together
-- The limit for a route you're being led along. Booty Bay to Light's Hope Chapel, about the longest walk there is,
-- looks at some 134,000 nodes.
local LONG = 200000
local HELD = 400000            -- most nodes kept by all searches together: room for two of the longest
local SEARCHES = 240           -- most searches kept
local IDLE = 60                -- seconds since it was last asked before a search may be dropped to make room
local NOW = 1                  -- milliseconds a frame for answering asks right away
local BUDGET = 1.5             -- milliseconds a frame for unfinished work, at 60 frames a second (Tier.Shares)
local NEAR = 3                 -- nodes to look around a place that has no ground (Stand)
local SLACK = 1.42             -- nodes. Two places can be this much closer than their nodes are (Guess)
-- The eight directions, clockwise from north. Rows grow to the south, columns to the east. BACK is the opposite.
local ROW = { -1, -1, 0, 1, 1, 1, 0, -1 }
local COL = { 0, 1, 1, 1, 0, -1, -1, -1 }
local BACK = { 5, 6, 7, 8, 1, 2, 3, 4 }
local LIFT = 9                 -- a direction meaning "ride a lift". search.via has where to
local STRIDE = 4096            -- a node's number is row * STRIDE + column. A tier's key adds tier * Tier.SPAN
local SPAN = 2 ^ 26            -- a heap entry is rank * SPAN + key
-- A search stores one number per node: ticks to the goal * KEPT + direction to go * 2 (0 at a goal) + 1 once the
-- node is finished.
local KEPT = 32
local PACE = SIZE / WALK / TICK * 0.97   -- ticks to cross a node in a straight line, slightly low (Guess)
local SLOW = SIZE / WALK / TICK * 1.5    -- a link that takes more ticks than this isn't a straight walk (Straight)

local byte, floor, ceil, sqrt, max = string.byte, math.floor, math.ceil, math.sqrt, math.max

local stats = { asked = 0, waited = 0, searches = 0, refused = 0, restarted = 0, nodes = 0, cells = 0, tiles = 0, ms = 0, broken = 0, unpackMs = 0, unpackMost = 0, closes = 0, closeMs = 0, closeMost = 0, shapeMost = 0, ins = 0, outs = 0,
	-- `reads` goes up with every slow unpack or parse, so a search knows to check the clock after one. `stepMost`
	-- is the longest single search step in ms, `stepMark` the longest since the last mark.
	inflates = 0, stepMost = 0, stepMark = 0, reads = 0,
	-- Asks by kind. `supposing` is Shy.Way.With and Without.
	by = { seconds = 0, ways = 0, now = 0, supposing = 0 } }

-- Unpacks a tile's text, or returns nil if it's broken. It's deflated bytes in base64. After a "~" the bytes are
-- pairs of a value and how often it repeats. That's for tiles of nearly one value, like open sea: the game won't
-- inflate data that grows that much.
local char, rep, concat = string.char, string.rep, table.concat
local runs = {}
local Rinsing                  -- frees unpacked tiles after a while (set below)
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

-- Returns a tile's node records as a string (false if it has no ground) and its index in the tile tables.
-- data.plain means the texts aren't packed.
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
		-- A number points to a text many tiles share, like open sea.
		if type(kept) == "number" then kept = data.shared[kept] end
		if kept and not data.plain then kept = Unpacked(kept) end
		tile = (kept and #kept == NODES * NODES * RECORD) and kept or false
		open[index] = tile
		if tile then stats.tiles = stats.tiles + 1 end
	end
	return tile, index
end

-- Returns a node's tile text, the offset of its record in it, and the tile's index. nil: no ground there.
local function Record(data, row, col)
	if row < 0 or col < 0 then return nil end
	local tile, index = Tile(data, floor(row / NODES), floor(col / NODES))
	if not tile then return nil end
	local at = ((row % NODES) * NODES + col % NODES) * RECORD
	if byte(tile, at + 1) == NO_NODE then return nil end
	return tile, at, index
end

-- Returns the row and column of the node a place is in, counted from the north-west corner of the world's ground.
local function NodeAt(data, north, west)
	return floor((32 - data.row) * NODES - north / SIZE), floor((32 - data.col) * NODES - west / SIZE)
end

-- Returns a node's place: north, west, whether it's in water, its level, and its height in yards.
local function Place(data, row, col, tile, at)
	local place = byte(tile, at + 1)
	local swum = byte(tile, at + 2) % 2 == SWUM
	local north = (32 - data.row) * TILE - (row * 8 + floor(place / 8) + 0.5) * CELL
	local west = (32 - data.col) * TILE - (col * 8 + place % 8 + 0.5) * CELL
	return north, west, swum, byte(tile, at + 11), (byte(tile, at + 12) + byte(tile, at + 13) * 256 - 20000) / 2
end

-- Tiers ------------------------------------------------------------------------------------------
-- Where a node has ground at several heights (a bridge over a moat, a city inside a mountain), each height is a
-- tier with a separate place and links. Searches work on keys: tier * Tier.SPAN + node number, so the key of tier 0
-- is just the node's number.
--
-- Tier 0 is the node's record (RECORD), whose links lead to the tier 0 of its neighbors. The rest is by tile:
--   data.tiers    for each node with several tiers: its number in the tile, how many tiers, then ten bytes a tier
--                 (its place's cell, flags, level, which floor of that cell, then its height and its lowest and
--                 highest floor, two bytes each), then a 16-byte map: which tier each cell's floor 0 is on, two
--                 bits a cell, low bits first
--   data.joins    all links tier 0 records don't hold, four bytes each: the node's number in the tile, from tier *
--                 data.tiered + to tier, direction (0 to 7 clockwise from north, 8: another tier of the same
--                 node), ticks
--   data.storeys  which tiers the floors above floor 0 are on (Tier.Storeys)
--
-- This table also holds most of the file's functions and constants. The file is at Lua's limit of 200 locals.
local Tier = {
	NEWS = 1,                  -- seconds between SHY_TERRAIN events while more work is waiting. Listeners redo a lot on each
	SPAN = 2 ^ 24,
	JOIN = 11,                 -- a direction meaning "follow a data.joins link". search.via has where to
	SLACK = 1.5,               -- yards a floor can be outside a tier's range and still count as on it
	BESIDE = 8,                -- yards of height between floors of the same place, like a step or a counter
	UP_NEAR = 6,               -- yards a floor can be from a known height and still be the one meant
	-- Falls, as yards down per cell, straight or diagonal. A drop is a fall when it's steeper than a slide (70
	-- degrees), or steeper than a stair (62 degrees) between ground that isn't steep. The ground data's links use
	-- the same rule and add a second a yard. The close-up search adds two (128ths of a second): every step on a
	-- narrow walkway costs extra (TIGHT), and at one second a route dropped 23 yards off Tyrande's balcony to save
	-- three seconds. Falling into deep water costs nothing extra.
	FALL_STRAIGHT = CELL * 1.8807, FALL_CORNER = CELL * 1.4142 * 1.8807, FALL_TICKS = 128,
	SLIDE_STRAIGHT = CELL * 2.7475, SLIDE_CORNER = CELL * 1.4142 * 2.7475,
	RECORD = 10,               -- bytes per tier in data.tiers
	MAP = 16,                  -- bytes per map
	-- Scratch tables, filled again by each call.
	floors = {},               -- Tier.At: the floors at a place
	into = {},                 -- Tier.Ins and Tier.Outs: a node's links
	intoToll = {},             -- Tier.Ins: each link's road cost, at the index of its ticks
	empty = {},                -- stays empty
	QUARTERS = {},             -- the bit of each quarter of a cell in a floor's mask
}
for quarter = 0, 15 do Tier.QUARTERS[quarter + 1] = 2 ^ quarter end

-- Returns { text =, [node's number in the tile] = position of its tier count }, or false if no node there has
-- several tiers.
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

-- Returns how many tiers a node has (0: no ground). With several, also the data.tiers text and where the count is.
function Tier.Of(data, row, col)
	if not Record(data, row, col) then return 0 end
	local open = Tier.Tile(data, floor(row / NODES), floor(col / NODES))
	local at = open and open[(row % NODES) * NODES + col % NODES]
	if not at then return 1 end
	return byte(open.text, at), open.text, at
end

-- Splits a key: node number, row, column, tier.
function Tier.Node(key)
	local tier = floor(key / Tier.SPAN)
	local node = key - tier * Tier.SPAN
	return node, floor(node / STRIDE), node % STRIDE, tier
end

-- Returns a key's place: north, west, in water, level, height, which floor of its cell, flags (SWUM and so on).
-- nil if there's no such tier.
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

-- Returns a key's flags (SWUM and so on), 0 if there's no such tier.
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

-- Returns the tier a cell's floor 0 is on. `text`, `at` and `n` come from Tier.Of. `cell` is 0 to 63, row by row.
function Tier.Mapped(text, at, n, cell)
	local packed = byte(text, at + 1 + n * Tier.RECORD + floor(cell / 4))
	return floor(packed / 4 ^ (cell % 4)) % 4
end

-- Returns { text =, [node's number in the tile] = position of its floors byte }, or false if there are none.
-- Each entry of data.storeys: the node's number in the tile, a byte with bit k - 1 set if any cell has a floor k,
-- then a map per such floor, lowest first, laid out like the one in data.tiers.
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

-- Returns the tier floor k (1 and up) of a cell (0 to 63) is on, or nil if the data doesn't say.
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

-- Returns the tier whose range holds `height`, else the closest one. For when Tier.Storey doesn't know.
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

-- Tier.Joins returns a tile's links between tiers, or false if it has none:
--   text                       data.joins unpacked, sorted by node
--   [node's number in tile]    position of its first record in `text`
--   offs, ins, insAt           the same links by the tier they lead into (Tier.InsOf)
-- Searches run backward and need only offs, ins and insAt, which data.ins has ready made. So `text` isn't unpacked
-- until something reads it, or Tier.Outs calls JoinsOut.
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

-- Turns a tile's links around, so a search can list the links into a tier without scanning nine nodes. Links are
-- grouped by the tier they lead into. Its slot is (row * WINDOW + column) * tiers per node + tier, where row and
-- column run from -1 to NODES (stored as 0 up), since links also leave the tile. Returns two texts:
--   offs   two bytes a slot, plus one slot at the end: how many links come before this slot's in `ins`
--   ins    two bytes a link: from tier * 16 + direction it was walked in (as in data.joins), ticks
-- A city tile has 6,000 links, so this makes two passes and no more. Their order within a slot doesn't matter: the
-- heap sorts them.
Tier.WINDOW = NODES + 2
do
	local counts, cursor, parts, slotOf = {}, {}, {}, {}
	-- The slot (from 1) a link leads into, by node * 16 + direction, for tier 0. Kept because working it out per
	-- record was most of the cost.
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
		local record = 0
		for at = 2, size - 2, 4 do
			local tiers, way, ticks = byte(text, at, at + 2)
			record = record + 1
			local slot = slotOf[record]
			local place = cursor[slot]
			cursor[slot] = place + 1
			parts[place * 2 + 1], parts[place * 2 + 2] = (tiers - tiers % many) / many * 16 + way, ticks
		end
		-- In pieces, because unpack can only return so many values at once.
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

-- Fills `list` with the data.joins links out of a key, as { to key, ticks, ... }. Returns how many entries. Older
-- entries past that stay in the list.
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

-- The same for the links into a key, as { from key, ticks, ... }.
-- With `search` and `tolls` (from Tier.Tolls), for a search that prefers roads, tollList[n] gets the cost of the
-- tier each link comes from: 1, or Tier.ROAD_OFF. n is the index of the link's ticks. Step has a copy of this
-- inline, so change them together.
function Tier.Ins(data, key, list, search, tolls, tollList)
	local tier = floor(key / Tier.SPAN)
	local node = key - tier * Tier.SPAN
	local row, col = floor(node / STRIDE), node % STRIDE
	local many, span = data.tiered or 4, Tier.SPAN
	-- A link is stored with the tile it leaves from, so at a tile's edge look in the next tiles too.
	local firstRow, lastRow = floor((row - 1) / NODES), floor((row + 1) / NODES)
	local firstCol, lastCol = floor((col - 1) / NODES), floor((col + 1) / NODES)
	local window = Tier.WINDOW
	local free = search and search.free
	local n = 0
	for tileRow = firstRow, lastRow do
		for tileCol = firstCol, lastCol do
			local joins = Tier.Joins(data, tileRow, tileCol)
			if joins then
				-- The slot, as in Tier.InsOf.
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
						-- The same rule as Tier.TollOf.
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

-- Returns a key's body number (0: a patch too small to have one), REACHED and LEAVES (see the flags above).
local function What(data, key)
	local what = Tier.What(data, key)
	return floor(what / BODY) % 16, floor(what / REACHED) % 2 == 1, floor(what / LEAVES) % 2 == 1
end

-- The same as one number, a "kind": body * 4, + 2 for REACHED, + 1 for LEAVES.
local function Kind(data, key)
	local body, reached, leaves = What(data, key)
	return body * 4 + (reached and 2 or 0) + (leaves and 1 or 0)
end

-- Whether you might be able to walk from one kind of ground to another. True can be wrong, false can't.
local function Walks(kind, toKind)
	local body = floor(kind / 4)
	if body ~= floor(toKind / 4) then return false end
	if body == 0 then return true end
	local reached, leaves = floor(kind / 2) % 2 == 1, kind % 2 == 1
	local toReached, toLeaves = floor(toKind / 2) % 2 == 1, toKind % 2 == 1
	-- Through the heart.
	if leaves and toReached then return true end
	-- Up to a height nothing climbs to, or out of a pit.
	if reached and not toReached then return false end
	if toLeaves and not leaves then return false end
	return true
end

-- Walks, for getting to or from a lift. Walks can't tell small patches (body 0) apart, so here they never connect.
-- Otherwise one lift ending on a patch would join every patch in the world to everything, and each search from a
-- rock would run to its limit.
local function Hops(kind, toKind)
	if kind < 4 and toKind < 4 then return false end
	return Walks(kind, toKind)
end
-- Whether there might be a route from one key to another, on foot or by lift. False is certain.
local function Joined(data, key, toKey)
	local toKind = Kind(data, toKey)
	if Tier.Reaches(data, Kind(data, key), toKind) then return true end
	-- A ride straight from this key, like a door's lever in a tunnel too small to be a body.
	local rides = data.liftOut and data.liftOut[key]
	for index = 1, rides and #rides or 0 do
		if Tier.Reaches(data, Kind(data, rides[index]), toKind) then return true end
	end
	return false
end
-- The same by kinds. data.liftKinds has the kinds at each lift's two ends, pair after pair. data.liftReach caches
-- the kinds you can get to from a kind.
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

-- Returns the row and column of the node a place is in, or of the nearest one with ground (within NEAR nodes).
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
-- The ground data has no lifts, because they move. They come from Data\Lifts.lua, and from rides noticed in play
-- (ShyWayDB.lifts, see "Riding a lift"). Each links its foot and its head both ways, and its seconds include the
-- wait.
-- T.data.lifts[world] = { footNorth, footWest, headNorth, headWest, seconds, ... }

local liftsKnown = 0           -- lifts learned this session. A change rebuilds the links

-- Builds a world's lift links, unless nothing changed:
--   data.liftsAt[key]  { from key, ticks, ... }, the rides that lead to a key
--   data.liftOut[key]  the keys its rides lead to
--   data.liftKinds     the kinds at both ends of each ride, for Tier.Reaches
-- Doors you can open are links too (Doors, below). One with a lever is a one-way link from the lever's side, for
-- anyone.
local function Lifts(world, data)
	local learned = T.Saved().lifts
	local shipped = T.data.lifts[world]
	local version = liftsKnown + (learned and #learned or 0) + (shipped and #shipped or 0) * 1000 + (Tier.doorsSerial or 0) * 1000000
	if data.liftsFor == version then return end
	data.liftsFor = version
	local at, any, kinds, out = {}, false, {}, {}
	local ground = Tier.GroundOf(world, data)
	-- Without heights (footUp, headUp), the foot is on the lowest floor there and the head on the highest.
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
	-- Older saves can hold rides that weren't lifts.
	for _, lift in ipairs(learned or {}) do
		if lift[1] == world and Tier.LiftAt(world, lift[2], lift[3]) then Join(lift[2], lift[3], lift[4], lift[5], lift[6]) end
	end
	local doors = T.data.doors and T.data.doors[world]
	for index = 1, doors and #doors - Tier.DOOR + 1 or 0, Tier.DOOR do
		if Tier.Opens(doors[index + 7], doors[index + 8]) then
			Join(doors[index], doors[index + 1], doors[index + 3], doors[index + 4], doors[index + 6], doors[index + 2], doors[index + 5])
		elseif doors[index + 9] > 0 then
			-- From the lever's side only.
			local from = doors[index + 9] == 1 and index or index + 3
			local to = doors[index + 9] == 1 and index + 3 or index
			Join(doors[from], doors[from + 1], doors[to], doors[to + 1], doors[index + 6] + Tier.LEVER, doors[from + 2], doors[to + 2], true)
		end
	end
	data.liftsAt, data.liftKinds, data.liftReach, data.liftOut = any and at or nil, any and kinds or nil, {}, any and out or nil
end

-- Doors ------------------------------------------------------------------------------------------
-- Locked doors, like the gates between Loch Modan and the Searing Gorge, are walls in the ground data. If you have
-- the key or enough Lockpicking, Lifts links the two sides.
-- T.data.doors[world] has 12 numbers a door: north, west and height of one side, the same for the other side,
-- seconds to get through, key item, Lockpicking needed (0: can't be picked), which side has a lever (1, 2, or 0),
-- the lever's north and west. T.data.picking is the Lockpicking skill line.
Tier.DOOR = 12
Tier.LEVER = 5                 -- seconds to reach a lever and pull it
Tier.doorsSerial = 0           -- goes up when the doors you can open change
Tier.doorsHeld = nil           -- [key item] = you have it, picking = your skill, as of the last Tier.Doorways

function Tier.HasKey(item)
	if C_Item.GetItemCount(item) > 0 then return true end
	local ring = Enum.BagIndex.Keyring
	for slot = 1, C_Container.GetContainerNumSlots(ring) do
		if C_Container.GetContainerItemID(ring, slot) == item then return true end
	end
	return false
end

-- Returns your Lockpicking with bonuses.
function Tier.Picking()
	local line = T.data.picking
	local info = line and C_SkillInfo.GetSkillLineInfoByID(line)
	if not info then return 0 end
	return (info.rank or 0) + (info.modifier or 0)
end

function Tier.Opens(key, pick)
	local held = Tier.doorsHeld
	return held ~= nil and (held[key] == true or (pick > 0 and held.picking >= pick))
end

-- Checks your keys again, and your Lockpicking if `skills`. Returns true if the doors you can open changed. The
-- caller then sends SHY_TERRAIN "moves".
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

-- Returns the doors you can open as one number, one bit a door.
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

-- Whether there's a lift at a place. Without this check, walking down into a mine once counted as a ride.
-- T.data.liftRooms[world] has four numbers a lift: lowest and highest north, lowest and highest west. Without that
-- data, every place passes.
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
-- With Slow Fall, Levitate or Walk on Air, a route can go down a cliff. T.data.falls (Data\Falls.lua):
--   spells  { spell, seconds it lasts, level learned, reagent, cooldown, spells that waive the reagent, 1 if you
--           can steer on the way down }
--   water   the spells that let you walk on water, laid out the same
--   speed   yards a second you fall while it lasts
--   safe    yards you may fall after it ends, for up to a quarter of your health
-- The drops themselves are in data.falls (DropsTo).
local FALL = 10                -- a direction meaning "drop off the cliff". search.via has where to
Tier.FALL_MARGIN = 0.9         -- plan on only this much of a spell's duration
-- The deepest drop you can take now in yards (0: none), and the spell for it. The "set" ones hold what T.SetFall
-- forced, if anything.
local fallDeep, fallSpell, fallSet = 0, nil, nil
-- The same for drops you have to steer, because they land close under the cliff or something is in the way.
local glideDeep, glideSpell, glideSet = 0, nil, nil
-- Whether you can walk on water now, so a route may cross a lake at running speed.
local waterOn, waterSpell, waterSet = false, nil, nil
local WATER = 4.7222 / 7       -- swimming speed over running speed: turns a swum link's ticks into walked ones
-- Ghosts take no fall damage, so they can take every drop that doesn't need steering. More yards than any in the data.
Tier.GHOST_FALL = 512
-- The ticks a ghost needs for a drop between two nodes. The ticks in the data are for slowed falls. A ghost falls at
-- full speed (19.3 yards a second squared), but never counts as faster than running the same distance, because Guess
-- must stay the lowest possible cost.
function Tier.GhostTicks(from, to, depth)
	local _, row, col = Tier.Node(from)
	local _, toRow, toCol = Tier.Node(to)
	return max(ceil(sqrt(2 * depth / 19.3) * 4), ceil(sqrt((row - toRow) ^ 2 + (col - toCol) ^ 2) * PACE))
end

-- Whether you can cast a spell now: you know it, have the reagent or don't need it, and it's off cooldown.
-- `cooldown` is the one in the data. In combat the game can keep a cooldown secret, so use what it does say, or
-- else the last answer. Every change drops searches, so the global cooldown must not count as one.
local Usable
do
	local last = {}          -- [spell] = the last answer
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
				-- Check again when it ends, since the game doesn't always say which spell is ready.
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

-- Returns the deepest drop you can take now and its spell, then the same for drops you steer.
local function FallDeep()
	local falls, deepest, by, glide, glider = T.data.falls, 0, nil, 0, nil
	-- Whether you know such a spell at all, ready or not. Searches only note the drops they pass if so (Step).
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

local function WaterWalk()
	if waterSet ~= nil then return waterSet, nil end
	for _, each in ipairs(T.data.falls.water or {}) do
		if Usable(each[1], each[4], each[6], each[5]) then return true, each[1] end
	end
	return false, nil
end

-- Returns the drops that land at a key: a list, and its first and last entry to read. Four values a drop: from key,
-- yards down, ticks, whether you have to steer. `index` is the key's tile, if the caller has it.
--
-- data.falls has six bytes a drop, stored with the tile it lands in: the landing node, from tier * data.tiered + to
-- tier, rows + 128 and columns + 128 back to where you jump, depth, ticks. Depth is in steps of four yards, + 128 if
-- you have to steer. Ground without tiers has data.drops, the same minus the tiers byte.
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
				-- One list for the whole tile. The first pass counts each landing's entries, the second fills them in.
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
				-- open[landing] is now its first entry * DROP_RUN + where its last drop begins.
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

function Tier.DeepHolds(pass, skip, dropping, limit)
	if pass and not (dropping and pass <= limit) then return false end
	return not (skip and dropping and skip <= limit)
end
-- Whether a search is still right now that you can drop `deep` yards, and `glide` steering. It is if every drop it
-- took is still allowed and every one it skipped still isn't. Searches note the deepest taken (uPass, or gPass for
-- steered ones) and the shallowest skipped (uSkip, gSkip). One without notes has to start over.
function Tier.Deep(search, deep, glide)
	if not search.noted then return false end
	local dropping = deep > 0 or glide > 0
	return Tier.DeepHolds(search.uPass, search.uSkip, dropping, deep)
		and Tier.DeepHolds(search.gPass, search.gSkip, dropping, glide)
end

-- The search --------------------------------------------------------------------------------------
-- A* backward, from the goals to whoever asks. A search is kept with everything it found, so it can answer for any
-- node it has finished. For another node it's re-aimed there (Steer) and carries on.

-- Returns the fewest ticks it could take between two nodes. It must never be too high, or the route found may not
-- be the quickest. So it allows for places being closer than their nodes (SLACK) and for links rounded down (PACE).
local function Guess(row, col, toRow, toCol)
	local far = sqrt((row - toRow) ^ 2 + (col - toCol) ^ 2) - SLACK
	return far > 0 and floor(far * PACE) or 0
end

-- A binary heap, lowest entry first, heap.n entries. Step and CloseStep pop it inline.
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

-- CostAt and SetCost read and write a search's number for a node (see KEPT). Step and Steer have them inline.
-- The numbers are in chunks of NODES slots, one per row of a tile's nodes on a tier, false where there's none. The
-- slot is key % NODES + 1, and the chunk is at key - slot. A missing chunk reads as the shared Tier.EMPTY, so a
-- write has to get a real one first.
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
-- Chunks, heaps and the tables around them are pooled. A dropped search gives its tables back a frame later, as
-- something may still be reading it. MOST chunks are kept, about 1.3 MB.
Tier.pool = { n = 0, kits = {}, cooling = {}, MOST = 4096, made = 0 }
Tier.KITS = 16
Tier.EMPTY = {}
for slot = 1, NODES do Tier.EMPTY[slot] = false end
Tier.ROWS = { __index = function() return Tier.EMPTY end }
-- What a dropped search points to once its tables are back in the pool. Never write to these.
Tier.DEAD_CHUNKS, Tier.DEAD_HEAP, Tier.DEAD_EMPTY = setmetatable({}, Tier.ROWS), { n = 0 }, {}
-- The offset from a node's record to its neighbor's, by direction.
Tier.AT = {}
for way = 1, 8 do Tier.AT[way] = (ROW[way] * NODES + COL[way]) * RECORD end
function Tier.Chunk(search, key)
	local pool, chunk = Tier.pool, nil
	if pool.n > 0 then
		chunk = pool[pool.n]
		pool[pool.n] = nil
		pool.n = pool.n - 1
	else
		-- Full size right away, because growing it would leave as much garbage again.
		chunk = table.create(NODES)
		for slot = 1, NODES do chunk[slot] = false end
		pool.made = pool.made + 1
	end
	search.chunks[key] = chunk
	return chunk
end
-- Returns tables for a new search: chunks, heap, via, steered. The largest set goes first, to save growing one.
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
function Tier.Unlend(search)
	if search.cooledAt then return end
	search.cooledAt = GetTime()
	local cooling = Tier.pool.cooling
	cooling[#cooling + 1] = search
end
-- Clears a dropped search's tables and returns its chunks to the pool, stopping when debugprofilestop() reaches
-- `till`. Returns true once it's all done. A long search has thousands of chunks, too many for one frame.
Tier.GIVEN = 64                -- entries between looks at the clock
function Tier.Back(search, till)
	local pool, map, every = Tier.pool, search.chunks, Tier.GIVEN
	local given = 0
	for key, chunk in next, map do
		given = given + 1
		if given % every == 0 and debugprofilestop() >= till then return false end
		map[key] = nil
		if pool.n < pool.MOST then
			-- All NODES slots. Written out, it takes half as long as a loop.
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
-- Returns the tables of searches dropped in earlier frames to the pool, for up to `ms`. True once none are left.
Tier.COOL_MS = 1
function Tier.Cool(ms)
	local pool = Tier.pool
	local cooling, now = pool.cooling, GetTime()
	local index, till = 1, debugprofilestop() + (ms or Tier.COOL_MS)
	while cooling[index] do
		local search = cooling[index]
		if search.cooledAt ~= now then
			if not Tier.Back(search, till) then return false end
			-- Sorted by size, largest last. Past KITS, the smallest goes.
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
-- Iterates over a search: for key, number in Tier.Costs(search).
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
-- Returns the ticks from a node to the goal if the search has finished that node, else nil.
local function Known(search, node)
	local have = CostAt(search, node)
	if have and have % 2 == 1 then return floor(have / KEPT) end
end

-- Sure returns the same, but only if no quicker route can turn up. Between nodes whose places are very close, Guess
-- can drop faster than the link's ticks, so a node finished while the search was aimed elsewhere may still improve.
-- It's sure once the search is done, or once it's aimed at the node and nothing left on the heap ranks lower.
-- search.sure remembers the proven nodes. Only Pocket.Enter can undo that, and it clears them.
Tier.SURE_MOST = 512           -- most to remember per search. Past that they're cleared and proven again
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

-- Whether a search still has work to do for the key it's aimed at.
local function Wanted(search)
	return search.toKey ~= nil and not search.done and not search.far and not Sure(search, search.toKey)
end

-- Looks at up to `nodes` more nodes, or until debugprofilestop() reaches `till`.
-- This is the hot loop. Calls cost far more than arithmetic in the game, so CostAt, SetCost, Push, Guess, Tier.Ins
-- and Tier.Toll are inlined, `hn` stands in for heap.n, and x - x % 1 replaces floor. Change them together.
-- A link is skipped early if even its lowest possible cost can't beat what's stored. Roads only add cost, but
-- walking on water can lower it to 1.
local function Step(search, nodes, till)
	local data, chunks, heap = search.data, search.chunks, search.heap
	local toRow, toCol = search.toRow, search.toCol
	local target = search.toKey
	local reach = search.reach or MOST
	local tierSpan, join, joined, window, many = Tier.SPAN, Tier.JOIN, data.joins ~= nil, Tier.WINDOW, data.tiered or 4
	local roads, free, roadOff = search.roads, search.free, Tier.ROAD_OFF
	local fr, fc, fr2 = free and free.r, free and free.c, free and free.r2
	local tolls = roads and Tier.Tolls(search)
	local deep, glide = search.fall, search.glide
	local dropping = (deep > 0 or glide > 0) and (data.falls or data.drops) ~= nil
	-- Drops too deep to take now are still noted, for Tier.Deep.
	local hasDrops, dropsOpen = (data.falls or data.drops) ~= nil and (dropping or search.noted == true), data.dropsOpen
	local water, via = search.water, search.via
	local byte, sqrt, max, Record, TollTile, What = byte, sqrt, max, Record, Tier.TollTile, Tier.What
	local ROW, COL, BACK, KEPT, SPAN, STRIDE, SLACK, PACE = ROW, COL, BACK, KEPT, SPAN, STRIDE, SLACK, PACE
	local AT, EMPTY = Tier.AT, Tier.EMPTY
	-- A walled search never steps on ground with a danger code of search.wall or more (Tier.DangerTile). Past
	-- search.limit ticks, its route is too long to be worth it (Tier.Guarded).
	local wall, calm, DangerTile = search.wall, search.calm, Tier.DangerTile
	local cr, cc, cr2 = calm and calm.r, calm and calm.c, calm and calm.r2
	local walls = wall and Tier.Dangers(search)
	local limit = search.limit and (search.limit + 1) * SPAN
	local hn = heap.n
	local looked = 0
	-- If the target is finished already, the rank the heap must reach to prove it (Sure).
	local sureAt
	if target and search.ranked == target then
		local have = CostAt(search, target)
		if have and have % 2 == 1 then sureAt = (have - have % KEPT) / KEPT * SPAN end
	end
	-- Only unpacking a tile is slow enough to check the clock for.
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
		-- Pop.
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
			-- Most neighbors are in the same tile, so they're read from its text without a lookup.
			local tile0, at0, index0 = Record(data, row, col)
			local wall0 = wall and tile0 and (walls[index0] or DangerTile(search, index0))
			local wet = false
			if water then wet = What(data, node) % 2 == SWUM end
			local toll, tollTile0
			if roads then
				if tile0 then
					-- What the bits mean is at Tier.TollTile.
					tollTile0 = tolls[index0] or TollTile(search, index0)
					local tier, bits = (node - base) / tierSpan, byte(tollTile0, at0 / RECORD + 1)
					local baseFree = fr and ((row - fr) * (row - fr) + (col - fc) * (col - fc) <= fr2) or (not fr and free[base])
					toll = (baseFree or (tier == 0 and bits % 2 == 1) or (tier > 0 and (floor(bits / 2) % 2 == 1 or floor(bits / 2 ^ (1 + tier)) % 2 == 1)))
						and 1 or roadOff
				else
					toll = Tier.Toll(search, node)
				end
			end
			-- Tier 0: the links from the neighbors' tier 0.
			if node == base then
				-- lc is the neighbor's slot in its chunk. If `inside`, all eight are in the same tile.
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
						local back = BACK[way]
						local link = byte(tile, at + 2 + back)
						if link > 0 then
							local next = nr * STRIDE + nc
							local key = next - lc
							local chunk = chunks[key]
							local had = chunk[lc]
							-- A finished node is opened again if a quicker route from it turns up (see Sure).
							if not had or (sofar + (water and 1 or link) + 1) * KEPT <= had then
								if tile == tile0 and byte(tile0, at + 1) == NO_NODE then link = 0 end
								-- Walking on water: a swum link at running speed, or half of it if one end is on land.
								if water and link > 0 then
									local wetThere = byte(tile, at + 2) % 2 == SWUM
									if wet or wetThere then link = max(1, floor(link * ((wet and wetThere) and WATER or (1 + WATER) / 2) + 0.5)) end
								end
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
									-- Push.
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
			-- The data.joins links.
			if joined then
				local into, intoToll = Tier.into, Tier.intoToll
				-- Away from the tile's edge all of them are in this tile, so they're read here if it's unpacked.
				-- Otherwise Tier.Ins lists them (`listed`).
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
			-- Lifts and doors that lead here.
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
			-- Drops that land here. Most nodes have none, so check before calling DropsTo.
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
							local reached = sofar + (search.ghost and Tier.GhostTicks(next, node, depth) or falls[index + 2])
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
			if node == target then
				if search.ranked == target then Tier.Proven(search, target) end
				break
			end
			if search.spent + looked >= reach then
				search.far = true
				-- Remember which limit it was too far for. A later ask may have a larger one (Steer).
				if target then
					local farFrom = search.farFrom
					if not farFrom then
						farFrom = {}
						search.farFrom = farFrom
					end
					farFrom[target] = reach
				end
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

-- Tier.Spend remembers where a search gave up after LONG nodes, by its goal. Asking for the same goal from within
-- AGAIN nodes of there is "far" right away. Otherwise walking along would start a new search of 200,000 nodes at
-- every step. It's kept outside the search, which may be dropped and started again.
Tier.AGAIN = 30
Tier.spent = { n = 0 }         -- [search.key] = { row =, col = }
function Tier.Spend(search, row, col)
	local spent = Tier.spent
	local at = spent[search.key]
	if not at then
		-- There are rarely more than a few.
		if spent.n >= 64 then
			wipe(spent)
			spent.n = 0
		end
		at = {}
		spent[search.key], spent.n = at, spent.n + 1
	end
	at.row, at.col = row, col
end
-- For when lifts, falls or the roads setting change, since "far" may no longer be true.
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
-- Aims a search at another key and re-sorts its heap for that. Each key gets MOST nodes, until the search has looked
-- at WORN in all. For a route being followed (search.leading, set per ask) both limits are LONG, so a key that was
-- too far for a normal ask may still be reached. If it's too far, the heap stays sorted for search.ranked.
local function Steer(search, key)
	if search.toKey == key then return end
	search.toKey, search.steeredAt = key, GetTime()
	search.spent = 0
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
	-- A node can be on the heap more than once. Storing its number as -1 - have marks it as done, until the next loop.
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

-- Cuts a heap to its first n entries and puts those in order.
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

local searches, count = {}, 0  -- by search.key: a number for one goal, a text for several or for special searches
local byGoals = setmetatable({}, { __mode = "k" })   -- the same by the caller's goals table
local pending = {}             -- [search] = true while it has work left
local closePending = {}        -- [job] = true for close-up searches with work left
local CloseStep
-- Pockets: places the nodes have no route to, reached floor by floor (see "Pockets" below).
--   ROUND: how many nodes around a place to look for ways in. MOST: floors to look at before giving up.
--   WAYS: most ways in to keep. SPARE: keep one if it's within this many 64ths of a second of the quickest.
local Pocket = { ROUND = 6, SPARE = 10 * 64, WAYS = 6, MOST = 20000, ins = {}, kept = 0, pending = {}, places = {}, fixed = {}, fine = {},
	rode = {} }
local driver = CreateFrame("Frame")
driver:Hide()

local function Drop(search)
	searches[search.key] = nil
	pending[search] = nil
	if search.job then closePending[search.job] = nil end
	if search.plant then Tier.Halt(search.plant) end
	search.dropped = true
	count = count - 1
	Tier.Unlend(search)
	-- Tier.Tell asks waiters again, which can drop searches. Then only wake them for one they were waiting on.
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

-- Drops searches until there's room for one more. Returns false if all of them were asked for within IDLE seconds.
-- With `lead`, for a route being followed, it always makes room.
local function Room(lead)
	local held, now = 0, GetTime()
	for _, search in pairs(searches) do held = held + search.looked end
	while count >= SEARCHES or held >= HELD do
		-- Walled searches go first, then those with no work left. Ones still working go only for `lead`.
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

local nowhere = {}             -- [key] = true for goals with no ground under them
local frame, spent             -- the current frame's GetTime(), and the milliseconds it has spent on asks
-- When there's no room for a search, the answer is "working" and the caller asks again. After WAIT seconds of that
-- the search is let in anyway. `by` has when each key was first refused (cleared past KEPT), `first` the earliest.
Tier.Room = { WAIT = 1, KEPT = 64, by = {}, n = 0 }
-- Starts a search for goals ({ north, west, ... }). Returns nil if none has ground under it, or if it can't start
-- yet (Tier.refused).
--   level  the goals are on this level but their nodes have no tier on it, so they're reached like pockets
--          (Pocket.Split)
--   on     only count tiers on this level (Tier.Goals)
--   up     the goal's height in yards
--   free   Tier.Free's result for the same goals, if there is one already
local function Begin(data, key, goals, lead, level, world, on, up, free)
	if nowhere[key] then return nil end
	-- This frame may only look up existing searches (T.AskWay).
	if Tier.lookOnly == GetTime() then
		Tier.refused = true
		return nil
	end
	local wait = Tier.Room
	local since = wait.by[key]
	-- Tier.now means the caller needs the answer on the spot.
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
		noted = Tier.mayFall == true, ghost = Tier.dead == true }
	local kept = Tier.Kept()
	local shipped = Tier.RoadsOf(world, data)
	local roads = kept and shipped
	-- The mob levels for your faction (see Roads), nil if the world has none.
	local side = shipped and shipped.levels and shipped.levels[UnitFactionGroup("player") or ""]
	if side and next(side) == nil then side = nil end
	-- "auto" and "high" only keep to roads where mobs are dangerous. Without levels, "auto" does it everywhere and
	-- "high" nowhere.
	local lives = roads and kept ~= "always" and side
	if roads and (lives or kept ~= "high") then
		free = free or Tier.Free(data, goals)
		search.roads, search.free = roads, free
		-- search.me is the mob level that counts as dangerous.
		if lives then search.lives, search.me = lives, Tier.Danger(kept) end
	end
	-- For Tier.Guarded. dangerFloor is the worst danger any goal is in. Ghosts have nothing to fear.
	if side and not Tier.dead then
		local mine = Tier.Level() or 1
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
	-- Placing the goals can take longer than a frame, when a city's floors are read for the first time. It then goes
	-- on over the next frames, and the search answers "working".
	search.plant = { fn = Tier.Sow, after = Tier.Sown, failed = Tier.Unsown, search = search,
		goals = search.begun and search.begun.goals or { unpack(goals) }, level = level, on = on, up = up,
		ground = world and Tier.GroundOf(world, data) }
	searches[key] = search
	count = count + 1
	stats.searches = stats.searches + 1
	Rinsing.Arm()
	Tier.begun = (Tier.begun or 0) + 1
	search.serial = Tier.begun
	Tier.Run(search.plant, Tier.now)
	if search.nowhere then return nil end
	return search
end

-- Places a search's goals: on the tiers Tier.Goals gives, and in search.off if they may be pockets. search.off has
-- five values a goal: its number, north, west, row, column. Runs in a coroutine (Tier.Run) and may pause.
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
			-- The heart doesn't lead to any of its tiers, so it may need a pocket's way in.
			if not reached then
				local off = search.off or {}
				search.off = off
				off[#off + 1], off[#off + 2], off[#off + 3], off[#off + 4], off[#off + 5] = (index + 1) / 2, goals[index], goals[index + 1], row, col
			end
		end
	end
end

-- After Sow. Drops the search if no goal had ground.
function Tier.Sown(plant)
	local search = plant.search
	search.plant = nil
	if search.heap.n == 0 and not search.off then
		nowhere[search.key], search.nowhere = true, true
		stats.searches = stats.searches - 1
		Drop(search)
	end
end
-- After an error in Sow.
function Tier.Unsown(plant)
	local search = plant.search
	search.plant, search.nowhere = nil, true
	Drop(search)
end

-- Slow jobs run as tasks in coroutines, so they can pause (Tier.Pause) and carry on at the next ask or in T.Work.
-- A task has fn(task), after(task) for when it's done, and failed(task) for after an error. A planter is a coroutine
-- that runs one task after another. It has a separate copy of Pocket.Joined's scratch tables, since a paused task may
-- still be using them. Tier.turns[task] = true while a task is paused.
Tier.planters, Tier.turns, Tier.taskList, Tier.closeList = {}, {}, {}, {}
function Tier.ByOrder(a, b) return a._seq < b._seq end
Tier.PLANT_LEAST = 0.5               -- ms a task gets per ask, even if the frame's time is used up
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
-- Pauses the running task if its time is up. Does nothing outside one.
function Tier.Pause()
	local till = Tier.plantTill
	if till and debugprofilestop() > till then coroutine.yield(false) end
end
-- Runs a task until debugprofilestop() reaches `till`. By default it gets what's left of NOW this frame, but at least
-- task.least or PLANT_LEAST ms. `now` runs it to the end. Returns true once the task is done.
function Tier.Run(task, now, till)
	if task.over then return true end
	local planter = task.planter
	if not planter then
		local planters = Tier.planters
		planter = planters[#planters] or Tier.Planter()
		planters[#planters] = nil
		task.planter = planter
	end
	-- The task asked for itself while running.
	if coroutine.status(planter.thread) ~= "suspended" then
		Tier.waitTask = task
		return false
	end
	local clock = GetTime()
	if clock ~= frame then frame, spent = clock, 0 end
	-- Paused, and no time left for it this frame. T.Work will carry on.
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
		-- The error ended the coroutine, so don't reuse this planter.
		task.failed(task)
		geterrorhandler()(done)
		return true
	end
	Tier.planters[#Tier.planters + 1] = planter
	task.after(task)
	return true
end
-- Cancels a task. Its planter is stuck in the middle, so it's thrown away too.
function Tier.Halt(task)
	task.over, task.planter = true, nil
	Tier.turns[task] = nil
end

local one = {}
-- Returns the search for a goal, or for a table of goals in `a`. Starts one if there is none, unless `kept`.
-- nil: no ground there, or not yet (Tier.refused). `level` and `up` say which floor a single goal is on.
local function SearchFor(world, a, b, lead, level, up, kept)
	local data = T.data.nodes[world]
	if not data then return nil end
	-- Changed lifts, doors, water walking or road settings make this world's searches wrong.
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
		-- Only the fall depth changed. Most searches never met a drop it matters for, and are kept.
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
	-- split: no tier of the node is on that level or height, so the goal is reached like a pocket.
	local split = level ~= nil and Pocket.Split(world, data, a, b, level)
	-- nil: the floors there are still being read.
	if split == nil then
		Tier.refused = true
		return nil
	end
	if not split and up then
		local look = Pocket.SplitUp(world, data, a, b, up)
		if look then split, level = true, look end
	end
	-- Pass the level on even if every tier is on it. Two of them can still be a cliff and the lake below, and
	-- Tier.Goals sorts that out.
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
	if search then search.world, search.north, search.west, search.up = world, a, b, up end
	return search
end

-- Returns the row, column and key of the place asked from. The last one is cached, as many asks a frame share it.
local fromData, fromNorth, fromWest, fromRow, fromCol, fromKey, fromStood, fromOn
local function From(data, north, west, world)
	local ground = world and Tier.GroundOf(world, data)
	local stood_ = ground and Tier.stood[ground]
	-- The same spot can be on another tier once it's known which floor you're on.
	local on = Tier.rider.floor
	if fromData ~= data or fromNorth ~= north or fromWest ~= west or fromStood ~= stood_ or fromOn ~= on then
		fromData, fromNorth, fromWest, fromStood, fromOn = data, north, west, stood_, on
		fromRow, fromCol = Stand(data, north, west)
		fromKey = fromRow and Tier.At(data, ground, fromRow, fromCol, north, west)
	end
	return fromRow, fromCol, fromKey
end

-- Returns the next key on the route. `way` is the direction stored for `node`.
local function Onward(search, node, way)
	if way == LIFT or way == FALL or way == Tier.JOIN then return search.via[node] end
	return node + ROW[way] * STRIDE + COL[way]
end

-- Returns the number of the goal a node's route ends at.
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

-- Works out how long it takes from a place. Returns one of:
--   seconds, goal, search, key [, out]   the search and key to draw the route from. `out`: from Pocket.Out
--   nil, "working"
--   nil, "far", least seconds            too long to work out
--   nil                                  no route
-- `wait` works it out on the spot. `key` is the key to start from, if the caller knows it.
local function Answer(search, north, west, wait, key)
	if search.plant and not Tier.Run(search.plant, wait) then return nil, "working" end
	if search.nowhere then return nil end
	local data = search.data
	local row, col, node = From(data, north, west, search.world)
	if key then row, col, node = floor(key % Tier.SPAN / STRIDE), key % STRIDE, key end
	if not row then return nil end
	-- You could be on one of several floors. Take the quickest, once all of them are known.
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
	if Tier.wanting then search.wanted = search.asked end   -- someone passed `done` (Tier.Wanted)
	local ticks = Sure(search, node)
	if not ticks and not Known(search, node) then
		if search.joinedNode ~= node then
			-- Joined doesn't know about drops, so if you can slow a fall, assume there's a route.
			search.joinedNode, search.joined = node, (search.fall > 0 or search.glide > 0) and (data.falls or data.drops) ~= nil
			for goal in pairs(search.goalAt) do
				if search.joined then break end
				if Joined(data, node, goal) then
					search.joined = true
					break
				end
			end
		end
		-- The nodes have no route. The goal may be a pocket with a way in, or you may be standing in one with a way
		-- out. Sealed places have no way in to look for.
		if not search.joined or search.done then
			local entered = not Tier.SealedOf(search) and Pocket.Enter(search, wait)
			if entered == "working" then return nil, entered end
			if entered then return Answer(search, north, west, wait, key) end
			local seconds, state, more, at, out = Pocket.Out(search, north, west, row, col, wait, node)
			if seconds or state then return seconds, state, more, at, out end
			-- Then you're probably on another floor than we thought.
			return Tier.Stranded(search, north, west, wait, key)
		end
	end
	if not ticks then
		Steer(search, node)
		if wait then
			while Wanted(search) and (search.leading or search.spent < MOST) do Step(search, 256) end
		else
			-- All asks in a frame share NOW milliseconds.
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
		-- A followed route may have given this search the LONG limit. A normal ask still stops at MOST.
		local far = search.far or (not search.leading and (search.reach or MOST) > MOST and search.spent >= MOST)
		-- Out of nodes, so settle for a route that may not be the quickest.
		if not ticks and far then ticks = Known(search, node) end
		if not ticks then
			-- Try the pocket's ways in or out again now that the search is over.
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
			-- While you walk, a neighbor is often finished before this node is. Go by way of the best one, if nothing
			-- left on the heap could beat that.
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
			Tier.waitOn, Tier.waitOnKey = search, node
			return nil, "working"
		end
	end
	return Tier.Seconds(search, node), GoalFrom(search, node), search, node
end

-- Returns the worst danger code (Tier.DangerAt) on the route from a node to its goal. Cached per node.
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

-- Returns a copy of this search that treats ground with danger `code` or worse as walls, or nil if it can't start.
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

-- Answer, but avoiding ground with mobs far above your level (Tier.WEIGH_ABOVE). If the quickest route crosses some,
-- it looks for one route around, and takes it if it isn't too long (Tier.Limit). Returns the search the answer is
-- from, then what Answer returns. With `wait`, the quickest route is the answer until the way around is known.
function Tier.Guarded(search, north, west, wait, key)
	local seconds, state, more, node, out = Answer(search, north, west, wait, key)
	if not seconds or not search.danger or not node or Tier.dead then return search, seconds, state, more, node, out end
	local worst = Tier.Worst(search, node)
	-- Avoid the deadly ground if there is any, else the merely dangerous. Never wall ground like what you're on now.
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

-- Unfinished work, a little each frame (T.Work). Searches take turns of SLICE nodes, so two long ones can't hold up a
-- short one.
local news, told = false, 0    -- SHY_TERRAIN "found" is due, and when it was last sent
T.STALE = 15                   -- seconds since the last ask before a search is paused
T.SLICE = 64
Tier.queue = {}
-- Whether `a` goes before `b`: the route being followed first, then the one asked or started last. `asked` ignores
-- the route being followed.
function Tier.Sooner(a, b, asked)
	if not asked and (a.lead or false) ~= (b.lead or false) then return a.lead == true end
	if a.asked ~= b.asked then return a.asked > b.asked end
	return (a.serial or 0) > (b.serial or 0)
end
-- A search someone got "working" from is done.
function Tier.Told(search)
	search.waited = nil
	news = true
	Tier.newsFrom[search.world or search.data] = true
	Tier.settled = true
end
-- For Trail.lua, when a route is known or given up on. Sends SHY_TERRAIN with the next batch.
function Tier.Settled(world)
	news = true
	Tier.newsFrom[world] = true
end
Tier.newsFrom = {}
-- Returns the unfinished search for the route being followed, or nil. With several, the one asked for last.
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
-- While a wanted search is going, queued asks may use only ASKS of the frame's time. They used to take all of it, and
-- the search never moved. Tier.waited is whether there was one in the last frame. Tier.held is scratch space.
Tier.held, Tier.ASKS, Tier.waited = {}, 0.5, false
-- Whether someone who passed `done` is waiting on a search. It then gets the full share, like a followed route.
function Tier.Wanted(search, now)
	return search.wanted ~= nil and now - search.wanted <= Tier.WAIT
end
-- Whether the followed route has no line to show yet. It then gets the whole frame, for up to ALONE seconds.
Tier.ALONE = 5
function Tier.Alone(focus, now)
	return focus ~= nil and focus.toKey ~= nil and focus.steeredAt ~= nil and now - focus.steeredAt <= Tier.ALONE
		and not Known(focus, focus.toKey)
end
-- One frame's work, in milliseconds:
--   ms     for the followed route (Tier.Focus) and wanted searches
--   spare  for everything else, out of `ms`
--   most   for the followed route while it's alone (Tier.Alone)
-- `spare` and `most` default to `ms`. Returns the share it used and the time the work took, without listeners.
function T.Work(ms, spare, most)
	spare = spare and spare < ms and spare or ms
	local began = debugprofilestop()
	local now, n, queue, Sooner = GetTime(), 0, Tier.queue, Tier.Sooner
	Tier.wanting = nil   -- an ask that failed may have left it set
	-- One tile of bends a frame at most, or it adds up to a hitch.
	local readBends = false
	if next(Tier.bendsWanted) ~= nil then
		Tier.ReadBends(0)
		readBends = true
	end
	-- Unfinished journeys and paused tasks count as wanted too.
	local waited = next(Tier.goOn) ~= nil or (next(Tier.turns) ~= nil and next(Tier.waiting) ~= nil)
	for search in pairs(pending) do
		if Tier.Wanted(search, now) and Wanted(search) then
			waited = true
			break
		end
	end
	Tier.waited = waited
	if Tier.asks.queued > 0 then Tier.AsksWork(waited and ms * Tier.ASKS or ms, spare, began, readBends) end
	if Tier.pool.cooling[1] then Tier.Cool(max(0, began + spare - debugprofilestop())) end
	-- Paused tasks. Copied to a list first, since running one can start another.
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
	-- An error last time may have left searches in it.
	wipe(queue)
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
	-- `wanted`: something a waiter needs is unfinished, be it a search, a close-up or a pocket.
	local wanted = false
	for index = 1, n do
		if Tier.Wanted(queue[index], now) then wanted = true end
	end
	for job in pairs(closePending) do
		if Tier.Wanted(job.search, now) then wanted = true end
	end
	for job in pairs(Pocket.pending) do
		local search = searches[job.key]
		if search and Tier.Wanted(search, now) then wanted = true end
	end
	local alone = Tier.Alone(focus, now)
	if alone then spare, wanted, ms = 0, false, most and most > ms and most or ms end
	local share = (focus or wanted) and ms or spare
	-- The queue's order: the rest, wanted searches, the followed route. One slice of the larger share can use up
	-- `spare`, so the rest have to go first or they'd get nothing.
	if focus and spare < ms then
		for index = 1, n - 1 do
			if queue[index] == focus then
				table.remove(queue, index)
				queue[n] = focus
				break
			end
		end
	end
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
		-- Start with a different one each frame, as one slice can use up a short frame.
		local count = #held
		Tier.turn = (Tier.turn or 0) + 1
		for index = 1, count do queue[at + index] = held[(index + Tier.turn) % count + 1] end
		for index = 1, count do held[index] = nil end
		-- The followed route gets its turn at the front too.
		if count > 0 and queue[n] == focus and Tier.turn % (count + 1) == 0 then
			table.remove(queue, n)
			table.insert(queue, at + 1, focus)
		end
	end
	-- Smaller slices for a short share, so they don't run far past it.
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
				-- One look at the clock per slice: it ends this one and starts the next.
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
	local laps = Tier.laps
	local mark = debugprofilestop()
	laps.searches:Lap(mark - began)
	-- Close-up searches.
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
	-- Pockets. A new way in or out changes how long routes take, so it's news.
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
	if next(Tier.goOn) ~= nil then
		-- Each gets at least GO_ON of the share, or a journey can't plan while a trail is being worked out. Later
		-- frames pay back what that runs over (Tier.debt).
		for fn in pairs(Tier.goOn) do
			if not fn(max(share - (debugprofilestop() - began), share * Tier.GO_ON)) then Tier.goOn[fn] = nil end
		end
	end
	if not readBends and next(Tier.bendsWanted) ~= nil then
		local left = share - (debugprofilestop() - began)
		if left > 0 then Tier.ReadBends(0) end
	end
	local worked = debugprofilestop() - began
	stats.ms = stats.ms + worked
	-- Ask waiters again if something they may wait on has settled. Leave it for the next frame if this one is full, but
	-- only once.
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
	-- Keep running until dropped searches are cleaned up and refused ones got their turn.
	if Tier.pool.cooling[1] then more = true end
	if room.first ~= nil and next(Tier.waiting) ~= nil then more = true end
	if not more then driver:Hide() end
	if news and (not more or GetTime() - told >= Tier.NEWS) then
		news, told = false, GetTime()
		-- Say which world, if it's only one.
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
-- Lets another file's work run in the same frame budget, like planning a journey. fn(ms) should take about that long
-- and return true while there's more to do.
Tier.goOn, Tier.GO_ON = {}, 0.2
function Tier.GoOn(fn)
	Tier.goOn[fn] = true
	driver:Show()
end
-- Whether there's unfinished work. The driver hides once there's none.
function Tier.Working() return driver:IsShown() end
-- Runs fn with separate lists of asks and waiters, so it neither uses nor changes the answers others get.
--   own   { asks, waiting, level }. level: answer as if the player had this level. nil: the real one.
function Tier.Apart(own, fn, ...)
	local asks, waiting, oldest, level = Tier.asks, Tier.waiting, Tier.oldest, Tier.levelAs
	Tier.asks, Tier.waiting, Tier.oldest, Tier.levelAs = own.asks, own.waiting, own.oldest or 0, own.level
	local ok, a, b, c = pcall(fn, ...)
	own.oldest = Tier.oldest
	Tier.asks, Tier.waiting, Tier.oldest, Tier.levelAs = asks, waiting, oldest, level
	-- T.Work hides the driver when these lists are empty, but the others may not be.
	if asks.queued > 0 or next(waiting) ~= nil then driver:Show() end
	if not ok then error(a, 0) end
	return a, b, c
end
-- Runs a close-up search for up to `ms`, and takes it off the list once it's over or replaced.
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

-- Sends SHY_TERRAIN (see the header) and has waiting asks tried again.
function Tier.News(why, world)
	Tier.settled = true
	if next(Tier.waiting) ~= nil then driver:Show() end
	Shy:Fire("SHY_TERRAIN", why, world)
end
T.News = Tier.News

-- The `done` callback of T.Ask and T.AskWay. An ask that got "working" is kept here and made again whenever what it
-- waits on settles. `done` gets the answer once it isn't "working", or whatever it is after WAIT seconds. Each
-- function waits for its latest ask only. `way` is true for AskWay. The arguments are stored instead of a closure,
-- because routes ask several times a second.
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
-- What an ask is waiting on: a search, a close-up, a task, a pocket, bends, or room. ClearWait goes before the ask,
-- which sets the Tier.wait fields. CaptureWait copies them to a holder. StillWaiting then tells if asking again would
-- be pointless.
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
function Tier.Asks(entry)
	if entry.way then
		return T.AskWay(entry.world, entry.north, entry.west, entry.a, entry.b, entry.reach, entry.level, entry.lead, entry.up)
	end
	return T.Ask(entry.world, entry.north, entry.west, entry.a, entry.b, entry.level, entry.up, nil, entry.from)
end
do
	local told = {}
	-- Makes waiting asks again, at least one, until debugprofilestop() passes `stop`. The rest wait for the next frame.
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
				-- Replaced, or what it waits on is still going.
			elseif stop and debugprofilestop() > stop and asked > 0 then
				-- So the next frame asks it.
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
-- Lists the unfinished searches. `pending` is false for those paused because nobody asked (T.STALE).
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

-- The frame budget, in milliseconds. A frame gets NOW + BUDGET for everything here. Asks come first, up to NOW. Then
-- unfinished work gets BUDGET, of which searches nobody waits on may use SPARE. A frame that ran over makes the next
-- ones shorter, by up to DEBT in all. A share below SHORT uses smaller slices.
Tier.SPARE, Tier.SHORT, Tier.DEBT, Tier.debt = 0.4, 1, 8, 0
-- On a flight path nothing is urgent, so a frame gets only MS. For the last SOON seconds, or if we don't know how long
-- is left, it gets SPARE, so the route is ready when you land.
Tier.ALOFT = { MS = 0.15, SOON = 20 }
-- Returns the budget during a flight, or nil on the ground.
function Tier.Aloft()
	if not (Shy.Carried and Shy.Carried()) then return nil end
	local flight = T.Flight and T.Flight.Now and T.Flight.Now()
	local seconds = flight and not flight.early and flight.seconds
	if seconds and seconds - (GetTime() - flight.started) > Tier.ALOFT.SOON then return Tier.ALOFT.MS end
	return Tier.SPARE
end
-- The budget is for a frame of FRAME seconds. Shorter frames get less in proportion, down to LEAST of it, so it's the
-- same per second at any frame rate. Longer frames don't get more, as they're slow already.
Tier.FRAME, Tier.LEAST = 1 / 60, 0.25
-- Returns T.Work's three shares for a frame that took `elapsed` seconds and has `used` milliseconds on asks. In
-- combat it's half.
function Tier.Shares(elapsed, used)
	local part = elapsed and math.max(Tier.LEAST, math.min(1, elapsed / Tier.FRAME)) or 1
	local fight = InCombatLockdown()
	if fight then part = part * 0.5 end
	local aloft = Tier.Aloft()
	local budget = (aloft or BUDGET) * part
	local ms = math.min(budget, NOW + budget - used)
	local most = ms
	if not fight and not aloft then most = math.max(ms, (NOW + BUDGET) * part - used) end
	return ms, (aloft and aloft / 2 or Tier.SPARE) * part, most
end
driver:SetScript("OnUpdate", Shy.Clocked("ground: a frame's work", function(_, elapsed)
	if T.Held() then return end
	local now = GetTime()
	if now ~= frame then frame, spent = now, 0 end
	local ms, spare, most = Tier.Shares(elapsed, spent)
	local paid = math.min(Tier.debt, math.max(ms, 0))
	Tier.debt = Tier.debt - paid
	ms = ms - paid
	if ms <= 0 then return end
	local began = debugprofilestop()
	-- Count the whole share as spent during the work, so asks made in it don't search on top.
	spent = spent + ms
	local share, worked = T.Work(ms, spare, most - paid)
	if not driver:IsShown() then
		Tier.debt = 0
	elseif worked > share then
		Tier.debt = math.min(Tier.DEBT, Tier.debt + worked - share)
	end
	spent = spent - ms + debugprofilestop() - began
end))
Shy.Clock("ground: a frame's work").idle = true   -- standing still, this shouldn't run at all

function T.Has(world)
	return T.data.nodes[world] ~= nil
end

-- Fills `into` with the totals so far, so a caller can compare before and after a piece of work: tiles read, texts
-- inflated, floorMs spent unpacking floors, and step, the longest search step in ms since the last call.
function T.Mark(into)
	into.tiles, into.inflates, into.floorMs = stats.tiles, stats.inflates, stats.unpackMs
	into.step, stats.stepMark = stats.stepMark, 0
	return into
end

-- See the header. `from` is the height the walk starts at, for when that isn't where you are.
function T.Ask(world, north, west, a, b, level, up, done, from)
	if level == T.NOWHERE then return nil end
	if type(a) == "table" then level, up = nil, nil else level = Tier.Asked(world, a, b, level, up) end
	Tier.ClearWait()
	local search = SearchFor(world, a, b, nil, level, up)
	if not search then
		-- Refused means "not yet". Answering "no route" would send a journey around the whole continent.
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

-- WAY[row step][column step] is the direction, 1 to 8.
-- Straight tells whether you can walk the straight line between two places: every node on it is open ground and leads
-- to the next in about the time that should take. `wet` allows water.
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

-- Whether that line stays off the ground a walled search avoids.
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

-- Bends: the points a link goes by when it isn't walked in a straight line, like around the foot of a cliff.
-- data.bent has them by tile. Each entry: the node's number in the tile, direction (as in data.joins), from tier *
-- data.tiered + to tier, how many points, then three bytes a point: cell row, cell column, and 1 if swum + 2 * level.
-- The cells are counted from data.bendEdge cells north and west of the tile, since a bend can leave it. Ground
-- without tiers has data.bends instead: node number, direction * 32 + how many, then the points, from EDGE cells off.
local Bend = {
	EDGE = 8,
	-- How far along a followed route is worked out floor by floor, in yards as the crow flies. That's all of nearly
	-- any walk. Node places can be tens of yards off the real path, so the line would bend under you where the two
	-- meet. Within the lane of nodes it follows (Pocket.Lane), it costs some 13 floors a yard.
	LEAD = 4000,
	MOST = 80000,              -- floors to look at for that before giving up. Teldrassil's winding ramps take some 40,000
	NEAR = 150,                -- yards to work out instead if it gave up (Bend.Begun)
	HEADS = NODES * NODES,     -- nodes in a tile
	wanted = setmetatable({}, { __mode = "k" }),   -- [data] = { [tile index] = true }, tiles T.Work should read
	rate = 0,                  -- ms it takes to read a byte of a tile's text, as measured
	shorts = 0,                -- counts links drawn straight because their tile wasn't read yet
}
Tier.Bend = Bend
-- Bend.Open reads a tile's bends: `text` as above, `offs` with how many entries come before each node's (two bytes a
-- node, plus one at the end), and `links` with the position of each entry in `text`, `wide` bytes each.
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
-- Reads queued tiles for up to `ms`, at least one.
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
-- Returns the points of the link between two keys: the tile's text, where they start in it, how many, and the edge
-- they're counted from. nil if it's straight. If its tile isn't read and there's no time to, it's queued, treated as
-- straight, and Bend.short is set.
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

-- Returns the route from a finished node to its goal (see "way" in the header), built from node places and bends.
-- Going node to node makes a staircase, so stretches you can walk straight become one. With `reach`, only the first
-- so many yards. The last route of each kind is kept.
local norths, wests, swims, looks, ups, fell, steeredAt = {}, {}, {}, {}, {}, {}, {}   -- the points, before cutting
local function WayOf(search, node, reach)
	local kept = reach and search.near or search.whole
	if not kept then
		kept = {}
		search[reach and "near" or "whole"] = kept
	end
	if kept.node ~= node or kept.reach ~= reach then
		local data = search.data
		local last, at, gone, cut, bent = 0, node, 0, false, false
		-- fixed: this point must stay. fine: it becomes way.fine.
		local fixed, fine = Pocket.fixed, Pocket.fine
		-- Where it follows a road, use the road's cells, not the node's place next to it.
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
				-- The goal is a pocket: add its way in.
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
		if search.danger and not Tier.dead and Tier.Worst(search, node) >= Tier.HEAVY then way.deadly = true end
		local from = 1
		for index = 1, last do
			-- Keep the ends, fixed points, both sides of a shore, level change, drop or lift, and the last point you
			-- can walk straight to.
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
				if index > 1 and fell[index - 1] then
					way.drop = way.drop or {}
					way.drop[way.n] = true
					way.fall = steeredAt[index - 1] and glideSpell or fallSpell
					way.steer = way.steer or steeredAt[index - 1] or nil
				end
				if index > 1 and rode[index - 1] then
					way.lift = way.lift or {}
					way.lift[way.n] = true
				end
				if search.water and swims[index] then way.water = waterSpell end
				if index > 1 then way.yards = way.yards + sqrt((norths[index] - norths[from]) ^ 2 + (wests[index] - wests[from]) ^ 2) end
				from = index
			end
		end
		-- Some bends weren't read yet, so don't keep it.
		if Bend.short then return way end
		kept.node, kept.reach, kept.way = node, reach, way
	end
	return kept.way
end

-- The ground up close ---------------------------------------------------------------------------
-- Nodes tell which side of the mountain to go, not where to put your feet. For what's just ahead, the ground is also
-- stored by cell (4.17 yards) and floor. Most cells have one floor, but buildings, bridges and caves add more. A
-- "close-up" search goes from floor to floor, from where you are to a point `reach` yards along the node route.
-- T.data.floors[world] (ShyWay_Ground_<world>\Floors.lua) =
--   { col, row, cols, rows, tiles = { [n] = text, or 1 (open ground), or 2 (open water) } }

local CELLS = 128              -- cells along each side of a tile
local CSTRIDE = 32768          -- a cell's number is row * CSTRIDE + column
local Close = {
	LAYOUT = 3,                -- the format Unpack reads. Ground in another one is ignored
	PLAIN = CELLS * CELLS + CELLS * CELLS / 8,   -- bytes in a tile where every cell has one floor
	MOST = 5000,               -- floors to look at before giving up. Each takes some hundredths of a millisecond
	NOW = 2.5,                 -- milliseconds a frame for close-up searches on the spot, including time spent on other asks.
	                           -- The same as NOW + BUDGET. The rest goes on over later frames
	JOBS = 16,                 -- most close-up searches kept, enough for all the trails on the map
	GOAL = 250,                -- yards. Closer goals are searched for close up all the way
	FLOOR_ONLY = 600,          -- yards. The same if the nodes have no route, as they can miss a bridge
	FAILED_AGAIN = 6,          -- cells. Don't retry a failed search from this close to where it failed
	GOAL_ROUND = 2,            -- cells to look around a goal that has no floor
	LEVEL_ROUND = 6,           -- cells to look around a goal that has no floor on the wanted level (25 yards)
	OPENED = 32,               -- tiles kept unpacked. A search can cross over 16, and unpacking them again makes garbage
}

-- Returns a world's floors, if they're in the right format and line up with its nodes.
local function GroundOf(world, data)
	local ground = T.data.floors[world]
	if data and ground and ground.layout == Close.LAYOUT and ground.col == data.col and ground.row == data.row then return ground end
end
local FSTRIDE = 2 ^ 28         -- a floor's number is index in its cell * FSTRIDE + cell number
local CSPAN = 2 ^ 31           -- a heap entry is rank * CSPAN + floor number
-- A close-up search stores one number per floor: time to the goal in 64ths of a second * CKEPT + index of the next
-- floor in its cell * 32 + direction * 2 + 1 once the floor is finished.
local CKEPT = 256
local STEP, SLANT = 38, 54     -- running to the next cell, straight and diagonal, in 64ths of a second
local WADE = 1.48              -- times this in water
local TIGHT = 1.25             -- times this from a floor with a blocked side, to keep routes away from edges. It's less than
                               -- WADE, so a bridge still beats swimming
Close.EAGER = 1.35             -- weighs the distance left above the time so far. Faster, but not always the quickest route
Close.AHEAD = STEP * Close.EAGER   -- so each cell still to go counts this many 64ths (Least)
local SUB = 4                  -- a cell is 4 by 4 quarters. A floor's mask says which ones it covers
local BIT = { 1, 2, 4, 8, 16, 32, 64, 128 }

-- Roads -------------------------------------------------------------------------------------------
-- Routes can keep to roads (T.SetPaths). A step off a road then counts ROAD_OFF times as long, except within ROAD_FREE
-- yards of the goal. "high" and "auto" do that only where mobs that attack you live nearby: ROAD_ABOVE levels above
-- you or more for "high", ROAD_NEAR below you or more for "auto". Bridges and upper floors always count as road. The
-- time shown to the player is the real one (Tier.Real).
-- T.data.roads[world] (ShyWay_Ground_<world>\Roads.lua) =
--   { col, row, cols, rows, tiles = { [n] = text }, levels = { Alliance = { [n] = text }, Horde = ... } }
-- A tile of roads has a bit per cell, row by row, low bits first. A tile of levels has a byte per node: the average
-- level of the mobs nearby that attack that faction, 0 for none. Missing tiles have none anywhere.
Tier.ROAD_OFF = 2.5
Tier.ROAD_ABOVE = 6
Tier.ROAD_NEAR = 5
-- Your level, or in Tier.Apart the one a plan is for.
function Tier.Level() return Tier.levelAs or UnitLevel("player") end
-- Returns the mob level that counts as dangerous in a mode. At least 1, because 0 means no mobs.
function Tier.Danger(mode)
	return max(1, (Tier.Level() or 1) + (mode == "high" and Tier.ROAD_ABOVE or -Tier.ROAD_NEAR))
end
Tier.ROAD_FREE = 250           -- the same as Close.GOAL
Tier.ROAD_LEAST = 4            -- a node needs this many road cells, of its 64, to count as on a road
Tier.chain = {}                -- scratch: the keys of a route
-- Danger, whatever the roads setting: ground near mobs that attack you and are WEIGH_ABOVE, HEAVY_ABOVE or SHUN_ABOVE
-- levels or more above you. If the quickest route crosses some, a second search treats it as walls (Tier.Guarded),
-- and that route is used if it takes at most WEIGH_MORE or HEAVY_MORE seconds longer. That's in seconds because twice
-- the time of a long walk was enough to swim around the coast. Ground as bad as what's at the goal, and
-- water, is never walled. Walls keep searches small. Raising the cost of dangerous steps made them look everywhere.
Tier.WEIGH_ABOVE, Tier.HEAVY_ABOVE, Tier.SHUN_ABOVE = 10, 15, 20
Tier.WEIGH_MORE, Tier.HEAVY_MORE = 60, 180
Tier.CALM, Tier.WEIGHED, Tier.HEAVY, Tier.SHUNNED = 1, 2, 3, 4   -- danger codes, in the bytes of a danger tile

-- Returns a world's roads, if it has any and they line up with its nodes.
function Tier.RoadsOf(world, data)
	local roads = world and T.data.roads[world]
	if roads and data and roads.col == data.col and roads.row == data.row and roads.cols == data.cols then return roads end
end

-- Returns a tile's road bits, or false if it has no roads.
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

-- Tier.RoadNodes returns a byte per node of a tile: the road cell (0 to 63) nearest the middle of the road in it, where
-- routes are drawn, or 255 if it isn't on a road. false if the tile has no roads. Eight cells in a row are one byte of
-- the road tile, so BIT_COUNT and BIT_COLS hold how many bits each byte has set, and the sum of their columns.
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

-- Returns that cell for one node, or nil if it isn't on a road.
function Tier.RoadNode(roads, row, col)
	if row < 0 or col < 0 then return nil end
	local nodes = Tier.RoadNodes(roads, floor(row / NODES), floor(col / NODES))
	if not nodes then return nil end
	local cell = byte(nodes, (row % NODES) * NODES + col % NODES + 1)
	return cell < 255 and cell or nil
end

-- Returns the nodes within ROAD_FREE of any goal, where roads and danger don't matter: [node] = true, or for a single
-- goal just the circle, as { r =, c =, r2 = radius squared }.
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

-- Whether a node is safe enough to leave the road: no mobs there of level search.me or more. Never for "always",
-- which has no search.lives.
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

-- Returns a tile of mob levels, or false if it has none. `lives` is one faction's roads.levels.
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

-- The mob level around a place, for T.Danger: the average over the nodes within AROUND yards that have mobs, as the
-- spot itself may have none. The data already leaves out guards, rares, bosses and roamers. Up to KEPT results are
-- cached, in lives.around.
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

-- See the header. "weighed" mobs show as skulls, and "heavy" ones would kill you.
function T.Danger(world, north, west)
	local roads = world and T.data.roads[world]
	local lives = roads and roads.levels and roads.levels[UnitFactionGroup("player") or ""]
	if not (lives and north and west) then return nil end
	local level = Tier.Around.Level(roads, lives, north, west)
	local over = level - (Tier.Level() or 1)
	if level == 0 or over < Tier.WEIGH_ABOVE then return level, false end
	return level, over >= Tier.SHUN_ABOVE and "shunned" or over >= Tier.HEAVY_ABOVE and "heavy" or "weighed"
end

-- Tier.DangerTile returns a danger code per node. Ground no worse than search.dangerFloor (the danger at the goal) is
-- CALM, as you're going there anyway. So is water, since little in it chases you and it's how you reach a boat. The
-- codes depend on your faction, level and the floor, so Dangers returns the cached tiles for those.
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

-- Returns one node's danger code. CALM near a goal (search.calm).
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

-- Returns the most seconds a route around danger may take, when the quickest one takes `seconds`.
function Tier.Limit(code, seconds)
	return seconds + (code == Tier.WEIGHED and Tier.WEIGH_MORE or Tier.HEAVY_MORE)
end

-- A key's "toll" multiplies the time of steps onto or off it: 1 on a road, above ground level, near a goal or where
-- it's safe, else ROAD_OFF. The road only counts for tier 0, as a tunnel under a road isn't one.
function Tier.Toll(search, key)
	return Tier.TollOf(search, Tier.Tolls(search), key)
end

-- The same for a caller that has Tier.Tolls(search) already.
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
		if Tier.Safe(search, row, col) then return 1 end
		return (tier == 0 and Tier.RoadNode(search.roads, row, col)) and 1 or Tier.ROAD_OFF
	end
	local index = tileRow * data.cols + tileCol + 1
	local bits = byte(tolls[index] or Tier.TollTile(search, index), (row - tileRow * NODES) * NODES + col - tileCol * NODES + 1)
	if tier == 0 then return bits % 2 == 1 and 1 or Tier.ROAD_OFF end
	return (floor(bits / 2) % 2 == 1 or floor(bits / 2 ^ (1 + tier)) % 2 == 1) and 1 or Tier.ROAD_OFF
end

-- Returns the cached toll tiles. All searches share them, and they start over when your faction or level changes.
function Tier.Tolls(search)
	local roads = search.roads
	local open = roads.tollOpen
	if not open or roads.tollLives ~= search.lives or roads.tollMe ~= search.me then
		open = {}
		roads.tollOpen, roads.tollLives, roads.tollMe = open, search.lives, search.me
	end
	return open
end

-- Returns a toll tile, a byte per node, so a search reads one byte instead of three lookups:
--   1            tier 0 costs nothing extra
--   2            the node is safe (Tier.Safe), so no tier does
--   2 ^ (1 + k)  tier k is above ground level, so it doesn't
-- It leaves out search.free, which callers check first.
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
				-- The third byte of a tier's record is its level.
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

-- Whether a cell is off a road where that costs extra, for a close-up search (`job` has roads, free, lives and me like
-- a search). Runs for every step, so it avoids calls and keeps its last node and tile on the job.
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

-- Tier.Toll for a cell.
function Tier.CellToll(job, row, col, level)
	return Tier.Off(job, row, col, level) and Tier.ROAD_OFF or 1
end

-- Returns the roads mode, false for "never" or when you're dead, and a number that changes with the mode or your
-- level, to tell when searches are out of date.
function Tier.Kept()
	if Tier.dead then return false, 0 end
	local mode = T.Paths()
	local level = (Tier.Level() or 0) * 4
	if mode == "never" then return false, level end
	if mode == "always" then return "always", 1 + level end
	return mode, (mode == "high" and 3 or 2) + level
end

-- Returns the real ticks from a key to the goal for a search that keeps to roads, whose own numbers include tolls. It
-- walks the route and divides each step by its toll. Cached per key until the search's number for it changes.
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
			-- Past n, chain still has nodes from an earlier, longer route.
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

-- Returns the seconds from a finished key to its goal.
function Tier.Seconds(search, key)
	if search.roads then return Tier.Real(search, key) * TICK end
	return floor(CostAt(search, key) / KEPT) * TICK
end

-- An unpacked tile of floors ("tile" below) is one of:
--   false   no ground
--   1, 2    open ground or open water everywhere
--   text    one floor per cell: a byte of steps per cell (BIT[direction] if you can walk that way), then a bit per
--           cell for water
--   table   the same text as .s, plus two lists stored after it. They're read in place, not copied out.
-- The first list has .n floors, from .records on. .told[cell] = its first floor's index * 16 + how many it has.
-- The second has .m steps that lead to floors other than 0, from .steps on. .leads[cell] = first index * 1024 + how
-- many. Both lists are stored field by field, all first bytes, then all second bytes and so on, as that packs smaller.
Close.LOOK = 256               -- list entries read between looks at the clock
-- Returns the milliseconds a frame may spend on close-up searches on the spot. It's less while a waiter's search is
-- going, or a route asked for every frame would leave that no time at all.
function Close.Now()
	return Tier.waited and NOW or Close.NOW
end
-- Returns what's left of that, also within T.Work's share if we're in it.
function Close.Left()
	local left, till = Close.Now() - spent, Tier.workTill
	if till then left = math.min(left, till - debugprofilestop()) end
	return left
end
-- Reads which cell each of a list's `count` entries belongs to, and sets into[cell] = first index * scale + how many.
-- The cells' low bytes start after `at`, then come the high bytes. It reads 16 at a time into fixed tables, since a
-- call per byte was most of the cost of a city tile, and new tables most of the garbage.
-- With `till` it can stop, but only between cells. It then returns the entry and cell to pass as `from` and `last`
-- next time.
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
					-- Not sorted by cell, so Close.Peek can't be used on this ground.
					if last and cell < last then Close.whole = true end
					into[cell], last = (index - 1) * scale + 1, cell
				end
			end
		end
	end
end

-- Reads a tile's list lazily, one row of cells at a time. A town's list has tens of thousands of entries, and most
-- tiles are only opened to look at a few cells. The lists are sorted by cell, so a row is found by binary search when
-- one of its cells is first read. After PEEKS rows a search is probably crossing the tile, so Close.Work reads all of
-- it over a few frames, and the table becomes a plain one.
Close.PEEKS = 24
Close.PEEK_LEAST = 512         -- shorter lists are read at once
Close.peeks = setmetatable({}, { __mode = "k" })   -- [told or leads] = { s, at, count, scale, rows = { [row] = true }, n = rows read }
Close.reading = setmetatable({}, { __mode = "k" })   -- the ones Close.Work is reading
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
-- Reads the queued lists for about `ms`. Returns true while there are any left.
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
Tier.Close = Close   -- for tests

-- Turns a tile's inflated text into a "tile" (see above), or false if it's broken.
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

-- Tiles pushed out of ground.open stay in ground.older until a rinse. Following a route goes back and forth over more
-- than OPENED tiles, and unpacking one again takes a few milliseconds.
Tier.OLDER = 16                -- most to keep there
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

-- Returns a tile of floors, unpacking it if needed. The last Close.OPENED used are kept.
local clock = 0                -- counts uses, to tell which tile was used longest ago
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

-- Returns the tile a cell is in and the cell's number in it.
local function CellIn(ground, row, col)
	if row < 0 or col < 0 then return false end
	local tile = CellTile(ground, floor(row / CELLS), floor(col / CELLS))
	return tile, (row % CELLS) * CELLS + col % CELLS
end

-- Returns how many floors a cell has.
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

-- Returns floor `k` of a cell:
--   steps   which neighbors' floor 0 you can walk to, BIT[direction] each
--   swum, open (you can walk every way), level
-- and, only for floors stored in the list, else nil:
--   height
--   mask    which of the cell's 16 quarters it covers
--   deep    water deep enough to fall into
--   steep   ground you slide down
--   room    the building room it's in, 0 outdoors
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

-- Returns which floors of the next cell you can walk to in direction `way`, as a sum of 2 ^ floor. `steps` is the
-- floor's, from Floor.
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

-- CellAt returns the cell a place is in, CellPlace the middle of a cell.
local function CellAt(data, north, west)
	return floor(((32 - data.row) * TILE - north) / CELL), floor(((32 - data.col) * TILE - west) / CELL)
end
local function CellPlace(data, row, col)
	return (32 - data.row) * TILE - (row + 0.5) * CELL, (32 - data.col) * TILE - (col + 0.5) * CELL
end

-- Returns the middle of the part of a cell that a floor covers.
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

-- Fills `into` with the floors a place may be on, and returns how many. Those covering its quarter of the cell, or all
-- of the cell's if none does.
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

-- A close-up search works like the one over nodes, backward from the goal floors to where you are, and is kept as a
-- "job" so it can answer from the next few steps too. job.near[floor] is its number for a floor (see CKEPT).
local jobs = {}                -- the one asked for longest ago first

-- Returns the estimate from a cell to the one aimed at. It uses the straight line, not the number of steps: on open
-- ground many routes take the same steps, and counting those picked one with a needless elbow.
local function Least(r, c, row, col)
	local dr, dc = r - row, c - col
	return (dr * dr + dc * dc) ^ 0.5 * Close.AHEAD
end

-- Starts a job. goals[1 .. goalCount] are floors, costs[index] the 64ths of a second from each on to the real goal (0
-- if missing). If there are Close.JOBS already, the oldest idle one goes, or the oldest if all are busy. Its tables
-- are reused through Tier.spare, since they can hold tens of thousands of floors.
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

-- Whether a job is for exactly these goals, in this order.
local function CloseFor(job, goals, goalCount)
	local own = job.goals
	if own.n ~= goalCount then return false end
	for index = 1, goalCount do
		if own[index] ~= goals[index] then return false end
	end
	return true
end

-- Returns the quickest of the start floors that a job has finished already, or nil.
local function CloseKnown(job, starts, startCount)
	local near, best, least = job.near, nil, nil
	for index = 1, startCount do
		local have = near[starts[index]]
		if have and have % 2 == 1 and (not least or have < least) then best, least = starts[index], have end
	end
	return best
end

-- Aims a job at the start floors and re-sorts its heap, like Steer. They're all in about the same cell, so it goes by
-- the first.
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
	local near, heap = job.near, job.heap
	local n = 0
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

-- Runs a job for up to `ms`. Ends early with job.found, the start floor it reached, or with job.done if there's
-- nothing left to look at or it reached its limit. A hot loop like Step, with the same things inlined.
--   job.lean      0 looks all around, nearest first, instead of toward the start
--   job.cap       with that, stop past this many 64ths of a second (job.capped)
--   job.corridor  [node] = true, the only nodes it may go through
function CloseStep(job, ms)
	local ground, near, heap, wanted, row, col, wade = job.ground, job.near, job.heap, job.wanted, job.row, job.col, job.wade
	local ahead = Close.AHEAD * (job.lean or 1)
	local corridor = job.corridor
	local roads, jfree = job.roads, job.free
	local jfr, jfc, jfr2 = jfree and jfree.r, jfree and jfree.c, jfree and jfree.r2
	local began = debugprofilestop()
	-- The last tile used, as neighbors are mostly in the same one. Kind: -1 none, 0 open ground or water, 1 text, 2 table.
	local lastRow, lastCol, lastTile, lastKind = -1, -1, false, -1
	local looked, most = job.looked, job.most
	local cap = job.cap and job.cap * CKEPT
	local byte, floor, sqrt, Leads, CellTile, CellToll = byte, floor, sqrt, Leads, CellTile, Tier.CellToll
	local ROW, COL, BACK, BIT, CKEPT, CSPAN, FSTRIDE, CSTRIDE = ROW, COL, BACK, BIT, CKEPT, CSPAN, FSTRIDE, CSTRIDE
	local hn = heap.n
	local read = stats.reads
	while true do
		if hn == 0 or looked >= most then
			job.done = true
			break
		end
		-- Looking at the clock costs too, so only every 32 floors, or after a slow read.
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
							-- Steps to floor 0 are all in `steps`. tile.leads only has those to other floors.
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
							-- Find the neighbor's tile.leads entries that lead to floor k here.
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

local stood = {}               -- [ground] = the floor the last route began on
-- Picks which of the floors at a place you're on. Moves the likely ones to the front of `starts` and returns how many.
-- In order of trust:
--   just landed from a flight: the floor at the flight master's height, or the top one if we don't know it
--   the fewest steps from the floor you were last seen on (Tier.rider, updated by T.Saw), so a balcony doesn't
--   become the hall under it
--   the floor the last route began on, or a step from it
--   indoor floors, if the place is on a map you can only be inside of (Tier.HallsFirst)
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
	-- We don't know your floor yet, but T.Saw has narrowed it down by whether you're indoors.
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
	-- You're on a floor of this cell that doesn't cover this quarter of it.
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

-- On a map you can only be inside of, like Ironforge, moves the indoor floors first and returns how many. Without
-- it, a route from Ironforge's flight master started on the mountain's peak.
-- T.data.insideAreas: { world, lowest north, highest north, lowest west, highest west } each.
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

-- Which tier a place is on ------------------------------------------------------------------------------
Tier.GroundOf, Tier.stood = GroundOf, stood

-- Returns the tier floor `id` is on. `n`, `text` and `at` come from Tier.Of.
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

-- Returns the key for a place in a node. `pick` says which floor: "low", "high", a height in yards, or nil for the one
-- you're likely on (Standing). Tier 0 if there's nothing to choose from.
function Tier.At(data, ground, row, col, north, west, pick)
	local node = row * STRIDE + col
	local n, text, at = Tier.Of(data, row, col)
	if n <= 1 or not ground then return node end
	-- If no floor right here is near the height, go by the tiers' ranges. At Ironforge's tram, the only floor at the
	-- exact spot is the mountain's top, 200 yards above the hall.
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

-- Returns the key for a walk that starts somewhere else than where you are, by its height. nil: no ground there.
-- Without the height, a walk from Ironforge's flight master would start on top of the mountain.
function Tier.Start(world, north, west, height)
	local data = T.data.nodes[world]
	if not data then return nil end
	local row, col = Tier.Stand(data, north, west)
	if not row then return nil end
	return Tier.At(data, GroundOf(world, data), row, col, north, west, height)
end

-- After a login or a hearthstone to a spot with several floors, which one you are on isn't known yet
-- (Tier.rider.floor is nil). For a place within Tier.SAME yards of you, this returns the keys of all those floors'
-- tiers when there is more than one. Answer works out the route from each and takes the quickest. nil otherwise.
Tier.SAME, Tier.here = 3, {}
Tier.LED = 12                  -- yards: a route found from this near your last position is the one you are following
Tier.BACK = 3                  -- floors back along that route you may still be matched to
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

-- Fills `into` with the floors on a key's tier and returns how many.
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

-- A route was found from floor `id`. If your floor isn't known and `id` is one of those at your position, take it.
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

-- For a cell with no floor on `level`: fills `into` with the floors on that level in the nearest ring of cells that
-- has any (only floors that lead somewhere), up to Close.LEVEL_ROUND cells away. Returns how many. The last answer
-- is cached, because a route being worked out needs it every frame.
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
			-- All of the ring's top and bottom rows, only the two ends of the rows between.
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

-- The keys that count as having reached a goal: the tiers of every floor in the goal's cell and the cells round it.
-- The cells round it count because the goal may be a yard from a wall or behind a counter. With no floors at all,
-- every tier of its node (row, col from Stand).
-- A floor in a cell round the goal's counts only if:
--   * it is within Tier.BESIDE yards of the height of one of the floors in the goal's cell
--   * it isn't water while the goal is on land (the sea under a pier's end doesn't get you onto the pier)
--   * no wall is between: indoors it must be in the same room (Pocket.Theirs); outdoors it must be a short walk from
--     the goal's floors, unless those are shut in (Pocket.Joined). Without this, the grass outside a hall would count
--     as inside it, and the walk round to the door would cost nothing.
-- on: keep only keys on this level, if there are any.
-- up: the goal's height, if known. Of the floors in the goal's cell, only those within Tier.UP_NEAR yards count, if
-- there are any (the top of a tower, not the hall at its foot).
Tier.goalScratch = { goalKeys = {}, goalSeen = {}, goalMine = {}, goalHeights = {} }
function Tier.Goals(data, ground, row, col, north, west, on, up)
	-- A paused planter needs separate scratch tables, or another would overwrite them.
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
		-- There is a dry floor at that height, so no water counts, even if it is as near in height as the deck
		-- of a pier.
		local dry = aimed and Tier.Near(ground, cellRow, cellCol, up, true)
		-- The goal's cell has no floor at that height, but a cell near it does (someone behind a counter, or in a
		-- shop missing from the data). Look as far out as the nearest such cell and take only floors at that height.
		-- Pocket.Floors searches the same way.
		local round_ = up ~= nil and not aimed and Tier.NearRound(ground, cellRow, cellCol, up)
		local span = round_ or 1
		-- No floor under the goal and no height given: see Tier.Unfloored.
		local low = up == nil and Tier.Unfloored(data, ground, cellRow, cellCol)
		if low then span = Close.GOAL_ROUND end
		-- The goal's cell goes first, because the floors round it are compared with it.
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
										-- Water beside a goal on land never counts, however near in height: you
										-- can't climb out there (a pier's end, a cliff's foot).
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
		-- One tier can cover a few cells of a pier plus the sea round them, with its place in the sea, so you would
		-- swim there. For a dry goal, keep only tiers whose place is dry, if there are any.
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
	-- No floor here is on the level asked for: the goal is in something missing from the data (a room off a hall
	-- inside a mountain, where the cells only have the mountain's top). Use the nearest floors on that level instead,
	-- so the route doesn't go to the mountain's top.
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
	-- These keys came from floors, so don't filter them by the level of their tier's place: a street's tier may have
	-- its place on a ramp above it. Only the fallback below, every tier of the node, is filtered that way.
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

-- Whether a cell has a floor within Tier.UP_NEAR yards of height `up`. dry: ignore water.
function Tier.Near(ground, row, col, up, dry)
	local tile, cell = CellIn(ground, row, col)
	for k = 0, Floors(tile, cell) - 1 do
		local _, swum, _, _, height = Floor(tile, cell, k)
		if height and math.abs(height - up) <= Tier.UP_NEAR and not (dry and swum) then return true end
	end
	return false
end

-- The same for the cells round it: how many cells away the nearest one is, or false. Looks Close.GOAL_ROUND cells
-- out, as Pocket.Floors does, so a goal's keys and the floors its route ends on agree.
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

-- For a goal whose cell has no floor: it is on something missing from the data (a ledge on a dam's face, a beam, a
-- rock's top). You reach those by jumping down or reaching over from the floors round it, so floors far below the
-- highest don't count. At Stonewrought Dam the route went to the valley 70 yards under the ledge, half a mile round.
-- Returns the lowest height that counts (a safe drop below the highest floor within Close.GOAL_ROUND cells), the
-- highest and the lowest. nil if the cell has a floor or none is near.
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

-- Where a floor is in its cell, as fractions (0-1) down the rows and along the columns: the middle of the
-- quarter-cells it covers, or the cell's middle if they aren't known. FloorPlace does the same in yards.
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

-- Whether you can walk straight from a spot on one floor to a spot on another, and how long it takes. Every floor on
-- the line must lead to exactly one floor of the next cell, be water only if `wet`, and the line must end on floor
-- toK. The spots (row, col) and (toRow, toCol) are in cells, with fractions from Pocket.Spot.
-- Returns 64ths of a second, or nil. They must be counted as CloseStep counts them: TIGHT times as long from a floor
-- with a direction blocked, `wade` times in water, Tier.ROAD_OFF times off a road, plus Tier.FALL_TICKS a yard
-- fallen. For a job that keeps to roads (`kept`) the second value is how many cells are off the road (Tier.Off).
-- Each stretch runs from the middle of the line's run over one floor to the middle of its run over the next (or the
-- line's end) and costs what a step from the first floor costs. That way a line along the found route costs the
-- same as the route, and shortcuts compare fairly.
function Pocket.Straight(ground, row, col, k, toRow, toCol, toK, wet, wade, kept)
	-- Sampled twice per quarter-cell: in a tunnel two yards wide, a line between two cells' middles may cross rock
	-- even though the cells connect.
	-- Coordinates are positive here, so x - x % 1 is floor(x) without the call.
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
	-- rate: cost per step of the stretch being counted. share: how much of it is off a road (0-1).
	-- from: where that stretch began. entered: where the line came onto this floor. Both in steps along the line.
	local cost, falls, off, rate, share, from, entered = 0, 0, 0, nil, 0, 0, 0
	for step = 1, steps do
		local along = step / steps
		local fr, fc = row + dr * along, col + dc * along
		local nr, nc = fr - fr % 1, fc - fc % 1
		if nr ~= r or nc ~= c then
			local onto = Leads(tile, at, k, WAY[nr - r][nc - c], here)
			-- `onto` has a bit per floor; only a single bit is allowed.
			local next = onto == 1 and 0 or onto == 2 and 1 or onto == 4 and 2 or onto == 8 and 3
				or onto == 16 and 4 or onto == 32 and 5 or onto == 64 and 6 or onto == 128 and 7
			if not next then return nil end
			tile, at = CellIn(ground, nr, nc)
			local wasUp, wasSteep = up, steep
			local swum, deep
			here, swum, open, level, up, mask, deep, steep = Floor(tile, at, next)
			if swum ~= wet then return nil end
			-- Counts as a fall by the same rule as in CloseStep.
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
		-- The quarter-cell the line is in must belong to the floor, if that is known.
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

-- Pocket.Trace follows a close-up job's `near` from floor `id` to the end and adds the points to `way`: one at each
-- turn, and one on either side of a shore or a change of level. It fills way.n, the points (three numbers each),
-- look, up, yards, and way.water if it swims and `water` is walked on. Returns the floor it ends on.
-- led: gets [floor] = its place in the route (1, 2 ...), see Tier.led. kept: the job, if it keeps to roads.
--
-- The search moves cell to cell in eight directions, so its route zigzags along the grid. This straightens it: a
-- straight line replaces the route between two of its floors if it can be walked (Pocket.Straight) and costs no more
-- than the route did. That keeps it from cutting along edges or over falls the search avoided, or further off a road.
-- The longest stretch is tried first. If that fails it is split at the floor furthest from the line, usually where
-- an obstacle is, and each part is tried. Then turns that turn out not to be needed are dropped. Don't try lines from
-- the start to each floor in turn: that costs the length squared.
Pocket.PASSES = 3              -- most passes over the turns to drop unneeded ones
-- One entry per floor of the route: rows, cols, floorsOf (its number in the cell), wets, levels; took = 64ths of a
-- second from it to the end; away = cells off a road so far; spotRow, spotCol = its place in cells.
-- turns and parts are the turns and stretches being tried.
function Pocket.Scratch()
	return { rows = {}, cols = {}, floorsOf = {}, wets = {}, levels = {}, took = {}, away = {}, spotRow = {}, spotCol = {}, turns = {},
		parts = {} }
end
Pocket.traced = Pocket.Scratch()
-- stop: a floor to end at early, because the rest is already known (Pocket.Joins).
-- way.ids, way.ran: if present, filled with each point's floor and the yards to it.
-- scratch: pass one from Pocket.Scratch when running as a task (Pocket.TraceLook), and it pauses between stretches.
-- Without it the trace finishes in one go.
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
			-- Half a step's length for each of its two floors that is off the road.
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
	-- Whether a straight line may replace the route from its floor a to its floor b. The half a 64th per step allows
	-- for the search's rounding. Don't read `near` from here on: the search may change it during a pause.
	local function Fits(a, b)
		if pause then pause() end
		local cost, cut = Straight(ground, spotRow[a], spotCol[a], floorsOf[a], spotRow[b], spotCol[b], floorsOf[b], wets[a], wade, kept)
		return cost ~= nil and cost <= took[a] - took[b] + (b - a) * 0.5 + 0.001 and (not kept or cut <= away[b] - away[a] + 0.001)
	end
	-- turns[index]: 2 = always kept (the ends, and both sides of a shore or a change of level), 1 = a turn that may be
	-- dropped, false = not a turn. parts holds the stretches to try, two entries each.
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
			-- Split at the floor furthest from the line, or in the middle if none is off it.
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
	-- `parts` is reused as the list of turns in order. Drop each turn whose neighbours connect straight, until none
	-- can be dropped or Pocket.PASSES is reached.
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
		-- Leave `up` nil for a floor with no height. Its node's height can be yards off.
		local _, _, _, _, up = Floor(CellIn(ground, rows[index], cols[index]), (rows[index] % CELLS) * CELLS + cols[index] % CELLS, floorsOf[index])
		way.look[way.n], way.up[way.n] = levels[index], up
		if index > 1 then way.yards = way.yards + sqrt((spotRow[index] - spotRow[from]) ^ 2 + (spotCol[index] - spotCol[from]) ^ 2) * CELL end
		if ids then ids[way.n], ran[way.n] = floorsOf[index] * FSTRIDE + rows[index] * CSTRIDE + cols[index], way.yards end
		from = index
	end
	return id
end

-- Pocket.Trace as a task for Tier.Run, because a long route tries thousands of stretches. The results are task.way,
-- task.order (Trace's `led`) and task.last (Trace's return). There is one scratch per running task; two are kept
-- for reuse.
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

-- A new route from a few yards beside the last one, to the same goals, joins the last one within a few floors.
-- Tracing is most of a route's cost, so only the new start is traced, up to the first point they share. The rest is
-- copied.
-- job.shape is the last route traced in full: { way, at = [floor] = its point (all but the last), last = the floor
-- it ends on, order = [floor] = place in the route (see Tier.led), extra = floors the last new start added to order }.
Pocket.REJOIN = 160            -- most floors a new start may take to reach a point of the old route
-- The first point of a traced route (`at` from the shape) that the route from floor `id` comes to, or nil.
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
-- `way` has been traced up to point `point` of `base`. Append the rest of base's points.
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
-- Adds a new start's floors to a shape's order, numbered so they come before floor `joined`, and removes those of the
-- previous start. first: [floor] = place in the new start, `joined` included.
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

local starts, goals = {}, {}    -- NearWay's
-- A floor's height in yards, or its node's height if the floor has none.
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
-- The same, but falls back to the height of the floor's tier. FloorHeight uses the node's first tier, which on top of
-- a dam may be the valley below.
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

-- A lane is the set of nodes a close-up search may look in: those of the route over nodes and the eight round each,
-- as lane[row * STRIDE + col] = true. This adds one node of the route.
function Pocket.Lane(lane, key)
	local _, row, col = Tier.Node(key)
	for dr = -1, 1 do
		for dc = -1, 1 do lane[(row + dr) * STRIDE + col + dc] = true end
	end
end

-- Adds the first n nodes of Pocket.walked to a lane, or to a new one. NearWay collects them in a list first, because
-- its job has usually begun already and needs no lane.
Pocket.walked = {}
function Pocket.Lanes(lane, n)
	lane = lane or {}
	local walked = Pocket.walked
	for index = 1, n do Pocket.Lane(lane, walked[index]) end
	return lane
end

-- Records that the close-up search for `goal` (its first floor) gave up from this cell and height, so Tier.GaveUp can
-- keep it from being tried again. One record per goal, because a followed route tries a far goal and then a near one.
function Pocket.GaveUp(search, goal, cell, up)
	search.gaveUp = search.gaveUp or {}
	search.gaveUp[goal] = { cell = cell, up = up }
end

-- Whether a search's route over nodes from `node` takes a lift or a drop. here: only check the first step.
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

-- Whether a close-up search already gave up near here: `from` is within Close.FAILED_AGAIN cells and Tier.BESIDE
-- yards of height. A floor well above or below is a different place (ruins over a city's halls), so it may still try.
function Tier.GaveUp(from, cell, up)
	return from ~= nil and math.abs(floor(from.cell / CSTRIDE) - floor(cell / CSTRIDE)) < Close.FAILED_AGAIN
		and math.abs(from.cell % CSTRIDE - cell % CSTRIDE) < Close.FAILED_AGAIN
		and (from.up == nil) == (up == nil) and (up == nil or math.abs(from.up - up) <= Tier.BESIDE)
end

-- The first `reach` yards of the route from `node` on a finished search, found floor by floor from (north, west).
-- Returns the way; nil if there are no floors here or none lead there (the route over nodes is used instead);
-- nil, true while it is still being worked out; nil, nil, true if it gave up.
-- node nil: there is no route over nodes, but the goal is within Close.FLOOR_ONLY, so look floor by floor all the
-- way and up to four times as far (a rope bridge or a ledge, whose nodes are on the valley floor below).
local function NearWay(search, node, north, west, reach, level)
	local data = search.data
	local ground = GroundOf(search.world, data)
	if not ground then return nil end
	-- Follow the route over nodes until it is `reach` yards away in a straight line, or three times that long.
	-- `at` ends as that node. cut: it stopped short of the goal. far: it stopped because of the distance.
	local at, gone, cut, far = node, 0, false, false
	local lastNorth, lastWest, lastFloor
	-- direct: a goal this near is searched for floor by floor all the way, ignoring the route over nodes. In a city
	-- that route would aim at one place after another every few steps.
	local direct = not node or (search.north and (search.north - north) ^ 2 + (search.west - west) ^ 2 <= Close.GOAL * Close.GOAL)
	-- Not if the route takes a lift or a drop: floors don't connect there, so it would go the long way round.
	if direct and node and Pocket.Rides(search, node) then direct = false end
	-- For the followed route, only look in the nodes along it (Pocket.Lane). In a forest or a city an open search
	-- would look at tens of thousands of floors.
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
		-- Stop at a lift or a drop; the route over nodes shows the rest. If you are already at one, there is
		-- nothing to find up close.
		if step == LIFT or step == FALL then
			if at == node then return nil end
			cut = true
			break
		end
		at = Onward(search, at, step)
	end
	-- The floors to aim for: the goal's if the route gets that far, and the quickest to reach wins. Else those of the
	-- node it stopped at.
	local goalCount = 0
	local costs, own
	if not cut and search.north then
		goalCount = Pocket.Floors(data, ground, search.north, search.west, goals, level, search.up)
		own = goalCount
		-- Plus the floors round them from which the goal is within reach.
		if goalCount > 0 then
			goalCount = Pocket.Reach(data, ground, search.north, search.west, goals, goalCount, level, search.up)
			-- nil: its task isn't finished.
			if not goalCount then return nil, true end
			costs = Pocket.costs
		end
	end
	if goalCount == 0 then
		if direct then return nil end
		-- Stopped for distance: end on any floor of that node's tier, so the route doesn't bend to the node's place,
		-- which may be tens of yards aside. Pocket.Then goes on from the next node. Each floor costs the steps from it
		-- to the place, so the search won't drop off a balcony just to reach the tier sooner.
		-- Stopped at a lift or a drop: end on the node's place, because that is where you board or jump.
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
	-- The floors to start from: those at (north, west), or of a cell beside it.
	local startCount = FloorsAt(data, ground, north, west, starts)
	if startCount == 0 then
		for way = 1, 8 do
			if startCount == 0 then startCount = FloorsAt(data, ground, north - ROW[way] * CELL, west - COL[way] * CELL, starts) end
		end
		if startCount == 0 then return nil end
	end
	startCount = Standing(ground, starts, startCount, north, west)
	-- A close-up search that finds nothing is the most expensive kind, so don't repeat it from the same place.
	local startCell = starts[1] % FSTRIDE
	local startUp = FloorHeight(data, ground, starts[1])
	local failed = search.gaveUp and search.gaveUp[goals[1]]
	if failed and Tier.GaveUp(failed, startCell, startUp) then
		return nil, nil, true
	end
	-- Jobs search from the goals outwards. If this one has already reached our floor, the route is known. Otherwise
	-- aim it here and let it run for what is left of this frame.
	local job = search.job
	if job and (job.ground ~= ground or not CloseFor(job, goals, goalCount)) then job = nil end
	if job then job.asked = GetTime() end
	local id = job and CloseKnown(job, starts, startCount)
	if not id then
		if job and job.done then
			-- It gave up. If it was first aimed from here, there is no route. If from elsewhere, start a new one.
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
			-- job.most: how many floors it may look at. More for the followed route (Bend.MOST), because giving up
			-- short of the goal means paying for a new search every few steps. Also more without nodes, or to a
			-- height: a balcony up a winding walkway takes a long way round.
			if reach > Close.GOAL then
				job.most = Bend.MOST
			elseif not node or search.up then
				job.most = Close.MOST * 4
			end
			job.corridor = lane and Pocket.Lanes(nil, walks) or nil
			stats.closes = stats.closes + 1
		elseif job.found then
			-- Continuing a job aimed from elsewhere: give it a full new allowance, and add this route's lane.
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
	Tier.Settle(data, ground, id)
	local began = debugprofilestop()
	-- The time comes from the route over nodes if there is one, else from the floors (64ths of a second).
	local seconds = node and Tier.Seconds(search, node) or floor(job.near[id] / CKEPT) / 64
	-- way.node: if the route is cut, the node it ends at.
	local way = { seconds = seconds, yards = 0, n = 0, goal = node and GoalFrom(search, node) or 1, cut = cut, close = true, look = {}, up = {},
		node = cut and at or nil, ids = {}, ran = {} }
	-- stands: this route starts at your position, so T.Saw can use its floors (Tier.led) to tell which one you're on.
	local rider = Tier.rider
	local stands = rider.ground == ground and rider.north and (north - rider.north) ^ 2 + (west - rider.west) ^ 2 <= Tier.LED * Tier.LED
	-- If the route joins the last one traced for these goals, only its start is traced (Pocket.Joins).
	local shape = job.shape
	local joined = shape and Pocket.Joins(job.near, id, shape.at)
	local last
	-- Otherwise trace all of it, as a task over several frames. You may have moved by the time it is done.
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
			-- You moved while it was traced: join it, or trace again if this route never meets it.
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
	-- reached: it ends on a floor added by Pocket.Reach, not on one of the goal's. Move the last point to the spot on
	-- that floor nearest the goal.
	local reached = false
	for index = 1, costs and goalCount or 0 do
		if goals[index] == last then
			reached = not joined and costs[index] > 0
			-- Take out the extra cost Pocket.Reach added for a wall. It isn't walking time.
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
	-- The goal's floor may have no height (the only floor of open ground). Use the goal's height then.
	if search.up ~= nil and way.n >= 1 and way.up[way.n] == nil then
		for index = 1, own or 0 do
			if goals[index] == last then way.up[way.n] = search.up end
		end
	end
	local took = debugprofilestop() - began
	if took > stats.shapeMost then stats.shapeMost = took end
	return way
end

-- Pockets ------------------------------------------------------------------------------------------
-- A node has one place, wherever most of its ground is. Over a cave that is the hill, so the cave (a mine, a hollow
-- under a cliff) can be a pocket: nodes that no link leads into or out of, with no route over nodes to anything in it.
-- With floor data the way in is found floor by floor instead, once per search: from the goal out to the nearest nodes
-- round it that the heart reaches. Those are its "ways in". The search over nodes then goes to them, and
-- search.inside has the seconds from each to the goal and the floors between, which WayOf follows.
-- If you are in a pocket yourself, Pocket.Exit finds the way out to a node that leads to the heart.

-- Keeps the floors of into[1 .. n] that are on `level`. Returns how many.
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
-- Whether a floor is within Tier.UP_NEAR yards of height `up`. nil if the floor has no height.
function Pocket.IsHigh(ground, id, up)
	local cell = id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local height = select(5, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE)))
	if height == nil then return nil end
	return math.abs(height - up) <= Tier.UP_NEAR
end
-- Fills `into` with the floors a goal may be on and returns how many. If none is under it (a crate, a counter), those
-- of the nearest cell that has any, up to Close.GOAL_ROUND cells away. They are narrowed to `level` and then to
-- height `up`, but only if any match.
function Pocket.Floors(data, ground, north, west, into, level, up)
	local count = FloorsAt(data, ground, north, west, into)
	-- No floor and no height given: pick the same floors as Tier.Goals.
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
		-- None at that height (someone behind a counter): look in the cells round it.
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
		-- Prefer dry floors, so a goal at a pier's end isn't the sea under it. Tier.Goals does the same.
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

-- The spot on floor k of cell (r, c) nearest a place: the place itself if it is on the floor, else the middle of the
-- nearest quarter-cell. Returns north, west and the yards from the place to the floor's edge.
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

-- Whether a floor leads anywhere at all. Some are shut inside a wall.
function Pocket.Leads(tile, at, k)
	local steps = Floor(tile, at, k)
	for way = 1, 8 do
		if Leads(tile, at, k, way, steps) > 0 then return true end
	end
	return false
end

-- Pocket.Reach adds the floors from which you can talk to someone at the goal, after the goal's floors in
-- into[1 .. count]. You can't always walk to an NPC: an auctioneer behind an invisible wall, a banker behind a counter,
-- someone in a cave whose only floor data is the hilltop. Added are floors up to Close.GOAL_ROUND cells away that are
--   * within Pocket.REACH yards of the goal, measured from the floor's edge and in height. With no `up`, the height
--     is that of the nearest floor in the goal's cell that leads anywhere.
--   * on `level`, if given. Indoors the room decides and `level` isn't checked.
--   * not water, if the goal is on land
-- costs[index] gets 64ths of a second: 0 for the goal's floors, and for the rest the steps from there to the goal
-- at edge speed, so the goal's floor wins if you can walk to it. A floor on the other side of a wall costs
-- Pocket.WALLED more and is a last resort. That means another room indoors (Pocket.Theirs), and outdoors a floor that
-- isn't a short walk from the goal's (Pocket.Joined).
-- Returns the new count, or nil while its task is still running. Cached by place.
Pocket.REACH = 5.5             -- yards: the game lets you talk at five yards, plus the NPC's size
Pocket.JOIN = floor(24 / CELL * STEP * TIGHT)   -- 64ths of a second: a "short walk", 24 yards at edge speed
Pocket.WALLED = 90 * 64        -- 64ths of a second: must be more than the walk round to a door
Pocket.costs, Pocket.had, Pocket.heights = {}, {}, {}
Pocket.reached = setmetatable({}, { __mode = "k" })   -- [ground] = { [place] = { n, id, cost, id, cost, ... } }
Pocket.joinJob = { near = {}, heap = { n = 0 }, wanted = {}, most = 4000, wade = WADE, lean = 0, cap = Pocket.JOIN }
Pocket.reaching = setmetatable({}, { __mode = "k" })   -- [ground] = { [place] = its running task }
Pocket.reachedMod = setmetatable({}, { __mode = "k" })   -- as `reached`, for calls with a level or height: one table per pair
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

-- The number of the room a floor is in. 0: outdoors, or not known.
function Pocket.Room(ground, id)
	local cell = id % FSTRIDE
	local r, c = floor(cell / CSTRIDE), cell % CSTRIDE
	local room = select(9, Floor(CellIn(ground, r, c), (r % CELLS) * CELLS + c % CELLS, floor(id / FSTRIDE)))
	return room or 0
end

-- The room that all of the goal's floors (into[1 .. count]) are in. nil outdoors or if they are in several.
-- You can only talk to someone in a room from inside it, however near its wall you are.
function Pocket.Theirs(ground, into, count)
	local room
	for index = 1, count do
		local each = Pocket.Room(ground, into[index])
		if each == 0 or (room and each ~= room) then return nil end
		room = each
	end
	return room
end

-- Searches outwards from the goal's floors (into[1 .. count], in cell row, col) for Pocket.JOIN. Returns the job's
-- `near` table: a floor is a short walk away if it has an entry of at most Pocket.JOIN there. The second value is true
-- if the goal is shut in: the search ran out of floors before the limit (behind an invisible wall, in a booth).
function Pocket.Joined(ground, into, count, row, col)
	-- A planter uses a separate job because it can pause in here.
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

-- Does the work of Pocket.Reach. scratch: a table with separate costs, had and heights, needed if it can pause.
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
					-- With a height given, only floors that have one count, as in Pocket.Floors.
					local height, rise = up == nil and FloorHeight(data, ground, id) or select(5, Floor(tile, at, k)), nil
					for _, each in ipairs(heights) do
						if height and (not rise or math.abs(each - height) < rise) then rise = math.abs(each - height) end
					end
					ok = rise ~= nil and edge * edge + rise * rise <= reach * reach
				end
				if ok then
					-- At least the walk from here to the goal's cell, so a goal floor you can walk to always wins.
					local dr, dc = math.abs(r - row), math.abs(c - col)
					local steps = (dr == 0 and dc == 0) and STEP or (dr < dc and dr * SLANT + (dc - dr) * STEP or dc * SLANT + (dr - dc) * STEP)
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

-- Whether a goal on `level` must be treated as a pocket (see Begin): it has a floor on that level, but its node is on
-- another level and has no tier on this one (a cave under a hill, too small for a tier). Cached by place. Runs as a
-- task because unpacking the floors can take a while; nil until it is done.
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

-- The same for a goal at height `up`: returns the level of its floor if none of the node's tiers cover that height,
-- else false.
Tier.SPLIT_UP = 12             -- yards from the place's height that still count as covered when a node has one tier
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

-- Corrects a goal's level when it doesn't fit its height. The height is exact; the level may have been read off the
-- wrong floor. A shop in Ironforge that is missing from the data only has the mountain's top in its cells, 130 yards
-- above. Asked for "on the ground" at the hall's height, the route left the city and went over the mountain.
-- So if there are floors at height `up` (in the goal's cell or the nearest round it, as in Tier.Goals), none of them is
-- on `level`, and no floor in the goal's cell on `level` could be that high, this returns the level of those floors.
-- The maps call this every frame, so it is cached per world, with place, level and height packed into one number.
Tier.FAR_UP = 40               -- yards a floor with no height may be from its node's (a node covers 33 yards of hillside)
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

-- Fills Pocket.found with four values for each tier of a node: the floor its place is on, its key, whether the heart
-- reaches it, and whether it leads to the heart. Returns how many tiers.
Pocket.found = {}
function Pocket.Places(data, row, col)
	local found, count = Pocket.found, 0
	for tier = 0, Tier.Of(data, row, col) - 1 do
		local key = tier * Tier.SPAN + row * STRIDE + col
		local north, west, _, _, _, which, what = Tier.Place(data, key)
		if north then
			local cellRow, cellCol = CellAt(data, north, west)
			found[count * 4 + 1], found[count * 4 + 2] = which * FSTRIDE + cellRow * CSTRIDE + cellCol, key
			-- A ride out counts as leading to the heart: a door with a lever, in a tunnel shut at both ends.
			found[count * 4 + 3] = floor(what / REACHED) % 2 == 1
			found[count * 4 + 4] = floor(what / LEAVES) % 2 == 1 or (data.liftOut ~= nil and data.liftOut[key] ~= nil)
			count = count + 1
		end
	end
	return count
end

-- The close-up job that finds a search's ways in: outwards from the floors of each goal the heart doesn't reach
-- (search.off, five values each) to the places of nodes round it that the heart does reach. It starts from the floors
-- on search.level, or on the level of the goal's node. nil if there is nothing to look for.
function Pocket.InJob(search, ground)
	local data, off, into, round = search.data, search.off, Pocket.places, Pocket.ROUND
	local job = { key = search.key, data = data, ground = ground, water = search.water, near = {}, heap = { n = 0 }, wanted = {}, looked = 0,
		most = Pocket.MOST, wade = search.water and 1 or WADE, lean = 0, row = 0, col = 0, goalOf = {}, ways = {}, nodes = {} }
	for index = 1, #off, 5 do
		local row, col = off[index + 3], off[index + 4]
		local tile, at = Record(data, row, col)
		local level = search.level or byte(tile, at + 11)
		local count = Pocket.Floors(data, ground, off[index + 1], off[index + 2], into, level, search.up)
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

-- Runs a job for ways in for up to `ms` milliseconds. Each wanted floor it reaches is a way in (job.ways, with its
-- node in job.nodes). job.finished is set after Pocket.WAYS of them, once it is Pocket.SPARE past the first, or when
-- nothing is left.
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

-- The ways in a finished job found, cached in Pocket.ins[key]: a list of { node, ticks, goal, way = the floors from the
-- node's place to the goal }, or false for none.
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

-- Adds the ways in to a search, once. true: added, so ask the search again. "working": still looking. nil: none, or
-- already done. wait: don't return until they are found.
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
		-- If none led out, don't try the goal's floors on other levels. At a cliff the other floor is the lake below,
		-- and that way in is a swim to a wall.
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
	-- The new ways in may be quicker, so answers marked as sure may be wrong (see Sure).
	wipe(search.sure)
	search.sure.n = 0
	return true
end

-- The way out of a pocket: from the floor at (north, west), in node (row, col), to the nearest place of a node that
-- leads to the heart. Returns a way with `seconds`, `north`, `west` and `key` (that node's place and key) and `ride` (a
-- lift or lever starts there), "working" while it is being found, or nil for none. Only the job for the last node is
-- kept, with its results per starting floor.
function Pocket.Exit(data, ground, world, north, west, row, col, wait)
	local starts = Pocket.places
	local count = Pocket.Floors(data, ground, north, west, starts)
	if count == 0 then return nil end
	-- Only from the floor you're on. From the mountain's top above your tunnel, the route ran through the wall.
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
		job.none = job.heap.n == 0   -- no node round here leads to the heart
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

-- Answer for someone in a pocket: the time of their way out plus the time from where it ends. Returns what Answer does,
-- then the way out (for Pocket.Lead). nil if they aren't in a pocket or there is no way out.
function Pocket.Out(search, north, west, row, col, wait, key)
	local data = search.data
	-- Stop if this node already leads out. Its way out would be itself, and Answer and this function would call each
	-- other until the stack overflows.
	local from = key or row * STRIDE + col
	if select(3, What(data, from)) or (data.liftOut and data.liftOut[from]) then return nil end
	local ground = search.world and GroundOf(search.world, data)
	if not ground then return nil end
	local out = Pocket.Exit(data, ground, search.world, north, west, row, col, wait)
	if out == "working" then return nil, "working" end
	if not out or out.key == key then return nil end
	-- The way out is a ride inside the pocket (a gate's lever in a tunnel). That connects the pocket's links to the
	-- rest, so ask again from here, once. That way the far gate is considered too, and not only the nearest.
	if out.ride and not search.done and not search.joined and search.joinedNode == key then
		search.joined = true
		return Answer(search, north, west, wait)
	end
	local seconds, goal, more, node = Answer(search, out.north, out.west, wait, out.key)
	if seconds then return seconds + out.seconds, goal, more, node, out end
	if goal == "far" then return nil, goal, more + out.seconds end
	return nil, goal
end

-- Joins a way found floor by floor (`first`) and a way over nodes that starts where it ends, as one way taking
-- `seconds`. first's points are marked in way.fine. The result is cached on `first`, because this is called every frame
-- while the rest is worked out. So never change a way after handing it out.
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

-- Puts a way out (Pocket.Exit) in front of a way. Returns `way` unchanged if there is none. Cached per way.
function Pocket.Lead(out, way)
	if not out or not way then return way end
	local led = out.leds[way]
	if led then return led end
	led = Pocket.Then(out, way, way.seconds + out.seconds)
	out.leds[way] = led
	return led
end

-- Continues the jobs for ways in and out: up to `ms` milliseconds for those of the followed route (focus) and those
-- someone waits for, up to `spare` for the rest. Called by T.Work. Returns true if one finished.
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
						Pocket.Done(job)
						Pocket.pending[job] = nil
					end
				end
				if not Pocket.pending[job] then any = true end
			end
		end
	end
	return any
end

-- Which levels a place has floors on, as three booleans: ground, under, above. nil if there is no floor data.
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

-- Whether a place is on a ledge over a drop: it has no floor, and the floors round it differ a lot in height. The route
-- ends on the highest of them (Tier.Unfloored), and you jump down the rest.
function T.Ledge(world, north, west)
	local data = T.data.nodes[world]
	local ground = data and GroundOf(world, data)
	if not ground then return false end
	local row, col = CellAt(data, north, west)
	local _, top, bottom = Tier.Unfloored(data, ground, row, col)
	return top ~= nil and top - bottom > Tier.UP_NEAR
end

-- Whether you can only swim at a place. false if it has any dry floor (a shore, a bridge, a pier), nil if there is no
-- floor data.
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
-- New lifts are learned as you ride them. You stand still for a while (waiting, then riding), then step off onto a
-- floor close by that is well above the one you stood on and can't be reached from it in a few steps. Only rides up are
-- learned: the way down is the same lift, and a ride down looks like falling off a cliff. T.Saw must not be called for
-- flights or ghosts, because those go anywhere.
-- They are used at once, and saved in ShyWayDB.lifts as { world, foot north, foot west, head north, head west,
-- seconds }. Data\Lifts.lua has the lifts that ship.
local NEAR_STEPS = 6           -- cells: "a few steps"
-- STILL: yards you may drift and still count as standing. STILL_FOR: seconds you must stand. OFF: most yards you may
-- step off by. RISE: least yards up. MOST: longest ride kept, in seconds.
local Ridden = { STILL = 1.5, STILL_FOR = 5, OFF = 15, RISE = 12, MOST = 90 }
-- Where you were last seen: world, ground, floor (nil: not known), north, west, since (when you came to stand there),
-- seen (when T.Saw last ran), choices (the possible floors, if floor is nil), how, by and doubt (see Tier.SettleFloor).
local rider = {}
local seen, near, todo = {}, {}, {}
Tier.rider, Tier.NEAR_STEPS, Tier.wanted = rider, NEAR_STEPS, {}
Tier.PEAK = 60                 -- yards: an outdoor floor this far above an underground one doesn't settle where you are,
                               -- even if the game says you're outdoors (see Tier.Heard)
-- Moving more than JUMP yards, faster than FASTEST yards a second, is a teleport.
Tier.JUMP = 40
Tier.FASTEST = 80

-- The floors a few steps lead to: near[floor] = the fewest steps to it. The table is reused by the next call.
-- walking: leave out steps that fall off an edge (Tier.FALL_STRAIGHT, FALL_CORNER).
-- targets[1 .. count]: stop once all of these are reached. Their step counts are right; the rest of `near` is partial.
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
-- NearFloors from the floor you're on, cached while you stay on it. Building the quest route asks for it a dozen times
-- in a town, and each search covers about a hundred floors.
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

-- Saves a lift you rode so routes can use it. Returns true if it is a lift, saved before or not, and false if there is
-- no lift model at its foot (Tier.LiftAt).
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

-- Narrows into[1 .. count] to the floors you can be on when the game says you're indoors (or not): underground floors
-- count as indoors, all others as outdoors. If none match, all are kept. Returns how many.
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

-- If no route leaves the floor you seem to be on, you probably aren't on it: it is terrain under a city's streets, or
-- a bit of a shop cut off from the nodes. The game doesn't give your height, so this picks the likeliest floor nearby
-- that leads somewhere, by distance plus the weights below. Returns its tier's key, or nil.
Tier.RESEAT = 3                -- cells to look, each way (about 12 yards)
Tier.RESEAT_PULL = 2           -- yards added per yard of height off Tier.guess
Tier.RESEAT_WEAK = 0.25        -- without a guess: yards added per yard of height off your last floor
Tier.RESEAT_HALLS = 40         -- yards added to a floor that isn't underground, if you're inside an underground city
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

-- Answer again from the floor you're more likely on (Tier.Reseat), when yours leads nowhere. Only once (key: we came
-- from here already), and not if your floor is certain: you picked it, or a creature near you is on it. Then you are
-- shut in and there is no route; moving you up onto the mountain above drew the line through the tunnel's wall.
-- Only "seen" is certain (see Tier.SettleFloor). "walked" is also set the first time you're seen at a spot with one
-- floor, such as a cut-off bit of a Stormwind shop. "kept" has been wrong after a resurrection.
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

-- The lever you must pull on the way to a place: the nearest one that opens a gate your route goes through, if you are
-- on its side of the gate. Returns { north, west, yards (to it), pull (you're close enough), wrong (you're next to a
-- lever for a different gate) }, or nil if there is none or it isn't known yet. The table is reused.
Tier.LEVER_NEAR = 30           -- yards: close enough to be told to pull it
Tier.LEVER_LOOK = 600          -- yards: levers further away are ignored
Tier.LEVER_SLACK = 20          -- seconds the walk to a gate may take beyond a straight walk
Tier.lever, Tier.leverFeet = {}, {}
function T.Lever(world, north, west, toNorth, toWest)
	local doors = T.data.doors and T.data.doors[world]
	local total, on, wrong
	for index = 1, doors and #doors - Tier.DOOR + 1 or 0, Tier.DOOR do
		local side = doors[index + 9]
		if side > 0 and not Tier.Opens(doors[index + 7], doors[index + 8]) then
			local ln, lw = doors[index + 10], doors[index + 11]
			local yards = sqrt((ln - north) ^ 2 + (lw - west) ^ 2)
			-- You're on the lever's side if the walk there is roughly straight.
			local near = side == 1 and index or index + 3
			local inside = false
			if yards <= Tier.LEVER_LOOK then
				local to = T.Ask(world, north, west, doors[near], doors[near + 1])
				inside = to ~= nil and to <= yards / WALK * 1.5 + Tier.LEVER_SLACK
			end
			if inside then
				if not total then
					-- If the place can't be walked to (a ledge), use its foot, as the route does.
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
				-- The route goes through this gate if the walk to it plus the rest from its far side make up the total.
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

-- Why there may be no route from (north, west) to a place, for the guide to explain. Returns
--   shut: true if you're on a floor with no way out on foot (a ledge you fell to, a room that locked behind you)
--   door: the nearest door you can't open, as { key, pick, lever (one opens it from one side) }. Nearest to you if
--     you're shut in, else to the place.
-- nil while it is still being worked out, or without ground data.
Tier.DOOR_NEAR = 300           -- yards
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

-- Whether you're in a pocket with no way out on foot: true, false or "working". Always false unless your floor is
-- certain (you picked it, or see Tier.SURE).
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

-- Whether your map is an underground city (T.data.inside: Ironforge, the Undercity). Those maps have no terrain, so you
-- must be in the halls and not on top. IsIndoors() can't tell: it says you're outdoors in Ironforge.
function Tier.Inside()
	local inside = T.data.inside
	if not inside then return false end
	local map = C_Map.GetBestMapForUnit("player")
	if map == nil or (issecretvalue and issecretvalue(map)) then return false end
	return inside[map] == true
end

-- Fills `into` with the underground floors at a spot, or in its cell if the spot has none (beside a wall or a counter).
-- Returns how many.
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

-- The height you land at after a flight: that of the flight master, if one is known within LAND_NEAR yards (stops from
-- Journey.lua). In most cities that is a tower's top, in Ironforge a hall under the mountain. true if none is known.
Tier.LAND_NEAR = 60            -- yards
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

-- fn(world, north, west) returns the likely height there, or nil. T.Saw uses it when there are several floors and yours
-- isn't known.
function T.SetGuess(fn)
	Tier.guess = fn
end

-- Uses IsIndoors() to narrow ids[1 .. count]: the matching floors are moved to the front. Returns how many match, and
-- whether that told us anything. It doesn't if all floors match, or if the game says outdoors and one of the other
-- floors is Tier.PEAK yards or more below: it also says outdoors inside Ironforge's mountain. A mine isn't that deep
-- under its hill, so there you count as being on the hill.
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

-- Sets your floor to the one on level `look` in ids[1 .. count] nearest `height`, or nearest your last floor's height.
-- Returns it, or nil if that level has none.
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

-- rider.how says how we know your floor:
--   "walked"  you walked onto it from a spot with only one floor, or your height was given
--   "flight"  you landed by the flight master
--   "seen"    a creature near you is on it (T.Sighted; rider.by is its name)
--   "game"    IsIndoors() decided it (Tier.Heard)
--   "guess"   nothing better: the usual height round here, or the quickest route
--   "kept"    you were on it when you died or logged out at this spot (Tier.Unkeep)
-- It stays the same as you walk on. If you walk where the floor doesn't lead (through a wall), it is decided again.
-- What you pick (T.Pick) beats everything, then a creature. IsIndoors() only overrides "guess" and "kept", after
-- Tier.DOUBT looks in a row, because the game calls some caves outdoors.
Tier.DOUBT = 4                 -- looks, about a second apart
Tier.SIGHT_NEAR = 45           -- yards: a creature only counts this near where it was seen
Tier.floorsHere = {}
Tier.sight = {}                -- the last creature seen: world, north, west, look, up, name, used

-- Runs in each T.Saw: sets rider.hasGround, hasUnder, hasAbove and many, then corrects your floor in the order above.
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
		-- Only one level here, so what you picked earlier no longer applies.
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

-- Call this with your position as you move. It tracks which floor you're on and learns lifts. now: GetTime(). up: your
-- height, if known; the game doesn't give it. Sends SHY_TERRAIN "floor" when your level changes, how sure it is, or
-- whether the spot has several.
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
	-- After a teleport (hearthstone, portal) your old floor says nothing about the new one, so start fresh.
	local last, gone = rider.seen, rider.north and sqrt((north - rider.north) ^ 2 + (west - rider.west) ^ 2) or 0
	rider.seen = now
	local jumped = last and now and gone > Tier.JUMP and gone > (now - last) * Tier.FASTEST
	local fresh = rider.world ~= world or rider.ground ~= ground or jumped
	-- In an underground city only underground floors count. Drop your floor if it isn't one.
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
		-- Work out your floor from scratch. In order: the height given, the only floor here, the floor you died or
		-- logged out on, the flight master's height, the floor a route from here started on, IsIndoors(), and the
		-- usual height round here. If several are left, floor stays nil with rider.choices, and the floor of the
		-- quickest route decides (Answer).
		local first, best
		local how = "walked"
		if up then
			-- Floors at the exact spot first, then any in its cell.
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
		-- Always call Tier.Unkeep, even if `first` is known: it must be cleared at the first look.
		if not up then
			local kept, keptHow = Tier.Unkeep(data, ground, world, north, west, seen, count)
			if kept and not first then
				-- The kept floor may have been wrong. If IsIndoors() leaves a single floor, that wins.
				local named, heard = Tier.Heard(data, ground, seen, count)
				if heard and named == 1 and seen[1] ~= kept then
					first, how = seen[1], "game"
				else
					first, how = kept, keptHow
				end
			end
		end
		if first or up then
			-- Already decided, or `up` matched no floor.
		elseif Tier.landed then
			-- The floor nearest the flight master's height (Tier.LandedAt), or the top one if that isn't known.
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
		-- IsIndoors() goes before the guess because it is about you. The guess (T.SetGuess) is about the place: a cave
		-- full of wendigos doesn't mean you aren't on the hill above.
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
	-- You moved. Your new floor is the one the fewest walking steps lead to from your last one. Any floor in the cell
	-- counts, with those at the exact spot first: a yard past a bridge's edge you are still on the bridge, not in the
	-- river. Floors on the followed route (Tier.led) win, unless they are more than Tier.BACK floors behind you: next
	-- to a ramp, the ground beside it is as near as the ramp, and a winding route also passes the turn below.
	-- If no walking steps lead to one, allow falls (you jumped down), but only to floors at the exact spot.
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
	local curUp = FloorHeight(data, ground, rider.floor)
	local bestExact, bestAny
	for index = 1, n do
		local steps = reach[wanted[index]]
		if steps then
			if index <= count and (not bestExact or steps < bestExact) then bestExact = steps end
			if not bestAny or steps < bestAny then bestAny = steps end
		end
	end
	local cap = bestExact or bestAny
	for pass = 1, 2 do
		for index = 1, n do
			if bestExact and index > count then break end
			local id = wanted[index]
			local steps = reach[id]
			local nearUp = not curUp
			if curUp and pass == 1 then
				local idUp = FloorHeight(data, ground, id)
				nearUp = not idUp or math.abs(idUp - curUp) <= 3.0
			end
			if steps and (pass == 2 or (led[id] and nearUp and (not turn or led[id] >= turn - Tier.BACK) and steps <= cap))
				and (not least or steps < least) then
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
		-- Still none. If you just rode a lift, take the highest. Otherwise the one nearest your last height: under
		-- Ironforge's mountain you're still in the halls.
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
			-- You seem to have walked through a wall, so your last floor may have been wrong. Let IsIndoors()
			-- narrow the floors first.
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

-- The height of the floor you're on, in yards. nil if it isn't known or you're in another world.
function T.Up(world)
	if rider.world ~= world or not rider.floor then return nil end
	return FloorHeight(T.data.nodes[world], rider.ground, rider.floor)
end

-- Returns the level you're on (nil: not known), how we know (rider.how, or "yours" if you picked it), the creature's
-- name for "seen", then whether there is a ground, under and above level. Nothing where there is only one level.
function T.Floor()
	if not rider.many or not rider.ground then return nil end
	local look = rider.floor and Tier.LookOf(rider.ground, rider.floor)
	return look, Tier.pick ~= nil and "yours" or rider.how or "guess", rider.by, rider.hasGround, rider.hasUnder, rider.hasAbove
end

-- The level you're on (T.GROUND, T.UNDER, T.ABOVE) and how we know (as T.Floor), or nil. Unlike T.Floor it also answers
-- where there is one level. The maps call it often, so keep it cheap.
function T.Level()
	if not rider.floor or not rider.ground then return nil end
	return Tier.LookOf(rider.ground, rider.floor), Tier.pick ~= nil and "yours" or rider.how or "guess"
end

-- Whether there are floors on more than one level where you are. Called for every creature you point at.
function T.Many()
	return rider.many == true
end

-- Sets your level by hand (T.GROUND, T.UNDER, T.ABOVE). It lasts until you reach a spot with only one level.
-- nil: work it out again.
function T.Pick(look)
	if Tier.pick == look then return end
	Tier.pick = look
	-- Also forget the floor your last route started on. That came from your pick.
	if look == nil then
		rider.floor = nil
		if rider.ground then stood[rider.ground] = nil end
	end
	Tier.Again()
	Tier.News("floor")
end

-- Call this when you point at or target a creature here whose level is known. up: its height, if known. The same level
-- again near the same place changes nothing.
function T.Sighted(world, north, west, look, up, name)
	local sight = Tier.sight
	if sight.used ~= nil and sight.world == world and sight.look == look and rider.how == "seen"
		and (sight.north - north) ^ 2 + (sight.west - west) ^ 2 <= Tier.SIGHT_NEAR * Tier.SIGHT_NEAR then
		return
	end
	sight.world, sight.north, sight.west, sight.look, sight.up, sight.name, sight.used = world, north, west, look, up, name, false
	Tier.Again()
end

-- Your floor is saved when you die, log out or reload, because you come back to about the same spot. So reloading in a
-- tunnel leaves you in the tunnel. It is ShyWayDB.floors[character GUID] = { world, north, west, look, up, how, pick }.
-- The first T.Saw afterwards uses it if you are within KEPT_NEAR yards, and clears it either way.
Tier.KEPT_NEAR = 40            -- yards: you can resurrect about this far from your body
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
-- The saved floor among ids[1 .. count] and its rider.how, or nil. Clears it, and restores what you had picked.
function Tier.Unkeep(data, ground, world, north, west, ids, count)
	local floors, who = Kept()
	local kept = floors[who]
	-- Don't use it up while you're dead: pointing at a creature calls T.Saw then too.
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

-- Runs T.Saw again at your last position, so a pick or a creature takes effect at once.
function Tier.Again()
	if rider.world and rider.north then T.Saw(rider.world, rider.north, rider.west, GetTime()) end
end

-- Each world's ground ------------------------------------------------------------------------------
-- A world's ground data is several megabytes, so there is one load-on-demand addon per world,
-- ShyWay_Ground_<world>. It loads right after the loading screen when you first enter that world. Until then nothing
-- is known there, callers use a straight line, and SHY_TERRAIN "ground" tells them when it is ready.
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
-- Whether ground data is installed for any world (Shy Ground is a separate download). Without it routes are straight
-- lines and the choice about roads does nothing.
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

-- Updates what you can do now to drop off cliffs or cross water (see "Slowed falls"), and sends SHY_TERRAIN "moves" if
-- it changed. Runs whenever a spell, reagent or cooldown may have changed, and when you die or come back. Ghosts walk on
-- water, take no fall damage, and ignore roads and danger, because nothing attacks them.
local function Moves()
	Tier.wake = nil
	local deep, by, glide, glider = FallDeep()
	-- A spell is on cooldown: check again when it ends.
	local wake = Tier.wake
	if wake and wake ~= Tier.woken and wake > GetTime() then
		Tier.woken = wake
		C_Timer.After(wake - GetTime() + 0.05, Moves)
	end
	local water, on = WaterWalk()
	local dead = UnitIsDeadOrGhost("player") == true
	if dead then
		water, on = true, nil
		deep, by, glide, glider = Tier.GHOST_FALL, nil, 0, nil
		Tier.mayFall = true
	end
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
-- Whether a spell is one of our fall or water spells that has a cooldown. SPELL_UPDATE_COOLDOWN fires on every cast in
-- a fight, so other spells are ignored. The event's spell can be nil or secret, and then it could be any.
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
		-- Wait a frame so this doesn't add to the cost of looting.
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
	-- UnitIsDeadOrGhost can still give the old answer during these events, and is briefly false when you release.
	if event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
		C_Timer.After(0.5, Moves)
		C_Timer.After(2, Moves)
	end
	if (event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LEVEL_UP") and Tier.Doorways(true) then Tier.News("moves") end
end)
Shy:On("SHY_SPELLS", function() Moves() end)
-- Lockpicking opens more doors as it goes up. Keys are covered by BAG_UPDATE_DELAYED above.
Tier.picks = CreateFrame("Frame")
Tier.picks:RegisterEvent("SKILL_LINES_CHANGED")
Tier.picks:SetScript("OnEvent", function()
	if Tier.Doorways(true) then Tier.News("moves") end
end)

-- T.Moves returns: how many yards you can drop now (0: none) and the spell for it, whether you can walk on water and
-- the spell, how many yards down you can glide and the spell.
-- T.SetFall and T.SetWater override this. nil: go by your spells again.
function T.Moves() return fallDeep, fallSpell, waterOn, waterSpell, glideDeep, glideSpell end
function T.SetFall(yards, glide)
	fallSet, glideSet = yards, glide
	Moves()
end
function T.SetWater(on)
	waterSet = on
	Moves()
end

-- How this character's routes use roads (see "Roads"):
--   "high"    stay on roads where the mobs beside them are too high for you (the default)
--   "auto"    the same, but already for mobs up to Tier.ROAD_NEAR levels below you
--   "always"  always stay on roads
--   "never"   always take the shortest route
-- T.Paths and T.SetPaths get and set it. It is saved in ShyWayDB.roads[character GUID], with nothing saved for the
-- default. T.Roads returns the mode in effect now, or false. SHY_TERRAIN "roads" is sent when it changes and when you
-- level up.
-- T.PATHS lists the choices for Settings and the minimap, least careful first. sub is the line under the name; for two
-- of them Tier.Past fills in the mob level that counts as dangerous at your level now.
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
-- A setup step without a page. Running it sets the default.
if Shy.Setup then
	Shy.Setup.Step({ id = "paths", order = 90, title = "Paths", Run = function() T.SetPaths("high") end })
end
function T.Roads()
	return (Tier.Kept())
end
Tier.levelled = CreateFrame("Frame")
Tier.levelled:RegisterEvent("PLAYER_LEVEL_UP")
Tier.levelled:SetScript("OnEvent", function()
	-- UnitLevel can still return the old level during the event.
	C_Timer.After(1, function() Tier.News("roads") end)
end)

-- Calls T.Saw with your position, unless you're dead or on a flight. It runs every second while you move, and once when
-- you stop. Shy.Moving also counts being carried by a lift or a boat. Tier.Watch starts and stops the ticker.
Tier.Look = Shy.Clocked("ground: which floor you stand on", function()
	if T.asleep or next(T.data.floors) == nil then return end
	local now = GetTime()
	Tier.lookedAt = now
	local dead = UnitIsDeadOrGhost("player") == true
	if dead ~= (Tier.dead == true) then Moves() end
	if UnitOnTaxi("player") or dead then
		if not UnitOnTaxi("player") and rider.floor then Tier.Keep() end
		rider.floor = nil
		Tier.flying = UnitOnTaxi("player") or nil
		return
	end
	-- After a flight you're at the flight master's height. Standing uses this until a route starts from there.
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
-- The ticker's callback. Skips a turn if something else just called Tier.Look.
function Tier.Looking()
	if GetTime() - (Tier.lookedAt or -math.huge) >= Tier.LOOK * 0.95 then Tier.Look() end
end
-- Runs the ticker while you move, and stops it when you stand still, fly, have no ground data or turned ShyWay off.
-- If your floor is only a guess, it runs a little longer after you stop, because Tier.SettleFloor needs Tier.DOUBT
-- looks to correct it (after a resurrection in a tunnel, for example).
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
	if not moving then Tier.Look() end
	Tier.Watch()
end)
-- "way" is sent when ShyWay is turned on or off.
Shy:On("SHY_TERRAIN", function(why)
	if why == "ground" then Tier.Look() end
	if why == "ground" or why == "way" or why == "floor" then Tier.Watch() end
end)
-- Look again after a resurrection or when IsIndoors() changes. It can still be the old value during the event, so wait
-- a second.
Tier.woke = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST", "ZONE_CHANGED_INDOORS" }) do Tier.woke:RegisterEvent(event) end
Tier.woke:SetScript("OnEvent", function()
	C_Timer.After(1, function()
		Tier.stillLooks = 0
		Tier.Look()
		Tier.Watch()
	end)
end)
Shy:On("SHY_FLIGHT", function()
	Tier.Look()
	Tier.Watch()
end)

-- A way over nodes starts at the place of the node you're in, which may be behind you. If you are already nearer the
-- second point than that, this returns a copy that starts at you. The original belongs to the search.
local function Ahead(way, north, west)
	if not way or way.n < 3 then return way end
	local dn, dw = way[4] - way[1], way[5] - way[2]
	if (north - way[4]) ^ 2 + (west - way[5]) ^ 2 >= dn * dn + dw * dw then return way end
	-- Cached for the same position, because this is called every frame.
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

-- The whole followed route: the first Bend.LEAD yards floor by floor (or search.nearReach, if that is further), then
-- over nodes from there. The start can't be over nodes, because a node's place may be on a ledge up the cliff you're at
-- the foot of. Returns nil if nothing is found up close, and nil, true while it is being worked out.
function Bend.Begun(search, node, north, west, level)
	-- If the search gives up on that distance, only try Bend.NEAR yards from then on. The floors may not connect where
	-- the nodes do, but the start (through a door, say) should still be exact.
	local reach = search.leadNear and Bend.NEAR or max(search.nearReach or 0, Bend.LEAD)
	local near, working, gave = NearWay(search, node, north, west, reach, level)
	if gave and reach > Bend.NEAR then
		search.leadNear = true
		near, working = NearWay(search, node, north, west, Bend.NEAR, level)
	end
	if not near or not near.node then return near, working end
	return Pocket.Then(near, WayOf(search, near.node), near.seconds)
end

-- Does the work of T.AskWay for one level. Returns the way and a state: nil for a finished answer; "working", with the
-- last known way (a step or two old) if there is one; "rough" for a followed route that is over nodes only because the
-- floors gave none; "far" if the goal is out of the search's reach.
-- split: the level, if the goal has to be treated as a pocket (Pocket.Split).
function Pocket.AskWay(world, north, west, a, b, reach, level, lead, split, up)
	local asked = split or level
	Tier.refused = false
	local search = SearchFor(world, a, b, lead, asked, up)
	-- Refused: too many searches right now. Ask again later.
	if not search then return nil, Tier.refused and "working" or nil end
	-- Other callers may have used up this search's allowance before it got to us. For the followed route, start a new
	-- one so it doesn't come back as too far.
	if lead and search.looked >= (search.lead and LONG or WORN) then
		local _, _, node = From(search.data, north, west, world)
		-- Not if its full allowance was too short from about here already.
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
	-- T.Work serves the followed route first. If the search was last steered with a shorter reach, clear toKey so it is
	-- steered again with the full one.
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
		-- It ends at a lift or a drop: add the rest over nodes, so the ride or the fall shows.
		if way and way.node and Pocket.Rides(search, way.node, true) then return Pocket.Then(way, WayOf(search, way.node, reach), way.seconds) end
		if way then return way end
		-- Return the way over nodes in the meantime, so there is something to show.
		if working then return out and Pocket.Lead(out, WayOf(search, node, reach)) or Ahead(WayOf(search, node, reach), north, west), "working" end
	end
	-- The followed route starts floor by floor. Not with lead "nodes": that is for a continent map, where the detail
	-- wouldn't show.
	if seconds and lead == true and not reach and not out then
		local way, working = Bend.Begun(search, node, north, west, level)
		if way then return way end
		if working then return Ahead(WayOf(search, node), north, west), "working" end
		-- There is floor data but no way was found (just after a flight into a city, say). Return the way over nodes
		-- as "rough", because it may go through walls. Trail.lua asks again a little further on.
		if GroundOf(world, search.data) then return Ahead(WayOf(search, node), north, west), "rough" end
	end
	if seconds then return out and Pocket.Lead(out, WayOf(search, node, reach)) or Ahead(WayOf(search, node, reach), north, west) end
	-- No route over nodes to a goal this near: try floor by floor all the way. The nodes can miss one (a plank up a
	-- cliff).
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
	-- "far" is not the same as no route: other callers may have used up the search. Asking again with `lead` starts a
	-- new one.
	return nil, state == "far" and "far" or nil
end

-- Works out one ask, as far as this frame's time allows. If the goal needs it (Pocket.Split), it is tried as a pocket
-- first, and then the usual way.
function Tier.AskWayNow(world, north, west, a, b, reach, level, lead, up)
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

-- Every call to T.AskWay has an "ask", a cached record of its arguments and answer. An ask that isn't answered yet is
-- queued, and T.Work continues it in later frames, the followed route first. Meanwhile the caller gets the last known
-- way and "working", and either asks again or is called back (done). An answer is kept until SHY_TERRAIN says something
-- changed.
-- Tier.AskOf finds or makes the ask for these arguments, replacing the oldest past MOST. The second value is true if
-- the same goal was asked for before, from anywhere, so its search probably exists.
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
-- Continues the queued asks that aren't waiting for a job. The first pass is the followed route, with `ms` milliseconds
-- since `began`; the second is the rest, with `spare`. One ask always runs, unless other work was done (ranOther).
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
-- Stores a result in an ask and takes it off the queue unless it is still "working". short: a bend wasn't worked out in
-- time, so the way is good enough to show but isn't cached as final.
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
-- Any SHY_TERRAIN except "found" can change an answer, so the cached ones are worked out again when next asked for.
-- This file must load before others that listen, so its handler runs first.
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

-- How many seconds a route would take if you could drop `fall` yards, glide `glide` yards and walk on water or not, no
-- matter what you can do now. Used to show what a spell would save. nil: not known, or no route like that.
-- soon: work on it over several frames as T.Ask does (nil, "working" until it is done), instead of all at once.
local function Supposing(world, north, west, toNorth, toWest, fall, glide, water, soon)
	local data = T.data.nodes[world]
	if not data then return nil end
	SearchFor(world, toNorth, toWest)
	local row, col = NodeAt(data, toNorth, toWest)
	-- Uses the current road mode, so it compares with the route you're shown.
	local key = ("as %d %d %d %d "):format(fall, glide, water and 1 or 0, select(2, Tier.Kept())) .. (world * SPAN + row * STRIDE + col)
	one[1], one[2] = toNorth, toWest
	Tier.refused, Tier.now = false, not soon or nil
	local search = searches[key] or Begin(data, key, one, nil, nil, Tier.RoadsOf(world, data) and world or nil)
	Tier.now = nil
	if not search then return nil, Tier.refused and "working" or nil end
	search.world, search.fall, search.glide, search.water, search.supposed = world, fall, glide, water, true
	stats.by.supposing = stats.by.supposing + 1
	local seconds, state = Answer(search, north, west, not soon)
	return seconds, state
end

-- Without any spells.
function T.Without(world, north, west, toNorth, toWest, soon)
	return Supposing(world, north, west, toNorth, toWest, 0, 0, false, soon)
end

-- With the ones given.
function T.With(world, north, west, toNorth, toWest, fall, glide, water, soon)
	return Supposing(world, north, west, toNorth, toWest, fall or 0, glide or 0, water and true or false, soon)
end

-- T.Ask, but worked out at once, however long that takes.
-- from: the height the walk starts at, if it doesn't start where you are.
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

-- The way over nodes, worked out at once.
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
-- A sealed place is one you can leave but not walk to, usually a ledge whose path up counts as too steep. Its nodes
-- aren't REACHED, so the usual search refuses it (see Joined) and there would be no route at all.
-- Instead we search outwards from the place. That soon ends, because little ground leads to it. The rim of that ground
-- is every step off it that can't be walked back up. The way down is most likely the way up too, so the lowest and
-- nearest of those steps is taken as the "foot", and Trail.lua leads you there.

-- true if nobody can walk to the place: the heart reaches none of its floors and no lift goes there. false if you can.
-- nil: not known yet. The second value is true if the answer is final.
-- kept: only use a search that already exists. idle: don't do any work here.
function Tier.Sealed(world, toNorth, toWest, level, up, kept, idle)
	Tier.refused = false
	local search = SearchFor(world, toNorth, toWest, nil, level, up, kept)
	if not search then return nil end
	if search.nowhere or search.wall then return false, true end
	if search.plant and (idle or not Tier.Run(search.plant)) then return nil end
	return Tier.SealedOf(search), search.sealed ~= nil
end
-- The same for a search that has its goals. Once the answer is final it is kept in search.sealed.
function Tier.SealedOf(search)
	if search.sealed ~= nil then return search.sealed end
	if search.nowhere or search.wall or search.plant then return false end
	local data, any = search.data, false
	-- The search is done, so all nodes that lead to the place are known. It is sealed if the heart reaches none of them.
	-- Better than the check on goals below: all ledges of a body share one kind, so a lift onto one of them would make
	-- the others look open too.
	if search.done and not search.far and search.looked < Tier.Rim.MOST then
		for key, have in Tier.Costs(search) do
			if have % 2 == 1 then
				local body, reached = What(data, key)
				-- A pocket. It may still have ways in, so nothing is known until those have been looked for.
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
		if reached then
			search.sealed = false
			return false
		end
		if body == 0 then return false end   -- a pocket: not known until the search is done
		if Tier.Reaches(data, body * 4 + 3, Kind(data, goal)) then return false end
		any = true
	end
	return any
end
Tier.Rim = {
	MOST = 12000,              -- more nodes than this lead to the place: not a ledge (the largest known, a mountain's
	                           -- whole top, has about 3,600)
	STEP = 768,                -- nodes to search per call
	CLIMB = 4 / TICK,          -- ticks added per yard of height, so a low step beats a near one
}
-- The rim of a finished search, in three lists by where a step leads: open (ground you can walk to), shut (another
-- ledge) and wet (water). Each is [key it leads onto] = { key, north, west, up, row, col, on, drop }: `on` is the ticks
-- from the step to the place and `drop` the yards down, both of the best step onto that key.
-- Links from every tier count, not only tier 0: a rock can be a separate tier with its only link to the ground below.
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

-- The step in a list with the least total ticks from node (row, col) to the place, or nil. The walk to the step is
-- estimated with Guess.
function Tier.RimBest(list, row, col)
	local best, least
	local climb = Tier.Rim.CLIMB
	for key, step in pairs(list) do
		local ticks = step.on + step.drop * climb + Guess(step.row, step.col, row, col)
		if not least or ticks < least or (ticks == least and key < best.key) then best, least = step, ticks end
	end
	return best
end

-- The north and west of a sealed place's foot nearest you. nil, "working" while the search goes on (a little per call).
-- nil if there is none, or if too much ground leads to the place for it to be a ledge (Rim.MOST).
-- idle: don't search here, only use what is known.
function Tier.Foot(world, north, west, toNorth, toWest, level, up, idle)
	Tier.refused = false
	local search = SearchFor(world, toNorth, toWest, nil, level, up)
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
		-- Use what is left of this frame's time, but at least PLANT_LEAST: unpacking new ground is slow.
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

-- Whether a place is sealed: true, then what Tier.Foot returns. Else nil, and true if it is certain you can walk there
-- (false or nil: not known yet). It uses the search T.Ask started for that place and never starts one, so call T.Ask
-- first. idle: don't do any work here.
function T.Sealed(world, north, west, toNorth, toWest, level, up, idle)
	if level == T.NOWHERE then return nil, true end
	level = Tier.Asked(world, toNorth, toWest, level, up)
	local sealed, sure = Tier.Sealed(world, toNorth, toWest, level, up, true, idle)
	if not sealed then return nil, sure end
	return true, Tier.Foot(world, north, west, toNorth, toWest, level, up, idle)
end

-- The counters of what pathfinding costs, plus the current totals: kept (searches), held (their nodes), working
-- (unfinished searches) and ground (tiles per world).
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
local ROADS = { high = "past mobs " .. Tier.ROAD_ABOVE .. "+ levels above you",
	auto = "past mobs from " .. Tier.ROAD_NEAR .. " levels below you", always = "always", never = "never" }
local groundLabels = {}
Shy.Counters("Ground", function(row)
	local s = T.Stats()
	-- "idle" rows shouldn't change while you stand still.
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
	row("Roads", Tier.dead and "not while you're dead" or ROADS[T.Paths()])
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

-- The position the game gives addons, for the task manager. Some places, such as instances, give none.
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

-- A rinse frees unpacked tiles that aren't in use. They are kept in two generations: T.Rinse makes the current one the
-- older one and drops the previous older one. Reading a tile from the older one moves it back to the current one. So a
-- tile goes after one to two RINSE periods without use.
T.Tier = Tier                  -- these three are only for tests
Tier.Pocket = Pocket
Tier.searches, Tier.Steer = searches, Steer
T.RINSE = 30                   -- seconds
-- The fields that hold unpacked tiles, on a world's nodes and on its roads.
T.OPEN_KEPT = { "open", "tiersOpen", "joinsOpen", "dropsOpen", "bendsOpen", "storeysOpen" }
T.ROADS_KEPT = { "open", "nodesOpen", "tollOpen", "dangerOpen" }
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
-- Total nodes the searches may keep when idle. A long followed route needs more by itself and may keep up to HELD while
-- it is in use.
Tier.KEPT = 160000
function Tier.Held()
	local held = 0
	for _, search in pairs(searches) do held = held + search.looked end
	return held
end
-- While over KEPT nodes, drops searches unused for RINSE seconds, biggest first, so that the many small ones near you
-- stay. Also drops unused close-up jobs past the first four.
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
-- Whether there is anything to rinse: tiles used since the last one, searches over HELD, or spare job tables. If not,
-- don't rinse: it would drop the tiles round you, and the next route would have to unpack them again.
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
-- Whether RINSE seconds have passed since the last rinse. Two in quick succession (the ticker's, then Tier.Tidy's)
-- would drop tiles still in use.
function Tier.Due()
	return GetTime() - (Tier.rinsed or -math.huge) >= T.RINSE - 1
end
-- The ticker for rinsing. It stops once there is nothing left to free, and Rinsing.Arm starts it again when ground is
-- unpacked or a search begins.
Rinsing = {}
Rinsing.Tick = Shy.Clocked("ground: tidying what was read", function()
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
-- Called by Shy.Memory when it frees memory. Rinses if that is due, else only drops spare tables and old searches.
function Tier.Tidy()
	if Tier.Due() then return T.Rinse() end
	wipe(Tier.spare)
	Tier.Trim()
end

-- The caches as the task manager lists them: how to empty each one, and its size.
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
	-- "open" of the nodes is another cache: "Terrain: unpacked node tiles".
	local n = 0
	local function Count(tiles)
		if tiles then for _ in pairs(tiles) do n = n + 1 end end
	end
	for _, data in pairs(T.data.nodes) do
		for _, field in ipairs(T.OPEN_KEPT) do
			if field ~= "open" then Count(data[field]) end
		end
	end
	for _, roads in pairs(T.data.roads or {}) do
		for _, field in ipairs(T.ROADS_KEPT) do Count(roads[field]) end
		for _, lives in pairs(roads.levels or {}) do Count(lives.open) end
	end
	return n
end)
Shy.Memory.Cache("Terrain: searches over nodes", function()
	for _, search in pairs(searches) do Drop(search) end
	wipe(nowhere)
	Tier.Unspend()
end, function() return count end)
Shy.Memory.Cache("Terrain: spare tables for searches", function()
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
	row("Their nodes", costs)
	row("Nodes to look at", heaps)
	row("Their links", vias)
	row("Their goals", goals)
	row("Spare chunks", Tier.pool.n)
	row("Chunks made", Tier.pool.made)
	local near, wide = 0, 0
	for _, job in ipairs(jobs) do
		for _ in pairs(job.near) do near = near + 1 end
		wide = wide + job.heap.n
	end
	row("Searches up close", #jobs)
	row("Their floors", near)
	row("Floors to look at", wide)
	local nowhereCount = 0
	for _ in pairs(nowhere) do nowhereCount = nowhereCount + 1 end
	row("Goals with no ground", nowhereCount)
end)
end
