-- ShyKeys: The controls: your keys drawn as the hand finds them, at any level
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local BindingCalled, Button, EMPTY, FORM_KEYS = ns.BindingCalled, ns.Button, ns.EMPTY, ns.FORM_KEYS
local Follow, HOT, Hot, ICON = ns.Follow, ns.HOT, ns.Hot, ns.ICON
local Mine, Pick, Scheme, Slots = ns.Mine, ns.Pick, ns.Scheme, ns.Slots
local Turn, waiting = ns.Turn, ns.waiting

---------------------------------------------------------------------------
-- The controls: your keys drawn as the hand finds them, at any level
---------------------------------------------------------------------------

-- Whether a piece already shows this very state (a window shows it, the room refreshes it, the window refreshes its
-- page: one drawing). Anything that changes what it shows (keys laid out or put back, how you move, your bars, the
-- level, your level) makes the next call draw again.
-- kept: a piece shown again or told the level, with nothing pressed: it stands as drawn while none of that moved.
-- Otherwise (a press, a pick) it is drawn again, once a frame, and every other piece draws again at its next look:
-- a pick may change what it shows without any of the rest moving.
local touched = 0
local function Drawn(piece, what, kept)
	if not kept then touched = touched + 1 end
	local at, gen, look, scheme, bars, level = GetTime(), Keys.gen, Keys.look, Keys.Viewing(), Keys.bars, UnitLevel("player")
	local drawn = piece.drawn
	if drawn and drawn.gen == gen and drawn.look == look and drawn.scheme == scheme and drawn.bars == bars
		and drawn.level == level and drawn.what == what and (drawn.at == at or (kept and drawn.touched == touched)) then
		return true
	end
	if not drawn then
		drawn = {}
		piece.drawn = drawn
	end
	drawn.at, drawn.gen, drawn.look, drawn.scheme, drawn.what = at, gen, look, scheme, what
	drawn.bars, drawn.level, drawn.touched = bars, level, touched
end

local C = UI.colors
local Theme = Shy.Theme
local CAPROW = 24               -- a button's height

-- The words on the button that ends setup: a character set up before saves changes, a new one starts playing.
function Keys.Saves()
	local setup = Shy.Setup
	return setup and setup.Done and setup.Done() and "Save changes" or "Start playing"
end
local GAP = 8

