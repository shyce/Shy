-- The quest window: your guide and tracked quests as one route. The code calls it the "card".
--
-- ns.CreateCard builds one, for the screen or as a preview. Only the on-screen card has card.list (the guide's steps)
-- and card.manage (menus and dragging). ns.SetupCard makes the on-screen one and its box.
--
-- From the top:
--   header     the title (a click folds the window) and the tools
--   controls   Zone | Guide | Dungeon, and the filter
--   body       scrolls: the lead (your current stop, with the dial and arrow), later stops, the guide's next places
--              and steps (GuideWindow.lua), then a line for each zone with the rest of your quests
--   under it   creatures ShyScanner watches for, errands (the "tray"), and ShyXP's strip
--
-- The "rail" is the line down the left that joins the stops. A stop's mark on it is its "node".
--
-- "Dressed" means the look restyles quest trackers (ZONE.Dress). Headings, counts and row heights then come from it.
--
-- Lay places everything. It runs often, so each piece remembers what it last showed (said, was) and skips the same
-- again. The secure buttons on the lead are GuideButtons.lua's. They can't be children of the card or move in combat.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide, ns.Tips
local B, UI = Shy.Brand, Shy.UI
local C = UI.colors

local WIDTH, PAD = Shy.HUD.COLUMN, 10
local GUTTER, RAIL = 46, 23          -- x of the text, and of the rail's middle
local STRIP = UI.HEAD.piece.line - 2 -- the card's title bar, inside its border
local DIAL, DIAL_ART = 36, 44        -- the lead's ring, and the size of its art
local WAY = 18                       -- the arrow in the dial
local PIN, MARK = 24, 22             -- a numbered pin, and a plain mark
local ASIDE = 22                     -- the mark beside a note or a countdown
-- The badge on a pin: its size, and how far below the pin's middle. DIAL_TAG: its offset right and down on the dial.
local TAG, PIN_TAG_Y, DIAL_TAG = ns.TAG.size * PIN, ns.TAG.y * PIN, 13
local PIN_SEAT = 14                  -- a pin's middle, below its row's top
local MARK_SEAT = 10                -- a mark's middle, in a row with only a title
local BARE_ROW = 24                  -- an errand's row in the tray
local HERE = 32                      -- the picture that replaces the dial once you're on the lead's ground
local LEAD_HEAD = 33                 -- the lead's title and caption. GuideButtons.lua's buttons go under it
local ROW_HEAD = 16                  -- a later stop's title
local LINE = 13                      -- a line with a count
local LETTER = 14                    -- an objective's letter disc
local UNIT, UNIT_UNDER = 27, 13      -- a two-line objective on the lead, and its second line's offset
local UNIT_AIR = 4                   -- space above the first one
local BAR, BAR_TALL = 34, 3          -- a count's progress bar
local RIGHT = { size = UI.TYPE.note, worth = UI.TYPE.tiny }   -- text size at a line's right: a count, and a turn-in's XP
local MINE = { from = 0.20, to = 0.03 }   -- opacity of the wash on a stop you picked, left and right
-- Sizes and limits. Also holds functions and state, because CreateCard is at Lua's limit of 60 upvalues.
--   row        a notice, and the least height of a stop
--   height     a zone's line. gap: space under an open zone's last quest
--   switch     least width of Zone | Guide | Dungeon. filter: spare width the filter box needs past its hint
--   runLines   lines a stop may show in Dungeon mode
--   mark       space for the raid mark before a count that has a target button over it
--   taken      extra rows for guide steps you took, past MAX_GUIDE
--   lead       the most lines for its caption, and what each extra line of title or caption adds
local ZONE = { row = 22, height = 32, gap = 4, controls = 28, switch = 150, filter = 20, runLines = 24, mark = 18, taken = 6,
	lead = { lines = 2, title = 17, caption = 11 },
	opening = 4,    -- items shown before you resize the window. The rest scrolls
	restop = 4,     -- the most changed stops card:Restop rewrites without a full layout
	watch = { most = 4, row = 32 } }   -- creatures watched for
ZONE.PART = "tracker"
-- The look's restyling of quest trackers, or nil.
function ZONE.Dress() return UI.Dressed(ZONE.PART) end
-- Styles a font string for its role: "head" (the lead's title), "stop", "quest", "section", or nil for other text.
function ZONE.Letter(fs, role) return UI.DressLetter(fs, ZONE.PART, role) end
local PLATE, PLATE_AIR = 34, 5      -- the countdown's box, and the space above and below it
local PLATE_IN = 7                   -- its text, from the right edge
local CLOCK_ROOM = 34                -- the least width for its clock
local SIGN_ROOM = 34                 -- a note's text, after its mark
local LINE_MID = 7                   -- the middle of a 12-point line, below its top
local MAX_ROWS = 6                   -- the "Steps listed" setting's maximum
-- Rows on top of that setting:
local MAX_ZONES = 3                  -- suggested zones
local MAX_GUIDE = 4                  -- active guide steps
local MAX_AHEAD = 3                  -- the guide's next places
local MAX_TRACKED = 8                -- tracked quests
local MAX_ERRANDS = 4                -- errands in the tray
local MAX_LINES = 8                  -- lines of the lead
local ROW_LINES = 5                  -- lines of a later stop
local MAX_FOLDS = 12                 -- zone lines
local MAX_NOTICES = 2                -- quests waiting for a click (ns.QuestPopups)
local PAGER = UI.HEAD_TOOL.size      -- a header tool's height
local DOT = "|TInterface\\AddOns\\ShyQuest\\Media\\Dot:0:0:0:0:64:64:0:64:0:64:%d:%d:%d|t "
local ARROW = "|TInterface\\AddOns\\ShyQuest\\Media\\Arrow:0:0:0:0:40:40:0:40:0:40:%d:%d:%d|t "   -- before the task you aimed at

local function Dot(color)
	return DOT:format(math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255))
end
local ARRIVED = 8                    -- yards: no arrow when this close

ns.cards = {}

function ns.Bullet(line)
	if line.done then return Dot(C.good) end
	-- A task only the player can mark done.
	if line.manual then return Dot(C.alert) end
	if line.mark == "pickup" then return UI.Wrap(C.alert, "!") .. " " end
	if line.mark == "turnin" then return UI.Wrap(C.alert, "?") .. " " end
	if line.mark == "goal" then return Dot(ns.ToneColor(ns.LineTone(line))) end
	return ""
end

-- Made-up stops for ns.FillPreview.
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

-- Returns a stop's title and its lines of text.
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

local function LevelText(level)
	if not level or level <= 0 then return "" end
	local color = GetQuestDifficultyColor(level)
	return ("|cff%02x%02x%02x%d|r"):format(math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
		math.floor(color.b * 255 + 0.5), level)
end
ns.LevelText = LevelText

-- The filter

-- Parses what was typed (lower case) with Shy.Search: words in any order, "a phrase", -word, a|b.
ZONE.terms = { said = false, list = {} }
function ZONE.Terms(words)
	if ZONE.terms.said ~= words then
		ZONE.terms.said = words
		ZONE.terms.list = Shy.Search.Parse(words).terms
	end
	return ZONE.terms.list
end

-- Text for matching: no escape codes, lower case, no apostrophes ("Sharptalon's" is "sharptalons").
function ZONE.Plain(text)
	return (UI.PlainText(text):lower():gsub("'", ""))
end

-- Finds `alt` at the start of a word. Returns its first and last position, or nil.
function ZONE.At(plain, alt, from)
	local pos = from or 1
	while true do
		local a, b = plain:find(alt, pos, true)
		if not a then return nil end
		if a == 1 or not plain:sub(a - 1, a - 1):find("[%w\128-\255]") then return a, b end
		pos = a + 1
	end
end

-- Second try for a filter that matches nothing as typed: allows typos in words of 4 letters or more (Shy.Search).
-- Texts(item): returns its texts, as strings. Returns the items that match every word, as a set, or nil without any.
function ZONE.Close(words, items, Texts)
	local terms = ZONE.Terms(words)
	if #terms == 0 or #items == 0 then return nil end
	local index, fields = Shy.Search.New(), {}
	for i, item in ipairs(items) do
		wipe(fields)
		for n, text in ipairs(Texts(item)) do fields[n] = { ZONE.Plain(text) } end
		index:Add(i, fields)
	end
	local close
	for _, term in ipairs(terms) do
		if term.neg then return nil end
		local hits = {}
		for _, alt in ipairs(term.alts) do
			for _, i in ipairs((index:Find(alt))) do hits[items[i]] = true end
		end
		for item in pairs(close or {}) do
			if not hits[item] then close[item] = nil end
		end
		close = close or hits
	end
	return next(close) and close or nil
end
ns.FilterTerms, ns.FilterPlain, ns.FilterClose = ZONE.Terms, ZONE.Plain, ZONE.Close

-- The texts of a stop the filter searches: { where, text, plain } each. where: what the card calls it ("quest text").
-- Text you can see on the card comes first.
function ZONE.Texts(stop)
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
	return texts
end

-- The stops that match with typos allowed (ZONE.Close). Quest text is left out, since its many words match too easily.
function ZONE.Typos(words, stops)
	return ZONE.Close(words, stops, function(stop)
		local out = {}
		for _, each in ipairs(ZONE.Texts(stop)) do
			if each.where ~= "quest text" then out[#out + 1] = each.text end
		end
		return out
	end)
end

-- Returns nil unless the stop matches every word typed, else { where, text } of the first text that matched.
function ZONE.Find(stop, words)
	local texts = ZONE.Texts(stop)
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
	-- Only -words were typed.
	if not asked then hit = texts[1] end
	return hit and { where = hit.where, text = hit.text } or nil
end

-- Colors the filter's words in `text`: the first match of each, or all of them with `every`. Skips over escape codes.
-- Prefers a match at the start of a word. Returns the text, and whether anything matched.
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
			i = i + 1           -- dropped, as in ZONE.Plain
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
ns.LightWords = ZONE.Light

-- Cuts `text` to a few words around the first match: "...waits at the tram for his brother...". nil: no match.
-- before, after: letters kept on each side.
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
	-- Move both ends to a space.
	if a > 1 then a = (flat:find(" ", a, true) or a) + 1 end
	if a > from then a = from end
	if b < #flat then b = (flat:sub(1, b):match(".*() ") or b + 1) - 1 end
	if b < to then b = to end
	local snip = flat:sub(a, b)
	snip = (a > 1 and "..." or "") .. snip .. (b < #flat and "..." or "")
	return (ZONE.Light(snip, words))
end

-- Returns a stop's title and lines with the filter's words colored. If the match isn't in the `most` lines shown, adds
-- a line on top with a snippet of it.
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

-- A zone's second line: "3 quests, levels 12-15".
function ZONE.Sub(zone)
	local text = zone.quests .. (zone.quests == 1 and " quest" or " quests")
	if zone.low then
		text = text .. "  \194\183  " .. (zone.low == zone.high and "level " .. LevelText(zone.low)
			or "levels " .. LevelText(zone.low) .. "-" .. LevelText(zone.high))
	end
	return text
end

-- Reads the count of a guide step's line. A quest objective returns goal, nil, nil, index. An item to collect returns
-- nil, have, need. Anything else returns nil.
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

-- The small text under a count on the lead: who to kill for it, and the guide's side note, such as that it's a trade
-- good you can buy.
-- `fold` is the guide's note, from G.Folds. The names are left out when the stop's title (`title`, lower case) has
-- them, or when each has a target button there (`room`, from GuideButtons.lua).
-- With room.over the button covers the count's line and shows no name, so the name stays unless `text` has it.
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

-- Cuts `lines` to `most`. The last one then sums up the rest: "Also Oslow's Toolbox, Token of Thievery and 2 more".
-- On the lead its tooltip lists them all. Never leaves a quest's name (cap) with nothing under it.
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
	out[#out + 1] = { text = text, color = C.dim, tip = { "Also in this step", nil, rows } }
	return out
end

-- An objective's text without its "3/8", which goes at the right.
local function Counted(text)
	text = (text or ""):gsub("^%s*%d+/%d+%s+", ""):gsub("%s*:%s*%d+/%d+%s*$", "")
	return text
end

-- A quest's name above its counts, in capitals. `plain` is for looks that keep the quest log's spelling.
local function Cap(title, level)
	return { cap = true, text = title:upper() .. "  " .. LevelText(level), plain = title .. "  " .. LevelText(level) }
end

-- The creature or object an objective comes from, by our data. For one the route has no place for (a finished one).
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

-- Whether you're standing where an objective of the lead is done. stop.also lists others done on the same ground.
local function OnIt(stop, id, index)
	if not (stop and stop.among and stop.actions and stop.actions[1] and stop.actions[1].id == id) then return false end
	if stop.objective == index then return true end
	for _, each in ipairs(stop.also or {}) do
		if each.objective == index then return true end
	end
	return false
end

-- Adds the lines for a quest with several objectives, each with its letter from ns.Objectives (`all`).
-- On the lead (`whole`) each has a second line: where it comes from, and how far. Sorted by here, nearest, finished.
-- Later rows keep the quest's order, finished ones last.
local function Objectives(out, id, all, whole, stop)
	local where = whole and R.Objectives and R.Objectives(id) or {}
	local list = {}
	for index, goal in ipairs((L.entries[id] or {}).goals or {}) do
		local one = all[index]
		if one and goal.text and goal.text ~= "" then
			local counted = goal.need > 0
			local at = where[index] or {}
			-- OnIt is the fallback for an objective whose source isn't known.
			local here = not goal.finished and (at.here or (at.source == nil and OnIt(stop, id, index)))
			local entry = { text = Counted(goal.text), have = counted and goal.have or nil, need = counted and goal.need or nil,
				done = goal.finished, color = goal.finished and C.dim or C.text, letter = one, unit = whole or nil,
				objective = { id = id, index = index } }
			if whole then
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

-- Adds the lines for a quest's objectives.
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

-- The R.watched creatures the card lists. None on a preview.
function ZONE.watch.Of(card, all)
	local out = {}
	if not card.manage or (all[1] and all[1].sample) then return out end
	for _, stop in ipairs(R.watched) do
		if #out < ZONE.watch.most and (not card.filter or ZONE.Find(stop, card.filter)) then out[#out + 1] = stop end
	end
	return out
end

-- The heading between two stops: text, true for only a line, or nil.
function ZONE.Said(after, prior)
	local before = prior.kind
	-- The guide's steps start with only a line. The header already shows the step count.
	local guided = after.kind == "guide" and not after.here and (before ~= "guide" or prior.here) and not after.side
	return (after.kind == "zone" and before ~= "zone" and "WHERE NEXT")
		or (after.kind == "way" and before ~= "way" and before ~= "fly" and "YOUR ROUTE")
		or (after.aside == "pinned" and prior.aside ~= "pinned" and "TRACKED BY YOU")
		or (guided and true)
		or (after.kind == "guide" and after.side and not after.here and (before ~= "guide" or prior.here or not prior.side)
			and "ALONG THE WAY")
end

-- Returns the guide's main step, or nil, and the row the rail ends at. The main step isn't always the lead: a side step
-- or a nearby quest can come first.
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

-- One string of what the card shows besides the route: tracked quests, quests waiting for a click, watched creatures.
-- When it changes, the card needs a new fill even if the route is the same.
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

-- Returns whether a stop is for a quest in the log, and whether one of its quests is tracked.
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

-- Whether you tracked one of a stop's quests yourself (Tracker.lua, ns.char.watch).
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

-- Whether you hid a quest's objectives on the card, from its menu.
function ns.Folded(id)
	return ns.char ~= nil and ns.char.folded ~= nil and ns.char.folded[id] == true
end

-- The map ID of the zone you're in. Fold uses the same IDs as keys.
function ns.CardHere()
	local where = C_Map.GetBestMapForUnit("player")
	return where and Zone(where) or nil
end

-- Whether zone mode ignores every quest of a stop (gray and unfinished: L.Ignored).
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

-- Returns the key and name of the zone line a stop goes under. Without a map, both are the quest log's heading.
local function Fold(stop)
	if stop.map then
		local zone = Zone(stop.map)
		return zone, W.MapName(zone) or "Elsewhere"
	end
	local entry = stop.actions[1] and L.entries[stop.actions[1].id]
	local name = entry and entry.header or "Elsewhere"
	return name, name
end

-- The cache of rows' lines

-- kept: by stop. A row's lines are reused until something they depend on changes (see Of).
-- ahead: by step index, for the guide's next places, whose stops are new tables each build. AHEAD: its size limit.
-- loose: set while writing lines that also depend on something Of doesn't check. Those aren't cached.
-- made: how many rows were written.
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

-- Returns the lines under a stop's title.
--   whole   it's the lead, which shows more
--   here    the caption already says you're on its ground
--   rooms   the lead's target buttons, by task (ns.SetCardDock)
--   bare    leave out ZONE.Notes
-- A line is a table. The fields that aren't clear by name:
--   cap         a quest's name, above its counts
--   task        the guide task a click aims the route at. asked: it's aimed there now
--   number      the guide task, for the target buttons under it
--   failed      the ID of a failed quest. A click abandons it
--   unit        one of several objectives, on two lines (sub, where)
--   note        from ZONE.Notes. The countdown goes above these
--   tip         { title, text, rows } for a tooltip
local function Lines(stop, whole, here, rooms, bare)
	local out, handIns = {}, {}
	local broken = false     -- one of its quests failed
	if stop.view then
		local capped
		-- The guide's "Kill X for Y" above "Y: 0/1" is dropped: ZONE.Under shows X under the count instead. It stays
		-- when the line below has no count.
		local folds, skip = G.Folds(stop.view.lines)
		for index, note in ipairs(stop.view.lines) do
			if skip[note] then
				local goal, _, need = ZONE.Tally(stop.view.lines[index + 1])
				if not (goal or need) then skip[note] = nil end
			end
		end
		-- stop.said: the name of a further step at the same place (see the end of this block).
		local title = (stop.said or Describe(stop)):lower()
		-- The title as shown, without its verb. ns.Long.Step uses it to avoid repeating the name.
		local named = ns.Long.Name(stop.said or Describe(stop)):lower()
		local function Under(line, goal)
			if not whole then return nil end
			local buy = ns.Stock and ns.Stock.Under(goal, not goal and line.command == "collect" and line.id or nil)
			-- Auction prices can change at any time.
			if buy then ZONE.lines.loose = true end
			return buy or ZONE.Under(folds[line], title, rooms and rooms[G.TaskKey(stop.view, line.number)], line.text)
		end
		for _, line in ipairs(stop.view.lines) do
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
			local goal, have, need, index = ZONE.Tally(line)
			if skip[line] then
				-- See the top of this block.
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
				-- A note can have a distance in yards (`near`). Later rows show it only within that.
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
		-- A place can have several steps (Pins.lua). Dungeon mode lists them all. Otherwise only the first shows.
		if stop.views and #stop.views > 1 and R.Running() then
			for v = 2, #stop.views do
				local view = stop.views[v]
				out[#out + 1] = { cap = true, text = (view.who or ("Step " .. (view.number or v))):upper() }
				for _, entry in ipairs(Lines({ kind = stop.kind, view = view, actions = view.actions or {}, said = view.who or "" }, false)) do
					-- The target buttons are for the leading step only.
					entry.number = nil
					out[#out + 1] = entry
				end
			end
		end
		if not whole then return out end
		if broken then out[#out + 1] = { text = "Click the failed quest to abandon it", color = C.alert } end
		if stop.manual then out[#out + 1] = { text = "Click when done", color = C.dim } end
		if stop.here then out[#out + 1] = { text = "Do it while you're here", color = C.dim } end
		-- An item you need first, and where to get it.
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
		-- Why an earlier step is offered again (Catchup in Guide.lua).
		local why = ns.CATCH_WHY[stop.catch]
		if why and not broken then out[#out + 1] = { text = why, color = C.alert } end
	else
		local title, lines, where = Describe(stop)
		-- With several objectives, each line already shows its source.
		local several = #stop.actions == 1 and stop.kind == "goal" and not stop.sample and ns.Objectives ~= nil
			and ns.Objectives(stop.actions[1].id) ~= nil
		-- An errand can supply the lead's lines (stop.rows).
		local own = whole and not stop.sample and stop.rows and stop.rows() or nil
		for _, entry in ipairs(own or {}) do out[#out + 1] = entry end
		for i, text in ipairs(own and {} or lines) do
			local action = stop.actions[i]
			local have, need = text:match(":%s*(%d+)/(%d+)%s*$")
			if several and i > 1 and not action and not text:find("^Needs ") then
				-- Shown by Objectives.
			elseif action and action.kind == "goal" and not stop.sample and L.entries[action.id] then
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
				-- A later zone or errand shows only its first line.
				if whole or action or i == 1 then
					out[#out + 1] = { text = text, color = (whole or action) and C.text or C.dim, failed = failed,
						right = worth, rightColor = worth and C.alert or nil, rightSize = worth and RIGHT.worth or nil }
				end
			end
		end
		if broken and whole then out[#out + 1] = { text = "Click the failed quest to abandon it", color = C.alert } end
		-- "On your way to ..."
		if stop.along then out[#out + 1] = { text = stop.along, color = C.hot } end
		if whole and stop.risky and stop.kind == "errand" then
			out[#out + 1] = { text = ("Level %d mobs live there"):format(stop.risky), color = C.alert }
		end
		if where then out[#out + 1] = { text = where, color = C.dim } end
		if whole and stop.among and not here then out[#out + 1] = { text = R.Found(stop), color = C.good } end
	end
	if not whole then return out end
	-- These lines also depend on your XP, so Lead checks it.
	ZONE.lines.readsXP = #handIns > 0 and handIns or false
	local level = ns.XP.LevelsTo(handIns)
	if level then out[#out + 1] = { text = "Dings " .. level, color = C.alert } end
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

-- Adds other files' lines for the lead to `out`, and returns it. Each ns.cardNotes[i](stop) returns nil, or text, color
-- and sign, or a whole line table. sign: the mark in front, an errand's or an objective kind's.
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

-- A stop's quest counts, as a list of values to compare with. Writes over the list `into` and sets into.differs when a
-- value changed. Counts returns that. A stop's version changes only at the next route build, after its counts.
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
-- Scratch tables for the two functions below. They compare without changing what's cached.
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

-- The same for a guide step: everything Lines reads from it. LINE must list every line field Lines uses.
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

-- The guide's next places have no version, so one is counted here from what they say. Returns the cache entry and it.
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

-- Returns a later row's lines, from the cache when it can. Don't change them: ZONE.Shown and ZONE.Cut make copies.
function ZONE.lines.Of(stop)
	local kept, k, version = ZONE.lines, ZONE.lines.kept[stop], stop.version
	if version == nil and not stop.sample and stop.view then k, version = kept.Ahead(stop) end
	local level, running = L.Level(), R.Running() and true or false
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

-- The same for the lead, with a few more things to check. `said` is the target buttons as text (ns.SetCardDock).
-- Notes are never cached. made: how often the lines were written.
ZONE.lines.lead = { counts = { n = 0 }, out = {}, made = 0 }
-- The total XP of the quests to turn in. It can change without an event.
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

-- The level after a stop's title, only when the title is the name of its one quest.
local function TitleLevel(stop, title)
	local only = #stop.actions == 1 and stop.actions[1]
	if only and only.title == title and not stop.who then return LevelText(only.level) end
	return ""
end

-- Rows

-- Returns a row's i-th line, creating it the first time.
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
	-- BoxFit snaps to whole pixels. Otherwise some bars draw a pixel thinner than others, or not at all.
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
	-- Small text under the line.
	line.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	line.sub:SetJustifyH("LEFT")
	line.sub:SetWordWrap(true)
	ZONE.Letter(line.sub)
	row.lines[i] = line
	return line
end

-- line.said: true when written, false when blank.
local function Blank(line)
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

-- Sets the text size at a line's right (nil: a count's). Returns how much lower smaller text goes, to share a baseline.
local function RightSize(line, size)
	size = size or RIGHT.size
	if line.rightSize ~= size then
		line.rightSize = size
		-- Remove the look's font first, or it would come back at the old size.
		UI.DressWords(line.right, nil)
		line.right:SetFont((GameFontHighlight:GetFont()), size, "")
		ZONE.Letter(line.right)
	end
	return RIGHT.size - size
end

-- Some looks put the count first: "3/15 Lost Book".
function ZONE.Counted(entry)
	return ("%s/%s %s"):format(tostring(entry.have), tostring(entry.need), entry.text)
end
-- The tick on a finished line: ours, or the look's. `D` is ZONE.Dress().
ZONE.WHITE = { 1, 1, 1 }
function ZONE.Check(t, D)
	local check = D and D.check or false
	if t.shyDressed == check then return end
	t.shyDressed = check
	if check then
		UI.DressArt(t, D, check.art, false, false)
		t:SetSize(check.size, check.size)
		UI.Tint(t, ZONE.WHITE)
	else
		UI.Mipped(t, ns.MEDIA .. "Check")
		t:SetTexCoord(0, 1, 0, 1)
		t:SetSize(10, 10)
		UI.Tint(t, C.good)
	end
end

-- "ERRANDS" as "Errands", for looks that write headings that way.
function ZONE.Title(text)
	return (text:lower():gsub("(%a)(%a*)", function(first, rest) return first:upper() .. rest end))
end
-- Places a heading in the look's style, `y` below the top of `to`, with the look's art behind it ("band").
-- Returns its height, or nil when the look has no style for it and the caller must place it.
function ZONE.Section(heading, to, y, width)
	local D = ZONE.Dress()
	local sec = D and D.section
	local band = heading.band
	if not (sec and sec.art) and band then band:Hide() end
	if not sec then return nil end
	if sec.art then
		if not band then
			band = heading:GetParent():CreateTexture(nil, "BACKGROUND")
			heading.band = band
		end
		UI.DressArt(band, D, sec.art)
		-- The art is drawn for a tracker sec.wide across.
		band:SetSize(sec.artW * width / sec.wide, sec.artH)
		band:ClearAllPoints()
		band:SetPoint("CENTER", to, "TOPLEFT", width / 2, -y - sec.tall / 2)
		band:Show()
	end
	heading.rule:Hide()
	heading:ClearAllPoints()
	heading:SetPoint("LEFT", to, "TOPLEFT", sec.x, -y - sec.tall / 2)
	return sec.tall
end
-- The height of a heading's row. `own`: our height, when the look has none.
function ZONE.HeadingTall(own)
	local D = ZONE.Dress()
	return D and D.section and D.section.tall or own
end
function ZONE.HeadingAway(heading)
	heading:Hide()
	heading.rule:Hide()
	if heading.band then heading.band:Hide() end
end
function ZONE.HeadingSaid(words) return ZONE.Dress() and ZONE.Title(words) or words end
-- For the heading in GuideWindow.lua.
ns.CardHeading = { PART = ZONE.PART, Dress = ZONE.Dress, Said = ZONE.HeadingSaid, Section = ZONE.Section, Tall = ZONE.HeadingTall,
	Away = ZONE.HeadingAway, Letter = ZONE.Letter, Check = ZONE.Check }

-- Writes a two-line objective on the lead (see Objectives). Returns its height.
local function WriteUnit(row, line, entry, y, width)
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

-- What a line was last written with, so the same again can be skipped. Print fills `now` with N values, and Keep copies
-- them to line.was. `epoch` goes up with a new font or theme, which makes everything be written again.
local written = { epoch = 0, now = {}, N = 28 }
-- Text in the quest window wraps instead of being cut. These are the heights of each extra line.
ZONE.wrap = { line = 13, cap = 12, title = 13 }
-- The extra height of a wrapped font string. `step`: one of ZONE.wrap.
function ZONE.More(fs, step)
	return (written.Lines(fs) - 1) * step
end
-- Breaks a caption that doesn't fit `room` at a middle dot ("GUIDE  ·  16-18 LOCH MODAN"), not in the middle of a part.
-- The result is cached on the font string.
ZONE.DOT = "  \194\183  "
function ZONE.Caption(fs, text, room)
	if type(text) ~= "string" then return text end
	if fs.fitText == text and fs.fitRoom == room then return fs.fitted end
	fs.fitText, fs.fitRoom = text, room
	local fitted = text
	local wide = fs:GetUnboundedStringWidthForText(text)
	if not issecretvalue(wide) and wide > room then
		-- Find the last dot that still fits.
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
-- A guide's name for the caption: its levels and the step's zone, in capitals. Cached by guide and map.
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
-- Everything Writing reads must be in here, or a change won't show. Update written.N with it.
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
-- GetNumLines, at least 1, cached on the font string.
function written.Lines(fs)
	local text, wide = fs:GetText(), fs:GetWidth()
	if fs.linesText ~= text or fs.linesWide ~= wide or fs.linesEpoch ~= written.epoch then
		fs.linesText, fs.linesWide, fs.linesEpoch = text, wide, written.epoch
		fs.linesCount = math.max(1, fs:GetNumLines())
	end
	return fs.linesCount
end
-- Sets a line's text, wrapped to `room`. Returns the extra height past one line.
-- Wrapping is off for text that fits: within a pixel of the width, the game counts one line but draws two.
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
	-- Set the text again after the width, or GetNumLines can still say one line.
	line:SetText("")
	line:SetText(text)
	line.linesText = nil
	return ZONE.More(line, ZONE.wrap.line)
end

-- Writes `entry` as a row's i-th line, `y` below the row's top. Returns its height. `wrap` is true on the lead, which
-- shows entry.sub under it. Skips a line that hasn't changed.
local Writing
local function Write(row, i, entry, y, width, wrap)
	local line = Line(row, i)
	Print(entry, i, y, width, wrap)
	-- The game can lay text out late, with a new height. So the first fill after writing checks it once (settled).
	if line.said == true and written.Same(line.was) then
		if line.settled then return line.tall end
		if line:GetStringHeight() == line.paintH then
			line.settled = true
			return line.tall
		end
	end
	written.Keep(line)
	Blank(line)
	local tall = Writing(row, line, i, entry, y, width, wrap)
	line.said, line.tall = true, tall
	line.paintH, line.settled = line:GetStringHeight(), false
	return tall
end
function Writing(row, line, i, entry, y, width, wrap)
	if entry.cap then
		local air = i > 1 and 3 or 0
		line.cap:SetWidth(width - GUTTER - PAD)
		line.cap:SetWordWrap(true)
		line.cap:SetMaxLines(0)
		line.cap:SetText(entry.plain and ZONE.Dress() and entry.plain or entry.text)
		line.cap:ClearAllPoints()
		line.cap:SetPoint("TOPLEFT", GUTTER, -y - air - 1)
		line.cap:Show()
		-- The line is hidden, but it always holds the text, for code that reads it.
		line:SetText(entry.text)
		local D = ZONE.Dress()
		local stop = D and D.stop
		return (stop and stop.cap or 13) + air + ZONE.More(line.cap, stop and stop.wrap or ZONE.wrap.cap)
	end
	if entry.unit then return WriteUnit(row, line, entry, y, width) end
	local x = GUTTER
	-- counted: the look puts the count before the text, with no bar.
	local D = ZONE.Dress()
	local counted = entry.need and D and D.line and D.line.counted
	if entry.letter then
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
		-- An errand's sign, or an objective's kind.
		line.sign = line.sign or ns.CreateMark(row, ASIDE)
		if ns.SignColor(entry.sign) then line.sign:Set(entry.sign) else line.sign:Set("goal", false, nil, entry.sign) end
		line.sign:ClearAllPoints()
		line.sign:SetPoint("CENTER", row, "TOPLEFT", GUTTER + PLATE / 2, -y - LINE_MID)
		line.sign:Show()
		x = x + SIGN_ROOM
	elseif entry.icon then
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
		-- A target button covers this line, so clicking the count targets the creature. Its raid mark goes here.
		line.markX = x - GUTTER
		x = x + ZONE.mark
	end
	local taken = 0          -- width used at the right
	local drop = 0           -- from RightSize
	if counted then
		-- Nothing at the right.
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
	local more = ZONE.Fit(line, width - x - PAD - taken, counted and ZONE.Counted(entry) or entry.text)
	UI.Ink(line, entry.color or C.text)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", x, -y)
	line:Show()
	if entry.need and wrap and entry.sub then
		line.sub:SetWidth(width - x - PAD)
		line.sub:SetText(entry.sub)
		line.sub:ClearAllPoints()
		line.sub:SetPoint("TOPLEFT", x, -y - LINE - more)
		line.sub:Show()
		-- Measured, because the line count can be wrong.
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
		-- Center the mark and the text on each other.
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

-- Highlights. A row or objective is lit under the mouse, and while its quest page is open beside the map.

-- Returns the ID of the quest open there, and the objective if one was clicked.
local function Opened()
	if ns.QuestOpened then return ns.QuestOpened() end
end

-- Whether the lead has a line for that objective. The line is lit then, not the row.
local function LinkFor(row, id, objective)
	for _, link in pairs(row.links or {}) do
		if link:IsShown() and link.objective and link.objective.id == id and link.objective.index == objective then return true end
	end
	return false
end

-- The quest a click on a stop opens, or nil. Always its first. Errands do something else on a click.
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
-- On ns because CreateCard is at its limit of 60 upvalues.
ns.CardLit = { Row = RowLit, Link = LinkLit }

-- Text sizes of a row's title and distance. top: the title's offset from the row's top.
local ROW_WORDS = { lead = { top = 4, title = 14, yards = 13 }, step = { top = 3, title = 12, yards = 11 } }

-- Puts a row's distance on the same baseline as its title. That depends on the font, so it runs again on SHY_FONT.
local seated = setmetatable({}, { __mode = "k" })
local function SeatYards(row)
	if row.bare then return end   -- an errand's text is centered instead
	local words = row.words
	local base = Shy.Theme.FontLine(words.title)
	-- The lead's distance uses the title font. The others use the game's.
	local own = words == ROW_WORDS.lead and Shy.Theme.FontLine(words.yards) or Shy.Theme.FontLine(words.yards, (row.yards:GetFont()))
	row.yards:SetPoint("TOPRIGHT", -PAD, -(words.top + base * words.title - own * words.yards))
end
Shy:On("SHY_FONT", function()
	for row in pairs(seated) do SeatYards(row) end
end)

local function CreateRow(card, lead)
	local row = CreateFrame("Frame", nil, card)
	row.lines = {}
	row.node = lead and DIAL / 2 + 3 or PIN / 2      -- the node's middle, below the row's top
	row.light = UI.RowLight(row)
	-- The wash on a stop you picked (Node.Mine).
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
	-- Pins already have a badge. The dial needs one while it shows the arrow.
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

local Sign = ns.StopSign

local Node = {}

-- Sets a row's node: a pin with the place's number (or a zone's quest count), else a plain mark. Pins have the same
-- badge as on the maps. row.tagged: there is one.
function Node.Show(row, stop, place, bare)
	local kind = stop.watched and "found" or ns.StopMark(stop)
	local number = kind == "zone" and Count(stop) or (place and place.number) or (stop.sample and stop.number)
	local sign, tone, subject
	if number and kind ~= "zone" then sign, tone, subject = ns.StopBadge(stop) end
	row.tagged = sign or subject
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

-- Adds a color wash to a row you put on the route yourself: gold for a guide step you took, the stop's color or blue
-- for a place or quest you picked and the rides to it.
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

-- Sets stop.detour on flights and crossings that lead to a stop you picked. Runs before the rows are written.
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

-- Places a row's node, and sets row.seat to its offset from the row's top. alone: true for a row with only a title,
-- "bare" for an errand in the tray.
function Node.Seat(row, alone)
	local seat = row.pin:IsShown() and PIN_SEAT or alone == "bare" and BARE_ROW / 2 or alone and MARK_SEAT or row.node
	if row.seat == seat then return end
	row.seat = seat
	row.pin:ClearAllPoints()
	row.pin:SetPoint("CENTER", row, "TOPLEFT", RAIL, -seat)
	row.mark:ClearAllPoints()
	row.mark:SetPoint("CENTER", row, "TOPLEFT", RAIL, -seat)
end

-- Draws the rail through a row. above: how far it starts above the row, to cross a heading (nil: no rail).
-- ends: it stops at this row's node.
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

ns.QUESTS_TIP = "Your quests and where to go for them."   -- its tooltip in ShyDock's deck

-- The menu row that switches between the simple tracker (Objectives.lua) and this window. Both headers have it.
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

-- onResize(width, height) runs after every fill.
function ns.CreateCard(parent, onResize)
	local width = WIDTH   -- changed by card:Fit
	local card = CreateFrame("Frame", nil, parent)
	card:SetWidth(width)
	-- In ShyDock's deck this panel and its header are hidden, and the tools move to the deck's header (card:Dock).
	UI.Panel(card, { cap = true, title = STRIP + 2, facets = false, hud = true, is = ZONE.PART })
	UI.DressPiece(card, ZONE.PART)
	card.opened = {}
	-- Which zones are open (true) or shut (false), by Fold's key. Saved for the character without levelling help.
	function card:Opened()
		if ns.Levelling() or not ns.char then return self.opened end
		ns.char.zonesOpen = ns.char.zonesOpen or {}
		return ns.char.zonesOpen
	end

	-- The title bar. A click folds the window down to it.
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
	UI.PadMouse(card.titlebar, function() return ns.char.questsShut == true and "Open" or "Fold" end)
	-- Under the lead's title: why it comes first ("ON YOUR WAY").
	card.caption = UI.Text(card, "", UI.TYPE.tiny, false, C.dim)
	card.caption:SetWordWrap(true)
	card.caption:SetMaxLines(ZONE.lead.lines)

	-- Makes a header tool. title: its tooltip's title, or a function (nil: no tooltip). help() returns the text.
	-- It acts when the button is released, because a press can also start dragging the window.
	local function StepButton(glyph, act, title, help, words)
		local button = UI.HeadTool(card, glyph, { words = words, scripts = {
			OnEnter = function(self)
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
		button:SetFrameLevel(card:GetFrameLevel() + 4)   -- above the title bar
		button:Hide()
		-- For the header's menu, when the tool doesn't fit (LeftOut).
		button.click, button.say = act, title
		return button
	end
	-- Shown after a skip until you pass the next step or change something else (G.SkipShown).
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

	-- Replaces the step count and undo while something else leads you (ns.WayBack).
	local home = StepButton(Shy.Skin.GLYPH.pageBack, function()
		if card.home.act then card.home.act() end
	end, nil, nil, "title")
	home.text:SetText("Back to guide")
	home:SetRest(C.alert)
	home.inkSaid = C.alert
	card.home = home

	-- The step count, "37 / 212". A click switches between every step and only the ones ahead.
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

	-- Opens the finder (Find.lua).
	card.find = StepButton(Shy.Skin.GLYPH.lens, function()
		if ns.Find then ns.Find.Toggle() end
	end, "Find anywhere", function()
		return "Find any quest, creature, object or item, or the nearest innkeeper, trainer or vendor. The box under the header only filters your own quests."
	end)
	Shy:On("SHYQUEST_FINDER", function(open) card.find:Lit(open) end)

	-- The mode switch and the filter
	card.controls = CreateFrame("Frame", nil, card)
	card.controls:SetHeight(ZONE.controls)
	-- After a font change, so Lay checks again whether both fit in one row.
	local function Sized()
		card.hintWide = nil
		if card.stops then card:Refill() end
	end
	card.style = UI.Segmented(card.controls, { "Zone", "Guide", "Dungeon" },
		function()
			-- Following a quest chain counts as Guide.
			if ns.Run and ns.Run.Doing() then return ns.Chain and ns.Chain.Doing() and 2 or 3 end
			return ns.Following() and 2 or 1
		end,
		function(index)
			-- Dungeon only opens the dungeon list. The mode starts when you run one from there.
			if index == 3 then
				if ns.Run then ns.Run.Dungeons() end
				card.style:Refresh()
				return
			end
			if index == 2 and ns.Run and ns.Run.Doing() then ns.Run.Stop(true) end
			T:SetQuestStyle(index == 2 and "guide" or "zone")
		end,
		{ width = ZONE.switch, height = 24, pages = true, sized = Sized, again = function(index)
			-- Which ones also react when they're already selected: Dungeon opens the list, Guide ends a chain.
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
	-- Twice, because text can still measure at the old font's width right after the change.
	UI.KeyWords(card.search, function()
		Sized()
		C_Timer.After(0, Sized)
	end)
	card.none = UI.Text(card.controls, "No quest matches that.", UI.TYPE.note, false, C.dim)
	card.none:SetPoint("BOTTOMLEFT", PAD + 2, 4)
	card.none:Hide()
	card.controls:Hide()

	-- Shown when your log has quests the guide doesn't use. A click opens the window to drop them (Notice.lua).
	card.notes = StepButton(UI.MenuGlyph("info")[1], function() ns.OffGuide(true) end, "Guide notes", function()
		return (card.notes.tip or "") .. " Click to see them and choose what to do."
	end, "title")
	card.notes.count = card.notes.text
	function card.notes:Rest(color)
		if self.rest == color then return end
		self.rest = color
		self:SetRest(color)
	end
	card.notes:Rest(C.dim)
	-- From the right. When they don't fit, the highest rank goes first (UI.HeadTools). wordsRank is for a tool's text.
	-- Those left out are in the header's menu.
	card.tools = { card.steps, card.undo, card.home, card.find, card.notes }
	card.find.rank, card.undo.wordsRank, card.notes.rank, card.notes.wordsRank = 2, 3, 4, 5
	card.undo.glyphName, card.steps.glyphName, home.glyphName = "back", "guide", "back"
	card.notes.glyphName = "info"
	home.say = function() return home.text:GetText() end
	card.notes.say = function() return ("Guide notes (%d)"):format(card.notes.held or 0) end

	-- With every step listed, the caption is the guide's name. This frame over it opens the guide picker.
	local pick = CreateFrame("Frame", nil, card)
	pick:SetPoint("TOPLEFT", card.caption, "TOPLEFT", -3, 4)
	pick:SetPoint("BOTTOMRIGHT", card.caption, "BOTTOMRIGHT", 3, -4)
	pick:EnableMouse(true)
	pick:SetScript("OnEnter", function(self)
		UI.Ink(card.caption, C.hot)
		UI.Tip(self, G.current and G.current.name or "Your guide", "Pick another guide, or find your place in this one again.",
			{ side = "TOP" })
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

	-- The lead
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
	-- A picture of what's found there, in place of the dial once you're on the lead's ground.
	first.here = first:CreateTexture(nil, "OVERLAY")
	first.here:SetSize(HERE, HERE)
	first.here:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	UI.Concentric(first.here)
	UI.Showing(first.here, false)
	first.pin:Hide()
	-- So they scroll with the lead.
	card.caption:SetParent(first)
	pick:SetParent(first)
	-- A click on the dial points the waypoint arrow at your step (Arrow.lua). It never turns the arrow off.
	local way = CreateFrame("Frame", nil, first)
	way:SetSize(DIAL, DIAL)
	way:SetPoint("CENTER", first, "TOPLEFT", RAIL, -first.node)
	way:EnableMouse(true)
	way:SetScript("OnEnter", function(self)
		local would = ns.Arrow and ns.Arrow.StepWould()
		if not would then return end
		UI.Tip(self, "Waypoint arrow", would == "on" and "Points at your current step and moves on as you finish steps."
			or "It points at your waypoint now.",
			{ side = "LEFT" })
	end)
	way:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	way:SetScript("OnMouseUp", function(self, mouse)
		if mouse == "LeftButton" and ns.Arrow and not (card.wasDragged and card.wasDragged()) and ns.Arrow.ToStep() then
			UI.TipHide(self)
		end
	end)
	UI.PadMouse(way, "Point")
	first.way = way
	-- The countdown for a guide's wait, a quest's timer or an escort (GuideTimers.lua, R.Clock, Escort.lua). It sits
	-- between the lead's lines and its notes, or alone with no lead. Flights aren't here: the minimap shows those.
	-- Left: the label, up to two lines. Right: the time. Below: a bar, with "about" or "so far" at its end.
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
		-- Only an escort has a tooltip, and a click that shares its progress.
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
	-- The escort's face changes along the way.
	function timer:Face(face)
		if face == self.face then return end
		self.face = face
		self.mark:SetEmblem(face)
		if self.hovered then self:Quip() end
	end
	function timer:Quip()
		UI.Tip(self, self.label:GetText(), ns.Escort.Quip(self.face), { side = "LEFT" })
	end
	timer:SetScript("OnEnter", function(self)
		self.hovered = true
		self:Quip()
	end)
	timer:SetScript("OnLeave", function(self)
		self.hovered = false
		UI.TipHide(self)
	end)
	-- Shows the time, such as "about 1:20", and lays out the rest around it. The clock keeps a least width, so the label
	-- doesn't wrap differently as it counts.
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
	-- Updates the countdown. Hides it and returns false when there's nothing to count.
	function timer:Tick()
		local stop = first:IsShown() and first.stop or nil
		local label, left, share, said, face
		local kind = "wait"
		if ns.GuideTimers then label, left, share, said = ns.GuideTimers.Running(stop ~= nil and stop.kind == "guide") end
		if not label and ns.Escort and not (stop and stop.sample) then
			label, left, share, said, face = ns.Escort.Running()
			if label then kind = "escort" end
		end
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
		-- share is 0 when the full time isn't known.
		self.fill:SetShown(share > 0)
		self.fill:SetWidth(math.max(1, self.span * share))
		return true
	end
	timer:Hide()
	first.timer = timer

	-- Frames over the lead's lines, for tooltips and clicks: a web link, a failed quest, an objective, a guide task, or
	-- a note with a tooltip.
	first.links = {}
	local function Link(i)
		local link = first.links[i]
		if not link then
			link = CreateFrame("Frame", nil, first)
			link:EnableMouse(true)
			-- Drawn on `first`, so it's behind the text.
			link.light = UI.RowLight(link, { left = UI.ROW_INSET, right = 2 }, first)
			link:SetScript("OnEnter", function(self)
				self.over = true
				ns.CardLit.Link(self)
				if self.objective and not self.url and not self.failed and ns.CardHover and ns.CardHover.Objective then
					ns.CardHover.Objective(self, first.stop, self.objective.id, self.objective.index, card)
					if ns.LightObjective then ns.LightObjective(self.objective.id, self.objective.index) end
					return
				end
				if self.url then
					UI.Tip(self, "A link from your guide", "Copy the address and paste it into a browser.",
						{ side = "TOP" })
				elseif self.failed then
					-- The game won't let you accept it again until you abandon it.
					UI.Tip(self, "Quest failed", "Abandon it, then accept it again from the quest giver. The card points you there.",
						{ side = "TOP" })
				elseif self.asked then
					UI.Tip(self, "Heading here", "You picked this one to do first.", { side = "TOP" })
				elseif self.tip then
					UI.Tip(self, self.tip[1], self.tip[2], { side = "TOP", sections = self.tip[3] and { { rows = self.tip[3] } } or nil })
				else
					UI.Tip(self, "This task", "Points the arrow and the map here.", { side = "TOP" })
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
					-- Opens the map where that objective is, with the quest's page beside it.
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

	-- The body, which scrolls. GuideButtons.lua's secure buttons follow it (card.scrolled). They can't move in combat, so
	-- it doesn't scroll then while they're shown (card.held).
	-- We give it the range (Body), because the game's range is a frame late and would stop a jump far down the list.
	card.body = UI.ScrollArea(card, WIDTH, 1, { smooth = true, shades = C.hud, quiet = true, room = PAD,
		range = function() return card.bodyRange or 0 end,
		held = function() return card.held ~= nil and card.held() end,
		onScroll = function(_, now)
			card:Pin(now)
			if ns.GuideList then ns.GuideList.Place() end
			if card.scrolled then card.scrolled() end
		end })
	card.body:Hide()
	local body = card.body.content

	-- Headings between the stops (ZONE.Said)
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

	-- Headings below the body, which don't scroll.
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

	-- Every row, the lead first. Lay hands them out in order.
	card.rows = { first }
	for i = 2, MAX_ROWS + MAX_TRACKED + MAX_ZONES + MAX_GUIDE + MAX_AHEAD + MAX_ERRANDS + ZONE.taken + ZONE.watch.most do
		card.rows[i] = CreateRow(card, false)
	end

	-- Makes a zone's line. A click shows or hides its quests.
	local function NewHead(parent)
		local head = UI.GroupHead(parent, { height = ZONE.height, rail = RAIL, gutter = GUTTER, right = PAD, foldSize = MARK,
			tip = function(self)
				if not ns.Levelling() then return self.name, nil, { side = "LEFT" } end
				return self.name, self.aside and "Quests out of your way for now. You'll get them when you pass nearby."
					or self.open and "Quests you aren't tracking, by zone."
					or "Quests in your log for other zones. You'll see them again when you get there.",
					{ side = "LEFT" }
			end,
			click = function(self, mouse)
				if mouse ~= "LeftButton" or not self.key or (card.wasDragged and card.wasDragged()) then return end
				local opened = card:Opened()
				opened[self.key] = not self.open
				card:Refill()
				local fold = card.folds[self.index]
				if opened[self.key] and fold and fold.top then card.body:Reveal(fold.top, fold.bottom) end
			end })
		head.chip = head.fold
		return head
	end

	card.folds = {}
	for i = 1, MAX_FOLDS do
		local fold = NewHead(body)
		fold.index = i
		fold:Hide()
		card.folds[i] = fold
	end

	-- A sticky header: a copy of an open zone's line, shown at the body's top while its quests scroll past.
	card.pinClip = CreateFrame("Frame", nil, card)
	card.pinClip:SetClipsChildren(true)
	card.pinClip:SetFrameLevel(card.body:GetFrameLevel() + 11)
	card.pin = NewHead(card.pinClip)
	card.pin:SetFrameLevel(card.body:GetFrameLevel() + 12)
	card.pin:Hide()
	card.pin.glow:SetAlpha(1)
	-- How far the look's border reaches in from the left and right. In the deck, that's the deck's border.
	function card:Rims()
		local housing = self.docked and self.column or self
		if not housing.shyLook then return 0, 0 end
		local l, _, r = UI.LookInside(housing.shyLook)
		return math.max(0, l), math.max(0, r)
	end
	-- now: how far the body is scrolled. nil: read it.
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
		-- Clipped inside the look's border, like the body.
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

	-- Quests waiting for a click: started by an item, or ready to complete anywhere (ns.QuestPopups).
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
				{ side = "LEFT" })
		end)
		notice:SetScript("OnLeave", function(self) UI.TipHide(self) end)
		notice:SetScript("OnMouseUp", function(self, mouse)
			if mouse ~= "LeftButton" or not self.id or (card.wasDragged and card.wasDragged()) then return end
			ns.OpenQuestPopup(self.id, self.offer)
		end)
		notice:Hide()
		card.notices[i] = notice
	end

	-- Runs every frame while the arrow turns. Updates the dial: the arrow, or the stop's mark when there's nothing to
	-- point at, or first.here on the lead's ground (stop.among). No arrow on a flight or boat.
	-- elapsed: seconds since the last frame, or nil. Returns true while it's still turning.
	local function Point(elapsed)
		local stop = first.stop
		first.keep = first.keep or {}
		local turn = stop and stop.north and not ns.Carried() and W.Heading(stop.continent, stop.north, stop.west, first.keep, elapsed) or nil
		if stop and stop.sample then turn = stop.turn end
		local among = stop ~= nil and stop.among ~= nil
		local arrowOn = turn ~= nil and (stop.yards or ARRIVED) >= ARRIVED and not among
		local turned = false
		if arrowOn and (first.turned == nil or math.abs(first.turned - turn) > 0.002) then
			first.turned, turned = turn, true
			first.arrow:SetRotation(turn)
		end
		UI.Showing(first.arrow, arrowOn)
		UI.Showing(first.dial, arrowOn)
		UI.Showing(first.weave, arrowOn)
		UI.Showing(first.here, among)
		UI.Showing(first.mark, not among and not arrowOn)
		UI.Showing(first.tag, arrowOn and first.tagged ~= nil)
		return turned
	end

	local function Widths()
		card:SetWidth(width)
		timer:SetWidth(width - GUTTER - PAD)
		timer.said = nil
	end

	-- For GuideButtons.lua: how far below the card's top its buttons go, at the current scroll position.
	function card:DockHead()
		return (self.bodyTop or 0) + (self.dockAt or LEAD_HEAD) - self.body:At()
	end
	-- And the part of the card they may show in: the body's offset from the top, and its height.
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

	-- on: the card is in ShyDock's deck, which draws the panel. column: that panel. The tools go in its header.
	function card:Dock(on, column)
		self.docked, self.column = on, on and column or nil
		self.shyBg:SetShown(not on)
		self.shyEdge:SetShown(not on)
		for _, bracket in ipairs(self.shyBrackets) do bracket:SetShown(not on) end
		UI.PanelHead(self, not on)
		if on then UI.SetLook(self, false) else UI.SetLook(self, nil) end
		if self.all then self:Fill(self.all) end
	end

	-- True with a leveling guide to follow. Without one, the card lists your quests by zone.
	local function Following()
		return ns.Following() and G.current ~= nil
	end

	-- The header's notes button. It only shows while your log has quests that aren't in your guide (held). Its tooltip
	-- also tells how many quests here the guide skips and how many earlier steps are still worth doing (Guide.lua).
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

	-- Fills the header's tools. Only the on-screen card (self.list) has more than the step count.
	local function Head(self, guided)
		local column = self.column
		-- Whether clicking the step count shows the whole guide.
		local mode = self.list ~= nil and Following() and not G.current.run
		-- A step you picked out of order. "Back to guide" then replaces the count and the undo.
		local took = guided and self.guideStop.taken == true
		local way, act, ink
		if self.list then way, act, ink = ns.WayBack() end
		local paged = guided and not way
		self.steps:Want(paged)
		self.steps:EnableMouse(mode)
		self.steps:Turn(mode and self.full)
		-- G.Number counts only the steps this character does.
		local counted = paged and ("%d / %d"):format(G.Number(self.guideStop.view.step.index, self.guideStop.view.guide)) or ""
		if (self.count:GetText() or "") ~= counted then self.count:SetText(counted) end
		self.took = took
		-- You can undo a skip until you pass the step that came after it.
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
		self.find:Want(self.list ~= nil and ns.Find ~= nil)
		Notes(self, guided)
		-- Places the tools from the header's right. Any that don't fit beside the title are hidden, and HeadMenu lists
		-- them instead.
		UI.HeadTools(column or self, self.tools, nil, width)
	end

	-- The caption and its color while you stand on the lead's ground, such as "KILL AND LOOT HERE". nil when Caption
	-- should be used: off that ground, for urgent stops and errands, and while the whole guide shows.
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

	-- The lead's caption: why this stop is first. Also returns a color, or nil for the default.
	local function Caption(self, stop)
		if stop and stop.staged and stop.caption then
			return stop.caption
		elseif stop and stop.urgent then
			return stop.caption or "ON YOUR WAY"
		elseif self.full then
			return ns.Run and ns.Run.Caption(G.current) or G.current and G.current.name:upper() or "YOUR GUIDE"
		elseif stop and stop.kind == "guide" and stop.view.guide.run and ns.Run then
			return ns.Run.Caption(stop.view.guide, stop.view.step.index)
		elseif stop and stop.kind == "guide" and stop.taken then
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
				or stop.switched == "handin" and "TURN IN FIRST" or stop.switched == "turned" and "YOU TURNED THIS WAY"
				or stop.detour and "ON YOUR WAY" or "UP NEXT"
		end
		return ""
	end
	ns.CardCaption = ns.CardCaption or Caption   -- for Staged.lua

	-- Sorts the route's stops (all) for Lay. Returns the stops with a row, the zones (folds) for the rest of the log, the
	-- number of stops that aren't zones, guide steps or tray errands, and the tray's errands.
	-- db.rows limits the quest stops. Guide steps, zones to go to and quests you track are extra.
	-- With a guide, the route puts what's on your way before the guide's steps. Quests after them aren't on the card,
	-- unless you track them (stop.aside = "pinned").
	local function Choose(self, all)
		local db = T.db.card
		-- Leveling help off and no dungeon run: every quest goes under its zone. Only the zone you're in starts open.
		local plain = not ns.Levelling() and not (ns.Run and ns.Run.Doing())
		local opened = self:Opened()
		local here = ns.CardHere()
		local stops, folds, total, steps = {}, {}, 0, 0
		local tray, room = {}, MAX_ERRANDS
		local pinned = {}
		local guided, zoned, tracked = 0, 0, 0
		local sample = all[1] ~= nil and all[1].sample
		local watching = not sample and self.manage and Watching() or nil
		local past = false       -- true after the first guide step
		local words = self.filter       -- the search text, in lower case, or nil. Zones open while there is one.
		self.hits = self.hits or {}
		wipe(self.hits)                 -- each stop's matches (ZONE.Find), for ZONE.Shown
		for _, stop in ipairs(words and all or {}) do self.hits[stop] = ZONE.Find(stop, words) end
		local typos = words and not next(self.hits) and ZONE.Typos(words, all) or nil
		for i, stop in ipairs(all) do
			local hit = self.hits[stop] or (typos and typos[stop])
			if words and not hit then
				-- No match: skip it.
			elseif stop.kind == "zone" then
				if zoned < MAX_ZONES then
					zoned = zoned + 1
					stops[#stops + 1] = stop
				end
			elseif stop.kind == "guide" then
				past = not sample
				-- Steps you picked get rows past the usual limit.
				if guided < MAX_GUIDE or (stop.taken and guided < MAX_GUIDE + ZONE.taken) then
					guided = guided + 1
					stops[#stops + 1] = stop
				end
			elseif i > 1 and stop.kind == "errand" and not stop.taken and not stop.urgent then
				-- An errand you haven't picked goes in the tray, outside db.rows.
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
					key = false     -- false: not on the card at all
				elseif held and not mine and i > 1 and not stop.chosen and not stop.detour and not stop.clock and Grayed(stop) then
					-- Gray quests are only in the quest log.
					key = false
				elseif held and not mine and i > 1 and not stop.chosen and not stop.detour and not stop.clock then
					key, name = Fold(stop)
				end
				if key == false then
					-- Only in the quest log.
				elseif key and not kept then
					-- Counted on its zone's line. An open zone also lists it.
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
					else
						if steps < db.rows then steps = steps + 1 else tracked = tracked + 1 end
						stops[#stops + 1] = stop
					end
				end
			end
		end
		-- Tracked quests go after the route's stops, before the zones to go to.
		local at = #stops + 1
		for index = #stops, 1, -1 do
			if stops[index].kind ~= "zone" then break end
			at = index
		end
		for _, stop in ipairs(pinned) do
			table.insert(stops, at, stop)
			at = at + 1
		end
		-- The zone you're in comes first.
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

	-- The map's numbered places (ns.RoutePlaces): by route stop, by guide step index, and a list of the ones past the
	-- steps shown.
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
				-- On a dungeon run, its places can also use the errands' rows.
				local most = R.Running and R.Running() and MAX_AHEAD + MAX_ERRANDS - 1 or MAX_AHEAD
				if not here and not self.full and #ahead < most then ahead[#ahead + 1] = place end
			end
		end
		return byStop, byStep, ahead
	end

	-- Writes a row's distance and fits its title beside it. Runs every frame while you move, so it stops early when
	-- nothing changed. Between fills the distance's width only grows, or the title would shift as you get closer.
	-- fresh: a new fill, which measures the width again.
	local function Far(row, fresh)
		-- On the stop's ground the distance is "Here", or blank when the caption already tells (row.hereSaid).
		local among = row.stop.among
		-- A watched creature (R.watched) could be at any of its spots, so it has no distance.
		local watched = row.stop.watched
		local said = watched and (watched.seen and "Seen before" or "Not seen yet")
			or among and (row.hereSaid and "" or "Here") or row.stop.kind ~= "zone" and W.Far(row.stop) or ""
		if not row.dial and (among or false) ~= (row.farAmong or false) then
			row.farAmong = among
			UI.Ink(row.yards, among and ns.ToneColor(among) or C.dim)
		end
		if said == row.farSaid and (not fresh or row.farFresh == width) then return end
		row.farSaid = said
		row.yards:SetText(said)
		local wide = row.yards:GetStringWidth()
		if fresh or wide > (row.far or 0) then
			row.far = wide
			row.farFresh = fresh and width or nil
			OneLine(row.title, width - GUTTER - PAD - wide - 6)
			-- Titles wrap to as many lines as they need. If a longer distance changes that, the card is filled again.
			if row.dial or not row.bare then
				row.title:SetWordWrap(true)
				row.title:SetMaxLines(0)
				if not fresh and row.titleLines and math.max(1, row.title:GetNumLines()) ~= row.titleLines then card:Refill() end
			elseif not fresh then
				UI.FitWords(row.title, row.title:GetWidth())   -- a new fill does this after writing the title
			end
		end
	end

	-- Places and shows a row, only setting what changed. y: down from its parent's top. height: nil leaves it alone.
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

	-- Places the countdown's plate `y` below the top of `to` (the lead, or the body without one).
	local function Hang(plate, to, y)
		if plate.hungTo ~= to or plate.hungY ~= y then
			if plate.hungTo ~= to then plate:SetParent(to) end
			plate.hungTo, plate.hungY = to, y
			plate:ClearAllPoints()
			plate:SetPoint("TOPLEFT", to, "TOPLEFT", GUTTER, -y)
		end
		plate:Show()
	end

	local function Say(fs, text)
		if fs.saidText == text then return end
		fs.saidText = text
		fs:SetText(text)
	end

	-- Fills and places the row of any stop after the lead. Returns its height. above, ends: see Rail. bare: an errand in
	-- the tray, which only has a title.
	-- Bare rows and watched creatures (stop.watched) never wrap: Lay plans their height before filling them.
	local function Stop(self, row, stop, place, y, above, ends, bare)
		row.stop = stop
		ns.CardLit.Row(row)
		local watched = stop.watched
		local title = watched and watched.name or Describe(stop)
		if stop.kind == "guide" and not watched then title = ns.Long.Name(title) end
		local level = TitleLevel(stop, title)
		level = level ~= "" and ("  " .. level) or ""
		Far(row, true)
		Node.Show(row, stop, place, bare)
		if bare then Node.Seat(row, "bare") end
		-- A bare row's title and distance are centered on its icon. Other titles hang from the row's top.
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
		-- With a search on, this highlights the match, or adds a line that tells why the stop matched.
		local shown
		shown, lines = ZONE.Shown(self, stop, title, lines, most)
		if bare then lines = {} end
		Say(row.title, shown .. level)
		-- Far ran before this, and rows are reused: one that was bare last time isn't set to wrap yet.
		local wraps = not (bare or watched)
		if row.titleWraps ~= wraps then
			row.titleWraps = wraps
			row.title:SetWordWrap(wraps)
			row.title:SetMaxLines(wraps and 0 or 1)
			if wraps then row.title:SetTextScale(1) end
		end
		if not wraps then UI.FitWords(row.title, row.title:GetWidth()) end
		row.titleLines = wraps and written.Lines(row.title) or 1
		at = at + (row.titleLines - 1) * ZONE.wrap.title
		local head = at
		-- Gray when you can't afford it, or its mobs are too high for you. The menu tells which.
		local short = stop.short ~= nil or (stop.risky ~= nil and not stop.taken)
		if row.short ~= short then
			row.short = short
			UI.Ink(row.title, short and C.dim or C.text)
		end
		if most == 1 then
			-- The preview's rows have one line: the first thing left to do.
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
		-- As tall as its lines, or its pin and tag if those reach lower.
		local node = row.tagged and PIN_SEAT + PIN_TAG_Y + TAG / 2 + 1 or row.pin:IsShown() and PIN_SEAT + PIN / 2 + 1 or ZONE.row
		local height = bare and BARE_ROW or watched and ZONE.watch.row or math.max(node, at + 1)
		Place(row, y, height)
		Rail(row, above, ends, height)
		return height
	end

	-- A heading's height, and how far its text is below the top.
	local HEADING_ROW, HEADING_LIP = 14, 3
	-- Shows heading number `at` in the body at `y`. Returns its height.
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
		-- Dressed looks draw a band instead of the line.
		local dressed = ZONE.Section(heading, self.body.content, y, width)
		if dressed then return dressed end
		local from = x + math.min(heading:GetStringWidth(), width - x - PAD) + 6
		heading.rule:SetShown(from < width - PAD - 8)
		heading.rule:ClearAllPoints()
		heading.rule:SetPoint("TOPLEFT", self.body.content, "TOPLEFT", from, -y - HEADING_LIP - 5)
		heading.rule:SetPoint("TOPRIGHT", self.body.content, "TOPRIGHT", -PAD, -y - HEADING_LIP - 5)
		return HEADING_ROW
	end

	-- A line with no text, where the guide's steps start under the lead. It uses a heading and returns its height.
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

	-- Places a heading below the body (card.trayHead or card.watchHead) at `y` on the card. Returns its height.
	local function TrayHead(self, y, head)
		local said = ("%s|%s|%d"):format(y, width, written.epoch)
		if head.said ~= said then
			head.said = said
			head:SetText(ZONE.Dress() and ZONE.Title(head.words) or head.words)
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", PAD, -y - HEADING_LIP)
			if not ZONE.Section(head, self, y, width) then
				head.rule:Show()
				head.rule:ClearAllPoints()
				head.rule:SetPoint("TOPLEFT", self, "TOPLEFT", PAD + head:GetStringWidth() + 6, -y - HEADING_LIP - 5)
				head.rule:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, -y - HEADING_LIP - 5)
			end
		end
		return ZONE.HeadingTall(HEADING_ROW)
	end

	-- Moves a row between the card and the scrolling body. Place then anchors it again.
	local function Into(row, parent)
		if row.home == parent then return end
		row.home = parent
		row:SetParent(parent)
		row.placedY = nil
	end

	-- Counts the body's items. card.fourth is the bottom of the last one shown in a window you haven't sized
	-- (ZONE.opening).
	local function Tally(self, y)
		self.counted = self.counted + 1
		if self.counted == ZONE.opening then self.fourth = y end
	end

	-- Shows the zones from `y` in the body, open ones with their quests. RowFor() returns the next unused row (see Lay),
	-- or nil when none are left. Returns the y below them.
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
					local row = RowFor()
					if not row then break end
					local at = y
					y = y + Stop(self, row, stop, nil, y, nil, false, false)
					Tally(self, y)
					reach = at + (row.seat or row.node)
				end
				-- A closed zone counts as one item.
				if not reach then Tally(self, y) end
				if reach then y = y + ZONE.gap end
				fold.bottom = y
				-- The background goes down to the group's end, the rail only to the last quest's icon.
				if reach then
					fold:Hang(y - top - ZONE.height, { reach - top })
				else
					fold:Hang()
				end
			end
		end
		return y
	end

	-- Places the scrolling body and returns its height. top: its place on the card. tall: the height of its content.
	-- below: the height of what goes under it. It scrolls when self.room() is too small, but never gets shorter than
	-- BODY_LEAST, unless its content is. While self.most() returns a limit, it can get down to BODY_TIGHT to stay in it.
	local BODY_LEAST, BODY_TIGHT = 96, 72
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
			local most = self.most and self.most()
			local least = most and math.max(BODY_TIGHT, math.min(BODY_LEAST, most - top - below)) or BODY_LEAST
			-- Never taller than its content: in a window you made taller, the spare room is at the bottom (Lay).
			view = math.max(math.min(tall, least), math.min(tall, left))
			-- Until you size the window, only the first few items show and the rest scrolls. card.few is their height,
			-- measured once. card.fourth is used until then.
			local few = not self.sized() and (self.few or self.fourth)
			if few then view = math.max(math.min(tall, least), math.min(view, few)) end
		end
		-- While it can't scroll in combat, content that got shorter keeps its old range, so nothing jumps.
		local reach = tall
		if self.held and self.held() then reach = math.max(tall, area:At() + view) end
		-- Clipped inside the look's border. The content is still laid out at the card's full width, so it's scrolled
		-- sideways by the left border to line up.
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
		area:Update()   -- also runs Pin
		return view
	end

	-- Fills and places everything on the card. all: the route's stops. Returns the card's height.
	local function Lay(self, all)
		-- Folded: only the title bar. In the deck, folding hides the whole box instead (Shown).
		local folded = self.list ~= nil and ns.char.questsShut == true and not self.docked
		-- card:Restop only rewrites rows from the latest Lay.
		self.lays = (self.lays or 0) + 1
		-- For GuideButtons.lua. The lead sets them below.
		self.claims, self.slots, self.spans = nil, nil, nil
		self.titlebar:SetShown(not self.docked)
		-- Dressed looks set the header's height and the font of all our text. New children (made) need the font too.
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
		if not self.docked then UI.FoldLine(self, not folded) end
		if folded then
			-- Hiding the body isn't enough: errand rows and their headings are on the card itself.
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
			if self.list then ns.GuideList.Hide() end
			timer:Hide()
			local guide
			-- The first guide step, for the header's count. One you picked comes first (TakenFirst).
			for _, each in ipairs(all) do
				if each.kind == "guide" and not each.sample then
					guide = each
					break
				end
			end
			self.guideStop, self.full, self.stops = guide, false, {}
			Head(self, guide ~= nil)
			return head and head.tall or UI.FOLDED
		end

		local stops, folds, total, tray = Choose(self, all)
		local watched = ZONE.watch.Of(self, all)
		local filtered = self.filter ~= nil
		-- Leaves enough rows for the places ahead, the errands and the watched creatures.
		local shown = math.min(#stops, #self.rows - MAX_AHEAD - MAX_ERRANDS - ZONE.watch.most)
		self.stops = stops
		Node.Detours(stops)

		local stop = stops[1]
		-- With a search on, the lead may not be the route's first stop. GuideButtons.lua's buttons are for that stop, so
		-- they only show while it leads (ns.CardLeads).
		self.leads = stop ~= nil and stop == all[1]
		-- card.dock: the height those buttons need under the lead's header.
		local dock = stop and not stop.sample and self.leads and self.dock or 0
		-- Whether the whole guide shows.
		self.full = self.list ~= nil and ns.char.guideFull == true and Following() and not G.current.run
		local byStop, byStep, ahead = Places(self, stops)
		-- GuideWindow.lua lists the guide's other steps: the ones ahead, or all of them. covered: steps that already
		-- have a row. anchor: the step at the body's top, so it can stay there after the refill.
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
			-- Steps that a quest stop on the route already does.
			for index in pairs(ns.RouteMet and ns.RouteMet() or {}) do covered[index] = true end
			listCount = lister.Choose(self, covered, self.filter, self.full)
		elseif lister then
			lister.Clear()
		end
		-- Below the header. In a deck without one, it leaves a line for the tools.
		local top = not self.docked and (head and D.top or STRIP + 6) or self.column and 4 or PAGER + 6
		-- The mode switch and the quest search.
		local bar = self.controls
		local barTall = 0
		if bar then
			-- ways: whether the mode switch shows. Without it, the search gets the whole row.
			local ways = self.list ~= nil and (ns.T.db.levelling == true or (ns.Run ~= nil and ns.Run.Doing() and true or false))
			-- On a narrow card the two are stacked, so the search's hint text isn't cut.
			local inner = width - PAD * 2
			local styleWide = math.ceil(math.max(ZONE.switch, self.style.needs))
			if not self.hintWide then
				local hint = self.search.placeholder:GetUnboundedStringWidth()
				self.hintWide = math.ceil((hint and not issecretvalue(hint)) and hint or 0)
			end
			local least = self.hintWide + ZONE.filter
			local stacked = ways and inner - styleWide - 8 < least
			self.style:SetLeast(stacked and inner or ZONE.switch)
			local rows = stacked and 2 or 1
			barTall = self.list ~= nil and (ZONE.controls * rows + ((filtered and #stops == 0 and listCount == 0) and ZONE.row or 0)) or 0
			bar:SetShown(barTall > 0)
			if barTall > 0 then
				self.style:SetShown(ways)
				-- Some fonts make the mode switch wider than ZONE.switch.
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
				-- Only when the filter was changed elsewhere, so it doesn't overwrite what you're typing.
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
		-- From here on, y is measured from the top of the scrolling body, not the card.
		local bodyTop = top + progress
		local inner = self.body.content
		local y = 0
		self.counted, self.fourth = 0, nil   -- see Tally
		if ns.Run and ns.Run.Banner and self.list ~= nil then y = y + ns.Run.Banner(self, y, width, inner, bodyTop) end
		-- For GuideButtons.lua: where its buttons go in the body (card:DockHead).
		self.dockAt = y + LEAD_HEAD

		-- guide: the step the header's count and undo are for. It isn't always the lead. A step you picked replaces it.
		-- last: the row number where the rail ends.
		local guide, last = ZONE.Rail(stops)
		self.guideStop = guide
		local guided = guide ~= nil
		local railEnds = (#ahead > 0 or listCount > 0) and 0 or last   -- 0: it goes on into the rows below
		-- card:Restop compares these. If any changed, it can't rewrite just one row.
		self.layAhead, self.layTray, self.layTotal, self.layFolds, self.layWatched = ahead, tray, total, #folds, #watched
		self.layShown, self.layLast, self.layWidth, self.layEpoch, self.layGuided = shown, last, width, written.epoch, guided
		self.layLevel, self.layRunning, self.layMap, self.layContinent = L.Level(), R.Running() and true or false, W.map, W.continent
		self.layApplies, self.layLineFolds = ZONE.lines.applies, ZONE.lines.folds

		local here, hereColor = Here(self, stop)
		local said, saidColor = Caption(self, stop)
		Say(self.caption, here or ZONE.Caption(self.caption, said, width - GUTTER - PAD))
		UI.Ink(self.caption, (not ZONE.Dress() and hereColor) or (not here and saidColor) or C.dim)
		self.caption:SetShown(stop ~= nil)
		self.pick:SetShown(self.full and G.current ~= nil and stop ~= nil and not stop.urgent)
		Node.Mine(first, stop)
		if stop then
			first.stop = stop
			if self.driver then self.driver:Wake() end
			ns.CardLit.Row(first)
			-- The stop's mark goes in the dial when there's no arrow. With one, the tag at the dial's lower right shows
			-- the same badge as the stop's map pin (Point).
			local sign, tone = Sign(stop)
			local badge, badgeTone, subject = ns.StopBadge(stop)
			first.tagged = badge or subject
			if first.tagged then first.tag:Wear(badge, badgeTone, subject) end
			first.hereSaid = here ~= nil
			if stop.among then
				ns.SetEmblem(first.here, ns.ToneSign(stop.among))
			elseif sign and stop.view then
				first.mark:Set(sign, stop.chosen, nil, tone)
			else
				first.mark:Set(ns.StopMark(stop), stop.chosen, Count(stop), ns.StopTone(stop))
			end
			-- The dial's ring: the color of the lead's ground while you're on it, lit while the waypoint arrow follows the
			-- route (Arrow.lua), else plain metal.
			local following = self.manage ~= nil and ns.Arrow ~= nil and ns.Arrow.Following()
			local ring = stop.among or following
			if ring ~= first.lit then
				first.lit = ring
				local face = stop.among and ns.ToneColor(stop.among) or following and C.hot or Shy.Theme.skin.metal
				UI.Tint(first.dial, face)
				Shy.Skin.WeaveTint(first.weave, face)
			end
			first.way:SetShown(self.manage ~= nil and ns.Arrow ~= nil)
			local title = Describe(stop)
			if stop.kind == "guide" then title = ns.Long.Name(title) end
			local level = TitleLevel(stop, title)
			Far(first, true)
			-- The title wraps to as many lines as it needs, the caption to two at most, and what's below moves down.
			-- The game's line count includes lines that are cut off, so the caption's is limited to cap.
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
			-- The step's target buttons ("chips", GuideButtons.lua) go under the kill count they belong to. All of these
			-- tables are by G.TaskKey:
			--   rooms   the height each group of buttons needs, from GuideButtons.lua
			--   claims  the counts the card shows
			--   slots   where each group starts, down from the lead's header
			--   stood   where the groups are now. They can't move in combat, so the lines are placed around them.
			-- If that doesn't work out in combat (clash), such as after a step change, all the buttons keep their old area
			-- above the lines, and the lines name the creatures instead.
			local strip = stop.view and not stop.sample and self.leads and self.rooms and ns.GuideButtons or nil
			local fight = strip ~= nil and InCombatLockdown()
			local most = R.Running() and ZONE.runLines or MAX_LINES
			local ticking = timer:Tick()
			local shown
			local function Rows(dock, rooms, stood, bare)
				local lines = ZONE.lines.Lead(stop, here ~= nil, rooms, rooms and self.roomsSaid or false)
				shown, lines = ZONE.Shown(self, stop, title, lines, most)
				lines = ZONE.Cut(lines, most)
				local at = head + dock
				-- The countdown goes after the stop's lines, before its notes.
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
						-- over: a count for only one creature. Its button covers the line itself, instead of going
						-- under it.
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
			-- gutter: the height of the step's item buttons, which are stacked under the dial (GuideButtons.lua).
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
			-- An escort or a timed quest can run without a lead.
			if timer:Tick() then
				Hang(timer, inner, y + PLATE_AIR)
				y = y + timer:GetHeight() + PLATE_AIR * 2
			end
		end
		if self.list and InCombatLockdown() and ns.GuideButtons and ns.GuideButtons.Hold then
			ns.GuideButtons.Hold(self.leads and self.spans or nil)
			if not self.fought and ns.GuideButtons.Up and ns.GuideButtons.Up() then self.fought = true end
		end
		Head(self, guided)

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
		-- Places GuideWindow.lua's list of steps. Only the first call does anything.
		local listed = false
		local function List()
			if listed or listCount == 0 then return end
			listed = true
			y = y + lister.Layout(self, y)
			for n = 1, lister.Count() do
				if self.counted >= ZONE.opening then break end
				Tally(self, lister.RowFoot(n))
			end
		end
		-- Hands out rows. i: that stop's row. nil: the next unused one. Returns nil when there are none left.
		-- used starts at 1 even with no lead, such as when a search only matches errands. Row 1 is `first`, which has
		-- the lead's layout.
		local used = math.max(shown, 1)
		local function RowFor(i, parent)
			local row
			if i then row = self.rows[i] else
				used = used + 1
				row = self.rows[used]
			end
			if row then Into(row, parent or self.body.content) end
			return row
		end
		-- Places the guide's places ahead. Only the first call does anything.
		local function Ahead()
			for i, place in ipairs(ahead) do
				local row = RowFor()
				if not row then break end
				y = y + Stop(self, row, place.stop, place, y, 0, i == #ahead and listCount == 0)
				Tally(self, y)
			end
			ahead = {}
		end
		for i = 2, shown do
			local after = stops[i]
			local row = RowFor(i)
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
		-- Steps the guide saves for later (GuideWindow.lua).
		if lister and lister.Asides then y = y + lister.Asides(self, y, self.filter ~= nil) end
		for _, heading in ipairs(self.headings) do
			if not heading.used and heading.said ~= false then
				heading.said = false
				ZONE.HeadingAway(heading)
			end
		end

		-- The zones end the body. Below it, not scrolling, go the watched creatures, the errands and ShyXP's strip. Their
		-- height is worked out first, because it decides how much room the body gets.
		y = Zones(self, folds, y, RowFor)
		local strip = ns.XP.Strip(self)
		local trayHead = ZONE.HeadingTall(HEADING_ROW)
		local watchTall = #watched > 0 and (trayHead + #watched * ZONE.watch.row + 4) or 0
		local below, tall = (strip and ns.XP.Height() + 4 or 6) + watchTall, y
		local function TrayTall(n) return n > 0 and (trayHead + n * BARE_ROW + 4) or 0 end
		-- With too little room for the steps and all errands, the last errands are left out.
		local most, errands = self.most and self.most(), #tray
		while most and errands > 0 and bodyTop + math.min(tall, BODY_LEAST) + below + TrayTall(errands) > most do
			errands = errands - 1
		end
		if errands < #tray then
			local some = {}
			for i = 1, errands do some[i] = tray[i] end
			tray = some
		end
		local trayTall = watchTall + TrayTall(errands)
		local view = Body(self, bodyTop, tall, below + TrayTall(errands))
		y = bodyTop + view
		-- Where to scroll. If GuideWindow.lua asks for a step (Wanted), there. If the lead changed, back to the top with a
		-- short fade, or to the current step while the guide's earlier steps are open. Otherwise the step at the top
		-- stays there.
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
		-- Places a heading and its rows below the body.
		local function Stand(head, list, bare)
			head:SetShown(#list > 0)
			if #list == 0 then
				ZONE.HeadingAway(head)
				head.said = nil
				return
			end
			y = y + TrayHead(self, y, head)
			for _, each in ipairs(list) do
				local row = RowFor(nil, self)
				if not row then break end
				local tall = Stop(self, row, each, nil, y, nil, false, bare)
				-- For card:Restop.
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

		-- The shortest you can drag the card: everything outside the body, plus the shortest body.
		self.least = (y + 6) - view + (tall > 0 and math.min(tall, BODY_LEAST) or 0)

		-- A window you sized keeps that height, with the spare room at the bottom.
		if self.sized and self.sized() then
			local room = self.room and self.room()
			if room then return math.max(y + 6, room) end
		end
		return y + 6
	end

	-- all: the route's stops, or the preview's samples.
	function card:Fill(all)
		self.all = all
		local height = Lay(self, all)
		self:SetHeight(height)
		if onResize then onResize(width, height) end
		self:Lit()
	end

	-- After a quest count changed: rewrites only those rows, to save a full fill on every kill. Falls back to Refill when
	-- the lead changed or a row's height did.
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

	-- After a new route where only a few later stops changed: rewrites those rows, and the header if needed.
	-- changes: R.changes. Returns false when more than that changed, such as the order, a heading or a row's height. The
	-- caller must then fill the whole card.
	function card:Restop(changes)
		local changed = changes.changed
		if not self.layShown or self.filter ~= nil or not changes.offeredSame or changes.whole or changes.recolored or changes.moved
			or #changes.added > 0 or #changes.removed > 0 or #changed > ZONE.restop or self.layWidth ~= width
			or self.layEpoch ~= written.epoch or (self.list ~= nil and ns.char.questsShut == true and not self.docked) then
			return false
		end
		-- Every row's lines depend on these (ZONE.lines.Of).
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
		local shown = self.layShown
		for i = 2, shown do
			local each, row = stops[i], self.rows[i]
			local place = byStop[each] or (each.kind == "guide" and byStep[each.view.step.index]) or nil
			if (place and place.number) ~= row.layNumber or (place and place.lit) ~= row.layLit then return false end
		end
		Node.Detours(stops)
		-- Pass 1 only checks, pass 2 writes. A stop after a flight can also change the flight's row, so that needs a
		-- full fill.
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
		-- The notes can change with any quest. The rest of the header only depends on the guide's step, and on whether the
		-- notes button shows.
		local notes = self.notes.wanted
		Notes(self, self.layGuided)
		local whole = notes ~= self.notes.wanted
		for _, stop in ipairs(changed) do
			if stop == guide then whole = true end
		end
		if whole then Head(self, self.layGuided) end
		return true
	end

	-- Updates every row's highlight. A row stays lit while its quest is open beside the map.
	function card:Lit()
		for _, row in ipairs(self.rows) do ns.CardLit.Row(row) end
		for _, link in pairs(first.links) do ns.CardLit.Link(link) end
	end
	Shy:On("SHY_QUEST_OPENED", function() card:Lit() end)

	-- Fills the card again with the same stops, after a change on the card itself such as the search or an opened zone.
	-- The on-screen card has card.refill, which also places GuideButtons.lua's buttons.
	function card:Refill()
		if self.refill then self.refill() else self:Fill(self.all) end
	end

	-- Updates the distances after you moved.
	function card:Measure()
		for _, row in ipairs(self.rows) do
			if row.stop and row:IsShown() then Far(row) end
		end
		-- The dial may need to change too.
		if self.driver then self.driver:Wake() end
	end

	-- Turns the arrow while you move, and stops once it points the right way.
	-- first.up caches IsShown, to save a call every frame.
	first.up = first:IsShown()
	card.driver = Shy.Driver(card, "frame: card", function(elapsed)
		-- On a flight or boat there is no arrow to turn, so it rests until ns.OnFlight wakes it.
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
	-- ShyWay has worked out a path, which can change the arrow's direction.
	Shy:On("SHY_TERRAIN", function() card.driver:Wake() end)
	-- Updates the countdown while it shows. The card is filled again when the countdown ends or its height changes.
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

-- Whether the box shows. When folded in ShyDock's deck, it hides and the deck keeps its header. Elsewhere its title
-- bar stays.
local function Shown()
	local db = T.db.card
	return db.shown and not (ns.char.questsShut == true and card ~= nil and card.docked) and (#R.stops > 0 or ns.XP.StripWanted() or ns.char.guideFull == true)
		and not (db.hideInCombat and InCombatLockdown())
end

-- Points the arrow at a stop, or sets the game's waypoint without Arrow.lua.
function ns.PointTheWay(stop)
	if ns.Arrow then ns.Arrow.ToStop(stop) else R.Go(stop) end
	-- The trail on the maps follows the arrow.
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- The right-click menu of a row, top to bottom:
--   The header: the row's name, and its zone or step.
--   The main action (entry:SetPrimary): Take me there. For the lead, the quest's page.
--   The quest: its page, its place on the map, asking for help, sharing it.
--   "On your screen": how the quest shows in the quest window.
--   Abandon, last, in red.
--   The bottom strip: Settings, and Shy.HUD's lock and Edit Mode.
-- Anything about the whole window is in the header's menu instead (HeadMenu): group quests, errands, the other
-- tracker. Errand rows also have the errands list, since that's where you turn errands on and off.
-- Texts used in more than one menu are in ns.SAY (ShyQuest.lua).
-- A toggle is named for what a click does now, such as "Hide objectives". Rows that can't do anything are left out,
-- and extra facts go at the row's right (entry:SetDetail).
-- Other files add switches to the errands list with ns.CardSwitch(section, write) (ShyQuest.lua).

-- A menu icon, by its name in UI.MenuGlyph.
local function Glyph(name)
	return UI.MenuGlyph(name, C.dim)
end

local function Row(root, text, glyph, click)
	local entry = root:CreateButton(text, click)
	entry:SetIcon(Glyph(glyph))
	return entry
end

-- The header's icon for each kind of stop. Other kinds use "route".
local HEAD_GLYPH = { guide = "guide", errand = "errands", way = "point", fly = "route", quest = "log" }

-- Writes a menu's header. facts: the line under the name, or nil.
local function Head(root, name, glyph, facts)
	local title = root:CreateTitle(name)
	title:SetIcon(UI.MenuGlyph(glyph, Shy.Theme.Accent))
	if facts and facts ~= "" then title:SetSub(facts) end
	return title
end

-- Adds a sentence to the header's line of facts. Menu rows are for actions, so facts go here.
function ns.HeadFact(title, words)
	if not (title and words) then return end
	local sub = title.item and title.item.sub
	title:SetSub(type(sub) == "string" and sub ~= "" and (sub .. ". " .. words) or words)
end

-- The name of a stop's zone, or nil.
local function Whereabouts(stop)
	if not stop then return nil end
	return stop.map and W.MapName(stop.map) or nil
end

-- The stop on your route for a quest, or nil.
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

-- The header of a quest's menu, with its level and zone. stop: its stop on your route, or nil.
function ns.QuestHead(root, id, title, stop)
	local quest = D.Quest(id)
	local zone = Whereabouts(stop)
	local level = quest and quest.level and ("Level " .. quest.level) or nil
	return Head(root, title, HEAD_GLYPH.quest, level and zone and (level .. ", " .. zone) or level or zone)
end

-- The suggested group size of a quest in your log, or 0.
local function GroupSize(id)
	if not (id and L.Has(id)) then return 0 end
	local ok, n = pcall(C_QuestLog.GetSuggestedGroupSize, id)
	if not ok or type(n) ~= "number" or issecretvalue(n) then return 0 end
	return n
end
ns.GroupSize = GroupSize

-- A stop's map and position (0 to 1), for the map pin link at the end of a chat message.
local function Spot(stop)
	if stop and stop.map and stop.x then return stop.map, stop.x / 10000, stop.y / 10000 end
end

-- The chat message that asks for help: "LFG [The Defias Brotherhood] in Westfall". In a group it says how many
-- players you still need, such as "LF2M".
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

-- above: a quest this many levels over you counts as hard. paged, none: QuestActions' opts when a caller passes true
-- or nil. none is also used as an empty list.
local HELP = { above = 3, paged = { page = true }, none = {} }
-- The name of the chat you last asked for help in, or nil if you aren't in it now.
function HELP.Chat()
	for _, chat in ipairs(UI.Chats and UI.Chats() or HELP.none) do
		if chat.key == T.db.help.chat then return chat.label end
	end
end
-- Why a quest in your log is hard, or nil: it needs a group, or it's well above your level.
local function Hard(id)
	local n = GroupSize(id)
	if n > 1 then return ("Needs a group of %d"):format(n) end
	local quest = L.Has(id) and D.Quest(id)
	local over = quest and quest.level and quest.level - UnitLevel("player") or 0
	if over >= HELP.above then return ("%d levels above you"):format(over) end
end

-- Adds "Ask for help", a submenu of the chats you're in, and with ShyGroup also "Find a group". At the row's right it
-- shows why the quest is hard, or else the chat you used last (T.db.help.chat).
-- named: the rows include the quest's name, for menus with several quests.
local function HelpMenu(root, id, title, stop, named)
	local tell = UI.TellMenu(root, named and ("Ask for help with " .. title) or "Ask for help",
		function() return HelpLine(id, title, stop) end, function() return Spot(stop) end,
		{ usual = T.db.help.chat, remember = function(key) T.db.help.chat = key end, tag = true })
	tell:SetIcon(Glyph("help"))
	-- While chat is locked, UI.TellMenu grays the row and shows why.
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

-- For a quest you haven't picked up yet.
local function FindGroupFor(root, id, title, stop)
	if not Shy.addons.Group then return end
	Row(root, "Find a group for " .. title, "group", function() ns.RecruitFor(id, title, stop) end)
end

-- Opens a quest's page beside ShyMaps' map (T:QuestPage in LogRows.lua), or in the game's quest log without ShyMaps.
-- stop: the stop you clicked, needed for a quest that isn't in your log yet. Returns true if a page opened.
local function OpenQuest(id, objective, stop)
	if T.QuestPage and T:QuestPage(id, objective, stop) then return true end
	if not L.Has(id) then return false end
	QuestMapFrame_OpenToQuestDetails(id)
	return true
end
ns.OpenQuest = OpenQuest

-- Adds the menu rows for one quest in your log. root: the menu, or the quest's submenu.
-- opts, all optional (true means { page = true }):
--   page    you're already on the quest's page, so there's no "Quest details" row
--   lead    makes "Quest details" the main action
--   show    { on = bool, click = fn }, replaces what "Show on map" does
--   place   function(root), adds the caller's rows about the place
local function QuestActions(root, id, title, stop, opts)
	local SAY = ns.SAY
	if type(opts) ~= "table" then opts = opts and HELP.paged or HELP.none end
	if not opts.page then
		local details = Row(root, SAY.details, "log", function() OpenQuest(id) end)
		if opts.lead then details:SetPrimary() end
	end
	-- Only shows where it is. It doesn't change your route.
	local show = opts.show
	if not show and ns.ShowQuest and ns.QuestShown then
		show = { on = ns.QuestShown(id), click = function() ns.ShowQuest(id) end }
	end
	if show then Row(root, show.on and SAY.unmap or SAY.map, "point", show.click) end
	HelpMenu(root, id, title, stop, false)
	-- Addons can't share quests in combat.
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
	-- This is the game's quest tracking, so it changes the game's tracker too.
	if C_QuestLog.GetQuestWatchType(id) ~= nil then
		Row(root, SAY.unscreen, "track", function() C_QuestLog.RemoveQuestWatch(id) end):SetDetail("stays in your quest log")
	else
		Row(root, SAY.screen, "track", function() C_QuestLog.AddQuestWatch(id) end)
	end
	root:CreateDivider()
	-- L.AskAbandon asks for confirmation. owner: the frame the menu was opened from.
	Row(root, SAY.abandon, "abandon", function(_, owner) L.AskAbandon(owner, id) end):SetDanger()
end

ns.QuestActions = QuestActions

local function QuestMenu(root, id, title, stop)
	local quest = Row(root, title, "log")
	QuestActions(quest, id, title, stop)
	return quest
end

-- Adds the menu rows for a stop's quests.
--   One quest in your log: its rows go straight into the menu (QuestActions with opts). Returns true.
--   Several: each quest gets a submenu. Quests that share a name also show their level, and hard ones get their help
--   rows in the main menu.
-- heading: the menu's title, so a quest with the same name isn't named twice.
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

-- The quests in your log that need a group, sorted by name: { id, title, stop }. stop is for HelpLine, or nil.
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

-- A stop's name for its menu, or nil: "Step 12", or the route's title for it.
local function Heading(stop)
	if stop.kind == "guide" then
		local number = stop.view and stop.view.number
		return number and ("Step " .. number) or "This step"
	end
	local ok, title = pcall(R.Describe, stop)
	return ok and type(title) == "string" and title or nil
end

-- The menu text for making an errand or a guide step your next stop (ns.TakeStop does that), or for undoing it.
-- nil when it doesn't apply: the step already leads, or the errand is urgent, asked for by you (yours), or already on
-- your route.
-- stop.make: something you can craft right where you are (ns.MakeNow).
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

-- The header's "Back to guide" button. Returns its text, what a click does, and its color (nil: the default), or nil
-- when you're already following your guide. It undoes one thing at a time: an errand you chose that leads now, a stop
-- another addon added (ns.Plan.Lead), your own route, steps you picked, any other choice (R.LetGoChosen), a place only
-- the arrow points at, then a dungeon run or quest chain (Run.lua).
function ns.WayBack()
	local home = ns.Following() and "Back to guide" or "Back to zone"
	local errand = R.LetGoChosen(true)
	if errand then return home, errand end
	local plan = ns.Plan and ns.Plan.List and ns.Plan.List()
	local own = plan and plan[1] and plan[1].owner and plan[1]
	if own then
		local words = plan[2] and "Back to your route" or home
		return words, function() ns.Plan.LetGo(own.id, "back") end, Shy.Theme.SIGN[own.ink]
	end
	if plan and plan[1] then return home, ns.Plan.Clear end
	if R.StepTaken() then return "Back to guide", R.LetGoTaken end
	local chosen = R.LetGoChosen()
	if chosen then return home, chosen end
	if ns.Arrow and ns.Arrow.Astray() then return home, ns.Arrow.Back end
	if ns.Run and ns.Run.Doing() then return ns.Run.BackWords(true), ns.Run.Stop end
	return nil
end

-- Menu rows for when you picked two or more steps: move this one up or down in that list, or drop them all.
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

-- Whether the game can craft a recipe right now: its profession is open, loaded, and yours (not a link or an NPC).
local function CanCraft(spell)
	if not C_TradeSkillUI.IsTradeSkillReady() or C_TradeSkillUI.IsDataSourceChanging() then return false end
	if C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsTradeSkillGuild() or C_TradeSkillUI.IsNPCCrafting() then return false end
	local info = C_TradeSkillUI.GetChildProfessionInfo()
	if not info or info.professionID == 0 then info = C_TradeSkillUI.GetBaseProfessionInfo() end
	return info ~= nil and info.professionID ~= 0 and C_TradeSkillUI.IsRecipeInSkillLine(spell, info.professionID) == true
end

-- The spell that opens a profession, or nil. skill: its skill line ID.
local function Opener(skill)
	for _, index in pairs({ GetProfessions() }) do
		local _, _, _, _, spells, offset, line = GetProfessionInfo(index)
		if line == skill and (spells or 0) > 0 then
			local info = C_SpellBook.GetSpellBookItemInfo(offset + 1, Enum.SpellBookSpellBank.Player)
			return info and info.spellID or nil
		end
	end
end

-- Runs a crafting errand. Must be called from a click. make: { spell, count, skill }. start: also start crafting, not
-- just show the recipe.
-- Addons can't open a profession, because that's a cast. While it's closed, a secure button casts it first
-- (ns.MakeOver, ns.MakeEntry) and then calls this. ShySkin's window shows the recipe once it has loaded.
function ns.MakeNow(make, start)
	if not make or InCombatLockdown() then return end
	local skin = Shy.addons.Skin
	if skin and skin.Make and skin:Make(make.spell, make.count, start) then return end
	-- Without ShySkin's window, crafting still works, but the recipe isn't shown.
	if start and CanCraft(make.spell) then
		local count = math.min(make.count, C_TradeSkillUI.GetCraftableCount(make.spell) or 0)
		if count > 0 then C_TradeSkillUI.CraftRecipe(make.spell, count) end
	end
end

-- The spell to cast first to open the profession, or nil when it's already open.
local function MakeCast(make)
	if CanCraft(make.spell) then return nil end
	return Opener(make.skill)
end

-- For a crafting errand's row: puts Spec.lua's secure button over it, which opens the profession if needed and then
-- shows the recipe.
function ns.MakeOver(row, make, errand)
	local spec, cast = ns.Spec, MakeCast(make)
	if spec and spec.KeyOver then
		spec.KeyOver(row, nil, errand, cast == nil, cast, function() ns.MakeNow(make) end)
	end
end

-- The same for a menu row, but it also starts crafting. Does nothing when the profession is open or you're in combat.
function ns.MakeEntry(entry, make)
	local cast = not InCombatLockdown() and MakeCast(make)
	if cast then entry:SetSecure({ type = "spell", spell = cast }, function() ns.MakeNow(make, true) end) end
end

-- Does what ns.TakeHint says: makes the stop your next one, undoes that, or crafts.
function ns.TakeStop(stop)
	if stop.make then
		ns.MakeNow(stop.make, true)
	elseif stop.kind == "guide" then
		R.TakeStep(stop, not stop.taken)
	else
		R.Take(stop, not stop.taken)
	end
end

-- Writes the menu of one stop. What it has depends on the kind:
--   quest, zone     go there, then the quest's rows
--   guide step      go there, mark done, skip, its dungeon, its links, then its quests' rows
--   errand          go there, the errand's rows such as "Not now", turn it off
--   place you added the rows Plan.lua writes (stop.menu)
local function StopMenu(root, stop)
	if not stop or stop.sample then return end
	local SAY = ns.SAY
	-- Adds the rows that send the place to someone. With a single quest, QuestActions puts them before "On your
	-- screen". Otherwise they go last.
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
			-- The step's title is the header, like on its row, and its number goes below.
			local ok, title = pcall(R.Describe, stop)
			step, heading = heading, ok and type(title) == "string" and title or heading
			if step == heading then step = nil end
			-- The menu cuts long headers, so only the name stays there. The verb and the part in brackets go below too.
			local verb, name, tail = ns.Long.Split(heading)
			if verb then
				heading = name
				local does = tail and ("%s (%s)"):format(verb, tail) or verb
				step = step and (does .. ", " .. step) or does
			end
		end
		title = Head(root, heading, HEAD_GLYPH[stop.kind] or "point", step and zone and (step .. ", " .. zone) or step or zone)
	end
	if stop.kind == "guide" then
		local index = stop.view.step.index
		local take = ns.TakeHint(stop)
		local taking = take ~= nil and not stop.taken
		if take then
			local entry = Row(root, take, stop.taken and "back" or "route", function() ns.TakeStop(stop) end)
			if taking then entry:SetPrimary() end
		end
		if stop.taken then ns.TakenMenu(root, stop) end
		local done = Row(root, SAY.done, "done", function() G.MarkDone(index, true, stop.view.guide) end)
		if not taking then done:SetPrimary() end
		Row(root, SAY.skip, "skip", function() G.Skip(index, stop.view.guide) end)
		-- For a quest its giver doesn't offer. With an NPC, GuideTalk.lua notices that by itself. An object with nothing
		-- to give opens no quest list, so there you need this row. It drops the quest and all its steps.
		for _, line in ipairs(stop.view.lines or {}) do
			if line.command == "accept" and line.id and not line.done and not line.dropped and ns.NotOffered then
				Row(root, "Not offered", "skip", function() ns.NotOffered(line.id) end)
					:SetTooltip(("Skip %s and its steps."):format(D.Name("quests", line.id) or "this quest"))
			end
		end
		local dungeon = ns.Detour(G.Dungeon(index, stop.view.guide))
		if ns.CanRecruit(dungeon) then
			Row(root, "Find a group for " .. dungeon.name, "group", function() ns.Recruit(dungeon) end)
		else
			-- Outside dungeons, one row for each quest the step has you accept.
			for _, line in ipairs(stop.view.lines or {}) do
				if line.command == "accept" and line.id and not line.done and not line.dropped and not L.Has(line.id) then
					FindGroupFor(root, line.id, D.Name("quests", line.id) or ("Quest " .. line.id), stop)
				end
			end
		end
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
		-- For items the step wants from the auction house: farm them instead, or go back to buying.
		if ns.Stock then ns.Stock.StopMenu(root, stop) end
		QuestMenus(root, stop, heading, { place = Place })
	elseif stop.kind == "errand" or stop.kind == "way" then
		local take = ns.TakeHint(stop)
		if take then
			local entry = Row(root, take, (stop.make and "action") or (stop.taken and "back") or "route", function() ns.TakeStop(stop) end)
			if not stop.taken then entry:SetPrimary() end
			if stop.make then ns.MakeEntry(entry, stop.make) end
			if stop.short then
				entry:SetDetail(("you're %s short"):format(UI.Money(stop.short, false, 11)))
			elseif stop.risky and not stop.taken then
				entry:SetDetail(("level %d mobs there"):format(stop.risky))
			end
		end
		if stop.menu then stop.menu(root) end
		Place(root)
		-- Turns this errand off for this character.
		if stop.kind == "errand" and R.CanHush(stop.errand) then
			Row(root, SAY.off, "hide", function() R.Hush(stop.errand, true) end)
				:SetTooltip("Turn it back on under Errands, in this menu.")
		end
		-- Rows that can't be undone, such as Plan.lua's "Clear my route".
		if stop.menuEnd then
			root:CreateDivider()
			stop.menuEnd(root)
		end
	elseif stop.kind ~= "fly" then
		-- "heading": it's already your next stop. "mine": it is because you picked it.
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
	-- Rows from other addons.
	local lines = Shy.PlaceLines
	if lines and lines.Any() and stop.map and stop.x then
		local first = stop.actions and stop.actions[1]
		lines.Write(root, { map = stop.map, x = stop.x / 10000, y = stop.y / 10000, title = heading or stop.title,
			quest = first and type(first.id) == "number" and first.id or nil })
	end
end
ns.StopMenu = StopMenu

-- Adds the switches other files registered for a section (ns.CardSwitch). keptOnly: only the ones that still do
-- something with leveling help off.
local function Switches(root, section, keptOnly)
	for _, switch in ipairs(ns.cardSwitches or {}) do
		if switch.section == section and (switch.kept or not keptOnly) then
			local ok, err = pcall(switch.write, root)
			if not ok then geterrorhandler()(err) end
		end
	end
end

-- The sections of the Errands submenu, which has a checkbox for every errand. always: shows all its switches even with
-- leveling help off. "off" lists the errands turned off from an errand's menu (Route.lua).
-- The menu hides a section with nothing in it.
-- This is on ns because the file is near the limit of 200 locals.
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

-- Menu rows for the whole window. Shy.HUD adds Settings, the lock and Edit Mode after them.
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

-- Menu rows for the header tools that don't fit right now (UI.HeadTools). cut: the notes button fits, but not its
-- count.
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

-- The header's right-click menu, also used for ShyDock's deck while the card is in it. ns.SwapMenu switches to the
-- other tracker.
local function HeadMenu(root)
	LeftOut(root)
	ns.SwapMenu(root)
	CardMenu(root)
end

-- A row's right-click menu. With no stop (an empty window), it's the menu for the whole window.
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

-- For GuideButtons.lua. Its secure buttons can't be children of the card, so they're placed over it with these:
--   CARD_HEAD       down from the box's top to the space for the buttons (card.dock). Every fill and scroll updates it.
--   CARD_DOCK_LEFT  where that space starts from the left.
--   CARD_GUTTER     where the step's item buttons go, under the dial: x is the rail's middle, y is from CARD_HEAD.
ns.CARD_WIDTH, ns.CARD_PAD, ns.CARD_HEAD, ns.CARD_DOCK_LEFT = WIDTH, PAD, STRIP + 6 + LEAD_HEAD, GUTTER
ns.CARD_GUTTER = { x = RAIL, y = DIAL + 8 - LEAD_HEAD }
function ns.CardBox() return box, box ~= nil and Shown() end
-- The visible part of the card's body: how far below the box's top it starts, and its height. nil when it's hidden.
function ns.CardView()
	if not card then return nil end
	return card:View()
end
-- Whether the card shows the route's first stop as its lead. False when a search put another stop there, or when the
-- card is folded.
function ns.CardLeads() return card ~= nil and card.leads ~= false and ns.char.questsShut ~= true end

function ns.CardWidth() return card and card:GetWidth() or WIDTH end

-- Fills the on-screen card and updates what depends on it. laid: the card is already filled, so skip that part.
local function Fill(laid)
	-- Folded, the card has no resize handles. HUD.Folded must run before a folding fill, or the grip gives the card its
	-- open height again. When opening, it must run after, so the handles match the new size.
	local folded = box and ns.char.questsShut == true and not card.docked
	if folded then Shy.HUD.Folded(box, true) end
	if not laid then card:Fill(R.stops) end
	ns.CARD_HEAD = card:DockHead()
	if box then Shy.HUD.Folded(box, ns.char.questsShut == true and not card.docked) end
	if box and not folded then Shy.HUD.Folded(box, false) end
	-- The secure buttons don't move with the card, so place them again.
	local buttons = ns.GuideButtons
	if buttons and buttons.Stand then buttons.Stand() end
end

-- GuideButtons.lua calls this with the space its buttons need.
--   height  the block under the lead's header
--   rooms   the space for each group of target buttons, by G.TaskKey: { tall, names }
--   said    rooms as one text, to see if they changed
--   gutter  the height of the item buttons under the dial, or 0
-- After a fill in combat (card.fought) it always fills again, since the buttons couldn't move then.
function ns.SetCardDock(height, rooms, said, gutter)
	gutter = gutter or 0
	if not card or (card.dock == height and card.roomsSaid == said and card.gutter == gutter and not card.fought) then return end
	card.dock, card.rooms, card.roomsSaid, card.gutter, card.fought = height, rooms, said, gutter, nil
	Fill()
end

-- For GuideButtons.lua, all by G.TaskKey: the counts the lead shows, and where the space for each one's buttons starts,
-- down from CARD_HEAD.
function ns.CardClaims() return card and card.claims or nil end
function ns.CardSlots() return card and card.slots or nil end
-- For a count whose only button covers its line: { tall = the line's height, mark = the mark's x }.
function ns.CardSpans() return card and card.spans or nil end

-- Folds or opens the card.
function ns.CollapseQuests(shut)
	ns.char.questsShut = shut and true or false
	ns.Apply()
end

function ns.ApplyCard()
	if not box then return end
	Fill()
	Shy.HUD.Update(box)
end

-- The card's default place, used when no ShyDock layout places it: under the minimap, where the game's tracker is.
-- x, y: from the screen's top right, when there's no map to measure. seam: the gap to what's next to it. bars: the
-- action bars that can be at the right edge of the screen.
local OWN = { x = -40, y = -230, seam = 4, bars = { "bar4", "bar5" } }

-- The last known edges of each bar or map frame: { left, bottom, right, top, on = shown }, in UIParent units. In combat
-- these values can be secret, and then we use the last ones.
local read = setmetatable({}, { __mode = "k" })
local function LastRead(bar)
	local seen = read[bar]
	if not (seen and seen.on) then return nil end
	return seen[1], seen[2], seen[3], seen[4]
end
-- Returns a frame's left, bottom, right and top, or nil when it's hidden. always: also read a hidden frame.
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

-- Works out the default place, also for our tracker (Objectives.lua). Returns the anchor, and true if side bars are in
-- the way, which puts it beside them instead of under the map.
-- wide: the window's width on the screen. live: use where the map is now, not its default place.
function ns.QuestHome(wide, live)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local right, top = sw + OWN.x, sh + OWN.y
	local skin = Shy.addons.Skin
	local left, bottom, panelRight
	if skin and skin.MinimapPanel then left, bottom, panelRight = skin:MinimapPanel(not live) end
	if left then
		right, top = panelRight, bottom - OWN.seam
	elseif MinimapCluster then
		-- The game's minimap, without ShySkin's panel.
		left, bottom, panelRight = BarEdges(MinimapCluster)
		if left then
			local dx, dy = 0, 0
			if not live then dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(MinimapCluster)) end
			right, top = panelRight + dx, bottom + dy - OWN.seam
		end
	end
	-- Go below any info bars docked under the map.
	if left and MinimapCluster then top = top - Shy.HUD.Stacked(Shy.HUD.Adopted(MinimapCluster), "BOTTOM") end
	-- How far ShyDock's border goes past a bar's sides.
	local reach = Shy.Console.Reach() or 0
	-- If the card would cover a side bar, it goes to the left of the bars instead, with its top level with theirs.
	-- besideLeft, besideTop: the left and top edges of the bars found so far.
	local besideLeft, besideTop
	for _, id in ipairs(OWN.bars) do
		local bar = Shy.Bars.Get(id)
		local left, bottom, barRight, barTop
		-- Checks if the bar is turned on, not if it's visible, so a vehicle hiding it doesn't move the card.
		if bar and bar.frame and Shy.Bars.Stands(id) then left, bottom, barRight, barTop = BarEdges(bar.frame, true) end
		if left and bottom < top and left - reach < right and barRight > right - wide then
			besideLeft = math.min(besideLeft or left, left)
			besideTop = math.max(besideTop or barTop, barTop)
		end
	end
	if besideLeft then
		right = besideLeft - reach - OWN.seam
		-- Lining up with the bars matters more than the gap under the map, but never go over the map itself.
		local mapFoot = left and top + OWN.seam
		top = besideTop + reach
		if mapFoot then top = math.min(top, mapFoot) end
	end
	return { "TOPRIGHT", "TOPRIGHT", right - sw, top - sh }, besideLeft ~= nil
end

local function OwnHome(live)
	return ns.QuestHome(box and box:GetWidth() * box:GetScale() or WIDTH, live)
end

-- seat.beside: true if the card goes beside the side bars, false if it docks under the map, nil before the first check.
-- Decide updates it and returns true if it changed.
-- Only Rehome and the first DockHost run it. The HUD also places the card every time its size changes, and checking
-- then could catch a bar that's hidden for a moment and dock the card on top of it.
local seat = {}
local function Decide()
	local _, beside = OwnHome(true)
	if seat.beside == beside then return false end
	local was = seat.beside
	seat.beside = beside
	return was ~= nil
end

-- Updates the default place after the map or a bar changed. Doesn't move the card while it's in the deck.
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
	-- How the card gets its size. Shy.HUD's grip resizes the box while you drag and saves the size, and the card fills
	-- itself to match (Flowed). Until you size it, its height is what its first few items need (card.few), limited to a
	-- share of the screen (card.room). Laid gives that size to the HUD as the default. Anything that doesn't fit scrolls.
	--   least, most  the narrowest and widest you can drag it
	--   short        the lowest limit for its height
	--   past         how far the handles reach outside its edge
	--   share, room  the default height limit: this share of the screen's height, but at least room
	--   settle       seconds after login before the first items are measured, so the route is ready
	local SIZE = { least = Shy.HUD.COLUMN_LEAST, most = 520, short = 120, past = 5, share = 0.5, room = 240, settle = 5 }
	local least = { SIZE.least, SIZE.short }   -- the grip's minimum size. Laid updates the height.
	local given            -- the width ShyDock's deck wants, while the card is in it
	local flown            -- the last size from the grip, { w, h } in the box's units
	local sizing = false   -- true while you drag one of the box's handles
	local worn = false     -- the height limit of the last fill
	local wornSized        -- whether that limit was a height you set
	local capped           -- the height limit from a layout, in UIParent units, or nil
	-- While a layout has less room than usual: the height down to the room's foot, and how much is missing, in UIParent
	-- units. Otherwise nil. See box.room.
	local tight, missing
	-- The size and place the HUD saved for the box.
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
	-- The height you set, or nil if you never sized it.
	local function Most()
		if sizing then return flown and flown.h end
		local kept = Kept()
		return kept and kept.h or nil
	end
	-- The height limit when you haven't sized it, in the box's units.
	local function Share()
		local scale = box:GetEffectiveScale()
		local screen = UIParent:GetHeight() * UIParent:GetEffectiveScale() / (scale > 0 and scale or 1)
		return math.max(SIZE.room, math.floor(screen * SIZE.share + 0.5))
	end
	-- Limits a height to what the layout allows (box.room), in the box's units.
	local function Capped(tall)
		if not capped then return tall end
		local scale = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		return math.min(tall, math.max(SIZE.short, math.floor(capped / (scale > 0 and scale or 1) + 0.5)))
	end
	local function Units(tall)
		local scale = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		return tall / (scale > 0 and scale or 1)
	end
	-- The height you set. While `tight` is set it ends where the room does, or where it ended before if that's lower. The
	-- saved height doesn't change.
	local function Within(most)
		if not (most and tight) or sizing then return most end
		return math.min(most, math.max(Units(tight), most - Units(missing)))
	end
	-- Fills the card again if its width or height limit changed.
	local function Wear()
		if not card then return end
		local wide, most = Wide(), Within(Most())
		local room, sized = most or Capped(Share()), most ~= nil
		local fit = math.abs(card:GetWidth() - wide) >= 0.5
		if not fit and room == worn and sized == wornSized then return end
		worn, wornSized = room, sized
		if fit then card:Fit(wide) end
		Fill(fit)
	end
	-- The grip calls this when it resizes the box: on a drag, when a saved size is applied, and on "Reset size".
	local function Flowed(_, w, h)
		flown = { w = w, h = h }
		Wear()
		-- When folded or in the deck, the box must match the card, except while you drag.
		if box.folded or (card.docked and not sizing) then Shy.HUD.Resize(box, card:GetWidth(), card:GetHeight()) end
	end
	-- Runs after every fill, with the card's size. Outside the deck, HUD.Made takes it as the default size and applies
	-- that or the one you saved. While you drag, the grip controls the size.
	local function Laid(w, h)
		if card and not box.folded then least[2] = card.least or math.min(SIZE.short, h) end
		if sizing then return end
		if not card or card.docked or box.folded or not Shy.HUD.Made then
			Shy.HUD.Resize(box, w, h)
			return
		end
		Shy.HUD.Made(box, WIDTH, h)
	end

	-- The frame it docks under: the minimap. nil while it's in the deck, or while it goes beside the side bars.
	local function DockHost()
		if card and card.docked then return nil end
		if seat.beside == nil then Decide() end
		if seat.beside then return nil end
		return MinimapCluster and Shy.HUD.Adopted(MinimapCluster) or nil
	end

	-- Runs Rehome half a second after the map, a bar or the screen changed, once they have settled.
	local due = false
	local rehome = Shy.Clocked("card: place", function()
		due = false
		Rehome()
	end)
	local function RehomeSoon()
		if due then return end
		due = true
		C_Timer.After(0.5, rehome)
	end
	for _, id in ipairs(OWN.bars) do Shy.HUD.WhenPlaced("shybars." .. id, RehomeSoon) end

	box = Shy.HUD.Create({
		id = "shyquest",
		group = "screen",
		title = "Quests",
		width = WIDTH,
		height = 120,
		point = (OwnHome()),
		shown = Shown,
		-- The on/off switch in Edit Mode.
		switch = {
			get = function() return T.db.card.shown ~= false end,
			set = function(on) Shy.Settings.Change("Quest", "card.shown", on) end,
			hint = "Your next step and your quests",
		},
		hang = true,   -- grows downward, so the header doesn't move
		dock = { to = DockHost, side = "BOTTOM", label = "Under the map" },
		host = true,   -- other pieces can dock to it, such as the menu
		-- The fold button in ShyDock's deck.
		toggle = {
			label = "Quests",
			caret = true,
			tip = ns.QUESTS_TIP,
			onText = "Fold the quests away",
			offText = "Open the quests",
			get = function() return ns.char.questsShut ~= true end,
			-- Not in the deck while the quest window is off. Our other tracker isn't part of the deck.
			wanted = function() return T.db.card.shown ~= false end,
			menu = HeadMenu,
			set = function(on) ns.CollapseQuests(not on) end,
		},
		-- ShyDock's deck sets the card's width here. own: the card left the deck, so its saved width applies again.
		fit = function(_, w, own)
			given = not own and w or nil
			Wear()
		end,
		-- Runs when the card enters or leaves the deck.
		docked = function(_, on)
			if on and Shy.Console.Present() then
				card:Dock(true, Shy.Console.DeckHeader())
			else
				card:Dock(on)
			end
			-- Its default place wasn't updated while it was in the deck.
			if not on then RehomeSoon() end
			Wear()
			ns.CARD_HEAD = card:DockHead()
			-- Moves the resize handles to the deck's panel, or back to the card.
			local grip = Shy.HUD.Grip and Shy.HUD.Grip(box)
			if grip then grip:Follow() end
		end,
	})
	local placer = CreateFrame("Frame")
	-- After combat too, because frame positions can be secret in it.
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
		"PLAYER_REGEN_ENABLED" }) do
		placer:RegisterEvent(event)
	end
	Shy.Entered(placer)
	placer:SetScript("OnEvent", function(_, event)
		if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then Wear() end
		RehomeSoon()
	end)
	Shy:On("SHY_BARS", function(what)
		if what.shown or what.grid or what.list then RehomeSoon() end
	end)
	-- You moved a side bar.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if not (moved and moved.foreign) then return end
		for _, id in ipairs(OWN.bars) do
			local bar = Shy.Bars.Get(id)
			if bar and bar.frame == moved.foreign then return RehomeSoon() end
		end
	end)
	Shy:On("SHY_HUD_LAYOUT", RehomeSoon)
	Shy:On("SHY_CONSOLE", RehomeSoon)
	-- The gamepad screen has no side bars.
	Shy:On("SHY_PAD_SCREEN", RehomeSoon)
	-- An info bar was docked under the map, or left it.
	Shy:On("SHY_HUD_STACK", function(host)
		if host and MinimapCluster and host == Shy.HUD.Adopted(MinimapCluster) then RehomeSoon() end
	end)
	-- The map's panel moved or changed. No delay here, or the card would lag behind the map while you drag it.
	Shy:On("SHY_MINIMAP_PLACED", function()
		if Shy.HUD.InHand() or not InCombatLockdown() then Rehome() else RehomeSoon() end
	end)
	-- Immersion fades the HUD. This keeps the next step readable.
	local immersion = Shy.Immersion
	if immersion and immersion.Watch then immersion.Watch("quest", box) end
	-- The XP strip has the window's menu. Shift-click shares your XP, as in ShyXP.
	ns.XP.onStrip = function(owner, strip)
		if owner ~= card then return end
		ns.HudMenu(box, strip, function(root) RowMenu(root, strip) end, strip)
		strip:HookScript("OnMouseUp", function(_, button)
			if button == "LeftButton" and IsShiftKeyDown() and not Shy.HUD.WasDragged(box) then ns.XP.Share() end
		end)
	end
	card = ns.CreateCard(box, Laid)
	card.fold:SetBox(box)   -- low on the screen the window opens upward, and the caret points that way
	card:SetPoint("TOPLEFT")
	card.refill = Fill
	-- card.manage(frame, menu, row): gives a child frame a right-click menu.
	--   menu  function(root) that writes the rows. nil: the lead's menu.
	--   row   the row the menu opens from (ns.HudMenu). nil: the lead, or the mouse if menu is given. false: the mouse.
	card.wasDragged = function() return Shy.HUD.WasDragged(box) end
	card.manage = function(frame, menu, row)
		if row == nil and not menu then
			row = function()
				local first = card.first
				return first.stop ~= nil and first:IsShown() and first or nil
			end
		end
		ns.HudMenu(box, frame, function(root)
			if menu then
				menu(root)
			else
				RowMenu(root, card.first)
			end
		end, row or nil)
	end
	Shy.HUD.Manage(box, card.titlebar, HeadMenu)
	if ns.GuideList then ns.GuideList.Create(card) end
	-- Whether you sized the card, and how tall it may get. A height you set always wins, in the deck too.
	card.sized = function() return Most() ~= nil end
	card.room = function()
		return Within(Most()) or Capped(Share())
	end
	-- The height the card has to stay in, even if errands have to be left out for it. nil: no such limit.
	card.most = function()
		if not tight or sizing or (missing or 0) <= 0 and Most() then return nil end
		return Within(Most()) or Units(tight)
	end
	-- A layout calls this to limit how tall the card gets by itself, in UIParent units. nil removes the limit. It doesn't
	-- affect a height you set.
	--   most, less   only while something else takes part of the card's room, like the open menu: the height down to the
	--                room's foot, and how much is taken. The card stays inside of `most`, also with a height you set
	box.room = function(tall, most, less)
		if capped == tall and tight == most and missing == less then return end
		local was = tight
		capped, tight, missing = tall, most, less
		-- Wear only looks at the size, and errands may have to come or go at the same size.
		if was ~= most then worn = false end
		Wear()
	end
	-- True while the body must not scroll: in combat with GuideButtons.lua's buttons showing, since they can't move.
	card.held = function()
		local buttons = ns.GuideButtons
		return InCombatLockdown() and buttons ~= nil and buttons.Up ~= nil and buttons.Up()
	end
	card.scrolled = function()
		ns.CARD_HEAD = card:DockHead()
		local buttons = ns.GuideButtons
		if buttons and buttons.Follow then buttons.Follow() end
	end
	-- card.few: the height of the first few items (Tally), saved per character so the window doesn't change size with
	-- every step. It's measured a few seconds after login, and again after a theme or layout change or "Reset size".
	card.few = ns.char.cardFew
	local function Keep()
		if card.few or Most() or not card.fourth then return end
		card.few = card.fourth
		ns.char.cardFew = card.few
	end
	local measuring, settled = false, false
	local function Measure()
		-- Login also applies the theme and places, which isn't a change.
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
	if Shy.HUD.Grip then
		-- corners = "foot": the top corners' handles stay small, because the header's tools are there.
		Shy.HUD.Grip(box, {
			over = card, flow = Flowed, min = least, max = { SIZE.most }, corners = "foot", past = SIZE.past,
			tip = "Drag to make your quests wider or taller.",
		})
		Shy:On("SHY_HUD_MOVING", function(moving)
			if moving == box and Shy.HUD.Sizing() then sizing = true end
		end)
		Shy:On("SHY_HUD_MOVED", function(moved)
			if moved ~= box or not sizing then return end
			sizing = false
			Wear()
		end)
		-- The saved size may have changed, such as by another layout or "Reset size". If you no longer have a size of your
		-- own, the first items are measured again.
		local had = Most() ~= nil
		hooksecurefunc(Shy.HUD, "Apply", function(placed)
			if placed ~= box then return end
			local has = Most() ~= nil
			if had and not has then Measure() end
			had = has
			Wear()
		end)
	end

	-- A right-click on empty space opens the lead's menu, from the lead's row so you can see what it's for. In an empty
	-- window the menu opens at the mouse.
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
			-- CardHover.Show returns false for stops it has no layout for.
			if self.stop and not (ns.CardHover and ns.CardHover.Show(self, self.stop, card)) then Tips.ShowStop(self, self.stop) end
			-- Shows the route to this stop on the open world map (Pins.lua).
			local from = debugprofilestop()
			if self.stop and ns.RevealWay then ns.RevealWay(self.stop) end
			-- Some errands need a secure click, so they put a secure button over the row (Spec.lua).
			if self.stop and self.stop.over then self.stop.over(self) end
			Shy.Clock("card: row hover, map highlight and button"):Lap(debugprofilestop() - from)
		end)
		row:SetScript("OnLeave", function(self)
			self.over = false
			ns.CardLit.Row(self)
			if ns.CardHover then ns.CardHover.Hide(self) end
			if ns.RevealWay then ns.RevealWay(nil) end
		end)
		-- What a left-click does, in order: with chat open, Shift-click links the quest there. A quest opens on the map
		-- with its page. An errand with a click function runs that. Otherwise the row's tooltip is pinned or unpinned, and
		-- a stop without one (a zone) becomes your next stop.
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
	-- Gamepad: the View button jumps to the card's first row. The cursor skips the card frame itself, which can be
	-- clicked everywhere, and only stops on its rows, links and tools.
	local ui = Shy.UI
	if ui.PadPiece then
		ui.PadSkip(card, true)
		-- foot: the panel to put the button hints on. In the deck, that's the deck's.
		ui.PadPiece(box, { foot = function() return card.column end, first = function()
			for _, row in ipairs(card.rows) do
				if row.stop and row:IsVisible() then return row end
			end
			local way = card.first.way
			return way and way:IsVisible() and way or nil
		end })
	end

	-- ns.Recount: a quest's count changed but the route didn't. Updates the counts once per frame, because a kill's
	-- count, XP and loot all arrive in the same frame.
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

	-- After quests were tracked or untracked: fills the card again, once per frame, if that changes what it shows.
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

-- Fills a preview card with your route, or with sample stops when there is none.
function ns.FillPreview(preview)
	preview:Fill(#R.stops > 0 and R.stops or Sample())
end
