-- Shy.Way trails: the one way from the player to a place, for every addon that draws it or points along
-- it. The world map, the minimap and an arrow all show the same way; each shows what of it is in sight.
--
-- A trail is asked of the ground once and kept. Walking along it changes only which of its points is
-- next: what is behind is not drawn, and the line runs from the player to that point and on. Where they're
-- going is read from the last few seconds, not this moment. A bend cut across while heading its way is
-- followed: the line leads on from the stretch they're on, never back. It is asked again only when it must be:
--   the player left it. A stretch found floor by floor is where the way goes: ASIDE yards off it, the way
--   from where they stand is the way, round whatever stands between (a straight line back to it ran through
--   walls). Where the floors lead nowhere from there (the answer runs over nodes), the kept one stays: it is
--   the better known. A stretch over nodes alone passes tens of yards from where anyone walks: left STRAY
--   yards off it and heading neither its way nor back to it, or FAR off it. Either, moved further than anyone
--   walks (a hearthstone, a death);
--   the stretch of it found floor by floor (its beginning: stairs, doors, the way round a counter) is
--   nearly walked: the way on is found floor by floor again, from where the player was then, so what lies
--   ahead stays as exact as what lay behind (a trail with no such stretch is kept as it is: asked again
--   every few steps, it would turn under the player's feet);
--   it ends short of the place (on the node the place is in, not on the place's floor) and its end is
--   near: the last yards are found floor by floor;
--   it is rough (nothing was found floor by floor where it was asked, where the floors are known: just off
--   a flight in a city, it ran through walls): asked again at every AGAIN yards until they are found;
--   it leads to another place, or to another level or height of it (another trail, kept beside it);
--   the player is taken to be on another level (picked, or told by a creature near them);
--   what is left of it is well longer than the way from where the player stands now (asked from
--   elsewhere and walked off at a shortcut, found while keeping to roads, a level since gained): looked
--   at every SHORTER_EVERY seconds, from AGAIN yards off where it was asked.
-- Never again within AGAIN yards of walking (ASIDE, off it). While another is worked out the kept one is the answer, whole
-- and unchanged, and the new one takes its place only once it is found. One found while the player follows
-- the kept one goes its way round (SameWay), or is clearly quicker, or the kept one stays. However near the
-- place, the ground is asked: someone right under a tower's top is still a ramp away from it.
--
--   Shy.Way.Trail(world, north, west, toNorth, toWest [, level, up]) -> way, at, short
--        the way from (north, west), where the player stands now, to (toNorth, toWest), as AskWay's
--        (level, up: as AskWay's too), and `at`, the point of it they walk toward (2 or later).
--        nil, "working" while the first is worked out; nil where the ground knows no way (a straight line
--        is the answer then: on the place itself, or ground not known). short: { north, west } where the
--        ground says nobody can walk to the place and the way is to the foot of the way up instead (no
--        straight line then, with a way or without: it would run through whatever seals the place).
--        "working" too while the foot is looked for
--        The way is kept and handed out again to every caller: never write into it.
--   Shy.Way.Trailed(world, toNorth, toWest, north, west) -> way, at   the trail last asked for to that
--        place, nothing asked of the ground (whoever only reads it: an arrow); nil where none is kept. Off
--        it (STRAY yards), it is still the answer while it was asked for from where the player at (north,
--        west) stands: the maps draw it, and an arrow goes where their line does. One nobody asks for any
--        more is none once they are off it
--   Shy.Way.Trailing(world, toNorth, toWest, north, west) -> true while the first trail to that place is still
--        being found and there's no line to show yet, and the stop it leads to first where the place is far from
--        (north, west) (by name). A trail being replaced has its old line, so it's false then. Nothing is asked
--        of the ground
--
--   Far places (further than Shy.Way.REACH yards) are led to a stop at a time: Trail and Trailed give the way
--   to the next stop on the walk there, and `short` is that stop ({ north, west, via = its name, stop })
--   Shy.Way.Along(way, at, north, west) -> at, off   which of a way's points someone walks toward, from
--        the one they walked toward before, and how many yards off the way they are
--   Shy.Way.Jumps(way) -> { [point] = yards } or nil   where a way jumps down off an edge: the stretch that ends
--        at that point comes down that many yards, steeper than any stair (no spell slows it: way.drop's are
--        those). Read off the heights its points tell, so found up close; nil where it has none

local T = Shy.Way

local STRAY = 60             -- yards off a trail over nodes before another is asked for
local ASIDE = 10             -- yards off a stretch found floor by floor before the way from there is asked for
local FINE_LEFT = 40         -- yards of its floor-by-floor beginning still ahead, under which the way on is found again
local SHORT = 4              -- yards: a trail ending further than this from the place ends short of it ...
local SHORT_LEFT = 60        -- ... and is asked again once its end is nearer than this
local NEAR_END = 45          -- yards left on a way already found: not asked again. The place is in sight,
                             -- and asking the ground again every few steps hitches a walk around it.
local AGAIN = 20             -- yards from where a trail was asked for before it is asked again (but for straying)
local AHEAD = 4              -- stretches a player may get on in one look (a way has many short ones where the ground is tight)
local CUT = 2                -- yards nearer the next stretch than this one: the corner between them has been cut
local KEPT = 60              -- places trails are kept to
local FOLLOW = 8             -- yards past what was walked since the last look that a trail is looked along for the stretch walked on
-- Another way round replaces the trail only when it's quicker by both of these. Two ways about as quick
-- traded places as you walked, and the line turned east, then west, then east. The estimates drift up to
-- 6 seconds apart even on the trail, so the seconds bar sits above that.
local SWITCH = 1.2           -- times as quick
local SHORTER_BY = 7         -- seconds quicker
local JOIN = 150             -- yards a way found again may run before it meets the kept one ...
local AGREE = 100            -- ... and then strays from it at the most, and is still the same way round
local HOLD = 150             -- yards walked after keeping the old way before its next stretch is asked again
local REJOIN_OFF = 20        -- yards off the stretch walked toward before one further on is looked for
local REJOIN_AHEAD = 500     -- yards along the trail that is looked along
local SHORTER_EVERY = 1      -- seconds between two looks for a shorter way
local READ = 20              -- yards from where a trail was last asked for that it still stands for whoever reads it
local places, count = {}, 0  -- by place: { [level and height] = trail, last = the trail asked for last }

-- Yards from a place to the stretch of a way that ends at its point `to`, and how far along that
-- stretch the place is (0 at its start, 1 at its end; under or over when before or past it).
local function Stretch(way, to, north, west)
	local an, aw = way[to * 3 - 5], way[to * 3 - 4]
	local dn, dw = way[to * 3 - 2] - an, way[to * 3 - 1] - aw
	local whole = dn * dn + dw * dw
	local share = whole > 0 and ((north - an) * dn + (west - aw) * dw) / whole or 1
	local held = math.max(0, math.min(1, share))
	return math.sqrt((north - an - dn * held) ^ 2 + (west - aw - dw * held) ^ 2), share
end

-- A way is walked from one end to the other: someone is on to the next stretch once past the end of this
-- one, or plainly on the next (a corner cut). Never by being near some later stretch, and never back to an
-- earlier one: a way that doubles back or winds up a tower passes over itself, and a place has no height
-- to tell its turns apart.
function T.Along(way, at, north, west)
	at = math.max(2, math.min(at, way.n))
	local off, share = Stretch(way, at, north, west)
	for _ = 1, AHEAD do
		if at >= way.n then break end
		local nextOff, nextShare = Stretch(way, at + 1, north, west)
		if not (share >= 1 or (nextShare > 0 and nextOff + CUT < off)) then break end
		at, off, share = at + 1, nextOff, nextShare
	end
	return at, off
end

-- Yards from a place at height `up` to the stretch of a way that ends at its point `to`: as Stretch, the
-- height along the stretch counted where its ends' heights are known.
local function Near(way, to, north, west, up)
	local off, share = Stretch(way, to, north, west)
	local ups = way.up
	local a, b = ups and ups[to - 1], ups and ups[to]
	if not (a or b) then return off end
	local held = math.max(0, math.min(1, share))
	local height = (a and b) and (a + (b - a) * held) or a or b
	return math.sqrt(off * off + (up - height) ^ 2)
end

-- Which of a kept trail's points the player at (north, west) walks toward, and how far off it they are: as
-- T.Along, and where the height of the floor they are on is known (Shy.Way.Up), on to the stretch nearest
-- them counting height among those no further along than they walked since the last look. A stair that
-- winds up a tower passes over itself: on the map its turns are one, in height they are yards apart, so
-- someone who climbed a turn between two looks is on the turn they climbed to, not led back down to the one
-- under it.
local function Follow(trail, world, north, west)
	local way = trail.way
	local at, off = T.Along(way, trail.at, north, west)
	local up = T.Up(world)
	local wasN, wasW, wasUp = trail.seenN, trail.seenW, trail.seenUp
	trail.seenN, trail.seenW, trail.seenUp = north, west, up
	if not (up and wasUp) then return at, off, up end
	-- (How far they came, the height climbed counted; a stair's turns are longer than the line across them,
	-- by half again at the most, so twice that is looked along.)
	local moved = math.sqrt((north - wasN) ^ 2 + (west - wasW) ^ 2 + (up - wasUp) ^ 2)
	local best, nearest = at, Near(way, at, north, west, up)
	for to = at + 1, way.n do
		if trail.yards[to - 1] - trail.yards[at - 1] > 2 * moved + FOLLOW then break end
		local yards = Near(way, to, north, west, up)
		if yards + CUT < nearest then best, nearest = to, yards end
	end
	if best == at then return at, off, up end
	-- (On from it as Along goes on: at the end of the stretch found, toward the next point.)
	local on, onOff = T.Along(way, best, north, west)
	return on, onOff, up
end

-- Where you're going, read from the last few seconds and not this moment. A step aside to fight or loot
-- isn't leaving the trail. A bend cut across while you keep heading its way is following it.
local INTENT = 8             -- seconds of walking that say where you're going
local TRACK_EVERY = 0.5      -- seconds between two places kept
local MOVED = 15             -- yards walked in that time: less is standing about
local RUN_MOST = 30          -- yards a second no one walks or rides
local ALONG = 0.3            -- your heading's share along the trail (or back to it) that is following it
local LOOK_ALONG = 60        -- yards of the trail ahead whose run your heading is held against
local FAR = 200              -- yards off a trail that are leaving it, whatever your heading
local seenAt, seenN, seenW, seenIn = {}, {}, {}, nil
local jumps = 0              -- times you were moved further than anyone walks (a hearthstone, a death)

local function Forget()
	wipe(seenAt)
	wipe(seenN)
	wipe(seenW)
end

-- Kept as you go: where you were over the last INTENT seconds, every TRACK_EVERY.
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

-- Your heading over the last few seconds, a unit vector; nil while you stand about.
local function Heading()
	local n = #seenAt
	if n < 2 then return nil end
	local dn, dw = seenN[n] - seenN[1], seenW[n] - seenW[1]
	local moved = math.sqrt(dn * dn + dw * dw)
	if moved < MOVED then return nil end
	return dn / moved, dw / moved
end

-- Which way a trail runs over the LOOK_ALONG yards on from its point `at - 1`: a unit vector, or nil.
local function Runs(trail, at)
	local way, yards = trail.way, trail.yards
	local to = at
	while to < way.n and yards[to] - yards[at - 1] < LOOK_ALONG do to = to + 1 end
	local dn, dw = way[to * 3 - 2] - way[at * 3 - 5], way[to * 3 - 1] - way[at * 3 - 4]
	local d = math.sqrt(dn * dn + dw * dw)
	if d == 0 then return nil end
	return dn / d, dw / d
end

-- Whether you're heading the way a trail runs from `at`.
local function Heads(trail, at, hn, hw)
	local rn, rw = Runs(trail, at)
	return rn ~= nil and hn * rn + hw * rw >= ALONG
end

-- Whether you've left a kept trail you're `off` yards from: far off it, moved off it at once, or heading
-- neither its way nor back to it for the last few seconds. Standing about is not leaving.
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

-- A bend cut across. Well off the stretch walked toward, plainly nearer one further on, and heading that
-- one's way: you're on it. You followed the trail. It leads on from there, never back to the bend, and
-- nothing is asked again. (Only looked for well off it: a stair's turns pass over each other a few yards apart.)
local function Rejoin(trail, at, off, north, west, up)
	if off <= REJOIN_OFF then return at, off end
	local hn, hw = Heading()
	if not hn then return at, off end
	local way, yards = trail.way, trail.yards
	local best, nearest = at, up and Near(way, at, north, west, up) or off
	for to = at + 1, way.n do
		if yards[to - 1] - yards[at] > REJOIN_AHEAD then break end
		local d = up and Near(way, to, north, west, up) or Stretch(way, to, north, west)
		if d <= STRAY and d + CUT < nearest and Heads(trail, to, hn, hw) then best, nearest = to, d end
	end
	if best == at then return at, off end
	return T.Along(way, best, north, west)
end

-- A trail found: kept with the yards along it to each point; how much of its beginning was found floor by
-- floor (fine: its last point; "none", or "all" for a way found so all through); and how far its end is
-- from the place.
local function Keep(trail, way, north, west, toNorth, toWest)
	-- (The yards are written over in the trail's own list: it is asked again every few yards.)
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
	trail.lookedNorth = nil   -- (another way: looked at for a shorter one afresh, Longer)
	trail.held, trail.jumps = nil, jumps
end

-- Yards along the trail from someone at (north, west) walking toward `at` to its point `to`.
local function Left(trail, at, north, west, to)
	if at > to then return 0 end
	local way = trail.way
	return trail.yards[to] - trail.yards[at] + math.sqrt((way[at * 3 - 2] - north) ^ 2 + (way[at * 3 - 1] - west) ^ 2)
end

-- Whether a way found again, kept from (north, west) on, is HOLD yards off yet.
local function Holding(trail, north, west)
	local held = trail.held
	return held ~= nil and (north - held.north) ^ 2 + (west - held.west) ^ 2 < HOLD * HOLD
end

-- Store the active asking state directly on the trail to avoid an extra table per trail.
local function Asked(trail, north, west, at, fresh, aside)
	trail.askN, trail.askW, trail.askAt, trail.askFresh, trail.askAside = north, west, at, fresh, aside
	return true
end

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

-- Whether a way's stretch that ends at its point `at` was found floor by floor: all of a way found so
-- (way.close), or that point (way.fine).
local function Exact(way, at)
	return way.close or (way.fine and way.fine[at]) or false
end

-- Whether a kept trail, walked to `at`, is to be asked again: "stray" when you've left it, "aside" a step off
-- it, true for more of it to be found floor by floor. Aside: ASIDE yards off a stretch found floor by floor,
-- once that far from where it was asked (one that begins off where you stand is not asked again at every
-- look). Stray: STRAY yards off any and Gone. STRAY yards off one over nodes but still heading its way, it
-- stays as it is.
local function Stale(trail, at, off, north, west)
	local walked = (north - trail.north) ^ 2 + (west - trail.west) ^ 2
	if off > ASIDE and Exact(trail.way, at) then
		if walked < ASIDE * ASIDE then return false end
		return off > STRAY and Gone(trail, at, off, north, west) and "stray" or "aside"
	end
	if off > STRAY then return Gone(trail, at, off, north, west) and "stray" end
	if walked < AGAIN * AGAIN then return false end
	if Holding(trail, north, west) then return false end
	-- (Rough: nothing was found floor by floor where it was asked, and it runs through walls. From a little
	-- further on the floors may well be found: asked again at every AGAIN yards until they are.)
	if trail.rough then return true end
	local left = Left(trail, at, north, west, trail.way.n)
	-- (But for one ending short of the place: its last yards are asked for once. A place the ground can't
	-- reach exactly ends short every time, and asking at every few steps moved the line under the player.)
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

-- Seconds left of a kept trail from someone at (north, west) walking toward `at`, or nil where it has none.
local function SecondsLeft(trail, at, north, west)
	local way = trail.way
	if not (way.seconds and way.yards and way.yards > 0) then return nil end
	return way.seconds * Left(trail, at, north, west, way.n) / way.yards
end

-- Whether `seconds` is clearly quicker than `left` (SWITCH, SHORTER_BY).
local function Quicker(seconds, left)
	return left > seconds * SWITCH and left - seconds > SHORTER_BY
end

-- Whether a kept trail, walked to `at`, takes well longer than the way from where the player stands now
-- (Quicker): asked of the ground's kept search, no oftener than SHORTER_EVERY seconds, and never within
-- AGAIN yards of where the trail was asked (it is the way from there).
local function Longer(trail, at, world, north, west, toNorth, toWest, level, up)
	local way = trail.way
	if not (way.seconds and way.yards and way.yards > 0) then return false end
	if (north - trail.north) ^ 2 + (west - trail.west) ^ 2 < AGAIN * AGAIN then return false end
	if Holding(trail, north, west) then return false end
	local now = GetTime()
	if trail.lookedAt and now - trail.lookedAt < SHORTER_EVERY then return false end
	-- (Looked at from this very spot, and answered: standing still, neither what is left of the trail nor the
	-- way from here changes until the ground has news, SHY_TERRAIN below. It was asked every second.)
	if trail.lookedNorth == north and trail.lookedWest == west then return false end
	trail.lookedAt = now
	local left = SecondsLeft(trail, at, north, west)
	-- (Still "working", or no way known from here: not quicker, and asked again next time.)
	local seconds = T.Ask(world, north, west, toNorth, toWest, level, up)
	if seconds ~= nil then trail.lookedNorth, trail.lookedWest = north, west else trail.lookedNorth = nil end
	return seconds ~= nil and Quicker(seconds, left)
end

-- Whether a way found again goes the kept trail's way round: it meets what is left of it within JOIN yards
-- and keeps within AGREE yards of it from there. Looked along every SAMPLE yards of it, against the kept
-- trail's stretches from the one it was asked on, only ever onward.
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
			-- (The nearest stretch of the kept trail from k on, no further along than the found way has gone.)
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

-- A place's key: its world and where it is to a tenth of a yard, as one number. The same places are read every
-- frame, so the key costs nothing to make. (A world's yards run under 2^18 tenths either way.)
local KEY = { span = 2 ^ 19, half = 2 ^ 18 }
local function PlaceKey(world, north, west)
	return (world * KEY.span + math.floor(north * 10 + 0.5) + KEY.half) * KEY.span + math.floor(west * 10 + 0.5) + KEY.half
end

-- Numeric key for a trail's (roads, level, up) variant so Lead allocates no string.
local ROAD_IDX = { high = 1, auto = 2, always = 3 }

-- The answer to a trail's asking, taken (below).
local Took

-- Where the player was last seen in a world; else where the asking began.
local function Latest(world, trail)
	local n = #seenAt
	if seenIn == world and n > 0 then return seenN[n], seenW[n] end
	return trail.askN, trail.askW
end

-- What the ground calls once a trail's asking is answered, or Tier.WAIT seconds on, whether anyone asks for the
-- trail again or not. Whoever only reads a trail (an arrow while you stand still) asks nothing: the asking
-- stayed open, and the trail said it was still being found, for good. Answered, the trail takes it; not
-- answered by then, it gives up for now, as where no way was found. Either way, news for whoever reads it.
-- (One function a trail: the ground keeps one wait for it.)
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
				-- (A rough way kept meanwhile: asked for again at once, so the way found later still takes its place
				-- for someone standing still.)
				trail.again = true
			end
		else
			local north, west = Latest(trail.world, trail)
			Took(trail, found, state, north, west, trail.toNorth, trail.toWest)
			-- (No way, to a place nobody can walk to: its foot is looked for now, and the way there asked, not at the
			-- next look. The line to the foot shows that much sooner.)
			if trail.footing then T.Trail(trail.world, north, west, trail.toNorth, trail.toWest, trail.level, trail.up) end
		end
		T.Tier.Settled(trail.world)
	end
	trail.told = done
	return done
end

-- The trail to one place (T.Trail, below). Leaves the trail's record in `led`.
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
	-- Separate trail entry per road mode, level, and height without string allocation.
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
	-- Another kind asked for now (the paths changed, another level picked): until its own way is found, the way
	-- last shown there stands in for it (trail.stand), so every map and arrow keeps one line and swaps together.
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
			local stale = trail.again or Stale(trail, at, off, north, west)
			if stale or Longer(trail, at, world, north, west, toNorth, toWest, level, up) then
				-- (fresh: you left it or are on another level, and the way from here is the way. Otherwise the
				-- way round kept stays unless the one found is clearly quicker. aside: only a step off it.)
				local again = trail.again
				trail.asking = Asked(trail, north, west, at, (again or stale == "stray" or stale == "aside") or nil,
					(stale == "aside" and not again) or nil)
				trail.again = nil
			end
		end
		if not trail.asking then return way, at end
	elseif not trail.asking then
		-- (Where none was found, not asked again until the player has walked a little.)
		local missed = trail.missed
		if missed and (north - missed.north) ^ 2 + (west - missed.west) ^ 2 < AGAIN * AGAIN then return nil end
		trail.asking = Asked(trail, north, west)
	end
	-- Asked from where the asking began, however the player moves meanwhile: the search up close goes on
	-- where it was rather than being begun again every step.
	local found, state = T.AskWay(world, trail.askN, trail.askW, toNorth, toWest, nil, level, true, up, Told(trail))
	if state == "working" then
		if way then return way, trail.at end
		local stand = trail.stand
		if stand and stand.way then
			stand.at = T.Along(stand.way, stand.at or 2, north, west)
			return stand.way, stand.at
		end
		-- No line yet, and the ground hands over the way over nodes while its beginning is found floor by floor
		-- (a long way led along takes many seconds so): kept meanwhile as a rough one, so a line shows at once.
		-- The way found takes its place, whatever it is (fresh: Took).
		if found and found.n >= 2 then
			Keep(trail, found, trail.askN, trail.askW, toNorth, toWest)
			trail.rough, trail.missed, trail.askFresh = true, nil, true
			trail.at = T.Along(found, 2, north, west)
			return found, trail.at
		end
		return nil, "working"
	end
	return Took(trail, found, state, north, west, toNorth, toWest)
end

-- What a trail's asking was answered with, taken: the way, kept or new, and its point walked toward; nil where
-- none is known.
function Took(trail, found, state, north, west, toNorth, toWest)
	local way = trail.way
	trail.asking, trail.stand = nil, nil
	-- A way of one point found up close: you're there. No line to draw, and nothing sealed to look for a foot of.
	if found and found.n < 2 and found.close then
		trail.way, trail.missed, trail.foot, trail.footing = nil, nil, nil, nil
		return nil
	end
	-- (A way of one point otherwise is no way: both its ends in one node of ground, and nothing found up close.)
	if found and found.n >= 2 then
		-- Asked for a step off a way found floor by floor, and the floors lead nowhere from there: the answer
		-- runs over nodes, through whatever stands between. The kept one stays, asked again ASIDE yards on.
		if way and trail.askAside and (state == "rough" or not Exact(found, 2) or (way.close and not found.close)) then
			trail.north, trail.west = trail.askN, trail.askW
			return way, trail.at
		end
		-- Another way round that is no quicker, while you follow the kept one: it stays, and its next stretch
		-- is asked for HOLD yards on.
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
		trail.at = T.Along(found, 2, north, west)
		return found, trail.at
	end
	-- None found: the one kept stays while the player is on it (asked again only after more walking); else none.
	if way and select(2, T.Along(way, trail.at, north, west)) <= STRAY then
		trail.north, trail.west = north, west
		return way, trail.at
	end
	trail.way, trail.missed = nil, Spot(trail, "miss", north, west)
	-- (A place the ground says nobody can walk to: the foot of the way up is looked for, from here. T.Trail.)
	trail.footing = true
	return nil
end

-- To a place nobody can walk to, the way is to the foot of the way up (Tier.Foot), and `short` says so (the
-- place it stops at): never a line through whatever lies between. The foot is looked for where no way was
-- found, a little a frame, and again only when none is found again; the one known stays meanwhile. At the
-- foot itself there is no way left, and `short` still says the place is sealed.
-- A ledge may stand on a ledge: where the foot can't be walked to either, its own foot, FEET deep at the most.
local FEET = 3
-- The foot of a trail that found no way; nil, "working" while it is looked for and none is known yet.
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

-- Far on foot: a place further than REACH yards (straight) is led to in chunks, a stop at a time. The walk there
-- from stop to stop (Shy.Way.Journey on foot alone, the shipped walks between the stops) names the next stop on
-- the way; the trail leads to it, a walk the ground finds quickly, and from there to the next. A chunk's trail
-- ends short of the place (`short` is the stop, with .via its name): nothing is drawn on through whatever lies
-- between. Kept while that stop is ahead; within ARRIVE yards of it, the next is named.
local ON_FOOT = { flight = false, boat = false, zeppelin = false, airboat = false, tram = false, portal = false }
local ARRIVE = 40
local HOLDS = 5                    -- seconds a walk found with no stop between holds, before it is asked again
local chunks, chunkCount = {}, 0   -- by the place's key: { to = the stop led to now, working = true while it is named,
                                   -- asked = when the walk was last found }
local NONE_VIA = {}
local ChunkTold   -- (below)

-- The next stop of a far place's walk from (north, west), or nil (near enough to lead to whole, or no stop between).
local function Chunk(world, north, west, toNorth, toWest, level, up)
	if not (T.Journey and T.REACH) or (north - toNorth) ^ 2 + (west - toWest) ^ 2 <= T.REACH * T.REACH then return nil end
	local key = PlaceKey(world, toNorth, toWest)
	local chunk = chunks[key]
	if chunk and chunk.to and not chunk.stale and (north - chunk.to.north) ^ 2 + (west - chunk.to.west) ^ 2 > ARRIVE * ARRIVE then
		return chunk
	end
	-- (No stop between, found lately: the walk isn't asked again each frame. That made its places every call.)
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
	-- (Told when the walk is known, the chunk asks again by itself: whoever only reads it never would.)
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
		-- (The stop led to before stays meanwhile, if there was one. Still not named Tier.WAIT seconds on: given
		-- up for now, as a walk with no stop between, and the place is led to whole.)
		if not chunk.working then chunk.since = GetTime() end
		if GetTime() - chunk.since <= T.Tier.WAIT then
			chunk.working = true
			return chunk
		end
	end
	chunk.working, chunk.stale, chunk.to, chunk.asked = nil, nil, nil, GetTime()
	-- The first stop on the way that is still ARRIVE yards off: the walk's own stops, each leg's and the ends between.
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

-- A chunk's walk known (or given up on): asked again by itself, and news for whoever only reads it.
function ChunkTold(chunk)
	if not chunk.working or chunk.telling then return end
	chunk.telling = true
	local ok, err = pcall(Chunk, chunk.world, chunk.north, chunk.west, chunk.toNorth, chunk.toWest, chunk.level, chunk.up)
	chunk.telling = nil
	if not ok then geterrorhandler()(err) end
	if not chunk.working then T.Tier.Settled(chunk.world) end
end

-- The chunk a far place is led to by now from (north, west), read only: nil where it is near or none is kept.
local function Chunked(world, toNorth, toWest, north, west)
	if not T.REACH or (north and (north - toNorth) ^ 2 + (west - toWest) ^ 2 <= T.REACH * T.REACH) then return nil end
	return chunks[PlaceKey(world, toNorth, toWest)]
end

-- A chunk's `short`: where its trail ends, and the stop's name. (One table a stop, not one a look.)
local function Short(chunk)
	local stop = chunk.to
	local short = chunk.short
	if not short or short.stop ~= stop then
		short = { north = stop.north, west = stop.west, via = stop.name, stop = stop }
		chunk.short = short
	end
	return short
end

-- (What the ground can walk changed: each far place's next stop is named again.)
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
		-- (No way to the stop: the place is led to as one.)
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

-- The trail a place shows now: the one asked for last, or the way standing in for it while its own is found.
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
	local at, off = T.Along(way, trail.at, north, west)
	if off > STRAY then
		-- (Asked for from here: whoever asked was given it, left or not, and draws it. Lead kept where.)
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

-- Read every frame while the head speaks, so it only looks at what's kept.
-- A far place's: while its next stop is named, or the trail to that stop found. The stop's name is said then too.
-- (Only while it is still far from (north, west), as Trailed reads it. Off the tram beside it, the chunk asked for
-- from the other city stood "working" and the head spun on: nobody asks a near place's chunk again.)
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

-- Ways came to be known (SHY_TERRAIN): a trail that ended short of its place may reach it now, and is
-- asked for its last yards once more.
-- You're taken to be on another level now (you picked one, or a creature said): every trail began on the old
-- one, so each is asked again from where you stand. Its old line stays until the new one is found.
local onLevel   -- the level you were on when the trails were asked (Shy.Way.Floor)
Shy:On("SHY_TERRAIN", function(why)
	local moved = false
	if why == "floor" then
		local look = T.Floor()
		-- (From not known to known counts: a pick at "Which floor?" moves you as much as a change of mind.)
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

-- Jumps down off an edge: the stretch between two points that tell their heights coming down more than the
-- ground counts as a fall (Tier.FALL_STRAIGHT), steeper than any stair (1.88 yards down a yard along). A
-- slowed fall (way.drop) and a lift's ride (way.lift) are not. Worked out once a way: ways are kept.
local jumps = setmetatable({}, { __mode = "k" })
local STEEP = 1.8807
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
