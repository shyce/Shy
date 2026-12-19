-- Buy and sell watchlist for the auction house: tracks items with optional target prices, quantities and notes.
-- Backward-compatible with T.db.favorites: existing favorites are exposed as "buy" entries, and "buy" entries
-- stay mirrored into T.db.favorites so Buy's Saved filter works identically.
--
-- Public (ns.Watchlist):
--   Watchlist.ParseItem(input)         item ID from a number, item link, or "#id" string, or nil
--   Watchlist.Add(id, opts)            adds or updates an item ({ mode, target, qty, note }); returns entry, why
--   Watchlist.Set(id, patch)           updates fields on a tracked item (false clears target/qty/note)
--   Watchlist.Remove(id)               stops tracking an item; returns true if removed
--   Watchlist.Get(id)                  entry { mode, target, qty, note, at } or nil
--   Watchlist.Has(id[, mode])          true while tracked (in that mode if given)
--   Watchlist.Toggle(id[, mode])       toggles tracking (or switches mode); returns tracked, entry
--   Watchlist.Stamp(id)                0 if untracked, else monotonically bumped integer on entry changes
--   Watchlist.Owned(id)                count held in bags/bank (plus account total when ShyBags is active)
--   Watchlist.Evaluate(id, entry, out) fills out scratch table with live price, owned count, hit flag and status
--   Watchlist.ReadyCount()             cached count of tracked items currently hitting their target
--   Watchlist.Count([mode])            number of tracked items (overall or for "buy" | "sell")
--   Watchlist.Ids([mode, out])         fills out with tracked item IDs matching mode

local ADDON, ns = ...
local T = ns.T

local Watchlist = {}
ns.Watchlist = Watchlist

local MAX_ITEMS = 200
local MAX_NOTE = 60
Watchlist.MAX = MAX_ITEMS

local floor, max, type, tonumber, pairs, next, pcall, wipe =
	math.floor, math.max, type, tonumber, pairs, next, pcall, wipe

-- Per-item change stamps for tooltip cache invalidation (0 when untracked).
local stamps = {}
local rev = 0

-- Cached ready and total counts (invalidated on price, bag, or watchlist changes).
local readyCount, totalCount = 0, 0
local readyDirty, totalDirty = true, true

-- Cached account-wide counts from ShyBags (invalidated on bag or ShyBags scans).
local bagsCache = {}
local bagsCached = 0
local MAX_BAGS_CACHE = 400

-- Cached percent-formatted status strings so Evaluate stays allocation-free on steady redraws.
local fmtBelow, fmtAbove, fmtDeal, fmtAboveMkt, fmtSellReady, fmtSellNone = {}, {}, {}, {}, {}, {}
local fmtCount = 0
local MAX_FMT = 500

local function ClearFmt()
	wipe(fmtBelow)
	wipe(fmtAbove)
	wipe(fmtDeal)
	wipe(fmtAboveMkt)
	wipe(fmtSellReady)
	wipe(fmtSellNone)
	fmtCount = 0
end

local function ClearBagsCache()
	wipe(bagsCache)
	bagsCached = 0
end

local function Fmt(bucket, pct, pattern)
	local s = bucket[pct]
	if s then return s end
	if fmtCount >= MAX_FMT then ClearFmt() end
	s = pattern:format(pct)
	bucket[pct] = s
	fmtCount = fmtCount + 1
	return s
end

if Shy.Memory then
	Shy.Memory.Cache("auction: watchlist counts", ClearBagsCache, function() return bagsCached end)
	Shy.Memory.Cache("auction: watchlist labels", ClearFmt, function() return fmtCount end)
end

local function Store()
	local db = T.db
	if not db then return nil, nil end
	local wl = db.watchlist
	if not wl then
		wl = {}
		db.watchlist = wl
	end
	local fav = db.favorites
	if not fav then
		fav = {}
		db.favorites = fav
	end
	return wl, fav
end

local function Bump(id)
	rev = rev + 1
	stamps[id] = rev
	readyDirty = true
	totalDirty = true
end

