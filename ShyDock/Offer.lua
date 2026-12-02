-- The console's step in ShyCore's setup window: use the console or leave the
-- screen alone, which layout (a card each: the screen's bottom band with that
-- layout, where the four differ), which size, whether the bars grow with the
-- character or come all at once, whether each side bar stands out or tucks
-- away in its drawer, the gryphons (off once a layout of ours is picked, on again in a click), whether the menu tucks
-- into a drawer, and
-- (with ShyBags) whether the bag buttons stand with the menu or in the bags.
-- Layout.SetUp only ever runs from a player's click. Every pick goes on the screen as it is made, the
-- picks standing when the page comes up too (O.Wear); closing without Finish puts back what stood.
--
-- The page flows to the width the window gives it (700 to 1000 across):
--   a band naming what happens to your screen, "Set it up" or "Keep mine" at its right; gold while the
--   layout in use is one you made your own (Layout.Custom), which Finish then leaves alone
--   the layouts as cards, four across in two rows, the one picked lit, the one in use badged
--   two columns under them, a section each under a caption with its small drawing at the caption's end:
--   the size and the bars at the left, the side bars and the menu (and the bag buttons) at the right; a
--   choice that doesn't apply to the layout picked isn't shown, and the section says why

local ADDON, ns = ...
local UI = Shy.UI
local S = Shy.Setup
local C = UI.colors
local min, max, floor = math.min, math.max, math.floor

local O = {}
ns.Offer = O

-- What a first setup from this window switches on (Layout.lua, Furnish). The damage meter, cooldown
-- manager and personal resource display are the game step's settings: that step runs first.
local MADE_OF = "action bars 2 to 5"

