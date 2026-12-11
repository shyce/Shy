-- The price book, by market. Each sighting of an item (a whole scan, or a search) gives its lowest buyout each, how
-- many are listed, in how many listings, and its going price: the price at which the cheapest K.GOING of what is
-- listed is gone, so one cheap or bait listing doesn't make it. Each day's price is the middle of that day's going
-- prices (entry.d, the last K.DAYS days), and the market is those days together: the recent ones count most (a day
-- K.HALF days old counts half), a day with more sightings more, and with three days or more, a day far off the rest
-- (K.FAR) is left out. So a scan the same day steadies today's price, and a scan on another day steadies the market.
-- Forever has no realms: one auction house serves a region, a ruleset and a side (Alliance, Horde, or a goblin house's
-- Neutral), so that is the key ("US-PvP-Alliance"); the realm's name is only a shard's, and only its ruleset counts.
-- Your own sightings are kept (T.db.markets) and packed as you log out for the companion app to send in (T.db.share).
-- Other players' come in Data/Shared.lua (ns.shared[key] = { at, items = "item:unit:quantity:listings:at:market,..." }),
-- read the first time a price is asked: newer than yours, their listing stands for now, and their market counts as one
-- more sighting on its day.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local B = {}
ns.Book = B

local K = {
	GOING = 0.15,        -- share of what is listed, cheapest first, whose last price is a sighting's going price
	DAYS = 14,           -- days of going prices kept an item
	SIGHTINGS = 9,       -- the newest day's last sightings kept, whose middle is its price
	HALF = 3,            -- days: a day this old counts half as much as today
	FAR = 2,             -- a day's price this many times over or under the middle of the days is left out (3 days on)
	DAY = 86400,         -- seconds in a day
	FORGET = 60 * 86400, -- seconds: your own sightings older than this are let go at login
	SEND = 14 * 86400,   -- ... and only those newer than this are packed to send in
	VIEWS = 2000,        -- items whose price answer is kept
	PACKED = "2",        -- the packing's version, first in what is sent
}
B.K = K

