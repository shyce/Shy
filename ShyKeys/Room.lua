-- The Keys room in the /shy window, and the keys pages in setup.
--
-- Changing hotkeys is opt-in. Both places ask first, "No" is the default answer, and nothing changes until you press
-- the button at the end. Whatever you had is saved and can be put back.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local BindingCalled, C, Drawn, EMPTY = ns.BindingCalled, ns.C, ns.Drawn, ns.EMPTY
local HOTVIEW, Hot = ns.HOTVIEW, ns.Hot
local Scheme, Several, Theme = ns.Scheme, ns.Several, ns.Theme

---------------------------------------------------------------------------
-- The Keys room's sections
---------------------------------------------------------------------------

-- The width of a page in the /shy window.
Keys.WIDE = 676

-- True if your class's keys are set up on the keyboard.
local function Laid()
	local mine = Keys.Mine()
	return mine ~= nil and Keys.Has(mine.addon) == true
end

-- The short status next to "Keys" in the menus, like "WASD, set up". The text is kept, because this is asked often.
local briefed = {}
local function Brief()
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

-- The sections, from top to bottom. The first two decide what the others show. The end of this file adds them to the
-- window and replaces the first one's build.
local ROOM_PARTS = {
	{ label = "How they work", ask = "How your keys work", order = 10,
		lead = "Set them up for your class, keep your own hotkeys, or leave them alone. Pick one, then press the button under them.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "choose", cut) end },
	{ label = "How you play", ask = "How do you play?", order = 20,
		lead = "Your keys are laid out around the hand you move with. A gamepad gets a different layout.",
		build = function(page, cut) return Keys.Movement(page, page.width, nil, cut) end },
	{ label = "What changes", ask = "What changes", order = 30,
		lead = "Here's every key that changes, and where its old job goes.",
		build = function(page, cut)
			local panel = Keys.Panel(page, page.width, nil, "changes", cut)
			-- The list can be long, so its Save button stays at the bottom of the window.
			panel.hot.foot = function(bar) Shy.HubFoot(page, bar) end
			return panel
		end },
	{ label = "Level by level", ask = "Your keys, level by level", order = 40,
		lead = "Drag the level to see what comes when. Point at a key to see what it does.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "board", cut) end },
	{ label = "How to play", ask = "How to play", order = 50,
		lead = "What to press and when, at the level the keys show.",
		build = function(page, cut)
			-- The room calls Show() on each section's frame, but the guide's Show draws it at a level. So it needs a
			-- frame around it.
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

Shy.HubBrief("keys", Brief, true)
do
	local function Stale() if Shy.HubBriefStale then Shy.HubBriefStale("keys") end end
	for _, event in ipairs({ "SHY_KEYS_MODE", "SHY_KEYS_SCHEME" }) do Shy:On(event, Stale) end
	local bindings = CreateFrame("Frame")
	bindings:RegisterEvent("UPDATE_BINDINGS")
	bindings:SetScript("OnEvent", Stale)
end

-- The slow parts are prepared while the /shy window is open, a few ms per frame, so the room opens at once. Keys.Story
-- works out every level, so it runs in a coroutine that pauses at ns.Pause. If anything it depends on changes in the
-- meantime, it starts over.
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
-- After that, the window builds the room itself ahead of time.
if Shy.HubAhead then Shy.HubAhead("keys") end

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

-- Everything in one column: how you play, your keys and how to play. With setup's plan, how to play is left out.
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
	panel.resized = function()
		f:Refresh()
		if plan and Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
	end
	f:SetScript("OnShow", function(self) self:Refresh(true) end)
	return f
end

---------------------------------------------------------------------------
-- The question: do you want your keys set up?
---------------------------------------------------------------------------

local Picks, Unpick = Hot.Picks, Hot.Unpick
local Settle = Hot.Settle
-- Picks are noted the moment you make them. Held copies them, so Restore can undo them if you say No or close the
-- window without finishing.
local function Held()
	local held = Picks()
	held.move = Keys.Scheme()
	return held
end
local function Restore(was)
	Unpick(was)
	if was.move and was.move ~= Keys.Scheme() then Keys.SetScheme(was.move) end
end
-- Your keys use action bars 2 to 5. These are the ones that are off and would be turned on.
local BAR_NAMES = { { "bar2", "a second row" }, { "bar3", "a third row" }, { "bar4", "the right side bar" },
	{ "bar5", "the left side bar" } }
local function MissingBars()
	local off = {}
	for _, bar in ipairs(BAR_NAMES) do
		if not Shy.Bars.On(bar[1]) then off[#off + 1] = bar[2] end
	end
	return off
end
-- The same as a number, one bit for each bar that's off, so checking it makes no garbage.
local function BarsOff()
	local mask, bit = 0, 1
	for _, bar in ipairs(BAR_NAMES) do
		if not Shy.Bars.On(bar[1]) then mask = mask + bit end
		bit = bit * 2
	end
	return mask
end
-- Returns "a, b and c".
local function Listed(names)
	return #names == 1 and names[1] or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names])
end

-- Sizes and texts for Keys.Ask, below.
local ASK = {
	width = 700,             -- the widest the page gets
	gap = 14,
	gutter = 40, mid = 21,   -- where the text starts, and the middle of the signs to its left
	foot = 8,
	named = 3,               -- how many moved keys are named before "and N more"
	band = { pad = 11, bar = 3, sign = 22, lines = 4, wash = 0.26, fade = 0.05 },
	row = { sign = 14, lines = 2, apart = 9 },
	button = { pad = 28, least = 120, apart = 10, tall = 24, under = 10 },
	ALERT = Shy.MEDIA .. "GlyphAlert",
	seen = "Nothing changes unless you say Yes, and you see every change first.",
	none = "Your key binds, macros and bars stay exactly as they are.",
	no = "No, leave my keys alone", yes = "Yes, show me what changes",
	keep = "Yes, keep my keys", back = "No, put it all back",
	picks = { skip = 1, shy = 2, own = 3, off = 4 },   -- each answer as a number, for the redraw check
}
-- The rows shown when your keys are already set up.
ASK.kept = {
	{ glyph = "check", tone = C.good, head = "Yes keeps your keys",
		sub = "They stay as they are. You can look through them and change any key." },
	{ glyph = ASK.ALERT, tone = C.bad, head = "No puts everything back",
		sub = "Every button, hotkey and macro goes back to how you had it before your keys were set up." },
}
Keys.QUESTION = "Want your keys set up for you as you level?"
Keys.CHANGE = "Your keys are set up. Keep them?"

-- Returns what Yes would do to this character, as rows of { glyph, head, sub, tone }. The second result is true if
-- there's no room for the macros, so the keys can't be set up yet.
local function Facts(plan)
	local rows = {}
	local mine = Keys.Mine()
	if not mine then return rows, false end
	local function Row(glyph, head, sub, tone) rows[#rows + 1] = { glyph = glyph, head = head, sub = sub, tone = tone } end
	-- With the gamepad picked, nothing on the keyboard changes, so only the gamepad is mentioned.
	if plan and plan.keys and plan.keys.pad then
		Row("action", "Your class goes on your gamepad's buttons", "Pages 1 and 2. Your key binds and hotkeys don't change.")
		local _, rows2 = Keys.Displaces(mine.addon, mine.jobs, mine.opts, "pad")
		local n = #(rows2 or EMPTY)
		Row("note", n == 0 and "Nothing of yours is in the way" or n == 1 and "1 button of yours moves" or ("%d buttons of yours move"):format(n),
			"If a new button already does the same thing, yours is removed. The rest move to page 3.")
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
	local function Back() Row("back", "Your old setup is saved", "One click in /shy keys puts it all back.", C.good) end
	-- Key binds. moves: keys most people rely on, named with their new key. sides: the turn keys that become strafe.
	-- shifted: how many movement keys change, if you picked another way to move.
	local says = Hot.Says("shy", plan)
	local moves, sides, shifted = {}, {}, 0
	for _, entry in ipairs(Hot.Yours(mine.opts)) do
		if not entry.kept and entry.must and entry.home then
			moves[#moves + 1] = ("%s to %s"):format(BindingCalled(entry.from), Keys.Key(entry.home))
		elseif entry.steer and not entry.kept then
			sides[#sides + 1] = Keys.Key(entry.key)
		end
		if entry.move and not entry.steer and not entry.kept then shifted = shifted + 1 end
	end
	local n = says.changes
	Row("key", n == 0 and "None of your key binds change" or ("%d of your key binds %s"):format(n, n == 1 and "changes" or "change"),
		#moves > 0 and ("%s That moves %s."):format(rule, Several(moves, ASK.named)) or rule)
	-- Movement.
	local way = Scheme()
	local turn = #sides > 0 and ("%s. Hold the right mouse button to turn. "):format(Hot.Strafing(sides)) or ""
	local picks = ("Yes lets you pick %s or %s first."):format(Keys.SCHEMES.wasd.name, Keys.SCHEMES.asdf.name)
	if shifted > 0 then
		Row("go", ("Your movement keys change to %s"):format(way.name), turn .. picks)
	elseif #sides > 0 then
		Row("go", Hot.Strafing(sides), "Hold the right mouse button to turn. " .. picks)
	else
		Row("go", ("You keep moving with %s"):format(way.name), "None of your movement keys change. " .. picks)
	end
	-- Action bars.
	local moved = Keys.Displaces(mine.addon, mine.jobs, mine.opts)
	Row("action", bars, "Your abilities go on their buttons, on three rows and both side bars."
		.. (#moved == 1 and " One button of your own moves to a free one." or #moved > 1 and (" %d buttons of your own move to free ones."):format(#moved) or ""))
	-- Macros. spill: how many become account macros because the character's macro slots are full.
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

-- What a "shy" or "own" pick does to your keys, in a few words. laid: they're set up already (the gamepad's, with
-- keys.pad).
local function Outcome(keys, laid)
	if keys.pad then return laid and "Your gamepad stays set up" or "Your gamepad is set up" end
	-- stands: the pick is already in use. "shy" also needs its hotkeys bound, because with character-specific key
	-- bindings the layout can be set up without them.
	local stands = laid and keys.pick == Keys.Mode() and (keys.pick ~= "shy" or Hot.On())
	if keys.pick == "shy" then return stands and "Your keys stay set up" or "Your keys are set up, hotkeys and all" end
	return stands and "Your abilities stay on your own hotkeys" or "Your abilities go on your own hotkeys"
end

-- The question page: a red warning, what Yes would do, and the two answers. If your keys are already set up, it asks
-- whether to keep them, without the warning.
-- No is the default if they aren't set up, and Yes (keep them) if they are. Yes only leads to the pages that show
-- every change. Nothing is done until the button at the end is pressed.
-- own: only in the Keys room. own.answered(yes) is called instead of moving setup to its next page. own.saves is the
-- label of the room's button.
function Keys.Ask(parent, width, plan, room, own)
	local answered = own and own.answered
	local function Saves() return own and own.saves or Keys.Saves() end
	local f = CreateFrame("Frame", nil, parent)
	f.room = room or 400
	f:SetSize(width, f.room)
	local wide = math.min(width, ASK.width)
	local B, R, K = ASK.band, ASK.row, ASK.button
	-- The red warning.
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
		-- Lined up with the first line, because the text can wrap.
		row.sign:SetPoint("CENTER", row.head, "TOPLEFT", ASK.mid - ASK.gutter, -UI.TYPE.label / 2 - 1)
		f.rows[i] = row
		return row
	end
	local function Answer(yes)
		plan.keys = plan.keys or {}
		plan.keys.asked = true
		if yes then
			-- Keep an earlier "shy" or "own" pick. After "off" or "skip", Yes means the mode in use, or "shy".
			local pick = plan.keys.pick
			if pick ~= "shy" and pick ~= "own" then
				local mine = Keys.Mine()
				plan.keys.pick = mine and Keys.Has(mine.addon) and Keys.Mode() or "shy"
			end
			f:Refresh()
			if answered then answered(true)
			elseif Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end
		else
			-- No after a Yes also undoes what you picked on the pages after it. If your keys are set up, No means "off":
			-- put everything back when you save. Otherwise it's "skip": leave everything alone.
			if plan.keys.pick ~= "skip" and plan.keys.was then Restore(plan.keys.was) end
			local mine = Keys.Mine()
			local on = plan.keys.pad and mine ~= nil and Keys.Has(mine.addon, "pad") or (not plan.keys.pad and Laid())
			plan.keys.pick = on and "off" or "skip"
			f:Refresh()
			if answered then answered(false)
			elseif Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end   -- removes the pages that followed Yes
		end
	end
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
	for _, b in ipairs({ f.yes, f.no }) do UI.KeyWords(b, Fits) end   -- also refits when the font changes
	if Shy.HubTurn then Shy.HubTurn() end
	-- Stacks everything from the top, using the height of the wrapped text.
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
	-- kept: true when nothing was pressed. It then only redraws if something it shows has changed.
	function f:Refresh(kept)
		local keys = plan.keys or {}
		local pick = keys.pick
		local mine = Keys.Mine()
		-- laid: whether the one picked, keyboard or gamepad, is set up.
		local laid = Laid()
		if keys.pad then laid = mine ~= nil and Keys.Has(mine.addon, "pad") end
		if not kept then
			self.drawn = nil
		elseif Drawn(self, (laid and 1 or 0) + (keys.pad and 2 or 0) + (mine and 4 or 0) + (ASK.picks[pick] or 0) * 8
			+ BarsOff() * 64, true) then
			return
		end
		-- Not set up: No, unless you said Yes. Set up: Yes (keep them), unless you said No.
		local no = pick == "off" or (not laid and (pick == "skip" or pick == nil))
		local yes = not no
		-- The answer that changes nothing comes first. Only that one is ever filled in.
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
		-- We have no keys for some classes. Then there's nothing to answer.
		local none = mine == nil
		self.yes:SetShown(not none)
		self.no:SetShown(not none)
		band:SetShown(not laid and not none)
		self.question:SetText(laid and Keys.CHANGE or none and Keys.NoneSaid() or Keys.QUESTION)
		local rows, blocked = ASK.kept, false
		if not laid then rows, blocked = Facts(plan) end
		for i, fact in ipairs(rows) do
			local existed = self.rows[i] ~= nil
			local row = RowAt(i)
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
		-- The line under the buttons says what the picked answer does. It's red when it puts everything back.
		local answer
		if laid and no and keys.pad then
			answer = ("When you press %s, every gamepad button goes back to how you had it."):format(Saves())
		elseif laid and no then
			answer = ("When you press %s, every button, hotkey and macro goes back to how you had it before your keys were set up."):format(Saves())
		elseif laid and (pick == "skip" or pick == nil) then
			answer = "Your keys are set up (" .. Scheme().name .. "). They stay exactly as they are."
		elseif laid then
			answer = ("%s. Press Yes again to look through them."):format(Outcome(keys, laid))
		elseif none then
			answer = ASK.none
		elseif no then
			answer = "Your keys aren't set up. " .. ASK.none
		elseif blocked then
			answer = "Your keys can't be set up until there's room for their macros."
		else
			answer = ("%s. Nothing changes until you press %s."):format(Outcome(keys, laid), Saves())
		end
		self.answer:SetText(answer)
		local alarm = laid and no
		if self.alarm ~= alarm then
			self.alarm = alarm
			Theme.Ink(self.answer, alarm and C.bad or C.text)
		end
		self:Fit()
	end
	-- Another font wraps differently, so redraw the next time it's shown.
	Shy:On("SHY_FONT", function() f.drawn = nil end)
	f:Refresh()
	return f
end

---------------------------------------------------------------------------
-- Setup's pages
---------------------------------------------------------------------------

-- plan.keys.pick is your answer in setup:
--   "skip"  leave everything alone (the default, every time)
--   "shy"   set up for you
--   "own"   abilities go on the hotkeys you already have
--   "off"   put everything back
-- plan.keys.pad means the answer is about the gamepad. plan.keys.was is what Restore needs to undo your picks.

-- Saved per character. asked: true once setup's keys question was answered.
local function Book()
	ShyKeysCharDB = ShyKeysCharDB or {}
	return ShyKeysCharDB
end

-- Keys laid out by setup follow your talents, unless you said otherwise.
local function Follows(mine)
	if mine.addon.db.keysFollow == nil then mine.addon.db.keysFollow = true end
end

Keys.STEP = {
	id = "keys", order = 23.5, title = "Your keys", guided = true,
	ask = "Your keys", lead = "",
	-- Whether the Keys.WALK pages follow this one.
	walks = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		return pick ~= nil and pick ~= "skip" and pick ~= "off" and Keys.Mine() ~= nil
	end,
	brief = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		-- No leaves your keys as they are, so show what they are.
		if pick == "skip" then return Laid() and Brief() or "Not set up" end
		if pick == "off" then return Laid() and "Put back as you had them" or "Not set up" end
		if not Keys.Mine() then return "Not set up" end
		if plan.keys.pad then return Keys.SCHEMES.pad.name .. ", set up" end
		if not HOTVIEW.picks[pick] then return Brief() end
		return Scheme().name .. ", " .. HOTVIEW.picks[pick].brief
	end,
	-- Always starts at No, even if you picked Everything in setup. In gamepad mode the question is about the gamepad.
	Plan = function(plan)
		local pad = Shy.PadScreen ~= nil and Shy.PadScreen.On() and Keys.PadReady() or nil
		plan.keys = { pick = "skip", was = Held(), pad = pad }
	end,
	-- Setup calls these to undo your picks if the window closes before you finish.
	Worn = Held,
	PutBack = Restore,
	Build = function(parent, width, plan, room) return Keys.Ask(parent, width, plan, room) end,
	-- Applies your answer. Returns false because no reload is needed.
	Run = function(plan)
		local mine = Keys.Mine()
		local pick = plan.keys and plan.keys.pick
		if pick == "skip" and plan.keys.was then Restore(plan.keys.was) end
		if pick then Book().asked = true end
		if not mine or not pick or pick == "skip" then return false end
		-- The gamepad's answer must never touch the keyboard.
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
		Settle(plan.keys.was)    -- applies what you picked key by key
		local laid = Keys.Has(mine.addon)
		if pick == "off" then
			if laid then Keys.Unlay(mine.addon, "keys") end
			return false
		end
		Keys.SetMode(pick)       -- also switches keys that are already set up
		if not laid or Keys.Old(mine.addon) then
			local result = Keys.Lay(mine.addon, mine.jobs, mine.opts)
			if result then mine.waiting = result.waiting end
		end
		if Keys.Has(mine.addon) then Follows(mine) end
		return false
	end,
}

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
-- The two setup pages after Yes, so you see every change before it's made.
Keys.WALK = {
	{ id = "keys.move", order = 23.52, walk = "keys", title = "How you play",
		ask = "How do you play?", lead = "Your keys are laid out around the hand you move with. A gamepad gets a different layout.",
		brief = function(plan) return plan and plan.keys and plan.keys.pad and Keys.SCHEMES.pad.name or Scheme().name end,
		Build = Page(function(parent, width, plan) return Keys.Movement(parent, width, plan) end) },
	{ id = "keys.changes", order = 23.53, walk = "keys", title = "What changes",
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
-- The Keys room before your keys are set up
---------------------------------------------------------------------------

-- Until your keys are set up, the first section asks setup's question (Keys.Ask) and the others are hidden. Yes opens
-- the changes under it (the "walk"), with one button at the end. Once they're set up, the first section is the
-- choice (Keys.Panel "choose") and the others show.
local ROOMED = { GAP = 26, UNDER = 12, BUTTON = 160, LINE = 12 }
local built = setmetatable({}, { __mode = "k" })   -- built[page] = { first = frame, rest = { head, piece, ... } }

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
	f.choose = Keys.Panel(f, width, nil, "choose", cut)
	f.choose:SetPoint("TOPLEFT")
	-- The same kind of plan setup uses, so STEP.Run can apply it. It starts at No every time the question comes back.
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
			if yes and Keys.Mine() then Walk() end
			f:Refresh()
			Shy.Hub.Grew()
		end })
		f.ask:SetPoint("TOPLEFT")
	end
	function f:Refresh(kept)
		-- The gamepad has a separate choice and warning, so this question is skipped for it.
		local laid = Laid() or Keys.Viewing() == "pad"
		if laid ~= self.laid then
			self.laid = laid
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
		for _, piece in ipairs(room.rest) do piece:SetShown(laid) end
	end
	-- Leaving without pressing the button undoes your picks.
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
		local piece = def.build(page, true)   -- true: may pause between pieces (see cut in Keys.Panel)
		piece:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
		if Shy.HubSized then Shy.HubSized(piece) end
		if i > 1 then
			local rest = built[page].rest
			rest[#rest + 1], rest[#rest + 2] = head, piece
			local shown = Laid() or Keys.Viewing() == "pad"
			head:SetShown(shown)
			piece:SetShown(shown)
		end
		-- The window calls the second result each time the room is shown.
		return piece, function() piece:Refresh(true) end
	end, def.order)
end
-- Wait a frame, so whatever fired the event has finished first.
Shy:On("SHY_KEYS_MODE", function() C_Timer.After(0, Reshape) end)
Shy:On("SHY_KEYS_SCHEME", function() C_Timer.After(0, Reshape) end)
