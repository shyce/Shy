-- Farm: ShyFarm's farm finder at the auction house, priced by this auction house. Three views: Best gold an hour (by
-- the flights you know), For an item (last picked on Buy or Sell, or a clicked favorite) and Your favorites.
-- Without ShyFarm the tab says what it needs.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop
local Slot = Shy.Slot
local P = ns.Parts

local L = { row = 54, drops = 3, tile = 16, dropGap = 70, meter = 110, right = 120, go = 96, bar = 26 }
local VIEWS = { "best", "item", "favorites" }
local WORDS = {
	views = { "Best gold an hour", "For an item", "Your favorites" },
	need = "Turn on ShyFarm to see the best farms here.",
	quest = "Turn on ShyQuest too. It knows where everything is.",
	working = "Finding the best farms for you...",
	none = "Nothing at your level drops it.",
	rare = "Creatures almost never drop %s, so there's no farm for it.",
	pick = "Pick an item on Buy or Sell, or find one to farm, and you'll see the best places to get it.",
	find = "Find an item to farm",
	noFavorites = "No favorites yet. Star an item in the finder and it'll show up here.",
	context = "For level %d, your flight paths and about %d sec a kill",
	tripped = "an hour, travel included", allDrops = "%s an hour from everything it drops", items = "%s an hour",
	away = "%d min away", camp = "%d in the camp", farmThis = "Farm this", wayWorking = "finding the way there...",
	notFarmed = "you haven't farmed it yet", farmed = "%d looted in %d sessions  \194\183  at best %d an hour",
	market = "Sells for %s each", forIt = "Where to farm %s",
}

local page, views, context, listWell, scroll, rows, missing, lead, finder
local view = "best"
local want                 -- the item For an item shows after a favorite was clicked
local pad = { rowOrder = {} }

local function Farm()
	local farm = Shy.addons.Farm
	return farm and farm.Farms and farm or nil
end

local function Top()
	scroll:Jump(0)
end

-- The item For an item shows: a clicked favorite, else the one last picked on Buy or Sell.
local function Wanted() return want or ns.lastPick end

