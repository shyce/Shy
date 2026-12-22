-- The quest window: your guide and tracked quests as one route. ns.CreateCard builds it for both
-- the Shy.HUD box and the options preview.
--
-- A rail down the left is the route, in the order you walk it. The stop you head for leads, on a
-- dial. Later stops wear the numbers their pins have on the map (Pins.lua, ns.RoutePlaces). Under
-- each stop are the quests done there, with their counts. With a guide, the rail carries on through
-- its next places. After the rail come the errands that are not on the way (a trainer, a vendor, a
-- flight point), one line each under their signs. After them come the quests the guide has no step
-- for. Only tracked quests get a row (Tracker.lua keeps the watch list to where you are). The rest
-- of the log folds into one line per zone. Creatures ShyScanner watches for, whose item starts a quest,
-- stand over the errands ("WATCHING FOR", R.watched): always in sight, and no stop of the route.
--
-- With a guide the header has the step count, "37 / 212", and after a skip "Undo skip". The count is a switch
-- (ns.char.guideFull) that opens the whole guide: a progress bar and a scrolling step list from
-- GuideWindow.lua's ns.GuideList. This file lays the card out and asks it for heights.
-- With ShyXP the foot shows level progress (XP.lua) and the card stays up with no steps.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide, ns.Tips
local B, UI = Shy.Brand, Shy.UI
local C = UI.colors

