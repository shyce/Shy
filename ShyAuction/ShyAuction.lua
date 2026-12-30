-- The auction house: a window that replaces the game's (Window.lua) and one price book for the family (Book.lua).
-- The book is filled by whole scans (Scan.lua), every search there, and other players' scans (Data/Shared.lua).
-- A market is a region, a ruleset and a side, since Forever has no realms.
--
-- Public (Shy.addons.Auction):
--   T:Price(item)           { unit (lowest buyout per unit, copper), quantity, listings, at, market (two-week going
--                           price weighted to recent days, the one to go by), going (the last sighting's), days (of
--                           your own scans behind market), shared (true when another player's scan is newest) } or nil
--   T:Scan()                scans the whole auction house now. Returns true, or false and why
--   T:Scanning()            nil, or { state ("asked" | "reading"), done, of }
--   T:Cut()                 the share of a sale the auction house keeps (0.05 at a faction's, 0.15 at a goblin's)
--   T:Show(page)            opens the window on "buy" | "gear" | "sell" | "auctions" | "watch" | "farm". Returns true,
--                           or false while the auction house isn't open or the window isn't ours
--   T:Track([toggle])       opens the Track tab while at the auction house, or the standalone Auction Track window away from it
--   T:Find(item)            opens Buy with that item ID picked and searched. Returns as T:Show
--   T:FindGear([slot, id])  opens Upgrades for a slot ("head", INVSLOT_HEAD, "all"), weighing gear for a build id, a
--                           role or "spec:N" (nil: your active talents). Returns false without ShyGear or the window
--   T:IsOpen()              true while you're at the auction house
--   T:AddPage(def)          adds another addon's page (def as in Window.lua). Call it at load, before the first opening
--   T:Redraw([key])         redraws next frame. With a key, only while that page is in view; else only its tab count
--   T:Quote(item, count)    asks a commodity's price, from a click. Returns true, or false while one is being paid
--   T:Pay()                 pays the current quote, from a click. Returns true, or false with no quote
--   T:Quoted()              item, count, total, paying, or nil. total is nil while asked. paying: paid, not yet bought
--   T:Market()              your market's key ("US-PvP-Alliance") and when it was last scanned, by anyone
--   T:CraftPlan(r)          what a recipe is worth to make here (Craft.lua describes r and the answer)
--   T:CraftUnit(item)       copper to get one, and from where ("vendor" | "auction" | nil, "none")
--   T:CraftRank(plans)      plans sorted best profit first, unpriced last
-- Bus: SHY_AUCTION (why, ...): "scan" (count), "price" (item), "watch" (item), "refused", "shown", "closed",
--      "quote" (item, count, total), "bought" (item, count), "failed" (item).

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Auction",
	category = "items",
	rest = { window = false, tooltip = false, autoScan = false },   -- off without a reload: the game's auction house
	icon = "Interface\\AddOns\\ShyAuction\\Media\\ShyAuction",
	smallIcon = "Interface\\AddOns\\ShyAuction\\Media\\ShyAuctionSmall",
	savedVariables = "ShyAuctionDB",
	-- What a shared setup code carries. `mine` stays personal.
	share = { settings = "window autoScan spacePosts floor undercut duration deals tooltip", mine = "page trace filter favorites watchlist recent" },
	defaults = {
		window = true,        -- our window instead of the game's auction house
		page = "buy",         -- the page it opens on (the last one you had open)
		filter = { usable = false, quality = 0, min = 0, max = 0 },   -- Buy's search filters (quality: lowest shown)
		favorites = {},       -- [itemID] = true: items starred on Buy for quick price checks
		watchlist = {},       -- [itemID] = { mode, target, qty, note, at }: buy & sell watchlist
		recent = {},          -- recent search strings on Buy (newest first, capped at 6)
		autoScan = false,     -- scan the whole auction house when it opens, if the server allows
		spacePosts = true,    -- Space posts while the Sell page is open
		floor = 70,           -- Sell won't undercut below this percent of market (below it, posts at market)
		undercut = 0,         -- how far under the cheapest Sell prices, in percent (0 means one coin)
		duration = 3,         -- how long Sell posts for: the game's first, second or third duration
		deals = 10,           -- the least percent under market for Buy to call it a deal
		tooltip = true,
		markets = {},         -- [market key] = { at (last whole scan), asked, items = { [item] = { u, q, n, at, p, d = "day:price:seen,..." } } }
		share = {},           -- [market key] = your own prices, packed for the companion app to upload
		trace = {},           -- the auction house's recent messages and our requests, for debugging
	},
	keep = { markets = true, share = true, favorites = true, watchlist = true },
})
ns.T = T

