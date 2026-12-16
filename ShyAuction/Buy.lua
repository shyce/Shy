-- Buy: the game's categories (three levels deep), a search and what it is narrowed to at the left; the items in the
-- middle, each its lowest price against the market, how many are listed, ShyGear's word on gear and the last scans as a
-- line (with nothing asked for, the deals your scans found, or your saved items); the item picked at the right: its
-- build verdict, its trend, the cheapest listings, an anchored Buy dock, and where to farm it instead.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop
local P = ns.Parts

local L = { side = 212, gap = 8, card = 278, pad = 8, cardPad = 10, row = 34, rung = 22, ladder = 6, step = 8, head = 56, filters = 80 }

local page, side, search, catWell, cats, midWell, mid, scroll, list, head, sortBtn, gearChip, savedChip, emptyText, cardWell, card
local state = {
	find = "", cat = nil, open = nil, subOpen = nil,
	rows = {}, view = {}, savedRows = {}, pick = nil, ladder = {}, count = 1,
	sort = "price", upgradesOnly = false, savedOnly = false,
}
-- A row in sight showing the same result as before, its price and name as they were, stands as it is: drawn moves
-- when a name comes in, gear verdicts update or the theme changes, and every row is filled again.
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

local function HasFavorites()
	return next(Favorites()) ~= nil
end

-- The game's categories (its own table, read only), up to three levels deep; never the WoW Token's.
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

