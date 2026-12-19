-- Your auctions, in their own window that docks beside the bags window (Shy.HUD's `dock`). It shows the auctions
-- of the character the bags window shows, as last seen at an auctioneer: sold, undercut, listed, then expired.
-- Undercuts use ShyAuction's prices, and only for the character you're on, since those prices are your market's.
-- An undercut is cancelled and posted again, since an auction can't be reposted in place.
--   AuctionWindow.Toggle()   AuctionWindow.IsShown()   AuctionWindow.Refresh()

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Store, Takeover, Window, Views = ns.Store, ns.Takeover, ns.Window, ns.Views

local AuctionWindow = {}
ns.AuctionWindow = AuctionWindow
T.defaults.pins = {}   -- window -> kept up whether the bags are open or not ("auctions")

local L = {
	w = 320, edge = 8, top = 35,           -- the window's default width, its margin, the list's top under the head
	least = { 0, 0 },                      -- the smallest you can size its body to: what it shows needs (Lay measures)
	figures = 48, figGap = 10,             -- the three figures' band: a word, the figure, a line under it
	row = 36, slot = 26, most = 9,         -- a row, its picture, the most rows before the list scrolls
	head = 26, between = 4,                -- a group's head, and the gap after a group
	foot = 17, meter = 64, day = 86400,    -- the footer; a time-left meter, and what fills it (a day)
	side = 104,                            -- a row's right column: its time over the meter
}
local GROUPS = {
	{ key = "sold", name = "Sold", say = "On its way to your mail" },
	{ key = "under", name = "Undercut", say = "Cancel and post again" },
	{ key = "up", name = "Listed" },
	{ key = "back", name = "Back in your mail", say = "Ran out" },
}
local WORDS = {
	title = "Auctions", theirs = "%s auctions", soldHead = "SOLD", upHead = "LISTED", underHead = "UNDERCUT",
	coming = "on its way to your mail", nothingSold = "nothing yet", listings = "%d listings", listing = "1 listing",
	cancel = "cancel and post again", cheapest = "you're the cheapest", noPrices = "no prices yet",
	inMail = "on its way to you", toCancel = "cancel and post again", allCheapest = "you're the cheapest",
	each = "%s each  \194\183  %s in all", back = "in your mailbox",
	soldAgo = "sold %s", yours = "yours %s  \194\183  cheapest %s", seen = "seen %s", live = "at the auction house now",
	notSeen = "Not seen yet. Visit an auctioneer on %s to see them.", none = "No auctions.",
	open = "Open at the auction house", visit = "visit an auctioneer to update",
}

local box, win
local P = {}
local wanted = false
local folds = {}        -- group -> folded, for the session
local building = false

local function Coins(copper, size, at)
	return UI.Money(math.floor((copper or 0) + 0.5), true, size, at)
end

-- Returns the character the bags window shows, while the window is up and asked for.
-- Pinned, it stays up whether the bags are open or not, until unpinned or closed.
local function Pinned()
	return T.db.pins and T.db.pins.auctions == true
end

local function Showing()
	if not Takeover.IsOn() then return nil end
	if not (Pinned() or (wanted and Takeover.Visible())) then return nil end
	return Window.Looked()
end

function AuctionWindow.IsShown()
	return box ~= nil and box:IsShown()
end

-- Reads an auction: price each and in total, and the auction house's cheapest where it's below yours.
-- The auction house gives a listing's price each and a sale's price in total.
local function Read(c, isMe)
	local now = ns.Now()
	local auction = Shy.addons.Auction
	local groups = { sold = {}, under = {}, up = {}, back = {} }
	local sold, up, under = 0, 0, 0
	for _, a in ipairs(c.auctions or {}) do
		local id = Store.ItemID(a.item)
		local n = math.max(1, a.n or 1)
		local price = a.buyout or a.bid or 0
		local r = { a = a, id = id, n = n }
		if a.sold then
			r.all, r.each = price, price / n
			sold = sold + price
			table.insert(groups.sold, r)
		else
			r.each, r.all = price, price * n
			if a.exp and a.exp <= now then
				table.insert(groups.back, r)
			else
				up = up + r.all
				local book = isMe and auction and id and auction:Price(id)
				if book and book.unit and book.unit < r.each then
					r.cheapest = book.unit
					under = under + 1
					table.insert(groups.under, r)
				else
					table.insert(groups.up, r)
				end
			end
		end
	end
	table.sort(groups.sold, function(x, y) return (x.a.soldAt or 0) > (y.a.soldAt or 0) end)
	for _, key in ipairs({ "under", "up" }) do
		table.sort(groups[key], function(x, y) return (x.a.exp or math.huge) < (y.a.exp or math.huge) end)
	end
	return groups, { sold = sold, up = up, under = under, listed = #groups.up + #groups.under, priced = auction ~= nil and isMe }
end

local function Figure(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(L.figures)
	f.label = Window.Rounded(f, 9, C.dim)
	f.label:SetPoint("TOPLEFT", 0, -3)
	f.label:SetPoint("RIGHT", f, "RIGHT", -2, 0)
	f.label:SetJustifyH("LEFT")
	f.label:SetWordWrap(false)
	f.value = Window.Rounded(f, 15)
	f.value:SetPoint("TOPLEFT", 0, -14)
	f.value:SetPoint("RIGHT", f, "RIGHT", -2, 0)
	f.value:SetJustifyH("LEFT")
	f.value:SetWordWrap(false)
	f.sub = Window.Rounded(f, 10, C.dim)
	f.sub:SetPoint("TOPLEFT", 0, -33)
	f.sub:SetPoint("RIGHT", f, "RIGHT", -2, 0)
	f.sub:SetJustifyH("LEFT")
	f.sub:SetWordWrap(false)
	f.rule = f:CreateTexture(nil, "ARTWORK")
	f.rule:SetWidth(1)
	f.rule:SetPoint("TOPLEFT", -L.figGap / 2, -4)
	f.rule:SetPoint("BOTTOMLEFT", -L.figGap / 2, 4)
	UI.Paint(f.rule, C.border, UI.RULE.faint)
	return f
end

local function Row(i)
	local row = P.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, P.list.content)
	row:SetHeight(L.row)
	row.hot = row:CreateTexture(nil, "BACKGROUND")
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.hot, UI.HOVER.row)
	row.hot:Hide()
	row.pic = CreateFrame("Frame", nil, row)
	row.pic:SetSize(L.slot, L.slot)
	row.pic:SetPoint("LEFT", 2, 0)
	row.icon = row.pic:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	row.slot = Shy.Slot.New(row.pic, { icon = row.icon, size = L.slot, hover = false })
	row.count = row.pic:CreateFontString(nil, "OVERLAY")
	row.slot:Count(row.count)
	row.right = Window.Rounded(row, 10.5, C.dim)
	row.right:SetPoint("TOPRIGHT", -4, -6)
	row.right:SetJustifyH("RIGHT")
	row.track = row:CreateTexture(nil, "ARTWORK")
	row.track:SetSize(L.meter, 3)
	row.track:SetPoint("BOTTOMRIGHT", -4, 9)
	UI.Paint(row.track, C.bg, 1)
	row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.fill:SetHeight(3)
	row.fill:SetPoint("LEFT", row.track, "LEFT")
	row.fill:SetColorTexture(1, 1, 1, 1)
	row.name = Window.Rounded(row, 12)
	row.name:SetPoint("TOPLEFT", L.slot + 10, -5)
	row.name:SetPoint("RIGHT", row, "RIGHT", -(L.side + 10), 0)
	row.name:SetWordWrap(false)
	row.name:SetJustifyH("LEFT")
	row.sub = Window.Rounded(row, 10, C.dim)
	row.sub:SetPoint("BOTTOMLEFT", L.slot + 10, 6)
	row.sub:SetPoint("RIGHT", row, "RIGHT", -(L.side + 10), 0)
	row.sub:SetWordWrap(false)
	row.sub:SetJustifyH("LEFT")
	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		if not self.id then return end
		UI.GameTipAt(self)   -- off the row's top right corner, so its name stays in view
		GameTooltip:SetItemByID(self.id)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self)
		local at = Shy.addons.Auction
		if self.id and at and at.IsOpen and at:IsOpen() and at.Find then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			at:Find(self.id)
		end
	end)
	P.rows[i] = row
	return row
