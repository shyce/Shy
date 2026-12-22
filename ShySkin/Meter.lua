-- The default damage meter (Blizzard_DamageMeter, frame DamageMeter) as a console piece.
-- Windows and bars are created on demand, so painting follows DamageMeter:SetupSessionWindow,
-- window:SetupEntry and breakdown:Refresh.
-- A window folds as the game folds it (DamageMeterSessionWindow.lua, SetMinimized): its body goes, its header stays,
-- and the game keeps that for each window. Only the game's own button may set it: set from our code, the game would
-- read it back tainted. So that button, its art put away, lies over the whole header under a button of ours (Hit)
-- that passes its clicks down to it. Ours is the core header's button, as every piece's: a click folds, a drag moves
-- the meter, the right button opens its menu.
-- Blizzard's header is 32 high. The title strip ends FOOT (25) under the window's top, its accent line
-- 25..27, then Blizzard's to 34; the strip runs up from there as tall as every piece's header
-- (UI.HEAD_STRIP), so it starts TOP under the window's top (the -TOP in Shy.wings.meter). The header is the
-- core's (UI.PieceHead), as every piece's: the type's name is its title, and the three dropdowns stand on its
-- middle between its edges (PlaceLabels): the type's name and its caret at the left, the timer, the segment, the
-- cog and the fold's mark at the right. Each dropdown is sized round what it shows,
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

