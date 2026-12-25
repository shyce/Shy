-- Shy.Price: vendor and auction prices, in copper. Auction prices come from ShyAuction, or from another addon's
-- saved prices (Price.Book) when ShyAuction is off.
--
--   Shy.Price.Vendor(item)          what a vendor pays for one. 0 if vendors won't buy it, nil if the item isn't loaded
--   Shy.Price.Auction(item)         the price of one and when it was seen (as time()), or nil
--   Shy.Price.Cut()                 the auction house's share of a sale, 0 to 1
--   Shy.Price.Fetch(item, count)    what you'd get for `count` at the auction house after its cut, or nil
--   Shy.Price.Better(vendor, house) "auction" or "vendor". Both are totals, and `house` can be nil
--   Shy.Price.Book(read)            adds a source for when ShyAuction is off: read(item) returns copper, at

local P = {}
Shy.Price = P

local CUT = 0.05      -- at a faction's auction house
local BETTER = 1.1    -- the auction house must pay this many times the vendor's price to be worth the trip

local books = {}

function P.Vendor(item)
	local name, _, _, _, _, _, _, _, _, _, sell = C_Item.GetItemInfo(item)
	if not name then return nil end
	return sell or 0
end

function P.Auction(item)
	local house = Shy.addons.Auction
	if house and house.MarketPrice then
		return house:MarketPrice(item)
	end
	if house and house.Price then
		local price = house:Price(item)
		if price and price.market then return price.market, price.at end
		return nil
	end
	for _, read in ipairs(books) do
		local copper, at = read(item)
		if copper then return copper, at end
	end
	return nil
end

function P.Cut()
	local house = Shy.addons.Auction
	return house and house.Cut and house:Cut() or CUT
end

function P.Fetch(item, count)
	local each = P.Auction(item)
	if not each then return nil end
	return math.floor(each * (count or 1) * (1 - P.Cut()) + 0.5)
end

function P.Better(vendor, house)
	if house and house > (vendor or 0) * BETTER then return "auction" end
	return "vendor"
end

function P.Book(read)
	books[#books + 1] = read
end