end

local function Head(i)
	local h = P.heads[i]
	if h then return h end
	h = UI.GroupHead(P.list.content, { height = L.head, rail = 13, gutter = 26, right = 4, foldSize = 18, line = true,
		tip = function(self) return self.name, self.say end,
		click = function(self, button)
			if button ~= "LeftButton" or not self.key then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			folds[self.key] = not folds[self.key] or nil
			AuctionWindow.Refresh()
		end })
	P.heads[i] = h
	return h
end

-- A row's words: its name, its price line, and its right column (its money drawn at `at`'s size).
local function Texts(r, key, at)
	local _, _, _, name = Store.Fact(r.id or 0)
	local each, all = Coins(r.each, 10, at), Coins(r.all, 10, at)
	local price = key == "under" and WORDS.yours:format(each, Coins(r.cheapest, 10, at))
		or (r.n > 1 and WORDS.each:format(each, all) or each)
	local a, right = r.a, nil
	if key == "sold" then
		right = a.soldAt and WORDS.soldAgo:format(ns.Ago(a.soldAt)) or WORDS.inMail
	elseif key == "back" then
		right = WORDS.back
	else
		right = Views.Left(a.exp or ns.Now())
	end
	return name or C_Item.GetItemNameByID(r.id or 0) or "", price, right
