-- What to sell at a vendor, each with a reason, for the vendor window's sell page to show and sell in one press.
-- Built from make room's list (Room.lua) and unbound gear ShyGear calls no use to you. Priced by Shy.Price.
--   junk       grey items and what is left of finished quests                                   checked
--   outgrown   bound gear ShyGear rates worse or that you can't use                              checked
--   plain      materials and unbound gear the auction house pays no more for than a vendor (or no price) checked
--   house      what the auction house pays more for than a vendor: listed to see, not sold unless ticked unchecked
--   misc       everything else in your bags a vendor buys, and what you kept                    unchecked
-- What you untick is kept for AGAIN levels, then offered again. Kept at the highest level, it's kept for good.
--   T:SaleList()            { groups = { { key, rows = { row } } }, count, value } (checked ones counted); a row:
--                           { id, name, quality, icon, link, count, value (the vendor's, all of it), house (the
--                           house's, all of it, less its cut, or nil), auctionable (the auction house takes it),
--                           best ("vendor" | "auction": where it fetches more), why, checked, kind,
--                           slots = { { bag, slot } } }
--   T:SaleCheck(id, on)     ticked or not (unticking what is checked by default keeps it)
--   T:Sell(rows)            sells those rows' stacks, a few a second (the first at once). Returns how many
--   T:Selling()             the sale's progress: nil, or { done, of }

local ADDON, ns = ...
local T = ns.T
local Store = ns.Store

local Sellout = {}
ns.Sellout = Sellout

T.defaults.keptFromSale = {}   -- [itemID] = the level it was kept at, or true: kept for good (at the highest level)

-- The family's prices (Shy.Price). None until the client restarts with the ShyCore that has them.
local Price = Shy.Price

local AGAIN = 10                 -- levels before something kept is asked about again
local PACE = 0.2                 -- seconds between two sales
local GROUPS = { "junk", "outgrown", "plain", "house", "misc" }
local CLASS = { Weapon = Enum.ItemClass.Weapon, Armor = Enum.ItemClass.Armor }
local BAGS = { Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag }   -- every bag you carry, the reagent bag too
local ORDINARY = Enum.BagIndex.Bag_4
local HEARTHSTONE = 6948

local ticked = {}                -- this visit: [id] = true / false as ticked by hand
local sale                       -- { queue, at, done, of, value } while selling
local NONE = {}

-- Reusable scratch tables and pools for Sellout.List() so vendor open / bag updates avoid table & closure churn.
local rowsScratch = {}
local takenScratch = {}
local rowPool, rowPoolN = {}, 0
local slotPool, slotPoolN = {}, 0
local groupBuckets = { junk = {}, outgrown = {}, plain = {}, house = {}, misc = {} }
local groupWrappers = {
	junk = { key = "junk", rows = groupBuckets.junk },
	outgrown = { key = "outgrown", rows = groupBuckets.outgrown },
	plain = { key = "plain", rows = groupBuckets.plain },
	house = { key = "house", rows = groupBuckets.house },
	misc = { key = "misc", rows = groupBuckets.misc },
}
local outScratch = { groups = {}, count = 0, value = 0 }

local function CompareRows(a, b)
	if a.value ~= b.value then return a.value > b.value end
	return a.id < b.id
end

local function AcquireSlot(bag, slot)
	slotPoolN = slotPoolN + 1
	local rec = slotPool[slotPoolN]
	if not rec then
		rec = { bag = bag, slot = slot }
		slotPool[slotPoolN] = rec
	else
		rec.bag, rec.slot = bag, slot
	end
	return rec
end

local function AcquireRow(id, name, quality, icon, link)
	rowPoolN = rowPoolN + 1
	local r = rowPool[rowPoolN]
	if not r then
		r = { slots = {} }
		rowPool[rowPoolN] = r
	else
		wipe(r.slots)
		Shy.Pool.Touch(r)   -- (another item's row now: a list drawn from it draws it again)
	end
	r.id, r.name, r.quality, r.icon, r.link = id, name, quality, icon, link
	r.count, r.value = 0, 0
	r.tier, r.over, r.gear, r.house, r.best, r.why, r.checked, r.kind, r.auctionable = nil, nil, nil, nil, nil, nil, nil, nil, nil
	return r
end

local function Level() return UnitLevel("player") or 1 end
local function Top() return GetMaxLevelForPlayerExpansion() end

-- Kept, and not yet due to be asked about again.
local function Kept(id)
	local at = T.db.keptFromSale[id]
	if at == true then return true end
	return type(at) == "number" and Level() < at + AGAIN
end

local function Vendor(id) return Price and Price.Vendor(id) or nil end
local function House(id, count) return Price and Price.Fetch(id, count) or nil end

-- ShyGear's verdict on gear. Returns its kind ("worse", "cant", "upgrade", ...), or nil.
local function Verdict(link)
	local gear = Shy.addons.Gear
	if not (gear and gear.Judge and link) then return nil end
	local ok, verdict = pcall(gear.Judge, gear, link)
	return ok and type(verdict) == "table" and verdict.kind or nil
end

-- Makes a row for an item, or adds its stack to the row it already has.
local function Add(rows, info, bag, slot, sell, kind, gear, auctionable)
	local id = info.itemID
	local r = rows[id]
	if not r then
		r = AcquireRow(id, info.itemName, info.quality, info.iconFileID, info.hyperlink)
		r.kind, r.gear, r.auctionable = kind, gear, auctionable
		rows[id] = r
	end
	r.count = r.count + (info.stackCount or 1)
	r.value = r.value + sell * (info.stackCount or 1)
	r.slots[#r.slots + 1] = AcquireSlot(bag, slot)
	return r
end

-- Single pass over carried bags for unbound gear ShyGear calls no use to you and everything else a vendor buys.
-- Skips items already added from Room.List() (`taken`) so GetContainerItemInfo runs once per slot instead of twice.
local function ScanRest(rows, taken)
	for bag = BAGS[1], BAGS[2] do
		local slots = C_Container.GetContainerNumSlots(bag)
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			if id and not issecretvalue(id) and not taken[id] and not info.hasNoValue and not Store.IsFavorite(id) then
				local sell = Vendor(id)
				if sell and sell > 0 then
					local existing = rows[id]
					if existing and existing.gear then
						Add(rows, info, bag, slot, sell, nil, existing.gear, true)
					elseif existing and existing.kind == "misc" then
						Add(rows, info, bag, slot, sell, "misc", nil, existing.auctionable)
					else
						local addedGear = false
						if bag <= ORDINARY and not info.isBound and (info.quality or 0) >= Enum.ItemQuality.Common then
							local _, _, _, equip, _, class = C_Item.GetItemInfoInstant(id)
							if (class == CLASS.Weapon or class == CLASS.Armor) and equip and equip ~= "" then
								local kind = Verdict(info.hyperlink)
								if kind == "worse" or kind == "cant" then
									Add(rows, info, bag, slot, sell, nil, kind, true)
									addedGear = true
								end
							end
						end
						if not addedGear and id ~= HEARTHSTONE then
							local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
							if not (quest and (quest.isQuestItem or quest.questID)) then
								local r = Add(rows, info, bag, slot, sell, "misc", nil, (info.quality or 0) > 0 and not info.isBound)
								r.why = r.why or select(6, C_Item.GetItemInfo(id)) or ""
							end
						end
					end
				end
			end
		end
	end
end

function Sellout.List()
	wipe(rowsScratch)
	wipe(takenScratch)
	rowPoolN, slotPoolN = 0, 0
	local rows = rowsScratch
	-- Make room's list: junk (1), plain materials (2), outgrown bound gear (3). One row per item.
	for _, e in ipairs(ns.Room and ns.Room.List() or NONE) do
		local r = rows[e.id]
		if not r then
			r = AcquireRow(e.id, e.name, e.quality, e.icon, e.link)
			r.tier, r.over, r.auctionable = e.tier, e.over, e.tier == 2
			rows[e.id] = r
			takenScratch[e.id] = true
		end
		r.count = r.count + (e.count or 1)
		r.value = r.value + (e.value or 0)
		r.slots[#r.slots + 1] = AcquireSlot(e.bag, e.slot)
	end
	ScanRest(rows, takenScratch)
	for id, r in pairs(rows) do
		if r.kind == nil then
			if Kept(id) then
				r.kind, r.why = "misc", "you're keeping it"
			elseif r.tier == 1 then
				r.kind, r.why = "junk", r.over and "left from a finished quest" or "junk"
			elseif r.tier == 3 then
				local kind = Verdict(r.link)
				r.kind, r.why = "outgrown", kind == "cant" and "you can't use it" or "worse than what you wear"
			else
				r.house = House(id, r.count)
				if Price and Price.Better(r.value, r.house) == "auction" then
					r.kind, r.why = "house", "worth listing"
				elseif r.gear and not r.house then
					r.kind, r.why = "house", "no auction price yet"
				else
					r.kind = "plain"
					r.why = r.house and "the auction house pays no more"
						or (r.gear == "cant" and "you can't use it" or r.gear and "worse than what you wear" or "no market for it")
				end
			end
		end
	end
	for _, key in ipairs(GROUPS) do wipe(groupBuckets[key]) end
	local count, value = 0, 0
	for id, r in pairs(rows) do
		if r.auctionable and r.house == nil then r.house = House(id, r.count) end
		r.best = (r.auctionable and Price) and Price.Better(r.value, r.house) or "vendor"
		local default = r.kind ~= "house" and r.kind ~= "misc"
		if ticked[id] ~= nil then r.checked = ticked[id] else r.checked = default end
		local bucket = groupBuckets[r.kind]
		bucket[#bucket + 1] = r
		if r.checked then count, value = count + 1, value + r.value end
	end
	local outGroups = outScratch.groups
	wipe(outGroups)
	outScratch.count, outScratch.value = count, value
	for _, key in ipairs(GROUPS) do
		local list = groupBuckets[key]
		if #list > 0 then
			table.sort(list, CompareRows)
			outGroups[#outGroups + 1] = groupWrappers[key]
		end
	end
	return outScratch
end

-- Unticking what is checked by default keeps it (Kept). Ticking what isn't checked by default remembers nothing.
function Sellout.Check(id, on, kind)
	ticked[id] = on and true or false
	if kind == "house" or kind == "misc" then return end
	if on then
		T.db.keptFromSale[id] = nil
	else
		T.db.keptFromSale[id] = Level() >= Top() and true or Level()
	end
end

-- The visit ended. Hand ticks are forgotten. What was kept stays kept.
function Sellout.Forget()
	wipe(ticked)
end

local function Next()
	if not sale then return end
	local item = table.remove(sale.queue, 1)
	if not item or not MerchantFrame:IsShown() then
		if sale.value > 0 then Shy:Fire("SHY_BAGS_SOLD", sale.value) end
		sale = nil
		Shy:Fire("SHY_BAGS_SALE", "done")
		return
	end
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	if info and info.itemID == item.id and not info.isLocked then
		C_Container.UseContainerItem(item.bag, item.slot)
		sale.value = sale.value + (item.each or 0) * (info.stackCount or 1)
	end
	sale.done = sale.done + 1
	Shy:Fire("SHY_BAGS_SALE", "progress", sale.done, sale.of)
	C_Timer.After(PACE, Next)
end

function Sellout.Sell(rows)
	if sale or not MerchantFrame:IsShown() then return 0 end
	local queue = {}
	for _, r in ipairs(rows) do
		if not Store.IsFavorite(r.id) then
			local each = r.count > 0 and r.value / r.count or 0
			for _, s in ipairs(r.slots) do queue[#queue + 1] = { bag = s.bag, slot = s.slot, id = r.id, each = each } end
		end
	end
	if #queue == 0 then return 0 end
	sale = { queue = queue, done = 0, of = #queue, value = 0 }
	local of = #queue
	Next()   -- the first at once, from the press
	return of
end

function Sellout.Selling()
	return sale and { done = sale.done, of = sale.of } or nil
end

function T:SaleList() return Sellout.List() end
function T:SaleCheck(id, on, kind) Sellout.Check(id, on, kind) end
function T:Sell(rows) return Sellout.Sell(rows) end
function T:Selling() return Sellout.Selling() end

function Sellout.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("MERCHANT_CLOSED")
	events:SetScript("OnEvent", function()
		Sellout.Forget()
		if sale then sale.queue = {} end
	end)
end
