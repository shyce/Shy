-- The loot record: what you looted and what your group won, kept per character after the notices go.
-- Rows hold plain values, never secret ones, in the order they came:
--   { t = time(), k = "mine" | "group", id = item, link = "item:...", name, q = quality, n = count,
--     f = when it was first looted (the row counted up since),
--     place = the zone or dungeon, from = what it came off (a creature, a boss, "Fishing"),
--     who, class = who won it (group), roll, how = "need" | "greed" }
--   { t, k = "coin", n = copper, place }   coin looted, one row per stay
-- One item looted during one stay is one row, counted up. A stay is a place until you leave it or loot
-- nothing for a while.
--
--   ns.Loot.On()                  whether it's recording now
--   ns.Loot.Rows()                every row, oldest first
--   ns.Loot.Stays(filter, words)  the stays, newest first: { place, first, last, rows (newest first), items,
--                                 worth, coin }. filter is "all", "mine" or "group". words is what was typed
--   ns.Loot.Worth(row)            returns copper it fetches now, and "vendor", "auction" (if more) or "coin"
--   ns.Loot.Clear()               forgets all of it
-- Bus SHY_LOOT_RECORD fires when a row comes or changes.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local Loot = {}
ns.Loot = Loot

local K = {
	KEEP = 600,        -- rows kept, the oldest let go first
	TRIM = 50,         -- dropped at once, so trimming isn't done every row
	GAP = 1800,        -- seconds with nothing looted that end a stay
	SAME = 20,         -- seconds within which the game's two reports of one win make one row
	COIN = 1,          -- seconds after the loot window shuts that coin still counts as looted
}
Loot.K = K

local pending = {}            -- loot slot -> what's in it, yours once the game clears it
local open, shut = false, 0   -- the loot window, and when it last shut
local purse                   -- the copper you had when it opened
local source                  -- what is being looted
local bosses = {}             -- encounter -> its name, from the kill
local drops = {}              -- a group roll already written: "encounter:key"
local told = setmetatable({}, { __mode = "k" })   -- rows the game reported by a roll or a boss, pick-up to come

