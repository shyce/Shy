-- Settings: what you say (your phrasebook), the whispers you keep, the chat posts you read, what is on
-- screen and the Group Finder.

local ADDON, ns = ...
local T, D, W = ns.T, ns.Data, ns.W
local UI = Shy.UI
local C = UI.colors

ns.RefreshOptions = Shy.Settings.Refresh
-- A change made in the window, a menu or the chat channels shows here too.
ns.OnChange(Shy.Settings.Refresh)

-- The phrasebook: everything you say, in one place. Left, a list: the whispers you start, then your quick replies.
-- Right, the one picked: each way of saying it in a box of its own, and for a reply what a click does once it is said.
--   LIST: the list's width; GAP: to the pane; ROW: a list row; CAPTION: a caption over a group of them; MARK: a
--   row's mark, its middle; TEXT: where a row's words start; TITLE, WHEN: the pane's two top lines; THEN: the line
--   that says what a reply does; BOX: between two boxes; X: the button that takes a wording out; WAYS: the most
--   wordings; LINES: a box's most lines; ADD, FOOT: the pane's last two lines; MOST: the most replies; PANE: the
--   tallest the pane gets; SEGMENT: the width of "then".
local BOOK = { LIST = 260, GAP = 18, ROW = 22, CAPTION = 22, MARK = 11, GLYPH = 12, TEXT = 24, TITLE = 20, WHEN = 30, THEN = 32,
	BOX = 6, X = 18, WAYS = 4, LINES = 3, ADD = 30, FOOT = 26, MOST = 12, PANE = 360, SEGMENT = 250, WORDS = 84, BUTTON = 22 }

local MESSAGES = {
	{ value = "ask", text = "Asking someone along", when = "Whispered when no open role fits them." },
	{ value = "askRole", text = "Asking for one role", when = "Whispered when one open role fits them, or you picked the role." },
	{ value = "askChoice", text = "Offering two roles", when = "Whispered when two open roles fit them." },
	{ value = "askFlexible", text = "Asking what they'd play", when = "Whispered when three open roles fit them, like a druid." },
	{ value = "join", text = "Asking a group for a spot", when = "Whispered by Ask to join." },
	{ value = "post", text = "Your chat post", when = "What Post sends to chat. You can write it on the Run tab too.", single = true },
}
-- What a reply does once it is said, in the order the pane offers them.
local ACTS = { "send", "invite", "pass", "clear" }
local THEN = { "Nothing", "Invite", "Move on", "Clear" }
local SAID = {
	send = "Said in one click, in a conversation.",
	invite = "Said, then they get a group invite.",
	pass = "Said, then they're off your lists. The conversation stays.",
	clear = "Said, then the conversation is cleared.",
}

-- What you were typing is kept before the line it was typed for changes.
local function Settle()
	local typing = GetCurrentKeyBoardFocus()
	if typing then typing:ClearFocus() end
end