local WIDTH, PAD = Shy.HUD.COLUMN, 10   -- (made as wide as the column: the map's panel over it)
local GUTTER, RAIL = 46, 23          -- where text starts, and the rail's middle
local STRIP = UI.HEAD.piece.line - 2 -- the card's own title strip (a console piece's, inside the rim); its line is under it
local DIAL, DIAL_ART = 36, 44        -- the lead's ring, and its art's size (ShyCore's dial)
local WAY = 18                       -- the arrowhead in it (ArrowLead, drawn for it)
local PIN, MARK = 24, 22             -- a numbered place, and a plain mark
local ASIDE = 22                     -- the mark beside a note and on the countdown's plate (an errand's sign, an escort's face)
-- What a place is for, over its pin (the pin's badge, as the maps' pins wear it: ns.TAG): its size, and how far down
-- of the pin's middle it reaches. DIAL_TAG: on the lead, how far right and down of the dial's middle.
local TAG, PIN_TAG_Y, DIAL_TAG = ns.TAG.size * PIN, ns.TAG.y * PIN, 13
local PIN_SEAT = 14                  -- a pin's middle under its row's top: its head comes up to the top of the title's letters
local MARK_SEAT = 10                -- a mark's middle under a title alone: level with the title's middle, so it stays inside the row
local BARE_ROW = 24                  -- a mark alone on a line (an errand in the tray): the line's height, the mark its middle (the hover lights the line evenly round it)
local HERE = 32                      -- the emblem that fills the dial on the ground where the lead is done (its picture's 64 texel cell)
local LEAD_HEAD = 33                 -- the lead's title and caption; GuideButtons.lua's strip docks under them
local ROW_HEAD = 16                  -- a later stop's title
local LINE = 13                      -- a line with a count
local LETTER = 14                    -- an objective's letter disc (Letters, drawn for it)
local UNIT, UNIT_UNDER = 27, 13      -- an objective's unit on the lead (two lines), and where its second line stands
local UNIT_AIR = 4                   -- over the first of them
local BAR, BAR_TALL = 34, 3          -- a count's bar: its width, and how thick it is
local RIGHT = { size = UI.TYPE.note, worth = UI.TYPE.tiny }   -- what stands at a line's right: a count's size, and what a hand-in pays (quieter)
-- Row sizes: a notice or a stop with no lines (row); a zone's line, its name over what is in it (height), where its
-- second line stands (sub), and what an open zone keeps under its last quest (gap).
-- switch: Zone | Guide | Dungeon. filter: the least room the quest filter's box has beside it, past its words. runLines: the lines of any stop in Dungeon mode, the whole of it, nothing cut to
-- "and more" (kept here, not a local of its own: the card's maker is at the game's 60 upvalues).
local MINE = { from = 0.20, to = 0.03 }   -- the wash on a stop you put on your route: its color's share at the rail, and at the right
-- mark: the room a count's line leaves before its words for the raid mark of the creature whose chip lies over it.
-- taken: rows for steps you took, past the guide's own (MAX_GUIDE).
-- lead: the lines the lead's title and caption may take, and how much each line past the first adds.
local ZONE = { row = 22, height = 32, sub = 19, gap = 4, controls = 28, switch = 150, filter = 20, runLines = 24, mark = 18, taken = 6,
	lead = { lines = 2, title = 17, caption = 11 },
	opening = 4,    -- items a window you haven't sized shows; the rest scrolls
	restop = 4,     -- most stops changed in one build that are written again row by row (card:Restop)
	watch = { most = 4, row = 32 } }   -- creatures watched for: how many are listed, and the height of each one's two lines
-- What the look dresses a quest tracker in (UI.PieceDress: its header, lettering, inks and section bands), or nil.
ZONE.PART = "tracker"
function ZONE.Dress() return UI.Dressed(ZONE.PART) end
-- A string of the card's, lettered and inked as the dress says for its role: "head" the lead's name, "stop" a later
-- stop's, "quest" a quest's name over its lines, "section" a heading. None: as the rest of its words.
function ZONE.Letter(fs, role) return UI.DressLetter(fs, ZONE.PART, role) end
local PLATE, PLATE_AIR = 34, 5      -- the countdown's plate, and the room kept above and below it
local PLATE_IN = 7                   -- the plate's words from its right edge
local CLOCK_ROOM = 34                -- what the plate keeps for its clock at the least
local SIGN_ROOM = 34                 -- where a note's words begin after its mark: under the countdown's name
local LINE_MID = 7                   -- a 12-point line's middle under its top
local MAX_ROWS = 6                   -- the "Steps listed" setting's maximum
local MAX_ZONES = 3                  -- zone suggestions, on top of those
local MAX_GUIDE = 4                  -- live guide steps, on top of those too
local MAX_AHEAD = 3                  -- the guide's next places
local MAX_TRACKED = 8                -- tracked quests beyond the steps asked for
local MAX_ERRANDS = 4                -- errands off the way, a line each
local MAX_LINES = 8                  -- lines of the lead
local ROW_LINES = 5                  -- lines of a later stop
local MAX_FOLDS = 12                 -- zones folded to a line (your quests alone: every zone of your log)
local MAX_NOTICES = 2                -- quests waiting for a click (ns.QuestPopups)
local PAGER = UI.HEAD_TOOL.size      -- a header tool's height: the pager's row when it has no header
local DOT = "|TInterface\\AddOns\\ShyQuest\\Media\\Dot:0:0:0:0:64:64:0:64:0:64:%d:%d:%d|t "
local ARROW = "|TInterface\\AddOns\\ShyQuest\\Media\\Arrow:0:0:0:0:40:40:0:40:0:40:%d:%d:%d|t "   -- leads the aimed task

-- The dot inline, in a theme color.
local function Dot(color)
	return DOT:format(math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255))
end
local ARRIVED = 8                    -- yards: no arrow when this close

ns.cards = {}

-- The bullet in front of a guide line.
function ns.Bullet(line)
	if line.done then return Dot(C.good) end
	-- A task only the player can mark done.
	if line.manual then return Dot(C.alert) end
	if line.mark == "pickup" then return UI.Wrap(C.alert, "!") .. " " end
	if line.mark == "turnin" then return UI.Wrap(C.alert, "?") .. " " end
	if line.mark == "goal" then return Dot(ns.ToneColor(ns.LineTone(line))) end
	return ""
end

-- Sample steps for the options preview

local function Sample()
	local function Name(id, fallback)
		local quest = D.Quest(id)
		return quest and quest.name or fallback
	end
	local gryan = D.Npc(234)
	return {
		{ kind = "turnin", who = gryan and gryan.name or "Gryan Stoutmantle", yards = 84, sample = true, turn = 0.6,
			actions = {
				{ kind = "turnin", id = 12, title = Name(12, "The People's Militia"), level = 12 },
				{ kind = "pickup", id = 13, title = Name(13, "The People's Militia"), level = 14 },
			} },
		{ kind = "goal", yards = 310, sample = true, number = 2, lines = { "Gnoll Paw: 5/8" },
			actions = { { kind = "goal", id = 153, title = Name(153, "Red Leather Bandanas"), level = 12 } } },
		{ kind = "pickup", who = "Farmer Saldean", yards = 455, sample = true, number = 3,
			actions = { { kind = "pickup", id = 9, title = Name(9, "The Killing Fields"), level = 12 } } },
		{ kind = "goal", yards = 620, sample = true, number = 4, lines = { "Harvest Watcher slain: 3/20" },
			actions = { { kind = "goal", id = 9, title = Name(9, "The Killing Fields"), level = 12 } } },
		{ kind = "errand", title = "Train: 2 new spells", mark = "train", yards = 240, sample = true, lines = {}, actions = {} },
		{ kind = "zone", who = W.MapName(1433) or "Redridge Mountains", yards = 2140, sample = true, count = 9,
			lines = { "9 quests for you, levels 15-20" }, actions = {} },
	}
end

-- What a stop says

local function Describe(stop)
	if stop.sample then
		local lines = stop.lines
		if not lines then
			lines = {}
			for _, action in ipairs(stop.actions) do
				lines[#lines + 1] = (action.kind == "turnin" and "Turn in " or "Pick up ") .. action.title
			end
		end
		return stop.title or stop.who or stop.actions[1].title, lines
	end
	return R.Describe(stop)
end

local function OneLine(fs, width)
	fs:SetWidth(width)
	fs:SetWordWrap(false)
	fs:SetJustifyH("LEFT")
end

local function Count(stop)
	return stop.zone and #stop.zone.quests or stop.count
end

-- A quest's level in its difficulty color.
local function LevelText(level)
	if not level or level <= 0 then return "" end
	local color = GetQuestDifficultyColor(level)
	return ("|cff%02x%02x%02x%d|r"):format(math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
		math.floor(color.b * 255 + 0.5), level)
end
ns.LevelText = LevelText

-- The card's filter (the box at its top). `words` is what was typed, in lower case, read as Shy.Search reads it:
-- several words in any order, each found where a word begins; "a phrase"; -word for none of it; a|b for either.
ZONE.terms = { said = false, list = {} }
function ZONE.Terms(words)
	if ZONE.terms.said ~= words then
		ZONE.terms.said = words
		ZONE.terms.list = Shy.Search.Parse(words).terms
	end
	return ZONE.terms.list
end

-- A text as the filter reads it: plain, lower case, no apostrophes ("Sharptalon's" is "sharptalons").
function ZONE.Plain(text)
	return (UI.PlainText(text):lower():gsub("'", ""))
end

-- Where `alt` begins a word in `plain` from `from` on: its first and last letter. nil: nowhere.
function ZONE.At(plain, alt, from)
	local pos = from or 1
	while true do
		local a, b = plain:find(alt, pos, true)
		if not a then return nil end
		if a == 1 or not plain:sub(a - 1, a - 1):find("[%w\128-\255]") then return a, b end
		pos = a + 1
	end
end

-- What in a stop has the words, the likeliest to be seen first: its name, a quest's name, a line of its guide
-- step, an objective, then the quest log's own words for a quest (its objectives' summary, then its story). Every
-- word must be found somewhere in it, none of those left out.
-- { where = what it is called on the card ("quest text"), text = the words it was found in } or nil.
function ZONE.Find(stop, words)
	local texts = {}
	local function Add(where, text)
		if text and text ~= "" then texts[#texts + 1] = { where = where, text = text, plain = ZONE.Plain(text) } end
	end
	local title = Describe(stop)
	Add("name", title)
	for _, action in ipairs(stop.actions or {}) do Add("quest", action.title) end
	for _, line in ipairs(stop.view and stop.view.lines or {}) do Add("step", UI.PlainText(line.text)) end
	local ids = {}
	for _, action in ipairs(stop.actions or {}) do
		if action.id then ids[#ids + 1] = action.id end
	end
	for _, id in ipairs(ids) do
		for _, goal in ipairs(L.Has(id) and L.Goals(id) or {}) do Add("objective", goal.text) end
	end
	for _, id in ipairs(ids) do
		local said = L.Text(id)
		if said then
			Add("objectives", said.goal)
			Add("quest text", said.story)
		end
	end
	local hit, asked = nil, false
	for _, term in ipairs(ZONE.Terms(words)) do
		local inside = false
		for _, each in ipairs(texts) do
			for _, alt in ipairs(term.alts) do
				if ZONE.At(each.plain, alt) then
					inside = true
					break
				end
			end
			if inside then
				if not term.neg then hit = hit or each end
				break
			end
		end
		if term.neg == inside then return nil end
		if not term.neg then asked = true end
	end
	-- (Only words left out: everything without them.)
	if not asked then hit = texts[1] end
	return hit and { where = hit.where, text = hit.text } or nil
end

-- `text` with where the filter's words stand set in the accent: the first find of each word, or with `every` each
-- one; escape codes (colors, pictures, links) are stepped over, never cut. A word is lit where it begins a word, else
-- where it stands inside one. Returns the text, and whether any word was in it.
function ZONE.Light(text, words, every)
	if not text or text == "" then return text, false end
	local letters, at, i, n = {}, {}, 1, #text
	while i <= n do
		local c = text:sub(i, i)
		if c == "|" then
			local kind = text:sub(i + 1, i + 1)
			local close = (kind == "T" and "|t") or (kind == "A" and "|a") or (kind == "H" and "|h") or nil
			if kind == "c" then
				i = i + 10
			elseif close then
				local stop = text:find(close, i + 2, true)
				i = stop and stop + 2 or n + 1
			else
				i = i + 2           -- |r, |h, ||
			end
		elseif c == "'" then
			i = i + 1           -- (the filter reads none: ZONE.Plain)
		else
			letters[#letters + 1] = c
			at[#letters] = i
			i = i + 1
		end
	end
	local plain = table.concat(letters):lower()
	local spans = {}
	for _, term in ipairs(ZONE.Terms(words)) do
		for _, alt in ipairs(term.neg and {} or term.alts) do
			local from, to = ZONE.At(plain, alt)
			local inside = not from
			if inside then from, to = plain:find(alt, 1, true) end
			while from do
				spans[#spans + 1] = { from, to }
				if not every then break end
				if inside then from, to = plain:find(alt, to + 1, true) else from, to = ZONE.At(plain, alt, to + 1) end
			end
		end
	end
	if #spans == 0 then return text, false end
	table.sort(spans, function(a, b) return a[1] < b[1] end)
	local out, last, reach = {}, 1, 0
	for _, span in ipairs(spans) do
		if span[1] > reach then
			local a, b = at[span[1]], at[span[2]]
			out[#out + 1] = text:sub(last, a - 1)
			out[#out + 1] = Shy.Theme.Wrap(C.hot, text:sub(a, b))
			last, reach = b + 1, span[2]
		end
	end
	out[#out + 1] = text:sub(last)
	return table.concat(out), true
end
-- (For the hovers of a filtered card's rows: CardHover.lua.)
ns.LightWords = ZONE.Light

-- A few words round where the first of `words` stands in `text`, on one line: "...waits at the tram for his
-- brother..." with the words lit (ZONE.Light).
ZONE.before, ZONE.after = 14, 22
function ZONE.Snip(text, words)
	local flat = UI.PlainText(text):gsub("%s+", " ")
	local lower = flat:lower()
	local from, to
	for _, term in ipairs(ZONE.Terms(words)) do
		for _, alt in ipairs(term.neg and {} or term.alts) do
			local a, b = lower:find(alt, 1, true)
			if a and (not from or a < from) then from, to = a, b end
		end
	end
	if not from then return nil end
	local a, b = math.max(1, from - ZONE.before), math.min(#flat, to + ZONE.after)
	-- (On word breaks, where there is one near.)
	if a > 1 then a = (flat:find(" ", a, true) or a) + 1 end
	if a > from then a = from end
	if b < #flat then b = (flat:sub(1, b):match(".*() ") or b + 1) - 1 end
	if b < to then b = to end
	local snip = flat:sub(a, b)
	snip = (a > 1 and "..." or "") .. snip .. (b < #flat and "..." or "")
	return (ZONE.Light(snip, words))
end

-- A stop's title and lines as the filter shows them: its words lit where they are already on the card, or, where
-- what matched isn't (the quest's own text, a line past those shown), one line more over its lines: the glass, the
-- few words round the match, and where they were found at its right. `most`: lines the row shows.
ZONE.glass = "|T" .. Shy.MEDIA .. "GlyphLens:12:12:0:-1|t "
function ZONE.Shown(self, stop, title, lines, most)
	local words = self.filter
	if not words then return title, lines end
	local lit, seen = ZONE.Light(title, words)
	local out = {}
	for i, entry in ipairs(lines) do
		if entry.text and i <= (most or #lines) then
			local text, here = ZONE.Light(entry.text, words)
			if here then
				local copy = {}
				for key, value in pairs(entry) do copy[key] = value end
				copy.text = text
				entry = copy
				seen = true
			end
		end
		out[i] = entry
	end
	local hit = not seen and self.hits and self.hits[stop]
	local snip = hit and ZONE.Snip(hit.text, words)
	if snip then
		table.insert(out, 1, { text = ZONE.glass .. snip, color = C.dim, right = hit.where, rightColor = C.hot, found = true })
	end
	return lit, out
end

-- A zone's second line: how many quests, and at what levels.
function ZONE.Sub(zone)
	local text = zone.quests .. (zone.quests == 1 and " quest" or " quests")
	if zone.low then
		text = text .. "  \194\183  " .. (zone.low == zone.high and "level " .. LevelText(zone.low)
			or "levels " .. LevelText(zone.low) .. "-" .. LevelText(zone.high))
	end
	return text
end

-- A guide step's line that counts something, as the log has it now: a quest's objective (and its number), or
-- what is had and needed of an item to get. Nothing for a failed quest's line, or one that counts nothing.
function ZONE.Tally(line)
	if not line or (not line.done and line.failed) then return nil end
	if line.command == "complete" and line.id then
		local index = line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
		local goal = ((L.entries[line.id] or {}).goals or {})[index]
		if goal and goal.need > 0 then return goal, nil, nil, index end
	elseif line.command == "collect" then
		local have, need = UI.PlainText(line.text):match(":%s*(%d+)/(%d+)%s*$")
		have, need = tonumber(have), tonumber(need)
		if need and need > 0 then return nil, have, need end
	end
	return nil
end

-- What stands under a count on the lead for the guide's note folded into it (G.Folds, "Kill Blackrock Grunt /
-- Blackrock Outrunner for Battleworn Axe"): who it is got from, in words ("Kill Blackrock Grunt or Outrunner"),
-- unless each of them has a chip standing there (`room`: GuideButtons.lua's, for this task) or the stop's own
-- name says it (`title`, in small letters); then what the note said aside ("Trade good: can be bought").
-- A chip lying over the count's line (room.over) shows its mark alone: its name is said only where the count's
-- own words (`text`) don't say it ("Kill Shade of the Archmage" under "Arcane Mote").
function ZONE.Under(fold, title, room, text)
	if not fold then return nil end
	local who
	if not fold.same and fold.names:lower() ~= title then
		if room and room.over and not (text or ""):lower():find(next(room.names) or "\0", 1, true) then room = nil end
		local names, seen, chips = {}, {}, room ~= nil
		for name in (fold.names .. " / "):gmatch("(.-) / ") do
			if name ~= "" and not seen[name] then
				seen[name] = true
				names[#names + 1] = name
				if not (room and room.names[name:lower()]) then chips = false end
			end
		end
		if not chips and #names > 0 then who = fold.verb .. " " .. R.Either(names) end
	end
	local aside = fold.aside
	if who then return aside and (who .. " (" .. aside .. ")") or who end
	return aside and (aside:gsub("^%l", string.upper)) or nil
end

-- The lines a row has room for (`most`): all of them, or the first of them and one line for the rest. That line
-- names the counts it leaves out ("Also Oslow's Toolbox and Token of Thievery"; past two of them, or with
-- other lines left out too, "Also Oslow's Toolbox, Token of Thievery and 2 more"), and says every line of them
-- on its hover (the lead's). A quest's name is never left as the last line, over nothing.
function ZONE.Cut(lines, most)
	if #lines <= most then return lines end
	local keep = most - 1
	while keep > 0 and lines[keep].cap do keep = keep - 1 end
	local out, rows, names = {}, {}, {}
	for i = 1, keep do out[i] = lines[i] end
	for i = keep + 1, #lines do
		local entry = lines[i]
		if not entry.cap then
			local text = strtrim(UI.PlainText(entry.text or ""))
			if entry.need then names[#names + 1] = text end
			rows[#rows + 1] = { text = text, right = entry.need and (entry.have .. "/" .. entry.need) or nil }
		end
	end
	if #rows == 0 then return out end
	local named = math.min(#names, #rows > 3 and 2 or 3)
	local rest = #rows - named
	local text
	if named == 0 then
		text = ("and %d more"):format(rest)
	elseif rest > 0 then
		text = ("Also %s and %d more"):format(table.concat(names, ", ", 1, named), rest)
	elseif named > 1 then
		text = "Also " .. table.concat(names, ", ", 1, named - 1) .. " and " .. names[named]
	else
		text = "Also " .. names[1]
	end
	-- (spill: on the lead it takes a second line before it is cut short, though it has a hover.)
	out[#out + 1] = { text = text, color = C.dim, tip = { "Also in this step", nil, rows }, spill = true }
	return out
end

-- An objective's words without its "3/8", which the line shows at its right.
local function Counted(text)
	text = (text or ""):gsub("^%s*%d+/%d+%s+", ""):gsub("%s*:%s*%d+/%d+%s*$", "")
	return text
end

-- A quest's name over its counts.
local function Cap(title, level)
	-- (plain: as the quest log spells it, for a look that letters a quest's name so.)
	return { cap = true, text = title:upper() .. "  " .. LevelText(level), plain = title .. "  " .. LevelText(level) }
end

-- What an objective is got from, by the data, where the route has no camp for it (a finished one): the
-- creature for a kill, the first that drops or holds its item, the object for one to use.
local function SourceOf(goal)
	for _, token in ipairs(goal.tokens or {}) do
		local thing
		if token.kind == "c" or token.kind == "o" then
			thing = D.Thing(token.kind, token.id)
		elseif token.kind == "k" then
			thing = token.ids and token.ids[1] and D.Npc(token.ids[1])
		elseif token.kind == "i" then
			local item = D.Item(token.id)
			local source = item and item.sources[1]
			thing = source and D.Thing(source.kind, source.id)
		end
		if thing and thing.name and thing.name ~= "" then return thing.name end
	end
end

-- Whether the lead stands on an objective's ground: the one it leads with, or one of those it stands on too.
local function OnIt(stop, id, index)
	if not (stop and stop.among and stop.actions and stop.actions[1] and stop.actions[1].id == id) then return false end
	if stop.objective == index then return true end
	for _, each in ipairs(stop.also or {}) do
		if each.objective == index then return true end
	end
	return false
end

-- The objectives of a quest of several (ns.Objectives: each has a letter and a shade), each one unit. On
-- the lead (`whole`): the letter, the thing and its count, and under it, quiet, what it is got from and
-- where ("Here", or how far and which way to its best camp); those here first, then the nearest; finished
-- ones sink and go quiet. On a later row, a line each with the letter before it, in the quest's order.
local function Objectives(out, id, all, whole, stop)
	local where = whole and R.Objectives and R.Objectives(id) or {}
	local list = {}
	for index, goal in ipairs((L.entries[id] or {}).goals or {}) do
		local one = all[index]
		if one and goal.text and goal.text ~= "" then
			local counted = goal.need > 0
			local at = where[index] or {}
			-- (Here is where what it is named from is: R.Objectives. Only where that isn't known, the lead's grounds.)
			local here = not goal.finished and (at.here or (at.source == nil and OnIt(stop, id, index)))
			local entry = { text = Counted(goal.text), have = counted and goal.have or nil, need = counted and goal.need or nil,
				done = goal.finished, color = goal.finished and C.dim or C.text, letter = one, unit = whole or nil,
				objective = { id = id, index = index } }
			if whole then
				-- (Bought at auction: so said, with what it goes for. Stock.lua.)
				local source = at.source and at.source.how == "auction" and ns.Stock.Words(at.source.item)
					or at.source and at.source.name ~= "" and at.source.name or SourceOf(L.Goals(id)[index] or goal)
				entry.sub = source
				if here then
					entry.where, entry.whereColor = "Here", { one.shade[1] + (1 - one.shade[1]) * 0.35,
						one.shade[2] + (1 - one.shade[2]) * 0.35, one.shade[3] + (1 - one.shade[3]) * 0.35 }
				elseif not goal.finished and at.yards then
					entry.where = W.Yards(at.yards) .. (at.way and (" " .. at.way) or "")
				end
			end
			list[#list + 1] = { entry = entry, rank = goal.finished and 3 or here and 1 or 2, yards = here and 0 or at.yards or math.huge, index = index }
		end
	end
	if whole then
		table.sort(list, function(a, b)
			if a.rank ~= b.rank then return a.rank < b.rank end
			if a.yards ~= b.yards then return a.yards < b.yards end
			return a.index < b.index
		end)
	else
		table.sort(list, function(a, b)
			if (a.rank == 3) ~= (b.rank == 3) then return b.rank == 3 end
			return a.index < b.index
		end)
	end
	for _, each in ipairs(list) do out[#out + 1] = each.entry end
	if whole and list[1] and #out == #list then list[1].entry.first = true end
end

-- The objectives of a quest in the log as lines, done ones ticked.
local function Goals(out, id, whole, stop)
	local all = ns.Objectives and ns.Objectives(id)
	if all then return Objectives(out, id, all, whole, stop) end
	for index, goal in ipairs((L.entries[id] or {}).goals or {}) do
		if goal.text and goal.text ~= "" then
			local counted = goal.need > 0
			out[#out + 1] = { text = Counted(goal.text), have = counted and goal.have or nil, need = counted and goal.need or nil,
				done = goal.finished, color = goal.finished and C.dim or C.text, objective = { id = id, index = index } }
		end
	end
end

-- The quests the game has tracked, as a set.
local function Watching()
	local set = {}
	for index = 1, C_QuestLog.GetNumQuestWatches() do
		local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		if id then set[id] = true end
	end
	return set
end

-- What the card shows that the route's stops don't hold, as one text: the quests tracked (the game's and
-- by hand, ns.char.watch) and the quests waiting for a click. A route built the same again still has its
-- rows written anew when this changed: a tracked quest keeps a row, an offer is a line under the lead.
-- The quests watched for that the card lists (R.watched): on the on-screen card only, and with a filter those that
-- have its words.
function ZONE.watch.Of(card, all)
	local out = {}
	if not card.manage or (all[1] and all[1].sample) then return out end
	for _, stop in ipairs(R.watched) do
		if #out < ZONE.watch.most and (not card.filter or ZONE.Find(stop, card.filter)) then out[#out + 1] = stop end
	end
	return out
end

-- The heading over a later row, by the stop before it: its words, true for a plain rule, or nil for none.
function ZONE.Said(after, prior)
	local before = prior.kind
	-- Where the guide's own steps begin: a line, not their guide's name again.
	local guided = after.kind == "guide" and not after.here and (before ~= "guide" or prior.here) and not after.side
	return (after.kind == "zone" and before ~= "zone" and "WHERE NEXT")
		or (after.kind == "way" and before ~= "way" and before ~= "fly" and "YOUR ROUTE")
		or (after.aside and after.aside ~= prior.aside and (after.aside == "pinned" and "TRACKED BY YOU" or "NOT ON YOUR WAY"))
		or (guided and true)
		or (after.kind == "guide" and after.side and not after.here and (before ~= "guide" or prior.here or not prior.side)
			and "ALONG THE WAY")
end

-- The guide's main step among the card's stops (a side step or a nearby stop may lead), and the row the rail runs
-- to: the guide's last step shown, or without a guide the last stop that isn't a zone.
function ZONE.Rail(stops)
	local guide
	for _, each in ipairs(stops) do
		if each.kind == "guide" and not each.sample and not (guide and guide.taken)
			and (not guide or each.taken or (guide.side and not each.side)) then guide = each end
	end
	local last = 0
	for i, each in ipairs(stops) do
		if (guide and each.kind == "guide") or (not guide and each.kind ~= "zone") then last = i end
	end
	return guide, last
end

-- What the card shows that the route's own changes don't tell of: the quests tracked, and those watched for.
local function TrackedText()
	local parts = {}
	for _, stop in ipairs(R.watched) do
		parts[#parts + 1] = stop.watched.quest .. (stop.watched.seen and "+" or "-")
	end
	parts[#parts + 1] = "|"
	for index = 1, C_QuestLog.GetNumQuestWatches() do
		parts[#parts + 1] = C_QuestLog.GetQuestIDForQuestWatchIndex(index) or 0
	end
	parts[#parts + 1] = "|"
	for index = 1, GetNumAutoQuestPopUps() do
		local id, kind = GetAutoQuestPopUp(index)
		parts[#parts + 1] = tostring(id) .. tostring(kind)
	end
	parts[#parts + 1] = "|"
	local says = ns.char and ns.char.watch
	if says then
		local mine = {}
		for id, on in pairs(says) do mine[#mine + 1] = tostring(id) .. (on and "+" or "-") end
		table.sort(mine)
		for _, each in ipairs(mine) do parts[#parts + 1] = each end
	end
	return table.concat(parts, ",")
end

-- A stop for quests in the log, and whether one of them is tracked.
local function Logged(stop, watching)
	if stop.kind ~= "goal" and stop.kind ~= "turnin" then return false, false end
	local held, tracked = false, false
	for _, action in ipairs(stop.actions) do
		if action.kind ~= "pickup" and L.Has(action.id) then
			held = true
			if watching[action.id] then tracked = true end
		end
	end
	return held, tracked
end

-- A stop for a quest the player tracks by hand (Tracker.lua, ns.char.watch).
local function Pinned(stop)
	local says = ns.char and ns.char.watch
	for _, action in ipairs(says and stop.actions or {}) do
		if says[action.id] == true then return true end
	end
	return false
end

-- A micro map (a cave) counts as its parent zone.
local function Zone(map)
	local info = Shy.MapInfo(map)
	for _ = 1, 4 do
		if not info or info.mapType ~= Enum.UIMapType.Micro or (info.parentMapID or 0) == 0 then break end
		map = info.parentMapID
		info = Shy.MapInfo(map)
	end
	return map
end

-- Whether a quest's objectives are folded away on the card (QuestActions): its name stands alone.
function ns.Folded(id)
	return ns.char ~= nil and ns.char.folded ~= nil and ns.char.folded[id] == true
end

-- The zone you're in, as Fold keys it.
function ns.CardHere()
	local where = C_Map.GetBestMapForUnit("player")
	return where and Zone(where) or nil
end

-- Whether every quest of a stop is one zone mode leaves out (gray, not done: L.Ignored).
local function Grayed(stop)
	local any = false
	for _, action in ipairs(stop.actions) do
		if action.kind ~= "pickup" then
			if not L.Ignored(action.id) then return false end
			any = true
		end
	end
	return any
end

-- Where an untracked stop folds to: its zone's key and name, or the log's heading for it.
local function Fold(stop)
	if stop.map then
		local zone = Zone(stop.map)
		return zone, W.MapName(zone) or "Elsewhere"
	end
	local entry = stop.actions[1] and L.entries[stop.actions[1].id]
	local name = entry and entry.header or "Elsewhere"
	return name, name
end

-- A later row's lines, kept with its stop while nothing they read has moved: the stop's print (its version: what the
-- build wrote into it and the log's counts on its quests), where it is aimed, the map you're on, your level, Dungeon
-- mode, the settings and the folds. Lines that read more (a note said only near its spot, XP to go) are written
-- again each time (`loose`). `made`: rows whose lines were written, for finding faults.
ZONE.lines = { kept = setmetatable({}, { __mode = "k" }), ahead = {}, aheadN = 0, AHEAD = 40, folds = 0, applies = 0,
	loose = false, made = 0, NONE = {}, SEP = {} }
ns.OnApply(function() ZONE.lines.applies = ZONE.lines.applies + 1 end)
ns.CardLines = ZONE.lines
if Shy.Memory then
	Shy.Memory.Cache("card: a row's lines, kept", function()
		wipe(ZONE.lines.kept)
		wipe(ZONE.lines.ahead)
		ZONE.lines.aheadN = 0
		if ZONE.lines.lead then ZONE.lines.lead.lines, ZONE.lines.lead.stop = nil, nil end
	end, function() return ZONE.lines.aheadN end)
end

-- The lines under a stop's title. An entry: { text, color, right, rightColor, rightSize, cap, have, need, done,
-- url, task, asked, failed }. `task` is the line's number when a click can aim the route at it.
-- `whole`: the lead, which also says what only matters once you are on your way to it.
-- `here`: the lead's caption already says that this is the ground it is done on.
-- (bare: without the notes, ZONE.Notes.)
local function Lines(stop, whole, here, rooms, bare)
	local out, handIns = {}, {}
	local broken = false     -- a line is about a failed quest
	if stop.view then
		local capped
		-- A note restating the count under it ("Kill X for Y" over "Y: 0/1") is not a line of its own: the count
		-- says Y, and X is said once, under the count on the lead (ZONE.Under: in words, or by the chips that
		-- stand there, `rooms`) and on the row's hover. A count that isn't shown as one keeps its note.
		local folds, skip = G.Folds(stop.view.lines)
		for index, note in ipairs(stop.view.lines) do
			if skip[note] then
				local goal, _, need = ZONE.Tally(stop.view.lines[index + 1])
				if not (goal or need) then skip[note] = nil end
			end
		end
		-- (`said`: a further step of a place, written under its own name, Lines below.)
		local title = (stop.said or Describe(stop)):lower()
		-- (The row's title as it is shown: a quest's name without its verb. A line for that quest does not say the
		-- name again, ns.Long.Step.)
		local named = ns.Long.Name(stop.said or Describe(stop)):lower()
		-- (What the line counts is bought at auction: said under it, with what it goes for. Stock.lua.)
		local function Under(line, goal)
			if not whole then return nil end
			local buy = ns.Stock and ns.Stock.Under(goal, not goal and line.command == "collect" and line.id or nil)
			-- (What it goes for moves with the auction's prices and your gold: not kept, ZONE.lines.Lead.)
			if buy then ZONE.lines.loose = true end
			return buy or ZONE.Under(folds[line], title, rooms and rooms[G.TaskKey(stop.view, line.number)], line.text)
		end
		for _, line in ipairs(stop.view.lines) do
			-- (What a hand-in is worth stands at the line's right, in the column the counts and the distances
			-- keep: after the words it ran off the row with them.)
			local more, worth = "", nil
			if not line.done and line.command == "turnin" and line.id then
				worth = ns.XP.WorthRight(line.id)
				handIns[#handIns + 1] = line.id
			elseif not line.done and line.command == "xp" and line.can then
				more = ns.XP.ToGo(line.spec)
				ZONE.lines.loose = true
			end
			local task = line.at and line.can and not line.done and line.number or nil
			local asked = task and stop.aimed == task and ARROW:format(math.floor(C.hot[1] * 255), math.floor(C.hot[2] * 255), math.floor(C.hot[3] * 255)) or ""
			local failed = not line.done and line.failed or nil
			if failed then broken = true end
			-- A task that counts something: the quest's name once, then the count with its bar. An item to get
			-- counts as an objective does. (`number`: the task, for the chips that stand under it on the lead.)
			local goal, have, need, index = ZONE.Tally(line)
			if skip[line] then
				-- (Said by the count under it.)
			elseif goal then
				if capped ~= line.id then
					capped = line.id
					out[#out + 1] = Cap(L.entries[line.id].title, L.entries[line.id].level)
				end
				local done = line.done or goal.finished
				out[#out + 1] = { text = asked .. Counted(line.text), have = goal.have, need = goal.need, done = done,
					color = done and C.dim or C.text, task = task, asked = task ~= nil and stop.aimed == task,
					letter = ns.Objective and ns.Objective(line.id, index) or nil, objective = { id = line.id, index = index },
					number = line.number, sub = not done and Under(line, goal) or nil }
			elseif need and (whole or not line.done) then
				out[#out + 1] = { text = asked .. Counted(line.text), have = math.min(have, need), need = need, done = line.done,
					color = line.done and C.dim or C.text, task = task, asked = task ~= nil and stop.aimed == task,
					number = line.number, sub = not line.done and Under(line) or nil }
			elseif whole or not line.done then
				-- A note for the spot itself (its `near` yards): said only that near the step's place.
				local near = line.command == "" and tonumber(line.spec) or nil
				if near then ZONE.lines.loose = true end
				if not (near and not whole and stop.yards and stop.yards > near) then
					out[#out + 1] = { text = asked .. ns.Bullet(line) .. ns.Long.Step(line, named) .. more,
						color = (line.done or line.soft) and C.dim or line.url and C.hot or C.text,
						right = worth, rightColor = worth and C.alert or nil, rightSize = worth and RIGHT.worth or nil,
						url = line.url, task = task, asked = task ~= nil and stop.aimed == task, failed = failed }
				end
			end
		end
		-- A place with several steps (Pins.lua): in Dungeon mode every one, each under its own name; elsewhere the
		-- first one's lines alone (the rest come up as each is done there: a line counting them only took a row).
		if stop.views and #stop.views > 1 and R.Running() then
			for v = 2, #stop.views do
				local view = stop.views[v]
				out[#out + 1] = { cap = true, text = (view.who or ("Step " .. (view.number or v))):upper() }
				for _, entry in ipairs(Lines({ kind = stop.kind, view = view, actions = view.actions or {}, said = view.who or "" }, false)) do
					-- (Its tasks are another step's: no chip of the leading step stands under them.)
					entry.number = nil
					out[#out + 1] = entry
				end
			end
		end
		if not whole then return out end
		if broken then out[#out + 1] = { text = "Click the failed quest to abandon it", color = C.alert } end
		if stop.manual then out[#out + 1] = { text = "Click when done", color = C.dim } end
		if stop.here then out[#out + 1] = { text = "Do it while you're here", color = C.dim } end
		-- Notes from Route.lua's GuideStops. Sent for an item first: what, and where it is had.
		local needs, from = R.Needs(stop)
		if needs then
			out[#out + 1] = { text = needs, color = C.alert }
			if from then out[#out + 1] = { text = from, color = C.dim } end
		end
		if stop.among then
			if not here then out[#out + 1] = { text = R.Found(stop), color = C.good } end
		end
		if stop.high then
			out[#out + 1] = { text = ("Level %d quest: %d above you"):format(stop.high, stop.high - L.Level()), color = C.alert }
		end
		-- A catch-up on the way (Guide.lua, Catchup) says why it's offered. A step pulled forward for a
		-- later one says nothing: going in order is the guide's job.
		local why = ns.CATCH_WHY[stop.catch]
		if why and not broken then out[#out + 1] = { text = why, color = C.alert } end
	else
		local title, lines, where = Describe(stop)
		-- A quest of several objectives says what each is got from on its own row: no loose line for one of them.
		local several = #stop.actions == 1 and stop.kind == "goal" and not stop.sample and ns.Objectives ~= nil
			and ns.Objectives(stop.actions[1].id) ~= nil
		-- (An errand that lays its lead out itself: stop.rows() gives the entries, in place of its lines.)
		local own = whole and not stop.sample and stop.rows and stop.rows() or nil
		for _, entry in ipairs(own or {}) do out[#out + 1] = entry end
		for i, text in ipairs(own and {} or lines) do
			local action = stop.actions[i]
			local have, need = text:match(":%s*(%d+)/(%d+)%s*$")
			if several and i > 1 and not action and not text:find("^Needs ") then
				-- (Said on the objective's row.)
			elseif action and action.kind == "goal" and not stop.sample and L.entries[action.id] then
				-- A quest in the log: its name unless the stop already wears it, then every count (folded: its name alone).
				if #stop.actions > 1 or title ~= action.title then out[#out + 1] = Cap(action.title, action.level) end
				if not ns.Folded(action.id) then Goals(out, action.id, whole, stop) end
			elseif stop.sample and need then
				out[#out + 1] = { text = Counted(text), have = tonumber(have), need = tonumber(need), color = C.text }
			else
				local worth
				if action and action.kind == "turnin" and not stop.sample then
					worth = ns.XP.WorthRight(action.id)
					handIns[#handIns + 1] = action.id
				end
				local failed = action and action.failed and not stop.sample and action.id or nil
				if failed then broken = true end
				-- A zone's and an errand's lines say more than a later stop has room for.
				if whole or action or i == 1 then
					out[#out + 1] = { text = text, color = (whole or action) and C.text or C.dim, failed = failed,
						right = worth, rightColor = worth and C.alert or nil, rightSize = worth and RIGHT.worth or nil }
				end
			end
		end
		if broken and whole then out[#out + 1] = { text = "Click the failed quest to abandon it", color = C.alert } end
		-- A stop of your route taken in passing says what it is on the way to, or right by, in your color.
		if stop.along then out[#out + 1] = { text = stop.along, color = C.hot } end
		-- An errand too high for you there says so: it leads only because you took it.
		if whole and stop.risky and stop.kind == "errand" then
			out[#out + 1] = { text = ("Level %d mobs live there"):format(stop.risky), color = C.alert }
		end
		if where then out[#out + 1] = { text = where, color = C.dim } end
		if whole and stop.among and not here then out[#out + 1] = { text = R.Found(stop), color = C.good } end
	end
	if not whole then return out end
	-- (A hand-in's worth in levels reads your XP: ZONE.lines.Lead keys on it then.)
	ZONE.lines.readsXP = #handIns > 0 and handIns or false
	local level = ns.XP.LevelsTo(handIns)
	if level then out[#out + 1] = { text = "Dings " .. level, color = C.alert } end
	-- A quest to accept with a full quest log.
	if not stop.sample and L.Full() then
		local taking = false
		for _, action in ipairs(stop.actions) do
			if action.kind == "pickup" and not action.failed then taking = true end
		end
		for _, line in ipairs(stop.view and stop.view.lines or {}) do
			if line.command == "accept" and line.can and not line.done and not line.failed then taking = true end
		end
		if taking then out[#out + 1] = { text = ns.RoomText(), color = C.alert } end
	end
	if bare then return out end
	return ZONE.Notes(stop, out)
end

-- Lines registered by later files: ns.cardNotes[i](stop) returns text, color, and the mark to lead
-- it (an errand's sign, or an objective's kind); or a line whole, { text, color, sign, right,
-- rightColor, sub, tip }; or nil (Bags.lua). A line with a tip ({ title, text }) keeps to one line
-- and says the rest on its hover. The countdown's plate stands
-- between the stop's own lines and these (Fill). Each added to `out`, which is returned.
function ZONE.Notes(stop, out)
	for _, note in ipairs(not stop.sample and ns.cardNotes or ZONE.lines.NONE) do
		local text, color, sign = note(stop)
		local entry = type(text) == "table" and text or text and { text = text, color = color, sign = sign }
		if entry then
			entry.color, entry.note = entry.color or C.alert, true
			out[#out + 1] = entry
		end
	end
	return out
end

-- A later row's lines (Lines, not whole), kept with its stop (ZONE.lines). Read only: the filter and the cut copy.
-- The log's word on the quests a stop is about, as it stands now (a count is told before the route is built again,
-- ns.Recount): written over `into`, one value after another. Whether it differs from what `into` held.
function ZONE.lines.Mark(into, value)
	local n = into.n + 1
	into.n = n
	if into[n] ~= value then
		into[n] = value
		into.differs = true
	end
end
function ZONE.lines.Quest(into, id)
	local entry = id and L.entries[id]
	if not entry then return end
	local Mark = ZONE.lines.Mark
	Mark(into, id)
	Mark(into, entry.complete and "c" or entry.failed and "f" or "o")
	for _, goal in ipairs(entry.goals or ZONE.lines.NONE) do
		Mark(into, goal.have or false)
		Mark(into, goal.finished and true or false)
	end
end
function ZONE.lines.Counts(stop, into)
	into.n, into.differs = 0, false
	local none = ZONE.lines.NONE
	for _, action in ipairs(stop.actions or none) do ZONE.lines.Quest(into, action.id) end
	for _, line in ipairs(stop.view and stop.view.lines or none) do ZONE.lines.Quest(into, line.id) end
	for i = into.n + 1, #into do into[i] = nil end
	return into.differs
end
ZONE.lines.check = { n = 0 }
ZONE.lines.noteCheck = {}
function ZONE.lines.CountsChanged(stop, was)
	local cur = ZONE.lines.check
	ZONE.lines.Counts(stop, cur)
	if cur.n ~= was.n then return true end
	for i = 1, cur.n do
		if cur[i] ~= was[i] then return true end
	end
	return false
end
function ZONE.lines.NotesChanged(stop, k)
	local base = k.lines and #k.lines or 0
	local had = #k.out - base
	local fresh = wipe(ZONE.lines.noteCheck)
	ZONE.Notes(stop, fresh)
	if #fresh ~= had then return true end
	for i = 1, had do
		local a, b = fresh[i], k.out[base + i]
		if not b or a.text ~= b.text or a.right ~= b.right or a.sign ~= b.sign then return true end
	end
	return false
end

-- What a guide's step says on a row, as Lines reads it: written over `into` like the counts (ZONE.lines.Counts).
ZONE.lines.LINE = { "text", "done", "can", "failed", "number", "command", "id", "spec", "url", "soft", "objective", "of" }
function ZONE.lines.View(into, view)
	local Mark = ZONE.lines.Mark
	Mark(into, view.step or false)
	Mark(into, view.guide or false)
	Mark(into, view.who or false)
	Mark(into, view.number or false)
	Mark(into, view.led or false)
	for _, line in ipairs(view.lines) do
		for _, field in ipairs(ZONE.lines.LINE) do
			local value = line[field]
			if value == nil then value = false end
			Mark(into, value)
		end
		Mark(into, line.at ~= nil)
	end
	Mark(into, ZONE.lines.SEP)
end
function ZONE.lines.Says(stop, into)
	into.n, into.differs = 0, false
	local Mark = ZONE.lines.Mark
	Mark(into, stop.kind)
	Mark(into, stop.said or false)
	Mark(into, stop.led or false)
	Mark(into, stop.sample or false)
	ZONE.lines.View(into, stop.view)
	for v = 2, stop.views and #stop.views or 0 do ZONE.lines.View(into, stop.views[v]) end
	for i = into.n + 1, #into do into[i] = nil end
	return into.differs
end

-- (A guide's place ahead is made new with each route: kept by its step, its version counted by what it says, Says.)
function ZONE.lines.Ahead(stop)
	local kept, index = ZONE.lines, stop.view.step and stop.view.step.index
	if not index then return nil end
	local k = kept.ahead[index]
	if not k then
		if kept.aheadN >= kept.AHEAD then
			wipe(kept.ahead)
			kept.aheadN = 0
		end
		k = { print = {}, printed = 0, counts = { n = 0 } }
		kept.ahead[index], kept.aheadN = k, kept.aheadN + 1
	end
	if kept.Says(stop, k.print) then k.printed = k.printed + 1 end
	return k, k.printed
end
function ZONE.lines.Of(stop)
	local kept, k, version = ZONE.lines, ZONE.lines.kept[stop], stop.version
	if version == nil and not stop.sample and stop.view then k, version = kept.Ahead(stop) end
	local level, running = L.Level(), R.Running() and true or false
	-- (The counts it shows, read now: they move before its version does.)
	local counted = k and k.out and not kept.Counts(stop, k.counts)
	if counted and k.version == version and k.aimed == stop.aimed and k.map == W.map and k.continent == W.continent
		and k.far == (stop.yards ~= nil) and k.level == level and k.running == running and k.applies == kept.applies
		and k.folds == kept.folds then
		return k.out
	end
	kept.made, kept.loose = kept.made + 1, false
	local out = Lines(stop, false)
	if stop.sample or version == nil or kept.loose then
		if k then k.out = nil end
		return out
	end
	if not k then
		k = { counts = { n = 0 } }
		kept.kept[stop] = k
	end
	if not counted then kept.Counts(stop, k.counts) end
	k.version, k.aimed, k.map, k.continent, k.far = version, stop.aimed, W.map, W.continent, stop.yards ~= nil
	k.level, k.running, k.applies, k.folds, k.out = level, running, kept.applies, kept.folds, out
	return out
end

-- The lead's lines (Lines, whole), kept as a later row's are (Of) and by what the lead reads besides: whether you
-- stand on its ground, the room under its counts (`said`), whether the log is full, and your XP where a hand-in's
-- worth in levels is said. The notes are asked each time (ZONE.Notes): what they say is theirs to know.
-- (lead.made counts the lines made: a test's.)
ZONE.lines.lead = { counts = { n = 0 }, out = {}, made = 0 }
-- What the lead's hand-ins are worth now, together (their worth can change with no word: Lead keys on it).
function ZONE.lines.Worth(ids)
	if not ids then return false end
	local sum = 0
	for _, id in ipairs(ids) do sum = sum + (ns.XP.Worth(id) or 0) end
	return sum
end

function ZONE.lines.Lead(stop, here, rooms, said)
	local kept, k, version = ZONE.lines, ZONE.lines.lead, stop.version
	if version == nil and not stop.sample and stop.view then
		local _
		_, version = kept.Ahead(stop)
	end
	local level, running, full = L.Level(), R.Running() and true or false, L.Full() and true or false
	local counted = k.lines ~= nil and k.stop == stop and not kept.Counts(stop, k.counts)
	local xp = k.readsXP and UnitXP("player") or false
	if not (counted and k.version == version and k.aimed == stop.aimed and k.map == W.map and k.continent == W.continent
		and k.far == (stop.yards ~= nil) and k.level == level and k.running == running and k.applies == kept.applies
		and k.folds == kept.folds and k.here == here and k.said == said and k.full == full and k.xp == xp
		and k.worth == kept.Worth(k.readsXP)) then
		k.made, kept.loose, kept.readsXP = k.made + 1, false, false
		local lines = Lines(stop, true, here, rooms, true)
		if stop.sample or version == nil or kept.loose then
			k.lines, k.stop = nil, nil
			return ZONE.Notes(stop, lines)
		end
		k.stop = stop
		kept.Counts(stop, k.counts)
		k.version, k.aimed, k.map, k.continent, k.far = version, stop.aimed, W.map, W.continent, stop.yards ~= nil
		k.level, k.running, k.applies, k.folds, k.here, k.said, k.full = level, running, kept.applies, kept.folds, here, said, full
		k.readsXP = kept.readsXP
		k.xp, k.lines, k.worth = k.readsXP and UnitXP("player") or false, lines, kept.Worth(k.readsXP)
	end
	local out = wipe(k.out)
	for i, entry in ipairs(k.lines) do out[i] = entry end
	return ZONE.Notes(stop, out)
end

-- The level to show beside a stop's title: when the title is its one quest's name.
local function TitleLevel(stop, title)
	local only = #stop.actions == 1 and stop.actions[1]
	if only and only.title == title and not stop.who then return LevelText(only.level) end
	return ""
end

-- Rows

-- A row's i-th line, made when first needed: its words, what stands at its right, a bar and a tick.
local function Line(row, i)
	local line = row.lines[i]
	if line then return line end
	line = UI.Text(row, "", UI.TYPE.body, false, C.text)
	line:SetJustifyH("LEFT")
	line:SetSpacing(1)
	line.cap = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	line.cap:SetWordWrap(false)
	line.right = UI.Text(row, "", RIGHT.size, false, C.text)
	line.right:SetJustifyH("RIGHT")
	line.rightSize = RIGHT.size
	ZONE.Letter(line)
	ZONE.Letter(line.cap, "quest")
	ZONE.Letter(line.right)
	-- (In whole screen pixels, on the pixel grid: three units are seldom whole pixels, and a bar wherever
	-- its line fell came out a pixel thinner than the next, or not at all.)
	line.track = row:CreateTexture(nil, "ARTWORK")
	UI.BoxFit(line.track, BAR, BAR_TALL)
	UI.Paint(line.track, C.rowEdge, 1)
	line.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.BoxFit(line.fill, 1, BAR_TALL)
	UI.Paint(line.fill, Shy.Theme.Accent)
	line.check = row:CreateTexture(nil, "ARTWORK")
	line.check:SetSize(10, 10)
	UI.Mipped(line.check, ns.MEDIA .. "Check")
	UI.Tint(line.check, C.good)
	-- A note's second line: what its first is for, small, wrapping whole under it.
	line.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	line.sub:SetJustifyH("LEFT")
	line.sub:SetWordWrap(true)
	ZONE.Letter(line.sub)
	row.lines[i] = line
	return line
end

local function Blank(line)
	-- (false: blank already.)
	if line.said == false then return end
	line.said = false
	line:Hide()
	line.cap:Hide()
	line.right:Hide()
	line.track:Hide()
	line.fill:Hide()
	line.check:Hide()
	if line.sign then line.sign:Hide() end
	if line.tile then line.tile:Hide() end
	if line.letter then line.letter:Hide() end
	if line.under then
		line.under:Hide()
		line.where:Hide()
	end
	line.sub:Hide()
end

-- What stands at a line's right, in its size: a count's, or the smaller one a line asks for. Returns how far
-- under a count's top it hangs, so the two stand on one baseline.
local function RightSize(line, size)
	size = size or RIGHT.size
	if line.rightSize ~= size then
		line.rightSize = size
		-- (Given back first: a dress letters it again at its new size.)
		UI.DressWords(line.right, nil)
		line.right:SetFont((GameFontHighlight:GetFont()), size, "")
		ZONE.Letter(line.right)
	end
	return RIGHT.size - size
end

-- A count as a dressed tracker writes it, before the words: "3/15 Lost Book".
function ZONE.Counted(entry)
	return ("%s/%s %s"):format(tostring(entry.have), tostring(entry.need), entry.text)
end
-- The tick of a line done: ours in the good color, or the dress's own picture.
ZONE.WHITE = { 1, 1, 1 }
function ZONE.Check(t, D)
	local check = D and D.check or false
	if t.shyDressed == check then return end
	t.shyDressed = check
	if check then
		UI.DressArt(t, D, check.art)
		t:SetSize(check.size, check.size)
		UI.Tint(t, ZONE.WHITE)
	else
		UI.Mipped(t, ns.MEDIA .. "Check")
		t:SetTexCoord(0, 1, 0, 1)
		t:SetSize(10, 10)
		UI.Tint(t, C.good)
	end
end

-- A heading's words as a dressed tracker says a section's: "Errands".
function ZONE.Title(text)
	return (text:lower():gsub("(%a)(%a*)", function(first, rest) return first:upper() .. rest end))
end
-- A heading as the dress's section header: its band across `to` on the row's middle, `y` under its top, the
-- words in from its left. Returns the row's height, or nil with no dress: the heading's own make.
function ZONE.Section(heading, to, y, width)
	local D = ZONE.Dress()
	local sec = D and D.section
	local band = heading.band
	if not sec then
		if band then band:Hide() end
		return nil
	end
	if not band then
		band = heading:GetParent():CreateTexture(nil, "BACKGROUND")
		heading.band = band
	end
	UI.DressArt(band, D, sec.art)
	-- (Drawn for a tracker `wide` across: as much wider as this one is.)
	band:SetSize(sec.artW * width / sec.wide, sec.artH)
	band:ClearAllPoints()
	band:SetPoint("CENTER", to, "TOPLEFT", width / 2, -y - sec.tall / 2)
	band:Show()
	heading.rule:Hide()
	heading:ClearAllPoints()
	heading:SetPoint("LEFT", to, "TOPLEFT", sec.x, -y - sec.tall / 2)
	return sec.tall
end
-- A heading's row: the dress's section header, or `own`.
function ZONE.HeadingTall(own)
	local D = ZONE.Dress()
	return D and D.section and D.section.tall or own
end
-- A heading put away, its band with it.
function ZONE.HeadingAway(heading)
	heading:Hide()
	heading.rule:Hide()
	if heading.band then heading.band:Hide() end
end
-- A heading's words as they are said now.
function ZONE.HeadingSaid(words) return ZONE.Dress() and ZONE.Title(words) or words end
-- (For the list of the guide's steps, which lays headings of its own in the card's body.)
ns.CardHeading = { PART = ZONE.PART, Dress = ZONE.Dress, Said = ZONE.HeadingSaid, Section = ZONE.Section, Tall = ZONE.HeadingTall,
	Away = ZONE.HeadingAway, Letter = ZONE.Letter }

-- An objective of a quest of several, on the lead: one unit of two lines (Objectives). Its letter disc in
-- the rail's column, the thing and its count; under it, quiet, what it is got from and where that is.
local function WriteUnit(row, line, entry, y, width)
	-- (A little air between the caption and the first of them.)
	local air = entry.first and UNIT_AIR or 0
	y = y + air
	line.letter = line.letter or ns.CreateLetter(row, LETTER)
	line.letter:Set(entry.letter, entry.done)
	line.letter:ClearAllPoints()
	line.letter:SetPoint("CENTER", row, "TOPLEFT", RAIL, -y - LINE_MID)
	local taken = 0
	local D = ZONE.Dress()
	local counted = entry.need and D and D.line and D.line.counted
	if entry.need and not counted then
		RightSize(line)
		line.right:SetText(("%s%s"):format(UI.Wrap(entry.done and C.good or C.text, entry.have), UI.Wrap(C.dim, "/" .. entry.need)))
		line.right:ClearAllPoints()
		line.right:SetPoint("TOPRIGHT", -PAD, -y - 1)
		line.right:Show()
		taken = line.right:GetStringWidth() + 6
	end
	-- (Its words wrap, never cut: the quiet line under them moves down by `more`.)
	local more = ZONE.Fit(line, width - GUTTER - PAD - taken, counted and ZONE.Counted(entry) or entry.text)
	UI.Ink(line, entry.color or C.text)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", GUTTER, -y)
	line:Show()
	if not line.under then
		line.under = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		line.under:SetJustifyH("LEFT")
		line.under:SetWordWrap(false)
		line.where = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		line.where:SetJustifyH("RIGHT")
		line.where:SetWordWrap(false)
		ZONE.Letter(line.under)
		ZONE.Letter(line.where)
	end
	line.where:SetText(entry.where or "")
	UI.Ink(line.where, entry.whereColor or C.dim)
	line.where:ClearAllPoints()
	line.where:SetPoint("TOPRIGHT", -PAD, -y - UNIT_UNDER - more)
	line.where:SetShown(entry.where ~= nil)
	local far = entry.where and line.where:GetStringWidth() + 8 or 0
	line.under:SetText(entry.sub or "")
	UI.Ink(line.under, C.dim, entry.done and 0.6 or 1)
	line.under:SetWidth(width - GUTTER - PAD - far)
	line.under:ClearAllPoints()
	line.under:SetPoint("TOPLEFT", GUTTER, -y - UNIT_UNDER - more)
	line.under:SetShown(entry.sub ~= nil)
	return (entry.sub and UNIT or LINE + 3) + air + more
end

-- What a line is written with, field by field (written.now, then kept on the line as line.was): a line given the
-- same again is left as it stands. (A change of font or theme makes every line and node say something new: words
-- are measured, marks painted.)
local written = { epoch = 0, now = {}, N = 28 }
-- Long words are never cut in the quest window (ns.Long, ShyQuest.lua): a line, a quest's name over its lines
-- and a row's title wrap at a word break, and the row grows by ZONE.wrap for each line more. What is at the right
-- (a count, a distance, the XP) stays on the first line.
--   ZONE.wrap.line, .cap, .title   the height of one more line of each, in the type they are written in
--   ZONE.More(fs, step)            how much taller `fs` is than one line, by the lines its words take
ZONE.wrap = { line = 13, cap = 12, title = 13 }
function ZONE.More(fs, step)
	return (written.Lines(fs) - 1) * step
end
-- The lead's caption says why the row leads, as facts joined by a middle dot ("GUIDE  ·  16-18 LOCH MODAN"). Where
-- they do not fit `room` on one line, the line ends at a dot: the facts after it start the second line, and no
-- fact is broken to fill the first. A caption of one fact, or one that fits, is returned as it is.
-- The words are measured only when the text or the room changes: the answer is kept on the font string.
ZONE.DOT = "  \194\183  "
function ZONE.Caption(fs, text, room)
	if type(text) ~= "string" then return text end
	if fs.fitText == text and fs.fitRoom == room then return fs.fitted end
	fs.fitText, fs.fitRoom = text, room
	local fitted = text
	local wide = fs:GetUnboundedStringWidthForText(text)
	if not issecretvalue(wide) and wide > room then
		-- The last dot with every fact before it on the first line.
		local cut, from = nil, 1
		while true do
			local at = text:find(ZONE.DOT, from, true)
			if not at then break end
			local before = fs:GetUnboundedStringWidthForText(text:sub(1, at - 1))
			if issecretvalue(before) or before > room then break end
			cut, from = at, at + 1
		end
		if cut then fitted = text:sub(1, cut - 1) .. "\n" .. text:sub(cut + #ZONE.DOT) end
	end
	fs.fitted = fitted
	return fitted
end
-- A guide's name in the lead's caption, in capitals: its level band and the place this step is in (ns.Long.Guide).
-- Kept by guide and by the step's map, so the words are made once.
ZONE.guides = setmetatable({}, { __mode = "k" })
function ZONE.Guide(guide, map)
	local by = ZONE.guides[guide]
	if not by then
		by = {}
		ZONE.guides[guide] = by
	end
	local said = by[map or 0]
	if not said then
		said = ns.Long.Guide(guide.name, map and W.MapName(map) or nil):upper()
		by[map or 0] = said
	end
	return said
end
local function Print(entry, i, y, width, wrap)
	local letter, color, t = entry.letter, entry.whereColor, written.now
	t[1], t[2], t[3], t[4], t[5] = written.epoch, i > 1, y, width, wrap and true or false
	t[6], t[7], t[8], t[9] = entry.text, entry.color, entry.have, entry.need
	t[10], t[11], t[12] = entry.done and true or false, entry.cap and true or false, entry.unit and true or false
	t[13], t[14] = letter and letter.letter or false, letter and letter.shade or false
	t[15], t[16], t[17], t[18], t[19], t[20] = entry.sign, entry.icon, entry.right, entry.rightColor, entry.rightSize, entry.sub
	t[21], t[22], t[23] = entry.note and true or false, entry.tip and true or false, entry.where
	t[24], t[25], t[26] = color and color[1] or false, color and color[2] or false, color and color[3] or false
	t[27], t[28] = entry.first and true or false, entry.marked and true or false
	return t
end
-- Whether a line was last written with what written.now holds.
function written.Same(was)
	if not was then return false end
	local now = written.now
	for k = 1, written.N do
		if was[k] ~= now[k] then return false end
	end
	return true
end
function written.Keep(line)
	local was = line.was
	if not was then
		was = {}
		line.was = was
	end
	local now = written.now
	for k = 1, written.N do was[k] = now[k] end
end
function written.Over() written.epoch = written.epoch + 1 end
Shy:On("SHY_FONT", written.Over)
Shy:On("SHY_THEME", written.Over)
-- How many lines a wrapping font string's words take, one at least. Counted again only when its words, its width
-- or the font changed (the count is kept on the string).
function written.Lines(fs)
	local text, wide = fs:GetText(), fs:GetWidth()
	if fs.linesText ~= text or fs.linesWide ~= wide or fs.linesEpoch ~= written.epoch then
		fs.linesText, fs.linesWide, fs.linesEpoch = text, wide, written.epoch
		fs.linesCount = math.max(1, fs:GetNumLines())
	end
	return fs.linesCount
end
-- Writes a line's words in `room` and returns how much taller than one line they stand (ZONE.wrap.line a line more).
-- Words that fit are one line that can't wrap, sized to themselves. Words within a pixel of the room were counted as
-- one line and then drawn on two (measured in game: 126 wide, "1" counted, 2 drawn). A pixel over now runs into the
-- gap at its right instead.
function ZONE.Fit(line, room, text)
	line:SetText(text)
	if line:GetUnboundedStringWidth() <= room then
		line:SetWordWrap(false)
		line:SetWidth(0)
		return 0
	end
	line:SetWordWrap(true)
	line:SetMaxLines(0)
	line:SetWidth(room)
	-- (The words are set again under the new wrap and width, and counted afresh: counted before the game laid them
	-- out so, a wrapped line was read as one and the text under it drew over its second line.)
	line:SetText("")
	line:SetText(text)
	line.linesText = nil
	return ZONE.More(line, ZONE.wrap.line)
end

-- Writes `entry` as the row's i-th line, `y` under the row's top, in a row `width` wide. Returns
-- the height it takes. A line written with the same as last time is left as it stands.
local Writing
local function Write(row, i, entry, y, width, wrap)
	local line = Line(row, i)
	Print(entry, i, y, width, wrap)
	-- (Its words as the game lays them out must be as tall as when it was written: laid out late or otherwise than
	-- counted, a line is written again. Looked at once, on the first fill after it was written; once it stands as it
	-- was written it is trusted, so a fill with nothing changed measures nothing.)
	if line.said == true and written.Same(line.was) then
		if line.settled then return line.tall end
		if line:GetStringHeight() == line.paintH then
			line.settled = true
			return line.tall
		end
	end
	-- (Kept before it is written: Writing may write another line, which fills written.now again.)
	written.Keep(line)
	Blank(line)
	local tall = Writing(row, line, i, entry, y, width, wrap)
	line.said, line.tall = true, tall
	line.paintH, line.settled = line:GetStringHeight(), false
	return tall
end
function Writing(row, line, i, entry, y, width, wrap)
	if entry.cap then
		-- A little air above a quest's name, unless it opens the row's lines.
		local air = i > 1 and 3 or 0
		line.cap:SetWidth(width - GUTTER - PAD)
		line.cap:SetWordWrap(true)
		line.cap:SetMaxLines(0)
		-- (Dressed, a quest's name is spelled as the quest log spells it.)
		line.cap:SetText(entry.plain and ZONE.Dress() and entry.plain or entry.text)
		line.cap:ClearAllPoints()
		line.cap:SetPoint("TOPLEFT", GUTTER, -y - air - 1)
		line.cap:Show()
		-- Tests and the links read the line itself.
		line:SetText(entry.text)
		-- (Dressed, its row and a wrapped line's are the dress's: its lettering is larger.)
		local D = ZONE.Dress()
		local stop = D and D.stop
		return (stop and stop.cap or 13) + air + ZONE.More(line.cap, stop and stop.wrap or ZONE.wrap.cap)
	end
	if entry.unit then return WriteUnit(row, line, entry, y, width) end
	local x = GUTTER
	-- (Dressed as a tracker that writes a count before its words: no count at the right, no bar.)
	local D = ZONE.Dress()
	local counted = entry.need and D and D.line and D.line.counted
	if entry.letter then
		-- An objective of a quest of several, on a line of its own: its letter before it (done, grey).
		line.letter = line.letter or ns.CreateLetter(row, LETTER)
		line.letter:Set(entry.letter, entry.done)
		line.letter:ClearAllPoints()
		line.letter:SetPoint("CENTER", row, "TOPLEFT", GUTTER + LETTER / 2, -y - LINE_MID)
		x = x + LETTER + 4
	elseif entry.need and entry.done then
		ZONE.Check(line.check, D)
		line.check:ClearAllPoints()
		line.check:SetPoint("LEFT", row, "TOPLEFT", GUTTER, -y - LINE_MID)
		line.check:Show()
		x = x + 13
	elseif entry.sign then
		-- A note's mark, as the countdown's plate wears one and in its column: an errand's sign, or the
		-- kind of an objective (an escort's face). Its words hang beside it; it stands at their middle.
		line.sign = line.sign or ns.CreateMark(row, ASIDE)
		if ns.SignColor(entry.sign) then line.sign:Set(entry.sign) else line.sign:Set("goal", false, nil, entry.sign) end
		line.sign:ClearAllPoints()
		line.sign:SetPoint("CENTER", row, "TOPLEFT", GUTTER + PLATE / 2, -y - LINE_MID)
		line.sign:Show()
		x = x + SIGN_ROOM
	elseif entry.icon then
		-- A spell's or an item's picture, in the signs' column: a slot.
		if not line.tile then
			line.tile = CreateFrame("Frame", nil, row)
			line.tile:SetSize(ASIDE - 2, ASIDE - 2)
			line.tile.icon = line.tile:CreateTexture(nil, "ARTWORK")
			line.tile.icon:SetAllPoints()
			line.tile.slot = Shy.Slot.New(line.tile, { icon = line.tile.icon, size = ASIDE - 2, hover = false })
		end
		line.tile.icon:SetTexture(entry.icon)
		line.tile:ClearAllPoints()
		line.tile:SetPoint("CENTER", row, "TOPLEFT", GUTTER + PLATE / 2, -y - LINE_MID)
		line.tile:Show()
		x = x + SIGN_ROOM
	end
	if entry.marked then
		-- The raid mark of the one creature it is got from stands here: that creature's chip lies over the line
		-- (GuideButtons.lua), so a click on the count targets it.
		line.markX = x - GUTTER
		x = x + ZONE.mark
	end
	local taken = 0          -- what stands at the line's right
	local drop = 0           -- ... and how far under a count's top: smaller words hang lower, on the same baseline
	if counted then
		-- (The count is in the words.)
	elseif entry.need then
		RightSize(line)
		line.right:SetText(("%d%s"):format(entry.have, UI.Wrap(C.dim, "/" .. entry.need)))
		UI.Ink(line.right, entry.done and C.dim or C.text)
		taken = 30
		if not entry.done then
			line.track:ClearAllPoints()
			line.track:SetPoint("TOPRIGHT", -PAD - taken - 2, -y - 6)
			line.track:Show()
			local share = math.max(0, math.min(1, entry.have / entry.need))
			line.fill:SetShown(share > 0)
			UI.BoxFit(line.fill, math.max(1, BAR * share), BAR_TALL)
			line.fill:ClearAllPoints()
			line.fill:SetPoint("TOPLEFT", line.track, "TOPLEFT")
			taken = taken + BAR + 6
		end
	elseif entry.right then
		drop = RightSize(line, entry.rightSize)
		line.right:SetText(entry.right)
		UI.Ink(line.right, entry.rightColor or C.dim)
		taken = line.right:GetStringWidth() + 6
	end
	if taken > 0 then
		line.right:ClearAllPoints()
		line.right:SetPoint("TOPRIGHT", -PAD, -y - 1 - drop)
		line.right:Show()
	end
	-- Every line wraps: its words are never cut, on the lead or on a later row, with a count or without.
	-- `more` is the height of the lines past the first.
	local more = ZONE.Fit(line, width - x - PAD - taken, counted and ZONE.Counted(entry) or entry.text)
	UI.Ink(line, entry.color or C.text)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", x, -y)
	line:Show()
	if entry.need and wrap and entry.sub then
		-- A count on the lead, and under it, quiet, what its guide says of it (who it is got from: ZONE.Under).
		line.sub:SetWidth(width - x - PAD)
		line.sub:SetText(entry.sub)
		line.sub:ClearAllPoints()
		line.sub:SetPoint("TOPLEFT", x, -y - LINE - more)
		line.sub:Show()
		-- (Under the words as they stand drawn, whatever count they were given.)
		local drawn = math.max(LINE + more, math.ceil(line:GetStringHeight()) + 1)
		line.sub:ClearAllPoints()
		line.sub:SetPoint("TOPLEFT", x, -y - drawn)
		return drawn + math.floor(line.sub:GetStringHeight() + 0.5) + 2
	end
	if entry.need or not wrap then return LINE + more end
	local height = math.max(13 + more, line:GetStringHeight()) + 1
	if entry.sub then
		line.sub:SetWidth(width - x - PAD)
		line.sub:SetText(entry.sub)
		line.sub:ClearAllPoints()
		line.sub:SetPoint("TOPLEFT", x, -y - height + 1)
		line.sub:Show()
		height = height + line.sub:GetStringHeight() + 1
	end
	local beside = entry.sign and line.sign or entry.icon and line.tile
	if beside then
		-- The mark at the middle of its words (one line or two); where it is the taller, the words stand
		-- at its middle instead and the line is its height.
		local tall = math.max(height, ASIDE)
		local drop = math.floor((tall - height) / 2)
		if drop > 0 then
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", x, -y - drop)
			if entry.sub then
				line.sub:ClearAllPoints()
				line.sub:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -1)
			end
		end
		beside:ClearAllPoints()
		beside:SetPoint("CENTER", row, "TOPLEFT", GUTTER + PLATE / 2, -y - drop - (height - 2) / 2)
		height = tall
	end
	if entry.note then height = height + 2 end
	return height
end

-- Rows and objective lines are lit the family's one way (UI.RowLight): under the mouse, and held while what they
-- stand for is open in the Quests window beside the map (LogRows.lua, ns.QuestOpened): the quest, or the one
-- objective of it a click flew the map to. The map shut, nothing is held.
local function Opened()
	if ns.QuestOpened then return ns.QuestOpened() end
end

-- Whether the lead shows a line for that objective (then the line is held, not the row).
local function LinkFor(row, id, objective)
	for _, link in pairs(row.links or {}) do
		if link:IsShown() and link.objective and link.objective.id == id and link.objective.index == objective then return true end
	end
	return false
end

-- The quest a click on a stop's row opens beside the map (ns.OpenQuest), or nil: its first, in your log or one
-- still ahead of you (a pickup, a hand-in to come) that the data knows. An errand keeps its own click.
function ns.OpensQuest(stop)
	local action = stop and stop.kind ~= "errand" and stop.actions and stop.actions[1]
	local id = action and action.id
	return id and (L.Has(id) or D.Quest(id) ~= nil) and id or nil
end

local function RowLit(row)
	local stop, held = row.stop, false
	local id, objective = Opened()
	if id and stop and stop.kind ~= "errand" and stop.actions and stop.actions[1] and stop.actions[1].id == id then
		held = (objective == nil or stop.objective == nil or stop.objective == objective) and not (objective and LinkFor(row, id, objective))
	end
	row.light:Set(row.over, held)
end

local function LinkLit(link)
	local id, objective = Opened()
	local own = link.objective
	link.light:Set(link.over, own ~= nil and objective ~= nil and own.id == id and own.index == objective)
end
-- (Reached through ns: the card's maker is at its limit of upvalues.)
ns.CardLit = { Row = RowLit, Link = LinkLit }

-- A stop's frame: its node on the rail (a numbered pin or a plain mark), title, level and distance.
-- A row's title and the yards at its right: their sizes, and the title's top under the row's.
local ROW_WORDS = { lead = { top = 4, title = 14, yards = 13 }, step = { top = 3, title = 12, yards = 11 } }

-- The yards stand on the title's baseline. A line's baseline is its face's ascender share of its size down, so
-- this follows the theme's font; seated again as it changes.
local seated = setmetatable({}, { __mode = "k" })
local function SeatYards(row)
	if row.bare then return end   -- (an errand's line centres its words instead)
	local words = row.words
	local base = Shy.Theme.FontLine(words.title)
	-- (The lead's yards wear the title's face; a later stop's, the game's.)
	local own = words == ROW_WORDS.lead and Shy.Theme.FontLine(words.yards) or Shy.Theme.FontLine(words.yards, (row.yards:GetFont()))
	row.yards:SetPoint("TOPRIGHT", -PAD, -(words.top + base * words.title - own * words.yards))
end
Shy:On("SHY_FONT", function()
	for row in pairs(seated) do SeatYards(row) end
end)

-- The lead's node is the dial.
local function CreateRow(card, lead)
	local row = CreateFrame("Frame", nil, card)
	row.lines = {}
	row.node = lead and DIAL / 2 + 3 or PIN / 2      -- the node's middle under the row's top
	row.light = UI.RowLight(row)
	-- A stop you put on your route yourself: a wash of your color from the rail, fading out (Node.Show).
	row.mine = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.mine:SetAllPoints()
	row.mine:SetColorTexture(1, 1, 1, 1)
	row.mine:Hide()
	row.rail = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.rail:SetWidth(2)
	UI.Paint(row.rail, C.border, 1)
	row.pin = ns.CreateMark(row, PIN)
	row.pin:SetPoint("CENTER", row, "TOPLEFT", RAIL, -row.node)
	row.mark = ns.CreateMark(row, MARK)
	row.mark:SetPoint("CENTER", row, "TOPLEFT", RAIL, -row.node)
	-- What a numbered place is for: the pin's badge (mark:SetTag, Node.Show); on the lead, over the dial's lower
	-- right while the way is pointed.
	if lead then
		row.tag = ns.CreateBadge(row, TAG)
		row.tag:SetPoint("CENTER", row, "TOPLEFT", RAIL + DIAL_TAG, -row.node - DIAL_TAG)
		row.tag:SetFrameLevel(row.pin:GetFrameLevel() + 2)
		UI.Showing(row.tag, false)
	end
	local words = lead and ROW_WORDS.lead or ROW_WORDS.step
	row.words = words
	row.title = UI.Text(row, "", words.title, true)
	row.title:SetPoint("TOPLEFT", GUTTER, -words.top)
	row.yards = UI.Text(row, "", words.yards, lead, lead and C.hot or C.dim)
	ZONE.Letter(row.title, lead and "head" or "stop")
	ZONE.Letter(row.yards)
	row.SeatYards = SeatYards
	SeatYards(row)
	seated[row] = true
	return row
end

-- What a stop is for (Marks.lua). Its pin's badge is ns.StopBadge's, as the maps' pins wear it (Pins.lua: or the
-- town service it stands at).
local Sign = ns.StopSign

-- A stop's node on the rail: what it shows (Show) and how far under the row's top it stands (Seat).
local Node = {}

-- Where a stop's node shows: a pin with the place's number (or a zone's quest count), else its mark.
-- A numbered place also says what it is for: the pin's badge, as its pin on the maps wears it (row.tagged: the
-- badge's sign or subject). Every pin stands on the rail, its point on it.
function Node.Show(row, stop, place, bare)
	-- (A creature watched for wears the glass, as what a search found does.)
	local kind = stop.watched and "found" or ns.StopMark(stop)
	local number = kind == "zone" and Count(stop) or (place and place.number) or (stop.sample and stop.number)
	local sign, tone, subject
	if number and kind ~= "zone" then sign, tone, subject = ns.StopBadge(stop) end
	row.tagged = sign or subject
	-- (The same node as last time: left as it stands.)
	local lit = number and (kind == "zone" and stop.chosen or (place and place.lit)) or stop.chosen
	Node.Mine(row, stop)
	local said = ("%s|%s|%s|%s|%s|%s|%s|%d"):format(kind, tostring(number), tostring(sign) .. tostring(subject), tostring(tone), tostring(bare),
		tostring(lit), tostring(not number and ns.StopTone(stop)) .. tostring(ns.StopMood(stop)), written.epoch)
	if row.nodeSaid == said then return end
	row.nodeSaid = said
	row.pin:SetShown(number ~= nil)
	UI.Showing(row.mark, number == nil)
	if number then
		row.pin:Set(kind == "zone" and "zone" or "step", kind == "zone" and stop.chosen or (place and place.lit), number)
		row.pin:SetBadge(sign, tone, subject)
	else
		row.pin:SetBadge(nil)
		row.mark:Set(kind, stop.chosen, nil, ns.StopTone(stop))
		row.mark:SetMood(ns.StopMood(stop))
	end
end

-- A stop that changes where you were being led: one you put on your route yourself (a place of it, or a quest you
-- picked), or a ride on the way to one (stop.detour: Node.Detours). Its row alone is washed, in the route's own blue
-- as its banner is (Run.lua), from the rail and fading out to the right: the rows under it, which wait their turn,
-- stay as they were, so what changed and what didn't read apart at a glance.
-- So is a step of your guide you took as the next one (stop.taken), in the gold its banner wears. A stop with a
-- color of its own (a place someone shared, a stop another addon leads you to) and its rides wash in that color.
function Node.Mine(row, stop)
	local mine = stop ~= nil and ((stop.kind == "guide" and stop.taken == true and C.alert)
		or ((stop.picked ~= nil or stop.kind == "way" or stop.detour == true) and (stop.color or ns.MARK.gem))) or false
	if row.mineSaid == mine then return end
	row.mineSaid = mine
	row.mine:SetShown(mine ~= false)
	if mine then
		Shy.Gradient(row.mine, "HORIZONTAL", mine[1], mine[2], mine[3], MINE.from, mine[1], mine[2], mine[3], MINE.to)
	end
end

-- Marks the rides that are part of a detour: a flight or a crossing right before a stop of your route (or before
-- another such ride). Asked as the card's stops are chosen, before any row is laid.
function Node.Detours(stops)
	local ahead = false
	for i = #stops, 1, -1 do
		local stop = stops[i]
		if stop.kind == "fly" then
			stop.detour = ahead or nil
		else
			ahead = stop.kind == "way" or stop.picked ~= nil
		end
	end
end

-- How far under the row's top its node stands (row.seat): a pin's head comes up to the top of the
-- title's letters; a mark over lines sits between the title and them, and a mark under a title alone
-- is level with the title's middle, inside the row. alone "bare": an errand's in the tray, on its line's middle.
function Node.Seat(row, alone)
	local seat = row.pin:IsShown() and PIN_SEAT or alone == "bare" and BARE_ROW / 2 or alone and MARK_SEAT or row.node
	if row.seat == seat then return end
	row.seat = seat
	row.pin:ClearAllPoints()
	row.pin:SetPoint("CENTER", row, "TOPLEFT", RAIL, -seat)
	row.mark:ClearAllPoints()
	row.mark:SetPoint("CENTER", row, "TOPLEFT", RAIL, -seat)
end

-- The rail through a row: from `above` over its top (a heading it runs through) down to its foot,
-- or only to its node when the rail ends here. nil: the row is off the rail.
local function Rail(row, above, ends, height)
	local from = above and (row.dial and row.node or -above)
	local to = above and (ends and (row.seat or row.node) or height)
	local said = ("%s|%s"):format(tostring(from), tostring(to))
	if row.railSaid == said then return end
	row.railSaid = said
	row.rail:SetShown(above ~= nil)
	if not above then return end
	row.rail:SetShown(to > from)
	row.rail:ClearAllPoints()
	row.rail:SetPoint("TOPLEFT", RAIL - 1, -from)
	row.rail:SetHeight(math.max(1, to - from))
end

-- The card

ns.QUESTS_TIP = "Your quests and where to go for them."   -- the card's hover, and its tab's in the deck

-- The row that switches to the other tracker, in the header's menu of either one: the simple tracker (your quests
-- in a plain list), or the guided quest window (Zone, Guide, Dungeon) the way you had it. The row names the
-- tracker you switch to and says at its right end what that one shows.
function ns.SwapMenu(root)
	if T:QuestStyle() == "quests" and not T.db.card.shown then
		local entry = root:CreateButton("Use the guided window", function() ns.ToGuided() end)
		entry:SetDetail("zone, guide and dungeons")
		entry:SetIcon(UI.MenuGlyph("guide", C.dim))
	else
		local entry = root:CreateButton("Use the simple tracker", function() T:SetQuestStyle("quests") end)
		entry:SetDetail("just your quests")
		entry:SetIcon(UI.MenuGlyph("track", C.dim))
	end
end

function ns.CreateCard(parent, onResize)
	local width = WIDTH   -- current width; changed by card:Fit
	local card = CreateFrame("Frame", nil, parent)
	card:SetWidth(width)
	-- A console piece's panel with its own header (hud: following the core's background strength). ShyDock's deck
	-- has a header of its own, so there it is put away whole and the card's controls stand in the deck's (card:Dock).
	-- (Housed as the deck and the map's panel are, so it wears what they wear in every look: the game's rock in its own.
	-- With `cap` its title is the whole header: the strip inside the rim stays STRIP.)
	UI.Panel(card, { cap = true, title = STRIP + 2, facets = false, hud = true, is = ZONE.PART })
	-- (Everything under it wears the inks a look dresses a tracker in.)
	UI.DressPiece(card, ZONE.PART)
	card.opened = {}      -- zones unfolded (true) or folded (false), by Fold's key; your quests alone: the character's
	function card:Opened()
		if ns.Levelling() or not ns.char then return self.opened end
		ns.char.zonesOpen = ns.char.zonesOpen or {}
		return ns.char.zonesOpen
	end

	-- The title bar, a click across all of it: it folds the quests away, down to this bar, and opens them again, as
	-- every piece folds (UI.PieceHead: the title, the caret after it). The tools in the bar (the pager and its step
	-- count, the lens, the notes) stand over it and keep their own clicks; a drag is still a drag, and the
	-- right button still the menu (SetupCard manages it). In ShyDock's deck its header does the same, the same way.
	-- Only the on-screen card folds (Lay); docked, the bar is put away and the deck's header stands for it.
	card.titlebar = CreateFrame("Button", nil, card)
	card.titlebar:SetPoint("TOPLEFT", 2, -2)
	card.titlebar:SetPoint("TOPRIGHT", -2, -2)
	card.titlebar:SetHeight(STRIP)
	card.titlebar:SetFrameLevel(card:GetFrameLevel() + 1)
	card.fold = UI.PieceHead(card, { button = card.titlebar, title = "Quests", fold = false, named = true })
	card.name, card.caret = card.fold.title, card.fold.caret
	card.titlebar:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" or (card.wasDragged and card.wasDragged()) then return end
		ns.CollapseQuests(ns.char.questsShut ~= true)
	end)
	-- (On the gamepad, A on the title bar is its click: it folds the card or opens it.)
	UI.PadMouse(card.titlebar, function() return ns.char.questsShut == true and "Open" or "Fold" end)
	-- Why the lead leads ("ON YOUR WAY"), under its title.
	card.caption = UI.Text(card, "", UI.TYPE.tiny, false, C.dim)
	card.caption:SetWordWrap(true)
	card.caption:SetMaxLines(ZONE.lead.lines)

	-- The header's tools, the core's (UI.HeadTool) as every header's are: a plate under the mouse, sunk a unit while
	-- held, kept lit while on (the whole guide open, the finder open), dimmed and quiet when there is nothing to do.
	-- They act on a click only: a press may start a drag of the box (SetupCard), which card.wasDragged reports.
	local function StepButton(glyph, act, title, help, words)
		local button = UI.HeadTool(card, glyph, { words = words, scripts = {
			OnEnter = function(self)
				-- (No title: a tool whose words say it all has no hover.)
				local name = title
				if type(name) == "function" then name = name() end
				if name then UI.Tip(self, name, help(self.can), { side = "TOP" }) end
			end,
			OnLeave = function(self) UI.TipHide(self) end,
			OnMouseUp = function(self, mouse)
				if mouse == "LeftButton" and self.can and not (card.wasDragged and card.wasDragged()) then
					UI.TipHide(self, true)
					act()
				end
			end,
		} })
		button:SetFrameLevel(card:GetFrameLevel() + 4)   -- over the title bar's own click
		button:Hide()
		-- (Its name and click, for the header's menu while the header has no room for it: HeadMenu.)
		button.click, button.say = act, title
		return button
	end
	-- After a skip, wherever it was made: "Undo skip" in gold, until the next change by hand or until the step
	-- shown after it is passed (G.SkipShown). Its hover names what comes back, which the header has no room for.
	card.undo = StepButton(UI.MenuGlyph("back")[1], function() G.Unskip() end, "Undo skip", function()
		local skip = G.skipped
		if not skip then return "" end
		local said = ("Brings back step %d."):format((G.Number(skip.index, skip.guide)))
		local names = {}
		for _, id in ipairs(skip.dropped) do names[#names + 1] = D.Name("quests", id) or ("Quest " .. id) end
		if #names > 0 then
			said = said .. (" %s %s back to your route too."):format(table.concat(names, ", "), #names == 1 and "comes" or "come")
		end
		return said
	end, "title")
	card.undo:SetRest(C.alert)
	card.undo.text:SetText("Undo skip")

	-- The one way back from whatever leads you off your guide's order (ns.WayBack: your route, steps you took, a dungeon
	-- run or a quest chain): the count and the undo make way for it. A header tool as the count is, the back glyph
	-- and its words in gold. (No hover: the lead's caption says what leads.)
	local home = StepButton(Shy.Skin.GLYPH.pageBack, function()
		if card.home.act then card.home.act() end
	end, nil, nil, "title")
	home.text:SetText("Back to guide")
	home:SetRest(C.alert)
	home.inkSaid = C.alert
	card.home = home

	-- The step count is the whole guide's switch: a click lists every step of your guide with your progress, another
	-- only the steps ahead; its plate stays lit while every step is listed. The guide's glyph leads the count, so it
	-- reads as a button. Going back and skipping are done on a step itself, from its menu in that list or on the card.
	-- (Only the on-screen card has the list, so the preview's count is words alone: Head.)
	card.steps = StepButton(UI.MenuGlyph("guide")[1], function() ns.ToggleGuideWindow() end,
		function() return card.full and "The steps ahead" or "Every step" end,
		function()
			return card.full and "Back to the steps ahead of you." or "Every step of your guide, with your progress."
		end, true)
	card.count = card.steps.text
	function card.steps:Turn(full)
		full = full and true or false
		if self.full == full then return end
		self.full = full
		self:Lit(full)
	end
	card.steps:Turn(false)

	-- The lens before the pager opens the finder (Find.lua), lit while it is open.
	-- (The family's own lens, drawn for its size: crisp in any look, where the game's search icon blurs this small.)
	card.find = StepButton(Shy.Skin.GLYPH.lens, function()
		if ns.Find then ns.Find.Toggle() end
	end, "Find anywhere", function()
		return "Find any quest, creature, object or item, or the nearest innkeeper, trainer or vendor. The box under the header only filters your own quests."
	end)
	Shy:On("SHYQUEST_FINDER", function(open) card.find:Lit(open) end)

	-- The controls at the top of the open card: a switch between the ways the card works (live: the setting
	-- is swapped at once), and a box that filters your own quests as you type. (The lens in the header is the
	-- other search: anything in the game.) Only the on-screen card has them (Lay). The simple tracker is the
	-- card's menu's (ns.SwapMenu).
	card.controls = CreateFrame("Frame", nil, card)
	card.controls:SetHeight(ZONE.controls)
	-- Dungeon: a mode of its own (Run.lua), only the steps to get one dungeon's quests. Picked, it opens your dungeons
	-- (Run.Dungeons): add, put off or skip each, or run one; Zone or Guide picked during a run ends it. Lit, it still
	-- opens them, so you can run another. (Without Run.lua loaded it does nothing.)
	card.style = UI.Segmented(card.controls, { "Zone", "Guide", "Dungeon" },
		function()
			-- (A quest chain followed stands in for your guide: Guide stays lit, and picking it again ends the chain.)
			if ns.Run and ns.Run.Doing() then return ns.Chain and ns.Chain.Doing() and 2 or 3 end
			return ns.Following() and 2 or 1
		end,
		function(index)
			if index == 3 then
				if ns.Run then ns.Run.Dungeons() end
				card.style:Refresh()
				return
			end
			if index == 2 and ns.Run and ns.Run.Doing() then ns.Run.Stop(true) end
			T:SetQuestStyle(index == 2 and "guide" or "zone")
		end,
		{ width = ZONE.switch, height = 24, pages = true, again = function(index)
			-- (Dungeon opens your dungeons every time. Guide lit for a chain ends it.)
			return index == 3 or (index == 2 and ns.Run ~= nil and ns.Run.Doing() ~= nil)
		end, tips = {
			"The quests where you are, in the order you'll do them.",
			"Follow your leveling guide. Its steps come first, then nearby quests.",
			"Your dungeons: add, put off or skip each one, or run one now." } })
	card.style:SetPoint("LEFT", PAD, 0)
	card.search = UI.Input(card.controls, nil, function() return card.filter or "" end, function(text)
		text = text:gsub("^%s+", ""):gsub("%s+$", "")
		card.filter = text ~= "" and text:lower() or nil
		card:Refill()
	end, { width = 120, live = true, placeholder = function() return "Filter quests" end })
	card.search:SetPoint("RIGHT", card.controls, "RIGHT", -PAD, 0)
	card.none = UI.Text(card.controls, "No quest matches that.", UI.TYPE.note, false, C.dim)
	card.none:SetPoint("BOTTOMLEFT", PAD + 2, 4)
	card.none:Hide()
	card.controls:Hide()

	-- The guide's notes before the lens: shown only while something waits on you (quests in your log the guide has
	-- no use for: drop them?), an i in a ring and their count in gold. Following the guide as it goes (its skipped
	-- quests here, the earlier steps to catch up on the map) is no note: its hover mentions them alongside. A click
	-- opens the window that sorts them (Notice.lua). They once stood as a line of words at the foot of the steps.
	card.notes = StepButton(UI.MenuGlyph("info")[1], function() ns.OffGuide(true) end, "Guide notes", function()
		return (card.notes.tip or "") .. " Click to see them and choose what to do."
	end, "title")
	card.notes.count = card.notes.text
	-- Its color at rest: the alert's while something waits on you.
	function card.notes:Rest(color)
		if self.rest == color then return end
		self.rest = color
		self:SetRest(color)
	end
	card.notes:Rest(C.dim)
	-- The header's tools from its right, as Head lays them. Short of room they go by rank (UI.HeadTools): the count
	-- and the undo (or the way back) stay longest, then the lens, the undo's words, the notes, and last the notes'
	-- count. Without its words the undo is its arrow in gold, and its hover names it. What is left out is in the
	-- header's menu (HeadMenu).
	card.tools = { card.steps, card.undo, card.home, card.find, card.notes }
	card.find.rank, card.undo.wordsRank, card.notes.rank, card.notes.wordsRank = 2, 3, 4, 5
	card.undo.glyphName, card.steps.glyphName, home.glyphName = "back", "guide", "back"
	card.notes.glyphName = "info"
	home.say = function() return home.text:GetText() end
	card.notes.say = function() return ("Guide notes (%d)"):format(card.notes.held or 0) end

	-- In the whole guide the caption is the guide's name; this frame over it opens the guide list.
	local pick = CreateFrame("Frame", nil, card)
	pick:SetPoint("TOPLEFT", card.caption, "TOPLEFT", -3, 4)
	pick:SetPoint("BOTTOMRIGHT", card.caption, "BOTTOMRIGHT", 3, -4)
	pick:EnableMouse(true)
	pick:SetScript("OnEnter", function(self)
		UI.Ink(card.caption, C.hot)
		UI.Tip(self, G.current and G.current.name or "Your guide", "Pick another guide, or find your place in this one again.",
			{ side = "TOP", hints = { { "left", "Pick a guide" } } })
	end)
	pick:SetScript("OnLeave", function(self)
		UI.Ink(card.caption, C.dim)
		UI.TipHide(self)
	end)
	pick:SetScript("OnMouseUp", function(self, mouse)
		if mouse == "LeftButton" and ns.GuideList and not (card.wasDragged and card.wasDragged()) then ns.GuideList.Pick(self) end
	end)
	UI.PadMouse(pick, "Pick")
	pick:Hide()
	card.pick = pick

	-- The lead: the dial, with the way to go turning in it.
	local first = CreateRow(card, true)
	first.wash = first:CreateTexture(nil, "BACKGROUND", nil, -1)
	first.wash:SetAllPoints()
	UI.Paint(first.wash, C.fill, 0.2)
	local function SyncWash()
		if UI.ScaleChrome then
			local m = UI.ChromeScale(card.column or card, "bodyBg")
			UI.ScaleChrome(first.wash, m)
			if card.style then
				UI.ScaleChrome(card.style.shyBg, m)
				UI.ScaleChrome(card.style.groove, m)
			end
			if card.search then
				UI.ScaleChrome(card.search.shyBg, m)
				if card.search.box then UI.ScaleChrome(card.search.box.shyBg, m) end
			end
		end
	end
	function ns.CardBgAlpha()
		return UI.ChromeScale and UI.ChromeScale(card.column or card, "bodyBg") or 1
	end
	Shy:On("SHY_HUD_CHROME", SyncWash)
	card:HookScript("OnShow", SyncWash)
	SyncWash()
	first.dial = first:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(first.dial, Shy.MEDIA .. "Dial")
	first.dial:SetSize(DIAL_ART, DIAL_ART)
	first.dial:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	UI.Tint(first.dial, Shy.Theme.skin.metal)
	first.weave = Shy.Skin.Weave(first, 30, "ARTWORK", 0)
	first.weave:ClearAllPoints()
	first.weave:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	Shy.Skin.WeaveTint(first.weave, Shy.Theme.skin.metal)
	first.arrow = first:CreateTexture(nil, "OVERLAY")
	first.arrow:SetSize(WAY, WAY)
	first.arrow:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	UI.Mipped(first.arrow, ns.MEDIA .. "ArrowLead")
	UI.Concentric(first.dial, first.arrow)
	UI.Tint(first.arrow, C.hot)
	-- On the ground where the lead is done nothing points: the painted picture of what is found there stands in
	-- the dial's place.
	first.here = first:CreateTexture(nil, "OVERLAY")
	first.here:SetSize(HERE, HERE)
	first.here:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	UI.Concentric(first.here)
	UI.Showing(first.here, false)
	first.pin:Hide()
	-- Its caption and the guide's name over it scroll with it.
	card.caption:SetParent(first)
	pick:SetParent(first)
	-- A click on the dial brings the waypoint arrow to your step (Arrow.lua): on if it was off, back from a waypoint
	-- of yours if it pointed there. It never puts the arrow away: Settings does. While it follows the ring is lit.
	local way = CreateFrame("Frame", nil, first)
	way:SetSize(DIAL, DIAL)
	way:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	way:EnableMouse(true)
	way:SetScript("OnEnter", function(self)
		local would = ns.Arrow and ns.Arrow.StepWould()
		if not would then return end
		UI.Tip(self, "Waypoint arrow", would == "on" and "Points at your current step and moves on as you finish steps."
			or "It points at your waypoint now.",
			{ side = "LEFT", hints = { { "left", would == "on" and "Turn it on" or "Point at this step" } } })
	end)
	way:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	way:SetScript("OnMouseUp", function(self, mouse)
		if mouse == "LeftButton" and ns.Arrow and not (card.wasDragged and card.wasDragged()) and ns.Arrow.ToStep() then
			UI.TipHide(self)
		end
	end)
	UI.PadMouse(way, "Point")
	first.way = way
	-- The countdown (GuideTimers.lua and Escort.lua, if loaded): a plate of its own under the first
	-- step's lines and over its notes, whatever the step is, or alone when there is no step. It wears
	-- the color of what is counted, as its mark does: an escort's face; a guide's wait and a quest's own
	-- clock the gold of attention, with no mark. A flight or a crossing has none: the minimap draws its
	-- line, with the time left under where it lands. Who or where on the left, on a second line rather
	-- than cut (the plate grows for it); the time on the right, its "about" or "so far" small at the end
	-- of the bar of the share left.
	local timer = CreateFrame("Frame", nil, card)
	timer:SetSize(WIDTH - GUTTER - PAD, PLATE)
	timer.wash = timer:CreateTexture(nil, "BACKGROUND")
	timer.wash:SetAllPoints()
	timer.wash:SetColorTexture(1, 1, 1, 1)
	timer.mark = ns.CreateMark(timer, ASIDE)
	timer.mark:SetPoint("CENTER", timer, "LEFT", PLATE / 2, 0)
	timer.label = UI.Text(timer, "", UI.TYPE.body, false, C.text)
	timer.label:SetWordWrap(true)
	timer.label:SetMaxLines(2)
	timer.left = UI.Text(timer, "", UI.TYPE.label, true, C.alert)
	timer.words = UI.Text(timer, "", UI.TYPE.small, false, C.dim)
	timer.track = timer:CreateTexture(nil, "ARTWORK")
	timer.track:SetHeight(3)
	UI.Paint(timer.track, C.rowEdge, 1)
	timer.fill = timer:CreateTexture(nil, "ARTWORK", nil, 1)
	timer.fill:SetPoint("TOPLEFT", timer.track, "TOPLEFT")
	timer.fill:SetHeight(3)
	-- What is counted: its color and its mark (the mark's kind and objective, as for a stop).
	local LOOKS = {
		escort = { color = ns.ToneColor("escort"), mark = "goal", tone = "escort" },
		wait = { color = C.alert },
	}
	function timer:Look(kind)
		if kind == self.kind then return end
		self.kind = kind
		local look = LOOKS[kind]
		local r, g, b = look.color[1], look.color[2], look.color[3]
		Shy.Gradient(self.wash, "HORIZONTAL", r, g, b, 0.16, r, g, b, 0.03)
		UI.Paint(self.fill, look.color, 1)
		UI.Ink(self.left, look.color)
		self.mark:SetShown(look.mark ~= nil)
		if look.mark then self.mark:Set(look.mark, false, nil, look.tone) end
		local inset = look.mark and PLATE or PLATE_IN + 2
		self.inset = inset
		self.label:ClearAllPoints()
		self.label:SetPoint("TOPLEFT", inset, -6)
		self.track:ClearAllPoints()
		self.track:SetPoint("BOTTOMLEFT", inset, 7)
		self.said, self.face = nil, nil
		-- An escort's plate has something to say under the mouse (Escort.Quip), and a click shares the
		-- walk; the others neither.
		self:EnableMouse(kind == "escort")
		if kind == "escort" and not self.managed and card.manage then
			self.managed = true
			card.manage(self, function(root)
				if ns.Escort.Share then root:CreateButton("Share escort progress", ns.Escort.Share) end
			end)
			self:HookScript("OnMouseUp", function(plate, mouse)
				if mouse ~= "LeftButton" or plate.kind ~= "escort" or (card.wasDragged and card.wasDragged()) then return end
				if ns.Escort.Share then ns.Escort.Share() end
			end)
		end
	end
	-- The escort's face as the walk goes: weary, frazzled past its time, beaming at its end.
	function timer:Face(face)
		if face == self.face then return end
		self.face = face
		self.mark:SetEmblem(face)
		if self.hovered then self:Quip() end
	end
	function timer:Quip()
		UI.Tip(self, self.label:GetText(), ns.Escort.Quip(self.face),
			{ side = "LEFT", hints = card.manage and ns.Escort.Share and { { "left", "Share progress" } } or nil })
	end
	timer:SetScript("OnEnter", function(self)
		self.hovered = true
		self:Quip()
	end)
	timer:SetScript("OnLeave", function(self)
		self.hovered = false
		UI.TipHide(self)
	end)
	-- Lays out the time, the words that go with it at the bar's end under it ("about", "so far"), the
	-- label and the bar in the room they leave, and the plate's height round them. The clock's room is
	-- kept the same as it counts, so the label wraps only when it changes.
	function timer:Say(said)
		if said == self.said then return end
		self.said = said
		local before, clock, after = said:match("^(.-)%s*(%d+:%d%d)%s*(.*)$")
		if not clock then before, clock, after = "", said, "" end
		local words = before ~= "" and before or after
		self.left:SetText(clock)
		self.left:ClearAllPoints()
		self.left:SetPoint("TOPRIGHT", -PLATE_IN, -5)
		self.words:SetText(words)
		self.words:ClearAllPoints()
		self.words:SetPoint("RIGHT", self, "BOTTOMRIGHT", -PLATE_IN, 8.5)
		local room = self:GetWidth() - self.inset - PLATE_IN
		self.label:SetWidth(math.max(20, room - math.max(CLOCK_ROOM, self.left:GetStringWidth()) - 8))
		self.span = math.max(20, room - (words ~= "" and self.words:GetStringWidth() + 5 or 0))
		self.track:SetWidth(self.span)
		self:SetHeight(math.max(PLATE, math.floor(self.label:GetStringHeight() + 0.5) + 18))
	end
	function timer:Tick()
		local stop = first:IsShown() and first.stop or nil
		local label, left, share, said, face
		local kind = "wait"
		-- A guide's wait. (Never a flight or a crossing: the minimap counts those down.)
		if ns.GuideTimers then label, left, share, said = ns.GuideTimers.Running(stop ~= nil and stop.kind == "guide", false) end
		-- Or an escort being walked (Escort.lua, if loaded).
		if not label and ns.Escort and not (stop and stop.sample) then
			label, left, share, said, face = ns.Escort.Running()
			if label then kind = "escort" end
		end
		-- Otherwise the first step's quest timer (R.Clock).
		if not label and stop and not stop.sample and stop.actions then label, left, share = R.Clock(stop) end
		if not label then
			self:Hide()
			return false
		end
		self:Look(kind)
		if kind == "escort" then self:Face(face) end
		if label ~= self.label:GetText() then
			self.label:SetText(label)
			self.said = nil
		end
		self:Say(said or ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)))
		-- No bar when the duration is unknown (a flight being timed for the first time).
		self.fill:SetShown(share > 0)
		self.fill:SetWidth(math.max(1, self.span * share))
		return true
	end
	timer:Hide()
	first.timer = timer

	-- Clickable lines: a link (its address is offered for copying), a failed quest (abandon it), or a
	-- task with its own place (aim the route at it: R.Aim). A note with a tip only says it on hover.
	first.links = {}
	local function Link(i)
		local link = first.links[i]
		if not link then
			link = CreateFrame("Frame", nil, first)
			link:EnableMouse(true)
			-- (Its light is the lead's own regions, under the line's words.)
			link.light = UI.RowLight(link, { left = UI.ROW_INSET, right = 2 }, first)
			link:SetScript("OnEnter", function(self)
				self.over = true
				ns.CardLit.Link(self)
				-- An objective: what it is after, the creature turning over its facts (CardHover.Objective),
				-- and its own ground lit on the open map.
				if self.objective and not self.url and not self.failed and ns.CardHover and ns.CardHover.Objective then
					ns.CardHover.Objective(self, first.stop, self.objective.id, self.objective.index, card)
					if ns.LightObjective then ns.LightObjective(self.objective.id, self.objective.index) end
					return
				end
				if self.url then
					UI.Tip(self, "A link from your guide", "Copy the address and paste it into a browser.",
						{ side = "TOP", hints = { { "left", "Copy address" } } })
				elseif self.failed then
					-- A failed quest stays in the log until abandoned, and can't be accepted again before that.
					UI.Tip(self, "Quest failed", "Abandon it, then accept it again from the quest giver. The card points you there.",
						{ side = "TOP", hints = { { "left", "Abandon" } } })
				elseif self.asked then
					UI.Tip(self, "Heading here", "You picked this one to do first.",
						{ side = "TOP", hints = { { "left", "Let the guide choose" } } })
				elseif self.tip then
					-- (A line that stands for several, ZONE.Cut: each of them, as rows.)
					UI.Tip(self, self.tip[1], self.tip[2], { side = "TOP", sections = self.tip[3] and { { rows = self.tip[3] } } or nil })
				else
					UI.Tip(self, "This task", "Points the arrow and the map here.",
						{ side = "TOP", hints = { { "left", "Show the way" } } })
				end
			end)
			link:SetScript("OnLeave", function(self)
				self.over = false
				ns.CardLit.Link(self)
				UI.TipHide(self)
				if self.objective and ns.CardHover and ns.CardHover.Objective then
					ns.CardHover.Hide(self)
					if ns.LightObjective then ns.LightObjective(nil) end
				end
			end)
			link:SetScript("OnMouseUp", function(self, mouse)
				if mouse ~= "LeftButton" or (card.wasDragged and card.wasDragged()) then return end
				if self.objective and not self.url and not self.failed and not self.task then
					-- An objective of a quest in your log: the map opens with the quest's page beside it, flown to
					-- where that objective is done, lit.
					local id = self.objective.id
					if id and L.Has(id) and ns.OpenQuest then ns.OpenQuest(id, self.objective.index) end
					return
				end
				if self.url then
					UI.ShowCopyBox("A link from your guide", self.url)
				elseif self.failed then
					L.AbandonFailed(self.failed)
				elseif self.task and first.stop and first.stop.kind == "guide" then
					R.Aim(first.stop, self.task)
				end
			end)
			if card.manage then card.manage(link) end
			first.links[i] = link
		end
		return link
	end
	card.first = first

	-- Headings between kinds of rows ("YOUR GUIDE", "ERRANDS", "OTHER QUESTS", "WHERE NEXT"), one line
	-- each, with a hairline running on to the card's edge.
	-- Under the controls everything scrolls, as one body in the room the card's place leaves it: a dungeon run's
	-- banner, the lead, the steps after it, the places ahead, the errands, the zones and their quests. ShyXP's
	-- strip at the foot stands still. (Its shades fade into the card's own surface; its thumb wears the accent; the
	-- wheel is the card's only while there is something to scroll.) The guide's buttons (GuideButtons.lua) are
	-- secure, so no child of the card: they follow the body as it scrolls (card.scrolled). In a fight they can't,
	-- so while they are up then the body holds still (card.held).
	-- (Its range is the card's own to say, Body: the game tells its count a frame late, and a jump to a step far down
	-- the guide's list would be pulled back to the old foot.)
	card.body = UI.ScrollArea(card, WIDTH, 1, { smooth = true, shades = C.hud, quiet = true,
		range = function() return card.bodyRange or 0 end,
		held = function() return card.held ~= nil and card.held() end,
		onScroll = function(_, now)
			card:Pin(now)
			if ns.GuideList then ns.GuideList.Place() end
			if card.scrolled then card.scrolled() end
		end })
	card.body:Hide()
	local body = card.body.content

	card.headings = {}
	for i = 1, 5 do
		local heading = UI.Text(body, "", UI.TYPE.small, false, C.dim)
		heading:SetWordWrap(false)
		heading:SetJustifyH("LEFT")
		ZONE.Letter(heading, "section")
		heading.rule = body:CreateTexture(nil, "ARTWORK")
		heading.rule:SetHeight(1)
		UI.Paint(heading.rule, C.rowEdge, 0.8)
		heading:Hide()
		heading.rule:Hide()
		card.headings[i] = heading
	end

	-- The headings that stand still under the body (Lay): the creatures watched for, in the accent since they can turn
	-- up at any moment, and the errands.
	local function Standing(words, color)
		local head = UI.Text(card, words, UI.TYPE.small, false, color)
		head:SetWordWrap(false)
		head.words = words
		ZONE.Letter(head, "section")
		head.rule = card:CreateTexture(nil, "ARTWORK")
		head.rule:SetHeight(1)
		UI.Paint(head.rule, C.rowEdge, 0.8)
		head:Hide()
		head.rule:Hide()
		return head
	end
	card.watchHead = Standing("WATCHING FOR", C.hot)
	card.trayHead = Standing("ERRANDS", C.dim)

	-- The later stops
	card.rows = { first }
	for i = 2, MAX_ROWS + MAX_TRACKED + MAX_ZONES + MAX_GUIDE + MAX_AHEAD + MAX_ERRANDS + ZONE.taken + ZONE.watch.most do
		card.rows[i] = CreateRow(card, false)
	end

	-- A zone's line (its name over what is in it), as the real ones and the pinned copy of the one being read are
	-- both made: a band of its own under a hairline, so where a zone begins is plain at any length of list.
	-- A click opens its quests, or folds them.
	-- (The family's group head, UI.GroupHead: what unfolds it is the family's fold mark, a mark among the marks on
	-- the rail, pointing on while shut and down while open.)
	local function NewHead(parent)
		local head = UI.GroupHead(parent, { height = ZONE.height, rail = RAIL, gutter = GUTTER, right = PAD, foldSize = MARK,
			tip = function(self)
				-- (Your quests alone: the line is the zone's, nothing more to say than how to fold it.)
				if not ns.Levelling() then
					return self.name, nil, { side = "LEFT", hints = { { "left", self.open and "Fold" or "Show them" } } }
				end
				return self.name, self.aside and "Quests out of your way for now. You'll get them when you pass nearby."
					or self.open and "Quests you aren't tracking, by zone."
					or "Quests in your log for other zones. You'll see them again when you get there.",
					{ side = "LEFT", hints = { { "left", self.open and "Fold" or "Show them" } } }
			end,
			click = function(self, mouse)
				if mouse ~= "LeftButton" or not self.key or (card.wasDragged and card.wasDragged()) then return end
				local opened = card:Opened()
				opened[self.key] = not self.open
				card:Refill()
				-- Opened, it glides into view: its line and as much under it as there is room for.
				local fold = card.folds[self.index]
				if opened[self.key] and fold and fold.top then card.body:Reveal(fold.top, fold.bottom) end
			end })
		head.chip = head.fold
		return head
	end

	-- The zones stand at the body's foot. An open zone's quests are a group: a faint wash of the accent behind
	-- them and a rail of it down the left, from the zone's button to the last of them (the head's Hang).
	card.folds = {}
	for i = 1, MAX_FOLDS do
		local fold = NewHead(body)
		fold.index = i
		fold:Hide()
		card.folds[i] = fold
	end

	-- The zone being read: while its quests scroll under the body's top, its line stays there (a copy of it,
	-- the real one having gone up), so which zone a quest belongs to is never lost. It goes when the next line
	-- comes up under it. (Set by Pin, as the body scrolls and as it is laid out.)
	-- (In a frame of its own that clips inside the look's frame, as the body does: Rims.)
	card.pinClip = CreateFrame("Frame", nil, card)
	card.pinClip:SetClipsChildren(true)
	card.pinClip:SetFrameLevel(card.body:GetFrameLevel() + 11)
	card.pin = NewHead(card.pinClip)
	card.pin:SetFrameLevel(card.body:GetFrameLevel() + 12)
	card.pin:Hide()
	card.pin.glow:SetAlpha(1)
	-- How far in from each side the look's frame and its work reach (UI.LookInside); none docked, where the deck's
	-- frame is the one and the card stands clear of it.
	function card:Rims()
		if self.docked then return 0, 0 end
		local l, _, r = UI.LookInside(self.shyLook)
		return math.max(0, l), math.max(0, r)
	end
	function card:Pin(now)
		local pin, at = self.pin, nil
		now = now or self.body:At()
		for _, fold in ipairs(self.folds) do
			if fold:IsShown() and fold.open and fold.top and fold.bottom and fold.top < now - 0.5
				and now < fold.bottom - ZONE.height * 0.6 then
				at = fold
			end
		end
		if not at or not self.body:IsShown() then
			pin:Hide()
			pin.key = nil
			return
		end
		if pin.key ~= at.key or pin.said ~= at.said then
			pin.key, pin.said, pin.index = at.key, at.said, at.index
			pin.name, pin.open, pin.aside = at.name, true, at.aside
			pin.chip:Set("open")
			pin.text:SetText(at.text:GetText())
			pin.text:SetWidth(width - GUTTER - PAD)
			pin.sub:SetText(at.sub:GetText())
			pin.sub:SetWidth(width - GUTTER - PAD)
		end
		-- (Anchored to the card's top, where the body's is; clipped inside the look's frame as the body is.)
		local l, r = self:Rims()
		if pin.at ~= self.bodyTop or pin.wide ~= width or pin.l ~= l or pin.r ~= r then
			pin.at, pin.wide, pin.l, pin.r = self.bodyTop, width, l, r
			local clip, y = self.pinClip, -(self.bodyTop or 0)
			clip:ClearAllPoints()
			clip:SetPoint("TOPLEFT", self, "TOPLEFT", l, y)
			clip:SetPoint("TOPRIGHT", self, "TOPRIGHT", -r, y)
			clip:SetHeight(math.max(1, pin:GetHeight()))
			pin:ClearAllPoints()
			pin:SetPoint("TOPLEFT", clip, "TOPLEFT", -l, 0)
			pin:SetWidth(width)
		end
		pin:Show()
	end

	-- A quest waiting for a click: one an item offers, or one that can be completed where you stand.
	card.notices = {}
	for i = 1, MAX_NOTICES do
		local notice = CreateFrame("Frame", nil, body)
		notice:SetHeight(ZONE.row)
		notice.sign = ns.CreateMark(notice, MARK)
		notice.sign:SetPoint("CENTER", notice, "LEFT", RAIL, 0)
		notice.text = UI.Text(notice, "", UI.TYPE.body, false, C.alert)
		notice.text:SetPoint("LEFT", GUTTER, 0)
		notice.text:SetWordWrap(false)
		notice.glow = notice:CreateTexture(nil, "BACKGROUND")
		notice.glow:SetAllPoints()
		UI.Paint(notice.glow, C.alert, 0.1)
		notice:EnableMouse(true)
		notice:SetScript("OnEnter", function(self)
			UI.Tip(self, self.title, self.offer and "An item in your bags starts this quest." or "You can complete this quest here.",
				{ side = "LEFT", hints = { { "left", self.offer and "Read the quest" or "Complete it" } } })
		end)
		notice:SetScript("OnLeave", function(self) UI.TipHide(self) end)
		notice:SetScript("OnMouseUp", function(self, mouse)
			if mouse ~= "LeftButton" or not self.id or (card.wasDragged and card.wasDragged()) then return end
			ns.OpenQuestPopup(self.id, self.offer)
		end)
		notice:Hide()
		card.notices[i] = notice
	end

	-- Turn the arrow toward the first step (while dead that is the way back to the body, Death.lua).
	-- With no way to show,
	-- the stop's own mark stands in the dial: and standing on the ground where what it asks for is
	-- found (stop.among, Route.lua), the emblem of that fills the dial (first.here), since there is
	-- nowhere more to be led. The arrow points along the way the maps draw (W.Heading), as the waypoint
	-- arrow's hand does. elapsed: seconds since the last frame, for it to come round to a new bearing.
	-- Returns whether the arrow turned: come round, it needs no next frame.
	local function Point(elapsed)
		local stop = first.stop
		first.keep = first.keep or {}
		-- (Carried, there is nowhere to point from: the dial shows what the stop is for.)
		local turn = stop and stop.north and not ns.Carried() and W.Heading(stop.continent, stop.north, stop.west, first.keep, elapsed) or nil
		if stop and stop.sample then turn = stop.turn end
		local among = stop ~= nil and stop.among ~= nil
		-- (Every frame: each thing is told only what changed. The turn, past a hair of it.)
		local arrowOn = turn ~= nil and (stop.yards or ARRIVED) >= ARRIVED and not among
		local turned = false
		if arrowOn and (first.turned == nil or math.abs(first.turned - turn) > 0.002) then
			first.turned, turned = turn, true
			first.arrow:SetRotation(turn)
		end
		UI.Showing(first.arrow, arrowOn)
		-- The dial's ring is the arrow's alone: a mark or an emblem has its own plate, and stands bare.
		UI.Showing(first.dial, arrowOn)
		UI.Showing(first.weave, arrowOn)
		UI.Showing(first.here, among)
		UI.Showing(first.mark, not among and not arrowOn)
		-- While the way is pointed, what the stop is for stands over the dial's lower right.
		UI.Showing(first.tag, arrowOn and first.tagged ~= nil)
		return turned
	end

	-- Apply `width` (ShyDock may put the card in a column of another width).
	local function Widths()
		card:SetWidth(width)
		timer:SetWidth(width - GUTTER - PAD)
		timer.said = nil
	end

	-- How far under the card's top the guide's buttons stand, with the body scrolled as it is now; and the stretch
	-- of the card the body shows (its top under the card's, its height), which they are cut to (GuideButtons.lua).
	function card:DockHead()
		return (self.bodyTop or 0) + (self.dockAt or LEAD_HEAD) - self.body:At()
	end
	function card:View()
		if not self.body:IsShown() then return nil end
		return self.bodyTop or 0, self.body:GetHeight()
	end

	function card:Fit(w)
		if math.abs(w - width) < 0.5 then return end
		width = w
		Widths()
		if self.all then self:Fill(self.all) end
	end

	-- In ShyDock's deck the column draws the panel and its header holds the pager: `column` is that panel (the
	-- card's controls stand in its header through UI.OnHead, as they do in the card's own; nil: it stands alone).
	function card:Dock(on, column)
		self.docked, self.column = on, on and column or nil
		self.shyBg:SetShown(not on)
		self.shyEdge:SetShown(not on)
		for _, bracket in ipairs(self.shyBrackets) do bracket:SetShown(not on) end
		UI.PanelHead(self, not on)
		-- Docked, the deck is the housing: the card wears no look of its own; alone, the theme's again.
		if on then UI.SetLook(self, false) else UI.SetLook(self, nil) end
		self:Gild()
		if self.all then self:Fill(self.all) end
	end

	-- The card's color while it leads you somewhere off your guide's order (Head: self.tint): gold for a step you
	-- took. A wash over the whole card, so anyone can tell at a glance (a place you sent yourself to washes its
	-- own rows alone: Node.Mine),
	-- and the housing you see in it: the deck's column while the card is docked and on screen there (the deck shows
	-- one tab at a time), else the card's own. Off it goes elsewhere.
	function card:Gild()
		local housing = self.column or self
		if self.gilt and self.gilt ~= housing then UI.SetAccent(self.gilt, nil) end
		self.gilt = housing
		local tint = self:IsVisible() and self.tint or nil
		UI.SetAccent(housing, tint)
		UI.SetWash(self, tint)
	end
	card:HookScript("OnShow", function(self) self:Gild() end)
	card:HookScript("OnHide", function(self) self:Gild() end)

	-- The header: the step count and its undo, at the right of the card's own strip or of the deck's.
	-- Whether the card follows a leveling guide (guide mode), or just lists the quests (zone mode).
	local function Following()
		return ns.Following() and G.current ~= nil
	end

	-- The guide's notes (the header's button): only the strays in the log wait on you; the quests here the guide
	-- skips and the catch-up steps off the route (Guide.lua, Catchup; the map marks those) are said with them.
	local function Notes(self, guided)
		local here = guided and R.offGuide and R.skipped or 0
		local held = guided and #R.Strays() or 0
		local catch = guided and #R.offered or 0
		self.notes.held = held
		self.notes:Want(held > 0 and self.list ~= nil)
		if held == 0 then return end
		local tip = {}
		if here + held > 0 then tip[1] = "Following your guide." end
		if catch > 0 then
			tip[#tip + 1] = ("%d earlier step%s %s still worth doing, a bit off your route. %s marked on the map.")
				:format(catch, catch == 1 and "" or "s", catch == 1 and "is" or "are", catch == 1 and "It's" or "They're")
		end
		if here > 0 then
			tip[#tip + 1] = ("%d other quest%s in this zone %s not in your guide, so the card and map hide %s and won't accept %s for you.")
				:format(here, here == 1 and "" or "s", here == 1 and "is" or "are", here == 1 and "it" or "them", here == 1 and "it" or "them")
		end
		tip[#tip + 1] = ("%d quest%s in your log %s not in your guide. Drop %s?")
			:format(held, held == 1 and "" or "s", held == 1 and "is" or "are", held == 1 and "it" or "them")
		self.notes.tip = table.concat(tip, " ")
		self.notes.count:SetText(held > 9 and "9+" or held)
		self.notes:Rest(C.alert)
	end

	local function Head(self, guided, total, stop)
		local column = self.column
		-- Steps and the whole guide are for following one: in zone mode the header has neither. The step count is
		-- the whole guide's switch where there is a list to show (not the preview's, nor a dungeon run's).
		local mode = self.list ~= nil and Following() and not G.current.run
		-- A step you took out of your guide's order: the count and the undo make way for "Back to guide", and the card is
		-- in gold (Gild) until you're back on your route.
		local took = guided and self.guideStop.taken == true
		-- (Only the on-screen card has the way back: the preview's header is words alone.)
		local way, act, ink
		if self.list then way, act, ink = ns.WayBack() end
		local paged = guided and not way
		self.steps:Want(paged)
		self.steps:EnableMouse(mode)
		self.steps:Turn(mode and self.full)
		-- Counted among this character's steps. (With steps taken, "Back to guide" stands there instead.) Words are
		-- set only when they change.
		local counted = paged and ("%d / %d"):format(G.Number(self.guideStop.view.step.index, self.guideStop.view.guide)) or ""
		if (self.count:GetText() or "") ~= counted then self.count:SetText(counted) end
		-- (A step you took washes only its own row, in gold, with the banner over it, as a place of your route
		-- does in blue: Node.Mine, Run.Banner. The rest of the card is as it was: what changed and what didn't
		-- read apart. The whole card went gold for it.)
		self.took = took
		self.tint = nil
		self:Gild()
		-- (Only the on-screen card offers the undo, and passing the step shown after the skip ends it.)
		local skip = self.list and G.SkipShown(guided and self.guideStop.view.step.index or nil) or nil
		self.undo:Want(skip ~= nil and not way)
		local home = self.home
		home:Want(way ~= nil)
		home.act = act
		if way and home.text:GetText() ~= way then home.text:SetText(way) end
		ink = ink or C.alert
		if home.inkSaid ~= ink then
			home.inkSaid = ink
			home:SetRest(ink)
		end
		-- Only the on-screen card has the finder's lens, as with the chevron.
		self.find:Want(self.list ~= nil and ns.Find ~= nil)
		Notes(self, guided)
		-- In a row from the right of the header the card stands in (its own, or the deck's, as wide as the card): the
		-- count and the undo (or "Back to guide"), the lens, the notes. The title stays whole: what has no room is
		-- left out, and the header's menu offers it (HeadMenu).
		UI.HeadTools(column or self, self.tools, nil, width)
	end

	-- On the ground where the lead is done, its caption says so in place of why it leads, in what is
	-- found there's color: "LOOT HERE", and on grounds lying over one another "KILL AND LOOT HERE".
	-- nil where the caption is someone else's: what can't wait and an errand say it in their own
	-- words, and the whole guide's caption is its name.
	local function Here(self, stop)
		if not (stop and stop.among) or stop.urgent or stop.found or self.full then return nil end
		local words, seen = {}, {}
		for _, each in ipairs(stop.amongAll or { { kind = stop.among } }) do
			local kind = ns.KIND[each.kind]
			if kind and not seen[each.kind] then
				seen[each.kind] = true
				words[#words + 1] = kind.word:upper()
			end
		end
		if #words == 0 then return nil end
		local last = table.remove(words)
		return (#words > 0 and (table.concat(words, ", ") .. " AND ") or "") .. last .. " HERE", ns.ToneColor(stop.among)
	end

	-- The lead's caption: why it leads.
	local function Caption(self, stop)
		if stop and stop.urgent then
			-- What can't wait says so itself, whatever the card is showing.
			return stop.caption or "ON YOUR WAY"
		elseif self.full then
			return ns.Run and ns.Run.Caption(G.current) or G.current and G.current.name:upper() or "YOUR GUIDE"
		elseif stop and stop.kind == "guide" and stop.view.guide.run and ns.Run then
			return ns.Run.Caption(stop.view.guide, stop.view.step.index)
		elseif stop and stop.kind == "guide" and stop.taken then
			-- A step you took, in the gold the count and the back arrow wear (Head): where your guide waits.
			local place, of = R.GuidePlace()
			local back = place and place ~= stop.view.step.index and G.Number(place, of)
			return back and ("YOU TOOK THIS  \194\183  GUIDE ON STEP %d"):format(back) or "YOU TOOK THIS STEP", C.alert
		elseif stop and stop.kind == "guide" and stop.here then
			return "RIGHT HERE  \194\183  FROM YOUR GUIDE"
		elseif stop and stop.kind == "guide" then
			return (stop.catch == "leaving" and "BEFORE YOU LEAVE" or stop.catch and "CATCHING UP" or "GUIDE") .. ZONE.DOT .. ZONE.Guide(stop.view.guide, stop.map)
		elseif stop then
			return (stop.kind == "way" or stop.picked) and stop.caption or stop.kind == "errand" and (stop.caption or "ON YOUR WAY")
				or stop.chosen and "HEADING TO" or stop.kind == "zone" and "WHERE NEXT" or stop.kind == "fly" and (stop.heading or "FLY THERE")
				or stop.clock and "ON A TIMER" or stop.detour == "failed" and "FAILED QUEST"
				or stop.detour == "grind" and "BETTER THAN GRINDING" or stop.detour == "class" and "FOR YOUR CLASS"
				or stop.switched == "handin" and "HAND IN FIRST" or stop.switched == "turned" and "YOU TURNED THIS WAY"
				or stop.detour and "ON YOUR WAY" or "UP NEXT"
		end
		return ""
	end

	-- The stops that get a row, the zones the rest of the log folds into, and the errands off the way,
	-- which stand in a tray of their own (Lay).
	-- db.rows steps; guide steps and zones come on top, and so does every tracked quest.
	-- With a guide, a quest after its steps is not on the way (the route puts what is before them): the card
	-- leaves it to the quest log, no row and no line counting it, and it comes onto the road when the route has
	-- it there. Only one the player tracks by hand keeps a row (stop.aside "pinned").
	local function Choose(self, all)
		local db = T.db.card
		-- Your quests alone (no levelling help, no dungeon run): every quest under its zone, the zone you're in first
		-- and open until you fold it, the others folded until you open them.
		local plain = not ns.Levelling() and not (ns.Run and ns.Run.Doing())
		local opened = self:Opened()
		local here = ns.CardHere()
		local stops, folds, total, steps = {}, {}, 0, 0
		local tray, room = {}, MAX_ERRANDS
		local pinned, open = {}, {}
		local guided, zoned, tracked = 0, 0, 0
		local sample = all[1] ~= nil and all[1].sample
		local watching = not sample and self.manage and Watching() or nil
		local past = false       -- the guide's steps are behind: what follows is not on the road
		local words = self.filter       -- what the box asks for (lower case): only what has them, zones open
		self.hits = self.hits or {}
		wipe(self.hits)                 -- what in each stop has them (ZONE.Find), for ZONE.Shown
		for i, stop in ipairs(all) do
			local hit = words and ZONE.Find(stop, words)
			if words then self.hits[stop] = hit end
			if words and not hit then
				-- (Not what is asked for: left out, whatever it is.)
			elseif stop.kind == "zone" then
				if zoned < MAX_ZONES then
					zoned = zoned + 1
					stops[#stops + 1] = stop
				end
			elseif stop.kind == "guide" then
				past = not sample
				-- (The steps you took all get a row, in your order, past the guide's own few.)
				if guided < MAX_GUIDE or (stop.taken and guided < MAX_GUIDE + ZONE.taken) then
					guided = guided + 1
					stops[#stops + 1] = stop
				end
			elseif i > 1 and stop.kind == "errand" and not stop.taken and not stop.urgent then
				-- Not taken: no stop of the road, and it takes none of the steps asked for.
				if #tray < room then tray[#tray + 1] = stop end
			else
				total = total + 1
				local held, mine = false, false
				if watching then held, mine = Logged(stop, watching) end
				local aside = past and stop.kind ~= "errand" and stop.kind ~= "fly" and not stop.chosen and not stop.detour and not stop.clock
				local kept = aside and Pinned(stop)
				stop.aside = nil
				local key, name
				if plain and stop.kind ~= "errand" and stop.kind ~= "fly" and not stop.detour and not stop.clock then
					key, name = Fold(stop)
				elseif aside and not kept then
					-- Not on the way while a guide leads: the quest log's, not the card's.
					key = false
				elseif held and not mine and i > 1 and not stop.chosen and not stop.detour and not stop.clock and Grayed(stop) then
					-- Gray, and zone mode leaves those to the quest log.
					key = false
				elseif held and not mine and i > 1 and not stop.chosen and not stop.detour and not stop.clock then
					key, name = Fold(stop)
				end
				if key == false then
					-- (Left to the quest log.)
				elseif key and not kept then
					-- Its zone's line holds it: counted there, and when the zone is open, laid under it (Lay).
					local fold = folds[key]
					if not fold then
						local open = opened[key]
						if plain and open == nil then open = key == here end
						fold = { key = key, name = name, quests = 0, aside = aside, open = (open or words ~= nil) or nil, here = key == here }
						if fold.open then fold.stops = {} end
						folds[key] = fold
						folds[#folds + 1] = fold
					end
					fold.quests = fold.quests + #stop.actions
					for _, action in ipairs(stop.actions) do
						local level = action.level
						if level and level > 0 then
							fold.low = math.min(fold.low or level, level)
							fold.high = math.max(fold.high or level, level)
						end
					end
					if fold.open then fold.stops[#fold.stops + 1] = stop end
				elseif kept or steps < db.rows or (mine and tracked < MAX_TRACKED) then
					if kept then
						if #pinned < MAX_TRACKED then
							stop.aside = "pinned"
							pinned[#pinned + 1] = stop
						end
					elseif aside then
						stop.aside = "open"
						open[#open + 1] = stop
					else
						if steps < db.rows then steps = steps + 1 else tracked = tracked + 1 end
						stops[#stops + 1] = stop
					end
				end
			end
		end
		-- What is not on the road stands together, before the zones to go to: what the player tracks,
		-- then what a click opened.
		local at = #stops + 1
		for index = #stops, 1, -1 do
			if stops[index].kind ~= "zone" then break end
			at = index
		end
		for _, list in ipairs({ pinned, open }) do
			for _, stop in ipairs(list) do
				table.insert(stops, at, stop)
				at = at + 1
			end
		end
		-- (Your quests alone: the zone you're in first, the rest in the order the log has them.)
		if plain then
			for index, fold in ipairs(folds) do
				if fold.here and index > 1 then
					table.remove(folds, index)
					table.insert(folds, 1, fold)
					break
				end
			end
		end
		return stops, folds, total, tray
	end

	-- The map's numbered places (Pins.lua): for a route stop, for a guide step, and the guide's
	-- places still ahead of the steps shown.
	local function Places(self, stops)
		local byStop, byStep, ahead = {}, {}, {}
		local live = false
		for _, stop in ipairs(stops) do
			if stop.kind == "guide" and not stop.sample then live = true end
		end
		if not (live and self.manage and ns.RoutePlaces) then return byStop, byStep, ahead end
		local shown = {}
		for _, stop in ipairs(stops) do
			if stop.kind == "guide" then shown[stop.view.step.index] = true end
		end
		for _, place in ipairs(ns.RoutePlaces()) do
			if place.own then
				byStop[place.own] = place
			else
				local here = false
				for _, view in ipairs(place.views) do
					byStep[view.step.index] = byStep[view.step.index] or place
					if shown[view.step.index] then here = true end
				end
				-- (In Dungeon mode the run's places take the rows nearby quests and errands would.)
				local most = R.Running and R.Running() and MAX_AHEAD + MAX_ERRANDS - 1 or MAX_AHEAD
				if not here and not self.full and #ahead < most then ahead[#ahead + 1] = place end
			end
		end
		return byStop, byStep, ahead
	end

	-- Writes a row's distance and gives its title the room that leaves. The distance is rewritten as
	-- the player moves (card:Measure), so between fills its room only grows: a title never stands under
	-- it, and doesn't shift each time the distance gets shorter.
	local function Far(row, fresh)
		-- On the ground where it is found there is no distance to say: "Here", in the color of what is
		-- found there (a later stop), or nothing where the lead's caption says it.
		local among = row.stop.among
		-- (A zone to head for says its quests, not how far it is.)
		-- (A creature watched for may be at any of its spots: whether it was seen before, not how far one of them is.)
		local watched = row.stop.watched
		local said = watched and (watched.seen and "Seen before" or "Not seen yet")
			or among and (row.hereSaid and "" or "Here") or row.stop.kind ~= "zone" and W.Far(row.stop) or ""
		if not row.dial and (among or false) ~= (row.farAmong or false) then
			row.farAmong = among
			UI.Ink(row.yards, among and ns.ToneColor(among) or C.dim)
		end
		-- (Asked every frame: the same words are neither set nor measured again. Fresh, with the same words
		-- and the title's room as fresh left it at this width, neither.)
		if said == row.farSaid and (not fresh or row.farFresh == width) then return end
		row.farSaid = said
		row.yards:SetText(said)
		local wide = row.yards:GetStringWidth()
		if fresh or wide > (row.far or 0) then
			row.far = wide
			row.farFresh = fresh and width or nil
			OneLine(row.title, width - GUTTER - PAD - wide - 6)
			-- The lead's title takes more lines on a narrow card, as many as its words need. Lay moves what follows
			-- down.
			if row.dial then
				row.title:SetWordWrap(true)
				row.title:SetMaxLines(0)
				if not fresh and row.titleLines and math.max(1, row.title:GetNumLines()) ~= row.titleLines then card:Refill() end
			elseif not row.bare then
				-- A later row's title wraps too, as many lines as its words take (ZONE.wrap): it is never cut. The
				-- distance stays on its first line. Stop moves the row's lines down and makes the row taller. When
				-- a longer distance changes how many lines the title takes, the card is filled again.
				row.title:SetWordWrap(true)
				row.title:SetMaxLines(0)
				if not fresh and row.titleLines and math.max(1, row.title:GetNumLines()) ~= row.titleLines then card:Refill() end
			end
		end
	end

	-- A row's place under the card's top and its height, set only when they change; Lay's Hide forgets them.
	local function Place(row, y, height)
		if row.placedY ~= y then
			row.placedY = y
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:SetPoint("TOPRIGHT", 0, -y)
		end
		if height and row.placedH ~= height then
			row.placedH = height
			row:SetHeight(height)
		end
		if not row.placed then
			row.placed = true
			row:Show()
		end
	end
	local function Unplace(row)
		row.placedY, row.placedH, row.placed = nil, nil, nil
		row:Hide()
	end

	-- The countdown's plate `y` under the top of `to` (the lead, or the body with no lead), anchored again only
	-- when that changes.
	local function Hang(plate, to, y)
		if plate.hungTo ~= to or plate.hungY ~= y then
			if plate.hungTo ~= to then plate:SetParent(to) end
			plate.hungTo, plate.hungY = to, y
			plate:ClearAllPoints()
			plate:SetPoint("TOPLEFT", to, "TOPLEFT", GUTTER, -y)
		end
		plate:Show()
	end

	-- A font string's words, set only when they change.
	local function Say(fs, text)
		if fs.saidText == text then return end
		fs.saidText = text
		fs:SetText(text)
	end

	-- A later stop's row at `y`. `above`: see Rail. bare: its title alone (an errand in the tray, whose
	-- title says what it is for). Returns the row's height.
	-- A creature watched for (stop.watched) has two lines, its name over the quest its item starts, and neither wraps:
	-- the room under the body is planned before its rows are written.
	local function Stop(self, row, stop, place, y, above, ends, bare)
		row.stop = stop
		ns.CardLit.Row(row)
		local watched = stop.watched
		-- (A step with nobody to name is titled by its quest's name, without the verb: ns.Long.)
		local title = watched and watched.name or Describe(stop)
		if stop.kind == "guide" and not watched then title = ns.Long.Name(title) end
		local level = TitleLevel(stop, title)
		level = level ~= "" and ("  " .. level) or ""
		Far(row, true)
		Node.Show(row, stop, place, bare)
		if bare then Node.Seat(row, "bare") end
		-- An errand's line: its title and how far, centered on the line's middle with its sign (the hover lights
		-- the line evenly round them); a stop's title hangs from the top over its lines.
		if row.bare ~= (bare and true or false) then
			row.bare = bare and true or false
			row.title:ClearAllPoints()
			row.yards:ClearAllPoints()
			if bare then
				row.title:SetPoint("LEFT", row, "TOPLEFT", GUTTER, -row.seat)
				row.yards:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, -row.seat)
			else
				row.title:SetPoint("TOPLEFT", GUTTER, -row.words.top)
				row:SeatYards()
			end
		end
		local lines = bare and {} or watched and { watched.starts and { text = "Starts " .. watched.starts, color = C.dim } or nil }
			or ZONE.lines.Of(stop)
		local at, most = ROW_HEAD, not self.manage and 1 or R.Running() and ZONE.runLines or ROW_LINES
		-- Filtered: what matched lit, or a line saying why it is here (ZONE.Shown). An errand's line is its title.
		local shown
		shown, lines = ZONE.Shown(self, stop, title, lines, most)
		if bare then lines = {} end
		Say(row.title, shown .. level)
		-- A title of two lines or more: the row's lines begin that much lower (ZONE.wrap), and the row is taller.
		-- (An errand in the tray keeps one line: the tray's height is planned before its rows are written.)
		-- (Set here as well as in Far: a row that was an errand's last time was measured there as one.)
		local wraps = not (bare or watched)
		if row.titleWraps ~= wraps then
			row.titleWraps = wraps
			row.title:SetWordWrap(wraps)
			row.title:SetMaxLines(wraps and 0 or 1)
		end
		row.titleLines = wraps and written.Lines(row.title) or 1
		at = at + (row.titleLines - 1) * ZONE.wrap.title
		local head = at
		-- (Short of the gold for it, or too high for you there and not taken: grey, and its menu says why.)
		local short = stop.short ~= nil or (stop.risky ~= nil and not stop.taken)
		if row.short ~= short then
			row.short = short
			UI.Ink(row.title, short and C.dim or C.text)
		end
		if most == 1 then
			-- One line a stop: the first thing still to do there.
			local open
			for _, entry in ipairs(lines) do
				if not entry.cap and not entry.done then open = open or entry end
			end
			lines = { open }
		end
		lines = ZONE.Cut(lines, most)
		for i = 1, math.max(#row.lines, #lines) do
			local entry = lines[i]
			if entry then
				at = at + Write(row, i, entry, at, width, false)
			elseif row.lines[i] then
				Blank(row.lines[i])
			end
		end
		Node.Seat(row, bare and "bare" or at == head)
		-- As tall as its lines, and as its node: a pin to its point, with what it is for over its lower
		-- right to that; an errand in the tray is its one line.
		local node = row.tagged and PIN_SEAT + PIN_TAG_Y + TAG / 2 + 1 or row.pin:IsShown() and PIN_SEAT + PIN / 2 + 1 or ZONE.row
		local height = bare and BARE_ROW or watched and ZONE.watch.row or math.max(node, at + 1)
		Place(row, y, height)
		Rail(row, above, ends, height)
		return height
	end

	-- A heading at `y`; returns its height.
	-- A heading's row between kinds of rows, and its words' drop into it.
	local HEADING_ROW, HEADING_LIP = 14, 3
	local function Heading(self, at, text, y, onRail)
		local heading = self.headings[at]
		heading.used = true
		local said = ("%s|%s|%s|%s|%d"):format(text, y, tostring(onRail), width, written.epoch)
		if heading.said == said then return ZONE.HeadingTall(HEADING_ROW) end
		heading.said = said
		local x = onRail and GUTTER or PAD
		heading:SetText(ZONE.Dress() and ZONE.Title(text) or text)
		heading:SetWidth(0)
		if heading:GetStringWidth() > width - x - PAD then heading:SetWidth(width - x - PAD) end
		heading:ClearAllPoints()
		heading:SetPoint("TOPLEFT", x, -y - HEADING_LIP)
		heading:Show()
		-- (Dressed: a section's header, its band in place of the hairline.)
		local dressed = ZONE.Section(heading, self.body.content, y, width)
		if dressed then return dressed end
		local from = x + math.min(heading:GetStringWidth(), width - x - PAD) + 6
		heading.rule:SetShown(from < width - PAD - 8)
		heading.rule:ClearAllPoints()
		heading.rule:SetPoint("TOPLEFT", self.body.content, "TOPLEFT", from, -y - HEADING_LIP - 5)
		heading.rule:SetPoint("TOPRIGHT", self.body.content, "TOPRIGHT", -PAD, -y - HEADING_LIP - 5)
		return HEADING_ROW
	end

	-- Where the guide's own steps begin under the lead: no words (the lead and the header say whose guide it is),
	-- a hairline across the row, the headings' own, in RULE_ROW.
	local RULE_ROW = 7
	local function Rule(self, at, y, onRail)
		local heading = self.headings[at]
		heading.used = true
		local said = ("rule|%s|%s"):format(y, tostring(onRail))
		if heading.said == said then return RULE_ROW end
		heading.said = said
		heading:SetText("")
		heading:Hide()
		if heading.band then heading.band:Hide() end
		heading.rule:Show()
		heading.rule:ClearAllPoints()
		heading.rule:SetPoint("TOPLEFT", self.body.content, "TOPLEFT", onRail and GUTTER or PAD, -y - RULE_ROW / 2)
		heading.rule:SetPoint("TOPRIGHT", self.body.content, "TOPRIGHT", -PAD, -y - RULE_ROW / 2)
		return RULE_ROW
	end

	-- A heading that stands under the body (`head`: the errands', or what is watched for) at `y` on the card, a
	-- hairline on to its edge; returns its height.
	local function TrayHead(self, y, head)
		local said = ("%s|%s|%d"):format(y, width, written.epoch)
		if head.said ~= said then
			head.said = said
			head:SetText(ZONE.Dress() and ZONE.Title(head.words) or head.words)
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", PAD, -y - HEADING_LIP)
			-- (Dressed: a section's header, its band in place of the hairline.)
			if not ZONE.Section(head, self, y, width) then
				head.rule:Show()
				head.rule:ClearAllPoints()
				head.rule:SetPoint("TOPLEFT", self, "TOPLEFT", PAD + head:GetStringWidth() + 6, -y - HEADING_LIP - 5)
				head.rule:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, -y - HEADING_LIP - 5)
			end
		end
		return ZONE.HeadingTall(HEADING_ROW)
	end

	-- A row stands on the card (the lead), or in the body that scrolls under it: moved, it is placed afresh.
	local function Into(row, parent)
		if row.home == parent then return end
		row.home = parent
		row:SetParent(parent)
		row.placedY = nil
	end

	-- One more item laid in the body, its foot at `y`. The foot of the last one a window you haven't sized
	-- shows (ZONE.opening) is kept as card.fourth.
	local function Tally(self, y)
		self.counted = self.counted + 1
		if self.counted == ZONE.opening then self.fourth = y end
	end

	-- The zones at `y` in the body, each line with its open quests right under it on a rail from its button to
	-- the last of them. RowFor: Lay's, for the rows they take. Returns the y under them.
	local function Zones(self, folds, y, RowFor)
		for i, fold in ipairs(self.folds) do
			local zone = folds[i]
			local top = y
			local said = zone and ("%s|%s|%s|%s|%d|%s|%s|%s|%s|%d"):format(tostring(zone.key), tostring(zone.name), tostring(zone.open),
				tostring(zone.aside), zone.quests, tostring(zone.low), tostring(zone.high), y, width, written.epoch) or false
			local fresh = fold.said ~= said
			if fresh then
				fold.said = said
				fold:SetShown(zone ~= nil)
			end
			if zone then
				if fresh then
					fold.key, fold.name, fold.open, fold.aside = zone.key, zone.name, zone.open, zone.aside
					fold.chip:Set(zone.open and "open" or "shut")
					fold.text:SetText(zone.aside and "Not on your way" or zone.name)
					fold.text:SetWidth(width - GUTTER - PAD)
					fold.sub:SetText(ZONE.Sub(zone))
					fold.sub:SetWidth(width - GUTTER - PAD)
					fold:ClearAllPoints()
					fold:SetPoint("TOPLEFT", 0, -y)
					fold:SetPoint("TOPRIGHT", 0, -y)
				end
				fold.top = y
				y = y + ZONE.height
				local reach
				for _, stop in ipairs(zone.stops or {}) do
					local row = RowFor(stop)
					if not row then break end
					local at = y
					y = y + Stop(self, row, stop, nil, y, nil, false, false)
					Tally(self, y)
					reach = at + (row.seat or row.node)
				end
				-- (A shut zone is one item: its line.)
				if not reach then Tally(self, y) end
				if reach then y = y + ZONE.gap end
				fold.bottom = y
				-- The group's wash runs under its quests, down to where the group ends; the rail to the last one's mark.
				if reach then
					fold:Hang(y - top - ZONE.height, { reach - top })
				else
					fold:Hang()
				end
			end
		end
		return y
	end

	-- The body at `top` on the card, `tall` high laid out: all of it where there is room, else the room the
	-- card's place leaves under `top` less `below` (what stands under it), and it scrolls. Never less than
	-- BODY_LEAST, so a card crowded to the screen's foot still shows a few lines to scroll. Returns its height.
	local BODY_LEAST = 96
	local function Body(self, top, tall, below)
		local area = self.body
		self.bodyTop = top
		if tall <= 0 then
			self.bodyRange = 0
			area:Hide()
			self:Pin()
			return 0
		end
		local room = self.room and self.room()
		local view = tall
		if room then
			local left = room - top - below
			-- (A window sized by hand keeps its height in Lay: the body is never stretched, so the errands follow its
			-- last line and the spare room is at the window's foot.)
			view = math.max(math.min(tall, BODY_LEAST), math.min(tall, left))
			-- Not sized by you: its first few items, as measured once (card.few), or as they stand until then
			-- (card.fourth). The rest scrolls.
			local few = not self.sized() and (self.few or self.fourth)
			if few then view = math.max(math.min(tall, BODY_LEAST), math.min(view, few)) end
		end
		-- Held still (a fight, the guide's buttons in it): what grew shorter keeps the room to stay where it is.
		local reach = tall
		if self.held and self.held() then reach = math.max(tall, area:At() + view) end
		-- (Inside the look's frame each side, UI.LookInside: the body clips there, so no band or shade of it covers
		-- the frame. What it holds is still laid across the card's whole width, scrolled across by the frame's left,
		-- so all of it stands where it always has. Docked, the deck's frame is the one, and it is clear of it.)
		local l, r = self:Rims()
		local said = ("%s|%s|%s|%s|%s|%s"):format(top, view, reach, width, l, r)
		if area.said ~= said then
			area.said = said
			area:ClearAllPoints()
			area:SetPoint("TOPLEFT", l, -top)
			area:SetSize(width - l - r, view)
			area.content:SetSize(width, reach)
			area:UpdateScrollChildRect()
			area:SetHorizontalScroll(l)
		end
		self.bodyRange = math.max(0, reach - view)
		area:Show()
		area:Update()   -- (which sets the pinned line, Pin)
		return view
	end

	-- Lays the card out from a list of stops; returns its height.
	local function Lay(self, all)
		-- Folded, standing alone: the title bar alone, a plain rectangle with its tools, no accent line under it
		-- and nothing below. (Docked, the deck's header is the bar and the box is put away: Shown.)
		local folded = self.list ~= nil and ns.char.questsShut == true and not self.docked
		-- (Counted: a row laid by an earlier lay can't be written again alone, card:Restop.)
		self.lays = (self.lays or 0) + 1
		-- (What the lead says to GuideButtons.lua of its counts: none until it has laid them.)
		self.claims, self.slots, self.spans = nil, nil, nil
		self.titlebar:SetShown(not self.docked)
		-- (Dressed, its header is as tall as the dress says, and every string of it wears the dress's lettering:
		-- those made since the look was worn too.)
		local D = ZONE.Dress()
		local head = D and not self.docked and D.head or nil
		local made = D and (tonumber(self:GetNumChildren()) or 0) + (tonumber(self.body.content:GetNumChildren()) or 0) or 0
		if self.dressedAt ~= written.epoch or self.headWorn ~= head or self.madeAt ~= made then
			self.dressedAt, self.headWorn, self.madeAt = written.epoch, head, made
			self.titlebar:SetHeight(head and head.tall - 2 or STRIP)
			if D then UI.DressSweep(self, ZONE.PART) end
		end
		self.fold:SetFoldable(self.list ~= nil)
		self.fold:Set(not folded)
		-- (Docked, the card wears none of its own header: card:Dock has it put away.)
		if not self.docked then UI.FoldLine(self, not folded) end
		if folded then
			-- Every row away, not just the lead: the errands stand on the card itself, under the body, with their heading.
			for _, row in ipairs(self.rows) do
				row.stop = nil
				if row.placed ~= false then Unplace(row) end
				row.placed = false
			end
			for _, head in ipairs({ self.watchHead, self.trayHead }) do
				ZONE.HeadingAway(head)
				head.said = nil
			end
			self.leads = false
			self.caption:Hide()
			self.pick:Hide()
			self.body:Hide()
			self.pin:Hide()
			if self.controls then self.controls:Hide() end
			if self.strip then self.strip:Hide() end
			if self.list then ns.GuideList.Hide(self) end
			timer:Hide()
			local guide
			-- (Its first guide step: the one you took, if you did. TakenFirst puts it first.)
			for _, each in ipairs(all) do
				if each.kind == "guide" and not each.sample then
					guide = each
					break
				end
			end
			self.guideStop, self.full, self.stops = guide, false, {}
			Head(self, guide ~= nil, #all, all[1])
			return head and head.tall or UI.FOLDED
		end

		local stops, folds, total, tray = Choose(self, all)
		local watched = ZONE.watch.Of(self, all)
		local filtered = self.filter ~= nil
		-- (No more than there are rows for, with those the places ahead, the errands and what is watched for take.)
		local shown = math.min(#stops, #self.rows - MAX_AHEAD - MAX_ERRANDS - ZONE.watch.most)
		self.stops = stops
		Node.Detours(stops)

		local stop = stops[1]
		-- Leading with the route's own first stop: a filter may put another in the lead, or none. GuideButtons.lua's
		-- strip is for the route's (ns.CardLeads), so it stands, and the lead makes room for it, only then.
		self.leads = stop ~= nil and stop == all[1]
		-- card.dock: height GuideButtons.lua's secure strip needs under the lead's head.
		local dock = stop and not stop.sample and self.leads and self.dock or 0
		-- Only the on-screen card has self.list (GuideWindow.lua); the preview has none.
		-- (The whole guide is for following one: in zone mode there are no steps to list.)
		-- (A dungeon run is the next steps alone, in its own theme: the list waits for your guide.)
		self.full = self.list ~= nil and ns.char.guideFull == true and Following() and not G.current.run
		local byStop, byStep, ahead = Places(self, stops)
		-- The guide's steps after the route, those it has no row for (GuideWindow.lua): every one still ahead, or
		-- with the whole guide open every one; filtered, those that have the words. Where the body showed one at
		-- its top is kept, so the same step stays there (GL.Anchor).
		local lister = self.list and ns.GuideList
		local anchor = lister and lister.Anchor()
		local listCount = 0
		if lister and Following() and not G.current.run then
			local covered = {}
			for i = 1, shown do
				local each = stops[i]
				if each.kind == "guide" and (each.view.guide or G.current) == G.current then covered[each.view.step.index] = true end
			end
			for _, place in ipairs(ahead) do
				for _, view in ipairs(place.views) do covered[view.step.index] = true end
			end
			listCount = lister.Choose(self, covered, self.filter, self.full)
		elseif lister then
			lister.Clear()
		end
		-- Under the card's own strip, or right under the deck's header. Docked with no header to
		-- put the pager in, it gets a line of its own over the lead.
		local top = not self.docked and (head and D.top or STRIP + 6) or self.column and 4 or PAGER + 6
		-- The controls (the mode switch and the quest filter) first, under it; only on the on-screen card.
		local bar = self.controls
		local barTall = 0
		if bar then
			-- (The switch between ways only with levelling help, or a dungeon run under way: else the filter has the row.)
			local ways = self.list ~= nil and (ns.T.db.levelling == true or (ns.Run ~= nil and ns.Run.Doing() and true or false))
			-- Too narrow for both on one row (the filter's words cut short), they take a row each, as wide as the card.
			local inner = width - PAD * 2
			-- (The switch's width at its least and the filter's hint are measured again only for another font.)
			if self.measuredAt ~= written.epoch then
				self.measuredAt = written.epoch
				self.style:SetLeast(ZONE.switch)
				self.styleWide = math.ceil(self.style:GetWidth())
				local hint = self.search.placeholder:GetUnboundedStringWidth()
				self.hintWide = math.ceil((hint and not issecretvalue(hint)) and hint or 0)
			end
			local least = self.hintWide + ZONE.filter
			local stacked = ways and inner - self.styleWide - 8 < least
			-- (Stacked, the switch is as wide as the card. SetLeast lays it out only when that changes.)
			self.style:SetLeast(stacked and inner or ZONE.switch)
			local rows = stacked and 2 or 1
			barTall = self.list ~= nil and (ZONE.controls * rows + ((filtered and #stops == 0 and listCount == 0) and ZONE.row or 0)) or 0
			bar:SetShown(barTall > 0)
			if barTall > 0 then
				self.style:SetShown(ways)
				-- (The switch grows past ZONE.switch where a font's words need it: the filter takes what is left.)
				local switch = (ways and not stacked) and math.ceil(self.style:GetWidth()) + 8 or 0
				local said = ("%s|%s|%s|%s|%s"):format(top, barTall, width, switch, rows)
				if bar.said ~= said then
					bar.said = said
					bar:ClearAllPoints()
					bar:SetPoint("TOPLEFT", 0, -top)
					bar:SetPoint("TOPRIGHT", 0, -top)
					bar:SetHeight(barTall)
					local mid = ZONE.controls / 2
					self.style:ClearAllPoints()
					self.style:SetPoint("LEFT", bar, "TOPLEFT", PAD, -mid)
					self.search:ClearAllPoints()
					self.search:SetPoint("RIGHT", bar, "TOPRIGHT", -PAD, -(stacked and ZONE.controls + mid or mid))
					self.search:SetWidth(inner - switch)
				end
				self.style:Refresh()
				-- (The box is written only when the filter changed elsewhere: as you type, it holds your words.)
				if self.searchSaid ~= (self.filter or "") then
					self.searchSaid = self.filter or ""
					self.search:Refresh()
				end
				self.none:SetShown(filtered and #stops == 0 and listCount == 0)
			end
			top = top + barTall
		end
		local progress = 0
		if self.full then
			progress = ns.GuideList.Progress(self, top)
		elseif self.progress then
			self.progress:Hide()
		end
		-- The body: all from here is laid in the scroll area under the controls, from its own top (Body).
		local bodyTop = top + progress
		local inner = self.body.content
		local y = 0
		self.counted, self.fourth = 0, nil   -- (items laid so far: Tally)
		-- A dungeon run's banner (Run.lua; a file new to the TOC needs a restart), on the on-screen card only.
		if ns.Run and ns.Run.Banner and self.list ~= nil then y = y + ns.Run.Banner(self, y, width, inner, bodyTop) end
		-- For GuideButtons.lua: where its strip stands under the body's top (card:DockHead).
		self.dockAt = y + LEAD_HEAD

		-- The guide's main step, wherever it is on the card (a side step or a nearby stop may lead):
		-- the count and the undo go by it. A step you took is that step while it's taken.
		-- The rail runs to the guide's last step shown, or without a guide to the last stop that isn't a zone.
		local guide, last = ZONE.Rail(stops)
		self.guideStop = guide
		local guided = guide ~= nil
		local railEnds = (#ahead > 0 or listCount > 0) and 0 or last   -- the row the rail ends at; 0: it runs on into what follows
		-- (What card:Restop checks is as it was before it writes one row again.)
		self.layAhead, self.layTray, self.layTotal, self.layFolds, self.layWatched = ahead, tray, total, #folds, #watched
		self.layShown, self.layLast, self.layWidth, self.layEpoch, self.layGuided = shown, last, width, written.epoch, guided
		self.layLevel, self.layRunning, self.layMap, self.layContinent = L.Level(), R.Running() and true or false, W.map, W.continent
		self.layApplies, self.layLineFolds = ZONE.lines.applies, ZONE.lines.folds

		local here, hereColor = Here(self, stop)
		local said, saidColor = Caption(self, stop)
		-- (Facts joined by a dot: too long for one line, the line ends at a dot. ZONE.Caption.)
		Say(self.caption, here or ZONE.Caption(self.caption, said, width - GUTTER - PAD))
		-- (Dressed, "here" is said in the caption's own ink: the mark in the dial says what is found.)
		UI.Ink(self.caption, (not ZONE.Dress() and hereColor) or (not here and saidColor) or C.dim)
		self.caption:SetShown(stop ~= nil)
		self.pick:SetShown(self.full and G.current ~= nil and stop ~= nil and not stop.urgent)
		Node.Mine(first, stop)
		if stop then
			first.stop = stop
			if self.driver then self.driver:Wake() end
			ns.CardLit.Row(first)
			-- What it is for: in the dial where nothing points, over the dial's lower right while the
			-- arrow has the dial (Point): its badge, as its pin on the maps wears it.
			local sign, tone = Sign(stop)
			local badge, badgeTone, subject = ns.StopBadge(stop)
			first.tagged = badge or subject
			if first.tagged then first.tag:Wear(badge, badgeTone, subject) end
			-- (The caption says "here": the distance's place says nothing, Far.)
			first.hereSaid = here ~= nil
			if stop.among then
				-- On its ground: the picture of what is found here, in the dial (Point shows it).
				ns.SetEmblem(first.here, ns.ToneSign(stop.among))
			elseif sign and stop.view then
				-- A guide's step: its task's mark, not the plain banner.
				first.mark:Set(sign, stop.chosen, nil, tone)
			else
				first.mark:Set(ns.StopMark(stop), stop.chosen, Count(stop), ns.StopTone(stop))
			end
			-- The dial's ring: the color of what is found here while on its ground; else lit while the
			-- waypoint arrow is up and following (Arrow.lua).
			local following = self.manage ~= nil and ns.Arrow ~= nil and ns.Arrow.Following()
			local ring = stop.among or following
			if ring ~= first.lit then
				first.lit = ring
				local face = stop.among and ns.ToneColor(stop.among) or following and C.hot or Shy.Theme.skin.metal
				UI.Tint(first.dial, face)
				Shy.Skin.WeaveTint(first.weave, face)
			end
			first.way:SetShown(self.manage ~= nil and ns.Arrow ~= nil)
			-- (A step with nobody to name is titled by its quest's name, without the verb: ns.Long.)
			local title = Describe(stop)
			if stop.kind == "guide" then title = ns.Long.Name(title) end
			local level = TitleLevel(stop, title)
			Far(first, true)
			-- The title takes as many lines as its words need on a narrow card, and is never cut. The caption takes
			-- two at most. The lines under them move down.
			-- (The game counts the lines the caption's words would need, past the two they are cut to.)
			local cap = ZONE.lead.lines
			Say(first.title, title .. (level ~= "" and ("  " .. level) or ""))
			first.titleLines = written.Lines(first.title)
			local extra = (first.titleLines - 1) * ZONE.lead.title
			local held = width .. "|" .. extra
			if self.caption.heldFor ~= held then
				self.caption.heldFor = held
				self.caption:ClearAllPoints()
				self.caption:SetPoint("TOPLEFT", first, "TOPLEFT", GUTTER, -20 - extra)
				self.caption:SetWidth(width - GUTTER - PAD)
			end
			extra = extra + (math.min(written.Lines(self.caption), cap) - 1) * ZONE.lead.caption
			local head = LEAD_HEAD + extra
			self.dockAt = y + head
			-- The step's creatures stand as chips under the count each is killed for (GuideButtons.lua's, secure,
			-- so not the card's own): `rooms` is the room each group takes, by its task (G.TaskKey); the card
			-- says which counts it shows (self.claims) and where each one's room starts under the dock's top
			-- (self.slots). In a fight the chips can't be moved: a group stays where it stands (`stood`) and
			-- its count keeps above it. Where that can't be (the step changed, a line over them grew), the
			-- chips keep their whole ground as one block over the lines, which say in words who to look for.
			local strip = stop.view and not stop.sample and self.leads and self.rooms and ns.GuideButtons or nil
			local fight = strip ~= nil and InCombatLockdown()
			-- (In Dungeon mode the lead says all of its step: ZONE.runLines.)
			local most = R.Running() and ZONE.runLines or MAX_LINES
			local ticking = timer:Tick()
			local shown
			local function Rows(dock, rooms, stood, bare)
				local lines = ZONE.lines.Lead(stop, here ~= nil, rooms, rooms and self.roomsSaid or false)
				-- Filtered: what matched lit, or a line saying why it leads the list (ZONE.Shown).
				shown, lines = ZONE.Shown(self, stop, title, lines, most)
				lines = ZONE.Cut(lines, most)
				local at = head + dock
				-- The countdown's plate: after the stop's own lines, before its notes.
				local plate = ticking
				local claims, slots, spans, clash = {}, {}, {}, false
				for i = 1, math.max(#first.lines, #lines) do
					local entry = lines[i]
					local link = first.links[i]
					if plate and (not entry or entry.note) then
						plate = false
						Hang(timer, first, at + PLATE_AIR)
						at = at + timer:GetHeight() + PLATE_AIR * 2
					end
					if entry then
						local key = entry.number and G.TaskKey(stop.view, entry.number)
						local room = key and rooms and rooms[key]
						local was = stood and stood[key]
						-- A count got from one creature alone: its chip lies over the line itself, its mark before
						-- the words (GuideButtons.lua). In a fight the line stays where the chip is.
						local over = room ~= nil and room.over and not entry.done and (was or not stood)
						entry.marked = over or nil
						if over and was then
							if at - head > was + 0.5 then clash = true end
							at = math.max(at, head + was)
						end
						local from = at
						at = at + Write(first, i, entry, at, width, true)
						if over then
							slots[key] = from - head
							spans[key] = { tall = at - from, mark = first.lines[i].markX or 0 }
						end
						if entry.url or entry.task or entry.failed or entry.objective or entry.tip then
							link = Link(i)
							link.url, link.task, link.asked, link.failed = entry.url, entry.task, entry.asked, entry.failed
							link.objective, link.tip = entry.objective, entry.tip
							ns.CardLit.Link(link)
							if link.from ~= from or link.to ~= at then
								link.from, link.to = from, at
								link:ClearAllPoints()
								link:SetPoint("TOPLEFT", GUTTER, -from)
								link:SetPoint("BOTTOMRIGHT", first, "TOPRIGHT", -PAD, -at)
							end
							link:Show()
						elseif link then
							link:Hide()
						end
						if key then claims[key] = true end
						if room and not room.over and (was or not stood) then
							if was then
								if at - head > was + 0.5 then clash = true end
								at = math.max(at, head + was)
							end
							slots[key] = at - head
							at = at + room.tall
						end
					else
						if first.lines[i] then Blank(first.lines[i]) end
						if link then link:Hide() end
					end
				end
				for key in pairs(stood or {}) do
					if not slots[key] and not (bare and bare[key]) then clash = true end
				end
				if plate then
					Hang(timer, first, at + PLATE_AIR)
					at = at + timer:GetHeight() + PLATE_AIR
				end
				return at, claims, slots, clash, spans
			end
			local stood, bare
			if fight then stood, bare = strip.Stood() end
			local at, claims, slots, clash, spans = Rows(dock, strip and self.rooms, stood, bare)
			if clash then
				at, claims = Rows(math.max(dock, strip.Extent()))
				slots, spans = {}, {}
			end
			self.claims, self.slots, self.spans, self.fought = claims, slots, spans, fight or self.fought
			Say(first.title, shown .. (level ~= "" and ("  " .. level) or ""))
			-- As tall as its lines, and as the step's items stacked down the rail under the dial (the strip's
			-- gutter, GuideButtons.lua).
			local gutter = not stop.sample and self.leads and self.gutter or 0
			local height = math.max(DIAL + 8, at + 2, gutter > 0 and head + gutter + 4 or 0)
			Into(first, inner)
			Place(first, y, height)
			Rail(first, 0, railEnds == 1 or (last <= 1 and #ahead == 0), height)
			y = y + height
			Tally(self, y)
			Point()
		else
			Unplace(first)
			-- No step, but an escort or a quest's clock to count down.
			if timer:Tick() then
				Hang(timer, inner, y + PLATE_AIR)
				y = y + timer:GetHeight() + PLATE_AIR * 2
			end
		end
		if self.list and InCombatLockdown() and ns.GuideButtons and ns.GuideButtons.Hold then
			ns.GuideButtons.Hold(self.leads and self.spans or nil)
			if not self.fought and ns.GuideButtons.Up and ns.GuideButtons.Up() then self.fought = true end
		end
		Head(self, guided, total, stop)

		-- Quests waiting for a click, right under the lead.
		local waiting = self.manage and ns.QuestPopups and ns.QuestPopups() or {}
		for i, notice in ipairs(self.notices) do
			local popup = waiting[i]
			notice:SetShown(popup ~= nil)
			if popup then
				notice.id, notice.offer, notice.title = popup.id, popup.offer, popup.title
				notice.sign:Set(popup.offer and "pickup" or "turnin")
				notice.text:SetText(popup.offer and ("New quest: " .. popup.title) or (popup.title .. ": click to complete"))
				notice.text:SetWidth(width - GUTTER - PAD)
				notice:ClearAllPoints()
				notice:SetPoint("TOPLEFT", 0, -y)
				notice:SetPoint("TOPRIGHT", 0, -y)
				y = y + ZONE.row
				Tally(self, y)
			end
		end

		local headings = 0
		for _, heading in ipairs(self.headings) do heading.used = false end
		-- The guide's steps, once: after the guide's rows, before what is nearby.
		local listed = false
		local function List()
			if listed or listCount == 0 then return end
			listed = true
			y = y + lister.Layout(self, y)
			-- (Its steps are items too, a row each.)
			for n = 1, lister.Count() do
				if self.counted >= ZONE.opening then break end
				Tally(self, lister.RowFoot(n))
			end
		end
		-- Rows in the card's order: a stop's i-th row, then the places ahead and the tray in the rows after them.
		-- (A row given what it showed before is left as it stands: Stop and Write set only what changed.)
		-- The first row is the lead's alone: with nothing leading (a filter that only an errand or a zone's quest
		-- matches), the body still starts at the second, or the lead would be laid in the body and stay there.
		local used = math.max(shown, 1)
		local function RowFor(_, i, parent)
			local row
			if i then row = self.rows[i] else
				used = used + 1
				row = self.rows[used]
			end
			if row then Into(row, parent or self.body.content) end
			return row
		end
		-- The guide's places ahead, once: where the rail runs on after its steps.
		local function Ahead()
			for i, place in ipairs(ahead) do
				local row = RowFor(place.stop)
				if not row then break end
				y = y + Stop(self, row, place.stop, place, y, 0, i == #ahead and listCount == 0)
				Tally(self, y)
			end
			ahead = {}
		end
		-- Your own route (Plan.lua) goes first: the guide's steps then wait for it, and their heading says so.
		local routed = false
		for i = 1, shown do
			if stops[i].kind == "way" then routed = true end
		end
		for i = 2, shown do
			local after = stops[i]
			local row = RowFor(after, i)
			if i == last + 1 then
				Ahead()
				List()
			end
			local text = ZONE.Said(after, stops[i - 1])
			local onRail = i <= last
			local above = onRail and 0 or nil
			if text and headings < #self.headings then
				headings = headings + 1
				local tall = text == true and Rule(self, headings, y, onRail) or Heading(self, headings, text, y, onRail)
				y = y + tall
				if onRail then above = tall end
			end
			local place = byStop[after] or (after.kind == "guide" and byStep[after.view.step.index]) or nil
			local tall = Stop(self, row, after, place, y, above, i == railEnds)
			row.layOf, row.layY, row.layAbove, row.layEnds, row.layTall, row.laySaid = self.lays, y, above, i == railEnds, tall, text
			row.layAt, row.layBare, row.layPlace = i, nil, place
			row.layNumber, row.layLit = place and place.number, place and place.lit
			y = y + tall
			Tally(self, y)
		end
		Ahead()
		List()
		-- What the guide set aside for now, under its steps (GuideWindow.lua).
		if lister and lister.Asides then y = y + lister.Asides(self, y, self.filter ~= nil) end
		-- (Those headings not laid this time go; the rest stand as they were laid, or as Heading and Rule left them.)
		for _, heading in ipairs(self.headings) do
			if not heading.used and heading.said ~= false then
				heading.said = false
				ZONE.HeadingAway(heading)
			end
		end

		-- The rest of the log, a line a zone, at the body's foot; the body then takes its room. Under it, standing
		-- still, the creatures watched for, the errands off the way and ShyXP's strip: you see them however far down
		-- the body is.
		y = Zones(self, folds, y, RowFor)
		local strip = ns.XP.Strip(self)
		local trayHead = ZONE.HeadingTall(HEADING_ROW)
		local trayTall = (#watched > 0 and (trayHead + #watched * ZONE.watch.row + 4) or 0)
			+ (#tray > 0 and (trayHead + #tray * BARE_ROW + 4) or 0)
		local tall = y
		local view = Body(self, bodyTop, tall, (strip and ns.XP.Height() + 4 or 6) + trayTall)
		y = bodyTop + view
		-- The lead changed (a step done, a summon, a hearth) while you were down the body: back to its top, coming in
		-- with a short fade. With earlier steps unfolded, keep the live step in sight instead of jumping to step 1.
		-- Anything less keeps the step you were looking at where it stood.
		local key = stop and (stop.kind .. ":" .. tostring(stop.view and stop.view.step.index or stop.errand
			or (stop.actions and stop.actions[1] and stop.actions[1].id) or stop.title)) or ""
		local area = self.body
		if lister and area:IsShown() and not (self.held and self.held()) then
			local now, to = area:At(), nil
			local wants = lister.Wanted()
			if wants then
				to = wants
			elseif self.leadKey ~= nil and self.leadKey ~= key then
				if self.full and lister.PastOpen and lister.PastOpen() and (not stop or stop.kind == "guide") then
					to = (lister.Live and lister.Live()) or 0
				elseif now > 0.5 then
					to = 0
					lister.Fade()
				end
			elseif anchor then
				to = lister.Kept(anchor)
			end
			to = to and math.max(0, math.min(to, tall - view))
			if to and math.abs(to - now) > 0.5 then
				area:SetVerticalScroll(to)
				area:Update()
			end
		end
		self.leadKey = key
		-- What is watched for, then the errands, a line each, both under their own heading.
		local function Stand(head, list, bare)
			head:SetShown(#list > 0)
			if #list == 0 then
				ZONE.HeadingAway(head)
				head.said = nil
				return
			end
			y = y + TrayHead(self, y, head)
			for _, each in ipairs(list) do
				local row = RowFor(each, nil, self)
				if not row then break end
				local tall = Stop(self, row, each, nil, y, nil, false, bare)
				-- (An errand's row can be written again alone: card:Restop.)
				row.layOf, row.layY, row.layAbove, row.layEnds, row.layTall, row.layAt, row.layBare = self.lays, y, nil, false, tall, nil, bare
				y = y + tall
			end
			y = y + 4
		end
		Stand(self.watchHead, watched, false)
		Stand(self.trayHead, tray, true)
		for i = used + 1, #self.rows do
			local row = self.rows[i]
			row.stop = nil
			if row.placed ~= false then Unplace(row) end
			row.placed = false
		end

		-- ShyXP's level progress
		if strip then
			if shown > 0 and trayTall == 0 then y = y + 4 end
			strip.rule:SetShown(shown > 0 and trayTall == 0)
			strip:ClearAllPoints()
			strip:SetPoint("TOPLEFT", 0, -y)
			strip:SetPoint("TOPRIGHT", 0, -y)
			strip:Refresh()
			strip:Show()
			y = y + ns.XP.Height() - 6
		end

		-- The least the card can be as it stands now: everything outside the body (its lead, the errands, the XP strip)
		-- and the body's least (BODY_LEAST, or all of it while shorter). The grip stops there as you drag.
		self.least = (y + 6) - view + (tall > 0 and math.min(tall, BODY_LEAST) or 0)

		-- Sized by hand: the window is as tall as it was made. Spare room is under its last line.
		if self.sized and self.sized() then
			local room = self.room and self.room()
			if room then return math.max(y + 6, room) end
		end
		return y + 6
	end

	-- Fill the card from a list of stops (the route, or the sample). Everything is laid out whole, once: what the
	-- room the card's place leaves it (card.room) can't hold scrolls in the body under the controls (Body).
	function card:Fill(all)
		self.all = all
		local height = Lay(self, all)
		self:SetHeight(height)
		if onResize then onResize(width, height) end
		self:Lit()
	end

	-- Updates only displayed rows whose quest counts changed, avoiding a full Fill on every kill tick.
	function card:Recount()
		local shown = self.layShown
		if not shown or not self.stops or self.filter ~= nil or self.layWidth ~= width or self.layEpoch ~= written.epoch then
			return self:Refill()
		end
		local lead = self.stops[1]
		if lead then
			local k = ZONE.lines.lead
			if k.stop ~= lead or ZONE.lines.CountsChanged(lead, k.counts)
				or (k.readsXP and (UnitXP("player") ~= k.xp or ZONE.lines.Worth(k.readsXP) ~= k.worth))
				or ZONE.lines.NotesChanged(lead, k) then
				return self:Refill()
			end
		end
		for i = 2, #self.rows do
			local row = self.rows[i]
			local stop = row and row.stop
			if stop and row:IsShown() and not row.bare then
				local k = ZONE.lines.kept[stop] or (stop.version == nil and stop.view and stop.view.step and ZONE.lines.ahead[stop.view.step.index])
				if not (k and k.counts) then
					if (stop.actions and #stop.actions > 0) or (stop.view and stop.view.lines and #stop.view.lines > 0) then
						return self:Refill()
					end
				elseif ZONE.lines.CountsChanged(stop, k.counts) then
					if i <= shown and row.layOf == self.lays then
						if Stop(self, row, stop, row.layPlace, row.layY, row.layAbove, row.layEnds, row.layBare) ~= row.layTall then
							return self:Refill()
						end
					else
						return self:Refill()
					end
				end
			end
		end
	end

	-- A new route where only a few later stops changed (R.changes): each one's row is written again where it stands,
	-- and the header. False where more changed (a stop came, went or moved, the card's choice, a heading, a place
	-- ahead, a row's height): the caller lays the whole card then.
	function card:Restop(changes)
		local changed = changes.changed
		if not self.layShown or self.filter ~= nil or not changes.offeredSame or changes.whole or changes.recolored or changes.moved
			or #changes.added > 0 or #changes.removed > 0 or #changed > ZONE.restop or self.layWidth ~= width
			or self.layEpoch ~= written.epoch or (self.list ~= nil and ns.char.questsShut == true and not self.docked) then
			return false
		end
		-- (What every row's lines are kept by, ZONE.lines.Of: one of them moved, every row is written again.)
		if self.layLevel ~= L.Level() or self.layRunning ~= (R.Running() and true or false) or self.layMap ~= W.map
			or self.layContinent ~= W.continent or self.layApplies ~= ZONE.lines.applies or self.layLineFolds ~= ZONE.lines.folds then
			return false
		end
		local all = R.stops
		local stops, folds, total, tray = Choose(self, all)
		local was, wasTray = self.stops, self.layTray
		if #stops ~= #was or total ~= self.layTotal or #folds ~= self.layFolds or #tray ~= #wasTray
			or #ZONE.watch.Of(self, all) ~= self.layWatched then return false end
		for i, stop in ipairs(stops) do
			if stop ~= was[i] then return false end
		end
		for i, stop in ipairs(tray) do
			if stop ~= wasTray[i] then return false end
		end
		local guide, last = ZONE.Rail(stops)
		if guide ~= self.guideStop or last ~= self.layLast then return false end
		local byStop, byStep, ahead = Places(self, stops)
		local wasAhead = self.layAhead
		if #ahead ~= #wasAhead then return false end
		for i, place in ipairs(ahead) do
			local other = wasAhead[i]
			if place.number ~= other.number or place.lit ~= other.lit or place.own ~= other.own or #place.views ~= #other.views
				or place.views[1].step.index ~= other.views[1].step.index then return false end
		end
		-- Each changed stop has a row this lay wrote, under the same heading, with the same place on the rail.
		-- (One after a flight changes whether the flight is a detour: that row isn't its own.)
		local shown = self.layShown
		for i = 2, shown do
			local each, row = stops[i], self.rows[i]
			local place = byStop[each] or (each.kind == "guide" and byStep[each.view.step.index]) or nil
			if (place and place.number) ~= row.layNumber or (place and place.lit) ~= row.layLit then return false end
		end
		Node.Detours(stops)
		for pass = 1, 2 do
			for _, stop in ipairs(changed) do
				local row
				for _, each in ipairs(self.rows) do
					if each.stop == stop and each.layOf == self.lays then
						row = each
						break
					end
				end
				if not row then return false end
				local at = row.layAt
				local place = at and (byStop[stop] or (stop.kind == "guide" and byStep[stop.view.step.index])) or nil
				if pass == 1 then
					if at and (stops[at] ~= stop or stops[at - 1].kind == "fly" or ZONE.Said(stop, stops[at - 1]) ~= row.laySaid
						or (at < shown and ZONE.Said(stops[at + 1], stop) ~= self.rows[at + 1].laySaid)) then return false end
				elseif Stop(self, row, stop, place, row.layY, row.layAbove, row.layEnds, row.layBare) ~= row.layTall then
					return false
				end
			end
		end
		self.all, self.stops = all, stops
		-- The header: the quests your guide doesn't use can change with the log. The rest of it goes by the guide's
		-- main step, laid again only where that step changed or the notes came or went.
		local notes = self.notes.wanted
		Notes(self, self.layGuided)
		local whole = notes ~= self.notes.wanted
		for _, stop in ipairs(changed) do
			if stop == guide then whole = true end
		end
		if whole then Head(self, self.layGuided, total, stops[1]) end
		return true
	end

	-- Each row and objective line lit as it stands: held while what it stands for is open beside the map (RowLit).
	function card:Lit()
		for _, row in ipairs(self.rows) do ns.CardLit.Row(row) end
		for _, link in pairs(first.links) do ns.CardLit.Link(link) end
	end
	Shy:On("SHY_QUEST_OPENED", function() card:Lit() end)

	-- Laid again from the stops it has, for a change on the card itself (the filter, a zone opened): the on-screen
	-- card's whole fill (card.refill), which places GuideButtons.lua's strip again too.
	function card:Refill()
		if self.refill then self.refill() else self:Fill(self.all) end
	end

	-- Distances only: the player moved, the stops didn't change.
	function card:Measure()
		for _, row in ipairs(self.rows) do
			if row.stop and row:IsShown() then Far(row) end
		end
		-- (A stop come near enough, or its ground stood on: the lead's dial shows something else.)
		if self.driver then self.driver:Wake() end
	end

	-- The arrow comes round while you move or turn, and rests once it has (it follows you; a new lead or a
	-- measure wakes it). (Whether the lead shows is kept as it shows and hides: asking at every frame is a call.)
	first.up = first:IsShown()
	card.driver = Shy.Driver(card, "frame: card", function(elapsed)
		-- (Carried, on a boat too, it rests though you move: nothing on it follows you. Off again, it is woken:
		-- ns.OnFlight.)
		if ns.Carried() then
			if first.stop ~= nil and first.up then Point(elapsed) end
			card.driver:Rest()
			return false
		end
		return first.stop ~= nil and first.up and Point(elapsed)
	end, "afoot")
	ns.OnFlight(function() card.driver:Wake() end)
	first:HookScript("OnShow", function()
		first.up = true
		card.driver:Wake()
	end)
	first:HookScript("OnHide", function() first.up = false end)
	-- (A way over the ground came to be known: the arrow turns along it.)
	Shy:On("SHY_TERRAIN", function() card.driver:Wake() end)
	-- The countdown's words change by the second and its bar slowly: asked four times a second, only while its
	-- plate is up. The card made room for the plate as it stood: when the countdown ends, or its words take another
	-- line, the card is laid out again round it.
	local counting
	local function Count()
		if not card:IsVisible() then return end
		local tall = timer:GetHeight()
		if not timer:Tick() or timer:GetHeight() ~= tall then card:Refill() end
	end
	Count = Shy.Clocked("card: the countdown", Count)
	local function Counting(on)
		if on and not counting then
			counting = C_Timer.NewTicker(0.25, Count)
		elseif not on and counting then
			counting:Cancel()
			counting = nil
		end
	end
	timer:HookScript("OnShow", function() Counting(true) end)
	timer:HookScript("OnHide", function() Counting(false) end)
	Counting(timer:IsShown())

	ns.cards[card] = true
	return card
end

-- The on-screen box

local box, card

-- "Quest log full (40/40). Drop: X (pays 10%)."
function ns.RoomText()
	local spare = L.Spare(G.current and G.Uses or nil)[1]
	local text = ("Quest log full (%d/%d)."):format(L.held, L.most)
	if spare then text = text .. (" Drop: %s (%s)."):format(spare.entry.title, spare.why) end
	return text
end

-- Shown with stops, the XP strip or the whole guide open.
local function Shown()
	local db = T.db.card
	-- (Folded, in ShyDock's deck the box goes and the deck's header stays; alone it stays as its title bar.)
	return db.shown and not (ns.char.questsShut == true and card ~= nil and card.docked) and (#R.stops > 0 or ns.XP.StripWanted() or ns.char.guideFull == true)
		and not (db.hideInCombat and InCombatLockdown())
end

-- "Point the way" everywhere it is offered: the arrow (Arrow.lua), or without it the game's super-track.
function ns.PointTheWay(stop)
	if ns.Arrow then ns.Arrow.ToStop(stop) else R.Go(stop) end
	-- (Both maps' trail goes where the arrow points: Pins.lua.)
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- The right-click menu of a row. A menu is about one thing, the row that was clicked:
--   The header: what the row is. Its name, where it is or which step it is, and how far.
--   The main action, first and lit (entry:SetPrimary): being taken there. On the stop that leads already, a
--     line says so, and the quest's page is the main action.
--   What you came for: the quest's page, where it is on the map, help with it, sharing it.
--   "On your screen": how the quest shows in the quest window (its objectives, its row).
--   Abandoning, last, in the warning color.
--   The foot strip: Settings, and the screen's lock and Edit Mode (Shy.HUD writes those two).
-- What belongs to the whole quest window (the group quests, the Errands list, the other tracker) is in the header's
-- menu (HeadMenu), not in a quest's. An errand's row has the Errands list too: it is where errands are switched.
-- The words are ns.SAY's (ShyQuest.lua): the same action has the same name in every menu, hint and button.
-- A row that toggles names what a click does now ("Hide objectives", then "Show objectives"). A row that can do
-- nothing is left out. A row is one line: what it changes is at its right end (entry:SetDetail). A tooltip is only
-- for what the row can't say (how to get back something that leaves the menu).
-- A file that adds a switch to the Errands list registers it through ns.CardSwitch(section, write) (ShyQuest.lua).

-- A glyph on a menu row's rail (UI.MenuGlyph's sheet), so each entry is known at a glance.
local function Glyph(name)
	return UI.MenuGlyph(name, C.dim)
end

-- An entry with its glyph.
local function Row(root, text, glyph, click)
	local entry = root:CreateButton(text, click)
	entry:SetIcon(Glyph(glyph))
	return entry
end

-- The glyph in a menu's header for each kind of stop. Any other kind is a place on your route.
local HEAD_GLYPH = { guide = "guide", errand = "errands", way = "point", fly = "route", quest = "log" }

-- Writes a menu's header: a glyph in your color, the name, and a line of facts under it (`facts` may be nil). No
-- distance: the row the menu opens from shows it.
local function Head(root, name, glyph, facts)
	local title = root:CreateTitle(name)
	title:SetIcon(UI.MenuGlyph(glyph, Shy.Theme.Accent))
	if facts and facts ~= "" then title:SetSub(facts) end
	return title
end

-- Adds a fact to the end of a header's line of facts. (A menu holds no row that only says something.)
function ns.HeadFact(title, words)
	if not (title and words) then return end
	local sub = title.item and title.item.sub
	title:SetSub(type(sub) == "string" and sub ~= "" and (sub .. ". " .. words) or words)
end

-- A stop's zone for a header.
local function Whereabouts(stop)
	if not stop then return nil end
	return stop.map and W.MapName(stop.map) or nil
end

-- The stop on your route that is for a quest in your log, or nil.
function ns.QuestStop(id)
	for _, stop in ipairs(R.stops) do
		if stop.kind == "goal" or stop.kind == "turnin" or stop.kind == "pickup" then
			for _, action in ipairs(stop.actions) do
				if action.id == id then return stop end
			end
		end
	end
	return nil
end

-- The header of a menu about one quest: its level, and the zone of its stop on your route. `stop` may be nil.
function ns.QuestHead(root, id, title, stop)
	local quest = D.Quest(id)
	local zone = Whereabouts(stop)
	local level = quest and quest.level and ("Level " .. quest.level) or nil
	return Head(root, title, HEAD_GLYPH.quest, level and zone and (level .. ", " .. zone) or level or zone)
end

-- A quest in the log the game says needs a group: its suggested group size, else 0.
local function GroupSize(id)
	if not (id and L.Has(id)) then return 0 end
	local ok, n = pcall(C_QuestLog.GetSuggestedGroupSize, id)
	if not ok or type(n) ~= "number" or issecretvalue(n) then return 0 end
	return n
end
ns.GroupSize = GroupSize

-- Where a stop is, as its map shares it, for the pin that ends a chat line.
local function Spot(stop)
	if stop and stop.map and stop.x then return stop.map, stop.x / 10000, stop.y / 10000 end
end

-- The line that asks for help with a quest, then the pin. Alone you look for a group: "LFG [The Defias
-- Brotherhood] in Westfall". In one you look for more, as many as the quest's group still lacks: "LF2M ...".
local function HelpLine(id, title, stop)
	local link = GetQuestLink and GetQuestLink(id) or ("[" .. title .. "]")
	local zone = stop and stop.map and W.MapName(stop.map)
	local ask = "LFG "
	if IsInGroup() then
		local lacks = GroupSize(id) - GetNumGroupMembers()
		ask = lacks > 0 and ("LF%dM "):format(lacks) or "LFM "
	end
	local words = ask .. link
	if zone then words = words .. " in " .. zone end
	return words
end

-- Why a quest in the log is hard, said under its help: one the game says needs a group, or one levels above
-- you (HELP.above or more). nil when it isn't.
-- (paged, none: QuestActions' opts for a caller that passes true or nothing.)
local HELP = { above = 3, paged = { page = true }, none = {} }
-- The chat a call for help is sent to first: the one you used last, while you are in it. nil: none remembered.
function HELP.Chat()
	for _, chat in ipairs(UI.Chats and UI.Chats() or HELP.none) do
		if chat.key == T.db.help.chat then return chat.label end
	end
end
local function Hard(id)
	local n = GroupSize(id)
	if n > 1 then return ("Needs a group of %d"):format(n) end
	local quest = L.Has(id) and D.Quest(id)
	local over = quest and quest.level and quest.level - UnitLevel("player") or 0
	if over >= HELP.above then return ("%d levels above you"):format(over) end
end
ns.HardQuest = Hard

-- Help with a quest: a submenu of the chats you are in. Each row sends the line through a secure button. The chat
-- you used last is first (T.db.help.chat), and the row names it at its right end. The line ends in the family's
-- mark. With ShyGroup loaded, a second row finds a group for the quest. The row stays one line: at its right end
-- a hard quest says why it is hard ("needs a group of 3"), and any other quest names the chat used last.
-- `named`: the rows name the quest, for a menu that holds several quests.
local function HelpMenu(root, id, title, stop, named)
	local tell = UI.TellMenu(root, named and ("Ask for help with " .. title) or "Ask for help",
		function() return HelpLine(id, title, stop) end, function() return Spot(stop) end,
		{ usual = T.db.help.chat, remember = function(key) T.db.help.chat = key end, tag = true })
	tell:SetIcon(Glyph("help"))
	-- (In a fight the game sends no chat for an addon. UI.TellMenu greys the row and says so.)
	if not UI.ChatLocked() then
		local hard, chat = Hard(id), HELP.Chat()
		if hard then
			tell:SetDetail(hard:sub(1, 1):lower() .. hard:sub(2))
		elseif chat then
			tell:SetDetail(chat)
		end
	end
	if Shy.addons.Group then
		Row(root, named and ("Find a group for " .. title) or "Find a group", "group", function() ns.RecruitFor(id, title, stop) end)
	end
end

-- A quest you haven't taken yet: with ShyGroup loaded, a row that finds a group for it before you pick it up.
local function FindGroupFor(root, id, title, stop)
	if not Shy.addons.Group then return end
	Row(root, "Find a group for " .. title, "group", function() ns.RecruitFor(id, title, stop) end)
end

-- Opens a quest's page: in the Quests window beside ShyMaps' map while that is the map you use (LogRows.lua,
-- T:QuestPage), else the game's map at its quest log. `stop`: the route's stop it was opened from, for a quest
-- that is not in your log yet. Returns true when something opened.
local function OpenQuest(id, objective, stop)
	if T.QuestPage and T:QuestPage(id, objective, stop) then return true end
	if not L.Has(id) then return false end
	QuestMapFrame_OpenToQuestDetails(id)
	return true
end
ns.OpenQuest = OpenQuest

-- The rows of one quest in your log, written into `root`: straight under the menu's header when the row is that
-- quest, or into the quest's own submenu. In order: what you came for (its page, where it is, help, sharing),
-- then "On your screen" (how it shows in the quest window), then abandoning it, last and in the warning color.
-- opts (each optional; true is the same as { page = true }):
--   page    the menu was opened on the quest's own page or list row, so there is no "Quest details" row
--   lead    no row above takes you anywhere, so "Quest details" is the menu's main action
--   show    { on = bool, click = fn }: the caller's own way to light the quest on the map
--   place   function(root): the caller's row about the place (sending it to someone)
local function QuestActions(root, id, title, stop, opts)
	local SAY = ns.SAY
	if type(opts) ~= "table" then opts = opts and HELP.paged or HELP.none end
	if not opts.page then
		local details = Row(root, SAY.details, "log", function() OpenQuest(id) end)
		if opts.lead then details:SetPrimary() end
	end
	-- Lit on the map, with no route to it. The map opens where it is. The same row lets go of it.
	local show = opts.show
	if not show and ns.ShowQuest and ns.QuestShown then
		show = { on = ns.QuestShown(id), click = function() ns.ShowQuest(id) end }
	end
	if show then Row(root, show.on and SAY.unmap or SAY.map, "point", show.click) end
	HelpMenu(root, id, title, stop, false)
	-- The game shares a quest with a group only, and for an addon only out of a fight. Alone there is no row.
	if C_QuestLog.IsPushableQuest(id) and IsInGroup() then
		local fight = InCombatLockdown()
		local share = Row(root, SAY.share, "share", function()
			if not InCombatLockdown() then QuestUtil.ShareQuest(id) end
		end)
		share:SetEnabled(not fight)
		share:SetDetail(fight and "after the fight" or "with your group")
	end
	if opts.place then opts.place(root) end

	root:CreateSection("On your screen")
	-- Its objective lines hidden in the quest window, its name kept. For this character, until shown again.
	local goals = #(L.Goals(id) or HELP.none)
	local folded = ns.Folded(id)
	if goals > 0 or folded then
		local fold = Row(root, folded and SAY.goals or SAY.ungoals, "shows", function()
			ns.char.folded = ns.char.folded or {}
			ns.char.folded[id] = not ns.Folded(id) or nil
			ZONE.lines.folds = ZONE.lines.folds + 1
			ns.Recount()
		end)
		if folded and goals > 0 then fold:SetDetail(("%d hidden"):format(goals)) end
	end
	-- The game's quest watch: on, the quest has a row in the quest window and the tracker. Off, it is counted
	-- under its zone and stays in your quest log, where the same row brings it back.
	if C_QuestLog.GetQuestWatchType(id) ~= nil then
		Row(root, SAY.unscreen, "track", function() C_QuestLog.RemoveQuestWatch(id) end):SetDetail("stays in your quest log")
	else
		Row(root, SAY.screen, "track", function() C_QuestLog.AddQuestWatch(id) end)
	end
	root:CreateDivider()
	-- (The game asks before it abandons a quest, so the row doesn't ask again.)
	Row(root, SAY.abandon, "abandon", function() QuestMapQuestOptions_AbandonQuest(id) end):SetDanger()
end

ns.QuestActions = QuestActions

local function QuestMenu(root, id, title, stop)
	local quest = Row(root, title, "log")
	QuestActions(quest, id, title, stop)
	return quest
end

-- The rows for the quests of a stop. A quest is written once, however many of the stop's lines are for it (a step
-- may both work a quest and hand it in).
--   One quest in your log: its rows go straight under the menu's header (QuestActions with `opts`). Returns true.
--   Several: each quest is a row with its own submenu. Two that share a name show their level. A hard quest
--   (Hard: it needs a group, or is levels above you) also has its help as a row of the menu itself.
-- `heading`: the name the menu's header already shows, so the quest is not named twice.
local function QuestMenus(root, stop, heading, opts)
	local seen, named, twice = {}, {}, {}
	local quests = {}
	for _, action in ipairs(stop.actions) do
		if action.id and not seen[action.id] then
			seen[action.id] = true
			quests[#quests + 1] = action
			if named[action.title] then twice[action.title] = true end
			named[action.title] = true
		end
	end
	local one = #quests == 1 and quests[1]
	if one and one.kind ~= "pickup" and L.Has(one.id) then
		if heading ~= one.title then root:CreateSection(one.title) end
		QuestActions(root, one.id, one.title, stop, opts)
		return true
	end
	for _, action in ipairs(quests) do
		if action.kind ~= "pickup" and Hard(action.id) then HelpMenu(root, action.id, action.title, stop, true) end
	end
	for _, action in ipairs(quests) do
		local entry
		if action.kind == "pickup" then
			if stop.kind ~= "guide" then
				FindGroupFor(root, action.id, action.title, stop)
				entry = Row(root, "Never suggest " .. action.title, "hide", function() ns.HideQuest(action.id, action.title) end)
				entry:SetTooltip("Bring it back in Settings, under Hidden quests.")
			end
		elseif L.Has(action.id) then
			entry = QuestMenu(root, action.id, action.title, stop)
		elseif stop.kind ~= "guide" then
			entry = Row(root, ns.SAY.details .. ": " .. action.title, "log", function() OpenQuest(action.id) end)
		end
		if entry and twice[action.title] then
			local quest = D.Quest(action.id)
			if quest and quest.level then entry:SetDetail("level " .. quest.level) end
		end
	end
end

-- The quests in the log the game says need a group, by name, each with the route's stop for it (for the
-- pin and the zone in a line asking for help).
local function GroupQuests()
	local out = {}
	for id, entry in pairs(L.entries or {}) do
		if type(id) == "number" and GroupSize(id) > 1 then
			local stop
			for _, each in ipairs(R.stops) do
				for _, action in ipairs(each.actions or {}) do
					if action.id == id and each.map then stop = stop or each end
				end
			end
			out[#out + 1] = { id = id, title = entry.title or D.Name("quests", id) or ("Quest " .. id), stop = stop }
		end
	end
	table.sort(out, function(a, b) return a.title < b.title end)
	return out
end

-- What a row's section is headed: the step's number, else what the route calls the stop.
local function Heading(stop)
	if stop.kind == "guide" then
		local number = stop.view and stop.view.number
		return number and ("Step " .. number) or "This step"
	end
	local ok, title = pcall(R.Describe, stop)
	return ok and type(title) == "string" and title or nil
end

-- The words for taking an errand or a guide step (ns.TakeStop does it), or nil when there is nothing to take.
-- An errand leads only when you take it. A guide step the route does not lead with can be taken to go first.
--   nil for an errand: it can't wait (urgent), you asked for it (yours), or it is on the way already
--   nil for a step: it leads already
-- Taken already, the words are the way back (ns.SAY.untake). Something made where you stand (stop.make) has no
-- place to be taken to: it is made (ns.MakeNow).
function ns.TakeHint(stop)
	local SAY = ns.SAY
	if stop and stop.kind == "guide" and not stop.offered then
		if stop.taken then return SAY.untake end
		local heading = R.Heading()
		local leads = heading and heading.kind == "guide" and heading.view.step.index == stop.view.step.index
			and heading.view.guide == stop.view.guide
		if leads then return nil end
		return stop.map and SAY.take or SAY.now
	end
	if not (stop and stop.kind == "errand") or stop.urgent or stop.yours then return nil end
	if stop.make then return SAY.now end
	if stop.route and stop.soon and R.errandLed ~= stop.errand then return nil end
	if stop.taken then return SAY.untake end
	if stop.short or stop.risky then return stop.map and SAY.takeAnyway or nil end
	return stop.map and SAY.take or SAY.now
end

-- The way back from whatever leads you off your guide's order, for the card's header, the one place it stands: its
-- words, and what a press does. Your route goes first (it leads first), then the steps you took, then a dungeon run
-- or a quest chain (Run.lua). nil: nothing to go back from. A stop another addon leads you to (ns.Plan.Lead) goes
-- back alone, and the button rests in its color (the third value).
function ns.WayBack()
	local plan = ns.Plan and ns.Plan.List and ns.Plan.List()
	local own = plan and plan[1] and plan[1].owner and plan[1]
	if own then
		local words = plan[2] and "Back to your route" or ns.Following() and "Back to guide" or "Back to zone"
		return words, function() ns.Plan.LetGo(own.id, "back") end, Shy.Theme.SIGN[own.ink]
	end
	if plan and plan[1] then return ns.Following() and "Back to guide" or "Back to zone", ns.Plan.Clear end
	if R.StepTaken() then return "Back to guide", R.LetGoTaken end
	if ns.Run and ns.Run.Doing() then return ns.Run.BackWords(true), ns.Run.Stop end
	return nil
end

-- The guide steps you took are done in your order. With two or more taken, a taken step's menu moves it in that
-- order, or drops them all ("Back to guide", the same words as the header's way back).
function ns.TakenMenu(root, stop)
	local SAY = ns.SAY
	local at, of = R.TakenAt(stop.view.step.index, stop.view.guide)
	if not at or of < 2 then return end
	if at > 1 then
		Row(root, SAY.top, "first", function() R.MoveTaken(stop, true) end)
		Row(root, SAY.up, "route", function() R.MoveTaken(stop, -1) end)
	end
	if at < of then Row(root, SAY.down, "later", function() R.MoveTaken(stop, 1) end) end
	Row(root, "Back to guide", "back", R.LetGoTaken):SetDetail(("drops all %d you picked"):format(of))
end

-- The game's own professions window can make a recipe now: open on its profession, its list built, yours.
local function CanCraft(spell)
	if not C_TradeSkillUI.IsTradeSkillReady() or C_TradeSkillUI.IsDataSourceChanging() then return false end
	if C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsTradeSkillGuild() or C_TradeSkillUI.IsNPCCrafting() then return false end
	local info = C_TradeSkillUI.GetChildProfessionInfo()
	if not info or info.professionID == 0 then info = C_TradeSkillUI.GetBaseProfessionInfo() end
	return info ~= nil and info.professionID ~= 0 and C_TradeSkillUI.IsRecipeInSkillLine(spell, info.professionID) == true
end

-- The spell in your spellbook that opens profession `skill` (a skill line), or nil.
local function Opener(skill)
	for _, index in pairs({ GetProfessions() }) do
		local _, _, _, _, spells, offset, line = GetProfessionInfo(index)
		if line == skill and (spells or 0) > 0 then
			local info = C_SpellBook.GetSpellBookItemInfo(offset + 1, Enum.SpellBookSpellBank.Player)
			return info and info.spellID or nil
		end
	end
end

-- What a crafting errand asks for (stop.make: { spell, count, skill }), from a click. Opening a profession is a
-- cast, the game's alone to make: while the recipe's profession is shut, the row's click is a secure one casting
-- the spell that opens it (ns.MakeOver, ns.MakeEntry), and this follows it. ShySkin's window then shows the recipe
-- with the count set once it's listed, and Create is the one press left. With the profession open, the recipe is
-- shown at once, and with `start` the making begins in this click. Nothing in a fight.
function ns.MakeNow(make, start)
	if not make or InCombatLockdown() then return end
	local skin = Shy.addons.Skin
	if skin and skin.Make and skin:Make(make.spell, make.count, start) then return end
	-- The game's own window: it can't be told the recipe, but it makes them from this click.
	if start and CanCraft(make.spell) then
		local count = math.min(make.count, C_TradeSkillUI.GetCraftableCount(make.spell) or 0)
		if count > 0 then C_TradeSkillUI.CraftRecipe(make.spell, count) end
	end
end

-- The spell to cast first for a crafting errand: its profession's, while that is shut. Nil once it's open.
local function MakeCast(make)
	if CanCraft(make.spell) then return nil end
	return Opener(make.skill)
end

-- A crafting errand's card row (stop.over): while its profession is shut, the secure key over the row (Spec.lua)
-- casts the spell that opens it, then the recipe is asked for.
function ns.MakeOver(row, make, errand)
	local spec, cast = ns.Spec, MakeCast(make)
	if spec and spec.KeyOver then
		spec.KeyOver(row, nil, errand, cast == nil, cast, function() ns.MakeNow(make) end)
	end
end

-- A menu entry that makes them: the same cast first while the profession is shut, then they're made as it opens.
function ns.MakeEntry(entry, make)
	local cast = not InCombatLockdown() and MakeCast(make)
	if cast then entry:SetSecure({ type = "spell", spell = cast }, function() ns.MakeNow(make, true) end) end
end

-- What the hint above says, done: the errand or the step leads, or lets go. Something made where you stand is made.
function ns.TakeStop(stop)
	if stop.make then
		ns.MakeNow(stop.make, true)
	elseif stop.kind == "guide" then
		R.TakeStep(stop, not stop.taken)
	else
		R.Take(stop, not stop.taken)
	end
end

-- The menu of one stop of your route: a quest, a guide step, an errand, a place you picked, a zone to go to.
-- The header names the stop as the quest window does. Under the name: a guide step says which step it is, and any
-- stop says its zone. No distance: the row shows it.
-- Then, by kind:
--   a quest or a zone   being taken there (or a line saying you are headed there already), the quest's rows
--   a guide step        being taken there, marking it done, skipping it, its dungeon, its links, its quests' rows
--   an errand           being taken there, the errand's own rows ("Not now"), turning it off
--   a place you picked  the rows Plan.lua writes for it (stop.menu)
-- The row about the place (sending it to someone) comes after what you do with the stop, and before
-- "On your screen" and "Abandon quest" where the stop is one quest.
local function StopMenu(root, stop)
	if not stop or stop.sample then return end
	local SAY = ns.SAY
	-- The row about the place itself: sending it to someone. Written once: among the quest's rows where the stop is
	-- one quest, else last. (No row asks which floor the place is on: the route works that out itself, W.Prefer.)
	local placed = false
	local function Place(into)
		placed = true
		if stop.map and stop.x and ns.ShareMenu then ns.ShareMenu(into, stop) end
	end
	local heading = Heading(stop)
	local title
	if heading then
		local zone = Whereabouts(stop)
		local step
		if stop.kind == "guide" then
			-- (The quest window names a step's row by who or what it is for. The step's number is a fact under it.)
			local ok, title = pcall(R.Describe, stop)
			step, heading = heading, ok and type(title) == "string" and title or heading
			if step == heading then step = nil end
			-- A long header is cut by the menu, so it is kept short (ns.Long): the name alone is the header, and
			-- the verb and the qualifier go to the facts line before the step's number.
			local verb, name, tail = ns.Long.Split(heading)
			if verb then
				heading = name
				local does = tail and ("%s (%s)"):format(verb, tail) or verb
				step = step and (does .. ", " .. step) or does
			end
		end
		title = Head(root, heading, HEAD_GLYPH[stop.kind] or "point", step and zone and (step .. ", " .. zone) or step or zone)
	end
	-- (There is no row that only points the arrow: the arrow and both maps follow your route. To change where you
	-- go, change the route: take a step or an errand, be taken to a quest, mark a step done or skip it.)
	if stop.kind == "guide" then
		local index = stop.view.step.index
		local take = ns.TakeHint(stop)
		local taking = take ~= nil and not stop.taken
		if take then
			local entry = Row(root, take, stop.taken and "back" or "route", function() ns.TakeStop(stop) end)
			if taking then entry:SetPrimary() end
		end
		if stop.taken then ns.TakenMenu(root, stop) end
		-- (With nothing to take, marking the step done is the menu's main action.)
		local done = Row(root, SAY.done, "done", function() G.MarkDone(index, true, stop.view.guide) end)
		if not taking then done:SetPrimary() end
		Row(root, SAY.skip, "skip", function() G.Skip(index, stop.view.guide) end)
		-- A quest the step has you accept that its giver does not offer. The giver's quest list drops it by itself
		-- (GuideTalk.lua). An object with nothing to give opens no list, so this row drops the quest and every step
		-- for it. The quest's name is in the hover: a step may accept more than one.
		for _, line in ipairs(stop.view.lines or {}) do
			if line.command == "accept" and line.id and not line.done and not line.dropped and ns.NotOffered then
				Row(root, "Not offered", "skip", function() ns.NotOffered(line.id) end)
					:SetTooltip(("Skip %s and its steps."):format(D.Name("quests", line.id) or "this quest"))
			end
		end
		-- A dungeon step: ShyGroup can recruit for it, and it can be put off until you're ready.
		local dungeon = ns.Detour(G.Dungeon(index, stop.view.guide))
		if ns.CanRecruit(dungeon) then
			Row(root, "Find a group for " .. dungeon.name, "group", function() ns.Recruit(dungeon) end)
		else
			-- Out in the world, a group for each quest the step has you pick up, listed under its zone.
			for _, line in ipairs(stop.view.lines or {}) do
				if line.command == "accept" and line.id and not line.done and not line.dropped and not L.Has(line.id) then
					FindGroupFor(root, line.id, D.Name("quests", line.id) or ("Quest " .. line.id), stop)
				end
			end
		end
		-- During a dungeon run (Run.lua), any of its steps leads back to your guide instead.
		if G.current and G.current.run and ns.Run then
			Row(root, ns.Run.BackWords(), "back", ns.Run.Stop)
		elseif dungeon then
			local later = Row(root, "Put off " .. dungeon.name, "later")
			for _, pick in ipairs(ns.LaterChoices(dungeon)) do
				later:CreateButton(pick.text, function() ns.SnoozeFor(dungeon, pick.key) end)
			end
			later:CreateButton("For good: skip its quests", function() ns.Snooze(dungeon, "off") end)
				:SetTooltip("Turn it back on in Settings, under Dungeon quests.")
		end
		for _, link in ipairs(stop.view.links or {}) do
			Row(root, "Copy the link: " .. link.text, "link", function() UI.ShowCopyBox("A link from your guide", link.url) end)
		end
		-- (What the step has you buy at auction: farm it instead, or buy it after all. Stock.lua.)
		if ns.Stock then ns.Stock.StopMenu(root, stop) end
		QuestMenus(root, stop, heading, { place = Place })
	elseif stop.kind == "errand" or stop.kind == "way" then
		-- An errand leads only when you take it. A place you picked has no row here: Plan.lua writes its own.
		local take = ns.TakeHint(stop)
		if take then
			local entry = Row(root, take, (stop.make and "action") or (stop.taken and "back") or "route", function() ns.TakeStop(stop) end)
			if not stop.taken then entry:SetPrimary() end
			if stop.make then ns.MakeEntry(entry, stop.make) end
			-- (Short of the gold for it: you can still go, and the row says what you lack before you walk there.)
			if stop.short then
				entry:SetDetail(("you're %s short"):format(UI.Money(stop.short, false, 11)))
			elseif stop.risky and not stop.taken then
				entry:SetDetail(("level %d mobs there"):format(stop.risky))
			end
		end
		-- The errand's own rows: putting it off ("Not now"), another vendor, what it asks for.
		if stop.menu then stop.menu(root) end
		Place(root)
		-- Off for this character, until it is ticked again in the Errands list, which is in this same menu.
		if stop.kind == "errand" and R.CanHush(stop.errand) then
			Row(root, SAY.off, "hide", function() R.Hush(stop.errand, true) end)
				:SetTooltip("Turn it back on under Errands, in this menu.")
		end
		-- What the stop wants last, after a divider: a row that can't be undone (Plan.lua's "Clear my route").
		if stop.menuEnd then
			root:CreateDivider()
			stop.menuEnd(root)
		end
	elseif stop.kind ~= "fly" then
		-- A quest's stop, or a zone to go to. The stop that leads already has nothing to take (R.Go would only
		-- point the arrow where it points): the header's facts say so, and the quest's page is the main action.
		local going = R.Going(stop)
		if going == "heading" then
			ns.HeadFact(title, SAY.heading)
		elseif going == "mine" then
			Row(root, SAY.untake, "back", function() R.Go(stop) end)
		else
			Row(root, SAY.take, "route", function() R.Go(stop) end):SetPrimary()
		end
		if ns.Stock then ns.Stock.StopMenu(root, stop) end
		QuestMenus(root, stop, heading, { place = Place, lead = going ~= nil })
	end
	if not placed then Place(root) end
	-- What another addon adds for a place (Shy.PlaceLines), last, under a divider of its own.
	local lines = Shy.PlaceLines
	if lines and lines.Any() and stop.map and stop.x then
		local first = stop.actions and stop.actions[1]
		lines.Write(root, { map = stop.map, x = stop.x / 10000, y = stop.y / 10000, title = heading or stop.title,
			quest = first and type(first.id) == "number" and first.id or nil })
	end
end
ns.StopMenu = StopMenu

-- The switches other files registered for one section (ns.CardSwitch). pcall: one file's error must
-- not break the menu. keptOnly: only those that still act without levelling help.
local function Switches(root, section, keptOnly)
	for _, switch in ipairs(ns.cardSwitches or {}) do
		if switch.section == section and (switch.kept or not keptOnly) then
			local ok, err = pcall(switch.write, root)
			if not ok then geterrorhandler()(err) end
		end
	end
end

-- The Errands row: every errand as a checkbox, in a submenu. The row says at its right end how many are on.
-- The list is grouped by where the errand happens, so one is found by what it is:
--   "For your quests"   stops for the quests you have (quest items in the bank, class quests)
--   "On the way"        stops worth making as you travel (the hearthstone, a new flight path)
--   "In town"           trainers, vendors, the bank
--   "Advice"            what the quest window suggests without sending you anywhere (talents, what to drop)
--   "You turned these off"   the errands turned off from their own row's menu (Route.lua), to tick back on
-- Each checkbox is registered by the file that owns it (ns.CardSwitch): its label is the stop, its detail when it
-- is offered. Without levelling help only the switches that still act are listed (keptOnly), and all the advice.
-- A section with no checkbox has no heading: the menu leaves out a heading with nothing under it.
-- (The table and the two functions are fields of ns, not locals: this file is near the game's limit of 200
-- top-level locals.)
ns.ERRAND_SECTIONS = {
	{ id = "quests", title = "For your quests" },
	{ id = "way", title = "On the way" },
	{ id = "town", title = "In town" },
	{ id = "advice", title = "Advice", always = true },
	{ id = "off", title = "You turned these off" },
}
function ns.ErrandsRow(root)
	local levelling = ns.Levelling()
	local errands = root:CreateButton("Errands")
	-- (A count is the row's value, as on every menu of the family: "Errands  12 of 13".)
	errands:SetValue(function(item) return ("%d of %d"):format(UI.MenuTicked(item)) end)
	errands:SetTooltip(levelling and "Stops suggested beside your quests: trainers, vendors, flight paths. Untick one and it's no longer suggested."
		or "Stops suggested beside your quests: your bank, the mailbox. Untick one and it's no longer suggested.")
	errands:SetIcon(Glyph("errands"))
	for _, section in ipairs(ns.ERRAND_SECTIONS) do
		errands:CreateSection(section.title)
		Switches(errands, section.id, not (levelling or section.always))
	end
	return errands
end

-- (No Settings, lock, Edit Mode, reset or on/off row is written here: Shy.HUD writes those into every piece's
-- menu, after the piece's own rows.)

-- What belongs to the whole quest window, for its header's menu: the quests in your log that need a group (help
-- with any of them, without finding its row), then the Errands list.
-- (Nothing here for the guide: following one is the Zone, Guide, Dungeon switch, and picking one is the guide's name.)
local function CardMenu(root)
	local groups = GroupQuests()
	if #groups > 0 then
		local menu = root:CreateButton("Group quests")
		menu:SetDetail(#groups == 1 and groups[1].title or (#groups .. " in your log"))
		menu:SetIcon(Glyph("group"))
		for _, quest in ipairs(groups) do QuestMenu(menu, quest.id, quest.title, quest.stop) end
	end
	ns.ErrandsRow(root)
end

-- The header's tools it has no room for (UI.HeadTools), by name: the notes' count with them while only it is left
-- out. Each is back in the header once there is room.
local function LeftOut(root)
	local any = false
	for _, tool in ipairs(card and card.tools or {}) do
		local say = tool.say
		if type(say) == "function" then say = say() end
		if (tool.roomless or tool.cut) and say and tool.can ~= false then
			local entry = root:CreateButton(say, tool.click)
			if tool.glyphName then entry:SetIcon(Glyph(tool.glyphName)) end
			any = true
		end
	end
	if any then root:CreateDivider() end
end

-- The header's right-click, on the quest window's own header and on ShyDock's deck while it holds the window:
-- the header tools that have no room, the switch to the other tracker (ns.SwapMenu), then what belongs to the
-- whole window (CardMenu).
local function HeadMenu(root)
	LeftOut(root)
	ns.SwapMenu(root)
	CardMenu(root)
end

-- A row's right-click: the row's stop and nothing else. An errand's row adds the Errands list, since that is
-- where errands are switched. With no stop to write (an empty window), the menu is the whole window's.
local function RowMenu(root, row)
	local stop = row.stop
	if not stop or stop.sample then
		CardMenu(root)
		return
	end
	StopMenu(root, stop)
	if stop.kind == "errand" then
		root:CreateSection("All errands")
		ns.ErrandsRow(root)
	end
end

-- For GuideButtons.lua: its secure buttons can't be the card's children, so it needs the card's box,
-- whether it is shown, and room under the lead's head (card.dock). CARD_HEAD is how far under the
-- box's top that room starts, kept current by every fill and every scroll; CARD_DOCK_LEFT is where it
-- starts across. CARD_GUTTER is where the step's items stack, down the rail under the dial: across, the
-- rail's middle; down, under the dial's foot from the room's top.
ns.CARD_WIDTH, ns.CARD_PAD, ns.CARD_HEAD, ns.CARD_DOCK_LEFT = WIDTH, PAD, STRIP + 6 + LEAD_HEAD, GUTTER
ns.CARD_GUTTER = { x = RAIL, y = DIAL + 8 - LEAD_HEAD }
function ns.CardBox() return box, box ~= nil and Shown() end
-- The stretch of the box the card's body shows: its top under the box's, and its height (nil: none shows).
function ns.CardView()
	if not card then return nil end
	return card:View()
end
-- Whether the on-screen card leads with the route's first stop (not another a filter put there).
-- (Folded away, in the deck or alone, nothing leads: the guide's buttons go with the rows.)
function ns.CardLeads() return card ~= nil and card.leads ~= false and ns.char.questsShut ~= true end

function ns.CardWidth() return card and card:GetWidth() or WIDTH end

-- (laid: the card has just laid itself out, at a new width: only what follows a fill.)
local function Fill(laid)
	-- Folded away it is its header alone: nothing to size, so no handles to size it by. Folding is said before it is
	-- laid, so the grip doesn't put its open size back on it; opening after, so its handles fit the size it opens to.
	local folded = box and ns.char.questsShut == true and not card.docked
	if folded then Shy.HUD.Folded(box, true) end
	if not laid then card:Fill(R.stops) end
	ns.CARD_HEAD = card:DockHead()
	-- Folded away it is its header alone: nothing to size, so no handles to size it by.
	if box then Shy.HUD.Folded(box, ns.char.questsShut == true and not card.docked) end
	if box and not folded then Shy.HUD.Folded(box, false) end
	-- GuideButtons.lua's strip is placed by hand: it goes where the card now has room for it.
	local buttons = ns.GuideButtons
	if buttons and buttons.Stand then buttons.Stand() end
end

-- height: the strip's block under the lead's head. rooms: what each group of chips takes under its count on the
-- lead, by its task ({ tall, names }; `said` is all of them as one text, to tell a change by). gutter: how far
-- under the block's top the items stacked under the dial reach (0: none). A card that was laid in a fight, round
-- chips that could not be moved (card.fought), is laid again whatever these say.
function ns.SetCardDock(height, rooms, said, gutter)
	gutter = gutter or 0
	if not card or (card.dock == height and card.roomsSaid == said and card.gutter == gutter and not card.fought) then return end
	card.dock, card.rooms, card.roomsSaid, card.gutter, card.fought = height, rooms, said, gutter, nil
	Fill()
end

-- For GuideButtons.lua: the counts the lead shows, by their tasks (G.TaskKey), and where the room under each one
-- starts, under the strip's top.
function ns.CardClaims() return card and card.claims or nil end
function ns.CardSlots() return card and card.slots or nil end
-- For a count whose one creature's chip lies over its line: the line's height, and where the mark goes across,
-- from where the room starts (its slot is the line's top).
function ns.CardSpans() return card and card.spans or nil end

-- The card folded away (ns.char.questsShut), or open again.
function ns.CollapseQuests(shut)
	ns.char.questsShut = shut and true or false
	ns.Apply()
end

function ns.ApplyCard()
	if not box then return end
	Fill()
	Shy.HUD.Update(box)
end

-- The card's own place, while nothing else arranges the screen (ShyDock's deck takes it once its console is in
-- use): under the minimap, where the game's tracker stands. Under the map's panel where ShySkin draws one (its
-- square map is taller than the game's), a seam off it, and left of a bar standing down the screen's edge there.
local OWN = { x = -40, y = -230, seam = 4, bars = { "bar4", "bar5" } }

-- A game frame's left, bottom, right and top on the screen, in UIParent units; nil while it is off the screen. The
-- game may keep a frame's place or whether it shows to itself for a while (a fight): it stands where it was last
-- read then, not gone. (frame -> { left, bottom, right, top, on }, filled in place.)
local read = setmetatable({}, { __mode = "k" })
local function LastRead(bar)
	local seen = read[bar]
	if not (seen and seen.on) then return nil end
	return seen[1], seen[2], seen[3], seen[4]
end
-- always: read it hidden too.
local function BarEdges(bar, always)
	local visible = always or bar:IsVisible()
	if issecretvalue(visible) then return LastRead(bar) end
	if not visible then
		if read[bar] then read[bar].on = false end
		return nil
	end
	local left, bottom, right, top = UI.ScreenRect(bar, true)
	if not left then return LastRead(bar) end
	local seen = read[bar] or {}
	read[bar] = seen
	seen[1], seen[2], seen[3], seen[4] = left, bottom, right, top
	seen.on = true
	return seen[1], seen[2], seen[3], seen[4]
end

-- Returns its point, and whether side bars stand under the map there (it stands beside them then). wide: the piece's
-- width on the screen. live: by the map where it stands now, not at its home. (Our tracker stands at the same place:
-- Objectives.lua.)
function ns.QuestHome(wide, live)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local right, top = sw + OWN.x, sh + OWN.y
	local skin = Shy.addons.Skin
	local left, bottom, panelRight
	if skin and skin.MinimapPanel then left, bottom, panelRight = skin:MinimapPanel(not live) end
	if left then
		right, top = panelRight, bottom - OWN.seam
	elseif MinimapCluster then
		-- (The game's own minimap: right under its home, its right edge on the map's, where the game hangs its tracker.)
		left, bottom, panelRight = BarEdges(MinimapCluster)
		if left then
			local dx, dy = 0, 0
			if not live then dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(MinimapCluster)) end
			right, top = panelRight + dx, bottom + dy - OWN.seam
		end
	end
	-- Info bars docked under the map stand between it and the quests: the quests start under them.
	if left and MinimapCluster then top = top - Shy.HUD.Stacked(Shy.HUD.Adopted(MinimapCluster), "BOTTOM") end
	-- (ShyDock stands a bar in a housing that reaches past its sides.)
	local reach = Shy.Console.Reach() or 0
	-- A side bar down the screen's edge it would lie on (under its top, across its width): the card no longer fits under
	-- the map, so it stands beside the bars, a seam off the outermost one in, its top on theirs: one group with them,
	-- not a box hung in the air under the map. (beside: the bars' left and top so far.)
	local besideLeft, besideTop
	for _, id in ipairs(OWN.bars) do
		local bar = Shy.Bars.Get(id)
		local left, bottom, barRight, barTop
		-- By whether the bar is switched on, not whether it shows now: a vehicle hiding it never moves the card.
		if bar and bar.frame and Shy.Bars.Stands(id) then left, bottom, barRight, barTop = BarEdges(bar.frame, true) end
		if left and bottom < top and left - reach < right and barRight > right - wide then
			besideLeft = math.min(besideLeft or left, left)
			besideTop = math.max(besideTop or barTop, barTop)
		end
	end
	if besideLeft then
		right = besideLeft - reach - OWN.seam
		-- (Its top on the bars' to the pixel, though the seam it keeps under the map is lost: bars flush under the map
		-- put it one seam low. Only the map itself stops it: never over the map's foot.)
		local mapFoot = left and top + OWN.seam
		top = besideTop + reach
		if mapFoot then top = math.min(top, mapFoot) end
	end
	return { "TOPRIGHT", "TOPRIGHT", right - sw, top - sh }, besideLeft ~= nil
end

local function OwnHome(live)
	return ns.QuestHome(box and box:GetWidth() * box:GetScale() or WIDTH, live)
end

-- Whether side bars stand under the map where it stands now (the card beside them, true) or not (docked under the
-- map, false); nil until first looked at. Looked at only with its home (Rehome), when the map, a bar or the layout
-- changes: the HUD places the card each time it changes size, and a look then could catch a bar a moment away and
-- dock the card over it, with nothing to take it back. True when it changed.
local seat = {}
local function Decide()
	local _, beside = OwnHome(true)
	if seat.beside == beside then return false end
	local was = seat.beside
	seat.beside = beside
	return was ~= nil
end

-- The card at its own place again: the map's panel or a bar may have come, gone or moved. Nothing while the deck
-- holds it, and nothing is set that already stands. Docked under the map or beside the bars as they stand now.
local function Rehome()
	if not box then return end
	local turned = Decide()
	if card and card.docked then return end
	if not Shy.Console.Active() then
		local point = OwnHome()
		local was = box.defaultPoint
		if not (was and was[1] == point[1] and was[2] == point[2] and math.abs(was[3] - point[3]) < 0.5 and math.abs(was[4] - point[4]) < 0.5) then
			Shy.HUD.SetHome(box, point)
			return
		end
	end
	if turned then Shy.HUD.Apply(box) end
end

function ns.SetupCard()
	-- The card is sized as every flowing piece is: Shy.HUD's grip sizes the box as you drag, holds what lies opposite
	-- the handle still and keeps the size with its place ("Reset size" gives it up). The card lays itself out at the
	-- box's size (Flowed). Until you size it, it is as tall as its first four items need (card.few, measured once),
	-- never past its share of the screen (card.room), and that is the size it is made at (Laid). Sized, it is as tall
	-- as you made it: what it can't hold scrolls. In ShyDock's deck it is sized the same: the deck is as wide as it.
	-- (settle: seconds after you come in before its first few items are measured, the route built by then)
	local SIZE = { least = 230, most = 520, short = 120, past = 5, share = 0.5, room = 240, settle = 5 }
	local least = { SIZE.least, SIZE.short }   -- what the grip sizes it down to (less while it holds less: Laid)
	local given            -- the width ShyDock's deck gives it, while it stands in it
	local flown            -- the size the grip last gave the box (w, h: its own units)
	local sizing = false   -- a handle of its own is dragged: the grip has its size
	local worn = false     -- the height it may reach, as it was last laid out for
	local wornSized        -- whether that height was yours (Most) or its share of the screen
	local capped           -- the most height a layout gives it, in UIParent units (nil: none)
	local function Kept()
		local hud = Shy.core and Shy.core.db and Shy.core.db.hud
		return hud and hud[box.id]
	end
	local function Wide()
		if sizing and flown then return flown.w end
		if card.docked and given then return given end
		local kept = Kept()
		return kept and kept.w or WIDTH
	end
	-- The height you give it: as you drag, or the one you kept. None: as tall as its quests need.
	local function Most()
		if sizing then return flown and flown.h end
		local kept = Kept()
		return kept and kept.h or nil
	end
	-- The most it reaches left to itself: its share of the screen, in the box's own units.
	local function Share()
		local scale = box:GetEffectiveScale()
		local screen = UIParent:GetHeight() * UIParent:GetEffectiveScale() / (scale > 0 and scale or 1)
		return math.max(SIZE.room, math.floor(screen * SIZE.share + 0.5))
	end
	-- Returns a height cut to the room a layout gives it (box.room), in the box's own units.
	local function Capped(tall)
		if not capped then return tall end
		local scale = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		return math.min(tall, math.max(SIZE.short, math.floor(capped / (scale > 0 and scale or 1) + 0.5)))
	end
	-- The size it should have, put on: laid out again only when it changed.
	local function Wear()
		if not card then return end
		local wide, most = Wide(), Most()
		local room, sized = Capped(most or Share()), most ~= nil
		local fit = math.abs(card:GetWidth() - wide) >= 0.5
		if not fit and room == worn and sized == wornSized then return end
		worn, wornSized = room, sized
		if fit then card:Fit(wide) end
		Fill(fit)
	end
	-- The grip gave the box a size (a drag, a kept size put on, "Reset size"): the card lays itself out at it.
	local function Flowed(_, w, h)
		flown = { w = w, h = h }
		Wear()
		-- (In the deck, and folded away to its header, the box is the card's size: the deck seats it. Not while a handle
		-- sizes it: the grip has its size then, and the card lays itself out at it.)
		if box.folded or (card.docked and not sizing) then Shy.HUD.Resize(box, card:GetWidth(), card:GetHeight()) end
	end
	-- The card laid out (card:Fill): unsized, standing alone, that is the size it is made at. The grip puts it on,
	-- or the size you kept. Never while you drag: the grip has its size then.
	local function Laid(w, h)
		if card and not box.folded then least[2] = card.least or math.min(SIZE.short, h) end
		if sizing then return end
		if not card or card.docked or box.folded or not Shy.HUD.Made then
			Shy.HUD.Resize(box, w, h)
			return
		end
		Shy.HUD.Made(box, WIDTH, h)
	end

	-- What it docks under: the map's panel. Nothing while the deck holds it, nor while side bars stand under the map
	-- where it stands: it would lie over them. It stands at its own place then, beside the bars, its top on theirs.
	-- (The menu docks under it in turn.)
	local function DockHost()
		if card and card.docked then return nil end
		if seat.beside == nil then Decide() end
		if seat.beside then return nil end
		return MinimapCluster and Shy.HUD.Adopted(MinimapCluster) or nil
	end

	box = Shy.HUD.Create({
		id = "shyquest",
		group = "screen",
		title = "Quests",
		width = WIDTH,
		height = 120,
		-- Under the minimap, where the game's tracker stands (OwnHome)
		point = (OwnHome()),
		shown = Shown,
		-- Its options' "Show the quest window".
		switch = {
			get = function() return T.db.card.shown ~= false end,
			set = function(on)
				T.db.card.shown = on
				ns.Apply()
				if ns.RefreshOptions then ns.RefreshOptions() end
			end,
			hint = "Your next step and your quests",
		},
		hang = true,   -- grows downward, so the heading stays put
		-- Docked under the map, a seam off: it moves with it, its size its own. The menu docks under it.
		dock = { to = DockHost, side = "BOTTOM", label = "Under the map" },
		host = true,
		-- ShyDock's deck: the card is the quests, its header the deck's, and this folds it away, or opens it again.
		toggle = {
			label = "Quests",
			caret = true,
			tip = ns.QUESTS_TIP,
			onText = "Fold the quests away",
			offText = "Open the quests",
			get = function() return ns.char.questsShut ~= true end,
			-- (In the deck only while the quest window is on: Simple stands in the deck's seat, not in it.)
			wanted = function() return T.db.card.shown ~= false end,
			menu = HeadMenu,   -- (the deck's header stands for the card's: its right-click too)
			set = function(on) ns.CollapseQuests(not on) end,
		},
		-- ShyDock's column says how wide it is while it stands in it (own: no longer; it wears its own again).
		fit = function(_, w, own)
			given = not own and w or nil
			Wear()
		end,
		-- In ShyDock's deck the column draws the panel, so the card's own is hidden; the pager
		-- moves into the deck's header.
		docked = function(_, on)
			if on and Shy.Console.Present() then
				card:Dock(true, Shy.Console.DeckHeader())
			else
				card:Dock(on)
			end
			Wear()
			ns.CARD_HEAD = card:DockHead()
			-- Its handles stand on whichever housing it wears now.
			local grip = Shy.HUD.Grip and Shy.HUD.Grip(box)
			if grip then grip:Follow() end
		end,
	})
	-- Its own place follows the map's panel and the bars at the screen's edge: looked at again once the screen has
	-- laid out, and whenever a layout, the screen's size or a bar changes.
	local due = false
	local rehome = Shy.Clocked("card: its own place", function()
		due = false
		Rehome()
	end)
	local function RehomeSoon()
		if due then return end
		due = true
		C_Timer.After(0.5, rehome)
	end
	local placer = CreateFrame("Frame")
	-- (After a fight too: what the game kept to itself in it can be read again.)
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
		"PLAYER_REGEN_ENABLED" }) do
		placer:RegisterEvent(event)
	end
	Shy.Entered(placer)
	placer:SetScript("OnEvent", function(_, event)
		if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then Wear() end
		RehomeSoon()
	end)
	-- A bar turned on or off, shown or hidden by anything, or laid anew.
	Shy:On("SHY_BARS", function(what)
		if what.shown or what.grid or what.list then RehomeSoon() end
	end)
	-- A side bar moved by you.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if not (moved and moved.foreign) then return end
		for _, id in ipairs(OWN.bars) do
			local bar = Shy.Bars.Get(id)
			if bar and bar.frame == moved.foreign then return RehomeSoon() end
		end
	end)
	Shy:On("SHY_HUD_LAYOUT", RehomeSoon)
	-- (The gamepad picked up or put down: its screen has no side bars.)
	Shy:On("SHY_PAD_SCREEN", RehomeSoon)
	-- (An info bar docked under the map or gone from there.)
	Shy:On("SHY_HUD_STACK", function(host)
		if host and MinimapCluster and host == Shy.HUD.Adopted(MinimapCluster) then RehomeSoon() end
	end)
	-- (The map's panel came, went or moved: restyled, or put back. Sized or carried, at once: late, it trails the map.)
	Shy:On("SHY_MINIMAP_PLACED", function()
		if Shy.HUD.InHand() or not InCombatLockdown() then Rehome() else RehomeSoon() end
	end)
	-- The card keeps watch while the HUD is faded: the next step stays readable.
	local immersion = Shy.Immersion
	if immersion and immersion.Watch then immersion.Watch("quest", box) end
	-- The XP strip right-clicks like a row; Shift-click shares, as in ShyXP.
	ns.XP.onStrip = function(owner, strip)
		if owner ~= card then return end
		ns.HudMenu(box, strip, function(root) RowMenu(root, strip) end, strip)
		strip:HookScript("OnMouseUp", function(_, button)
			if button == "LeftButton" and IsShiftKeyDown() and not Shy.HUD.WasDragged(box) then ns.XP.Share() end
		end)
	end
	card = ns.CreateCard(box, Laid)
	card.fold:SetBox(box)   -- (let go of low on the screen it opens upward: the caret says so while folded)
	card:SetPoint("TOPLEFT")
	card.refill = Fill
	-- card.manage(frame, menu, row): a child frame opens the quest window's menu. Only the header drags the window.
	--   menu  function(root): the frame's own rows. nil: the first row's menu.
	--   row   the whole row the frame is part of: the menu opens from that row (ns.HudMenu). A frame with no menu
	--         of its own opens the first row's menu, so its row is the first row unless another is given.
	--         false: no row (a tool of the header), the menu opens at the mouse.
	card.wasDragged = function() return Shy.HUD.WasDragged(box) end
	card.manage = function(frame, menu, row)
		if row == nil and not menu then
			row = function()
				local first = card.first
				return first.stop ~= nil and first:IsShown() and first or nil
			end
		end
		ns.HudMenu(box, frame, function(root)
			-- Its own rows, or the first row's menu.
			if menu then
				menu(root)
			else
				RowMenu(root, card.first)
			end
		end, row or nil)
	end
	Shy.HUD.Manage(box, card.titlebar, HeadMenu)
	if ns.GuideList then ns.GuideList.Create(card) end
	-- The height the card may reach. The height you made it (Most), wherever it stands: in ShyDock's deck what is
	-- under it moves down. Until you size it, its first few items (Body), up to its share of the screen.
	-- Once you size it, it is as tall as you made it, however little it holds.
	card.sized = function() return Most() ~= nil end
	card.room = function()
		return Capped(Most() or Share())
	end
	-- A layout says how tall it may be where it places it (UIParent units; nil: no limit of the layout's).
	box.room = function(tall)
		if capped == tall then return end
		capped = tall
		Wear()
	end
	-- In a fight the guide's buttons can't follow the body as it scrolls: while they are up then, it holds still.
	card.held = function()
		local buttons = ns.GuideButtons
		return InCombatLockdown() and buttons ~= nil and buttons.Up ~= nil and buttons.Up()
	end
	-- Scrolled: they follow it (out of a fight).
	card.scrolled = function()
		ns.CARD_HEAD = card:DockHead()
		local buttons = ns.GuideButtons
		if buttons and buttons.Follow then buttons.Follow() end
	end
	-- Its first few items, measured once and kept for the character (card.few): taken once the route has settled
	-- after you come in, and again when a theme or layout is put on, the pieces are put back (a preset, setup) or
	-- a size of yours is given up. Until then the card keeps to its first few as they stand (Body). A size you gave
	-- it stands over all of it.
	card.few = ns.char.cardFew
	local function Keep()
		if card.few or Most() or not card.fourth then return end
		card.few = card.fourth
		ns.char.cardFew = card.few
	end
	local measuring, settled = false, false
	local function Measure()
		-- (While you come in, the theme and the pieces are put on as they were: the measure kept stands.)
		if not settled then return end
		card.few, ns.char.cardFew = nil, nil
		if measuring or Most() then return end
		measuring = true
		C_Timer.After(0, function()
			measuring = false
			if Most() then return end
			Fill()
			Keep()
		end)
	end
	Shy:On("SHY_THEME", Measure)
	Shy:On("SHY_HUD_PLACES", Measure)
	local settling = CreateFrame("Frame")
	settling:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(settling)
	settling:SetScript("OnEvent", function()
		settled = false
		C_Timer.After(SIZE.settle, function()
			settled = true
			Keep()
		end)
	end)
	Wear()
	-- Held by its foot's corners and every side (the top's corners stay small: the header's tools stand there),
	-- a side a little past its edge, where nothing else is clicked.
	if Shy.HUD.Grip then
		Shy.HUD.Grip(box, {
			over = card, flow = Flowed, min = least, max = { SIZE.most }, corners = "foot", past = SIZE.past,
			tip = "Drag to make your quests wider or taller.",
		})
		-- One of its handles in your hand: the grip has its size until you let go.
		Shy:On("SHY_HUD_MOVING", function(moving)
			if moving == box and Shy.HUD.Sizing() then sizing = true end
		end)
		Shy:On("SHY_HUD_MOVED", function(moved)
			if moved ~= box or not sizing then return end
			sizing = false
			Wear()
		end)
		-- Placed again (a reset, another layout, "Reset size"): the size kept for it now. A size of yours given up:
		-- its first few items are measured again.
		local had = Most() ~= nil
		hooksecurefunc(Shy.HUD, "Apply", function(placed)
			if placed ~= box then return end
			local has = Most() ~= nil
			if had and not has then Measure() end
			had = has
			Wear()
		end)
	end

	-- Every right click opens its menu from the whole row pressed (ns.HudMenu's `row`), never from the small frame
	-- that took the click. A click on the window's empty space (under the rows, between them) opens the first
	-- row's menu, so it opens from the first row: the row held down shows what the menu is about. With no first
	-- row to show (an empty window) the function returns nil, and the window's own menu opens at the mouse.
	-- The tools above the rows and the headings between them are not rows (false): their menu opens at the mouse.
	ns.HudMenu(box, card, function(root) RowMenu(root, card.first) end, function()
		local first = card.first
		return first.stop ~= nil and first:IsShown() and first or nil
	end)
	for _, link in pairs(card.first.links) do card.manage(link) end
	card.manage(card.undo, nil, false)
	card.manage(card.steps, nil, false)
	card.manage(card.find, nil, false)
	card.manage(card.pick, nil, false)
	card.manage(card.first.way)
	for _, fold in ipairs(card.folds) do card.manage(fold, nil, false) end
	for _, notice in ipairs(card.notices) do card.manage(notice, nil, false) end
	for _, row in ipairs(card.rows) do
		ns.HudMenu(box, row, function(root) RowMenu(root, row) end, row)
		row:SetScript("OnEnter", function(self)
			self.over = true
			ns.CardLit.Row(self)
			-- CardHover.lua if loaded and it has a form for the stop, else Tips.lua's lines.
			if self.stop and not (ns.CardHover and ns.CardHover.Show(self, self.stop, card)) then Tips.ShowStop(self, self.stop) end
			-- Pins.lua draws the route to this row's stop on the open world map.
			local from = debugprofilestop()
			if self.stop and ns.RevealWay then ns.RevealWay(self.stop) end
			-- An errand whose click must be the game's own lays a button of its own over the row (Spec.lua).
			if self.stop and self.stop.over then self.stop.over(self) end
			Shy.Clock("card: a row's way lit on the map, its own button laid"):Lap(debugprofilestop() - from)
		end)
		row:SetScript("OnLeave", function(self)
			self.over = false
			ns.CardLit.Row(self)
			if ns.CardHover then ns.CardHover.Hide(self) end
			if ns.RevealWay then ns.RevealWay(nil) end
		end)
		-- A click on a quest in your log opens the map with its page beside it, flown to its ground (ns.OpenQuest:
		-- the Quests window's page, T:QuestPage); on a stop with an objective of its own, to that objective's ground.
		-- Else it toggles the pin on the row's hover (CardHover.Pin); a stop with no hover (a zone) is headed for
		-- instead. An errand with a click of its own keeps it, and is told the row (a menu it opens opens from the
		-- row). With the chat box open, a Shift-click writes the stop's quest into it.
		row:HookScript("OnMouseUp", function(self, button)
			local stop = self.stop
			if button ~= "LeftButton" or not stop or Shy.HUD.WasDragged(box) then return end
			local quest = stop.actions[1] and L.Has(stop.actions[1].id) and stop.actions[1].id
			local opens = ns.OpensQuest(stop)
			if quest and ChatFrameUtil.TryInsertQuestLinkForQuestID(quest) then
				return
			elseif opens and ns.OpenQuest and ns.OpenQuest(opens, stop.kind == "goal" and stop.objective or nil, stop) then
				return
			elseif stop.kind == "errand" and stop.click then
				stop.click(self)
			elseif not (ns.CardHover and ns.CardHover.Pin(self, stop, card)) then
				R.Go(stop)
			end
		end)
	end
	-- The gamepad: View reaches the card from the world, onto its first step. The card's own right-click covers it
	-- whole, so the pad passes over the card itself and stops on its rows, links and tools.
	local ui = Shy.UI
	if ui.PadPiece then
		ui.PadSkip(card, true)
		-- (Its marks at the foot you see: the deck's column while docked there.)
		ui.PadPiece(box, { foot = function() return card.column end, first = function()
			for _, row in ipairs(card.rows) do
				if row.stop and row:IsVisible() then return row end
			end
			local way = card.first.way
			return way and way:IsVisible() and way or nil
		end })
	end

	-- A quest's count moved and the route did not (a kill, a drop that is not the last). The rows are
	-- written again from the log; the stops are not chosen again.
	-- (Once a frame however many ask: a kill's count, its XP and its loot come in the same frame.)
	local function RunRecount()
		ns.recountSoon = false
		for card in pairs(ns.cards) do
			if card.all then card:Recount() end
		end
	end
	function ns.Recount()
		if ns.recountSoon then return end
		ns.recountSoon = true
		C_Timer.After(0, RunRecount)
	end

	ns.OnRoute(function(rebuilt, measuredOrChanges)
		if rebuilt then
			local tracked = TrackedText()
			-- (A few later stops changed: only their rows are written again, card:Restop.)
			if measuredOrChanges and tracked == card.tracked and (measuredOrChanges.same or card:Restop(measuredOrChanges)) then
				card:Measure()
			else
				card.tracked = tracked
				Fill()
			end
			Shy.HUD.Update(box)
		elseif measuredOrChanges ~= false then
			card:Measure()
		end
	end, true)

	-- The quests tracked changed (by you, or the tracker arranging them): the rows are written again where what
	-- the card shows of them did. The route stands. (Once a frame, however many came.)
	local watchSoon = false
	local function Watched()
		watchSoon = false
		local tracked = TrackedText()
		if tracked == card.tracked then return end
		card.tracked = tracked
		Fill()
		Shy.HUD.Update(box)
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
	events:SetScript("OnEvent", function(_, event)
		if event ~= "QUEST_WATCH_LIST_CHANGED" then return Shy.HUD.Update(box) end
		if watchSoon then return end
		watchSoon = true
		C_Timer.After(0, Watched)
	end)
end

-- The options preview: the live route if there is one, else the sample.
function ns.FillPreview(preview)
	preview:Fill(#R.stops > 0 and R.stops or Sample())
end
