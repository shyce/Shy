-- Leads you to the places a rare creature turns up, one at a time.
--
-- ShyQuest does the leading: a hunt is a "tour", a stop on your route, so it carries on with the map closed and after a
-- reload. This file puts the places in order and ends the tour when you find the creature.
--
--   Hunt.Can() -> bool                    whether ShyQuest is there to lead you
--   Hunt.Start(rare, map, places, walks)  rare: { id, name }. places: a flat list { x, y, x, y, ... } in map shares
--                                         (0 to 1). walks: the places run along its path, in order. Returns false
--                                         if it couldn't start
--   Hunt.Next()                           skips to the next place
--   Hunt.Stop()
--   Hunt.Now() -> hunt or nil             { rare = { id, name }, map, places = { { x, y, done }, ... }, at, walks }.
--                                         `at` is the index of the current place
--   Hunt.Watch(fn)                        calls fn() when a hunt starts, moves on or ends

local ADDON, ns = ...
local T = ns.T

local Hunt = {}
ns.Hunt = Hunt

local SEEN = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }

local watchers = {}
local eyes = CreateFrame("Frame")
local sought                -- the creature ID of the current hunt

local function Quest()
	local quest = Shy.addons.Quest
	return quest and quest.Tour and quest.Touring and quest.TourNext and quest.TourEnd and quest.Yards and quest or nil
end

function Hunt.Can() return Quest() ~= nil end
function Hunt.Watch(fn) watchers[#watchers + 1] = fn end

-- Listens for creatures you see only during a hunt. nil stops it.
local function Look(npc)
	if npc == sought then return end
	sought = npc
	for _, event in ipairs(SEEN) do
		if npc then eyes:RegisterEvent(event) else eyes:UnregisterEvent(event) end
	end
end

-- Also starts or stops the listening, so call it whenever the tour may have changed.
function Hunt.Now()
	local quest = Quest()
	local tour = quest and quest:Touring()
	Look(tour and tour.npc or nil)
	if not (tour and tour.npc) then return nil end
	return { rare = { id = tour.npc, name = tour.title }, map = tour.map, places = tour.places, at = tour.at, walks = tour.walks }
end

-- Nearest place first, then always the nearest to the last one. Returns a flat list like `flat`.
local function Order(map, flat, walks)
	local quest = Quest()
	local left = {}
	for i = 1, #flat - 1, 2 do left[#left + 1] = { x = flat[i], y = flat[i + 1] } end
	local out = {}
	if walks then
		-- Keep the path's order, from whichever end is nearer.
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

-- Ends the hunt if `unit` is the creature. Its GUID can be secret, and then it can't be told.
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

-- `why` is "found" or "checked" (every place visited) when a tour ends. `places` is how many there were.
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

-- Picks up a hunt still on your route from last session.
ns.OnApply(function() Hunt.Now() end)
