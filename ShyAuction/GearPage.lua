-- Upgrades: find gear on the auction house weighed for the talents and leveling build chosen in our UI (Shy.Build and
-- ShyGear). Along the top: what gear is weighed for (a build, your other spec or a role, and damage or survival),
-- reach and fair-price filters, how upgrades are ranked, and Find upgrades
-- (which walks your empty and furthest-behind slots). Down the left: your equipment slots, what you wear in each, and
-- the best gain found there. In the middle: every upgrade found on the auction house, ranked by what it adds to your
-- build. At the right: what it replaces, what each stat is worth to your build, the cheapest listings, and Buy.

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
local state = {
	target = nil,        -- nil: follow active talents / ShyGear focus; else a build id or role
	slot = "all",        -- "all", "weapons", "armor", or a slot key ("head", "main", ...)
	soon = true,         -- include upgrades up to 3 levels ahead
	fair = true,         -- hide listings priced > 2.5x known market value
	sidegrades = false,  -- include "same" items
	budget = "any",
	sort = "upgrade",
	pool = {},           -- tag -> { item, key, unit, quantity } discovered this visit
	rows = {},           -- filtered & ranked entries currently shown
	bestBySlot = {},     -- slotKey -> best score (%) in pool
	countBySlot = {},    -- slotKey -> count of upgrades in pool
	queue = {},          -- slotKeys queued for deep scan
	activeQuery = false, -- true while this page owns the current browse query
	more = 0,            -- extra pages asked on the current query
	pick = nil, key = nil, asked = nil, ladder = {}, rungIndex = 1,
}
local drawn = 0
Shy:On("SHY_THEME", function() drawn = drawn + 1 end)

local function Gear()
	local g = Shy.addons.Gear
	return g and g.Judge and g or nil
end

local function KeyTag(key)
	if not key or not key.itemID or issecretvalue(key.itemID) then return nil end
	local ilvl = (not issecretvalue(key.itemLevel) and key.itemLevel) or 0
	local suffix = (not issecretvalue(key.itemSuffix) and key.itemSuffix) or 0
	return ("%d:%d:%d"):format(key.itemID, ilvl, suffix)
end

local function SameKey(a, b)
	if a == b then return true end
	if not (a and b) then return false end
	return a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0) and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end

