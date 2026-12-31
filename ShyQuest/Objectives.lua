-- The Simple tracker: the quests you track, listed by zone. It's used while look.on is set and the quest window is
-- off. Blizzard's tracker is hidden then (Tracker.lua), except for a scenario or a tracked recipe, which this one
-- doesn't show.
--
-- "Popup" is a quest Blizzard's tracker would offer or complete in a box you click.
-- "Dress" is a look's sizes, fonts and art for the tracker (UI.Dressed). Without one, the Write* functions draw
-- the rows with the sizes in S. With one, the Dress* functions do.
--
-- Quest item buttons are secure and can't move in combat. They sit in a separate frame and are placed over their
-- rows out of combat. While any are shown in combat, text and counts still update, but rows aren't added or moved.
--
-- Position: ns.QuestHome, or ShyDock's column, which also sets the width and the free height (box.room).

local ADDON, ns = ...
local T = ns.T
local L, Tips = ns.Log, ns.Tips
local UI = Shy.UI
local C = UI.colors

local O = {}
ns.OurTracker = O

local S = {
	width = 270, pad = 10,
	rail = 19, mark = 20, gutter = 36,      -- x of the marks' center, their size, x where text starts
	strip = UI.HEAD.piece.line - 2,         -- title strip height
	top = UI.HEAD.piece.line + 5,           -- y of the first row
	foot = 7,                               -- space under the last row
	zone = 20, title = 17, line = 14,       -- heights: a zone, a quest's name, an objective
	-- For text that wraps: the height each extra line adds, and the offset that keeps the first line where a
	-- single line would be.
	wrap = { title = 14, line = 13, titleTop = 2, lineTop = 1 },
	gap = 4, zoneGap = 3,                   -- space between two quests, and above every zone but the first
	letter = 12, bar = 30, barTall = 3, check = 10, caret = 10,
	tile = 22, seam = 4,                    -- item button size; gap kept from the frames in UNDER
	over = 20,                              -- frame levels between the tracker and its item buttons
	least = 120,                            -- shortest height the list is laid out for
	size = { least = 200, most = 520, short = 80 },   -- limits when resizing: least and most width, least height
	tick = 1,                               -- seconds between updates while a timed quest is shown
}
-- Frames below the tracker that it doesn't grow over. `bars` are Shy.Bars ids, the rest global frame names.
local UNDER = { bars = { "bar1", "bar2", "bar3" }, "MainStatusTrackingBarContainer",
	"SecondaryStatusTrackingBarContainer", "ChatFrame1", "DamageMeter", "MicroMenuContainer", "BagsBar" }
local OTHER = "Other"

local box, list, holder
local rows, tiles = {}, {}
local given, room                 -- width and free height from ShyDock, while the tracker is in its column
local laid                        -- Shape() of the last layout
local pending = false             -- a layout is waiting for combat to end
local timed = false               -- a timed quest is shown

function O.Wanted()
	if T.asleep or not T.db.look.on or T.db.card.shown then return false end
	return not (ns.Yield ~= nil and ns.Yield.To("tracker"))
end

-- Resizing is done by Shy.HUD.Grip (in Build). It saves the size and calls `flow` while you drag.
local flown                       -- { w, h } last passed to `flow`
local sizing = false              -- the tracker is being resized
local least = { S.size.least, S.size.short }   -- the grip's least width and height; Lay lowers the height for a short list

-- The saved place and size. w and h are nil until you resize it.
local function Kept()
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and box and hud[box.id]
end

-- Nil when the look has no dress for a tracker.
local function Dress() return UI.Dressed("tracker") end

local function Width()
	if sizing and flown then return flown.w end
	if given then return given end
	local kept = Kept()
	local D = Dress()
	return kept and kept.w or (D and D.width) or S.width
end

-- The height you set, or nil to fit the quests.
local function Tall()
	if sizing then return flown and flown.h end
	local kept = Kept()
	return kept and kept.h or nil
end

-- Left, bottom, right and top in UIParent units, or nil if the frame has no readable position.
local function Rect(frame)
	if not (frame and frame.IsVisible) then return nil end
	local l, b, r, t = UI.ScreenRect(frame)
	if not l then return nil end
	return l, b, r, t
end

-- The tallest the tracker can be where it is, in the tracker's scale.
local function Room()
	local tall = Tall()
	if tall then return tall end
	local scale = box:GetScale()
	if room then return math.max(S.least, room / scale) end
	local l, _, r, t = Rect(box)
	if not l then return UIParent:GetHeight() * 0.5 / scale end
	local floor = 0
	local function Under(frame)
		local fl, _, fr, ft = Rect(frame)
		if fl and fl < r and fr > l and ft < t then floor = math.max(floor, ft + S.seam) end
	end
	for _, id in ipairs(UNDER.bars) do
		local bar = Shy.Bars.Get(id)
		Under(bar and bar.frame)
	end
	for _, name in ipairs(UNDER) do Under(rawget(_G, name)) end
	return math.max(S.least, (t - floor) / scale)
end

-- The quests

-- Removes the count: "3/15 Defias Trapper slain" and "Defias Trapper slain: 3/15" become "Defias Trapper slain".
local function Bare(text)
	text = text:gsub("^%s*%d+%s*/%s*%d+%s+", "")
	return (text:gsub(":%s*%d+%s*/%s*%d+%s*$", ""))
end

-- The quest's usable item, or nil. `whenDone`: the item can still be used once the quest is complete.
local function Item(id, complete)
	local index = C_QuestLog.GetLogIndexForQuestID(id)
	if not index or index <= 0 then return nil end
	local link, icon, charges, whenDone = GetQuestLogSpecialItemInfo(index)
	if not link or (complete and not whenDone) then return nil end
	return { link = link, icon = icon, charges = charges, index = index, item = tonumber(link:match("item:(%d+)")) }
