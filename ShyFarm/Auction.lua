-- Reads prices at the auction house, if T.db.auction is on. Off while ShyAuction is on: it prices everything itself.
--
-- Prices come from two places: the lowest result of any search you make, and lookups made here (A.Check). Lookups
-- run one at a time, because the game limits how often addons may search.

local ADDON, ns = ...
local T = ns.T
local P = ns.Prices

local A = {}
ns.Auction = A

local K = {
	LOOK = 25,       -- most results read per search
	WAIT = 6,        -- seconds to wait for an answer
}
local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }

local open = false
local queue, asking, askedAt = {}, nil, 0   -- items to look up, and the one being looked up
local remind = {}                           -- [item] = true: look up when the auction house next opens

-- Checked every time, because either addon can be turned on or off without a reload.
local function Ours() return not T.asleep and Shy.addons.Auction == nil end

function A.IsOpen() return open and Ours() end
function A.Busy() return asking ~= nil or #queue > 0 end

function A.Remind(item) remind[item] = true end
function A.Reminded(item) return remind[item] == true end

-- Returns the items to look up: the one you farm, then reminders, then your loot.
function A.Wanting()
	local out, seen = {}, {}
	local function Add(item)
		if item and not seen[item] and (remind[item] or P.Wanting(item)) then
			seen[item] = true
			out[#out + 1] = item
		end
	end
	local s = ns.Session.Current()
	if s and s.want then Add(s.want.item) end
	for item in pairs(remind) do Add(item) end
	if s then
		local looted = {}
		for item in pairs(s.items) do looted[#looted + 1] = item end
		table.sort(looted)
		for _, item in ipairs(looted) do Add(item) end
	end
	return out
end

-- Returns the lowest price for one in the current search results, or nil when nobody sells it. The game keeps
-- commodities and other items in separate results. key: the item key, for the second kind.
local function Lowest(item, key)
	local least
	local function Take(copper)
		if copper and not issecretvalue(copper) and copper > 0 and (not least or copper < least) then least = copper end
	end
	local n = C_AuctionHouse.GetNumCommoditySearchResults(item)
	for i = 1, math.min(n or 0, K.LOOK) do
		local result = C_AuctionHouse.GetCommoditySearchResultInfo(item, i)
		if result then Take(result.unitPrice) end
	end
	if key then
		n = C_AuctionHouse.GetNumItemSearchResults(key)
		for i = 1, math.min(n or 0, K.LOOK) do
			local result = C_AuctionHouse.GetItemSearchResultInfo(key, i)
			if result and result.buyoutAmount and result.quantity and result.quantity > 0 then
				Take(math.floor(result.buyoutAmount / result.quantity))
			end
		end
	end
	return least
end

local Next
local said = 0   -- lookups done since the queue was last empty

-- Prints a lookup's result. least: nil when nobody sells it. was: the last price known.
local function Tell(item, least, was)
	said = said + 1
	if not T.db.tell then return end
	local link = select(2, C_Item.GetItemInfo(item)) or C_Item.GetItemNameByID(item) or ("item " .. item)
	if not least then
		T:Print(("%s: nobody is selling it."):format(link))
		return
	end
	local before = ""
	if was and was ~= least then before = (" (was %s)"):format(P.Text(was)) end
	T:Print(("%s: %s each at the auction house%s."):format(link, P.Text(least), before))
end

local function Answered(item, least)
	local was = P.Auction(item)
	P.SetAuction(item, least)
	remind[item] = nil
	asking = nil
	Tell(item, least, was)
	Next()
end

-- Search results came in, from a lookup or a search of yours.
local function Heard(item, key)
	if not T.db.auction or not Ours() then return end
	local least = Lowest(item, key)
	if asking == item then
		Answered(item, least)
	elseif least then
		P.SetAuction(item, least)
	end
end

-- Looks up the next item in the queue.
function Next()
	if not A.IsOpen() or asking then return end
	if not C_AuctionHouse.IsThrottledMessageSystemReady() then return end   -- the throttle's READY event tries again
	local item = table.remove(queue, 1)
	if not item then
		if said > 1 and T.db.tell then T:Print(("checked %d prices."):format(said)) end
		said = 0
		ns.Changed("checked")
		return
	end
	asking, askedAt = item, GetTime()
	local at = askedAt
	C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(item), SORTS, false)
	-- No answer in time counts as nobody selling it.
	C_Timer.After(K.WAIT, function()
		if asking == item and askedAt == at then Answered(item, nil) end
	end)
	ns.Changed("checking")
end

-- Queues items to look up. items: nil for everything in A.Wanting.
function A.Check(items)
	if not A.IsOpen() then return false end
	for _, item in ipairs(items or A.Wanting()) do
		local there = asking == item
		for _, queued in ipairs(queue) do
			if queued == item then there = true end
		end
		if not there then queue[#queue + 1] = item end
	end
	Next()
	return true
end

function A.Left()
	return #queue + (asking and 1 or 0)
end

-- Stops the lookups when the setting is turned off. The current one has to go too: Heard would ignore its answer, and
-- the timeout would then save it as nobody selling it.
function A.Rest()
	if T.db.auction then return end
	wipe(queue)
	asking, said = nil, 0
end

local events = CreateFrame("Frame")
local handlers = {
	AUCTION_HOUSE_SHOW = function()
		open = true
		if not T.db.auction or not Ours() then return end
		local now = {}
		for item in pairs(remind) do now[#now + 1] = item end
		if T.db.autoCheck then A.Check() elseif #now > 0 then A.Check(now) end
		ns.Changed("auction")
	end,
	AUCTION_HOUSE_CLOSED = function()
		open, asking, said = false, nil, 0
		wipe(queue)
		ns.Changed("auction")
	end,
	AUCTION_HOUSE_THROTTLED_SYSTEM_READY = function() Next() end,
	COMMODITY_SEARCH_RESULTS_UPDATED = function(item)
		if item and not issecretvalue(item) then Heard(item) end
	end,
	ITEM_SEARCH_RESULTS_UPDATED = function(key)
		local item = type(key) == "table" and key.itemID
		if item and not issecretvalue(item) then Heard(item, key) end
	end,
}

-- Registered even while ShyAuction is on, so this takes over as soon as it's turned off.
function A.Start()
	for event in pairs(handlers) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", Shy.Clocked("farm: the auction house", function(_, event, ...)
		local ok, err = pcall(handlers[event], ...)
		if not ok then geterrorhandler()(err) end
	end))
end