local function TotalCount(wl)
	local n = 0
	for _ in pairs(wl) do n = n + 1 end
	return n
end

-- Pulls any unmigrated T.db.favorites entries into T.db.watchlist as "buy" items.
local function SyncFavorites()
	local wl, fav = Store()
	if not (wl and fav) then return wl, fav end
	local n
	for id, on in pairs(fav) do
		if on == true and type(id) == "number" and id > 0 and not wl[id] then
			n = n or TotalCount(wl)
			if n < MAX_ITEMS then
				wl[id] = { mode = "buy", at = time() }
				n = n + 1
				Bump(id)
			end
		end
	end
	return wl, fav
end

function Watchlist.ParseItem(input)
	if input == nil or issecretvalue(input) then return nil end
	local kind = type(input)
	if kind == "number" then
		local id = floor(input)
		return (id > 0 and id == input) and id or nil
	end
	if kind ~= "string" then return nil end
	local trimmed = strtrim(input)
	if trimmed == "" then return nil end
	local linked = trimmed:match("item:(%d+)")
	local raw = linked or trimmed:match("^#?(%d+)$")
	local id = raw and tonumber(raw) or nil
	return (id and id > 0) and floor(id) or nil
end

local function CleanMode(mode, fallback)
	if mode == "buy" or mode == "sell" then return mode end
	return fallback or "buy"
end

local function CleanPositiveInt(v)
	if type(v) ~= "number" or issecretvalue(v) then return nil end
	local n = floor(v + 0.5)
	return n > 0 and n or nil
end

local function CleanNote(v)
	if type(v) ~= "string" or issecretvalue(v) then return nil end
	local s = strtrim(v)
	if s == "" then return nil end
	if #s > MAX_NOTE then s = s:sub(1, MAX_NOTE) end
	return s
end

local function MirrorFavorite(fav, id, entry)
	if not fav then return end
	if entry and entry.mode == "buy" then
		fav[id] = true
	else
		fav[id] = nil
	end
end

local function Notify(id)
	ns.Fire("watch", id)
	if ns.Window and ns.Window.Stale then ns.Window.Stale() end
end

function Watchlist.Get(id)
	if type(id) ~= "number" or issecretvalue(id) then return nil end
	local wl, fav = Store()
	if not wl then return nil end
	local entry = wl[id]
	if entry then return entry end
	if fav and fav[id] == true and id > 0 then
		if TotalCount(wl) < MAX_ITEMS then
			entry = { mode = "buy", at = time() }
			wl[id] = entry
			Bump(id)
			return entry
		end
	end
	return nil
end

function Watchlist.Has(id, mode)
	local entry = Watchlist.Get(id)
	if not entry then return false end
	if mode then return entry.mode == mode end
	return true
end

function Watchlist.Add(input, opts)
	local id = Watchlist.ParseItem(input)
	if not id then return nil, "invalid" end
	local wl, fav = SyncFavorites()
	if not wl then return nil, "unavailable" end
	local existing = wl[id]
	if not existing and TotalCount(wl) >= MAX_ITEMS then
		return nil, "full"
	end
	opts = type(opts) == "table" and opts or nil
	local entry = existing or { at = time() }
	entry.mode = CleanMode(opts and opts.mode, existing and existing.mode or "buy")
	if opts then
		if opts.target ~= nil then
			entry.target = opts.target == false and nil or CleanPositiveInt(opts.target)
		end
		if opts.qty ~= nil then
			entry.qty = opts.qty == false and nil or CleanPositiveInt(opts.qty)
		end
		if opts.note ~= nil then
			entry.note = opts.note == false and nil or CleanNote(opts.note)
		end
	end
	if not entry.at then entry.at = time() end
	wl[id] = entry
	MirrorFavorite(fav, id, entry)
	Bump(id)
	Notify(id)
	return entry, nil
end

