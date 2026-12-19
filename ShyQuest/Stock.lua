-- A vendor with none left of what a quest needs. Some things are sold a few at a time (a Bronze Tube: a
-- supplier keeps one or two, and other players buy them), and a quest waits on one.
--   The window: a row with none left, or no row at all (a list may grey what it has run out of, or drop it),
--     is the vendor having none, kept for the account for OUT_FOR; a row in stock ends that. Never for good:
--     a wrong "for a while" costs one more visit, a wrong "never" would be silent. A filtered list says
--     nothing of gear, which is all a filter hides.
--   The route: someone who is out is no place to buy it (GoalPlaces asks Stock.Out).
--   The choices: the card leads with what to do instead. A click on the row opens them (they are on its
--     right-click menu too), and its hover says what each comes to:
--       Auction house     the nearest auctioneer leads, with what ShyAuction's book says it goes for; its
--                         window opens on the item. Not offered to someone who doesn't use the auction
--                         house (the guide's setting), nor with no auctioneer on this continent.
--       Come back later   nothing more is said; the vendor is a place for it again after OUT_FOR. Following a
--                         guide, the quest's steps are set aside meanwhile (the rest of each step goes on) and
--                         the step that buys it is open again when you next pass the vendor after that.
--       Skip              the quest is set aside (R.Skip), and following a guide its steps with it.
--     Kept for the character (ns.char.stock: item -> { npc, at, quest, how, aside }), so a choice lasts
--     through a reload; whatever was chosen, having the item ends it. aside: the quest's steps of the guide
--     stand aside with it (Aside.lua keeps which).
--
-- Bought at auction. Something players sell that is slow to fight for is bought at the auction house (Route.lua,
-- R.Bought): its quest's stop stands at the nearest auctioneer, one stop like any other. This file has the
-- auctioneers, what the price book says, and what you say of it, kept in the same records:
--   Farm it instead   on the stop's menu: where it drops leads again (how = "farm"), until you have it or pick
--                     "Buy it at the auction house" there.
--   Skip              the quest is set aside, as above.
--   None for sale     the auction house open and ShyAuction's search finding none (none = when): the card asks, as
--                     for a vendor who is out. Farm it, check again later (it is farmed meanwhile, and bought
--                     again after OUT_FOR), or skip.
--   Short of gold     what you can spare, once the class trainer has what it is owed, doesn't cover what is left:
--                     where it drops leads, and the card says so, grey.
--   Stock.Auctioneers(), .AuctionHere(), .Beside(view), .At(tasks)   the auctioneers you can use, whether one
--                     stands on this continent, whether a guide's step was written at one, where a step is done
--                     when all it asks is bought
--   Stock.Said(item), .Cost(item), .Words(item)   what you said ("farm" | "none"), copper each, the stop's words
--   Stock.Buys(stop)  what a stop has you buy at auction: { { item, quest, count } }
--   Stock.StopMenu(root, stop)   the choices, on a stop's menu (Card.lua)

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G, I = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide, ns.Index
local UI = Shy.UI

local Stock = {}
ns.Stock = Stock

T.defaults.sold = {}         -- [npc] = { [item] = time() their window last had none of it }
T.keep.sold = true           -- read from the game: per account, not per profile

Stock.OUT_FOR = 15 * 60      -- seconds a vendor who is out of something is left alone, as one out of potions is
Stock.version = 0            -- counts what you said changing (Route.lua weighs what is bought again)
local NEAR = 300             -- yards: this near the vendor again, what was put off for later is back
local BESIDE = 80            -- yards: a guide's step this near an auctioneer was written to buy there
local NONE = {}

local function ItemName(id)
	return C_Item.GetItemNameByID(id) or D.Name("items", id) or "it"
end

-- Is this vendor no place for the item: their window had none of it not long ago.
function Stock.Out(npc, item)
	local seen = T.db and T.db.sold[npc]
	local at = seen and seen[item]
	return at ~= nil and time() - at < Stock.OUT_FOR
end
-- When a vendor out of it is a place for it again (time()), or nil while not out.
function Stock.OutUntil(npc, item)
	local seen = T.db and T.db.sold[npc]
	local at = seen and seen[item]
	if at == nil or time() - at >= Stock.OUT_FOR then return nil end
	return at + Stock.OUT_FOR
end

local function Records()
	if not ns.char then return nil end
	ns.char.stock = type(ns.char.stock) == "table" and ns.char.stock or {}
	-- (Saved before Aside.lua kept the step: by the guide's name and the step's number.)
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

local function UsesAuctions()
	return not (T.db.guide and T.db.guide.selfFound)
end
Stock.Auctioneer, Stock.UsesAuctions = Auctioneer, UsesAuctions

-- The auctioneers you can use (kept for your side), with where each stands in the world. here: only those on this
-- continent.
local houses = { side = false }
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

-- Whether one of them stands on this continent.
function Stock.AuctionHere()
	return Stock.Auctioneers(true)[1] ~= nil
end

-- Whether a guide's step stands by one: it was written to buy there.
function Stock.Beside(view)
	if not (view and view.north and view.continent) then return false end
	local _, spots = Stock.Auctioneers()
	for _, spot in ipairs(spots) do
		if spot.continent == view.continent and W.Between(view.north, view.west, spot.north, spot.west) <= BESIDE then return true end
	end
	return false
end

-- What you said of buying an item: "farm" (fight for it after all), "none" (nobody sold one, and you said later:
-- for a while), or nil.
function Stock.Said(item)
	local record = ns.char and type(ns.char.stock) == "table" and ns.char.stock[item]
	if not record then return nil end
	if record.how == "farm" then return "farm" end
	if record.none and record.how == "later" and time() - record.none < Stock.OUT_FOR then return "none" end
	return nil
end

-- Whether a record waits on a vendor, or holds the quest's steps of the guide aside (Aside.lua): one that only
-- says how an item is had does neither.
local function Waits(record)
	return record.npc ~= nil or record.aside ~= nil or record.how == "skip"
end

-- Ends what was noted for an item. back: its quest is wanted after all (a wait that is up, a skip taken back),
-- so the guide's step that buys it is open again.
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

-- What was chosen for an item: "auction", "later", "skip" or "farm".
local function Choose(item, how)
	local records = Records()
	local record = records and records[item]
	if not record then return end
	if Waits(record) then ns.Aside.End(record.quest) end
	record.how = how
	record.aside = nil
	Stock.version = Stock.version + 1
	-- (Nobody selling one: it is farmed meanwhile, and nothing waits.)
	if (how == "later" and not record.none) or how == "skip" then
		-- (Following a guide, the quest's steps stand aside with it.)
		record.aside = ns.Aside.Set(record.quest, "stock") or nil
	end
	if how == "skip" then
		R.Skip({ actions = { { id = record.quest } } })
		-- (Off the guide, setting the quest aside is all there is to it.)
		if not record.aside then records[item] = nil end
	end
	ns.Refresh()
end

-- The same for something bought at auction, which has no record until you say something of it.
local function Decline(item, quest, how)
	local records = Records()
	if not records then return end
	records[item] = records[item] or { at = time(), quest = quest }
	Choose(item, how)
end

-- Lets go of what is over: the item had or no longer wanted, a wait that is up, a skip taken back.
local function Tidy()
	local records = Records()
	if not records then return end
	ns.Aside.Tidy()
	local over = {}
	for item, record in pairs(records) do
		if record.how == "skip" then
			-- (Taken back: picked onto the route again, or included from its mark. Or the quest is gone.)
			if not L.Has(record.quest) then
				over[item] = false
			elseif not R.Aside(record.quest) then
				over[item] = true
			end
		elseif not T:Wanted(item) and (record.how ~= "farm" or record.quest or C_Item.GetItemCount(item) > 0) then
			-- (Said of something a guide's step has you get for no quest: until you have one.)
			over[item] = false
		elseif record.how == "farm" then
			-- (Yours until you have it, or say to buy it after all.)
		elseif record.none then
			-- Nobody was selling one: asked again when the auction house is next looked at, after a while. Nothing
			-- to ask of someone who no longer uses it.
			if time() - record.none >= Stock.OUT_FOR or not UsesAuctions() then over[item] = false end
		elseif record.how == "later" and record.aside then
			-- Following a guide: back when you next pass the vendor, once they may have some again; let go with
			-- the guide it was put off in.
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

-- The record the card speaks of: the one asked about first, else a trip to the auction house.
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

-- The choices for an item, in the order offered: { key, menu (the menu's words), act (the hover's), click }.
local function Choices(item, record, among)
	local list = {}
	local function Add(key, menu, act, how)
		if not among or among[key] then
			list[#list + 1] = { key = key, menu = menu, act = act, click = function() Choose(item, how) end }
		end
	end
	if record.none then
		-- (Nobody at the auction house is selling one. Nothing drops what only players have.)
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

-- What the price book says one goes for, in copper, or nil (ShyAuction's, where it is on and has seen one).
function Stock.Cost(item)
	local auction = Shy.addons.Auction
	local price = auction and auction.Price and auction:Price(item)
	local copper = price and (price.market or price.unit)
	return copper and copper > 0 and copper or nil
end

-- ... as words, or nil.
local function Price(item)
	local copper = Stock.Cost(item)
	return copper and ("About %s each"):format(UI.Money(copper, false, 11)) or nil
end

-- What a stop at the auction house says of an item: that you buy it there, and what it goes for.
function Stock.Words(item)
	local price = item and Price(item)
	return price and ("Buy at auction, " .. (price:gsub("^%u", string.lower))) or "Buy at auction"
end

-- The same for a card's line, by the quest's objective it counts (the log's goal) or the item: nil unless it is
-- bought at auction.
function Stock.Under(goal, item)
	for _, token in ipairs(goal and goal.tokens or NONE) do
		if (token.kind == "i" or token.kind == "s") and R.Bought(token.id) then return Stock.Words(token.id) end
	end
	return item and R.Bought(item) and Stock.Words(item) or nil
end

-- How long fighting for what is left of an item would take, as words ("About 40 min"), or nil.
local function Farming(item)
	local minutes = math.floor(R.Farming(item, T:Wanted(item) or 1) / 60 + 0.5)
	return minutes >= 1 and ("About %d min"):format(minutes) or nil
end

-- The choice itself, leading the card: nowhere to walk to.
local function Asking(item, record)
	local name, who = ItemName(item), record.npc and D.Name("npcs", record.npc) or "The vendor"
	local choices = Choices(item, record)
	local words = #choices == 3 and "Auction house, come back later, or skip" or "Come back later, or skip"
	local at = #choices == 3 and Auctioneer() or nil
	local glyphs = { auction = "coin", farm = "loot", later = "clock" }
	-- (Nobody at the auction house is selling one.)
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
		-- (A click on the row opens the choices from the row. With no row, a key pressed: where the pointer is.)
		click = function(row)
			if row then UI.ContextMenu(row, Menu(choices), { row = row }) else UI.ContextMenu(UIParent, Menu(choices)) end
		end,
		hint = "Choose",
		menu = Menu(choices),
	}
end

-- The trip to the auction house, or nil where there is none to go to.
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
		yours = true,                -- (You chose it: it leads.)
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
		-- (No auctioneer to go to after all: asked again.)
		record.how = nil
	end
	return Asking(item, record)
end

R.AddErrand("stock", Errand)

-- Bought at auction

-- Each item of a stop's open work players sell, once, as fn(item, quest), until fn returns something: that is
-- returned. A quest's own stop: everything its quest still asks. A guide's step: what its open lines count.
-- (One walk at a time, with nothing made for it: the card's note asks at every tell.)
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

-- What of a stop's open work players sell, and how each stands: { item, quest, bought, why, short, count } (R.Bought's
-- answer). A quest's own stop: everything its quest still asks. A guide's step: what its open lines count.
local function Wares(stop)
	local out = {}
	Each(stop, function(item, quest)
		-- (Bought: the second answer is how many. Else: why not; short of gold, by how much and what the trainer is owed.)
		local bought, more, short, owed = R.Bought(item, quest)
		out[#out + 1] = { item = item, quest = quest, bought = bought, why = not bought and more or nil, short = short, owed = owed,
			count = bought and more or nil }
	end)
	return out
end

-- What a stop has you buy at auction: { { item, quest, count } }, in the quest's order.
function Stock.Buys(stop)
	local out = {}
	for _, ware in ipairs(Wares(stop)) do
		if ware.bought then out[#out + 1] = { item = ware.item, quest = ware.quest, count = ware.count } end
	end
	return out
end

-- The choices on a stop's menu (Card.lua): farm what it has you buy, or skip its quest; buy what you said to farm.
function Stock.StopMenu(root, stop)
	local buying, farming, quests, seen = {}, {}, {}, {}
	for _, ware in ipairs(Wares(stop)) do
		if ware.bought then
			-- (Nothing drops what only players have: there's nothing to farm.)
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

-- The item an objective in your log counts. A dungeon run writes its steps from the quest data, naming none.
local function Counted(quest, index)
	local goal = quest and L.Has(quest) and L.Goals(quest)[index or 1]
	for _, token in ipairs(goal and L.Asked(goal) or NONE) do
		if token.kind == "i" then return token.id end
	end
end

-- Where a step of the guide is done when all it asks is bought at auction (Guide.lua, G.Places: tasks of
-- { quest, objective, counts = the item } or { item }): the nearest auctioneer, as { continent, north, west }.
-- nil for any other step.
function Stock.At(tasks)
	-- (people: it also takes or hands in a quest there.)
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

-- The card's note under a stop: you'd buy it, but your gold to spare doesn't cover it. By how much where the
-- price book knows what it goes for; "after training" where the trainer is owed some of your gold.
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

-- A spell learned, or one come due: what the trainer is owed moved, and with it what you can spare. (Heard after
-- Train.lua has: it reckons again first.)
Shy:On("SHY_SPELLS", function()
	if ns.char and R.Owing then R.Owing() end
end)

-- The auction house was asked what is listed of something you buy there for a quest (ShyAuction's search, or a
-- whole scan): none, and the card asks what to do instead; some after all, and that is over.
local paid = {}              -- item -> when you bought some there: on its way to your mailbox, so none listed is no news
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
		-- (What it goes for is known now: the stop quotes it.)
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

-- A vendor's window: what it shows of the things quests in the log are waiting on from them.
local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-.-%-.-%-.-%-.-%-(%d+)")
	return kind == "Creature" and tonumber(id) or nil
end

local EMPTY = {}
local wanted, left = {}, {}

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
				-- In stock: bought here after all.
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
				-- None left, or no row for it. (Not gear missing from a filtered list: the filter hid it.)
				local was = Stock.Out(npc, item)
				seen = seen or {}
				T.db.sold[npc] = seen
				seen[item] = time()
				local record = records[item]
				-- (What was only said of buying it at auction gives way to the vendor being out.)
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

-- When the soonest of the vendors you found out of something is a place for it again (math.huge: none is out).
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

-- At the auction house, its window opens on what the trip is for (ShyAuction's, where it is on), else on the
-- first thing the route has you buy there. What it then finds listed is heard too (Listed).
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