-- Two hands on a keyboard: the plain keys on the left, the same keys with Shift on the right, each the board
-- as a hand meets it (the rows stepped in as a keyboard's are, in caps) with the mouse's side keys past it.
local BOARD = {
	{ x = 0, keys = { "1", "2", "3", "4", "5" } },
	{ x = 0.5, keys = { "Q", "W", "E", "R", "T" } },
	{ x = 0.75, keys = { "A", "S", "D", "F", "G" } },
	{ x = 1.25, keys = { "Z", "X", "C", "V", "B" } },
}
local MOUSE = { { key = "BUTTON4", row = 2 }, { key = "BUTTON5", row = 3 } }
local VIEW = {
	span = 7.5,              -- a hand's width, in caps: the board's widest row and the mouse's keys past it
	mouse = 6.5,             -- where the mouse's keys stand, in caps from the hand's left
	apart = 28,              -- between the hands
	inner = 3,               -- between two caps
	tall = 1.24,             -- a cap's height to its width
	most = 54,               -- the widest a cap's step grows, however wide the room flows
	label = UI.TYPE.small,              -- the key's letter on its cap
	name = UI.TYPE.tiny,                -- the macro's name along its foot
	caption = 18,            -- the words over each hand
	turns = 3,               -- what changes at a level: rows a column
	turnRow = 32,
	ruler = 38,              -- the level's slider
	arrow = 24,              -- the buttons either side of it
	notch = { 2, 5 },        -- a mark under the slider where something changes
	mark = 5,                -- a cap's corner mark: a key of yours that changes
}

-- A key as its cap says it: "Q", "4", "M4".
local function Cap(key)
	return (key:gsub("^SHIFT%-", ""):gsub("^BUTTON(%d)", "M%1"))
end

-- One cap: the family's keyed plate, the key's letter at its corner, the ability in a slot, the macro's name
-- along its foot. Made ahead a few a frame while the /shy window is open (Keys.Ahead), kept by the size of its slot
-- until a board takes it; a board finding none makes its own.
local AHEAD = { now = 2, turn = 2 }   -- ms of making caps: as a board is made, then a frame
local spare, apart = {}, CreateFrame("Frame")   -- slot size -> caps made ahead; where they wait, out of sight
apart:Hide()
local function SlotOf(size) return Shy.Slot.SIZES[size >= 40 and "compact" or "small"] end
local function MakeCap(parent, slot, size)
	local cap = CreateFrame("Button", nil, parent)
	cap:SetSize(size, math.floor(size * VIEW.tall))   -- (sized before it is dressed: dressed once)
	UI.KeyPlate(cap)
	cap:EnableMouse(true)
	cap.letter = UI.Text(cap, "", VIEW.label, true, C.dim)
	cap.letter:SetPoint("TOPLEFT", 4, -3)
	cap.well = CreateFrame("Frame", nil, cap)
	cap.well:SetSize(slot, slot)
	cap.well:SetPoint("TOP", 0, -(VIEW.label + 3))
	cap.icon = cap.well:CreateTexture(nil, "ARTWORK")
	cap.icon:SetAllPoints()
	cap.slot = Shy.Slot.New(cap.well, { icon = cap.icon, size = slot, hover = false })
	cap.soon = UI.Text(cap.well, "", UI.TYPE.body, true, C.dim)
	cap.soon:SetPoint("CENTER")
	cap.name = UI.Text(cap, "", VIEW.name)
	cap.name:SetPoint("BOTTOM", 0, 3)
	cap.name:SetJustifyH("CENTER")
	cap.name:SetWordWrap(false)
	-- (a key of yours that does something now and gets a button of its own: marked, said on its hover)
	cap.mark = cap:CreateTexture(nil, "OVERLAY")
	cap.mark:SetSize(VIEW.mark, VIEW.mark)
	cap.mark:SetPoint("TOPRIGHT", -4, -5)
	cap.mark:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(cap.mark, C.alert, 1)
	cap.mark:Hide()
	return cap
end
-- (kept by their size: a plate sized again is dressed again, the whole of its art)
local function NewCap(parent, size, high)
	local kept = spare[size]
	local cap = kept and kept[#kept]
	if cap then
		kept[#kept] = nil
		cap:SetParent(parent)
		cap:ClearAllPoints()
	else
		cap = MakeCap(parent, SlotOf(size), size)
	end
	cap:SetSize(size, high)
	cap.name:SetWidth(size - 4)
	return cap
end

-- The caps a board `width` wide holds, made ahead until `deadline` (debugprofilestop's): true once they are all
-- there. (A cap of every key on both hands: the board's rows and the mouse's keys, twice.)
local function Unit(width) return math.min(VIEW.most, math.floor((width - VIEW.apart) / (2 * VIEW.span))) end
function Keys.Ahead(width, deadline)
	local size = Unit(width) - VIEW.inner
	local kept = spare[size] or {}
	spare[size] = kept
	local want = #MOUSE
	for _, line in ipairs(BOARD) do want = want + #line.keys end
	while #kept < 2 * want do
		if debugprofilestop() > deadline then return false end
		kept[#kept + 1] = MakeCap(apart, SlotOf(size), size)
	end
	return true
end

-- What changes at a level, a row: the key on its plate (as wide as its words), the ability's picture, its name,
-- what is new under it. Made ahead as the caps are (Keys.AheadTurns), sized for its column as it is taken.
local TURN = { plate = 54, spare = {} }
local function MakeTurn(parent)
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(VIEW.turnRow)
	row.plate = CreateFrame("Button", nil, row)
	row.plate:SetHeight(20)
	row.plate:SetPoint("RIGHT", row, "LEFT", TURN.plate, 0)
	UI.KeyPlate(row.plate)
	row.key = UI.Text(row.plate, "", UI.TYPE.note, true, C.head)
	row.key:SetPoint("CENTER")
	row.well = CreateFrame("Frame", nil, row)
	row.well:SetSize(Shy.Slot.SIZES.small, Shy.Slot.SIZES.small)
	row.well:SetPoint("LEFT", TURN.plate + 8, 0)
	row.icon = row.well:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.slot = Shy.Slot.New(row.well, { icon = row.icon, size = Shy.Slot.SIZES.small, hover = false })
	row.title = UI.Text(row, "", UI.TYPE.label)
	row.title:SetPoint("TOPLEFT", row.well, "TOPRIGHT", 8, 1)
	row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -2)
	for _, text in ipairs({ row.title, row.sub }) do text:SetWordWrap(false) end
	return row
end
local function TakeTurn(parent, column)
	local spare = TURN.spare
	local row = spare[#spare]
	if row then
		spare[#spare] = nil
		row:SetParent(parent)
	else
		row = MakeTurn(parent)
	end
	row:SetWidth(column)
	for _, text in ipairs({ row.title, row.sub }) do text:SetWidth(column - TURN.plate - 8 - Shy.Slot.SIZES.small - 8) end
	return row
end
function Keys.AheadTurns(deadline)
	while #TURN.spare < 2 * VIEW.turns do
		if debugprofilestop() > deadline then return false end
		TURN.spare[#TURN.spare + 1] = MakeTurn(apart)
	end
	return true
end

-- A step of the keys' page: its number on a key's plate, what it is, and under it one sentence that guides; at
-- the right, beside the title, a few words (how many keys change).
--   Hot.StepHead(parent, n, width) -> f: f.title, f.say, f.side; f:Fit() sizes it to what it says (-> its height)
function Hot.StepHead(parent, n, width)
	local f = CreateFrame("Frame", nil, parent)
	f.plate = CreateFrame("Button", nil, f)
	f.plate:SetSize(HOT.step, HOT.step)
	f.plate:SetPoint("TOPLEFT")
	UI.KeyPlate(f.plate)
	f.number = UI.Text(f.plate, tostring(n), UI.TYPE.body, true, C.head)
	Shy.Theme.Centre(f.number, f.plate)
	f.title = UI.Text(f, "", UI.TYPE.card, true, C.head)
	f.title:SetPoint("LEFT", f.plate, "RIGHT", HOT.stepGap, 0)
	f.side = UI.Text(f, "", UI.TYPE.note, true, C.dim)
	f.side:SetPoint("RIGHT", f, "TOPRIGHT", 0, -HOT.step / 2)
	f.side:SetJustifyH("RIGHT")
	f.say = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	f.say:SetPoint("TOPLEFT", f.plate, "BOTTOMRIGHT", HOT.stepGap, -5)
	f.say:SetWidth(width - HOT.step - HOT.stepGap)
	f.say:SetJustifyH("LEFT")
	f.say:SetWordWrap(true)
	function f:Fit()
		local said = (self.say:GetText() or "") ~= ""
		self:SetSize(width, HOT.step + (said and (5 + math.ceil(self.say:GetStringHeight())) or 0))
		return self:GetHeight()
	end
	f:Fit()
	return f
end

-- More of a list, a click away: its words in the middle of a line between two hairlines, lit under the mouse.
--   Hot.More(parent, width, onClick) -> b: b:Set(words) (nil or "": hidden); b.text
HOT.moreTall = 24
function Hot.More(parent, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, HOT.moreTall)
	b.text = UI.Text(b, "", UI.TYPE.note, true, C.good)
	b.text:SetPoint("CENTER")
	b.left = b:CreateTexture(nil, "ARTWORK")
	b.right = b:CreateTexture(nil, "ARTWORK")
	for _, rule in ipairs({ b.left, b.right }) do
		Theme.Paint(rule, C.border, Shy.UI.RULE.line)
		rule:SetHeight(1)
	end
	b.left:SetPoint("LEFT")
	b.left:SetPoint("RIGHT", b.text, "LEFT", -12, 0)
	b.right:SetPoint("LEFT", b.text, "RIGHT", 12, 0)
	b.right:SetPoint("RIGHT")
	b:SetScript("OnClick", function() onClick() end)
	b:SetScript("OnEnter", function(self)
		Theme.Ink(self.text, C.head)
		for _, rule in ipairs({ self.left, self.right }) do Theme.Paint(rule, C.good, 0.6) end
	end)
	b:SetScript("OnLeave", function(self)
		Theme.Ink(self.text, C.good)
		for _, rule in ipairs({ self.left, self.right }) do Theme.Paint(rule, C.border, Shy.UI.RULE.line) end
	end)
	function b:Set(words)
		self.text:SetText(words or "")
		if words ~= nil and words ~= "" then self:Show() else self:Hide() end
	end
	b:Set(nil)
	return b
end

-- The keys' controls for this character's class: how things stand, lay them out, put yours back, follow the
-- build; and the keys themselves on two hands at the level the slider picks (yours to start with), what each
-- does then, what comes at that level, and how each key grows on its hover. f:Refresh() says how things stand.
-- With a plan (setup's page) the hotkeys' choice is a pick for Finish (plan.keys.pick: "shy", "own" or "off"),
-- and the two buttons and the build's switch stay in the /shy window.
-- part: one part alone, a page of setup's walk through your keys: "choose" (the three choices and what the lit one
-- means), "changes" (what it changes, key by key) or "board" (your keys on two hands, at any level).
function Keys.Panel(parent, width, plan, part, cut)
	-- (cut: made by the /shy window's room, which may end its turn between two parts)
	local function Cut() if cut then Shy.HubTurn() end end
	local f = CreateFrame("Frame", nil, parent)
	local view = { level = nil }   -- the story, worked out as the panel shows; the level shown
	-- (the keys drawn alone: no step heads, buttons or switch, as none of them would show)
	local lean = part == "board"
	-- Three steps, one under the other: choose, what that changes, your keys. Each says what to do there.
	-- (one part alone has no step heads: the page's own heading says what it is)
	if not part then
		f.step1 = Hot.StepHead(f, 1, width)
		f.step1:SetPoint("TOPLEFT")
		f.step1.title:SetText("Choose how your keys work")
		f.status = f.step1.say
	end
	local function Do(act)
		return function()
			local mine = Keys.Mine()
			if mine then act(mine) end
			f:Refresh()
		end
	end
	-- The choice: set up for you, on your own hotkeys, or everything as it was before; what of yours each changes.
	f.hot = Hot.Panel(f, width, plan, function()
		f:Refresh()
		if f.resized then f.resized() end
	end, part, cut)
	Cut()
	f.part = part
	local third = math.floor((width - 2 * GAP) / 3)
	-- An earlier layout's keys: one press draws your bars as they are now, another the new layout again.
	f.flip = UI.Button(f, "", third - GAP, function()
		view.now = not view.now
		f.drawn = nil
		f:Refresh()
	end)
	f.flip:Hide()
	if lean then
		f.hot:SetPoint("TOPLEFT")
		f.flip:SetPoint("TOPLEFT", f.hot, "BOTTOMLEFT", third + GAP, -12)
	else
		if f.step1 then f.hot:SetPoint("TOPLEFT", f.step1, "BOTTOMLEFT", 0, -12) else f.hot:SetPoint("TOPLEFT") end
		-- One button makes the choice looked at (it says which); beside it, that until then nothing is changed.
		f.lay = UI.Button(f, "", third, function()
			f.hot:Use()
			f:Refresh()
			if f.resized then f.resized() end
		end)
		f.lay:SetPoint("TOPLEFT", f.hot, "BOTTOMLEFT", 0, -12)
		f.hint = UI.Text(f, "", UI.TYPE.note, false, C.dim)
		f.hint:SetPoint("LEFT", f.lay, "RIGHT", GAP + 4, 0)
		f.hint:SetWidth(third - 4)
		f.hint:SetJustifyH("LEFT")
		Cut()
		-- Following your talents, a line of its own under the button, saying what it does (not a part of setting up).
		f.follow = UI.Checkbox(f, "Follow my talents", function()
			local mine = Keys.Mine()
			return mine ~= nil and mine.addon.db.keysFollow == true
		end, function(on)
			local mine = Keys.Mine()
			if not mine then return end
			mine.addon.db.keysFollow = on
			if on then Turn() end
			f:Refresh()
		end)
		f.follow:SetPoint("TOPLEFT", f.lay, "BOTTOMLEFT", 0, -HOT.followGap)
		f.followSay = UI.Text(f, "When you switch to another talent build, your keys are laid out for it.", UI.TYPE.note, false, C.dim)
		f.followSay:SetPoint("LEFT", f.follow, "RIGHT", 12, 0)
		f.flip:SetPoint("LEFT", f.lay, "RIGHT", GAP, 0)
		Cut()
		for _, piece in ipairs({ f.lay, f.hint, f.follow, f.followSay }) do piece:SetShown(plan == nil) end
		-- One part alone: the buttons go too, but under the choices in the /shy window (nothing changes until it is
		-- pressed).
		if part and (plan or part ~= "choose") then
			for _, piece in ipairs({ f.lay, f.hint, f.follow, f.followSay }) do piece:Hide() end
		end
	end

	-- Step 1's sentence and the button: how things stand.  -> who is watched, and whether their keys are laid out
	local function Said(self)
		local mine = Keys.Mine()
		local laid = mine ~= nil and Keys.Has(mine.addon)
		self.hot:Refresh()
		if lean then return mine, laid end
		-- Step 1's sentence: what the choice lit (or under the mouse) gives you, and when it is done.
		local shown, state = self.hot.shown, self.hot:State()
		local done = plan and Keys.Saves() or "the button below"
		if not self.step1 then   -- (one part alone: no step 1 to say it)
		elseif not mine then
			self.status:SetText(Keys.NoneSaid())
		elseif plan == nil and laid and Keys.Old(mine.addon) then
			self.status:SetText("There's a new key layout, shown below. Water and each potion get their own key, your stances, forms or auras are on 1 2 3, and your racials are on Shift + 1 and 2. Your keys stay as they are until you press Update my keys.")
		elseif shown == "shy" and state == "shy" then
			local _, name = nil, nil
			if mine.opts.build then _, name = mine.opts.build() end
			self.status:SetText(("Your keys are set up%s. Each ability lands on its key when you learn it. Move one and it stays where you put it."):format(name and (" for " .. name) or ""))
		elseif shown == "shy" then
			self.status:SetText(("Every ability gets its own key close to your hand, and lands on it when you learn it. Nothing changes until you press %s."):format(done))
		elseif shown == "own" then
			self.status:SetText("Your hotkeys stay as they are, and abilities go on the keys you already use. If a key already does something else, its ability waits.")
		else
			self.status:SetText(state ~= "off" and "Every button and hotkey goes back exactly as you had it."
				or "Everything stays exactly as you have it now.")
		end
		if self.step1 then self.step1:Fit() end
		-- The button: the choice looked at, when it isn't the one in use.
		local pending = self.hot:Pending()
		local block = pending and pending ~= "off" and not laid and self.hot.says and self.hot.says.block
		self.lay:SetLabel(self.hot:Label())
		self.lay:SetPrimary(mine ~= nil and pending ~= nil and not block)
		self.lay:SetUsable(mine ~= nil and pending ~= nil and not block,
			not mine and Keys.NoneSaid() or block or "This is what you use now. Pick another choice to see it first.")
		self.hint:SetText(pending and "Nothing changes until you press it." or "")
		self.follow:Refresh()
		return mine, laid
	end

	-- The choice alone, or what it changes alone: no keys drawn, so none are made. As tall as that part.
	if part == "choose" or part == "changes" then
		local function Fit(self)
			self:SetSize(width, self.hot:GetHeight() + ((plan == nil and part == "choose") and HOT.buttons or 0))
		end
		-- (the gamepad looked at, or picked in setup: its own choice or list in the keyboard's place, made as first needed)
		local function PadShown()
			if not ns.PadChoose then return false end
			if plan then return plan.keys ~= nil and plan.keys.pad == true end
			return Keys.Viewing() == "pad"
		end
		local keyboard = { f.hot, f.lay, f.hint, f.follow, f.followSay }
		function f:Refresh(kept)
			if Drawn(self, nil, kept) then return end
			local pad = PadShown()
			if pad and not self.pad then
				self.pad = part == "choose" and ns.PadChoose(self, width, plan) or ns.PadChanges(self, width, plan)
				self.pad:SetPoint("TOPLEFT")
			end
			if self.pad then self.pad:SetShown(pad) end
			if pad then
				for _, piece in ipairs(keyboard) do piece:Hide() end
				self.pad.foot = self.hot.foot   -- (the window's foot holds its one button, as it holds the keyboard's Save)
				self.pad:Refresh()
				self:SetSize(width, self.pad:GetHeight())
				return
			end
			self.hot:Show()
			for i = 2, #keyboard do keyboard[i]:SetShown(plan == nil and part == "choose") end
			Said(self)
			Fit(self)
		end
		if ns.PadWatch then ns.PadWatch(f) end
		Fit(f)
		f:SetScript("OnShow", function(self)
			if not cut or self.drawn then self:Refresh(true) end
		end)
		Shy:On("SHY_KEYS_SCHEME", function()
			if f:IsVisible() then f:Refresh(true) end
		end)
		return f
	end

	-- The two hands.
	Cut()
	local unit = Unit(width)
	local size = unit - VIEW.inner
	local high = math.floor(size * VIEW.tall)
	local hands = (VIEW.span * unit) * 2 + VIEW.apart
	local board = CreateFrame("Frame", nil, f)
	board:SetSize(hands, VIEW.caption + #BOARD * (high + VIEW.inner))
	if lean then
		f.hot:Hide()   -- (it still says which keys the board is drawn for)
		board:SetPoint("TOP", f, "TOP", 0, 0)
	else
		f.step3 = Hot.StepHead(f, 3, width)
		f.step3:SetPoint("TOPLEFT", plan and f.hot or f.follow, "BOTTOMLEFT", 0, -24)
		board:SetPoint("TOP", f.step3, "BOTTOM", 0, -10)
	end
	board:SetPoint("LEFT", f, "LEFT", math.floor((width - hands) / 2), 0)
	-- Whose hotkeys the keys are drawn for, and whether those are the ones bound now.
	f.whose = UI.Text(board, "", UI.TYPE.note, true, C.head)
	f.whose:SetPoint("TOPRIGHT")
	-- Where each cap stands: made as the board is, a few a frame after it where none were made ahead (Place, below).
	f.caps = {}
	local places = {}
	for side, shift in ipairs({ "", "SHIFT-" }) do
		local left = (side - 1) * (VIEW.span * unit + VIEW.apart)
		local caption = UI.Text(board, side == 1 and "Keys" or "With Shift", UI.TYPE.note, true, C.dim)
		caption:SetPoint("TOPLEFT", left, 0)
		local function Spot(key, x, row)
			places[#places + 1] = { key = key, shift = shift, x = left + math.floor(x * unit), y = -(VIEW.caption + (row - 1) * (high + VIEW.inner)) }
		end
		for row, line in ipairs(BOARD) do
			for i, key in ipairs(line.keys) do Spot(key, line.x + i - 1, row) end
		end
		for _, m in ipairs(MOUSE) do Spot(m.key, VIEW.mouse, m.row) end
	end
	Cut()

	-- The level: a slider from 1 to the top, a notch where anything changes, a step to the change before and after.
	local top = GetMaxLevelForPlayerExpansion()
	local function Mine() return math.max(1, math.min(top, UnitLevel("player"))) end
	local function Step(by)
		return function()
			local at = view.level or Mine()
			for level = at + by, by > 0 and top or 1, by do
				if view.changes and (#view.changes[level] > 0 or (view.plays and view.plays[level])) then
					f:At(level)
					return
				end
			end
		end
	end
	f.before = UI.GlyphButton(f, Shy.Skin.GLYPH.caret, VIEW.arrow, Step(-1))
	f.before.glyph:SetRotation(-math.pi / 2)
	f.after = UI.GlyphButton(f, Shy.Skin.GLYPH.caret, VIEW.arrow, Step(1))
	f.after.glyph:SetRotation(math.pi / 2)
	Cut()
	local reach = width - 2 * (VIEW.arrow + GAP)
	f.level = UI.Slider(f, "At level", 1, top, 1, function() return view.level or Mine() end, function(v)
		f:At(v)
	end, { width = reach, format = function(v)
		return v == Mine() and ("%d, yours"):format(v) or tostring(v)
	end })
	f.level:SetPoint("TOPLEFT", board, "BOTTOMLEFT", VIEW.arrow + GAP - math.floor((width - hands) / 2), -14)
	f.before:SetPoint("BOTTOMRIGHT", f.level, "BOTTOMLEFT", -GAP, -4)
	f.after:SetPoint("BOTTOMLEFT", f.level, "BOTTOMRIGHT", GAP, -4)
	f.notches = {}
	Cut()

	-- What changes at the level shown (or, when nothing does, at the next level that changes).
	-- (a caption with a hairline to the right, as the window's captions are)
	f.turnsHead = UI.Text(f, "", UI.TYPE.note, true, C.dim)
	f.turnsHead:SetPoint("TOPLEFT", f.level, "BOTTOMLEFT", -(VIEW.arrow + GAP), -14)
	f.turnsRule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(f.turnsRule, C.border, Shy.UI.RULE.faint)
	f.turnsRule:SetHeight(1)
	-- (both ends on the caption's line: an end on the panel's own right would take the panel's middle height)
	f.turnsRule:SetPoint("LEFT", f.turnsHead, "RIGHT", 10, 0)
	f.turnsRule:SetPoint("RIGHT", f.turnsHead, "LEFT", width, 0)
	f.turns = {}
	local column = math.floor((width - GAP) / 2)
	function f:Turn(i)
		local row = self.turns[i]
		if row then return row end
		row = TakeTurn(self, column)
		self.turns[i] = row
		return row
	end
	for i = 1, VIEW.turns * 2 do
		f:Turn(i)
		Cut()
	end
	f.more = Hot.More(f, width, function()
		view.allTurns = not view.allTurns
		if f.Turns then f.Turns(view.level) end
		if f.resized then f.resized() end
	end)
	-- (as tall as the hotkeys' piece and the rows of what changes at the level shown: Turns sets it)
	local function Above()
		local top = part == "board" and 0 or (f.step1:GetHeight() + 12 + f.hot:GetHeight() + (plan and 0 or HOT.buttons) + 24 + f.step3:GetHeight() + 10)
		return top + board:GetHeight() + 14 + VIEW.ruler + 14 + 16 + 6
	end
	f:SetSize(width, Above() + VIEW.turns * VIEW.turnRow + 16)

	-- A key's hover: what its macro is for, and every ability it casts as you level; a key of yours that
	-- changes, what it does now.
	local function Changing(cap, sections)
		local change = cap.change
		if change and change.from ~= "" then
			sections[#sections + 1] = { rows = { { text = ("Right now this key is %s. Your new keys take it over. Put your keys back to undo that."):format(
				BindingCalled(change.from)), color = C.alert } } }
		end
		return sections
	end
	local function Hover(cap)
		local job = cap.job
		if not job and cap.stance then
			local rows = { { text = "1, 2 and 3: " .. cap.stance }, { text = "They sit on the small bar under your character, each with its key in its corner.", color = C.dim } }
			if cap.keep then rows[#rows + 1] = { text = ("Your build's %s: keep it on."):format(cap.keep), color = C.good } end
			Shy.Hover.Show(cap, { title = "Stance bar", note = Keys.Key(cap.key), sections = Changing(cap, { { rows = rows } }) }, { side = "TOP" })
			return
		end
		if not job and cap.extra then
			Shy.Hover.Show(cap, { title = "Extra button", note = Keys.Key(cap.key),
				sections = Changing(cap, { { rows = { { text = ("A free button for you, on the %s flyout."):format(cap.side) } } } }) },
				{ side = "TOP" })
			return
		end
		if not job then return end
		local rows = {}
		for _, step in ipairs(view.story[job] or {}) do
			rows[#rows + 1] = { icon = step.icon, text = step.name or job.what,
				right = (step.talent and "Talent, level %d" or "Level %d"):format(step.level),
				rightColor = C.dim, done = step.level <= view.level }
		end
		local sections = { { rows = { { text = job.what } } } }
		if #rows > 1 or (rows[1] and rows[1].text ~= job.what) then sections[2] = { title = "As you level", rows = rows } end
		if cap.waits then   -- (another stands in here: say whose key it is, waiting at your trainer)
			sections[#sections + 1] = { rows = { { text = ("%s comes here once you learn it at your trainer."):format(cap.home.name),
				color = C.alert } } }
		end
		if cap.busy then
			sections[#sections + 1] = { rows = { { text = ("Your %s does %s now. Have your hotkeys set up, or bind it to an action button, and %s goes there."):format(
				Keys.Key(job.key), cap.busy, job.name), color = C.alert } } }
		end
		Shy.Hover.Show(cap, { title = job.name, note = Keys.Key(cap.key), sections = Changing(cap, sections) }, { side = "TOP" })
	end
	local function Unhover(self) Shy.Hover.Hide(self) end

	-- What a cap shows, put on only where it differs from what it showed: a level dragged changes a few caps.
	local function Put(cap, icon, iconAlpha, empty, fresh, name, ink, soon, mark, tone, lit, alpha)
		local was = cap.was
		local all = was == nil
		if all then
			was = {}
			cap.was = was
		end
		if all or was.icon ~= icon then cap.icon:SetTexture(icon) was.icon = icon end
		if all or was.iconAlpha ~= iconAlpha then cap.icon:SetAlpha(iconAlpha) was.iconAlpha = iconAlpha end
		-- (a slot comes neither empty nor fresh: each one's first word is a repaint too)
		if all then was.empty, was.fresh = false, false end
		if was.empty ~= empty then cap.slot:Empty(empty) was.empty = empty end
		if was.fresh ~= fresh then cap.slot:Fresh(fresh) was.fresh = fresh end
		if all or was.name ~= name then cap.name:SetText(name) was.name = name end
		if all or was.ink ~= ink then Theme.Ink(cap.name, ink) was.ink = ink end
		if all or was.soon ~= soon then cap.soon:SetText(soon) was.soon = soon end
		if all or was.mark ~= mark then cap.mark:SetShown(mark) was.mark = mark end
		-- (a cap comes untoned and unlit: a plate's first tone is a whole repaint, so only one it differs from)
		if all then was.tone, was.lit = nil, false end
		if was.tone ~= tone or was.lit ~= lit then cap:SetTone(tone, lit) was.tone, was.lit = tone, lit end
		if all or was.alpha ~= alpha then cap:SetAlpha(alpha) was.alpha = alpha end
	end

	-- What every cap at a level reads, worked out once a drawing (its tables kept from one to the next).
	local at = { on = {}, home = {}, fresh = {} }
	local function Read(level)
		local mine = Keys.Mine()
		at.mine, at.level, at.current, at.scheme = mine, level, math.max(1, math.min(top, UnitLevel("player"))), Scheme()
		at.keep = mine and Keys.Keep(mine.opts, level, view.jobs, view.pad and "pad" or nil)   -- (the aura, stance or form your build stays in then)
		at.jobs = view.levels and view.levels[level] or EMPTY
		wipe(at.on)
		wipe(at.home)
		wipe(at.fresh)
		for job, info in pairs(at.jobs) do
			if info.key then at.on[info.key] = job end
		end
		for _, job in ipairs(view.jobs or EMPTY) do
			if job.key then at.home[job.key] = job end
		end
		for _, turn in ipairs(view.changes and view.changes[level] or EMPTY) do
			if turn.key then at.fresh[turn.key] = true end
		end
	end

	-- A cap at the level read: the job standing on its key then, else the one whose key it is (dim: where it
	-- stands meanwhile, or the level it comes at), else nothing of ours.
	local function PaintCap(cap)
		local level, jobs, mine, keep = at.level, at.jobs, at.mine, at.keep
		local job = at.on[cap.key]
		local own = at.home[cap.key]
		if view.bare then job, own = nil, nil end   -- (as it was before: no ability of ours on any key)
		cap.job = job or own
		cap.home = own
		cap.waits = own and job and own ~= job and level == at.current and Keys.CouldTrain(own) or nil
		cap.busy = own and Keys.Busy(own, mine and mine.opts) or nil
		cap.change = view.changing and view.changing[cap.key] or nil
		cap.extra, cap.keep, cap.stance = nil, nil, nil
		local mark = cap.change ~= nil and cap.change.from ~= ""
		local icon, iconAlpha, empty, fresh, name, ink, soon, tone, lit, alpha = nil, 1, true, false, "", C.text, "", nil, false, 1
		if job then
			local info = jobs[job]
			-- (its key does something else in the hotkeys drawn: the ability faint, and what the key does)
			local other = cap.busy and cap.busy ~= "nothing"
			icon, iconAlpha, empty, fresh = info.icon or ICON, other and 0.35 or 1, false, at.fresh[cap.key] == true
			name = other and cap.busy or job.name
			ink = cap.busy and C.alert or C.text
			-- (the one your build stays in, on its key of 1 2 3: its name in green)
			if job.spell and keep and info.name == keep.name then
				cap.keep = keep.word
				if not cap.busy then ink = C.good end
			end
		elseif own then
			local first = view.story[own] and view.story[own][1]
			local now = jobs[own]
			if now then   -- standing on another key meanwhile: its picture faint, and where it is
				icon, iconAlpha = now.icon or ICON, 0.35
				name = now.key and ("on " .. (now.key:find("^SHIFT%-") and "Shift " or "") .. Cap(now.key)) or own.name
			else
				soon = first and first.level > level and tostring(first.level) or ""
				name = own.name
			end
			-- (a key that does something else, in the hotkeys drawn: what it does, so yours read as yours)
			if cap.busy and cap.busy ~= "nothing" and not now then
				soon, name = "", cap.busy
			end
			-- (at your level, its ability waits at your trainer)
			if level == at.current and Keys.CouldTrain(own) and not now then name = "Train" end
			ink = C.dim
		else
			-- 1 2 3 for a class with a stance bar: what you stay in, as the game's bar has it.
			-- (where the key presses the stance bar in the keys drawn; or nothing yet, and a layout gives it that)
			local pressed = mine and tonumber(cap.key) and tonumber(cap.key) <= FORM_KEYS and Keys.Doing(cap.key)
			local stance = pressed and tonumber(pressed:match("^SHAPESHIFTBUTTON(%d+)$"))
			local spell, _
			if stance then icon, _, _, spell = GetShapeshiftFormInfo(stance) end
			cap.stance = stance and (mine.opts.stances or "what you stay in") or nil
			empty = icon == nil
			-- A key you move with says which way (forward and back by name), its plate in your color.
			local scheme = at.scheme
			local moving = scheme.move[cap.key]
			-- A key of the number row with no job: an extra button, on one of the flyouts.
			local extra = not stance and view.board and view.board[cap.key]
			local bar, place = (extra or ""):match("^(MULTIACTIONBAR%dBUTTON)(%d+)$")
			cap.extra = (bar == HOT.plain or bar == HOT.bar) and tonumber(place) or nil
			cap.side = bar == HOT.plain and "left" or "right"
			-- Any other key that does something of the game's, in the hotkeys drawn: what it does.
			local command = not (stance or moving or cap.extra) and Keys.Doing(cap.key) or ""
			local does = command ~= "" and (view.bare or not Slots(command, EMPTY)) and GetBindingName(command) or nil
			-- (a bar's button, with everything as you had it: said short, the main bar's by its place)
			if does and Slots(command, EMPTY) then does = command:match("^ACTIONBUTTON(%d+)$") and ("Bar " .. command:match("%d+$")) or "Bar" end
			name = spell and C_Spell.GetSpellName(spell) or cap.key == scheme.forward and "Forward"
				or cap.key == scheme.back and "Back" or moving and "Move" or cap.extra and "Extra" or does or ""
			ink = moving and C.head or (cap.extra or does) and C.dim or C.text
			-- (the one your build stays in: its name in green)
			if stance and spell and keep and C_Spell.GetSpellName(spell) == keep.name then
				cap.keep = keep.word
				ink = C.good
			end
			tone, lit = moving and Theme.Accent or nil, moving == true
			alpha = (icon or stance or moving or cap.extra) and 1 or does and 0.8 or 0.45
		end
		-- Your bars as they are now: on the key, what its button holds.
		if view.now and mine then
			local command = GetBindingAction(cap.key)
			local slots = command ~= "" and Slots(command, mine.opts) or nil
			local kind, id
			if slots then kind, id = GetActionInfo(slots[1]) end
			if kind then
				name = kind == "macro" and C_ActionBar.GetActionText(slots[1]) or kind == "spell" and C_Spell.GetSpellName(id)
					or kind == "item" and C_Item.GetItemNameByID(id) or ""
				icon, iconAlpha, empty, ink, alpha = C_ActionBar.GetActionTexture(slots[1]) or ICON, 1, false, C.text, 1
				cap.job, cap.stance, cap.extra = nil, nil, nil
			end
		end
		Put(cap, icon, iconAlpha, empty, fresh, name or "", ink, soon, mark, tone, lit, alpha)
	end

	-- Every cap at a level.
	-- (the gamepad: its board in the hands' place, the slider and what changes under it as they are)
	local function Paint(level)
		Read(level)
		if view.pad then
			f.pad:Paint(at, view)
			board:SetHeight(f.pad:GetHeight())
			return
		end
		for _, cap in ipairs(f.caps) do
			PaintCap(cap)
			Cut()
		end
	end

	-- A cap in its place, painted at the level drawn when it comes after the drawing.
	local function Place(spot)
		local cap = NewCap(board, size, high)
		cap:SetPoint("TOPLEFT", spot.x, spot.y)
		cap.key = spot.shift .. spot.key
		cap.letter:SetText(Cap(spot.key))
		cap.was = nil
		cap:SetScript("OnEnter", Hover)
		cap:SetScript("OnLeave", Unhover)
		f.caps[#f.caps + 1] = cap
		if at.level then PaintCap(cap) end
	end
	-- Caps made until `deadline`: true once every one is.
	local function Make(deadline)
		while #f.caps < #places do
			Place(places[#f.caps + 1])
			if debugprofilestop() > deadline then break end
		end
		return #f.caps >= #places
	end
	Cut()
	if not Make(debugprofilestop() + AHEAD.now) then
		-- (the rest a few a frame, while the board is in sight)
		Shy.Driver(board, "keys: the board's caps made", function()
			return not Make(debugprofilestop() + AHEAD.turn)
		end)
	end

	-- What changes at a level, said a row each.
	local SAY = {
		new = function(turn) return "New: " .. (turn.name or turn.job.what) end,
		moved = function() return "Sits here for now" end,
		grows = function(turn) return "Now " .. (turn.name or turn.job.what) end,
	}
	local function Turns(level)
		f.Turns = Turns
		local shown, list = level, view.changes and view.changes[level] or {}
		if #list == 0 then
			for next = level + 1, top do
				if #view.changes[next] > 0 then
					shown, list = next, view.changes[next]
					break
				end
			end
		end
		if #list == 0 then
			f.turnsHead:SetText("Nothing changes after this level")
		elseif shown == level then
			f.turnsHead:SetText(("At level %d"):format(level))
		else
			f.turnsHead:SetText(("Next, at level %d"):format(shown))
		end
		-- Two columns, down the first and then the second; the first few, and the rest with Show more.
		local most = VIEW.turns * 2
		local shown = view.allTurns and #list or math.min(#list, most)
		local down = math.max(1, math.ceil(shown / 2))
		for i = 1, math.max(shown, #f.turns) do
			local turn = i <= shown and list[i] or nil
			local existed = f.turns[i] ~= nil
			if turn and not existed then Cut() end
			local row = turn and f:Turn(i) or f.turns[i]
			row:SetShown(turn ~= nil)
			if turn then
				local c, r = math.floor((i - 1) / down), (i - 1) % down
				if row.lastC ~= c or row.lastR ~= r then
					row.lastC, row.lastR = c, r
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", f.turnsHead, "BOTTOMLEFT", c * (column + GAP), -8 - r * VIEW.turnRow)
				end
				if row.lastKey ~= turn.key or row.lastTitle ~= turn.job.name or row.lastKind ~= turn.kind
					or row.lastName ~= turn.name or row.lastIcon ~= turn.icon then
					row.lastKey, row.lastTitle, row.lastKind, row.lastName, row.lastIcon = turn.key, turn.job.name, turn.kind, turn.name, turn.icon
					-- (a gamepad's button: its glyphs, as wide as they are, the picture after them)
					local pad = turn.key ~= nil and Keys.IsPad(turn.key)
					row.plate:SetShown(turn.key ~= nil and not pad)
					if pad and not row.pad then
						row.pad = ns.PadPlate(row, ns.PADVIEW.inline)
						row.pad:SetPoint("LEFT")
					end
					if row.pad then row.pad:SetShown(pad) end
					local lead = pad and math.max(TURN.plate, row.pad:Set(turn.key)) or TURN.plate
					if row.lead ~= lead then
						row.lead = lead
						row.well:ClearAllPoints()
						row.well:SetPoint("LEFT", lead + 8, 0)
						local tw = column - lead - 8 - Shy.Slot.SIZES.small - 8
						row.title:SetWidth(tw)
						row.sub:SetWidth(tw)
					end
					row.key:SetText(turn.key and not pad and Hot.Plate(turn.key) or "")
					row.plate:SetWidth(math.max(22, math.ceil(row.key:GetStringWidth()) + 12))
					row.icon:SetTexture(turn.icon or ICON)
					row.title:SetText(turn.job.name)
					row.sub:SetText(SAY[turn.kind](turn))
				end
				Cut()
			end
		end
		local hidden = #list - shown
		f.more:Set(hidden > 0 and ("Show %d more"):format(hidden) or (view.allTurns and #list > most and "Show fewer") or nil)
		f.more:ClearAllPoints()
		f.more:SetPoint("TOPLEFT", f.turnsHead, "BOTTOMLEFT", 0, -8 - down * VIEW.turnRow - 4)
		f:SetHeight(Above() + down * VIEW.turnRow + (f.more:IsShown() and (HOT.moreTall + 8) or 4))
	end

	-- A notch under the slider at every level where something changes.
	local function Notches()
		local track = f.level.slider
		local knob = track:GetHeight()
		local reachable = track:GetWidth() - knob
		for _, notch in ipairs(f.notches) do notch:Hide() end
		local n = 0
		local plays = view.plays or {}
		for level = 2, top do
			if #view.changes[level] > 0 or level == Mine() or plays[level] then
				n = n + 1
				local notch = f.notches[n]
				if not notch then   -- a mark is a click to its level: a little target round a fine line
					notch = CreateFrame("Button", nil, f.level)
					notch:SetSize(VIEW.notch[1] + 6, VIEW.notch[2] + 8)
					notch.line = notch:CreateTexture(nil, "ARTWORK")
					notch.line:SetColorTexture(1, 1, 1, 1)
					notch.line:SetPoint("TOP")
					function notch:Paint()
						Theme.Tint(self.line, self.yours and C.alert or self.play and Theme.Accent or C.dim, 1)
					end
					notch:SetScript("OnClick", function(self) f:At(self.at) end)
					notch:SetScript("OnEnter", function(self) self.line:SetAlpha(1) Theme.Tint(self.line, C.head, 1) end)
					notch:SetScript("OnLeave", function(self) self:Paint() end)
					f.notches[n] = notch
					Cut()
				end
				notch.at = level
				notch:ClearAllPoints()
				notch:SetPoint("TOP", track, "BOTTOMLEFT", math.floor(knob / 2 + (level - 1) / (top - 1) * reachable), 0)
				-- (yours in gold, longest; where how you play changes in your color, longer; any other change dim)
				local yours, play = level == Mine(), plays[level]
				notch.yours, notch.play = yours, play
				notch.line:SetSize(VIEW.notch[1], VIEW.notch[2] + (yours and 4 or play and 2 or 0))
				notch:Paint()
				notch:Show()
				if n % 4 == 0 then Cut() end
			end
		end
	end

	function f:At(level, silent)
		view.level = math.max(1, math.min(top, level))
		if not view.levels then return end
		Paint(view.level)
		Cut()
		Turns(view.level)
		Cut()
		self.level:Refresh()
		local hasBefore, hasAfter = view.level > 1, view.level < top
		self.before:SetEnabled(hasBefore)
		self.before:SetAlpha(hasBefore and 1 or 0.4)
		self.after:SetEnabled(hasAfter)
		self.after:SetAlpha(hasAfter and 1 or 0.4)
		if not silent then Shy:Fire("SHY_KEYS_LEVEL", view.level) end   -- (the guide to playing follows)
	end

	function f:Refresh(kept)
		if Drawn(self, nil, kept) then return end
		local mine, laid = Said(self)
		Cut()
		if self.step3 then self.step3.title:SetText(self.hot.shown == "shy" and "Your new keys" or "Your keys") end
		-- The keys of yours that change, for the caps' marks; the board, for the number row's extra buttons; and
		-- everything as it was before: the keys alone, what each does, with no ability on them.
		local shown, standing = self.hot.shown, self.hot.shown == self.hot:State()
		-- (an earlier layout's keys: the button that draws them as they are, where the hint stands)
		local old = plan == nil and laid and Keys.Old(mine.addon)
		if not old then view.now = false end
		self.flip:SetShown(old)
		self.flip.says = view.now and "Show the new layout" or "Show what I have now"
		self.flip:SetLabel(self.flip.says)
		if old and self.hint then self.hint:SetText("") end
		view.changing, view.board, view.bare = nil, nil, shown == "off" or view.now == true
		if mine and shown == "shy" then
			Cut()
			view.board = Keys.Board(mine.opts)
			if not Hot.On() then
				Cut()
				view.changing = {}
				for _, change in ipairs(Hot.Plan(mine.opts).changes) do view.changing[change.key] = change end
			end
			Cut()
		end
		self.whose:SetText(view.now and "What you have now" or old and "Preview: the new layout"
			or (standing and "In use: %s" or "Preview: %s"):format(self.hot:Title(shown)))
		Theme.Ink(self.whose, (view.now or (standing and not old)) and C.head or C.alert)
		-- The gamepad drawn: its board stands where the hands do (made as first needed); everything of yours on
		-- its buttons as you have them while How I had it is looked at.
		view.pad = Keys.Viewing() == "pad" and ns.PadBoard ~= nil
		if view.pad then
			if not self.pad then
				Cut()
				self.pad = ns.PadBoard(self, width)
				self.pad:SetPoint("TOPLEFT", board, "TOPLEFT", -math.floor((width - hands) / 2), 0)
				self.pad.paged = function()
					board:SetHeight(self.pad:GetHeight())
					if self.Turns then self.Turns(view.level) end
					if self.resized then self.resized() end
				end
			end
			local lit, state = ns.PadLit(), ns.PadState()
			view.bare = lit == "off"
			Cut()
			view.marks = mine and not view.bare and ns.PadMovesAt(mine) or nil
			local say = ns.PAD_SAY
			self.pad.whose:SetText(lit == "off" and say.had or state == "shy" and say.inUse or say.preview)
			Theme.Ink(self.pad.whose, (lit == "off" or state == "shy") and C.head or C.alert)
		else
			board:SetHeight(VIEW.caption + #BOARD * (high + VIEW.inner))
		end
		if self.pad then self.pad:SetShown(view.pad and mine ~= nil) end
		if mine then
			Cut()
			view.levels, view.changes, view.story, view.jobs = Keys.Story(mine.jobs, mine.opts, mine.addon, view.pad and "pad" or nil)
			Cut()
			view.plays = Keys.PlayLevels(mine.opts)
			Notches()
			Cut()
			self:At(view.level or Mine(), cut)
		end
		-- (Show more is shown by what it has to say: Turns)
		for _, piece in ipairs({ board, self.level, self.before, self.after, self.turnsHead, self.turnsRule }) do
			piece:SetShown(mine ~= nil)
		end
		-- (the hands stand aside for the gamepad's board: the slider still hangs under the room they keep)
		if view.pad then board:Hide() end
		for _, row in ipairs(self.turns) do
			if not mine then row:Hide() end
		end
	end
	if ns.PadWatch then ns.PadWatch(f) end
	f:SetScript("OnShow", function(self)
		if not cut or self.drawn then self:Refresh(true) end
	end)
	Shy:On("SHY_KEYS_SCHEME", function()
		if f:IsVisible() then f:Refresh(true) end
	end)
	return f
end

-- What the files after this one use.
ns.C, ns.Drawn, ns.Theme = C, Drawn, Theme
