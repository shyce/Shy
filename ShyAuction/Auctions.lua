-- Auctions: three figures (what you have on the auction house, how many are undercut, what sold today), Check undercuts
-- and one-click Cancel undercut, then your listings: each price and whether it is the cheapest or undercut (by what your
-- last scan or search saw), time left as a bar, Cancel.
-- An auction can't be reposted in place: one cancelled (its deposit lost) or run out comes back by mail, and is posted
-- again from Sell once you have it, so an undercut row says which to do. Sold ones say the gold is in your mail.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Shop = Shy.Shop
local P = ns.Parts

local L = { row = 38, figure = 54, soon = 4 * 3600 }

local page, figures, listWell, scroll, list
local mine = {}
local checkQueue, checkTotal, checking = {}, 0, false

-- Your listings, with what the book says of each: { id, item, key, quantity, unit, sold, left, buyout, under }.
local function Read()
	wipe(mine)
	for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
		local item = a.itemKey and a.itemKey.itemID
		if item and not issecretvalue(item) and a.buyoutAmount and not issecretvalue(a.buyoutAmount) then
			-- The auction house gives a listing's price each; a sale's, the whole of it.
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
	-- Undercut first, then the rest by time left, sold last.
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

local function Figure(parent)
	local f = P.Well(parent, { card = true })
	f:SetHeight(L.figure)
	f.word = Shop.Text(f, UI.NameFont(UI.TYPE.tiny), C.dim)
	f.word:SetPoint("TOPLEFT", 10, -8)
	f.value = Shop.Text(f, UI.NameFont(UI.TYPE.lead), C.text)
	f.value:SetPoint("BOTTOMLEFT", 10, 8)
	f.aside = Shop.Text(f, UI.TextFont(UI.TYPE.small), C.dim)
	f.aside:SetPoint("LEFT", f.value, "RIGHT", 6, -1)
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

-- Made in two steps, the figures then the list, so the window can make it in turns while another page is up.
local Steps = {
	function(frame)
		page = frame
		figures = {}
		for i = 1, 3 do figures[i] = Figure(page) end
		figures[1].word:SetText("LISTED")
		figures[2].word:SetText("UNDERCUT")
		figures[3].word:SetText("SOLD")

		figures[1].check = Shop.Chip(figures[1], "Check undercuts", CheckUndercuts)
		figures[1].check:SetHeight(18)
		figures[1].check:SetPoint("TOPRIGHT", -8, -6)

		figures[2].cancel = Shop.Button(figures[2], "accent", CancelNextUndercut)
		figures[2].cancel:Say("Cancel next")
		figures[2].cancel:SetPoint("TOPRIGHT", -8, -6)
		figures[2].cancel:Hide()
	end,
	function()
		listWell = P.Well(page)
		listWell:SetPoint("TOPLEFT", 10, -(L.figure + 12))
		listWell:SetPoint("BOTTOMRIGHT", -10, 6)
		scroll = UI.ScrollArea(listWell, 600, 300, { quiet = true, smooth = true })
		scroll:SetPoint("TOPLEFT", 8, -8)
		scroll:SetPoint("BOTTOMRIGHT", -8, 8)
		list = P.List(scroll, { height = L.row, spark = false, click = function(row)
			if not row.id then return end
			T:Find(row.id)
			ns.Window.Aim()   -- (on a gamepad: onto the item on Buy, the row gone with its page)
		end })
		page:SetScript("OnShow", function() ns.Owned() end)
		-- The gamepad's keys on the page: A finds the item on Buy, X cancels the auction the pad is on, Y the next
		-- one undercut.
		local function Cancel(at)
			local b = at and (at.cancel or (at:GetParent() and at:GetParent().cancel == at and at))
			return b and b:IsVisible() and not b.off and b or nil
		end
		local function Next()
			local b = figures[2].cancel
			return b:IsVisible() and not b.off and b or nil
		end
		UI.PadAction(page, "A", { text = function(at)
			if at and at.id and at:GetParent() == scroll.content then return "Find" end
			return ACTION_LABEL_SELECT
		end })
		UI.PadAction(page, "X", { text = function(at) return Cancel(at) and "Cancel" or nil end,
			run = function(at) local b = Cancel(at) if b then b:Click() end end })
		UI.PadAction(page, "Y", { text = function() return Next() and "Cancel next" or nil end,
			run = function() local b = Next() if b then b:Click() end end })
	end,
}
local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

-- A row's own pieces: time left as a bar, Cancel.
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
	local each = math.floor((width - 20 - 16) / 3)
	for i, f in ipairs(figures) do
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", 10 + (i - 1) * (each + 8), -4)
		f:SetWidth(each)
	end
	figures[1].value:SetText(UI.Money(onHouse, true, 16, figures[1].value))
	figures[1].aside:SetText(("%d listings"):format(listings))
	local open = ns.Scan.IsOpen()
	figures[1].check:SetShown(open and listings > 0)
	if figures[1].check:IsShown() then
		local done = checkTotal - #checkQueue
		figures[1].check:Say(checking and ("Checking %d/%d..."):format(math.max(1, done), math.max(1, checkTotal)) or "Check undercuts")
		if figures[1].check.SetOn then figures[1].check:SetOn(checking) end
	end

	figures[2].value:SetText(tostring(under))
	figures[2].aside:SetText(under > 0 and "cancel and post again, or let them run out" or "you're the cheapest")
	UI.SetBorder(figures[2], under > 0 and C.bad or C.border)
	figures[2].cancel:SetShown(open and under > 0)

	figures[3].value:SetText(sold > 0 and UI.Money(soldGold, true, 16, figures[3].value) or "0")
	figures[3].aside:SetText(sold > 0 and "the gold is in your mail" or "")
	UI.SetBorder(figures[3], sold > 0 and C.alert or C.border)

	local viewH = height - L.figure - 34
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

ns.AddPage({ key = "auctions", label = "Auctions", order = 3, Steps = Steps, Build = Build, Draw = Draw, Count = Count })
-- (Exposed for inspection.)
ns.AuctionsPage = { Parts = function() return list, figures end, CheckUndercuts = CheckUndercuts, CancelNextUndercut = CancelNextUndercut }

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