end

local function Clock(seconds)
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 3600 then return ("%d:%02d:%02d"):format(seconds / 3600, seconds / 60 % 60, seconds % 60) end
	return ("%d:%02d"):format(seconds / 60, seconds % 60)
end

-- What a quest's row shows. `kind` is the type of its next objective (ns.QuestKind). A line's `kind` is set only
-- when the line isn't an objective: failed, ready, clock or hint.
local function Quest(entry)
	local id = entry.id
	local q = { id = id, title = entry.title, level = entry.level, done = entry.complete, failed = entry.failed, lines = {} }
	if q.failed then
		q.lines[1] = { text = "Failed", color = C.bad, kind = "failed" }
	elseif ns.Folded(id) then
		-- You hid its objectives from its menu.
	elseif q.done then
		local who = ns.QuestTaker and ns.QuestTaker(id)
		q.lines[1] = { text = who and ("Turn in to " .. who) or "Ready to turn in", color = C.good, check = true,
			kind = "ready" }
	else
		q.kind = ns.QuestKind(id)
		local letters = ns.Objectives(id)
		for index, goal in ipairs(L.Goals(id)) do
			if goal.text and goal.text ~= "" then
				local counted = (goal.need or 0) > 1
				q.lines[#q.lines + 1] = { text = counted and Bare(goal.text) or goal.text, done = goal.finished,
					have = counted and goal.have or nil, need = counted and goal.need or nil,
					letter = letters and letters[index] or nil }
			end
		end
	end
	local left = L.Clock(id)
	if left and not q.done then
		q.clock = true
		table.insert(q.lines, 1, { text = "Time left", right = Clock(left), color = C.alert, kind = "clock" })
	end
	q.item = Item(id, q.done)
	return q
end

