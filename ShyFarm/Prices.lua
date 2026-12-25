-- What an item is worth.
--
-- T.db.prices[item] keeps what you know about its price:
--   ah, at   lowest auction price, and when it was seen
--   none     when a search last found nobody selling it
--   own      a price you typed
--   use      which price to go by: "auction" | "vendor" | "own". nil follows the setting
-- Junk and bind-on-pickup items can't be auctioned, so they count at the vendor price unless you typed one.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local P = {}
ns.Prices = P

P.FROM = { auction = "auction", vendor = "vendor", own = "yours" }
local STALE = 6 * 3600     -- seconds before an auction price is looked up again

-- Returns the item's entry. `make` creates a missing one.
local function Book(item, make)
	local book = T.db.prices
	local entry = book[item]
	if not entry and make then
		entry = {}
		book[item] = entry
	end
	return entry
end

-- Returns quality, vendor price and whether it binds on pickup. The game only knows items it has loaded, so the rest
-- come from Data/Loot.lua. An item in neither returns nil, and is requested once (GET_ITEM_INFO_RECEIVED).
local asked, waiting = {}, {}
function P.Facts(item)
	local name, _, quality, _, _, _, _, _, _, _, sell, _, _, bind = C_Item.GetItemInfo(item)
	if not name then
		local worth = ns.Worth
		if worth and worth.ItemFacts then
			local kq, ks, kb = worth.ItemFacts(item)
			if kq ~= nil then return kq, ks, kb end
		end
		if not asked[item] then
			asked[item], waiting[item] = true, true
			C_Item.RequestLoadItemDataByID(item)
		end
		return nil
	end
	return quality, sell or 0, bind == 1
end

local arrivals = CreateFrame("Frame")
arrivals:RegisterEvent("GET_ITEM_INFO_RECEIVED")
arrivals:SetScript("OnEvent", Shy.Clocked("farm: an item came in", function(_, _, item, success)
	if item == nil or not waiting[item] then return end
	waiting[item] = nil
	if not success then return end
	if ns.Worth and ns.Worth.Priced then ns.Worth.Priced(item) end
	ns.Changed("item")
end))

local Price = Shy.Price

-- Returns 0 when vendors won't buy it, nil when unknown.
function P.Vendor(item)
	local sell = Price and Price.Vendor(item)
	if sell then return sell end
	local _, known = P.Facts(item)
	return known
end

-- Returns the auction price and when it was seen. ShyAuction's prices if it's on, else the ones saved here, which
-- Price.Book below hands to Shy.Price.
local function Market(item)
	if not Price then return nil end
	return Price.Auction(item)
end
P.Auction = Market

if Price then
	Price.Book(function(item)
		local entry = T.db and Book(item)
		return entry and entry.ah, entry and entry.at
	end)
end

-- Whether auction prices can be had at all.
function P.Auctions()
	return Shy.addons.Auction ~= nil or T.db.auction
end

function P.Own(item)
	local entry = Book(item)
	return entry and entry.own
end

-- Whether it can be auctioned. An unknown item counts as yes.
function P.Sellable(item)
	local quality, _, bound = P.Facts(item)
	if quality == nil then return true end
	return quality > 0 and not bound
end

-- Returns what one is worth, and which price that is ("auction" | "vendor" | "own"). nil when unknown.
-- `use` decides first, then a price you typed, then the setting. Farms.lua calls this for thousands of items, so it
-- reads the facts once rather than going through P.Sellable and P.Vendor.
function P.Value(item)
	local entry = Book(item)
	local use = entry and entry.use
	if use == "own" and entry.own then return entry.own, "own" end
	local quality, sell, bound = P.Facts(item)
	local sellable = quality == nil or (quality > 0 and not bound)
	if use == "vendor" then return sell, sell and "vendor" or nil end
	if entry and entry.own and use == nil then return entry.own, "own" end
	local wantAh = sellable and (use == "auction" or T.db.value == "auction")
	local ah = wantAh and Market(item)
	if use == "auction" and ah then return ah, "auction" end
	-- You'd sell it to whoever pays more.
	if T.db.value == "auction" and ah then
		if sell and sell > ah then return sell, "vendor" end
		return ah, "auction"
	end
	if sell then return sell, "vendor" end
	return nil
end

-- Whether to ask you how to value it: it can be auctioned, but there's no auction price and you haven't chosen.
function P.Needs(item)
	if T.db.value == "vendor" or not P.Sellable(item) then return false end
	local entry = Book(item)
	return not ((entry and (entry.use or entry.own)) or Market(item))
end

-- Whether to look it up at the auction house: its price is missing or old. Never with ShyAuction, which prices
-- everything itself.
function P.Wanting(item)
	if not T.db.auction or not P.Sellable(item) then return false end
	if Shy.addons.Auction then return false end
	local entry = Book(item)
	if entry and entry.use and entry.use ~= "auction" then return false end
	local at = entry and (entry.at or entry.none)
	return not at or time() - at > STALE
end

local function Priced(item)
	ns.Changed("price", item)
end

-- copper: nil when nobody is selling it. The last price seen is kept.
function P.SetAuction(item, copper)
	local entry = Book(item, true)
	if copper then
		entry.ah, entry.at, entry.none = copper, time(), nil
	else
		entry.none = time()
	end
	Priced(item)
end

function P.SetOwn(item, copper)
	local entry = Book(item, true)
	entry.own, entry.use = copper, "own"
	Priced(item)
end

-- source: see `use` at the top.
function P.Use(item, source)
	local entry = Book(item, true)
	entry.use = source
	Priced(item)
end

function P.Using(item)
	local entry = Book(item)
	return entry and entry.use
end

-- Money as text with coin icons. Drops the copper from 1 gold up, and the silver from 100 gold up.
-- size: text size. at: the font string it goes on.
function P.Text(copper, size, at)
	copper = math.floor((copper or 0) + 0.5)
	if copper >= COPPER_PER_GOLD then copper = copper - copper % COPPER_PER_SILVER end
	return UI.Money(copper, true, size, at)
end

P.Parse = UI.ParseMoney
P.Age = UI.Ago

