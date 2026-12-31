-- Piece headers, the tools in them, folding, and rows that fit their piece.
--
-- UI.PieceHead builds the header strip of a HUD piece: the title, the fold caret and the light under the mouse. The
-- quest card, the menu drawer, the minimap and the meters all use it, so they line up in every look. Everything in
-- a header is centered on UI.PieceMid, between UI.PieceLeft and UI.PieceRight.
--
-- "House" is the frame that draws the piece's background: a UI.Panel with a title, or a kit plate with one.
-- "Dress" is what a look says a piece's header looks like (UI.PieceDress). It can replace the caret with a button.
--
-- A folded piece is only its header, UI.FOLDED tall. The caret points down while open and right while folded. In an open
-- piece the header's content is centered above the accent line. Folded, there is no line, so it's centered in the box.
--
--   local head = UI.PieceHead(house, opts)
--     opts.button  the frame that takes clicks and hover. Its scripts are kept; the head hooks OnEnter and OnLeave.
--                  The caller handles the click and calls head:Set. nil: no caret and no mouse.
--     opts.title   the title's text
--     opts.named   true: keep opts.title even where a dress has a title for this header
--     opts.ink     the title's color, a color table or a function
--     opts.words   use this font string of a game frame as the title, until head:Release. With it, opts.kit is the
--                  kit that remembers its font and color, and opts.stand = false leaves its position alone.
--     opts.fold    false: start without the caret (see SetFoldable). "right": put the caret at the header's right end
--                  and don't light the title, for a title that opens a menu
--     opts.fit     false: never shorten the title
--     opts.lead    space left of the title, for a control there
--     opts.box     the HUD piece the header belongs to
--     opts.lay     function(head), called after each head:Place to position the caller's parts
--   head:Left()  head:Right()     how far the header's content starts in from the house's sides
--   head:Mid()                    the middle of the header, down from the house's top
--   head:Stand(region, point, side, x)   anchor a region in the header, x in from that side (negative: outward)
--   head:Point(point, side, x)    the same place as anchor values, for a kit's Place
--   head:Place()                  lay the header out again
--   head:Release()                stop using it; game words get their font and color back
--   head:Set(open)                turn the caret, and center the header's content for an open or a folded piece
--   head:SetAlone(on)             the header is all of its box though the piece is open: nothing is below it, or the rest is
--                                 in another box. Its content is centered as in a folded piece
--   head:SetBox(box)              change opts.box
--   head:SetUnder(on)             the header is below what it folds, so the caret points up while open
--   head:SetTitle(text)   head:SetLead(x)   head:SetShown(on)
--   head:SetFoldable(on, held)    false hides the caret and ignores clicks. held: the button still takes the mouse,
--                                 for a drag or a menu
--   head:SetRoom(width)           shorten the title so it and the caret end within width of the house's left side.
--                                 nil: no limit
--   head:Need()                   the width that shows the whole title and caret, or nil if it can't be measured
--   head:After()                  where the title and caret end now, from head:Left()
--   head:Ends()                   where the whole title and caret would end, from the house's left side, or nil
--   head:SetSeat(seat)            move the title onto another frame (see below). nil: back to the header
--   head:FoldRoom()               the space a caret at the right end takes, in from head:Right(). 0: none there
--   head:Mark()                   the caret or the dress's button, and true if it's the button. nil: none shown
--   head:MarkIn()                 how far that mark reaches in from head:Right(). nil: nothing at the right end
--   UI.PieceHeadOn(house)         the head on a house, or nil
--   UI.PieceFlat(house)           whether the header on this house is all of its box: folded, or head:SetAlone
--   UI.PieceKeyed(h)              whether the header on look housing `h` can fold, so a dress leaves its button room
--   UI.FoldLine(house, open)      show the accent line under the header while open, hide it while folded
--   UI.FOLDED                     a folded piece's height

local Shy = Shy
local UI = Shy.UI
local C = UI.colors

UI.FOLD_EDGE = 2                                    -- the edge under a folded header, as thick as UI.Panel's top edge
UI.FOLDED = UI.HEAD_STRIP + UI.FOLD_EDGE

local SIZE = UI.HEAD.piece
local GAP = 5                                       -- between the title and its caret
local OPEN, SHUT, UP = 0, math.pi / 2, math.pi      -- the caret's rotation: down, right, up
local WASH = UI.HOVER.row                           -- alpha of the light under the mouse

local heads = setmetatable({}, { __mode = "k" })    -- every head in use
local housed = setmetatable({}, { __mode = "k" })   -- house -> its head
-- button -> { wash, caret, head }. A kit's repaint makes a new head on the same button, which reuses these textures.
-- Values are weak too; the button's OnEnter and OnLeave hooks keep each record alive.
local kept = setmetatable({}, { __mode = "kv" })

-- A font string's unbounded width, measured only when its text or font changed. May return nil or a secret value.
-- The cache isn't kept on the font string because it can belong to a game frame.
local measured = setmetatable({}, { __mode = "k" })
local function Said(fs)
	local text, path, size, flags = fs:GetText(), fs:GetFont()
	if issecretvalue(text) then return fs:GetUnboundedStringWidth() end
	local m = measured[fs]
	if m and m.text == text and m.path == path and m.size == size and m.flags == flags then return m.wide end
	local wide = fs:GetUnboundedStringWidth()
	if wide == nil or issecretvalue(wide) then return wide end
	m = m or {}
	measured[fs] = m
	m.text, m.path, m.size, m.flags, m.wide = text, path, size, flags, wide
	return wide
end

-- Lays the head's tools again, with the arguments UI.HeadTools last got.
local function Relay(self)
	local laid = self.laid
	if laid then UI.HeadTools(self.house, laid.tools, laid.x, laid.wide) end
end

-- The header's strip and accent line. UI.Panel keeps them as shyStrip and shyLine, a kit plate as strip and line.
local function Strip(house)
	return house.shyStrip or (house.headStripTop and house.strip) or nil
end
local function Line(house)
	return house.shyLine or (house.headStripTop and house.line) or nil
end

local Head = {}
Head.__index = Head

function Head:Left() return UI.PieceLeft(self.house) end
function Head:Right() return UI.PieceRight(self.house) end
function Head:Mid() return UI.PieceMid(self.house) end

function Head:Point(point, side, x)
	return UI.PiecePoint(point, self.house, side, x)
end

function Head:Stand(region, point, side, x)
	UI.OnPiece(region, point, self.house, side, x)
end

-- Sizes the title to its text, shortened to the room it has.
local function Fit(self)
	if not self.fit then return end
	local title, seat = self.title, self.seat
	title:SetWidth(0)
	if seat then
		title:SetWidth(math.max(1, math.min(title:GetUnboundedStringWidth(), seat.room)))
		return
	end
	if not self.room then return end
	local most = self.room - self:Left() - self.lead - GAP - SIZE.glyph
	title:SetWidth(math.max(1, math.min(title:GetUnboundedStringWidth(), most)))
end

-- Dressed returns the dress's `head` table and the dress itself, or nil when the look has none for this piece.
local function House(house)
	return house.shyLook or (type(house.look) == "table" and house.look) or house
end
local function Dressed(self)
	local h = House(self.house)
	local dress = h.is and h.headStripH0 and UI.Dressed(h.is)
	if not (dress and dress.head) then return nil end
	return dress.head, dress
end

-- Whether the dress's fold button replaces the caret.
local function Keyed(self)
	return self.worn ~= nil and self.worn.fold ~= nil and self.caret ~= nil
end

-- Shows the dress's fold button at the header's right, or hides it when it isn't used.
local function Key(self)
	if not self.button then return end
	local head, dress = self.worn, self.dress
	local on = Keyed(self) and self.foldable and self.shown
	local art = UI.DressKey(self.button, dress, on and head.fold or nil, self.open and "open" or "shut")
	self.key = art
	if not art then return end
	-- Draw it pressed while the mouse is down. Hooked one frame later, because the caller may still SetScript on the
	-- button, which would drop the hooks.
	local on = kept[self.button]
	if on and not on.pressHooked then
		on.pressHooked = true
		local button = self.button
		local function Press(down)
			local key = on.head and on.head.key
			if key then key:Press(down) end
		end
		C_Timer.After(0, function()
			button:HookScript("OnMouseDown", function() Press(true) end)
			button:HookScript("OnMouseUp", function() Press(false) end)
		end)
	end
	-- A kit plate may cover only part of a game window (bounds.to).
	local bounds = self.house.bounds
	local to = bounds and (bounds.to or bounds.owner) or self.house
	art.up:ClearAllPoints()
	art.up:SetPoint("RIGHT", to, "TOPRIGHT", head.fold.x or 0, -head.tall / 2)
	art:Light(self.hot)
