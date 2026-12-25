-- Makes the game's dropdown and right-click menus (Blizzard_Menu) look like ours (UI.Menu).
--
-- Nothing of ours may go inside the game's menu. The game reads a menu's children, its rows and their fields to lay it
-- out. If it reads one of ours, its code becomes tainted, and that breaks menus with secret text (a player's menu in an
-- instance). So there are two parts:
--
--   1. Post-hooks on MenuVariants change each piece as the game makes it (PIECES): text, highlight, check, divider,
--      submenu arrow. That's before the row is measured, so the row gets the right width. The pieces come from pools
--      and are reset when they go back.
--   2. The "housing" is a frame of ours placed under the menu's rows. It draws the background (UI.MenuHousing), our icons,
--      divider lines, and the highlight of the row under the mouse.
--
-- Colors are set directly on pooled pieces. Theme.Paint would keep repainting them after another menu has them.
-- In some menus a row's position and state are secret, so Known() checks every value that's read from the game.
-- Positions in a row are measured from the row's left edge, which is GetInset().left away from the menu's.
--
-- The game's settings use another row template, with no pieces to hook. Plain() handles those.
-- If the look has menu.GAME, the rows stay the game's and only the background is replaced (Ground).

local ADDON, ns = ...
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local R = UI.MENU_ROW
local abs, min, max = math.abs, math.min, math.max

local FONT, TITLE = UI.TYPE.note, UI.TYPE.small   -- font sizes of a row and a title
local OFF, ARROW = 0.9, 0.9  -- alphas of an empty mark and of a submenu's arrow
local TAIL = 8               -- how far the housing goes past the rows at the right
local INSET = { left = 16, top = 10, right = 16, bottom = 10 }   -- used if the menu has no GetInset
local TICK = "common-dropdown-icon-"   -- atlas prefix of a chosen mark. An empty box has another one
local PLAIN = "WowMenuDropdownHighlightButtonTemplate"   -- row template in the game's settings

local M
local houses = setmetatable({}, { __mode = "k" })     -- menu -> our housing
local chosen = setmetatable({}, { __mode = "k" })     -- plain row -> whether it's the chosen one
local icons = setmetatable({}, { __mode = "k" })      -- row -> name of our icon on it
local dividers = setmetatable({}, { __mode = "k" })   -- divider row -> the game's texture on it

local function On()
	return M and M.on
end

-- The value, or nil if it's secret.
local function Known(v)
	if issecretvalue(v) then return nil end
	return v
end

-- The space between the menu's edges and its rows.
local function Inset(menu)
	local inset = menu and menu.GetInset and menu:GetInset()
	return type(inset) == "table" and inset or INSET
end

-- The menu a row is in. In a menu that scrolls, that's a few parents up.
local function MenuOf(row)
	local parent = row:GetParent()
	local menu = parent
	for _ = 1, 4 do
		if not menu or menu.isMenuProxy then break end
		menu = menu:GetParent()
	end
	return menu and menu.isMenuProxy and menu or parent
end

-- The dropdown button a menu was opened from. A submenu is anchored to a row of its parent menu, so this goes up from
-- there.
local function Dropdown(menu)
	for _ = 1, 8 do
		if not menu then return nil end
		local owner = menu.GetOwnerRegion and menu:GetOwnerRegion()
		if type(owner) ~= "table" then owner = nil end
		if owner and not owner.GetElementDescription then return owner end
		local row = owner or select(2, menu:GetPoint(1))
		menu = row and row.GetElementDescription and MenuOf(row) or nil
	end
end

-- The `icons` given to ns.Dropdown for this menu's button, or nil.
local function MenuIcons(menu)
	return ns.DropdownIcons(Dropdown(menu))
end

-- Returns two x positions from the row's left edge, the same as in our menus: the middle of its mark or icon, and the
-- start of its text. A heading has neither mark nor icon, so only the second counts there.
local function Places(frame, title)
	local menu = MenuOf(frame)
	local style, from = UI.MenuStyle(), R.edge - Inset(menu).left
	if title then return from, from + style.SIDE end
	if MenuIcons(menu) then return from + style.SIDE + R.icon / 2, from + style.SIDE + R.icon + R.gap end
	return from + style.MARK, from + style.WORDS
end