end

local function FillRow(row, r, key)
	row.id = r.id
	local _, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(r.id or 0)
	local q = Store.Fact(r.id or 0)
	quality = quality or q
	row.icon:SetTexture(icon or C_Item.GetItemIconByID(r.id or 0) or 134400)
	row.slot:Quality(quality)
	row.count:SetText(r.n > 1 and r.n or "")
	local name, price, right = Texts(r, key, row.sub)
	row.name:SetText(name)
	local color = quality and ColorManager.GetColorDataForItemQuality(quality)
	if color then row.name:SetTextColor(color.r, color.g, color.b) else UI.Ink(row.name, C.text) end
	local a = r.a
	local live = key == "up" or key == "under"
	row.track:SetShown(live)
	row.fill:SetShown(live)
	row.sub:SetText(price)
	if key == "under" then
		UI.Ink(row.sub, C.bad)
	else
		UI.Ink(row.sub, key == "sold" and C.alert or C.dim)
	end
	row.right:SetText(right)
	if key == "sold" then
		UI.Ink(row.right, C.alert)
	elseif key == "back" then
		UI.Ink(row.right, C.dim)
	else
		local left = a.exp and (a.exp - ns.Now()) or 0
		local _, soon = Views.Left(a.exp or ns.Now())
		local tone = key == "under" and C.bad or ((soon and left < 3 * 3600) and C.alert or C.good)
		UI.Ink(row.right, key == "under" and C.bad or C.dim)
		row.fill:SetWidth(math.max(1, L.meter * math.max(0, math.min(1, left / L.day))))
		UI.Paint(row.fill, tone, 0.9)
	end
	row:SetAlpha(key == "back" and 0.7 or 1)
end

-- The three figures' words: { label, value, sub } each, the value's money drawn at `at`'s size.
local function Told(sums, at)
	return {
		{ WORDS.soldHead, sums.sold > 0 and Coins(sums.sold, 15, at) or "0", sums.sold > 0 and WORDS.inMail or WORDS.nothingSold },
		{ WORDS.upHead, Coins(sums.up, 15, at), sums.listed == 1 and WORDS.listing or WORDS.listings:format(sums.listed) },
		{ WORDS.underHead, sums.priced and tostring(sums.under) or "\226\128\147",
			not sums.priced and WORDS.noPrices or (sums.under > 0 and WORDS.toCancel or WORDS.allCheapest) },
	}
end

