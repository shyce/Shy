-- The list of the guide's steps in the quest window (Card.lua's "card"). It goes in the card's scrolling body, below
-- the route's stops, and Card.lua's Lay places it. Normally it has the steps still ahead of you. With the whole guide open
-- (ns.char.guideFull), it also has the ones behind you, and a progress bar on top.
--
-- A guide can have hundreds of steps, so only the visible rows exist, and scrolling reuses them (GL.Place). Every row
-- is K.ROW tall, so a step's position is just its place in the list times K.ROW.
--
-- Working out the state of every step (done, skipped, to do...) is slow, so Sweep does a few each frame. Until it's
-- through, the list uses the last known states.
--
-- The search also finds steps by NPC, quest, the guide's text and the quest's text. That index is also built a bit
-- each frame (MakeWords).

local ADDON, ns = ...
local G, D = ns.Guide, ns.Data
local UI = Shy.UI
local C = UI.colors

-- PAD, GUTTER, RAIL, MARK, HEADING and LIP must match Card.lua's (HEADING_ROW, HEADING_LIP).
--   ROW, PAST      the height of a step's row, and of the "Earlier steps" row
--   NODE, HEAD     from a row's top to the middle of its mark, and to its second line
--   STRIP, PERCENT the progress bar's row height, and the width of its percentage
--   SLICE          the most milliseconds a frame for Sweep or MakeWords
--   FADE           how long the fade of GL.Fade takes, in seconds
--   CUT            the most letters shown of a quest text the search found
--   GO, GO_TALL    the size of the "Do it now" button
local K = {
	PAD = 10, GUTTER = 46, RAIL = 23, MARK = 22,
	ROW = 30, PAST = 32, NODE = 12, HEAD = 16, STRIP = 14, PERCENT = 28, SLICE = 1.5, FADE = UI.MOTION.slow, CUT = 44,
	HEADING = 14, LIP = 3, GO = 76, GO_TALL = 22,
}
local FILL = Shy.MEDIA .. "Bar"

-- What the search looks through in a step, with how much each counts. NAMES: what you can type before a colon to search
-- only one of them, such as "npc:marshal".
local FIELDS = { { "who", 10 }, { "quest", 8 }, { "step", 6 }, { "asks", 3 }, { "story", 2 } }
local NAMES = { who = "who", npc = "who", from = "who", quest = "quest", name = "quest", step = "step",
	asks = "asks", goal = "asks", story = "story", text = "story" }
local SAID = { asks = "quest goal", story = "quest text" }   -- shown at the row's right for a match there
local QuestWords
local GLASS = "|T" .. Shy.MEDIA .. "GlyphLens:12:12:0:-1|t "

local GL = {}
ns.GuideList = GL

local card, list, progress, pastHead
local pool = {}            -- the reused rows
local items = {}           -- the listed steps, as their index in the guide
local count = 0            -- how many are listed
local listTop = 0          -- from the body's top to the list
local query                -- the parsed search text, or nil
local wanted               -- the step to scroll to at the next layout. 0: the top
local pastOpen = false     -- whether "Earlier steps" is open
local pastDone, pastSkipped, pastTotal, showPast = 0, 0, 0, false
local states = { guide = nil, of = {}, key = nil, at = 1 }   -- of: each step's state. at: where Sweep is
local views = { stamp = -1, guide = nil, of = {} }           -- a cache for View
local words = { guide = nil, index = nil, at = 1, made = false, ranges = {}, cut = {} }   -- the search index

local function Clicked(mouse)
	return mouse == "LeftButton" and not (card.wasDragged and card.wasDragged())
end

-- The guide's current step ("live"), not one you picked. nil when the guide is done.
local function LiveIndex()
	local place = ns.Route.GuidePlace and ns.Route.GuidePlace()
	if place then return place end
	return G.waiting and G.waiting.step.index or nil
end

-- Whether a step is active now. The second value: it's a side step, done along the way.
local function IsLive(index)
	for _, entry in ipairs(G.active) do
		if entry.step.index == index then return true, entry.side end
	end
	return false
end

-- Returns a step's view and state, cached until G.stamp changes. The view is nil for a step that doesn't apply now.
-- G.Noting records what the view was made from, so G.stamp also changes when any of that does.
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

-- The states of the steps

