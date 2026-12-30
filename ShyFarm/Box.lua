-- Runs the farm window: shows it while there's a session, and handles its menus, tooltips, clicks and messages.
--
-- `box` is its Shy.HUD box, which handles place and size. `card` is the window in it, drawn by Card.lua.
--
-- ShyQuest finds what to farm (Card.Find), knows the best place for it (Spot) and leads you there. Stepping onto the
-- ground where it lives starts the session, and stepping off pauses it (OnGround).

local ADDON, ns = ...
local T, S, P, A, Card = ns.T, ns.Session, ns.Prices, ns.Auction, ns.Card
local UI, HUD = Shy.UI, Shy.HUD
local C = UI.colors
local K = Card.K

local box, card, ticker
local lastValue, lastCoin   -- from the last Paint, to see what went up
local sources = {}          -- [item] = { at, list }: Sources' cache
local SOURCES_FOR = 10      -- seconds it's good for

local function Session() return S.Current() end
-- Edit Mode never shows an example, since you can drag the window by its header at any time.
local function Sampling() return false end
-- Hidden in raids, where the raid frames take its corner.
local function Shown()
	local s = Session()
	return (T.db.on and s ~= nil and not IsInRaid()) or Sampling()
end

-- Returns where an item comes from, or nil without ShyQuest.
local function Sources(item)
	local quest = Shy.addons.Quest
	if not (quest and quest.ItemSources) then return nil end
	local kept = sources[item]
	if kept and GetTime() - kept.at < SOURCES_FOR then return kept.list end
	local list = quest:ItemSources(item)
	sources[item] = { at = GetTime(), list = list }
	return list
end

local spots, SPOT_FOR = {}, 15   -- Spot's cache by S.Farmed's key, and the seconds it's good for
local FarmSpot = Shy.Clocked("farm: where to farm it", function(quest, item, left, npc) return quest:FarmSpot(item, left, npc) end)

-- FarmSpot only looks on your continent. This looks everywhere: a creature's biggest camp, or the first place an item
-- comes from that isn't a vendor.
local function Elsewhere(quest, target)
	if target.npc and quest.CampsOf then
		local camp = quest:CampsOf(target.npc)[1]
		if camp then return { map = camp.map, x = camp.x, y = camp.y, name = target.name, id = target.npc } end
	elseif target.item and quest.ItemSources then
		for _, source in ipairs(quest:ItemSources(target.item) or {}) do
			if source.kind ~= "vendor" and source.map then
				return { map = source.map, x = source.x, y = source.y, name = source.name, id = source.id }
			end
		end
	end
	return nil
end

-- Returns the best place to farm `target` (S.Farmed) as { map, x, y, name, id }. nil without ShyQuest, or with nowhere
-- to go. FarmSpot is slow, so the answer is cached unless `fresh`.
local function Spot(target, fresh)
	local quest = Shy.addons.Quest
	if not (quest and quest.FarmSpot and target and target.key) then return nil end
	local s = Session()
	local want = s and s.want
	local item = target.item
	local left = item and want and want.item == item and want.goal and math.max(1, want.goal - C_Item.GetItemCount(item, false)) or nil
	local kept = spots[target.key]
	if kept and not fresh and kept.left == left and kept.item == item and GetTime() - kept.at < SPOT_FOR then return kept.spot end
	local spot = FarmSpot(quest, item, left, target.npc) or Elsewhere(quest, target)
	spots[target.key] = { at = GetTime(), spot = spot, left = left, item = item }
	return spot
end

-- Returns your free and total bag slots, or nil when unknown. Bags with a family (herbs, ammo and so on) only take some
-- items, so they don't count.
local function Room()
	local bags = Shy.addons.Bags
	if bags and bags.Room then
		local free, total = bags:Room()
		if free then return { free = free, total = total } end
	end
	if not (C_Container and C_Container.GetContainerNumFreeSlots) then return nil end
	local free, total = 0, 0
	for bag = 0, NUM_BAG_SLOTS do
		local open, family = C_Container.GetContainerNumFreeSlots(bag)
		if (family == nil or family == 0) and not issecretvalue(open) then
			free = free + (open or 0)
			total = total + (C_Container.GetContainerNumSlots(bag) or 0)
		end
	end
	return { free = free, total = total }
end

