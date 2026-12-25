-- The gamepad part of the Keys room: the choice to set it up, a drawing of its buttons, and the list of what changes.
--
-- A "spot" names one gamepad button with its page and triggers (Move.lua). "laid" and "layout" mean your class's
-- abilities are on the buttons. "plan" is setup's record of your choices. It's nil in the /shy window.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local C, EMPTY, ICON, Theme = ns.C, ns.EMPTY, ns.ICON, ns.Theme
local PAD = Keys.PAD

-- The board has one row per layer: no trigger, LT, RT, then both. Each row has the d-pad on the left, the face buttons
-- on the right, and a small gamepad between them with the held triggers lit. Names go on the outside. A narrow page
-- drops the small gamepad and writes what you hold above each row.
local PADVIEW = {
	-- from: page width that gets the wide version. head: height of the line above a row. beside: from the middle of
	-- the board to the nearest names.
	roomy = { from = 620, cell = Shy.Slot.SIZES.medium, head = 0, beside = 59 },
	slim = { cell = Shy.Slot.SIZES.compact, head = 20, beside = 8 },
	names = 116,              -- the widest a column of names gets
	gap = 2,                  -- between two cells of a diamond
	rowGap = 20,
	glyph = 18,
	nameGap = 6,              -- between a cell and its name
	tabs = 24, tabWords = UI.TYPE.body, tabsWide = 210, under = 14,
	line = 18, lineGap = 4, linesOff = 14,   -- the help lines under the board. linesOff: space above the first one
	inline = 14, inlineGap = 3,
	mark = 5,
	-- Opacity of a cell's icon or glyph.
	faint = 0.35,             -- the job is on another button for now
	soon = 0.5,               -- you don't have the ability yet
	free = 0.3,               -- nothing goes here
	reserved = 0.6,           -- one of the four buttons the game keeps
	-- The two choice buttons.
	tilePad = 14, tileGap = 12, choose = 96, caution = 18, cautionSign = 14, cautionGap = 6,
	-- The small gamepad. Positions (left, right, dpadAt, faceAt) are in the picture's units from its center, y up.
	-- canvas: the picture's width in those units. unit: pixels per unit. middle: from the frame's top to the center.
	mini = { wide = 98, tall = 78, middle = 46, canvas = 128, unit = 98 / 94, left = { -27, 11.5 }, right = { 12.5, -2.5 },
		dpadAt = { -12.5, -2.5 }, faceAt = { 25.5, 11.5 }, spread = 9, face = 11, stick = 17, dpad = 15, trigger = 18, triggerAt = 25,
		light = { 1, 1, 1, 1 }, dark = { 0, 0, 0, 1 }, shine = 0.42, shade = 0.65, gloss = 0.35,
		rest = 0.45 },   -- opacity of a trigger you aren't holding
	-- Column widths of the list of changes: button, icon and name, where it goes.
	list = { row = 26, plate = 110, name = 220, slot = Shy.Slot.SIZES.small, tick = 14, gap = 8 },
	bar = { tall = 46, under = 14, shade = 16, button = 170 },
}
-- Column and row in the diamond for left, up, right, down. The same for the d-pad and the face buttons.
local DIR = { { 0, 1 }, { 1, 0 }, { 2, 1 }, { 1, 2 } }
-- The game keeps the four face buttons for itself when no trigger is held. These are its names for what they do.
local RESERVED = { "UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_INTERACT", "INSPECT", "BACK", "BINDING_NAME_JUMP" }
local SHOULDER = { LB = "PADLSHOULDER", RB = "PADRSHOULDER", LT = "PADLTRIGGER", RT = "PADRTRIGGER" }
local SAY = {
	pages = { "What you need most.", "What you use now and then.", "Yours to fill." },
	press = "Just press", hold = "Hold",   -- the held triggers come after "Hold"
	preview = "Preview", inUse = "In use", had = "As you have it", new = "Preview: the new layout",
	warn = "This changes your gamepad's buttons and makes macros.",
	set = "Set up my gamepad", back = "Put back my gamepad", update = "Update my gamepad",
	tiles = {
		shy = { title = "Set it up for me", say = "Your class on your gamepad's buttons. Anything of yours moves to page 3." },
		off = { title = "How I had it", say = "Your gamepad buttons stay as they are." },
	},
}

local function Global(name) return _G[name] or "" end

---------------------------------------------------------------------------
-- The choice: set up, or as you had it
---------------------------------------------------------------------------

-- pick.viewing is the choice clicked in the /shy window: "shy", "off" or nil. Clicking only previews it.
-- State is what's in use. Lit is the choice shown, with "shy" as the default so you see what you'd get.
-- Pending is the choice the button would apply, or nil if it's already in use. "new": it's in use, but in an older
-- version of the layout.
local pick = {}
local function State()
	local mine = Keys.Mine()
	return mine ~= nil and Keys.Has(mine.addon, "pad") and "shy" or "off"
end
local function Old(plan)
	local mine = plan == nil and Keys.Mine()
	return mine and Keys.Old(mine.addon, "pad") or false
end
local function Lit(plan)
	if plan then return plan.keys and plan.keys.pick == "off" and "off" or "shy" end
	return pick.viewing or "shy"
end
local function Pending(plan)
	if plan then return nil end
	local lit = Lit()
	if lit ~= State() then return lit end
	return lit == "shy" and Old() and "new" or nil
