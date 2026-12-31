-- The stop for a route set with Shy.Work.SetRoute, and the step the guide gives to Shy.Work.Plan. ShyQuest.lua swaps
-- the stop in and out.
--
-- A step is plain data, kept with its route:
--   title, lines       as R.Describe returns them
--   kind               "pickup", "turnin", or the tone of an objective ("kill", "loot", "gather", "talk", "go", ...)
--   icon               a sign for places ("train", "flight", "home", ...). Used without a kind
--   quests             { { kind, id, title, level }, ... }, for the card's quest levels and hovers. Optional
--   caption            the text over the title. Optional
--   up, level          which floor the place is on (W.Prefer). Optional

local _, ns = ...
local Shy = Shy

local UNITS = 10000          -- a stop's x and y across its map
local ACTION = { pickup = true, turnin = true }
local count = 0              -- stops made so far, for their idents

local function Quests(actions)
	local out = {}
	for _, action in ipairs(actions or {}) do
		out[#out + 1] = { kind = action.kind, id = action.id, title = action.title, level = action.level }
	end
	return out[1] and out or nil
end

-- The stop at the end of a route, as Route.lua makes them. `staged` tells R.Describe and the card to use its texts.
function ns.StagedStop(route)
	local step, points = route.step or {}, route.points
	local n = #points
	count = count + 1
	local ident = "set route " .. count
	local kind, quests = step.kind, Quests(step.quests)
	local act = ACTION[kind]
	local stop = {
		staged = true, ident = ident, version = 1, index = 1, errand = ident,
		-- The other kinds of stop always have a quest.
		kind = not quests and "errand" or act and kind or "goal",
		tone = kind and not act and kind or nil, mark = act and kind or not kind and step.icon or nil,
		title = step.title or "Your next stop", lines = step.lines or {}, caption = step.caption or "UP NEXT", actions = quests or {},
		continent = route.world, north = points[n - 2], west = points[n - 1],
	}
	stop.who = stop.title
	-- The end can be in another zone than the start. The arrow then places it on the map you're on.
	local x, y = Shy.Maps.ToMap(route.zone, stop.continent, stop.north, stop.west)
	if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
		stop.map, stop.x, stop.y = route.zone, math.floor(x * UNITS + 0.5), math.floor(y * UNITS + 0.5)
	end
	return stop
end

-- What the guide shows now: a step and its place, or nil without a first stop.
function ns.StagedLead()
	local stop = ns.Route and ns.Route.stops[1]
	if not (stop and stop.north and stop.continent) then return nil end
	local title, lines = ns.Route.Describe(stop)
	local sign, tone = ns.StopSign(stop)
	local texts = {}
	for i, text in ipairs(lines or {}) do texts[i] = text end
	local caption = ns.CardCaption and ns.CardCaption({}, stop) or nil
	local level, up = ns.World.Prefer(stop)
	local step = { title = title, lines = texts, caption = caption ~= "" and caption or nil,
		kind = ACTION[sign] and sign or sign == "goal" and (tone or "go") or nil, quests = Quests(stop.view and stop.view.actions or stop.actions) }
	if not step.kind then step.icon = sign end
	return step, { world = stop.continent, north = stop.north, west = stop.west, level = level, up = up }
end
