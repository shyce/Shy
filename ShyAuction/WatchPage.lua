-- Track page: buy and sell watchlist inside the auction house window, plus a lazy standalone viewer
-- away from the auction house (T:Track / /shy auction track).

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Shop = Shy.Shop
local P = ns.Parts
local WL = ns.Watchlist

local floor, max, min, abs, tonumber, tostring, pairs, ipairs, wipe, sort =
	math.floor, math.max, math.min, math.abs, tonumber, tostring, pairs, ipairs, wipe, table.sort

local L = {
	pad = 10, gap = 8, bar = 28, row = 38, card = 278, cardPad = 10,
	fieldX = 56, chartH = 74,
}

local FILTERS = { "all", "buy", "sell" }
local FILTER_LABELS = { "All", "To buy", "To sell" }
local SORTS = { "ready", "name", "price" }
local SORT_LABELS = { ready = "Ready first", name = "Name", price = "Price" }

-- Bumped on theme changes so visible rows refresh their colors.
local drawn = 0
local ahView, win, winView

local function CoinsText(copper)
	if not (copper and copper > 0) then return "" end
	local g = floor(copper / 10000)
	local s = floor(copper / 100) % 100
	local c = copper % 100
	if g > 0 then
		if c > 0 then return ("%dg %ds %dc"):format(g, s, c) end
		if s > 0 then return ("%dg %ds"):format(g, s) end
		return ("%dg"):format(g)
	end
	if s > 0 then
		if c > 0 then return ("%ds %dc"):format(s, c) end
		return ("%ds"):format(s)
	end
	return ("%dc"):format(c)
end

local function ToneColor(tone)
	if tone == "good" then return C.good end
	if tone == "alert" then return C.alert end
	if tone == "bad" then return C.bad end
	return C.dim
end

local function FindBagLocation(itemID)
	if not (C_Container and C_Container.GetContainerNumSlots and ItemLocation and Enum.BagIndex) then return nil end
	local lastBag = Enum.BagIndex.ReagentBag or 4
	for bag = Enum.BagIndex.Backpack or 0, lastBag do
		local slots = C_Container.GetContainerNumSlots(bag) or 0
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and not info.isLocked and not info.isBound and not issecretvalue(info.itemID) and info.itemID == itemID then
				return ItemLocation:CreateFromBagAndSlot(bag, slot)
			end
		end
	end
	return nil
end

local function RunAction(itemID, mode)
	if not (itemID and ns.Scan.IsOpen() and ns.Window.IsUp()) then return false end
	if mode == "sell" then
		local loc = FindBagLocation(itemID)
		if loc and ns.SellItem then
			ns.SellItem(loc)
			return true
		end
	end
	return T:Find(itemID)
end