end

-- Applies the look's dress to the title and the fold mark, or takes it off again.
local function Wear(self)
	local head, dress = Dressed(self)
	if head == self.worn then
		if head then Key(self) end
		return
	end
	self.worn, self.dress = head, dress
	local title = self.title
	UI.DressWords(title, head and head.words or nil)
	if not head then UI.Ink(title, self.ink or C.text) end
	if self.said then title:SetText(head and dress.title and not self.named and _G[dress.title] or self.said) end
	if self.caret then
		self.caret:SetShown(not Keyed(self) and self.foldable and self.shown)
		self.wash:Hide()
		self.hot = false
	end
	Key(self)
end

-- Shows or hides the caret. With a seat it shows only under the mouse, and only if the seat has room.
local function Caret(self)
	local on = self.shown and self.foldable and not Keyed(self)
	local seat = self.seat
	if on and seat then
		on = self.hot and seat.x + self.title:GetStringWidth() + GAP + SIZE.glyph <= seat.free
	end
	self.caret:SetShown(on and true or false)
end

-- Whether the caret is at the header's right end.
local function Ended(self)
	return self.atRight and self.caret ~= nil and not Keyed(self)
end

function Head:Place()
	Wear(self)
	self.dropAt = UI.HeadDrop(self.house)   -- UI.HeadAgain places the head again if this changes
	local seat = self.seat
	if seat then
		self.title:ClearAllPoints()
		self.title:SetPoint("LEFT", seat.to, "LEFT", seat.x, seat.y or 0)
	elseif self.standTitle then
		self:Stand(self.title, "LEFT", "LEFT", self.lead)
	end
	if self.atRight and self.caret then self:Stand(self.caret, "RIGHT", "RIGHT", 0) end
	Fit(self)
	if seat and self.caret then Caret(self) end
	if self.lay then self.lay(self) end
	Relay(self)
end

function Head:SetHot(on)
	on = on and self.foldable and self.shown or false
	if on == self.hot then return end
	self.hot = on
	-- With a dress only the fold button lights.
	if self.worn then
		if self.key then self.key:Light(on) end
		return
	end
	self.wash:SetShown(on)
	-- With the caret at the right end, the title is a menu button that lights itself.
	if not self.atRight then UI.Ink(self.title, on and C.hot or self.ink or C.text) end
	UI.Tint(self.caret, on and C.hot or C.text, 1)
	if self.seat then Caret(self) end
end

-- Moves the title onto another frame, such as the minimap's name plate in a round look. nil: back to the header.
--   seat.to      the frame. The light under the mouse covers it.
--   seat.x       the title's left on it
--   seat.y       how far above the frame's middle the title is. nil: 0
--   seat.room    the title's maximum width
--   seat.free    how far from the frame's left the caret may reach
--   seat.words   the title's lettering, for UI.DressWords
-- Call it again after changing a number in the same table.
function Head:SetSeat(seat)
	if seat == nil and self.seat == nil then return end
	self.seat = seat
	local title = self.title
	UI.DressWords(title, seat and seat.words or self.worn and self.worn.words or nil)
	if not self.worn then UI.Ink(title, self.hot and C.hot or self.ink or C.text) end
	if self.wash then
		self.wash:ClearAllPoints()
		self.wash:SetAllPoints(seat and seat.to or Strip(self.house) or self.button)
	end
	self:Place()
	if self.caret then Caret(self) end
end

-- Open, the caret points at the content. Folded, it points right whichever way the piece will open.
local function Turn(self)
	if not self.caret then return end
	local turn = self.open and (self.under and UP or OPEN) or SHUT
	if turn == self.turn then return end
	self.turn = turn
	self.caret:SetRotation(turn)
end

-- Lays the header out again if its middle changed.
local function Level(self)
	local flat = not self.open or self.alone == true
	if flat == self.flat then return end
	self.flat = flat
	self:Place()
end

function Head:Set(open)
	open = open and true or false
	if open == self.open then return end
	self.open = open
	Turn(self)
	if self.key then Key(self) end
	Level(self)
end

function Head:SetAlone(on)
	self.alone = on and true or nil
	Level(self)
end

function Head:SetBox(box)
	self.box = box
	if box then box.folds = true end
	Turn(self)
end

function Head:SetUnder(on)
	self.under = on and true or nil
	Turn(self)
end

function Head:SetTitle(text)
	self.said = text
	local says = self.worn and self.dress.title
	self.title:SetText(says and not self.named and _G[says] or text)
	Fit(self)
	Relay(self)
end

function Head:SetRoom(width)
	if width == self.room then return end
	self.room = width
	Fit(self)
end

function Head:Need()
	local said = self.title:GetUnboundedStringWidth()
	if said == nil or issecretvalue(said) then return nil end
	return self:Left() + self:After() - self.title:GetStringWidth() + said
end

function Head:After()
	local after = self.lead + self.title:GetStringWidth()
	if self.caret and not Keyed(self) and not self.atRight then after = after + GAP + SIZE.glyph end
	return after
end

function Head:FoldRoom()
	if Ended(self) and self.foldable and self.shown then return SIZE.glyph + GAP end
	return 0
end

function Head:Mark()
	if not (self.caret and self.foldable and self.shown) then return nil end
	if Keyed(self) then return self.key and self.key.up or nil, true end
	return self.caret, false
end

function Head:MarkIn()
	if not (self.caret and self.foldable and self.shown) then return nil end
	if Keyed(self) then
		local fold = self.worn and self.worn.fold
		return fold and fold.w - (fold.x or 0) - self:Right() or nil
	end
	return self.atRight and SIZE.glyph or nil
end

function Head:Ends()
	if not self.shown then return self:Left() end
	local said = Said(self.title)
	if said == nil or issecretvalue(said) then return nil end
	local ends = self:Left() + self.lead + said
	if self.caret and self.foldable and not Keyed(self) and not self.atRight then ends = ends + GAP + SIZE.glyph end
	return ends
end

function Head:SetLead(x)
	x = x or 0
	if x == self.lead then return end
	self.lead = x
	self:Place()
end

function Head:SetShown(on)
	on = on and true or false
	self.shown = on
	self.title:SetShown(on)
	if self.caret then
		Caret(self)
		Key(self)
	end
	if not on and self.button then self:SetHot(false) end
	Relay(self)
end

function Head:SetFoldable(on, held)
	if not self.caret then return end
	on = on and true or false
	local was = self.foldable
	self.foldable = on
	Caret(self)
	Key(self)
	self.button:EnableMouse(on or held == true)
	if not on then self:SetHot(false) end
	-- The caret takes room from the tools.
	if on ~= was then Relay(self) end
end

function Head:Release()
	heads[self] = nil
	if housed[self.house] == self then housed[self.house] = nil end
	-- The next head on this button reuses the caret and wash.
	if self.caret then
		self.foldable = false
		self.caret:Hide()
		self.wash:Hide()
		Key(self)
		local on = kept[self.button]
		if on and on.head == self then on.head = nil end
	end
	if self.adopted then
		UI.TitleRelease(self.title)
		self.adopted = nil
	end
end

-- Uses a game font string as the title. The kit has to store its font and color before UI.TitleAdopt changes them.
local function Adopt(self, words, kit)
	if kit then
		kit:Text(words, C.text)
		kit:FontObject(words, UI.TitleFont(UI.TITLE_SIZE))
	end
	UI.TitleAdopt(words, UI.TITLE_SIZE, C.text)
	self.adopted = true
	return words
end

