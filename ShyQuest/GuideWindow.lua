-- The guide's steps on the card, after its route: every step of the current guide still ahead of you, one short row
-- each, in the body that scrolls (Card.lua lays the card out and asks for heights). With the whole guide open
-- (ns.char.guideFull) the steps behind you are listed too, with a progress strip over them.
--
-- Hundreds of steps, few rows: only the rows in sight exist. Each is a frame of a small pool, filled as it comes into
-- sight and placed again as the body scrolls (GL.Place). Every row is ROW tall, so where a step stands is its place
-- in the list times ROW, and nothing is measured.
--
-- Which steps are listed depends on how each stands. That is worked out a slice a frame (Sweep), not all at once:
-- the list is laid from what was known and laid again only if the sweep changes it.
--
-- The filter box finds steps by every word they hold: who, the quests, the guide's lines, what each quest asks and
-- its story. The words stand in a Shy.Search.Text made a slice a frame once a guide is shown.

local ADDON, ns = ...
local G, D = ns.Guide, ns.Data
local UI = Shy.UI
local C = UI.colors

-- WIDTH, PAD, GUTTER, RAIL, MARK: as Card.lua has them. ROW: a row, its name over one line. NODE: its mark's middle
-- under its top. HEAD: its line's top. STRIP, PERCENT: the progress strip and its share. SLICE: ms a frame spent
-- sweeping or indexing. FADE: the body coming back after a jump to its top. HEADING, LIP: a heading's row and its
-- words' drop into it, as the card's. GO, GO_TALL: the button on a row of what is set aside.
local K = {
	WIDTH = 270, PAD = 10, GUTTER = 46, RAIL = 23, MARK = 22,
	ROW = 30, PAST = 32, NODE = 12, HEAD = 16, STRIP = 14, PERCENT = 28, SLICE = 1.5, FADE = UI.MOTION.slow, CUT = 44,
	HEADING = 14, LIP = 3, GO = 76, GO_TALL = 22,
}
K.BAR = K.WIDTH - K.PAD * 2 - K.PERCENT - 4
local FILL = Shy.MEDIA .. "Bar"

-- The words of a step, by field and weight; and the words typed before a colon for each.
local FIELDS = { { "who", 10 }, { "quest", 8 }, { "step", 6 }, { "asks", 3 }, { "story", 2 } }
local NAMES = { who = "who", npc = "who", from = "who", quest = "quest", name = "quest", step = "step",
	asks = "asks", goal = "asks", story = "story", text = "story" }
local SAID = { asks = "quest goal", story = "quest text" }   -- what a find there is called at the row's right
local QuestWords
local GLASS = "|TInterface\\Common\\UI-Searchbox-Icon:12:12:0:-1|t "

local GL = {}
ns.GuideList = GL