end
ns.PadLit, ns.PadState, ns.PadOld = Lit, State, Old

-- Frames to refresh when the choice changes.
local pieces = setmetatable({}, { __mode = "k" })
function ns.PadWatch(piece) pieces[piece] = true end
local function Again()
	Keys.look = Keys.look + 1
	for piece in pairs(pieces) do
		if piece:IsVisible() then piece:Refresh(true) end
	end
	if Shy.Hub and Shy.Hub.Grew then Shy.Hub.Grew() end
end
-- An item's name and icon can be missing until the game loads it. Asks for it and redraws when it arrives.
local loading = {}
local function Unloaded(kind, id)
	if kind ~= "item" or not id or loading[id] or C_Item.IsItemDataCachedByID(id) then return end
	loading[id] = true
	Shy.Load.Item(id, function()
		loading[id] = nil
		Again()
	end)
end

local function Pick(plan, want)
	if plan then
		plan.keys = plan.keys or {}
		plan.keys.pick = want
	else
		pick.viewing = want
	end
	Again()
end

-- Applies the choice shown. Returns false in combat, when action bars can't be changed.
function ns.PadUse()
	local mine = Keys.Mine()
	local want = Pending()
	if not (mine and want) then return true end
	if InCombatLockdown() then
		Shy.core:Print("you can change your gamepad buttons once the fight is over.")
		return false
	end
	pick.viewing = nil
	if want == "off" then
		Keys.Back(mine.addon, "pad")
	else
		Keys.Run(mine.addon, mine.jobs, mine.opts, true, nil, "pad")
	end
	Again()
	return true
end

local function Tile(parent, width, which, onPick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, PADVIEW.choose)
	UI.KeyPress(b, { fill = C.bg })
	b.title = UI.Text(b, SAY.tiles[which].title, UI.TYPE.card, true, C.head)
	b.title:SetPoint("TOPLEFT", PADVIEW.tilePad, -PADVIEW.tilePad)
	b.tag = UI.Text(b, "", UI.TYPE.note, true, C.dim)
	b.tag:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -5)
	b.use = UI.Text(b, "Now", UI.TYPE.note, true, C.good)
	b.use:SetPoint("TOP", b.tag, "TOP")
	b.use:SetPoint("RIGHT", -PADVIEW.tilePad, 0)
	b.tick = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.tick, Shy.Skin.GLYPH.tick)
	b.tick:SetSize(10, 10)
	b.tick:SetPoint("RIGHT", b.use, "LEFT", -5, 0)
	Theme.Tint(b.tick, C.good, 1)
	b.say = UI.Text(b, SAY.tiles[which].say, UI.TYPE.body, false, C.dim)
	b.say:SetPoint("TOPLEFT", b.tag, "BOTTOMLEFT", 0, -9)
	b.say:SetWidth(width - 2 * PADVIEW.tilePad)
	b.say:SetJustifyH("LEFT")
	b.say:SetWordWrap(true)
	b.say:SetMaxLines(3)
	b:SetScript("OnClick", function() onPick(which) end)
	return b
end

