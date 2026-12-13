-- A rare looked for: you are led to each place it turns up, one at a time, the nearest first, then each the nearest
-- to the one before; one that walks, along its path from the end nearer you. The map only starts it. From there it is
-- a stop of your route (ShyQuest's tour), so your guide's card leads you with the map shut: near a place it is
-- checked and the next one leads, and the card's menu goes on or stops looking. Here: the order, and the end of it
-- when you find the creature (your target, under the mouse, or its nameplate up).
--
--   Hunt.Can() -> bool                    something is there to lead you
--   Hunt.Start(rare, map, places, walks)  rare: ShyQuest's word on it (:Rares); places: { x, y, ... } shares of the
--                                         map; walks: they run along its path, in order. False where nothing leads
--   Hunt.Next()                           on to the next place
--   Hunt.Stop()                           it ends, its stop off your route
--   Hunt.Now() -> hunt                    { rare = { id, name }, map, places = { { x, y, done }, ... in the order
--                                         led }, at, walks }, or nil
--   Hunt.Watch(fn)                        fn() as one starts, moves on or ends

local ADDON, ns = ...
local T = ns.T

local Hunt = {}
ns.Hunt = Hunt

local SEEN = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }

local watchers = {}
local eyes = CreateFrame("Frame")
local sought                -- the creature looked for now, by its ID: who the eyes are open for

local function Quest()
	local quest = Shy.addons.Quest
	return quest and quest.Tour and quest.Touring and quest.TourNext and quest.TourEnd and quest.Yards and quest or nil
end

function Hunt.Can() return Quest() ~= nil end
function Hunt.Watch(fn) watchers[#watchers + 1] = fn end

-- Looked for only while a creature is: the eyes open and shut with the hunt.
local function Look(npc)
	if npc == sought then return end
	sought = npc
	for _, event in ipairs(SEEN) do
		if npc then eyes:RegisterEvent(event) else eyes:UnregisterEvent(event) end
	end
end

-- (Read from the route each time: it is kept there, a reload and all.)
function Hunt.Now()
	local quest = Quest()
	local tour = quest and quest:Touring()
	Look(tour and tour.npc or nil)
	if not (tour and tour.npc) then return nil end
	return { rare = { id = tour.npc, name = tour.title }, map = tour.map, places = tour.places, at = tour.at, walks = tour.walks }
end

-- The places in the order they are gone to, flat.
local function Order(map, flat, walks)
	local quest = Quest()
	local left = {}
	for i = 1, #flat - 1, 2 do left[#left + 1] = { x = flat[i], y = flat[i + 1] } end
	local out = {}
	if walks then
		-- (Along its path, from the end nearer you.)
		local first, last = left[1], left[#left]
		local a, b = quest:Yards(map, first.x, first.y), quest:Yards(map, last.x, last.y)
		local back = a and b and b < a
		for i = 1, #left do out[i] = left[back and #left + 1 - i or i] end
	else
		local wide, tall = C_Map.GetMapWorldSize(map)
		if not (wide and wide > 0 and tall and tall > 0) then wide, tall = 1, 1 end
		local from
		while #left > 0 do
			local pick, least
			for i, place in ipairs(left) do
				local d
				if from then
					d = ((place.x - from.x) * wide) ^ 2 + ((place.y - from.y) * tall) ^ 2
				else
					d = quest:Yards(map, place.x, place.y) or i
				end
				if not least or d < least then pick, least = i, d end
			end
			from = table.remove(left, pick)
			out[#out + 1] = from
		end
	end
	local ordered = {}
	for _, place in ipairs(out) do ordered[#ordered + 1], ordered[#ordered + 2] = place.x, place.y end
	return ordered
end

function Hunt.Start(rare, map, places, walks)
	local quest = Quest()
	if not (quest and rare and map and places and #places >= 2) then return false end
	return quest:Tour(map, Order(map, places, walks), rare.name, { npc = rare.id, walks = walks and true or false })
end

function Hunt.Next()
	local quest = Quest()
	if quest then quest:TourNext() end
end

function Hunt.Stop()
	local quest = Quest()
	if quest then quest:TourEnd() end
end

-- A creature seen: the one looked for, and the hunt is over. Nothing where the game withholds who it is.
local function Seen(unit)
	local guid = sought and unit and UnitGUID(unit)
	if not guid or issecretvalue(guid) then return end
	local kind, _, _, _, _, id = strsplit("-", guid)
	if (kind == "Creature" or kind == "Vehicle") and tonumber(id) == sought then
		local quest = Quest()
		if quest then quest:TourEnd("found") end
	end
end
eyes:SetScript("OnEvent", Shy.Clocked("ShyMaps: a rare looked for", function(_, event, unit)
	local ok, err = pcall(Seen, event == "PLAYER_TARGET_CHANGED" and "target" or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or unit)
	if not ok then geterrorhandler()(err) end
end))

Shy:On("SHY_SCANNER_SEEN", function(sighting)
	if sought and sighting and sighting.id == sought and not sighting.remote and not sighting.dead then
		local quest = Quest()
		if quest then quest:TourEnd("found") end
	end
end)

-- The route says how a tour goes: the end of one is said here, in the words for a creature.
Shy:On("SHY_ROUTE_TOUR", function(why, name, places, walks)
	if why == "found" then
		T:Print(("You found |cffffffff%s|r."):format(name))
	elseif why == "checked" then
		if walks then
			T:Print(("|cffffffff%s|r wasn't anywhere along its path."):format(name))
		elseif places > 1 then
			T:Print(("|cffffffff%s|r wasn't at any of its %d places."):format(name, places))
		else
			T:Print(("|cffffffff%s|r isn't there right now."):format(name))
		end
	end
	Hunt.Now()
	for _, fn in ipairs(watchers) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
end)

-- (Logged in with one still on your route: the eyes open again.)
ns.OnApply(function() Hunt.Now() end)
