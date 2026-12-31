-- Suggests zones with quests for you. A zone scores one point for each quest worth doing, less for its distance. Its
-- quest giver with the most quests is the place to start.
--
-- Counting the quests takes a few thousand checks, so it's only done again when the quest log changes (Log.version).

local ADDON, ns = ...
local T = ns.T
local D, W, L = ns.Data, ns.World, ns.Log

local Z = {}
ns.Zones = Z

local ABOVE = 3            -- quests more than this many levels above you don't count
local WORTH = 3            -- a map needs this many quests to be worth the trip
local EASY = 2             -- quests more than this many levels below you only count EASY_WORTH
local EASY_WORTH = 0.6
local FAR = 1500           -- each this many straight yards away costs one point
local OVERSEAS = 0.4       -- the score of a zone on another continent is multiplied by this

local zones = {}           -- map -> what Weigh returns
local weighed              -- L.version when all of them were last weighed

-- The quest giver on `map` with the most of these quests: { thing, x, y, count }, or nil.
local function Hub(map, quests)
	local best
	local tally = {}
	for _, quest in ipairs(quests) do
		for _, token in ipairs(quest.starts) do
			if token.kind == "n" or token.kind == "o" then
				local thing = D.Thing(token.kind, token.id)
				if thing and (token.kind == "o" or L.Friendly(thing)) then
					for _, place in ipairs(thing.places) do
						if place.map == map and not place.dungeon and place.points[1] then
							local key = token.kind .. token.id
							local entry = tally[key]
							if not entry then
								entry = { thing = thing, x = place.points[1], y = place.points[2], count = 0 }
								tally[key] = entry
							end
							entry.count = entry.count + 1
							if not best or entry.count > best.count
								or (entry.count == best.count and thing.id < best.thing.id) then
								best = entry
							end
							break
						end
					end
				end
			end
		end
	end
	return best
end