local WHOLE = { 0, 0, 0, 0 }     -- the piece's inset in its seat (Seats): none
-- The game's fold button: its size and its place off the header's top right (its XML). `mark`: its room round our caret.
local MINIMIZE = { 18, 19, -3, -5, mark = 4 }
-- How far the piece reaches past the window: { left, top, right, bottom }. Its top is inside.
-- (FLUSH: its top is the window's, where a look dresses the header.)
local WING = { 0, -TOP, 0, 0, FLUSH = { 0, 0, 0, 0 } }

local hooked = {}   -- windows and bars already hooked
local FaceColor, PaintFace, PaintShadows
local box           -- the meter as a Shy.HUD box

-- A look dresses a meter's header (UI.PieceDress "meter"): the game's header is as tall as that dress's, so the
-- piece starts at the window's own top and the header lies on the game's whole.
local function HeadDressed()
	local dress = UI.Dressed("meter")
	return dress ~= nil and dress.head ~= nil
end

-- How tall the header stands: as its dress says, else every piece's strip and its line.
local function HeadTall()
	local dress = UI.Dressed("meter")
	return dress and dress.head and dress.head.tall or STRIP + UI.LINE
end

-- Tells ShyDock how far the piece reaches past the frame Edit Mode places.
local function TellDock(on)
	local reach = on and (HeadDressed() and WING.FLUSH or WING) or nil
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
ns.METER.heads = heads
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

-- Where the cog's chooser ends, in from the header's right edge: its plate past the edge, or short of the fold's mark
-- (the cog's caret as far from the mark as the segment's caret is from the cog).
local function GearIn(head)
	local reach = head.MarkIn and head:MarkIn()
	if not reach then return -PAD end
	return reach + SPACE + PAD
end

-- The type's name as long as it is, up to the room the header leaves it, its caret just after it, and the
-- dropdown sized round the two. Nothing here hangs on the timer, whose size is secret in a fight.
local function FitKind(window)
	local kind = window.DamageMeterTypeDropdown
	local c, gear = choosers[kind], choosers[window.SettingsDropdown]
	local head = heads[window]
	if not (c and gear and head) then return end
	local most = window:GetWidth() - (head:Left() - PAD) - (head:Right() + GearIn(head)) - 2 * gear.width - SPACE - TIMER_ROOM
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
	local minimize = window.MinimizeButton
	timer:ClearAllPoints()
	gear:ClearAllPoints()
	session:ClearAllPoints()
	kind:ClearAllPoints()
	minimize:ClearAllPoints()
	if head then
		-- (A chooser's plate stands its room past the header's edges: its words and glyphs on them. The fold's mark
		-- is last at the right: the cog and the segment stand left of it.)
		head:Stand(gear, "RIGHT", "RIGHT", GearIn(head))
		session:SetPoint("RIGHT", gear, "LEFT", -SPACE, 0)
		timer:SetPoint("RIGHT", session, "LEFT", -TIMER_GAP, 0)
		head:Stand(kind, "LEFT", "LEFT", -PAD)
		-- (The game's fold button under ours, over the whole header. A window that lets clicks through keeps it on the
		-- fold's mark alone. With no button of ours it stands where the game has it.)
		local mark, key = head:Mark()
		local whole = head.button ~= nil and not window:IsNonInteractive()
		-- (Over the whole header it is the header, not a tool on it: the handles on the piece's top keep the mouse.)
		if Shy.HUD.GripPast then Shy.HUD.GripPast(minimize, whole) end
		if whole then
			minimize:SetAllPoints(head.button)
		elseif mark then
			local room = key and 0 or MINIMIZE.mark
			minimize:SetPoint("TOPLEFT", mark, "TOPLEFT", -room, room)
			minimize:SetPoint("BOTTOMRIGHT", mark, "BOTTOMRIGHT", room, -room)
		else
			minimize:SetPoint("TOPRIGHT", header, "TOPRIGHT", MINIMIZE[3], MINIMIZE[4])
			minimize:SetSize(MINIMIZE[1], MINIMIZE[2])
		end
	else
		name:ClearAllPoints()
		if Shy.HUD.GripPast then Shy.HUD.GripPast(minimize, false) end
		minimize:SetPoint("TOPRIGHT", header, "TOPRIGHT", MINIMIZE[3], MINIMIZE[4])
		minimize:SetSize(MINIMIZE[1], MINIMIZE[2])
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

-- Whether the game has a window folded: its own flag, read and never set from here.
local function Folded(window)
	if not window then return false end
	local folded = window:IsMinimized()
	return not issecretvalue(folded) and folded == true
end

local Lay   -- (a window laid for how it stands now: below)

-- The first window as tall as its bars (the core's UI.RowFit): where it stands docked over or under a piece, or where
-- you pick it. The game's list clips at the game's window, so the window stands at the most bars it may show, sized
-- only out of a fight (HUD.Tall): more bars scroll in it. The piece is its seat, as tall as the bars there are: in a
-- fight the seat alone follows them. An empty meter keeps one bar's room.
-- The list's own room is 2 over the first bar and 6 under the last (DamageMeterSessionWindow.lua, InitializeScrollBox)
-- under a header of 32: the piece ends 2 under the last bar, as over the first.
local Fit = { HEAD = 32, OVER = 2, UNDER = 6, MOST = 10, CAP = 20, WORDS = 20 }
Fit.TRIM = Fit.UNDER - Fit.OVER

function Fit.Window() return DamageMeter:GetPrimarySessionWindow() end

-- The window's height with no bars, a bar's and the gap between two, as the game has them now.
function Fit.Size()
	local window = Fit.Window()
	local bar, gap = window:GetBarHeight(), window:GetBarSpacing()
	if type(bar) ~= "number" or issecretvalue(bar) then bar = DAMAGE_METER_DEFAULT_BAR_HEIGHT end
	if type(gap) ~= "number" or issecretvalue(gap) then gap = DAMAGE_METER_DEFAULT_BAR_SPACING end
	return Fit.HEAD + Fit.OVER + Fit.UNDER, bar, gap
end

-- The bars its list holds: the size of the list's data, a count the game makes itself.
function Fit.Rows()
	local rows = Fit.Window():GetScrollBox():GetDataProviderSize()
	if type(rows) ~= "number" or issecretvalue(rows) then return nil end
	return rows
end

-- A window's height now, or nil while it can't be read.
function Fit.Tall(window)
	local tall = window:GetHeight()
	if type(tall) ~= "number" or issecretvalue(tall) then return nil end
	return tall
end

-- How tall the first window's piece stands for its bars, from the piece's top, or nil: not fitting, or the window
-- doesn't stand at the height asked of it yet (asked in a fight, it waits).
function Fit.Seat(window, top)
	local fit = Fit.fit
	if not (fit and fit.on and fit.shown) or window ~= Fit.Window() then return nil end
	local tall = Fit.Tall(window)
	if not tall or math.abs(tall - fit:Height(fit.tall)) > 1 then return nil end
	return fit:Height(fit.shown) - top - Fit.TRIM
end

-- A window's piece stands on a frame of ours in it, its seat: from the piece's top to the window's foot open, the
-- header alone folded. The housing is laid on the seat, so it follows. The seat is ours: it may be stood in a fight.
local Seats = { of = setmetatable({}, { __mode = "k" }) }   -- window -> its seat

function Seats.Make(window)
	local seat = Seats.of[window]
	if not seat then
		seat = CreateFrame("Frame", nil, window)
		Seats.of[window] = seat
	end
	return seat
end

-- How tall a window's piece stands, or nil: the whole window from the piece's top.
function Seats.Tall(window, top)
	local seat = Seats.of[window]
	-- (In your hand: the whole bars the height you drag it to holds. Its width alone dragged, the bars it had.)
	if seat and seat.hand then
		local rows = Fit.Held(window, seat)
		return rows and Fit.fit:Height(rows) - top - Fit.TRIM or seat.tall
	end
	if not Folded(window) then return Fit.Seat(window, top) end
	local dress = UI.Dressed("meter")
	return dress and dress.head and dress.head.tall or UI.FOLDED
end

-- Stood for the look, the fold and the bars as they are now. True when it moved.
function Seats.Stand(window)
	local seat = Seats.of[window]
	if not seat then return false end
	local top = HeadDressed() and 0 or TOP
	local tall = Seats.Tall(window, top)
	if seat.top == top and seat.tall == tall then return false end
	seat.top, seat.tall = top, tall
	seat:ClearAllPoints()
	seat:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -top)
	if tall then
		seat:SetPoint("TOPRIGHT", window, "TOPRIGHT", 0, -top)
		seat:SetHeight(tall)
	else
		seat:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, 0)
	end
	return true
end

-- How much of the window is left under its piece.
function Seats.Below(window)
	local seat = Seats.of[window]
	if not seat then return 0 end
	if not seat.tall then return 0 end
	local tall = Fit.Tall(window)
	if not tall then return 0 end
	return math.max(0, tall - seat.top - seat.tall)
end

-- Said to the rest: the window takes no mouse under its piece, and the HUD goes by an outline hung from the first
-- window by two corners. Only the outline's offsets change, and it is told again each time.
function Seats.Tell(window)
	local seat = Seats.of[window]
	if not seat then return end
	local below = Seats.Below(window)
	if seat.below ~= below then
		seat.below = below
		window:SetHitRectInsets(0, 0, 0, below)
	end
	if window ~= DamageMeter:GetPrimarySessionWindow() then return end
	if seat.housed and seat.laidTop == seat.top and seat.laidBelow == below then return end
	seat.housed, seat.laidTop, seat.laidBelow = true, seat.top, below
	local outline = seat.outline
	if not outline then
		outline = seat:CreateTexture(nil, "BACKGROUND")
		seat.outline = outline
	end
	outline:ClearAllPoints()
	outline:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -seat.top)
	outline:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, below)
	Shy.HUD.SetHousing(DamageMeter, outline)
