-- Order: how your own bags are shown. Display only: nothing in the bags moves.
--   T.db.order    "bags" (as they are), "type" (by kind of item, then name), "worth" (by vendor price) or
--                 "age" (by when each item arrived)
--   T.db.backward by type: from the last slot back, the empty slots leading (otherwise from the first slot)
--   T.db.costly   by price: most expensive first (otherwise cheapest first)
--   T.db.oldest   by age: oldest first (otherwise newest first)
-- By type is the order a bag is read in, what to keep first and what can go last, so where one ends and
-- the other begins is plain: the hearthstone, what you wear, what you use up, what your class runs on
-- (ammunition, poisons, reagents), the rest, what your quests need (needed now, then needed later, each in
-- the order its quests come), and then what can go: quest items no quest needs any more, and junk. Within
-- each by kind, then name, the bigger stack of the same item first. How a thing stands with your quests is
-- what its mark shows (Marks.Stands).
-- Stacks without a price follow the priced ones; empty slots come last, except by type backward, where they
-- lead in the order the game fills them: what you pick up next lands in the top left, apart from the sort.
-- The layout is read when the window opens or a sort is picked. After that slots stay where they are, so
-- nothing moves under the mouse. Picking a sort again, the one in use included, lays the bags out afresh.
-- An item's age is when its count in your bags last went up:
--   character.age = { [itemID] = { time, count } }   time 0: held before ages were kept
--   Order.Key()                 names the layout (nil: bag order); changes when a fresh one is wanted
--   Order.Places(bags, sizes)   every slot as { bag, slot }, in order
--   Order.Set(kind, reversed)   sorts once. reversed nil keeps that sort's saved direction
--   Order.Now()                 the sort in use: kind, reversed, its name (nil: bag order)
--   Order.Menu(owner, opts)     the sort button's menu; Order.Write(root) writes its rows

local ADDON, ns = ...
local T = ns.T
local Store = ns.Store

local Order = {}
ns.Order = Order

T.defaults.order = "bags"
T.defaults.backward = false
T.defaults.costly = false
T.defaults.oldest = false

local FIRST, LAST = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag
local HEARTHSTONE = 6948
local POOR = Enum.ItemQuality.Poor
local CLASS, USE, MISC = Enum.ItemClass, Enum.ItemConsumableSubclass, Enum.ItemMiscellaneousSubclass

-- flip: the setting that holds its direction. rising: lowest first unless reversed. [false] / [true]: its name
-- in each direction, and what its row's hover says.
local KINDS = {
	type = {
		flip = "backward",
		[false] = { name = "By type", says = "What you'd keep comes first. What can go comes last." },
		[true] = { name = "By type, empty first", says = "Sorted from the last slot back. New items land at the top left." },
	},
	worth = {
		flip = "costly", rising = true,
		[false] = { name = "Cheapest first" },
		[true] = { name = "Most expensive first" },
	},
	age = {
		flip = "oldest", rising = false,
		[false] = { name = "Newest first" },
		[true] = { name = "Oldest first" },
	},
}
local AS_BAGS = "As your bags are"
local LISTED = { "type", "worth", "age" }

local serial = 0        -- bumped to force a fresh layout
local partial = false   -- the layout was made before every price was loaded

local function Kind()
	local kind = T.db.order
	return KINDS[kind] and kind or nil
end

local function Reversed(kind)
	return T.db[KINDS[kind].flip] == true
end

function Order.Key()
	local kind = Kind()
	if not kind then return nil end
	return kind .. (Reversed(kind) and "-" or "+") .. serial
end

-- By type, the kinds within a group stand in these orders; one not listed follows them.
local function Ranks(list)
	local ranks = {}
	for rank, kind in ipairs(list) do ranks[kind] = rank end
	return ranks
end
local USED = Ranks({ USE.Potion, USE.Elixir, USE.Flasksphials, USE.Bandage, USE.Fooddrink, USE.Scroll, USE.Other, USE.Generic,
	USE.Device })
local REST = Ranks({ CLASS.Tradegoods, CLASS.Gem, CLASS.ItemEnhancement, CLASS.Recipe, CLASS.Questitem, CLASS.Key,
	CLASS.Container, CLASS.Quiver, CLASS.Miscellaneous })
