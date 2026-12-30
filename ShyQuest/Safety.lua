-- Warnings that keep you alive. No sounds, no chat.
--
--   Danger      In careful play (the hardcore route or a hardcore realm), the card names hostile elites, rares and
--               much higher creatures near your next step.
--   Low health  An alert under your character with the best healing item you carry. Your health is a secret value,
--               so the alert's opacity comes from a curve the game evaluates.
--   Breath and  An alert that counts down (the game's mirror timers). It starts as a warning and turns urgent when
--   fatigue     there's little left.
--
-- In careful play the alerts also come sooner. This file also adds the settings for the route's errands.

local ADDON, ns = ...
local T = ns.T
local D, L, W = ns.Data, ns.Log, ns.World

local Safety = {}
ns.Safety = Safety

T.defaults.safety = { on = true }    -- the alerts

-- CAREFUL is the value in careful play.
local UNITS = 9999                         -- a map's width and height in the spawn data
local REACH, REACH_CAREFUL = 120, 200      -- yards from the next step
local STEEP_CAREFUL = 4                    -- a normal creature this many levels above you is dangerous
Safety.STEEP = 5
Safety.SPAN = 5                            -- see Threat
local NAMED = 1                            -- creatures named in the note; the rest are counted
local LOW, LOW_CAREFUL = 0.35, 0.5         -- share of health where the alert is fully visible
local FADE = 0.1                           -- share of health above that where it starts to appear
local COMING, COMING_CAREFUL = 40, 60      -- seconds of breath left: warning
local BREATH = Shy.Theme.SIGN.breath
local AIR, AIR_CAREFUL = 20, 30            -- seconds of breath or fatigue left: urgent

function Safety.Careful()
	return T.db.guide.hardcore == true or C_GameRules.IsHardcoreActive()
end

-- Danger near the next step

local maps = {}              -- map -> { { npc, north, west }, ... }, hostile spawns (OnMap)

-- NPCs with a title or a quest are friendly to someone, so they don't count.
local function Hostile(npc)
	if npc.title or (npc.gives and npc.gives[1]) or (npc.takes and npc.takes[1]) then return false end
	return npc.side == "" or not L.Friendly(npc)
end

-- A map's corner and size in world yards: north, west, and the signed change across it.
local function Rect(map)
	local continent, n0, w0 = W.ToWorld(map, 0, 0)
	local _, n1, w1 = W.ToWorld(map, UNITS, UNITS)
	if not continent or not n1 then return nil end
	return n0, w0, n1 - n0, w1 - w0
end

-- Every hostile spawn on a map, cached. `cells` in the list is a grid for Round: "row:column" -> spawn indexes.
local function OnMap(map)
	local list = maps[map]
	if list then return list end
	list = {}
	maps[map] = list
	local n0, w0, dn, dw = Rect(map)
	if not n0 then return list end
	local pattern = "[%^;]" .. map .. "[@ah:]"
	for id, text in D.Each("npcs", pattern, true) do
		if text:find(pattern) then
			local npc = D.Npc(id)
			if npc and npc.maxLevel > 0 and Hostile(npc) then
				for _, place in ipairs(D.Ground(npc)) do
					if place.map == map and not place.dungeon then
						local points = place.points
						for i = 1, #points - 1, 2 do
							list[#list + 1] = { npc = npc, north = n0 + dn * points[i + 1] / UNITS, west = w0 + dw * points[i] / UNITS }
						end
					end
				end
			end
		end
	end
	local cells = {}
	for index, spawn in ipairs(list) do
		local key = math.floor(spawn.north / REACH_CAREFUL) .. ":" .. math.floor(spawn.west / REACH_CAREFUL)
		local cell = cells[key]
		if not cell then
			cell = {}
			cells[key] = cell
		end
		cell[#cell + 1] = index
	end
	list.cells = cells
	return list
end

-- The spawns in the nine grid cells around a place, in list order. That covers everything within REACH_CAREFUL yards.
local function Round(list, north, west)
	local out = {}
	if not list.cells then return out end
	local row, column = math.floor(north / REACH_CAREFUL), math.floor(west / REACH_CAREFUL)
	for dn = -1, 1 do
		for dw = -1, 1 do
			for _, index in ipairs(list.cells[(row + dn) .. ":" .. (column + dw)] or {}) do out[#out + 1] = index end
		end
	end
	table.sort(out)
	for i, index in ipairs(out) do out[i] = list[index] end
	return out
end

-- Returns { kind, why, above } if the creature is dangerous. `kind` is "" for a normal creature that's only much
-- higher than you. `above` is how many levels higher.
local function Threat(npc, careful)
	local danger = ns.Hover and ns.Hover.Danger and ns.Hover.Danger(npc.id)
	-- A level range wider than SPAN (7 to 30, say) is a guess in the data, so use its low end.
	local level = npc.maxLevel
	if npc.minLevel and level - npc.minLevel > Safety.SPAN then level = npc.minLevel end
	local above = level - L.Level()
	if not danger and above >= (careful and STEEP_CAREFUL or Safety.STEEP) then
		danger = { kind = "", why = ("%d levels above you"):format(above) }
	end
	if danger then danger.above = above end
	return danger
end

-- Dangerous creatures near a place, worst first: { { npc, danger } }.
function Safety.Near(map, north, west, careful)
	local reach, found, seen = careful and REACH_CAREFUL or REACH, {}, {}
	for _, spawn in ipairs(Round(OnMap(map), north, west)) do
		local npc = spawn.npc
		local apart = not seen[npc] and W.Between(north, west, spawn.north, spawn.west)
		if apart and apart <= reach then
			local danger = Threat(npc, careful)
			-- A normal creature always uses the shorter REACH.
			if danger and (danger.kind ~= "" or apart <= REACH) then
				seen[npc] = true
				found[#found + 1] = { npc = npc, danger = danger }
			end
		end
	end
	table.sort(found, function(a, b)
		local ae, be = a.danger.kind ~= "", b.danger.kind ~= ""
		if ae ~= be then return ae end
		if a.danger.above ~= b.danger.above then return a.danger.above > b.danger.above end
		return a.npc.name < b.npc.name
	end)
	return found
end

-- Hostile creatures along a path that keep(npc) accepts, each once, in the order you'd meet them.
--   places   the path, in Data.lua's places format
--   reach    yards from the path, REACH_CAREFUL at most (see Round)
function Safety.Along(places, reach, keep)
	local found, seen = {}, {}
	local function Look(map, north, west)
		for _, spawn in ipairs(Round(OnMap(map), north, west)) do
			local npc = spawn.npc
			if not seen[npc] and W.Between(north, west, spawn.north, spawn.west) <= reach and keep(npc) then
				seen[npc] = true
				found[#found + 1] = npc
			end
		end
	end
	for _, place in ipairs(places) do
		local points, last = place.points, nil
		for i = 1, #points - 1, 2 do
			local continent, north, west = W.ToWorld(place.map, points[i], points[i + 1])
			if continent and north then
				-- Check every `reach` yards so nothing between two points is missed.
				local steps = last and math.max(1, math.ceil(W.Between(last[1], last[2], north, west) / reach)) or 1
				for step = last and 1 or steps, steps do
					local share = step / steps
					Look(place.map, last and last[1] + (north - last[1]) * share or north, last and last[2] + (west - last[2]) * share or west)
				end
				last = { north, west }
			end
		end
	end
	return found
end

local said = {}              -- the last note, cached: { key, text }

local function Note(stop)
	if not T.db.hover.careful or stop.kind == "errand" or not stop.map or not stop.north then return nil end
	local careful = Safety.Careful()
	if not careful then return nil end
	local key = ("%d:%d:%d:%d:%s"):format(stop.map, stop.x or 0, stop.y or 0, L.Level(), tostring(careful))
	if said.key ~= key then
		local near = Safety.Near(stop.map, stop.north, stop.west, careful)
		local text
		if #near > 0 then
			local first = near[1]
			text = ("Careful: %s, %s"):format(first.npc.name, first.danger.why)
			if #near > NAMED then text = ("%s, and %d more"):format(text, #near - NAMED) end
		end
		said = { key = key, text = text }
	end
	if said.text then return said.text, nil, "kill" end
end

-- The alerts

local HEALTH, AIR_ALARM = "shyquest.health", "shyquest.air"   -- Shy.Alarm ids
local curve, curveFor        -- curveFor: whether it was made for careful play
local pick                   -- the healing item in the alert: { id, icon, name, def }
-- The running breath and fatigue timers, by name: { name, label, max, scale, first }. Both can run at once.
local timers = {}
local TIMED = { BREATH = true, EXHAUSTION = true }   -- Feign Death has a mirror timer too

-- Health to opacity: 1 when low, 0 when healthy.
local function Curve()
	local careful = Safety.Careful()
	if curve and curveFor == careful then return curve end
	local low = careful and LOW_CAREFUL or LOW
	curve, curveFor = C_CurveUtil.CreateCurve(), careful
	curve:SetType(Enum.LuaCurveType.Linear)
	curve:AddPoint(0, 1)
	curve:AddPoint(low, 1)
	curve:AddPoint(low + FADE, 0)
	curve:AddPoint(1, 0)
	return curve
end

-- Your health from 0 to 1. It's a secret value: pass it on, don't read it.
local whole
local function Whole()
	if not whole then
		whole = C_CurveUtil.CreateCurve()
		whole:SetType(Enum.LuaCurveType.Linear)
		whole:AddPoint(0, 0)
		whole:AddPoint(1, 1)
	end
	return UnitHealthPercent("player", true, whole)
end

-- Item ids: healthstones, then potions, then bandages, strongest first in each. Bandages are ranked by item id.
local healing
local function Healing()
	if healing then return healing end
	local stones, potions, bandages = {}, {}, {}
	for id in pairs(ns.data.stones or {}) do stones[#stones + 1] = { id = id, amount = ns.data.stones[id] } end
	for id in pairs(ns.data.supplies or {}) do
		local item = ns.Supplies and ns.Supplies.Item(id)
		if item and item.potion and item.heal > 0 then potions[#potions + 1] = { id = id, amount = item.heal } end
	end
	for _, text in pairs(ns.data.aid or {}) do
		local kind, item = text:match("^(%a)%^(%d+)")
		if kind == "b" then bandages[#bandages + 1] = { id = tonumber(item), amount = tonumber(item) } end
	end
	healing = {}
	for _, list in ipairs({ stones, potions, bandages }) do
		table.sort(list, function(a, b) return a.amount > b.amount end)
		for _, each in ipairs(list) do healing[#healing + 1] = each.id end
	end
	return healing
end

local function Ready(id)
	local start, duration = C_Item.GetItemCooldown(id)
	-- Up to 1.5 seconds is just the global cooldown.
	return not start or start == 0 or (duration or 0) <= 1.5
end

-- The healing items you carry, best first. Cached until your bags change, because Health runs on every UNIT_HEALTH.
local carried
function Safety.Carried()
	if not carried then
		carried = {}
		for _, id in ipairs(Healing()) do
			if C_Item.GetItemCount(id) > 0 then carried[#carried + 1] = id end
		end
	end
	return carried
end

-- The best usable item, preferring one that's off cooldown.
function Safety.Pick()
	local later
	for _, id in ipairs(Safety.Carried()) do
		if C_Item.IsUsableItem(id) then
			if Ready(id) then return id end
			later = later or id
		end
	end
	return later
end

local function Shown()
	return T.db.safety.on and not UnitIsDeadOrGhost("player")
end

-- The low health alert is up whenever you carry a healing item. Addons can't test health, so the curve keeps it
-- invisible until you're low.
local function Health()
	local Alarm = Shy.Alarm
	local id = Shown() and Safety.Pick() or nil
	if not id then
		Alarm.Clear(HEALTH)
		return
	end
	if not pick or pick.id ~= id then
		pick = { id = id, icon = C_Item.GetItemIconByID(id), name = C_Item.GetItemNameByID(id) or "" }
	end
	local count = C_Item.GetItemCount(id)
	-- Reuse one table: this runs on every health change.
	local def = pick.def
	if not def then
		def = { priority = 10, title = "LOW HEALTH", alpha = function() return UnitHealthPercent("player", true, Curve()) end }
		pick.def = def
	end
	def.under, def.icon, def.dim, def.right, def.share = pick.name, pick.icon, not Ready(id), count > 1 and tostring(count) or nil, Whole()
	Alarm.Raise(HEALTH, def)
end

local function Seconds(each)
	-- `first` is the value from the start event. GetMirrorTimerProgress may not have one yet at that point.
	local left = each.first or GetMirrorTimerProgress(each.name)
	if left == nil then return nil end
	return left / 1000
end

-- The breath and fatigue alert. With both timers running, it shows the one with less time left.
local function Air()
	local Alarm = Shy.Alarm
	local careful = Safety.Careful()
	local coming = careful and COMING_CAREFUL or COMING
	local lowest, left
	for name, each in pairs(timers) do
		local seconds = each.scale < 0 and Seconds(each)
		-- Fatigue warns as soon as it starts to drain.
		if seconds and (name ~= "BREATH" or seconds <= coming) and (not left or seconds < left) then lowest, left = each, seconds end
	end
	if not (lowest and Shown()) then
		Alarm.Clear(AIR_ALARM)
		return
	end
	local breath = lowest.name == "BREATH"
	local urgent = left <= (careful and AIR_CAREFUL or AIR)
	-- The alert's bar is full when it first shows.
	local span = breath and coming or lowest.max / 1000
	Alarm.Raise(AIR_ALARM, {
		priority = 20, warn = not urgent, fly = urgent, covers = lowest.name, title = lowest.label or "",
		sign = breath and "breath" or nil, color = breath and BREATH or nil,
		right = ("%ds"):format(math.max(0, math.ceil(left))),
		share = math.max(0, math.min(1, left / span)),
	})
end

local built = false          -- true from login on

function Safety.Apply()
	if not built then return end
	Air()
	Health()
end

-- Updates the countdown while a timer runs.
local WATCH = 0.1            -- seconds between updates
local watch
local function Watch()
	Air()
	return next(timers) ~= nil
end

-- `paused` is 0 or 1. A paused timer has scale 0, so Air skips it.
local function Start(name, first, maxValue, scale, paused, label)
	if not TIMED[name] then return end
	timers[name] = { name = name, label = label or name, max = math.max(1, maxValue or 1),
		scale = paused and paused > 0 and 0 or scale or -1, first = first }
end

-- Timers already running after a /reload or a loading screen: MIRROR_TIMER_START doesn't fire for them again.
local MIRRORS = 3            -- how many mirror timers the game has
local function Running()
	wipe(timers)
	for i = 1, MIRRORS do
		local name, _, maxValue, scale, paused, label = GetMirrorTimerInfo(i)
		-- Without `first`, as the value here is what the timer started from, not what's left.
		Start(name, nil, maxValue, scale, paused, label)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:SetScript("OnEvent", Shy.Clocked("safety: an event", function(self, event, name, value, maxValue, scale, paused, label)
	if event == "PLAYER_LOGIN" then
		built = true
		watch = watch or Shy.Driver(self, "safety: air counting down", Watch, nil, WATCH)
		for _, each in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
			"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "MIRROR_TIMER_START", "MIRROR_TIMER_STOP", "MIRROR_TIMER_PAUSE" }) do
			self:RegisterEvent(each)
		end
		self:RegisterUnitEvent("UNIT_HEALTH", "player")
		self:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
		Safety.Apply()
		return
	end
	if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
		Health()
		return
	end
	if event == "BAG_UPDATE_DELAYED" then carried = nil end
	if event == "PLAYER_ENTERING_WORLD" then
		Running()
	elseif event == "MIRROR_TIMER_START" then
		Start(name, value, maxValue, scale, paused, label)
	elseif event == "MIRROR_TIMER_STOP" then
		if name then timers[name] = nil end
	elseif event == "MIRROR_TIMER_PAUSE" then
		local each = timers[name]
		if each then each.scale = value and value > 0 and 0 or -1 end
	end
	if watch and (event == "PLAYER_ENTERING_WORLD" or event:find("^MIRROR_TIMER")) then
		if next(timers) then watch:Wake() else watch:Rest() end
	end
	Air()
	for _, each in pairs(timers) do each.first = nil end
	Health()
end))

ns.OnApply(function() Safety.Apply() end)

ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Note)

-- Settings. Most belong to other files and are listed here together.
local function Petted()
	local _, class = UnitClass("player")
	return class == "HUNTER" or class == "WARLOCK"
end
-- For settings with nothing on screen to redraw.
local function AtUse() end

T:Settings({
	{ section = "On the road" },
	{ key = "safety.on", label = "Health and breath alerts", words = "healthstone potion bandage drowning",
		desc = "Low on health, your healthstone, potion or bandage shows under your character. Low on breath, a warning counts it down." },

	{ section = "Stops added for you" },
	{ key = "flights.on", label = "Flight paths", words = "errand flight master",
		shown = function() return not Shy.Way.missing end,
		desc = "A flight master you haven't met becomes a stop when it's on your way." },
	{ key = "hearth.on", label = "Hearthstone", words = "errand inn",
		desc = "Hearthing becomes a step when it saves you time." },
	{ key = "teleport.on", label = "Class teleports", words = "errand teleport moonglade portal",
		shown = function() return ns.Teleport ~= nil and ns.Teleport.Has() end,
		desc = "Your class's teleport becomes a step when it gets you there sooner." },
	{ key = "train.on", label = "Class trainer", words = "errand spells",
		desc = "Your trainer becomes a stop when you have spells to learn." },
	{ key = "weapons.on", label = "Weapon master", words = "errand skill",
		desc = "A weapon master becomes a stop when there's a weapon to learn." },
	{ key = "stash.take", label = "Bank and mailbox", words = "errand quest items",
		desc = "Your bank or mailbox becomes a stop when it holds something a quest needs." },
	{ key = "stash.away", label = "Store for later", words = "errand bank deposit",
		desc = "A bank on your way becomes a stop when you carry something you won't need for a while." },
	{ key = "bags.sell", label = "Sell or drop", words = "errand vendor full bags space",
		desc = "A nearby vendor becomes a stop when your bags are nearly full." },
	{ key = "classQuests.on", label = "Class quests", words = "errand spells",
		desc = "Quests that teach your class a spell become stops." },
	{ key = "camp.on", label = "Campfires and cooking", words = "errand boat",
		desc = "Reminds you to sit by campfires, and to cook on boat rides." },
	{ key = "pets.on", label = "Your pet", words = "errand hunter warlock beast training", shown = Petted,
		desc = "Your pet's trainer, its new skills and your class's pet quests become stops." },
	{ key = "pets.lead", label = "Pet quests first", words = "errand hunter warlock", shown = Petted, sub = true,
		enabled = function() return T.db.pets.on end,
		apply = function()
			ns.Apply()
			if T.db.pets.lead then ns.Pets.Lead() end
		end,
		desc = "Your class's pet quests come before your other quests." },
	{ key = "legacy.on", label = "Legacy points", words = "suggestion",
		desc = "The quest window tells you when you have Legacy points to spend." },
	{ key = "bags.room", label = "What to drop", words = "suggestion full bags space",
		desc = "If you have no room for a quest item, the quest window suggests something to drop." },
	{ key = "death.quotes", label = "Death quotes", words = "die dead body",
		desc = "The quest window shows a quote each time you die." },

	{ section = "Done for you" },
	{ key = "supplies.auto", label = "Buy what you need", words = "vendor auto buy food water reagents", apply = AtUse,
		desc = "Opening a vendor buys what your quests need and the food, water and reagents you're short on. Hold Shift to skip it." },
	{ key = "stash.auto", label = "Take quest items out", words = "bank withdraw",
		desc = "Opening your bank takes out what your quests need. Hold Shift to skip it." },
	{ key = "stash.autoAway", label = "Store what can wait", words = "bank deposit",
		desc = "Opening your bank also puts away what no quest needs for a while. Hold Shift to skip it." },
})
