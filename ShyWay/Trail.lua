-- Finds the way you're being led along once and caches it, so the maps and the arrow all show the same line.
--
-- Ground.lua works a way out exactly, "floor by floor", near you, and only roughly, "over nodes" 33 yards apart,
-- further on. The rough part can pass through walls and be tens of yards from where you'd walk.
--
-- Following a trail only changes which point is next. A new one is asked for when:
--   - you left it: ASIDE yards from an exact part, or STRAY yards from a rough one and heading elsewhere (Gone)
--   - you've nearly walked the exact part
--   - it ends near the place instead of at it, and you're close to its end
--   - it's rough from the start ("rough"), because the floors weren't found
--   - you're on another level than we thought
--   - there's a much quicker way from where you are now (Longer)
-- The old trail stays until the new one is found. If the new one goes a different way and isn't clearly quicker,
-- the old one stays for good. Otherwise the line would keep turning as you walk.
--
-- Places further than Shy.Way.REACH yards are led to one stop at a time (Chunk).
--
--   Shy.Way.Trail(world, north, west, toNorth, toWest [, level, up]) -> way, at, short
--        The way from your position, and the point of it you're walking toward (2 or later). way, level and up are
--        the same as AskWay's in Ground.lua. Callers share the way: never write to it.
--        nil, "working": not found yet. nil: no way known, so draw a straight line.
--        short: { north, west } when the way ends somewhere else, so don't draw a straight line past it. It's
--        either the next stop (with via = its name, stop), or where the climb to a place you can't walk to starts.
--   Shy.Way.Trailed(world, toNorth, toWest, north, west) -> way, at, short
--        The same, but only from the cache. For callers that run every frame.
--   Shy.Way.Trailing(world, toNorth, toWest, north, west) -> true, name
--        True while the first trail to a place is being found and there's no line to show. name: the stop it leads
--        to first, if known. Only reads the cache.
--   Shy.Way.Along(way, at, north, west) -> at, off
--        Moves `at` on to the point you're walking toward now. off: how many yards you are from the way.
--   Shy.Way.Jumps(way) -> { [point] = yards } or nil
--        Where a way jumps down an edge: the stretch ending at that point falls that many yards. Drops slowed by a
--        spell are in way.drop instead.

local T = Shy.Way

-- In yards unless noted. A "stretch" is the line between two points, named by the point it ends at.
local STRAY = 60             -- this far from a rough trail may mean you left it
local ASIDE = 10             -- this far from an exact one does
local FINE_LEFT = 40         -- ask again when less than this of the exact part is left
local SHORT = 4              -- a trail ending further than this from the place "ends short"
local SHORT_LEFT = 60        -- ask again when this close to such an end
local NEAR_END = 45          -- don't ask again this close to the end. You can see the place, and asking stutters.
local AGAIN = 20             -- how far you must walk before asking again, unless you left the trail
local AHEAD = 4              -- how many stretches you can move on in one call. Tight ground has many short ones.
local CUT = 2                -- being this much closer to a later stretch means you're on it
local KEPT = 60              -- places cached
local FOLLOW = 8             -- extra distance to search along the trail, on top of what you walked
-- A new way must be quicker by both of these to replace the trail. Estimates for the same way differ by up to 6
-- seconds, so SHORTER_BY has to be more than that.
local SWITCH = 1.2           -- times as quick
local SHORTER_BY = 7         -- seconds
-- SameWay: a new way must meet the trail within JOIN, and stay within AGREE of it from there.
local JOIN = 150
local AGREE = 100
local HOLD = 150             -- after turning a new way down, walk this far before asking again
local REJOIN_OFF = 20        -- how far off the trail you must be before Rejoin searches
local REJOIN_AHEAD = 500     -- how far along it Rejoin searches
local SHORTER_EVERY = 1      -- seconds between checks for a quicker way
local READ = 20              -- Trailed ignores a trail you've left if it was last asked for from further away than this
local places, count = {}, 0  -- PlaceKey -> { [roads, level and height] = trail, last = the last trail asked for }

-- Returns the distance to the stretch ending at point `to`, and how far along it you are (0 at its start, 1 at its
-- end, and beyond both).
local function Stretch(way, to, north, west)
	local an, aw = way[to * 3 - 5], way[to * 3 - 4]
	local dn, dw = way[to * 3 - 2] - an, way[to * 3 - 1] - aw
	local whole = dn * dn + dw * dw
	local share = whole > 0 and ((north - an) * dn + (west - aw) * dw) / whole or 1
	local held = math.max(0, math.min(1, share))
	return math.sqrt((north - an - dn * held) ^ 2 + (west - aw - dw * held) ^ 2), share
end

