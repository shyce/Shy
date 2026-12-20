-- The default damage meter (Blizzard_DamageMeter, frame DamageMeter) as a console piece.
-- Windows and bars are created on demand, so painting follows DamageMeter:SetupSessionWindow,
-- window:SetupEntry and breakdown:Refresh.
-- The window never minimizes: its button is faded and mouse-disabled, and a minimized window is
-- restored through DamageMeter:SetSessionWindowMinimized.
-- Blizzard's header is 32 high. The title strip ends FOOT (25) under the window's top, its accent line
-- 25..27, then Blizzard's to 34; the strip runs up from there as tall as every piece's header
-- (UI.HEAD_STRIP), so it starts TOP under the window's top (the -TOP in Shy.wings.meter). The header is the
-- core's (UI.PieceHead), as every piece's: the type's name is its title, and the three dropdowns stand on its
-- middle between its edges (PlaceLabels): the type's name and its caret at the left, the timer, the segment and
-- the cog at the right, the cog where the faded minimize button was. Each dropdown is sized round what it shows,
-- in the make of the family's own (Chooser), and keeps the game's click and menu.
-- Blizzard resets the buttons' art on every hover, so it is faded and the glyphs are ours.
-- The panel's ground is the housing's: Blizzard's own background stays hidden, however often the game sets its alpha.
-- The timer and type name are placed without the kit: in combat the timer's text is secret, and
-- with it the size and position of everything anchored to it, which the kit would try to read.
-- Nothing is anchored to the timer: it stands at the segment's dropdown and grows leftward.
-- A row clips its contents and Blizzard keeps 2 between rows; each bar gets a face that fills its row.
-- Nothing reads a number or a color off the meter: they are secret in combat. One flag is read off a row,
-- whether it is you (never secret): your own bar wears a bright line (Mine).

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local CLASSES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"   -- square class icons on one sheet
local CROP = 0.018      -- trims each icon's own rim
local CLEAR = { 0, 0, 0, 0 }
local GLYPH = Shy.Skin.GLYPH

local STRIP = UI.HEAD_STRIP     -- title strip height
local FOOT = 25                 -- the strip's foot under the window's top: its line then lies over Blizzard's list
local TOP = FOOT - STRIP        -- the piece starts this far under the window's top
local HEAD = TOP + STRIP + UI.LINE   -- where the list's background starts
ns.METER = { foot = FOOT, top = TOP }   -- (for whoever measures the piece: its tests)
local TEXT = UI.TITLE_SIZE
local ICON = 24                 -- a bar's icon box (DamageMeterEntry.xml)
local RIM = 1                   -- a bar's inset in its row (DamageMeterEntry.lua, SetupDefaultStyle)
local TIP = 2                   -- width of the bright edge at the end of a fill

local PIECE = { 0, TOP, 0, 0 }   -- the piece's inset in the window
-- How far the piece reaches past the window: { left, top, right, bottom }. Its top is inside.
local WING = { 0, -TOP, 0, 0 }

local hooked = {}   -- windows and bars already hooked
local FaceColor, PaintFace, PaintShadows
local box           -- the meter as a Shy.HUD box

-- Tells ShyDock how far the piece reaches past the frame Edit Mode places.
local function TellDock(on)
	local reach = on and WING or nil
	if Shy.wings.meter == reach then return end
	Shy.wings.meter = reach
	Shy:Fire("SHY_WINGS")
end

-- Header labels are localized: a font family.
local function LabelFont(size)
	return UI.TitleFont(size or TEXT)
end

-- `color`: the header's words wear the pieces' header ink (UI.colors.text), as the core's title does.
local function PaintLabel(kit, fontString, color)
	kit:FontObject(fontString, LabelFont())
	kit:Text(fontString, color or C.text)
end