local function View()
	local s = Session()
	if not s then return Card.SAMPLE end
	local view = Card.View(s)
	-- "Type a price" in the menu opens the box for an item that has a price too.
	if card and card.typing then
		if view.want and view.want.item == card.typing then view.ask = card.typing else card.typing = nil end
	end
	view.room = Room()
	if view.target.kind ~= "any" then
		local spot = Spot(view.target)
		if view.want and spot and not view.want.odds and not view.want.from then view.want.from = spot.name end
		view.tools.go = spot ~= nil
	end
	return view
end

local function Most() return T.db.rows end

-- Fits the window's height to its loot, unless you've sized it yourself (HUD.Made).
local function Plan(view)
	if not box then return end
	view = view or View()
	local rows = math.max(K.LEAST, math.min(#view.rows, Most()))
	HUD.Made(box, K.WIDTH, Card.Height(view, rows))
end

local function Paint()
	if not card then return end
	HUD.Update(box)
	if not box:IsShown() then return end
	local view = View()
	Plan(view)
	card:Fill(view)
	-- Highlight what made the value go up.
	local s = Session()
	if s then
		local value = view.value
		if lastValue and value > lastValue then card:Light(s.coin ~= lastCoin and "coin" or ns.lastLoot) end
		lastValue, lastCoin = value, s.coin
	else
		lastValue, lastCoin = nil, nil
	end
end
Paint = Shy.Clocked("farm: the window drawn", Paint)
Card.Paint = Paint

function Card.CanFind()
	local quest = Shy.addons.Quest
	return quest ~= nil and quest.FindFarm ~= nil
end

-- Opens ShyQuest's finder. Picking something farms it and closes the finder.
function Card.Find()
	if not Card.CanFind() then return false end
	Shy.addons.Quest:FindFarm({ close = true })
	return true
end

-- Prices

-- One of the window's price buttons: "auction", "own" or "vendor". Away from the auction house, "auction" leads you to
-- one and looks the price up when you open it.
function Card.Answer(key)
	local s = Session()
	local item = s and s.want and s.want.item
	if not item then return end
	if key == "auction" then
		if A.IsOpen() then
			A.Check({ item })
			return
		end
		A.Remind(item)
		local quest = Shy.addons.Quest
		local place = quest and quest.Nearest and quest:Nearest("auction")
		if place and quest:Go(place.map, place.x, place.y, place.name) then
			T:Print("the nearest auctioneer is on your map. You'll get the price when you open the auction house.")
		else
			T:Print("you'll get the price when you next open the auction house.")
		end
		Paint()
	elseif key == "own" then
		card.typing = item
		Paint()
		card.ask.input.box:SetFocus()
	elseif key == "vendor" then
		P.Use(item, "vendor")
	end
end

-- "4g 23s 10c". Chat messages can't have coin icons.
local function Coins(copper)
	copper = math.floor(copper + 0.5)
	local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
	local out = {}
	if g > 0 then out[#out + 1] = g .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
	return table.concat(out, " ")
end

-- "Farmed Westfall for 31 min: 4g 23s (8g 14s an hour), 38 kills. Best: 17 Stringy Wolf Meat."
local function ShareLine(a)
	local where = a.map and C_Map.GetMapInfo(a.map)
	local minutes = math.max(1, math.floor(a.seconds / 60 + 0.5))
	local hour = a.seconds >= 60 and (" (" .. Coins(a.value * 3600 / a.seconds) .. " an hour)") or ""
	local count = a.kind == "fishing" and a.catches and a.catches > 0 and (", " .. a.catches .. " fish")
		or a.kills and a.kills > 0 and (", " .. a.kills .. " kills") or ""
	local best = a.best and C_Item.GetItemNameByID(a.best.item)
	return ("%s %s for %d min: %s%s%s.%s"):format(a.kind == "fishing" and "Fished" or "Farmed", where and where.name or "",
		minutes, Coins(a.value), hour, count, best and (" Best: %d %s."):format(a.best.n, best) or "")
end
Card.ShareLine = ShareLine

local function ShareMenu(root, a)
	UI.TellMenu(root, "Share it in", function() return ShareLine(a) end)
end

-- Going places (ShyQuest)

-- Puts the best place to farm `target` first on your route. Returns whether there was one. quiet: don't say so if not.
local function GoToSource(target, quiet)
	if not (target and target.key) then return false end
	local spot = Spot(target, true)
	local quest = Shy.addons.Quest
	local name = target.item and C_Item.GetItemNameByID(target.item) or target.name
	local title = name and spot and spot.name and spot.name ~= name and (name .. ", " .. spot.name) or name or (spot and spot.name)
	-- FarmAt also shades the ground on the map and keeps the stop while you're there. Go is a plain stop.
	if spot and quest.FarmAt and quest:FarmAt(target.item, spot.map, spot.x, spot.y, spot.name, target.npc) then return true end
	if spot and quest:Go(spot.map, spot.x, spot.y, title) then return true end
	if not quiet then T:Print("no known place to farm it.") end
	return false
end
Card.GoToSource = GoToSource
Card.Lead = function() return GoToSource(S.Farmed(), true) end

-- One of the window's buttons.
function Card.Tool(key)
	local s = Session()
	if not s then return end
	local item = s.want and s.want.item
	if key == "main" then
		-- An unused session shows Start, though it's "running" (see Session.lua).
		if s.state == "running" and not S.Running(s) and not S.Used(s) then
			S.Clock()
		elseif s.state == "running" then
			S.Pause(true)
		else
			S.Go()
		end
	elseif key == "find" then
		Card.Find()
	elseif key == "go" then
		GoToSource(S.Farmed())
	elseif key == "favorite" and item then
		ns.Stats.Favorite(item)
	elseif key == "stop" then
		S.Stop()
	end
end

-- You typed a price.
function Card.Typed(text)
	local item = card.typing
	if not item then return end
	local copper = P.Parse(text)
	if not copper then
		if strtrim(text or "") ~= "" then T:Print("that isn't a price. Type it like 1g 20s, 35s or 80c.") end
		return
	end
	card.typing = nil
	P.SetOwn(item, copper)
end

local PRICED = { auction = "Auction price", vendor = "Vendor price", own = "Your price" }

-- Adds an item's prices to a menu, to pick which one to use.
local function PriceMenu(root, item)
	local using = P.Using(item)
	local ah, at = P.Auction(item)
	local own, sell = P.Own(item), P.Vendor(item)
	if P.Auctions() and P.Sellable(item) then
		local entry = root:CreateRadio("Auction price", function() return using == "auction" end, function() P.Use(item, "auction") end)
		entry:SetDetail(ah and P.Text(ah) or "not known")
		if ah then entry:SetSub(P.Age(at)) end
	end
	local vendor = root:CreateRadio("Vendor price", function() return using == "vendor" end, function() P.Use(item, "vendor") end)
	vendor:SetDetail(sell and P.Text(sell) or "none")
	if own then
		local mine = root:CreateRadio("Your price", function() return using == "own" end, function() P.Use(item, "own") end)
		mine:SetDetail(P.Text(own))
	end
	root:CreateRadio("Follow the setting", function() return using == nil end, function() P.Use(item, nil) end)
	root:CreateDivider()
	root:CreateButton("Type a price", function()
		-- The box to type in only shows for the item you farm, so farm it.
		local s = Session()
		if not (s and s.want and s.want.item == item) then S.Want(item, s and s.want and s.want.goal) end
		card.typing = item
		Paint()
		card.ask.input.box:SetFocus()
	end)
end

-- Menus

-- How often a kill gives something: "1 in 12", "35%" or "1.4 a kill".
local function Per(per)
	if per >= 1 then return ("%.1f a kill"):format(per) end
	if per >= 0.1 then return ("%d%%"):format(math.floor(per * 100 + 0.5)) end
	return ("1 in %d"):format(math.floor(1 / per + 0.5))
end

-- Adds what you farm to a menu: what, how many, its price, favorite and the way there.
local function WantMenu(root, s)
	local want, mob = s.want, s.mob
	local sub = root:CreateButton("Farm")
	local target = S.Farmed(s)
	sub:SetValue(target.kind == "any" and "Everything" or (want and C_Item.GetItemNameByID(want.item)) or target.name or "")
	sub:SetIcon(UI.MenuGlyph("point"))
	if mob then
		sub:CreateTitle(target.name or "This creature")
		sub:CreateRadio("Everything it drops", function() return s.want == nil end, function() S.Want(nil) end)
		for _, drop in ipairs(ns.Worth.Best(mob.npc, 8)) do
			local entry = sub:CreateRadio(C_Item.GetItemNameByID(drop.item) or ("Item " .. drop.item),
				function() return s.want and s.want.item == drop.item end, function() S.Want(drop.item, s.want and s.want.goal) end)
			entry:SetDetail(Per(drop.per))
		end
		sub:CreateDivider()
	end
	local list = {}
	for item in pairs(s.items) do
		if P.Sellable(item) or (C_Item.GetItemQualityByID(item) or 0) > 0 then list[#list + 1] = item end
	end
	table.sort(list, function(a, b) return (s.items[a] or 0) > (s.items[b] or 0) end)
	if not mob then
		sub:CreateRadio("Record everything", function() return s.want == nil end, function() T:FarmAnything() end)
	end
	for i, item in ipairs(list) do
		if i > 12 then break end
		sub:CreateRadio(C_Item.GetItemNameByID(item) or ("Item " .. item), function() return s.want and s.want.item == item end,
			function() S.Want(item, s.want and s.want.goal) end)
	end
	if mob then
		sub:CreateButton("Record everything instead", function() T:FarmAnything() end)
	end
	if Card.CanFind() then
		sub:CreateDivider()
		sub:CreateButton("Find something to farm", function() Card.Find() end):SetIcon(UI.MenuGlyph("route"))
	end
	if want then
		local goal = root:CreateButton("How many")
		goal:SetValue(want.goal and tostring(want.goal) or "No limit")
		goal:SetIcon(UI.MenuGlyph("done"))
		goal:CreateRadio("As many as you can", function() return want.goal == nil end, function() S.Want(want.item, nil) end)
		for _, n in ipairs({ 5, 10, 20, 40, 60, 100 }) do
			goal:CreateRadio(tostring(n), function() return want.goal == n end, function() S.Want(want.item, n) end)
		end
		local price = root:CreateButton("Its price")
		local worth, from = P.Value(want.item)
		price:SetValue(worth and P.Text(worth) or "Not known")
		if worth then price:SetSub(PRICED[from]) end
		price:SetIcon(UI.MenuGlyph("sum"))
		PriceMenu(price, want.item)
		root:CreateCheckbox("Favorite", function() return ns.Stats.IsFavorite(want.item) end,
			function() ns.Stats.Favorite(want.item) end)
	end
	if target.kind ~= "any" and Spot(target) then
		root:CreateButton("Take me there", function() GoToSource(target) end):SetIcon(UI.MenuGlyph("route"))
	end
end

local function HistoryMenu(root)
	local history = S.History()
	local sub = root:CreateButton("Past sessions")
	sub:SetValue(#history == 0 and "None yet" or tostring(#history))
	sub:SetIcon(UI.MenuGlyph("clock"))
	if #history == 0 then
		sub:SetEnabled(false)
		return
	end
	for _, kept in ipairs(history) do
		local where = kept.map and C_Map.GetMapInfo(kept.map)
		local hour = kept.seconds >= 60 and (kept.value * 3600 / kept.seconds) or nil
		local entry = sub:CreateButton(("%s, %s"):format(where and where.name or "Somewhere", Card.Clock(kept.seconds)))
		entry:SetDetail(P.Text(kept.value))
		entry:SetSub((kept.kind == "fishing" and "Fishing" or "Grinding") .. (hour and (", " .. P.Text(hour) .. " an hour") or "")
			.. ", " .. date("%b %d", kept.began))
		ShareMenu(entry, { seconds = kept.seconds, value = kept.value, kills = kept.kills, catches = kept.catches,
			kind = kept.kind, map = kept.map, best = S.Best(kept.items or {}) })
	end
	sub:CreateDivider()
	local forget = sub:CreateButton("Forget them", function() wipe(ns.char.history) end)
	forget:SetDanger()
	forget:SetConfirm("Forget them all?")
end

-- Adds the entries for this window to its right-click menu. Shy.HUD adds the rest.
function Card.Menu(root)
	local s = Session()
	if s then
		root:CreateTitle(S.Kind(s) == "fishing" and "Fishing" or "Grinding")
		WantMenu(root, s)
		local quest = Shy.addons.Quest
		if P.Auctions() and quest and quest.Nearest then
			root:CreateButton("Nearest auction house", function()
				local place = quest:Nearest("auction")
				if not (place and quest:Go(place.map, place.x, place.y, place.name)) then T:Print("no auction house is known near you.") end
			end):SetIcon(UI.MenuGlyph("route"))
		end
	else
		root:CreateTitle("Farming")
		local start = root:CreateButton("Start a session", function() S.Begin() end)
		start:SetIcon(UI.MenuGlyph("first"))
		start:SetPrimary()
		if Card.CanFind() then
			root:CreateButton("Find something to farm", function() Card.Find() end):SetIcon(UI.MenuGlyph("route"))
		end
	end
	HistoryMenu(root)
end

-- Hovers and clicks

-- A loot row's tooltip. The price in use is lit, the others are dim.
function Card.RowTip(row)
	local data = row.data
	if not data or not data.item then return end
	local item = data.item
	local rows = {}
	local worth, from = P.Value(item)
	local ah, at = P.Auction(item)
	local own, sell = P.Own(item), P.Vendor(item)
	if P.Auctions() and P.Sellable(item) then
		rows[#rows + 1] = { glyph = "coin", text = "Auction" .. (at and (", " .. P.Age(at)) or ""), right = ah and P.Text(ah) or "not known",
			color = from == "auction" and C.text or C.dim, rightColor = from == "auction" and C.hot or C.dim }
	end
	rows[#rows + 1] = { glyph = "bag", text = "Vendor", right = sell and P.Text(sell) or "none",
		color = from == "vendor" and C.text or C.dim, rightColor = from == "vendor" and C.hot or C.dim }
	if own then
		rows[#rows + 1] = { glyph = "star", text = "Yours", right = P.Text(own), color = from == "own" and C.text or C.dim,
			rightColor = from == "own" and C.hot or C.dim }
	end
	local sections = { { title = "One is worth", rows = rows } }
	local drops = S.Drops(item)
	if #drops > 0 then
		local yours = {}
		for i, each in ipairs(drops) do
			if i > 3 then break end
			yours[#yours + 1] = { glyph = "kill", text = each.name or "A creature", right = ("%d from %d"):format(each.drops, each.corpses) }
		end
		sections[2] = { title = "You looted", rows = yours }
	end
	UI.Tip(row, data.name or "", worth and ("%d came to %s."):format(data.n or 0, P.Text((worth or 0) * (data.n or 0))) or nil,
		{ sections = sections, at = UI.Beside(card, row) })
end

function Card.RowClick(row, button)
	local data = row.data
	local item = data and data.item
	if not item then
		if button == "RightButton" and box then HUD.RowMenu(box, row, Card.Menu) end
		return
	end
	if button == "LeftButton" and IsModifiedClick("CHATLINK") then
		local link = select(2, C_Item.GetItemInfo(item))
		if link then ChatFrameUtil.InsertLink(link) end
	elseif button == "RightButton" then
		UI.ContextMenu(row, function(root)
			root:CreateTitle(data.name or "")
			local keep = root:CreateButton("Keep count of this", function() S.Want(item) end)
			keep:SetIcon(UI.MenuGlyph("point"))
			keep:SetPrimary()
			root:CreateSection("Its price")
			PriceMenu(root, item)
		end, { row = row })
	else
		S.Want(item, Session() and Session().want and Session().want.item == item and Session().want.goal or nil)
	end
end

-- The tooltip on what you farm.
function Card.WantTip(frame)
	local s = Session()
	if not s then return end
	local target = S.Farmed(s)
	local want = s.want
	if not want and target.kind == "mob" then
		local rows = {}
		for _, drop in ipairs(ns.Worth.Best(target.npc, 5)) do
			rows[#rows + 1] = { icon = C_Item.GetItemIconByID(drop.item), text = C_Item.GetItemNameByID(drop.item) or ("Item " .. drop.item),
				right = Per(drop.per), rightColor = C.dim }
		end
		local worth = ns.Worth.Worth(target.npc)
		UI.Tip(frame, target.name or "", worth and ("Each kill is worth about %s."):format(P.Text(worth)) or nil,
			{ sections = #rows > 0 and { { title = "Best drops", rows = rows } } or nil, at = UI.Beside(card, frame) })
		return
	end
	if not want then
		UI.Tip(frame, "Anything you loot", "Pick an item to keep count of, or a creature to farm. Everything you loot still counts.",
			{ at = UI.Beside(card, frame) })
		return
	end
	local item = want.item
	local rows = {}
	for i, source in ipairs(Sources(item) or {}) do
		if i > 4 then break end
		rows[#rows + 1] = { glyph = source.kind == "vendor" and "coin" or source.kind == "object" and "loot" or "kill",
			text = source.name, right = source.chance and (source.chance .. "%") or "", rightColor = C.dim }
	end
	local sections = {}
	if #rows > 0 then sections[1] = { title = "Comes from", rows = rows } end
	local worth, from = P.Value(item)
	UI.Tip(frame, C_Item.GetItemNameByID(item) or "", worth and ("One is worth %s (%s)."):format(P.Text(worth), PRICED[from]:lower()) or nil,
		{ sections = sections, at = UI.Beside(card, frame) })
end

function Card.WantClick(frame, button)
	local s = Session()
	if not s then return end
	local want = s.want
	if want and IsModifiedClick("CHATLINK") then
		local link = select(2, C_Item.GetItemInfo(want.item))
		if link then ChatFrameUtil.InsertLink(link) end
	elseif not want and not s.mob and button ~= "RightButton" and Card.CanFind() then
		Card.Find()
	else
		UI.ContextMenu(frame, function(root)
			root:CreateTitle("What you farm")
			WantMenu(root, s)
		end, { row = frame })
	end
end

function Card.CardTip(frame)
	local s = Session()
	if not s then return end
	local seconds = S.Seconds(s)
	local words = ("%s of farming"):format(Card.Clock(seconds))
	if not S.Used(s) then
		words = "Nothing yet. The clock starts when you loot something."
	elseif s.state == "ready" then
		words = "Not started yet. Nothing counts until you start."
	elseif s.state == "paused" then
		words = words .. ", paused."
	elseif not S.Running(s) then
		words = words .. ". The clock stopped while you rested."
	end
	local where = s.map and C_Map.GetMapInfo(s.map)
	UI.Tip(frame, where and ("Farming in " .. where.name) or "Farming", words)
end

-- Messages. N.Voice shows one for a moment at the top of the screen, N.Post adds a notice you can click.

-- You have as many as you wanted.
function Card.Reached(item, goal)
	if T.db.sound then PlaySound(SOUNDKIT.READY_CHECK) end
	local N = Shy.Notices
	local name = C_Item.GetItemNameByID(item) or "What you farmed"
	if N and N.Voice then
		N.Voice("shyfarm-goal", { priority = 5, hold = 6, icon = C_Item.GetItemIconByID(item), title = name,
			under = ("You have %d"):format(goal) })
	else
		T:Print(("you have %d %s."):format(goal, name))
	end
end

-- Returns the name and icon of what you farm. The name is nil if you haven't picked anything.
local function Named(s)
	local target = S.Farmed(s)
	local item = target.item
	return item and C_Item.GetItemNameByID(item) or target.name, item and C_Item.GetItemIconByID(item) or T.smallIcon
end

-- Asks you to start or go on. s.ask keeps it from asking again until the session starts, you pick something else to
-- farm, or you log in again.
local function Ask(s)
	if s.ask then return end
	s.ask = true
	if T.db.sound then PlaySound(SOUNDKIT.READY_CHECK) end
	local N = Shy.Notices
	local name, icon = Named(s)
	if N and N.Post then
		N.Post("shyfarm-ask", { order = 39, icon = icon, color = C.alert,
			text = s.state == "paused" and "Paused" or "Start", title = name or "Farming",
			note = s.state == "paused" and "That loot didn't count." or "You're where it drops.",
			says = "Click to start counting.", click = function() S.Go() end, hold = 60 })
	end
	ns.Changed("ask")
end

-- The session started because you reached the farm. how: "back" if it was paused, else "there".
function Card.Started(item, how)
	local N = Shy.Notices
	local s = Session()
	local name, icon = Named(s)
	if item then name, icon = C_Item.GetItemNameByID(item) or name, C_Item.GetItemIconByID(item) or icon end
	name = name or "it"
	if s then s.there = time() end
	if T.db.sound then PlaySound(SOUNDKIT.UI_WORLDQUEST_START) end
	local under = how == "back" and "You're back, counting again" or "You're there, counting now"
	if N and N.Voice then
		N.Voice("shyfarm-started", { priority = 5, hold = 5, icon = icon, title = "Farming " .. name, under = under })
	else
		T:Print(("farming %s. %s."):format(name, under))
	end
	ns.Changed("there")
	if card then card:Light() end
end

-- You looted something that didn't count.
function Card.Nudge()
	local s = Session()
	if s then Ask(s) end
end

-- Your farm's ground is where the creatures or nodes for it spawn. We hear that you're on it in two ways:
-- SHY_FARM_GROUND, which ShyQuest only fires when it rebuilds your route, and Where, on events like stopping or
-- looting.
-- IN, OUT: yards to the nearest spawn to count as on or off. The gap keeps it from flickering at the edge. ShyQuest's
-- Plan.lua uses the same numbers (FARM), so change them together.
local IN, OUT = 40, 60
-- Starts or pauses the session. A pause of your own stays. on: true, or false for off.
local function OnGround(s, on)
	if on and (s.state == "ready" or (s.state == "paused" and (s.why == "left" or s.why == "reload"))) then
		local resumed = s.state == "paused"
		S.Go()
		s.there = time()
		Card.Started(s.want and s.want.item, resumed and "back" or "there")
	elseif on == false and s.state == "running" and S.Used(s) then
		S.Pause(true, "left")
		if T.db.sound then PlaySound(SOUNDKIT.IG_QUEST_LIST_SELECT) end
		local N = Shy.Notices
		if N and N.Voice then
			local _, icon = Named(s)
			N.Voice("shyfarm-started", { priority = 5, hold = 4, icon = icon, title = "Paused", under = "You left where it drops" })
		end
	end
end
local Where = Shy.Clocked("farm: where you are", function()
	local s = Session()
	local quest = Shy.addons.Quest
	local key = s and S.Farmed(s).key
	if not (key and quest and quest.FarmGroundYards) then return end
	local yards = quest:FarmGroundYards(key)
	if not yards then return end
	if yards <= IN then OnGround(s, true) elseif yards > OUT then OnGround(s, false) end
end)
Shy:On("SHY_FARM_GROUND", Shy.Clocked("farm: its ground stepped on or off", function(key, on)
	if T.asleep then return end
	local s = Session()
	if s and key ~= nil and S.Farmed(s).key == key then OnGround(s, on) end
end))
function Card.Where()
	local ok, err = pcall(Where)
	if not ok then geterrorhandler()(err) end
end

-- Only the biggest coin: "4g", "35s" or "80c".
local function Gold(copper)
	if copper >= COPPER_PER_GOLD then return math.floor(copper / COPPER_PER_GOLD) .. "g" end
	if copper >= COPPER_PER_SILVER then return math.floor(copper / COPPER_PER_SILVER) .. "s" end
	return math.floor(copper) .. "c"
end

-- Shows what a saved session made. kept: its entry in the history.
function Card.Summary(kept)
	local N = Shy.Notices
	local hour = kept.seconds >= 60 and (kept.value * 3600 / kept.seconds) or nil
	local note = ("%s, %s an hour"):format(Card.Clock(kept.seconds), hour and P.Text(hour) or "\226\128\148")
	if not (N and N.Post) then
		T:Print(("saved: %s in %s."):format(P.Text(kept.value), note))
		return
	end
	local shared = { seconds = kept.seconds, value = kept.value, kills = kept.kills, catches = kept.catches, kind = kept.kind,
		map = kept.map, best = S.Best(kept.items or {}) }
	N.Post("shyfarm", { order = 40, icon = T.smallIcon, color = C.alert, text = Gold(kept.value),
		title = "Saved: " .. P.Text(kept.value), note = note, hold = 12,
		says = "Right-click to share it.",
		menu = function(root)
			ShareMenu(root, shared)
			HistoryMenu(root)
		end })
end

-- Returns the window's size for ShyDock's layouts, with all its rows and something to farm. nil while it's off.
-- SHY_FARM_PIECE fires when it changes. passing: it's not always on screen, so layout pictures draw it faint.
function T:Piece()
	if not T.db.on then return nil end
	local view = { want = true }
	return { id = "shyfarm", width = K.WIDTH, height = Card.Height(view, T.db.rows), scale = box and box:GetScale() or 1,
		passing = true }
end

-- Opens the window, turning the setting on if it's off.
function Card.Reveal()
	S.Wait()
	if T.db.on then
		Paint()
	else
		Shy.Settings.Change("Farm", "on", true)
	end
end

-- Stop leaves an empty session, which would keep the window open, so Drop removes that too.
local function End()
	S.Stop()
	S.Drop()
end
-- The window's close button. Asks first if there's something to lose.
function Card.Close()
	local s = Session()
	if not s then return end
	if not S.Used(s) and not s.want and not s.mob then
		S.Drop()
		return
	end
	UI.Confirm(box, "End this farm? It's saved with your past ones, and nothing counts until you farm again.", "End farm", End)
end

local Beat = Shy.Clocked("farm: the clock", function()
	if box:IsShown() and card.view and Session() and S.Running() then
		card.clock:SetText(Card.Clock(S.Seconds()))
		card.view.seconds = S.Seconds()
	end
end)
local where   -- event frame that calls Where
-- Turns those events and the clock's timer on or off, so neither runs when there's nothing to do.
function Card.Wake()
	local s = Session()
	local watch = s ~= nil and (s.want ~= nil or s.mob ~= nil)
	if where and watch ~= where.on then
		where.on = watch
		for _, event in ipairs(where.EVENTS) do
			if watch then where:RegisterEvent(event) else where:UnregisterEvent(event) end
		end
		if watch then Card.Where() end
	end
	local need = s ~= nil and s.state == "running" and box ~= nil and box:IsShown()
	if need and not ticker then
		ticker = C_Timer.NewTicker(1, Beat) or true
	elseif not need and ticker then
		if type(ticker) == "table" and ticker.Cancel then ticker:Cancel() end
		ticker = nil
	end
end

function Card.Start()
	box = HUD.Create({
		id = "shyfarm",
		group = "trackers",
		title = "Farm session",
		width = K.WIDTH,
		height = Card.Height(Card.SAMPLE, T.db.rows),
		-- ShyDock moves the "How to play" guide out of this corner while the window shows.
		point = { "TOPLEFT", "TOPLEFT", 16, -16 },
		shown = Shown,
		switch = {
			get = function() return T.db.on ~= false end,
			set = function(on) Shy.Settings.Change("Farm", "on", on) end,
			hint = "Your loot and gold an hour while you farm",
		},
		hang = true,   -- grows down from its top edge
		-- flow: resizing lays it out again rather than scaling it.
		grip = { flow = function() if card and card.view then card:Fill(card.view) end end,
			min = { K.MIN_W, Card.Height(Card.SAMPLE, K.LEAST) } },
	})
	card = ns.CreateCard(box, box)
	HUD.Manage(box, card, Card.Menu)
	-- A gamepad can't reach the close button, so Y does the same.
	if UI.PadAction then
		UI.PadAction(card, "Y", { text = function() return Session() and "End farm" or nil end,
			run = function() Card.Close() end })
	end
	-- For Shown's raid check.
	local roster = CreateFrame("Frame")
	roster:RegisterEvent("GROUP_ROSTER_UPDATE")
	roster:SetScript("OnEvent", function() HUD.Update(box) end)
	local immersion = Shy.Immersion
	if immersion and immersion.Watch then immersion.Watch("farm", box) end

	table.insert(ns.appliers, Paint)
	-- Take the farm off your route when it ends.
	Shy:On("SHY_FARM", function(why)
		if why ~= "stop" then return end
		local quest = Shy.addons.Quest
		if quest and quest.EndFarm then quest:EndFarm() end
	end)
	-- Remove the notice from Ask once the session starts or ends.
	table.insert(ns.appliers, function()
		local s = Session()
		if not (s and s.ask) and Shy.Notices and Shy.Notices.Clear then Shy.Notices.Clear("shyfarm-ask") end
	end)
	where = CreateFrame("Frame")
	where.EVENTS = { "PLAYER_STOPPED_MOVING", "PLAYER_REGEN_DISABLED", "LOOT_READY", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
		"ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }
	where.on = false
	where:SetScript("OnEvent", function() Card.Where() end)
	box:HookScript("OnShow", function() Card.Wake() end)
	box:HookScript("OnHide", function() Card.Wake() end)
	table.insert(ns.appliers, Card.Wake)
	Card.Wake()
	Shy:On("SHY_HUD_LAYOUT", Paint)
	Shy:On("SHY_THEME", Paint)
	-- Bag changes only update the free slots, not the whole window.
	local Bagged = Shy.Clocked("farm: room in your bags", function()
		if not (card and card.view and Session() and box:IsShown()) then return end
		card.view.room = Room()
		card:FillRoom(card.view.room)
	end)
	Shy:On("SHY_BAGS_ROOM", Bagged)
	local bagged = CreateFrame("Frame")
	bagged:RegisterEvent("BAG_UPDATE_DELAYED")
	bagged:SetScript("OnEvent", Bagged)
	Paint()
end

-- For tests.
function Card.Parts() return box, card end

-- Tells ShyDock when T:Piece changes.
local said
table.insert(ns.appliers, function()
	local piece = T:Piece()
	local now = piece and piece.height or false
	if said ~= nil and said ~= now then Shy:Fire("SHY_FARM_PIECE") end
	said = now
end)
