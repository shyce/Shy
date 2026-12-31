-- What to do about quest items that are out of stock, or that you buy at the auction house.
--
-- Some vendors carry only one or two of an item. When one has none left, or nobody sells it at auction, the "stock"
-- errand asks what to do instead: use the auction house, farm it, wait, or skip the quest.
--
-- Route.lua (R.Bought) decides which quest items to buy at auction instead of farming. This file finds the
-- auctioneers and remembers what you chose.
--
-- Each choice is saved per character in ns.char.stock[item], until you have the item:
--   quest   the quest that needs it. nil when a guide step wants it for no quest
--   how     "auction", "later", "skip" or "farm". nil: not answered yet
--   npc     the vendor who ran out
--   none    time() when the auction house had none
--   at      time() the record was made
--   aside   true while Aside.lua hides the quest's guide steps

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G, I = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide, ns.Index
local UI = Shy.UI

local Stock = {}
ns.Stock = Stock

T.defaults.sold = {}         -- [npc] = { [item] = time() the vendor was last out of it }
T.keep.sold = true           -- shared by the account, not part of a profile

Stock.OUT_FOR = 15 * 60      -- seconds before a vendor or the auction house is tried again
Stock.version = 0            -- goes up with every choice or stock change, so Route.lua decides again
local NEAR = 300             -- yards: "Come back later" ends when you're this close to the vendor again
local BESIDE = 80            -- yards: a guide step this close to an auctioneer is meant for buying there
local NONE = {}

local function ItemName(id)
	return C_Item.GetItemNameByID(id) or D.Name("items", id) or "it"
end

-- Whether this vendor was out of the item less than OUT_FOR ago.
function Stock.Out(npc, item)
	local seen = T.db and T.db.sold[npc]
	local at = seen and seen[item]
	return at ~= nil and time() - at < Stock.OUT_FOR
end
-- The time() to try this vendor again, or nil if they aren't out of it.
function Stock.OutUntil(npc, item)
	local seen = T.db and T.db.sold[npc]
	local at = seen and seen[item]
	if at == nil or time() - at >= Stock.OUT_FOR then return nil end
	return at + Stock.OUT_FOR
end

local function Records()
	if not ns.char then return nil end
	ns.char.stock = type(ns.char.stock) == "table" and ns.char.stock or {}
	-- Older records name a guide and a step number. Hand those to Aside.lua.
	for _, record in pairs(ns.char.stock) do
		if record.guide then
			local same = G.current and G.current.name == record.guide
			record.aside = same and ns.Aside.Set(record.quest, "stock", record.index) or nil
			record.guide, record.index = nil, nil
		end
	end
	return ns.char.stock
end

-- The nearest friendly auctioneer on this continent: { npc, map, x, y, yards }, or nil.
local function Auctioneer()
	local best
	for _, id in ipairs(D.Town("auction")) do
		local npc = D.Npc(id)
		if npc and L.Friendly(npc) then
			local map, x, y, yards, dungeon = W.Nearest(npc.places)
			if map and yards and not dungeon and (not best or yards < best.yards) then
				best = { npc = npc, map = map, x = x, y = y, yards = yards }
			end
		end
	end
	return best
end
Stock.Auctioneer = Auctioneer

local function UsesAuctions()
	return not (T.db.guide and T.db.guide.selfFound)
end
Stock.UsesAuctions = UsesAuctions

