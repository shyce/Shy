-- Compares an item with what you have equipped, for the item's card (Compare.Read).
--
-- The result is a list of "bands", one for each equipped item it would replace: that item's name, then the stat
-- changes. With ShyGear, each change also says what it's worth to you ("+3 Agility", "+1.4% damage").
--
-- Bands and rows are pooled tables. Wing.lua keeps them on cards and hands them back when no card uses them
-- (Compare.Recycle and the others), so don't hold on to one elsewhere.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Compare = {}
ns.Compare = Compare

local function Link(item)
	if item.guid then return C_Item.GetItemLinkByGUID(item.guid) end
	return item.hyperlink
end

-- "+3" and so on for common changes, made once.
local signedCache = {}
for i = -50, 100 do signedCache[i] = ("%+d"):format(i) end

local function Signed(amount)
	local rounded = math.floor(amount + 0.5)
	if math.abs(amount - rounded) < 0.05 then
		return signedCache[rounded] or ("%+d"):format(rounded)
	end
	return ("%+.1f"):format(amount)
end

-- Returns a stat's name from its key. The game has no name for some keys, such as resistances. ShyGear knows those.
-- Without it, the name is made from the key.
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

local statsOf = { by = {}, n = 0, MOST = 32 }   -- by: link -> stats. gear: whose names they use (Name)
local NONE = {}   -- never write to this

-- Returns an item's stats as { name = amount }. The table is cached, so don't change it. The game can list one stat
-- under two keys (ITEM_MOD_NATURE_RESISTANCE_SHORT and RESISTANCE3_NAME). Only the larger amount counts.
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
-- Sorts DPS first, then armor, then the rest by name.
local leading, leadingGear = {}, false
local function ByLead(a, b)
	local fa, fb = leading[a] or 9, leading[b] or 9
	if fa ~= fb then return fa < fb end
	return a < b
end

-- `scratch` is reused by every comparison. Tables that end up on a card come from `pool`.
local scratch = { by = {}, order = {}, stats = {}, wornLinks = {}, before = {}, sum = {}, uncountedMine = {}, uncountedWorn = {},
	probe = {}, oneWorn = {}, twoWorn = {}, named = {}, namedN = 0, NAMED_MOST = 32 }
local pool = { bands = Shy.Pool.New(16), band = Shy.Pool.New(32), rows = Shy.Pool.New(32), row = Shy.Pool.New(128),
	worn = Shy.Pool.New(16) }
local SAME_STATS_ROWS = { { text = "Same stats", quiet = true } }
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: item stats, by link", function()
		wipe(statsOf.by)
		statsOf.n = 0
		wipe(scratch.named)
		scratch.namedN = 0
		for _, each in pairs(pool) do each:Clear() end
	end, function() return statsOf.n + scratch.namedN + pool.row:Size() end)
end

local function AcquireRow() return pool.row:Get() end
local function AcquireRows() return pool.rows:Get() end
local function AcquireBand() return pool.band:Get() end
local function AcquireList(bucket) return bucket:Get() end

-- Puts a list and its rows back. SAME_STATS_ROWS is shared, so it must never go in the pool.
local function PutRows(rows)
	if type(rows) ~= "table" or rows == SAME_STATS_ROWS then return end
	for j = 1, #rows do pool.row:Put(rows[j]) end
	pool.rows:Put(rows)
end

function Compare.RecycleBand(b)
	if type(b) ~= "table" then return end
	PutRows(b.rows)
	b.rows, b.others = nil, nil
	pool.band:Put(b)
end

function Compare.RecycleWorn(worn)
	if type(worn) == "table" then pool.worn:Put(worn) end
end

function Compare.RecycleBandsList(bands)
	if type(bands) == "table" then pool.bands:Put(bands) end
end

function Compare.Recycle(bands, worn)
	if type(bands) == "table" then
		for i = 1, #bands do Compare.RecycleBand(bands[i]) end
		Compare.RecycleBandsList(bands)
	end
	Compare.RecycleWorn(worn)
end

-- Returns a row for each stat that differs. Both parameters are { name = amount }.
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

-- Like Stats, but only the stats ShyGear doesn't count, written into `out`.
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

-- Set during Compare.Read when ShyGear has no answer, maybe because the item is still loading. Wing.lua then asks
-- again later.
local quiet = false

-- Returns a row for each change with what ShyGear says it's worth, then the stats it doesn't count. nil if ShyGear
-- isn't used here or has no answer. `worn` is the list of items being replaced.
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
	pool.rows:Put(uncounted)
	return rows
end

-- Returns false only when ShyGear says your build would never replace `worn` with `mine`.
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

-- Returns an item's icon, name and quality color, cached. nil until the game has loaded its name.
local function NamedInfo(item)
	local link = Link(item)
	if not link then return nil end
	local kept = scratch.named[link]
	if kept then return kept end
	local name = C_Item.GetItemNameByID(link)
	if not name then
		-- Wing.lua rebuilds the card when the item arrives.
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

-- Returns the band for one equipped item, or nil if its name isn't loaded. Takes over `rows`.
--   partner   a second item that is replaced too, when a two-hander replaces both hands
--   with      an item from your bags that the change includes, when a one-hander replaces a two-hander
local function Band(worn, rows, partner, with)
	local info = NamedInfo(worn)
	if not info then
		PutRows(rows)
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
		if rows ~= SAME_STATS_ROWS then pool.rows:Put(rows) end
		if paired then
			-- A row is added below, so this can't be SAME_STATS_ROWS.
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

-- Returns the bands, the equipped items they replace, and `quiet`. nil if there's nothing to compare, the item is
-- one you're wearing, or anything is secret.
--   about.info, about.data   the tooltip's first info and its data
--   about.side               true for the game's comparison tooltips, which are skipped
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
		-- When a one-hander would replace your two-hander, the game adds something from your bags for the other hand.
		-- ShyGear leaves that item out of its verdict, so its worth is shown without it too.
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
		-- Only slots your build would use it in. A tank's one-hander isn't compared with the shield.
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
