-- The spellbook and talent window (PlayerSpellsFrame, in load-on-demand Blizzard_PlayerSpells). This file styles the
-- spellbook tab and sizes the window. Talents.lua and TalentBuild.lua do the talent tab. With ShyFrames on, a side tab
-- opens a click casting page over the book.
--
-- The book contains protected spell buttons, so only secure code can resize the window in combat. Out of combat Size()
-- does it. In combat our secure "sizers" do (Arm).

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local Theme = Shy.Theme
local Slot = Shy.Slot
local C, SC = UI.colors, Skin.colors
local Shop, Talents = ns.Shop, ns.Talents
local WIN = ns.WINDOW
local TAB = ns.SIDE_TAB

local ICON = UI.ICON_TRIM
local BOOK_COL = 196
local BOOK_ROW = 50
local BOOK_HEAD = 34

-- Offsets are from SpellBookFrame's top. The "well" is the framed area around the parchment.
-- The window is 6 wider than the book, which sits at its left: RIM_X centers our pieces in the window.
-- BAND_TOP is where the toolbar can start without covering the window's title.
local RIM_X = 3
local WELL_INSET = 12
local WELL_LEFT, WELL_RIGHT = WELL_INSET + RIM_X, -(WELL_INSET - RIM_X)
local BAND_TOP, BAND_TOP_NATIVE = 4, 10
local WELL, WELL_NATIVE = 52, 58
local EXTRA_ROW = 28                 -- a second toolbar row, for when the search box doesn't fit beside the tabs
local TAB_H, TAB_SQUARE_MID = 32, 20 -- the square tabs' art goes from 1 to 39 above the tab's bottom
local SEARCH_MAX, SEARCH_MIN = 210, 100
local NATIVE_ARROW_LIFT = 4          -- how far Blizzard draws the settings button's arrow above its middle
-- W, H: how much bigger the window is than the book. LIFT: the book's bottom above the window's. DROP: the book's top
-- below the window's. TAB_TOP: a tab's art above its bottom. BOX: the search box's height. PROMPT: the space left and
-- right of its prompt text. ONE, TWO: the book's width with one page and with two. ROOM: added to ONE when a
-- portrait pushes the tabs right.
local OUTER = { W = 6, H = 27, LIFT = 4, DROP = 27 - 4, TAB_TOP = 39, BOX = 22, PROMPT = 16 + 20,
	ONE = 440, TWO = 860, ROOM = 16 }
local FOOT = 42                      -- the strip under the well, with the page buttons
local KEY_SIZE = 22
-- The share of the parchment art that is dark binding, cropped off: top, outer edge, bottom.
local PAPER_TOP, PAPER_RIGHT, PAPER_BOTTOM = 0.082, 0.04, 0.008
local paperCoords = setmetatable({}, { __mode = "k" })   -- texture -> its tex coords before we crop it

local function TrimPaper(kit, tex, right, left)
	if type(tex) ~= "table" or not tex.GetTexCoord then return end
	local c = paperCoords[tex]
	if not c then
		local ulx, uly, llx, lly, urx = tex:GetTexCoord()
		if type(ulx) ~= "number" or type(lly) ~= "number" or type(urx) ~= "number" then return end
		c = { ulx, urx, uly, lly }
		paperCoords[tex] = c
	end
	local l, r, t, b = c[1], c[2], c[3], c[4]
	local w, h = r - l, b - t
	kit:Crop(tex, l + w * (left or 0), r - w * right, t + h * PAPER_TOP, b - h * PAPER_BOTTOM)
end

-- Text colors on the parchment. Text there has no shadow or outline.
local INK = {
	name = { 0.17, 0.10, 0.04 },
	sub = { 0.38, 0.27, 0.16 },
	level = { 0.60, 0.13, 0.09 },
	head = { 0.24, 0.13, 0.04 },
}
local plain = setmetatable({}, { __mode = "k" })   -- font strings we keep plain (Theme.HoldPlain) until Clear
local tipHooked = setmetatable({}, { __mode = "k" })
-- False in our looks. In a game look: the frame data from UI.GameFrameOf, or true if it has none.
local nativeLook = false
local wellFrame
local laying = false

local function Ink(kit, fs, object, color)
	if not fs then return end
	kit:FontObject(fs, object)
	kit:Text(fs, color)
	if Theme.HoldPlain and Theme.HoldPlain(fs, true) then
		plain[fs] = true
	else
		fs:SetShadowOffset(0, 0)
		fs:SetShadowColor(0, 0, 0, 0)
	end
end

local function LetGoInk()
	for fs in pairs(plain) do
		if Theme.HoldPlain then Theme.HoldPlain(fs, false) end
		plain[fs] = nil
	end
end

local M
local sizers = {}
local Clicks = {}

local function Frame() return PlayerSpellsFrame end
local function Book() return PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame end

local function BaseWellTop() return nativeLook and WELL_NATIVE or WELL end
local function BandTop() return nativeLook and BAND_TOP_NATIVE or BAND_TOP end
-- The leftmost x for something `top` below the book's top: the well's edge, or past the window's portrait if that
-- reaches down there.
local function PastPortrait(top)
	return math.max(WELL_LEFT, ns.PastPortrait(nativeLook, OUTER.DROP + top))
end
-- With two toolbar rows, how far the middle of the upper one is below the book's top.
local function UpperRow(wellTop) return (BandTop() + (wellTop - 38)) / 2 end
-- The width the search box needs for its prompt text.
local function SearchNeed(box)
	local words = box and box.Instructions
	local wide = words and words.GetUnboundedStringWidth and words:GetUnboundedStringWidth()
	if type(wide) ~= "number" or issecretvalue(wide) or wide <= 0 then return SEARCH_MIN end
	return math.max(SEARCH_MIN, math.ceil(wide) + OUTER.PROMPT)
end
local function PadActive()
	return UI.PadOn() or (InputUtil ~= nil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() == true)
end
local function IconWide(icon, fallback)
	local w = icon and icon.GetWidth and icon:GetWidth() or 0
	return (type(w) == "number" and w > 8) and w or fallback
end
local function TabsSpan(cat)
	local width, count = 0, 0
	for _, tab in ipairs(cat and cat.tabs or {}) do
		if not tab.IsShown or tab:IsShown() then
			count = count + 1
			local w = tab.GetWidth and tab:GetWidth() or 0
			width = width + ((type(w) == "number" and w > 10) and w or 44)
		end
	end
	if count > 1 then width = width + (count - 1) * (cat and rawget(cat, "spacing") or 1) end
	if width == 0 and cat and cat.GetWidth then width = cat:GetWidth() or 0 end
	return width
end
local function IsMiniBook(f, spells)
	local paged = spells and spells.PagedSpellsFrame
	local views = paged and paged.viewsPerPage
	if type(views) == "number" then return views == 1 end
	return f ~= nil and f.IsMinimized ~= nil and f:IsMinimized() == true
end
local function PageRoom()
	return PastPortrait(BaseWellTop() - OUTER.TAB_TOP) > WELL_LEFT and OUTER.ROOM or 0
end
-- `small` is one page.
local function BookWide(small)
	return small and OUTER.ONE + PageRoom() or OUTER.TWO
end
local function HeaderMetrics(spells, bw)
	bw = bw or BookWide(IsMiniBook(Frame(), spells))
	local pad = PadActive()
	local platePad = nativeLook and 0 or 4
	local options = spells and spells.SettingsDropdown
	local optW = nativeLook and IconWide(options, 24) or 22
	local prevW = IconWide(spells and spells.PreviousCategoryIcon, 30)
	local nextW = IconWide(spells and spells.NextCategoryIcon, 30)
	local faceW = IconWide(spells and spells.SettingsTopFaceIcon, 22)
	local searchIconW = IconWide(spells and spells.SearchBoxIcon, 22)
	local tabsW = TabsSpan(spells and spells.CategoryTabSystem)
	-- With one row the tabs are beside the window's portrait. With two they're under it, and the search box is beside it.
	local base = BaseWellTop()
	local left = PastPortrait(base - OUTER.TAB_TOP)
	local boxLeft = left
	local leftEnd = left + tabsW + (pad and (prevW + nextW + 8) or 0)
	local rightStart = bw + WELL_RIGHT - optW - (pad and (faceW + 6) or 0)
	local avail = rightStart - leftEnd - (pad and (searchIconW + 16 + 2 * platePad) or (10 + 2 * platePad))
	local twoRow = spells ~= nil and avail < SearchNeed(spells.SearchBox)
	if twoRow then
		left = PastPortrait(base + EXTRA_ROW - OUTER.TAB_TOP)
		boxLeft = PastPortrait(UpperRow(base + EXTRA_ROW) - OUTER.BOX / 2)
	end
	return {
		bw = bw, pad = pad, platePad = platePad, optW = optW, left = left, boxLeft = boxLeft,
		prevW = prevW, nextW = nextW, faceW = faceW, searchIconW = searchIconW,
		avail = avail, twoRow = twoRow,
		wellTop = BaseWellTop() + (twoRow and EXTRA_ROW or 0),
	}
end
local function WellTop(spells, bw)
	return HeaderMetrics(spells, bw).wellTop
end