local function Plain(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

local function Book()
	ShyTweaksCharDB = ShyTweaksCharDB or {}
	local char = ShyTweaksCharDB
	char.loot = char.loot or {}
	return char.loot
end

function Loot.On()
	local f = ns.Get("lootRecord")
	return f ~= nil and f.running == true
end

function Loot.Rows() return Book() end

local function Place()
	return Plain(GetRealZoneText()) or ""
end

local held   -- whether the record held anything when it last changed
local function Said()
	Shy:Fire("SHY_LOOT_RECORD")
	-- The settings' Clear row shows only while the record holds something.
	local any = #Book() > 0
	if any ~= held then
		held = any
		Shy.Settings.Refresh()
	end
end

-- The row a new loot joins in this stay: same item, yours, looted the plain way.
local function Standing(rows, id, place, now)
	local last = now
	for i = #rows, 1, -1 do
		local row = rows[i]
		if row.place ~= place or last - row.t > K.GAP then return nil end
		if row.k == "mine" and row.id == id and not row.roll then return row end
		last = row.t
	end
end

-- The row the game already reported another way: the same item for the same person, a moment ago.
local function Twin(rows, id, who, now)
	for i = #rows, 1, -1 do
		local row = rows[i]
		if now - row.t > K.SAME then return nil end
		if row.id == id and row.who == who and row.k ~= "coin" then return row end
	end
end

local function Trim(rows)
	if #rows <= K.KEEP then return end
	local keep = {}
	for i = K.TRIM + 1, #rows do keep[#keep + 1] = rows[i] end
	wipe(rows)
	for i, row in ipairs(keep) do rows[i] = row end
end

-- Reads an item link once. Returns its id, the tooltip's link string, its name and quality.
local function Read(link)
	link = Plain(link)
	if type(link) ~= "string" then return nil end
	local item = link:match("|H(item:[%-%d:]+)|h") or link:match("^(item:[%-%d:]+)$")
	local id = item and tonumber(item:match("^item:(%d+)"))
	if not id then return nil end
	return id, item, link:match("%[(.-)%]"), Plain(C_Item.GetItemQualityByID(link))
end

-- Something you looted. said means a roll or boss loot reported it, so a twin row may exist already.
local function Mine(link, count, from, roll, how, said)
	local id, item, name, quality = Read(link)
	if not id then return end
	local rows, now, place = Book(), time(), Place()
	count = Plain(count) or 1
	local row = said and Twin(rows, id, nil, now) or nil
	if row then
		row.roll, row.how, row.from = row.roll or roll, row.how or how, row.from or from
	else
		row = not said and Standing(rows, id, place, now) or nil
		if row and told[row] and now - row.t <= K.SAME then
			-- The pick-up of what boss loot already reported, counted once.
			told[row] = nil
			row.from = row.from or from
		elseif row then
			row.f = row.f or row.t   -- when it was first looted, where a stay starts
			row.n, row.t = row.n + count, now
			if row.from ~= from then row.from = nil end
		else
			row = { t = now, k = "mine", id = id, link = item, name = name, q = quality, n = count, place = place,
				from = from, roll = roll, how = how }
			rows[#rows + 1] = row
			if said then told[row] = true end
			Trim(rows)
		end
	end
	Said()
end

local function Theirs(link, count, who, class, from, roll, how)
	local feature = ns.Get("lootRecord")
	if not (feature and feature.opt.group) then return end
	local id, item, name, quality = Read(link)
	who = Plain(who)
	if not id or type(who) ~= "string" then return end
	who = Ambiguate(who, "short")
	local rows, now = Book(), time()
	local row = Twin(rows, id, who, now)
	if row then
		row.roll, row.how, row.from = row.roll or roll, row.how or how, row.from or from
	else
		rows[#rows + 1] = { t = now, k = "group", id = id, link = item, name = name, q = quality, n = Plain(count) or 1,
			place = Place(), from = from, who = who, class = Plain(class), roll = roll, how = how }
		Trim(rows)
	end
	Said()
end

local function Coin(copper)
	local rows, now, place = Book(), time(), Place()
	local last = now
	for i = #rows, 1, -1 do
		local row = rows[i]
		if row.place ~= place or last - row.t > K.GAP then break end
		if row.k == "coin" then
			row.n, row.t = row.n + copper, now
			Said()
			return
		end
		last = row.t
	end
	rows[#rows + 1] = { t = now, k = "coin", n = copper, place = place }
	Trim(rows)
	Said()
end

-- What's being looted: "Fishing", or the dead creature you target or point at.
local CORPSE = { "target", "mouseover", "softinteract" }
local function Source()
	if IsFishingLoot() then return PROFESSIONS_FISHING end
	for _, unit in ipairs(CORPSE) do
		local dead = UnitIsDead(unit)
		if not issecretvalue(dead) and dead then
			local name = Plain(UnitName(unit))
			if name then return name end
		end
	end
end

-- Notes each slot, yours once the game clears it. A slot the group rolls for isn't your pick-up.
local function Ready()
	wipe(pending)
	if not open then
		open, purse = true, Shy.Money()
		source = Source()
	end
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == Enum.LootSlotType.Item then
			local _, _, count, _, _, locked = GetLootSlotInfo(slot)
			local link = Plain(GetLootSlotLink(slot))
			if link and not (Plain(locked) == true) then pending[slot] = { link = link, n = Plain(count) or 1 } end
		end
	end
end

local function Cleared(_, _, slot)
	local taken = pending[slot]
	if not taken then return end
	pending[slot] = nil
	Mine(taken.link, taken.n, source)
end

local function Closed()
	open, shut = false, GetTime()
	wipe(pending)
end

-- Coin comes a moment after the window shuts when everything's taken at once.
local function Money(now, was)
	if not Loot.On() or not (now and was) or now <= was then return end
	if open or GetTime() - shut <= K.COIN then Coin(now - was) end
end
Shy:On("SHY_MONEY", Money)

local HOW = { [LOOT_ROLL_TYPE_NEED or 1] = "need", [LOOT_ROLL_TYPE_GREED or 2] = "greed" }

local function Won(_, _, link, count, rollType, roll)
	Mine(link, count, nil, Plain(roll), HOW[Plain(rollType) or 0], true)
end

local function Boss(_, _, id, name)
	id, name = Plain(id), Plain(name)
	if id and name then bosses[id] = name end
end

local function BossLoot(_, _, encounter, _, link, count, who, class)
	local from = bosses[Plain(encounter) or 0]
	who = Plain(who)
	if type(who) ~= "string" then return end
	if Ambiguate(who, "short") == Plain(UnitName("player")) then
		Mine(link, count, from, nil, nil, true)
	else
		Theirs(link, count, who, class, from)
	end
end

-- The game's own list of rolls says who won and with what, once a roll is over.
local function Rolled(_, _, encounter, key)
	encounter, key = Plain(encounter), Plain(key)
	if not (encounter and key) then return end
	local drop = C_LootHistory.GetSortedInfoForDrop(encounter, key)
	local winner = drop and drop.winner
	if not winner then return end
	local mark = encounter .. ":" .. key
	if drops[mark] then return end
	drops[mark] = true
	local state, STATE = Plain(winner.state), Enum.EncounterLootDropRollState
	local how = (state == STATE.NeedMainSpec or state == STATE.NeedOffSpec) and "need"
		or (state == STATE.Greed or state == STATE.Transmog) and "greed" or nil
	local info = C_LootHistory.GetInfoForEncounter(encounter)
	local from = bosses[encounter] or (info and Plain(info.encounterName)) or nil
	if from == "" then from = nil end
	if Plain(winner.isSelf) == true then
		Mine(drop.itemHyperlink, 1, from, Plain(winner.roll), how, true)
	else
		Theirs(drop.itemHyperlink, 1, winner.playerName, winner.playerClass, from, Plain(winner.roll), how)
	end
end

function Loot.Worth(row)
	if row.k == "coin" then return row.n, "coin" end
	local P = Shy.Price
	local vendor = P.Vendor(row.id)
	if not vendor then return nil end
	vendor = vendor * row.n
	local house = P.Fetch(row.id, row.n)
	if house and P.Better(vendor, house) == "auction" then return house, "auction" end
	return vendor, "vendor"
end

local function Yours(row) return row.k ~= "group" end

local function Fits(row, filter, words)
	if filter == "mine" and not Yours(row) then return false end
	if filter == "group" and not (row.k == "group" or row.roll) then return false end
	if not words then return true end
	local text = ((row.name or "") .. " " .. (row.who or "") .. " " .. (row.from or "") .. " " .. (row.place or "")):lower()
	for _, word in ipairs(words) do
		if not text:find(word, 1, true) then return false end
	end
	return true
end

local function Newest(a, b) return a.t > b.t end

function Loot.Stays(filter, typed)
	local words
	for word in tostring(typed or ""):lower():gmatch("%S+") do
		words = words or {}
		words[#words + 1] = word
	end
	local stays, stay = {}, nil
	local rows = Book()
	local last
	for i = #rows, 1, -1 do
		local row = rows[i]
		if not stay or row.place ~= stay.place or last - row.t > K.GAP then
			stay = { place = row.place, first = row.t, last = row.t, rows = {}, items = 0, worth = 0, coin = 0 }
			stays[#stays + 1] = stay
		end
		last = row.t
		stay.first = math.min(stay.first, row.f or row.t)
		if Fits(row, filter, words) then
			if row.k == "coin" then
				stay.coin = stay.coin + row.n
			else
				stay.rows[#stay.rows + 1] = row
				if Yours(row) then
					stay.items = stay.items + row.n
					stay.worth = stay.worth + (Loot.Worth(row) or 0)
				end
			end
		end
	end
	-- A stay with nothing that matches is left out.
	local out = {}
	for _, s in ipairs(stays) do
		if #s.rows > 0 or (s.coin > 0 and not words and filter ~= "group") then
			table.sort(s.rows, Newest)
			out[#out + 1] = s
		end
	end
	return out
end

function Loot.Clear()
	wipe(Book())
	wipe(drops)
	Said()
end

-- How an item was won: need or greed, and the roll.
function Loot.How(row)
	local how = row.how == "need" and NEED or row.how == "greed" and GREED or nil
	if how and row.roll then return how .. " " .. row.roll end
	if row.roll then return tostring(row.roll) end
	return how
end

ns.Feature({
	id = "lootRecord",
	category = "Loot & vendors",
	title = "Loot record",
	desc = "Keeps what you loot, by where you were and what it's worth. Open it from your bags or a loot notice.",
	keywords = "loot record history log drops roll rolls need greed won winner worth gold session run dungeon",
	default = true,
	options = {
		{ key = "group", kind = "checkbox", label = "Your group's wins", default = true,
			desc = "Also keeps what others in your group won, and their roll." },
		{ kind = "button", id = "openLootRecord", label = "What you looted", button = "Open",
			desc = "Opens the record.",
			run = function() if ns.LootWindow then ns.LootWindow.Open() end end },
		{ kind = "button", id = "clearLootRecord", label = "Forget it all", button = "Clear", confirm = true,
			shown = function() return #Book() > 0 end,
			desc = "Empties the record for this character.",
			run = function() Loot.Clear() end },
	},
	events = {
		LOOT_READY = Ready, LOOT_SLOT_CLEARED = Cleared, LOOT_CLOSED = Closed,
		LOOT_ITEM_ROLL_WON = Won, BOSS_KILL = Boss, ENCOUNTER_LOOT_RECEIVED = BossLoot,
		LOOT_HISTORY_UPDATE_DROP = Rolled,
	},
	Enable = function()
		if ns.LootRail then ns.LootRail() end
		Said()
	end,
	Disable = function()
		Closed()
		if ns.LootWindow then ns.LootWindow.Close() end
		if ns.LootRail then ns.LootRail() end
		Said()
	end,
})

T:Command("loot", "what you looted lately, and what it's worth", function()
	if not Loot.On() then
		T:Print("the loot record is off. Turn it on in /shy tweaks.")
	elseif ns.LootWindow then
		ns.LootWindow.Toggle()
	end
end)

-- For tests.
Loot.Mine, Loot.Theirs, Loot.Coin = Mine, Theirs, Coin
