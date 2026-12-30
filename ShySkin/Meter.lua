-- Restyles the game's damage meter (Blizzard_DamageMeter, frame DamageMeter).
--
-- A meter "window" is one of the list windows you can have several of. The first one is the primary, and it fills the
-- frame that Edit Mode places. The "breakdown" is the window with one player's spells. A "bar" or "entry" is one row.
-- Windows and bars are made on demand, so painting is hooked on SetupSessionWindow, SetupEntry and Refresh.
--
-- Our panel around the window is the housing. It's sized by a frame of ours, the "seat", which can be shorter than the
-- game's window: when the window is folded, or when it's fitted to its bars (Fit).
--
-- What to watch out for:
--   * In combat the numbers, names, colors and the timer's text are secret, and so are the size and position of
--     anything anchored to the timer. So nothing is anchored to the timer, and the kit doesn't place the header's
--     labels, because it would read them. isLocalPlayer is the one value read off a row, and it's never secret.
--   * Fold, type and segment may only be set by a click on the game's buttons. If our code sets them, the meter
--     reads them back tainted in combat. So our header button passes its clicks to the game's fold button (Hit), and
--     the dropdowns stay the game's.
--   * Blizzard resets the buttons' art on every hover. It's hidden, and the icons are ours.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local CLASSES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"   -- all the class icons in one texture
local CROP = 0.018      -- trims each icon's border
local CLEAR = { 0, 0, 0, 0 }
local GLYPH = Shy.Skin.GLYPH

-- Our header is shorter than Blizzard's. These are measured down from the window's top.
local STRIP = UI.HEAD_STRIP     -- the header's height
local FOOT = 25                 -- where the header ends
local TOP = FOOT - STRIP        -- where our panel starts
local HEAD = TOP + STRIP + UI.LINE   -- where the list's background starts
ns.METER = { foot = FOOT, top = TOP }
local TEXT = UI.TITLE_SIZE

local WHOLE = { 0, 0, 0, 0 }
-- The game's fold button, from its XML: width, height, x and y from the header's top right. mark: its margin around
-- our fold arrow.
local MINIMIZE = { 18, 19, -3, -5, mark = 4 }
-- HeadTop() -> how far our panel reaches past the window: { left, top, right, bottom }. Negative is inside it.
local WINGS = {}

local hooked = {}   -- windows and bars already hooked
local FaceColor, PaintFace, PaintShadows
local box           -- the meter's Shy.HUD box

-- Where our panel starts, measured down from the window's top. If the look has a header for the meter
-- (UI.Dressed), it's placed so it ends where the list starts.
local GAME_HEAD = 32   -- height of the game's header (DamageMeterSessionWindow.xml)
local function HeadTop()
	local dress = UI.Dressed("meter")
	if not (dress and dress.head) then return TOP end
	return math.max(0, GAME_HEAD - dress.head.tall)
end

local function HeadTall()
	local dress = UI.Dressed("meter")
	return dress and dress.head and dress.head.tall or STRIP + UI.LINE
end

-- Tells ShyDock where our panel's edges are, compared to the frame Edit Mode places.
local function TellDock(on)
	local top = HeadTop()
	if not WINGS[top] then WINGS[top] = { 0, -top, 0, 0 } end
	local reach = on and WINGS[top] or nil
	if Shy.wings.meter == reach then return end
	Shy.wings.meter = reach
	Shy:Fire("SHY_WINGS")
end

local function LabelFont(size)
	return UI.TitleFont(size or TEXT)
end

local function PaintLabel(kit, fontString, color)
	kit:FontObject(fontString, LabelFont())
	kit:Text(fontString, color or C.text)
end

-- Finds the class from the icon's atlas, "classicon-<class>".
-- In combat the game sets every icon again several times a second, so the result is kept.
local iconArt = {}   -- atlas -> { coords } for the kit, or false if it isn't a class icon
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

-- How far each row's bar and icon are drawn below the row, so they touch the next one (UI.BarReach).
local reaches = setmetatable({}, { __mode = "k" })   -- entry -> reach
-- list: a window or a breakdown. The Thin style keeps the game's layout, gaps included.
local function Reach(list)
	if list:GetStyle() == Enum.DamageMeterStyle.Thin then return 0 end
	return UI.BarReach(list:GetBarSpacing())
end

