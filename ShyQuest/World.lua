-- The player's position, and the distance and direction to everything else.
--
-- A map position is (map, x, y), with x and y from 0 to 9999 (Data.lua). A world position is (continent, north, west)
-- in yards. Distances are measured between world positions, so they work across maps of one continent.
--
-- W.Update sets W.map, W.x, W.y, W.continent, W.north and W.west. W.continent is nil while the position is unknown.

local ADDON, ns = ...

local W = {}
ns.World = W

local UNITS = 10000
-- Frame(map) -> { continent, north, west, height, width }: the map's top left corner and its size, both negative
-- because north and west shrink across a map. false for a map with no world position.
local Frame = Shy.MapFrame

-- Returns continent, north, west. nil for maps with no world position (instances, cosmic).
function W.ToWorld(map, x, y)
	local frame = map and Frame(map)
	if frame then return frame[1], frame[2] + frame[4] * y / UNITS, frame[3] + frame[5] * x / UNITS end
end

-- Returns x, y on the map. nil for a map on another continent or with no world position. Outside the map's edges the
-- numbers go below 0 or above 9999.
function W.ToMap(map, continent, north, west)
	local frame = map and Frame(map)
	if not frame or frame[1] ~= continent or frame[4] == 0 or frame[5] == 0 then return nil end
	return math.floor((west - frame[3]) / frame[5] * UNITS + 0.5), math.floor((north - frame[2]) / frame[4] * UNITS + 0.5)
end

-- Returns false while the game gives no position (dungeons, loading screens).
function W.Update()
	local continent, north, west = Shy.Here(true)
	local map, x, y = Shy.HereOn()
	W.map = map
	if not continent or not x then
		W.continent = nil
		return false
	end
	W.x, W.y = math.floor(x * UNITS + 0.5), math.floor(y * UNITS + 0.5)
	W.lastMap = map       -- lastMap, x and y keep the last known position while there is none
	W.continent = continent
	W.north, W.west = north, west
	return true
end

function W.Known()
	return W.continent ~= nil
end

-- During a flight or a ride the route is built from the place it ends (Shy.Way.Landing), so it doesn't reorder on the
-- way. W.FromLanding(fn) runs fn with W's position set to that place and W.aloft true, then restores W. When you
-- aren't travelling, or the landing isn't on a known map, it only runs fn.
local landing = {}
local FIELDS = { "map", "x", "y", "lastMap", "continent", "north", "west" }
local real = {}              -- the player's real position while fn runs

local function Landing()
	local place = Shy.Way.Landing()
	if not (place and place.map) then return nil end
	landing.map, landing.lastMap = place.map, place.map
	landing.x, landing.y = math.floor(place.x * UNITS + 0.5), math.floor(place.y * UNITS + 0.5)
	landing.continent, landing.north, landing.west = place.world, place.north, place.west
	return landing
end

function W.FromLanding(fn)
	-- The game gives no position inside the tram, so W.continent alone isn't enough.
	local there = (W.continent or ns.Carried()) and Landing()
	if not there then return fn() end
	for _, field in ipairs(FIELDS) do real[field], W[field] = W[field], there[field] end
	W.aloft = true
	local ok, err = pcall(fn)
	for _, field in ipairs(FIELDS) do W[field] = real[field] end
	W.aloft = nil
	if not ok then error(err, 0) end
end

-- A route build can take several frames (ShyQuest.lua), and all of them have to use one position. W.Origin() returns
-- it: where the flight lands, or your position now. W.From(origin, fn) runs fn with W set to it.
local before = {}            -- W's position while fn runs
function W.Origin()
	local there = (W.continent or ns.Carried()) and Landing()
	local origin = { aloft = there ~= nil }
	for _, field in ipairs(FIELDS) do origin[field] = (there or W)[field] end
	return origin
end
function W.From(origin, fn)
	for _, field in ipairs(FIELDS) do before[field], W[field] = W[field], origin[field] end
	W.aloft = origin.aloft or nil
	local ok, err = pcall(fn)
	for _, field in ipairs(FIELDS) do W[field] = before[field] end
	W.aloft = nil
	if not ok then error(err, 0) end
end

function W.Between(north1, west1, north2, west2)
	local dn, dw = north1 - north2, west1 - west2
	return math.sqrt(dn * dn + dw * dw)
end

-- Straight yards from the player to a map position. nil on another continent or with no known position.
function W.Distance(map, x, y)
	if not W.continent then return nil end
	local continent, north, west = W.ToWorld(map, x, y)
	if continent ~= W.continent then return nil end
	return W.Between(W.north, W.west, north, west)
end

-- Walking distance
--
-- ShyWay (Shy.Way.Ask) says how many seconds the way round mountains and rivers takes. Here that becomes yards, to
-- compare with other distances. Where ShyWay has no ground, or is still searching, the straight line is used. The bus
-- message SHY_TERRAIN says when a search is done.
local RUN = 7                -- yards a second on foot
local CLOSE = 60             -- yards: closer than this the straight line is used (a ground node is 33 yards)
local REACH = 4000           -- yards: and farther than this too
local ROUND = 0.94           -- a path from node to node zigzags, so its real length is this share of it
local SNAP = 25              -- yards taken off because the path starts and ends at a node's center

