-- Hovers for stops, objectives and places on the maps, shown as Shy.Hover cards.
--
-- Show is for a row on the card, Beside for a pin on a map. Both return false for a zone, which Tips.ShowStop covers.
-- Errands add sections through stop.hover (Train.lua, Bags.lua).
--
-- "Kept" is a hover that stays open after you click its pin. It gets more detail and buttons (Full), and stays with
-- its stop when the route is rebuilt (Follow).
--
-- Whole and Docked return { sections, dial, strip, title... }. AsCard turns that into a card, which draws only its
-- `body`. After AsCard, changes to `sections` don't show.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide
local UI = Shy.UI
local C = UI.colors

local CardHover = {}
ns.CardHover = CardHover

-- The most to list of each.
local MOST_ROWS = 10         -- rows in a step
local MOST_STEPS = 4         -- steps on a merged pin
local MOST_PEOPLE = 5        -- stops on a merged pin
-- How many creatures to list for an objective. With several objectives on one hover each gets fewer: `shared` by the
-- number of objectives, then `least`.
local HUNT = { most = 3, shared = { 3, 2 }, least = 1 }

local MarkSeat = ns.MarkSeat

-- A "seat" is the icon beside a hover's title or row. This one is a plain glyph, for stops with no mark.
local function GlyphSeat(glyph)
	return { key = "shyquest-glyph", set = function(seat)
		if not seat.picture then
			seat.picture = seat:CreateTexture(nil, "ARTWORK")
			seat.picture:SetPoint("TOPLEFT", 2, -2)
			seat.picture:SetPoint("BOTTOMRIGHT", -2, 2)
		end
		Shy.Hover.Glyph(seat.picture, glyph, seat:GetWidth() - 4)
		UI.Tint(seat.picture, C.hot)
	end }
end

local ERRAND_GLYPH = { train = "book", sell = "bag", talent = "star" }

local function GoalGlyph(goal)
	for _, token in ipairs(goal and goal.tokens or {}) do
		if token.kind == "c" or token.kind == "k" then return "kill" end
		if token.kind == "o" then return "use" end
		if token.kind == "i" then return "loot" end
	end
	if goal and goal.type == "monster" then return "kill" end
	if goal and goal.type == "object" then return "use" end
	return "loot"
end

-- Removes the "3/8" from an objective's text. The row shows it on the right.
local function Counted(text)
	text = (text or ""):gsub("^%s*%d+/%d+%s+", ""):gsub("%s*:%s*%d+/%d+%s*$", "")
	return text
end

local function Experience(id)
	local xp = GetQuestLogRewardXP(id)
	return xp and xp > 0 and xp or nil
end

local function XpText(xp)
	return ("+%s XP"):format(BreakUpLargeNumbers(xp))
end

local function GoalRow(id, index, goal)
	local row = { glyph = GoalGlyph(goal), tint = ns.ToneColor(ns.QuestKind(id, index)), text = Counted(goal.text) }
	if goal.need and goal.need > 0 then
		row.count = { goal.have or 0, goal.need }
		row.right = ("%d/%d"):format(goal.have or 0, goal.need)
	end
	return row
end