-- Height along stretch `to` at `share` (0..1), or nil if heights aren't known.
local function StretchUp(way, to, share)
	local ups = way.up
	local a, b = ups and ups[to - 1], ups and ups[to]
	if not (a or b) then return nil end
	local held = math.max(0, math.min(1, share))
	return (a and b) and (a + (b - a) * held) or a or b
end

-- Only moves on one stretch after another, and never back. A way up a tower passes over itself, so the nearest
-- stretch can be the wrong one. When `up` and `way.up` are known, never skip ahead onto a stretch on another storey.
local STOREY = 2.5
local STAIR_REACH = 2.5
function T.Along(way, at, north, west, up)
	at = math.max(2, math.min(at, way.n))
	local off, share = Stretch(way, at, north, west)
	local curZ = up and StretchUp(way, at, share) or nil
	local curD = curZ and math.sqrt(off * off + (up - curZ) ^ 2) or off
	for _ = 1, AHEAD do
		if at >= way.n then break end
		local nextOff, nextShare = Stretch(way, at + 1, north, west)
		local nextZ = up and StretchUp(way, at + 1, nextShare) or nil
		local nextD = nextZ and math.sqrt(nextOff * nextOff + (up - nextZ) ^ 2) or nextOff
		local sameStorey = not (up and nextZ and math.abs(nextZ - up) > STOREY)
		local ups = way.up
		local endZ = ups and ups[at] or nil
		local prevZ, afterZ = ups and ups[at - 1] or nil, ups and ups[at + 1] or nil
		local climbing = endZ and ((prevZ and math.abs(endZ - prevZ) >= 1.5) or (afterZ and math.abs(afterZ - endZ) >= 1.5))
		local climbGap = climbing and 1.5 or STOREY
		local cleared = share >= 1 and (not climbing or off <= STAIR_REACH) and not (up and endZ and math.abs(endZ - up) > climbGap)
		if not (cleared or (sameStorey and nextShare > 0 and nextD + CUT < curD)) then break end
		at, off, share, curD = at + 1, nextOff, nextShare, nextD
	end
	return at, off
end

-- Stretch's distance in 3D, if the way's heights are known. up: your height.
local function Near(way, to, north, west, up)
	local off, share = Stretch(way, to, north, west)
	local height = StretchUp(way, to, share)
	if not height then return off end
	return math.sqrt(off * off + (up - height) ^ 2)
end

-- T.Along, plus your height if it's known, which tells the turns of a winding stair apart. Only searches as far ahead
-- as you can have walked since the last call. Also returns your height.
local function Follow(trail, world, north, west)
	local way = trail.way
	local up = T.Up(world)
	local at, off = T.Along(way, trail.at, north, west, up)
	local wasN, wasW, wasUp = trail.seenN, trail.seenW, trail.seenUp
	trail.seenN, trail.seenW, trail.seenUp = north, west, up
	if not (up and wasUp) then return at, off, up end
	-- `moved` is a straight line, and the stair between is up to half again as long. Doubled below to be safe.
	local moved = math.sqrt((north - wasN) ^ 2 + (west - wasW) ^ 2 + (up - wasUp) ^ 2)
	local best, nearest = at, Near(way, at, north, west, up)
	for to = at + 1, way.n do
		if trail.yards[to - 1] - trail.yards[at - 1] > 2 * moved + FOLLOW then break end
		local _, toShare = Stretch(way, to, north, west)
		local toZ = StretchUp(way, to, toShare)
		if not (toZ and math.abs(toZ - up) > STOREY) then
			local yards = Near(way, to, north, west, up)
			if yards + CUT < nearest then best, nearest = to, yards end
		end
	end
	if best == at then return at, off, up end
	local on, onOff = T.Along(way, best, north, west, up)
	return on, onOff, up
end

-- Your heading over the last few seconds. Stepping aside to fight or loot doesn't mean you left the trail.
local INTENT = 8             -- seconds of movement used
local TRACK_EVERY = 0.5      -- seconds between saved positions
local MOVED = 15             -- moving less than this in that time has no heading
local RUN_MOST = 30          -- yards a second. Faster is a teleport.
local ALONG = 0.3            -- cosine of the largest angle (about 73 degrees) that still counts as the same way
local LOOK_ALONG = 60        -- how much of the trail ahead gives its direction
local FAR = 200              -- this far from a trail you've left it, whatever your heading
local seenAt, seenN, seenW, seenIn = {}, {}, {}, nil   -- saved times, norths and wests, and their world
local jumps = 0              -- how many times you've been teleported

local function Forget()
	wipe(seenAt)
	wipe(seenN)
	wipe(seenW)
end

