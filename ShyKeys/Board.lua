-- Keys.Panel: your keys drawn as a keyboard, with a slider to see them at any level. Choice.lua's panel (Hot.Panel)
-- goes above it and picks which hotkeys are drawn.
--
-- A "cap" is one drawn key. A "job" is one ability of the class layout and the key it goes on (Jobs.lua).

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local BindingCalled, EMPTY, FORM_KEYS = ns.BindingCalled, ns.EMPTY, ns.FORM_KEYS
local HOT, Hot, ICON = ns.HOT, ns.Hot, ns.ICON
local Scheme, Slots, Turn = ns.Scheme, ns.Slots, ns.Turn

---------------------------------------------------------------------------
-- Skipping needless redraws
---------------------------------------------------------------------------

-- Returns true if a piece already shows the current state, so its Refresh can stop. One click can refresh the same
-- piece several times in a frame, and a redraw is slow.
-- what: anything else the piece's drawing depends on, like the level it shows.
-- kept: pass true when you didn't press anything (the piece was just shown, or told the level). It then stays as
-- drawn until something changes. Without it, the piece redraws at most once per frame, and the other pieces redraw
-- the next time they're refreshed, because a pick can change them too.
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

-- The label of setup's last button. It depends on whether this character has been set up before.
function Keys.Saves()
	local setup = Shy.Setup
	return setup and setup.Done and setup.Done() and "Save changes" or "Start playing"
end
local GAP = 8

-- The board is drawn twice: plain keys on the left, the same keys with Shift on the right. Each half ("hand") has
-- the mouse's two side buttons after it. x is how far a row is indented, in key widths.
local BOARD = {
	{ x = 0, keys = { "1", "2", "3", "4", "5" } },
	{ x = 0.5, keys = { "Q", "W", "E", "R", "T" } },
	{ x = 0.75, keys = { "A", "S", "D", "F", "G" } },
	{ x = 1.25, keys = { "Z", "X", "C", "V", "B" } },
}
local MOUSE = { { key = "BUTTON4", row = 2 }, { key = "BUTTON5", row = 3 } }
local VIEW = {
	span = 7.5,              -- width of one half, in keys, with the mouse buttons
	mouse = 6.5,             -- where the mouse buttons start, in keys from the left
	apart = 28,              -- between the two halves
	inner = 3,               -- between two caps
	tall = 1.24,             -- a cap's height for each pixel of width
	most = 54,               -- the widest a cap gets, with its gap
	label = UI.TYPE.small,
	name = UI.TYPE.tiny,
	caption = 18,
	turns = 3,               -- rows per column in the list of what changes at a level
	turnRow = 32,
	ruler = 38,              -- height of the level slider
	arrow = 24,
	notch = { 2, 5 },
	mark = 5,
}

-- Returns the letter drawn on a cap: "Q", "4", "M4".
local function Cap(key)
	return (key:gsub("^SHIFT%-", ""):gsub("^BUTTON(%d)", "M%1"))
end

-- A cap is slow to make, and a board needs dozens. So Keys.Ahead makes spare ones, a few per frame, while the /shy
-- window is open. A board takes the spare caps of its size and makes the rest itself.
local AHEAD = { now = 2, turn = 2 }   -- ms spent making caps: when a board is made, then per frame
local spare, apart = {}, CreateFrame("Frame")   -- spare[cap width] = { cap, ... }. apart is their hidden parent.
apart:Hide()
-- For Theme.ShadeOn: a shadow of 1 unit at any text strength. The theme's shadow goes up to 2 units. Under a name this small on
-- a light key, it looks like a second copy of the name.
local function NameShade(fs)
	local r, g, b = fs:GetTextColor()
	local p = C.panel
	if Theme.Lc(r, g, b, p[1], p[2], p[3]) < 0 then return 1, -1, 0, 0, 0, 1 end   -- light text
	return 1, -1, 1, 1, 1, 0.5
end

local function SlotOf(size) return Shy.Slot.SIZES[size >= 40 and "compact" or "small"] end
local function MakeCap(parent, slot, size)
	local cap = CreateFrame("Button", nil, parent)
	cap:SetSize(size, math.floor(size * VIEW.tall))   -- before KeyPlate, which redraws its art on a resize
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
	Theme.ShadeOn(cap.name, NameShade)
	-- Marks a key you use for something now that would change.
	cap.mark = cap:CreateTexture(nil, "OVERLAY")
	cap.mark:SetSize(VIEW.mark, VIEW.mark)
	cap.mark:SetPoint("TOPRIGHT", -4, -5)
	cap.mark:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(cap.mark, C.alert, 1)
	cap.mark:Hide()
	return cap
