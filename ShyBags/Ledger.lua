-- Each character's gold: every change with where it came from or went, daily balances, and what earned the most.
-- Mail.lua books the gold taken from letters. OnMoney books every other change, by which window was open.
--   character.ledger      = { "when;kind;gold;what;count;deposit;cut;who", ... }  oldest first, newest 500
--   character.totals      = { sale, mail, deposit, cut, sales }                   all time (mail and AH sales)
--   character.days        = { ["YYYYMMDD"] = { sale, mail } }                     last 31 days
--   character.history     = { ["YYYYMMDD"] = copper }                             closing gold balance, last 90 days
--   character.flow        = { ["YYYYMMDD"] = { ["+kind"] = c, ["-kind"] = c } }   by day and kind, last 90 days
--   character.flowAll     = { ["+kind"] = c, ["-kind"] = c }                      by kind, all time
--   character.profitItems = { [name] = { gold, count, last, id } }                top 200 earning items
-- Gold sent between your characters and refunds for outbid auctions are in the ledger, but not in income or spending.

local ADDON, ns = ...

local Ledger = {}
ns.Ledger = Ledger

local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local insert, remove, sort, concat = table.insert, table.remove, table.sort, table.concat
local tonumber, tostring, pairs, ipairs = tonumber, tostring, pairs, ipairs

local KEEP, DAYS, HISTORY_DAYS = 500, 31, 90
local MAX_ITEMS, TRIM_ITEMS = 200, 220
local MADE = { sale = true, mail = true }
local EXCLUDED = { transfer = true, refund = true }
local NONE = {}

local KIND_LABEL = {
	sale = "Auctions",
	buy = "Auction House",
	quest = "Quests",
	loot = "Loot",
	vendor = "Vendor",
	repair = "Repairs",
	mail = "Mail",
	train = "Training",
	flight = "Flights",
	trade = "Trade",
	transfer = "Alt transfer",
	refund = "AH refund",
	other = "Other",
}
Ledger.KINDS = KIND_LABEL

function Ledger.Label(kind)
	return KIND_LABEL[kind] or "Other"
end

-- Returns the local date as YYYYMMDD. The last answer is kept, since the same time is often asked again.
local lastDateAt, lastDateKey
local function Day(when)
	if when == lastDateAt then return lastDateKey end
	local key = date("%Y%m%d", when)
	lastDateAt, lastDateKey = when, key
	return key
end

