-- Shy.Shop: the shared parts of a window of our own standing in a game window's place (ShySkin's vendor, trainer,
-- mailbox, professions, social and guild windows, ShyAuction's auction house) or laying one out again (the spellbook,
-- the talents). How they stay safe:
--   * Blizzard's window (MerchantFrame, ClassTrainerFrame, MailFrame) stays the UI panel, with all its
--     scripts and events. Ours is a window that is its child, so it opens and closes with it.
--   * Blizzard's children are reparented to a hidden frame the size of the window ("attic").
--     Blizzard keeps showing and anchoring them there; nothing is hidden, shown or re-anchored
--     by us. Shop.BringBack restores each one's parent, level and strata.
--   * The window may be resized (Shop.Size / Shop.Unsize). The panel manager reads the width itself
--     (GetUIPanelWidth); it is never called from here.
--   * No field is written on a Blizzard frame. Blizzard's buy code is handed a row of ours that
--     carries the fields its item buttons do.
--
--   Shop.PutAway(window, ...)       -- Blizzard frames into the attic (nil and repeats are skipped)
--   Shop.AtticOf(window)            -- the attic frame, once made
--   Shop.BringBack(window[, only])  -- only: a set of pieces to bring back, the rest left where they are
--   Shop.Empty(kit, window, ours) / Shop.Refill(window)   -- a game window emptied for ours, and given back
--   Shop.Veil(kit, window, ours) / Shop.Unveil(window)    -- the same for a window whose pieces need their parent (the
--                                   -- auction house's): hidden where they stand, never moved
--   Shop.Theirs(over, piece, yield) / Shop.Ours(over)   -- the game's own frame takes the mouse where a frame of ours
--                                   -- stands, so the game picks a thing up or lets it go, never our code (see there)
--   Shop.Size(window, w, h) / Shop.Unsize(window)
--   Shop.Desk(def)                 -- a window of ours in a game window's place for someone you deal with, in the
--                                   -- quest giver's window's make, with its opening (see there)
--   Shop.Text(parent, font, color)  -- a one-line font string
--   Shop.Upper(text)                -- upper case, A to Z only
--   Shop.Money(copper)              -- coin text at the list's font size
--   Shop.Button(parent, look, onClick)   -- look: "go" (gold, the primary action), "accent", or nil
--       button:Say(text)   button:SetOff(off)   button.tip = { title, text }
--   Shop.Chip(parent, label, onClick)    -- a pill of the family's make (a filter); chip:Say(text), chip:SetOn(on)
--   Shop.Search(parent, hint, onText)    -- a search box: the glass, a hint while empty, onText(text) as it changes
--   Shop.Stepper(parent, opts)      -- a count you step or type
--   Shop.Kicker(parent)             -- a section's name in small capitals over a hairline
--   Shop.Lines(holder, opts)        -- a game tooltip's lines laid down a holder
--   Shop.Rule(parent)               -- a hairline
--   Shop.Later(fn)                  -- runs fn once, next frame
--   Shop.Try(module, draw, say)     -- draws the layout; on error restores Blizzard's window for the session and
--                                   -- says so through say(text) (the owner's chat line)

local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors

local Shop = {}
Shy.Shop = Shop

Shop.ICON = UI.ICON_TRIM   -- trims an icon's dark rim (the same table)

local weak = { __mode = "k" }

-- The attic

local attics = setmetatable({}, weak)   -- window -> { frame, away = { piece -> { parent, level, strata } } }

local function Attic(window)
	local attic = attics[window]
	if not attic then
		attic = { frame = CreateFrame("Frame", nil, window), away = {} }
		-- The window's size, so a point Blizzard anchors "to its parent" lands where it would have.
		attic.frame:SetAllPoints(window)
		attic.frame:Hide()
		attics[window] = attic
	end
	return attic
end

-- The window's own close button stays in its window, shown, out of sight and out of the mouse's and d-pad's way:
-- the game's navigation B presses it securely there, and our × presses it too. In the attic or hidden it would do
-- nothing. Given back as the rest is.
local function Fade(holder, close)
	if holder.close then return end
	holder.close = { button = close, alpha = close:GetAlpha(), mouse = close:IsMouseEnabled() }
	close:SetAlpha(0)
	close:EnableMouse(false)
	if UI.PadSkip then UI.PadSkip(close, true) end
end
local function Unfade(holder)
	local close = holder.close
	if not close then return end
	holder.close = nil
	close.button:SetAlpha(close.alpha)
	close.button:EnableMouse(close.mouse)
	if UI.PadSkip then UI.PadSkip(close.button, false) end
end
function Shop.PutAway(window, ...)
	local attic = Attic(window)
	local close = rawget(window, "CloseButton")
	for i = 1, select("#", ...) do
		local piece = select(i, ...)
		if piece and piece == close then
			Fade(attic, close)
		elseif piece and not attic.away[piece] then
			local parent = piece:GetParent()
			-- Level relative to the parent's: the window and its children are raised on click.
			attic.away[piece] = { parent = parent, level = piece:GetFrameLevel() - parent:GetFrameLevel(), strata = piece:GetFrameStrata() }
			piece:SetParent(attic.frame)
		end
	end
end

-- only: a set of pieces, the rest left in the attic (two of ours dressing one window each bring back their own).
function Shop.BringBack(window, only)
	local attic = attics[window]
	if not attic then return end
	for piece, was in pairs(attic.away) do
		if not only or only[piece] then
			piece:SetParent(was.parent)
			piece:SetFrameLevel(math.max(0, was.parent:GetFrameLevel() + was.level))
			if piece:GetFrameStrata() ~= was.strata then piece:SetFrameStrata(was.strata) end
			for i = 1, piece:GetNumPoints() do
				local point, to, toPoint, x, y = piece:GetPoint(i)
				if to == attic.frame then piece:SetPoint(point, was.parent, toPoint, x, y) end
			end
			attic.away[piece] = nil
		end
	end
	if only then return end
	Unfade(attic)
end

-- The attic itself (a child of the window): what a caller putting every child away must leave where it is.
function Shop.AtticOf(window)
	return attics[window] and attics[window].frame or nil
end

-- True while the piece is in the attic.
function Shop.IsAway(window, piece)
	local attic = attics[window]
	return attic ~= nil and attic.away[piece] ~= nil
end

-- Theirs: the game takes the mouse on a frame of ours
--
-- Picking a thing up or letting it go changes the cursor, and the game shows or hides the action bars' empty
-- buttons inside that very call. Made from our code, the call can leave the bars' own state tainted until a
-- reload, and in a fight the game is then kept from its own bars. So in a window of the game's that ours stands
-- in, the game's own frame takes the mouse where a thing is picked up or let go, and its own code makes the call.
-- This is a layer over ours, never the only way: the frame of ours under it keeps handlers that do the same by
-- themselves, so nothing is dead where the game's frame is not over it.
--
--   Shop.Theirs(over, piece)          a button of the game's stands on `over`, a frame of ours, unseen: every click,
--                                     drag, drop and hover there is the game's. `over` is lit under the mouse and
--                                     hears the hover (its OnEnter and OnLeave)
--   Shop.Theirs(over, window, yield)  while something is held on the cursor, the game's window ours stands in lies
--                                     under `over` and takes the mouse, and the frames of ours in `yield` (a list,
--                                     read each time) take no clicks: let go there, the thing is the game's to deal with
--   Shop.Ours(over)                   ours again: the piece where it was, as it was
--
-- A button stays put whatever the game tells it next (its SetPoint, Hide and SetShown are followed), and becomes a
-- child of `over`: not for one whose own scripts ask for their parent. The window lies under ours only while
-- something is held and stands where the game put it otherwise: nothing of its own is followed, and what the game
-- reads of it (its width, for the panels beside it) stays the game's. A protected piece is moved out of a fight only.
local THEIRS = { lift = 5 }             -- frame levels a button stands over ours
local stands = setmetatable({}, weak)   -- piece -> { over, under, yield, was, lay } while it is theirs
local stood = setmetatable({}, weak)    -- over -> its piece
local followed = setmetatable({}, weak) -- button -> true: what the game tells it is followed
local waiting = {}                      -- piece -> what to do once the fight ends ("seat", or the stand to put back)
local theirs                            -- the frame that hears the cursor and the end of a fight

-- Where a frame is anchored, to put it back: {} when the game won't say.
local function Anchors(frame)
	local points = {}
	local n = frame:GetNumPoints()
	if type(n) ~= "number" or issecretvalue(n) then return points end
	for i = 1, n do
		local point, to, toPoint, x, y = frame:GetPoint(i)
		if type(point) ~= "string" or issecretvalue(point) or issecretvalue(x) or issecretvalue(y) then return {} end
		points[i] = { point, to, toPoint, x, y }
	end
	return points
end

local function Anchor(frame, points)
	frame:ClearAllPoints()
	for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
end

local function Above(frame, piece)
	local up = frame:GetParent()
	while up do
		if up == piece then return true end
		up = up:GetParent()
	end
	return false
end

local function Busy(piece)
	return piece:IsProtected() and InCombatLockdown()
end

-- A button on ours.
local function Seat(piece)
	local s = stands[piece]
	if not s or s.under or s.seating then return end
	if Busy(piece) then
		waiting[piece] = "seat"
		return
	end
	s.seating = true
	if piece:GetParent() ~= s.over then piece:SetParent(s.over) end
	-- (In ours' own layer, whatever layer the game gave it: under ours it would never get the mouse.)
	local strata = s.over:GetFrameStrata()
	if piece:GetFrameStrata() ~= strata then piece:SetFrameStrata(strata) end
	piece:SetFrameLevel(s.over:GetFrameLevel() + THEIRS.lift)
	piece:SetAlpha(0)
	piece:ClearAllPoints()
	piece:SetAllPoints(s.over)
	if not piece:IsShown() then piece:Show() end
	s.seating = false
end

-- The window under ours while something is held (s.lay: where the game had it), and back when it is let go.
local function Lay(piece, s)
	if Busy(piece) then return end
	local held = GetCursorInfo() ~= nil
	if held and not s.lay then
		local lay = Anchors(piece)
		-- (Placed nowhere the game will say, it couldn't be put back: left alone.)
		if #lay > 0 then
			s.lay = lay
			piece:ClearAllPoints()
			piece:SetAllPoints(s.over)
		end
	elseif not held and s.lay then
		Anchor(piece, s.lay)
		s.lay = nil
	end
	piece:EnableMouse(s.lay ~= nil or s.was.mouse)
	for _, frame in ipairs(s.yield or {}) do frame:SetMouseClickEnabled(s.lay == nil) end
end

local function Back(piece, s)
	if Busy(piece) then
		waiting[piece] = s
		return
	end
	local was = s.was
	if s.under then
		if s.lay then Anchor(piece, s.lay) end
		piece:EnableMouse(was.mouse)
		for _, frame in ipairs(s.yield or {}) do frame:SetMouseClickEnabled(true) end
		return
	end
	if s.over.UnlockHighlight then s.over:UnlockHighlight() end
	piece:SetParent(was.parent)
	if piece:GetFrameStrata() ~= was.strata then piece:SetFrameStrata(was.strata) end
	piece:SetFrameLevel(math.max(0, was.parent:GetFrameLevel() + was.level))
	piece:SetAlpha(was.alpha)
	Anchor(piece, was.points)   -- (with none the game would say, it waits unplaced: the game places its buttons again)
end

-- What a mouse script on the button tells ours under it: the highlight it locks or lets go (LockHighlight), and
-- the state a button in the family's make (UI.KeyPress) shows as its own, under the mouse and held. "here": under
-- the mouse if it still is (let go off it).
local TOLD = {
	OnEnter = { light = "LockHighlight", tell = true, over = true, down = false },
	OnLeave = { light = "UnlockHighlight", tell = true, over = false, down = false },
	OnMouseDown = { over = true, down = true },
	OnMouseUp = { over = "here", down = false },
	OnHide = { over = false, down = false },
}

local function Tell(piece, script)
	local s = stands[piece]
	if not s then return end
	local told = TOLD[script]
	if told.light and s.over[told.light] then s.over[told.light](s.over) end
	if told.tell then
		local tell = s.over:GetScript(script)
		if tell then tell(s.over) end
	end
	if s.over.SetMouse then
		local over = told.over
		if over == "here" then over = piece:IsMouseOver() end
		s.over:SetMouse(over, told.down)
	end
end

local function Follow(piece)
	if followed[piece] then return end
	followed[piece] = true
	for _, method in ipairs({ "SetPoint", "Hide", "SetShown" }) do hooksecurefunc(piece, method, Seat) end
	-- (The mouse is on the button, never on ours under it: ours is lit by hand and told.)
	for script in pairs(TOLD) do
		piece:HookScript(script, function(self) Tell(self, script) end)
	end
	-- The game sets a script of its button again (the trainer's swaps its hover as it turns the button on and
	-- off), and that drops every hook on it: ours go back on.
	hooksecurefunc(piece, "SetScript", function(self, script)
		if TOLD[script] then self:HookScript(script, function(me) Tell(me, script) end) end
	end)
end

local function Listen()
	if theirs then return end
	theirs = CreateFrame("Frame")
	theirs:RegisterEvent("CURSOR_CHANGED")
	theirs:RegisterEvent("PLAYER_REGEN_ENABLED")
	theirs:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			local todo = waiting
			waiting = {}
			for piece, what in pairs(todo) do
				if what == "seat" then Seat(piece) else Back(piece, what) end
			end
		end
		for piece, s in pairs(stands) do
			if s.under then Lay(piece, s) end
		end
	end)
end

function Shop.Theirs(over, piece, yield)
	local s = stands[piece]
	if s and s.over == over then
		s.yield = yield
		if s.under then Lay(piece, s) end
		return
	end
	if stood[over] then Shop.Ours(over) end
	if s then Shop.Ours(s.over) end
	local parent = piece:GetParent()
	s = {
		over = over, under = Above(over, piece), yield = yield,
		was = {
			parent = parent, level = piece:GetFrameLevel() - (parent and parent:GetFrameLevel() or 0), strata = piece:GetFrameStrata(),
			alpha = piece:GetAlpha(), mouse = piece:IsMouseEnabled(), points = Anchors(piece),
		},
	}
	stands[piece], stood[over], waiting[piece] = s, piece, nil
	Listen()
	if s.under then
		Lay(piece, s)
	else
		Follow(piece)
		Seat(piece)
	end
end

function Shop.Ours(over)
	local piece = stood[over]
	if not piece then return end
	local s = stands[piece]
	stood[over], stands[piece], waiting[piece] = nil, nil, nil
	Back(piece, s)
end

-- The window

local sizes = setmetatable({}, weak)   -- window -> Blizzard's size

function Shop.Size(window, width, height)
	if not sizes[window] then sizes[window] = { window:GetSize() } end
	local w, h = window:GetSize()
	if math.abs(w - width) < 0.5 and math.abs(h - height) < 0.5 then return end
	window:SetSize(width, height)
end

function Shop.Unsize(window)
	local was = sizes[window]
	if not was then return end
	sizes[window] = nil
	window:SetSize(was[1], was[2])
end

-- Text

function Shop.Text(parent, font, color)
	return UI.Words(parent, font, color, { wrap = false })
end

-- A to Z only: string.upper follows the machine's locale and breaks UTF-8 letters.
function Shop.Upper(text)
	return (text:gsub("[a-z]", string.upper))
end

function Shop.Money(copper)
	return UI.Money(copper, nil, 10)
end

-- A button

-- A button of the family's make (UI.KeyPress). "go", the primary action, is in the merchant's gold (its face
-- deep, its edge and words gold); "accent", the one the shop suggests, wears an edge in your color at rest.
function Shop.Button(parent, look, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(60, 18)
	b.look = look
	b.label = Shop.Text(b, UI.NameFont(UI.TYPE.note), C.text)
	b.label:SetPoint("CENTER", 0, 0)
	b:SetScript("OnClick", function(self)
		if self.off then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	b:SetScript("OnEnter", function(self)
		if self.tip then UI.Tip(self, self.tip[1], self.tip[2], { side = "TOP" }) end
	end)
	b:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	UI.KeyPress(b, { tone = look == "go" and C.alert or nil, words = b.label, sink = { b.label }, plain = true })
	if look == "accent" then UI.SetBorder(b, Theme.Accent) end

	-- Sets the text and sizes the button to it.
	function b:Say(text)
		self.label:SetText(text)
		self:SetWidth(math.ceil(self.label:GetStringWidth()) + 14)
	end
	-- Dims the button and ignores clicks; the mouse stays enabled for its tooltip.
	function b:SetOff(off)
		self.off = off and true or false
		self.dimmed = self.off
		self:SetAlpha(self.off and 0.4 or 1)
		self:SetOn(false)   -- paints it again
	end
	return b
end

-- A chip: a pill holding a word or two, lit while on (a filter); sized to its words.
function Shop.Chip(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(18)
	b.text = Shop.Text(b, UI.NameFont(UI.TYPE.small), C.text)
	b.text:SetPoint("CENTER", 0, 0)
	function b:Say(text)
		self.text:SetText(text)
		self:SetWidth(math.ceil(self.text:GetStringWidth()) + 18)
	end
	b:Say(label or "")
	UI.KeyPress(b, { words = b.text, sink = { b.text }, plain = true })
	b:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	return b
end

-- A search box: the lens at its left, a hint while it is empty, a cross to clear it, and a line of your color
-- along its foot while it has the keys. onText(text) as it changes, trimmed.
function Shop.Search(parent, hint, onText)
	local tall = UI.HEAD.window.control
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(150, tall)
	box:SetAutoFocus(false)
	box:SetFontObject(UI.TextFont(UI.TYPE.note))
	box:SetTextInsets(22, 20, 0, 0)
	box:SetMaxLetters(40)
	UI.Skin(box, C.bg, C.border)
	if UI.Field then UI.Field(box) end
	box.glass = box:CreateTexture(nil, "OVERLAY")
	box.glass:SetSize(11, 11)
	box.glass:SetPoint("LEFT", 6, 0)
	if Shy.Skin and Shy.Skin.GLYPH and Shy.Skin.GLYPH.lens then
		UI.Mipped(box.glass, Shy.Skin.GLYPH.lens)
	else
		box.glass:SetAtlas("common-search-magnifyingglass")
		box.glass:SetDesaturated(true)
	end
	UI.Tint(box.glass, C.dim)
	box.hint = Shop.Text(box, UI.TextFont(UI.TYPE.note), C.dim)
	box.hint:SetPoint("LEFT", 22, 0)
	box.hint:SetText(hint)

	local clear = CreateFrame("Button", nil, box)
	clear:SetSize(tall, tall)
	clear:SetPoint("RIGHT")
	clear.glyph = clear:CreateTexture(nil, "OVERLAY")
	if UI.CLOSE_GLYPH then UI.Mipped(clear.glyph, UI.CLOSE_GLYPH) end
	clear.glyph:SetSize(8, 8)
	clear.glyph:SetPoint("CENTER")
	UI.Tint(clear.glyph, C.dim)
	clear:SetScript("OnEnter", function(self) UI.Tint(self.glyph, C.head) end)
	clear:SetScript("OnLeave", function(self) UI.Tint(self.glyph, C.dim) end)
	clear:SetScript("OnClick", function()
		box:SetText("")
		box:SetFocus()
	end)
	clear:Hide()
	box.clear = clear

	local line = box:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", 1, 1)
	line:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(line, Theme.Accent)
	line:SetAlpha(0)
	box.line = line
	local share, goal = 0, 0
	local Grow = Shy.Clocked("shop: search focus line", function(self, elapsed)
		local step = (elapsed or 0.016) / 0.18
		share = goal > share and math.min(goal, share + step) or math.max(goal, share - step)
		local eased = 1 - (1 - share) ^ 3
		local w = self:GetWidth()
		if issecretvalue(w) or not w or w <= 2 then w = 150 end
		line:SetWidth(math.max(1, eased * (w - 2)))
		line:SetAlpha(eased)
		if share == goal then self:SetScript("OnUpdate", nil) end
	end)
	local function Lit(on)
		goal = on and 1 or 0
		UI.Tint(box.glass, on and C.head or C.dim)
		UI.SetBorder(box, on and C.hot or C.border)
		box:SetScript("OnUpdate", Grow)
	end

	box:SetScript("OnEscapePressed", function(self)
		if self:GetText() ~= "" then
			self:SetText("")
		else
			self:ClearFocus()
		end
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEditFocusGained", function() Lit(true) end)
	box:SetScript("OnEditFocusLost", function() Lit(false) end)
	box:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or "")
		self.hint:SetShown(text == "")
		clear:SetShown(text ~= "")
		onText(text)
	end)
	return box
end

-- Lines

function Shop.Rule(parent)
	local rule = parent:CreateTexture(nil, "ARTWORK")
	rule:SetHeight(1)
	UI.Paint(rule, C.border, UI.RULE.line)
	return rule
end

-- Refreshing

-- With Blizzard's children in the attic, an error in our layout would leave an unusable window.
-- On error the module is off for the session and Blizzard's window is restored; the saved
-- setting is untouched, so the next load tries again.
function Shop.Try(module, draw, say)
	if module.failed then return end
	if xpcall(draw, geterrorhandler()) then return end
	module.failed = true
	module.IsOn = function() return false end
	module:Refresh()
	if say then say(module.title:lower() .. ": hit an error, so this window is back to default until you reload.") end
end

-- Update events arrive many times a frame (every bag slot of a sale): lay out once, next frame.
function Shop.Later(fn)
	local waiting = false
	local function Run()
		waiting = false
		fn()
	end
	return function()
		if waiting then return end
		waiting = true
		C_Timer.After(0, Run)
	end
end

-- A kicker: a section's name in small capitals over a hairline that runs out to the right, a few quiet words after it.
--   local k = Shop.Kicker(parent)   k:Say(word, aside, color)
function Shop.Kicker(parent)
	local k = CreateFrame("Frame", nil, parent)
	k:SetHeight(18)
	k.text = Shop.Text(k, UI.NameFont(UI.TYPE.tiny), C.dim)
	k.text:SetPoint("TOPLEFT")
	k.aside = Shop.Text(k, UI.NameFont(UI.TYPE.small), C.dim)
	k.aside:SetPoint("LEFT", k.text, "RIGHT", 6, 0)
	k.rule = k:CreateTexture(nil, "ARTWORK")
	k.rule:SetPoint("TOPLEFT", 0, -15)
	k.rule:SetPoint("TOPRIGHT", 0, -15)
	k.rule:SetHeight(1)
	k.rule:SetColorTexture(1, 1, 1, 1)
	function k:Say(word, aside, color)
		self.text:SetText(Shop.Upper(word))
		self.aside:SetText(aside or "")
		if color and color.GetRGB then self.aside:SetTextColor(color:GetRGB()) else UI.Ink(self.aside, color or C.dim) end
		local e = C.border
		Shy.Gradient(self.rule, "HORIZONTAL", e[1], e[2], e[3], 1, e[1], e[2], e[3], 0)
	end
	return k
end

-- A count you step or type: one plate holding a step at either end of the number and, with opts.max, a word past
-- a hairline at its right end that takes the count to its most. Digits only, read as you type; Enter or a click
-- away settles it within its bounds and onto a whole step, Escape puts back what was there.
--   local s = Shop.Stepper(parent, { width = 128, height = 22, max = "Max", onChange = function(n) end })
--   s:Set(n, least, most, step)   -- the count, its bounds, and what a press adds (a typed number is cut down to one)
--   s:Get()                       s.box: the edit box; s.less, s.more, s.max: its keys (.off while one can't go on)
function Shop.Stepper(parent, opts)
	opts = opts or {}
	local tall = opts.height or 22
	local s = UI.KeyPlate(CreateFrame("Button", nil, parent))
	s.n, s.least, s.most, s.step = 1, 1, 999, 1
	local STEP = 26                      -- a step's width
	local WORD = opts.max and 40 or 0    -- the word's
	local ROOM = 40                      -- the number's, at the least: four digits whole
	s:SetSize(math.max(opts.width or 96, STEP * 2 + WORD + ROOM), tall)
	local function Within(n)
		n = math.max(s.least, math.min(s.most, n))
		if s.step > 1 then n = math.max(s.least, math.floor(n / s.step) * s.step) end
		return n
	end
	local function Show()
		if not s.box:HasFocus() then s.box:SetText(tostring(s.n)) end
		s.less:SetOff(s.n <= s.least)
		s.more:SetOff(s.n >= s.most)
		if s.max then s.max:SetOff(s.n >= s.most) end
	end
	local function Take(n)
		if n == s.n then return Show() end
		s.n = n
		Show()
		if opts.onChange then opts.onChange(n) end
	end
	-- A key on the plate: its sign or word alone, brighter under the mouse, faint while it can't go on. to(): the
	-- count a press asks for.
	local function Key(sign, size, wide, side, x, to)
		local b = CreateFrame("Button", nil, s)
		b:SetSize(wide, tall)
		b:SetPoint(side, x, 0)
		b.text = Shop.Text(b, UI.NameFont(size), C.dim)
		b.text:SetPoint("CENTER", 0, size > 12 and 1 or 0)
		b.text:SetText(sign)
		b:SetScript("OnClick", function(self)
			if self.off then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			s.box:ClearFocus()
			Take(Within(to()))
		end)
		b:SetScript("OnEnter", function(self) if not self.off then UI.Ink(self.text, C.hot) end end)
		b:SetScript("OnLeave", function(self) UI.Ink(self.text, self.off and C.border or C.dim) end)
		function b:SetOff(off)
			self.off = off
			UI.Ink(self.text, off and C.border or C.dim)
		end
		return b
	end
	s.less = Key("\226\136\146", 15, STEP, "LEFT", 0, function() return s.n - s.step end)
	s.more = Key("+", 15, STEP, "RIGHT", -WORD, function() return s.n + s.step end)
	if opts.max then
		s.max = Key(opts.max, 11, WORD, "RIGHT", 0, function() return s.most end)
		s.rule = s:CreateTexture(nil, "OVERLAY")
		s.rule:SetSize(1, tall - 10)
		s.rule:SetPoint("RIGHT", -WORD, 0)
		UI.Paint(s.rule, C.border, UI.RULE.line)
	end
	local box = CreateFrame("EditBox", nil, s)
	box:SetPoint("TOPLEFT", STEP, 0)
	box:SetPoint("BOTTOMRIGHT", -(STEP + WORD), 0)
	box:SetFontObject(UI.NameFont(UI.TYPE.label))
	Theme.Wear(box)
	UI.Ink(box, C.head)
	box:SetJustifyH("CENTER")
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(4)
	box:SetScript("OnEditFocusGained", function(self)
		self.was = s.n
		self:HighlightText()
		s:SetTone(Theme.Accent, true)
	end)
	box:SetScript("OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
		s:SetTone(Theme.Accent, false)
		Take(Within(s.n))
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self)
		local was = self.was or s.n
		self:ClearFocus()
		Take(Within(was))
	end)
	box:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		local n = tonumber(self:GetText())
		if n and n >= 1 then
			n = math.min(s.most, n)
			if n ~= s.n then
				s.n = n
				if opts.onChange then opts.onChange(n) end
			end
		end
	end)
	s.box = box

	function s:Set(n, least, most, step)
		self.step = math.max(1, step or 1)
		self.least = math.max(1, least or 1)
		self.most = math.max(self.least, most or 999)
		self.n = Within(n or self.least)
		Show()
	end
	function s:Get() return self.n end
	s:Set(1)
	return s
end

-- A game tooltip's lines laid down a holder as the game colors them: one alone wraps to the holder's width (a Use:
-- line runs long), one with words at its right stays a line, cut short of them.
--   local lines = Shop.Lines(holder, { font = 12, pad = 10, gap = 2 })
--   local tall, shown = lines:Lay(data, from, width, room)   -- data: C_TooltipInfo's table; from: the first line laid
--                                         -- (2: past the name); room: the most height; tall: what they took
function Shop.Lines(holder, opts)
	opts = opts or {}
	local font, pad, gap = opts.font or 12, opts.pad or 10, opts.gap or 2
	local lines = { rows = {} }
	local function Row(i)
		local row = lines.rows[i]
		if not row then
			row = { left = Shop.Text(holder, UI.TextFont(font), C.text), right = Shop.Text(holder, UI.TextFont(font), C.text) }
			row.right:SetJustifyH("RIGHT")
			row.left:SetSpacing(2)
			lines.rows[i] = row
		end
		return row
	end
	function lines:Lay(data, from, width, room)
		local list = (type(data) == "table" and not issecretvalue(data) and data.lines) or {}
		room = room or 4000
		local used, y = 0, pad
		local inner = width - 2 * pad
		local line = font + 3
		for i = from or 1, #list do
			local said = list[i]
			local left = said and said.leftText
			if type(left) == "string" and not issecretvalue(left) and left:find("%S") and y + line <= room then
				used = used + 1
				local row = Row(used)
				local right = said.rightText
				right = type(right) == "string" and not issecretvalue(right) and right or ""
				row.left:SetWidth(right ~= "" and math.floor(inner * 0.65) or inner)
				row.left:SetWordWrap(right == "")
				row.left:SetMaxLines(right == "" and math.max(1, math.floor((room - y) / line)) or 1)
				row.left:SetText(left)
				row.left:ClearAllPoints()
				row.left:SetPoint("TOPLEFT", holder, "TOPLEFT", pad, -y)
				row.right:SetText(right)
				row.right:ClearAllPoints()
				row.right:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -pad, -y)
				local color = said.leftColor
				if type(color) == "table" and color.GetRGB then row.left:SetTextColor(color:GetRGB()) else UI.Ink(row.left, C.text) end
				color = said.rightColor
				if type(color) == "table" and color.GetRGB then row.right:SetTextColor(color:GetRGB()) else UI.Ink(row.right, C.text) end
				row.left:Show()
				row.right:Show()
				local tall = row.left:GetStringHeight()
				tall = (issecretvalue(tall) or not tall) and line or math.ceil(tall)
				y = y + math.max(line, tall) + gap
			end
		end
		for i = used + 1, #self.rows do
			self.rows[i].left:Hide()
			self.rows[i].right:Hide()
		end
		return used > 0 and y + pad - gap or 0, used
	end
	return lines
end

-- A game window emptied for a window of ours to stand in: every child of it but `ours` in the attic, the art drawn
-- on it hidden through the kit (which puts it back), no mouse. Shop.Refill gives it all back.
local mice = setmetatable({}, weak)    -- window -> { mouse, wheel } as it was

function Shop.Empty(kit, window, ours)
	local attic = Shop.AtticOf(window)
	local kids = {}
	for _, kid in ipairs({ window:GetChildren() }) do
		if kid ~= ours and kid ~= attic and not kid:IsForbidden() then kids[#kids + 1] = kid end
	end
	Shop.PutAway(window, unpack(kids))
	for _, region in ipairs({ window:GetRegions() }) do kit:Hide(region) end
	if not mice[window] then mice[window] = { window:IsMouseEnabled(), window:IsMouseWheelEnabled() } end
	window:EnableMouse(false)
	window:EnableMouseWheel(false)
end

function Shop.Refill(window)
	Shop.BringBack(window)
	local was = mice[window]
	if not was then return end
	mice[window] = nil
	window:EnableMouse(was[1])
	window:EnableMouseWheel(was[2])
end

-- A game window veiled for a window of ours, for one whose pieces ask their parent for the window (the auction house's
-- every frame calls GetParent() for it, so none may be moved to the attic): each child but `ours` stays where it is and
-- is hidden, again whenever the game shows it; the art on the window is hidden through the kit; no mouse.
-- Shop.Unveil shows again what it hid and gives the mouse back. Children the game makes later are veiled at the next
-- Shop.Veil (the owner calls it at each opening).
local veiled = setmetatable({}, weak)   -- window -> { on, kids = { kid -> true } }

function Shop.Veil(kit, window, ours)
	local v = veiled[window]
	if not v then
		v = { kids = {}, hid = {} }
		veiled[window] = v
	end
	v.on = true
	local close = rawget(window, "CloseButton")
	for _, kid in ipairs({ window:GetChildren() }) do
		if kid == close then
			Fade(v, close)
		elseif kid ~= ours and not kid:IsForbidden() then
			if not v.kids[kid] then
				v.kids[kid] = true
				kid:HookScript("OnShow", function(self)
					if v.on then
						v.hid[self] = true
						self:Hide()
					end
				end)
			end
			if kid:IsShown() then
				v.hid[kid] = true
				kid:Hide()
			end
		end
	end
	for _, region in ipairs({ window:GetRegions() }) do kit:Hide(region) end
	if not mice[window] then mice[window] = { window:IsMouseEnabled(), window:IsMouseWheelEnabled() } end
	window:EnableMouse(false)
	window:EnableMouseWheel(false)
end

-- (What it hid is shown again; the window's art comes back with the owner's kit:Restore.)
function Shop.Unveil(window)
	local v = veiled[window]
	if v then
		v.on = false
		for kid in pairs(v.hid) do kid:Show() end
		wipe(v.hid)
		Unfade(v)
	end
	local was = mice[window]
	if not was then return end
	mice[window] = nil
	window:EnableMouse(was[1])
	window:EnableMouseWheel(was[2])
end

-- A desk: a window of our own in a game window's place for someone you deal with (a vendor, a trainer), in the make of
-- the quest giver's window (Shy.Talk.Shell: the band with their face, the foot, the plain ground), so a talk that
-- leads to it turns into it where it stands. It is the game window's child, so it opens and closes with it, and it
-- flows.
--   local desk = Shop.Desk({
--       id = "shyskin.merchant", title = "Vendor",   -- its place in the layout, and its name there
--       frame = function() return MerchantFrame end,  -- the game's window
--       on = function() return M.on end,              -- the module paints
--       try = function(fn) Shop.Try(M, fn) end,       -- how a draw of the module's is run
--       glyph = "coin",                               -- the mark at the face's corner (one of Shy.Hover's)
--       portrait = "Interface\\Icons\\...",         -- the picture in a look's round portrait
--       width, height, least = { w, h },              -- its made and least size (the talk window's, unless told)
--       flow = function() end,                        -- dragged to another size
--       close = function() end,                       -- closed by its ×: leave them
--   })
--   desk.box, desk.shell, desk.driver
--   desk:Meet(unit, visit) -> role, place   -- the header names them, the band says who they are (kept in visit.role
--                                           -- once the game's tooltip knows) or where you are; each draw
--
-- The opening. The owner says what moves:
--   desk.Pieces = function(list) return list end          -- what comes a line after a line: each a .line (0 first).
--                                                         -- list: the desk's own, empty, to fill (nothing made a frame)
--   desk.Firsts = function(list) return list end          -- what comes with the first line (one that .dims or is
--                                                         -- .off stands at 0.4 while it can't be pressed); list the same
--   desk.risers = { { frame, parent, x, y }, ... }        -- what rises into place: frame's TOPLEFT on parent's
--   desk.Draw = function() end                            -- lays the window out again (at each size of a glide)
--   desk.First = function() return control end            -- where the gamepad starts as a visit begins: what you
--                                                         -- came for (your guide's flight); else the first thing in
--                                                         -- its body in reading order
--   desk:Begin(unit)   -- a visit begins (the game's window shows). After a talk in a window (Shy.Talk.Yield) this
--                      -- one stands at once where that stood and glides to its own place and size where they
--                      -- differ, only its body and foot arriving; after none it fades in
--   desk:Motion()      -- everything at its moment of the opening, or as it stands once that is over: after each draw
--   desk:Rest()        -- the opening is over or cut short: the visit ended, the module stood down
local Desk = {}
Desk.__index = Desk
-- The window's own fade (after no talk), a piece's fade, the gap from a line to the next and the longest any line
-- waits, how far the risers rise, and the glide from where a talk stood.
Shop.MOVE = { fade = UI.MOTION.fade, cascade = 0.2, stagger = 0.025, most = 0.3, rise = 8, glide = 0.24 }
local MOVE = Shop.MOVE

local function Ease(k)
	k = math.max(0, math.min(1, k))
	return 1 - (1 - k) ^ 3
end

function Shop.Desk(def)
	local WIN = Shy.Talk.WIN
	local frame = def.frame()
	local least = def.least or WIN.least
	local desk = setmetatable({ def = def }, Desk)
	local box = UI.Window({
		id = def.id, title = def.title, width = def.width or WIN.w, height = def.height or WIN.h, portrait = def.portrait,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return def.on() == true end,
		-- (No way back to the talk before it: the game keeps that to itself, ReopenInteraction being refused to addons.)
		-- Its ×: the game's own close of the window it stands in, pressed securely, so the game closes its window its
		-- own way, at a click or the gamepad's B alike. Closed from our code instead, the game's closing (its gamepad
		-- state among it) would run as ours, and the gamepad's keys could stay with the window gone.
		head = { size = "window", title = " ",
			close = { press = frame.CloseButton, name = "ShyDeskClose" .. (tostring(def.id or ""):gsub("%W", "")) } },
		hang = true,
		grip = { flow = function() if def.flow then def.flow() end end, min = { least[1], least[2] } },
		-- Closed by its ×: they are left, as the game's window leaves them.
		onClose = function()
			if def.on() and frame:IsShown() then def.close() end
		end,
	})
	UI.WindowIn(box, frame)
	desk.box = box
	-- (Where the pad goes as the game's window comes back to the focus, a window over it closed: the desk's first.)
	UI.PadFirst(box, function() return desk.First and desk.First() or nil end)
	desk.driver = CreateFrame("Frame", nil, box)
	desk.shell = Shy.Talk.Shell(box)
	desk.shell:Sign(nil, nil, def.glyph)
	-- The opening's frame: the window, then everything in it, at this moment of it.
	local function Step()
		local now = desk.motion
		local t = now.t
		if now.fresh then box:SetAlpha(Ease(t / MOVE.fade)) end
		if now.from then
			desk:Glide(Ease(t / MOVE.glide))
			if now.sized and desk.Draw then desk.Draw() end   -- laid again at each size on the way
		end
		if t >= MOVE.most + MOVE.cascade and t >= MOVE.glide then desk:Rest() else desk:Motion() end
	end
	desk.Tick = Shy.Clocked("shop: a window opening", function(_, elapsed)
		local now = desk.motion
		if not now then return desk:Rest() end
		now.t = now.t + elapsed
		def.try(Step)
	end)
	return desk
end

function Desk:Meet(unit, visit)
	local shell, title = self.shell, self.box.head.title
	local name = UnitName(unit)
	if issecretvalue(name) or name then title:SetText(name) else title:SetText("") end
	if not visit.role then
		local who = shell:Who(unit)   -- asked again until the tooltip's data is there
		if who ~= "" then visit.role = who end
	end
	local role, place = visit.role or "", GetMinimapZoneText() or ""
	shell.role:SetText(role ~= "" and role or place)
	return role, place
end

-- (One that can't be pressed stands dim: a button that says so by .off, or by .dims and the game's own word.)
local function Dim(piece)
	return (piece.off or piece.dimmed or (piece.dims and not piece:IsEnabled())) and 0.4 or 1
end
local NONE = {}

-- A desk's list of pieces (its Pieces or Firsts): the owner is handed a list of the desk's own, emptied, to fill and
-- return, so a frame of the opening makes nothing. (One that returns a list of its own works as well.)
local function Listed(desk, fn, key)
	if not fn then return NONE end
	local list = desk[key]
	if not list then
		list = {}
		desk[key] = list
	end
	for i = #list, 1, -1 do list[i] = nil end
	return fn(list) or NONE
end

function Desk:Motion()
	local t = self.motion and self.motion.t
	for _, piece in ipairs(Listed(self, self.Pieces, "piecesList")) do
		piece:SetAlpha(Dim(piece) * (t and Ease((t - math.min((piece.line or 0) * MOVE.stagger, MOVE.most)) / MOVE.cascade) or 1))
	end
	local lift = t and -MOVE.rise * (1 - Ease(t / (MOVE.most + MOVE.cascade))) or 0
	for _, riser in ipairs(self.risers or NONE) do
		riser[1]:ClearAllPoints()
		riser[1]:SetPoint("TOPLEFT", riser[2], "TOPLEFT", riser[3] or 0, (riser[4] or 0) + lift)
	end
	local first = t and Ease(t / MOVE.cascade) or 1
	for _, piece in ipairs(Listed(self, self.Firsts, "firstsList")) do piece:SetAlpha(Dim(piece) * first) end
end

function Desk:Rest()
	local glided = self.motion and self.motion.from
	self.motion = nil
	self.driver:SetScript("OnUpdate", nil)
	self.box:SetAlpha(1)
	if glided then Shy.HUD.Apply(self.box) end   -- its own place and size again (the glide ended on them)
	self:Motion()
end

-- The window on its way from where the talk stood to its own place, k of the way there.
function Desk:Glide(k)
	local m, box = self.motion, self.box
	-- (A fight begun on the way: a guarded window stays where it got to, and is placed as the fight ends, HUD.Apply.)
	if InCombatLockdown() and box:IsProtected() then return end
	local a, b, s = m.from, m.to, m.scale
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (a[1] + (b[1] - a[1]) * k) / s, (a[2] + (b[2] - a[2]) * k) / s)
	if m.sized then box:SetSize((a[3] + (b[3] - a[3]) * k) / s, (a[4] + (b[4] - a[4]) * k) / s) end
end

function Desk:Begin(unit)
	local box = self.box
	if self.motion then self:Rest() end
	local left, top, wide, tall = Shy.Talk.Yield()
	local m = { t = 0, fresh = left == nil }
	self.motion = m
	-- (A window with a secure × is guarded by the game: in a fight it can't be moved, so it opens where it stands,
	-- fading in, rather than gliding from the talk before it.)
	if left and InCombatLockdown() and box:IsProtected() then left, m.fresh = nil, true end
	if left then
		local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local l, t, w, h = box:GetLeft(), box:GetTop(), box:GetWidth(), box:GetHeight()
		local known = true
		for _, n in ipairs({ l or false, t or false, w or false, h or false, s or false }) do
			if issecretvalue(n) or type(n) ~= "number" then known = false end
		end
		if known then
			l, t, w, h = l * s, t * s, w * s, h * s
			local sized = math.abs(w - wide) > 0.5 or math.abs(h - tall) > 0.5
			if sized or math.abs(l - left) > 0.5 or math.abs(t - top) > 0.5 then
				m.from, m.to, m.scale, m.sized = { left, top, wide, tall }, { l, t, w, h }, s, sized
				self:Glide(0)
			end
		end
	end
	box:SetAlpha(m.fresh and 0 or 1)
	self.shell:Head(unit)
	self.driver:SetScript("OnUpdate", self.Tick)
	-- In gamepad mode the navigation has the game's window this one stands in: it starts where the desk says
	-- (desk.First: what you came for), else on the first thing in its body in reading order, never the head's ×.
	local x = box.head and box.head.close
	if type(x) == "table" and x.GetObjectType then UI.PadSkip(x, true) end
	UI.PadAim(self.def.frame(), function() return (self.First and self.First()) or UI.PadStart(box) end)
end
