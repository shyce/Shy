-- Turns the reasons you can't take a quest (L.Missing in Log.lua) into words, and sorts a zone's quests by state.

local ADDON, ns = ...
local D, W, L = ns.Data, ns.World, ns.Log
local UI = Shy.UI
local C = UI.colors

local Why = {}
ns.Why = Why

-- The state each L.Missing reason puts a quest in. With several reasons, the lowest RANK wins.
--   skip      can never be yours: another side, race or class, a raid quest, or not in the game
--   missed    too late to take it
--   yet       something to do first (any reason not listed here)
--   soft      only hidden by a setting or by you, so the quest still counts as available
local STANDS = {
	never = "skip", raid = "skip", side = "skip", race = "skip", class = "skip", log = "log", done = "done",
	maxLevel = "missed", instead = "missed", past = "missed", led = "missed", ["until"] = "missed", giver = "missed",
	repMax = "missed", learned = "missed", repeatable = "soft", hidden = "soft", outgrown = "soft", gray = "soft",
}
local RANK = { log = 1, done = 2, skip = 3, missed = 4, yet = 5, available = 6 }
-- The reputation each standing starts at, in the order of FACTION_STANDING_LABEL1 to 8.
local STANDINGS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }

local function Name(id)
	return D.Name("quests", id) or ("Quest " .. id)
end