-- Places the toolbar, the parchment, the pages and the page buttons. Setting these can run our hooks again, so
-- `laying` stops it from calling itself.
local function LayoutBook(kit, spells)
	if not (kit and spells) or laying then return end
	laying = true
	local mini = IsMiniBook(Frame(), spells)
	local bw = (spells.GetWidth and (spells:GetWidth() or 0) > 100) and spells:GetWidth() or BookWide(mini)
	local hm = HeaderMetrics(spells, bw)
	local wellTop = hm.wellTop
	local cat = spells.CategoryTabSystem
	local firstTab = cat and cat.tabs and cat.tabs[1]
	local squareTabs = firstTab ~= nil and rawget(firstTab, "squareMode") == true
	local tabMid = squareTabs and TAB_SQUARE_MID or (TAB_H / 2)
	-- The square tabs' art starts 1 above the button's bottom. One unit lower, it touches the well.
	local catBottom = -wellTop - (squareTabs and 1 or 0)
	local tabRowMid = catBottom + tabMid
	local ctrlRowMid = hm.twoRow and -UpperRow(wellTop) or tabRowMid
	if spells.PreviousCategoryIcon then
		kit:Place(spells.PreviousCategoryIcon, nil, nil, { "LEFT", spells, "TOPLEFT", hm.left, tabRowMid })
	end
	if cat then
		local catX = hm.left + (hm.pad and (hm.prevW + 4) or 0)
		kit:Place(cat, nil, nil, { "BOTTOMLEFT", spells, "TOPLEFT", catX, catBottom })
		if spells.NextCategoryIcon then
			kit:Place(spells.NextCategoryIcon, nil, nil, { "CENTER", cat, "BOTTOMRIGHT", 4 + hm.nextW / 2, tabMid })
		end
	end
	local options = spells.SettingsDropdown
	if options then
		if not nativeLook then
			kit:Place(options, 22, 22, { "RIGHT", spells, "TOPRIGHT", WELL_RIGHT, ctrlRowMid })
		else
			kit:Place(options, nil, nil, { "RIGHT", spells, "TOPRIGHT", WELL_RIGHT, ctrlRowMid - NATIVE_ARROW_LIFT })
		end
		if spells.SettingsTopFaceIcon then
			kit:Place(spells.SettingsTopFaceIcon, nil, nil,
				{ "RIGHT", options, "LEFT", -6, nativeLook and NATIVE_ARROW_LIFT or 0 })
		end
	end
	local box = spells.SearchBox
	if box then
		if box.Instructions then box.Instructions:SetWordWrap(false) end
		local rightTarget = (hm.pad and spells.SettingsTopFaceIcon) or options
		local boxY = (not hm.pad and nativeLook) and NATIVE_ARROW_LIFT or 0
		if hm.twoRow then
			local leftX = hm.boxLeft + (hm.pad and (hm.searchIconW + 6 + hm.platePad) or hm.platePad)
			if rightTarget then
				kit:Place(box, nil, OUTER.BOX,
					{ "LEFT", spells, "TOPLEFT", leftX, ctrlRowMid },
					{ "RIGHT", rightTarget, "LEFT", -(6 + hm.platePad), boxY })
			else
				kit:Place(box, nil, OUTER.BOX,
					{ "LEFT", spells, "TOPLEFT", leftX, ctrlRowMid },
					{ "RIGHT", spells, "TOPRIGHT", WELL_RIGHT - hm.platePad, ctrlRowMid })
			end
		elseif rightTarget then
			local boxW = math.max(96, math.min(SEARCH_MAX, hm.avail))
			kit:Place(box, boxW, OUTER.BOX, { "RIGHT", rightTarget, "LEFT", -(6 + hm.platePad), boxY })
		end
		if spells.SearchBoxIcon then
			kit:Place(spells.SearchBoxIcon, nil, nil, { "RIGHT", box, "LEFT", -(6 + hm.platePad), 0 })
		end
		if spells.SearchPreviewContainer then
			kit:Place(spells.SearchPreviewContainer, nil, nil,
				{ "TOPLEFT", box, "BOTTOMLEFT", -hm.platePad, -1 },
				{ "TOPRIGHT", box, "BOTTOMRIGHT", hm.platePad, -1 })
		end
	end

	local top = -wellTop
	if rawget(spells, "BookBGHalved") then
		kit:Place(spells.BookBGHalved, nil, nil,
			{ "TOPLEFT", spells, "TOPLEFT", WELL_LEFT, top },
			{ "BOTTOMRIGHT", spells, "BOTTOMRIGHT", WELL_RIGHT, FOOT })
	end
	if rawget(spells, "BookBGLeft") then
		kit:Place(spells.BookBGLeft, nil, nil,
			{ "TOPLEFT", spells, "TOPLEFT", WELL_LEFT, top },
			{ "BOTTOMRIGHT", spells, "BOTTOM", RIM_X, FOOT })
	end
	if rawget(spells, "BookBGRight") then
		kit:Place(spells.BookBGRight, nil, nil,
			{ "TOPLEFT", spells, "TOP", RIM_X, top },
			{ "BOTTOMRIGHT", spells, "BOTTOMRIGHT", WELL_RIGHT, FOOT })
	end
	if rawget(spells, "BookCornerFlipbook") then
		kit:Place(spells.BookCornerFlipbook, 120, 124, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", WELL_RIGHT, FOOT })
	end
	local paged = spells.PagedSpellsFrame
	if paged then
		-- Anchored to the book itself, so that RedrawPages can recompute them by changing the book's height.
		local viewY = top - 14
		if rawget(paged, "View1") then
			kit:Place(paged.View1, nil, nil, { "TOPLEFT", spells, "TOPLEFT", 30 + RIM_X + (mini and PageRoom() / 2 or 0), viewY })
		end
		if rawget(paged, "View2") then
			kit:Place(paged.View2, nil, nil, { "TOPLEFT", spells, "TOPLEFT", 30 + RIM_X + BOOK_COL * 2 + 24, viewY })
		end
	end
	if wellFrame then
		wellFrame:ClearAllPoints()
		wellFrame:SetPoint("TOPLEFT", spells, "TOPLEFT", WELL_LEFT, top)
		wellFrame:SetPoint("BOTTOMRIGHT", spells, "BOTTOMRIGHT", WELL_RIGHT, FOOT)
	end
	local pc = paged and paged.PagingControls
	if pc then
		kit:Place(pc, 160, KEY_SIZE, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", WELL_RIGHT, (FOOT - KEY_SIZE) / 2 })
		if pc.PageText then
			local lift = math.floor((UI.TitleLift and UI.TitleLift(UI.TYPE.label) or 0) + 0.5)
			local arrows = not hm.pad and pc.PrevPageButton and (not pc.PrevPageButton.IsShown or pc.PrevPageButton:IsShown())
			if arrows then
				kit:Place(pc.PageText, nil, KEY_SIZE, { "RIGHT", pc.PrevPageButton, "LEFT", -8, lift })
			else
				kit:Place(pc.PageText, nil, KEY_SIZE, { "RIGHT", pc, "RIGHT", 0, lift })
			end
		end
	end
	laying = false
	if Clicks.Resize then Clicks.Resize() end
end

-- On a gamepad, changing tabs selects the first spell and opens its tooltip. For the top rows the tooltip goes below
-- the icon, so it doesn't cover the tabs.
local function PlaceSpellTooltip(tip, item)
	local button = type(item) == "table" and rawget(item, "Button")
	if not (tip and type(button) == "table") then return end
	local topRows = (rawget(item, "gridRow") or 0) <= 5
	local want = topRows and "ANCHOR_BOTTOMRIGHT" or "ANCHOR_RIGHT"
	if tip.SetAnchorType then tip:SetAnchorType(want, 0, 0) end
	tip:ClearAllPoints()
	if topRows then
		tip:SetPoint("TOPLEFT", button, "BOTTOMRIGHT", 0, 0)
	else
		tip:SetPoint("BOTTOMLEFT", button, "TOPRIGHT", 0, 0)
	end
end

-- The spell row that owns the tooltip, or nil when we shouldn't move it.
local function SpellTooltipItem(owner)
	if type(owner) ~= "table" or not (M and M.on) or not PadActive() then return nil end
	local spells = Book()
	local paged = spells and spells.PagedSpellsFrame
	if not (paged and spells:IsShown()) then return nil end
	local item = owner.GetParent and owner:GetParent()
	local view = type(item) == "table" and item.GetParent and item:GetParent()
	if view and view.GetParent and view:GetParent() == paged then return item end
	return nil
end

-- `frame` is a spell or a section header from PagedSpellsFrame.
local function DressElement(kit, frame)
	if not frame then return end
	if rawget(frame, "Backplate") then kit:Art(frame.Backplate, { 0, 0, 0, 0 }) end
	local button = rawget(frame, "Button")
	if type(button) == "table" then
		if not tipHooked[frame] and type(rawget(frame, "GamepadAdjustTooltipAnchor")) == "function" then
			tipHooked[frame] = true
			hooksecurefunc(frame, "GamepadAdjustTooltipAnchor", function(self, tip)
				if M and M.on and PadActive() then PlaceSpellTooltip(tip, self) end
			end)
		end
		-- The icon keeps Blizzard's frame and effects in every look.
		local tc = rawget(frame, "TextContainer")
		if type(tc) == "table" then
			kit:Place(tc, nil, nil, { "LEFT", button, "RIGHT", 10, 0 }, { "RIGHT", frame, "RIGHT", -4, 0 })
			Ink(kit, rawget(tc, "Name"), UI.TitleFont(UI.TYPE.body), INK.name)
			Ink(kit, rawget(tc, "SubName"), UI.TextFont(UI.TYPE.small), INK.sub)
			Ink(kit, rawget(tc, "RequiredLevel"), UI.TextFont(UI.TYPE.small), INK.level)
		end
		return
	end
	local text = rawget(frame, "Text")
	if text then
		Ink(kit, text, UI.TitleFont(UI.TYPE.title), INK.head)
		kit:Place(text, BOOK_COL * 2 - 8, nil, { "TOPLEFT", frame, "TOPLEFT", 2, -4 })
		local border = rawget(frame, "Border")
		if border then
			kit:Place(border, nil, 11, { "TOPLEFT", text, "BOTTOMLEFT", -10, -2 }, { "RIGHT", frame, "RIGHT", 0, 0 })
		end
	end
end

local gameRows = setmetatable({}, { __mode = "k" })   -- row or header -> { width, height } before we sized it

-- Blizzard sets a row's width each time it shows a page, but never its height, and it reuses rows between pages. So the
-- height is only read the first time, and the width whenever it isn't ours.
local function SizeRow(frame, w, h)
	local gw, gh = frame:GetSize()
	local was = gameRows[frame]
	if not was then
		gameRows[frame] = { gw, gh }
	elseif math.abs(gw - w) >= 0.5 then
		was[1] = gw
	end
	frame:SetSize(w, h)
end

-- Places a page's rows as Blizzard does (StaticGridLayoutFrameMixin:Layout). Calling theirs from our code would taint
-- the page and then its spell buttons, because it writes a field that Blizzard reads back.
local function PlaceGameRows(view)
	if not view then return end
	local padX, padY = view.childXPadding or 0, view.childYPadding or 0
	local cells, tall, last = {}, {}, 0
	for _, cell in ipairs({ view:GetChildren() }) do
		local row = cell.gridRow
		if row and cell.gridColumn and cell:IsShown() then
			cells[#cells + 1] = cell
			tall[row] = math.max(tall[row] or 0, cell:GetHeight())
			last = math.max(last, row)
		end
	end
	local top, y = {}, 0
	for row = 1, last do
		top[row] = y
		y = y + (tall[row] or 0) + padY
	end
	for _, cell in ipairs(cells) do
		-- Every column is as wide as its spells. Headers and spacers are always in the first.
		local x = (cell.gridColumn - 1) * (cell:GetWidth() + padX)
		cell:ClearAllPoints()
		cell:SetPoint("TOPLEFT", view, "TOPLEFT", x, -top[cell.gridRow])
	end
end

-- Lays out one page's rows closer together than Blizzard does.
local function CompactView(view, frames)
	if #frames == 0 then return end
	table.sort(frames, function(a, b)
		local ra, rb = a.gridRow or 0, b.gridRow or 0
		if ra ~= rb then return ra < rb end
		return (a.gridColumn or 0) < (b.gridColumn or 0)
	end)
	-- A page without a header at the top leaves that space empty, so its rows line up with the page beside it.
	local y = type(rawget(frames[1], "Button")) == "table" and BOOK_HEAD or 0
	local lastRow, rowH = nil, 0
	for _, frame in ipairs(frames) do
		local row = frame.gridRow or 0
		if lastRow ~= nil and row ~= lastRow then
			y = y + rowH
			rowH = 0
		end
		lastRow = row
		local isItem = type(rawget(frame, "Button")) == "table"
		if not (InCombatLockdown() and frame:IsProtected()) then
			frame:ClearAllPoints()
			if isItem then
				local col = (frame.gridColumn or 1) - 1
				SizeRow(frame, BOOK_COL - 8, 44)
				frame:SetPoint("TOPLEFT", view, "TOPLEFT", col * BOOK_COL, -y)
			else
				SizeRow(frame, BOOK_COL * 2 - 8, BOOK_HEAD - 6)
				frame:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -y)
			end
		end
		rowH = math.max(rowH, isItem and BOOK_ROW or BOOK_HEAD)
	end
end

local function DressPages(kit, spells)
	local paged = spells and spells.PagedSpellsFrame
	if not (paged and paged.EnumerateFrames) then return end
	local byView = {}
	for _, frame in paged:EnumerateFrames() do
		DressElement(kit, frame)
		local view = frame.GetParent and frame:GetParent()
		if view and frame.gridRow then
			local list = byView[view]
			if not list then list = {}; byView[view] = list end
			list[#list + 1] = frame
		end
	end
	for view, list in pairs(byView) do CompactView(view, list) end
	-- The spells and the pages are protected, so what changes in combat gets our layout after it.
	if InCombatLockdown() then
		ns.AfterCombat("spells:pages", function()
			if not (M and M.on) then return end
			LayoutBook(M.kit, spells)
			DressPages(M.kit, spells)
		end)
	end
end

local function HideButtonArt(kit, button)
	if type(button) ~= "table" then return end
	for _, method in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
		local fn = button[method]
		if type(fn) == "function" then
			local tex = fn(button)
			if type(tex) == "table" then kit:Hide(tex) end
		end
	end
end

local function PaintBook(kit, native, look)
	nativeLook = native == true and (UI.GameFrameOf and UI.GameFrameOf(look) or true)
	local spells = Book()
	if not spells then return end
	for _, key in ipairs({ "TopBar", "Bookmark", "HelpPlateButton" }) do
		kit:Hide(spells[key])
	end
	local options = spells.SettingsDropdown
	if options and not native then
		HideButtonArt(kit, options)
		kit:HideRegions(options)
		-- Keep Blizzard's menu. Its toggles rebuild the pages, and doing that from our code taints the spell buttons.
		ns.Dropdown(kit, options, { look = "key", inset = { 0, 0, 0, 0 } })
	end
	local box = spells.SearchBox
	if box then
		ns.SearchBox(kit, box, { 4, 0 })
		if box.searchIcon then kit:Place(box.searchIcon, 10, 10, { "LEFT", box, "LEFT", 2, 0 }) end
		if box.Instructions then
			kit:Text(box.Instructions, C.dim)
			kit:FontObject(box.Instructions, UI.TextFont(UI.TYPE.note))
			kit:Text(box.Instructions, C.dim)
		end
	end
	local preview = spells.SearchPreviewContainer
	if preview then
		for _, key in ipairs({ "Background", "BorderAnchor", "BotRightCorner", "BottomBorder",
			"LeftBorder", "RightBorder" }) do
			local art = rawget(preview, key)
			if art then kit:Hide(art) end
		end
		kit:Plate(preview, { panel = true, brackets = false, looks = false })
	end
	TrimPaper(kit, rawget(spells, "BookBGHalved"), PAPER_RIGHT, 0)
	TrimPaper(kit, rawget(spells, "BookBGLeft"), 0, PAPER_RIGHT)
	TrimPaper(kit, rawget(spells, "BookBGRight"), PAPER_RIGHT, 0)
	local paged = spells.PagedSpellsFrame
	if paged then
		wellFrame = ns.Own(kit, paged, "well", function(o)
			local f = CreateFrame("Frame", nil, o)
			f:SetFrameLevel(math.max(0, o:GetFrameLevel() - 1))
			return f
		end)
		if native then
			UI.Skin(wellFrame, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
			if not wellFrame.inset then
				wellFrame.inset = CreateFrame("Frame", nil, wellFrame, "InsetFrameTemplate")
				wellFrame.inset:SetAllPoints(wellFrame)
				local bg = rawget(wellFrame.inset, "Bg")
				if type(bg) == "table" and bg.SetAlpha then bg:SetAlpha(0) end
			end
			wellFrame.inset:Show()
		else
			if wellFrame.inset then wellFrame.inset:Hide() end
			UI.Skin(wellFrame, { 0, 0, 0, 0 }, C.border)
		end
	end
	local pc = paged and paged.PagingControls
	if pc then
		if pc.NextPageButton then
			HideButtonArt(kit, pc.NextPageButton)
			kit:Place(pc.NextPageButton, KEY_SIZE, KEY_SIZE, { "RIGHT", pc, "RIGHT", 0, 0 })
			local nextKey = kit:Key(pc.NextPageButton, { inset = { 0, 0, 0, 0 }, icon = Skin.GLYPH.pageBack, iconSize = 11 })
			if nextKey and nextKey.icon then nextKey.icon:SetTexCoord(1, 0, 0, 1) end
		end
		if pc.PrevPageButton then
			HideButtonArt(kit, pc.PrevPageButton)
			kit:Place(pc.PrevPageButton, KEY_SIZE, KEY_SIZE, { "RIGHT", pc.NextPageButton or pc, pc.NextPageButton and "LEFT" or "RIGHT", pc.NextPageButton and -4 or 0, 0 })
			kit:Key(pc.PrevPageButton, { inset = { 0, 0, 0, 0 }, icon = Skin.GLYPH.pageBack, iconSize = 11 })
		end
		if pc.PageText then
			kit:Text(pc.PageText, C.dim)
			kit:FontObject(pc.PageText, UI.TitleFont(UI.TYPE.label))
			kit:Text(pc.PageText, C.dim)
			if pc.PageText.SetJustifyV then pc.PageText:SetJustifyV("MIDDLE") end
		end
	end
	LayoutBook(kit, spells)
	DressPages(kit, spells)
end

-- Window size

local BOOK_H = 506
-- `small` is one page. Leave it out for the book's current state.
local function BookSize(small)
	local f = Frame()
	local spells = Book()
	if small == nil then small = IsMiniBook(f, spells) end
	local bw = BookWide(small)
	return bw, BOOK_H + WellTop(spells, bw) - WELL
end

local function PageSize(tab, small)
	if tab == PlayerSpellsUtil.FrameTabs.ClassTalents then
		return Talents.Width() + OUTER.W, Talents.Height() + OUTER.H
	elseif tab == PlayerSpellsUtil.FrameTabs.SpellBook then
		local w, h = BookSize(small)
		return w + OUTER.W, h + OUTER.H
	end
end

-- The window's maximize and restore buttons, if it has them.
local function Pair(f)
	local pair = f and rawget(f, "MaximizeMinimizeButton")
	if type(pair) == "table" and type(rawget(pair, "MaximizeButton")) == "table" then return pair end
end

-- The secure snippet that resizes the window for the open tab. It can only read protected frames in combat. The book
-- is one but the maximize button isn't, so the snippet tells one page from two by the book's width: one page is under
-- BOOK_SPLIT (440, or Blizzard's 574 and 706), two are over it (860, or 1148 and 1512).
local BOOK_SPLIT = 800
local SIZE = ([[
	local w, h
	local book = self:GetFrameRef("book")
	if self:GetFrameRef("talents"):IsShown() then
		w, h = self:GetAttribute("talents-w"), self:GetAttribute("talents-h")
	elseif book:IsShown() then
		if book:GetWidth() < %d and self:GetAttribute("small-w") then
			w, h = self:GetAttribute("small-w"), self:GetAttribute("small-h")
		else
			w, h = self:GetAttribute("book-w"), self:GetAttribute("book-h")
		end
		if w and h then
			local bw, bh = w - %d, h - %d
			if abs(book:GetWidth() - bw) >= 0.5 or abs(book:GetHeight() - bh) >= 0.5 then
				book:SetWidth(bw)
				book:SetHeight(bh)
			end
		end
	end
	if not (w and h) then return end
	local window = self:GetFrameRef("window")
	if abs(window:GetWidth() - w) >= 0.5 or abs(window:GetHeight() - h) >= 0.5 then
		window:SetWidth(w)
		window:SetHeight(h)
	end
]]):format(BOOK_SPLIT, OUTER.W, OUTER.H)

-- Makes a sizer. `events` lists which of the sizer's scripts run SIZE: show, hide, enter.
local function Sizer(parent, events)
	local f = Frame()
	local s = CreateFrame("Frame", nil, parent, "SecureHandlerShowHideTemplate, SecureHandlerEnterLeaveTemplate")
	s:SetAllPoints(f)
	s:SetFrameLevel(f:GetFrameLevel() + 1)
	s:SetMouseClickEnabled(false)
	s:EnableMouseMotion(events.enter == true)
	s:SetFrameRef("window", f)
	s:SetFrameRef("talents", f.TalentsFrame)
	s:SetFrameRef("book", f.SpellBookFrame)
	for event in pairs(events) do s:SetAttribute("_on" .. event, SIZE) end
	-- Show it only in combat. Out of combat an addon can open the window, and a secure snippet run from addon code
	-- errors with "Invalid 'self' frame handle".
	s:Hide()
	RegisterStateDriver(s, "visibility", "[combat] show; hide")
	sizers[#sizers + 1] = s
end

-- Gives the sizers the tabs' sizes, or clears them with `on` false. Waits for the end of combat.
local function Arm(on)
	if InCombatLockdown() then
		ns.AfterCombat("spells:sizers", function() Arm(M.on) end)
		return
	end
	local f = Frame()
	local pair = Pair(f)
	if on and #sizers == 0 then
		-- Blizzard sizes the window in the open tab's OnShow, so each sizer has to run after that:
		--   opening the window      the window's sizer: made after the tabs, so it shows after them
		--   book to talents         the book's sizer: the book hides after the talents show
		--   talents to book         the maximize buttons' sizer: Blizzard shows them after sizing the window
		--   anything else           the window's sizer again, when the mouse enters the window
		Sizer(f, { show = true, enter = true })
		Sizer(f.TalentsFrame, { hide = true })
		Sizer(f.SpellBookFrame, { hide = true })
		if pair then Sizer(pair, { show = true, hide = true }) end
	end
	local tabs = PlayerSpellsUtil.FrameTabs
	local sizes = {}
	if on then
		sizes.talents = { PageSize(tabs.ClassTalents) }
		if pair then
			sizes.book = { PageSize(tabs.SpellBook, false) }
			sizes.small = { PageSize(tabs.SpellBook, true) }
		else
			sizes.book = { PageSize(tabs.SpellBook) }
		end
	end
	for _, s in ipairs(sizers) do
		for _, key in ipairs({ "talents", "book", "small" }) do
			local size = sizes[key]
			s:SetAttribute(key .. "-w", size and size[1])
			s:SetAttribute(key .. "-h", size and size[2])
		end
	end
end

local function Size()
	local f = Frame()
	if not f or not (M and M.on) then return end
	local w, h
	if f:IsFrameTabActive(PlayerSpellsUtil.FrameTabs.SpellBook) then
		w, h = PageSize(PlayerSpellsUtil.FrameTabs.SpellBook)
		local spells = Book()
		if spells and w then
			local bw, bh = w - OUTER.W, h - OUTER.H
			if (math.abs(spells:GetWidth() - bw) >= 0.5 or math.abs(spells:GetHeight() - bh) >= 0.5)
				and not (InCombatLockdown() and spells:IsProtected()) then
				spells:SetSize(bw, bh)
			end
			if M and M.kit then LayoutBook(M.kit, spells) end
		end
	elseif f:IsFrameTabActive(PlayerSpellsUtil.FrameTabs.ClassTalents) then
		w, h = PageSize(PlayerSpellsUtil.FrameTabs.ClassTalents)
	end
	if not w then return end
	if math.abs(f:GetWidth() - w) < 0.5 and math.abs(f:GetHeight() - h) < 0.5 then return end
	if InCombatLockdown() and f:IsProtected() then
		ns.AfterCombat("spells:size", Size)
		return
	end
	f:SetSize(w, h)
	if Clicks.Resize then Clicks.Resize() end
end

-- Client quirk: when the book is resized while it's opening, as on its first open, View1 can be left with valid anchors
-- but no rect, so its rows are shown and never drawn. A change of the book's height makes the client compute it again.
local function RedrawPages()
	local spells = Book()
	local view = spells and spells.PagedSpellsFrame and rawget(spells.PagedSpellsFrame, "View1")
	if not (view and M and M.on and spells:IsVisible()) then return end
	local left = view:GetRect()
	if issecretvalue(left) or left then return end
	local h = spells:GetHeight()
	spells:SetHeight(h + 1)
	view:GetRect()   -- computes the rect before the height goes back
	spells:SetHeight(h)
end

local bookHeight   -- the book's height before we sized it

-- Puts back Blizzard's size for the window, the book and its rows. The book and the rows are protected, so in combat it
-- waits, and does nothing if this part is on again by then.
local function GameSize()
	if InCombatLockdown() then
		ns.AfterCombat("spells:size", GameSize)
		return
	end
	local f, spells = Frame(), Book()
	if not f or M.on then return end
	if f.UpdateSize then f:UpdateSize() end
	if not spells then return end
	-- Blizzard only sets the book's width when it changes between one page and two, and never its height.
	local w = IsMiniBook(f, spells) and spells.minimizedWidth or spells.maximizedWidth
	if w and bookHeight then spells:SetSize(w, bookHeight) end
	for frame, size in pairs(gameRows) do
		frame:SetSize(size[1], size[2])
		gameRows[frame] = nil
	end
	local paged = spells.PagedSpellsFrame
	if paged then
		PlaceGameRows(paged.View1)
		PlaceGameRows(paged.View2)
	end
end

---------------------------------------------------------------------------
-- Click casting
---------------------------------------------------------------------------
-- A page over the spellbook, for binding clicks and keys to spells on ShyFrames' unit frames. The list of spells is on
-- the left. On the right is the "pad", which takes the click or key for the picked spell, over ShyFrames' list of
-- bindings (T:ClickPanel). It never touches Blizzard's secure spell buttons, and it closes in combat.
do
	local own = {}
	Clicks.own = own

	local PAGE = {
		padX = 12,
		top = 70,
		step = 24,
		searchH = 22,
		searchGap = 6,
		row = 36,
		icon = 28,
		pad = 92,
		checks = 26,
		gutter = 14,
		colGap = 10,
		wide = 600,
		fade = UI.MOTION.slow,
		slide = 22,
		beat = 0.8,
		flash = 0.45,
	}
	local ACTS = {
		{ kind = "act", name = "Target", what = "target", sub = "What a left click does" },
		{ kind = "act", name = "Menu", what = "menu", sub = "What a right click does" },
	}
	local MODS = {
		{ key = "shift", label = "Shift", down = function() return IsShiftKeyDown() end },
		{ key = "ctrl", label = "Ctrl", down = function() return IsControlKeyDown() end },
		{ key = "alt", label = "Alt", down = function() return IsAltKeyDown() end },
	}
	local TAB_ICON = TAB.slot
	local DIM = UI.TAB_DIM
	local binding = false
	local syncing = false
	local asked = {}
	local visualRows = {}   -- the list's rows, reused each draw: { head = item } or { a = item, b = item }
	local DrawPage, Sync

	local function Binder()
		local frames = Shy.addons.Frames
		return frames and frames.BindClick and frames.ClickInput and frames.ClickKeyInput and frames.ClicksOf
			and frames.ClickWords and frames.ClickPanel and frames.ClickIcon and frames.ClickArt and frames or nil
	end

	local function OnBook()
		local f, spells = Frame(), Book()
		return f ~= nil and spells ~= nil and f:IsShown() and spells:IsShown()
			and f:IsFrameTabActive(PlayerSpellsUtil.FrameTabs.SpellBook)
	end

	local function Text(parent, font, color)
		return UI.Words(parent, font, color)
	end

	local function Gradient(tex, way, r, g, b, a, r2, g2, b2, a2)
		tex:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(tex, way, r, g, b, a, r2, g2, b2, a2)
	end

	local function RampBar(tex)
		local r0, g0, b0 = Shy.Brand.Ramp(0)
		local r1, g1, b1 = Shy.Brand.Ramp(1)
		Gradient(tex, "VERTICAL", r0, g0, b0, 1, r1, g1, b1, 1)
	end

	local function AllSpells()
		return ns.T.db.options.clickAll ~= false
	end

	local function AllRanks()
		if ns.T.db.options.clickRanks ~= nil then return ns.T.db.options.clickRanks == true end
		return C_CVar ~= nil and C_CVar.GetCVarBool ~= nil and C_CVar.GetCVarBool("ShowAllSpellRanks") == true
	end

	local function ActiveSkillLine()
		local spells = Book()
		local active = spells and spells.GetActiveCategoryMixin and spells:GetActiveCategoryMixin()
		if type(active) == "table" and type(active.skillLineIndex) == "number" then
			return active.skillLineIndex
		end
		return nil
	end

	local function OnSpellLoaded()
		if M and M.on and binding and own.page and own.page:IsShown() then DrawPage() end
	end

	-- Adds one skill line's castable spells to `out`. `query` must be lowercase. Returns the line's name and how many it
	-- added, or nil for a hidden line.
	local function LineSpells(line, ranks, query, out)
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if not info or info.shouldHide then return nil end
		local bank = Enum.SpellBookSpellBank.Player
		local spellType = Enum.SpellBookItemType.Spell
		local general = line == Enum.SpellBookSkillLineIndex.General
		local name = general and GENERAL_SPELLS or info.name
		local start = #out
		for i = 1, info.numSpellBookItems or 0 do
			local slot = info.itemIndexOffset + i
			if C_SpellBook.GetSpellBookItemType(slot, bank) == spellType
				and not C_SpellBook.IsSpellBookItemPassive(slot, bank) then
				local low = C_SpellBook.IsSpellBookItemLowRank(slot, bank) == true
				if ranks or not low then
					local itemInfo = C_SpellBook.GetSpellBookItemInfo(slot, bank)
					if itemInfo and itemInfo.name and itemInfo.spellID and not itemInfo.isPassive then
						if not query or itemInfo.name:lower():find(query, 1, true) then
							local sub = itemInfo.subName or ""
							if sub == "" and C_Spell and C_Spell.GetSpellSubtext then
								local subtext = C_Spell.GetSpellSubtext(itemInfo.spellID)
								if subtext and subtext ~= "" then
									sub = subtext
								elseif not asked[itemInfo.spellID] and Shy.Load and Shy.Load.Spell then
									asked[itemInfo.spellID] = true
									Shy.Load.Spell(itemInfo.spellID, OnSpellLoaded)
								end
							end
							out[#out + 1] = {
								kind = "spell", slot = slot, bank = bank, name = itemInfo.name,
								icon = itemInfo.iconID, spell = itemInfo.spellID, sub = sub, low = low,
							}
						end
					end
				end
			end
		end
		return name, #out - start
	end

	-- Returns the list, the book's open skill line, and that line's header item when the list should scroll to it.
	local function PageItems()
		local query = own.page and own.page.query
		local ranks = AllRanks()
		local list = {}
		local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
		if query then
			for _, act in ipairs(ACTS) do
				if act.name:lower():find(query, 1, true) then list[#list + 1] = act end
			end
			for line = 1, numLines do
				LineSpells(line, ranks, query, list)
			end
			return list, nil, nil
		end
		for _, act in ipairs(ACTS) do list[#list + 1] = act end
		local active = ActiveSkillLine()
		local startItem
		if not AllSpells() and active and active >= 1 and active <= numLines then
			LineSpells(active, ranks, nil, list)
			return list, active, nil
		end
		local scratch = {}
		for line = 1, numLines do
			wipe(scratch)
			local title, count = LineSpells(line, ranks, nil, scratch)
			if title and count and count > 0 then
				local head = { kind = "head", name = title }
				if line == active and line ~= Enum.SpellBookSkillLineIndex.General then startItem = head end
				list[#list + 1] = head
				for i = 1, count do list[#list + 1] = scratch[i] end
			end
		end
		return list, active, startItem
	end

	-- Fills visualRows. Returns how many rows there are and how many come before startItem.
	local function BuildVisualRows(items, cols, startItem)
		local n, startRow = 0, nil
		local i, total = 1, #items
		while i <= total do
			local item = items[i]
			n = n + 1
			local row = visualRows[n]
			if not row then row = {}; visualRows[n] = row end
			if item.kind == "head" then
				if item == startItem then startRow = n - 1 end
				row.head, row.a, row.b = item, nil, nil
				i = i + 1
			else
				row.head, row.a, row.b = nil, item, nil
				i = i + 1
				if cols == 2 and i <= total and items[i].kind ~= "head" then
					row.b = items[i]
					i = i + 1
				end
			end
		end
		for k = #visualRows, n + 1, -1 do visualRows[k] = nil end
		return n, startRow
	end

	-- Returns a name or a spell ID to bind. The highest rank binds by name, so it follows new ranks you train. A lower
	-- rank binds by ID, so it stays that rank.
	local function What(item)
		if item.kind == "act" then return item.what, nil end
		if item.low then return nil, item.spell end
		return item.name, nil
	end

	local function ClicksOf(frames, item)
		local words = {}
		for i, input in ipairs(frames:ClicksOf(What(item))) do words[i] = frames:ClickWords(input) end
		return table.concat(words, ", ")
	end

	local function Same(a, b)
		if not (a and b) then return false end
		local an, ai = What(a)
		local bn, bi = What(b)
		return an == bn and ai == bi
	end

	local function Bind(item, input)
		local frames = Binder()
		if not (frames and item and input) then return end
		local name, id = What(item)
		local held = false
		for _, other in ipairs(frames:ClicksOf(name, id)) do
			if other == input then held = true end
		end
		local what = name or id
		if held then what = nil end
		local ok, why = frames:BindClick(input, what)
		own.page.table:Say((not ok and why) or nil)
		if ok then
			local sound = what and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
			if sound then PlaySound(sound) end
			local pad = own.page and own.page.pad
			if pad and pad.flashAnim then
				pad.flashAnim:Stop()
				pad.flashAnim:Play()
			end
		end
		DrawPage()
	end

	local function DrawPad()
		local page, frames = own.page, Binder()
		if not (page and frames) then return end
		local pad, item = page.pad, page.picked
		local picture = item and (item.icon or (item.what and frames:ClickIcon(item.what))) or nil
		pad.icon:SetShown(picture ~= nil)
		pad.slot:Empty(picture == nil)
		if picture then UI.Mipped(pad.icon, picture) end
		local r, g, b = Theme.Accent()
		local anyMod = false
		for _, chip in ipairs(pad.chips) do
			local down = item ~= nil and chip.down ~= nil and chip.down() == true
			if down then anyMod = true end
			chip:SetAlpha(item and 1 or 0.45)
			if down then
				chip.fill:SetColorTexture(r, g, b, 0.34)
				UI.SetBorder(chip, C.alert)
				UI.Ink(chip.text, C.text)
			else
				chip.fill:SetColorTexture(0, 0, 0, 0.42)
				UI.SetBorder(chip, C.border)
				UI.Ink(chip.text, C.dim)
			end
		end
		if not item then
			pad.name:SetText("No spell picked")
			UI.Ink(pad.name, C.dim)
			pad.words:SetText("Choose a spell on the left")
			UI.Ink(pad.words, C.dim)
			pad.hint:SetText("Pick a spell to start binding")
			UI.Ink(pad.hint, C.dim)
			pad.glow:Hide()
			pad.breath:Stop()
			return
		end
		local title = (item.low and item.sub and item.sub ~= "") and (item.name .. " (" .. item.sub .. ")") or item.name
		pad.name:SetText(title)
		UI.Ink(pad.name, C.text)
		local clicks = ClicksOf(frames, item)
		pad.words:SetText(clicks ~= "" and clicks or "Not bound yet")
		UI.Ink(pad.words, clicks ~= "" and C.alert or C.dim)
		pad.hint:SetText(anyMod and "Now click here or press a key" or "Click here or press any key")
		UI.Ink(pad.hint, anyMod and C.alert or C.dim)
		pad.glow:Show()
		if not pad.breath:IsPlaying() then pad.breath:Play() end
	end

	local function Pad(page)
		local pad = CreateFrame("Button", nil, page)
		local well = pad:CreateTexture(nil, "BACKGROUND", nil, -2)
		well:SetAllPoints()
		Gradient(well, "VERTICAL", 0, 0, 0, 0.28, 0, 0, 0, 0.52)
		local edge = pad:CreateTexture(nil, "BORDER")
		edge:SetAllPoints()
		edge:SetTexture(Skin.FRAME)
		edge:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
		UI.Tint(edge, C.border)
		pad.glow = CreateFrame("Frame", nil, pad)
		pad.glow:SetAllPoints()
		pad.glow:SetFrameLevel(pad:GetFrameLevel())
		local soft = pad.glow:CreateTexture(nil, "ARTWORK")
		soft:SetAllPoints()
		soft:SetTexture(Skin.GLOW)
		soft:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
		soft:SetBlendMode("ADD")
		UI.Tint(soft, Theme.Accent)
		pad.breath = pad.glow:CreateAnimationGroup()
		pad.breath:SetLooping("BOUNCE")
		local fade = pad.breath:CreateAnimation("Alpha")
		fade:SetFromAlpha(0.9)
		fade:SetToAlpha(0.32)
		fade:SetDuration(PAGE.beat)
		fade:SetSmoothing("IN_OUT")
		pad.glow:Hide()
		local flash = CreateFrame("Frame", nil, pad)
		flash:SetAllPoints()
		flash:SetFrameLevel(pad:GetFrameLevel() + 2)
		flash:SetAlpha(0)
		local flashTex = flash:CreateTexture(nil, "OVERLAY")
		flashTex:SetAllPoints()
		flashTex:SetColorTexture(1, 1, 1, 1)
		UI.Tint(flashTex, Theme.Accent)
		pad.flashAnim = flash:CreateAnimationGroup()
		local flashFade = pad.flashAnim:CreateAnimation("Alpha")
		flashFade:SetFromAlpha(0.38)
		flashFade:SetToAlpha(0)
		flashFade:SetDuration(PAGE.flash)
		flashFade:SetSmoothing("OUT")
		pad.icon = pad:CreateTexture(nil, "ARTWORK")
		pad.icon:SetSize(32, 32)
		pad.icon:SetPoint("TOPLEFT", 10, -10)
		pad.icon:SetTexCoord(unpack(ICON))
		pad.slot = Slot.New(pad, { to = pad.icon, icon = pad.icon, hover = false })
		pad.name = Text(pad, UI.TitleFont(UI.TYPE.label))
		pad.name:SetPoint("TOPLEFT", pad.icon, "TOPRIGHT", 8, -1)
		pad.name:SetWordWrap(false)
		pad.words = Text(pad, UI.TextFont(UI.TYPE.note), C.dim)
		pad.words:SetPoint("TOPLEFT", pad.name, "BOTTOMLEFT", 0, -2)
		pad.words:SetWordWrap(false)
		local rule = pad:CreateTexture(nil, "BORDER")
		rule:SetHeight(1)
		rule:SetPoint("TOPLEFT", pad, "TOPLEFT", 8, -48)
		rule:SetPoint("TOPRIGHT", pad, "TOPRIGHT", -8, -48)
		UI.Paint(rule, C.border, UI.RULE.faint)
		pad.hint = Text(pad, UI.TextFont(UI.TYPE.note), C.dim)
		pad.hint:SetPoint("TOPLEFT", pad, "TOPLEFT", 10, -53)
		pad.hint:SetWordWrap(false)
		pad.chips = {}
		for i, def in ipairs(MODS) do
			local chip = CreateFrame("Frame", nil, pad)
			chip:SetSize(46, 16)
			chip:SetPoint("BOTTOMLEFT", pad, "BOTTOMLEFT", 10 + (i - 1) * 52, 7)
			UI.Skin(chip, { 0, 0, 0, 0 }, C.border)
			chip.fill = chip:CreateTexture(nil, "BACKGROUND")
			chip.fill:SetPoint("TOPLEFT", 1, -1)
			chip.fill:SetPoint("BOTTOMRIGHT", -1, 1)
			chip.fill:SetColorTexture(0, 0, 0, 0.42)
			chip.text = Text(chip, UI.TextFont(UI.TYPE.note), C.dim)
			chip.text:SetPoint("CENTER", 0, 0)
			chip.text:SetText(def.label)
			chip.down = def.down
			pad.chips[i] = chip
		end
		pad:RegisterForClicks("AnyUp")
		pad:SetScript("OnClick", function(_, click)
			if page.search then page.search:ClearFocus() end
			local frames = Binder()
			if frames and page.picked then Bind(page.picked, frames:ClickInput(click)) end
		end)
		pad:RegisterEvent("MODIFIER_STATE_CHANGED")
		pad:SetScript("OnEvent", function()
			if page:IsShown() then DrawPad() end
		end)
		return pad
	end

	local function PageSearch(page)
		local box = CreateFrame("EditBox", nil, page)
		box:SetHeight(PAGE.searchH)
		box:SetAutoFocus(false)
		box:SetFontObject(UI.TextFont(UI.TYPE.note))
		box:SetTextInsets(20, 18, 0, 0)
		box:SetMaxLetters(40)
		UI.Skin(box, C.bg, C.border)
		box.glass = box:CreateTexture(nil, "OVERLAY")
		box.glass:SetSize(10, 10)
		box.glass:SetPoint("LEFT", 6, 0)
		box.glass:SetAtlas("common-search-magnifyingglass")
		box.glass:SetDesaturated(true)
		UI.Tint(box.glass, C.dim)
		box.hint = Text(box, UI.TextFont(UI.TYPE.note), C.dim)
		box.hint:SetPoint("LEFT", 20, 0)
		box.hint:SetText(SEARCH)
		local clear = CreateFrame("Button", nil, box)
		clear:SetSize(16, 16)
		clear:SetPoint("RIGHT", -2, 0)
		local x = clear:CreateTexture(nil, "ARTWORK")
		x:SetSize(8, 8)
		x:SetPoint("CENTER")
		UI.Mipped(x, Shy.MEDIA .. "GlyphClose")
		UI.Tint(x, C.dim)
		clear:SetScript("OnEnter", function() UI.Tint(x, C.text) end)
		clear:SetScript("OnLeave", function() UI.Tint(x, C.dim) end)
		clear:SetScript("OnClick", function()
			box:SetText("")
			box:ClearFocus()
		end)
		clear:Hide()
		box.clear = clear
		box:SetScript("OnEscapePressed", function(self)
			if (self:GetText() or "") ~= "" then self:SetText("") end
			self:ClearFocus()
		end)
		box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		box:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
		box:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
		box:SetScript("OnTextChanged", function(self)
			local text = strtrim(self:GetText() or "")
			local empty = text == ""
			self.hint:SetShown(empty)
			self.clear:SetShown(not empty)
			local nextQuery = not empty and text:lower() or nil
			if page.query ~= nextQuery then
				page.query = nextQuery
				page.offset = 0
				if page:IsShown() then DrawPage() end
			end
		end)
		return box
	end

	local function PageHeader(page)
		local head = CreateFrame("Frame", nil, page)
		head:SetHeight(PAGE.row - 4)
		head.text = Text(head, UI.TitleFont(UI.TYPE.body), C.head)
		head.text:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 5)
		head.rule = head:CreateTexture(nil, "ARTWORK")
		head.rule:SetHeight(1)
		head.rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 1)
		head.rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 1)
		head:Hide()
		return head
	end

	local function ShowCellTip(self)
		local item = self.item
		if not (item and GameTooltip) then return end
		if item.kind == "spell" and item.spell and GameTooltip.SetSpellByID then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetSpellByID(item.spell, false, true)
			GameTooltip:Show()
		elseif item.kind == "act" then
			UI.Tip(self, item.name, item.sub, { side = "LEFT" })
		end
	end

	local function HideCellTip(self)
		if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
		UI.TipHide(self)
	end

	local function PageCell(page)
		local cell = CreateFrame("Button", nil, page)
		cell:SetHeight(PAGE.row - 4)
		cell.icon = cell:CreateTexture(nil, "ARTWORK")
		cell.icon:SetSize(PAGE.icon, PAGE.icon)
		cell.icon:SetPoint("LEFT")
		cell.icon:SetTexCoord(unpack(ICON))
		cell.slot = Slot.New(cell, { to = cell.icon, icon = cell.icon, hover = false })
		cell.hot = cell:CreateTexture(nil, "HIGHLIGHT")
		cell.hot:SetPoint("TOPLEFT", cell.icon, "TOPRIGHT", 4, 0)
		cell.hot:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", 0, 0)
		cell.wash = cell:CreateTexture(nil, "BACKGROUND")
		cell.wash:SetPoint("TOPLEFT", cell.icon, "TOPRIGHT", 4, 0)
		cell.wash:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", 0, 0)
		cell.mark = cell:CreateTexture(nil, "ARTWORK")
		cell.mark:SetWidth(2)
		cell.mark:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, 0)
		cell.mark:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", 0, 0)
		cell.rank = Text(cell, UI.TextFont(UI.TYPE.note), C.dim)
		cell.rank:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -6, -2)
		cell.rank:SetJustifyH("RIGHT")
		cell.rank:SetWordWrap(false)
		cell.rank:Hide()
		cell.name = Text(cell, UI.TitleFont(UI.TYPE.label))
		cell.name:SetPoint("TOPLEFT", cell.icon, "TOPRIGHT", 8, -1)
		cell.name:SetWordWrap(false)
		cell.sub = Text(cell, UI.TextFont(UI.TYPE.note), C.dim)
		cell.sub:SetPoint("TOPLEFT", cell.name, "BOTTOMLEFT", 0, -1)
		cell.sub:SetWordWrap(false)
		cell:SetScript("OnEnter", ShowCellTip)
		cell:SetScript("OnLeave", HideCellTip)
		cell:SetScript("OnClick", function(self)
			local item = self.item
			if not item then return end
			if page.search then page.search:ClearFocus() end
			page.picked = item
			page.table:Say(nil)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			DrawPage()
		end)
		cell:Hide()
		return cell
	end

	local function PageBounds()
		local head = own.head
		local l, _, r, b = UI.LookInside(head and (head.look or head.native and (head.gameLook or Theme.GAME_LOOK)) or nil)
		l, r, b = math.max(2, l or 2), math.max(2, r or 2), math.max(2, b or 2)
		local f = Frame()
		local fw, fh = f and f:GetWidth() or 0, f and f:GetHeight() or 0
		if fw < 100 or fh < 100 then
			fw, fh = PageSize(PlayerSpellsUtil.FrameTabs.SpellBook)
		end
		return l, r, b, math.max(200, (fw or 446) - l - r), math.max(200, (fh or 533) - WIN.head - b)
	end

	local function PlacePage()
		local page, frame = own.page, Frame()
		if not (page and frame) then return end
		local l, r, b = PageBounds()
		page:ClearAllPoints()
		page:SetPoint("TOPLEFT", frame, "TOPLEFT", l, -WIN.head)
		page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -r, b)
	end

	local function LayPage()
		local page = own.page
		if not page then return end
		local _, _, _, width, height = PageBounds()
		local wide = width >= PAGE.wide
		local cols = wide and 2 or 1
		local inner = width - 2 * PAGE.padX - PAGE.gutter
		local right = wide and math.min(340, math.floor(inner * 0.40)) or math.floor(inner * 0.505)
		local left = inner - right
		local cellW = cols == 2 and math.floor((left - PAGE.colGap) / 2) or left
		local top = PAGE.top + PAGE.step
		local listTop = top + PAGE.searchH + PAGE.searchGap
		local count = math.max(3, math.floor((height - listTop - PAGE.checks - 10) / PAGE.row))
		page.search:ClearAllPoints()
		page.search:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX, -top)
		page.search:SetWidth(left)
		for i = #page.headers + 1, count do page.headers[i] = PageHeader(page) end
		for i, head in ipairs(page.headers) do
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX, -(listTop + (i - 1) * PAGE.row))
			head:SetWidth(left)
			if i > count then head:Hide() end
		end
		local needCells = count * cols
		for i = #page.cells + 1, needCells do page.cells[i] = PageCell(page) end
		for i, cell in ipairs(page.cells) do
			if i <= needCells then
				local rowIdx = math.floor((i - 1) / cols)
				local colIdx = (i - 1) % cols
				cell:ClearAllPoints()
				cell:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX + colIdx * (cellW + PAGE.colGap),
					-(listTop + rowIdx * PAGE.row))
				cell:SetWidth(cellW)
				cell.name:SetWidth(cellW - PAGE.icon - 12)
				cell.sub:SetWidth(cellW - PAGE.icon - 12)
			else
				cell.item = nil
				cell:Hide()
			end
		end
		page.none:SetWidth(left)
		local trackH = count * PAGE.row - 4
		page.track:ClearAllPoints()
		page.track:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX + left + 3, -listTop)
		page.track:SetSize(3, trackH)
		local foot = listTop + count * PAGE.row + 6
		page.all:ClearAllPoints()
		page.all:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX, -foot)
		page.ranks:ClearAllPoints()
		page.ranks:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX + 94, -foot)
		local x = PAGE.padX + left + PAGE.gutter
		page.between:ClearAllPoints()
		page.between:SetPoint("TOPLEFT", page, "TOPLEFT", x - PAGE.gutter / 2, -PAGE.top)
		page.between:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", x - PAGE.gutter / 2, 12)
		page.step2.badge:ClearAllPoints()
		page.step2.badge:SetPoint("TOPLEFT", page, "TOPLEFT", x, -PAGE.top)
		local pad = page.pad
		pad:ClearAllPoints()
		pad:SetPoint("TOPLEFT", page, "TOPLEFT", x, -top)
		pad:SetSize(right, PAGE.pad)
		pad.name:SetWidth(right - 60)
		pad.words:SetWidth(right - 60)
		pad.hint:SetWidth(right - 20)
		page.table:ClearAllPoints()
		page.table:SetPoint("TOPLEFT", page, "TOPLEFT", x, -(top + PAGE.pad + 10))
		page.table:Fit(right, height - (top + PAGE.pad + 10) - 10)
		page.left, page.cellW, page.cols, page.count, page.listTop = left, cellW, cols, count, listTop
		page.laid = ("%dx%d"):format(math.floor(width + 0.5), math.floor(height + 0.5))
	end

	local function BuildPage()
		local frames, spells = Binder(), Book()
		if not (frames and spells) then return end
		local page = CreateFrame("Frame", nil, spells)
		page:SetFrameLevel(math.max(spells:GetFrameLevel() + 30, 220))
		page:EnableMouse(true)
		page:EnableMouseWheel(true)
		page:Hide()
		page.offset = 0

		local ground = page:CreateTexture(nil, "BACKGROUND", nil, -3)
		ground:SetAllPoints()
		UI.Paint(ground, C.panel, 1)
		local depth = page:CreateTexture(nil, "BACKGROUND", nil, -2)
		depth:SetAllPoints()
		Gradient(depth, "VERTICAL", 0, 0, 0, 0.42, 0, 0, 0, 0)
		local headerBand = page:CreateTexture(nil, "BACKGROUND", nil, -1)
		headerBand:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
		headerBand:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
		headerBand:SetHeight(PAGE.top - 12)
		Gradient(headerBand, "VERTICAL", 0, 0, 0, 0.04, 0, 0, 0, 0.28)
		local under = page:CreateTexture(nil, "BORDER")
		under:SetHeight(1)
		under:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -(PAGE.top - 12))
		under:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -(PAGE.top - 12))
		UI.Paint(under, C.border, UI.RULE.line)
		page.between = page:CreateTexture(nil, "BORDER")
		page.between:SetWidth(1)
		UI.Paint(page.between, C.border, UI.RULE.faint)

		page.icon = page:CreateTexture(nil, "ARTWORK")
		page.icon:SetSize(34, 34)
		page.icon:SetPoint("TOPLEFT", PAGE.padX, -13)
		page.icon:SetTexCoord(unpack(ICON))
		frames:ClickArt(page.icon)
		Slot.New(page, { to = page.icon, icon = page.icon, hover = false })
		page.done = UI.Button(page, "Done", 60, function()
			binding = false
			Sync()
		end)
		page.done:SetPoint("RIGHT", page, "TOPRIGHT", -PAGE.padX, -30)
		page.title = Text(page, UI.TitleFont(UI.TYPE.heading), C.head)
		page.title:SetPoint("TOPLEFT", page.icon, "TOPRIGHT", 10, 2)
		page.title:SetText("Click casting")
		page.note = Text(page, UI.TextFont(UI.TYPE.body), C.dim)
		page.note:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -2)
		page.note:SetPoint("RIGHT", page.done, "LEFT", -10, 0)
		page.note:SetWordWrap(false)
		page.note:SetText("Cast on a unit frame with one click or key.")

		local function Step(number, words)
			local badge = CreateFrame("Frame", nil, page)
			badge:SetSize(18, 18)
			UI.Skin(badge, C.bg, C.border)
			local n = Text(badge, UI.TitleFont(UI.TYPE.label), C.alert)
			n:SetPoint("CENTER", 0, 0)
			n:SetText(number)
			local w = Text(page, UI.TitleFont(UI.TYPE.label), C.head)
			w:SetPoint("LEFT", badge, "RIGHT", 7, 0)
			w:SetText(words)
			w.badge, w.number = badge, n
			return w
		end
		page.step1 = Step("1", "Pick a spell")
		page.step1.badge:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX, -PAGE.top)
		page.step2 = Step("2", "Give it a click or a key")

		page.search = PageSearch(page)
		page.headers = {}
		page.cells = {}
		local listTop = PAGE.top + PAGE.step + PAGE.searchH + PAGE.searchGap
		page.none = Text(page, UI.TextFont(UI.TYPE.body), C.dim)
		page.none:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX, -(listTop + 8))
		page.none:SetText("No spells match your search.")
		page.track = page:CreateTexture(nil, "BACKGROUND", nil, 1)
		page.track:SetColorTexture(0, 0, 0, 0.35)
		page.track:Hide()
		page.thumb = page:CreateTexture(nil, "ARTWORK")
		page.thumb:SetWidth(3)
		UI.Paint(page.thumb, C.border)
		page:SetScript("OnMouseWheel", function(self, delta)
			local step = IsShiftKeyDown() and 3 or 1
			self.offset = math.max(0, self.offset - delta * step)
			DrawPage()
		end)
		page.all = UI.Checkbox(page, "All spells", function() return AllSpells() end, function(on)
			ns.T.db.options.clickAll = on
			page.offset = 0
			DrawPage()
		end, { box = 14, size = 11, desc = "Lists every spell in your book. When off, you only see the open tab's spells." })
		page.ranks = UI.Checkbox(page, "All ranks", function() return AllRanks() end, function(on)
			ns.T.db.options.clickRanks = on
			page.offset = 0
			DrawPage()
		end, { box = 14, size = 11, desc = "Lists every rank of a spell you know, so you can bind a cheaper rank to a different click." })

		page.pad = Pad(page)
		page.table = frames:ClickPanel(page)
		page.table.how = "Nothing bound yet."
		page.table.changed = function()
			if page:IsShown() then DrawPage() end
		end

		page:EnableKeyboard(true)
		page:SetScript("OnKeyDown", function(self, key)
			local typing = self.search and self.search:HasFocus()
			local binder = Binder()
			local input = (not typing) and self.picked and binder and self:IsMouseOver() and binder:ClickKeyInput(key)
			if not InCombatLockdown() then self:SetPropagateKeyboardInput(not input) end
			if input then Bind(self.picked, input) end
		end)

		page.arrive = page:CreateAnimationGroup()
		local fade = page.arrive:CreateAnimation("Alpha")
		fade:SetFromAlpha(0)
		fade:SetToAlpha(1)
		fade:SetDuration(PAGE.fade)
		fade:SetSmoothing("OUT")
		page.slides = {}
		for i, piece in ipairs({ page.pad, page.table }) do
			local slide = piece:CreateAnimationGroup()
			local from = slide:CreateAnimation("Translation")
			from:SetOffset(PAGE.slide, 0)
			from:SetDuration(0)
			from:SetOrder(1)
			local back = slide:CreateAnimation("Translation")
			back:SetOffset(-PAGE.slide, 0)
			back:SetDuration(PAGE.fade)
			back:SetSmoothing("OUT")
			back:SetOrder(2)
			page.slides[i] = slide
		end

		page:SetScript("OnHide", function(self)
			binding = false
			if self.search then
				self.search:ClearFocus()
				if (self.search:GetText() or "") ~= "" then self.search:SetText("") end
			end
			self.query = nil
			self:Hide()
			if own.clicks and M and M.on then Sync() end
		end)
		page:RegisterEvent("PLAYER_REGEN_DISABLED")
		page:SetScript("OnEvent", function(self)
			if not binding then return end
			binding = false
			self:Hide()
			Sync()
		end)
		own.page = page
		PlacePage()
	end

	local function DrawCell(cell, item, frames, showRank, cellW, hot, r, g, b)
		cell.item = item
		cell:SetShown(item ~= nil)
		if not item then return end
		local picture = item.icon or (item.what and frames:ClickIcon(item.what)) or nil
		local picked = Same(item, own.page.picked)
		cell.icon:SetShown(picture ~= nil)
		cell.slot:Empty(picture == nil)
		cell.slot:Steel(picked and SC.hover or nil)
		if picture then UI.Mipped(cell.icon, picture) end
		cell.wash:SetShown(picked)
		cell.mark:SetShown(picked)
		cell.name:SetText(item.name)
		UI.Ink(cell.name, C.text)
		Gradient(cell.hot, "HORIZONTAL", hot[1], hot[2], hot[3], 0.22, hot[1], hot[2], hot[3], 0)
		if picked then
			Gradient(cell.wash, "HORIZONTAL", r, g, b, 0.08, r, g, b, 0.34)
			RampBar(cell.mark)
		end
		local clicks = ClicksOf(frames, item)
		local hasRank = item.kind == "spell" and showRank and clicks ~= "" and item.sub and item.sub ~= ""
		cell.rank:SetShown(hasRank)
		if hasRank then
			cell.rank:SetText(item.sub)
			local rankW = math.min(54, math.max(34, (cell.rank:GetStringWidth() or 36) + 6))
			cell.name:SetWidth(math.max(40, cellW - PAGE.icon - 14 - rankW))
		else
			cell.name:SetWidth(cellW - PAGE.icon - 12)
		end
		if clicks ~= "" then
			cell.sub:SetText(clicks)
			UI.Ink(cell.sub, C.alert)
		else
			cell.sub:SetText(item.sub or "")
			UI.Ink(cell.sub, C.dim)
		end
	end

	DrawPage = function()
		local page, frames = own.page, Binder()
		if not (page and frames) then return end
		local _, _, _, width, height = PageBounds()
		local key = ("%dx%d"):format(math.floor(width + 0.5), math.floor(height + 0.5))
		if page.laid ~= key then LayPage() end
		local items, at, startItem = PageItems()
		local cols = page.cols or 1
		local totalRows, startRow = BuildVisualRows(items, cols, startItem)
		local most = math.max(0, totalRows - page.count)
		if at ~= page.at and not page.query then
			page.at = at
			page.offset = startRow or 0
		end
		page.offset = math.min(page.offset, most)
		local hot = C.hot
		local bdr = C.border
		local r, g, b = Theme.Accent()
		local showRank = AllRanks()
		local cellW = page.cellW or page.left
		for i = 1, page.count do
			local vr = visualRows[page.offset + i]
			local head = page.headers[i]
			local c1 = page.cells[(i - 1) * cols + 1]
			local c2 = cols == 2 and page.cells[(i - 1) * cols + 2] or nil
			if vr and vr.head then
				head:Show()
				head.text:SetText(vr.head.name)
				Gradient(head.rule, "HORIZONTAL", bdr[1], bdr[2], bdr[3], 0.55, bdr[1], bdr[2], bdr[3], 0)
				DrawCell(c1, nil, frames, showRank, cellW, hot, r, g, b)
				if c2 then DrawCell(c2, nil, frames, showRank, cellW, hot, r, g, b) end
			else
				head:Hide()
				DrawCell(c1, vr and vr.a or nil, frames, showRank, cellW, hot, r, g, b)
				if c2 then DrawCell(c2, vr and vr.b or nil, frames, showRank, cellW, hot, r, g, b) end
			end
		end
		page.none:SetShown(totalRows == 0)
		local scrollable = most > 0
		page.track:SetShown(scrollable)
		page.thumb:SetShown(scrollable)
		if scrollable then
			local track = page.count * PAGE.row - 4
			local long = math.max(18, track * page.count / totalRows)
			page.thumb:SetHeight(long)
			page.thumb:ClearAllPoints()
			page.thumb:SetPoint("TOPLEFT", page, "TOPLEFT", PAGE.padX + page.left + 3,
				-(page.listTop + (track - long) * page.offset / most))
		end
		local _, class = UnitClass("player")
		page.all:Refresh()
		page.ranks:SetShown(class ~= "ROGUE" and class ~= "WARRIOR")
		page.ranks:Refresh()
		DrawPad()
		page.table:Refresh()
	end

	local function BuildTab()
		if own.clicks then return own.clicks end
		local spells = Book()
		if not spells then return nil end
		local tab = CreateFrame("Button", "ShySkinSpellClicks", spells)
		tab:SetSize(TAB.w, TAB.h)
		tab:SetPoint("TOPLEFT", Frame(), "TOPRIGHT", 0, -TAB.top)
		tab:SetFrameLevel(spells:GetFrameLevel() + 1)
		tab.wash = tab:CreateTexture(nil, "BACKGROUND", nil, -7)
		tab.wash:SetPoint("TOPLEFT", 0, 1)
		tab.wash:SetPoint("BOTTOMRIGHT", 0, -1)
		tab.hot = tab:CreateTexture(nil, "HIGHLIGHT")
		tab.hot:SetPoint("TOPLEFT", 0, 1)
		tab.hot:SetPoint("BOTTOMRIGHT", 0, -1)
		tab.line = tab:CreateTexture(nil, "ARTWORK")
		tab.line:SetPoint("TOPLEFT")
		tab.line:SetPoint("BOTTOMLEFT")
		tab.line:SetWidth(2)
		tab.icon = tab:CreateTexture(nil, "ARTWORK")
		tab.icon:SetSize(TAB_ICON, TAB_ICON)
		tab.icon:SetPoint("CENTER", tab, "CENTER", TAB.x, 0)
		tab.icon:SetTexCoord(unpack(ICON))
		tab.slot = Slot.New(tab, { to = tab.icon, icon = tab.icon })
		tab:SetScript("OnEnter", function(self)
			self.over = true
			UI.Tip(self, "Click casting", "Bind clicks on your unit frames to spells.", { side = "RIGHT" })
			Sync()
		end)
		tab:SetScript("OnLeave", function(self)
			self.over = false
			UI.TipHide(self)
			Sync()
		end)
		tab:SetScript("OnClick", function()
			if InCombatLockdown() and not binding then
				ns.T:Print("you can bind clicks once the fight is over.")
				return
			end
			binding = not binding
			PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN)
			Sync()
		end)
		tab:Hide()
		own.clicks = tab
		return tab
	end

	Sync = function()
		if syncing or not (M and M.on) then return end
		syncing = true
		local frames = Binder()
		local tab = own.clicks
		local showTab = frames ~= nil and OnBook() and not PadActive()
		if not showTab then binding = false end
		if tab then
			tab:SetShown(showTab)
			if frames then
				tab:ClearAllPoints()
				tab:SetPoint("TOPLEFT", Frame(), "TOPRIGHT", 0, -TAB.top)
				frames:ClickArt(tab.icon)
				tab.slot:Steel(binding and SC.hover or nil)
				local r, g, b = Theme.Accent()
				tab.wash:SetShown(binding)
				Gradient(tab.wash, "HORIZONTAL", r, g, b, 0.3, r, g, b, 0)
				local hot = SC.hover
				Gradient(tab.hot, "HORIZONTAL", hot[1], hot[2], hot[3], 0.16, hot[1], hot[2], hot[3], 0)
				tab.line:SetShown(binding)
				RampBar(tab.line)
				tab.icon:SetAlpha((binding or tab.over) and 1 or DIM)
			end
		end
		if own.spine then own.spine:Fit(showTab and tab or nil) end
		local open = binding and showTab and frames ~= nil
		if open and not own.page then BuildPage() end
		if own.page then
			local was = own.page:IsShown()
			own.page:SetShown(open)
			if open then
				PlacePage()
				DrawPage()
				if not was then
					own.page.arrive:Play()
					for _, slide in ipairs(own.page.slides) do slide:Play() end
				end
			end
		end
		syncing = false
	end

	function Clicks.Sync() Sync() end

	function Clicks.Hide()
		binding = false
		if own.page then own.page:Hide() end
		if own.clicks then own.clicks:Hide() end
		if own.spine then own.spine:Fit(nil) end
	end

	function Clicks.Resize()
		if not (M and M.on and own.page) then return end
		PlacePage()
		if binding and own.page:IsShown() then DrawPage() end
	end

	function Clicks.Paint(kit, head)
		own.head = head
		own.spine = ns.Spine(kit, Frame(), "bookSpine")
		BuildTab()
		if own.page then PlacePage() end
		Sync()
	end

	function Clicks.Clear()
		Clicks.Hide()
		own.head = nil
	end

	function Clicks.Watch()
		if own.watched then return end
		own.watched = true
		Shy:On("SHY_SPELLS", function()
			if M and M.on and binding and own.page and own.page:IsShown() then DrawPage() end
		end)
		for _, bus in ipairs({ "SHY_JOINED", "SHY_SLEPT" }) do
			Shy:On(bus, function()
				if M and M.on then Sync() end
			end)
		end
	end