local function Track(world, north, west)
	local now, n = GetTime(), #seenAt
	if seenIn ~= world then
		Forget()
		seenIn, n = world, 0
	end
	if n > 0 then
		local gap = now - seenAt[n]
		if (north - seenN[n]) ^ 2 + (west - seenW[n]) ^ 2 > (STRAY + RUN_MOST * gap) ^ 2 then
			jumps = jumps + 1
			Forget()
			n = 0
		elseif gap < TRACK_EVERY then
			return
		end
	end
	n = n + 1
	seenAt[n], seenN[n], seenW[n] = now, north, west
	while seenAt[1] < now - INTENT do
		table.remove(seenAt, 1)
		table.remove(seenN, 1)
		table.remove(seenW, 1)
	end
end

-- A unit vector, or nil if you've hardly moved.
local function Heading()
	local n = #seenAt
	if n < 2 then return nil end
	local dn, dw = seenN[n] - seenN[1], seenW[n] - seenW[1]
	local moved = math.sqrt(dn * dn + dw * dw)
	if moved < MOVED then return nil end
	return dn / moved, dw / moved
end

-- The trail's direction from point `at - 1` on: a unit vector, or nil.
local function Runs(trail, at)
	local way, yards = trail.way, trail.yards
	local to = at
	while to < way.n and yards[to] - yards[at - 1] < LOOK_ALONG do to = to + 1 end
	local dn, dw = way[to * 3 - 2] - way[at * 3 - 5], way[to * 3 - 1] - way[at * 3 - 4]
	local d = math.sqrt(dn * dn + dw * dw)
	if d == 0 then return nil end
	return dn / d, dw / d
end

-- hn, hw: your heading.
local function Heads(trail, at, hn, hw)
	local rn, rw = Runs(trail, at)
	return rn ~= nil and hn * rn + hw * rw >= ALONG
end

-- Whether you've left a trail you're `off` yards from: you're FAR away, were teleported, or are heading neither along
-- it nor back to it.
local function Gone(trail, at, off, north, west)
	if off > FAR or trail.jumps ~= jumps then return true end
	local hn, hw = Heading()
	if not hn then return false end
	if Heads(trail, at, hn, hw) then return false end
	local way = trail.way
	local bn, bw = way[at * 3 - 2] - north, way[at * 3 - 1] - west
	local back = math.sqrt(bn * bn + bw * bw)
	return not (back > 0 and (hn * bn + hw * bw) / back >= ALONG)
end

-- You took a shortcut across a bend: continue from the later stretch you're close to, if you're heading along it.
-- Needs REJOIN_OFF, because the turns of a stair are only a few yards apart.
local function Rejoin(trail, at, off, north, west, up)
	if off <= REJOIN_OFF then return at, off end
	local hn, hw = Heading()
	if not hn then return at, off end
	local way, yards = trail.way, trail.yards
	local best, nearest = at, up and Near(way, at, north, west, up) or off
	for to = at + 1, way.n do
		if yards[to - 1] - yards[at] > REJOIN_AHEAD then break end
		local _, toShare = Stretch(way, to, north, west)
		local toZ = up and StretchUp(way, to, toShare) or nil
		if not (up and toZ and math.abs(toZ - up) > STOREY) then
			local d = up and Near(way, to, north, west, up) or Stretch(way, to, north, west)
			if d <= STRAY and d + CUT < nearest and Heads(trail, to, hn, hw) then best, nearest = to, d end
		end
	end
	if best == at then return at, off end
	return T.Along(way, best, north, west, up)
end

-- Stores a new way in a trail, asked for from (north, west). Sets:
--   yards   the distance along the way to each point. The table is reused.
--   fine    the last point of the exact part, "none" or "all"
--   short   true if it ends short of the place
local function Keep(trail, way, north, west, toNorth, toWest)
	local yards = trail.yards
	if not yards then yards = {} end
	yards[1] = 0
	for point = 2, way.n do
		yards[point] = yards[point - 1] + math.sqrt((way[point * 3 - 2] - way[point * 3 - 5]) ^ 2 + (way[point * 3 - 1] - way[point * 3 - 4]) ^ 2)
	end
	for point = way.n + 1, #yards do yards[point] = nil end
	local fine = 1
	while way.fine and fine < way.n and way.fine[fine + 1] do fine = fine + 1 end
	trail.fine = fine >= way.n and "all" or fine < 2 and "none" or fine
	trail.short = math.sqrt((way[way.n * 3 - 2] - toNorth) ^ 2 + (way[way.n * 3 - 1] - toWest) ^ 2) > SHORT
	trail.way, trail.yards, trail.north, trail.west, trail.at = way, yards, north, west, 2
	trail.lookedNorth = nil   -- lets Longer check again
	trail.held, trail.jumps = nil, jumps
end