-- Keys laid out, or about to be (ShyCore's keys, its pick in this window): a layout of keys stands on every
-- bar, the flyout's with them, so the bars don't grow with the character; they are all there.
local function Keyed()
	return Shy.Keys ~= nil and Shy.Keys.Wanted and Shy.Keys.Wanted() or false
end

-- Whether the picks give bars that grow.
local function Grow(pick)
	return pick.grow and not Keyed() and true or false
end

-- How many rows of bars (plan.screen.rows: 1 to 3, every row unpicked), and each side bar's place
-- (plan.screen.sides: true out, false tucked away in its drawer, "off" none). A layout of keys stands on every bar.
local ROWS = { "One", "Two", "Three" }
local LOCKED = 0.4   -- a choice set for your keys: dimmed
local function Rows(pick)
	return Keyed() and #ROWS or pick.rows or #ROWS
end
local function SideOff(pick, side)
	return not Keyed() and pick.sides ~= nil and pick.sides[side] == "off"
end

-- The bars the picks give, as the layout takes them (Layout.StepOf): the rows and the side bars picked; `sides`
-- every side bar there whatever was picked (to know which sides the layout has). nil while bars grow.
-- (One table a combination: the previews know a drawing by it, Preview.lua's painter.)
local barsMade = {}
local function Bars(pick, sides)
	if Grow(pick) then return nil end
	local rows = Rows(pick)
	local right, left = sides or not SideOff(pick, "right"), sides or not SideOff(pick, "left")
	local key = rows .. (right and "R" or "") .. (left and "L" or "")
	barsMade[key] = barsMade[key] or { bar2 = rows >= 2, bar3 = rows >= 3, right = right, left = left }
	return barsMade[key]
end

-- Your bars as they stand, once your layout is in use: how many rows, and a side bar switched off as "off".
local function BarsNow(sides)
	local on = { GetActionBarToggles() }
	local rows = on[1] and (on[2] and 3 or 2) or 1
	if not on[3] then sides.right = "off" end
	if not on[4] then sides.left = "off" end
	return rows
end

-- Yours: your own layout's bars, as the game switches them (its options' Action Bars: bars 2 and 3 over the main
-- bar, 4 and 5 at the right). Set here live; put back if setup closes without Finish.
local function OwnNow()
	local on = { GetActionBarToggles() }
	return { bar2 = on[1] and true or false, bar3 = on[2] and true or false, right = on[3] and true or false,
		left = on[4] and true or false }
end
local function OwnRows(own) return own.bar3 and 3 or own.bar2 and 2 or 1 end
-- Your bars switched as `own` has them, the game's other switches kept. -> whether any changed.
local function OwnBars(own)
	if not own or InCombatLockdown() then return false end
	-- (Your keys stand on every bar: while they are wanted none is switched off here, whatever was noted before.)
	if Keyed() then own = { bar2 = true, bar3 = true, right = true, left = true } end
	local on = { GetActionBarToggles() }
	local want = { own.bar2, own.bar3, own.right, own.left }
	local differ = false
	for i = 1, 4 do
		if (on[i] and true or false) ~= (want[i] and true or false) then differ = true end
	end
	if not differ then return false end
	SetActionBarToggles(want[1] or false, want[2] or false, want[3] or false, want[4] or false, on[5] or false, on[6] or false,
		on[7] or false)
	-- (The game shows them once its switches come back from the server: what stands round them laid again then.)
	C_Timer.After(0.3, function()
		if InCombatLockdown() then return end
		MultiActionBar_Update()
		ns.T:Apply()
	end)
	return true
end

-- Do the game's bar switches stand as the picks have them?
local function BarsStand(pick)
	local want = Bars(pick)
	if not want then return true end
	local on = { GetActionBarToggles() }
	return (on[1] and true or false) == want.bar2 and (on[2] and true or false) == want.bar3
		and (on[3] and true or false) == want.right and (on[4] and true or false) == want.left
end

function O.Lines(plan)
	local L = ns.Layout
	local pick = plan.screen
	if not pick.on then
		-- Yours: what it has, as set up here.
		local own = pick.own or OwnNow()
		if Keyed() then own = { bar2 = true, bar3 = true, right = true, left = true } end   -- (your keys: every bar)
		local rows = OwnRows(own)
		local parts = { rows == 1 and "One row of bars." or rows == 2 and "Two rows of bars." or "Three rows of bars." }
		if own.left and own.right then
			parts[#parts + 1] = "Both side bars."
		elseif own.left or own.right then
			parts[#parts + 1] = "One side bar."
		else
			parts[#parts + 1] = "No side bars."
		end
		if pick.gryphons == false then parts[#parts + 1] = "No gryphons." end
		if pick.bags == "screen" then parts[#parts + 1] = "Bag buttons sit with the menu." end
		return { { text = "Your own layout", sub = table.concat(parts, " ") } }
	end
	local name = ns.Preview.NAMES[pick.size]
	local style = pick.style or L.Style()
	local sub
	if L.IsActive() then
		sub = L.Size() == pick.size and L.Style() == style and "Your layout is redone so everything fits."
			or "Your layout is redone at this size. Chat text changes size too."
	elseif ns.char.furnished or Grow(pick) then
		sub = "It's saved as a new Edit Mode layout. You keep yours."
	else
		sub = "It's saved as a new Edit Mode layout. It turns on " .. MADE_OF .. "."
	end
	if Grow(pick) then sub = sub .. " Bars grow as you level." end
	if Keyed() then sub = sub .. " Your keys add any bar it's missing." end
	local rows = Rows(pick)
	if rows < #ROWS then sub = sub .. (rows == 1 and " One row of bars." or " Two rows of bars.") end
	local off = {}
	for _, side in ipairs({ "left", "right" }) do
		if SideOff(pick, side) then off[#off + 1] = side end
	end
	if #off == 2 then sub = sub .. " No side bars."
	elseif #off == 1 then sub = sub .. " No " .. off[1] .. " side bar." end
	if pick.drawer then sub = sub .. " The menu goes in a drawer." end
	if pick.gryphons == false then sub = sub .. " No gryphons." end
	if pick.bags == "screen" then sub = sub .. " Bag buttons sit with the menu." end
	local away = {}
	for _, side in ipairs({ "left", "right" }) do
		if pick.sides and pick.sides[side] == false and not SideOff(pick, side) then away[#away + 1] = side end
	end
	if #away == 2 then sub = sub .. " Both side bars are tucked away."
	elseif #away == 1 then sub = sub .. " The " .. away[1] .. " side bar is tucked away." end
	local named = ns.Preview.STYLE_NAMED[style]:gsub("^%l", string.upper)
	return { { text = named .. " is set up at " .. name, sub = sub } }
end

-- The band's two lines: what happens to your screen, and what that means. The third answer: the band's edge in
-- gold (the screen is the player's own, or a reason it can't be set up).
function O.BandWords(pick)
	local L, P = ns.Layout, ns.Preview
	if not pick.on then
		if pick.custom == "own" then
			return "Your own layout" .. (pick.named and (", " .. pick.named) or ""),
				"Change your bars below, or pick one of our layouts.", false
		elseif pick.custom then
			return "Your own layout, with your changes", "Change your bars below, or pick one of our layouts.", false
		end
		return "Your own layout", "Change your bars below, or pick one of our layouts.", false
	end
	local title = P.STYLES[pick.style or L.Style()] .. ", " .. P.NAMES[pick.size]:lower()
	local ok, why = L.CanSetUp()
	if not ok then return title, L.Words(why), true end
	if pick.custom == "own" then return title, "This replaces your layout. Yours stays in Edit Mode's list.", true end
	if pick.custom then return title, "You'll lose the changes you made to your layout. Keep mine to hold on to them.", true end
	if L.IsActive() then return title, "Your bars, chat and meter move to fit what you pick.", false end
	return title, "It's added as a new Edit Mode layout. You keep your own.", false
end

-- The page's measures. BAND: the band's height; RING, GLYPH: the dial at its left and the glyph in it; EDGE: its
-- edge's width; CHOICE: "Set it up | Keep mine"; SEG: a choice's height; CAPTION: a section's caption; UNDER: from a
-- caption to its choices; WORDS: from the choices to their words; SECTION: between two sections down a column;
-- COLUMNS: between the columns; LABEL: a choice's small name (Left, Right, Menu, Bags) to the choice; PAIR: between
-- two choices on a line; SIZE, BARS, SIDE, MENU, BAGS: the choices' widths; ONE_LINE: the column width the menu's
-- two choices stand on one line from.
-- (ROWS: the rows' choice of three; SIDES3: a side bar's, Off, Toggle or On.)
local M = { ROWS = 168, SIDES3 = 160, GRYPHONS = 96, GAP = 8, BAND = 54, RING = 38, GLYPH = 20, EDGE = 3, CHOICE = 196, SEG = 24, CAPTION = 14, UNDER = 9,
	WORDS = 6, SECTION = 16, COLUMNS = 28, LABEL = 6, PAIR = 18, SIZE = 252, BARS = 236, SIDE = 112, MENU = 148,
	BAGS = 196, ONE_LINE = 420, CARDS_TOP = 12, OPTIONS_TOP = 18 }

local BAGS = { { key = "window", text = "In my bags" }, { key = "screen", text = "With the menu" } }

-- ShyBags, while it has the bag buttons as one choice; nil without it: the default bar stays.
local function Keeper()
	local bags = Shy.addons.Bags
	return bags and bags.BagButtons and bags.SetBagButtons and bags or nil
end

-- What the menu's drawer and the bag buttons come to, in a sentence each.
local function MenuWords(drawer)
	return drawer and "The menu tucks under the guide until you point at it." or "The menu stays out under the minimap."
end
local function BagWords(keeper, where, drawer)
	if where == "screen" then
		return (drawer and "The bag bar tucks into the drawer with the menu." or "The bag bar sits under the menu.")
			.. " Click a bag to open them all."
	end
	local key = keeper.BagsKey and keeper:BagsKey()
	return "Each bag gets a slot beside your items. " .. (key and (key .. " opens your bags.") or "No key opens your bags yet.")
end

-- The side bars: each out beside the bars or tucked away in its drawer (Drawers.lua's racks), the picks in
-- plan.screen.sides = { left =, right = } (true: out).
local SIDES = { { key = "left", text = "Left" }, { key = "right", text = "Right" } }
-- (Off, then tucked away in its drawer, then out: from least to most.)
-- (OUT.At(key): where that choice stands in it.)
local OUT = { { key = "off", text = "Off" }, { key = false, text = "Toggle" }, { key = true, text = "On" } }
function OUT.At(key)
	for i, out in ipairs(OUT) do
		if out.key == key then return i end
	end
end
O.SIDE_CHOICES = OUT   -- (for a test: which of a side bar's choices stands where)

-- Which side bars the picks give: none in the stack, the left one only once bar 5 is on.
local function SidesThere(pick)
	local g = ns.Layout.Plan(pick.size, true, pick.style, Bars(pick, true) or (pick.grow and true or "all"))
	local rects = g.rack and g.rack.kind ~= "row" and g.rack.rects or {}
	return { left = rects[-1] ~= nil, right = rects[1] ~= nil }
end

local function SideWords(out, there)
	if not (there.left or there.right) then return "No side bars in this layout." end
	if (there.left and not out.left) or (there.right and not out.right) then
		return "Tucked away, it slides out when you point at its handle."
	end
	return (there.left and there.right) and "Both side bars stay out." or "The side bar stays out."
end

-- A choice of a few (UI.Segmented) whose choices show on the page while pointed at: look(i) as one is, look(nil)
-- as the mouse leaves.
local function Choice(parent, labels, width, get, set, look)
	local seg = UI.Segmented(parent, labels, get, set, { width = width, height = M.SEG })
	for i, b in ipairs(seg.buttons) do
		b:HookScript("OnEnter", function() look(i) end)
		b:HookScript("OnLeave", function() look(nil) end)
	end
	return seg
end

-- The band over the cards: a dial with the screen's glyph, what happens to your screen and what that means, and
-- the choice at its right. Its edge and dial wear the accent, or gold while the screen is the player's own.
local function Band(f, width, plan)
	local band = CreateFrame("Frame", nil, f)
	band:SetSize(width, M.BAND)
	UI.Skin(band, C.row, C.border)
	band.edge = band:CreateTexture(nil, "ARTWORK")
	band.edge:SetPoint("TOPLEFT", 1, -1)
	band.edge:SetPoint("BOTTOMLEFT", 1, 1)
	band.edge:SetWidth(M.EDGE)
	local ring = band:CreateTexture(nil, "ARTWORK")
	ring:SetTexture(Shy.MEDIA .. "DialMid")
	ring:SetSize(M.RING, M.RING)
	ring:SetPoint("CENTER", band, "LEFT", M.EDGE + 10 + M.RING / 2, 0)
	UI.Tint(ring, Shy.Theme.skin.metal)
	band.glyph = band:CreateTexture(nil, "ARTWORK", nil, 1)
	band.glyph:SetSize(M.GLYPH, M.GLYPH)
	band.glyph:SetPoint("CENTER", ring, "CENTER")
	UI.GlyphArt(band.glyph, "window")
	UI.Concentric(ring, band.glyph)
	-- (No choice of setting it up or not: Yours is set up here too. Its card or a layout's says which.)
	band.title = UI.Text(band, "", 14, true, C.head)
	band.title:SetPoint("TOPLEFT", M.EDGE + 10 + M.RING + 12, -10)
	band.title:SetPoint("RIGHT", band, "RIGHT", -12, 0)
	band.title:SetWordWrap(false)
	band.title:SetJustifyH("LEFT")
	band.line = UI.Text(band, "", 11, false, C.dim)
	band.line:SetPoint("TOPLEFT", band.title, "BOTTOMLEFT", 0, -4)
	band.line:SetPoint("RIGHT", band, "RIGHT", -12, 0)
	band.line:SetWordWrap(false)
	band.line:SetJustifyH("LEFT")
	function band:Tell(pick)
		local title, line, gold = O.BandWords(pick)
		self.title:SetText(title)
		self.line:SetText(line)
		UI.Ink(self.line, gold and C.alert or C.dim)
		local edge = gold and C.alert or (pick.on and Shy.Theme.Accent or C.border)
		Shy.Theme.Paint(self.edge, edge, 1)
		UI.Tint(self.glyph, gold and C.alert or Shy.Theme.Accent)
	end
	return band
end

-- A section: its caption with a rule after it (a small drawing at its end, when it has one), its choices under it,
-- then its words, wrapping in the column's width.
local function Section(f, x, y, width, title, drawing)
	local s = CreateFrame("Frame", nil, f)
	s:SetPoint("TOPLEFT", x, y)
	s:SetWidth(width)
	s.caption = Shy.Hub.Caption(s, width, title)
	s.caption:SetPoint("TOPLEFT")
	if drawing then
		drawing:SetParent(s)
		drawing:ClearAllPoints()
		drawing:SetPoint("RIGHT", s.caption, "RIGHT", 0, 0)
		s.caption.rule:SetPoint("RIGHT", drawing, "LEFT", -8, 0)
	end
	s.words = UI.Text(s, "", 11, false, C.dim)
	s.words:SetWidth(width)
	s.words:SetWordWrap(true)
	s.words:SetJustifyH("LEFT")
	-- Its words under the last line of its choices, `lines` of them; its height to the words' foot.
	function s:Under(lines)
		local top = M.CAPTION + M.UNDER + lines * M.SEG + (lines - 1) * M.WORDS
		self.words:ClearAllPoints()
		self.words:SetPoint("TOPLEFT", 0, -(top + M.WORDS))
		self.top = top
	end
	function s:Tall()
		return self.top + M.WORDS + max(14, self.words:GetStringHeight() or 14)
	end
	-- A choice on line `line` (from 1), `at` across, a small name before it when given.
	function s:Put(seg, line, at, label)
		local y = -(M.CAPTION + M.UNDER + (line - 1) * (M.SEG + M.WORDS))
		if label then
			label:ClearAllPoints()
			label:SetPoint("LEFT", s, "TOPLEFT", at, y - M.SEG / 2)
			at = at + label:GetStringWidth() + M.LABEL
		end
		seg:ClearAllPoints()
		seg:SetPoint("TOPLEFT", at, y)
		return at + seg:GetWidth()
	end
	return s
end

local function Label(parent, text)
	return UI.Text(parent, text, 11, false, C.text)
end

-- Your layout as a card among the console's, in their make: a well where their pictures stand, the screen's glyph in a
-- ring at its left and what it is beside that, "Yours" on the name's line under it. Lit while it is kept; a click keeps
-- it again. custom: yours changed by hand since (said on it).
local YOURS = { inset = 10, gap = 8,
	name = "Yours", glyph = "window",
	say = function(custom) return custom and "With your changes" or "As it is now" end }
-- The game's own layouts, one card of the same make (words: its own name, glyph and line) that opens a menu of them:
-- the layout you had before setup, and the game's Modern and Classic, each in your theme. (Edit Mode takes another
-- layout only with a reload: each asks for one.)
local GAME = { name = "The game's", glyph = "home", say = function() return "Before, Modern or Classic" end,
	presets = {
		{ preset = Enum.EditModePresetLayouts.Modern, text = LAYOUT_STYLE_MODERN },
		{ preset = Enum.EditModePresetLayouts.Classic, text = LAYOUT_STYLE_CLASSIC },
	} }
function O.Yours(parent, width, height, onClick, words)
	words = words or YOURS
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height)
	UI.Skin(b)
	b.glow = b:CreateTexture(nil, "BORDER", nil, -1)
	b.glow:SetTexture(Shy.Skin.GLOW)
	b.glow:SetTextureSliceMargins(Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE)
	b.glow:SetPoint("TOPLEFT", -3, 3)
	b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	UI.Tint(b.glow, C.hot, 0.6)
	b.glow:Hide()
	local well = ns.Preview.CardWell(b, width)
	local ring = well:CreateTexture(nil, "ARTWORK")
	ring:SetTexture(Shy.MEDIA .. "DialMid")
	ring:SetSize(M.RING, M.RING)
	ring:SetPoint("LEFT", YOURS.inset, 0)
	UI.Tint(ring, Shy.Theme.skin.metal)
	local glyph = well:CreateTexture(nil, "ARTWORK", nil, 1)
	glyph:SetSize(M.GLYPH, M.GLYPH)
	glyph:SetPoint("CENTER", ring, "CENTER")
	UI.GlyphArt(glyph, words.glyph)
	UI.Concentric(ring, glyph)
	b.name = UI.Text(b, words.name, 14, true)
	ns.Preview.CardName(b.name, well)
	b.say = UI.Text(well, "", 11, false, C.dim)
	b.say:SetPoint("LEFT", ring, "RIGHT", YOURS.gap, 0)
	b.say:SetPoint("RIGHT", well, "RIGHT", -YOURS.gap, 0)
	b.say:SetJustifyH("LEFT")
	b.say:SetWordWrap(true)
	function b:Paint(lit, custom)
		self.lit = lit and true or false
		self.say:SetText(words.say(custom))
		UI.SetBorder(self, (lit or self.hover) and C.hot or C.border)
		UI.SetFill(self, lit and C.row or C.bg)
		UI.Ink(self.name, lit and C.head or C.text)
		UI.Tint(glyph, lit and Shy.Theme.Accent or C.dim)
		self.glow:SetShown(self.lit)
	end
	b:SetScript("OnClick", function()
		if InCombatLockdown() then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick()
	end)
	b:SetScript("OnEnter", function(self)
		self.hover = true
		UI.SetBorder(self, C.hot)
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		UI.SetBorder(self, self.lit and C.hot or C.border)
	end)
	b:Paint(true)
	return b
end

function O.Build(parent, width, plan)
	local L, P = ns.Layout, ns.Preview
	local f = CreateFrame("Frame", nil, parent)
	local looking, lookingStyle   -- the size and the layout under the mouse
	local lookingBags, lookingSide             -- where the bag buttons are, and a side bar's choice, under the mouse
	local lookingDrawer                        -- the menu's choice under the mouse
	local cards = {}
	-- Every housing drawn wears the look the theme step picked, so the screen is shown as setup leaves it.
	local function Look() return plan.theme and plan.theme.look end
	-- A pick: the screen is set up with it (picked over a screen kept as it is, it starts fresh).
	local function Pick(field, value)
		-- (A layout of ours picked over yours: its gryphons off, until you turn them on again here, which stands.)
		if field == "gryphons" then
			plan.screen.gryphonsSet = true
		elseif not plan.screen.gryphonsSet and (field == "style" or not plan.screen.on) then
			plan.screen.gryphons = false
		end
		plan.screen.on, plan.screen[field] = true, value
		if field == "style" then plan.screen.chosen = true end   -- (the player's own: a build picked later leaves it)
		O.Wear(plan)
		f:Refresh()
	end
	-- (The console's own choices, its size and the menu's drawer, light only with a layout of ours picked.)
	local function Lit(i) return plan.screen.on and i end
	-- Yours: your own layout's choices (its bars, the gryphons, the bag buttons) set here live, the console left out.
	plan.screen.own = plan.screen.own or OwnNow()
	local function Own() return not plan.screen.on end
	local function OwnWear()
		O.Wear(plan)
		f:Refresh()
	end

	local band = Band(f, width, plan)
	band:SetPoint("TOPLEFT")

	-- The cards, one a layout: the classic ones in a row, those by role in a row under them. Yours stands first: your
	-- screen as it is, picked until you try another, and the way back to it.
	-- (One size for every card, the widest row's: a shorter row stands in the middle, so the two read as one grid.)
	local y = -(M.BAND + M.CARDS_TOP)
	local yours
	local most = 0
	-- (Yours first in the classic row; the game's own last in the row by role: one grid, every row as long.)
	local game
	local function Back() return ns.char ~= nil and ns.char.previous ~= nil and (L.IsActive() or L.Started()) end
	-- A game layout picked here is yours from now on. A console you tried is let go first, and the page stops
	-- picking one. Else closing would put the tried one back, and Finish would set the console up again.
	local function Leave(go)
		if InCombatLockdown() then return end
		if L.Previewing() then L.Unpreview() end
		plan.screen.on, plan.screen.chosen = false, nil
		go()
		f:Refresh()
	end
	local function Games()
		local items = { { heading = "The game's own layouts" },
			{ text = "Before " .. Shy.Brand.FAMILY, sub = "Your layout from before setup", disabled = not Back(),
				click = function() if Back() then Leave(L.GoBack) end end } }
		for _, def in ipairs(GAME.presets) do
			local on = L.OnPreset(def.preset)
			items[#items + 1] = { text = def.text, sub = "In your theme", on = on, disabled = on,
				click = function()
					if not L.OnPreset(def.preset) then Leave(function() L.UsePreset(def.preset) end) end
				end }
		end
		return items
	end
	for r, row in ipairs(P.STYLE_ROWS) do most = max(most, #row[2] + 1) end
	local cardW = (width - (most - 1) * M.GAP) / most
	for r, row in ipairs(P.STYLE_ROWS) do
		local first = r == 1 and 1 or 0
		local count = #row[2] + 1
		local inset = (width - count * cardW - (count - 1) * M.GAP) / 2
		if first == 1 then
			yours = O.Yours(f, cardW, P.CardHeight(cardW), function()
				plan.screen.on = false
				O.Wear(plan)
				f:Refresh()
			end)
			yours:SetPoint("TOPLEFT", inset, y)
		else
			game = O.Yours(f, cardW, P.CardHeight(cardW), function() UI.Menu(game, Games, { side = "bottom" }) end, GAME)
			game:SetPoint("TOPLEFT", inset + #row[2] * (cardW + M.GAP), y)
		end
		for i, key in ipairs(row[2]) do
			local card = P.Card(f, cardW, key, function(picked) Pick("style", picked) end, function(over)
				lookingStyle = over
				f:Refresh()
			end, Look)
			card:SetPoint("TOPLEFT", inset + (i - 1 + first) * (cardW + M.GAP), y)
			cards[key] = card
		end
		y = y - P.CardHeight(cardW) - M.GAP
	end
	f.yours, f.game = yours, game
	local painter = P.Painter(f)

	-- Two columns under the cards, a hairline between them.
	local top = y - M.OPTIONS_TOP + M.GAP
	local column = (width - M.COLUMNS) / 2
	local right = column + M.COLUMNS
	local hairline = f:CreateTexture(nil, "ARTWORK")
	Shy.Theme.Paint(hairline, C.border, 0.5)
	hairline:SetWidth(1)
	hairline:SetPoint("TOPLEFT", column + M.COLUMNS / 2, top)

	-- The size.
	local sizeKeys = ns.Console.SIZE_ORDER
	local sizeLabels = {}
	for i, key in ipairs(sizeKeys) do sizeLabels[i] = P.NAMES[key] end
	local size = Section(f, 0, top, column, "Size")
	local sizes = Choice(size, sizeLabels, min(M.SIZE, column), function()
		for i, key in ipairs(sizeKeys) do
			if key == plan.screen.size then return Lit(i) end
		end
		return false
	end, function(i) Pick("size", sizeKeys[i]) end, function(i)
		looking = i and sizeKeys[i] or nil
		f:Refresh()
	end)
	size:Put(sizes, 1, 0)
	size:Under(1)

	-- (Every bar is there from the start: bars that grew with the character left a one-row console, its chat and
	-- its meter too small to read, and are no longer offered.)
	-- The side bars: for each side, out or tucked away; only the sides the layout picked has.
	-- The bars: how many rows, and each side bar out, tucked away or off. A layout of keys stands on every bar: those
	-- choices stand at every bar then (Keyed), and say why.
	local sideDrawing = P.SidesDrawing(f)
	local sideSection = Section(f, right, top, column, "Bars", sideDrawing)
	local rowsName = Label(sideSection, "Rows")
	local rows = Choice(sideSection, ROWS, M.ROWS, function()
		if Own() then return OwnRows(plan.screen.own) end
		return Lit(Rows(plan.screen))
	end, function(i)
		if Keyed() then return f:Refresh() end
		if Own() then
			plan.screen.own.bar2, plan.screen.own.bar3 = i >= 2, i >= 3
			return OwnWear()
		end
		Pick("rows", i)
	end, function() end)
	local sides, sideNames = {}, {}
	for _, side in ipairs(SIDES) do
		sideNames[side.key] = Label(sideSection, side.text)
		sides[side.key] = Choice(sideSection, { OUT[1].text, OUT[2].text, OUT[3].text }, M.SIDES3, function()
			if Own() then return OUT.At(plan.screen.own[side.key] and true or "off") end
			local out = plan.screen.sides
			local now = out and out[side.key]
			if SideOff(plan.screen, side.key) then return Lit(OUT.At("off")) end
			if now == false then return Lit(OUT.At(false)) end
			return Lit(OUT.At(true))
		end, function(i)
			if OUT[i].key == "off" and Keyed() then return f:Refresh() end
			-- (Yours: out or off, as the game's switch has it. Tucked is the console's drawer.)
			if Own() then
				if OUT[i].key == false then return f:Refresh() end
				plan.screen.own[side.key] = OUT[i].key ~= "off"
				return OwnWear()
			end
			-- (No pick yet: the side bars as the layout in use has them, out. A fresh setup's plan starts them off.)
			plan.screen.sides = plan.screen.sides or { left = true, right = true }
			plan.screen.sides[side.key] = OUT[i].key
			Pick("sides", plan.screen.sides)
		end, function(i)
			lookingSide = i and OUT[i].key ~= "off" and { side = side.key, out = OUT[i].key } or nil
			f:Refresh()
		end)
		-- (A choice locked for now says why under the mouse: Off while your keys need the bar, Toggle on your own layout.)
		local off, tuck = sides[side.key].buttons[OUT.At("off")], sides[side.key].buttons[OUT.At(false)]
		off:HookScript("OnEnter", function(b)
			if Keyed() then UI.Tip(b, "Off", "Your keys use this bar, so it stays on.") end
		end)
		tuck:HookScript("OnEnter", function(b)
			if Own() then UI.Tip(b, "Toggle", "Only our layouts have a drawer to tuck it into.") end
		end)
	end
	-- The gryphons at the main bar's ends: off with a layout of ours, on again here.
	local gryphonsName = Label(sideSection, "Gryphons")
	local gryphons = Choice(sideSection, { "On", "Off" }, M.GRYPHONS, function()
		return plan.screen.gryphons ~= false and 1 or 2
	end, function(i)
		if Own() then
			plan.screen.gryphons, plan.screen.gryphonsSet = i == 1, true
			return OwnWear()
		end
		Pick("gryphons", i == 1)
	end, function() end)
	sideSection:Under(1)

	-- The menu: out under the minimap or in a drawer; with ShyBags, the bag buttons with the menu or in the bags.
	local keeper = Keeper()
	local hasBags = keeper ~= nil and plan.screen.bags ~= nil
	local bagDrawing = hasBags and P.BagsDrawing(f) or nil
	local menuSection = Section(f, right, 0, column, hasBags and "Menu and bags" or "Menu", bagDrawing)
	local menuName = Label(menuSection, "Menu")
	local menu = Choice(menuSection, { "Out", "In a drawer" }, M.MENU, function()
		return Lit(plan.screen.drawer and 2 or 1)
	end, function(i) Pick("drawer", i == 2) end, function(i)
		lookingDrawer = i and (i == 2) or nil
		f:Refresh()
	end)
	local bagName, bagChoice
	if hasBags then
		bagName = Label(menuSection, "Bags")
		bagChoice = Choice(menuSection, { BAGS[1].text, BAGS[2].text }, M.BAGS, function()
			return plan.screen.bags == "screen" and 2 or 1
		end, function(i)
			if Own() then
				plan.screen.bags = BAGS[i].key
				return OwnWear()
			end
			Pick("bags", BAGS[i].key)
		end, function(i)
			lookingBags = i and BAGS[i].key or nil
			f:Refresh()
		end)
	end
	local after = menuSection:Put(menu, 1, 0, menuName)
	local lines = 1
	if bagChoice then
		if column >= M.ONE_LINE then
			menuSection:Put(bagChoice, 1, after + M.PAIR, bagName)
		else
			lines = 2
			menuSection:Put(bagChoice, 2, 0, bagName)
		end
	end
	menuSection:Under(lines)

	f.cards, f.band, f.sizes, f.sides, f.menu, f.bags, f.rows, f.gryphons = cards, band, sizes, sides, menu, bagChoice, rows, gryphons
	f.words, f.sideWords, f.menuWords = size.words, sideSection.words, menuSection.words
	f.sideDrawing, f.bagDrawing = sideDrawing, bagDrawing
	f.sections = { size, sideSection, menuSection }

	-- The console's extras, across the page under the columns: the frame behind your bars, the swing timer (setup's
	-- pieces of ShyDock's, Pieces.lua). Picked here, with the layout they go with.
	local extras, extrasCaption
	local own = Shy.Pieces and Shy.Pieces.Of("Dock") or {}
	if #own > 0 then
		extrasCaption = Shy.Hub.Caption(f, width, "Extras")
		-- (All on one line: the page fits the window with nothing to scroll.)
		extras = Shy.Pieces.Panel(f, width, plan, own, nil, #own)
		extras.changed = function() f:Refresh() end
	end
	f.extras = extras

	-- The sections down each column, each under the one before as tall as its words make it; the page as tall as
	-- the taller column, and the extras under them.
	local function Stack()
		menuSection:ClearAllPoints()
		menuSection:SetPoint("TOPLEFT", right, top - sideSection:Tall() - M.SECTION)
		local leftTall = size:Tall()
		local rightTall = sideSection:Tall() + M.SECTION + menuSection:Tall()
		hairline:SetHeight(max(leftTall, rightTall))
		for _, s in ipairs(f.sections) do s:SetHeight(s:Tall()) end
		local foot = -top + max(leftTall, rightTall) + 4
		if extras then
			extrasCaption:ClearAllPoints()
			extrasCaption:SetPoint("TOPLEFT", 0, -(foot + M.SECTION))
			extras:ClearAllPoints()
			extras:SetPoint("TOPLEFT", 0, -(foot + M.SECTION + M.CAPTION + M.UNDER))
			foot = foot + M.SECTION + M.CAPTION + M.UNDER + extras:GetHeight() + 4
		end
		f:SetSize(width, foot)
	end

	function f:Refresh()
		local pick = plan.screen
		local active, inUse, sizeNow = L.IsActive(), L.Style(), L.Size()
		local shown = looking or pick.size
		local style = lookingStyle or pick.style or inUse
		local grow = Grow(pick)
		band:Tell(pick)
		-- Drawn with the bars the choice gives: the rows and side bars picked, the step the abilities call for, or
		-- every bar.
		local barsDrawn = Bars(pick) or (grow and true or "all")
		-- (Each card laid again only where it would show something else, one a frame: a layout pointed at changes
		-- none of them, a size pointed at all.)
		local from = P.From(Look())
		painter:Forget()
		for _, row in ipairs(P.STYLE_ROWS) do
			for _, key in ipairs(row[2]) do painter:Ask(cards[key].stage, shown, key, barsDrawn, from) end
		end
		-- The layout in use, changed by the player since it was set up, is badged as theirs.
		local used = pick.custom == "changed" and "custom" or true
		for key, card in pairs(cards) do
			card:Paint(pick.on and pick.style == key, active and inUse == key and used, not pick.on)
		end
		if yours then yours:Paint(not pick.on, pick.custom) end
		if game then game:Paint(L.OnPreset(Enum.EditModePresetLayouts.Modern) or L.OnPreset(Enum.EditModePresetLayouts.Classic)) end
		-- Yours: the console's own choices (its size, the menu's drawer) quiet and closed to the mouse, never a way into
		-- the console by themselves; the rest are your layout's.
		local mine = not pick.on
		for _, choice in ipairs({ sizes, menu }) do
			choice:SetAlpha(mine and LOCKED or 1)
			for _, b in ipairs(choice.buttons) do b:EnableMouse(not mine) end
		end
		sizes:Refresh()
		menu:Refresh()
		if bagChoice then bagChoice:Refresh() end
		if extras then extras:Refresh() end

		-- The size: what the one picked or pointed at is.
		size.words:SetText(mine and "Only our layouts have sizes."
			or (P.WORDS[shown] .. (active and sizeNow == shown and " In use." or "")))

		-- The side bars: the ones the layout has, as picked or pointed at. A layout that shows its bars as you point
		-- at them (the minimal one) has them show with the others: no choice there.
		local out = pick.sides or { left = true, right = true }
		local shownOut = { left = out.left ~= false, right = out.right ~= false }
		if lookingSide then shownOut[lookingSide.side] = lookingSide.out end
		local there = SidesThere({ size = shown, style = style, grow = grow, rows = pick.rows })
		local role = ns.Console.ROLE[style]
		local revealed = role ~= nil and role.reveal == true
		-- The rows on the first line; each side bar the layout has on a line of its own, with its three choices.
		local afterRows = sideSection:Put(rows, 1, 0, rowsName)
		rows:Refresh()
		-- (Your keys stand on every bar: the rows and each side's Off are set for them, dimmed and closed to the mouse;
		-- On or Toggle stays yours. A dimmed Off still hears the mouse, to say why; a click on it does nothing.)
		local keyed = Keyed()
		rows:SetAlpha(keyed and LOCKED or 1)
		for _, b in ipairs(rows.buttons) do b:EnableMouse(not keyed) end
		for _, side in ipairs(SIDES) do
			sides[side.key].buttons[OUT.At("off")]:SetAlpha(keyed and LOCKED or 1)
			-- (Yours: no drawer to tuck a side bar into, that is the console's. Dimmed, saying why.)
			sides[side.key].buttons[OUT.At(false)]:SetAlpha(mine and LOCKED or 1)
		end
		-- (The side bars on one line where the column has the room for both, else a line each.)
		local shownSides, wide = {}, 0
		for _, side in ipairs(SIDES) do
			local here = mine or (there[side.key] and not revealed)   -- (yours: the game's two, always)
			sides[side.key]:SetShown(here)
			sideNames[side.key]:SetShown(here)
			if here then
				shownSides[#shownSides + 1] = side
				wide = wide + (#shownSides > 1 and M.PAIR or 0) + sideNames[side.key]:GetStringWidth() + M.LABEL + M.SIDES3
			end
		end
		local together = wide <= column
		local line, at = 1, 0
		for i, side in ipairs(shownSides) do
			if together then
				if i == 1 then line = 2 end
				at = sideSection:Put(sides[side.key], line, at, sideNames[side.key]) + M.PAIR
			else
				line = line + 1
				sideSection:Put(sides[side.key], line, 0, sideNames[side.key])
			end
			sides[side.key]:Refresh()
		end
		-- (The gryphons beside the rows where the column has the room, else a line of their own.)
		local from = afterRows + M.PAIR
		if from + gryphonsName:GetStringWidth() + M.LABEL + M.GRYPHONS <= column then
			sideSection:Put(gryphons, 1, from, gryphonsName)
		else
			line = line + 1
			sideSection:Put(gryphons, line, 0, gryphonsName)
		end
		gryphons:Refresh()
		sideSection:Under(line)
		-- (A side bar turned off has nothing to draw: shown as not there.)
		local drawn = { left = there.left and not SideOff(pick, "left"), right = there.right and not SideOff(pick, "right") }
		if mine then shownOut, drawn = { left = true, right = true }, { left = pick.own.left, right = pick.own.right } end
		sideDrawing:Paint(shownOut, drawn)
		sideDrawing:SetShown(drawn.left or drawn.right)
		local words
		if mine then
			words = Keyed() and "Your keys need every bar, so these stay on." or ""
		elseif Keyed() then
			words = "Your keys need every bar: three rows, and both side bars for the number row. Only the bars your "
				.. "layout is missing are added. Everything else stays as you picked it."
		elseif revealed then
			words = "Side bars show with your other bars while you point at them."
		elseif not (drawn.left or drawn.right) then
			words = (there.left or there.right) and "No side bars." or "No side bars in this layout."
		else
			words = SideWords(shownOut, drawn)
		end
		sideSection.words:SetText(words)

		-- The menu, and the bag buttons.
		local drawer = pick.drawer
		if lookingDrawer ~= nil then drawer = lookingDrawer end
		local where = lookingBags or pick.bags
		if bagDrawing then bagDrawing:Paint(where) end
		if mine then
			menuSection.words:SetText((bagChoice and (BagWords(keeper, where, false) .. " ") or "") .. "Only our layouts have the menu drawer.")
		else
			menuSection.words:SetText(MenuWords(drawer) .. (bagChoice and (" " .. BagWords(keeper, where, drawer)) or ""))
		end
		Stack()
	end
	return f
end

-- A setup gives every bar. (Bars that grew with the character were a choice once: one that still has them
-- gets every bar the next time it is set up.)
local function Grows()
	return false
end

-- The menu's drawer, the bag buttons and the side bars are settings (Options.lua, ShyBags'): set through the
-- list, as a click there would.
local Change = Shy.Settings.Change

local function SetMenu(drawer, bags)
	Change("Dock", "menuDrawer", drawer and true or false)
	if bags then Change("Bags", "bagButtons", bags) end
end

-- (Pinned only while the console's layout is in use: a pin is kept per layout.)
local function SetSides(sides)
	if not sides then return end
	for _, key in ipairs({ "left", "right" }) do
		-- (A side bar turned off has no drawer to pin: its bar is off, Bars. Your keys bring it back on all the same:
		-- out in view then, never in a drawer you didn't ask for.)
		local pin = sides[key]
		if pin == "off" and Keyed() then pin = true end
		if pin ~= nil and pin ~= "off" then Change("Dock", "side." .. key, pin) end
	end
end

-- The drawer and the bag buttons are profile settings: written now when the character stays on its
-- profile, else kept by the setup until the profile it switches to has loaded after the reload.
local function Keep(answers)
	SetMenu(answers.drawer, answers.bags)
	if answers.gryphons ~= nil then ns.SetGryphons(answers.gryphons) end
end

-- Live: the layout written and applied now (Layout.SetUp's live way), the drawer and the bag buttons set.
-- Off, what stood when the window opened (worn) goes back. Nothing is written for picks that stand already.
local worn

local function Standing(pick)
	local L, keeper = ns.Layout, Keeper()
	return L.IsActive() and not L.IsStale() and L.Size() == pick.size and L.Style() == (pick.style or L.Style())
		and Grows() == Grow(pick) and (ns.T.db.menuDrawer ~= false) == (pick.drawer and true or false)
		and not (keeper and pick.bags and keeper:BagButtons() ~= pick.bags) and BarsStand(pick)
end

-- The game's settings for what the layout holds (the game step's rows): put on before it is laid out, while
-- the plan picks them. The cooldown manager and your health and power are this addon's settings (Layout.lua's
-- L.Switch, which every setup runs): never switched here as well, or the two would fight.
local PIECES = { "damageMeter" }
local function Pieces(on)
	local changed = false
	for _, key in ipairs(PIECES) do
		if S.Live and S.Live(key, on) then changed = true end
	end
	return changed
end

-- A console layout holds the damage meter in its wing: picked, the meter comes with it, whatever the game
-- settings' page ticks (plan.claimed, read by Setup.Picked and the game step).
local function Claim(plan)
	plan.claimed = plan.claimed or {}
	for _, key in ipairs(PIECES) do plan.claimed[key] = plan.screen.on and true or nil end
end

function O.Wear(plan)
	local L, pick = ns.Layout, plan.screen
	Claim(plan)
	if not worn or InCombatLockdown() then return end
	if not pick.on then
		-- Yours: a layout of ours tried is let go of, then your own as picked here (its bars, the gryphons, the bag
		-- buttons). The gryphons as you had them, unless you picked them here; the menu's drawer as it was.
		Pieces(false)
		if L.Previewing() then L.Unpreview() end
		if not pick.gryphonsSet then pick.gryphons = worn.gryphons end
		if pick.gryphons ~= nil then ns.SetGryphons(pick.gryphons) end
		SetMenu(worn.drawer, pick.bags or worn.bags)
		OwnBars(pick.own)
		ns.T:Apply()
		return
	end
	-- In a setup's order: the meter, the cooldown manager and your display first, then the bars, then the
	-- layout once they're up (Layout.Wear).
	-- The side bars are pinned out or tucked on the layout once it is the one in use (a pin is kept per layout).
	local function Racks() SetSides(pick.sides) end
	local switched = Pieces(true)
	-- (The gryphons first: the layout keeps room beside the bars for them, so one switched lays it out again.)
	local gryphed = pick.gryphons ~= nil and ns.SetGryphons(pick.gryphons)
	if not switched and not gryphed and Standing(pick) or not L.CanSetUp() then
		Racks()
		return
	end
	SetMenu(pick.drawer and true or false, pick.bags)
	L.Wear(pick.size, pick.style, { grow = Grow(pick), step = Bars(pick), settle = switched }, function()
		ns.T:Apply()
		Racks()
	end)
end

-- The layout a build's role has: a healer's, a tank's. Only once something says what you play: the build picked
-- in this setup, or a talent point spent. Before that the build is just the one the class starts with.
-- The screen as it stands when the plan is made: the console in use or not, laid out for this screen or not, and
-- in which layout and size. (Read once: a preview put on later is not what you have.)
local function Had()
	local L = ns.Layout
	local active = L.IsActive()
	return { active = active, stale = active and L.IsStale(), size = L.Size(), style = L.Style() }
end

local function Named(style, size)
	return ns.Preview.STYLES[style or ns.Layout.Style()] .. ", " .. ns.Preview.NAMES[size]:lower()
end

local function Suited(plan)
	local Build = Shy.Build
	if not Build then return nil end
	local build
	if plan.talents and plan.talents.picked and Build.Planned then
		build = Build.Planned(plan)
	elseif Build.Spent and Build.Spent() > 0 then
		build = Build.Played()
	end
	local role = build and build.role
	return (role == "healer" or role == "tank") and ns.Console.STYLES[role] and role or nil
end

S.Step({
	id = "screen", order = 20, title = "Screen", glyph = "window", guided = true,
	-- The welcome's picture of it: the bottom of your screen in the layout picked, as its page's cards draw it.
	Picture = function(parent, width)
		local P = ns.Preview
		local look
		local stage = P.Stage(parent, width, { band = true, look = function() return look end })
		local f = stage.holder
		f:SetPoint("CENTER")
		function f:Refresh(plan)
			local pick = plan.screen
			-- (yours, laid out by hand: the console layout it is based on, what Reset brings back)
			look = plan.theme and plan.theme.look
			stage:Lay(pick.size, pick.style or ns.Layout.Style(), Grow(pick) and true or "all", P.From(look))
		end
		return f
	end,
	why = function(plan)
		local pick = plan.screen
		if not pick.on then
			if pick.custom then
				return "based on " .. ns.Preview.STYLES[pick.style or ns.Layout.Style()] .. ", " .. ns.Preview.NAMES[pick.size]:lower()
			end
			-- (Yours stays: said with what else there is.)
			return ("%d layouts to try when you want one"):format(#ns.Console.STYLE_ORDER)
		end
		return pick.suited and pick.style == pick.suited and ("because you're a " .. pick.suited) or nil
	end,
	ask = "How do you want your screen laid out?",
	lead = function(plan)
		local words = "Pick a layout and a size for your bars and chat. The pictures show how your screen will look."
		local suited = plan.screen and plan.screen.suited
		if suited and plan.screen.style == suited then
			words = words .. " The " .. suited .. " layout is picked because you're a " .. suited .. "."
		end
		return words
	end,
	-- The build picked changed: a character the console was never set up for takes its role's layout, unless the
	-- player picked a layout here already.
	Follow = function(plan)
		local pick = plan.screen
		if not pick or pick.chosen or ns.char.style ~= nil then return end
		local suited = Suited(plan)
		pick.suited, pick.style = suited, suited or pick.base
	end,
	brief = function(plan)
		local pick = plan.screen
		if not pick.on then return pick.custom and "Custom" or "Your layout, as it is" end
		return Named(pick.style, pick.size)
	end,
	-- What finishing replaces: the game's layout, one laid out for another screen, or the console in another layout
	-- or size. Nothing when yours is kept or it stands as picked.
	now = function(plan)
		local pick, had = plan.screen, plan.screen.had
		if not pick.on or not had then return nil end
		if not had.active then return "the game's layout" end
		if had.stale then return "a layout for another screen" end
		if had.style ~= pick.style or had.size ~= pick.size then return Named(had.style, had.size) end
		return nil
	end,
	-- Your layout changed by hand (Edit Mode, layout mode) since the plan was made: read again, unless a layout was
	-- picked here, which stands.
	-- -> true when what it reads changed. (Our own layout written saves Edit Mode too: read again, it is as it was,
	-- and the page isn't put on the screen again for it. Else each wear would bring the next.)
	Restate = function(plan)
		local pick = plan.screen
		if not pick or pick.chosen then return false end
		local custom, named = ns.Layout.Custom()
		local on = not custom and ns.Layout.IsActive() == true
		local changed = pick.custom ~= (custom or nil) or pick.named ~= named or pick.on ~= on
		pick.custom, pick.named, pick.on = custom or nil, named, on
		if not ns.Layout.Previewing() then   -- (a preview is not what you have)
			local had, was = Had(), pick.had
			changed = changed or not was or was.active ~= had.active or was.stale ~= had.stale or was.size ~= had.size
				or was.style ~= had.style
			pick.had = had
		end
		return changed
	end,
	-- Yours, or never set up: one click back to the console, in the layout your build's role has.
	resets = function(plan)
		local pick = plan.screen
		if pick.on or not ns.Layout.CanSetUp() then return nil end
		return pick.custom and "Reset" or "Try one"
	end,
	Reset = function(plan)
		local pick = plan.screen
		pick.on, pick.chosen = true, true
		pick.style = pick.suited or pick.base
		Claim(plan)
	end,
	last = true,   -- writing the layout ends in a reload, so every other step runs first
	-- A layout worn live, or one owing its reload (a cooldown piece switched and back): Finish settles it.
	owes = function() return ns.Layout.Previewing() or ns.Layout.Owed() end,
	-- Your screen stays as it is unless a layout is picked: the game's own, a layout of yours, or the console made
	-- your own (Layout.Custom: laid out again, every change would be undone). Only a console in use, as it was set
	-- up, is set up again.
	Plan = function(plan)
		local keeper = Keeper()
		local custom, named = ns.Layout.Custom()
		-- A character the console was never set up for gets the layout its build's role has (Suited). base: the
		-- layout it has otherwise, for a build picked later that has none of its own.
		local suited
		if ns.char.style == nil then suited = Suited(plan) end
		local base = ns.Layout.Style()
		plan.screen = { on = not custom and ns.Layout.IsActive() == true, custom = custom or nil, named = named, size = ns.Layout.Size(), style = suited or base,
			base = base, suited = suited, had = Had(), grow = Grows(), drawer = ns.T.db.menuDrawer ~= false, gryphons = ns.Gryphons(),
			bags = keeper and keeper:BagButtons() or nil, own = OwnNow(),
			sides = { left = ns.Drawers.RackOut("left"), right = ns.Drawers.RackOut("right") } }
		-- (Your layout in use: your bars as they are. A fresh one starts without side bars.)
		if plan.screen.on then
			plan.screen.rows = BarsNow(plan.screen.sides)
		else
			plan.screen.sides = { left = "off", right = "off" }
		end
		Claim(plan)
	end,
	Build = O.Build,
	Check = function(plan)
		if not plan.screen.on then return true end
		local ok, why = ns.Layout.CanSetUp()
		return ok, not ok and ns.Layout.Words(why) or nil
	end,
	Lines = O.Lines,
	Run = function(plan)
		local pick = plan.screen
		Claim(plan)
		-- Yours: your bars are the game's own switches, on already. The gryphons and the bag buttons are this profile's
		-- settings, kept (after the reload, on a profile it moves to); the menu's drawer as it stands.
		if not pick.on then
			local answers = { drawer = ns.T.db.menuDrawer ~= false, bags = pick.bags, gryphons = pick.gryphons }
			if S.Act(plan) == "stay" then Keep(answers) else S.Wait("screen", answers) end
			return false
		end
		local answers = { drawer = pick.drawer and true or false, bags = pick.bags, gryphons = pick.gryphons }
		local opts = { grow = Grow(pick), step = Bars(pick), pieces = false }
		if S.Act(plan) == "stay" then
			Keep(answers)
		else
			-- The layout is written for the picks; the settings follow once the profile has loaded.
			S.Wait("screen", answers)
			opts.drawer = answers.drawer
			if answers.bags then opts.bags = answers.bags == "screen" end
		end
		-- On the screen already (O.Wear): kept, and the reload settles what was applied live. Written again
		-- first if it no longer fits the picks (a piece unticked on the game page since).
		-- (Out or tucked only: a side bar turned off has no drawer to pin.)
		local function Pinned(v)
			if type(v) == "boolean" then return v end
			if v == "off" and Keyed() then return true end   -- (on for your keys: out in view)
		end
		local sides = pick.sides and { left = Pinned(pick.sides.left), right = Pinned(pick.sides.right) }
		if ns.Layout.Previewing() then
			opts.keep = true   -- (the menu's drawer as the player left it)
			if not Standing(pick) then ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts)) end
			ns.Layout.Keep()
			SetSides(sides)
			return true
		end
		local ok = ns.Layout.Report(ns.Layout.SetUp(pick.size, pick.style, opts))
		-- The side bars' pins are the layout's: pinned again after the reload, once it is surely the one in use.
		if ok and sides then
			SetSides(sides)
			ns.char.sides = sides
		end
		return ok
	end,
	Later = function(answers)
		Keep(answers)
		ns.T:Apply()
	end,
	Shown = function(plan) O.Wear(plan) end,
	Worn = function()
		local keeper = Keeper()
		worn = { drawer = ns.T.db.menuDrawer, bags = keeper and keeper:BagButtons() or nil, gryphons = ns.Gryphons(), own = OwnNow(),
			sides = { left = ns.Drawers.RackOut("left"), right = ns.Drawers.RackOut("right") } }
		return worn
	end,
	PutBack = function(kept, moving)
		worn = nil
		if kept.gryphons ~= nil then ns.SetGryphons(kept.gryphons) end
		-- (Only what moved goes back: laying the console out again for nothing stalls the screen.)
		local keeper = Keeper()
		local changed = ns.T.db.menuDrawer ~= kept.drawer or (keeper and kept.bags and keeper:BagButtons() ~= kept.bags)
		if changed then SetMenu(kept.drawer, kept.bags) end
		if not moving then
			if ns.Layout.Previewing() then
				changed = true
				ns.Layout.Unpreview()
			end
			-- (Still the console's layout: one set up before. Its side bars as they were.)
			SetSides(kept.sides)
			-- (Your own bars as the game had them switched: any changed here on Yours go back.)
			if OwnBars(kept.own) then changed = true end
			if ns.Layout.Owed() then Shy.Reload("Your screen is back as it was. Reload to finish.") end
		end
		if changed then ns.T:Apply() end
	end,
})

-- Edit Mode saved, or layout mode closed: setup's screen line reads your layout again (it says Custom once you've
-- made it yours).
local restate = CreateFrame("Frame")
restate:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
local function Restate()
	C_Timer.After(0, function()
		if S.Restate then S.Restate("screen") end
	end)
end
restate:SetScript("OnEvent", Restate)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then Restate() end
end)