local OTHER = 100

-- Where an item stands by type: its group, its kind within the group, and the kind within that.
--   1 the hearthstone   2 what you wear   3 what you use up   4 what your class runs on (ammunition, then
--   poisons, stones and oils, then reagents)   5 the rest   6 what your quests need (now, then later; within
--   each the sooner its quest comes)   7 what can go (quest leftovers, then junk)
local QUESTS = { now = 1, later = 2 }
local GOES = { over = 0, junk = 1 }
local function Stand(id, quality, bag, slot)
	if id == HEARTHSTONE then return 1, 0, 0 end
	local how, soon = ns.Marks.Stands(id, bag, slot)
	if how == "over" then return 7, GOES.over, 0 end
	if how then return 6, QUESTS[how], soon or math.huge end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
	class, sub = class or CLASS.Miscellaneous, sub or 0
	if quality == POOR then return 7, GOES.junk + class, sub end
	if class == CLASS.Weapon or class == CLASS.Armor then return 2, class, sub end
	if class == CLASS.Projectile then return 4, 1, sub end
	-- The game files these as consumables of no kind; the list is in Data/Coatings.lua.
	if ns.coatings and ns.coatings[id] then return 4, 2, 0 end
	if class == CLASS.Reagent or (class == CLASS.Miscellaneous and sub == MISC.Reagent) then return 4, 3, 0 end
	if class == CLASS.Consumable then return 3, USED[sub] or (OTHER + sub), 0 end
	return 5, REST[class] or (OTHER + class), sub
end

-- By type: a place carries where it stands, its name and its item from the third field on, then its count.
local function ByType(a, b)
	for field = 3, 7 do
		if a[field] ~= b[field] then return a[field] < b[field] end
	end
	if a[8] ~= b[8] then return a[8] > b[8] end
	if a[1] ~= b[1] then return a[1] < b[1] end
	return a[2] < b[2]
end