-- Yards left from your position to point `to`. at: the point you're walking toward.
local function Left(trail, at, north, west, to)
	if at > to then return 0 end
	local way = trail.way
	return trail.yards[to] - trail.yards[at] + math.sqrt((way[at * 3 - 2] - north) ^ 2 + (way[at * 3 - 1] - west) ^ 2)
end

-- True for HOLD yards after turning a new way down.
local function Holding(trail, north, west)
	local held = trail.held
	return held ~= nil and (north - held.north) ^ 2 + (west - held.west) ^ 2 < HOLD * HOLD
end

-- Saves what a request was made with, as fields of the trail to save a table.
--   fresh   take the answer even if it goes a different way
--   aside   you're only a step off the trail, so a less exact answer is ignored
local function Asked(trail, north, west, at, fresh, aside)
	trail.askN, trail.askW, trail.askAt, trail.askFresh, trail.askAside = north, west, at, fresh, aside
	return true
end

-- Saves a position in one of the trail's two reused tables.
local SPOT = { hold = "heldRecord", miss = "missedRecord" }
local function Spot(trail, kind, north, west)
	local spot = trail[SPOT[kind]]
	if not spot then
		spot = {}
		trail[SPOT[kind]] = spot
	end
	spot.north, spot.west = north, west
	return spot
end

-- Whether the stretch ending at `at` is exact. way.close: all of it is.
local function Exact(way, at)
	return way.close or (way.fine and way.fine[at]) or false
end

-- Whether to ask for a trail again: "stray" if you left it, "aside" if you're a step off an exact part, true if more
-- of it can be found.
local function Stale(trail, at, off, north, west, up)
	local walked = (north - trail.north) ^ 2 + (west - trail.west) ^ 2
	if up and at > 2 and Exact(trail.way, at) then
		local _, share = Stretch(trail.way, at, north, west)
		local curZ = StretchUp(trail.way, at, share)
		if curZ and math.abs(curZ - up) > STOREY then
			return "aside"
		end
	end
	if off > ASIDE and Exact(trail.way, at) then
		-- A trail can start some yards from you, so being off it isn't enough: you must have moved too.
		if walked < ASIDE * ASIDE then return false end
		return off > STRAY and Gone(trail, at, off, north, west) and "stray" or "aside"
	end
	if off > STRAY then return Gone(trail, at, off, north, west) and "stray" end
	if walked < AGAIN * AGAIN then return false end
	if Holding(trail, north, west) then return false end
	if trail.rough then return true end
	local left = Left(trail, at, north, west, trail.way.n)
	-- Only once: some places can't be reached exactly, and end short every time.
	local shortOnce = trail.short and not trail.shortAsked
	if left < NEAR_END and off < NEAR_END and not shortOnce then return false end
	local fine = trail.fine
	if type(fine) == "number" and Left(trail, at, north, west, fine) < FINE_LEFT then return true end
	if shortOnce and left < SHORT_LEFT then
		trail.shortAsked = true
		return true
	end
	return false
end

-- nil if the way has no time.
local function SecondsLeft(trail, at, north, west)
	local way = trail.way
	if not (way.seconds and way.yards and way.yards > 0) then return nil end
	return way.seconds * Left(trail, at, north, west, way.n) / way.yards
end

local function Quicker(seconds, left)
	return left > seconds * SWITCH and left - seconds > SHORTER_BY
end

-- Whether there's a clearly quicker way from where you are now.
local function Longer(trail, at, world, north, west, toNorth, toWest, level, up)
	local way = trail.way
	if not (way.seconds and way.yards and way.yards > 0) then return false end
	if (north - trail.north) ^ 2 + (west - trail.west) ^ 2 < AGAIN * AGAIN then return false end
	if Holding(trail, north, west) then return false end
	local now = GetTime()
	if trail.lookedAt and now - trail.lookedAt < SHORTER_EVERY then return false end
	-- Already checked from this exact spot. SHY_TERRAIN clears it.
	if trail.lookedNorth == north and trail.lookedWest == west then return false end
	trail.lookedAt = now
	local left = SecondsLeft(trail, at, north, west)
	local seconds = T.Ask(world, north, west, toNorth, toWest, level, up)
	if seconds ~= nil then trail.lookedNorth, trail.lookedWest = north, west else trail.lookedNorth = nil end
	return seconds ~= nil and Quicker(seconds, left)
end