-- Returns the creatures to kill for an objective. `chance` is the drop chance in percent, or nil if it's a kill or
-- we don't know.
local function Quarry(goal)
	local out, seen = {}, {}
	local function Add(npc, chance)
		if npc and not seen[npc] then
			seen[npc] = true
			out[#out + 1] = { npc = npc, chance = chance }
		end
	end
	for _, token in ipairs(goal and goal.tokens or {}) do
		if token.kind == "c" then
			Add(token.id)
		elseif token.kind == "k" then
			for _, id in ipairs(token.ids) do Add(id) end
		elseif token.kind == "i" then
			for _, each in ipairs(D.Droppers(token.id)) do Add(each.npc, each.chance) end
		end
	end
	return out
end

-- Joins names: "A or B", "A, B or others". With `kin`, names that start with the same words become "a Kolkar".
local function Either(names, kin)
	if #names == 1 then return names[1] end
	if kin then
		local first = {}
		for word in names[1]:gmatch("%S+") do first[#first + 1] = word end
		local shared = #first - 1
		for i = 2, #names do
			local n, words = 0, {}
			for word in names[i]:gmatch("%S+") do words[#words + 1] = word end
			while n < shared and n < #words - 1 and words[n + 1] == first[n + 1] do n = n + 1 end
			shared = n
		end
		if shared > 0 then return "a " .. table.concat(first, " ", 1, shared) end
	end
	if #names == 2 then return names[1] .. " or " .. names[2] end
	return names[1] .. ", " .. names[2] .. " or others"
end

-- How an NPC that isn't in the world until something happens appears (Data/Summons.lua). By kind: "d" another NPC
-- dies, "f" it joins a fight, "o" you use an object, "i" you use an item, "q" you accept a quest, "e" you turn one in.
local SUMMON_NAME = {
	d = function(id) return (D.Npc(id) or {}).name end,
	o = function(id) return (D.Object(id) or {}).name end,
	i = function(id) return (D.Item(id) or {}).name or C_Item.GetItemNameByID(id) end,
	q = function(id) return (D.Quest(id) or {}).name end,
}
SUMMON_NAME.f, SUMMON_NAME.e = SUMMON_NAME.d, SUMMON_NAME.q
local SUMMON_WORDS = { f = "Joins the fight with %s", o = "Appears when you use the %s", i = "Appears when you use %s",
	q = "Appears when you accept %s", e = "Appears when you turn in %s" }

-- Returns the sentence for that, or nil for an ordinary NPC.
local function Summoned(npc)
	for _, how in ipairs(D.Summons(npc) or {}) do
		local names, seen = {}, {}
		for _, id in ipairs(how.ids) do
			local name = SUMMON_NAME[how.kind] and SUMMON_NAME[how.kind](id)
			if name and name ~= "" and not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
		end
		if #names > 0 then
			local who = Either(names, how.kind == "d" or how.kind == "f")
			if how.kind ~= "d" then return SUMMON_WORDS[how.kind]:format(who) end
			if how.chance >= 100 then return ("Appears when %s dies"):format(who) end
			return ("Appears when %s dies, about 1 in %d kills"):format(who, math.floor(100 / how.chance + 0.5))
		end
	end
end
CardHover.Summoned = Summoned

-- Rows under an objective: who to kill, how rarely it drops, and how the creature appears. `who` is the guide's
-- wording ("Kill Verog the Dervish") and `names` the name in it. `title` is the hover's title, which isn't repeated.
local function Under(goal, title, who, names)
	local rows = {}
	if not goal or goal.finished then return rows end
	local quarry = Quarry(goal)
	-- The drop chance only makes sense for one creature: the only one, or the one the guide names.
	local one = #quarry == 1 and quarry[1] or nil
	for _, each in ipairs(names and not one and quarry or {}) do
		local npc = D.Npc(each.npc)
		if npc and npc.name:lower() == names:lower() then one = each end
	end
	local chance = one and D.OneIn(one.chance)
	local said = who and names and title and names:lower() ~= title:lower() and who or nil
	local text = said and chance and (said .. ", " .. chance) or said or (chance and (chance:gsub("^%l", string.upper)))
	if text then rows[1] = { quiet = true, indent = 1, text = text } end
	local told = {}
	for i = 1, math.min(3, #quarry) do
		local words = Summoned(quarry[i].npc)
		if words and not told[words] then
			told[words] = true
			rows[#rows + 1] = { glyph = "note", tint = C.alert, color = C.alert, indent = 1, text = words }
		end
	end
	return rows
end

local COMMAND_GLYPH = { ["goto"] = "go", fly = "fly", fp = "fly", hs = "home", home = "home", xp = "up", trainer = "book",
	vendor = "bag", zone = "go", subzone = "go", collect = "loot", train = "book" }

local Folds = G.Folds

-- Returns a guide step's lines as rows, and the quests you turn in there. The first open task is lit. G.Folds finds
-- lines that only repeat the next objective, and those are merged into it.
local function StepRows(view, title)
	local rows, handIns, more = {}, {}, 0
	local lit
	local folds, skip = Folds(view.lines)
	local function Add(row)
		if #rows < MOST_ROWS then rows[#rows + 1] = row else more = more + 1 end
	end
	for _, line in ipairs(view.lines) do
		local row, under
		local task = line.can or line.mark or COMMAND_GLYPH[line.command] ~= nil or line.command == "complete"
		if skip[line] then
			-- Merged into the objective below it.
		elseif line.done then
			row = { done = true, text = UI.PlainText(line.text) }
		elseif line.mark == "pickup" then
			row = { seat = MarkSeat("pickup"), text = line.text }
		elseif line.mark == "turnin" then
			local xp = line.id and Experience(line.id)
			row = { seat = MarkSeat("turnin"), text = line.text, right = xp and XpText(xp) or nil, rightColor = C.alert }
			if line.id and L.Has(line.id) then handIns[#handIns + 1] = line.id end
		elseif line.command == "complete" and line.id then
			local index = line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
			local goal = L.Goals(line.id)[index]
			row = goal and GoalRow(line.id, index, goal) or { glyph = "kill", tint = ns.ToneColor(ns.LineTone(line)), text = line.text }
			if goal then
				row.text = Counted(line.text)
				local fold = folds[line] or {}
				under = Under(goal, title, fold.who and (fold.who .. (fold.aside and (" (" .. fold.aside .. ")") or "")), fold.names)
			end
		elseif line.command == "collect" and line.id then
			local text = UI.PlainText(line.text)
			local have, need = text:match(":%s*(%d+)/(%d+)%s*$")
			row = { glyph = "loot", tint = ns.ToneColor(ns.LineTone(line)), text = Counted(text) }
			if need then row.count, row.right = { tonumber(have), tonumber(need) }, have .. "/" .. need end
			local fold = folds[line] or {}
			local goal = { tokens = { { kind = "i", id = line.id } } }
			under = Under(goal, title, fold.who and (fold.who .. (fold.aside and (" (" .. fold.aside .. ")") or "")), fold.names)
		elseif task then
			row = { glyph = COMMAND_GLYPH[line.command] or "go", text = line.text }
		else
			row = { text = line.text, quiet = true, indent = #rows > 0 and 2 or 0 }
		end
		if row then
			if task and not line.done and not lit then
				lit = true
				row.lit = true
			end
			Add(row)
			for _, extra in ipairs(under or {}) do Add(extra) end
		end
	end
	if more > 0 then rows[#rows + 1] = { glyph = "note", quiet = true, text = ("and %d more"):format(more) } end
	return rows, handIns
end

-- The quest text, one section per quest. The game only has it for quests in your log.
local function StoryOf(id)
	local text = L.Text(id)
	return text and text.story
end

local function Story(actions)
	local found, seen = {}, {}
	for _, action in ipairs(actions or {}) do
		local id = action.id
		if id and not seen[id] and L.Has(id) then
			seen[id] = true
			local story = StoryOf(id)
			if story then found[#found + 1] = { name = action.title, text = story } end
		end
	end
	local sections = {}
	for _, one in ipairs(found) do
		-- One blank line between paragraphs. The game's spacing varies.
		local story = one.text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\n%s*\n[%s\n]*", "\n\n")
		sections[#sections + 1] = { title = #found > 1 and one.name or "Quest text", story = story }
	end
	return sections
end

-- The same for a stop that isn't a guide step. `bare` leaves out the rows under each objective, to keep a merged pin
-- short.
local function ActionRows(stop, bare)
	local rows, handIns, seen = {}, {}, {}
	for _, action in ipairs(stop.actions) do
		local key = action.kind .. action.title
		if not seen[key] and #rows < MOST_ROWS then
			seen[key] = true
			if action.kind == "pickup" then
				local level = action.level or 0
				local quest = D.Quest(action.id)
				local xp = quest and L.Pays(quest)
				local color = level > 0 and GetQuestDifficultyColor(level) or nil
				rows[#rows + 1] = { seat = MarkSeat("pickup"), text = action.title .. (level > 0 and UI.Wrap(C.dim, "  " .. level) or ""),
					color = color and { color.r, color.g, color.b } or nil, wrap = false,
					right = xp and xp > 0 and XpText(xp) or nil, rightColor = C.alert }
			elseif action.kind == "turnin" then
				local xp = Experience(action.id)
				rows[#rows + 1] = { seat = MarkSeat("turnin"), text = action.title, right = xp and XpText(xp) or nil, rightColor = C.alert }
				handIns[#handIns + 1] = action.id
			else
				for index, goal in ipairs(L.Goals(action.id)) do
					local own = not stop.objective or stop.objective == index
					if not goal.finished and goal.text and goal.text ~= "" and own and #rows < MOST_ROWS then
						rows[#rows + 1] = GoalRow(action.id, index, goal)
						for _, extra in ipairs(bare and {} or Under(goal)) do
							if #rows < MOST_ROWS then rows[#rows + 1] = extra end
						end
					end
				end
			end
		end
	end
	if rows[1] and #rows > 1 then rows[1].lit = true end
	return rows, handIns
end

-- "to the north-east", or "right here" within 30 yards. World coordinates grow to the north and west, so the
-- compass goes counterclockwise.
local COMPASS = { "north", "north-west", "west", "south-west", "south", "south-east", "east", "north-east" }
local function Direction(stop)
	if not (stop.north and W.Known() and stop.continent == W.continent) then return nil end
	local north, west = stop.north - W.north, stop.west - W.west
	if north * north + west * west < 30 * 30 then return "right here" end
	local turn = math.atan2(west, north)
	local index = math.floor(turn / (math.pi / 4) + 0.5) % 8
	return "to the " .. COMPASS[index + 1]
end

-- The set of everything the hover already says, in lower case, so later sections don't repeat a name.
local function Said(content)
	local said = {}
	local function Note(text)
		if text and text ~= "" then said[UI.PlainText(text):lower()] = true end
	end
	Note(content.title)
	for _, section in ipairs(content.sections) do
		Note(section.title)
		for _, row in ipairs(section.rows or {}) do
			Note(row.text)
			-- The name in "Kill Verog the Dervish".
			Note(row.text and UI.PlainText(row.text):match("^%a+ (.+)$"))
		end
	end
	return said
end

-- The row for a place underground. Ground.Below is true when you're down there too.
local UNDER_SEAT = { key = "shyquest-under", set = function(seat)
	if not seat.art then
		seat.art = seat:CreateTexture(nil, "ARTWORK")
		UI.Mipped(seat.art, ns.UNDER_ART)
		seat.art:SetSize(14, 14)
		seat.art:SetPoint("CENTER")
	end
end }
local function UnderRow()
	local below = ns.Ground and ns.Ground.Below and ns.Ground.Below()
	return { seat = UNDER_SEAT, text = below and "Underground, on your level" or "Underground. Find the way in first",
		color = below and C.good or C.text }
end
CardHover.UnderRow = UnderRow

-- The "Where" section: what's there, then the zone and direction. `said` is from Said. Cards leave it out.
local function Where(stop, said)
	said = said or {}
	if not stop.map or not stop.x then return nil end
	local found = {}
	for _, name in ipairs(ns.Ground and ns.Ground.Names(stop, stop.map) or {}) do
		if #found < 2 and name and name ~= "" and not said[name:lower()] then found[#found + 1] = name end
	end
	local zone, way = W.MapName(stop.map), Direction(stop)
	local who = stop.who and not said[stop.who:lower()] and stop.who or nil
	local words = #found > 0 and table.concat(found, ", ") or who or zone or ""
	local more = zone and way and (zone .. ", " .. way) or zone or way
	if words == zone then more = way end
	-- The level of the place, like a tower's top. Underground is shown in a separate row instead.
	local under = ns.Underground and ns.Underground(stop)
	local level = not under and W.LevelWords(stop)
	if level then more = more and (more .. ", " .. level) or level end
	return { title = "Where", words = words, more = more, rows = under and { UnderRow() } or nil }
end

-- The "Pays" section: the XP you'd get, on a level bar. Cards leave it out.
local function Pays(handIns)
	local total, names = 0, {}
	for _, id in ipairs(handIns) do
		local xp = Experience(id)
		if xp then
			total = total + xp
			names[#names + 1] = (L.entries[id] or {}).title
		end
	end
	if total == 0 then return nil end
	local have, most = UnitXP("player") or 0, UnitXPMax("player") or 0
	local levels = most > 0 and have + total >= most
	local row = { glyph = "up", tint = C.alert, text = UI.Wrap(C.alert, XpText(total)) .. (#names == 1 and names[1] and ("  " .. UI.Wrap(C.dim, names[1])) or ""),
		right = levels and ("Level %d"):format(L.Level() + 1) or nil, rightColor = C.alert }
	return { title = "Pays", rows = { row }, bar = most > 0 and { have = have / most, gain = total / most } or nil }
end

-- The arrow and distance to a stop. `seated` shows only the stop's mark. That's for the stop the quest card already
-- points at (`lead`), and for when you're standing in the right area (stop.among).
local function Dial(stop, lead)
	if lead and select(2, ns.CardBox()) then return { seated = true } end
	if not stop.map then return nil end
	if stop.among then return { seated = true } end
	return {
		arrow = ns.MEDIA .. "Arrow",
		says = function() return W.Far(stop) end,
		yards = function() return stop.yards end,
		turn = function()
			-- W.Heading follows the path on the map, not a straight line.
			if stop.north then return (W.Heading(stop.continent, stop.north, stop.west)) end
		end,
	}
end

local STRIPS = { turnin = "Turn in", pickup = "Pick up", goal = "Objective" }
local NOTES = { clock = "ON A TIMER", failed = "FAILED QUEST", grind = "BETTER THAN GRINDING", class = "FOR YOUR CLASS" }

local function StepName(view)
	if view.who then return view.who end
	for _, line in ipairs(view.lines) do
		if not line.done then return UI.PlainText(line.text) end
	end
	return view.lines[1] and UI.PlainText(view.lines[1].text) or ("Step " .. G.Number(view.step.index, view.guide))
end

local function StepSeat(view)
	for _, line in ipairs(view.lines) do
		if not line.done and line.mark then
			return MarkSeat(line.mark, nil, nil, line.mark == "goal" and ns.LineTone(line) or nil)
		end
	end
	return MarkSeat("guide")
end

local function StepHead(content, view)
	local number, total = G.Number(view.step.index, view.guide)
	content.note = view.guide.name
	content.title = StepName(view)
	content.sub = ("Step %d of %d"):format(number, total)
	content.seat = StepSeat(view)
end

-- Identifies a stop, because a route rebuild makes new stop tables. The key of a quest stop changes when its first
-- quest or its spot does.
local function Key(stop)
	if stop.kind == "guide" then return "guide:" .. stop.view.step.index end
	if stop.kind == "errand" then return "errand:" .. tostring(stop.errand) end
	if stop.kind == "way" then return "way:" .. stop.way.id end
	local first = stop.actions and stop.actions[1]
	return ("%s:%s:%s:%s:%s"):format(stop.kind, first and first.id or "", stop.map or 0, stop.x or 0, stop.y or 0)
end
CardHover.Key = Key

-- Returns everything about a stop, or nil for a zone. `way` always includes the arrow to it. Without `way`, the stop
-- the card points at has none.
local function Whole(stop, way)
	local sections = {}
	local heading = R.stops[1]
	local content = { sections = sections, dial = Dial(stop, not way and heading ~= nil and Key(stop) == Key(heading)) }
	-- Pins.lua merges pins that would overlap.
	if stop.members then
		local members = stop.members
		content.title = ("%d here"):format(#members)
		content.seat = MarkSeat(members[1].kind, nil, nil, ns.StopTone(members[1]))
		local handIns, all = {}, {}
		for i = 1, math.min(MOST_PEOPLE, #members) do
			local member = members[i]
			local rows, theirs = ActionRows(member, true)
			for _, row in ipairs(rows) do row.lit = nil end
			for _, id in ipairs(theirs) do handIns[#handIns + 1] = id end
			for _, action in ipairs(member.actions or {}) do all[#all + 1] = action end
			sections[#sections + 1] = { title = (R.Describe(member)), rows = rows }
		end
		if #members > MOST_PEOPLE then
			sections[#sections + 1] = { rows = { { quiet = true, text = ("and %d more here"):format(#members - MOST_PEOPLE) } } }
		end
		sections[#sections + 1] = Where(stop, Said(content))
		sections[#sections + 1] = Pays(handIns)
		return content
	end
	if stop.kind == "guide" then
		local view = stop.view
		content.strip = stop.watched and "Watching for" or stop.catch == "leaving" and "Before you leave" or stop.catch and "Catching up" or stop.here and "Right here" or stop.side and "Along the way" or "Guide step"
		StepHead(content, view)
		local rows, handIns = StepRows(view, content.title)
		sections[#sections + 1] = { title = "To do", rows = rows }
		-- Set when it's a step from earlier in the guide.
		local why = ns.CATCH_WHY and ns.CATCH_WHY[stop.catch]
		if why then
			rows[#rows + 1] = { glyph = "note", tint = C.alert, color = C.alert,
				text = why .. (stop.offered and " It's a bit off your route." or "") }
		end
		-- Several steps on one pin.
		local views = stop.views or {}
		if #views > 1 then
			-- G.Number only counts steps for your character.
			local first, total = G.Number(view.step.index, view.guide)
			local last = G.Number(views[#views].step.index, view.guide)
			content.sub = last - first == #views - 1 and ("Steps %d-%d of %d"):format(first, last, total)
				or ("Step %d of %d and %d more here"):format(first, total, #views - 1)
		end
		for i = 2, math.min(#views, MOST_STEPS) do
			local more, theirs = StepRows(views[i], StepName(views[i]))
			for _, row in ipairs(more) do row.lit = nil end
			for _, id in ipairs(theirs) do handIns[#handIns + 1] = id end
			sections[#sections + 1] = { title = "Then: " .. StepName(views[i]), rows = more }
		end
		if #views > MOST_STEPS then
			sections[#sections + 1] = { rows = { { quiet = true, text = ("and %d more steps here"):format(#views - MOST_STEPS) } } }
		end
		local open = {}
		for _, one in ipairs(#views > 0 and views or { view }) do
			for _, action in ipairs(one.actions) do
				if not action.done then open[#open + 1] = action end
			end
		end
		for _, section in ipairs(Story(open)) do sections[#sections + 1] = section end
		sections[#sections + 1] = Where(stop, Said(content))
		sections[#sections + 1] = Pays(handIns)
	elseif stop.kind == "errand" then
		content.strip = stop.strip or (stop.taken and "On your way" or stop.soon and "Worth doing now" or "Errand")
		content.note = stop.caption
		content.title = stop.title
		content.sub, content.subHot = stop.lines and stop.lines[1], true
		local sign = ns.StopMark(stop)
		content.seat = sign ~= stop.kind and MarkSeat(sign, nil, nil, ns.StopTone(stop)) or GlyphSeat(ERRAND_GLYPH[stop.errand] or "note")
		local own = stop.hover and stop.hover()
		for _, section in ipairs(own or {}) do sections[#sections + 1] = section end
		if not own then
			local rows = {}
			for i = 2, #(stop.lines or {}) do rows[#rows + 1] = { glyph = "note", text = stop.lines[i] } end
			if #rows > 0 then sections[#sections + 1] = { title = "To do", rows = rows } end
		end
		sections[#sections + 1] = Where(stop, Said(content))
	elseif stop.kind == "way" then
		-- A stop you added yourself (Plan.lua).
		content.strip, content.note = "Your route", stop.caption
		content.title = stop.title
		content.sub, content.subHot = stop.lines[1], true
		content.seat = MarkSeat("way")
		sections[#sections + 1] = Where(stop, Said(content))
	elseif stop.kind == "fly" then
		local title, lines = R.Describe(stop)
		-- Boats and zeppelins set stop.strip and stop.note.
		content.strip, content.title = stop.strip or "Fly there", title
		content.sub, content.subHot = lines[1], true
		content.seat = GlyphSeat("fly")
		sections[1] = { title = "To do", rows = { { glyph = "fly", text = title }, { glyph = "note", quiet = true, text = stop.note or "Faster than walking" } } }
		sections[2] = Where(stop, Said(content))
	elseif stop.kind == "turnin" or stop.kind == "pickup" or stop.kind == "goal" then
		local title, _, where = R.Describe(stop)
		content.strip = STRIPS[stop.kind]
		content.note = stop.chosen and "HEADING TO" or NOTES[stop.detour] or (stop.detour and "ON YOUR WAY") or nil
		content.title = title
		content.sub = where
		content.seat = MarkSeat(stop.kind, nil, nil, ns.StopTone(stop))
		local rows, handIns = ActionRows(stop)
		sections[#sections + 1] = { title = "To do", rows = rows }
		for _, section in ipairs(Story(stop.actions)) do sections[#sections + 1] = section end
		sections[#sections + 1] = Where(stop, Said(content))
		sections[#sections + 1] = Pays(handIns)
	else
		return nil
	end
	return content
end

-- A card row's hover ---------------------------------------------------------------------------------
-- The row already shows the name, the lines, the counts and the XP. This only adds what you can't see there.

-- An NPC's title, or an enemy's level and rank.
local function Kind(thing)
	if not thing then return nil end
	if thing.title then return thing.title end
	local ours = (UnitFactionGroup("player") or ""):sub(1, 1)
	if (thing.maxLevel or 0) > 0 and not (thing.side or ""):find(ours, 1, true) then return D.LevelText(thing) end
end

-- Returns the NPC a stop is named after, or nil.
local function Subject(stop)
	local view = stop.view
	if not view then return stop.thing end
	for _, target in ipairs(view.targets or {}) do
		if target.npc and target.name == view.who then return D.Npc(target.npc) end
	end
end

-- What a quest you haven't taken will ask for, from our data.
local function Asks(id)
	local rows = {}
	local quest = D.Quest(id)
	for _, token in ipairs(quest and quest.goals or {}) do
		local row
		if token.kind == "c" or token.kind == "k" then
			local names = {}
			for _, npc in ipairs(token.ids or { token.id }) do
				local record = D.Npc(npc)
				if record then names[#names + 1] = record.name end
			end
			if #names > 0 then row = { glyph = "kill", tint = ns.ToneColor("kill"), text = Either(names) } end
		elseif token.kind == "i" then
			local item = D.Item(token.id)
			if item then row = { glyph = "loot", tint = ns.ToneColor(ns.ItemKind(token.id)), text = item.name } end
		elseif token.kind == "o" then
			local object = D.Object(token.id)
			if object then row = { glyph = "use", tint = ns.ToneColor("gather"), text = object.name } end
		end
		if row and #rows < MOST_ROWS then
			rows[#rows + 1] = row
			for _, extra in ipairs(Under({ tokens = { token } })) do rows[#rows + 1] = extra end
		end
	end
	return rows
end

-- The row for who you hand a quest in to, or nil if the hover already names them. The zone shows if it isn't `map`.
local function Back(id, said, map)
	local quest = D.Quest(id)
	local ender = quest and R.Usable(quest.ends)
	local thing = ender and D.Thing(ender.kind, ender.id)
	if not thing or said[thing.name:lower()] then return nil end
	local place = thing.places and thing.places[1]
	local zone = place and place.map ~= map and W.MapName(place.map)
	local xp = Experience(id) or quest.xp
	return { seat = MarkSeat("turnin"), text = thing.name .. (zone and UI.Wrap(C.dim, "  " .. zone) or ""),
		right = xp and xp > 0 and XpText(xp) or nil, rightColor = C.alert }
end

-- Like Whole, for a card row. Returns nil for stops it doesn't cover, and then Whole is used.
local function Docked(stop)
	local kind = stop.kind
	if stop.members or not (kind == "guide" or kind == "pickup" or kind == "turnin" or kind == "goal") then return nil end
	local heading = R.stops[1]
	local content = { sections = {}, dial = Dial(stop, heading ~= nil and Key(stop) == Key(heading)) }
	local sections = content.sections
	local view = stop.view
	local picks, back, handed, open = {}, {}, {}, {}
	local function Objective(id, goal, fold)
		fold = fold or {}
		local who = fold.who and (fold.who .. (fold.aside and (" (" .. fold.aside .. ")") or ""))
		local rows = Under(goal, content.title, who, fold.names)
		if #rows > 0 then sections[#sections + 1] = { title = Counted(goal.text), rows = rows } end
		if id then back[#back + 1] = id end
	end
	if view then
		content.title, content.seat = StepName(view), StepSeat(view)
		local folds = Folds(view.lines)
		for _, line in ipairs(view.lines) do
			if not line.done and line.id then
				if line.command == "complete" then
					local index = line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
					local goal = L.Goals(line.id)[index]
					if goal and not goal.finished then Objective(line.id, goal, folds[line]) end
				elseif line.command == "collect" then
					Objective(nil, { text = UI.PlainText(line.text), tokens = { { kind = "i", id = line.id } } }, folds[line])
				elseif line.mark == "pickup" then
					picks[#picks + 1] = line.id
				elseif line.mark == "turnin" then
					handed[line.id] = true
				end
			end
		end
		for _, action in ipairs(view.actions) do
			if not action.done then open[#open + 1] = action end
		end
	else
		content.title = (R.Describe(stop))
		content.seat = MarkSeat(kind, nil, nil, ns.StopTone(stop))
		for _, action in ipairs(stop.actions) do
			if action.kind == "pickup" then
				picks[#picks + 1] = action.id
			elseif action.kind == "turnin" then
				handed[action.id] = true
			else
				for index, goal in ipairs(L.Goals(action.id)) do
					if (not stop.objective or stop.objective == index) and not goal.finished and goal.text and goal.text ~= "" then
						Objective(action.id, goal)
					end
				end
			end
		end
		open = stop.actions
	end
	content.strip = Kind(Subject(stop))
	-- Why you're sent back to an earlier step. The card's first row already says it.
	local why = ns.CATCH_WHY and ns.CATCH_WHY[stop.catch]
	if why and not (heading ~= nil and Key(stop) == Key(heading)) then
		table.insert(sections, 1, { rows = { { glyph = "note", tint = C.alert, color = C.alert,
			text = why .. (stop.offered and " It's a bit off your route." or "") } } })
	end
	for _, id in ipairs(picks) do
		local rows = Asks(id)
		if #rows > 0 then
			sections[#sections + 1] = { title = #picks > 1 and (D.Quest(id) or {}).name or "Asks for", rows = rows }
		end
		back[#back + 1] = id
	end
	local said, rows, seen = Said(content), {}, {}
	for _, id in ipairs(back) do
		local row = not seen[id] and not handed[id] and Back(id, said, stop.map)
		seen[id] = true
		if row and #rows < MOST_STEPS then rows[#rows + 1] = row end
	end
	if #rows > 0 then sections[#sections + 1] = { title = "Turn in to", rows = rows } end
	for _, section in ipairs(Story(open)) do sections[#sections + 1] = section end
	return content
end

-- The color of a stop's mark. Nil means the accent color.
local function Light(stop)
	if stop.members then stop = stop.members[1] end
	if stop.kind == "pickup" or stop.kind == "turnin" then return ns.MARK.gold end
	local tone = ns.StopTone(stop)
	if tone then return ns.ToneColor(tone) end
	for _, line in ipairs(stop.kind == "guide" and stop.view.lines or {}) do
		if not line.done and line.mark then
			if line.mark == "pickup" or line.mark == "turnin" then return ns.MARK.gold end
			tone = line.mark == "goal" and ns.LineTone(line)
			return tone and ns.ToneColor(tone) or nil
		end
	end
	return nil
end

-- Turns content into a Shy.Hover card. The "Where" and "Pays" sections, the arrow and the note are left out. `light` is
-- the mark's color. `far` is the distance to show, or nil. Shy.Hover keeps `stop` as frame.about, for OnKeep.
local SLIM_WIDE = 236        -- width of a card for the maps
local DOT = "  \194\183  "
local function AsCard(content, light, far, stop)
	local body = {}
	for _, section in ipairs(content.sections) do
		if section.story then
			body[#body + 1] = { title = section.title, story = section.story, at = section.at }
		elseif not section.bar and section.rows and #section.rows > 0 then
			body[#body + 1] = { title = section.title, rows = section.rows }
		end
	end
	if #body == 1 and body[1].title == "To do" then body[1].title = nil end
	-- The line under the title. "Guide step" is left out when the step's number follows.
	local key = {}
	local function Add(text, color)
		if not text or text == "" then return end
		if #key > 0 then key[#key + 1] = { text = DOT, color = C.dim } end
		key[#key + 1] = { text = text, color = color }
	end
	local sub = content.sub
	if content.strip ~= "Guide step" or not sub then Add(content.strip, light or C.hot) end
	Add(sub, (#key == 0 and (light or C.hot)) or (content.subHot and C.text) or C.dim)
	return { card = true, about = stop, title = content.title, seat = content.seat, light = light,
		kind = far, key = #key > 0 and key or nil, body = body, extras = content.extras,
		edge = content.edge }
end

local function Far(stop)
	local here = stop.among or (stop.yards and stop.yards < 10)
	return here and "Here" or (stop.yards and W.Far(stop)) or nil
end

local function Slim(content, stop)
	return AsCard(content, Light(stop), Far(stop), stop)
end

-- The body for an errand, a flight or a stop you added. Lines you can already read on `row` are left out, but not
-- ones the row cuts short. Without a row, everything is listed.
local ASIDE = { errand = true, fly = true, way = true }
local function Aside(stop, row, glide)
	local seen = {}
	if row then
		local shown = { row.title }
		for _, words in ipairs(row.lines or {}) do shown[#shown + 1] = words end
		for _, words in pairs(shown) do
			if words:IsShown() and not words:IsTruncated() then seen[UI.PlainText(words:GetText() or "")] = true end
		end
	end
	local body = {}
	local function Say(text, color)
		if text and text ~= "" and not seen[UI.PlainText(text)] then body[#body + 1] = { text = text, color = color } end
	end
	local _, lines = R.Describe(stop)
	for _, text in ipairs(lines or {}) do Say(text) end
	local own = stop.kind == "errand" and stop.hover and stop.hover()
	for _, section in ipairs(own or {}) do
		if section.story then
			body[#body + 1] = { title = section.title, story = section.story, at = section.at }
		elseif section.rows and #section.rows > 0 then
			body[#body + 1] = { title = section.title, rows = section.rows }
		end
	end
	if not own and stop.tip then
		local said = Shy.Hover.Lines()
		stop.tip(said)
		for _, line in ipairs(said) do Say(line.text, C.dim) end
	end
	if glide then body[#body + 1] = { title = glide.title, rows = glide.rows } end
	return body
end

-- Returns the content for a stop, nil for a zone, or false if there's nothing to add to the row.
--   way      always include the arrow and distance
--   slim     a card, for a pin on a map
--   docked   a card for a row on the quest card. `row` is that row
function CardHover.Content(stop, way, slim, docked, row)
	local own = docked and Docked(stop)
	local content = own or Whole(stop, way)
	-- Falling or crossing water safely on the way (Glide.lua). It goes before "Where" and "Pays".
	local heading = R.stops[1]
	local glide = content and heading and ns.Glide and Key(stop) == Key(heading) and ns.Glide.Section(stop)
	if glide then
		local at = #content.sections + 1
		for i, section in ipairs(content.sections) do
			if section.words or section.bar then
				at = i
				break
			end
		end
		table.insert(content.sections, at, glide)
	end
	if content and docked then
		-- The first row's arrow is already on the quest card.
		local leads = heading ~= nil and Key(stop) == Key(heading)
		local pointed = (way or not leads) and stop.north ~= nil and not stop.among
		local card = AsCard(content, Light(stop), (way or pointed) and Far(stop) or nil, stop)
		if pointed then
			card.way = { arrow = ns.MEDIA .. "Arrow", says = function() return Far(stop) end,
				turn = function()
					if stop.north and stop.continent == W.continent then return (W.Heading(stop.continent, stop.north, stop.west)) end
				end }
		end
		local aside = ASIDE[stop.kind] and not stop.members
		if aside then
			card.body = Aside(stop, row, glide)
			card.key = content.strip and { { text = content.strip, color = card.light or C.hot } } or nil
		end
		-- A picture of a place that's hard to find, when you're close (Spots.lua).
		local spot = ns.Spots and ns.Spots.Block(stop)
		if spot then table.insert(card.body, 1, spot) end
		local id, index = CardHover.ObjectiveOf(stop)
		local model = id and CardHover.Hunted(id, index)
		if model and (model.creature or model.display or model.file) then table.insert(card.body, 1, { model = model }) end
		card.docked = true
		if aside and #card.body == 0 and not card.way then return false end
		return card
	end
	return content and slim and Slim(content, stop) or content
end

-- The hover for a colored area on the map. `hits` is from Ground.Under: one for each kind of area at that point, since
-- they can overlap. One section per quest.
local HERE = { kill = "Kill here", loot = "Loot here", gather = "Gather here", talk = "Talk here", buy = "Buy here", go = "Go here", find = "Found here" }
local GROUND_GLYPH = { kill = "kill", loot = "loot", gather = "use", talk = "talk", buy = "buy", go = "go", find = "go" }
function CardHover.Ground(hits)
	local content = { strip = HERE[hits[1].kind] or "Here", sections = {} }
	if #hits > 1 then
		-- "Loot and kill here".
		local words = {}
		for i, hit in ipairs(hits) do
			local word = ns.KIND[hit.kind].word
			words[i] = i == 1 and word or word:lower()
		end
		content.strip = table.concat(words, ", ", 1, #words - 1) .. " and " .. words[#words] .. " here"
	end
	local by, said = {}, {}      -- quest name -> its section, and the objectives already listed
	local model, light           -- the 3D model and its color
	-- A row without an objective means the whole quest.
	local function Listed(row, index, goal)
		return (not row.objective or row.objective == index) and not goal.finished and goal.text and goal.text ~= ""
	end
	-- With more objectives, each lists fewer creatures.
	local listed, counted = 0, {}
	for _, hit in ipairs(hits) do
		for _, row in ipairs(hit.rows) do
			local id = row.quest
			for index, goal in ipairs(id and L.entries[id] and L.Goals(id) or {}) do
				if Listed(row, index, goal) and not counted[id .. ":" .. index] then
					counted[id .. ":" .. index] = true
					listed = listed + 1
				end
			end
		end
	end
	local most = HUNT.shared[listed] or HUNT.least
	for _, hit in ipairs(hits) do
		local kind = hit.kind
		for _, row in ipairs(hit.rows) do
			local id = row.quest
			local entry = id and L.entries[id]
			local name = entry and entry.title or (id and D.Name("quests", id)) or (row.names and row.names[1]) or row.text
			local section = by[name]
			if not section then
				section = { title = name, rows = {} }
				by[name] = section
				content.sections[#content.sections + 1] = section
				if not content.title then
					content.title = name
					content.seat = MarkSeat("goal", nil, nil, kind)
				end
			end
			local any = false
			for index, goal in ipairs(entry and L.Goals(id) or {}) do
				if Listed(row, index, goal) then
					any = true
					if not said[id .. ":" .. index] then
						said[id .. ":" .. index] = true
						local staged, under, _, _, shade, hunted = CardHover.Hunted(id, index, nil, most)
						section.rows[#section.rows + 1] = GoalRow(id, index, goal)
						if staged and not model and (staged.creature or staged.display or staged.file) then model, light = staged, shade end
						-- With nothing to kill, Hunted's row would only repeat where it is.
						for _, extra in ipairs((hunted or 0) > 0 and under or Under(goal)) do
							extra.indent = (extra.indent or 0) + 1
							section.rows[#section.rows + 1] = extra
						end
					end
				end
			end
			if not any and name ~= row.text then
				-- No open objective to list, so say what's here instead.
				for i, each in ipairs(row.names or { row.text }) do
					if each ~= name or i > 1 then
						section.rows[#section.rows + 1] = { glyph = GROUND_GLYPH[kind] or "go", tint = ns.ToneColor(kind), text = row.word .. " " .. each }
					end
				end
			end
		end
	end
	if not content.title then return nil end
	if hits.under then
		content.strip = content.strip:gsub(" here$", " underground")
		table.insert(content.sections[1].rows, 1, UnderRow())
	end
	-- A single quest's name is already the title.
	if #content.sections == 1 then
		content.sections[1].title = nil
	else
		content.title = ("%d quests here"):format(#content.sections)
	end
	local card = AsCard(content, ns.ToneColor(hits[1].kind))
	if model then
		model.color = light or model.color
		card.body[#card.body + 1] = { model = model }
	end
	return card, SLIM_WIDE
end

-- The hover for a line of your route on the map. It's the hover of the stop it leads to, plus `how` you get there
-- ("Walk from 3"), in the line's `color`. `far` is the distance as text, or nil.
function CardHover.Leg(stop, how, far, color)
	local card = CardHover.Content(stop, true, true)
	if not card then return nil end
	local key = { { text = how, color = color or C.text } }
	for i, part in ipairs(card.key or {}) do
		if i == 1 then key[#key + 1] = { text = DOT, color = C.dim } end
		key[#key + 1] = part
	end
	card.key, card.kind = key, far
	return card, SLIM_WIDE
end

-- Returns the 3D model for an objective, its creatures with the best one first, and its entry in R.Objectives. The
-- model shows `icon` or `art` until the game has loaded the creature.
local function ObjectiveStage(id, index, goal, color)
	local where = R.Objectives and R.Objectives(id)[index]
	local source = where and where.source
	local quarry = Quarry(goal)
	-- The one your route sends you to goes first, then the quickest (R.SourceRanks), then the best drop chance.
	local shown = source and source.id
	local ranks = R.SourceRanks and R.SourceRanks(id, index) or {}
	table.sort(quarry, function(a, b)
		if (a.npc == shown) ~= (b.npc == shown) then return a.npc == shown end
		local ra, rb = ranks[a.npc] or math.huge, ranks[b.npc] or math.huge
		if ra ~= rb then return ra < rb end
		return (a.chance or 100) > (b.chance or 100)
	end)
	local bought = source ~= nil and source.how == "auction"
	if bought then quarry = {} end
	local creature = source and (source.how == "kill" or source.how == "drops") and source.id or (quarry[1] and quarry[1].npc) or nil
	local object = not creature and source and (source.how == "use" or source.how == "holds") and source.id or nil
	local item
	for _, token in ipairs(goal.tokens or {}) do
		if token.kind == "i" then
			item = token.id
			break
		end
	end
	local icon = item and C_Item.GetItemIconByID(item) or nil
	local kind = ns.QuestKind(id, index)
	return { creature = creature, display = creature and D.Look("n", creature) or nil, file = object and D.Look("o", object) or nil,
		icon = icon, color = color,
		art = not icon and ns.EmblemArt(ns.ToneSign(kind)) or nil }, quarry, where
end

-- The objective's letter disc (ns.Objectives) as the title's icon.
local function LetterSeat(one)
	return { key = "shyquest-letter", set = function(seat)
		if not seat.disc then
			seat.disc = ns.CreateLetter(seat, 14)
			seat.disc:SetPoint("CENTER")
		end
		seat.disc:Set(one)
	end }
end

-- Where to get an objective, for every hover that shows one. Returns the model, the rows, its entry in R.Objectives,
-- the goal, the color and the number of creatures. Nil if the objective has no text yet. `color` defaults to the
-- objective's shade, and `most` (how many creatures to list) to HUNT.most.
local function Hunted(id, index, color, most)
	local goal = id and index and L.Has(id) and L.Goals(id)[index]
	if not goal or not goal.text or goal.text == "" then return nil end
	local one = ns.Objective(id, index)
	color = color or (one and one.shade) or ns.ToneColor(ns.QuestKind(id, index))
	local model, quarry, where = ObjectiveStage(id, index, goal, color)
	most = most or HUNT.most
	local rows = {}
	for i = 1, math.min(most, #quarry) do
		local npc = D.Npc(quarry[i].npc)
		if npc then
			local odds, level = D.OneIn(quarry[i].chance, true), D.LevelText(npc)
			-- `name = true` shortens a long name instead of wrapping it.
			rows[#rows + 1] = { glyph = GoalGlyph(goal), tint = color, text = npc.name, name = true,
				right = odds and level and (odds .. " \194\183 " .. level) or odds or level, rightColor = C.dim }
			local words = Summoned(quarry[i].npc)
			if words then rows[#rows + 1] = { glyph = "note", tint = C.alert, color = C.alert, indent = 1, text = words } end
		end
	end
	if #quarry > most and most >= HUNT.most then rows[#rows + 1] = { quiet = true, text = ("and %d more"):format(#quarry - most) } end
	-- Nothing to kill, so say where it is, or what it costs at the auction house.
	if #rows == 0 and where and where.source and where.source.how == "auction" then
		local cost = ns.Stock.Cost(where.source.item)
		rows[1] = { glyph = "coin", tint = color, text = "Buy at auction", right = cost and (UI.Money(cost, false, 11) .. " each") or nil,
			rightColor = C.dim }
	elseif #rows == 0 and where and where.source and where.source.name ~= "" then
		rows[1] = { glyph = "use", tint = color, text = where.source.name }
	end
	return model, rows, where, goal, color, #quarry
end
CardHover.Hunted = Hunted

-- Returns the quest and objective a stop is for, or nil. A guide step can have several. Then it's the one its place on
-- the map is for (stop.aimed is that line's number), or else the first open one.
function CardHover.ObjectiveOf(stop)
	if not stop then return nil end
	if stop.kind == "goal" then
		local action = stop.objective and stop.actions and stop.actions[1]
		if action and action.id then return action.id, stop.objective end
		return nil
	end
	if stop.kind == "guide" and stop.view then
		-- "complete 22,1" is quest 22, objective 1. "collect 1234,5,22" is item 1234, five of them, for quest 22.
		local function Of(line)
			if line.command == "complete" and line.id then
				return line.id, line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
			elseif line.command == "collect" and line.id then
				local quest = tonumber((line.spec or ""):match("^%s*%d+%s*,%s*%d+%s*,%s*(%d+)"))
				for index, goal in ipairs(quest and L.Has(quest) and L.Goals(quest) or {}) do
					for _, token in ipairs(goal.tokens or {}) do
						if token.kind == "i" and token.id == line.id then return quest, index end
					end
				end
			end
		end
		local first
		for _, line in ipairs(stop.view.lines or {}) do
			if not line.done then
				local id, index = Of(line)
				if id then
					if stop.aimed and line.number == stop.aimed then return id, index end
					if not first then first = { id, index } end
				end
			end
		end
		if first then return first[1], first[2] end
	end
end

-- The 3D model of one creature.
function CardHover.Creature(npc, color)
	color = color or C.hot
	return { creature = npc, display = D.Look("n", npc), color = color,
		art = ns.EmblemArt(ns.ToneSign("kill")) }
end

-- Shows the hover for one objective on the quest card. `card` is the frame it goes beside.
function CardHover.Objective(owner, stop, id, index, card)
	local model, rows, where, goal, color = Hunted(id, index)
	if not model then return false end
	local one = ns.Objective(id, index)
	local kind = ns.QuestKind(id, index)
	local entry = L.entries[id]
	local far = where and (where.here and "Here" or where.yards and (W.Yards(where.yards) .. (where.way and (" " .. where.way) or ""))) or nil
	local key = { { text = (ns.KIND[kind] or ns.KIND.go).word, color = color } }
	if entry then
		key[2] = { text = "  \194\183  ", color = C.dim }
		key[3] = { text = entry.title, color = C.dim }
	end
	local body = { { model = model } }
	if #rows > 0 then body[2] = { rows = rows } end
	local content = { card = true, about = "objective:" .. id .. ":" .. index, title = Counted(goal.text),
		seat = one and LetterSeat(one) or MarkSeat("goal", nil, nil, kind), light = color, kind = far,
		key = key, body = body }
	return Shy.Hover.Show(owner, content, { dock = card, key = "objective:" .. id .. ":" .. index, keep = true }) ~= nil
end
CardHover.ObjectiveStage = ObjectiveStage

-- The hover for one spawn dot on the map. `spawn` is from Ground.SpawnAt. `spawn.of` is "n" for a creature or "o" for
-- an object, and `spawn.whats` are the objectives it's for.
function CardHover.Spawn(spawn)
	local thing, first = spawn.thing, spawn.whats[1]
	if not (thing and first) then return nil end
	local one = first.quest and first.objective and ns.Objective(first.quest, first.objective)
	local light = spawn.shade or (one and one.shade) or ns.ToneColor(spawn.kind)
	local by, lists, item = {}, {}, nil
	for _, what in ipairs(spawn.whats) do
		local id = what.quest
		local name = id and ((L.entries[id] and L.entries[id].title) or D.Name("quests", id)) or ""
		local list = by[name]
		if not list then
			list = { title = name ~= "" and name or nil, rows = {} }
			by[name] = list
			lists[#lists + 1] = list
		end
		local goal = id and what.objective and L.Has(id) and L.Goals(id)[what.objective]
		local counted = goal and not goal.finished and goal.text and goal.text ~= ""
		if counted then
			local row = GoalRow(id, what.objective, goal)
			local own = ns.Objective(id, what.objective)
			if own then row.tint = own.shade end
			list.rows[#list.rows + 1] = row
			for _, token in ipairs(goal.tokens or {}) do
				if token.kind == "i" then item = item or token.id end
			end
		end
		local chance = what.how == "drops" and D.OneIn(what.chance)
		if chance then list.rows[#list.rows + 1] = { quiet = true, indent = counted and 1 or nil, text = (chance:gsub("^%l", string.upper)) } end
		if what.how == "auction" then list.rows[#list.rows + 1] = { quiet = true, indent = counted and 1 or nil, text = ns.Stock.Words(what.item) } end
	end
	local words = spawn.of == "n" and Summoned(thing.id)
	if words then
		local rows = lists[#lists].rows
		rows[#rows + 1] = { glyph = "note", tint = C.alert, color = C.alert, text = words }
	end
	-- Creatures you don't need that share its spawn (I.Rivals in Index.lua).
	local rivals = spawn.of == "n" and ns.Index and ns.Index.Rivals and ns.Index.Rivals(thing.id)
	if rivals then
		local rows = lists[#lists].rows
		rows[#rows + 1] = { glyph = "kill", tint = light, quiet = true, text = "Shares its spots with " .. ns.Index.Kinds(rivals) }
	end
	local key = {}
	local function Add(text, color)
		if not text or text == "" then return end
		if #key > 0 then key[#key + 1] = { text = DOT, color = C.dim } end
		key[#key + 1] = { text = text, color = color }
	end
	-- Kind only gives enemies a level, but you may have to fight a neutral one.
	local fought = spawn.of == "n" and (first.how == "kill" or first.how == "drops")
	Add(fought and D.LevelText(thing) or Kind(thing) or (ns.KIND[spawn.kind] or ns.KIND.go).word, light)
	if #lists == 1 then
		Add(lists[1].title, C.dim)
		lists[1].title = nil
	end
	local far
	if spawn.north and spawn.continent == W.continent and W.Known() then
		local yards = W.Between(W.north, W.west, spawn.north, spawn.west)
		far = yards and (yards < 10 and "Here" or W.Yards(yards)) or nil
	end
	local icon = item and C_Item.GetItemIconByID(item) or nil
	local creature = spawn.of == "n" and thing.id or nil
	local body = {}
	-- Level 1 is underground.
	if spawn.north and spawn.continent and W.SpawnLevel and W.SpawnLevel(spawn.continent, spawn.north, spawn.west) == 1 then
		body[#body + 1] = { rows = { UnderRow() } }
	end
	for _, list in ipairs(lists) do
		if #list.rows > 0 then body[#body + 1] = list end
	end
	body[#body + 1] = { model = { creature = creature, display = creature and D.Look("n", creature) or nil,
		file = spawn.of == "o" and D.Look("o", thing.id) or nil, icon = icon, color = light,
		art = not icon and ns.EmblemArt(ns.ToneSign(spawn.kind)) or nil } }
	return { card = true, title = thing.name, light = light, kind = far, key = #key > 0 and key or nil, body = body,
		seat = one and LetterSeat(one) or MarkSeat("goal", nil, nil, spawn.kind) }, SLIM_WIDE
end

local shown                  -- the card row whose hover is open
local keeping                -- the kept hover's frame. Its `key` is the stop's Key

-- Colors the words you filtered the quest card by, in a hover's content. `words` is lower case, or nil. The quest text
-- scrolls to the first match: `block.at` is how far down it is, from 0 to 1.
local function Lit(content, words)
	local Light = ns.LightWords
	if not (words and content and Light) then return content end
	if content.title then content.title = (Light(content.title, words, true)) end
	for _, block in ipairs(content.body or {}) do
		for _, row in ipairs(block.rows or {}) do
			if row.text then row.text = (Light(row.text, words, true)) end
		end
		if block.story then
			local plain = UI.PlainText(block.story)
			local first = plain:lower():find(words, 1, true)
			if first then block.at = first / math.max(1, #plain) end
			block.story = (Light(block.story, words, true))
		end
	end
	return content
end

-- "Next", "2nd", "3rd", "11th", "21st".
local function Ordinal(i)
	if i == 1 then return "Next" end
	local tens, ones = i % 100, i % 10
	local suffix = (tens >= 11 and tens <= 13) and "th" or ones == 1 and "st" or ones == 2 and "nd" or ones == 3 and "rd" or "th"
	return i .. suffix
end

-- The buttons at the bottom of a pin's kept hover. They use the same words as the menu (ns.SAY), and a click closes the
-- hover. Rides have none. Neither do merged pins, because they split into one pin per stop when you zoom in.
local function RouteBlocks(stop)
	if stop.members then return {} end
	local plan, kind = ns.Plan, stop.kind
	local function Act(text, click, primary, tone)
		return { text = text, click = click, primary = primary or nil, tone = tone, close = true }
	end
	local SAY = ns.SAY
	local function Skip() R.Skip(stop) end
	-- ns.TakeHint is "Take me there" or the way back from it, or nil (Card.lua).
	local take = ns.TakeHint and ns.TakeHint(stop)
	local taking = take and Act(take, function() ns.TakeStop(stop) end, true)
	-- `entry` is set for a stop you added to your route, or a quest you picked (Plan.lua).
	local entry = stop.way or stop.picked
	if not entry and plan and (kind == "pickup" or kind == "turnin" or kind == "goal") then
		local action = R.PickOf(stop)
		local at = action and plan.Picked(action.id)
		entry = at and plan.List()[at]
	end
	local at = entry and plan and plan.IndexOf(entry)
	if at then
		local rows = { { glyph = "go", tint = C.hot, color = C.hot, text = ("%s on your route"):format(Ordinal(at)) } }
		local along = plan.Along(entry)
		if along then rows[#rows + 1] = { quiet = true, text = along } end
		-- Look the index up on click. The route may have changed since.
		local remove = Act(SAY.untake, function() plan.Remove(plan.IndexOf(entry)) end)
		if entry.quest then
			local quest = entry.quest
			return { { rows = rows }, { actions = { remove, Act(SAY.skipQuest, function() R.Skip({ actions = { { id = quest } } }) end) } } }
		end
		return { { rows = rows }, { actions = { remove } } }
	end
	if kind == "guide" then
		local view = stop.view
		local skip = Act(SAY.skip, function() G.Skip(view.step.index, view.guide) end)
		return { { actions = taking and { taking, skip } or { skip } } }
	end
	if kind == "errand" then return { { actions = taking and { taking, Act(SAY.later, Skip) } or { Act(SAY.later, Skip) } } } end
	if kind == "fly" then return {} end
	if not (kind == "pickup" or kind == "turnin" or kind == "goal") then return {} end
	if ns.StopMood(stop) == "aside" then
		return { { rows = { { glyph = "note", quiet = true, text = "You skipped this quest" } } },
			{ actions = { Act(SAY.unskip, function() R.Include(stop) end, true) } } }
	end
	local function Go() R.Go(stop) end
	if stop.chosen then return { { actions = { Act(SAY.untake, Go) } } } end
	local heading = R.Heading and R.Heading()
	if heading and Key(heading) == Key(stop) then
		return { { rows = { { glyph = "go", tint = C.hot, color = C.hot, text = SAY.heading } } },
			{ actions = { Act(SAY.skipQuest, Skip) } } }
	end
	return { { actions = { Act(SAY.take, Go, true), Act(SAY.skipQuest, Skip) } } }
end

-- The content for a pin's kept hover, with the details of quests you could take there (Offer.lua) and the buttons.
local function Full(stop)
	local whole = Whole(stop, true)
	if not whole then return nil end
	local card = Slim(whole, stop)
	local offer = ns.Offer and ns.Offer.Content(stop)
	if offer then
		local blocks = ns.Offer.Blocks(offer)
		if stop.kind == "guide" then
			for _, block in ipairs(blocks) do card.body[#card.body + 1] = block end
		else
			card.title, card.body = offer.title, blocks
			card.key = { { text = ns.Offer.Tally(offer), color = C.text } }
		end
	end
	for _, block in ipairs(RouteBlocks(stop)) do card.body[#card.body + 1] = block end
	return card
end

local letting = false        -- true while Pins.lua closes the hover. It handles the pin's glow itself.

-- Shy.Hover calls this when a hover is kept or let go.
local function OnKeep(frame, kept)
	keeping = kept and frame or nil
	-- Closing a pin's hover also turns off the pin's glow.
	if not kept and frame.pinned and not letting and ns.LetGo then ns.LetGo() end
	local content = kept and frame.content
	if not content then return end
	-- You can drag a kept hover away from the card, so it always gets the arrow.
	local whole = frame.about and (frame.pinned and Full(frame.about) or CardHover.Content(frame.about, true, nil, content.docked))
	if whole then Shy.Hover.Refill(frame, Lit(whole, frame.words)) end
end

-- Shows the hover for a card row. Returns false for a zone. Returns true without showing anything if there's nothing to
-- add to the row. Nothing else times this, so it reports to Shy.Clock itself.
function CardHover.Show(row, stop, card)
	if stop.sample then return false end
	local from = debugprofilestop()
	local content = CardHover.Content(stop, nil, nil, true, row)
	Shy.Clock("card: a row's hover, what it says gathered"):Lap(debugprofilestop() - from)
	if content == false then return true end
	if not content then return false end
	from = debugprofilestop()
	local words = card and card.filter
	Lit(content, words)
	shown = row
	row.hoverCard = card
	local frame = Shy.Hover.Show(row, content, { dock = card, key = Key(stop), onKeep = OnKeep, keep = true })
	if frame and not frame.kept then frame.about, frame.words, frame.pinned = stop, words, nil end
	Shy.Clock("card: a row's hover, put up"):Lap(debugprofilestop() - from)
	return true
end

-- Keeps a card row's hover open, or closes it. Returns false if it can't, so the card can use the click for something
-- else.
function CardHover.Pin(row, stop, card)
	if stop.sample then return false end
	local key = Key(stop)
	local up = Shy.Hover.Kept()
	if up and up.key == key then
		Shy.Hover.Close(up)
		-- The mouse is still on the row, so its normal hover comes back.
		CardHover.Show(row, stop, card)
		return true
	end
	if Shy.Hover.Owner() ~= row and not CardHover.Show(row, stop, card) then return false end
	return Shy.Hover.Keep(row)
end

function CardHover.Pinned(stop)
	local up = Shy.Hover.Kept()
	return up ~= nil and up.key == Key(stop)
end

-- Changes the options for Shy.Hover.Show so the hover goes beside the minimap, not over it.
function CardHover.Minimap(opts)
	opts.side, opts.outside, opts.gap = nil, Minimap, 10
end

-- Adds the quests a stop is about to the set `out`.
local function QuestsOf(stop, out)
	for _, action in ipairs(stop and stop.actions or {}) do
		if action.id then out[action.id] = true end
	end
	if stop and stop.way and stop.way.quest then out[stop.way.quest] = true end
	return out
end

-- Whether the kept hover is already about this pin's stop. Quests are compared too, because a stop's Key can change
-- when the route is rebuilt.
local function Kept(owner, stop)
	local up = Shy.Hover.Kept()
	if not (up and up.pinned) then return false end
	if up.owner == owner or up.key == Key(stop) then return true end
	local mine = QuestsOf(up.about, {})
	for id in pairs(QuestsOf(stop, {})) do
		if mine[id] then return true end
	end
	return false
end

-- Shows the hover for a pin on a map. `mini` is for a pin on the minimap. Returns false for a zone.
function CardHover.Beside(owner, stop, side, mini)
	if Kept(owner, stop) then return true end
	local content = CardHover.Content(stop, true, true)
	if not content then return false end
	-- The pin hides the picture of a town service it's on (Pins.lua), so say who's there.
	local at = owner.standsAt
	if at and content.body and at.name ~= content.title then
		content.body[#content.body + 1] = { rows = { { icon = at.picture, text = at.name, right = at.what, name = true } } }
	end
	local action = stop.objective and stop.kind == "goal" and not stop.members and stop.actions and stop.actions[1]
	local goal = action and L.Has(action.id) and L.Goals(action.id)[stop.objective]
	if goal and content.body then
		local one = ns.Objective(action.id, stop.objective)
		local color = one and one.shade or ns.ToneColor(ns.QuestKind(action.id, stop.objective))
		content.body[#content.body + 1] = { model = (ObjectiveStage(action.id, stop.objective, goal, color)) }
		if one then content.seat, content.light = LetterSeat(one), color end
	end
	local opts = { side = side, key = Key(stop), onKeep = OnKeep, width = SLIM_WIDE, keep = true, pin = true }
	if mini then CardHover.Minimap(opts) end
	local frame = Shy.Hover.Show(owner, content, opts)
	-- Hovers share one frame, so clear the filter words a card row left on it.
	if frame and not frame.kept then frame.about, frame.words, frame.pinned = stop, false, true end
	return true
end

-- Pins.lua calls this when you click a pin, to keep its hover or close it. Another pin's kept hover closes too. The
-- `letting` flag stops OnKeep from turning off the glow of the pin you just clicked.
function CardHover.KeepPin(pin, on)
	local up = Shy.Hover.Kept()
	letting = true
	if up and up.pinned and (not on or up.owner ~= pin) then Shy.Hover.Close(up) end
	if on and Shy.Hover.Owner() == pin then Shy.Hover.Keep(pin) end
	letting = false
end

-- Closes a pin's kept hover. ns.LetGo calls this when it turns off the pin's glow.
function CardHover.LetGoPin()
	local up = Shy.Hover.Kept()
	if not (up and up.pinned) then return end
	letting = true
	Shy.Hover.Close(up)
	letting = false
end

-- Refills a pin's kept hover, after an item loads or ShyGear changes its mind (Offer.lua).
function CardHover.Again()
	local frame = keeping
	if not (frame and frame.pinned and frame:IsShown() and frame.about) then return end
	local content = Full(frame.about)
	if content then Shy.Hover.Refill(frame, content) end
end

function CardHover.Hide(row)
	if shown == row then shown = nil end
	Shy.Hover.Hide(row)
end

-- Finds the same stop after a route rebuild, for a kept hover or the arrow (Arrow.lua). If no stop has its Key, it's
-- the best one for the same quest: same kind first, then same objective, then the nearest to where it was. Nil if
-- nothing on the route is about that quest.
local function Follow(was, key)
	for _, stop in ipairs(R.stops) do
		if Key(stop) == key then return stop end
	end
	if not was or was.kind == "guide" or was.kind == "errand" then return nil end   -- their Key doesn't change
	local quests = {}
	for _, action in ipairs(was.actions or {}) do quests[action.id] = true end
	local best, most, least
	for _, stop in ipairs(R.stops) do
		for _, action in ipairs(stop.actions or {}) do
			if quests[action.id] then
				local alike = (stop.kind == was.kind and 2 or 0) + (stop.objective == was.objective and 1 or 0)
				local far = stop.map == was.map and stop.x and was.x and ((stop.x - was.x) ^ 2 + (stop.y - was.y) ^ 2) or math.huge
				if not best or alike > most or (alike == most and far < least) then best, most, least = stop, alike, far end
				break
			end
		end
	end
	return best
end
CardHover.Follow = Follow

-- A rebuild makes new stop tables, so refill the open hovers. A kept one whose stop is gone stays as it was until you
-- close it.
ns.OnRoute(function(rebuilt)
	if not rebuilt then return end
	if keeping then
		local frame = keeping
		local now = Follow(frame.about, frame.key)
		local content = now and (frame.pinned and Full(now)
			or CardHover.Content(now, true, nil, frame.content and frame.content.docked))
		if content then
			frame.about, frame.key = now, Key(now)
			Shy.Hover.Refill(frame, content)
		end
	end
	if not shown then return end
	if Shy.Hover.Owner() ~= shown then
		shown = nil
	elseif shown.stop and shown:IsShown() then
		if not CardHover.Show(shown, shown.stop, shown.hoverCard) then CardHover.Hide(shown) end
	else
		Shy.Hover.Close()
		shown = nil
	end
end, true)