local function Plain(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

-- Query results are kept until the data (`version`) or the day changes. Callers must not change them.
local version = 0
local cache = { stamp = -1, day = nil, by = {}, n = 0, MOST = 64 }
if Shy.Memory then
	Shy.Memory.Cache("bags: gold ledger queries", function()
		wipe(cache.by)
		cache.n = 0
		cache.stamp = -1
	end, function() return cache.n end)
end

local function CacheGet(key)
	local today = Day(ns.Now())
	if cache.stamp ~= version or cache.day ~= today then
		wipe(cache.by)
		cache.n = 0
		cache.stamp = version
		cache.day = today
		return nil
	end
	return cache.by[key]
end

local function CacheSet(key, val)
	if cache.n >= cache.MOST then
		wipe(cache.by)
		cache.n = 0
	end
	if cache.by[key] == nil then cache.n = cache.n + 1 end
	cache.by[key] = val
	return val
end

function Ledger.Version()
	return version
end

local function TrimDays(c)
	local oldest = Day(ns.Now() - DAYS * 86400)
	for key in pairs(c.days) do
		if key < oldest then c.days[key] = nil end
	end
end

local function TrimHistory(c)
	local oldest = Day(ns.Now() - (HISTORY_DAYS - 1) * 86400)
	if c.history then
		for key in pairs(c.history) do
			if key < oldest then c.history[key] = nil end
		end
	end
	if c.flow then
		for key in pairs(c.flow) do
			if key < oldest then c.flow[key] = nil end
		end
	end
end

-- Older versions saved only totals and days. Fills flow and flowAll from those, once.
local function SeedFlow(c)
	if c.flowAll then return end
	local all = {}
	if c.totals then
		if (c.totals.sale or 0) > 0 then all["+sale"] = c.totals.sale end
		if (c.totals.mail or 0) > 0 then all["+mail"] = c.totals.mail end
	end
	c.flowAll = all
	if c.days and not c.flow then
		local flow = {}
		for key, d in pairs(c.days) do
			local row
			if (d.sale or 0) > 0 then
				row = row or {}
				row["+sale"] = d.sale
			end
			if (d.mail or 0) > 0 then
				row = row or {}
				row["+mail"] = d.mail
			end
			if row then flow[key] = row end
		end
		c.flow = flow
	end
end

local itemTrimScratch = {}
local function TrimProfitItems(items)
	local n = 0
	for name in pairs(items) do
		n = n + 1
		itemTrimScratch[n] = name
	end
	if n <= TRIM_ITEMS then
		for i = 1, n do itemTrimScratch[i] = nil end
		return
	end
	for i = n + 1, #itemTrimScratch do itemTrimScratch[i] = nil end
	sort(itemTrimScratch, function(a, b)
		local ia, ib = items[a], items[b]
		local ga, gb = ia and ia.gold or 0, ib and ib.gold or 0
		if ga ~= gb then return ga > gb end
		local la, lb = ia and ia.last or 0, ib and ib.last or 0
		if la ~= lb then return la > lb end
		return a < b
	end)
	for i = MAX_ITEMS + 1, n do
		items[itemTrimScratch[i]] = nil
	end
	for i = 1, n do itemTrimScratch[i] = nil end
end

local function ResolveItemID(c, name)
	if not name or name == "" then return nil end
	local existing = c.profitItems and c.profitItems[name]
	if existing and existing.id then return existing.id end
	local Store = ns.Store
	if Store then
		if c.auctions then
			for _, a in ipairs(c.auctions) do
				local id = a.item and Store.ItemID(a.item)
				if id then
					local _, _, _, plain = Store.Fact(id)
					if plain == name then return id end
				end
			end
		end
		if Store.FindByName then
			local id = Store.FindByName(name)
			if id then return id end
		end
	end
	return nil
end

local function RecordFlow(c, dayKey, kind, gold)
	if EXCLUDED[kind] or gold == 0 then return end
	SeedFlow(c)
	c.flow = c.flow or {}
	local isNew = c.flow[dayKey] == nil
	local row = c.flow[dayKey]
	if not row then
		row = {}
		c.flow[dayKey] = row
	end
	local key = (gold > 0 and "+" or "-") .. kind
	local mag = gold > 0 and gold or -gold
	row[key] = (row[key] or 0) + mag
	c.flowAll[key] = (c.flowAll[key] or 0) + mag
	if isNew then TrimHistory(c) end
end

function Ledger.RecordSnapshot(c, copper)
	if not c or type(copper) ~= "number" or issecretvalue(copper) then return end
	local dayKey = Day(ns.Now())
	c.history = c.history or {}
	local isNew = c.history[dayKey] == nil
	if c.history[dayKey] == copper then return end
	c.history[dayKey] = copper
	if isNew then TrimHistory(c) end
	version = version + 1
end

-- Mail gold reaches both Mail.lua and SHY_MONEY, in either order. These lists keep it from being booked twice.
local MAIL_TTL = 5        -- seconds
local expectedMail = {}   -- { { gold, ret, at }, ... }   taken from a letter, SHY_MONEY not seen yet
local bookedMail = {}     -- { { gold, at }, ... }        booked by Mail.lua
local pendingSend = nil   -- { to, subj, money, isAlt, at }

local function Prune(list, now)
	local n = #list
	if n == 0 then return end
	local w = 0
	for i = 1, n do
		if now - list[i].at <= MAIL_TTL then
			w = w + 1
			if w ~= i then list[w] = list[i] end
		end
	end
	for i = w + 1, n do list[i] = nil end
end

function Ledger.ExpectMail(gold, returned)
	if type(gold) ~= "number" or gold <= 0 then return end
	local now = GetTime()
	Prune(expectedMail, now)
	expectedMail[#expectedMail + 1] = { gold = gold, ret = returned and true or false, at = now }
end

function Ledger.CancelMail(gold)
	if type(gold) ~= "number" or gold <= 0 then return end
	for i = #expectedMail, 1, -1 do
		if expectedMail[i].gold == gold then
			remove(expectedMail, i)
			return
		end
	end
end

function Ledger.ExpectSend(to, subj, money, isAlt)
	pendingSend = { to = to or "", subj = subj or "", money = money or 0, isAlt = isAlt and true or false, at = GetTime() }
end

function Ledger.ClearSend()
	pendingSend = nil
end

local function ConsumeMailList(list, delta)
	local now = GetTime()
	Prune(list, now)
	local n = #list
	if n == 0 then return false end
	for i = 1, n do
		if list[i].gold == delta then
			remove(list, i)
			return true
		end
	end
	-- Opening all mail can pay several letters in one money change.
	local sum = 0
	for i = 1, n do
		sum = sum + list[i].gold
		if sum == delta then
			for _ = 1, i do remove(list, 1) end
			return true
		end
	end
	return false
end

local MAIL_KINDS = { sale = true, mail = true, refund = true, transfer = true }
local lineParts = { 0, "", 0, "", 1, 0, 0, "" }
local inAutoBook = false

function Ledger.Book(c, kind, gold, what, count, deposit, cut, who, itemID)
	if not c or type(gold) ~= "number" or issecretvalue(gold) then return end
	local now = ns.Now()
	local dayKey = Day(now)
	c.ledger = c.ledger or {}
	c.totals = c.totals or { sale = 0, mail = 0, deposit = 0, cut = 0, sales = 0 }
	c.days = c.days or {}
	-- Only names can contain the separator.
	lineParts[1] = now
	lineParts[2] = kind
	lineParts[3] = gold
	lineParts[4] = (tostring(what or ""):gsub(";", ","))
	lineParts[5] = count or 1
	lineParts[6] = deposit or 0
	lineParts[7] = cut or 0
	lineParts[8] = (tostring(who or ""):gsub(";", ","))
	insert(c.ledger, concat(lineParts, ";", 1, 8))
	while #c.ledger > KEEP do remove(c.ledger, 1) end
	if MADE[kind] and gold > 0 then
		c.totals[kind] = (c.totals[kind] or 0) + gold
		local isNewDay = c.days[dayKey] == nil
		local day = c.days[dayKey] or { sale = 0, mail = 0 }
		c.days[dayKey] = day
		day[kind] = day[kind] + gold
		if isNewDay then TrimDays(c) end
	end
	if kind == "sale" and gold > 0 then
		c.totals.sales = c.totals.sales + 1
		c.totals.deposit = c.totals.deposit + (deposit or 0)
		c.totals.cut = c.totals.cut + (cut or 0)
		local itemName = lineParts[4]
		if itemName ~= "" then
			c.profitItems = c.profitItems or {}
			local rec = c.profitItems[itemName]
			local id = itemID or ResolveItemID(c, itemName)
			if rec then
				rec.gold = rec.gold + gold
				rec.count = rec.count + (count or 1)
				rec.last = now
				if id and not rec.id then rec.id = id end
			else
				c.profitItems[itemName] = { gold = gold, count = count or 1, last = now, id = id }
				TrimProfitItems(c.profitItems)
			end
		end
	end
	RecordFlow(c, dayKey, kind, gold)
	-- Booked by Mail.lua. If SHY_MONEY comes after it, OnMoney skips that amount.
	if not inAutoBook and gold > 0 and MAIL_KINDS[kind] and ns.Mail and ns.Mail.IsOpen and ns.Mail.IsOpen() then
		local t = GetTime()
		Prune(bookedMail, t)
		bookedMail[#bookedMail + 1] = { gold = gold, at = t }
	end
	version = version + 1
	Shy:Fire("SHY_BAGS_SCANNED", ns.Store.Guid(), "ledger")
end

-- Gold from sales and from mail over the last `days`. nil means all time.
function Ledger.Made(c, days)
	if not c.totals then return 0, 0 end
	if not days then return c.totals.sale or 0, c.totals.mail or 0 end
	local sale, mail = 0, 0
	local oldest = Day(ns.Now() - (days - 1) * 86400)
	for key, day in pairs(c.days or NONE) do
		if key >= oldest then
			sale, mail = sale + day.sale, mail + day.mail
		end
	end
	return sale, mail
end

local function ParseLine(line)
	local when, kind, gold, what, count, deposit, cut, who = line:match("^(%d+);(%a+);(%-?%d+);([^;]*);(%d+);(%d+);(%d+);(.*)$")
	if not when then return nil end
	return tonumber(when), kind, tonumber(gold), what, tonumber(count), tonumber(deposit), tonumber(cut), who
end

function Ledger.Recent(c, n)
	local out = {}
	local list = c.ledger or NONE
	for i = #list, max(1, #list - (n or KEEP) + 1), -1 do
		local when, kind, gold, what, count, deposit, cut, who = ParseLine(list[i])
		if when then
			out[#out + 1] = { when = when, kind = kind, gold = gold, what = what, count = count,
				deposit = deposit, cut = cut, who = who }
		end
	end
	return out
end

-- Gold in the mailbox, and gold from sold auctions not yet paid.
function Ledger.Waiting(c)
	local mail, auctions = 0, 0
	for _, row in ipairs(c.mail and c.mail.rows or NONE) do mail = mail + (row.money or 0) end
	for _, auction in ipairs(c.auctions or NONE) do
		if auction.sold then auctions = auctions + (auction.buyout or auction.bid or 0) end
	end
	return mail, auctions
end

---------------------------------------------------------------------------
-- Queries for the Ledger window. `scope` is a character's guid, or "all". `days` nil means all time.
---------------------------------------------------------------------------

local function ScopeChars(scope)
	local Store = ns.Store
	if scope and scope ~= "all" then
		local c = Store.Char(scope)
		if not c then return {} end
		return { { guid = scope, char = c } }
	end
	local out = {}
	for _, entry in ipairs(Store.List()) do
		if not entry.char.skip then out[#out + 1] = entry end
	end
	return out
end

local function Noon(ts)
	local t = date("*t", ts)
	t.hour, t.min, t.sec = 12, 0, 0
	return time(t)
end

local function DayTimestamp(key)
	local y, m, d = key:match("^(%d%d%d%d)(%d%d)(%d%d)$")
	if not y then return nil end
	return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
end

local function ShortDate(ts, isToday)
	if isToday then return "Today" end
	return (date("%b %d", ts):gsub(" 0", " "))
end

-- Returns { { day, label, gold, delta } }, one per day, oldest first, 90 days at most. On days you didn't play a
-- character, its last known balance counts.
function Ledger.History(scope, days)
	local key = "H:" .. tostring(scope or "all") .. ":" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local chars = ScopeChars(scope)
	local now = ns.Now()
	local todayNoon = Noon(now)
	local todayKey = Day(todayNoon)

	local series = {}
	local earliestKey = todayKey
	for idx, entry in ipairs(chars) do
		local c = entry.char
		local keys, vals = {}, {}
		if c.history and next(c.history) ~= nil then
			for dKey, copper in pairs(c.history) do
				keys[#keys + 1] = dKey
				vals[dKey] = copper
			end
			if c.money ~= nil and vals[todayKey] == nil then
				keys[#keys + 1] = todayKey
				vals[todayKey] = c.money
			end
		elseif c.money ~= nil then
			local snapKey = c.moneyAt and Day(c.moneyAt) or todayKey
			if snapKey > todayKey then snapKey = todayKey end
			keys[1] = snapKey
			vals[snapKey] = c.money
		end
		sort(keys)
		if #keys > 0 and keys[1] < earliestKey then earliestKey = keys[1] end
		series[idx] = { keys = keys, vals = vals, ptr = 0, cur = 0 }
	end

	local startNoon = DayTimestamp(earliestKey) or todayNoon
	if startNoon > todayNoon then startNoon = todayNoon end
	local maxSpan = days and min(days, HISTORY_DAYS) or HISTORY_DAYS
	local windowStart = todayNoon - (maxSpan - 1) * 86400
	if startNoon < windowStart then startNoon = windowStart end

	-- Start from each character's last balance before the first day, so that day's change is right.
	local startKey = Day(startNoon)
	local prevTotal, hadBefore = 0, false
	for _, s in ipairs(series) do
		local keys, vals = s.keys, s.vals
		while s.ptr < #keys and keys[s.ptr + 1] < startKey do
			s.ptr = s.ptr + 1
			s.cur = vals[keys[s.ptr]] or 0
			hadBefore = true
		end
		prevTotal = prevTotal + s.cur
	end

	local out = {}
	local span = floor((todayNoon - startNoon) / 86400 + 0.5)
	for offset = 0, span do
		local ts = startNoon + offset * 86400
		local dKey = Day(ts)
		local total = 0
		for _, s in ipairs(series) do
			local keys, vals = s.keys, s.vals
			while s.ptr < #keys and keys[s.ptr + 1] <= dKey do
				s.ptr = s.ptr + 1
				s.cur = vals[keys[s.ptr]] or 0
			end
			total = total + s.cur
		end
		local delta = (offset == 0 and not hadBefore) and 0 or (total - prevTotal)
		out[#out + 1] = {
			day = dKey,
			label = ShortDate(ts, dKey == todayKey),
			gold = total,
			delta = delta,
		}
		prevTotal = total
	end

	return CacheSet(key, out)
end

-- Adds a character's income and spending by kind into earnedBy and spentBy, from the day oldestKey on (nil: all time).
local function AddCharFlow(c, oldestKey, earnedBy, spentBy)
	if not oldestKey then
		if c.flowAll then
			for k, v in pairs(c.flowAll) do
				local sign, kind = k:sub(1, 1), k:sub(2)
				if not EXCLUDED[kind] and v > 0 then
					if sign == "+" then
						earnedBy[kind] = (earnedBy[kind] or 0) + v
					elseif sign == "-" then
						spentBy[kind] = (spentBy[kind] or 0) + v
					end
				end
			end
		elseif c.totals then
			if (c.totals.sale or 0) > 0 then earnedBy.sale = (earnedBy.sale or 0) + c.totals.sale end
			if (c.totals.mail or 0) > 0 then earnedBy.mail = (earnedBy.mail or 0) + c.totals.mail end
		end
		return
	end
	local seen
	if c.flow then
		for dKey, row in pairs(c.flow) do
			if dKey >= oldestKey then
				seen = seen or {}
				seen[dKey] = true
				for k, v in pairs(row) do
					local sign, kind = k:sub(1, 1), k:sub(2)
					if not EXCLUDED[kind] and v > 0 then
						if sign == "+" then
							earnedBy[kind] = (earnedBy[kind] or 0) + v
						elseif sign == "-" then
							spentBy[kind] = (spentBy[kind] or 0) + v
						end
					end
				end
			end
		end
	end
	if c.days then
		for dKey, d in pairs(c.days) do
			if dKey >= oldestKey and not (seen and seen[dKey]) then
				if (d.sale or 0) > 0 then earnedBy.sale = (earnedBy.sale or 0) + d.sale end
				if (d.mail or 0) > 0 then earnedBy.mail = (earnedBy.mail or 0) + d.mail end
			end
		end
	end
end

function Ledger.Sources(scope, days)
	local key = "S:" .. tostring(scope or "all") .. ":" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local chars = ScopeChars(scope)
	local oldestKey = days and Day(ns.Now() - (days - 1) * 86400) or nil
	local earnedBy, spentBy = {}, {}
	for _, entry in ipairs(chars) do
		AddCharFlow(entry.char, oldestKey, earnedBy, spentBy)
	end

	local kinds, posTotal, negTotal = {}, 0, 0
	for k in pairs(earnedBy) do kinds[k] = true end
	for k in pairs(spentBy) do kinds[k] = true end

	local out = {}
	for kind in pairs(kinds) do
		local earned = earnedBy[kind] or 0
		local spent = spentBy[kind] or 0
		if earned > 0 or spent > 0 then
			local net = earned - spent
			if net > 0 then posTotal = posTotal + net elseif net < 0 then negTotal = negTotal - net end
			out[#out + 1] = {
				kind = kind,
				label = Ledger.Label(kind),
				earned = earned,
				spent = spent,
				net = net,
				share = 0,
			}
		end
	end

	for _, row in ipairs(out) do
		if row.net > 0 and posTotal > 0 then
			row.share = row.net / posTotal
		elseif row.net < 0 and negTotal > 0 then
			row.share = (-row.net) / negTotal
		end
	end

	sort(out, function(a, b)
		if a.net ~= b.net then return a.net > b.net end
		if a.earned ~= b.earned then return a.earned > b.earned end
		return a.kind < b.kind
	end)

	return CacheSet(key, out)
end

function Ledger.Summary(scope, days)
	local key = "M:" .. tostring(scope or "all") .. ":" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local chars = ScopeChars(scope)
	local hand, mail, sold = 0, 0, 0
	for _, entry in ipairs(chars) do
		local c = entry.char
		local m, s = Ledger.Waiting(c)
		hand = hand + (c.money or 0)
		mail = mail + m
		sold = sold + s
	end

	local sources = Ledger.Sources(scope, days)
	local earned, spent = 0, 0
	for _, row in ipairs(sources) do
		earned = earned + row.earned
		spent = spent + row.spent
	end
	local net = earned - spent

	local history = Ledger.History(scope, days)
	local n = #history
	local change = n >= 2 and (history[n].gold - history[1].gold) or net
	local spanDays = max(1, days and min(days, max(1, n)) or max(1, n))
	local perDay = net >= 0 and floor(net / spanDays + 0.5) or -floor((-net) / spanDays + 0.5)

	return CacheSet(key, {
		now = hand + mail + sold,
		hand = hand,
		mail = mail,
		sold = sold,
		earned = earned,
		spent = spent,
		net = net,
		change = change,
		perDay = perDay,
	})
end

function Ledger.TopItems(scope, days)
	local key = "I:" .. tostring(scope or "all") .. ":" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local chars = ScopeChars(scope)
	local byName = {}
	local cutoff = days and (Noon(ns.Now()) - (days - 1) * 86400 - 43200) or nil

	for _, entry in ipairs(chars) do
		local c = entry.char
		if not days and c.profitItems and next(c.profitItems) ~= nil then
			for name, rec in pairs(c.profitItems) do
				if (rec.gold or 0) > 0 then
					local agg = byName[name]
					if not agg then
						agg = { name = name, id = rec.id, gold = 0, count = 0 }
						byName[name] = agg
					end
					agg.gold = agg.gold + rec.gold
					agg.count = agg.count + (rec.count or 1)
					if not agg.id and rec.id then agg.id = rec.id end
				end
			end
		elseif c.ledger then
			for _, line in ipairs(c.ledger) do
				local when, kind, gold, what, count = ParseLine(line)
				if when and kind == "sale" and gold > 0 and what ~= "" and (not cutoff or when >= cutoff) then
					local agg = byName[what]
					if not agg then
						local id = c.profitItems and c.profitItems[what] and c.profitItems[what].id or ResolveItemID(c, what)
						agg = { name = what, id = id, gold = 0, count = 0 }
						byName[what] = agg
					elseif not agg.id then
						agg.id = c.profitItems and c.profitItems[what] and c.profitItems[what].id or ResolveItemID(c, what)
					end
					agg.gold = agg.gold + gold
					agg.count = agg.count + (count or 1)
				end
			end
		end
	end

	local out = {}
	for _, agg in pairs(byName) do
		agg.avg = floor(agg.gold / max(1, agg.count) + 0.5)
		out[#out + 1] = agg
	end
	sort(out, function(a, b)
		if a.gold ~= b.gold then return a.gold > b.gold end
		if a.count ~= b.count then return a.count > b.count end
		return a.name < b.name
	end)

	return CacheSet(key, out)
end

function Ledger.Entries(scope, filter, days)
	filter = filter or "all"
	local key = "E:" .. tostring(scope or "all") .. ":" .. filter .. ":" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local Store = ns.Store
	local chars = ScopeChars(scope)
	local cutoff = days and (Noon(ns.Now()) - (days - 1) * 86400 - 43200) or nil
	local out = {}
	local seq = 0

	for _, entry in ipairs(chars) do
		local c = entry.char
		local cName = Store.Name(c)
		local list = c.ledger or NONE
		for i = #list, 1, -1 do
			local when, kind, gold, what, count, deposit, cut, who = ParseLine(list[i])
			if when then
				if cutoff and when < cutoff then break end
				local pass = filter == "all" or (filter == "in" and gold > 0) or (filter == "out" and gold < 0)
				if pass then
					seq = seq + 1
					out[#out + 1] = {
						guid = entry.guid,
						char = c,
						name = cName,
						class = c.class,
						when = when,
						kind = kind,
						label = Ledger.Label(kind),
						gold = gold,
						what = what,
						count = count,
						deposit = deposit,
						cut = cut,
						who = who,
						excluded = EXCLUDED[kind] == true,
						seq = seq,
					}
				end
			end
		end
	end

	sort(out, function(a, b)
		if a.when ~= b.when then return a.when > b.when end
		return a.seq < b.seq
	end)

	return CacheSet(key, out)
end

function Ledger.Characters(days)
	local key = "C:" .. tostring(days or "all")
	local hit = CacheGet(key)
	if hit then return hit end

	local Store = ns.Store
	local oldestKey = days and Day(ns.Now() - (days - 1) * 86400) or nil
	local out = {}
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		if not c.skip then
			local mail, sold = Ledger.Waiting(c)
			local hand = c.money or 0
			local earnedBy, spentBy = {}, {}
			AddCharFlow(c, oldestKey, earnedBy, spentBy)
			local earned, spent = 0, 0
			for _, v in pairs(earnedBy) do earned = earned + v end
			for _, v in pairs(spentBy) do spent = spent + v end
			out[#out + 1] = {
				guid = entry.guid,
				char = c,
				name = Store.Name(c),
				class = c.class,
				hand = hand,
				mail = mail,
				sold = sold,
				now = hand + mail + sold,
				earned = earned,
				spent = spent,
				net = earned - spent,
			}
		end
	end
	sort(out, function(a, b)
		if a.now ~= b.now then return a.now > b.now end
		return a.name < b.name
	end)

	return CacheSet(key, out)
end

---------------------------------------------------------------------------
-- Booking money changes by what you were doing
---------------------------------------------------------------------------

-- What's open, and what just happened. Every `at` is GetTime().
local ctx = {
	ah = false,
	merchant = false,
	loot = false,
	trainer = false,
	taxi = false,
	trade = false,
	repairAt = nil,
	quest = nil,       -- { id, money, title, at }
	pendingBuy = nil,  -- { id, count, at }
	lastBuy = nil,     -- { idx, gold, at }
	lastOther = nil,   -- { idx, delta, dayKey, at }
	lastMoney = nil,
}

local function AutoBook(c, kind, gold, what, count, deposit, cut, who, itemID)
	inAutoBook = true
	Ledger.Book(c, kind, gold, what, count, deposit, cut, who, itemID)
	inAutoBook = false
end

local function QuestTitle(questID)
	if not (questID and C_QuestLog and C_QuestLog.GetTitleForQuestID) then return nil end
	local title = Plain(C_QuestLog.GetTitleForQuestID(questID))
	return (type(title) == "string" and title ~= "") and title or nil
end

local function ItemNameByID(id)
	if not id then return nil end
	local name = C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(id))
	if type(name) == "string" and name ~= "" then return name end
	local _, _, _, cached = ns.Store.Fact(id)
	return cached
end

-- A quest's gold can arrive before QUEST_TURNED_IN, and is then booked as "other". This turns it into "quest".
local function ReclassifyQuest(c, moneyReward, title)
	local lo = ctx.lastOther
	if not (lo and c and c.ledger and lo.delta == moneyReward and (GetTime() - lo.at) <= 2) then return false end
	local line = c.ledger[lo.idx]
	if not line then return false end
	local when, kind, gold, _, count, deposit, cut, who = ParseLine(line)
	if not when or kind ~= "other" or gold ~= moneyReward then return false end
	ctx.lastOther = nil
	lineParts[1] = when
	lineParts[2] = "quest"
	lineParts[3] = gold
	lineParts[4] = (tostring(title or "Quest"):gsub(";", ","))
	lineParts[5] = count or 1
	lineParts[6] = deposit or 0
	lineParts[7] = cut or 0
	lineParts[8] = who or ""
	c.ledger[lo.idx] = concat(lineParts, ";", 1, 8)
	if c.flow and c.flow[lo.dayKey] then
		local row = c.flow[lo.dayKey]
		row["+other"] = max(0, (row["+other"] or 0) - gold)
		if row["+other"] == 0 then row["+other"] = nil end
		row["+quest"] = (row["+quest"] or 0) + gold
	end
	if c.flowAll then
		c.flowAll["+other"] = max(0, (c.flowAll["+other"] or 0) - gold)
		if c.flowAll["+other"] == 0 then c.flowAll["+other"] = nil end
		c.flowAll["+quest"] = (c.flowAll["+quest"] or 0) + gold
	end
	version = version + 1
	Shy:Fire("SHY_BAGS_SCANNED", ns.Store.Guid(), "ledger")
	return true
end

-- SHY_AUCTION "bought" can come after the gold is gone. This puts the item's name on the purchase just booked. Returns
-- whether there was one.
local function EnrichBuy(c, itemID, count)
	local lb = ctx.lastBuy
	if not (lb and c and c.ledger and (GetTime() - lb.at) <= 2) then return false end
	local line = c.ledger[lb.idx]
	if not line then return false end
	local when, kind, gold, what, _, deposit, cut, who = ParseLine(line)
	if not when or kind ~= "buy" or what ~= "Auction House" then return false end
	ctx.lastBuy = nil
	local name = ItemNameByID(itemID)
	if not name then return true end
	lineParts[1] = when
	lineParts[2] = "buy"
	lineParts[3] = gold
	lineParts[4] = (name:gsub(";", ","))
	lineParts[5] = count or 1
	lineParts[6] = deposit or 0
	lineParts[7] = cut or 0
	lineParts[8] = who or ""
	c.ledger[lb.idx] = concat(lineParts, ";", 1, 8)
	version = version + 1
	Shy:Fire("SHY_BAGS_SCANNED", ns.Store.Guid(), "ledger")
	return true
end

local function MailOpen()
	return ns.Mail ~= nil and ns.Mail.IsOpen ~= nil and ns.Mail.IsOpen() == true
end

local function OnMoney(now, was)
	local c = ns.Store.Me()
	if not c then return end
	if type(now) ~= "number" or issecretvalue(now) then return end
	Ledger.RecordSnapshot(c, now)
	local prev = (type(was) == "number" and not issecretvalue(was)) and was or ctx.lastMoney
	ctx.lastMoney = now
	if prev == nil then return end
	local delta = now - prev
	if delta == 0 then return end

	local t = GetTime()
	if delta > 0 then
		if ConsumeMailList(expectedMail, delta) or ConsumeMailList(bookedMail, delta) then return end
		local q = ctx.quest
		if q and (t - q.at) <= 2 and (not q.money or q.money == 0 or q.money == delta) then
			ctx.quest = nil
			AutoBook(c, "quest", delta, q.title or "Quest")
			return
		end
		if ctx.loot then
			AutoBook(c, "loot", delta, "Looted coin")
		elseif ctx.merchant then
			AutoBook(c, "vendor", delta, "Vendor sale")
		elseif ctx.trade then
			AutoBook(c, "trade", delta, "Trade")
		elseif MailOpen() then
			AutoBook(c, "mail", delta, "Mail")
		else
			AutoBook(c, "other", delta, "Gold gained")
			ctx.lastOther = { idx = #c.ledger, delta = delta, dayKey = Day(ns.Now()), at = t }
		end
	else
		if ctx.merchant then
			if ctx.repairAt and (t - ctx.repairAt) <= 2 then
				ctx.repairAt = nil
				AutoBook(c, "repair", delta, "Gear repair")
			else
				AutoBook(c, "vendor", delta, "Vendor purchase")
			end
		elseif ctx.ah then
			local pb = ctx.pendingBuy
			if pb and (t - pb.at) <= 2 then
				ctx.pendingBuy = nil
				local name = ItemNameByID(pb.id) or "Auction House"
				AutoBook(c, "buy", delta, name, pb.count, 0, 0, nil, pb.id)
			else
				AutoBook(c, "buy", delta, "Auction House")
				ctx.lastBuy = { idx = #c.ledger, gold = delta, at = t }
			end
		elseif ctx.trainer then
			AutoBook(c, "train", delta, "Training")
		elseif ctx.taxi then
			AutoBook(c, "flight", delta, "Flight path")
		elseif ctx.trade then
			AutoBook(c, "trade", delta, "Trade")
		elseif MailOpen() then
			local ps = pendingSend
			if ps and (t - ps.at) <= 3 then
				pendingSend = nil
				local spent = -delta
				if ps.isAlt and ps.money > 0 and spent >= ps.money then
					AutoBook(c, "transfer", -ps.money, ps.subj ~= "" and ps.subj or "Alt transfer", 1, 0, 0, ps.to)
					local postage = spent - ps.money
					if postage > 0 then
						AutoBook(c, "mail", -postage, "Postage", 1, 0, 0, ps.to)
					end
				else
					AutoBook(c, "mail", delta, ps.subj ~= "" and ps.subj or "Mail", 1, 0, 0, ps.to)
				end
			else
				AutoBook(c, "mail", delta, "Mail")
			end
		else
			AutoBook(c, "other", delta, "Gold spent")
		end
	end
end

-- Whether a repair from the guild bank may also have cost you gold.
local function YouPay(cost)
	local funds, sure = ns.Vendor.GuildFunds()
	return not sure or cost > funds
end

local INVALIDATE = { ledger = true, money = true, mail = true, auctions = true, sent = true, forgotten = true }
local initialized = false

function Ledger.Init()
	for _, entry in ipairs(ns.Store.List()) do
		local c = entry.char
		if c.days then TrimDays(c) end
		if c.history or c.flow then TrimHistory(c) end
	end
	local me = ns.Store.Me()
	if me and type(me.money) == "number" and not issecretvalue(me.money) then
		Ledger.RecordSnapshot(me, me.money)
		ctx.lastMoney = me.money
	elseif Shy.Money then
		local m = Shy.Money()
		if type(m) == "number" and not issecretvalue(m) then ctx.lastMoney = m end
	end

	if initialized then return end
	initialized = true

	if RepairAllItems then
		hooksecurefunc("RepairAllItems", function(useGuild)
			if not useGuild or YouPay(GetRepairAllCost()) then ctx.repairAt = GetTime() end
		end)
	end

	Shy:On("SHY_MONEY", OnMoney)
	Shy:On("SHY_BAGS_SCANNED", function(guid, source)
		if INVALIDATE[source] then version = version + 1 end
		if source == "money" and guid == ns.Store.Guid() then
			local c = ns.Store.Me()
			if c and type(c.money) == "number" and not issecretvalue(c.money) then
				Ledger.RecordSnapshot(c, c.money)
				if ctx.lastMoney == nil then ctx.lastMoney = c.money end
			end
		end
	end)
	Shy:On("SHY_BAGS_REPAIRED", function(cost, byGuild)
		if not byGuild or YouPay(cost) then ctx.repairAt = GetTime() end
	end)
	Shy:On("SHY_AUCTION", function(why, item, count)
		if why == "bought" and item then
			local c = ns.Store.Me()
			if not EnrichBuy(c, item, count) then
				ctx.pendingBuy = { id = item, count = count or 1, at = GetTime() }
			end
		end
	end)

	local events = CreateFrame("Frame")
	events:RegisterEvent("AUCTION_HOUSE_SHOW")
	events:RegisterEvent("AUCTION_HOUSE_CLOSED")
	events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
	events:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
	events:RegisterEvent("MERCHANT_SHOW")
	events:RegisterEvent("MERCHANT_CLOSED")
	events:RegisterEvent("LOOT_OPENED")
	events:RegisterEvent("LOOT_CLOSED")
	events:RegisterEvent("TRAINER_SHOW")
	events:RegisterEvent("TRAINER_CLOSED")
	events:RegisterEvent("TAXIMAP_OPENED")
	events:RegisterEvent("TAXIMAP_CLOSED")
	events:RegisterEvent("TRADE_SHOW")
	events:RegisterEvent("TRADE_CLOSED")
	events:RegisterEvent("QUEST_TURNED_IN")
	events:SetScript("OnEvent", function(_, event, a, _, moneyReward)
		local kinds = Enum and Enum.PlayerInteractionType
		if event == "AUCTION_HOUSE_SHOW" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and kinds and a == kinds.Auctioneer) then
			ctx.ah = true
		elseif event == "AUCTION_HOUSE_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and kinds and a == kinds.Auctioneer) then
			ctx.ah = false
		elseif event == "MERCHANT_SHOW" then
			ctx.merchant = true
		elseif event == "MERCHANT_CLOSED" then
			ctx.merchant = false
			ctx.repairAt = nil
		elseif event == "LOOT_OPENED" then
			ctx.loot = true
		elseif event == "LOOT_CLOSED" then
			ctx.loot = false
		elseif event == "TRAINER_SHOW" then
			ctx.trainer = true
		elseif event == "TRAINER_CLOSED" then
			ctx.trainer = false
		elseif event == "TAXIMAP_OPENED" then
			ctx.taxi = true
		elseif event == "TAXIMAP_CLOSED" then
			ctx.taxi = false
		elseif event == "TRADE_SHOW" then
			ctx.trade = true
		elseif event == "TRADE_CLOSED" then
			ctx.trade = false
		elseif event == "QUEST_TURNED_IN" then
			local title = QuestTitle(a)
			local reward = Plain(moneyReward)
			if type(reward) == "number" and reward > 0 and ReclassifyQuest(ns.Store.Me(), reward, title) then
				return
			end
			ctx.quest = { id = a, money = type(reward) == "number" and reward or nil, title = title, at = GetTime() }
		end
	end)
end