-- The class comes from the emblem's atlas, "classicon-<class>", not from the meter's data.
-- The game sets every row's icon again at each refresh of the meter (several a second in a fight): what an
-- atlas becomes is worked out once (false: not a class's) and handed to the kit as the same table each time.
local iconArt = {}   -- atlas -> { coords } for the kit, or false
local function PaintIcon(kit, entry)
	local icon = entry.Icon.Icon
	local atlas = icon:GetAtlas()
	if issecretvalue(atlas) or not atlas then return end
	local art = iconArt[atlas]
	if art == nil then
		local class = atlas:lower():match("^classicon%-(%a+)$")
		local at = class and CLASS_ICON_TCOORDS[class:upper()]
		art = at and { coords = { at[1] + CROP, at[2] - CROP, at[3] + CROP, at[4] - CROP } } or false
		iconArt[atlas] = art
	end
	if art then kit:Art(icon, CLASSES, art) end
end

-- The icon box is 24 high and clipped by a shorter bar, so the border is drawn round the visible part.
local iconPlates = setmetatable({}, { __mode = "k" })   -- entry -> cached kit:Plate options table
local function PaintIconBorder(kit, entry, list)
	local seen = ns.Own(kit, entry.Icon, "seen", function(owner)
		local t = owner:CreateTexture(nil, "BACKGROUND")
		t:SetPoint("CENTER")
		return t
	end)
	seen:SetSize(ICON, math.min(ICON, list:GetBarHeight()))
	local opts = iconPlates[entry]
	if not opts then
		opts = { to = seen, fill = C.panel, over = true }
		iconPlates[entry] = opts
	else
		opts.to = seen
	end
	kit:Plate(entry.Icon, opts)
end

local faces = setmetatable({}, { __mode = "k" })   -- entry -> the face over its fill

-- The fill's color is passed straight to the setter: it may be secret.
function FaceColor(entry)
	local face = faces[entry]
	if face then face:SetVertexColor(entry.StatusBar:GetStatusBarTexture():GetVertexColor()) end
end

-- `set` is the kit's track. Everything is anchored to the fill, which the game sizes; nothing is measured.
function PaintFace(kit, entry, set)
	local bar = entry.StatusBar
	local fill = bar:GetStatusBarTexture()
	set.track:ClearAllPoints()
	set.track:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, RIM)
	set.track:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -RIM)
	local face = ns.Own(kit, bar, "face", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 2)
		Shy.Skin.Hatch(t)
		t:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, RIM)
		t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, -RIM)
		return t
	end)
	faces[entry] = face
	FaceColor(entry)
	local lit = ns.Own(kit, bar, "faceLit", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 3)
		t:SetColorTexture(1, 1, 1, 0.16)
		t:SetHeight(1)
		t:SetPoint("TOPLEFT", face, "TOPLEFT")
		t:SetPoint("TOPRIGHT", face, "TOPRIGHT")
		return t
	end)
	local shade = ns.Own(kit, bar, "faceShade", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 3)
		t:SetColorTexture(0, 0, 0, 0.4)
		t:SetHeight(1)
		t:SetPoint("BOTTOMLEFT", face, "BOTTOMLEFT")
		t:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT")
		return t
	end)
	local tip = ns.Own(kit, bar, "faceTip", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 4)
		t:SetColorTexture(1, 1, 1, 0.3)
		t:SetWidth(TIP)
		t:SetPoint("TOPRIGHT", face, "TOPRIGHT")
		t:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT")
		return t
	end)
	return face, lit, shade, tip
end

-- Blizzard sets the shadow textures' alpha itself, so they are given clear art instead of faded.
function PaintShadows(kit, bar)
	kit:Art(bar.Background, CLEAR)
	kit:Art(bar.BackgroundEdge, CLEAR)
end

