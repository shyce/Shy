-- Piece headers: the one header every console piece wears, ours and the game's dressed alike (the quest card, the
-- objectives, the deck, the menu's drawer, the minimap, the damage and threat meters, the whispers dock). The core
-- lays every one the same way in every look. Its ground is the housing's, solid whatever the Background (UI.Panel's,
-- a kit plate's). Every word and control stands on one middle (UI.PieceMid), between one left edge and one right
-- edge (UI.PieceLeft, UI.PieceRight). The title wears the theme's title font, the pieces' ink and the look's
-- lettering. A piece switches on the parts it has; what it holds of its own stands through head:Stand.
--
-- Folds: a piece folded away down to its header and opened again, the one way every piece that folds does it (the
-- quest card standing alone, the quests in the deck, the menu's drawer, the minimap). The header is the fold's button,
-- clicked anywhere across it, the caret right after the title: pointing down while open, onward while folded. A piece
-- let go of low on the screen opens upward, standing by its foot (HUD.OpensUp): folded, its caret points up, the way
-- it will open. Under the mouse the strip lights faintly and the title and the caret go hot; the header says nothing
-- in a tip. Folded is not off: the title is never dimmed.
--
-- Folded, a piece is its header alone, a plain rectangle UI.FOLDED tall (the strip under its top edge and a closing
-- edge as thick): no accent line under the strip, no room for content under it, and the same width and border as
-- open (every look's border draws true down to it: UI.LookLeast).
--
--   local head = UI.PieceHead(house, opts)
--     house        the housing whose header it is: a UI.Panel with a title, or a kit plate with one
--     opts.button  what takes the click and the hover (the fold's, the light's). Its own scripts stay (its click, its
--                  drag); the head hooks the hover. None: the header takes no mouse of its own.
--     opts.title   our words, made by the head
--     opts.named   they stay its title where a dress says the header's own words
--     opts.words   or the game's words, a font string of a frame we dress: lettered and inked as ours until
--                  head:Release. opts.kit, the kit dressing it, keeps the game's font and color to give back.
--                  opts.stand = false: its owner stands it (the words inside a button of ours)
--     opts.fold    a caret after the title, and a click folds (on with a button). false: the title alone.
--                  "right": the caret at the header's right end, for a title with a menu's caret of its own, which
--                  keeps its own ink under the mouse
--     opts.fit     the title cut short to its room (on). false: its owner sizes it (a chooser's words)
--     opts.lead    room before the title for a control at the header's left (the card's guide chevron)
--     opts.box     the piece of the screen it folds (Shy.HUD): which way it opens, for the caret
--     opts.lay     function(head): stands the piece's own parts again when the head is laid again (a new look, a font)
--   head:Left()  head:Right()  head:Mid()   the header's edges, in from the housing's sides, and its middle
--   head:Stand(region, point, side, x)      a part on the middle, `x` in from that side's edge (- is outward):
--                                           UI.OnPiece, which a piece's tools standing in another's header use too
--   head:Point(point, side, x)              the same as an anchor, for a kit's Place (a region of the game's)
--   head:Place()   head:Release()   the head laid again; let go (the game's words given back to its kit)
--   head:Set(open)   head:SetBox(box)   head:SetUnder(on)   head:SetTitle(text)   head:SetLead(x)   head:SetShown(on)
--   head:SetFoldable(on, held)   head:SetRoom(width)   head:Need()   head:After()
--     SetUnder: the header stands under what it folds; open, the caret points up at it. SetFoldable(false): the
--     title alone, no click (held: its button keeps the mouse, for a drag or a menu). SetRoom: the title cut short to
--     end, caret and all, that far from the header's left edge (nil: whole). Need: the room the whole title asks for,
--     from the left edge, caret and all (nil while it can't be measured). After: past the caret, in from head:Left().
--   head:FoldRoom()     the room a caret at the right end takes there, in from head:Right() (0 without one)
--   head:Mark()         the fold's mark as it shows now, and whether it is a dress's button; nil with none
--   A header's tools (UI.HeadTools, below) stand in the room its whole title leaves; the head lays them again as its
--   title, its caret or the look changes.
--   UI.FoldLine(house, open)   the header's accent line (and what a look lays over it) while open; none folded,
--                              in every look (the game's own too, which puts other pieces' lines away)
--   UI.FOLDED                  a folded piece's height

local Shy = Shy
local UI = Shy.UI
local C = UI.colors

UI.FOLD_EDGE = 2                                    -- the closing edge under a folded header (UI.Panel's top edge)
UI.FOLDED = UI.HEAD_STRIP + UI.FOLD_EDGE

local SIZE = UI.HEAD.piece
local GAP = 5                                       -- between the title and its caret
local OPEN, SHUT, UP = 0, math.pi / 2, math.pi      -- the caret's turn: open, folded, open over its header
local WASH = UI.HOVER.row                           -- the strip's light under the mouse

local heads = setmetatable({}, { __mode = "k" })
local housed = setmetatable({}, { __mode = "k" })   -- a housing -> the head standing on it (UI.HeadTools asks)
-- A button -> { wash, caret, head }: what a head made on it, and the head wearing it now. A button that heads a piece
-- again (a kit's repaint) makes nothing new. (The button's own hooks keep the record.)
local kept = setmetatable({}, { __mode = "kv" })

-- A font string's whole width: measured again only when its words or its font change. Kept here, not on the font
-- string: a title may be the game's own words.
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

-- The tools last laid on a head (UI.HeadTools), laid again as it changes.
local function Relay(self)
	local laid = self.laid
	if laid then UI.HeadTools(self.house, laid.tools, laid.x, laid.wide) end
end

-- A header's strip and accent line: a panel's (shyStrip, shyLine), or a kit plate's (strip, line).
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

-- The title as long as it is, or as long as its room leaves it.
local function Fit(self)
	if not self.fit then return end
	local title = self.title
	title:SetWidth(0)
	if not self.room then return end
	local most = self.room - self:Left() - self.lead - GAP - SIZE.glyph
	title:SetWidth(math.max(1, math.min(title:GetUnboundedStringWidth(), most)))
end

-- The header its piece's dress says (UI.PieceDress), or nil: the core's own.
local function House(house)
	return house.shyLook or (type(house.look) == "table" and house.look) or house
end
local function Dressed(self)
	local h = House(self.house)
	local dress = h.is and h.headStripH0 and UI.Dressed(h.is)
	if not (dress and dress.head) then return nil end
	return dress.head, dress
end

-- Whether its fold shows as the dress's button now, at the header's right, in place of the caret.
local function Keyed(self)
	return self.worn ~= nil and self.worn.fold ~= nil and self.caret ~= nil
end

-- The dress's fold button: its picture for open or folded, on the header's middle at its right.
local function Key(self)
	if not self.button then return end
	local head, dress = self.worn, self.dress
	local on = Keyed(self) and self.foldable and self.shown
	local art = UI.DressKey(self.button, dress, on and head.fold or nil, self.open and "open" or "shut")
	self.key = art
	if not art then return end
	-- (Drawn pressed while the header is held. Hooked once, as it is first dressed: a dressed header's button is ours.
	-- A frame later, after the scripts its owner sets as it builds the piece.)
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
	local to = self.house.bounds and self.house.bounds.owner or self.house
	art.up:ClearAllPoints()
	art.up:SetPoint("RIGHT", to, "TOPRIGHT", head.fold.x or 0, -head.tall / 2)
	art:Light(self.hot)
end

-- Worn as the dress says, or as it was made: its title's words and lettering, and its fold as a button.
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

-- Whether its caret stands at the header's right end now.
local function Ended(self)
	return self.atRight and self.caret ~= nil and not Keyed(self)
end

function Head:Place()
	Wear(self)
	if self.standTitle then self:Stand(self.title, "LEFT", "LEFT", self.lead) end
	if self.atRight and self.caret then self:Stand(self.caret, "RIGHT", "RIGHT", 0) end
	Fit(self)
	if self.lay then self.lay(self) end
	Relay(self)
end

function Head:SetHot(on)
	on = on and self.foldable and self.shown or false
	if on == self.hot then return end
	self.hot = on
	-- (Dressed, only its button lights.)
	if self.worn then
		if self.key then self.key:Light(on) end
		return
	end
	self.wash:SetShown(on)
	-- (A title with a menu of its own is lit by that menu's button.)
	if not self.atRight then UI.Ink(self.title, on and C.hot or self.ink or C.text) end
	UI.Tint(self.caret, on and C.hot or C.text, 1)
end

-- The caret's turn: open, toward what is open (down; up from a header standing under what it folds, SetUnder).
-- Folded, onward: the same whichever way it opens, so it always says which of the two it is.
local function Turn(self)
	if not self.caret then return end
	local turn = self.open and (self.under and UP or OPEN) or SHUT
	if turn == self.turn then return end
	self.turn = turn
	self.caret:SetRotation(turn)
end

function Head:Set(open)
	open = open and true or false
	if open == self.open then return end
	self.open = open
	Turn(self)
	if self.key then Key(self) end
end

function Head:SetBox(box)
	self.box = box
	if box then box.folds = true end
	Turn(self)
end

-- The header stands under what it folds (the minimap low on the screen): it opens upward.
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

-- The room that leaves the title whole: whoever lays the header out gives way to it first.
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

-- How far the fold's mark at the header's right end reaches in from the header's right edge (Head:Right), or nil:
-- none stands there. A tool stood left of it keeps clear of that.
function Head:MarkIn()
	if not (self.caret and self.foldable and self.shown) then return nil end
	if Keyed(self) then
		local fold = self.worn and self.worn.fold
		return fold and fold.w - (fold.x or 0) - self:Right() or nil
	end
	return self.atRight and SIZE.glyph or nil
end

-- Where the whole title ends, its caret with it while one shows, in from the housing's left (nil: unmeasured).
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
		self.caret:SetShown(on and self.foldable and not Keyed(self))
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
	self.caret:SetShown(on and self.shown and not Keyed(self))
	Key(self)
	self.button:EnableMouse(on or held == true)
	if not on then self:SetHot(false) end
	-- (The caret is part of where the title ends: the tools are laid again only as it comes or goes.)
	if on ~= was then Relay(self) end
end

function Head:Release()
	heads[self] = nil
	if housed[self.house] == self then housed[self.house] = nil end
	-- (Its button may head the piece again: nothing of this one's is left on it.)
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

-- The game's words as the title: their font and color kept by the kit first, then lettered and inked as ours.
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
		fit = opts.fit ~= false, open = true, shown = true, foldable = false, hot = false }, Head)
	if opts.words then
		self.title = Adopt(self, opts.words, opts.kit)
		self.standTitle = opts.stand ~= false
	else
		local on = button or (house.bounds and house.bounds.owner) or house
		-- (`ink`: a title in a color of its own, a color or a function. It comes back after the mouse leaves.)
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
		-- The light over the strip, under the words.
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
		-- (Its line is the fold's in every look: shown open, none folded. A look that put it away gives it back.)
		local line = Line(house)
		if line then
			line.shyFold = true
			UI.LineAway(line, false)
		end
		if opts.fold == false then self:SetFoldable(false) end
	end
	-- (Known to its housing before it is first laid: a dress keeps the fold button's room at the header's right.)
	heads[self] = true
	housed[house] = self
	self:Place()
	return self
end

-- The head standing on a housing, or nil.
function UI.PieceHeadOn(house) return housed[house] end

-- Whether the header on a look's housing shows a fold button now: a dress keeps the button's room at its right.
function UI.PieceKeyed(h)
	local head = housed[h.plateSet or h.owner]
	return head ~= nil and head.caret ~= nil and head.foldable and head.shown
end

-- A look worn anew may have a frame of another width: every title stands in from its inner face again. A font tried
-- on is another width too: a title kept at the old one would be cut short.
do
	local function Place(head) head:Place() end
	local lastLook, lastStamp, lastFont
	-- (A head out of sight is placed as its house next shows; in sight, sliced in turns. Skips accent-only swaps.)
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

-- A piece let go of, or back home: which way it opens may have changed, and its caret with it.
Shy:On("SHY_HUD_MOVED", function(box)
	for head in pairs(heads) do
		if head.box == box then Turn(head) end
	end
end)

function UI.FoldLine(house, open)
	local line = Line(house)
	if line then UI.LineWanted(line, open) end
end

---------------------------------------------------------------------------
-- A header's tools
---------------------------------------------------------------------------
-- What stands at a header's right, made one way for every header: the quest card's pager, lens and notes, chat's copy,
-- channels, friends and gear. Each is a square as tall as the strip under its lip, its glyph 12 across in the middle,
-- in the family's make (UI.KeyPress) and bare at rest: the plate comes up under the mouse, held, or while it is on.
-- Words a tool holds (a count, "Back to guide") stand after its glyph, or alone, and are inked as the glyph is.
--   UI.HEAD_TOOL   { size, glyph, gap, tight, words, inset }
--   local b = UI.HeadTool(parent, glyph, opts)
--     glyph         a glyph's file (Shy.Skin.GLYPH), or a sheet's cell { file, coords = { l, r, t, b } }; nil: words alone
--     opts.turn     the glyph turned (radians)
--     opts.words    true: words after the glyph (b.text, b:Fit()); "title": in the title's face
--     opts.scripts  { OnEnter = fn, OnClick = fn, ... }: set before the make, which hooks them
--     opts.fill     the plate's fill (C.bg)
--   b.glyph  b.text  b:Fit()   as wide as its glyph and words, a glyph's room either side (more where the look's
--                               buttons are its own art, whose ends are rounded). Fitted again as its words are set
--                               and as the look or the font changes, so words never run past its edge.
--   b:Able(can)    out of use: dimmed and quiet, its hover still says why (b.can)
--   b:Lit(on)      its plate kept lit (b.isOn)          b:SetRest(color)   its ink at rest (C.dim)
--   b:Want(on)     whether its owner wants it up (b.wanted). It shows where the header has room for it (UI.HeadTools)
--   b.rank         its place among the header's tools when room is short: 1 (the default) stays longest
--   b.wordsRank    its words stand only while this rank fits too; under it the glyph stands alone (b.cut)
--   b.roomless     wanted, but left out for room: its owner offers it elsewhere (the header's menu)
--   UI.HeadToolGap()   what stands between two tools in the look worn: tighter where the look's buttons are its own art
--   UI.HeadTools(house, tools, x, wide)   the tools in a row from a piece header's right, in the order given, each the
--     gap from the last one shown. The first's glyph ends where the header's words end (x more in). A hidden one stands
--     where it would be, so it comes up in its place. Returns the leftmost shown.
--     On a header with a title (UI.PieceHead) the tools stand in the room the whole title leaves, a gap clear of it:
--     rank by rank, each rank whole or not at all, the first rank that doesn't fit and every one after it left out.
--     The title is never cut for them. `wide`: the housing's width as its owner knows it (else it is measured).
--   UI.HeadToolsNeed(house, tools, x)   how wide the housing must be for every tool of `tools` to stand whole beside
--     the title, as they are now (nil: unmeasured)
-- ends: the room words keep from either end where the look's buttons are its own art (the game's red button's rounded
-- caps), in place of `inset`. clear: the least room between the title (its caret and all) and the first tool's plate.
UI.HEAD_TOOL = { size = UI.HEAD_STRIP - UI.HEAD_LIP, glyph = 12, gap = 5, tight = 2, words = 10, apart = 3, dim = 0.35,
	ends = 7, clear = 6 }
local TOOL = UI.HEAD_TOOL
TOOL.inset = (TOOL.size - TOOL.glyph) / 2

local worded = setmetatable({}, { __mode = "k" })   -- tools holding words, fitted again for a new look or font

-- Words lit with the glyph: the head's under the mouse or on, else its ink at rest.
local function ToolLook(b, state)
	if not b.text then return end
	local lit = (state.over and b:IsEnabled()) or state.on
	UI.Ink(b.text, lit and C.head or state.rest or C.dim)
end

-- How wide it stands: whole, or `cut` (its glyph alone). Also what it holds and the room either side of that.
-- The words are measured whole, never as cut, and kept clear of the ends.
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

-- As wide as what it holds.
local function ToolFit(b)
	if not b.text then return end
	local cut = b.cut == true and b.glyph ~= nil
	b.text:SetShown(not cut)
	local width, wide, pad = ToolWidth(b, cut)
	if b.glyph then
		-- (Where a press holds it sunk, it stays sunk.)
		local step = b.shyPress and b.shyPress.step or 0
		b.glyph:ClearAllPoints()
		b.glyph:SetPoint("LEFT", wide > TOOL.glyph and pad + step or TOOL.inset + step, -step)
	end
	b:SetWidth(width)
end

do
	local function Refit(b) ToolFit(b) end
	-- (Another width for a tool's words: every header's row is laid again in the room it has.)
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

-- Its owner wants it up, or not: up at once, and kept only where the header has room for it (UI.HeadTools).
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
		-- (After a glyph the words ride on it, so a press sinks both; alone they sink themselves.)
		if not b.glyph then sink[1] = b.text end
	end
	-- (A glyph with words leads them, ToolFit standing it; alone, either stands in the middle.)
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
		-- (Whatever sets its words, the button grows or shrinks to them. Our own string: its SetText is ours to wrap.)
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

-- Wanted: its owner's word (b:Want), else up now or left out for room.
local function Wanted(b)
	if b.wanted ~= nil then return b.wanted end
	return b:IsShown() or b.roomless == true
end

-- The room a header's tools have: from where the first one's plate ends at the right, in to a gap clear of the whole
-- title. nil: no title stands on the housing, or its width can't be read.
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

-- The ranks that fit in `room`, best first, each whole or not at all: the last one that does (0: none). A rank's
-- row is its wanted tools of that rank or better, their words only where their wordsRank fits too. Each tool is
-- measured once, whole and (where its words can go first) cut: SPAN keeps both while the ranks are tried.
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

local laidBy = setmetatable({}, { __mode = "k" })   -- a row of tools -> the head it was last laid on

function UI.HeadTools(house, tools, x, wide)
	local head = housed[house]
	-- (Laid on this header now: one it stood on before lays it no more.)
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
	local look = house.shyLook and house.shyLook.look or nil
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
			or b.shyToolX ~= ox or b.shyToolLook ~= look then
			b.shyToolHouse, b.shyToolLast, b.shyToolGap, b.shyToolX, b.shyToolLook = house, last, gap, ox, look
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
-- A window that stays up while you play (UI.Window's `fold`: the map and its quests) folds away to its header and
-- opens again. Other windows don't fold. A click on its header folds it; pressed and moved, the header drags it. The caret after its title points the way it opens: down while open,
-- onward while folded, up where it opens over its header. Its header stays where it is through all of it.
-- A window you placed hangs under its header while the screen has room there, else it stands over it, the header at
-- its foot: its own panel steps aside for two plates, the header alone and the body over it, as the map's. Dragged, it
-- turns the moment the room runs out or comes back, its header still in your hand. At its own place, docked or filling
-- the screen, it hangs under its header as it was made. Folded, it is its header alone, on the same plate it stands
-- on open over its header: in every look the header a piece folds to, its title at its left, the caret after it and
-- its buttons at its right. Nothing it holds shows, it has no handles and no line under its strip. Docked, it folds
-- where its host holds it; docked beside one as tall as it (the map's quests), the two fold and open as one. It stays
-- folded with its place (saved.folded). A new look lays its plates again, and the strip takes that look's height.
-- The plates speak for the window (`shyFoldFor` on the header plate, `shyFoldBody` on the one over it): a look that
-- frames windows titles the header plate with the window's words, portrait and buttons, and frames the one over it
-- with no title bar.
--   UI.WindowFold(box)        made so (UI.Window does, with opts.fold)
--   UI.SetFolded(box, on)     folded, or open again
--   UI.IsFolded(box)          folded now
--   UI.IsTurned(box)          open over its header now

local WF = { GAP = 6 }

-- UIParent units per unit of the box.
local function Per(box)
	return box:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function Num(v)
	return type(v) == "number" and not issecretvalue(v) and v or nil
end

-- The caret right after the words that say the window's name, wherever they stand (a look's title bar may set them
-- in its middle: UI.TitleWords), on their middle. Short of the header's controls on a narrow window.
local function Seat(box)
	local F, head = box.shyFold, box.head
	-- (On its header plate, the plate's words where its look says the name itself.)
	local words = (head._house ~= box and head._house and UI.TitleWords(head._house)) or UI.TitleWords(box)
	F.caret:ClearAllPoints()
	if not (words and words:IsShown()) then
		F.caret:SetPoint("LEFT", head, "TOPLEFT", head.x or 0, -(head.mid or 0))
		return
	end
	-- (A logotype is a frame of its own, as wide as it says.)
	local room = Num(words:GetWidth())
	local said = room or 0
	if words.GetStringWidth then
		said = Num(words.GetUnboundedStringWidth and words:GetUnboundedStringWidth() or words:GetStringWidth()) or 0
	end
	local shown = (room and room > 0) and math.min(said, room) or said
	-- (Where they start in their own box, as they are justified: a title in the middle of its bar starts part way in.)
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

-- The box's own panel put away while it stands over its header (its two plates stand in), and worn again.
local function PanelAway(box, away)
	local F = box.shyFold
	if box.shyBg then box.shyBg:SetShown(not away) end
	if box.shyEdge then box.shyEdge:SetShown(not away) end
	for _, t in ipairs(box.shyBrackets or {}) do t:SetShown(not away) end
	UI.PanelHead(box, not away)
	if not box.shyLook then return end
	-- (The look it wore comes back with it: its own, or the theme's.)
	if away then
		F.wore = box.shyLookFixed
		UI.SetLook(box, false)
	else
		UI.SetLook(box, F.wore)
		F.wore = nil
	end
end

-- Its two plates while it stands over its header: the header alone at its foot, a plain one over it for the body.
local function Plates(box)
	local F = box.shyFold
	if F.foot then return end
	local size, look = box.head.size, box.shyLook
	-- (Made as its own panel was: a window's, glazed where it wears the look as a piece does, in its own accent.)
	local glazed = look ~= nil and not look.solid
	F.foot = CreateFrame("Frame", nil, box)
	-- (The header plate speaks for the window: a look that frames windows titles it with the window's words, its tabs
	-- and its buttons.)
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

-- How tall its header plate stands, folded or under it: the plate's strip as its look grows it, and a closing edge.
local function FoldTall(box)
	Plates(box)
	local plate = box.shyFold.foot
	local h = plate.shyLook
	if h then UI.HeadFit(h) end
	local tall = (h and h.headLine or box.head.size.line) + UI.FOLD_EDGE
	-- (Its foot's face as far under the controls as its top's face stands over them: a thick frame's strip is a little
	-- taller. On a whole pixel. A look's own title bar keeps its height: UI.HeadBand.)
	if h and not UI.HeadBand(plate) then
		tall = math.max(tall, 2 * UI.HeadMid(plate, box.head.size))
		tall = UI.Px(tall, UI.Per(box), 1)
	end
	-- (A look that hangs something under its bar keeps the plate tall enough to hold it: its kind's `folded`.)
	local least = h and type(h.look) == "string" and UI.LookSays("folded", h.look)
	if type(least) == "function" then least = least(h) end
	if type(least) == "number" then tall = math.max(tall, least) end
	return tall
end

-- Laid for how it stands now: open under its header, open over it, or folded (its header plate alone).
local function Lay(box)
	local F, head = box.shyFold, box.head
	local turned = F.open and F.turned
	local plated = turned or not F.open
	if plated then Plates(box) end
	-- (The head goes to where it stands first: each look then titles the head standing on it, and only that one.)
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
	-- (Over its header, its body stands in the upper plate: clear of that plate's frame and of the header under it.)
	box.shyBodyIn = turned and function()
		local l, t, r, b = UI.LookContentIn(F.top.shyLook)
		return l, t, r, b + (F.tall or FoldTall(box))
	end or nil
	UI.PlaceBody(box)
	Shy.HUD.Act.Reach(box)   -- (kept on the screen by its header, wherever that stands now)
	Point(box)
end

-- How far the open window hangs under its header, UIParent units; never turning at its own place, docked or filling
-- the screen.
local function Hangs(box)
	local HUD = Shy.HUD
	if box.maxed or HUD.Docked(box) or not (HUD.IsPlaced(box) or HUD.IsDragging(box)) then return -1e9 end
	local F = box.shyFold
	local open = F.open and box:GetHeight() or (box.foldOpen or F.openH or box:GetHeight())
	return (open - FoldTall(box)) * Per(box)
end

-- Where its header's top stands now, UIParent units.
local function HeadTop(box)
	local F = box.shyFold
	local l, b, _, h = Shy.HUD.Act.Rect(box)
	if not l then return nil end
	-- (Over its header: as tall as its plate stands now, which a new look may change before it is laid again.)
	if F.open and F.turned then return l, b + (F.tall or FoldTall(box)) * Per(box) end
	return l, b + h
end

-- Stood so its header's top is at `top` (UIParent units), sized `w` by `h` and kept so. In your hand the engine
-- moves it: it is let go of for that moment and taken up again, the header still under the mouse.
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

-- Turned over its header, or back under it: the header stays where it is.
local function Turned(box, up)
	local F = box.shyFold
	up = up and true or false
	if F.turned == up then return end
	local left, top = HeadTop(box)
	F.turned = up
	Lay(box)
	if left and F.open then Stand(box, left, top) end
end

local Set   -- (folded or opened alone: below)
local Again   -- (laid again for a new look: below)

-- Which way it should stand, looked at again: where it was let go of, sized, opened, or the screen changed. Docked
-- beside a window as tall as it, folded as that one is.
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

-- What it holds, out of sight while folded: its body and every frame and drawing of its own but its header and
-- housing. Only what it put away comes back.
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
	F.looking = true   -- (laid here, step by step: nothing it tells the bus lays it again meanwhile)
	-- (Its place, as it stands, so its header stays put: one at its own place is placed there now. Docked, its host's
	-- side holds it: it is only sized, and stood against that side again.)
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
		-- (Beside a window as tall as it, as tall as that one is open again.)
		local h = HUD.DockTall(box) or box.foldOpen or F.openH or box:GetHeight()
		box.foldTo, box.foldOpen = nil, nil
		F.open = true
		Stow(box, false)
		HUD.Folded(box, false)
		HUD.Resize(box, w, h)
		-- (It opens the way its caret said: that was measured where its header stands.)
		Lay(box)
		if left then Stand(box, left, top) end
	end
	if docked then HUD.Apply(box) end
	HUD.Act.Keep(box).folded = on or nil
	F.looking = nil
	Point(box)
end

-- A window docked beside another as tall as it folds with it, and either's header folds both: the two are one. (The
-- one beside folds first, while it is still as tall as the other, and opens after it, as tall as it is again.)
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
	-- (Its header stays where it is as it opens, closes or turns: it hangs by its top, or by its foot over its header.)
	box.hang, box.foldTurns = true, true
	-- (Kept on the screen by its header: the body may hang off the edge, under it or over it.)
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
	-- (Laid with the header: its words may be another width after any change.)
	local place = head.Place
	head.Place = function(self)
		place(self)
		Seat(box)
	end
	Seat(box)
	-- A click folds it; pressed and moved, the header drags it. (Locked, a press that moves shows the lock.)
	head:SetScript("OnMouseDown", nil)
	head:SetScript("OnMouseUp", nil)
	HUD.Carry(box, head)
	-- (UI.Pull tells a click from a drag: a press that went a drag's distance never folds, wherever it is let go.)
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
	-- Kept folded: folded again the first time it shows (what it holds is made by then).
	local saved = Shy.core.db.hud[box.id]
	if saved and saved.folded then
		local once
		box:HookScript("OnShow", function()
			if once then return end
			once = true
			C_Timer.After(0, function() UI.SetFolded(box, true) end)
		end)
	end
	-- Shown again while folded: what it made meanwhile is put away too.
	box:HookScript("OnShow", function()
		if not F.open then C_Timer.After(0, function() if not F.open then Stow(box, true) end end) end
		-- (A look worn while it was away: laid for it now.)
		if F.owed then C_Timer.After(0, function() if F.owed then Again(box) end end) end
	end)
end

-- In your hand it turns the moment the room under its header runs out or comes back.
Shy:On("SHY_HUD_TURNED", function(box, up)
	if type(box) == "table" and box.shyFold then Turned(box, up) end
end)
-- Let go of, sized, or placed again: which way it stands, looked at again. (Not while a handle sizes it: it is looked
-- at once let go of.) Filled the screen or given back its size: UI.Maximize asks (UI.FoldLookAgain).
for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED" }) do
	Shy:On(event, function(box)
		if type(box) == "table" and box.shyFold and not (Shy.HUD.Sizing and Shy.HUD.Sizing()) then Look(box) end
	end)
end
function UI.FoldLookAgain(box)
	if box.shyFold then Look(box) end
end
-- A look worn anew, once it has dressed the window: its plates laid again, the strip as tall as that look's, and the
-- caret after the words that say its name now. A window out of sight is laid as it shows (its plates are dressed then).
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
-- Folds in a page: a long part of a room folded down to its head and opened under it, the one way every page does it
-- (Home's groups, stat weights, alerts). The head is a caption's line: the caret (onward while folded, down while
-- open), the name in capitals, a short word after it (how many are on, a gist), the rule, and at the right end a mark
-- for each thing it holds, faint for one that's off. Open, the marks give way to the head's tool (a quiet button),
-- if it has one. The whole line takes the click; pointing lights it as any row.
-- The caret stands at the head's left edge: set the head UI.FoldHang() left of what it holds, so its name lines up
-- with it (a gallery or list keeps that much room left of its cards).
--   local head = UI.FoldHead(parent, width, title, onFold, opts)   onFold(head); opts.tall: its height
--   head:Mark(i)              mark i's texture, made the first time (the caller dresses it)
--   head:Spine(tall)          open: the hairline from the caret down `tall` along what it holds (0: none)
--   head:Light(i, lit)        mark i lit, or faint
--   head:SetTool(frame)       stands at the right end while open, the rule stopping short of it
--   head:SetTitle(text)       another name
--   head:Lay(open, said, n)   open or folded, the word after the name (nil: as it was), n marks (nil: as many as last)
-- tall: the line; caret, mark: their sizes; gap: between two marks; dim: a faint mark's alpha; air: round the word
-- after the name; edge: the last mark in from the right end; words: from the caret to the name. In a room: under,
-- from the line to what opens under it; after, the air an open section leaves before the next head; fade, how long
-- what opens takes to come in (seconds). lit: the spine's alpha while its head is pointed at. inset: the caret in
-- from the head's left edge.
UI.FOLD_HEAD = { tall = 30, caret = 10, mark = 16, gap = 5, dim = 0.25, air = 10, edge = 4, words = 6, under = 2,
	after = 12, fade = 0.15, lit = 0.8, inset = 6 }
-- (A gallery's captions are fold heads too: the same line, the same step to the cards under them.)
if UI.GALLERY then UI.GALLERY.CAPTION, UI.GALLERY.CAPTION_UNDER = UI.FOLD_HEAD.tall, UI.FOLD_HEAD.under end
-- How far in a head's name stands: set the head that far left of what it holds to line its name up with it.
function UI.FoldHang() return UI.FOLD_HEAD.inset + UI.FOLD_HEAD.caret + UI.FOLD_HEAD.words end
function UI.FoldHead(parent, width, title, onFold, opts)
	local K = UI.FOLD_HEAD
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, opts and opts.tall or K.tall)
	-- (Pointed at: a soft pane, no bar; the caret stands a little in from its edge.)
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
	-- What is open hangs from its head: a hairline down from the caret along what it holds, lit while pointed at.
	b.spine = b:CreateTexture(nil, "ARTWORK")
	b.spine:SetColorTexture(1, 1, 1, 1)
	b.spine:SetWidth(1)
	b.spine:SetPoint("TOP", b.caret, "BOTTOM", 0, -(b:GetHeight() - K.caret) / 2)
	b.spine:Hide()
	-- Its hairlines one screen pixel each, on the pixel grid: a unit at most scales is a fraction of a pixel, drawn
	-- as none, one or two by where the line falls.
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
	-- (Placed, shown and hidden only as it opens or shuts, or its count of marks changes.)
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
		-- (Open, its name and caret read as the head of what stands under it; folded, they rest.)
		self:Over(self.over == true)
		self:Spine(self.spineTall or 0)
		self.strip = strip
		self:Rule()
	end
	-- The rule from after the word (or the name, while there is no word) to the strip at the right. Both its ends
	-- are placed on the head itself: ends hung on the words and on the head stand a fraction of a pixel apart in
	-- height, and the game draws such a line as nothing or as two pixels.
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

-- UI.RowFit(def): a piece of rows that stands as tall as the rows it holds, up to its most; more scroll inside it.
--   def.box      its Shy.HUD box
--   def.pick     function(): the player's pick, true or false; nil: it fits where it stands docked over or under a piece
--   def.most     function(): the most rows the player lets it show
--   def.rows     function(): the rows it holds now (a plain number)
--   def.size     function(): the height of a piece of no rows, of a row and of the gap between two, its own units
--   def.face     function(): the region that is the piece on the screen (its housing), for the room under it
--   def.still    true: its frame can't be sized in a fight (the game's meter): it is sized out of one, and in a fight
--                only the part of it in sight follows its rows (fit.shown under fit.tall)
--   def.lay      function(fit): stand so now
-- The fit:
--   fit.on       whether it fits now
--   fit.tall     the rows its frame stands at (nil: not fitting)
--   fit.shown    the rows of it in sight: as many as it holds, one at least (an empty piece keeps one row's room)
--   fit:Look(again)   its rows changed, or anything def reads: worked out again, and laid if it changed (`again`:
--                laid whatever it finds: a row's height changed)
--   fit:Height(rows), fit:Rows(height)   a piece of that many rows, and the rows a piece that tall holds
--   fit:Hold(on) held as it stands (in your hand): nothing is worked out until let go
-- The most is what the screen has room for under its top, what hangs under it counted.
-- In a fight a piece the game guards can't follow it (HUD.GuardedOn). So with one docked to it, its frame stands at
-- the rows it holds or your group with pets, whichever is more, before the fight: in the fight it shows all of that
-- and scrolls past it. The same for a still piece standing on its foot, whose top would have to move.
-- While Edit Mode is open it stands at its most.
do
	local Fit = {}
	Fit.__index = Fit
	local all = {}
	local fighting = false   -- from the fight's first word (PLAYER_REGEN_DISABLED), a moment before the game's lock

	-- Your group with pets: the rows a meter may need in a fight.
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

	-- A region's top and foot on the screen, UIParent units (nil: unmeasured).
	local function Span(region)
		local top, foot, scale = region:GetTop(), region:GetBottom(), region:GetEffectiveScale()
		if not (top and foot) or issecretvalue(top) or issecretvalue(foot) then return nil end
		local k = scale / UIParent:GetEffectiveScale()
		return top * k, foot * k
	end

	-- Whether `other` is docked to `box`, or to what is docked to it.
	local function Rides(other, box)
		local HUD, up = Shy.HUD, other
		for _ = 1, 8 do
			up = HUD.Docked(up) and HUD.HostOf(up) or nil
			if not up then return false end
			if up == box then return true end
		end
		return false
	end

	-- The rows the screen has room for: from the piece's top to the screen's foot, less what hangs under the piece.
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

	-- Whether the piece hangs by its top, so it grows downward.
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
			-- (The room is measured out of a fight, and kept through one. Only under a piece that hangs by its top.)
			if not fight then self.room = hangs and Room(self) or nil end
			if self.room then most = Clamp(most, self.room) end
			local rows = def.rows()
			if type(rows) ~= "number" or issecretvalue(rows) then rows = self.rows or 0 end
			self.rows = rows
			local ready = HUD.GuardedOn(box) or (def.still and not hangs)
			if HUD.IsUnlocked() then
				tall, shown = most, most
			elseif ready then
				-- (As much as the fight may need, stood before it. In it, all of that shows.)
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
	-- (One function for every wait: a piece moved makes nothing new.)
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

	-- What changes where a piece stands, what hangs under it or how many may fight beside you.
	-- (SHY_HUD_PLACES: another layout's places put on.)
	for _, name in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RELAID", "SHY_HUD_PLACES", "SHY_HUD_LAYOUT", "SHY_HUD_FOLDED", "SHY_HUD_RESIZED" }) do
		Shy:On(name, LookSoon)
	end
	local events = CreateFrame("Frame")
	for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "UNIT_PET",
		"PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
		events:RegisterEvent(name)
	end
	events:SetScript("OnEvent", function(_, event)
		-- (A fight's start is acted on at once: the game still lets a guarded piece be moved in this call.)
		if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
			fighting = event == "PLAYER_REGEN_DISABLED"
			LookAll()
		else
			LookSoon()
		end
	end)
end

-- UI.InColumn(box): whether a piece stands in a column of pieces: docked over or under one with a header, or with
-- one docked so to it. (What has no header, an info bar, only passes the column on.)
-- UI.ColumnDress(house, box): a housing told where its piece stands: alone, it wears what its look says for that
-- (`alone`, Looks/Native.lua). It follows as the piece is let go of, never while it is in your hand. box nil: alone.
do
	local UPRIGHT = { TOP = true, BOTTOM = true }
	local told = setmetatable({}, { __mode = "k" })   -- housing -> its piece (false: none)

	-- Whether a header stands on `box`: the head's own piece, or a frame its housing is part of.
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
	-- The piece `box` is docked over or under.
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

-- UI.CoverRiders(box, on): a piece opened in a fight over the guarded pieces docked under it, which the game holds
-- where they stood: they go out of sight until it is folded again (on false) or the fight ends, then are as they
-- were. Only their alpha is set, which the game allows on a guarded piece in a fight.
do
	local faded = {}   -- piece -> the alpha it had
	local function Back()
		for other, alpha in pairs(faded) do
			faded[other] = nil
			-- (One that set its own alpha meanwhile keeps it.)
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

-- A new screen size: room under a header changes with it.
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