-- Sets the font and position of a row's text. The game sets the text itself, and any special color, after this.
local function Words(frame)
	local title = not frame:IsObjectType("Button")
	local ink, _, x = title and C.dim or C.text, Places(frame, title)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("FontString") then
			region:SetFontObject(UI.NameFont(title and TITLE or FONT))
			region:SetTextColor(ink[1], ink[2], ink[3])
			region:ClearAllPoints()
			region:SetPoint("LEFT", frame, "LEFT", x, 0)
		end
	end
end

-- Finds a row's icon and stores its name in `icons` for the housing to draw. Returns the name, or nil.
local function FindIcon(frame, words)
	dividers[frame] = nil
	local list = MenuIcons(MenuOf(frame))
	local name
	if list then
		local description = frame.GetElementDescription and frame:GetElementDescription()
		if not words and description then words = MenuUtil.GetElementText(description) end
		name = UI.MenuIcon(list, words, description)
	end
	icons[frame] = name
	return name
end

local function Row(frame)
	Words(frame)
	if frame:IsObjectType("Button") then
		FindIcon(frame)
	else
		icons[frame], dividers[frame] = nil, nil
	end
end

-- Sets the color of one of the game's textures to the accent.
local function Accent(t, alpha)
	local r, g, b = Theme.Accent()
	t:SetVertexColor(r, g, b)
	t:SetAlpha(alpha)
end

-- Makes the game's highlight invisible. It's still used to tell which row the mouse is on (Lit).
local function Highlight(frame)
	local t = frame.highlight
	if t then t:SetColorTexture(0, 0, 0, 0) end
end

-- Whether a checkbox or radio is chosen, judged by its art. Asking the row itself can run code that addons may not run
-- in combat, like for a unit's raid marker.
local function Chosen(mark, tick)
	if tick then return true end
	local atlas = mark:GetAtlas()
	if issecretvalue(atlas) or type(atlas) ~= "string" then return false end
	return atlas:find(TICK, 1, true) == 1
end

-- A checkbox or radio row. Its mark is where the mark is in our menus. If the row has an icon, the mark is after the text and
-- only shows when it's picked.
-- The game uses one texture for the mark, or two (a box, and a tick over it). The first becomes our mark, the second the
-- mark's fixed-color part, if the design has one.
local function Mark(words, frame)
	Words(frame)
	-- The game has already set the text's width, for its font. Ours can be wider. The text can be secret.
	if frame.fontString then frame.fontString:SetTextToFit(words) end
	local glyph = FindIcon(frame, words)
	local mark, tick = frame.leftTexture1, frame.leftTexture2
	if not mark then return end
	local on, style = Chosen(mark, tick), UI.MenuStyle()
	UI.MenuCell(mark, style, on and "on" or "off", style.mark)
	mark:ClearAllPoints()
	if glyph and frame.fontString then
		mark:SetPoint("LEFT", frame.fontString, "RIGHT", R.gap, 0)
		Accent(mark, on and 1 or 0)
	else
		mark:SetPoint("CENTER", frame, "LEFT", (Places(frame)), 0)
		Accent(mark, on and 1 or OFF)
	end
	if not tick then return end
	if style.own then
		UI.MenuCell(tick, style, "onOwn", style.mark)
		tick:ClearAllPoints()
		tick:SetPoint("CENTER", mark)
	end
	tick:SetAlpha(style.own and 1 or 0)
end

-- The row takes its size from the game's texture, so that one stays and only gets our height. The housing hides it and
-- draws our line instead (Rule).
local function Divider(frame)
	icons[frame] = nil
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("Texture") then
			region:SetHeight(UI.MenuStyle().divider.tall)
			dividers[frame] = region
		end
	end
end

-- The arrow on a row that opens a submenu.
local function Arrow(frame)
	local t = frame.arrow
	if not t then return end
	local style = UI.MenuStyle()
	UI.MenuCell(t, style, "arrow", style.more.size)
	Accent(t, ARROW)
end

local function Near(r, g, b, color)
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then return false end
	return abs(r - color[1]) < 0.02 and abs(g - color[2]) < 0.02 and abs(b - color[3]) < 0.02
end

-- A row in the game's settings (PLAIN). There's nothing to hook, so the housing calls this while the menu is open.
-- If the text has the game's font, the game has just set the row up. The chosen row is gold then, and this is the only
-- moment to see it.
local function Plain(row)
	local text, font = row.Text, UI.NameFont(FONT)
	if text:GetFontObject() ~= font then
		local r, g, b = text:GetTextColor()
		chosen[row] = Near(r, g, b, { NORMAL_FONT_COLOR:GetRGB() })
		text:SetFontObject(font)
		text:ClearAllPoints()
		text:SetPoint("LEFT", row, "LEFT", select(2, Places(row)), 0)
	end
	-- The game sets the color again when the mouse enters or leaves the row.
	local ink = Known(row:IsEnabled()) == false and C.dim or C.text
	local r, g, b = text:GetTextColor()
	if not Near(r, g, b, ink) then text:SetTextColor(ink[1], ink[2], ink[3]) end
	if Known(row.HighlightBGTex:GetAlpha()) ~= 0 then row.HighlightBGTex:SetAlpha(0) end