-- Your own bar: a bright line round it and a faint light over it, so you find yourself whatever the bars' colors
-- and however short yours is. The game says which row is you (isLocalPlayer, never secret) and marks none.
-- It fills a row again several times a second in a fight: the mark is set only as it changes.
local MINE = { on = true, line = 0.75, wash = 0.07, marks = setmetatable({}, { __mode = "k" }),
	sides = { { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
		{ "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } } }

local function Mine(entry)
	local mark = MINE.marks[entry]
	if not mark then return end
	local mine = entry.isLocalPlayer
	if issecretvalue(mine) then return end
	mine = MINE.on and mine == true
	if mark.on == mine then return end
	mark.on = mine
	mark.frame:SetShown(mine)
end

local function PaintMine(kit, entry)
	local frame = ns.Own(kit, entry.StatusBar, "mine", function(owner)
		local f = CreateFrame("Frame", nil, owner)
		f:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, RIM)
		f:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, -RIM)
		local wash = f:CreateTexture(nil, "BACKGROUND")
		wash:SetAllPoints()
		Shy.Theme.Paint(wash, C.text, MINE.wash)
		for _, side in ipairs(MINE.sides) do
			local line = f:CreateTexture(nil, "ARTWORK")
			line:SetPoint(side[1])
			line:SetPoint(side[2])
			if side[3] then line:SetHeight(1) else line:SetWidth(1) end
			Shy.Theme.Paint(line, C.text, MINE.line)
		end
		return f
	end)
	local mark = MINE.marks[entry]
	if not mark then
		mark = { frame = frame }
		MINE.marks[entry] = mark
	end
	mark.on = nil   -- (the kit has just shown it: said again)
	Mine(entry)
end

-- list: the window the bar is in, for its bar height.
local function PaintEntry(m, kit, entry, list)
	local bar = entry.StatusBar
	if not hooked[entry] then
		hooked[entry] = true
		hooksecurefunc(entry, "UpdateIcon", function(self)
			if not m.on then return end
			PaintIcon(m.kit, self)
			Mine(self)
		end)
		hooksecurefunc(entry, "SetStatusBarColor", function(self)
			if m.on then FaceColor(self) end
		end)
		-- Changing the bar style in Edit Mode resets the shadow art.
		hooksecurefunc(entry, "UpdateStyle", function(self)
			if m.on then PaintShadows(m.kit, self.StatusBar) end
		end)
	end
	PaintIcon(kit, entry)
	PaintIconBorder(kit, entry, list)
	if kit:Has(bar) then return end
	-- (The empty part of each bar a share of the piece's ground: a full meter is no more solid than the rest.)
	PaintFace(kit, entry, kit:Bar(bar, { track = "ground" }))
	PaintShadows(kit, bar)
	PaintMine(kit, entry)
	local _, size = bar.Name:GetFont()
	kit:FontObject(bar.Name, UI.NameFont(math.floor(size + 0.5), "OUTLINE"))   -- player names: a font family
	ns.Number(kit, bar.Value)
end

local iterM, iterKit, iterList
local function PaintEntryIter(entry)
	PaintEntry(iterM, iterKit, entry, iterList)
end
local function PaintEntries(m, kit, list)
	local pm, pk, pl = iterM, iterKit, iterList
	iterM, iterKit, iterList = m, kit, list
	list:ForEachEntryFrame(PaintEntryIter)
	iterM, iterKit, iterList = pm, pk, pl
end
local function RecolorEntryIter(entry)
	PaintIconBorder(iterKit, entry, iterList)
end
local function RecolorEntries(kit, list)
	local pk, pl = iterKit, iterList
	iterKit, iterList = kit, list
	list:ForEachEntryFrame(RecolorEntryIter)
	iterKit, iterList = pk, pl
end

-- The header's three dropdowns, in the family's make (UI.MenuButton's): what each shows, then our caret, a hover
-- box round both, the caret turned over while its menu is open, everything on the core header's middle as every
-- header's words and controls are. Each stays the game's button with the game's menu:
-- a pick sets what the meter reads back in a fight, and only the game's own click may set it (set from our code
-- it would be tainted, and the meter could no longer work with its secret numbers).
--   left:  the type's name and its caret (the type's dropdown, sized round them)
--   right: the timer, then the segment's glyph and caret, then the cog and its caret
local CONTROL = UI.HEAD.piece.line - UI.HEAD.piece.lip   -- a control's height: the strip under its lip
local PAD = UI.MENU_BUTTON.pad   -- a chooser's room at each end (ns.Dropdown, "chooser"): past the header's edges
local SPACE = 2           -- between the two choosers
local TIMER_GAP = 4       -- between the timer and the segment's chooser
local TIMER_ROOM = 40     -- what the type's name leaves the timer: "10:00" and its gap
local CLOSE = { 6, 5, 4, 7 }            -- where the breakdown's close plate stands in its button

-- The segment shown, by its glyph: the fight going on, every fight added up, or one gone by.
local SEGMENT = { fight = GLYPH.sword, overall = GLYPH.sum, past = GLYPH.clock }

local choosers = setmetatable({}, { __mode = "k" })   -- dropdown -> its chooser (ns.Dropdown)
local pieces = setmetatable({}, { __mode = "k" })     -- window -> its housing's plate (PaintWindow)
local heads = setmetatable({}, { __mode = "k" })      -- window -> its header (UI.PieceHead)
local sized = {}                                       -- dropdown -> the game's size

local function Size(button, width, height)
	if not sized[button] then sized[button] = { button:GetSize() } end
	button:SetSize(width, height)
end

local function Unsize()
	for button, size in pairs(sized) do
		button:SetSize(size[1], size[2])
		sized[button] = nil
	end
end

-- The segment's words and glyph. A fight gone by is named as the game's list names it.
local function Segment(window)
	local kind, id = window:GetSessionType(), window:GetSessionID()
	if kind == Enum.DamageMeterSessionType.Overall then return DAMAGE_METER_OVERALL_SESSION, "overall" end
	if kind == Enum.DamageMeterSessionType.Current then return DAMAGE_METER_CURRENT_SESSION, "fight" end
	for _, fight in ipairs(C_DamageMeter.GetAvailableCombatSessions()) do
		local name = fight.name
		if fight.sessionID == id and not issecretvalue(name) and name and name ~= "" then return name, "past" end
	end
	return DAMAGE_METER_COMBAT_NUMBER:format(tonumber(id) or 0), "past"
end

-- The glyphs the rows of the header's menus wear (the game's own menus, dressed: Dropdowns.lua). The settings' and
-- the types' by their words; the segments' by their data, as a fight gone by is named after itself.
local function ByWords(names)
	local out = {}
	for name, glyph in pairs(names) do
		local words = rawget(_G, name)
		if words then out[words] = glyph end
	end
	return out
end

local SETTINGS_ICONS = ByWords({
	DAMAGE_METER_OPEN_SETTINGS = "options", DAMAGE_METER_OPEN_EDIT_MODE = "size",
	DAMAGE_METER_LOCK_WINDOW = "lock", DAMAGE_METER_UNLOCK_WINDOW = "lock",
	DAMAGE_METER_MAKE_UNINTERACTABLE = "hide", DAMAGE_METER_MAKE_INTERACTABLE = "shows",
	DAMAGE_METER_RESET_ALL_SESSIONS = "reset", DAMAGE_METER_HIDE_WINDOW = "abandon", DAMAGE_METER_SHOW_NEW_WINDOW = "window",
})
local TYPE_ICONS = ByWords({ DAMAGE_METER_CATEGORY_DAMAGE = "sword", DAMAGE_METER_CATEGORY_HEALING = "heal",
	DAMAGE_METER_CATEGORY_ACTIONS = "action" })

local function SegmentIcon(_, description)
	local data = description and description:GetData()
	if type(data) ~= "table" then return nil end
	if data.type == Enum.DamageMeterSessionType.Overall then return "sum" end
	if data.type == Enum.DamageMeterSessionType.Current then return "sword" end
	return data.sessionID and "clock" or nil
end

-- One of the header's dropdowns as a chooser (ns.Dropdown), the game's button sized round it.
local function Chooser(kit, button, opts)
	opts.look = "chooser"
	local c = ns.Dropdown(kit, button, opts)
	choosers[button] = c
	Size(button, c.width, CONTROL)
	return c
end

-- The segment's glyph: set each time the window is given a segment.
local function ShowSegment(window)
	local c = choosers[window.SessionDropdown]
	if not c then return end
	local _, mark = Segment(window)
	c:SetGlyph(SEGMENT[mark])
end

-- The type's name as long as it is, up to the room the header leaves it, its caret just after it, and the
-- dropdown sized round the two. Nothing here hangs on the timer, whose size is secret in a fight.
local function FitKind(window)
	local kind = window.DamageMeterTypeDropdown
	local c, gear = choosers[kind], choosers[window.SettingsDropdown]
	local head = heads[window]
	if not (c and gear and head) then return end
	local most = window:GetWidth() - (head:Left() - PAD) - (head:Right() - PAD) - 2 * gear.width - SPACE - TIMER_ROOM
	Size(kind, c:Fit(most), CONTROL)
end

-- Stands the three dropdowns on the core header's middle between its edges (`head`: the type's name is the
-- header's title, stood by it), or all of them back at Blizzard's anchors (DamageMeterSessionWindow.xml). The
-- timer is placed, never measured: it stands at the segment's chooser and grows leftward.
local function PlaceLabels(window, head)
	local timer, session = window.SessionTimer, window.SessionDropdown
	local kind = window.DamageMeterTypeDropdown
	local name = kind.TypeName
	local gear = window.SettingsDropdown
	local header = window.Header
	timer:ClearAllPoints()
	gear:ClearAllPoints()
	session:ClearAllPoints()
	kind:ClearAllPoints()
	if head then
		-- (A chooser's plate stands its room past the header's edges: its words and glyphs on them.)
		head:Stand(gear, "RIGHT", "RIGHT", -PAD)
		session:SetPoint("RIGHT", gear, "LEFT", -SPACE, 0)
		timer:SetPoint("RIGHT", session, "LEFT", -TIMER_GAP, 0)
		head:Stand(kind, "LEFT", "LEFT", -PAD)
	else
		name:ClearAllPoints()
		gear:SetPoint("RIGHT", window.MinimizeButton, "LEFT", -2, -2)
		session:SetPoint("RIGHT", gear, "LEFT", -2, 3)
		timer:SetPoint("TOPLEFT", header, "TOPLEFT", 1, -9)
		kind:SetPoint("TOPLEFT", timer, "TOPRIGHT", 0, 6)
		name:SetWidth(0)
		name:SetPoint("LEFT", kind.Arrow, "RIGHT", 0, 3)
		name:SetPoint("RIGHT", session, "LEFT", -5, 0)
		name:SetWordWrap(true)
	end
end

local function PaintClose(kit, button, inset)
	ns.Close(kit, button, inset, nil, nil, "piece")
end

-- ours: the skin is on. Restores a minimized window and disables the minimize button's mouse; off re-enables it.
local unfoldable = {}   -- windows whose minimize button we mouse-disabled

local function SetFolding(window, ours)
	local button = window.MinimizeButton
	if ours then
		if window:IsMinimized() then DamageMeter:SetSessionWindowMinimized(window, false) end
		unfoldable[window] = true
		button:EnableMouse(false)
	elseif unfoldable[window] then
		unfoldable[window] = nil
		button:EnableMouse(true)
	end
end

-- Blizzard's corner handle, on a window whose corners and sides are our grip: its art goes, and its mouse
-- (an unseen corner would size the window too). Off gives the mouse back as Blizzard had it.
local unbuttoned = {}   -- resize button -> whether its mouse was on

local function SetHandle(kit, button, ours)
	if ours then
		kit:Hide(button:GetNormalTexture())
		kit:Hide(button:GetPushedTexture())
		kit:Hide(button:GetHighlightTexture())
		if unbuttoned[button] == nil then unbuttoned[button] = button:IsMouseEnabled() end
		button:EnableMouse(false)
	elseif unbuttoned[button] ~= nil then
		button:EnableMouse(unbuttoned[button])
		unbuttoned[button] = nil
	end
end

-- The other windows and every breakdown are sized as Blizzard's corner does, from every corner and side
-- they can give: a breakdown hangs from its window by the top and the near side, so only its far side,
-- its foot and the corner between them.
local FAR_RIGHT = { "RIGHT", "BOTTOM", "BOTTOMRIGHT" }
local FAR_LEFT = { "LEFT", "BOTTOM", "BOTTOMLEFT" }

local function GripWindows(m, window, piece, plate)
	if not Shy.HUD.GripFrame then return end
	local index = window:GetSessionWindowIndex()
	if window ~= DamageMeter:GetPrimarySessionWindow() then
		Shy.HUD.GripFrame(window, { id = "shyskin.meter." .. index, title = "Damage meter", size = true, inside = true,
			over = function() return m.kit:Outline(piece) end,
			shown = function() return m.on and window:CanMoveOrResize() and not window:IsNonInteractive() end })
	end
	local breakdown = window.MinimizeContainer.SourceWindow
	Shy.HUD.GripFrame(breakdown, { id = "shyskin.meter.breakdown." .. index, title = "Breakdown", size = true, inside = true,
		points = function() return breakdown:IsRightSide() and FAR_RIGHT or FAR_LEFT end,
		over = function() return m.kit:Outline(plate) end,
		shown = function() return m.on end,
		kept = function(frame) frame:SetUserPlaced(false) end })
end

local windowPlates = setmetatable({}, { __mode = "k" })   -- window -> cached housing plate options
local breakdownPlates = setmetatable({}, { __mode = "k" }) -- breakdown -> cached plate options

local function PaintWindow(m, kit, window)
	kit:Art(window.Header, CLEAR)
	SetFolding(window, true)
	local body = window.MinimizeContainer
	-- Blizzard's own background goes: the ground is the housing's, at the Background strength like every piece on
	-- screen. The game shows it again whenever the meter's background opacity or style is set (HookWindow).
	kit:Hide(body.Background)
	-- One housing, head and body, as every piece: the body covers the whole window at the window's own level
	-- (DamageMeterSessionWindow.xml), so the header's strip, its ground and its line are the body's too. On the window
	-- they would draw under the body's look (a galaxy's sky over the header). The look is fitted to the whole window.
	local pieceOpts = windowPlates[window]
	if not pieceOpts then
		pieceOpts = { panel = true, cap = true, inset = PIECE, brackets = 10, hud = true, title = STRIP,
			looks = { to = window, inset = PIECE, fill = PIECE, head = HEAD - TOP } }
		windowPlates[window] = pieceOpts
	end
	local piece = kit:Plate(body, pieceOpts)
	pieces[window] = piece
	PaintLabel(kit, window.SessionTimer, UI.colors.text)

	local minimize = window.MinimizeButton
	kit:Hide(minimize:GetNormalTexture())
	kit:Hide(minimize:GetPushedTexture())
	kit:Hide(minimize:GetHighlightTexture())
	-- The three dropdowns as choosers (ns.Dropdown): the cog and the segment's glyph each with its caret, the
	-- type's name with its caret after it. The game's letter for the segment gives way to the glyph. Their menus
	-- are the game's (Dropdowns.lua dresses them).
	kit:Hide(window.SettingsDropdown.Icon)
	Chooser(kit, window.SettingsDropdown, { glyph = GLYPH.gear, icons = SETTINGS_ICONS })
	local session = window.SessionDropdown
	kit:Hide(session.SessionName)
	Chooser(kit, session, { icons = SegmentIcon })
	ShowSegment(window)
	local kind = window.DamageMeterTypeDropdown
	-- The header is the core's, as every piece's: the type's name its title (the game's words, in the title's font,
	-- ink and lettering), the dropdowns stood on its middle, in the look the whole window wears.
	if heads[window] then heads[window]:Release() end
	heads[window] = UI.PieceHead(piece, { words = kind.TypeName, kit = kit, fit = false,
		lay = function(h) PlaceLabels(window, h) end })
	Chooser(kit, kind, { words = kind.TypeName, icons = TYPE_ICONS })
	FitKind(window)
	-- The primary window's corners and sides are the meter's grip: a drag there sets its width and
	-- height from that side. Every grip stands on the whole housing, head and body.
	if box and Shy.HUD.Grip and window == DamageMeter:GetPrimarySessionWindow() then
		Shy.HUD.Grip(box, { size = true, over = function() return m.kit:Outline(piece) end })
	end
	-- What stands on the screen for the meter is the piece, TOP under the window's top: its seat and
	-- snapping go by that, as chat's go by its panel.
	if window == DamageMeter:GetPrimarySessionWindow() then Shy.HUD.SetHousing(DamageMeter, m.kit:Outline(piece)) end
	PaintLabel(kit, body.NotActive)
	SetHandle(kit, body.ResizeButton, true)
	PaintEntry(m, kit, body.LocalPlayerEntry, window)
	PaintEntries(m, kit, window)

	-- The breakdown window: no title strip, the accent line inside its top edge.
	local breakdown = body.SourceWindow
	kit:Art(breakdown.Background, C.panel)
	local bOpts = breakdownPlates[breakdown]
	if not bOpts then
		bOpts = { panel = true, cap = true, fill = CLEAR }
		breakdownPlates[breakdown] = bOpts
	end
	local plate = kit:Plate(breakdown, bOpts)
	local line = kit:Line(breakdown, breakdown.Background).line
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", breakdown, "TOPLEFT", 2, -2)
	line:SetPoint("TOPRIGHT", breakdown, "TOPRIGHT", -2, -2)
	SetHandle(kit, breakdown.ResizeButton, true)
	PaintClose(kit, breakdown.CloseButton, CLOSE)
	PaintEntries(m, kit, breakdown)
	GripWindows(m, window, piece, plate)
	if Shy.Chrome and box then
		Shy.Chrome.Bind(box, body)
		Shy.Chrome.Bind(box, breakdown)
	end