function UI.PieceHead(house, opts)
	opts = opts or {}
	local button = opts.button
	local self = setmetatable({ button = button, house = house, lead = opts.lead or 0, lay = opts.lay,
		fit = opts.fit ~= false, open = true, flat = false, shown = true, foldable = false, hot = false }, Head)
	if opts.words then
		self.title = Adopt(self, opts.words, opts.kit)
		self.standTitle = opts.stand ~= false
	else
		local on = button or (house.bounds and house.bounds.owner) or house
		self.ink = opts.ink
		self.said = opts.title or ""
		self.named = opts.named == true
		self.title = UI.TitleText(on, opts.title or "", UI.TITLE_SIZE, opts.ink or C.text)
		self.title:SetDrawLayer("OVERLAY")
		self.standTitle = true
	end
	self.title:SetWordWrap(false)
	UI.DressKeep(self.title)
	if button then
		local on = kept[button]
		if not on then
			on = { wash = button:CreateTexture(nil, "ARTWORK"), caret = button:CreateTexture(nil, "OVERLAY") }
			kept[button] = on
			button:HookScript("OnEnter", function() if on.head then on.head:SetHot(true) end end)
			button:HookScript("OnLeave", function() if on.head then on.head:SetHot(false) end end)
		end
		on.head = self
		self.wash = on.wash
		self.wash:ClearAllPoints()
		self.wash:SetAllPoints(Strip(house) or button)
		UI.Paint(self.wash, C.hot, WASH)
		self.wash:Hide()
		self.caret = on.caret
		self.caret:SetSize(SIZE.glyph, SIZE.glyph)
		UI.Mipped(self.caret, Shy.Skin.GLYPH.caret)
		self.caret:ClearAllPoints()
		self.caret:SetPoint("LEFT", self.title, "RIGHT", GAP, 0)
		self.caret:Show()
		self.turn = OPEN
		self.caret:SetRotation(OPEN)
		UI.Tint(self.caret, C.text, 1)
		self.foldable = true
		self.atRight = opts.fold == "right"
		if opts.box then self:SetBox(opts.box) end
		-- shyFold: looks must leave this line to UI.FoldLine. Undo it if one has already hidden the line.
		local line = Line(house)
		if line then
			line.shyFold = true
			UI.LineAway(line, false)
		end
		if opts.fold == false then self:SetFoldable(false) end
	end
	-- Set before the first Place, because a dress calls UI.PieceKeyed while it lays out.
	heads[self] = true
	housed[house] = self
	self:Place()
	return self
end

function UI.PieceHeadOn(house) return housed[house] end

function UI.PieceFlat(house)
	local head = housed[house]
	return head ~= nil and head.flat
end

function UI.PieceKeyed(h)
	local head = housed[h.plateSet or h.owner]
	return head ~= nil and head.caret ~= nil and head.foldable and head.shown
end

-- A new look changes the frame's thickness and a new font the title's width, so every head is laid out again.
do
	local function Place(head) head:Place() end
	local lastLook, lastStamp, lastFont
	-- Hidden heads wait until their house shows; visible ones are spread over frames by Shy.Turns. A change of accent
	-- alone moves nothing and is skipped.
	local function All()
		local T = Shy.Theme
		local look, stamp, font = T.Look(), T.LookStamp(), T.FontShown()
		if look == lastLook and stamp == lastStamp and font == lastFont then return end
		lastLook, lastStamp, lastFont = look, stamp, font
		local turns = Shy.Turns
		local rank = turns and turns.RANK.piece
		for head in pairs(heads) do
			if turns then
				turns.Seen(head.house, Place, head, rank)
			elseif not Shy.WhenSeen(head.house, head, Place) then
				Place(head)
			end
		end
	end
	Shy:On("SHY_THEME", All)
	Shy:On("SHY_FONT", All)
end

function UI.FoldLine(house, open)
	local line = Line(house)
	if line then UI.LineWanted(line, open) end
end

---------------------------------------------------------------------------
-- A header's tools
---------------------------------------------------------------------------
-- The small buttons at a header's right: a glyph, a word, or both. The button's plate only draws while hovered,
-- pressed or on.
--   local b = UI.HeadTool(parent, glyph, opts)
--     glyph         a file (Shy.Skin.GLYPH), a cell of a sheet { file, coords = { l, r, t, b } }, or nil for words only
--     opts.turn     the glyph's rotation, in radians
--     opts.words    true: the button has text (b.text). "title": in the title font
--     opts.scripts  { OnClick = fn, OnEnter = fn, ... }. Give them here: UI.KeyPress hooks them, so a later SetScript
--                   would drop its hooks.
--     opts.fill     the plate's color (default C.bg)
--   b.glyph  b.text  the glyph and the text, nil if it has none. Setting the text also resizes the button.
--   b:Fit()        resize the button to its glyph and text
--   b:Able(can)    false dims and disables it; its hover still works. Read it from b.can.
--   b:Lit(on)      keep the plate lit. Read it from b.isOn.
--   b:SetRest(color)   the glyph's and text's color at rest (default C.dim)
--   b:Want(on)     ask for the button to be shown (b.wanted). UI.HeadTools hides it when there's no room.
--   b.rank         which tools go first when room is short: 1 (the default) stays longest
--   b.wordsRank    the text shows only while this rank fits too; otherwise only the glyph does (b.cut)
--   b.roomless     true: wanted, but hidden for lack of room. The caller can offer it in a menu instead.
--   UI.HeadToolGap()   the gap between two tools in the current look
--   UI.HeadTools(house, tools, x, wide)   lay the tools out from the header's right end, in the order given, starting
--     x further in. Returns the leftmost one shown, or nil. On a header with a UI.PieceHead they never cover or
--     shorten the title: a rank shows whole or not at all, and once one doesn't fit, neither do the ranks after it.
--     The head repeats the call when its title, caret or look changes. wide: the house's width, if it can't be
--     measured yet.
--   UI.HeadToolsNeed(house, tools, x)   the house width that fits every tool and the whole title, or nil if it can't
--     be measured
-- UI.HEAD_TOOL, in pixels:
--   size, glyph    the button's height and least width, and its glyph
--   gap, tight     between two tools; tight where the look has button art (UI.KeyMake().own)
--   words, apart   the text's font size, and the space between glyph and text
--   inset, ends    space at either end of the button; ends is for text on the look's button art, whose caps are round
--   clear          least space between the title and the first tool
--   dim            alpha of a disabled tool
UI.HEAD_TOOL = { size = UI.HEAD_STRIP - UI.HEAD_LIP, glyph = 12, gap = 5, tight = 2, words = 10, apart = 3, dim = 0.35,
	ends = 7, clear = 6 }
local TOOL = UI.HEAD_TOOL
TOOL.inset = (TOOL.size - TOOL.glyph) / 2

local worded = setmetatable({}, { __mode = "k" })   -- tools with text, resized for a new look or font

-- Colors the text like the glyph. UI.KeyPress calls it with the button's state.
local function ToolLook(b, state)
	if not b.text then return end
	local lit = (state.over and b:IsEnabled()) or state.on
	UI.Ink(b.text, lit and C.head or state.rest or C.dim)
end

-- Returns the button's width, its content's width and the space at either end. cut: without the text.
local function ToolWidth(b, cut)
	if not b.text then return b:GetWidth(), TOOL.glyph, TOOL.inset end
	local wide = 0
	if not (cut and b.glyph) then
		local said = Said(b.text)
		if not issecretvalue(said) and said and said > 0 then wide = math.ceil(said) end
	end
	local pad = (wide > 0 and UI.KeyMake(Shy.Theme.Look()).own) and TOOL.ends or TOOL.inset
	if b.glyph and wide > 0 then wide = TOOL.glyph + TOOL.apart + wide
	elseif b.glyph then wide = TOOL.glyph end
	return math.max(TOOL.size, wide + pad * 2), wide, pad
end

local function ToolFit(b)
	if not b.text then return end
	local cut = b.cut == true and b.glyph ~= nil
	b.text:SetShown(not cut)
	local width, wide, pad = ToolWidth(b, cut)
	if b.glyph then
		-- Keep the offset UI.KeyPress gives a pressed glyph.
		local step = b.shyPress and b.shyPress.step or 0
		b.glyph:ClearAllPoints()
		b.glyph:SetPoint("LEFT", wide > TOOL.glyph and pad + step or TOOL.inset + step, -step)
	end
	b:SetWidth(width)
end

do
	local function Refit(b) ToolFit(b) end
	local function All()
		wipe(measured)
		Shy.EachSeen(worded, Refit)
		for head in pairs(heads) do
			if head.laid then Relay(head) end
		end
	end
	Shy:On("SHY_THEME", All)
	Shy:On("SHY_FONT", All)
end

-- Shows at once. The next UI.HeadTools hides it again if there's no room.
local function ToolWant(b, on)
	on = on and true or false
	b.wanted = on
	if not on then b.roomless = nil end
	b:SetShown(on and not b.roomless)
end

local function ToolAble(b, can)
	can = can and true or false
	if b.can == can then return end
	b.can = can
	b:SetEnabled(can)
	b:SetAlpha(can and 1 or TOOL.dim)
end

local function ToolLit(b, on)
	on = on and true or false
	if b.isOn == on then return end
	b.isOn = on
	b:SetOn(on)
end

