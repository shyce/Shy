-- Farming sessions: counts what you grind or fish, what it's worth and how fast it comes.
--
-- Session.lua counts loot and kills. Prices.lua values items, Worth.lua values kills. Farms.lua ranks where to farm.
-- Auction.lua reads prices at the auction house. Card.lua draws the farm window, Box.lua runs it.
--
-- Money is in copper. `item` and `npc` are IDs.
--
-- For other addons (Shy.addons.Farm):
--   T:Session()              nil without one, or { state = "ready" | "running" | "paused", kind = "grind" | "fishing",
--                            seconds, value, coin, kills, corpses, catches, want (the item counted), goal, mob }
--   T:Farm(item, [goal])     farms an item, and leads you to the best place for it (needs ShyQuest). goal: how many
--                            you want. Without a session, makes a "ready" one
--   T:FarmMob(npc, [item], [goal])   the same for a creature. item: the one drop to count
--   T:FarmAnything()         counts all loot, with nothing picked, and starts the clock
--   T:Stop()                 saves the session and starts an empty one
--   T:Worth(item)            copper for one, and its source ("auction" | "vendor" | "own"); nil if unknown
--   T:KillWorth(npc, [most]) average copper a kill, and its best drops ({ item, per, copper } each, 5 by default);
--                            nil for an unknown creature
--   T:Loots(npc)             whether the loot data has the creature
--   T:Drops(item)            your own loot of it: { { creature, name, drops, corpses } }, most corpses first
--   T:Farmable(item)         whether some creature drops it at least once in ten kills
--   T:RankFarms([item])      ranks farms for an item, or for gold. Takes several frames, then fires SHY_FARM "farms"
--   T:Farms()                the last ranking (see Farms.lua), its state ("working" | "done" | "missing") and item
--   T:FarmsFor([item])       the last ranking for that item, or for gold; nil if none. Also whether one is running
--   T:Pace()                 seconds a kill takes, and whether that comes from your sessions or is a default
--   T:Favorites()            { { item, goal, name, stats } }, by name
--   T:IsFavorite(item)   T:Favorite(item, [on])   without `on`, toggles
--   T:StatRows(item)         a favorite's stats, as tooltip rows
--   T:Graph(parent, w, h)    a graph of an item's sessions. Fill it with graph:Show(item)
--   T:FarmMenu(root, item)   adds farming entries to a menu
--   T:ItemLines(item, add)   calls add(left, right) for each tooltip line
-- Bus: SHY_FARM (why) when the session, a price, a favorite or the ranking changes.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Farm",
	category = "items",
	rest = { on = false, fishing = false },   -- while the addon is turned off
	icon = "Interface\\AddOns\\ShyFarm\\Media\\ShyFarm",
	smallIcon = "Interface\\AddOns\\ShyFarm\\Media\\ShyFarmSmall",
	savedVariables = "ShyFarmDB",
	-- Which settings a setup code carries. `mine` ones don't go in it.
	share = { settings = "auction autoCheck fishing graph idle on sound tell value", mine = "rows", items = { graph = { "items", "gold" } } },
	defaults = {
		on = true,            -- show the window. Sessions count either way
		fishing = true,       -- fishing starts a session
		value = "auction",    -- "auction": auction or vendor price, whichever is higher | "vendor": always vendor
		auction = true,       -- save prices seen at the auction house
		autoCheck = false,    -- look up missing prices when the auction house opens
		tell = true,          -- print each looked-up price in chat
		idle = 5,             -- minutes of nothing before the clock stops (0: never)
		rows = 6,             -- the window grows to this many loot rows, then scrolls
		sound = true,
		prices = {},          -- [item] = { ah, at, none, own, use }: see Prices.lua
		seen = {},            -- [creature] = { name, n = corpses looted, i = { [item] = count } }: your own drops
		fishSpells = {},      -- [spell] = true: fishing casts, learned from their loot
		favorites = {},       -- [item] = { goal, added }
		graph = "items",      -- what graphs show an hour: "items" | "gold"
	},
	keep = { prices = true, seen = true, fishSpells = true, favorites = true },
})
ns.T = T

local appliers = {}
ns.appliers = appliers

function ns.Apply()
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
	Shy:Fire("SHY_SWITCH", "shyfarm")   -- updates the window's on/off switch in Edit Mode
end

-- Changes are collected and sent once a frame. There are two lists because a listener can call ns.Changed while Say
-- is going through the first.
local whys, whysAlt = {}, {}
local function Say()
	local said = whys
	whys, whysAlt = whysAlt, said
	for i = 1, #said do
		Shy:Fire("SHY_FARM", said[i])
		said[i] = nil
	end
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end   -- the settings show the session's state
end

