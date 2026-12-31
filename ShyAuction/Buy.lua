-- Buy page: categories and search on the left, results in the middle, the picked item's card on the right.
-- With no search the middle shows the deals your scans found, or your saved items.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop
local P = ns.Parts

local L = { side = 212, gap = 8, card = 278, pad = 8, cardPad = 10, row = 34, rung = 22, ladder = 6, step = 8, head = 56, filters = 80, tabs = 21 }

local DEAL_KINDS = {
	{ key = "all", label = "All", short = "All" },
	{ key = "mats", label = "Materials", short = "Mats" },
	{ key = "consumables", label = "Consumables", short = "Consume" },
	{ key = "recipes", label = "Recipes", short = "Recipes" },
	{ key = "gear", label = "Gear", short = "Gear" },
}
local RECENT_MAX = 5
local WATCH_MAX = 4

local page, side, search, searchBtn, catWell, cats, midWell, mid, scroll, list, head, sortBtn, gearChip, savedChip, emptyText, cardWell, card
local pad = { catOrder = {}, mem = {}, pending = nil }
local state = {
	find = "", cat = nil, open = nil, subOpen = nil,
	rows = {}, view = {}, savedRows = {}, pick = nil, ladder = {}, count = 1,
	sort = "price", dealKind = "all", upgradesOnly = false, savedOnly = false, browseSeq = 0, recentVer = 0,
}
local syncingSearch = false
local whole = false
-- Rows with the same result, price and name aren't refilled. Bumping `drawn` makes every row refill.
local drawn = 0
Shy:On("SHY_THEME", function() drawn = drawn + 1 end)
Shy:On("SHY_GEAR", function() drawn = drawn + 1 end)
Shy:On("SHY_BUILD", function() drawn = drawn + 1 end)

local function Favorites()
	local f = T.db.favorites
	if not f then
		f = {}
		T.db.favorites = f
	end
	return f
end

local function IsSaved(item)
	if not item then return false end
	if ns.Watchlist then return ns.Watchlist.Has(item, "buy") end
	return Favorites()[item] == true
end

local function HasFavorites()
	if ns.Watchlist then return ns.Watchlist.Count("buy") > 0 end
	return next(Favorites()) ~= nil
end