local function Figures(sums, width)
	local each = math.floor((width - 2 * L.figGap) / 3)
	for i, f in ipairs(P.figures) do
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", L.edge + (i - 1) * (each + L.figGap), -L.top)
		f:SetWidth(each)
		f.rule:SetShown(i > 1)
		local told = Told(sums, f.value)[i]
		f.label:SetText(told[1])
		f.value:SetText(told[2])
		f.sub:SetText(told[3])
	end
	UI.Ink(P.figures[1].value, sums.sold > 0 and C.alert or C.dim)
	UI.Ink(P.figures[2].value, C.text)
	UI.Ink(P.figures[3].value, sums.under > 0 and C.bad or (sums.priced and C.good or C.dim))
end

-- The least its body can be (in L.least, which its grip reads) for what it shows, measured in its own fonts: every
-- row's price line whole and its name's first word, the figures, the footer, the title, the empty-state words
-- wrapped. Folded groups count too, so opening one never needs a wider window.
local function Least(groups, sums, none, seen, side)
	local Wide, Lead = Views.Wide, Views.Lead
	local R = P.rulers
	local text = 0
	for _, g in ipairs(GROUPS) do
		for _, r in ipairs(groups[g.key]) do
			local name, price = Texts(r, g.key, R.sub)
			text = math.max(text, Lead(R.name, name), Wide(R.sub, price))
		end
	end
	local need = text > 0 and (22 + 6 + L.slot + 10 + text + L.side + 10) or 0
	local fig = 0
	for _, told in ipairs(Told(sums, P.figures[1].value)) do
		local f = P.figures[1]
		fig = math.max(fig, Wide(f.label, told[1]), Wide(f.value, told[2]), Wide(f.sub, told[3]))
	end
	-- (Each figure is a third of what the gaps leave, rounded down, and its words stand 2 in from its right.)
	need = math.max(need, 3 * (fig + 2) + 2 * L.figGap + 2)
	-- (The footer: when it was seen at its left, 6 in; the link or the hint at its right, taking `side`.)
	need = math.max(need, 6 + Wide(P.seen, seen) + (side > 0 and (10 + side) or 0))
	local widest = Views.Wrapped(P.none, none, 1)
	need = math.max(need, widest + 8)
	local l, _, r = UI.BodyIn(win)
	local named = (P.head.x or 0) + Wide(P.head.title, P.head.title:GetText()) + 10 + (P.head.right or 0) - l - r
	L.least[1] = math.max(need + 2 * L.edge, named)
	local _, tall = Views.Wrapped(P.none, none, L.least[1] - 2 * L.edge - 8)
	L.least[2] = L.top + L.figures + 6 + math.max(L.row, tall > 0 and (8 + tall + 4) or 0) + 6 + L.foot + L.edge
end