-- What gear is weighed for: its name, role word, icon, ShyGear's TargetInfo and Shy.Build's build. Kept until
-- ShyGear's stamp or the target moves: a page draw asks several times.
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
		-- (A role or "spec:N" is no build id: TargetInfo's id is the build it weighs, if any.)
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

-- What the searches were shaped by (TargetInfo's fields that change the slot filters), for the target searched.
-- A respec or new armor training moves it; the pool is then searched again (SHY_GEAR below).
local SHAPE = { "shield", "twin", "dual", "hand", "own", "spec" }
local shape = { target = nil, stamp = nil }

-- (While your stats can't be read, TargetInfo is only the class's guess, without weights: it shapes nothing.)
local function Remember(info, stamp)
	if not (info and info.weights) then return end
	shape.target, shape.stamp = state.target or false, stamp
	for _, field in ipairs(SHAPE) do shape[field] = info[field] end
end

-- Whether what gear is weighed for has another shape than the last search had, for the same target.
local function ShapeMoved(info)
	if not (info and info.weights) or shape.target ~= (state.target or false) then return false end
	for _, field in ipairs(SHAPE) do
		if shape[field] ~= info[field] then return true end
	end
	return false
end

-- Sends a browse query for `slotKey` tailored to the selected talent build.
local function QuerySlot(slotKey)
	local gear = Gear()
	if not (gear and ns.Scan.IsOpen()) then return end
	local _, _, _, info = ActiveBuild()
	Remember(info, gear.Stamp and gear:Stamp() or nil)
	local level = (info and info.level) or (UnitLevel and UnitLevel("player")) or 60
	if issecretvalue(level) or type(level) ~= "number" or level < 1 then level = 60 end
	local maxLevel = math.min(60, level + (state.soon and 3 or 0))
	local classFilters = gear.SlotFilters and gear:SlotFilters(slotKey, state.target) or {}
	local AF = Enum.AuctionHouseFilter
	local filters = {}
	if AF then
		-- When shopping for your active build, UsableOnly lets the server pre-filter to what you can equip (including
		-- up to maxLevel). When shopping ahead for an off-spec or level 40 armor transition, we still pass qualities.
		if not state.target and AF.UsableOnly then filters[#filters + 1] = AF.UsableOnly end
		for _, q in ipairs({ AF.CommonQuality, AF.UncommonQuality, AF.RareQuality, AF.EpicQuality, AF.LegendaryQuality }) do
			if q then filters[#filters + 1] = q end
		end
	end
	state.activeQuery = true
	state.more = 0
	ns.WhenReady("browse", function()
		if ns.Window.Page() ~= "gear" then
			state.activeQuery = false
			return
		end
		ns.Note("GearBrowseQuery", slotKey or "all", #classFilters, maxLevel)
		C_AuctionHouse.SendBrowseQuery({
			searchString = "",
			sorts = ns.SORTS.browse,
			minLevel = math.max(1, level - 18),
			maxLevel = maxLevel,
			filters = filters,
			itemClassFilters = classFilters,
		})
		ns.Window.Stale()
	end)
end

local function NextQueued()
	if #state.queue == 0 then return false end
	local nxt = table.remove(state.queue, 1)
	QuerySlot(nxt)
	return true
end

-- Deep-scans your character's empty and furthest-behind equipment slots one after another, then broadens to all gear.
local function ScanWeakest()
	local gear = Gear()
	if not (gear and ns.Scan.IsOpen()) then return end
	wipe(state.queue)
	if state.slot ~= "all" then
		QuerySlot(state.slot)
		return
	end
	local summary = gear.SlotSummary and gear:SlotSummary(state.target) or {}
	local ranked = {}
	for _, s in ipairs(summary) do ranked[#ranked + 1] = s end
	table.sort(ranked, function(a, b)
		if a.empty ~= b.empty then return a.empty end
		if (a.lag or 0) ~= (b.lag or 0) then return (a.lag or 0) > (b.lag or 0) end
		return a.slot < b.slot
	end)
	for i = 1, math.min(4, #ranked) do
		state.queue[#state.queue + 1] = ranked[i].key
	end
	state.queue[#state.queue + 1] = "all"
	NextQueued()
end

local function AbsorbResults(results)
	for _, r in ipairs(results or {}) do
		local key = r.itemKey
		local tag = KeyTag(key)
		if tag and r.minPrice and not issecretvalue(r.minPrice) and r.minPrice > 0 then
			local entry = state.pool[tag]
			if not entry then
				entry = { item = key.itemID, key = key }
				state.pool[tag] = entry
			elseif entry.fromBook then
				-- (Listed now: weighed as any listing.)
				entry.fromBook, entry.judged = nil, nil
			end
			entry.unit, entry.quantity = r.minPrice, r.totalQuantity or 1
		end
	end
end

-- Whether an item has random stats ("of the Bear"): its bare tooltip says so. nil while the game has no tooltip yet.
local function RandomBase(item)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID and ITEM_RANDOM_ENCHANT) then return false end
	local data = C_TooltipInfo.GetItemByID(item)
	if not (data and data.lines) then return nil end
	for _, line in ipairs(data.lines) do
		local text = line.leftText
		if type(text) == "string" and not issecretvalue(text) and text:find(ITEM_RANDOM_ENCHANT, 1, true) then return true end
	end
	return false
end

-- Also fold in any equippable items already known in the market's price book when the pool hasn't seen them yet.
-- Random-suffix items among them are left unweighed as they are judged (RandomBase).
local function SeedFromBook()
	local market = ns.Book.Market and ns.Book.Market()
	if not (market and market.items) then return end
	local count = 0
	for item, rec in pairs(market.items) do
		if rec.u and (rec.q or 0) > 0 and (not C_Item.IsEquippableItem or C_Item.IsEquippableItem(item)) then
			local key = C_AuctionHouse.MakeItemKey(item)
			local tag = KeyTag(key)
			if tag and not state.pool[tag] then
				state.pool[tag] = { item = item, key = key, unit = rec.u, quantity = rec.q, fromBook = true }
			end
			count = count + 1
			if count >= 400 then break end
		end
	end
end

local function SearchPick()
	if not (state.pick and state.key and ns.Scan.IsOpen()) then return end
	state.asked = state.key
	ns.Search(state.key)
end

local function Pick(item, key)
	state.pick, state.key, state.ladder, state.rungIndex = item, key or (item and C_AuctionHouse.MakeItemKey(item)), {}, 1
	ns.lastPick = item
	SearchPick()
	ns.Window.Stale()
end

local function IsOverpriced(item, unit)
	if not (state.fair and unit and unit > 0) then return false end
	local price = ns.Book.Price(item)
	local market = price and price.market
	return market and market >= 500 and unit > market * 2.5 or false
end

-- A pool entry's verdict, kept on it: judged again when ShyGear's stamp or the build weighed for moves, and (one with
-- no verdict yet, its item still loading) at each SHY_GEAR. Judging hundreds of items is long work: it is done in
-- turns (Shy.Turns), and the page drawn again once all of it is.
local judge = { told = 0, deferred = false, rank = Shy.Turns.RANK.first }
Shy:On("SHY_GEAR", function()
	judge.told = judge.told + 1
	-- A respec, a shield or dual wield learned, heavier armor trained: the slot filters differ, so search again.
	-- Only read when ShyGear's stamp moved since the last search.
	local gear = Gear()
	if not (gear and gear.Stamp and shape.stamp and ns.Scan.IsOpen() and ns.Window.Page() == "gear") then return end
	local stamp = gear:Stamp()
	if stamp == shape.stamp or state.activeQuery then return end
	local _, _, _, info = ActiveBuild()
	if not ShapeMoved(info) then
		shape.stamp = stamp
		return
	end
	if state.slot ~= "all" then QuerySlot(state.slot) else ScanWeakest() end
end)

local function GearStamp(gear)
	return gear.Stamp and gear:Stamp() or judge.told
end

local function Judged(entry, stamp, target)
	return entry.judged == stamp and entry.judgedFor == target and (entry.got or entry.judgedTold == judge.told)
end

local function Wanted(entry, cap)
	return (not cap or (entry.unit and entry.unit <= cap)) and not IsOverpriced(entry.item, entry.unit)
end

-- Judges what isn't judged yet while the turn has time (one at least), then asks to go on next frame.
local JudgeRest
JudgeRest = Shy.Clocked("auction: gear weighed", function()
	local gear = Gear()
	if not gear then
		judge.deferred = false
		return
	end
	local stamp, target, cap = GearStamp(gear), state.target or false, BudgetCap()
	local any = false
	for _, entry in pairs(state.pool) do
		if Wanted(entry, cap) and not Judged(entry, stamp, target) then
			if any and not Shy.Turns.Room() then
				judge.deferred = true
				Shy.Turns.Do(JudgeRest, judge, judge.rank)
				return
			end
			-- (The book keeps no roll: a random-suffix item read from its bare key has none of its stats.)
			if entry.fromBook and entry.random == nil then entry.random = RandomBase(entry.item) end
			local v, mark
			if not entry.fromBook or entry.random == false then v, mark = P.Gear(entry.item, entry.key, state.target) end
			entry.got, entry.gotMark = v or false, mark
			entry.judged, entry.judgedFor, entry.judgedTold = stamp, target, judge.told
			any = true
		end
	end
	if judge.deferred then
		judge.deferred = false
		ns.Window.Stale()
	end
end)

-- Evaluates everything in `state.pool` against the selected talent build and filters to `state.rows`. What isn't
-- judged yet for this build is left out until it is (state.judging while any is).
local function Evaluate()
	wipe(state.rows)
	wipe(state.bestBySlot)
	wipe(state.countBySlot)
	state.judging = false
	local gear = Gear()
	if not gear then return state.rows end
	if not next(state.pool) then SeedFromBook() end
	local cap = BudgetCap()
	local stamp, target = GearStamp(gear), state.target or false
	for _, entry in pairs(state.pool) do
		if Wanted(entry, cap) and not Judged(entry, stamp, target) then
			if Shy.Turns.Do(JudgeRest, judge, judge.rank) then judge.deferred = true end
			break
		end
	end
	for _, entry in pairs(state.pool) do
		if Wanted(entry, cap) then
			if not Judged(entry, stamp, target) then state.judging = true end
			-- (A verdict from an older stamp stands until its turn: the list holds still meanwhile.)
			local v, mark
			if entry.judgedFor == target then v, mark = entry.got or nil, entry.gotMark end
			if v and v.slot then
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
	end
	local sort = state.sort
	table.sort(state.rows, function(a, b)
		if (a.verdict.kind == "upgrade") ~= (b.verdict.kind == "upgrade") then
			return a.verdict.kind == "upgrade"
		end
		if sort == "price" then
			if (a.unit or 0) ~= (b.unit or 0) then return (a.unit or 0) < (b.unit or 0) end
		elseif sort == "value" then
			local va = (a.score or 0) / math.max(100, a.unit or 100)
			local vb = (b.score or 0) / math.max(100, b.unit or 100)
			if math.abs(va - vb) > 1e-6 then return va > vb end
		elseif sort == "deal" then
			local pa, pb = ns.Book.Price(a.item), ns.Book.Price(b.item)
			local ma, mb = pa and pa.market or 0, pb and pb.market or 0
			local oa = ma > 0 and (1 - (a.unit or ma) / ma) or -99
			local ob = mb > 0 and (1 - (b.unit or mb) / mb) or -99
			if math.abs(oa - ob) > 1e-4 then return oa > ob end
		end
		if math.abs((a.score or 0) - (b.score or 0)) > 1e-4 then
			return (a.score or 0) > (b.score or 0)
		end
		return (a.unit or 0) < (b.unit or 0)
	end)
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
	if GetMoney and GetMoney() < rung.buyout then return end
	ns.Note("PlaceBid", rung.auction, rung.buyout)
	C_AuctionHouse.PlaceBid(rung.auction, rung.buyout)
	ns.Window.Stale()
end

---------------------------------------------------------------------------
-- Core UI Kit Dropdown Menus
---------------------------------------------------------------------------

-- ShyGear's own setting: changed through the Settings list, which re-weighs every verdict.
local function SetLean(key)
	if Shy.Settings and Shy.Settings.Change then Shy.Settings.Change("Gear", "lean", key) end
	ns.Window.Stale()
end

local LEANS = {
	{ value = "damage", text = "Favor damage" },
	{ value = "balanced", text = "Balanced" },
	{ value = "tough", text = "Favor survival" },
}

-- Weighs gear for `target` (nil: what gear is weighed for now) and searches again.
local function SetTarget(target)
	state.target = target
	drawn = drawn + 1
	if ns.Scan.IsOpen() then QuerySlot(state.slot) end
	ns.Window.Stale()
end

local function OwnWords(n)
	return n == 1 and "1 weight of yours" or ("%d weights of yours"):format(n)
end

-- One row of the picker. `now`: the row stands for what gear is weighed for now, so picking it follows your talents.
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

	-- What ShyGear can weigh: your builds (your other talent group's as "spec:N", which follows a respec), then roles.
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
			if ns.Scan.IsOpen() then QuerySlot(state.slot) end
			ns.Window.Stale()
		end)
	soon:SetTooltip("Includes upgrades you can equip within 3 levels.")

	local fair = root:CreateCheckbox("Hide overpriced listings",
		function() return state.fair end,
		function()
			state.fair = not state.fair
			ns.Window.Stale()
		end)
	fair:SetTooltip("Hides listings priced more than 2.5× above their usual market price.")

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

---------------------------------------------------------------------------
-- Left Paperdoll Slot Rail, Middle List & Right Trade Card
---------------------------------------------------------------------------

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
	r:SetScript("OnEnter", function(self)
		self.hot:Show()
		if self.wornLink then
			local tip = UI.GameTipAt(self, self.icon)
			if tip then
				tip:SetHyperlink(self.wornLink)
				GameTooltip:Show()
			end
		elseif UI.Tip and (P.Truncated(self.name) or P.Truncated(self.sub)) then
			UI.Tip(self, self.name:GetText(), self.sub:GetText(), { side = "RIGHT" })
		end
	end)
	r:SetScript("OnLeave", function(self)
		self.hot:Hide()
		if UI.TipHide then UI.TipHide(self) end
		GameTooltip:Hide()
	end)
	r:SetScript("OnClick", function(self)
		if not self.slotKey then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		state.slot = self.slotKey
		wipe(state.queue)
		if ns.Scan.IsOpen() then QuerySlot(self.slotKey) end
		ns.Window.Stale()
	end)
	slotRows[i] = r
	return r
end

local function DrawSlots(viewH)
	local gear = Gear()
	local summary = gear and gear.SlotSummary and gear:SlotSummary(state.target) or {}
	local totalSlotsWithUpgrades = 0
	for _ in pairs(state.countBySlot) do totalSlotsWithUpgrades = totalSlotsWithUpgrades + 1 end

	local y = 0
	-- First row: All slots overview.
	local all = SlotRow(1)
	all.slotKey, all.wornLink = "all", nil
	all:ClearAllPoints()
	all:SetPoint("TOPLEFT", 0, -y)
	all:SetPoint("RIGHT")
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
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("RIGHT")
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
		if best and best > 0 then
			r.badge:SetText((best >= 10 and "+%.0f%%" or "+%.1f%%"):format(best))
			UI.Ink(r.badge, C.good)
		else
			r.badge:SetText("")
		end
		if s.empty then
			r.sub:SetText("Empty slot")
			UI.Ink(r.sub, C.alert)
		elseif s.worn then
			local lagNote = (s.lag or 0) >= 9 and ("ilvl %d · behind"):format(s.ilvl or 0)
				or (s.ilvl and s.ilvl > 0 and ("ilvl %d · %s"):format(s.ilvl, s.worn.name or "") or (s.worn.name or ""))
			-- Something was searched and nothing beats what's worn: say so, so a quiet slot reads as done.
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

	-- Each listing is judged by its own link: a random-suffix group holds rolls with different stats, and the card
	-- speaks for the listing you picked.
	state.ladder = Ladder()
	local varies = P.JudgeRungs(state.ladder, state.target)
	local chosen, chosenIdx = PickedRung()
	local verdict, mark = P.Gear(item, state.key, state.target)
	if chosen and chosen.verdict then
		verdict = chosen.verdict
		mark = gear.MarkFor and gear:MarkFor(verdict) or mark
	end
	card.pickLink = chosen and chosen.link or nil
	card.pin:Set(mark)

	local price = ns.Book.Price(item)
	local market = price and price.market
	card.market:SetText(market and ("Market %s"):format(UI.Money(market, true, 11, card.market)) or "No market history yet")

	-- What it replaces.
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

	-- Cross-addon links above the purchase dock: Farm (ShyFarm) or Dungeon drop (ShyMaps).
	local farm = Shy.addons.Farm
	local canFarm = farm ~= nil and farm.Farmable ~= nil and farm:Farmable(item)
	local maps = Shy.addons.Maps
	local drops = not canFarm and maps and maps.Drops and maps:Drops(item) or nil
	local hasAlt = false
	if canFarm then
		card.alt:SetLabel("Where to farm it")
		card.alt.act = function() ns.FarmPage.For(item) end
		hasAlt = true
	elseif drops and drops[1] and maps.Dungeon then
		card.alt:SetLabel("View in Dungeon Guide")
		card.alt.act = function() maps:Dungeon(drops[1].map, drops[1].boss) end
		hasAlt = true
	end
	card.alt:SetShown(hasAlt)

	-- Stat breakdown for the selected talent build.
	local buildName = ActiveBuild()
	local score = verdict and (verdict.score or 0) or 0
	local scoreText = score ~= 0 and ((math.abs(score) >= 10 and "%+.0f%%" or "%+.1f%%"):format(score)) or ""
	card.kick1:Say("For " .. (buildName or "your build"), scoreText, score > 0 and C.good or C.dim)

	local parts = verdict and gear.Parts and gear:Parts(verdict) or {}
	local maxTrades = cardH < 340 and 3 or L.trades
	local topWorth = 0.5
	for i = 1, math.min(#parts, maxTrades) do
		topWorth = math.max(topWorth, math.abs(parts[i].worth or 0))
	end
	local y = 74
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
			-- One rule: to a tenth, a whole number without its ".0".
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

	-- Cheapest live listings & selectable rungs.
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
				-- Rolls differ: say what this one does for you instead of its price against the market.
				local rv = rung.verdict
				tag = rung.words ~= "" and rung.words or (rv and "no use to you" or "")
				ink = rv and (rv.kind == "upgrade" or rv.kind == "later") and C.good or C.dim
			end
			r.count:SetText(rung.quantity .. " ×" .. (tag ~= "" and ("  " .. tag) or ""))
			UI.Ink(r.count, ink)
			r.money:SetText(UI.Money(rung.unit, true, 11, r.money))
		end
	end

	-- Interactive dated price history chart in the space between listings and the Buy dock.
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

	-- Bottom purchase dock: deal / bag ownership note + unmistakable primary Buy button.
	card.dockRule:ClearAllPoints()
	card.dockRule:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 0, 22)
	card.dockRule:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 22)

	local owned = P.Owned(item)
	local dealText, dealColor = "", C.dim
	if chosen and market and market > 0 then
		dealText, dealColor = P.Versus(chosen.unit, market)
	end
	card.dealWord:SetText(dealText ~= "" and dealText or (open and (#state.ladder > 0 and "Selected listing" or "Waiting for price...") or "Browse mode"))
	UI.Ink(card.dealWord, dealColor)
	card.ownedWord:SetText(owned or "")

	if not open then
		card.buy:SetLabel("Visit an auctioneer to buy")
		card.buy:SetPrimary(false)
		card.buy:SetUsable(false, "Open the auction house at an auctioneer to buy.")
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
		card.buy:SetLabel("Buy  ·  " .. UI.Money(chosen.buyout, true, 12))
		card.buy:SetPrimary(afford)
		card.buy:SetUsable(afford, not afford and "Not enough gold." or nil)
	end
end

---------------------------------------------------------------------------
-- Incremental Steps Builder (<= 3 ms a turn)
---------------------------------------------------------------------------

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

		bar.filter = UI.MenuButton(bar, {
			plate = true, height = 24, inset = 9,
			font = UI.NameFont(UI.TYPE.note),
			tip = "Level reach, fair-price filter, and budget",
			write = WriteFilterMenu,
		})
		bar.filter:SetPoint("LEFT", bar.build, "RIGHT", 6, 0)

		bar.sort = UI.MenuButton(bar, {
			plate = true, height = 24, inset = 9,
			font = UI.NameFont(UI.TYPE.note),
			tip = "How upgrades are ranked",
			write = WriteSortMenu,
		})
		bar.sort:SetPoint("LEFT", bar.filter, "RIGHT", 6, 0)
	end

	bar.scan = UI.Button(bar, "Find upgrades", 116, function()
		ScanWeakest()
		ns.Window.Stale()
	end)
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
	list = P.List(scroll, { height = L.row, click = function(row) Pick(row.id, row.key) end })

	emptyText = Shop.Text(mid, UI.TextFont(UI.TYPE.body), C.dim)
	emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 14)
	emptyText:Hide()
	emptyBtn = UI.Button(mid, "Find upgrades", 140, function()
		ScanWeakest()
		ns.Window.Stale()
	end)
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
	card.tipZone:SetPoint("TOPLEFT")
	card.tipZone:SetPoint("TOPRIGHT")
	card.tipZone:SetHeight(42)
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
	card.replaceWord = Shop.Text(card.replaceBtn, UI.TextFont(UI.TYPE.small), C.dim)
	card.replaceWord:SetPoint("LEFT")
	card.replaceWord:SetPoint("RIGHT")
	card.replaceWord:SetWordWrap(false)
	card.replaceBtn:SetScript("OnEnter", function(self)
		if card.wornLink then
			local tip = UI.GameTipAt(self, card.icon)
			if tip then
				tip:SetHyperlink(card.wornLink)
				GameTooltip:Show()
			end
		elseif UI.Tip and P.Truncated(card.replaceWord) then
			UI.Tip(self, card.replaceWord:GetText(), nil, { side = "LEFT" })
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
				UI.Tip(self, self.stat:GetText(), self.gain:GetText(), { side = "LEFT" })
			end
		end)
		tr:SetScript("OnLeave", function(self)
			if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
		end)
		card.trades[i] = tr
	end
	card.noTrades = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.noTrades:Hide()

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
				-- This listing's own roll, stats and all.
				local tip = UI.GameTipAt(self, self)
				if tip then P.ShowItemTip(tip, state.pick, state.key, link) end
			elseif UI.Tip and P.Truncated(self.count) then
				UI.Tip(self, self.count:GetText(), self.money:GetText(), { side = "LEFT" })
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

	card.kick3 = Shop.Kicker(card)
	card.kick3:Hide()
	card.chart = P.PriceChart(card)
	card.chart:Hide()

	-- Bottom Purchase Dock: clear primary Buy button + deal & bag status + optional farm/dungeon link above.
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

	card.alt = UI.Button(card, "Where to farm it", 150, function(self)
		if self.act then self.act() end
	end)
	card.alt:SetHeight(22)
	card.alt:SetPoint("BOTTOMLEFT", card.buy, "TOPLEFT", 0, 27)
	card.alt:SetPoint("BOTTOMRIGHT", card.buy, "TOPRIGHT", 0, 27)
	cardWell:Hide()

	page:SetScript("OnShow", function()
		if ns.Scan.IsOpen() and not next(state.pool) and not state.activeQuery then
			ScanWeakest()
		end
	end)
end

local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

local function Draw(_, width, height)
	local bodyH = height - L.top - 6
	-- Evaluate hands back the shared state.rows, which a nested redraw wipes and refills
	-- while this one is still laying out. Work from a copy so the row callback never sees holes.
	local rows = {}
	for i, entry in ipairs(Evaluate()) do rows[i] = entry end

	-- Top dropdown labels.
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
	bar.scan:SetLabel(working and "Finding..." or (state.slot == "all" and "Find upgrades" or "Refresh slot"))
	bar.scan:SetUsable(ns.Scan.IsOpen() and not working, "Open the auction house to search live listings.")
	bar.scan:SetPrimary(not next(state.pool) and ns.Scan.IsOpen())

	DrawSlots(bodyH - L.pad - 28)

	if rows[1] then
		local found = false
		for _, r in ipairs(rows) do
			if r.item == state.pick and SameKey(r.key, state.key) then
				found = true
				break
			end
		end
		if not found then Pick(rows[1].item, rows[1].key) end
	else
		state.pick, state.key = nil, nil
	end
	if state.pick and not SameKey(state.asked, state.key) then SearchPick() end

	local hasCard = state.pick ~= nil
	local midWellW = hasCard and math.max(200, width - 10 - L.side - L.gap - L.gap - L.card - 10)
		or math.max(200, width - 10 - L.side - L.gap - 10)
	midWell:SetWidth(midWellW)

	local slotTitle = "Upgrades"
	if state.slot ~= "all" then
		for _, r in ipairs(slotRows) do
			if r:IsShown() and r.slotKey == state.slot then
				slotTitle = (r.name:GetText() or "Slot") .. " upgrades"
				break
			end
		end
	end
	local status = working and "checking the auction house..."
		or (#rows > 0 and ("%d for %s"):format(#rows, buildName) or ("none found yet for %s"):format(buildName))
	-- (Weighed with stat weights you set.)
	if not working and info and (info.weights or 0) > 0 then status = status .. "  \194\183  your weights" end
	head:Say(slotTitle, status)

	emptyText:SetShown(#rows == 0)
	emptyBtn:SetShown(#rows == 0 and ns.Scan.IsOpen() and not working)
	if #rows == 0 then
		if working then
			emptyText:SetText("Searching the auction house for " .. buildName .. " upgrades...")
		elseif not ns.Scan.IsOpen() then
			emptyText:SetText("Visit an auctioneer to search live gear upgrades for " .. buildName .. ".")
		elseif state.budget ~= "any" then
			emptyText:SetText("No upgrades under that price cap. Try raising your budget or scanning another slot.")
		elseif state.slot ~= "all" and next(state.pool) then
			local wornName
			for _, sr in ipairs(slotRows) do
				if sr:IsShown() and sr.slotKey == state.slot then wornName = sr.name:GetText() break end
			end
			emptyText:SetText(("Your %s is the best we found for %s. Nothing listed beats it right now.\nOther slots on the left may still have upgrades.")
				:format(wornName or "gear", buildName))
		else
			emptyText:SetText("No upgrades found in this view yet. Click a slot on the left or click Find upgrades.")
		end
	end

	local midInnerW = midWellW - L.pad * 2
	local midViewH = bodyH - L.pad - 28
	scroll.content:SetWidth(midInnerW - ((#rows * L.row) > (midViewH + 1) and 7 or 0))
	list:Lay(#rows, function(row, i)
		local r = rows[i]
		if not r then
			row:Hide()
			return
		end
		local v = r.verdict
		row.gearTarget = state.target
		row:Item(r.item, nil, r.key)
		row:Mark(r.mark)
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
		if v and v.kind == "later" then
			row:Say(("%sLvl %d  ·  %s"):format(where, v.later or 0, gain), C.alert)
		else
			row:Say(where .. (gain ~= "" and gain or "Upgrade"), v and v.kind == "upgrade" and C.good or C.dim)
		end
		local price = ns.Book.Price(r.item)
		local word, color = P.Versus(r.unit, price and price.market)
		if word == "" and r.fromBook then word, color = "last scan", C.dim end
		row:Price(r.unit, word, color)
		local tr = (ns.Book.Trend and ns.Book.Trend(r.item, r.unit)) or ns.Book.History(r.item)
		row:Trend(tr, tr and #tr >= 2 and (tr[#tr] < tr[1] and C.good or tr[#tr] > tr[1] and C.bad or C.hot) or C.hot)
		row:Pick(state.pick == r.item and SameKey(state.key, r.key))
	end, bodyH - L.pad - 28)
	scroll:Update()
	DrawCard(L.card - L.cardPad * 2, bodyH - L.cardPad * 2)
end

local function Count()
	local n = 0
	for _ in pairs(state.countBySlot) do n = n + 1 end
	return n, false
end

ns.AddPage({
	key = "gear", label = "Upgrades", order = 1.5,
	shown = function() return Shy.addons.Gear ~= nil end,
	Steps = Steps, Build = Build, Draw = Draw, Count = Count,
})

-- target: a build id, a role or "spec:N"; none weighs for what gear is weighed for now (your active talents).
local function Open(slotOrID, target)
	if slotOrID then
		state.slot = type(slotOrID) == "number" and (SLOT_KEY_BY_ID[slotOrID] or "all") or slotOrID
	end
	state.target = target ~= "" and target or nil
	local ok = ns.Window.Open("gear")
	if ok and ns.Scan.IsOpen() then
		if state.slot ~= "all" then QuerySlot(state.slot) else ScanWeakest() end
	end
	ns.Window.Stale()
	return ok
end

ns.GearPage = {
	state = state, Open = Open, Scan = ScanWeakest, QuerySlot = QuerySlot,
	Parts = function() return bar, slotRows, list, card, emptyText end,
}

-- Auction house events while Upgrades owns a browse or item search.
local events = CreateFrame("Frame")
for _, event in ipairs({
	"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
	"ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
	"AUCTION_HOUSE_CLOSED", "PLAYER_EQUIPMENT_CHANGED", "ITEM_KEY_ITEM_INFO_RECEIVED",
}) do
	pcall(events.RegisterEvent, events, event)
end

local function OnBrowse(added)
	if not state.activeQuery or ns.Window.Page() ~= "gear" then return end
	AbsorbResults(added or C_AuctionHouse.GetBrowseResults() or {})
	if C_AuctionHouse.HasFullBrowseResults and not C_AuctionHouse.HasFullBrowseResults() and state.more < 2 and C_AuctionHouse.RequestMoreBrowseResults then
		state.more = state.more + 1
		ns.WhenReady("gear-more", function()
			if state.activeQuery and ns.Window.Page() == "gear" and not C_AuctionHouse.HasFullBrowseResults() then
				C_AuctionHouse.RequestMoreBrowseResults()
			end
		end)
	elseif not NextQueued() then
		state.activeQuery = false
	end
	ns.Window.Stale()
	ns.Window.Restale()
end

events:SetScript("OnEvent", Shy.Clocked("auction: gear", function(_, event, arg)
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		OnBrowse(nil)
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		OnBrowse(type(arg) == "table" and arg or nil)
	elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
		if state.pick and state.key then SearchPick() end
		ns.Window.Stale()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		state.activeQuery = false
		state.asked = nil
		wipe(state.queue)
		wipe(state.pool)
	else
		drawn = drawn + 1
		if ns.Window.Page() == "gear" then ns.Window.Stale() end
	end
end))
