-- Tracking on the square minimap: a round button in the map's top left corner, and the list it opens. Minimap.lua hides
-- the game's tracking button while this is on.
--
-- Names used here:
--   lens     the button. It shows the icon of the tracking spell that's on, or a magnifying glass.
--   find     a tracking spell, like Find Herbs
--   shows    what else the map can mark, like mailboxes (the filters in the game's tracking menu)
--   lost     the find that stopped when you died. The lens turns gold, and a click casts it again.
--   cards    more round icons behind the lens, one for each other find that's on. They spread out while the mouse is
--            on the lens.
--   tray     the list: a cell for each find, two in a row, then a strip of squares for `shows`
--   furnish  the opacity Minimap.lua gives the lens while nothing is on. It fades in with the zoom and dial.
--
-- Don't call SetTexture again on a spell's icon while the game is still loading it: with another filter, that crashed
-- the client. That's why the code here only sets an icon when it changed.

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local C, P = Shy.Skin.colors, UI.colors
local Make = Shy.Top.Make
local CELL = Make.CELL

local L = {}
ns.Lens = L

local K = {
	ON_MAP = 3,                    -- inset from the map's corner, the same as the zoom and dial
	LEVEL = Shy.MINIMAP_LEVEL.over,   -- frame levels over the map, above its pins
	GLASS = 18,                    -- icon size
	CROP = 0.08,                   -- cuts off a spell icon's border
	GLYPH = 12, REST = 0.62,       -- the magnifying glass's size, and its opacity without the mouse on it
	LOST = 0.55,                   -- brightness of a lost find's icon
	GLOW = 2.1, GLOW_OVER = 0.34, GLOW_LOST = 0.6,   -- size as a multiple of the lens, then two opacities
	ASKED = 1.5,                   -- see `want`
	GLEAM = 0.7, GLEAM_REACH = 150, GLEAM_WIDE = 2,   -- see Gleam: seconds, length, thickness
	WORDS = 6,                     -- gap between the lens and the tray's title
	CAPTION = UI.TYPE.tiny, TITLE = UI.TYPE.card, APART = 6.5,   -- APART: from the middle to each line of text
	PICTURE = 16,                  -- icon size in a square
	WASH = 0.5, BAND = 2, OFF = 0.5,   -- a square that's on: fill opacity, top line. OFF: icon opacity when it's off
	NAME = 11,                     -- font size of a find's name
	ABOVE = 20,                    -- frame levels the lens is above its open tray
	DECK = 3,                      -- most cards shown. The tooltip lists every find.
	OVER = 8,                      -- frame levels the lens is above the stage. Each card needs two below it.
	PEEK = 9, FAN = 20,            -- how far each card is from the one before: normally, and spread out
	DEAL = 0.16,                   -- seconds the cards take to move
	CAST = 80, SHADE = 0.75, FACE = 25,   -- the shadow on a card: its size, its opacity, the circle it's cut to
	SAYS = 20,                     -- longest title, in bytes, that names both finds
	ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
	-- Cut from the names, because the tray's title already says it. Only matches English names.
	LEADS = { "^Find (.+)", "^Track (.+)", "^Sense (.+)" },
}

local stage, lens, tray, gleam
local standing = false   -- the lens is in use
local finds, shows = {}, {}
-- index -> { on, at }: what you just picked. Casting takes a moment, so your pick shows for K.ASKED seconds, then what
-- the game reports.
local want = {}
local last               -- the find you last turned on. A right click turns it on again.
local dropped            -- the find that was on when you died
local furnish = 1
local over = false       -- the mouse is on the lens
local found = {}         -- the finds that are on, the lens's first (On)
-- live: a card is showing. reach: how far out the furthest card is. peek, fan: K.PEEK and K.FAN in whole pixels.
-- hit: how far the lens's mouse area extends over the cards. t: seconds into the animation.
local deck = { cards = {}, live = false, reach = 0, peek = K.PEEK, fan = K.FAN, hit = 0, t = 0 }
local Look, Fill, Tip

local function Plain(value)
	if issecretvalue(value) then return nil end
	return value
end

local function Short(name)
	for _, lead in ipairs(K.LEADS) do
		local rest = name:match(lead)
		if rest then return rest end
	end
	return name
end

local function Alive()
	local dead = UnitIsDeadOrGhost("player")
	if issecretvalue(dead) then return false end
	return not dead
end

-- Fills `finds` and `shows` from the game's list.
local function Read()
	local now, was = GetTime(), {}
	for _, row in ipairs(finds) do was[row.spell] = row.real end
	wipe(finds)
	wipe(shows)
	local lastOn = false
	for index = 1, C_Minimap.GetNumTrackingTypes() do
		local filter, info = C_Minimap.GetTrackingFilter(index), C_Minimap.GetTrackingInfo(index)
		if filter and info then
			local name = Plain(info.name)
			local real = Plain(info.active) == true
			local asked = want[index]
			if asked and now - asked.at >= K.ASKED then
				want[index] = nil
				asked = nil
			end
			local on = real
			if asked then on = asked.on end
			local row = { index = index, name = name or "", texture = info.texture, on = on, real = real }
			if filter.spellID then
				row.spell = filter.spellID
				if name then row.name = Short(name) end
				finds[#finds + 1] = row
				if on and row.spell == last then lastOn = true end
				-- It stopped because you died, not because you turned it off.
				if not real and was[row.spell] and not asked and not Alive() then dropped = row.spell end
			elseif MinimapConstants.OPTIONAL_FILTERS[filter.filterID] then
				-- Our icon for it, if there is one.
				row.subject = Shy.Art.Tracked and Shy.Art.Tracked(filter.filterID) or nil
				if row.subject and not Shy.Art.File(row.subject) then row.subject = nil end
				shows[#shows + 1] = row
			end
		end
	end
	if not lastOn then
		for _, row in ipairs(finds) do
			if row.on then
				last = row.spell
				break
			end
		end
	end
end

local function Row(spell)
	for _, row in ipairs(finds) do
		if row.spell == spell then return row end
	end
end

-- Returns the find the lens shows: the last one you turned on, or the first that's on.
local function Held()
	local first
	for _, row in ipairs(finds) do
		if row.on then
			if row.spell == last then return row end
			first = first or row
		end
	end
	return first
end

-- Refills `found` and returns it.
local function On()
	wipe(found)
	local front = Held()
	if not front then return found end
	found[1] = front
	for _, row in ipairs(finds) do
		if row.on and row ~= front then found[#found + 1] = row end
	end
	return found
end

-- The tray's title, or nil while nothing is on.
local function Says()
	local count = #found
	if count == 0 then return nil end
	local first = found[1].name
	if count == 1 then return first end
	if count == 2 then
		local both = first .. " and " .. found[2].name
		if #both <= K.SAYS then return both end
	end
	return first .. " and " .. (count - 1) .. " more"
end

local function Lost()
	if not dropped or not Alive() then return nil end
	return Row(dropped)
end

local function Ask(row, on)
	if row.on == on then return end
	C_Minimap.SetTracking(row.index, on)
	want[row.index] = { on = on, at = GetTime() }
	row.on = on
end

-- Plays a light along the map's top and left edges, from the lens.
local function Gleam()
	if not gleam then return end
	local r, g, b = Theme.light[1], Theme.light[2], Theme.light[3]
	gleam.top:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 1))
	gleam.side:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
	gleam.at = 0
	gleam:Show()
end

-- Shows what the game reports once your pick has timed out (see `want`).
local function Settle()
	C_Timer.After(K.ASKED + 0.05, function()
		if not standing then return end
		Read()
		Look()
		if over then Tip() end
	end)
end

local function Changed()
	dropped = nil
	Gleam()
	Look()
	Settle()
end

local function Turn(row, on)
	Ask(row, on)
	if on then last = row.spell end
	Changed()
end

local function Stop()
	for _, each in ipairs(finds) do Ask(each, false) end
	Changed()
end

local function Close()
	if tray then tray:Hide() end
end

local function Border()
	local look = tray.shyLook
	return look and math.max(UI.LookBorder(look)) or 0
end

local function Words(parent, font, side)
	return UI.Words(parent, font, nil, { wrap = false, justify = side })
end

local function Hair(parent)
	local t = parent:CreateTexture(nil, "ARTWORK", nil, 3)
	t:SetColorTexture(1, 1, 1, 1)
	UI.Tint(t, C.metal, CELL.LINE)
	return t
end

local function FindCell(parent)
	local cell = Make.Cell(parent, "Button")
	cell.name:SetFontObject(UI.TitleFont(K.NAME))
	UI.Follow(cell.name)
	cell:SetScript("OnEnter", function(self) self:Hot(true) end)
	cell:SetScript("OnLeave", function(self) self:Hot(false) end)
	cell:SetScript("OnClick", function(self)
		if self.row then Turn(self.row, not self.row.on) end
	end)
	return cell
end

-- `tall` and Rule are what Make.Still needs from every row in the tray.
local function FindRow()
	local row = CreateFrame("Frame", nil, tray)
	row:SetHeight(CELL.ROW)
	row.tall = CELL.ROW
	row.cells = { FindCell(row), FindCell(row) }
	row.cells[1]:SetPoint("TOPLEFT")
	row.cells[2]:SetPoint("TOPLEFT", row, "TOP")
	row.split = Hair(row.cells[2].over)
	row.split:SetWidth(CELL.RULE)
	row.split:SetPoint("TOPLEFT")
	row.split:SetPoint("BOTTOMLEFT")
	function row:Rule(on)
		for _, cell in ipairs(self.cells) do cell:Rule(on) end
	end
	return row
end

local function Square()
	local b = CreateFrame("Button", nil, tray.strip)
	b:SetHeight(CELL.ROW)
	b.wash = b:CreateTexture(nil, "BACKGROUND")
	b.wash:SetAllPoints()
	b.wash:SetColorTexture(1, 1, 1, 1)
	UI.Tint(b.wash, P.fill, K.WASH)
	b.band = b:CreateTexture(nil, "ARTWORK", nil, 2)
	b.band:SetColorTexture(1, 1, 1, 1)
	b.band:SetHeight(K.BAND)
	b.band:SetPoint("TOPLEFT")
	b.band:SetPoint("TOPRIGHT")
	UI.Tint(b.band, Theme.light)
	b.picture = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.picture:SetSize(K.PICTURE, K.PICTURE)
	b.picture:SetPoint("CENTER", 0, -K.BAND / 2)
	b.hot = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	b.hot:SetAllPoints()
	b.hot:SetColorTexture(1, 1, 1, CELL.HOT)
	b.hot:Hide()
	b.split = Hair(b)
	b.split:SetWidth(CELL.RULE)
	b.split:SetPoint("TOPLEFT")
	b.split:SetPoint("BOTTOMLEFT")
	b:SetScript("OnEnter", function(self)
		self.hot:Show()
		tray.over = self.row
		Fill()
	end)
	b:SetScript("OnLeave", function(self)
		self.hot:Hide()
		if tray.over == self.row then tray.over = nil end
		Fill()
	end)
	b:SetScript("OnClick", function(self)
		local row = self.row
		if not row then return end
		Ask(row, not row.on)
		Fill()
		Settle()
	end)
	return b
end

local function Build()
	tray = CreateFrame("Frame", "ShySkinTracking", stage)
	tray:SetFrameStrata("DIALOG")
	tray:SetPoint("TOPLEFT")
	tray:EnableMouse(true)   -- so clicks don't reach the map under it
	tray:Hide()
	-- The first row: the lens, and a caption and title beside it.
	local head = CreateFrame("Frame", nil, tray)
	head.caption = Words(head, UI.NameFont(K.CAPTION), "LEFT")
	head.title = Words(head, UI.TitleFont(K.TITLE), "LEFT")
	UI.Follow(head.title)
	UI.Ink(head.caption, P.dim)
	function head:Rule() end
	tray.head = head
	tray.rows = {}
	tray.heading = Make.Heading(tray)
	local strip = CreateFrame("Frame", nil, tray)
	strip:SetHeight(CELL.ROW)
	strip.tall = CELL.ROW
	strip.rule = Hair(strip)
	strip.rule:SetHeight(CELL.RULE)
	strip.rule:SetPoint("TOPLEFT")
	strip.rule:SetPoint("TOPRIGHT")
	function strip:Rule(on) self.rule:SetShown(on) end
	strip.squares = {}
	tray.strip = strip
	-- Escape closes it, or a click anywhere but on it and the lens.
	UI.EscClose(tray)
	tray:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	tray:SetScript("OnHide", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		self.over = nil
		L.Raise(stage:GetFrameStrata(), stage:GetFrameLevel() + K.OVER)
		if ns.FurnishMap then ns.FurnishMap() end
		Look()
	end)
	tray:SetScript("OnEvent", function(self)
		local on = self:IsMouseOver()
		local onLens = lens:IsMouseOver()
		if issecretvalue(on) or issecretvalue(onLens) then return end
		if not on and not onLens then Close() end
	end)
end

-- Lays out the tray's rows, as wide as the map.
local function Lay()
	local rows = { tray.head }
	local needed = math.ceil(#finds / 2)
	for i = 1, math.max(needed, #tray.rows) do
		local row = tray.rows[i]
		if i <= needed then
			if not row then
				row = FindRow()
				tray.rows[i] = row
			end
			row:Show()
			rows[#rows + 1] = row
		elseif row then
			row:Hide()
		end
	end
	rows[#rows + 1] = tray.heading
	rows[#rows + 1] = tray.strip
	local squares = tray.strip.squares
	for i = 1, math.max(#shows, #squares) do
		if i <= #shows and not squares[i] then squares[i] = Square() end
		squares[i]:SetShown(i <= #shows)
	end
	-- The first row fits around the lens, which stays where it is on the map.
	Make.House(tray)
	local edge = Border()
	local head = tray.head
	local inset = lens.inset or K.ON_MAP
	head.tall = inset * 2 + Make.FACE - edge
	head:SetHeight(head.tall)
	head.x, head.mid, head.at = inset + Make.FACE + K.WORDS - edge, inset + Make.FACE / 2 - edge, nil
	L.Lead()
	local wide = Minimap:GetWidth() * Minimap:GetEffectiveScale() / tray:GetEffectiveScale()
	Make.Still(tray, wide, rows)
	local half = (wide - 2 * edge) / 2
	for i = 1, needed do
		for _, cell in ipairs(tray.rows[i].cells) do cell:SetWidth(half) end
	end
	local each = (wide - 2 * edge) / math.max(1, #shows)
	for i = 1, #shows do
		local b = squares[i]
		b:SetWidth(each)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", tray.strip, "TOPLEFT", (i - 1) * each, 0)
		b.split:SetShown(i > 1)
	end
end

-- Updates the tray's text, cells and squares.
function Fill()
	local head, held = tray.head, On()[1]
	head.caption:SetText(#finds > 0 and "FINDING" or "TRACKING")
	head.title:SetText(Says() or (#finds > 0 and "Nothing" or "Nothing to find"))
	UI.Ink(head.title, held and C.text or P.dim)
	for i, row in ipairs(finds) do
		local cell = tray.rows[math.ceil(i / 2)].cells[(i - 1) % 2 + 1]
		cell.row = row
		cell:Show()
		-- Only if it changed, because Set also sets the icon, and hovering a square runs Fill.
		local says = tostring(row.texture) .. ":" .. row.name .. (row.on and "+" or "-")
		if cell.says ~= says then
			cell.says = says
			cell:Set({ icon = row.texture, name = row.name, nameColor = row.on and C.text or P.dim,
				mark = row.on and Theme.light or nil, fill = row.on and P.fill or nil })
			cell:Share(1)
			cell:Pulse(0)   -- hides the light Set puts along the top
			cell.name:ClearAllPoints()
			cell.name:SetPoint("LEFT", cell, "LEFT", CELL.TAB + CELL.PAD, 0)
			cell.name:SetPoint("RIGHT", cell, "RIGHT", -CELL.PAD, 0)
			cell.icon:SetDesaturated(not row.on)
		end
	end
	if #finds % 2 == 1 then
		local spare = tray.rows[math.ceil(#finds / 2)].cells[2]
		spare.row = nil
		spare:Hide()
	end
	local on = 0
	for i, row in ipairs(shows) do
		local b = tray.strip.squares[i]
		b.row = row
		local shows = row.subject or row.texture
		if b.shows ~= shows then
			b.shows = shows
			if row.subject then
				Shy.Art.Set(b.picture, row.subject, K.PICTURE)
			else
				UI.Mipped(b.picture, row.texture)
				b.picture:SetSize(K.PICTURE, K.PICTURE)
			end
		end
		b.picture:SetDesaturated(not row.on)
		b.picture:SetAlpha(row.on and 1 or K.OFF)
		b.wash:SetShown(row.on)
		b.band:SetShown(row.on)
		if row.on then on = on + 1 end
	end
	local said = tray.over
	tray.heading:Set({ file = Shy.Skin.GLYPH.lens, color = said and C.text or P.dim,
		title = said and said.name or ("On the map \194\183 " .. on .. " of " .. #shows) })
end

local function Open()
	if not tray then Build() end
	UI.TipHide(lens, true)
	Read()
	Lay()
	Fill()
	L.Raise("DIALOG", tray:GetFrameLevel() + K.ABOVE)
	tray:Show()
	if ns.FurnishMap then ns.FurnishMap() end   -- hides the dial, which is under the tray
	Look()
end

-- Draws the lens or a card: a round icon with a ring around it.
local function Glass(frame)
	frame:SetSize(Make.FACE, Make.FACE)
	frame.ring = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(frame.ring, Shy.MEDIA .. "Dial")
	frame.ring:SetSize(Make.FACE, Make.FACE)
	frame.ring:SetPoint("CENTER")
	frame.picture = frame:CreateTexture(nil, "ARTWORK", nil, 2)
	frame.picture:SetSize(K.GLASS, K.GLASS)
	frame.picture:SetPoint("CENTER")
	frame.picture:SetTexCoord(K.CROP, 1 - K.CROP, K.CROP, 1 - K.CROP)
	frame.round = frame:CreateMaskTexture()
	frame.round:SetTexture(K.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	frame.round:SetAllPoints(frame.picture)
	frame.picture:AddMaskTexture(frame.round)
	UI.Concentric(frame.ring, frame.picture)
	-- Holds the look's ring, above the icon.
	frame.above = CreateFrame("Frame", nil, frame)
	frame.above:SetAllPoints()
	frame.above:EnableMouse(false)
	frame.ring.look = UI.LookRing(frame.ring, Make.RING, frame.above)
end

-- Puts card i below the lens and the cards before it. Each uses two levels: itself and `above`.
local function Under(card, i)
	local level = lens:GetFrameLevel() - 2 * i
	card:SetFrameStrata(lens:GetFrameStrata())
	card:SetFrameLevel(level)
	card.above:SetFrameLevel(level + 1)
end

-- Sets the lens's strata and level, and moves the cards with it.
function L.Raise(strata, level)
	lens:SetFrameStrata(strata)
	lens:SetFrameLevel(level)
	for i, card in ipairs(deck.cards) do Under(card, i) end
end

-- Creates card i, with a shadow on it from the card or lens before it. A mask keeps the shadow off the map.
local function Card(i)
	local card = CreateFrame("Frame", nil, lens)
	card:EnableMouse(false)
	Glass(card)
	UI.Tint(card.ring, C.metal)
	card.shade = card.above:CreateTexture(nil, "OVERLAY")
	card.shade:SetTexture(Shy.Brand.GLOW)
	card.shade:SetSize(K.CAST, K.CAST)
	card.shade:SetPoint("CENTER", deck.cards[i - 1] or lens, "CENTER")
	card.shade:SetVertexColor(0, 0, 0, K.SHADE)
	card.face = card.above:CreateMaskTexture()
	card.face:SetTexture(K.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	card.face:SetSize(K.FACE, K.FACE)
	card.face:SetPoint("CENTER")
	card.shade:AddMaskTexture(card.face)
	UI.Concentric(card.shade)
	card.at, card.from, card.to, card.gone = 0, 0, 0, false
	card:Hide()
	deck.cards[i] = card
	Under(card, i)
	return card
end

-- Places the tray's title to the right of the lens and its cards.
function L.Lead()
	local head = tray and tray.head
	if not head or not head.x then return end
	local x = head.x + deck.reach
	if head.at == x then return end
	head.at = x
	head.caption:ClearAllPoints()
	head.caption:SetPoint("LEFT", head, "TOPLEFT", x, -(head.mid - K.APART))
	head.title:ClearAllPoints()
	head.title:SetPoint("LEFT", head, "TOPLEFT", x, -(head.mid + K.APART - 1))
end

-- Places each card `share` (0 to 1) of the way from card.from to card.to. At 1, cards that are `gone` are hidden.
local function Deal(share)
	local reach, live = 0, false
	for _, card in ipairs(deck.cards) do
		if card:IsShown() then
			if share >= 1 and card.gone then
				card:Hide()
			else
				card.at = share >= 1 and card.to or card.from + (card.to - card.from) * share
				card:SetPoint("CENTER", lens, "CENTER", card.at, 0)
				live = true
				if card.at > reach then reach = card.at end
			end
		end
	end
	deck.live, deck.reach = live, reach
	if tray and tray:IsShown() then L.Lead() end
end

-- deck.run's OnUpdate. It's only shown while cards are moving.
local function Dealing(self, elapsed)
	deck.t = deck.t + elapsed
	local u = deck.t / K.DEAL
	if u >= 1 then
		self:Hide()
		Deal(1)
	else
		Deal(1 - (1 - u) * (1 - u))
	end
end

-- Updates the cards for `found` and moves them to their places. now: without the animation.
function L.Spread(now)
	local count = math.min(math.max(#found - 1, 0), K.DECK)
	if count == 0 and not deck.live then return end
	local step = (over and not (tray and tray:IsShown())) and deck.fan or deck.peek
	local moves = false
	for i = 1, math.max(count, #deck.cards) do
		local card = deck.cards[i]
		if i <= count then
			card = card or Card(i)
			local row = found[i + 1]
			if card.shows ~= row.texture then
				card.shows = row.texture
				card.picture:SetTexture(row.texture)
			end
			if not card:IsShown() then
				local before = deck.cards[i - 1]
				card.at = before and before.at or 0
				card:Show()
			end
			card.gone, card.to = false, i * step
		elseif card:IsShown() then
			card.gone, card.to = true, 0
		end
		if card:IsShown() then
			card.from = card.at
			if card.gone or card.at ~= card.to then moves = true end
		end
	end
	local hit = count * step
	if deck.hit ~= hit then
		deck.hit = hit
		lens:SetHitRectInsets(0, -hit, 0, 0)
	end
	if not moves then return end
	if now then
		deck.run:Hide()
		Deal(1)
	else
		deck.t = 0
		deck.live = true
		deck.run:Show()
	end
end

-- Shows the lens's tooltip.
function Tip()
	if tray and tray:IsShown() then return end
	local held, lost = On()[1], nil
	if not held then lost = Lost() end
	if lost then
		UI.Tip(lens, lost.name, "This stopped when you died.", { side = "LEFT", note = "Stopped" })
	elseif #found > 1 then
		local rows = {}
		for i, row in ipairs(found) do rows[i] = { icon = row.texture, text = row.name, wrap = false } end
		UI.Tip(lens, "Finding " .. #found .. " things", nil, { side = "LEFT", sections = { { rows = rows } } })
	elseif held then
		UI.Tip(lens, "Finding " .. held.name, nil, { side = "LEFT" })
	elseif #finds > 0 then
		UI.Tip(lens, "Tracking", "You aren't finding anything.", { side = "LEFT" })
	else
		UI.Tip(lens, "Tracking", "Choose what your map shows.", { side = "LEFT" })
	end
end

-- Updates the lens, its cards and the open tray.
function Look()
	if not lens then return end
	local held, lost = On()[1], nil
	if not held then lost = Lost() end
	local row = held or lost
	local open = tray ~= nil and tray:IsShown()
	lens.stays = row ~= nil
	lens.picture:SetShown(row ~= nil)
	lens.glyph:SetShown(row == nil)
	if row then
		local shade = lost and K.LOST or 1
		if lens.shows ~= row.texture then
			lens.shows = row.texture
			lens.picture:SetTexture(row.texture)
		end
		lens.picture:SetDesaturated(lost ~= nil)
		lens.picture:SetVertexColor(shade, shade, shade)
	else
		UI.Tint(lens.glyph, over and C.lit or C.glyph, over and 1 or K.REST)
	end
	UI.Tint(lens.ring, lost and P.alert or ((over or open) and C.lit or (row and C.metal or C.idle)))
	lens.ring.look:Plain(lost == nil)
	lens.glow:SetShown(lost ~= nil or over)
	if lost then
		UI.Tint(lens.glow, P.alert, K.GLOW_LOST)
	elseif over then
		UI.Tint(lens.glow, Theme.light, K.GLOW_OVER)
	end
	lens:SetAlpha((lens.stays or open) and 1 or furnish)
	L.Spread()
	if open then Fill() end
end

local function Click(_, button)
	local held, lost = Held(), nil
	if not held then lost = Lost() end
	if button == "RightButton" then
		if held then
			last = held.spell
			Stop()
		elseif lost then
			dropped = nil
			Look()
		elseif last and Row(last) then
			Turn(Row(last), true)
		end
	elseif lost then
		Turn(lost, true)
	elseif tray and tray:IsShown() then
		Close()
	else
		Open()
	end
	if over then Tip() end
end

local function MakeLens()
	stage = CreateFrame("Frame", nil, Minimap)
	stage:SetAllPoints(Minimap)
	stage:SetFrameLevel(Minimap:GetFrameLevel() + K.LEVEL)
	stage:EnableMouse(false)

	lens = CreateFrame("Button", nil, stage)
	Glass(lens)
	lens:SetFrameLevel(stage:GetFrameLevel() + K.OVER)
	lens:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	lens.glow = lens:CreateTexture(nil, "BACKGROUND")
	lens.glow:SetTexture(Shy.Brand.GLOW)
	lens.glow:SetSize(Make.FACE * K.GLOW, Make.FACE * K.GLOW)
	lens.glow:SetPoint("CENTER")
	lens.glow:SetBlendMode("ADD")
	lens.glow:Hide()
	lens.glyph = lens:CreateTexture(nil, "ARTWORK", nil, 2)
	UI.Mipped(lens.glyph, Shy.Skin.GLYPH.lens)
	lens.glyph:SetSize(K.GLYPH, K.GLYPH)
	lens.glyph:SetPoint("CENTER")
	UI.Concentric(lens.glow, lens.glyph)
	-- Don't enable the mouse wheel here, or scrolling over the lens won't zoom the map.
	lens:SetScript("OnClick", Click)
	lens:SetScript("OnEnter", function()
		over = true
		if ns.WakeMap then ns.WakeMap() end
		Look()
		Tip()
	end)
	lens:SetScript("OnLeave", function(self)
		over = false
		UI.TipHide(self)
		Look()
	end)

	gleam = CreateFrame("Frame", nil, stage)
	gleam:SetAllPoints()
	gleam:EnableMouse(false)
	gleam:Hide()
	gleam.top = gleam:CreateTexture(nil, "OVERLAY")
	gleam.top:SetColorTexture(1, 1, 1, 1)
	gleam.top:SetHeight(K.GLEAM_WIDE)
	gleam.top:SetPoint("TOPLEFT")
	gleam.side = gleam:CreateTexture(nil, "OVERLAY")
	gleam.side:SetColorTexture(1, 1, 1, 1)
	gleam.side:SetWidth(K.GLEAM_WIDE)
	gleam.side:SetPoint("TOPLEFT")
	gleam:SetScript("OnUpdate", function(self, elapsed)
		self.at = self.at + elapsed
		local u = self.at / K.GLEAM
		if u >= 1 then
			self:Hide()
			return
		end
		local reach = math.max(1, K.GLEAM_REACH * (1 - (1 - u) * (1 - u)))
		self.top:SetWidth(reach)
		self.side:SetHeight(reach)
		self:SetAlpha(1 - u)
	end)

	deck.run = CreateFrame("Frame", nil, lens)
	deck.run:Hide()
	deck.run:SetScript("OnUpdate", Dealing)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "MINIMAP_UPDATE_TRACKING", "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE",
		"PLAYER_UNGHOST" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	local function Seen(_, event)
		if not standing then return end
		if event == "PLAYER_DEAD" then
			local held = Held()
			if held then dropped = held.spell end
		end
		Read()
		-- You're alive again and the game kept it on, so nothing was lost.
		if dropped and Alive() and Held() then dropped = nil end
		Look()
		if over then Tip() end
	end
	events:SetScript("OnEvent", Seen)
	-- You may have learned a tracking spell.
	Shy:On("SHY_SPELLS", function() Seen(nil, "SHY_SPELLS") end)
end

-- Turns the lens on or off. Minimap.lua turns it on for a square map.
function L.Stand(on)
	on = on and not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameTrackingDisabled)
	if on and standing and stage then
		L.Seat()
		stage:Show()
		Look()
		return
	end
	standing = on
	if Shy.SetMinimapTracking then Shy.SetMinimapTracking(on) end
	if on then
		if not stage then MakeLens() end
		L.Seat()
		stage:Show()
		Read()
		Look()
	elseif stage then
		Close()
		stage:Hide()
	end
end

function L.Stands()
	return standing
end

-- Returns whether the tray is open.
function L.Open()
	return tray ~= nil and tray:IsShown()
end

-- Places the lens. It keeps its size when the map is resized, and sits on whole pixels so its ring stays sharp.
function L.Seat()
	if not stage then return end
	stage:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))
	lens.inset = UI.BoxPixels(lens, K.ON_MAP)
	lens:ClearAllPoints()
	lens:SetPoint("TOPLEFT", lens.inset, -lens.inset)
	deck.peek, deck.fan = UI.BoxPixels(lens, K.PEEK), UI.BoxPixels(lens, K.FAN)
	if deck.live then L.Spread(true) end
end

-- Minimap.lua calls this as its zoom and dial fade in and out.
function L.Furnish(alpha)
	furnish = alpha
	if lens and standing and not lens.stays and not (tray and tray:IsShown()) then lens:SetAlpha(alpha) end
end

-- For tests.
function L.State()
	local held, lost = Held(), nil
	if not held then lost = Lost() end
	return { finds = finds, shows = shows, held = held, lost = lost, lens = lens, tray = tray, stage = stage, gleam = gleam,
		found = On(), deck = deck }
end
