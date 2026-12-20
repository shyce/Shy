-- Upgrades page: auction house gear ranked for the build picked in our UI (Shy.Build and ShyGear).
-- Left: your slots and the best gain in each. Middle: every upgrade found. Right: the picked one and Buy.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop
local Slot = Shy.Slot
local P = ns.Parts

local L = {
	bar = 26, top = 34, side = 212, gap = 8, card = 282, pad = 8, cardPad = 10,
	slotRow = 38, row = 38, trade = 18, trades = 5, rung = 22, ladder = 4,
}

local ROLE_WORD = { damage = "Damage", melee = "Melee", ranged = "Ranged", caster = "Spells", healer = "Healer", tank = "Tank" }
local BUDGETS = {
	{ key = "any", label = "Any price", cap = nil },
	{ key = "wallet", label = "Gold I carry", cap = function() return GetMoney and GetMoney() or nil end },
	{ key = "1g", label = "Under 1g", cap = 10000 },
	{ key = "5g", label = "Under 5g", cap = 50000 },
	{ key = "25g", label = "Under 25g", cap = 250000 },
}
local SORTS = {
	{ key = "upgrade", label = "Best upgrade", short = "Best upgrade" },
	{ key = "value", label = "Best value per gold", short = "Best value" },
	{ key = "price", label = "Lowest price", short = "Lowest price" },
	{ key = "deal", label = "Biggest deal", short = "Biggest deal" },
}
local SORT_BY, BUDGET_BY = {}, {}
for _, s in ipairs(SORTS) do SORT_BY[s.key] = s end
for _, b in ipairs(BUDGETS) do BUDGET_BY[b.key] = b end

local SLOT_KEY_BY_ID = {
	[1] = "head", [2] = "neck", [3] = "shoulder", [5] = "chest", [6] = "waist",
	[7] = "legs", [8] = "feet", [9] = "wrist", [10] = "hands", [11] = "finger", [12] = "finger",
	[13] = "trinket", [14] = "trinket", [15] = "back", [16] = "main", [17] = "off", [18] = "ranged",
}

local page, bar, sideWell, side, slotScroll, slotHolder, midWell, mid, head, scroll, list, emptyText, emptyBtn, cardWell, card
local slotRows = {}
local pad = { slotOrder = {}, mem = {}, pending = nil }
local state = {
	target = nil,        -- nil: follow active talents / ShyGear focus; else a build id or role
	slot = "all",        -- "all", "weapons", "armor", or a slot key ("head", "main", ...)
	soon = true,         -- include upgrades up to 3 levels ahead
	fair = true,         -- hide listings priced > 2.5x known market value
	sidegrades = false,  -- include "same" items
	budget = "any",
	sort = "upgrade",
	pool = {},           -- tag -> { item, key, unit, quantity } discovered this visit
	rows = {},
	bestBySlot = {},     -- slotKey -> best score (%) in pool
	countBySlot = {},    -- slotKey -> count of upgrades in pool
	queue = {},
	activeQuery = false, -- true while this page owns the current browse query
	more = 0,            -- extra pages asked on the current query
	pick = nil, key = nil, asked = nil, ladder = {}, rungIndex = 1,
	bought = {},         -- tag -> { item, name, buyout, count, slotKey, unlock }
	boughtSlots = {},    -- slotKey -> { tag, item, name, buyout, count }
	buying = nil,        -- in-flight PlaceBid record
	buyError = nil,
}
local MULTI_SLOT = { finger = true, trinket = true, main = true, off = true }
local drawn = 0
Shy:On("SHY_THEME", function() drawn = drawn + 1 end)

local function Gear()
	local g = Shy.addons.Gear
	return g and g.Judge and g or nil
end

local function KeyTagID(id, ilvl, suffix)
	if id >= 0 and id < 2097152 and ilvl >= 0 and ilvl < 1024 and suffix >= -16384 and suffix < 16384 then
		return (id * 1024 + ilvl) * 32768 + (suffix + 16384)
	end
	return ("%d:%d:%d"):format(id, ilvl, suffix)
end

local function KeyTag(key)
	if not key or not key.itemID or issecretvalue(key.itemID) then return nil end
	local ilvl = (not issecretvalue(key.itemLevel) and key.itemLevel) or 0
	local suffix = (not issecretvalue(key.itemSuffix) and key.itemSuffix) or 0
	return KeyTagID(key.itemID, ilvl, suffix)
end

local function SameKey(a, b)
	if a == b then return true end
	if not (a and b) then return false end
	return a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0) and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end

-- Returns name, role word, icon, TargetInfo and build. Cached per stamp and target, since one draw asks several times.
local active = {}
local function ActiveBuild()
	local g = Gear()
	local stamp = g and g.Stamp and g:Stamp() or nil
	local target = state.target or false
	if stamp and active.stamp == stamp and active.target == target then
		return active.name, active.role, active.icon, active.info, active.build
	end
	local info = g and g.TargetInfo and g:TargetInfo(state.target) or nil
	local buildObj
	if Shy.Build and Shy.Build.Find then
		-- A role or "spec:N" isn't a build id. TargetInfo's id is the build it weighs, if there is one.
		local id = info and info.id or (not state.target and Shy.Build.Played and Shy.Build.Played() or nil)
		if type(id) == "table" then id = id.id end
		buildObj = id and Shy.Build.Find(id) or nil
	end
	local icon = buildObj and Shy.Build.Icon and Shy.Build.Icon(buildObj) or nil
	local name = (info and info.name) or (buildObj and buildObj.name) or "Your talents"
	local role = (buildObj and ROLE_WORD[buildObj.role]) or (info and ROLE_WORD[info.focus]) or nil
	active.stamp, active.target = stamp, target
	active.name, active.role, active.icon, active.info, active.build = name, role, icon, info, buildObj
	return name, role, icon, info, buildObj
end

local function BudgetCap()
	local b = BUDGET_BY[state.budget]
	if not b or not b.cap then return nil end
	if type(b.cap) == "function" then
		local v = b.cap()
		return (type(v) == "number" and not issecretvalue(v)) and v or nil
	end
	return b.cap
end

