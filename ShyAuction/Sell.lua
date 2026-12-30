-- Sell page: what's in your bags that the auction house takes, as a queue that holds still for the visit, and a card
-- that prices and posts the picked item. ns.SellItem(location) opens it with a bag item picked.
-- The queue goes from the best profit to the least. What you'd rather keep (Keep.lua, upgrades, and what a vendor pays more
-- for) is dimmed at the bottom, and only picked by a click.
-- Every item's listings are read in the background from the moment the auction house opens, so a pick is priced and Post is
-- ready at once. The auction house takes about 0.7 seconds per message, so nothing is asked right after a press.
-- The price undercuts the cheapest listing, kept between your floor and twice the market. A typed price or a clicked
-- listing wins.
-- This auction house never answers a single item under a silver, and then answers nothing until you log in again.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme
local Shop = Shy.Shop
local P = ns.Parts

-- `ceiling` is the highest price you post at, in multiples of the market.
local L = { list = 300, row = 34, rung = 20, rungs = 12, field = 70, price = 110, count = 150, rail = 6, gap = 2,
	segs = 24, digits = 18, skip = 72, skipKey = 108, keyShift = 14, ceiling = 2, line = 14, swatch = 9 }
-- Card line offsets from its top.
local Y = { facts = -48, values = -61, rail = -84, each = -104, reason = -130, many = -148, strip = -174, ["for"] = -200,
	sums = -228, post = -260, why = -292, kick = -320, rungs = -340 }
local DURATION = { 1, 2, 3 }                      -- the game's three: 2, 8 and 24 hours here (AUCTION_DURATION_*)
local function Length() return DURATION[T.db.duration] and T.db.duration or 3 end
local WAIT = 10                                   -- seconds a post waits for the auction house's answer
local LATE = 3                                    -- seconds after WAIT that a posted stack can still leave your bags
-- Reading the listings in the background. LOOK: seconds between checks. QUIET: seconds without a request after a press, so the
-- next press finds the auction house ready. SETTLE: seconds to wait for an answer. An item nobody sells may get none.
-- FRESH: seconds until the picked item's listings are read again.
local READ = { LOOK = 0.2, QUIET = 2, SETTLE = 5, FRESH = 300 }
local LEAST = 100                                 -- the least a single item's buyout may be here (a silver)
local KEY = { key = "SPACE", button = "ShyAuctionPostKey", word = "Space" }
local WORDS = { dropped = "That didn't go up. Press Post again.", reading = "Item still loading. Press Post again.",
	posting = "Posting\226\128\166", anyway = "Post anyway",
	unanswered = "No answer. Log out and back in to keep posting.",
	least = "Too cheap. Price it at 1 silver or more.",
	poor = "Not enough gold for the deposit.", moving = "Put down the stack first.", vendor = "A vendor pays more: %s.",
	upgrade = "Upgrade for you: %s. Space skips.",
	otherSpec = "Upgrade for your %s spec. Space skips.",
	keep = "Worth keeping: %s. Space skips.",
	checking = "Checking prices\226\128\166",
	book = "Your last known price. Updating\226\128\166",
	undercut = "1 copper under the cheapest.", under = "Just under the cheapest.", by = "%d%% under the cheapest.",
	floor = "Others are %d%% under market. Posting at market.",
	high = "Others ask too much. Posting at twice market.",
	nobody = "Nobody's selling. Posting at market.",
	alone = "Only yours are up. Matching your price.",
	none = "No price yet. Type one.",
	typed = "Your price.",
	skipped = { vendor = "vendor pays more", upgrade = "upgrade for you", other = "upgrade for your other spec", none = "no price yet", least = "under 1 silver", you = "skipped" } }
local STATUS = Enum.ItemCommodityStatus

local page, listWell, scroll, list, cardWell, card
local pad = { mem = {} }
-- `auto`: the queue picked it, so it may skip it. `count`: how many are left to post, nil for all you have.
-- `run`: { item, done = { n per press }, last = how many you had }. `up`: the last item fully posted, { item, n }.
-- `heard` maps an item to when its listings came, `posted` to how many went up, `skipped` to why.
-- `kept` is the sent post, in case the auction house asks to confirm. `sure` means it asked. `advice`: why to skip.
-- `pressed`: the post was sent while the auction house was busy, so it may be dropped. `viewed`: the page was drawn this
-- visit, so the order can't change any more.
local state = { pick = nil, price = nil, typed = false, count = nil, heard = {}, posted = {}, skipped = {} }
local goods = {}
local plan = {}
-- `drawn` is the size the list was laid out at.
local dirty = { bags = true, list = true }
local drawn = { ver = 0, upgrade = {} }