-- The icon is a square as tall as its bar. The game's is always 24 wide, and a shorter bar cuts off its top and bottom.
-- The bar is anchored to the icon, so it moves along.
local iconPlates = setmetatable({}, { __mode = "k" })   -- entry -> options for kit:Plate
local function PaintIconBorder(kit, entry, list)
	local seen = ns.Own(kit, entry.Icon, "seen", function(owner)   -- the icon's place, for its border
		return owner:CreateTexture(nil, "BACKGROUND")
	end)
	local reach = Reach(list)
	reaches[entry] = reach
	local tall = list:GetBarHeight() + reach
	kit:Place(entry.Icon.Icon, tall, tall, { "LEFT", entry.Icon, "LEFT", 0, -reach / 2 })
	seen:SetPoint("LEFT", 0, -reach / 2)
	seen:SetSize(tall, tall)
	local opts = iconPlates[entry]
	if not opts then
		opts = { to = seen, fill = C.panel, over = true }
		iconPlates[entry] = opts
	else
		opts.to = seen
	end
	kit:Plate(entry.Icon, opts)
end

local faces = setmetatable({}, { __mode = "k" })   -- entry -> our texture over the bar's fill

-- The color can be secret, so it's only passed on.
function FaceColor(entry)
	local face = faces[entry]
	if face then face:SetVertexColor(entry.StatusBar:GetStatusBarTexture():GetVertexColor()) end
end

-- Draws our fill texture over the game's, plus its light top edge, dark bottom edge and bright end.
-- set: what kit:Bar returned.
function PaintFace(kit, entry, set)
	local bar = entry.StatusBar
	local fill = bar:GetStatusBarTexture()
	set.track:SetAllPoints(bar)
	local face = ns.Own(kit, bar, "face", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 2)
		Shy.Skin.Hatch(t)
		t:SetAllPoints(fill)
		return t
	end)
	faces[entry] = face
	FaceColor(entry)
	local shines = UI.BarShines()
	for _, part in ipairs(UI.BAR_SHINE) do
		ns.Own(kit, bar, part.key, function(owner) return part.Make(owner, face) end):SetShown(shines)
	end
end

-- The opaque texture behind your pinned bar. The rest of the bar is see-through, and the row under it would show.
local backs = setmetatable({}, { __mode = "k" })   -- entry -> texture
local function PaintBack(kit, entry)
	backs[entry] = ns.Own(kit, entry, "back", function(owner)
		local t = owner:CreateTexture(nil, "BACKGROUND", nil, -8)
		t:SetPoint("TOPLEFT")
		Shy.Theme.Paint(t, UI.colors.panel, 1)
		return t
	end)
end

-- Places the bar, the name and the number by UI.BAR_ROW. The game anchors them in UpdateStyle, for each of its bar styles.
-- The Thin style has the text above the bar, so it keeps the game's anchors.
-- on: false puts the game's anchors back.
local function PlaceRow(entry, on)
	local thin = entry:GetStyle() == Enum.DamageMeterStyle.Thin
	-- The game's row clips its children (clipChildren in DamageMeterEntry.xml). That would cut off the part of the bar and
	-- the icon below the row, which closes the gap to the next one.
	entry:SetClipsChildren(thin or not on)
	local back = backs[entry]
	if back then back:SetPoint("BOTTOMRIGHT", 0, thin and 0 or -(reaches[entry] or 0)) end
	if thin then return end
	local bar, icon, row = entry.StatusBar, entry.Icon.Icon, UI.BAR_ROW
	-- Without an icon the bar starts at the row's left end. Whether there is one can be secret.
	local pictured = icon:IsShown()
	if issecretvalue(pictured) then pictured = true end
	if pictured then
		local gap = on and row.icon or entry:GetStyle() == Enum.DamageMeterStyle.Bordered and 5 or 0
		bar:SetPoint("LEFT", icon, "RIGHT", gap, 0)
	end
	-- The game leaves 1 free above and below the bar (SetupDefaultStyle). Ours goes from the row's top to the next row.
	-- Both edges are the bar's: textures reaching past it would round to other pixels, and a line would show between bars.
	bar:SetPoint("TOP", 0, on and 0 or -1)
	bar:SetPoint("BOTTOMRIGHT", -4, on and -(reaches[entry] or 0) or 1)
	bar.Name:SetPoint("LEFT", on and row.inset or 2, 0)
	bar.Name:SetPoint("RIGHT", bar.Value, "LEFT", on and -row.between or -25, 0)
	bar.Value:SetPoint("RIGHT", on and -row.inset or -3, 0)
end

-- Blizzard keeps changing the shadows' alpha, so hiding them wouldn't last. They get a clear texture instead.
function PaintShadows(kit, bar)
	kit:Art(bar.Background, CLEAR)
	kit:Art(bar.BackgroundEdge, CLEAR)
end

-- The mark on your own bar (UI.BarMine). on: the option "Mark your bar".
-- marks: entry -> { frame, on }. Rows refresh several times a second in combat, so `on` keeps us from setting it again.
local MINE = { on = true, marks = setmetatable({}, { __mode = "k" }) }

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
	local frame = ns.Own(kit, entry.StatusBar, "mine", UI.BarMine)
	frame:Look()
	local mark = MINE.marks[entry]
	if not mark then
		mark = { frame = frame }
		MINE.marks[entry] = mark
	end
	mark.on = nil   -- ns.Own just showed the frame, so make Mine set it again
	Mine(entry)