end

-- Recolor kit-managed elements on theme swap; housings, headers, keys, and player marks follow SHY_THEME themselves.
local function RecolorWindow(m, kit, window)
	local body = window.MinimizeContainer
	if ns.ChooserColors then
		ns.ChooserColors(kit, window.SettingsDropdown)
		ns.ChooserColors(kit, window.SessionDropdown)
		ns.ChooserColors(kit, window.DamageMeterTypeDropdown)
	end
	PaintLabel(kit, window.SessionTimer, UI.colors.text)
	PaintLabel(kit, body.NotActive)
	PaintIconBorder(kit, body.LocalPlayerEntry, window)
	RecolorEntries(kit, window)
	local breakdown = body.SourceWindow
	kit:Art(breakdown.Background, C.panel)
	RecolorEntries(kit, breakdown)
end

local winM, winKit
local function PaintWindowIter(window) PaintWindow(winM, winKit, window) end
local function RecolorWindowIter(window) RecolorWindow(winM, winKit, window) end

-- The meter is one piece in the screen's order while it is dressed: the frame Edit Mode places, and each window a
-- step over it by its index, as the game stacks them. The game sets a window's level anew each time it sets one up
-- (DamageMeter.lua, SetupSessionWindow), so each is stood again from there. Off, all of it is the game's again.
local Layer = { opts = { theirs = true } }

