-- While you're dead, getting back to life is the first step, ahead of everything else (an "urgent" errand, see
-- Route.lua). Before you release, the step says to release or take a resurrection. As a ghost, it leads to your body
-- on the card, the arrow and both maps. If you died in a dungeon, it leads to the dungeon's entrance. A quote shows
-- under it (DeathWords.lua).
--
-- It only shows the way. You release and resurrect yourself.
--
--   /shy quest death        a report to copy
--   /shy quest death show   previews the ghost step for 30 seconds (`trial`)

local ADDON, ns = ...
local T = ns.T
local W, R = ns.World, ns.Route
local UI = Shy.UI
local C = UI.colors

local Death = {}
ns.Death = Death

T.defaults.death = { quotes = true }

local UNITS = 10000          -- a map's width and height, in our coordinates
local NEAR = 35              -- yards that count as reaching the body. After a reload CORPSE_IN_RANGE may not fire.
local SHOW = 30              -- seconds the preview lasts

local inRange, inside = false, false   -- from the game's events: the body is in reach, the body is in a dungeon
local said                   -- index of this death's quote
local trial                  -- the preview: { map, x, y, till }
local failed                 -- last error in Find, for the report

local function Units(share)
	return math.floor(share * UNITS + 0.5)
end

-- The body's x and y on a map, 0 to 1. nil if it isn't there.
local function OnMap(map)
	local at = map and C_DeathInfo.GetCorpseMapPosition(map)
	if not at then return nil end
	local x, y = at:GetXY()
	if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- Returns the body's { map, x, y }. If it isn't on your map, tries each parent map, then the zone at that spot.
local function Body()
	if trial then return { map = trial.map, x = trial.x, y = trial.y } end
	local map = W.map
	if not map then return nil end
	local x, y = OnMap(map)
	if x then return { map = map, x = Units(x), y = Units(y) } end
	local info = Shy.MapInfo(map)
	local up = info and info.parentMapID
	while up and up > 0 do
		x, y = OnMap(up)
		if x then
			local zone = C_Map.GetMapInfoAtPosition(up, x, y)
			local id = zone and zone.mapID
			if id and id ~= up then
				local zx, zy = OnMap(id)
				if zx then return { map = id, x = Units(zx), y = Units(zy) } end
			end
			return { map = up, x = Units(x), y = Units(y) }
		end
		info = Shy.MapInfo(up)
		up = info and info.parentMapID
	end
end

-- The entrance of the dungeon you died in and the dungeon's name. The game gives no position for a body in there once
-- you've been sent to a graveyard outside. nil: you didn't die in one, you're back inside, or its entrance isn't known.
local function Entrance()
	local died = not trial and ns.char and ns.char.diedIn
	if not died or IsInInstance() then return nil end
	local door = ns.Run.DoorUsed(died.map)
	if door then return { map = door.map, x = Units(door.x), y = Units(door.y) }, died.name end
end

-- "ghost", "dead" (not released yet), or nil if alive.
local function State()
	if trial then
		if GetTime() < trial.till then return "ghost" end
		trial = nil
	end
	if UnitIsGhost("player") then return "ghost" end
	if UnitIsDead("player") then return "dead" end
end

-- True while the route leads to a body.
function Death.Leads()
	return State() == "ghost"
end

-- This death's quote. Never the same one twice in a row.
local function Words()
	local all = ns.LastWords
	if not all or #all == 0 then return nil end
	if not (said and all[said]) then
		local last = ns.char and ns.char.lastWords
		said = math.random(#all)
		if said == last and #all > 1 then said = said % #all + 1 end
		if ns.char then ns.char.lastWords = said end
	end
	return all[said]
end

-- The body's map, x and y. Before you release, that's where you are.
local function Lies()
	if State() == "ghost" then
		local body = Body()
		if body then return body.map, body.x, body.y end
	elseif W.Known() and W.map and W.x then
		return W.map, W.x, W.y
	end
end

-- The same with x and y from 0 to 1.
local function Where()
	local map, x, y = Lies()
	if map then return map, x / UNITS, y / UNITS end
end

-- Returns the chat line, and whether it names a killer. ShyRecap knows who, if its latest death is this one.
local function Told()
	local map, x, y = Lies()
	local spot = map and ("%.0f, %.0f"):format(x / 100, y / 100)
	local recap = Shy.addons.Recap
	local death = recap and recap.ShareText and recap:Latest()
	if death and ns.char and ns.char.died and math.abs(death.at - ns.char.died) <= 5 then
		return recap:ShareText(death, spot), death.killed == true
	end
	local within = ns.char and ns.char.diedIn
	local zone = map and W.MapName(map) or (within and within.name)
	local text = zone and ("Died in %s"):format(zone) or "Died"
	if spot then text = text .. " (" .. spot .. ")" end
	return text, false
end

local function Menu(root)
	if not trial then
		local _, named = Told()
		UI.TellMenu(root, named and "Tell who killed you" or "Tell where you died", function() return (Told()) end, Where,
			{ tag = true })
	end
	root:CreateCheckbox("Show a quote", function() return T.db.death.quotes end, function()
		Shy.Settings.Change("Quest", "death.quotes", not T.db.death.quotes)
	end):SetDetail("each time you die")
end

local function Find()
	local state = State()
	if not state then return nil end
	if not trial and C_GameRules.IsHardcoreActive() then return nil end
	-- The trail is blood red in every theme.
	local stop = { urgent = true, tone = "body", who = "Your body", caption = "YOU DIED", strip = "You died", menu = Menu,
		lines = {}, color = Shy.Maps.BODY.blood }
	if state == "dead" then
		-- The name can be secret in combat.
		local raiser = ResurrectGetOfferer()
		local hidden = issecretvalue(raiser)
		if hidden or (raiser and raiser ~= "") then
			stop.title = "Take the resurrection"
			stop.lines = { hidden and "Someone is raising you" or ("%s is raising you"):format(raiser) }
		else
			stop.title = DEATH_RELEASE
		end
		return stop
	end
	local body = Body()
	stop.title = "Back to your body"
	if not body then
		local door, dungeon = Entrance()
		if door then
			stop.map, stop.x, stop.y = door.map, door.x, door.y
			stop.lines = { ("Walk into %s"):format(dungeon) }
		else
			stop.lines = { "Too far away to show the way" }
		end
		return stop
	end
	stop.map, stop.x, stop.y = body.map, body.x, body.y
	local yards = W.Distance(body.map, body.x, body.y)
	if inside and not trial then
		stop.lines = { "Inside the dungeon" }
	elseif (inRange and not trial) or (yards and yards <= NEAR) then
		stop.among, stop.found = "body", "Your body is here"
	end
	return stop
end

-- The quote under the step.
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if stop.errand ~= "death" or not T.db.death.quotes then return nil end
	local words = Words()
	if not words then return nil end
	local whose = words[2] ~= "" and ("  " .. UI.Wrap(C.dim, words[2])) or ""
	return ("\"%s\"%s"):format(words[1], whose), C.text
end)

