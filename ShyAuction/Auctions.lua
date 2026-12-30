-- Auctions page: your listings with undercut checks and cancelling. An auction can't be reposted in place.
-- A cancelled one (deposit lost) or an expired one comes back by mail, to be posted again from Sell.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Shop = Shy.Shop
local P = ns.Parts

local L = { row = 38, figure = 38, soon = 4 * 3600 }

local page, bar, figures, listWell, scroll, list
local mine = {}
local checkQueue, checkTotal, checking = {}, 0, false

-- Your listings, with what the book says about each: { id, item, key, quantity, unit, sold, left, buyout, under }.
local function Read()
	wipe(mine)
	for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
		local item = a.itemKey and a.itemKey.itemID
		if item and not issecretvalue(item) and a.buyoutAmount and not issecretvalue(a.buyoutAmount) then
			-- The auction house gives a listing's price per item, but a sale's price for the whole stack.
			local quantity = math.max(1, a.quantity or 1)
			local sold = a.status == Enum.AuctionStatus.Sold
			local unit = sold and math.floor(a.buyoutAmount / quantity + 0.5) or a.buyoutAmount
			local price = ns.Book.Price(item)
			local entry = {
				id = a.auctionID, item = item, key = a.itemKey, quantity = quantity, unit = unit, sold = sold,
				left = a.timeLeftSeconds, buyout = sold and a.buyoutAmount or a.buyoutAmount * quantity,
			}
			if not entry.sold and price and price.unit and price.unit < unit then entry.under = price.unit end
			mine[#mine + 1] = entry
		end
	end
	table.sort(mine, function(a, b)
		if a.sold ~= b.sold then return b.sold end
		if (a.under ~= nil) ~= (b.under ~= nil) then return a.under ~= nil end
		return (a.left or 0) < (b.left or 0)
	end)
end

local function StepCheck()
	if not ns.Scan.IsOpen() or #checkQueue == 0 then
		checking, checkTotal = false, 0
		wipe(checkQueue)
		ns.Window.Stale()
		return
	end
	local key = table.remove(checkQueue, 1)
	ns.Search(key)
	ns.Window.Stale()
end

-- True while the check runs. It takes any search answer as its next step, so other searches wait for it.
function ns.CheckingUndercuts() return checking end

local function CheckUndercuts()
	if not ns.Scan.IsOpen() or checking then return end
	Read()
	wipe(checkQueue)
	local seen = {}
	for _, a in ipairs(mine) do
		if not a.sold and a.item and not seen[a.item] then
			seen[a.item] = true
			checkQueue[#checkQueue + 1] = a.key or C_AuctionHouse.MakeItemKey(a.item)
		end
	end
	checkTotal = #checkQueue
	if checkTotal == 0 then return end
	checking = true
	StepCheck()
end

local function CancelNextUndercut()
	if not ns.Scan.IsOpen() then return end
	for _, a in ipairs(mine) do
		if not a.sold and a.under and a.id then
			if not C_AuctionHouse.CanCancelAuction or C_AuctionHouse.CanCancelAuction(a.id) ~= false then
				ns.Note("CancelAuction", a.id)
				C_AuctionHouse.CancelAuction(a.id)
				return
			end
		end
	end
end

local function Segment(parent, divider)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(L.figure)
	if divider then
		f.div = f:CreateTexture(nil, "ARTWORK")
		f.div:SetWidth(1)
		f.div:SetPoint("TOPLEFT", 0, -7)
		f.div:SetPoint("BOTTOMLEFT", 0, 7)
		UI.Paint(f.div, C.border, UI.RULE.line)
	end
	f.word = Shop.Text(f, UI.NameFont(UI.TYPE.tiny), C.dim)
	f.word:SetPoint("TOPLEFT", 10, -5)
	f.value = Shop.Text(f, UI.NameFont(UI.TYPE.body), C.text)
	f.value:SetPoint("BOTTOMLEFT", 10, 6)
	f.aside = Shop.Text(f, UI.TextFont(UI.TYPE.small), C.dim)
	f.aside:SetPoint("LEFT", f.value, "RIGHT", 6, 0)
	f.aside:SetPoint("RIGHT", -8, 0)
	f.aside:SetWordWrap(false)
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self)
		if UI.Tip and P.Truncated(self.aside) then
			UI.Tip(self, self.word:GetText(), self.aside:GetText(), { side = "TOP" })
		end
	end)
	f:SetScript("OnLeave", function(self)
		if UI.TipHide then UI.TipHide(self) else GameTooltip:Hide() end
	end)
	return f