local EMPTY = {}
local TIP_RIGHT, TIP_LEFT = { side = "RIGHT" }, { side = "LEFT" }
local NON_GEAR = {
	INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true,
	INVTYPE_BODY = true, INVTYPE_TABARD = true,
	INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true,
}
local AF = Enum.AuctionHouseFilter
local QUALITIES = AF and { AF.CommonQuality, AF.UncommonQuality, AF.RareQuality, AF.EpicQuality, AF.LegendaryQuality } or EMPTY
local query = {
	filters = {},
	args = { searchString = "", sorts = nil, minLevel = 1, maxLevel = 60, filters = nil, itemClassFilters = nil },
	slot = nil,
}
local function SendSlotQuery()
	if ns.Window.Page() ~= "gear" then
		state.activeQuery = false
		return
	end
	local args = query.args
	ns.Note("GearBrowseQuery", query.slot or "all", #args.itemClassFilters, args.maxLevel)
	C_AuctionHouse.SendBrowseQuery(args)
	ns.Window.Stale()
end

local function QuerySlot(slotKey)
	local gear = Gear()
	if not (gear and ns.Scan.IsOpen()) then return end
	local _, _, _, info = ActiveBuild()
	local level = (info and info.level) or (UnitLevel and UnitLevel("player")) or 60
	if issecretvalue(level) or type(level) ~= "number" or level < 1 then level = 60 end
	local maxLevel = math.min(60, level + (state.soon and 3 or 0))
	local classFilters = gear.SlotFilters and gear:SlotFilters(slotKey, state.target) or EMPTY
	local filters = query.filters
	wipe(filters)
	if AF then
		-- UsableOnly only suits your active build. Other targets may want gear you can't wear yet, like level 40 armor.
		if not state.target and AF.UsableOnly then filters[#filters + 1] = AF.UsableOnly end
		for i = 1, #QUALITIES do
			local q = QUALITIES[i]
			if q then filters[#filters + 1] = q end
		end
	end
	query.slot = slotKey
	query.args.sorts = ns.SORTS.browse
	query.args.minLevel = math.max(1, level - 18)
	query.args.maxLevel = maxLevel
	query.args.filters = filters
	query.args.itemClassFilters = classFilters
	state.activeQuery = true
	state.more = 0
	ns.WhenReady("browse", SendSlotQuery)
end

local function NextQueued()
	if #state.queue == 0 then return false end
	local nxt = table.remove(state.queue, 1)
	QuerySlot(nxt)
	return true
end

-- Scans your empty and furthest-behind slots one by one, then all gear.
local rankedScratch = {}
local function ByWeakest(a, b)
	if a.empty ~= b.empty then return a.empty end
	if (a.lag or 0) ~= (b.lag or 0) then return (a.lag or 0) > (b.lag or 0) end
	return a.slot < b.slot
end
local function ScanWeakest()
	local gear = Gear()
	if not (gear and ns.Scan.IsOpen()) then return end
	wipe(state.queue)
	if state.slot ~= "all" then
		QuerySlot(state.slot)
		return
	end
	local summary = gear.SlotSummary and gear:SlotSummary(state.target) or EMPTY
	wipe(rankedScratch)
	for i = 1, #summary do rankedScratch[i] = summary[i] end
	table.sort(rankedScratch, ByWeakest)
	for i = 1, math.min(4, #rankedScratch) do
		state.queue[#state.queue + 1] = rankedScratch[i].key
	end
	state.queue[#state.queue + 1] = "all"
	NextQueued()
end

-- Bounded cache of whether an item ID has random stats, so tooltips are scanned at most once per item.
local randomCache = { by = {}, n = 0, MOST = 2000 }
if Shy.Memory then
	Shy.Memory.Cache("auction: random base", function()
		wipe(randomCache.by)
		randomCache.n = 0
	end, function() return randomCache.n end)
end

-- Judging hundreds of items takes a while, so it runs in turns. Entries still loading are judged again on SHY_GEAR.
local judge = { told = 0, deferred = false, rank = Shy.Turns.RANK.first, cursor = nil }
local poolSpare = {}
local function TakePoolEntry()
	local n = #poolSpare
	if n > 0 then
		local e = poolSpare[n]
		poolSpare[n] = nil
		wipe(e)
		return e
	end
	return {}
end
local function RecyclePool()
	for k, e in pairs(state.pool) do
		if #poolSpare < 500 then poolSpare[#poolSpare + 1] = e end
		state.pool[k] = nil
	end
end

local function AbsorbResults(results)
	local changed = false
	for _, r in ipairs(results or EMPTY) do
		local key = r.itemKey
		local tag = KeyTag(key)
		if tag and r.minPrice and not issecretvalue(r.minPrice) and r.minPrice > 0 then
			local entry = state.pool[tag]
			if not entry then
				entry = TakePoolEntry()
				entry.item, entry.key = key.itemID, key
				state.pool[tag] = entry
				changed = true
			elseif entry.fromBook then
				-- It's listed now, so it's weighed like any listing.
				entry.fromBook, entry.judged, entry.skip = nil, nil, nil
				changed = true
			end
			entry.unit, entry.quantity = r.minPrice, r.totalQuantity or 1
		end
	end
	if changed then judge.cursor = nil end
end

-- Whether an item has random stats ("of the Bear"). Returns nil while its tooltip isn't loaded.
local function RandomBase(item)
	local kept = randomCache.by[item]
	if kept ~= nil then return kept end
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID and ITEM_RANDOM_ENCHANT) then return false end
	local data = C_TooltipInfo.GetItemByID(item)
	if not (data and data.lines) then return nil end
	local found = false
	for _, line in ipairs(data.lines) do
		local text = line.leftText
		if type(text) == "string" and not issecretvalue(text) and text:find(ITEM_RANDOM_ENCHANT, 1, true) then
			found = true
			break
		end
	end
	if randomCache.n >= randomCache.MOST then
		wipe(randomCache.by)
		randomCache.n = 0
	end
	randomCache.by[item] = found
	randomCache.n = randomCache.n + 1
	return found
end

-- Whether an item's armor subclass can be worn by `class` at `maxLevel` (using C_Item.GetItemInfoInstant values).
local function ArmorUsable(class, maxLevel, classID, subClassID)
	local IC, AS = Enum.ItemClass, Enum.ItemArmorSubclass
	if not (class and IC and AS and classID) then return true end
	if classID ~= IC.Weapon and classID ~= IC.Armor then return false end
	if classID ~= IC.Armor or not subClassID or subClassID == AS.Generic then return true end
	if subClassID == AS.Shield then
		return class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN"
	end
	if AS.Libram and subClassID == AS.Libram then return class == "PALADIN" end
	if AS.Idol and subClassID == AS.Idol then return class == "DRUID" end
	if AS.Totem and subClassID == AS.Totem then return class == "SHAMAN" end
	local cap = 4
	if class == "MAGE" or class == "PRIEST" or class == "WARLOCK" then
		cap = AS.Cloth or 1
	elseif class == "ROGUE" or class == "DRUID" then
		cap = AS.Leather or 2
	elseif class == "HUNTER" or class == "SHAMAN" then
		cap = maxLevel >= 40 and (AS.Mail or 3) or (AS.Leather or 2)
	elseif class == "WARRIOR" or class == "PALADIN" then
		cap = maxLevel >= 40 and (AS.Plate or 4) or (AS.Mail or 3)
	end
	return subClassID <= cap
end

-- Adds equippable items from the price book that the pool hasn't seen. Random-suffix ones stay unweighed.
local function SeedFromBook()
	local market = ns.Book.Market and ns.Book.Market()
	if not (market and market.items) then return end
	local _, _, _, info = ActiveBuild()
	local class = info and info.class or nil
	local level = (info and info.level) or (UnitLevel and UnitLevel("player")) or 60
	if issecretvalue(level) or type(level) ~= "number" or level < 1 then level = 60 end
	local maxLevel = level + 3
	state.bookTarget = state.target or false
	local count = 0
	for item, rec in pairs(market.items) do
		if rec.u and (rec.q or 0) > 0 and randomCache.by[item] ~= true
			and (not C_Item.IsEquippableItem or C_Item.IsEquippableItem(item)) then
			local _, _, _, equipLoc, _, classID, subClassID = C_Item.GetItemInfoInstant(item)
			if not (equipLoc and NON_GEAR[equipLoc]) and ArmorUsable(class, maxLevel, classID, subClassID) then
				local _, _, _, _, reqLevel = C_Item.GetItemInfo(item)
				if not (type(reqLevel) == "number" and not issecretvalue(reqLevel) and reqLevel > maxLevel) then
					local tag = KeyTagID(item, 0, 0)
					if tag and not state.pool[tag] then
						local entry = TakePoolEntry()
						entry.item, entry.unit, entry.quantity, entry.fromBook = item, rec.u, rec.q, true
						state.pool[tag] = entry
					end
					count = count + 1
					if count >= 400 then break end
				end
			end
		end
	end
	judge.cursor = nil
end

local function SearchPick()
	if not (state.pick and state.key and ns.Scan.IsOpen()) then return end
	state.asked = state.key
	ns.Search(state.key)
end

local function Pick(item, key)
	state.pick, state.key, state.ladder, state.rungIndex, state.buyError = item, key or (item and C_AuctionHouse.MakeItemKey(item)), {}, 1, nil
	ns.lastPick = item
	SearchPick()
	ns.Window.Stale()
end

local function IsOverpriced(item, unit)
	if not (state.fair and unit and unit > 0) then return false end
	local market = ns.Book.MarketPrice(item)
	return market and market >= 500 and unit > market * 2.5 or false
end

Shy:On("SHY_GEAR", function()
	judge.told = judge.told + 1
	judge.cursor = nil
end)

local function GearStamp(gear)
	return gear.Stamp and gear:Stamp() or judge.told
end

local function Judged(entry, stamp, target)
	return entry.judged == stamp and entry.judgedFor == target and (entry.got or entry.skip or entry.judgedTold == judge.told)
end

local function Wanted(entry, cap)
	return (not cap or (entry.unit and entry.unit <= cap)) and not IsOverpriced(entry.item, entry.unit)
end

local JUDGE_MS, JUDGE_MAX = 1.2, 5
local judgeTimer = false
local JudgeRest
local function QueueJudge()
	judgeTimer = false
	if judge.deferred then Shy.Turns.Do(JudgeRest, judge, judge.rank) end
end
local function DeferJudge()
	judge.deferred = true
	if not judgeTimer then
		judgeTimer = true
		C_Timer.After(0, QueueJudge)
	end
end

-- Judges unjudged entries while the turn has time and item budget (at least one), resuming from judge.cursor next frame.
JudgeRest = Shy.Clocked("auction: gear weighed", function()
	local gear = Gear()
	if not gear then
		judge.deferred = false
		return
	end
	local stamp, target, cap = GearStamp(gear), state.target or false, BudgetCap()
	local _, _, _, info = ActiveBuild()
	local level = (info and info.level) or (UnitLevel and UnitLevel("player")) or 60
	if issecretvalue(level) or type(level) ~= "number" or level < 1 then level = 60 end
	local maxLevel = level + 3
	if judge.stamp ~= stamp or judge.target ~= target or judge.toldKey ~= judge.told
		or judge.cap ~= cap or judge.fair ~= state.fair then
		judge.cursor = nil
		judge.stamp, judge.target, judge.toldKey, judge.cap, judge.fair = stamp, target, judge.told, cap, state.fair
	end
	local started = debugprofilestop()
	local heavy = 0
	local k, entry = next(state.pool, judge.cursor)
	while k ~= nil do
		if not Judged(entry, stamp, target) and Wanted(entry, cap) then
			if heavy > 0 and (heavy >= JUDGE_MAX or not Shy.Turns.Room() or debugprofilestop() - started >= JUDGE_MS) then
				DeferJudge()
				return
			end
			local skip, probed = false, false
			if entry.fromBook then
				local _, _, quality, _, reqLevel, _, _, _, equipLoc = C_Item.GetItemInfo(entry.item)
				if (type(reqLevel) == "number" and not issecretvalue(reqLevel) and reqLevel > maxLevel)
					or (equipLoc and NON_GEAR[equipLoc]) then
					skip = true
				else
					if entry.random == nil then
						if type(quality) == "number" and not issecretvalue(quality) and quality < 2 then
							entry.random = false
						else
							if randomCache.by[entry.item] == nil then probed = true end
							entry.random = RandomBase(entry.item)
						end
					end
					if entry.random == true then skip = true end
				end
			end
			local v, mark
			if not skip and (not entry.fromBook or entry.random == false) then
				probed = true
				if not entry.key then entry.key = C_AuctionHouse.MakeItemKey(entry.item) end
				v, mark = P.Gear(entry.item, entry.key, state.target)
				if not v and not entry.fromBook and C_Item.IsEquippableItem and not C_Item.IsEquippableItem(entry.item) then skip = true end
			end
			entry.got, entry.gotMark, entry.skip = v or false, mark, skip or nil
			entry.judged, entry.judgedFor, entry.judgedTold = stamp, target, judge.told
			if probed then heavy = heavy + 1 end
		end
		judge.cursor = k
		k, entry = next(state.pool, k)
	end
	judge.cursor = nil
	if judge.deferred then
		judge.deferred = false
		ns.Window.Stale()
	end
end)

local sortMode
local function CompareRows(a, b)
	if (a.verdict.kind == "upgrade") ~= (b.verdict.kind == "upgrade") then
		return a.verdict.kind == "upgrade"
	end
	if sortMode == "price" then
		if (a.unit or 0) ~= (b.unit or 0) then return (a.unit or 0) < (b.unit or 0) end
	elseif sortMode == "value" then
		local va = (a.score or 0) / math.max(100, a.unit or 100)
		local vb = (b.score or 0) / math.max(100, b.unit or 100)
		if math.abs(va - vb) > 1e-6 then return va > vb end
	elseif sortMode == "deal" then
		local ma, mb = ns.Book.MarketPrice(a.item) or 0, ns.Book.MarketPrice(b.item) or 0
		local oa = ma > 0 and (1 - (a.unit or ma) / ma) or -99
		local ob = mb > 0 and (1 - (b.unit or mb) / mb) or -99
		if math.abs(oa - ob) > 1e-4 then return oa > ob end
	end
	if math.abs((a.score or 0) - (b.score or 0)) > 1e-4 then
		return (a.score or 0) > (b.score or 0)
	end
	return (a.unit or 0) < (b.unit or 0)
end

-- Returns `state.rows`, filled from the pool. Unjudged entries wait, with `state.judging` set meanwhile.
local function Evaluate()
	wipe(state.rows)
	wipe(state.bestBySlot)
	wipe(state.countBySlot)
	state.judging = false
	local gear = Gear()
	if not gear then return state.rows end
	local cap = BudgetCap()
	local stamp, target = GearStamp(gear), state.target or false
	for _, entry in pairs(state.pool) do
		if not Judged(entry, stamp, target) and Wanted(entry, cap) then
			if Shy.Turns.Do(JudgeRest, judge, judge.rank) then judge.deferred = true end
			break
		end
	end
	for _, entry in pairs(state.pool) do
		if not state.judging and not Judged(entry, stamp, target) and Wanted(entry, cap) then
			state.judging = true
		end
		-- A verdict from an older stamp is used until its turn comes, so the list doesn't jump.
		local v, mark
		if entry.judgedFor == target then v, mark = entry.got or nil, entry.gotMark end
		if v and v.slot and Wanted(entry, cap) then
			local wanted = false
			if v.kind == "upgrade" then
				wanted = true
			elseif v.kind == "later" and state.soon and v.soon then
				wanted = true
			elseif v.kind == "same" and state.sidegrades then
				wanted = true
			end
			if wanted then
				local slotKey = SLOT_KEY_BY_ID[v.slot] or "armor"
				local score = v.keep or v.score or 0
				if v.kind ~= "same" then
					state.countBySlot[slotKey] = (state.countBySlot[slotKey] or 0) + 1
					if not state.bestBySlot[slotKey] or score > state.bestBySlot[slotKey] then
						state.bestBySlot[slotKey] = score
					end
				end
				local match = state.slot == "all" or state.slot == slotKey
					or (state.slot == "weapons" and (slotKey == "main" or slotKey == "off" or slotKey == "ranged"))
					or (state.slot == "armor" and slotKey ~= "main" and slotKey ~= "off" and slotKey ~= "ranged")
				if match then
					entry.verdict, entry.mark, entry.slotKey, entry.score = v, mark, slotKey, score
					state.rows[#state.rows + 1] = entry
				end
			end
		end
	end
	sortMode = state.sort
	table.sort(state.rows, CompareRows)
	return state.rows
end

local ladder, rungs = {}, {}
local function Ladder()
	wipe(ladder)
	if not (state.pick and state.key) then return ladder end
	local n = C_AuctionHouse.GetNumItemSearchResults(state.key) or 0
	for i = 1, math.min(n, L.ladder) do
		local r = C_AuctionHouse.GetItemSearchResultInfo(state.key, i)
		if r and r.buyoutAmount and not issecretvalue(r.buyoutAmount) and (r.quantity or 0) > 0 then
			local rung = rungs[i]
			if not rung then
				rung = {}
				rungs[i] = rung
			end
			rung.quantity, rung.unit, rung.mine, rung.buyout, rung.auction = r.quantity, r.buyoutAmount, r.containsOwnerItem, r.buyoutAmount, r.auctionID
			rung.link = (type(r.itemLink) == "string" and not issecretvalue(r.itemLink)) and r.itemLink or nil
			ladder[#ladder + 1] = rung
		end
	end
	return ladder
end

local function PickedRung()
	local listRungs = state.ladder
	if #listRungs == 0 then return nil, nil end
	local chosen = listRungs[state.rungIndex]
	if chosen and not chosen.mine then return chosen, state.rungIndex end
	for i, rung in ipairs(listRungs) do
		if not rung.mine then
			state.rungIndex = i
			return rung, i
		end
	end
	return nil, nil
end

local function BuyRung(rung)
	if not (rung and rung.auction and not rung.mine and ns.Scan.IsOpen()) then return end
	if state.buying then return end
	if GetMoney and GetMoney() < rung.buyout then return end
	local tag = KeyTag(state.key)
	local bought = tag and state.bought[tag]
	if bought and not bought.unlock then return end
	local entry = tag and state.pool[tag]
	local slotKey = entry and entry.slotKey
	if not slotKey and rung.verdict and rung.verdict.slot then slotKey = SLOT_KEY_BY_ID[rung.verdict.slot] end
	if not slotKey then
		for i = 1, #state.rows do
			local dr = state.rows[i]
			if dr.item == state.pick and SameKey(dr.key, state.key) and dr.slotKey then
				slotKey = dr.slotKey
				break
			end
		end
	end
	if not slotKey then
		local v = P.Gear(state.pick, state.key, state.target)
		if v and v.slot then slotKey = SLOT_KEY_BY_ID[v.slot] end
	end
	local name = state.pick and (P.Name(state.pick, state.key)) or nil
	local bid = {
		item = state.pick, key = state.key, tag = tag, slotKey = slotKey,
		auction = rung.auction, buyout = rung.buyout, name = name, at = GetTime(),
	}
	state.buying, state.buyError = bid, nil
	C_Timer.After(4, function()
		if state.buying == bid then
			state.buying = nil
			ns.Window.Stale()
		end
	end)
	ns.Note("PlaceBid", rung.auction, rung.buyout)
	C_AuctionHouse.PlaceBid(rung.auction, rung.buyout)
	ns.Window.Stale()
	if UI.PadOn() and UI.PadFootSoon then UI.PadFootSoon() end
end

-- Lean is ShyGear's setting. Changing it through Settings re-weighs every verdict.
local function SetLean(key)
	if Shy.Settings and Shy.Settings.Change then Shy.Settings.Change("Gear", "lean", key) end
	ns.Window.Stale()
end

local LEANS = {
	{ value = "damage", text = "Favor damage" },
	{ value = "balanced", text = "Balanced" },
	{ value = "tough", text = "Favor survival" },
}

-- A nil target follows what gear is weighed for now.
local function SetTarget(target)
	state.target = target
	drawn = drawn + 1
	ns.Window.Stale()
end

local function OwnWords(n)
	return n == 1 and "1 weight of yours" or ("%d weights of yours"):format(n)
end

-- `now` marks what gear is weighed for now. Picking it follows your talents.
local function TargetRow(root, target, name, now, detail, own, icon)
	local entry = root:CreateRadio(name,
		function()
			if state.target == nil then return now end
			return state.target == target
		end,
		function() SetTarget(not now and target or nil) end)
	if icon then entry:SetIcon(icon) end
	if detail then entry:SetDetail(detail) end
	if own and own > 0 then entry:SetSub(OwnWords(own)) end
	return entry
end

local function WriteBuildMenu(root)
	local _, role, icon = ActiveBuild()
	local className = UnitClass and select(1, UnitClass("player")) or nil
	local title = root:CreateTitle(className and (className .. " builds") or "Talent builds")
	if icon then title:SetIcon(icon) end
	local spent = Shy.Build and Shy.Build.Spent and Shy.Build.Spent() or 0
	title:SetSub(spent > 0 and ("%d talent points spent"):format(spent) or "Weighed for your class and level")
	if role then title:SetDetail(role) end

	-- Your other talent group shows as "spec:N", which follows a respec.
	local gear = Gear()
	local targets = gear and gear.ScaleTargets and gear:ScaleTargets() or {}
	local other = gear and gear.OtherSpec and gear:OtherSpec() or nil
	local live = Shy.Build and Shy.Build.Played and Shy.Build.Played() or nil
	local otherShown = false
	root:CreateSection("Weigh gear for")
	for _, one in ipairs(targets) do
		if one.kind == "build" then
			local b = Shy.Build and Shy.Build.Find and Shy.Build.Find(one.target) or nil
			local bIcon = b and Shy.Build.Icon and Shy.Build.Icon(b) or nil
			local entry
			if other and one.spec == other.group then
				otherShown = true
				entry = TargetRow(root, other.target, other.name, false, "other spec", one.own, other.icon or bIcon)
			else
				local plays = live ~= nil and live.id == one.target
				entry = TargetRow(root, one.target, one.name, one.now, plays and "you play" or ROLE_WORD[b and b.role], one.own, bIcon)
			end
			if b and b.why then entry:SetTooltip(b.why) end
		end
	end
	if other and not otherShown then TargetRow(root, other.target, other.name, false, "other spec", nil, other.icon) end
	local roles = false
	for _, one in ipairs(targets) do
		if one.kind == "role" then
			if not roles then
				root:CreateSection("Or a role")
				roles = true
			end
			TargetRow(root, one.target, one.name, one.now, nil, one.own)
		end
	end
	local picked = state.target
	if picked and Shy.Build and Shy.Build.Find and Shy.Build.Find(picked) and Shy.Build.Picked and Shy.Build.Picked() ~= picked then
		local adopt = root:CreateButton("Follow this build in Talents", function()
			if Shy.Build.Choose then
				Shy.Build.Choose(picked)
				if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
			else
				Shy.Build.Pick(picked)
			end
			SetTarget(nil)
		end)
		adopt:SetColor(C.good)
	end

	if gear and gear.db then
		root:CreateDivider()
		local options = {}
		for i, lean in ipairs(LEANS) do
			options[i] = { text = lean.text, on = function() return gear.db.lean == lean.value end,
				click = function() SetLean(lean.value) end }
		end
		local choice = root:CreateChoice("Damage or survival", options)
		choice:SetTooltip("How much health and armor count when an item trades damage for them.")
		if gear.OpenWeights then
			root:CreateButton("Stat weights", function() gear:OpenWeights() end)
		end
	end

	local skin = Shy.addons.Skin
	if skin and skin.Talents then
		root:CreateDivider()
		root:CreateButton("Open Talent window", function()
			local tw = skin:Talents()
			if tw and tw.Open then tw.Open() end
		end)
	end
end

local function WriteFilterMenu(root)
	root:CreateSection("Listings")
	local soon = root:CreateCheckbox("Include next 3 levels",
		function() return state.soon end,
		function()
			state.soon = not state.soon
			ns.Window.Stale()
		end)
	soon:SetTooltip("Includes upgrades you can equip within 3 levels.")

	local fair = root:CreateCheckbox("Hide overpriced listings",
		function() return state.fair end,
		function()
			state.fair = not state.fair
			ns.Window.Stale()
		end)
	fair:SetTooltip("Hides listings priced over 2.5× their usual market price.")

	local sideOpt = root:CreateCheckbox("Include close sidegrades",
		function() return state.sidegrades end,
		function()
			state.sidegrades = not state.sidegrades
			ns.Window.Stale()
		end)
	sideOpt:SetTooltip("Includes items that score within a few percent of what you wear.")

	root:CreateSection("Price cap")
	for _, b in ipairs(BUDGETS) do
		local entry = root:CreateRadio(b.label,
			function() return state.budget == b.key end,
			function()
				state.budget = b.key
				ns.Window.Stale()
			end)
		if b.key == "wallet" and GetMoney then
			local m = GetMoney()
			if type(m) == "number" and not issecretvalue(m) then
				entry:SetDetail(UI.Money(m, true, 10))
			end
		end
	end
end

local function WriteSortMenu(root)
	root:CreateSection("Rank upgrades by")
	for _, s in ipairs(SORTS) do
		root:CreateRadio(s.label,
			function() return state.sort == s.key end,
			function()
				state.sort = s.key
				ns.Window.Stale()
			end)
	end
end

local SlotEnter = Shy.Clocked("auction: a slot hovered", function(self)
	self.hot:Show()
	self._gameTip, self._shyTip = nil, nil
	if self.wornLink then
		local tip = UI.GameTipAt(self, self.icon)
		if tip then
			self._gameTip = true
			tip:SetHyperlink(self.wornLink)
			if not tip:IsShown() then GameTooltip:Show() end
		end
	elseif UI.Tip and (P.Truncated(self.name) or P.Truncated(self.sub)) then
		self._shyTip = true
		UI.Tip(self, self.name:GetText(), self.sub:GetText(), TIP_RIGHT)
	end
end)

local SlotLeave = Shy.Clocked("auction: a slot left", function(self)
	self.hot:Hide()
	if self._shyTip then
		self._shyTip = nil
		if UI.TipHide then UI.TipHide(self) end
	end
	if self._gameTip then
		self._gameTip = nil
		if GameTooltip:IsShown() then GameTooltip:Hide() end
	end
end)

local function SlotClick(self)
	if not self.slotKey then return end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	pad.mem.slot = self
	state.slot = self.slotKey
	wipe(state.queue)
	ns.Window.Stale()
	if not UI.PadOn() then return end
	ns.Window.Draw()
	local to = list and list:First()
	if to then
		pad.pending = nil
		ns.Window.Step(to, self)
	elseif state.activeQuery or state.judging then
		pad.pending = self
	end
end

local function SlotRow(i)
	local r = slotRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, slotHolder)
	r:SetHeight(L.slotRow)
	P.Wash(r)
	r.rule = Shop.Rule(r)
	r.rule:SetPoint("BOTTOMLEFT", 4, 0)
	r.rule:SetPoint("BOTTOMRIGHT", -4, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(26, 26)
	r.icon:SetPoint("LEFT", 5, 0)
	r.slot = Slot.New(r, { to = r.icon, icon = r.icon, size = 26, hover = false })
	r.badge = Shop.Text(r, UI.NameFont(UI.TYPE.small), C.good)
	r.badge:SetPoint("TOPRIGHT", -6, -5)
	r.badge:SetJustifyH("RIGHT")
	r.badge:SetWordWrap(false)
	r.name = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
	r.name:SetPoint("TOPLEFT", 39, -5)
	r.name:SetPoint("RIGHT", r.badge, "LEFT", -5, 0)
	r.name:SetWordWrap(false)
	r.sub = Shop.Text(r, UI.TextFont(UI.TYPE.small), C.dim)
	r.sub:SetPoint("BOTTOMLEFT", 39, 5)
	r.sub:SetPoint("BOTTOMRIGHT", -6, 5)
	r.sub:SetWordWrap(false)
	r:SetScript("OnEnter", SlotEnter)
	r:SetScript("OnLeave", SlotLeave)
	r:SetScript("OnClick", SlotClick)
	slotRows[i] = r
	return r
end

local summaryCache = {}
local function CachedSummary(gear)
	if not (gear and gear.SlotSummary) then return EMPTY end
	local stamp = gear.Stamp and gear:Stamp() or nil
	local target = state.target or false
	if stamp and summaryCache.stamp == stamp and summaryCache.target == target and summaryCache.list then
		return summaryCache.list
	end
	local list = gear:SlotSummary(state.target) or EMPTY
	summaryCache.stamp, summaryCache.target, summaryCache.list = stamp, target, list
	return list
end

local function DrawSlots(viewH)
	local gear = Gear()
	local summary = CachedSummary(gear)
	local totalSlotsWithUpgrades = 0
	for _ in pairs(state.countBySlot) do totalSlotsWithUpgrades = totalSlotsWithUpgrades + 1 end
	wipe(pad.slotOrder)

	local y = 0
	local all = SlotRow(1)
	all.slotKey, all.wornLink = "all", nil
	pad.slotOrder[1] = all
	if all.laidY ~= y then
		all.laidY = y
		all:ClearAllPoints()
		all:SetPoint("TOPLEFT", 0, -y)
		all:SetPoint("RIGHT")
	end
	local _, _, buildIcon = ActiveBuild()
	all.icon:SetTexture(buildIcon or 134400)
	all.icon:SetDesaturated(false)
	all.slot:Quality(nil)
	all.name:SetText("All equipment")
	UI.Ink(all.name, C.head)
	all.sub:SetText(totalSlotsWithUpgrades > 0 and ("%d %s with upgrades"):format(totalSlotsWithUpgrades, totalSlotsWithUpgrades == 1 and "slot" or "slots")
		or "every wearable slot")
	UI.Ink(all.sub, totalSlotsWithUpgrades > 0 and C.good or C.dim)
	local totalUpgrades = 0
	for _, c in pairs(state.countBySlot) do totalUpgrades = totalUpgrades + c end
	all.badge:SetText(totalUpgrades > 0 and tostring(totalUpgrades) or "")
	UI.Ink(all.badge, C.good)
	all:Zebra(false)
	all:Pick(state.slot == "all")
	all:Show()
	y = y + L.slotRow + 2

	local used = 1
	for _, s in ipairs(summary) do
		used = used + 1
		local r = SlotRow(used)
		r.slotKey = s.key
		r.wornLink = s.worn and s.worn.link or nil
		pad.slotOrder[#pad.slotOrder + 1] = r
		if r.laidY ~= y then
			r.laidY = y
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetPoint("RIGHT")
		end
		if s.worn then
			r.icon:SetTexture(s.worn.icon or C_Item.GetItemIconByID(s.worn.id) or s.emptyIcon or 134400)
			r.icon:SetDesaturated(false)
			r.slot:Quality(s.worn.quality)
		else
			r.icon:SetTexture(s.emptyIcon or 134400)
			r.icon:SetDesaturated(true)
			r.slot:Quality(0)
		end
		r.name:SetText(s.name)
		UI.Ink(r.name, state.slot == s.key and C.head or C.text)
		local best = state.bestBySlot[s.key]
		local slotBought = state.boughtSlots[s.key]
		if slotBought then
			r.badge:SetText("Bought")
			UI.Ink(r.badge, C.good)
		elseif best and best > 0 then
			r.badge:SetText((best >= 10 and "+%.0f%%" or "+%.1f%%"):format(best))
			UI.Ink(r.badge, C.good)
		else
			r.badge:SetText("")
		end
		if slotBought then
			r.sub:SetText("Bought · " .. (slotBought.name or "check mailbox"))
			UI.Ink(r.sub, C.good)
		elseif s.empty then
			r.sub:SetText("Empty slot")
			UI.Ink(r.sub, C.alert)
		elseif s.worn then
			local lagNote = (s.lag or 0) >= 9 and ("ilvl %d · behind"):format(s.ilvl or 0)
				or (s.ilvl and s.ilvl > 0 and ("ilvl %d · %s"):format(s.ilvl, s.worn.name or "") or (s.worn.name or ""))
			if next(state.pool) and not (best and best > 0) and (s.lag or 0) < 9 then
				r.sub:SetText("Best found · " .. (s.worn.name or ""))
				UI.Ink(r.sub, C.good)
			else
				r.sub:SetText(lagNote)
				UI.Ink(r.sub, (s.lag or 0) >= 9 and C.alert or C.dim)
			end
		end
		r:Zebra(used % 2 == 0)
		r:Pick(state.slot == s.key)
		r:Show()
		y = y + L.slotRow
	end
	for i = used + 1, #slotRows do slotRows[i]:Hide() end
	slotHolder:SetWidth(L.side - L.pad * 2 - ((viewH and y > viewH + 1) and 6 or 0))
	slotHolder:SetHeight(math.max(1, y))
	slotScroll:Update()
end

-- Finds the next unbought upgrade in the current list (preferring a slot not yet upgraded this visit).
local drawnRows, compactRows = {}, false
local function NextUnbought()
	local fallback
	for i = 1, #drawnRows do
		local r = drawnRows[i]
		local t = KeyTag(r.key)
		if t and not state.bought[t] and not (r.item == state.pick and SameKey(r.key, state.key)) then
			if not (r.slotKey and not MULTI_SLOT[r.slotKey] and state.boughtSlots[r.slotKey]) then
				return r
			elseif not fallback then
				fallback = r
			end
		end
	end
	return fallback
end

local function SlotLabelFor(slotKey)
	if not slotKey then return nil end
	for _, sr in ipairs(slotRows) do
		if sr:IsShown() and sr.slotKey == slotKey then return sr.name:GetText() end
	end
	return nil
end

-- Lazily created bought-upgrade celebration / slot-guard banner (zero cost until you win an item).
local function EnsureBoughtBar()
	if card.boughtBar then return card.boughtBar end
	local b = CreateFrame("Frame", nil, card)
	b:SetHeight(46)
	UI.Skin(b, C.bg, C.border)
	b.wash = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	b.wash:SetPoint("TOPLEFT", 1, -1)
	b.wash:SetPoint("BOTTOMRIGHT", -1, 1)
	b.wash:SetColorTexture(1, 1, 1, 1)
	b.bar = b:CreateTexture(nil, "OVERLAY")
	b.bar:SetWidth(2)
	b.bar:SetPoint("TOPLEFT", 1, -1)
	b.bar:SetPoint("BOTTOMLEFT", 1, 1)
	b.bar:SetColorTexture(1, 1, 1, 1)
	b.again = Shop.Button(b, "accent", function()
		local tag = KeyTag(state.key)
		local rec = tag and state.bought[tag]
		if not rec then return end
		rec.unlock = true
		ns.Window.Stale()
		if UI.PadOn() then
			ns.Window.Draw()
			if card.buy and card.buy:IsVisible() then ns.Window.Focus(card.buy) end
		end
	end)
	b.again:Say("Another")
	b.again:SetPoint("BOTTOMRIGHT", -5, 5)
	b.badge = Shop.Text(b, UI.NameFont(UI.TYPE.small), C.good)
	b.badge:SetPoint("TOPRIGHT", -8, -7)
	b.badge:SetJustifyH("RIGHT")
	b.text = Shop.Text(b, UI.NameFont(UI.TYPE.body), C.good)
	b.text:SetPoint("TOPLEFT", 10, -6)
	b.text:SetPoint("RIGHT", b.badge, "LEFT", -6, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b.sub = Shop.Text(b, UI.TextFont(UI.TYPE.small), C.text)
	b.sub:SetPoint("BOTTOMLEFT", 10, 6)
	b.sub:SetPoint("RIGHT", b.again, "LEFT", -6, 0)
	b.sub:SetJustifyH("LEFT")
	b.sub:SetWordWrap(false)
	b:Hide()
	card.boughtBar = b
	return b
end

local function DrawCard(width, cardH)
	local item = state.pick
	local gear = Gear()
	local show = item ~= nil and gear ~= nil
	cardWell:SetShown(show)
	if not show then return end

	local name, quality, icon = P.Name(item, state.key)
	card.icon:SetTexture(icon or 134400)
	card.slot:Quality(quality)
	card.name:SetText(name)
	local qColor = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	if qColor then card.name:SetTextColor(qColor.r, qColor.g, qColor.b) else UI.Ink(card.name, C.text) end

	-- Each listing is judged by its own link, because a random-suffix group holds rolls with different stats.
	state.ladder = Ladder()
	local varies = P.JudgeRungs(state.ladder, state.target)
	local chosen, chosenIdx = PickedRung()
	local tag = KeyTag(state.key)
	local poolEntry = tag and state.pool[tag]
	local stamp, target = GearStamp(gear), state.target or false
	local verdict, mark
	if poolEntry and poolEntry.judged == stamp and poolEntry.judgedFor == target and poolEntry.got then
		verdict, mark = poolEntry.got, poolEntry.gotMark
	else
		verdict, mark = P.Gear(item, state.key, state.target)
	end
	if chosen and chosen.verdict then
		verdict = chosen.verdict
		mark = gear.MarkFor and gear:MarkFor(verdict) or mark
	end
	card.pickLink = chosen and chosen.link or nil
	card.pin:Set(mark)

	local price = ns.Book.Price(item)
	local market = price and price.market
	card.market:SetText(market and ("Market %s"):format(UI.Money(market, true, 11, card.market)) or "No market history yet")

	local over = verdict and verdict.over
	card.wornLink = over and over.link or nil
	if over then
		card.replaceWord:SetText(("Replaces %s%s"):format(over.name or "equipped item",
			(over.ilvl and over.ilvl > 0) and (" (" .. over.ilvl .. ")") or ""))
		local oc = over.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[over.quality]
		if oc then card.replaceWord:SetTextColor(oc.r, oc.g, oc.b) else UI.Ink(card.replaceWord, C.dim) end
	elseif verdict and verdict.kind == "later" then
		card.replaceWord:SetText(("Equips at level %d"):format(verdict.later or 0))
		UI.Ink(card.replaceWord, C.alert)
	else
		card.replaceWord:SetText("Fills an empty slot")
		UI.Ink(card.replaceWord, C.good)
	end

	local bought = tag and state.bought[tag] or nil
	local slotKey = (poolEntry and poolEntry.slotKey) or (verdict and verdict.slot and SLOT_KEY_BY_ID[verdict.slot]) or nil
	local otherSlotBought = (not bought) and slotKey and not MULTI_SLOT[slotKey] and state.boughtSlots[slotKey] or nil
	local buyingThis = state.buying ~= nil and (state.buying.tag == tag or state.buying.item == item)
	local nextUp = (bought and not bought.unlock) and NextUnbought() or nil

	local farm = Shy.addons.Farm
	local canFarm = farm ~= nil and farm.Farmable ~= nil and farm:Farmable(item)
	local maps = Shy.addons.Maps
	local drops = not canFarm and maps and maps.Drops and maps:Drops(item) or nil
	local hasAlt = false
	card.altKind, card.altItem, card.altMap, card.altBoss, card.altNext = nil, nil, nil, nil, nil
	if nextUp then
		local slotWord = SlotLabelFor(nextUp.slotKey)
		card.alt:SetLabel(slotWord and ("Next upgrade  ·  " .. slotWord) or "Next upgrade")
		card.altKind, card.altNext = "next", nextUp
		card.alt:SetPrimary(true)
		hasAlt = true
	elseif canFarm then
		card.alt:SetLabel("Where to farm it")
		card.altKind, card.altItem = "farm", item
		card.alt:SetPrimary(false)
		hasAlt = true
	elseif drops and drops[1] and maps.Dungeon then
		card.alt:SetLabel("View in Dungeon Guide")
		card.altKind, card.altMap, card.altBoss = "dungeon", drops[1].map, drops[1].boss
		card.alt:SetPrimary(false)
		hasAlt = true
	end
	card.alt:SetShown(hasAlt)

	local buildName = ActiveBuild()
	local score = verdict and (verdict.score or 0) or 0
	local scoreText = score ~= 0 and ((math.abs(score) >= 10 and "%+.0f%%" or "%+.1f%%"):format(score)) or ""

	local topY = 52
	if bought or otherSlotBought then
		local b = EnsureBoughtBar()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 0, -topY)
		b:SetPoint("RIGHT")
		if bought then
			b:SetHeight(46)
			UI.Paint(b.bar, C.good, 1)
			UI.SetBorder(b, C.good)
			Shy.Gradient(b.wash, "HORIZONTAL", C.good[1], C.good[2], C.good[3], 0.14, C.good[1], C.good[2], C.good[3], 0.01)
			UI.Ink(b.text, C.good)
			b.text:ClearAllPoints()
			b.text:SetPoint("TOPLEFT", 10, -6)
			b.text:SetPoint("RIGHT", b.badge, "LEFT", -6, 0)
			b.text:SetText((bought.count or 1) > 1 and ("Upgrade won!  (×%d)"):format(bought.count) or "Upgrade won!")
			b.badge:SetText(scoreText)
			b.badge:Show()
			local priceStr = bought.buyout and UI.Money(bought.buyout, true, 10, b.sub) or nil
			b.sub:SetText(priceStr and ("Paid " .. priceStr .. "  ·  Waiting in your mailbox") or "Waiting in your mailbox")
			UI.Ink(b.sub, C.text)
			b.sub:Show()
			local canAgain = open and chosen ~= nil and not bought.unlock and not buyingThis
			b.again:SetShown(canAgain)
			b.sub:ClearAllPoints()
			b.sub:SetPoint("BOTTOMLEFT", 10, 6)
			if canAgain then
				b.sub:SetPoint("RIGHT", b.again, "LEFT", -6, 0)
			else
				b.sub:SetPoint("RIGHT", -8, 0)
			end
			b:Show()
			topY = topY + 52
		else
			b:SetHeight(30)
			UI.Paint(b.bar, C.alert, 1)
			UI.SetBorder(b, C.border)
			Shy.Gradient(b.wash, "HORIZONTAL", C.alert[1], C.alert[2], C.alert[3], 0.10, C.alert[1], C.alert[2], C.alert[3], 0)
			UI.Ink(b.text, C.alert)
			b.text:ClearAllPoints()
			b.text:SetPoint("LEFT", 10, 0)
			b.text:SetPoint("RIGHT", -8, 0)
			b.text:SetText("Already bought " .. (otherSlotBought.name or "an upgrade") .. " for this slot")
			b.badge:Hide()
			b.sub:Hide()
			b.again:Hide()
			b:Show()
			topY = topY + 36
		end
	elseif card.boughtBar then
		card.boughtBar:Hide()
	end

	card.kick1:ClearAllPoints()
	card.kick1:SetPoint("TOPLEFT", 0, -topY)
	card.kick1:SetPoint("RIGHT")
	card.kick1:Say("For " .. (buildName or "your build"), scoreText, score > 0 and C.good or C.dim)

	local parts = verdict and gear.Parts and gear:Parts(verdict) or {}
	local maxTrades = (cardH < 340 or topY > 52) and 3 or L.trades
	local topWorth = 0.5
	for i = 1, math.min(#parts, maxTrades) do
		topWorth = math.max(topWorth, math.abs(parts[i].worth or 0))
	end
	local y = topY + 22
	local shownTrades = 0
	for i = 1, L.trades do
		local tr = card.trades[i]
		local part = i <= maxTrades and parts[i] or nil
		tr:SetShown(part ~= nil)
		if part then
			shownTrades = shownTrades + 1
			P.Zebra(tr, shownTrades % 2 == 0)
			tr:ClearAllPoints()
			tr:SetPoint("TOPLEFT", 0, -y)
			tr:SetPoint("RIGHT")
			local tenth = math.floor(math.abs(part.n) * 10 + 0.5) / 10
			local sign = part.n > 0 and "+" or part.n < 0 and "-" or ""
			local amount = tenth % 1 == 0 and ("%d"):format(tenth) or ("%.1f"):format(tenth)
			tr.stat:SetText(sign .. amount .. " " .. (part.name or part.key))
			tr.gain:SetText(part.says or "")
			local good = (part.worth or 0) > 0.02
			local bad = (part.worth or 0) < -0.02
			UI.Ink(tr.stat, bad and C.dim or C.text)
			UI.Ink(tr.gain, good and C.good or bad and C.bad or C.dim)
			local share = math.min(1, math.abs(part.worth or 0) / topWorth)
			tr.bar:SetShown(math.abs(part.worth or 0) > 0.02)
			tr.bar:SetWidth(math.max(3, (width - 4) * share))
			UI.Paint(tr.bar, good and C.good or bad and C.bad or C.dim, 0.16)
			y = y + L.trade
		end
	end
	if shownTrades == 0 then
		card.noTrades:ClearAllPoints()
		card.noTrades:SetPoint("TOPLEFT", 2, -y - 2)
		card.noTrades:SetText(verdict and verdict.extra and "Special equip or use effect." or "Reading item stats...")
		card.noTrades:Show()
		y = y + 20
	else
		card.noTrades:Hide()
		y = y + 6
	end

	local open = ns.Scan.IsOpen()
	card.kick2:ClearAllPoints()
	card.kick2:SetPoint("TOPLEFT", 0, -y)
	card.kick2:SetPoint("RIGHT")
	card.kick2:Say("Listings", not open and "visit an auctioneer to buy" or (#state.ladder == 0 and "checking..."
		or (varies and "stats differ, pick one" or "click a listing")))
	y = y + 20

	local dockH = 52 + (hasAlt and 26 or 0)
	local series = ns.Book.Series and ns.Book.Series(item, chosen and chosen.unit or nil) or nil
	local wantChart = series ~= nil and series.points ~= nil and #series.points >= 2
	local chartRoom = wantChart and 104 or 0
	if wantChart and (cardH - y - dockH - L.rung * 2) < 92 then
		wantChart, chartRoom = false, 0
	end
	local maxRungs = math.max(1, math.min(L.ladder, math.floor(math.max(22, cardH - y - dockH - chartRoom) / L.rung)))
	local most = 1
	local shownRungs = 0
	for _, rung in ipairs(state.ladder) do most = math.max(most, rung.quantity) end
	for i = 1, L.ladder do
		local r = card.rungs[i]
		local rung = i <= maxRungs and state.ladder[i] or nil
		r:SetShown(rung ~= nil)
		if rung then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y - (i - 1) * L.rung)
			r:SetPoint("RIGHT")
			shownRungs = shownRungs + 1
			r.index = i
			r.rung = rung
			r:Zebra(i % 2 == 0)
			r:Pick(chosenIdx == i)
			r.bar:SetWidth(math.max(4, (width - 4) * rung.quantity / most))
			local vs, vsColor = P.Versus(rung.unit, market)
			local tag = rung.mine and "|cff96beffyours|r" or (vs ~= "" and vs or "")
			local ink = rung.mine and C.dim or (vsColor ~= C.dim and vsColor or C.text)
			if varies and not rung.mine then
				local rv = rung.verdict
				tag = rung.words ~= "" and rung.words or (rv and "no use to you" or "")
				ink = rv and (rv.kind == "upgrade" or rv.kind == "later") and C.good or C.dim
			end
			r.count:SetText(rung.quantity .. " ×" .. (tag ~= "" and ("  " .. tag) or ""))
			UI.Ink(r.count, ink)
			r.money:SetText(UI.Money(rung.unit, true, 11, r.money))
		end
	end

	if wantChart then
		local cy = y + math.max(1, shownRungs) * L.rung + 10
		local pts = series.points
		local defaultSub = series.days >= 2
			and ("%d days  ·  %d %s"):format(series.days, series.scans or #pts, (series.scans or #pts) == 1 and "scan" or "scans")
			or ("%d sightings today"):format(#pts)
		card.kick3:ClearAllPoints()
		card.kick3:SetPoint("TOPLEFT", 0, -cy)
		card.kick3:SetPoint("RIGHT")
		card.kick3:Say("Price history", defaultSub)
		card.kick3:Show()
		card.chart:ClearAllPoints()
		card.chart:SetPoint("TOPLEFT", 0, -cy - 18)
		local chartH = math.min(118, math.max(78, cardH - cy - 18 - dockH - 8))
		local cTone = pts[#pts].price < pts[1].price and C.good or (pts[#pts].price > pts[1].price and C.bad or C.hot)
		card.chart:Set(series, width, chartH, cTone)
		card.chart:Show()
	else
		card.kick3:Hide()
		card.chart:Hide()
	end

	card.dockRule:ClearAllPoints()
	card.dockRule:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 0, 22)
	card.dockRule:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 22)

	local owned = P.Owned(item)
	local dealText, dealColor = "", C.dim
	if state.buyError then
		dealText, dealColor = state.buyError, C.bad
	elseif buyingThis then
		dealText, dealColor = "Completing purchase...", C.dim
	elseif bought and not bought.unlock then
		dealText, dealColor = nextUp and "Sent to your mailbox" or "All found upgrades bought!", C.good
	elseif otherSlotBought then
		dealText, dealColor = "Slot already upgraded this visit", C.alert
	elseif chosen and market and market > 0 then
		dealText, dealColor = P.Versus(chosen.unit, market)
	end
	card.dealWord:SetText(dealText ~= "" and dealText or (open and (#state.ladder > 0 and "Selected listing" or "Waiting for price...") or "Browse mode"))
	UI.Ink(card.dealWord, dealColor)
	card.ownedWord:SetText(owned or "")

	if not open then
		card.buy:SetLabel("Visit an auctioneer to buy")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false, "Open the auction house at an auctioneer to buy.")
	elseif buyingThis then
		card.buy:SetLabel("Buying...")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false)
	elseif bought and not bought.unlock then
		card.buy:SetLabel("Bought  ·  Check mailbox")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false, "Already bought this visit. Check your mailbox, or click Another above.")
	elseif #state.ladder == 0 then
		card.buy:SetLabel("Checking listings...")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false)
	elseif not chosen then
		card.buy:SetLabel("Only yours listed")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false)
	else
		local afford = not GetMoney or GetMoney() >= chosen.buyout
		card.buy:SetLabel((bought and "Buy another  ·  " or "Buy  ·  ") .. UI.Money(chosen.buyout, true, 12))
		card.buy:SetPrimary(afford and not otherSlotBought)
		card.buy:SetUsable(afford, not afford and "Not enough gold." or nil)
	end
end

local function CardTarget(primary)
	if not (cardWell and cardWell:IsVisible()) then return nil end
	if not primary and pad.mem.card and pad.mem.card:IsVisible() and P.In(pad.mem.card, card) then
		return pad.mem.card
	end
	if card.buy and card.buy:IsVisible() then return card.buy end
	for i = 1, L.ladder do
		local r = card.rungs[i]
		if r and r:IsVisible() then return r end
	end
	if card.alt and card.alt:IsVisible() then return card.alt end
	return nil
end

-- The page builds in steps, one per turn, each under 3 ms.

local Steps = {}

Steps[1] = function(frame)
	page = frame
	bar = CreateFrame("Frame", nil, page)
	bar:SetPoint("TOPLEFT", 10, -4)
	bar:SetPoint("TOPRIGHT", -10, -4)
	bar:SetHeight(L.bar)

	if UI.MenuButton then
		bar.build = UI.MenuButton(bar, {
			plate = true, height = 24, inset = 11,
			font = UI.NameFont(UI.TYPE.note),
			tip = "Choose which talent build to weigh gear for",
			write = WriteBuildMenu,
		})
		bar.build:SetPoint("LEFT")
	end
end

Steps[#Steps + 1] = function()
	if UI.MenuButton then
		bar.filter = UI.MenuButton(bar, {
			plate = true, height = 24, inset = 9,
			font = UI.NameFont(UI.TYPE.note),
			tip = "Level range, price filter and budget",
			write = WriteFilterMenu,
		})
		bar.filter:SetPoint("LEFT", bar.build, "RIGHT", 6, 0)
	end
end

Steps[#Steps + 1] = function()
	if UI.MenuButton then
		bar.sort = UI.MenuButton(bar, {
			plate = true, height = 24, inset = 9,
			font = UI.NameFont(UI.TYPE.note),
			tip = "How upgrades are ranked",
			write = WriteSortMenu,
		})
		bar.sort:SetPoint("LEFT", bar.filter, "RIGHT", 6, 0)
	end
end

local function StartScan()
	local at = UI.PadOn() and UI.PadAt() or nil
	ScanWeakest()
	ns.Window.Stale()
	if not UI.PadOn() then return end
	if at == emptyBtn then
		pad.fromScan = true
		if bar and bar.scan and bar.scan:IsVisible() then
			ns.Window.Focus(bar.scan)
		elseif pad.slotOrder[1] and pad.slotOrder[1]:IsVisible() then
			ns.Window.Focus(pad.slotOrder[1])
		end
	elseif at and ((sideWell and P.In(at, sideWell)) or (bar and P.In(at, bar))) then
		pad.pending = at
	else
		pad.fromScan = true
	end
end

Steps[#Steps + 1] = function()
	bar.scan = UI.Button(bar, "Find upgrades", 116, StartScan)
	bar.scan:SetHeight(24)
	if bar.sort then
		bar.scan:SetPoint("LEFT", bar.sort, "RIGHT", 6, 0)
	else
		bar.scan:SetPoint("LEFT")
	end
end

Steps[#Steps + 1] = function()
	sideWell = P.Well(page)
	sideWell:SetPoint("TOPLEFT", 10, -L.top)
	sideWell:SetPoint("BOTTOMLEFT", 10, 6)
	sideWell:SetWidth(L.side)

	side = CreateFrame("Frame", nil, sideWell)
	side:SetPoint("TOPLEFT", L.pad, -L.pad)
	side:SetPoint("BOTTOMRIGHT", -L.pad, 6)
	side.kick = Shop.Kicker(side)
	side.kick:SetPoint("TOPLEFT")
	side.kick:SetPoint("RIGHT")
	side.kick:Say("Your gear", "click a slot")

	slotScroll = UI.ScrollArea(side, L.side - L.pad * 2, 300, { quiet = true, smooth = true })
	slotScroll:SetPoint("TOPLEFT", 0, -22)
	slotScroll:SetPoint("BOTTOMRIGHT")
	slotHolder = slotScroll.content
end

Steps[#Steps + 1] = function()
	midWell = P.Well(page)
	midWell:SetPoint("TOPLEFT", sideWell, "TOPRIGHT", L.gap, 0)
	midWell:SetPoint("BOTTOM", 0, 6)

	mid = CreateFrame("Frame", nil, midWell)
	mid:SetPoint("TOPLEFT", L.pad, -L.pad)
	mid:SetPoint("BOTTOMRIGHT", -L.pad, 6)
	head = Shop.Kicker(mid)
	head:SetPoint("TOPLEFT")
	head:SetPoint("RIGHT")
	scroll = UI.ScrollArea(mid, 300, 300, { quiet = true, smooth = true })
	scroll:SetPoint("TOPLEFT", 0, -22)
	scroll:SetPoint("BOTTOMRIGHT")
	list = P.List(scroll, { height = L.row, click = function(row)
		Pick(row.id, row.key)
		if not UI.PadOn() then return end
		pad.mem.midIndex = row.index
		ns.Window.Draw()
		local to = CardTarget(true)
		if to then ns.Window.Step(to, row) end
	end })

	emptyText = Shop.Text(mid, UI.TextFont(UI.TYPE.body), C.dim)
	emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 14)
	emptyText:Hide()
end

Steps[#Steps + 1] = function()
	emptyBtn = UI.Button(mid, "Find upgrades", 140, StartScan)
	emptyBtn:SetHeight(24)
	emptyBtn:SetPoint("TOP", emptyText, "BOTTOM", 0, -10)
	emptyBtn:Hide()
end

Steps[#Steps + 1] = function()
	cardWell = P.Well(page, { card = true })
	cardWell:SetPoint("TOPRIGHT", -10, -L.top)
	cardWell:SetPoint("BOTTOM", 0, 6)
	cardWell:SetWidth(L.card)

	card = CreateFrame("Frame", nil, cardWell)
	card:SetPoint("TOPLEFT", L.cardPad, -L.cardPad)
	card:SetPoint("BOTTOMRIGHT", -L.cardPad, L.cardPad)
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(40, 40)
	card.icon:SetPoint("TOPLEFT")
	card.slot = Slot.New(card, { to = card.icon, icon = card.icon, size = 40, hover = false })
	card.pin = Slot.Pin(card, card.icon, "TOPLEFT")
	card.tipZone = CreateFrame("Frame", nil, card)
	card.tipZone:SetPoint("TOPLEFT", card.icon, "TOPLEFT", 0, 0)
	card.tipZone:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", 0, 0)
	card.tipZone:EnableMouse(true)
	card.tipZone:SetScript("OnEnter", function()
		if not state.pick then return end
		local tip = UI.GameTipAt(card.tipZone, card.icon)
		if tip then P.ShowItemTip(tip, state.pick, state.key, card.pickLink) end
	end)
	card.tipZone:SetScript("OnLeave", function() GameTooltip:Hide() end)

	card.name = Shop.Text(card, UI.TitleFont(UI.TYPE.lead), C.text)
	card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
	card.name:SetPoint("RIGHT")
	card.name:SetWordWrap(false)
	card.market = Shop.Text(card, UI.NameFont(UI.TYPE.note), C.text)
	card.market:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
	card.replaceBtn = CreateFrame("Button", nil, card)
	card.replaceBtn:SetPoint("TOPLEFT", card.market, "BOTTOMLEFT", 0, -1)
	card.replaceBtn:SetPoint("RIGHT")
	card.replaceBtn:SetHeight(14)
	if UI.PadSkip then UI.PadSkip(card.replaceBtn, true) end
	card.replaceWord = Shop.Text(card.replaceBtn, UI.TextFont(UI.TYPE.small), C.dim)
	card.replaceWord:SetPoint("LEFT")
	card.replaceWord:SetPoint("RIGHT")
	card.replaceWord:SetWordWrap(false)
	card.replaceBtn:SetScript("OnEnter", function(self)
		if card.wornLink then
			local tip = UI.GameTipAt(self, card.icon)
			if tip then
				tip:SetHyperlink(card.wornLink)
				if not tip:IsShown() then GameTooltip:Show() end
			end
		elseif UI.Tip and P.Truncated(card.replaceWord) then
			UI.Tip(self, card.replaceWord:GetText(), nil, TIP_LEFT)
		end
	end)
	card.replaceBtn:SetScript("OnLeave", function(self)
		if UI.TipHide then UI.TipHide(self) end
		GameTooltip:Hide()
	end)
end

Steps[#Steps + 1] = function()
	card.kick1 = Shop.Kicker(card)
	card.kick1:SetPoint("TOPLEFT", 0, -52)
	card.kick1:SetPoint("RIGHT")
	card.trades = {}
	for i = 1, L.trades do
		local tr = CreateFrame("Frame", nil, card)
		tr:SetHeight(L.trade)
		tr.bar = tr:CreateTexture(nil, "BACKGROUND")
		tr.bar:SetPoint("TOPLEFT", 0, -2)
		tr.bar:SetPoint("BOTTOMLEFT", 0, 2)
		tr.bar:SetColorTexture(1, 1, 1, 1)
		tr.stat = Shop.Text(tr, UI.NameFont(UI.TYPE.small), C.text)
		tr.stat:SetPoint("LEFT", 5, 0)
		tr.gain = Shop.Text(tr, UI.NameFont(UI.TYPE.small), C.good)
		tr.gain:SetPoint("RIGHT", -4, 0)
		tr.gain:SetJustifyH("RIGHT")
		tr.stat:SetPoint("RIGHT", tr.gain, "LEFT", -6, 0)
		tr.stat:SetWordWrap(false)
		tr:EnableMouse(true)
		tr:SetScript("OnEnter", function(self)
			if UI.Tip and (P.Truncated(self.stat) or P.Truncated(self.gain)) then
				UI.Tip(self, self.stat:GetText(), self.gain:GetText(), TIP_LEFT)
			end
		end)
		tr:SetScript("OnLeave", function(self)
			if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
		end)
		card.trades[i] = tr
	end
	card.noTrades = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.noTrades:Hide()
end

Steps[#Steps + 1] = function()
	card.kick2 = Shop.Kicker(card)
	card.rungs = {}
	for i = 1, L.ladder do
		local r = CreateFrame("Button", nil, card)
		r:SetHeight(L.rung)
		P.Wash(r)
		r.bar = r:CreateTexture(nil, "BACKGROUND")
		r.bar:SetPoint("TOPLEFT", 0, -3)
		r.bar:SetPoint("BOTTOMLEFT", 0, 3)
		r.bar:SetColorTexture(1, 1, 1, 1)
		Theme.Tint(r.bar, Theme.Accent)
		r.bar:SetAlpha(0.18)
		r.count = Shop.Text(r, UI.NameFont(UI.TYPE.small), C.text)
		r.count:SetPoint("LEFT", 6, 0)
		r.money = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
		r.money:SetPoint("RIGHT", -6, 0)
		r.money:SetJustifyH("RIGHT")
		r.count:SetPoint("RIGHT", r.money, "LEFT", -6, 0)
		r.count:SetWordWrap(false)
		r:SetScript("OnEnter", function(self)
			self.hot:Show()
			local link = self.rung and self.rung.link
			if link then
				local tip = UI.GameTipAt(self, self)
				if tip then P.ShowItemTip(tip, state.pick, state.key, link) end
			elseif UI.Tip and P.Truncated(self.count) then
				UI.Tip(self, self.count:GetText(), self.money:GetText(), TIP_LEFT)
			end
		end)
		r:SetScript("OnLeave", function(self)
			self.hot:Hide()
			if UI.TipHide then UI.TipHide(self) end
			GameTooltip:Hide()
		end)
		r:SetScript("OnClick", function(self)
			if self.rung and not self.rung.mine then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				state.rungIndex = self.index or 1
				ns.Window.Stale()
			end
		end)
		r:SetScript("OnDoubleClick", function(self)
			if self.rung and not self.rung.mine then
				state.rungIndex = self.index or 1
				BuyRung(self.rung)
			end
		end)
		card.rungs[i] = r
	end
end

Steps[#Steps + 1] = function()
	card.kick3 = Shop.Kicker(card)
	card.kick3:Hide()
	card.chart = P.PriceChart(card)
	card.chart:Hide()

	card.buy = UI.Button(card, "Buy", L.card - L.cardPad * 2, function()
		BuyRung(PickedRung())
	end)
	card.buy:SetHeight(28)
	card.buy:SetPoint("BOTTOMLEFT", 0, 0)
	card.buy:SetPoint("BOTTOMRIGHT", 0, 0)
	card.buy:SetPrimary(true)

	card.dealWord = Shop.Text(card, UI.NameFont(UI.TYPE.small), C.dim)
	card.dealWord:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 2, 5)
	card.ownedWord = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.ownedWord:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", -2, 5)
	card.ownedWord:SetJustifyH("RIGHT")
	card.dockRule = Shop.Rule(card)
end

Steps[#Steps + 1] = function()
	card.alt = UI.Button(card, "Where to farm it", 150, function()
		if card.altKind == "next" and card.altNext then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Pick(card.altNext.item, card.altNext.key)
			if UI.PadOn() then
				ns.Window.Draw()
				local to = CardTarget(true)
				if to then ns.Window.Focus(to) end
			end
		elseif card.altKind == "farm" and card.altItem then
			ns.FarmPage.For(card.altItem)
		elseif card.altKind == "dungeon" and Shy.addons.Maps and Shy.addons.Maps.Dungeon then
			Shy.addons.Maps:Dungeon(card.altMap, card.altBoss)
		end
	end)
	card.alt:SetHeight(22)
	card.alt:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 0, 27)
	card.alt:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 27)
	cardWell:Hide()

	UI.PadAction(page, "A", { text = function(at)
		if at == card.buy then
			if card.buy.dimmed then return false end
			return at.text:GetText()
		end
		if card.boughtBar and at == card.boughtBar.again then return "Another" end
		if at == card.alt then return at.text:GetText() end
		if at == emptyBtn or at == bar.scan then return at.text:GetText() end
		if list and list:Has(at) then return "Choose" end
		if at and at.slotKey and P.In(at, slotHolder) then return "Choose" end
		if at and at:GetParent() == card and at.rung then return "Pick" end
		return ACTION_LABEL_SELECT
	end })
	local function CanScan()
		return bar and bar.scan and bar.scan:IsVisible() and not bar.scan.dimmed and bar.scan or nil
	end
	UI.PadAction(page, "X", { text = function()
		if not CanScan() then return nil end
		return state.slot == "all" and "Find upgrades" or (next(state.pool) and "Refresh slot" or "Scan slot")
	end, run = function()
		local b = CanScan()
		if b then StartScan() end
	end })
	UI.PadAction(page, "Y", { text = function()
		if cardWell and cardWell:IsVisible() and card.alt and card.alt:IsVisible() then
			if card.altKind == "next" then return "Next" end
			return card.altKind == "farm" and "Farm" or "Guide"
		end
		if bar and bar.filter and bar.filter:IsVisible() then return "Filters" end
		return nil
	end, run = function()
		if cardWell and cardWell:IsVisible() and card.alt and card.alt:IsVisible() then
			card.alt:Click()
		elseif bar and bar.filter and bar.filter:IsVisible() then
			bar.filter:Click()
		end
	end })
end

-- Pre-create slot rows and visible list rows in small steps so the first click on Upgrades creates none.
for from = 1, 18, 2 do
	Steps[#Steps + 1] = function()
		for i = from, math.min(18, from + 1) do SlotRow(i):Hide() end
	end
end
for _ = 1, 12 do
	Steps[#Steps + 1] = function() list:Warm(1, 12) end
end

local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

local function FillRow(row, i)
	local r = drawnRows[i]
	if not r then
		row:Hide()
		return
	end
	if row.Compact then row:Compact(compactRows) end
	local priced = ns.Book.ItemStamp(r.item)
	local tag = KeyTag(r.key)
	local bought = tag and state.bought[tag] or nil
	local otherSlotBought = (not bought) and r.slotKey and not MULTI_SLOT[r.slotKey] and state.boughtSlots[r.slotKey] or nil
	local boughtState = (bought and bought.count or 0) * 2 + (otherSlotBought and 1 or 0)
	local picked = state.pick == r.item and SameKey(state.key, r.key)
	if row.shows == r and row.known and row.drawn == drawn and row.id == r.item and SameKey(row.key, r.key)
		and row.unit == r.unit and row.verdict == r.verdict and row.slotFilter == state.slot
		and row.priced == priced and row.compact == compactRows and row.boughtState == boughtState then
		if row.picked ~= picked then row:Pick(picked) end
		return
	end
	row.shows, row.drawn, row.unit, row.verdict, row.slotFilter, row.priced, row.boughtState =
		r, drawn, r.unit, r.verdict, state.slot, priced, boughtState
	local v = r.verdict
	row.gearTarget = state.target
	row:Item(r.item, nil, r.key, true)
	row:Mark(bought and nil or r.mark)
	row:SetAlpha(bought and 0.62 or (otherSlotBought and 0.78 or 1))
	local gear = Gear()
	local gain = (gear and v and gear.Words and gear:Words(v)) or ""
	local where = ""
	if state.slot == "all" and r.slotKey then
		for _, sr in ipairs(slotRows) do
			if sr:IsShown() and sr.slotKey == r.slotKey then
				where = (sr.name:GetText() or "") .. "  ·  "
				break
			end
		end
	end
	if bought then
		row:Say(where .. "check your mailbox", C.good)
	elseif v and v.kind == "later" then
		row:Say(("%sLvl %d  ·  %s"):format(where, v.later or 0, gain), C.alert)
	else
		row:Say(where .. (gain ~= "" and gain or "Upgrade"), v and v.kind == "upgrade" and C.good or C.dim)
	end
	local price = ns.Book.Price(r.item)
	local word, color
	if bought then
		word, color = "bought · mailbox", C.good
	elseif otherSlotBought then
		word, color = "slot bought", C.alert
	else
		word, color = P.Versus(r.unit, price and price.market)
		if word == "" and r.fromBook then word, color = "last scan", C.dim end
	end
	row:Price(r.unit, word, color)
	local tr = (ns.Book.Trend and ns.Book.Trend(r.item, r.unit)) or ns.Book.History(r.item)
	row:Trend(tr, tr and #tr >= 2 and (tr[#tr] < tr[1] and C.good or tr[#tr] > tr[1] and C.bad or C.hot) or C.hot)
	row:Pick(picked)
end

local function Draw(_, width, height)
	local bodyH = height - L.top - 6
	-- Evaluate returns the shared state.rows, which a nested redraw can refill mid-layout. Copy into a reused list.
	local rows = drawnRows
	wipe(rows)
	for i, entry in ipairs(Evaluate()) do rows[i] = entry end

	local buildName, role, buildIcon, info = ActiveBuild()
	if bar.build then
		bar.build:SetIcon(buildIcon)
		bar.build:SetLabel(role and (buildName .. "  ·  " .. role) or buildName, state.target and C.hot or C.text, 248)
	end
	if bar.filter then
		local b = BUDGET_BY[state.budget] or BUDGETS[1]
		local reach = state.soon and "Now + 3 lvls" or "Equip now"
		local text = state.budget ~= "any" and (reach .. "  ·  " .. b.label) or reach
		local modified = state.budget ~= "any" or not state.soon or not state.fair or state.sidegrades
		bar.filter:SetLabel(text, modified and C.hot or C.text, 216)
	end
	if bar.sort then
		local s = SORT_BY[state.sort] or SORTS[1]
		bar.sort:SetLabel(s.short, C.text, 152)
	end
	local working = (state.activeQuery and (ns.Waiting("browse") or #state.queue > 0)) or state.judging
	local scanLabel = state.slot == "all" and "Find upgrades" or (next(state.pool) and "Refresh slot" or "Scan slot")
	bar.scan:SetLabel(working and "Finding..." or scanLabel)
	bar.scan:SetUsable(ns.Scan.IsOpen() and not working, "Open the auction house to search live listings.")
	bar.scan:SetPrimary(not next(state.pool) and ns.Scan.IsOpen())

	DrawSlots(bodyH - L.pad - 28)

	if state.pick then
		local found = false
		for _, r in ipairs(rows) do
			if r.item == state.pick and SameKey(r.key, state.key) then
				found = true
				break
			end
		end
		if not found then state.pick, state.key, state.asked = nil, nil, nil end
	end

	local hasCard = state.pick ~= nil
	local sideW = width >= 880 and L.side or 188
	local cardW = width >= 920 and L.card or math.max(236, math.min(L.card, math.floor(width * 0.30)))
	if sideWell.w ~= sideW then
		sideWell.w = sideW
		sideWell:SetWidth(sideW)
	end
	if cardWell.w ~= cardW then
		cardWell.w = cardW
		cardWell:SetWidth(cardW)
	end
	local midWellW = hasCard and math.max(180, width - 10 - sideW - L.gap - L.gap - cardW - 10)
		or math.max(200, width - 10 - sideW - L.gap - 10)
	if midWell.hasCard ~= hasCard or midWell.w ~= midWellW then
		midWell.hasCard, midWell.w = hasCard, midWellW
		midWell:ClearAllPoints()
		midWell:SetPoint("TOPLEFT", sideWell, "TOPRIGHT", L.gap, 0)
		midWell:SetPoint("BOTTOM", 0, 6)
		if hasCard then
			midWell:SetPoint("RIGHT", cardWell, "LEFT", -L.gap, 0)
		else
			midWell:SetPoint("RIGHT", -10, 0)
		end
	end

	local slotTitle = "Upgrades"
	if state.slot ~= "all" then
		for _, r in ipairs(slotRows) do
			if r:IsShown() and r.slotKey == state.slot then
				slotTitle = (r.name:GetText() or "Slot") .. " upgrades"
				break
			end
		end
	end
	local boughtCount = 0
	for _ in pairs(state.bought) do boughtCount = boughtCount + 1 end
	local status = working and "checking the auction house..."
		or (#rows > 0 and ("%d for %s"):format(#rows, buildName)
			or (next(state.pool) and ("none found for %s"):format(buildName) or ("click %s to scan"):format(scanLabel)))
	if not working and boughtCount > 0 then status = status .. ("  \194\183  %d bought"):format(boughtCount) end
	if not working and info and (info.weights or 0) > 0 then status = status .. "  \194\183  your weights" end
	head:Say(slotTitle, status, boughtCount > 0 and not working and C.good or nil)

	emptyText:SetShown(#rows == 0)
	emptyBtn:SetShown(#rows == 0 and ns.Scan.IsOpen() and not working)
	if #rows == 0 then
		emptyBtn:SetLabel(state.slot == "all" and "Find upgrades" or "Scan slot")
		emptyBtn:SetPrimary(not next(state.pool))
		if working then
			emptyText:SetText("Searching the auction house for " .. buildName .. " upgrades...")
		elseif not ns.Scan.IsOpen() then
			emptyText:SetText("Visit an auctioneer to find upgrades for " .. buildName .. ".")
		elseif not next(state.pool) then
			if state.slot == "all" then
				emptyText:SetText("Click Find upgrades to scan the auction house for " .. buildName .. ".")
			else
				local wornName
				for _, sr in ipairs(slotRows) do
					if sr:IsShown() and sr.slotKey == state.slot then wornName = sr.name:GetText() break end
				end
				emptyText:SetText(("Click Scan slot to check %s upgrades for %s."):format(wornName or "this slot", buildName))
			end
		elseif state.budget ~= "any" then
			emptyText:SetText("No upgrades under that price cap. Try raising your budget or scanning another slot.")
		elseif state.slot ~= "all" then
			local wornName
			for _, sr in ipairs(slotRows) do
				if sr:IsShown() and sr.slotKey == state.slot then wornName = sr.name:GetText() break end
			end
			emptyText:SetText(("Your %s is the best we found for %s. Nothing listed beats it right now.\nOther slots on the left may still have upgrades.")
				:format(wornName or "gear", buildName))
		else
			emptyText:SetText("No upgrades found yet. Click a slot on the left, or click Find upgrades.")
		end
	end

	local midInnerW = midWellW - L.pad * 2
	local midViewH = bodyH - L.pad - 28
	compactRows = midInnerW < 310
	scroll.content:SetWidth(midInnerW - ((#rows * L.row) > (midViewH + 1) and 7 or 0))
	list:Lay(#rows, FillRow, bodyH - L.pad - 28)
	scroll:Update()
	DrawCard(cardW - L.cardPad * 2, bodyH - L.cardPad * 2)
	if #rows > 0 and UI.PadOn() then
		if pad.pending then
			local from = pad.pending
			pad.pending = nil
			if UI.PadAt() == from and from:IsVisible() then
				local to = list:First()
				if to then ns.Window.Step(to, from) end
			end
		elseif pad.fromScan then
			pad.fromScan = nil
			local to = list:First()
			if to then ns.Window.Focus(to) end
		end
	end
end

local function SlotTarget()
	if pad.mem.slot and pad.mem.slot:IsVisible() and P.In(pad.mem.slot, slotHolder) then return pad.mem.slot end
	for i = 1, #pad.slotOrder do
		local r = pad.slotOrder[i]
		if r:IsVisible() and r.slotKey == state.slot then return r end
	end
	if pad.slotOrder[1] and pad.slotOrder[1]:IsVisible() then return pad.slotOrder[1] end
	return nil
end

local function MidTarget()
	if list and list.n > 0 then return list:Row(pad.mem.midIndex) or list:First() end
	if emptyBtn and emptyBtn:IsVisible() then return emptyBtn end
	return nil
end

local function BarTarget()
	if pad.mem.bar and pad.mem.bar:IsVisible() and P.In(pad.mem.bar, bar) then return pad.mem.bar end
	if bar then
		if bar.build and bar.build:IsVisible() then return bar.build end
		if bar.filter and bar.filter:IsVisible() then return bar.filter end
		if bar.sort and bar.sort:IsVisible() then return bar.sort end
		if bar.scan and bar.scan:IsVisible() then return bar.scan end
	end
	return nil
end

-- (A slot the pad lands on is scrolled into view by the core, UI.PadArea.)
local function FocusSlot(to)
	if not to then return false end
	return ns.Window.Focus(to)
end

local function First()
	local row = list and list:First()
	if row then return row end
	if not next(state.pool) and emptyBtn and emptyBtn:IsVisible() then return emptyBtn end
	return SlotTarget() or (emptyBtn and emptyBtn:IsVisible() and emptyBtn) or BarTarget()
end

local barOrder = {}
local function BarOrder()
	wipe(barOrder)
	if bar then
		for _, k in ipairs({ "build", "filter", "sort", "scan" }) do
			local b = bar[k]
			if b and b:IsVisible() then barOrder[#barOrder + 1] = b end
		end
	end
	return barOrder
end

local function Edge(dir, at)
	if bar and P.In(at, bar) then
		if dir == "LEFT" or dir == "RIGHT" then
			local order = BarOrder()
			for i = 1, #order do
				if order[i] == at then
					local nxt = order[dir == "RIGHT" and (i + 1) or (i - 1)]
					if nxt then
						pad.mem.bar = nxt
						return ns.Window.Focus(nxt) or true
					end
					break
				end
			end
			return true
		end
		if dir == "DOWN" then
			pad.mem.bar = at
			local to = MidTarget()
			if to then return ns.Window.Focus(to) end
			return FocusSlot(SlotTarget()) or true
		end
		return true
	end
	if sideWell and P.In(at, sideWell) then
		-- (Up and Down within a list that scrolls are the core's: this is past its first or last stop.)
		if dir == "UP" or dir == "DOWN" then
			if dir == "UP" then
				pad.mem.slot = at
				local top = BarTarget()
				if top then return ns.Window.Focus(top) end
			end
			return true
		end
		if dir == "RIGHT" then
			pad.mem.slot = at
			local to = MidTarget() or CardTarget(false)
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	if midWell and P.In(at, midWell) then
		if list and list:Has(at) then
			if dir == "UP" or dir == "DOWN" then
				if dir == "UP" then
					pad.mem.midIndex = at.index
					local top = BarTarget()
					if top then return ns.Window.Focus(top) end
				end
				return true
			end
			pad.mem.midIndex = at.index
		elseif dir == "UP" then
			local top = BarTarget()
			if top then return ns.Window.Focus(top) end
			return true
		elseif dir == "DOWN" then
			return true
		end
		if dir == "LEFT" then return FocusSlot(SlotTarget()) or true end
		if dir == "RIGHT" then
			local to = CardTarget(false)
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	if cardWell and P.In(at, cardWell) then
		if dir == "LEFT" then
			pad.mem.card = at
			local to = MidTarget()
			if to then return ns.Window.Focus(to) end
			return FocusSlot(SlotTarget()) or true
		end
		if dir == "UP" or dir == "DOWN" then
			local order = pad.cardOrder
			if not order then
				order = {}
				pad.cardOrder = order
			end
			wipe(order)
			if card.boughtBar and card.boughtBar:IsVisible() and card.boughtBar.again and card.boughtBar.again:IsVisible() then
				order[#order + 1] = card.boughtBar.again
			end
			for i = 1, L.ladder do
				local r = card.rungs[i]
				if r and r:IsVisible() then order[#order + 1] = r end
			end
			if card.alt and card.alt:IsVisible() then order[#order + 1] = card.alt end
			if card.buy and card.buy:IsVisible() then order[#order + 1] = card.buy end
			for i = 1, #order do
				if order[i] == at then
					local nxt = order[dir == "DOWN" and (i + 1) or (i - 1)]
					if nxt then
						pad.mem.card = nxt
						return ns.Window.Focus(nxt) or true
					end
					break
				end
			end
			if dir == "UP" then
				pad.mem.card = at
				local top = (bar and bar.scan and bar.scan:IsVisible() and bar.scan) or BarTarget()
				if top then return ns.Window.Focus(top) end
			end
			return true
		end
		return true
	end
	return false
end

local function Count()
	local n = 0
	for _ in pairs(state.countBySlot) do n = n + 1 end
	return n, false
end

-- The auction house closed: the upgrades found go with what was listed (the pool goes on the close itself), and the
-- next visit starts on all your slots.
local function Reset()
	state.slot, state.more = "all", 0
	wipe(state.rows)
	wipe(state.bestBySlot)
	wipe(state.countBySlot)
	wipe(pad.mem)
	pad.pending = nil
	if scroll then scroll:Jump(0) end
	if slotScroll then slotScroll:Jump(0) end
end

ns.AddPage({
	key = "gear", label = "Upgrades", order = 1.5,
	shown = function() return Shy.addons.Gear ~= nil end,
	Steps = Steps, Build = Build, Draw = Draw, Count = Count, First = First, Edge = Edge, Reset = Reset,
})

-- `target` is a build id, a role or "spec:N". Nil or "" follows what gear is weighed for now.
local function Open(slotOrID, target)
	if slotOrID then
		state.slot = type(slotOrID) == "number" and (SLOT_KEY_BY_ID[slotOrID] or "all") or slotOrID
	end
	state.target = target ~= "" and target or nil
	local ok = ns.Window.Open("gear")
	ns.Window.Stale()
	return ok
end

ns.GearPage = {
	state = state, Open = Open, Scan = ScanWeakest, QuerySlot = QuerySlot, Seed = SeedFromBook,
	Parts = function() return bar, slotRows, list, card, emptyText, emptyBtn end,
	Slots = function() return pad.slotOrder, slotScroll end,
}

local events = CreateFrame("Frame")
for _, event in ipairs({
	"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
	"ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
	"AUCTION_HOUSE_CLOSED", "PLAYER_EQUIPMENT_CHANGED", "ITEM_KEY_ITEM_INFO_RECEIVED",
}) do
	pcall(events.RegisterEvent, events, event)
end

local function RequestMore()
	if state.activeQuery and ns.Window.Page() == "gear" and not C_AuctionHouse.HasFullBrowseResults() then
		C_AuctionHouse.RequestMoreBrowseResults()
	end
end

local function OnBrowse(added)
	if not state.activeQuery or ns.Window.Page() ~= "gear" then return end
	AbsorbResults(added or C_AuctionHouse.GetBrowseResults() or EMPTY)
	if C_AuctionHouse.HasFullBrowseResults and not C_AuctionHouse.HasFullBrowseResults() and state.more < 2 and C_AuctionHouse.RequestMoreBrowseResults then
		state.more = state.more + 1
		ns.WhenReady("gear-more", RequestMore)
	elseif not NextQueued() then
		state.activeQuery = false
	end
	ns.Window.Stale()
	ns.Window.Restale()
end

local browseWhole = false
local ReadWholeBrowse = Shy.Shop.Later(Shy.Clocked("auction: gear", function()
	browseWhole = false
	OnBrowse(nil)
end))

events:SetScript("OnEvent", Shy.Clocked("auction: gear", function(_, event, arg)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		if not state.activeQuery or ns.Window.Page() ~= "gear" then return end
		browseWhole = true
		ReadWholeBrowse()
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		if browseWhole or not state.activeQuery or ns.Window.Page() ~= "gear" then return end
		OnBrowse(type(arg) == "table" and arg or nil)
	elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
		local b = state.buying
		state.buying, state.buyError = nil, nil
		if b or (state.pick and state.key) then
			local tag = (b and b.tag) or KeyTag(state.key)
			local item = (b and b.item) or state.pick
			local slotKey = b and b.slotKey or (tag and state.pool[tag] and state.pool[tag].slotKey) or nil
			local name = (b and b.name) or (item and (P.Name(item, state.key))) or nil
			if tag then
				local rec = state.bought[tag]
				local count = (rec and rec.count or 0) + 1
				state.bought[tag] = { item = item, name = name, buyout = b and b.buyout or nil, count = count, slotKey = slotKey, unlock = false }
				if slotKey then
					state.boughtSlots[slotKey] = { tag = tag, item = item, name = name, buyout = b and b.buyout or nil, count = count }
				end
			end
			PlaySound(SOUNDKIT.LOOT_WINDOW_COIN_SOUND or SOUNDKIT.AUCTION_WINDOW_OPEN)
			drawn = drawn + 1
		end
		if state.pick and state.key then SearchPick() end
		if ns.Window.Page() == "gear" then
			ns.Window.Stale()
			if UI.PadOn() and UI.PadFootSoon then UI.PadFootSoon() end
		end
	elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
		if state.buying then
			state.buying = nil
			local util = rawget(_G, "AuctionHouseUtil")
			state.buyError = (util and util.GetErrorText and util.GetErrorText(arg)) or "Purchase could not be completed."
			if ns.Window.Page() == "gear" then ns.Window.Stale() end
		end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		browseWhole = false
		state.activeQuery = false
		state.pick, state.key, state.asked = nil, nil, nil
		state.bookTarget = nil
		state.buying, state.buyError = nil, nil
		wipe(state.bought)
		wipe(state.boughtSlots)
		judge.cursor = nil
		wipe(state.queue)
		wipe(state.ladder)
		RecyclePool()
	elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
		if ns.Window.Page() ~= "gear" then return end
		if type(arg) == "number" and not issecretvalue(arg) then
			local hit = state.pick == arg
			if not hit and list then
				for _, row in ipairs(list.rows) do
					if row.shown and (row.id == arg or not row.known) then
						hit = true
						break
					end
				end
			end
			if not hit then return end
		end
		drawn = drawn + 1
		ns.Window.Stale()
	else
		drawn = drawn + 1
		if ns.Window.Page() == "gear" then ns.Window.Stale() end
	end
end))