function Death.Report()
	local state = State()
	local out = { "state: " .. (state or "alive") .. (trial and " (a look)" or "") }
	out[#out + 1] = ("the game: in reach %s, inside a dungeon %s"):format(tostring(inRange), tostring(inside))
	local ok, body = pcall(Body)
	if not ok then
		out[#out + 1] = "body: error: " .. tostring(body)
	elseif body then
		local yards = W.Distance(body.map, body.x, body.y)
		out[#out + 1] = ("body: %s %.1f, %.1f, %s"):format(W.MapName(body.map) or ("map " .. body.map), body.x / 100, body.y / 100,
			yards and W.Yards(yards) or "no distance")
	else
		out[#out + 1] = "body: the game gives no place for it"
		local door, dungeon = Entrance()
		if door then
			out[#out + 1] = ("entrance of %s: %s %.1f, %.1f"):format(dungeon, W.MapName(door.map) or ("map " .. door.map),
				door.x / 100, door.y / 100)
		end
	end
	local lead = R.stops[1]
	out[#out + 1] = "leading: " .. (lead and ((lead.errand or lead.kind) .. ": " .. (R.Describe(lead))) or "nothing")
	if state then
		local fine, line = pcall(Told)
		out[#out + 1] = "chat is told: " .. (fine and line or ("error: " .. tostring(line)))
	end
	out[#out + 1] = ("quotes: %s, %d to draw from"):format(T.db.death.quotes and "on" or "off", ns.LastWords and #ns.LastWords or 0)
	if failed then out[#out + 1] = "last error: " .. failed end
	return table.concat(out, "\n")
end

-- Starts the preview, with a body a little east of you. Returns the line to print.
function Death.Show()
	if not (W.Known() and W.map and W.x) then return "no position here to show it from." end
	trial = { map = W.map, x = math.max(0, math.min(UNITS - 1, W.x + 250)), y = W.y, till = GetTime() + SHOW }
	said = nil
	ns.Refresh()
	C_Timer.After(SHOW + 0.5, function()
		if ns.BodyNews then ns.BodyNews() end
		ns.Refresh()
	end)
	return ("shown for %d seconds: the card, the arrow and both maps lead to a body east of you."):format(SHOW)
end

R.AddErrand("death", function()
	local ok, stop = pcall(Find)
	if ok then return stop end
	failed = tostring(stop)
	geterrorhandler()(stop)
end, nil, { bags = false })

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CORPSE_IN_RANGE", "CORPSE_OUT_OF_RANGE",
	"CORPSE_IN_INSTANCE", "RESURRECT_REQUEST" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_DEAD" then
		said, inRange, inside = nil, false, false
		if ns.char then
			-- Saved, so a reload as a ghost keeps it. In a battleground you come back to life at the graveyard instead.
			local name, kind, _, _, _, _, _, instance = GetInstanceInfo()
			ns.char.died = time()
			ns.char.diedIn = (kind == "party" or kind == "raid") and { map = instance, name = name } or nil
		end
	elseif event == "CORPSE_IN_RANGE" then
		inRange = true
	elseif event == "CORPSE_IN_INSTANCE" then
		inside = true
	elseif event == "CORPSE_OUT_OF_RANGE" or event == "PLAYER_UNGHOST" then
		inRange, inside = false, false
	end
	-- Updates the minimap now instead of when the route is rebuilt.
	if ns.BodyNews then ns.BodyNews() end
	ns.Refresh()
end)
