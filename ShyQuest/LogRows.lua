-- Two quest lists that work with the map:
--   1. Marks, highlights and route order for Blizzard's quest log beside the world map (QuestScrollFrame).
--   2. Shy's quest list, docked to ShyMaps' window (second half, see "The docked list").
--
-- "Light" a quest: highlight where it is on the map while the mouse is on it (ns.LightQuest). "Keep" it: leave that
-- highlight on after a click (ns.KeepQuest). Both take a stop table from StopOf.
--
-- Never write a field on a Blizzard frame or table: keep state in the weak tables below, and only post-hook. All
-- that changes on Blizzard's frames is an objective's dash and text color, a row's highlight, and a row's anchor
-- (see "The order"). Handlers run under Safe, which keeps the last error for /shy quest rows.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Tips
local C = Shy.UI.colors

local Rows = {}
ns.LogRows = Rows

local MARK = 20                        -- same size and place as Blizzard's marker button
local MARK_X, MARK_Y = 6, -4
local EMBLEM = 16                      -- size of an objective's icon
local EMBLEM_X = 6                     -- from the icon's center to the start of the text
local AFTER, LAST = 1000, 100000       -- sort values: a stop without a number (AFTER + index), a quest without a stop

local marks = setmetatable({}, { __mode = "k" })     -- row -> our mark
local hits = setmetatable({}, { __mode = "k" })      -- objective line -> our button over it
local left = setmetatable({}, { __mode = "k" })      -- rows whose OnLeave is hooked
-- The kept quest: { id, objective (nil: the whole quest), key (from its stop), page (kept only while the quest's
-- page is open) }.
local kept
local lighter                          -- the frame under the mouse that lights the map
local turning                          -- true while PageShown changes the map, so this file's hooks do nothing
local failed                           -- the last error

local function On()
	return T.db.logMarks ~= false
end