-- Whether a new way goes the same way as the trail (JOIN, AGREE). Checks a spot every SAMPLE yards along it.
-- from: the trail's point you were walking toward when you asked.
local SAMPLE = 25
local function SameWay(trail, from, found)
	local way, yards = trail.way, trail.yards
	local k, run, joined = math.max(2, from), 0, false
	for i = 2, found.n do
		local an, aw = found[i * 3 - 5], found[i * 3 - 4]
		local bn, bw = found[i * 3 - 2], found[i * 3 - 1]
		local long = math.sqrt((bn - an) ^ 2 + (bw - aw) ^ 2)
		local steps = math.max(1, math.ceil(long / SAMPLE))
		for step = 1, steps do
			local n, w = an + (bn - an) * step / steps, aw + (bw - aw) * step / steps
			run = run + long / steps
			-- The trail's nearest stretch, from k on and not much further than the new way has gone.
			local best, bestTo = math.huge, k
			for to = k, way.n do
				if yards[to - 1] - yards[k - 1] > long + 2 * AGREE + SAMPLE then break end
				local d = Stretch(way, to, n, w)
				if d < best then best, bestTo = d, to end
			end
			if best <= AGREE then
				joined, k = true, bestTo
			elseif joined or run > JOIN then
				return false
			end
		end
	end
	return joined
end

-- Packs a position, to a tenth of a yard, into a number. This runs every frame, and a string would make garbage.
-- Works for positions under 2^18 tenths from 0.
local KEY = { span = 2 ^ 19, half = 2 ^ 18 }
local function PlaceKey(world, north, west)
	return (world * KEY.span + math.floor(north * 10 + 0.5) + KEY.half) * KEY.span + math.floor(west * 10 + 0.5) + KEY.half
end

local ROAD_IDX = { high = 1, auto = 2, always = 3 }   -- T.Roads() as a number, for Lead's key

local Took

-- Your last position in that world, or where the trail was asked for.
local function Latest(world, trail)
	local n = #seenAt
	if seenIn == world and n > 0 then return seenN[n], seenW[n] end
	return trail.askN, trail.askW
end

-- Returns the callback for AskWay, which is called with the answer, or with "working" after Tier.WAIT seconds. It
-- stores the answer even if nothing calls Trail again, and fires SHY_TERRAIN for callers that only read the cache.
-- Always the same function for a trail, because Ground.lua waits once per function.
local function Told(trail)
	local done = trail.told
	if done then return done end
	done = function(found, state)
		if not trail.asking then return end
		if state == "working" then
			trail.asking, trail.stand = nil, nil
			if not trail.way then
				trail.missed = Spot(trail, "miss", trail.askN, trail.askW)
			elseif trail.rough then
				-- Keep trying: the exact way may still come, also if you stand still.
				trail.again = true
			end
		else
			local north, west = Latest(trail.world, trail)
			Took(trail, found, state, north, west, trail.toNorth, trail.toWest)
			-- No way there. Start on the way to its foot now, so the line shows sooner.
			if trail.footing then T.Trail(trail.world, north, west, trail.toNorth, trail.toWest, trail.level, trail.up) end
		end
		T.Tier.Settled(trail.world)
	end
	trail.told = done
	return done
end

-- Returns way, at for one place, like T.Trail, and leaves the trail in `led`. A trail's other fields:
--   north, west      where it was asked for from. askN and askW are the same for a request still open.
--   asking           a request is open
--   again            ask for it again on the next call
--   stand            another trail to the same place, shown until this one is found
--   missed           where you were when no way was found. Not asked again within AGAIN yards of it.
--   held             where you were when a new way was turned down (HOLD)
--   foot, footing    see Foot
--   seenN, seenW, seenUp   your position at the last call
local led
local function Lead(world, north, west, toNorth, toWest, level, up)
	local key = PlaceKey(world, toNorth, toWest)
	local place = places[key]
	if not place then
		if count >= KEPT then
			wipe(places)
			count = 0
		end
		count = count + 1
		place = {}
		places[key] = place
	end
	-- One trail per road setting, level and height, packed into a number.
	local roads = T.Roads()
	local roadIdx = roads and ROAD_IDX[roads] or 0
	local kind
	if level == nil and up == nil then
		kind = roadIdx
	else
		local upCode = up and (math.floor(up * 10 + 0.5) + 65536) or 0
		kind = (roadIdx * 8 + (level or 4)) * 262144 + upCode + 4
	end
	local trail = place[kind]
	if not trail then
		trail = { world = world, toNorth = toNorth, toWest = toWest, level = level, up = up }
		place[kind] = trail
	end
	-- The road setting or level changed. Keep showing the old line until the new one is found.
	local was = place.last
	if was ~= trail and not trail.way and was and (was.way or was.stand) then trail.stand = was.way and was or was.stand end
	place.last = trail
	led = trail
	local way = trail.way
	Track(world, north, west)
	if way then
		local at, off, height = Follow(trail, world, north, west)
		at, off = Rejoin(trail, at, off, north, west, height)
		trail.at = at
		if not trail.asking then
			local stale = trail.again or Stale(trail, at, off, north, west, height)
			if stale or Longer(trail, at, world, north, west, toNorth, toWest, level, up) then
				local again = trail.again
				trail.asking = Asked(trail, north, west, at, (again or stale == "stray" or stale == "aside") or nil,
					(stale == "aside" and not again) or nil)
				trail.again = nil
			end
		end
		if not trail.asking then return way, at end
	elseif not trail.asking then
		local missed = trail.missed
		if missed and (north - missed.north) ^ 2 + (west - missed.west) ^ 2 < AGAIN * AGAIN then return nil end
		trail.asking = Asked(trail, north, west)
	end
	-- Keep asking from where the request started, or the search would restart with every step.
	local found, state = T.AskWay(world, trail.askN, trail.askW, toNorth, toWest, nil, level, true, up, Told(trail))
	if state == "working" then
		if way then return way, trail.at end
		local stand = trail.stand
		if stand and stand.way then
			stand.at = T.Along(stand.way, stand.at or 2, north, west, T.Up(world))
			return stand.way, stand.at
		end
		-- The rough way is known, but the exact part can take many seconds. Show the rough one until then.
		if found and found.n >= 2 then
			Keep(trail, found, trail.askN, trail.askW, toNorth, toWest)
			trail.rough, trail.missed, trail.askFresh = true, nil, true
			trail.at = T.Along(found, 2, north, west, T.Up(world))
			return found, trail.at
		end
		return nil, "working"
	end
	return Took(trail, found, state, north, west, toNorth, toWest)