end

-- The scroll box, if the menu is long enough to scroll.
local function Box(menu)
	local box = rawget(menu, "ScrollBox")
	return box and Known(box:IsShown()) and box or nil
end

-- Fills `list` with the menu's visible rows. Returns the list and how many there are.
local into, taken
local function Take(...)
	for i = 1, select("#", ...) do
		local row = select(i, ...)
		if row.GetElementDescription and Known(row:IsVisible()) then
			taken = taken + 1
			into[taken] = row
		end
	end
end
local function Holders(...)
	for i = 1, select("#", ...) do Take((select(i, ...)):GetChildren()) end
end
local function Rows(menu, list)
	into, taken = list, 0
	Take(menu:GetChildren())
	local box = Box(menu)
	if box then Holders(box:GetScrollTarget():GetChildren()) end
	for i = taken + 1, #list do list[i] = nil end
	into = nil
	return list, taken
end

-- Places a texture of the housing at a row, by the row's position on screen.
--   wide: stretch it over the row, from x to -x. Otherwise it's centered at x.
-- In a menu that scrolls it's cut off at the scroll box's edges.
local function Across(house, t, row, x, wide)
	local top, bottom, from = Known(row:GetTop()), Known(row:GetBottom()), Known(house:GetTop())
	if not (top and bottom and from) then return t:Hide() end
	local box = Box(house.menu)
	local high, low = box and Known(box:GetTop()), box and Known(box:GetBottom())
	if box and not (high and low) then return t:Hide() end
	t:ClearAllPoints()
	if wide then
		if high and low then top, bottom = min(top, high), max(bottom, low) end
		if top <= bottom then return t:Hide() end
		t:SetPoint("TOPLEFT", house, "TOPLEFT", x, top - from)
		t:SetPoint("BOTTOMRIGHT", house, "TOPRIGHT", -x, bottom - from)
	else
		local mid = (top + bottom) / 2
		if high and low and (mid > high or mid < low) then return t:Hide() end
		t:SetPoint("CENTER", house, "TOPLEFT", x, mid - from)
	end
	t:Show()
end

-- Stretches a texture over a row, as wide as the housing. It's anchored to the row, because the row's position can be
-- secret. A menu that scrolls has to use Across.
local function Over(house, t, row)
	local menu = house.menu
	if Box(menu) then return Across(house, t, row, R.edge, true) end
	local inset = Inset(menu)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", row, "TOPLEFT", R.edge - inset.left, 0)
	t:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", TAIL, 0)
	t:Show()
end

-- Whether a row should be lit: the game shows its highlight there, or it's a plain row under the mouse. Titles and
-- disabled rows never are.
local function Lit(row)
	if not row:IsObjectType("Button") or Known(row:IsEnabled()) == false then return false end
	-- The gamepad cursor is on it. Plain rows have no highlight that would show that.
	if UI.PadAt() == row then return true end
	local highlight = row.highlight
	if highlight and Known(highlight:GetParent()) == row then return Known(highlight:IsShown()) == true end
	return Known(row:IsMouseOver()) == true
end

-- Whether the row's center is inside the scroll box. Always true in a menu that doesn't scroll.
local function InSight(house, row)
	local box = Box(house.menu)
	if not box then return true end
	local top, bottom = Known(row:GetTop()), Known(row:GetBottom())
	local high, low = Known(box:GetTop()), Known(box:GetBottom())
	if not (top and bottom and high and low) then return false end
	local mid = (top + bottom) / 2
	return mid <= high and mid >= low
end

-- The housing has two lists of art: "rules" (divider lines) and "glyphs" (icons).
local function Piece(house, kind, i)
	local list = house[kind]
	local t = list[i]
	if not t then
		t = house:CreateTexture(nil, "ARTWORK")
		list[i] = t
	end
	return t
end

-- Hides the ones after the first n.
local function Rest(list, n)
	for i = n + 1, #list do
		local t = list[i]
		if t.shownAs ~= false then t:Hide() end
		t.row, t.shownAs = nil, false
	end