end

-- Replaces a player's name with one that never ends in "..." (UI.BarName), in the same place. The game's string stays, with
-- alpha 0. Not for the breakdown's bars, which have spells. The text can be secret, so it's only passed on.
local names = setmetatable({}, { __mode = "k" })   -- entry -> our font string

local function PaintName(m, kit, entry)
	if not entry.SetSuppressIcon then return end   -- only DamageMeterSourceEntryMixin has it
	local name = entry.StatusBar.Name
	ns.Own(kit, entry.StatusBar, "name", function(bar)
		local words, clip = UI.BarName(bar)
		clip:SetAllPoints(name)
		names[entry] = words
		hooksecurefunc(name, "SetText", function(_, text)
			if m.on then words:SetText(text) end
		end)
		hooksecurefunc(entry, "SetTextScale", function(_, scale) words:SetTextScale(scale) end)
		return clip
	end)
	local words = names[entry]
	UI.BarWords(words)
	words:SetTextScale(name:GetTextScale())
	words:SetText(name:GetText())
	kit:Hide(name)
end

-- list: the window or breakdown the bar is in.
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
		-- Changing the bar style in Edit Mode resets the shadows.
		hooksecurefunc(entry, "UpdateStyle", function(self)
			if not m.on then return end
			PaintShadows(m.kit, self.StatusBar)
			PlaceRow(self, true)
		end)
	end
	PaintIcon(kit, entry)
	PaintIconBorder(kit, entry, list)
	PlaceRow(entry, true)
	if kit:Has(bar) then return end
	PaintFace(kit, entry, kit:Bar(bar, { track = "ground" }))
	PaintShadows(kit, bar)
	PaintMine(kit, entry)
	UI.BarWords(bar.Name, kit)
	UI.BarWords(bar.Value, kit)
	PaintName(m, kit, entry)
end

-- Places your own bar, which the game pins to the list's top or bottom edge while your row is scrolled out of view. The
-- game puts it 4 past the edge (ShowLocalPlayerEntry), where it covers parts of two rows. Ours covers exactly one row
-- when the list is a whole number of rows tall.
-- earlier: true pins it to the top. on: false puts the game's anchors back.
local function PinRow(window, earlier, on)
	local entry, list = window.MinimizeContainer.LocalPlayerEntry, window:GetScrollBox()
	on = on and window:GetStyle() ~= Enum.DamageMeterStyle.Thin
	local side = earlier and "TOP" or "BOTTOM"
	local y = earlier and (on and 0 or 4) or on and (reaches[entry] or 0) or -4
	entry:ClearAllPoints()
	entry:SetPoint(side .. "LEFT", list, side .. "LEFT", 0, y)
	entry:SetPoint(side .. "RIGHT", list, side .. "RIGHT", 0, y)
end

local pinned = setmetatable({}, { __mode = "k" })   -- window -> "TOP" or "BOTTOM", where its pinned bar was last put

-- Puts the game's anchors back in every row of a window and its breakdown.
local function FreeRow(entry) PlaceRow(entry, false) end
local function FreeRows(window)
	local body = window.MinimizeContainer
	FreeRow(body.LocalPlayerEntry)
	if pinned[window] then PinRow(window, pinned[window] == "TOP", false) end
	window:ForEachEntryFrame(FreeRow)
	body.SourceWindow:ForEachEntryFrame(FreeRow)
end

-- ForEachEntryFrame's arguments go through these upvalues, so no closure is made per call.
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

-- The header has three of the game's dropdowns, restyled as "choosers" (ns.Dropdown with look = "chooser").
--   left:  the type ("Damage Done")
--   right: the timer, the segment (which fight), the settings, then the fold arrow
local CONTROL = UI.HEAD.piece.line - UI.HEAD.piece.lip   -- height of a chooser
local PAD = UI.MENU_BUTTON.pad   -- padding inside a chooser's left and right ends
local SPACE = 2           -- between the two choosers on the right
local TIMER_GAP = 4       -- between the timer and the segment's chooser
local TIMER_ROOM = 40     -- width kept free for the timer. Its text is secret in combat, so it can't be measured

local choosers = setmetatable({}, { __mode = "k" })   -- dropdown -> what ns.Dropdown returned
local pieces = setmetatable({}, { __mode = "k" })     -- window -> its housing (from kit:Plate)
local heads = setmetatable({}, { __mode = "k" })      -- window -> its header (UI.PieceHead)
ns.METER.heads = heads
local sized = {}                                       -- dropdown -> the size Blizzard gave it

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

