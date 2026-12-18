-- Gear saved in an equipment set. It's never offered to drop or sell: a set you swap to is rarely the best you own,
-- so nothing else would know to keep it.
--   Sets.Has(bag, slot)   whether that slot holds a piece of one of your sets

local ADDON, ns = ...
local T = ns.T

local Sets = {}
ns.Sets = Sets

function Sets.Has(bag, slot)
	if not bag or not slot then return false end
	local inSet = C_Container.GetContainerItemEquipmentSetInfo(bag, slot)
	if issecretvalue(inSet) then return false end
	return inSet == true
end

ns.Search.Register({ word = "set", help = "gear in one of your equipment sets", test = function(item)
	return item.live == true and Sets.Has(item.bag, item.slot)
end })

function Sets.Init()
	T:Keep(function(_, bag, slot) return Sets.Has(bag, slot) end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("EQUIPMENT_SETS_CHANGED")
	events:SetScript("OnEvent", function()
		if T.RefreshMarks then T:RefreshMarks() end
	end)
end
