-- What an item compares to (Compare.Read): a band for each equipped item it would replace, with the stat
-- changes, and those items themselves, for a card each beside the item's. The item's own lines stay as the
-- game wrote them (Wing.lua). With ShyGear, each change says what it is worth to you ("+3 Agility" and
-- "+1.4% damage", most first); without it, the differences alone.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Compare = {}
ns.Compare = Compare

local function Link(item)
	if item.guid then return C_Item.GetItemLinkByGUID(item.guid) end
	return item.hyperlink
end

-- Cached formatted signed integers for common stat deltas (-50..100) to avoid repeated format allocations.
local signedCache = {}
for i = -50, 100 do signedCache[i] = ("%+d"):format(i) end

local function Signed(amount)
	local rounded = math.floor(amount + 0.5)
	if math.abs(amount - rounded) < 0.05 then
		return signedCache[rounded] or ("%+d"):format(rounded)
	end
	return ("%+.1f"):format(amount)
end

-- A stat's name as the game words it. ShyGear knows the keys the game has no word for (resistances);
-- without it such a key is spelled out rather than shown raw.
local statNames = {}
local function Name(stat)
	local gear = Shy.addons.Gear
	if gear and gear.StatName then return gear:StatName(stat) end
	local kept = statNames[stat]
	if kept then return kept end
	local name = _G[stat]
	if type(name) ~= "string" then name = stat:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower() end
	kept = (name:gsub("^%l", string.upper))
	statNames[stat] = kept
	return kept
end

-- An item's stats by name, kept by link: what you wear is held against every item you point at. Read only.
-- Kept only once the game gives the item's stats. The names depend on whether ShyGear is there to word them.
local statsOf = { by = {}, n = 0, MOST = 32 }
local NONE = {}              -- (never written)

-- An item's stats by name. The game can give one stat under two keys (a resistance as
-- ITEM_MOD_NATURE_RESISTANCE_SHORT and as RESISTANCE3_NAME): under one name it counts once, the larger.
local function Stats(item)
	local link = Link(item)
	if issecretvalue(link) or type(link) ~= "string" then return NONE end
	local gear = Shy.addons.Gear or false
	if statsOf.gear ~= gear then
		wipe(statsOf.by)
		statsOf.n, statsOf.gear = 0, gear
	end
	local out = statsOf.by[link]
	if out then return out end
	local stats = C_Item.GetItemStats(link)
	if type(stats) ~= "table" or next(stats) == nil then return NONE end
	out = {}
	for stat, amount in pairs(stats) do
		local name = Name(stat)
		if not out[name] or math.abs(amount) > math.abs(out[name]) then out[name] = amount end
	end
	if statsOf.n >= statsOf.MOST then
		wipe(statsOf.by)
		statsOf.n = 0
	end
	statsOf.by[link], statsOf.n = out, statsOf.n + 1
	return out
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: item stats, by link", function()
		wipe(statsOf.by)
		statsOf.n = 0
		wipe(scratch.named)
		scratch.namedN = 0
		wipe(pool.bands)
		wipe(pool.band)
		wipe(pool.rows)
		wipe(pool.row)
		wipe(pool.worn)
	end, function() return statsOf.n + scratch.namedN + #pool.row end)
end

-- DPS and armor lead the changes: cached per gear provider state.
local leading, leadingGear = {}, false
local function ByLead(a, b)
	local fa, fb = leading[a] or 9, leading[b] or 9
	if fa ~= fb then return fa < fb end
	return a < b
end

-- Reusable scratch tables and bounded pools for comparison bands/rows (no weak-value cycles).
local scratch = { by = {}, order = {}, stats = {}, wornLinks = {}, before = {}, sum = {}, uncountedMine = {}, uncountedWorn = {},
	probe = {}, oneWorn = {}, twoWorn = {}, named = {}, namedN = 0, NAMED_MOST = 32 }