-- The segment's icon.
local function Segment(window)
	local kind = window:GetSessionType()
	if kind == Enum.DamageMeterSessionType.Overall then return GLYPH.sum end
	if kind == Enum.DamageMeterSessionType.Current then return GLYPH.sword end
	return GLYPH.clock
end

-- Icons for the rows of the header's menus, which Dropdowns.lua restyles. The settings and types are found by the row's
-- text. Segments are found by their data (SegmentIcon), since a past fight's row is named after the fight.
-- names: { [name of a global string] = icon }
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

local function Chooser(kit, button, opts)
	opts.look = "chooser"
	local c = ns.Dropdown(kit, button, opts)
	choosers[button] = c
	Size(button, c.width, CONTROL)
	return c
end

local function ShowSegment(window)
	local c = choosers[window.SessionDropdown]
	if not c then return end
	c:SetGlyph(Segment(window))
end

-- The settings chooser's distance from the header's right edge. With no fold arrow its padding goes past the edge, so
-- the icon lines up with it.
local function GearIn(head)
	local reach = head.MarkIn and head:MarkIn()
	if not reach then return -PAD end
	return reach + SPACE + PAD
end

-- Sizes the type's dropdown to its name, up to the space the header has left.
local function FitKind(window)
	local kind = window.DamageMeterTypeDropdown
	local c, gear = choosers[kind], choosers[window.SettingsDropdown]
	local head = heads[window]
	if not (c and gear and head) then return end
	local most = window:GetWidth() - (head:Left() - PAD) - (head:Right() + GearIn(head)) - 2 * gear.width - SPACE - TIMER_ROOM
	Size(kind, c:Fit(most), CONTROL)
end

-- Places what's in the header.
-- head: our header, or nil to put everything back at Blizzard's anchors (from DamageMeterSessionWindow.xml).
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
		-- PAD: each chooser's padding goes past the header's edge, so its text or icon lines up with it.
		head:Stand(gear, "RIGHT", "RIGHT", GearIn(head))
		session:SetPoint("RIGHT", gear, "LEFT", -SPACE, 0)
		timer:SetPoint("RIGHT", session, "LEFT", -TIMER_GAP, 0)
		head:Stand(kind, "LEFT", "LEFT", -PAD)
		-- The game's fold button covers the whole header, under ours. If the window is set to let clicks through, it only
		-- covers the fold arrow.
		local mark, key = head:Mark()
		local whole = head.button ~= nil and not window:IsNonInteractive()
		-- GripPast: the resize handle on the top edge gets the mouse before this button.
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

local function Folded(window)
	if not window then return false end
	local folded = window:IsMinimized()
	return not issecretvalue(folded) and folded == true
end

local Lay   -- defined below

-- "Fit to its bars": makes the primary window's panel as tall as the bars it has, using UI.RowFit.
--
-- The game's window can't be resized in combat, so it's kept at the height of the most bars it may show (`most`). Only
-- the seat, and our panel with it, changes with the number of bars. Beyond `most` the list scrolls.
--
--   Fit.fit                     what UI.RowFit returned. .on: fitting now, .shown: bars shown, .tall: `most`
--   Fit.m                       the module
--   seat.hand, seat.took        while you drag or resize it, see Fit.Take
--   HEAD, OVER, UNDER           the header's height, and the list's padding (InitializeScrollBox)
--   TRIM                        cut off the bottom, so the padding is the same above and below the bars
--   MOST, CAP, WORDS            default for `most`, its limit, and the margin beside the "no data" text
local Fit = { HEAD = 32, OVER = 2, UNDER = 6, MOST = 10, CAP = 20, WORDS = 20 }
Fit.TRIM = Fit.UNDER - Fit.OVER

function Fit.Window() return DamageMeter:GetPrimarySessionWindow() end

-- Returns the window's height without bars, a bar's height, and the spacing between bars. The last bar's reach counts as
-- part of the first.
function Fit.Size()
	local window = Fit.Window()
	local bar, gap = window:GetBarHeight(), window:GetBarSpacing()
	if type(bar) ~= "number" or issecretvalue(bar) then bar = DAMAGE_METER_DEFAULT_BAR_HEIGHT end
	if type(gap) ~= "number" or issecretvalue(gap) then gap = DAMAGE_METER_DEFAULT_BAR_SPACING end
	return Fit.HEAD + Fit.OVER + Fit.UNDER + Reach(window), bar, gap
end

-- How many bars the list has, or nil if that's secret.
function Fit.Rows()
	local rows = Fit.Window():GetScrollBox():GetDataProviderSize()
	if type(rows) ~= "number" or issecretvalue(rows) then return nil end
	return rows