local card, list, progress, pastHead
local pool = {}            -- rows by slot
local items = {}           -- the steps listed, by their index in the guide
local count = 0
local listTop = 0          -- where the list stands in the body
local query                -- the filter as parsed, or nil
local wanted               -- a step to bring into sight once laid (0: back to the body's top)
local pastOpen = false     -- whether earlier (done / skipped) steps are unfolded in whole-guide mode
local pastDone, pastSkipped, pastTotal, showPast = 0, 0, 0, false
local states = { guide = nil, of = {}, key = nil, at = 1 }   -- how each step stands, swept
local views = { stamp = -1, guide = nil, of = {} }           -- each step as shown, while the guide stands as it did
local words = { guide = nil, index = nil, at = 1, made = false, ranges = {}, cut = {} }   -- the guide's words

local function Clicked(mouse)
	return mouse == "LeftButton" and not (card.wasDragged and card.wasDragged())
end

-- The step the guide is on itself (nil: it is done).
local function LiveIndex()
	local place = ns.Route.GuidePlace and ns.Route.GuidePlace()
	if place then return place end
	return G.waiting and G.waiting.step.index or nil
end

local function IsLive(index)
	for _, entry in ipairs(G.active) do
		if entry.step.index == index then return true, entry.side end
	end
	return false
end

-- A step as shown, kept while the guide stands as it did (G.stamp). nil, state for one that isn't shown now.
-- (What they read is noted, views.read: a refresh that reads the guide the same moves the stamp if it reads otherwise.)
local function View(index)
	if views.stamp ~= G.stamp or views.guide ~= G.current or views.tint ~= G.tint or not views.read then
		views.stamp, views.guide, views.tint = G.stamp, G.current, G.tint
		views.read = G.Reading and G.Reading("window") or {}
		wipe(views.of)
	end
	local kept = views.of[index]
	if not kept then
		local view, state
		if G.Noting then view, state = G.Noting(views.read, G.View, index) else view, state = G.View(index) end
		kept = { view = view, state = state }
		views.of[index] = kept
	end
	return kept.view, kept.state
end

-- How steps stand

-- What a step's state hangs on: the log, what is offered, your place, your level. Changed, the sweep starts again.
local function StateKey()
	local L = ns.Log
	return ("%s:%s:%s:%s"):format(L.stamp, L.version, tostring(LiveIndex()), L.Level() or 0)
end

local Sweep
local sweeping = false
local function SweepSoon()
	if sweeping then return end
	sweeping = true
	C_Timer.After(0, Sweep)
end

-- A slice of steps judged a frame, from the start of the guide. Done, the card is laid again if the list would change.
Sweep = Shy.Clocked("ShyQuest guide list: steps judged", function()
	sweeping = false
	local guide = G.current
	if not guide or states.guide ~= guide then return end
	local counted, from = G.Counted(guide), debugprofilestop()
	local total = #guide.raw
	local changed = false
	while states.at <= total do
		local index = states.at
		if counted[index] then
			local state = G.State(index) or "skip"
			if states.of[index] ~= state then
				states.of[index] = state
				changed = true
			end
		end
		states.at = index + 1
		if debugprofilestop() - from > K.SLICE then break end
	end
	if states.at <= total then
		if changed then states.dirty = true end
		return SweepSoon()
	end
	if (changed or states.dirty) and card and card.Refill then
		states.dirty = false
		card:Refill()
	end
end)

-- Starts the sweep again when what states hang on has changed; what was known stands until it is through.
local function Judge()
	local guide = G.current
	if states.guide ~= guide then
		states.guide, states.key, states.at = guide, nil, 1
		wipe(states.of)
	end
	local key = StateKey()
	if states.key ~= key then
		states.key, states.at = key, 1
		SweepSoon()
	end
end

-- The words

local function Plain(text) return text and UI.PlainText(text) or nil end

-- The words of one step, added to the index.
local function AddWords(index)
	local view = G.Read(index)
	if not view then return end
	local texts, quests, lines, asks, story = {}, {}, {}, {}, {}
	for _, action in ipairs(view.actions or {}) do
		if action.title then quests[#quests + 1] = action.title end
		local offer = action.id and D.Offer(action.id)
		if offer and offer.says then asks[#asks + 1] = D.Says(offer.says) end
		local said = action.id and ns.data.stories and ns.data.stories[action.id]
		if said then story[#story + 1] = D.Says(said) end
	end
	for _, line in ipairs(view.lines) do lines[#lines + 1] = Plain(line.text) end
	texts.who = view.who
	texts.quest = table.concat(quests, " \194\183 ")
	texts.step = table.concat(lines, " \194\183 ")
	texts.asks = table.concat(asks, " \194\183 ")
	texts.story = table.concat(story, " ")
	words.index:Add(index, texts)
end

local Index
local indexing = false
-- A slice of the guide's steps put into the index a frame. now: all that is left at once (a search waits on it).
local function MakeWords(now)
	local guide = G.current
	if words.guide ~= guide then
		words.guide, words.at, words.made = guide, 1, false
		words.index = Shy.Search and Shy.Search.Text(FIELDS)
	end
	if words.made or not guide or not words.index then return end
	local counted, from = G.Counted(guide), debugprofilestop()
	while words.at <= #guide.raw do
		if counted[words.at] then AddWords(words.at) end
		words.at = words.at + 1
		if not now and debugprofilestop() - from > K.SLICE then return Index() end
	end
	words.made = true
end
Index = function()
	if indexing then return end
	indexing = true
	C_Timer.After(0, function()
		indexing = false
		MakeWords(false)
	end)
end
MakeWords = Shy.Clocked("ShyQuest guide list: words", MakeWords)

-- The steps found for what was typed, in the guide's order: index -> true.
local found = {}
local function Find(typed)
	wipe(found)
	MakeWords(true)
	if not words.index then return nil end
	local q = Shy.Search.Parse(typed, NAMES)
	local ids, n = words.index:Find(q)
	for i = 1, n do found[ids[i]] = true end
	return q
end

-- What a find says on its row: the step's name lit, and a line with the words found lit (cut round them where the
-- find was in the quest's own words, with where it was found at the right).
local LIT = "|cff%02x%02x%02x"
local function Lit(text, field)
	if not (query and text) then return text end
	local out = words.index:Ranges(text, words.ranges, field)
	if #out == 0 then return text end
	local hot = C.hot
	return Shy.Search.Mark(text, out, LIT:format(hot[1] * 255, hot[2] * 255, hot[3] * 255), "|r")
end

local function Found(index)
	local field = words.index:Field(index)
	if field ~= "asks" and field ~= "story" then return nil end
	local view = G.Read(index)
	if not view then return nil end
	local texts = {}
	for _, action in ipairs(view.actions or {}) do
		local offer = action.id and D.Offer(action.id)
		local said = field == "asks" and offer and offer.says or field == "story" and ns.data.stories and ns.data.stories[action.id]
		if said then texts[#texts + 1] = D.Says(said) end
	end
	local text = table.concat(texts, " ")
	local ranges = words.index:Ranges(text, words.ranges, field)
	local cut, at = Shy.Search.Cut(text, ranges, K.CUT, words.cut)
	local hot = C.hot
	return Shy.Search.Mark(cut, at, LIT:format(hot[1] * 255, hot[2] * 255, hot[3] * 255), "|r"), SAID[field]
end

-- Rows

-- A step's stop, as the card's rows have it: its own on the route if it has one, else one for it.
local function StopFor(index, view, state)
	for _, each in ipairs(ns.Route.stops) do
		if each.kind == "guide" and each.view.step.index == index and (each.view.guide or G.current) == G.current then return each end
	end
	if state ~= "todo" then return nil end
	local stop = { kind = "guide", view = view, map = view.map, x = view.x, y = view.y, actions = view.actions or {} }
	stop.taken = ns.Route.TakenAt(index) ~= nil or nil
	return stop
end

local function RowMenu(root, row)
	local index, state, view = row.index, row.state, row.view
	if not view then return end
	local live = LiveIndex()
	local ahead = live ~= nil and index > live
	-- The header, as the card's rows have it: the guide's glyph in your color, the step and its zone. No distance: the
	-- row shows it.
	local title = root:CreateTitle("Step " .. view.number)
	title:SetIcon(UI.MenuGlyph("guide", Shy.Theme.Accent))
	local zone = view.map and ns.World.MapName(view.map) or nil
	if zone then title:SetSub(zone) end
	-- Each entry with its glyph on the rail (UI.MenuGlyph), as the card's rows have them.
	local function Row(text, glyph, click)
		local entry = root:CreateButton(text, click)
		entry:SetIcon(UI.MenuGlyph(glyph))
		return entry
	end
	-- A step still to do can be taken, with the same row as in the quest window (Card.lua, ns.TakeHint): it is done
	-- after the steps you took already, and "Back to guide" restores the guide's order. Taking it is the menu's main
	-- action. With nothing to take, marking the step done is. The words are ns.SAY's.
	local SAY = ns.SAY
	local stop = StopFor(index, view, state)
	local take = stop and ns.TakeHint(stop)
	local taking = take ~= nil and not stop.taken
	if take then
		local entry = Row(take, stop.taken and "back" or "route", function() ns.TakeStop(stop) end)
		if taking then entry:SetPrimary() end
	end
	if stop and stop.taken and ns.TakenMenu then ns.TakenMenu(root, stop) end
	if state == "skipped" and view.skipped ~= index then
		-- Skipped along with the step that dropped its quest: undo that one.
		Row(("Go back to step %d to undo the skip"):format(G.Number(view.skipped)), "back", function() G.BackTo(view.skipped) end)
	elseif state == "skipped" then
		Row(ahead and "Don't skip it after all" or "Go back to this step", "back", function() G.BackTo(index) end)
		Row(SAY.done, "done", function() G.MarkDone(index, true) end)
	elseif state == "done" then
		if G.Returnable(index) then
			Row(ahead and "Not done after all" or "Go back to this step", "back", function() G.BackTo(index) end)
		end
		Row("Carry on from here", "first", function() G.StartAt(index) end)
	else
		if ahead then
			Row("Carry on from here", "first", function() G.StartAt(index) end)
		elseif index ~= live and G.Returnable(index) then
			Row("Go back to this step", "back", function() G.BackTo(index) end)
		end
		-- (Done before skip, as in the quest window's menu for a step.)
		local done = Row(SAY.done, "done", function() G.MarkDone(index, true) end)
		if not taking then done:SetPrimary() end
		Row(SAY.skip, "skip", function() G.Skip(index) end)
	end
	for _, link in ipairs(view.links or {}) do
		Row("Copy the link: " .. link.text, "link", function() UI.ShowCopyBox("A link from your guide", link.url) end)
	end
	root:CreateDivider()
end

-- A row's hover: its quests' own words, which the row has no room for (what each asks, then what its giver says).
-- The row itself is never said again. A step with no quest has none.
local HOVER = { width = 300 }
function QuestWords(row, view)
	local found, seen = {}, {}
	-- Its quests: those still open, and those its lines name (one done, or dropped by a skip, is still its quest).
	local quests = {}
	for _, action in ipairs(view.actions or {}) do quests[#quests + 1] = { id = action.id, title = action.title } end
	for _, line in ipairs(view.lines or {}) do
		local command = line.command
		if line.id and (command == "accept" or command == "turnin" or command == "complete") then
			quests[#quests + 1] = { id = line.id, title = D.Name("quests", line.id) }
		end
	end
	for _, action in ipairs(quests) do
		local id = action.id
		if id and not seen[id] and action.title then
			seen[id] = true
			local offer = D.Offer(id)
			local asks = offer and offer.says and D.Says(offer.says)
			local log = ns.Log.Has(id) and ns.Log.Text(id)
			local story = log and log.story or D.Story(id)
			if story then
				-- (Paragraphs a blank line apart, however the game spaced them.)
				story = story:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\n%s*\n[%s\n]*", "\n\n")
			end
			if asks or story then found[#found + 1] = { name = action.title, asks = asks, story = story } end
		end
	end
	if not found[1] then return end
	-- One quest: its name heads the hover. Several: each under its own name.
	local sections = {}
	for _, one in ipairs(found) do
		local several = #found > 1
		if one.asks then sections[#sections + 1] = { title = several and one.name or nil, words = one.asks } end
		if one.story then
			sections[#sections + 1] = { title = several and not one.asks and one.name or "Quest text", story = one.story }
		end
	end
	Shy.Hover.Show(row, { strip = #found == 1 and found[1].name or "Quests", sections = sections },
		{ side = "LEFT", width = HOVER.width })
end

local function NewRow(slot)
	local row = CreateFrame("Frame", nil, list)
	row:SetHeight(K.ROW)
	row.light = UI.RowLight(row)
	-- A step you took: the gold wash the card's rows wear for it (Card.lua, Node.Mine).
	row.mine = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.mine:SetAllPoints()
	row.mine:SetColorTexture(1, 1, 1, 1)
	row.mine:Hide()
	row.rail = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.rail:SetWidth(2)
	row.rail:SetPoint("TOPLEFT", K.RAIL - 1, 0)
	row.rail:SetPoint("BOTTOMLEFT", K.RAIL - 1, 0)
	UI.Paint(row.rail, C.border, 1)
	row.mark = ns.CreateMark(row, K.MARK)
	row.mark:SetPoint("CENTER", row, "TOPLEFT", K.RAIL, -K.NODE)
	row.title = UI.Text(row, "", UI.TYPE.body, true)
	row.title:SetPoint("TOPLEFT", K.GUTTER, -3)
	row.title:SetWordWrap(false)
	row.title:SetJustifyH("LEFT")
	row.tag = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.tag:SetPoint("TOPRIGHT", -K.PAD, -4)
	row.tag:SetWordWrap(false)
	row.line = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.line:SetPoint("TOPLEFT", K.GUTTER, -K.HEAD)
	row.line:SetWordWrap(false)
	row.line:SetJustifyH("LEFT")
	row.where = UI.Text(row, "", UI.TYPE.small, false, C.hot)
	row.where:SetPoint("TOPRIGHT", -K.PAD, -K.HEAD - 1)
	row.where:SetWordWrap(false)
	row:EnableMouse(true)
	row:SetScript("OnEnter", function(self)
		self.light:Set(true, false)
		if self.view then QuestWords(self, G.Read(self.index) or self.view) end
	end)
	row:SetScript("OnLeave", function(self)
		self.light:Set(false, false)
		Shy.Hover.Hide(self)
	end)
	-- A left click opens the step's menu. A right click opens the same menu with the Settings tool (card.manage).
	row:SetScript("OnMouseUp", function(self, mouse)
		if Clicked(mouse) then UI.ContextMenu(self, function(root) RowMenu(root, self) end, { row = self }) end
	end)
	card.manage(row, function(root) RowMenu(root, row) end, row)
	-- (On the gamepad, A is the left click: the step's menu.)
	UI.PadMouse(row, "Menu")
	pool[slot] = row
	return row
end

local GOLD = { from = 0.20, to = 0.03 }
-- Writes step `index` into a row. (A row that shows the same step as it stands is left as it is.)
local function Fill(row, index, width)
	local view, state = View(index)
	local taken = ns.Route.TakenAt(index) ~= nil
	local said = ("%d|%s|%s|%s|%d|%s|%s|%s"):format(index, tostring(view), tostring(state), tostring(taken), width,
		tostring(query), tostring(views.stamp), tostring(Shy.Theme.Look()))
	if row.said == said then return end
	row.said = said
	row.index, row.state, row.view = index, state, view
	local live, side = IsLive(index)
	-- Its name, and the first thing still to do there (any line, for a step behind you).
	local title, line, color
	if view then
		title = view.who
		for _, each in ipairs(view.lines) do
			if not line and (state ~= "todo" or not each.done) then
				line, color = ns.Bullet(each) .. each.text, (each.soft or state ~= "todo") and C.dim or C.text
				title = title or Plain(each.text)
			end
		end
	end
	title = title or ("Step " .. (view and view.number or G.Number(index)))
	-- Found by the filter: the words lit where they are, or a line of the quest's own words where it was found there.
	local where
	if query then
		title = Lit(title, view and view.who and "who" or "step")
		local snip, at = Found(index)
		if snip then
			line, color, where = GLASS .. snip, C.dim, at
		elseif line then
			line = Lit(line, "step")
		end
	end
	local tag
	if state == "skipped" then
		tag = view and view.absent and "not taken" or "skipped"
	elseif state == "done" then
		tag = "done"
	elseif state == "skip" or not view then
		tag = "not now"
	elseif live and side then
		tag = "on the way"
	else
		tag = tostring(view.number)
	end
	row.tag:SetText(tag)
	UI.Ink(row.tag, taken and C.alert or C.dim)
	row.title:SetText(title)
	row.title:SetWidth(width - K.GUTTER - K.PAD - row.tag:GetStringWidth() - 6)
	UI.Ink(row.title, state == "todo" and C.text or C.dim)
	row.where:SetText(where or "")
	row.line:SetText(line or "")
	UI.Ink(row.line, color or C.dim)
	row.line:SetWidth(width - K.GUTTER - K.PAD - (where and row.where:GetStringWidth() + 6 or 0))
	-- Its mark: what the step is for, as the card's rows show it.
	local stop = view and { kind = "guide", view = view, actions = view.actions or {} }
	local sign, tone
	if stop then sign, tone = ns.StopSign(stop) end
	row.mark:Set(sign or "guide", false, nil, tone)
	row.mark:SetAlpha(state == "todo" and 1 or 0.45)
	-- The step the guide is on, lit as the card lights it; a step you took, in gold.
	row.mine:SetShown(taken or (live and not side))
	if taken then
		local ink = C.alert
		Shy.Gradient(row.mine, "HORIZONTAL", ink[1], ink[2], ink[3], GOLD.from, ink[1], ink[2], ink[3], GOLD.to)
	elseif live and not side then
		local ink = C.fill
		Shy.Gradient(row.mine, "HORIZONTAL", ink[1], ink[2], ink[3], 0.28, ink[1], ink[2], ink[3], 0.05)
	end
end

-- The rows in sight, placed where their steps stand. Asked as the body scrolls and when it is laid.
function GL.Place()
	if not (card and list and list:IsShown() and count > 0) then return end
	local body = card.body
	local at, view = body:At(), body:GetHeight()
	local first = math.max(1, math.floor((at - listTop) / K.ROW) + 1)
	local last = math.min(count, math.floor((at + view - listTop) / K.ROW) + 1)
	local width = card:GetWidth()
	-- (A slot a step: the steps in sight are always fewer than the slots, so two never share one.)
	local slots = math.max(1, math.ceil(view / K.ROW) + 2)
	for i = first, last do
		local slot = (i - 1) % slots + 1
		local row = pool[slot] or NewRow(slot)
		Fill(row, items[i], width)
		if row.at ~= i then
			row.at = i
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW)
			row:SetPoint("TOPRIGHT", 0, -(i - 1) * K.ROW)
		end
		-- The rail runs on through every row, and ends at the last one's mark.
		local ends = i == count
		if row.ends ~= ends then
			row.ends = ends
			row.rail:ClearAllPoints()
			row.rail:SetPoint("TOPLEFT", K.RAIL - 1, 0)
			if ends then row.rail:SetHeight(K.NODE) else row.rail:SetPoint("BOTTOMLEFT", K.RAIL - 1, 0) end
		end
		row:Show()
		row.used = true
	end
	for slot, row in pairs(pool) do
		if not row.used or slot > slots then
			row:Hide()
			row.at = nil
		end
		row.used = false
	end
end

-- Called by the card

-- Places the progress strip at y below the card's top; returns its height (0 without a guide).
function GL.Progress(owner, y)
	local guide = G.current
	progress:SetShown(guide ~= nil)
	if not guide then return 0 end
	local at, total, share = G.Progress()
	progress.at, progress.total = at, total
	progress.share:SetText(math.floor(share * 100 + 0.5) .. "%")
	progress.fill:SetShown(share > 0)
	progress.fill:SetWidth(math.max(1, (K.BAR - 2) * share))
	progress:ClearAllPoints()
	progress:SetPoint("TOPLEFT", 0, -y)
	progress:SetPoint("TOPRIGHT", 0, -y)
	return K.STRIP
end

-- Chooses the steps to list. covered: index -> true for those the card has rows for already. filter: what was typed
-- (nil: nothing). full: the whole guide, with earlier (done / skipped) steps behind a fold until opened. Returns how many.
function GL.Choose(owner, covered, filter, full)
	local guide = G.current
	count, pastDone, pastSkipped, pastTotal, showPast = 0, 0, 0, 0, false
	if not (guide and owner.list) then
		query = nil
		if pastHead then pastHead:Hide() end
		return 0
	end
	if not full or states.guide ~= guide then pastOpen = false end
	Judge()
	Index()
	local live = LiveIndex() or (full and 0 or #guide.raw + 1)
	query = filter and Find(filter) or nil
	if query and not query.terms[1] then query = nil end
	local counted = G.Counted(guide)
	local of = states.of
	-- Bringing a specific step into sight (GL.Bring) unfolds earlier steps if it sits behind the fold.
	if full and not query and not pastOpen and wanted and wanted > 0 then
		local state = of[wanted] or "todo"
		if wanted < live or state == "done" or state == "skipped" or covered[wanted] then
			pastOpen = true
		end
	end
	-- Unfolded, the whole guide lists every step (those with a row too) so numbering runs unbroken.
	local skipCovered = not (full and pastOpen and not query) and covered or nil
	for index = 1, #guide.raw do
		if counted[index] then
			local state = of[index] or "todo"
			local isPast = full and not query and state ~= "skip" and (index < live or state == "done" or state == "skipped")
			if isPast then
				pastTotal = pastTotal + 1
				if state == "skipped" then pastSkipped = pastSkipped + 1 elseif state == "done" then pastDone = pastDone + 1 end
			end
			if not (skipCovered and skipCovered[index]) then
				local keep
				if query then
					keep = found[index] and state ~= "skip"
				elseif full then
					keep = state ~= "skip" and (pastOpen or not isPast)
				else
					keep = index >= live and state == "todo"
				end
				if keep then
					count = count + 1
					items[count] = index
				end
			end
		end
	end
	showPast = full and not query and pastTotal > 0
	for i = #items, count + 1, -1 do items[i] = nil end
	if count == 0 then list:Hide() end
	if not showPast and pastHead then pastHead:Hide() end
	return count + (showPast and 1 or 0)
end

-- Nothing listed (not following a guide).
function GL.Clear()
	count, query, pastDone, pastSkipped, pastTotal, showPast = 0, nil, 0, 0, 0, false
	if list then list:Hide() end
	if pastHead then pastHead:Hide() end
end

-- Places the earlier-steps fold (if any) and the list at y in the body; returns their height.
function GL.Layout(owner, y)
	local tall = 0
	if showPast and pastHead then
		local sub
		if pastDone > 0 and pastSkipped > 0 then
			sub = ("%d done  \194\183  %d skipped"):format(pastDone, pastSkipped)
		elseif pastSkipped > 0 then
			sub = ("%d skipped"):format(pastSkipped)
		elseif pastDone > 0 then
			sub = ("%d done"):format(pastDone)
		else
			sub = ("%d earlier"):format(pastTotal)
		end
		pastHead:Set("Earlier steps", sub)
		pastHead.fold:Set(pastOpen and "open" or "shut")
		pastHead:ClearAllPoints()
		pastHead:SetPoint("TOPLEFT", 0, -y)
		pastHead:SetPoint("TOPRIGHT", 0, -y)
		pastHead:Show()
		tall = K.PAST
	elseif pastHead then
		pastHead:Hide()
	end
	if count == 0 then
		list:Hide()
		return tall
	end
	listTop = y + tall
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", 0, -listTop)
	list:SetPoint("TOPRIGHT", 0, -listTop)
	list:SetHeight(count * K.ROW)
	list:Show()
	return tall + count * K.ROW
end

-- What is set aside for now (Choice.lua), under the steps: a row a quest with why it waits, and a button that
-- brings it back to stay.
local asides = { rows = {}, shown = 0 }

local function AsideRow(i)
	local row = CreateFrame("Frame", nil, card.body.content)
	row:SetHeight(K.ROW)
	row.light = UI.RowLight(row)
	-- (Off the rail, its emblem alone: it is on no route now.)
	row.mark = ns.CreateMark(row, K.MARK)
	row.mark:SetPoint("CENTER", row, "LEFT", K.RAIL, 0)
	row.mark:SetFlat(true)
	row.go = UI.Button(row, "Do it now", K.GO, function() ns.Choice.Now(row.quest) end)
	row.go:SetHeight(K.GO_TALL)
	row.go:SetPoint("RIGHT", -K.PAD, 0)
	row.title = UI.Text(row, "", UI.TYPE.body, true)
	row.title:SetPoint("TOPLEFT", K.GUTTER, -3)
	row.title:SetWordWrap(false)
	row.title:SetJustifyH("LEFT")
	row.line = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.line:SetPoint("TOPLEFT", K.GUTTER, -K.HEAD)
	row.line:SetWordWrap(false)
	row.line:SetJustifyH("LEFT")
	row:EnableMouse(true)
	row:SetScript("OnEnter", function(self) self.light:Set(true, false) end)
	row:SetScript("OnLeave", function(self) self.light:Set(false, false) end)
	card.manage(row, nil, row)
	asides.rows[i] = row
	return row
end

local function AsideHead()
	local body = card.body.content
	local head = UI.Text(body, "SET ASIDE", UI.TYPE.small, false, C.dim)
	head:SetWordWrap(false)
	head.rule = body:CreateTexture(nil, "ARTWORK")
	head.rule:SetHeight(1)
	UI.Paint(head.rule, C.rowEdge, 0.8)
	-- (Lettered as the card's headings are.)
	if ns.CardHeading then ns.CardHeading.Letter(head, "section") end
	asides.head = head
	return head
end

-- Places what is set aside at y in the body, under a heading; returns its height (0 with nothing waiting).
-- hide: none is listed now (a filter is typed).
function GL.Asides(owner, y, hide)
	local guide = ns.Following() and G.current
	local rows = not hide and ns.Choice and owner.list and guide and not guide.run and ns.Choice.List()
	local n = rows and #rows or 0
	for i = n + 1, asides.shown do asides.rows[i]:Hide() end
	asides.shown = n
	local head = asides.head
	local heading = ns.CardHeading
	if n == 0 then
		if head then
			head:Hide()
			head.rule:Hide()
			if head.band then head.band:Hide() end
		end
		return 0
	end
	head = head or AsideHead()
	local width = owner:GetWidth()
	if heading then head:SetText(heading.Said("SET ASIDE")) end
	head:ClearAllPoints()
	head:SetPoint("TOPLEFT", K.PAD, -y - K.LIP)
	head:Show()
	-- (In a look that dresses the card's headings: a section's header, its band in place of the hairline.)
	local tall = heading and heading.Section(head, owner.body.content, y, width)
	if not tall then
		tall = K.HEADING
		head.rule:ClearAllPoints()
		head.rule:SetPoint("TOPLEFT", owner.body.content, "TOPLEFT", K.PAD + head:GetStringWidth() + 6, -y - K.LIP - 5)
		head.rule:SetPoint("TOPRIGHT", owner.body.content, "TOPRIGHT", -K.PAD, -y - K.LIP - 5)
		head.rule:Show()
	end
	for i, each in ipairs(rows) do
		local row = asides.rows[i] or AsideRow(i)
		local at = y + tall + (i - 1) * K.ROW
		row.quest = each.quest
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -at)
		row:SetPoint("TOPRIGHT", 0, -at)
		row.title:SetText(each.title)
		row.title:SetWidth(width - K.GUTTER - K.PAD - K.GO - 6)
		row.line:SetText(each.words)
		row.line:SetWidth(width - K.GUTTER - K.PAD - K.GO - 6)
		-- A quest you hold is one to hand in or work on; one you don't is one to take.
		row.mark:Set(ns.Log.Has(each.quest) and "turnin" or "pickup")
		row.mark:SetMood("aside")
		row:Show()
	end
	return tall + n * K.ROW
end

-- Where the step at the top of the body stands now: { index, off } to keep it there (GL.Kept), or nil when the body
-- shows no step of the list at its top.
function GL.Anchor()
	if not (card and list and list:IsShown() and count > 0) then return nil end
	local at = card.body:At()
	local i = math.floor((at - listTop) / K.ROW) + 1
	if i < 1 or i > count then return nil end
	return { index = items[i], off = at - (listTop + (i - 1) * K.ROW) }
end

-- Where the body goes to keep that step where it stood (the next one still listed, if it is gone). nil: stay.
function GL.Kept(anchor)
	if not anchor or count == 0 then return nil end
	for i = 1, count do
		if items[i] >= anchor.index then return listTop + (i - 1) * K.ROW + (items[i] == anchor.index and anchor.off or 0) end
	end
	return listTop + (count - 1) * K.ROW
end

-- Where the body goes to bring a step into sight, with a few steps before it above. 0: body's top. nil: not listed.
local function Where(index)
	if not index then return nil end
	if index == 0 then return 0 end
	for i = 1, count do
		if items[i] == index then return listTop + math.max(0, i - 4) * K.ROW end
	end
	return nil
end

-- Where the body goes to bring the step asked for into sight (GL.Bring), with a few steps before it above. nil: none
-- asked for, or it isn't listed.
function GL.Wanted()
	local index = wanted
	wanted = nil
	return Where(index)
end

-- Where the body goes to bring the guide's live step into sight. nil: none, or it isn't listed.
function GL.Live()
	return Where(LiveIndex())
end

-- Whether earlier (done / skipped) steps are currently unfolded.
function GL.PastOpen() return pastOpen end

-- Asks for a step to be brought into sight when the card is next laid.
function GL.Bring(index) wanted = index end

-- The body jumped to its top: it comes back in with a short fade.
function GL.Fade()
	if card and card.body then UI.FadeIn(card.body.content, K.FADE) end
end

function GL.Hide(owner)
	list:Hide()
	progress:Hide()
	if pastHead then pastHead:Hide() end
end

-- How many steps are listed.
function GL.Count() return count end

-- Where the list's n-th step ends in the body, as last laid out.
function GL.RowFoot(n) return listTop + n * K.ROW end

-- Adds the guide picker to any menu.
function GL.Menu(root)
	root:CreateTitle("Guides for this character")
	for _, guide in ipairs(G.List()) do
		local at, total = G.Place(guide)
		-- Careful-route guides share names with the normal ones.
		local name = guide.careful and (guide.name .. "  \194\183  careful route") or guide.name
		local label = at and at > 1 and ("%s  (step %d of %d)"):format(name, at, total)
			or ("%s  (%d steps)"):format(name, total)
		root:CreateRadio(label,
			function() return G.current == guide end,
			function() G.Pick(guide) end)
	end
	root:CreateDivider()
	-- Re-picks guide and step from completed quests, dropping manual ticks, skips and backs.
	root:CreateButton("Find my place again", function() G.Auto() end)
	-- A dungeon's quests from the start, whatever your place (Run.lua).
	if ns.Run then ns.Run.Menu(root) end
end

function GL.Pick(owner)
	UI.ContextMenu(owner, function(root) GL.Menu(root) end, { row = owner })   -- (opens from the switch that was clicked)
end

-- Construction

local function CreateProgress()
	progress = CreateFrame("Frame", nil, card)
	progress:SetHeight(K.STRIP)
	progress.share = UI.Text(progress, "", UI.TYPE.small, false, C.dim)
	progress.share:SetPoint("RIGHT", -K.PAD, 0)
	progress.share:SetWidth(K.PERCENT)
	progress.share:SetJustifyH("RIGHT")
	local bar = CreateFrame("Frame", nil, progress)
	bar:SetSize(K.BAR, 5)
	bar:SetPoint("LEFT", K.PAD, 0)
	UI.Skin(bar)
	progress.fill = bar:CreateTexture(nil, "ARTWORK")
	progress.fill:SetPoint("TOPLEFT", 1, -1)
	progress.fill:SetPoint("BOTTOMLEFT", 1, 1)
	progress.fill:SetTexture(FILL)
	UI.Tint(progress.fill, Shy.Theme.Accent)
	progress:EnableMouse(true)
	progress:SetScript("OnEnter", function(self)
		UI.Tip(self, self.at and ("Step %d of %d"):format(self.at, self.total) or ("All %d steps done"):format(self.total or 0),
			"Only counts the steps for your character.", { side = "TOP" })
	end)
	progress:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	card.manage(progress, nil, false)
	progress:Hide()
	card.progress = progress
end

-- Called by Card.lua (SetupCard) once card.manage exists.
function GL.Create(owner)
	card = owner
	CreateProgress()
	-- Collapsed fold row for earlier (done / skipped) steps in whole-guide mode.
	pastHead = UI.GroupHead(card.body.content, { height = K.PAST, rail = K.RAIL, gutter = K.GUTTER, right = K.PAD, foldSize = K.MARK,
		tip = function()
			return "Earlier steps", "Steps behind you in this guide. Open to look back or undo a skip.",
				{ side = "LEFT", hints = { { "left", pastOpen and "Fold" or "Show them" } } }
		end,
		click = function(_, mouse)
			if not Clicked(mouse) then return end
			pastOpen = not pastOpen
			if not pastOpen then wanted = 0 end
			if card and card.Refill then card:Refill() end
		end })
	card.manage(pastHead, nil, false)
	pastHead:Hide()
	card.pastHead = pastHead
	-- (In the card's body, which scrolls: the steps stand under its route.)
	list = CreateFrame("Frame", nil, card.body.content)
	list:Hide()
	card.list = list
end

-- open: true for the whole guide, false for the steps ahead only, nil to toggle.
function ns.ToggleGuideWindow(open)
	if open == nil then open = not ns.char.guideFull end
	ns.char.guideFull = open and true or false
	pastOpen = false
	wanted = 0
	if ns.ApplyCard then ns.ApplyCard() end
end
