-- ShyKeys: Their homes: the /shy window's Keys room and a tab of setup's
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local BindingCalled, C, Drawn, EMPTY = ns.BindingCalled, ns.C, ns.Drawn, ns.EMPTY
local HOTVIEW, Hot, Lines = ns.HOTVIEW, ns.Hot, ns.Lines
local Pick, Press, Ready, Scheme = ns.Pick, ns.Press, ns.Ready, ns.Scheme
local Several, Theme = ns.Several, ns.Theme

---------------------------------------------------------------------------
-- Their homes: the /shy window's Keys room and a tab of setup's
---------------------------------------------------------------------------

-- The width the keys' controls are drawn best at: a room of the /shy window, inside its margins.
Keys.WIDE = 676

-- Your class's keys are laid out now.
local function Laid()
	local mine = Keys.Mine()
	return mine ~= nil and Keys.Has(mine.addon) == true
end

-- What your keys are, as setup's rail and the /shy window say it: the same words before Save and after it.
-- (Its words are made again only when they change.)
local briefed = {}
local function Brief()
	-- (the gamepad drawn: its own state, whatever the keyboard's)
	local mine = Keys.Mine()
	if Keys.Viewing() == "pad" then
		return Keys.SCHEMES.pad.name .. ", " .. ((mine and Keys.Has(mine.addon, "pad")) and "set up" or "not set up")
	end
	if not Laid() then return "Not set up" end
	local def = HOTVIEW.picks[Keys.Mode()]
	local name = Scheme().name
	local state = def and def.brief or "set up"
	if briefed.name ~= name or briefed.state ~= state then
		briefed.name, briefed.state, briefed.words = name, state, name .. ", " .. state
	end
	return briefed.words
end

-- The /shy window's Keys room: one page to change your keys on, not setup's walk again. Each part is a line on
-- the rail to go to, and they come in the order one thing decides the next:
--   how they work   whether your keys are laid out at all, and on whose hotkeys
--   how you play    the hand everything else is laid out around, or the gamepad
--   what changes    the keys that fall out of those two, and where what they did goes
--   level by level  those keys drawn as a hand meets them
--   how to play     what to press, once they are yours
-- The two that settle the rest come first. A list of keys read before the things that decide it is a list of
-- answers to a question you haven't been asked.
--
-- The keys' own part keeps its Save at the window's foot (Shy.HubFoot) rather than under the list: a change
-- picked at the top of a long list is saved without hunting for the button.
local ROOM_PARTS = {
	{ label = "How they work", ask = "How your keys work", order = 10,
		lead = "Set them up for your class, keep your own hotkeys, or leave them alone. Pick one, then press the button under them.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "choose", cut) end },
	{ label = "How you play", ask = "How do you play?", order = 20,
		lead = "Your keys are laid out around the hand you move with. A gamepad gets a layout of its own.",
		build = function(page, cut) return Keys.Movement(page, page.width, nil, cut) end },
	-- (the room's own heading says Keys and the column over the plates says KEY: this one says what the list
	-- is for, not the same word a third time)
	{ label = "What changes", ask = "What changes", order = 30,
		lead = "Here's every key that changes, and where its old job goes.",
		build = function(page, cut)
			local panel = Keys.Panel(page, page.width, nil, "changes", cut)
			panel.hot.foot = function(bar) Shy.HubFoot(page, bar) end
			return panel
		end },
	{ label = "Level by level", ask = "Your keys, level by level", order = 40,
		lead = "Drag the level to see what comes when. Point at a key to see what it does.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "board", cut) end },
	{ label = "How to play", ask = "How to play", order = 50,
		lead = "What to press and when, at the level the keys show.",
		build = function(page, cut)
			-- (in a plain frame of its own: the guide's Show draws it at a level, and the room shows a part by its frame)
			local holder = CreateFrame("Frame", nil, page)
			holder:SetSize(page.width, 24)
			holder.guide = Keys.Guide(holder, page.width, cut)
			holder.guide:SetPoint("TOPLEFT")
			function holder:Refresh(kept)
				self.guide:Show(self.guide.level, kept, cut)
				self:SetSize(page.width, math.max(1, self.guide:GetHeight()))
			end
			if not cut then holder:Refresh() end
			return holder
		end },
}
-- (Told to the window at the end of this file, with the question that stands in the first part's place while your
-- keys aren't set up.)

-- (Asked again as your keys are laid or put back, as how you move changes, or the game's bindings do.)
Shy.HubBrief("keys", Brief, true)
do
	local function Stale() if Shy.HubBriefStale then Shy.HubBriefStale("keys") end end
	for _, event in ipairs({ "SHY_KEYS_MODE", "SHY_KEYS_SCHEME" }) do Shy:On(event, Stale) end
	local bindings = CreateFrame("Frame")
	bindings:RegisterEvent("UPDATE_BINDINGS")
	bindings:SetScript("OnEvent", Stale)
end

-- The room's heavy parts made ahead while the window is open, a few ms a frame: the board's caps, the little
-- boards of how you move, and your keys level by level. (Worked out in turns a level at a time; begun again if
-- anything it reads changes meanwhile.)
local ahead = {}
local function Yield()
	if debugprofilestop() > ahead.deadline then coroutine.yield() end
end
local function Stands()
	return ahead.gen == Keys.gen and ahead.bars == Keys.bars and ahead.look == Keys.look
		and ahead.scheme == Keys.Viewing() and ahead.level == UnitLevel("player")
end
local function Story(deadline)
	local mine = Keys.Mine()
	if not mine then return true end
	if ahead.co and not Stands() then ahead.co = nil end
	if not ahead.co then
		ahead.gen, ahead.bars, ahead.look, ahead.scheme, ahead.level = Keys.gen, Keys.bars, Keys.look, Keys.Viewing(), UnitLevel("player")
		local scheme = ahead.scheme
		ahead.co = coroutine.create(function() Keys.Story(mine.jobs, mine.opts, mine.addon, scheme) end)
	end
	ahead.deadline = deadline
	ns.Pause = Yield
	local ok, err = coroutine.resume(ahead.co)
	ns.Pause = nil
	if not ok then geterrorhandler()(err) end
	if not ok or coroutine.status(ahead.co) == "dead" then
		ahead.co = nil
		return true
	end
	return false
end
if Shy.HubWarm then
	Shy.HubWarm(function(deadline)
		local width = Shy.Hub.PageWidth and Shy.Hub.PageWidth() or Keys.WIDE
		return Keys.Ahead(width, deadline) and Keys.AheadTurns(deadline) and Keys.AheadMini(2, deadline)
			and Keys.AheadSteps(deadline) and Story(deadline)
	end, false, "keys")
end
-- (then the room itself, a part at a time, from what was made ahead)
if Shy.HubAhead then Shy.HubAhead("keys") end

-- The whole of it in one column, captioned as the room is: how you move, your keys, how to play.
--   Keys.Room(parent, width)   f:Refresh()
local function Caption(parent, text, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 14)
	local words = UI.Text(f, text:upper(), UI.TYPE.note, true, C.dim)
	words:SetPoint("LEFT")
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, Shy.UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", words, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT")
	return f
end

function Keys.Room(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	local pieces = {}
	local function Under(above, caption, piece)
		local head = Caption(f, caption, width)
		head:SetPoint("TOPLEFT", above, above == f and "TOPLEFT" or "BOTTOMLEFT", 0, above == f and 0 or -26)
		piece:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
		pieces[#pieces + 1] = piece
		return piece
	end
	local moving = Under(f, "How you play", Keys.Movement(f, width))
	local panel = Under(moving, "Your keys", Keys.Panel(f, width, plan))
	-- (setup's tab is for choosing: how to play is the /shy window's, once the keys are yours)
	local guide = Keys.Guide(f, width)
	if plan then guide:Hide() else Under(panel, "How to play", guide) end
	f.moving, f.panel, f.guide = moving, panel, guide
	function f:Refresh(kept)
		if Drawn(self, nil, kept) then return end
		moving:Refresh(kept)
		panel:Refresh(kept)
		if not plan then guide:Show(guide.level, kept) end
		local tall = 0
		for _, piece in ipairs(pieces) do tall = tall + 14 + 12 + 26 + piece:GetHeight() end
		self:SetSize(width, tall)
	end
	-- (a pick's sentences and its list of your keys make it taller or shorter; setup's window then scrolls that far)
	panel.resized = function()
		f:Refresh()
		if plan and Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
	end
	f:SetScript("OnShow", function(self) self:Refresh(true) end)
	return f
end

-- (the model's: setup's page and the /shy window's Save both note picks and do them together)
local Picks, Unpick = Hot.Picks, Hot.Unpick
local Settle = Hot.Settle
-- What setup can put back: the list's picks and how you move, as they are now.
local function Held()
	local held = Picks()
	held.move = Keys.Scheme()
	return held
end
local function Restore(was)
	Unpick(was)
	if was.move and was.move ~= Keys.Scheme() then Keys.SetScheme(was.move) end
end
-- The game's action bars 2 to 5 that are switched off, by name: your keys stand on every bar, so turning them on
-- brings these.
local BAR_NAMES = { { "bar2", "a second row" }, { "bar3", "a third row" }, { "bar4", "the right side bar" },
	{ "bar5", "the left side bar" } }
local function MissingBars()
	local off = {}
	for _, bar in ipairs(BAR_NAMES) do
		if not Shy.Bars.On(bar[1]) then off[#off + 1] = bar[2] end
	end
	return off
end
-- The same as a number, a bit a bar that is off: nothing made to read it.
local function BarsOff()
	local mask, bit = 0, 1
	for _, bar in ipairs(BAR_NAMES) do
		if not Shy.Bars.On(bar[1]) then mask = mask + bit end
		bit = bit * 2
	end
	return mask
end
-- "a, b and c", every one of them.
local function Listed(names)
	return #names == 1 and names[1] or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names])
end

-- Setup's page for your keys. Yes changes your key binds, macros and action bars, so the page says that first, in
-- red, and No stands until you say otherwise. Top down: the warning, the question, what Yes would do to this
-- character's keys (a row each), the two answers, and a line saying what the lit one comes to. Yes only walks
-- through the changes (setup's walk of your keys, below): nothing is done until setup's own button is pressed.
-- No leaves your key binds, macros and bars alone, all of them. A class with no keys of ours is told so plainly,
-- with nothing to say Yes to.
-- With your keys set up already it asks whether to keep them. Keeping is the answer that stands, with no warning;
-- putting everything back is the one in red.
-- The Keys room asks it too while your keys aren't set up (see the end of this file).
--   Keys.Ask(parent, width, plan, room, own) -> f: f:Refresh(), f:Fit(room)
--     own: { answered(yes), saves } in the room: told of an answer in setup's walk's place (the room walks its
--     own), and the button that does it there
--   f.band (bar, sign, title, line), f.question, f.rows (sign, head, sub; the first f.shown of them), f.yes, f.no, f.answer
local ASK = {
	width = 700,             -- the page's column, at its widest
	gap = 14,                -- between its parts
	gutter = 40, mid = 21,   -- where the words begin beside a sign, and the signs' middle
	foot = 8,                -- under the last line
	named = 3,               -- the keys of yours named as moving, before "and N more"
	band = { pad = 11, bar = 3, sign = 22, lines = 4, wash = 0.26, fade = 0.05 },
	row = { sign = 14, lines = 2, apart = 9 },
	button = { pad = 28, least = 120, apart = 10, tall = 24, under = 10 },
	ALERT = Shy.MEDIA .. "GlyphAlert",
	seen = "Nothing changes unless you say Yes, and you see every change first.",
	none = "Your key binds, macros and bars stay exactly as they are.",
	no = "No, leave my keys alone", yes = "Yes, show me what changes",
	keep = "Yes, keep my keys", back = "No, put it all back",
	picks = { skip = 1, shy = 2, own = 3, off = 4 },   -- (an answer as a number, for what the question was drawn with)
}
-- (keys set up already: what each answer does)
ASK.kept = {
	{ glyph = "check", tone = C.good, head = "Yes keeps your keys",
		sub = "They stay as they are. You can look through them and change any key." },
	{ glyph = ASK.ALERT, tone = C.bad, head = "No puts everything back",
		sub = "Every button, hotkey and macro goes back to how you had it before your keys were set up." },
}
Keys.QUESTION = "Want your keys set up for you as you level?"
Keys.CHANGE = "Your keys are set up. Keep them?"

-- What Yes would do to this character's keys, a row each: { glyph, head, sub, tone }, from what the hotkeys' plan
-- says of your keys as they are bound now. None for a class with no keys of ours.
--   -> the rows, and true when there is no room for the macros (Yes can't set your keys up yet)
local function Facts(plan)
	local rows = {}
	local mine = Keys.Mine()
	if not mine then return rows, false end
	local function Row(glyph, head, sub, tone) rows[#rows + 1] = { glyph = glyph, head = head, sub = sub, tone = tone } end
	-- The gamepad picked: its buttons alone. Nothing of the keyboard's is said, because nothing of it changes.
	if plan and plan.keys and plan.keys.pad then
		Row("action", "Your class goes on your gamepad's buttons", "Pages 1 and 2. Your key binds and hotkeys don't change.")
		local _, rows2 = Keys.Displaces(mine.addon, mine.jobs, mine.opts, "pad")
		local n = #(rows2 or EMPTY)
		Row("note", n == 0 and "Nothing of yours is in the way" or n == 1 and "1 button of yours moves" or ("%d buttons of yours move"):format(n),
			"What a key casts anyway is taken off. The rest moves to page 3.")
		local space = Keys.Space(mine.addon, mine.jobs, mine.opts, "pad")
		if space.short > 0 then
			Row(ASK.ALERT, ("No room for %d of their %d macros"):format(space.short, space.need),
				("Delete %d you don't use, on this character or the account. Your gamepad can't be set up until then."):format(space.short), C.alert)
			Row("back", "Your old setup is saved", "One click in /shy keys puts it all back.", C.good)
			return rows, true
		end
		Row("back", "Your old setup is saved", "One click in /shy keys puts it all back.", C.good)
		return rows, false
	end
	local rule = HOTVIEW.picks.shy.say
	local off = MissingBars()
	local bars = #off > 0 and ("Turns on %s"):format(Listed(off)) or "Your action bars stay as they are"
	-- (the way back, last and in the calm color)
	local function Back() Row("back", "Your old setup is saved", "One click in /shy keys puts it all back.", C.good) end
	-- Key binds: how many change, the rule, and the ones a hand relies on by name.
	local says = Hot.Says("shy", plan)
	local moves, sides, shifted = {}, {}, 0
	for _, entry in ipairs(Hot.Yours(mine.opts)) do
		if not entry.kept and entry.must and entry.home then
			moves[#moves + 1] = ("%s to %s"):format(BindingCalled(entry.from), Keys.Key(entry.home))
		elseif entry.steer and not entry.kept then
			sides[#sides + 1] = Keys.Key(entry.key)
		end
		-- (a key you move with that did something else: another way of moving was picked)
		if entry.move and not entry.steer and not entry.kept then shifted = shifted + 1 end
	end
	local n = says.changes
	Row("key", n == 0 and "None of your key binds change" or ("%d of your key binds %s"):format(n, n == 1 and "changes" or "change"),
		#moves > 0 and ("%s That moves %s."):format(rule, Several(moves, ASK.named)) or rule)
	-- Movement: the side keys that turned you strafe; the keys you move with, where another way of moving was picked.
	local way = Scheme()
	local turn = #sides > 0 and ("%s strafe. Hold the right mouse button to turn. "):format(table.concat(sides, " and ")) or ""
	local picks = ("Yes lets you pick %s or %s first."):format(Keys.SCHEMES.wasd.name, Keys.SCHEMES.asdf.name)
	if shifted > 0 then
		Row("go", ("Your movement keys change to %s"):format(way.name), turn .. picks)
	elseif #sides > 0 then
		Row("go", ("%s strafe"):format(table.concat(sides, " and ")), "Hold the right mouse button to turn. " .. picks)
	else
		Row("go", ("You keep moving with %s"):format(way.name), "None of your movement keys change. " .. picks)
	end
	-- Action bars: the ones switched on, and what of your own buttons makes room.
	local moved = Keys.Displaces(mine.addon, mine.jobs, mine.opts)
	Row("action", bars, "Your abilities go on their buttons, on three rows and both side bars."
		.. (#moved == 1 and " One button of your own moves to a free one." or #moved > 1 and (" %d buttons of your own move to free ones."):format(#moved) or ""))
	-- Macros: how many, and where they go when the character's are full. No room at all: said in gold.
	local space = Keys.Space(mine.addon, mine.jobs, mine.opts)
	local blocked = space.short > 0
	if blocked then
		Row(ASK.ALERT, ("No room for %d of their %d macros"):format(space.short, space.need),
			("Delete %d you don't use, on this character or the account. Your keys can't be set up until then."):format(space.short), C.alert)
	elseif space.need > 0 then
		Row("note", space.need == 1 and "1 macro is made for your abilities" or ("%d macros are made for your abilities"):format(space.need),
			(space.spill > 0 and ("%d go with your account's macros, because this character's are full. "):format(space.spill)
				or "Each picks the best spell you know, so a new spell lands on its key. ") .. "Your own macros aren't touched.")
	end
	Back()
	return rows, blocked
end

function Keys.Ask(parent, width, plan, room, own)
	local answered = own and own.answered
	local function Saves() return own and own.saves or Keys.Saves() end
	local f = CreateFrame("Frame", nil, parent)
	f.room = room or 400
	f:SetSize(width, f.room)
	local wide = math.min(width, ASK.width)
	local B, R, K = ASK.band, ASK.row, ASK.button
	-- The warning: a wash of red from a solid bar at its left, the alert's sign, and what Yes changes.
	local band = CreateFrame("Frame", nil, f)
	band:SetPoint("TOPLEFT")
	band:SetWidth(wide)
	band.wash = band:CreateTexture(nil, "BACKGROUND")
	band.wash:SetAllPoints()
	band.wash:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(band.wash, "HORIZONTAL", C.bad[1], C.bad[2], C.bad[3], B.wash, C.bad[1], C.bad[2], C.bad[3], B.fade)
	band.bar = band:CreateTexture(nil, "BORDER")
	band.bar:SetPoint("TOPLEFT")
	band.bar:SetPoint("BOTTOMLEFT")
	band.bar:SetWidth(B.bar)
	Theme.Paint(band.bar, C.bad, 1)
	band.sign = band:CreateTexture(nil, "ARTWORK")
	UI.Mipped(band.sign, ASK.ALERT)
	band.sign:SetSize(B.sign, B.sign)
	band.sign:SetPoint("CENTER", band, "LEFT", ASK.mid, 0)
	Theme.Tint(band.sign, C.bad)
	band.title = UI.Text(band, Keys.WARN, UI.TYPE.lead, true, C.bad)
	band.title:SetPoint("TOPLEFT", ASK.gutter, -B.pad)
	band.line = UI.Text(band, ASK.seen, UI.TYPE.body, false, C.text)
	band.line:SetPoint("TOPLEFT", band.title, "BOTTOMLEFT", 0, -B.lines)
	f.band = band
	f.question = UI.Text(f, Keys.QUESTION, UI.TYPE.lead, true, C.head)
	f.answer = UI.Text(f, "", UI.TYPE.body, false, C.text)
	for text, span in pairs({ [band.title] = wide - ASK.gutter - B.pad, [band.line] = wide - ASK.gutter - B.pad,
		[f.question] = wide, [f.answer] = wide }) do
		text:SetWidth(span)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(true)
	end
	-- What an answer does, a row each: its sign, the fact, and a sentence under it.
	f.rows, f.shown = {}, 0
	local function RowAt(i)
		local row = f.rows[i]
		if row then return row end
		row = CreateFrame("Frame", nil, f)
		row.sign = row:CreateTexture(nil, "ARTWORK")
		row.head = UI.Text(row, "", UI.TYPE.label, true, C.head)
		row.head:SetPoint("TOPLEFT", ASK.gutter, 0)
		row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.sub:SetPoint("TOPLEFT", row.head, "BOTTOMLEFT", 0, -R.lines)
		for _, text in ipairs({ row.head, row.sub }) do
			text:SetWidth(wide - ASK.gutter)
			text:SetJustifyH("LEFT")
			text:SetWordWrap(true)
		end
		-- (the sign stands beside the fact's first line)
		row.sign:SetPoint("CENTER", row.head, "TOPLEFT", ASK.mid - ASK.gutter, -UI.TYPE.label / 2 - 1)
		f.rows[i] = row
		return row
	end
	local function Answer(yes)
		plan.keys = plan.keys or {}
		plan.keys.asked = true
		if yes then
			-- (set up, unless there is a pick of yours already to look through again; put back is no such pick: Yes
			-- after it keeps your keys)
			local pick = plan.keys.pick
			if pick ~= "shy" and pick ~= "own" then
				local mine = Keys.Mine()
				plan.keys.pick = mine and Keys.Has(mine.addon) and Keys.Mode() or "shy"
			end
			f:Refresh()
			if answered then answered(true)
			elseif Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end
		else
			-- (No after a Yes: what its walk changed, its picks and how you move, goes back as it was. With your keys
			-- set up, No is putting them back the way you had them, done by Save: "off". Else nothing is touched.)
			if plan.keys.pick ~= "skip" and plan.keys.was then Restore(plan.keys.was) end
			local mine = Keys.Mine()
			local on = plan.keys.pad and mine ~= nil and Keys.Has(mine.addon, "pad") or (not plan.keys.pad and Laid())
			plan.keys.pick = on and "off" or "skip"
			f:Refresh()
			if answered then answered(false)
			elseif Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end   -- (its pages go from the rail)
		end
	end
	-- The two answers, each as wide as its words: no label is ever cut.
	local function Fits(b)
		b:SetWidth(math.max(K.least, math.ceil(b.text:GetUnboundedStringWidth()) + K.pad))
	end
	local function Word(b, label)
		if b.label == label then return end
		b.label = label
		b.text:SetText(label)
		Fits(b)
	end
	f.yes = UI.Button(f, ASK.yes, K.least, function() Answer(true) end)
	f.no = UI.Button(f, ASK.no, K.least, function() Answer(false) end)
	for _, b in ipairs({ f.yes, f.no }) do UI.KeyWords(b, Fits) end   -- (in another font too: sized again, not cut)
	if Shy.HubTurn then Shy.HubTurn() end
	-- Everything under the warning, laid top down as tall as its words are.
	function f:Fit(height)
		self.room = height or self.room
		local y = 0
		if band:IsShown() then
			band:SetHeight(2 * B.pad + math.ceil(band.title:GetStringHeight()) + B.lines + math.ceil(band.line:GetStringHeight()))
			y = band:GetHeight() + ASK.gap
		end
		self.question:SetPoint("TOPLEFT", 0, -y)
		y = y + math.ceil(self.question:GetStringHeight()) + ASK.gap
		for i = 1, self.shown do
			local row = self.rows[i]
			local tall = math.ceil(row.head:GetStringHeight()) + R.lines + math.ceil(row.sub:GetStringHeight())
			row:SetSize(wide, tall)
			row:SetPoint("TOPLEFT", 0, -y)
			y = y + tall + R.apart
		end
		y = y - R.apart + ASK.gap
		self.first:SetPoint("TOPLEFT", 0, -y)
		if self.first:IsShown() then y = y + K.tall + K.under end
		self.answer:SetPoint("TOPLEFT", 0, -y)
		self:SetSize(width, y + math.ceil(self.answer:GetStringHeight()) + ASK.foot)
	end
	-- kept: shown again with nothing pressed. It stands as drawn while your keys, bars, level and answer stand.
	function f:Refresh(kept)
		local keys = plan.keys or {}
		local pick = keys.pick
		local mine = Keys.Mine()
		-- (the gamepad picked: whether it is set up, whatever the keyboard is)
		local laid = Laid()
		if keys.pad then laid = mine ~= nil and Keys.Has(mine.addon, "pad") end
		-- (Drawn for any other reason: drawn whole, and the next look by the room draws once more to know it.)
		if not kept then
			self.drawn = nil
		elseif Drawn(self, (laid and 1 or 0) + (keys.pad and 2 or 0) + (mine and 4 or 0) + (ASK.picks[pick] or 0) * 8
			+ BarsOff() * 64, true) then
			return
		end
		-- Not set up: No stands until you say Yes (it is what Next and setup's own button do). Set up already: Yes,
		-- keeping them, stands until you say No (they're put back as you had them, when setup is saved).
		local no = pick == "off" or (not laid and (pick == "skip" or pick == nil))
		local yes = not no
		-- The answer that changes nothing comes first, filled while it stands. The other is never filled.
		local safe, other = laid and self.yes or self.no, laid and self.no or self.yes
		if self.first ~= safe then
			self.first = safe
			safe:ClearAllPoints()
			other:ClearAllPoints()
			other:SetPoint("LEFT", safe, "RIGHT", K.apart, 0)
		end
		Word(self.yes, laid and ASK.keep or ASK.yes)
		Word(self.no, laid and ASK.back or ASK.no)
		safe:SetPrimary(laid and yes or (not laid and no))
		other:SetPrimary(false)
		self.yes:SetOn(yes)
		self.no:SetOn(no)
		-- (No keys of ours for this class: said plainly, with nothing to say Yes to.)
		local none = mine == nil
		self.yes:SetShown(not none)
		self.no:SetShown(not none)
		-- (keeping what you have needs no warning, and neither does nothing to change)
		band:SetShown(not laid and not none)
		self.question:SetText(laid and Keys.CHANGE or none and Keys.NoneSaid() or Keys.QUESTION)
		local rows, blocked = ASK.kept, false
		if not laid then rows, blocked = Facts(plan) end
		for i, fact in ipairs(rows) do
			local existed = self.rows[i] ~= nil
			local row = RowAt(i)
			-- (a sign and a color are set only where they change)
			if row.art ~= fact.glyph then
				row.art = fact.glyph
				if not UI.GlyphArt(row.sign, fact.glyph) then row.sign:SetSize(R.sign, R.sign) end
			end
			local tone = fact.tone or false
			if row.tone ~= tone then
				row.tone = tone
				Theme.Tint(row.sign, tone or C.hot)
				Theme.Ink(row.head, tone or C.head)
			end
			row.head:SetText(fact.head)
			row.sub:SetText(fact.sub)
			row:Show()
			if not existed and Shy.HubTurn then Shy.HubTurn() end
		end
		for i = #rows + 1, #self.rows do self.rows[i]:Hide() end
		self.shown = #rows
		-- What the lit answer comes to. Putting everything back is said in red.
		local answer
		if laid and no and keys.pad then
			answer = ("When you press %s, every gamepad button goes back to how you had it."):format(Saves())
		elseif laid and no then
			answer = ("When you press %s, every button, hotkey and macro goes back to how you had it before your keys were set up."):format(Saves())
		elseif laid and (pick == "skip" or pick == nil) then
			answer = "Your keys are set up (" .. Scheme().name .. "). They stay exactly as they are."
		elseif laid then
			answer = ("%s. Press Yes again to look through them."):format(Keys.STEP.Lines(plan)[1].text)
		elseif none then
			answer = ASK.none
		elseif no then
			answer = "Your keys aren't set up. " .. ASK.none
		elseif blocked then
			answer = "Your keys can't be set up until there's room for their macros."
		else
			answer = ("%s. That happens when you press %s, and not before."):format(Keys.STEP.Lines(plan)[1].text, Saves())
		end
		self.answer:SetText(answer)
		local alarm = laid and no
		if self.alarm ~= alarm then
			self.alarm = alarm
			Theme.Ink(self.answer, alarm and C.bad or C.text)
		end
		self:Fit()
	end
	-- (Another font: its words are measured again at the next look.)
	Shy:On("SHY_FONT", function() f.drawn = nil end)
	f:Refresh()
	return f
end

-- Setup: your keys, a page of its own with one question (Keys.Ask). The pick is the hotkeys' (plan.keys.pick):
-- "skip" (No: your keys, macros and bars left alone, whatever they are), "shy" (the board), "own" (your keys as
-- they are) or "off" (nothing laid out, and keys that are laid out put back). Every setup starts at "skip", and
-- keys laid out before are left as they are. Yes walks through it (Keys.WALK): how you move, then every key that
-- changes. Setup's own button does it, with nothing to reload. (Setup is the core's own, loaded before this file;
-- a test that leaves it out has no window to put the page in.)

-- This character's own file: whether setup's keys question was answered here.
local function Book()
	ShyKeysCharDB = ShyKeysCharDB or {}
	return ShyKeysCharDB
end

-- Keys laid out by setup follow your talents, unless you said otherwise.
local function Follows(mine)
	if mine.addon.db.keysFollow == nil then mine.addon.db.keysFollow = true end
end

-- The line a setup of keys adds when bars come with it: which, and that the rest of the screen stays as picked.
local function BarsLine()
	local off = MissingBars()
	if #off == 0 then return nil end
	return { text = "Your keys turn on " .. Listed(off),
		sub = "they stand on three rows and both side bars. Your layout and everything else stay as you picked them" }
end

-- (guided: on the walk Next takes, after the other pages: turned on, your keys are asked about in their turn.)
Keys.STEP = {
	id = "keys", order = 23.5, title = "Your keys", glyph = "action", guided = true,
	ask = "Your keys", lead = "",
	-- (Yes: the walk through them hangs under this page on the rail, and Next goes through it. Put back, or no keys
	-- of ours for your class: nothing to walk.)
	walks = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		return pick ~= nil and pick ~= "skip" and pick ~= "off" and Keys.Mine() ~= nil
	end,
	brief = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		-- (Left alone: what they are, so nobody reads "No" as keys switched off.)
		if pick == "skip" then return Laid() and Brief() or "Not set up" end
		if pick == "off" then return Laid() and "Put back as you had them" or "Not set up" end
		if not Keys.Mine() then return "Not set up" end
		if plan.keys.pad then return Keys.SCHEMES.pad.name .. ", set up" end
		if not HOTVIEW.picks[pick] then return Brief() end
		return Scheme().name .. ", " .. HOTVIEW.picks[pick].brief
	end,
	-- (No to begin with, whatever brought the part in, Everything too: your hotkeys change only once you say Yes here.
	-- Finish leaves them as they are until then. In the game's gamepad mode the gamepad is shown first: picked, not done.)
	Plan = function(plan)
		local pad = Shy.PadScreen ~= nil and Shy.PadScreen.On() and Keys.PadReady() or nil
		plan.keys = { pick = "skip", was = Held(), pad = pad }
	end,
	-- (the list's picks and how you move are noted as they are made: put back if the window closes without Finish)
	Worn = Held,
	PutBack = Restore,
	Build = function(parent, width, plan, room) return Keys.Ask(parent, width, plan, room) end,
	Lines = function(plan)
		local mine = Keys.Mine()
		local pick = plan.keys and plan.keys.pick
		if pick == "skip" then
			return { { text = "Your keys stay as they are", sub = "your key binds, macros and bars don't change" } }
		end
		if not mine or not pick then return { { text = Brief() } } end
		-- (the gamepad picked: its buttons alone)
		if plan.keys.pad then
			local on = Keys.Has(mine.addon, "pad")
			if pick == "off" then
				return { { text = on and "Your gamepad buttons are put back" or "Your gamepad buttons stay as they are",
					sub = on and "every one as it was before" or "set them up any time from /shy keys" } }
			end
			return { { text = on and "Your gamepad stays set up" or "Your gamepad is set up",
				sub = "your class on its buttons. Anything of yours there moves to page 3" } }
		end
		local laid = Keys.Has(mine.addon)
		local says = Hot.Says(pick, plan)
		if pick == "off" then
			return { { text = laid and "Your keys are put back" or "Your keys stay as they are",
				sub = laid and "every button and hotkey as it was before" or "set them up any time from /shy keys" } }
		end
		if says.block and not laid then
			return { { text = "Your keys aren't set up yet", sub = "there's no room for their macros. See the Keys page" } }
		end
		-- (set up stands only where the hotkeys are set: not on a character's own key bindings, until Finish)
		local stands = laid and pick == Keys.Mode() and (pick ~= "shy" or Hot.On())
		local bars = not stands and BarsLine() or nil
		local text
		if pick == "shy" then
			text = stands and "Your keys stay set up" or "Your keys are set up, hotkeys and all"
		else
			text = stands and "Your abilities stay on your own hotkeys" or "Your abilities go on your own hotkeys"
		end
		-- Set up from here: what a hand relies on that moves, by name and where it goes, and that A and D strafe.
		if pick == "shy" and not stands then
			local moves, sides = {}, {}
			for _, entry in ipairs(Hot.Yours(mine.opts)) do
				if not entry.kept and entry.must and entry.home then
					moves[#moves + 1] = ("%s to %s"):format(BindingCalled(entry.from), Keys.Key(entry.home))
				elseif entry.steer and not entry.kept then
					sides[#sides + 1] = Keys.Key(entry.key)
				end
			end
			local parts = {}
			if #moves > 0 then parts[#parts + 1] = ("Moves %s."):format(Several(moves, HOTVIEW.most)) end
			if #sides > 0 then parts[#parts + 1] = ("%s strafe. Hold the right mouse button to turn."):format(table.concat(sides, " and ")) end
			if #parts > 0 then
				parts[#parts + 1] = "Your old setup is saved, and one click puts it back."
				return { { text = text, sub = table.concat(parts, " ") }, bars }
			end
		end
		return { { text = text, sub = says.safe }, bars }
	end,
	Run = function(plan)
		local mine = Keys.Mine()
		local pick = plan.keys and plan.keys.pick
		-- (No: nothing of your keys is touched, and what a Yes walked through before it is put back.)
		if pick == "skip" and plan.keys.was then Restore(plan.keys.was) end
		if pick then Book().asked = true end   -- (answered: the next setup starts at No)
		if not mine or not pick or pick == "skip" then return false end
		-- The gamepad picked: its buttons alone are laid or put back. The keyboard, its hotkeys and bars stay as they are.
		if plan.keys.pad then
			local on = Keys.Has(mine.addon, "pad")
			if pick == "off" then
				if on then Keys.Unlay(mine.addon, "pad") end
			elseif not on then
				local result = Keys.Lay(mine.addon, mine.jobs, mine.opts, "pad")
				if result then mine.waiting = result.waiting end
			end
			return false
		end
		Settle(plan.keys.was)    -- (what was picked in the list: done now, as Finish promises)
		local laid = Keys.Has(mine.addon)
		if pick == "off" then
			if laid then Keys.Unlay(mine.addon, "keys") end
			return false
		end
		Keys.SetMode(pick)       -- (keys laid out already are switched at once)
		if not laid or Keys.Old(mine.addon) then
			local result = Keys.Lay(mine.addon, mine.jobs, mine.opts)
			if result then mine.waiting = result.waiting end
		end
		if Keys.Has(mine.addon) then Follows(mine) end
		return false
	end,
}

-- The walk through your keys: its pages, each a part of the keys' page alone, under setup's heading for it.
local function Page(build)
	return function(parent, width, plan)
		local page = build(parent, math.min(width, Keys.WIDE + 124), plan)
		page.resized = function()
			if Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
		end
		return page
	end
end
local function Picked(plan) return plan and plan.keys and plan.keys.pick end
-- Yes walks on through the two pages that are yours to settle, Next after Next as the rest of setup: how you move,
-- and every key that changes, its old job beside it (nothing is changed unseen). Yes is the recommended way, set up
-- for you; keeping your own hotkeys, and your keys level by level, are in /shy keys.
Keys.WALK = {
	{ id = "keys.move", order = 23.52, walk = "keys", title = "How you play", glyph = "go",
		ask = "How do you play?", lead = "Your keys are laid out around the hand you move with. A gamepad gets a layout of its own.",
		brief = function(plan) return plan and plan.keys and plan.keys.pad and Keys.SCHEMES.pad.name or Scheme().name end,
		Build = Page(function(parent, width, plan) return Keys.Movement(parent, width, plan) end) },
	{ id = "keys.changes", order = 23.53, walk = "keys", title = "What changes", glyph = "link",
		ask = function(plan)
			local pick = Picked(plan)
			return pick == "shy" and "What changes for you" or pick == "own" and "What stays, and what waits" or "Nothing changes"
		end,
		lead = function(plan)
			local pick = Picked(plan)
			return pick == "shy" and "Every key that changes, and where its old job goes. Take the new key or keep yours."
				or pick == "own" and "Your hotkeys stay. These abilities wait, because their keys do something else."
				or "Every button and hotkey stays as it is."
		end,
		Build = Page(function(parent, width, plan) return Keys.Panel(parent, width, plan, "changes") end) },
}
if Shy.Setup then
	Shy.Setup.Step(Keys.STEP)
	for _, step in ipairs(Keys.WALK) do Shy.Setup.Step(step) end
end

---------------------------------------------------------------------------
-- The room before your keys are set up: setup's question, and nothing else
---------------------------------------------------------------------------

-- Until your keys are laid out, the room's first part is setup's question (Keys.Ask, on a plan of the room's own)
-- and its other parts are put away. Yes walks through the changes under it, as setup's walk does: how you move, then
-- every key that changes. One button at the end sets them up (STEP.Run, as setup's Finish). No leaves everything
-- alone. Laid out, the first part is the choice (Keys.Panel "choose") and the rest come back. Putting everything
-- back there brings the question back.
-- GAP: between the walk's parts; UNDER: under a caption; BUTTON: the button's width; LINE: the hint beside it.
local ROOMED = { GAP = 26, UNDER = 12, BUTTON = 160, LINE = 12 }
local built = setmetatable({}, { __mode = "k" })   -- each room page built -> { first, rest = { head, piece, ... } }

-- Each room built: its first part asked again, its others shown while your keys are laid out. Then the window
-- measures the room again.
local function Reshape()
	for _, room in pairs(built) do
		if room.first then room.first:Refresh() end
	end
	if Shy.Hub.Grew then Shy.Hub.Grew() end
end

local function First(page, cut)
	local width = page.width
	local room = built[page]
	local f = CreateFrame("Frame", nil, page)
	f:SetSize(width, 1)
	room.first = f
	-- Laid out: the choice, as before.
	f.choose = Keys.Panel(f, width, nil, "choose", cut)
	f.choose:SetPoint("TOPLEFT")
	-- Not set up: the question, made as it is first needed. Its plan starts at No every time it comes back.
	local plan = { keys = {} }
	f.plan = plan
	local function Fresh()
		plan.keys = { pick = "skip", was = Held() }
	end
	local function Yes() return plan.keys.pick == "shy" or plan.keys.pick == "own" end
	local function Walk()
		if f.walk then return end
		local w = CreateFrame("Frame", nil, f)
		w.moveHead = Caption(w, Keys.WALK[1].title, width)
		w.moveHead:SetPoint("TOPLEFT")
		w.move = Keys.Movement(w, width)
		w.move:SetPoint("TOPLEFT", w.moveHead, "BOTTOMLEFT", 0, -ROOMED.UNDER)
		w.changesHead = Caption(w, Keys.WALK[2].title, width)
		w.changesHead:SetPoint("TOPLEFT", w.move, "BOTTOMLEFT", 0, -ROOMED.GAP)
		w.changes = Keys.Panel(w, width, plan, "changes")
		w.changes:SetPoint("TOPLEFT", w.changesHead, "BOTTOMLEFT", 0, -ROOMED.UNDER)
		-- The one press that sets them up: what setup's own button does for your keys.
		w.go = UI.Button(w, HOTVIEW.picks.shy.act, ROOMED.BUTTON, function()
			if InCombatLockdown() then
				Shy.core:Print("you can change your keys once the fight is over.")
				return
			end
			local ok, err = pcall(Keys.STEP.Run, plan)
			if not ok then geterrorhandler()(err) end
			local mine = Keys.Mine()
			if mine and Keys.Has(mine.addon) then mine.addon:Print("your keys are set up now, hotkeys and all.") end
			Reshape()
		end)
		w.go:SetPrimary(true)
		w.go:SetPoint("TOPLEFT", w.changes, "BOTTOMLEFT", 0, -ROOMED.GAP)
		w.hint = UI.Text(w, "Nothing changes until you press it.", UI.TYPE.note, false, C.dim)
		w.hint:SetPoint("LEFT", w.go, "RIGHT", ROOMED.LINE, 0)
		function w:Refresh()
			self.move:Refresh()
			self.changes:Refresh()
			local says = Hot.Says("shy", plan)
			self.go:SetUsable(not says.block, says.block or nil)
			local tall = self.moveHead:GetHeight() + ROOMED.UNDER + self.move:GetHeight() + ROOMED.GAP
				+ self.changesHead:GetHeight() + ROOMED.UNDER
				+ self.changes:GetHeight() + ROOMED.GAP + self.go:GetHeight()
			self:SetSize(width, tall)
		end
		-- (a pick there makes its part taller or shorter: the room is measured again)
		local function Again()
			if f:IsVisible() then f:Refresh() Shy.Hub.Grew() end
		end
		w.changes.resized = Again
		w.move:HookScript("OnSizeChanged", Again)
		f.walk = w
	end
	local function Question()
		if f.ask then return end
		Fresh()
		f.ask = Keys.Ask(f, width, plan, nil, { saves = HOTVIEW.picks.shy.act, answered = function(yes)
			-- (No after Yes: Keys.Ask put back what the walk picked)
			if yes and Keys.Mine() then Walk() end
			f:Refresh()
			Shy.Hub.Grew()
		end })
		f.ask:SetPoint("TOPLEFT")
	end
	function f:Refresh(kept)
		-- (the gamepad drawn: its own choice stands here whatever the keyboard is, and no question is asked)
		local laid = Laid() or Keys.Viewing() == "pad"
		if laid ~= self.laid then
			self.laid = laid
			-- (come back to the question: No again, whatever was answered before)
			if not laid and self.ask then Fresh() end
		end
		self.choose:SetShown(laid)
		if self.ask then self.ask:SetShown(not laid) end
		local walking = not laid and Yes() and Keys.Mine() ~= nil
		if walking then Walk() end
		if self.walk then self.walk:SetShown(walking) end
		local tall
		if laid then
			if cut and Shy.HubTurn then Shy.HubTurn() end
			self.choose:Refresh(kept)
			tall = self.choose:GetHeight()
		else
			Question()
			if cut and Shy.HubTurn then Shy.HubTurn() end
			self.ask:Refresh(kept)
			tall = self.ask:GetHeight()
			if walking then
				self.walk:ClearAllPoints()
				self.walk:SetPoint("TOPLEFT", self.ask, "BOTTOMLEFT", 0, -ROOMED.GAP)
				if cut and Shy.HubTurn then Shy.HubTurn() end
				self.walk:Refresh()
				tall = tall + ROOMED.GAP + self.walk:GetHeight()
			end
		end
		self:SetSize(width, math.max(1, tall))
		-- The room's other parts: only for keys that are laid out.
		for _, piece in ipairs(room.rest) do piece:SetShown(laid) end
	end
	-- Left without pressing the button: nothing was set, and what the walk picked goes back.
	f:HookScript("OnHide", function()
		if Laid() or Keys.Viewing() == "pad" or not Yes() then return end
		Restore(plan.keys.was)
		Fresh()
		if f.ask then f.ask:Refresh() end
	end)
	if not cut then f:Refresh() end
	return f
end
ROOM_PARTS[1].build = First

for i, def in ipairs(ROOM_PARTS) do
	Shy.HubSection("keys", function(page, top)
		built[page] = built[page] or { rest = {} }
		local head = Shy.HubHead(page, top, def.ask, def.lead, def.label)
		-- (cut: made in the window's turns, it may stop between its parts: Shy.HubTurn)
		local piece = def.build(page, true)
		piece:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
		if Shy.HubSized then Shy.HubSized(piece) end
		if i > 1 then
			local rest = built[page].rest
			rest[#rest + 1], rest[#rest + 2] = head, piece
			local shown = Laid() or Keys.Viewing() == "pad"
			head:SetShown(shown)
			piece:SetShown(shown)
		end
		-- (read again as the room shows: kept as drawn while nothing it shows has moved)
		return piece, function() piece:Refresh(true) end
	end, def.order)
end
-- (Laid out or put back from anywhere, or the gamepad drawn or let go: the room follows.)
Shy:On("SHY_KEYS_MODE", function() C_Timer.After(0, Reshape) end)
Shy:On("SHY_KEYS_SCHEME", function() C_Timer.After(0, Reshape) end)