function Layer.Back(window)
	window:SetFrameLevel(window:GetSessionWindowIndex())
end
Layer.opts.back = Layer.Back

function Layer.Over(frame)
	local seen = frame:IsVisible()
	if issecretvalue(seen) or seen ~= true then return false end
	local over = frame:IsMouseOver()
	return not issecretvalue(over) and over == true
end

function Layer.Under(window)
	if Layer.Over(window) or Layer.Over(window.MinimizeContainer.SourceWindow) then Layer.hit = true end
end

-- A press on any of its windows is a press on the meter.
function Layer.Hit()
	Layer.hit = false
	DamageMeter:ForEachSessionWindow(Layer.Under)
	return Layer.hit
end

function Layer.Keep(window)
	if Layer.unit then Layer.unit:Keep(window, window:GetSessionWindowIndex(), Layer.opts) end
end

function Layer.Set(on)
	local Layers = Shy.Layers
	if not Layers then return end
	if on and not Layer.unit then
		Layer.unit = Layers.Piece(DamageMeter, { id = "shyskin.meter", theirs = true, hit = Layer.Hit })
		DamageMeter:ForEachSessionWindow(Layer.Keep)
	elseif not on and Layer.unit then
		Layer.unit:Free()
		Layer.unit = nil
	end
end