end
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

-- Makes spare caps for a board `width` wide, until `deadline` (a debugprofilestop time in ms). Returns true once
-- there are enough for a whole board.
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

-- A "turn" is one change at a level: a new ability, or one that grows or moves. These are the rows that list them,
-- also made ahead (Keys.AheadTurns).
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

-- A numbered step's heading: f.title, f.say (a sentence under it) and f.side (a few words on the right). Call f:Fit()
-- after changing f.say. It returns the new height.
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

-- A "Show more" button for a list. b:Set(words) sets its text, or hides it for nil or "".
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

-- plan: setup's record of your choices. Picks only go into plan.keys.pick ("shy", "own" or "off") and take effect
--   when setup finishes. Nil in the /shy window, where a button applies them.
-- part: builds only one part. "choose" is the three choices, "changes" is the list of keys that change, "board" is
--   the drawn keys. Nil builds all three as numbered steps.
-- cut: true when the /shy window builds it. Building then pauses between pieces (Shy.HubTurn) to keep the game
--   smooth, so this must run where HubTurn can yield.
-- If f.resized is set, it's called when the height changes.
function Keys.Panel(parent, width, plan, part, cut)
	local function Cut() if cut then Shy.HubTurn() end end
	local f = CreateFrame("Frame", nil, parent)
	-- What's drawn: level, yours (true if that's your level), levels, changes, story and jobs (from Keys.Story), pad
	-- (the gamepad), bare (no abilities, only what the keys do), now (your bars as they are).
	local view = { level = nil }
	local lean = part == "board"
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
	f.hot = Hot.Panel(f, width, plan, function()
		f:Refresh()
		if f.resized then f.resized() end
	end, part, cut)
	Cut()
	f.part = part
	local third = math.floor((width - 2 * GAP) / 3)
	-- Shown when your keys come from an older version of the layout. Switches the drawing between your bars as they are
	-- and the new layout.
	f.flip = UI.Button(f, "", third - GAP, function()
		view.now = not view.now
		f.drawn = nil
		f:Refresh()
	end)
	f.flip:Hide()
	if lean then
		f.hot:SetPoint("TOPLEFT")
	else
		if f.step1 then f.hot:SetPoint("TOPLEFT", f.step1, "BOTTOMLEFT", 0, -12) else f.hot:SetPoint("TOPLEFT") end
		-- Clicking a choice only previews it. This button applies it.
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
		if part and (plan or part ~= "choose") then
			for _, piece in ipairs({ f.lay, f.hint, f.follow, f.followSay }) do piece:Hide() end
		end
	end

	-- Updates step 1's sentence and the button. Returns the class addon's entry and whether its keys are laid out.
	local function Said(self)
		local mine = Keys.Mine()
		local laid = mine ~= nil and Keys.Has(mine.addon)
		self.hot:Refresh()
		if lean then return mine, laid end
		-- shown: the choice being looked at. state: the choice in use.
		local shown, state = self.hot.shown, self.hot:State()
		local done = plan and Keys.Saves() or "the button below"
		if not self.step1 then   -- only one part was built, so there's no sentence to set
		elseif not mine then
			self.status:SetText(Keys.NoneSaid())
		elseif plan == nil and laid and Keys.Old(mine.addon) then
			self.status:SetText("There's a new key layout, shown below. Your keys stay as they are until you press Update my keys.")
		elseif shown == "shy" and state == "shy" then
			local _, name = nil, nil
			if mine.opts.build then _, name = mine.opts.build() end
			self.status:SetText(("Your keys are set up%s. Each ability goes on its key when you learn it. Move one and it stays where you put it."):format(name and (" for " .. name) or ""))
		elseif shown == "shy" then
			self.status:SetText(("Every ability gets a key close to your hand. It goes there when you learn it. Nothing changes until you press %s."):format(done))
		elseif shown == "own" then
			self.status:SetText("Your hotkeys stay as they are, and abilities go on the keys you already use. If a key already does something else, its ability waits.")
		else
			self.status:SetText(state ~= "off" and "Every button and hotkey goes back exactly as you had it."
				or "Everything stays exactly as you have it now.")
		end
		if self.step1 then self.step1:Fit() end
		-- pending is the choice the button would apply. It's nil if the one shown is already in use.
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

	-- These two parts need no drawn keys, so stop here.
	if part == "choose" or part == "changes" then
		local function Fit(self)
			self:SetSize(width, self.hot:GetHeight() + ((plan == nil and part == "choose") and HOT.buttons or 0))
		end
		-- True if the gamepad's version of this part goes in the keyboard's place.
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
				self.pad.foot = self.hot.foot   -- both put their button at the bottom of the window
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

	Cut()
	local unit = Unit(width)
	local size = unit - VIEW.inner
	local high = math.floor(size * VIEW.tall)
	local hands = (VIEW.span * unit) * 2 + VIEW.apart
	local board = CreateFrame("Frame", nil, f)
	board:SetSize(hands, VIEW.caption + #BOARD * (high + VIEW.inner))
	if lean then
		f.hot:Hide()   -- still needed: it knows which choice the board draws
		board:SetPoint("TOP", f, "TOP", 0, 0)
		f.flip:SetPoint("TOP", board, "BOTTOM", 0, -14)
	else
		f.step3 = Hot.StepHead(f, 3, width)
		f.step3:SetPoint("TOPLEFT", plan and f.hot or f.follow, "BOTTOMLEFT", 0, -24)
		board:SetPoint("TOP", f.step3, "BOTTOM", 0, -10)
	end
	board:SetPoint("LEFT", f, "LEFT", math.floor((width - hands) / 2), 0)
	-- Names the choice drawn, and whether it's in use or a preview.
	f.whose = UI.Text(board, "", UI.TYPE.note, true, C.head)
	f.whose:SetPoint("TOPRIGHT")
	-- Only the positions for now. Place and Make, below, add the caps over the next frames.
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

	-- The level slider. The arrows on its sides jump to the previous and next level where something changes.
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
	-- The gap between the board and the slider. In the "board" part the flip button goes in it.
	local function Below() return 14 + (lean and f.flip:IsShown() and f.flip:GetHeight() + 14 or 0) end
	local function PlaceLevel()
		f.level:SetPoint("TOPLEFT", board, "BOTTOMLEFT", VIEW.arrow + GAP - math.floor((width - hands) / 2), -Below())
	end
	PlaceLevel()
	f.before:SetPoint("BOTTOMRIGHT", f.level, "BOTTOMLEFT", -GAP, -4)
	f.after:SetPoint("BOTTOMLEFT", f.level, "BOTTOMRIGHT", GAP, -4)
	f.notches = {}
	Cut()

	f.turnsHead = UI.Text(f, "", UI.TYPE.note, true, C.dim)
	f.turnsHead:SetPoint("TOPLEFT", f.level, "BOTTOMLEFT", -(VIEW.arrow + GAP), -14)
	f.turnsRule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(f.turnsRule, C.border, Shy.UI.RULE.faint)
	f.turnsRule:SetHeight(1)
	-- Both ends are tied to the caption. Tying the right end to the panel would pull the line to the panel's middle.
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
	-- The height down to the list of changes. Turns adds the list's height.
	local function Above()
		local top = part == "board" and 0 or (f.step1:GetHeight() + 12 + f.hot:GetHeight() + (plan and 0 or HOT.buttons) + 24 + f.step3:GetHeight() + 10)
		return top + board:GetHeight() + Below() + VIEW.ruler + 14 + 16 + 6
	end
	f:SetSize(width, Above() + VIEW.turns * VIEW.turnRow + 16)

	-- Adds what the key does now to its tooltip, if that would change.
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
				sections = Changing(cap, { { rows = { { text = ("A free button for you, on the %s side bar."):format(cap.side) } } } }) },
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
		if cap.waits then   -- another job is using this key until you train the one meant for it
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

	-- Sets only what changed since the last draw. Dragging the slider redraws every cap, but few of them change.
	local function Put(cap, icon, iconAlpha, empty, fresh, name, ink, soon, mark, tone, lit, alpha)
		local was = cap.was
		local all = was == nil
		if all then
			was = {}
			cap.was = was
		end
		if all or was.icon ~= icon then cap.icon:SetTexture(icon) was.icon = icon end
		if all or was.iconAlpha ~= iconAlpha then cap.icon:SetAlpha(iconAlpha) was.iconAlpha = iconAlpha end
		-- A new slot is neither empty nor fresh, so skip the repaint for those.
		if all then was.empty, was.fresh = false, false end
		if was.empty ~= empty then cap.slot:Empty(empty) was.empty = empty end
		if was.fresh ~= fresh then cap.slot:Fresh(fresh) was.fresh = fresh end
		if all or was.name ~= name then cap.name:SetText(name) was.name = name end
		if all or was.ink ~= ink then Theme.Ink(cap.name, ink) was.ink = ink end
		if all or was.soon ~= soon then cap.soon:SetText(soon) was.soon = soon end
		if all or was.mark ~= mark then cap.mark:SetShown(mark) was.mark = mark end
		-- A new cap has no tone and isn't lit. SetTone repaints the whole plate.
		if all then was.tone, was.lit = nil, false end
		if was.tone ~= tone or was.lit ~= lit then cap:SetTone(tone, lit) was.tone, was.lit = tone, lit end
		if all or was.alpha ~= alpha then cap:SetAlpha(alpha) was.alpha = alpha end
	end

	-- What all caps need to know about a level, worked out once per draw. The tables are reused.
	--   on[key]      the job on a key at that level
	--   home[key]    the job whose usual key it is
	--   fresh[key]   true if something changes there at that level
	--   keep         the stance, form or aura your build stays in
	local at = { on = {}, home = {}, fresh = {} }
	local function Read(level)
		local mine = Keys.Mine()
		at.mine, at.level, at.current, at.scheme = mine, level, math.max(1, math.min(top, UnitLevel("player"))), Scheme()
		at.keep = mine and Keys.Keep(mine.opts, level, view.jobs, view.pad and "pad" or nil)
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

	-- Draws one cap: the job on it at this level, else the job whose usual key it is (dim), else what the key does.
	local function PaintCap(cap)
		local level, jobs, mine, keep = at.level, at.jobs, at.mine, at.keep
		local job = at.on[cap.key]
		local own = at.home[cap.key]
		if view.bare then job, own = nil, nil end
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
			-- busy: what the key does instead with the hotkeys drawn. "nothing" means it isn't bound at all.
			local other = cap.busy and cap.busy ~= "nothing"
			icon, iconAlpha, empty, fresh = info.icon or ICON, other and 0.35 or 1, false, at.fresh[cap.key] == true
			name = other and cap.busy or job.name
			ink = cap.busy and C.alert or C.text
			-- The stance, form or aura your build stays in gets a green name.
			if job.spell and keep and info.name == keep.name then
				cap.keep = keep.word
				if not cap.busy then ink = C.good end
			end
		elseif own then
			local first = view.story[own] and view.story[own][1]
			local now = jobs[own]
			if now then   -- on another key for now
				icon, iconAlpha = now.icon or ICON, 0.35
				name = now.key and ("on " .. (now.key:find("^SHIFT%-") and "Shift " or "") .. Cap(now.key)) or own.name
			else
				soon = first and first.level > level and tostring(first.level) or ""
				name = own.name
			end
			if cap.busy and cap.busy ~= "nothing" and not now then
				soon, name = "", cap.busy
			end
			if level == at.current and Keys.CouldTrain(own) and not now then name = "Train" end
			ink = C.dim
		else
			-- 1, 2 and 3 can press the stance bar. Draw the stance's icon from there.
			local pressed = mine and tonumber(cap.key) and tonumber(cap.key) <= FORM_KEYS and Keys.Doing(cap.key)
			local stance = pressed and tonumber(pressed:match("^SHAPESHIFTBUTTON(%d+)$"))
			local spell, _
			if stance then icon, _, _, spell = GetShapeshiftFormInfo(stance) end
			-- The game can hide both in combat.
			if issecretvalue(icon) then icon = nil end
			if issecretvalue(spell) then spell = nil end
			cap.stance = stance and (mine.opts.stances or "what you stay in") or nil
			empty = icon == nil
			local scheme = at.scheme
			local moving = scheme.move[cap.key]
			-- A number key with no job is a free button for you. The flyouts are the two side bars: HOT.plain on the
			-- left, HOT.bar on the right.
			local extra = not stance and view.board and view.board[cap.key]
			local bar, place = (extra or ""):match("^(MULTIACTIONBAR%dBUTTON)(%d+)$")
			cap.extra = (bar == HOT.plain or bar == HOT.bar) and tonumber(place) or nil
			cap.side = bar == HOT.plain and "left" or "right"
			-- Any other key shows what it does in the game. An action bar button is shortened to "Bar" or "Bar 5", and
			-- only shown with everything as you had it.
			local command = not (stance or moving or cap.extra) and Keys.Doing(cap.key) or ""
			local does = command ~= "" and (view.bare or not Slots(command, EMPTY)) and GetBindingName(command) or nil
			if does and Slots(command, EMPTY) then does = command:match("^ACTIONBUTTON(%d+)$") and ("Bar " .. command:match("%d+$")) or "Bar" end
			name = spell and C_Spell.GetSpellName(spell) or cap.key == scheme.forward and "Forward"
				or cap.key == scheme.back and "Back" or moving and "Move" or cap.extra and "Extra" or does or ""
			ink = moving and C.head or (cap.extra or does) and C.dim or C.text
			if stance and spell and keep and C_Spell.GetSpellName(spell) == keep.name then
				cap.keep = keep.word
				ink = C.good
			end
			tone, lit = moving and Theme.Accent or nil, moving == true
			alpha = (icon or stance or moving or cap.extra) and 1 or does and 0.8 or 0.45
		end
		-- Your bars as they are now: show what's on the key's button.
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

	-- Adds one cap. If the board was already drawn, the new cap is drawn right away.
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
	-- Adds caps until `deadline`. Returns true once they're all there.
	local function Make(deadline)
		while #f.caps < #places do
			Place(places[#f.caps + 1])
			if debugprofilestop() > deadline then break end
		end
		return #f.caps >= #places
	end
	Cut()
	if not Make(debugprofilestop() + AHEAD.now) then
		-- The driver only runs while the board is visible.
		Shy.Driver(board, "keys: the board's caps made", function()
			return not Make(debugprofilestop() + AHEAD.turn)
		end)
	end

	-- Lists what changes at a level, or at the next level where something does.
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
		-- Two columns, filled down the first and then the second.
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
					-- A gamepad button is drawn as glyphs. They can be wider than a key, so the icon moves over.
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

	-- A clickable mark under the slider at every level where something changes, and at your own. Yours is gold and
	-- longest. Levels where the way you play changes (view.plays) are in the accent color.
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
				if not notch then   -- bigger than its line, so it's easy to click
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
				local yours, play = level == Mine(), plays[level]
				notch.yours, notch.play = yours, play
				notch.line:SetSize(VIEW.notch[1], VIEW.notch[2] + (yours and 4 or play and 2 or 0))
				notch:Paint()
				notch:Show()
				if n % 4 == 0 then Cut() end
			end
		end
	end

	-- Draws the keys at a level. The play guide follows unless silent is true.
	function f:At(level, silent)
		view.level = math.max(1, math.min(top, level))
		view.yours = view.level == Mine()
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
		if not silent then Shy:Fire("SHY_KEYS_LEVEL", view.level) end
	end

	function f:Refresh(kept)
		if Drawn(self, nil, kept) then return end
		local mine, laid = Said(self)
		Cut()
		if self.step3 then self.step3.title:SetText(self.hot.shown == "shy" and "Your new keys" or "Your keys") end
		-- shown: the choice being looked at. standing: true if it's the one in use.
		local shown, standing = self.hot.shown, self.hot.shown == self.hot:State()
		-- Keys from an older layout version. The flip button takes the hint's place.
		local old = plan == nil and laid and Keys.Old(mine.addon)
		if not old then view.now = false end
		-- The gamepad's board goes in the keyboard's place. The flip button only switches the keyboard's.
		view.pad = Keys.Viewing() == "pad" and ns.PadBoard ~= nil
		self.flip:SetShown(old and not view.pad)
		PlaceLevel()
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
			local newer = lit == "shy" and ns.PadOld(plan)   -- your buttons have an older layout than the one drawn
			self.pad.whose:SetText(lit == "off" and say.had or newer and say.new or state == "shy" and say.inUse or say.preview)
			Theme.Ink(self.pad.whose, (lit == "off" or (state == "shy" and not newer)) and C.head or C.alert)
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
			-- If it showed your level, it follows you to the next one.
			self:At(not view.yours and view.level or Mine(), cut)
		end
		for _, piece in ipairs({ board, self.level, self.before, self.after, self.turnsHead, self.turnsRule }) do
			piece:SetShown(mine ~= nil)
		end
		-- The keyboard keeps its size while hidden, because the slider is anchored under it.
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

-- Used by later files.
ns.C, ns.Drawn, ns.Theme = C, Drawn, Theme