local function Lay()
	local c, guid, isMe = Showing()
	if not c then return end
	P.pin.Paint()
	local name = Store.Name(c)
	P.head.title:SetText(isMe and WORDS.title or WORDS.theirs:format(name .. (name:sub(-1) == "s" and "'" or "'s")))
	local groups, sums = Read(c, isMe)
	local at = Shy.addons.Auction
	local open = isMe and ns.Auctions.IsOpen() and at and at.Show
	local hint = not open and isMe and c.auctions ~= nil
	local none = c.auctions and WORDS.none or WORDS.notSeen:format(name)
	local seen = isMe and ns.Auctions.IsOpen() and WORDS.live or (c.auctions and c.auctions.at and WORDS.seen:format(ns.Ago(c.auctions.at)) or "")
	Least(groups, sums, none, seen, open and (P.go:GetWidth() + 2) or (hint and (Views.Wide(P.hint, WORDS.visit) + 6)) or 0)
	-- Width: yours, else the default, and never under what it shows needs. Height: the bags' beside them, else
	-- yours, else what the list needs.
	local l, t, r, b = UI.BodyIn(win)
	local bodyW = math.max(L.least[1], (P.hand and P.hand[1] or L.w) - l - r)
	local width = bodyW - 2 * L.edge
	Figures(sums, width)
	local listTop = L.top + L.figures + 6
	local y, rowAt, headAt = 0, 0, 0
	for _, g in ipairs(GROUPS) do
		local list = groups[g.key]
		if #list > 0 then
			headAt = headAt + 1
			local h = Head(headAt)
			h.key, h.name, h.say = g.key, g.name, g.say
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", P.list.content, "TOPLEFT", 0, -y)
			h:SetWidth(width - 6)
			h:Set(g.name)
			local tone = (g.key == "sold" and C.alert) or (g.key == "under" and C.bad) or C.dim
			h:SetBadges({ { text = #list, color = tone } })
			h:SetAccent((g.key == "sold" and C.alert) or (g.key == "under" and C.bad) or nil)
			local open = not folds[g.key]
			h:SetOpen(open)
			h:Show()
			y = y + L.head
			if open then
				local top = y
				local nodes = {}
				for _, r in ipairs(list) do
					rowAt = rowAt + 1
					local row = Row(rowAt)
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", P.list.content, "TOPLEFT", 22, -y)
					row:SetWidth(width - 6 - 22)
					FillRow(row, r, g.key)
					row:Show()
					nodes[#nodes + 1] = y - top + L.head + L.row / 2
					y = y + L.row
				end
				h:Hang(y - top, nodes)
			else
				h:Hang()
			end
			y = y + L.between
		end
	end
	for i = headAt + 1, #P.heads do P.heads[i]:Hide() end
	for i = rowAt + 1, #P.rows do P.rows[i]:Hide() end
	P.none:SetShown(headAt == 0)
	P.none:SetText(none)
	local below = 6 + L.foot + L.edge
	local given = Shy.HUD.DockTall(box) or (P.hand and P.hand[2])
	local least = L.least[2] - listTop - below
	local tall = given and math.max(least, given - t - b - listTop - below) or math.max(least, L.row * 2, math.min(y, L.most * L.row))
	P.list.content:SetSize(width, math.max(1, y))
	P.list:ClearAllPoints()
	P.list:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", L.edge, -listTop)
	P.list:SetSize(width, tall)
	P.list:Update()
	P.none:ClearAllPoints()
	P.none:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", L.edge + 4, -(listTop + 8))
	P.none:SetPoint("RIGHT", UI.Body(win), "RIGHT", -(L.edge + 4), 0)
	P.foot:ClearAllPoints()
	P.foot:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", L.edge, -(listTop + tall + 6))
	P.foot:SetSize(width, L.foot)
	P.seen:SetText(seen)
	P.go:SetShown(open and true or false)
	P.hint:SetShown(hint)
	-- Its content goes on its body (UI.Body), and the window grows by the body's margin.
	local W, H = bodyW + l + r, listTop + tall + below + t + b
	if math.abs(W - box:GetWidth()) > 0.5 or math.abs(H - box:GetHeight()) > 0.5 then Shy.HUD.Resize(box, W, H) end
end

-- The look changed the margin around the body (UI.Body). Lay out again so the window grows by it.
Shy:On("SHY_BODY", function(f)
	if f == win then AuctionWindow.Refresh() end
end)

function AuctionWindow.Refresh()
	if not win or building then return end
	building = true
	Shy.HUD.Update(box)
	local ok, err = true, nil
	if box:IsShown() then ok, err = pcall(Lay) end
	building = false
	if not ok then geterrorhandler()(err) end
end

function AuctionWindow.Toggle()
	wanted = not AuctionWindow.IsShown()
	AuctionWindow.Refresh()
	Window.Refresh()
end

local function Close()
	wanted = false
	if Pinned() then T.db.pins.auctions = nil end   -- (closing it unpins it)
	AuctionWindow.Refresh()
	Window.Refresh()
end

local function Build()
	box = Shy.HUD.Create({
		id = "shybags.auctions",
		title = "ShyBags auctions",
		width = L.w,
		height = 240,
		point = { "TOP", "CENTER", 0, 200 },
		shown = function() return Showing() ~= nil end,
		window = true,
		hang = true,
		dock = { to = "shybags", side = "RIGHT", label = "Beside the bags", tall = true },
	})
	win = CreateFrame("Frame", "ShyBagsAuctions", box)
	win:SetAllPoints(box)
	win:SetToplevel(true)
	win:EnableMouse(true)
	P.head = UI.Head(win, { size = "window", title = WORDS.title, close = Close, panel = { glazed = true },
		icon = Shy.Skin.GLYPH.unpinned })
	P.pin = UI.PinHead(P.head, Pinned, function()
		T.db.pins = T.db.pins or {}
		T.db.pins.auctions = not Pinned() or nil
		AuctionWindow.Refresh()
	end, "Keeps it up when your bags close. Dock it anywhere on the HUD.")
	Shy.HUD.DragHandle(box, win)
	P.figures = { Figure(win), Figure(win), Figure(win) }
	P.list = UI.ScrollArea(win, L.w - 2 * L.edge, 200, { quiet = true, smooth = true })
	P.rows, P.heads = {}, {}
	-- Hidden, in a row's fonts, to measure rows that aren't drawn (Least).
	P.rulers = { name = Window.Rounded(win, 12), sub = Window.Rounded(win, 10) }
	for _, fs in pairs(P.rulers) do fs:Hide() end
	P.none = Window.Rounded(win, 11, C.dim)
	P.none:SetWordWrap(true)
	P.foot = Window.Plate(win)
	P.seen = Window.Rounded(P.foot, 10.5, C.dim)
	P.seen:SetPoint("LEFT", P.foot, "LEFT", 6, 0)
	P.hint = Window.Rounded(P.foot, 10.5, C.dim)
	P.hint:SetPoint("RIGHT", P.foot, "RIGHT", -6, 0)
	P.hint:SetText(WORDS.visit)
	P.go = CreateFrame("Button", nil, P.foot)
	P.go:SetHeight(L.foot)
	P.go:SetPoint("RIGHT", P.foot, "RIGHT", -2, 0)
	P.go.text = Window.Rounded(P.go, 10.5, C.head)
	P.go.text:SetPoint("RIGHT", -4, 0)
	P.go.text:SetText(WORDS.open .. " \226\128\186")
	P.go:SetWidth(P.go.text:GetStringWidth() + 8)
	P.go:SetScript("OnEnter", function(self) UI.Ink(self.text, C.text) end)
	P.go:SetScript("OnLeave", function(self) UI.Ink(self.text, C.head) end)
	P.go:SetScript("OnClick", function()
		local at = Shy.addons.Auction
		if at and at.Show then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			at:Show("auctions")
		end
	end)
	P.go:Hide()
	-- Done last, because the grip lays the list out as it attaches.
	if Shy.HUD.Grip then
		Shy.HUD.Grip(box, { over = win, min = L.least, tip = "Drag to make it wider or taller.", flow = function()
			P.hand = Shy.HUD.HasSize(box) and { box:GetWidth(), box:GetHeight() } or nil
			AuctionWindow.Refresh()
		end })
	end
end

local function Made()
	-- It may be asked to lay out while still being built. It lays out once, at the end.
	building = true
	local ok, err = pcall(Build)
	building = false
	if not ok then
		win = nil
		T:Print("the auctions window failed to load. See your error log.")
		geterrorhandler()(err)
		return
	end
	Takeover.OnChange(function(visible)
		if not visible then wanted = false end
		AuctionWindow.Refresh()
	end)
	Shy:On("SHY_BAGS_SCANNED", function(_, source)
		if source == "auctions" or source == "forgotten" then AuctionWindow.Refresh() end
	end)
	-- The auction house's prices changed, or it opened or closed.
	Shy:On("SHY_AUCTION", function() AuctionWindow.Refresh() end)
	AuctionWindow.Refresh()
end

-- Made in the turns after login (Window.Ahead). It only shows beside the open bags.
function AuctionWindow.Init()
	-- Made after the bags window, and not at all if that failed to build.
	Window.Ahead(function()
		if Window.Looked and Shy.HUD.Find("shybags") then Made() end
	end)
end