-- When this text changes, the states may have too: it has the quest log, your place in the guide and your level.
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

-- Updates the states, for K.SLICE ms a frame. At the end it fills the card again if any of them changed.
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

-- Starts Sweep again if anything the states depend on changed.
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

-- The search

local function Plain(text) return text and UI.PlainText(text) or nil end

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
-- Adds the guide's steps to the index, for K.SLICE ms a frame. now: do the rest at once, because a search needs it.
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

local found = {}   -- the steps the search found: index -> true
-- Runs the search. Returns the parsed query, or nil without an index.
local function Find(typed)
	wipe(found)
	MakeWords(true)
	if not words.index then return nil end
	local q = Shy.Search.Parse(typed, NAMES)
	local ids, n = words.index:Find(q)
	for i = 1, n do found[ids[i]] = true end
	return q
end

local LIT = "|cff%02x%02x%02x"
-- Returns text with the search's matches colored. field: one of FIELDS.
local function Lit(text, field)
	if not (query and text) then return text end
	local out = words.index:Ranges(text, words.ranges, field)
	if #out == 0 then return text end
	local hot = C.hot
	return Shy.Search.Mark(text, out, LIT:format(hot[1] * 255, hot[2] * 255, hot[3] * 255), "|r")
end

-- For a step found by its quest's text, which the row doesn't show: a snippet around the match, and where it was found.
-- nil for other matches.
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

-- Returns the route's stop for a step, or makes one. nil when the step isn't still to do.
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
	local title = root:CreateTitle("Step " .. view.number)
	title:SetIcon(UI.MenuGlyph("guide", Shy.Theme.Accent))
	local zone = view.map and ns.World.MapName(view.map) or nil
	if zone then title:SetSub(zone) end
	local function Row(text, glyph, click)
		local entry = root:CreateButton(text, click)
		entry:SetIcon(UI.MenuGlyph(glyph))
		return entry
	end
	-- Keep this in line with a guide step's menu in Card.lua (StopMenu).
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
		-- It was skipped because an earlier step that you skipped gives its quest. Undo that one.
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
		local done = Row(SAY.done, "done", function() G.MarkDone(index, true) end)
		if not taking then done:SetPrimary() end
		Row(SAY.skip, "skip", function() G.Skip(index) end)
	end
	for _, link in ipairs(view.links or {}) do
		Row("Copy the link: " .. link.text, "link", function() UI.ShowCopyBox("A link from your guide", link.url) end)
	end
	root:CreateDivider()
end