-- Wraps fn so that an error is saved in `failed` and printed once.
local function Safe(fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if ok then return end
		turning = nil
		if failed ~= err then
			failed = err
			T:Print("the quest log's marks hit an error. |cff888888/shy quest rows|r has the details.")
		end
	end
end

-- A quest as a stop

-- The nearest place to turn a quest in, as { map, x, y, who }.
local function Ender(id)
	local quest = D.Quest(id)
	local best, least
	for _, token in ipairs(quest and quest.ends or {}) do
		local thing = (token.kind == "n" or token.kind == "o") and D.Thing(token.kind, token.id)
		if thing and (token.kind == "o" or L.Friendly(thing)) then
			local map, x, y, yards = W.Nearest(thing.places)
			if map and (not best or (yards and (not least or yards < least))) then
				best, least = { map = map, x = x, y = y, who = thing.name }, yards or least
			end
		end
	end
	return best
end

-- A quest in your log as a stop table for the map. objective: only that one. A finished quest gives its turn-in.
local function StopOf(id, objective)
	local entry = L.entries[id]
	if not entry then return nil end
	if entry.complete then
		local at = Ender(id)
		return { log = id, kind = "turnin", key = "log" .. id .. ":in", who = at and at.who or entry.title,
			places = at and { at } or nil, exact = true, how = "gives",
			actions = { { kind = "turnin", id = id, title = entry.title, level = entry.level } } }
	end
	return { log = id, kind = "goal", key = "log" .. id .. ":" .. (objective or 0), who = entry.title, objective = objective,
		actions = { { kind = "goal", id = id, title = entry.title, level = entry.level } } }
end

-- The map to open for a stop, or nil when the shown map already has one of its places.
local function MapOf(stop)
	local shown = Shy.Maps.ShownMap()
	local best, least
	for _, point in ipairs(stop.places or (R.Where(stop.log, stop.objective))) do
		if point.map == shown then return nil end
		local yards = W.Distance(point.map, point.x, point.y)
		if not best or (yards and (not least or yards < least)) then best, least = point.map, yards or least end
	end
	if not best then
		-- Not in our data, so use the map Blizzard has for the quest.
		local map = GetQuestUiMapID(stop.log)
		if map and map ~= 0 and map ~= shown then best = map end
	end
	return best
end

-- The route's stop for a quest, or nil. Guide steps don't count.
local function RouteStop(id)
	for _, stop in ipairs(R.stops) do
		if stop.kind == "goal" or stop.kind == "turnin" or stop.kind == "pickup" then
			for _, action in ipairs(stop.actions) do
				if action.id == id then return stop end
			end
		end
	end
end

local EMPTY = {}
-- The first numbered place on the route where the quest has something to do, or nil. place.own is the route's stop
-- there. It's nil when the place is guide steps (place.views).
local function PlaceOf(id)
	for _, place in ipairs(ns.RoutePlaces and ns.RoutePlaces() or EMPTY) do
		if place.own then
			for _, action in ipairs(place.own.actions or EMPTY) do
				if action.id == id and action.kind ~= "pickup" then return place end
			end
		else
			for _, view in ipairs(place.views) do
				for _, action in ipairs(view.actions) do
					if action.id == id and action.kind ~= "pickup" and not action.done then return place end
				end
			end
		end
	end
end

-- The set of quest IDs to do at the route's next stop.
local function Leading()
	local ids = {}
	local stop = R.Lead()
	for _, action in ipairs(stop and (stop.view and stop.view.actions or stop.actions) or EMPTY) do
		if action.kind ~= "pickup" and not action.done then ids[action.id] = true end
	end
	return ids
end

-- The order
-- Blizzard lists a zone's quests by level. After each of its layouts, the rows under a zone's heading are moved into
-- route order: quests at numbered places, then the route's other stops, then the rest in Blizzard's order. Only the
-- row's anchor is changed. Its objectives are anchored to it and move along. With the setting off, the same code
-- puts the rows back.

local turns = {}                       -- quest ID -> sort value from the last sort
local gap                              -- space between two rows in Blizzard's layout

local function Sorted()
	return On() and T.db.logSort ~= false
end

local function Turns()
	local out = {}
	local function Take(actions, turn)
		for _, action in ipairs(actions or {}) do
			if action.kind ~= "pickup" and not action.done and not out[action.id] then out[action.id] = turn end
		end
	end
	for _, place in ipairs(ns.RoutePlaces and ns.RoutePlaces() or {}) do
		if place.own then
			Take(place.own.actions, place.number)
		else
			for _, view in ipairs(place.views) do Take(view.actions, place.number) end
		end
	end
	for index, stop in ipairs(R.stops) do
		if stop.kind == "goal" or stop.kind == "turnin" or stop.kind == "pickup" then
			for _, action in ipairs(stop.actions) do
				out[action.id] = out[action.id] or (AFTER + index)
			end
		end
	end
	return out
end

-- Orders one zone: rows[from] to rows[to]. fresh: Blizzard just laid them out, so the gap can be measured.
local function Stand(rows, from, to, fresh)
	local at, top = {}, nil
	for i = from, to do
		local row = rows[i]
		if InCombatLockdown() and row:IsProtected() then return end
		local point, anchor, toPoint, x, y = row:GetPoint(1)
		if not (point and y) then return end
		at[row] = { point, anchor, toPoint, x, y }
		if not top or y > top then top = y end
	end
	if fresh then gap = at[rows[from]][5] - rows[from]:GetHeight() - at[rows[from + 1]][5] end
	if not gap then return end
	local zone = {}
	for i = from, to do zone[#zone + 1] = rows[i] end
	table.sort(zone, function(a, b)
		local ta, tb = turns[a.questID] or LAST, turns[b.questID] or LAST
		if ta ~= tb then return ta < tb end
		return a.layoutIndex < b.layoutIndex
	end)
	local y = top
	for _, row in ipairs(zone) do
		local was = at[row]
		if math.abs(was[5] - y) > 0.01 then
			row:ClearAllPoints()
			row:SetPoint(was[1], was[2], was[3], was[4], y)
		end
		y = y - row:GetHeight() - gap
	end
end

local function Sort(fresh)
	local scroll = QuestScrollFrame
	local rows = {}
	for row in scroll.titleFramePool:EnumerateActive() do
		if row.layoutIndex and row.questID then rows[#rows + 1] = row end
	end
	if #rows < 2 then return end
	table.sort(rows, function(a, b) return a.layoutIndex < b.layoutIndex end)
	if not Sorted() then
		wipe(turns)
	elseif not (scroll:IsMouseOver() and next(turns)) then
		-- The order isn't updated while the mouse is on the list, so rows don't move under it.
		turns = Turns()
	end
	-- Rows of one zone have consecutive layout indexes. A zone's heading takes an index, which leaves a gap.
	local from = 1
	for i = 1, #rows do
		if i == #rows or rows[i + 1].layoutIndex ~= rows[i].layoutIndex + 1 then
			if i > from then Stand(rows, from, i, fresh) end
			from = i + 1
		end
	end
end

-- The kept quest

-- The map's kept quest can also change by a click on the map, so `kept` may be out of date.
local function Holding()
	return kept ~= nil and ns.KeptQuest() == kept.key
end

-- Keeps a quest, or one objective of it, highlighted on the map. id nil: clears it.
--   page: see `kept`.
--   still: don't change the map. The docked list moves it with Focus instead.
local function Keep(id, objective, page, still)
	local stop = id and StopOf(id, objective)
	if not stop then
		kept = nil
		ns.KeepQuest(nil)
		return
	end
	local same = ns.KeptQuest() == stop.key
	kept = { id = id, objective = objective, key = stop.key, page = page or nil }
	local map = not still and MapOf(stop)
	if map then Shy.Maps.Open(map) end
	if not same then ns.KeepQuest(stop) end
end

-- Whether a click or ns.ShowQuest has this quest highlighted on the map.
function ns.QuestShown(id)
	return Holding() and kept.id == id and not kept.objective
end

-- "Show on map" in a quest's menu, and a click on its row in the Simple tracker. Calling it again for the same
-- quest clears the highlight.
function ns.ShowQuest(id)
	if Holding() and kept.id == id and not kept.objective then return Keep(nil) end
	local stop = StopOf(id)
	if not stop then return end
	Keep(id)
	local maps = Shy.addons.Maps
	local open = (maps and maps.WindowShown and maps:WindowShown()) or WorldMapFrame:IsShown()
	if open then return end
	-- Keep doesn't open a closed map that already shows the quest's zone, so open it here.
	local best, least
	for _, point in ipairs(stop.places or (R.Where(id))) do
		local yards = W.Distance(point.map, point.x, point.y)
		if not best or (yards and (not least or yards < least)) then best, least = point.map, yards or least end
	end
	if not best then
		local map = GetQuestUiMapID(id)
		best = map and map ~= 0 and map or nil
	end
	if best then Shy.Maps.Open(best) end
end

-- Updates the kept quest after a route rebuild: cleared if it left the log, a finished objective becomes the whole
-- quest, and a finished quest becomes its turn-in.
local function Settle()
	if not Holding() then return end
	local id, objective = kept.id, kept.objective
	if not L.entries[id] then
		Keep(nil)
		return
	end
	local goal = objective and L.Goals(id)[objective]
	if objective and not (goal and not goal.finished) then objective = nil end
	if StopOf(id, objective).key ~= kept.key then Keep(id, objective, kept.page, true) end
end

-- Hover

local function Light(frame, id, objective)
	local stop = StopOf(id, objective)
	if not stop then return end
	lighter = frame
	ns.LightQuest(stop)
end

local function Unlight(frame)
	if frame and lighter ~= frame then return end
	lighter = nil
	ns.LightQuest(nil)
end

local function RowOf(id)
	for row in QuestScrollFrame.titleFramePool:EnumerateActive() do
		if row.questID == id then return row end
	end
end

-- Keeps the row's highlight on while the mouse is on our mark or objective button. The game turns it off then,
-- because the mouse has left the row itself.
local function Glow(frame, on)
	local row = frame.glows
	if on then row = RowOf(frame.id) end
	frame.glows = on and row or nil
	local glow = row and row.HighlightTexture
	if glow then glow:SetShown(on) end
end

-- Opens the tooltip beside the quest's whole row, so it doesn't cover it.
local function Say(frame, lines)
	if T.db.tips == false or #lines == 0 then return end
	frame.said = RowOf(frame.id) or frame
	Tips.Open(frame.said, lines, { side = "RIGHT" })
end

local function Hush(frame)
	if frame.said then Tips.Close(frame.said) end
	frame.said = nil
end

-- A quest's mark

-- The label for what Head does: "Take me there", or the one that undoes it.
local function HeadWords(id, stop)
	if not stop and Shy.Waypoint.QuestID() == id then return ns.SAY.untake end
	return ns.GoWords(stop)
end

local function MarkEnter(self)
	self:SetHovered(true)
	Glow(self, true)
	Light(self, self.id)
	local lines = Tips.Lines()
	Tips.Quest(lines, self.id, true)
	Say(self, lines)
end

local function MarkLeave(self)
	self:SetHovered(false)
	Glow(self, false)
	Hush(self)
	Unlight(self)
end

-- Makes the quest the route's next stop. A second call undoes it.
local function Head(id)
	local stop = RouteStop(id)
	if stop then
		R.Go(stop)
	else
		-- The route has no separate stop for a quest the guide covers, so use the game's arrow.
		Shy.Waypoint.Quest(Shy.Waypoint.QuestID() == id and 0 or id)
	end
end

local function MarkClick(self, button)
	if not self.id then return end
	if button == "LeftButton" then
		if Holding() and kept.id == self.id and not kept.objective then Keep(nil) else Keep(self.id) end
	elseif button == "RightButton" then
		Head(self.id)
	else
		return
	end
	if self:IsMouseMotionFocus() then MarkEnter(self) end
end

local function NewMark(row)
	local mark = ns.CreateMark(row, MARK)
	mark:SetPoint("TOPLEFT", row, "TOPLEFT", MARK_X, MARK_Y)
	mark:SetMouseMotionEnabled(true)
	mark:SetMouseClickEnabled(true)
	mark:SetScript("OnEnter", Safe(MarkEnter))
	mark:SetScript("OnLeave", Safe(MarkLeave))
	mark:SetScript("OnMouseUp", Safe(MarkClick))
	-- On a gamepad, A is the left button and X the right.
	Shy.UI.PadMouse(mark, function()
		if not mark.id then return false end
		return (Holding() and kept.id == mark.id and not kept.objective) and "Unmap" or "Map"
	end, function() return mark.id and "Go" or false end)
	marks[row] = mark
	return mark
end

-- show: false while Blizzard's marker is shown. leading: from Leading(), or nil when show is false.
local function PaintRow(row, show, leading)
	local id = row.questID
	local entry = show and id and L.entries[id]
	local mark = marks[row]
	if not entry then
		if mark then mark:Hide() end
		return
	end
	mark = mark or NewMark(row)
	mark.id = id
	local place = PlaceOf(id)
	if place then
		mark:Set("step", place.lit, place.number)
	elseif entry.complete then
		mark:Set("turnin", leading[id])
	else
		mark:Set("goal", leading[id], nil, ns.QuestKind(id))
	end
	mark:SetPicked(Holding() and kept.id == id)
	mark:Show()
end

-- Objective lines

-- Replaces the numbers, because the count on screen may be newer than the one in L.
local function Blank(text)
	return (text:gsub("%d+", "#"))
end

-- Finds the objective by its text: Blizzard's line doesn't have an index. Nil for other lines, like money to pay.
local function IndexOf(id, text)
	if not text or text == "" then return nil end
	local want = Blank(text)
	for index, goal in ipairs(L.Goals(id)) do
		if goal.text and Blank(goal.text) == want then return index end
	end
end

-- Sets a line's icon, and its background while it's hovered or kept.
local function Ink(hit)
	local held = Holding() and kept.id == hit.id and (kept.objective == nil or kept.objective == hit.index)
	ns.SetEmblem(hit.emblem, hit.done and "?" or ns.ToneSign(hit.kind))
	local accent = Shy.Theme.Accent
	hit.back:SetShown(hit.over or held)
	hit.bar:SetShown(hit.over or held)
	Shy.UI.Tint(hit.back, accent, hit.over and 0.18 or 0.10)
	Shy.UI.Tint(hit.bar, accent, held and 1 or 0.7)
end

local function LineEnter(self)
	self.over = true
	Ink(self)
	Glow(self, true)
	-- self.was: the text's color, put back on leave.
	local text = self:GetParent().Text
	if not self.was then
		self.was = { text:GetTextColor() }
		text:SetTextColor(C.text[1], C.text[2], C.text[3])
	end
	Light(self, self.id, self.index)
	local lines = Tips.Lines()
	if self.index then Tips.Goal(lines, self.id, self.index) else Tips.Quest(lines, self.id, true) end
	Say(self, lines)
end

local function LineLeave(self)
	self.over = false
	Ink(self)
	Glow(self, false)
	if self.was then
		self:GetParent().Text:SetTextColor(self.was[1], self.was[2], self.was[3])
		self.was = nil
	end
	Hush(self)
	Unlight(self)
end

local function LineClick(self, button)
	if not self.id then return end
	if button == "RightButton" then
		-- Opens the row's menu, since this button covers the row.
		local row = RowOf(self.id)
		if row then row:Click("RightButton") end
		return
	end
	if Holding() and kept.id == self.id and kept.objective == self.index then Keep(nil) else Keep(self.id, self.index) end
	if self:IsMouseMotionFocus() then LineEnter(self) end
end

local function NewHit(line)
	local hit = CreateFrame("Button", nil, line)
	hit:SetAllPoints(line)
	hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local x = EMBLEM_X + EMBLEM / 2 + 4
	hit.back = hit:CreateTexture(nil, "BACKGROUND")
	hit.back:SetColorTexture(1, 1, 1, 1)
	hit.back:SetPoint("TOPLEFT", hit, "TOPLEFT", -x, 2)
	hit.back:SetPoint("BOTTOMRIGHT", hit, "BOTTOMRIGHT", 4, -2)
	hit.bar = hit:CreateTexture(nil, "BORDER")
	hit.bar:SetColorTexture(1, 1, 1, 1)
	hit.bar:SetWidth(2)
	hit.bar:SetPoint("TOPLEFT", hit.back, "TOPLEFT")
	hit.bar:SetPoint("BOTTOMLEFT", hit.back, "BOTTOMLEFT")
	hit.emblem = hit:CreateTexture(nil, "ARTWORK")
	hit.emblem:SetSize(EMBLEM, EMBLEM)
	hit:SetScript("OnEnter", Safe(LineEnter))
	hit:SetScript("OnLeave", Safe(LineLeave))
	hit:SetScript("OnClick", Safe(LineClick))
	hits[line] = hit
	return hit
end

local function PaintLine(line, on)
	local hit = hits[line]
	local id = line.questID
	local entry = on and id and L.entries[id]
	local index = entry and not entry.complete and IndexOf(id, line.Text:GetText()) or nil
	if not (entry and (entry.complete or index)) then
		if hit then
			hit:Hide()
			line.Dash:SetAlpha(1)
		end
		return
	end
	hit = hit or NewHit(line)
	hit.id, hit.index, hit.done = id, index, entry.complete or nil
	hit.kind = index and ns.QuestKind(id, index) or nil
	-- The icon replaces the dash, level with the first line of text.
	line.Dash:SetAlpha(0)
	hit.emblem:ClearAllPoints()
	hit.emblem:SetPoint("CENTER", line.Text, "TOPLEFT", -EMBLEM_X, -line.Text:GetLineHeight() / 2)
	Ink(hit)
	hit:Show()
end

-- The list

-- fresh: Blizzard has just laid out the list.
local SafeDraw = Safe(function(fresh)
	local scroll = QuestScrollFrame
	local on = On()
	if kept and not kept.page and not Holding() then kept = nil end
	-- A rebuilt list can take away the row under the mouse without an OnLeave.
	if lighter and not (lighter:IsVisible() and lighter:IsMouseOver()) then Unlight() end
	Sort(fresh)
	local show = on and not C_CVar.GetCVarBool("questPOI")
	local leading = show and Leading() or nil
	for row in scroll.titleFramePool:EnumerateActive() do PaintRow(row, show, leading) end
	for line in scroll.objectiveFramePool:EnumerateActive() do PaintLine(line, on) end
end)

-- always: also while the quest log is hidden.
function Rows.Paint(always, fresh)
	if always or QuestScrollFrame:IsVisible() then SafeDraw(fresh) end
end

-- Blizzard has an event for entering a row (QuestMapLogTitleButton.OnEnter), so only OnLeave is hooked.
local function RowLeave(row)
	local mark = marks[row]
	if mark then mark:SetHovered(false) end
	Unlight(row)
end
local SafeRowLeave = Safe(RowLeave)

local function RowEnter(_, row, id)
	if not (On() and row and id) then return end
	if not left[row] then
		left[row] = true
		row:HookScript("OnLeave", SafeRowLeave)
	end
	local mark = marks[row]
	if mark and mark:IsShown() then mark:SetHovered(true) end
	Light(row, id)
end

-- A quest's page

-- Runs each time Blizzard shows a quest's page, also on every quest log update while it's open.
-- Blizzard opens the quest's map if it knows one. If it doesn't, the map is changed here. That closes the page, so
-- it's opened again.
local function PageShown(id)
	if turning or not On() or not L.entries[id] then return end
	-- You cleared this quest on the map while its page was open: don't keep it again.
	if kept and kept.page and kept.id == id and not Holding() then return end
	local map = GetQuestUiMapID(id) == 0 and not InCombatLockdown() and MapOf(StopOf(id))
	if map then
		turning = true
		OpenWorldMap(map)
		if QuestMapFrame_GetFocusedQuestID() ~= id then QuestMapFrame_ShowQuestDetails(id) end
		turning = nil
	end
	Keep(id, nil, true, true)
	Rows.Paint()
end

local function PageClosed()
	if turning or not (kept and kept.page) then return end
	if Holding() then Keep(nil) else kept = nil end
end

-- The report (/shy quest rows)

-- The last row clicks, and pages opened and closed. Newest last.
local heard = {}
local HEARD = 12
local function Heard(what)
	local search = QuestScrollFrame.SearchBox:GetText()
	heard[#heard + 1] = ("%.1f %s%s"):format(GetTime(), what, search ~= "" and (" (searching \"" .. search .. "\")") or "")
	while #heard > HEARD do table.remove(heard, 1) end
end

local rebuilt = { count = 0 }   -- how often Blizzard built the list. last: call stack of the last build in `heard`
local clicks = setmetatable({}, { __mode = "k" })   -- rows whose OnClick is hooked
local SafeClicked = Safe(function(row, button)
	Heard(("click %s on %s, page %s"):format(tostring(button), tostring(row.questID),
		QuestMapFrame.DetailsFrame:IsShown() and ("open on " .. tostring(QuestMapFrame_GetFocusedQuestID())) or "closed"))
end)
local function HearClicks(row)
	if clicks[row] then return end
	clicks[row] = true
	row:HookScript("OnClick", SafeClicked)
end

function Rows.Report()
	local out = { ("Quest log marks: %s   the game's markers (Show Quest Objectives): %s"):format(On() and "on" or "off",
		C_CVar.GetCVarBool("questPOI") and "on, so the rows keep them" or "off") }
	out[#out + 1] = ("order: %s   gap between rows: %s"):format(Sorted() and "the route's" or "the game's", tostring(gap))
	out[#out + 1] = ("kept on the map: %s   by the log: %s"):format(tostring(ns.KeptQuest()),
		kept and (kept.key .. (kept.page and " (its page)" or "")) or "nothing")
	out[#out + 1] = "last error: " .. tostring(failed)
	out[#out + 1] = ("the list was built %d times since the reload"):format(rebuilt.count)
	out[#out + 1] = "the last clicks on the list, pages shown and closed:"
	for _, line in ipairs(heard) do out[#out + 1] = "  " .. line end
	local rows, lines = 0, 0
	for row in QuestScrollFrame.titleFramePool:EnumerateActive() do
		rows = rows + 1
		local id, mark = row.questID, marks[row]
		local place = id and PlaceOf(id)
		local _, _, _, _, y = row:GetPoint(1)
		out[#out + 1] = ("  %s %s: %s%s, listed %s by the game, turn %s, at %s"):format(tostring(id),
			id and L.entries[id] and L.entries[id].title or "(not read yet)",
			mark and mark:IsShown() and "marked" or "no mark", place and (", place " .. place.number) or "",
			tostring(row.layoutIndex), tostring(id and turns[id]), y and ("%.0f"):format(y) or "?")
	end
	for line in QuestScrollFrame.objectiveFramePool:EnumerateActive() do
		lines = lines + 1
		local hit = hits[line]
		out[#out + 1] = ("    %s \"%s\": %s"):format(tostring(line.questID), tostring(line.Text:GetText()),
			hit and hit:IsShown() and ("objective " .. tostring(hit.index or "turned in") .. ", " .. tostring(hit.kind or "-")) or "left as it is")
	end
	table.insert(out, 5, ("%d rows and %d objective lines in the list now:"):format(rows, lines))
	return table.concat(out, "\n")
end

-- Menus. ShySkin calls these to add our entries to the map's menus:
--   T:MapMenu(root)        the map's filter menu. Returns true.
--   T:LogMenu(root)        the quest log's settings menu.
--   T:QuestMenu(root, id)  a quest's right-click menu. Returns true if it added anything.

-- A checkbox for the setting `key`.
local function Switch(root, key, text, tip)
	local entry = root:CreateCheckbox(text, function() return T.db[key] ~= false end, Safe(function()
		Shy.Settings.Change("Quest", key, T.db[key] == false)
	end))
	entry:SetTooltip(tip)
end

function T:MapMenu(root)
	Switch(root, "mapPins", "Quest pins", "Quest givers, turn-ins and your route's numbered stops.")
	Switch(root, "goals", "Quest objectives", "A mark on each unfinished objective. Point at one to see where to look.")
	return true
end

function T:LogMenu(root)
	Switch(root, "logMarks", "Marks and map lights", "Marks each quest and objective. Hover one to light it up on the map.")
	Switch(root, "logSort", "Quests in route order", "Lists each zone's quests in the order you'll do them, not by level.")
end

function T:QuestMenu(root, id)
	if not (On() and L.entries[id]) then return false end
	local held = Holding() and kept.id == id and not kept.objective
	root:CreateButton(held and ns.SAY.unmap or ns.SAY.map, Safe(function()
		if held then Keep(nil) else Keep(id) end
	end))
	local stop = RouteStop(id)
	-- "heading": the route already takes you there by itself, so there's nothing to choose.
	if R.Going(stop) ~= "heading" then
		root:CreateButton(HeadWords(id, stop), Safe(function() Head(id) end))
	end
	return true
end

ns.OnRoute(Safe(function(rebuilt)
	if rebuilt then Settle() end
end))

ns.OnApply(Safe(function()
	if not On() then
		Unlight()
		if kept then Keep(nil) end
	end
	Rows.Paint(true)
end))

Shy:On("SHY_LOGIN", function()
	hooksecurefunc("QuestLogQuests_Update", function()
		Rows.Paint(true, true)
		for row in QuestScrollFrame.titleFramePool:EnumerateActive() do HearClicks(row) end
		-- For the report: a list rebuilt between mouse down and up loses the click.
		rebuilt.count = rebuilt.count + 1
		local by = (debugstack(3, 8, 0) or ""):gsub("Interface/AddOns/", ""):gsub("%s*\n%s*", " < ")
		if by ~= rebuilt.last then
			rebuilt.last = by
			Heard("list built by " .. by)
		end
	end)
	hooksecurefunc("QuestMapFrame_ShowQuestDetails", Safe(PageShown))
	hooksecurefunc("QuestMapFrame_CloseQuestDetails", Safe(PageClosed))
	hooksecurefunc("QuestMapFrame_ShowQuestDetails", Safe(function(id)
		Heard(("page shown for %s, map %s"):format(tostring(id), tostring(Shy.Maps.ShownMap())))
		-- Whether the page or the list is on screen once Blizzard is done.
		C_Timer.After(0.25, Safe(function()
			local page, list = QuestMapFrame.DetailsFrame, QuestScrollFrame
			Heard(("a moment later: page %s (alpha %.2f, level %d), list %s (alpha %.2f, level %d), log %s"):format(
				page:IsVisible() and "visible" or (page:IsShown() and "shown, not visible" or "hidden"), page:GetEffectiveAlpha(), page:GetFrameLevel(),
				list:IsVisible() and "visible" or (list:IsShown() and "shown, not visible" or "hidden"), list:GetEffectiveAlpha(), list:GetFrameLevel(),
				QuestMapFrame:IsVisible() and "visible" or "not visible"))
		end))
	end))
	hooksecurefunc("QuestMapFrame_CloseQuestDetails", Safe(function()
		local stack = (debugstack(3, 6, 0) or ""):gsub("Interface/AddOns/", ""):gsub("%s*\n%s*", " < ")
		Heard("page closed by " .. stack)
	end))
	EventRegistry:RegisterCallback("QuestMapLogTitleButton.OnEnter", Safe(RowEnter), Rows)
end)

-- The docked list --------------------------------------------------------------------------------------------
-- The "Quests" window beside ShyMaps' window. Blizzard's quest log can't be used there, because opening it closes
-- ShyMaps. It shows and hides with ShyMaps' window while T.db.mapQuests is on. It has two views: the list
-- (ListFill) and one quest's page (PageFill).
--   T:QuestList([on]) -> shown     shows or hides it and saves the setting. nil toggles
--   T:QuestListFollow(open)        ShyMaps calls this when its window opens or closes
--   T:QuestListShown() -> bool
--   T:QuestListRoom() -> units     the width it needs beside the map, 0 while the setting is off
--   T:QuestPage(id [, objective [, stop]]) -> opened   opens a quest's page and moves the map to the quest or
--                                  objective. stop: the route's stop, for a quest that isn't in your log yet.
--                                  Returns false if ShyMaps' window can't open.
-- Bus: SHY_QUEST_LIST (shown), SHY_QUEST_OPENED (id, objective).

local UI = Shy.UI
local LIST = {
	wide = 300, tall = 560, least = { 240, 260 },
	seam = 4,                                  -- gap between the list and the map (Shy.HUD's docking gap)
	strip = 34,                                -- height of the banner from ListStrip
	pad = 8, mark = 16, name = UI.TYPE.body, small = UI.TYPE.note, caps = UI.TYPE.small,
	-- Heights: a quest's name, an objective, a zone. apart: between mark and name. gap: between quests. most:
	-- objectives shown before "and 2 more".
	row = 18, line = 14, heading = 22, apart = 6, gap = 4, most = 4,
	after = 4,                                 -- space at a row's right
	switch = 132, control = 22, between = 6,   -- Zone/Guide switch width, height of the controls, space between them
	aside = 0.55,                              -- opacity of a quest your guide doesn't use
	tick = 12, track = 3, untracked = 0.35,    -- the track button: tick size, offset to the right, opacity when off
	caret = 8,                                 -- fold arrow size on a zone's heading
}
local list            -- the window, made on first use
local ListHide
local listRows, listHeadings = {}, {}
Rows.chain = {}       -- quest IDs of the quest chain you follow, filled by ListFill
local listPage        -- ID of the quest whose page is open, nil for the list
local listAhead       -- the route's stop for that quest, while it isn't in your log yet
local listFilter      -- the filter text in lower case, nil for none

-- The quest whose page is open, and the objective of it kept on the map. Others use this to highlight the open quest.
local told = {}
local function Opened()
	if not (list and list:IsShown() and listPage) then return nil end
	return listPage, Holding() and kept.id == listPage and kept.objective or nil
end
function ns.QuestOpened() return Opened() end
local function Told()
	local id, objective = Opened()
	if told.id == id and told.objective == objective then return end
	told.id, told.objective = id, objective
	Shy:Fire("SHY_QUEST_OPENED", id, objective)
end

-- Moves ShyMaps' map to show a quest's places, or one objective's. It picks the map of the quest's stop on the
-- route, or else the one with the most places.
local function Focus(id, objective)
	local maps = Shy.addons.Maps
	if not (maps and maps.Frame) then return end
	local entry = L.entries[id]
	local points = {}
	if entry and entry.complete and not objective then
		local at = Ender(id)
		if at then points[1] = at end
	else
		for _, point in ipairs((R.Where(id, objective))) do points[#points + 1] = point end
	end
	local stop = RouteStop(id)
	local map = stop and stop.map
	if not map then
		local count, most = {}, 0
		for _, point in ipairs(points) do
			count[point.map] = (count[point.map] or 0) + 1
			if count[point.map] > most then map, most = point.map, count[point.map] end
		end
	end
	if not map then
		local game = GetQuestUiMapID(id)
		map = game and game ~= 0 and game or nil
	end
	if not map then return end
	local on = {}
	for _, point in ipairs(points) do
		if point.map == map then on[#on + 1] = { x = point.x / 10000, y = point.y / 10000 } end
	end
	if stop and stop.map == map and stop.x then on[#on + 1] = { x = stop.x / 10000, y = stop.y / 10000 } end
	if #on == 0 then
		if maps.Open then maps:Open(map) end
		return
	end
	maps:Frame(map, on)
end

-- A quest's name, zone and objectives.
local function Names(entry)
	local out = { entry.title or "", entry.header or "" }
	for _, goal in ipairs(L.Goals(entry.id)) do out[#out + 1] = goal.text end
	return out
end

-- Whether every word typed is in the quest's name, zone, objectives or text, in any order.
local function Matches(entry, words)
	local texts = Names(entry)
	local said = L.Text(entry.id)
	if said then texts[#texts + 1], texts[#texts + 2] = said.goal or "", said.story or "" end
	for i, text in ipairs(texts) do texts[i] = ns.FilterPlain(text) end
	for _, term in ipairs(ns.FilterTerms(words)) do
		local inside = false
		for _, alt in ipairs(term.alts) do
			for _, text in ipairs(texts) do inside = inside or text:find(alt, 1, true) ~= nil end
		end
		if inside == term.neg then return false end
	end
	return true
end

-- The quests in your log that match, as a set of entries. Typos are allowed when nothing matches as typed.
local function Found(words)
	local out = {}
	for _, entry in ipairs(L.order) do
		if Matches(entry, words) then out[entry] = true end
	end
	return next(out) and out or ns.FilterClose(words, L.order, Names) or out
end

-- True while the quest window is off. The list then shows nothing about the route or your guide, and each row gets a
-- button to track the quest.
local function Plain() return not ns.Routed() end

-- Whether a zone's quests are unfolded, here and in the Simple tracker. Until you fold or unfold a zone, only
-- `first` is open: the zone you're in, or the guide's group.
function ns.ZoneOpen(zone, first)
	local kept = ns.char and ns.char.listZones
	if kept and kept[zone] ~= nil then return kept[zone] end
	return zone == first
end
local ListFill
function ns.SetZoneOpen(zone, open)
	ns.char.listZones = ns.char.listZones or {}
	ns.char.listZones[zone] = open and true or false
	if ListFill then ListFill() end
	if ns.OurTracker then ns.OurTracker.Refresh() end
end

-- Name of the nearest one you can turn the quest in to, or nil.
function ns.QuestTaker(id)
	local at = Ender(id)
	return at and at.who or nil
end

-- Splits "Harvest Watcher slain: 3/20" into the text and "3/20".
local function Counted(text)
	local words, have, need = (text or ""):match("^(.-):?%s*(%d+)/(%d+)%s*$")
	if words and words ~= "" then return words, have .. "/" .. need end
	return text or "", nil
end

-- A quest's right-click menu. Options for ns.QuestActions: `page` leaves out "Quest details", since clicking the row
-- opens them, and `show` makes "Show on map" move ShyMaps' map.
local function ListMenu(row)
	local id = row.id
	local entry = id and L.entries[id]
	if not entry then return end
	UI.ContextMenu(row, function(root)
		local SAY = ns.SAY
		local stop = RouteStop(id)
		local title = ns.QuestHead and ns.QuestHead(root, id, entry.title, stop) or root:CreateTitle(entry.title)
		if not Plain() then
			local going = R.Going(stop)
			if going == "heading" then
				if ns.HeadFact then ns.HeadFact(title, SAY.heading) end
			else
				local words = HeadWords(id, stop)
				local go = root:CreateButton(words, Safe(function() Head(id) end))
				go:SetIcon(UI.MenuGlyph(words == SAY.untake and "back" or "route"))
				if words ~= SAY.untake then go:SetPrimary() end
			end
		end
		if ns.QuestActions then
			local held = Holding() and kept.id == id and not kept.objective
			ns.QuestActions(root, id, entry.title, stop, { page = true, show = { on = held, click = Safe(function()
				if held then
					Keep(nil)
				else
					Keep(id, nil, nil, true)
					Focus(id)
				end
			end) } })
		end
	end, { row = row })
end

local ListOpen

-- Highlights the row while hovered, and while its quest is kept on the map.
local function RowPaint(row)
	row.light:Set(row.over, row.id ~= nil and Holding() and kept.id == row.id and not kept.objective)
end

local function ListRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.light = UI.RowLight(row, { top = 1, bottom = 1 })
	row.mark = ns.CreateMark(row, LIST.mark)
	row.mark:SetPoint("TOPLEFT", row, "TOPLEFT", UI.ROW_INSET, -1)
	row.mark:EnableMouse(false)
	row.name = UI.Text(row, "", LIST.name)
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", UI.ROW_INSET + LIST.mark + LIST.apart, -2)
	row.name:SetWordWrap(false)
	row.name:SetJustifyH("LEFT")
	row.level = UI.Text(row, "", LIST.small, false, C.dim)
	row.level:SetJustifyH("RIGHT")
	-- The button that tracks the quest. Only shown while Plain().
	row.track = CreateFrame("Button", nil, row)
	row.track:SetSize(LIST.mark, LIST.mark)
	row.track:SetPoint("TOPRIGHT", row, "TOPRIGHT", -LIST.after + LIST.track, 1)
	row.track.glyph = row.track:CreateTexture(nil, "ARTWORK")
	row.track.glyph:SetSize(LIST.tick, LIST.tick)
	row.track.glyph:SetPoint("CENTER")
	UI.Mipped(row.track.glyph, Shy.Skin.GLYPH.tick)
	row.track:SetScript("OnClick", Safe(function(self)
		local id = self:GetParent().id
		if not id then return end
		if C_QuestLog.GetQuestWatchType(id) ~= nil then C_QuestLog.RemoveQuestWatch(id) else C_QuestLog.AddQuestWatch(id) end
		ListFill()
	end))
	UI.Help(row.track, ns.SAY.onscreen, function()
		local id = row.id
		if id and C_QuestLog.GetQuestWatchType(id) ~= nil then return "This quest is on your screen. Click to hide it." end
		return "Click to show this quest on your screen."
	end)
	row.track:Hide()
	row.lines, row.counts = {}, {}
	row:SetScript("OnEnter", Safe(function(self)
		self.over = true
		RowPaint(self)
		if self.id then Light(self, self.id) end
	end))
	row:SetScript("OnLeave", Safe(function(self)
		self.over = false
		RowPaint(self)
		Unlight(self)
	end))
	row:SetScript("OnClick", Safe(function(self, button)
		local id = self.id
		if not id then return end
		if button == "RightButton" then
			ListMenu(self)
			return
		elseif IsModifiedClick("CHATLINK") and ChatFrameUtil.TryInsertQuestLinkForQuestID(id) then
			return
		end
		ListOpen(id)
	end))
	-- Gamepad: A opens the page, X the menu, Y tracks the quest.
	UI.PadOwn(row)
	UI.PadAction(row, "A", { text = function() return row.id and "Open" or false end })
	UI.PadAction(row, "X", { text = function() return row.id and "Menu" or nil end, run = function() ListMenu(row) end })
	UI.PadAction(row, "Y", { text = function()
		if not (row.id and row.track:IsShown()) then return nil end
		return C_QuestLog.GetQuestWatchType(row.id) ~= nil and "Hide" or "Show"
	end, run = function() row.track:Click("LeftButton") end })
	return row
end

-- Sets line i under a quest's name: the text and, at the right, the count.
local function ListLine(row, i, words, count, color)
	local text, right = row.lines[i], row.counts[i]
	if not text then
		text = UI.Text(row, "", LIST.small, false, C.dim)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		right = UI.Text(row, "", LIST.small, false, C.text)
		right:SetJustifyH("RIGHT")
		row.lines[i], row.counts[i] = text, right
	end
	local y = -(LIST.row + (i - 1) * LIST.line)
	text:ClearAllPoints()
	text:SetPoint("TOPLEFT", row, "TOPLEFT", UI.ROW_INSET + LIST.mark + LIST.apart, y)
	right:ClearAllPoints()
	right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -LIST.after, y)
	right:SetText(count or "")
	text:SetWidth(math.max(20, row:GetWidth() - UI.ROW_INSET - LIST.after - LIST.mark - LIST.apart - (count and right:GetStringWidth() + 8 or 0)))
	text:SetText(words)
	UI.Ink(text, color or C.dim)
	text:Show()
	right:Show()
end

-- Fills a quest's row and returns its height. wide: its width. aside: your guide doesn't use this quest, so fade it.
local function ListPaint(row, entry, wide, leading, aside)
	local id = entry.id
	row.id = id
	row:SetWidth(wide)
	row:SetAlpha(aside and LIST.aside or 1)
	-- Background color: gold for a quest of the chain you follow, blue for one you put on your route.
	local wash = Rows.chain[id] and ns.Chain.Color() or (ns.Plan and ns.Plan.Picked(id) and ns.MARK.gem) or nil
	if row.washed ~= wash then
		row.washed = wash
		if wash then
			if not row.wash then
				row.wash = row:CreateTexture(nil, "BACKGROUND")
				row.wash:SetAllPoints()
				row.wash:SetColorTexture(1, 1, 1, 1)
			end
			Shy.Gradient(row.wash, "HORIZONTAL", wash[1], wash[2], wash[3], 0.20, wash[1], wash[2], wash[3], 0.03)
			row.wash:Show()
		elseif row.wash then
			row.wash:Hide()
		end
	end
	RowPaint(row)
	local plain = Plain()
	local place = not plain and PlaceOf(id)
	row.mark:SetFlat(not place)
	if place then
		row.mark:Set("step", place.lit, place.number)
	elseif entry.complete then
		row.mark:Set("turnin", leading[id])
	else
		row.mark:Set("goal", leading[id], nil, ns.QuestKind(id))
	end
	row.mark:SetPicked(Holding() and kept.id == id)
	row.track:SetShown(plain)
	if plain then
		local tracked = C_QuestLog.GetQuestWatchType(id) ~= nil
		UI.Tint(row.track.glyph, tracked and Shy.Theme.Accent or C.dim, tracked and 1 or LIST.untracked)
	end
	local level = entry.level or 0
	local color = GetQuestDifficultyColor(level > 0 and level or L.Level())
	row.level:SetText(level > 0 and tostring(level) or "")
	row.level:SetTextColor(color.r, color.g, color.b)
	row.level:ClearAllPoints()
	row.level:SetPoint("TOPRIGHT", row, "TOPRIGHT", -LIST.after - (plain and LIST.mark or 0), -3)
	row.name:SetWidth(math.max(20, wide - UI.ROW_INSET - LIST.after - LIST.mark - LIST.apart - row.level:GetStringWidth() - 8
		- (plain and LIST.mark or 0)))
	UI.Ink(row.name, C.text)
	row.name:SetText(listFilter and ns.LightWords and (ns.LightWords(entry.title, listFilter, true)) or entry.title)
	local n = 0
	if entry.failed then
		n = 1
		ListLine(row, n, "Failed: abandon it and take it again", nil, C.bad)
	elseif entry.complete then
		n = 1
		local who = ns.QuestTaker(id)
		ListLine(row, n, who and ("Turn in to " .. who) or "Ready to turn in", nil, C.good)
	else
		local open = {}
		for _, goal in ipairs(L.Goals(id)) do
			if not goal.finished and goal.text and goal.text ~= "" then open[#open + 1] = goal end
		end
		for i, goal in ipairs(open) do
			n = n + 1
			if i > LIST.most then
				ListLine(row, n, ("and %d more"):format(#open - LIST.most))
				break
			end
			local words, count = Counted(goal.text)
			ListLine(row, n, words, count)
		end
	end
	for i = n + 1, #row.lines do
		row.lines[i]:Hide()
		row.counts[i]:Hide()
	end
	local tall = LIST.row + n * LIST.line
	row:SetHeight(tall)
	row:Show()
	return tall
end

local function ListHeading(parent, i)
	local h = listHeadings[i]
	if not h then
		h = CreateFrame("Button", nil, parent)
		h:SetHeight(LIST.heading)
		h:RegisterForClicks("LeftButtonUp")
		h.caret = h:CreateTexture(nil, "ARTWORK")
		h.caret:SetSize(LIST.caret, LIST.caret)
		UI.Mipped(h.caret, Shy.Skin.GLYPH.caret)
		h.caret:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 5)
		h.text = UI.Text(h, "", LIST.caps, false, C.dim)
		h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", LIST.caret + 4, 5)
		h:SetScript("OnEnter", function(self)
			UI.Ink(self.text, C.hot)
			UI.Tint(self.caret, C.hot, 1)
		end)
		h:SetScript("OnLeave", function(self)
			UI.Ink(self.text, C.dim)
			UI.Tint(self.caret, C.dim, 1)
		end)
		h:SetScript("OnClick", Safe(function(self)
			if not self.zone or listFilter then return end
			ns.SetZoneOpen(self.zone, not self.open)
		end))
		UI.Tint(h.caret, C.dim, 1)
		h.count = UI.Text(h, "", LIST.caps, false, C.dim)
		h.count:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 5)
		h.rule = h:CreateTexture(nil, "ARTWORK")
		h.rule:SetHeight(1)
		UI.Paint(h.rule, C.border, UI.RULE.faint)
		listHeadings[i] = h
	end
	return h
end

-- What leads you instead of your guide or zone: a stop you added, a quest chain or a dungeon's quests. Must match the
-- quest window's banner (Run.lua). Returns nil, or: label, name, color, text of the button back, its function.
local function ListMode()
	local first = ns.Plan and ns.Plan.List()[1]
	if first then
		return "YOUR ROUTE", first.title or "", ns.MARK.gem, ns.Following() and "Back to guide" or "Back to zone", ns.Plan.Clear
	end
	local guide = ns.Guide and ns.Guide.current
	if not (guide and guide.run and ns.Run) then return nil end
	if guide.chain then return "QUEST CHAIN", guide.title, ns.Chain.Color(), ns.Run.BackWords(true), ns.Chain.Stop end
	return "DUNGEON RUN", guide.title, guide.theme and guide.theme.color or C.hot, ns.Run.BackWords(true), ns.Run.Stop
end

-- Headings of the two groups shown while you follow a guide or a chain.
local function ListGroups()
	if ns.Chain and ns.Chain.Doing() then return "Your chain", "Not in your chain" end
	return "Your guide", "Not in your guide"
end

-- The banner above the list that shows ListMode's values. Made on first use.
local function ListStrip(parent)
	local strip = list.strip
	if strip then return strip end
	strip = CreateFrame("Frame", nil, parent)
	strip:SetHeight(LIST.strip)
	strip.wash = strip:CreateTexture(nil, "BACKGROUND")
	strip.wash:SetAllPoints()
	strip.wash:SetColorTexture(1, 1, 1, 1)
	strip.bar = strip:CreateTexture(nil, "ARTWORK")
	strip.bar:SetPoint("TOPLEFT")
	strip.bar:SetPoint("BOTTOMLEFT")
	strip.bar:SetWidth(2)
	strip.bar:SetColorTexture(1, 1, 1, 1)
	strip.kicker = UI.Text(strip, "", LIST.caps, true, C.text)
	strip.kicker:SetPoint("TOPLEFT", 10, -5)
	strip.kicker:SetWordWrap(false)
	strip.title = UI.Text(strip, "", LIST.name, false, C.text)
	strip.title:SetPoint("TOPLEFT", 10, -18)
	strip.title:SetJustifyH("LEFT")
	strip.title:SetWordWrap(false)
	strip.back = CreateFrame("Button", nil, strip)
	strip.back.label = UI.Text(strip.back, "", LIST.caps, true, C.dim)
	strip.back.label:SetPoint("CENTER")
	strip.back:SetPoint("TOPRIGHT", -4, -3)
	strip.back:SetScript("OnEnter", function(self) UI.Ink(self.label, C.hot) end)
	strip.back:SetScript("OnLeave", function(self) UI.Ink(self.label, C.dim) end)
	strip.back:SetScript("OnClick", Safe(function(self)
		if self.act then self.act() end
	end))
	list.strip = strip
	return strip
end

-- Groups the quests that match the filter. With a guide: the quests it uses, then the rest. Without: by zone, the
-- one you're in first. In a group, quests with a number on the route come first.
-- Returns the group names in order, name -> quests, and the name that is unfolded by default.
local function ListZones()
	local here = GetZoneText()
	local order, by = {}, {}
	local plain = Plain()
	local guided = not plain and ns.Following() and ns.Guide and ns.Guide.Uses
	local mine, rest = ListGroups()
	local found = listFilter and Found(listFilter)
	for index, entry in ipairs(L.order) do
		local zone = entry.header or OTHER
		if guided then zone = ns.Guide.Uses(entry.id) and mine or rest end
		if found and not found[entry] then zone = nil end
		if zone then
			if not by[zone] then
				by[zone] = {}
				order[#order + 1] = zone
			end
			local place = not plain and PlaceOf(entry.id)
			by[zone][#by[zone] + 1] = { entry = entry, turn = place and place.number or (1000 + index) }
		end
	end
	local first = guided and mine or here
	for i, zone in ipairs(order) do
		if zone == first and i > 1 then
			table.remove(order, i)
			table.insert(order, 1, zone)
			break
		end
	end
	for _, zone in ipairs(order) do
		table.sort(by[zone], function(a, b) return a.turn < b.turn end)
	end
	return order, by, first
end

-- Shows or hides the Zone/Guide switch and lays out the controls. page: a quest's page is open.
-- With the switch, the filter is in a second row under it. Without, the filter takes the switch's place.
local function Ways(page)
	if not list or not list.mode then return end
	local ways = not page and not Plain() and (T.db.levelling == true or (ns.Run ~= nil and ns.Run.Doing() and true or false))
	list.mode:SetShown(ways)
	if list.counted == ways then return end
	list.counted = ways
	local body, top = list.waysBody, list.waysTop
	list.count:ClearAllPoints()
	list.count:SetPoint("RIGHT", body, "TOPRIGHT", -LIST.pad, -(top + LIST.control / 2))
	list.filter:ClearAllPoints()
	if ways then
		list.filter:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -(top + LIST.control + LIST.between))
		list.filter:SetPoint("RIGHT", body, "RIGHT", -LIST.pad, 0)
	else
		list.filter:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -top)
		list.filter:SetPoint("RIGHT", list.count, "LEFT", -2 * LIST.between, 0)
	end
	local below = top + (ways and 2 or 1) * (LIST.control + LIST.between)
	list.scroll:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -below)
end

function ListFill()
	if not (list and list:IsShown()) or listPage then return end
	local area = list.scroll
	local wide = math.max(60, area:GetWidth() - 14)
	area.content:SetWidth(wide)
	local plain = Plain()
	local leading = plain and {} or Leading()
	local order, by, first = ListZones()
	local y, r = 0, 0
	local guided = not plain and ns.Following()
	-- While you filter, every zone with a match is open.
	local function Open(zone)
		return listFilter ~= nil or ns.ZoneOpen(zone, first)
	end
	local _, rest = ListGroups()
	local kicker, title, color, backWords, back = ListMode()
	if kicker then
		local strip = ListStrip(area.content)
		strip:ClearAllPoints()
		strip:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, 0)
		strip:SetWidth(wide)
		if strip.color ~= color then
			strip.color = color
			Shy.Gradient(strip.wash, "HORIZONTAL", color[1], color[2], color[3], 0.26, color[1], color[2], color[3], 0.02)
			strip.bar:SetVertexColor(color[1], color[2], color[3], 1)
			strip.kicker:SetTextColor(color[1], color[2], color[3])
		end
		strip.kicker:SetText(kicker)
		strip.back.label:SetText(backWords)
		strip.back:SetSize(strip.back.label:GetStringWidth() + 8, 16)
		strip.back.act = back
		strip.title:SetWidth(wide - 20)
		strip.title:SetText(title)
		strip:Show()
		y = LIST.strip + LIST.apart
	elseif list.strip then
		list.strip:Hide()
	end
	local guide = ns.Guide and ns.Guide.current
	wipe(Rows.chain)
	for _, id in ipairs(guide and guide.chain and guide.quests or Rows.chain) do Rows.chain[id] = true end
	for i, zone in ipairs(order) do
		local h = ListHeading(area.content, i)
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
		h:SetWidth(wide)
		h.text:SetText(zone:upper())
		-- Number of quests and their level range.
		local low, high
		for _, each in ipairs(by[zone]) do
			local level = each.entry.level or 0
			if level > 0 then low, high = math.min(low or level, level), math.max(high or level, level) end
		end
		local levels = low and (low == high and ns.LevelText(low) or (ns.LevelText(low) .. UI.Wrap(C.dim, "-") .. ns.LevelText(high))) or ""
		h.count:SetText(#by[zone] .. (levels ~= "" and (UI.Wrap(C.dim, "  ·  ") .. levels) or ""))
		-- Both ends hang on the heading at a whole pixel. Hung on the two texts, a 1px line can draw 0 or 2 pixels thick.
		local middle = 5 + math.floor(LIST.caps / 2)
		h.rule:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", LIST.caret + 4 + math.ceil(h.text:GetStringWidth()) + 6, middle)
		h.rule:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -math.ceil(h.count:GetStringWidth()) - 6, middle)
		local open = Open(zone)
		h.zone, h.open = zone, open
		h.caret:SetRotation(open and 0 or math.pi / 2)
		h:Show()
		y = y + LIST.heading
		for _, each in ipairs(open and by[zone] or {}) do
			r = r + 1
			local row = listRows[r] or ListRow(area.content)
			listRows[r] = row
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -y)
			y = y + ListPaint(row, each.entry, wide, leading, guided and zone == rest) + LIST.gap
		end
	end
	for i = #order + 1, #listHeadings do listHeadings[i]:Hide() end
	for i = r + 1, #listRows do
		listRows[i]:Hide()
		listRows[i].id = nil
	end
	area.content:SetHeight(math.max(1, y + (#order == 0 and LIST.heading or 0)))   -- list.none has a heading's room
	area:UpdateScrollChildRect()
	area:Update()
	list.count:SetText(("%d of %d"):format(L.held or #L.order, L.most or 25))
	if #order == 0 then
		list.none:SetText(listFilter and "No quest matches that." or "Your quest log is empty")
		list.none:SetPoint("TOPLEFT", area.content, "TOPLEFT", 0, -(y + LIST.between))   -- under the banner, if it shows
	end
	list.none:SetShown(#order == 0)
	if list.mode then
		list.mode:Refresh()
		Ways(listPage ~= nil)
	end
end

-- A quest's page ------------------------------------------------------------------------------------------------
-- Texts, items, lines and buttons are reused: pageUsed counts how many of each the current page uses, and PageFill
-- hides the rest.

local PAGE = { title = UI.TYPE.title, text = UI.TYPE.note, caps = UI.TYPE.small, row = 26, icon = 20, gap = 10, after = 4, foot = 22 }
local pageTexts, pageItems, pageRules, pageGoals = {}, {}, {}, {}
local pageUsed = { texts = 0, items = 0, rules = 0, goals = 0 }

local function PageText(parent, size, color, wrap)
	pageUsed.texts = pageUsed.texts + 1
	local text = pageTexts[pageUsed.texts]
	if not text then
		text = UI.Text(parent, "", size)
		text:SetJustifyH("LEFT")
		text:SetJustifyV("TOP")
		pageTexts[pageUsed.texts] = text
	end
	text:SetFontObject(UI.TextFont(size))
	text:SetWordWrap(wrap ~= false)
	text:SetSpacing(wrap ~= false and 2 or 0)
	UI.Ink(text, color or C.text)
	text:ClearAllPoints()
	text:Show()
	return text
end

-- The functions below draw at `y` (down from the page's top) and return the y under what they drew. wide: page width.

local function PageHeading(parent, y, wide, words)
	local text = PageText(parent, PAGE.caps, C.dim, false)
	text:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
	text:SetText(words:upper())
	pageUsed.rules = pageUsed.rules + 1
	local rule = pageRules[pageUsed.rules]
	if not rule then
		rule = parent:CreateTexture(nil, "ARTWORK")
		rule:SetHeight(1)
		UI.Paint(rule, C.border, UI.RULE.faint)
		pageRules[pageUsed.rules] = rule
	end
	rule:ClearAllPoints()
	-- On the page at both ends, like the list's headings.
	local middle = -math.floor(y + PAGE.caps / 2)
	rule:SetPoint("TOPLEFT", parent, "TOPLEFT", math.ceil(text:GetStringWidth()) + 6, middle)
	rule:SetPoint("TOPRIGHT", parent, "TOPLEFT", wide, middle)
	rule:Show()
	return y + PAGE.caps + 8
end

local function PageWords(parent, y, x, wide, words, size, color)
	local text = PageText(parent, size or PAGE.text, color)
	text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
	text:SetWidth(wide - x)
	text:SetText(words)
	return y + math.ceil(text:GetStringHeight())
end

-- A reward. row: from ns.Offer.ItemRow, with `item` or `spell` set.
local function PageItem(parent, y, wide, row)
	pageUsed.items = pageUsed.items + 1
	local item = pageItems[pageUsed.items]
	if not item then
		item = CreateFrame("Button", nil, parent)
		item:SetHeight(PAGE.row)
		item.icon = item:CreateTexture(nil, "ARTWORK")
		item.icon:SetSize(PAGE.icon, PAGE.icon)
		item.icon:SetPoint("LEFT", 0, 0)
		item.slot = Shy.Slot.New(item, { to = item.icon, icon = item.icon, hover = false })
		item.name = UI.Text(item, "", PAGE.text)
		item.name:SetPoint("LEFT", item.icon, "RIGHT", 8, 0)
		item.name:SetJustifyH("LEFT")
		item.name:SetWordWrap(false)
		item.right = UI.Text(item, "", PAGE.text, false, C.dim)
		item.right:SetPoint("RIGHT", item, "RIGHT", 0, 0)
		item.right:SetJustifyH("RIGHT")
		item.light = item:CreateTexture(nil, "BACKGROUND")
		item.light:SetAllPoints()
		UI.Paint(item.light, C.hot, UI.HOVER.row)
		item.light:Hide()
		item:SetScript("OnEnter", function(self)
			self.light:Show()
			local tip = UI.GameTipAt(self, self.icon)
			if self.spell then tip:SetSpellByID(self.spell) elseif self.item then tip:SetItemByID(self.item) end
			GameTooltip:Show()
		end)
		item:SetScript("OnLeave", function(self)
			self.light:Hide()
			GameTooltip:Hide()
		end)
		item:SetScript("OnClick", function(self)
			local link = self.link or (self.item and select(2, C_Item.GetItemInfo(self.item)))
			if link and IsModifiedClick() then HandleModifiedItemClick(link) end
		end)
		pageItems[pageUsed.items] = item
	end
	item.item, item.spell, item.link = row.item, row.spell, row.link
	item.icon:SetTexture(row.icon)
	item.right:SetText(row.right or "")
	UI.Ink(item.right, row.rightColor or C.dim)
	item.name:SetText(row.text or "")
	local color = row.color or C.text
	item.name:SetTextColor(color[1], color[2], color[3])
	item:ClearAllPoints()
	item:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
	item:SetWidth(wide)
	item.name:SetWidth(math.max(20, wide - PAGE.icon - 8 - item.right:GetStringWidth() - 10))
	item:Show()
	return y + PAGE.row
end

local function GoalPaint(hit)
	hit.light:Set(hit.over, Holding() and kept.id == hit.id and kept.objective == hit.index)
end

-- The button over an objective, from y `top` to `bottom`. A click shows that objective on the map. A second click
-- shows the whole quest again.
local function PageGoal(parent, top, bottom, wide, id, index)
	pageUsed.goals = pageUsed.goals + 1
	local hit = pageGoals[pageUsed.goals]
	if not hit then
		hit = CreateFrame("Button", nil, parent)
		hit.light = UI.RowLight(hit, { top = 1, bottom = 1 }, parent)
		hit:SetScript("OnEnter", Safe(function(self)
			self.over = true
			GoalPaint(self)
			Light(self, self.id, self.index)
		end))
		hit:SetScript("OnLeave", Safe(function(self)
			self.over = false
			GoalPaint(self)
			Unlight(self)
		end))
		hit:SetScript("OnClick", Safe(function(self)
			local whole = Holding() and kept.id == self.id and kept.objective == self.index
			Keep(self.id, not whole and self.index or nil, nil, true)
			Focus(self.id, not whole and self.index or nil)
			for i = 1, pageUsed.goals do GoalPaint(pageGoals[i]) end
			Told()
		end))
		pageGoals[pageUsed.goals] = hit
	end
	hit.id, hit.index = id, index
	hit:ClearAllPoints()
	hit:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	hit:SetSize(wide, math.max(1, bottom - top))
	GoalPaint(hit)
	hit:Show()
end

-- The part under the name for a quest that isn't in your log yet. stop: the route's stop for it.
local function PageAhead(body, y, wide, id, stop)
	local zone = stop.map and W.MapName(stop.map)
	-- A guide's stop can pick up and turn in quests, so check its action for this one.
	local handIn = stop.kind == "turnin"
	for _, action in ipairs(stop.view and stop.view.actions or stop.actions or {}) do
		if action.id == id then handIn = action.kind == "turnin" end
	end
	-- Some quests start from an item instead of someone at the stop.
	local start = not handIn and ns.Why and D.Quest(id) and ns.Why.Starts(D.Quest(id))
	local where = handIn and ("Turn in to " .. (stop.who or ""))
		or (start and start.item and ("From " .. start.name))
		or ("Pick up from " .. (stop.who or ""))
	if zone then where = where .. "  \194\183  " .. zone end
	y = PageWords(body, y, 0, wide, where, PAGE.text, C.dim) + PAGE.gap
	y = PageHeading(body, y, wide, "Objectives")
	y = PageWords(body, y, 0, wide, "Not in your log yet", PAGE.text, C.dim) + PAGE.after
	local offer = D.Offer(id)
	if offer and offer.says then y = PageWords(body, y + PAGE.after, 0, wide, D.Says(offer.says), PAGE.text, C.text) end
	return y
end

local function PageFill()
	local id = listPage
	local entry = id and L.entries[id]
	-- Not in your log yet: use our quest data, and the route's stop for it.
	local quest = id and D.Quest(id)
	local ahead = not entry and quest and listAhead
	if not (list and (entry or ahead)) then return end
	local area = list.pageScroll
	local body = area.content
	local wide = math.max(60, area:GetWidth() - 14)
	body:SetWidth(wide)
	pageUsed.texts, pageUsed.items, pageUsed.rules, pageUsed.goals = 0, 0, 0, 0
	local y = 2
	local level = entry and entry.level or quest and quest.level or 0
	local color = GetQuestDifficultyColor(level > 0 and level or L.Level())
	local levelText = PageText(body, PAGE.text, C.dim, false)
	levelText:SetPoint("TOPRIGHT", body, "TOPLEFT", wide, -(y + 2))
	levelText:SetJustifyH("RIGHT")
	levelText:SetText(level > 0 and ("Level " .. level) or "")
	local title = PageText(body, PAGE.title, C.text)
	title:SetFontObject(UI.TitleFont and UI.TitleFont(PAGE.title) or UI.TextFont(PAGE.title))
	title:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
	title:SetWidth(wide - levelText:GetStringWidth() - 10)
	title:SetText(entry and entry.title or quest.name)
	title:SetTextColor(color.r, color.g, color.b)
	y = y + math.ceil(title:GetStringHeight()) + 2
	if ahead then
		y = PageAhead(body, y, wide, id, ahead)
	else
		local at = Ender(id)
		local where = entry.header or ""
		if at and at.who then where = (where ~= "" and (where .. "  \194\183  ") or "") .. "Turn in to " .. at.who end
		if where ~= "" then y = PageWords(body, y, 0, wide, where, PAGE.text, C.dim) end
		y = y + PAGE.gap
		y = PageHeading(body, y, wide, "Objectives")
		if entry.failed then
			y = PageWords(body, y, 0, wide, "Failed: abandon it and take it again", PAGE.text, C.bad) + PAGE.after
		elseif entry.complete then
			y = PageWords(body, y, 0, wide, "Ready to turn in", PAGE.text, C.good) + PAGE.after
		end
		for index, goal in ipairs(L.Goals(id)) do
			if goal.text and goal.text ~= "" then
				local words, count = Counted(goal.text)
				-- A line with a button is indented to leave room for the bar of its highlight.
				local opens = not entry.complete
				local inset = opens and UI.ROW_INSET or 0
				if count then
					local right = PageText(body, PAGE.text, goal.finished and C.good or C.text, false)
					right:SetPoint("TOPRIGHT", body, "TOPLEFT", wide - (opens and LIST.after or 0), -y)
					right:SetJustifyH("RIGHT")
					right:SetText(count)
				end
				local top = y
				y = PageWords(body, y, inset, wide - 44, words, PAGE.text, goal.finished and C.dim or C.text)
				if opens then PageGoal(body, top, y, wide, id, index) end
				y = y + PAGE.after
			end
		end
	end
	-- L.Text only has quests in your log. For others the story comes from our data.
	local text = L.Text(id) or {}
	local story = text.story or (ahead and D.Story(id))
	if text.goal then y = PageWords(body, y + PAGE.after, 0, wide, text.goal, PAGE.text, C.text) end
	if story then
		y = PageHeading(body, y + PAGE.gap, wide, "Description")
		y = PageWords(body, y, 0, wide, story, PAGE.text, C.dim)
	end
	-- The game only gives XP and money for quests in your log. Otherwise use our data.
	local offer = D.Offer(id) or {}
	local xp = entry and GetQuestLogRewardXP(id)
	if not (xp and xp > 0) and quest then xp = L.Pays(quest) end
	local money = entry and GetQuestLogRewardMoney(id) or 0
	if money <= 0 then money = offer.money or 0 end
	local items, choices = offer.items or {}, offer.choices or {}
	if (xp and xp > 0) or money > 0 or #items > 0 or #choices > 0 or offer.spell then
		y = PageHeading(body, y + PAGE.gap, wide, "Rewards")
		local pays = {}
		if xp and xp > 0 then pays[#pays + 1] = UI.Wrap(C.alert, ("+%s XP"):format(BreakUpLargeNumbers(xp))) end
		if money > 0 then pays[#pays + 1] = UI.Money(money, false, PAGE.text) end
		if #pays > 0 then y = PageWords(body, y, 0, wide, table.concat(pays, "  \194\183  "), PAGE.text) + PAGE.after end
		local itemRow = ns.Offer and ns.Offer.ItemRow
		if itemRow and #choices > 0 then
			if #choices > 1 then y = PageWords(body, y + PAGE.after, 0, wide, "Choose one:", PAGE.text, C.dim) + PAGE.after end
			for _, each in ipairs(choices) do y = PageItem(body, y, wide, itemRow(each)) end
		end
		if itemRow and #items > 0 then
			if #choices > 1 then y = PageWords(body, y + PAGE.after, 0, wide, "And you get:", PAGE.text, C.dim) + PAGE.after end
			for _, each in ipairs(items) do y = PageItem(body, y, wide, itemRow(each)) end
		end
		if offer.spell then
			y = PageItem(body, y, wide, { icon = C_Spell.GetSpellTexture(offer.spell), text = C_Spell.GetSpellName(offer.spell) or "A spell",
				spell = offer.spell, right = "You learn it", rightColor = C.dim })
		end
	end
	for i = pageUsed.texts + 1, #pageTexts do pageTexts[i]:Hide() end
	for i = pageUsed.items + 1, #pageItems do pageItems[i]:Hide() end
	for i = pageUsed.rules + 1, #pageRules do pageRules[i]:Hide() end
	for i = pageUsed.goals + 1, #pageGoals do pageGoals[i]:Hide() end
	body:SetHeight(math.max(1, y + PAGE.gap))
	area:Update()
	-- The buttons at the bottom. "heading": the route already takes you there, so the button is only a label.
	local stop = RouteStop(id)
	local heading = R.Going(stop) == "heading"
	local words = heading and ns.SAY.heading or HeadWords(id, stop)
	list.go:SetLabel(words)
	list.go:SetPrimary(not heading and words ~= ns.SAY.untake)
	list.go:SetUsable(not heading)
	if not entry then return end
	list.track:SetOn(C_QuestLog.GetQuestWatchType(id) ~= nil)
	local share = C_QuestLog.IsPushableQuest(id) and IsInGroup() and not InCombatLockdown()
	list.share:SetUsable(share, not IsInGroup() and "Only with a group" or InCombatLockdown() and "After the fight" or "This quest can't be shared")
end

-- Switches to quest `id`'s page, or to the list when id is nil.
local function ListView(id)
	listPage = id
	local page = id ~= nil
	for _, part in ipairs({ list.count, list.filter, list.scroll }) do part:SetShown(not page) end
	Ways(page)
	for _, part in ipairs({ list.back, list.pageScroll, list.go }) do part:SetShown(page) end
	-- Without a route there's no "Take me there" button, so the page is one button row taller.
	local routed = not Plain()
	list.go:SetShown(page and routed)
	list.pageScroll:SetPoint("BOTTOMRIGHT", list.waysBody, "BOTTOMRIGHT", -LIST.pad,
		LIST.pad + (routed and 2 or 1) * PAGE.foot + (routed and 2 or 1) * LIST.between)
	local yours = page and L.entries[id] ~= nil
	for _, part in ipairs({ list.track, list.share, list.abandon }) do part:SetShown(yours) end
	list.none:SetShown(false)
	if page then
		list.pageScroll:SetVerticalScroll(0)
		PageFill()
	else
		for i = 1, #pageGoals do pageGoals[i]:Hide() end
		ListFill()
	end
	Told()
end

-- Clears the kept stop of a quest that isn't in your log.
local function AheadGo()
	if listAhead and ns.FoundShown and ns.FoundShown() == listAhead and ns.LetGo then ns.LetGo() end
	listAhead = nil
end

-- When the window or the map closes: clears the kept quest and goes back to the list.
local function LetGo()
	if Holding() then Keep(nil) end
	AheadGo()
	if list and listPage then ListView(nil) end
	Told()
end

-- Opens a quest's page and shows the quest on the map. Parameters as in T:QuestPage.
function ListOpen(id, objective, stop)
	if not list then return end
	if L.entries[id] then
		AheadGo()
		Keep(id, objective, nil, true)
		Focus(id, objective)
	elseif stop and D.Quest(id) then
		if Holding() then Keep(nil) end
		listAhead = stop
		if ns.KeepQuest then ns.KeepQuest(stop) end
		local maps = Shy.addons.Maps
		if maps and stop.map and stop.x and maps.Frame then
			maps:Frame(stop.map, { { x = stop.x / 10000, y = stop.y / 10000 } })
		elseif maps and stop.map and maps.Open then
			maps:Open(stop.map)
		end
	else
		return
	end
	ListView(id)
end

local function ListMake()
	if list then return list end
	local top = UI.HEAD.window.line + UI.HEAD.window.lip + 6
	-- No global name, so Escape doesn't close this window by itself, which would turn its setting off. Escape closes the
	-- map, and this window with it.
	list = UI.Window({
		id = "shyquest.quests",
		title = "Quests",
		width = LIST.wide, height = LIST.tall,
		point = { "CENTER", "CENTER", 360, 0 },
		-- Shy.HUD hides the window whenever this returns false, so it must be true for as long as the window is open.
		shown = function()
			local maps = Shy.addons.Maps
			return list ~= nil and list.made == true and not T.asleep and T.db.mapQuests == true and maps ~= nil and maps.WindowShown ~= nil and maps:WindowShown() == true
		end,
		grip = { flow = true, min = LIST.least },
		strata = "HIGH",
		portrait = false,
		fold = true,
		head = { size = "window", icon = T.mark, title = "Quests" },
		dock = { to = "shymaps.window", side = "RIGHT", label = "Beside the map", tall = true },   -- tall: as tall as the map
		-- The close button. Docked, it closes the map too and leaves the setting on. Undocked, it turns the setting off.
		close = function()
			local maps = Shy.addons.Maps
			if Shy.HUD.Docked(list) and maps and maps.CloseWindow then
				maps:CloseWindow()
			else
				T.db.mapQuests = false
			end
			LetGo()
			ListHide()
		end,
	})
	Shy:On("SHY_QUEST_CHAIN", Safe(function()
		if list and list:IsShown() and not listPage then ListFill() end
	end))
	local body = UI.Body(list)
	-- The same Zone/Guide setting as in the quest window.
	list.mode = UI.Segmented(body, { "Zone", "Guide" },
		function() return ns.Following() and 2 or 1 end,
		function(index)
			if index == 2 and ns.Run and ns.Run.Doing() then ns.Run.Stop(true) end
			T:SetQuestStyle(index == 2 and "guide" or "zone")
			ListFill()
		end,
		{ width = LIST.switch, height = LIST.control, pages = true })
	list.mode:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -top)
	-- Quests in your log, and the most it holds.
	list.count = UI.Text(body, "", LIST.small, false, C.dim)
	list.count:SetPoint("RIGHT", body, "TOPRIGHT", -LIST.pad, -(top + LIST.control / 2))
	list.waysBody, list.waysTop = body, top   -- for Ways()
	list.filter = UI.Input(body, nil, function() return listFilter or "" end, function(text)
		text = text:gsub("^%s+", ""):gsub("%s+$", "")
		listFilter = text ~= "" and text:lower() or nil
		ListFill()
	end, { width = LIST.wide - 2 * LIST.pad, live = true, placeholder = function() return "Filter quests" end })
	list.filter:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -(top + LIST.control + LIST.between))
	list.filter:SetPoint("RIGHT", body, "RIGHT", -LIST.pad, 0)
	local below = top + 2 * LIST.control + 2 * LIST.between
	list.scroll = UI.ScrollArea(body, LIST.wide - 2 * LIST.pad, LIST.tall, { smooth = true })
	list.scroll:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -below)
	list.none = UI.Text(list.scroll.content, "No quest matches that.", LIST.small, false, C.dim)   -- placed by ListFill
	list.none:Hide()
	-- The parts of a quest's page. ListView shows these or the list's.
	list.back = UI.Button(body, "Back", 72, Safe(function()
		if Holding() and kept.id == listPage then Keep(nil) end
		AheadGo()
		ListView(nil)
	end))
	list.back:SetHeight(LIST.control)
	list.back:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -top)
	local footTall = 2 * PAGE.foot + LIST.between
	list.pageScroll = UI.ScrollArea(body, LIST.wide - 2 * LIST.pad, LIST.tall, { smooth = true })
	list.pageScroll:SetPoint("TOPLEFT", body, "TOPLEFT", LIST.pad, -(top + LIST.control + 2 * LIST.between))
	list.pageScroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -LIST.pad, LIST.pad + footTall + LIST.between)
	list.pageScroll:HookScript("OnSizeChanged", Safe(function() if listPage then PageFill() end end))
	list.pageTexts = pageTexts   -- these two are only read from outside this file
	list.pageGoals = pageGoals
	list.go = UI.Button(body, ns.SAY.take, 100, Safe(function()
		if listPage then Head(listPage) end
	end))
	list.go:SetHeight(PAGE.foot)
	list.go:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", LIST.pad, LIST.pad + PAGE.foot + LIST.between)
	list.go:SetPoint("RIGHT", body, "RIGHT", -LIST.pad, 0)
	local function Third(label, click)
		local button = UI.Button(body, label, 80, Safe(click))
		button:SetHeight(PAGE.foot)
		return button
	end
	list.track = Third(ns.SAY.onscreen, function()
		local id = listPage
		if not id then return end
		if C_QuestLog.GetQuestWatchType(id) ~= nil then C_QuestLog.RemoveQuestWatch(id) else C_QuestLog.AddQuestWatch(id) end
		PageFill()
	end)
	list.share = Third("Share", function()
		if listPage and not InCombatLockdown() then QuestUtil.ShareQuest(listPage) end
	end)
	list.abandon = Third("Abandon", function()
		if listPage then L.AskAbandon(list.abandon, listPage) end
	end)
	list.abandon:SetTone(C.bad)
	-- Three equal buttons side by side, as wide together as list.go above them.
	local function Lay()
		local each = (UI.BodySize(list) - 2 * LIST.pad - 2 * LIST.between) / 3
		for i, button in ipairs({ list.track, list.share, list.abandon }) do
			button:SetWidth(math.max(40, each))
			button:SetLabel(button.text:GetText())
			button:ClearAllPoints()
			button:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", LIST.pad + (i - 1) * (each + LIST.between), LIST.pad)
		end
	end
	list:HookScript("OnSizeChanged", Safe(Lay))
	Shy:On("SHY_BODY", Safe(function(f) if f == list then Lay() end end))
	Lay()
	for _, part in ipairs({ list.back, list.pageScroll, list.go, list.track, list.share, list.abandon }) do part:Hide() end
	list.scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -LIST.pad, LIST.pad)
	list.scroll:HookScript("OnSizeChanged", Safe(function() ListFill() end))
	list:HookScript("OnShow", Safe(function()
		ListFill()
		Shy:Fire("SHY_QUEST_LIST", true)
	end))
	list:HookScript("OnHide", function()
		Shy:Fire("SHY_QUEST_LIST", false)
		Told()
	end)
	list.made = true   -- `shown` returns false until every part exists
	return list
end

-- Whether ShyMaps' window is open.
local function MapUp()
	local maps = Shy.addons.Maps
	return maps ~= nil and maps.WindowShown ~= nil and maps:WindowShown() == true
end

function ListHide()
	if list and list:IsShown() then list:Hide() end
end

function T:QuestList(on)
	if on == nil then on = not (list and list:IsShown()) end
	T.db.mapQuests = on and true or false
	if on and MapUp() then
		ListMake()
		list:Show()
		list:Raise()
	else
		ListHide()
	end
	return list ~= nil and list:IsShown()
end

function T:QuestPage(id, objective, stop)
	if not (L.entries[id] or (stop and D.Quest(id))) then return false end
	local maps = Shy.addons.Maps
	if not MapUp() and not (maps and maps.ShowMap and maps:ShowMap(nil) and MapUp()) then return false end
	T.db.mapQuests = true
	ListMake()
	list:Show()
	list:Raise()
	ListOpen(id, objective, stop)
	return true
end

-- The window, or nil if it was never opened.
function Rows.List() return list end

function T:QuestListShown()
	return list ~= nil and list:IsShown()
end

function T:QuestListRoom()
	if not T.db.mapQuests then return 0 end
	return LIST.wide + LIST.seam
end

function T:QuestListFollow(open)
	if open and T.db.mapQuests then
		ListMake()
		list:Show()
	else
		LetGo()
		ListHide()
	end
end

-- Updates the track buttons when a quest is tracked or untracked somewhere else.
local watching = CreateFrame("Frame")
watching:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
watching:SetScript("OnEvent", Safe(function()
	if list and list:IsShown() and not listPage and Plain() then ListFill() end
end))

ns.OnRoute(Safe(function(rebuilt)
	if not rebuilt then return end
	if listPage and not L.entries[listPage] and list then
		local nextStop = listAhead and RouteStop(listPage) or nil
		if not nextStop then
			AheadGo()
			ListView(nil)
		elseif nextStop ~= listAhead then
			listAhead = nextStop
			if ns.KeepQuest then ns.KeepQuest(nextStop) end
		end
	elseif listAhead then
		AheadGo()
	end
	if listPage then PageFill() else ListFill() end
end), true)