-- The two choices side by side, with a line under them about the one shown. The keyboard's third choice, keeping your
-- hotkeys, isn't here because a gamepad has no bindings. The button that applies the choice is in ns.PadChanges.
function ns.PadChoose(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	local each = math.floor((width - PADVIEW.tileGap) / 2)
	f.tiles = {}
	for i, which in ipairs({ "shy", "off" }) do
		local tile = Tile(f, each, which, function(want) Pick(plan, want) end)
		tile:SetPoint("TOPLEFT", (i - 1) * (each + PADVIEW.tileGap), 0)
		f.tiles[which] = tile
	end
	-- The red warning. Shown while you look at the set-up and don't have it yet.
	f.caution = CreateFrame("Frame", nil, f)
	f.caution:SetSize(width, PADVIEW.caution)
	f.caution:SetPoint("TOPLEFT", 0, -(PADVIEW.choose + 16))
	f.caution.sign = f.caution:CreateTexture(nil, "ARTWORK")
	UI.Mipped(f.caution.sign, Shy.MEDIA .. "GlyphAlert")
	f.caution.sign:SetSize(PADVIEW.cautionSign, PADVIEW.cautionSign)
	f.caution.sign:SetPoint("LEFT")
	Theme.Tint(f.caution.sign, C.bad)
	f.caution.words = UI.Text(f.caution, SAY.warn, UI.TYPE.label, true, C.bad)
	f.caution.words:SetPoint("LEFT", f.caution.sign, "RIGHT", PADVIEW.cautionGap, 0)
	f.chosen = UI.Text(f, "", UI.TYPE.label, false, C.text)
	f.chosen:SetWidth(width)
	f.chosen:SetJustifyH("LEFT")
	f.chosen:SetWordWrap(true)
	function f:Refresh()
		local lit, state = Lit(plan), State()
		local laid = state == "shy"
		for which, tile in pairs(self.tiles) do
			tile:SetOn(which == lit)
			tile.tick:SetShown(which == state)
			tile.use:SetShown(which == state)
		end
		self.tiles.shy.tag:SetText(laid and "Recommended" or "Changes your buttons")
		Theme.Ink(self.tiles.shy.tag, laid and C.good or C.bad)
		self.tiles.off.tag:SetText(laid and "Kept safe" or "Yours")
		Theme.Ink(self.tiles.off.tag, laid and C.good or C.dim)
		self.tiles.off.say:SetText(laid and "Every gamepad button goes back as you had it." or SAY.tiles.off.say)
		local caution = lit == "shy" and not laid
		self.caution:SetShown(caution)
		local down = PADVIEW.choose + 16 + (caution and PADVIEW.caution + PADVIEW.cautionGap or 0)
		self.chosen:ClearAllPoints()
		self.chosen:SetPoint("TOPLEFT", 0, -down)
		local words
		if lit == "shy" and Old(plan) then
			words = "There's a new layout, shown below: food, water and what you can't do without are on page 1. Your buttons stay as they are until you press Update my gamepad."
		elseif lit == "shy" and laid then
			words = "Your gamepad is set up. Move anything and it stays where you put it."
		elseif lit == "shy" then
			words = "Your class goes on pages 1 and 2. Your keyboard and hotkeys don't change."
		elseif laid then
			words = "Every gamepad button goes back exactly as you had it."
		else
			words = "This is what you have now. Nothing changes."
		end
		self.chosen:SetText(words)
		self:SetSize(width, down + math.ceil(self.chosen:GetStringHeight()))
	end
	f:Refresh()
	return f
end

---------------------------------------------------------------------------
-- Which of your own things would move
---------------------------------------------------------------------------

-- Returns Keys.Displaces' rows with `to` added: the spot each thing moves to. It's nil if the layout already casts
-- it, because then it's taken off. Displaces caches its rows, and `told` marks the ones done.
local function Moves(mine)
	if not mine then return EMPTY end
	local _, rows = Keys.Displaces(mine.addon, mine.jobs, mine.opts, "pad")
	rows = rows or EMPTY
	if rows.told then return rows end
	rows.told = true
	local free
	local n = 0
	for _, row in ipairs(rows) do
		if not row.covered then
			free = free or ns.SURFACE.pad.Homes(Keys.Jobs(mine.jobs, mine.opts.build and (mine.opts.build()), "pad"), mine.opts, {}, {})
			n = n + 1
			local slot = free[n]
			local page, layer, button = slot and UI.PadSpotOf(slot)
			row.to = page and PAD.Spot(page, layer, button) or nil
		end
	end
	return rows
end
-- The same rows, keyed by the spot each thing is on now.
local function MovesAt(mine)
	local at = {}
	for _, row in ipairs(Moves(mine)) do at[row.key] = at[row.key] or row end
	return at
end
ns.PadMovesAt = MovesAt

local function Goes(row)
	if row.covered then return "A key casts it now. Taken off." end
	return row.to and ("Moves to " .. Keys.PadSaid(row.to)) or "Moves to a free button."
end

---------------------------------------------------------------------------
-- A line of text with button glyphs in it
---------------------------------------------------------------------------

-- f:Say(parts, sig): each part is a string, or { padKey } for a glyph. The line is only redrawn when sig changes.
local function GlyphLine(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, PADVIEW.line)
	f.words, f.glyphs = {}, {}
	function f:Say(parts, sig)
		if sig and sig == self.sig then return end
		self.sig = sig
		local x, w, g = 0, 0, 0
		for _, part in ipairs(parts) do
			if type(part) == "string" then
				w = w + 1
				local text = self.words[w]
				if not text then
					text = UI.Text(self, "", UI.TYPE.note, false, C.dim)
					self.words[w] = text
				end
				text:SetText(part)
				text:ClearAllPoints()
				-- No space between a glyph and a period or comma.
				if g > 0 and part:find("^[%.,]") then x = x - PADVIEW.inlineGap end
				text:SetPoint("LEFT", x, 0)
				text:Show()
				x = x + math.ceil(text:GetStringWidth()) + PADVIEW.inlineGap
			else
				g = g + 1
				local glyph = self.glyphs[g]
				if not glyph then
					glyph = UI.PadGlyph(self, PADVIEW.inline)
					self.glyphs[g] = glyph
				end
				local seen, inset = glyph:Set(part[1])
				glyph:ClearAllPoints()
				glyph:SetPoint("LEFT", x - (inset or 0), 0)
				glyph:Show()
				x = x + (seen or PADVIEW.inline) + PADVIEW.inlineGap
			end
		end
		for i = w + 1, #self.words do self.words[i]:Hide() end
		for i = g + 1, #self.glyphs do self.glyphs[i]:Hide() end
	end
	return f
end

-- The help lines under the board: how to change page, the game's class wheel, and how to target a friend if you can
-- heal.
-- Returns { { parts, sig }, ... }.
local function Lines(mine)
	local out = {}
	if not mine then return out end
	out[1] = { { "Hold", { "PADLSHOULDER" }, "+", { "PADRSHOULDER" }, "and press", { "PADDRIGHT" }, "for the next page,", { "PADDLEFT" }, "to go back." }, "pages" }
	local class = select(2, UnitClass("player"))
	local wheel = Keys.WHEEL and Keys.WHEEL[class]
	if wheel then
		local a, b = wheel:match("^(%u%u)%+(%u%u)$")
		local word = (mine.opts.keeps or "stance") .. "s"
		out[#out + 1] = { { ("Your %s are on the game's class wheel. Hold"):format(word), { SHOULDER[a] }, "+", { SHOULDER[b] }, "." }, "wheel" .. wheel .. word }
	end
	if ns.Heals(mine.jobs) then
		local shoulder, party = Keys.PadFriend()
		out[#out + 1] = { { { shoulder }, "+", { "DIRPAD" }, "picks who you heal.", { shoulder }, "+", { "PAD1" }, "picks you." }, "heal" .. shoulder }
		if IsInGroup() and not IsInRaid() and not party then
			out[#out + 1] = { { ("%s in the game's gamepad settings puts your party on the d-pad."):format(Global("GAMEPAD_PARTY_TARGETING_TOGGLE")) }, "party" }
		end
	end
	return out
end

---------------------------------------------------------------------------
-- The board
---------------------------------------------------------------------------

-- One button. "soon" is the level its ability comes at. "mark" is the gold square where something of yours moves.
local function Cell(parent, size)
	local cell = CreateFrame("Frame", nil, parent)
	cell:SetSize(size, size)
	cell.well = CreateFrame("Frame", nil, cell)
	cell.well:SetAllPoints()
	cell.icon = cell.well:CreateTexture(nil, "ARTWORK")
	cell.icon:SetAllPoints()
	cell.slot = Shy.Slot.New(cell.well, { icon = cell.icon, size = size, hover = false })
	cell.top = CreateFrame("Frame", nil, cell)
	cell.top:SetAllPoints()
	cell.top:SetFrameLevel(cell:GetFrameLevel() + 8)
	cell.glyph = UI.PadGlyph(cell.top, PADVIEW.glyph)
	cell.soon = UI.Text(cell.top, "", UI.TYPE.small, true, C.text)
	cell.soon:SetPoint("BOTTOMRIGHT", 1, 1)
	cell.mark = cell.top:CreateTexture(nil, "OVERLAY")
	cell.mark:SetSize(PADVIEW.mark, PADVIEW.mark)
	cell.mark:SetPoint("TOPRIGHT", -2, -2)
	cell.mark:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(cell.mark, C.alert, 1)
	cell.mark:Hide()
	cell.name = UI.Text(parent, "", UI.TYPE.note)
	cell.name:SetWordWrap(true)
	cell.name:SetMaxLines(2)
	cell:EnableMouse(true)
	return cell
end

-- Returns the icon and name of what's on a button now, or nil if it's empty.
local function Yours(spot)
	local page, layer, button = PAD.Parse(spot)
	local slot = page and Keys.PadReady() and UI.PadStorage(page, layer, button)
	local kind, id
	if slot then kind, id = GetActionInfo(slot) end
	if not kind then return nil end
	Unloaded(kind, id)
	local name = kind == "macro" and C_ActionBar.GetActionText(slot) or kind == "spell" and C_Spell.GetSpellName(id)
		or kind == "item" and C_Item.GetItemNameByID(id) or ""
	return C_ActionBar.GetActionTexture(slot) or ICON, name or ""
end

-- The drawing of the gamepad's buttons, one page at a time. Board.lua calls f:Paint, and sets f.paged to hear when a
-- page tab is picked.
function ns.PadBoard(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	-- Both sides of the middle are the same width: names, diamond, names.
	local roomy = width >= PADVIEW.roomy.from
	local V = roomy and PADVIEW.roomy or PADVIEW.slim
	local step = V.cell + PADVIEW.gap
	local diamond = 3 * V.cell + 2 * PADVIEW.gap
	local names = math.min(PADVIEW.names, math.floor((width / 2 - V.beside - diamond) / 2))
	local side = V.beside + 2 * names + diamond
	local middle = math.floor(width / 2)
	local x0, wide = middle - side, 2 * side
	f.page = 1
	local labels = {}
	for page = 1, PAD.PAGES do labels[page] = PAGE_NUMBER:format(page) end
	f.tabs = UI.Tabs(f, labels, function(i)
		f.page = i
		f.pageSays:SetText(SAY.pages[i])
		if f.at then f:Paint(f.at, f.view) end
		if f.paged then f.paged() end
	end, wide, PADVIEW.tabWords, nil, { tall = PADVIEW.tabs })
	f.tabs:SetPoint("TOPLEFT", x0, 0)
	f.tabs:SetWidth(PADVIEW.tabsWide)
	f.pageSays = UI.Text(f, SAY.pages[1], UI.TYPE.note, false, C.dim)
	f.pageSays:SetPoint("LEFT", f.tabs, "LEFT", PADVIEW.tabsWide, 0)
	f.whose = UI.Text(f, "", UI.TYPE.note, true, C.head)
	f.whose:SetPoint("RIGHT", f, "TOPLEFT", x0 + wide, -PADVIEW.tabs / 2)
	local dpadX = middle - V.beside - names - diamond
	local faceX = middle + V.beside + names
	f.cells, f.heads = {}, {}
	local top = PADVIEW.tabs + PADVIEW.under
	local row = V.head + diamond
	for layer = 1, #PAD.LAYERS do
		local y = -(top + (layer - 1) * (row + PADVIEW.rowGap))
		if layer > 1 then
			local rule = f:CreateTexture(nil, "ARTWORK")
			Theme.Paint(rule, C.border, UI.RULE.faint)
			rule:SetSize(wide, 1)
			rule:SetPoint("TOPLEFT", x0, y + PADVIEW.rowGap / 2)
		end
		local held = Keys.PAD_GLYPH.HELD[layer]
		local head = { glyphs = {}, words = UI.Text(f, layer > 1 and SAY.hold or SAY.press, UI.TYPE.small, true, layer > 1 and C.head or C.dim) }
		if roomy then
			head.pad = ns.MiniPad(f, held)
			head.pad:SetPoint("TOP", f, "TOPLEFT", middle, y)
			head.words:SetPoint("TOP", f, "TOPLEFT", middle, y - PADVIEW.mini.tall - 3)
			if Shy.HubTurn then Shy.HubTurn() end
		else
			head.y = y - V.head / 2 + 2
			for i, key in ipairs(held) do
				local glyph = UI.PadGlyph(f, PADVIEW.inline)
				glyph.key = key
				head.glyphs[i] = glyph
			end
		end
		f.heads[layer] = head
		for button = 1, #PAD.BUTTONS do
			local face = button >= PAD.FACE
			local at = DIR[face and button - PAD.FACE + 1 or button]
			local x = face and faceX or dpadX
			local cell = Cell(f, V.cell)
			cell.layer, cell.button = layer, button
			cell:SetPoint("TOPLEFT", x + at[1] * step, y - V.head - at[2] * step)
			-- Up and down have an empty space beside them, so their names can be wider.
			local name = cell.name
			name:SetWidth(names + (at[1] == 1 and step or 0) - PADVIEW.nameGap)
			if at[1] == 0 or (at[1] == 1 and not face) then
				name:SetPoint("RIGHT", cell, "LEFT", -PADVIEW.nameGap, 0)
				name:SetJustifyH("RIGHT")
			else
				name:SetPoint("LEFT", cell, "RIGHT", PADVIEW.nameGap, 0)
				name:SetJustifyH("LEFT")
			end
			f.cells[#f.cells + 1] = cell
			if Shy.HubTurn then Shy.HubTurn() end
		end
	end
	f.lines = {}
	local function LineAt(i)
		local line = f.lines[i]
		if not line then
			line = GlyphLine(f, wide)
			f.lines[i] = line
		end
		return line
	end
	local rows = top + #PAD.LAYERS * row + (#PAD.LAYERS - 1) * PADVIEW.rowGap

	local function Hover(cell)
		local job, row = cell.job, cell.moves
		if not job and not row then return end
		local sections = {}
		if job then
			sections[1] = { rows = { { text = job.what or job.name } } }
			local grows = {}
			for _, s in ipairs(f.view and f.view.story and f.view.story[job] or EMPTY) do
				grows[#grows + 1] = { icon = s.icon, text = s.name or job.what, right = (s.talent and "Talent, level %d" or "Level %d"):format(s.level),
					rightColor = C.dim, done = f.at and s.level <= f.at.level }
			end
			if #grows > 1 then sections[#sections + 1] = { title = "As you level", rows = grows } end
		end
		if row then sections[#sections + 1] = { rows = { { text = ("Now: %s. %s"):format(row.name, Goes(row)), color = C.alert } } } end
		Shy.Hover.Show(cell, { title = job and job.name or row.name, note = cell.spot and Keys.PadSaid(cell.spot), sections = sections }, { side = "TOP" })
	end
	local function Unhover(cell) Shy.Hover.Hide(cell) end
	for _, cell in ipairs(f.cells) do
		cell:SetScript("OnEnter", Hover)
		cell:SetScript("OnLeave", Unhover)
	end

	-- Sets only what changed since the last draw. The level slider redraws every cell as you drag it.
	local function Put(cell, s)
		local was = cell.was or {}
		cell.was = was
		if was.icon ~= s.icon then cell.icon:SetTexture(s.icon) was.icon = s.icon end
		if was.iconAlpha ~= s.iconAlpha then cell.icon:SetAlpha(s.iconAlpha) was.iconAlpha = s.iconAlpha end
		if was.grey ~= s.grey then cell.icon:SetDesaturated(s.grey) was.grey = s.grey end
		if was.empty ~= s.empty then cell.slot:Empty(s.empty) was.empty = s.empty end
		if was.fresh ~= s.fresh then cell.slot:Fresh(s.fresh) was.fresh = s.fresh end
		if was.well ~= s.well then cell.well:SetShown(s.well) was.well = s.well end
		if was.glyph ~= s.glyph then
			was.glyph = s.glyph
			cell.glyph:SetShown(s.glyph ~= nil)
			if s.glyph then
				cell.glyph:Set(s.glyph)
				cell.glyph:ClearAllPoints()
				cell.glyph:SetPoint("CENTER", cell.top, "CENTER", 0, 0)
			end
		end
		if was.glyphAlpha ~= s.glyphAlpha then cell.glyph:SetAlpha(s.glyphAlpha) was.glyphAlpha = s.glyphAlpha end
		if was.soon ~= s.soon then cell.soon:SetText(s.soon) was.soon = s.soon end
		if was.mark ~= s.mark then cell.mark:SetShown(s.mark) was.mark = s.mark end
		if was.name ~= s.name then cell.name:SetText(s.name) was.name = s.name end
		if was.ink ~= s.ink then Theme.Ink(cell.name, s.ink) was.ink = s.ink end
	end
	local paint = {}
	local function Blank()
		paint.icon, paint.iconAlpha, paint.grey, paint.empty, paint.fresh, paint.well = nil, 1, false, true, false, true
		paint.glyph, paint.glyphAlpha, paint.soon, paint.mark, paint.name, paint.ink = nil, 1, "", false, "", C.text
		return paint
	end

	-- at: what Board.lua worked out for one level.
	--   at.on[spot], at.home[spot]   the job on a spot at that level, and the job whose usual spot it is
	--   at.fresh[spot]               true if it's new at that level
	-- view.bare: show what's on your buttons now. view.marks[spot]: a row from Moves.
	function f:Paint(at, view)
		self.at, self.view = at, view
		local page = self.page
		local marks = view and view.marks or EMPTY
		for i, cell in ipairs(self.cells) do
			local layer, button = cell.layer, cell.button
			local spot = PAD.Spot(page, layer, button)
			local glyphKey = Keys.PAD_GLYPH.BUTTON[PAD.BUTTONS[button]]
			local s = Blank()
			cell.spot, cell.job, cell.moves = spot, nil, nil
			if not spot then
				-- One of the four buttons the game keeps.
				s.well, s.glyph, s.glyphAlpha = false, glyphKey, PADVIEW.reserved
				s.name, s.ink = Global(RESERVED[button - PAD.FACE + 1]), C.dim
			elseif page > PAD.LAID or (view and view.bare) then
				local icon, name = Yours(spot)
				if icon then
					s.icon, s.empty, s.name = icon, false, name
				else
					s.well, s.glyph, s.glyphAlpha = false, glyphKey, PADVIEW.free
				end
			else
				local job, own = at.on[spot], at.home[spot]
				cell.job = job or own
				cell.moves = marks[spot]
				s.mark = cell.moves ~= nil
				if job then
					local info = at.jobs[job]
					s.icon, s.empty, s.fresh, s.name = info.icon or ICON, false, at.fresh[spot] == true, job.name
					if job.spell and at.keep and info.name == at.keep.name then s.ink = C.good end
				elseif own then
					-- The job isn't on its usual button. It's on another one for now (faint icon), comes at a later level
					-- (grey icon with the level), or has no ability to show, like a mount you don't own (just the glyph).
					local now = at.jobs[own]
					if now and not now.key then now = nil end
					local first = view and view.story and view.story[own] and view.story[own][1]
					if now then
						s.icon, s.iconAlpha, s.empty = now.icon or ICON, PADVIEW.faint, false
					elseif first and first.icon and first.level > at.level then
						s.icon, s.iconAlpha, s.grey, s.empty, s.soon = first.icon, PADVIEW.soon, true, false, tostring(first.level)
					else
						s.glyph, s.glyphAlpha = glyphKey, PADVIEW.reserved
						s.soon = first and first.level > at.level and tostring(first.level) or ""
					end
					s.name, s.ink = own.name, C.dim
					if at.level == at.current and Keys.CouldTrain(own) and not now then s.name = "Train" end
				else
					s.well, s.glyph, s.glyphAlpha = false, glyphKey, PADVIEW.free
				end
			end
			Put(cell, s)
			if i % 4 == 0 and Shy.HubTurn then Shy.HubTurn() end
		end
		-- Glyphs follow the gamepad you're using. Another style changes their art and width, so place them again.
		local style = UI.PadStyle()
		if self.style ~= style then
			self.style = style
			for _, head in ipairs(self.heads) do
				if head.pad then
					head.pad:Draw()
					local said = head.pad:Held()
					if said ~= "" then head.words:SetText(SAY.hold .. " " .. said) end
				else
					-- "Hold" and its triggers, centered as one.
					local hx = math.ceil(head.words:GetStringWidth())
					for _, glyph in ipairs(head.glyphs) do
						local seen, inset = glyph:Set(glyph.key)
						glyph:ClearAllPoints()
						glyph:SetPoint("LEFT", head.words, "LEFT", hx + PADVIEW.nameGap - (inset or 0), 0)
						hx = hx + PADVIEW.nameGap + (seen or PADVIEW.inline)
					end
					head.words:ClearAllPoints()
					head.words:SetPoint("LEFT", self, "TOPLEFT", middle - math.floor(hx / 2), head.y)
				end
			end
			for _, cell in ipairs(self.cells) do
				local glyph = cell.was and cell.was.glyph
				if glyph then cell.glyph:Set(glyph) end
			end
		end
		local said = Lines(at and at.mine)
		local y = rows + PADVIEW.linesOff
		for i, line in ipairs(said) do
			local l = LineAt(i)
			l:ClearAllPoints()
			l:SetPoint("TOPLEFT", x0, -(y + PADVIEW.lineGap))
			l:Say(line[1], line[2])
			l:Show()
			y = y + PADVIEW.lineGap + PADVIEW.line
		end
		for i = #said + 1, #self.lines do self.lines[i]:Hide() end
		self:SetSize(width, y)
	end
	f:SetSize(width, rows)
	f.tabs:Select(1)
	return f
end

---------------------------------------------------------------------------
-- What changes on the gamepad
---------------------------------------------------------------------------

local function ListRow(parent)
	local L = PADVIEW.list
	local row = CreateFrame("Frame", nil, parent)
	row:SetHeight(L.row)
	row.plate = ns.PadPlate(row, PADVIEW.inline)
	row.plate:SetPoint("LEFT")
	row.well = CreateFrame("Frame", nil, row)
	row.well:SetSize(L.slot, L.slot)
	row.well:SetPoint("LEFT", L.plate, 0)
	row.icon = row.well:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.slot = Shy.Slot.New(row.well, { icon = row.icon, size = L.slot, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.body)
	row.name:SetPoint("LEFT", row.well, "RIGHT", L.gap, 0)
	row.name:SetWidth(L.name - L.slot - L.gap)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.goes = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.goes:SetPoint("LEFT", L.plate + L.name, 0)
	row.goes:SetPoint("RIGHT")
	row.goes:SetJustifyH("LEFT")
	row.goes:SetWordWrap(false)
	return row
end

-- The bar with the button that applies your choice. bar:Inset sets the margins for the window it's put in.
local function FootBar(parent)
	local B = PADVIEW.bar
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(B.tall)
	bar.fill = bar:CreateTexture(nil, "BACKGROUND")
	bar.fill:SetPoint("TOPLEFT")
	bar.fill:SetPoint("BOTTOMRIGHT", 0, -B.under)
	Theme.Paint(bar.fill, C.bg, 1)
	bar.shade = bar:CreateTexture(nil, "BACKGROUND")
	bar.shade:SetHeight(B.shade)
	bar.shade:SetPoint("BOTTOMLEFT", bar, "TOPLEFT")
	bar.shade:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT")
	bar.shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(bar.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, UI.FOOT_SHADE)
	bar.rule = UI.Groove(bar, "TOP")
	bar.says = UI.Text(bar, "Nothing changes until you press it.", UI.TYPE.body, false, C.text)
	bar.says:SetJustifyH("LEFT")
	bar.go = UI.Button(bar, SAY.set, B.button, function() ns.PadUse() end)
	bar.go:SetPrimary(true)
	function bar:Inset(left, right, under)
		self.fill:SetPoint("BOTTOMRIGHT", 0, -(under or B.under))
		self.says:ClearAllPoints()
		self.says:SetPoint("LEFT", left, -2)
		self.go:ClearAllPoints()
		self.go:SetPoint("RIGHT", -right, -2)
	end
	bar:Inset(0, 0)
	bar:Hide()
	return bar
end

-- The list of your own things that would move, and the bar that applies the choice. If f.foot is set, the bar goes to
-- the window: f.foot(bar) shows it at the bottom, f.foot(nil) hides it. No bar with `plan`,
-- because setup has a button for it.
function ns.PadChanges(parent, width, plan)
	local L = PADVIEW.list
	local f = CreateFrame("Frame", nil, parent)
	f.tick = f:CreateTexture(nil, "ARTWORK")
	UI.Mipped(f.tick, Shy.Skin.GLYPH.tick)
	f.tick:SetSize(L.tick, L.tick)
	f.tick:SetPoint("TOPLEFT", 0, -1)
	Theme.Tint(f.tick, C.good, 1)
	f.safe = UI.Text(f, "", UI.TYPE.body, false, C.text)
	f.safe:SetPoint("TOPLEFT", L.tick + L.gap, 0)
	f.safe:SetWidth(width - L.tick - L.gap)
	f.safe:SetJustifyH("LEFT")
	f.warn = UI.Text(f, "", UI.TYPE.note, false, C.alert)
	f.warn:SetWidth(width)
	f.warn:SetJustifyH("LEFT")
	f.rows = {}
	f.bar = not plan and FootBar(f) or nil
	function f:Refresh()
		local mine = Keys.Mine()
		local lit, state = Lit(plan), State()
		local laid = state == "shy"
		local list = lit == "shy" and Moves(mine) or EMPTY
		local safe
		if lit == "off" then
			safe = laid and "Everything on page 3 goes back where it was." or "Nothing changes. Your gamepad buttons stay as they are."
		elseif #list == 0 then
			safe = laid and "Anything of yours that was in the way is on page 3." or "Nothing of yours is in the way."
		else
			safe = "Nothing of yours is lost. Each comes back if you put your gamepad back."
		end
		self.safe:SetText(safe)
		local y = math.max(L.tick, math.ceil(self.safe:GetStringHeight())) + L.gap
		-- The game limits how many macros you can have. Too few left means it can't be set up.
		local space = mine and lit == "shy" and not laid and Keys.Space(mine.addon, mine.jobs, mine.opts, "pad")
		local block = space and space.short > 0 and ("There's no room for %d of your gamepad's macros. Delete %d you don't use."):format(space.short, space.short) or nil
		self.warn:SetText(block or "")
		self.warn:ClearAllPoints()
		self.warn:SetPoint("TOPLEFT", 0, -y)
		if block then y = y + math.ceil(self.warn:GetStringHeight()) + L.gap end
		for i, entry in ipairs(list) do
			local row = self.rows[i]
			if not row then
				row = ListRow(self)
				self.rows[i] = row
				if Shy.HubTurn then Shy.HubTurn() end
			end
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:SetWidth(width)
			row.plate:Set(entry.key)
			local held = entry.held or EMPTY
			Unloaded(held[1], held[2])
			row.icon:SetTexture(entry.icon or (held[1] == "item" and C_Item.GetItemIconByID(held[2])) or ICON)
			row.name:SetText(entry.name)
			row.goes:SetText(Goes(entry))
			row:Show()
			y = y + L.row
		end
		for i = #list + 1, #self.rows do self.rows[i]:Hide() end
		if self.bar then
			local want = Pending()
			self.bar.go:SetLabel(want == "off" and SAY.back or want == "new" and SAY.update or SAY.set)
			self.bar.go:SetUsable(block == nil, block)
			if self.foot then
				self.foot(want and self.bar or nil)
			else
				self.bar:SetShown(want ~= nil)
				if want then
					self.bar:ClearAllPoints()
					self.bar:SetPoint("TOPLEFT", 0, -(y + L.gap))
					self.bar:SetPoint("RIGHT")
					y = y + L.gap + PADVIEW.bar.tall
				end
			end
		end
		self:SetSize(width, math.max(1, y))
	end
	f:Refresh()
	return f
end

---------------------------------------------------------------------------
-- The small gamepad picture
---------------------------------------------------------------------------

-- held: the triggers to light, like { "PADLTRIGGER" }. Leave it out to light the left stick, which moves you.
--   f:Draw()   call it when the gamepad style may have changed
--   f:Held()   the lit triggers' names on your gamepad: "LT", "L2 + R2"
function ns.MiniPad(parent, held)
	local M = PADVIEW.mini
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(M.wide, M.tall)
	local shell = CreateFrame("Frame", nil, f)   -- drawn over the triggers to hide their lower edge
	shell:SetAllPoints()
	shell:SetFrameLevel(f:GetFrameLevel() + 3)
	-- x and y are from the middle of the shell.
	local function Art(on, name, sub, color, alpha, wide, tall, x, y)
		local t = on:CreateTexture(nil, "ARTWORK", nil, sub)
		UI.Mipped(t, Shy.MEDIA .. name)
		t:SetSize(wide, tall)
		t:SetPoint("CENTER", f, "TOP", x, y - M.middle)
		Theme.Tint(t, color, alpha)
		return t
	end
	local canvas = M.canvas * M.unit
	Art(shell, "PadBody", 1, C.bgHot, 1, canvas, canvas / 2, 0, 0)
	Art(shell, "PadBodyShine", 2, M.light, M.shine, canvas, canvas / 2, 0, 0)
	Art(shell, "PadBodyShade", 3, M.dark, M.shade, canvas, canvas / 2, 0, 0)
	Art(shell, "PadBodyRim", 4, Theme.skin.metal, 1, canvas, canvas / 2, 0, 0)
	local function Stick(at)
		local x, y = at[1] * M.unit, at[2] * M.unit
		Art(shell, "PadThumb", 5, C.bg, 1, M.stick, M.stick, x, y)
		Art(shell, "PadThumbShine", 6, M.light, M.gloss, M.stick, M.stick, x, y)
		return Art(shell, "PadThumbRim", 7, Theme.skin.metal, 1, M.stick, M.stick, x, y)
	end
	f.stick = Stick(M.left)
	if not held then Theme.Tint(f.stick, Theme.Accent, 1) end
	Stick(M.right)
	local lit = {}
	for _, key in ipairs(held or EMPTY) do lit[key] = true end
	f.glyphs = {}
	local function Glyph(on, key, size, x, y)
		local g = UI.PadGlyph(on, size)
		g.key, g.x, g.y = key, M.wide / 2 + x, y - M.middle
		f.glyphs[#f.glyphs + 1] = g
	end
	Glyph(f, "PADLTRIGGER", M.trigger, -M.triggerAt, M.middle - M.trigger / 2)
	Glyph(f, "PADRTRIGGER", M.trigger, M.triggerAt, M.middle - M.trigger / 2)
	Glyph(shell, "DIRPAD", M.dpad, M.dpadAt[1] * M.unit, M.dpadAt[2] * M.unit)
	for _, at in ipairs({ { "PAD3", -1, 0 }, { "PAD4", 0, 1 }, { "PAD2", 1, 0 }, { "PAD1", 0, -1 } }) do
		Glyph(shell, at[1], M.face, M.faceAt[1] * M.unit + at[2] * M.spread, M.faceAt[2] * M.unit + at[3] * M.spread)
	end
	function f:Draw()
		local style = UI.PadStyle()
		if self.style == style then return end
		self.style = style
		for _, g in ipairs(self.glyphs) do
			g:Set(g.key)
			local per = UI.Per(g)
			local w, h = g:GetSize()
			g:ClearAllPoints()
			g:SetPoint("TOPLEFT", UI.Px(g.x - w / 2, per), UI.Px(g.y + h / 2, per))
			if lit[g.key] then
				Theme.Tint(g.face, C.fill, 1)
				Theme.Tint(g.rim, Theme.Accent, 1)
				Theme.Ink(g.word, C.onFill)
			elseif held and (g.key == "PADLTRIGGER" or g.key == "PADRTRIGGER") then
				g:SetAlpha(M.rest)
			end
		end
	end
	function f:Held()
		local words = {}
		for _, g in ipairs(self.glyphs) do
			if lit[g.key] then words[#words + 1] = g.word:GetText() end
		end
		return table.concat(words, " + ")
	end
	f:Draw()
	return f
end

-- Used by later files.
ns.PADVIEW, ns.PAD_SAY = PADVIEW, SAY
