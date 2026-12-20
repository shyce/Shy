-- The Crates page of the auction house's window: every crate you hold and what it still needs, and the shopping list in
-- the scan bar's place. What you buy comes by mail, so nothing is filled here. Its tab counts the crates ready to fill.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local Page = {}
ns.Page = Page

local list, foot, added
local INSET = { left = 10, right = 12, top = 4, bottom = 6 }   -- as the other pages stand in the window
-- (The list scrolls to the pad by the core, UI.PadArea: Up and Down through the crates are its too.)
local pad = { rowOrder = {}, mem = {}, stops = {} }

local function Focus(to)
	if not (to and to:IsVisible() and UI and UI.PadOn and UI.PadOn() and AuctionHouseFrame) then return false end
	UI.PadAim(AuctionHouseFrame, to)
	if UI.PadFootSoon then UI.PadFootSoon() end
	return true
end

local function RowTarget(row)
	if not (row and row:IsVisible()) then return nil end
	local n = row.many or 0
	if n > 0 then
		local first
		for k = 1, n do
			local b = row.bundles[k]
			if b and b:IsVisible() then
				if b.bar and b.bar:IsShown() then return b end
				first = first or b
			end
		end
		if first then return first end
	end
	return row
end

local function BuyNext()
	local b = foot and foot.button
	if b and b:IsVisible() and not b.dimmed then return b end
	return nil
end

local function FootStops()
	local stops = pad.stops
	wipe(stops)
	if not foot then return stops end
	for _, chip in ipairs(foot.chips or {}) do
		if chip:IsVisible() then stops[#stops + 1] = chip end
	end
	if foot.button and foot.button:IsVisible() then stops[#stops + 1] = foot.button end
	return stops
end

local function FootTarget()
	if pad.mem.foot and pad.mem.foot:IsVisible() then return pad.mem.foot end
	local b = BuyNext()
	if b then return b end
	local stops = FootStops()
	return stops[1]
end

local function ListTarget(preferLast)
	if pad.mem.list and pad.mem.list:IsVisible() then return pad.mem.list end
	local n = #pad.rowOrder
	if n == 0 then return nil end
	return RowTarget(pad.rowOrder[preferLast and n or 1])
end

local function First()
	return BuyNext() or ListTarget(false) or FootTarget()
end

local function Edge(dir, at)
	-- Inside the crates list (a crate row or one of its bundle buttons).
	local rowIdx, bundleIdx
	for i = 1, #pad.rowOrder do
		local row = pad.rowOrder[i]
		if at == row then
			rowIdx = i
			break
		elseif at:GetParent() == row then
			rowIdx = i
			for k = 1, row.many or 0 do
				if row.bundles[k] == at then
					bundleIdx = k
					break
				end
			end
			break
		end
	end
	if rowIdx then
		-- (Past the first crate the pad stays. Past the last it goes down to the shopping list.)
		if dir == "UP" then return true end
		if dir == "DOWN" then
			pad.mem.list = at
			local to = FootTarget()
			if to then return Focus(to) end
			return true
		end
		if (dir == "LEFT" or dir == "RIGHT") and bundleIdx then
			local row = pad.rowOrder[rowIdx]
			local to = row.bundles[dir == "RIGHT" and (bundleIdx + 1) or (bundleIdx - 1)]
			if to and to:IsVisible() then return Focus(to) end
		end
		return true
	end
	-- Inside the shopping list foot (chips and Buy next button).
	if foot and (at == foot.button or at:GetParent() == foot.band) then
		if dir == "UP" then
			pad.mem.foot = at
			local to = ListTarget(true)
			if to then return Focus(to) end
			return true
		end
		if dir == "LEFT" or dir == "RIGHT" then
			local stops = FootStops()
			for i = 1, #stops do
				if stops[i] == at then
					local to = stops[dir == "RIGHT" and (i + 1) or (i - 1)]
					if to and to:IsVisible() then return Focus(to) end
					return true
				end
			end
		end
		return true
	end
	return false
end

local function WirePad(target)
	if not (UI and UI.PadAction and target) then return end
	UI.PadAction(target, "A", { text = function(at)
		if foot and at == foot.button then return at.text and at.text:GetText() or "Buy next" end
		if foot and at and at:GetParent() == foot.band and at.item then
			local auction = Shy.addons.Auction
			local quoted, many, total = auction and auction.Quoted and auction:Quoted()
			if quoted == at.item and many == at.count and total then return "Pay" end
			return "Buy"
		end
		if at and at.item and at:GetParent() and at:GetParent().crate then return "Choose" end
		return ACTION_LABEL_SELECT
	end })
	UI.PadAction(target, "X", { text = function()
		local b = BuyNext()
		return b and (b.text and b.text:GetText() or "Buy next") or nil
	end, run = function()
		local b = BuyNext()
		if b then b:Click() end
	end })
	UI.PadAction(target, "Y", { text = function(at)
		local auction = Shy.addons.Auction
		if at and at.item and auction and auction.Find then return "Find" end
		return nil
	end, run = function(at)
		local auction = Shy.addons.Auction
		if at and at.item and auction and auction.Find then auction:Find(at.item) end
	end })
end

-- (Put in the window once the auction addon is there: at load, or as it comes on. Its tab only while this is on.)
local function Add()
	local auction = Shy.addons.Auction
	if added or not (auction and auction.AddPage) then return end
	added = true
	auction:AddPage({
		key = "crates", label = "Crates", order = 5,
		shown = function() return not T.asleep end,
		Build = function(frame)
			local inner = CreateFrame("Frame", nil, frame)
			inner:SetPoint("TOPLEFT", INSET.left, -INSET.top)
			inner:SetPoint("BOTTOMRIGHT", -INSET.right, INSET.bottom)
			list = ns.List.New(inner)
			WirePad(frame)
		end,
		Draw = function(_, width, height)
			list:Draw(width - INSET.left - INSET.right, height - INSET.top - INSET.bottom)
			wipe(pad.rowOrder)
			for _, row in ipairs(list.rows) do
				if row:IsShown() then
					pad.rowOrder[#pad.rowOrder + 1] = row
					if UI and UI.PadSkip then UI.PadSkip(row, (row.many or 0) > 0) end
				end
			end
		end,
		Count = function()
			return ns.Plan.Ready(), false
		end,
		Keep = function() return T:Count() > 0 end,   -- (a crate held: the next visit opens here again)
		First = First,
		Edge = Edge,
		Foot = {
			Build = function(band, L)
				foot = ns.Wares.New(band, L, "buy")
				WirePad(band)
			end,
			Draw = function(_, width) foot:Draw(width) end,
		},
	})
end
Add()
Shy:On("SHY_JOINED", Add)

-- (The page drawn again while it is in view; out of view, only its tab's count.)
Shy:On("SHY_CRATES", function()
	local auction = Shy.addons.Auction
	if added and auction and auction.Redraw and auction:IsOpen() then auction:Redraw("crates") end
end)
Page.List = function() return list end
Page.Foot = function() return foot end
