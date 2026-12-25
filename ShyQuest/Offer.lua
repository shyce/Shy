-- The details of quests you haven't taken yet: what they ask for, what they pay and where they lead. You see them
-- when you click a quest giver's pin, so you can decide if the trip is worth it. CardHover.lua draws the hover.
--
--   ns.Offer.Quests(stop)              { { id, action, who }, ... }. `who` is the giver, on a pin of several
--   ns.Offer.Content(stop)             the details, or nil if there are no quests
--   ns.Offer.Tally(content)            the line under the title: quests, total XP, upgrades
--   ns.Offer.Blocks(content)           the quests as Shy.Hover blocks
--   ns.Offer.ItemRow({ item, count })  a reward as a Shy.Hover row

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide
local UI = Shy.UI
local C = UI.colors

local Offer = {}
ns.Offer = Offer

local P = {
	late = 0.15,                   -- seconds to wait before refilling the hover, so items arriving together count once
	most = 8,                      -- the most quests to work out. The rest are only counted.
	short = 2,                     -- with more quests than this, each is shortened
	shortMost = 5,                 -- the most quests listed when shortened
}
local VERDICT = { later = "Later", same = "About the same", worse = "Worse than yours", cant = "Can't use" }
local DOT = "  \194\183  "

local asked = {}             -- items whose names we're waiting for
local waiting = false

local function Gear()
	local gear = Shy.addons.Gear
	return gear and gear.Judge and gear or nil
end

-- Content -------------------------------------------------------------------------------------------