end

-- The window's height, or nil if that's secret.
function Fit.Tall(window)
	local tall = window:GetHeight()
	if type(tall) ~= "number" or issecretvalue(tall) then return nil end
	return tall
end

-- The panel's height for its bars. nil when it isn't fitted, or when the window hasn't got its new height yet, which
-- waits for combat to end.
function Fit.Seat(window, top)
	local fit = Fit.fit
	if not (fit and fit.on and fit.shown) or window ~= Fit.Window() then return nil end
	local tall = Fit.Tall(window)
	if not tall or math.abs(tall - fit:Height(fit.tall)) > 1 then return nil end
	return fit:Height(fit.shown) - top - Fit.TRIM
end

-- The seats: our frame in each window that our panel is anchored to. It's as tall as the window, the bars or just the
-- header. It isn't protected, so it can be resized in combat.
local Seats = { of = setmetatable({}, { __mode = "k" }) }   -- of: window -> seat

function Seats.Make(window)
	local seat = Seats.of[window]
	if not seat then
		seat = CreateFrame("Frame", nil, window)
		Seats.of[window] = seat
	end
	return seat
end

-- The height a seat should have. nil: down to the window's bottom.
function Seats.Tall(window, top)
	local seat = Seats.of[window]
	-- While you resize it, it goes in steps of whole bars.
	if seat and seat.hand then
		local rows = Fit.Held(window, seat)
		return rows and Fit.fit:Height(rows) - top - Fit.TRIM or seat.tall
	end
	if not Folded(window) then return Fit.Seat(window, top) end
	local dress = UI.Dressed("meter")
	return dress and dress.head and dress.head.tall or UI.FOLDED
end

-- Places the seat. Returns true if anything changed.
function Seats.Stand(window)
	local seat = Seats.of[window]
	if not seat then return false end
	local top = HeadTop()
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

-- How far the window reaches below the seat.
function Seats.Below(window)
	local seat = Seats.of[window]
	if not seat then return 0 end
	if not seat.tall then return 0 end
	local tall = Fit.Tall(window)
	if not tall then return 0 end
	return math.max(0, tall - seat.top - seat.tall)
end

-- After a seat changed: the part of the window below it stops taking the mouse, and Shy.HUD gets the panel's new size.
-- Shy.HUD gets a texture anchored to the window by two corners, not the seat itself.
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

-- Undoes Seats.Tell.
function Seats.Free(window)
	local seat = Seats.of[window]
	if not seat then return end
	seat.housed = nil
	if seat.below and seat.below ~= 0 then window:SetHitRectInsets(0, 0, 0, 0) end
	seat.below = nil
end

-- Our button over the header. A click folds the window, a drag moves it, a right-click opens the menu. It's above the
-- game's fold button and passes clicks on to it, so the game does the folding. The dropdowns are above both.
--
-- Each is by window. of: our button. live: in use. waiting: the fold button is off until the mouse is up.
-- owed: couldn't pass clicks yet, because of combat.
local Hit = { of = {}, live = {}, waiting = {}, owed = {},
	OVER = { "SettingsDropdown", "SessionDropdown", "DamageMeterTypeDropdown" } }

-- Makes our button pass clicks on. Addons can't call SetPropagateMouseClicks in combat, and then this returns false.
function Hit.Pass(hit)
	if hit.passes then return true end
	if InCombatLockdown() then return false end
	hit:SetPropagateMouseClicks(true)
	hit.passes = true
	return true
end

-- Letting go after a drag would count as a click and fold the window. So the game's button is disabled when the drag
-- starts, until one frame after the mouse is up.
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
	-- PLAYER_REGEN_ENABLED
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

-- Frame levels, bottom to top: the game's fold button, ours, the dropdowns.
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

-- "Non-interactive" is the meter's setting to let clicks through. Then only the game's fold button takes the mouse.
function Hit.Mouse(window)
	local hit = Hit.of[window]
	if hit and Hit.live[window] then hit:EnableMouse(not window:IsNonInteractive()) end
end

-- Gives the header back to the game.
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
	if Shy.HUD.GripPast then Shy.HUD.GripPast(hit, true) end
	local seat = Seats.of[window]
	hit:SetPoint("TOPLEFT", seat, "TOPLEFT")
	hit:SetPoint("TOPRIGHT", seat, "TOPRIGHT")
	hit:SetHeight(HeadTall())
	if window == DamageMeter:GetPrimarySessionWindow() then
		if box then Shy.HUD.Manage(box, hit, ns.METER.Rows) end
	else
		-- The other windows aren't in Shy.HUD. This does what the game's drag does, since our button covers it.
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