local HOVER = { width = 300 }
-- Shows a row's tooltip: the goal and the text of each of its quests. A step without quests has no tooltip.
function QuestWords(row, view)
	local found, seen = {}, {}
	-- view.actions only has the open quests. The lines also name the done and skipped ones.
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
				-- Put exactly one blank line between paragraphs.
				story = story:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\n%s*\n[%s\n]*", "\n\n")
			end
			if asks or story then found[#found + 1] = { name = action.title, asks = asks, story = story } end
		end
	end
	if not found[1] then return end
	-- With one quest, its name is the tooltip's title. With several, each gets a section with its name.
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
	-- The background color for the live step or one you picked, like Node.Mine in Card.lua.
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
	-- Both buttons open the step's menu. With a right-click (card.manage) it also has Settings.
	row:SetScript("OnMouseUp", function(self, mouse)
		if Clicked(mouse) then UI.ContextMenu(self, function(root) RowMenu(root, self) end, { row = self }) end
	end)
	card.manage(row, function(root) RowMenu(root, row) end, row)
	-- On a gamepad, A does the left-click.
	UI.PadMouse(row, "Menu")
	pool[slot] = row
	return row
end

local GOLD = { from = 0.20, to = 0.03 }   -- the opacity of a picked step's background, left and right
-- Shows step `index` in a row. Does nothing if the row already shows it.
local function Fill(row, index, width)
	local view, state = View(index)
	local taken = ns.Route.TakenAt(index) ~= nil
	local said = ("%d|%s|%s|%s|%d|%s|%s|%s"):format(index, tostring(view), tostring(state), tostring(taken), width,
		tostring(query), tostring(views.stamp), tostring(Shy.Theme.Look()))
	if row.said == said then return end
	row.said = said
	row.index, row.state, row.view = index, state, view
	local live, side = IsLive(index)
	-- The step's name, and below it the first line that isn't done. For a step you've done, just its first line.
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
	local stop = view and { kind = "guide", view = view, actions = view.actions or {} }
	local sign, tone
	if stop then sign, tone = ns.StopSign(stop) end
	row.mark:Set(sign or "guide", false, nil, tone)
	row.mark:SetAlpha(state == "todo" and 1 or 0.45)
	-- Gold for a step you picked, the accent color for the guide's current step.
	row.mine:SetShown(taken or (live and not side))
	if taken then
		local ink = C.alert
		Shy.Gradient(row.mine, "HORIZONTAL", ink[1], ink[2], ink[3], GOLD.from, ink[1], ink[2], ink[3], GOLD.to)
	elseif live and not side then
		local ink = C.fill
		Shy.Gradient(row.mine, "HORIZONTAL", ink[1], ink[2], ink[3], 0.28, ink[1], ink[2], ink[3], 0.05)
	end
end

-- Fills and places the visible rows. Runs on every scroll and layout.
function GL.Place()
	if not (card and list and list:IsShown() and count > 0) then return end
	local body = card.body
	local at, view = body:At(), body:GetHeight()
	local first = math.max(1, math.floor((at - listTop) / K.ROW) + 1)
	local last = math.min(count, math.floor((at + view - listTop) / K.ROW) + 1)
	local width = card:GetWidth()
	-- More rows than can be visible at once, so two visible steps never get the same one.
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
		-- The rail ends at the last step's mark.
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

-- Functions Card.lua calls

-- Places the progress bar at y below the card's top. Returns its height, or 0 without a guide.
function GL.Progress(owner, y)
	local guide = G.current
	progress:SetShown(guide ~= nil)
	if not guide then return 0 end
	local at, total, share = G.Progress()
	progress.at, progress.total = at, total
	progress.share:SetText(math.floor(share * 100 + 0.5) .. "%")
	progress.fill:SetShown(share > 0)
	-- As wide as the card allows, up to the percentage.
	local wide = owner:GetWidth() - K.PAD * 2 - K.PERCENT - 4
	progress.bar:SetWidth(wide)
	progress.fill:SetWidth(math.max(1, (wide - 2) * share))
	progress:ClearAllPoints()
	progress:SetPoint("TOPLEFT", 0, -y)
	progress:SetPoint("TOPRIGHT", 0, -y)
	return K.STRIP
end

-- Chooses the steps to list. Returns how many, with one more for the "Earlier steps" row.
--   covered  steps that already have a row on the card: index -> true
--   filter   the search text, or nil
--   full     the whole guide. Earlier steps are hidden until you open "Earlier steps"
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
	-- If GL.Bring asked for an earlier step, open "Earlier steps" to show it.
	if full and not query and not pastOpen and wanted and wanted > 0 then
		local state = of[wanted] or "todo"
		if wanted < live or state == "done" or state == "skipped" or covered[wanted] then
			pastOpen = true
		end
	end
	-- With earlier steps open, list the covered ones too, so the step numbers have no gaps.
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

-- Empties the list, for when you're not following a guide.
function GL.Clear()
	count, query, pastDone, pastSkipped, pastTotal, showPast = 0, nil, 0, 0, 0, false
	if list then list:Hide() end
	if pastHead then pastHead:Hide() end
end

-- Places the "Earlier steps" row and the list at y in the body. Returns their height.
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

-- Quests the guide saves for later (Choice.lua), below the steps. Each row tells why, and has a button to do it now.
local asides = { rows = {}, shown = 0 }

local function AsideRow(i)
	local row = CreateFrame("Frame", nil, card.body.content)
	row:SetHeight(K.ROW)
	row.light = UI.RowLight(row)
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
	if ns.CardHeading then ns.CardHeading.Letter(head, "section") end
	asides.head = head
	return head
end

-- Places those quests and their heading at y in the body. Returns the height, or 0 when there are none.
-- hide: true while a search is typed.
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
	-- Some looks draw a band behind the heading. The others get a thin line.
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
		row.mark:Set(ns.Log.Has(each.quest) and "turnin" or "pickup")
		row.mark:SetMood("aside")
		row:Show()
	end
	return tall + n * K.ROW
end

-- Scrolling. These return a scroll position, or nil to leave it alone.

-- The step at the top of the body, for GL.Kept: { index, off = how far it's scrolled past }. nil if there isn't one.
function GL.Anchor()
	if not (card and list and list:IsShown() and count > 0) then return nil end
	local at = card.body:At()
	local i = math.floor((at - listTop) / K.ROW) + 1
	if i < 1 or i > count then return nil end
	return { index = items[i], off = at - (listTop + (i - 1) * K.ROW) }
end

-- The position that keeps that step at the top, or the next listed one if it's gone.
function GL.Kept(anchor)
	if not anchor or count == 0 then return nil end
	for i = 1, count do
		if items[i] >= anchor.index then return listTop + (i - 1) * K.ROW + (items[i] == anchor.index and anchor.off or 0) end
	end
	return listTop + (count - 1) * K.ROW
end

-- The position that shows a step, with three steps above it. index 0 is the body's top.
local function Where(index)
	if not index then return nil end
	if index == 0 then return 0 end
	for i = 1, count do
		if items[i] == index then return listTop + math.max(0, i - 4) * K.ROW end
	end
	return nil
end

-- The position for the step GL.Bring asked for. Only answers once.
function GL.Wanted()
	local index = wanted
	wanted = nil
	return Where(index)
end

-- The position for the guide's current step.
function GL.Live()
	return Where(LiveIndex())
end

-- Whether "Earlier steps" is open.
function GL.PastOpen() return pastOpen end

-- Scrolls to a step at the card's next fill.
function GL.Bring(index) wanted = index end

-- Fades the body in after a jump to its top.
function GL.Fade()
	if card and card.body then UI.FadeIn(card.body.content, K.FADE) end
end

function GL.Hide()
	list:Hide()
	progress:Hide()
	if pastHead then pastHead:Hide() end
end

function GL.Count() return count end

-- The bottom of the list's n-th row, from the body's top.
function GL.RowFoot(n) return listTop + n * K.ROW end

-- Adds the guide picker to a menu.
function GL.Menu(root)
	root:CreateTitle("Guides for this character")
	for _, guide in ipairs(G.List()) do
		local at, total = G.Place(guide)
		-- A careful-route guide has the same name as the normal one.
		local name = guide.careful and (guide.name .. "  \194\183  careful route") or guide.name
		local label = at and at > 1 and ("%s  (step %d of %d)"):format(name, at, total)
			or ("%s  (%d steps)"):format(name, total)
		root:CreateRadio(label,
			function() return G.current == guide end,
			function() G.Pick(guide) end)
	end
	root:CreateDivider()
	-- Picks the guide and step from your completed quests, and forgets the steps you ticked or skipped yourself.
	root:CreateButton("Find my place again", function() G.Auto() end)
	-- The dungeon list.
	if ns.Run then ns.Run.Menu(root) end
end

function GL.Pick(owner)
	UI.ContextMenu(owner, function(root) GL.Menu(root) end, { row = owner })
end

local function CreateProgress()
	progress = CreateFrame("Frame", nil, card)
	progress:SetHeight(K.STRIP)
	progress.share = UI.Text(progress, "", UI.TYPE.small, false, C.dim)
	progress.share:SetPoint("RIGHT", -K.PAD, 0)
	progress.share:SetWidth(K.PERCENT)
	progress.share:SetJustifyH("RIGHT")
	local bar = CreateFrame("Frame", nil, progress)
	bar:SetHeight(5)
	bar:SetPoint("LEFT", K.PAD, 0)
	progress.bar = bar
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

-- Card.lua calls this once card.manage exists.
function GL.Create(owner)
	card = owner
	CreateProgress()
	pastHead = UI.GroupHead(card.body.content, { height = K.PAST, rail = K.RAIL, gutter = K.GUTTER, right = K.PAD, foldSize = K.MARK,
		tip = function()
			return "Earlier steps", "Steps behind you in this guide. Open to look back or undo a skip.",
				{ side = "LEFT" }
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
	list = CreateFrame("Frame", nil, card.body.content)
	list:Hide()
	card.list = list
end

-- Switches between the whole guide (true) and only the steps ahead (false). nil: toggles.
function ns.ToggleGuideWindow(open)
	if open == nil then open = not ns.char.guideFull end
	ns.char.guideFull = open and true or false
	pastOpen = false
	wanted = 0
	if ns.ApplyCard then ns.ApplyCard() end
end
