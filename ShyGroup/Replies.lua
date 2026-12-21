-- The Replies tab. Left: conversations, unread first. Right: the one picked. Its head says who they are and the
-- seat they'll take; under it the whispers; then the deck: everything one click can do about them, a row each,
-- no boxes. Its left column brings them in (invite, ask), its right lets them go (move on, clear). A bold row does
-- it without a word; a line under it says that first. Then a line of your own.

local ADDON, ns = ...
local T, D, W = ns.T, ns.Data, ns.W
local UI = Shy.UI
local C = UI.colors
local Run, People = ns.Run, ns.People
local Rp = {}
ns.Replies = Rp

local PAD, LIST_W = 16, 250
local PANE_X = PAD + LIST_W + 16
-- The conversation's room now (it flows with the window: page:Fit).
local room = { w = ns.Window.WIDTH - PANE_X - PAD, h = ns.Window.HEIGHT - ns.Window.HEADER - ns.Window.FOOT }
local BUBBLE_MAX = 330
-- Bubble fills (yours in the accent) and the darker thread background.
local MINE, THEIRS = W.Alpha(C.fill, 0.92), C.bgHot
local WELL = { 0, 0, 0, 0.28 }
-- The conversation's head: their class (ICON) at its left, the name line's middle NAME from the pane's top and the
-- status line's STATUS, both from X; the whispers start H down. SEAT: a seat's square button; GAP: between two;
-- ROLE: its role icon; GEAR: the menu button's glyph; REST: a seat they won't take, this faint.
local HEAD = { ICON = 34, TOP = -12, X = 44, NAME = -20, STATUS = -42, H = 62, SEAT = 24, GAP = 4, ROLE = 16, GEAR = 14, REST = 0.55 }
-- The deck. GAP: between its columns; ROW: a row of one line; PAD: over and under a row's words; GLYPH: a group
-- head's mark, its middle MARK in; TEXT: where the words start; GROUP: between two groups; TOP: under the whispers;
-- FOOT: its foot, up from the pane's (over the box you type in); SURE: seconds a row asks "Sure?"; OFF: a row out
-- of use, this faint; LEADING: between the lines of a line that wraps.
local DECK = { GAP = 17, ROW = 20, PAD = 4, GLYPH = 12, MARK = 11, TEXT = 24, GROUP = 10, TOP = 10, FOOT = 44, SURE = 4, OFF = 0.4,
	LEADING = 2 }

local selected

function Rp.Select(name)
	selected = name
end

-- A warlock in the group, other than this person: a summon is on offer.
local function Warlock(p)
	for _, m in ipairs(Run.Members()) do
		if m.class == "WARLOCK" and m.name ~= p.name then return true end
	end
	return false
end

-- Where to meet: a dungeon's entrance, a zone, a raid; nothing for a run of your own.
local function Place()
	local d = Run.Dungeon()
	if not d then return nil end
	if d.kind == "zone" then return "in " .. d.name end
	if d.kind == "raid" then return "at " .. d.name end
	return "at the " .. d.name .. " entrance"
end