end

-- The class and spec icon of the player you're inspecting, for looks that show them in the window's portrait.
-- nil when the talents are your own.
local whose = {}
local function Whose()
	local f = Frame()
	if type(f.IsInspecting) ~= "function" or not f:IsInspecting() then return nil end
	local classID, specID = f:GetClassID(), f:GetSpecID()
	if issecretvalue(classID) or issecretvalue(specID) then return nil end
	local info = classID and C_CreatureInfo.GetClassInfo(classID)
	local icon = specID and select(4, GetSpecializationInfoByID(specID)) or nil
	if issecretvalue(icon) then icon = nil end
	whose.class, whose.spec = info and info.classFile or false, icon or false
	return whose
end

local function Hook(m)
	M = m
	Talents.Hook(m)
	local f = Frame()
	local spells = Book()
	bookHeight = spells and spells:GetHeight()
	if type(rawget(f, "UpdatePortrait")) == "function" then
		hooksecurefunc(f, "UpdatePortrait", function()
			if m.on and type(nativeLook) == "table" then ns.LookPortrait(m.kit, f, nativeLook.key, "spells", Whose()) end
		end)
	end
	local function SyncBook()
		if m.on and spells then Size(); LayoutBook(m.kit, spells); Arm(m.on); Clicks.Sync() end
	end
	if type(rawget(f, "UpdateSize")) == "function" then
		hooksecurefunc(f, "UpdateSize", Size)
	end
	if f.MaximizeMinimizeButton then
		for _, method in ipairs({ "Minimize", "Maximize", "SetMinimized" }) do
			if type(rawget(f, method)) == "function" then hooksecurefunc(f, method, SyncBook) end
		end
	end
	for _, method in ipairs({ "InitializeGamepad", "UninitializeGamepad" }) do
		if type(rawget(f, method)) == "function" then hooksecurefunc(f, method, SyncBook) end
	end
	if GameTooltip and type(GameTooltip.SetOwner) == "function" then
		hooksecurefunc(GameTooltip, "SetOwner", function(tip, owner)
			local item = SpellTooltipItem(owner)
			if item then PlaceSpellTooltip(tip, item) end
		end)
	end
	f.TalentsFrame:HookScript("OnShow", function() if m.on then Size() end end)
	if spells then
		spells:HookScript("OnShow", function()
			if not m.on then return end
			Clicks.Sync()
			-- Next frame, when Blizzard's OnShow scripts and the resizing are done. The book is protected in combat.
			C_Timer.After(0, function() ns.AfterCombat("spells:redraw", RedrawPages) end)
		end)
		spells:HookScript("OnHide", function() if m.on then Clicks.Hide() end end)
		for _, method in ipairs({ "UpdateAttic", "ResizeSearchBox", "SetMinimized", "UpdateAllSpellData" }) do
			if type(rawget(spells, method)) == "function" then hooksecurefunc(spells, method, SyncBook) end
		end
		if spells.CategoryTabSystem and type(rawget(spells.CategoryTabSystem, "SetTabVisuallySelected")) == "function" then
			hooksecurefunc(spells.CategoryTabSystem, "SetTabVisuallySelected", function()
				if m.on then LayoutBook(m.kit, spells); Clicks.Sync() end
			end)
		end
		for _, tab in ipairs(spells.CategoryTabSystem and spells.CategoryTabSystem.tabs or {}) do
			if type(rawget(tab, "SetTabSelected")) == "function" then
				hooksecurefunc(tab, "SetTabSelected", function()
					if m.on then LayoutBook(m.kit, spells); Clicks.Sync() end
				end)
			end
		end
		local paged = spells.PagedSpellsFrame
		if paged then
			if paged.RegisterCallback and PagedContentFrameBaseMixin and PagedContentFrameBaseMixin.Event then
				paged:RegisterCallback(PagedContentFrameBaseMixin.Event.OnUpdate, function()
					if m.on then DressPages(m.kit, spells) Size() Arm(true) end
				end, M)
			elseif type(rawget(paged, "DisplayViewsForCurrentPage")) == "function" then
				hooksecurefunc(paged, "DisplayViewsForCurrentPage", function()
					if m.on then DressPages(m.kit, spells) end
				end)
			end
		end
	end
	Clicks.Watch()