-- Never less than the straight line, so the number doesn't jump as you walk.
local function Worth(straight, seconds)
	return math.max(straight, seconds * RUN * ROUND - SNAP)
end

-- The first ask about a place can start a search and unpack its ground, which is slow. So a route build may only spend
-- ASK_MS on asking (W.Budgeted). After that it uses straight lines, and Later asks about those places once the build is
-- done. A place asked about before is cheap ("warm") and may be asked with no time left.
W.ASK_MS = 6
W.ASK_NEAR = 1200   -- straight yards: a build never asks about anything farther
-- Whether there is still time to ask.
function W.Spare(straight)
	if not W.asking then return true end
	if straight and straight > W.ASK_NEAR then return false end
	return debugprofilestop() < W.askUntil
end

-- The places a build had no time to ask about, asked over the next frames. At most one new search starts a frame.
local LATER = {
	most = 24,       -- waiting at once. The next build picks up the rest
	ms = 2,          -- milliseconds a frame
	warmMost = 600,  -- places remembered as warm. All are forgotten at this many
}
local later, laterOrder, laterPool, waiting, warm, warmCount = {}, {}, {}, false, {}, 0
local laterFrame = CreateFrame("Frame")
laterFrame:Hide()
-- Table keys as numbers, so asking makes no strings.
local function Goal(continent, north, west)
	return ((continent * 65536 + math.floor(north + 0.5) + 32768) * 65536) + math.floor(west + 0.5) + 32768
end
local function Origin(north, west)
	return (math.floor(north + 0.5) + 32768) * 65536 + math.floor(west + 0.5) + 32768
end
local function Warm(key)
	if warm[key] then return end
	if warmCount >= LATER.warmMost then wipe(warm) warmCount = 0 end
	warm[key], warmCount = true, warmCount + 1
