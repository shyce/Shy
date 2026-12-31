-- Shy.UI's menus: UI.Menu, UI.ContextMenu and UI.DropMenu, with their rows, submenus and keyboard control. The art of each
-- theme preset is in MenuDesigns.lua. Also here: UI.Pull (click or drag), UI.SecureOver (secure buttons over our widgets),
-- UI.MenuHousing and UI.Divider.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, abs, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.abs, math.floor, math.max, math.min
local PAD, PressLook, Sound = P.PAD, P.PressLook, P.Sound

-- UI.Menu opens a menu from a list of items. Most menus are easier to write with UI.ContextMenu or UI.DropMenu (near the
-- end of this file).
--
--   UI.Menu(owner, items, opts) -> the menu, or nil if it's empty or was closed. owner: the button or other frame the menu
--                         opens from. If its menu is open already, this closes it, unless opts says otherwise.
--   UI.CloseMenu()        a click elsewhere, Esc or hiding `owner` closes it too
--   UI.MenuOwner()        the `owner` the open menu was opened with, or nil
--
-- Put only actions and choices in a menu, no help text. What a row does goes in its tip, a fact about the list in the
-- title's second line, and the mouse and key hints in UI.KeyLegend. An empty list shows one disabled row.
--
-- `items` is a list, or a function returning one, called each time the menu is laid out:
--   { text = "Bank", click = function(item, owner, mouseButton) end }
--       detail = "1 free"       dim text at the right
--       detailColor = { r, g, b }   another color for it
--       sub = "Rogue, 24"       a dimmer second line
--       icon = file             on the left. For more forms see MENU.Art.
--       iconText = "AB"         text over the icon
--       color = { r, g, b }     the color of text and iconText
--       font = file             the text's font
--       on = true               or a function(item). With keep the row gets an on/off switch. Without, it's one of several
--                               choices, with a tick on the left when picked.
--       disabled = true
--       info = true             the row itself can't be clicked (rows with a slider or segments)
--       keep = true             the menu stays open after a click
--       tip = "..."             a tooltip
--       enter = function(item, row)   called when the mouse enters the row, for previews
--       items = { ... }         a submenu
--       secure = { ... }        see "Secure rows"
--   { heading = "ShyBags" }
--   { divider = true }
-- `opts`:
--   width    the least width
--   fit      true: at least as wide as the button
--   side     "below" (default, or above if there's no room), "above", "right", "cursor"
--   align    "RIGHT": lines up the right edges. "CENTER": centers it on the button.
--   join     true: no space between the menu and the button
--   at       a frame to place it at, instead of the button
--   from     the part of `at` it opens from (a split button's caret), marked with a line in the accent color
--   row      the row the menu is for (see UI.ContextMenu)
--   rows     how many rows to show before it scrolls (20)
--   font     a font object for the rows
--   icon     the icons' size (16). art: another size to draw them at.
--   foot     a line of text at the bottom, or a function(owner) returning the left and right text
--   keepOn   "RightButton": pressing that button elsewhere doesn't close the menu
--   refill   true: calling UI.Menu again updates the open menu instead of closing it
--   onShow, onHide   function(owner)
--   padBack  the frame that gets the gamepad focus back when the menu closes, unless the pick opened something
-- For an edit box that keeps the keyboard focus while its list is open:
--   UI.MenuStep(step) -> item   lights the next row down (1) or up (-1) that can be picked
--   UI.MenuTake()       clicks the lit row. Returns false if there is none.
--   UI.MenuKey(key)     handles a key as the menu does (MENU.Key). Returns true if it was used.

-- UI.MenuGlyph(name, color) -> an icon for a row. The names are the cells of the MenuGlyphs file, in order, eight per row.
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

-- Words used below: a "level" is the menu or one of its submenus (a "flyout"), always called `m`. A "style" is how menus look
-- in the current theme: a preset's design, or the look's copy of Blizzard's menus (UI.MenuStyle).
local MENU = {
	row = 20, tall = 32,              -- row height, and with a second line
	icon = 16, gap = 7,               -- icon size, space between a row's parts
	toolPad = 2,                      -- empty margin around a tool's glyph
	faceSize = 13,                    -- text size of rows that set a font
	rows = 20, min = 120, max = 440,  -- rows shown before scrolling, and a menu's least and most width
	share = 2 / 3,                    -- tallest a level gets, as a share of the screen
	fade = UI.MOTION.quick,           -- fade-in seconds
	edge = 2,                         -- space between a menu's frame and its rows
	tab = 3,                          -- thickness of the accent line for opts.from
	foot = 20,                        -- height of the line for opts.foot
	strip = 24, tool = 18,            -- height of the bottom strip with tools, and a tool button's size
	header = 24, headerTall = 42,     -- header height: only a name, or with a picture or second line
	portrait = 28,                    -- size of a header's picture (glyphs use `icon`)
	nameY = 5,                       -- from the header's top to the name, and from its bottom to the second line
	drain = 2,                       -- height of the line that shows how much time is left to confirm
	seg = 7, segGap = 2,              -- padding inside a segment, and the space between segments or tools
	colGap = 16,                      -- space between columns
	typed = 1,                        -- seconds until a typed letter starts a new word
	rowMost = 100,                    -- a right-clicked frame up to this tall is treated as a row
	-- Alphas in a design: of the highlight in each of a row's states, of an empty mark, and of the submenu arrow.
	BAND = { over = 1, down = 0.75, armed = 0.8, open = 0.6, primary = 0.45, picked = 0.34 },
	markOff = 0.9, arrow = 0.9,
	armed = 0.26,                     -- alpha of the warning color on a row waiting to be confirmed, in Blizzard's styles
	-- For Fly.Intent. aimStep is in screen pixels.
	still = 0.1,                     -- seconds the mouse may pause on its way to a submenu
	aimStep = 4,                      -- how far it moves before its direction is checked again
	aimSlope = 3,                     -- the most it may move up or down per pixel toward the submenu
	level = 10,                       -- the menu's frame level
	margin = 6,                       -- space to the screen's edge
	off = 3,                         -- space to the button or row it opens from
	lap = 2,                          -- how far a submenu overlaps its parent, so there's no gap to cross
	grow = 6,                         -- how far a menu slides out of its row as it opens (opts.row)
	confirm = 3,                      -- seconds to confirm
	slider = 110,                     -- a slider's width
	sliders = {},                     -- label and range -> a slider, shared by all menus
	none = {},                        -- an empty list
	PLACES = { "row", "at", "from" }, -- the options that must be frames
}

-- Many item fields can be a function(item) instead of a value.
function MENU.Say(value, item)
	if type(value) == "function" then return value(item) end
	return value
end

-- tip: text, or a table for Shy.Hover.Show.
function MENU.Tip(row, item, tip)
	if type(tip) == "table" then
		Shy.Hover.Show(row, tip, { side = "RIGHT", keep = false })
	else
		UI.Tip(row, item.text or "", tip, { side = "RIGHT" })
	end
end

-- Returns breaks[index] = true for each item that starts a new column. If the list has headings, columns only start at
-- one, picked to make them about equally tall. Tall(item) returns a height.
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

-- Finishes the rows once the width of a column is known: moves them into their columns, and fits the art that depends on the
-- width (dividers, headings and highlights).
function MENU.Spread(m, wide)
	local cols, style = m.columns, m.style
	local step = wide + m.colGap
	for _, row in ipairs(m.rows) do
		if row:IsShown() then
			if cols > 1 then
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", row.col * step, -row.y)
				row:SetWidth(wide)
			end
			if style.design then
				local item = row.item
				row.wide = wide
				if row.band then row.band:Fit(style, wide, row.high) end
				if item.divider then
					row.rule:Divide(row.body, style, wide, style.SIDE)
				elseif item.section then
					row.rule:After(row.body, style, wide, row.ruleFrom, row.ruleTo)
				end
			end
		end
	end
end

-- Returns the slider for a row (root:CreateSlider). Sliders are shared between menus, by label and range, and get the
-- item's get and set each time. So two items with the same label and range must have the same `format`.
-- slider.says: the width of its longest value.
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
		slider.says = UI.SliderSays(spec.min, spec.max, spec.step, spec.format)
		slider:SetSays(slider.says)
		-- The row has its mouse turned off, so the slider lights it.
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

-- Whether an item is an on/off row, shown with a switch instead of a tick.
function MENU.Switched(item)
	return item.keep == true and item.on ~= nil and not (item.choice or item.slider or item.items or item.tool)
end

-- Shows and returns a row's switch. The row handles the click, so its mouse is off.
function MENU.Switch(row)
	local switch = row.switch
	if not switch then
		local function On()
			local item = row.item
			local on = item and item.on
			if type(on) == "function" then on = on(item) end
			return on and true or false
		end
		local function Enabled() return not (row.item and row.item.disabled) end
		switch = UI.Switch(row.body, "", On, function() end, { enabled = Enabled })
		switch:EnableMouse(false)
		row.switch = switch
	end
	switch:Show()
	return switch
end

-- Hides a row's slider, unless another row is using it by now.
function MENU.Release(row)
	local widget = row.widget
	row.widget = nil
	if widget and widget:GetParent() == row.body then widget:Hide() end
end

-- Splits a level's items into rows, the title for the header (or nil) and the tools for the bottom strip. It drops
-- dividers and sections with no row below them, and dividers right above a heading.
-- `items` isn't changed, except that later headings are marked as sections. The two tables returned are reused by the next
-- call.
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
			-- Only a title at the top becomes the header. Later ones are drawn as sections.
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
	-- A menu with only tools shows them as rows, because a strip without rows looks broken.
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

local menu   -- the menu's frame, made on first use. Its submenu is menu.child, and so on.
local Fly = {}   -- submenu functions (below MenuBuild)

-- Catches the keyboard while a menu is open. Keys the menu doesn't use (MENU.Key) still reach the game.
-- SetPropagateKeyboardInput isn't allowed in combat, so this frame hides then. Esc closes the window under the menu
-- instead, which closes the menu too.
local menuKeys = CreateFrame("Frame", nil, UIParent)
menuKeys:SetSize(1, 1)
menuKeys:SetPoint("TOPLEFT")
menuKeys:Hide()
menuKeys:EnableKeyboard(true)
menuKeys:EnableGamePadButton(true)
-- For a gamepad outside the game's gamepad mode. In that mode the game moves between the rows itself (UI.PadShow).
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
menuKeys:SetScript("OnShow", function(self) self:EnableGamePadButton(not UI.PadOn()) end)

local function IsOn(item)
	local on = item.on
	if type(on) == "function" then on = on(item) end
	return on and true or false
end

-- The value at a row's right end: item.value, or else the picked choice in its submenu, or nil.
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

-- Paints a row for its state. On the row: over (hovered), lit (by the keyboard), down (pressed), on (picked or switched
-- on), ticks (it has a switch, despite the name).
local function MenuRowLook(row)
	local item = row.item
	local live = not item.disabled
	-- The row whose submenu is open gets the fainter `open` wash, unless the mouse is on it.
	local opened = row.level.opened == row
	local over, down = (row.over or (row.lit and not opened)) and live, row.down and live
	local open = opened and not over and live
	local armed = item.armed ~= nil
	local style = row.level.style
	row.drain:SetShown(armed)
	row.more:SetShown(item.items ~= nil)
	if not style.design then return MENU.GameRowLook(row, style, live, over, armed) end
	local picked = row.on and not row.ticks
	local BAND = MENU.BAND
	local alpha = (armed and BAND.armed) or (down and BAND.down) or (over and BAND.over) or (open and BAND.open)
		or (row.primary and BAND.primary) or (picked and BAND.picked) or 0
	local band = row.band
	if alpha > 0 and not band then
		band = UI.MenuBand(row, "BACKGROUND")
		band:On(row)
		row.band = band
	end
	if band then
		if alpha > 0 then band:Fit(style, row.wide, row.high) end
		band:Light(alpha, (armed or item.danger) and C.bad or nil)
	end
	MENU.Mark(row, style)
	if row.ticks and row.switch then row.switch:Refresh() end
	row.body:SetAlpha(live and 1 or 0.36)
	if live and not item.heading then row.text:SetAlpha((over or open or row.on or row.primary) and 1 or 0.84) end
	local step = down and 1 or 0
	if step ~= row.step then
		row.step = step
		row.body:SetPoint("TOPLEFT", step, -step)
		row.body:SetPoint("BOTTOMRIGHT", step, -step)
	end
end
MENU.RowLook = MenuRowLook

-- Whether an item has a box to pick or switch it with. In a design, on/off rows have a switch instead.
function MENU.Boxes(item, style)
	return item.on ~= nil and not (item.choice or item.slider or item.items or item.tool)
		and not (style.design and MENU.Switched(item))
end

-- The mark at a row's left end in a design: its box, filled in when it's picked.
function MENU.Mark(row, style)
	local name
	if row.on and not row.ticks then
		name = "on"
	elseif row.stated then
		name = "off"
	end
	local check = row.check
	check:SetShown(name ~= nil)
	if name and (row.mark ~= name or row.markFile ~= style.file) then
		UI.MenuCell(check, style, name, style.mark)
		Theme.Tint(check, Theme.Accent, name == "off" and MENU.markOff or 1)
	end
	local own = row.checkOwn
	local shown = style.own and name == "on" or false
	if shown and not own then
		own = row.body:CreateTexture(nil, "ARTWORK", nil, 1)
		own:SetPoint("CENTER", check)
		row.checkOwn = own
	end
	if own then
		own:SetShown(shown)
		if shown then UI.MenuCell(own, style, "onOwn", check:GetHeight()) end
	end
	row.mark, row.markFile = name, style.file
end

-- Sets what doesn't change with a row's state, when it's laid out: the submenu arrow, the fonts and the mark's place.
function MENU.ApplyStyle(row, style)
	local changed = row.style ~= style
	local more = row.more
	if changed and row.style and not row.style.design then MENU.ClearGameStyle(row) end
	row.style = style
	if not style.design then return MENU.ApplyGameStyle(row, style, changed) end
	row.check:ClearAllPoints()
	row.check:SetPoint("CENTER", row.body, "LEFT", style.MARK, 0)
	if not changed then return end
	UI.MenuCell(more, style, "arrow", style.more.size)
	more:ClearAllPoints()
	more:SetPoint("CENTER", row.body, "RIGHT", -style.MARK, 0)
	Theme.Tint(more, Theme.Accent, MENU.arrow)
end

-- Rows in a look that copies Blizzard's menus. `style` is the look's `menu` (UI.LookKind):
--   over      the hover art, added over the row      more    { file, size } of the submenu arrow
--   inks      text, off (disabled), title            font    a global font object's name
--   divider   { file, tall }
--   Tick(box, check, round)   sets a row's box and tick, square for on/off rows and round for choices
--   Put(textures, frame)      places its background on nine textures
--   PAD       how far that reaches past the frame: left, top, right, bottom
--   LAP       how far a submenu overlaps its row's end
--   MARK      from a row's left end to the middle of its box
--   WORDS     from a row's left end to its text, in a menu with boxes
--   HEAD      height of a section heading. What it has over MENU.row is space above the text.
-- As in Blizzard's menus, everything starts and ends at the row's ends (m.side is 0): the title, headings, boxes, values
-- and submenu arrows.
-- These rows aren't faded when disabled and don't move when pressed.
function MENU.ApplyGameStyle(row, style, changed)
	local stated = row.stated
	if stated and not row.box then row.box = row.body:CreateTexture(nil, "ARTWORK", nil, -1) end
	if row.box then row.box:SetShown(stated) end
	if stated then
		local round = not row.ticks
		if changed or row.round ~= round then
			row.round = round
			-- White first: style.Tick tints the art (UI.GameTint).
			Theme.Tint(row.check, 1, 1, 1, 1)
			style.Tick(row.box, row.check, round)
		end
		row.box:ClearAllPoints()
		row.box:SetPoint("CENTER", row.body, "LEFT", style.MARK, 0)
	end
	-- Before the colors: setting a font object also sets the text's color.
	row.value:SetFontObject(_G[style.font])
	row.detail:SetFontObject(_G[style.font])
	local off = row.item.disabled and style.inks.off
	Theme.Ink(row.value, off or C.text)
	Theme.Ink(row.sub, off or C.dim)
	if not changed then return end
	if row.band then row.band:Light(0) end
	if row.checkOwn then row.checkOwn:Hide() end
	row.mark = nil
	local more = row.more
	more:SetTexture(style.more.file)
	more:SetTexCoord(0, 1, 0, 1)
	more:SetSize(style.more.size, style.more.size)
	more:ClearAllPoints()
	more:SetPoint("RIGHT")
	Theme.Tint(more, 1, 1, 1, 1)
	UI.GameTint(more, 1, Theme.Look())
end
-- Removes what ApplyGameStyle set, before a design is applied.
function MENU.ClearGameStyle(row)
	row.round = nil
	if row.box then row.box:Hide() end
	if row.glow then row.glow:Hide() end
	row.wash:Hide()
	UI.GameTint(row.check, false)
	UI.GameTint(row.more, false)
	-- The fonts and colors MenuRow gave them.
	row.value:SetFont(Shy.FONT_ROUNDED, UI.TYPE.detail, "")
	row.detail:SetFont(Shy.FONT_ROUNDED, UI.TYPE.detail, "")
	Theme.Ink(row.value, C.text)
	Theme.Ink(row.sub, C.dim)
end
-- Does the work of MenuRowLook for these rows.
function MENU.GameRowLook(row, style, live, over, armed)
	local item = row.item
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
		if over and row.glowFile ~= style.over then
			row.glowFile = style.over
			glow:SetTexture(style.over)
			UI.GameTint(glow)
		end
		glow:SetShown(over and true or false)
	end
	row.check:SetShown(row.on and row.stated or false)
	row.body:SetAlpha(1)
	-- "own": the text's color isn't changed.
	local ink = (item.heading or item.color or armed) and "own" or (live and "text" or "off")
	if ink ~= row.inked then
		row.inked = ink
		if ink ~= "own" then Theme.Ink(row.text, style.inks[ink]) end
	end
	if row.step ~= 0 then
		row.step = 0
		row.body:SetPoint("TOPLEFT", 0, 0)
		row.body:SetPoint("BOTTOMRIGHT", 0, 0)
	end
end

-- Updates an open level after a click without laying it out again: ticks, switches, segments, tools, and text that comes
-- from a function. Returns false if it does have to be laid out again: its list, an icon or the header is a function, or
-- a text no longer fits.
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

-- Updates a level and those above it after a click that keeps the menu open.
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

-- Lights the row under the mouse again. Call it after m:Fill(), which clears the hover: the game sends no OnEnter if the
-- mouse didn't move.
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
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")   -- OnClick ignores the right button unless SetRightClick was used
	row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	row.wash:Hide()
	-- The content is on a separate frame, so it can move when the row is pressed.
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
	row.value = UI.Words(body, UI.TYPE.detail, C.text, { justify = "RIGHT", wrap = false })
	row.context = UI.Words(body, UI.NameFont(UI.TYPE.tiny), C.dim, { justify = "RIGHT", wrap = false })
	row.check = body:CreateTexture(nil, "ARTWORK")
	row.drain = row:CreateTexture(nil, "BORDER")   -- see MENU.Drain
	row.drain:SetPoint("BOTTOMLEFT")
	row.drain:SetHeight(MENU.drain)
	Theme.Paint(row.drain, C.bad, 1)
	row.segs = {}   -- a choice row's segments (MENU.Segments)

	row:SetScript("OnEnter", function(self)
		self.over = true
		local m = self.level
		-- The mouse takes over from the keyboard.
		MENU.focus = m
		local lit = m.lit and m.rows[m.lit]
		if lit and lit ~= self then
			m.lit, lit.lit = nil, false
			MenuRowLook(lit)
		end
		MenuRowLook(self)
		local item = self.item
		local tip = not item.items and MENU.Say(item.tip, item) or nil
		if tip then MENU.Tip(self, item, tip) end
		if item.enter then item.enter(item, self) end
		-- With a gamepad, submenus open on A or by moving toward them, not just by passing the row.
		local at = UI.PadAt()
		if not (at and (at == self or at.widget == self)) then Fly.Toward(m, self) end
	end)
	row:SetScript("OnLeave", function(self)
		self.over, self.down = false, false
		MenuRowLook(self)
		-- For Fly.Intent: where the mouse left the row whose submenu is open.
		local m = self.level
		if m.opened == self then m.aimX, m.aimY = GetCursorPosition() end
		local item = self.item
		if item and item.tip then UI.TipHide(self) end
		-- Leaving a row that waits to be confirmed cancels it.
		if item and item.armed then
			item.armed, self.level.armed = nil, nil
			if self.level:IsShown() then self.level:Fill() end
		end
	end)
	row:SetScript("OnMouseDown", function(self) self.down = true; MenuRowLook(self) end)
	row:SetScript("OnMouseUp", function(self) self.down = false; MenuRowLook(self) end)
	row.more = body:CreateTexture(nil, "ARTWORK")   -- the submenu arrow

	row:SetScript("OnClick", function(self, mouseButton)
		PAD.pressed = (PAD.pressed or 0) + 1   -- for UI.PadAudit
		local item, owner = self.item, menu.owner
		if item.disabled then return end
		if mouseButton == "RightButton" and not item.anyButton then return end
		if item.items then
			Fly.Open(self.level, self)
			return
		end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		-- The secure button over the row takes its clicks. One only gets here in combat, when that button is hidden.
		if item.secure and not item.click then return end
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
			-- The tooltip can have changed.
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

-- Draws an icon for a row, header or tool. An icon is one layer or a list of layers, bottom first. A layer is one of:
--   file
--   { file, color }                    color: { r, g, b } or a color function
--   { atlas = name }
--   { hover = name, color }            a glyph of Shy.Hover
-- A layer with a file can also have coords = { left, right, top, bottom } to crop it.
-- art: the list of textures to use, made on `parent` as needed. x: from the parent's left to the icon's middle.
-- glyph: another size for cropped files and Shy.Hover glyphs. trim: true crops the border off whole icon files.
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
			if Shy.Hover then Shy.Hover.Glyph(t, set.hover) end
			color, drawn = layer[1], glyph or size
		else
			UI.Mipped(t, file)
			-- Always set the coords: they can be left over from an atlas or an earlier crop.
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

local function MenuRowArt(row, item, icon, x, drawn)
	MENU.Art(row.art, row.body, icon, x, drawn)
	row.iconText:SetText(item.iconText or "")
	row.iconText:ClearAllPoints()
	row.iconText:SetPoint("CENTER", row.body, "LEFT", x, 0)
	Theme.Ink(row.iconText, item.color or C.text)
end

-- A font string's width. A font that hasn't been drawn yet measures as 0, so then it's a guess from the letter count.
local function StringWidth(fs)
	local width = fs:GetStringWidth()
	if (not width or width == 0) then
		local text = fs:GetText()
		-- 7.5 is about the width of a bold capital at size 11. Too much is better than cut text.
		if text and text ~= "" then width = #text * 7.5 end
	end
	return width or 0
end

-- Changes a text from `old` to `new` in a row that's already laid out. Returns false if the row must be laid out again,
-- because the text appeared, disappeared or is wider than `room` (default: the old text's width).
function MENU.Resay(fs, new, old, room)
	if new == old then return true end
	if new == nil or old == nil then return false end
	room = room or StringWidth(fs)
	fs:SetText(new)
	return StringWidth(fs) <= room + 0.5
end

-- The width to reserve for a text. live: it can change while the menu is open, so its digits are measured as 8s, the
-- widest. "11 of 22" can then become "18 of 22" without moving anything. Text with | codes is measured as it is.
function MENU.Room(fs, text, live)
	local wide = StringWidth(fs)
	if live and type(text) == "string" and text:find("%d") and not text:find("|", 1, true) then
		fs:SetText((text:gsub("%d", "8")))
		wide = max(wide, StringWidth(fs))
		fs:SetText(text)
	end
	return wide
end

-- Rows are reused, so always give them a font object. A row given a file with SetFont would keep it in later menus.
local menuFaces = { made = 0 }   -- font file -> font object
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

-- The segments of a choice row (root:CreateChoice).
function MENU.SegmentLook(seg)
	local live = not seg.option.disabled
	local lit = (seg.on or seg.over) and live
	seg.fill:SetShown(lit)
	seg.line:SetShown(seg.on == true)
	Theme.Ink(seg.text, lit and C.text or C.dim)
	seg:SetAlpha(live and 1 or 0.36)
end

-- A segment's OnClick.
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

-- Places a row's segments, ending `tail` from its right end. Returns their total width.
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

-- Tools are the square buttons in the bottom strip (entry:SetTool). Hovering one shows its name on the left of the strip.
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

-- Sets the text at the bottom left: the hovered tool's name (m.said), opts.foot, or the title's context if there are tools.
function MENU.Says(m)
	local title = m.title
	local context = m.toolItems and #m.toolItems > 0 and title and title.context or nil
	m.footLeft:SetText(m.said or m.footText or context or "")
	Theme.Ink(m.footLeft, m.said and C.text or C.dim)
end

-- A tool's OnClick.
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

-- Places a level's tools from the right. Returns their total width, with the padding.
function MENU.Tools(m, tools)
	m.tools = m.tools or {}
	local x = MENU.edge + max(0, m.side - MENU.toolPad)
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

-- Whether an icon is a small glyph (a cropped file or one of Shy.Hover's) and not a full picture.
function MENU.IsGlyph(icon)
	if type(icon) ~= "table" then return false end
	local first = type(icon[1]) == "table" and icon[1] or icon
	return (first.coords or first.hover) ~= nil
end

-- Returns the header's height, 0 without a title. It sets m.headIcon and m.headSub for MENU.Header.
function MENU.HeadTall(m, title)
	m.headIcon, m.headSub = nil, nil
	if not title then return 0 end
	local icon, sub = MENU.Say(title.icon, title), MENU.Say(title.sub, title)
	m.headIcon, m.headSub = icon, sub
	return (sub or (icon and not MENU.IsGlyph(icon))) and MENU.headerTall or MENU.header
end

-- Lays out the header: title.icon, title.heading, title.sub (a second line), title.value (at the right) and title.context
-- (what the menu belongs to). With `strip` the context is left out, since the bottom strip shows it.
-- Call it after MenuRows, which sets where the rows' text starts. Returns the width it needs, 0 without a title.
function MENU.Header(m, title, strip)
	local head = m.head
	head:SetShown(title ~= nil)
	head.item = title
	if not title then return 0 end
	local icon, sub = m.headIcon, m.headSub
	local value = MENU.Say(title.value, title)
	m.saidHead = value
	local context = not strip and title.context or nil
	local tall = m.headTall
	local style, side = m.style, m.side
	local tail = style.design and side or m.tail
	-- A glyph is lined up with the rows' marks, and the name with their text.
	local x = side
	if icon and MENU.IsGlyph(icon) then
		MENU.Art(head.art, head, icon, side + MENU.icon / 2, MENU.icon)
		x = max(m.textX, side + MENU.icon + MENU.gap)
	else
		MENU.Art(head.art, head, icon, side + MENU.portrait / 2, MENU.portrait, nil, true)
		if icon then x = side + MENU.portrait + MENU.gap end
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
	-- In a design the title is on the look's title bar, which can have a bright color.
	if style.design then
		Theme.Ink(name, UI.TitleInk(C.text))
	else
		Theme.Ink(name, style.inks.title)
	end
	head:SetHeight(tall)
	return x + need + tail
end

-- Lays out a level's rows. `items` comes from MENU.Flow. Returns the total height, the width needed, and the y of the
-- first row that is on (or nil).
local function MenuRows(m, items, opts)
	local size = opts.icon or MENU.icon
	-- If any row has a mark, all icons and texts start to the right of the marks.
	local icons = m.icons or {}
	m.icons = icons
	wipe(icons)
	local pictured, stated = false, false
	local style = m.style
	-- If any row has a submenu, all rows leave room for the arrow, so their values line up.
	local slot = 0
	m.secures = 0   -- how many secure rows (PlaceSecureRows)
	-- m.whole: MENU.Repaint can't update this level, because an icon or the header is a function.
	local title = m.title
	m.whole = title ~= nil and (type(title.icon) == "function" or type(title.sub) == "function")
	for index, item in ipairs(items) do
		if item.secure then m.secures = m.secures + 1 end
		if type(item.icon) == "function" then m.whole = true end
		icons[index] = MENU.Say(item.icon, item) or false
		if not (item.heading or item.divider) then
			pictured = pictured or (icons[index] or item.iconText) and true or false
			-- A design also has a mark on a picked row with a submenu, a slider or segments.
			stated = stated or MENU.Boxes(item, style) or (style.design and item.on ~= nil and not MENU.Switched(item)) or false
			if item.items then slot = style.more.size end
		end
	end
	local side = style.SIDE or 0                    -- from a row's ends to its content
	local icon = stated and style.WORDS or side     -- where the icons start
	local artX = icon + size / 2
	local textX = pictured and icon + size + MENU.gap or icon
	local tail = side + slot
	local y, wide, onY = 0, 0, nil
	m.side, m.tail, m.textX = side, tail, textX
	m.rowTall = max(MENU.row, pictured and (size + 6) or 0)   -- a row without a second line
	local total = 0
	local function Tall(item)
		if item.divider then return style.divider.tall end
		if item.heading then return max(style.HEAD, item.icon and (size + 4) or 0) end
		return max(item.sub and MENU.tall or MENU.row, pictured and (size + 6) or 0)
	end
	for _, item in ipairs(items) do total = total + Tall(item) end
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
		row.ticks = plain and MENU.Switched(item)
		row.stated = plain and MENU.Boxes(item, style)
		row.primary = plain and item.primary == true and not item.disabled
		local height = Tall(item)
		row.high = height
		local lift = item.sub and 6 or 0
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		-- With columns, MENU.Spread sets the place and width.
		if cols == 1 then row:SetPoint("RIGHT") end
		row:SetHeight(height)
		row:EnableMouse(plain and not item.info)
		MENU.ApplyStyle(row, style)

		local text = row.text
		text:ClearAllPoints()
		text:SetAlpha(1)
		-- item.armed: when the time to confirm runs out.
		local armed = plain and item.confirm and item.armed and item.armed > GetTime()
		local font = style.font and _G[style.font]
		if item.heading then
			text:SetFontObject(font or UI.NameFont(UI.TYPE.small))
			local x = item.icon and artX + size / 2 + MENU.gap or side
			text:SetPoint("LEFT", x, style.design and 0 or (item.icon and 0 or (MENU.row - height) / 2))
			Theme.Ink(text, style.design and item.section and C.dim or style.inks.title)
			text:SetText(item.heading)
			row.ruleFrom = x + StringWidth(text) + MENU.gap
			row.ruleTo = side + (item.context and tail - side or 0)
		else
			text:SetFontObject(item.font and MenuFace(item.font) or opts.font or font or UI.NameFont(UI.TYPE.note))
			text:SetPoint("LEFT", textX, lift)
			Theme.Ink(text, armed and C.bad or item.color or style.inks.text)
			text:SetText((armed and item.confirm) or item.text or "")
		end
		row.inked = nil
		-- A design's lines are placed in MENU.Spread, once the row's width is set.
		if item.divider and not style.design then row.rule:Art(row.body, style.divider) else row.rule:Hide() end
		local sub = plain and MENU.Say(item.sub, item) or nil
		row.sub:SetText(sub or "")
		row.sub:SetPoint("LEFT", textX, -7)
		local context = item.heading and item.context or nil
		row.context:SetText(context or "")
		row.context:ClearAllPoints()
		row.context:SetPoint("RIGHT", -tail, 0)
		if context then row.ruleTo = row.ruleTo + StringWidth(row.context) + MENU.gap end

		if (plain or item.heading) and (icons[index] or item.iconText) then
			MenuRowArt(row, item, icons[index] or nil, artX, opts.art or size)
		else
			for _, t in ipairs(row.art) do t:Hide() end
			row.iconText:SetText("")
		end

		-- From the right: a switch, slider or caret, then the value, then the detail. `right` is where the next one ends.
		local right = item.items and tail or side
		local switch = row.ticks and not row.stated and MENU.Switch(row) or nil
		if row.switch then row.switch:SetShown(switch ~= nil) end
		if switch then
			switch:ClearAllPoints()
			switch:SetPoint("RIGHT", row.body, "RIGHT", -side, 0)
			switch:Refresh()
			right = side + switch:GetWidth() + MENU.gap
		end
		-- The said and room fields are for MENU.Repaint.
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
		Theme.Ink(row.detail, (item.disabled and style.inks.off) or item.detailColor or C.dim)
		row.roomDetail = detail and MENU.Room(row.detail, detail, type(item.detail) == "function") or nil
		if detail then right = right + row.roomDetail + MENU.gap end

		MENU.Release(row)
		if plain and item.slider then
			local slider = MENU.Slider(item)
			slider:SetParent(row.body)
			slider:ClearAllPoints()
			slider:SetPoint("RIGHT", -side, 0)
			slider:Show()
			slider:Refresh()
			slider.row, row.widget = row, slider
			right = side + MENU.slider + slider.says + MENU.gap
		end
		-- The last segment's text lines up with the values, so its background reaches MENU.seg past them.
		local segments = plain and item.choice and MENU.Segments(row, item, max(0, tail - MENU.seg)) or 0
		if segments > 0 then
			right = right + segments + MENU.gap
		else
			for _, seg in ipairs(row.segs) do seg:Hide() end
		end

		local need = textX + max(StringWidth(text), StringWidth(row.sub)) + right + (right > tail and MENU.gap or 0)
		if context then need = need + MENU.gap * 2 + StringWidth(row.context) end
		wide = max(wide, need)
		if not item.heading then text:SetPoint("RIGHT", -right, lift) end

		-- The gamepad stops on rows that can be picked, and on the segments of a choice row instead of the row itself. It
		-- never goes into a slider (see UI.PadEdge below).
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
	-- A design's rows already have space at their ends.
	m.colGap = max(0, MENU.colGap - side)
	return tallest, wide * cols + m.colGap * (cols - 1), onY
end

-- Shows opts.row as pressed while its menu is open. Our buttons and UI.RowLight rows use their normal pressed look. Any other
-- frame gets a dark background, and the regions in row.shySink move one unit down and right. Those must have one anchor.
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

-- Slides and fades the menu out of its row. menu.towardX and menu.towardY give the direction to the row. The animation
-- plays backwards, so it ends with the menu in its real place.
function MENU.Grow()
	menu.growMove:SetOffset((menu.towardX or 0) * MENU.grow, (menu.towardY or 0) * MENU.grow)
	menu.grow:Play(true)
end

-- Whether `frame` is the row the open menu belongs to (opts.row), or is inside it. Its tooltip shouldn't show then.
function UI.MenuHolds(frame)
	local row = menu and menu:IsShown() and menu.held
	while row and frame do
		if frame == row then return true end
		frame = frame.GetParent and frame:GetParent() or nil
	end
	return false
end

-- Returns the frame a menu at `at` takes its scale from: the HUD piece it's in, or `at` itself. Some buttons in a piece
-- have a larger scale than the piece, and their menu shouldn't.
function MENU.ScaleFrom(at)
	local HUD = Shy.HUD
	return HUD and HUD.PieceOver and HUD.PieceOver(at) or at
end
-- The factor to turn sizes in `frame`'s units into the menu's.
function MENU.From(frame)
	local its, ours = frame:GetEffectiveScale(), menu:GetEffectiveScale()
	return its == ours and 1 or its / ours
end

-- Places the menu next to its row (opts.row) and never over it: to the right, or else the left, or else below or above.
-- It doesn't depend on the cursor, so a row's menu always opens in the same place.
-- Returns false if the row has no position yet.
function MENU.Beside(row)
	local left, right, top, bottom = row:GetLeft(), row:GetRight(), row:GetTop(), row:GetBottom()
	if not (left and right and top and bottom) then return false end
	local k = MENU.From(row)
	left, right, top, bottom = left * k, right * k, top * k, bottom * k
	local toMenu = UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
	local screenWide, screenTall = UIParent:GetRight() * toMenu, UIParent:GetTop() * toMenu
	local wide, tall = menu:GetWidth(), menu:GetHeight()
	-- The background reaches past the frame, so its edges are what has to clear the row and the screen.
	local pad = MENU.housed[menu].pad
	local need = wide + pad[1] + pad[3] + MENU.off + MENU.margin
	if screenWide - right >= need or left >= need then
		local leftward = screenWide - right < need
		-- The background's top is level with the row's. Up or down to stay MENU.margin inside the screen.
		local lift = max(0, MENU.margin - (top - tall - pad[2] - pad[4]))
		lift = lift - max(0, top + lift - (screenTall - MENU.margin))
		menu.leftward = leftward
		menu.towardX, menu.towardY = leftward and 1 or -1, 0
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", row, leftward and "TOPLEFT" or "TOPRIGHT",
			leftward and -MENU.off - pad[3] or MENU.off + pad[1], lift - pad[2])
		return true
	end
	local up = bottom - MENU.off - tall - pad[2] - pad[4] < MENU.margin and screenTall - top > bottom
	local shift = min(0, screenWide - MENU.margin - (left + wide + pad[3]))
	shift = shift + max(0, MENU.margin + pad[1] - (left + shift))
	menu.leftward = nil
	menu.towardX, menu.towardY = 0, up and -1 or 1
	menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", row, up and "TOPLEFT" or "BOTTOMLEFT", shift,
		up and MENU.off + pad[4] or -MENU.off - pad[2])
	return true
end

local function MenuPlace(opts)
	local at = opts.at or opts.row or menu.owner
	menu:SetScale(MENU.ScaleFrom(at):GetEffectiveScale() / UIParent:GetEffectiveScale())
	local k = MENU.From(at)
	menu:ClearAllPoints()
	local side, right, center = opts.side or "below", opts.align == "RIGHT", opts.align == "CENTER"
	local function Corner(edge) return center and edge or edge .. (right and "RIGHT" or "LEFT") end
	menu.tab:Hide()
	menu.leftward = nil
	if side == "cursor" and (opts.row or opts.beside) and MENU.Beside(opts.row or at) then return end
	-- How far the background reaches past the frame. The menu is moved by that, so it doesn't cover the button.
	local pad = MENU.housed[menu].pad
	if side == "cursor" then
		local x, y = GetCursorPosition()
		local scale = menu:GetEffectiveScale()
		x, y = x / scale, y / scale
		local left, top, right = at:GetLeft(), at:GetTop(), at:GetRight()
		if left and top and right then left, top, right = left * k, top * k, right * k end
		local tall = (at:GetHeight() or 0) * k
		-- opts.clear: below the button, or above it if there's no room.
		if opts.clear and left and top and tall > 0 then
			local up = top - tall - menu:GetHeight() - pad[2] - pad[4] < MENU.margin
			menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "TOPLEFT" or "BOTTOMLEFT", x - left,
				up and MENU.off + pad[4] or -MENU.off - pad[2])
			return
		end
		local edge = UIParent:GetRight() * UIParent:GetEffectiveScale() / scale
		local high = menu:GetHeight() + pad[2] + pad[4]
		local leftward = x + menu:GetWidth() + pad[1] + pad[3] > edge - MENU.margin
		local out = leftward and -pad[3] or pad[1]
		-- On a frame as tall as a row, the menu's top is level with the frame's top, and it moves with the frame.
		if left and top and right and tall > 0 and tall <= MENU.rowMost and x >= left and x <= right then
			local lift = max(0, MENU.margin - (top - high))
			menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", at, "TOPLEFT", x - left + out, lift - pad[2])
			return
		end
		local lift = max(0, MENU.margin - (y - 2 - high))
		menu:SetPoint(leftward and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x + (leftward and -2 or 2) + out, y - 2 - pad[2] + lift)
		return
	end
	local height, below = menu:GetHeight(), (at:GetBottom() or 0) * k
	if side == "below" and below < height + pad[2] + pad[4] + MENU.margin and (at:GetTop() or 0) * k > below then side = "above" end
	-- opts.from: the menu touches the button, and menu.tab marks the part it opened from. opts.join: it touches the button.
	-- Otherwise there are MENU.off units between them.
	local from = side ~= "right" and (opts.from or (not opts.join and opts.row)) or nil
	local off = (from or opts.join) and 0 or MENU.off
	-- The side of the background is level with the side of the button.
	local clear = (center and 0) or (right and -pad[3]) or pad[1]
	local tab = menu.tab
	tab:SetShown(from ~= nil and menu.style.design == true)
	tab:ClearAllPoints()
	if from then
		local edge = side == "above" and "BOTTOM" or "TOP"
		local onIt = side == "above" and "TOP" or "BOTTOM"
		tab:SetHeight(MENU.tab)
		tab:SetPoint(edge .. "LEFT", from, onIt .. "LEFT")
		tab:SetPoint(edge .. "RIGHT", from, onIt .. "RIGHT")
	end
	menu.towardX, menu.towardY = side == "right" and -1 or 0, (side == "above" and -1) or (side == "right" and 0) or 1
	if side == "right" then
		local up = below < height
		menu:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", at, up and "BOTTOMRIGHT" or "TOPRIGHT", off + pad[1], up and pad[4] or -pad[2])
	elseif side == "above" then
		menu:SetPoint(Corner("BOTTOM"), at, Corner("TOP"), clear, off + pad[4])
	else
		menu:SetPoint(Corner("TOP"), at, Corner("BOTTOM"), clear, -off - pad[2])
	end
end

-- UI.Pull tells clicks from drags. A press is a drag once the mouse has moved UI.MOTION.pull screen pixels (across plus
-- up), and stays one until the button is released. Otherwise it's a click.
--   UI.Pull.Down(widget)           call it from OnMouseDown for the left button. Several widgets can do so in the same
--                                  frame (a header and its window). They then share the press.
--   UI.Pull.Dragged(widget)        true during a drag, and one frame longer. Click handlers should do nothing then.
--   UI.Pull.Far(x0, y0, x, y)      whether two points are far enough apart for a drag
--   UI.Pull.On(fn)                 calls fn(widget, x, y) for each widget when its press becomes a drag. x, y: where it
--                                  was pressed, in screen pixels.
do
	local P = { frame = CreateFrame("Frame") }
	UI.Pull = P
	-- The current press. Its n widgets are at now[1] to now[n].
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

	-- Checks whether the press has become a drag. The On functions only run if the button is still down.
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
			-- Keep it for one more frame, so the OnClick of the release still sees the drag.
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
		-- Another widget in the same frame joins the press. The same widget again is a new press.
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
		-- The mouse may have moved since the last frame.
		if not now.drag and not now.up then Decide() end
		return now.drag
	end
	function P.On(fn) heard[#heard + 1] = fn end
end

-- Secure buttons over our widgets. Protected actions (raid markers, pings, using an item) are blocked when addon code
-- does them, even from a click, but Blizzard's SecureActionButton can do them.
--   local over = UI.SecureOver(prefix, opts)   -- a pool of buttons, named prefix .. n
--   over:Lay(widget, attrs, area) -> button   puts a button over the widget with these attributes. To change them pass
--                                   another table: the same table isn't read again. area: a frame the widget must be
--                                   completely inside, such as its scroll list. nil in combat, during a drag, outside the
--                                   area, or if the widget has no position.
--   over:Done()                     call it after a round of Lays: hides the buttons that weren't used
--   over:Clear()                    hides them all
--   over:Shown()                    a list of the shown buttons
--   over:Under(widget, area)        for pools with opts.hover: one button that's only over the hovered widget. Call it from
--                                   the widget's OnEnter. Lists can then scroll without placing buttons again.
-- opts:
--   strata, level                   defaults: just above the widget
--   before(widget, mouseButton, button)  just before the secure action of a click
--   click(widget, mouseButton, button)   after a click
--   again()                         after combat, to place the buttons again
--   hover(widget) -> attrs          for Under: the widget's attributes now, or nil for no button. Return the same table
--                                   until they change.
--
-- The action happens on release. The widget's OnEnter, OnLeave, OnMouseDown and OnMouseUp still run. If the widget can
-- be dragged, it must call UI.Pull.Down, so that a drag doesn't end in a click.
-- A button from Under is hidden when the mouse leaves, or when its widget moves, hides or gets other attributes. While a
-- mouse button is down it only loses its attributes ("spent"), because the game drops a dragged item only if the button it
-- came from is still shown.
--
-- With a gamepad, moving to a widget runs its OnEnter, and UI/Footer.lua binds A to the button over it. That uses:
--   UI.SecureOverOf(widget)         the secure button over a widget, or nil. button.padClick is the binding that clicks it,
--                                   "name:LeftButton".
--   UI.SecureCover(widget, button, name)   registers a secure button from outside a pool, whose global name is `name`.
--                                   Call UI.SecureCoverMoved() whenever it's shown or hidden.
--
-- The buttons are placed on UIParent by coordinates and never anchored to the widget. A frame that a protected frame is
-- anchored to becomes protected too, and our windows must be able to move and hide in combat. So the buttons can only be
-- made, moved and hidden out of combat. PLAYER_REGEN_DISABLED, which comes just before the lockdown, hides them all, and
-- the widgets under them do nothing until combat ends.
--
-- These attributes let the game's secure code pick up and drop things. If our code does it, the action bars show or hide
-- their empty buttons within our call. That can taint them, and then the game can't update them in combat until a reload.
--   pick = kind, pick1, pick2   what a drag from the button picks up
--   drop = kind, drop1, drop2   what happens when something is dropped on it
-- kind: "bagslot" (bag, slot), "bag" (inventory slot), "inventory" (slot), "item" (id), "spell" (id), "macro" (index),
-- "merchant" (index), "petaction" (index) or "action" (slot). If something is held already, pick puts it down there.
-- The widget needs handlers for this too, since the buttons are hidden in combat.
--   UI.SecurePick(button)       makes any protected button use these attributes
do
	local pools = {}
	local Over = {}
	Over.__index = Over

	local PICK = {
		header = nil,   -- the frame SecureHandlerWrapScript needs
		OnDragStart = [[ local kind = self:GetAttribute("pick") if kind then return kind, self:GetAttribute("pick1"), self:GetAttribute("pick2") end ]],
		OnReceiveDrag = [[ local kind = self:GetAttribute("drop") if kind then return kind, self:GetAttribute("drop1"), self:GetAttribute("drop2") end ]],
	}
	local picking = setmetatable({}, { __mode = "k" })   -- the buttons already done

	-- Call it out of combat. The button's OnDragStart and OnReceiveDrag still run when the attribute isn't set.
	function UI.SecurePick(button)
		if picking[button] then return end
		picking[button] = true
		PICK.header = PICK.header or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
		for _, script in ipairs({ "OnDragStart", "OnReceiveDrag" }) do
			SecureHandlerWrapScript(button, script, PICK.header, PICK[script])
		end
	end

	-- Call it when a secure button was shown or hidden, so the footer updates what A does. Not on every Lay: menus call that
	-- every frame.
	function UI.SecureCoverMoved()
		if UI.PadFootSoon and UI.PadOn() then UI.PadFootSoon() end
	end

	local function Away(b)
		local was = b:IsShown()
		b:Hide()
		b.widget, b.attrs, b.left, b.foot, b.out, b.spent = nil, nil, nil, nil, nil, nil
		if b.at then b.at.x = nil end   -- so the next Lay places it again
		if was then UI.SecureCoverMoved() end
	end

	-- Takes a button's action away but keeps it shown.
	local function Spend(b)
		if b.spent then return end
		b.spent = true
		for key in pairs(b.set) do b:SetAttribute(key, nil) end
		wipe(b.set)
	end

	-- OnUpdate for the buttons of Under. b.out: the mouse has left.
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
		b.padClick = pool.prefix .. index .. ":LeftButton"
		b:RegisterForClicks("AnyUp", "AnyDown")
		-- Act on release (see SecureActionButton_ShouldUseOnKeyDown), because a press can still become a drag.
		b:SetAttribute("useOnKeyDown", false)
		b:Hide()
		b.set, b.pool = {}, pool
		-- Runs the widget's script, for its hover and pressed look.
		local function Tell(script)
			return function(self, ...)
				local widget = self.widget
				local fn = widget and widget:GetScript(script)
				if fn then fn(widget, ...) end
			end
		end
		local came, went = Tell("OnEnter"), Tell("OnLeave")
		if pool.opts.hover then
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
		b:SetScript("PreClick", function(self, button, down)
			if down or not pool.opts.before or UI.Pull.Dragged(self.widget) then return end
			pool.opts.before(self.widget, button, self)
		end)
		b:SetScript("PostClick", function(self, button, down)
			if down or not pool.opts.click or UI.Pull.Dragged(self.widget) then return end
			pool.opts.click(self.widget, button, self)
		end)
		UI.SecurePick(b)
		pool.buttons[index] = b
		return b
	end

	function Over:Lay(widget, attrs, area)
		if InCombatLockdown() or UI.Pull.Dragged(widget) then return end
		local left, foot, width, height = widget:GetLeft(), widget:GetBottom(), widget:GetWidth(), widget:GetHeight()
		if not (left and foot) then return end
		if area then
			local top, bottom = area:GetTop(), area:GetBottom()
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
			-- Without a pick, don't register for drags: a slightly moved press should still click.
			if attrs.pick then b:RegisterForDrag("LeftButton") else b:RegisterForDrag() end
			b.attrs = attrs
		end
		local fresh = b.widget ~= widget or not b:IsShown()
		b.widget, b.left, b.foot, b.out, b.spent = widget, left, foot, nil, nil
		local scale = widget:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local strata = self.opts.strata or widget:GetFrameStrata()
		local level = self.opts.level or (widget:GetFrameLevel() + 10)
		-- Only place it again if it moved by a tenth of a unit or more.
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
			-- A drag from the shown button isn't over yet. Stays hides it on release.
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

	local covers = setmetatable({}, { __mode = "k" })   -- widget -> its button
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

	UI.Pull.On(function(widget)
		if InCombatLockdown() then return end
		for _, pool in ipairs(pools) do
			for _, b in ipairs(pool.buttons) do
				if b.widget == widget and b:IsShown() then Spend(b) end
			end
		end
	end)

	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:SetScript("OnEvent", function(_, event)
		for _, pool in ipairs(pools) do
			if event == "PLAYER_REGEN_DISABLED" then
				pool.used = 0
				for _, b in ipairs(pool.buttons) do
					if b:IsShown() then Away(b) end
				end
			elseif pool.opts.again then
				pool.opts.again()
			end
		end
	end)
end

-- Secure rows. An item's `secure` holds the attributes of a secure button that's put over its row:
--   secure = { type = "raidtarget", action = "set", marker = 8, unit = "target" }
--   secure = { type = "macro", macrotext = "/ping [@target] 1" }
-- These rows do nothing in combat.
local secureRows = UI.SecureOver("ShyMenuSecureRow", {
	strata = "FULLSCREEN_DIALOG", level = 200,   -- above the menu's rows
	click = function(row)
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		local item = row and row.item
		if item and item.after then item.after(item, menu and menu.owner) end
		if not (item and item.keep) then UI.CloseMenu() end
	end,
})

-- Puts secure buttons over the visible secure rows. Runs every frame, so levels without any are skipped (m.secures).
local function PlaceSecureRows()
	if InCombatLockdown() or not (menu and menu:IsShown()) then return end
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

-- A list of the shown secure buttons.
function UI.MenuSecureRows()
	return secureRows:Shown()
end

-- Don't make the secure buttons children of the menu so that the gamepad can find them. That would protect the menu, and
-- the frame it's anchored to. The gamepad stops on the row instead, and A clicks the button (UI.SecureOverOf).

-- What left and right do on a gamepad in a menu: open or close a submenu, or move a slider.
UI.PadEdge(function(direction)
	local at = UI.PadAt()
	local row = at and ((at.item and at.level) and at or at.widget)   -- at.widget: the row of a secure button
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

-- UI.MenuHousing(f) -> housing. The background of a menu, also used by ShySkin on Blizzard's menus. In a design it's a UI.Panel
-- with the look's small border, on a frame one level below `f`. In a look that copies Blizzard's menus it's that look's art.
--   housing:Fit(head)     updates it for the current theme. Call it before you place the menu. head: the height of the
--                         header, or nil without one. It's also updated on each theme change.
--   housing:Blind(on)     on: the frame's size is secret, as for a unit's menu in an instance. Some looks need the size to
--                         place their art, so it then has the default look. Call it before you anchor the frame.
--   housing.style         the style it was last fitted for (UI.MenuStyle)
--   housing.pad           how far it reaches past the frame: { left, top, right, bottom }
--   housing.margin        the part of that where only a border's ornaments are, like vines
--   housing.OnFit         set this to a function(f, housing) to call after each update
--
-- UI.MENU_ROW: the sizes of our rows (see MENU).
UI.MENU_ROW = { edge = MENU.edge, gap = MENU.gap, icon = MENU.icon, row = MENU.row }

MENU.housed = setmetatable({}, { __mode = "k" })   -- a menu's frame -> its housing
MENU.Housing = {}
MENU.Housing.__index = MENU.Housing

function MENU.Housing:Panel()
	local panel = CreateFrame("Frame", nil, self.frame)
	UI.Panel(panel, { hud = true, mini = true, tip = true, brackets = false, title = MENU.header, fill = C.tip })
	-- `tip` makes the look's background more solid. It's set after the first paint, so paint again.
	UI.SetFill(panel, C.tip)
	self.panel = panel
	return panel
end

function MENU.Housing:Blind(on)
	on = on == true
	if on == self.blind then return end
	self.blind = on
	local panel = self.panel or self:Panel()
	panel.shyLook.told = on and { MENU.min, MENU.min, UI.Per(UIParent) } or nil
	UI.SetLook(panel, on and Theme.LOOK_DEFAULT or nil)
end

function MENU.Housing:FitPanel(head)
	local f, panel, pad = self.frame, self.panel or self:Panel(), self.pad
	local h = panel.shyLook
	-- With the border's inside one unit past the frame's edge, there's a small gap between it and the rows.
	local l, t, r, b = UI.LookInside(h)
	l, t, r, b = max(0, l - 1), max(0, t - 1), max(0, r - 1), max(0, b - 1)
	local margin = UI.LookMargin(h.look, true, h)
	self.margin = margin
	pad[1], pad[2], pad[3], pad[4] = l + margin, t + margin, r + margin, b + margin
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", -l, t)
	panel:SetPoint("BOTTOMRIGHT", r, -b)
	local level = f:GetFrameLevel()
	if not issecretvalue(level) then panel:SetFrameLevel(max(0, level - 1)) end
	panel:Show()
	-- The title bar is as high as the header plus the border above it.
	local top = h.headStripTop
	local strip = head and t + MENU.edge + head - top or 0
	local zone = head and top + strip + UI.LINE or 0
	if h.zoneHead ~= zone then
		h.headStripH, h.headStripH0, h.headLine = strip, strip, top + strip
		h.zoneHead, h.zoneHead0 = zone, zone
		h.headParts.height = strip
		UI.HeadLay(h)
	end
	UI.PanelHead(panel, head ~= nil)
	UI.LookFit(h)
end

function MENU.Housing:Fit(head)
	local style, ground = UI.MenuStyle(), self.ground
	self.style, self.head = style, head
	if style.design then
		self:FitPanel(head)
	else
		for i = #ground + 1, 9 do ground[i] = self.frame:CreateTexture(nil, "BORDER", nil, -8) end
		style.Put(ground, self.frame)
		for i = 1, 4 do self.pad[i] = style.PAD[i] end
		self.margin = 0
		if self.panel then self.panel:Hide() end
	end
	for _, t in ipairs(ground) do t:SetShown(not style.design) end
	if self.OnFit then self.OnFit(self.frame, self) end
end

function UI.MenuHousing(f)
	local housing = setmetatable({ frame = f, ground = {}, pad = { 0, 0, 0, 0 }, margin = 0, blind = false }, MENU.Housing)
	MENU.housed[f] = housing
	housing:Fit()
	return housing
end

-- Keeps the menu's background MENU.margin inside the screen.
function MENU.Clamp(f, housing)
	local m, pad = MENU.margin, housing.pad
	f:SetClampRectInsets(-m - pad[1], m + pad[3], m + pad[2], -m - pad[4])
end

-- After a theme change an open menu is laid out again if its style is another one. A closed one is when it opens.
function MENU.Restyle(f)
	local housing = MENU.housed[f]
	housing:Fit(housing.head)
	if f.style and f.style ~= housing.style and f:IsShown() then
		f:Fill()
		MENU.Under(f)
	end
end
Shy:On("SHY_THEME", function() Shy.EachSeen(MENU.housed, MENU.Restyle) end)

-- UI.Divider(parent, tone) -> a vertical divider between things on one line, such as the info bar's plugins. Its lines are
-- one pixel wide and fade out at both ends.
--   tone            a color (as in `lines` below) for all lines but the "dark" ones, for a divider without a panel behind
--                   it. If a look only has dark lines, they get the tone too.
--   d:Dress(look)   sets its look (default: the current one). Call it again on a theme change.
--   d:Lay(x, tall)  x: its middle, from the parent's left. tall: the height it's in, which it only partly fills.
--   d:SetShown(on)   d:Hide()
-- A look can set a divider (`divider` in UI.LookKind), with these fields. UI.DIVIDER has the defaults, the design for looks
-- without one (groove) and the alpha of toned lines (tone).
--   lines   { { at, color, alpha }, ... }   at: pixels from the middle. color: { r, g, b }, a function returning r, g, b, or
--           "accent", "text", "metal" (the look's metal color), "dark" or "light"
--   tall    its height, as a share of the height it's in
--   fade    how much of it fades at each end, as a share
--   dash    { on, off }   in pixels, for a dashed line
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

-- The alpha at s, from 0 at the top to 1 at the bottom.
local function Fade(s, fade)
	local edge = math.min(s, 1 - s)
	if fade <= 0 or edge >= fade then return 1 end
	local k = math.max(0, edge / fade)
	return k * k * (3 - 2 * k)
end

function Divider:Dress(look)
	look = look or Theme.Look()
	local spec = UI.LookSays("divider", look) or UI.DIVIDER.groove
	local shades = self.shades or {}
	local changed = self.spec ~= spec or self.shades == nil
	self.spec, self.shades = spec, shades
	local n = #spec.lines
	-- light: whether the look has a line that isn't dark.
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

-- Draws a piece of a line: `h` tall, starting `top` below the top of a divider `high` tall. Its alpha goes from a0 at the
-- top to a1 at the bottom.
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
	-- The two colors are reused. Setting the fields is what ColorMixin:SetRGBA does.
	foot.r, foot.g, foot.b, foot.a = r, g, b, a * a1
	head.r, head.g, head.b, head.a = r, g, b, a * a0
	-- The first color is the bottom one.
	t:SetGradient("VERTICAL", foot, head)
	t:SetShown(self.shown ~= false)
end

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

-- Makes a level's frame. parent: the level it's a submenu of, or nil for the menu.
local function MenuBuild(parent)
	local f = CreateFrame("Frame", nil, UIParent)
	f.parent = parent
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetClampedToScreen(true)
	f:SetClampRectInsets(-MENU.margin, MENU.margin, MENU.margin, -MENU.margin)
	f:EnableMouse(true)   -- so clicks between rows don't go through
	f:SetIgnoreParentAlpha(true)   -- it stays solid when the UI is faded
	f:Hide()
	-- The game's gamepad navigation calls this when you press B.
	f.SmartNavigationCloseHandler = function()
		if f.parent then Fly.Shut(f.parent) else UI.CloseMenu() end
		return true
	end
	-- The panel of UI.MenuHousing is one level lower.
	f:SetFrameLevel(MENU.level)
	local housing = UI.MenuHousing(f)
	housing.OnFit = MENU.Clamp
	MENU.Clamp(f, housing)
	-- A line in the accent color between a button and the menu that opens above or below it (opts.from, opts.row). Only in a
	-- design.
	f.tab = f:CreateTexture(nil, "BORDER")
	f.tab:SetHeight(MENU.tab)
	f.tab:SetSnapToPixelGrid(true)
	f.tab:SetTexelSnappingBias(0)
	Theme.Paint(f.tab, Theme.Accent)
	f.tab:Hide()
	-- Fill works out the scroll range. GetVerticalScrollRange also counts art that reaches past the rows, such as a
	-- slider's glow, and would show a scroll bar on a list that fits.
	f.area = UI.ScrollArea(f, 100, 100, { range = function() return f.scrollRange or 0 end })
	f.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1)
	Theme.Paint(f.area.thumb, Theme.skin.metal, 0.75)
	f.rows = {}
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", MENU.edge, -MENU.edge)
	head:SetPoint("TOPRIGHT", -MENU.edge, -MENU.edge)
	head:Hide()
	head.level, head.body, head.art = f, head, {}
	head.text = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.text:SetWordWrap(false)
	head.sub = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	head.value = UI.Text(head, "", UI.TYPE.title, true, C.text)
	head.value:SetJustifyH("RIGHT")
	head.value:SetWordWrap(false)
	head.context = UI.Words(head, UI.NameFont(UI.TYPE.small), C.dim, { justify = "RIGHT", wrap = false })
	f.head = head
	-- The bottom strip, only used to anchor its text, and the line above it: footLine in a design, footRule otherwise.
	f.footStrip = CreateFrame("Frame", nil, f)
	f.footStrip:SetPoint("BOTTOMLEFT", MENU.edge, MENU.edge)
	f.footStrip:SetPoint("BOTTOMRIGHT", -MENU.edge, MENU.edge)
	f.footRule = f:CreateTexture(nil, "ARTWORK")
	f.footRule:SetHeight(1)
	f.footRule:SetPoint("TOPLEFT", f.footStrip)
	f.footRule:SetPoint("TOPRIGHT", f.footStrip)
	Theme.Paint(f.footRule, C.border, UI.RULE.line)
	f.footLine = UI.MenuRule(f)
	f.footLeft = UI.Words(f, UI.NameFont(UI.TYPE.small), C.dim, { wrap = false })
	f.foot = UI.Words(f, UI.TYPE.detail, C.text, { justify = "RIGHT" })
	f.fade = f:CreateAnimationGroup()
	local alpha = f.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(0)
	alpha:SetToAlpha(1)
	alpha:SetDuration(MENU.fade)
	-- See MENU.Grow.
	if not parent then
		f.grow = f:CreateAnimationGroup()
		local out = f.grow:CreateAnimation("Alpha")
		out:SetFromAlpha(1)
		out:SetToAlpha(0)
		out:SetDuration(MENU.fade)
		f.growMove = f.grow:CreateAnimation("Translation")
		f.growMove:SetDuration(MENU.fade)
	end

	-- Lays out the level from self.source. Returns the number of items shown (0: nothing to open), the height of the visible
	-- part of the list, the whole list's height, and the y of the first row that is on (or nil).
	function f:Fill()
		local owner, opts = self.owner, self.opts
		local items = self.source
		if type(items) == "function" then items = items(owner) end
		self.list = items
		local flow, title, tools = MENU.Flow(self, items)
		local foot, total = opts.foot, nil
		if type(foot) == "function" then foot, total = foot(owner) end
		local footTall = (#tools > 0 and MENU.strip) or (foot and MENU.foot) or 0
		local headTall = MENU.HeadTall(self, title)
		self.headTall, self.footTall, self.footText = headTall, footTall, foot
		local housing = MENU.housed[self]
		local style, pad = UI.MenuStyle(), housing.pad
		self.style = style
		local gap = title and style.gap or 0
		-- The screen's height in the menu's units, and the height of everything but the rows.
		local at = opts.at or opts.row or owner
		local scale = at and at.GetEffectiveScale and MENU.ScaleFrom(at):GetEffectiveScale() or 0
		local screen = scale > 0 and UIParent:GetHeight() * UIParent:GetEffectiveScale() / scale or nil
		local around = 2 * MENU.margin + pad[2] + pad[4] + MENU.edge * 2 + 2 + headTall + gap + footTall
		local height, wide, onY = MenuRows(self, flow, opts)
		local headWide = MENU.Header(self, title, #tools > 0)
		local toolsWide = MENU.Tools(self, tools)
		-- Make the menu wide enough for each text the bottom left can show (MENU.Says).
		local saysWide = 0
		for _, tool in ipairs(tools) do
			self.footLeft:SetText(tool.text or "")
			saysWide = max(saysWide, StringWidth(self.footLeft))
		end
		MENU.Says(self)
		saysWide = max(saysWide, StringWidth(self.footLeft))
		self.foot:SetText(total or "")
		self.footStrip:SetShown(footTall > 0)
		self.footRule:SetShown(footTall > 0 and not style.design)
		-- At least 20 between the texts at its left and right.
		if footTall > 0 then wide = max(wide, self.textX + 20 + saysWide + StringWidth(self.foot) + max(toolsWide, self.side)) end
		wide = max(wide, headWide)

		-- The height is limited to MENU.rows rows and MENU.share of the screen. With SetScrollMode or opts.rows it's that
		-- height instead, limited to the screen. A longer list scrolls and ends on half a row, to show there's more. The
		-- scroll bar takes 8 of the width.
		local asked = items.rows or opts.rows
		local rowTall = self.rowTall or MENU.row
		local most = (asked or MENU.rows) * rowTall
		if screen then most = min(most, (asked and screen or screen * MENU.share) - around) end
		local view = height
		if height > most then view = max(3, floor(most / rowTall)) * rowTall - rowTall / 2 end
		local scrolls = height > view
		self.scrollRange = scrolls and (height - view) or 0
		local cols = self.columns or 1
		local width = max(MENU.min, opts.width or 0, min(MENU.max * cols, wide + (scrolls and 8 or 0)))
		self:SetSize(width + MENU.edge * 2, headTall + gap + view + MENU.edge * 2 + 2 + footTall)
		-- Only now: some looks have a thinner border on a small menu.
		housing:Fit(title and headTall or nil)
		if opts.fit then
			local fit = owner:GetWidth() - MENU.edge * 2 - pad[1] - pad[3]
			if fit > width then
				width = fit
				self:SetWidth(width + MENU.edge * 2)
			end
		end
		self.area:SetPoint("TOPLEFT", MENU.edge, -MENU.edge - 1 - headTall - gap)
		self.area:SetSize(width, view)
		self.area.content:SetSize(width - (scrolls and 8 or 0), height)
		MENU.Spread(self, (width - (scrolls and 8 or 0) - self.colGap * (cols - 1)) / cols)
		if footTall > 0 then
			self.footStrip:SetHeight(footTall)
			self.footLeft:SetPoint("LEFT", self.footStrip, "LEFT", self.textX, 0)
			self.foot:SetPoint("RIGHT", self.footStrip, "RIGHT", -self.side, 0)
		end
		if footTall > 0 and style.design then
			self.footLine:Divide(self.footStrip, style, width, self.side, true, "TOP")
		else
			self.footLine:Hide()
		end
		-- A font used for the first time can measure too narrow, which cuts text off. A frame later that's known, and the
		-- level is laid out once more.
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
		MENU.Under(self)
		self.area:Update()
	end

	-- Only the menu itself listens for clicks elsewhere, not its submenus.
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
			-- opts.padBack gets the gamepad focus a frame later, unless the pick opened something that has it.
			local back = self.opts and self.opts.padBack
			if back and UI.PadOn() then
				C_Timer.After(0, function()
					local manager = GamepadMode.FrameControlsManager
					local now = manager.isUIFocused and rawget(manager, "focusedFrame")
					if now and now ~= back and now:IsVisible() then return end
					UI.PadFocus(back)
				end)
			end
			local held = self.held
			self.held = nil
			if held then MENU.Hold(held, false) end
		end
	end)
	f:SetScript("OnEvent", function(self, _, button)
		if button ~= nil and self.opts.keepOn == button then return end
		-- Ignore a click on self.owner, or on opts.row. Its click handler calls UI.Menu again, which closes the menu. Closing
		-- it here first would open it again. For menus at the cursor self.owner isn't a button, so clicks on it do close them.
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
			if not (self.held or self.owner):IsVisible() then
				UI.CloseMenu()
				return
			end
			PlaceSecureRows()   -- the list may have scrolled or changed
		end
		Fly.Intent(self)
		MENU.Drain(self)
	end))
	return f
end

-- Submenus. Hovering a row opens its submenu. While the mouse moves toward it, crossing other rows doesn't close it
-- (Fly.Intent). On a level: opened is the row whose submenu is open, want the row waiting to take over.

-- Closes the submenu of level m.
function Fly.Shut(m)
	m.want = nil
	local row = m.opened
	m.opened = nil
	if m.child and m.child:IsShown() then m.child:Hide() end
	if row then MenuRowLook(row) end
end

-- Whether the mouse is over level m or a submenu below it.
function Fly.Over(m)
	while m and m:IsShown() do
		if m:IsMouseOver() then return true end
		m = m.child
	end
	return false
end

-- Places a submenu next to its row, first rows lined up, and overlapping the parent's outline so there's no gap to cross.
-- It opens to the same side as its parent if there's room, or else to the other. It's moved up if it would leave the screen.
function Fly.Place(m, child, row)
	child.tab:Hide()
	local scale = child:GetEffectiveScale()
	local screen = UIParent:GetRight() * UIParent:GetEffectiveScale()
	local style, pad = child.style, MENU.housed[child].pad
	local need = (child:GetWidth() + pad[1] + pad[3]) * scale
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
	if top then y = y + max(0, MENU.margin - (top + y - child:GetHeight() - pad[4])) end
	-- As in Blizzard's menus, a copy of one overlaps the row. A design overlaps the parent's border.
	local from = MENU.housed[m]
	if not style.design then
		if leftward then
			child:SetPoint("TOPRIGHT", row, "TOPLEFT", style.LAP - pad[3], y)
		else
			child:SetPoint("TOPLEFT", row, "TOPRIGHT", pad[1] - style.LAP, y)
		end
	elseif leftward then
		local far = from.pad[1] - from.margin + pad[3] - MENU.housed[child].margin - MENU.lap
		child:SetPoint("TOPRIGHT", row, "TOPLEFT", m:GetLeft() - row:GetLeft() - far, y)
	else
		local far = from.pad[3] - from.margin + pad[1] - MENU.housed[child].margin - MENU.lap
		child:SetPoint("TOPLEFT", row, "TOPRIGHT", m:GetRight() - row:GetRight() + far, y)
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

-- The mouse entered a row of level m. If another row's submenu is open, Fly.Intent decides whether this row takes over.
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
	-- The mouse didn't come from the open row (a key opened the submenu, or the mouse came out of it). Starting here makes
	-- Fly.Intent treat it as not moving toward the submenu.
	if not m.aimX then m.aimX, m.aimY = x, y end
	Fly.Intent(m)
end

-- Whether point p is inside the triangle a, b, c. Points on an edge aren't.
function Fly.Inside(px, py, ax, ay, bx, by, cx, cy)
	local d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
	local d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
	local d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
	return (d1 > 0 and d2 > 0 and d3 > 0) or (d1 < 0 and d2 < 0 and d3 < 0)
end

-- Runs every frame while a row waits (m.want). The open submenu stays as long as the mouse is moving toward it:
--   it's inside the triangle between the point where it left the open row (m.aimX, m.aimY) and the submenu's two near
--   corners, and
--   its last MENU.aimStep pixels went toward the submenu, no steeper than MENU.aimSlope. It may pause for MENU.still
--   seconds.
-- Otherwise the waiting row takes over: its submenu opens, or the open one closes. The direction is checked by distance and
-- not by time, so the frame rate doesn't matter.
function Fly.Intent(m)
	local row = m.want
	if not row then return end
	local child = m.child
	if not (child and child:IsShown()) or child:IsMouseOver() then
		m.want, m.aimX = nil, nil
		return
	end
	-- The mouse left the row without entering another one. The submenu stays.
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

-- Runs every frame. Shrinks the line under a row that waits to be confirmed, and puts its text back when time is up.
function MENU.Drain(m)
	local row = m.armed and m.rows[m.armed]
	if not row then return end
	local item = row.item
	local left = item and item.armed and item.armed - GetTime() or 0
	if left <= 0 or not row:IsShown() then
		if item then item.armed = nil end
		m.armed = nil
		m:Fill()
		MENU.Under(m)
		return
	end
	row.drain:SetWidth(max(1, row:GetWidth() * left / MENU.confirm))
end

-- Keyboard control. MENU.focus is the level the keys act on. m.lit is the index of the row lit by the keyboard in level m.

-- Lights a row and scrolls to it.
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

-- Lights the next row down (1) or up (-1) that can be picked, starting over at the end. Returns its item, or nil if there is
-- none.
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

-- Lights the first row that starts with the letters typed. A pause of MENU.typed seconds starts a new word.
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

-- Handles a key. Returns false if the game should get it.
--   UP, DOWN       light the next row
--   RIGHT, LEFT    open and close a submenu
--   ENTER          clicks the lit row
--   letters        find a row (MENU.Type)
-- ENTER and letters are only used once a row is lit, so that opening chat and moving still work with a menu open.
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

-- Whether a frame is the menu, a submenu or inside one.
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
	-- Close the submenus first, while their parents are still shown. The gamepad's focus then goes back level by level.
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
	-- A second call with the same `owner` closes the menu, except for a menu at the cursor or for another row.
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
		-- opts.refill. The keyboard's lit row is cleared, but the hovered one stays lit.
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
	MENU.focus = menu
	local count, view, height, onY = menu:Fill()
	if count == 0 then return end
	MenuPlace(opts)
	-- Scroll to the current pick.
	menu.area:SetVerticalScroll(max(0, min(height - view, (onY or 0) - (view - MENU.row) / 2)))
	menu:Show()
	-- Close the open tooltip. One that's kept open goes behind the menu.
	if Shy.Hover then
		Shy.Hover.Close()
		Shy.Hover.Restack()
	end
	menu.area:Update()
	menu.fade:Stop()
	menu.grow:Stop()
	local row = opts.row
	menu.held = row
	if row then
		MENU.Hold(row, true)
		MENU.Grow(opts)
	else
		menu.fade:Play()
	end
	-- The gamepad starts on the current pick, or else on the first row.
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

-- UI.MenuTicked(item) -> how many checkboxes in the item's submenu are on, how many there are. For example:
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

function UI.MenuKey(key) return MENU.Key(key) end

-- UI.ContextMenu and UI.DropMenu build a menu entry by entry, with the method names of Blizzard's MenuUtil.
--
--   UI.ContextMenu(owner, function(root) ... end, opts)   -- opens at the cursor
--   UI.DropMenu(owner, function(root) ... end, opts)      -- opens below `owner`, a button
-- opts are UI.Menu's, and:
--   columns   the number of columns
--   clear     UI.ContextMenu: don't cover the button. Opens below it, or above it if there's no room.
--   beside    UI.ContextMenu: opens beside `owner` (or opts.at) instead of at the cursor, as with `row` but without the
--             pressed look.
--   row       the frame the menu is for (a list row, a tab, a button). It looks pressed while the menu is open, and its
--             tooltip is hidden. UI.ContextMenu opens beside it instead of at the cursor. Calling it again for the same
--             row closes the menu, and for another row moves it. Set row.shySink = { region, ... } to move those regions
--             with the press (MENU.Hold).
--
-- Adding entries. All but root:Count and the dividers return the entry. Calling these on an entry fills its submenu.
--   root:CreateTitle(text)                    -- at the top: the menu's header. Further down: a section.
--   root:CreateSection(text)                  -- a heading, left out if no rows follow
--   root:CreateDivider()
--   root:CreateButton(text, onClick)          -- onClick(item, owner, mouseButton)
--   root:CreateCheckbox(text, isOn, toggle)   -- the menu stays open
--   root:CreateRadio(text, isOn, pick)
--   root:CreateSlider(text, min, max, step, get, set, opts)   -- opts.format(value) -> text
--   root:CreateChoice(text, options)          -- a few buttons in one row (see below)
--   root:Count()                              -- how many entries there are so far, without headings and dividers
-- Changing an entry. Texts can be a function(item), called when the menu is laid out and after each click that keeps it
-- open.
--   entry:SetEnabled(false)
--   entry:SetTooltip(tip)                     -- text or a table for Shy.Hover.Show, or a function(item) returning one,
--                                             -- called when the mouse enters the row
--   entry:SetSub(text)                        -- a dimmer second line
--   entry:SetDetail(text)                     -- dim text at the right. On a title: what the menu belongs to.
--   entry:SetValue(text)                      -- brighter text at the right. A row with radios in its submenu shows the
--                                             -- picked one without this.
--   entry:SetIcon(icon)                       -- see MENU.Art. Can also be a function(item).
--   entry:SetPrimary()                        -- highlights the menu's main action
--   entry:SetColor(color)   entry:SetDanger() -- the text's color, or the warning color for what can't be undone
--   entry:SetConfirm("Really abandon?")       -- the first click shows this, a second within MENU.confirm seconds runs it
--   entry:SetTool("options")                  -- a square button in the bottom strip, with this UI.MenuGlyph. Use it for
--                                             -- what isn't about the menu's subject: settings, the lock, Edit Mode.
--   entry:SetRightClick()                     -- right clicks run it too
--   entry:SetSecure(attributes, after)        -- see "Secure rows". after(item, owner) runs after the click.
--   entry:SetColumns(2)                       -- columns for its submenu
--   entry:SetScrollMode(height)               -- the submenu's height before it scrolls
--   entry:SetLater(function(entry) ... end)   -- fills the submenu each time it opens, for slow ones
--
-- Keep a menu people open often under 16 rows, so it doesn't scroll. Put long or secondary lists in a submenu.
-- For an empty list add one disabled button ("None yet").
-- Several functions can add to one menu, each with a section and dividers: Tidy removes the ones not needed.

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
function Entries:SetSecure(attributes, after)
	self.item.secure, self.item.after = attributes, after
end
function Entries:SetTooltip(text) self.item.tip = text end
function Entries:SetSub(text) self.item.sub = text end
function Entries:SetDetail(text)
	if self.item.heading then self.item.context = text else self.item.detail = text end
end
function Entries:SetValue(text) self.item.value = text end
function Entries:SetPrimary() self.item.primary = true end
function Entries:SetTool(glyph) self.item.tool, self.item.glyph = true, glyph end
-- options: a list of { text = "Up", click = function(option, owner) end, on = isOn, keep = true, disabled = true }
-- With `on` (a value or function) an option is a choice, marked when on, and the menu stays open. Without it it's an action
-- that closes the menu, unless it has keep.
function Entries:CreateChoice(text, options)
	return Entry(ListOf(self), { text = text, choice = options, info = true, keep = true })
end
function Entries:SetColor(color) self.item.color = color end
function Entries:SetDanger() self.item.color, self.item.danger = C.bad, true end
function Entries:SetConfirm(words) self.item.confirm = words end
function Entries:SetColumns(count) ListOf(self).columns = count end
function Entries:CreateSlider(text, minV, maxV, step, get, set, opts)
	return Entry(ListOf(self), { text = text, keep = true, info = true,
		slider = { min = minV, max = maxV, step = step, get = get, set = set, format = opts and opts.format } })
end
function Entries:SetIcon(icon) self.item.icon = icon end
function Entries:SetRightClick(on) self.item.anyButton = on ~= false end
function Entries:SetScrollMode(height)
	ListOf(self).rows = max(4, floor(height / MENU.row))
end

-- Removes sections without rows, dividers at either end, and dividers right after another one or a section. Does the same in
-- submenus. A title right above another heading is merged into it. Changes `list` and returns it.
local function Tidy(list)
	local out = {}
	for index, item in ipairs(list) do
		local keep = true
		if item.section then
			-- Tools don't count: they aren't rows.
			local at = index + 1
			while list[at] and list[at].tool do at = at + 1 end
			local next_ = list[at]
			keep = next_ ~= nil and not next_.heading and not next_.divider
		elseif item.divider then
			local last = out[#out]
			keep = last ~= nil and not last.divider and not last.section
		end
		-- The lower heading becomes the title, and the upper one its context. But a title with a second line stays a title,
		-- and a section below it a section.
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
	-- Drop placement options that aren't frames, so nothing below has to check them.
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

-- For the other UI files.
P.Entries, P.MENU, P.MENU_CELL = Entries, MENU, MENU_CELL