local function Either(names)
	if #names <= 1 then return names[1] or "" end
	return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local function Races(side)
	local names = {}
	for race in side:gmatch("%d+") do
		local info = C_CreatureInfo.GetRaceInfo(tonumber(race))
		if info and info.raceName then names[#names + 1] = info.raceName end
	end
	return Either(names)
end

local function Classes(mask)
	local names, class, bit = {}, 1, 1
	while bit <= mask do
		if math.floor(mask / bit) % 2 == 1 then
			local info = C_CreatureInfo.GetClassInfo(class)
			if info and info.className then names[#names + 1] = info.className end
		end
		class, bit = class + 1, bit * 2
	end
	return Either(names)
end

local function Standing(value)
	local at = 1
	for i, from in ipairs(STANDINGS) do
		if value >= from then at = i end
	end
	return _G["FACTION_STANDING_LABEL" .. at] or ""
end

local function Faction(id)
	local info = C_Reputation.GetFactionDataByID(id)
	return info and info.name or "a faction"
end

-- Returns name, rank. rank is nil when you haven't learned it.
local function SkillName(id)
	local info = C_SkillInfo.GetSkillLineInfoByID(id)
	if info and info.name and info.name ~= "" then return info.name, info.rank end
	local name = C_TradeSkillUI.GetTradeSkillDisplayName(id)
	return name ~= "" and name or nil, nil
end

-- key: "n240" (creature) or "o12" (object).
local function Giver(key)
	local kind, id = tostring(key or ""):match("^(%a)(%d+)$")
	local thing = kind and D.Thing(kind, tonumber(id))
	return thing and thing.name or "Its giver"
end

local function Said(text, short, glyph, more)
	local said = more or {}
	said.text, said.short, said.glyph = text, short or text, glyph or "note"
	return said
end

-- One L.Missing reason in words: { text, short, glyph, right, quest, quests }.
--   text: a full line. short: lowercase, to follow a comma. right: how far you are.
--   quest: the quest it needs. quests: any one of these is enough.
function Why.Say(reason)
	local what, id, value = reason.what, reason.id, reason.value
	if what == "never" then return Said("Not offered in this game", "not in this game") end
	if what == "raid" then return Said("Raid quest", "raid quest", "kill") end
	if what == "log" then return Said("In your log", "in your log") end
	if what == "done" then return Said("Done", "done", "check") end
	if what == "repeatable" then return Said("Repeatable quests are hidden", "repeatable") end
	if what == "hidden" then return Said("Hidden by you", "hidden by you") end
	if what == "outgrown" then return Said("Low-level quests are hidden", "too low to list") end
	if what == "gray" then return Said("Gray: track low-level quests to see it", "gray, not listed", "talk") end
	if what == "unoffered" then return Said(Giver(value) .. " didn't offer it", nil, "talk") end
	if what == "level" then
		return Said("Level " .. value, "needs level " .. value, "up", { right = ("%d to go"):format(value - L.Level()) })
	end
	if what == "maxLevel" then return Said("Only to level " .. value, "only to level " .. value, "up") end
	if what == "side" then return Said((value == "A" and FACTION_ALLIANCE or FACTION_HORDE) .. " only") end
	if what == "race" then return Said(Races(value) .. " only") end
	if what == "class" then return Said(Classes(value) .. " only") end
	if what == "oneOf" then
		local first = value[1] and Name(value[1]) or "another quest"
		return Said(first, "needs " .. first .. (#value > 1 and " or another" or ""), "note", { quests = value })
	end
	if what == "before" then return Said(Name(id), "needs " .. Name(id), "note", { quest = id }) end
	if what == "instead" then return Said("Took " .. Name(id) .. " instead", "took " .. Name(id) .. " instead", "note", { quest = id }) end
	if what == "past" then return Said("Already on to " .. Name(id), "already on to " .. Name(id), "note", { quest = id }) end
	if what == "led" then return Said("Only leads to " .. Name(id), "only leads to " .. Name(id), "go", { quest = id }) end
	if what == "crumb" then return Said("Turn in " .. Name(id) .. " first", "turn in " .. Name(id) .. " first", "note", { quest = id }) end
	if what == "parent" then return Said("Comes with " .. Name(id), "comes with " .. Name(id), "note", { quest = id }) end
	if what == "until" then return Said("Not after " .. Name(id), "not after " .. Name(id), "note", { quest = id }) end
	if what == "disabled" then return Said("Not while you have " .. Name(id), "not while you have " .. Name(id), "note", { quest = id }) end
	if what == "spec" then return Said("A profession specialty", "needs a specialty", "book") end
	if what == "giver" then return Said("Nobody offers it to you", "nobody offers it to you", "talk") end
	if what == "learned" then
		local name = C_Spell.GetSpellName(value) or "what it teaches"
		return Said("You know " .. name .. " already", "you know " .. name, "check")
	end
	if what == "carry" then
		-- Any one of a list will do, and the list can be long, so only a single item is named.
		local item = #value == 1 and D.Item(value[1])
		if item then return Said("Needs " .. item.name .. " in your bags", "needs " .. item.name, "bag") end
		return Said("Needs an item you don't have", "needs an item you don't have", "bag")
	end
	if what == "skill" then
		-- 1 means it only has to be learned.
		local name, rank = SkillName(id)
		local words = (name or "A skill") .. (value > 1 and (" " .. value) or "")
		return Said(words, "needs " .. (name and words or words:lower()), "book",
			{ right = rank and ("you have %d"):format(rank) or "not learned" })
	end
	if what == "spell" then
		local name = C_Spell.GetSpellName(id) or "a skill"
		return Said("Learn " .. name .. " first", "learn " .. name .. " first", "book")
	end
	if what == "rep" then
		local data = C_Reputation.GetFactionDataByID(id)
		local words = ("%s with %s"):format(Standing(value), Faction(id))
		return Said(words, "needs " .. words, "star", { right = data and data.currentStanding and Standing(data.currentStanding) or nil })
	end
	if what == "repMax" then
		local words = ("Below %s with %s"):format(Standing(value), Faction(id))
		return Said(words, "below " .. words:sub(7), "star")
	end
	return Said(what)
end

-- Returns state, reasons (L.Missing's list), and the reason that decided the state (nil when available).
function Why.Standing(quest)
	local reasons = L.Missing(quest)
	local state, decided = "available", nil
	for _, reason in ipairs(reasons) do
		local stands = STANDS[reason.what] or "yet"
		if stands ~= "soft" and RANK[stands] < RANK[state] then state, decided = stands, reason end
	end
	return state, reasons, decided
end

-- Returns a few words for a list row ("needs level 12"), and the state.
function Why.Line(quest)
	local state, reasons, decided = Why.Standing(quest)
	if state == "available" then return reasons[1] and Why.Say(reasons[1]).short or "available", state end
	if state == "log" then
		local entry = L.entries[quest.id]
		return entry and entry.complete and "ready to turn in" or "in your log", state
	end
	return Why.Say(decided).short, state
end

-- Where a quest is picked up: { thing, name, map, x, y, yards } for the nearest friendly giver, else { name, item }
-- for the item that starts it, else nil. No map when the giver has no known place outdoors.
function Why.Starts(quest)
	local best, item
	for _, token in ipairs(quest.starts) do
		if token.kind == "i" then
			local record = D.Item(token.id)
			item = item or { name = record and record.name or C_Item.GetItemNameByID(token.id) or "an item", item = token.id }
		else
			local thing = D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then
				for _, place in ipairs(thing.places) do
					for i = 1, place.dungeon and 0 or #place.points, 2 do
						local yards = W.Distance(place.map, place.points[i], place.points[i + 1])
						-- yards is nil on another continent.
						if not best or (yards and (not best.yards or yards < best.yards)) then
							best = { thing = thing, name = thing.name, map = place.map, x = place.points[i], y = place.points[i + 1], yards = yards }
						end
					end
				end
				best = best or { thing = thing, name = thing.name }
			end
		end
	end
	return best or item
end

-- Names the map only when the distance can't be measured.
function Why.StartsWords(start)
	if start.item then return "From " .. start.name end
	local where = start.map and not start.yards and W.MapName(start.map)
	return start.name .. (where and (", " .. where) or "")
end

-- The mark for ns.MarkSeat, or nil for a quest that is neither available nor in your log.
function Why.MarkOf(quest, state)
	if state == "log" then
		local entry = L.entries[quest.id]
		return entry and entry.complete and "turnin" or "goal"
	end
	if state == "available" then return "pickup" end
end

-- Adds a quest you need first to `rows`, with a second line: what that quest needs, or where it starts.
local function QuestRows(rows, id)
	local quest = D.Quest(id)
	if not quest then
		rows[#rows + 1] = { glyph = "note", text = Name(id) }
		return
	end
	local state, _, decided = Why.Standing(quest)
	local mark, start = Why.MarkOf(quest, state), Why.Starts(quest)
	local row = { text = quest.name, right = start and W.Yards(start.yards) or nil, rightColor = C.hot }
	if mark then row.seat = ns.MarkSeat(mark) else row.glyph = "note" end
	rows[#rows + 1] = row
	local under
	if state == "yet" or state == "missed" then
		local said = Why.Say(decided)
		under = said.short:sub(1, 1):upper() .. said.short:sub(2)
	elseif state ~= "log" and start then
		under = Why.StartsWords(start)
	end
	if under then rows[#rows + 1] = { quiet = true, indent = 1, text = under } end
end

-- Shy.Hover content for a quest that isn't in your log.
function Why.Content(id)
	local quest = D.Quest(id)
	if not quest then return nil end
	local state, reasons = Why.Standing(quest)
	local sections = {}
	local content = { strip = "Quest", title = quest.name, sections = sections }
	local mark = Why.MarkOf(quest, state)
	if mark then content.seat = ns.MarkSeat(mark) end
	local color = GetQuestDifficultyColor(quest.level > 0 and quest.level or L.Level())
	content.titleColor = { color.r, color.g, color.b }
	local sub = {}
	if quest.level > 0 then sub[#sub + 1] = "Level " .. quest.level end
	local pays = L.Pays(quest)
	if pays and pays > 0 then sub[#sub + 1] = BreakUpLargeNumbers(pays) .. " XP" end
	if state == "done" then sub[#sub + 1] = "Done" end
	content.sub = table.concat(sub, "  \194\183  ")

	local needs, missed, quiet = {}, {}, {}
	for _, reason in ipairs(reasons) do
		local stands = STANDS[reason.what] or "yet"
		local said = Why.Say(reason)
		if stands == "yet" or stands == "missed" then
			local into = stands == "yet" and needs or missed
			if said.quests then
				-- List each name once: there's often a copy of the quest per race or side.
				local listed, count, any = {}, 0, {}
				for _, before in ipairs(said.quests) do
					local other = D.Quest(before)
					local name = other and other.name or Name(before)
					if not listed[name] and not (other and Why.Standing(other) == "skip") then
						listed[name], count = true, count + 1
						QuestRows(any, before)
					end
				end
				if count > 1 then
					sections[#sections + 1] = { title = "Needs one of", rows = any }
				elseif count == 1 then
					for _, row in ipairs(any) do into[#into + 1] = row end
				else
					QuestRows(into, said.quests[1])
				end
			elseif reason.what == "before" then
				QuestRows(into, reason.id)
			else
				into[#into + 1] = { glyph = said.glyph, text = said.text, right = said.right, rightColor = C.dim }
			end
		elseif stands == "soft" or stands == "skip" then
			quiet[#quiet + 1] = { glyph = said.glyph, quiet = true, text = said.text }
		end
	end
	if #needs > 0 then sections[#sections + 1] = { title = "Needs", rows = needs } end
	if #missed > 0 then sections[#sections + 1] = { title = "Missed", rows = missed } end
	if #quiet > 0 then sections[#sections + 1] = { rows = quiet } end

	local start = state ~= "done" and state ~= "skip" and Why.Starts(quest)
	if start then
		local rows = { { glyph = start.item and "loot" or "talk", text = start.name, right = W.Yards(start.yards), rightColor = C.hot } }
		local where = start.map and not start.yards and W.MapName(start.map)
		if where then rows[2] = { quiet = true, indent = 1, text = where } end
		-- The route never sends you to farm these, so say why.
		if start.item and D.LongShot(start.item) then
			rows[#rows + 1] = { quiet = true, indent = 1, text = "A rare drop. Watch for it as you go" }
		end
		sections[#sections + 1] = { title = "Starts with", rows = rows }
	end
	return content
end

-- The quests picked up on `map`: { log, available, yet, missed, done, sig }, each a list of { quest, line, state } in
-- level order. sig is the lists as one string: equal strings mean the same lists. Cached for one map until the log
-- or your level changes. Quests that can never be yours are left out.
local zone, zoneMap, zoneAt
function Why.Zone(map)
	local at = L.version .. ":" .. L.stamp
	if zone and zoneMap == map and zoneAt == at then return zone end
	zone = { log = {}, available = {}, yet = {}, missed = {}, done = {} }
	zoneMap, zoneAt = map, at
	for _, id in ipairs(D.StartsOnMap(map)) do
		local quest = D.Quest(id)
		if quest then
			local line, state = Why.Line(quest)
			local into = zone[state]
			if into then into[#into + 1] = { quest = quest, line = line, state = state } end
		end
	end
	local function Order(a, b)
		local la = a.quest.level > 0 and a.quest.level or a.quest.minLevel
		local lb = b.quest.level > 0 and b.quest.level or b.quest.minLevel
		if la ~= lb then return la < lb end
		return a.quest.id < b.quest.id
	end
	local sig = {}
	for _, key in ipairs({ "log", "available", "yet", "missed", "done" }) do
		table.sort(zone[key], Order)
		for _, each in ipairs(zone[key]) do sig[#sig + 1] = each.quest.id .. key .. each.line end
	end
	zone.sig = table.concat(sig, ",")
	return zone
end

-- Every map that quests start on, by continent: { { name, maps = { { map, name } } } }, sorted by name.
local zones
function Why.Zones()
	if zones then return zones end
	zones = {}
	local by = {}
	for _, map in ipairs(D.StartMaps()) do
		local info = Shy.MapInfo(map)
		if info and info.name and info.name ~= "" then
			local top, steps = info, 0
			while top and top.mapType ~= Enum.UIMapType.Continent and top.parentMapID and top.parentMapID ~= 0 and steps < 8 do
				top, steps = Shy.MapInfo(top.parentMapID), steps + 1
			end
			local key = top and top.mapType == Enum.UIMapType.Continent and top.name or "Elsewhere"
			local group = by[key]
			if not group then
				group = { name = key, maps = {} }
				by[key] = group
				zones[#zones + 1] = group
			end
			group.maps[#group.maps + 1] = { map = map, name = info.name }
		end
	end
	table.sort(zones, function(a, b) return a.name < b.name end)
	for _, group in ipairs(zones) do
		table.sort(group.maps, function(a, b)
			if a.name ~= b.name then return a.name < b.name end
			return a.map < b.map
		end)
	end
	return zones
end