-- Reports a change: updates cached worths now, then the window, the settings and SHY_FARM next frame.
-- item: for "price", the one that changed. Without it, every price is checked.
function ns.Changed(why, item)
	local worth = ns.Worth
	if why == "price" and worth and worth.Priced then
		if item then worth.Priced(item) else worth.Recheck() end
	end
	for _, each in ipairs(whys) do
		if each == why then return end
	end
	whys[#whys + 1] = why
	if #whys == 1 then C_Timer.After(0, Say) end
end

-- For other addons (described at the top)

function T:Session()
	local S = ns.Session
	local s = S and S.Current()
	if not s then return nil end
	return { state = s.state, kind = S.Kind(s), seconds = S.Seconds(s), value = S.Value(s), coin = s.coin, kills = S.Kills(s),
		corpses = s.corpses, catches = s.catches, want = s.want and s.want.item, goal = s.want and s.want.goal,
		mob = s.mob and s.mob.npc }
end

function T:Farm(item, goal)
	ns.Session.Target(nil, item, goal)
	if item and ns.Card and ns.Card.Lead then ns.Card.Lead() end
end

function T:FarmMob(npc, item, goal)
	if not npc then return end
	ns.Session.Target(npc, item, goal)
	if ns.Card and ns.Card.Lead then ns.Card.Lead() end
end

function T:FarmAnything()
	ns.Session.Target(nil, nil)
	ns.Session.Clock()
	if ns.Card and ns.Card.Paint then ns.Card.Paint() end
end

function T:Loots(npc)
	return npc ~= nil and ns.loot ~= nil and ns.loot.creatures[npc] ~= nil
end

function T:FarmsFor(item) return ns.Farms.For(item) end

function T:Stop()
	ns.Session.Stop()
end

function T:Favorites() return ns.Stats.Favorites() end
function T:IsFavorite(item) return ns.Stats.IsFavorite(item) end
function T:Favorite(item, on) ns.Stats.Favorite(item, on) end
function T:StatRows(item) return ns.Stats.Rows(item) end
function T:Graph(parent, width, height) return ns.Graph(parent, width, height) end

function T:Worth(item)
	return ns.Prices.Value(item)
end

function T:Drops(item)
	return ns.Session.Drops(item)
end

function T:RankFarms(item) ns.Farms.Rank(item) end
function T:Farmable(item) return item ~= nil and ns.Farms.Farmable(item) end
function T:Farms() return ns.Farms.List() end
function T:Pace() return ns.Farms.Pace() end

function T:KillWorth(npc, most)
	local copper = ns.Worth.Worth(npc)
	if not copper then return nil end
	return copper, ns.Worth.Best(npc, most or 5)
end

function T:FarmMenu(root, item)
	if not item then return end
	root:CreateDivider()
	root:CreateButton("Farm this", function() T:Farm(item) end)
	root:CreateCheckbox("Favorite", function() return ns.Stats.IsFavorite(item) end, function() ns.Stats.Favorite(item) end)
	local count = root:CreateButton("Farm this many")
	for _, n in ipairs({ 5, 10, 20, 40 }) do
		count:CreateButton(tostring(n), function() T:Farm(item, n) end)
	end
end

function T:ItemLines(item, add)
	local copper, from = ns.Prices.Value(item)
	if copper and copper > 0 then add("Worth", ns.Prices.Text(copper) .. "  " .. ns.Prices.FROM[from]) end
	local drops = ns.Session.Drops(item)
	for i, each in ipairs(drops) do
		if i > 3 then break end
		add(("You, from %s"):format(each.name or "a creature"), ("%d in %d"):format(each.drops, each.corpses))
	end
end

function T:OnLoad()
	ns.char = ShyFarmCharDB or {}
	ShyFarmCharDB = ns.char
	ns.char.history = ns.char.history or {}
end

function T:OnLogin()
	ns.Session.Start()
	ns.Auction.Start()
	ns.Card.Start()
end

function T:OpenWindow()
	ns.Card.Reveal()
end

-- Starts a session, or the clock of the one there is.
function ns.Start()
	if ns.Session.Current() then ns.Session.Clock() else ns.Session.Begin() end
end

-- Returns the item ID from a link, an ID, or the name of something looted this session.
local function ItemFrom(text)
	text = strtrim(text or "")
	local id = tonumber(text:match("item:(%d+)") or text:match("^#?(%d+)$") or "")
	if id then return id end
	if text == "" then return nil end
	return ns.Session.Named(text)
end

local function Reset() ns.Session.Stop() end

T:Command("start", "start a farming session", function() ns.Start() end)
T:Command("reset", "save your session and start fresh", Reset)
T:Command("stop", nil, Reset)
T:Command("end", nil, Reset)
T:Command("show", "show the farm window", function() ns.Card.Reveal() end)
T:Command("pause", "pause or resume your session", function() ns.Session.Pause() end)
T:Command("farm", "farm an item: its link, ID or name", function(rest)
	local item = ItemFrom(rest)
	if item then T:Farm(item) else T:Print("which item? Shift-click it, or give its ID.") end
end)
T:Command("find", "find something to farm", function()
	if not (ns.Card.Find and ns.Card.Find()) then T:Print("you need ShyQuest turned on for that.") end
end)
-- Links can have spaces, so try a whole link first, then one word. The price is the rest.
T:Command("price", "set your own price for an item, like 1g 20s", function(rest)
	local link, amount = rest:match("^(|c.-|r)%s*(.*)$")
	if not link then link, amount = rest:match("^(%S+)%s*(.*)$") end
	local item, copper = ItemFrom(link), ns.Prices.Parse(amount)
	if item and copper then
		ns.Prices.SetOwn(item, copper)
		T:Print(("your price for %s is %s."):format(C_Item.GetItemNameByID(item) or "it", ns.Prices.Text(copper)))
	else
		T:Print("type an item and a price, like /shy farm price 2672 1g 20s")
	end
end)