end

-- Handles the answer to a request. Returns the way to use, old or new, and the point you're walking toward, or nil.
function Took(trail, found, state, north, west, toNorth, toWest)
	local way = trail.way
	trail.asking, trail.stand = nil, nil
	-- An exact way with one point means you're there.
	if found and found.n < 2 and found.close then
		trail.way, trail.missed, trail.foot, trail.footing = nil, nil, nil, nil
		return nil
	end
	-- A rough way with one point is no way: you and the place are in the same node.
	if found and found.n >= 2 then
		-- You're a step off an exact way and the answer is less exact. Keep the old one.
		if way and trail.askAside and (state == "rough" or not Exact(found, 2) or (way.close and not found.close)) then
			trail.north, trail.west = trail.askN, trail.askW
			return way, trail.at
		end
		-- It goes a different way and isn't clearly quicker. Keep the old one.
		if way and not trail.askFresh and not SameWay(trail, trail.askAt, found) then
			local left = SecondsLeft(trail, trail.askAt, trail.askN, trail.askW)
			if left and found.seconds and not Quicker(found.seconds, left) then
				trail.north, trail.west = trail.askN, trail.askW
				trail.held = Spot(trail, "hold", trail.askN, trail.askW)
				return way, trail.at
			end
		end
		Keep(trail, found, trail.askN, trail.askW, toNorth, toWest)
		trail.missed, trail.foot, trail.footing, trail.rough = nil, nil, nil, state == "rough" or nil
		trail.at = T.Along(found, 2, north, west, T.Up(trail.world))
		return found, trail.at
	end
	-- No way found, but you're still on the old one.
	if way and select(2, T.Along(way, trail.at, north, west, T.Up(trail.world))) <= STRAY then
		trail.north, trail.west = north, west
		return way, trail.at
	end
	trail.way, trail.missed = nil, Spot(trail, "miss", north, west)
	trail.footing = true
	return nil
end

-- If you can't walk to a place, we lead you to its "foot": where the climb up to it starts (Tier.Foot). The foot can
-- be out of reach as well and have a foot too, so this repeats up to FEET times.
local FEET = 3
-- Returns the foot of a trail with no way, or nil. nil, "working" while it's being looked for (trail.footing).
local function Foot(trail, world, north, west, toNorth, toWest, level, up)
	if trail.footing then
		local missed = trail.missed
		local footNorth, footWest, state = T.Tier.Foot(world, missed and missed.north or north, missed and missed.west or west,
			toNorth, toWest, level, up)
		if state ~= "working" then
			trail.footing = nil
			trail.foot = footNorth and { north = footNorth, west = footWest } or nil
		elseif not trail.foot then
			return nil, "working"
		end
	end
	return trail.foot
end

-- Searching the ground all the way to a far place is slow. Shy.Way.Journey, on foot only, gives the stops on the way
-- there from shipped data, and the trail leads to the next one.
local ON_FOOT = { flight = false, boat = false, zeppelin = false, airboat = false, tram = false, portal = false }
local ARRIVE = 40                  -- this close to a stop, go on to the next
local HOLDS = 5                    -- seconds before asking again when there was no stop on the way
-- PlaceKey -> {
--   to         the stop you're led to, nil if there's none
--   working    true while the journey is being worked out, since `since`
--   asked      when it was last worked out
--   stale      the ground changed: ask again
--   the rest   the arguments, places and opts of the request, reused
-- }
local chunks, chunkCount = {}, 0
local NONE_VIA = {}
local ChunkTold

