-- Tracks the flight you're on: where it goes, how long is left, and its path on the maps.
--
-- Flights are timed and saved for the account by node chain (ShyWayDB.air.times: "2>4>6" -> seconds). One that
-- hasn't been timed is estimated from the length of its paths. Early landings, and flights with a reload in the
-- middle, aren't saved.
--
-- The Frequent Flier perk makes flights 20% faster. Saved times are always without it, and are converted for the
-- character asking.
--
-- "Node" is the game's flight point id. A "hop" is the path between two nodes.
--
--   Shy.Way.Flight.Now() -> flight or nil      { to = name, key = "2>4>6", seconds = estimate or nil,
--                                              sure = timed before, started = GetTime(), early = landing early }
--   Shy.Way.Flight.Left() -> label, left, share, said   "Flying to X", seconds left (or so far), share of the
--                                              flight left, the time in words ("about 1:23"). nil if not flying.
--   Shy.Way.Flight.Line(continent, north, west) -> line, first, last   the path (Shy.Maps.Smooth), the first point
--                                              still ahead of that position, and the last. nil if unknown, or while
--                                              ShyWay is off.
--   Shy.Way.Flight.Landing() -> continent, north, west   nil if unknown
--   Shy.Way.Flight.Seconds(from, to, known, stamp) -> seconds, timed   between two nodes, through the nodes in
--                                              `known` (node -> true). Change `stamp` when `known` changes. nil if
--                                              there's no way.
--   Shy.Way.Flight.Route(from, to, known) -> hops, yards   the shortest way: { from, ..., to }. `to` doesn't have to
--                                              be known.
--   Shy.Way.Flight.Path(hops) -> { continent, north, west, north, west, ... }   nil if unknown
--   Shy.Way.Flight.Adopt(air)                  takes over times saved by another addon: { times, timed, reckoned }
--   Shy.Way.Flight.Speed() -> yards a second   for this character
--   Shy.Way.Flight.Perk() -> true              this character has Frequent Flier
--   Shy.Way.Flight.Offer(slot) -> seconds, timed   the flight to a slot on the open flight master's map
--   Shy.Way.Flight.Clock(seconds) -> "1:23"
--
-- Event: SHY_FLIGHT (flight or nil) on take-off, on landing, and when you ask to land early.

local _, ns = ...
local Maps = Shy.Maps

local T = Shy.Way
local Flight = {}
T.Flight = Flight

local AIR_SPEED = 30         -- yards a second, without the perk
local FREQUENT_FLIER = 1225490   -- the perk's spell id
local PERK = 1.2
local RECKONED_AT = 32       -- AIR_SPEED before air.speed was saved
local TAKE_OFF = 30          -- seconds after picking a flight before we give up on it starting
local SHORTEST = 5           -- shorter than this many seconds isn't a flight
local WATCH = 0.25           -- seconds between checks while flying
local BEND = 15              -- the curve's pieces are at most this many yards
local MADE = 8               -- lines cached
-- For following you along the line: how many times faster than expected you may go, extra yards to search ahead,
-- and how close in yards a point must be to count as your position.
local FASTEST, SLACK, NEAR = 1.5, 60, 60

local board                  -- the flight master's map when last opened: [slot] = { to, key, yards }
local asked                  -- the flight you picked: { offer = a board entry, at = when }
local flight                 -- the current flight
local air                    -- ShyWayDB.air: times, and the totals Pace uses (timed, reckoned, speed)

local function Saved()
	local saved = T.Saved()
	saved.flying = saved.flying or {}
	return saved.flying
end

-- Times

-- How long flights really took compared to their estimates. Corrects new estimates.
local function Pace()
	if air.reckoned <= 0 then return 1 end
	return math.min(2, math.max(0.5, air.timed / air.reckoned))
end

local function Fast()
	if C_SpellBook.IsSpellKnown(FREQUENT_FLIER, Enum.SpellBookSpellBank.Player) == true then return PERK end
	return 1
end

function Flight.Perk()
	return Fast() > 1
end

function Flight.Speed()
	if Fast() == 1 then return AIR_SPEED end
	return AIR_SPEED * Fast()
end

-- Converts a saved time for this character.
local function Theirs(seconds)
	local fast = Fast()
	if fast == 1 then return seconds end
	return seconds / fast