end

local function Paint(m, kit)
	local f = Frame()
	local win = ns.Window(kit, f, { game = true, native = not ns.Themed("spells"), picture = "Interface\\Icons\\INV_Misc_Book_09",
		is = "spells", said = Whose() })
	local native = type(win) == "table" and win.native == true
	if not native and f.PortraitContainer and f.PortraitContainer.portrait then kit:Crop(f.PortraitContainer.portrait, unpack(ICON)) end
	PaintBook(kit, native, native and win.gameLook or nil)
	Clicks.Paint(kit, win)
	Talents.Paint(m, kit, native and win.gameLook or nil)
	if ns.TalentBuild then ns.TalentBuild.On(true) end
	ns.AfterCombat("spells:sizers", function() Arm(M.on) end)
	Size()
end

local function Clear(m)
	if m.on then return end
	local f = Frame()
	Clicks.Clear()
	Shop.BringBack(f)
	LetGoInk()
	if Talents.Painted() then Talents.Clear(m) end
	if ns.TalentBuild then ns.TalentBuild.On(false) end
	ns.AfterCombat("spells:sizers", function() Arm(M.on) end)
	GameSize()
end

M = ns.Module({
	id = "spells",
	title = "Spellbook and talents",
	desc = "Your spellbook and talents match your theme, with your build marked and a guide switcher.",
	group = "rebuilt",
	words = "spells abilities talents",
	Ready = function(m)
		local f = PlayerSpellsFrame
		if not (f and f.SpellBookFrame and f.TalentsFrame) then return false end
		-- Our layouts only fit our window size. If the window first loads in combat, it's protected and the sizers can't
		-- be created, so it keeps the game's size and look until combat ends.
		if #sizers == 0 and InCombatLockdown() and f:IsProtected() then
			ns.AfterCombat("spells:ready", function() m:Refresh() end)
			return false
		end
		return true
	end,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
	own = Clicks.own,
})