-- Turns off folding by the header until our button can pass its clicks on.
function Hit.Fold(window, head)
	if not Hit.Pass(Hit.of[window]) then
		head:SetFoldable(false, true)
		head:Place()
		Hit.owed[window] = true
		Hit.events:RegisterEvent("PLAYER_REGEN_ENABLED")
	end
	Hit.Mouse(window)
end

-- A Shy.HUD box is being moved or resized. The meter can move along with another one, so this runs for all of them.
Shy:On("SHY_HUD_MOVING", function(piece)
	if not IsMouseButtonDown("LeftButton") then return end
	for window in pairs(Hit.live) do Hit.Disarm(window) end
	-- Hit.Arm calls Fit.Drop when the mouse is up.
	if piece == box and box then Fit.Take() end
end)

-- Centers the game's "no data" text in our panel when the panel is shorter than the window. Otherwise it goes back to
-- Blizzard's anchors (DamageMeterSessionWindow.xml).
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

-- Updates a window after it was folded, unfolded or resized.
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
		-- Folded when combat started and unfolded since. What was docked under it can't move until combat ends, so
		-- hide what the meter would cover.
		if UI.CoverRiders then UI.CoverRiders(box, not folded and Fit.shut == true) end
	end
end

-- UI.RowFit calls this when the fit changed.
function Fit.Lay(fit)
	if box and Shy.HUD.Tall then Shy.HUD.Tall(box, fit.on and fit:Height(fit.tall) or nil) end
	local window = Fit.Window()
	if window then Lay(window) end
end