-- Returns the chunk for a far place, or nil if it's near enough to lead to directly.
local function Chunk(world, north, west, toNorth, toWest, level, up)
	if not (T.Journey and T.REACH) or (north - toNorth) ^ 2 + (west - toWest) ^ 2 <= T.REACH * T.REACH then return nil end
	local key = PlaceKey(world, toNorth, toWest)
	local chunk = chunks[key]
	if chunk and chunk.to and not chunk.stale and (north - chunk.to.north) ^ 2 + (west - chunk.to.west) ^ 2 > ARRIVE * ARRIVE then
		return chunk
	end
	if chunk and not chunk.to and not chunk.stale and not chunk.working and chunk.asked and GetTime() - chunk.asked < HOLDS then
		return chunk
	end
	if not chunk then
		if chunkCount >= KEPT then
			wipe(chunks)
			chunkCount = 0
		end
		chunk = {}
		chunks[key], chunkCount = chunk, chunkCount + 1
	end
	chunk.world, chunk.north, chunk.west, chunk.toNorth, chunk.toWest, chunk.level, chunk.up = world, north, west, toNorth, toWest, level, up
	local opts = chunk.opts
	if not opts then
		opts = { by = ON_FOOT, done = function() ChunkTold(chunk) end }
		chunk.opts = opts
	end
	local fromPlace = chunk.fromPlace
	if not fromPlace or fromPlace.world ~= world or fromPlace.north ~= north or fromPlace.west ~= west then
		fromPlace = T.Place(world, north, west)
		chunk.fromPlace = fromPlace
	end
	local toPlace = chunk.toPlace
	if not toPlace or toPlace.world ~= world or toPlace.north ~= toNorth or toPlace.west ~= toWest or toPlace.level ~= level or toPlace.up ~= up then
		toPlace = { world = world, north = toNorth, west = toWest, level = level, up = up }
		chunk.toPlace = toPlace
	end
	local journey, state = T.Journey(fromPlace, toPlace, opts)
	if state == "working" then
		-- Give up after Tier.WAIT seconds and lead there directly.
		if not chunk.working then chunk.since = GetTime() end
		if GetTime() - chunk.since <= T.Tier.WAIT then
			chunk.working = true
			return chunk
		end
	end
	chunk.working, chunk.stale, chunk.to, chunk.asked = nil, nil, nil, GetTime()
	-- The first stop you haven't reached. The last leg's end is the place itself, so it doesn't count.
	for index = 1, journey and journey.n or 0 do
		local leg = journey[index]
		local list = leg.via or NONE_VIA
		for at = 1, #list + (index < journey.n and 1 or 0) do
			local stop = list[at] or leg.to
			if (north - stop.north) ^ 2 + (west - stop.west) ^ 2 > ARRIVE * ARRIVE then
				chunk.to = stop
				return chunk
			end
		end
	end
	return chunk
end

-- The journey is known. Asks again to store it, for callers that only read the cache. telling stops it from calling
-- itself.
function ChunkTold(chunk)
	if not chunk.working or chunk.telling then return end
	chunk.telling = true
	local ok, err = pcall(Chunk, chunk.world, chunk.north, chunk.west, chunk.toNorth, chunk.toWest, chunk.level, chunk.up)
	chunk.telling = nil
	if not ok then geterrorhandler()(err) end
	if not chunk.working then T.Tier.Settled(chunk.world) end
end

-- Chunk, but only from the cache.
local function Chunked(world, toNorth, toWest, north, west)
	if not T.REACH or (north and (north - toNorth) ^ 2 + (west - toWest) ^ 2 <= T.REACH * T.REACH) then return nil end
	return chunks[PlaceKey(world, toNorth, toWest)]
end

-- The `short` that T.Trail returns for a chunk. Cached.
local function Short(chunk)
	local stop = chunk.to
	local short = chunk.short
	if not short or short.stop ~= stop then
		short = { north = stop.north, west = stop.west, via = stop.name, stop = stop }
		chunk.short = short
	end
	return short
end

Shy:On("SHY_TERRAIN", function(why)
	if why == "found" then return end
	for _, chunk in pairs(chunks) do chunk.stale = true end
end)