-- The auctioneers your faction can use, and where they are: { continent, north, west }. With `here`, only the ones on
-- your continent.
local houses = { side = false }   -- kept until your faction changes
function Stock.Auctioneers(here)
	local side = L.Side()
	if houses.side ~= side then
		houses = { side = side, list = {}, spots = {}, on = {} }
		for _, id in ipairs(D.Town("auction")) do
			local npc = D.Npc(id)
			if npc and L.Friendly(npc) then
				houses.list[#houses.list + 1] = npc
				for _, place in ipairs(npc.places) do
					for i = 1, place.dungeon and 0 or #place.points, 2 do
						local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
						if north then
							houses.spots[#houses.spots + 1] = { continent = continent, north = north, west = west }
							houses.on[continent] = houses.on[continent] or {}
							if houses.on[continent][#houses.on[continent]] ~= npc then table.insert(houses.on[continent], npc) end
						end
					end
				end
			end
		end
	end
	if here then return W.continent and houses.on[W.continent] or NONE end
	return houses.list, houses.spots
end

-- Whether your continent has an auctioneer you can use.
function Stock.AuctionHere()
	return Stock.Auctioneers(true)[1] ~= nil
end

-- Whether a guide step (its view) is next to an auctioneer.
function Stock.Beside(view)
	if not (view and view.north and view.continent) then return false end
	local _, spots = Stock.Auctioneers()
	for _, spot in ipairs(spots) do
		if spot.continent == view.continent and W.Between(view.north, view.west, spot.north, spot.west) <= BESIDE then return true end
	end
	return false
end

-- Why an item shouldn't be bought at auction: "farm" if you chose to farm it, "none" if nobody was selling it and
-- you chose to check later. nil otherwise.
function Stock.Said(item)
	local record = ns.char and type(ns.char.stock) == "table" and ns.char.stock[item]
	if not record then return nil end
	if record.how == "farm" then return "farm" end
	if record.none and record.how == "later" and time() - record.none < Stock.OUT_FOR then return "none" end
	return nil
end

-- Whether a record may have guide steps set aside in Aside.lua.
local function Waits(record)
	return record.npc ~= nil or record.aside ~= nil or record.how == "skip"
end

-- Removes an item's record. `back`: you want the quest again, so its guide steps open again.
local function End(item, back)
	local records = Records()
	local record = records and records[item]
	if not record then return end
	records[item] = nil
	Stock.version = Stock.version + 1
	if record.how == "skip" and R.Aside(record.quest) then R.Include({ actions = { { id = record.quest } } }) end
	if Waits(record) then ns.Aside.End(record.quest, back) end
	ns.Refresh()
end

-- Saves your choice for an item: "auction", "later", "skip" or "farm".
local function Choose(item, how)
	local records = Records()
	local record = records and records[item]
	if not record then return end
	if Waits(record) then ns.Aside.End(record.quest) end
	record.how = how
	record.aside = nil
	Stock.version = Stock.version + 1
	-- When the auction house had none, "later" sends you to farm it, so the guide's steps stay.
	if (how == "later" and not record.none) or how == "skip" then
		record.aside = ns.Aside.Set(record.quest, "stock") or nil
	end
	if how == "skip" then
		R.Skip({ actions = { { id = record.quest } } })
		-- The record is only needed to bring guide steps back.
		if not record.aside then records[item] = nil end
	end
	ns.Refresh()
end

-- The same for an item you'd buy at auction, which has no record yet.
local function Decline(item, quest, how)
	local records = Records()
	if not records then return end
	records[item] = records[item] or { at = time(), quest = quest }
	Choose(item, how)
end

-- Removes the records that are over.
local function Tidy()
	local records = Records()
	if not records then return end
	ns.Aside.Tidy()
	local over = {}              -- [item] = End's `back`
	for item, record in pairs(records) do
		if record.how == "skip" then
			-- Over when the quest is gone, or you put it back on the route.
			if not L.Has(record.quest) then
				over[item] = false
			elseif not R.Aside(record.quest) then
				over[item] = true
			end
		elseif not T:Wanted(item) and (record.how ~= "farm" or record.quest or C_Item.GetItemCount(item) > 0) then
			-- T:Wanted only knows about quests. An item a guide step wants for no quest counts as wanted until you have
			-- one, if you chose to farm it.
			over[item] = false
		elseif record.how == "farm" then
			-- Stays until you have the item, or choose to buy it.
		elseif record.none then
			if time() - record.none >= Stock.OUT_FOR or not UsesAuctions() then over[item] = false end
		elseif record.how == "later" and record.aside then
			-- The guide steps come back when you next pass the vendor after OUT_FOR. The record is dropped if you
			-- switch guides.
			local npc = D.Npc(record.npc)
			local _, _, _, yards = W.Nearest(npc and npc.places or {})
			local _, here = ns.Aside.Of(record.quest)
			if not here then
				over[item] = false
			elseif not Stock.Out(record.npc, item) and yards ~= nil and yards <= NEAR then
				over[item] = true
			end
		elseif record.how ~= "auction" and not Stock.Out(record.npc, item) then
			over[item] = false
		end
	end
	for item, back in pairs(over) do End(item, back) end
end

-- The record to show: the oldest you haven't answered, or else the oldest auction house trip.
local function Pending()
	local records = Records()
	if not records then return nil end
	local ask, trip
	for item, record in pairs(records) do
		if record.how == nil and (not ask or record.at < records[ask].at) then ask = item end
		if record.how == "auction" and (not trip or record.at < records[trip].at) then trip = item end
	end
	local item = ask or trip
	return item, item and records[item]
end

local function QuestTitle(quest)
	local entry = L.entries[quest]
	return entry and entry.title or D.Name("quests", quest) or "your quest"
end

-- The choices for an item: { { key, menu, act, click }, ... }. menu: the text on the menu. act: the text in the
-- hover. With `among` ([key] = true), only those.
local function Choices(item, record, among)
	local list = {}
	local function Add(key, menu, act, how)
		if not among or among[key] then
			list[#list + 1] = { key = key, menu = menu, act = act, click = function() Choose(item, how) end }
		end
	end
	if record.none then
		-- Crafted items don't drop anywhere.
		if not R.Crafted(item) then Add("farm", "Farm it instead", "Farm it", "farm") end
		Add("later", "Check again later", "Check again later", "later")
	else
		if UsesAuctions() and Auctioneer() then Add("auction", "Buy it at the auction house", "Auction house", "auction") end
		Add("later", "Come back later", "Come back later", "later")
	end
	Add("skip", ns.SAY.skipQuest, "Skip quest", "skip")
	return list
end

local function Menu(choices)
	return function(root)
		for _, choice in ipairs(choices) do root:CreateButton(choice.menu, choice.click) end
	end
end

-- The auction price of one, in copper. nil without ShyAuction, or if it hasn't seen one.
function Stock.Cost(item)
	local auction = Shy.addons.Auction
	local price = auction and auction.Price and auction:Price(item)
	local copper = price and (price.market or price.unit)
	return copper and copper > 0 and copper or nil
end

local function Price(item)
	local copper = Stock.Cost(item)
	return copper and ("About %s each"):format(UI.Money(copper, false, 11)) or nil
end

-- The line for an item you buy at auction, with its price if it's known.
function Stock.Words(item)
	local price = item and Price(item)
	return price and ("Buy at auction, " .. (price:gsub("^%u", string.lower))) or "Buy at auction"
end

-- The same line for a quest objective (a goal from the log) or an item. nil if you don't buy it at auction.
function Stock.Under(goal, item)
	for _, token in ipairs(goal and goal.tokens or NONE) do
		if (token.kind == "i" or token.kind == "s") and R.Bought(token.id) then return Stock.Words(token.id) end
	end
	return item and R.Bought(item) and Stock.Words(item) or nil
end

-- How long it would take to farm the rest of an item, like "About 40 min". nil if under half a minute.
local function Farming(item)
	local minutes = math.floor(R.Farming(item, T:Wanted(item) or 1) / 60 + 0.5)
	return minutes >= 1 and ("About %d min"):format(minutes) or nil
end

-- The row that asks what to do. It has no place on the map.
local function Asking(item, record)
	local name, who = ItemName(item), record.npc and D.Name("npcs", record.npc) or "The vendor"
	local choices = Choices(item, record)
	local words = #choices == 3 and "Auction house, come back later, or skip" or "Come back later, or skip"
	local at = #choices == 3 and Auctioneer() or nil
	local glyphs = { auction = "coin", farm = "loot", later = "clock" }
	-- The auction house has none, instead of a vendor.
	local none = record.none ~= nil
	if none then words = R.Crafted(item) and "Check again later, or skip" or "Farm it, check again later, or skip" end
	return {
		title = (none and "%s: none for sale" or "%s: none left"):format(name),
		lines = { none and "Nobody is selling one" or ("%s has none"):format(who), words },
		caption = none and "NONE FOR SALE  \194\183  YOUR CALL" or "NONE LEFT  \194\183  YOUR CALL",
		first = true,
		hover = function()
			local rows = {}
			for _, choice in ipairs(choices) do
				local right
				if choice.key == "auction" then
					right = Price(item) or (at and W.Yards and W.Yards(at.yards)) or nil
				elseif choice.key == "farm" then
					right = Farming(item)
				elseif choice.key == "later" then
					right = "In a while"
				else
					right = QuestTitle(record.quest)
				end
				rows[#rows + 1] = { glyph = glyphs[choice.key] or "note", text = choice.act, right = right, rightColor = UI.colors.dim }
			end
			return { { title = "What you can do", rows = rows } }
		end,
		tip = function(tip)
			tip:AddLine(none and ("Nobody is selling %s right now."):format(name) or ("%s has no %s left."):format(who, name), 1, 1, 1, true)
		end,
		-- `row` is nil when this runs from a key binding.
		click = function(row)
			if row then UI.ContextMenu(row, Menu(choices), { row = row }) else UI.ContextMenu(UIParent, Menu(choices)) end
		end,
		menu = Menu(choices),
	}
end

-- The row for a trip to the auction house, or nil if you can't use one here.
local function Trip(item, record)
	local at = Auctioneer()
	if not at or not UsesAuctions() then return nil end
	local name, quest = ItemName(item), QuestTitle(record.quest)
	local choices = Choices(item, record, { later = true, skip = true })
	local lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name }
	local price = Price(item)
	if price then lines[#lines + 1] = price end
	return {
		title = ("Auction house: %s"):format(name),
		lines = lines,
		caption = ("FOR %s  \194\183  BUY AT AUCTION"):format(quest:upper()),
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "buy",
		yours = true,                -- you chose it, so it leads
		letGo = function() Choose(item, "later") end,   -- for the way back to your guide (R.LetGoChosen)
		hover = function()
			return { { title = "To buy", rows = { { icon = C_Item.GetItemIconByID(item), glyph = "coin", text = name, right = Price(item),
				rightColor = UI.colors.dim } } } }
		end,
		tip = function(tip)
			tip:AddLine(name, 1, 1, 1)
		end,
		menu = Menu(choices),
	}
end

local function Errand()
	Tidy()
	local item, record = Pending()
	if not item then return nil end
	if record.how == "auction" then
		local trip = Trip(item, record)
		if trip then return trip end
		-- There's no auctioneer here after all, so ask again.
		record.how = nil
	end
	return Asking(item, record)
end

R.AddErrand("stock", Errand)

-- Bought at auction

-- Each(stop, fn) calls fn(item, quest) for every item the stop still needs that players can sell. It stops at the
-- first result that isn't nil and returns it. A quest's stop needs all its open objectives, a guide's only the ones
-- its step lists.
-- The state is shared because the card calls this often, so don't call Each from inside fn.
local each = { seen = {}, fn = nil, found = nil }
local function EachAdd(token, quest)
	local item = (token.kind == "i" or token.kind == "s") and token.id
	if each.found ~= nil or not item or each.seen[item] or not R.Sold(item) then return end
	each.seen[item] = true
	each.found = each.fn(item, quest)
end
local function EachQuest(id, index)
	if not L.Has(id) then return end
	for at, goal in ipairs(L.Goals(id) or NONE) do
		if (index == nil or at == index) and not goal.finished then
			for _, token in ipairs(L.Asked(goal) or NONE) do EachAdd(token, id) end
		end
	end
end
local function Each(stop, fn)
	wipe(each.seen)
	each.fn, each.found = fn, nil
	if stop.kind == "guide" and stop.view then
		for _, line in ipairs(stop.view.lines) do
			if line.can and not line.done and line.id then
				if line.command == "complete" then
					EachQuest(line.id, line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1)
				elseif line.command == "collect" then
					EachAdd({ kind = "i", id = line.id }, tonumber((line.spec or ""):match("^%s*%d+%s*,%s*%d+%s*,%s*(%d+)")))
				end
			end
		end
	elseif stop.kind == "goal" then
		for _, action in ipairs(stop.actions or NONE) do
			if action.kind == "goal" then EachQuest(action.id) end
		end
	end
	local found = each.found
	each.fn, each.found = nil, nil
	return found
end

-- The items from Each with R.Bought's answer: { { item, quest, bought, why, short, owed, count }, ... }.
local function Wares(stop)
	local out = {}
	Each(stop, function(item, quest)
		-- `more` is how many to buy, or the reason not to.
		local bought, more, short, owed = R.Bought(item, quest)
		out[#out + 1] = { item = item, quest = quest, bought = bought, why = not bought and more or nil, short = short, owed = owed,
			count = bought and more or nil }
	end)
	return out
end

-- What to buy at auction for a stop: { { item, quest, count }, ... }.
function Stock.Buys(stop)
	local out = {}
	for _, ware in ipairs(Wares(stop)) do
		if ware.bought then out[#out + 1] = { item = ware.item, quest = ware.quest, count = ware.count } end
	end
	return out
end

-- Adds a stop's choices to its right-click menu: farm instead of buying, skip the quest, or buy after all.
function Stock.StopMenu(root, stop)
	local buying, farming, quests, seen = {}, {}, {}, {}
	for _, ware in ipairs(Wares(stop)) do
		if ware.bought then
			-- Crafted items can't be farmed.
			if not R.Crafted(ware.item) then buying[#buying + 1] = ware end
			if ware.quest and not seen[ware.quest] then
				seen[ware.quest] = true
				quests[#quests + 1] = ware
			end
		elseif ware.why == "farm" or ware.why == "none" then
			farming[#farming + 1] = ware
		end
	end
	if #buying > 0 then
		root:CreateButton(#buying == 1 and "Farm it instead" or "Farm them instead", function()
			for _, ware in ipairs(buying) do Decline(ware.item, ware.quest, "farm") end
		end)
	end
	if #quests > 0 then
		for _, ware in ipairs(quests) do
			root:CreateButton(#quests == 1 and ns.SAY.skipQuest or ("Skip " .. QuestTitle(ware.quest)), function()
				Decline(ware.item, ware.quest, "skip")
			end)
		end
	end
	if #farming > 0 then
		root:CreateButton(#farming == 1 and "Buy it at the auction house" or "Buy them at the auction house", function()
			for _, ware in ipairs(farming) do End(ware.item) end
		end)
	end
end

-- The item an objective in your log counts, for steps that don't name it (a dungeon run's).
local function Counted(quest, index)
	local goal = quest and L.Has(quest) and L.Goals(quest)[index or 1]
	for _, token in ipairs(goal and L.Asked(goal) or NONE) do
		if token.kind == "i" then return token.id end
	end
end

-- The nearest auctioneer, { continent, north, west }, if a guide step only asks for items you buy at auction.
-- nil for any other step. `tasks` comes from G.Places in Guide.lua: { quest, objective, counts = item } or { item }.
function Stock.At(tasks)
	-- `people` means the step also has quests to accept or turn in there.
	if not tasks[1] or tasks.people then return nil end
	for _, task in ipairs(tasks) do
		local item = task.counts or task.item or Counted(task.quest, task.objective)
		if not (item and R.Bought(item, task.quest)) then return nil end
	end
	local at = Auctioneer()
	local continent, north, west
	if at then continent, north, west = W.ToWorld(at.map, at.x, at.y) end
	return north and { continent = continent, north = north, west = west } or nil
end

-- The card's note when you'd buy an item but can't afford it. "After training" means some of your gold is set aside
-- for new spells.
local function Short(item, quest)
	local bought, why, short, owed = R.Bought(item, quest)
	if bought or why ~= "short" then return nil end
	local text = short and ("Auction house: you're %s short"):format(UI.Money(short, false, 11))
		or "Auction house: not enough gold to spare"
	if (owed or 0) > 0 then text = text .. " after training" end
	return { text = text, color = UI.colors.dim, sign = "buy" }
end
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if stop.kind ~= "goal" and stop.kind ~= "guide" then return nil end
	return Each(stop, Short)
end)

-- New spells change how much gold is set aside for the trainer. This file loads after Train.lua, so its amount is
-- already up to date here.
Shy:On("SHY_SPELLS", function()
	if ns.char and R.Owing then R.Owing() end
end)

-- [item] = time() you last bought it at auction. It's in your mailbox then, so finding none for sale doesn't matter.
local paid = {}
-- Runs when ShyAuction has looked up a quest item. Asks what to do if nobody's selling it.
local function Listed(item)
	local auction = Shy.addons.Auction
	local records = Records()
	if not (records and auction and auction.Price and auction.IsOpen and auction:IsOpen()) then return end
	if not (R.Sold(item) and T:Wanted(item)) then return end
	if paid[item] and time() - paid[item] < Stock.OUT_FOR then return end
	local record = records[item]
	local price = auction:Price(item)
	if price and (price.quantity or 0) > 0 then
		if record and record.none and record.how ~= "farm" and record.how ~= "skip" then return End(item) end
		-- The stop shows the new price.
		return ns.Refresh()
	end
	if record and record.none then
		if record.how == "later" then record.none = time() end
	elseif (not record and R.Bought(item)) or (record and record.how == "auction") then
		local quest = record and record.quest
		for _, entry in ipairs(quest and {} or L.order) do
			for _, goal in ipairs(L.Goals(entry.id)) do
				for _, token in ipairs(goal.finished and {} or L.Asked(goal)) do
					if token.id == item and (token.kind == "i" or token.kind == "s") then quest = quest or entry.id end
				end
			end
		end
		if record then End(item) end
		records[item] = { at = time(), quest = quest, none = time() }
		Stock.version = Stock.version + 1
		T:Print(("Nobody is selling %s right now. Your card says what you can do instead."):format(ItemName(item)))
		ns.Refresh()
	end
end

-- Vendor windows

local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-.-%-.-%-.-%-.-%-(%d+)")
	return kind == "Creature" and tonumber(id) or nil
end

local EMPTY = {}
local wanted, left = {}, {}      -- by item: whether a quest needs it, and how many the vendor has (-1: unlimited)

-- Notes which quest items the open vendor has or is out of. A sold out item may have a row with 0 left, or no row.
local function Read()
	local npc = Talker()
	if not npc or not ns.char then return end
	local ties = I.Npc(npc)
	if not ties then return end
	wipe(wanted)
	local any = false
	for _, tie in ipairs(ties) do
		local item = tie.kind == "sells" and not tie.done and tie.item and tie.item.id
		if item then
			wanted[item] = true
			any = true
		end
	end
	if not any then return end
	local count = GetMerchantNumItems()
	wipe(left)
	for index = 1, count do
		local id = GetMerchantItemID(index)
		if id and wanted[id] then
			local info = C_MerchantFrame.GetItemInfo(index)
			if info then left[id] = info.numAvailable or -1 end
		end
	end
	local filtered = GetMerchantFilter() ~= LE_LOOT_FILTER_ALL
	local records, changed = Records(), false
	for _, tie in ipairs(ties) do
		local item = tie.kind == "sells" and not tie.done and tie.item and tie.item.id
		if item then
			local have = left[item]
			local seen = T.db.sold[npc]
			if have ~= nil and have ~= 0 then
				if seen and seen[item] ~= nil then
					seen[item] = nil
					if next(seen) == nil then T.db.sold[npc] = nil end
					changed = true
				end
				if records[item] and records[item].how ~= "skip" then
					End(item, records[item].how == "later")
					changed = true
				end
			elseif count > 0 and not (have == nil and filtered and C_Item.IsEquippableItem(item)) then
				-- Gear with no row may only be hidden by the window's filter.
				local was = Stock.Out(npc, item)
				seen = seen or {}
				T.db.sold[npc] = seen
				seen[item] = time()
				local record = records[item]
				-- A record without a vendor is about buying it at auction. The vendor being out replaces it.
				if not record or record.how == "later" or (record.npc == nil and record.how ~= "skip") then
					if record then End(item) end
					records[item] = { npc = npc, at = time(), quest = tie.id }
					T:Print(("%s has no %s left. Your card says what you can do instead."):format(D.Name("npcs", npc) or "This vendor", ItemName(item)))
					changed = true
				end
				changed = changed or not was
			end
		end
	end
	if changed then
		Stock.version = Stock.version + 1
		ns.Refresh()
	end
end

-- The next time() a vendor who ran out can be tried again. math.huge if there's none.
function Stock.Expires()
	local soonest, now = math.huge, time()
	for _, items in pairs(T.db and T.db.sold or EMPTY) do
		for _, at in pairs(items) do
			local back = at + Stock.OUT_FOR
			if back > now and back < soonest then soonest = back end
		end
	end
	return soonest
end

local events = CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_UPDATE")
events:SetScript("OnEvent", Shy.Clocked("quest: vendor stock", Read))

-- When ShyAuction's window opens, search for the item you came to buy.
Shy:On("SHY_AUCTION", function(why, item)
	local records = Records()
	local auction = Shy.addons.Auction
	if not (records and auction) then return end
	if why == "price" and type(item) == "number" then return Listed(item) end
	if why == "bought" and type(item) == "number" then
		paid[item] = time()
		return
	end
	if why == "scan" then
		for _, stop in ipairs(R.stops) do
			for _, ware in ipairs(stop.buys or EMPTY) do Listed(ware.item) end
		end
		return
	end
	if why ~= "shown" or not auction.Find then return end
	local wanted
	for item, record in pairs(records) do
		if record.how == "auction" and T:Wanted(item) then
			wanted = item
			break
		end
	end
	if not wanted then
		for _, stop in ipairs(R.stops) do
			local ware = stop.buys and stop.buys[1]
			if ware and T:Wanted(ware.item) then
				wanted = ware.item
				break
			end
		end
	end
	if wanted then
		C_Timer.After(0, function()
			local house = Shy.addons.Auction
			if house and house.Find and (not house.IsOpen or house:IsOpen()) then house:Find(wanted) end
		end)
	end
end)