end

local function Sight(house, t, row)
	local seen = InSight(house, row)
	if t.shownAs ~= seen then
		t.shownAs = seen
		t:SetShown(seen)
	end
end

local function Rule(house, i, row)
	local list = house.rules
	local t = list[i]
	if not t then
		t = UI.MenuRule(house)
		-- As wide as the housing, which the game's row isn't.
		t.at = house:CreateTexture(nil, "ARTWORK")
		list[i] = t
	end
	if t.row ~= row then
		local left = Inset(house.menu).left
		t.at:ClearAllPoints()
		t.at:SetPoint("TOPLEFT", row, "TOPLEFT", R.edge - left, 0)
		t.at:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", TAIL, 0)
		local style = UI.MenuStyle()
		t:Divide(t.at, style, Known(house:GetWidth()), style.SIDE)
		t.row, t.shownAs = row, true
	end
	Sight(house, t, row)
end

local function Glyph(house, i, row, name)
	local t = Piece(house, "glyphs", i)
	if t.row ~= row or t.name ~= name then
		local layer = UI.MenuGlyph(name)[1]
		t:SetTexture(layer[1])
		t:SetTexCoord(unpack(layer.coords))
		t:SetSize(R.icon, R.icon)
		t:SetVertexColor(layer[2][1], layer[2][2], layer[2][3])
		t:ClearAllPoints()
		t:SetPoint("CENTER", row, "LEFT", (Places(row)), 0)
		t.row, t.name = row, name
	end
	Sight(house, t, row)
end

local function IsPlain(row)
	return row.frameTemplateOrFrameType == PLAIN and row.Text and row.HighlightBGTex
end

-- Lights one row. nil for none.
local function LightRow(house, row)
	local at, band = house.lit, house.band
	if row then
		Over(house, at, row)
		band:Fit(UI.MenuStyle(), Known(house:GetWidth()), Known(row:GetHeight()))
	else
		at:Hide()
	end
	-- Over hides `at` for a row that's scrolled out of view.
	band:Light(at:IsShown() and 1 or 0)
end

-- Goes through all the rows and redraws everything the housing draws. Runs when the menu opens, after the game lays out
-- or scrolls the rows, and after a click.
local function Walk(house)
	local menu = house.menu
	local rows, n = Rows(menu, house.rows)
	house.n = n
	local box = Box(menu)
	house.box, house.at = box, box and box:GetScrollPercentage() or nil
	local over, at, mark
	local rules, glyphs = 0, 0
	for i = 1, n do
		local row = rows[i]
		if IsPlain(row) then
			Plain(row)
			if chosen[row] then mark = row end
		end
		if not over and Lit(row) then over, at = row, i end
		local piece = dividers[row]
		if piece and Known(piece:GetParent()) == row then
			if Known(piece:GetAlpha()) ~= 0 then piece:SetAlpha(0) end
			rules = rules + 1
			Rule(house, rules, row)
		end
		local name = icons[row]
		if name then
			glyphs = glyphs + 1
			Glyph(house, glyphs, row, name)
		end
	end
	Rest(house.rules, rules)
	Rest(house.glyphs, glyphs)
	house.over, house.overAt = over, at
	LightRow(house, over)
	if mark then Across(house, house.tick, mark, R.edge + UI.MenuStyle().MARK) else house.tick:Hide() end
end

-- False only if the mouse is surely outside the housing, so Hover can skip the rows. Always true in gamepad mode, where
-- the mouse doesn't matter.
local function Inside(house)
	if UI.PadOn() then return true end
	local left, bottom, width, height = house:GetRect()
	left, bottom, width, height = Known(left), Known(bottom), Known(width), Known(height)
	local scale = Known(house:GetEffectiveScale())
	if not (left and bottom and width and height and scale and scale > 0) then return true end
	local x, y = Shy.Hover.Cursor()
	x, y = x / scale, y / scale
	return x >= left and x <= left + width and y >= bottom and y <= bottom + height
end

-- Fixes the text color of the plain rows the mouse entered and left (see Plain).
local function Reink(house)
	local over, was = house.over, house.was
	if over and IsPlain(over) then Plain(over) end
	if was and was ~= over and IsPlain(was) then Plain(was) end
end