function T.Trail(world, north, west, toNorth, toWest, level, up)
	local chunk = Chunk(world, north, west, toNorth, toWest, level, up)
	if chunk and chunk.to then
		local stop = chunk.to
		local way, at = Lead(world, north, west, stop.north, stop.west, nil, stop.up)
		if way then return way, at, Short(chunk) end
		if at == "working" then return nil, "working" end
		-- No way to the stop: try the place itself.
	elseif chunk and chunk.working then
		return nil, "working"
	end
	local way, at = Lead(world, north, west, toNorth, toWest, level, up)
	if way or at then return way, at end
	local foot, state = Foot(led, world, north, west, toNorth, toWest, level, up)
	local first = foot
	for depth = 1, FEET do
		if not foot then return nil, state, first end
		way, at = Lead(world, north, west, foot.north, foot.west)
		if way or at then return way, at, foot end
		foot, state = Foot(led, world, north, west, foot.north, foot.west)
	end
	return nil, nil, first
end

-- The trail to show for a place: the last one asked for, or its `stand`.
local function Shown(place)
	local trail = place and place.last
	local stand = trail and not trail.way and trail.stand
	if stand and stand.way then return stand end
	return trail
end

local function Read(world, toNorth, toWest, north, west)
	local place = places[PlaceKey(world, toNorth, toWest)]
	local trail = Shown(place)
	local way = trail and trail.way
	local foot = not way and trail and trail.foot
	for _ = 1, foot and FEET or 0 do
		place = places[PlaceKey(world, foot.north, foot.west)]
		trail = Shown(place)
		way = trail and trail.way
		if way or not (trail and trail.foot) then break end
		foot = trail.foot
	end
	if not way then return nil, nil, foot or nil end
	local at, off = T.Along(way, trail.at, north, west, T.Up(world))
	if off > STRAY then
		-- You're off it, but the maps may still draw it while a new one is found, and the arrow has to match them. If
		-- nothing asked for it near here, nothing draws it.
		if not (trail.seenN and (north - trail.seenN) ^ 2 + (west - trail.seenW) ^ 2 <= READ * READ) then return nil, nil, foot or nil end
	end
	return way, at, foot or nil
end

function T.Trailed(world, toNorth, toWest, north, west)
	local chunk = Chunked(world, toNorth, toWest, north, west)
	if chunk and chunk.to then
		local way, at = Read(world, chunk.to.north, chunk.to.west, north, west)
		if way then return way, at, Short(chunk) end
	end
	return Read(world, toNorth, toWest, north, west)
end

-- Your position matters: once you're near, a chunk left "working" is ignored. Nothing would ever finish it.
function T.Trailing(world, toNorth, toWest, north, west)
	local chunk = Chunked(world, toNorth, toWest, north, west)
	if chunk and chunk.to then
		local trail = Shown(places[PlaceKey(world, chunk.to.north, chunk.to.west)])
		if trail ~= nil and trail.way == nil and trail.asking ~= nil then return true, chunk.to.name end
		if trail and trail.way then return false end
	elseif chunk and chunk.working then
		return true
	end
	local trail = Shown(places[PlaceKey(world, toNorth, toWest)])
	return trail ~= nil and trail.way == nil and trail.asking ~= nil
end

-- Answers may have changed, so check again for quicker ways and for trails that ended short. If you're on another
-- level now, ask for all of them again.
local onLevel   -- your level at the last "floor" event
Shy:On("SHY_TERRAIN", function(why)
	local moved = false
	if why == "floor" then
		local look = T.Floor()
		-- Going from unknown to known counts too.
		moved = look ~= nil and look ~= onLevel
		onLevel = look
	end
	for _, place in pairs(places) do
		for _, trail in pairs(place) do
			if type(trail) == "table" then
				trail.shortAsked, trail.lookedNorth = nil, nil
				if moved then trail.again, trail.missed = true, nil end
			end
		end
	end
end)

if Shy.Memory then
	Shy.Memory.Cache("Trail: cached trails and chunks", function()
		wipe(places)
		wipe(chunks)
		count, chunkCount = 0, 0
	end, function() return count + chunkCount end)
end

-- Results of T.Jumps by way, false for none. Not the `jumps` counter above.
local jumps = setmetatable({}, { __mode = "k" })
local STEEP = 1.8807   -- yards down per yard along. Steeper than any stair.
function T.Jumps(way)
	local kept = jumps[way]
	if kept ~= nil then return kept or nil end
	local least = T.Tier and T.Tier.FALL_STRAIGHT or 8
	local up, found = way.up, false
	for point = 2, up and way.n or 0 do
		local high, low = up[point - 1], up[point]
		local down = high and low and high - low
		if down and down > least and not (way.drop and way.drop[point]) and not (way.lift and way.lift[point]) then
			local along = math.sqrt((way[point * 3 - 2] - way[point * 3 - 5]) ^ 2 + (way[point * 3 - 1] - way[point * 3 - 4]) ^ 2)
			if down >= along * STEEP then
				found = found or {}
				found[point] = down
			end
		end
	end
	jumps[way] = found
	return found or nil
end