local function NextSort(current)
	for i = 1, #SORTS do
		if SORTS[i] == current then return SORTS[(i % #SORTS) + 1] end
	end
	return SORTS[1]
end

local function FocusIn(v, to)
	if not (to and to:IsVisible() and UI.PadOn()) then return false end
	if v.standalone then
		if win then
			UI.PadAim(win, to)
			if UI.PadFootSoon then UI.PadFootSoon() end
			return true
		end
		return false
	end
	return ns.Window.Focus(to)
end

local function RefreshView(v)
	if v.standalone then
		if v.draw then v.draw() end
	else
		ns.Window.Stale()
	end
end

local function BlurCardFields(v)
	local card = v.card
	if not card then return end
	if card.targetBox and card.targetBox:HasFocus() then card.targetBox:ClearFocus() end
	if card.qtyBox and card.qtyBox:HasFocus() then card.qtyBox:ClearFocus() end
	if card.noteBox and card.noteBox:HasFocus() then card.noteBox:ClearFocus() end
end

local function SelectItem(v, id)
	if v.pick ~= id then
		BlurCardFields(v)
		v.pick = id
		v.cardItem = nil
	end
	RefreshView(v)
end

local function AddFromInput(v, raw)
	local id = WL.ParseItem(raw)
	if not id then return false end
	local entry = WL.Add(id, { mode = v.addMode })
	if not entry then return false end
	v.pick = id
	v.cardItem = nil
	if v.addBox then
		v.addBox:SetText("")
		v.addBox:ClearFocus()
	end
	RefreshView(v)
	return true
end

local function AcceptCursor(v)
	if not GetCursorInfo then return false end
	local kind, id = GetCursorInfo()
	if kind ~= "item" or type(id) ~= "number" or issecretvalue(id) then return false end
	if ClearCursor then ClearCursor() end
	local entry = WL.Add(id, { mode = v.addMode })
	if entry then
		v.pick = id
		v.cardItem = nil
		RefreshView(v)
	end
	return true
end

local function MakeEditBox(parent, width, height, placeholder, maxLetters, numeric)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(width, height)
	box:SetAutoFocus(false)
	box:SetFontObject(UI.NameFont(UI.TYPE.note))
	box:SetTextInsets(6, 6, 0, 0)
	if maxLetters then box:SetMaxLetters(maxLetters) end
	if numeric then box:SetNumeric(true) end
	UI.Skin(box, C.bg, C.border)
	if UI.Field then UI.Field(box) end
	if placeholder then
		box.hint = Shop.Text(box, UI.TextFont(UI.TYPE.small), C.dim)
		box.hint:SetPoint("LEFT", 6, 0)
		box.hint:SetPoint("RIGHT", -6, 0)
		box.hint:SetJustifyH("LEFT")
		box.hint:SetWordWrap(false)
		box.hint:SetText(placeholder)
	end
	box:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
	box:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
	box:SetScript("OnTextChanged", function(self)
		if self.hint then self.hint:SetShown(self:GetText() == "") end
	end)
	return box
end

-- Pooled sorting comparators (read pre-computed fields on pooled row records).
local function SortReady(a, b)
	if a.hit ~= b.hit then return a.hit end
	if a.mode ~= b.mode then return a.mode == "buy" end
	if a.name ~= b.name then return a.name < b.name end
	return a.id < b.id
end

local function SortName(a, b)
	if a.name ~= b.name then return a.name < b.name end
	return a.id < b.id
end

local function SortPrice(a, b)
	local pa, pb = a.sortPrice, b.sortPrice
	if pa ~= pb then return pa < pb end
	if a.name ~= b.name then return a.name < b.name end
	return a.id < b.id
end

local function BuildRows(v)
	local ids = WL.Ids(v.filter, v.idScratch)
	local rows, pool = v.rows, v.pool
	wipe(rows)
	for i = 1, #ids do
		local id = ids[i]
		local entry = WL.Get(id)
		if entry then
			local rec = pool[i]
			if not rec then
				rec = { ev = {} }
				pool[i] = rec
			end
			local ev = WL.Evaluate(id, entry, rec.ev)
			rec.id = id
			rec.entry = entry
			rec.mode = entry.mode
			rec.hit = ev.hit
			rec.name = P.Name(id) or ""
			rec.sortPrice = ev.unit or ev.market or math.huge
			rows[#rows + 1] = rec
		end
	end
	if v.sort == "name" then
		sort(rows, SortName)
	elseif v.sort == "price" then
		sort(rows, SortPrice)
	else
		sort(rows, SortReady)
	end
	return rows
end

local function DressRow(v, row)
	if row.wDressed then return end
	row.wDressed = true

	row.hitBar = row:CreateTexture(nil, "OVERLAY")
	row.hitBar:SetWidth(2)
	row.hitBar:SetPoint("TOPLEFT", 0, -2)
	row.hitBar:SetPoint("BOTTOMLEFT", 0, 2)
	UI.Paint(row.hitBar, C.good, 0.9)
	row.hitBar:Hide()

	row.modeBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.modeBg:SetSize(32, 13)
	row.modeBg:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 2)
	row.modeBg:SetColorTexture(1, 1, 1, 0.08)

	row.modeTag = Shop.Text(row, UI.NameFont(UI.TYPE.tiny), C.hot)
	row.modeTag:SetPoint("CENTER", row.modeBg, "CENTER", 0, 0)
	row.modeTag:SetJustifyH("CENTER")

	row.act = Shop.Button(row, nil, function(b)
		local r = b:GetParent()
		if r.id then
			BlurCardFields(v)
			v.pick = r.id
			v.cardItem = nil
			RunAction(r.id, r.wMode)
		end
	end)
	row.act:SetPoint("RIGHT", -6, 0)
	row.act:Say("Buy")
	if UI.PadSkip then UI.PadSkip(row.act, true) end

	row.spark:ClearAllPoints()
	row.spark:SetPoint("RIGHT", -56, 0)

	row.money:ClearAllPoints()
	row.money:SetPoint("TOPRIGHT", -108, -5)
	row.money:SetJustifyH("RIGHT")

	row.word:ClearAllPoints()
	row.word:SetPoint("BOTTOMRIGHT", -108, 5)
	row.word:SetJustifyH("RIGHT")

	row.name:ClearAllPoints()
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -3)
	row.name:SetPoint("RIGHT", row.money, "LEFT", -8, 0)
	row.name:SetWordWrap(false)

	row.sub:ClearAllPoints()
	row.sub:SetPoint("LEFT", row.modeBg, "RIGHT", 6, 0)
	row.sub:SetPoint("RIGHT", row.word, "LEFT", -8, 0)
	row.sub:SetWordWrap(false)

	row:SetScript("OnReceiveDrag", function() AcceptCursor(v) end)
end

local function RowSubText(ev)
	local stock
	if ev.want and ev.want > 0 then
		stock = ("%d/%d"):format(ev.owned, ev.want)
	elseif ev.owned > 0 then
		stock = ("%d in bags"):format(ev.owned)
	else
		stock = "0 held"
	end
	if ev.status and ev.status ~= "" then
		return stock .. "  \194\183  " .. ev.status
	end
	return stock
end

local function FillRow(v, row, i)
	local rec = v.rows[i]
	if not rec then return end
	DressRow(v, row)

	local id, ev = rec.id, rec.ev
	local wStamp = WL.Stamp(id)
	local pStamp = ns.Book.ItemStamp(id)
	local picked = v.pick == id
	local openAH = not v.standalone and ns.Scan.IsOpen()

	if row.wId == id and row.known and row.wStamp == wStamp and row.wPStamp == pStamp
		and row.wOwned == ev.owned and row.wDrawn == drawn and row.wOpen == openAH then
		if row.picked ~= picked then row:Pick(picked) end
		if row.hitBar then row.hitBar:SetShown(ev.hit and not picked) end
		return
	end

	row.wId, row.wStamp, row.wPStamp, row.wOwned, row.wDrawn, row.wOpen = id, wStamp, pStamp, ev.owned, drawn, openAH
	row.wMode = ev.mode

	row:Item(id, ev.owned > 0 and ev.owned or nil, nil, true)

	local isSell = ev.mode == "sell"
	row.modeTag:SetText(isSell and "SELL" or "BUY")
	UI.Ink(row.modeTag, isSell and C.alert or C.hot)
	UI.Paint(row.modeBg, isSell and C.alert or C.hot, 0.14)

	row:Say(RowSubText(ev), ev.hit and ToneColor(ev.tone) or C.dim)

	local shownPrice = isSell and (ev.unit or ev.market) or ev.unit
	if shownPrice and shownPrice > 0 then
		row.money:SetText(UI.Money(shownPrice, true, 12, row.money))
		UI.Ink(row.money, ev.hit and ToneColor(ev.tone) or C.text)
	else
		row.money:SetText("\226\128\148")
		UI.Ink(row.money, C.dim)
	end

	local targetWord
	if ev.target and ev.target > 0 then
		targetWord = (isSell and "\226\137\165 " or "\226\137\164 ") .. UI.Money(ev.target, true, 10, row.word)
	else
		targetWord = "no target"
	end
	if row.wordText ~= targetWord then
		row.wordText = targetWord
		row.word:SetText(targetWord)
	end
	UI.Ink(row.word, ev.hit and ToneColor(ev.tone) or C.dim)

	local tr = (ns.Book.Trend and ns.Book.Trend(id, ev.unit)) or ns.Book.History(id)
	local trColor = (tr and #tr >= 2) and (tr[#tr] < tr[1] and C.good or tr[#tr] > tr[1] and C.bad or C.hot) or C.hot
	row.spark:Set(tr, 44, 16, trColor)

	row.act:SetShown(not v.standalone)
	if not v.standalone then
		row.act:Say(isSell and "Sell" or "Buy")
		row.act:SetOff(not openAH)
	end

	row:Pick(picked)
	row.hitBar:SetShown(ev.hit and not picked)
end

local function CardTarget(v, primary)
	local card = v.card
	if not (card and card:IsVisible()) then return nil end
	if not primary and v.pad.card and v.pad.card:IsVisible() and P.In(v.pad.card, card) then
		return v.pad.card
	end
	if card.primary and card.primary:IsVisible() and not card.primary.dimmed then return card.primary end
	if card.modeSeg and card.modeSeg.buttons and card.modeSeg.buttons[1] and card.modeSeg.buttons[1]:IsVisible() then
		return card.modeSeg.buttons[1]
	end
	if card.remove and card.remove:IsVisible() then return card.remove end
	return nil
end

local function DrawCard(v, width, height)
	local card = v.card
	local id = v.pick
	local entry = id and WL.Get(id) or nil
	if not entry then
		card:Hide()
		v.emptyCard:Show()
		v.cardDrawnId = nil
		return
	end
	v.emptyCard:Hide()
	card:Show()

	local ev = WL.Evaluate(id, entry, v.cardEval)
	local wStamp = WL.Stamp(id)
	local pStamp = ns.Book.ItemStamp(id)
	local openAH = not v.standalone and ns.Scan.IsOpen() and ns.Window.IsUp()
	local tallEnough = (height or 360) >= 330

	if v.cardDrawnId == id and v.cardDrawnKnown and v.cardDrawnStamp == wStamp and v.cardDrawnPrice == pStamp
		and v.cardDrawnOwned == ev.owned and v.cardDrawnTheme == drawn and v.cardDrawnOpen == openAH
		and v.cardDrawnW == width and v.cardDrawnTall == tallEnough then
		return
	end
	v.cardDrawnId, v.cardDrawnStamp, v.cardDrawnPrice = id, wStamp, pStamp
	v.cardDrawnOwned, v.cardDrawnTheme, v.cardDrawnOpen = ev.owned, drawn, openAH
	v.cardDrawnW, v.cardDrawnTall = width, tallEnough

	local name, quality, icon, known = P.Name(id)
	v.cardDrawnKnown = known
	card.icon:SetTexture(icon or 134400)
	card.slot:Quality(quality)
	card.name:SetText(name or ("Item " .. id))
	local qColor = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
	if qColor then card.name:SetTextColor(qColor.r, qColor.g, qColor.b) else UI.Ink(card.name, C.text) end

	local ownedText = P.Owned(id)
	if not ownedText then
		ownedText = ev.owned > 0 and ("%d held across account"):format(ev.owned) or "None held"
	end
	card.owned:SetText(ownedText)

	card.status:SetText(ev.status or "")
	UI.Ink(card.status, ToneColor(ev.tone))

	card.lowVal:SetText(ev.unit and UI.Money(ev.unit, true, 12, card.lowVal) or "\226\128\148")
	UI.Ink(card.lowVal, ev.unit and C.text or C.dim)
	card.mktVal:SetText(ev.market and UI.Money(ev.market, true, 12, card.mktVal) or "\226\128\148")
	UI.Ink(card.mktVal, ev.market and C.text or C.dim)

	local series = ns.Book.Series and ns.Book.Series(id, ev.unit) or nil
	local pts = series and series.points
	local hasChart = tallEnough and pts ~= nil and #pts >= 2
	if hasChart then
		local chColor = pts[#pts].price < pts[1].price and C.good or (pts[#pts].price > pts[1].price and C.bad or C.hot)
		card.chart:Set(series, width, L.chartH, chColor)
		card.chart:Show()
		card.chartHint:Hide()
	else
		card.chart:Hide()
		card.chartHint:SetShown(tallEnough)
	end

	local editorY = hasChart and -172 or (tallEnough and -120 or -94)
	if card.editorY ~= editorY then
		card.editorY = editorY
		card.editor:ClearAllPoints()
		card.editor:SetPoint("TOPLEFT", 0, editorY)
		card.editor:SetPoint("TOPRIGHT", 0, editorY)
	end

	local modeIdx = entry.mode == "sell" and 2 or 1
	if card.modeSeg.selected ~= modeIdx then
		card.syncing = true
		card.modeSeg:Select(modeIdx)
		card.syncing = false
	end

	local changedItem = v.cardItem ~= id
	v.cardItem = id

	if not card.targetBox:HasFocus() then
		local wantTarget = CoinsText(entry.target)
		if changedItem or card.targetBox:GetText() ~= wantTarget then
			card.targetBox:SetText(wantTarget)
		end
	end
	local hasMkt = (ev.market or ev.unit) ~= nil
	card.useMarket:SetShown(hasMkt)
	card.clearTarget:SetShown(entry.target ~= nil)

	card.qtyLabel:SetText(entry.mode == "sell" and "Stock" or "Want")
	if not card.qtyBox:HasFocus() then
		local wantQty = entry.qty and tostring(entry.qty) or ""
		if changedItem or card.qtyBox:GetText() ~= wantQty then
			card.qtyBox:SetText(wantQty)
		end
	end
	if not card.noteBox:HasFocus() then
		local wantNote = entry.note or ""
		if changedItem or card.noteBox:GetText() ~= wantNote then
			card.noteBox:SetText(wantNote)
		end
	end

	if entry.mode == "sell" then
		card.primary:SetLabel(openAH and "Post on Sell" or "Visit AH to sell")
	else
		card.primary:SetLabel(openAH and "Find on Buy" or "Visit AH to buy")
	end
	card.primary:SetPrimary(openAH)
	card.primary:SetUsable(openAH, not openAH and "Open the auction house to buy or sell." or nil)
end

local function DrawView(v, width, height)
	local rows = BuildRows(v)
	-- Keep picked item valid if still present, else default to first visible row.
	local hasPick = false
	if v.pick then
		for i = 1, #rows do
			if rows[i].id == v.pick then
				hasPick = true
				break
			end
		end
	end
	if not hasPick then
		v.pick = rows[1] and rows[1].id or nil
		v.cardItem = nil
	end

	v.sortBtn:SetLabel(SORT_LABELS[v.sort] or SORT_LABELS.ready)
	v.addModeBtn:Say(v.addMode == "sell" and "Sell" or "Buy")
	if v.addModeBtn.SetOn then v.addModeBtn:SetOn(v.addMode == "sell") end
	UI.Ink(v.addModeBtn.text, v.addMode == "sell" and C.alert or C.hot)

	local bodyTop = L.bar + 10
	local listW = max(240, width - L.pad * 2 - L.gap - L.card)
	v.listWell:ClearAllPoints()
	v.listWell:SetPoint("TOPLEFT", L.pad, -bodyTop)
	v.listWell:SetPoint("BOTTOMLEFT", L.pad, 6)
	v.listWell:SetWidth(listW)

	v.cardWell:ClearAllPoints()
	v.cardWell:SetPoint("TOPRIGHT", -L.pad, -bodyTop)
	v.cardWell:SetPoint("BOTTOMRIGHT", -L.pad, 6)
	v.cardWell:SetWidth(L.card)

	local viewH = max(60, height - bodyTop - 22)
	local listInnerW = listW - 16 - ((#rows * L.row) > (viewH + 1) and 7 or 0)
	v.scroll.content:SetWidth(max(100, listInnerW))
	v.list:Lay(#rows, v.fillFn, viewH)
	v.scroll:Update()

	local isEmpty = #rows == 0
	v.emptyText:SetShown(isEmpty)
	if isEmpty then
		if v.filter == "buy" then
			v.emptyText:SetText("No items tracked to buy. Star an item on Buy or add one above.")
		elseif v.filter == "sell" then
			v.emptyText:SetText("No items tracked to sell. Star an item on Sell or add one above.")
		else
			v.emptyText:SetText("Track items you want to buy or sell. Star any item on Buy or Sell, or drop one here.")
		end
	end

	DrawCard(v, L.card - L.cardPad * 2, height - bodyTop - L.cardPad * 2 - 6)
end

local function CommitTarget(v)
	local id = v.cardItem or v.pick
	if not id then return end
	local raw = strtrim(v.card.targetBox:GetText() or "")
	if raw == "" then
		WL.Set(id, { target = false })
		return
	end
	local copper = UI.ParseMoney(raw)
	if copper and copper > 0 then
		WL.Set(id, { target = copper })
	else
		local entry = WL.Get(id)
		v.card.targetBox:SetText(CoinsText(entry and entry.target or nil))
	end
end

local function CommitQty(v)
	local id = v.cardItem or v.pick
	if not id then return end
	local n = tonumber(strtrim(v.card.qtyBox:GetText() or ""))
	if not n or n <= 0 then
		WL.Set(id, { qty = false })
	else
		WL.Set(id, { qty = floor(n) })
	end
end

local function CommitNote(v)
	local id = v.cardItem or v.pick
	if not id then return end
	local text = strtrim(v.card.noteBox:GetText() or "")
	WL.Set(id, { note = text ~= "" and text or false })
end

local function ToggleFocusedMode(v, at)
	local id = (v.list and v.list:Has(at) and at.id) or v.pick
	local entry = id and WL.Get(id) or nil
	if not entry then return end
	WL.Set(id, { mode = entry.mode == "buy" and "sell" or "buy" })
	RefreshView(v)
end

local function RemoveFocused(v, at)
	local id = (v.list and v.list:Has(at) and at.id) or v.pick
	if not id then return end
	if v.pick == id then v.pick, v.cardItem = nil, nil end
	WL.Remove(id)
	RefreshView(v)
end

local function NewViewState(standalone)
	local v = {
		standalone = standalone == true,
		filter = "all",
		sort = "ready",
		addMode = "buy",
		pick = nil,
		cardItem = nil,
		rows = {},
		pool = {},
		idScratch = {},
		cardEval = {},
		pad = {},
	}
	v.fillFn = function(row, i) FillRow(v, row, i) end
	return v
end

-- Step builders shared between AH Track page (run incrementally in Steps) and standalone window (run whole on open).
local function MakeSteps(v, host)
	local steps = {}

	-- Step 1: Top bar filter segments (first button) and sort button.
	steps[1] = function(frame)
		v.root = frame
		local bar = CreateFrame("Frame", nil, frame)
		bar:SetPoint("TOPLEFT", L.pad, -4)
		bar:SetPoint("TOPRIGHT", -L.pad, -4)
		bar:SetHeight(L.bar)
		v.bar = bar

		v.filterSeg = UI.Segments(bar, { FILTER_LABELS[1] }, function(i)
			v.filter = FILTERS[i] or "all"
			if v.scroll then
				v.scroll:Jump(0)
			end
			RefreshView(v)
		end, { height = 24 })
		v.filterSeg:SetPoint("LEFT", 0, 0)
		v.filterSeg:Select(1)

		v.sortBtn = UI.Button(bar, SORT_LABELS.ready, 92, function()
			v.sort = NextSort(v.sort)
			RefreshView(v)
		end)
		v.sortBtn:SetHeight(24)
		v.sortBtn:SetPoint("RIGHT", 0, 0)
		if UI.Help then UI.Help(v.sortBtn, "Sort order", "Click to cycle between ready first, name and price.") end
	end

	-- Step 2: Remaining filter segments.
	steps[2] = function()
		v.filterSeg:Add(FILTER_LABELS[2])
		v.filterSeg:Add(FILTER_LABELS[3])
	end

	-- Step 3: Quick-add input, mode chip, and Add button.
	steps[3] = function()
		local bar = v.bar
		v.addBtn = Shop.Button(bar, "accent", function()
			if not AcceptCursor(v) and v.addBox then
				AddFromInput(v, v.addBox:GetText())
			end
		end)
		v.addBtn:Say("Add")
		v.addBtn:SetHeight(22)
		v.addBtn:SetPoint("RIGHT", v.sortBtn, "LEFT", -6, 0)

		v.addModeBtn = Shop.Chip(bar, "Buy", function()
			v.addMode = v.addMode == "buy" and "sell" or "buy"
			RefreshView(v)
		end)
		v.addModeBtn:SetHeight(22)
		v.addModeBtn:SetPoint("RIGHT", v.addBtn, "LEFT", -4, 0)

		v.addBox = MakeEditBox(bar, 180, 22, "Drop item, paste link, or enter ID", 160, false)
		v.addBox:SetPoint("LEFT", v.filterSeg, "RIGHT", 10, 0)
		v.addBox:SetPoint("RIGHT", v.addModeBtn, "LEFT", -4, 0)
		v.addBox:SetScript("OnEnterPressed", function(self)
			AddFromInput(v, self:GetText())
		end)
		v.addBox:SetScript("OnEscapePressed", function(self)
			self:SetText("")
			self:ClearFocus()
		end)
		v.addBox:SetScript("OnReceiveDrag", function() AcceptCursor(v) end)
		v.addBox:HookScript("OnMouseDown", function() AcceptCursor(v) end)
	end

	-- Step 4: Virtualized list well and scroll area.
	steps[4] = function()
		v.listWell = P.Well(v.root)
		v.listWell:EnableMouse(true)
		v.listWell:SetScript("OnReceiveDrag", function() AcceptCursor(v) end)
		v.listWell:SetScript("OnMouseUp", function() AcceptCursor(v) end)

		v.scroll = UI.ScrollArea(v.listWell, 460, 320, { quiet = true, smooth = true })
		v.scroll:SetPoint("TOPLEFT", 8, -8)
		v.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
		v.scroll:SetScript("OnReceiveDrag", function() AcceptCursor(v) end)

		v.list = P.List(v.scroll, {
			height = L.row,
			click = function(row)
				if AcceptCursor(v) then return end
				if not row.id then return end
				SelectItem(v, row.id)
				if not v.standalone and UI.PadOn() then
					v.pad.rowIndex = row.index
					ns.Window.Draw()
					local to = CardTarget(v, true)
					if to then ns.Window.Step(to, row) end
				end
			end,
		})

		v.emptyText = Shop.Text(v.listWell, UI.TextFont(UI.TYPE.body), C.dim)
		v.emptyText:SetPoint("LEFT", 24, 0)
		v.emptyText:SetPoint("RIGHT", -24, 0)
		v.emptyText:SetJustifyH("CENTER")
		v.emptyText:SetWordWrap(true)
		v.emptyText:Hide()
	end

	-- Step 5: Right inspector card shell and header.
	steps[5] = function()
		v.cardWell = P.Well(v.root, { card = true })

		v.emptyCard = Shop.Text(v.cardWell, UI.TextFont(UI.TYPE.note), C.dim)
		v.emptyCard:SetPoint("LEFT", 18, 0)
		v.emptyCard:SetPoint("RIGHT", -18, 0)
		v.emptyCard:SetJustifyH("CENTER")
		v.emptyCard:SetWordWrap(true)
		v.emptyCard:SetText("Pick a tracked item to set a target price.")

		local card = CreateFrame("Frame", nil, v.cardWell)
		card:SetPoint("TOPLEFT", L.cardPad, -L.cardPad)
		card:SetPoint("BOTTOMRIGHT", -L.cardPad, L.cardPad)
		card:Hide()
		v.card = card

		card.icon = card:CreateTexture(nil, "ARTWORK")
		card.icon:SetSize(36, 36)
		card.icon:SetPoint("TOPLEFT")
		card.slot = Shy.Slot.New(card, { to = card.icon, icon = card.icon, size = 36, hover = false })

		card.tipZone = CreateFrame("Frame", nil, card)
		card.tipZone:SetPoint("TOPLEFT", card.icon, "TOPLEFT", 0, 0)
		card.tipZone:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", 0, 0)
		card.tipZone:EnableMouse(true)
		card.tipZone:SetScript("OnEnter", function()
			if not v.pick then return end
			local tip = UI.GameTipAt(card.tipZone, card.icon)
			if tip then P.ShowItemTip(tip, v.pick) end
		end)
		card.tipZone:SetScript("OnLeave", function() GameTooltip:Hide() end)

		card.name = Shop.Text(card, UI.TitleFont(UI.TYPE.lead), C.text)
		card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
		card.name:SetPoint("RIGHT", 0, 0)
		card.name:SetWordWrap(false)

		card.owned = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
		card.owned:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
		card.owned:SetPoint("RIGHT", 0, 0)
		card.owned:SetWordWrap(false)
	end

	-- Step 6: Price summary and price chart.
	steps[6] = function()
		local card = v.card
		local cardInnerW = L.card - L.cardPad * 2

		card.status = Shop.Text(card, UI.NameFont(UI.TYPE.small), C.good)
		card.status:SetPoint("TOPLEFT", 0, -42)
		card.status:SetPoint("RIGHT", 0, 0)
		card.status:SetWordWrap(false)

		local lowLbl = Shop.Text(card, UI.NameFont(UI.TYPE.tiny), C.dim)
		lowLbl:SetPoint("TOPLEFT", 0, -60)
		lowLbl:SetText("LOWEST")
		card.lowVal = Shop.Text(card, UI.NameFont(UI.TYPE.note), C.text)
		card.lowVal:SetPoint("TOPLEFT", 0, -72)

		local mktLbl = Shop.Text(card, UI.NameFont(UI.TYPE.tiny), C.dim)
		mktLbl:SetPoint("TOPLEFT", floor(cardInnerW / 2), -60)
		mktLbl:SetText("MARKET")
		card.mktVal = Shop.Text(card, UI.NameFont(UI.TYPE.note), C.text)
		card.mktVal:SetPoint("TOPLEFT", floor(cardInnerW / 2), -72)

		card.chart = P.PriceChart(card)
		card.chart:SetPoint("TOPLEFT", 0, -92)
		card.chart:Hide()

		card.chartHint = Shop.Text(card, UI.TextFont(UI.TYPE.small), C.dim)
		card.chartHint:SetPoint("TOPLEFT", 0, -116)
		card.chartHint:SetPoint("RIGHT", 0, 0)
		card.chartHint:SetJustifyH("CENTER")
		card.chartHint:SetText("Scan on another day to see price history")
	end

	-- Step 7: Right inspector mode switch.
	steps[7] = function()
		local card = v.card
		local ed = CreateFrame("Frame", nil, card)
		ed:SetPoint("TOPLEFT", 0, -172)
		ed:SetPoint("TOPRIGHT", 0, -172)
		ed:SetHeight(140)
		card.editor = ed

		local modeLbl = Shop.Text(ed, UI.TextFont(UI.TYPE.small), C.dim)
		modeLbl:SetPoint("TOPLEFT", 0, -5)
		modeLbl:SetText("Track to")
		card.modeSeg = UI.Segments(ed, { "Buy", "Sell" }, function(i)
			if card.syncing or not v.pick then return end
			WL.Set(v.pick, { mode = i == 2 and "sell" or "buy" })
			RefreshView(v)
		end, { height = 22 })
		card.modeSeg:SetPoint("TOPLEFT", L.fieldX, 0)
	end

	-- Step 8: Target price box and helper chips.
	steps[8] = function()
		local card = v.card
		local ed = card.editor
		local cardInnerW = L.card - L.cardPad * 2

		local targetLbl = Shop.Text(ed, UI.TextFont(UI.TYPE.small), C.dim)
		targetLbl:SetPoint("TOPLEFT", 0, -35)
		targetLbl:SetText("Target")
		card.targetBox = MakeEditBox(ed, cardInnerW - L.fieldX, 22, "e.g. 1g 50s", 24, false)
		card.targetBox:SetPoint("TOPLEFT", L.fieldX, -30)
		card.targetBox:SetScript("OnEnterPressed", function(self)
			CommitTarget(v)
			self:ClearFocus()
		end)
		card.targetBox:SetScript("OnEscapePressed", function(self)
			local entry = v.pick and WL.Get(v.pick) or nil
			self:SetText(CoinsText(entry and entry.target or nil))
			self:ClearFocus()
		end)
		card.targetBox:HookScript("OnEditFocusLost", function() CommitTarget(v) end)

		card.useMarket = Shop.Chip(ed, "Use market", function()
			if not v.pick then return end
			local p = ns.Book.Price(v.pick)
			local val = p and (p.market or p.unit) or nil
			if val and val > 0 then
				WL.Set(v.pick, { target = floor(val + 0.5) })
				RefreshView(v)
			end
		end)
		card.useMarket:SetHeight(18)
		card.useMarket:SetPoint("TOPLEFT", L.fieldX, -54)

		card.clearTarget = Shop.Chip(ed, "Clear", function()
			if not v.pick then return end
			WL.Set(v.pick, { target = false })
			RefreshView(v)
		end)
		card.clearTarget:SetHeight(18)
		card.clearTarget:SetPoint("LEFT", card.useMarket, "RIGHT", 4, 0)
	end

	-- Step 9: Quantity and note boxes.
	steps[9] = function()
		local card = v.card
		local ed = card.editor
		local cardInnerW = L.card - L.cardPad * 2

		card.qtyLabel = Shop.Text(ed, UI.TextFont(UI.TYPE.small), C.dim)
		card.qtyLabel:SetPoint("TOPLEFT", 0, -85)
		card.qtyLabel:SetText("Want")
		card.qtyBox = MakeEditBox(ed, 72, 22, "optional", 5, true)
		card.qtyBox:SetPoint("TOPLEFT", L.fieldX, -80)
		card.qtyBox:SetScript("OnEnterPressed", function(self)
			CommitQty(v)
			self:ClearFocus()
		end)
		card.qtyBox:SetScript("OnEscapePressed", function(self)
			local entry = v.pick and WL.Get(v.pick) or nil
			self:SetText(entry and entry.qty and tostring(entry.qty) or "")
			self:ClearFocus()
		end)
		card.qtyBox:HookScript("OnEditFocusLost", function() CommitQty(v) end)

		local noteLbl = Shop.Text(ed, UI.TextFont(UI.TYPE.small), C.dim)
		noteLbl:SetPoint("TOPLEFT", 0, -113)
		noteLbl:SetText("Note")
		card.noteBox = MakeEditBox(ed, cardInnerW - L.fieldX, 22, "optional note", 60, false)
		card.noteBox:SetPoint("TOPLEFT", L.fieldX, -108)
		card.noteBox:SetScript("OnEnterPressed", function(self)
			CommitNote(v)
			self:ClearFocus()
		end)
		card.noteBox:SetScript("OnEscapePressed", function(self)
			local entry = v.pick and WL.Get(v.pick) or nil
			self:SetText(entry and entry.note or "")
			self:ClearFocus()
		end)
		card.noteBox:HookScript("OnEditFocusLost", function() CommitNote(v) end)
	end

	-- Step 10: Action buttons and gamepad shortcuts.
	steps[10] = function()
		local card = v.card
		local cardInnerW = L.card - L.cardPad * 2

		card.remove = UI.Button(card, "Remove", 74, function()
			RemoveFocused(v)
		end)
		card.remove:SetHeight(26)
		card.remove:SetPoint("BOTTOMRIGHT", 0, 0)

		card.primary = UI.Button(card, "Find on Buy", cardInnerW - 80, function()
			if not v.pick then return end
			local entry = WL.Get(v.pick)
			if entry then RunAction(v.pick, entry.mode) end
		end)
		card.primary:SetHeight(26)
		card.primary:SetPoint("BOTTOMLEFT", 0, 0)
		card.primary:SetPoint("RIGHT", card.remove, "LEFT", -6, 0)

		local targetHost = host or v.root
		if targetHost and UI.PadAction then
			UI.PadAction(targetHost, "A", { text = function(at)
				if v.list and v.list:Has(at) then return "Choose" end
				if at == card.primary then return at.text:GetText() end
				if at == card.remove then return "Remove" end
				return ACTION_LABEL_SELECT
			end })
			UI.PadAction(targetHost, "X", {
				text = function(at)
					local id = (v.list and v.list:Has(at) and at.id) or v.pick
					local entry = id and WL.Get(id) or nil
					if not entry then return nil end
					return entry.mode == "buy" and "To sell" or "To buy"
				end,
				run = function(at) ToggleFocusedMode(v, at) end,
			})
			UI.PadAction(targetHost, "Y", {
				text = function(at)
					local id = (v.list and v.list:Has(at) and at.id) or v.pick
					return (id and WL.Get(id)) and "Remove" or nil
				end,
				run = function(at) RemoveFocused(v, at) end,
			})
		end
	end

	-- Pre-warm up to 4 pooled list rows (1 per step) only when items are actually tracked.
	for _ = 1, 4 do
		steps[#steps + 1] = function()
			local want = math.min(4, WL.Count())
			if #v.list.rows >= want then return true end
			v.list:Warm(1, want)
		end
	end

	return steps
end

local function TopControls(v, out)
	wipe(out)
	if v.filterSeg and v.filterSeg.buttons then
		for _, b in ipairs(v.filterSeg.buttons) do
			if b:IsVisible() then out[#out + 1] = b end
		end
	end
	for _, c in ipairs({ v.addBox, v.addModeBtn, v.addBtn, v.sortBtn }) do
		if c and c:IsVisible() then out[#out + 1] = c end
	end
	return out
end

local function CardControls(v, out)
	wipe(out)
	local card = v.card
	if not (card and card:IsVisible()) then return out end
	if card.modeSeg and card.modeSeg.buttons and card.modeSeg.buttons[1] and card.modeSeg.buttons[1]:IsVisible() then
		out[#out + 1] = card.modeSeg.buttons[1]
	end
	for _, c in ipairs({ card.targetBox, card.qtyBox, card.noteBox, card.primary, card.remove }) do
		if c and c:IsVisible() then out[#out + 1] = c end
	end
	return out
end

local function ViewFirst(v)
	local row = v.list and v.list:First()
	if row then return row end
	if v.filterSeg and v.filterSeg.buttons then
		local active = v.filterSeg.buttons[v.filterSeg.selected or 1] or v.filterSeg.buttons[1]
		if active and active:IsVisible() then return active end
	end
	return v.addBox
end

local navScratch = {}
local function ViewEdge(v, dir, at)
	if v.bar and P.In(at, v.bar) then
		if dir == "DOWN" then
			local row = v.list and v.list:First()
			if row then return FocusIn(v, row) end
			local ct = CardTarget(v, false)
			if ct then return FocusIn(v, ct) end
			return true
		end
		if dir == "LEFT" or dir == "RIGHT" then
			local list = TopControls(v, navScratch)
			for i = 1, #list do
				if list[i] == at then
					local nxt = list[dir == "RIGHT" and (i + 1) or (i - 1)]
					if nxt then return FocusIn(v, nxt) end
					return true
				end
			end
		end
		return true
	end
	if v.list and v.list:Has(at) then
		-- (Up and Down within the list are the core's: this is past its first or last row.)
		if dir == "UP" or dir == "DOWN" then
			if dir == "UP" then
				local active = v.filterSeg and v.filterSeg.buttons and (v.filterSeg.buttons[v.filterSeg.selected or 1] or v.filterSeg.buttons[1])
				if active and active:IsVisible() then
					v.pad.rowIndex = at.index
					return FocusIn(v, active)
				end
			end
			return true
		end
		if dir == "RIGHT" then
			v.pad.rowIndex = at.index
			if at.id and v.pick ~= at.id then
				SelectItem(v, at.id)
				if v.standalone then
					if v.draw then v.draw() end
				else
					ns.Window.Draw()
				end
			end
			local ct = CardTarget(v, false)
			if ct then return FocusIn(v, ct) end
			return true
		end
		return true
	end
	if v.cardWell and P.In(at, v.cardWell) then
		if dir == "LEFT" then
			if v.card and at == v.card.remove and v.card.primary:IsVisible() then
				return FocusIn(v, v.card.primary)
			end
			if v.card and v.card.modeSeg and at == v.card.modeSeg.buttons[2] then
				return FocusIn(v, v.card.modeSeg.buttons[1])
			end
			v.pad.card = at
			local row = v.list and (v.list:Row(v.pad.rowIndex) or v.list:First())
			if row then return FocusIn(v, row) end
			return true
		end
		if dir == "RIGHT" then
			if v.card and at == v.card.primary and v.card.remove:IsVisible() then
				return FocusIn(v, v.card.remove)
			end
			if v.card and v.card.modeSeg and at == v.card.modeSeg.buttons[1] and v.card.modeSeg.buttons[2] then
				return FocusIn(v, v.card.modeSeg.buttons[2])
			end
			return true
		end
		if dir == "UP" or dir == "DOWN" then
			local list = CardControls(v, navScratch)
			for i = 1, #list do
				if list[i] == at or (v.card and v.card.modeSeg and P.In(at, v.card.modeSeg) and list[i] == v.card.modeSeg.buttons[1]) then
					local nxt = list[dir == "DOWN" and (i + 1) or (i - 1)]
					if nxt then return FocusIn(v, nxt) end
					return true
				end
			end
			return true
		end
		return true
	end
	return false
end

---------------------------------------------------------------------------
-- Auction House "Track" page (order = 3.5, between Auctions and Farm)
---------------------------------------------------------------------------

ahView = NewViewState(false)
local Steps = MakeSteps(ahView)
local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end
local function Draw(_, width, height)
	DrawView(ahView, width, height)
end
local function Count()
	local ready = WL.ReadyCount()
	if ready > 0 then return ready, true end
	local total = WL.Count()
	if total > 0 then return total, false end
	return nil, false
end
local function First()
	return ViewFirst(ahView)
end
local function Edge(dir, at)
	return ViewEdge(ahView, dir, at)
end

ns.AddPage({
	key = "watch",
	label = "Track",
	order = 3.5,
	Steps = Steps,
	Build = Build,
	Draw = Draw,
	Count = Count,
	First = First,
	Edge = Edge,
	Keep = function() return WL.Count() > 0 end,   -- (something tracked: the next visit opens here again)
})

---------------------------------------------------------------------------
-- Lazy standalone "Auction Track" window away from the Auction House
---------------------------------------------------------------------------

local function DrawStandalone()
	if not (win and win:IsVisible() and winView) then return end
	local w, h = UI.BodySize(win)
	if issecretvalue(w) or not w or w <= 0 then w = 780 end
	if issecretvalue(h) or not h or h <= 0 then h = 470 end
	local top = UI.HEAD.window.line + UI.LINE + 6
	DrawView(winView, floor(w), floor(h - top))
end

local winOpen = false

local function EnsureStandalone()
	if win then return win end
	win = UI.Window({
		id = "shyauctiontrack",
		name = "ShyAuctionTrackWindow",
		portrait = "Interface\\Icons\\INV_Misc_Coin_02",
		title = "Auction Track",
		width = 780,
		height = 470,
		point = { "CENTER", "CENTER", 0, 0 },
		shown = function() return winOpen end,
		onClose = function() winOpen = false end,
		head = { size = "window", title = "Auction Track", icon = T.mark },
		grip = { flow = function() DrawStandalone() end, min = { 620, 380 } },
	})
	win:Hide()
	local body = UI.Body(win)
	local top = UI.HEAD.window.line + UI.LINE + 6
	local holder = CreateFrame("Frame", nil, body)
	holder:SetPoint("TOPLEFT", 0, -top)
	holder:SetPoint("BOTTOMRIGHT", 0, 4)

	winView = NewViewState(true)
	winView.draw = DrawStandalone
	local wSteps = MakeSteps(winView, win)
	for _, step in ipairs(wSteps) do step(holder) end

	if UI.PadFirst then UI.PadFirst(win, function() return ViewFirst(winView) end) end
	win:HookScript("OnShow", function()
		winOpen = true
		DrawStandalone()
	end)
	win:HookScript("OnHide", function() winOpen = false end)
	return win
end

local function OpenTrack(toggle)
	if ns.Scan.IsOpen() and ns.Window.IsUp() then
		if win and win:IsShown() then
			winOpen = false
			win:Hide()
		end
		local ok = ns.Window.Open("watch")
		if ok and UI.PadOn and UI.PadOn() then ns.Window.Aim() end
		return ok
	end
	local w = EnsureStandalone()
	if toggle and w:IsShown() then
		winOpen = false
		w:Hide()
		return true
	end
	winOpen = true
	Shy.HUD.Update(w)
	w:Show()
	DrawStandalone()
	return true
end

local function RefreshStandalone()
	if win and win:IsVisible() then DrawStandalone() end
end

Shy:On("SHY_THEME", function()
	drawn = drawn + 1
	if win then
		if not Shy.WhenSeen(win, win, DrawStandalone) then DrawStandalone() end
	end
end)

ns.WatchPage = {
	Open = OpenTrack,
	RefreshStandalone = RefreshStandalone,
	Parts = function() return ahView end,
	Window = function() return win, winView end,
}