-- The auction house answers one question at a time: one asked while it is busy waits (ns.WhenReady), the newest only.
local function Ask(query)
	ns.WhenReady("browse", function()
		ns.Note("SendBrowseQuery", query.searchString, #query.itemClassFilters)
		C_AuctionHouse.SendBrowseQuery(query)
		ns.Window.Stale()
	end)
end

-- What a search is narrowed to (T.db.filter): what you can use, exact name, the least quality, a level range. With none
-- set the auction house is asked with none. With any, every quality from the least up goes along, as the game's window sends.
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

local function Filters()
	if not Narrowed() then return {} end
	local f, list = Filter(), {}
	if f.usable and F then list[#list + 1] = F.UsableOnly end
	if f.exact and F and F.ExactMatch then list[#list + 1] = F.ExactMatch end
	for q = f.quality or 0, #QUALITY do
		if QUALITY[q] then list[#list + 1] = QUALITY[q] end
	end
	return list
end

-- A category's filters (or all its children's when a mid-level grouping like One-Handed has none of its own).
local function CatFilters(cat)
	if not cat then return {} end
	if cat.filters and #cat.filters > 0 then return cat.filters end
	local out = {}
	for _, sub in ipairs(cat.subCategories or {}) do
		for _, f in ipairs(CatFilters(sub)) do out[#out + 1] = f end
	end
	return out
end

-- wide: the same words over every category (the one picked found nothing).
local function Browse(wide)
	local cat = state.cat
	if state.find == "" and not cat then
		state.browsing, state.hits, state.wide = false, nil, nil
		return
	end
	state.savedOnly = false
	state.browsing, state.wide, state.more = true, wide and true or nil, false
	if not wide then state.hits = nil end
	wipe(state.rows)
	local f = Filter()
	local classFilters = (cat and not wide) and CatFilters(cat) or {}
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
	Ask({
		searchString = state.find, sorts = BrowseSorts(),
		minLevel = f.min or 0, maxLevel = f.max or 0,
		filters = filters, itemClassFilters = classFilters,
	})
end

-- Which categories the results stand in: { [category] = how many }, across all three levels.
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

-- The rows from `from` on counted into the hits.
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

-- What gear is weighed for, by name: a build ("Frost"), or a role while one is weighed ("Tanking").
local function BuildName()
	local g = Gear()
	local info = g and g.TargetInfo and g:TargetInfo() or nil
	return info and info.name or nil
end

-- "Best upgrade": each row's rank, read once before a sort (P.Gear in a comparator is asked n log n times).
local ranks = {}
local function UpgradeRank(r)
	local v = P.Gear(r.item, r.key)
	if not v then return -1000 end
	if v.kind == "upgrade" then return 1000 + (v.keep or 0) end
	if v.kind == "later" then return 500 + (v.keep or 0) end
	return v.score or -900
end
local function ByUpgrade(a, b)
	local sa, sb = ranks[a], ranks[b]
	if sa ~= sb then return sa > sb end
	return (a.unit or 0) < (b.unit or 0)
end

local function SavedRows()
	local out = state.savedRows
	wipe(out)
	for item in pairs(Favorites()) do
		local p = ns.Book.Price(item)
		out[#out + 1] = {
			item = item,
			key = C_AuctionHouse.MakeItemKey(item),
			unit = p and (p.unit or p.market) or nil,
			quantity = p and p.quantity or 0,
		}
	end
	table.sort(out, function(a, b) return (P.Name(a.item, a.key) or "") < (P.Name(b.item, b.key) or "") end)
	return out
end

-- What the middle shows: saved items, browse results, or with nothing asked for, the deals; filtered/sorted when asked.
local function Rows()
	local raw = state.savedOnly and SavedRows()
		or (state.browsing and state.rows or ns.Book.Deals(60, (T.db.deals or 10) / 100))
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
		table.sort(out, function(a, b)
			local pa, pb = ns.Book.Price(a.item), ns.Book.Price(b.item)
			local ma, mb = pa and pa.market or 0, pb and pb.market or 0
			local oa = ma > 0 and (1 - (a.unit or ma) / ma) or -99
			local ob = mb > 0 and (1 - (b.unit or mb) / mb) or -99
			if oa ~= ob then return oa > ob end
			return (a.unit or 0) < (b.unit or 0)
		end)
	elseif sort == "upgrade" and gear then
		wipe(ranks)
		for i = 1, #out do ranks[out[i]] = UpgradeRank(out[i]) end
		table.sort(out, ByUpgrade)
		wipe(ranks)
	elseif not state.browsing or state.savedOnly then
		if sort == "priceDesc" then
			table.sort(out, function(a, b) return (a.unit or 0) > (b.unit or 0) end)
		elseif sort == "name" then
			table.sort(out, function(a, b) return (P.Name(a.item, a.key) or "") < (P.Name(b.item, b.key) or "") end)
		else
			table.sort(out, function(a, b) return (a.unit or math.huge) < (b.unit or math.huge) end)
		end
	end
	return out
end

-- The results as rows. A row table is kept for the next search to write over: a browse can bring hundreds.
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
		if from == 1 or not state.hits then state.hits, from = {}, 1 end
		Hits(state.hits, rows, from)
	end
	ns.Window.Stale()
end

local function Search()
	state.asked = state.pick
	ns.Search(state.key)
end

local function SameKey(a, b)
	if a == b then return true end
	if not (a and b) then return false end
	return a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0) and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end

local function Pick(item, key)
	state.pick, state.key, state.ladder = item, key or C_AuctionHouse.MakeItemKey(item), {}
	ns.Purchase.Drop()
	ns.lastPick = item
	state.count = 1
	Search()
	ns.Window.Stale()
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

-- Under the search: Usable, a plated Quality dropdown (UI.MenuButton + UI.Menu with quality colors and Exact match),
-- a level range, and Clear.
local filters
local function Again()
	if state.browsing or state.cat then Browse() end
	ns.Window.Stale()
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
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
	box:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
	box:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		Filter()[key] = tonumber(self:GetText()) or 0
		filters.at = GetTime()
		C_Timer.After(0.4, function()
			if filters.at and GetTime() - filters.at >= 0.39 then Again() end
		end)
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
		if filters.quality.hadCol ~= hasCol then
			filters.quality.hadCol = hasCol
			local qW = filters.quality.fixedW or 144
			filters.quality.text:ClearAllPoints()
			filters.quality.text:SetPoint("LEFT", hasCol and 19 or 8, 0)
			filters.quality.text:SetWidth(qW - (hasCol and 38 or 27))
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
			tip = "Quality and search filters (right-click steps quality)",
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

-- The left: the search and the categories (up to three levels: GroupHead -> SubCategory -> Leaf).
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
	Browse()
	ns.Window.Stale()
end

local function Head(i)
	local h = cats.heads[i]
	if h then return h end
	h = UI.GroupHead(cats, { height = HEAD.height, rail = HEAD.rail, gutter = HEAD.gutter, right = 6, foldSize = HEAD.fold,
		branches = HEAD.branch, line = true,
		click = function(self, button)
			if button ~= "LeftButton" or not self.cat then return end
			Choose(self.cat)
		end })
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
	row:SetScript("OnClick", function(self) Choose(self.cat) end)
	cats.rows[i] = row
	return row
end

local function DrawSide(viewH)
	DrawFilters()
	local y, heads, subs = 0, 0, 0
	for _, cat in ipairs(Categories()) do
		heads = heads + 1
		local h = Head(heads)
		h.cat = cat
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
	local overflows = viewH and y > (viewH + 1) or false
	cats:SetWidth(L.side - 8 - (overflows and 6 or 0))
	cats:SetHeight(math.max(1, y))
	side.scroll:Update()
end

-- Lazy ShyGear verdict banner on the right card (allocated only when an equippable item has a verdict).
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

-- The right: the item card, sections flowing cleanly down to the anchored Purchase Dock.
local function DrawCard(width, cardH)
	local item = state.pick
	local show = item ~= nil
	cardWell:SetShown(show)
	card:SetShown(show)
	if not show then return end
	local name, quality, icon = P.Name(item, state.key)
	card.icon:SetTexture(icon or 134400)
	card.slot:Quality(quality)
	card.name:SetText(name)
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	if color then card.name:SetTextColor(color.r, color.g, color.b) end

	local saved = Favorites()[item] == true
	UI.Tint(card.star.glyph, saved and C.hot or C.dim)
	card.star.glyph:SetAlpha(saved and 1 or 0.45)

	-- Each listing is judged by its own link: a random-suffix group holds rolls with different stats. The verdict speaks
	-- for the cheapest one, the one Buy takes.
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
		local over = verdict.over and verdict.over.name and ("replaces " .. verdict.over.name) or "fills empty slot"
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

	-- The cheapest listings.
	card.kick2:ClearAllPoints()
	card.kick2:SetPoint("TOPLEFT", 0, -y)
	card.kick2:SetPoint("RIGHT")
	card.kick2:Say("Cheapest", #state.ladder == 0 and "asking the auction house..." or "")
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
				-- Rolls differ: say what this one does for you.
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

	-- Anchored bottom Purchase Dock: works for BOTH commodities (with count stepper) and single items / equipment.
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
			card.buy:SetLabel("Checking listings...")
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

local function Build(frame)
	page = frame
	side = CreateFrame("Frame", nil, page)
	side:SetPoint("TOPLEFT", 10, -4)
	side:SetPoint("BOTTOMLEFT", 10, 6)
	side:SetWidth(L.side)
	search = Shop.Search(side, "Search the auction house", function(text)
		state.find = text
		state.searchAt = GetTime()
		C_Timer.After(0.4, function()
			if state.searchAt and GetTime() - state.searchAt >= 0.39 then
				Browse()
				ns.Window.Stale()
			end
		end)
	end)
	search:SetPoint("TOPLEFT")
	search:SetPoint("RIGHT")
	BuildFilters()

	catWell = P.Well(side)
	catWell:SetPoint("TOPLEFT", 0, -L.filters)
	catWell:SetPoint("BOTTOMRIGHT")
	local catScroll = UI.ScrollArea(catWell, L.side - 8, 300, { quiet = true, smooth = true })
	catScroll:SetPoint("TOPLEFT", 4, -4)
	catScroll:SetPoint("BOTTOMRIGHT", -4, 4)
	cats = catScroll.content
	cats.rows, cats.heads = {}, {}
	side.scroll = catScroll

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

	scroll = UI.ScrollArea(mid, 300, 300, { quiet = true, smooth = true })
	scroll:SetPoint("TOPLEFT", 0, -22)
	scroll:SetPoint("BOTTOMRIGHT")
	list = P.List(scroll, { height = L.row, click = function(row)
		Pick(row.id, row.key)
		-- (On a gamepad, an item picked: the pad goes on to Buy, its card drawn now; B there comes back here.)
		if not UI.PadOn() then return end
		ns.Window.Draw()
		if card.buy:IsVisible() then ns.Window.Step(card.buy, row) end
	end })
	-- Ask the auction house for more browse results as you scroll near the foot of a partial batch.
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

	local cardInnerW = L.card - L.cardPad * 2
	cardWell = P.Well(page, { card = true })
	cardWell:SetPoint("TOPRIGHT", -10, -4)
	cardWell:SetPoint("BOTTOM", 0, 6)
	cardWell:SetWidth(L.card)

	card = CreateFrame("Frame", nil, cardWell)
	card:SetPoint("TOPLEFT", L.cardPad, -L.cardPad)
	card:SetPoint("BOTTOM", 0, L.cardPad)
	card:SetWidth(cardInnerW)
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(40, 40)
	card.icon:SetPoint("TOPLEFT")
	card.slot = Shy.Slot.New(card, { to = card.icon, icon = card.icon, size = 40, hover = false })
	card.tipZone = CreateFrame("Frame", nil, card)
	card.tipZone:SetPoint("TOPLEFT")
	card.tipZone:SetPoint("TOPRIGHT", -24, 0)
	card.tipZone:SetHeight(44)
	card.tipZone:EnableMouse(true)
	card.tipZone:SetScript("OnEnter", function()
		if not state.pick then return end
		local tip = UI.GameTipAt(card.tipZone, card.icon)
		if tip then P.ShowItemTip(tip, state.pick, state.key, card.pickLink) end
	end)
	card.tipZone:SetScript("OnLeave", function() GameTooltip:Hide() end)

	card.star = CreateFrame("Button", nil, card)
	card.star:SetSize(20, 20)
	card.star:SetPoint("TOPRIGHT", 2, 1)
	card.star.glyph = card.star:CreateTexture(nil, "ARTWORK")
	card.star.glyph:SetSize(13, 13)
	card.star.glyph:SetPoint("CENTER")
	if UI.Mipped then UI.Mipped(card.star.glyph, Shy.MEDIA .. "GlyphStar") end
	card.star:SetScript("OnEnter", function(self)
		self.glyph:SetAlpha(1)
		if UI.Tip then UI.Tip(self, Favorites()[state.pick] and "Saved item" or "Save item", "Keep on your Saved list for quick price checks.") end
	end)
	card.star:SetScript("OnLeave", function(self)
		local on = state.pick and Favorites()[state.pick] == true
		self.glyph:SetAlpha(on and 1 or 0.45)
		GameTooltip:Hide()
	end)
	card.star:SetScript("OnClick", function()
		if not state.pick then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		local fav = Favorites()
		if fav[state.pick] then fav[state.pick] = nil else fav[state.pick] = true end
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
	card.stepper = Shop.Stepper(card, { height = 24, max = "Max", onChange = function(n)
		state.count = n
		ns.Purchase.Drop()
		ns.Window.Stale()
	end })
	card.stepper:SetPoint("BOTTOMLEFT", 0, 0)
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

	-- The gamepad's keys on the page: X saves the item picked to your list (or takes it off), Y finds where to farm
	-- it; on the dock, LB and RB buy one fewer or one more.
	local function Picked() return state.pick ~= nil and card:IsVisible() end
	UI.PadAction(page, "A", { text = function(at)
		if at == card.buy then return at.text:GetText() end
		if at and at.id and at:GetParent() == scroll.content then return "Choose" end
		if at and at:GetParent() and at:GetParent().rung then return "Buy" end
		return ACTION_LABEL_SELECT
	end })
	UI.PadAction(page, "X", { text = function()
		if not Picked() then return nil end
		return Favorites()[state.pick] and "Unsave" or "Save"
	end, run = function() if Picked() then card.star:Click() end end })
	UI.PadAction(page, "Y", { text = function() return Picked() and card.farm:IsVisible() and "Farm" or nil end,
		run = function() if Picked() and card.farm:IsVisible() then card.farm:Click() end end })
	local function Count(key)
		return {
			text = function() local b = card.stepper[key] return card.stepper:IsVisible() and not b.off and (key == "less" and "Fewer" or "More") or nil end,
			run = function() local b = card.stepper[key] if card.stepper:IsVisible() and not b.off then b:Click() end end,
		}
	end
	UI.PadAction(card, "LB", Count("less"))
	UI.PadAction(card, "RB", Count("more"))
end

-- Where the gamepad starts: the item picked, else the first in the list, else the search.
local function First()
	local first
	for _, row in ipairs(list.rows) do
		if row:IsVisible() then
			if row.picked then return row end
			first = first or row
		end
	end
	return first or search
end

local function Draw(_, width, height)
	DrawSide(height - 10 - L.filters - 8)
	local rows = Rows()
	if rows[1] then
		local found = false
		for _, r in ipairs(rows) do
			if r.item == state.pick and (not r.key or not state.key or SameKey(r.key, state.key)) then
				found = true
				break
			end
		end
		if not found then Pick(rows[1].item, rows[1].key) end
	end
	if state.pick and state.asked ~= state.pick then Search() end

	local hasCard = state.pick ~= nil
	local midWellW = hasCard and math.max(200, width - 10 - L.side - L.gap - L.gap - L.card - 10)
		or math.max(200, width - 10 - L.side - L.gap - 10)
	midWell:SetWidth(midWellW)

	local found
	if state.savedOnly then
		found = ("%d saved"):format(#rows)
	elseif state.wide then
		found = #rows > 0 and ("nothing in %s: %d found elsewhere, lit at the left"):format(state.cat and state.cat.name or "it", #rows)
			or ("nothing anywhere for \"%s\""):format(state.find)
	elseif ns.Waiting("browse") then
		found = "asking the auction house..."
	else
		local partial = state.browsing and C_AuctionHouse.HasFullBrowseResults and not C_AuctionHouse.HasFullBrowseResults()
		found = ("%d%s found"):format(#rows, partial and "+" or "")
	end
	local title = state.savedOnly and "Saved" or (state.browsing and "Items" or "Deals now")
	local sub = (state.savedOnly or state.browsing) and found
		or (#rows > 0 and "under the market on your last scan" or "scan the auction house to find them")
	head:Say(title, sub)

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

	emptyText:SetShown(#rows == 0)
	if #rows == 0 then
		if state.savedOnly then
			emptyText:SetText("Star any item's card to keep it on your Saved list.")
		elseif state.upgradesOnly then
			emptyText:SetText("No gear upgrades in these results.")
		elseif state.browsing then
			emptyText:SetText(ns.Waiting("browse") and "Asking the auction house..." or "Nothing matched your search.")
		else
			emptyText:SetText("Press Scan Prices below to find deals under market.")
		end
	end

	local midInnerW = midWellW - L.pad * 2
	local midViewH = height - 10 - L.pad - 28
	scroll.content:SetWidth(midInnerW - ((#rows * L.row) > (midViewH + 1) and 7 or 0))
	list:Lay(#rows, function(row, i)
		local r = rows[i]
		local priced = ns.Book.ItemStamp(r.item)
		if row.shows == r and row.known and row.drawn == drawn and row.id == r.item and SameKey(row.key, r.key)
			and row.unit == r.unit and row.quantity == r.quantity and row.priced == priced then
			local picked = state.pick == r.item and (not r.key or SameKey(state.key, r.key))
			if row.picked ~= picked then row:Pick(picked) end
			return
		end
		row.shows, row.drawn, row.unit, row.quantity, row.priced = r, drawn, r.unit, r.quantity, priced
		row:Item(r.item, nil, r.key)
		local price = ns.Book.Price(r.item)
		local word, color = P.Versus(r.unit, price and price.market)
		local verdict, mark, gear = P.Gear(r.item, r.key)
		if mark and gear and gear.Words then
			local gain = gear:Words(verdict)
			local tag = verdict.kind == "later" and ("Lvl %d  ·  %s"):format(verdict.later or 0, gain) or gain
			row:Say(tag ~= "" and tag or ("%s listed"):format(BreakUpLargeNumbers(r.quantity or 0)),
				verdict.kind == "upgrade" and C.good or C.alert)
		else
			row:Say((r.quantity and r.quantity > 0) and ("%s listed"):format(BreakUpLargeNumbers(r.quantity)) or "saved item", C.dim)
		end
		row:Price(r.unit, word, color)
		local tr = (ns.Book.Trend and ns.Book.Trend(r.item, r.unit)) or ns.Book.History(r.item)
		row:Trend(tr, tr and #tr >= 2 and (tr[#tr] < tr[1] and C.good or tr[#tr] > tr[1] and C.bad or C.hot) or C.hot)
		row:Pick(state.pick == r.item and (not r.key or SameKey(state.key, r.key)))
	end, height - 10 - L.pad - 28)
	scroll:Update()
	DrawCard(L.card - L.cardPad * 2, height - 10 - L.cardPad * 2)
end

ns.AddPage({ key = "buy", label = "Buy", order = 1, Build = Build, Draw = Draw, First = First })
-- (Exposed for inspection.)
ns.BuyPage = { state = state, Parts = function() return list, card, search, filters, sortBtn, gearChip, savedChip end,
	Browse = function() Browse() end, Pick = function(item, key) Pick(item, key) end }

-- What the auction house says.
local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED",
	"ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
	"AUCTION_HOUSE_CLOSED", "PLAYER_MONEY", "ITEM_KEY_ITEM_INFO_RECEIVED" }) do
	events:RegisterEvent(event)
end
local whole = false
local ReadWhole = Shy.Shop.Later(Shy.Clocked("auction: buy", function()
	whole = false
	Heard()
end))
events:SetScript("OnEvent", Shy.Clocked("auction: buy", function(_, event, ...)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		whole = true
		ReadWhole()
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		local added = ...
		if whole then return end
		Heard(type(added) == "table" and added or nil)
	elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "COMMODITY_PURCHASE_FAILED" then
		if state.pick then Search() end
		ns.Window.Stale()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		state.asked = nil
	else
		if event == "ITEM_KEY_ITEM_INFO_RECEIVED" then drawn = drawn + 1 end
		ns.Window.Stale()
	end
end))
