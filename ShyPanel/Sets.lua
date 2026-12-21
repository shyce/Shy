-- What the info bars show in each layout until you change them, and your own bars, kept by layout.
--
-- Each layout declares its bars (SETS): how many, where each is docked, and what each shows, in order. A layout
-- keeps a list of its sets, one a revision. A change to a set is a new revision, and the old ones stay: a save on
-- an older one keeps it until you take the newer one (offered once, Shy.Recommend). A layout with no set is on
-- revision 0: every plugin that is on by default, picked to fit (Bars.lua's Fit).
--
-- Kept in T.db.layouts[layout] (per profile, as all of T.db):
--   seen   the revision you're on. An entry with no `own` is a layout on its set
--   no     the newer revision you said no to
--   was    the revision you were on before you took the newer one, so it can be put back
--   own    your own bars: plugins, bars, spots, tones, tone, glass, second (Bars.lua says what each holds). Copied
--          from a set: `only` (a plugin you haven't switched shows if the set names it: `named`), `home` (the bar
--          the set puts each on) and `order` (the set's order). A bar of it that picks what it shows still picks
--          from those, as the set's did, until a choice of yours on that bar (Bars.lua's Claim)
-- A layout with no entry is on its newest set. T.db.barsFrom: the revision an old save on its defaults starts on,
-- in the first layout it is seen in. layouts.every.own: an old save's bars of its own, worn in every layout that
-- has no entry yet, kept as they were.
--
--   S.Db()                  what the bars show now: your own bars or the set (read only: change through S.Mine)
--   S.Mine()                your own bars for the layout in use. The first change copies the set as it shows
--   S.Own()                 your own bars for the layout in use, or nil while it is on its set
--   S.Reset()               the layout in use back on its newest set, nothing of yours kept for it
--   S.Retarget(key, place)  the layout in use: a console layout's name or the place
--   S.Migrate(db, on)       an old save sorted into "defaults" or "own" (on(id): a plugin's shipped default)
--   S.Offer()               the newer set of the layout in use, for Shy.Recommend

local ADDON, ns = ...
local T = ns.T

local S = {}
ns.Sets = S

-- The sets, by layout: a console layout's name (ShyDock's), else the place. bars[1] is the first bar, bars[2] the
-- second. at: where the bar is docked, and as wide as that: "meter" (the damage meter, the map without one),
-- "chat", "second" (the second chat window, the meter without one), "map", "row" (the bottom row under your action
-- bars), "edge" (across the screen's top or foot). shows: its plugins, in order. A bar too narrow for all of
-- them shows the most it can, by priority (Bars.lua's Fit). says: the offer's words. Left out everywhere: the zone
-- and your coordinates (the minimap shows them), mail (the minimap's letter), the pet (its frame), and the session.
-- The clock is named, and shows only while the minimap's doesn't (its `repeats`).
-- A change to a set is a new revision: add it to the end of its list.
local SPLIT = { {
	says = "Info bars sorted for chat and the meter",
	bars = {
		{ at = "meter", shows = { "stats", "pvp", "fps", "latency", "clock" } },
		{ at = "chat", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "talents",
			"auctions", "crates" } },
	},
} }
local ROW = { {
	says = "Info bar sorted for your action bars",
	bars = {
		{ at = "row", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "talents", "fps",
			"latency", "clock" } },
	},
} }
-- (Tavern's corners are slim: its chat bar leaves out your talents. Its first bar stands under the second chat.)
local TAVERN = { {
	says = "Info bars sorted for both chat windows",
	bars = {
		{ at = "second", shows = { "stats", "pvp", "fps", "latency", "clock" } },
		{ at = "chat", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "auctions",
			"crates" } },
	},
} }
-- (Wings' second design has slim columns: its chat bar leaves out your talents. `design`: it comes with that design.)
local WINGS = { SPLIT[1], {
	design = 2,
	says = "Info bars sorted for slim columns",
	bars = {
		{ at = "meter", shows = { "stats", "pvp", "fps", "latency", "clock" } },
		{ at = "chat", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "auctions",
			"crates" } },
	},
} }
-- (Zen keeps the screen quiet: what asks something of you, and nothing else.)
local QUIET = { {
	says = "A quieter info bar",
	bars = {
		{ at = "row", shows = { "whispers", "gold", "bags", "ammo", "shards", "durability", "talents" } },
	},
} }
-- (Horizon is a thin line of facts: what you carry and how the game runs.)
local TRIM = { {
	says = "A trimmer info bar",
	bars = {
		{ at = "row", shows = { "gold", "bags", "ammo", "shards", "durability", "fps", "latency", "clock" } },
	},
} }
local MAP = { {
	says = "Info bars sorted for the map",
	bars = {
		{ at = "map", shows = { "gold", "bags", "ammo", "shards", "durability", "talents" } },
		{ at = "map", shows = { "friends", "guild", "whispers", "fps", "latency", "clock" } },
	},
} }
local WIDE = { {
	says = "Info bar sorted for the screen's edge",
	bars = {
		{ at = "edge", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "auctions", "crates",
			"durability", "talents", "stats", "pvp", "hearth", "volume", "fps", "latency", "clock" } },
	},
} }
S.SETS = {
	-- The places.
	own = MAP, split = SPLIT, under = ROW, top = WIDE, foot = WIDE,
	-- Our layouts (a low way wears its layout's, S.SAME).
	console = ROW, bookends = ROW, zen = QUIET, minimal = QUIET, horizon = TRIM, fineline = TRIM,
	flanks = SPLIT, open = SPLIT, stack = SPLIT, center = SPLIT, healer = SPLIT, healerside = SPLIT, tank = SPLIT,
	throwback = SPLIT, wings = WINGS, hearth = SPLIT, twin = SPLIT, lifeline = SPLIT, tavern = TAVERN,
	porch = SPLIT, compass = SPLIT, duel = SPLIT, spine = SPLIT,
}

-- A layout that wears another's bars: a layout's low way is the same layout.
S.SAME = { centerlow = "center", healerlow = "healer", healersidelow = "healerside", tanklow = "tank",
	zenlow = "zen", minimallow = "minimal", horizonlow = "horizon", finelinelow = "fineline",
	wingslow = "wings", duellow = "duel", spinelow = "spine" }

-- An old save's keys, from before the bars were kept by layout.
S.LEGACY = { "plugins", "bars", "spots", "tones", "tone", "glass", "second" }
local EVERY = "every"

local function Layouts(db)
	local layouts = db.layouts
	if type(layouts) ~= "table" then
		layouts = {}
		db.layouts = layouts
	end
	return layouts
end

-- The sets of a layout, or of its place when it has none of its own.
function S.List(key, place)
	key = S.SAME[key] or key
	return S.SETS[key] or (place and S.SETS[place]) or nil
end
-- The design the console has a layout on (ShyDock's revision of it): nil where it tells none.
local function Design(key)
	local console = Shy.Console
	local now = console and console.Layout and console.Layout()
	if type(now) ~= "table" or (S.SAME[now.style] or now.style) ~= key then return nil end
	return now.design
end
-- The newest revision of a layout's set: 0 with none. A set made for a later design waits for that design.
function S.Latest(key, place)
	local list = S.List(key, place)
	local n = list and #list or 0
	local design = n > 1 and Design(S.SAME[key] or key)
	while design and n > 1 and (list[n].design or 0) > design do n = n - 1 end
	return n
end
-- One revision of a layout's set. nil for revision 0.
function S.Set(key, rev, place)
	local list = S.List(key, place)
	return list and list[rev] or nil
end

---------------------------------------------------------------------------
-- What the bars show
---------------------------------------------------------------------------

-- A set as the bars read it. Built once a revision and kept: nothing writes into it.
local built = {}
local ZERO = { defaults = true, plugins = {}, bars = {}, spots = {}, tones = {}, tone = {}, glass = {}, second = true }
function S.Defaults(key, rev, place)
	local set = rev and rev > 0 and S.Set(key, rev, place)
	if not set then return ZERO end
	local view = built[set]
	if view then return view end
	view = { defaults = true, only = true, named = {}, home = {}, order = {}, plugins = {}, bars = {}, spots = {}, tones = {},
		tone = {}, glass = {}, second = #set.bars > 1 }
	local n = 0
	for i, bar in ipairs(set.bars) do
		for _, id in ipairs(bar.shows) do
			n = n + 1
			view.named[id], view.home[id], view.order[id] = true, i == 2 and "left" or "right", n
		end
	end
	built[set] = view
	return view
end

-- The layout in use (S.Retarget), and what its bars read (vc.view, picked again when T.db or the layout changes).
S.key, S.place, S.settled = "own", "own", false
local vc = {}
local function Rev(db, key)
	local e = Layouts(db)[key]
	local latest = S.Latest(key, S.place)
	-- (A set that comes with a design is never offered apart from it.)
	local set = S.Set(key, latest, S.place)
	if set and set.design then return latest end
	local seen = e and e.seen
	if e == nil then seen = db.barsFrom end
	if type(seen) ~= "number" or seen > latest or seen < 0 then return latest end
	return seen
end
S.Rev = function(key) return Rev(T.db, key or S.key) end

-- An old save not sorted yet: its keys are read where they are.
local function Unsorted(db)
	return not db.barsByLayout and type(db.plugins) == "table"
end

-- Whether an extra bar ("bar1" to "bar6") stands where you put it.
local function Placed(bar)
	local saved = Shy.HUD.Entry({ id = "shypanel." .. bar })
	return saved ~= nil and (saved.x ~= nil or saved.dock ~= nil)
end

-- An old save's bars as a layout wears them. A plugin on an extra bar you never placed goes to a main bar.
local function Worn(own)
	local bars = own.bars
	local loose = false
	for _, bar in pairs(type(bars) == "table" and bars or {}) do
		if type(bar) == "string" and bar:match("^bar%d$") and not Placed(bar) then loose = true end
	end
	if not loose then return own end
	local view = Shy.CopyTable(own)
	for id, bar in pairs(bars) do
		if type(bar) == "string" and bar:match("^bar%d$") and not Placed(bar) then view.bars[id] = nil end
	end
	return view
end

local function Pick()
	local db = T.db
	vc.db = db
	if Unsorted(db) then
		vc.view, vc.mode = db, "old"
		return
	end
	local layouts = Layouts(db)
	local e, every = layouts[S.key], layouts[EVERY]
	if e and type(e.own) == "table" then
		vc.view, vc.mode = e.own, "own"
	elseif not e and type(every) == "table" and type(every.own) == "table" then
		vc.view, vc.mode = Worn(every.own), "every"
	else
		vc.view, vc.mode = S.Defaults(S.key, Rev(db, S.key), S.place), "set"
	end
end
function S.Db()
	if T.db ~= vc.db then Pick() end
	return vc.view
end
-- Forget what the bars read: picked again at the next S.Db().
function S.Fresh() vc.db = nil end

-- Your own bars for the layout in use: nil while it is on its set.
function S.Own()
	S.Db()
	local mode = vc.mode
	if mode == "old" and S.Untouched(vc.view, S.Ships) then return nil end
	return (mode == "own" or mode == "every" or mode == "old") and vc.view or nil
end

-- Calls fn(bars) with the bar each plugin is on in your own bars of every other layout.
function S.Others(fn)
	local db = T.db
	if Unsorted(db) then return end
	local now = S.Db()
	for _, e in pairs(Layouts(db)) do
		local own = type(e) == "table" and e.own
		if type(own) == "table" and own ~= now and type(own.bars) == "table" then fn(own.bars) end
	end
end

-- What a change writes into. The first change in a layout copies what it shows: your old bars, or its set. (A bar
-- that picks what it shows still picks: a choice of yours on it claims it, Bars.lua's Claim.)
function S.Mine()
	local own = S.Own()
	if own and vc.mode ~= "every" then return own end
	local db, key = T.db, S.key
	local layouts = Layouts(db)
	local e = layouts[key]
	if not e then
		e = { seen = Rev(db, key) }
		db.barsFrom = nil
	end
	if own then
		own = Shy.CopyTable(own)
	else
		local view = S.Defaults(key, Rev(db, key), S.place)
		own = { plugins = {}, bars = {}, spots = {}, tones = {}, tone = {}, glass = {}, second = view.second }
		if view.only then
			own.only, own.named, own.home, own.order = true, Shy.CopyTable(view.named), Shy.CopyTable(view.home),
				Shy.CopyTable(view.order)
		end
	end
	e.own = own
	layouts[key] = e
	S.Fresh()
	return own
end

-- The layout in use back on its newest set. An old save's bars go too, so no other layout brings them back.
function S.Reset()
	local db = T.db
	if Unsorted(db) then
		for _, k in ipairs(S.LEGACY) do
			if type(db[k]) == "table" then wipe(db[k]) end
		end
		db.second = nil
	else
		local layouts = Layouts(db)
		layouts[S.key] = { seen = S.Latest(S.key, S.place) }
		layouts[EVERY] = nil
	end
	S.Fresh()
end

-- The layout in use: `key` a console layout's name or the place, `place` the place the bars stand in. Once settled,
-- a layout seen for the first time on its set keeps the revision it is seen at.
function S.Retarget(key, place)
	key = S.SAME[key] or key or place
	local design = Design(key)
	if key ~= S.key or place ~= S.place or design ~= S.design then
		S.key, S.place, S.design = key, place, design
		S.Fresh()
	end
	if S.settled then S.Mark() end
end

-- Writes the revision the layout in use is seen at, once: before it, a layout is on its newest set. An old save on
-- its defaults starts here on revision T.db.barsFrom (barsFrom is then let go). Not while T is asleep, nor for an
-- old save whose bars of its own every layout wears.
function S.Mark()
	local db = T.db
	if T.asleep or Unsorted(db) then return end
	local layouts = Layouts(db)
	if layouts[S.key] then return end
	local every = layouts[EVERY]
	if type(every) == "table" and type(every.own) == "table" then return end
	layouts[S.key] = { seen = Rev(db, S.key) }
	db.barsFrom = nil
	S.Fresh()
end

-- Once things have settled after login (the first time Shy.Recommend asks): the layout in use is known.
function S.Settle()
	if S.settled then return end
	S.settled = true
	S.Mark()
end

---------------------------------------------------------------------------
-- An old save
---------------------------------------------------------------------------

local function Empty(t)
	return t == nil or (type(t) == "table" and next(t) == nil)
end

-- A plugin's switch as it ships. One not registered yet (its addon off) ships on, as every such plugin does.
function S.Ships(id)
	local plugin = Shy.Panel and Shy.Panel.Get(id)
	return plugin == nil or plugin.on ~= false
end

-- Whether an old save holds nothing you chose: no bar moved to, no order, no colors or background, the second bar
-- not switched off, and every plugin switch as it ships (a reset writes those). on(id): a plugin's shipped default.
function S.Untouched(db, on)
	if db.second == false then return false end
	if not (Empty(db.bars) and Empty(db.tones) and Empty(db.tone) and Empty(db.glass)) then return false end
	local spots = db.spots
	if spots ~= nil then
		if type(spots) ~= "table" then return false end
		for _, of in pairs(spots) do
			if not Empty(of) then return false end
		end
	end
	local plugins = db.plugins
	if plugins ~= nil then
		if type(plugins) ~= "table" then return false end
		for id, value in pairs(plugins) do
			if value ~= on(id) then return false end
		end
	end
	return true
end

-- Sorts an old save once: on its defaults (barsFrom = 0, the revision it saw), or bars of its own, kept as they
-- were in layouts.every. The old keys go either way. Returns "defaults", "own", or nil for a save with none. Run
-- again, it finds none.
function S.Migrate(db, on)
	local any = false
	for _, k in ipairs(S.LEGACY) do
		if db[k] ~= nil then any = true end
	end
	if not any then return nil end
	local kind = "own"
	if S.Untouched(db, on) then
		kind = "defaults"
		if db.barsFrom == nil then db.barsFrom = 0 end
	else
		local own = { second = db.second }
		for _, k in ipairs({ "plugins", "bars", "spots", "tones", "tone", "glass" }) do
			own[k] = type(db[k]) == "table" and db[k] or {}
		end
		Layouts(db)[EVERY] = { own = own }
	end
	for _, k in ipairs(S.LEGACY) do db[k] = nil end
	if db == T.db then S.Fresh() end
	return kind
end

---------------------------------------------------------------------------
-- The newer set, offered
---------------------------------------------------------------------------

local function Entry()
	local layouts = Layouts(T.db)
	return layouts[S.key]
end

-- Whether the layout in use is on its set at an older revision than its newest, and you haven't said no to that.
function S.Open()
	if T.asleep or not T.db or Unsorted(T.db) then return false end
	S.Settle()
	local e = Entry()
	if not e or e.own ~= nil then return false end
	local latest = S.Latest(S.key, S.place)
	return Rev(T.db, S.key) < latest and e.no ~= latest
end
-- Whether you have the newest set, or bars of your own.
function S.Is()
	local e = not (T.asleep or Unsorted(T.db)) and Entry()
	if not e or e.own ~= nil then return true end
	return Rev(T.db, S.key) >= S.Latest(S.key, S.place)
end
-- Takes the newest set. The revision you were on is kept to put back; an older way back is let go.
function S.Take()
	local e = Entry()
	if not e or e.own ~= nil or S.Is() then return false end
	for _, other in pairs(Layouts(T.db)) do
		if type(other) == "table" then other.was = nil end
	end
	e.was, e.seen, e.no = Rev(T.db, S.key), S.Latest(S.key, S.place), nil
	S.Fresh()
	ns.Apply()
	return true
end
-- Puts back the revision you were on, and says no to the newer one.
function S.Back()
	local any = false
	for _, e in pairs(Layouts(T.db)) do
		if type(e) == "table" and type(e.was) == "number" then
			e.no, e.seen, e.was = e.seen, e.was, nil
			any = true
		end
	end
	if any then
		S.Fresh()
		ns.Apply()
	end
end
-- Answered without taking it (Keep mine, or unticked): not asked again for this revision.
function S.Answer()
	if S.Open() then Entry().no = S.Latest(S.key, S.place) end
end
-- A setup just saved: you picked your layout there, so its newest set is yours.
function S.Saved()
	local db = T.db
	if not db or Unsorted(db) then return end
	db.barsFrom = nil
	local e = Entry()
	if e and e.own == nil then
		e.seen, e.no = S.Latest(S.key, S.place), nil
		S.Fresh()
	end
end

-- The offer, for the addon's `recommend`. Its words are the newest set's.
local offer = { key = "bars", label = "", open = S.Open, is = S.Is, take = S.Take, back = S.Back, answer = S.Answer }
local offers = { offer }
function S.Offer()
	local set = S.Set(S.key, S.Latest(S.key, S.place), S.place)
	offer.label = set and set.says or ""
	return offers
end