end

-- Returns seconds, and true if it has been timed. nil if unknown.
local function Known(offer)
	local timed = air.times[offer.key]
	if timed then return Theirs(timed), true end
	if offer.yards then return offer.yards / Flight.Speed() * Pace(), false end
end

-- Pairs of nodes are keyed as from * 65536 + to.
local ends                   -- pair -> the shortest saved time. nil: rebuild it.
local ways, waysFrom, waysFor = {}, {}, nil   -- pair -> yards, the starting nodes filled in, and their `stamp`
local wayBest, wayDone, wayBack = {}, {}, {}  -- reused by FillWays and Flight.Route
-- Goes up when a new time is saved. Journey.lua reads it to know when to recalculate.
if ns then ns.flightTimedVersion = 0 end

local function Timed(from, to)
	if not ends then
		ends = {}
		for key, seconds in pairs(air.times) do
			local first, last = key:match("^(%d+)>"), key:match(">(%d+)$")
			first, last = tonumber(first), tonumber(last)
			local pair = first and last and (first * 65536 + last)
			if pair and (not ends[pair] or seconds < ends[pair]) then ends[pair] = seconds end
		end
	end
	return ends[from * 65536 + to]
end

-- Finds the shortest way from one node to every other (Dijkstra) and adds them to `ways`.
local function FillWays(from, known)
	local paths = T.data.flightPaths
	waysFrom[from] = true
	if not paths then return end
	wipe(wayBest)
	wipe(wayDone)
	wayBest[from] = 0
	local base = from * 65536
	while true do
		local at, least
		for node, yards in pairs(wayBest) do
			if not wayDone[node] and (not least or yards < least) then at, least = node, yards end
		end
		if not at then return end
		wayDone[at] = true
		if at ~= from then ways[base + at] = least end
		local edges = paths[at]
		if edges then
			for on, run in pairs(edges) do
				if known[on] and not wayDone[on] and (not wayBest[on] or least + run < wayBest[on]) then wayBest[on] = least + run end
			end
		end
	end
end

-- The same search, but it stops at `to` and returns the nodes on the way.
function Flight.Route(from, to, known)
	local paths = T.data.flightPaths
	if not (paths and from and to) then return nil end
	wipe(wayBest)
	wipe(wayBack)
	wipe(wayDone)
	wayBest[from] = 0
	while true do
		local at, least
		for node, yards in pairs(wayBest) do
			if not wayDone[node] and (not least or yards < least) then at, least = node, yards end
		end
		if not at then return nil end
		if at == to then
			local hops = { to }
			while hops[1] ~= from do table.insert(hops, 1, wayBack[hops[1]]) end
			return hops, least
		end
		wayDone[at] = true
		local edges = paths[at]
		if edges then
			for on, run in pairs(edges) do
				if (known[on] or on == to) and not wayDone[on] and (not wayBest[on] or least + run < wayBest[on]) then
					wayBest[on], wayBack[on] = least + run, at
				end
			end
		end
	end
end

function Flight.Seconds(from, to, known, stamp)
	if not air then return nil end
	local timed = Timed(from, to)
	if timed then return Theirs(timed), true end
	if waysFor ~= stamp then
		wipe(ways)
		wipe(waysFrom)
		waysFor = stamp
	end
	if not waysFrom[from] then FillWays(from, known) end
	local yards = ways[from * 65536 + to]
	if yards then return yards / Flight.Speed() * Pace(), false end
end

function Flight.Adopt(older)
	if not air or type(older) ~= "table" or type(older.times) ~= "table" then return end
	local changed = false
	for key, seconds in pairs(older.times) do
		if not air.times[key] then
			air.times[key] = seconds
			changed = true
		end
	end
	-- Those estimates used the old speed.
	if air.reckoned <= 0 and (older.reckoned or 0) > 0 then
		air.timed, air.reckoned = older.timed or 0, older.reckoned * RECKONED_AT / AIR_SPEED
		changed = true
	end
	ends = nil
	if changed and ns then ns.flightTimedVersion = (ns.flightTimedVersion or 0) + 1 end
end

