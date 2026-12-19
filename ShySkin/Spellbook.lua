-- The spellbook and talent window (PlayerSpellsFrame, in load-on-demand Blizzard_PlayerSpells). Both tabs are
-- styled in place: the talent tab is Talents.lua's (with TalentBuild.lua's build pins and Guide switcher), and the
-- spellbook tab styles Blizzard's default SpellBookFrame (its background art put away, its category tabs, search box,
-- settings dropdown, paging controls, section headers, and spell slots in your theme).
--
-- How sizing stays safe in a fight:
--   * TalentsFrame uses our tighter 3-tree size (Talents.Width() + 6, Talents.Height() + 27). In combat, secure
--     sizers on PlayerSpellsFrame and its pages keep that size when switching to the talents tab.
--   * SpellBookFrame tightens round one or two pages of two columns each.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local Theme = Shy.Theme
local C, SC = UI.colors, Skin.colors
local Shop, Talents = ns.Shop, ns.Talents

local ICON = UI.ICON_TRIM
local BOOK_COL = 196
local BOOK_ROW = 50
local BOOK_HEAD = 34

-- Layout of the page (offsets from SpellBookFrame's top). PlayerSpellsFrame is 6 wider than SpellBookFrame, which
-- stands at BOTTOMLEFT (0, 4): RIM_X centers our toolbar, well and pages inside the outer window, and BAND_TOP starts
-- below the window's title strip and accent line so nothing covers it.
local RIM_X = 3
local WELL_INSET = 12
local WELL_LEFT, WELL_RIGHT = WELL_INSET + RIM_X, -(WELL_INSET - RIM_X)
local BAND_TOP, BAND_TOP_NATIVE = 4, 10
local WELL, WELL_NATIVE = 52, 58
local EXTRA_ROW = 28                 -- second toolbar row when compact view + gamepad prompts leave too little room
local TAB_H, TAB_SQUARE_MID = 32, 20 -- square tab art is 38 tall (1..39 over the tab's foot): its middle is 20 up
local SEARCH_MAX, SEARCH_MIN = 210, 100
local NATIVE_ARROW_LIFT = 4          -- the game's settings button draws its arrow this far over its middle
local FOOT = 42                      -- the strip under the well, where the page keys sit
local KEY_SIZE = 22
-- How much of each parchment atlas is dark binding rather than paper (a share of the atlas): the top, the outer
-- edge (the right page's right, the left page's left) and the bottom. Cropped off so the paper fills the well evenly.
local PAPER_TOP, PAPER_RIGHT, PAPER_BOTTOM = 0.082, 0.04, 0.008
local paperCoords = setmetatable({}, { __mode = "k" })   -- texture -> its atlas's own coords, read once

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

-- Ink on the parchment: dark and plain (no shadow or outline), as words are written on paper.
local INK = {
	name = { 0.17, 0.10, 0.04 },
	sub = { 0.38, 0.27, 0.16 },
	level = { 0.60, 0.13, 0.09 },
	head = { 0.24, 0.13, 0.04 },
}
local plain = setmetatable({}, { __mode = "k" })   -- font strings we hold plain, let go in Clear
local tipHooked = setmetatable({}, { __mode = "k" })
local nativeLook = false   -- the window wears the game's own look: spell and tab icons keep the game's frames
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

local function Frame() return PlayerSpellsFrame end
local function Book() return PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame end

local function BaseWellTop() return nativeLook and WELL_NATIVE or WELL end
local function BandTop() return nativeLook and BAND_TOP_NATIVE or BAND_TOP end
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
local function HeaderMetrics(spells, bw)
	bw = bw or (IsMiniBook(Frame(), spells) and 440 or 860)
	local pad = PadActive()
	local platePad = nativeLook and 0 or 4
	local options = spells and spells.SettingsDropdown
	local optW = nativeLook and IconWide(options, 24) or 22
	local prevW = IconWide(spells and spells.PreviousCategoryIcon, 30)
	local nextW = IconWide(spells and spells.NextCategoryIcon, 30)
	local faceW = IconWide(spells and spells.SettingsTopFaceIcon, 22)
	local searchIconW = IconWide(spells and spells.SearchBoxIcon, 22)
	local tabsW = TabsSpan(spells and spells.CategoryTabSystem)
	local leftEnd = WELL_LEFT + tabsW + (pad and (prevW + nextW + 8) or 0)
	local rightStart = bw + WELL_RIGHT - optW - (pad and (faceW + 6) or 0)
	local avail = rightStart - leftEnd - (pad and (searchIconW + 16 + 2 * platePad) or (10 + 2 * platePad))
	local twoRow = spells ~= nil and avail < SEARCH_MIN
	return {
		bw = bw, pad = pad, platePad = platePad, optW = optW,
		prevW = prevW, nextW = nextW, faceW = faceW, searchIconW = searchIconW,
		avail = avail, twoRow = twoRow,
		wellTop = BaseWellTop() + (twoRow and EXTRA_ROW or 0),
	}
end
local function WellTop(spells, bw)
	return HeaderMetrics(spells, bw).wellTop
end

-- Toolbar above the parchment well: the square category tabs stand flush on the well's top edge, and the shoulder/menu
-- prompts, search box and settings button share their horizontal centreline (in compact gamepad view, search and
-- settings take a row above the tabs so the tabs still rest on the book underneath).
local function LayoutBook(kit, spells)
	if not (kit and spells) or laying then return end
	laying = true
	local bw = (spells.GetWidth and (spells:GetWidth() or 0) > 100) and spells:GetWidth()
		or (IsMiniBook(Frame(), spells) and 440 or 860)
	local hm = HeaderMetrics(spells, bw)
	local wellTop = hm.wellTop
	local cat = spells.CategoryTabSystem
	local firstTab = cat and cat.tabs and cat.tabs[1]
	local squareTabs = firstTab ~= nil and rawget(firstTab, "squareMode") == true
	local tabMid = squareTabs and TAB_SQUARE_MID or (TAB_H / 2)
	-- Square tab frames begin 1 unit above the tab button's bottom: -wellTop - 1 seats their bottom pixel on the well.
	local catBottom = -wellTop - (squareTabs and 1 or 0)
	local tabRowMid = catBottom + tabMid
	local ctrlRowMid = hm.twoRow and -((BandTop() + (wellTop - 38)) / 2) or tabRowMid
	if spells.PreviousCategoryIcon then
		kit:Place(spells.PreviousCategoryIcon, nil, nil, { "LEFT", spells, "TOPLEFT", WELL_LEFT, tabRowMid })
	end
	if cat then
		local catX = WELL_LEFT + (hm.pad and (hm.prevW + 4) or 0)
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
			local leftX = WELL_LEFT + (hm.pad and (hm.searchIconW + 6 + hm.platePad) or hm.platePad)
			if rightTarget then
				kit:Place(box, nil, 22,
					{ "LEFT", spells, "TOPLEFT", leftX, ctrlRowMid },
					{ "RIGHT", rightTarget, "LEFT", -(6 + hm.platePad), boxY })
			else
				kit:Place(box, nil, 22,
					{ "LEFT", spells, "TOPLEFT", leftX, ctrlRowMid },
					{ "RIGHT", spells, "TOPRIGHT", WELL_RIGHT - hm.platePad, ctrlRowMid })
			end
		elseif rightTarget then
			local boxW = math.max(96, math.min(SEARCH_MAX, hm.avail))
			kit:Place(box, boxW, 22, { "RIGHT", rightTarget, "LEFT", -(6 + hm.platePad), boxY })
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
		local viewY = 50 - wellTop - 14
		if rawget(paged, "View1") then
			kit:Place(paged.View1, nil, nil, { "TOPLEFT", paged, "TOPLEFT", 30 + RIM_X, viewY })
		end
		if rawget(paged, "View2") then
			kit:Place(paged.View2, nil, nil, { "TOPLEFT", paged, "TOPLEFT", 30 + RIM_X + BOOK_COL * 2 + 24, viewY })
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
end

-- In gamepad mode, LB/RB selects the first spell on the new tab and opens its tooltip: anchor upper-row spell
-- tooltips below-right of the icon so the tooltip never covers the category tabs above.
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

-- Spellbook elements (headers and spell items inside PagedSpellsFrame).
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
		-- The game's own spell frame round each icon (its border, shadow, glows and FX) in every look, as the talents
		-- keep theirs; only the words are ours, in ink on the page.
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
		-- A section header written on the page: dark ink, plain, over the book's own divider.
		Ink(kit, text, UI.TitleFont(UI.TYPE.section), INK.head)
		kit:Place(text, BOOK_COL * 2 - 8, nil, { "TOPLEFT", frame, "TOPLEFT", 2, -4 })
		local border = rawget(frame, "Border")
		if border then
			kit:Place(border, nil, 11, { "TOPLEFT", text, "BOTTOMLEFT", -10, -2 }, { "RIGHT", frame, "RIGHT", 0, 0 })
		end
	end
end

local function CompactView(view, frames)
	if #frames == 0 then return end
	table.sort(frames, function(a, b)
		local ra, rb = a.gridRow or 0, b.gridRow or 0
		if ra ~= rb then return ra < rb end
		return (a.gridColumn or 0) < (b.gridColumn or 0)
	end)
	-- A page that opens on spells (the right page, a category carried over) leaves its header's room empty, so its
	-- rows stand level with the facing page's.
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
				frame:SetSize(BOOK_COL - 8, 44)
				frame:SetPoint("TOPLEFT", view, "TOPLEFT", col * BOOK_COL, -y)
			else
				frame:SetSize(BOOK_COL * 2 - 8, BOOK_HEAD - 6)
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

local function PaintBook(kit, native)
	nativeLook = native == true
	local spells = Book()
	if not spells then return end
	-- Hide chrome we replace; keep the original spellbook parchment art (BookBGHalved, BookBGLeft, BookBGRight,
	-- BookCornerFlipbook) framed inside the well below our toolbar. PlayerSpellsFrame's own window plate provides the
	-- themed ground behind the toolbar and footer, so nothing covers the title strip's accent line.
	for _, key in ipairs({ "TopBar", "Bookmark", "HelpPlateButton" }) do
		kit:Hide(spells[key])
	end
	local options = spells.SettingsDropdown
	if options and not native then
		HideButtonArt(kit, options)
		kit:HideRegions(options)
		-- Keep the game's own menu (Dropdowns.lua dresses it): its toggles rebuild the book's
		-- pages, which taints every spell slot and flyout if run from our menu.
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

-- Sizing PlayerSpellsFrame and SpellBookFrame for both tabs (in combat, secure sizers keep them at the right size).
local BOOK_H = 506
local function BookSize()
	local f = Frame()
	local spells = Book()
	local bw = IsMiniBook(f, spells) and 440 or 860
	return bw, BOOK_H + WellTop(spells, bw) - WELL
end

local function PageSize(tab)
	if tab == PlayerSpellsUtil.FrameTabs.ClassTalents then
		return Talents.Width() + 6, Talents.Height() + 27
	elseif tab == PlayerSpellsUtil.FrameTabs.SpellBook then
		local w, h = BookSize()
		return w + 6, h + 27
	end
end

local SIZE = [[
	local w, h
	local book = self:GetFrameRef("book")
	if self:GetFrameRef("talents"):IsShown() then
		w, h = self:GetAttribute("talents-w"), self:GetAttribute("talents-h")
	elseif book:IsShown() then
		w, h = self:GetAttribute("book-w"), self:GetAttribute("book-h")
		if w and h then
			local bw, bh = w - 6, h - 27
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
]]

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
	sizers[#sizers + 1] = s
end

local function Arm(on)
	local f = Frame()
	if on and #sizers == 0 then
		Sizer(f, { show = true, enter = true })
		Sizer(f.TalentsFrame, { hide = true })
		Sizer(f.SpellBookFrame, { hide = true })
	end
	local tabs = PlayerSpellsUtil.FrameTabs
	for _, s in ipairs(sizers) do
		for key, tab in pairs({ talents = tabs.ClassTalents, book = tabs.SpellBook }) do
			local w, h
			if on then w, h = PageSize(tab) end
			s:SetAttribute(key .. "-w", w)
			s:SetAttribute(key .. "-h", h)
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
			local bw, bh = w - 6, h - 27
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
end

local function GameSize()
	local f = Frame()
	if not f then return end
	if InCombatLockdown() and f:IsProtected() then
		ns.AfterCombat("spells:size", GameSize)
		return
	end
	if f.UpdateSize then f:UpdateSize() end
end

local function Hook(m)
	M = m
	Talents.Hook(m)
	local f = Frame()
	local spells = Book()
	local function SyncBook()
		if m.on and spells then Size(); LayoutBook(m.kit, spells); Arm(m.on) end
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
		for _, method in ipairs({ "UpdateAttic", "ResizeSearchBox", "SetMinimized", "UpdateAllSpellData" }) do
			if type(rawget(spells, method)) == "function" then hooksecurefunc(spells, method, SyncBook) end
		end
		if spells.CategoryTabSystem and type(rawget(spells.CategoryTabSystem, "SetTabVisuallySelected")) == "function" then
			hooksecurefunc(spells.CategoryTabSystem, "SetTabVisuallySelected", function()
				if m.on then LayoutBook(m.kit, spells) end
			end)
		end
		for _, tab in ipairs(spells.CategoryTabSystem and spells.CategoryTabSystem.tabs or {}) do
			if type(rawget(tab, "SetTabSelected")) == "function" then
				hooksecurefunc(tab, "SetTabSelected", function()
					if m.on then LayoutBook(m.kit, spells) end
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
end

local function Paint(m, kit)
	local f = Frame()
	local win = ns.Window(kit, f, { game = true, native = not ns.Themed("spells"), picture = "Interface\\Icons\\INV_Misc_Book_09" })
	local native = type(win) == "table" and win.native == true
	if f.PortraitContainer and f.PortraitContainer.portrait then kit:Crop(f.PortraitContainer.portrait, unpack(ICON)) end
	-- (The maximize and restore pair: ns.Window keys it beside the × in your theme, and leaves the game's own in its look.)
	PaintBook(kit, native)
	Talents.Paint(m, kit)
	if ns.TalentBuild then ns.TalentBuild.On(true) end
	ns.AfterCombat("spells:sizers", function() Arm(M.on) end)
	Size()
end

local function Clear(m)
	if m.on then return end
	local f = Frame()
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
	desc = "Your spellbook and talent window styled in your theme, with your build marked and a guide switcher.",
	group = "rebuilt",
	words = "spells abilities talents",
	Ready = function()
		local f = PlayerSpellsFrame
		return f ~= nil and f.SpellBookFrame ~= nil and f.TalentsFrame ~= nil
	end,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
})