end

-- Built in small steps so the window can build it in turns while another page is up.
local Steps = {
	function(frame)
		page = frame
		bar = P.Well(page)
		bar:SetPoint("TOPLEFT", 10, -4)
		bar:SetPoint("TOPRIGHT", -10, -4)
		bar:SetHeight(L.figure)
		figures = {}
		figures[1] = Segment(bar, false)
		figures[1].word:SetText("LISTED")
		figures[1].check = Shop.Chip(figures[1], "Check undercuts", CheckUndercuts)
		figures[1].check:SetHeight(18)
		figures[1].check:SetPoint("RIGHT", -8, 0)
		figures[1].aside:SetPoint("RIGHT", figures[1].check, "LEFT", -6, 0)
	end,
	function()
		figures[2] = Segment(bar, true)
		figures[2].word:SetText("UNDERCUT")
		figures[2].cancel = Shop.Button(figures[2], "accent", CancelNextUndercut)
		figures[2].cancel:Say("Cancel next")
		figures[2].cancel:SetPoint("RIGHT", -8, 0)
		figures[2].cancel:Hide()
		figures[2].aside:SetPoint("RIGHT", figures[2].cancel, "LEFT", -6, 0)
	end,
	function()
		figures[3] = Segment(bar, true)
		figures[3].word:SetText("SOLD")
		figures[3].ledger = Shop.Chip(figures[3], "Ledger", function()
			local bags = Shy.addons.Bags
			if bags and bags.Ledger then bags:Ledger() end
		end)
		figures[3].ledger:SetHeight(18)
		figures[3].ledger:SetPoint("RIGHT", -8, 0)
		figures[3].ledger:Hide()
		figures[3].aside:SetPoint("RIGHT", figures[3].ledger, "LEFT", -6, 0)
		if UI.PadSkip then UI.PadSkip(figures[3].ledger, true) end
	end,
	function()
		listWell = P.Well(page)
		listWell:SetPoint("TOPLEFT", 10, -(L.figure + 10))
		listWell:SetPoint("BOTTOMRIGHT", -10, 6)
		scroll = UI.ScrollArea(listWell, 600, 300, { quiet = true, smooth = true })
		scroll:SetPoint("TOPLEFT", 8, -8)
		scroll:SetPoint("BOTTOMRIGHT", -8, 8)
		list = P.List(scroll, { height = L.row, spark = false, click = function(row)
			if not row.id then return end
			T:Find(row.id)
			ns.Window.Aim()   -- on a gamepad: moves to the item on Buy, since the row left with its page
		end })
		page:SetScript("OnShow", function() ns.Owned() end)
		local function Cancel(at)
			local b = at and (at.cancel or (at:GetParent() and at:GetParent().cancel == at and at))
			return b and b:IsVisible() and not b.off and b or nil
		end
		local function Next()
			local b = figures[2].cancel
			return b:IsVisible() and not b.off and b or nil
		end
		local function CanCheck()
			local b = figures[1].check
			return b:IsVisible() and not checking and b or nil
		end
		UI.PadAction(page, "A", { text = function(at)
			if list and list:Has(at) then return "Find" end
			return ACTION_LABEL_SELECT
		end })
		UI.PadAction(page, "X", { text = function(at) return Cancel(at) and "Cancel" or nil end,
			run = function(at) local b = Cancel(at) if b then b:Click() end end })
		UI.PadAction(page, "Y", { text = function()
			if Next() then return "Cancel next" end
			if CanCheck() then return "Check undercuts" end
			return nil
		end, run = function()
			local b = Next() or CanCheck()
			if b then b:Click() end
		end })
	end,
}
for _ = 1, 4 do
	Steps[#Steps + 1] = function() list:Warm(1, 4) end
end
local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

local function Dress(row)
	if row.cancel then return end
	row.bar = CreateFrame("Frame", nil, row)
	row.bar:SetSize(70, 4)
	row.bar:SetPoint("RIGHT", -96, -6)
	row.bar.well = row.bar:CreateTexture(nil, "BACKGROUND")
	row.bar.well:SetAllPoints()
	row.bar.well:SetColorTexture(0, 0, 0, 0.55)
	row.bar.fill = row.bar:CreateTexture(nil, "ARTWORK")
	row.bar.fill:SetPoint("TOPLEFT")
	row.bar.fill:SetPoint("BOTTOMLEFT")
	row.bar.fill:SetColorTexture(1, 1, 1, 1)
	row.left = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	row.left:SetPoint("BOTTOMLEFT", row.bar, "TOPLEFT", 0, 3)
	row.cancel = Shop.Button(row, nil, function(b)
		local id = b:GetParent().auctionID
		if id then
			ns.Note("CancelAuction", id)
			C_AuctionHouse.CancelAuction(id)
		end
	end)
	row.cancel:Say("Cancel")
	row.cancel:SetPoint("RIGHT", -8, 0)
	if UI.PadSkip then UI.PadSkip(row.cancel, true) end
	row.money:ClearAllPoints()
	row.money:SetPoint("TOPRIGHT", -186, -6)
	row.word:ClearAllPoints()
	row.word:SetPoint("BOTTOMRIGHT", -186, 6)
	row.word:SetJustifyH("RIGHT")
	row.money:SetJustifyH("RIGHT")
	row.name:ClearAllPoints()
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -2)
	row.name:SetPoint("RIGHT", row.money, "LEFT", -12, 0)