local function Where(f)
	local map = f.camp and f.camp.map
	local info = map and C_Map.GetMapInfo(map)
	local parts = { info and info.name or "" }
	if f.going == "working" then
		parts[#parts + 1] = "|cffe1eeff" .. WORDS.wayWorking .. "|r"
	elseif f.trip then
		parts[#parts + 1] = "|cffe1eeff" .. WORDS.away:format(math.max(1, math.floor(f.trip / 60 + 0.5))) .. "|r"
	end
	if f.camp and f.camp.supply then parts[#parts + 1] = WORDS.camp:format(f.camp.supply) end
	return table.concat(parts, "  \194\183  ")
end

local function DropEnter(self)
	if not self.item then return end
	UI.GameTipAt(self, self.icon)
	GameTooltip:SetItemByID(self.item)
	GameTooltip:Show()
end
local function DropLeave() GameTooltip:Hide() end

local function Drop(row, d)
	local piece = row.drops[d]
	if piece then return piece end
	piece = CreateFrame("Frame", nil, row)
	piece:SetSize(L.tile, L.tile)
	piece:SetPoint("TOPLEFT", 30 + (d - 1) * L.dropGap, -35)
	piece.icon = piece:CreateTexture(nil, "ARTWORK")
	piece.icon:SetAllPoints()
	piece.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	piece.slot = Slot.New(piece, { to = piece.icon, icon = piece.icon, size = Slot.SIZES.tiny, hover = false })
	piece.text = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	piece.text:SetPoint("LEFT", piece, "RIGHT", 5, 0)
	piece:EnableMouse(true)
	piece:SetScript("OnEnter", DropEnter)
	piece:SetScript("OnLeave", DropLeave)
	row.drops[d] = piece
	return piece
end

local function EnsurePic(row)
	if row.pic then return end
	row.pic = CreateFrame("Frame", nil, row)
	row.pic:SetSize(36, 36)
	row.pic:SetPoint("LEFT", 30, 0)
	row.icon = row.pic:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	row.slot = Slot.New(row.pic, { icon = row.icon, size = 36, hover = false })
end

local function Go(b)
	local row = b:GetParent()
	local farm, quest = Farm(), Shy.addons.Quest
	if not (farm and row.item) then return end
	farm:Farm(row.item, row.goal)
	local f = row.farm
	if f and quest and quest.FarmAt and f.camp then quest:FarmAt(row.item, f.camp.map, f.camp.x, f.camp.y, f.name) end
end

local function RowEnter(self) self.hot:Show() end
local function RowLeave(self) self.hot:Hide() end
local function RowClick(self)
	if view == "favorites" then
		if not self.item then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		want, view = self.item, "item"
		views:Select(2)   -- only lights the button, doesn't run its click
		Top()
		if UI.PadOn() then
			ns.Window.Draw()
			ns.Window.Aim()
		else
			ns.Window.Stale()
		end
	elseif UI.PadOn() and self.go and self.go:IsVisible() then
		self.go:Click()
	end
end

local function Row(i)
	local row = rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, scroll.content)
	row:SetHeight(L.row)
	ns.Parts.Wash(row)
	row.gold = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.gold:SetAllPoints()
	row.gold:SetColorTexture(1, 1, 1, 1)
	row.rule = Shop.Rule(row)
	row.rule:SetPoint("BOTTOMLEFT")
	row.rule:SetPoint("BOTTOMRIGHT")
	row.rank = Shop.Text(row, UI.TitleFont(UI.TYPE.lead), C.dim)
	row.rank:SetPoint("LEFT", 4, 0)
	row.rank:SetWidth(20)
	row.rank:SetJustifyH("CENTER")
	row.name = Shop.Text(row, UI.NameFont(UI.TYPE.label), C.text)
	row.name:SetPoint("TOPLEFT", 30, -8)
	row.level = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	row.level:SetPoint("LEFT", row.name, "RIGHT", 6, -1)
	row.where = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	row.where:SetPoint("TOPLEFT", 30, -24)
	row.drops = {}
	row.money = Shop.Text(row, UI.NameFont(UI.TYPE.card), C.text)
	row.money:SetJustifyH("RIGHT")
	row.money:SetPoint("TOPRIGHT", -L.right, -8)
	row.note = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	row.note:SetJustifyH("RIGHT")
	row.note:SetPoint("TOPRIGHT", -L.right, -26)
	row.track = row:CreateTexture(nil, "ARTWORK")
	row.track:SetSize(L.meter, 5)
	row.track:SetPoint("TOPRIGHT", -L.right, -41)
	UI.Paint(row.track, C.bg, 1)
	row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.fill:SetHeight(5)
	row.fill:SetPoint("TOPLEFT", row.track)
	row.fill:SetColorTexture(1, 1, 1, 1)
	row.go = UI.Button(row, WORDS.farmThis, L.go, Go)
	row.go:SetHeight(24)
	row.go:SetPoint("RIGHT", -10, 0)
	if UI.PadSkip then UI.PadSkip(row.go, true) end
	row:SetScript("OnEnter", RowEnter)
	row:SetScript("OnLeave", RowLeave)
	row:SetScript("OnClick", RowClick)
	rows[i] = row
	return row
end

local function Meter(row, share, best)
	row.track:Show()
	row.fill:SetShown(share > 0)
	row.fill:SetWidth(math.max(1, L.meter * math.min(1, share)))
	if best then
		Shy.Gradient(row.fill, "HORIZONTAL", 0.63, 0.43, 0.08, 1, C.alert[1], C.alert[2], C.alert[3], 1)
	else
		local r, g, b = Theme.AccentSolid()
		Shy.Gradient(row.fill, "HORIZONTAL", r * 0.45, g * 0.45, b * 0.45, 1, r, g, b, 1)
	end
end

local function Lit(row, best, i)
	row.rank:SetText(i or "")
	UI.Ink(row.rank, best and C.alert or C.dim)
	row.gold:SetShown(best)
	if best then
		local a = C.alert
		Shy.Gradient(row.gold, "HORIZONTAL", a[1], a[2], a[3], 0.12, a[1], a[2], a[3], 0)
	end
	row.go:SetPrimary(best)
end

local function DrawFarm(row, i, f, farm, item, top)
	row.farm, row.goal = f, nil
	Lit(row, i == 1, i)
	if row.pic then row.pic:Hide() end
	row.name:SetPoint("TOPLEFT", 30, -8)
	row.where:SetPoint("TOPLEFT", 30, -24)
	row.name:SetText(f.name or "")
	row.level:SetText(f.low and (f.high and f.high ~= f.low and ("level %d\226\128\147%d"):format(f.low, f.high) or ("level %d"):format(f.low)) or "")
	row.where:SetText(Where(f))
	local _, best = farm:KillWorth(f.npc)
	row.item = item or (best and best[1] and best[1].item)
	-- The item you asked for comes first, since it's why the creature is listed. Then the drops worth most per kill.
	local drops = {}
	if item and f.chance then drops[1] = { item = item, per = f.chance } end
	for _, drop in ipairs(best or {}) do
		if drop.item ~= item and #drops < L.drops then drops[#drops + 1] = drop end
	end
	for d = 1, L.drops do
		local drop = drops[d]
		local piece = drop and Drop(row, d) or row.drops[d]
		if piece then
			piece:SetShown(drop ~= nil)
			piece.text:SetShown(drop ~= nil)
			piece.item = drop and drop.item
			if drop then
				piece.icon:SetTexture(C_Item.GetItemIconByID(drop.item) or 134400)
				piece.slot:Quality(C_Item.GetItemQualityByID(drop.item))
				piece.text:SetText(drop.per >= 0.1 and ("%.1f a kill"):format(drop.per) or ("%d%%"):format(math.max(1, math.floor(drop.per * 100 + 0.5))))
				UI.Ink(piece.text, drop.item == item and C.text or C.dim)
			end
		end
	end
	if item and f.items then
		row.money:SetText(WORDS.items:format(math.floor(f.items + 0.5)))
		row.note:SetText(WORDS.allDrops:format(UI.Money(math.floor(f.net + 0.5), true, 10, row.note)))
		Meter(row, top and top > 0 and f.items / top or 0, i == 1)
	else
		row.money:SetText(UI.Money(math.floor(f.net + 0.5), true, 15, row.money))
		row.note:SetText(WORDS.tripped)
		Meter(row, top and top > 0 and f.net / top or 0, i == 1)
	end
	row:Pick(false)
end

local function DrawFavorite(row, fav)
	row.farm, row.item, row.goal = nil, fav.item, fav.goal
	Lit(row, false, nil)
	local name, quality, icon = ns.Parts.Name(fav.item)
	EnsurePic(row)
	row.pic:Show()
	row.icon:SetTexture(icon or 134400)
	row.slot:Quality(quality)
	row.name:SetPoint("TOPLEFT", 74, -10)
	row.where:SetPoint("TOPLEFT", 74, -28)
	row.name:SetText(name or fav.name or "")
	local color = quality and ITEM_QUALITY_COLORS[quality]
	if color then row.name:SetTextColor(color.r, color.g, color.b) else UI.Ink(row.name, C.text) end
	row.level:SetText(fav.goal and ("to %d"):format(fav.goal) or "")
	local st = fav.stats or {}
	row.where:SetText((st.sessions or 0) > 0 and WORDS.farmed:format(st.looted or 0, st.sessions, math.floor((st.best or 0) + 0.5))
		or WORDS.notFarmed)
	for d = 1, L.drops do
		local piece = row.drops[d]
		if piece then
			piece:Hide()
			piece.text:Hide()
		end
	end
	local price = ns.Book.Price(fav.item)
	if st.gold then
		row.money:SetText(UI.Money(math.floor(st.gold + 0.5), true, 15, row.money))
		row.note:SetText(WORDS.items:format(math.floor((st.rate or 0) + 0.5)))
	else
		row.money:SetText(price and price.market and UI.Money(price.market, true, 15, row.money) or "")
		row.note:SetText(price and price.market and "each, at this auction house" or "")
	end
	row.track:Hide()
	row.fill:Hide()
	row:Pick(false)
end

-- Built in steps of a few widgets each, so the window can build it in turns (Window.lua). Drawn only once complete.
local Steps = {}
local FIRST = 8  -- rows built ahead for the visible viewport, so the first pick builds none without over-building

Steps[1] = function(frame)
	page = frame
	rows = {}
	views = UI.Segments(page, { WORDS.views[1] }, function(i)
		local was = view
		view = VIEWS[i] or "best"
		if view ~= "item" then want = nil end
		if was ~= view then Top() end
		ns.Window.Stale()
	end, { height = 24 })
	views:SetPoint("TOPLEFT", 12, -4)
	UI.PadAction(page, "A", { text = function(at)
		if scroll and at and at:GetParent() == scroll.content then
			return view == "favorites" and "See farms" or WORDS.farmThis
		end
		if at and at == finder then return "Find item" end
		return ACTION_LABEL_SELECT
	end })
	UI.PadAction(page, "X", { text = function(at)
		if scroll and at and at:GetParent() == scroll.content and at.go and at.go:IsVisible() then
			return WORDS.farmThis
		end
		return nil
	end, run = function(at)
		if scroll and at and at:GetParent() == scroll.content and at.go and at.go:IsVisible() then
			at.go:Click()
		end
	end })
	UI.PadAction(page, "Y", { text = function()
		return (views and views:IsVisible()) and "Next view" or nil
	end, run = function()
		if not (views and views:IsVisible()) then return end
		local nxt = ((views.selected or 1) % #VIEWS) + 1
		local was = view
		view = VIEWS[nxt] or "best"
		if view ~= "item" then want = nil end
		if was ~= view then Top() end
		views:Select(nxt)
		ns.Window.Draw()
		ns.Window.Aim()
	end })
end

Steps[#Steps + 1] = function() views:Add(WORDS.views[2]) end
Steps[#Steps + 1] = function()
	views:Add(WORDS.views[3])
	for i, v in ipairs(VIEWS) do
		if v == view then views:Select(i) end
	end
end

Steps[#Steps + 1] = function()
	context = Shop.Text(page, UI.TextFont(UI.TYPE.small), C.dim)
	context:SetPoint("RIGHT", page, "TOPRIGHT", -12, -16)
	context:SetJustifyH("RIGHT")
	listWell = ns.Parts.Well(page)
	listWell:SetPoint("TOPLEFT", 10, -34)
	listWell:SetPoint("BOTTOMRIGHT", -10, 6)
	lead = Shop.Kicker(listWell)
	lead:SetPoint("TOPLEFT", 10, -8)
	lead:SetPoint("RIGHT", -10, 0)
end

Steps[#Steps + 1] = function()
	scroll = UI.ScrollArea(listWell, 600, 300, { quiet = true, smooth = true })
	scroll:SetPoint("TOPLEFT", 8, -8)
	scroll:SetPoint("BOTTOMRIGHT", -8, 6)
end

Steps[#Steps + 1] = function()
	missing = Shop.Text(listWell, UI.TextFont(UI.TYPE.body), C.dim)
	missing:SetPoint("CENTER")
	-- With nothing picked: the finder (ShyQuest) as a picker. A picked creature stands in for its best drop.
	finder = UI.Button(listWell, WORDS.find, 170, function()
		local quest = Shy.addons.Quest
		if not (quest and quest.FindFarm) then return end
		quest:FindFarm({ list = "favorites", pick = function(kind, id)
			local farm = Farm()
			if kind == "creature" then
				local _, best = farm and farm:KillWorth(id)
				id = best and best[1] and best[1].item
			end
			if not id then return end
			want, view = id, "item"
			views:Select(2)
			ns.Window.Stale()
		end })
	end)
	finder:SetHeight(24)
	finder:SetPoint("TOP", missing, "BOTTOM", 0, -12)
	finder:Hide()
end

for i = 1, FIRST do
	Steps[#Steps + 1] = function()
		if not Farm() then return true end
		Row(i):Hide()
	end
end

-- Build runs every step at once, for anything that needs the whole page.
local function Build(frame)
	for _, step in ipairs(Steps) do step(frame) end
end

local function Say(text)
	missing:SetText(text or "")
	missing:SetShown(text ~= nil)
end

local function Draw(frame, width, height)
	local farm = Farm()
	views:SetShown(farm ~= nil)
	context:SetShown(farm ~= nil)
	lead:Hide()
	finder:Hide()
	if not farm then
		scroll:Hide()
		return Say(WORDS.need)
	end
	local pace = farm.Pace and farm:Pace()
	context:SetText(pace and WORDS.context:format(UnitLevel("player"), math.floor(pace + 0.5)) or "")
	local list, state, ranked = farm:Farms()
	local item = view == "item" and Wanted() or nil
	local entries, favorites
	if view == "favorites" then
		favorites = farm:Favorites() or {}
		entries = #favorites
		Say(entries == 0 and WORDS.noFavorites or nil)
	elseif view == "item" and not item then
		entries = 0
		Say(WORDS.pick)
		local quest = Shy.addons.Quest
		finder:SetShown(quest ~= nil and quest.FindFarm ~= nil)
	elseif item and farm.Farmable and not farm:Farmable(item) then
		entries = 0
		Say(WORDS.rare:format(ns.Parts.Name(item) or "it"))
	else
		-- Ranked for this view, or again over a few frames. Also again once ShyQuest loads, if it was missing.
		local stalled = state == "missing" and Shy.addons.Quest ~= nil
		if stalled or (state ~= "working" and state ~= "missing" and (state == nil or ranked ~= item)) then
			farm:RankFarms(item)
			list, state, ranked = farm:Farms()
		end
		if ranked ~= item then list = nil end
		entries = list and #list or 0
		Say((state == "missing" and WORDS.quest) or (entries == 0 and (state == "working" and WORDS.working or WORDS.none)) or nil)
	end
	local top = 8
	if item then
		local name = ns.Parts.Name(item)
		local price = ns.Book.Price(item)
		lead:Say(WORDS.forIt:format(name or ""), price and price.market and WORDS.market:format(UI.Money(price.market, true, 10, lead.aside)) or nil)
		lead:Show()
		top = 32
	end
	scroll:SetPoint("TOPLEFT", 8, -top)
	scroll:SetShown(entries > 0)
	local viewH = height - 40 - top - 6
	wipe(pad.rowOrder)
	scroll.content:SetWidth(width - 36 - ((entries * L.row) > (viewH + 1) and 7 or 0))
	scroll.content:SetHeight(math.max(1, entries * L.row))
	local best = list and list[1] and (item and list[1].items or list[1].net)
	for i = 1, math.max(entries, #rows) do
		local row = rows[i]
		if i <= entries then
			row = Row(i)
			pad.rowOrder[#pad.rowOrder + 1] = row
			row:Zebra(i % 2 == 0)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -(i - 1) * L.row)
			row:SetPoint("RIGHT")
			if favorites then DrawFavorite(row, favorites[i]) else DrawFarm(row, i, list[i], farm, item, best) end
			row:Show()
		elseif row then
			row:Hide()
		end
	end
	scroll:Update()
end

local function ViewTarget()
	if not (views and views:IsVisible()) then return nil end
	return views.buttons[views.selected or 1] or views.buttons[1]
end

local function First()
	if pad.rowOrder[1] and pad.rowOrder[1]:IsVisible() then return pad.rowOrder[1] end
	if finder and finder:IsVisible() then return finder end
	return ViewTarget()
end

local function Edge(dir, at)
	if views and P.In(at, views) then
		if dir == "DOWN" then
			if pad.rowOrder[1] and pad.rowOrder[1]:IsVisible() then return ns.Window.Focus(pad.rowOrder[1]) end
			if finder and finder:IsVisible() then return ns.Window.Focus(finder) end
			return true
		end
		if dir == "LEFT" or dir == "RIGHT" then
			for i, b in ipairs(views.buttons) do
				if b == at then
					local to = views.buttons[dir == "RIGHT" and (i + 1) or (i - 1)]
					if to and to:IsVisible() then return ns.Window.Focus(to) end
					return true
				end
			end
		end
		return true
	end
	if scroll and at:GetParent() == scroll.content then
		-- The core handles Up and Down within the rows. This runs past the first or last.
		if dir == "UP" or dir == "DOWN" then
			if dir == "UP" then
				local v = ViewTarget()
				if v then return ns.Window.Focus(v) end
			end
			return true
		end
		return true
	end
	if finder and at == finder then
		if dir == "UP" then
			local v = ViewTarget()
			if v then return ns.Window.Focus(v) end
		end
		return true
	end
	return false
end

-- With a farm set up, going or paused, the next visit opens here again.
local function Keep()
	local farm = Farm()
	return farm ~= nil and farm:Session() ~= nil
end

ns.AddPage({ key = "farm", label = "Farm", order = 4, Steps = Steps, Build = Build, Draw = Draw, First = First, Edge = Edge,
	Keep = Keep })
-- Where to farm an item (from Buy's card). Opens For an item with it.
local function For(item)
	if not item then return end
	want, view = item, "item"
	if views then
		views:Select(2)
		Top()
	end
	ns.Window.Open("farm")
	ns.Window.Stale()
	if UI.PadOn() then ns.Window.Aim() end
end

-- For tests.
ns.FarmPage = { For = For, Parts = function() return views, rows, context, lead, missing end }

Shy:On("SHY_FARM", function(why)
	if (why == "farms" or why == "favorite") and ns.Window.Page() == "farm" then ns.Window.Stale() end
end)