-- The meter's own row in its right-click menu, over the rows every piece has. Clearing the data is a call the game
-- documents for addons. What the meter shows and which fight are not rows: only a click on the header's own
-- buttons may set them (see "The header's three dropdowns" above).
function ns.METER.Rows(root)
	local reset = root:CreateButton("Reset the data", function() C_DamageMeter.ResetAllCombatSessions() end)
	reset:SetIcon(UI.MenuGlyph("reset"))
	reset:SetDanger()
	reset:SetConfirm("Clear every fight?")
end

local function HookWindow(m, window)
	if hooked[window] then return end
	hooked[window] = true
	local body = window.MinimizeContainer
	hooksecurefunc(window, "SetupEntry", function(self, entry)
		if m.on then PaintEntry(m, m.kit, entry, self) end
	end)
	hooksecurefunc(body.SourceWindow, "Refresh", function(self)
		if m.on then PaintEntries(m, m.kit, self) end
	end)
	hooksecurefunc(window, "SetMinimized", function(self)
		if m.on then SetFolding(self, true) end
	end)
	-- The game sets its background's alpha anew with every change of the meter's background opacity or style (an
	-- Edit Mode layout applied, ours too): it stays hidden under our ground.
	hooksecurefunc(window, "UpdateBackground", function(self)
		if m.on then m.kit:Hide(self:GetBackground()) end
	end)
	-- Blizzard gives its corner handle the mouse with the window's: ours stays the only one.
	hooksecurefunc(window, "SetNonInteractive", function(self, nonInteractive)
		local button = self.MinimizeContainer.ResizeButton
		if not m.on or unbuttoned[button] == nil then return end
		unbuttoned[button] = not nonInteractive
		button:EnableMouse(false)
	end)
	-- The header's choosers follow the segment, the type and the window's width. (Each lights itself under the
	-- mouse and while its menu is open; the game's dropdown names the segment under the mouse.)
	hooksecurefunc(window, "SetSession", function(self)
		if m.on then ShowSegment(self) end
	end)
	hooksecurefunc(window, "SetDamageMeterType", function(self)
		if m.on then FitKind(self) end
	end)
	window:HookScript("OnSizeChanged", function(self)
		if m.on then FitKind(self) end
	end)
	-- The type's name is lettered the frame after it is painted, and again with the theme's font or text effect:
	-- over a deeper shadow or in an outline it is longer than it was measured, so it is fitted again each time.
	for _, set in ipairs({ "SetFontObject", "SetShadowOffset" }) do
		hooksecurefunc(window.DamageMeterTypeDropdown.TypeName, set, function()
			if m.on then FitKind(window) end
		end)
	end
	-- The icon borders depend on the bar height.
	hooksecurefunc(window, "SetBarHeight", function(self)
		if not m.on then return end
		PaintEntry(m, m.kit, body.LocalPlayerEntry, self)
		PaintEntries(m, m.kit, self)
	end)
	hooksecurefunc(body.SourceWindow, "SetBarHeight", function(self)
		if m.on then PaintEntries(m, m.kit, self) end
	end)
	-- The primary window fills the frame Edit Mode places, so it is that box's drag handle.
	if box and window == DamageMeter:GetPrimarySessionWindow() then Shy.HUD.Manage(box, window, ns.METER.Rows) end
end

ns.Module({
	id = "meter",
	title = "Damage meter",
	desc = "The game's damage meter gets a dark panel and class-colored bars. Drag its title to move it.",
	group = "screen",
	console = true,   -- a wing of the console, as chat is: dressed while it is in use (ModuleMixin:IsOn)
	words = "dps healing",

	options = {
		{ key = "mine", piece = "shyskin.meter", label = "Mark your bar", default = true,
			desc = "Your own bar wears a bright outline, so you find yourself at a glance." },
	},

	Ready = function()
		local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_DamageMeter")
		return loaded
	end,

	-- Its "when it shows" rule fades the meter while the game keeps it up. The game's own choice in Edit Mode hides
	-- it outright, so ours waits for that one to say Always.
	shows = { id = "shyskin.meter", label = "The damage meter" },
	Showable = function()
		local own = DamageMeter and DamageMeter.visibility
		if own ~= nil and own ~= Enum.DamageMeterVisibility.Always then
			return false, "Edit Mode already hides the meter at times. Set it to always visible there to use this."
		end
		return true
	end,

	Hook = function(m)
		-- (In use while dressed, and while the console places it as chat's pair on the game's own bars.)
		box = Shy.HUD.Adopt(DamageMeter, {
			id = "shyskin.meter", title = "Damage meter", editMode = true,
			shows = { shown = function() return m.on == true end },
			active = function()
				return m.on or Shy.Console.MeterHomed()
			end,
		})
		DamageMeter:ForEachSessionWindow(function(window) HookWindow(m, window) end)
		hooksecurefunc(DamageMeter, "SetupSessionWindow", function(self, index)
			local window = self:GetSessionWindow(index)
			HookWindow(m, window)
			-- (The game has just set its level.)
			Layer.Keep(window)
			if m.on then PaintWindow(m, m.kit, window) end
		end)
	end,

	Paint = function(m, kit)
		MINE.on = m.opt.mine ~= false
		winM, winKit = m, kit
		DamageMeter:ForEachSessionWindow(PaintWindowIter)
		Layer.Set(true)
		Shy.HUD.Apply(box)
		TellDock(true)
		if Shy.Visible then Shy.Visible.Refresh() end   -- (its rule is in use while it is dressed)
	end,

	-- Theme swap: recolor windows in place without allocating closures or rebuilding keys/plates.
	Recolor = function(m, kit)
		winM, winKit = m, kit
		DamageMeter:ForEachSessionWindow(RecolorWindowIter)
	end,

	Clear = function(m)
		Shy.HUD.Apply(box)
		Shy.HUD.SetHousing(DamageMeter, nil)
		-- The kit doesn't track the label anchors, the dropdowns' sizes, the minimize button or the corner
		-- handles' mouse.
		DamageMeter:ForEachSessionWindow(function(window)
			if heads[window] then
				heads[window]:Release()
				heads[window] = nil
			end
			PlaceLabels(window, nil)
			SetFolding(window, m.on)
			SetHandle(m.kit, window.MinimizeContainer.ResizeButton, false)
			SetHandle(m.kit, window.MinimizeContainer.SourceWindow.ResizeButton, false)
		end)
		Unsize()
		-- Clear also runs before a repaint; only switching off changes the wing.
		if not m.on then
			Layer.Set(false)
			TellDock(false)
			-- (The game's background at the opacity it holds now, not the one the kit found it at.)
			DamageMeter:ForEachSessionWindow(function(window)
				window:GetBackground():SetAlpha(window:GetBackgroundAlpha())
			end)
		end
		if Shy.Visible then Shy.Visible.Refresh() end
	end,
})