-- `stop.members` is set when one pin covers several quest givers.
function Offer.Quests(stop)
	local out, seen = {}, {}
	if not stop then return out end
	local function Add(id, action, who)
		if id and not seen[id] and D.Quest(id) and not L.Has(id) then
			seen[id] = true
			out[#out + 1] = { id = id, action = action, who = who }
		end
	end
	if stop.kind == "guide" then
		for _, view in ipairs(stop.views or { stop.view }) do
			for _, line in ipairs(view and view.lines or {}) do
				if not line.done and line.mark == "pickup" then Add(line.id) end
			end
		end
		return out
	end
	for _, member in ipairs(stop.members or { stop }) do
		for _, action in ipairs(member.actions or {}) do
			if action.kind == "pickup" then Add(action.id, action, stop.members and member.who or nil) end
		end
	end
	return out
end

-- Used when we don't have the quest's text.
local function Asks(quest)
	local lines = {}
	for _, token in ipairs(quest.goals or {}) do
		if token.kind == "c" or token.kind == "k" then
			local names = {}
			for _, npc in ipairs(token.ids or { token.id }) do
				local record = D.Npc(npc)
				if record then names[#names + 1] = record.name end
			end
			if #names > 0 then lines[#lines + 1] = "Kill " .. table.concat(names, " or ") end
		elseif token.kind == "i" then
			local item = D.Item(token.id)
			if item then lines[#lines + 1] = "Collect " .. item.name end
		elseif token.kind == "o" then
			local object = D.Object(token.id)
			if object then lines[#lines + 1] = "Use " .. object.name end
		end
	end
	return lines
end

-- Returns who you hand the quest in to, and their zone if it's another one. Returns nil if it's the quest giver.
local function Back(quest, stop)
	local ender = R.Usable(quest.ends)
	if not ender then return nil end
	for _, start in ipairs(quest.starts) do
		if start.kind == ender.kind and start.id == ender.id then return nil end
	end
	local thing = D.Thing(ender.kind, ender.id)
	if not thing then return nil end
	local place = thing.places and thing.places[1]
	local zone = place and place.map ~= stop.map and W.MapName(place.map)
	return thing.name, zone or nil
end

-- Returns why your route or guide leaves the quest out, or nil.
local function Standing(quest, action)
	if action and action.failed then return "Failed: abandon it and accept it again" end
	if R.offGuide then
		-- G.Uses is always true for class quests, so check for those first.
		if quest.classes then return "For your class: worth taking" end
		return G.Uses(quest.id) and "Your guide picks this up later" or "Not in your guide"
	end
	local worth, why, what = R.WorthOffer(quest)
	if not worth and why then return what == "level" and why or ("Off your route: " .. why:sub(1, 1):lower() .. why:sub(2)) end
end

-- For a quest that starts from an item. Only stop.who is used.
local function From(stop, action)
	if not (action and action.item) then return nil end
	local name = C_Item.GetItemNameByID(action.item) or (D.Item(action.item) or {}).name or "an item"
	if action.held then return ("Starts from %s in your bags"):format(name) end
	local who = stop.who
	local how = action.from == "o" and "Found in" or action.from == "v" and "Sold by" or "Dropped by"
	local chance = action.chance and D.OneIn(action.chance, true)
	return ("Starts from %s%s%s"):format(name, who and (", " .. how:lower() .. " " .. who) or "", chance and (" (" .. chance .. ")") or "")
end

-- What the less obvious fields of a quest hold:
--   says          the quest's text. Without it, `asks` lists what to kill, collect or use
--   share         percent of its XP you'd get at your level, nil when it's all of it
--   money, cost   copper you get, or have to pay
--   giver         only set when the pin covers several givers
function Offer.Content(stop)
	local quests = Offer.Quests(stop)
	if #quests == 0 then return nil end
	local title = R.Describe(stop)
	local givers, named = 0, {}
	for _, one in ipairs(quests) do
		if one.who and not named[one.who] then
			named[one.who] = true
			givers = givers + 1
		end
	end
	if givers > 1 then title = ("%d quest givers"):format(givers) end
	local content = { title = title or stop.who or "Quests", quests = {}, xp = 0, more = 0 }
	for _, one in ipairs(quests) do
		local quest, offer = D.Quest(one.id), D.Offer(one.id) or {}
		local level = quest.level > 0 and quest.level or L.Level()
		local color = GetQuestDifficultyColor(level)
		local xp, share = L.Pays(quest), L.Share(quest.level)
		content.xp = content.xp + (xp or 0)
		if #content.quests >= P.most then
			content.more = content.more + 1
		else
			local tags = {}
			if quest.flags:find("d", 1, true) then tags[#tags + 1] = "Dungeon" end
			if quest.flags:find("g", 1, true) then tags[#tags + 1] = "Raid" end
			if quest.flags:find("r", 1, true) then tags[#tags + 1] = "Repeatable" end
			if quest.classes then tags[#tags + 1] = "For your class" end
			local says = D.Says(offer.says)
			local back, zone = Back(quest, stop)
			local after = L.Opens(quest)
			local money = offer.money or 0
			content.quests[#content.quests + 1] = {
				id = one.id, name = quest.name, level = quest.level, color = { color.r, color.g, color.b },
				tags = #tags > 0 and table.concat(tags, DOT) or nil,
				giver = givers > 1 and one.who or nil,
				from = From(one.who and { who = one.who } or stop, one.action),
				says = says, asks = not says and Asks(quest) or nil,
				xp = xp and xp > 0 and xp or nil, share = share < 1 and math.floor(share * 100 + 0.5) or nil,
				money = money > 0 and money or nil, cost = money < 0 and -money or nil,
				items = offer.items or {}, choices = offer.choices or {}, spell = offer.spell,
				back = back, zone = zone, opens = after and after.name or nil,
				note = Standing(quest, one.action),
			}
		end
	end
	return content
end

-- ShyGear's verdict on an item. Nil without ShyGear, or until the game has loaded the item.
local function Verdict(item)
	local gear = Gear()
	if not gear then return nil end
	local _, link = C_Item.GetItemInfo(item)
	if not link then return nil end
	return gear:Judge(link) or nil
end

function Offer.Tally(content)
	local parts, count = {}, #content.quests + content.more
	parts[1] = count == 1 and "1 quest" or (count .. " quests")
	if content.xp > 0 then
		local most = UnitXPMax("player") or 0
		local share = most > 0 and math.floor(content.xp / most * 100 + 0.5) or 0
		parts[#parts + 1] = BreakUpLargeNumbers(content.xp) .. " XP" .. (share >= 1 and (" (" .. share .. "% of your level)") or "")
	end
	local upgrades = 0
	for _, quest in ipairs(content.quests) do
		-- You can only pick one, so several upgrades to choose from count as one.
		local chosen = false
		for _, each in ipairs(quest.choices) do
			local v = Verdict(each.item)
			if v and v.kind == "upgrade" then chosen = true end
		end
		if chosen then upgrades = upgrades + 1 end
		for _, each in ipairs(quest.items) do
			local v = Verdict(each.item)
			if v and v.kind == "upgrade" then upgrades = upgrades + 1 end
		end
	end
	if upgrades > 0 then parts[#parts + 1] = UI.Wrap(C.good, upgrades == 1 and "an upgrade" or (upgrades .. " upgrades")) end
	return table.concat(parts, DOT)
end

-- Blocks --------------------------------------------------------------------------------------------

-- Returns the item's slot and type, like "Chest  ·  Mail". `where` names a global string, like INVTYPE_CHEST.
local function What(kind, subKind, where)
	local slot = where and where ~= "" and _G[where] or nil
	if slot == "" then slot = nil end
	local what = subKind and subKind ~= "" and subKind ~= OTHER and subKind or nil
	if slot and what and what ~= slot then return slot .. DOT .. what end
	return slot or what or kind or ""
end

-- GetItemInfo returns nil until the game has loaded the item. We ask for it, and Late refills the hover when it
-- arrives.
local function ItemRow(each)
	local item = each.item
	local name, link, quality, _, _, kind, subKind, _, where, icon = C_Item.GetItemInfo(item)
	local times = (each.count or 1) > 1 and UI.Wrap(C.dim, "  x" .. each.count) or ""
	if not name then
		asked[item] = true
		C_Item.RequestLoadItemDataByID(item)
		local known = D.Name("items", item) or (ns.data.given and ns.data.given[item]) or ""
		return { icon = C_Item.GetItemIconByID(item), text = known .. times, color = C.head, item = item }
	end
	local color = ITEM_QUALITY_COLORS[quality or 1] or ITEM_QUALITY_COLORS[1]
	local row = { icon = icon, text = name .. times, color = { color.r, color.g, color.b }, item = item, link = link,
		right = What(kind, subKind, where), rightColor = C.dim, wrap = false }
	local v = Verdict(item)
	if v and v.kind == "upgrade" then
		local gear = Gear()
		local words = gear.Words and gear:Words(v) or ""
		row.right, row.rightColor = words ~= "" and words or "Upgrade", C.good
	elseif v and VERDICT[v.kind] then
		row.right, row.rightColor = VERDICT[v.kind], v.kind == "later" and C.alert or C.dim
		if v.kind == "cant" then row.color = C.dim end
	end
	return row
end

Offer.ItemRow = ItemRow

-- With more than P.short quests, each is shortened to keep the hover a sensible size. Only items that are upgrades
-- for you are listed, and where the quest leads is left out.
function Offer.Blocks(content)
	local blocks = {}
	local giver
	local short = #content.quests > P.short
	local more = content.more
	for index, quest in ipairs(content.quests) do
		if short and index > P.shortMost then
			more = more + 1
		else
			-- An empty title draws a line between quests. Nil draws nothing.
			local title = (quest.giver and quest.giver ~= giver and quest.giver) or (index > 1 and "") or nil
			giver = quest.giver
			local level = quest.level > 0 and UI.Wrap(C.dim, "  " .. quest.level) or ""
			local rows = { { seat = ns.MarkSeat("pickup"), text = quest.name .. level, color = quest.color,
				right = quest.xp and ("+%s XP"):format(BreakUpLargeNumbers(quest.xp)) or nil, rightColor = C.alert } }
			if quest.tags then rows[#rows + 1] = { text = quest.tags, quiet = true } end
			if quest.from then rows[#rows + 1] = { text = quest.from, color = C.alert } end
			if quest.says then
				rows[#rows + 1] = { text = quest.says }
			else
				for _, words in ipairs(quest.asks or {}) do rows[#rows + 1] = { text = words } end
			end
			local pays = {}
			if quest.money then pays[#pays + 1] = UI.Money(quest.money, false, 11) end
			if quest.share and quest.xp then pays[#pays + 1] = UI.Wrap(C.dim, ("%d%% of its XP at your level"):format(quest.share)) end
			if #pays > 0 then rows[#rows + 1] = { text = table.concat(pays, DOT) } end
			if quest.cost then rows[#rows + 1] = { text = "Costs " .. UI.Money(quest.cost, false, 11), color = C.alert } end
			blocks[#blocks + 1] = { title = title, rows = rows }
			-- ItemRow colors upgrades green (C.good), so that's how we find them.
			local function Things(heading, list, choose)
				if #list == 0 then return end
				local things, rest = {}, 0
				for _, each in ipairs(list) do
					local row = ItemRow(each)
					if short and row.rightColor ~= C.good then rest = rest + 1 else things[#things + 1] = row end
				end
				if #things > 0 then
					if rest > 0 then things[#things + 1] = { quiet = true, text = ("and %d more"):format(rest) } end
					blocks[#blocks + 1] = { title = heading, rows = things }
				elseif rest > 0 then
					rows[#rows + 1] = { quiet = true, text = choose and ("A choice of %d rewards"):format(rest)
						or (rest == 1 and "A reward" or ("%d rewards"):format(rest)) }
				end
			end
			Things(#quest.choices > 1 and "Choose one" or "You get", quest.choices, #quest.choices > 1)
			Things(#quest.choices > 1 and "And you get" or "You get", quest.items)
			if quest.spell then
				blocks[#blocks + 1] = { title = "Teaches", rows = { { icon = C_Spell.GetSpellTexture(quest.spell),
					text = C_Spell.GetSpellName(quest.spell) or "A spell", spell = quest.spell, right = "You learn it", rightColor = C.dim } } }
			end
			local onward = {}
			if quest.back and not short then
				onward[#onward + 1] = { quiet = true, text = "Turn in to " .. UI.Wrap(C.text, quest.back) .. (quest.zone and (", " .. quest.zone) or "") }
			end
			if quest.opens and not short then onward[#onward + 1] = { quiet = true, text = "Leads to " .. UI.Wrap(C.text, quest.opens) } end
			if quest.note then onward[#onward + 1] = { glyph = "note", tint = C.alert, color = C.alert, text = quest.note } end
			if #onward > 0 then blocks[#blocks + 1] = { rows = onward } end
		end
	end
	if more > 0 then
		blocks[#blocks + 1] = { rows = { { quiet = true, text = ("and %d more quest%s here"):format(more, more == 1 and "" or "s") } } }
	end
	return blocks
end

-- Refills the open hover after an item loads or ShyGear changes its mind.
local function Late()
	if waiting then return end
	waiting = true
	C_Timer.After(P.late, function()
		waiting = false
		wipe(asked)
		if ns.CardHover and ns.CardHover.Again then ns.CardHover.Again() end
	end)
end

Shy:On("SHY_LOGIN", function()
	local events = CreateFrame("Frame")
	events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	events:SetScript("OnEvent", function(_, _, item)
		if item and asked[item] then Late() end
	end)
	Shy:On("SHY_GEAR", Late)
end)