-- The replies to offer this person, from what the run knows: a seat for the
-- role they named, else a role question when a seat fits them; where to meet,
-- with a summon only when a warlock is along; a kind no for someone too low;
-- then the lines of your own. A line's wordings all say the same thing (Run.Worded). first: the one the run
-- suggests.
local function RepliesFor(p)
	local out = {}
	local run = Run.Get()
	local inGroup = p.status == "joined" or p.status == "invited"
	local function Add(reply, ...)
		reply.text = Run.Worded({ ... })
		out[#out + 1] = reply
	end
	if run then
		local can = Run.RolesFor(p)
		local said
		for _, r in ipairs(can) do
			if r == p.said then said = r end
		end
		if said and not inGroup then
			local role = Run.BARE[said]
			Add({ act = "invite", role = said, first = true }, "Great, come " .. role .. " for us, inviting you now.",
				"Perfect, we need you to " .. role .. ". Inviting you now.", "Nice, you can " .. role .. " for us. Invite's on its way.")
		elseif #can == 1 and not inGroup then
			local role = Run.BARE[can[1]]
			Add({ act = "send", first = true }, "Could you " .. role .. " for us?", "Can you " .. role .. "?", "Would you " .. role .. " for us?")
		elseif #can > 1 and not inGroup then
			local words = {}
			for i, r in ipairs(can) do words[i] = Run.BARE[r] end
			local roles = Run.Or(words)
			Add({ act = "send", first = true }, "Would you rather " .. roles .. "?", "Do you want to " .. roles .. "?",
				"What would you like to play, " .. roles .. "?")
		end
		local place = Place()
		if place and Warlock(p) then
			Add({ act = "send" }, "We've got a warlock, we can summon you " .. place .. ".", "Our warlock can summon you " .. place .. ".",
				"No need to run, we'll summon you " .. place .. ".")
		elseif place then
			Add({ act = "send" }, "Meet us " .. place .. ".", "We're meeting " .. place .. ".", "Come find us " .. place .. ".")
		end
		if p.level and p.level < run.min and not inGroup then
			Add({ act = "pass" }, "You're a bit low for {dungeon}, sorry. Another time!", "You're a little low for {dungeon} yet, sorry. Next time!",
				"{dungeon} is a bit high for you still, sorry. Maybe next time!")
		end
	end
	for _, reply in ipairs(People.Replies()) do
		if reply.text ~= "" and not (inGroup and reply.act == "invite") then out[#out + 1] = reply end
	end
	return out
end

-- A person's row: their class at its left, then two lines (W.Line) from X, their middles TOP from its top and FOOT up
-- from its foot, clear of the unread dot (DOT in from the right).
local ROW = { H = 52, ICON = 28, ICON_X = 10, X = 46, TOP = -14, FOOT = 14, DOT = 14 }

local UpdateRow
local function Again(row) UpdateRow(row, row.item) end

function UpdateRow(row, p)
	local r, g, b = W.ClassColor(p.class)
	row.class:Set(p.class)
	row.name:SetText(p.name)
	row.name:SetTextColor(r, g, b)
	row.ago:SetText(ns.Ago(p.t))
	row.ago:Show()
	W.Clock(row, ns.AgoWait(p.t), Again)
	row.dot:SetShown(p.unread > 0)
	local text, color = People.StatusText(p)
	row.chip:Set(text, color or C.dim)
	local last = p.thread[#p.thread]
	row.snippet.words = last and ((last.out and "You: " or "") .. last.text) or nil
	local room = row:GetWidth() - ROW.X - ROW.DOT
	row.top:Lay(room, row.topFacts, nil, true)
	row.foot:Lay(room, row.footFacts, row.snippet)
	row:SetSelected(p.name == selected)
end

function Rp.Create(page)
	-- People
	local list = W.List(page, LIST_W, room.h - 20, ROW.H, function(content)
		local row = W.Row(content)
		row.padA, row.padMore = "Open", true
		row.class = W.ClassIcon(row, ROW.ICON)
		row.class:SetPoint("LEFT", ROW.ICON_X, 0)
		row.dot = row:CreateTexture(nil, "OVERLAY")
		row.dot:SetSize(6, 6)
		row.dot:SetPoint("TOPRIGHT", -6, -6)
		UI.Paint(row.dot, C.alert)
		-- The name and how long ago; under them their standing, then the last line said in what is left.
		row.name = W.Name(row, 13)
		row.ago = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		row.top = W.Line(row, "TOPLEFT", ROW.X, ROW.TOP)
		row.topFacts = { row.name, row.ago }
		row.chip = W.Chip(row)
		row.snippet = W.ChatText(row, C.dim, true)
		row.snippet:SetWordWrap(false)
		row.foot = W.Line(row, "BOTTOMLEFT", ROW.X, ROW.FOOT)
		row.footFacts = { row.chip }
		row:SetScript("OnClick", function(self, button)
			if button == "RightButton" then
				W.PersonMenu(self, self.item.name, self.item)
			else
				selected = self.item.name
				ns.Changed()
				if UI.PadOn() and Rp.FirstReply then
					local to = Rp.FirstReply()
					if to then ns.Window.Step(to, self) end
				end
			end
		end)
		row:HookScript("OnEnter", function(self)
			local p = self.item
			local who = W.LevelClass(p.level, p.class)
			UI.Tip(self, p.name, nil, { color = { W.ClassColor(p.class) }, note = who ~= "" and who or nil,
				hints = { { "left", "Open" }, { "right", "Whisper, invite, ignore, clear" } } })
		end)
		row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		return row
	end, UpdateRow)
	list:SetPoint("TOPLEFT", PAD, -12)

	local none = UI.Text(page, "No conversations yet.\nPeople you ask, and anyone who whispers you\nduring a run, show up here.", UI.TYPE.label, false, C.dim)
	none:SetJustifyH("CENTER")
	none:SetSpacing(4)
	none:SetPoint("CENTER", 0, 20)

	-- The conversation
	local pane = CreateFrame("Frame", nil, page)
	pane:SetPoint("TOPLEFT", PANE_X, 0)
	pane:SetPoint("BOTTOMRIGHT", -PAD, 0)

	-- Their class; beside it the name with their level and class, and under that their status and what they posted.
	local class = W.ClassIcon(pane, HEAD.ICON)
	class:SetPoint("TOPLEFT", 0, HEAD.TOP)
	local name = W.Name(pane, 17)
	local info = UI.Text(pane, "", UI.TYPE.body, false, C.dim)
	info:SetWordWrap(false)
	local head = W.Line(pane, "TOPLEFT", HEAD.X, HEAD.NAME)
	local headFacts = { name, info }
	local chip = W.Chip(pane)

	-- At the head's right: everything else about them (whisper, ask again, ignore), as their right-click has it.
	local more = UI.GlyphButton(pane, Shy.Skin.GLYPH.gear, HEAD.SEAT, function(self)
		W.PersonMenu(self, selected, People.Get(selected))
	end, { glyph = HEAD.GEAR })
	more:SetPoint("TOPRIGHT", 0, HEAD.TOP - (HEAD.ICON - HEAD.SEAT) / 2)
	Rp.more = more

	local clearAll = W.Button(page, "Clear all", 80, function() end)
	clearAll:SetHeight(24)
	ns.Window.OnFoot(clearAll, "LEFT")
	UI.Twice(clearAll, function()
		People.ForgetAll()
		selected = nil
	end)
	W.Tip(clearAll, "Clear all", "Takes every conversation off the list. People in your group stay. Asks twice.")

	-- The seat they'll take: a square per role their class can fill, the one they'll take lit.
	local seats = CreateFrame("Frame", nil, pane)
	seats:SetPoint("RIGHT", more, "LEFT", -12, 0)
	seats:SetSize(10, HEAD.SEAT)
	local seatLabel = UI.Text(pane, "Seat", UI.TYPE.note, false, C.dim)
	seatLabel:SetPoint("RIGHT", seats, "LEFT", -8, 0)
	seats.buttons = {}
	for i, role in ipairs(D.ROLES) do
		local b = CreateFrame("Button", nil, seats)
		b.role = role
		b:SetSize(HEAD.SEAT, HEAD.SEAT)
		b.icon = W.RoleIcon(b, HEAD.ROLE)
		b.icon:SetPoint("CENTER")
		b.icon:SetRole(role)
		-- Gold dot: the role they named themselves. Their seat is the primary (lit along its top).
		b.said = b:CreateTexture(nil, "OVERLAY")
		b.said:SetSize(5, 5)
		b.said:SetPoint("TOPRIGHT", -2, -2)
		UI.Paint(b.said, C.alert)
		b:SetScript("OnClick", function(self) People.SetRole(selected, self.role) end)
		W.Tip(b, D.ROLE_NAME[role], function(self)
			local p = People.Get(selected)
			local said = p and p.said == self.role and "They said they'd " .. Run.BARE[self.role] .. ". " or ""
			return said .. "The role they'll fill when they join. Your post and whispers count it as filled once they're in."
		end)
		UI.KeyPress(b, { sink = { b.icon } })
		seats.buttons[i] = b
	end
	Rp.seats = seats

	-- What they posted, after the status chip, ending at a word; the whole of it on hover when it doesn't all show.
	local posted = W.ChatText(pane, C.dim, true)
	posted:SetWordWrap(false)
	local status = W.Line(pane, "TOPLEFT", HEAD.X, HEAD.STATUS)
	local statusFacts = { chip }
	local postedHit = CreateFrame("Frame", nil, pane)
	postedHit:SetPoint("TOPLEFT", HEAD.X, -32)
	postedHit:SetPoint("TOPRIGHT", 0, -32)
	postedHit:SetHeight(20)
	postedHit:EnableMouse(true)
	local function Cut()
		local p = People.Get(selected)
		return p and p.post and (not posted:IsShown() or posted.laidText ~= posted.words) and p.post or nil
	end
	W.Tip(postedHit, function() return Cut() and "Their post" or nil end, function()
		local post = Cut()
		return post and ("\"" .. post .. "\"") or nil
	end)

	-- The whispers: a darker well between two hairlines, no box round it.
	local thread = UI.ScrollArea(pane, room.w, 100)
	thread:SetPoint("TOPLEFT", 0, -HEAD.H)
	local well = pane:CreateTexture(nil, "BACKGROUND")
	well:SetAllPoints(thread)
	UI.Paint(well, WELL)
	for _, side in ipairs({ "TOP", "BOTTOM" }) do
		local rule = pane:CreateTexture(nil, "BORDER")
		UI.Paint(rule, C.border, UI.RULE.faint)
		rule:SetHeight(1)
		rule:SetPoint(side .. "LEFT", thread, side .. "LEFT")
		rule:SetPoint(side .. "RIGHT", thread, side .. "RIGHT")
	end
	local bubbles = {}
	local drawn   -- signature of the thread on screen; layout is redone only when it changes

	local function Bubble(i)
		local b = bubbles[i]
		if not b then
			b = CreateFrame("Frame", nil, thread.content)
			b.bg = b:CreateTexture(nil, "BACKGROUND")
			b.bg:SetAllPoints()
			b.text = W.ChatText(b)
			b.text:SetPoint("TOPLEFT", 8, -5)
			b.time = UI.Text(thread.content, "", UI.TYPE.small, false, C.dim)
			bubbles[i] = b
		end
		return b
	end

	local function DrawThread(p)
		local last = p.thread[#p.thread]
		local signature = p.name .. #p.thread .. (last and last.t or 0) .. thread:GetHeight()
		if signature == drawn then return end
		drawn = signature
		local y = -8
		for i, line in ipairs(p.thread) do
			local b = Bubble(i)
			b.text:SetWidth(BUBBLE_MAX)
			b.text:SetText(line.text)
			local w = math.min(BUBBLE_MAX, b.text:GetStringWidth())
			local h = b.text:GetStringHeight()
			b.text:SetWidth(w + 1)
			b:SetSize(w + 16, h + 10)
			UI.Paint(b.bg, line.out and MINE or THEIRS)
			b:ClearAllPoints()
			b.time:ClearAllPoints()
			b.time:SetText(date("%H:%M", line.t))
			if line.out then
				b:SetPoint("TOPRIGHT", thread.content, "TOPRIGHT", -8, y)
				b.time:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -6, 2)
			else
				b:SetPoint("TOPLEFT", thread.content, "TOPLEFT", 8, y)
				b.time:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 6, 2)
			end
			b:Show()
			b.time:Show()
			y = y - h - 10 - 6
		end
		for i = #p.thread + 1, #bubbles do
			bubbles[i]:Hide()
			bubbles[i].time:Hide()
		end
		thread.content:SetHeight(-y + 4)
		-- Scroll to the newest line on the next frame, once the new height applies.
		C_Timer.After(0, function()
			thread:SetVerticalScroll(thread:GetVerticalScrollRange())
			thread:Update()
		end)
	end

	-- The deck's rows. Each group is a head with its mark, then its lines under the head's words, with no mark:
	--   a lead (row.lead: "invite", "pass", "clear"): bold, a click does that without a word
	--   a caption (row.caption): dim, not clickable; it heads the lines that only say something
	--   a line (row.reply): your words as they will read, said first; then what its group's lead does
	-- One thing at most is in your color: the line the run suggests, else Invite for someone who wants in.
	-- "Clear" asks twice. A row out of use is dim (row.off: why), and its hover says why.
	local rows = {}
	local seam = pane:CreateTexture(nil, "ARTWORK")
	UI.Paint(seam, C.border, UI.RULE.faint)
	seam:SetWidth(1)
	local LEADS = { invite = "Invite", pass = "Move on", clear = "Clear" }
	local CAPTIONS = { send = "Say" }
	local TIPS = {
		pass = "Takes them off your lists. The conversation stays here.",
		clear = "Takes this conversation off the list. Asks twice.",
	}
	local sure = { till = 0 }   -- the row asking "Sure?" (sure.row), and until when

	local function Take(row)
		if row.off or row.caption then return end
		if row.reply then
			People.Reply(selected, row.reply)
		elseif row.lead == "invite" then
			People.Invite(selected)
		elseif row.lead == "pass" then
			People.Pass(selected)
			selected = nil
			ns.Changed()
		elseif sure.row == row and GetTime() < sure.till then
			sure.row = nil
			People.Forget(selected)
			selected = nil
			ns.Changed()
		else
			sure.row, sure.till = row, GetTime() + DECK.SURE
			row.words:SetText("Sure?")
			C_Timer.After(DECK.SURE, function()
				if sure.row == row and GetTime() >= sure.till then
					sure.row = nil
					ns.Changed()
				end
			end)
		end
	end

	local function Row(i)
		local row = rows[i]
		if row then return row end
		row = CreateFrame("Button", nil, pane)
		row.light = UI.RowLight(row)
		row.mark = row:CreateTexture(nil, "ARTWORK")
		row.mark:SetPoint("CENTER", row, "LEFT", DECK.MARK, 0)
		-- (Two faces: a lead in the window's own, a line in the chat's, which has every alphabet.)
		row.words = UI.Text(row, "", UI.TYPE.body, true)
		row.words:SetPoint("LEFT", DECK.TEXT, 0)
		row.said = W.ChatText(row, C.text, true)
		row.said:SetPoint("LEFT", DECK.TEXT, 0)
		row.said:SetJustifyH("LEFT")
		row.said:SetJustifyV("MIDDLE")
		row.said:SetWordWrap(true)
		row.said:SetSpacing(DECK.LEADING)
		row:SetScript("OnClick", Take)
		row:SetScript("OnEnter", function(self)
			self.light:Set(not self.off, false)
			local tip = self.off or (self.lead and TIPS[self.lead])
			if tip then UI.Tip(self, self.lead and LEADS[self.lead] or "Not now", tip) end
		end)
		row:SetScript("OnLeave", function(self)
			self.light:Set(false, false)
			UI.TipHide(self)
		end)
		rows[i] = row
		return row
	end

	-- What each column holds, top down: { lead = } and { reply = } entries; gap: a new group starts here.
	local function Columns(p, replies)
		local inGroup = p.status == "joined" or p.status == "invited"
		local left, right = {}, {}
		local function Group(into, act, lead)
			local from = #into
			if lead then into[#into + 1] = { lead = act } end
			for _, reply in ipairs(replies) do
				if reply.act == act then
					-- (Lines with no lead get a caption, once there is a line to head.)
					if not lead and #into == from then into[#into + 1] = { caption = act } end
					into[#into + 1] = { reply = reply }
				end
			end
			if into[from + 1] and from > 0 then into[from + 1].gap = true end
		end
		if not inGroup then Group(left, "invite", true) end
		Group(left, "send")
		if p.status ~= "joined" then Group(right, "pass", true) end
		Group(right, "clear", true)
		return left, right
	end

	-- Why a row can't be used right now, or nil.
	local function Off(p, entry)
		if entry.caption then return nil end
		local act = entry.lead or entry.reply.act
		if act == "invite" then
			if People.IsIgnored(p.name) then return "They're on your ignore list." end
			if Run.IsFull() then return "Your group is full." end
			if not Run.CanInvite() then return "Only the group leader or an assistant can invite." end
		elseif entry.lead == "pass" and p.status == "passed" then
			return "They're off your lists already."
		end
		return nil
	end

	local deckCols = { {}, {} }
	local function FirstDeckRow()
		return deckCols[1][1] or deckCols[2][1]
	end
	local function LayDeck(p)
		local left, right = Columns(p, RepliesFor(p))
		local wide = math.floor((room.w - DECK.GAP) / 2)
		local wants = p.status == "yes" or p.status == "wants" or p.said ~= nil
		-- The one thing in your color: the first line the run suggests; without one, Invite for someone who wants in.
		local suggested
		for _, column in ipairs({ left, right }) do
			for _, entry in ipairs(column) do
				if not suggested and entry.reply and entry.reply.first then suggested = entry end
			end
		end
		wipe(deckCols[1])
		wipe(deckCols[2])
		local used, tall = 0, 0
		-- Each column top down: a row as tall as its words, wrapped in the column's width.
		for side, column in ipairs({ left, right }) do
			local y = 0
			for _, entry in ipairs(column) do
				used = used + 1
				local row = Row(used)
				local head = entry.lead or entry.caption
				row.lead, row.reply, row.caption, row.off = entry.lead, entry.reply, entry.caption, Off(p, entry)
				if UI.PadSkip then UI.PadSkip(row, entry.caption ~= nil) end
				if entry.caption == nil then deckCols[side][#deckCols[side] + 1] = row end
				if entry.gap then y = y + DECK.GROUP end
				row.x, row.y = (side - 1) * (wide + DECK.GAP), y
				local height = DECK.ROW
				row.words:SetShown(head ~= nil)
				row.said:SetShown(entry.reply ~= nil)
				row.mark:SetShown(head ~= nil)
				row:EnableMouse(entry.caption == nil)
				local lit = entry == suggested or (entry.lead == "invite" and wants and not suggested)
				if entry.lead then
					row.words:SetText(sure.row == row and GetTime() < sure.till and "Sure?" or LEADS[entry.lead])
					UI.Ink(row.words, lit and C.face or C.text)
				elseif entry.caption then
					row.words:SetText(CAPTIONS[entry.caption])
					UI.Ink(row.words, C.dim)
				else
					row.said:SetWidth(wide - DECK.TEXT - DECK.PAD)
					row.said:SetText(People.Say(p.name, entry.reply))
					UI.Ink(row.said, lit and C.face or C.text)
					height = math.max(DECK.ROW, math.ceil(row.said:GetStringHeight()) + DECK.PAD * 2)
				end
				if head then
					W.ActMark(row.mark, head, DECK.GLYPH)
					UI.Tint(row.mark, lit and C.face or C.dim)
				end
				row:SetSize(wide, height)
				row:SetAlpha(row.off and DECK.OFF or 1)
				row:Show()
				y = y + height
			end
			tall = math.max(tall, y)
		end
		for i = used + 1, #rows do rows[i]:Hide() end
		-- Placed from the deck's top, which stands as far over the box you type in as the taller column needs.
		for i = 1, used do
			local row = rows[i]
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", pane, "BOTTOMLEFT", row.x, DECK.FOOT + tall - row.y)
		end
		seam:ClearAllPoints()
		seam:SetPoint("TOP", pane, "BOTTOMLEFT", wide + math.floor(DECK.GAP / 2), DECK.FOOT + tall)
		seam:SetHeight(math.max(1, tall))
		-- The whispers end over the deck.
		thread:SetSize(room.w, math.max(80, room.h - HEAD.H - DECK.FOOT - tall - DECK.TOP))
		thread.content:SetWidth(room.w - 14)
	end
	Rp.deck = rows

	local send
	local input = W.ChatInput(pane, room.w - 78, function(text) People.Send(selected, text) end, "Write a reply...")
	input:SetPoint("BOTTOMLEFT", 0, 12)
	send = W.Button(pane, "Send", 70, function() input:Send() end)
	send:SetHeight(24)
	send:SetPoint("BOTTOMRIGHT", 0, 12)
	input:SetPoint("RIGHT", send, "LEFT", -8, 0)
	Rp.FirstReply = function() return FirstDeckRow() or (input:IsVisible() and input) or nil end

	local padMem = {}
	local function ListTarget()
		if padMem.list and padMem.list:IsVisible() then return padMem.list end
		return list:First()
	end
	local function HeadRow()
		local out = {}
		for _, b in ipairs(seats.buttons) do
			if b:IsVisible() then out[#out + 1] = b end
		end
		if more:IsVisible() then out[#out + 1] = more end
		return out
	end
	function page:First()
		return list:First() or (clearAll:IsVisible() and clearAll) or nil
	end
	function page:Edge(dir, at)
		local box = ns.Window.Box()
		if list:RowIndex(at) then
			if dir == "UP" or dir == "DOWN" then
				if list:PadEdge(dir, at, box) then return true end
				if dir == "DOWN" and clearAll:IsVisible() then
					padMem.list = at
					return ns.Window.Focus(clearAll)
				end
				return true
			end
			padMem.list = at
			if dir == "RIGHT" then
				return ns.Window.Focus(padMem.pane and padMem.pane:IsVisible() and padMem.pane or Rp.FirstReply() or HeadRow()[1]) or true
			end
			return true
		end
		if at == clearAll then
			if dir == "UP" then return ns.Window.Focus(ListTarget()) or true end
			if dir == "RIGHT" then return ns.Window.Focus(input:IsVisible() and input or FirstDeckRow()) or true end
			return true
		end
		local hdr = HeadRow()
		for i, b in ipairs(hdr) do
			if b == at then
				padMem.pane = at
				if dir == "LEFT" or dir == "RIGHT" then
					local nxt = hdr[dir == "RIGHT" and (i + 1) or (i - 1)]
					if nxt then return ns.Window.Focus(nxt) end
					if dir == "LEFT" then return ns.Window.Focus(ListTarget()) or true end
					return true
				end
				if dir == "DOWN" then return ns.Window.Focus(FirstDeckRow() or input) or true end
				return true
			end
		end
		for side = 1, 2 do
			local col = deckCols[side]
			for i, r in ipairs(col) do
				if r == at then
					padMem.pane = at
					if dir == "UP" or dir == "DOWN" then
						local nxt = col[dir == "DOWN" and (i + 1) or (i - 1)]
						if nxt then return ns.Window.Focus(nxt) end
						if dir == "UP" then return ns.Window.Focus(hdr[1]) or true end
						return ns.Window.Focus(side == 2 and send:IsVisible() and send or input) or true
					end
					if dir == "LEFT" then
						if side == 2 then
							local other = deckCols[1][math.min(i, #deckCols[1])]
							if other then return ns.Window.Focus(other) end
						end
						return ns.Window.Focus(ListTarget()) or true
					end
					if dir == "RIGHT" and side == 1 then
						local other = deckCols[2][math.min(i, #deckCols[2])]
						if other then return ns.Window.Focus(other) end
					end
					return true
				end
			end
		end
		if at == input or at == send then
			padMem.pane = at
			if dir == "LEFT" then
				if at == send and input:IsVisible() then return ns.Window.Focus(input) end
				return ns.Window.Focus(ListTarget()) or true
			end
			if dir == "RIGHT" then
				if at == input and send:IsVisible() then return ns.Window.Focus(send) end
				return true
			end
			if dir == "UP" then
				local col = (at == send and #deckCols[2] > 0) and deckCols[2] or (#deckCols[1] > 0 and deckCols[1] or deckCols[2])
				return ns.Window.Focus(col[#col] or hdr[1]) or true
			end
			return true
		end
		return false
	end

	page:SetScript("OnHide", function() People.viewing = nil end)

	-- Laid out again for the room the window gives it: the list as tall as the page, the conversation the rest.
	function page:Fit(w, h)
		if not (w and h) or w <= 0 or h <= 0 then return end
		room.w, room.h = w - PANE_X - PAD, h
		list:Fit(LIST_W, h - 20)
		drawn = nil   -- (the thread laid out again for its new width)
		if self:IsShown() and self.Refresh then self:Refresh() end
	end

	function page:Refresh()
		local threads = People.Threads()
		local p = selected and People.Get(selected)
		if not p or #p.thread == 0 then
			p = threads[1]
			selected = p and p.name
		end
		none:SetShown(p == nil)
		pane:SetShown(p ~= nil)
		list:SetShown(p ~= nil)
		clearAll:SetShown(p ~= nil)
		People.viewing = selected
		if not p then return end

		People.Read(p.name)
		list:SetData(threads)

		class:Set(p.class)
		name:SetText(p.name)
		name:SetTextColor(W.ClassColor(p.class))
		local who = W.LevelClass(p.level, p.class)
		info:SetText(who)
		info:SetShown(who ~= "")

		-- Their seat: the roles their class can fill, side by side, the one they'll take lit.
		local run = Run.Get()
		local seat = run and run.roles[p.name] or p.role
		local x = 0
		for _, b in ipairs(seats.buttons) do
			local can = D.CanFill(p.class, b.role)
			b:SetShown(can)
			if can then
				b:ClearAllPoints()
				b:SetPoint("LEFT", x, 0)
				x = x + HEAD.SEAT + HEAD.GAP
			end
			local on = seat == b.role
			b:SetPrimary(on)
			b.icon:SetAlpha(on and 1 or HEAD.REST)
			b.said:SetShown(p.said == b.role and not on)
		end
		seats:SetShown(x > 0)
		seatLabel:SetShown(x > 0)
		seats:SetWidth(math.max(1, x - HEAD.GAP))
		-- (The name line ends clear of what stands beside it: the name whole, what follows gives way.)
		local beside = HEAD.SEAT + (x > 0 and (seats:GetWidth() + seatLabel:GetStringWidth() + 20) or 0) + W.LINE.GAP * 2
		head:Lay(room.w - HEAD.X - beside, headFacts, nil, true)
		local text, color = People.StatusText(p)
		chip:Set(text, color or C.dim)
		posted.words = p.post and ("Posted: \"" .. p.post .. "\"") or nil
		status:Lay(room.w - HEAD.X, statusFacts, posted)

		LayDeck(p)
		DrawThread(p)
	end
end
