-- A farming session: counts loot, coin, kills and catches, and runs the clock.
--
-- States:
--   ready     you picked something to farm but haven't started. Nothing counts
--   running   everything counts. The clock can still be stopped: until your first loot, kill or cast, and after
--             T.db.idle minutes without one. The next one starts it
--   paused    by you, or because you left where you farm. Nothing counts
-- Looting while it isn't running asks you to start (Card.Nudge).
--
-- You can farm nothing in particular, a creature (s.mob), an item (s.want), or one item from one creature (both).
-- All loot counts either way.
--
--   ns.char.session = {
--     state, why        why it's paused: "hand" | "left"
--     began, last       when it started, and when you last did something (time())
--     banked, since     seconds counted before the clock last started, and when that was (nil: stopped)
--     map               where it started (map ID)
--     items, coin       { [item] = count }, copper looted
--     kills, corpses    kills that gave experience, and corpses looted
--     catches, casts, escaped
--     mobs              { [creature] = { name, corpses, items } }
--     want              { item, goal, done = you've reached the goal }
--     mob               { npc, name }
--     ask               you've been asked to start and haven't answered
--   }
--   ns.char.history     past sessions, newest first (S.Stop has the fields)

local ADDON, ns = ...
local T = ns.T
local P = ns.Prices

local S = {}
ns.Session = S

local K = {
	HISTORY = 20,     -- past sessions kept
	CORPSES = 400,    -- looted corpses remembered (see `counted`)
	CAST = 40,        -- seconds a catch can come after its cast
	TICK = 5,         -- seconds between idle checks
	FEW = 3,          -- corpses needed to show odds
}

-- Time

local function Now() return time() end

function S.Current() return ns.char and ns.char.session end

function S.Seconds(s)
	s = s or S.Current()
	if not s then return 0 end
	return s.banked + (s.since and math.max(0, Now() - s.since) or 0)
end

-- Whether loot counts. The clock may be stopped: S.Running tells that.
local function Counting(s) return s ~= nil and s.state == "running" end
S.Counting = Counting

-- Call when you did something: notes the time, and starts the clock if it was stopped.
local function Touch(s)
	s.last = Now()
	if not s.since and s.state == "running" then s.since = s.last end
end

-- Stops the clock, as of `at` (now if nil).
local function Bank(s, at)
	if s.since then s.banked = s.banked + math.max(0, (at or Now()) - s.since) end
	s.since = nil
end

-- Stops the clock if you've been idle too long, as of the last thing you did. Returns whether it did.
local function Idle(s)
	local idle = (T.db.idle or 0) * 60
	if not s.since or idle <= 0 then return false end
	if Now() - s.last < idle then return false end
	Bank(s, s.last)
	return true
end

-- Whether the clock is running.
function S.Running(s)
	s = s or S.Current()
	return s ~= nil and s.since ~= nil
end

function S.State(s)
	s = s or S.Current()
	return s and s.state or nil
end

function S.Kind(s)
	s = s or S.Current()
	if s and s.catches > 0 and s.catches >= s.corpses then return "fishing" end
	return "grind"
end

-- Grey creatures give no experience, so corpses can outnumber counted kills.
function S.Kills(s)
	return math.max(s.kills, s.corpses)
end

-- Whether anything has counted yet. Until then the window offers Start, and closing it saves nothing.
local LEAST = 60   -- seconds on the clock that count as used
function S.Used(s)
	s = s or S.Current()
	if not s then return false end
	return next(s.items) ~= nil or s.coin > 0 or s.kills > 0 or s.corpses > 0 or s.catches > 0 or S.Seconds(s) >= LEAST
end

-- From ShyQuest's data, or from when you looted one.
local function CreatureName(npc)
	local quest = Shy.addons.Quest
	local who = quest and quest.Npc and quest:Npc(npc)
	if who and who.name then return who.name end
	local seen = T.db.seen[npc]
	return seen and seen.name or nil
end
S.CreatureName = CreatureName

-- Returns what you farm: { kind = "any" | "mob" | "item", key, item, npc, name, icon }.
-- key: ShyQuest's name for the farm. An item's ID, or "n" and a creature's (its FarmKey).
function S.Farmed(s)
	s = s or S.Current()
	local mob, want = s and s.mob, s and s.want
	local item = want and want.item
	if mob then
		return { kind = "mob", key = "n" .. mob.npc, npc = mob.npc, item = item, name = mob.name or CreatureName(mob.npc),
			icon = item and C_Item.GetItemIconByID(item) or nil }
	end
	if item then
		return { kind = "item", key = item, item = item, name = C_Item.GetItemNameByID(item), icon = C_Item.GetItemIconByID(item) }
	end
	return { kind = "any" }
end

-- Worth

-- Coin and loot at current prices, in copper.
function S.Value(s)
	s = s or S.Current()
	if not s then return 0 end
	local total = s.coin
	for item, n in pairs(s.items) do
		total = total + n * (P.Value(item) or 0)
	end
	return total
end

-- nil in the first minute.
function S.PerHour(s)
	local seconds = S.Seconds(s)
	if seconds < 60 then return nil end
	return S.Value(s) * 3600 / seconds
end

-- Returns "60%" from half up, "1 in 3" below that, or nil with too few tries.
function S.Odds(drops, tries)
	if not tries or tries < K.FEW or not drops or drops <= 0 then return nil end
	local chance = drops / tries
	if chance >= 0.5 then return ("%d%%"):format(math.floor(chance * 100 + 0.5)) end
	return ("1 in %d"):format(math.floor(1 / chance + 0.5))
end

-- Returns how the item you farm is going, or nil without one: { item, goal,
--   got, have    looted this session, and in your bags
--   left, eta    how many to go to the goal, and the seconds that should take
--   rate, odds   how many an hour, and how often it drops (S.Odds) }
-- Odds only count creatures that have dropped it for you, now or before. With none, your catches.
function S.Wanted(s)
	s = s or S.Current()
	local want = s and s.want
	if not want then return nil end
	local item = want.item
	local got = s.items[item] or 0
	local drops, tries = 0, 0
	local seen = T.db.seen
	for creature, mob in pairs(s.mobs) do
		local ever = seen[creature]
		if (mob.items[item] or 0) > 0 or (ever and ever.i[item]) then
			drops, tries = drops + (mob.items[item] or 0), tries + mob.corpses
		end
	end
	if tries == 0 and s.catches > 0 then drops, tries = got, s.catches end
	local seconds = S.Seconds(s)
	local rate = seconds >= 60 and got * 3600 / seconds or nil
	local have = C_Item.GetItemCount(item, false)
	local left = want.goal and math.max(0, want.goal - have) or nil
	return { item = item, got = got, have = have, goal = want.goal, left = left, rate = rate,
		odds = S.Odds(drops, tries), eta = (left and left > 0 and rate and rate > 0) and left * 3600 / rate or nil }
end

-- Returns the creatures you've looted an item from, in any session, most corpses first.
function S.Drops(item)
	local out = {}
	for creature, mob in pairs(T.db.seen) do
		local n = mob.i[item]
		if n then out[#out + 1] = { creature = creature, name = mob.name, drops = n, corpses = mob.n } end
	end
	table.sort(out, function(a, b)
		if a.corpses ~= b.corpses then return a.corpses > b.corpses end
		return a.creature < b.creature
	end)
	return out
end

-- Finds an item looted this session by its name.
function S.Named(text)
	text = text:lower()
	local s = S.Current()
	for item in pairs(s and s.items or {}) do
		local name = C_Item.GetItemNameByID(item)
		if name and name:lower() == text then return item end
	end
end

-- Starting and stopping

local function New(state)
	local now = Now()
	return { state = state, began = now, banked = 0, since = state == "running" and now or nil, last = now,
		map = C_Map.GetBestMapForUnit("player"), items = {}, coin = 0, kills = 0, corpses = 0, catches = 0, casts = 0,
		escaped = 0, mobs = {} }
end

local counted = {}   -- GUIDs of looted corpses, oldest first, so skinning one doesn't count it twice

-- Starts a session, or the one there is.
function S.Begin()
	local s = S.Current()
	if s then
		S.Go()
		return s
	end
	ns.char.session = New("running")
	ns.Changed("start")
	return ns.char.session
end

-- Starts a ready or paused session.
function S.Go()
	local s = S.Current()
	if not s or s.state == "running" then return end
	local first = s.state == "ready"
	s.state, s.why, s.ask = "running", nil, nil
	if first then s.began, s.map = Now(), C_Map.GetBestMapForUnit("player") or s.map end
	Touch(s)
	ns.Changed(first and "start" or "go")
end

-- Picks the item to farm (nil: none), and keeps the creature. Without a session, makes a ready one.
-- goal: how many you want in your bags.
function S.Want(item, goal)
	local s = S.Current()
	if not s then
		s = New("ready")
		ns.char.session = s
	end
	s.want = item and { item = item, goal = goal } or nil
	s.ask = nil
	if item then
		P.Facts(item)
		if ns.Stats then ns.Stats.Farmed(item, goal) end
	end
	ns.Changed("want")
end

-- Picks both the creature and the item to farm. Either can be nil.
function S.Target(npc, item, goal)
	local s = S.Current()
	if not s then
		s = New("ready")
		ns.char.session = s
	end
	s.mob = npc and { npc = npc, name = CreatureName(npc) } or nil
	-- An unused session goes back to ready, so loot on the way there doesn't start it.
	if (npc or item) and s.state == "running" and not S.Used(s) then
		Bank(s)
		s.state = "ready"
	end
	S.Want(item, goal)
end

-- on: nil toggles. why: "hand" by default, or "left", which ends when you come back (Box.lua's OnGround).
function S.Pause(on, why)
	local s = S.Current()
	if not s then return end
	if on == nil then on = s.state == "running" end
	if on and s.state == "running" then
		Bank(s)
		s.state, s.why = "paused", why or "hand"
		ns.Changed("pause")
	elseif not on then
		S.Go()
	end
end

-- Returns the item that came to the most: { item, n }, or nil. items: { [item] = count }.
function S.Best(items)
	local best, most
	for item, n in pairs(items) do
		local worth = n * (P.Value(item) or 0)
		if not most or worth > most then best, most = { item = item, n = n }, worth end
	end
	return best
end

-- Ends the session and puts an empty one in its place, so the window stays open. It's saved at current prices, unless
-- nothing was looted.
function S.Stop()
	local s = S.Current()
	if not s then return end
	Idle(s)
	Bank(s)
	local seconds, value = S.Seconds(s), S.Value(s)
	local kept = { began = s.began, seconds = seconds, value = value, coin = s.coin, kills = S.Kills(s), corpses = s.corpses,
		catches = s.catches, map = s.map, want = s.want and s.want.item, mob = s.mob and s.mob.npc, kind = S.Kind(s), items = s.items }
	ns.char.session = nil
	ns.char.last = nil
	local saved = next(s.items) ~= nil or s.coin > 0
	if saved then
		table.insert(ns.char.history, 1, kept)
		for i = #ns.char.history, K.HISTORY + 1, -1 do ns.char.history[i] = nil end
	end
	ns.Changed("stop")
	local fresh = New("running")
	fresh.since = nil
	ns.char.session = fresh
	ns.Changed("start")
	if saved and ns.Card and ns.Card.Summary then ns.Card.Summary(kept) end
end

-- Makes sure there's a session, for opening the window. A new one's clock waits for the first thing you do.
function S.Wait()
	local s = S.Current()
	if s then return s end
	s = New("running")
	s.since = nil
	ns.char.session = s
	ns.Changed("start")
	return s
end

-- Removes the session without saving it.
function S.Drop()
	if not S.Current() then return end
	ns.char.session = nil
	ns.Changed("stop")
end

-- Starts the clock now, whatever state the session is in.
function S.Clock()
	local s = S.Current()
	if not s then return end
	if s.state ~= "running" then return S.Go() end
	Touch(s)
	ns.Changed("go")
end

function S.History() return ns.char.history end

local function Nudge(s)
	if not s or Counting(s) then return end
	if ns.Card and ns.Card.Nudge then ns.Card.Nudge(s.state) end
end

-- Looting

local loot = { open = false, slots = {}, fishing = false, money = 0, credited = false }

-- Returns the GUID, creature ID and name of the corpse you're looting, or nil for anything else. It's a guess: the
-- first dead creature you target, point at or face with the interact key ("softinteract").
local CORPSE_UNITS = { "target", "mouseover", "softinteract" }
local function Corpse()
	for _, unit in ipairs(CORPSE_UNITS) do
		local guid = UnitGUID(unit)
		if guid and not issecretvalue(guid) then
			local dead = UnitIsDead(unit)
			if not issecretvalue(dead) and dead then
				local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
				if kind == "Creature" then
					local name = UnitName(unit)
					if issecretvalue(name) then name = nil end
					return guid, tonumber(id), name
				end
			end
		end
	end
end

-- Counts a corpse the first time you loot it. T.db.seen counts it even without a session.
local function NewCorpse(s, guid, creature, name)
	for _, seen in ipairs(counted) do
		if seen == guid then return false end
	end
	counted[#counted + 1] = guid
	if #counted > K.CORPSES then table.remove(counted, 1) end
	local book = T.db.seen[creature]
	if not book then
		book = { name = name, n = 0, i = {} }
		T.db.seen[creature] = book
	end
	book.n = book.n + 1
	book.name = book.name or name
	ns.Worth.Seen(creature)
	if not Counting(s) then return true end
	s.corpses = s.corpses + 1
	local mob = s.mobs[creature]
	if not mob then
		mob = { name = name, corpses = 0, items = {} }
		s.mobs[creature] = mob
	end
	mob.corpses = mob.corpses + 1
	mob.name = mob.name or name
	return true
end

-- Fishing spells are learned rather than listed: a channeled spell followed by fishing loot must be one. After that,
-- casting it starts a session.
local lastCast
local function Learn()
	if lastCast and Now() - lastCast.at <= K.CAST then T.db.fishSpells[lastCast.spell] = true end
end

-- Starts a session if there's none (T.db.fishing) or it's ready. A paused one stays paused.
local function Fishing()
	local s = S.Current()
	if not s then
		if T.db.fishing then S.Begin() end
	elseif s.state == "ready" then
		S.Go()
	end
	return S.Current()
end

-- Notes what's in the loot window. Items count when their slot clears, since that's when you got them.
-- LOOT_READY can fire twice for one window, so `credited` makes sure the corpse counts once.
local function Ready()
	wipe(loot.slots)
	loot.open = true
	loot.money = GetMoney()
	loot.fishing = IsFishingLoot() == true
	loot.guid, loot.creature, loot.name = nil, nil, nil
	if loot.fishing then
		Learn()
		Fishing()
	else
		loot.guid, loot.creature, loot.name = Corpse()
	end
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == Enum.LootSlotType.Item then
			local link = GetLootSlotLink(slot)
			if link and not issecretvalue(link) then
				local item = tonumber(link:match("item:(%d+)"))
				local _, _, quantity = GetLootSlotInfo(slot)
				if item then loot.slots[slot] = { item = item, n = (not issecretvalue(quantity) and quantity) or 1 } end
			end
		end
	end
	if loot.credited then return end
	loot.credited = true
	local s = S.Current()
	if loot.guid then NewCorpse(s, loot.guid, loot.creature, loot.name) end
	if not s then return end
	if not Counting(s) then
		-- When paused, any loot asks you to go on. When ready, only the item you farm does.
		local want = s.want and s.want.item
		if s.state == "paused" then
			if GetNumLootItems() > 0 then Nudge(s) end
		else
			for _, slot in pairs(loot.slots) do
				if slot.item == want then Nudge(s) end
			end
		end
		return
	end
	Touch(s)
	if loot.fishing then s.catches = s.catches + 1 end
	ns.Changed("loot")
end

-- You took what was in a slot. T.db.seen counts it even without a session.
local function Cleared(slot)
	local taken = loot.slots[slot]
	if not taken then return end
	loot.slots[slot] = nil
	local item, n = taken.item, taken.n
	if loot.creature then
		local book = T.db.seen[loot.creature]
		if book then
			book.i[item] = (book.i[item] or 0) + n
			ns.Worth.Seen(loot.creature)
		end
	end
	local s = S.Current()
	if not Counting(s) then return end
	s.items[item] = (s.items[item] or 0) + n
	ns.lastLoot = item
	if loot.creature then
		local mob = s.mobs[loot.creature]
		if mob then mob.items[item] = (mob.items[item] or 0) + n end
	end
	P.Facts(item)
	Touch(s)
	ns.Changed("loot")
end

-- Tells you once when you have as many as you wanted.
local function Bags()
	local s = S.Current()
	local want = s and s.want
	if not (want and want.goal) or want.done or not Counting(s) then return end
	if C_Item.GetItemCount(want.item, false) >= want.goal then
		want.done = true
		if ns.Card and ns.Card.Reached then ns.Card.Reached(want.item, want.goal) end
		ns.Changed("goal")
	end
end
S.Bags = Bags

local function Closed()
	loot.open, loot.credited = false, false
	wipe(loot.slots)
end

-- Money only counts while a loot window is open, to leave out vendors, mail and quests.
local function Money()
	local now = GetMoney()
	local gained = now - loot.money
	loot.money = now
	local s = S.Current()
	if not (loot.open and Counting(s)) or gained <= 0 then return end
	s.coin = s.coin + gained
	ns.Changed("coin")
end

-- Turns the game's "%s dies, you gain %d experience." into a pattern that captures the name.
local KILL = COMBATLOG_XPGAIN_FIRSTPERSON:gsub("%.$", "")
	:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	:gsub("%%%%s", "(.-)")
	:gsub("%%%%d", "%%d+")

-- Returns the creature's name if the message is about a kill.
function S.KillName(text)
	if type(text) ~= "string" or issecretvalue(text) then return nil end
	return text:match(KILL)
end

local ESCAPED = { [ERR_FISH_ESCAPED] = true, [ERR_FISH_NOT_HOOKED] = true }

local events = CreateFrame("Frame")
local handlers = {
	LOOT_READY = Ready,
	LOOT_SLOT_CLEARED = Cleared,
	LOOT_CLOSED = Closed,
	PLAYER_MONEY = Money,
	BAG_UPDATE_DELAYED = Bags,
	CHAT_MSG_COMBAT_XP_GAIN = function(text)
		local s = S.Current()
		if Counting(s) and S.KillName(text) then
			s.kills = s.kills + 1
			Touch(s)
			ns.Changed("kill")
		end
	end,
	UNIT_SPELLCAST_CHANNEL_START = function(_, _, spell)
		if not spell or issecretvalue(spell) then return end
		lastCast = { spell = spell, at = Now() }
		if not T.db.fishSpells[spell] then return end
		local s = Fishing()
		if Counting(s) then
			s.casts = s.casts + 1
			Touch(s)
			ns.Changed("cast")
		end
	end,
	UI_ERROR_MESSAGE = function(_, message)
		local s = S.Current()
		if not Counting(s) or not message or issecretvalue(message) or not ESCAPED[message] then return end
		s.escaped = s.escaped + 1
		Touch(s)
		ns.Changed("escaped")
	end,
	PLAYER_REGEN_DISABLED = function()
		local s = S.Current()
		if Counting(s) then Touch(s) end
	end,
}

local idler
local Look = Shy.Clocked("farm: the clock's rest", function()
	local current = S.Current()
	if current and Idle(current) then ns.Changed("idle") end
end)
-- Checks for idling every K.TICK seconds, only while there's a session.
function S.Wake()
	local need = S.Current() ~= nil
	if need and not idler then
		idler = C_Timer.NewTicker(K.TICK, Look) or true
	elseif not need and idler then
		if type(idler) == "table" and idler.Cancel then idler:Cancel() end
		idler = nil
	end
end

function S.Start()
	for event in pairs(handlers) do
		if event == "UNIT_SPELLCAST_CHANNEL_START" then events:RegisterUnitEvent(event, "player") else events:RegisterEvent(event) end
	end
	events:SetScript("OnEvent", Shy.Clocked("farm: loot, kills and catches", function(_, event, ...)
		local ok, err = pcall(handlers[event], ...)
		if not ok then geterrorhandler()(err) end
	end))
	loot.money = GetMoney()
	-- After a reload or logout the session goes on, with its clock stopped at the last thing you did. Older saves have
	-- `paused` instead of `state`, or were paused by the reload itself (why = "reload").
	local s = S.Current()
	if s then
		s.mobs, s.items = s.mobs or {}, s.items or {}
		s.state = s.state or (s.paused and "paused" or "running")
		s.paused = nil
		s.ask = nil   -- a reload takes the notice away, so it can ask again
		if s.state == "paused" and s.why == "reload" then s.state, s.why = "running", nil end
		if s.state == "running" then Bank(s, math.min(Now(), s.last)) end
	end
	table.insert(ns.appliers, S.Wake)
	S.Wake()
end

S.K = K
