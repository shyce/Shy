-- Adds a step for a druid's or mage's teleport when it's the quickest way to your next stop, hearthstone included.
-- Clicking the row casts it (Spec.KeyOver). Data/Teleports.lua says where each one lands.
--
-- Time saved = journey from here - journey from the landing spot - cast time, all from ShyWay. The answer is cached
-- until the next stop changes, you walk REDO yards, R.Forget runs (a loading screen, for one) or your spells change.

local ADDON, ns = ...
local T = ns.T
local W, R = ns.World, ns.Route

local Teleport = {}
ns.Teleport = Teleport

T.defaults.teleport = { on = true }

local SAVES = 90             -- fewest seconds it must save
local REDO = 400             -- yards walked before the answer is recomputed
local LOOSE = 5              -- seconds to cache an answer while ShyWay is still working on a journey

local list                   -- this class's teleports: { spell, world, north, west, uses, place, cast }
local kept                   -- the cached answer (Best)
local gen = 0                -- goes up when your spells change
local put                    -- the stop you clicked "Not now" for

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

-- `uses` is the item a cast consumes, 0 for none.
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

-- Returns
--   seconds   nil if there's no journey yet
--   known     true if it's final, not an estimate
--   paused    true if ShyWay ran out of time this turn. R.Paused gets it asked again, so don't cache the answer.
local function Seconds(from, to)
	local journey, state, paused = Shy.Way.Journey(from, to)
	paused = state == "working" and paused == true
	if paused and R.Paused then R.Paused() end
	if not journey then return nil, false, paused end
	return journey.seconds, state == nil, paused
end

-- Returns the teleport that saves the most time on the way to `lead` ({ tele, saved }, or nil), then `loose` (some
-- journey isn't final) and `paused` (see Seconds).
local function Work(lead)
	local here = Shy.Way.Place(W.continent, W.north, W.west)
	local to = Shy.Way.Place(lead.continent, lead.north, lead.west)
	local walked, walkKnown, paused = Seconds(here, to)
	if not walked then return nil, false, paused end
	local away = W.continent == lead.continent and W.Between(W.north, W.west, lead.north, lead.west) or nil
	local best, loose = nil, not walkKnown
	for _, tele in ipairs(List()) do
		-- Skip one that lands on another continent or no closer than you are, without asking for a journey.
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

-- Work, cached.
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

-- The errand for R.AddErrand (see there for the fields), or nil. It has no place to walk to.
local function Use(lead)
	if #List() == 0 or not T.db.teleport.on or not ns.char or not W.Known() then return nil end
	if not (lead and lead.north and lead.continent) or lead.kind == "errand" then return nil end
	local best = Best(lead)
	if not best or best.saved < SAVES then return nil end
	local tele, what = best.tele, lead.who or "what comes next"
	if put == what or (tele.uses > 0 and C_Item.GetItemCount(tele.uses) == 0) then return nil end
	-- If the hearthstone saves as much, Hearth.lua offers that instead.
	local plan, saved = ns.Hearth.Plan(lead)
	if plan == "use" and saved >= best.saved then return nil end
	local name = C_Spell.GetSpellName(tele.spell) or "Teleport"
	local Minutes = ns.Hearth.Minutes
	local uses = tele.uses > 0 and ("Uses a %s"):format(C_Item.GetItemNameByID(tele.uses) or "rune") or nil
	return {
		title = name,
		lines = { ("About %s sooner to %s"):format(Minutes(best.saved), what), uses },
		caption = "TELEPORT  \194\183  THE SHORT WAY",
		mark = "go",
		deed = { picture = "portal", text = ("Cast it  \194\183  %s sooner"):format(Minutes(best.saved)) },
		first = not Busy() or nil,
		route = true,            -- can lead
		away = true,             -- goes after the other errands that lead, since you leave the area
		lands = { name = name, continent = tele.world, north = tele.north, west = tele.west },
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

Shy:On("SHY_SPELLS", function() gen = gen + 1 end)

-- Whether the setting applies: your class has a teleport, and ShyWay is on to time journeys.
function Teleport.Has()
	return not Shy.Way.missing and #List() > 0
end

Teleport.Use = Use           -- for tests
R.AddErrand("teleport", Use, "Using your teleport")