function Order.Places(bags, sizes)
	local kind = Kind()
	if not kind then return nil end
	local room, me = ns.Room, Store.Me()
	local age = me and me.age or {}
	local ranked, rest, bare = {}, {}, {}
	for _, bag in ipairs(bags) do
		for slot = 1, sizes[bag] or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			local place = { bag, slot }
			if not id then
				bare[#bare + 1] = place
			elseif kind == "type" then
				place[3], place[4], place[5] = Stand(id, info.quality, bag, slot)
				place[6], place[7], place[8] = info.itemName or "", id, info.stackCount or 1
				ranked[#ranked + 1] = place
			else
				if kind == "worth" then
					place[3] = room and room.Value(bag, slot)
				else
					place[3] = age[id] and age[id][1] or 0
				end
				if place[3] then ranked[#ranked + 1] = place else rest[#rest + 1] = place end
			end
		end
	end
	partial = kind == "worth" and room ~= nil and room.Unread() > 0
	if kind == "type" then
		table.sort(ranked, ByType)
		if not Reversed(kind) then
			for _, place in ipairs(bare) do ranked[#ranked + 1] = place end
			return ranked
		end
		-- Backward: the sort ends in the last slot, and the empty slots lead as the game fills them.
		for index = #ranked, 1, -1 do bare[#bare + 1] = ranked[index] end
		return bare
	end
	local rising = KINDS[kind].rising ~= Reversed(kind)
	table.sort(ranked, function(a, b)
		if a[3] ~= b[3] then
			if rising then return a[3] < b[3] end
			return a[3] > b[3]
		end
		if a[1] ~= b[1] then return a[1] < b[1] end
		return a[2] < b[2]
	end)
	for _, place in ipairs(rest) do ranked[#ranked + 1] = place end
	for _, place in ipairs(bare) do ranked[#ranked + 1] = place end
	return ranked
end

function Order.Set(kind, reversed)
	kind = KINDS[kind] and kind or "bags"
	T.db.order = kind
	if KINDS[kind] and reversed ~= nil then T.db[KINDS[kind].flip] = reversed and true or false end
	serial = serial + 1
	if ns.Window then ns.Window.Refresh() end
end

-- The sort in use: its kind, whether it is reversed, and its name. Nil in bag order.
function Order.Now()
	local kind = Kind()
	if not kind then return nil end
	local reversed = Reversed(kind)
	return kind, reversed, KINDS[kind][reversed].name
end

-- The sort button's menu. Every sort is a row, one for each direction, and a click sorts once. The row a left
-- click on the button runs is the main action. The sort in use says "now".
local WAYS = { false, true }
function Order.Write(root)
	local now, way = Order.Now()
	root:CreateTitle("Sort your bags"):SetSub("Nothing in your bags moves.")
	for _, kind in ipairs(LISTED) do
		for _, reversed in ipairs(WAYS) do
			local words = KINDS[kind][reversed]
			local row = root:CreateButton(words.name, function() Order.Set(kind, reversed) end)
			if words.says then row:SetTooltip(words.says) end
			if kind == "type" and reversed == Reversed(kind) then row:SetPrimary() end
			if now == kind and way == reversed then row:SetDetail("now") end
		end
	end
	root:CreateDivider()
	local bags = root:CreateButton(AS_BAGS, function() Order.Set("bags") end)
	if not now then bags:SetDetail("now") end
end

function Order.Menu(owner, opts)
	return Shy.UI.ContextMenu(owner, Order.Write, opts)
end

-- Room.lua calls this once every price is loaded.
function Order.Priced()
	if not partial then return end
	partial = false
	serial = serial + 1
	if ns.Window then ns.Window.Refresh() end
end

-- Ages

-- itemID -> how many are in the bags, from the last scan (Scan.lua).
-- Each bag's counts by item, kept while the scan keeps its list: a scan reads again only the bags that
-- changed (a new list for each), so a loot counts one bag, not every slot of every bag.
local counted = setmetatable({}, { __mode = "k" })   -- a bag's slot list -> { [item ID] = count }

local function Counts(list)
	local counts = counted[list]
	if counts then return counts end
	counts = {}
	for _, slot in ipairs(list) do
		local item, count = Store.Unpack(slot)
		local id = item and Store.ItemID(item)
		if id then counts[id] = (counts[id] or 0) + count end
	end
	counted[list] = counts
	return counts
end

local function Held(c)
	local held = {}
	for bag = FIRST, LAST do
		local list = c.bags[bag]
		if list then
			for id, count in pairs(Counts(list)) do held[id] = (held[id] or 0) + count end
		end
	end
	return held
end

local function Track()
	local c = Store.Me()
	if not (c and c.bags and c.bags[FIRST]) then return end
	local age, now = c.age, ns.Now()
	if not age then
		-- The first time, everything was here already.
		age, now = {}, 0
		c.age = age
	end
	local held = Held(c)
	for id, count in pairs(held) do
		local known = age[id]
		if not known then
			age[id] = { now, count }
		else
			if count > known[2] then known[1] = now end
			known[2] = count
		end
	end
	for id in pairs(age) do
		if not held[id] then age[id] = nil end
	end
end

-- For other addons (documented in ShyBags.lua)

function T:Sort(order, reversed)
	Order.Set(order, reversed == true)
	if Kind() then self:OpenWindow() end
	return T.db.order
end

function Order.Init()
	T.db.latest = nil   -- kept by an older version; nothing reads it
	local c = Store.Me()
	if c and not c.age then Track() end
	-- The scan made at login is not compared: only what arrives while you play is new.
	Shy:On("SHY_BAGS_SCANNED", function(guid, source)
		if source == "bags" and guid == Store.Guid() then Track() end
	end)
end

local WORDS = {
	type = { "type", false }, ["type reversed"] = { "type", true },
	cheapest = { "worth", false }, expensive = { "worth", true },
	newest = { "age", false }, oldest = { "age", true },
	bags = { "bags" },
}

T:Command("sort", "show your bags by type, cheapest, expensive, newest or oldest first, or as bags", function(rest)
	local pick = WORDS[strtrim(rest or ""):lower():gsub("%s+", " ")]
	if not pick then
		T:Print("/shy bags sort type, type reversed, cheapest, expensive, newest, oldest or bags")
		return
	end
	Order.Set(pick[1], pick[2])
	local kind = Kind()
	T:Print(kind and ("bags shown " .. KINDS[kind][Reversed(kind)].name:lower() .. ".") or "bags shown as they are.")
end)