end

-- The window's own again: its whole rect takes the mouse, and the HUD is told its housing anew next time.
function Seats.Free(window)
	local seat = Seats.of[window]
	if not seat then return end
	seat.housed = nil
	if seat.below and seat.below ~= 0 then window:SetHitRectInsets(0, 0, 0, 0) end
	seat.below = nil
end

-- The header's button, ours: over the whole header, over the game's fold button and under the three dropdowns. It is
-- the core header's button (the hover, the fold's mark, the drag, the menu). The fold itself is the game's button's.
local Hit = { of = {}, live = {}, waiting = {}, owed = {},   -- (of: window -> its button; a window is never let go)
	OVER = { "SettingsDropdown", "SessionDropdown", "DamageMeterTypeDropdown" } }

-- How a click on ours reaches the game's button: ours passes its clicks down to what lies under it. The game takes
-- that from an addon only out of a fight. False until it could be set.
function Hit.Pass(hit)
	if hit.passes then return true end
	if InCombatLockdown() then return false end
	hit:SetPropagateMouseClicks(true)
	hit.passes = true
	return true
end

-- A drag never ends as a fold: the game's button is off from the drag's start until a frame after the mouse comes
-- up, however the drag ended (let go, or put back with Escape while the mouse is still down).
function Hit.Arm(window)
	C_Timer.After(0, function()
		window.MinimizeButton:Enable()
		if window == Fit.Window() then Fit.Drop() end
	end)
end
function Hit.Disarm(window)
	if Hit.waiting[window] then return end
	Hit.waiting[window] = true
	window.MinimizeButton:Disable()
	Hit.events:RegisterEvent("GLOBAL_MOUSE_UP")
