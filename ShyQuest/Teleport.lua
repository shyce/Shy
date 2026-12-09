-- A class's teleport as part of the route: a druid's Teleport: Moonglade, a mage's to the cities. A row when one
-- gets you to what leads sooner than going there does, and sooner than the hearthstone would (Hearth.lua). A click
-- on the row casts it (Spec.KeyOver). It sets you down where Data/Teleports.lua says, and the way on is from there.
--   What it saves: the journey from here to what leads, less the one from where it lands and its cast. Both are
--     ShyWay's. They are worked out for one lead at a time and kept until you have walked REDO yards, been carried
--     off (R.forgotten) or learned a spell. A landing no nearer to what leads than you are is never asked.
-- Nothing is cast for you.

local ADDON, ns = ...
local T = ns.T
local W, R = ns.World, ns.Route

local Teleport = {}
ns.Teleport = Teleport

T.defaults.teleport = { on = true }     -- a class's teleport as a row on the card

local SAVES = 90             -- seconds a teleport has to save
local REDO = 400             -- yards walked before what it saves is worked out again
local LOOSE = 5              -- seconds an answer made of journeys still being worked out is kept

local list                   -- this class's teleports: { spell, world, north, west, uses, place, cast }
local kept                   -- the last answer: { gen, continent, north, west, hereNorth, hereWest, at, best, loose }
local gen = 0                -- bumps when the spells you know change
local put                    -- "Not now": what it was put off for

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

-- This class's teleports, from the data (none for most classes: the row is never asked for then).
local function List()
	if list then return list end
	list = {}
	local class = UnitClassBase("player")
	for spell, text in pairs(ns.data.teleports or {}) do
		local cls, world, north, west, uses = text:match("^(%u+)%^(%d+)%^([-%d.]+)%^([-%d.]+)%^(%d+)$")
		if cls == class then
			list[#list + 1] = { spell = spell, world = tonumber(world), north = tonumber(north), west = tonumber(west),
				uses = tonumber(uses) }
		end
	end
	table.sort(list, function(a, b) return a.spell < b.spell end)
	return list
end

-- Seconds of a journey, and whether it is known (not still being worked out, nor the walk reckoned instead).
-- Last, whether it stopped on its own time: asked again at the next fitting (R.Paused), not kept for LOOSE.
local function Seconds(from, to)
	local journey, state, paused = Shy.Way.Journey(from, to)
	paused = state == "working" and paused == true
	if paused and R.Paused then R.Paused() end
	if not journey then return nil, false, paused end
	return journey.seconds, state == nil, paused
end

-- The teleport that saves the most on the way to `lead`: { tele, saved, known }, or nil.
local function Work(lead)
	local here = Shy.Way.Place(W.continent, W.north, W.west)
	local to = Shy.Way.Place(lead.continent, lead.north, lead.west)
	local walked, walkKnown, paused = Seconds(here, to)
	if not walked then return nil, false, paused end
	local away = W.continent == lead.continent and W.Between(W.north, W.west, lead.north, lead.west) or nil
	local best, loose = nil, not walkKnown
	for _, tele in ipairs(List()) do
		-- (A landing on another world than what leads, or no nearer to it than you are, saves nothing: not asked.)
		if tele.world == lead.continent and C_SpellBook.IsSpellKnown(tele.spell)
			and (not away or W.Between(tele.north, tele.west, lead.north, lead.west) < away) then
			tele.place = tele.place or Shy.Way.Place(tele.world, tele.north, tele.west)
			if not tele.cast then
				local info = C_Spell.GetSpellInfo(tele.spell)
				tele.cast = info and (info.castTime or 0) / 1000 or 10
			end
			local jumped, known, stopped = Seconds(tele.place, to)
			if not known then loose = true end
			paused = paused or stopped
			local saved = jumped and walked - jumped - tele.cast
			if saved and known and walkKnown and (not best or saved > best.saved) then
				best = { tele = tele, saved = saved }
			end
		end
	end
	return best, loose, paused
end

-- The answer for `lead`, kept while it still holds.
local function Best(lead)
	local k = kept
	if k and k.gen == gen and k.forgotten == R.forgotten and k.continent == lead.continent and k.north == lead.north
		and k.west == lead.west and k.on == W.continent
		and W.Between(W.north, W.west, k.hereNorth, k.hereWest) <= REDO
		and not (k.loose and GetTime() - k.at >= LOOSE) and not k.paused then
		return k.best
	end
	local best, loose, paused = Work(lead)
	kept = { gen = gen, forgotten = R.forgotten, continent = lead.continent, north = lead.north, west = lead.west,
		on = W.continent, hereNorth = W.north, hereWest = W.west, at = GetTime(), best = best, loose = loose, paused = paused }
	return best
end

-- Using it, as a route errand with nowhere to go (R.AddErrand), or nil. (Teleport.Use: the same, for a test's lead.)
local function Use(lead)
	if #List() == 0 or not T.db.teleport.on or not ns.char or not W.Known() then return nil end
	if not (lead and lead.north and lead.continent) or lead.kind == "errand" then return nil end
	local best = Best(lead)
	if not best or best.saved < SAVES then return nil end
	local tele, what = best.tele, lead.who or "what comes next"
	if put == what or (tele.uses > 0 and C_Item.GetItemCount(tele.uses) == 0) then return nil end
	-- (Offered only where it beats the stone: the hearthstone's row is the short way otherwise.)
	local hearth = ns.Hearth
	if hearth and hearth.Plan then
		local plan, saved = hearth.Plan(lead)
		if plan == "use" and saved >= best.saved then return nil end
	end
	local name = C_Spell.GetSpellName(tele.spell) or "Teleport"
	local Minutes = hearth and hearth.Minutes or function(s) return ("%d min"):format(math.floor(s / 60 + 0.5)) end
	local uses = tele.uses > 0 and ("Uses a %s"):format(C_Item.GetItemNameByID(tele.uses) or "rune") or nil
	return {
		title = name,
		lines = { ("About %s sooner to %s"):format(Minutes(best.saved), what), uses },
		caption = "TELEPORT  \194\183  THE SHORT WAY",
		mark = "go",
		deed = { picture = "portal", text = ("Cast it  \194\183  %s sooner"):format(Minutes(best.saved)) },
		first = not Busy() or nil,
		route = true,            -- (Part of the way: it leads while it's the quicker one.)
		away = true,             -- (Whatever else goes first is done before it.)
		lands = { name = name, continent = tele.world, north = tele.north, west = tele.west },
		hint = "Cast " .. name,
		over = function(row) ns.Spec.KeyOver(row, nil, "teleport", false, tele.spell) end,
		click = function()
			if InCombatLockdown() then T:Print("can't teleport from the card in combat.") end
		end,
		tip = function(tip)
			tip:AddLine("Quicker than walking, flying or your hearthstone.", 0.6, 0.6, 0.6, true)
		end,
		menu = function(root)
			ns.NotNow(root, "for this trip", function()
				put = what
				ns.Refresh()
			end)
		end,
	}
end

-- A spell learned or lost: worked out again at the next fitting.
Shy:On("SHY_SPELLS", function() gen = gen + 1 end)

-- Whether your class has a teleport (its switch is in the errands' settings: Safety.lua).
-- (The time it saves comes from ShyWay's journeys: none without it.)
function Teleport.Has()
	return not Shy.Way.missing and #List() > 0
end

Teleport.Use = Use
if R and R.AddErrand then R.AddErrand("teleport", Use, "Using your teleport") end