-- Finds the row under the mouse. Tries the lit one first, then the ones next to it, then all of them.
local function Hover(house)
	local over = house.over
	if over and Lit(over) then return Reink(house) end
	local rows, n, found, at = house.rows, house.n or 0, nil, nil
	if Inside(house) then
		local i = house.overAt
		if i and i > 1 and Lit(rows[i - 1]) then
			found, at = rows[i - 1], i - 1
		elseif i and i < n and Lit(rows[i + 1]) then
			found, at = rows[i + 1], i + 1
		else
			for k = 1, n do
				if Lit(rows[k]) then
					found, at = rows[k], k
					break
				end
			end
		end
	end
	house.overAt = at
	if found ~= over then
		house.over, house.was = found, over
		LightRow(house, found)
	end
	Reink(house)
end

-- How many frames to keep running Hover after the mouse moved, and Walk after a change. The game may update its rows
-- later in the same frame than we do.
local SETTLE = { hover = 2, walk = 1 }

local open = {}   -- housing -> true while its menu is open

-- The housing's driver. Returns whether to run again next frame. A menu that scrolls has no event for it, so there it
-- keeps running to compare the scroll position.
local function Watch(house)
	local box = house.box
	if house.walks > 0 or (box and box:GetScrollPercentage() ~= house.at) then
		house.walks = max(0, house.walks - 1)
		Walk(house)
	elseif house.hovers > 0 then
		house.hovers = house.hovers - 1
		Hover(house)
	end
	return box ~= nil or house.walks > 0 or house.hovers > 0
end

-- The rows changed.
local function Stir(house)
	house.walks = SETTLE.walk
	house.driver:Wake()
end

-- The mouse or the gamepad cursor moved.
local function Moved()
	for house in pairs(open) do
		house.hovers = SETTLE.hover
		house.driver:Wake()
	end
end

local Clicked = Shy.Clocked("skin: a menu's housing hears a click", Stir)

local function Shut(house)
	house:Hide()
	house:UnregisterEvent("GLOBAL_MOUSE_UP")
	open[house] = nil
end

-- Makes or updates a menu's housing. It has the menu's frame level, so it's above the menu's background, which is
-- hidden, and below the rows and the scroll bar.
local House

-- For looks with menu.GAME: only a background under the game's rows.
local grounds = setmetatable({}, { __mode = "k" })   -- menu -> our background frame
local function Bare()
	local look = UI.LookSays("menu")
	return look and look.GAME == true or false
end
local function Ground(menu)
	local ground = grounds[menu]
	if not ground then
		ground = CreateFrame("Frame")
		UI.MenuHousing(ground)
		grounds[menu] = ground
	end
	local parent = Known(menu:GetParent())
	ground:SetParent(parent)
	ground:SetFrameStrata(Known(menu:GetFrameStrata()) or "FULLSCREEN_DIALOG")
	local seen, under = Known(menu:GetEffectiveScale()), parent and Known(parent:GetEffectiveScale()) or 1
	ground:SetScale(seen and under and under > 0 and seen / under or Known(menu:GetScale()) or 1)
	local level = Known(menu:GetFrameLevel())
	if level then ground:SetFrameLevel(level) end
	local inset, room = Inset(menu), R.edge + 1
	ground:ClearAllPoints()
	ground:SetPoint("TOPLEFT", menu, "TOPLEFT", inset.left - R.edge, -(inset.top - room))
	ground:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -(inset.right - R.edge), inset.bottom - room)
	ground:Show()
	for _, region in ipairs({ menu:GetRegions() }) do region:SetAlpha(0) end
end