function UI.HeadTool(parent, glyph, opts)
	opts = opts or {}
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(TOOL.size, TOOL.size)
	b:SetMotionScriptsWhileDisabled(true)
	local sink = {}
	if glyph then
		b.glyph = b:CreateTexture(nil, "OVERLAY")
		if type(glyph) == "table" then
			UI.Mipped(b.glyph, glyph[1])
			b.glyph:SetTexCoord(unpack(glyph.coords))
		else
			UI.Mipped(b.glyph, glyph)
		end
		if opts.turn then b.glyph:SetRotation(opts.turn) end
		UI.GlyphFit(b.glyph, TOOL.glyph)
		sink[1] = b.glyph
	end
	if opts.words then
		b.text = UI.Text(b, "", TOOL.words, opts.words == "title", C.dim)
		b.text:SetWordWrap(false)
		-- Text after a glyph is anchored to it and moves with it on a press.
		if not b.glyph then sink[1] = b.text end
	end
	if b.glyph and b.text then
		b.glyph:SetPoint("LEFT", TOOL.inset, 0)
		b.text:SetPoint("LEFT", b.glyph, "RIGHT", TOOL.apart, 0)
	elseif b.glyph then
		b.glyph:SetPoint("CENTER")
	else
		b.text:SetPoint("CENTER")
	end
	for name, fn in pairs(opts.scripts or {}) do b:SetScript(name, fn) end
	b.OnLook = ToolLook
	b.Fit, b.Able, b.Lit, b.Want = ToolFit, ToolAble, ToolLit, ToolWant
	UI.KeyPress(b, { fill = opts.fill or C.bg, glyphs = { b.glyph }, sink = sink, plain = true })
	b:SetBare(true)
	b:Able(true)
	if b.text then
		worded[b] = true
		-- Resize the button whenever its text is set.
		local set = b.text.SetText
		b.text.SetText = function(self, ...)
			set(self, ...)
			ToolFit(b)
		end
	end
	return b
end

function UI.HeadToolGap()
	local make = UI.KeyMake(Shy.Theme.Look())
	return make.own and TOOL.tight or TOOL.gap
end

-- Whether the tool should show if there's room. Tools that never got b:Want go by whether they're shown.
local function Wanted(b)
	if b.wanted ~= nil then return b.wanted end
	return b:IsShown() or b.roomless == true
end

-- The width left for tools beside the whole title. nil: the house has no head, or a width can't be read.
local function ToolRoom(house, x, wide)
	local head = housed[house]
	if not head then return nil end
	if wide == nil then
		wide = house:GetWidth()
		if wide == nil or issecretvalue(wide) then return nil end
	end
	local ends = head:Ends()
	if not ends or wide <= 0 then return nil end
	return wide - UI.PieceRight(house) - (x or 0) + TOOL.inset - ends - TOOL.clear
end

-- The highest rank number that fits in `room` together with all lower ones, or 0. SPAN is reused between calls and
-- holds each tool's width with text (whole) and without (cut). false: not wanted, or its text never goes.
local SPAN = { whole = {}, cut = {} }
local function RanksThatFit(tools, room, gap)
	local whole, short = SPAN.whole, SPAN.cut
	local most = 0
	for i, b in ipairs(tools) do
		local rank, words = b.rank or 1, b.wordsRank or 0
		most = math.max(most, rank, words)
		whole[i] = Wanted(b) and (ToolWidth(b, false)) or false
		short[i] = whole[i] and words > rank and (ToolWidth(b, true)) or false
	end
	local fits = 0
	for rank = 1, most do
		local total, n = 0, 0
		for i, b in ipairs(tools) do
			if whole[i] and (b.rank or 1) <= rank then
				total = total + ((b.wordsRank or 0) > rank and short[i] or whole[i])
				n = n + 1
			end
		end
		if n > 0 and total + gap * (n - 1) > room then break end
		fits = rank
	end
	return fits
end

local laidBy = setmetatable({}, { __mode = "k" })   -- list of tools -> the head it was last laid on

function UI.HeadTools(house, tools, x, wide)
	local head = housed[house]
	-- The head these tools were on before must stop laying them.
	local was = laidBy[tools]
	if was and was ~= head then was.laid = nil end
	laidBy[tools] = head
	if head then
		head.laid = head.laid or {}
		head.laid.tools, head.laid.x, head.laid.wide = tools, x, wide
	end
	local gap = UI.HeadToolGap()
	local room = ToolRoom(house, x, wide)
	local fits = room and RanksThatFit(tools, room, gap) or math.huge
	local ox = x or 0
	local look, mid = house.shyLook and house.shyLook.look or nil, UI.PieceMid(house)
	local last
	for _, b in ipairs(tools) do
		local want = Wanted(b)
		local up = want and (b.rank or 1) <= fits
		if b.text then
			local cut = up and (b.wordsRank or 0) > fits or false
			if (b.cut or false) ~= cut then
				b.cut = cut
				ToolFit(b)
			end
		end
		b.roomless = (want and not up) or nil
		if b:IsShown() ~= up then b:SetShown(up) end
		if b.shyToolHouse ~= house or b.shyToolLast ~= last or b.shyToolGap ~= gap
			or b.shyToolX ~= ox or b.shyToolLook ~= look or b.shyToolMid ~= mid then
			b.shyToolHouse, b.shyToolLast, b.shyToolGap, b.shyToolX, b.shyToolLook, b.shyToolMid = house, last, gap, ox, look, mid
			if last then
				b:ClearAllPoints()
				b:SetPoint("RIGHT", last, "LEFT", -gap, 0)
			else
				UI.OnPiece(b, "RIGHT", house, "RIGHT", ox - TOOL.inset)
			end
		end
		if up then last = b end
	end
	return last
end

function UI.HeadToolsNeed(house, tools, x)
	local head = housed[house]
	local ends = head and head:Ends() or UI.PieceLeft(house)
	if not ends then return nil end
	local gap, total = UI.HeadToolGap(), 0
	for i, b in ipairs(tools) do total = total + (ToolWidth(b, false)) + (i > 1 and gap or 0) end
	return ends + TOOL.clear + total + UI.PieceRight(house) + (x or 0) - TOOL.inset
end

---------------------------------------------------------------------------
-- A window's fold
---------------------------------------------------------------------------
-- Folding for windows made by UI.Window with opts.fold (the map and its quests). A click on the header folds the
-- window, a drag moves it, and the header stays where it is either way.
--
-- A placed window opens down from its header. If the screen has no room below, it opens upward with the header at the
-- bottom; the code calls that "turned", and it can change in the middle of a drag. A window that is docked, maximized
-- or at its default place is never turned.
--
-- While folded or turned, the window's panel is hidden and two plates replace it: F.foot behind the header and
-- F.top behind the body. Looks find the window through `shyFoldFor` on the foot, and give it the window's title,
-- portrait and buttons. `shyFoldBody` on the top plate means it has no title bar.
--
-- A window docked beside another of the same height folds and opens with it. saved.folded keeps a window folded.
--   UI.WindowFold(box)        make a window foldable. box.head must exist.
--   UI.SetFolded(box, on)     fold or open. Does nothing to a protected window in combat.
--   UI.IsFolded(box)
--   UI.IsTurned(box)          open upward now
--   UI.FoldLookAgain(box)     check again which way it opens, after UI.Maximize changed its size
-- box.shyFold (F):
--   open, turned    the state
--   foot, top       the two plates, made on first use. tall: the foot's height.
--   away            the window's panel is hidden. wore: the fixed look it had.
--   openH           the open height, also in box.foldOpen while folded. box.foldTo is the folded height (HUD.Resize).
--   looking         true while the fold itself moves or resizes the window, so the bus events that causes are ignored
--   stowed          what folding hid
--   owed            a new look came while the window was hidden

local WF = { GAP = 6 }   -- between the title and the caret

-- UIParent units per unit of the box.
local function Per(box)
	return box:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function Num(v)
	return type(v) == "number" and not issecretvalue(v) and v or nil
end

-- Puts the caret after the visible title, but never over the header's buttons. A look may draw the title itself, even
-- centered, so UI.TitleWords says which region that is.
local function Seat(box)
	local F, head = box.shyFold, box.head
	local words = (head._house ~= box and head._house and UI.TitleWords(head._house)) or UI.TitleWords(box)
	F.caret:ClearAllPoints()
	if not (words and words:IsShown()) then
		F.caret:SetPoint("LEFT", head, "TOPLEFT", head.x or 0, -(head.mid or 0))
		return
	end
	-- A logo title is a frame, with a width but no string width.
	local room = Num(words:GetWidth())
	local said = room or 0
	if words.GetStringWidth then
		said = Num(words.GetUnboundedStringWidth and words:GetUnboundedStringWidth() or words:GetStringWidth()) or 0
	end
	local shown = (room and room > 0) and math.min(said, room) or said
	-- `from`: where the text starts inside its region, by its justification.
	local from = 0
	if room and room > shown and words.GetJustifyH then
		local justify = words:GetJustifyH()
		if justify == "CENTER" then from = (room - shown) / 2 elseif justify == "RIGHT" then from = room - shown end
	end
	local x = from + shown + WF.GAP
	local left, right = Num(words:GetLeft()), Num(head:GetRight())
	if left and right and right > left then x = math.min(x, right - (head.right or 0) - F.caret:GetWidth() - left) end
	F.caret:SetPoint("LEFT", words, "LEFT", x, 0)
