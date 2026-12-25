-- Escort quests: how long they take and which way the NPC walks (Data\ByHand.lua's `escort`, D.Escort).
-- An escort starts as soon as you accept it, so the card and maps show both before that.
--
-- The path is the first of these that exists:
--   1. the NPC's scripted path (Data\EscortWays.lua)
--   2. a recorded one: yours, another player's, or one in Data\Escorts.lua
--   3. a straight line from the NPC to where the escort ends
-- The time comes from a record. Without one, it's estimated from the length of the path.
--
-- Records are saved for the account (T.db.escorts.runs) and shared with your group and guild. You send yours
-- when you finish an escort. For an upcoming escort with no record, it asks once a session. Whoever has one
-- answers after a short random wait, unless someone else did first. The addon messages, separated by tabs:
--
--   E1  quest  tenths of a second  runs  map  path     a record
--   E?  quest                                          who has a record?
--
-- In the message, each path point is four characters: x then y (0-9999, halved) in two base-71 digits (PACK).

local ADDON, ns = ...
local T = ns.T
local D, L, W, R = ns.Data, ns.Log, ns.World, ns.Route

local Escort = {}
ns.Escort = Escort

local UNITS = 10000
local WALK = 2.5             -- yards a second, the NPC's walking speed
local WINDING = 1.25         -- how much longer the real path is than a straight line
local FIGHTS = 1.4           -- time taken / time walking, until you've timed one yourself
local NEAR = 150             -- yards. Accept it farther from the NPC than this and the run isn't recorded
local STEP = 12              -- yards between recorded points
local MOST = 40              -- most points in a saved path
local FINE = 6               -- yards a saved path may differ from the recorded one. Doubled until it fits MOST
local SHORTEST, LONGEST = 15, 3600   -- seconds. Times outside these aren't saved
local RUNS = 5               -- most runs a saved time is averaged over
local LOST = 10              -- seconds for an accepted quest to reach the log
local ASK_GAP = 5            -- seconds between questions sent
local ASKS = 20              -- most questions sent in a session
local ANSWER_WAIT = 4        -- an answer waits 1 second plus a random part of this
local TOLD_RECENTLY = 60     -- seconds before the same record is sent to a channel again
local BEND = 6               -- yards, the longest piece of a smoothed path
local SEEK = 60              -- how many points ahead to look for your place on the path
local STRAYED = 40           -- yards off the path before the whole rest of it is searched
-- The elites Perilous counts: within `reach` yards of the path and at most `over` levels above the quest, which
-- leaves out town guards. `rank` is elite and boss. Rare elites are seldom up.
local ELITES = { reach = 60, over = 5, rank = { [1] = true, [3] = true } }
local NONE = {}

local PACK = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+"
local BASE = #PACK
local DIGIT = {}
for i = 1, BASE do DIGIT[PACK:byte(i)] = i - 1 end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

local function Pack(points)
	local out = {}
	for i, value in ipairs(points) do
		local half = math.floor(math.max(0, math.min(UNITS - 1, value)) / 2)
		out[i] = PACK:sub(math.floor(half / BASE) + 1, math.floor(half / BASE) + 1) .. PACK:sub(half % BASE + 1, half % BASE + 1)
	end
	return table.concat(out)
end

-- nil if `text` isn't a valid path.
local function Unpack(text)
	if type(text) ~= "string" or #text < 8 or #text % 4 ~= 0 or #text > MOST * 4 then return nil end
	local points = {}
	for at = 1, #text, 2 do
		local high, low = DIGIT[text:byte(at)], DIGIT[text:byte(at + 1)]
		if not high or not low then return nil end
		points[#points + 1] = (high * BASE + low) * 2
	end
	return points
end

-- Returns the escorted NPC's map, x, y and name. Nothing if it's in a dungeon.
local function Start(id)
	local quest = D.Quest(id)
	for _, token in ipairs(quest and quest.starts or {}) do
		local npc = token.kind == "n" and D.Npc(token.id)
		local place = npc and npc.places[1]
		if place and place.points[1] and not place.dungeon then return place.map, place.points[1], place.points[2], npc.name end
	end
end

-- Returns the map, x and y where the escort ends. `map` is optional and limits it to that map.
local function End(id, map)
	local quest = D.Quest(id)
	for _, place in ipairs(quest and quest.trigger or {}) do
		if place.points[1] and (not map or place.map == map) then return place.map, place.points[1], place.points[2] end
	end
end

-- Straight-line yards from start to end, or nil if either is unknown.
local function Yards(id)
	local map, x, y = Start(id)
	local endMap, endX, endY = End(id, map)
	if not map or not endMap then return nil end
	local continent, north, west = W.ToWorld(map, x, y)
	local endContinent, endNorth, endWest = W.ToWorld(endMap, endX, endY)
	if not continent or continent ~= endContinent then return nil end
	return W.Between(north, west, endNorth, endWest)
end

-- Caches by quest ID. false means there is none.
local shipped = {}           -- records from Data\Escorts.lua
local walkers = {}           -- Escort.Walker's tables
local journeys = {}          -- smoothed paths (Journey)
local trip                   -- the active escort's path on the maps (Shy.Maps.Trip)
local stamp = 0              -- goes up when records or paths change

-- The NPC's scripted path, or nil: { continent, flat = { north, west, ... }, yards, wait = seconds it stops for }.
-- The data is text, "wait continent north west north west ...", in yards.
local scripted, scriptedFrom = {}, nil
local function Scripted(id)
	if ns.data.escortWays ~= scriptedFrom then
		scriptedFrom = ns.data.escortWays
		wipe(scripted)
		wipe(walkers)
		wipe(journeys)
		stamp = stamp + 1
	end
	local way = scripted[id]
	if way == nil then
		way = false
		local text = ns.data.escortWays and ns.data.escortWays[id]
		local wait, continent, numbers = (text or ""):match("^(%d+) (%d+) (.+)$")
		if numbers then
			local flat = {}
			for value in numbers:gmatch("%-?%d+") do flat[#flat + 1] = tonumber(value) end
			if #flat >= 4 and #flat % 2 == 0 then
				local yards = 0
				for i = 3, #flat - 1, 2 do yards = yards + W.Between(flat[i - 2], flat[i - 1], flat[i], flat[i + 1]) end
				way = { continent = tonumber(continent), flat = flat, yards = yards, wait = tonumber(wait) }
			end
		end
		scripted[id] = way
	end
	return way or nil
end

-- Seconds of walking without any fights, or nil if unknown.
local function Reckoned(id)
	local way = Scripted(id)
	if way then return way.yards / WALK + way.wait end
	local yards = Yards(id)
	return yards and yards * WINDING / WALK or nil
end

local function Runs()
	local db = T.db and T.db.escorts
	return db and db.runs
end

local function Shipped(id)
	local record = shipped[id]
	if record == nil then
		local text = ns.data.escorts and ns.data.escorts[id]
		local tenths, runs, map, way = (text or ""):match("^(%d+) (%d+) (%d+) ?(%S*)$")
		record = tenths and { s = tonumber(tenths) / 10, n = tonumber(runs), m = tonumber(map), p = way ~= "" and way or nil } or false
		if record and not (record.p and Unpack(record.p)) then record.m, record.p = nil, nil end
		shipped[id] = record
	end
	return record or nil
end

-- A quest's record: { s = seconds, n = runs, m = map, p = packed path, mine = timed on this account }.
-- `m` and `p` are nil without a path.
function Escort.Record(id)
	local runs = Runs()
	return runs and runs[id] or Shipped(id)
end

local function Changed()
	stamp = stamp + 1
	wipe(walkers)
	wipe(journeys)
	if trip then trip:Update() end
	ns.Refresh()
end

-- How much longer your timed escorts took than their walking time alone.
local function Pace()
	local db = T.db.escorts
	if not db or db.reckoned <= 0 then return FIGHTS end
	return math.min(3, math.max(0.6, db.timed / db.reckoned))
end

-- Returns seconds, timed (false for an estimate), or nil if unknown.
function Escort.Seconds(id)
	local record = Escort.Record(id)
	if record then return record.s, true end
	local walking = Reckoned(id)
	if walking then return walking * Pace(), false end
end

function Escort.Says(id)
	local seconds, timed = Escort.Seconds(id)
	if not seconds then return "Escort" end
	if timed then return "Escort: " .. Clock(seconds) end
	return ("Escort: about %d min"):format(math.max(1, math.floor(seconds / 60 + 0.5)))
end

-- Returns the path as places (Data.lua), and whether it's real. false is a straight-line guess.
function Escort.Path(id)
	local way = Scripted(id)
	local map, x, y = Start(id)
	if way and map then
		local points = {}
		for i = 1, #way.flat - 1, 2 do
			local px, py = Shy.Maps.ToMap(map, way.continent, way.flat[i], way.flat[i + 1])
			if px then
				points[#points + 1] = math.floor(px * UNITS + 0.5)
				points[#points + 1] = math.floor(py * UNITS + 0.5)
			end
		end
		if #points >= 4 then return { { map = map, points = points } }, true end
	end
	local record = Escort.Record(id)
	local points = record and record.p and record.m and Unpack(record.p)
	if points then return { { map = record.m, points = points } }, true end
	local endMap, endX, endY = End(id, map)
	if map and endMap then return { { map = map, points = { x, y, endX, endY } } }, false end
end

-- The highest elite on the path that's your level or above, or nil. The route and guides skip such an escort until
-- you outlevel it. One already in your log stays.
local perils = { level = nil, stamp = nil }
function Escort.Perilous(id)
	if not D.Escort(id) or not ns.Safety then return nil end
	local level = L.Level()
	if perils.level ~= level or perils.stamp ~= stamp then
		perils = { level = level, stamp = stamp }
	end
	local known = perils[id]
	if known == nil then
		known = false
		-- A straight line can cross elites the real path avoids. For a guess, check only around the NPC.
		local way, walked = Escort.Path(id)
		local quest = D.Quest(id)
		if not walked then
			local map, x, y = Start(id)
			way = map and { { map = map, points = { x, y } } }
		end
		local most = quest and quest.level + ELITES.over or 0
		for _, npc in ipairs(way and ns.Safety.Along(way, ELITES.reach, function(npc)
			return ELITES.rank[npc.rank] == true and npc.maxLevel >= level and npc.maxLevel <= most
		end) or NONE) do
			if not known or npc.maxLevel > known.maxLevel then known = npc end
		end
		perils[id] = known
	end
	return known or nil
end

-- The path as a smoothed line (Shy.Maps.Smooth) with a `continent`, or nil.
local function Journey(id)
	local line = journeys[id]
	if line == nil then
		line = false
		local flat, continent = {}, nil
		local way = Scripted(id)
		if way then
			flat, continent = way.flat, way.continent
		else
			for _, stretch in ipairs(Escort.Path(id) or {}) do
				for i = 1, #stretch.points - 1, 2 do
					local c, north, west = W.ToWorld(stretch.map, stretch.points[i], stretch.points[i + 1])
					if c and (not continent or c == continent) then
						continent = c
						flat[#flat + 1] = north
						flat[#flat + 1] = west
					end
				end
			end
		end
		local smooth = continent and Shy.Maps.Smooth(flat, BEND)
		if smooth then
			smooth.continent = continent
			line = smooth
		end
		journeys[id] = line
	end
	return line or nil
end

-- The path for Pins.lua to draw, or nil. nil for the active escort too, because `trip` draws that one.
-- Returns the same table until the records change.
function Escort.Walker(id)
	if not D.Escort(id) then return nil end
	if trip and Escort.Walking() == id then return nil end
	local walker = walkers[id]
	if walker == nil then
		local path = Escort.Path(id)
		walker = path and { walk = true, path = path, escort = id } or false
		walkers[id] = walker
	end
	return walker or nil
end

-- Saves a run. `way` is packed or nil. `mine`: you timed it, so it's averaged with your earlier runs, and the first
-- run of each quest counts toward Pace. Another player's record never replaces yours, or one with more runs.
-- Returns whether anything changed.
local function Keep(id, seconds, runs, map, way, mine)
	local db = T.db.escorts
	local record = db.runs[id]
	if mine then
		local walking = Reckoned(id)
		if walking and not (record and record.mine) then
			db.timed, db.reckoned = db.timed + seconds, db.reckoned + walking
		end
		if record and record.mine then
			local before = math.min(record.n, RUNS - 1)
			record.s, record.n = (record.s * before + seconds) / (before + 1), before + 1
		else
			record = { s = seconds, n = 1, mine = true, m = record and record.m, p = record and record.p }
			db.runs[id] = record
		end
		if way then record.m, record.p = map, way end
	else
		local had = record or Shipped(id)
		if had and (had.mine or runs < had.n) then
			-- Still take its path if there's none yet.
			if not way or had.p or not record then return false end
			record.m, record.p = map, way
		else
			db.runs[id] = { s = seconds, n = math.min(runs, RUNS), m = way and map or (had and had.m), p = way or (had and had.p) }
			record = db.runs[id]
		end
	end
	record.s = math.floor(record.s * 10 + 0.5) / 10
	Changed()
	return true
end

local asked, asking, asks = {}, {}, 0    -- quests asked about this session, the queue, how many were sent
local lastAsk = 0
local answers = {}           -- quest -> { at, channel }, answers waiting to be sent
local told = {}              -- "quest channel" -> when anyone last sent its record there

local function Sharing()
	return T.db.party.share ~= false and not C_ChatInfo.InChatMessagingLockdown()
end

local function Channels()
	local out = {}
	if IsInRaid() then out[1] = "RAID" elseif IsInGroup() then out[1] = "PARTY" end
	if IsInGuild() then out[#out + 1] = "GUILD" end
	return out
end

local function Tell(id, channel)
	local record = Escort.Record(id)
	if not record or not Sharing() then return end
	local text = ("E1\t%d\t%d\t%d\t%d\t%s"):format(id, math.floor(record.s * 10 + 0.5), record.n, record.p and record.m or 0, record.p or "")
	for _, each in ipairs(channel and { channel } or Channels()) do
		T:SendComm(text, each)
		told[id .. " " .. each] = GetTime()
	end
end

-- Asks other players for a record, once a session, if the time or the path is missing.
function Escort.Want(id)
	if asked[id] or not D.Escort(id) then return end
	local record = Escort.Record(id)
	if record and (record.p or Scripted(id)) then return end
	asked[id] = true
	asking[#asking + 1] = id
end

-- Sends the answers that are due, and at most one question.
local function Send()
	local now = GetTime()
	for id, answer in pairs(answers) do
		if now >= answer.at then
			answers[id] = nil
			Tell(id, answer.channel)
		end
	end
	if asking[1] and now - lastAsk >= ASK_GAP then
		local channels = Channels()
		if asks >= ASKS or not Sharing() or not channels[1] then
			-- Can't ask now, so let Want queue them again later.
			for _, id in ipairs(asking) do asked[id] = nil end
			wipe(asking)
			return
		end
		lastAsk, asks = now, asks + 1
		local id = table.remove(asking, 1)
		for _, channel in ipairs(channels) do T:SendComm("E?\t" .. id, channel) end
	end
end

local SHARED = { PARTY = true, RAID = true, GUILD = true }
Shy:On("SHY_COMM", function(addon, body, sender, channel)
	if addon ~= T or issecretvalue(body) or issecretvalue(channel) or not SHARED[channel] or Shy.IsMe(sender) then return end
	if not (T.db and T.db.escorts) or T.db.party.share == false then return end
	local id = tonumber(body:match("^E%?\t(%d+)$"))
	if id then
		local key = id .. " " .. channel
		if Escort.Record(id) and not answers[id] and GetTime() - (told[key] or -TOLD_RECENTLY) >= TOLD_RECENTLY then
			answers[id] = { at = GetTime() + 1 + math.random() * ANSWER_WAIT, channel = channel }
		end
		return
	end
	local quest, tenths, runs, map, way = body:match("^E1\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%S*)$")
	id = tonumber(quest)
	if not id or not D.Escort(id) then return end
	-- Someone else answered first.
	answers[id] = nil
	told[id .. " " .. channel] = GetTime()
	local seconds = tonumber(tenths) / 10
	runs, map = tonumber(runs), tonumber(map)
	if seconds < SHORTEST or seconds > LONGEST or runs < 1 then return end
	if way == "" or map == 0 or not Unpack(way) then way = nil end
	Keep(id, seconds, runs, map, way, false)
end)

-- The active escort: { id, who, started, seconds, timed, map, north, west, x, y (lists of recorded points),
-- rough (won't be saved), died (its path won't be saved), seen (it was in the log), along (your point on Journey) }.
local run
local DONE = 8               -- seconds the card shows a finished escort
local done                   -- the escort just finished: { id, who, took, at }

local function Stop()
	run = nil
	ns.char.escort = nil
	if trip then trip:Update() end
	ns.Refresh()
end

-- Records where you are now.
local function Point()
	if not W.Known() or not run.map then return end
	local x, y
	if W.map == run.map then
		x, y = W.x, W.y
	else
		local position = C_Map.GetPlayerMapPosition(run.map, "player")
		if position then
			local px, py = position:GetXY()
			if px > 0 or py > 0 then x, y = math.floor(px * UNITS + 0.5), math.floor(py * UNITS + 0.5) end
		end
	end
	if not x then return end
	local at = #run.north + 1
	run.north[at], run.west[at], run.x[at], run.y[at] = W.north, W.west, x, y
end

-- Records a point every STEP yards. If you die, the path isn't saved, since you'd walk back a different way.
local function Sample()
	if not run or run.rough or run.died then return end
	if UnitIsDeadOrGhost("player") then
		run.died = true
		return
	end
	local last = #run.north
	if last >= 600 or not W.Known() then return end
	if last > 0 and W.Between(W.north, W.west, run.north[last], run.west[last]) < STEP then return end
	Point()
end

-- Adds to `keep` the points between `first` and `last` needed to stay within `fine` yards of the recorded path.
local function Thin(first, last, fine, keep)
	local an, aw, bn, bw = run.north[first], run.west[first], run.north[last], run.west[last]
	local dn, dw = bn - an, bw - aw
	local span = dn * dn + dw * dw
	local far, at = fine, nil
	for i = first + 1, last - 1 do
		local t = span > 0 and math.max(0, math.min(1, ((run.north[i] - an) * dn + (run.west[i] - aw) * dw) / span)) or 0
		local off = W.Between(run.north[i], run.west[i], an + dn * t, aw + dw * t)
		if off > far then far, at = off, i end
	end
	if at then
		Thin(first, at, fine, keep)
		keep[#keep + 1] = at
		Thin(at, last, fine, keep)
	end
end

-- The recorded path, thinned and packed, or nil if it's too short.
local function Walked()
	local count = #run.north
	if count < 2 or W.Between(run.north[1], run.west[1], run.north[count], run.west[count]) < STEP and count < 4 then return nil end
	local fine, keep = FINE, nil
	repeat
		keep = { 1 }
		Thin(1, count, fine, keep)
		keep[#keep + 1] = count
		fine = fine * 2
	until #keep <= MOST
	local points = {}
	for _, at in ipairs(keep) do
		points[#points + 1] = run.x[at]
		points[#points + 1] = run.y[at]
	end
	return Pack(points)
end

local function Finish()
	local took = GetTime() - run.started
	local id = run.id
	if not run.rough and took >= SHORTEST and took <= LONGEST then
		local way
		if not run.died then
			Point()
			way = Walked()
		end
		Keep(id, took, 1, run.map, way, true)
		Tell(id)
	end
	done = { id = id, who = run.who, took = took, at = GetTime() }
	Stop()
end

-- `started` and `rough` are only given after a /reload. A rough run isn't saved.
local function Begin(id, started, rough)
	local map, x, y, who = Start(id)
	local quest = D.Quest(id)
	local seconds, timed = Escort.Seconds(id)
	done = nil
	run = { id = id, who = who or (quest and quest.name) or "them", started = started or GetTime(), seconds = seconds, timed = timed,
		map = map or W.map, north = {}, west = {}, x = {}, y = {}, rough = rough }
	-- With kill or item goals too, the time to finish isn't just the walk.
	if quest and #quest.goals > 0 then run.rough = true end
	if not run.rough then
		local yards = map and W.Distance(map, x, y)
		if yards and yards <= NEAR then Point() else run.rough = true end
	end
	if not started then ns.char.escort = { id = id, at = time() } end
	if trip then trip:Update() end
	ns.Refresh()
end

-- After a route rebuild, ends the active escort if it's done, failed or gone from the log.
local function Check()
	if not run then return end
	local entry = L.entries[run.id]
	local gone = GetTime() - run.started
	if entry then run.seen = true end
	if entry and entry.failed then
		Stop()
	elseif entry and entry.complete then
		Finish()
	elseif (run.seen and not entry) or (not run.seen and gone > LOST) or gone > LONGEST then
		Stop()
	end
end

-- The first escort quest you can accept at a stop, or nil.
local function Offered(stop)
	for _, action in ipairs(stop.actions or {}) do
		if action.kind == "pickup" and not action.failed and not action.held and D.Escort(action.id) then return action.id end
	end
	for _, line in ipairs(stop.view and stop.view.lines or {}) do
		if line.command == "accept" and line.id and not line.done and D.Escort(line.id) then return line.id end
	end
end

local AHEAD = 3              -- how many route stops ahead to ask about
local function Wanted()
	for i = 1, math.min(AHEAD, #R.stops) do
		local id = Offered(R.stops[i])
		if id then Escort.Want(id) end
	end
	if run then Escort.Want(run.id) end
end

-- For the card's countdown. Returns the NPC's name, seconds, share left (0-1), the time as text, and the icon
-- (Marks.lua). nil when there's no escort. A finished one is returned for DONE seconds.
function Escort.Running()
	if not run then
		if done and GetTime() - done.at < DONE then return done.who, done.took, 1, "took " .. Clock(done.took), "escortDone" end
		return nil
	end
	local gone = GetTime() - run.started
	local label = run.who
	local left = run.seconds and run.seconds - gone
	if left and left > 0 then return label, left, left / run.seconds, (run.timed and "" or "about ") .. Clock(left), "escort" end
	return label, gone, 0, Clock(gone) .. " so far", "escortLate"
end

-- Jokes for the countdown's tooltip, by icon.
local QUIPS = {
	escort = {
		"Walks at exactly the speed you don't.",
		"Has never once taken the short way.",
		"Will stop to fight anything. Anything at all.",
		"Their pace: scenic.",
		"Every ambush on this road is for them.",
		"Has places to be. Slowly.",
		"Please stay on the path. They won't.",
		"Stops to give a speech. Again.",
	},
	escortLate = {
		"This is fine. Everything is fine.",
		"Somewhere, a flight path is laughing at you.",
		"Longer than last time. Of course it is.",
		"They stopped to admire a rock.",
		"You could have walked there and back. Twice.",
	},
	escortDone = {
		"Delivered. Mostly in one piece.",
		"Free at last.",
		"Never again. Until the next one.",
		"Nobody tell them about the shortcut.",
	},
}
local quipped
function Escort.Quip(face)
	local pool = QUIPS[face] or QUIPS.escort
	local at = math.random(#pool)
	if pool[at] == quipped and #pool > 1 then at = at % #pool + 1 end
	quipped = pool[at]
	return quipped
end

-- The active escort's quest ID, or nil.
function Escort.Walking()
	return run and run.id or nil
end

-- Shy.Maps.Trip's Line: the path from your place on it to the end. It never moves back.
local function TripLine(continent, north, west)
	if not run then return nil end
	local line = Journey(run.id)
	if not line or line.continent ~= continent then return nil end
	local from = run.along or 1
	local at, away = Shy.Maps.Nearest(line, north, west, from, math.min(line.n, from + SEEK))
	if away > STRAYED then at = Shy.Maps.Nearest(line, north, west, from) end
	run.along = at
	return line, math.min(at + 1, line.n), line.n
end

-- Shows the card's icon on the maps too.
local function Look()
	if not trip or not run then return end
	local _, _, _, _, face = Escort.Running()
	trip:Look(ns.MarkSign(face or "escort"), ns.ToneColor("escort"), "Escort")
end

-- One line for the chat box, or nil when there's no escort.
function Escort.ShareText()
	local label, _, share, said = Escort.Running()
	local id = run and run.id or (done and done.id)
	if not label or not id then return nil end
	local quest = GetQuestLink(id) or D.Name("quests", id) or ""
	if not run then return ("Escorted %s for %s: %s"):format(label, quest, said) end
	local parts = {}
	local line = Journey(run.id)
	if line and W.Known() then TripLine(W.continent, W.north, W.west) end
	if line and run.along and line.along[line.n] > 0 then
		parts[#parts + 1] = ("%d%% of the way"):format(math.floor(line.along[run.along] / line.along[line.n] * 100 + 0.5))
	end
	parts[#parts + 1] = share > 0 and said .. " left" or said
	return ("Escorting %s for %s: %s"):format(label, quest, table.concat(parts, ", "))
end

function Escort.Share()
	local text = Escort.ShareText()
	if not text then return end
	Shy.UI.ChatSay(text)
end

-- /shy quest escort.
function Escort.Report()
	local db = T.db.escorts
	local out = { ("ShyQuest escorts  (%s)"):format(date("%Y-%m-%d %H:%M")) }
	if run then
		out[#out + 1] = ("walking: %d %s, %s so far, %d points%s%s"):format(run.id, run.who, Clock(GetTime() - run.started), #run.north,
			run.rough and ", not kept" or "", run.died and ", died on the way" or "")
	else
		out[#out + 1] = "walking: none"
	end
	out[#out + 1] = ("pace: %.2f (%.0f s timed over %.0f s reckoned)"):format(Pace(), db.timed, db.reckoned)
	out[#out + 1] = ("sharing: %s, to %s; asked %d"):format(Sharing() and "on" or "off", table.concat(Channels(), " and "), asks)
	local ids = {}
	for id in pairs(db.runs) do ids[#ids + 1] = id end
	table.sort(ids)
	out[#out + 1] = ("kept: %d"):format(#ids)
	for _, id in ipairs(ids) do
		local record = db.runs[id]
		out[#out + 1] = ("  %d %s: %s, %d run%s, %s, %s"):format(id, D.Name("quests", id) or "?", Clock(record.s), record.n, record.n == 1 and "" or "s",
			record.mine and "yours" or "heard", record.p and ("%d points on map %d"):format(#record.p / 4, record.m) or "no way")
	end
	local came = 0
	for _ in pairs(ns.data.escorts or {}) do came = came + 1 end
	out[#out + 1] = ("came with the addon: %d"):format(came)
	local ways = 0
	for _ in pairs(ns.data.escortWays or {}) do ways = ways + 1 end
	out[#out + 1] = ("scripted paths: %d"):format(ways)
	if run then
		local way, line = Scripted(run.id), Journey(run.id)
		out[#out + 1] = ("this one: %s, %s"):format(way and ("scripted, %d yd, %d s waiting"):format(way.yards, way.wait) or "no scripted path",
			line and ("journey of %d points, at %s"):format(line.n, tostring(run.along)) or "no journey")
	end
	return table.concat(out, "\n")
end

-- The time of an escort you can accept, under the card's first stop.
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	local id = Offered(stop)
	if id then return Escort.Says(id), ns.ToneColor("escort"), "escort" end
end)

Shy:On("SHY_LOGIN", function()
	-- Shared by every profile (`keep` in ShyQuest.lua).
	local db = T.db.escorts or {}
	db.runs, db.timed, db.reckoned = db.runs or {}, db.timed or 0, db.reckoned or 0
	T.db.escorts = db
	if Shy.Maps and Shy.Maps.Trip then
		trip = Shy.Maps.Trip({ color = ns.ToneColor("escort"), sign = ns.MarkSign("escort"), strip = "Escort", Line = TripLine,
			Left = Escort.Running, To = function() return run and run.who end })
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("QUEST_ACCEPTED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event, a, b)
		if event == "QUEST_ACCEPTED" then
			if D.Escort(a) then
				W.Update()
				Begin(a)
			end
		else
			-- A loading screen during the escort: `run` is still there, so keep what's saved for a later /reload.
			if run then return end
			-- `b` is true after a /reload. Pick the countdown back up, but don't save the run.
			local saved = ns.char.escort
			ns.char.escort = nil
			if b and saved and saved.id and saved.at and C_QuestLog.IsOnQuest(saved.id) and not C_QuestLog.IsComplete(saved.id)
				and not C_QuestLog.IsFailed(saved.id) then
				Begin(saved.id, GetTime() - (time() - saved.at), true)
				run.seen = true
				ns.char.escort = saved
			end
		end
	end)
	ns.OnRoute(function(rebuilt)
		if done and GetTime() - done.at >= DONE then
			done = nil
			ns.Refresh()
		end
		Sample()
		Look()
		if rebuilt then
			Check()
			Wanted()
		end
		Send()
	end)
end)