local pool = { bands = {}, band = {}, rows = {}, row = {}, worn = {},
	MOST_BANDS = 16, MOST_BAND = 32, MOST_ROWS = 32, MOST_ROW = 128, MOST_WORN = 16 }
local SAME_STATS_ROWS = { { text = "Same stats", quiet = true } }

local function AcquireRow()
	local n = #pool.row
	if n > 0 then
		local r = pool.row[n]
		pool.row[n] = nil
		r.text, r.right, r.rightColor, r.quiet = nil, nil, nil, nil
		return r
	end
	return {}
end

local function AcquireRows()
	local n = #pool.rows
	if n > 0 then
		local a = pool.rows[n]
		pool.rows[n] = nil
		wipe(a)
		return a
	end
	return {}
end

local function AcquireBand()
	local n = #pool.band
	if n > 0 then
		local b = pool.band[n]
		pool.band[n] = nil
		b.seat, b.title, b.titleColor, b.lead, b.rows, b.others = nil, nil, nil, nil, nil, nil
		return b
	end
	return {}
end

local function AcquireList(bucket)
	local n = #bucket
	if n > 0 then
		local a = bucket[n]
		bucket[n] = nil
		wipe(a)
		return a
	end
	return {}
end

function Compare.RecycleBand(b)
	if type(b) ~= "table" then return end
	local rows = b.rows
	if type(rows) == "table" and rows ~= SAME_STATS_ROWS then
		for j = 1, #rows do
			if #pool.row < pool.MOST_ROW then pool.row[#pool.row + 1] = rows[j] end
		end
		if #pool.rows < pool.MOST_ROWS then pool.rows[#pool.rows + 1] = rows end
	end
	b.rows, b.others = nil, nil
	if #pool.band < pool.MOST_BAND then pool.band[#pool.band + 1] = b end
end