function ns.Fire(why, ...)
	Shy:Fire("SHY_AUCTION", why, ...)
end

-- The auction house's recent messages and our requests, saved with your settings for debugging.
local TRACE = 400
local noteParts, shownOut = {}, {}
local function Shown(v)
	if issecretvalue(v) then return "?" end
	if type(v) ~= "table" then return tostring(v) end
	wipe(shownOut)
	for k, x in pairs(v) do
		if type(x) ~= "table" and #shownOut < 8 then shownOut[#shownOut + 1] = tostring(k) .. "=" .. (issecretvalue(x) and "?" or tostring(x)) end
	end
	table.sort(shownOut)
	return "{" .. table.concat(shownOut, ",") .. "}"
end
function ns.Note(what, ...)
	local log = T.db and T.db.trace
	if not log then return end
	wipe(noteParts)
	noteParts[1] = ("%.2f"):format(GetTime())
	noteParts[2] = what
	noteParts[3] = C_AuctionHouse.IsThrottledMessageSystemReady() and "ready" or "busy"
	for i = 1, select("#", ...) do noteParts[3 + i] = Shown((select(i, ...))) end
	log[#log + 1] = table.concat(noteParts, " ")
	-- Trimmed a hundred at a time, so the oldest go in one move, not one per message.
	local n = #log
	if n > TRACE + 100 then
		local cut = n - TRACE
		for i = 1, TRACE do log[i] = log[i + cut] end
		for i = n, TRACE + 1, -1 do log[i] = nil end
	end
end
do
	local heard = CreateFrame("Frame")
	for _, event in ipairs({ "AUCTION_CANCELED", "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_AUCTIONS_EXPIRED",
		"AUCTION_HOUSE_BROWSE_FAILURE", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
		"AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_DISABLED", "AUCTION_HOUSE_NEW_RESULTS_RECEIVED", "AUCTION_HOUSE_POST_ERROR",
		"AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SCRIPT_DEPRECATED", "AUCTION_HOUSE_SHOW",
		"AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_SHOW_NOTIFICATION",
		"AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
		"AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED", "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
		"AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_MULTISELL_FAILURE", "AUCTION_MULTISELL_START", "AUCTION_MULTISELL_UPDATE",
		"COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_FAILED", "COMMODITY_PURCHASE_SUCCEEDED",
		"COMMODITY_SEARCH_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_RECEIVED", "COMMODITY_SEARCH_RESULTS_UPDATED",
		"ITEM_SEARCH_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED", "OWNED_AUCTIONS_UPDATED", "ADDON_ACTION_BLOCKED",
		"UI_ERROR_MESSAGE" }) do
		pcall(heard.RegisterEvent, heard, event)
	end
	heard:SetScript("OnEvent", Shy.Clocked("auction: its messages, kept", function(_, event, ...)
		-- Away from the auction house the game's errors are about something else, and would push out the messages.
		if event == "UI_ERROR_MESSAGE" and not ns.Scan.IsOpen() then return end
		ns.Note(event, ...)
	end))
end

-- The sort orders the game's window sends with each query. An empty list means the auction house's default order.
local function Sort(...)
	local out = {}
	for i, order in ipairs({ ... }) do out[i] = { sortOrder = order, reverseSort = false } end
	return out
end
local O = Enum.AuctionHouseSortOrder
ns.SORTS = { browse = Sort(O.Price, O.Name), items = Sort(O.Buyout, O.Bid), commodities = {}, owned = Sort(O.Name, O.Price) }

-- The auction house takes one message at a time. A request made while it's busy waits, keeping the newest of each kind
-- (key). It goes as soon as the auction house says it's ready, reads ready (checked four times a second), or after
-- LONGEST at most. The game queues what it can't send yet, and its ready event doesn't always fire.
local LONGEST, LOOK = 3, 0.25
local waiting, watching, looking, asked = {}, {}, false, 0
local function Ready() return C_AuctionHouse.IsThrottledMessageSystemReady() end

-- Sends one request per pass, oldest first, since the auction house is busy again once one goes. Watchers that only
-- wait for it to be ready (a page redraw) are all called at once and send nothing.
local function Send(late)
	if Ready() and next(watching) then
		local told = watching
		watching = {}
		for _, fn in pairs(told) do fn() end
	end
	local key, first
	for k, w in pairs(waiting) do
		if not first or w.n < first.n then key, first = k, w end
	end
	if not first or not (late or Ready() or GetTime() - first.at >= LONGEST) then return end
	waiting[key] = nil
	first.fn()
end

local function Look()
	looking = false
	Send()
	if next(waiting) or next(watching) then
		looking = true
		C_Timer.After(LOOK, Look)
	end
end
local function Keep()
	if looking then return end
	looking = true
	C_Timer.After(LOOK, Look)
end

-- Runs fn now if the auction house is ready. Otherwise runs it when it is, or after a while anyway.
function ns.WhenReady(key, fn)
	if Ready() and not next(waiting) then
		waiting[key] = nil
		return fn()
	end
	local was = waiting[key]
	asked = asked + 1
	waiting[key] = { fn = fn, at = was and was.at or GetTime(), n = was and was.n or asked }
	Keep()
end

-- Runs fn once the auction house reads ready. It sends nothing itself.
function ns.OnReady(key, fn)
	watching[key] = fn
	Keep()
end

-- Cheapest first, the way the game's window searches. Key info is read when sent, so async info arrived while queued counts.
local searchKey
local function SendKey(key)
	local info = C_AuctionHouse.GetItemKeyInfo(key)
	local sorts = (info and info.isCommodity) and ns.SORTS.commodities or ns.SORTS.items
	ns.Note("SendSearchQuery", key, info and info.isCommodity)
	C_AuctionHouse.SendSearchQuery(key, sorts, false)
end
local function SendSearch()
	if searchKey then SendKey(searchKey) end
end
function ns.Search(key)
	searchKey = key
	ns.WhenReady("search", SendSearch)
end
-- The same for a search nobody is waiting for. It goes only while the auction house has nothing else to do, and never
-- takes the place of a search in the queue. Returns whether it went.
function ns.SearchIdle(key)
	if not Ready() or next(waiting) then return false end
	SendKey(key)
	return true
end

local function SendOwned()
	ns.Note("QueryOwnedAuctions")
	C_AuctionHouse.QueryOwnedAuctions(ns.SORTS.owned)
end
function ns.Owned()
	ns.WhenReady("owned", SendOwned)
end

-- Drops a request no longer wanted. With no key, drops them all.
function ns.Forget(key)
	if key then waiting[key] = nil else wipe(waiting) end
end

function ns.Waiting(key) return waiting[key] ~= nil end

do
	local events = CreateFrame("Frame")
	events:RegisterEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
	events:RegisterEvent("AUCTION_HOUSE_CLOSED")
	events:RegisterEvent("BAG_UPDATE_DELAYED")
	events:SetScript("OnEvent", function(_, event)
		if event == "AUCTION_HOUSE_CLOSED" then
			wipe(watching)
			return ns.Forget()
		elseif event == "BAG_UPDATE_DELAYED" then
			if ns.Watchlist and ns.Watchlist.OnBags then ns.Watchlist.OnBags() end
			return
		end
		Send(true)
	end)
end

function T:Price(item)
	return ns.Book.Price(item)
end

function T:MarketPrice(item)
	return ns.Book.MarketPrice(item)
end

function T:Scan()
	return ns.Scan.Full()
end

function T:Cut() return ns.Book.Cut() end

function T:Show(page)
	if not (ns.Scan.IsOpen() and ns.Window.IsUp()) then return false end
	return ns.Window.Open(page)
end

function T:Track(toggle)
	if not (ns.WatchPage and ns.WatchPage.Open) then return false end
	return ns.WatchPage.Open(toggle)
end

function T:Find(item, key)
	if type(item) ~= "number" or not (ns.Scan.IsOpen() and ns.Window.IsUp()) then return false end
	ns.BuyPage.Find(item, key)
	if not self:Show("buy") then return false end
	if Shy.UI and Shy.UI.PadOn and Shy.UI.PadOn() then ns.Window.Aim() end
	return true
end

function T:FindGear(slot, buildID)
	if not (ns.Scan.IsOpen() and ns.Window.IsUp() and ns.GearPage and Shy.addons.Gear) then return false end
	local ok = ns.GearPage.Open(slot, buildID)
	if ok and Shy.UI and Shy.UI.PadOn and Shy.UI.PadOn() then ns.Window.Aim() end
	return ok
end

function T:IsOpen()
	return ns.Scan.IsOpen() == true
end

function T:AddPage(def)
	ns.AddPage(def)
end

function T:Redraw(page)
	if page and page ~= ns.Window.Page() then return ns.Window.Restale() end
	ns.Window.Stale()
end

function T:Quote(item, count)
	if type(item) ~= "number" or type(count) ~= "number" or count < 1 or not ns.Scan.IsOpen() then return false end
	return ns.Purchase.Quote(item, count)
end

function T:Pay() return ns.Purchase.Pay() end
function T:Quoted() return ns.Purchase.Quoted() end

function T:Scanning()
	return ns.Scan.State()
end

function T:Market()
	return ns.Book.Key(), ns.Book.ScannedAt()
end

function T:CraftPlan(r) return ns.Craft.Plan(r) end
function T:CraftUnit(item) return ns.Craft.Unit(item) end
function T:CraftRank(plans) return ns.Craft.Rank(plans) end

function T:OnLogin()
	ns.Book.Start()
	if ns.Watchlist then ns.Watchlist.Start() end
	ns.Scan.Start()
	ns.Window.Start()
	ns.Tooltip.Init()
end

T:Command("track", "open your buy and sell watchlist", function()
	T:Track()
end)

T:Command("scan", "scan the whole auction house (it has to be open)", function()
	local ok, why = ns.Scan.Full()
	if not ok then T:Print(why) end
end)

T:Command("gear", "find gear upgrades for your talent build (with the auction house open)", function(rest)
	local slot = strtrim(rest or ""):lower()
	if not T:FindGear(slot ~= "" and slot or nil) then
		T:Print(not Shy.addons.Gear and ("turn on " .. Shy.Brand.Plain("Gear") .. " first.") or "open the auction house first.")
	end
end)

T:Command("price", "what an item sells for here: shift-click it or give its ID", function(rest)
	local item = tonumber(rest:match("item:(%d+)") or rest:match("^#?(%d+)$") or "")
	local price = item and ns.Book.Price(item)
	if not item then
		T:Print("which item? Shift-click it, or give its ID.")
	elseif not price then
		T:Print("no price for it on this market yet.")
	else
		T:Print(("%s each, from %s. %d listed, seen %s."):format(ns.Book.Text(price.market), ns.Book.Basis(price), price.quantity, ns.Book.Age(price.at)))
	end
end)
