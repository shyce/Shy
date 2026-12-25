-- The default plugins for each layout, and where your own changes are saved.
--
-- A "set" is a layout's default bars. Each layout has a list of them, one per revision. Never edit a set that has
-- shipped: add a revision. Players keep the one they have until they accept the newer one (Shy.Recommend).
-- Revision 0 means the layout has no set, and the bars pick from every plugin that's on by default.
--
-- Until you change something, a layout uses its set. The first change copies the set into bars of your own for that
-- layout. T.db.layouts[layout]:
--   seen   the revision you have
--   no     the revision you turned down
--   was    the revision you had before accepting a newer one, for undo
--   own    your own bars. ShyPanel.lua lists the fields. Ones copied from a set also have:
--            only    true: show just the plugins in `named`, unless you switched one yourself
--            named   plugin id -> true
--            home    plugin id -> its bar in the set
--            order   plugin id -> its position in the set
--
-- Saves from before bars were kept by layout:
--   T.db.barsFrom     the revision to start on, for a save that never changed its bars
--   layouts.every     your own bars from such a save. Every layout without an entry uses them

local ADDON, ns = ...
local T = ns.T

local S = {}
ns.Sets = S

-- bars[1] is the first bar and bars[2] the second. `at` is a note on where the bar docks. No code reads it.
-- `shows` lists the plugins in order. A narrow bar shows only the ones with the highest priority. `says` is the
-- text of the offer when the set is new.
--
-- Zone, coordinates, mail and pet are left out because the minimap and the pet's frame already show them. The clock
-- is listed, but a bar only picks it when the minimap's clock is hidden (`repeats` in Shy.Panel).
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
-- Its bars are narrow, so talents are left out.
local TAVERN = { {
	says = "Info bars sorted for both chat windows",
	bars = {
		{ at = "second", shows = { "stats", "pvp", "fps", "latency", "clock" } },
		{ at = "chat", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "auctions",
			"crates" } },
	},
} }
-- ShyDock can have several designs of one layout. A set with `design` is only used from that design on, and isn't
-- offered separately. Wings' second design has narrow columns, so talents are left out.
local WINGS = { SPLIT[1], {
	design = 2,
	says = "Info bars sorted for slim columns",
	bars = {
		{ at = "meter", shows = { "stats", "pvp", "fps", "latency", "clock" } },
		{ at = "chat", shows = { "friends", "guild", "whispers", "gold", "bags", "ammo", "shards", "durability", "auctions",
			"crates" } },
	},
} }
-- Only plugins you might need to act on.
local QUIET = { {
	says = "A quieter info bar",
	bars = {
		{ at = "row", shows = { "whispers", "gold", "bags", "ammo", "shards", "durability", "talents" } },
	},
} }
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
}, {
	says = "One full info bar under the map",
	bars = {
		{ at = "map", shows = { "gold", "bags", "ammo", "shards", "friends", "guild", "fps" } },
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
	-- By place, for a layout without a set.
	own = MAP, split = SPLIT, under = ROW, top = WIDE, foot = WIDE,
	-- By ShyDock layout.
	console = ROW, bookends = ROW, zen = QUIET, minimal = QUIET, horizon = TRIM, fineline = TRIM,
	flanks = SPLIT, open = SPLIT, stack = SPLIT, center = SPLIT, healer = SPLIT, healerside = SPLIT, tank = SPLIT,
	throwback = SPLIT, wings = WINGS, hearth = SPLIT, twin = SPLIT, lifeline = SPLIT, tavern = TAVERN,
	porch = SPLIT, compass = SPLIT, duel = SPLIT, spine = SPLIT,
}

-- The "low" version of a layout has the minimap in the bottom right corner. It shares the layout's bars.
S.SAME = { centerlow = "center", healerlow = "healer", healersidelow = "healerside", tanklow = "tank",
	zenlow = "zen", minimallow = "minimal", horizonlow = "horizon", finelinelow = "fineline",
	wingslow = "wings", duellow = "duel", spinelow = "spine" }

-- Keys in saves from before bars were kept by layout.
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

-- Returns every revision of a layout's set, or its place's.
function S.List(key, place)
	key = S.SAME[key] or key
	return S.SETS[key] or (place and S.SETS[place]) or nil
end
-- Returns which design of the layout ShyDock is using, or nil if it isn't the current layout.
local function Design(key)
	local console = Shy.Console
	local now = console and console.Layout and console.Layout()
	if type(now) ~= "table" or (S.SAME[now.style] or now.style) ~= key then return nil end
	return now.design
end
-- Returns the newest revision, skipping sets made for a later design. 0 if there's no set.
function S.Latest(key, place)
	local list = S.List(key, place)
	local n = list and #list or 0
	local design = n > 1 and Design(S.SAME[key] or key)
	while design and n > 1 and (list[n].design or 0) > design do n = n - 1 end
	return n
end
function S.Set(key, rev, place)
	local list = S.List(key, place)
	return list and list[rev] or nil
end

---------------------------------------------------------------------------
-- What the bars show
---------------------------------------------------------------------------

-- Returns a set in the same format as your own bars. The tables are shared, so never write to them.
local built = {}   -- set -> its table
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

-- The current layout. `key` is its name in SETS. `settled` turns true once login is far enough along to trust it.
S.key, S.place, S.settled = "own", "own", false
-- Cached until T.db or the layout changes. view: what the bars show. mode: where that came from, "set", "own",
-- "every" or "old" (a save that isn't migrated yet). db: the T.db it was read from.
local vc = {}
-- Returns the revision you have of a layout's set.
local function Rev(db, key)
	local e = Layouts(db)[key]
	local latest = S.Latest(key, S.place)
	-- This one comes with the design, without an offer.
	local set = S.Set(key, latest, S.place)
	if set and set.design then return latest end
	local seen = e and e.seen
	if e == nil then seen = db.barsFrom end
	if type(seen) ~= "number" or seen > latest or seen < 0 then return latest end
	return seen
end
S.Rev = function(key) return Rev(T.db, key or S.key) end

-- True for an old save that hasn't been migrated.
local function Unsorted(db)
	return not db.barsByLayout and type(db.plugins) == "table"
end

-- True if you placed or docked this extra bar yourself.
local function Placed(bar)
	local saved = Shy.HUD.Entry({ id = "shypanel." .. bar })
	return saved ~= nil and (saved.x ~= nil or saved.dock ~= nil)
end

-- For layouts.every: puts plugins on an extra bar you never placed back on their default bar, in a copy.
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
-- What the bars show now, your own or the set. Read only: use S.Mine to change something.
function S.Db()
	if T.db ~= vc.db then Pick() end
	return vc.view
end
-- Clears the cache.
function S.Fresh() vc.db = nil end

-- Returns your own bars for this layout, or nil while it uses its set.
function S.Own()
	S.Db()
	local mode = vc.mode
	if mode == "old" and S.Untouched(vc.view, S.Ships) then return nil end
	return (mode == "own" or mode == "every" or mode == "old") and vc.view or nil
end

-- Calls fn with the `bars` table of every other layout where you have your own.
function S.Others(fn)
	local db = T.db
	if Unsorted(db) then return end
	local now = S.Db()
	for _, e in pairs(Layouts(db)) do
		local own = type(e) == "table" and e.own
		if type(own) == "table" and own ~= now and type(own.bars) == "table" then fn(own.bars) end
	end
end

-- Returns your own bars for this layout, to write a change into. The first call copies what's showing now.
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

-- Puts this layout on its newest set. Deletes layouts.every as well, so other layouts lose those bars too.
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

-- Switches to another layout. `key` is ShyDock's name for it, or the place.
function S.Retarget(key, place)
	key = S.SAME[key] or key or place
	local design = Design(key)
	if key ~= S.key or place ~= S.place or design ~= S.design then
		S.key, S.place, S.design = key, place, design
		S.Fresh()
	end
	if S.settled then S.Mark() end
end

-- Saves this layout's revision the first time you use it, so a newer one is offered instead of just applied.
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

-- Runs when Shy.Recommend first asks for offers. Before that, S.key can still be the wrong layout.
function S.Settle()
	if S.settled then return end
	S.settled = true
	S.Mark()
end

---------------------------------------------------------------------------
-- Migrating an old save
---------------------------------------------------------------------------

local function Empty(t)
	return t == nil or (type(t) == "table" and next(t) == nil)
end

-- Whether a plugin is on by default. One that isn't registered (its addon is off) counts as on.
function S.Ships(id)
	local plugin = Shy.Panel and Shy.Panel.Get(id)
	return plugin == nil or plugin.on ~= false
end

-- True if the player never changed anything in an old save. Switches that match the default don't count, because a
-- reset wrote those. on(id) returns a plugin's default.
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

-- Moves an old save's bars into layouts.every, or sets barsFrom if they were never changed. Then deletes the old
-- keys. Returns "own", "defaults", or nil if there was nothing to migrate.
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
-- Offering a newer set (Shy.Recommend)
---------------------------------------------------------------------------

local function Entry()
	local layouts = Layouts(T.db)
	return layouts[S.key]
end

-- True if there's a newer set to offer: you have an older one, no bars of your own, and you haven't turned it down.
function S.Open()
	if T.asleep or not T.db or Unsorted(T.db) then return false end
	S.Settle()
	local e = Entry()
	if not e or e.own ~= nil then return false end
	local latest = S.Latest(S.key, S.place)
	return Rev(T.db, S.key) < latest and e.no ~= latest
end
-- True if there's nothing to update: you have the newest set, or your own bars.
function S.Is()
	local e = not (T.asleep or Unsorted(T.db)) and Entry()
	if not e or e.own ~= nil then return true end
	return Rev(T.db, S.key) >= S.Latest(S.key, S.place)
end
-- Switches to the newest set. Only the last switch can be undone, so `was` is cleared everywhere else.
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
-- Undoes S.Take, and counts as turning the newer set down.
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
-- Turns the offer down until there's another revision. Does nothing after S.Take.
function S.Answer()
	if S.Open() then Entry().no = S.Latest(S.key, S.place) end
end
-- Runs when setup is saved. You just picked this layout, so it gets the newest set without an offer.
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

local offer = { key = "bars", label = "", open = S.Open, is = S.Is, take = S.Take, back = S.Back, answer = S.Answer }
local offers = { offer }
function S.Offer()
	local set = S.Set(S.key, S.Latest(S.key, S.place), S.place)
	offer.label = set and set.says or ""
	return offers
end