function Compare.RecycleWorn(worn)
	if type(worn) == "table" and #pool.worn < pool.MOST_WORN then
		pool.worn[#pool.worn + 1] = worn
	end
end

function Compare.RecycleBandsList(bands)
	if type(bands) == "table" and #pool.bands < pool.MOST_BANDS then
		pool.bands[#pool.bands + 1] = bands
	end
end

function Compare.Recycle(bands, worn)
	if type(bands) == "table" then
		for i = 1, #bands do Compare.RecycleBand(bands[i]) end
		Compare.RecycleBandsList(bands)
	end
	Compare.RecycleWorn(worn)
end

-- The stat differences as rows, DPS and armor first.
local function Changes(new, old)
	local gear = Shy.addons.Gear or false
	if leadingGear ~= gear or next(leading) == nil then
		wipe(leading)
		leading[Name("ITEM_MOD_DAMAGE_PER_SECOND_SHORT")], leading[Name("RESISTANCE0_NAME")] = 1, 2
		leadingGear = gear
	end
	local by, order, stats = scratch.by, scratch.order, scratch.stats
	wipe(by)
	wipe(order)
	wipe(stats)
	for name in pairs(new) do stats[name] = true end
	for name in pairs(old) do stats[name] = true end
	for name in pairs(stats) do
		local change = (new[name] or 0) - (old[name] or 0)
		if math.abs(change) >= 0.05 then
			by[name] = change
			order[#order + 1] = name
		end
	end
	table.sort(order, ByLead)
	local rows = AcquireRows()
	for i = 1, #order do
		local name = order[i]
		local r = AcquireRow()
		r.text, r.right, r.rightColor = name, Signed(by[name]), by[name] > 0 and C.good or C.bad
		rows[i] = r
	end
	return rows
end

-- An item's stats by name, only those ShyGear doesn't weigh, written into `out`.
local function Uncounted(item, gear, out)
	wipe(out)
	local link = Link(item)
	local raw = link and C_Item.GetItemStats(link)
	if type(raw) ~= "table" then return out end
	for stat, amount in pairs(raw) do
		if not gear:Counted(stat) then
			local name = Name(stat)
			if not out[name] or math.abs(amount) > math.abs(out[name]) then out[name] = amount end
		end
	end
	return out
end

-- Set while a comparison is read when ShyGear is on but had nothing to say: it may still be loading the item.
local quiet = false

-- ShyGear's worth of each change as rows, then the stats it doesn't weigh; nil without ShyGear's say.
local function Worth(mine, worn)
	local gear = ns.GearSays()
	if not (gear and gear.Trade and gear.Counted) then return nil end
	local link = Link(mine)
	local wornLinks = scratch.wornLinks
	wipe(wornLinks)
	for i, item in ipairs(worn) do wornLinks[i] = Link(item) end
	if not link or #wornLinks ~= #worn then return nil end
	local ok, parts = pcall(gear.Trade, gear, link, wornLinks)
	if not ok or type(parts) ~= "table" then
		quiet = true
		return nil
	end
	local rows = AcquireRows()
	for _, part in ipairs(parts) do
		local color = part.worth > 0.005 and C.good or part.worth < -0.005 and C.bad or C.dim
		local r = AcquireRow()
		r.text, r.right, r.rightColor = Signed(part.n) .. " " .. part.name, part.says, color
		rows[#rows + 1] = r
	end
	local before = scratch.before
	wipe(before)
	for _, item in ipairs(worn) do
		for name, amount in pairs(Uncounted(item, gear, scratch.uncountedWorn)) do
			before[name] = (before[name] or 0) + amount
		end
	end
	local uncounted = Changes(Uncounted(mine, gear, scratch.uncountedMine), before)
	for i = 1, #uncounted do
		local row = uncounted[i]
		row.text = row.right .. " " .. row.text
		row.right = "not counted"
		row.rightColor = C.dim
		rows[#rows + 1] = row
	end
	if #pool.rows < pool.MOST_ROWS then pool.rows[#pool.rows + 1] = uncounted end
	return rows
end

-- False when ShyGear says your build would never put `mine` in place of `worn`.
local function Weighed(mine, worn)
	local gear = ns.GearSays()
	if not (gear and gear.Weighs) then return true end
	local link, wornLink = Link(mine), Link(worn)
	if not (link and wornLink) then return true end
	local ok, weighs = pcall(gear.Weighs, gear, link, wornLink)
	if not ok or weighs == nil then quiet = true end
	return not ok or weighs ~= false
end

local function Sum(a, b)
	local out = scratch.sum
	wipe(out)
	for stat, amount in pairs(a) do out[stat] = amount end
	for stat, amount in pairs(b) do out[stat] = (out[stat] or 0) + amount end
	return out
end

-- Cached item display metadata (seat, title, titleColor) by link so equipped items are not re-queried per hover.
local function NamedInfo(item)
	local link = Link(item)
	if not link then return nil end
	local kept = scratch.named[link]
	if kept then return kept end
	local name = C_Item.GetItemNameByID(link)
	if not name then
		-- (The card waits on it: said again as it comes in.)
		ns.Await((C_Item.GetItemInfoInstant(link)))
		return nil
	end
	local color = ns.QualityInk and ns.QualityInk(C_Item.GetItemQualityByID(link))
	if not color then
		local data = ColorManager.GetColorDataForItemQuality(C_Item.GetItemQualityByID(link))
		if data then color = ns.Inked(data.color:GetRGB()) end
	end
	local icon = C_Item.GetItemIconByID(link)
	if scratch.namedN >= scratch.NAMED_MOST then
		wipe(scratch.named)
		scratch.namedN = 0
	end
	kept = { seat = icon and ns.IconSeat(icon) or nil, title = name, titleColor = color }
	scratch.named[link], scratch.namedN = kept, scratch.namedN + 1
	return kept
end

-- A band for what is worn, and the stat changes.
--   partner   also replaced (both hands, against a two-hander): named under it the same way
--   with      worn with this one from the bags (one of a pair, against a two-hander): a quiet line
local function Band(worn, rows, partner, with)
	local info = NamedInfo(worn)
	if not info then
		if type(rows) == "table" and rows ~= SAME_STATS_ROWS and #pool.rows < pool.MOST_ROWS then
			for j = 1, #rows do
				if #pool.row < pool.MOST_ROW then pool.row[#pool.row + 1] = rows[j] end
			end
			pool.rows[#pool.rows + 1] = rows
		end
		return nil
	end
	local band = AcquireBand()
	band.seat, band.title, band.titleColor, band.lead = info.seat, info.title, info.titleColor, "Replaces"
	if partner then
		local other = NamedInfo(partner)
		if other then band.others = { other } end
	end
	local paired = with and NamedInfo(with)
	if #rows == 0 then
		if rows ~= SAME_STATS_ROWS and #pool.rows < pool.MOST_ROWS then pool.rows[#pool.rows + 1] = rows end
		if paired then
			rows = AcquireRows()
			local r = AcquireRow()
			r.text, r.quiet = "Same stats", true
			rows[1] = r
		else
			rows = SAME_STATS_ROWS
		end
	end
	if paired then
		local r = AcquireRow()
		r.text, r.quiet = "with " .. UI.Wrap(paired.titleColor or C.text, paired.title) .. " from your bags", true
		table.insert(rows, 1, r)
	end
	band.rows = rows
	return band
end

function Compare.Read(about)
	local data = about.data
	local kind = data.type
	if issecretvalue(kind) or kind ~= Enum.TooltipDataType.Item then return nil end
	local getter = about.info and about.info.getterName
	if about.side or (not issecretvalue(getter) and getter == "GetInventoryItem") then return nil end
	local guid, link = data.guid, data.hyperlink
	if issecretvalue(guid) or issecretvalue(link) then return nil end
	local item = scratch.probe
	if guid then
		item.guid, item.hyperlink = guid, nil
	elseif type(link) == "string" and link ~= "" then
		item.guid, item.hyperlink = nil, link
	else
		return nil
	end
	local found = C_TooltipComparison.GetItemComparisonInfo(item)
	if not found or not found.item then return nil end
	local M = Enum.TooltipComparisonMethod
	quiet = false
	local mine, worn = Stats(item), Stats(found.item)
	local other = found.additionalItems and found.additionalItems[1]
	local bands, on = AcquireList(pool.bands), nil
	if found.method == M.WithBothHands and other then
		scratch.twoWorn[1], scratch.twoWorn[2] = found.item, other
		bands[1] = Band(found.item, Worth(item, scratch.twoWorn) or Changes(mine, Sum(worn, Stats(other))), other)
		on = AcquireList(pool.worn)
		on[1], on[2] = found.item, other
	elseif (found.method == M.WithBagMainHandItem or found.method == M.WithBagOffHandItem) and other then
		-- The game pairs a one-hander against your two-hander with something from your bags (a shield a two-hand
		-- build never wears). With ShyGear it is weighed alone, as its verdict is: no stats of the bag's item in it.
		scratch.oneWorn[1] = found.item
		local worth = Worth(item, scratch.oneWorn)
		if worth then
			bands[1] = Band(found.item, worth)
		else
			bands[1] = Band(found.item, Changes(Sum(mine, Stats(other)), worn), nil, other)
		end
		on = AcquireList(pool.worn)
		on[1] = found.item
	else
		-- Only what your build would put it in place of (a tank's one-hander leaves the shield be); both
		-- when that can't be said.
		local places = AcquireList(pool.worn)
		if Weighed(item, found.item) then places[#places + 1] = found.item end
		if other and Weighed(item, other) then places[#places + 1] = other end
		if #places == 0 then
			places[1] = found.item
			if other then places[2] = other end
		end
		for i = 1, #places do
			local each = places[i]
			scratch.oneWorn[1] = each
			bands[#bands + 1] = Band(each, Worth(item, scratch.oneWorn) or Changes(mine, Stats(each)))
		end
		on = places
	end
	if not bands[1] then
		Compare.Recycle(bands, on)
		return nil
	end
	return bands, on, quiet
end
