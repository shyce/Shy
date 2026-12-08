-- What just came in. A new item glows (the "new" mark); a stack that is new also says how many of it you
-- picked up since you last looked in your bags ("+12"), and the search word "new" finds everything that came
-- in at once. Both follow the New items switch: no setting of their own.
--
-- Counted from when your bags were last shut (or you logged in) and read only while something asks: nothing
-- is counted for bags nobody is looking at.
--
--   Fresh.Seen()      you looked: counted from here
--   Fresh.Came(id)    how many of it came since then; nil for none

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors
local Marks = ns.Marks

local Fresh = {}
ns.Fresh = Fresh

local FIRST, LAST = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4
local base                  -- item id -> how many you carried when you last looked; nil: never counted
local now, stale = {}, true

local function Count(into)
	wipe(into)
	for bag = FIRST, LAST do
		local slots = C_Container.GetContainerNumSlots(bag)
		if type(slots) ~= "number" or issecretvalue(slots) then slots = 0 end
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and not issecretvalue(info) then
				local id, count = info.itemID, info.stackCount
				if id and not issecretvalue(id) then
					if type(count) ~= "number" or issecretvalue(count) then count = 1 end
					into[id] = (into[id] or 0) + count
				end
			end
		end
	end
	return into
end

function Fresh.Seen()
	base = Count(base or {})
	stale = true
end

function Fresh.Came(id)
	if not base then return nil end
	if stale then
		Count(now)
		stale = false
	end
	local came = (now[id] or 0) - (base[id] or 0)
	return came > 0 and came or nil
end

local function New(item)
	return item.live == true and item.source == "bags" and item.bag ~= nil and Marks.IsNew(item.bag, item.slot)
end

-- The count on the slot: a small plate in its top left corner, inside the frame, so the quality color stays.
local function Make(tile)
	local mark = { tile = tile }
	mark.band = tile:CreateTexture(nil, "OVERLAY", nil, 2)
	mark.band:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
	mark.band:SetHeight(11)
	UI.Paint(mark.band, C.bg, 0.88)
	mark.text = UI.Text(tile, "", UI.TYPE.tiny, false, C.good)
	mark.text:SetDrawLayer("OVERLAY", 4)
	mark.text:SetPoint("LEFT", mark.band, "LEFT", 2, 0)
	mark.text:SetWordWrap(false)
	return mark
end

local function Show(mark, came)
	local on = came ~= nil
	mark.band:SetShown(on)
	mark.text:SetShown(on)
	if not on or mark.said == came then return end
	mark.said = came
	mark.text:SetText("+" .. came)
	mark.band:SetWidth(mark.text:GetStringWidth() + 4)
end

-- (After the vendor price, which has the slot's top while you make room.)
Marks.Register({
	id = "came", channel = "top", with = "new", after = "worth",
	test = function(item)
		if not New(item) then return nil end
		local came = Fresh.Came(item.id)
		-- (One thing in a slot of its own is said by its glow alone.)
		if came and (came > 1 or (item.count or 1) > 1) then return came end
	end,
	make = Make,
	show = Show,
})

ns.Search.Register({ word = "new", help = "picked up since you last looked in your bags", test = New })

function Fresh.Init()
	Fresh.Seen()
	local events = CreateFrame("Frame")
	events:RegisterEvent("BAG_UPDATE_DELAYED")
	events:SetScript("OnEvent", function() stale = true end)
end
