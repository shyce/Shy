-- The spellbook and talent window (PlayerSpellsFrame, in load-on-demand Blizzard_PlayerSpells). Both tabs are
-- styled in place: the talent tab is Talents.lua's (with TalentBuild.lua's build pins and Guide switcher), and the
-- spellbook tab styles Blizzard's default SpellBookFrame (its background art put away, its category tabs, search box,
-- settings dropdown, paging controls, section headers, and spell slots in your theme).
--
-- How sizing stays safe in a fight:
--   * TalentsFrame uses our tighter 3-tree size (Talents.Width() + 6, Talents.Height() + 27). In combat, secure
--     sizers on PlayerSpellsFrame and its pages keep that size when switching to the talents tab.
--   * SpellBookFrame keeps Blizzard's own size.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local Theme = Shy.Theme
local C, SC = UI.colors, Skin.colors
local Shop, Talents = ns.Shop, ns.Talents

local ICON = UI.ICON_TRIM
local CONTROL = 20
local BOOK_COL = 196
local BOOK_ROW = 50
local BOOK_HEAD = 34

-- Layout of the page (offsets from SpellBookFrame's top). Our header band (your theme) covers everything above the
-- well; the well (the framed parchment) starts WellTop() below the top, lower in the game's own look (under the
-- window's taller title bar). The category tabs stand on the well's top edge, as a book's tabs do.
local WELL, WELL_NATIVE = 62, 68
local TAB_H, TAB_LIFT = 32, 2       -- the game's icon tab's height; how far its foot stands over the paper's edge
local NATIVE_ARROW_LIFT = 4          -- the game's settings button draws its arrow this far over its middle
local FOOT = 42          -- the strip under the well, where the page keys sit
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
local nativeLook = false   -- the window wears the game's own look: spell and tab icons keep the game's frames
local function WellTop() return nativeLook and WELL_NATIVE or WELL end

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

-- Category tabs: the game's own square tab frames in every look (as the talents keep theirs), standing on the
-- page's top edge as a book's tabs do: their foot TAB_LIFT over the paper.
local function DressTabs(kit, spells)
	local cat = spells.CategoryTabSystem
	if not cat then return end
	kit:Place(cat, nil, nil, { "BOTTOMLEFT", spells, "TOPLEFT", UI.PadOn() and 34 or 16, TAB_LIFT - WellTop() })
	-- The small book: the search box takes what the tabs leave (room for the gamepad's bumper glyph), not its full width.
	local box, options = spells.SearchBox, spells.SettingsDropdown
	if box and options and spells:GetWidth() < 600 then
		if box.Instructions then box.Instructions:SetWordWrap(false) end
		-- The game stands its gamepad prompts beside these (NextCategoryIcon after the tabs, SearchBoxIcon before the box,
		-- SettingsTopFaceIcon before the button): the box leaves room for each that is shown.
		local function Room(icon) return (icon and icon:IsShown()) and ((icon:GetWidth() or 0) > 8 and icon:GetWidth() or 30) + 6 or 0 end
		local left = 8 + Room(spells.NextCategoryIcon) + Room(spells.SearchBoxIcon)
		local right = -4 - Room(spells.SettingsTopFaceIcon)
		kit:Place(box, nil, 22, { "LEFT", cat, "RIGHT", left, 0 }, { "RIGHT", options, "LEFT", right, 0 })
	end
end

-- Spellbook elements (headers and spell items inside PagedSpellsFrame).
local function DressElement(kit, frame)
	if not frame then return end
	if rawget(frame, "Backplate") then kit:Art(frame.Backplate, { 0, 0, 0, 0 }) end
	local button = rawget(frame, "Button")
	if type(button) == "table" then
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
	-- BookCornerFlipbook) framed inside the body below our themed header band.
	for _, key in ipairs({ "TopBar", "Bookmark", "HelpPlateButton" }) do
		kit:Hide(spells[key])
	end
	local header = ns.Own(kit, spells, "header", function(o)
		local f = CreateFrame("Frame", nil, o)
		f:SetFrameLevel(math.max(0, o:GetFrameLevel()))
		f.rule = f:CreateTexture(nil, "ARTWORK")
		f.rule:SetHeight(1)
		f.rule:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
		f.rule:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
		return f
	end)
	header:ClearAllPoints()
	header:SetPoint("TOPLEFT", spells, "TOPLEFT", 4, 0)
	header:SetPoint("TOPRIGHT", spells, "TOPRIGHT", -4, 0)
	header:SetHeight(WellTop())
	-- In the game's own look the window's rock is the band: ours stands down.
	header:SetShown(not native)
	if not native then
		UI.Skin(header, C.panel, nil)
		UI.Paint(header.rule, C.border, UI.RULE and UI.RULE.line or 0.6)
	end

	DressTabs(kit, spells)
	-- The search box and the settings button stand on the tabs' middle.
	local tabMid = -(WellTop() - TAB_LIFT - TAB_H / 2)
	local options = spells.SettingsDropdown
	if options then
		if not native then
			HideButtonArt(kit, options)
			kit:HideRegions(options)
			ns.Dropdown(kit, options, { look = "key", inset = { 0, 0, 0, 0 }, ours = true })
			kit:Place(options, 22, 22, { "RIGHT", spells, "TOPRIGHT", -14, tabMid })
		else
			-- The game's own button at its own size (its art is drawn for that size).
			kit:Place(options, nil, nil, { "RIGHT", spells, "TOPRIGHT", -14, tabMid })
		end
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
		if options then
			-- (The game's button draws its arrow above its middle: the box rises with it, as the game stands it.)
			kit:Place(box, 174, 22, { "RIGHT", options, "LEFT", native and -5 or -4, native and NATIVE_ARROW_LIFT or 0 })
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
	-- Frame the original parchment pages cleanly between the header band and footer strip: the atlases' dark top
	-- rim, the dark binding at the outer right edge and the sliver under the paper are cropped off, so the paper fills
	-- the well evenly on every side.
	local top = -WellTop()
	TrimPaper(kit, rawget(spells, "BookBGHalved"), PAPER_RIGHT, 0)
	TrimPaper(kit, rawget(spells, "BookBGLeft"), 0, PAPER_RIGHT)
	TrimPaper(kit, rawget(spells, "BookBGRight"), PAPER_RIGHT, 0)
	if rawget(spells, "BookBGHalved") then
		kit:Place(spells.BookBGHalved, nil, nil, { "TOPLEFT", spells, "TOPLEFT", 12, top }, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", -12, FOOT })
	end
	if rawget(spells, "BookBGLeft") then
		kit:Place(spells.BookBGLeft, nil, nil, { "TOPLEFT", spells, "TOPLEFT", 12, top }, { "BOTTOMRIGHT", spells, "BOTTOM", 0, FOOT })
	end
	if rawget(spells, "BookBGRight") then
		kit:Place(spells.BookBGRight, nil, nil, { "TOPLEFT", spells, "TOP", 0, top }, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", -12, FOOT })
	end
	if rawget(spells, "BookCornerFlipbook") then
		kit:Place(spells.BookCornerFlipbook, 120, 124, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", -12, FOOT })
	end
	local paged = spells.PagedSpellsFrame
	if paged then
		-- PagedSpellsFrame starts 50 below the top; the first header sits 14 inside the well.
		local viewY = 50 - WellTop() - 14
		if rawget(paged, "View1") then
			kit:Place(paged.View1, nil, nil, { "TOPLEFT", paged, "TOPLEFT", 30, viewY })
		end
		if rawget(paged, "View2") then
			kit:Place(paged.View2, nil, nil, { "TOPLEFT", paged, "TOPLEFT", 30 + BOOK_COL * 2 + 24, viewY })
		end
		local well = ns.Own(kit, paged, "well", function(o)
			local f = CreateFrame("Frame", nil, o)
			f:SetFrameLevel(math.max(0, o:GetFrameLevel() - 1))
			return f
		end)
		well:ClearAllPoints()
		well:SetPoint("TOPLEFT", spells, "TOPLEFT", 12, -WellTop())
		well:SetPoint("BOTTOMRIGHT", spells, "BOTTOMRIGHT", -12, FOOT)
		if native then
			-- The game's own inset round the page (its frame, not ours); its ground put away so the paper shows.
			UI.Skin(well, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
			if not well.inset then
				well.inset = CreateFrame("Frame", nil, well, "InsetFrameTemplate")
				well.inset:SetAllPoints(well)
				local bg = rawget(well.inset, "Bg")
				if type(bg) == "table" and bg.SetAlpha then bg:SetAlpha(0) end
			end
			well.inset:Show()
		else
			if well.inset then well.inset:Hide() end
			UI.Skin(well, { 0, 0, 0, 0 }, C.border)
		end
	end
	local pc = paged and paged.PagingControls
	if pc then
		-- The page keys and their count on one centreline, in the middle of the strip under the well, flush with its
		-- right edge.
		kit:Place(pc, 160, KEY_SIZE, { "BOTTOMRIGHT", spells, "BOTTOMRIGHT", -12, (FOOT - KEY_SIZE) / 2 })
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
			if pc.PrevPageButton then
				-- Raised by the face's ink so the capitals, not the line box, sit on the keys' middle.
				local lift = UI.TitleLift and UI.TitleLift(UI.TYPE.label) or 0
				kit:Place(pc.PageText, nil, KEY_SIZE, { "RIGHT", pc.PrevPageButton, "LEFT", -8, math.floor(lift + 0.5) })
			end
		end
	end
	DressPages(kit, spells)
end

-- Sizing PlayerSpellsFrame and SpellBookFrame for both tabs (in combat, secure sizers keep them at the right size).
local BOOK_H = 506
local function BookSize()
	local f = Frame()
	local spells = Book()
	local paged = spells and spells.PagedSpellsFrame
	local views = paged and paged.viewsPerPage
	local mini
	if type(views) == "number" then mini = views == 1 else mini = f and f.IsMinimized and f:IsMinimized() end
	return mini and 440 or 860, BOOK_H + WellTop() - WELL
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
				if M and M.kit then DressTabs(M.kit, spells) end
			end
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
	if f.UpdateSize then
		hooksecurefunc(f, "UpdateSize", Size)
	end
	if f.MaximizeMinimizeButton then
		for _, method in ipairs({ "Minimize", "Maximize", "SetMinimized" }) do
			if f[method] then hooksecurefunc(f, method, function() if m.on then Size(); Arm(m.on) end end) end
		end
	end
	f.TalentsFrame:HookScript("OnShow", function() if m.on then Size() end end)
	if spells then
		for _, tab in ipairs(spells.CategoryTabSystem and spells.CategoryTabSystem.tabs or {}) do
			hooksecurefunc(tab, "SetTabSelected", function()
				if m.on then DressTabs(m.kit, spells) end
			end)
		end
		local paged = spells.PagedSpellsFrame
		if paged then
			if paged.RegisterCallback and PagedContentFrameBaseMixin and PagedContentFrameBaseMixin.Event then
				paged:RegisterCallback(PagedContentFrameBaseMixin.Event.OnUpdate, function()
					if m.on then DressPages(m.kit, spells) Size() Arm(true) end
				end, M)
			elseif paged.DisplayViewsForCurrentPage then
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