function House(menu)
	local house = houses[menu]
	local ground = grounds[menu]
	if ground then ground:Hide() end
	if not On() then
		if house then Shut(house) end
		return
	end
	if Bare() then
		if house then Shut(house) end
		return Ground(menu)
	end
	if not house then
		house = CreateFrame("Frame")
		house.menu = menu
		house.housing = UI.MenuHousing(house)
		-- lit: an empty texture over the lit row, which the highlight is anchored to.
		house.lit = house:CreateTexture(nil, "BORDER")
		house.band = UI.MenuBand(house, "BORDER")
		house.band:On(house.lit)
		house.tick = house:CreateTexture(nil, "ARTWORK")
		house.rules, house.glyphs, house.rows = {}, {}, {}
		house.walks, house.hovers = 0, 0
		house.driver = Shy.Driver(house, "skin: a menu's housing", function() return Watch(house) end)
		-- GLOBAL_MOUSE_UP. A click can change the rows and leave the menu open.
		house:SetScript("OnEvent", Clicked)
		houses[menu] = house
	end
	-- Menus are pooled, so the parent, strata and scale can be different each time. The housing needs the same size on
	-- screen as the menu, or its art won't line up with the rows.
	local parent = Known(menu:GetParent())
	house:SetParent(parent)
	house:SetFrameStrata(Known(menu:GetFrameStrata()) or "FULLSCREEN_DIALOG")
	local seen, under = Known(menu:GetEffectiveScale()), parent and Known(parent:GetEffectiveScale()) or 1
	house:SetScale(seen and under and under > 0 and seen / under or Known(menu:GetScale()) or 1)
	local level = Known(menu:GetFrameLevel())
	if level then house:SetFrameLevel(level) end
	local style = UI.MenuStyle()
	UI.MenuCell(house.tick, style, "on", style.mark)
	Theme.Tint(house.tick, Theme.Accent)
	-- Clears all lines and icons, so Walk places them again.
	Rest(house.rules, 0)
	Rest(house.glyphs, 0)
	house.housing:Blind(Known(menu:GetWidth()) == nil or Known(menu:GetHeight()) == nil)
	local inset, room = Inset(menu), R.edge + 1
	house:ClearAllPoints()
	house:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -(inset.top - room))
	house:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -(inset.right - R.edge - TAIL), inset.bottom - room)
	house.housing:Fit()
	local bar = rawget(menu, "ScrollBar")
	if bar and bar.Track and bar.Track.Thumb then ns.ScrollBar(M.kit, bar) end
	house.over, house.overAt, house.was = nil, nil, nil
	Walk(house)
	house:Show()
	open[house] = true
	house:RegisterEvent("GLOBAL_MOUSE_UP")
	Stir(house)
	for _, region in ipairs({ menu:GetRegions() }) do region:SetAlpha(0) end
end

-- MenuVariants function -> our post-hook on it.
local PIECES = {
	CreateFontString = Row,
	CreateHighlight = Highlight,
	CreateCheckbox = Mark,
	CreateRadio = Mark,
	CreateDivider = Divider,
	CreateSubmenuArrow = Arrow,
}

M = ns.Module({
	id = "dropdowns",
	title = "Dropdown menus",
	desc = "The game's dropdown menus match your theme.",
	group = "window",
	words = "right-click context",

	Hook = function()
		for name, Restyle in pairs(PIECES) do
			if MenuVariants[name] then
				hooksecurefunc(MenuVariants, name, function(...)
					if On() and not Bare() then
						-- These two take (text, row, ...), the others (row, ...).
						local row
						if name == "CreateCheckbox" or name == "CreateRadio" then
							Restyle(...)
							row = select(2, ...)
						else
							row = ...
							Restyle(row)
						end
						-- The menu is already open: a click or a scroll made the game set its rows up again.
						local house = next(open) and houses[MenuOf(row)]
						if house and open[house] then Stir(house) end
					end
				end)
			end
		end
		EventRegistry:RegisterCallback("MenuProxy.OnShow", function(_, menu) House(menu) end, M)
		EventRegistry:RegisterCallback("MenuProxy.OnHide", function(_, menu)
			local house = houses[menu]
			if house then Shut(house) end
			local ground = grounds[menu]
			if ground then ground:Hide() end
		end, M)
		Shy.Hover.OnCursor(Moved, function() return next(open) ~= nil end)
		if SmartNavigation and SmartNavigation.RegisterCallback then
			SmartNavigation:RegisterCallback("SelectedButtonUpdated", Moved, M)
		end
	end,

	-- Only for menus that are open right now. The others get theirs when they open.
	Paint = function()
		for menu in pairs(houses) do
			if Known(menu:IsShown()) then House(menu) end
		end
		for menu in pairs(grounds) do
			if not houses[menu] and Known(menu:IsShown()) then House(menu) end
		end
	end,

	Clear = function()
		-- An open menu gets its background and dividers back. Its rows keep our look until it closes.
		for menu, house in pairs(houses) do
			Shut(house)
			if Known(menu:IsShown()) then
				for _, region in ipairs({ menu:GetRegions() }) do region:SetAlpha(1) end
				local rows, n = Rows(menu, house.rows)
				for i = 1, n do
					local piece = dividers[rows[i]]
					if piece then piece:SetAlpha(1) end
				end
			end
		end
		for menu, ground in pairs(grounds) do
			if ground:IsShown() and Known(menu:IsShown()) then
				for _, region in ipairs({ menu:GetRegions() }) do region:SetAlpha(1) end
			end
			ground:Hide()
		end
	end,
})