end

Hit.events = CreateFrame("Frame")
Hit.events:SetScript("OnEvent", function(self, event)
	self:UnregisterEvent(event)
	if event == "GLOBAL_MOUSE_UP" then
		for window in pairs(Hit.waiting) do
			Hit.waiting[window] = nil
			Hit.Arm(window)
		end
		return
	end
	-- (The fight is over: the headers that could not pass their clicks get their fold.)
	for window in pairs(Hit.owed) do
		Hit.owed[window] = nil
		local hit, head = Hit.of[window], heads[window]
		if hit and head and Hit.Pass(hit) then
			head:SetFoldable(true)
			Hit.Mouse(window)
			head:Place()
		end
	end
end)

-- The levels in a window: the game's fold button, ours over it, the dropdowns over ours.
function Hit.Levels(window)
	local hit = Hit.of[window]
	if not (hit and Hit.live[window]) then return end
	local level = window.MinimizeButton:GetFrameLevel() + 1
	hit:SetFrameLevel(level)
	for _, key in ipairs(Hit.OVER) do
		local over = window[key]
		if over:GetFrameLevel() <= level then over:SetFrameLevel(level + 1) end
	end
end

-- The header's mouse is ours, unless the window lets clicks through (the game's own setting): then the game's fold
-- button alone takes it, on the fold's mark (PlaceLabels).
function Hit.Mouse(window)
	local hit = Hit.of[window]
	if hit and Hit.live[window] then hit:EnableMouse(not window:IsNonInteractive()) end
end

-- The header the game's again: its fold button on, the dropdowns at its level, ours away.
function Hit.Free(window)
	Hit.live[window], Hit.owed[window], Hit.waiting[window] = nil, nil, nil
	local hit = Hit.of[window]
	if not hit then return end
	hit:Hide()
	local button = window.MinimizeButton
	button:Enable()
	local level = button:GetFrameLevel()
	for _, key in ipairs(Hit.OVER) do
		if window[key]:GetFrameLevel() > level then window[key]:SetFrameLevel(level) end
	end
end