-- Your tracked quests grouped by zone: the zone you're in first, the rest in quest log order. `low` and `high` are
-- the group's quest levels.
local function Model()
	local groups, byName = {}, {}
	local here = GetZoneText()
	for index = 1, C_QuestLog.GetNumQuestWatches() do
		local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		local entry = id and L.entries[id]
		if entry then
			local name = entry.header and entry.header ~= "" and entry.header or OTHER
			local group = byName[name]
			if not group then
				group = { name = name, here = name == here, quests = {},
					open = ns.ZoneOpen == nil or ns.ZoneOpen(name, here) }
				byName[name] = group
				groups[#groups + 1] = group
			end
			group.quests[#group.quests + 1] = Quest(entry)
			local level = entry.level
			if level and level > 0 then
				group.low = math.min(group.low or level, level)
				group.high = math.max(group.high or level, level)
			end
		end
	end
	local order = {}
	for i, entry in ipairs(L.order) do
		local name = entry.header or OTHER
		if not order[name] then order[name] = i end
	end
	table.sort(groups, function(a, b)
		if a.here ~= b.here then return a.here end
		return (order[a.name] or math.huge) < (order[b.name] or math.huge)
	end)
	return groups
end

-- A string that changes when rows are added, removed or reordered.
local function Shape(groups, popups)
	local parts = { #popups, tostring(ns.char and ns.char.objectivesShut) }
	for _, group in ipairs(groups) do
		parts[#parts + 1] = group.name .. (group.open and "+" or "-")
		if group.open then
			for _, q in ipairs(group.quests) do
				parts[#parts + 1] = q.id .. ":" .. #q.lines .. (q.item and "i" or "")
			end
		end
	end
	return table.concat(parts, ",")
end

-- Rows

-- Hover. With a dress, the zone's fold button lights up or the quest's text changes color.
local function Light(row, on)
	if not row.dress then
		row.light:SetShown(on)
		return
	end
	if row.zone then
		if row.shyDressKey then row.shyDressKey:Light(on) end
		return
	end
	local title = row.title
	if title.rest then UI.Ink(title, on and title.lit or title.rest) end
	for _, line in ipairs(row.lines) do
		if line:IsShown() and line.rest then UI.Ink(line, on and line.lit or line.rest) end
	end
end

-- Removes the last dress from a reused row. D: the new dress, or nil.
local function Remake(row, D)
	if row.dress == D then return end
	row.dress = D
	row.light:Hide()
	if D then return end
	row.title.rest = nil
	UI.DressWords(row.title, nil)
	UI.DressWords(row.sub, nil)
	UI.Ink(row.sub, C.dim)
	row.mark:ClearAllPoints()
	row.mark:SetPoint("CENTER", row, "TOPLEFT", S.rail, -S.title / 2)
	for _, line in ipairs(row.lines) do
		line.rest = nil
		UI.DressWords(line, nil)
	end
end

local function RowEnter(row)
	Light(row, true)
	if row.id and T.db.tips and L.entries[row.id] then
		local lines = Tips.Lines()
		Tips.Quest(lines, row.id, true)
		Tips.Open(row, lines, { side = "LEFT" })
	end
end

local function RowLeave(row)
	Light(row, false)
	Tips.Close(row)
end

local function RowClick(row, button)
	if button ~= "LeftButton" or Shy.HUD.WasDragged(box) then return end
	if row.popup then
		ns.OpenQuestPopup(row.id, row.offer)
		return
	end
	if row.zone then
		if ns.SetZoneOpen then ns.SetZoneOpen(row.zone, not row.open) end
		return
	end
	if not row.id then return end
	if IsModifiedClick("CHATLINK") and ChatFrameUtil.TryInsertQuestLinkForQuestID(row.id) then return end
	if ns.ShowQuest then ns.ShowQuest(row.id) else ns.OpenQuest(row.id) end
end

local function RowMenu(root, row)
	if not (row.id and L.entries[row.id]) then return end
	local title = L.entries[row.id].title
	local stop = ns.QuestStop(row.id)
	ns.QuestHead(root, row.id, title, stop)
	ns.QuestActions(root, row.id, title, stop)
end

local function Line(row, i)
	local line = row.lines[i]
	if line then return line end
	line = UI.Text(row, "", UI.TYPE.note, false, C.text)
	line:SetWordWrap(false)
	line.right = UI.Text(row, "", UI.TYPE.small, false, C.text)
	line.right:SetJustifyH("RIGHT")
	line.track = row:CreateTexture(nil, "ARTWORK")
	UI.BoxFit(line.track, S.bar, S.barTall)
	UI.Paint(line.track, C.rowEdge, 1)
	line.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.BoxFit(line.fill, 1, S.barTall)
	UI.Paint(line.fill, Shy.Theme.Accent)
	line.check = row:CreateTexture(nil, "ARTWORK")
	line.letter = ns.CreateLetter(row, S.letter)
	row.lines[i] = line
	return line
end

local function NewRow()
	local row = CreateFrame("Button", nil, list)
	row:RegisterForClicks("LeftButtonUp")
	row.light = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.light:SetAllPoints()
	UI.Paint(row.light, C.hot, UI.HOVER.row)
	row.light:Hide()
	row.mark = ns.CreateMark(row, S.mark)
	row.mark:SetFlat(true)   -- no plate behind the picture
	row.mark:SetPoint("CENTER", row, "TOPLEFT", S.rail, -S.title / 2)
	row.caret = row:CreateTexture(nil, "ARTWORK")
	row.caret:SetSize(S.caret, S.caret)
	UI.Mipped(row.caret, Shy.Skin.GLYPH.caret)
	row.caret:SetPoint("CENTER", row, "TOPLEFT", S.rail, -S.zone / 2)
	row.title = UI.Text(row, "", UI.TYPE.body, true, C.text)
	row.title:SetWordWrap(false)
	row.sub = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.sub:SetJustifyH("RIGHT")
	row.lines = {}
	row:SetScript("OnEnter", RowEnter)
	row:SetScript("OnLeave", RowLeave)
	row:SetScript("OnClick", RowClick)
	-- shyDressKey is a dressed zone's fold button (UI.DressKey). The whole row presses it.
	row:SetScript("OnMouseDown", function() if row.shyDressKey then row.shyDressKey:Press(true) end end)
	row:SetScript("OnMouseUp", function() if row.shyDressKey then row.shyDressKey:Press(false) end end)
	ns.HudMenu(box, row, function(root) RowMenu(root, row) end, row)
	return row
end

local function Row(n)
	rows[n] = rows[n] or NewRow()
	return rows[n]
end

local function Blank(row)
	row.id, row.zone, row.popup, row.item = nil, nil, nil, nil
	row:Hide()
	if row.band then row.band:Hide() end
	if row.rule then row.rule:Hide() end
	UI.DressKey(row)
	for _, line in ipairs(row.lines) do
		line:Hide()
		if line.dash then line.dash:Hide() end
		line.right:Hide()
		line.track:Hide()
		line.fill:Hide()
		line.check:Hide()
		line.letter:Hide()
	end
end

-- The Write* and Dress* functions fill a row and return its height. Rows are reused, so each sets everything the
-- others change, like word wrap.

local function WriteZone(row, group, width)
	Remake(row, nil)
	row.zone, row.open = group.name, group.open
	row.mark:Hide()
	row.caret:Show()
	row.caret:SetRotation(group.open and 0 or math.pi / 2)
	UI.Tint(row.caret, group.here and C.text or C.dim, 1)
	row.title:SetWordWrap(false)
	row.title:SetMaxLines(1)
	row.title:SetText(group.name)
	UI.Ink(row.title, group.here and C.text or C.dim)
	row.title:ClearAllPoints()
	row.title:SetPoint("LEFT", row, "TOPLEFT", S.gutter, -S.zone / 2)
	local levels = group.low and (group.low == group.high and ns.LevelText(group.low)
		or ns.LevelText(group.low) .. UI.Wrap(C.dim, "-") .. ns.LevelText(group.high)) or ""
	row.sub:SetText(#group.quests .. (levels ~= "" and (UI.Wrap(C.dim, "  ·  ") .. levels) or ""))
	row.sub:ClearAllPoints()
	row.sub:SetPoint("RIGHT", row, "TOPRIGHT", -S.pad, -S.zone / 2)
	row.sub:Show()
	row.title:SetWidth(width - S.gutter - S.pad - row.sub:GetStringWidth() - 8)
	row:SetHeight(S.zone)
	return S.zone
end

-- One line under a quest's name. entry: from Quest(). y: how far below the row's top it goes.
local function WriteLine(row, line, entry, y, width)
	local x = S.gutter
	line.letter:Set(entry.letter, entry.done)
	if entry.letter then
		line.letter:ClearAllPoints()
		line.letter:SetPoint("CENTER", row, "TOPLEFT", x + S.letter / 2, -y - S.line / 2)
		x = x + S.letter + 4
	elseif entry.check then
		ns.CardHeading.Check(line.check)
		line.check:ClearAllPoints()
		line.check:SetPoint("LEFT", row, "TOPLEFT", x, -y - S.line / 2)
		line.check:Show()
		x = x + S.check + 4
	end
	local taken = 0
	local right = entry.right
	if entry.need then
		right = UI.Wrap(entry.done and C.good or C.text, entry.have) .. UI.Wrap(C.dim, "/" .. entry.need)
	end
	if right then
		line.right:SetText(right)
		UI.Ink(line.right, entry.color or C.text)
		line.right:ClearAllPoints()
		line.right:SetPoint("RIGHT", row, "TOPRIGHT", -S.pad, -y - S.line / 2)
		line.right:Show()
		taken = line.right:GetStringWidth() + 6
	end
	if entry.need and not entry.done then
		line.track:ClearAllPoints()
		line.track:SetPoint("RIGHT", line.right, "LEFT", -6, 0)
		line.track:Show()
		local share = math.min(1, (entry.have or 0) / entry.need)
		line.fill:SetShown(share > 0)
		line.fill:ClearAllPoints()
		line.fill:SetPoint("LEFT", line.track, "LEFT")
		UI.BoxFit(line.fill, math.max(1, S.bar * share), S.barTall)
		taken = taken + S.bar + 6
	end
	-- Long text wraps instead of being cut off. The count and bar stay beside its first line.
	line:SetWidth(math.max(20, width - x - S.pad - taken))
	line:SetWordWrap(true)
	line:SetMaxLines(0)
	line:SetText(entry.text)
	UI.Ink(line, entry.color or (entry.done and C.dim or C.text))
	local more = math.max(1, line:GetNumLines()) - 1
	line:ClearAllPoints()
	if more > 0 then
		line:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y - S.wrap.lineTop)
	else
		line:SetPoint("LEFT", row, "TOPLEFT", x, -y - S.line / 2)
	end
	line:Show()
	return S.line + more * S.wrap.line
end

local function WriteQuest(row, q, width)
	Remake(row, nil)
	row.id = q.id
	row.caret:Hide()
	row.mark:Show()
	if q.done then row.mark:Set("turnin") else row.mark:Set("goal", false, nil, q.kind) end
	row.mark:SetAlpha(q.failed and 0.5 or 1)
	local level = ns.LevelText(q.level)
	row.title:SetText(q.title .. (level ~= "" and ("  " .. level) or ""))
	UI.Ink(row.title, q.failed and C.dim or C.text)
	row.title:SetWidth(width - S.gutter - S.pad - (q.item and (S.tile + 4) or 0))
	row.title:SetWordWrap(true)
	row.title:SetMaxLines(0)
	local more = math.max(1, row.title:GetNumLines()) - 1
	row.title:ClearAllPoints()
	if more > 0 then
		row.title:SetPoint("TOPLEFT", row, "TOPLEFT", S.gutter, -S.wrap.titleTop)
	else
		row.title:SetPoint("LEFT", row, "TOPLEFT", S.gutter, -S.title / 2)
	end
	row.sub:Hide()
	row.item = q.item
	local y = S.title + more * S.wrap.title
	for i, entry in ipairs(q.lines) do y = y + WriteLine(row, Line(row, i), entry, y, width) end
	row:SetHeight(y)
	return y
end

-- popup: { id, title, offer }, from ns.QuestPopups. offer: a new quest, otherwise one to complete.
local function WritePopup(row, popup, width)
	Remake(row, nil)
	row.id, row.popup, row.offer = popup.id, true, popup.offer
	row.caret:Hide()
	row.mark:Show()
	row.mark:Set(popup.offer and "pickup" or "turnin")
	row.mark:SetAlpha(1)
	row.title:SetWordWrap(false)
	row.title:SetMaxLines(1)
	row.title:SetText(popup.title)
	UI.Ink(row.title, C.alert)
	row.title:ClearAllPoints()
	row.title:SetPoint("LEFT", row, "TOPLEFT", S.gutter, -S.title / 2)
	row.title:SetWidth(width - S.gutter - S.pad)
	row.sub:Hide()
	local y = S.title + WriteLine(row, Line(row, 1), { text = popup.offer and "Click to see the quest" or "Click to turn it in",
		color = C.dim }, S.title, width)
	row:SetHeight(y)
	return y
end

-- Rows with a dress. D is the table a look passes to UI.PieceDress(look, "tracker", D).

local function DressZone(row, group, width)
	local D = Dress()
	local sec = D.section
	Remake(row, D)
	row.zone, row.open = group.name, group.open
	row.mark:Hide()
	row.caret:Hide()
	local band = row.band
	if sec.art then
		if not band then
			band = row:CreateTexture(nil, "BACKGROUND")
			row.band = band
		end
		UI.DressArt(band, D, sec.art)
		-- The art is sized for a tracker sec.wide across, so scale it to this one's width.
		band:SetSize(sec.artW * width / sec.wide, sec.artH)
		band:ClearAllPoints()
		band:SetPoint("CENTER", row, "CENTER")
		band:Show()
	end
	local key = UI.DressKey(row, D, sec.fold, group.open and "open" or "shut")
	key.up:ClearAllPoints()
	key.up:SetPoint("RIGHT", row, "RIGHT", sec.fold.x, 0)
	local levels = group.low and (group.low == group.high and ns.LevelText(group.low)
		or ns.LevelText(group.low) .. "-" .. ns.LevelText(group.high)) or ""
	UI.DressWords(row.sub, D.words)
	row.sub:SetText(#group.quests .. (levels ~= "" and ("  ·  " .. levels) or ""))
	row.sub:ClearAllPoints()
	row.sub:SetPoint("RIGHT", key.up, "LEFT", -sec.x, 0)
	row.sub:Show()
	local title = row.title
	UI.DressWords(title, sec.words)
	title.rest = nil
	title:SetWordWrap(false)
	title:SetMaxLines(1)
	title:SetText(group.name)
	title:ClearAllPoints()
	title:SetPoint("LEFT", row, "LEFT", sec.x, 0)
	local free = width - 3 * sec.x - sec.fold.w + sec.fold.x - row.sub:GetStringWidth()
	title:SetWidth(free)
	-- A line from the name to the count.
	local rule = row.rule
	if sec.rule then
		if not rule then
			rule = row:CreateTexture(nil, "BACKGROUND")
			rule:SetColorTexture(1, 1, 1, 1)
			row.rule = rule
		end
		local x = math.min(free, title:GetUnboundedStringWidth()) + sec.x
		rule:SetShown(free - x > 0)
		if free - x > 0 then
			if rule.of ~= sec.rule then
				rule.of = sec.rule
				local r, g, b, a = unpack(sec.rule)
				rule:SetGradient("HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0))
			end
			UI.BoxFit(rule, free - x, 1)
			rule:ClearAllPoints()
			rule:SetPoint("LEFT", row, "LEFT", sec.x + x, 0)
		end
	end
	row:SetHeight(sec.tall)
	return sec.tall
end

-- Like WriteLine, but with a dash in front and the count before the text ("3/15 Defias Trapper slain"). The dash is
-- transparent on lines that aren't open objectives, so all text lines up. taken: width kept for the item button.
local function DressLine(row, line, entry, y, width, D, taken)
	local Ln, x = D.line, D.quest.x
	local dash = line.dash
	if not dash then
		dash = UI.Text(row, "", UI.TYPE.note, false, C.text)
		line.dash = dash
	end
	UI.DressWords(dash, Ln.words)
	dash:SetText(_G[Ln.dash] or "- ")
	dash:ClearAllPoints()
	dash:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y + Ln.dashY)
	local kind = entry.kind
	local done = entry.done or kind == "ready" or kind == "hint"
	dash:SetAlpha((done or kind) and 0 or 1)
	dash:Show()
	if done and Ln.tick and kind ~= "hint" then
		local tick = line.check
		ns.CardHeading.Check(tick, D)
		tick:ClearAllPoints()
		tick:SetPoint("CENTER", row, "TOPLEFT", x + Ln.tick, -y - Ln.tall / 2)
		tick:Show()
	end
	local text = entry.text
	if kind == "ready" then
		text = Ln.ready and _G[Ln.ready] or text
	elseif entry.need then
		text = ("%d/%d %s"):format(entry.have or 0, entry.need, text)
	elseif entry.right then
		text = text .. ": " .. entry.right
	end
	local late = kind == "failed" or kind == "clock"
	UI.DressWords(line, Ln.words)
	local ready = kind == "ready" and Ln.readyInk
	line.rest = (late and Ln.failed) or ready or (done and Ln.done) or Ln.words.color
	line.lit = (late and Ln.failedLit) or ready or (done and Ln.done) or Ln.lit
	UI.Ink(line, line.rest)
	line:SetWidth(math.max(20, width - x - dash:GetStringWidth() - taken))
	line:SetWordWrap(true)
	line:SetMaxLines(0)
	line:SetText(text)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", dash, "TOPRIGHT", 0, -Ln.dashY)
	line:Show()
	return math.max(1, line:GetNumLines()) * Ln.tall
end

-- A quest's name with its level after it.
local function Leveled(q)
	local level = ns.LevelText(q.level)
	return q.title .. (level ~= "" and ("  " .. level) or "")
end

-- A quest's name as the game's tracker writes it: "[31] Songblade Search (Dungeon)". A popup has no level.
local function AsGame(q)
	local level = q.level and q.level > 0
		and QuestUtilsOverrides.GetQuestTitlePrefix({ questID = q.id, difficultyLevel = q.level }) or ""
	local tag = QuestUtilsOverrides.GetQuestTagText(q.id)
	return level .. q.title .. (tag and (" " .. tag) or "")
end

-- The quest's difficulty colors, at rest and under the mouse. Nil when the game's option for them is off.
local inks = {}   -- one of the game's colors -> { r, g, b }
local function InkOf(color)
	local ink = inks[color]
	if not ink then
		ink = { color.r, color.g, color.b }
		inks[color] = ink
	end
	return ink
end
local function Hard(id)
	if not C_CVar.GetCVarBool("showQuestDifficultyColor") then return nil end
	local rest, lit = GetDifficultyColor(C_PlayerInfo.GetContentDifficultyQuestForPlayer(id))
	return InkOf(rest), InkOf(lit)
end

local function DressQuest(row, q, width)
	local D = Dress()
	local Q = D.quest
	Remake(row, D)
	row.id = q.id
	row.caret:Hide()
	row.sub:Hide()
	local mark = row.mark
	mark:Show()
	if q.done then mark:Set("turnin") else mark:Set("goal", false, nil, q.kind) end
	mark:SetAlpha(q.failed and 0.5 or 1)
	mark:ClearAllPoints()
	mark:SetPoint("CENTER", row, "TOPLEFT", Q.x + Q.mark.x - Q.mark.size / 2, Q.mark.y - Q.mark.size / 2)
	local taken = q.item and (D.item.size + D.item.gap) or 0
	local title = row.title
	UI.DressWords(title, Q.words)
	title.rest, title.lit = Q.words.color, Q.lit
	if Q.asGame then
		local rest, lit = Hard(q.id)
		if rest then title.rest, title.lit = rest, lit end
	end
	UI.Ink(title, title.rest)
	title:SetWidth(width - Q.x - taken)
	title:SetWordWrap(true)
	title:SetMaxLines(0)
	title:SetText(Q.asGame and AsGame(q) or Leveled(q))
	title:ClearAllPoints()
	title:SetPoint("TOPLEFT", row, "TOPLEFT", Q.x, 0)
	row.item = q.item
	local y = math.max(1, title:GetNumLines()) * Q.tall
	for i, entry in ipairs(q.lines) do
		y = y + D.line.apart
		-- item.under: lines this far down pass under the item button, so they get the whole width.
		local under = D.item.under and y >= D.item.under
		y = y + DressLine(row, Line(row, i), entry, y, width, D, under and 0 or taken)
	end
	row:SetHeight(y)
	return y
end

local function DressPopup(row, popup, width)
	local tall = DressQuest(row, { id = popup.id, title = popup.title, lines = {
		{ text = popup.offer and "Click to see the quest" or "Click to turn it in", kind = "hint" } } }, width)
	row.popup, row.offer = true, popup.offer
	row.mark:Set(popup.offer and "pickup" or "turnin")
	return tall
end

-- Styles an item button for dress D, or back to the standard slot when D is nil.
local function TileWear(tile, D)
	if tile.dress == D then return end
	tile.dress = D
	local icon = tile.icon
	icon:ClearAllPoints()
	if not D then
		tile:SetSize(S.tile, S.tile)
		icon:SetPoint("TOPLEFT", 1, -1)
		icon:SetPoint("BOTTOMRIGHT", -1, 1)
		icon:SetTexCoord(unpack(UI.ICON_TRIM))
		tile.slot:Show()
		if tile.frame then
			tile.frame:Hide()
			tile.lit:Hide()
		end
		return
	end
	local item = D.item
	tile:SetSize(item.size, item.size)
	icon:SetAllPoints()
	icon:SetTexCoord(0, 1, 0, 1)
	tile.slot:Hide()
	if not tile.frame then
		tile.frame = tile:CreateTexture(nil, "OVERLAY")
		tile.frame:SetPoint("CENTER")
		tile.lit = tile:CreateTexture(nil, "HIGHLIGHT")
		tile.lit:SetAllPoints()
		tile.lit:SetBlendMode("ADD")
	end
	UI.DressArt(tile.frame, D, item.frame)
	tile.frame:SetSize(item.frameSize, item.frameSize)
	tile.frame:Show()
	tile.lit:SetTexture(item.light)
	tile.lit:Show()
end

-- The item buttons

local function TileEnter(tile)
	GameTooltip:SetOwner(tile, "ANCHOR_LEFT")
	GameTooltip:SetQuestLogSpecialItem(tile.index)
	GameTooltip:Show()
end

local function NewTile(n)
	local tile = CreateFrame("Button", "ShyQuestObjectiveItem" .. n, holder, "SecureActionButtonTemplate")
	tile:SetSize(S.tile, S.tile)
	tile:RegisterForClicks("AnyUp", "AnyDown")
	tile:SetAttribute("type", "item")
	tile.icon = tile:CreateTexture(nil, "ARTWORK")
	tile.icon:SetPoint("TOPLEFT", 1, -1)
	tile.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	tile.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	tile.count = tile:CreateFontString(nil, "OVERLAY")
	tile.slot = Shy.Slot.New(tile, { icon = tile.icon })
	tile.slot:Count(tile.count)
	tile.cooldown = CreateFrame("Cooldown", nil, tile, "CooldownFrameTemplate")
	tile.cooldown:SetAllPoints(tile.icon)
	tile:SetScript("OnEnter", TileEnter)
	tile:SetScript("OnLeave", GameTooltip_Hide)
	tile:Hide()
	return tile
end

local function Cooldowns()
	for _, tile in ipairs(tiles) do
		if tile:IsShown() and tile.index then
			local start, duration, enable = GetQuestLogSpecialItemCooldown(tile.index)
			if start then CooldownFrame_Set(tile.cooldown, start, duration, enable) end
		end
	end
end

-- Places the item buttons over their rows. In combat it waits until combat ends.
local function Stand()
	if InCombatLockdown() then
		pending = true
		return
	end
	local up = box:IsShown() and not (ns.char and ns.char.objectivesShut)
	holder:SetShown(up)
	holder:SetScale(box:GetEffectiveScale() / UIParent:GetEffectiveScale())
	local n = 0
	local D = Dress()
	for _, row in ipairs(rows) do
		if up and row:IsShown() and row.item and row:GetRight() then
			n = n + 1
			local tile = tiles[n] or NewTile(n)
			tiles[n] = tile
			local item = row.item
			tile.index = item.index
			tile:SetAttribute("item", item.item and ("item:" .. item.item) or item.link)
			TileWear(tile, D)
			tile.icon:SetTexture(item.icon)
			tile.count:SetText(item.charges and item.charges > 1 and item.charges or "")
			tile:ClearAllPoints()
			if D then
				tile:SetPoint("TOPRIGHT", holder, "BOTTOMLEFT", row:GetRight(), row:GetTop())
			else
				tile:SetPoint("TOPRIGHT", holder, "BOTTOMLEFT", row:GetRight() - S.pad + 2, row:GetTop() + 1)
			end
			tile:Show()
		end
	end
	for i = n + 1, #tiles do tiles[i]:Hide() end
	Cooldowns()
end

local function TilesUp()
	for _, tile in ipairs(tiles) do
		if tile:IsShown() then return true end
	end
	return false
end

-- Layout

local function Lay()
	if not box then return end
	local wanted = O.Wanted() and ns.TrackerParked()
	local groups = wanted and Model() or {}
	local popups = wanted and ns.QuestPopups() or {}
	-- ShyXP's bars, docked at the bottom (XP.lua). Nil when they aren't.
	local strip = wanted and ns.XP.Strip(list) or nil
	if not wanted and list.strip then list.strip:Hide() end
	-- With an empty quest log it's hidden until there is a quest. With quests but none tracked the header stays, because
	-- its right-click menu switches back to the quest window. A dress with `quiet` hides it then too, like the game's.
	-- In Edit Mode it always shows, so that it can be placed.
	local D = Dress()
	local nothing = #groups == 0 and #popups == 0 and not strip
	O.any = wanted and not (nothing and (D and D.quiet or #L.order == 0) and not Shy.HUD.IsUnlocked())
	local shape = Shape(groups, popups)
	if InCombatLockdown() and TilesUp() and shape ~= laid then
		pending = true
		return
	end
	laid = shape
	local width = Width()
	box:SetWidth(width)
	list:SetWidth(width)
	local shut = ns.char and ns.char.objectivesShut == true
	O.fold:Set(not shut)
	UI.FoldLine(list, not shut)
	-- Quests in your log, and the most it holds.
	list.count:SetText(("%d of %d"):format(L.held or #L.order, L.most or C_QuestLog.GetMaxNumQuestsCanAccept()))
	if D ~= list.dress then
		list.dress = D
		for _, words in ipairs({ list.count, list.more, list.empty }) do
			UI.DressWords(words, D and D.words or nil)
			if not D then UI.Ink(words, C.dim) end
		end
		O.head:SetHeight(D and D.head.tall - 2 or S.strip)
	end
	local foot, lead = D and D.foot or S.foot, D and D.quest.x or S.gutter
	local n, y = 0, D and D.top or S.top
	local most = Room() - foot - (strip and ns.XP.Height() or 0)
	timed = false
	if not shut then
		local left = 0   -- rows that didn't fit
		-- Adds a row, `gap` below the last one. write: one of the Write* or Dress* functions.
		local function Put(write, thing, gap)
			if y + gap >= most then
				left = left + 1
				return
			end
			n = n + 1
			local row = Row(n)
			Blank(row)
			row:SetWidth(width)
			local tall = write(row, thing, width)
			if y + gap + tall > most and n > 1 then
				Blank(row)
				n = n - 1
				left = left + 1
				return
			end
			y = y + gap
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
			row:Show()
			y = y + tall
		end
		if D then
			for i, popup in ipairs(popups) do Put(DressPopup, popup, i > 1 and D.quest.apart or 0) end
			for g, group in ipairs(groups) do
				Put(DressZone, group, (g > 1 or #popups > 0) and D.section.over or 0)
				if group.open then
					for i, q in ipairs(group.quests) do
						timed = timed or q.clock == true
						Put(DressQuest, q, i > 1 and D.quest.apart or D.section.under)
					end
				end
			end
		else
			for _, popup in ipairs(popups) do Put(WritePopup, popup, 0) end
			for g, group in ipairs(groups) do
				Put(WriteZone, group, (g > 1 or #popups > 0) and S.zoneGap or 0)
				if group.open then
					for i, q in ipairs(group.quests) do
						timed = timed or q.clock == true
						Put(WriteQuest, q, i > 1 and S.gap or 1)
					end
				end
			end
		end
		list.more:SetShown(left > 0)
		if left > 0 then
			list.more:SetText(("%d more"):format(left))
			list.more:ClearAllPoints()
			list.more:SetPoint("TOPLEFT", lead, -y - 1)
			y = y + S.line
		end
	else
		list.more:Hide()
	end
	-- Only an empty quest log gets the "empty" line, which shows in Edit Mode. With quests but none tracked, just the
	-- header shows.
	local empty = wanted and not shut and n == 0 and #L.order == 0
	list.empty:SetShown(empty)
	if empty then
		list.empty:ClearAllPoints()
		list.empty:SetPoint("LEFT", list, "TOPLEFT", lead, -y - S.line / 2)
		y = y + S.line
	end
	for i = n + 1, #rows do Blank(rows[i]) end
	-- Use the height you set, but only while there's something in the list.
	if not shut and n > 0 and Tall() then y = math.max(y, most) end
	if strip then
		strip:SetShown(not shut)
		if not shut then
			strip.rule:SetShown(n > 0)
			strip:ClearAllPoints()
			strip:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
			strip:SetPoint("TOPRIGHT", list, "TOPLEFT", width, -y)
			strip:Refresh()
			y = y + ns.XP.Height() - foot
		end
	end
	-- Nothing under the header: same height as when folded.
	local bare = n == 0 and not empty and not (strip and not shut) and not list.more:IsShown()
	local tall = (shut or bare) and (D and D.head.tall or UI.FOLDED) or (y + foot)
	box:SetHeight(tall)
	O.fold:SetAlone(bare)
	-- Without a size from you or ShyDock, the content's size is the default the grip starts from.
	if not (shut or given or sizing or Tall()) and Shy.HUD.Made then
		least[2] = math.min(S.size.short, tall)
		Shy.HUD.Made(box, D and D.width or S.width, tall)
	end
	Shy.HUD.Folded(box, shut)
	Shy.HUD.Update(box)
	C_Timer.After(0, Stand)
end

local soon = false   -- a refresh is due and hasn't run yet
local function Due()
	if not soon then return end
	soon = false
	Lay()
end
function O.Refresh()
	if soon then return end
	soon = true
	C_Timer.After(0, Due)
end

-- Position

-- box.arranged: ShyDock's layout places the tracker.
local function Rehome()
	if not box or box.arranged then return end
	given, room = nil, nil
	local point = ns.QuestHome(Width() * box:GetScale())
	local was = box.defaultPoint
	if not (was and was[1] == point[1] and was[2] == point[2] and math.abs(was[3] - point[3]) < 0.5 and math.abs(was[4] - point[4]) < 0.5) then
		Shy.HUD.SetHome(box, point)
	end
	O.Refresh()
end

local rehomeDue = false
local function RehomeSoon()
	if rehomeDue then return end
	rehomeDue = true
	C_Timer.After(0.5, function()
		rehomeDue = false
		Rehome()
	end)
end

local function Build()
	box = Shy.HUD.Create({
		id = "shyquest-objectives",
		group = "trackers",
		title = "Objectives",
		width = S.width,
		height = 60,
		point = ns.QuestHome(S.width),
		shown = function() return O.any == true end,
		hang = true,
		-- ShyDock sets the width while the tracker is in its column. own: it has left the column.
		fit = function(_, w, own)
			given = not own and w or nil
			O.Refresh()
		end,
	})
	-- ShyDock calls this with the free height in its column, or nil once the tracker has left it.
	box.room = function(h)
		if room == h then return end
		room = h
		O.Refresh()
	end
	-- Runs a due refresh now. `room` and `fit` only schedule one, so ShyDock calls this before it reads the height.
	box.settle = Due
	-- ShyDock calls this when it stops placing the tracker.
	box.letGo = function()
		box.arranged = nil
		Rehome()
	end
	list = CreateFrame("Frame", nil, box)
	list:SetPoint("TOPLEFT")
	list:SetPoint("BOTTOMLEFT")
	list:SetWidth(S.width)
	UI.Panel(list, { hud = true, title = S.strip, is = "tracker" })
	local bar = CreateFrame("Button", nil, list)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(S.strip)
	bar:SetFrameLevel(list:GetFrameLevel() + 2)
	O.fold = UI.PieceHead(list, { button = bar, title = "Objectives", lay = function(head)
		if list.count then head:Stand(list.count, "RIGHT", "RIGHT") end
	end })
	bar:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" or Shy.HUD.WasDragged(box) then return end
		ns.char.objectivesShut = not ns.char.objectivesShut or nil
		O.Refresh()
	end)
	-- ns.SwapMenu adds the entry that switches to the quest window.
	Shy.HUD.Manage(box, bar, function(root) ns.SwapMenu(root) end)
	O.head = bar
	-- On a gamepad, View moves to the topmost row. The header isn't used because pressing A there folds the list.
	if UI.PadPiece then
		UI.PadPiece(box, { first = function()
			local best
			for _, row in ipairs(rows) do
				if row:IsVisible() and (not best or row:GetTop() > best:GetTop()) then best = row end
			end
			return best
		end })
	end
	list.count = UI.Text(list, "", UI.TYPE.small, false, C.dim)
	O.fold:Stand(list.count, "RIGHT", "RIGHT")
	list.more = UI.Text(list, "", UI.TYPE.small, false, C.dim)
	list.more:Hide()
	list.empty = UI.Text(list, "Your quest log is empty", UI.TYPE.small, false, C.dim)
	list.empty:Hide()
	if Shy.HUD.Grip then
		Shy.HUD.Grip(box, {
			over = list, corners = "foot", min = least, max = { S.size.most },
			flow = function(_, w, h)
				flown = { w = w, h = h }
				Lay()
			end,
			tip = "Drag to make your quests wider or taller.",
		})
		-- While you resize, the size comes from `flown`. After that, from the saved one.
		Shy:On("SHY_HUD_MOVING", function(moving)
			if moving == box and Shy.HUD.Sizing() then sizing = true end
		end)
		Shy:On("SHY_HUD_MOVED", function(moved)
			if moved ~= box or not sizing then return end
			sizing = false
			Lay()
		end)
		-- The saved size may have changed: a reset, another layout, or "Reset size".
		hooksecurefunc(Shy.HUD, "Apply", function(placed)
			if placed == box then O.Refresh() end
		end)
	end
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetAllPoints(UIParent)
	-- Keep the item buttons above the rows when the tracker's frame level changes.
	if Shy.Layers then
		Shy.Layers.Follow(holder, box, S.over)
	else
		holder:SetFrameLevel(box:GetFrameLevel() + S.over)
	end
	box:HookScript("OnShow", function() C_Timer.After(0, Stand) end)
	box:HookScript("OnHide", function() Stand() end)
	-- Updates the time left on timed quests.
	local wait = 0
	box:SetScript("OnUpdate", Shy.Clocked("frame: objectives", function(_, elapsed)
		if not timed then return end
		wait = wait - elapsed
		if wait > 0 then return end
		wait = S.tick
		Lay()
	end))
end

function O.Apply()
	if not O.Wanted() and not box then return end
	if not box then Build() end
	RehomeSoon()
	O.Refresh()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_WATCH_LIST_CHANGED", "QUEST_LOG_UPDATE", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP",
	"BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"CVAR_UPDATE" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, name)
	if not box or (event == "CVAR_UPDATE" and name ~= "showQuestDifficultyColor") then return end
	if event == "BAG_UPDATE_COOLDOWN" then return Cooldowns() end
	if event == "PLAYER_REGEN_ENABLED" then
		if not pending then return end
		pending = false
		laid = nil
		return Lay()
	end
	if event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		return RehomeSoon()
	end
	O.Refresh()
end)

Shy:On("SHY_LOGIN", function()
	ns.OnApply(O.Apply)
	ns.OnRoute(function() if box then O.Refresh() end end, true)
	L.OnProgress(function() if box then O.Refresh() end end)
	Shy:On("SHY_BARS", function(what)
		if box and (what.shown or what.grid or what.list) then RehomeSoon() end
	end)
	for _, event in ipairs({ "SHY_HUD_LAYOUT", "SHY_MINIMAP_PLACED", "SHY_CONSOLE", "SHY_PAD_SCREEN" }) do
		Shy:On(event, function() if box then RehomeSoon() end end)
	end
	Shy:On("SHY_HUD_LAYOUT", function() if box then O.Refresh() end end)   -- an empty list shows only in Edit Mode
	-- The default position is below the bars docked under the minimap, so it changes with them.
	Shy:On("SHY_HUD_STACK", function(host)
		if box and host and MinimapCluster and host == Shy.HUD.Adopted(MinimapCluster) then RehomeSoon() end
	end)
	for _, event in ipairs({ "SHY_XP_DOCKED", "SHY_XP_SWITCH", "SHY_XP_MODE" }) do
		Shy:On(event, function() if box then O.Refresh() end end)
	end
	for _, event in ipairs({ "SHY_THEME", "SHY_FONT" }) do
		Shy:On(event, function()
			laid = nil
			if box then O.Refresh() end
		end)
	end
	O.Apply()
end)