local side                   -- the side of the auction house open now (nil: your own faction's)
local shared, sharedKey      -- other players' prices on that market: [item] = { u, q, n, at, m }
-- T:Price's answers, kept until their item is seen again, or the book changes as a whole (whole). stamp goes up with
-- any change; touched: the items seen since the deals were last read.
local views, stamp, whole, touched = {}, 0, 0, {}
local made = 0   -- answers made since views were last let go
-- Each item's own stamp (B.ItemStamp): the book's when it was last seen (at), past `epoch`, which moves when the book
-- changes as a whole, the market changes, or so many items were seen that all are let go.
local moved = { at = {}, n = 0, epoch = 0 }

-- Your ruleset (Shy.Ruleset): Hardcore by the game's rules, else as your shard's name says it ("... Realm 4 PvP").
function B.Ruleset()
	return Shy.Ruleset() or "Normal"
end

-- The market you trade in now: region, ruleset and the side of the auction house open (your faction's while none is).
function B.Key()
	local region = GetCurrentRegionName()
	local s = side or UnitFactionGroup("player")
	if not region or region == "" or not s then return nil end
	return region .. "-" .. B.Ruleset() .. "-" .. s
end

-- The share of a sale the auction house keeps on this market: a goblin's house 15%, a faction's 5%.
function B.Cut()
	local key = B.Key() or ""
	return key:match("%-Neutral$") and 0.15 or 0.05
end

-- The auction house opened is this auctioneer's side: a faction's, or a goblin's (Neutral). nil: none open.
function B.House(open, faction)
	local was = B.Key()
	if not open then side = nil
	elseif faction == "Alliance" or faction == "Horde" then side = faction
	else side = "Neutral" end
	if B.Key() ~= was then moved.epoch = moved.epoch + 1 end
end

-- Your market's own record ({ at, asked, items }); made when asked to.
local function Market(make)
	local k = B.Key()
	if not k then return nil end
	local market = T.db.markets[k]
	if not market and make then
		market = { items = {} }
		T.db.markets[k] = market
	end
	return market
end
B.Market = Market

-- Other players' prices on your market, read once.
local function Shared()
	local k = B.Key()
	if sharedKey == k and shared then return shared end
	shared, sharedKey = {}, k
	local block = k and ns.shared and ns.shared[k]
	for item, u, q, n, at, m in ((block and block.items) or ""):gmatch("(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)") do
		shared[tonumber(item)] = { u = tonumber(u), q = tonumber(q), n = tonumber(n), at = tonumber(at), m = tonumber(m) }
	end
	return shared
end

-- (Lists only worked over here and let go, kept between uses: the deals read every item in the book.)
local sorting, sighted = {}, {}
local scratch = { days = {}, prices = {}, counts = {} }

local function Middle(list)
	local sorted = sorting
	wipe(sorted)
	for i, v in ipairs(list) do sorted[i] = v end
	table.sort(sorted)
	local n = #sorted
	if n == 0 then return nil end
	if n % 2 == 1 then return sorted[(n + 1) / 2] end
	return math.floor((sorted[n / 2] + sorted[n / 2 + 1]) / 2 + 0.5)
end

-- item: the one item seen; nil: the book as a whole.
local function Changed(item)
	stamp = stamp + 1
	if item then
		views[item] = nil
		touched[item] = true
		local at = moved.at
		if at[item] == nil then
			moved.n = moved.n + 1
			if moved.n > K.VIEWS then
				wipe(at)
				moved.n, moved.epoch = 1, moved.epoch + 1
			end
		end
		at[item] = stamp
	else
		whole = whole + 1
		wipe(views)
		made = 0
		wipe(touched)
		wipe(moved.at)
		moved.n, moved.epoch = 0, moved.epoch + 1
	end
end

-- How many times prices have changed: what others keep is good while this holds still.
function B.Stamp() return stamp end

-- The same of one item's price: it moves only when that item is seen, or the book or the market changes as a whole.
function B.ItemStamp(item)
	return moved.epoch * 4294967296 + (moved.at[item] or 0)
end

local function Today(at) return math.floor((at or time()) / K.DAY) end

-- A sighting's going price, from its listings (each a B.Listing, sorted here, cheapest first): the price at
-- which the cheapest K.GOING of what is listed is gone. nil: no listings.
-- A listing as one number, its price and how many packed together (B.Listing): a whole scan reads tens of thousands,
-- and a table each was most of its memory. Packed so, they sort by price as they are.
B.PACK = 1048576   -- 2^20: the most a listing may hold, kept under it
function B.Listing(unit, count)
	return unit * B.PACK + math.min(count, B.PACK - 1)
end
function B.Going(listings)
	local n, pack = #listings, B.PACK
	if n == 0 then return nil end
	table.sort(listings)
	local total = 0
	for i = 1, n do total = total + listings[i] % pack end
	local reach, gone = math.max(1, total * K.GOING), 0
	for i = 1, n do
		gone = gone + listings[i] % pack
		if gone >= reach then return math.floor(listings[i] / pack) end
	end
	return math.floor(listings[n] / pack)
end

-- An item's days, oldest first, only the last K.DAYS: four lists (the day, its price, how many sightings it had, the
-- sightings kept). Written "day:sightings:price,...": the newest day keeps its last few sightings ("p/p/p") and its
-- price is their middle; an older day keeps only that middle.
local function Days(d, today)
	local days, prices, counts, kept = {}, {}, {}, {}
	for written, count, list in (d or ""):gmatch("(%d+):(%d+):([%d/]+)") do
		local day = tonumber(written)
		if day > today - K.DAYS then
			local seen = {}
			for p in list:gmatch("%d+") do seen[#seen + 1] = tonumber(p) end
			local i = #days + 1
			days[i], prices[i], counts[i], kept[i] = day, Middle(seen), tonumber(count), seen
		end
	end
	return days, prices, counts, kept
end

-- One more sighting at `price` on `day`: among that day's, or a day of its own in its place.
local function Add(days, prices, counts, kept, day, price)
	for i = #days, 1, -1 do
		if days[i] == day then
			local seen = kept[i]
			seen[#seen + 1] = price
			while #seen > K.SIGHTINGS do table.remove(seen, 1) end
			prices[i], counts[i] = Middle(seen), counts[i] + 1
			return
		elseif days[i] < day then
			table.insert(days, i + 1, day)
			table.insert(prices, i + 1, price)
			table.insert(counts, i + 1, 1)
			table.insert(kept, i + 1, { price })
			return
		end
	end
	table.insert(days, 1, day)
	table.insert(prices, 1, price)
	table.insert(counts, 1, 1)
	table.insert(kept, 1, { price })
end

-- (Written with %.0f: copper past what %d holds stays whole.)
local function Join(days, prices, counts, kept)
	local parts, n = {}, #days
	for i = 1, n do
		local list
		if i == n then
			local s = {}
			for j, p in ipairs(kept[i]) do s[j] = ("%.0f"):format(p) end
			list = table.concat(s, "/")
		else
			list = ("%.0f"):format(prices[i])
		end
		parts[i] = ("%.0f:%.0f:%s"):format(days[i], counts[i], list)
	end
	return table.concat(parts, ",")
end

-- The days with one more sighting, written as Days, Add and Join would write them, by changing only their end: a
-- sighting on the newest day joins it, one on a later day closes it to its middle and opens its own, and days that
-- fell out of the window go from the front. nil: anything else (an earlier day, writing not of this shape), for the
-- whole way. (A scan notes every item: read and written whole, a book of thousands holds the game a moment.)
local function Appended(d, today, price)
	if not d then return nil end
	-- The newest day (after the last comma) and the days before it (from `from` to the comma, kept as written).
	local cut = d:find(",[^,]*$")
	local written, count, list = d:match("^(%d+):(%d+):([%d/]+)$", cut and cut + 1 or 1)
	local day = tonumber(written)
	if not day or day > today or day <= today - K.DAYS then return nil end
	-- Written as Join writes: the days before the newest one price each (nothing but digits, colons and commas in
	-- them), and no number led by a nought.
	local odd = d:find("[^%d:,]")
	if (cut and odd and odd < cut) or d:find("%f[%d]0%d") then return nil end
	-- Days out of the window, oldest first.
	local from = 1
	while cut and from < cut do
		local first = tonumber(d:match("^(%d+):%d+:%d+,", from))
		if not first then return nil end
		if first > today - K.DAYS then break end
		from = d:find(",", from, true) + 1
	end
	local head = (cut and from < cut) and d:sub(from, cut - 1) or ""
	local seen = {}
	for p in list:gmatch("%d+") do seen[#seen + 1] = tonumber(p) end
	local tail
	if day == today then
		seen[#seen + 1] = price
		while #seen > K.SIGHTINGS do table.remove(seen, 1) end
		for j, p in ipairs(seen) do seen[j] = ("%.0f"):format(p) end
		tail = ("%.0f:%.0f:%s"):format(day, tonumber(count) + 1, table.concat(seen, "/"))
	else
		tail = ("%.0f:%.0f:%s,%.0f:%.0f:%s"):format(day, tonumber(count), ("%.0f"):format(Middle(seen)), today, 1,
			("%.0f"):format(price))
	end
	return head ~= "" and (head .. "," .. tail) or tail
end

-- Days' days, prices and sightings, without the sightings kept: an older day's one price is its middle as it is.
-- Written into the lists given (wiped first), else new ones.
-- (Read straight from the digits as Join writes them: the deals read every item in the book, and a piece of text cut
-- out of each is what they made most of. nil: written some other way, for the patterns below.)
local byte = string.byte
local function Digits(d, i)
	local b = byte(d, i)
	if not b or b < 48 or b > 57 then return nil, i end
	local v = 0
	repeat
		v = v * 10 + b - 48
		i = i + 1
		b = byte(d, i)
	until not b or b < 48 or b > 57
	return v, i
end
local COLON, SLASH, COMMA = 58, 47, 44
local function Read(d, today, days, prices, counts)
	local i, n = 1, 0
	if d == "" then return 0 end
	while true do
		local day, count, p
		day, i = Digits(d, i)
		if not day or byte(d, i) ~= COLON then return nil end
		count, i = Digits(d, i + 1)
		if not count or byte(d, i) ~= COLON then return nil end
		local seen = sighted
		wipe(seen)
		repeat
			p, i = Digits(d, i + 1)
			if not p then return nil end
			seen[#seen + 1] = p
		until byte(d, i) ~= SLASH
		if day > today - K.DAYS then
			n = n + 1
			days[n], prices[n], counts[n] = day, #seen > 1 and Middle(seen) or seen[1], count
		end
		local b = byte(d, i)
		if not b then return n end
		if b ~= COMMA then return nil end
		i = i + 1
	end
end

local function Prices(d, today, days, prices, counts)
	days, prices, counts = days or {}, prices or {}, counts or {}
	wipe(days)
	wipe(prices)
	wipe(counts)
	d = d or ""
	if Read(d, today, days, prices, counts) then return days, prices, counts end
	wipe(days)
	wipe(prices)
	wipe(counts)
	local n = 0
	local from = 1
	while true do
		local _, last, written, count, list = d:find("(%d+):(%d+):([%d/]+)", from)
		if not last then break end
		from = last + 1
		local day = tonumber(written)
		if day > today - K.DAYS then
			local price
			if list:find("/", 1, true) then
				local seen = sighted
				wipe(seen)
				local at = 1
				while true do
					local _, stop, p = list:find("(%d+)", at)
					if not stop then break end
					at = stop + 1
					seen[#seen + 1] = tonumber(p)
				end
				price = Middle(seen)
			else
				price = tonumber(list)
			end
			n = n + 1
			days[n], prices[n], counts[n] = day, price, tonumber(count)
		end
	end
	return days, prices, counts
end

-- The market from the days: recent days and days seen more often count most; a day far off the rest is left out.
local function Worth(days, prices, counts, today)
	local n = #days
	if n == 0 then return nil end
	local low, high = 0, math.huge
	if n >= 3 then
		local middle = Middle(prices)
		low, high = middle / K.FAR, middle * K.FAR
	end
	local sum, weight = 0, 0
	for i = 1, n do
		local p = prices[i]
		if p >= low and p <= high then
			local w = 0.5 ^ (math.max(0, today - days[i]) / K.HALF) * (1 - 0.5 ^ counts[i])
			sum, weight = sum + p * w, weight + w
		end
	end
	return math.floor(sum / weight + 0.5)
end

-- One sighting of an item: its lowest unit price (nil: nobody lists one), how many, in how many listings, its going
-- price (the lowest unless told), when.
local function Note(items, item, unit, quantity, listings, going, at)
	local entry = items[item]
	if not entry then
		entry = {}
		items[item] = entry
	end
	entry.q, entry.n = quantity or 0, listings or 0
	if unit then
		going = going or unit
		entry.u, entry.p = unit, going
		local today = Today(at)
		local d = Appended(entry.d, today, going)
		if not d then
			local days, prices, counts, kept = Days(entry.d, today)
			Add(days, prices, counts, kept, today, going)
			d = Join(days, prices, counts, kept)
		end
		entry.d = d
	end
	entry.at = at
end

local gained = 0   -- items that came to have a price since the book was last changed as a whole
function B.Seen(item, unit, quantity, listings, going)
	local market = Market(true)
	if not market then return end
	local was = market.items[item]
	if unit and not (was and was.u) then gained = gained + 1 end
	Note(market.items, item, unit, quantity, listings, going, time())
	Changed(item)
	ns.Fire("price", item)
end

-- When the whole auction house was last scanned on your market, by you or anyone whose prices came.
function B.ScannedAt()
	local market = Market()
	local own = market and market.at
	local block = B.Key() and ns.shared and ns.shared[B.Key()]
	local theirs = block and block.at
	if own and theirs then return math.max(own, theirs) end
	return own or theirs
end

-- An entry's market and how many of your own days it is from, worked out again only when its days, the day or the
-- other player's sighting folded in change (prices change a search at a time; the rest stand).
local worked = setmetatable({}, { __mode = "k" })
-- keep false: worked out and not kept (the deals weigh every item; only those asked for are kept).
local function Worked(own, newer, today, keep)
	local w = worked[own]
	local at = newer and newer.at or 0
	if w and w.d == own.d and w.today == today and w.at == at then return w.market, w.days end
	-- (After a scan every item is read again here, for the deals: the sightings kept only when another's is added.)
	local days, prices, counts, kept
	if newer and newer.m then
		days, prices, counts, kept = Days(own.d, today)
	else
		days, prices, counts = Prices(own.d, today, scratch.days, scratch.prices, scratch.counts)
	end
	local mine = #days
	if newer and newer.m then Add(days, prices, counts, kept, Today(newer.at), newer.m) end
	local market = Worth(days, prices, counts, today) or own.p or own.u
	if keep == false then return market, mine end
	if w then
		w.d, w.today, w.at, w.market, w.days = own.d, today, at, market, mine
	else
		worked[own] = { d = own.d, today = today, at = at, market = market, days = mine }
	end
	return market, mine
end

-- A whole scan: results[item] = { u, q, n, p (going) }. Whatever the book had that the scan didn't find is listed by
-- nobody now. Noted a few hundred items a frame (Scan.lua): B.Scanning(results, at) begins it on the market open now
-- (nil: none), and B.Noting(job, started, budget) notes on until `budget` ms past `started` (none: to the end),
-- giving the count of items once every one is in. Each item's market is worked out as it is noted, so the deals,
-- which read every item after a scan, find them ready.
function B.Scanning(results, at)
	local market = Market(true)
	if not market then return nil end
	return { results = results, at = at or time(), market = market, count = 0 }
end

function B.Noting(job, started, budget)
	local items, at, today = job.market.items, job.at, Today(job.at)
	local item, r = next(job.results, job.last)
	while item do
		Note(items, item, r.u, r.q, r.n, r.p, at)
		local entry = items[item]
		if entry.u then Worked(entry, nil, today) end
		job.count, job.last = job.count + 1, item
		if budget and debugprofilestop() - started > budget then return nil end
		item, r = next(job.results, item)
	end
	for each, entry in pairs(items) do
		if not job.results[each] then entry.q, entry.n, entry.at = 0, 0, at end
	end
	job.market.at = at
	Changed()
	return job.count
end

-- A whole scan into the book at once.
function B.Scanned(results, at)
	local job = B.Scanning(results, at)
	return job and B.Noting(job) or 0
end

function B.Price(item)
	local key = B.Key()
	local view, today = views[item], Today()
	if view and view.key == key and view.today == today then return view.price end
	local market = Market()
	local own = market and market.items[item]
	local their = Shared()[item]
	local price
	if own and own.u then
		-- Theirs newer: their listing for now, their market one more sighting on its day.
		local newer = their and their.at > (own.at or 0) and their or nil
		local worth, days = Worked(own, newer, today)
		local now = newer or own
		price = { unit = now.u, quantity = now.q or 0, listings = now.n or 0, at = now.at, market = worth,
			going = own.p or own.u, days = days, shared = newer ~= nil }
	elseif their then
		price = { unit = their.u, quantity = their.q, listings = their.n, at = their.at, market = their.m, days = 0, shared = true }
	end
	if view then
		view.key, view.today, view.price = key, today, price
	else
		-- (Answers kept for so many items at most: past that all are let go, and asked again as they are wanted.)
		made = made + 1
		if made > K.VIEWS then
			wipe(views)
			made = 1
		end
		views[item] = { key = key, today = today, price = price }
	end
	return price
end

-- What a price is from, in a few words: "6 days of scans", "one day of scans", "other players' scans".
function B.Basis(price)
	if not price then return nil end
	local days = price.days or 0
	if days == 0 then return "other players' scans" end
	if days == 1 then return "one day of scans" end
	return ("%d days of scans"):format(days)
end

-- An item's going price day by day on your market (each day's middle), oldest first, or nil. Read again only when its
-- days or the day change: a list draws one a row. Read it, don't change it.
local histories = setmetatable({}, { __mode = "k" })   -- entry -> { d, u, q, today, prices, trend }
function B.History(item)
	local market = Market()
	local entry = market and market.items[item]
	if not (entry and entry.d) then return nil end
	local today = Today()
	local h = histories[entry]
	if not (h and h.d == entry.d and h.today == today) then
		local _, prices = Prices(entry.d, today, scratch.days, {}, scratch.counts)
		h = { d = entry.d, today = today, prices = #prices > 0 and prices or nil }
		histories[entry] = h
	end
	return h.prices
end

local function NearPrice(a, b)
	if not (a and b) then return false end
	if a == b then return true end
	return math.abs(a - b) <= math.max(1, math.max(a, b) * 0.012)
end

-- Zero-allocation reader of every past day's middle plus balanced intra-day turning points on the newest day.
local function ReadTrend(d, today, out)
	wipe(out)
	if not d or d == "" then return 0 end
	local i, n = 1, 0
	while true do
		local day, count, p
		day, i = Digits(d, i)
		if not day or byte(d, i) ~= COLON then return nil end
		count, i = Digits(d, i + 1)
		if not count or byte(d, i) ~= COLON then return nil end
		local seen = sighted
		wipe(seen)
		repeat
			p, i = Digits(d, i + 1)
			if not p then return nil end
			seen[#seen + 1] = p
		until byte(d, i) ~= SLASH
		local b = byte(d, i)
		local isLast = (b == nil)
		if day > today - K.DAYS then
			local sn = #seen
			if isLast then
				if n == 0 then
					-- Single-day history: keep distinct consecutive intra-day sightings (or 2 flat endpoints).
					for j = 1, sn do
						if n == 0 or seen[j] ~= out[n] then
							n = n + 1
							out[n] = seen[j]
						end
					end
					if n == 1 and sn >= 2 then
						n = 2
						out[2] = seen[sn]
					end
				elseif n == 1 and sn >= 2 then
					-- Two-day history: include today's opening/extremum only when distinct so today doesn't squash day 1.
					local firstP, lastP = seen[1], seen[sn]
					local minP, maxP, minJ, maxJ = firstP, firstP, 1, 1
					for j = 2, sn do
						local v = seen[j]
						if v < minP then minP, minJ = v, j end
						if v > maxP then maxP, maxJ = v, j end
					end
					if not NearPrice(firstP, lastP) then
						n = n + 1
						out[n] = firstP
					end
					local extP = (math.abs(maxP - lastP) >= math.abs(minP - lastP)) and maxP or minP
					local extJ = (extP == maxP) and maxJ or minJ
					if extJ > 1 and extJ < sn and not NearPrice(extP, firstP) and not NearPrice(extP, lastP) then
						n = n + 1
						out[n] = extP
					end
					n = n + 1
					out[n] = lastP
				else
					-- 3+ days: daily middle, plus latest intra-day move only if meaningfully different.
					local midP = sn > 1 and Middle(seen) or seen[1]
					n = n + 1
					out[n] = midP
					if sn > 1 and not NearPrice(seen[sn], midP) then
						n = n + 1
						out[n] = seen[sn]
					end
				end
			else
				n = n + 1
				out[n] = sn > 1 and Middle(seen) or seen[1]
			end
		end
		if isLast then return n end
		if b ~= COMMA then return nil end
		i = i + 1
	end
end

-- Balanced trend points for row sparklines: every past day's going price, deduplicated intra-day turns on the newest
-- day, and the live lowest buyout when active and distinct. Zero per-frame table allocations.
local trendView = {}
function B.Trend(item, liveUnit)
	local market = Market()
	local entry = market and market.items[item]
	if not (entry and entry.d) then return nil end
	local today = Today()
	local h = histories[entry]
	if not (h and h.d == entry.d and h.today == today) then
		local _, prices = Prices(entry.d, today, scratch.days, {}, scratch.counts)
		h = { d = entry.d, today = today, prices = #prices > 0 and prices or nil }
		histories[entry] = h
	end
	local base = h.baseTrend
	if not base then
		base = {}
		if not ReadTrend(entry.d, today, base) then
			wipe(base)
			local days, prices, _, kept = Days(entry.d, today)
			local dn = #days
			for idx = 1, dn - 1 do base[#base + 1] = prices[idx] end
			if dn >= 1 then
				local seen = kept[dn] or { prices[dn] }
				if dn == 1 then
					for j = 1, #seen do
						if #base == 0 or seen[j] ~= base[#base] then base[#base + 1] = seen[j] end
					end
					if #base == 1 and #seen >= 2 then base[2] = seen[#seen] end
				else
					base[#base + 1] = prices[dn]
					if #seen > 1 and not NearPrice(seen[#seen], prices[dn]) then
						base[#base + 1] = seen[#seen]
					end
				end
			end
		end
		h.baseTrend = base
	end
	local u = liveUnit or ((entry.q or 0) > 0 and entry.u or nil)
	local bn = #base
	if u and u > 0 and bn >= 1 and not NearPrice(base[bn], u) then
		wipe(trendView)
		for idx = 1, bn do trendView[idx] = base[idx] end
		trendView[bn + 1] = u
		return trendView
	end
	return bn >= 2 and base or nil
end

local fmtDate = date or (os and os.date)
local function DayLabel(day, today, compact)
	local ago = today - day
	if ago <= 0 then return "Today" end
	if ago == 1 then return compact and "Yest" or "Yesterday" end
	if fmtDate then
		local ok, text = pcall(fmtDate, "%b %d", day * K.DAY + 43200)
		if ok and type(text) == "string" then
			return (text:gsub(" 0", " "))
		end
	end
	return compact and (ago .. "d") or (ago .. " days ago")
end

-- Pooled dated price series for the picked item's inspector chart: cached across redraws so tab switches and refreshes
-- allocate zero tables when the picked item's data has not changed.
local seriesCache = { points = {}, pool = {}, result = {}, dedupP = {}, dedupJ = {}, cum = {} }
local function SeriesPoint(idx)
	local pt = seriesCache.pool[idx]
	if not pt then
		pt = {}
		seriesCache.pool[idx] = pt
	end
	return pt
end

function B.Series(item, liveUnit)
	local market = Market()
	local entry = market and market.items[item]
	if not (entry and entry.d) then return nil end
	local today = Today()
	local priceInfo = B.Price(item)
	local mkt = priceInfo and priceInfo.market or nil
	local now = liveUnit or ((entry.q or 0) > 0 and entry.u or nil)
	if seriesCache.entry == entry and seriesCache.d == entry.d and seriesCache.today == today
		and seriesCache.now == now and seriesCache.mkt == mkt then
		return seriesCache.result
	end

	local days, prices, counts, kept = Days(entry.d, today)
	local n = #days
	if n == 0 then return nil end

	local points = seriesCache.points
	wipe(points)
	local used, totalScans = 0, 0
	for i = 1, n - 1 do
		local day, c = days[i], counts[i] or 1
		totalScans = totalScans + c
		used = used + 1
		local pt = SeriesPoint(used)
		pt.rawX, pt.price, pt.scans, pt.day, pt.kind = day, prices[i], c, day, "day"
		pt.short, pt.when = DayLabel(day, today, true), DayLabel(day, today, false)
		points[used] = pt
	end

	local lastDay, lastCount, lastSeen = days[n], counts[n] or 1, kept[n] or { prices[n] }
	totalScans = totalScans + lastCount
	local m = #lastSeen
	if m > 1 then
		local dp, dj = seriesCache.dedupP, seriesCache.dedupJ
		wipe(dp)
		wipe(dj)
		if n == 1 then
			-- Single-day chart: keep every price change today, or 2 endpoints if steady across multiple scans.
			for j = 1, m do
				local v = lastSeen[j]
				if #dp == 0 or v ~= dp[#dp] then
					dp[#dp + 1], dj[#dj + 1] = v, j
				else
					dj[#dj] = j
				end
			end
			if #dp == 1 then
				dp[1], dj[1] = lastSeen[1], 1
				dp[2], dj[2] = lastSeen[m], m
			end
		else
			-- Multi-day chart: collapse redundant/near-identical intra-day scans to at most 3 key turning points
			-- (today's open, today's peak/trough if distinct, and today's latest) so dots never clump.
			local firstP, lastP = lastSeen[1], lastSeen[m]
			local minP, maxP, minJ, maxJ = firstP, firstP, 1, 1
			for j = 2, m do
				local v = lastSeen[j]
				if v < minP then minP, minJ = v, j end
				if v > maxP then maxP, maxJ = v, j end
			end
			if not NearPrice(firstP, lastP) then
				dp[#dp + 1], dj[#dj + 1] = firstP, 1
			end
			local extP = (math.abs(maxP - lastP) >= math.abs(minP - lastP)) and maxP or minP
			local extJ = (extP == maxP) and maxJ or minJ
			if extJ > 1 and extJ < m and not NearPrice(extP, firstP) and not NearPrice(extP, lastP) then
				dp[#dp + 1], dj[#dj + 1] = extP, extJ
			end
			dp[#dp + 1], dj[#dj + 1] = lastP, m
		end

		local kc = #dp
		local dayWord = DayLabel(lastDay, today, false)
		local dayShort = DayLabel(lastDay, today, true)
		if kc == 1 then
			used = used + 1
			local pt = SeriesPoint(used)
			pt.rawX, pt.price, pt.scans, pt.day, pt.kind = lastDay, prices[n], lastCount, lastDay, "day"
			pt.short, pt.when = dayShort, dayWord
			points[used] = pt
		else
			local span = n == 1 and 1 or 0.55
			for k = 1, kc do
				local frac = (k - kc) / (kc - 1)
				local isLast = k == kc
				local origJ = dj[k]
				used = used + 1
				local pt = SeriesPoint(used)
				pt.rawX = lastDay + frac * span
				pt.price, pt.scans, pt.day = dp[k], isLast and lastCount or 1, lastDay
				pt.kind = isLast and "day" or "sighting"
				pt.short = n == 1 and (k == 1 and "Earlier" or (isLast and "Latest" or ("#" .. origJ)))
					or (isLast and dayShort or nil)
				pt.when = n == 1 and ("%s · sighting %d of %d"):format(dayWord, origJ, m)
					or (isLast and dayWord or ("%s · earlier (%d/%d)"):format(dayWord, origJ, m))
				points[used] = pt
			end
		end
	else
		used = used + 1
		local pt = SeriesPoint(used)
		pt.rawX, pt.price, pt.scans, pt.day, pt.kind = lastDay, prices[n], lastCount, lastDay, "day"
		pt.short, pt.when = DayLabel(lastDay, today, true), DayLabel(lastDay, today, false)
		points[used] = pt
	end

	if now and now > 0 and used >= 1 and not NearPrice(points[used].price, now) then
		local prevX = points[used].rawX
		used = used + 1
		local pt = SeriesPoint(used)
		pt.rawX, pt.price, pt.scans, pt.day, pt.kind = prevX + 0.45, now, entry.n or 1, today, "now"
		pt.short, pt.when = "Now", "Lowest live listing"
		points[used] = pt
	end

	-- Sub-linear gap compression: consecutive daily scans space evenly, multi-day gaps read wider without ever
	-- squashing intra-day or recent observations into a cramped corner.
	local cum = seriesCache.cum
	cum[1] = 0
	for idx = 2, used do
		local dt = math.max(0.25, points[idx].rawX - points[idx - 1].rawX)
		cum[idx] = cum[idx - 1] + math.min(1.9, math.max(0.68, dt ^ 0.42))
	end
	local totalStep = cum[used] or 0

	local low, high = math.huge, 0
	local lowWhen, highWhen, lowIdx, highIdx = nil, nil, 1, 1
	for idx = 1, used do
		local pt = points[idx]
		pt.t = (used > 1 and totalStep > 1e-6) and (cum[idx] / totalStep) or 0.5
		if pt.price < low then low, lowWhen, lowIdx = pt.price, pt.when, idx end
		if pt.price >= high then high, highWhen, highIdx = pt.price, pt.when, idx end
	end

	local res = seriesCache.result
	res.stamp = (res.stamp or 0) + 1
	res.points, res.days, res.scans = points, n, totalScans
	res.low, res.high, res.lowWhen, res.highWhen = low, high, lowWhen, highWhen
	res.lowIdx, res.highIdx = lowIdx, highIdx
	res.market, res.now = mkt or prices[n], now
	seriesCache.entry, seriesCache.d, seriesCache.today, seriesCache.now, seriesCache.mkt = entry, entry.d, today, now, mkt
	return res
end

-- What is listed under its market now on your market, the best first: { { item, unit, market, quantity, off } }
-- (off: the share under the market), at most `most`, none less than `least` under (0.1 unless told). Kept item by
-- item: a search weighs again only what it saw. The list and its deals are kept and written over: read them, don't
-- keep them.
local deals = { set = {}, list = {} }   -- set: item -> its deal, of every item under its market by `least`
local function Better(a, b)
	if a.off ~= b.off then return a.off > b.off end
	return a.item < b.item
end
-- (As B.Price says it, without keeping an answer for every item in the book: an item another's newer sighting
-- stands for is never a deal.)
local function Weigh(market, item, least, today, theirs)
	local set = deals.set
	local entry = market.items[item]
	local off, worth
	if entry and entry.u and (entry.q or 0) > 0 then
		local their = theirs[item]
		if not (their and their.at > (entry.at or 0)) then
			worth = Worked(entry, nil, today, false)
			off = worth > 0 and 1 - entry.u / worth
		end
	end
	if not (off and off >= least) then
		set[item] = nil
		return
	end
	local deal = set[item]
	if not deal then
		deal = { item = item }
		set[item] = deal
	end
	deal.unit, deal.market, deal.quantity, deal.off = entry.u, worth, entry.q or 0, off
end
function B.Deals(most, least)
	least, most = least or 0.1, most or 50
	local k = B.Key()
	local market = Market()
	local set, list = deals.set, deals.list
	local today = Today()
	if deals.whole ~= whole or deals.key ~= k or deals.least ~= least or deals.today ~= today then
		deals.whole, deals.key, deals.least, deals.today = whole, k, least, today
		wipe(set)
		wipe(touched)
		local theirs = Shared()
		for item in pairs(market and market.items or {}) do Weigh(market, item, least, today, theirs) end
	elseif next(touched) then
		local theirs = Shared()
		for item in pairs(touched) do
			if market then Weigh(market, item, least, today, theirs) else set[item] = nil end
		end
		wipe(touched)
	elseif deals.most == most then
		return list
	end
	deals.most = most
	wipe(list)
	for _, deal in pairs(set) do list[#list + 1] = deal end
	table.sort(list, Better)
	for i = #list, most + 1, -1 do list[i] = nil end
	return list
end

-- How many items the book has a price for on your market.
local counted = {}
function B.Count()
	local k = B.Key()
	if counted.whole == whole and counted.gained == gained and counted.key == k then return counted.n end
	local seen = {}
	local market = Market()
	for item, entry in pairs(market and market.items or {}) do
		if entry.u then seen[item] = true end
	end
	for item in pairs(Shared()) do seen[item] = true end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	counted.whole, counted.gained, counted.key, counted.n = whole, gained, k, n
	return n
end

-- Your own prices to send in: "2|item:unit:quantity:listings:at:going,..." (only numbers), newest of each.
function B.Pack(k)
	local market = T.db.markets[k]
	if not market then return nil end
	local since, parts = time() - K.SEND, {}
	for item, entry in pairs(market.items) do
		if entry.u and entry.at and entry.at >= since then
			parts[#parts + 1] = ("%d:%.0f:%d:%d:%d:%.0f"):format(item, entry.u, entry.q or 0, entry.n or 0, entry.at, entry.p or entry.u)
		end
	end
	if #parts == 0 then return nil end
	table.sort(parts)
	return K.PACKED .. "|" .. table.concat(parts, ",")
end

function B.Text(copper)
	copper = math.floor((copper or 0) + 0.5)
	if copper >= COPPER_PER_GOLD then copper = copper - copper % COPPER_PER_SILVER end
	return UI.Money(copper, true)
end

B.Age = UI.Ago

-- At login: what is old is let go, and a book from before days were kept takes its last few prices' middle as the
-- day it was last seen. As you log out: your prices packed for the companion app.
function B.Start()
	local since = time() - K.FORGET
	for _, market in pairs(T.db.markets) do
		for item, entry in pairs(market.items or {}) do
			if not entry.at or entry.at < since then
				market.items[item] = nil
			elseif entry.h then
				local middle = Middle(entry.h)
				if middle and not entry.d then entry.d = Join({ Today(entry.at) }, { middle }, { #entry.h }, { entry.h }) end
				entry.p, entry.h = entry.p or entry.u, nil
			end
		end
	end
	Changed()
	if Shy.Memory then
		Shy.Memory.Cache("auction: prices", function()
			wipe(views)
			wipe(deals.set)
			wipe(deals.list)
			deals.whole = nil
		end, function()
			local n = 0
			for _ in pairs(views) do n = n + 1 end
			return n
		end)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function()
	wipe(T.db.share)
	for k in pairs(T.db.markets) do T.db.share[k] = B.Pack(k) end
end)