end

local function Point(box)
	local F = box.shyFold
	local turn = F.open and (F.turned and UP or OPEN) or SHUT
	F.caret:SetRotation(turn)
end

-- Hides the window's panel while the two plates are used, or shows it again.
local function PanelAway(box, away)
	local F = box.shyFold
	if box.shyBg then box.shyBg:SetShown(not away) end
	if box.shyEdge then box.shyEdge:SetShown(not away) end
	for _, t in ipairs(box.shyBrackets or {}) do t:SetShown(not away) end
	UI.PanelHead(box, not away)
	if not box.shyLook then return end
	-- shyLookFixed is nil for a window that follows the theme.
	if away then
		F.wore = box.shyLookFixed
		UI.SetLook(box, false)
	else
		UI.SetLook(box, F.wore)
		F.wore = nil
	end
end

-- Makes the two plates with the same options as the window's panel.
local function Plates(box)
	local F = box.shyFold
	if F.foot then return end
	local size, look = box.head.size, box.shyLook
	local glazed = look ~= nil and not look.solid
	F.foot = CreateFrame("Frame", nil, box)
	-- Set before UI.Panel, which already runs the look.
	F.foot.shyFoldFor = box
	UI.Panel(F.foot, { window = true, glazed = glazed, title = size.line - 2, lip = size.lip, accent = box.shyAccent })
	if F.foot.shyLook and look and look.headGrows then F.foot.shyLook.headGrows, F.foot.shyLook.headSize = true, look.headSize end
	F.top = CreateFrame("Frame", nil, box)
	F.top.shyFoldBody = box
	UI.Panel(F.top, { window = true, glazed = glazed, line = false, accent = box.shyAccent })
	for _, plate in ipairs({ F.foot, F.top }) do
		plate:SetFrameLevel(box:GetFrameLevel())
		plate:EnableMouse(false)
		plate:Hide()
	end
	F.foot:SetPoint("BOTTOMLEFT")
	F.foot:SetPoint("BOTTOMRIGHT")
	F.top:SetPoint("TOPLEFT")
	F.top:SetPoint("TOPRIGHT")
	F.top:SetPoint("BOTTOM", F.foot, "TOP")
end

-- The foot plate's height: the header strip at the look's size, plus the edge under it.
local function FoldTall(box)
	Plates(box)
	local plate = box.shyFold.foot
	local h = plate.shyLook
	if h then UI.HeadFit(h) end
	local tall = (h and h.headLine or box.head.size.line) + UI.FOLD_EDGE
	-- Twice the header's middle, so the controls stay centered in a thick frame. A look's title bar (UI.HeadBand) has
	-- a fixed height and is left alone.
	if h and not UI.HeadBand(plate) then
		tall = math.max(tall, 2 * UI.HeadMid(plate, box.head.size))
		tall = UI.Px(tall, UI.Per(box), 1)
	end
	-- A look can ask for a minimum height with `folded`, for art that hangs below its title bar.
	local least = h and type(h.look) == "string" and UI.LookSays("folded", h.look)
	if type(least) == "function" then least = least(h) end
	if type(least) == "number" then tall = math.max(tall, least) end
	return tall
end

-- Lays the header, the plates and the body out for the current state: open, turned or folded.
local function Lay(box)
	local F, head = box.shyFold, box.head
	local turned = F.open and F.turned
	local plated = turned or not F.open
	if plated then Plates(box) end
	-- The head moves before the panels change, because a look titles whichever panel holds the head.
	head:ClearAllPoints()
	if plated then
		head:SetPoint("TOPLEFT", F.foot, "TOPLEFT")
		head:SetPoint("TOPRIGHT", F.foot, "TOPRIGHT")
	else
		head:SetPoint("TOPLEFT")
		head:SetPoint("TOPRIGHT")
	end
	head._house = plated and F.foot or box
	if F.away ~= plated then
		F.away = plated
		PanelAway(box, plated)
	end
	if F.foot then
		F.foot:SetShown(plated)
		F.top:SetShown(turned)
		if plated then
			F.tall = FoldTall(box)
			F.foot:SetHeight(F.tall)
			UI.FoldLine(F.foot, false)
			if F.foot.shyLook then UI.LookFit(F.foot.shyLook, true) end
		end
	end
	head:Place()
	UI.FoldLine(box, F.open and not turned)
	-- Turned, the body's insets come from the top plate, plus the header below it.
	box.shyBodyIn = turned and function()
		local l, t, r, b = UI.LookContentIn(F.top.shyLook)
		return l, t, r, b + (F.tall or FoldTall(box))
	end or nil
	UI.PlaceBody(box)
	Shy.HUD.Act.Reach(box)   -- the screen clamp follows the header (box.headClamp)
	Point(box)
end

-- How much room the open window needs below its header, in UIParent units. HUD.TurnedUp uses it. -1e9 means never
-- turn: maximized, docked or at its default place.
local function Hangs(box)
	local HUD = Shy.HUD
	if box.maxed or HUD.Docked(box) or not (HUD.IsPlaced(box) or HUD.IsDragging(box)) then return -1e9 end
	local F = box.shyFold
	local open = F.open and box:GetHeight() or (box.foldOpen or F.openH or box:GetHeight())
	return (open - FoldTall(box)) * Per(box)
end

-- The left and top of the header, in UIParent units. nil: the window can't be measured.
local function HeadTop(box)
	local F = box.shyFold
	local l, b, _, h = Shy.HUD.Act.Rect(box)
	if not l then return nil end
	-- F.tall is what's on the screen. After a look change FoldTall may already give another height.
	if F.open and F.turned then return l, b + (F.tall or FoldTall(box)) * Per(box) end
	return l, b + h
end

-- Moves the window so its header is at left and top (UIParent units), and saves the place. w, h: resize it first.
-- During a drag the engine owns the position, so the drag is stopped, the window moved, and the drag started again.
local function Stand(box, left, top, w, h)
	local HUD, F = Shy.HUD, box.shyFold
	if box.maxed then return end
	if w then HUD.Resize(box, w, h) end
	local k = Per(box)
	local bottom = (F.open and F.turned) and (top - (F.tall or FoldTall(box)) * k) or (top - box:GetHeight() * k)
	local held = HUD.IsDragging(box)
	if held then box:StopMovingOrSizing() end
	HUD.Act.Place(box, left, bottom)
	if held then box:StartMoving() else HUD.Act.Remember(box) end
end

-- Switches between opening down and up, without moving the header.
local function Turned(box, up)
	local F = box.shyFold
	up = up and true or false
	if F.turned == up then return end
	local left, top = HeadTop(box)
	F.turned = up
	Lay(box)
	if left and F.open then Stand(box, left, top) end
end

local Set     -- folds or opens one window, without those docked beside it
local Again   -- lays a window out again for a new look

-- Checks which way the window should open. Beside a window of the same height it also takes that one's fold state.
local function Look(box)
	local F = box.shyFold
	if not F or F.looking then return end
	local host = Shy.HUD.TallHost(box)
	local hf = host and host.shyFold
	if hf and not hf.looking and hf.open ~= F.open then
		Set(box, not hf.open)
		return
	end
	F.looking = true
	Turned(box, Shy.HUD.TurnedUp(box))
	F.looking = nil
end