local names = {}   -- node -> name, for early landings
-- Reads the open flight master's map into `board`.
local function Board()
	local nodes = C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())
	board = {}
	local ids, here = {}, 0
	for _, node in ipairs(nodes) do
		ids[node.slotIndex] = node.nodeID
		if node.nodeID and node.name then names[node.nodeID] = node.name:match("^[^,]+") end
		if node.state == Enum.FlightPathState.Current then here = node.nodeID or 0 end
	end
	local paths = T.data.flightPaths
	for _, node in ipairs(nodes) do
		if node.state == Enum.FlightPathState.Reachable and node.name then
			local slot = node.slotIndex
			local key, yards = { here }, paths and 0 or nil
			for hop = 1, GetNumRoutes(slot) do
				local from, to = ids[TaxiGetNodeSlot(slot, hop, true)], ids[TaxiGetNodeSlot(slot, hop, false)]
				local run = yards and from and to and paths[from] and paths[from][to]
				yards = run and yards + run or nil
				key[#key + 1] = to or 0
			end
			-- The game listed no hops, so there's nothing to estimate from.
			if #key == 1 then key[2], yards = node.nodeID or 0, nil end
			board[slot] = { to = node.name:match("^[^,]+"), key = table.concat(key, ">"), yards = yards }
		end
	end
end

-- The line

-- The current flight's path. Shy.Maps.Smooth's fields, plus:
--   flight, key, continent
--   ends      each hop's last point
--   hops      the node each hop ends at
--   masters   the position of each hop's flight master: { north, west }
--   before    yards flown on another continent before this line starts
--   at, seen, atNorth, atWest   the point you were last at, when, and your position then
local line

-- When a flight passes a flight master without landing, the game skips the points of both paths within PASS yards
-- of them.
local PASS = 40
local function Apart(an, aw, bn, bw)
	return (an - bn) ^ 2 + (aw - bw) ^ 2 > PASS * PASS
end

local lined, linedCount = {}, 0   -- node chain -> line, or false if a hop's path is unknown
local Make
local function Lined(key)
	local kept = lined[key]
	if kept ~= nil then return kept or nil end
	if linedCount >= MADE then
		wipe(lined)
		linedCount = 0
	end
	kept = Make(key)
	lined[key], linedCount = kept or false, linedCount + 1
	return kept
end
if Shy.Memory then
	Shy.Memory.Cache("Flights: lines made", function()
		wipe(lined)
		linedCount = 0
	end, function() return linedCount end)
end
local makeHops, makePoints, makeLast = {}, {}, {}   -- reused by Make
Make = function(key)
	local all = T.data.flightWays
	if not all then return nil end
	wipe(makeHops)
	wipe(makePoints)
	wipe(makeLast)
	local hops, points, last, masters, continent, before = makeHops, makePoints, makeLast, {}, nil, 0
	for node in key:gmatch("%d+") do hops[#hops + 1] = tonumber(node) end
	for i = 2, #hops do
		local way = all[hops[i - 1]] and all[hops[i - 1]][hops[i]]
		if not way then return nil end
		-- The flight changes continent: start the line over there, but remember the yards flown so far.
		if continent and continent ~= way[1] then
			for j = 3, #points - 1, 2 do
				before = before + math.sqrt((points[j] - points[j - 2]) ^ 2 + (points[j + 1] - points[j - 1]) ^ 2)
			end
			wipe(points)
			wipe(last)
			wipe(masters)
		end
		continent = way[1]
		-- Skip the points near the flight masters it only passes (PASS). A path often starts back over the end of
		-- the one before, so drop points from that end until this path has moved away from it.
		local first, final = i == 2 or #points == 0, i == #hops
		local count = (#way - 1) / 2
		local sn, sw, en, ew = way[2], way[3], way[#way - 1], way[#way]
		local passed = false
		for k = 1, count do
			local n, w = way[2 * k], way[2 * k + 1]
			local tail = #points
			if passed or first or tail == 0 or Apart(points[tail - 1], points[tail], n, w) then
				if (first or (k >= 3 and Apart(sn, sw, n, w))) and (final or (k < count and Apart(en, ew, n, w))) then
					passed = true
					points[tail + 1], points[tail + 2] = n, w
				end
			else
				points[tail], points[tail - 1] = nil, nil
				if last[#last] and last[#last] > (tail - 2) / 2 then last[#last] = (tail - 2) / 2 end
			end
		end
		last[#last + 1] = #points / 2
		masters[#masters + 1] = { en, ew }
	end
	local made = Maps.Smooth(points, BEND)
	if not made then return nil end
	made.key, made.continent, made.ends, made.hops, made.before, made.masters = key, continent, {}, {}, before, masters
	for hop, point in ipairs(last) do made.ends[hop] = made.point[point] end
	-- Only the hops on the last continent.
	for i = #hops - #last + 1, #hops do made.hops[#made.hops + 1] = hops[i] end
	return made
end

-- Only the part on the continent it lands on.
function Flight.Path(hops)
	local made = hops and #hops > 1 and Lined(table.concat(hops, ">"))
	if not (made and made.n) then return nil end
	local flat = { made.continent }
	for i = 1, made.n do flat[#flat + 1], flat[#flat + 2] = made.north[i], made.west[i] end
	return flat
end

-- Points `line` at the current flight. Returns nil if its path is unknown.
local function Lines()
	if not flight then return nil end
	if not line or line.flight ~= flight then
		line = (line and line.key == flight.key and line.n) and line or Lined(flight.key) or { key = flight.key }
		line.flight, line.at = flight, nil
	end
	return line.n and line or nil
end

-- The point where the flight lands. stopAt is set by an early landing.
local function Last()
	return flight.stopAt or line.n
end

-- Seconds per yard of the line.
local function Rate()
	if flight.rate then return flight.rate end
	if flight.seconds and line and line.n and line.along[line.n] > 0 then
		return flight.seconds / (line.along[line.n] + (line.before or 0))
	end
	return Pace() / Flight.Speed()
end

-- A line can pass the same spot more than once: it loops, or leaves a town the way it came in. Of the stretches
-- within NEAR yards of you, picks the one closest to `expect` yards along the line, and returns its nearest point.
-- nil if there are none. Searches from point `from` onward.
local function Pass(north, west, from, expect)
	local near, best, off = NEAR * NEAR, nil, math.huge
	local i = from
	while i <= line.n do
		if (line.north[i] - north) ^ 2 + (line.west[i] - west) ^ 2 <= near then
			local close, least = i, (line.north[i] - north) ^ 2 + (line.west[i] - west) ^ 2
			while i < line.n do
				local away = (line.north[i + 1] - north) ^ 2 + (line.west[i + 1] - west) ^ 2
				if away > near then break end
				i = i + 1
				if away < least then close, least = i, away end
			end
			local by = math.abs(line.along[close] - expect)
			if by < off then best, off = close, by end
		end
		i = i + 1
	end
	return best
end

-- Returns the point of the line you're at. It never goes back, and only searches as far ahead as you can have flown
-- since the last call, so it can't jump to a later pass of a loop. If you're nowhere near that part, Pass picks a
-- stretch by how long you've been flying.
local function Passed(north, west)
	local now, at = GetTime(), line.at
	-- Both maps ask in the same frame.
	if at and now == line.seen and north == line.atNorth and west == line.atWest then return at end
	line.atNorth, line.atWest = north, west
	local best
	if at then
		local gone = (now - line.seen) / Rate()
		local reach = line.along[at] + gone * FASTEST + SLACK
		local to = at
		while to < line.n and line.along[to + 1] <= reach do to = to + 1 end
		local away
		best, away = Maps.Nearest(line, north, west, at, math.min(line.n, to + 1))
		if away > NEAR then best = Pass(north, west, at, line.along[at] + gone) or best end
	else
		local expect = (now - flight.started) / Rate() - (line.before or 0)
		best = Pass(north, west, 1, expect) or Maps.Nearest(line, north, west, 1, line.n)
	end
	line.at, line.seen = best, now
	return best
end

-- The same for your current position. Without one, returns the last point. nil if the path is unknown.
local function Here()
	if not Lines() then return nil end
	local continent, north, west = Shy.Here(true)
	if not north or continent ~= line.continent then return line.at end
	return Passed(north, west)
end

function Flight.Line(continent, north, west)
	if T.asleep or not north or not UnitOnTaxi("player") or not Lines() or line.continent ~= continent then return nil end
	local at, last = Passed(north, west), Last()
	return line, math.min(at + 1, last), last
end

function Flight.Landing()
	if not Lines() then return nil end
	local last = Last()
	return line.continent, line.north[last], line.west[last]
end

-- Taking off and landing

local Redraw, trip           -- the line on the maps (Shy.Maps.Trip), created at login

-- Drawn on the next frame, so take-off doesn't do all its work in one. flight.laidWide is the minimap's width then.
local laying = false
local Lay = Shy.Clocked("flight: laid on the maps", function()
	laying = false
	if flight then flight.laidWide = Minimap:GetWidth() end
	if Redraw and (flight or not trip or trip.mini.up or (trip.map and trip.map.lined)) then Redraw() end
end)
local function Tell()
	if not laying then
		laying = true
		C_Timer.After(0, Lay)
	end
	Shy:Fire("SHY_FLIGHT", flight)
end

-- offer: a board entry, or the one saved before a reload. rough: don't save its time.
local function TakeOff(offer, started, rough)
	local seconds, sure = Known(offer)
	local named = offer.names or {}
	for text in offer.key:gmatch("%d+") do
		local node = tonumber(text)
		named[node] = named[node] or names[node]
	end
	flight = { to = offer.to, key = offer.key, yards = offer.yards, seconds = seconds, sure = sure, started = started, rough = rough, names = named }
	Tell()
end

-- Landing early takes you to the end of the current hop. Sets where that is on the line (flight.stopAt), the seconds
-- left from now (earlyLeft, earlyAt), and flight.rate, because Rate would divide by the new line's length. Does
-- nothing if the path is unknown.
local function Early()
	flight.early = true
	local at = Here()
	if not at then return end
	for hop, last in ipairs(line.ends) do
		-- The line cuts past the flight master, so you can be past the hop's last point and still land there.
		local master = line.masters and line.masters[hop]
		if last >= at or (master and (line.north[at] - master[1]) ^ 2 + (line.west[at] - master[2]) ^ 2 <= NEAR * NEAR) then
			local node, final = line.hops[hop], hop == #line.ends
			flight.rate = Rate()
			if not final then
				local chain = {}
				for each in flight.key:gmatch("%d+") do
					chain[#chain + 1] = each
					if #chain > 1 and tonumber(each) == node then break end
				end
				-- Switch to the line that ends here. It flies all the way in, so its points differ near the end.
				local made = Lined(table.concat(chain, ">"))
				if made and made.n then
					made.flight = flight
					line, last = made, made.n
					at = math.min(Here() or last, last)
				end
			end
			flight.stopAt = last
			flight.to = flight.names[node] or (final and flight.to) or "the next flight point"
			flight.earlyLeft, flight.earlyAt = (line.along[last] - line.along[at]) * Rate(), GetTime()
			return
		end
	end
end

local function Land()
	local took = GetTime() - flight.started
	if not flight.rough and not flight.early and took >= SHORTEST then
		took = took * Fast()
		-- Each route counts toward Pace once.
		if flight.yards and not air.times[flight.key] then
			air.timed, air.reckoned = air.timed + took, air.reckoned + flight.yards / AIR_SPEED
		end
		air.times[flight.key] = math.floor(took * 10 + 0.5) / 10
		ends = nil
		if ns then ns.flightTimedVersion = (ns.flightTimedVersion or 0) + 1 end
	end
	flight = nil
	Saved()[Shy.Profiles.Character()] = nil
	Tell()
end

local function Watch()
	local now = GetTime()
	if asked and now - asked.at > TAKE_OFF then asked = nil end
	if UnitOnTaxi("player") then
		if not flight and asked then
			TakeOff(asked.offer, now)
			Saved()[Shy.Profiles.Character()] = { to = flight.to, key = flight.key, yards = flight.yards, at = time(), names = flight.names }
			asked = nil
		end
	elseif flight then
		Land()
	end
	-- The minimap may have no size yet at take-off. Try again when its width changes, not on every check: it's slow.
	if flight and trip and not laying and not trip.mini.frame:IsShown() and Minimap:IsVisible() then
		local wide = Minimap:GetWidth()
		if wide > 0 and wide ~= flight.laidWide then
			local continent, north, west = Shy.Here(true)
			if Flight.Line(continent, north, west) then
				flight.laidWide = wide
				trip:Update()
			end
		end
	end
end

-- Picks a flight up again after a reload.
local function Resume()
	local saved = Saved()[Shy.Profiles.Character()]
	if saved and saved.key and saved.at and UnitOnTaxi("player") then
		TakeOff(saved, GetTime() - (time() - saved.at), true)
	else
		Saved()[Shy.Profiles.Character()] = nil
	end
end

function Flight.Now()
	return flight
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

function Flight.Left()
	if not flight then return nil end
	if flight.early then
		-- We don't know where it lands.
		if not flight.earlyLeft then return nil end
		local label, at = "Flying to " .. flight.to, Here()
		local left = at and (line.along[flight.stopAt] - line.along[at]) * Rate() or flight.earlyLeft - (GetTime() - flight.earlyAt)
		if left <= 0 or flight.earlyLeft <= 0 then return label, 0, 0, "landing" end
		return label, left, math.min(1, left / flight.earlyLeft), "about " .. Clock(left)
	end
	local label, gone = "Flying to " .. flight.to, GetTime() - flight.started
	local left = flight.seconds and flight.seconds - gone
	if left and left > 0 then return label, left, left / flight.seconds, (flight.sure and "" or "about ") .. Clock(left) end
	if flight.sure then return label, 0, 0, "landing" end
	return label, gone, 0, Clock(gone) .. " so far"
end

Redraw = function()
	if trip then trip:Update() end
end

function Flight.Offer(slot)
	local offer = air and board and board[slot]
	if offer then return Known(offer) end
end

Flight.Clock = Clock

Shy:On("SHY_LOGIN", function()
	local saved = T.Saved().air or {}
	saved.times, saved.timed, saved.reckoned = saved.times or {}, saved.timed or 0, saved.reckoned or 0
	-- air.reckoned is a total of estimates at one speed, so convert it if AIR_SPEED has changed.
	if saved.speed ~= AIR_SPEED then
		saved.reckoned = saved.reckoned * (saved.speed or RECKONED_AT) / AIR_SPEED
		saved.speed = AIR_SPEED
	end
	T.Saved().air = saved
	air = saved
	-- Builds the line before take-off, which has enough to do.
	local Ready = Shy.Clocked("flight: its line", function()
		if asked then Lined(asked.offer.key) end
	end)
	hooksecurefunc("TakeTaxiNode", function(slot)
		local offer = board and board[slot]
		asked = offer and { offer = offer, at = GetTime() } or nil
		if asked then C_Timer.After(0, Ready) end
	end)
	hooksecurefunc("TaxiRequestEarlyLanding", function()
		if flight and not flight.early then
			Early()
			Tell()
		end
	end)
	trip = Maps.Trip({ color = Shy.Theme.TRAVEL.flight, sign = "flight", strip = "Flight", Line = Flight.Line, Left = Flight.Left,
		To = function() return flight and flight.to end, unknown = { "Next flight point", "Landing early" }, aboard = true })
	-- ShyWay was turned off or on: hide or show the line.
	Shy:On("SHY_TERRAIN", function(why)
		if why == "way" then Redraw() end
	end)
	-- Runs every WATCH seconds from picking a flight until it lands. PLAYER_CONTROL_LOST and GAINED fire at take-off
	-- and landing, and wake it.
	local looking = false
	local Look
	Look = Shy.Clocked("flight: a look", function()
		looking = false
		Watch()
		if (flight or asked) and not looking then
			looking = true
			C_Timer.After(WATCH, Look)
		end
	end)
	local function Wake()
		if not looking then Look() end
	end
	hooksecurefunc("TakeTaxiNode", Wake)
	local events = CreateFrame("Frame")
	events:RegisterEvent("TAXIMAP_OPENED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterEvent("PLAYER_CONTROL_LOST")
	events:RegisterEvent("PLAYER_CONTROL_GAINED")
	events:SetScript("OnEvent", function(_, event, login, reload)
		if event == "TAXIMAP_OPENED" then
			Board()
		elseif event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
			Wake()
		else
			if reload then
				Resume()
			elseif login then
				Saved()[Shy.Profiles.Character()] = nil
			end
			Wake()
		end
	end)
end)