end

local function Draw(_, width, height)
	Read()
	local onHouse, listings, under, sold, soldGold = 0, 0, 0, 0, 0
	for _, a in ipairs(mine) do
		if a.sold then
			sold, soldGold = sold + 1, soldGold + a.buyout
		else
			onHouse, listings = onHouse + a.buyout, listings + 1
			if a.under then under = under + 1 end
		end
	end
	local innerW = math.max(300, width - 20)
	local each = math.floor(innerW / 3)
	for i, f in ipairs(figures) do
		if f.w ~= each then
			f.w = each
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", (i - 1) * each, 0)
			f:SetWidth(i == 3 and (innerW - 2 * each) or each)
		end
	end
	figures[1].value:SetText(UI.Money(onHouse, true, 12, figures[1].value))
	figures[1].aside:SetText(("%d listings"):format(listings))
	local open = ns.Scan.IsOpen()
	figures[1].check:SetShown(open and listings > 0)
	if figures[1].check:IsShown() then
		local done = checkTotal - #checkQueue
		figures[1].check:Say(checking and ("Checking %d/%d..."):format(math.max(1, done), math.max(1, checkTotal)) or "Check undercuts")
		if figures[1].check.SetOn then figures[1].check:SetOn(checking) end
	end

	figures[2].value:SetText(tostring(under))
	UI.Ink(figures[2].value, under > 0 and C.bad or (listings > 0 and C.good or C.dim))
	figures[2].aside:SetText(under > 0 and "cancel or let run out" or (listings > 0 and "all cheapest" or ""))
	figures[2].cancel:SetShown(open and under > 0)

	figures[3].value:SetText(sold > 0 and UI.Money(soldGold, true, 12, figures[3].value) or "0")
	UI.Ink(figures[3].value, sold > 0 and C.alert or C.dim)
	figures[3].aside:SetText(sold > 0 and "in your mail" or "")
	if figures[3].ledger then
		local bags = Shy.addons.Bags
		figures[3].ledger:SetShown(bags ~= nil and bags.Ledger ~= nil)
	end

	local viewH = height - L.figure - 32
	scroll.content:SetWidth(width - 36 - ((#mine * L.row) > (viewH + 1) and 7 or 0))
	list:Lay(#mine, function(row, i)
		local a = mine[i]
		Dress(row)
		row.auctionID = a.id
		row:Item(a.item, a.quantity)
		row:Say(("%d in the listing · %s in all"):format(a.quantity, UI.Money(a.buyout, true, 10, row.sub)))
		row.money:SetText(("%s each"):format(UI.Money(a.unit, true, 12, row.money)))
		if a.sold then
			row.word:SetText("sold, the gold is in your mail")
			UI.Ink(row.word, C.alert)
		elseif a.under then
			local soon = a.left and a.left < L.soon
			row.word:SetText(("%s is lower: %s"):format(UI.Money(a.under, true, 10, row.word), soon and "let it run out" or "cancel, post again"))
			UI.Ink(row.word, C.bad)
		else
			row.word:SetText("the cheapest")
			UI.Ink(row.word, C.good)
		end
		row.cancel:SetShown(not a.sold)
		if not a.sold and C_AuctionHouse.CanCancelAuction then
			row.cancel:SetOff(C_AuctionHouse.CanCancelAuction(a.id) == false)
		elseif not a.sold then
			row.cancel:SetOff(false)
		end
		row.bar:SetShown(not a.sold and a.left ~= nil)
		row.left:SetShown(not a.sold and a.left ~= nil)
		if a.left and not a.sold then
			local hours = a.left / 3600
			row.left:SetText(hours >= 1 and ("%d h left"):format(math.floor(hours)) or ("%d min left"):format(math.ceil(a.left / 60)))
			row.bar.fill:SetWidth(math.max(1, 70 * math.min(1, a.left / (24 * 3600))))
			Shy.Theme.Tint(row.bar.fill, Shy.Theme.Accent)
		end
		row:Pick(false)
	end, height - L.figure - 34)
	scroll:Update()
end

local function Count()
	local sold = 0
	for _, a in ipairs(mine) do
		if a.sold then sold = sold + 1 end
	end
	return sold, sold > 0
end

local function First()
	local row = list and list:First()
	if row then return row end
	if figures and figures[2] and figures[2].cancel:IsVisible() then return figures[2].cancel end
	if figures and figures[1] and figures[1].check:IsVisible() then return figures[1].check end
	return nil
end

local function Edge(dir, at)
	if list and list:Has(at) then
		-- The core handles Up and Down within the list. This runs past its first or last row.
		if dir == "UP" or dir == "DOWN" then
			if dir == "UP" and figures then
				local top = (figures[1].check:IsVisible() and figures[1].check)
					or (figures[2].cancel:IsVisible() and figures[2].cancel)
				if top then return ns.Window.Focus(top) end
			end
			return true
		end
		return true
	end
	if figures and (at == figures[1].check or at == figures[2].cancel) then
		if dir == "DOWN" then
			local row = list and list:First()
			if row then return ns.Window.Focus(row) end
			return true
		end
		if dir == "RIGHT" and at == figures[1].check and figures[2].cancel:IsVisible() then
			return ns.Window.Focus(figures[2].cancel)
		end
		if dir == "LEFT" and at == figures[2].cancel and figures[1].check:IsVisible() then
			return ns.Window.Focus(figures[1].check)
		end
		return true
	end
	return false
end

local function Summary()
	local active, sold, undercut, soldGold = 0, 0, 0, 0
	for i = 1, #mine do
		local a = mine[i]
		if a.sold then
			sold = sold + 1
			soldGold = soldGold + (a.buyout or 0)
		else
			active = active + 1
			if a.under then undercut = undercut + 1 end
		end
	end
	return active, sold, undercut, soldGold
end

ns.AddPage({ key = "auctions", label = "Auctions", order = 3, Steps = Steps, Build = Build, Draw = Draw, Count = Count, First = First, Edge = Edge })
-- For tests.
ns.AuctionsPage = { Parts = function() return list, figures end, CheckUndercuts = CheckUndercuts, CancelNextUndercut = CancelNextUndercut, Summary = Summary }

local events = CreateFrame("Frame")
for _, event in ipairs({
	"OWNED_AUCTIONS_UPDATED", "AUCTION_CANCELED", "AUCTION_HOUSE_AUCTION_CREATED",
	"AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
	"COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
}) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", Shy.Clocked("auction: your auctions", function(_, event)
	if event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_CANCELED" or event == "AUCTION_HOUSE_AUCTION_CREATED" then
		ns.Owned()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		checking, checkTotal = false, 0
		wipe(checkQueue)
	elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
		if checking then StepCheck() end
		if ns.Window.Page() == "auctions" then
			Read()
			ns.Window.Stale()
		end
	else
		Read()
		ns.Window.Stale()
	end
end))