function Fit.Make(m)
	if Fit.fit or not (box and UI.RowFit) then return end
	Fit.m = m
	Fit.fit = UI.RowFit({ box = box, still = true, rows = Fit.Rows, size = Fit.Size, lay = Fit.Lay,
		-- nil: fit only while it's in a column.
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

-- Checks the fit. again: update even if the number of bars is the same, like after a new bar height.
function Fit.Look(again)
	if Fit.fit then Fit.fit:Look(again) end
end

function Fit.On() return Fit.fit ~= nil and Fit.fit.on == true end

-- How many bars fit in a window of that height while you resize it, rounded to the nearest.
function Fit.Near(height, seat)
	local none, bar, gap = Fit.Size()
	local rows = math.floor((height - seat.hand + Fit.TRIM - none + gap) / (bar + gap) + 0.5)
	return math.max(1, math.min(Fit.CAP, rows))
end
function Fit.Held(window, seat)
	local tall = Fit.Tall(window)
	return tall and Fit.Near(tall, seat) or nil
end

-- Between Take and Drop you're moving or resizing the fitted meter, and new bars don't change its height.
--   seat.hand   how far the window reached below the panel at the start
--   seat.took   how many bars it had room for at the start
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

-- You changed the fitted meter's height: the bars that fit in it become the new "Most bars".
Shy:On("SHY_HUD_TALL", function(piece, height)
	if piece ~= box or not Fit.On() then return end
	local seat = Seats.of[Fit.Window()]
	if not (seat and seat.hand) then return end
	local rows, took = Fit.Near(height, seat), seat.took
	Fit.Drop()
	if rows ~= took then Shy.Settings.Change("Skin", "options.meter.most", rows) end
end)

-- Fit.shut: whether the meter was folded when combat started, for Lay. nil outside combat.
Fit.events = CreateFrame("Frame")
Fit.events:RegisterEvent("PLAYER_REGEN_DISABLED")
Fit.events:RegisterEvent("PLAYER_REGEN_ENABLED")
Fit.events:SetScript("OnEvent", function(_, event)
	Fit.shut = nil
	if event == "PLAYER_REGEN_DISABLED" and Fit.m and Fit.m.on then Fit.shut = Folded(Fit.Window()) end
end)

-- Turns off Blizzard's resize handle, because ours are on every edge. ours = false gives it back.
local unbuttoned = {}   -- resize button -> whether Blizzard has its mouse on

local function SetHandle(kit, button, ours)
	if ours then
		kit:Hide(button:GetNormalTexture())
		kit:Hide(button:GetPushedTexture())
		kit:Hide(button:GetHighlightTexture())
		if unbuttoned[button] == nil then unbuttoned[button] = button:IsMouseEnabled() end
		button:EnableMouse(false)
		-- It's still there under our corner handle, which would otherwise leave the mouse to it.
		if Shy.HUD.GripPast then Shy.HUD.GripPast(button, true) end
	elseif unbuttoned[button] ~= nil then
		button:EnableMouse(unbuttoned[button])
		unbuttoned[button] = nil
		if Shy.HUD.GripPast then Shy.HUD.GripPast(button, false) end
	end
end

-- Resize handles for the breakdowns and the other windows. A breakdown is anchored to its window by the top and the
-- near side, so only its far side and bottom can move.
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

local windowPlates = setmetatable({}, { __mode = "k" })   -- window -> options for kit:Plate

local breakdownPlates = setmetatable({}, { __mode = "k" }) -- breakdown -> options for kit:Plate

local function PaintWindow(m, kit, window)
	kit:Art(window.Header, CLEAR)
	local body = window.MinimizeContainer
	-- The game shows this again when the meter's opacity or style changes. HookWindow hides it then.
	kit:Hide(body.Background)
	-- The panel is on the window, not on the body: the game hides the body to fold the window.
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
	kit:Hide(window.SettingsDropdown.Icon)
	Chooser(kit, window.SettingsDropdown, { glyph = GLYPH.gear, icons = SETTINGS_ICONS })
	local session = window.SessionDropdown
	kit:Hide(session.SessionName)
	Chooser(kit, session, { icons = SegmentIcon })
	ShowSegment(window)
	local kind = window.DamageMeterTypeDropdown
	-- The type's name is the header's title.
	local hit = Hit.Make(window)
	Hit.live[window] = true
	hit:Show()
	Hit.Levels(window)
	if heads[window] then heads[window]:Release() end
	heads[window] = UI.PieceHead(piece, { words = kind.TypeName, kit = kit, fit = false, button = hit, fold = "right",
		lay = function(h)
			-- The look may have changed, and HeadTop and HeadTall with it.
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
	if box and Shy.HUD.Grip and window == DamageMeter:GetPrimarySessionWindow() then
		Shy.HUD.Grip(box, { size = true, over = function() return m.kit:Outline(piece) end })
	end
	Lay(window)
	PaintLabel(kit, body.NotActive)
	SetHandle(kit, body.ResizeButton, true)
	ns.ScrollBar(kit, body.ScrollBar)
	PaintBack(kit, body.LocalPlayerEntry)
	PaintEntry(m, kit, body.LocalPlayerEntry, window)
	PaintEntries(m, kit, window)

	-- The breakdown has no header, only an accent line at the top.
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
	ns.Close(kit, breakdown.CloseButton, nil, "piece", true)
	ns.ScrollBar(kit, breakdown.ScrollBar)
	PaintEntries(m, kit, breakdown)
	GripWindows(m, window, piece, plate)
	if Shy.Chrome and box then
		Shy.Chrome.Bind(box, window)
		Shy.Chrome.Bind(box, breakdown)
	end
end

-- New theme colors. The panels, headers and your bar's mark aren't here, because they follow SHY_THEME themselves.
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
	ns.ScrollBar(kit, body.ScrollBar)
	local breakdown = body.SourceWindow
	ns.ScrollBar(kit, breakdown.ScrollBar)
	kit:Art(breakdown.Background, C.panel)
	RecolorEntries(kit, breakdown)
end

local winM, winKit
local function PaintWindowIter(window) PaintWindow(winM, winKit, window) end
local function RecolorWindowIter(window) RecolorWindow(winM, winKit, window) end

-- Puts the meter in Shy.Layers, so a click brings all its windows to the front together. The game resets a window's
-- frame level in SetupSessionWindow, so Keep runs again after that.
--   opts, back   for Shy.Layers. back gives a window the game's level again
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

-- Whether the mouse is over any meter window.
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

-- Adds to the meter's right-click menu. The type and the segment can't be here, since our code may not set them.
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
	hooksecurefunc(window, "ShowLocalPlayerEntry", function(self, earlierInList)
		pinned[self] = earlierInList and "TOP" or "BOTTOM"
		if m.on then PinRow(self, earlierInList, true) end
	end)
	hooksecurefunc(body.SourceWindow, "Refresh", function(self)
		if m.on then PaintEntries(m, m.kit, self) end
	end)
	hooksecurefunc(window, "SetMinimized", function(self)
		if m.on then Lay(self) end
	end)
	hooksecurefunc(window, "UpdateBackground", function(self)
		if m.on then m.kit:Hide(self:GetBackground()) end
	end)
	-- This also turns the mouse back on for Blizzard's resize handle.
	hooksecurefunc(window, "SetNonInteractive", function(self, nonInteractive)
		local button = self.MinimizeContainer.ResizeButton
		if not m.on or unbuttoned[button] == nil then return end
		unbuttoned[button] = not nonInteractive
		button:EnableMouse(false)
		Hit.Mouse(self)
		if heads[self] then PlaceLabels(self, heads[self]) end
	end)
	hooksecurefunc(window, "SetSession", function(self)
		if m.on then ShowSegment(self) end
	end)
	hooksecurefunc(window, "SetDamageMeterType", function(self)
		if m.on then FitKind(self) end
	end)
	window:HookScript("OnSizeChanged", function(self)
		if not m.on then return end
		FitKind(self)
		local piece = pieces[self]
		if Seats.Stand(self) and piece and piece.look then UI.LookFit(piece.look, true) end
		Seats.Tell(self)
		Fit.Words(self, not Folded(self))
		-- If it's docked, its position was set for the old size, so set it again next frame. Not during a drag, since
		-- letting go does that.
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
	hooksecurefunc(window, "Refresh", function(self)
		if not m.on or not Fit.fit or self ~= Fit.Window() then return end
		local rows = Fit.Rows()
		if rows == nil or rows == Fit.seen then return end
		Fit.seen = rows
		Fit.Look()
	end)
	hooksecurefunc(window, "SetBarSpacing", function(self)
		if not m.on then return end
		PaintEntry(m, m.kit, body.LocalPlayerEntry, self)
		PaintEntries(m, m.kit, self)
		if self == Fit.Window() then Fit.Look(true) end
	end)
	hooksecurefunc(body.SourceWindow, "SetBarSpacing", function(self)
		if m.on then PaintEntries(m, m.kit, self) end
	end)
	-- The theme's font and text effect are set a frame after painting, and they change how wide the name is.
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
	if box and window == DamageMeter:GetPrimarySessionWindow() then Shy.HUD.Manage(box, window, ns.METER.Rows) end
end

ns.Module({
	id = "meter",
	title = "Damage meter",
	desc = "The game's damage meter gets a dark panel and class-colored bars. Drag its title to move it.",
	group = "screen",
	console = true,   -- see ns.Module
	words = "dps healing",

	options = {
		{ key = "mine", piece = "shyskin.meter", label = "Mark your bar", default = true,
			desc = "Your own bar gets a bright outline, so it's easy to find." },
		{ key = "fit", piece = "shyskin.meter", label = "Fit to its bars", default = "column",
			items = { { value = "column", text = "In a column" }, { value = "always", text = "Always" },
				{ value = "never", text = "Never" } },
			desc = "The meter is as tall as its bars. In a column means docked over or under something." },
		{ key = "most", piece = "shyskin.meter", label = "Most bars", min = 1, max = Fit.CAP, step = 1, settle = true,
			default = Fit.MOST, desc = "The most bars it shows while it fits. The rest scroll.",
			enabled = function()
				if ns.T.db.options.meter.fit == "never" then return false, "\"Fit to its bars\" is set to Never." end
				return true
			end },
	},

	Ready = function()
		local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_DamageMeter")
		return loaded
	end,

	-- Our visibility rule only fades the meter. If the game's Edit Mode setting hides it, ours can't show it.
	shows = { id = "shyskin.meter", label = "The damage meter" },
	Showable = function()
		local own = DamageMeter and DamageMeter.visibility
		if own ~= nil and own ~= Enum.DamageMeterVisibility.Always then
			return false, "Edit Mode already hides the meter at times. Set it to always visible there to use this."
		end
		return true
	end,

	Hook = function(m)
		-- MeterHomed: a screen layout places the meter, which can be with this module off.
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
			Layer.Keep(window)
			if m.on then
				PaintWindow(m, m.kit, window)
				Hit.Levels(window)
			end
		end)
	end,

	Paint = function(m, kit)
		MINE.on = m.opt.mine ~= false
		m.rows = UI.LookSays("rows")
		winM, winKit = m, kit
		DamageMeter:ForEachSessionWindow(PaintWindowIter)
		Layer.Set(true)
		Shy.HUD.Apply(box)
		if InCombatLockdown() and Fit.shut == nil then Fit.shut = Folded(Fit.Window()) end
		Fit.Look(true)
		TellDock(true)
		if Shy.Visible then Shy.Visible.Refresh() end
	end,

	-- False when the looks have different rows, which needs a full repaint.
	Recolors = function(m) return m.rows == UI.LookSays("rows") end,

	Recolor = function(m, kit)
		winM, winKit = m, kit
		DamageMeter:ForEachSessionWindow(RecolorWindowIter)
	end,

	Clear = function(m)
		Shy.HUD.Apply(box)
		Shy.HUD.SetHousing(DamageMeter, nil)
		-- The kit doesn't track any of this.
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
		-- Clear also runs before a repaint. The rest is only for turning it off.
		if not m.on then
			Layer.Set(false)
			TellDock(false)
			Fit.Look()
			if UI.CoverRiders and box then UI.CoverRiders(box, false) end
			if box then Shy.HUD.Folded(box, false) end
			-- The kit restored the old opacity, but it may have been changed since.
			DamageMeter:ForEachSessionWindow(function(window)
				window:GetBackground():SetAlpha(window:GetBackgroundAlpha())
				FreeRows(window)
			end)
		end
		if Shy.Visible then Shy.Visible.Refresh() end
	end,
})