function Watchlist.Set(input, patch)
	local id = Watchlist.ParseItem(input)
	if not id or type(patch) ~= "table" then return nil end
	local wl, fav = SyncFavorites()
	if not wl then return nil end
	local entry = wl[id]
	if not entry then return Watchlist.Add(id, patch) end
	if patch.mode ~= nil then entry.mode = CleanMode(patch.mode, entry.mode) end
	if patch.target ~= nil then
		entry.target = patch.target == false and nil or CleanPositiveInt(patch.target)
	end
	if patch.qty ~= nil then
		entry.qty = patch.qty == false and nil or CleanPositiveInt(patch.qty)
	end
	if patch.note ~= nil then
		entry.note = patch.note == false and nil or CleanNote(patch.note)
	end
	MirrorFavorite(fav, id, entry)
	Bump(id)
	Notify(id)
	return entry
end

function Watchlist.Remove(input)
	local id = Watchlist.ParseItem(input)
	if not id then return false end
	local wl, fav = Store()
	if not wl then return false end
	local had = wl[id] ~= nil or (fav and fav[id] ~= nil)
	wl[id] = nil
	if fav then fav[id] = nil end
	if had then
		stamps[id] = nil
		readyDirty = true
		totalDirty = true
		Notify(id)
	end
	return had
end

function Watchlist.Toggle(input, mode)
	local id = Watchlist.ParseItem(input)
	if not id then return false, nil end
	local entry = Watchlist.Get(id)
	if entry then
		if mode and entry.mode ~= mode then
			return true, Watchlist.Set(id, { mode = mode })
		end
		Watchlist.Remove(id)
		return false, nil
	end
	local added = Watchlist.Add(id, { mode = mode or "buy" })
	return added ~= nil, added
end

-- Returns 0 if untracked, else a positive integer that bumps whenever id's entry changes.
function Watchlist.Stamp(id)
	if type(id) ~= "number" or issecretvalue(id) then return 0 end
	local wl, fav = Store()
	if not wl then return 0 end
	local tracked = wl[id] ~= nil or (fav ~= nil and fav[id] == true)
	if not tracked then return 0 end
	return stamps[id] or 1
end

function Watchlist.Owned(id)
	if type(id) ~= "number" or issecretvalue(id) then return 0 end
	local count = 0
	if C_Item and C_Item.GetItemCount then
		local n = C_Item.GetItemCount(id, true)
		if type(n) == "number" and not issecretvalue(n) and n > 0 then count = n end
	end
	local bags = Shy.addons.Bags
	if bags and bags.Count then
		local cached = bagsCache[id]
		if cached == nil then
			local ok, total = pcall(bags.Count, bags, id)
			cached = (ok and type(total) == "number" and not issecretvalue(total) and total > 0) and total or 0
			if bagsCached >= MAX_BAGS_CACHE then ClearBagsCache() end
			bagsCache[id] = cached
			bagsCached = bagsCached + 1
		end
		if cached > count then count = cached end
	end
	return count
end

-- Zero-allocation hit predicate used by ReadyCount.
local function IsHit(id, entry)
	local price = ns.Book.Price(id)
	local unit = price and price.unit or nil
	local market = price and price.market or nil
	local target = entry.target
	if entry.mode == "sell" then
		local ref = unit or market
		if not (ref and ref > 0) then return false end
		if target and target > 0 then return ref >= target end
		return Watchlist.Owned(id) > 0
	end
	if not (unit and unit > 0) then return false end
	if target and target > 0 then return unit <= target end
	if market and market > 0 then
		return (market - unit) / market * 100 >= (T.db.deals or 10)
	end
	return false
end