-- The room the page keeps for it: the list's rows, or the pane at its tallest.
local function BookHeight()
	local list = BOOK.CAPTION * 2 + (#MESSAGES + #T.db.replies + 1) * BOOK.ROW + BOOK.ADD
	return math.max(list, BOOK.PANE)
end

local function Phrasebook(parent, width, step)
	local f = CreateFrame("Frame", nil, parent)
	local wide = width
	-- The one on the pane: a message (at.key) or a reply (at.reply, its place in the list).
	local at = { key = MESSAGES[1].value }
	-- Its wordings as the boxes hold them, one being typed (still empty) included.
	local ways = {}

	local function Message()
		for _, message in ipairs(MESSAGES) do
			if message.value == at.key then return message end
		end
	end
	local function Reply() return at.reply and T.db.replies[at.reply] end
	local function Stored()
		local reply = Reply()
		if reply then return reply.text end
		return at.key and T.db.templates[at.key] or ""
	end
	local function Kept()
		local kept = {}
		for _, way in ipairs(ways) do
			if strtrim(way) ~= "" then kept[#kept + 1] = strtrim(way) end
		end
		return ns.Run.Worded(kept)
	end
	local function Load()
		wipe(ways)
		for i, way in ipairs(ns.Run.Wordings(Stored())) do ways[i] = way end
		if #ways == 0 then ways[1] = "" end
	end
	local function Save()
		local reply = Reply()
		if reply then
			reply.text = Kept()
			ns.RepliesEdited()
		elseif at.key then
			T.db.templates[at.key] = Kept()
		end
		ns.Changed()
	end
	local function Pick(key, reply)
		Settle()
		at.key, at.reply = key, reply
		Load()
		f:Refresh()
	end

	-- The list
	local captions = { UI.Text(f, "You ask", UI.TYPE.note, true, C.dim), UI.Text(f, "Quick replies", UI.TYPE.note, true, C.dim) }
	local rows = {}
	local function Row(i)
		local row = rows[i]
		if row then return row end
		row = CreateFrame("Button", nil, f)
		row:SetSize(BOOK.LIST, BOOK.ROW)
		row.light = UI.RowLight(row)
		row.mark = row:CreateTexture(nil, "ARTWORK")
		row.mark:SetPoint("CENTER", row, "LEFT", BOOK.MARK, 0)
		row.text = UI.Text(row, "", UI.TYPE.note)
		row.text:SetPoint("LEFT", BOOK.TEXT, 0)
		row.text:SetPoint("RIGHT", -6, 0)
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		row:SetScript("OnEnter", function(self) self.light:Set(true, self.held) end)
		row:SetScript("OnLeave", function(self) self.light:Set(false, self.held) end)
		row:SetScript("OnClick", function(self)
			if self.add then
				if #T.db.replies >= BOOK.MOST then return end
				table.insert(T.db.replies, { text = "", act = "send" })
				ns.RepliesEdited()
				Pick(nil, #T.db.replies)
				ns.Changed()
				f.boxes[1].box:SetFocus()
			else
				Pick(self.key, self.reply)
			end
		end)
		rows[i] = row
		return row
	end
	local reset = W.Button(f, "Reset replies", 110, function() end)
	reset:SetHeight(BOOK.BUTTON)
	UI.Twice(reset, function()
		Settle()
		ns.RepliesReset()
		Pick(nil, 1)
		ns.Changed()
	end)
	W.Tip(reset, "Reset replies", "Puts the replies you started with back in place of yours.")
	if step then step() end

	-- The pane
	local pane = CreateFrame("Frame", nil, f)
	pane:SetPoint("TOPLEFT", BOOK.LIST + BOOK.GAP, 0)
	local seam = f:CreateTexture(nil, "ARTWORK")
	UI.Paint(seam, C.border, UI.RULE.faint)
	seam:SetWidth(1)
	seam:SetPoint("TOPLEFT", BOOK.LIST + math.floor(BOOK.GAP / 2), 0)
	seam:SetPoint("BOTTOM", f, "BOTTOM")
	local title = UI.Text(pane, "", UI.TYPE.label, true)
	title:SetPoint("TOPLEFT")
	local when = UI.Text(pane, "", UI.TYPE.note, false, C.dim)
	when:SetPoint("TOPLEFT", 0, -BOOK.TITLE)
	when:SetJustifyH("LEFT")
	when:SetJustifyV("TOP")
	-- A reply: what a click does once it is said.
	local thenLabel = UI.Text(pane, "Then", UI.TYPE.note, false, C.dim)
	local act = UI.Segmented(pane, THEN, function()
		local reply = Reply()
		for i, value in ipairs(ACTS) do
			if reply and reply.act == value then return i end
		end
		return 1
	end, function(i)
		local reply = Reply()
		if not reply then return end
		reply.act = ACTS[i]
		ns.RepliesEdited()
		ns.Changed()
		-- (Its mark in the list and the line that says what it does follow.)
		f:Refresh()
	end, { width = BOOK.SEGMENT })
	if step then step() end

	-- Its wordings, a box each, and the button that takes one out (while there is another).
	local boxes, lay = {}, nil
	local lastBox = 1
	for i = 1, BOOK.WAYS do
		local box = W.TextBox(pane, 200, { min = 1, max = BOOK.LINES }, function() return ways[i] or "" end, function(text)
			ways[i] = text
			Save()
			-- (Its row in the list reads the new words, and the buttons under the boxes follow.)
			f:Refresh()
		end)
		box.box:HookScript("OnEditFocusGained", function() lastBox = i end)
		box:HookScript("OnSizeChanged", function() if lay then lay() end end)
		box.out = UI.GlyphButton(pane, UI.CLOSE_GLYPH, BOOK.X, function()
			Settle()
			table.remove(ways, i)
			Save()
			f:Refresh()
		end, { glyph = 8, tip = { "Take it out", "One way of saying it fewer." } })
		box.out:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, -2)
		boxes[i] = box
		if step then step() end
	end
	local another = W.Button(pane, "Another way to say it", 170, function()
		Settle()
		ways[#ways + 1] = ""
		f:Refresh()
		boxes[#ways].box:SetFocus()
	end)
	another:SetHeight(BOOK.BUTTON)
	W.Tip(another, "Another way to say it", "Each box says the same thing in other words. People get different ones, so two whispers in a row don't read alike.")
	local words = W.MenuButton(pane, "Words", BOOK.WORDS, function(root)
		local to = boxes[math.min(lastBox, #ways)]
		local index = math.min(lastBox, #ways)
		W.WordsWriter(to.box, at.key ~= "post", function(text)
			ways[index] = text
			Save()
		end)(root)
	end, "Each word in braces and what it says right now. Click one to put it in.")
	words:SetHeight(BOOK.BUTTON)
	if step then step() end
	local restore = W.Button(pane, "Reset", 58, function()
		Settle()
		T.db.templates[at.key] = T.defaults.templates[at.key]
		Load()
		ns.Changed()
		f:Refresh()
	end)
	restore:SetHeight(BOOK.BUTTON)
	local remove = W.Button(pane, "Remove reply", 104, function() end)
	remove:SetHeight(BOOK.BUTTON)
	UI.Twice(remove, function()
		Settle()
		if not Reply() then return end
		table.remove(T.db.replies, at.reply)
		ns.RepliesEdited()
		if #T.db.replies == 0 then Pick(MESSAGES[1].value) else Pick(nil, math.min(at.reply, #T.db.replies)) end
		ns.Changed()
	end)
	if step then step() end

	-- The pane top down: its boxes are as tall as their words, and what follows stands under them.
	lay = function()
		local room = math.max(120, wide - BOOK.LIST - BOOK.GAP)
		local reply = Reply()
		local y = BOOK.TITLE + BOOK.WHEN
		thenLabel:SetShown(reply ~= nil)
		act:SetShown(reply ~= nil)
		if reply then
			thenLabel:ClearAllPoints()
			thenLabel:SetPoint("LEFT", pane, "TOPLEFT", 0, -y - 11)
			act:ClearAllPoints()
			act:SetPoint("TOPLEFT", 40, -y)
			y = y + BOOK.THEN
		end
		for i, box in ipairs(boxes) do
			local shown = i <= #ways
			box:SetShown(shown)
			box.out:SetShown(shown and #ways > 1)
			if shown then
				box:ClearAllPoints()
				box:SetPoint("TOPLEFT", 0, -y)
				y = y + box:GetHeight() + BOOK.BOX
			end
		end
		local message = Message()
		local more = #ways < BOOK.WAYS and not (message and message.single) and strtrim(ways[#ways] or "") ~= ""
		-- Under the boxes: another way at the left, and at the right what undoes (a message back to how it ships,
		-- a reply out of the list). Words stands on the title's line, over the boxes' right end.
		local right = room - BOOK.X - 4
		another:SetShown(more)
		another:ClearAllPoints()
		another:SetPoint("TOPLEFT", 0, -y - 2)
		words:ClearAllPoints()
		words:SetPoint("TOPRIGHT", pane, "TOPLEFT", right, 2)
		restore:SetShown(reply == nil and at.key ~= nil and T.db.templates[at.key] ~= T.defaults.templates[at.key])
		restore:ClearAllPoints()
		restore:SetPoint("TOPRIGHT", pane, "TOPLEFT", right, -y - 2)
		remove:SetShown(reply ~= nil)
		remove:ClearAllPoints()
		remove:SetPoint("TOPRIGHT", pane, "TOPLEFT", right, -y - 2)
		pane:SetSize(room, y + BOOK.ADD)
	end

	function f:Fit(to)
		wide = to
		local room = math.max(120, to - BOOK.LIST - BOOK.GAP)
		when:SetWidth(room)
		for _, box in ipairs(boxes) do
			local w = room - BOOK.X - 4
			box:SetWidth(w)
			box.content:SetWidth(w - 14)
			box.box:SetWidth(w - 18)
		end
		self:SetSize(to, BookHeight())
		lay()
	end

	function f:Refresh()
		-- (A reply taken out elsewhere, or the list reset: the pane keeps to one that is there.)
		if at.reply and not T.db.replies[at.reply] then at.key, at.reply = MESSAGES[1].value, nil end
		-- What is stored changed under the pane (written on the Run tab, reset): the boxes take it.
		if Kept() ~= Stored() and not GetCurrentKeyBoardFocus() then Load() end
		if #ways == 0 then Load() end

		-- The list: its captions, a row a message, a row a reply (its first wording), and one to add another.
		local y, used = 0, 0
		local function Put(row)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:Show()
			y = y + BOOK.ROW
		end
		local function Caption(i)
			captions[i]:ClearAllPoints()
			captions[i]:SetPoint("LEFT", f, "TOPLEFT", 8, -y - BOOK.CAPTION / 2)
			y = y + BOOK.CAPTION
		end
		Caption(1)
		for _, message in ipairs(MESSAGES) do
			used = used + 1
			local row = Row(used)
			row.key, row.reply, row.add = message.value, nil, nil
			row.held = at.key == message.value and not at.reply
			row.mark:Hide()
			row.text:SetText(message.text)
			UI.Ink(row.text, C.text)
			Put(row)
		end
		Caption(2)
		for i, reply in ipairs(T.db.replies) do
			used = used + 1
			local row = Row(used)
			row.key, row.reply, row.add = nil, i, nil
			row.held = at.reply == i
			row.mark:Show()
			W.ActMark(row.mark, reply.act, BOOK.GLYPH)
			UI.Tint(row.mark, C.dim)
			local first = ns.Run.Wordings(reply.text)[1]
			row.text:SetText(first or "New reply")
			UI.Ink(row.text, first and C.text or C.dim)
			Put(row)
		end
		local canAdd = #T.db.replies < BOOK.MOST
		if canAdd then
			used = used + 1
			local row = Row(used)
			row.key, row.reply, row.add, row.held = nil, nil, true, false
			row.mark:Show()
			if not UI.GlyphArt(row.mark, Shy.Skin.GLYPH.plus) then row.mark:SetSize(BOOK.GLYPH - 2, BOOK.GLYPH - 2) end
			UI.Tint(row.mark, C.dim)
			row.text:SetText("New reply")
			UI.Ink(row.text, C.dim)
			Put(row)
		end
		for i = 1, used do rows[i].light:Set(rows[i]:IsMouseOver(), rows[i].held) end
		for i = used + 1, #rows do rows[i]:Hide() end
		reset:SetShown(T.db.repliesMine ~= nil)
		reset:ClearAllPoints()
		reset:SetPoint("TOPLEFT", 6, -y - 6)

		-- The pane
		local message, reply = Message(), Reply()
		title:SetText(reply and "Quick reply" or (message and message.text or ""))
		when:SetText(reply and SAID[reply.act] or (message and message.when or ""))
		act:Refresh()
		for i, box in ipairs(boxes) do
			if i <= #ways then box:Refresh() end
		end
		self:SetHeight(BookHeight())
		lay()
	end

	f.rows, f.boxes, f.act, f.another, f.reset, f.remove, f.restore, f.words = rows, boxes, act, another, reset, remove, restore, words
	f.Pick = Pick
	Load()
	f:Fit(width)
	return f
end

-- The channels you are in: which you read posts from, and which your own post goes to.
local function Reads(name) return not T.db.skipChannels[name] end
local function Posts(name) return ns.Run.PostsIn(name) end

local function Joined()
	if #ns.Run.Channels() > 0 then return true end
	return false, "Join a chat channel first."
end

local function ChannelSays(on)
	return function()
		local list, count, last = ns.Run.Channels(), 0, nil
		if #list == 0 then return "None joined" end
		for _, channel in ipairs(list) do
			if on(channel.name) then count, last = count + 1, channel.name end
		end
		if count == 0 then return "None" end
		if count == 1 then return last end
		if count == #list then return "All" end
		return count .. " of " .. #list
	end
end

local function ChannelMenu(title, on, toggle)
	return function(button)
		UI.DropMenu(button, function(root)
			root:CreateTitle(title)
			for _, channel in ipairs(ns.Run.Channels()) do
				local name = channel.name
				root:CreateCheckbox(name, function() return on(name) end, function()
					toggle(name, not on(name))
					Shy.Settings.Refresh()
				end)
			end
		end)
	end
end

-- Other names for a dungeon: the one picked here is the one the names are typed for.
local picked
local dungeons = {}

local function Picked()
	if not (picked and D.byKey[picked]) then
		local run = ns.Run.Get()
		picked = run and D.byKey[run.key] and run.key or (D.list[1] and D.list[1].key)
	end
	return picked
end

local function Dungeons()
	if #dungeons ~= #D.list then
		wipe(dungeons)
		for i, d in ipairs(D.list) do dungeons[i] = { value = d.key, text = d.name } end
	end
	return dungeons
end

T:Settings({
	apply = function() ns.Changed() end,
	reset = function()
		T:ResetDB()
		picked = nil
		T:Apply()
	end,

	{ section = "What you say" },
	{ build = Phrasebook, height = BookHeight,
		words = "messages templates wording whisper ask post invite braces words replies quick one click answer line pass clear varied" },
	{ note = "Each box says the same thing another way. People get different ones, so two whispers in a row don't read alike. Words in braces fill in as you send." },

	{ section = "Whispers" },
	{ key = "collect", label = "Keep whispers", words = "replies tab save",
		items = { { value = "run", text = "While recruiting" }, { value = "always", text = "Always" } },
		desc = "Whispers from people you asked always go to Replies. This is for whispers from anyone else." },
	{ key = "autoInvite", label = "Invite on yes", words = "auto invite",
		desc = "Invites someone you asked as soon as they say a clear yes, like \"sure\" or \"inv\"." },

	{ section = "Chat posts" },
	{ key = "expire", label = "Forget posts after", min = 2, max = 15, step = 1, format = function(v) return v .. " min" end,
		apply = function() ns.Board.Prune() end,
		desc = "A post drops off your list if nobody reposts it in this time." },
	{ key = "myLanguage", label = "Posts you can read", words = "language foreign",
		desc = "Hides posts in a language other than your game's. English always shows." },
	{ label = "Channels you read", button = "Pick", words = "lfg lookingforgroup trade general world",
		enabled = Joined, says = ChannelSays(Reads),
		run = ChannelMenu("Channels you read", Reads, function(name, on)
			T.db.skipChannels[name] = not on or nil
			ns.Board.Prune()
		end),
		desc = "Posts in these channels show up on Browse and as people to ask." },
	{ label = "Channels you post in", button = "Pick", words = "lfg lookingforgroup trade general world",
		enabled = Joined, says = ChannelSays(Posts),
		run = ChannelMenu("Channels you post in", Posts, function(name, on)
			T.db.postChannels[name] = on
			ns.Changed()
		end),
		desc = "Post sends your chat post to each of these." },
	{ label = "Other names for", items = Dungeons, default = Picked, get = Picked,
		set = function(key)
			Settle()
			picked = key
		end,
		words = "extra dungeon names abbreviation short",
		desc = "Pick a dungeon, then type what players call it in chat." },
	{ label = "Its other names", sub = true, text = true, maxLetters = 120, placeholder = "names, with commas", default = "",
		words = "extra dungeon names abbreviation short",
		get = function() return T.db.extraWords[Picked()] or "" end,
		set = function(text) T.db.extraWords[Picked()] = strtrim(text) ~= "" and text or nil end,
		apply = function() T:Apply() end,
		desc = "Put a comma between them. The common ones are built in." },

	{ section = "On screen" },
	{ key = "pill", label = "Run status", words = "status box notice",
		desc = "Shows your run, group size and unread replies while the window is closed." },
	{ key = "minimap", label = "Minimap button", desc = "Opens and closes the window, and counts your unread replies." },

	{ section = "Group Finder" },
	{ key = "takeover", label = "Replace the Group Finder", words = "lfg eye keybind",
		desc = "The Group Finder's key, menu button and minimap eye open your group window instead." },
	-- (Your listing's choices. One that's up is sent again by Update on the Run tab: the game takes it from a click there.)
	{ key = "playstyle", label = "Listing style", words = "playstyle learning relaxed competitive carry",
		items = function() return ns.Listing.STYLES end,
		desc = "The style your next listing shows. The game keeps a listing's style while it's up." },
	{ key = "friendly", label = "New players welcome", words = "newcomer new player friendly",
		desc = "Your listing tells new players they're welcome." },
	{ key = "voice", label = "Voice chat", words = "voice discord talk", items = function() return ns.Listing.Voices() end,
		desc = "Your listing says which voice chat your group uses." },
	{ note = "The game's own Group Finder is still a click away, in your listing's menu." },
})