-- The game may refuse an item for a moment (not loaded, a stack you're moving), so one accepted stays accepted.
local sellable = {}

-- Maps item -> { rank, unit, vendor, keep, judged }. The list's order holds still for the visit, and later items go after.
-- `keep`: why you'd rather keep it. `judged`: that's final, because the game had loaded the item.
-- Cleared when the auction house closes, and before the page's first drawing of a visit.
local held, ranks = {}, 0
local function Forget()
	wipe(held)
	ranks = 0
	dirty.bags = true
end

local function BySize(a, b)
	if a.locked ~= b.locked then return not a.locked end
	if a.count ~= b.count then return a.count > b.count end
	return a.n < b.n
end

local function ByRank(a, b)
	a, b = held[a.item], held[b.item]
	if (a.keep ~= nil) ~= (b.keep ~= nil) then return a.keep == nil end
	return a.rank < b.rank
end

-- Returns why you'd rather keep an item than sell it here, or nil, and whether that's final.
local UpgradeWords
local function Judge(g, h)
	local why, sure = ns.Keep(g.item, g.count, g.location.bagID, g.location.slotIndex)
	if why or not sure or not h.vendor then return why, sure and h.vendor ~= nil end
	local upgrade, other = UpgradeWords(g)
	if upgrade then return WORDS.skipped.upgrade, true end
	if other then return WORDS.skipped.other, true end
	if h.unit and h.unit * (1 - ns.Book.Cut()) <= h.vendor then return WORDS.skipped.vendor, true end
	return nil, true
end

-- Returns one entry per sellable item: { item, count, stacks (biggest first), location, profit (over a vendor, for all of
-- them), unit, vendor, keep }. Items posted this visit that left your bags get { item, gone = true }.
local function Read()
	dirty.bags, dirty.list = false, true
	wipe(goods)
	local by, n = {}, 0
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and not info.isBound and not issecretvalue(info.itemID) then
				local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
				local ok = sellable[info.itemID]
				if not ok and not info.isLocked then
					ok = C_AuctionHouse.IsSellItemValid(location, false)
					sellable[info.itemID] = ok or nil
				end
				if ok then
					local g = by[info.itemID]
					if not g then
						g = { item = info.itemID, count = 0, stacks = {} }
						by[info.itemID] = g
						goods[#goods + 1] = g
					end
					n = n + 1
					local count = info.stackCount or 1
					g.count = g.count + count
					g.stacks[#g.stacks + 1] = { location = location, count = count, n = n, locked = info.isLocked }
				end
			end
		end
	end
	-- Whatever left your bags while a post was out was taken by the auction house, so it counts toward that press.
	local run = state.run
	if run then
		local have = by[run.item] and by[run.item].count or 0
		if have < run.last and #run.done > 0 and run.sent and GetTime() - run.sent < WAIT + LATE then
			local gone = run.last - have
			run.done[#run.done] = run.done[#run.done] + gone
			state.posted[run.item] = (state.posted[run.item] or 0) + gone
			if state.count then state.count = state.count - gone end
			if state.count and state.count <= 0 then state.count = nil end
		end
		run.last = have
	end
	local new = {}
	for _, g in ipairs(goods) do
		table.sort(g.stacks, BySize)
		g.location = g.stacks[1].location
		local h = held[g.item]
		if not h then
			local price = ns.Book.Price(g.item)
			h = { unit = price and price.market }
			held[g.item] = h
			new[#new + 1] = g
		end
		-- An item that isn't loaded yet has no vendor price at first. Once the game has it, it's kept.
		if not h.vendor then
			local _, _, _, _, _, _, _, _, _, _, sell = C_Item.GetItemInfo(g.item)
			if sell then h.vendor = sell else C_Item.RequestLoadItemDataByID(g.item) end
		end
		g.unit, g.vendor = h.unit, h.vendor or 0
		if not h.judged then h.keep, h.judged = Judge(g, h) end
		g.keep = h.keep
		g.profit = ((g.unit or 0) * (1 - ns.Book.Cut()) - g.vendor) * g.count
	end
	table.sort(new, function(a, b)
		if (a.unit ~= nil) ~= (b.unit ~= nil) then return a.unit ~= nil end
		if a.profit ~= b.profit then return a.profit > b.profit end
		return a.item < b.item
	end)
	for _, g in ipairs(new) do
		ranks = ranks + 1
		held[g.item].rank = ranks
	end
	for item in pairs(state.posted) do
		if not by[item] and held[item] and held[item].rank then
			goods[#goods + 1] = { item = item, count = 0, stacks = {}, gone = true, vendor = held[item].vendor or 0, keep = held[item].keep }
		end
	end
	table.sort(goods, ByRank)
end

-- A price the way you'd type it: "1g 17s 5c".
local function Typed(copper)
	if not copper then return "" end
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
	return table.concat(out, " ")
end

-- Returns words when the item is an upgrade for what gear is weighed for now. Returns nil and a build name when it's
-- an upgrade for your other spec.
function UpgradeWords(g)
	local gear = Shy.addons.Gear
	if not (gear and gear.Judge and g) then return nil end
	if C_Item.IsEquippableItem and not C_Item.IsEquippableItem(g.item) then return nil end
	local link = (g.location and C_Item.DoesItemExist(g.location) and C_Item.GetItemLink(g.location))
		or select(2, C_Item.GetItemInfo(g.item))
	if not link then return nil end
	local cached = drawn.upgrade[link]
	if cached ~= nil then
		if cached == false then return nil end
		return cached.words, cached.other
	end
	local ok, verdict = pcall(gear.Judge, gear, link)
	if ok and verdict and verdict.kind == "upgrade" then
		local words = gear.Words and gear:Words(verdict) or ""
		local out = words ~= "" and words or "better than what you wear"
		drawn.upgrade[link] = { words = out }
		return out
	end
	local other = gear.OtherSpec and gear:OtherSpec()
	if not other then
		drawn.upgrade[link] = false
		return nil
	end
	local fine, theirs = pcall(gear.Judge, gear, link, other.target)
	if fine and theirs and theirs.kind == "upgrade" then
		drawn.upgrade[link] = { other = other.name }
		return nil, other.name
	end
	drawn.upgrade[link] = false
	return nil
end

local function Picked()
	for i, g in ipairs(goods) do
		if g.item == state.pick and not g.gone then return g, i end
	end
end

local function Next(from)
	for i = math.max(1, from or 1), #goods do
		local g = goods[i]
		if not g.gone and not g.keep and not state.skipped[g.item] and g.item ~= state.pick then return g end
	end
end

-- Returns the cheapest few listings ({ quantity, unit, mine }), the number of listings and the number of items.
-- Cached when the answer comes, so a redraw reads nothing and another item's answer leaves the card alone.
local seen = {}
local function Live(item)
	local out, total = {}, 0
	local n = C_AuctionHouse.GetNumCommoditySearchResults(item) or 0
	if n > 0 then
		for i = 1, n do
			local r = C_AuctionHouse.GetCommoditySearchResultInfo(item, i)
			if r and not issecretvalue(r.unitPrice) and not issecretvalue(r.quantity) then
				total = total + (r.quantity or 0)
				if #out < L.rungs then out[#out + 1] = { quantity = r.quantity, unit = r.unitPrice, mine = (r.numOwnerItems or 0) > 0 } end
			end
		end
		return out, n, total
	end
	-- An item listing's buyout is the price each, however many it holds.
	local key = C_AuctionHouse.MakeItemKey(item)
	n = C_AuctionHouse.GetNumItemSearchResults(key) or 0
	for i = 1, n do
		local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
		if r and r.buyoutAmount and not issecretvalue(r.buyoutAmount) and not issecretvalue(r.quantity) and (r.quantity or 0) > 0 then
			total = total + r.quantity
			if #out < L.rungs then out[#out + 1] = { quantity = r.quantity, unit = r.buyoutAmount, mine = r.containsOwnerItem } end
		end
	end
	return out, n, total
end
local function Listed(item)
	local s = seen[item]
	if not s then
		s = { Live(item) }
		seen[item] = s
	end
	return s[1], s[2], s[3]
end

local function Ready() return C_AuctionHouse.IsThrottledMessageSystemReady() end

local function Fit(copper)
	if not copper or C_AuctionHouse.SupportsCopperValues() then return copper end
	return math.max(COPPER_PER_SILVER, math.floor(copper / COPPER_PER_SILVER) * COPPER_PER_SILVER)
end

-- How far a price is from the market, in a few words: "40% under" or "12% over". Returns nothing when it's close.
local function Off(unit, market)
	if not (unit and market and market > 0) then return "", C.dim end
	local off = (unit - market) / market
	if math.abs(off) < 0.04 then return "", C.dim end
	if off < 0 then return ("%d%% under"):format(math.floor(-off * 100 + 0.5)), C.good end
	return ("%d%% over"):format(math.floor(off * 100 + 0.5)), C.bad
end

-- The background reading. `item`, `at`: the item asked for and when, until its answer comes. `silent`: items whose answer
-- never came. `hold`: no request before this time. `on`: a check is scheduled.
local read = { silent = {}, hold = 0 }

local function Heard(item) return state.heard[item] ~= nil or read.silent[item] ~= nil end

-- The picked item's price and why: { price, why, tone, skip, cheapest, floor, vendor }. `vendor` is the lowest price
-- that beats a vendor after the cut. `trusted` means the market covers more than a day, or other players' scans.
local decision = {}
local function Decide(g, ladder, market, cut, commodity, trusted)
	local d = decision
	d.price, d.why, d.tone, d.skip, d.cheapest, d.floor, d.vendor, d.mine = nil, nil, C.dim, nil, nil, nil, nil, nil
	for _, rung in ipairs(ladder) do
		if rung.mine then d.mine = d.mine or rung.unit elseif not d.cheapest then d.cheapest = rung.unit end
	end
	local vendor = g.vendor > 0 and math.ceil(g.vendor / (1 - cut)) or 0
	d.vendor = vendor > 0 and vendor or nil
	if trusted and market and market > 0 then
		d.floor = math.max(math.floor(market * (T.db.floor or 70) / 100), vendor)
	elseif vendor > 0 then
		d.floor = vendor
	end
	local copper = C_AuctionHouse.SupportsCopperValues()
	if state.typed then
		d.price, d.why = Fit(state.price), WORDS.typed
	elseif d.cheapest then
		local by = T.db.undercut or 0
		local under = Fit(math.max(1, d.cheapest - (by > 0 and math.max(1, math.floor(d.cheapest * by / 100)) or 1)))
		local said = by > 0 and WORDS.by:format(by) or copper and WORDS.undercut or WORDS.under
		if d.floor and under < d.floor then
			if trusted and market and market > 0 and Fit(market) >= vendor then
				d.price, d.tone = Fit(market), C.alert
				d.why = WORDS.floor:format(math.floor((1 - d.cheapest / market) * 100 + 0.5))
			else
				d.price, d.why, d.tone = under, said, C.good
			end
		elseif trusted and market and market > 0 and under > market * L.ceiling then
			d.price, d.why, d.tone = Fit(market * L.ceiling), WORDS.high, C.alert
		else
			d.price, d.why, d.tone = under, said, C.good
		end
	elseif d.mine then
		d.price, d.why = Fit(d.mine), WORDS.alone
	elseif market and market > 0 then
		d.price, d.why = Fit(market), WORDS.nobody
	else
		d.why, d.skip = WORDS.none, WORDS.skipped.none
	end
	if d.price then
		if vendor > 0 and d.price < vendor then
			d.skip = WORDS.skipped.vendor
		elseif not commodity and d.price < LEAST then
			d.skip = WORDS.skipped.least
		end
	end
	return d
end

-- Asks by the key of the exact item in your bags, as the game's sell window does. It asks again each visit, since
-- the auction house forgets when it closes.
local function Key(g)
	return C_Item.DoesItemExist(g.location) and C_AuctionHouse.GetItemKeyFromItem(g.location) or C_AuctionHouse.MakeItemKey(g.item)
end

-- Returns the next item to read: the picked one, the queue from there on, what you'd keep. second: true when it isn't
-- needed yet.
local function Unread()
	local g, at = Picked()
	local onSell = ns.Window.Page() == "sell"
	if g and onSell and not Heard(g.item) then return g, false end
	local kept
	for i = 0, #goods - 1 do
		local other = goods[((at or 1) + i - 1) % #goods + 1]
		if not other.gone and not Heard(other.item) then
			if not other.keep then return other, true end
			kept = kept or other
		end
	end
	if kept then return kept, true end
	local since = g and onSell and not state.typed and state.heard[g.item]
	if since and GetTime() - since > READ.FRESH then return g, true end
end

-- Whether a request could get in the way now: of a post, of a press about to come, or of what another page shows. Buy and
-- Upgrades read the picked item's listings from the game, which keeps only the last search.
local function Taken()
	if state.posting or ns.Scan.State() or ns.CheckingUndercuts() then return true end
	local page = ns.Window.Page()
	if page == "buy" then return ns.BuyPage.state.pick ~= nil end
	if page == "gear" then return true end
	return GetTime() < read.hold or (page == "sell" and card ~= nil and card.post ~= nil and card.post:IsMouseOver())
end

local Look
local function Later()
	if read.on then return end
	read.on = true
	C_Timer.After(READ.LOOK, Look)
end

-- Sends the next request once the last one is answered. It stops when everything is read, and Later starts it again.
-- With our window turned off it sends nothing: Blizzard's window shows only the last search.
function Look()
	read.on = false
	if not (ns.Scan.IsOpen() and T.db.window) then return end
	if read.item then
		if GetTime() - read.at < READ.SETTLE then return Later() end
		read.silent[read.item], read.item = true, nil
		if ns.Window.Page() == "sell" then ns.Window.Stale() end
	end
	if dirty.bags then Read() end
	local g, second = Unread()
	if not g then return end
	if not (second and Taken()) and not state.posting and ns.SearchIdle(Key(g)) then
		read.item, read.at = g.item, GetTime()
	end
	Later()
end

-- After a press: no requests for a moment, unless the picked item has no listings yet.
local function Hold()
	read.hold = GetTime() + READ.QUIET
	Later()
end

local function Pick(item, auto)
	state.pick, state.typed, state.price, state.count, state.run, state.auto = item, false, nil, nil, nil, auto == true
	ns.lastPick = item   -- the Farm tab's default item
	state.sure, state.kept, state.said, state.advice = nil, nil, nil, nil
	if not auto then state.skipped[item] = nil end
	dirty.list = true
	Hold()
	ns.Window.Stale()
end

-- The last item in the queue stays picked, yours to post or leave.
local function Skip(why)
	if not state.pick then return end
	local _, at = Picked()
	local nxt = Next((at or state.at or 0) + 1)
	if not (nxt or why) then return end
	state.skipped[state.pick] = why or WORDS.skipped.you
	dirty.list = true
	if nxt then return Pick(nxt.item, true) end
	state.auto = false
	ns.Window.Stale()
end

-- An item right-clicked in your bags opens Sell with it picked, replacing whatever was picked before.
function ns.SellItem(location)
	if not (location and location:IsValid() and C_Item.DoesItemExist(location)) then return end
	local item = C_Item.GetItemID(location)
	if not item or issecretvalue(item) then return end
	state.up = nil
	dirty.bags = true
	if item ~= state.pick then Pick(item) end
	ns.Window.Open("sell")
end

-- How many one post takes, per the game: all you hold, or the biggest stack alone.
local function Each(g)
	local most = C_Item.DoesItemExist(g.location) and C_AuctionHouse.GetAvailablePostCount(g.location) or 0
	if most <= 0 then most = g.stacks[1].count end
	return math.max(1, math.min(g.count, most))
end

-- Returns the posts that put `want` up, next first: one post, one per stack, or as much as each post takes.
local function Plan(g, want)
	wipe(plan)
	local each = Each(g)
	if each >= want then
		plan[1] = want
	elseif each == g.stacks[1].count then
		for _, stack in ipairs(g.stacks) do
			if want <= 0 then break end
			plan[#plan + 1] = math.min(stack.count, want)
			want = want - plan[#plan]
		end
	else
		while want > 0 do
			plan[#plan + 1] = math.min(each, want)
			want = want - plan[#plan]
		end
	end
	return plan
end

local function Settled()
	state.posting, state.kept, state.sure, state.pressed = nil, nil, nil, nil
end

-- Runs only from a press (Post, or Space). The game allows posting no other way. A post sent while the auction house is busy
-- waits in the game's queue. If the game drops it instead, AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED lights Post again.
local function Post()
	local g = Picked()
	if not (g and state.price) or state.posting or g.stacks[1].locked then return end
	state.pressed = not Ready() or nil
	Hold()
	if state.sure then
		local p = state.sure
		state.sure, state.said, state.posting = nil, nil, GetTime()
		ns.Note("ConfirmPost", p.location, p.duration, p.quantity, p.unit)
		if p.commodity then
			C_AuctionHouse.ConfirmPostCommodity(p.location, p.duration, p.quantity, p.unit)
		else
			C_AuctionHouse.ConfirmPostItem(p.location, p.duration, p.quantity, nil, p.unit)
		end
		C_Timer.After(WAIT, ns.Window.Stale)
		return ns.Window.Stale()
	end
	local location = g.location
	if not C_Item.DoesItemExist(location) then return ns.Window.Stale() end
	local status = C_AuctionHouse.GetItemCommodityStatus(location)
	if status ~= STATUS.Item and status ~= STATUS.Commodity then
		state.said = WORDS.reading
		C_Item.RequestLoadItemDataByID(g.item)
		return ns.Window.Stale()
	end
	local p = { location = location, duration = DURATION[Length()], unit = Fit(state.price), commodity = status == STATUS.Commodity }
	if not p.commodity and p.unit < LEAST then
		state.said = WORDS.least
		return ns.Window.Stale()
	end
	p.quantity = Plan(g, math.min(state.count or g.count, g.count))[1]
	-- Whatever leaves your bags from here counts toward this press.
	local run = state.run
	if not (run and run.item == g.item) then
		run = { item = g.item, done = {}, last = g.count }
		state.run = run
	end
	run.done[#run.done + 1], run.sent = 0, GetTime()
	-- Kept first, because the auction house may ask for confirmation before the call returns.
	state.kept, state.posting, state.said = p, GetTime(), nil
	local asks
	if p.commodity then
		asks = C_AuctionHouse.PostCommodity(location, p.duration, p.quantity, p.unit)
	else
		asks = C_AuctionHouse.PostItem(location, p.duration, p.quantity, nil, p.unit)
	end
	ns.Note(p.commodity and "PostCommodity" or "PostItem", location, p.duration, p.quantity, p.unit, asks)
	if not asks and not state.sure then state.kept = nil end
	C_Timer.After(WAIT, ns.Window.Stale)
	ns.Window.Stale()
end

-- Past L.segs posts, the strip is one bar filled up to what's posted.
local function DrawStrip(width, done, todo, sending)
	local strip = card.strip
	local up, left = 0, 0
	for _, n in ipairs(done) do up = up + n end
	for _, n in ipairs(todo) do left = left + n end
	local total = up + left
	local many = #done + #todo > L.segs
	local k, x = 0, 0
	local function Seg(n, kind)
		k = k + 1
		local s = strip.segs[k]
		if not s then
			s = { bar = strip:CreateTexture(nil, "ARTWORK"), word = Shop.Text(strip, UI.NameFont(UI.TYPE.small), C.dim) }
			s.bar:SetColorTexture(1, 1, 1, 1)
			s.bar:SetHeight(L.rail)
			strip.segs[k] = s
		end
		local wide = math.max(2, width * n / math.max(1, total))
		s.bar:ClearAllPoints()
		s.bar:SetPoint("TOPLEFT", x, 0)
		s.bar:SetWidth(math.max(1, wide - (many and 0 or L.gap)))
		if kind == "up" then UI.Paint(s.bar, Theme.Accent, 1)
		elseif kind == "next" then UI.Paint(s.bar, Theme.Accent, sending and 0.7 or 0.45)
		else UI.Paint(s.bar, C.border, 0.9) end
		s.bar:Show()
		s.word:ClearAllPoints()
		s.word:SetPoint("TOP", s.bar, "BOTTOM", 0, -3)
		s.word:SetText((not many and wide >= L.digits) and n or "")
		UI.Ink(s.word, kind == "up" and C.text or kind == "next" and C.hot or C.dim)
		s.word:Show()
		if kind == "next" then
			strip.lit:ClearAllPoints()
			strip.lit:SetPoint("TOPLEFT", s.bar, "BOTTOMLEFT", 0, -1)
			strip.lit:SetPoint("TOPRIGHT", s.bar, "BOTTOMRIGHT", 0, -1)
		end
		x = x + wide
	end
	if many then
		if up > 0 then Seg(up, "up") end
		if todo[1] then Seg(todo[1], "next") end
		if left - (todo[1] or 0) > 0 then Seg(left - todo[1], "wait") end
	else
		for _, n in ipairs(done) do if n > 0 then Seg(n, "up") end end
		for i, n in ipairs(todo) do Seg(n, i == 1 and "next" or "wait") end
	end
	strip.lit:SetShown(todo[1] ~= nil)
	for i = k + 1, #strip.segs do
		strip.segs[i].bar:Hide()
		strip.segs[i].word:Hide()
	end
	return up, left
end

local function DrawRail(width, d, market, ladder)
	local rail = card.rail
	local lo, hi = math.huge, 0
	local function Take(v) if v and v > 0 then lo, hi = math.min(lo, v), math.max(hi, v) end end
	Take(d.vendor)
	Take(d.floor)
	Take(market)
	Take(d.price)
	for _, rung in ipairs(ladder) do Take(rung.unit) end
	-- A vendor price alone isn't worth a line.
	if hi <= 0 or not (market or d.price or ladder[1]) then return rail:Hide() end
	rail:Show()
	lo, hi = lo * 0.85, hi * 1.08
	if hi - lo < 1 then hi = lo + 1 end
	local function X(v) return math.floor((v - lo) / (hi - lo) * width + 0.5) end
	local function At(mark, v)
		mark:SetShown(v ~= nil and v > 0)
		if v and v > 0 then
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", rail, "LEFT", X(v), 0)
		end
	end
	rail.shade:SetShown(d.floor ~= nil)
	if d.floor then rail.shade:SetWidth(math.max(1, X(d.floor))) end
	for i = 1, L.rungs do
		local dot, rung = rail.dots[i], ladder[i]
		At(dot, rung and rung.unit)
		if rung then UI.Paint(dot, rung.mine and C.hot or C.dim, 1) end
	end
	At(rail.vendor, d.vendor)
	At(rail.market, market)
	At(rail.pin, d.price)
end

local function DrawCard(width, height)
	local g, at = Picked()
	if cardWell then cardWell:SetShown(g ~= nil) end
	card:SetShown(g ~= nil)
	if not g then return end
	state.at = at
	local name, quality, icon = P.Name(g.item)
	card.icon:SetTexture(icon or 134400)
	card.slot:Quality(quality)
	card.name:SetText(name)
	local color = ITEM_QUALITY_COLORS[quality or 1]
	if color then card.name:SetTextColor(color.r, color.g, color.b) end
	if card.star and ns.Watchlist then
		local trackedSell = ns.Watchlist.Has(g.item, "sell")
		local trackedAny = trackedSell or ns.Watchlist.Has(g.item)
		UI.Tint(card.star.glyph, trackedSell and C.alert or (trackedAny and C.hot or C.dim))
		card.star.glyph:SetAlpha(trackedAny and 1 or 0.45)
	end
	card.have:SetText(#g.stacks > 1 and ("%d in your bags, in %d stacks"):format(g.count, #g.stacks) or ("%d in your bags"):format(g.count))

	local exists = C_Item.DoesItemExist(g.location)
	local commodity = exists and C_AuctionHouse.GetItemCommodityStatus(g.location) == STATUS.Commodity
	local cut = ns.Book.Cut()
	local book = ns.Book.Price(g.item)
	local market = book and book.market
	local vendorEach = g.vendor > 0 and ("vendor %s"):format(UI.Money(g.vendor, true, 10, card.market)) or nil
	card.market:SetText(book and (vendorEach and ("%s  \194\183  %s"):format(ns.Book.Basis(book), vendorEach) or ns.Book.Basis(book))
		or (vendorEach and ("No market price yet  \194\183  %s"):format(vendorEach) or "No market price yet"))

	-- Before the listings are in, the price comes from the book, so Post is ready at once.
	local heard = Heard(g.item)
	local ladder, listings, items
	if heard then ladder, listings, items = Listed(g.item) else ladder, listings, items = {}, 0, 0 end
	local trusted = book ~= nil and (book.shared or (book.days or 0) >= 2)
	local d = Decide(g, ladder, market, cut, commodity or not exists, trusted)
	if not heard then
		d.skip = nil
		if not state.typed then d.why, d.tone = d.price and WORDS.book or WORDS.checking, C.dim end
	end
	if not state.typed then state.price = d.price end
	if heard and state.auto and d.skip and not state.typed then return Skip(d.skip) end
	if not state.typed and not card.price:HasFocus() then
		local want = Typed(state.price)
		if card.price:GetText() ~= want then card.price:SetText(want) end
	end

	local f = card.facts
	local column = math.floor(width / 3)
	if card.column ~= column then
		card.column = column
		for i, fact in ipairs(f) do
			local x0 = (i - 1) * column
			fact.swatch:ClearAllPoints()
			fact.swatch:SetPoint("LEFT", card, "TOPLEFT", x0 + 2, Y.facts - 6)
			fact.value:ClearAllPoints()
			fact.value:SetPoint("TOPLEFT", card, "TOPLEFT", x0, Y.values)
			fact.note:ClearAllPoints()
			fact.note:SetPoint("LEFT", fact.value, "RIGHT", 5, 0)
			if i < 3 then
				fact.note:SetPoint("RIGHT", card, "TOPLEFT", i * column - 8, Y.values - 6)
			else
				fact.note:SetPoint("RIGHT", card, "TOPRIGHT", 0, Y.values - 6)
			end
			fact.note:SetWordWrap(false)
		end
	end
	f[1].value:SetText(market and UI.Money(market, true, 13, f[1].value) or "")
	f[2].value:SetText(heard and (d.cheapest and UI.Money(d.cheapest, true, 13, f[2].value) or "nobody") or "")
	local off, tone = Off(d.cheapest, market)
	f[2].note:SetText(heard and off or "")
	UI.Ink(f[2].note, tone)
	f[3].value:SetText(state.price and UI.Money(Fit(state.price), true, 13, f[3].value) or "")
	off, tone = Off(Fit(state.price), market)
	f[3].note:SetText(off)
	UI.Ink(f[3].note, tone)
	if heard then DrawRail(width, d, market, ladder) else card.rail:Hide() end

	local versus, versusTone = P.Versus(Fit(state.price), market)
	card.hint:SetText(versus)
	UI.Ink(card.hint, versusTone)
	card.reason:SetText(d.why or "")
	UI.Ink(card.reason, d.tone or C.dim)

	local count = math.max(1, math.min(state.count or g.count, g.count))
	card.count:Set(count, 1, g.count, 1)
	local run = state.run and state.run.item == g.item and state.run or nil
	local done = run and run.done or {}
	-- The press being sent shows as the next post until its count is read from your bags.
	local last = done[#done]
	local sending = state.posting ~= nil
	if sending and last == 0 then done = { unpack(done, 1, #done - 1) } end
	local todo = Plan(g, count)
	local up = DrawStrip(width - L.field, done, todo, sending)
	local showStrip = up > 0 or #todo > 1
	card.strip:SetShown(showStrip)
	local presses, went = #todo, 0
	for _, n in ipairs(done) do if n > 0 then went = went + 1 end end
	if up > 0 then
		card.posts:SetText(("%d up, %d to go%s"):format(up, count, presses > 1 and (" in %d posts"):format(presses) or ""))
	elseif presses > 1 then
		card.posts:SetText(("%d posts, one press each"):format(presses))
	else
		card.posts:SetText(count > 1 and ("all %d in one post"):format(count) or "")
	end
	card.duration:Select(Length())

	local location, duration = g.location, DURATION[Length()]
	local deposit, first = 0, 0
	if exists then
		local function Deposit(n)
			return (commodity and C_AuctionHouse.CalculateCommodityDeposit(g.item, duration, n)
				or C_AuctionHouse.CalculateItemDeposit(location, duration, n)) or 0
		end
		deposit, first = Deposit(count), Deposit(todo[1])
	end
	local total = (Fit(state.price) or 0) * count
	local net = math.floor(total * (1 - cut))
	card.deposit:SetText(UI.Money(deposit, true, 10, card.deposit))
	card.cutWord:SetText(("The auction house keeps %d%%"):format(cut * 100))
	card.cut:SetText(UI.Money(math.floor(total * cut), true, 10, card.cut))
	card.netWord:SetText(count < g.count and ("For %d, you get"):format(count) or "You get")
	card.net:SetText(state.price and UI.Money(net, true, 13, card.net) or "")
	if state.posting and GetTime() - state.posting > WAIT then
		-- No answer means the auction house holds that post and answers nothing more until you log in again. A post sent
		-- while it was busy may never have gone out, so that one can be pressed again.
		local dropped = state.pressed
		Settled()
		state.said = dropped and WORDS.dropped or WORDS.unanswered
	end
	local which = (went + presses > 1) and ("  \194\183  %d of %d"):format(went + 1, went + presses) or ""
	card.post:SetLabel(state.posting and WORDS.posting or state.sure and WORDS.anyway or ("Post %d%s"):format(todo[1], which))
	local poor = GetMoney() < first
	local moving = g.stacks[1].locked
	local cheap = exists and not commodity and state.price ~= nil and Fit(state.price) < LEAST
	-- A busy auction house doesn't disable Post, or it would blink with every request.
	card.usable = state.price ~= nil and not poor and not state.posting and not cheap and not moving
	card.post:SetUsable(card.usable, (not state.price and (heard and "Type a price first." or WORDS.checking)) or (poor and WORDS.poor) or (moving and WORDS.moving) or nil)
	local vendor = g.vendor * count
	local low = state.price and vendor > 0 and vendor >= net
	local upgrade, otherSpec = UpgradeWords(g)
	-- Space skips an advised item, but a click on Post still posts it.
	-- `low` covers the vendor with today's price, so the row's older word on it isn't repeated here.
	local mine = not state.typed and g.keep ~= WORDS.skipped.vendor and g.keep or nil
	state.advice = not state.typed and not state.sure and not state.posting
		and (d.skip or (low and WORDS.skipped.vendor) or (upgrade and WORDS.skipped.upgrade)
			or (otherSpec and WORDS.skipped.other) or mine) or nil
	card.post:SetPrimary(not state.advice)
	card.skip:SetPrimary(state.advice ~= nil)
	local padOn = UI.PadOn()
	card.post.key:SetShown(T.db.spacePosts == true and not state.posting and not state.advice and not padOn)
	local keyed = T.db.spacePosts == true and state.advice ~= nil and not padOn
	card.skip.key:SetShown(keyed)
	if card.skip.keyed ~= keyed then
		local shift = keyed and -L.keyShift or card.skip.keyed and L.keyShift or 0
		card.skip.keyed = keyed
		card.skip:SetWidth(keyed and L.skipKey or L.skip)
		local point, to, toPoint, x, y = card.skip.text:GetPoint(1)
		card.skip.text:SetPoint(point, to, toPoint, x + shift, y)
	end
	card.skip:SetUsable(not state.posting and (state.advice ~= nil or Next((at or 0) + 1) ~= nil))
	local whyText = state.said or (cheap and WORDS.least) or (poor and state.price and WORDS.poor) or (moving and WORDS.moving)
		or (low and WORDS.vendor:format(UI.Money(vendor, true, 10, card.why)))
		or (upgrade and not state.typed and WORDS.upgrade:format(upgrade))
		or (otherSpec and not state.typed and WORDS.otherSpec:format(otherSpec))
		or (mine and WORDS.keep:format(mine)) or ""
	card.why:SetText(whyText)
	UI.Ink(card.why, (moving and not state.said) and C.dim
		or ((low or mine or ((upgrade or otherSpec) and not state.typed)) and not (state.said or cheap or poor)) and C.alert or C.bad)

	-- The warning under Post keeps its space, so the listings below don't move while they load.
	card.why:SetShown(whyText ~= "")
	local forY = showStrip and Y["for"] or (Y.many - 30)
	local sumsY = forY - 28
	local postY = sumsY - 32
	local whyY = postY - 31
	local kickY = postY - 52
	local rungsY = kickY - 20
	if card.flowFor ~= forY or card.flowKick ~= kickY then
		card.flowFor, card.flowKick = forY, kickY
		card.forLabel:ClearAllPoints()
		card.forLabel:SetPoint("TOPLEFT", 0, forY - 6)
		card.duration:ClearAllPoints()
		card.duration:SetPoint("TOPLEFT", L.field, forY)
		card.depositWord:ClearAllPoints()
		card.depositWord:SetPoint("TOPLEFT", 0, sumsY)
		card.cutWord:ClearAllPoints()
		card.cutWord:SetPoint("TOPLEFT", 0, sumsY - L.line)
		card.netWord:ClearAllPoints()
		card.netWord:SetPoint("TOPRIGHT", 0, sumsY)
		card.skip:ClearAllPoints()
		card.skip:SetPoint("TOPRIGHT", 0, postY)
		card.post:ClearAllPoints()
		card.post:SetPoint("TOPLEFT", 0, postY)
		card.post:SetPoint("RIGHT", card.skip, "LEFT", -6, 0)
		card.why:ClearAllPoints()
		card.why:SetPoint("TOPLEFT", 0, whyY)
		card.why:SetPoint("RIGHT")
		card.kick:ClearAllPoints()
		card.kick:SetPoint("TOPLEFT", 0, kickY)
		card.kick:SetPoint("RIGHT")
		for i = 1, L.rungs do
			local r = card.rungs[i]
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, rungsY - (i - 1) * L.rung)
			r:SetPoint("RIGHT")
		end
	end

	local tailText = ""
	if heard and #ladder > 0 then
		if padOn then
			tailText = width >= 380 and "press A to undercut" or ""
		else
			tailText = width >= 460 and "click one to price under it" or (width >= 380 and "click to undercut" or "")
		end
	end
	card.kick.tail:SetText(tailText)
	card.kick:Say(width >= 420 and "On the auction house now" or "On the AH now", not heard and "" or listings == 0 and "nobody is selling it"
		or ("%d %s  \194\183  %d %s"):format(listings, listings == 1 and "listing" or "listings", items, items == 1 and "item" or "items"))
	local room = math.max(0, math.min(L.rungs, math.floor((height + rungsY) / L.rung)))
	local top = 1
	for i = 1, math.min(room, #ladder) do top = math.max(top, ladder[i].quantity) end
	for i = 1, L.rungs do
		local r, rung = card.rungs[i], i <= room and ladder[i] or nil
		r:SetShown(rung ~= nil)
		r.rung = rung
		if rung then
			P.Zebra(r, i % 2 == 0)
			r.bar:SetWidth(math.max(4, (width - 4) * rung.quantity / top))
			r.count:SetText(rung.quantity .. " \195\151" .. (rung.mine and "  |cff96beffyours|r" or ""))
			r.money:SetText(UI.Money(rung.unit, true, 11, r.money))
			local word, wordTone = Off(rung.unit, market)
			r.off:SetText(word)
			UI.Ink(r.off, wordTone)
		end
	end
end

local function Field(parent, label, y)
	local word = Shop.Text(parent, UI.TextFont(UI.TYPE.small), C.dim)
	word:SetPoint("TOPLEFT", 0, y - 6)
	word:SetText(label)
	return word
end

-- Space posts while this page is up, outside combat. The game refuses binding changes in combat, and combat gives the
-- key back to the game.
local keys = CreateFrame("Frame")
local function Keys()
	if InCombatLockdown() or not (card and card.made) then return end
	local on = T.db.spacePosts == true and page:IsVisible()
	if on == keys.on then return end
	keys.on = on
	ClearOverrideBindings(keys)
	if on then SetOverrideBindingClick(keys, false, KEY.key, KEY.button) end
end
ns.SellKeys = Keys

local function Facts()
	card.facts = {}
	local words = { "Market", "Lowest now", "You post" }
	for i = 1, 3 do
		local f = {}
		f.swatch = card:CreateTexture(nil, "ARTWORK")
		f.swatch:SetColorTexture(1, 1, 1, 1)
		f.label = Shop.Text(card, UI.NameFont(UI.TYPE.tiny), C.dim)
		f.label:SetText(Shop.Upper(words[i]))
		f.note = Shop.Text(card, UI.NameFont(UI.TYPE.tiny), C.dim)
		f.note:SetPoint("LEFT", f.label, "RIGHT", 5, 0)
		f.value = Shop.Text(card, UI.NameFont(UI.TYPE.label), C.text)
		f.label:SetPoint("LEFT", f.swatch, "RIGHT", 5, 0)
		card.facts[i] = f
	end
	local swatches = card.facts
	swatches[1].swatch:SetSize(2, L.swatch)
	UI.Paint(swatches[1].swatch, C.text, 1)
	swatches[2].swatch:SetSize(5, 5)
	UI.Paint(swatches[2].swatch, C.dim, 1)
	swatches[3].swatch:SetSize(3, L.swatch)
	UI.Paint(swatches[3].swatch, Theme.Accent, 1)
end

local function Rail()
	local rail = CreateFrame("Frame", nil, card)
	rail:SetPoint("TOPLEFT", 0, Y.rail)
	rail:SetPoint("RIGHT")
	rail:SetHeight(L.line)
	local function Mark(w, h, layer)
		local t = rail:CreateTexture(nil, layer or "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetSize(w, h)
		return t
	end
	rail.base = Mark(1, 2, "BORDER")
	rail.base:SetPoint("LEFT")
	rail.base:SetPoint("RIGHT")
	UI.Paint(rail.base, C.border, 0.9)
	rail.shade = Mark(1, L.rail, "BACKGROUND")
	rail.shade:SetPoint("LEFT")
	UI.Paint(rail.shade, C.bad, 0.22)
	rail.dots = {}
	for i = 1, L.rungs do rail.dots[i] = Mark(5, 5) end
	rail.vendor = Mark(1, 8)
	UI.Paint(rail.vendor, C.dim, 0.8)
	rail.market = Mark(2, 12, "OVERLAY")
	UI.Paint(rail.market, C.text, 1)
	rail.pin = Mark(3, L.line, "OVERLAY")
	UI.Paint(rail.pin, Theme.Accent, 1)
	rail:Hide()
	card.rail = rail
end

-- Built in steps so the window can build it in turns while another page is up. Nothing reads the card before the
-- last step, since the page is only drawn once whole.
local Steps = {}

Steps[1] = function(frame)
	page = frame
	local kick = Shop.Kicker(page)
	kick:SetPoint("TOPLEFT", 18, -12)
	kick:SetWidth(L.list - 16)
	kick:Say("In your bags", "best profit first")
	page.kick = kick
	card = CreateFrame("Frame", nil, page)
	card:SetPoint("TOPLEFT", 10 + L.list + 8 + 10, -14)
	card:SetPoint("BOTTOMRIGHT", -20, 16)
	card:Hide()
end

Steps[#Steps + 1] = function()
	scroll = UI.ScrollArea(page, L.list - 16, 300, { quiet = true, smooth = true })
	scroll:SetPoint("TOPLEFT", 18, -34)
	scroll:SetPoint("BOTTOMLEFT", 18, 12)
	list = P.List(scroll, { height = L.row, spark = false, click = function(row)
		local g = goods[row.index]
		if not g or g.gone then return end
		state.up = nil
		Pick(row.id)
		-- On a gamepad, focus moves to Post. B there comes back to this row.
		if not UI.PadOn() then return end
		pad.mem.queueIndex = row.index
		ns.Window.Draw()
		if card and card.post:IsVisible() then ns.Window.Step(card.post, row) end
	end })
end

Steps[#Steps + 1] = function()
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
		if tip then P.ShowItemTip(tip, state.pick) end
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
		local tracked = state.pick and ns.Watchlist and ns.Watchlist.Has(state.pick, "sell")
		if UI.Tip then UI.Tip(self, tracked and "Tracked to sell" or "Track to sell", "Adds it to your Track list.") end
	end)
	card.star:SetScript("OnLeave", function(self)
		self.hot:Hide()
		local tracked = state.pick and ns.Watchlist and ns.Watchlist.Has(state.pick)
		self.glyph:SetAlpha(tracked and 1 or 0.45)
		UI.TipHide(self)
	end)
	card.star:SetScript("OnClick", function()
		if not (state.pick and ns.Watchlist) then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Watchlist.Toggle(state.pick, "sell")
		ns.Window.Stale()
	end)

	card.have = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.have:SetPoint("RIGHT", card.star, "LEFT", -6, 0)
	card.have:SetJustifyH("RIGHT")
	card.name = Shop.Text(card, UI.TitleFont(UI.TYPE.lead), C.text)
	card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
	card.name:SetPoint("RIGHT", card.have, "LEFT", -8, 0)
	card.name:SetJustifyH("LEFT")
	card.name:SetWordWrap(false)
	card.market = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.market:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -5)
	card.market:SetPoint("RIGHT", card.have, "LEFT", -8, 0)
	card.market:SetWordWrap(false)
end

Steps[#Steps + 1] = function()
	local base = page:GetFrameLevel()
	listWell = P.Well(page)
	listWell:SetPoint("TOPLEFT", 10, -4)
	listWell:SetPoint("BOTTOMLEFT", 10, 6)
	listWell:SetWidth(L.list)
	listWell:SetFrameLevel(base)
	page.kick:SetFrameLevel(base + 2)
	scroll:SetFrameLevel(base + 2)

	cardWell = P.Well(page, { card = true })
	cardWell:SetPoint("TOPLEFT", listWell, "TOPRIGHT", 8, 0)
	cardWell:SetPoint("BOTTOMRIGHT", -10, 6)
	cardWell:SetFrameLevel(base)
	card:SetFrameLevel(base + 2)
	cardWell:Hide()
end

Steps[#Steps + 1] = Facts
Steps[#Steps + 1] = Rail

Steps[#Steps + 1] = function()
	Field(card, "Each", Y.each)
	card.price = CreateFrame("EditBox", nil, card)
	card.price:SetSize(L.price, 22)
	card.price:SetPoint("TOPLEFT", L.field, Y.each)
	card.price:SetAutoFocus(false)
	card.price:SetFontObject(UI.NameFont(UI.TYPE.body))
	card.price:SetTextInsets(6, 6, 0, 0)
	UI.Skin(card.price, C.bg, C.border)
	if UI.Field then UI.Field(card.price) end
	card.price:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
	card.price:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
	card.price:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	card.price:SetScript("OnEscapePressed", function(self)
		state.typed = false
		self:ClearFocus()
		ns.Window.Stale()
	end)
	card.price:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		local copper = UI.ParseMoney(self:GetText())
		if copper and copper > 0 then
			state.price, state.typed, state.said, state.auto = copper, true, nil, false
			ns.Window.Stale()
		end
	end)
	card.hint = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.hint:SetPoint("LEFT", card.price, "RIGHT", 8, 0)
	card.reason = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.reason:SetPoint("TOPLEFT", 0, Y.reason)
	card.reason:SetPoint("RIGHT")
	card.reason:SetJustifyH("LEFT")
	card.reason:SetWordWrap(false)
end

Steps[#Steps + 1] = function()
	Field(card, "How many", Y.many)
	card.count = Shop.Stepper(card, { width = L.count, height = 22, max = "All", onChange = function(n)
		state.count = n
		ns.Window.Stale()
	end })
	card.count:SetPoint("TOPLEFT", L.field, Y.many)
	if UI.PadSkip then UI.PadSkip(card.count, true) end
	card.posts = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.posts:SetPoint("TOPLEFT", L.field + L.count + 10, Y.many - 6)
	card.posts:SetPoint("RIGHT")
	card.posts:SetJustifyH("LEFT")
	card.posts:SetWordWrap(false)
end

Steps[#Steps + 1] = function()
	card.strip = CreateFrame("Frame", nil, card)
	card.strip:SetPoint("TOPLEFT", L.field, Y.strip)
	card.strip:SetPoint("RIGHT")
	card.strip:SetHeight(L.rail + 16)
	card.strip.segs = {}
	card.strip.lit = card.strip:CreateTexture(nil, "OVERLAY")
	card.strip.lit:SetHeight(1)
	card.strip.lit:SetColorTexture(1, 1, 1, 1)
	UI.Paint(card.strip.lit, C.hot, 0.9)
end

Steps[#Steps + 1] = function()
	card.forLabel = Field(card, "For", Y["for"])
	card.duration = UI.Segments(card, { AUCTION_DURATION_ONE }, function(i)
		-- Changed through Settings, so its Post for row and SHY_SETTING listeners follow.
		Shy.Settings.Change("Auction", "duration", i)
	end, { height = 22 })
	card.duration:SetPoint("TOPLEFT", L.field, Y["for"])
end
Steps[#Steps + 1] = function() card.duration:Add(AUCTION_DURATION_TWO) end
Steps[#Steps + 1] = function() card.duration:Add(AUCTION_DURATION_THREE) end

Steps[#Steps + 1] = function()
	local depositWord = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	depositWord:SetPoint("TOPLEFT", 0, Y.sums)
	depositWord:SetText("Deposit, back when it sells")
	card.depositWord = depositWord
	card.deposit = Shop.Text(card, UI.NameFont(UI.TYPE.small), C.text)
	card.deposit:SetPoint("LEFT", depositWord, "RIGHT", 6, 0)
	card.cutWord = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.cutWord:SetPoint("TOPLEFT", 0, Y.sums - L.line)
	card.cut = Shop.Text(card, UI.NameFont(UI.TYPE.small), C.text)
	card.cut:SetPoint("LEFT", card.cutWord, "RIGHT", 6, 0)
	card.netWord = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
	card.netWord:SetPoint("TOPRIGHT", 0, Y.sums)
	card.netWord:SetJustifyH("RIGHT")
	card.net = Shop.Text(card, UI.NameFont(UI.TYPE.label), C.text)
	card.net:SetPoint("TOPRIGHT", card.netWord, "BOTTOMRIGHT", 0, -2)
	card.net:SetJustifyH("RIGHT")
end

Steps[#Steps + 1] = function()
	card.skip = UI.Button(card, "Skip", L.skip, function() Skip(state.advice) end)
	card.skip:SetHeight(26)
	card.skip:SetPoint("TOPRIGHT", 0, Y.post)
	card.skip.key = Shop.Text(card.skip, UI.NameFont(UI.TYPE.tiny), C.dim)
	card.skip.key:SetPoint("RIGHT", -8, 0)
	card.skip.key:SetText(Shop.Upper(KEY.word))
	card.skip.key:Hide()
end

Steps[#Steps + 1] = function()
	card.post = UI.Button(card, "Post", 160, function() Post() end)
	card.post:SetHeight(26)
	card.post:SetPoint("TOPLEFT", 0, Y.post)
	card.post:SetPoint("RIGHT", card.skip, "LEFT", -6, 0)
	card.post.key = Shop.Text(card.post, UI.NameFont(UI.TYPE.tiny), C.dim)
	card.post.key:SetPoint("RIGHT", -10, 0)
	card.post.key:SetText(Shop.Upper(KEY.word))
end

Steps[#Steps + 1] = function()
	-- What Space clicks. A key binding can only click a button by its name.
	local press = CreateFrame("Button", KEY.button, card)
	press:SetSize(1, 1)
	press:SetPoint("TOPLEFT")
	press:EnableMouse(false)
	if UI.PadSkip then UI.PadSkip(press, true) end
	press:SetScript("OnClick", function()
		if state.advice then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Skip(state.advice)
		elseif card.usable or state.sure then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Post()
		end
	end)
	card.why = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.bad)
	card.why:SetPoint("TOPLEFT", 0, Y.why)
	card.why:SetPoint("RIGHT")
	card.why:SetJustifyH("LEFT")
	card.why:SetWordWrap(true)
	card.why:SetMaxLines(2)

	card.kick = Shop.Kicker(card)
	card.kick:SetPoint("TOPLEFT", 0, Y.kick)
	card.kick:SetPoint("RIGHT")
	card.kick.tail = Shop.Text(card.kick, UI.NameFont(UI.TYPE.small), C.dim)
	card.kick.tail:SetPoint("TOPRIGHT")
	card.kick.tail:SetJustifyH("RIGHT")
	card.kick.aside:SetPoint("RIGHT", card.kick.tail, "LEFT", -8, 0)
	card.kick.aside:SetWordWrap(false)
	card.rungs = {}

	UI.PadAction(page, "A", { text = function(at)
		if at == card.post or at == card.skip then return at.text:GetText() end
		if list and list:Has(at) then return "Choose" end
		if at and at:GetParent() == card and at.rung then return "Undercut" end
		return ACTION_LABEL_SELECT
	end })
	local function Skips() return card.skip and card.skip:IsVisible() and not card.skip.dimmed and card.skip or nil end
	UI.PadAction(page, "X", { text = function() return Skips() and "Skip" or nil end,
		run = function() local b = Skips() if b then b:Click() end end })
	local function Posts()
		return card and card.post and card.post:IsVisible() and (card.usable or state.sure) and not state.posting and card.post or nil
	end
	UI.PadAction(page, "Y", { text = function() return Posts() and (state.sure and WORDS.anyway or "Post") or nil end,
		run = function() local b = Posts() if b then b:Click() end end })
end

local function First()
	if card and card.post:IsVisible() then return card.post end
	return list and list:First() or nil
end

local function QueueTarget()
	if not (list and list.n > 0) then return nil end
	return list:Row(pad.mem.queueIndex) or list:First()
end

local function CardTarget()
	if not (card and card:IsVisible()) then return nil end
	if pad.mem.card and pad.mem.card:IsVisible() and P.In(pad.mem.card, card) then return pad.mem.card end
	if card.post and card.post:IsVisible() then return card.post end
	return nil
end

local function Edge(dir, at)
	if list and list:Has(at) then
		-- The core handles Up and Down within the queue. Past its first or last row the pad stays.
		if dir == "UP" or dir == "DOWN" then return true end
		if dir == "RIGHT" then
			pad.mem.queueIndex = at.index
			local to = CardTarget()
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	if card and P.In(at, card) then
		if dir == "LEFT" then
			pad.mem.card = at
			local to = QueueTarget()
			if to then return ns.Window.Focus(to) end
			return true
		end
		return true
	end
	return false
end

-- Listing rows made per build step.
local RUNGS = 2
local function RungEnter(self) self.hot:Show() end
local function RungLeave(self) self.hot:Hide() end
local function RungClick(self)
	local rung = self.rung
	if not rung then return end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	card.price:ClearFocus()
	state.price = Fit(rung.mine and rung.unit or math.max(1, rung.unit - 1))
	state.typed, state.said, state.auto = true, nil, false
	card.price:SetText(Typed(state.price))
	ns.Window.Stale()
end
local function Rungs(from)
	for i = from, math.min(L.rungs, from + RUNGS - 1) do
		local r = CreateFrame("Button", nil, card)
		r:SetHeight(L.rung)
		r:SetPoint("TOPLEFT", 0, Y.rungs - (i - 1) * L.rung)
		r:SetPoint("RIGHT")
		r.bar = r:CreateTexture(nil, "BACKGROUND")
		r.bar:SetPoint("TOPLEFT", 0, -3)
		r.bar:SetPoint("BOTTOMLEFT", 0, 3)
		r.bar:SetColorTexture(1, 1, 1, 1)
		Theme.Tint(r.bar, Theme.Accent)
		r.bar:SetAlpha(0.22)
		r.hot = r:CreateTexture(nil, "BACKGROUND", nil, -1)
		r.hot:SetAllPoints()
		UI.Paint(r.hot, C.hot, UI.HOVER.row)
		r.hot:Hide()
		r.count = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
		r.count:SetPoint("LEFT", 6, 0)
		r.off = Shop.Text(r, UI.NameFont(UI.TYPE.small), C.dim)
		r.off:SetPoint("RIGHT", -6, 0)
		r.off:SetJustifyH("RIGHT")
		r.money = Shop.Text(r, UI.NameFont(UI.TYPE.note), C.text)
		r.money:SetPoint("RIGHT", -76, 0)
		r.money:SetJustifyH("RIGHT")
		r:SetScript("OnEnter", RungEnter)
		r:SetScript("OnLeave", RungLeave)
		r:SetScript("OnClick", RungClick)
		card.rungs[i] = r
	end
end
for from = 1, L.rungs, RUNGS do
	Steps[#Steps + 1] = function() Rungs(from) end
end

for _ = 1, 4 do
	Steps[#Steps + 1] = function() list:Warm(1, 4) end
end

Steps[#Steps + 1] = function()
	card.made = true
	page:HookScript("OnShow", Keys)
	page:HookScript("OnHide", Keys)
end

local function Fill(row, i)
	local g = goods[i]
	local book = ns.Book.Price(g.item)
	local unit = book and book.market
	local posted, skipped = state.posted[g.item], state.skipped[g.item]
	local picked = state.pick == g.item
	if row.known and row.sItem == g.item and row.sCount == g.count and row.sGone == g.gone
		and row.sPosted == posted and row.sSkipped == skipped and row.sUnit == unit
		and row.sVendor == g.vendor and row.sKeep == g.keep and row.sVer == drawn.ver then
		if row.picked ~= picked then row:Pick(picked) end
		return
	end
	row.sItem, row.sCount, row.sGone, row.sPosted, row.sSkipped, row.sUnit, row.sVendor, row.sKeep, row.sVer =
		g.item, g.count, g.gone, posted, skipped, unit, g.vendor, g.keep, drawn.ver
	row:Item(g.item, g.count)
	row:SetAlpha((g.gone or g.keep) and 0.55 or 1)
	row.icon:SetDesaturated(g.keep ~= nil)
	if g.count > 1 and unit then
		row:Say(("%s for all %d"):format(UI.Money(unit * g.count, true, 10, row.sub), g.count))
	elseif g.vendor > 0 then
		row:Say(("vendor %s"):format(UI.Money(g.vendor, true, 10, row.sub)))
	else
		row:Say("")
	end
	if g.gone then
		row:Price(unit, ("all %d up"):format(posted or 0), C.good)
	elseif skipped then
		row:Price(unit, skipped, C.dim)
	elseif posted then
		row:Price(unit, ("%d up"):format(posted), C.good)
	elseif g.keep then
		row:Price(unit, g.keep, C.dim)
	elseif unit then
		local times = g.vendor > 0 and unit / g.vendor or nil
		row:Price(unit, times and times >= 1.5 and ("%.1f× the vendor"):format(times) or "near the vendor's price", times and times >= 1.5 and C.good or C.dim)
	else
		row:Price(nil, "no market price yet", C.dim)
	end
	row:Pick(picked)
end

local function Draw(frame, width, height)
	-- The background reading may have ranked the items with fewer prices than there are now.
	if not state.viewed then
		state.viewed = true
		Forget()
	end
	if dirty.bags then Read() end
	local run = state.run
	if state.pick and not Picked() then
		if run and run.item == state.pick then
			local up = 0
			for _, n in ipairs(run.done) do up = up + n end
			state.up = up > 0 and { item = state.pick, n = up } or nil
		end
		local nxt = Next(state.at or 1)
		state.pick = nil
		if nxt then Pick(nxt.item, true) end
	end
	if not state.pick then
		local first = Next(1)
		if first then
			Pick(first.item, true)
		else
			-- Only what you skipped or would keep is left. The card shows the first of them, and Space skips it.
			for _, g in ipairs(goods) do
				if not g.gone then
					Pick(g.item)
					break
				end
			end
		end
	end
	Later()
	local up, left = 0, 0
	for _, g in ipairs(goods) do
		if state.posted[g.item] then up = up + 1 end
		if not g.gone and not g.keep and not state.skipped[g.item] then left = left + 1 end
	end
	local done = state.up
	page.kick:Say("In your bags", done and ("all %d %s up"):format(done.n, (P.Name(done.item)))
		or up > 0 and ("%d up  \194\183  %d to go"):format(up, left) or "best profit first",
		(done or up > 0) and C.good or nil)
	local listW = width >= 880 and L.list or math.max(240, math.floor(width * 0.34))
	if listWell.w ~= listW then
		listWell.w = listW
		listWell:SetWidth(listW)
		page.kick:SetWidth(listW - 16)
		page.kick.aside:SetPoint("RIGHT", 0, 0)
		page.kick.aside:SetWordWrap(false)
		scroll:SetWidth(listW - 16)
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", 10 + listW + 8 + 10, -14)
		card:SetPoint("BOTTOMRIGHT", -20, 16)
		dirty.list = true
	end
	if dirty.list or drawn.w ~= width or drawn.h ~= height then
		dirty.list, drawn.w, drawn.h = false, width, height
		local viewH = height - 46
		scroll.content:SetWidth(listW - 16 - ((#goods * L.row) > (viewH + 1) and 7 or 0))
		list:Lay(#goods, Fill, viewH)
		scroll:Update()
	end
	DrawCard(width - 10 - listW - 8 - 10 - 20, height - 30)
	Keys()
end

local function Count()
	return 0
end

-- Build runs every step at once, for anything that asks for the whole page.
local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end
local sumCache = { dirty = true, items = 0, worth = 0 }
local sumSeen = {}
local function Summary()
	if not sumCache.dirty then return sumCache.items, sumCache.worth end
	if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo and Enum and Enum.BagIndex) then
		return 0, 0
	end
	wipe(sumSeen)
	local items, worth = 0, 0
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and not info.isBound and not issecretvalue(info.itemID) then
				local id = info.itemID
				local ok = sellable[id]
				if not ok and not info.isLocked and ItemLocation and C_AuctionHouse and C_AuctionHouse.IsSellItemValid then
					ok = C_AuctionHouse.IsSellItemValid(ItemLocation:CreateFromBagAndSlot(bag, slot), false)
					sellable[id] = ok or nil
				end
				if ok then
					if not sumSeen[id] then
						sumSeen[id] = true
						items = items + 1
					end
					local unit = ns.Book.MarketPrice(id)
					if unit and unit > 0 then worth = worth + unit * (info.stackCount or 1) end
				end
			end
		end
	end
	sumCache.dirty, sumCache.items, sumCache.worth = false, items, worth
	return items, worth
end

ns.AddPage({ key = "sell", label = "Sell", order = 2, Steps = Steps, Build = Build, Draw = Draw, Count = Count, First = First, Edge = Edge })
-- For tests.
ns.SellPage = { state = state, Parts = function() return list, card end, Post = Post, Skip = Skip, Summary = Summary }
Shy:On("SHY_AUCTION", function(why)
	if why == "shown" then Later() end
	if why == "scan" or why == "price" then
		dirty.list = true
		sumCache.dirty = true
	end
end)
Shy:On("SHY_GEAR", function()
	drawn.ver = drawn.ver + 1
	wipe(drawn.upgrade)
	dirty.list = true
end)
Shy:On("SHY_THEME", function()
	drawn.ver = drawn.ver + 1
	dirty.list = true
end)

local events = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "AUCTION_HOUSE_AUCTION_CREATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
	"AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_ERROR", "AUCTION_HOUSE_SHOW_ERROR",
	"AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_MULTISELL_FAILURE", "AUCTION_HOUSE_CLOSED", "ITEM_LOCK_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
-- The listings are read now, while they're the last search: the game keeps no others.
local function Came(item)
	state.heard[item], seen[item] = GetTime(), nil
	if held[item] then Listed(item) end
	if item == read.item then
		read.item = nil
		Later()
	end
end
local function Words(text) return type(text) == "string" and text:gsub("|n", " "):gsub("%s+", " ") or "" end
events:SetScript("OnEvent", Shy.Clocked("auction: sell", function(_, event, arg)
	if event == "PLAYER_REGEN_DISABLED" then
		-- Just before the lockdown. Space goes back to jumping for combat.
		if keys.on then
			keys.on = false
			ClearOverrideBindings(keys)
		end
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		return Keys()
	elseif event == "BAG_UPDATE_DELAYED" or event == "ITEM_LOCK_CHANGED" then
		dirty.bags = true
		sumCache.dirty = true
		if ns.Scan.IsOpen() then Later() end
		if ns.Window.Page() == "buy" then ns.Window.Stale() end
	elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
		if type(arg) == "number" and not issecretvalue(arg) then Came(arg) end
	elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
		local item = type(arg) == "table" and arg.itemID
		if item and not issecretvalue(item) then Came(item) end
	elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
		state.said = nil
		Settled()
		PlaySound(SOUNDKIT.AUCTION_WINDOW_OPEN)
	elseif event == "AUCTION_HOUSE_POST_WARNING" then
		-- Answered here, since the game's dialog can only confirm posts made from Blizzard's frames.
		if state.kept then
			Shy.UI.GamePopupHide("AUCTION_HOUSE_POST_WARNING")
			state.sure, state.kept, state.posting = state.kept, nil, nil
			state.said = Words(CONFIRM_AUCTION_POSTING_TEXT)
		end
	elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
		if not (state.posting and state.pressed) then return end
		Settled()
		state.said = WORDS.dropped
	elseif event == "AUCTION_HOUSE_POST_ERROR" then
		Settled()
		state.said = Words(AUCTION_POSTING_ERROR_TEXT)
	elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
		if state.posting then
			Settled()
			local util = rawget(_G, "AuctionHouseUtil")
			state.said = util and Words(util.GetErrorText(arg)) or nil
		end
	elseif event == "AUCTION_MULTISELL_FAILURE" or event == "AUCTION_HOUSE_CLOSED" then
		Settled()
		if event == "AUCTION_HOUSE_CLOSED" then
			wipe(sellable)
			wipe(state.heard)
			wipe(seen)
			wipe(read.silent)
			read.item, read.hold, state.viewed = nil, 0, nil
			wipe(state.posted)
			wipe(state.skipped)
			wipe(drawn.upgrade)
			Forget()
			sumCache.dirty = true
		end
	end
	if ns.Window.Page() == "sell" then ns.Window.Stale() end
end))