-- { map, name, quests, worth, low, high, hub }, or false for a zone that isn't worth the trip.
local function Weigh(map)
	local level = L.Level()
	local quests, low, high, worth = {}, nil, nil, 0
	for _, quest in ipairs(L.StartsOn(map)) do
		local gray = T.db.track == "zone" and not T.db.grayZone and L.Trivial(quest.level)
		if quest.level <= level + ABOVE and not gray and not quest.flags:find("d", 1, true) then
			quests[#quests + 1] = quest
			worth = worth + ((quest.level > 0 and quest.level < level - EASY) and EASY_WORTH or 1)
			if quest.level > 0 then
				low = math.min(low or quest.level, quest.level)
				high = math.max(high or quest.level, quest.level)
			end
		end
	end
	if #quests < WORTH then return false end
	local hub = Hub(map, quests)
	if not hub then return false end
	table.sort(quests, function(a, b)
		if a.level ~= b.level then return a.level < b.level end
		return a.id < b.id
	end)
	return { map = map, name = W.MapName(map) or ("Map " .. map), quests = quests, worth = worth,
		low = low, high = high, hub = hub }
end

local function WeighAll()
	if weighed == L.version then return end
	weighed = L.version
	wipe(zones)
	for _, map in ipairs(D.StartMaps()) do zones[map] = Weigh(map) end
end

-- The best `count` zones, best first, without the one you're in. Each also has `yards` to its quest giver, or nil on
-- another continent.
function Z.Best(count)
	WeighAll()
	local list = {}
	for map, zone in pairs(zones) do
		if zone and map ~= W.map then
			zone.yards = W.Distance(map, zone.hub.x, zone.hub.y)
			zone.score = zone.worth * (zone.yards and 1 or OVERSEAS) - (zone.yards or 0) / FAR
			list[#list + 1] = zone
		end
	end
	table.sort(list, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.map < b.map
	end)
	for i = #list, count + 1, -1 do list[i] = nil end
	return list
end

-- One zone. Only that zone is weighed, because the map asks while you hover it and weighing them all takes a quarter of
-- a second.
Z.weighedAt = {}   -- map -> L.version when it was last weighed alone
function Z.Get(map)
	if weighed ~= L.version and Z.weighedAt[map] ~= L.version then
		if not Z.starts then
			Z.starts = {}
			for _, each in ipairs(D.StartMaps()) do Z.starts[each] = true end
		end
		Z.weighedAt[map] = L.version
		zones[map] = Z.starts[map] and Weigh(map) or nil
	end
	return zones[map] or nil
end

function Z.Summary(zone)
	local levels = ""
	if zone.low then
		levels = zone.low == zone.high and (", level " .. zone.low) or (", levels " .. zone.low .. "-" .. zone.high)
	end
	return #zone.quests .. " quests for you" .. levels
end

-- Call this when a setting that decides which quests count has changed.
function Z.Forget()
	weighed = nil
	wipe(Z.weighedAt)
end

-- Weighing reads thousands of quest records the first time, which froze the game for a moment when the map opened. So
-- they're read ahead after login, a few each frame. This is skipped while no zones are suggested, to save memory.
--   WAIT, AGAIN: seconds after login, and seconds until it checks again whether zones are suggested.
--   MS, MOST: milliseconds and records a frame, whichever is reached first.
--   map, quest: how far it has come.
local warm = { WAIT = 10, AGAIN = 60, MS = 0.5, MOST = 20, map = 1, quest = 1 }
function warm.Wanted()
	if T.db.zones == "never" or not ns.Levelling() then return false end
	for _, stop in ipairs(ns.Route and ns.Route.stops or {}) do
		if stop.kind == "guide" and not stop.side then return false end
	end
	return true
end
-- Returns true while there are records left.
function warm.Step()
	local maps = D.StartMaps()
	local began, read = debugprofilestop(), 0
	while warm.map <= #maps do
		local ids = D.StartsOnMap(maps[warm.map])
		while warm.quest <= #ids do
			D.Quest(ids[warm.quest])
			warm.quest = warm.quest + 1
			read = read + 1
			if read >= warm.MOST or debugprofilestop() - began >= warm.MS then return true end
		end
		warm.map, warm.quest = warm.map + 1, 1
	end
	return false
end
function Z.Warm()
	if warm.driver then return end
	if not warm.Wanted() then
		C_Timer.After(warm.AGAIN, Z.Warm)
		return
	end
	warm.driver = CreateFrame("Frame")
	warm.driver:SetScript("OnUpdate", Shy.Clocked("zones: quests read ahead", function(self)
		if InCombatLockdown() or Shy.Way.Held() then return end
		if not warm.Step() then self:Hide() end
	end))
	if Shy.Work then Shy.Work.Frame("ahead", warm.driver, function() return not InCombatLockdown() and "the zones' quests" or nil end) end
end
Shy:On("SHY_LOGIN", function() C_Timer.After(warm.WAIT, Z.Warm) end)

-- T:ZoneSummary(map) returns tooltip rows for a zone on ShyMaps' continent map: your route's stops there, up to
-- SUMMARY.most, then how many quests you could pick up. Empty for a zone with nothing to do.
local SUMMARY = { most = 5,
	tone = { kill = "kill", loot = "loot", gather = "use", talk = "talk", go = "go" },
	sign = { pickup = "talk", turnin = "talk", flight = "fly", fly = "fly", home = "home", buy = "coin", train = "book",
		food = "coin", water = "coin", arrows = "coin", bullets = "coin", quiver = "coin", reagents = "coin", potion = "coin" } }

-- Whether a map is this zone's or one inside it, like a cave.
function SUMMARY.Within(map, zone)
	for _ = 1, 4 do
		if map == zone then return true end
		local info = map and map > 0 and Shy.MapInfo(map)
		map = info and info.parentMapID
		if not map then return false end
	end
	return false
end

function SUMMARY.Row(stop)
	local title, lines = ns.Route.Describe(stop)
	if not title then return nil end
	local sign, tone = ns.StopSign(stop)
	local row = { glyph = sign == "goal" and SUMMARY.tone[tone] or SUMMARY.sign[sign] or "go", tint = ns.StopColor(stop),
		text = title, wrap = false }
	local under = lines and lines[1]
	return row, under and under ~= title and { text = under, quiet = true, indent = 1, wrap = false } or nil
end

function T:ZoneSummary(map)
	local rows, shown, more = {}, 0, 0
	local route = ns.Route
	for _, stop in ipairs(route and route.stops or {}) do
		if stop.map and SUMMARY.Within(stop.map, map) then
			if shown >= SUMMARY.most then
				more = more + 1
			else
				local ok, row, under = pcall(SUMMARY.Row, stop)
				if ok and row then
					shown = shown + 1
					rows[#rows + 1] = row
					if under then rows[#rows + 1] = under end
				end
			end
		end
	end
	if more > 0 then rows[#rows + 1] = { text = ("And %d more"):format(more), quiet = true } end
	local zone = Z.Get(map)
	if zone then rows[#rows + 1] = { glyph = "star", text = Z.Summary(zone) } end
	return rows
end
