-- Shy.UI's menus: UI.Menu, its rows, flyouts, secure rows and keys, the writers (UI.ContextMenu,
-- UI.DropMenu and their entries) and the housing every menu wears.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, abs, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.abs, math.floor, math.max, math.min
local PAD, PressLook, Sound = P.PAD, P.PressLook, P.Sound

-- UI.Menu: the one list every dropdown, picker and context menu opens.
--
--   UI.Menu(owner, items, opts)   -- opens at `owner`; called again by the same owner, it closes
--   UI.CloseMenu()                -- also closed by a click elsewhere, Esc, or the owner hiding
--   UI.MenuOwner()                -- owner of the open menu, or nil
--
-- A menu holds actions and choices only: never a line of help or a row that only says something. What a row does
-- that can't be seen goes in its tip; a fact about the list goes in the title's line; how the mouse and keys work
-- goes in a legend (UI.KeyLegend). An empty list says so in one greyed row.
--
-- `items` is a list, or a function returning one (called each time it opens):
--   { text = "Bank", click = function(item, owner) end }
--       detail = "1 free"       dim text at the row's right
--       detailColor = { r, g, b }   the detail in a meaning color instead (C.alert: something you wait on)
--       sub = "Rogue, 24"       second, dimmer line
--       icon = file             on the left. A list of files is layered; { file, color } tints one,
--                               { atlas = name } uses an atlas, { coords = { l, r, t, b } } crops.
--                               iconText is written over it (initials)
--       color = { r, g, b }     text color; iconText takes it too
--       font = file             text font (a list of fonts)
--       on = true               on (may be a function). With keep: an on/off row, the family's switch at its right
--                               end, flipped by a click on the row, the menu staying. Without: the one picked of
--                               several, a tick on the rail
--       disabled = true
--       info = true             takes no click of its own: a slider row, a choice row (their parts take it)
--       keep = true             the menu stays open after the click
--       tip = "..."             hover text beside the menu
--       enter = function(item, row)   the mouse came onto the row (a pick shown before it is made)
--       items = { ... }         a submenu: it flies out beside the row as the mouse comes onto it (or a click)
--       secure = { ... }        see "Secure rows"
--   { heading = "ShyBags" }
--   { divider = true }
-- `opts`:
--   width    minimum width (it grows to fit its text)
--   fit      true: at least as wide as its owner
--   side     "below" (default; flips above without room), "above", "right", "cursor"
--   align    "RIGHT": right edges aligned. "CENTER": centered over or under it (a list at a piece's foot)
--   join     true: its outline merges with the owner's (a UI.Press button)
--   at       frame to anchor to instead of the owner
--   from     the part of `at` it drops from (a split button's caret): it hangs flush, an accent tab on its edge
--            under that part, so the two read as one
--   rows     rows shown before it scrolls (20)
--   font     font object for the rows (UI.NameFont(11))
--   icon     icon slot size (16); `art`: drawn icon size (the same)
--   foot     a last line under a rule; a function returns left text, right text
--   keepOn   "RightButton": presses of that button elsewhere don't close it
--   refill   true: opened again by its owner, it fills again where it stands instead of closing (a list
--            that follows what you type)
--   onShow, onHide   function(owner)
--   padBack  a game's frame the gamepad goes back to as the menu closes, unless the pick opened another (a chat
--            window: the game's own chat menu does the same; UI.PadFocus)
-- From the keyboard (a field that keeps the focus while its list is open):
--   UI.MenuStep(step)   lights the next row down (1) or up (-1), past headings, dividers and greyed rows,
--                       round at the ends; returns its item
--   UI.MenuTake()       clicks the lit row; false when none is lit

-- The glyphs a menu row wears on its rail (MenuGlyphs: 32px cells, eight across, drawn for a row's
-- 16 units at two texels a unit; this list is the sheet's cells, in their order).
--   UI.MenuGlyph(name, color)   the glyph as an entry's icon (entry:SetIcon): one layer, cropped, in a color
UI.MENU_GLYPHS = { "route", "group", "log", "guide", "shows", "errands", "options", "window",
	"point", "done", "skip", "back", "later", "link", "track", "share",
	"help", "abandon", "first", "hide", "lock", "size", "center", "reset", "info", "sword", "sum", "clock",
	"heal", "action" }
local MENU_CELL, MENU_ACROSS = {}, 8
for index, name in ipairs(UI.MENU_GLYPHS) do MENU_CELL[name] = index - 1 end
local MENU_ROWS = math.ceil(#UI.MENU_GLYPHS / MENU_ACROSS)

function UI.MenuGlyph(name, color)
	local cell = MENU_CELL[name] or MENU_CELL.log
	local col, row = cell % MENU_ACROSS, math.floor(cell / MENU_ACROSS)
	return { { Shy.MEDIA .. "MenuGlyphs", color or C.dim,
		coords = { col / MENU_ACROSS, (col + 1) / MENU_ACROSS, row / MENU_ROWS, (row + 1) / MENU_ROWS } } }
end

local MENU = {
	pad = 3,                          -- inside the edge
	row = 20, tall = 32,              -- row height; with a sub line
	head = 18, rule = 11,             -- section heading; divider
	icon = 16, inset = 8, gap = 7,    -- icon size; padding at a row's ends; between its parts
	-- tail, the right inset (set under the table): everything at a menu's right ends this far inside its edge, as
	-- seen: a switch, a slider, a caret, a tool's glyph, the header's value, a row's value or detail. caretPad and
	-- toolPad are the clear margin inside the caret's art and between a tool's edge and what is drawn of its glyph.
	caretPad = 3, toolPad = 2,
	check = 10,                       -- the tick of a picked row
	more = 10,                        -- the caret of a row that opens a flyout
	faceSize = 13,                    -- a row in a font of its own (a list of fonts)
	rows = 20, min = 120, max = 440,  -- rows a level shows before its list scrolls; a menu's least and most width
	share = 2 / 3,                    -- the most of the screen's height a level takes
	fade = UI.MOTION.quick,           -- fade-in seconds
	edge = 2,                         -- outline: a black line, then a steel one
	tab = 3,                          -- the accent tab under the part a menu drops from (opts.from)
	rail = 22,                        -- dark rail down the left for icons and ticks (wider for bigger icons)
	foot = 20,                        -- the foot line of a list (opts.foot)
	strip = 24, tool = 18,            -- the foot strip that holds tools; a tool's square button
	header = 24, headerTall = 42,     -- the header block: a name alone; with a picture or a second line
	portrait = 28,                    -- a header's picture (a glyph keeps the rows' icon size)
	nameY = 5,                       -- a header's name and second line, each this far from the block's edge
	dark = 0.38,                      -- how dark the rail, the header and the foot are over the panel
	primary = 0.16,                   -- the accent wash a main action wears at rest
	over = 0.20, overPicked = 0.30,   -- the accent wash under the mouse; on a picked row
	picked = 0.12,                    -- the wash a picked row wears at rest
	armed = 0.26,                     -- the warning wash of a confirm row waiting for its second click
	drain = 2,                        -- height of the line that shows how long a confirm row still waits
	seg = 7, segGap = 2,              -- a choice row: room at each end of a segment; between two segments or tools
	typed = 1,                        -- seconds after a typed letter before the next one starts a new word
	rowMost = 100,                    -- a right-clicked owner this tall at most is a row: the menu hangs from it
	still = 0.1,                     -- seconds a mouse that stopped on its way to an open flyout keeps it open
	aimStep = 4,                      -- screen pixels the mouse moves between two readings of where it is heading
	aimSlope = 3,                     -- most it may move up or down for each pixel it moves toward the flyout
	open = 0.10,                      -- the wash of a row whose flyout is open, when the mouse is not on it
	margin = 6,                       -- space kept between a menu and the screen's edge
	off = 3,                          -- space between a menu and an owner it stays clear of (opts.clear, opts.row)
	grow = 6,                         -- how far toward its row a menu starts as it grows out of it (opts.row)
	confirm = 3,                      -- seconds a confirm row waits for its second click
	slider = 110,                     -- width of a slider row's slider
	caret = 14,                       -- room a flyout row's caret takes at its right end
	sliders = {},                     -- slider rows' sliders, by label and range: made once, used by every menu
	none = {},                        -- an empty list
	PLACES = { "row", "at", "from" }, -- the options that name something on the screen (checked as a menu is asked for)
}
-- (As far in from a row's right end as a row without a rail starts its words at the left.)
MENU.tail = MENU.edge + MENU.inset

-- A row value that may be a function of its item (a live detail or second line).
function MENU.Say(value, item)
	if type(value) == "function" then return value(item) end
	return value
end

-- A row's hover, at its right: its words under the row's name, or a hover's whole content (a table: Shy.Hover.Show).
function MENU.Tip(row, item, tip)
	if type(tip) == "table" then
		Shy.Hover.Show(row, tip, { side = "RIGHT", keep = false })
	else
		UI.Tip(row, item.text or "", tip, { side = "RIGHT" })
	end
end

-- Where a list in columns starts each new column: breaks[index] = true. With headings, a column starts at the
-- heading that leaves the columns nearest to equal height. Without headings, the rows are split in equal counts.
function MENU.Breaks(items, cols, Tall)
	local total, at, heads = 0, {}, {}
	for index, item in ipairs(items) do
		at[index] = total
		if item.heading and index > 1 then heads[#heads + 1] = index end
		total = total + Tall(item)
	end
	local breaks = {}
	if #heads == 0 then
		local per = math.ceil(#items / cols)
		for index = per + 1, #items, per do breaks[index] = true end
		return breaks
	end
	local last = 1
	for k = 1, cols - 1 do
		local want, best = total * k / cols, nil
		for _, index in ipairs(heads) do
			if index > last and (not best or abs(at[index] - want) < abs(at[best] - want)) then best = index end
		end
		if best then breaks[best], last = true, best end
	end
	return breaks
end

-- Places the rows of a list in columns, each `wide` across, and draws a rail down the left of every column after
-- the first (the housing draws the first column's). The rails run from under the header block to the foot.
function MENU.Spread(m, wide)
	local cols, rail = m.columns or 1, m.railWidth or MENU.rail
	local top, foot = MENU.edge + (m.headTall or 0), MENU.edge + (m.footTall or 0)
	m.colRails = m.colRails or {}
	for k = 1, max(cols - 1, #m.colRails) do
		local strip = m.colRails[k]
		local used = k < cols and rail > 0
		if used and not strip then
			strip = m:CreateTexture(nil, "BACKGROUND", nil, -5)
			strip:SetColorTexture(0, 0, 0, MENU.dark)
			strip.rule = m:CreateTexture(nil, "BACKGROUND", nil, -4)
			strip.rule:SetWidth(1)
			Theme.Paint(strip.rule, C.border, 1)
			m.colRails[k] = strip
		end
		if strip then
			strip:SetShown(used)
			strip.rule:SetShown(used)
			if used then
				strip:ClearAllPoints()
				strip:SetPoint("TOPLEFT", MENU.edge + k * wide, -top)
				strip:SetPoint("BOTTOMLEFT", MENU.edge + k * wide, foot)
				strip:SetWidth(rail)
				strip.rule:ClearAllPoints()
				strip.rule:SetPoint("TOPLEFT", strip, "TOPLEFT", -1, 0)
				strip.rule:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", -1, 0)
			end
		end
	end
	if cols == 1 then return end
	for _, row in ipairs(m.rows) do
		if row:IsShown() then
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", (row.col or 0) * wide, -row.y)
			row:SetWidth(wide)
		end
	end
end

-- The slider of a slider row (root:CreateSlider). Made once for a label and range, then given the row's get and
-- set each time a menu shows it. The slider keeps no room for its value: the row writes the value at its own right
-- end, in slider.says units of room (the widest value's width).
function MENU.Slider(item)
	local spec = item.slider
	local key = table.concat({ item.text or "", spec.min, spec.max, spec.step }, "|")
	local slider = MENU.sliders[key]
	if not slider then
		local hold = {}
		slider = UI.Slider(UIParent, "", spec.min, spec.max, spec.step,
			function() return hold.get() end, function(value) hold.set(value) end,
			{ bare = true, says = 0, width = MENU.slider, format = spec.format, wheel = false })
		slider.hold = hold
		-- (Its value stands in a column of its own before the groove, inside the slider's frame.)
		slider.says = UI.SliderSays(spec.min, spec.max, spec.step, spec.format)
		slider:SetSays(slider.says)
		-- The row it stands on wears the one hover while the mouse is on the slider: the row takes no mouse itself.
		local function Light(over)
			return function()
				local row = slider.row
				if row and row.widget == slider and row:IsShown() then
					row.over = over
					MENU.RowLook(row)
				end
			end
		end
		slider.slider:HookScript("OnEnter", Light(true))
		slider.slider:HookScript("OnLeave", Light(false))
		MENU.sliders[key] = slider
	end
	slider.hold.get, slider.hold.set = spec.get, spec.set
	return slider
end

-- An on/off row: one that keeps the menu open and says whether it is on. A pick of one of several closes the menu
-- and keeps its tick on the rail.
function MENU.Switched(item)
	return item.keep == true and item.on ~= nil and not (item.choice or item.slider or item.items or item.tool)
end

-- The switch of an on/off row: the row's own, made the first time, showing the row's item. It takes no click: a
-- click anywhere on the row flips it, and the row stays.
function MENU.Switch(row)
	local switch = row.switch
	if not switch then
		local function On()
			local item = row.item
			local on = item and item.on
			if type(on) == "function" then on = on(item) end
			return on and true or false
		end
		-- (A greyed row's switch is dimmed: it reads as locked.)
		local function Enabled() return not (row.item and row.item.disabled) end
		switch = UI.Switch(row.body, "", On, function() end, { enabled = Enabled })
		switch:EnableMouse(false)
		row.switch = switch
	end
	switch:Show()
	return switch
end

-- Hides the slider a row held, unless another row has taken it since.
function MENU.Release(row)
	local widget = row.widget
	row.widget = nil
	if widget and widget:GetParent() == row.body then widget:Hide() end
end

-- Sorts a level's items by where they are drawn. The title that leads the list is the header block. Items marked
-- as tools are the buttons of the foot strip. The rest are rows. A divider or a section heading with no row left
-- under it is dropped, and a heading replaces a divider straight above it (a section heading draws its own rule).
-- The list itself is not changed. Returns the rows, the title (or nil) and the tools; each table is the level's
-- own and is filled again on the next call.
function MENU.Flow(m, items)
	local flow, tools = m.flow or {}, m.toolItems or {}
	m.flow, m.toolItems = flow, tools
	wipe(flow)
	wipe(tools)
	local title
	for _, item in ipairs(items) do
		local last = flow[#flow]
		if item.tool then
			tools[#tools + 1] = item
		elseif item.heading and not item.section and not title and not last then
			title = item
		elseif item.divider then
			if last and not last.divider and not last.section then flow[#flow + 1] = item end
		else
			-- (Only the title that leads the list is the header. A title further down heads a group of rows, so
			-- it is drawn as a section: a rule with its name.)
			if item.heading and not item.section and (title or last) then item.section = true end
			if item.heading then
				while last and (last.divider or last.section) do
					flow[#flow] = nil
					last = flow[#flow]
				end
			end
			flow[#flow + 1] = item
		end
	end
	while flow[#flow] and (flow[#flow].divider or flow[#flow].section) do flow[#flow] = nil end
	-- A menu with tools and no row of its own: the tools are written as rows, each with its glyph and its words.
	-- A foot strip under a bare title reads as a row that lost its button.
	local rows = 0
	for _, item in ipairs(flow) do
		if not (item.heading or item.divider) then rows = rows + 1 end
	end
	if rows == 0 and #tools > 0 then
		wipe(flow)
		for index, item in ipairs(tools) do
			item.icon = item.icon or UI.MenuGlyph(item.glyph, C.dim)
			flow[index] = item
		end
		wipe(tools)
	end
	m.title = title
	return flow, title, tools
end

local menu   -- the one menu frame, created on first use (its flyouts hang from it: menu.child, and theirs)
local Fly = {}   -- flyouts (after MenuBuild)

-- The keyboard while a menu is open. Esc closes the menu and not the window under it. The up and down arrows are
-- the menu's. Once one has lit a row, so are Left, Right, Enter and letters (MENU.Key). Every other key goes on to
-- the game: with no row lit, Enter still opens chat and letters still move you. Key propagation can't be changed
-- in combat, so this frame hides there: Esc then closes the window, and the menu with it.
local menuKeys = CreateFrame("Frame", nil, UIParent)
menuKeys:SetSize(1, 1)
menuKeys:SetPoint("TOPLEFT")
menuKeys:Hide()
menuKeys:EnableKeyboard(true)
menuKeys:EnableGamePadButton(true)
-- A pad outside the game's gamepad mode: d-pad and left stick move, A runs the lit row, B is Esc. (In its gamepad
-- mode the game's own navigation has the pad: UI.PadShow.)
MENU.Pad = { PADDUP = "UP", PADDDOWN = "DOWN", PADDLEFT = "LEFT", PADDRIGHT = "RIGHT", PAD1 = "ENTER", PAD2 = "ESCAPE",
	PADLSTICKUP = "UP", PADLSTICKDOWN = "DOWN", PADLSTICKLEFT = "LEFT", PADLSTICKRIGHT = "RIGHT" }
menuKeys:SetScript("OnKeyDown", function(self, key)
	key = MENU.Pad[key] or key
	local taken = key == "ESCAPE" or MENU.Key(key)
	self:SetPropagateKeyboardInput(not taken)
	if key == "ESCAPE" then UI.CloseMenu() end
end)
menuKeys:SetScript("OnGamePadButtonDown", menuKeys:GetScript("OnKeyDown"))
menuKeys:RegisterEvent("PLAYER_REGEN_DISABLED")
menuKeys:SetScript("OnEvent", function(self) self:Hide() end)
-- (In gamepad mode the pad's buttons are the game's navigation's, never this frame's.)
menuKeys:SetScript("OnShow", function(self) self:EnableGamePadButton(not UI.PadOn()) end)

local function IsOn(item)
	local on = item.on
	if type(on) == "function" then on = on(item) end
	return on and true or false
end

-- The value a row shows at its right end: its own (a string, or a function of the item), else the choice that
-- is on among the radios of its flyout. nil: none.
function MENU.Value(item)
	local value = MENU.Say(item.value, item)
	if value ~= nil then return value end
	local list = item.items
	if type(list) ~= "table" or item.later then return nil end
	for _, each in ipairs(list) do
		if each.text and each.on ~= nil and not each.keep and IsOn(each) then return each.text end
	end
	return nil
end

-- A row's look for its state.
--   Hover: a lifted fill and an accent wash fading to the right. Pressed: dark, content shifted one unit.
--   Picked (one of several): its stretch of the left line lit, a fainter wash, and a tick on the rail.
--   On or off (a row that keeps the menu open): the family's switch at its right end (UI.Switch), as Settings has it.
--   A main action (item.primary): a standing wash and full-strength words.
--   A confirm row waiting for its second click: the warning color's wash, and a line that shrinks as the wait runs out.
local function MenuRowLook(row)
	local item = row.item
	local live = not item.disabled
	-- The hover band is on one row of a level: the row under the mouse, or the row the keys lit. A row whose
	-- flyout is open has a fainter wash and no band (`open`), unless the mouse is on it.
	local opened = row.level.opened == row
	local over, down = (row.over or (row.lit and not opened)) and live, row.down and live
	local open = opened and not over and live
	local armed = item.armed ~= nil
	-- (A look's own rows, its `menu`: its light under the mouse, its boxes and ticks, its words. MENU.Worn.)
	local W = row.level.wears
	if W then return MENU.Worn(row, W, live, over, armed) end
	row.fill:SetShown(over)
	if down then Theme.Paint(row.fill, C.pressed, 1) else Theme.Paint(row.fill, C.bgHot, 1) end
	-- (A switch says on or off itself: its row wears no wash for it, at rest or under the mouse. Every other kind
	-- of row has the one hover: MENU.over, a picked one's a little stronger.)
	local picked = row.on and not row.ticks
	local wash = (armed and MENU.armed) or (down and 0) or (over and picked and MENU.overPicked) or (over and MENU.over)
		or (open and MENU.open) or (picked and MENU.picked) or (row.primary and MENU.primary) or 0
	row.wash:SetShown(wash > 0)
	if wash > 0 then
		-- (A danger row's wash is the warning color under the mouse too.)
		local r, g, b
		if armed or item.danger then r, g, b = C.bad[1], C.bad[2], C.bad[3] else r, g, b = Theme.Accent() end
		Shy.Gradient(row.wash, "HORIZONTAL", r, g, b, wash, r, g, b, 0)
	end
	row.light:SetShown(row.on and not row.ticks)
	row.check:SetShown(row.on and not row.ticks)
	if row.ticks and row.switch then row.switch:Refresh() end
	row.drain:SetShown(armed)
	row.more:SetShown(item.items ~= nil)
	row.body:SetAlpha(live and 1 or 0.36)
	if live and not item.heading then row.text:SetAlpha((over or open or row.on or row.primary) and 1 or 0.84) end
	-- (The content shifts on a press. It is placed only when that changes.)
	local step = down and 1 or 0
	if step ~= row.step then
		row.step = step
		row.body:SetPoint("TOPLEFT", step, -step)
		row.body:SetPoint("BOTTOMRIGHT", step, -step)
	end
end
MENU.RowLook = MenuRowLook

-- A row's tick and its flyout's caret, the family's.
function MENU.Marks(row)
	local check, more = row.check, row.more
	UI.Mipped(check, Shy.MEDIA .. "GlyphCheck")
	check:SetTexCoord(0, 1, 0, 1)
	check:SetSize(MENU.check, MENU.check)
	Theme.Tint(check, Theme.light)
	UI.Mipped(more, Shy.MEDIA .. "GlyphCaret")
	more:SetSize(MENU.more, MENU.more)
	more:ClearAllPoints()
	more:SetPoint("RIGHT", -(MENU.tail - MENU.caretPad), 0)
	more:SetRotation(math.pi / 2)
	Theme.Tint(more, C.dim)
end

-- A look's own rows (the look's `menu`, W). Its light under the mouse is `over`, added over the whole row. A row that
-- is on or off (SQUARE) or one picked of several (ROUND) has the look's box on the rail and its tick while on,
-- laid by W.Tick. A flyout's row has `more` at its right end. Words are whole, or the look's grey out of use:
-- nothing is faded and nothing sinks. A confirm row that waits keeps the family's warning wash.
-- Whether a row has a box there: it says on or off, and holds no control of its own.
function MENU.Boxes(item)
	return item.on ~= nil and not (item.choice or item.slider or item.items or item.tool)
end
-- As a row is laid out: its box, and the look's art on its marks the first time.
function MENU.Wore(row, W, rail)
	local stated = row.stated
	if stated and not row.box then row.box = row.body:CreateTexture(nil, "ARTWORK", nil, -1) end
	if row.box then row.box:SetShown(stated) end
	if stated then
		local round = not row.ticks
		if row.wore ~= W or row.round ~= round then
			row.round = round
			W.Tick(row.box, row.check, round)
			Theme.Tint(row.check, 1, 1, 1, 1)
		end
		row.box:ClearAllPoints()
		row.box:SetPoint("CENTER", row.body, "LEFT", rail / 2, 0)
	end
	if row.wore == W then return end
	row.wore = W
	local more = row.more
	more:SetTexture(W.more.file)
	more:SetRotation(0)
	more:SetSize(W.more.size, W.more.size)
	more:ClearAllPoints()
	more:SetPoint("RIGHT")
	Theme.Tint(more, 1, 1, 1, 1)
end
-- Back in the family's.
function MENU.Unworn(row)
	row.wore, row.round = nil, nil
	if row.box then row.box:Hide() end
	if row.glow then row.glow:Hide() end
	MENU.Marks(row)
end
-- For its state (MenuRowLook's, in the look's dress).
function MENU.Worn(row, W, live, over, armed)
	local item = row.item
	row.fill:Hide()
	row.light:Hide()
	row.wash:SetShown(armed)
	if armed then
		local bad = C.bad
		Shy.Gradient(row.wash, "HORIZONTAL", bad[1], bad[2], bad[3], MENU.armed, bad[1], bad[2], bad[3], 0)
	end
	local glow = row.glow
	if over and not glow then
		glow = row:CreateTexture(nil, "BACKGROUND", nil, 2)
		glow:SetAllPoints()
		glow:SetBlendMode("ADD")
		row.glow = glow
	end
	if glow then
		if over and row.glowFile ~= W.over then
			row.glowFile = W.over
			glow:SetTexture(W.over)
		end
		glow:SetShown(over and true or false)
	end
	row.check:SetShown(row.on and row.stated or false)
	row.drain:SetShown(armed)
	row.more:SetShown(item.items ~= nil)
	row.body:SetAlpha(1)
	-- (Words out of use are the look's grey. Words in a color of their own keep it.)
	local ink = (item.heading or item.color or armed) and "own" or (live and "text" or "off")
	if ink ~= row.inked then
		row.inked = ink
		if ink ~= "own" then Theme.Ink(row.text, W.inks[ink]) end
	end
	if row.step ~= 0 then
		row.step = 0
		row.body:SetPoint("TOPLEFT", 0, 0)
		row.body:SetPoint("BOTTOMRIGHT", 0, 0)
	end
end

-- Shows what a click changed in a level that stays open, without laying it out again. Only what can change is
-- looked at: each row's tick, each segment and tool, and the words that are functions (a live detail: "3 of 7").
-- A row whose state and words are the same gets no call at all.
-- Returns false when the level must be laid out again: its list is written anew each time (a function), a
-- picture or the header is a function (m.whole), or live words no longer fit where they were laid.
function MENU.Repaint(m)
	if m.whole or type(m.source) == "function" then return false end
	for _, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		if not (item.heading or item.divider) then
			if row.live then
				local sub, value, detail = MENU.Say(item.sub, item), MENU.Value(item), MENU.Say(item.detail, item)
				if not (MENU.Resay(row.sub, sub, row.saidSub) and MENU.Resay(row.value, value, row.saidValue, row.roomValue)
					and MENU.Resay(row.detail, detail, row.saidDetail, row.roomDetail)) then
					return false
				end
				row.saidSub, row.saidValue, row.saidDetail = sub, value, detail
			end
			local on = IsOn(item)
			if on ~= row.on then
				row.on = on
				MenuRowLook(row)
			end
			if item.choice then
				for _, seg in ipairs(row.segs) do
					local now = seg:IsShown() and seg.option.on ~= nil and IsOn(seg.option)
					if seg:IsShown() and now ~= seg.on then
						seg.on = now
						MENU.SegmentLook(seg)
					end
				end
			end
		end
	end
	for _, b in ipairs(m.tools or MENU.none) do
		local now = b:IsShown() and b.item.on ~= nil and IsOn(b.item)
		if b:IsShown() and now ~= b.on then
			b.on = now
			MENU.ToolLook(b)
		end
	end
	local title = m.title
	if title and type(title.value) == "function" then
		local value = title.value(title)
		if not MENU.Resay(m.head.value, value, m.saidHead) then return false end
		m.saidHead = value
	end
	return true
end

-- After a click that keeps the menu open (a checkbox, a segment, a tool): shows what changed in its level and in
-- every level it flew out of (a row there may count what was ticked). A level is laid out again only when
-- MENU.Repaint can't show the change.
function MENU.Again(m)
	local level = m
	while level and level:IsShown() do
		if not MENU.Repaint(level) then
			if level == m then Fly.Shut(level) end
			level:Fill()
			MENU.Under(level)
		end
		level = level.parent
	end
end

-- A level was laid out again under a mouse that did not move. The game sends no OnEnter then, so the row under the
-- mouse is found here and given its hover band back.
function MENU.Under(m)
	for _, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		if not (item.heading or item.divider or item.info) and row:IsMouseOver() then
			row.over = true
			MenuRowLook(row)
			break
		end
	end
end

local function MenuRow(m, index)
	local row = m.rows[index]
	if row then return row end
	row = CreateFrame("Button", nil, m.area.content)
	row.level, row.index = m, index
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")   -- the right button only on rows that ask for it (SetRightClick)
	row.fill = row:CreateTexture(nil, "BACKGROUND")
	row.fill:SetAllPoints()
	row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	row.light = row:CreateTexture(nil, "BORDER")
	row.light:SetPoint("TOPLEFT", 0, -3)
	row.light:SetPoint("BOTTOMLEFT", 0, 3)
	row.light:SetWidth(2)
	Theme.Paint(row.light, Theme.light)
	-- The row's content is on its own frame, which shifts on a press.
	local body = CreateFrame("Frame", nil, row)
	row.body = body
	row.rule = UI.MenuRule(body)
	row.art = {}
	row.iconText = body:CreateFontString(nil, "OVERLAY")
	row.iconText:SetFontObject(UI.NameFont(UI.TYPE.tiny))
	row.iconText:SetShadowColor(0, 0, 0, 0)
	row.text = body:CreateFontString(nil, "OVERLAY")
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	Theme.Wear(row.text)
	row.sub = UI.Words(body, UI.NameFont(UI.TYPE.small), nil, { wrap = false })
	Theme.Ink(row.sub, C.dim)
	row.detail = UI.Words(body, UI.TYPE.detail, nil, { justify = "RIGHT" })
	-- The row's value (its current choice), at its right end, brighter than a detail.
	row.value = UI.Words(body, UI.TYPE.detail, C.text, { justify = "RIGHT", wrap = false })
	-- A heading's context, at its right end (what the menu belongs to: see Tidy).
	row.context = UI.Words(body, UI.NameFont(UI.TYPE.tiny), C.dim, { justify = "RIGHT", wrap = false })
	row.check = body:CreateTexture(nil, "ARTWORK")
	-- The line under a confirm row that shrinks as its wait runs out (MENU.Drain).
	row.drain = row:CreateTexture(nil, "BORDER")
	row.drain:SetPoint("BOTTOMLEFT")
	row.drain:SetHeight(MENU.drain)
	Theme.Paint(row.drain, C.bad, 1)
	row.segs = {}   -- a choice row's segments (MENU.Segments)

	row:SetScript("OnEnter", function(self)
		self.over = true
		local m = self.level
		-- The mouse takes over from the keyboard: its row is the lit one's place, and the keys follow this level.
		MENU.focus = m
		local lit = m.lit and m.rows[m.lit]
		if lit and lit ~= self then
			m.lit, lit.lit = nil, false
			MenuRowLook(lit)
		end
		MenuRowLook(self)
		local item = self.item
		-- (A tooltip may be a function of the item: it is asked as the mouse comes onto the row, never before. Words,
		-- or a hover's whole content: MENU.Tip.)
		local tip = not item.items and MENU.Say(item.tip, item) or nil
		if tip then MENU.Tip(self, item, tip) end
		if item.enter then item.enter(item, self) end
		-- (The gamepad's navigation coming onto it, not the mouse: its flyout waits for A or the way it opens.)
		local at = UI.PadAt()
		if not (at and (at == self or at.widget == self)) then Fly.Toward(m, self) end
	end)
	row:SetScript("OnLeave", function(self)
		self.over, self.down = false, false
		MenuRowLook(self)
		-- The mouse left the row whose flyout is open: the way to that flyout starts at this point (Fly.Intent).
		local m = self.level
		if m.opened == self then m.aimX, m.aimY = GetCursorPosition() end
		local item = self.item
		if item and item.tip then UI.TipHide(self) end
		-- A confirm row waiting for its second click: leaving it cancels, and its own words are back.
		if item and item.armed then
			item.armed, self.level.armed = nil, nil
			if self.level:IsShown() then self.level:Fill() end
		end
	end)
	row:SetScript("OnMouseDown", function(self) self.down = true; MenuRowLook(self) end)
	row:SetScript("OnMouseUp", function(self) self.down = false; MenuRowLook(self) end)
	-- Submenu caret at the right.
	row.more = body:CreateTexture(nil, "ARTWORK")
	MENU.Marks(row)

	row:SetScript("OnClick", function(self, mouseButton)
		PAD.pressed = (PAD.pressed or 0) + 1   -- (for finding faults: UI.PadAudit)
		local item, owner = self.item, menu.owner
		if item.disabled then return end
		if mouseButton == "RightButton" and not item.anyButton then return end
		-- A row with entries of its own flies them out at once (a click doesn't wait, nor put them away).
		if item.items then
			Fly.Open(self.level, self)
			return
		end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		-- A secure row is clicked through the secure button over it. In combat that button is hidden
		-- and the row does nothing.
		if item.secure and not item.click then return end
		-- A confirm row: the first click shows its confirm words, a second click within MENU.confirm runs it.
		if item.confirm and not (item.armed and item.armed > GetTime()) then
			item.armed = GetTime() + MENU.confirm
			self.level.armed = self.index
			self.level:Fill()
			MENU.Under(self.level)
			return
		end
		item.armed, self.level.armed = nil, nil
		if not item.keep then UI.CloseMenu() end
		if item.click then item.click(item, owner, mouseButton or "LeftButton") end
		if item.keep and menu:IsShown() and menu.owner == owner then
			MENU.Again(self.level)
			-- The row under the mouse may say something else now.
			local now = self.item
			local tip = self.over and now and MENU.Say(now.tip, now) or nil
			if tip then
				MENU.Tip(self, now, tip)
			elseif self.over and item.tip then
				UI.TipHide(self)
			end
		end
	end)
	m.rows[index] = row
	return row
end

-- Draws a picture: on a row's rail, in a header block, on a tool. `art` is the holder's list of textures (made on
-- `parent` as they are needed), `x` the picture's middle from the parent's left, `size` its width. An icon is one
-- layer or a list of layers. A layer is a file, { atlas = name }, { file, color }, either with coords = { l, r, t, b }
-- (a crop), or { hover = name, color } (a glyph of Shy.Hover's sheet). { file, { file, color } } is two layers.
-- A color is its numbers or what gives them (Theme.Tint). `glyph`: the size a glyph layer is drawn at instead (a
-- crop or a hover glyph: its art is drawn for the rows' icon size). `trim`: a whole file is cropped of an icon's rim.
function MENU.Art(art, parent, icon, x, size, glyph, trim)
	local second = type(icon) == "table" and icon[2]
	local colored = type(second) == "function" or type(second) == "table" and type(second[1]) == "number"
	local single = type(icon) ~= "table" or icon.atlas ~= nil or icon.coords ~= nil or icon.hover ~= nil
		or (type(icon[1]) ~= "table" and colored)
	local layers = (icon == nil and MENU.none) or (single and { icon }) or icon
	for index, layer in ipairs(layers) do
		local t = art[index]
		if not t then
			t = parent:CreateTexture(nil, "ARTWORK", nil, index)
			art[index] = t
		end
		local file, color, drawn = layer, nil, size
		local set = type(layer) == "table" and layer or MENU.none
		if set ~= MENU.none then file, color = layer[1], layer[2] end
		if set.atlas then
			t:SetAtlas(set.atlas)
		elseif set.hover then
			-- (Shy.Hover's sheet: the glyph's color is the layer's first value.)
			if Shy.Hover then Shy.Hover.Glyph(t, set.hover) end
			color, drawn = layer[1], glyph or size
		else
			UI.Mipped(t, file)
			-- Always set the coords: an atlas shown on this texture earlier leaves its crop behind.
			local crop = set.coords or (trim and UI.ICON_TRIM) or nil
			if crop then t:SetTexCoord(crop[1], crop[2], crop[3], crop[4]) else t:SetTexCoord(0, 1, 0, 1) end
			if set.coords then drawn = glyph or size end
		end
		t:SetSize(drawn, drawn)
		t:ClearAllPoints()
		t:SetPoint("CENTER", parent, "LEFT", x, 0)
		if color then Theme.Tint(t, color) else t:SetVertexColor(1, 1, 1, 1) end
		t:Show()
	end
	for index = #layers + 1, #art do art[index]:Hide() end
end

-- A row's picture and the letters written over it (item.iconText), its middle `x` from the row's left.
local function MenuRowArt(row, item, icon, x, drawn)
	MENU.Art(row.art, row.body, icon, x, drawn)
	row.iconText:SetText(item.iconText or "")
	row.iconText:ClearAllPoints()
	row.iconText:SetPoint("CENTER", row.body, "LEFT", x, 0)
	Theme.Ink(row.iconText, item.color or C.text)
end

-- A font string's width, with a guess by its letters where the engine has none to give yet (a
-- font family not drawn before measures as nothing, and the row would be cut to the menu's least).
local function StringWidth(fs)
	local width = fs:GetStringWidth()
	if (not width or width == 0) then
		local text = fs:GetText()
		-- Generous: the rounded face's capitals and bold letters run near 7.5 at 11 (a guess of 6 cut "Hide Passives").
		if text and text ~= "" then width = #text * 7.5 end
	end
	return width or 0
end

-- Writes words that changed into a string that is already laid out (MENU.Repaint). `old` is what it said. Returns
-- false when the new words don't fit in place: they came or went (the row's other parts are laid beside them), or
-- they are wider.
-- `room`: the width kept for the string (MENU.Room). None: the width of what it said.
function MENU.Resay(fs, new, old, room)
	if new == old then return true end
	if new == nil or old == nil then return false end
	room = room or StringWidth(fs)
	fs:SetText(new)
	return StringWidth(fs) <= room + 0.5
end

-- The width to keep for a string that says `text`. Words that change while the menu is open (`live`: they are a
-- function) get the room of their widest digits, so "11 of 22" turning into "18 of 22" moves nothing beside it.
-- (Words with a color or a picture written into them are measured as they are.)
function MENU.Room(fs, text, live)
	local wide = StringWidth(fs)
	if live and type(text) == "string" and text:find("%d") and not text:find("|", 1, true) then
		fs:SetText((text:gsub("%d", "8")))
		wide = max(wide, StringWidth(fs))
		fs:SetText(text)
	end
	return wide
end

-- A row's words always take a font object. A row once given a font file kept it after the font list, so every
-- later menu showed a font a row.
local menuFaces = { made = 0 }   -- font file -> its object, at a sample's size
local function MenuFace(file)
	local face = menuFaces[file]
	if not face then
		menuFaces.made = menuFaces.made + 1
		face = CreateFont("ShyMenuFace" .. menuFaces.made)
		face:SetFont(file, MENU.faceSize, "")
		menuFaces[file] = face
	end
	return face
end

-- A choice row (root:CreateChoice): its label, and at its right end a few segments side by side. A segment with an
-- `on` is one of a set of choices and shows which is picked: a fill and a lit line under it. One without is an action.
function MENU.SegmentLook(seg)
	local live = not seg.option.disabled
	local lit = (seg.on or seg.over) and live
	seg.fill:SetShown(lit)
	seg.line:SetShown(seg.on == true)
	Theme.Ink(seg.text, lit and C.text or C.dim)
	seg:SetAlpha(live and 1 or 0.36)
end

-- A segment clicked. A choice keeps the menu open and shows the new pick. An action closes the menu unless it
-- asks to stay (keep = true).
function MENU.Pick(seg)
	local option, owner, m = seg.option, menu.owner, seg.row.level
	if option.disabled then return end
	Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	local keep = option.keep == true or (option.keep == nil and option.on ~= nil)
	if not keep then UI.CloseMenu() end
	if option.click then option.click(option, owner) end
	if keep and menu:IsShown() and menu.owner == owner then MENU.Again(m) end
end

function MENU.Segment(row, index)
	local seg = CreateFrame("Button", nil, row.body)
	seg.row = row
	seg.fill = seg:CreateTexture(nil, "BACKGROUND")
	seg.fill:SetAllPoints()
	Theme.Paint(seg.fill, C.bgHot, 1)
	seg.line = seg:CreateTexture(nil, "BORDER")
	seg.line:SetPoint("BOTTOMLEFT")
	seg.line:SetPoint("BOTTOMRIGHT")
	seg.line:SetHeight(1)
	Theme.Paint(seg.line, Theme.light)
	seg.text = UI.Words(seg, UI.NameFont(UI.TYPE.small), C.dim, { justify = "CENTER", wrap = false })
	seg.text:SetPoint("CENTER")
	seg:SetScript("OnEnter", function(self) self.over = true; MENU.SegmentLook(self) end)
	seg:SetScript("OnLeave", function(self) self.over = false; MENU.SegmentLook(self) end)
	seg:SetScript("OnClick", MENU.Pick)
	row.segs[index] = seg
	return seg
end

-- Lays a choice row's segments from the row's right end, `tail` in from it. Returns the width they take.
function MENU.Segments(row, item, tail)
	local options = item.choice or MENU.none
	local x = tail
	for index = #options, 1, -1 do
		local option = options[index]
		local seg = row.segs[index] or MENU.Segment(row, index)
		seg.option, seg.over = option, false
		seg.on = option.on ~= nil and IsOn(option)
		seg.text:SetText(option.text or "")
		local wide = StringWidth(seg.text) + MENU.seg * 2
		seg:ClearAllPoints()
		seg:SetPoint("RIGHT", row.body, "RIGHT", -x, 0)
		seg:SetSize(wide, MENU.row - MENU.segGap * 2)
		MENU.SegmentLook(seg)
		seg:Show()
		x = x + wide + MENU.segGap
	end
	for index = #options + 1, #row.segs do row.segs[index]:Hide() end
	return max(0, x - tail - MENU.segGap)
end

-- The foot strip's tools: square buttons for what belongs to the whole piece or the screen, not to the thing the
-- menu is about (its settings, the screen's lock, Edit Mode). A tool shows its glyph alone. Its name is written at
-- the strip's left while the mouse is on it. A tool that is on (a checkbox) has a lit line under it.
function MENU.ToolLook(b)
	local live = not b.item.disabled
	local lit = (b.over or b.on) and live
	b.fill:SetShown(b.over == true and live)
	b.light:SetShown(b.on == true)
	if b.item.glyph then
		for _, t in ipairs(b.art) do
			if t:IsShown() then Theme.Tint(t, lit and C.text or C.dim) end
		end
	end
	b:SetAlpha(live and 1 or 0.36)
end

-- The words at the left of a level's foot: the tool under the mouse, else the list's own foot text (opts.foot),
-- else what the menu belongs to (the title's context) when the foot holds tools.
function MENU.Says(m)
	local title = m.title
	local context = m.toolItems and #m.toolItems > 0 and title and title.context or nil
	m.footLeft:SetText(m.said or m.footText or context or "")
	Theme.Ink(m.footLeft, m.said and C.text or C.dim)
end

-- A tool clicked: a checkbox tool toggles and the menu stays, any other closes the menu and runs.
function MENU.Use(b)
	local item, owner = b.item, menu.owner
	if item.disabled then return end
	Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	if not item.keep then UI.CloseMenu() end
	if item.click then item.click(item, owner, "LeftButton") end
	if item.keep and menu:IsShown() and menu.owner == owner then MENU.Again(b.level) end
end

function MENU.Tool(m, index)
	local b = CreateFrame("Button", nil, m)
	b.level, b.art = m, {}
	b:SetSize(MENU.tool, MENU.tool)
	b.fill = b:CreateTexture(nil, "BACKGROUND")
	b.fill:SetAllPoints()
	Theme.Paint(b.fill, C.bgHot, 1)
	b.light = b:CreateTexture(nil, "BORDER")
	b.light:SetPoint("BOTTOMLEFT")
	b.light:SetPoint("BOTTOMRIGHT")
	b.light:SetHeight(MENU.drain)
	Theme.Paint(b.light, Theme.light)
	b:SetScript("OnEnter", function(self)
		self.over, m.said = true, self.item.text
		MENU.Says(m)
		MENU.ToolLook(self)
	end)
	b:SetScript("OnLeave", function(self)
		self.over, m.said = false, nil
		MENU.Says(m)
		MENU.ToolLook(self)
	end)
	b:SetScript("OnClick", MENU.Use)
	m.tools[index] = b
	return b
end

-- Lays a level's tools from the strip's right end. Returns the width they take, the strip's padding included.
function MENU.Tools(m, tools)
	m.tools = m.tools or {}
	-- (What is drawn of the last tool's glyph ends at the right inset, under the carets.)
	local x = MENU.edge + MENU.tail - MENU.toolPad
	for index = #tools, 1, -1 do
		local item = tools[index]
		local b = m.tools[index] or MENU.Tool(m, index)
		b.item, b.over = item, false
		b.on = item.on ~= nil and IsOn(item)
		MENU.Art(b.art, b, item.icon or UI.MenuGlyph(item.glyph, C.dim), MENU.tool / 2, MENU.icon)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", -x, MENU.edge + (MENU.strip - MENU.tool) / 2)
		MENU.ToolLook(b)
		b:Show()
		x = x + MENU.tool + MENU.segGap
	end
	for index = #tools + 1, #m.tools do m.tools[index]:Hide() end
	return #tools > 0 and x or 0
end

-- Lays a level's header block: the title that leads its list (MENU.Flow). It names what the menu is about: a
-- picture (title.icon), the name, a second line of facts (title.sub), a value at the right (title.value: a
-- distance, a count). What the menu belongs to (title.context: the piece a row is on) is written at the right too,
-- unless the foot strip says it (`strip`). Called after the rows are laid, so a glyph can stand over their rail.
-- Returns the width the block needs; 0 without a title.

-- Whether an icon is a glyph (a crop of a sheet, or a glyph of Shy.Hover's), not a picture of its own.
function MENU.IsGlyph(icon)
	if type(icon) ~= "table" then return false end
	local first = type(icon[1]) == "table" and icon[1] or icon
	return (first.coords or first.hover) ~= nil
end

-- The header block's height: taller with a picture or a second line. 0 without a title. Keeps the title's icon
-- and second line in m.headIcon and m.headSub for MENU.Header (either may be a function of the title).
function MENU.HeadTall(m, title)
	m.headIcon, m.headSub = nil, nil
	if not title then return 0 end
	local icon, sub = MENU.Say(title.icon, title), MENU.Say(title.sub, title)
	m.headIcon, m.headSub = icon, sub
	return (sub or (icon and not MENU.IsGlyph(icon))) and MENU.headerTall or MENU.header
end

function MENU.Header(m, title, strip)
	local head = m.head
	head:SetShown(title ~= nil)
	m.headBand:SetShown(title ~= nil)
	m.headWash:SetShown(title ~= nil)
	head.item = title
	if not title then return 0 end
	local icon, sub = m.headIcon, m.headSub
	local value = MENU.Say(title.value, title)
	m.saidHead = value
	local context = not strip and title.context or nil
	local tall = m.headTall
	-- (The value ends where the rows' values end, and is written in the name's font, at its height, so the two
	-- are on one line.)
	local tail = m.tail or MENU.tail
	-- A picture is as large as the block allows. A glyph keeps the rows' icon size and stands over their rail, with
	-- the name over the rows' words.
	local x = MENU.edge + MENU.inset
	if icon and MENU.IsGlyph(icon) then
		local rail = max(m.railWidth or 0, MENU.rail)
		MENU.Art(head.art, head, icon, rail / 2, MENU.icon)
		x = m.textX or (rail + MENU.inset)
	else
		MENU.Art(head.art, head, icon, MENU.pad + MENU.portrait / 2, MENU.portrait, nil, true)
		if icon then x = MENU.pad + MENU.portrait + MENU.gap end
	end
	local name, facts, worth, belongs = head.text, head.sub, head.value, head.context
	name:SetText(title.heading)
	facts:SetText(sub or "")
	worth:SetText(value or "")
	belongs:SetText(context or "")
	local valueWide = value and StringWidth(worth) + MENU.gap * 2 or 0
	local contextWide = context and StringWidth(belongs) + MENU.gap * 2 or 0
	name:ClearAllPoints()
	facts:ClearAllPoints()
	worth:ClearAllPoints()
	belongs:ClearAllPoints()
	local need
	if sub then
		-- Two lines: the value ends the name's line, the context ends the facts' line.
		name:SetPoint("TOPLEFT", x, -MENU.nameY)
		name:SetPoint("RIGHT", -(tail + valueWide), 0)
		facts:SetPoint("BOTTOMLEFT", x, MENU.nameY)
		facts:SetPoint("RIGHT", -(tail + contextWide), 0)
		worth:SetPoint("TOPRIGHT", -tail, -MENU.nameY)
		belongs:SetPoint("BOTTOMRIGHT", -tail, MENU.nameY)
		need = max(StringWidth(name) + valueWide, StringWidth(facts) + contextWide)
	else
		name:SetPoint("LEFT", x, 0)
		name:SetPoint("RIGHT", -(tail + valueWide + contextWide), 0)
		worth:SetPoint("RIGHT", -tail, 0)
		belongs:SetPoint("RIGHT", -(tail + valueWide), 0)
		need = StringWidth(name) + valueWide + contextWide
	end
	local r, g, b = Theme.Accent()
	Shy.Gradient(head.line, "HORIZONTAL", r, g, b, 0.9, r, g, b, 0)
	Shy.Gradient(m.headWash, "HORIZONTAL", r, g, b, MENU.primary, r, g, b, 0)
	-- (A look's own menu: the name in its title's ink, no line of ours under it.)
	local W = UI.LookSays("menu") or nil
	head.line:SetShown(not W)
	Theme.Ink(name, W and W.inks.title or C.text)
	head:SetHeight(tall)
	m.headBand:SetHeight(tall)
	return x + need + tail
end

-- Lays the rows out. Returns total height, needed width, and the y of the first row that is on.
-- `items` is the level's rows (MENU.Flow); `room` the height the screen has for them, or nil when unknown.
local function MenuRows(m, items, opts)
	local size = opts.icon or MENU.icon
	-- What the rows put on the rail. Pictures alone, or ticks alone: the rail holds them. Some row with both a
	-- picture and a state (a checkbox with a picture): the rail holds every tick, and every picture is drawn after
	-- the rail, before the words. No picture and no state anywhere: the level has no rail.
	-- (A row's icon may be a function of its item: it is asked once a layout, and kept in m.icons by row.)
	local icons = m.icons or {}
	m.icons = icons
	wipe(icons)
	local pictured, stated, both = false, false, false
	-- (A look's own rows, its `menu`: every row that is on or off has its box on the rail.)
	local W = UI.LookSays("menu") or nil
	m.wears = W
	-- The carets' slot: with a row that opens a flyout, every row keeps the caret's room at its right end, so the
	-- level's values and details end on one line whether their row has a caret or not.
	local slot = 0
	m.secures = 0   -- rows run by a secure button over them (PlaceSecureRows)
	-- m.whole: a picture or the header is a function, so a change is shown by laying the level out (MENU.Repaint).
	local title = m.title
	m.whole = title ~= nil and (type(title.icon) == "function" or type(title.sub) == "function")
	for index, item in ipairs(items) do
		if item.secure then m.secures = m.secures + 1 end
		if type(item.icon) == "function" then m.whole = true end
		icons[index] = MENU.Say(item.icon, item) or false
		if not (item.heading or item.divider) then
			-- (A switch stands at the row's right end: only a pick's tick is on the rail.)
			local picture = (icons[index] or item.iconText) and true or false
			local state = item.on ~= nil and (not MENU.Switched(item) or (W ~= nil and MENU.Boxes(item)))
			pictured, stated, both = pictured or picture, stated or state, both or (picture and state)
			if item.items then slot = MENU.caret end
		end
	end
	local rail = (both and MENU.rail) or (pictured and max(MENU.rail, size + 10)) or (stated and MENU.rail) or 0
	-- (A header with a glyph has it over the rail. Rows with nothing for the rail keep one all the same, so the
	-- header's name and the rows' words start at one left edge.)
	if rail == 0 and m.headIcon and MENU.IsGlyph(m.headIcon) then rail = MENU.rail end
	local artX = both and (rail + MENU.inset + size / 2) or rail / 2
	local textX = (rail > 0 and rail + MENU.inset or MENU.edge + MENU.inset) + (both and size + MENU.gap or 0)
	-- `tail`: where the level's values and details end, in from a row's right end. The header's value ends there
	-- too (m.tail).
	local tail = MENU.tail + slot
	local y, wide, onY = 0, 0, nil
	m.railWidth, m.tail, m.textX = rail, tail, textX
	-- How tall a plain row of this level is: what its height cap is counted in.
	m.rowTall = max(MENU.row, pictured and (size + 6) or 0)
	-- Pixels a unit where the menu stands: it wears the scale of what it opens on (MenuPlace).
	local per = UI.Per(opts.at or m.owner)
	local total = 0
	local function Tall(item)
		if item.divider then return W and W.divider.tall or MENU.rule end
		if item.heading then return max(MENU.head, item.icon and (size + 4) or 0) end
		return max(item.sub and MENU.tall or MENU.row, pictured and (size + 6) or 0)
	end
	for _, item in ipairs(items) do total = total + Tall(item) end
	-- Columns: the rows run down one column, then the next. Only a list that asks for them has them (its
	-- `columns`, or opts.columns for the menu itself). A list too tall scrolls.
	local list = m.list or items
	local cols = max(1, list.columns or (not m.parent and opts.columns) or 1)
	local breaks = cols > 1 and MENU.Breaks(items, cols, Tall) or nil
	local col, tallest = 0, 0
	m.columns = cols

	for index, item in ipairs(items) do
		local row = MenuRow(m, index)
		local plain = not (item.divider or item.heading)
		if breaks and breaks[index] then col, y = col + 1, 0 end
		row.item, row.over, row.down = item, false, false
		row.lit, row.y, row.col = index == m.lit, y, col
		row.on = plain and IsOn(item)
		-- An on/off row wears a switch. A main action is told apart at rest.
		row.ticks = plain and MENU.Switched(item)
		row.stated = W ~= nil and plain and MENU.Boxes(item)
		row.primary = plain and item.primary == true and not item.disabled
		local height = Tall(item)
		local lift = item.sub and 6 or 0
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		-- (In columns, Fill gives each row its column's place and width: MENU.Spread.)
		if cols == 1 then row:SetPoint("RIGHT") end
		row:SetHeight(height)
		row:EnableMouse(plain and not item.info)
		if W then
			MENU.Wore(row, W, rail)
		else
			if row.wore then MENU.Unworn(row) end
			row.check:ClearAllPoints()
			row.check:SetPoint("CENTER", row.body, "LEFT", rail / 2, 0)
		end

		local text = row.text
		text:ClearAllPoints()
		text:SetAlpha(1)
		-- A confirm row after its first click: its confirm words, in the warning color, until the second click.
		local armed = plain and item.confirm and item.armed and item.armed > GetTime()
		if item.heading then
			-- A section heading is a rule with its name written at the rule's left end, in the dim ink. A title
			-- further down a list (the first one is the header block) is brighter and has no rule.
			text:SetFontObject(W and _G[W.font] or UI.NameFont(UI.TYPE.small))
			text:SetPoint("LEFT", textX, 0)
			Theme.Ink(text, (W and W.inks.title) or (item.section and C.dim) or C.text)
		else
			text:SetFontObject(item.font and MenuFace(item.font) or opts.font or (W and _G[W.font]) or UI.NameFont(UI.TYPE.note))
			text:SetPoint("LEFT", textX, lift)
			Theme.Ink(text, armed and C.bad or item.color or (W and W.inks.text) or C.text)
		end
		row.inked = nil
		text:SetText(item.heading or (armed and item.confirm) or item.text or "")
		-- (A look's own rule is its art across the row. It has none after a heading.)
		if item.divider and W then
			row.rule:Art(row.body, W.divider)
		elseif item.divider then
			row.rule:Lay(row.body, rail, per)
		elseif item.section and not W then
			row.rule:Lay(row.body, textX + StringWidth(text) + MENU.gap, per, MENU.tail)
		end
		row.rule:SetShown(item.divider == true or (item.section == true and not W))
		local sub = plain and MENU.Say(item.sub, item) or nil
		row.sub:SetText(sub or "")
		row.sub:SetPoint("LEFT", textX, -7)
		local context = item.heading and item.context or nil
		row.context:SetText(context or "")
		row.context:ClearAllPoints()
		row.context:SetPoint("RIGHT", -tail, 0)

		if (plain or item.heading) and (icons[index] or item.iconText) then
			MenuRowArt(row, item, icons[index] or nil, artX, opts.art or size)
		else
			for _, t in ipairs(row.art) do t:Hide() end
			row.iconText:SetText("")
		end

		-- The row's right end. Its control (a switch, a slider, a flyout's caret) ends at MENU.tail, the one right
		-- edge every row's control shares, as far in as the words start at the left. Words (the value, what the row
		-- is set to now, then the detail) end at `tail`, left of the carets' slot when the level has one, so they
		-- line up whether their row has a caret or not. `right` is how far in the next part ends.
		local right = item.items and tail or MENU.tail
		local switch = row.ticks and not row.stated and MENU.Switch(row) or nil
		if row.switch then row.switch:SetShown(switch ~= nil) end
		if switch then
			switch:ClearAllPoints()
			switch:SetPoint("RIGHT", row.body, "RIGHT", -MENU.tail, 0)
			switch:Refresh()
			right = MENU.tail + switch:GetWidth() + MENU.gap
		end
		-- Words that are functions are asked here, once a layout, and again only after a click that keeps the menu
		-- open (MENU.Repaint). Nothing asks them on a frame. What they said is kept, to tell a change by, and the
		-- room they were given (MENU.Room), so a change that fits moves nothing.
		row.live = plain and (type(item.sub) == "function" or type(item.value) == "function"
			or type(item.detail) == "function")
		local value = plain and MENU.Value(item) or nil
		row.saidSub, row.saidValue = sub, value
		row.value:SetText(value or "")
		row.value:ClearAllPoints()
		row.value:SetPoint("RIGHT", -right, lift)
		row.roomValue = value and MENU.Room(row.value, value, type(item.value) == "function") or nil
		if value then right = right + row.roomValue + MENU.gap end
		local detail = plain and MENU.Say(item.detail, item) or nil
		row.saidDetail = detail
		row.detail:SetText(detail or "")
		row.detail:ClearAllPoints()
		row.detail:SetPoint("RIGHT", -right, lift)
		Theme.Ink(row.detail, item.detailColor or C.dim)
		row.roomDetail = detail and MENU.Room(row.detail, detail, type(item.detail) == "function") or nil
		if detail then right = right + row.roomDetail + MENU.gap end

		-- A slider row, as Settings lays one: the row's words are its label, then the slider's value, then its
		-- groove, which ends at the controls' edge.
		MENU.Release(row)
		if plain and item.slider then
			local slider = MENU.Slider(item)
			slider:SetParent(row.body)
			slider:ClearAllPoints()
			slider:SetPoint("RIGHT", -MENU.tail, 0)
			slider:Show()
			slider:Refresh()
			slider.row, row.widget = row, slider
			right = MENU.tail + MENU.slider + slider.says + MENU.gap
		end
		-- A choice row: its segments at the right end.
		-- (The last segment's words end where the level's values end: its plate goes MENU.seg past them.)
		local segments = plain and item.choice and MENU.Segments(row, item, max(MENU.pad, tail - MENU.seg)) or 0
		if segments > 0 then
			right = right + segments + MENU.gap
		else
			for _, seg in ipairs(row.segs) do seg:Hide() end
		end

		local need = textX + max(StringWidth(text), StringWidth(row.sub)) + right + (right > tail and MENU.gap or 0)
		if context then need = need + MENU.gap * 2 + StringWidth(row.context) end
		wide = max(wide, need)
		-- The words end before what is at the right.
		if not item.heading then text:SetPoint("RIGHT", -right, lift) end

		-- The game's gamepad navigation (UI.PadShow) stops on rows you can pick: not on a heading, a rule or a row that
		-- only says something, nor on a row whose segments are its stops, nor in a slider (left and right move it:
		-- MENU.PadEdge). On a secure row A presses its secure button (UI.SecureOverOf).
		UI.PadSkip(row, not (plain and not item.info) or segments > 0)
		if row.widget then UI.PadSkip(row.widget, true, true) end
		if row.on and not onY then onY = y end
		MenuRowLook(row)
		row:Show()
		y = y + height
		tallest = max(tallest, y)
	end
	for index = #items + 1, #m.rows do
		local row = m.rows[index]
		MENU.Release(row)
		row:Hide()
	end
	return tallest, wide * cols, onY
end

-- A row with its menu open (opts.row) is shown held down until the menu closes. One way for every kind of row:
--   a button made by UI.Press, UI.KeyPress or UI.Button wears its own pressed state (its look reads s.held)
--   a row lit by UI.RowLight wears its light pressed (light:Press)
--   any other frame gets the pressed fill behind its content: one texture, lent to the row while it is held
-- Regions listed in row.shySink (one anchor point each) move one unit down and right while such a frame is held,
-- as a pressed button's content does.
function MENU.Hold(row, on)
	local s = row.shyButton or row.shyPress
	local light = UI.rowLights[row]
	if s then
		s.held = on or nil
		if row.shyButton then P.KeyLook(row) else PressLook(row) end
		return
	elseif light then
		light:Press(on)
		return
	end
	local plate = MENU.plate
	if on and not (row.IsForbidden and row:IsForbidden()) then
		if not plate then
			plate = menu:CreateTexture(nil, "BACKGROUND", nil, 7)
			plate:SetColorTexture(1, 1, 1, 1)
			Theme.Tint(plate, C.pressed, 1)
			MENU.plate = plate
		end
		plate:SetParent(row)
		plate:SetDrawLayer("BACKGROUND", 7)
		plate:ClearAllPoints()
		plate:SetAllPoints(row)
		plate:Show()
	elseif plate then
		plate:Hide()
		plate:SetParent(menu)
		plate:ClearAllPoints()
	end
	local step = on and 1 or 0
	local was = MENU.sunk or 0
	if type(row.shySink) == "table" and step ~= was then
		for _, region in ipairs(row.shySink) do
			local point, to, toPoint, x, y = region:GetPoint(1)
			region:SetPoint(point, to, toPoint, x + step - was, y - step + was)
		end
		MENU.sunk = step
	end
end

-- Plays the short grow of a menu that hangs from a row: from MENU.grow toward the row (menu.towardX, menu.towardY,
-- set as it is placed) to its place, fading in. Played backwards, so it ends as the menu is placed.
function MENU.Grow()
	menu.growMove:SetOffset((menu.towardX or 0) * MENU.grow, (menu.towardY or 0) * MENU.grow)
	menu.grow:Play(true)
end

-- The row the open menu hangs from is `frame`, or holds it. For a hover: a row's own tooltip is not shown while
-- its menu is open.
function UI.MenuHolds(frame)
	local row = menu and menu:IsShown() and menu.held
	while row and frame do
		if frame == row then return true end
		frame = frame.GetParent and frame:GetParent() or nil
	end
	return false
end

-- A menu that belongs to a row (opts.row, opened by a right click) hangs beside the row: its near edge MENU.off
-- from the row's edge, its top level with the row's top. It is on the row's right while the screen has room
-- there, else on its left. With room on neither side (a row as wide as the screen) it is under the row, or above
-- it. It is raised or moved along only as far as the screen forces, and it never covers the row. Nothing here
-- reads the cursor, so a row always opens its menu in the same place. A tab of the accent fills the seam between
-- the row and the menu for as long as the menu is open. (The menu has the row's scale: the two measure alike.)
function MENU.Beside(row)
	local left, right, top, bottom = row:GetLeft(), row:GetRight(), row:GetTop(), row:GetBottom()
	if not (left and right and top and bottom) then return false end
	local toMenu = UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
	local screenWide, screenTall = UIParent:GetRight() * toMenu, UIParent:GetTop() * toMenu
	local wide, tall = menu:GetWidth(), menu:GetHeight()
	local need = wide + MENU.off + MENU.margin
	local tab = menu.tab
	tab:ClearAllPoints()
	menu.gap:Hide()
	if screenWide - right >= need or left >= need then
		local leftward = screenWide - right < need
		-- Raised until its foot is MENU.margin above the screen's foot, lowered until its top is that far under
		-- the screen's top.
		local lift = max(0, MENU.margin - (top - tall))
		lift = lift - max(0, top + lift - (screenTall - MENU.margin))
		menu.leftward = leftward
		menu.towardX, menu.towardY = leftward and 1 or -1, 0
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", row, leftward and "TOPLEFT" or "TOPRIGHT",
			leftward and -MENU.off or MENU.off, lift)
		-- The tab: from the row's edge over the menu's outline, as tall as the part of the row the menu is level with.
		local from, to = min(top, top + lift), max(bottom, top + lift - tall)
		tab:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", row, leftward and "TOPLEFT" or "TOPRIGHT", 0, from - top)
		tab:SetSize(MENU.off + MENU.edge, max(1, from - to))
		tab:SetShown(from > to)
		return true
	end
	local up = bottom - MENU.off - tall < MENU.margin and screenTall - top > bottom
	local shift = min(0, screenWide - MENU.margin - (left + wide))
	shift = shift + max(0, MENU.margin - (left + shift))
	menu.leftward = nil
	menu.towardX, menu.towardY = 0, up and -1 or 1
	menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", row, up and "TOPLEFT" or "BOTTOMLEFT", shift, up and MENU.off or -MENU.off)
	local from, to = max(left, left + shift), min(right, left + shift + wide)
	tab:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", row, up and "TOPLEFT" or "BOTTOMLEFT", from - left, 0)
	tab:SetSize(max(1, to - from), MENU.off + MENU.edge)
	tab:SetShown(to > from)
	return true
end

local function MenuPlace(opts)
	local at = opts.at or opts.row or menu.owner
	menu:SetScale(at:GetEffectiveScale() / UIParent:GetEffectiveScale())
	menu:ClearAllPoints()
	local side, right, center = opts.side or "below", opts.align == "RIGHT", opts.align == "CENTER"
	-- Above or below: the owner's corner on that side, or the middle of its edge.
	local function Corner(edge) return center and edge or edge .. (right and "RIGHT" or "LEFT") end
	local accent = menu.accent
	accent:ClearAllPoints()
	accent:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	accent:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	menu.tab:Hide()
	menu.leftward = nil
	if side == "cursor" and opts.row and MENU.Beside(opts.row) then return end
	if side == "cursor" then
		local x, y = GetCursorPosition()
		local scale = menu:GetEffectiveScale()
		x, y = x / scale, y / scale
		menu.gap:Hide()
		-- Over a row you right-clicked: hung from it, its top on the row's top, from where you clicked. It
		-- covers the row and moves with it. Past the screen's right edge it opens leftwards. (The menu wears
		-- the row's scale, so the two measure alike.)
		local left, top, right = at:GetLeft(), at:GetTop(), at:GetRight()
		local tall = at:GetHeight() or 0
		-- opts.clear: the menu never covers its owner (a thin bar). It opens under the owner at the cursor's x, or
		-- above it when there is no room under it.
		if opts.clear and left and top and tall > 0 then
			local up = top - tall - menu:GetHeight() < MENU.margin
			menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "TOPLEFT" or "BOTTOMLEFT", x - left, up and MENU.off or -MENU.off)
			return
		end
		-- Kept on the screen by its own measures: past the right edge it opens leftwards from the cursor, and
		-- without room under it for its whole height it is raised until its foot is MENU.margin above the screen's.
		local edge = UIParent:GetRight() * UIParent:GetEffectiveScale() / scale
		local leftward = x + menu:GetWidth() > edge - MENU.margin
		if left and top and right and tall > 0 and tall <= MENU.rowMost and x >= left and x <= right then
			local lift = max(0, MENU.margin - (top - menu:GetHeight()))
			menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", at, "TOPLEFT", x - left, lift)
			return
		end
		local lift = max(0, MENU.margin - (y - 2 - menu:GetHeight()))
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", leftward and x - 2 or x + 2, y - 2 + lift)
		return
	end
	local height, below = menu:GetHeight(), at:GetBottom() or 0
	if side == "below" and below < height + 6 and (at:GetTop() or 0) > below then side = "above" end
	-- join: the menu overlaps the button's outline and the stretch between them is covered (menu.gap),
	-- so button and menu read as one piece. Otherwise it sits 3 units clear.
	local join = opts.join and not right and not center
	-- from: flush with the part it drops from, a tab of the accent on its edge under that part (where it opened).
	-- A menu dropped from its row (opts.row) hangs from the row the same way.
	local from = side ~= "right" and (opts.from or (not opts.join and opts.row)) or nil
	local lap, clear = join and MENU.edge or (from and 0 or -3), join and -1 or 0
	-- (A look's own ground stands past the frame: its line meets the owner where the frame did, and never laps it.)
	local out = MENU.Out()
	if out then
		lap = min(lap, 0) - ((side == "above" and out[4]) or (side == "right" and out[1]) or out[2])
		clear = ((side == "right" or center) and 0) or (right and -out[3]) or out[1]
	end
	local gap, tab = menu.gap, menu.tab
	gap:SetShown(join == true)
	gap:ClearAllPoints()
	tab:SetShown(from ~= nil)
	tab:ClearAllPoints()
	if from then
		local edge = side == "above" and "BOTTOM" or "TOP"
		local onIt = side == "above" and "TOP" or "BOTTOM"
		local y = side == "above" and -lap or lap
		tab:SetHeight(MENU.tab)
		tab:SetPoint(edge .. "LEFT", from, onIt .. "LEFT", 0, y)
		tab:SetPoint(edge .. "RIGHT", from, onIt .. "RIGHT", 0, y)
	end
	-- (The way back to what it opened on, for the grow of a menu dropped from its row.)
	menu.towardX, menu.towardY = side == "right" and -1 or 0, (side == "above" and -1) or (side == "right" and 0) or 1
	if side == "right" then
		-- Down from the owner's top, or up from its bottom when it is low on the screen.
		local up = below < height
		menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "BOTTOMRIGHT" or "TOPRIGHT", -lap, up and clear or -clear)
		gap:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", 0, up and 2 or -2)
		gap:SetSize(MENU.edge, at:GetHeight() - 2)
	elseif side == "above" then
		menu:SetPoint(Corner("BOTTOM"), at, Corner("TOP"), clear, -lap)
		gap:SetPoint("BOTTOMLEFT", 2, 0)
		gap:SetSize(at:GetWidth() - 2, MENU.edge)
		-- Joined, the accent line runs through into the button's own.
		if join then accent:SetPoint("BOTTOMLEFT", MENU.edge, 0) end
	else
		menu:SetPoint(Corner("TOP"), at, Corner("BOTTOM"), clear, lap)
		gap:SetPoint("TOPLEFT", 2, 0)
		gap:SetSize(at:GetWidth() - 2, MENU.edge)
		if join then accent:SetPoint("TOPLEFT", MENU.edge, 0) end
	end
end

-- A press on something that can be clicked and dragged: one rule for the whole family. From the left button going
-- down the press is undecided. It is a drag once the mouse is UI.MOTION.pull screen pixels from where it was
-- pressed (across plus up), and it stays a drag until the button is let go, however the drag ends: no click counts
-- for it. A press that never went that far is a click.
--   UI.Pull.Down(widget)           the left button went down on it (from its OnMouseDown). One press may be told by
--                                  more than one widget in its frame (a header, then its window): each is part of
--                                  the same press
--   UI.Pull.Dragged(widget)        true from the frame its press became a drag until the frame after the button is
--                                  let go. A click handler asks it first and does nothing while it is true
--   UI.Pull.Held()                 the first widget of the press now, decided or not; nil once the button is up
--   UI.Pull.Far(x0, y0, x, y)      whether the mouse at x, y is a drag's distance from a press at x0, y0
--   UI.Pull.On(fn)                 fn(widget, x, y) runs once for each widget of a press as it becomes a drag (x, y:
--                                  where it was pressed, screen pixels)
-- Cost: nothing runs while no button is down. While one is, one cursor read a frame until the press is decided,
-- then one look at the button a frame until it is let go. Nothing is made for a press.
do
	local P = { frame = CreateFrame("Frame") }
	UI.Pull = P
	-- The press now: its widgets (n of them), where and when it was pressed, whether it is a drag, whether the
	-- button is up.
	local now = { n = 0, x = 0, y = 0, at = 0, drag = false, up = false }
	local heard = {}
	local abs = math.abs

	function P.Far(x0, y0, x, y)
		return abs(x - x0) + abs(y - y0) >= UI.MOTION.pull
	end

	local function Tell(widget)
		for i = 1, #heard do
			local ok, err = pcall(heard[i], widget, now.x, now.y)
			if not ok then geterrorhandler()(err) end
		end
	end

	-- Looks at the mouse once, while the press is undecided: a drag's distance away, it is a drag from now on. Its
	-- widgets are told only while the button is still held: nothing is carried once it is let go.
	local function Decide()
		local x, y = GetCursorPosition()
		if not P.Far(now.x, now.y, x, y) then return end
		now.drag = true
		if now.up or not IsMouseButtonDown("LeftButton") then return end
		for i = 1, now.n do Tell(now[i]) end
	end

	local function Step()
		if now.n == 0 then return false end
		if not IsMouseButtonDown("LeftButton") then
			-- (Kept one frame past the release: the click that comes with it still sees the drag.)
			if now.up then
				for i = 1, now.n do now[i] = nil end
				now.n, now.drag, now.up = 0, false, false
				return false
			end
			now.up = true
			return true
		end
		if not now.drag then Decide() end
		return true
	end
	local driver = Shy.Driver(P.frame, "ui: a press, click or drag", Step)

	local function Has(widget)
		for i = 1, now.n do
			if now[i] == widget then return true end
		end
		return false
	end

	function P.Down(widget)
		-- (Another widget told in the same frame as the press, before it is decided: the same press. A widget told
		-- again is a new press: one press reaches a widget once.)
		local at = GetTime()
		if now.n > 0 and not now.up and not now.drag and now.at == at and not Has(widget) then
			now.n = now.n + 1
			now[now.n] = widget
			return
		end
		for i = 1, now.n do now[i] = nil end
		now.n, now[1], now.drag, now.up, now.at = 1, widget, false, false, at
		now.x, now.y = GetCursorPosition()
		driver:Wake()
	end
	function P.Dragged(widget)
		if widget == nil or not Has(widget) then return false end
		-- (Asked before a frame looked: a press that went a drag's distance is no click either.)
		if not now.drag and not now.up then Decide() end
		return now.drag
	end
	function P.Held() return not now.up and now[1] or nil end
	function P.On(fn) heard[#heard + 1] = fn end
end

-- Secure overlays: protected actions (raid markers, pings, an item used on another) are blocked from addon
-- code even on a hardware click, but work from the game's SecureActionButton. A pool of those lies over our
-- own widgets to take the click:
--   local over = UI.SecureOver(prefix, opts)   -- prefix names the buttons (prefix .. n)
--   over:Lay(widget, attrs, area)   a button over widget, set to attrs (the button's attributes; another table
--                                   sets them afresh). area: a frame the widget must lie wholly inside (a list
--                                   that scrolls), or nil. The button, or nil (in a fight, out of the area)
--   over:Done()                     after a round of Lays: puts away the buttons not laid in it
--   over:Clear()                    puts them all away
--   over:Shown()                    the buttons on the screen
--   over:Under(widget, area)        the one button of a pool made with `hover`, over the widget the mouse is on:
--                                   called from the widget's OnEnter, so nothing has to be laid again as a list
--                                   scrolls or a window moves
-- opts: strata, level (where they stand; else just over the widget), click(widget, button, b) once a click
-- is done (sounds and what follows it), again() when a fight ends (lay them again), hover(widget) -> the
-- attributes a button under the mouse has on that widget now, or nil for none (another table when they change).
-- Such a button leaves with the mouse, and at once when its widget moves, goes or answers another table: it
-- never stands on a row with another row's attributes. The widget is told the mouse came and went as before.
-- While a mouse button is down it stays where it is, its attributes taken off once they no longer fit: the game
-- lets a dragged thing go on what the mouse is over only while the button it was dragged from still stands.
-- It acts as the mouse button is let go. A widget that can be dragged tells its presses to UI.Pull: once one is a
-- drag the button over it is spent, and neither its action nor opts.click follows.
-- On a gamepad the navigation runs a widget's OnEnter as it stops there, so the button is laid as for the mouse. A on
-- the widget then presses that button (the footer binds it: UI\Footer.lua), as a click would.
--   UI.SecureOverOf(widget)         the secure button over widget now (a pool's, or one that stands), or nil. Its
--                                   padClick is the binding that clicks it ("name:LeftButton")
--   UI.SecureCover(widget, button, name)  a secure button named `name` that stands over widget by itself (a game
--                                   click's), for UI.SecureOverOf. Its showing and hiding must call
--                                   UI.SecureCoverMoved, which wakes the footer
--
-- The buttons are children of UIParent placed by coordinates, never parented or anchored to the widget:
-- anything a protected frame is anchored to becomes protected, and our windows must stay free to move and
-- hide in a fight. They are made, placed and hidden only out of combat, and hidden at PLAYER_REGEN_DISABLED
-- (which fires just before lockdown); the widgets under them then do nothing until the fight is over.
--
-- Picking a thing up, or letting it go on something, can be theirs too. The cursor changing makes the game show or
-- hide the action bars' empty buttons inside that very call, and a call of ours can leave the bars' own state
-- tainted until a reload: in a fight the game is then kept from its own bars. A drag from a button laid with
-- these attributes, or something let go on it, is the game's secure code's. It is a layer over a widget that
-- still works by itself (these buttons are away in a fight, and a click on one picks nothing up):
--   pick = kind, pick1, pick2   what a drag from it picks up
--   drop = kind, drop1, drop2   what is done with a thing let go on it
-- kind and its values as the game's secure handlers take them: "bagslot" (bag, slot), "bag" (inventory slot),
-- "inventory" (slot), "item" (id), "spell" (id), "macro" (index), "merchant" (index), "petaction" (index),
-- "action" (slot). With something already held, each puts it down there, as the game's own call does.
--   UI.SecurePick(button)       a protected button of an addon's own picks up and takes by those attributes too
do
	local pools = {}
	local Over = {}
	Over.__index = Over

	local PICK = {
		header = nil,   -- the protected frame the snippets run against
		OnDragStart = [[ local kind = self:GetAttribute("pick") if kind then return kind, self:GetAttribute("pick1"), self:GetAttribute("pick2") end ]],
		OnReceiveDrag = [[ local kind = self:GetAttribute("drop") if kind then return kind, self:GetAttribute("drop1"), self:GetAttribute("drop2") end ]],
	}
	local picking = setmetatable({}, { __mode = "k" })   -- button -> true: wrapped

	-- Once a button, out of a fight (it is protected). A script of its own for either is kept: it runs when the
	-- attribute for it is unset.
	function UI.SecurePick(button)
		if picking[button] then return end
		picking[button] = true
		PICK.header = PICK.header or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
		for _, script in ipairs({ "OnDragStart", "OnReceiveDrag" }) do
			SecureHandlerWrapScript(button, script, PICK.header, PICK[script])
		end
	end

	-- A secure button came onto a widget or went: on a gamepad, A is bound again to what it presses now. (Only then:
	-- a menu lays its rows every frame.)
	function UI.SecureCoverMoved()
		if UI.PadFootSoon and UI.PadOn() then UI.PadFootSoon() end
	end

	local function Away(b)
		local was = b:IsShown()
		b:Hide()
		b.widget, b.attrs, b.left, b.foot, b.out, b.spent = nil, nil, nil, nil, nil, nil
		if b.at then b.at.x = nil end   -- (placed again when next laid)
		if was then UI.SecureCoverMoved() end
	end

	-- One that no longer fits its widget with the mouse still down: it does nothing more, and stays for the drag.
	local function Spend(b)
		if b.spent then return end
		b.spent = true
		for key in pairs(b.set) do b:SetAttribute(key, nil) end
		wipe(b.set)
	end

	-- A button under the mouse whose widget moved under it (a list scrolled, a window dragged), went, or now
	-- answers other attributes (the list filled again), or which the mouse left: away, once no mouse button is down.
	local Stays = Shy.Clocked("frame: a secure button under the mouse", function(b)
		local widget = b.widget
		if not widget or InCombatLockdown() then return end
		if not widget:IsVisible() then return Away(b) end
		local left, foot = widget:GetLeft(), widget:GetBottom()
		local stale = b.spent or issecretvalue(left) or issecretvalue(foot) or left ~= b.left or foot ~= b.foot
			or b.pool.opts.hover(widget) ~= b.attrs
		if not (stale or b.out) then return end
		if not IsMouseButtonDown() then
			Away(b)
		elseif stale then
			Spend(b)
		end
	end)

	local function Button(pool, index)
		local b = pool.buttons[index]
		if b then return b end
		b = CreateFrame("Button", pool.prefix .. index, UIParent, "SecureActionButtonTemplate")
		b.padClick = pool.prefix .. index .. ":LeftButton"   -- (a gamepad's A bound to it: UI.SecureOverOf)
		b:RegisterForClicks("AnyUp", "AnyDown")
		-- It acts when the button is let go, never as it goes down (SecureActionButton_ShouldUseOnKeyDown): a press
		-- on a widget that can be dragged is a click only once it ends without a drag (UI.Pull).
		b:SetAttribute("useOnKeyDown", false)
		b:Hide()
		b.set, b.pool = {}, pool
		-- Hover and press go to the widget under it, for its look. The press goes with its mouse button.
		local function Tell(script)
			return function(self, ...)
				local widget = self.widget
				local fn = widget and widget:GetScript(script)
				if fn then fn(widget, ...) end
			end
		end
		local came, went = Tell("OnEnter"), Tell("OnLeave")
		if pool.opts.hover then
			-- (Left: put away by Stays, at once unless a drag from it is still on its way.)
			b:SetScript("OnEnter", function(self)
				self.out = nil
				came(self)
			end)
			b:SetScript("OnLeave", function(self)
				went(self)
				self.out = true
			end)
			b:SetScript("OnUpdate", Stays)
		else
			b:SetScript("OnEnter", came)
			b:SetScript("OnLeave", went)
		end
		b:HookScript("OnMouseDown", Tell("OnMouseDown"))
		b:HookScript("OnMouseUp", Tell("OnMouseUp"))
		b:SetScript("PostClick", function(self, button, down)
			if down or not pool.opts.click or UI.Pull.Dragged(self.widget) then return end
			pool.opts.click(self.widget, button, self)
		end)
		UI.SecurePick(b)
		pool.buttons[index] = b
		return b
	end

	function Over:Lay(widget, attrs, area)
		-- (None over a widget whose press is a drag: its release must find nothing to click.)
		if InCombatLockdown() or UI.Pull.Dragged(widget) then return end
		local left, foot, width, height = widget:GetLeft(), widget:GetBottom(), widget:GetWidth(), widget:GetHeight()
		if not (left and foot) then return end
		if area then
			local top, bottom = area:GetTop(), area:GetBottom()
			-- Not over a widget scrolled out of view.
			if not (top and bottom and foot >= bottom - 1 and foot + height <= top + 1) then return end
		end
		self.used = self.used + 1
		local b = Button(self, self.used)
		if b.attrs ~= attrs or b.spent then
			for key in pairs(b.set) do b:SetAttribute(key, nil) end
			wipe(b.set)
			for key, value in pairs(attrs) do
				b:SetAttribute(key, value)
				b.set[key] = true
			end
			-- (Only one that picks something up takes a drag: on the rest a press that slips is still a click.)
			if attrs.pick then b:RegisterForDrag("LeftButton") else b:RegisterForDrag() end
			b.attrs = attrs
		end
		local fresh = b.widget ~= widget or not b:IsShown()
		b.widget, b.left, b.foot, b.out, b.spent = widget, left, foot, nil, nil
		local scale = widget:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local strata = self.opts.strata or widget:GetFrameStrata()
		local level = self.opts.level or (widget:GetFrameLevel() + 10)
		-- (Placed again only when it stands elsewhere, to a tenth of a unit.)
		local at = b.at
		if not at then
			at = {}
			b.at = at
		end
		local x, y = floor(left * scale * 10 + 0.5), floor(foot * scale * 10 + 0.5)
		local w, h = floor(width * scale * 10 + 0.5), floor(height * scale * 10 + 0.5)
		if at.x ~= x or at.y ~= y or at.w ~= w or at.h ~= h or at.strata ~= strata or at.level ~= level then
			at.x, at.y, at.w, at.h, at.strata, at.level = x, y, w, h, strata, level
			b:SetFrameStrata(strata)
			b:SetFrameLevel(level)
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, foot * scale)
			b:SetSize(width * scale, height * scale)
		end
		b:Show()
		if fresh then UI.SecureCoverMoved() end
		return b
	end

	function Over:Done()
		if InCombatLockdown() then return end
		for index = self.used + 1, #self.buttons do Away(self.buttons[index]) end
		self.used = 0
	end

	function Over:Clear()
		self.used = 0
		self:Done()
	end

	function Over:Under(widget, area)
		local attrs = self.opts.hover(widget)
		local b = attrs and self:Lay(widget, attrs, area) or nil
		if b or not IsMouseButtonDown() then
			self:Done()
		else
			-- (A drag from the one that stands is still on its way: Stays puts it away when the mouse is let go.)
			self.used = 0
			for _, other in ipairs(self.buttons) do other.out = true end
		end
		return b
	end

	function Over:Shown()
		local shown = {}
		for _, b in ipairs(self.buttons) do
			if b:IsShown() then shown[#shown + 1] = b end
		end
		return shown
	end

	function UI.SecureOver(prefix, opts)
		local pool = setmetatable({ prefix = prefix, opts = opts or {}, buttons = {}, used = 0 }, Over)
		pools[#pools + 1] = pool
		return pool
	end

	local covers = setmetatable({}, { __mode = "k" })   -- widget -> the button that stands over it
	function UI.SecureCover(widget, button, name)
		button.padClick = name .. ":LeftButton"
		covers[widget] = button
	end
	function UI.SecureOverOf(widget)
		if not widget then return nil end
		local cover = covers[widget]
		if cover and cover:IsShown() then return cover end
		for _, pool in ipairs(pools) do
			for _, b in ipairs(pool.buttons) do
				if b.widget == widget and not b.spent and b:IsShown() then return b end
			end
		end
	end

	-- A press on a widget became a drag: the button over it does nothing more, wherever the mouse is let go.
	UI.Pull.On(function(widget)
		if InCombatLockdown() then return end
		for _, pool in ipairs(pools) do
			for _, b in ipairs(pool.buttons) do
				if b.widget == widget and b:IsShown() then Spend(b) end
			end
		end
	end)

	-- Put away while it is still allowed; laid again once the fight is over.
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:SetScript("OnEvent", function(_, event)
		for _, pool in ipairs(pools) do
			if event == "PLAYER_REGEN_DISABLED" then
				pool.used = 0
				-- (One already away is left be: nothing protected is touched that needn't be.)
				for _, b in ipairs(pool.buttons) do
					if b:IsShown() then Away(b) end
				end
			elseif pool.opts.again then
				pool.opts.again()
			end
		end
	end)
end

-- Secure rows: a menu item may carry the attributes of a secure button laid over its row:
--   secure = { type = "raidtarget", action = "set", marker = 8, unit = "target" }
--   secure = { type = "macro", macrotext = "/ping [@target] 1" }
-- Such rows do nothing in a fight until the menu is opened again after it.
local secureRows = UI.SecureOver("ShyMenuSecureRow", {
	strata = "FULLSCREEN_DIALOG", level = 200,   -- above the menu's rows
	click = function(row)
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		local item = row and row.item
		-- What a secure row does of its own, after the game's action (a tell menu remembering the chat picked).
		if item and item.after then item.after(item, menu and menu.owner) end
		if not (item and item.keep) then UI.CloseMenu() end
	end,
})

-- Lays a secure button over every visible secure row, at the row's current position.
local function PlaceSecureRows()
	if InCombatLockdown() or not (menu and menu:IsShown()) then return end
	-- Only a level that has secure rows (m.secures, counted as it is laid out) is walked. With none in any level,
	-- this frame and the last, there is nothing to lay or to put away.
	local any = false
	local m = menu
	while m and m:IsShown() do
		if (m.secures or 0) > 0 then
			any = true
			for _, row in ipairs(m.rows) do
				local item = row:IsShown() and row.item
				local secure = item and not item.disabled and item.secure
				if secure then secureRows:Lay(row, secure, m.area) end
			end
		end
		m = m.child
	end
	if any or MENU.secured then secureRows:Done() end
	MENU.secured = any
end

-- The secure buttons currently shown.
function UI.MenuSecureRows()
	return secureRows:Shown()
end

-- In the game's gamepad navigation a secure row is a stop like any other. A on it presses the secure button over it
-- (the row does nothing of its own): the footer binds A so while the pad is on the row (UI.SecureOverOf). (Not the
-- button made the level's child, for the navigation to find it: a menu with a protected child is protected, and so
-- then is what it hangs from.)

-- The gamepad pushed past a level's last stop: the way its flyouts open, the row's opens and the pad goes into it;
-- back, out of a flyout, to its row. On a slider row, left and right move the slider a step.
UI.PadEdge(function(direction)
	local at = UI.PadAt()
	local row = at and ((at.item and at.level) and at or at.widget)   -- (a secure row's button: its row)
	if not (row and row.item and row.level and UI.InMenu(row)) then return end
	local m, item = row.level, row.item
	local slider = row.widget and row.widget.slider
	if slider and (direction == "LEFT" or direction == "RIGHT") then
		local step = slider:GetValueStep()
		if not step or step <= 0 then step = 1 end
		slider:SetValue(slider:GetValue() + (direction == "RIGHT" and step or -step))
		return true
	elseif direction == (m.leftward and "LEFT" or "RIGHT") and item.items and not item.disabled then
		Fly.Open(m, row)
		return true
	elseif direction == (m.leftward and "RIGHT" or "LEFT") and m.parent then
		Fly.Shut(m.parent)
		return true
	end
end)

-- A menu's housing, the one every menu wears (ours, and the game's own as ShySkin dresses them): a black
-- outline, a steel one inside it, the panel's fill inside that, the dark rail down the left of the fill (for the
-- rows' icons and checks; its width the caller's) with a rule along it, and the accent line, the menu's only
-- accent color, which the caller stands (down the left edge, inside the outline). Textures on `f`'s BACKGROUND
-- layer, painted by the theme. UI.MENU_ROW is a row's measures, for laying one out as ours are.
--   local parts = UI.MenuHousing(f)   -- fill, steel, inside, rail, railRule, accent
-- (rail: the rail's width; railIcons: its width in a menu whose rows wear pictures, `icon` across.)
-- A look with a menu ground of its own (its `menu`) wears that instead: Put(nine, f) lays it on nine textures round
-- the frame, PAD is how far its line stands past the frame (left, top, right, bottom). Everything on the frame's
-- BACKGROUND is put away for it. parts.Worn(f, pad) is told each time (pad: nil in the flat housing).
UI.MENU_ROW = { edge = MENU.edge, pad = MENU.pad, rail = MENU.rail, railIcons = math.max(MENU.rail, MENU.icon + 10),
	inset = MENU.inset, gap = MENU.gap, check = MENU.check, icon = MENU.icon, row = MENU.row, rule = MENU.rule,
	tail = MENU.tail, caretPad = MENU.caretPad, over = MENU.over }

MENU.housed = setmetatable({}, { __mode = "k" })   -- a menu's frame -> its housing's parts
-- How far the look's ground stands past a menu's frame, nil in the flat housing.
function MENU.Out()
	local look = UI.LookSays("menu")
	return look and look.PAD or nil
end
function MENU.Wear(f)
	local parts = MENU.housed[f]
	local look = UI.LookSays("menu") or nil
	local own = look ~= nil
	if own then
		parts.ground = parts.ground or {}
		for i = #parts.ground + 1, 9 do parts.ground[i] = f:CreateTexture(nil, "BORDER", nil, -8) end
		look.Put(parts.ground, f)
	end
	if own ~= (parts.own or false) then
		parts.own = own
		f:SetDrawLayerEnabled("BACKGROUND", not own)
		for _, t in ipairs(parts.ground) do t:SetShown(own) end
	end
	if parts.Worn then parts.Worn(f, own and look.PAD or nil) end
end
Shy:On("SHY_THEME", function() Shy.EachSeen(MENU.housed, MENU.Wear) end)
-- (A menu stays as far inside the screen as its ground reaches.)
function MENU.Clamp(f, pad)
	local m = MENU.margin
	if pad then
		f:SetClampRectInsets(-m - pad[1], m + pad[3], m + pad[2], -m - pad[4])
	else
		f:SetClampRectInsets(-m, m, m, -m)
	end
end

function UI.MenuHousing(f)
	local parts = {}
	parts.fill = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	parts.fill:SetAllPoints()
	parts.fill:SetColorTexture(0, 0, 0, 1)
	parts.steel = f:CreateTexture(nil, "BACKGROUND", nil, -7)
	parts.steel:SetPoint("TOPLEFT", 1, -1)
	parts.steel:SetPoint("BOTTOMRIGHT", -1, 1)
	Theme.Paint(parts.steel, Theme.skin.metal, 0.6)
	parts.inside = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	parts.inside:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	parts.inside:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge)
	Theme.Paint(parts.inside, C.panel, 1)
	parts.rail = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	parts.rail:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	parts.rail:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	parts.rail:SetWidth(MENU.rail)
	parts.rail:SetColorTexture(0, 0, 0, 0.38)
	parts.railRule = f:CreateTexture(nil, "BACKGROUND", nil, -4)
	parts.railRule:SetPoint("TOPLEFT", parts.rail, "TOPRIGHT", -1, 0)
	parts.railRule:SetPoint("BOTTOMLEFT", parts.rail, "BOTTOMRIGHT", -1, 0)
	parts.railRule:SetWidth(1)
	Theme.Paint(parts.railRule, C.border, 1)
	parts.accent = f:CreateTexture(nil, "BACKGROUND", nil, -1)
	parts.accent:SetWidth(2)
	Theme.Paint(parts.accent, Theme.Accent)
	MENU.housed[f] = parts
	MENU.Wear(f)
	return parts
end

-- A menu's divider, the one every menu draws (ours, and the game's own as ShySkin dresses them): a groove, a dark pixel
-- over a lit one, on the screen's pixels, along the middle of a row from `left` in to its right end. The lit one is in
-- the text's color, so it shows on any panel the words read on.
--   local rule = UI.MenuRule(parent)   rule:Lay(row, left, per)   (per: pixels a unit there; nil: the row's own now)
--   rule:SetShown(on)   rule:Hide()
do
local Rule = {}
Rule.__index = Rule
-- (`right`: how far inside the row's right end the rule stops. None: at the end.)
function Rule:Lay(row, left, per, right)
	per = per or UI.Per(row)
	right = right or 0
	local pixel = per and 1 / per or 1
	local dark, lit = self.dark, self.lit
	if self.file then
		self.file = nil
		dark:SetColorTexture(0, 0, 0, 0.6)
	end
	dark:ClearAllPoints()
	dark:SetPoint("BOTTOMLEFT", row, "LEFT", left, 0)
	dark:SetPoint("BOTTOMRIGHT", row, "RIGHT", -right, 0)
	dark:SetHeight(pixel)
	lit:ClearAllPoints()
	lit:SetPoint("TOPLEFT", row, "LEFT", left, 0)
	lit:SetPoint("TOPRIGHT", row, "RIGHT", -right, 0)
	lit:SetHeight(pixel)
end
-- A look's own rule (its menu's `divider`: file, tall): its art across the row's middle, in place of the groove.
function Rule:Art(row, art)
	local dark = self.dark
	if self.file ~= art.file then
		self.file = art.file
		dark:SetTexture(art.file)
	end
	dark:ClearAllPoints()
	dark:SetPoint("LEFT", row, "LEFT")
	dark:SetPoint("RIGHT", row, "RIGHT")
	dark:SetHeight(art.tall)
end
function Rule:SetShown(on)
	self.dark:SetShown(on)
	self.lit:SetShown(on and not self.file)
end
function Rule:Hide() self:SetShown(false) end
function UI.MenuRule(parent)
	local rule = setmetatable({ dark = parent:CreateTexture(nil, "ARTWORK"), lit = parent:CreateTexture(nil, "ARTWORK") }, Rule)
	rule.dark:SetColorTexture(0, 0, 0, 0.6)
	Theme.Paint(rule.lit, C.text, 0.16)
	for _, line in ipairs({ rule.dark, rule.lit }) do
		line:SetSnapToPixelGrid(true)
		line:SetTexelSnappingBias(0)
	end
	return rule
end
end

-- A divider between two things side by side on one line (the info bar's plugins), in the look's own make: its
-- `divider` (UI.LookKind), else the family's groove (the menu's rule stood on end). Each of its lines is a whole
-- pixel wide and fades out toward both ends, so it rises out of the ground and sinks back into it: never a stub.
--   local d = UI.Divider(parent)   d:Dress(look)   d:Lay(x, tall)   d:SetShown(on)   d:Hide()
-- (x: its middle from the parent's left; tall: the parent's height it stands in. Dressed again on a theme change.)
-- A look's `divider`:
--   lines   { { at, color, alpha }, ... }: at, whole pixels from its middle (-1, 0, 1); color { r, g, b }, a function
--           returning r, g, b, or a name: "accent" (yours), "text", "metal" (the look's own), "dark", "light"
--   tall    its share of the height (UI.DIVIDER.tall); fade: the share at each end that fades (UI.DIVIDER.fade)
--   dash    { on, off } in pixels: a row of stitches, each as bright as the line would be where it stands
--   local d = UI.Divider(parent, tone)   -- one that stands on no panel (a drag handle's strips, over the world)
-- With a `tone` (a color as above) the look's lines that are not "dark" are drawn in that color at UI.DIVIDER.tone,
-- so they read on any ground. The dark lines stay as the look has them. A look with only dark lines has all of them
-- in the tone.
UI.DIVIDER = { tall = 0.62, fade = 0.4, tone = 0.9, groove = { lines = { { 0, "dark", 0.55 }, { 1, "text", 0.16 } } } }
do
local Divider = {}
Divider.__index = Divider

local function Color(name, look)
	if type(name) == "function" then return name() end
	if type(name) == "table" then return name[1], name[2], name[3] end
	if name == "accent" then return Theme.Accent() end
	if name == "metal" then
		local m = UI.LookMetal(look) or Theme.skin.metal
		return m[1], m[2], m[3]
	end
	if name == "dark" then return 0, 0, 0 end
	if name == "light" then return 1, 1, 1 end
	return C.text[1], C.text[2], C.text[3]
end

-- How bright it is a share s down its height: full in the middle, easing to nothing at its ends.
local function Fade(s, fade)
	local edge = math.min(s, 1 - s)
	if fade <= 0 or edge >= fade then return 1 end
	local k = math.max(0, edge / fade)
	return k * k * (3 - 2 * k)
end

-- (Its shades kept in place: dressed again in what it wears already, it isn't laid again.)
function Divider:Dress(look)
	look = look or Theme.Look()
	local spec = UI.LookSays("divider", look) or UI.DIVIDER.groove
	local shades = self.shades or {}
	local changed = self.spec ~= spec or self.shades == nil
	self.spec, self.shades = spec, shades
	local n = #spec.lines
	-- (A toned divider: `light` is true if the look has a line that is not dark.)
	local tone, light = self.tone, false
	if tone then
		for i = 1, n do
			if spec.lines[i][2] ~= "dark" then light = true end
		end
	end
	for i = 1, n do
		local line = spec.lines[i]
		local name, a = line[2], line[3] or 1
		if tone and (name ~= "dark" or not light) then name, a = tone, UI.DIVIDER.tone end
		local r, g, b = Color(name, look)
		local s = shades[i]
		if not s then
			s = {}
			shades[i] = s
		end
		if s[1] ~= r or s[2] ~= g or s[3] ~= b or s[4] ~= a then
			s[1], s[2], s[3], s[4] = r, g, b, a
			changed = true
		end
	end
	for i = n + 1, #shades do shades[i] = nil end
	if changed then self.laidAt = nil end
	if self.x then self:Lay(self.x, self.tall) end
end

local function Piece(self, used)
	local t = self.pool[used]
	if not t then
		t = self.parent:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		self.pool[used] = t
	end
	return t
end

-- One stretch of a line: from `top` down `h` in a divider `high` tall, its alpha a0 at its top and a1 at its foot.
-- Its two colors are the divider's own, set again in place.
local function Put(self, cx, top, h, shade, a0, a1, high, pixel)
	if h <= 0 then return end
	local used = self.used + 1
	self.used = used
	local t = Piece(self, used)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", self.parent, "LEFT", cx, high / 2 - top)
	t:SetSize(pixel, h)
	local r, g, b, a = shade[1], shade[2], shade[3], shade[4]
	local foot, head = self.foot, self.head
	if not foot then
		foot, head = CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0)
		self.foot, self.head = foot, head
	end
	-- (A color's four fields, as ColorMixin:SetRGBA writes them.)
	foot.r, foot.g, foot.b, foot.a = r, g, b, a * a1
	head.r, head.g, head.b, head.a = r, g, b, a * a0
	-- (A vertical gradient runs from its foot, the first color, to its top.)
	t:SetGradient("VERTICAL", foot, head)
	t:SetShown(self.shown ~= false)
end

-- (Laid again where it was, at the size and scale it was, in the same shades: nothing is set.)
function Divider:Lay(x, tall)
	self.x, self.tall = x, tall
	if not self.spec then return self:Dress() end
	local spec, per = self.spec, UI.Per(self.parent)
	local at = self.laidAt
	if at and at[1] == x and at[2] == tall and at[3] == per then return end
	if not at then
		at = {}
		self.laidAt = at
	end
	at[1], at[2], at[3] = x, tall, per
	local pixel = (per and per > 0) and 1 / per or 1
	local high = math.floor(tall * (spec.tall or UI.DIVIDER.tall) / pixel + 0.5) * pixel
	local fade = spec.fade or UI.DIVIDER.fade
	local mid = math.floor(x / pixel + 0.5) * pixel
	self.used = 0
	for i, line in ipairs(spec.lines) do
		local cx, shade = mid + (line[1] or 0) * pixel, self.shades[i]
		if spec.dash then
			local on, off = spec.dash[1] * pixel, spec.dash[2] * pixel
			local count = math.max(1, math.floor((high + off) / (on + off)))
			local top = (high - (count * on + (count - 1) * off)) / 2
			for n = 0, count - 1 do
				local y = top + n * (on + off)
				local a = Fade((y + on / 2) / high, fade)
				Put(self, cx, y, on, shade, a, a, high, pixel)
			end
		else
			local ends = math.floor(high * fade / pixel + 0.5) * pixel
			Put(self, cx, 0, ends, shade, 0, 1, high, pixel)
			Put(self, cx, ends, high - 2 * ends, shade, 1, 1, high, pixel)
			Put(self, cx, high - ends, ends, shade, 1, 0, high, pixel)
		end
	end
	for n = self.used + 1, #self.pool do self.pool[n]:Hide() end
end

function Divider:SetShown(on)
	self.shown = on and true or false
	for n = 1, self.used or 0 do self.pool[n]:SetShown(self.shown) end
end
function Divider:Hide() self:SetShown(false) end

function UI.Divider(parent, tone)
	return setmetatable({ parent = parent, pool = {}, tone = tone }, Divider)
end
end

-- The menu, or a flyout of `parent` (a level of it).
local function MenuBuild(parent)
	local f = CreateFrame("Frame", nil, UIParent)
	f.parent = parent
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetClampedToScreen(true)
	-- Keep a margin from the screen's edge, so the menu's outline is visible all round and a scrolling list's
	-- half row at the foot doesn't look cut off by the screen.
	f:SetClampRectInsets(-MENU.margin, MENU.margin, MENU.margin, -MENU.margin)
	f:EnableMouse(true)   -- so a click between rows doesn't fall through
	f:SetIgnoreParentAlpha(true)   -- just asked for: solid over a faded or quiet screen
	f:Hide()
	-- The game's gamepad navigation (UI.PadShow): each level is handed to it as it opens, B steps back out of a
	-- flyout to its row, and out of the menu closes it.
	f.SmartNavigationCloseHandler = function()
		if f.parent then Fly.Shut(f.parent) else UI.CloseMenu() end
		return true
	end
	-- The housing (UI.MenuHousing): its rail as wide as the rows' pictures need (Fill).
	local parts = UI.MenuHousing(f)
	f.accent, f.rail, f.railRule = parts.accent, parts.rail, parts.railRule
	parts.Worn = MENU.Clamp
	MENU.Clamp(f, MENU.Out())
	-- Covers the outline where the menu joins its button (MenuPlace).
	f.gap = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	Theme.Paint(f.gap, C.panel, 1)
	-- The tab on its edge under the part it drops from (opts.from), over the outline. (Of the flat housing, so on
	-- its layer: a look's own ground has none.)
	f.tab = f:CreateTexture(nil, "BACKGROUND", nil, 7)
	f.tab:SetHeight(MENU.tab)
	f.tab:SetSnapToPixelGrid(true)
	f.tab:SetTexelSnappingBias(0)
	Theme.Paint(f.tab, Theme.Accent)
	f.tab:Hide()
	-- (The level knows how far its list scrolls: Fill works it out. The game's own count also takes in what hangs
	-- past the rows, such as a knob's glow, and would show a bar on a list that fits.)
	f.area = UI.ScrollArea(f, 100, 100, { range = function() return f.scrollRange or 0 end })
	f.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1)
	Theme.Paint(f.area.thumb, Theme.skin.metal, 0.75)
	f.rows = {}
	-- The header block (MENU.Header) and the foot are bands as dark as the rail: with the rail they frame the rows
	-- on three sides. The bands are the level's own textures, under the accent line at its left edge. What is
	-- written on the header is on a frame of its own, with the accent's line along its foot, fading to the right.
	f.headBand = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	f.headBand:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	f.headBand:SetPoint("TOPRIGHT", -MENU.edge, -MENU.edge)
	f.headBand:SetColorTexture(0, 0, 0, MENU.dark)
	f.headBand:Hide()
	-- The accent over the band, strongest at the left and gone at the right: the wash a row wears under the
	-- mouse, here at rest, so the block reads as the lit top of the menu.
	f.headWash = f:CreateTexture(nil, "BACKGROUND", nil, -4)
	f.headWash:SetAllPoints(f.headBand)
	f.headWash:SetColorTexture(1, 1, 1, 1)
	f.headWash:Hide()
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	head:SetPoint("TOPRIGHT", -MENU.edge, -MENU.edge)
	head:Hide()
	head.level, head.body, head.art = f, head, {}
	-- The name wears the theme's font, as a window's title does (it also renders the game's localized names).
	head.text = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.text:SetWordWrap(false)
	head.sub = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	head.value = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.value:SetJustifyH("RIGHT")
	head.value:SetWordWrap(false)
	head.context = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { justify = "RIGHT", wrap = false })
	head.line = head:CreateTexture(nil, "ARTWORK")
	head.line:SetPoint("BOTTOMLEFT")
	head.line:SetPoint("BOTTOMRIGHT")
	head.line:SetHeight(1)
	head.line:SetColorTexture(1, 1, 1, 1)
	f.head = head
	f.footBand = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	f.footBand:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	f.footBand:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge)
	f.footBand:SetColorTexture(0, 0, 0, MENU.dark)
	f.footBand:Hide()
	f.footRule = f:CreateTexture(nil, "ARTWORK")
	f.footRule:SetHeight(1)
	Theme.Paint(f.footRule, C.border, UI.RULE.line)
	f.footLeft = UI.Words(f, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	f.foot = UI.Words(f, UI.TYPE.detail, C.text, { justify = "RIGHT" })
	f.fade = f:CreateAnimationGroup()
	local alpha = f.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(0)
	alpha:SetToAlpha(1)
	alpha:SetDuration(MENU.fade)
	-- A menu that hangs from a row grows out of the row's edge as it fades in. The group is played backwards: it
	-- starts faded out and MENU.grow toward the row, and ends where the menu is placed (MENU.Grow sets the way).
	if not parent then
		f.grow = f:CreateAnimationGroup()
		local out = f.grow:CreateAnimation("Alpha")
		out:SetFromAlpha(1)
		out:SetToAlpha(0)
		out:SetDuration(MENU.fade)
		f.growMove = f.grow:CreateAnimation("Translation")
		f.growMove:SetDuration(MENU.fade)
	end

	-- Lays the level out from its list: the header block, the rows, the foot. Returns how many things it shows,
	-- the height of the rows in view, their whole height, and the y of the first row that is on.
	function f:Fill()
		local owner, opts = self.owner, self.opts
		local items = self.source
		if type(items) == "function" then items = items(owner) end
		self.list = items
		local flow, title, tools = MENU.Flow(self, items)
		local foot, total = opts.foot, nil
		if type(foot) == "function" then foot, total = foot(owner) end
		-- The foot: a strip that holds the tools, or the list's own foot line (opts.foot), or none.
		local footTall = (#tools > 0 and MENU.strip) or (foot and MENU.foot) or 0
		local headTall = MENU.HeadTall(self, title)
		self.headTall, self.footTall, self.footText = headTall, footTall, foot
		-- The screen's height in the menu's own units, and what of the menu is not rows.
		local at = opts.at or opts.row or owner
		local scale = at and at.GetEffectiveScale and at:GetEffectiveScale() or 0
		local screen = scale > 0 and UIParent:GetHeight() * UIParent:GetEffectiveScale() / scale or nil
		local around = 2 * MENU.margin + MENU.edge * 2 + 2 + headTall + footTall
		local height, wide, onY = MenuRows(self, flow, opts)
		local headWide = MENU.Header(self, title, #tools > 0)
		-- The rail runs from under the header to the foot. A level with nothing to put on it has none.
		local rail = self.railWidth
		self.rail:ClearAllPoints()
		self.rail:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - headTall)
		self.rail:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge + footTall)
		self.rail:SetWidth(max(rail, 1))
		self.rail:SetShown(rail > 0)
		self.railRule:SetShown(rail > 0)
		local toolsWide = MENU.Tools(self, tools)
		-- The foot's words at the left are the name of the tool under the mouse, else what the foot says at rest.
		-- The menu is wide enough for the longest of them, so no tool's name is ever cut.
		local saysWide = 0
		for _, tool in ipairs(tools) do
			self.footLeft:SetText(tool.text or "")
			saysWide = max(saysWide, StringWidth(self.footLeft))
		end
		MENU.Says(self)
		saysWide = max(saysWide, StringWidth(self.footLeft))
		self.foot:SetText(total or "")
		self.footRule:SetShown(footTall > 0)
		self.footBand:SetShown(footTall > 0)
		if footTall > 0 then
			wide = max(wide, (self.textX or MENU.inset) + MENU.inset + 12 + saysWide + StringWidth(self.foot) + toolsWide)
		end
		wide = max(wide, headWide)

		-- How tall a level may be, the same for every menu and flyout. Its list shows MENU.rows rows at most (rows
		-- of this level's height), and the whole level is never taller than MENU.share of the screen. A list that
		-- asks for a height of its own (SetScrollMode, opts.rows) has it, held to the screen. A list that fits is
		-- shown whole. A longer one scrolls: by the wheel, by its bar, and by the arrow keys, which bring the lit
		-- row into view. It shows whole rows and half of the next, so you see there is more, and its rows give up
		-- 8 to the bar: the width makes room for that.
		local asked = items.rows or opts.rows
		local rowTall = self.rowTall or MENU.row
		local most = (asked or MENU.rows) * rowTall
		if screen then most = min(most, (asked and screen or screen * MENU.share) - around) end
		local view = height
		if height > most then view = max(3, floor(most / rowTall)) * rowTall - rowTall / 2 end
		local scrolls = height > view
		self.scrollRange = scrolls and (height - view) or 0
		local cols = self.columns or 1
		local width = max(MENU.min, opts.width or 0, opts.fit and (owner:GetWidth() - MENU.edge * 2 + 2) or 0,
			min(MENU.max * cols, wide + (scrolls and 8 or 0)))
		self:SetSize(width + MENU.edge * 2, headTall + view + MENU.edge * 2 + 2 + footTall)
		self.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1 - headTall)
		self.area:SetSize(width, view)
		self.area.content:SetSize(width - (scrolls and 8 or 0), height)
		MENU.Spread(self, (width - (scrolls and 8 or 0)) / cols)
		if footTall > 0 then
			self.footBand:SetHeight(footTall)
			self.footRule:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge + footTall - 1)
			self.footRule:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge + footTall - 1)
			-- (The foot's words start at the rows' left edge.)
			self.footLeft:SetPoint("LEFT", self.footBand, "LEFT", self.textX or (MENU.edge + MENU.inset), 0)
			self.foot:SetPoint("RIGHT", self.footBand, "RIGHT", -MENU.tail, 0)
		end
		-- A face drawn for the first time can measure short as the rows are laid out ("Invite to gro..."). Once it
		-- is drawn, a row cut short lays the menu out again, once.
		if not self.again then C_Timer.After(0, function() self:Refit() end) end
		return #flow + #tools + (title and 1 or 0), view, height, onY
	end

	function f:Refit()
		if not self:IsShown() then return end
		local function Cut(holder)
			local cut = holder:IsShown() and holder.text:IsTruncated()
			return not issecretvalue(cut) and cut
		end
		local short = Cut(self.head)
		for _, row in ipairs(self.rows) do short = short or Cut(row) end
		if not short then return end
		self.again = true
		self:Fill()
		self.again = nil
		self.area:Update()
	end

	-- (The menu itself hears clicks for all its levels; a level going takes its flyouts with it.)
	f:SetScript("OnShow", function(self)
		if not self.parent then self:RegisterEvent("GLOBAL_MOUSE_DOWN") end
		UI.PadShow(self, true)
	end)
	f:SetScript("OnHide", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		Fly.Shut(self)
		UI.PadHideSoon(self)
		if not self.parent then
			secureRows:Clear()
			-- (The gamepad back where the menu was asked from, the next frame: unless its pick opened a window.)
			local back = self.opts and self.opts.padBack
			if back and UI.PadOn() then
				C_Timer.After(0, function()
					local manager = GamepadMode.FrameControlsManager
					local now = manager.isUIFocused and rawget(manager, "focusedFrame")
					if now and now ~= back and now:IsVisible() then return end
					UI.PadFocus(back)
				end)
			end
			-- The row it hung from is let go, whatever closed the menu.
			local held = self.held
			self.held = nil
			if held then MENU.Hold(held, false) end
		end
	end)
	f:SetScript("OnEvent", function(self, _, button)
		-- opts.keepOn: that button elsewhere doesn't close the menu (the right button turns the camera).
		if button ~= nil and self.opts.keepOn == button then return end
		-- A click on the owner is left to the owner, which toggles the menu. A menu at the cursor has no owner
		-- button. A menu that hangs from a row leaves a click on that row to the row.
		local row = self.opts.row
		local onOwner
		if row then
			onOwner = row:IsMouseOver()
		else
			onOwner = self.opts.side ~= "cursor" and self.owner:IsMouseOver()
		end
		if not Fly.Over(self) and not onOwner then UI.CloseMenu() end
	end)
	f:SetScript("OnUpdate", Shy.Clocked("ui: a menu open", function(self)
		if not self.parent then
			-- (The row it hangs from, or its owner, went out of sight: a list scrolled, a window closed.)
			if not (self.held or self.owner):IsVisible() then
				UI.CloseMenu()
				return
			end
			PlaceSecureRows()   -- every frame: the list may have scrolled or been refilled
		end
		Fly.Intent(self)
		MENU.Drain(self)
	end))
	return f
end

-- Flyouts. A row with entries of its own opens them in a menu beside it as the mouse comes onto it. That menu
-- stays while the mouse is on its way to it, across other rows on the way. A row the mouse comes onto any other
-- way takes over at once (Fly.Intent). The mouse leaving the menu leaves it all open; a
-- pick, a click elsewhere or Esc puts it away. A flyout opens on the side its parent did while that side has room
-- (the right at first), else on the other, and is kept on the screen.
function Fly.Shut(m)
	m.want = nil
	local row = m.opened
	m.opened = nil
	if m.child and m.child:IsShown() then m.child:Hide() end
	if row then MenuRowLook(row) end
end

-- The mouse is over the level m or a flyout of it.
function Fly.Over(m)
	while m and m:IsShown() do
		if m:IsMouseOver() then return true end
		m = m.child
	end
	return false
end

-- Beside its row, the row's top level with its first row, over its parent's outline (no gap to cross). Without
-- room under the row for the whole flyout, it is raised until its foot is MENU.margin above the screen's foot.
function Fly.Place(m, child, row)
	child.gap:Hide()
	child.tab:Hide()
	local accent = child.accent
	accent:ClearAllPoints()
	accent:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	accent:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	local scale = child:GetEffectiveScale()
	local screen = UIParent:GetRight() * UIParent:GetEffectiveScale()
	local need = (child:GetWidth() - MENU.edge) * scale
	local roomLeft, roomRight = (m:GetLeft() or 0) * scale, screen - (m:GetRight() or 0) * scale
	local leftward
	if m.leftward then
		leftward = roomLeft >= need or roomLeft > roomRight
	else
		leftward = roomRight < need and roomLeft > roomRight
	end
	child.leftward = leftward
	child:ClearAllPoints()
	local y = MENU.edge + 1
	local top = row:GetTop()
	if top then y = y + max(0, MENU.margin - (top + y - child:GetHeight())) end
	-- (A look's own ground stands past the frame: its line laps the row's end as that look says.)
	local W = UI.LookSays("menu") or nil
	if W and leftward then
		child:SetPoint("TOPRIGHT", row, "TOPLEFT", W.LAP - W.PAD[3], y)
	elseif W then
		child:SetPoint("TOPLEFT", row, "TOPRIGHT", W.PAD[1] - W.LAP, y)
	elseif leftward then
		child:SetPoint("TOPRIGHT", row, "TOPLEFT", (m:GetLeft() - row:GetLeft()) + MENU.edge, y)
	else
		child:SetPoint("TOPLEFT", row, "TOPRIGHT", (m:GetRight() - row:GetRight()) - MENU.edge, y)
	end
end

function Fly.Open(m, row)
	m.want = nil
	local child = m.child
	if child and child:IsShown() and m.opened == row then return end
	Fly.Shut(m)
	m.aimX = nil
	local item = row.item
	if item.later then
		local rows, columns = item.items.rows, item.items.columns
		item.items = item.later()
		item.items.rows = item.items.rows or rows
		item.items.columns = item.items.columns or columns
	end
	child = child or MenuBuild(m)
	m.child = child
	local opts = menu.opts
	child.owner, child.source, child.lit = menu.owner, item.items, nil
	child.opts = { font = opts.font, icon = opts.icon, art = opts.art, at = row }
	child:SetScale(m:GetScale())
	child:SetFrameLevel(m:GetFrameLevel() + 20)
	if child:Fill() == 0 then return end
	Fly.Place(m, child, row)
	child.area:SetVerticalScroll(0)
	child:Show()
	child.area:Update()
	child.fade:Stop()
	child.fade:Play()
	m.opened = row
	MenuRowLook(row)
end

-- The mouse came onto a row of level m. With no flyout open, the row's own opens at once. With one open, the row
-- waits (m.want) while the mouse is on its way to that flyout, and takes over the moment it is not (Fly.Intent).
-- The row is looked at here too, so one the mouse is not heading past takes over as the mouse arrives.
function Fly.Toward(m, row)
	local open = m.child and m.child:IsShown()
	if open and m.opened == row then
		m.want = nil
		return
	end
	if not open then
		if row.item.items and not row.item.disabled then Fly.Open(m, row) end
		return
	end
	local x, y = GetCursorPosition()
	m.want, m.stillAt = row, GetTime() + MENU.still
	m.sampleX, m.sampleY = x, y
	-- No leave point was recorded (a key opened the flyout, or the mouse came back out of it). The cursor's
	-- position is used as the leave point, so Fly.Intent treats the mouse as not heading to the flyout.
	if not m.aimX then m.aimX, m.aimY = x, y end
	Fly.Intent(m)
end

-- Whether the point (px, py) is inside the triangle a, b, c. A point on an edge is outside.
function Fly.Inside(px, py, ax, ay, bx, by, cx, cy)
	local d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
	local d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
	local d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
	return (d1 > 0 and d2 > 0 and d3 > 0) or (d1 < 0 and d2 < 0 and d3 < 0)
end

-- Every frame a row waits to take over from the open flyout (m.want). It is decided by where the mouse is and
-- where it is heading, not by how long it has been there:
--   The mouse is on its way to the flyout while it is inside the triangle from the point where it left the open
--   row (m.aimX, m.aimY) to the two near corners of the flyout, and each MENU.aimStep pixels it moved took it
--   toward the flyout, no steeper than MENU.aimSlope. The flyout stays and the row waits.
--   Anywhere else, or moving any other way, the row takes over at once: its flyout opens, or the open one shuts.
--   A mouse that stops inside the triangle keeps the flyout for MENU.still seconds, then the row takes over.
-- The heading is read by distance moved, so the frame rate does not change it. The same for a flyout on the left.
function Fly.Intent(m)
	-- (With no row waiting, the mouse is not read: an open menu does nothing on a frame.)
	local row = m.want
	if not row then return end
	local child = m.child
	if not (child and child:IsShown()) or child:IsMouseOver() then
		m.want, m.aimX = nil, nil
		return
	end
	-- The mouse left the waiting row for no other row (a heading, the gap between columns, off the menu): the
	-- flyout stays as it is.
	if not row.over then
		m.want = nil
		return
	end
	local x, y = GetCursorPosition()
	local scale = child:GetEffectiveScale()
	local top, bottom = child:GetTop(), child:GetBottom()
	local edge = child.leftward and child:GetRight() or child:GetLeft()
	if edge and top and bottom
		and Fly.Inside(x, y, m.aimX, m.aimY, edge * scale, top * scale, edge * scale, bottom * scale) then
		local dx, dy = x - m.sampleX, y - m.sampleY
		if dx * dx + dy * dy < MENU.aimStep * MENU.aimStep then
			if GetTime() < m.stillAt then return end
		else
			local gain = child.leftward and -dx or dx
			if gain > 0 and abs(dy) <= gain * MENU.aimSlope then
				m.sampleX, m.sampleY, m.stillAt = x, y, GetTime() + MENU.still
				return
			end
		end
	end
	m.want = nil
	if row.item.items and not row.item.disabled then Fly.Open(m, row) else Fly.Shut(m) end
end

-- A confirm row waiting for its second click: every frame the line under it shrinks with the time left. When the
-- wait is over the row shows its own words again.
function MENU.Drain(m)
	local row = m.armed and m.rows[m.armed]
	if not row then return end
	local item = row.item
	local left = item and item.armed and item.armed - GetTime() or 0
	if left <= 0 or not row:IsShown() then
		if item then item.armed = nil end
		m.armed = nil
		m:Fill()
		return
	end
	row.drain:SetWidth(max(1, row:GetWidth() * left / MENU.confirm))
end

-- The keyboard (menuKeys). MENU.focus is the level the keys act on: the menu itself when it opens, a flyout once
-- the right arrow or the mouse went into it. m.lit is the index of the row the keyboard lit in level m.

-- Lights row `index` of a level, puts out the one lit before, and scrolls the row into view.
function MENU.Light(m, index)
	m.lit = index
	for at, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local lit = at == index
		if row.lit ~= lit then
			row.lit = lit
			MenuRowLook(row)
		end
	end
	local row = m.rows[index]
	m.area:Reveal(row.y, row.y + row:GetHeight())
end

-- Lights the next row of a level down (1) or up (-1), past headings, dividers, greyed rows and rows that only say
-- something, round at the ends. Returns its item, or nil when the level has no row to light.
function MENU.Step(m, step)
	local rows, count = m.rows, 0
	while rows[count + 1] and rows[count + 1]:IsShown() do count = count + 1 end
	local at = m.lit or (step > 0 and 0 or count + 1)
	for _ = 1, count do
		at = at + step
		if at < 1 then at = count elseif at > count then at = 1 end
		local item = rows[at].item
		if not (item.divider or item.heading or item.disabled or item.info) then
			MENU.Light(m, at)
			return item
		end
	end
	return nil
end

-- A letter typed while the keyboard has a row lit: lights the first row whose words begin with what was typed.
-- Letters typed within MENU.typed seconds of each other are one word.
function MENU.Type(m, key)
	local now = GetTime()
	local typed = ((m.typedAt and now - m.typedAt < MENU.typed and m.typed) or "") .. key:lower()
	m.typed, m.typedAt = typed, now
	for index, row in ipairs(m.rows) do
		if not row:IsShown() then break end
		local item = row.item
		local text = item.text
		if text and not (item.disabled or item.info) and text:lower():sub(1, #typed) == typed then
			MENU.Light(m, index)
			break
		end
	end
end

-- A key pressed while a menu is open. True when the menu took it; false lets the game have it.
--   Up, Down     light the row above or below
--   Right        open the lit row's flyout and go into it; Left: close the flyout and go back
--   Enter        run the lit row. With no row lit it stays the game's (it opens chat)
--   a letter     with a row lit by the arrows: find a row by its first letters (MENU.Type). With no row lit,
--                letters stay the game's, so the keys you move with keep working while a menu is open
function MENU.Key(key)
	if not (menu and menu:IsShown()) then return false end
	local m = MENU.focus
	if not (m and m:IsShown()) then m = menu end
	MENU.focus = m
	local row = m.lit and m.rows[m.lit]
	if not (row and row:IsShown()) then row = nil end
	if key == "DOWN" or key == "UP" then
		return MENU.Step(m, key == "DOWN" and 1 or -1) ~= nil
	elseif key == "RIGHT" then
		if not (row and row.item.items and not row.item.disabled) then return false end
		Fly.Open(m, row)
		local child = m.child
		if child and child:IsShown() then
			MENU.focus = child
			MENU.Step(child, 1)
		end
		return true
	elseif key == "LEFT" then
		local up = m.parent
		if not up then return false end
		Fly.Shut(up)
		MENU.focus = up
		return true
	elseif key == "ENTER" then
		if not row then return false end
		row:GetScript("OnClick")(row, "LeftButton")
		return true
	elseif row and #key == 1 then
		MENU.Type(m, key)
		return true
	end
	return false
end

function UI.MenuOwner()
	return menu and menu:IsShown() and menu.owner or nil
end

-- True when frame is part of the menu (one of its rows).
function UI.InMenu(frame)
	while frame do
		local m = menu
		while m do
			if frame == m then return true end
			m = m.child
		end
		frame = frame:GetParent()
	end
	return false
end

function UI.CloseMenu()
	if not (menu and menu:IsShown()) then return end
	local owner, opts = menu.owner, menu.opts
	-- (Its flyouts first, each still over the level it hangs from: the gamepad's navigation goes back down them to
	-- where it was before the menu.)
	Fly.Shut(menu)
	menu:Hide()
	menuKeys:Hide()
	if Shy.Hover then
		Shy.Hover.Close()
		Shy.Hover.Restack()
	end
	if opts.onHide then opts.onHide(owner) end
end

function UI.Menu(owner, items, opts)
	opts = opts or {}
	-- Asked again by the owner it is open on, it closes. A menu at the cursor opens again instead. One that hangs
	-- from a row closes when asked by the same row, and moves when asked by another row of the same owner.
	local again = UI.MenuOwner() == owner
	if again and opts.row then
		again = menu.held == opts.row
	elseif again then
		again = opts.side ~= "cursor"
	end
	if again then
		if not opts.refill then
			UI.CloseMenu()
			return
		end
		-- A list that follows what you type: filled again where it stands, nothing lit. (Or one kept up to date:
		-- the row under the mouse stays lit.)
		local hovered
		for index, row in ipairs(menu.rows) do
			if row.over and row:IsShown() then hovered = index end
		end
		Fly.Shut(menu)
		menu.opts, menu.source, menu.lit = opts, items, nil
		if menu:Fill() == 0 then
			UI.CloseMenu()
			return
		end
		local row = hovered and menu.rows[hovered]
		local item = row and row.item
		if item and row:IsShown() and not (item.divider or item.heading or item.info) and row:IsMouseOver() then
			row.over = true
			MenuRowLook(row)
		end
		MenuPlace(opts)
		menu.area:SetVerticalScroll(0)
		menu.area:Update()
		return menu
	end
	UI.CloseMenu()
	menu = menu or MenuBuild()
	menu.owner, menu.opts, menu.source, menu.lit = owner, opts, items, nil
	-- (The keyboard acts on the menu itself until it goes into a flyout: MENU.Key.)
	MENU.focus = menu
	local count, view, height, onY = menu:Fill()
	if count == 0 then return end
	MenuPlace(opts)
	-- A long list opens scrolled to its current pick.
	menu.area:SetVerticalScroll(max(0, min(height - view, (onY or 0) - (view - MENU.row) / 2)))
	menu:Show()
	-- The hover of what it was opened on goes: the menu is what you read now. One kept up slips under it.
	if Shy.Hover then
		Shy.Hover.Close()
		Shy.Hover.Restack()
	end
	menu.area:Update()
	menu.fade:Stop()
	menu.grow:Stop()
	-- The row it hangs from is held down, and the menu grows out of the row's edge.
	local row = opts.row
	menu.held = row
	if row then
		MENU.Hold(row, true)
		MENU.Grow(opts)
	else
		menu.fade:Play()
	end
	-- (The gamepad's navigation starts on the current pick, as the list opens scrolled to it; else its first row.)
	local pick
	if onY then
		for _, each in ipairs(menu.rows) do
			if not each:IsShown() then break end
			if each.y == onY and not PAD.skip[each] then
				pick = each
				break
			end
		end
	end
	UI.PadFirst(menu, pick)
	menuKeys:SetShown(not InCombatLockdown())
	if opts.onShow then opts.onShow(owner) end
	return menu
end

function UI.MenuStep(step)
	if not (menu and menu:IsShown()) then return nil end
	return MENU.Step(menu, step)
end

function UI.MenuTake()
	local row = menu and menu:IsShown() and menu.lit and menu.rows[menu.lit]
	if not (row and row:IsShown()) then return false end
	row:GetScript("OnClick")(row, "LeftButton")
	return true
end

-- How many checkboxes of a row's submenu are on, and how many it has. For a row that says so at its right end:
--   entry:SetDetail(function(item) return ("%d of %d"):format(UI.MenuTicked(item)) end)
function UI.MenuTicked(item)
	local on, all = 0, 0
	for _, each in ipairs(type(item.items) == "table" and item.items or MENU.none) do
		if each.keep and each.on ~= nil and not each.slider then
			all = all + 1
			if IsOn(each) then on = on + 1 end
		end
	end
	return on, all
end

-- Gives the open menu a key, as its own keyboard does (MENU.Key lists the keys). True when the menu took it.
-- For an edit box that has the keyboard while its menu is open.
function UI.MenuKey(key) return MENU.Key(key) end

-- Menus built entry by entry, with the method names of Blizzard's MenuUtil descriptions.
--
--   UI.ContextMenu(owner, function(root) ... end, opts)   -- at the cursor; opts as UI.Menu's
--   UI.DropMenu(owner, function(root) ... end, opts)      -- under the owner
--   opts.clear (UI.ContextMenu)               -- the menu never covers the owner: under it at the cursor's x, or
--                                             -- above it when there is no room under it
--   opts.row = frame (both)                   -- the menu belongs to that row (a list's row, a tab, a button):
--                                             -- UI.ContextMenu hangs it beside the row, level with it, on the side
--                                             -- with room (MENU.Beside), never from the cursor and never over the
--                                             -- row. UI.DropMenu drops it from the row, flush. The row is shown
--                                             -- held down while the menu is open (MENU.Hold), an accent tab joins
--                                             -- the two, and the menu grows out of the row's edge. The row's own
--                                             -- tooltip is not shown while its menu is open. Asked again by the
--                                             -- same row the menu closes; asked by another row it moves there.
--                                             -- row.shySink = { region, ... }: moved a unit while it is held
--   root:CreateTitle(text)                    root:CreateDivider()
--   root:CreateSection(text)                  -- a heading over what follows; left out when nothing follows it
--   root:CreateButton(text, onClick)          -- returns the entry; entries created on it form a submenu
--   root:CreateCheckbox(text, isOn, toggle)   -- the menu stays open
--   root:CreateRadio(text, isOn, pick)
--   root:Count()                              -- entries written here so far (headings and dividers not counted)
--   entry:SetEnabled(false)                   entry:SetTooltip("hover text")
--                                             -- or a function(item) -> text: asked only as the mouse comes
--                                             -- onto the row (what a thing says now goes here, not on the row).
--                                             -- Either may give a hover's whole content (a table: Shy.Hover.Show)
--   entry:SetSub("a second line, dim")        entry:SetDetail("at the right, dim")
--   entry:SetValue("its current choice")      -- at the right, bright. A row whose submenu is radios shows the
--                                             -- picked one by itself.
--                                             -- each may be a function(item) -> words: asked once as the menu
--                                             -- is laid out, and once after a click that keeps the menu open.
--                                             -- Never on a frame: keep such a function cheap all the same.
--   entry:SetIcon(icon)                       -- a picture before the words (MENU.Art lists the forms; or a
--                                             -- function(item) -> icon)
--   entry:SetPrimary()                        -- the menu's main action: lit at rest
--   entry:SetColor(color)  entry:SetDanger()  -- the words' color; SetDanger: the warning color
--   entry:SetConfirm("Really abandon?")       -- asks before it acts: a second click runs it
--   entry:SetTool("options")                  -- not a row: a square button in the foot strip, with that glyph.
--                                             -- For the piece's settings, the screen's lock, Edit Mode.
--   entry:SetColumns(2)                       -- its submenu in columns (a long list of checkboxes)
--   root:CreateButton(text):SetEnabled(false) -- an empty list's one greyed row ("None yet"): never help
--   root:CreateSlider(text, min, max, step, get, set, opts)   -- a slider on a row; opts.format(value)
--   root:CreateChoice(text, options)          -- a few choices or actions side by side on one row
--   opts.columns (UI.ContextMenu, UI.DropMenu)                -- the menu itself in columns
--   entry:SetRightClick()                     -- a right click runs it too: onClick(item, owner, mouseButton)
--   entry:SetScrollMode(height)               -- submenu height before it scrolls
--   entry:SetLater(function(entry) ... end)   -- the submenu is written as it opens (one costly to work out)
--
-- How a menu is laid out (the same for every menu):
--   The header block. The title that leads the list names what the menu is about: title:SetIcon (its picture),
--     title:SetSub (a line of facts), title:SetValue (a value at its right). A title with a heading straight under
--     it (a piece's title, then its writer's own) becomes one header: the lower one is the name, and the upper one
--     its context (title:SetDetail sets a context directly). The context is written in the foot strip when the
--     menu has tools, else at the header's right.
--   The rows. Ticks and pictures are on a dark rail down the left. A list with both puts the ticks on the rail and
--     the pictures after it. A list with neither has no rail. A section is a rule with its name at its left end.
--   The foot strip. Tools, at its right. At its left: the context, or the name of the tool under the mouse.
--   Long lists. A menu or a submenu shows 20 rows of its list at most, and is never taller than two thirds of the
--     screen, whichever is less. A longer list scrolls: by the wheel, by its bar, and by Up and Down, which bring
--     the lit row into view. A scrolling list ends on half a row, so you see there is more. SetScrollMode (or
--     opts.rows) gives a list a height of its own, held to the screen. Columns are only for a list that asks for
--     them (SetColumns). A menu people open often should not scroll: keep it under 16 rows, and put a long or
--     secondary list in a submenu.
--   Sections. CreateSection heads a group of rows: a rule with its name. A CreateTitle further down than the top
--     of the list is drawn the same way. A section with no row under it is left out.
--   Keys, out of a fight: Up and Down light a row, Right opens its submenu, Left goes back, Enter runs the lit
--     row, Esc closes. With a row lit, letters find a row by its first letters.
--   The mouse. The row under the mouse has the hover band, and no other row of its level. A row whose submenu is
--     open has a fainter wash. An open submenu stays while the mouse travels to it; a row the mouse comes onto any
--     other way takes over at once (Fly.Intent).
--   Cost. A row is made once and kept. An open menu does nothing on a frame. A click that keeps the menu open
--     (a checkbox) repaints the rows that changed and lays nothing out (MENU.Repaint).
--
-- A menu written by several hands (a window's rows, then the addon's, then the box's) is tidied before it
-- opens: a section heading with nothing under it goes, and so do dividers that would stand at an end or
-- against another. So every writer may close its part with a divider and open it with a section, and
-- the menu reads as one.

local Entries = {}
Entries.__index = Entries

local function Entry(list, item)
	list[#list + 1] = item
	return setmetatable({ item = item }, Entries)
end

local function ListOf(self)
	if self.list then return self.list end
	self.item.items = self.item.items or {}
	return self.item.items
end

function Entries:CreateTitle(text) return Entry(ListOf(self), { heading = text }) end
function Entries:CreateSection(text) return Entry(ListOf(self), { heading = text, section = true }) end
function Entries:CreateDivider() return Entry(ListOf(self), { divider = true }) end
function Entries:Count()
	local n = 0
	for _, item in ipairs(ListOf(self)) do
		if not (item.heading or item.divider) then n = n + 1 end
	end
	return n
end
function Entries:CreateButton(text, onClick)
	return Entry(ListOf(self), { text = text, click = onClick })
end
function Entries:CreateCheckbox(text, isOn, toggle)
	return Entry(ListOf(self), { text = text, on = isOn, click = toggle, keep = true })
end
function Entries:CreateRadio(text, isOn, pick)
	return Entry(ListOf(self), { text = text, on = isOn, click = pick })
end
function Entries:SetEnabled(enabled) self.item.disabled = not enabled end
-- The row runs a protected action through a secure button (see "Secure rows" above); `after` runs once
-- the game has (not in a fight: the row is hidden there).
function Entries:SetSecure(attributes, after)
	self.item.secure, self.item.after = attributes, after
end
function Entries:SetTooltip(text) self.item.tip = text end
-- On a row: SetSub is a second, dimmer line, SetDetail dim words at the right, SetValue the row's current choice at
-- the right (brighter). On a title, they fill the header block: SetSub its line of facts, SetValue a value at its
-- right, SetDetail its context (what the menu belongs to). Each may be a function(item) -> words.
function Entries:SetSub(text) self.item.sub = text end
function Entries:SetDetail(text)
	if self.item.heading then self.item.context = text else self.item.detail = text end
end
function Entries:SetValue(text) self.item.value = text end
-- The menu's main action: it has a wash at rest and full-strength words, so it is read first.
function Entries:SetPrimary() self.item.primary = true end
-- The entry is a tool: a square button in the menu's foot strip with the glyph `glyph` (a UI.MenuGlyph name), not
-- a row. For what belongs to the whole piece or the screen (its settings, the lock, Edit Mode).
function Entries:SetTool(glyph) self.item.tool, self.item.glyph = true, glyph end
-- A choice row: `text` is its label, and each of `options` a segment at its right end:
--   { text = "Up", click = function(option, owner) end, on = isOn, keep = true, disabled = true }
-- With `on` (a value or a function), the segments are choices: the one that is on is marked, and the menu stays
-- open after a pick. Without it they are actions: a click runs one and closes the menu, unless it has keep = true.
function Entries:CreateChoice(text, options)
	return Entry(ListOf(self), { text = text, choice = options, info = true, keep = true })
end
function Entries:SetColor(color) self.item.color = color end
-- A row that can't be undone: its words and its wash under the mouse are the warning color.
function Entries:SetDanger() self.item.color, self.item.danger = C.bad, true end
-- The row asks before it acts: the first click shows `words` in the warning color and keeps the menu open, a
-- second click within MENU.confirm seconds runs it. Moving the mouse off the row cancels.
function Entries:SetConfirm(words) self.item.confirm = words end
-- The entries created on this one are laid out in `count` columns.
function Entries:SetColumns(count) ListOf(self).columns = count end
-- A slider on a row: `text` is its label, get() gives its value and set(value) takes one. The menu stays open.
-- opts.format(value) -> the words for a value.
function Entries:CreateSlider(text, minV, maxV, step, get, set, opts)
	return Entry(ListOf(self), { text = text, keep = true, info = true,
		slider = { min = minV, max = maxV, step = step, get = get, set = set, format = opts and opts.format } })
end
-- A picture before the words, as UI.Menu's item.icon (MENU.Art lists its forms). On a title it is the header
-- block's picture. A tick is always on the rail: in a list where a row has both a picture and a tick, the
-- pictures are drawn after the rail.
function Entries:SetIcon(icon) self.item.icon = icon end
-- The row answers a right click too; onClick is told which button (its third argument).
function Entries:SetRightClick(on) self.item.anyButton = on ~= false end
function Entries:SetScrollMode(height)
	ListOf(self).rows = max(4, floor(height / MENU.row))
end

-- A section heading with no entry straight under it (the next thing a heading, a divider or the end)
-- goes; a divider at either end, or straight after another or a section, goes too. Submenus the same.
-- (A title, CreateTitle, is the writer's own and stays as written.)
local function Tidy(list)
	local out = {}
	for index, item in ipairs(list) do
		local keep = true
		if item.section then
			-- (A section is kept for the rows under it. Tools are not rows: they go to the foot.)
			local at = index + 1
			while list[at] and list[at].tool do at = at + 1 end
			local next_ = list[at]
			keep = next_ ~= nil and not next_.heading and not next_.divider
		elseif item.divider then
			local last = out[#out]
			keep = last ~= nil and not last.divider and not last.section
		end
		-- A title with a heading straight under it: the two become one header. The lower one names what the
		-- menu is about and stays. The title above it becomes its context, at the header's right end. (A title with
		-- a line of facts is a whole header already: a section under it stays a section.)
		local above = keep and item.heading and out[#out] or nil
		if above and above.heading and not above.section and not (item.section and above.sub) then
			if above.heading ~= item.heading then item.context = item.context or above.heading end
			item.icon, item.section = item.icon or above.icon, nil
			out[#out] = nil
		end
		if keep then
			if item.items then Tidy(item.items) end
			out[#out + 1] = item
		end
	end
	while out[#out] and out[#out].divider do out[#out] = nil end
	for index = 1, #list do list[index] = out[index] end
	return list
end

-- A submenu written as it opens: write(entry) fills it as it would be filled at once, each time it is opened.
-- For one that is costly to work out, so the menu it stands in opens at once.
function Entries:SetLater(write)
	ListOf(self)
	self.item.later = function()
		local list = {}
		write(setmetatable({ list = list }, Entries))
		return Tidy(list)
	end
end

local function Written(owner, write, side, opts)
	local list = {}
	write(setmetatable({ list = list }, Entries))
	Tidy(list)
	local menuOpts = { side = side }
	for key, value in pairs(opts or {}) do menuOpts[key] = value end
	-- A row or a place that is not something on the screen is dropped here, once. The menu then opens as one
	-- without it, and nothing further in has to ask.
	for _, key in ipairs(MENU.PLACES) do
		local value = menuOpts[key]
		if value ~= nil and not (type(value) == "table" and type(value.GetEffectiveScale) == "function") then menuOpts[key] = nil end
	end
	return UI.Menu(owner, list, menuOpts)
end

function UI.ContextMenu(owner, write, opts)
	return Written(owner, write, "cursor", opts)
end

function UI.DropMenu(owner, write, opts)
	return Written(owner, write, "below", opts)
end

-- (For the parts after this one.)
P.Entries, P.MENU, P.MENU_CELL = Entries, MENU, MENU_CELL