end
local function Later(continent, north, west, toNorth, toWest)
	local goal = Goal(continent, toNorth, toWest)
	local from = Origin(north, west)
	local byGoal = later[goal]
	if (byGoal and byGoal[from]) or #laterOrder >= LATER.most then return end
	if not byGoal then
		byGoal = {}
		later[goal] = byGoal
	end
	local leg = table.remove(laterPool) or {}
	leg[1], leg[2], leg[3], leg[4], leg[5] = continent, north, west, toNorth, toWest
	leg.goal, leg.from = goal, from
	byGoal[from] = leg
	laterOrder[#laterOrder + 1] = leg
	laterFrame:Show()
end
-- One shared function: Shy.Way.Ask keeps each different callback it is given until the search is done.
local function Settled()
	waiting = false
	if not laterOrder[1] and ns.RefreshErrands then ns.RefreshErrands() end
end
laterFrame:SetScript("OnUpdate", Shy.Clocked("world: ways a build had no time for", function(self)
	-- ShyWay answers nothing now. The build after this asks again.
	if Shy.Way.Held() then
		wipe(laterOrder)
		wipe(later)
		self:Hide()
		return
	end
	local upTo = debugprofilestop() + LATER.ms
	local cold = 0
	while laterOrder[1] and debugprofilestop() < upTo do
		local leg = table.remove(laterOrder, 1)
		local byGoal = later[leg.goal]
		if byGoal then byGoal[leg.from] = nil end
		Warm(leg.goal)
		local c, n, w, tn, tw = leg[1], leg[2], leg[3], leg[4], leg[5]
		laterPool[#laterPool + 1] = leg
		local _, state = Shy.Way.Ask(c, n, w, tn, tw, nil, nil, Settled)
		if state == "working" then
			waiting = true
			cold = cold + 1
			if cold >= 1 then break end
		end
	end
	if laterOrder[1] then return end
	wipe(later)
	self:Hide()
	-- Otherwise Settled does this once the searches are done.
	if not waiting and ns.RefreshErrands then ns.RefreshErrands() end
end))
if Shy.Work then Shy.Work.Frame("guide", laterFrame, "ways for the next route") end
if Shy.Memory then
	Shy.Memory.Cache("Quest world: ways asked after a build", function()
		wipe(warm)
		warmCount = 0
	end, function() return warmCount end)
end

-- used: milliseconds of ASK_MS this build spent in earlier frames.
function W.Budgeted(fn, used)
	W.asking, W.askUntil = true, debugprofilestop() + W.ASK_MS - (used or 0)
	local ok, err = pcall(fn)
	W.asking, W.askUntil = nil, nil
	if not ok then error(err, 0) end
end

-- Returns yards, known, sure.
--   known: false when the yards are only the straight line.
--   sure: false when a later ask may answer differently (still searching, or no time left in this build).
-- W.unsure counts the answers that weren't sure. If it changed during your work, don't cache the result.
W.unsure = 0
function W.Walked(continent, north, west, toNorth, toWest)
	local straight = W.Between(north, west, toNorth, toWest)
	if straight < CLOSE then return straight, true, true end
	if straight > REACH or (W.asking and straight > W.ASK_NEAR) then return straight, false, true end
	if W.asking and debugprofilestop() >= W.askUntil and not Shy.Way.Held() and not warm[Goal(continent, toNorth, toWest)] then
		Later(continent, north, west, toNorth, toWest)
		W.unsure = W.unsure + 1
		return straight, false, false
	end
	local seconds, state, least = Shy.Way.Ask(continent, north, west, toNorth, toWest)
	seconds = seconds or (state == "far" and least) or nil
	if not seconds then
		if state == "working" then W.unsure = W.unsure + 1 end
		return straight, false, state ~= "working"
	end
	return Worth(straight, seconds), true, true
end

-- Walking yards from the player to a map position. nil like W.Distance.
function W.Walk(map, x, y)
	if not W.continent then return nil end
	local continent, north, west = W.ToWorld(map, x, y)
	if continent ~= W.continent then return nil end
	return (W.Walked(continent, W.north, W.west, north, west))
end

-- Returns yards, sure (as W.Walked).
function W.WalkSure(map, x, y)
	if not W.continent then return nil end
	local continent, north, west = W.ToWorld(map, x, y)
	if continent ~= W.continent then return nil end
	local yards, _, sure = W.Walked(continent, W.north, W.west, north, west)
	return yards, sure
end

-- The position must be on the player's continent.
function W.WalkTo(north, west)
	return (W.Walked(W.continent, W.north, W.west, north, west))
end

-- Whether Route.lua is still working out the journey to a place (stop.finding). Compared by position, because the maps
-- make separate stop tables for the same place. After FIND_MOST seconds the answer is no, so a slow search doesn't
-- leave you with no line to follow.
W.FIND_MOST = 3
function W.Finding(continent, north, west)
	local R = ns.Route
	local stops = R and R.stops
	local now
	for i = 1, stops and #stops or 0 do
		local stop = stops[i]
		if stop.finding and stop.findingSince and stop.continent == continent and stop.north
			and (stop.north - north) ^ 2 + (stop.west - west) ^ 2 < 4 then
			now = now or GetTime()
			if now - stop.findingSince < W.FIND_MOST then return true end
		end
	end
	return false
end

-- The path from the player to a place, as the maps and the arrow draw it (Shy.Way.Trail). Returns way, at.
--   way: { seconds =, yards =, n = points, north, west, swum, north, west, swum, ... }, a point at each turn.
--   at: the index of the point you're walking toward.
--   level, up: the floor to lead to, where the place has several (W.Prefer).
-- Returns nil, "working" while it's searching, and nil where there is no way. It doesn't ask while the journey is still
-- being worked out: you may fly there, and the walk would be drawn first and then replaced.
function W.Way(continent, north, west, level, up)
	if continent ~= W.continent then return nil end
	if W.Finding(continent, north, west) then return nil, "working" end
	local fromNorth, fromWest = W.Here()
	return Shy.Way.Trail(continent, fromNorth, fromWest, north, west, level, up)
end

-- Arrows follow the drawn path: they point at the spot LOOK yards ahead on it, not straight at the goal. They only read
-- the path that is already known (Shy.Way.Trailed), so they never start a search.
local LOOK = 15              -- yards
local GLIDE = 10             -- how fast an arrow turns: it closes this share of the gap a second
local here = {}               -- the last bearing W.Heading worked out

-- The player's north, west this frame. W.north and W.west are only as new as the last pulse, and are the fallback when
-- W is set to another continent (W.FromLanding).
function W.Here()
	local continent, north, west = Shy.Here()
	if north and continent == W.continent then return north, west end
	return W.north, W.west
end

-- The spot `yards` ahead: from north, west straight to the way's point `at`, then along the way. If you've left the
-- way, that leads to its next corner, never back.
-- Returns north, west, the index of the next point, and true when the way ended first.
function W.Ahead(way, at, north, west, yards)
	at = math.max(2, math.min(at, way.n))
	local fromNorth, fromWest = north, west
	local left, point = yards, at
	while true do
		local toNorth, toWest = way[point * 3 - 2], way[point * 3 - 1]
		local length = math.sqrt((toNorth - fromNorth) ^ 2 + (toWest - fromWest) ^ 2)
		if length >= left then
			local t = length > 0 and left / length or 0
			return fromNorth + (toNorth - fromNorth) * t, fromWest + (toWest - fromWest) * t, point, false
		end
		if point >= way.n then return toNorth, toWest, point, true end
		left = left - length
		fromNorth, fromWest = toNorth, toWest
		point = point + 1
	end
end

-- Which way to turn an arrow drawn pointing up, in radians for Texture:SetRotation (counterclockwise). Returns two
-- angles: along the path, and straight at the place. nil with no position or facing, or on another continent.
--   keep: a table the caller keeps for each arrow, so it turns smoothly. Leave it out to turn at once.
--   elapsed: seconds since that arrow was last turned.
function W.Heading(continent, north, west, keep, elapsed)
	local facing = GetPlayerFacing()
	if not (facing and north and W.continent and continent == W.continent) then return nil end
	local fromNorth, fromWest = W.Here()
	-- Several arrows point at the same stop, so the bearing is worked out once a frame.
	local now = GetTime()
	local straight, bearing
	if here.aimAt == now and here.aimNorth == north and here.aimWest == west and here.aimFromNorth == fromNorth and here.aimFromWest == fromWest then
		straight, bearing = here.aimStraight, here.aimBearing
	else
		straight = math.atan2(west - fromWest, north - fromNorth)
		bearing = straight
		local way, at = Shy.Way.Trailed(continent, north, west, fromNorth, fromWest)
		if way then
			local toNorth, toWest, _, ended = W.Ahead(way, at, fromNorth, fromWest, LOOK)
			-- Near the end, point straight at the place. A cut way (way.cut) ends before it.
			if not ended or way.cut then bearing = math.atan2(toWest - fromWest, toNorth - fromNorth) end
		end
		here.aimAt, here.aimNorth, here.aimWest, here.aimFromNorth, here.aimFromWest = now, north, west, fromNorth, fromWest
		here.aimStraight, here.aimBearing = straight, bearing
	end
	if keep then
		if keep.bearing and keep.north == north and keep.west == west and elapsed then
			local turn = (bearing - keep.bearing + math.pi) % (2 * math.pi) - math.pi
			bearing = keep.bearing + turn * math.min(1, elapsed * GLIDE)
		end
		keep.bearing, keep.north, keep.west = bearing, north, west
	end
	return bearing - facing, straight - facing
end

-- All of a record's points on the player's continent as world positions, kept for each record. goals = { north, west,
-- ... } is what Shy.Way.Ask takes. places[n] and at[n] say which place and which of its points number n is.
local goalsOf = setmetatable({}, { __mode = "k" })
local function Goals(places)
	local kept = goalsOf[places]
	if not kept or kept.continent ~= W.continent then
		kept = { continent = W.continent, goals = {}, places = {}, at = {} }
		local count = 0
		for _, place in ipairs(places) do
			local points = place.points
			for i = 1, #points, 2 do
				local continent, north, west = W.ToWorld(place.map, points[i], points[i + 1])
				if continent == W.continent then
					count = count + 1
					kept.goals[count * 2 - 1], kept.goals[count * 2] = north, west
					kept.places[count], kept.at[count] = place, i
				end
			end
		end
		goalsOf[places] = kept
	end
	return kept
end

-- The last "nearest place" is remembered by key until another is clearly closer. Otherwise pins and lines would flip
-- between two places at about the same distance.
local STEADY = 0.6           -- another place wins when it's under this share of the remembered one's distance
local kept, keeping = {}, 0

-- The place remembered under `key`: { map =, x =, y =, ... }, or nil.
function W.Kept(key)
	return kept[key]
end

-- Picks `best` (the nearest now) or `was` (the remembered place with its distance now, nil if gone), and remembers it.
--   arrive: only switch once you're within this many yards of the new place.
--   keep: never switch while you're within this many yards of the old one.
function W.Steady(key, best, was, arrive, keep)
	if best and was and best.yards and was.yards then
		if keep and was.yards <= keep then
			best = was
		elseif arrive then
			if best.yards > arrive then best = was end
		elseif best.yards >= was.yards * STEADY then
			best = was
		end
	end
	if best then
		if not kept[key] then
			if keeping > 2000 then
				wipe(kept)
				keeping = 0
			end
			keeping = keeping + 1
		end
		kept[key] = best
	end
	return best
end

-- The closest of a record's places, by walking distance where that is known. Returns map, x, y, yards, dungeon. With
-- none on this continent it returns the first place and no yards.
--   key: remembers the choice like W.Steady. Give one when asking repeatedly.
function W.Nearest(places, key)
	local hold = key and kept[key]
	local bestMap, bestX, bestY, bestYards, bestDungeon
	local wasYards, wasDungeon
	local all = W.continent and Goals(places)
	if all then
		local goals, north, west = all.goals, W.north, W.west
		local least, nearest
		for at = 1, #all.places do
			local dn, dw = goals[at * 2 - 1] - north, goals[at * 2] - west
			local apart = dn * dn + dw * dw
			if not least or apart < least then least, nearest = apart, at end
			if hold then
				local place, i = all.places[at], all.at[at]
				if hold.map == place.map and hold.x == place.points[i] and hold.y == place.points[i + 1] then
					wasYards, wasDungeon = math.sqrt(apart), place.dungeon
				end
			end
		end
		if nearest then
			local place, i = all.places[nearest], all.at[nearest]
			bestMap, bestX, bestY, bestYards, bestDungeon = place.map, place.points[i], place.points[i + 1], math.sqrt(least), place.dungeon
		end
	end
	local asked = bestYards and bestYards >= CLOSE and bestYards <= REACH
	-- No time left in this build, so the next one asks.
	if asked and not W.Spare(bestYards) and bestYards <= W.ASK_NEAR then W.unsure = W.unsure + 1 end
	if asked and W.Spare(bestYards) then
		local seconds, goal, least = Shy.Way.Ask(W.continent, W.north, W.west, all.goals)
		if seconds then
			local place, i = all.places[goal], all.at[goal]
			bestMap, bestX, bestY, bestDungeon = place.map, place.points[i], place.points[i + 1], place.dungeon
			bestYards = Worth(W.Distance(bestMap, bestX, bestY), seconds)
		elseif goal == "far" then
			bestYards = math.max(bestYards, least * RUN)
		elseif goal == "working" then
			W.unsure = W.unsure + 1
		end
		-- Compare the remembered place by walking distance too.
		if wasYards then
			local same = hold.map == bestMap and hold.x == bestX and hold.y == bestY
			wasYards = same and bestYards or W.Walk(hold.map, hold.x, hold.y)
		end
	end
	if key and bestMap then
		-- The same as W.Steady, but it reuses the remembered table so a build makes no garbage.
		if wasYards and bestYards and bestYards >= wasYards * STEADY then
			bestMap, bestX, bestY, bestYards, bestDungeon = hold.map, hold.x, hold.y, wasYards, wasDungeon
		end
		local entry = kept[key]
		if not entry then
			if keeping > 2000 then
				wipe(kept)
				keeping = 0
			end
			keeping = keeping + 1
			entry = {}
			kept[key] = entry
		end
		entry.map, entry.x, entry.y, entry.yards, entry.dungeon = bestMap, bestX, bestY, bestYards, bestDungeon
		return bestMap, bestX, bestY, bestYards, bestDungeon
	end
	if not bestMap then
		for _, place in ipairs(places) do
			if place.points[1] then
				return place.map, place.points[1], place.points[2], nil, place.dungeon
			end
		end
	end
	return bestMap, bestX, bestY, bestYards, bestDungeon
end

-- Straight yards to a record's closest place, nil with none on this continent. W.Nearest never answers less, so this is
-- a cheap way to rule a record out.
function W.Straight(places)
	local all = W.continent and Goals(places)
	if not all then return nil end
	local goals, north, west, least = all.goals, W.north, W.west, nil
	for at = 1, #all.places do
		local dn, dw = goals[at * 2 - 1] - north, goals[at * 2] - west
		local apart = dn * dn + dw * dw
		if not least or apart < least then least = apart end
	end
	return least and math.sqrt(least)
end

-- "240 yd", "1.2k yd".
function W.Yards(yards)
	if not yards then return "" end
	if yards >= 1000 then return ("%.1fk yd"):format(yards / 1000) end
	return ("%d yd"):format(math.floor(yards + 0.5))
end

-- Floors
--
-- Where floors overlap (a mine under a hill, a building's upper floor), a place has a level. The numbers are Shy.Way's:
-- 0 the ground, 1 under it, 2 above it. 3 means the spot isn't on any known floor. Data/Levels.lua lists spawns with
-- their level (ns.data.levels) and heights with their level (ns.data.heights), as text of fixed-width numbers. Both are
-- unpacked on first use and kept by SQUARE. Lookups check the nine squares around a place.
local NEAR_LEVEL = 800       -- yards: beyond this LevelOf doesn't ask, so far ground isn't unpacked for a label
local KNOWN_NEAR = 25        -- yards: how close a spawn has to be to give a stop its level
local SQUARE = 64            -- yards
local levels, levelCount = {}, 0
local known = {}             -- [world] = { [square] = { north, west, level, ... } }, or false for none

local function KnownOf(world)
	local squares = known[world]
	if squares == nil then
		local text = ns.data and ns.data.levels and ns.data.levels[world]
		squares = false
		if text then
			squares = {}
			for at = 1, #text - 10, 11 do
				local north, west = tonumber(text:sub(at, at + 4)) - 20000, tonumber(text:sub(at + 5, at + 9)) - 20000
				local square = math.floor(north / SQUARE) * 1024 + math.floor(west / SQUARE)
				local list = squares[square] or {}
				squares[square] = list
				list[#list + 1], list[#list + 2], list[#list + 3] = north, west, tonumber(text:sub(at + 10, at + 10))
			end
		end
		known[world] = squares
	end
	return squares
end

local tall = {}              -- [world] = { [square] = { north, west, height, level, ... } }, or false for none
local function Heights(world)
	local squares = tall[world]
	if squares == nil then
		local text = ns.data and ns.data.heights and ns.data.heights[world]
		squares = false
		if text then
			squares = {}
			for at = 1, #text - 15, 16 do
				local north, west = tonumber(text:sub(at, at + 4)) - 20000, tonumber(text:sub(at + 5, at + 9)) - 20000
				local square = math.floor(north / SQUARE) * 1024 + math.floor(west / SQUARE)
				local list = squares[square] or {}
				squares[square] = list
				local n = #list
				list[n + 1], list[n + 2], list[n + 3], list[n + 4] = north, west, tonumber(text:sub(at + 10, at + 14)) - 20000, tonumber(text:sub(at + 15, at + 15))
			end
		end
		tall[world] = squares
	end
	return squares
end

-- The height of a stop, from the nearest known height. Returns height, its level, and the distance to that height in
-- yards SQUARED. nil when none is within reach.
--   reach: yards, HEIGHT_NEAR when left out.
--   on: only use heights on this level.
local HEIGHT_NEAR = 6
function W.Height(stop, reach, on)
	if not stop.north or not stop.continent then return nil end
	local squares = Heights(stop.continent)
	if not squares then return nil end
	local north, west = stop.north, stop.west
	local row, col = math.floor(north / SQUARE), math.floor(west / SQUARE)
	local near = reach or HEIGHT_NEAR
	local best, look, least = nil, nil, near * near
	for dr = -1, 1 do
		for dc = -1, 1 do
			local list = squares[(row + dr) * 1024 + col + dc]
			for at = 1, list and #list or 0, 4 do
				local far = (list[at] - north) ^ 2 + (list[at + 1] - west) ^ 2
				if far <= least and (on == nil or list[at + 3] == on) then best, look, least = list[at + 2], list[at + 3], far end
			end
		end
	end
	return best, look, least
end

-- ShyWay calls this to guess your height when you log in where floors overlap. The answer is the height most known
-- heights around you share. Taking the nearest one instead put players in Ironforge on top of the mountain.
local GUESS_NEAR = 60        -- yards, no more than SQUARE: only the squares next to yours are searched
local GUESS_SAME = 15        -- yards of height: heights this close count as one floor
local guessed = {}           -- height, distance squared, ...
if Shy.Way.SetGuess then
	Shy.Way.SetGuess(function(world, north, west)
		local squares = Heights(world)
		if not squares then return nil end
		local row, col = math.floor(north / SQUARE), math.floor(west / SQUARE)
		local n = 0
		for dr = -1, 1 do
			for dc = -1, 1 do
				local list = squares[(row + dr) * 1024 + col + dc]
				for at = 1, list and #list or 0, 4 do
					local far = (list[at] - north) ^ 2 + (list[at + 1] - west) ^ 2
					if far <= GUESS_NEAR * GUESS_NEAR then
						guessed[n + 1], guessed[n + 2] = list[at + 2], far
						n = n + 2
					end
				end
			end
		end
		local best, most, least
		for i = 1, n, 2 do
			local height, count = guessed[i], 0
			for j = 1, n, 2 do
				if math.abs(guessed[j] - height) <= GUESS_SAME then count = count + 1 end
			end
			if not best or count > most or (count == most and guessed[i + 1] < least) then
				best, most, least = height, count, guessed[i + 1]
			end
		end
		return best
	end)
end

-- Levels saved by hand: ShyQuestDB.floors[world] = { north, west, level, ... }. No code writes them now. The nearest
-- one within SAID_NEAR yards of a stop overrides the data. They're read once, on first use.
local SAID_NEAR = 10
local said
local function Said(stop)
	local db = ns.T and ns.T.db
	local floors = db and db.floors
	if not floors or not stop.north or not stop.continent then return nil end
	if not said then
		said = {}
		for world, list in pairs(floors) do
			local squares = {}
			said[world] = squares
			for at = 1, #list - 2, 3 do
				local square = math.floor(list[at] / SQUARE) * 1024 + math.floor(list[at + 1] / SQUARE)
				local into = squares[square] or {}
				squares[square] = into
				local n = #into
				into[n + 1], into[n + 2], into[n + 3] = list[at], list[at + 1], list[at + 2]
			end
		end
	end
	local squares = said[stop.continent]
	if not squares then return nil end
	local north, west = stop.north, stop.west
	local row, col = math.floor(north / SQUARE), math.floor(west / SQUARE)
	local best, least = nil, SAID_NEAR * SAID_NEAR
	for dr = -1, 1 do
		for dc = -1, 1 do
			local list = squares[(row + dr) * 1024 + col + dc]
			for at = 1, list and #list or 0, 3 do
				local far = (list[at] - north) ^ 2 + (list[at + 1] - west) ^ 2
				if far <= least then best, least = list[at + 2], far end
			end
		end
	end
	return best
end

-- True on maps that are all indoors, like Ironforge and the Undercity. Nothing there is on the ground level, so a
-- "ground" answer is ignored.
function W.Halls(stop)
	local inside = Shy.Way.data.inside
	return inside ~= nil and stop.map ~= nil and inside[stop.map] == true
end
local function Mine(stop)
	local mine = Said(stop)
	if mine == Shy.Way.GROUND and W.Halls(stop) then return nil end
	return mine
end

-- A stop's level from the nearest spawn within KNOWN_NEAR yards: "ground", "under", "above", or "none" for a spot on no
-- known floor. nil when there is no spawn, or two at the same distance disagree. The second return is that spawn's
-- distance in yards SQUARED.
local KNOWN_WORDS = { [0] = "ground", "under", "above", "none" }
local KNOWN_LOOKS = { ground = 0, under = 1, above = 2, none = 3 }
local function Known(stop)
	local squares = KnownOf(stop.continent)
	if not squares then return nil end
	local north, west = stop.north, stop.west
	local row, col = math.floor(north / SQUARE), math.floor(west / SQUARE)
	local best, least, tied = nil, KNOWN_NEAR * KNOWN_NEAR, false
	for dr = -1, 1 do
		for dc = -1, 1 do
			local list = squares[(row + dr) * 1024 + col + dc]
			for at = 1, list and #list or 0, 3 do
				local far = (list[at] - north) ^ 2 + (list[at + 1] - west) ^ 2
				if far < least then
					best, least, tied = list[at + 2], far, false
				elseif far == least and best ~= nil and list[at + 2] ~= best then
					tied = true
				end
			end
		end
	end
	if tied or not best then return nil end
	return KNOWN_WORDS[best], least
end

-- A stop's level, from the saved levels, then the nearest spawn, then ShyWay's floors. Answers as Known does, and also:
--   "under?"   there is ground above a cave here, and it could be either
--   false      only the ground is here
--   nil        not known yet
-- any: ask ShyWay even when the stop is far away. W.Prefer does, because the way there unpacks that ground anyway.
local LEVEL_SPAN, LEVEL_HALF = 262144, 131072
local function LevelOf(stop, any)
	if not stop.north or not stop.continent then return nil end
	-- A number key, so pins make no strings. World yards stay between -LEVEL_HALF and LEVEL_HALF.
	local key = (stop.continent * LEVEL_SPAN + math.floor(stop.north) + LEVEL_HALF) * LEVEL_SPAN
		+ math.floor(stop.west) + LEVEL_HALF
	local level = levels[key]
	if level == nil then
		level = KNOWN_WORDS[Mine(stop) or -1] or Known(stop)
		if not level then
			local far = not stop.yards or stop.yards > NEAR_LEVEL
			if far and not any then return nil end
			-- That continent's ground isn't loaded yet. Don't keep an answer, so it's asked again.
			if far and not Shy.Way.Has(stop.continent) then return nil end
			local onGround, under, above = Shy.Way.Levels(stop.continent, stop.north, stop.west)
			level = under and (onGround and "under?" or "under") or (above and not onGround) and "above" or false
		end
		if levelCount > 300 then
			wipe(levels)
			levelCount = 0
		end
		levels[key] = level
		levelCount = levelCount + 1
	end
	return level
end
-- "way" means ShyWay was switched on or off.
Shy:On("SHY_TERRAIN", function(why)
	if why ~= "way" then return end
	wipe(levels)
	levelCount = 0
end)

-- "under", "above" or "none" (as Known) for a stop that isn't on the ground, nil for one that is or isn't known. The
-- second return is true when "under" is only a maybe.
function W.Level(stop, any)
	local level = LevelOf(stop, any)
	-- A dungeon entrance with ground above it is always the one below.
	if level == "under?" then return "under", not stop.dungeon end
	if level == "ground" then return nil end
	return level or nil
end

function W.Far(stop)
	return W.Yards(stop.yards)
end

-- W.Prefer(stop) returns level, up: the floor to lead to, and its height when known. A nil level means any floor, the
-- quickest. Something to kill or gather (kind "goal") with a cave below it is taken to be in the cave.
--
-- The level and the height each come from the nearest data point, which can be two points on two floors. When they
-- disagree, the closer point wins.
local preferred = setmetatable({}, { __mode = "k" })
local PREFER_KEPT = 1        -- seconds an answer is reused. The maps and the arrow ask every frame
local function Preferred(stop)
	local ground = Shy.Way
	local mine = Mine(stop)
	if mine then return mine, (W.Height(stop, nil, mine)) end
	-- Some stops bring their height, like a boat's pier.
	if stop.up then return nil, stop.up end
	local halls = W.Halls(stop)
	local up, look, far = W.Height(stop)
	-- In an indoor city, skip a height on the mountain above.
	if halls and look == ground.GROUND then up, look, far = W.Height(stop, nil, ground.UNDER) end
	if up and look then
		local told, toldFar = Known(stop)
		if told and KNOWN_LOOKS[told] ~= look then
			-- The level's point is closer: look for a height on that level.
			if toldFar <= far then up = W.Height(stop, nil, KNOWN_LOOKS[told]) else return look, up end
		end
	end
	local level, maybe = W.Level(stop, true)
	-- ShyWay finds no way to level 3, so the straight line is shown.
	if level == "none" then return KNOWN_LOOKS.none, nil end
	if halls and (not level or level == "under") then return ground.UNDER, up end
	if not level then return LevelOf(stop, true) == "ground" and ground.GROUND or nil, up end
	if level == "under" and (not maybe or stop.kind == "goal") then return ground.UNDER, up end
	if level == "above" then return ground.ABOVE, up end
	return nil, up
end
function W.Prefer(stop)
	local kept, now = preferred[stop], GetTime()
	if kept and now - kept.at < PREFER_KEPT and kept.north == stop.north and kept.west == stop.west and kept.kind == stop.kind then
		return kept.level, kept.up
	end
	if not kept then
		kept = {}
		preferred[stop] = kept
	end
	kept.at, kept.north, kept.west, kept.kind = now, stop.north, stop.west, stop.kind
	kept.level, kept.up = Preferred(stop)
	return kept.level, kept.up
end

function W.LevelWords(stop)
	local level, maybe = W.Level(stop)
	if level == "under" then return maybe and "maybe underground" or "underground" end
	if level == "above" then return "up a level" end
end

function W.MapName(map)
	local info = map and Shy.MapInfo(map)
	return info and info.name or nil
end

-- Your level from the creatures you see
--
-- A creature you hover or target is near you, so where floors overlap you're on the level its spawns around you are on:
-- boars from the hill above a cave mean you're on the hill. ShyWay is told (Shy.Way.Sighted).
local SIGHT = {
	near = 45,               -- yards: how close to you a spawn has to be
	own = 3,                 -- yards: how close a data point has to be to be this spawn's
	spawns = {},             -- [npc] = { continent, north, west, ... }, or false
	kept = {},               -- [npc] = { continent =, square =, look = its level, up = its height }, the last answer
	probe = {},              -- a stop to call W.Height with
}

local function Spawns(id)
	local list = SIGHT.spawns[id]
	if list == nil then
		list = false
		local npc = ns.Data.Npc(id)
		if npc then
			list = {}
			for _, place in ipairs(ns.Data.Ground(npc)) do
				local points = place.points
				for at = 1, place.dungeon and 0 or #points - 1, 2 do
					local continent, north, west = W.ToWorld(place.map, points[at], points[at + 1])
					if continent then
						local n = #list
						list[n + 1], list[n + 2], list[n + 3] = continent, north, west
					end
				end
			end
		end
		SIGHT.spawns[id] = list
	end
	return list
end

local LevelOfSpawn
-- The level number of the spawn at this position. nil where floors don't overlap.
function W.SpawnLevel(continent, north, west)
	local squares = KnownOf(continent)
	return squares and LevelOfSpawn(squares, north, west) or nil
end
function LevelOfSpawn(squares, north, west)
	local row, col = math.floor(north / SQUARE), math.floor(west / SQUARE)
	local best, least = nil, SIGHT.own * SIGHT.own
	for dr = -1, 1 do
		for dc = -1, 1 do
			local list = squares[(row + dr) * 1024 + col + dc]
			for at = 1, list and #list or 0, 3 do
				local far = (list[at] - north) ^ 2 + (list[at + 1] - west) ^ 2
				if far <= least then best, least = list[at + 2], far end
			end
		end
	end
	return best
end

-- Returns level, height of the nearest. Both nil when none are near, or they're on more than one level.
local function SightOf(id, continent, north, west)
	local square = math.floor(north / SQUARE) * 1024 + math.floor(west / SQUARE)
	local kept = SIGHT.kept[id]
	if kept and kept.continent == continent and kept.square == square then return kept.look, kept.up end
	local squares = KnownOf(continent)
	local list = squares and Spawns(id)
	local look, up, nearest, mixed = nil, nil, nil, false
	local reach = SIGHT.near * SIGHT.near
	for at = 1, list and #list or 0, 3 do
		if list[at] == continent then
			local n, w = list[at + 1], list[at + 2]
			local far = (n - north) ^ 2 + (w - west) ^ 2
			local level = far <= reach and LevelOfSpawn(squares, n, w)
			if level and level ~= KNOWN_LOOKS.none then
				mixed = mixed or (look ~= nil and level ~= look)
				look = look or level
				if not nearest or far < nearest then
					local probe = SIGHT.probe
					probe.continent, probe.north, probe.west = continent, n, w
					nearest, up = far, (W.Height(probe, nil, level))
				end
			end
		end
	end
	if mixed then look, up = nil, nil end
	kept = kept or {}
	SIGHT.kept[id] = kept
	kept.continent, kept.square, kept.look, kept.up = continent, square, look, up
	return look, up
end

local function Sighted(unit)
	if not Shy.Way.Many() then return end
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) or guid == SIGHT.guid then return end
	SIGHT.guid = guid
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" then return end
	id = tonumber(id)
	local continent, north, west = Shy.Here(true)
	if not continent then return end
	local look, up = SightOf(id, continent, north, west)
	local npc = look and ns.Data.Npc(id)
	if npc then Shy.Way.Sighted(continent, north, west, look, up, npc.name) end
end

local sighting = CreateFrame("Frame")
sighting:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
sighting:RegisterEvent("PLAYER_TARGET_CHANGED")
sighting:SetScript("OnEvent", function(_, event)
	Sighted(event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover")
end)
W.Sighted = Sighted