-- Hides every shown child and region except the header, the panel and the grip handles. Opening shows only those again.
local function Stow(box, away)
	local F = box.shyFold
	if away then
		local keep = { [box.head] = true }
		if F.foot then keep[F.foot], keep[F.top] = true, true end
		for _, region in ipairs(box.shyHousing or {}) do keep[region] = true end
		local grip = Shy.HUD.Grip and Shy.HUD.Grip(box)
		if grip then
			keep[grip] = true
			for _, h in ipairs(grip.all or {}) do keep[h] = true end
			for _, h in pairs(grip.at or {}) do keep[h] = true end
		end
		F.stowed = F.stowed or {}
		local function Put(each)
			if not keep[each] and each:IsShown() then
				F.stowed[#F.stowed + 1] = each
				each:Hide()
			end
		end
		for _, child in ipairs({ box:GetChildren() }) do Put(child) end
		for _, region in ipairs({ box:GetRegions() }) do Put(region) end
		return
	end
	for _, each in ipairs(F.stowed or {}) do each:Show() end
	F.stowed = nil
end

function UI.IsFolded(box)
	return box.shyFold ~= nil and not box.shyFold.open
end

function UI.IsTurned(box)
	return box.shyFold ~= nil and box.shyFold.open and box.shyFold.turned == true
end

Set = function(box, on)
	local F = box.shyFold
	if F.open ~= on then return end
	if InCombatLockdown() and box:IsProtected() then return end
	local HUD = Shy.HUD
	if box.maxed then UI.Maximize(box, false) end
	F.looking = true
	-- A window at its default place becomes placed right here, so its header can stay put. A docked one is only resized;
	-- HUD.Apply puts it back against its host.
	local docked = HUD.Docked(box) ~= nil
	if not docked and not HUD.IsPlaced(box) then HUD.Release(box) end
	local left, top = HeadTop(box)
	if docked then left = nil end
	local w = box:GetWidth()
	if on then
		F.openH = box:GetHeight()
		box.foldOpen = F.openH
		F.open = false
		Lay(box)
		HUD.Folded(box, true)
		Stow(box, true)
		box.foldTo = FoldTall(box)
		if left then Stand(box, left, top, w, box.foldTo) else HUD.Resize(box, w, box.foldTo) end
		F.turned = HUD.TurnedUp(box)
	else
		local h = HUD.DockTall(box) or box.foldOpen or F.openH or box:GetHeight()
		box.foldTo, box.foldOpen = nil, nil
		F.open = true
		Stow(box, false)
		HUD.Folded(box, false)
		HUD.Resize(box, w, h)
		-- F.turned was already set when it folded, or as it was moved since.
		Lay(box)
		if left then Stand(box, left, top) end
	end
	if docked then HUD.Apply(box) end
	HUD.Act.Keep(box).folded = on or nil
	F.looking = nil
	Point(box)
end

-- Windows docked beside this one at the same height fold first and open last, because their height follows this one's.
function UI.SetFolded(box, on)
	if not box.shyFold then return end
	local HUD = Shy.HUD
	local host = HUD.TallHost(box)
	if host and host.shyFold then return UI.SetFolded(host, on) end
	on = on and true or false
	local beside = {}
	HUD.Each(function(each)
		if each ~= box and each.shyFold and HUD.TallHost(each) == box then beside[#beside + 1] = each end
	end)
	if on then for _, each in ipairs(beside) do Set(each, true) end end
	Set(box, on)
	if not on then for _, each in ipairs(beside) do Set(each, false) end end
end

function UI.WindowFold(box)
	if box.shyFold or not box.head then return end
	local HUD, head = Shy.HUD, box.head
	local F = { open = true, turned = false }
	box.shyFold = F
	-- hang: HUD keeps the window's top in place when its height changes. foldTurns: HUD uses TurnedUp to decide.
	box.hang, box.foldTurns = true, true
	-- How far the window may leave the screen at its top and bottom: all but the header.
	box.headClamp = function(h)
		local tall = FoldTall(box)
		if F.open and F.turned then return -math.max(0, h - tall), 0 end
		return 0, math.max(0, h - tall)
	end
	F.caret = head:CreateTexture(nil, "OVERLAY")
	local glyph = head.size.glyph or SIZE.glyph
	F.caret:SetSize(glyph, glyph)
	UI.Mipped(F.caret, Shy.Skin.GLYPH.caret)
	UI.Tint(F.caret, C.text, 1)
	F.caret:SetRotation(OPEN)
	-- The caret follows the title, so it moves with every header layout.
	local place = head.Place
	head.Place = function(self)
		place(self)
		Seat(box)
	end
	Seat(box)
	-- HUD.Carry handles the drag. UI.Pull tells a click from a drag by how far the mouse moved. Dragging a locked window
	-- shows the lock.
	head:SetScript("OnMouseDown", nil)
	head:SetScript("OnMouseUp", nil)
	HUD.Carry(box, head)
	local pressed
	head:HookScript("OnMouseDown", function(self, button)
		pressed = button == "LeftButton"
		if pressed then UI.Pull.Down(self) end
	end)
	head:HookScript("OnMouseUp", function(self, button)
		local was = pressed
		pressed = false
		if button ~= "LeftButton" or not was or HUD.WasDragged(box) then return end
		if UI.Pull.Dragged(self) then
			if HUD.IsHeld(box) and HUD.OnLocked then HUD.OnLocked(box) end
			return
		end
		if not UI.LetGo(self) then return end
		PlaySound(F.open and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		UI.SetFolded(box, F.open)
	end)
	head:HookScript("OnEnter", function() UI.Tint(F.caret, C.hot, 1) end)
	head:HookScript("OnLeave", function() UI.Tint(F.caret, C.text, 1) end)
	HUD.Turns(box, head, function() return Hangs(box) end)
	HUD.Act.Reach(box)
	-- A window saved as folded folds when it first shows, one frame later, once its content exists to be hidden.
	local saved = Shy.core.db.hud[box.id]
	if saved and saved.folded then
		local once
		box:HookScript("OnShow", function()
			if once then return end
			once = true
			C_Timer.After(0, function() UI.SetFolded(box, true) end)
		end)
	end
	-- Content made or shown while the window was hidden has to be stowed too.
	box:HookScript("OnShow", function()
		if not F.open then C_Timer.After(0, function() if not F.open then Stow(box, true) end end) end
		if F.owed then C_Timer.After(0, function() if F.owed then Again(box) end end) end
	end)
end

-- Sent during a drag, when the room below the header runs out or comes back.
Shy:On("SHY_HUD_TURNED", function(box, up)
	if type(box) == "table" and box.shyFold then Turned(box, up) end
end)
-- Skipped while a resize handle is held; letting go sends the event again.
for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED" }) do
	Shy:On(event, function(box)
		if type(box) == "table" and box.shyFold and not (Shy.HUD.Sizing and Shy.HUD.Sizing()) then Look(box) end
	end)
end
function UI.FoldLookAgain(box)
	if box.shyFold then Look(box) end
end
-- Runs a frame after SHY_THEME, once the look has restyled the window. The header may have a new height and title. A
-- hidden window waits for its OnShow (F.owed).
Again = function(box)
	local F = box.shyFold
	if not box:IsVisible() then
		F.owed = true
		return
	end
	F.owed = nil
	if not F.away then
		Seat(box)
		return
	end
	local HUD = Shy.HUD
	local docked = HUD.Docked(box) ~= nil
	local left, top = HeadTop(box)
	F.looking = true
	Lay(box)
	if not F.open then
		box.foldTo = F.tall
		if left and not docked then Stand(box, left, top, box:GetWidth(), F.tall) else HUD.Resize(box, box:GetWidth(), F.tall) end
	elseif left and not docked then
		Stand(box, left, top)
	end
	if docked then HUD.Apply(box) end
	F.looking = nil
	Seat(box)
end
Shy:On("SHY_THEME", function()
	C_Timer.After(0, function()
		Shy.HUD.Each(function(box)
			if box.shyFold then Again(box) end
		end)
	end)
end)

---------------------------------------------------------------------------
-- Foldable sections in a page
---------------------------------------------------------------------------
-- UI.FoldHead makes the header line of a section: a caret, the name in capitals, a short note, a rule, and at the
-- right end an icon ("mark") per item in the section. While open, a tool button replaces the marks. The caller shows
-- and hides the section itself.
--   local head = UI.FoldHead(parent, width, title, onFold, opts)
--     onFold(head) runs on a click and should call head:Lay. opts.tall: the line's height.
--   head:Lay(open, said, n)   said: the note, nil keeps the last one. n: how many marks, nil keeps the last count.
--   head:Mark(i)              mark i's texture, made on first use. The caller sets its picture.
--   head:Light(i, lit)        show mark i at full strength, or dimmed
--   head:Spine(tall)          the vertical line beside the open section, this long. 0: none
--   head:SetTool(frame)       the frame shown at the right end while open
--   head:SetTitle(text)
-- UI.FOLD_HEAD, in pixels:
--   tall, caret, mark   the line's height, the caret's and a mark's size
--   gap, edge           between two marks, and right of the last one
--   inset, words        left of the caret, and between the caret and the name
--   air                 around the note
--   under, after        for the page: below the line, and after an open section
--   dim, lit            alphas: a mark that's off, and the spine while the head is hovered
--   fade                seconds the page takes to fade a section in
UI.FOLD_HEAD = { tall = 30, caret = 10, mark = 16, gap = 5, dim = 0.25, air = 10, edge = 4, words = 6, under = 2,
	after = 12, fade = 0.15, lit = 0.8, inset = 6 }
-- A gallery's captions are fold heads.
if UI.GALLERY then UI.GALLERY.CAPTION, UI.GALLERY.CAPTION_UNDER = UI.FOLD_HEAD.tall, UI.FOLD_HEAD.under end
-- How far the name is from the head's left edge. Place the head this far left of the section to line the two up.
function UI.FoldHang() return UI.FOLD_HEAD.inset + UI.FOLD_HEAD.caret + UI.FOLD_HEAD.words end
function UI.FoldHead(parent, width, title, onFold, opts)
	local K = UI.FOLD_HEAD
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, opts and opts.tall or K.tall)
	b.light = UI.RowLight(b, { bare = true })
	b.caret = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.caret, Shy.Skin.GLYPH.caret)
	b.caret:SetSize(K.caret, K.caret)
	b.caret:SetPoint("LEFT", K.inset, 0)
	UI.Tint(b.caret, C.dim)
	b.words = UI.Text(b, title:upper(), UI.TYPE.note, true, C.dim)
	b.words:SetPoint("LEFT", UI.FoldHang(), 0)
	b.count = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.count:SetPoint("LEFT", b.words, "RIGHT", K.air, 0)
	b.count:SetWordWrap(false)
	b.rule = b:CreateTexture(nil, "ARTWORK")
	Shy.Theme.Paint(b.rule, C.border, UI.RULE.faint)
	b.rule:SetHeight(1)
	b.marks, b.n = {}, 0
	b.spine = b:CreateTexture(nil, "ARTWORK")
	b.spine:SetColorTexture(1, 1, 1, 1)
	b.spine:SetWidth(1)
	b.spine:SetPoint("TOP", b.caret, "BOTTOM", 0, -(b:GetHeight() - K.caret) / 2)
	b.spine:Hide()
	-- Both lines are kept exactly one screen pixel. One UI unit is a fraction of a pixel at most scales, and would draw
	-- as 0, 1 or 2 pixels.
	for _, line in ipairs({ b.rule, b.spine }) do
		line:SetSnapToPixelGrid(true)
		line:SetTexelSnappingBias(0)
	end
	function b:Crisp()
		local px = UI.Px(1, Shy.Per(self), 1)
		if self.px == px then return end
		self.px = px
		self.rule:SetHeight(px)
		self.spine:SetWidth(px)
	end
	b:HookScript("OnShow", b.Crisp)
	local function Over(self, on)
		self.over = on
		self.light:Set(on)
		local ink = on and C.head or (self.open and C.text or C.dim)
		UI.Ink(self.words, ink)
		UI.Tint(self.caret, ink)
		UI.Paint(self.spine, on and Shy.Theme.Accent or C.border, on and K.lit or UI.RULE.faint)
	end
	b.Over = Over
	Over(b, false)
	b:SetScript("OnEnter", function(self) Over(self, true) end)
	b:SetScript("OnLeave", function(self) Over(self, false) end)
	b:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onFold(self)
	end)
	function b:Mark(i)
		local t = self.marks[i]
		if not t then
			t = self:CreateTexture(nil, "ARTWORK")
			t:SetSize(K.mark, K.mark)
			t:Hide()
			self.marks[i] = t
		end
		return t
	end
	function b:Light(i, lit)
		local t = self.marks[i]
		lit = lit and true or false
		if t and t.lit ~= lit then
			t.lit = lit
			t:SetAlpha(lit and 1 or K.dim)
		end
	end
	function b:SetTitle(text)
		self.words:SetText(text:upper())
	end
	function b:Spine(tall)
		self.spineTall = tall
		tall = self.open and tall or 0
		if tall >= 1 then
			self.spine:SetHeight(tall)
			self.spine:Show()
		else
			self.spine:Hide()
		end
	end
	function b:SetTool(frame)
		self.tool = frame
		frame:SetParent(self)
		frame:ClearAllPoints()
		frame:SetPoint("RIGHT")
		frame:SetShown(self.open == true)
		self.laid = nil
	end
	function b:Lay(open, said, n)
		open = open and true or false
		n = n or self.n
		if said ~= nil and self.said ~= said then
			self.said = said
			self.count:SetText(said)
			self.count:SetShown(said ~= "")
		end
		self:Crisp()
		if self.laid == n and self.open == open then
			self:Rule()
			return
		end
		self.laid, self.open, self.n = n, open, n
		for i, t in ipairs(self.marks) do
			if i <= n then
				t:ClearAllPoints()
				t:SetPoint("RIGHT", self, "RIGHT", -((n - i) * (K.mark + K.gap) + K.edge), 0)
			end
			t:SetShown(i <= n and not open)
		end
		if self.tool then self.tool:SetShown(open) end
		local strip = open and (self.tool and self.tool:GetWidth() or 0) or (n > 0 and n * (K.mark + K.gap) + K.edge or 0)
		self.caret:SetRotation(open and OPEN or SHUT)
		-- Recolors the name and caret, which are brighter while open.
		self:Over(self.over == true)
		self:Spine(self.spineTall or 0)
		self.strip = strip
		self:Rule()
	end
	-- Draws the rule from the name or note to what's at the right end. Both ends are anchored to the head: an end on
	-- the text would be a fraction of a pixel off in height, and the line would draw as 0 or 2 pixels.
	function b:Rule()
		local _, _, _, x = self.words:GetPoint(1)
		local wide = self.words:GetWidth()
		if not wide or wide <= 0 then wide = self.words:GetStringWidth() or 0 end
		x = (x or 0) + wide
		if (self.said or "") ~= "" then x = x + K.air + (self.count:GetStringWidth() or 0) end
		x = math.floor(x + K.air + 0.5)
		local right = -(self.strip and self.strip > 0 and self.strip + K.air or 0)
		if self.ruleAt == x and self.ruleEnd == right then return end
		self.ruleAt, self.ruleEnd = x, right
		self.rule:ClearAllPoints()
		self.rule:SetPoint("LEFT", self, "LEFT", x, 0)
		self.rule:SetPoint("RIGHT", self, "RIGHT", right, 0)
	end
	return b