-- The game's category table: read only. The WoW Token category is left out.
local cats_
local function Categories()
	if not cats_ and AuctionCategories then
		cats_ = {}
		for _, cat in ipairs(AuctionCategories) do
			if not (cat.HasFlag and cat:HasFlag("WOW_TOKEN_FLAG")) then cats_[#cats_ + 1] = cat end
		end
	end
	return cats_ or {}
end

local O = Enum.AuctionHouseSortOrder
local SORTS = {
	{ key = "price", label = "Lowest price", short = "Price ↑", browse = O and O.Price and { { sortOrder = O.Price, reverseSort = false }, O.Name and { sortOrder = O.Name, reverseSort = false } or nil } or nil },
	{ key = "priceDesc", label = "Highest price", short = "Price ↓", browse = O and O.Price and { { sortOrder = O.Price, reverseSort = true }, O.Name and { sortOrder = O.Name, reverseSort = false } or nil } or nil },
	{ key = "deal", label = "Biggest deal", short = "Best deal" },
	{ key = "upgrade", label = "Best upgrade", short = "Best upgrade", gear = true },
	{ key = "name", label = "Name", short = "Name", browse = O and O.Name and { { sortOrder = O.Name, reverseSort = false } } or nil },
}
local SORT_BY = {}
for _, s in ipairs(SORTS) do SORT_BY[s.key] = s end

local function BrowseSorts()
	local s = SORT_BY[state.sort]
	return (s and s.browse) or ns.SORTS.browse
end

-- The auction house answers one query at a time. A query sent while it's busy waits (ns.WhenReady), newest only.
local pendingBrowse
local function SendBrowse()
	local q = pendingBrowse
	if not q then return end
	ns.Note("SendBrowseQuery", q.searchString, #q.itemClassFilters)
	C_AuctionHouse.SendBrowseQuery(q)
	ns.Window.Stale()
end
local function Ask(query)
	pendingBrowse = query
	ns.WhenReady("browse", SendBrowse)
end

-- With any filter set, every quality from the minimum up is sent too, as the game's window does.
local F = Enum.AuctionHouseFilter
local QUALITY = F and { [0] = F.PoorQuality, F.CommonQuality, F.UncommonQuality, F.RareQuality, F.EpicQuality, F.LegendaryQuality } or { [0] = 6, 7, 8, 9, 10, 11 }
local QUALITY_WORDS = { [0] = "Any quality", "Common+", "Uncommon+", "Rare+", "Epic+", "Legendary" }

local function Filter()
	local f = T.db.filter
	if not f then
		f = { usable = false, exact = false, quality = 0, min = 0, max = 0 }
		T.db.filter = f
	end
	return f
end

local function Narrowed()
	local f = Filter()
	return f.usable or f.exact or (f.quality or 0) > 0 or (f.min or 0) > 0 or (f.max or 0) > 0
end

local filtersScratch, catFiltersScratch, hitsScratch = {}, {}, {}
local browseQuery = { searchString = "", sorts = nil, minLevel = 0, maxLevel = 0, filters = filtersScratch, itemClassFilters = catFiltersScratch }
local EMPTY_FILTERS = {}

local function Filters()
	wipe(filtersScratch)
	if not Narrowed() then return filtersScratch end
	local f = Filter()
	if f.usable and F then filtersScratch[#filtersScratch + 1] = F.UsableOnly end
	if f.exact and F and F.ExactMatch then filtersScratch[#filtersScratch + 1] = F.ExactMatch end
	for q = f.quality or 0, #QUALITY do
		if QUALITY[q] then filtersScratch[#filtersScratch + 1] = QUALITY[q] end
	end
	return filtersScratch
end

-- A category's filters. A mid-level grouping like One-Handed has none, so its children's filters are used.
local function AppendCatFilters(cat, out)
	if not cat then return end
	if cat.filters and #cat.filters > 0 then
		for i = 1, #cat.filters do out[#out + 1] = cat.filters[i] end
		return
	end
	for _, sub in ipairs(cat.subCategories or EMPTY_FILTERS) do
		AppendCatFilters(sub, out)
	end
end

local function CatFilters(cat)
	wipe(catFiltersScratch)
	if cat then AppendCatFilters(cat, catFiltersScratch) end
	return catFiltersScratch
end

-- `wide` searches the same words across every category, used when the picked one found nothing.
local function Browse(wide)
	local cat = state.cat
	state.pinned = nil
	if state.find == "" and not cat and not Narrowed() then
		state.browsing, state.hits, state.wide = false, nil, nil
		return
	end
	state.savedOnly = false
	state.browsing, state.wide, state.more = true, wide and true or nil, false
	state.browseSeq = state.browseSeq + 1
	if not wide then state.hits = nil end
	wipe(state.rows)
	local f = Filter()
	local classFilters = (cat and not wide) and CatFilters(cat) or EMPTY_FILTERS
	local filters = Filters()
	if cat and cat.implicitFilter and not wide then
		local seen = false
		for _, each in ipairs(filters) do if each == cat.implicitFilter then seen = true end end
		if not seen then
			if #filters == 0 then
				for q = 0, #QUALITY do if QUALITY[q] then filters[#filters + 1] = QUALITY[q] end end
			end
			filters[#filters + 1] = cat.implicitFilter
		end
	end
	browseQuery.searchString = state.find
	browseQuery.sorts = BrowseSorts()
	browseQuery.minLevel = f.min or 0
	browseQuery.maxLevel = f.max or 0
	browseQuery.filters = filters
	browseQuery.itemClassFilters = classFilters
	Ask(browseQuery)
end

-- True when the category, or any category under it, holds this kind of item.
local function Holds(cat, class, subclass, inv)
	local filters = cat.filters
	if filters and #filters > 0 then
		for _, f in ipairs(filters) do
			if f.classID == class and (f.subClassID == nil or f.subClassID == subclass)
				and (f.inventoryType == nil or inv == nil or f.inventoryType == inv) then
				return true
			end
		end
		return false
	end
	for _, sub in ipairs(cat.subCategories or {}) do
		if Holds(sub, class, subclass, inv) then return true end
	end
	return false
end

local lit = {}
if Shy.Memory then Shy.Memory.Cache("auction: categories by kind", function() wipe(lit) end) end
local function Lit(class, subclass, inv)
	local kind = class * 65536 + (subclass or 255) * 256 + (inv or 255)
	local list = lit[kind]
	if list then return list end
	list = {}
	for _, cat in ipairs(Categories()) do
		if Holds(cat, class, subclass, inv) then
			list[#list + 1] = cat
			for _, sub in ipairs(cat.subCategories or {}) do
				if Holds(sub, class, subclass, inv) then
					list[#list + 1] = sub
					for _, leaf in ipairs(sub.subCategories or {}) do
						if Holds(leaf, class, subclass, inv) then list[#list + 1] = leaf end
					end
				end
			end
		end
	end
	if cats_ then lit[kind] = list end
	return list
end

-- Counts rows from `from` on under every category that holds them. Returns hits: { [category] = count }.
local function Hits(hits, rows, from)
	local invFn = C_Item.GetItemInventoryTypeByID
	for i = from, #rows do
		local item = rows[i].item
		local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
		if class then
			local inv = invFn and invFn(item) or nil
			local list = Lit(class, subclass, inv)
			for j = 1, #list do
				local cat = list[j]
				hits[cat] = (hits[cat] or 0) + 1
			end
		end
	end
	return hits
end

local function Gear()
	local g = Shy.addons.Gear
	return g and g.Judge and g or nil
end

-- The name of what gear is weighed for. Returns a build ("Frost"), or a role while one is weighed ("Tanking").
local function BuildName()
	local g = Gear()
	local info = g and g.TargetInfo and g:TargetInfo() or nil
	return info and info.name or nil
end

-- "Best upgrade" sort. Tier comes before score, so gear above your level never outranks what you can wear.
local rankTier, rankScore = {}, {}
local function UpgradeRank(r)
	local v = P.Gear(r.item, r.key)
	if not v then return 0, 0 end
	local myLevel = UnitLevel and UnitLevel("player") or 0
	local req = v.later or (v.item and v.item.reqLevel) or 0
	if v.kind == "upgrade" and (myLevel <= 0 or req <= myLevel) then
		return 5, v.keep or 0
	end
	if v.kind == "later" or (v.kind == "upgrade" and myLevel > 0 and req > myLevel) then
		if v.soon or (myLevel > 0 and req > 0 and req - myLevel <= 3) then
			return 4, v.keep or 0
		end
		-- Far above your level: closer required level first, then upgrade gain.
		local lvl = req > 0 and req or 999
		return 3, -lvl * 100000 + math.min(99999, math.max(0, v.keep or 0))
	end
	if v.kind == "same" then return 2, v.score or 0 end
	if v.kind == "worse" then return 1, v.score or -900 end
	return 0, -1000
end
local function ByUpgrade(a, b)
	local ta, tb = rankTier[a] or 0, rankTier[b] or 0
	if ta ~= tb then return ta > tb end
	local sa, sb = rankScore[a] or 0, rankScore[b] or 0
	if sa ~= sb then return sa > sb end
	return (a.unit or 0) < (b.unit or 0)
end

local sortNames = {}
local function ByName(a, b)
	return (sortNames[a] or "") < (sortNames[b] or "")
end
local function BySavedName(a, b)
	return (a.sortName or "") < (b.sortName or "")
end
local function ByDeal(a, b)
	local ma, mb = ns.Book.MarketPrice(a.item) or 0, ns.Book.MarketPrice(b.item) or 0
	local oa = ma > 0 and (1 - (a.unit or ma) / ma) or -99
	local ob = mb > 0 and (1 - (b.unit or mb) / mb) or -99
	if oa ~= ob then return oa > ob end
	return (a.unit or 0) < (b.unit or 0)
end
local function ByPriceAsc(a, b)
	return (a.unit or math.huge) < (b.unit or math.huge)
end
local function ByPriceDesc(a, b)
	return (a.unit or 0) > (b.unit or 0)
end

local savedIds, savedPool, savedKeys = {}, {}, {}
if Shy.Memory then
	Shy.Memory.Cache("auction: buy saved keys", function() wipe(savedKeys) end)
end
local function SavedKey(item)
	local k = savedKeys[item]
	if not k then
		k = C_AuctionHouse.MakeItemKey(item)
		savedKeys[item] = k
	end
	return k
end
local function SavedRows()
	local out = state.savedRows
	wipe(out)
	local n = 0
	if ns.Watchlist then
		local ids = ns.Watchlist.Ids("buy", savedIds)
		for i = 1, #ids do
			local item = ids[i]
			local p = ns.Book.Price(item)
			n = n + 1
			local row = savedPool[n]
			if not row then
				row = {}
				savedPool[n] = row
			end
			row.item, row.key = item, SavedKey(item)
			row.unit = p and (p.unit or p.market) or nil
			row.quantity = p and p.quantity or 0
			row.sortName = P.Name(item) or ""
			out[n] = row
		end
	else
		for item in pairs(Favorites()) do
			local p = ns.Book.Price(item)
			n = n + 1
			local row = savedPool[n]
			if not row then
				row = {}
				savedPool[n] = row
			end
			row.item, row.key = item, SavedKey(item)
			row.unit = p and (p.unit or p.market) or nil
			row.quantity = p and p.quantity or 0
			row.sortName = P.Name(item) or ""
			out[n] = row
		end
	end
	table.sort(out, BySavedName)
	return out
end

-- The rows of Deals now, kept still so clicking a deal never moves rows under your cursor. Rebuilt only after a full
-- scan, when the category, threshold or market changes, or when the auction house opens again.
local dealSnap = { rows = {}, pool = {}, byItem = {}, checked = {}, dirty = true }
local function DealsRows()
	local least = (T.db.deals or 10) / 100
	local kind = state.dealKind or "all"
	local k = ns.Book.Key and ns.Book.Key() or nil
	local stamp = ns.Book.ScanStamp and ns.Book.ScanStamp() or 0
	if dealSnap.dirty or dealSnap.least ~= least or dealSnap.kind ~= kind or dealSnap.key ~= k or dealSnap.stamp ~= stamp then
		dealSnap.dirty, dealSnap.least, dealSnap.kind, dealSnap.key, dealSnap.stamp = false, least, kind, k, stamp
		local src = ns.Book.Deals(60, least, kind)
		local out, pool, by = dealSnap.rows, dealSnap.pool, dealSnap.byItem
		wipe(out)
		wipe(by)
		wipe(dealSnap.checked)
		for i = 1, #src do
			local d = src[i]
			local r = pool[i]
			if not r then
				r = {}
				pool[i] = r
			end
			r.item, r.unit, r.market, r.quantity = d.item, d.unit, d.market, d.quantity
			r.off, r.save, r.score, r.class = d.off, d.save, d.score, d.class
			out[i] = r
			by[d.item] = r
		end
	end
	return dealSnap.rows
end

local function CheckLiveDeal(item)
	local snap = item and dealSnap.byItem[item]
	if not snap then return end
	local liveUnit, liveQty = nil, 0
	local n = C_AuctionHouse.GetNumCommoditySearchResults(item) or 0
	if n > 0 then
		for i = 1, n do
			local r = C_AuctionHouse.GetCommoditySearchResultInfo(item, i)
			if r and r.unitPrice and not issecretvalue(r.unitPrice) and not issecretvalue(r.quantity) and (r.quantity or 0) > 0 then
				if not liveUnit or r.unitPrice < liveUnit then liveUnit = r.unitPrice end
				liveQty = liveQty + r.quantity
			end
		end
	elseif state.key and state.key.itemID == item then
		local m = C_AuctionHouse.GetNumItemSearchResults(state.key) or 0
		for i = 1, m do
			local r = C_AuctionHouse.GetItemSearchResultInfo(state.key, i)
			if r and r.buyoutAmount and not issecretvalue(r.buyoutAmount) and not issecretvalue(r.quantity) and (r.quantity or 0) > 0 then
				if not liveUnit or r.buyoutAmount < liveUnit then liveUnit = r.buyoutAmount end
				liveQty = liveQty + r.quantity
			end
		end
	end
	local soldOut = liveQty <= 0 or not liveUnit
	local least = (T.db.deals or 10) / 100
	local noLonger = (not soldOut) and snap.market and snap.market > 0 and (1 - liveUnit / snap.market) < least
	local rose = (not soldOut) and snap.unit and liveUnit > snap.unit
	local rec = dealSnap.checked[item]
	if not rec then
		rec = { ver = 0 }
		dealSnap.checked[item] = rec
	end
	rec.unit, rec.quantity = liveUnit, liveQty
	rec.soldOut = soldOut
	rec.stale = soldOut or noLonger or rose
	rec.checking = false
	rec.ver = rec.ver + 1
end

-- Returns the middle's rows: saved items, browse results, or the frozen deals snapshot when nothing is searched.
local function Rows()
	local raw = state.savedOnly and SavedRows()
		or (state.browsing and state.rows or DealsRows())
	local gear = Gear()
	local filterUpgrades = state.upgradesOnly and gear ~= nil
	local sort = state.sort
	if not state.savedOnly and not filterUpgrades and (sort == "price" or (not state.browsing and sort == "deal")) then
		return raw
	end
	local out = state.view
	wipe(out)
	for i = 1, #raw do
		local r = raw[i]
		if filterUpgrades then
			local _, mark = P.Gear(r.item, r.key)
			if mark then out[#out + 1] = r end
		else
			out[#out + 1] = r
		end
	end
	if sort == "deal" then
		table.sort(out, ByDeal)
	elseif sort == "upgrade" and gear then
		wipe(rankTier)
		wipe(rankScore)
		for i = 1, #out do
			local tier, score = UpgradeRank(out[i])
			rankTier[out[i]], rankScore[out[i]] = tier, score
		end
		table.sort(out, ByUpgrade)
		wipe(rankTier)
		wipe(rankScore)
	elseif not state.browsing or state.savedOnly then
		if sort == "priceDesc" then
			table.sort(out, ByPriceDesc)
		elseif sort == "name" then
			wipe(sortNames)
			for i = 1, #out do sortNames[out[i]] = out[i].sortName or P.Name(out[i].item, out[i].key) or "" end
			table.sort(out, ByName)
			wipe(sortNames)
		else
			table.sort(out, ByPriceAsc)
		end
	end
	return out
end

-- Turns results into rows. Row tables are kept for the next search to reuse, since a browse can return hundreds.
local spare = {}
local function Take(results)
	local rows = state.rows
	for _, r in ipairs(results) do
		local key = r.itemKey
		if key and not issecretvalue(key.itemID) then
			local n = #rows + 1
			local row = spare[n]
			if not row then
				row = {}
				spare[n] = row
			end
			row.item, row.key, row.unit, row.quantity = key.itemID, key, r.minPrice, r.totalQuantity
			rows[n] = row
		end
	end
end

local NOTHING = {}
local function Heard(added)
	if not state.browsing then return end
	state.more = false
	if added == nil then wipe(state.rows) end
	local from = #state.rows + 1
	Take(added or C_AuctionHouse.GetBrowseResults() or NOTHING)
	local rows = state.rows
	if #rows == 0 and state.cat and state.find ~= "" and not state.wide and C_AuctionHouse.HasFullBrowseResults() then
		Browse(true)
		return
	end
	if state.wide then
		if from == 1 or not state.hits then
			wipe(hitsScratch)
			state.hits, from = hitsScratch, 1
		end
		Hits(state.hits, rows, from)
	end
	ns.Window.Stale()
end

local function Search()
	state.asked = state.pick
	state.askedKey = state.key
	state.heardKey = nil
	ns.Search(state.key)
end

local function SameKey(a, b)
	if a == b then return true end
	if not (a and b) then return false end
	return a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0) and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end

local function Pick(item, key, pinned)
	state.pick, state.key, state.ladder, state.pinned = item, key or C_AuctionHouse.MakeItemKey(item), {}, pinned == true or nil
	ns.Purchase.Drop()
	ns.lastPick = item
	state.count = 1
	Search()
	ns.Window.Stale()
end

-- For T:Find(item[, key]). Runs before Window.Open("buy"), so the page draws with the item picked and sends one query.
local function FindItem(item, key)
	if not key then
		for i = 1, #state.rows do
			local r = state.rows[i]
			if r.item == item and r.key then
				key = r.key
				break
			end
		end
	end
	key = key or C_AuctionHouse.MakeItemKey(item)
	state.searchAt = nil
	state.browseSeq = state.browseSeq + 1
	whole = false
	ns.Forget("browse")
	ns.Forget("more")
	state.find, state.cat, state.open, state.subOpen = "", nil, nil, nil
	state.browsing, state.wide, state.hits, state.more, state.savedOnly = false, nil, nil, false, false
	wipe(state.rows)
	if search and search:GetText() ~= "" then
		syncingSearch = true
		search:SetText("")
		syncingSearch = false
	end
	state.pick, state.key, state.pinned = item, key, true
	state.count = 1
	state.asked, state.askedKey, state.heardKey = nil, nil, nil
	wipe(state.ladder)
	ns.Purchase.Drop()
	ns.lastPick = item
end

local ladder, rungs = {}, {}
local function Rung(quantity, unit, mine, buyout, auction, link)
	local i = #ladder + 1
	local rung = rungs[i]
	if not rung then
		rung = {}
		rungs[i] = rung
	end
	rung.quantity, rung.unit, rung.mine, rung.buyout, rung.auction = quantity, unit, mine, buyout, auction
	rung.link = (type(link) == "string" and not issecretvalue(link)) and link or nil
	ladder[i] = rung
end
local function Ladder()
	local item = state.pick
	wipe(ladder)
	if not item then return ladder end
	local n = C_AuctionHouse.GetNumCommoditySearchResults(item) or 0
	if n > 0 then
		state.commodity = true
		for i = 1, math.min(n, L.ladder) do
			local r = C_AuctionHouse.GetCommoditySearchResultInfo(item, i)
			if r and not issecretvalue(r.unitPrice) then Rung(r.quantity, r.unitPrice, (r.numOwnerItems or 0) > 0) end
		end
		return ladder
	end
	state.commodity = false
	n = C_AuctionHouse.GetNumItemSearchResults(state.key) or 0
	for i = 1, math.min(n, L.ladder) do
		local r = C_AuctionHouse.GetItemSearchResultInfo(state.key, i)
		if r and r.buyoutAmount and not issecretvalue(r.buyoutAmount) and (r.quantity or 0) > 0 then
			Rung(r.quantity, r.buyoutAmount, r.containsOwnerItem, r.buyoutAmount, r.auctionID, r.itemLink)
		end
	end
	return ladder
end

local function CheapestNonMine()
	for _, rung in ipairs(state.ladder) do
		if not rung.mine and rung.auction then return rung end
	end
	return nil
end

local function Quote()
	local item, count, total = ns.Purchase.Quoted()
	if item == state.pick and count == state.count then return total end
end

local function Buy(rung)
	if state.commodity then
		if Quote() then
			ns.Purchase.Pay()
		else
			ns.Purchase.Quote(state.pick, state.count)
		end
	else
		rung = rung or CheapestNonMine()
		if rung and rung.auction and not rung.mine then
			ns.Note("PlaceBid", rung.auction, rung.buyout)
			C_AuctionHouse.PlaceBid(rung.auction, rung.buyout)
		end
	end
	ns.Window.Stale()
end

local function RecentList()
	local r = T.db.recent
	if type(r) ~= "table" then
		r = {}
		T.db.recent = r
	end
	return r
end

local function RememberSearch(text)
	if type(text) ~= "string" then return end
	local clean = strtrim(text)
	if clean == "" then return end
	local list = RecentList()
	local low = clean:lower()
	for i = #list, 1, -1 do
		if type(list[i]) ~= "string" or list[i]:lower() == low then table.remove(list, i) end
	end
	table.insert(list, 1, clean)
	for i = #list, RECENT_MAX + 1, -1 do list[i] = nil end
	state.recentVer = state.recentVer + 1
end

local filters, MidTarget   -- both are set further down
local function RunSearch()
	if search and search:HasFocus() then search:ClearFocus() end
	if search then state.find = strtrim(search:GetText() or "") end
	if state.find ~= "" then RememberSearch(state.find) end
	Browse()
	ns.Window.Stale()
	if UI.PadOn() and state.browsing then
		local at = UI.PadAt()
		pad.pending = (at and P.In(at, side) and at) or searchBtn or search
	end
end

local function Again()
	if state.browsing and state.find == "" and not state.cat and not Narrowed() then
		state.browsing, state.hits, state.wide = false, nil, nil
	end
	ns.Window.Stale()
	if UI.PadOn() and UI.PadFootSoon then UI.PadFootSoon() end
end

local function LevelBox(key, parent)
	local box = CreateFrame("EditBox", nil, parent or filters)
	box:SetSize(30, 20)
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(2)
	box:SetJustifyH("CENTER")
	box:SetFontObject(UI.NameFont(UI.TYPE.small))
	UI.Skin(box, C.bg, C.border)
	if UI.Field then UI.Field(box) end
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		RunSearch()
	end)
	box:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
	box:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
	box:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		Filter()[key] = tonumber(self:GetText()) or 0
		Again()
	end)
	return box
end

local function QualityColor(q)
	local c = q and q > 0 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	if c then return { c.r, c.g, c.b } end
	return nil
end

local function WriteQualityMenu(root)
	local f = Filter()
	root:CreateSection("Lowest quality")
	for q = 0, #QUALITY_WORDS do
		local entry = root:CreateRadio(QUALITY_WORDS[q], function() return (f.quality or 0) == q end, function()
			f.quality = q
			Again()
		end)
		local col = QualityColor(q)
		if col then entry:SetColor(col) end
	end
	root:CreateSection("Search options")
	root:CreateCheckbox("Usable only", function() return f.usable == true end, function()
		f.usable = not f.usable
		Again()
	end)
	if F and F.ExactMatch then
		root:CreateCheckbox("Exact name", function() return f.exact == true end, function()
			f.exact = not f.exact
			Again()
		end)
	end
	local level = UnitLevel and UnitLevel("player") or 0
	if type(level) == "number" and not issecretvalue(level) and level > 1 then
		local sub = root:CreateButton("Level presets")
		sub:CreateRadio("Any level", function() return (f.min or 0) == 0 and (f.max or 0) == 0 end, function()
			f.min, f.max = 0, 0
			Again()
		end)
		sub:CreateRadio(("Up to my level (1–%d)"):format(level), function() return (f.min or 0) == 0 and f.max == level end, function()
			f.min, f.max = 0, level
			Again()
		end)
		local lo = math.max(1, level - 5)
		sub:CreateRadio(("Near my level (%d–%d)"):format(lo, level), function() return f.min == lo and f.max == level end, function()
			f.min, f.max = lo, level
			Again()
		end)
	end
	if Narrowed() then
		root:CreateDivider()
		local reset = root:CreateButton("Clear filters", function()
			f.usable, f.exact, f.quality, f.min, f.max = false, false, 0, 0, 0
			Again()
		end)
		reset:SetColor(C.alert)
	end
end

local function DrawFilters()
	local f = Filter()
	if filters.usable.SetOn then filters.usable:SetOn(f.usable == true) end
	UI.Ink(filters.usable.text, f.usable and C.head or C.text)
	local q = f.quality or 0
	local label = QUALITY_WORDS[q] or QUALITY_WORDS[0]
	if f.exact and q == 0 then label = "Exact" end
	if filters.quality.SetLabel then
		filters.quality:SetLabel(label)
	elseif filters.quality.Say then
		filters.quality:Say(label)
	end
	local color = ITEM_QUALITY_COLORS and q > 0 and ITEM_QUALITY_COLORS[q]
	if filters.quality.dot then
		local hasCol = color ~= nil
		filters.quality.dotBg:SetShown(hasCol)
		filters.quality.dot:SetShown(hasCol)
		if filters.quality.hadCol ~= hasCol or filters.quality.lastW ~= (side and side.w or L.side) then
			filters.quality.hadCol = hasCol
			filters.quality.lastW = side and side.w or L.side
			local qW = filters.quality.lastW - 68
			filters.quality.text:ClearAllPoints()
			filters.quality.text:SetPoint("LEFT", hasCol and 19 or 8, 0)
			filters.quality.text:SetWidth(math.max(40, qW - (hasCol and 38 or 27)))
		end
		if color then
			filters.quality.dot:SetColorTexture(color.r, color.g, color.b, 1)
			UI.Ink(filters.quality.text, C.head)
		else
			UI.Ink(filters.quality.text, f.exact and C.hot or C.text)
		end
	elseif color then
		filters.quality.text:SetTextColor(color.r, color.g, color.b)
	else
		UI.Ink(filters.quality.text, f.exact and C.hot or C.dim)
	end
	for key, box in pairs(filters.boxes) do
		if not box:HasFocus() then box:SetText((f[key] or 0) > 0 and tostring(f[key]) or "") end
	end
	filters.clear:SetShown(Narrowed())
	if searchBtn then
		local open = ns.Scan.IsOpen()
		local ready = state.find ~= "" or state.cat ~= nil or Narrowed()
		searchBtn:SetPrimary(open and ready)
		searchBtn:SetUsable(open, "Open the auction house to search.")
	end
end

local function BuildFilters()
	local rowH = UI.HEAD.window.control or 22
	local usableW, gap = 64, 4
	local qWidth = L.side - usableW - gap
	filters = CreateFrame("Frame", nil, side)
	filters:SetPoint("TOPLEFT", 0, -(rowH + 4))
	filters:SetPoint("TOPRIGHT", 0, -(rowH + 4))
	filters:SetHeight(48)

	filters.usable = Shop.Chip(filters, "Usable", function()
		local f = Filter()
		f.usable = not f.usable
		Again()
	end)
	filters.usable:SetSize(usableW, rowH)
	filters.usable:SetPoint("TOPLEFT", 0, 0)

	if UI.MenuButton then
		filters.quality = UI.MenuButton(filters, {
			plate = true, width = qWidth, height = rowH, inset = 8,
			font = UI.NameFont(UI.TYPE.small),
			tip = "Quality and search filters. Right-click to cycle quality.",
			write = WriteQualityMenu,
			menu = { fit = true },
		})
		filters.quality.fixedW = qWidth
		filters.quality.dotBg = filters.quality:CreateTexture(nil, "ARTWORK")
		filters.quality.dotBg:SetSize(8, 8)
		filters.quality.dotBg:SetPoint("LEFT", 7, 0)
		filters.quality.dotBg:SetColorTexture(0, 0, 0, 0.65)
		filters.quality.dotBg:Hide()
		filters.quality.dot = filters.quality:CreateTexture(nil, "OVERLAY")
		filters.quality.dot:SetSize(6, 6)
		filters.quality.dot:SetPoint("CENTER", filters.quality.dotBg, "CENTER")
		filters.quality.dot:Hide()
		filters.quality:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local openClick = filters.quality:GetScript("OnClick")
		filters.quality:SetScript("OnClick", function(self, button)
			if button == "RightButton" then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				local f = Filter()
				f.quality = ((f.quality or 0) + #QUALITY) % (#QUALITY + 1)
				Again()
				return
			end
			if openClick then openClick(self, button) end
		end)
		function filters.quality:Say(words) self:SetLabel(words) end
	else
		filters.quality = Shop.Chip(filters, QUALITY_WORDS[0], function() end)
		filters.quality:SetSize(qWidth, rowH)
		filters.quality:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		filters.quality:SetScript("OnClick", function(_, button)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			local f = Filter()
			f.quality = ((f.quality or 0) + (button == "RightButton" and #QUALITY or 1)) % (#QUALITY + 1)
			Again()
		end)
	end
	filters.quality:SetPoint("TOPLEFT", filters.usable, "TOPRIGHT", gap, 0)
	filters.quality:SetPoint("TOPRIGHT", 0, 0)

	local levelRow = CreateFrame("Frame", nil, filters)
	levelRow:SetPoint("TOPLEFT", 0, -(rowH + 4))
	levelRow:SetPoint("TOPRIGHT", 0, -(rowH + 4))
	levelRow:SetHeight(20)
	local word = Shop.Text(levelRow, UI.TextFont(UI.TYPE.small), C.dim)
	word:SetPoint("LEFT", 2, 0)
	word:SetText("Level")
	filters.boxes = { min = LevelBox("min", levelRow), max = LevelBox("max", levelRow) }
	filters.boxes.min:SetPoint("LEFT", word, "RIGHT", 5, 0)
	local dash = Shop.Text(levelRow, UI.TextFont(UI.TYPE.small), C.dim)
	dash:SetPoint("LEFT", filters.boxes.min, "RIGHT", 4, 0)
	dash:SetText("to")
	filters.boxes.max:SetPoint("LEFT", dash, "RIGHT", 4, 0)
	filters.clear = Shop.Chip(levelRow, "Clear", function()
		local f = Filter()
		f.usable, f.exact, f.quality, f.min, f.max = false, false, 0, 0, 0
		for _, box in pairs(filters.boxes) do box:ClearFocus() end
		Again()
	end)
	filters.clear:SetSize(52, 20)
	filters.clear:SetPoint("RIGHT", 0, 0)
end

local HEAD = { height = 24, rail = 12, gutter = 26, fold = 14, branch = 20, sub = 20, leaf = 19 }
local NONE = {}

local function Choose(cat)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	state.savedOnly = false
	if not cat.parent then
		state.open = state.open ~= cat and cat or nil
		state.subOpen = nil
		state.cat = state.cat ~= cat and cat or nil
	elseif not cat.parent.parent then
		if cat.subCategories and #cat.subCategories > 0 then
			state.subOpen = state.subOpen ~= cat and cat or nil
		else
			state.subOpen = nil
		end
		state.cat = state.cat ~= cat and cat or cat.parent
	else
		state.cat = state.cat ~= cat and cat or cat.parent
	end
	state.hits = nil
	if state.browsing and state.find == "" and not state.cat and not Narrowed() then
		state.browsing, state.wide = false, nil
	end
	ns.Window.Stale()
	if UI.PadOn() and UI.PadFootSoon then UI.PadFootSoon() end
end

local function BriefOrder()
	local brief = cardWell and cardWell.brief
	if not (brief and brief:IsVisible()) then return nil end
	local out = brief.padOrder
	wipe(out)
	for i = 1, WATCH_MAX do
		local r = brief.watchRows[i]
		if r and r:IsVisible() then out[#out + 1] = r end
	end
	for i = 1, RECENT_MAX do
		local r = brief.recentRows[i]
		if r and r:IsVisible() then out[#out + 1] = r end
	end
	for i = 1, #brief.ledger do
		local r = brief.ledger[i]
		if r and r:IsVisible() then out[#out + 1] = r end
	end
	return out
end

local function CardTarget(primary)
	if card and card:IsVisible() then
		if not primary and pad.mem.card and pad.mem.card:IsVisible() and P.In(pad.mem.card, card) then
			return pad.mem.card
		end
		if card.buy and card.buy:IsVisible() and not card.buy.dimmed then return card.buy end
		if card.staleBar and card.staleBar:IsVisible() and card.staleBar.rescan and card.staleBar.rescan:IsVisible() then
			return card.staleBar.rescan
		end
		if card.buy and card.buy:IsVisible() then return card.buy end
		for i = 1, L.ladder do
			local r = card.rungs[i]
			if r and r:IsVisible() and r.buy and r.buy:IsVisible() then return r.buy end
		end
		if card.farm and card.farm:IsVisible() then return card.farm end
		if card.verdict and card.verdict:IsVisible() then return card.verdict end
		return nil
	end
	if not primary then
		local order = BriefOrder()
		if order and order[1] then
			if pad.mem.card and pad.mem.card:IsVisible() and cardWell and cardWell.brief and P.In(pad.mem.card, cardWell.brief) then
				return pad.mem.card
			end
			return order[1]
		end
	end
	return nil
end

local function PickCat(self)
	if not self.cat then return end
	pad.mem.side = self
	Choose(self.cat)
end

local function Head(i)
	local h = cats.heads[i]
	if h then return h end
	h = UI.GroupHead(cats, { height = HEAD.height, rail = HEAD.rail, gutter = HEAD.gutter, right = 6, foldSize = HEAD.fold,
		branches = HEAD.branch, line = true,
		click = function(self, button)
			if button ~= "LeftButton" or not self.cat then return end
			PickCat(self)
		end })
	h.OnSmartNavClick = PickCat
	h:HookScript("OnEnter", function(self)
		if self.cat and P.Truncated(self.text) and UI.Tip then
			UI.Tip(self, self.cat.name, nil, { side = "RIGHT" })
		end
	end)
	h:HookScript("OnLeave", function(self)
		if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
	end)
	cats.heads[i] = h
	return h
end

local function CatRow(i)
	local row = cats.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, cats)
	row:SetHeight(HEAD.sub)
	P.Wash(row)
	row.caret = row:CreateTexture(nil, "ARTWORK")
	if UI.Mipped then UI.Mipped(row.caret, Shy.MEDIA .. "GlyphCaret") end
	row.caret:SetSize(8, 8)
	row.caret:SetPoint("RIGHT", -5, 0)
	row.caret:Hide()
	row.text = Shop.Text(row, UI.NameFont(UI.TYPE.note), C.dim)
	row.text:SetPoint("LEFT", 6, 0)
	row.text:SetPoint("RIGHT", -4, 0)
	row.text:SetWordWrap(false)
	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		if self.cat and P.Truncated(self.text) and UI.Tip then
			UI.Tip(self, self.cat.name, self.parentName, { side = "RIGHT" })
		end
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
	end)
	row:SetScript("OnClick", function(self) PickCat(self) end)
	cats.rows[i] = row
	return row
end

local function DrawSide(viewH)
	DrawFilters()
	wipe(pad.catOrder)
	local y, heads, subs = 0, 0, 0
	for _, cat in ipairs(Categories()) do
		heads = heads + 1
		local h = Head(heads)
		h.cat = cat
		pad.catOrder[#pad.catOrder + 1] = h
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", 0, -y)
		h:SetPoint("RIGHT")
		h:Set(cat.name or "")
		local open = state.open == cat or (state.hits and state.hits[cat] and state.open == nil)
		h:SetOpen(open)
		local hit = state.hits and state.hits[cat]
		h:SetAccent((state.cat == cat and C.hot) or (hit and C.good) or nil)
		h:SetBadges(hit and { { text = tostring(hit), color = C.good } } or NONE)
		h:Show()
		local top = y
		y = y + HEAD.height
		if open and cat.subCategories then
			local nodes = {}
			for _, sub in ipairs(cat.subCategories) do
				subs = subs + 1
				local row = CatRow(subs)
				row.cat, row.parentName = sub, cat.name
				pad.catOrder[#pad.catOrder + 1] = row
				row:SetHeight(HEAD.sub)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", HEAD.branch, -y)
				row:SetPoint("RIGHT")
				local subHit = state.hits and state.hits[sub]
				local hasLeaves = sub.subCategories and #sub.subCategories > 0
				local subOpen = hasLeaves and (state.subOpen == sub or (subHit and state.subOpen == nil))
				row.text:SetPoint("RIGHT", hasLeaves and -15 or -4, 0)
				row.text:SetText((sub.name or "") .. (subHit and ("  |cff66ffc7%d|r"):format(subHit) or ""))
				UI.Ink(row.text, (state.cat == sub or subHit) and C.text or C.dim)
				row:Zebra(subs % 2 == 0)
				row:Pick(state.cat == sub)
				row.caret:SetShown(hasLeaves == true)
				if hasLeaves then
					UI.Tint(row.caret, subOpen and C.text or C.dim)
					if subOpen then row.caret:SetTexCoord(0, 1, 1, 0) else row.caret:SetTexCoord(0, 1, 0, 1) end
				end
				row:Show()
				nodes[#nodes + 1] = y - top + HEAD.sub / 2
				y = y + HEAD.sub
				if subOpen then
					for _, leaf in ipairs(sub.subCategories) do
						subs = subs + 1
						local lr = CatRow(subs)
						lr.cat, lr.parentName = leaf, (cat.name or "") .. "  ·  " .. (sub.name or "")
						pad.catOrder[#pad.catOrder + 1] = lr
						lr:SetHeight(HEAD.leaf)
						lr:ClearAllPoints()
						lr:SetPoint("TOPLEFT", HEAD.branch + 10, -y)
						lr:SetPoint("RIGHT")
						lr.text:SetPoint("RIGHT", -4, 0)
						local leafHit = state.hits and state.hits[leaf]
						lr.text:SetText((leaf.name or "") .. (leafHit and ("  |cff66ffc7%d|r"):format(leafHit) or ""))
						UI.Ink(lr.text, (state.cat == leaf or leafHit) and C.text or C.dim)
						lr:Zebra(subs % 2 == 0)
						lr:Pick(state.cat == leaf)
						lr.caret:Hide()
						lr:Show()
						y = y + HEAD.leaf
					end
				end
			end
			h:Hang(y - top - HEAD.height + 2, nodes)
			y = y + 4
		else
			h:Hang()
		end
		y = y + 2
	end
	for i = heads + 1, #cats.heads do cats.heads[i]:Hide() end
	for i = subs + 1, #cats.rows do cats.rows[i]:Hide() end
	local sideW = side and side.w or L.side
	local overflows = viewH and y > (viewH + 1) or false
	cats:SetWidth(sideW - 8 - (overflows and 6 or 0))
	cats:SetHeight(math.max(1, y))
	side.scroll:Update()
end

local function RescanPicked()
	if not (state.pick and state.key and ns.Scan.IsOpen()) then return end
	local rec = dealSnap.checked[state.pick]
	if rec then
		rec.checking = true
		rec.ver = rec.ver + 1
	end
	Search()
	ns.Window.Stale()
end

-- The strip on an outdated deal's card, with a button that scans that item again. Made when the first one is opened.
local function EnsureStaleBar()
	if card.staleBar then return card.staleBar end
	local b = CreateFrame("Frame", nil, card)
	b:SetHeight(28)
	UI.Skin(b, C.bg, C.border)
	b.bar = b:CreateTexture(nil, "OVERLAY")
	b.bar:SetWidth(2)
	b.bar:SetPoint("TOPLEFT", 1, -1)
	b.bar:SetPoint("BOTTOMLEFT", 1, 1)
	b.bar:SetColorTexture(1, 1, 1, 1)
	UI.Paint(b.bar, C.alert, 1)
	b.rescan = Shop.Button(b, "accent", RescanPicked)
	b.rescan:Say("Re-scan")
	b.rescan:SetPoint("RIGHT", -5, 0)
	b.text = Shop.Text(b, UI.NameFont(UI.TYPE.small), C.alert)
	b.text:SetPoint("LEFT", 9, 0)
	b.text:SetPoint("RIGHT", b.rescan, "LEFT", -6, 0)
	b.text:SetJustifyH("LEFT")
	b.text:SetWordWrap(false)
	b:Hide()
	card.staleBar = b
	return b
end

local function EnsureVerdict()
	if card.verdict then return card.verdict end
	local v = CreateFrame("Button", nil, card)
	v:SetHeight(36)
	UI.Skin(v, C.bg, C.border)
	v.bar = v:CreateTexture(nil, "OVERLAY")
	v.bar:SetWidth(2)
	v.bar:SetPoint("TOPLEFT", 1, -1)
	v.bar:SetPoint("BOTTOMLEFT", 1, 1)
	v.bar:SetColorTexture(1, 1, 1, 1)
	v.lead = Shop.Text(v, UI.NameFont(UI.TYPE.note), C.good)
	v.lead:SetPoint("TOPLEFT", 9, -5)
	v.lead:SetPoint("RIGHT", -8, 0)
	v.lead:SetWordWrap(false)
	v.sub = Shop.Text(v, UI.TextFont(UI.TYPE.small), C.dim)
	v.sub:SetPoint("BOTTOMLEFT", 9, 5)
	v.sub:SetPoint("RIGHT", -8, 0)
	v.sub:SetWordWrap(false)
	v:SetScript("OnClick", function()
		if ns.GearPage and ns.GearPage.Open then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ns.GearPage.Open(card.verdictSlot)
		end
	end)
	v:SetScript("OnEnter", function(self)
		if ns.GearPage then UI.SetBorder(self, C.hot) end
		if UI.Tip and (P.Truncated(self.lead) or P.Truncated(self.sub) or ns.GearPage) then
			local body = self.sub:GetText() or ""
			if ns.GearPage then
				body = body ~= "" and (body .. "\nClick to open Upgrades for this slot.") or "Click to open Upgrades for this slot."
			end
			UI.Tip(self, self.lead:GetText(), body, { side = "LEFT" })
		end
	end)
	v:SetScript("OnLeave", function(self)
		UI.SetBorder(self, C.border)
		if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
	end)
	card.verdict = v
	return v
end

local function EnsureWatchRow(brief, i)
	local r = brief.watchRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, brief)
	r:SetHeight(26)
	P.Wash(r)
	r.hitBar = r:CreateTexture(nil, "OVERLAY")
	r.hitBar:SetWidth(2)
	r.hitBar:SetPoint("TOPLEFT", 0, -3)
	r.hitBar:SetPoint("BOTTOMLEFT", 0, 3)
	r.hitBar:SetColorTexture(1, 1, 1, 1)
	UI.Paint(r.hitBar, C.good, 1)
	r.hitBar:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 5, 0)
	r.slot = Shy.Slot.New(r, { to = r.icon, icon = r.icon, size = 18, hover = false })
	r.right = Shop.Text(r, UI.NameFont(UI.TYPE.small), C.text)
	r.right:SetJustifyH("RIGHT")
	r.right:SetPoint("RIGHT", -5, 0)
	r.name = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
	r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
	r.name:SetWordWrap(false)
	r.briefKind = "watch"
	r:SetScript("OnEnter", function(self)
		self.hot:Show()
		if self.id then
			local tip = UI.GameTipAt(self, self.icon)
			if tip then P.ShowItemTip(tip, self.id) end
		end
	end)
	r:SetScript("OnLeave", function(self)
		self.hot:Hide()
		GameTooltip:Hide()
	end)
	r:SetScript("OnClick", function(self)
		if not self.id then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Pick(self.id)
		if UI.PadOn() then
			ns.Window.Draw()
			local to = CardTarget(true)
			local back = MidTarget() or search
			if to then
				if not (back and ns.Window.Step(to, back)) then ns.Window.Focus(to) end
			end
		end
	end)
	brief.watchRows[i] = r
	return r
end

local function EnsureRecentRow(brief, i)
	local r = brief.recentRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, brief)
	r:SetHeight(22)
	P.Wash(r)
	r.glass = r:CreateTexture(nil, "ARTWORK")
	r.glass:SetSize(10, 10)
	r.glass:SetPoint("LEFT", 6, 0)
	if Shy.Skin and Shy.Skin.GLYPH and Shy.Skin.GLYPH.lens then
		UI.Mipped(r.glass, Shy.Skin.GLYPH.lens)
	else
		r.glass:SetAtlas("common-search-magnifyingglass")
		r.glass:SetDesaturated(true)
	end
	UI.Tint(r.glass, C.dim)
	r.text = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
	r.text:SetPoint("LEFT", r.glass, "RIGHT", 7, 0)
	r.text:SetPoint("RIGHT", -6, 0)
	r.text:SetWordWrap(false)
	r.briefKind = "recent"
	r:SetScript("OnEnter", function(self) self.hot:Show(); UI.Tint(self.glass, C.hot) end)
	r:SetScript("OnLeave", function(self) self.hot:Hide(); UI.Tint(self.glass, C.dim) end)
	r:SetScript("OnClick", function(self)
		if not self.query then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		syncingSearch = true
		search:SetText(self.query)
		syncingSearch = false
		state.find = self.query
		RunSearch()
		if UI.PadOn() then
			ns.Window.Draw()
			local to = MidTarget() or searchBtn or search
			if to then ns.Window.Focus(to) end
		end
	end)
	brief.recentRows[i] = r
	return r
end

local briefIds, briefRanked, briefEval = {}, {}, {}
local function ByBriefWatch(a, b)
	if a.hit ~= b.hit then return a.hit end
	if a.mode ~= b.mode then return a.mode == "buy" end
	return a.id < b.id
end
local function DrawBrief(width, cardH, showBrief)
	local brief = cardWell and cardWell.brief
	if not brief then return end
	brief:SetShown(showBrief)
	if not showBrief then
		if UI.PadOn() and not (card and card:IsVisible()) then
			local at = UI.PadAt()
			if at and P.In(at, brief) then
				local to = MidTarget() or searchBtn or search
				if to then ns.Window.Focus(to) end
			end
		end
		return
	end

	local wl = ns.Watchlist
	local ready = wl and wl.ReadyCount and wl.ReadyCount() or 0
	local watched = wl and wl.Count and wl.Count() or 0
	local active, sold, under, soldGold = 0, 0, 0, 0
	if ns.AuctionsPage and ns.AuctionsPage.Summary then
		active, sold, under, soldGold = ns.AuctionsPage.Summary()
	end
	local bagItems, bagWorth = 0, 0
	if ns.SellPage and ns.SellPage.Summary then
		bagItems, bagWorth = ns.SellPage.Summary()
	end
	local priceStamp = ns.Book.Count and ns.Book.Count() or 0
	local recent = RecentList()
	local wStamp = 0
	if wl and wl.Ids then
		local ids = wl.Ids("all", briefIds)
		for i = 1, #ids do wStamp = wStamp + (wl.Stamp and wl.Stamp(ids[i]) or 0) + (ns.Book.ItemStamp and ns.Book.ItemStamp(ids[i]) or 0) end
	end
	if brief.drawn == drawn and brief.w == width and brief.h == cardH and brief.ready == ready and brief.watched == watched
		and brief.wStamp == wStamp and brief.priceStamp == priceStamp and brief.recentVer == state.recentVer
		and brief.active == active and brief.sold == sold and brief.under == under and brief.soldGold == soldGold
		and brief.bagItems == bagItems and brief.bagWorth == bagWorth and brief.allKnown then
		return
	end
	brief.drawn, brief.w, brief.h = drawn, width, cardH
	brief.ready, brief.watched, brief.wStamp, brief.priceStamp, brief.recentVer = ready, watched, wStamp, priceStamp, state.recentVer
	brief.active, brief.sold, brief.under, brief.soldGold, brief.bagItems, brief.bagWorth = active, sold, under, soldGold, bagItems, bagWorth
	brief.allKnown = true

	-- Watching: up to WATCH_MAX tracked items, those at their buy price first.
	local y = 0
	brief.watchKick:ClearAllPoints()
	brief.watchKick:SetPoint("TOPLEFT", 0, -y)
	brief.watchKick:SetPoint("RIGHT")
	brief.watchKick:Say("Watching", ready > 0 and ("%d ready"):format(ready) or (watched > 0 and ("%d tracked"):format(watched) or ""), ready > 0 and C.good or nil)
	brief.watchLink:SetShown(watched > 0)
	y = y + 20

	local nWatch = 0
	if wl and wl.Ids then
		local ids = wl.Ids("all", briefIds)
		wipe(briefRanked)
		for i = 1, #ids do
			local id = ids[i]
			local ev = wl.Evaluate and wl.Evaluate(id, nil, briefEval) or nil
			local rec = brief.rankPool[i]
			if not rec then
				rec = {}
				brief.rankPool[i] = rec
			end
			rec.id = id
			rec.hit = ev and ev.hit == true or false
			rec.mode = ev and ev.mode or "buy"
			rec.unit = ev and ev.unit or nil
			rec.status = ev and ev.status or nil
			rec.tone = ev and ev.tone or nil
			briefRanked[i] = rec
		end
		table.sort(briefRanked, ByBriefWatch)
		nWatch = math.min(WATCH_MAX, #briefRanked)
		for i = 1, nWatch do
			local rec = briefRanked[i]
			local r = EnsureWatchRow(brief, i)
			r.id = rec.id
			local name, quality, icon, known = P.Name(rec.id)
			if not known then brief.allKnown = false end
			r.icon:SetTexture(icon or 134400)
			r.slot:Quality(quality)
			r.name:SetText(name)
			local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
			if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else UI.Ink(r.name, C.text) end
			r.hitBar:SetShown(rec.hit)
			if rec.unit and rec.unit > 0 then
				r.right:SetText(UI.Money(rec.unit, true, 10, r.right))
				UI.Ink(r.right, rec.hit and C.good or C.text)
			else
				r.right:SetText(rec.status or "")
				UI.Ink(r.right, C.dim)
			end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetPoint("RIGHT")
			r:Zebra(i % 2 == 0)
			r:Show()
			y = y + 26
		end
	end
	for i = nWatch + 1, #brief.watchRows do brief.watchRows[i]:Hide() end
	brief.watchEmpty:SetShown(nWatch == 0)
	if nWatch == 0 then
		brief.watchEmpty:ClearAllPoints()
		brief.watchEmpty:SetPoint("TOPLEFT", 2, -y - 2)
		brief.watchEmpty:SetPoint("RIGHT", -2, 0)
		y = y + 24
	else
		y = y + 10
	end

	-- Recent searches. A click runs one again.
	local ledgerH = 74
	local roomForRecent = math.max(0, cardH - y - ledgerH - 28)
	local maxRecent = math.min(RECENT_MAX, math.floor(roomForRecent / 22))
	brief.recentKick:ClearAllPoints()
	brief.recentKick:SetPoint("TOPLEFT", 0, -y)
	brief.recentKick:SetPoint("RIGHT")
	brief.recentKick:Say("Recent searches", "")
	brief.recentClear:SetShown(#recent > 0)
	y = y + 20

	local nRecent = math.min(maxRecent, #recent)
	for i = 1, nRecent do
		local r = EnsureRecentRow(brief, i)
		r.query = recent[i]
		r.text:SetText(recent[i])
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("RIGHT")
		r:Zebra(i % 2 == 0)
		r:Show()
		y = y + 22
	end
	for i = nRecent + 1, #brief.recentRows do brief.recentRows[i]:Hide() end
	brief.recentEmpty:SetShown(nRecent == 0)
	if nRecent == 0 then
		brief.recentEmpty:ClearAllPoints()
		brief.recentEmpty:SetPoint("TOPLEFT", 2, -y - 2)
		brief.recentEmpty:SetPoint("RIGHT", -2, 0)
	end

	-- The figures at the bottom: a name and a value per row.
	local l1, l2, l3 = brief.ledger[1], brief.ledger[2], brief.ledger[3]
	if under > 0 then
		l1.val:SetText(("%d active · %d undercut"):format(active, under))
		UI.Ink(l1.val, C.bad)
	elseif active > 0 then
		l1.val:SetText(("%d active"):format(active))
		UI.Ink(l1.val, C.text)
	else
		l1.val:SetText("None")
		UI.Ink(l1.val, C.dim)
	end
	if sold > 0 then
		l2.val:SetText(soldGold > 0 and ("%d · %s"):format(sold, UI.Money(soldGold, true, 10, l2.val)) or ("%d in mail"):format(sold))
		UI.Ink(l2.val, C.alert)
	else
		l2.val:SetText("None")
		UI.Ink(l2.val, C.dim)
	end
	if bagItems > 0 then
		l3.val:SetText(bagWorth > 0 and ("%d · %s"):format(bagItems, UI.Money(bagWorth, true, 10, l3.val)) or ("%d %s"):format(bagItems, bagItems == 1 and "item" or "items"))
		UI.Ink(l3.val, C.text)
	else
		l3.val:SetText("None")
		UI.Ink(l3.val, C.dim)
	end
end

local function DrawCard(width, cardH, showBrief)
	local item = state.pick
	local show = item ~= nil
	cardWell:SetShown(show or showBrief)
	card:SetShown(show)
	DrawBrief(width, cardH, showBrief and not show)
	if not show then return end
	local name, quality, icon = P.Name(item, state.key)
	card.icon:SetTexture(icon or 134400)
	card.slot:Quality(quality)
	card.name:SetText(name)
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	if color then card.name:SetTextColor(color.r, color.g, color.b) end

	if not card.close then
		card.close = UI.Close(card, 22, 12, function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			state.pick, state.key, state.pinned, state.asked, state.askedKey, state.heardKey = nil, nil, nil, nil, nil, nil
			wipe(state.ladder)
			ns.Purchase.Drop()
			ns.Window.Stale()
		end)
		card.close:SetPoint("TOPRIGHT", 0, 1)
		if UI.PadSkip then UI.PadSkip(card.close, true) end
	end
	local saved = IsSaved(item)
	UI.Tint(card.star.glyph, saved and C.hot or C.dim)
	card.star.glyph:SetAlpha(saved and 1 or 0.45)
	local closeUp = card.close:IsShown() or false
	if card.star.closeUp ~= closeUp then
		card.star.closeUp = closeUp
		card.star:ClearAllPoints()
		if closeUp then
			card.star:SetPoint("RIGHT", card.close, "LEFT", -3, 0)
		else
			card.star:SetPoint("TOPRIGHT", 0, 1)
		end
	end

	-- Each listing is judged by its item link, because a random-suffix group holds rolls with different stats.
	-- The verdict is for the cheapest one, which is the one Buy takes.
	state.ladder = Ladder()
	local varies = not state.commodity and P.JudgeRungs(state.ladder) or false
	local verdict, mark, gear = P.Gear(item, state.key)
	local cheapest = not state.commodity and CheapestNonMine() or nil
	if cheapest and cheapest.verdict and gear then
		verdict = cheapest.verdict
		mark = gear.MarkFor and gear:MarkFor(verdict) or mark
	end
	card.pickLink = cheapest and cheapest.link or nil
	if mark and not card.pin and Shy.Slot and Shy.Slot.Pin then
		card.pin = Shy.Slot.Pin(card, card.icon, "TOPLEFT")
	end
	if card.pin then card.pin:Set(mark) end

	local price = ns.Book.Price(item)
	local market = price and price.market
	card.market:SetText(price and ("Market %s each"):format(UI.Money(market, true, 11, card.market)) or "No market price yet")
	card.listed:SetText(price and ("%s listed  ·  %s"):format(BreakUpLargeNumbers(price.quantity or 0), ns.Book.Basis(price)) or "")

	local farm = Shy.addons.Farm
	local hasFarm = farm ~= nil and farm.Farmable ~= nil and farm:Farmable(item)
	card.farm:SetShown(hasFarm)

	local y = L.head
	if verdict and verdict.kind ~= "cant" and gear then
		local v = EnsureVerdict()
		v:ClearAllPoints()
		v:SetPoint("TOPLEFT", 0, -y)
		v:SetPoint("RIGHT")
		local words = gear.Words and gear:Words(verdict) or ""
		local forWho = BuildName()
		local who = forWho and ("for " .. forWho) or "for your build"
		local over = verdict.over and verdict.over.name and ("replaces " .. verdict.over.name) or "fills an empty slot"
		card.verdictSlot = verdict.slot
		if verdict.kind == "upgrade" then
			UI.Paint(v.bar, C.good, 1)
			v.lead:SetText(words ~= "" and ("Upgrade: " .. words) or ("Upgrade " .. who))
			UI.Ink(v.lead, C.good)
			v.sub:SetText(who .. "  ·  " .. over)
			v:Show()
			y = y + 42
		elseif verdict.kind == "later" then
			UI.Paint(v.bar, C.alert, 1)
			v.lead:SetText(("Level %d: %s"):format(verdict.later or 0, words ~= "" and words or "upgrade soon"))
			UI.Ink(v.lead, C.alert)
			v.sub:SetText(who .. "  ·  " .. over)
			v:Show()
			y = y + 42
		else
			UI.Paint(v.bar, C.dim, 0.7)
			v.lead:SetText(verdict.kind == "same" and ("About the same " .. who) or ("Worse than yours" .. (words ~= "" and (" (" .. words .. ")") or "")))
			UI.Ink(v.lead, C.dim)
			v.sub:SetText(over)
			v:Show()
			y = y + 42
		end
	elseif card.verdict then
		card.verdict:Hide()
	end

	local chk = dealSnap.checked[item]
	local snap = dealSnap.byItem[item]
	if chk and chk.stale then
		local b = EnsureStaleBar()
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 0, -y)
		b:SetPoint("RIGHT")
		if chk.checking then
			b.text:SetText("Re-scanning this item...")
			UI.Ink(b.text, C.dim)
			b.rescan:Say("Checking")
			b.rescan:SetOff(true)
		elseif chk.soldOut then
			b.text:SetText("Outdated · sold out")
			UI.Ink(b.text, C.alert)
			b.rescan:Say("Re-scan")
			b.rescan:SetOff(not ns.Scan.IsOpen())
		else
			local was = snap and snap.unit and UI.Money(snap.unit, true, 10, b.text) or nil
			b.text:SetText(was and ("Outdated · was " .. was) or "Outdated · price moved")
			UI.Ink(b.text, C.alert)
			b.rescan:Say("Re-scan")
			b.rescan:SetOff(not ns.Scan.IsOpen())
		end
		b:Show()
		y = y + 34
	elseif card.staleBar then
		card.staleBar:Hide()
	end

	local liveUnit
	if state.commodity then
		liveUnit = state.ladder[1] and state.ladder[1].unit or nil
	else
		local cheapestLive = CheapestNonMine()
		liveUnit = cheapestLive and cheapestLive.unit or (state.ladder[1] and state.ladder[1].unit) or nil
	end

	local h = ns.Book.History(item)
	local series = ns.Book.Series and ns.Book.Series(item, liveUnit) or nil
	local pts = series and series.points
	local hasChart = (pts and #pts >= 2) or (h ~= nil and #h >= 2)
	local chartAside
	if h and #h >= 2 then
		chartAside = h[#h] <= math.min(unpack(h)) and ("the lowest in %d days"):format(#h) or ("%d days"):format(#h)
	elseif hasChart and pts then
		chartAside = ("%d sightings today"):format(#pts)
	else
		chartAside = "scan on another day to see it"
	end
	card.kick1:ClearAllPoints()
	card.kick1:SetPoint("TOPLEFT", 0, -y)
	card.kick1:SetPoint("RIGHT")
	card.kick1:Say("By day", chartAside)
	card.chart:ClearAllPoints()
	card.chart:SetPoint("TOPLEFT", 0, -y - 20)
	local chartColor = C.hot
	if pts and #pts >= 2 then
		chartColor = pts[#pts].price < pts[1].price and C.good or (pts[#pts].price > pts[1].price and C.bad or C.hot)
	elseif h and #h >= 2 then
		chartColor = h[#h] < h[1] and C.good or C.hot
	end
	if hasChart and series then
		card.chart:Set(series, width, 92, chartColor)
	end
	card.chart:SetShown(hasChart)
	y = y + (hasChart and 118 or 24)

	local heard = SameKey(state.heardKey, state.key)
	card.kick2:ClearAllPoints()
	card.kick2:SetPoint("TOPLEFT", 0, -y)
	card.kick2:SetPoint("RIGHT")
	card.kick2:Say("Cheapest", #state.ladder == 0 and (heard and "none listed right now" or "asking the auction house...") or "")
	y = y + 20

	local dockY = hasFarm and 28 or 0
	local dockH = dockY + 50
	local maxRungs = math.max(2, math.min(L.ladder, math.floor(math.max(44, cardH - y - dockH) / L.rung)))
	local most = 1
	for _, rung in ipairs(state.ladder) do most = math.max(most, rung.quantity) end
	for i = 1, L.ladder do
		local r = card.rungs[i]
		local rung = i <= maxRungs and state.ladder[i] or nil
		r:SetShown(rung ~= nil)
		if rung then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y - (i - 1) * L.rung)
			r:SetPoint("RIGHT")
			r.rung = rung
			P.Zebra(r, i % 2 == 0)
			r.bar:SetWidth(math.max(4, (width - 4) * rung.quantity / most))
			local tag, ink = rung.mine and "  |cff96beffyours|r" or "", C.text
			if varies and not rung.mine then
				local rv = rung.verdict
				local words = rung.words ~= "" and rung.words or (rv and "no use to you" or nil)
				if words then
					tag = "  " .. words
					ink = rv and (rv.kind == "upgrade" or rv.kind == "later") and C.good or C.dim
				end
			end
			r.count:SetText(rung.quantity .. " ×" .. tag)
			UI.Ink(r.count, ink)
			r.money:SetText(UI.Money(rung.unit, true, 11, r.money))
			r.buy:SetShown(not state.commodity and not rung.mine)
		end
	end

	card.owned:SetText(P.Owned(item) or "")
	card.stepper:SetShown(state.commodity)
	card.buy:Show()
	card.dockRule:ClearAllPoints()

	if state.commodity then
		local available = 0
		for _, rung in ipairs(state.ladder) do available = available + (rung.mine and 0 or rung.quantity) end
		card.stepper:ClearAllPoints()
		card.stepper:SetPoint("BOTTOMLEFT", 0, dockY)
		card.stepper:Set(state.count, 1, math.max(1, available), 1)

		card.buy:ClearAllPoints()
		card.buy:SetWidth(width - card.stepper:GetWidth() - L.step)
		card.buy:SetHeight(24)
		card.buy:SetPoint("LEFT", card.stepper, "RIGHT", L.step, 0)

		card.dockRule:SetPoint("BOTTOMLEFT", card.stepper, "TOPLEFT", 0, 21)
		card.dockRule:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 21)
		card.owned:ClearAllPoints()
		card.owned:SetPoint("BOTTOMLEFT", card.stepper, "TOPLEFT", 2, 5)
		card.total:ClearAllPoints()
		card.total:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", -2, 5)

		local total, left = 0, state.count
		for _, rung in ipairs(state.ladder) do
			if left <= 0 then break end
			if not rung.mine then
				local take = math.min(left, rung.quantity)
				total, left = total + take * rung.unit, left - take
			end
		end
		local quote = Quote()
		if quote then
			card.buy:SetLabel(("Pay %s"):format(UI.Money(quote, true, 12)))
			card.buy:SetPrimary(true)
		else
			card.buy:SetLabel(("Buy %d"):format(state.count))
			card.buy:SetPrimary(true)
		end
		local money = GetMoney and GetMoney() or 0
		card.buy:SetUsable(available > 0 and money >= total, available == 0 and "Nobody is selling it." or "Not enough gold.")
		card.total:SetText(total > 0 and ("%s in all"):format(UI.Money(total, true, 10, card.total)) or "")
		UI.Ink(card.total, C.dim)
	else
		card.buy:ClearAllPoints()
		card.buy:SetWidth(width)
		card.buy:SetHeight(26)
		card.buy:SetPoint("BOTTOMLEFT", 0, dockY)

		card.dockRule:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 0, 21)
		card.dockRule:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 21)
		card.owned:ClearAllPoints()
		card.owned:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 2, 5)
		card.total:ClearAllPoints()
		card.total:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", -2, 5)

		local cheapest = CheapestNonMine()
		local open = ns.Scan.IsOpen()
		if not open then
			card.buy:SetLabel("Visit an auctioneer to buy")
			card.buy:SetPrimary(false)
			card.buy:SetUsable(false, "Open the auction house at an auctioneer to buy.")
			card.total:SetText("")
		elseif #state.ladder == 0 then
			card.buy:SetLabel(heard and "None listed" or "Checking listings...")
			card.buy:SetPrimary(false)
			card.buy:SetUsable(false)
			card.total:SetText("")
		elseif not cheapest then
			card.buy:SetLabel("Only yours listed")
			card.buy:SetPrimary(false)
			card.buy:SetUsable(false)
			card.total:SetText("")
		else
			local afford = not GetMoney or GetMoney() >= cheapest.buyout
			card.buy:SetLabel("Buy  ·  " .. UI.Money(cheapest.buyout, true, 12))
			card.buy:SetPrimary(afford)
			card.buy:SetUsable(afford, not afford and "Not enough gold." or nil)
			local vs, vsColor = P.Versus(cheapest.unit, market)
			card.total:SetText(vs)
			UI.Ink(card.total, vsColor)
		end
	end

	-- Keep gamepad focus on a usable card action when an outdated deal arrives or resolves.
	if UI.PadOn() then
		local at = UI.PadAt()
		local staleReady = card.staleBar and card.staleBar:IsVisible() and card.staleBar.rescan and not card.staleBar.rescan.off
		if staleReady and at == card.buy and card.buy.dimmed then
			ns.Window.Focus(card.staleBar.rescan)
		elseif card.staleBar and at == card.staleBar.rescan and not staleReady then
			local to = CardTarget(true)
			if to and to ~= at then ns.Window.Focus(to) end
		end
	end
end

local function WriteSortMenu(root)
	local gear = Gear() ~= nil
	root:CreateSection("Order by")
	for _, s in ipairs(SORTS) do
		if not s.gear or gear then
			root:CreateRadio(s.label, function() return state.sort == s.key end, function()
				local wasBrowse = SORT_BY[state.sort] and SORT_BY[state.sort].browse ~= nil
				state.sort = s.key
				if state.browsing and (s.browse ~= nil or wasBrowse) then
					Browse()
				end
				ns.Window.Stale()
			end)
		end
	end
	if gear then
		root:CreateSection("Gear")
		local build = BuildName()
		root:CreateCheckbox(build and ("Only upgrades for " .. build) or "Only gear upgrades",
			function() return state.upgradesOnly end,
			function()
				state.upgradesOnly = not state.upgradesOnly
				ns.Window.Stale()
			end)
		if ns.GearPage then
			root:CreateButton("Open Upgrades finder", function() ns.Window.Open("gear") end)
		end
	end
end

local Steps = {}

Steps[1] = function(frame)
	page = frame
	side = CreateFrame("Frame", nil, page)
	side:SetPoint("TOPLEFT", 10, -4)
	side:SetPoint("BOTTOMLEFT", 10, 6)
	side:SetWidth(L.side)
	local ctrlH = UI.HEAD.window.control or 22
	searchBtn = UI.Button(side, "Search", 54, RunSearch)
	searchBtn:SetHeight(ctrlH)
	searchBtn:SetPoint("TOPRIGHT")
	search = Shop.Search(side, "Search items", function(text)
		if syncingSearch then return end
		state.find = text
		if text == "" and state.browsing and not state.cat and not Narrowed() then
			state.browsing, state.hits, state.wide = false, nil, nil
		end
		ns.Window.Stale()
	end)
	search:SetPoint("TOPLEFT")
	search:SetPoint("RIGHT", searchBtn, "LEFT", -4, 0)
	search:HookScript("OnEnterPressed", RunSearch)
	if search.clear and UI.PadSkip then UI.PadSkip(search.clear, true) end
	BuildFilters()
end

Steps[#Steps + 1] = function()
	catWell = P.Well(side)
	catWell:SetPoint("TOPLEFT", 0, -L.filters)
	catWell:SetPoint("BOTTOMRIGHT")
	local catScroll = UI.ScrollArea(catWell, L.side - 8, 300, { quiet = true, smooth = true })
	catScroll:SetPoint("TOPLEFT", 4, -4)
	catScroll:SetPoint("BOTTOMRIGHT", -4, 4)
	cats = catScroll.content
	cats.rows, cats.heads = {}, {}
	side.scroll = catScroll
end

Steps[#Steps + 1] = function()
	midWell = P.Well(page)
	midWell:SetPoint("TOPLEFT", side, "TOPRIGHT", L.gap, 0)
	midWell:SetPoint("BOTTOM", 0, 6)

	mid = CreateFrame("Frame", nil, midWell)
	mid:SetPoint("TOPLEFT", L.pad, -L.pad)
	mid:SetPoint("BOTTOMRIGHT", -L.pad, 6)
	head = Shop.Kicker(mid)
	head:SetPoint("TOPLEFT")
	head:SetPoint("RIGHT")

	if UI.MenuButton then
		sortBtn = UI.MenuButton(mid, {
			height = 16, inset = 6, font = UI.NameFont(UI.TYPE.small),
			write = WriteSortMenu,
			menu = { align = "RIGHT" },
		})
		sortBtn:SetPoint("TOPRIGHT", 0, 1)
	end
	gearChip = Shop.Chip(mid, "Upgrades", function()
		state.upgradesOnly = not state.upgradesOnly
		ns.Window.Stale()
	end)
	gearChip:SetHeight(16)
	if sortBtn then
		gearChip:SetPoint("RIGHT", sortBtn, "LEFT", -4, 0)
	else
		gearChip:SetPoint("TOPRIGHT", 0, 1)
	end
	gearChip:Hide()

	savedChip = Shop.Chip(mid, "Saved", function()
		state.savedOnly = not state.savedOnly
		ns.Window.Stale()
	end)
	savedChip:SetHeight(16)
	savedChip:Hide()

	-- The category tabs of Deals now. Their labels shorten to fit the width.
	local dealBar = CreateFrame("Frame", nil, mid)
	dealBar:SetHeight(L.tabs)
	dealBar:SetClipsChildren(true)
	dealBar.rule = Shop.Rule(dealBar)
	dealBar.rule:SetPoint("BOTTOMLEFT", 0, 0)
	dealBar.rule:SetPoint("BOTTOMRIGHT", 0, 0)
	dealBar.bar = dealBar:CreateTexture(nil, "OVERLAY")
	dealBar.bar:SetHeight(2)
	dealBar.bar:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(dealBar.bar, Theme.Accent)
	dealBar.chips = {}
	local prevTab
	for i, spec in ipairs(DEAL_KINDS) do
		local tab = CreateFrame("Button", nil, dealBar)
		tab:SetHeight(L.tabs)
		tab.text = Shop.Text(tab, UI.NameFont(UI.TYPE.small), C.dim)
		tab.text:SetPoint("CENTER", 0, 1)
		tab.text:SetText(spec.label)
		tab:SetWidth(math.ceil(tab.text:GetStringWidth()) + 12)
		tab.kind, tab.chipIdx, tab.fullLabel, tab.shortLabel = spec.key, i, spec.label, spec.short
		if prevTab then
			tab:SetPoint("LEFT", prevTab, "RIGHT", 2, 0)
		else
			tab:SetPoint("LEFT", 0, 0)
		end
		tab:SetScript("OnEnter", function(self)
			if state.dealKind ~= self.kind then UI.Ink(self.text, C.text) end
		end)
		tab:SetScript("OnLeave", function(self)
			if state.dealKind ~= self.kind then UI.Ink(self.text, C.dim) end
		end)
		tab:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			if state.dealKind == self.kind then return end
			state.dealKind = self.kind
			ns.Window.Stale()
		end)
		dealBar.chips[i] = tab
		prevTab = tab
	end
	mid.dealBar = dealBar

	scroll = UI.ScrollArea(mid, 300, 300, { quiet = true, smooth = true })
	scroll:SetPoint("TOPLEFT", 0, -22)
	scroll:SetPoint("BOTTOMRIGHT")
	list = P.List(scroll, { height = L.row, click = function(row)
		Pick(row.id, row.key)
		-- On a gamepad, focus moves to Buy (or the first rung's Buy). B there comes back to this row.
		if not UI.PadOn() then return end
		pad.mem.midIndex = row.index
		ns.Window.Draw()
		local to = CardTarget(true)
		if to then ns.Window.Step(to, row) end
	end })
	scroll:HookScript("OnVerticalScroll", function()
		if not (state.browsing and not state.more and C_AuctionHouse.RequestMoreBrowseResults) then return end
		if C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults() then return end
		local at = scroll:At() or 0
		local view = scroll:GetHeight()
		if issecretvalue(view) or not view or view <= 0 then view = 400 end
		if (#state.rows * L.row) - (at + view) < L.row * 15 then
			state.more = true
			ns.WhenReady("more", function()
				if state.browsing and not C_AuctionHouse.HasFullBrowseResults() then
					C_AuctionHouse.RequestMoreBrowseResults()
				end
			end)
		end
	end)

	emptyText = Shop.Text(mid, UI.TextFont(UI.TYPE.body), C.dim)
	emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 10)
	emptyText:Hide()
end

Steps[#Steps + 1] = function()
	local cardInnerW = L.card - L.cardPad * 2
	cardWell = P.Well(page, { card = true })
	cardWell:SetPoint("TOPRIGHT", -10, -4)
	cardWell:SetPoint("BOTTOM", 0, 6)
	cardWell:SetWidth(L.card)

	card = CreateFrame("Frame", nil, cardWell)
	card:SetPoint("TOPLEFT", L.cardPad, -L.cardPad)
	card:SetPoint("BOTTOM", 0, L.cardPad)
	card:SetWidth(cardInnerW)

	-- The market summary, shown in the card's place until an item is picked.
	local brief = CreateFrame("Frame", nil, cardWell)
	brief:SetPoint("TOPLEFT", L.cardPad, -L.cardPad)
	brief:SetPoint("BOTTOM", 0, L.cardPad)
	brief:SetWidth(cardInnerW)
	brief.rankPool, brief.padOrder = {}, {}

	brief.watchKick = Shop.Kicker(brief)
	brief.watchLink = CreateFrame("Button", nil, brief)
	brief.watchLink:SetSize(44, 16)
	brief.watchLink:SetPoint("TOPRIGHT", 0, 1)
	if UI.PadSkip then UI.PadSkip(brief.watchLink, true) end
	brief.watchLink.text = Shop.Text(brief.watchLink, UI.NameFont(UI.TYPE.tiny), C.hot)
	brief.watchLink.text:SetPoint("RIGHT")
	brief.watchLink.text:SetText("Track")
	brief.watchKick.aside:SetPoint("RIGHT", brief.watchLink, "LEFT", -6, 0)
	brief.watchKick.aside:SetWordWrap(false)
	brief.watchLink:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if ns.Window.Open("watch") and UI.PadOn() then ns.Window.Aim() end
	end)
	brief.watchRows = {}
	brief.watchEmpty = Shop.Text(brief, UI.TextFont(UI.TYPE.small), C.dim)
	brief.watchEmpty:SetText("Star any item to watch its price here.")
	brief.watchEmpty:Hide()

	brief.recentKick = Shop.Kicker(brief)
	brief.recentClear = CreateFrame("Button", nil, brief)
	brief.recentClear:SetSize(36, 16)
	brief.recentClear:SetPoint("RIGHT", brief.recentKick, "RIGHT", 0, 0)
	if UI.PadSkip then UI.PadSkip(brief.recentClear, true) end
	brief.recentClear.text = Shop.Text(brief.recentClear, UI.NameFont(UI.TYPE.tiny), C.dim)
	brief.recentClear.text:SetPoint("RIGHT")
	brief.recentClear.text:SetText("Clear")
	brief.recentClear:SetScript("OnEnter", function(self) UI.Ink(self.text, C.text) end)
	brief.recentClear:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
	brief.recentClear:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		wipe(RecentList())
		state.recentVer = state.recentVer + 1
		ns.Window.Stale()
	end)
	brief.recentRows = {}
	brief.recentEmpty = Shop.Text(brief, UI.TextFont(UI.TYPE.small), C.dim)
	brief.recentEmpty:SetText("Your recent searches show up here.")
	brief.recentEmpty:Hide()

	brief.ledgerRule = Shop.Rule(brief)
	brief.ledgerRule:SetPoint("BOTTOMLEFT", 0, 68)
	brief.ledgerRule:SetPoint("BOTTOMRIGHT", 0, 68)
	brief.ledger = {}
	local LEDGER = {
		{ label = "Listed", page = "auctions", pad = "Auctions", y = 44 },
		{ label = "Sold", page = "auctions", pad = "Auctions", y = 22 },
		{ label = "In bags", page = "sell", pad = "Sell", y = 0 },
	}
	for i, spec in ipairs(LEDGER) do
		local r = CreateFrame("Button", nil, brief)
		r:SetHeight(21)
		r:SetPoint("BOTTOMLEFT", 0, spec.y)
		r:SetPoint("BOTTOMRIGHT", 0, spec.y)
		P.Wash(r)
		r.label = Shop.Text(r, UI.TextFont(UI.TYPE.small), C.dim)
		r.label:SetPoint("LEFT", 4, 0)
		r.label:SetText(spec.label)
		r.val = Shop.Text(r, UI.NameFont(UI.TYPE.small), C.text)
		r.val:SetJustifyH("RIGHT")
		r.val:SetPoint("RIGHT", -4, 0)
		r.val:SetPoint("LEFT", r.label, "RIGHT", 8, 0)
		r.val:SetWordWrap(false)
		r.page, r.padLabel, r.briefKind = spec.page, spec.pad, "ledger"
		r:SetScript("OnEnter", function(self) self.hot:Show() end)
		r:SetScript("OnLeave", function(self) self.hot:Hide() end)
		r:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			if ns.Window.Open(self.page) and UI.PadOn() then ns.Window.Aim() end
		end)
		brief.ledger[i] = r
	end
	brief:Hide()
	cardWell.brief = brief
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(40, 40)
	card.icon:SetPoint("TOPLEFT")
	card.slot = Shy.Slot.New(card, { to = card.icon, icon = card.icon, size = 40, hover = false })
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

	card.star = CreateFrame("Button", nil, card)
	card.star:SetSize(22, 22)
	card.star:SetPoint("TOPRIGHT", 0, 1)
	if UI.PadSkip then UI.PadSkip(card.star, true) end
	card.star.hot = card.star:CreateTexture(nil, "BACKGROUND")
	card.star.hot:SetAllPoints()
	card.star.hot:SetColorTexture(1, 1, 1, 0.08)
	card.star.hot:Hide()
	card.star.glyph = card.star:CreateTexture(nil, "ARTWORK")
	card.star.glyph:SetSize(14, 14)
	card.star.glyph:SetPoint("CENTER")
	if UI.Mipped then UI.Mipped(card.star.glyph, Shy.MEDIA .. "GlyphStar") end
	card.star:SetScript("OnEnter", function(self)
		self.hot:Show()
		self.glyph:SetAlpha(1)
		if UI.Tip then UI.Tip(self, IsSaved(state.pick) and "Tracked to buy" or "Track to buy", "Keeps it on your Track and Saved lists.") end
	end)
	card.star:SetScript("OnLeave", function(self)
		self.hot:Hide()
		local on = IsSaved(state.pick)
		self.glyph:SetAlpha(on and 1 or 0.45)
		UI.TipHide(self)
	end)
	card.star:SetScript("OnClick", function()
		if not state.pick then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if ns.Watchlist then
			ns.Watchlist.Toggle(state.pick, "buy")
		else
			local fav = Favorites()
			if fav[state.pick] then fav[state.pick] = nil else fav[state.pick] = true end
		end
		if state.savedOnly and not HasFavorites() then state.savedOnly = false end
		ns.Window.Stale()
	end)

	card.name = Shop.Text(card, UI.TitleFont(UI.TYPE.lead), C.text)
	card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
	card.name:SetPoint("RIGHT", card.star, "LEFT", -4, 0)
	card.name:SetWordWrap(false)
	card.market = Shop.Text(card, UI.NameFont(UI.TYPE.note), C.text)
	card.market:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
	card.listed = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.listed:SetPoint("TOPLEFT", card.market, "BOTTOMLEFT", 0, -2)
	card.kick1 = Shop.Kicker(card)
	card.kick1:SetPoint("TOPLEFT", 0, -L.head)
	card.kick1:SetPoint("RIGHT")
	card.chart = P.PriceChart(card)
	card.chart:SetPoint("TOPLEFT", 0, -L.head - 20)
	card.kick2 = Shop.Kicker(card)
	card.kick2:SetPoint("TOPLEFT", 0, -L.head - 86)
	card.kick2:SetPoint("RIGHT")
	card.rungs = {}
end

Steps[#Steps + 1] = function()
	for i = 1, L.ladder do
		local r = CreateFrame("Frame", nil, card)
		r:SetHeight(L.rung)
		r:SetPoint("TOPLEFT", 0, -L.head - 106 - (i - 1) * L.rung)
		r:SetPoint("RIGHT")
		r.bar = r:CreateTexture(nil, "BACKGROUND")
		r.bar:SetPoint("TOPLEFT", 0, -4)
		r.bar:SetPoint("BOTTOMLEFT", 0, 4)
		r.bar:SetColorTexture(1, 1, 1, 1)
		Theme.Tint(r.bar, Theme.Accent)
		r.bar:SetAlpha(0.22)
		r.count = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
		r.count:SetPoint("LEFT", 6, 0)
		r.money = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
		r.money:SetPoint("RIGHT", -52, 0)
		r.buy = Shop.Button(r, "accent", function(b) Buy(b:GetParent().rung) end)
		r.buy:Say("Buy")
		r.buy:SetPoint("RIGHT", 0, 0)
		r.count:SetPoint("RIGHT", r.money, "LEFT", -6, 0)
		r.count:SetWordWrap(false)
		card.rungs[i] = r
	end
end

Steps[#Steps + 1] = function()
	local cardInnerW = L.card - L.cardPad * 2
	card.stepper = Shop.Stepper(card, { height = 24, max = "Max", onChange = function(n)
		state.count = n
		ns.Purchase.Drop()
		ns.Window.Stale()
	end })
	card.stepper:SetPoint("BOTTOMLEFT", 0, 0)
	if UI.PadSkip then UI.PadSkip(card.stepper, true) end
	card.buy = UI.Button(card, "Buy", cardInnerW - card.stepper:GetWidth() - L.step, function() Buy() end)
	card.buy:SetHeight(24)
	card.buy:SetPoint("LEFT", card.stepper, "RIGHT", L.step, 0)
	card.dockRule = Shop.Rule(card)
	card.owned = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.total = Shop.Text(card, UI.NameFont(UI.TYPE.small), C.dim)
	card.total:SetJustifyH("RIGHT")
	card.farm = UI.Button(card, "Where to farm it", 140, function() ns.FarmPage.For(state.pick) end)
	card.farm:SetHeight(22)
	card.farm:SetPoint("BOTTOMLEFT", 0, 0)
	card.farm:SetPoint("RIGHT")
	card:Hide()
	cardWell:Hide()

	local function Picked() return state.pick ~= nil and card:IsVisible() end
	UI.PadAction(page, "A", { text = function(at)
		if at == card.buy then return at.text:GetText() end
		if card.staleBar and at == card.staleBar.rescan then return "Re-scan" end
		if at == card.farm then return "Farm" end
		if at and at == card.verdict then return "Upgrades" end
		if at == search or at == searchBtn then return "Search" end
		if at == savedChip then return "Saved" end
		if at == gearChip then return "Upgrades" end
		if at == sortBtn then return "Sort" end
		if filters then
			if at == filters.usable then return "Usable" end
			if at == filters.quality then return "Quality" end
			if at == filters.clear then return "Clear" end
		end
		if at and at.briefKind then
			if at.briefKind == "watch" then return "Choose" end
			if at.briefKind == "recent" then return "Search" end
			return at.padLabel or ACTION_LABEL_SELECT
		end
		if at and at.kind and mid and mid.dealBar and P.In(at, mid.dealBar) then return "Filter" end
		if list and list:Has(at) then return "Choose" end
		if at and at.cat and P.In(at, cats) then return "Choose" end
		if at and at:GetParent() and at:GetParent().rung then return "Buy" end
		return ACTION_LABEL_SELECT
	end })
	local function CanSearch()
		return ns.Scan.IsOpen() and (state.find ~= "" or state.cat ~= nil or Narrowed())
	end
	UI.PadAction(page, "X", { text = function(at)
		if at == search and search:GetText() ~= "" then return "Clear" end
		if at and P.In(at, side) and CanSearch() then return "Search" end
		if not Picked() then return nil end
		return IsSaved(state.pick) and "Unsave" or "Save"
	end, run = function(at)
		if at == search and search:GetText() ~= "" then
			search:SetText("")
			state.find = ""
			if state.browsing and not state.cat and not Narrowed() then
				state.browsing, state.hits, state.wide = false, nil, nil
			end
			ns.Window.Stale()
			return
		end
		if at and P.In(at, side) and CanSearch() then
			RunSearch()
			return
		end
		if Picked() then card.star:Click() end
	end })
	local function CanRescan(at)
		return Picked() and card.staleBar and card.staleBar:IsVisible() and card.staleBar.rescan
			and not card.staleBar.rescan.off and at ~= card.staleBar.rescan
	end
	UI.PadAction(page, "Y", { text = function(at)
		if CanRescan(at) then return "Re-scan" end
		if Picked() and card.farm:IsVisible() then return "Farm" end
		if search and search:IsVisible() then return "Search" end
		return nil
	end, run = function(at)
		if CanRescan(at) then
			RescanPicked()
		elseif Picked() and card.farm:IsVisible() then
			card.farm:Click()
		elseif search and search:IsVisible() then
			ns.Window.Focus(search)
			search:SetFocus()
		end
	end })
end

local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

local function First()
	if state.pinned then
		local to = CardTarget(true)
		if to then return to end
	end
	local row = list and list:First()
	return row or search
end

local function SideTarget()
	if pad.mem.side and pad.mem.side:IsVisible() and P.In(pad.mem.side, side) then return pad.mem.side end
	if state.cat then
		for i = 1, #pad.catOrder do
			local r = pad.catOrder[i]
			if r:IsVisible() and r.cat == state.cat then return r end
		end
	end
	if pad.catOrder[1] and pad.catOrder[1]:IsVisible() then return pad.catOrder[1] end
	return search
end

function MidTarget()
	if not (list and list.n > 0) then return nil end
	return list:Row(pad.mem.midIndex) or list:First()
end

local function MidHeaderTarget()
	if sortBtn and sortBtn:IsVisible() then return sortBtn end
	if gearChip and gearChip:IsVisible() then return gearChip end
	if savedChip and savedChip:IsVisible() then return savedChip end
	return nil
end

-- UI.PadArea scrolls the category the pad lands on into view.
local function FocusSide(to)
	if not to then return false end
	return ns.Window.Focus(to)
end

-- The core handles Up and Down within a list that scrolls. This runs past its first or last stop.
local function Edge(dir, at)
	if P.In(at, side) then
		if dir == "UP" or dir == "DOWN" then
			if P.In(at, cats) then
				if dir == "UP" then
					return ns.Window.Focus(filters.boxes.min) or ns.Window.Focus(filters.usable) or true
				end
				return true
			end
			if dir == "DOWN" then
				if at == search then return ns.Window.Focus(filters.usable) or true end
				if at == searchBtn then return ns.Window.Focus(filters.quality) or ns.Window.Focus(filters.usable) or true end
				if at == filters.usable or at == filters.quality then return ns.Window.Focus(filters.boxes.min) or true end
				if pad.catOrder[1] and pad.catOrder[1]:IsVisible() then return FocusSide(pad.catOrder[1]) end
				return true
			end
			if at == filters.boxes.min or at == filters.boxes.max or at == filters.clear then
				return ns.Window.Focus(filters.usable) or true
			end
			if at == filters.quality and searchBtn and searchBtn:IsVisible() then return ns.Window.Focus(searchBtn) or true end
			if at == filters.usable or at == filters.quality then return ns.Window.Focus(search) or true end
			return true
		end
		if dir == "LEFT" then
			if at == searchBtn and search and search:IsVisible() then return ns.Window.Focus(search) or true end
			if at == filters.quality and filters.usable and filters.usable:IsVisible() then return ns.Window.Focus(filters.usable) or true end
			if at == filters.clear and filters.boxes.max and filters.boxes.max:IsVisible() then return ns.Window.Focus(filters.boxes.max) or true end
			if at == filters.boxes.max and filters.boxes.min and filters.boxes.min:IsVisible() then return ns.Window.Focus(filters.boxes.min) or true end
			return true
		end
		if dir == "RIGHT" then
			if at == search and searchBtn and searchBtn:IsVisible() then return ns.Window.Focus(searchBtn) or true end
			if at == filters.usable and filters.quality and filters.quality:IsVisible() then return ns.Window.Focus(filters.quality) or true end
			if at == filters.boxes.min and filters.boxes.max and filters.boxes.max:IsVisible() then return ns.Window.Focus(filters.boxes.max) or true end
			if at == filters.boxes.max and filters.clear and filters.clear:IsVisible() then return ns.Window.Focus(filters.clear) or true end
			pad.mem.side = at
			local to = MidTarget() or CardTarget(false)
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	if P.In(at, midWell) then
		local dealBar = mid and mid.dealBar
		local function ActiveDealTab()
			if not (dealBar and dealBar:IsVisible()) then return nil end
			for _, ch in ipairs(dealBar.chips) do
				if ch:IsVisible() and ch.kind == state.dealKind then return ch end
			end
			return dealBar.chips[1]
		end
		if list and list:Has(at) then
			if dir == "UP" or dir == "DOWN" then
				if dir == "UP" then
					pad.mem.midIndex = at.index
					local to = ActiveDealTab() or MidHeaderTarget()
					if to then return ns.Window.Focus(to) end
				end
				return true
			end
			pad.mem.midIndex = at.index
		elseif dealBar and P.In(at, dealBar) then
			if dir == "LEFT" or dir == "RIGHT" then
				local idx = at.chipIdx or 1
				local nxt = dealBar.chips[dir == "RIGHT" and (idx + 1) or (idx - 1)]
				if nxt and nxt:IsVisible() then return ns.Window.Focus(nxt) or true end
				if dir == "LEFT" then return FocusSide(SideTarget()) or true end
				local to = CardTarget(false)
				if to then return ns.Window.Focus(to) end
				return true
			end
			if dir == "UP" then
				local h = MidHeaderTarget()
				if h then return ns.Window.Focus(h) end
				return true
			end
			if dir == "DOWN" then
				local to = MidTarget()
				if to then return ns.Window.Focus(to) end
				return true
			end
			return true
		else
			if dir == "LEFT" or dir == "RIGHT" then
				local hdr = pad.midHdr
				if not hdr then
					hdr = {}
					pad.midHdr = hdr
				end
				wipe(hdr)
				if savedChip and savedChip:IsVisible() then hdr[#hdr + 1] = savedChip end
				if gearChip and gearChip:IsVisible() then hdr[#hdr + 1] = gearChip end
				if sortBtn and sortBtn:IsVisible() then hdr[#hdr + 1] = sortBtn end
				for i = 1, #hdr do
					if hdr[i] == at then
						local nxt = hdr[dir == "RIGHT" and (i + 1) or (i - 1)]
						if nxt then return ns.Window.Focus(nxt) or true end
						break
					end
				end
			end
			if dir == "DOWN" then
				local to = ActiveDealTab() or MidTarget()
				if to then return ns.Window.Focus(to) end
				return true
			end
			if dir == "UP" then return true end
		end
		if dir == "LEFT" then return FocusSide(SideTarget()) or true end
		if dir == "RIGHT" then
			local to = CardTarget(false)
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	if P.In(at, cardWell) then
		if cardWell.brief and P.In(at, cardWell.brief) and (dir == "UP" or dir == "DOWN") then
			local order = BriefOrder()
			if order then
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
			end
			return true
		end
		if card and P.In(at, card) and (dir == "UP" or dir == "DOWN") then
			local order = pad.cardOrder
			if not order then
				order = {}
				pad.cardOrder = order
			end
			wipe(order)
			if card.verdict and card.verdict:IsVisible() then order[#order + 1] = card.verdict end
			if card.staleBar and card.staleBar:IsVisible() and card.staleBar.rescan and not card.staleBar.rescan.off then
				order[#order + 1] = card.staleBar.rescan
			end
			for i = 1, #card.rungs do
				local b = card.rungs[i].buy
				if b and b:IsVisible() then order[#order + 1] = b end
			end
			if card.buy and card.buy:IsVisible() then order[#order + 1] = card.buy end
			if card.farm and card.farm:IsVisible() then order[#order + 1] = card.farm end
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
			return true
		end
		if dir == "LEFT" then
			pad.mem.card = at
			local to = MidTarget()
			if to then return ns.Window.Focus(to) end
			return FocusSide(SideTarget()) or true
		end
		return true
	end
	return false
end

local drawnRows, compactRows
local function FillBuyRow(row, i)
	-- drawnRows can be state.rows, which Browse and Reset wipe before the next Draw. A scroll in between calls this with
	-- the old row count, so there may be no entry. The next Lay fills the row.
	local r = drawnRows[i]
	if not r then return end
	if row.Compact then row:Compact(compactRows) end
	local chk = (not state.browsing and not state.savedOnly) and dealSnap.checked[r.item] or nil
	local checkVer = chk and chk.ver or 0
	local priced = ns.Book.ItemStamp(r.item)
	local upSort = state.sort == "upgrade"
	if row.shows == r and row.known and row.drawn == drawn and row.id == r.item and SameKey(row.key, r.key)
		and row.unit == r.unit and row.quantity == r.quantity and row.priced == priced
		and row.compact == compactRows and row.checkVer == checkVer and row.upSort == upSort then
		local picked = state.pick == r.item and (not r.key or SameKey(state.key, r.key))
		if row.picked ~= picked then row:Pick(picked) end
		return
	end
	row.shows, row.drawn, row.unit, row.quantity, row.priced, row.checkVer, row.upSort =
		r, drawn, r.unit, r.quantity, priced, checkVer, upSort
	row:Item(r.item, nil, r.key, true)
	local showUnit = (chk and not chk.soldOut and chk.unit) or r.unit
	local showQty = (chk and chk.quantity) or r.quantity
	local word, color
	if chk and chk.soldOut then
		word, color = "outdated", C.alert
		row:SetAlpha(0.62)
	elseif chk and chk.stale then
		word, color = "outdated", C.alert
		row:SetAlpha(0.82)
	else
		local price = ns.Book.Price(r.item)
		word, color = P.Versus(showUnit, r.market or (price and price.market))
		row:SetAlpha(1)
	end
	local verdict, mark, gear = P.Gear(r.item, r.key)
	row:Mark(mark)
	if chk and chk.soldOut then
		row:Say("sold out since last scan", C.alert)
	elseif chk and chk.stale then
		row:Say(("was %s on last scan"):format(UI.Money(r.unit, true, 10, row.sub)), C.dim)
	elseif mark and gear and gear.Words then
		local gain = gear:Words(verdict)
		local tag = verdict.kind == "later" and ("Lvl %d  ·  %s"):format(verdict.later or 0, gain) or gain
		row:Say(tag ~= "" and tag or ("%s listed"):format(BreakUpLargeNumbers(showQty or 0)),
			verdict.kind == "upgrade" and C.good or C.alert)
	elseif upSort and verdict and verdict.kind == "later" and verdict.later then
		row:Say(("Requires Lvl %d  ·  %s listed"):format(verdict.later, BreakUpLargeNumbers(showQty or 0)), C.dim)
	elseif r.save and r.save > 0 then
		row:Say(("Save %s  ·  %s listed"):format(UI.Money(r.save, true, 10, row.sub), BreakUpLargeNumbers(showQty or 0)), C.dim)
	else
		row:Say((showQty and showQty > 0) and ("%s listed"):format(BreakUpLargeNumbers(showQty)) or "saved item", C.dim)
	end
	row:Price(chk and chk.soldOut and r.unit or showUnit, word, color)
	if not compactRows then
		local tr = (ns.Book.Trend and ns.Book.Trend(r.item, showUnit)) or ns.Book.History(r.item)
		row:Trend(tr, tr and #tr >= 2 and (tr[#tr] < tr[1] and C.good or tr[#tr] > tr[1] and C.bad or C.hot) or C.hot)
	end
	row:Pick(state.pick == r.item and (not r.key or SameKey(state.key, r.key)))
end

local function Draw(_, width, height)
	-- The middle is anchored to the card while the card shows, so the two never overlap.
	local sideW = width >= 880 and L.side or 188
	if side.w ~= sideW then
		side.w = sideW
		side:SetWidth(sideW)
	end
	DrawSide(height - 10 - L.filters - 8)
	local rows = Rows()
	if state.pick and not SameKey(state.askedKey, state.key) then Search() end

	local isDeals = not state.savedOnly and not state.browsing
	local cardW = width >= 920 and L.card or math.max(232, math.min(L.card, math.floor(width * 0.29)))
	local roomWithCard = width - 10 - sideW - L.gap - L.gap - cardW - 10
	local showBrief = isDeals and state.pick == nil and roomWithCard >= 320
	local hasRight = state.pick ~= nil or showBrief
	if cardWell.w ~= cardW then
		cardWell.w = cardW
		cardWell:SetWidth(cardW)
		local innerC = cardW - L.cardPad * 2
		card:SetWidth(innerC)
		if cardWell.brief then cardWell.brief:SetWidth(innerC) end
	end
	local midWellW = hasRight and math.max(180, roomWithCard) or math.max(200, width - 10 - sideW - L.gap - 10)
	if midWell.hasRight ~= hasRight or midWell.w ~= midWellW then
		midWell.hasRight, midWell.w = hasRight, midWellW
		midWell:ClearAllPoints()
		midWell:SetPoint("TOPLEFT", side, "TOPRIGHT", L.gap, 0)
		midWell:SetPoint("BOTTOM", 0, 6)
		if hasRight then
			midWell:SetPoint("RIGHT", cardWell, "LEFT", -L.gap, 0)
		else
			midWell:SetPoint("RIGHT", -10, 0)
		end
	end

	local midInnerW = midWellW - L.pad * 2
	if sortBtn then
		local s = SORT_BY[state.sort] or SORTS[1]
		sortBtn:SetLabel(s.short, state.sort ~= "price" and C.hot or C.dim)
	end
	local hasGear = Gear() ~= nil
	gearChip:SetShown(hasGear)
	if hasGear then
		if gearChip.SetOn then gearChip:SetOn(state.upgradesOnly) end
		UI.Ink(gearChip.text, state.upgradesOnly and C.good or C.dim)
	end
	local showSaved = state.savedOnly or HasFavorites()
	savedChip:SetShown(showSaved)
	if showSaved then
		savedChip:ClearAllPoints()
		local anchor = hasGear and gearChip or sortBtn
		if anchor then
			savedChip:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
		else
			savedChip:SetPoint("TOPRIGHT", 0, 1)
		end
		if savedChip.SetOn then savedChip:SetOn(state.savedOnly) end
		UI.Ink(savedChip.text, state.savedOnly and C.hot or C.dim)
	end

	-- The heading's side text ends before the leftmost control at the right.
	local leftCtrl = (showSaved and savedChip) or (hasGear and gearChip) or sortBtn
	if head.bound ~= leftCtrl then
		head.bound = leftCtrl
		head.aside:ClearAllPoints()
		head.aside:SetPoint("LEFT", head.text, "RIGHT", 6, 0)
		if leftCtrl then head.aside:SetPoint("RIGHT", leftCtrl, "LEFT", -6, 0) else head.aside:SetPoint("RIGHT", 0, 0) end
		head.aside:SetWordWrap(false)
	end

	local found
	if state.savedOnly then
		found = ("%d saved"):format(#rows)
	elseif state.wide then
		found = #rows > 0 and ("none in %s, but %d in the categories lit on the left"):format(state.cat and state.cat.name or "it", #rows)
			or ("nothing anywhere for \"%s\""):format(state.find)
	elseif ns.Waiting("browse") then
		found = "asking the auction house..."
	else
		local partial = state.browsing and C_AuctionHouse.HasFullBrowseResults and not C_AuctionHouse.HasFullBrowseResults()
		found = ("%d%s found"):format(#rows, partial and "+" or "")
	end
	local title = state.savedOnly and "Saved" or (state.browsing and "Items" or "Deals now")
	local sub
	if state.savedOnly or state.browsing then
		sub = midInnerW >= 340 and found or ""
	else
		sub = midInnerW >= 420 and (#rows > 0 and "under market on your last scan" or "scan below to find them") or ""
	end
	head:Say(title, sub)

	local topY = 22
	local dealBar = mid.dealBar
	if dealBar then
		dealBar:SetShown(isDeals)
		if isDeals then
			local compactTabs = midInnerW < 310
			if dealBar.drawnKind ~= state.dealKind or dealBar.drawnTheme ~= drawn or dealBar.compact ~= compactTabs then
				dealBar.drawnKind, dealBar.drawnTheme, dealBar.compact = state.dealKind, drawn, compactTabs
				dealBar:ClearAllPoints()
				dealBar:SetPoint("TOPLEFT", 0, -topY)
				dealBar:SetPoint("TOPRIGHT", 0, -topY)
				local padX = compactTabs and 8 or 12
				for _, ch in ipairs(dealBar.chips) do
					ch.text:SetText(compactTabs and ch.shortLabel or ch.fullLabel)
					ch:SetWidth(math.ceil(ch.text:GetStringWidth()) + padX)
					local on = ch.kind == state.dealKind
					UI.Ink(ch.text, on and C.head or C.dim)
					if on then
						dealBar.bar:ClearAllPoints()
						dealBar.bar:SetPoint("BOTTOMLEFT", ch, "BOTTOMLEFT", 3, 0)
						dealBar.bar:SetPoint("BOTTOMRIGHT", ch, "BOTTOMRIGHT", -3, 0)
					end
				end
			end
			topY = topY + L.tabs + 4
		end
	end
	if mid.scrollTop ~= topY then
		mid.scrollTop = topY
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", 0, -topY)
		scroll:SetPoint("BOTTOMRIGHT")
	end

	emptyText:SetShown(#rows == 0)
	if #rows == 0 then
		if state.savedOnly then
			emptyText:SetText("Star any item's card to keep it on your Saved list.")
		elseif state.upgradesOnly then
			emptyText:SetText("No gear upgrades in these results.")
		elseif state.browsing then
			emptyText:SetText(ns.Waiting("browse") and "Asking the auction house..." or "Nothing matched your search.")
		elseif state.dealKind ~= "all" then
			emptyText:SetText("No deals in this category right now. Pick All or scan below.")
		elseif ns.Scan.Wait() > 0 then   -- the server allows no new scan yet
			emptyText:SetText("No deals under market right now.")
		else
			emptyText:SetText("Press Scan Prices below to find deals under market.")
		end
	end

	local midViewH = math.max(80, height - 10 - L.pad - topY - 6)
	compactRows = midInnerW < 310
	scroll.content:SetWidth(midInnerW - ((#rows * L.row) > (midViewH + 1) and 7 or 0))
	drawnRows = rows
	list:Lay(#rows, FillBuyRow, midViewH)
	scroll:Update()
	DrawCard(cardW - L.cardPad * 2, height - 10 - L.cardPad * 2, showBrief)
	if pad.pending and #rows > 0 and UI.PadOn() then
		local from = pad.pending
		pad.pending = nil
		if UI.PadAt() == from and from:IsVisible() then
			local to = list:First()
			if to then ns.Window.Step(to, from) end
		end
	end
end

-- The auction house closed: the search, the category and the filters go, so the next visit starts on the deals.
-- The sort and your recent searches stay.
local function Reset()
	state.find, state.cat, state.open, state.subOpen, state.searchAt = "", nil, nil, nil, nil
	state.browsing, state.wide, state.hits, state.more = false, nil, nil, false
	state.savedOnly, state.upgradesOnly, state.dealKind = false, false, "all"
	state.browseSeq = state.browseSeq + 1
	wipe(state.rows)
	whole = false
	ns.Forget("browse")
	ns.Forget("more")
	local f = Filter()
	f.usable, f.exact, f.quality, f.min, f.max = false, false, 0, 0, 0
	if filters then
		for _, box in pairs(filters.boxes) do
			if box:HasFocus() then box:ClearFocus() end
		end
	end
	if search and search:GetText() ~= "" then
		syncingSearch = true
		search:SetText("")
		syncingSearch = false
	end
	wipe(pad.mem)
	pad.pending = nil
	if scroll then scroll:Jump(0) end
	if side and side.scroll then side.scroll:Jump(0) end
end

ns.AddPage({ key = "buy", label = "Buy", order = 1, Steps = Steps, Build = Build, Draw = Draw, First = First, Edge = Edge,
	Reset = Reset })
-- For tests.
ns.BuyPage = { state = state, Parts = function() return list, card, search, filters, sortBtn, gearChip, savedChip, searchBtn, emptyText end,
	Dashboard = function() return cardWell and cardWell.brief, mid and mid.dealBar end,
	Cats = function() return pad.catOrder, side and side.scroll end,
	Browse = function() Browse() end, Pick = function(item, key) Pick(item, key, true) end, Find = FindItem }

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED",
	"ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
	"AUCTION_HOUSE_CLOSED", "PLAYER_MONEY", "ITEM_KEY_ITEM_INFO_RECEIVED" }) do
	events:RegisterEvent(event)
end
local ReadWhole = Shy.Shop.Later(Shy.Clocked("auction: buy", function()
	whole = false
	Heard()
end))
events:SetScript("OnEvent", Shy.Clocked("auction: buy", function(_, event, ...)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		if not state.browsing then return end
		whole = true
		ReadWhole()
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		local added = ...
		if whole or not state.browsing then return end
		Heard(type(added) == "table" and added or nil)
	elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		local item = ...
		if type(item) == "number" and not issecretvalue(item) then
			if state.pick == item then state.heardKey = state.key end
			CheckLiveDeal(item)
		end
		if ns.Window.Page() == "buy" then ns.Window.Stale() end
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
		local key = ...
		if type(key) == "table" then
			if SameKey(key, state.key) then state.heardKey = state.key end
			local item = key.itemID
			if type(item) == "number" and not issecretvalue(item) then CheckLiveDeal(item) end
		end
		if ns.Window.Page() == "buy" then ns.Window.Stale() end
	elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "COMMODITY_PURCHASE_FAILED" then
		if state.pick then Search() end
		if ns.Window.Page() == "buy" then ns.Window.Stale() end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		state.pick, state.key, state.pinned = nil, nil, nil
		state.asked, state.askedKey, state.heardKey = nil, nil, nil
		dealSnap.dirty = true
		wipe(dealSnap.checked)
		wipe(state.ladder)
	elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
		if ns.Window.Page() ~= "buy" then return end
		local itemID = ...
		if type(itemID) == "number" and not issecretvalue(itemID) then
			local hit = state.pick == itemID
			if not hit and list then
				for _, row in ipairs(list.rows) do
					if row.shown and (row.id == itemID or not row.known) then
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
		if ns.Window.Page() == "buy" then ns.Window.Stale() end
	end
end))