function Hit.Make(window)
	local hit = Hit.of[window]
	if hit then return hit end
	hit = CreateFrame("Button", nil, window)
	Hit.of[window] = hit
	-- (It is the header, not a tool on it: the handles on the piece's top keep the mouse over it.)
	if Shy.HUD.GripPast then Shy.HUD.GripPast(hit, true) end
	local seat = Seats.of[window]
	hit:SetPoint("TOPLEFT", seat, "TOPLEFT")
	hit:SetPoint("TOPRIGHT", seat, "TOPRIGHT")
	hit:SetHeight(HeadTall())
	if window == DamageMeter:GetPrimarySessionWindow() then
		-- (The first window is the meter's box: the header drags it and opens its menu, as every piece's.)
		if box then Shy.HUD.Manage(box, hit, ns.METER.Rows) end
	else
		-- (Another window is moved as the game moves it: by its own drag, which the header's buttons now cover.)
		hit:RegisterForDrag("LeftButton")
		hit:SetScript("OnDragStart", function()
			if not window:CanMoveOrResize() then return end
			Hit.Disarm(window)
			window:StartMoving()
		end)
		hit:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
	end
	return hit
end

-- The header's fold, on while its clicks reach the game's button.
function Hit.Fold(window, head)
	if not Hit.Pass(Hit.of[window]) then
		head:SetFoldable(false, true)
		head:Place()
		Hit.owed[window] = true
		Hit.events:RegisterEvent("PLAYER_REGEN_ENABLED")
	end
	Hit.Mouse(window)
end

-- A piece of the screen taken in hand with the mouse: the meter may be it, or ride with it.
Shy:On("SHY_HUD_MOVING", function(piece)
	if not IsMouseButtonDown("LeftButton") then return end
	for window in pairs(Hit.live) do Hit.Disarm(window) end
	-- (The meter itself, moved or sized: fitted, it keeps its shape until let go. Hit.Arm lets it go.)
	if piece == box and box then Fit.Take() end
end)

-- The game's words for a meter with nothing to show stand in the middle of its body (DamageMeterSessionWindow.xml):
-- on the seat's body while the piece is shorter than its window, else where the game has them.
function Fit.Words(window, ours)
	local seat = Seats.of[window]
	ours = (ours and seat ~= nil and seat.tall ~= nil) or false
	if (seat and seat.words or false) == ours then return end
	if seat then seat.words = ours end
	local body = window.MinimizeContainer
	local words = body.NotActive
	words:ClearAllPoints()
	if ours then
		words:SetPoint("TOPLEFT", seat, "TOPLEFT", Fit.WORDS, -HeadTall())
		words:SetPoint("BOTTOMRIGHT", seat, "BOTTOMRIGHT", -Fit.WORDS, 0)
	else
		words:SetPoint("TOPLEFT", window.Header, "BOTTOMLEFT", Fit.WORDS, 0)
		words:SetPoint("BOTTOMRIGHT", body.Background, "BOTTOMRIGHT", -Fit.WORDS, 0)
	end
end

-- A window laid for how it stands now, folded or open, fitted or whole: its header's mark and line, its seat, what the
-- HUD goes by.
function Lay(window)
	local piece, head = pieces[window], heads[window]
	if not (piece and head) then return end
	local folded = Folded(window)
	head:Set(not folded)
	UI.FoldLine(piece, not folded)
	if Seats.Stand(window) and piece.look then UI.LookFit(piece.look, true) end
	Seats.Tell(window)
	Fit.Words(window, not folded)
	if box and window == DamageMeter:GetPrimarySessionWindow() then
		Shy.HUD.Folded(box, folded)
		if Shy.wings.meter then TellDock(true) end
		-- (Opened in a fight it was folded at the start of: what the game holds under its header goes out of sight.)
		if UI.CoverRiders then UI.CoverRiders(box, not folded and Fit.shut == true) end
	end
end

-- The fit's own laying: the window at the most it may show, then the piece at its bars.
function Fit.Lay(fit)
	if box and Shy.HUD.Tall then Shy.HUD.Tall(box, fit.on and fit:Height(fit.tall) or nil) end
	local window = Fit.Window()
	if window then Lay(window) end
end

function Fit.Make(m)
	if Fit.fit or not (box and UI.RowFit) then return end
	Fit.m = m
	Fit.fit = UI.RowFit({ box = box, still = true, rows = Fit.Rows, size = Fit.Size, lay = Fit.Lay,
		-- (Yours where you picked; unpicked, the core fits it where it stands in a column.)
		pick = function()
			if not (m.on and Fit.Window()) then return false end
			local fit = m.opt.fit
			if fit == "always" then return true end
			if fit == "never" then return false end
			return nil
		end,
		most = function() return math.min(Fit.CAP, m.opt.most or Fit.MOST) end,
		face = function() return Shy.HUD.HousingOf(DamageMeter) or DamageMeter end })
end

-- Looked at again: `again`, laid whatever it finds (a bar's height changed, the meter painted anew).
function Fit.Look(again)
	if Fit.fit then Fit.fit:Look(again) end
end

-- Whether it fits now, and the most bars it shows: what its settings read.
function Fit.On() return Fit.fit ~= nil and Fit.fit.on == true end
function Fit.Most() return Fit.m and Fit.m.opt.most or Fit.MOST end

-- The whole bars a window of that height holds in your hand: the nearest, so a hair up or down changes nothing.
-- (seat.hand: how far the window's foot stood under the piece's as you took it.)
function Fit.Near(height, seat)
	local none, bar, gap = Fit.Size()
	local rows = math.floor((height - seat.hand + Fit.TRIM - none + gap) / (bar + gap) + 0.5)
	return math.max(1, math.min(Fit.CAP, rows))
end
function Fit.Held(window, seat)
	local tall = Fit.Tall(window)
	return tall and Fit.Near(tall, seat) or nil
end

-- In your hand the piece keeps its bars while you size its width, and goes in whole bars as you size its height.
-- (Folded, it is its header: nothing to hold.)
function Fit.Take()
	local window = Fit.Window()
	local seat = Seats.of[window]
	if not (Fit.On() and seat) or seat.hand or Folded(window) then return end
	seat.hand = Seats.Below(window)
	seat.took = Fit.Held(window, seat)
	Fit.fit:Hold(true)
	Seats.Stand(window)
end
function Fit.Drop()
	local window = Fit.Window()
	local seat = Seats.of[window]
	if not (seat and seat.hand) then return end
	seat.hand, seat.took = nil, nil
	Fit.fit:Hold(false)
	Lay(window)
end

-- You sized its height while it fits: the bars that height holds are the most it shows from now. Its width alone
-- sized, or its height by less than half a bar: the most stays.
Shy:On("SHY_HUD_TALL", function(piece, height)
	local fit, m = Fit.fit, Fit.m
	if piece ~= box or not (fit and m and Fit.On()) then return end
	local seat = Seats.of[Fit.Window()]
	if not (seat and seat.hand) then return end
	local rows, took = Fit.Near(height, seat), seat.took
	Fit.Drop()
	if rows ~= took and rows ~= Fit.Most() then m:SetOption("most", rows) end
end)

-- A fight: whether the meter was folded as it began (Lay).
Fit.events = CreateFrame("Frame")
Fit.events:RegisterEvent("PLAYER_REGEN_DISABLED")
Fit.events:RegisterEvent("PLAYER_REGEN_ENABLED")
Fit.events:SetScript("OnEvent", function(_, event)
	Fit.shut = nil
	if event == "PLAYER_REGEN_DISABLED" and Fit.m and Fit.m.on then Fit.shut = Folded(Fit.Window()) end
end)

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
		-- (Out of use, it still stands under our corner: no handle gives way to it.)
		if Shy.HUD.GripPast then Shy.HUD.GripPast(button, true) end
	elseif unbuttoned[button] ~= nil then
		button:EnableMouse(unbuttoned[button])
		unbuttoned[button] = nil
		if Shy.HUD.GripPast then Shy.HUD.GripPast(button, false) end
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
			shown = function()
				return m.on and window:CanMoveOrResize() and not window:IsNonInteractive() and not Folded(window)
			end })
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
	local body = window.MinimizeContainer
	-- Blizzard's own background goes: the ground is the housing's, at the Background strength like every piece on
	-- screen. The game shows it again whenever the meter's background opacity or style is set (HookWindow).
	kit:Hide(body.Background)
	-- One housing, head and body, as every piece, on the window itself: the game puts the body away to fold a window,
	-- and the header keeps its ground. Housing and look are laid on the window's seat (Seats), which folds with it.
	local seat = Seats.Make(window)
	Seats.Stand(window)
	local pieceOpts = windowPlates[window]
	if not pieceOpts then
		pieceOpts = { panel = true, cap = true, to = seat, inset = WHOLE, brackets = 10, hud = true, title = STRIP, is = "meter",
			looks = { to = seat, inset = WHOLE, fill = WHOLE, head = HEAD - TOP } }
		windowPlates[window] = pieceOpts
	end
	local piece = kit:Plate(window, pieceOpts)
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
	-- Its button is ours over the whole header (Hit): the fold's mark is last at its right, after the cog.
	local hit = Hit.Make(window)
	Hit.live[window] = true
	hit:Show()
	Hit.Levels(window)
	if heads[window] then heads[window]:Release() end
	heads[window] = UI.PieceHead(piece, { words = kind.TypeName, kit = kit, fit = false, button = hit, fold = "right",
		lay = function(h)
			-- (A look that dresses the header stands it at the window's own top, as tall as the dress says.)
			local moved = Seats.Stand(window)
			hit:SetHeight(HeadTall())
			if moved then
				if piece.look then UI.LookFit(piece.look, true) end
				Seats.Tell(window)
				if Shy.wings.meter and window == DamageMeter:GetPrimarySessionWindow() then TellDock(true) end
			end
			PlaceLabels(window, h)
		end })
	Hit.Fold(window, heads[window])
	UI.ColumnDress(piece, window == DamageMeter:GetPrimarySessionWindow() and box or nil)
	Chooser(kit, kind, { words = kind.TypeName, icons = TYPE_ICONS })
	FitKind(window)
	-- The primary window's corners and sides are the meter's grip: a drag there sets its width and
	-- height from that side. Every grip stands on the whole housing, head and body.
	if box and Shy.HUD.Grip and window == DamageMeter:GetPrimarySessionWindow() then
		Shy.HUD.Grip(box, { size = true, over = function() return m.kit:Outline(piece) end })
	end
	-- What stands on the screen for the meter is the piece, folded or open: its place in a column and its snapping
	-- go by that (Seats.Tell), as chat's go by its panel.
	Lay(window)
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
		Shy.Chrome.Bind(box, window)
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
	-- The game folded or opened it (its own button's click, its Edit Mode): the piece follows.
	hooksecurefunc(window, "SetMinimized", function(self)
		if m.on then Lay(self) end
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
		-- (The header's mouse follows too, and the game's fold button with it.)
		Hit.Mouse(self)
		if heads[self] then PlaceLabels(self, heads[self]) end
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
		if not m.on then return end
		FitKind(self)
		-- (Fitted, the seat stands at its bars once the window stands at the height asked of it.)
		local piece = pieces[self]
		if Seats.Stand(self) and piece and piece.look then UI.LookFit(piece.look, true) end
		Seats.Tell(self)
		Fit.Words(self, not Folded(self))
		-- (Docked, the meter was seated by its housing at the size it had: seated again a frame on, at this one.
		-- Not while it is in your hand: the handle alone sizes it then, and letting go seats it.)
		local seat = Seats.of[self]
		local held = (seat and seat.hand ~= nil) or (Shy.HUD.Sizing ~= nil and Shy.HUD.Sizing() == true)
		if box and self == Fit.Window() and not held and Shy.HUD.Docked(box) and not Fit.seating then
			Fit.seating = true
			C_Timer.After(0, function()
				Fit.seating = nil
				if m.on and Shy.HUD.Docked(box) then Shy.HUD.Apply(box) end
			end)
		end
	end)
	-- The bars there are, counted after each time the game fills its list: looked at only as the count changes.
	hooksecurefunc(window, "Refresh", function(self)
		if not m.on or not Fit.fit or self ~= Fit.Window() then return end
		local rows = Fit.Rows()
		if rows == nil or rows == Fit.seen then return end
		Fit.seen = rows
		Fit.Look()
	end)
	hooksecurefunc(window, "SetBarSpacing", function(self)
		if m.on and self == Fit.Window() then Fit.Look(true) end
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
		if self == Fit.Window() then Fit.Look(true) end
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
		{ key = "fit", piece = "shyskin.meter", label = "Fit to its bars", default = "column",
			items = { { value = "column", text = "In a column" }, { value = "always", text = "Always" },
				{ value = "never", text = "Never" } },
			desc = "The meter is as tall as the bars it has. In a column: docked over or under another piece." },
		{ key = "most", piece = "shyskin.meter", label = "Most bars", min = 1, max = Fit.CAP, step = 1, settle = true,
			default = Fit.MOST, desc = "How many bars it shows while it fits. More than that scroll." },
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
		Fit.Make(m)
		DamageMeter:ForEachSessionWindow(function(window) HookWindow(m, window) end)
		hooksecurefunc(DamageMeter, "SetupSessionWindow", function(self, index)
			local window = self:GetSessionWindow(index)
			HookWindow(m, window)
			-- (The game has just set its level.)
			Layer.Keep(window)
			if m.on then
				PaintWindow(m, m.kit, window)
				Hit.Levels(window)
			end
		end)
	end,

	Paint = function(m, kit)
		MINE.on = m.opt.mine ~= false
		winM, winKit = m, kit
		DamageMeter:ForEachSessionWindow(PaintWindowIter)
		Layer.Set(true)
		Shy.HUD.Apply(box)
		-- (Fitted to its bars where it stands so, or where you picked it.)
		if InCombatLockdown() and Fit.shut == nil then Fit.shut = Folded(Fit.Window()) end
		Fit.Look(true)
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
			Fit.Words(window, false)
			Hit.Free(window)
			Seats.Free(window)
			SetHandle(m.kit, window.MinimizeContainer.ResizeButton, false)
			SetHandle(m.kit, window.MinimizeContainer.SourceWindow.ResizeButton, false)
		end)
		Unsize()
		-- Clear also runs before a repaint; only switching off changes the wing.
		if not m.on then
			Layer.Set(false)
			TellDock(false)
			-- (The window's height is the one it keeps again, and nothing of ours is out of sight.)
			Fit.Look()
			if UI.CoverRiders and box then UI.CoverRiders(box, false) end
			if box then Shy.HUD.Folded(box, false) end
			-- (The game's background at the opacity it holds now, not the one the kit found it at.)
			DamageMeter:ForEachSessionWindow(function(window)
				window:GetBackground():SetAlpha(window:GetBackgroundAlpha())
			end)
		end
		if Shy.Visible then Shy.Visible.Refresh() end
	end,
})
