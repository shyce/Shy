-- Sells junk and repairs when a vendor opens (Shift skips both), through Blizzard's Sell Junk and Repair All.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Store = ns.Store

local Vendor = {}
ns.Vendor = Vendor

T.defaults.sellJunk = true
T.defaults.sellReport = true
T.defaults.repair = true
T.defaults.repairGuild = false
T.defaults.repairReport = true

-- Whether a bag is left out of Sell Junk in its settings. SellAllJunkItems skips those bags too.
local function Excluded(bag)
	if bag == Enum.BagIndex.Backpack then return C_Container.GetBackpackSellJunkDisabled() end
	return C_Container.GetBagSlotFlag(bag, Enum.BagSlotFlags.ExcludeJunkSell)
end

local function JunkValue()
	local total, hasFav = 0, false
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
		for slot = 1, Excluded(bag) and 0 or C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.quality == Enum.ItemQuality.Poor and not info.hasNoValue then
				if Store and Store.IsFavorite and Store.IsFavorite(info.itemID) then
					hasFav = true
				else
					local price = select(11, C_Item.GetItemInfo(info.itemID)) or 0
					total = total + price * info.stackCount
				end
			end
		end
	end
	return total, hasFav
end

local function SellJunk()
	local value, hasFav = JunkValue()
	if value == 0 then return end
	if hasFav then
		for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
			for slot = 1, Excluded(bag) and 0 or C_Container.GetContainerNumSlots(bag) do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if info and info.quality == Enum.ItemQuality.Poor and not info.hasNoValue
					and not info.isLocked and not (Store and Store.IsFavorite and Store.IsFavorite(info.itemID)) then
					C_Container.UseContainerItem(bag, slot)
				end
			end
		end
	else
		C_MerchantFrame.SellAllJunkItems()
	end
	if T.db.sellReport then T:Print("sold junk for " .. UI.Money(value)) end
	Shy:Fire("SHY_BAGS_SOLD", value)   -- copper
end
-- A gamepad's menu at a vendor calls these too, in Pad.lua.
Vendor.Junk, Vendor.SellJunk = JunkValue, SellJunk

-- Returns the most the guild pays for repairs now, in copper, and whether that's certain. RepairAllItems(true) charges
-- you what's over it. A bank that reads 0 may only not be loaded yet, so then only the day's limit counts.
function Vendor.GuildFunds()
	if not (IsInGuild() and CanGuildBankRepair()) then return 0, true end
	local limit, bank = GetGuildBankWithdrawMoney(), GetGuildBankMoney()
	if limit == -1 then limit = math.huge end   -- no limit
	if bank > 0 then return math.min(limit, bank), true end
	return limit, limit == 0
end

local function Repair()
	if not CanMerchantRepair() then return end
	local cost, needed = GetRepairAllCost()
	if not needed or cost == 0 then return end
	local funds = T.db.repairGuild and Vendor.GuildFunds() or 0
	if funds > 0 and funds + GetMoney() >= cost then
		RepairAllItems(true)
		if T.db.repairReport then
			local who = funds >= cost and "(guild)" or "(guild paid " .. UI.Money(funds) .. ")"
			T:Print("repaired for " .. UI.Money(cost) .. " " .. Shy.Theme.Wrap(UI.colors.dim, who))
		end
		Shy:Fire("SHY_BAGS_REPAIRED", cost, true)    -- copper, paid by guild
	elseif GetMoney() >= cost then
		RepairAllItems()
		if T.db.repairReport then T:Print("repaired for " .. UI.Money(cost)) end
		Shy:Fire("SHY_BAGS_REPAIRED", cost, false)
	else
		T:Print("not enough gold to repair (" .. UI.Money(cost) .. ")")
	end
end

-- Runs once per profile. Carries over the ShyTweaks settings these features came from.
local function Adopt()
	if T.db.adoptedVendor then return end
	T.db.adoptedVendor = true
	local old = ShyTweaksDB
	if type(old) ~= "table" or type(old.features) ~= "table" then return end
	local options = type(old.options) == "table" and old.options or {}
	if old.features.sellJunk ~= nil then T.db.sellJunk = old.features.sellJunk and true or false end
	if old.features.autoRepair ~= nil then T.db.repair = old.features.autoRepair and true or false end
	local junk, repair = options.sellJunk or {}, options.autoRepair or {}
	if junk.report ~= nil then T.db.sellReport = junk.report and true or false end
	if repair.report ~= nil then T.db.repairReport = repair.report and true or false end
	if repair.guild ~= nil then T.db.repairGuild = repair.guild and true or false end
end

function Vendor.Init()
	ns.Guard(Adopt)
	local events = CreateFrame("Frame")
	events:RegisterEvent("MERCHANT_SHOW")
	events:SetScript("OnEvent", function()
		if IsShiftKeyDown() then return end
		if T.db.sellJunk then ns.Guard(SellJunk) end
		if T.db.repair then ns.Guard(Repair) end
	end)
end