local evalScratch = {}
function Watchlist.Evaluate(id, entry, out)
	entry = entry or Watchlist.Get(id)
	out = out or evalScratch
	local price = ns.Book.Price(id)
	local unit = price and price.unit or nil
	local market = price and price.market or nil
	local at = price and price.at or nil
	local owned = Watchlist.Owned(id)
	local mode = (entry and entry.mode == "sell") and "sell" or "buy"
	local target = entry and entry.target or nil
	local want = entry and entry.qty or nil
	local note = entry and entry.note or nil

	local hit, status, tone, pct = false, "No price yet", "dim", nil
	if mode == "buy" then
		if unit and unit > 0 then
			if target and target > 0 then
				if unit <= target then
					local diff = floor((target - unit) / target * 100 + 0.5)
					hit, tone, pct = true, "good", -diff
					status = diff >= 1 and Fmt(fmtBelow, diff, "%d%% below target") or "At target"
				else
					local over = floor((unit - target) / target * 100 + 0.5)
					hit, tone, pct = false, "dim", over
					status = over >= 1 and Fmt(fmtAbove, over, "%d%% above target") or "Above target"
				end
			elseif market and market > 0 then
				local drop = (market - unit) / market * 100
				local pctDrop = floor(drop + 0.5)
				pct = -pctDrop
				if drop >= (T.db.deals or 10) then
					hit, tone = true, "good"
					status = Fmt(fmtDeal, max(1, pctDrop), "Deal (-%d%%)")
				elseif pctDrop <= -4 then
					status = Fmt(fmtAboveMkt, -pctDrop, "%d%% above market")
				else
					status = "Near market"
				end
			else
				status = "Watching"
			end
		end
	else
		local ref = unit or market
		if ref and ref > 0 then
			if target and target > 0 then
				if ref >= target then
					local gain = floor((ref - target) / target * 100 + 0.5)
					hit, pct = true, gain
					if owned > 0 then
						tone = "good"
						status = gain >= 1 and Fmt(fmtSellReady, gain, "Ready to sell (+%d%%)") or "Ready to sell"
					else
						tone = "alert"
						status = gain >= 1 and Fmt(fmtSellNone, gain, "Target met (+%d%%, none held)") or "Target met (none held)"
					end
				else
					local under = floor((target - ref) / target * 100 + 0.5)
					hit, tone, pct = false, "dim", -under
					status = under >= 1 and Fmt(fmtBelow, under, "%d%% below target") or "Below target"
				end
			elseif owned > 0 then
				hit, tone, status = true, "good", "Ready to sell"
			else
				status = "None held"
			end
		end
	end

	out.id, out.mode, out.unit, out.market, out.at = id, mode, unit, market, at
	out.owned, out.want, out.target, out.note = owned, want, target, note
	out.hit, out.status, out.tone, out.pct = hit, status, tone, pct
	return out
end

function Watchlist.ReadyCount()
	if not readyDirty then return readyCount end
	local wl = SyncFavorites()
	local n = 0
	if wl then
		for id, entry in pairs(wl) do
			if IsHit(id, entry) then n = n + 1 end
		end
	end
	readyCount = n
	readyDirty = false
	return n
end

function Watchlist.Count(mode)
	if (not mode or mode == "all") and not totalDirty then return totalCount end
	local wl = SyncFavorites()
	if not wl then return 0 end
	local n = 0
	if not mode or mode == "all" then
		for _ in pairs(wl) do n = n + 1 end
		totalCount = n
		totalDirty = false
		return n
	end
	for _, entry in pairs(wl) do
		if entry.mode == mode then n = n + 1 end
	end
	return n
end

function Watchlist.Ids(mode, out)
	out = out or {}
	wipe(out)
	local wl = SyncFavorites()
	if not wl then return out end
	for id, entry in pairs(wl) do
		if not mode or mode == "all" or entry.mode == mode then
			out[#out + 1] = id
		end
	end
	return out
end

function Watchlist.Invalidate()
	readyDirty = true
	totalDirty = true
	ClearBagsCache()
end

local started = false
function Watchlist.OnBags()
	ClearBagsCache()
	readyDirty = true
	if ns.Window and ns.Window.Restale then ns.Window.Restale() end
	if ns.WatchPage and ns.WatchPage.RefreshStandalone then ns.WatchPage.RefreshStandalone() end
end

function Watchlist.Start()
	if started then return end
	started = true
	SyncFavorites()
	Shy:On("SHY_AUCTION", function(why)
		if why == "scan" or why == "price" then readyDirty = true end
		if ns.WatchPage and ns.WatchPage.RefreshStandalone then ns.WatchPage.RefreshStandalone() end
	end)
	Shy:On("SHY_BAGS_SCANNED", Watchlist.OnBags)
end