end

---------------------------------------------------------------------------
-- Pieces as tall as their rows
---------------------------------------------------------------------------
-- UI.RowFit makes a piece with rows (a damage meter) as tall as the rows it has, up to a limit. The rest scrolls.
--   local fit = UI.RowFit(def)
--   def.box      the Shy.HUD box
--   def.pick     function(): the player's setting, true or false. nil: fit only while docked above or below a piece
--   def.most     function(): the player's row limit. It's lowered if the screen has less room below the piece's top.
--   def.rows     function(): how many rows there are now
--   def.size     function(): the piece's height with no rows, a row's height, the gap between rows
--   def.face     function(): the region that shows the piece's bounds (default def.box)
--   def.still    true: the frame can't be resized in combat (the game's meter). Only what's drawn follows then.
--   def.lay      function(fit): apply fit.on, fit.tall and fit.shown
--   fit.on       whether the piece fits its rows now
--   fit.tall     how many rows the frame has room for, or nil while not fitting
--   fit.shown    how many of those to show, at least 1
--   fit:Look(again)     work it out again after the rows or a setting changed. again: call def.lay even if nothing did
--   fit:Height(rows)    the piece's height for that many rows
--   fit:Rows(height)    how many rows fit in that height
--   fit:Hold(on)        ignore changes, for example during a drag
-- A protected piece docked to this one can't move in combat (HUD.GuardedOn), so this one must not resize then. It gets
-- room before the fight for its rows or for your group and pets, whichever is more. The same goes for a `still` piece
-- anchored by its bottom. In Edit Mode the piece shows its limit.
do
	local Fit = {}
	Fit.__index = Fit
	local all = {}
	local fighting = false   -- set in PLAYER_REGEN_DISABLED, where InCombatLockdown() is still false

	-- How many fighters your group has, pets included. The existence of a unit can be secret.
	local function Has(unit)
		local there = UnitExists(unit)
		return not issecretvalue(there) and there == true
	end
	local function Crowd()
		local n = Has("pet") and 2 or 1
		if IsInRaid() then
			n = 0
			for i = 1, GetNumGroupMembers() do n = n + (Has("raidpet" .. i) and 2 or 1) end
		elseif IsInGroup() then
			for i = 1, GetNumSubgroupMembers() do n = n + (Has("partypet" .. i) and 2 or 1) end
		end
		return n
	end

	-- A region's top and bottom in UIParent units, or nil.
	local function Span(region)
		local top, foot, scale = region:GetTop(), region:GetBottom(), region:GetEffectiveScale()
		if not (top and foot) or issecretvalue(top) or issecretvalue(foot) then return nil end
		local k = scale / UIParent:GetEffectiveScale()
		return top * k, foot * k
	end

	-- Whether `other` is docked to `box`, directly or through other pieces.
	local function Rides(other, box)
		local HUD, up = Shy.HUD, other
		for _ = 1, 8 do
			up = HUD.Docked(up) and HUD.HostOf(up) or nil
			if not up then return false end
			if up == box then return true end
		end
		return false
	end

	-- How many rows fit between the piece's top and the screen's bottom, less what's docked below. nil: not measurable.
	local function Room(self)
		local def, HUD = self.def, Shy.HUD
		local face = def.face and def.face() or def.box
		local top, foot = Span(face)
		if not top then return nil end
		local low = foot
		HUD.Each(function(other)
			if other ~= def.box and other:IsShown() and Rides(other, def.box) then
				local _, b = Span(HUD.HousingOf(other.foreign) or other)
				if b and b < low then low = b end
			end
		end)
		local k = def.box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		return self:Rows((top - (foot - low)) / k)
	end

	-- Whether the piece is anchored by its top, so it grows downward.
	local function Hangs(box)
		local point = box:GetPoint(1)
		return type(point) == "string" and not issecretvalue(point) and point:find("TOP", 1, true) ~= nil
	end

	function Fit:Height(rows)
		local none, row, gap = self.def.size()
		return none + rows * row + math.max(0, rows - 1) * gap
	end

	function Fit:Rows(height)
		local none, row, gap = self.def.size()
		return math.max(1, math.floor((height - none + gap) / (row + gap) + 0.001))
	end

	local function Clamp(n, most) return math.max(1, math.min(n, most)) end

	function Fit:Look(again)
		if self.hand then return end
		local def, HUD = self.def, Shy.HUD
		local box = def.box
		local on = def.pick()
		if on == nil then
			local side = HUD.Docked(box)
			on = side == "TOP" or side == "BOTTOM"
		end
		local tall, shown
		if on then
			local most = math.max(1, def.most())
			local fight = fighting or InCombatLockdown()
			local hangs = Hangs(box)
			-- Measured out of combat only, and only for a piece that grows downward.
			if not fight then self.room = hangs and Room(self) or nil end
			if self.room then most = Clamp(most, self.room) end
			local rows = def.rows()
			if type(rows) ~= "number" or issecretvalue(rows) then rows = self.rows or 0 end
			self.rows = rows
			local ready = HUD.GuardedOn(box) or (def.still and not hangs)
			if HUD.IsUnlocked() then
				tall, shown = most, most
			elseif ready then
				if not fight or not self.held then self.held = Clamp(math.max(rows, Crowd()), most) end
				tall = self.held
				shown = (fight or (def.still and not hangs)) and tall or Clamp(rows, tall)
			else
				self.held = nil
				shown = Clamp(rows, most)
				tall = def.still and most or shown
			end
		else
			self.held, self.room = nil, nil
		end
		if not again and self.on == on and self.tall == tall and self.shown == shown then return end
		self.on, self.tall, self.shown = on, tall, shown
		def.lay(self)
	end

	function Fit:Hold(on)
		on = on and true or nil
		if self.hand == on then return end
		self.hand = on
		if not on then self:Look() end
	end

	function UI.RowFit(def)
		local fit = setmetatable({ def = def, on = false }, Fit)
		all[#all + 1] = fit
		return fit
	end

	local function LookAll()
		for i = 1, #all do all[i]:Look() end
	end
	-- Due is one shared function, so a drag's stream of events makes no garbage.
	local soon = false
	local function Due()
		soon = false
		LookAll()
	end
	local function LookSoon()
		if soon or #all == 0 then return end
		soon = true
		C_Timer.After(0, Due)
	end

	-- Anything that changes the piece's place, what's docked to it, or the size of your group.
	for _, name in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RELAID", "SHY_HUD_PLACES", "SHY_HUD_LAYOUT", "SHY_HUD_FOLDED", "SHY_HUD_RESIZED" }) do
		Shy:On(name, LookSoon)
	end
	local events = CreateFrame("Frame")
	for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "UNIT_PET",
		"PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
		events:RegisterEvent(name)
	end
	events:SetScript("OnEvent", function(_, event)
		-- Protected frames can still be moved inside PLAYER_REGEN_DISABLED, but not a frame later.
		if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
			fighting = event == "PLAYER_REGEN_DISABLED"
			LookAll()
		else
			LookSoon()
		end
	end)
end

---------------------------------------------------------------------------
-- Housings that change with where the piece is
---------------------------------------------------------------------------
-- UI.InColumn(box)              whether the piece is stacked with another one that has a header, by docking above or
--                               below. Pieces without a header (an info bar) in between don't break the stack.
-- UI.ColumnDress(house, box)    keep the house's `alone` flag up to date, which a look can use to draw a piece that
--                               isn't in a stack differently (Looks/Native.lua). It doesn't change during a drag.
--                               box nil: always alone.
-- UI.RingDress(house, on)       set the minimap house's `ringed` flag: the map is round, inside the look's ring
do
	local UPRIGHT = { TOP = true, BOTTOM = true }
	local told = setmetatable({}, { __mode = "k" })   -- house -> its piece, or false

	-- Whether a head belongs to `box`, or is on a house inside it.
	local function Headed(box)
		for head in pairs(heads) do
			if head.box == box then return true end
			local house = head.house
			local f = house.GetParent and house or (house.bounds and house.bounds.owner) or nil
			for _ = 1, 8 do
				if not f then break end
				if f == box or f == box.foreign then return true end
				f = f:GetParent()
			end
		end
		return false
	end
	-- The piece `box` is docked above or below, or nil.
	local function Up(box)
		local HUD = Shy.HUD
		return UPRIGHT[HUD.Docked(box)] and HUD.HostOf(box) or nil
	end

	function UI.InColumn(box)
		local up = Up(box)
		for _ = 1, 8 do
			if not up then break end
			if Headed(up) then return true end
			up = Up(up)
		end
		local found = false
		Shy.HUD.Each(function(other)
			if found or other == box or not other:IsShown() then return end
			local host = Up(other)
			for _ = 1, 8 do
				if not host then return end
				if host == box then
					found = Headed(other)
					return
				end
				host = Up(host)
			end
		end)
		return found
	end

	local function Tell(house, box)
		if box and Shy.HUD.IsDragging(box) then return end
		local h = house.shyLook or house.look
		if type(h) ~= "table" then return end
		local alone = not (box and UI.InColumn(box))
		if (h.alone or false) == alone then return end
		h.alone = alone
		UI.LookFit(h, true)
	end
	function UI.ColumnDress(house, box)
		told[house] = box or false
		Tell(house, box)
	end
	function UI.RingDress(house, on)
		local h = house.shyLook or house.look
		on = on and true or false
		if type(h) ~= "table" or (h.ringed or false) == on then return end
		h.ringed = on
		UI.LookFit(h, true)
	end

	local soon = false
	local function Due()
		soon = false
		for house, box in pairs(told) do Tell(house, box) end
	end
	for _, name in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RELAID", "SHY_HUD_LAYOUT", "SHY_HUD_PLACES", "SHY_THEME" }) do
		Shy:On(name, function()
			if soon or next(told) == nil then return end
			soon = true
			C_Timer.After(0, Due)
		end)
	end
end

-- UI.CoverRiders(box, on): hides the protected pieces docked below a piece that opens in combat. They can't move out
-- of the way then, so it would open on top of them. They come back with `on` false or when combat ends. It works by
-- alpha, which may be set on a protected frame in combat.
do
	local faded = {}   -- piece -> the alpha to give back
	local function Back()
		for other, alpha in pairs(faded) do
			faded[other] = nil
			-- Something else may have set the alpha since; leave that.
			local now = other:GetAlpha()
			if not issecretvalue(now) and now == 0 then other:SetAlpha(alpha) end
		end
	end
	local function Fade(other)
		if faded[other] then return end
		local alpha = other:GetAlpha()
		if type(alpha) ~= "number" or issecretvalue(alpha) then alpha = 1 end
		faded[other] = alpha
		other:SetAlpha(0)
	end
	local events = CreateFrame("Frame")
	events:SetScript("OnEvent", function(self, event)
		self:UnregisterEvent(event)
		Back()
	end)
	function UI.CoverRiders(box, on)
		if not on or not InCombatLockdown() then return Back() end
		if Shy.HUD.GuardedOn(box, Fade) then events:RegisterEvent("PLAYER_REGEN_ENABLED") end
	end
end

-- A new screen size changes the room below each header.
do
	local screen = CreateFrame("Frame")
	screen:RegisterEvent("UI_SCALE_CHANGED")
	screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
	screen:SetScript("OnEvent", function()
		Shy.HUD.Each(function(box)
			if box.shyFold then Look(box) end
		end)
	end)
end
