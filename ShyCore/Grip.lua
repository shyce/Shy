-- Shy.HUD.Grip: a piece's bottom right corner bracket as its handle. Under the mouse the bracket
-- lights, three strokes fill its elbow and the cursor shows which way the drag goes. A drag resizes
-- the piece (its top left corner stays put), a click locks or unlocks it (a padlock stands in the
-- corner of a locked piece, which neither drags nor resizes, and shows for a moment when the piece
-- is pressed to drag it), a right click opens its menu.
--
-- Every box of ours whose panel wears brackets has one without asking: the panel on the box itself
-- or on a frame given to HUD.Manage. Its drag sets the box's scale: a sheet over the box says the size
-- against its own, and the drag holds at 100% when it comes near. A box that keeps sizes of its
-- own (ownSize) has none, and one built into another piece (still) doesn't answer.
--
-- However a piece is sized (scaled, flowing, a game frame's width and height, ours or the game's), the edges its handle
-- moves land as a move's do, live, as the mouse goes: on the screen's edges and middle, other pieces' edges, else the grid. Shift held, nothing pulls them.
-- (One that shapes itself, below, fits itself to its own steps: its owner's to land.)
--
-- Such a box is held all the way round as well: every corner and every side scales it, what lies
-- opposite the handle staying put (dragged by its left, the right edge stays; by its top, the foot;
-- otherwise the left edge and the top). A window's other corners are like its first. Any other piece
-- keeps its inside to itself: its other corners are small and bare, and a side is its border alone.
-- On a small piece an arm is no longer than its side can spare, and a side with no room is left out.
--
-- A game frame with a width and height of its own (`size`) is taken hold of all the way round: the
-- same handle on its bottom left and top left corners, each of its four sides (a side takes the
-- mouse on its border alone, with none of a corner's room to spare, and that border lights under
-- it), and a small corner where the top and right sides meet, with no strokes, since a piece keeps
-- its buttons there. Each sizes the piece from where it is, what lies
-- opposite staying put, so a piece is fitted without being moved first. A side has no lock of its
-- own: on a locked piece the sides are gone and the corners show the padlock.
--
-- A box of ours says how it is held where it is made, and needs no call here:
--   Shy.HUD.Create{ ... }                           -- nothing said: every corner and side scales it
--   Shy.HUD.Create{ ..., grip = false }             -- no handles
--   Shy.UI.Window{ ..., grip = { flow = true } }    -- it flows: a drag sets its width and height
--   grip = {
--       flow = true,                      -- its children hang from its edges and follow by themselves, or
--       flow = function(box, width, height) end,   -- lays its inside out at that size (own units): called on
--                                         -- every frame of a drag that changes it, when a kept size is put
--                                         -- on as it loads, and when "Reset size" gives the made size back
--       min = { 300, 200 },               -- the least it flows to (the size it was made at, unless told)
--       max = { 900, nil },               -- the most (the screen, either way, unless told)
--       wide = true,                      -- its width alone is yours to give: its height is what it holds, the one
--                                         -- HUD.Made last said (a tray of rows, a line of icons)
--       given = function() end,           -- true while something else gives it its size (a tray in a deck or under
--                                         -- the head): no handles and no size of its own meanwhile
--       corners = "full" | "slim" | "foot",   -- its other corners like its first, or small and bare (a window's
--                                         -- are full, any other piece's slim, unless told); "foot": the one
--                                         -- at its foot like the first, the top one bare (tools in its header)
--       points = { "BOTTOM", ... } | function() end,   -- only these handles (all, unless told); a function is
--                                         -- asked again whenever the grip looks (grip:Follow())
--       past = 5,                         -- how far past its edge a side takes the mouse (a hair, unless told)
--       over = frame,                     -- the frame of its own the handles stand on (the one that wears
--                                         -- the brackets, unless told)
--       hung = "TOP",                     -- it hangs from another piece by that point (a carried box its
--                                         -- owner anchors): it scales about that point and stays hung
--       core = 8, tip = "Drag to ...", menu = function(root) end,   -- as below
--   }
-- The grip does the rest of a flow: sizes the box, keeps what lies opposite the handle still, keeps the
-- size with the box's place and gives it up on "Reset size". The scale is left to the box's menu.
--
--   Shy.HUD.Grip(box, opts)               -- the same table, for a box made earlier
--   Shy.HUD.Grip(box, { over = frame })   -- a box of ours whose brackets are on another frame of its own
--   Shy.HUD.GripPast(button, on)          -- no handle gives way to this button, though it stands under one
--   Shy.HUD.Grip(box, {                   -- an adopted game frame (the chat, the damage meter):
--       size = true,                      -- a drag sets its width and height (HUD.Sized) as the mouse
--                                         -- goes, within the bounds the game gives it
--       over = function() end,            -- the region whose corners it stands on now (nil: no grip)
--       shown = function() end,           -- optional: no grip while false
--       seen = function() end,            -- optional: the frame whose alpha says the piece is on screen (the
--                                         -- piece's own unless told: the chat's, faded under a page laid over it)
--       above = function(point) end,      -- optional: a frame of the game's lying over that part of the
--                                         -- piece on a layer of its own (the chat's edit box over its
--                                         -- foot, its tabs over its top); the handle stands over it.
--                                         -- point: "BOTTOMRIGHT", "TOPLEFT", "LEFT", "TOP" ...
--   })
--   Shy.HUD.Grip(box, {                   -- an adopted game frame that lays itself out (the minimap): it flows
--       flow = function(box, width, height) end,   -- as a box of ours does, in units of its own: the grip asks
--       measure = function() end,         -- its size now (width, height), holds `held` still, keeps the size
--       held = function() end,            -- with its place and puts it back as it is placed again. min, max,
--       square = true,                    -- over, core, tip, above as below; square: it grows by whichever
--   })                                    -- way the handle went further. HUD.Made gives the size it is made at.
--   Shy.HUD.Grip(box, {                   -- a box of ours that shapes itself (ShyBags' window): held all
--       over = frame,                     -- the way round, every corner and side, as a sized game frame is
--       shape = function(wider, taller, phase, point) end,   -- how much wider and taller the handle at
--                                         -- `point` asks the box to be, in its own units, since it was
--                                         -- pressed (a side asks one way: the other is nil); phase "start"
--                                         -- as the drag begins, "drag" as it moves, "stop" as it is let go.
--                                         -- The owner sizes the box (HUD.Resize) and holds its other edges
--                                         -- still with Shy.HUD.Hold. The box's scale is left to its menu.
--                                         -- Or it takes its size as it is let go: on "start" and "drag" it
--                                         -- returns the width and height it would take (UIParent units, of
--                                         -- the region the handles stand on), and an outline shows it there,
--                                         -- what lies opposite the handle still. An adopted game frame shapes
--                                         -- itself the same way (the minimap), with `over` a function and `core`, `points` as below.
--       tip = "Drag to ...",              -- optional: what the corner says in place of "Drag to resize."
--       core = 8,                         -- optional: a smaller square in the corner (16), where the box
--                                         -- keeps something of its own
--       menu = function(root) end,        -- optional: entries on top of the box's menu (as HUD.Manage's)
--       corners, points, past,            -- optional: as above (ShyQuest's card: held by its foot alone
--                                         -- while a deck carries it)
--   })
--   local hold = Shy.HUD.Hold(box, point) -- the edges a handle at `point` doesn't move, held where they
--                                         -- are: hold() after each resize, hold(true) after the last
--   Shy.HUD.GripFrame(frame, opts)        -- a game window that is no piece of the screen, which an addon
--                                         -- moves and keeps itself: every handle scales it (see there)
--   Shy.HUD.Grip(box)                     -- the box's grip (its bottom right handle), or nil;
--                                         -- grip.at[point] is each handle, grip:Follow() looks again now
--   Shy.HUD.GripReport()                  -- what the mouse is on and how every grip stands (/shy grip)
--   Shy.HUD.OwnWidth(box)                 -- a flowing box's own width: as you drag it, the one you kept, or the
--                                         -- one it was made at (nil: it doesn't flow). What holds it takes that.
--   Shy.HUD.Made(box, width, height)      -- a flowing box's size is planned (a home's width, a setting's rows):
--                                         -- worn now unless the player kept one; "Reset size" gives it back
-- A box of ours folded away to its header (Shy.HUD.Folded) has no size to be dragged to: no handles while it is;
-- they come back as it opens.
--
-- In Edit Mode the piece you picked is held by its border instead, made heavier where it can be taken: a solid
-- square on each corner and a short bar at each side's middle, in the border's color, each drawn by the handle that
-- takes the mouse there. A corner takes the mouse about its mark, a side along its whole length, a little either
-- way of the line. No mark where nothing can be dragged: a piece that only scales shows its corners, a locked one
-- none. The piece's own handles are away meanwhile. Sizes are whole screen pixels, whatever the piece's scale. The
-- cursor's arrow stands on the mark, not on the mouse: on a piece that takes only some sizes it stays on the border.
--   Shy.HUD.Marks()                       -- the piece that wears them (nil: none), how many marks show, and the
--                                         -- handles by point (each: .bar its mark, .dark its edge, .can)
--
-- A small piece, or one covered by its own buttons, also asks for a drag handle: three vertical strips just outside
-- one end of it, shown while the mouse is on the piece or on them. A press on them drags the piece, a right click
-- opens its menu (see "The drag handle" below).
--   Shy.HUD.Create{ ..., grab = true }    -- the piece has one
--   Shy.HUD.Grab(box, on)                 -- the same for a box of ours made earlier; false takes it away
--   Shy.HUD.Grabbed()                     -- the piece the handle stands by now, the end it stands at ("LEFT",
--                                         -- "RIGHT") and the handle's frame; nil while it is away
--
-- The art is drawn for the bottom right corner (Grip, GripLock): the numbers below are its.
-- The other corners show the strokes mirrored; the padlock is never mirrored.

local Shy = Shy
local HUD, UI, Theme, B = Shy.HUD, Shy.UI, Shy.Theme, Shy.Brand
local Act = HUD.Act
local abs, floor, max, sqrt = math.abs, math.floor, math.max, math.sqrt

local GRIP, LOCK = Shy.MEDIA .. "Grip", Shy.MEDIA .. "GripLock"
local ART, LOCK_ART = 16, 8     -- the strokes' square from the corner, and the padlock's
local ELBOW = 3.2               -- where the art begins, clear of the bracket's arms
-- What takes the mouse is an L laid in the corner: a square as large as the game's own resize buttons,
-- and an arm along each edge beyond it, so the grip is found anywhere near the corner while what the
-- piece holds there stays free. All of it reaches OUT past the piece's edge.
local CORE, OUT = 16, 4         -- the square's side inside the corner, and the reach past the edges
local ARM, DEPTH = 14, 6        -- an arm's length beyond the square, and how far in from the edge it lies
-- A side takes the mouse on the border alone, with no room to spare as a corner has: the panel's
-- edge (BORDER wide) and a hair past it. Under the mouse that border is what lights.
local BORDER, PAST = 3, 2
local WINDOW_PAST = 4           -- a window's sides: nothing of its own is clicked beside it, so they reach further
local SMALL = 8                 -- the top right corner's square: short of the buttons a piece keeps there
local MIN_SIDE = 6              -- a side shorter than this between its corners is left out
local GLOW = 30
local FADE, FLASH = 0.12, 0.4   -- seconds: the light coming up, and the gleam as a lock turns
local REST = 0.3                -- seconds the mouse rests on the corner before it says what it does
local TELL = 0.9                -- seconds the padlock shows when a locked piece is pressed to drag it
local LOCKED = "Your screen is locked. Click the padlock by your minimap to unlock it."
local RISE = 40                 -- frame levels over the piece
local OVER = 10                 -- and over a frame lying on the piece (it is raised often: a small step)
local POLL = 0.25               -- seconds between looks at a game frame's piece

local BRACKET = { TOPLEFT = 1, TOPRIGHT = 2, BOTTOMLEFT = 3, BOTTOMRIGHT = 4 }   -- UI.BRACKETS
-- Each handle's cursor runs the way its drag goes. The game has one resize cursor, running down to the
-- right, and shows no cursor art but its own (a black square for any other file), so a handle puts the
-- game's cursor out of sight and draws that same gold arrow on the mouse, turned its own way.
-- Out of sight, as far as the game goes: it has no empty cursor (each of its cursor modes shows
-- something, "no cursor" the hand), so this is its emptiest, the one that carries an item. A small
-- gold corner of it stays at the mouse, on the arrow.
local BLANK = "Interface\\Cursor\\Item.crosshair"
local ARROW = "Interface\\Cursor\\UIResizeCursor2x"
local SHEET_W, SHEET_H = 512, 256
-- The arrow's squares on that sheet, small to large: left, top, side. It runs corner to corner of each.
local CELLS = { { 260, 66, 29 }, { 392, 0, 44 }, { 260, 0, 58 }, { 0, 130, 86 }, { 0, 0, 114 } }
local ARROW_PART = 0.72                             -- the arrow's side to a cursor's: under the game's own 0.9
local QUARTER = math.pi / 4
-- The side of a piece that faces its host, by the side of the host it is docked on (HUD.Docked).
local FACING = { LEFT = "RIGHT", RIGHT = "LEFT", TOP = "BOTTOM", BOTTOM = "TOP" }
local TURN = {                                      -- counter-clockwise from the art's own diagonal
	BOTTOMRIGHT = 0, TOPLEFT = 0, BOTTOMLEFT = 2 * QUARTER, TOPRIGHT = 2 * QUARTER,
	LEFT = QUARTER, RIGHT = QUARTER, TOP = -QUARTER, BOTTOM = -QUARTER,
}
local HELD = 8001                                   -- a dragged handle's frame level, over the catcher's
-- The picked piece's holds in Edit Mode, in screen pixels. A hold's mark is the piece's border made heavier where
-- it can be taken, as far past the border each way. KNOB: how far a corner's mark, a solid block, goes past it.
-- BAR: how long a side's is, at the side's middle; OVER: how far past the border it goes. GROW: how much larger a
-- mark is under the mouse or held. EDGE: the dark line round a mark, and how dark. LIFT: how far a lit mark's color
-- goes to white. THICK: the border, where the core says none (HUD.Rim).
-- CORNER: how far across a corner takes the mouse, about its mark. SIDE: how far either way of the line a side
-- takes it. ROOM: a side shorter than this between its corners shows no mark.
-- POLL: seconds between looks at what the picked piece allows. NONE: no lines to land on.
local HOLD = { THICK = 2, KNOB = 3, BAR = 18, OVER = 2, GROW = 2, EDGE = 1, EDGE_A = 0.9, LIFT = 0.45,
	CORNER = 20, SIDE = 6, ROOM = 24, POLL = 0.25,
	POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
	NONE = { x = {}, y = {} }, all = {}, at = {} }
-- The border's color, which a mark at rest wears (HUD.Rim says it), and a mark's under the mouse.
HOLD.REST = UI.colors.hot
function HOLD.Lit()
	local c, lift = HOLD.REST, HOLD.LIFT
	local r, g, b
	if type(c) == "function" then r, g, b = c() else r, g, b = c[1], c[2], c[3] end
	return r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift
end

-- The drag handle's numbers and state (its code is further down, under "The drag handle").
-- WIDE: how wide the handle takes the mouse, in the piece's units. OFF: the least it stands off the piece's end,
-- clear of the side that sizes the piece. STEP: screen pixels from one strip's middle to the next. TALL: the height
-- the strips are laid for, as a multiple of the piece's height (a separator covers UI.DIVIDER.tall of that). MOST:
-- the piece height past which the strips grow no taller. REST: the strips' alpha while the mouse is on the piece
-- and not on the handle. PAD: once the handle is up, how far the mouse may stray from the piece and the handle
-- before it goes (UIParent units). AGE: seconds a piece's rect is kept before it is read again. ASK: seconds before
-- a piece is asked again after another frame under the mouse kept its handle away. DEPTH: how many parents the
-- frame under the mouse is followed up to find the piece. CURSOR: the game's cursor while the mouse is on the
-- handle. TONE: the strips' color at rest; HOT: under the mouse.
-- asked: the pieces that have a handle. rects: box -> { left, bottom, width, height, s = its scale on the screen,
-- side = the end its handle stands at ("LEFT", "RIGHT", false: no room, nil: not picked yet) }.
local Grab = { WIDE = 16, OFF = 3, STEP = 4, TALL = 1.25, MOST = 40, REST = 0.7, PAD = 4, AGE = 1, ASK = 0.25, DEPTH = 8,
	CURSOR = "UI_MOVE_CURSOR", TONE = UI.colors.text, HOT = Theme.AccentSolid,
	asked = {}, rects = {}, n = 0, at = -1, show = 0, lit = 0, showTo = 0, litTo = 0, pointing = false }

local grips = {}                                   -- every grip (a piece's bottom right handle)
local byBox = setmetatable({}, { __mode = "k" })    -- box -> its grip
local handles = setmetatable({}, { __mode = "k" })  -- box -> frames given to HUD.Manage
local waiting = setmetatable({}, { __mode = "k" })  -- boxes looked at again when they show
local over, pressed, drag                           -- the handle under the mouse; a press; a drag
local pointed                                       -- the handle that set the cursor
local ghost                                         -- the outline of a size to come (Ghost)
local Follow, Layer, Fit, KeepSize
local driver = CreateFrame("Frame")
-- A scaled box hangs from this by its top left corner while it is dragged, so only its scale changes.
local pin = CreateFrame("Frame", nil, UIParent)
pin:SetSize(1, 1)

-- "size", "shape", "scale", or nil while the handle does nothing.
local function Mode(h)
	local box = h.box
	if box.retired or box.still or box.leader or Act.Busy(box) or not Act.Active(box) then return nil end
	-- A game window that is no piece of the screen (HUD.GripFrame): it scales, or is sized as the game's own corner
	-- sizes it. Locked, its sides are gone.
	-- One that shapes itself (ShySkin's spellbook, which flows): its owner is told how far the handle went.
	if box.loose then
		if h.opts.shape then return "shape" end
		return box.sizes and "size" or "scale"
	end
	if box.foreign then
		if h.opts.shape then return "shape" end
		if h.opts.flow then return "flow" end
		return h.opts.size and HUD.IsSized(box.foreign) and "size" or nil
	end
	-- Its sides are part of it and stay on it: locked, they answer nothing.
	if h.edge and Act.IsLocked(box) then return nil end
	-- The side a box hangs by doesn't move: nothing to drag there.
	if h.edge and h.opts.hung == h.point then return nil end
	if h.opts.shape then return "shape" end
	if h.opts.given and h.opts.given() then return nil end
	-- As tall as the window it is docked beside (`dock.tall`): its top and foot are that window's to move.
	if h.edge and (h.point == "TOP" or h.point == "BOTTOM") and h.opts.flow and HUD.DockTall(box) then return nil end
	-- As wide as the piece it is docked over or under (`dock.wide`): its sides are that piece's to move.
	if h.edge and (h.point == "LEFT" or h.point == "RIGHT") and h.opts.flow and HUD.DockWide(box) then return nil end
	-- A docked flowing window blocks only the edge facing a visible host; corners resize both axes
	-- (undocking when pulled on the host-facing side: HUD.Hold).
	if h.edge and h.opts.flow and box.window and HUD.Docked(box) == FACING[h.point] then
		local host = HUD.HostOf and HUD.HostOf(box)
		local hostFrame = host and (host.foreign or host)
		local vis = hostFrame and hostFrame.IsVisible and hostFrame:IsVisible()
		if vis ~= nil and not issecretvalue(vis) and vis then return nil end
	end
	if h.opts.flow then return "flow" end
	if Act.Scalable(box) and not box.ownSize then return "scale" end
	return nil
end

local function Held(h)
	return drag ~= nil and drag.grip == h
end

-- A handle is dragged (HUD.InHand asks). Second: an outline of the size the piece will take is up. Third: the
-- piece whose handle it is.
function HUD.Sizing()
	return drag ~= nil, ghost ~= nil and ghost:IsShown(), drag and drag.box or nil
end

-- The light comes up and goes down; a gleam crosses as the lock turns.
local Animate = Shy.Clocked("grip: a handle lighting", function(h, elapsed)
	local level, target = h.level, h.target
	if level < target then
		level = math.min(target, level + elapsed / FADE)
	elseif level > target then
		level = max(target, level - elapsed / FADE)
	end
	h.level = level
	h.art:SetAlpha(level)
	if h.flash > 0 then
		h.flash = max(0, h.flash - elapsed / FLASH)
		h.spark:SetAlpha(h.flash)
	end
	if level == target and h.flash == 0 then h:SetScript("OnUpdate", nil) end
end)

local function Fade(h, target)
	h.target = target
	if h.level ~= target or h.flash > 0 then h:SetScript("OnUpdate", Animate) end
end

-- What stands in a corner: the strokes on a piece that can be resized, the padlock on a locked one.
-- A side has its line and nothing else.
local function Dress(h)
	if h.edge then return end
	local locked = Act.IsLocked(h.box)
	Theme.Tint(h.lit, locked and UI.colors.dim or Theme.AccentSolid)
	h.lines:SetShown(not locked and not h.bare)
	h.glow:SetShown(not locked)
	h.lock:SetShown(locked and not h.bare)
end

-- The arrow: a texture kept on the mouse while a handle has the cursor.
local arrow = CreateFrame("Frame", nil, UIParent)
arrow:SetSize(1, 1)
arrow:SetFrameStrata("TOOLTIP")
arrow:SetFrameLevel(9000)
arrow:Hide()
arrow.tex = arrow:CreateTexture(nil, "OVERLAY")
arrow.tex:SetTexture(ARROW)
arrow.tex:SetPoint("CENTER")
arrow.tex:SetSnapToPixelGrid(false)   -- it moves by less than a pixel
arrow.tex:SetTexelSnappingBias(0)

-- (Placed again only when the mouse moved.)
-- On one of the picked piece's holds (`to`) it stands on the border, not the mouse: hung from a corner's mark, and
-- on a side's line as far along it as the mouse is. The piece sized, the engine moves it with the border.
local function OnMouse(self)
	local to = self.to
	if to and not to.edge then return end
	local x, y = GetCursorPosition()
	if x == self.x and y == self.y then return end
	self.x, self.y = x, y
	local ui = UIParent:GetEffectiveScale()
	if to then
		local from, long
		if to.upright then from, long = to:GetBottom(), to:GetHeight() else from, long = to:GetLeft(), to:GetWidth() end
		if not from or not long or issecretvalue(from) or issecretvalue(long) then
			self:SetPoint("CENTER", to.bar, "CENTER")
		elseif to.upright then
			self:SetPoint("CENTER", to, "BOTTOM", 0, max(0, math.min(long, y / ui - from)))
		else
			self:SetPoint("CENTER", to, "LEFT", max(0, math.min(long, x / ui - from)), 0)
		end
		return
	end
	self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / ui, y / ui)
end
arrow:SetScript("OnUpdate", OnMouse)

-- As large as the game draws its own: the size the player chose, or by the screen where the game picks.
local function ShowArrow(h)
	local point = h.point
	local pixels, high = UI.CursorPixels()
	pixels = pixels * ARROW_PART
	local cell = CELLS[#CELLS]
	for _, c in ipairs(CELLS) do
		if c[3] >= pixels * 1.5 then   -- drawn from a larger one where there is one, to turn cleanly
			cell = c
			break
		end
	end
	local side = pixels * UIParent:GetHeight() / high
	local tex = arrow.tex
	tex:SetTexCoord(cell[1] / SHEET_W, (cell[1] + cell[3]) / SHEET_W, cell[2] / SHEET_H, (cell[2] + cell[3]) / SHEET_H)
	tex:SetSize(side, side)
	tex:SetRotation(TURN[point])
	arrow.point = point
	arrow.to = h.hold and h or nil
	arrow.x = nil
	if h.hold and not h.edge then arrow:SetPoint("CENTER", h.bar, "CENTER") end
	OnMouse(arrow)
	arrow:Show()
end

-- While a handle sizes a box, a sheet lies over the box: a see-through dark, and in its middle what the box is
-- now, large, so you watch the box and not the mouse. Scaled, that is its size against its own (100%), with a
-- needle on a track under it: half at the left end, twice at the right, its own size on the notch. Near its own
-- size the drag holds there and the number lights. Flowing, it is its width and height. Shift held, nothing holds.
-- The sheet hangs from the box's corners, so the engine keeps it on the box: only a new number costs anything.
local SHEET = {
	SNAP = 0.03,           -- this close to its own size, it is its own size
	REACH = 5,             -- this near a line of the grid, a flowing box's dragged edge lands on it (as a move's, HUD.lua)
	DARK = 0.45,           -- the dark over the box
	TRACK = 120,           -- the track's length
	GLEAM = 0.35,          -- seconds: the light as it holds at its own size
	LEVEL = HELD - 10,     -- over all the box holds, under the dragged handle
	TYPES = { 44, 32, 22, 15 },   -- the number's sizes: the largest that fits the box
	LOG2 = math.log(2),
	TIMES = " \195\151 ",
}

-- Built the first time a box is sized.
local function Sheet()
	local s = SHEET.frame
	if s then return s end
	s = CreateFrame("Frame", nil, UIParent)
	SHEET.frame = s
	s:SetFrameStrata("TOOLTIP")
	s:SetFrameLevel(SHEET.LEVEL)
	s:Hide()
	s.dark = s:CreateTexture(nil, "BACKGROUND")
	s.dark:SetAllPoints()
	Theme.Paint(s.dark, 0, 0, 0, SHEET.DARK)
	-- Deeper where the number stands, so it reads over a busy window.
	s.pool = s:CreateTexture(nil, "BORDER")
	s.pool:SetTexture(B.GLOW)
	s.pool:SetPoint("CENTER")
	Theme.Tint(s.pool, 0, 0, 0, 0.6)
	s.gleam = s:CreateTexture(nil, "ARTWORK")
	s.gleam:SetTexture(B.GLOW)
	s.gleam:SetBlendMode("ADD")
	s.gleam:SetPoint("CENTER")
	Theme.Tint(s.gleam, Theme.AccentSolid, 0.45)
	s.gleam:SetAlpha(0)
	s.size = UI.Words(s, UI.TitleFont(SHEET.TYPES[1]), UI.colors.text, { justify = "CENTER", wrap = false })
	s.track = s:CreateTexture(nil, "ARTWORK")
	s.track:SetSize(SHEET.TRACK, 1)
	Theme.Paint(s.track, UI.colors.dim, 0.8)
	s.notch = s:CreateTexture(nil, "ARTWORK", nil, 1)
	s.notch:SetSize(1, 7)
	s.notch:SetPoint("CENTER", s.track, "CENTER")
	s.needle = s:CreateTexture(nil, "OVERLAY")
	s.needle:SetSize(3, 13)
	s.hint = UI.Words(s, UI.TitleFont(UI.TYPE.body), UI.colors.dim, { justify = "CENTER", wrap = false })
	s.lit = 0
	s.fade = Shy.Clocked("grip: the size sheet gleaming", function(self, elapsed)
		self.lit = max(0, self.lit - elapsed / SHEET.GLEAM)
		self.gleam:SetAlpha(self.lit)
		if self.lit == 0 then self:SetScript("OnUpdate", nil) end
	end)
	return s
end

-- What Shift does, said under the number where there is room.
local function SayFree(free)
	local s = SHEET.frame
	if not s or s.free == free then return end
	s.free = free
	s.hint:SetText(free and "Any size" or "Hold Shift for any size")
	Theme.Ink(s.hint, free and Theme.AccentSolid or UI.colors.dim)
end

-- The sheet at `ratio` of the box's own size. Asked only when the size changed.
local function SayScale(ratio)
	local s = Sheet()
	local percent = floor(ratio * 100 + 0.5)
	if s.said ~= percent then
		s.said = percent
		s.size:SetText(percent .. "%")
		if s.chip then HUD.SaySize(s.chip, percent .. "% of its size") end
	end
	local way = math.log(ratio) / SHEET.LOG2
	s.needle:SetPoint("CENTER", s.track, "CENTER", max(-1, math.min(1, way)) * SHEET.TRACK / 2, 0)
	local at = abs(ratio - 1) < 0.0005
	if s.at == at then return end
	s.at = at
	local ink = at and Theme.AccentSolid or UI.colors.text
	Theme.Ink(s.size, ink)
	Theme.Paint(s.needle, ink)
	Theme.Paint(s.notch, at and Theme.AccentSolid or UI.colors.dim)
	if at and s:IsShown() then
		s.lit = 1
		s.gleam:SetAlpha(1)
		s:SetScript("OnUpdate", s.fade)
	end
end

-- A flowing box: its width and height, in its own units.
-- (Its words are made only when a whole number of them changed.)
local function SaySize(width, height)
	local s = Sheet()
	width, height = floor(width + 0.5), floor(height + 0.5)
	if s.wide == width and s.tall == height then return end
	s.wide, s.tall = width, height
	s.size:SetText(width .. SHEET.TIMES .. height)
	if s.chip then HUD.SaySize(s.chip, width .. " wide, " .. height .. " tall") end
end

-- Over the frame the handle stands on, its number as large as the box allows. `scaled`: with the track.
local function ShowSheet(h, scaled)
	local s = Sheet()
	local region = h.region or h.on or h.box
	s:ClearAllPoints()
	s:SetPoint("TOPLEFT", region, "TOPLEFT")
	s:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
	local _, _, width, height = Act.Rect(h.box)
	width, height = width or 200, height or 100
	local letters = scaled and 4 or 11
	local size = SHEET.TYPES[#SHEET.TYPES]
	for _, each in ipairs(SHEET.TYPES) do
		if each <= height * 0.36 and each * letters * 0.58 <= width * 0.85 then
			size = each
			break
		end
	end
	if s.type ~= size then
		s.type = size
		s.size:SetFontObject(UI.TitleFont(size))
	end
	local track = scaled and height >= size * 2.4 and width >= SHEET.TRACK + 24
	local hint = height >= size * 3.2 and width >= 150
	s.track:SetShown(track)
	s.notch:SetShown(track)
	s.needle:SetShown(track)
	s.hint:SetShown(hint)
	-- The number, its track and its words stand as one group in the box's middle.
	s.size:ClearAllPoints()
	s.size:SetPoint("CENTER", s, "CENTER", 0, (track and 10 or 0) + (hint and 9 or 0))
	s.track:ClearAllPoints()
	s.track:SetPoint("TOP", s.size, "BOTTOM", 0, -size * 0.3)
	s.hint:ClearAllPoints()
	s.hint:SetPoint("TOP", track and s.track or s.size, "BOTTOM", 0, track and -12 or -6)
	s.pool:SetSize(size * 5, size * 3)
	s.gleam:SetSize(size * 4, size * 2.2)
	s.said, s.at, s.free, s.wide, s.tall = nil, nil, nil, nil, nil
	Theme.Ink(s.size, UI.colors.text)
	SayFree(IsShiftKeyDown())
	-- In Edit Mode a piece's size is said on the chip over it (HUD.SaySize): nothing lies on the piece.
	s.chip = HUD.SaySize and HUD.SaySize(h.box, "") and h.box or nil
	s:SetShown(s.chip == nil)
	return s
end

local function HideSheet()
	local s = SHEET.frame
	if not s then return end
	if s.chip then
		HUD.SaySize(s.chip, nil)
		s.chip = nil
	end
	s:Hide()
	s:SetScript("OnUpdate", nil)
	s.lit = 0
	s.gleam:SetAlpha(0)
end

-- While a handle is dragged the mouse can outrun it. This lies under the mouse everywhere else, taking
-- no clicks, so neither the world nor another frame puts a cursor of its own back.
local catcher = CreateFrame("Frame", nil, UIParent)
catcher:SetAllPoints(UIParent)
catcher:SetFrameStrata("TOOLTIP")
catcher:SetFrameLevel(HELD - 1)
catcher:EnableMouse(true)
catcher:SetMouseClickEnabled(false)
catcher:Hide()
catcher:SetScript("OnEnter", function()
	if pointed then SetCursor(BLANK) end
end)
catcher:SetScript("OnUpdate", function(self)
	if not drag then self:Hide() end
end)

local function Point(h, on)
	if on then
		pointed = h
		arrow.hid = SetCursor(BLANK)
		ShowArrow(h)
	elseif pointed == h then
		pointed = nil
		arrow:Hide()
		SetCursor(nil)
		ResetCursor()
		-- (The mouse went from this handle onto the drag handle, which set its cursor before this ran.)
		if Grab.pointing then SetCursor(Grab.CURSOR) end
	end
end

-- The handle whose cursor is drawn now, how far it is turned and the arrow's frame, or nil: the game's own cursor.
function HUD.GripCursor()
	if not arrow:IsShown() then return nil end
	return arrow.point, TURN[arrow.point], arrow
end

-- A side turns no lock.
local function Say(h)
	local box, locked = h.box, Act.IsLocked(h.box)
	local title = box.title
	if type(title) == "function" then title = title() end
	-- A game window that is no piece of the screen has no menu of ours.
	local more = not box.loose and { "right", "Options" } or nil
	-- (What the drag does may differ by where the piece stands: a function says it as it is asked.)
	local tip = h.opts.tip
	if type(tip) == "function" then tip = tip() end
	if h.edge then
		UI.Tip(h, title or "", tip or "Drag to resize.", { side = "CURSOR", hints = more and { more } or nil })
		return
	end
	-- (Held by the screen's lock, it says where that is opened.)
	local why = locked and LOCKED or nil
	UI.Tip(h, title or "", why or tip or "Drag to resize.", { hints = more and { more } or nil })
end

-- A corner moves the two sides that meet in it, so they light with it: each side's border, whole.
local SIDES = {
	BOTTOMRIGHT = { "BOTTOM", "RIGHT" }, BOTTOMLEFT = { "BOTTOM", "LEFT" },
	TOPLEFT = { "TOP", "LEFT" }, TOPRIGHT = { "TOP", "RIGHT" },
}
local ENDS = {
	LEFT = { "TOPLEFT", "BOTTOMLEFT" }, RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" },
	TOP = { "TOPLEFT", "TOPRIGHT" }, BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" },
}

-- Under the mouse or held, on a piece that allows it.
local function Lit(h)
	return (over == h or Held(h)) and Mode(h) ~= nil
end

-- The handle's look. A side is lit by a corner at either end as well, unless the piece is locked.
local function Glow(h)
	local lit = Lit(h)
	if not lit and h.edge and not Act.IsLocked(h.box) then
		local g = byBox[h.box]
		for _, point in ipairs(ENDS[h.point]) do
			local corner = g and g.at[point]
			if corner and Lit(corner) then lit = true end
		end
	end
	if lit then Dress(h) end
	Fade(h, lit and 1 or 0)
end

-- The handle's look and the cursor, from where the mouse is and what the piece allows.
local function Refresh(h)
	-- (One of the picked piece's holds: its mark lights.)
	if h.hold then
		HOLD.Light(h)
		if not drag then Point(h, h.lit) end
		return
	end
	Glow(h)
	if not h.edge then
		local g = byBox[h.box]
		for _, point in ipairs(SIDES[h.point]) do
			local side = g and g.at[point]
			if side then Glow(side) end
		end
	end
	if not drag then Point(h, Lit(h) and not Act.IsLocked(h.box)) end
end

local function Enter(h)
	-- (The mouse carries something else: no handle offers itself as it passes.)
	if not drag and HUD.InHand() then return end
	over = h
	Refresh(h)
	if h.hold or not Mode(h) then return end
	local rest = {}
	h.rest = rest
	C_Timer.After(REST, function()
		if h.rest == rest and over == h and not drag and not pressed then Say(h) end
	end)
end

local function Leave(h)
	if over == h then over = nil end
	h.rest = nil
	UI.TipHide(h)
	Refresh(h)
end

-- Units a pixel on the screen (UIParent's).
local function Pixel()
	local per = UI.Per(UIParent)
	return per and 1 / per or 1
end

-- Where a moving edge at `edge` lands, as a move's do: on a line of `lines` within reach (HUD.EdgeLines: the screen's
-- edges and middle, other pieces' edges, on them or a seam off), else a grid line near it (grid: step and origin),
-- else its nearest pixel. Shift (free): its nearest pixel. `whole`: a size kept in whole units (a game frame's), left
-- where it is when nothing is near. `firm`: only the edges of real things, no grid or screen's middle. `side`: which
-- edge of the piece it is. The line it landed on is kept for the next step (drag.onX, onY), and where it began counts
-- until it is pulled clear of it (drag.leftX, leftY). Returns where, the guide lit for it (nil: none), and the border
-- it meets (HUD.EdgeSnap).
local ON = { LEFT = "onX", RIGHT = "onX", TOP = "onY", BOTTOM = "onY" }
local BEGAN = { LEFT = "leftX", RIGHT = "leftX", TOP = "leftY", BOTTOM = "leftY" }
local function Land(edge, lines, step, origin, free, whole, firm, side)
	local on, began = ON[side], BEGAN[side]
	if free then
		drag[on] = nil
	else
		local left = drag[began]
		if left and abs(edge - left) >= HUD.FEEL.rejoin then
			left = nil
			drag[began] = nil
		end
		local at, guide, meets = HUD.EdgeSnap(lines, edge, firm, drag[on], left, side)
		drag[on] = at
		if at then return at, guide, meets end
		if step and not firm then
			local line = origin + floor((edge - origin) / step + 0.5) * step
			if abs(line - edge) < SHEET.REACH then return line, line end
		end
	end
	if whole then return edge, nil end
	-- (Only a drag asks: the pixel is taken once for it.)
	local px = drag.px
	if not px then
		px = Pixel()
		drag.px = px
	end
	return floor(edge / px + 0.5) * px, nil
end

-- Reusable scratch tables for handle presses and drags (avoids per-drag table allocations).
local SCRATCH = { drag = {}, press = {}, rect = {}, frame = {}, face = {}, at = {}, least = {}, most = {}, edges = {} }

local function Start(h, mode, x, y)
	local point = h.point
	local d = wipe(SCRATCH.drag)
	d.grip, d.box, d.mode, d.point, d.x, d.y = h, h.box, mode, point, x, y
	d.byLeft = point:find("LEFT", 1, true) ~= nil
	d.byRight = point:find("RIGHT", 1, true) ~= nil
	d.byTop = point:find("TOP", 1, true) ~= nil
	d.byBottom = point:find("BOTTOM", 1, true) ~= nil
	drag = d
	Act.Hand.Fresh()
	return drag
end

-- What a dragged edge may land on: the lines of the screen and of the other pieces (HUD.EdgeLines), then the grid's
-- step and its origin across and up where it snaps. Taken once a drag, the first time they are asked for. None of
-- it while nothing pulls (`free`).
local function Lands(free)
	if free then return HOLD.NONE end
	local lines = drag.lines
	if not lines then
		lines = HUD.EdgeLines(drag.box, drag.holds, true, SCRATCH.edges)
		drag.lines = lines
		local grid = Shy.Grid
		if grid and grid.Snaps() then drag.step, drag.gridX, drag.gridY = grid.Lines() end
	end
	return lines, drag.step, drag.gridX, drag.gridY
end

-- The guides for the lines the edges landed on, and the border one meets: told only as they change.
local function Guide(x, y, meets)
	if drag.litX == x and drag.litY == y and drag.litAt == meets then return end
	drag.litX, drag.litY, drag.litAt = x, y, meets
	HUD.ShowGuides(x, y, meets)
end

-- A game frame sized by its handle: where its edges stand with the mouse at x, y. The edges the handle moves go as
-- far as the mouse went and land as a move's do, by its face (the panel drawn round it, as a move snaps). Never
-- past the least or most size the game gives the frame. Returns the frame's left, bottom, width and height there
-- (UIParent units) and the guides lit.
local function SizeAt(x, y, free)
	local k, ui = drag.k, drag.ui
	local dx, dy = (x - drag.x) / ui, (y - drag.y) / ui
	local fl, fb, fw, fh = unpack(drag.frame)
	local al, ab, aw, ah = unpack(drag.face)
	local lines, step, gx, gy = Lands(free)
	-- (How far the face reaches past the frame on each side.)
	local inL, inB, inR, inT = fl - al, fb - ab, (al + aw) - (fl + fw), (ab + ah) - (fb + fh)
	local l, b, r, t = fl, fb, fl + fw, fb + fh
	local least, most = drag.least, drag.most
	local lineX, lineY, meetX, meetY
	if drag.byLeft then
		local at
		at, lineX, meetX = Land(al + dx, lines.x, step, gx, free, false, false, "LEFT")
		l = math.min(max(at + inL, r - most[1] * k), r - least[1] * k)
		if l ~= at + inL then lineX = nil end
	elseif drag.byRight then
		local at
		at, lineX, meetX = Land(al + aw + dx, lines.x, step, gx, free, false, false, "RIGHT")
		r = max(math.min(at - inR, l + most[1] * k), l + least[1] * k)
		if r ~= at - inR then lineX = nil end
	end
	if drag.byBottom then
		local at
		at, lineY, meetY = Land(ab + dy, lines.y, step, gy, free, false, false, "BOTTOM")
		b = math.min(max(at + inB, t - most[2] * k), t - least[2] * k)
		if b ~= at + inB then lineY = nil end
	elseif drag.byTop then
		local at
		at, lineY, meetY = Land(ab + ah + dy, lines.y, step, gy, free, false, false, "TOP")
		t = max(math.min(at - inT, b + most[2] * k), b + least[2] * k)
		if t ~= at - inT then lineY = nil end
	end
	return l, b, r - l, t - b, lineX, lineY, lineX and meetX or lineY and meetY or nil
end

-- The mouse moved: the frame takes that size at once, what the handle doesn't move held where it was, its guides lit.
-- (Nothing is done while the size is the same as the last frame's.)
local function StepSize(x, y)
	SayFree(IsShiftKeyDown())
	local l, b, w, h, lineX, lineY, meets = SizeAt(x, y, HUD.Free())
	Guide(lineX, lineY, meets)
	drag.landedX, drag.landedY = lineX ~= nil, lineY ~= nil
	local at = drag.at
	if at[1] and abs(at[1] - l) < 0.001 and abs(at[2] - b) < 0.001 and abs(at[3] - w) < 0.001 and abs(at[4] - h) < 0.001 then return end
	at[1], at[2], at[3], at[4] = l, b, w, h
	local box, k = drag.box, drag.k
	-- (Its own size, not one the game gave it: HUD.Sized leaves it be.)
	box.applying = true
	box.foreign:SetSize(w / k, h / k)
	box.applying = false
	Act.Place(box, l, b)
	SaySize(w / k, h / k)
	if box.loose then return end
	-- (What is docked to it goes along: a bar under it is as wide as it at every step.)
	if box.handSized then HUD.Apply(box) end
	Shy:Fire("SHY_HUD_SIZING", box)
end

-- A game frame: sized by its handle as a box of ours flows, live, its moving edges landing on lines as the mouse goes
-- (SizeAt). The game's own corner (Edit Mode's) sizes it by the engine: it lands nowhere.
local function BeginSize(h, x, y)
	local box = h.box
	local frame = box.foreign
	local fl, fb, fw, fh = Act.Rect(frame)
	local al, ab, aw, ah = Act.Rect(Act.Face(box))
	if not (fl and al) or fw <= 0 or fh <= 0 then return end
	-- The least and most the game lets it be (its own units), as its own corner would.
	local minW, minH, maxW, maxH = frame:GetResizeBounds()
	local wide, tall = UIParent:GetWidth(), UIParent:GetHeight()
	Start(h, "size", x, y)
	local df, da, dat, dl, dm = SCRATCH.frame, SCRATCH.face, SCRATCH.at, SCRATCH.least, SCRATCH.most
	df[1], df[2], df[3], df[4] = fl, fb, fw, fh
	da[1], da[2], da[3], da[4] = al, ab, aw, ah
	dat[1], dat[2], dat[3], dat[4] = nil, nil, nil, nil
	dl[1], dl[2] = max(1, minW or 0), max(1, minH or 0)
	dm[1], dm[2] = (maxW and maxW > 0) and maxW or wide, (maxH and maxH > 0) and maxH or tall
	drag.frame, drag.face, drag.at, drag.least, drag.most = df, da, dat, dl, dm
	drag.leftX, drag.leftY = drag.byLeft and al or al + aw, drag.byBottom and ab or ab + ah
	drag.ui = UIParent:GetEffectiveScale()
	drag.k = frame:GetEffectiveScale() / drag.ui
	HUD.Hush()
	ShowSheet(h, false)
	SaySize(fw / drag.k, fh / drag.k)
	if box.loose then
		if h.opts.held then h.opts.held(frame, true) end
	else
		box.handSized = true   -- (HUD.Apply leaves it be until it is let go)
		Shy:Fire("SHY_HUD_MOVING", box)
	end
end

local function EndSize()
	-- (The last step is always taken, though the mouse rested: whatever sized the frame since, it ends at yours.)
	drag.at[1] = nil
	StepSize(GetCursorPosition())
	local box, point = drag.box, drag.point
	box.handSized = nil
	local frame = box.foreign
	HUD.ShowGuides(nil, nil)
	local left, bottom, width, height = Act.Rect(box)
	-- A game window that is no piece of the screen: it stands where its edges went, for its owner to keep.
	if box.loose then
		local opts = drag.grip.opts
		if opts.held then opts.held(frame, false) end
		if opts.kept then opts.kept(frame) end
		return
	end
	if not left then
		Act.Moved(box)
		return
	end
	KeepSize(box, left, bottom, width, height, point, drag.landedX, drag.landedY)
end

-- A game frame sized by its handle keeps the width and height it stands at (left, bottom, width, height: its rect on
-- the screen), held by the edges a handle at `point` doesn't move. Kept in whole units, but an edge that landed on a
-- line stays on it (landedX: its side did, landedY: its top or foot).
function KeepSize(box, left, bottom, width, height, point, landedX, landedY)
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local w = landedX and width / s or floor(width / s + 0.5)
	local h = landedY and height / s or floor(height / s + 0.5)
	if box.tallAs then
		-- Its height is its owner's (HUD.Tall): the one dragged to is told and never kept. A width dragged is kept
		-- as ever, beside the height the frame keeps without its owner's.
		local keptW, keptH = HUD.KeptSize(box)
		if keptW and abs(w - keptW) > 0.5 then
			local saved = Act.Keep(box)
			saved.w, saved.h = w, saved.h or keptH
		end
		Shy:Fire("SHY_HUD_TALL", box, h)
	else
		local saved = Act.Keep(box)
		saved.w, saved.h = w, h
	end
	-- The drag anchored the frame anew. Back on its own anchors at the new size; where those don't
	-- leave the edges the drag never moved where they were, it is kept there as a place the player set.
	box.placed = true
	HUD.Apply(box)
	local nowLeft, nowBottom, nowWidth, nowHeight = Act.Rect(box)
	if not nowLeft then
		Act.Place(box, left, bottom)
		Act.Remember(box)
		return
	end
	-- Dragged by its left, the right edge stays; by its top, the foot; otherwise the left edge and the top.
	local wantLeft = point:find("LEFT", 1, true) and (left + width - nowWidth) or left
	local wantBottom = point:find("TOP", 1, true) and bottom or (bottom + height - nowHeight)
	if Act.Docked(box) then
		-- (Docked, it keeps how far along its host's side it stands. That is measured anew from the edge that was
		-- held still: kept as it was, the piece would jump by as much as it was sized.)
		local faces = Act.Facing(box)
		local beside = faces == "LEFT" or faces == "RIGHT"
		local fl, fb, fw, fh = Act.Rect(Act.Face(box))
		if fl and abs(beside and nowBottom - wantBottom or nowLeft - wantLeft) > 0.75 then
			Act.HoldDocked(box, fl + wantLeft - nowLeft, fb + wantBottom - nowBottom, fw, fh,
				point:find("LEFT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil, true)
		end
		Act.Moved(box)
		return
	end
	if abs(nowLeft - wantLeft) > 0.75 or abs(nowBottom - wantBottom) > 0.75 then
		Act.Place(box, wantLeft, wantBottom)
		Act.Remember(box)
	else
		Act.Moved(box)
	end
end

-- Where a point lies on a piece: 0 to 1 across, 0 to 1 up.
local function Share(point)
	local across = point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and 1 or 0.5
	local up = point:find("BOTTOM", 1, true) and 0 or point:find("TOP", 1, true) and 1 or 0.5
	return across, up
end

-- A box of ours: hung from the pin by the corner opposite the handle, its scale follows the mouse away
-- from there, along its diagonal from a corner and straight out from a side.
local function BeginScale(h, x, y)
	local box, point = h.box, h.point
	local left, bottom, width, height = Act.Rect(box)
	if not left or width <= 0 or height <= 0 then return end
	local ui = UIParent:GetEffectiveScale()
	-- Dragged by its left, the right edge stays; by its top, the foot; otherwise the left edge and the top.
	-- A box hung from another piece by one of its points (opts.hung) scales about that point instead.
	local byLeft, byTop = point:find("LEFT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil
	local to = h.opts.hung or ((byTop and "BOTTOM" or "TOP") .. (byLeft and "RIGHT" or "LEFT"))
	local fx, fy = Share(to)
	local px, py = Share(point)
	local ax, ay = left + fx * width, bottom + fy * height
	local ux, uy = (px - fx) * width, (py - fy) * height
	if point == "LEFT" or point == "RIGHT" then
		uy = 0
	elseif point == "TOP" or point == "BOTTOM" then
		ux = 0
	end
	local span = sqrt(ux * ux + uy * uy)
	if span < 1 then return end
	ux, uy = ux / span, uy / span
	local reach = (x / ui - ax) * ux + (y / ui - ay) * uy
	if reach < 1 then reach = span end
	-- (wide, tall: its size on the screen at `from`; across, up: how far its moving edges stand from the point it
	-- scales about, in those sizes. 0: that way doesn't move.)
	Start(h, "scale", x, y)
	drag.ui, drag.ax, drag.ay, drag.ux, drag.uy = ui, ax, ay, ux, uy
	drag.reach, drag.from, drag.base, drag.wide, drag.tall = reach, box:GetScale(), Act.Base(box), width, height
	drag.across, drag.up = ux ~= 0 and px - fx or 0, uy ~= 0 and py - fy or 0
	drag.leftX, drag.leftY = ax + drag.across * width, ay + drag.up * height
	if box.loose then
		-- Its owner puts it back whenever it is anchored: told to let it be, and its anchors kept to go back to.
		drag.points = {}
		for i = 1, box:GetNumPoints() do drag.points[i] = { box:GetPoint(i) } end
		if h.opts.held then h.opts.held(box.foreign, true) end
	end
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ax, ay)
	HUD.Attach(box, pin, to, "CENTER", 0, 0)
	HUD.Hush()
	ShowSheet(h, true)
	SayScale(drag.from / drag.base)
	if not box.loose then Shy:Fire("SHY_HUD_MOVING", box) end
end

-- One way of a scaled box (across or up): the scale that lands its moving edge on a line near it, how far off that
-- is, and the line's guide. The edge stands `span` from `from` at the scale the drag began at. Nil: nothing near.
local function ScaleTry(scale, from, span, list, step, origin, side)
	if span == 0 then return nil end
	local edge = from + span * scale / drag.from
	local at, guide, meets = Land(edge, list, step, origin, false, true, false, side)
	if not guide then return nil end
	return drag.from * (at - from) / span, abs(at - edge), guide, meets
end

-- The scale that lands the edges a handle moves as a move's do (Land): the nearer of the two ways onto its line, lit
-- as a move's is. Returns the scale, the guides (nil: none near) and the border it meets.
local function ScaleLand(scale)
	local lines, step, gx, gy = Lands(false)
	local best, off, lineX, meets = ScaleTry(scale, drag.ax, drag.across * drag.wide, lines.x, step, gx, drag.across < 0 and "LEFT" or "RIGHT")
	local up, offUp, lineY, meetY = ScaleTry(scale, drag.ay, drag.up * drag.tall, lines.y, step, gy, drag.up < 0 and "BOTTOM" or "TOP")
	if up and (not best or offUp < off) then
		best, lineX, meets = up, nil, meetY
	else
		lineY = nil
	end
	if not best or best <= 0 then return scale, nil, nil end
	return floor(best * 1e6 + 0.5) / 1e6, lineX, lineY, meets   -- (on the line to a hair: no float dust)
end

-- In thousandths: a window follows the mouse by less than a pixel. Near its own size it holds there; else its moving
-- edges land on what they come near.
local function StepScale(x, y)
	local along = (x / drag.ui - drag.ax) * drag.ux + (y / drag.ui - drag.ay) * drag.uy
	local scale, base = drag.from * max(along, 0) / drag.reach, drag.base
	local free = HUD.Free()
	SayFree(free)
	local lineX, lineY, meets
	if not free and abs(scale / base - 1) < SHEET.SNAP then
		scale = base
	elseif not free then
		scale, lineX, lineY, meets = ScaleLand(scale)
	end
	Guide(lineX, lineY, meets)
	if not (lineX or lineY) then scale = floor(scale * 1000 + 0.5) / 1000 end
	if scale ~= drag.asked then
		drag.asked = scale
		drag.now = Act.Rescale(drag.box, scale, true)
		SayScale(drag.now / base)
	end
end

-- A game window that is no piece of the screen: left on the screen by its bottom left corner at its new
-- size for its owner to keep, or back on the anchors it had when nothing came of the drag.
local function EndLoose(box, changed)
	local opts = drag.grip.opts
	local left, bottom = Act.Rect(box)
	local kept = changed and left ~= nil
	if kept then
		Act.Place(box, left, bottom)
	else
		Act.Rescale(box, drag.from)
		box:ClearAllPoints()
		for _, point in ipairs(drag.points) do box:SetPoint(unpack(point)) end
	end
	if opts.held then opts.held(box.foreign, false) end
	if kept and opts.kept then opts.kept(box.foreign) end
end

local function EndScale()
	local box = drag.box
	local changed = drag.now ~= nil and abs(drag.now - drag.from) > 0.001
	-- (Its steps told nobody: the scale it was let go at is told once.)
	if drag.now ~= nil then Shy:Fire("SHY_HUD_SCALED", box) end
	if box.loose then
		EndLoose(box, changed)
		return
	end
	local left, bottom = Act.Rect(box)
	-- A box another piece carries (a deck's) keeps its place there: only its size is kept.
	local carried = (box.carried or box.docked) and not HUD.IsPlaced(box)
	if not changed then
		HUD.Apply(box)   -- off the pin, where it was
		Act.Moved(box)
	elseif carried or not left then
		Act.Keep(box).scale = box:GetScale()
		HUD.Apply(box)
		Shy:Fire("SHY_HUD_RESIZED", box)
		Act.Moved(box)
	else
		Act.Place(box, left, bottom)
		Act.Remember(box)
	end
end

-- A box that shapes itself: its owner is told how far the corner has been dragged from where it was
-- pressed, right and down in the box's own units, and makes of that what it will.
-- How much wider and taller the handle asks the box to be: a left handle dragged left asks for wider,
-- a top one dragged up for taller. A side moves one way only, so the other is nil.
-- (x, y: the mouse. drag.es: the box's scale on the screen, which such a drag never changes.)
local function Travel(x, y)
	local s = drag.es
	local dx, dy = (x - drag.x) / s, (drag.y - y) / s
	local wider = (drag.byRight and dx) or (drag.byLeft and -dx) or nil
	local taller = (drag.byBottom and dy) or (drag.byTop and -dy) or nil
	return wider, taller
end

-- The outline of the size a piece will take as it is let go (a shape that returns one): the seat's make, a wash of
-- your color in a bright edge, over the piece. What lies opposite the handle stays where the region stood.
-- None for the piece picked in Edit Mode: its border is its one rectangle, at the size it has.
local function Ghost(width, height)
	local at = drag.at
	if not (width and height and at) or drag.grip.hold then
		if ghost then ghost:Hide() end
		return
	end
	if not ghost then
		ghost = CreateFrame("Frame", nil, UIParent)
		ghost:SetFrameStrata("DIALOG")
		UI.Skin(ghost, function()
			local r, g, b = Theme.Accent()
			return r, g, b, 0.14
		end, UI.colors.hot)
	end
	local point = drag.point
	local left = point:find("LEFT", 1, true) and at[1] + at[3] - width or at[1]
	local bottom = point:find("TOP", 1, true) and at[2] or at[2] + at[4] - height
	ghost:ClearAllPoints()
	ghost:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
	ghost:SetSize(max(1, width), max(1, height))
	ghost:Show()
end

local function BeginShape(h, x, y)
	Start(h, "shape", x, y)
	drag.shape, drag.es = h.opts.shape, h.box:GetEffectiveScale()
	local region = h.on or (h.opts.over and h.opts.over()) or h.box
	local left, bottom, width, height = Act.Rect(region)
	if left then
		local dat = SCRATCH.at
		dat[1], dat[2], dat[3], dat[4] = left, bottom, width, height
		drag.at = dat
	end
	HUD.Hush()
	Shy:Fire("SHY_HUD_MOVING", h.box)
	-- (A side asks one way: the other is nil.)
	Ghost(drag.shape((drag.byLeft or drag.byRight) and 0 or nil, (drag.byTop or drag.byBottom) and 0 or nil, "start", h.point))
end

local function StepShape(x, y)
	local wider, taller = Travel(x, y)
	if wider == drag.wider and taller == drag.taller then return end
	drag.wider, drag.taller = wider, taller
	Ghost(drag.shape(wider, taller, "drag", drag.point))
end

local function EndShape()
	local wider, taller = Travel(GetCursorPosition())
	if ghost then ghost:Hide() end
	drag.shape(wider, taller, "stop", drag.point)
	Act.Moved(drag.box)
end

-- The corner a box's home holds it by ("TOPRIGHT"), nil with no single one to go by.
local function HomePoint(box)
	local home = box.foreign and (box.given or (box.home and #box.home == 1 and box.home[1])) or box.defaultPoint
	local at = type(home) == "table" and home[1]
	return type(at) == "string" and at or nil
end

-- Where that corner stands on the screen now. Sized with it where it was, a box at its home stays at home (what
-- goes by its home, docked under it, follows it still), rather than becoming one you placed: let go, nothing moves.
local function HomeCorner(box)
	local at = HomePoint(box)
	if not at then return nil end
	local l, b, w, h = Act.Rect(box)
	if not l then return nil end
	local x = (at:find("LEFT", 1, true) and l) or (at:find("RIGHT", 1, true) and l + w) or l + w / 2
	local y = (at:find("BOTTOM", 1, true) and b) or (at:find("TOP", 1, true) and b + h) or b + h / 2
	return x, y
end

local function Stayed(box, x, y)
	local nowX, nowY = HomeCorner(box)
	return nowX ~= nil and abs(nowX - x) < 0.5 and abs(nowY - y) < 0.5
end

-- The edges of a box that a handle at `point` doesn't move, held where they are now while the box is
-- resized: hold() after each new size, hold(true) after the last, which keeps the box's place. Second, the point it
-- holds ("TOPRIGHT"): a host at its home holds its home's, whichever handle; one held by its middle across, that
-- edge's middle ("BOTTOM"). Third, true where it is held by its middle across (HUD.HeldBy with no side: HUD.lua): both
-- its sides move, each half as far as it grows.
function HUD.Hold(box, point, region)
	-- A host at its home (pieces dock to it: the map's panel) grows away from the corner its home holds it by,
	-- whichever handle, as a docked window grows away from its host: it stays at home, what docks to it with it. (Docked
	-- itself, it grows as a docked window does.)
	local own = not box.docked and not Act.Docked(box) and not HUD.IsPlaced(box)
	local by = own and box.heldBy or nil
	local home = not by and box.host and own and HomePoint(box) or nil
	local at = by or home
	-- (Held by `region` where given, the part the eye sees of a frame laid out round another: the frame is moved. Not a
	-- host at its home: that is held by its home's corner itself. The game lays the frame out round its panel, so the
	-- two can drift apart as it grows. Chasing the panel moved the frame off its home, and the drop kept that as a place.)
	local seen = (not home and region) or box
	local left, bottom, width, height = Act.Rect(seen)
	local byLeft, byTop = point:find("LEFT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil
	local mid = by ~= nil and not (by:find("LEFT", 1, true) or by:find("RIGHT", 1, true))
	if at and (at:find("LEFT", 1, true) or at:find("RIGHT", 1, true)) then byLeft = at:find("RIGHT", 1, true) ~= nil end
	if at and (at:find("TOP", 1, true) or at:find("BOTTOM", 1, true)) then byTop = at:find("BOTTOM", 1, true) ~= nil end
	-- (Moved, it stands by the corner the handle doesn't move: a game frame sizing itself round its children grows
	-- toward the mouse, never back against what is held. Held by its middle, by that edge's middle: the point its home
	-- hangs it by, so let go it is already there.)
	local holds = (byTop and "BOTTOM" or "TOP") .. (mid and "" or byLeft and "RIGHT" or "LEFT")
	-- Docked, a handle on the edge facing its host pulls it off the host so it stands free from there.
	local facing = not box.docked and Act.Facing(box)
	if facing and point:find(facing, 1, true) then
		Act.Undock(box)
		left, bottom, width, height = Act.Rect(seen)
	end
	local homeX, homeY = HomeCorner(box)
	-- (Once it stands by the corner it holds, the engine keeps that corner where it is as the size changes: a step
	-- only asks whether it still stands so.)
	local byCorner = false
	return function(done)
		-- A box a deck holds (HUD.SetDocked) is seated by the deck, by its foot. The side the handle doesn't move stays
		-- all the same, as a free box's does: the deck moves by as much as it drifted (its hold). With none, nothing
		-- is held.
		if box.docked then
			local carry = box.dockedHold
			local nowLeft, nowBottom, nowWidth, nowHeight = Act.Rect(seen)
			if carry and left and nowLeft then
				local dx = (byLeft and (left + width - nowWidth) or left) - nowLeft
				local dy = (byTop and bottom or (bottom + height - nowHeight)) - nowBottom
				carry(box, dx, dy, done)
			end
			return
		end
		-- A window docked beside another keeps to its side and grows away from it. Along that side the edge the handle
		-- doesn't move stays where it is, as a free box's does.
		if Act.Docked(box) then
			local _, _, nowWidth, nowHeight = Act.Rect(seen)
			if left and nowWidth then
				Act.HoldDocked(box, byLeft and (left + width - nowWidth) or left, byTop and bottom or (bottom + height - nowHeight),
					nowWidth, nowHeight, byLeft, byTop, done)
			else
				HUD.Apply(box)
			end
			return
		end
		if not (byCorner and box:GetPoint(1) == holds) then
			byCorner = false
			local nowLeft, nowBottom, nowWidth, nowHeight = Act.Rect(seen)
			if left and nowLeft then
				-- Dragged by its left, the right edge stays; by its top, the foot; otherwise the left edge and the top.
				local wantLeft = byLeft and (left + width - nowWidth) or left
				if mid then wantLeft = left + (width - nowWidth) / 2 end
				local wantBottom = byTop and bottom or (bottom + height - nowHeight)
				if abs(nowLeft - wantLeft) > 0.01 or abs(nowBottom - wantBottom) > 0.01 then
					local bl, bb = Act.Rect(box)
					if bl then
						Act.Place(box, bl + wantLeft - nowLeft, bb + wantBottom - nowBottom, holds)
						-- (Not held by its middle, and the box is what is seen: that corner stays put from here.)
						byCorner = not mid and seen == box
					end
				else
					byCorner = not mid and seen == box and box:GetPoint(1) == holds
				end
			end
		end
		if not done then return end
		if by then
			-- (Its home moved to where it stands: let go, it stays put, at any size.)
			HUD.KeepHeld(box)
			HUD.Apply(box)
		elseif box.hang and not byLeft and not byTop then
			HUD.Apply(box)   -- its top left corner never moved: back on its own anchor
		elseif home or (homeX and not HUD.IsPlaced(box) and Stayed(box, homeX, homeY)) then
			HUD.Apply(box)   -- a host at home, or its home's corner never moved: still at home
		else
			Act.Remember(box)
		end
	end, holds, mid
end

-- A box that flows: the grip itself gives it the width and height the handle asks for, between its
-- least and its most, holds what lies opposite still and keeps the size (the box's entry, as w and h,
-- where a sized game frame's is kept, so the menu's "Reset size" gives it up). The owner only lays
-- the inside out, and not even that where its children hang from the box's edges.
-- A window with a body (UI.Body) is its body and its look's clearance round it: the sizes it is made at, kept at and
-- held between are its body's, and its flow is told its body's; the box is that much bigger, in every look.
-- (A piece on screen keeps the size the plan gives it: its body, where it has one, stands inside that.)
local function Clear(box)
	if not box.window then return 0, 0 end
	local l, t, r, b = UI.BodyIn(box)
	return l + r, t + b
end

local function Bounds(g)
	local box, opts = g.box, g.opts
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local cw, ch = Clear(box)
	local least, most = opts.min or g.made, opts.max
	local minW, minH = least[1] + cw, least[2] + ch
	local mostW = most and most[1] and most[1] + cw or UIParent:GetWidth() / s
	local mostH = most and most[2] and most[2] + ch or UIParent:GetHeight() / s
	return minW, minH, max(minW, mostW), max(minH, mostH)
end

-- (width and height: the box's)
-- A window docked `tall` beside another is as tall as that one whatever is asked for (HUD.DockTall), and one docked
-- `wide` over or under another as wide (HUD.DockWide): every way a grip sizes a flowing box comes through here (a drag, a kept size put on, the box placed again), so it stays so.
-- (Before a grip has hold of it, the same is asked where it is made: UI.Window, HUD.WearMade.)
-- `kept`: a drag, which took the box's bounds as it began (BeginFlow) and asks for none of them again.
-- Returns whether the size changed, and the width and height it has.
local function Flow(g, width, height, kept)
	local box = g.box
	local tall, across, minW, minH, maxW, maxH, cw, ch
	if kept then
		tall, across, maxW, maxH, cw, ch = kept.tall, kept.across, kept.maxW, kept.maxH, kept.cw, kept.ch
		local least = g.opts.min
		minW, minH = least and least[1] + cw or kept.minW, least and least[2] + ch or kept.minH
	else
		tall, across = HUD.DockTall(box), HUD.DockWide(box)
		minW, minH, maxW, maxH = Bounds(g)
	end
	-- (Beside a host shorter than its least height, it is as tall as the host all the same: never past its foot. So too
	-- across, under a host narrower than its least width.)
	width, height = across or max(minW, math.min(maxW, width)), tall or max(minH, math.min(maxH, height))
	-- (A game frame lays itself out at the size: the grip only tells it.)
	if box.foreign then
		local was = g.flowed
		if not was then
			g.flowed = { width, height }
		elseif abs(was[1] - width) < 0.01 and abs(was[2] - height) < 0.01 then
			return false, width, height
		else
			was[1], was[2] = width, height
		end
		g.opts.flow(box, width, height)
		return true, width, height
	end
	if abs(box:GetWidth() - width) < 0.01 and abs(box:GetHeight() - height) < 0.01 then return false, width, height end
	HUD.Resize(box, width, height)
	if type(g.opts.flow) == "function" then
		if not cw then cw, ch = Clear(box) end
		local bw, bh = width - cw, height - ch
		local told = g.bodyTold
		if not told then
			told = {}
			g.bodyTold = told
		elseif told[1] and abs(told[1] - bw) < 0.01 and abs(told[2] - bh) < 0.01 then
			return true, width, height
		end
		told[1], told[2] = bw, bh
		g.opts.flow(box, bw, bh)
		local least = g.opts.min
		if least then
			local floorW = not across and least[1] + cw or width
			local floorH = not tall and least[2] + ch or height
			if width < floorW - 0.01 or height < floorH - 0.01 then
				width, height = max(width, floorW), max(height, floorH)
				HUD.Resize(box, width, height)
				bw, bh = width - cw, height - ch
				told[1], told[2] = bw, bh
				g.opts.flow(box, bw, bh)
			end
		end
	end
	return true, width, height
end

-- The size it keeps, or the one it was made at. Not while it is dragged: the mouse has it. Nor while a deck holds
-- it (HUD.SetDocked) or it is folded to its header: its size is theirs then. True where that changed its size.
local function Wear(g)
	if not g.made or (drag and drag.box == g.box) or Act.Busy(g.box) or g.box.docked or g.box.folded then return false end
	if g.opts.given and g.opts.given() then return false end
	local saved = Shy.core.db.hud[g.box.id]
	local cw, ch = Clear(g.box)
	return Flow(g, (saved and saved.w or g.made[1]) + cw, (not g.opts.wide and saved and saved.h or g.made[2]) + ch)
end

-- The size a flowing box keeps and wears from now on (the box's own; a game frame's, the one it is told): its
-- body's in its entry, or none where that is the size it was made at.
local function KeepFlow(g, width, height)
	local box = g.box
	local cw, ch = Clear(box)
	local saved = Shy.core.db.hud[box.id]
	-- (As tall as its host while docked beside it: the height it keeps is still the one of its own.)
	if HUD.DockTall(box) then height = (saved and saved.h or g.made[2]) + ch end
	-- (As wide as its host while docked over or under it: the width it keeps is still the one of its own.)
	if HUD.DockWide(box) then width = (saved and saved.w or g.made[1]) + cw end
	-- (Its width alone is kept: its height is what it holds.)
	local wide = g.opts.wide
	if wide then height = g.made[2] + ch end
	if abs(width - cw - g.made[1]) < 0.5 and abs(height - ch - g.made[2]) < 0.5 then
		if saved then saved.w, saved.h = nil, nil end   -- as it was made: nothing to keep
	else
		saved = Act.Keep(box)
		saved.w, saved.h = width - cw, not wide and height - ch or nil   -- (its body's: UI.Body)
	end
	return Flow(g, width, height)
end

local function BeginFlow(h, x, y)
	local box = h.box
	local w, tall = box:GetWidth(), box:GetHeight()
	if box.foreign then w, tall = h.opts.measure() end
	local held = box.foreign and (h.opts.held and h.opts.held() or HUD.HousingOf(box.foreign)) or nil
	Start(h, "flow", x, y)
	drag.w, drag.h, drag.es = w, tall, box:GetEffectiveScale()
	HUD.Hush()
	drag.hold, drag.holds, drag.mid = HUD.Hold(box, h.point, held)
	local holds = drag.holds or h.point
	drag.growRight, drag.growUp = holds:find("LEFT", 1, true) ~= nil, holds:find("BOTTOM", 1, true) ~= nil
	local g = byBox[box]
	local fl = g.flowed
	if fl then fl[1], fl[2] = w, tall else g.flowed = { w, tall } end
	g.made = g.made or { w, tall }
	drag.tall, drag.across = HUD.DockTall(box), HUD.DockWide(box)
	drag.minW, drag.minH, drag.maxW, drag.maxH = Bounds(g)
	drag.cw, drag.ch = Clear(box)
	local left, bottom, width, height = Act.Rect(held or box)
	if left and width > 0 and height > 0 then
		local r = SCRATCH.rect
		r.l, r.b, r.w, r.h, r.s = left, bottom, width, height, box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		drag.rect = r
		drag.leftX, drag.leftY = drag.growRight and left + width or left, drag.growUp and bottom + height or bottom
	end
	ShowSheet(h, false)
	SaySize(drag.w - drag.cw, drag.h - drag.ch)
	Shy:Fire("SHY_HUD_MOVING", box)
end

-- The edges a handle moves snap as a dragged box's do (Land), each lit as a move's is. Shift (`free`): none of it,
-- each edge on its nearest pixel. Docked, a size its host gives it (HUD.DockWide, HUD.DockTall) lands nowhere. The
-- edges that move are the ones the hold lets go (HUD.Hold): a host at its home grows away from its home's corner,
-- whichever handle. `lead` ("x" or "y"): only that edge lands on the grid and the screen's middle, the other on real edges
-- alone, and whoever asks lights the guide. Returns the sizes, then the lines each edge landed on.
local function FlowSnap(wider, taller, free, lead)
	local r = drag.rect
	if not r then
		Guide(nil, nil)
		drag.landedX, drag.landedY = false, false
		return wider, taller
	end
	local lines, step, gx, gy = Lands(free)
	local s = r.s
	local lineX, lineY, meetX, meetY
	-- (The edge that moves: where it stood, and as far again as the box is asked to grow. Held by its middle, both
	-- sides move and neither lands on a line.)
	if wider and not drag.mid and not drag.across then
		local right = drag.growRight
		local edge = right and r.l + r.w + wider * s or r.l - wider * s
		local x
		x, lineX, meetX = Land(edge, lines.x, step, gx, free, false, lead == "y", right and "RIGHT" or "LEFT")
		wider = (right and x - (r.l + r.w) or r.l - x) / s
	end
	if taller and not drag.tall then
		local top = drag.growUp
		local edge = top and r.b + r.h + taller * s or r.b - taller * s
		local y
		y, lineY, meetY = Land(edge, lines.y, step, gy, free, false, lead == "x", top and "TOP" or "BOTTOM")
		taller = (top and y - (r.b + r.h) or r.b - y) / s
	end
	if not lead then Guide(lineX, lineY, meetX or meetY) end
	drag.landedX, drag.landedY = lineX ~= nil, lineY ~= nil
	return wider, taller, lineX, lineY
end

-- A square piece sized on the slant: how far ahead the other way must get before it leads (StepFlow).
local TURN = 6

-- (Nothing is done while the mouse stands where it did and Shift is as it was.)
local function StepFlow(x, y)
	local free = HUD.Free()
	SayFree(IsShiftKeyDown())
	local wider, taller = Travel(x, y)
	if wider == drag.wider and taller == drag.taller and free == drag.free then return end
	drag.wider, drag.taller, drag.free = wider, taller, free
	-- (Held by its middle it grows both ways: twice as wide as the mouse went, so the side in hand keeps up with it.)
	if drag.mid and wider then wider = 2 * wider end
	if drag.grip.opts.square then
		-- Square: as large as the handle went the further way, so neither edge falls behind the mouse and nothing
		-- flips as you drag on the slant. That edge leads: it lands on any line, the grid's too. The other lands only
		-- on the edges of real things (the quests under the map). The nearer landing wins, the other edge follows it,
		-- and only its guide is lit. The lead changes only once the other way is clearly ahead (TURN units).
		local d = max(wider or -math.huge, taller or -math.huge)
		local lead = wider and (not taller or wider >= taller) and "x" or "y"
		if drag.lead and wider and taller and abs(wider - taller) < TURN then lead = drag.lead end
		drag.lead = lead
		local sx, sy, lineX, lineY = FlowSnap(wider and d, taller and d, free, lead)
		local byX = lineX ~= nil and (lineY == nil or abs(sx - d) <= abs(sy - d))
		if byX then d = sx elseif lineY then d = sy end
		Guide(byX and lineX or nil, not byX and lineY or nil)
		local landed = lineX ~= nil or lineY ~= nil
		drag.landedX, drag.landedY = landed and byX, landed and not byX
		wider, taller = d, d
	else
		wider, taller = FlowSnap(wider, taller, free)
	end
	local box = drag.box
	local wantW, wantH = drag.w + (wider or 0), drag.h + (taller or 0)
	local square = (drag.landedX or drag.landedY) and drag.grip.opts.square
	if not (drag.landedX or square) then wantW = floor(wantW + 0.5) end
	if not (drag.landedY or square) then wantH = floor(wantH + 0.5) end
	local changed, width, height = Flow(byBox[box], wantW, wantH, drag)
	if changed then
		drag.hold()
		if box.foreign then SaySize(width, height) else SaySize(width - drag.cw, height - drag.ch) end
		-- (Held where the step leaves it: what lines up on it can look now, in the same frame.)
		Shy:Fire("SHY_HUD_SIZING", box)
	end
end

local function EndFlow()
	StepFlow(GetCursorPosition())
	local box = drag.box
	local g = byBox[box]
	local width, height = box:GetWidth(), box:GetHeight()
	if box.foreign then width, height = g.flowed[1], g.flowed[2] end
	-- Kept in whole units, but an edge that landed on a line stays on it. (Square, the other way follows it.)
	local landedX, landedY = drag.landedX, drag.landedY
	local square = (landedX or landedY) and drag.grip.opts.square
	if not (landedX or square) then width = floor(width + 0.5) end
	if not (landedY or square) then height = floor(height + 0.5) end
	KeepFlow(g, width, height)
	drag.hold(true)
	Act.Moved(box)
end

local function Stop()
	driver:SetScript("OnUpdate", nil)
	driver:UnregisterEvent("GLOBAL_MOUSE_UP")
end

-- The mouse let go: a drag ends, or a press on a corner that never became one was a click and turns
-- the lock.
local function Release()
	local was, press = drag, pressed
	if not was and not press then return end
	pressed = nil
	Stop()
	if was then
		-- (An error on the way is said, and the drag still ends: never a handle left holding the mouse.)
		local End = (was.mode == "size" and EndSize) or (was.mode == "shape" and EndShape) or (was.mode == "flow" and EndFlow) or EndScale
		xpcall(End, geterrorhandler())
		was.box.handSized = nil
		drag = nil
		catcher:Hide()
		HideSheet()
		HUD.ShowGuides(nil, nil)
		if Shy.Grid then
			Shy.Grid.Hide("drag")
			Shy.Grid.See(was.box.foreign or was.box, false)
		end
		Layer(was.grip)
		Refresh(was.grip)
		HOLD.Look()
		return
	end
	-- A click with no drag changes nothing that is kept. Held by the screen's lock, the corner says why it doesn't
	-- move.
	local h = press.grip
	if h.edge or h.hold or not Mode(h) then return end
	if Act.IsLocked(h.box) then HUD.OnLocked(h.box) end
end

local Watch = Shy.Clocked("grip: a handle pressed", function(_, elapsed)
	if drag then
		-- One step a frame, and none while the mouse stands still and Shift is as it was. (Its speed is read all the same.)
		local x, y = GetCursorPosition()
		Act.Hand.Pace(x, y, elapsed, HUD.Free())
		local shift = IsShiftKeyDown()
		if x == drag.mx and y == drag.my and shift == drag.shift then return end
		drag.mx, drag.my, drag.shift = x, y, shift
		if Shy.Grid and Shy.Grid.Cursor then Shy.Grid.Cursor(x, y) end
		local mode = drag.mode
		if mode == "scale" then
			StepScale(x, y)
		elseif mode == "shape" then
			StepShape(x, y)
		elseif mode == "flow" then
			StepFlow(x, y)
		elseif mode == "size" then
			StepSize(x, y)
		end
		return
	end
	if not pressed then
		Stop()
		return
	end
	local x, y = GetCursorPosition()
	-- (The family's one distance for a press to become a drag.)
	if not UI.Pull.Far(pressed.x, pressed.y, x, y) then return end
	local h, fromX, fromY = pressed.grip, pressed.x, pressed.y
	pressed = nil
	local mode = Mode(h)
	if not mode or Act.IsLocked(h.box) then
		Stop()
		return
	end
	if mode == "size" then
		BeginSize(h, fromX, fromY)
	elseif mode == "shape" then
		BeginShape(h, fromX, fromY)
	elseif mode == "flow" then
		BeginFlow(h, fromX, fromY)
	else
		BeginScale(h, fromX, fromY)
	end
	if not drag then
		Stop()
		return
	end
	Layer(h)
	catcher:Show()
	Refresh(h)
	Point(h, true)
	if Shy.Grid then
		Shy.Grid.Show("drag")
		Shy.Grid.See(h.box.foreign or h.box, true)
	end
end)

driver:SetScript("OnEvent", function(_, event)
	if event == "GLOBAL_MOUSE_UP" then
		Release()   -- this client sometimes never delivers the mouse-up to the frame that was pressed
		return
	end
	-- A fight begins: a secure box can't be sized or moved in one, nor a protected window sized.
	if drag and (drag.box.secure or (drag.box.loose and drag.box.foreign:IsProtected())) then Release() end
	-- (Asked of the box itself: the lockdown begins only after this event.)
	if Grab.box and Grab.box.secure then Grab.Away() end
end)
driver:RegisterEvent("PLAYER_REGEN_DISABLED")

local function Down(h, button)
	if button ~= "LeftButton" or not Mode(h) then return end
	local x, y = GetCursorPosition()
	local p = SCRATCH.press
	p.grip, p.x, p.y = h, x, y
	pressed = p
	h.rest = nil
	UI.TipHide(h, true)
	driver:SetScript("OnUpdate", Watch)
	driver:RegisterEvent("GLOBAL_MOUSE_UP")
end

local function Up(h, button)
	if button == "LeftButton" then
		Release()
	elseif button == "RightButton" and not drag and Mode(h) and not h.box.loose then
		h.rest = nil
		UI.TipHide(h, true)
		-- (In Edit Mode: the piece's panel, which the core opens. No menu beside it.)
		if h.hold or (HUD.IsUnlocked() and HUD.OnOpen) then
			if not h.hold and Act.Selected() ~= h.box then Act.Select(h.box) end
			HUD.WantPanel(true)
		else
			Act.Menu(h.box, h)
		end
	end
end

-- Over the piece, and over what the piece says lies on that part of it (`above`: a frame far above the
-- piece's own layer would hide the handle and take its mouse); in Edit Mode over the piece's mover,
-- which covers it.
function Layer(h)
	local base = h.box.foreign or h.on
	local strata, level = base:GetFrameStrata(), base:GetFrameLevel() + RISE
	-- A game window draws its border on a frame of its own 500 levels over itself, its title and its x over
	-- that: a handle stands over the highest of them, or its light lies under the border until it is dragged.
	if h.box.loose and h.top then level = max(level, h.top + OVER) end
	local above = h.opts.above and h.opts.above(h.point)
	if above then strata, level = above:GetFrameStrata(), above:GetFrameLevel() + OVER end
	local mover = h.box.mover
	if mover and HUD.IsUnlocked() and mover:IsShown() then
		strata, level = mover:GetFrameStrata(), mover:GetFrameLevel() + RISE
	end
	if Held(h) then strata, level = "TOOLTIP", HELD end   -- over the catcher: it keeps the mouse it has
	if h.strata ~= strata then
		h.strata = strata
		h:SetFrameStrata(strata)
	end
	if h.layer ~= level then
		h.layer = level
		h:SetFrameLevel(level)
	end
end

local function Stand(h, region)
	if h.region == region then return end
	h.region = region
	h:ClearAllPoints()
	h.place(h, region)
end

-- On screen, as far as can be told: a game frame's visibility and alpha can be secret.
local function Seen(frame, region)
	local visible = region:IsVisible()
	if issecretvalue(visible) or visible ~= true then return false end
	local alpha = Shy.Alpha(frame)
	return alpha ~= nil and alpha > 0.05
end

-- A handle the piece offers: every one, unless it names which (opts.points: a list, or a function giving one).
local function Offered(h)
	local points = h.opts.points
	if type(points) == "function" then points = points() end
	if not points then return true end
	for _, point in ipairs(points) do
		if point == h.point then return true end
	end
	return false
end

-- A game frame's handles are no children of it (unless it says so, opts.inside): they follow the piece by
-- looking. Edit Mode has a handle of its own for the frame while it is open. A locked piece keeps its
-- corners, to be unlocked by.
function Follow(g)
	local box = g.box
	if not box.foreign then
		Fit(g)   -- a box of ours wears its handles: only their fit to its size is looked at
		return
	end
	local held = drag ~= nil and drag.box == box
	-- (Away at the last look and still out of sight: one question, and no more. Most game windows are closed most
	-- of the time, and every one of them is looked at each POLL. A piece of the screen that stands on another region
	-- is asked in full: that region may show without it.)
	if g.away and not held and (box.loose or not g.opts.over) then
		local visible = box.foreign:IsVisible()
		if not issecretvalue(visible) and visible ~= true then return end
	end
	local show, region = held, nil
	if not show and Mode(g) and not (box.editMode and EditModeManagerFrame:IsEditModeActive())
		and (not g.opts.shown or g.opts.shown()) then
		region = box.foreign
		if g.opts.over then region = g.opts.over() end
		show = region ~= nil and Seen(g.opts.seen and g.opts.seen() or box.foreign, region)
	end
	-- (Out of sight, with its handles put away at the last look: nothing more to do until it shows. Most game
	-- windows are closed most of the time, and every one of them is looked at each POLL.)
	if show then
		g.away = nil
	elseif g.away then
		return
	else
		g.away = true
	end
	local locked = Act.IsLocked(box)
	local hints = HUD.LockHints and HUD.LockHints() or false
	-- The highest of a game window's own frames, for its handles to stand over (Layer).
	-- (Looked for again only when the window's level or its count of frames changed: this runs every POLL.)
	local top
	if show and box.loose then
		local level, count = box.foreign:GetFrameLevel(), box.foreign:GetNumChildren()
		if g.topLevel ~= level or g.topCount ~= count then
			g.topLevel, g.topCount = level, count
			top = level
			for _, child in ipairs({ box.foreign:GetChildren() }) do
				if not (child:IsForbidden() or Shy.Sealed(child)) then top = max(top, child:GetFrameLevel()) end
			end
			g.top = top
		end
		top = g.top
	end
	-- On screen as it stood at the last look (the same region, layer and lock, nothing in hand, the screen not being
	-- arranged): its handles stand as they did. One whose handles ask each time (`above`, `points` as a function)
	-- is laid in full.
	local saw = g.saw
	if not saw then
		saw = {}
		g.saw = saw
	end
	local opts = g.opts
	local plain = show and drag == nil and not HUD.IsUnlocked() and not opts.above and type(opts.points) ~= "function"
	if plain then
		local strata, level = box.foreign:GetFrameStrata(), box.foreign:GetFrameLevel()
		if saw.on and saw.region == region and saw.locked == locked and saw.hints == hints and saw.top == top and saw.strata == strata
			and saw.level == level and saw.opts == opts then
			return
		end
		saw.region, saw.locked, saw.hints, saw.top, saw.strata, saw.level, saw.opts = region, locked, hints, top, strata, level, opts
	end
	saw.on = plain
	-- (While it wears the picked piece's holds, its own handles are away.)
	local worn = g.worn
	local hideLocked = locked and not hints
	for _, h in ipairs(g.all) do
		local on = show and not worn and not (hideLocked and not Held(h)) and not (h.edge and locked and not Held(h)) and (Held(h) or Offered(h))
		if on then
			if region then Stand(h, region) end
			if top then h.top = top end
			Layer(h)
		elseif over == h then
			Leave(h)
		end
		if h:IsShown() ~= on then h:SetShown(on) end
	end
end

-- A game window's layer, its fade and the region its handles stand on change without a word: while one is out,
-- each is looked at every POLL. With every one out of sight nothing is looked at: the first to show says so
-- (its OnShow), and so does whatever lays the handles anew (Everywhere, a grip made).
local looker = { due = false }

-- Out of sight, and sure to say so as it comes back: its own frame shows. (One whose handles stand on another
-- region is asked each time: that region may show without it.)
local function Asleep(g)
	local box = g.box
	if drag ~= nil and drag.box == box then return false end
	if not (box.loose or not g.opts.over) then return false end
	local visible = box.foreign:IsVisible()
	return not issecretvalue(visible) and visible ~= true
end

looker.Look = Shy.Clocked("grip: following game windows", function()
	looker.due = false
	local out = false
	for _, g in ipairs(grips) do
		if g.box.foreign then
			Follow(g)
			if not out and not Asleep(g) then out = true end
		end
	end
	if out then looker.Soon() end
end)

function looker.Soon()
	if looker.due then return end
	looker.due = true
	C_Timer.After(POLL, looker.Look)
end

-- Watches adopted Blizzard frame show/hide via hooksecurefunc (never attaches script handlers,
-- which would cause the engine to reject Blizzard's SetShown(secret) calls in combat).
local hooked = setmetatable({}, { __mode = "k" })
local function Hook(g)
	local frame = g.box.foreign
	if hooked[frame] or (InCombatLockdown() and frame:IsProtected()) then return end
	hooked[frame] = true
	local function Look()
		Follow(g)
		looker.Soon()
	end
	if type(frame.Show) == "function" then hooksecurefunc(frame, "Show", Look) end
	if type(frame.Hide) == "function" then hooksecurefunc(frame, "Hide", Look) end
	if type(frame.SetShown) == "function" then hooksecurefunc(frame, "SetShown", Look) end
end

local SyncShown

local function Everywhere()
	for _, g in ipairs(grips) do
		if g.box.foreign then
			Follow(g)
		else
			SyncShown(g)
			for _, h in ipairs(g.all) do
				if h.vis ~= false then Layer(h) end
			end
		end
	end
	looker.Soon()
end

-- The mouse on any part of a handle is on the handle; passing from one part to another is no leaving
-- (the part left says so first, the part entered in the same frame takes it back).
-- A button of the piece under a handle wins (a window's cog in its corner): the handle lets the mouse through to
-- whatever stands there (the cog, or a button laid over it) until the mouse leaves the handle. A tool is a button
-- smaller than half the piece each way: a piece that is a button all over (a unit frame) keeps its corners. Looked
-- for as the mouse comes on, never while it rests. A button told of with HUD.GripPast never wins.
local Yield = { DEPTH = 4, TOOL = 0.5, held = {}, past = setmetatable({}, { __mode = "k" }) }
-- `on`: no handle gives way to this button. For a game button out of use but still there (the damage meter's own
-- resize corner), and for a header that is one button.
function HUD.GripPast(button, on)
	Yield.past[button] = on and true or nil
end
function Yield.Control(frame, depth, w, h)
	if depth > Yield.DEPTH then return false end
	for _, child in ipairs({ frame:GetChildren() }) do
		-- Skip aura buttons while auras are secret: every method call on them errors then, and IsForbidden() still
		-- returns false for them. Shy.Sealed detects that state.
		local shown = not (child:IsForbidden() or Shy.Sealed(child)) and child:IsVisible()
		if not issecretvalue(shown) and shown then
			if not Yield.past[child] and child:IsObjectType("Button") and child:IsMouseOver() then
				local cw, ch = child:GetWidth(), child:GetHeight()
				if not (issecretvalue(cw) or issecretvalue(ch))
					and ((cw < w * Yield.TOOL and ch < h * Yield.TOOL)
						or ((cw < w * Yield.TOOL or ch < h * Yield.TOOL) and cw * ch < w * h * 0.25)) then
					return true
				end
			end
			if Yield.Control(child, depth + 1, w, h) then return true end
		end
	end
	return false
end
function Yield.Under(h)
	if pressed or drag or not (h.parts and h.box) then return false end
	local root = h.box.foreign or h.box
	local w, ht = root:GetWidth(), root:GetHeight()
	if issecretvalue(w) or issecretvalue(ht) or not (w and ht) then return false end
	if not (Yield.Control(root, 1, w, ht) or (h.on and h.on ~= root and Yield.Control(h.on, 1, w, ht))) then
		return false
	end
	for _, part in ipairs(h.parts) do part:EnableMouse(false) end
	Yield.held[h] = true
	if not Yield.driver then
		Yield.frame = CreateFrame("Frame")
		Yield.driver = Shy.Driver(Yield.frame, "grip: a button under a handle", function()
			local any = false
			for held in pairs(Yield.held) do
				if held:IsVisible() and held:IsMouseOver() then
					any = true
				else
					Yield.held[held] = nil
					for _, part in ipairs(held.parts) do part:EnableMouse(true) end
				end
			end
			return any
		end)
	else
		Yield.driver:Wake()
	end
	return true
end

local function Hover(h)
	h.leaving = nil
	if over ~= h and Yield.Under(h) then return end
	if over ~= h then Enter(h) end
end

local function Unhover(h)
	if h.leaving then return end
	h.leaving = true
	C_Timer.After(0, function()
		if not h.leaving then return end
		h.leaving = nil
		Leave(h)
	end)
end

-- Shared script handlers for handle parts (avoids allocating 4-5 closures per handle).
local PART = {}
function PART.Enter(self) Hover(self.grip or self) end
function PART.Leave(self) Unhover(self.grip or self) end
function PART.Down(self, button) Down(self.grip or self, button) end
function PART.Up(self, button) Up(self.grip or self, button) end
function PART.Hide(self)
	if pressed and pressed.grip == self then
		pressed = nil
		Stop()
	end
	self.leaving = nil
	if over == self then Leave(self) end
end

local function Mouse(h, parts)
	h.parts = parts
	Shy.UI.PadSkip(h, true, true)
	if parts then
		for i = 1, #parts do
			local part = parts[i]
			if part ~= h then part.grip = h end
			part:EnableMouse(true)
			part:SetScript("OnEnter", PART.Enter)
			part:SetScript("OnLeave", PART.Leave)
			part:SetScript("OnMouseDown", PART.Down)
			part:SetScript("OnMouseUp", PART.Up)
		end
	else
		h:EnableMouse(true)
		h:SetScript("OnEnter", PART.Enter)
		h:SetScript("OnLeave", PART.Leave)
		h:SetScript("OnMouseDown", PART.Down)
		h:SetScript("OnMouseUp", PART.Up)
	end
	h:SetScript("OnHide", PART.Hide)
end

-- A corner's handle at `point` of its piece: the square, its two arms, and the art, laid from that
-- corner inward. `bare`: the square alone and no strokes or padlock (where a piece keeps its buttons).
local function Corner(parent, point, core, bare)
	local right, top = point:find("RIGHT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil
	local sx, sy = right and 1 or -1, top and 1 or -1   -- outward from the piece
	local h = CreateFrame("Frame", nil, parent)
	h:SetSize(core + OUT, core + OUT)
	h.point, h.core, h.bare = point, core, bare
	h.armX, h.armY = bare and 0 or ARM, bare and 0 or ARM   -- its arms' lengths: along the foot or top, up the side
	h.level, h.target, h.flash = 0, 0, 0
	h.place = function(self, region) self:SetPoint(point, region, point, sx * OUT, sy * OUT) end
	-- The art fades as one, on a frame of its own that takes no mouse.
	h.art = CreateFrame("Frame", nil, h)
	h.art:SetAllPoints()
	h.art:SetAlpha(0)
	local ix, iy = -sx * OUT, -sy * OUT                        -- the piece's corner, from the handle's
	local ex, ey = -sx * (OUT + ELBOW), -sy * (OUT + ELBOW)    -- the bracket's elbow
	local corner = UI.BRACKETS[BRACKET[point]]
	h.glow = h.art:CreateTexture(nil, "ARTWORK")
	h.glow:SetTexture(B.GLOW)
	h.glow:SetBlendMode("ADD")
	h.glow:SetSize(GLOW, GLOW)
	h.glow:SetPoint("CENTER", h, point, ex, ey)
	Theme.Tint(h.glow, Theme.AccentSolid, 0.35)
	h.lit = h.art:CreateTexture(nil, "OVERLAY")
	UI.Mipped(h.lit, UI.BRACKET)
	h.lit:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
	h.lit:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)
	h.lit:SetPoint(point, h, point, ix, iy)
	-- The strokes are drawn for the bottom right corner: mirrored for the others.
	h.lines = h.art:CreateTexture(nil, "OVERLAY", nil, 1)
	UI.Mipped(h.lines, GRIP)
	h.lines:SetTexCoord(right and 0 or 1, right and 1 or 0, top and 1 or 0, top and 0 or 1)
	h.lines:SetSize(ART, ART)
	h.lines:SetPoint(point, h, point, ix, iy)
	Theme.Tint(h.lines, Theme.AccentSolid)
	h.lock = h.art:CreateTexture(nil, "OVERLAY", nil, 1)
	UI.Mipped(h.lock, LOCK)
	h.lock:SetSize(LOCK_ART, LOCK_ART)
	h.lock:SetPoint(point, h, point, ex, ey)
	Theme.Tint(h.lock, UI.colors.text)
	h.lock:Hide()
	h.spark = h:CreateTexture(nil, "OVERLAY", nil, 2)
	h.spark:SetTexture(B.GLOW)
	h.spark:SetBlendMode("ADD")
	h.spark:SetSize(GLOW, GLOW)
	h.spark:SetPoint("CENTER", h, point, ex, ey)
	h.spark:SetAlpha(0)
	local parts = { h }
	if not bare then
		-- The arms: along the foot (or the top) beyond the square, and along the side beyond it.
		local across = (top and "TOP" or "BOTTOM") .. (right and "LEFT" or "RIGHT")
		local along = (top and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
		h.foot = CreateFrame("Frame", nil, h)
		h.foot:SetSize(ARM, DEPTH + OUT)
		h.foot:SetPoint(point, h, across)
		h.side = CreateFrame("Frame", nil, h)
		h.side:SetSize(DEPTH + OUT, ARM)
		h.side:SetPoint(point, h, along)
		parts[2], parts[3] = h.foot, h.side
	end
	Mouse(h, parts)
	return h
end

-- How far a corner's hold runs along the top or the foot (`across`), or up the side: its square and its arm.
-- (A corner the piece doesn't offer holds none of it: the side runs to the end.)
local function Reach(corner, across)
	if corner.away then return 0 end
	return corner.core + (across and corner.armX or corner.armY)
end

-- How far past its piece's edge a side takes the mouse: a hair, unless the piece says (opts.past: one with
-- nothing of its own to click beside it, held more easily). A window's reach further (WINDOW_PAST): no further than
-- the seam to a window docked beside it. Its top none where a header stands right over it (in
-- the deck, or docked under another piece): a press there is that header's.
local function Past(h, g)
	local box = g and g.box
	if h.point == "TOP" and box and (box.docked or Shy.HUD.Docked(box) == "BOTTOM") then return 0 end
	if h.opts and h.opts.past then return h.opts.past end
	return box and box.window and WINDOW_PAST or PAST
end

-- A side's handle: the border itself between the corners' holds (BORDER in, PAST out, no more), and
-- that stretch of border lit under the mouse. `g` is the piece's grip, whose corners it runs between.
local function Edge(parent, point, g)
	local h = CreateFrame("Frame", nil, parent)
	h.point, h.edge = point, true
	h.level, h.target, h.flash = 0, 0, 0
	h.art = CreateFrame("Frame", nil, h)
	h.art:SetAllPoints()
	h.art:SetAlpha(0)
	-- The light lies on the border, from the piece's edge inward and as wide as the border. It runs the
	-- whole side, corner to corner, though the side takes the mouse only between the corners' holds.
	local line = h.art:CreateTexture(nil, "OVERLAY")
	Theme.Paint(line, Theme.AccentSolid)
	h.line = line
	local function Lay(region, from, to)
		line:ClearAllPoints()
		line:SetPoint(from, region, from)
		line:SetPoint(to, region, to)
	end
	if point == "LEFT" then
		line:SetWidth(BORDER)
		h.place = function(self, region)
			self:SetPoint("TOPLEFT", region, "TOPLEFT", -Past(self, g), -Reach(g.at.TOPLEFT))
			self:SetPoint("BOTTOMRIGHT", region, "BOTTOMLEFT", BORDER, Reach(g.at.BOTTOMLEFT))
			Lay(region, "TOPLEFT", "BOTTOMLEFT")
		end
	elseif point == "RIGHT" then
		line:SetWidth(BORDER)
		h.place = function(self, region)
			self:SetPoint("TOPLEFT", region, "TOPRIGHT", -BORDER, -Reach(g.at.TOPRIGHT))
			self:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", Past(self, g), Reach(g.at.BOTTOMRIGHT))
			Lay(region, "TOPRIGHT", "BOTTOMRIGHT")
		end
	elseif point == "TOP" then
		line:SetHeight(BORDER)
		h.place = function(self, region)
			self:SetPoint("TOPLEFT", region, "TOPLEFT", Reach(g.at.TOPLEFT, true), Past(self, g))
			self:SetPoint("BOTTOMRIGHT", region, "TOPRIGHT", -Reach(g.at.TOPRIGHT, true), -BORDER)
			Lay(region, "TOPLEFT", "TOPRIGHT")
		end
	else
		line:SetHeight(BORDER)
		h.place = function(self, region)
			self:SetPoint("TOPLEFT", region, "BOTTOMLEFT", Reach(g.at.BOTTOMLEFT, true), BORDER)
			self:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -Reach(g.at.BOTTOMRIGHT, true), -Past(self, g))
			Lay(region, "BOTTOMLEFT", "BOTTOMRIGHT")
		end
	end
	Mouse(h, { h })
	return h
end

-- The rest of a piece's hold: its other two corners, its sides, and the small corner where the top and
-- the right side meet.
-- A game frame's are children of the screen that follow it by looking (or of the frame itself: `into`);
-- a box of ours wears its own (`on`: the frame they stand on, `core`: its corners' square; `slim`: the
-- other corners small and bare as the top right one is, for a piece that keeps its inside to itself).
-- `corners`: "slim", those two small and bare; "foot", the top one alone (a piece that keeps its tools in its
-- header and is held by its foot); else both as its first.
local function Around(g, on, core, corners, into)
	local parent = on or into or UIParent
	local function Add(h)
		g.all[#g.all + 1] = h
		g.at[h.point] = h
		if on then
			h.on = on
		else
			h:Hide()   -- until its piece is seen
		end
	end
	local slim = corners == "slim"
	local bare = slim or corners == "foot"
	Add(Corner(parent, "BOTTOMLEFT", slim and SMALL or core or CORE, slim))
	Add(Corner(parent, "TOPLEFT", bare and SMALL or core or CORE, bare))
	Add(Corner(parent, "TOPRIGHT", SMALL, true))
	for _, point in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do Add(Edge(parent, point, g)) end
end

-- A box of ours can be small, and change its size: an arm is no longer than its side can spare between
-- the two corners, and a side is there only where they leave some of it.
-- (width, height: the frame's, where whoever asks has them. A box that is sized every frame comes through here
-- every frame: an arm and a side are laid again only when they changed.)
SyncShown = function(g)
	if not g.on or not g.at.LEFT or (g.box and g.box.folded) then return end
	local some = g.opts ~= nil and g.opts.points ~= nil
	local worn = g.worn == true
	local locked = g.box ~= nil and Act.IsLocked(g.box) or false
	local hideLocked = locked and not (HUD.LockHints and HUD.LockHints())
	local dynamic = some and type(g.opts.points) == "function"
	local key = (worn and 1 or 0) + (locked and 2 or 0) + (hideLocked and 4 or 0) + (some and 8 or 0)
	if not dynamic and g.vis == key then return end
	g.vis = key
	for _, h in ipairs(g.all) do
		local shown = not worn and not hideLocked and (not some or Offered(h)) and not (h.edge and (h.none or locked))
		if h.vis ~= shown then
			h.vis = shown
			if not shown and over == h then Leave(h) end
			h:SetShown(shown)
			if shown then Layer(h) end
		end
	end
end

function Fit(g, width, height)
	local on = g.on
	if not on or not g.at.LEFT or (g.box and g.box.folded) then return end
	if not width then width, height = on:GetWidth(), on:GetHeight() end
	local some = g.opts ~= nil and g.opts.points ~= nil
	for _, h in ipairs(g.all) do
		if not h.edge then h.away = some and not Offered(h) or nil end
	end
	local worn = g.worn == true
	for point, ends in pairs(ENDS) do
		local across = point == "TOP" or point == "BOTTOM"
		local arms, free, gone = 0, across and width or height, 0
		for i, name in ipairs(ends) do
			local corner = g.at[name]
			if corner.away then
				gone = gone + i
			else
				free = free - corner.core
				if not corner.bare then arms = arms + 1 end
			end
		end
		local arm = arms > 0 and max(0, math.min(ARM, floor(free / arms))) or 0
		for _, name in ipairs(ends) do
			local corner = g.at[name]
			if not corner.bare then
				if across and corner.armX ~= arm then
					corner.armX = arm
					corner.foot:SetWidth(max(arm, 1))
					corner.foot:SetShown(arm > 0)
				elseif not across and corner.armY ~= arm then
					corner.armY = arm
					corner.side:SetHeight(max(arm, 1))
					corner.side:SetShown(arm > 0)
				end
			end
		end
		-- A side hangs from the piece's corners and follows its size by itself.
		local side = g.at[point]
		local none = free - arms * arm < MIN_SIDE
		local past = Past(side, g)
		if side.fit ~= arm or side.none ~= none or side.region ~= on or side.past ~= past or side.gone ~= gone
			or side.worn ~= worn then
			side.fit, side.none, side.region, side.past, side.gone, side.worn = arm, none, on, past, gone, worn
			side:ClearAllPoints()
			side.place(side, on)
			g.vis = nil   -- force SyncShown to re-sync side visibility
		end
	end
	SyncShown(g)
end

Shy:On("SHY_HUD_FOLDED", function(box)
	local g = byBox[box]
	if not g or box.foreign then return end
	local on = box.folded == true
	for _, h in ipairs(g.all) do
		if on and over == h then Leave(h) end
		h:SetShown(not on and not g.worn)
		h.fit = nil   -- laid again as it opens
	end
	if not on then Fit(g) end
	HOLD.Look()
end)

-- The picked piece's holds. One set of eight handles, worn by whichever piece is picked in Edit Mode in place of its
-- own. They hang from the piece's line (HUD.Extent: the region it runs round, and how far off it stands), so the
-- engine keeps them on a piece that is moved or sized, a game frame's too, in the frame that sizes it. Each draws its
-- own mark where it takes the mouse.
function HOLD.OnRingSize(_, width, height) HOLD.Fit(width, height) end
function HOLD.OnRingHide()
	if not HOLD.moving then HOLD.Look() end
end

function HOLD.Build()
	local root = CreateFrame("Frame", nil, UIParent)
	HOLD.root = root
	root:Hide()
	local ring = CreateFrame("Frame", nil, root)
	HOLD.ring = ring
	ring.shyOver = true
	ring:SetScript("OnSizeChanged", HOLD.OnRingSize)
	ring:SetScript("OnHide", HOLD.OnRingHide)
	for i, point in ipairs(HOLD.POINTS) do
		local h = CreateFrame("Frame", nil, root)
		h.point, h.hold, h.edge = point, true, SIDES[point] == nil or nil
		h.upright = point == "LEFT" or point == "RIGHT"
		h.shyOver = true
		h.dark = h:CreateTexture(nil, "ARTWORK")
		Theme.Paint(h.dark, 0, 0, 0, HOLD.EDGE_A)
		h.bar = h:CreateTexture(nil, "OVERLAY")
		h.bar:SetPoint("CENTER", ring, point)
		if not h.edge then h:SetPoint("CENTER", ring, point) end
		Mouse(h, nil)
		h:Hide()
		HOLD.all[i], HOLD.at[point] = h, h
	end
end

-- A mark is a step larger and brighter under the mouse, and while its handle is held.
function HOLD.Light(h)
	local lit = (over == h or Held(h)) and h.can == true
	if h.lit == lit then return end
	h.lit = lit
	local px = HOLD.px
	h.bar:SetSize((lit and h.litW or h.w) * px, (lit and h.litH or h.h) * px)
	Theme.Paint(h.bar, lit and HOLD.Lit or HOLD.REST)
end

-- Sized in screen pixels (px: units a pixel) by the border they lie on (tl, tt, tr, tb: how thick it is on the left,
-- top, right and bottom, in pixels). A mark goes as far past the border on both its sides, so it is centred on the
-- border with its edges on whole pixels. Laid again only when one of those changes.
function HOLD.Size(px, tl, tt, tr, tb)
	if HOLD.px == px and HOLD.tl == tl and HOLD.tt == tt and HOLD.tr == tr and HOLD.tb == tb then return end
	HOLD.px, HOLD.tl, HOLD.tt, HOLD.tr, HOLD.tb = px, tl, tt, tr, tb
	local edge, grow = HOLD.EDGE * px, HOLD.GROW
	for _, h in ipairs(HOLD.all) do
		local point = h.point
		-- (The border it lies on: the upright one at a left or right point, the level one at a top or bottom one.)
		local up = point:find("LEFT", 1, true) and tl or tr
		local level = point:find("TOP", 1, true) and tt or tb
		if not h.edge then
			h.w, h.h = up + 2 * HOLD.KNOB, level + 2 * HOLD.KNOB
			h.litW, h.litH = h.w + grow, h.h + grow
			h:SetSize(HOLD.CORNER * px, HOLD.CORNER * px)
		elseif h.upright then
			h.w, h.h = up + 2 * HOLD.OVER, HOLD.BAR
			h.litW, h.litH = h.w + grow, h.h + 2 * grow
		else
			h.w, h.h = HOLD.BAR, level + 2 * HOLD.OVER
			h.litW, h.litH = h.w + 2 * grow, h.h + grow
		end
		h.dark:ClearAllPoints()
		h.dark:SetPoint("TOPLEFT", h.bar, "TOPLEFT", -edge, edge)
		h.dark:SetPoint("BOTTOMRIGHT", h.bar, "BOTTOMRIGHT", edge, -edge)
		h.lit, h.a, h.odd = nil, nil, nil
		HOLD.Light(h)
	end
end

-- A side's handle along the line, `a` and `z` short of its ends (its corners' holds) and `s` either way of it.
function HOLD.Side(h, a, z, s)
	local ring, point = HOLD.ring, h.point
	h:ClearAllPoints()
	if point == "TOP" then
		h:SetPoint("TOPLEFT", ring, "TOPLEFT", a, s)
		h:SetPoint("BOTTOMRIGHT", ring, "TOPRIGHT", -z, -s)
	elseif point == "BOTTOM" then
		h:SetPoint("TOPLEFT", ring, "BOTTOMLEFT", a, s)
		h:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", -z, -s)
	elseif point == "LEFT" then
		h:SetPoint("TOPLEFT", ring, "TOPLEFT", -s, -a)
		h:SetPoint("BOTTOMRIGHT", ring, "BOTTOMLEFT", s, z)
	else
		h:SetPoint("TOPLEFT", ring, "TOPRIGHT", -s, -a)
		h:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", s, z)
	end
end

-- The holds fitted to the line's box (width, height: the ring's, in its own units; read off the region unless
-- given). A side runs between its corners' holds: with no room it is away, with little it has no mark. This runs
-- on every step of a drag: it sets only what changed.
function HOLD.Fit(width, height)
	local g, region = HOLD.g, HOLD.region
	if not (g and region) then return end
	if not width then
		width, height = region:GetWidth(), region:GetHeight()
		if not width or not height or issecretvalue(width) or issecretvalue(height) then return end
		width, height = width - HOLD.il - HOLD.ir, height - HOLD.it - HOLD.ib
	end
	local per = UI.Per(region)
	if not (per and HOLD.px) then return end
	local at, px, half, ring = HOLD.at, HOLD.px, HOLD.CORNER / 2, HOLD.ring
	local wide, tall = width * per, height * per
	for point, ends in pairs(ENDS) do
		local h = at[point]
		local a, z = at[ends[1]].can and half or 0, at[ends[2]].can and half or 0
		local long = h.upright and tall or wide
		local free = long - a - z
		h.none = free < MIN_SIDE
		local mark = free >= HOLD.ROOM
		if h.mark ~= mark then
			h.mark = mark
			h.bar:SetShown(mark)
			h.dark:SetShown(mark)
		end
		-- (A side whose middle falls between two pixels of the region: its mark stands half a pixel on.)
		local odd = floor(long + (h.upright and HOLD.pb or HOLD.pl) + 0.5) % 2 == 1
		if h.odd ~= odd then
			h.odd = odd
			local by = odd and px / 2 or 0
			h.bar:SetPoint("CENTER", ring, point, h.upright and 0 or by, h.upright and by or 0)
		end
		if h.a ~= a or h.z ~= z then
			h.a, h.z = a, z
			HOLD.Side(h, a * px, z * px, HOLD.SIDE * px)
		end
	end
	for _, h in ipairs(HOLD.all) do
		local on = h.can and (not h.none or Held(h))
		if h.shown ~= on then
			h.shown = on
			h:SetShown(on)
		end
		HOLD.Light(h)
	end
end

-- How far the picked piece's handles take the mouse, in screen pixels: a side's either way of the border, and a
-- corner's square. What stands by the border (the name tab) keeps clear of these.
function HUD.GripReach()
	return HOLD.SIDE, HOLD.CORNER
end

-- On the middle of the piece's border, over its outline.
function HOLD.Stand(box)
	local region, out = HUD.Extent(box)
	local ring = HOLD.ring
	local per = UI.Per(region)
	-- How thick the border is each side, in pixels, and how far inside the region's edge its middle runs. The picked
	-- piece's frame wears its border on its own edge (HUD.Rim); any other region's line stands `out` off it.
	local thick = HOLD.THICK
	local tl, tt, tr, tb = thick, thick, thick, thick
	local il, it, ir, ib
	local rest = UI.colors.hot
	if out == 0 and per and HUD.Rim then
		local l, t, r, b, color = HUD.Rim()
		tl, tt, tr, tb = UI.Pixels(l, per, 1), UI.Pixels(t, per, 1), UI.Pixels(r, per, 1), UI.Pixels(b, per, 1)
		il, it, ir, ib = tl / 2 / per, tt / 2 / per, tr / 2 / per, tb / 2 / per
		rest = color or rest
	else
		out = UI.Px(out, per)   -- (a whole count of pixels off the region: the marks stand on whole ones)
		il, it, ir, ib = -out, -out, -out, -out
	end
	-- (Twice as far in as the middle runs from the left and from the foot, in pixels: Fit's.)
	HOLD.pl, HOLD.pb = floor(2 * il * (per or 1) + 0.5), floor(2 * ib * (per or 1) + 0.5)
	if HOLD.REST ~= rest then
		HOLD.REST = rest
		for _, h in ipairs(HOLD.all) do h.lit = nil end
	end
	HOLD.Size(Pixel(), tl, tt, tr, tb)
	if HOLD.region ~= region then
		HOLD.region, HOLD.il = region, nil
		HOLD.moving = true
		ring:SetParent(region)
		HOLD.moving = nil
	end
	if HOLD.il ~= il or HOLD.it ~= it or HOLD.ir ~= ir or HOLD.ib ~= ib then
		HOLD.il, HOLD.it, HOLD.ir, HOLD.ib = il, it, ir, ib
		ring:ClearAllPoints()
		ring:SetPoint("TOPLEFT", region, "TOPLEFT", il, -it)
		ring:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -ir, ib)
		for _, h in ipairs(HOLD.all) do h.odd = nil end
	end
	-- (Over the piece's outline, which takes its mouse: Layer goes by that.)
	local under = box.mover or region
	local strata, level = under:GetFrameStrata(), under:GetFrameLevel()
	if HOLD.strata ~= strata or HOLD.level ~= level then
		HOLD.strata, HOLD.level = strata, level
		for _, h in ipairs(HOLD.all) do Layer(h) end
	end
end

-- What each hold may do now. `free`: the piece isn't locked. A side of a piece that only scales drags nothing its
-- corners don't.
function HOLD.Set(g, free)
	local box, opts = g.box, g.opts
	local up = free and not box.folded and (not opts.shown or opts.shown())
	for _, h in ipairs(HOLD.all) do
		h.box, h.opts, h.on = box, opts, g.on
		local mode = up and Offered(h) and Mode(h) or nil
		h.can = mode ~= nil and not (h.edge and mode == "scale")
	end
end

-- A piece's own handles are away while it wears the holds, and back as it lets go of them.
function HOLD.Own(g, away)
	g.worn = away or nil
	if g.box.foreign then
		g.away = nil
		Follow(g)
		return
	end
	g.vis = nil
	local folded = g.box.folded
	for _, h in ipairs(g.all) do
		if away or folded then
			h.vis = false
			h:Hide()
		elseif h.edge then
			h.fit, h.vis = nil, false   -- laid again, and shown where it has room
		else
			local on = Offered(h)
			h.vis = on
			h:SetShown(on)
		end
	end
	if not away then Fit(g) end
end

function HOLD.Wear(g)
	local was = HOLD.g
	if was == g then return end
	HOLD.g = g
	if was then HOLD.Own(was, false) end
	if not g then
		-- (Gone from under the mouse: the cursor is the game's again, whether or not the game says the mouse left.)
		if over and over.hold then over = nil end
		if pointed and pointed.hold then Point(pointed, false) end
		HOLD.root:Hide()
		return
	end
	if not HOLD.root then HOLD.Build() end
	HOLD.Own(g, true)
	HOLD.root:Show()
end

-- Who wears the holds now, and what each may do: asked when a piece is picked or let go, when the outlines come and
-- go, when the picked piece's lock, fold or dock changes, and every POLL while a piece wears them in Edit Mode (it
-- may change what it allows without a word). Not while a handle is dragged: it stays as it is until it is let go.
function HOLD.Look()
	if drag then
		HOLD.Soon()
		return
	end
	local box, free
	if HUD.Picked then box, free = HUD.Picked() end
	local g = box and byBox[box] or nil
	if g and not g.opts then g = nil end
	HOLD.Wear(g)
	if not g then return end
	HOLD.Set(g, free)
	HOLD.Stand(box)
	HOLD.Fit()
	HOLD.Soon()
end

function HOLD.Soon()
	if HOLD.due or not HUD.IsUnlocked() then return end
	HOLD.due = true
	C_Timer.After(HOLD.POLL, HOLD.Again)
end

HOLD.Again = Shy.Clocked("grip: the picked piece's holds", function()
	HOLD.due = false
	HOLD.Look()
end)
for _, event in ipairs({ "SHY_HUD_PICKED", "SHY_HUD_BARE", "SHY_HUD_MOVED" }) do
	Shy:On(event, HOLD.Look)
end
-- Edit Mode closes: the holds go before anything is put away, a hold in hand let go first.
Shy:On("SHY_HUD_CLOSING", function()
	if drag and drag.grip.hold then Release() end
	HOLD.Look()
end)

-- A look changed on the picked piece (its lock turned), or on one that may be picked now.
HOLD.Looked = HUD.OnLook
function HUD.OnLook(box)
	if HOLD.Looked then HOLD.Looked(box) end
	local g = HOLD.g
	if g == nil or g.box == box then HOLD.Look() end
end

function HUD.Marks()
	local g = HOLD.g
	if not g then return nil, 0, nil end
	local n = 0
	for _, h in ipairs(HOLD.all) do
		if h.shown and (not h.edge or h.mark) then n = n + 1 end
	end
	return g.box, n, HOLD.at
end

function HUD.Grip(box, opts)
	local g = byBox[box]
	if not opts then return g end
	local on = not box.foreign and (opts.over or box) or nil
	-- A game window's handles inside it, where it asks (one that closes when the mouse is pressed elsewhere).
	local into = box.loose and opts.inside and box.foreign or nil
	if not g then
		g = Corner(on or into or UIParent, "BOTTOMRIGHT", opts.core or CORE)
		g.all, g.at = { g }, { BOTTOMRIGHT = g }
		g.Follow = Follow
		byBox[box] = g
		grips[#grips + 1] = g
		if box.foreign then g:Hide() end   -- until its piece is seen
	end
	if box.foreign and (opts.size or opts.shape or opts.flow or box.loose) and not g.at.LEFT then Around(g, nil, opts.core, nil, into) end
	-- A box of ours is held all the way round too: a window, and a box that shapes itself, by corners like
	-- its first; any other piece by small bare ones, unless it says which.
	if on and not g.at.LEFT then
		Around(g, on, opts.core, opts.corners or ((box.window or opts.shape) and "full" or "slim"))
	end
	for _, h in ipairs(g.all) do h.box, h.opts = box, opts end
	if opts.menu then box.menu = opts.menu end
	if box.foreign then
		if opts.size and not box.loose then HUD.Sized(box.foreign) end
		if not box.loose then Hook(g) end   -- (a window's own are HUD.GripFrame's)
		Follow(g)
		looker.Soon()
	else
		for _, h in ipairs(g.all) do
			h.on = on
			if h:GetParent() ~= on then h:SetParent(on) end
			Stand(h, on)
			Layer(h)
		end
		if g.fitted ~= on then
			g.fitted = on
			on:HookScript("OnSizeChanged", function(_, width, height)
				if g.on == on then Fit(g, width, height) end
			end)
		end
		Fit(g)
		-- A box that flows wears the size it kept; the one it has now is the one it was made at (a window's, its
		-- body's: the one it was made with, whatever look it has been in since).
		if opts.flow then
			local made, cw, ch = box.shyMade, Clear(box)
			-- (Docked `wide`, its width now is its host's: the width it was created with is its own.)
			local width = HUD.DockWide(box) and box.madeWidth or box:GetWidth() - cw
			g.made = g.made or (made and { made[1], made[2] }) or (box.foreign and opts.measure and { opts.measure() })
				or { width, box:GetHeight() - ch }
			Wear(g)
		else
			g.made = nil
		end
	end
	-- (Held anew while it wears the picked piece's holds: they go by what it says now.)
	if g.worn then HOLD.Look() end
	return g
end

-- A game window that is no piece of the screen (a window of the game's that an addon moves and keeps
-- itself: ShyTweaks' windows). Every corner and side scales it, as a window of ours. The grip only
-- sizes it; its owner keeps the place and the scale.
--   Shy.HUD.GripFrame(frame, {
--       title = "Character" | function() end,   -- what its corner calls it
--       id = "...",                             -- what its lock is kept under (unless the frame's name says)
--       size = true,                            -- sized instead, as the game's own corner sizes it
--                                               -- (a window the game lets the player resize), within its bounds
--       points = { "RIGHT", "BOTTOM", "BOTTOMRIGHT" } | function() end,   -- optional: only these handles
--                                               -- (a window hung from another by its other edges)
--       inside = true,                          -- its handles are its children (a window that closes when
--                                               -- the mouse is pressed anywhere but on it)
--       over = function() return region end,    -- optional: the region its handles stand on (the frame)
--       shown = function() return on end,       -- optional: no grip while false
--       held = function(frame, on) end,         -- a drag begins and ends: nothing may put it back meanwhile
--       kept = function(frame) end,             -- let go at a new size, anchored on the screen by its bottom
--                                               -- left corner: keep its place and scale (or, with `size`,
--                                               -- where the handle left it: keep its size)
--       shape = function(wider, taller, phase, point) end,   -- it shapes itself instead (a window that flows:
--                                               -- more of its inside, not a larger one): told how far the
--                                               -- handle went from where it was pressed, in its own units
--                                               -- (nil for a way that handle doesn't move), phase "start",
--                                               -- "drag" or "stop"; it sizes and keeps itself
--   })
--   Shy.HUD.ShapesItself(frame)   -- whether it does: whoever else would take hold of it to scale it leaves it be
local stand = setmetatable({}, { __mode = "k" })   -- frame -> its stand-in

function HUD.GripFrame(frame, opts)
	local box = stand[frame]
	if not box then
		-- A stand-in, as HUD.Adopt's: our fields on this table, the frame's methods forwarded.
		-- (One forwarder a method, kept: a stand-in is asked whether it shows every time the windows are looked at.)
		box = setmetatable({ id = opts.id or ("frame:" .. tostring(frame:GetName())), foreign = frame, loose = true, window = true, home = {} },
			{ __index = function(proxy, key)
				local value = frame[key]
				if type(value) ~= "function" then return value end
				local forward = function(_, ...) return frame[key](frame, ...) end
				rawset(proxy, key, forward)
				return forward
			end })
		stand[frame] = box
		HUD.Window(box)   -- what stands over the game's frames gives way under it, as under a window of ours
		-- Its handles come and go with it at once, not at the next look.
		local function Look()
			if HUD.WindowsChanged then HUD.WindowsChanged() end
			local g = byBox[box]
			if g then
				Follow(g)
				looker.Soon()
			end
		end
		frame:HookScript("OnShow", Look)
		frame:HookScript("OnHide", Look)
	end
	box.title = opts.title
	box.sizes = opts.size and true or nil
	return HUD.Grip(box, opts)
end

function HUD.ShapesItself(frame)
	local box = stand[frame]
	local g = box and byBox[box]
	return g ~= nil and g.opts ~= nil and g.opts.shape ~= nil
end

-- A flowing box whose size is planned rather than fixed (a home's width, a setting's rows: ShyThreat's meter): the
-- size it is made at from now on. It wears it at once unless the player kept a size of their own, and goes back to
-- it on "Reset size" or when a setup forgets the kept one.
function HUD.Made(box, width, height)
	local g = byBox[box]
	-- (A game frame that flows is told its size by its grip alone: the grip takes it now, whatever it had.)
	if g and (g.made or (box.foreign and g.opts and g.opts.flow)) then
		if g.made and abs(g.made[1] - width) < 0.5 and abs(g.made[2] - height) < 0.5 then
			Wear(g)
			return
		end
		g.made = { width, height }
		Wear(g)
		return
	end
	-- No grip yet (it is built as the box first shows, and takes the size it was made at then): the box wears the
	-- size now, unless the player kept one.
	box.shyMade = { width, height }
	if Act.HasSize(box) then return end
	HUD.WearMade(box)
end

function HUD.OwnWidth(box)
	local g = byBox[box]
	if not (g and g.made) or (g.opts.given and g.opts.given()) then return nil end
	if drag and drag.box == box and drag.mode == "flow" then return box:GetWidth() end
	local saved = Shy.core.db.hud[box.id]
	return saved and saved.w or g.made[1]
end

-- A flowing box no grip has taken hold of yet: the size it was made at (box.shyMade, its body's), with its look's
-- clearance round it (UI.Body); docked `tall`, as tall as its host all the same (`wide`, as wide).
function HUD.WearMade(box)
	local made = box.shyMade
	if not made or box.foreign then return end   -- (a game frame: its grip tells it, once it has one)
	local cw, ch = Clear(box)
	HUD.Resize(box, HUD.DockWide(box) or made[1] + cw, HUD.DockTall(box) or made[2] + ch)
	local how = box.grip
	if how and type(how.flow) == "function" then how.flow(box, made[1], made[2]) end
end

-- How a piece takes a size now: "flow" (any width and height it has room for), "size" (a game frame's own width
-- and height), "shape" (its owner lays it out for what is asked), "scale" (one shape, larger or smaller). Nil: none of
-- it, now.
-- Whether a piece has handles to be sized by now.
function HUD.HasGrip(box)
	local g = byBox[box]
	return g ~= nil and g.opts ~= nil and Mode(g) ~= nil
end

function HUD.SizeHow(box)
	local g = byBox[box]
	local how = g and g.opts and Mode(g) or nil
	if how then return how end
	-- (No handle of its own sizes it: it scales where its Size does.)
	if box.retired or box.still or box.leader or box.ownSize or Act.Busy(box) or not Act.Active(box) then return nil end
	return Act.Scalable(box) and "scale" or nil
end

-- A piece given a size by number (a typed field, a match), the way its handles give it one. width, height: on the
-- screen, in UIParent units, its face's (the panel round a game frame); nil keeps that way. Its top left corner
-- stays where it is (a scaled piece's middle does). A piece that only scales takes the nearest size it can: one
-- scale for both ways. Returns the width and height it has after, and how it took them (HUD.SizeHow); nil where it
-- can't be sized now.
function HUD.SizeTo(box, width, height)
	local how = not drag and HUD.SizeHow(box) or nil
	local _, _, fw, fh = Act.Rect(Act.Face(box))
	if not how or not fw or fw <= 0 or fh <= 0 then return nil end
	local g = byBox[box]
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local wider, taller = ((width or fw) - fw) / s, ((height or fh) - fh) / s   -- in its own units
	if how == "scale" then
		local k = (width or fw) / fw
		if height then k = width and (k + height / fh) / 2 or height / fh end
		Act.SetScale(box, box:GetScale() * k)
	elseif how == "flow" then
		local w, h = box:GetWidth(), box:GetHeight()
		if box.foreign then w, h = g.opts.measure() end
		local held = box.foreign and (g.opts.held and g.opts.held() or HUD.HousingOf(box.foreign)) or nil
		local hold = HUD.Hold(box, "BOTTOMRIGHT", held)
		g.flowed = { w, h }
		g.made = g.made or { w, h }
		local minW, minH, maxW, maxH = Bounds(g)
		KeepFlow(g, floor(max(minW, math.min(maxW, w + wider)) + 0.5), floor(max(minH, math.min(maxH, h + taller)) + 0.5))
		hold(true)
		Act.Moved(box)
	elseif how == "size" then
		local left, bottom, w, h = Act.Rect(box)
		if not left then return nil end
		local minW, minH, maxW, maxH = box.foreign:GetResizeBounds()
		local toW, toH = max(minW * s, w + wider * s), max(minH * s, h + taller * s)
		if maxW > 0 then toW = math.min(maxW * s, toW) end
		if maxH > 0 then toH = math.min(maxH * s, toH) end
		KeepSize(box, left, bottom + h - toH, toW, toH, "BOTTOMRIGHT")
	else
		local shape = g.opts.shape
		shape(0, 0, "start", "BOTTOMRIGHT")
		shape(wider, taller, "stop", "BOTTOMRIGHT")
		Shy:Fire("SHY_HUD_MOVED", box)
	end
	local _, _, nw, nh = Act.Rect(Act.Face(box))
	return nw, nh, how
end

-- Defers Wear/WearMade on hidden boxes until they next show, avoiding layout work on closed windows.
local Rewear = { due = setmetatable({}, { __mode = "k" }), hooked = setmetatable({}, { __mode = "k" }) }
function Rewear.Now(box)
	if box.maxed then return end
	local g = byBox[box]
	if g and g.made then
		Wear(g)
	elseif box.shyMade and not Act.HasSize(box) then
		HUD.WearMade(box)
	end
end
function Rewear.Shown(box)
	if not Rewear.due[box] then return end
	Rewear.due[box] = nil
	Rewear.Now(box)
end
function Rewear.Defer(box)
	if box:IsVisible() or (not Rewear.hooked[box] and InCombatLockdown() and box:IsProtected()) then
		Rewear.due[box] = nil
		return false
	end
	Rewear.due[box] = true
	if not Rewear.hooked[box] then
		Rewear.hooked[box] = true
		box:HookScript("OnShow", Rewear.Shown)
	end
	return true
end

-- Restores a flowing box's saved/default size whenever HUD.Apply places it.
-- Closed windows defer Wear until OnShow via Rewear.
hooksecurefunc(HUD, "Apply", Shy.Clocked("grip: a box applied", function(box)
	local g = byBox[box]
	if not (g and g.made) then return end
	if box.window and not box.foreign and Rewear.Defer(box) then return end
	local from, w, h = debugprofilestop(), box:GetSize()
	Wear(g)
	local took = debugprofilestop() - from
	if took >= Shy.HITCH.item then
		local nw, nh = box:GetSize()
		Shy.Spike("grip: a box applied", took, ("%s, %.0f x %.0f to %.0f x %.0f"):format(tostring(box.id or box.title), w, h, nw, nh))
	end
end))

Shy:On("SHY_HUD_LOCK", function()
	for box, g in pairs(byBox) do
		Refresh(g)
		if g.at then
			for _, h in pairs(g.at) do Refresh(h) end
		end
		if box.foreign then Follow(g) else SyncShown(g) end
	end
	if over then
		Refresh(over)
		Say(over)
	end
end)

Shy:On("SHY_HUD_MOVED", function(box)
	if type(box) ~= "table" or not (box.dock and (box.dock.tall or box.dock.wide)) or Act.Docked(box) then return end
	local g = byBox[box]
	if not (g and g.made) then return end
	if box.window and not box.foreign and Rewear.Defer(box) then return end
	local hold = HUD.Hold(box, "BOTTOMRIGHT")
	if Wear(g) then hold(true) end
end)

Shy:On("SHY_BODY", function(box)
	if type(box) ~= "table" or box.maxed then return end
	local g = byBox[box]
	if not ((g and g.made) or box.shyMade) then return end
	if not Rewear.Defer(box) then Rewear.Now(box) end
end)

-- A locked piece was pressed to drag it: its corner shows the padlock for a moment, with a gleam.
function HUD.OnLocked(box)
	if not (HUD.LockHints and HUD.LockHints()) then return end
	local g = byBox[box]
	if not g or not g:IsShown() or not Mode(g) then return end
	Dress(g)
	g.flash = 1
	Fade(g, 1)
	local told = {}
	g.told = told
	C_Timer.After(TELL, function()
		if g.told ~= told then return end
		g.told = nil
		Refresh(g)
	end)
end

-- Held by the screen's lock, a piece shows a padlock in its bottom right corner while the mouse is anywhere on it,
-- where its corner's own stands. It only shows: it takes no mouse, and a button under it keeps its press. Where
-- each held piece stands is read once a moment at most, while the screen is locked and the mouse moves; nothing at
-- all while it is open. HUD.LockMark(region, on): a region of a held piece's own (a chat's shell) counts as on it.
local Mark = { AGE = 1, at = -1, n = 0, rects = {}, extra = {} }
function Mark.Frame()
	if Mark.f then return Mark.f end
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("HIGH")
	f:SetSize(LOCK_ART, LOCK_ART)
	f:EnableMouse(false)
	f.lock = f:CreateTexture(nil, "OVERLAY")
	UI.Mipped(f.lock, LOCK)
	f.lock:SetAllPoints()
	Theme.Tint(f.lock, UI.colors.text)
	f:Hide()
	Mark.f = f
	return f
end
function Mark.Keep(region, box)
	local l, b, w, h = Act.Rect(region)
	if not l then return end
	local n = Mark.n + 1
	local r = Mark.rects[n] or {}
	Mark.rects[n] = r
	r.box, r.region, r[1], r[2], r[3], r[4] = box, region, l, b, w, h
	Mark.n = n
end
function Mark.Read()
	Mark.n = 0
	HUD.Each(function(box)
		if box.leader or box.window or box.free or not HUD.IsHeld(box) then return end
		Mark.Keep(Act.Face(box), box)
	end)
	for region in pairs(Mark.extra) do Mark.Keep(region, region) end
	Mark.at, Mark.dirty = GetTime(), false
end
function Mark.Hide()
	if not Mark.on then return end
	Mark.on = nil
	Mark.f:Hide()
end
Mark.Look = function()
	if not (HUD.LockHints and HUD.LockHints()) or not HUD.Holding() or over or drag then return Mark.Hide() end
	if Mark.dirty or GetTime() - Mark.at > Mark.AGE then Mark.Read() end
	local x, y = Shy.Hover.Cursor()
	local s = UIParent:GetEffectiveScale()
	x, y = x / s, y / s
	-- The smallest held piece under the mouse that shows: the one it is on.
	local best, most
	for i = 1, Mark.n do
		local r = Mark.rects[i]
		local l, b, w, h = r[1], r[2], r[3], r[4]
		if x >= l and x <= l + w and y >= b and y <= b + h and (not most or w * h < most) then
			local shown = r.region:IsVisible()
			if not issecretvalue(shown) and shown then best, most = r, w * h end
		end
	end
	if not best then return Mark.Hide() end
	if Mark.on == best.region and Mark.f:IsShown() then return end
	Mark.on = best.region
	local f = Mark.Frame()
	f:ClearAllPoints()
	f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", best[1] + best[3] - ELBOW, best[2] + ELBOW)
	f:Show()
end
Mark.Active = function() return Mark.on ~= nil or (HUD.LockHints ~= nil and HUD.LockHints() and HUD.Holding() and not over and not drag) end
if Shy.Hover and Shy.Hover.OnCursor then Shy.Hover.OnCursor(Mark.Look, Mark.Active) end
Shy:On("SHY_HUD_LOCK", function(on)
	Mark.dirty = true
	if not on or not (HUD.LockHints and HUD.LockHints()) then Mark.Hide() end
end)
Shy:On("SHY_HUD_LAYOUT", function()
	Mark.dirty = true
	Mark.Hide()
end)
Shy:On("SHY_HUD_MOVED", function() Mark.dirty = true end)
Shy:On("SHY_HUD_RESIZED", function() Mark.dirty = true end)
function HUD.LockMark(region, on)
	Mark.extra[region] = on and true or nil
	Mark.dirty = true
end
-- (For a test: the region the mark stands on, or nil, and the mark.)
function HUD.LockMarked() return Mark.on, Mark.f end

-- The drag handle. A piece made with `grab = true` (HUD.Create), or given to HUD.Grab, is small or covered by its
-- own buttons, so little of it can be pressed to drag it. Three vertical strips, drawn as the look's separator is
-- (UI.Divider), stand just outside one end of it while the mouse is on the piece or on the strips. They are one
-- frame, shared: it stands by the piece under the mouse.
--   - It comes up only out of Edit Mode (there the piece's outline drags it), while the screen's lock doesn't hold
--     the piece, the piece can be moved (Grab.Can), and nothing else is in hand.
--   - It stands at the piece's left end. If the screen ends there, or another piece or a game frame stands where the
--     handle would (HUD.Clear), it stands at the right end. With no room at either end the piece has none.
--   - A left press drags the piece as a press on a frame given to HUD.Manage does (Act.Press): the same threshold,
--     snapping, docking and saving. A right click opens the piece's menu. It has no tooltip and no mouse wheel.
--   - Under the mouse, and while its press drags the piece, the strips wear the accent and the cursor is the game's
--     move cursor.
function Grab.Build()
	local f = CreateFrame("Frame", nil, UIParent)
	Grab.frame = f
	f:SetWidth(Grab.WIDE)
	f:EnableMouse(true)
	f:Hide()
	-- Two sets of the same strips: at rest, and in the accent over them. Each set fades as one, on a frame that
	-- takes no mouse.
	f.art = CreateFrame("Frame", nil, f)
	f.art:SetAllPoints()
	f.art:SetAlpha(0)
	f.glow = CreateFrame("Frame", nil, f)
	f.glow:SetAllPoints()
	f.glow:SetFrameLevel(f.art:GetFrameLevel() + 1)
	f.glow:SetAlpha(0)
	f.rest, f.hot = {}, {}
	for i = 1, 3 do
		f.rest[i] = UI.Divider(f.art, Grab.TONE)
		f.hot[i] = UI.Divider(f.glow, Grab.HOT)
		f.rest[i]:Dress()
		f.hot[i]:Dress()
	end
	f:SetScript("OnEnter", Grab.Enter)
	f:SetScript("OnLeave", Grab.Leave)
	f:SetScript("OnMouseDown", Grab.Down)
	f:SetScript("OnMouseUp", Grab.Up)
	-- Its piece was hidden with the handle up: no OnLeave comes.
	f:SetScript("OnHide", function()
		if Grab.box then Grab.Away() end
	end)
	return f
end

-- Lit: the mouse is on the handle, or a press on it is dragging its piece.
function Grab.Lit()
	local box = Grab.box
	return box ~= nil and (Grab.over == true or (Grab.held == true and HUD.IsDragging(box)))
end

-- The game's move cursor while the handle is lit.
function Grab.Point(on)
	if Grab.pointing == on then return end
	Grab.pointing = on
	if on then
		SetCursor(Grab.CURSOR)
	elseif not pointed then   -- (a sizing handle has set its own cursor since: that one stays)
		SetCursor(nil)
		ResetCursor()
	end
end

Grab.Animate = Shy.Clocked("grip: the drag handle fading", function(f, elapsed)
	local step = elapsed / FADE
	local show, lit, showTo, litTo = Grab.show, Grab.lit, Grab.showTo, Grab.litTo
	if show < showTo then show = math.min(showTo, show + step) elseif show > showTo then show = max(showTo, show - step) end
	if lit < litTo then lit = math.min(litTo, lit + step) elseif lit > litTo then lit = max(litTo, lit - step) end
	Grab.show, Grab.lit = show, lit
	f.art:SetAlpha(show * (Grab.REST + (1 - Grab.REST) * lit))
	f.glow:SetAlpha(show * lit)
	if show ~= showTo or lit ~= litTo then return end
	f:SetScript("OnUpdate", nil)
	if show == 0 then Grab.Away() end
end)

-- Fades the strips to `showTo` (1 up, 0 away) and the accent to whether the handle is lit now.
function Grab.Set(showTo)
	local f = Grab.frame
	if not (f and Grab.box) then return end
	local lit = Grab.Lit()
	Grab.Point(lit)
	Grab.showTo, Grab.litTo = showTo, lit and 1 or 0
	if Grab.show ~= Grab.showTo or Grab.lit ~= Grab.litTo then f:SetScript("OnUpdate", Grab.Animate) end
end

-- Hidden at once, standing by no piece.
function Grab.Away()
	local f = Grab.frame
	Grab.box, Grab.side, Grab.over, Grab.held = nil, nil, nil, nil
	Grab.show, Grab.lit, Grab.showTo, Grab.litTo = 0, 0, 0, 0
	Grab.Point(false)
	if not f then return end
	f:SetScript("OnUpdate", nil)
	f.art:SetAlpha(0)
	f.glow:SetAlpha(0)
	if f:IsShown() then f:Hide() end
end

-- Whether a piece can be dragged by a handle now, as HUD.Manage would let its own face drag it.
function Grab.Can(box)
	if box.retired or box.still or box.leader or box.carried or box.docked then return false end
	return Act.Active(box) and not Act.Busy(box) and not Act.IsLocked(box)
end

-- How far the handle stands off the piece's end at `side`: past the reach of the side that sizes the piece there.
function Grab.Off(box, side)
	local g = byBox[box]
	local edge = g and g.at and g.at[side]
	return max(Grab.OFF, edge and Past(edge, g) + 1 or 0)
end

-- Whether a point (UIParent units) is on the piece or on the handle at `side`, `pad` allowed all round. `side`
-- "ANY": the handle's place at either end counts.
function Grab.On(box, r, x, y, side, pad)
	local l, b, w, h = r[1], r[2], r[3], r[4]
	if y < b - pad or y > b + h + pad then return false end
	local left, right = l, l + w
	if side ~= "RIGHT" then left = l - (Grab.Off(box, "LEFT") + Grab.WIDE) * r.s end
	if side ~= "LEFT" then right = right + (Grab.Off(box, "RIGHT") + Grab.WIDE) * r.s end
	return x >= left - pad and x <= right + pad
end

-- The end the handle stands at: the left, unless the screen ends there or a piece or game frame stands where the
-- handle would. Then the right, by the same test. False: neither end has room.
function Grab.Side(box, r)
	local l, b, w, h = r[1], r[2], r[3], r[4]
	local reach = (Grab.Off(box, "LEFT") + Grab.WIDE) * r.s
	if l - reach >= 0 and HUD.Clear(l - reach, b, l, b + h, box) then return "LEFT" end
	reach = (Grab.Off(box, "RIGHT") + Grab.WIDE) * r.s
	if l + w + reach <= UIParent:GetWidth() and HUD.Clear(l + w, b, l + w + reach, b + h, box) then return "RIGHT" end
	return false
end

-- Whether the mouse is on the world or on the piece itself. A window or another piece under the mouse keeps the
-- mouse, and the handle doesn't come up over it. Asked again at most every ASK seconds for a piece refused.
function Grab.Free(box)
	local now = GetTime()
	if Grab.kept == box and now - Grab.keptAt < Grab.ASK then return false end
	local f, face = GetMouseFoci()[1], Act.Face(box)
	if f == nil or f == WorldFrame then return true end
	for _ = 1, Grab.DEPTH do
		if f == box or f == face then return true end
		-- (A sealed aura button errors on any call, and IsForbidden is false for it: Shy.Sealed tells.)
		if f == UIParent or f:IsForbidden() or Shy.Sealed(f) then break end
		f = f:GetParent()
		if not f then break end
	end
	Grab.kept, Grab.keptAt = box, now
	return false
end

-- Three strips about the handle's middle, STEP screen pixels apart. `tall`: the piece's height, in its own units.
-- (A divider lays itself again only when its place, height or the pixel size changed.)
function Grab.Lay(tall)
	local f = Grab.frame
	local per = UI.Per(f)
	local px = per and per > 0 and 1 / per or 1
	local high = math.min(tall, Grab.MOST) * Grab.TALL
	for i = 1, 3 do
		local x = Grab.WIDE / 2 + (i - 2) * Grab.STEP * px
		f.rest[i]:Lay(x, high)
		f.hot[i]:Lay(x, high)
	end
end

-- The handle stood by `box`, at the end its rect `r` says, not yet seen (Grab.Come fades it in). It is a child of
-- the box: it moves, scales, fades and hides with it.
function Grab.Stand(box, r)
	local f = Grab.frame or Grab.Build()
	if Grab.box then Grab.Away() end
	local face, side = Act.Face(box), r.side
	local off = Grab.Off(box, side)
	Grab.box, Grab.side = box, side
	f:SetParent(box)
	f:ClearAllPoints()
	if side == "LEFT" then
		f:SetPoint("TOPRIGHT", face, "TOPLEFT", -off, 0)
		f:SetPoint("BOTTOMRIGHT", face, "BOTTOMLEFT", -off, 0)
	else
		f:SetPoint("TOPLEFT", face, "TOPRIGHT", off, 0)
		f:SetPoint("BOTTOMLEFT", face, "BOTTOMRIGHT", off, 0)
	end
	f:SetFrameStrata(box:GetFrameStrata())
	f:SetFrameLevel(box:GetFrameLevel() + RISE)
	f:Show()
	Grab.Lay(r[4] / r.s)
end

function Grab.Come(box, r)
	if Grab.box ~= box then Grab.Stand(box, r) end
	Grab.Set(1)
end

function Grab.Go()
	if not Grab.box then return end
	-- (A hidden frame runs no fade.)
	if not Grab.frame:IsVisible() then return Grab.Away() end
	Grab.Set(0)
end

-- Where each piece that has a handle stands: its face, in UIParent units, and its scale on the screen. Only pieces
-- that show. Every side is picked again after a read: a neighbour may have come, gone or moved with no event.
-- Read when a piece moved (Grab.Dirty) and every AGE seconds while the mouse moves.
function Grab.Read()
	local rects = Grab.rects
	for box in pairs(Grab.asked) do
		local l, b, w, h
		if box:IsVisible() and (Shy.Alpha(box) or 0) > 0.05 then l, b, w, h = Act.Rect(Act.Face(box)) end
		local r = rects[box]
		if l and w > 0 and h > 0 then
			if not r then
				r = {}
				rects[box] = r
			end
			r[1], r[2], r[3], r[4], r.side = l, b, w, h, nil
			r.s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		elseif r then
			rects[box] = nil
		end
	end
	Grab.at, Grab.dirty = GetTime(), false
end

function Grab.Dirty()
	Grab.dirty = true
end

-- Which piece the mouse is on, and whether the handle stands by it. Runs on each frame the cursor moved
-- (Shy.Hover.OnCursor) and when a piece moved. With no piece asking for a handle it does nothing.
Grab.Look = function()
	if Grab.n == 0 then return end
	local up = Grab.box
	-- Its piece is in hand: the handle stays as it is until the piece is let go.
	if up and HUD.IsDragging(up) then return end
	if HUD.IsUnlocked() or HUD.InHand() then return Grab.Go() end
	if Grab.dirty or GetTime() - Grab.at > Grab.AGE then Grab.Read() end
	local x, y = Shy.Hover.Cursor()
	local s = UIParent:GetEffectiveScale()
	x, y = x / s, y / s
	-- The piece it stands by: it stays while the mouse is on the piece or the handle, or PAD off them.
	local r = up and Grab.rects[up]
	if r and Grab.Can(up) then
		if r.side == nil then r.side = Grab.Side(up, r) end
		if r.side ~= Grab.side then
			-- (Its end has no room any more: gone at once. It may come up at the other end below.)
			Grab.Away()
			up = nil
		elseif Grab.over or Grab.On(up, r, x, y, r.side, Grab.PAD) then
			return Grab.Come(up, r)
		end
	end
	-- Another piece: the mouse is on it, or where its handle would stand.
	for box, at in pairs(Grab.rects) do
		if box ~= up and at.side ~= false and Grab.On(box, at, x, y, at.side or "ANY", 0) and Grab.Can(box) then
			if at.side == nil then at.side = Grab.Side(box, at) end
			if at.side and Grab.On(box, at, x, y, at.side, 0) and Grab.Free(box) then return Grab.Come(box, at) end
		end
	end
	Grab.Go()
end

function Grab.Enter()
	local box = Grab.box
	-- (Something else is in hand: the handle doesn't light as the mouse passes.)
	if not box or (HUD.InHand() and not HUD.IsDragging(box)) then return end
	Grab.over = true
	Grab.Set(1)
end

-- The accent goes. Whether the strips stay is Grab.Look's to say as the mouse moves on.
function Grab.Leave()
	if not Grab.over then return end
	Grab.over = nil
	Grab.Set(Grab.showTo)
end

function Grab.Down(_, button)
	local box = Grab.box
	if button ~= "LeftButton" or not box then return end
	Grab.held = Act.Press(box)
end

-- The menu opens from the piece, as a right click on the piece does: a menu closes when its owner hides, and the
-- handle hides once the mouse has left it for the menu.
function Grab.Up(_, button)
	local box = Grab.box
	if button == "LeftButton" then
		Act.LetGo()
		Grab.held = nil
		Grab.Set(Grab.showTo)
	elseif button == "RightButton" and box and not HUD.InHand() and not HUD.WasDragged(box) then
		Act.Menu(box, box)
	end
end

function HUD.Grab(box, on)
	if box.foreign then return end   -- (a game frame's children are the game's to lay out: none for it)
	on = on ~= false
	box.grab = on or nil
	if (Grab.asked[box] ~= nil) == on then return end
	Grab.asked[box] = on or nil
	Grab.n = Grab.n + (on and 1 or -1)
	Grab.dirty = true
	if on then return end
	Grab.rects[box] = nil
	if Grab.box == box then Grab.Away() end
end

function HUD.Grabbed()
	if not Grab.box then return nil end
	return Grab.box, Grab.side, Grab.frame
end

Grab.Active = function() return Grab.box ~= nil or (Grab.n > 0 and not HUD.IsUnlocked() and not HUD.InHand()) end
if Shy.Hover and Shy.Hover.OnCursor then Shy.Hover.OnCursor(Grab.Look, Grab.Active) end
-- The screen locked, or Edit Mode opened or closed: no handle is left up.
Shy:On("SHY_HUD_LOCK", function()
	Grab.Dirty()
	Grab.Away()
end)
Shy:On("SHY_HUD_LAYOUT", function()
	Grab.Dirty()
	Grab.Away()
end)
-- A piece taken in hand, or sized by a handle: its own drag handle stays, any other piece's goes.
Shy:On("SHY_HUD_MOVING", function()
	local box = Grab.box
	if not box then return end
	if HUD.IsDragging(box) then Grab.Set(1) else Grab.Go() end
end)
-- A piece let go, placed or sized: the rects are read again, and a handle whose piece went from under the mouse
-- goes with no wait for the mouse to move.
Shy:On("SHY_HUD_MOVED", function()
	Grab.Dirty()
	if not Grab.box or HUD.IsDragging(Grab.box) then return end
	Grab.held = nil
	Grab.Set(Grab.showTo)
	Grab.Look()
end)
for _, event in ipairs({ "SHY_HUD_RESIZED", "SHY_HUD_SCALED", "SHY_HUD_PLACES" }) do
	Shy:On(event, Grab.Dirty)
end

-- Boxes of ours: the frame that wears the brackets, once it does. A look other than the forged one puts
-- them away, but the housing is still there to be held.

local function Bracketed(frame)
	local brackets = frame.shyBrackets
	if brackets == nil or brackets[4] == nil then return false end
	if brackets[4]:IsShown() then return true end
	local look = frame.shyLook
	return look ~= nil and look.look ~= nil and not Shy.UI.LookSays("forged", look.look)
end

local TRIES = 3   -- times a box with no brackets yet is looked at again as it shows
local soon, Soon

-- (One box looked at; made once, and nothing made for a box with no handles of its own.)
local Scanned = { NONE = {} }
function Scanned.One(box)
	-- Made with `grab`: it has a drag handle.
	if box.grab and not Grab.asked[box] then HUD.Grab(box, true) end
	-- What the box was made with (`grip` in its definition): false for none, a table for how it is held.
	local how = box.grip
	if box.foreign or byBox[box] or how == false or (box.ownSize and not how) then return end
	local on = how and how.over or (Bracketed(box) and box) or nil
	for _, frame in ipairs(handles[box] or Scanned.NONE) do
		if not on and Bracketed(frame) then on = frame end
	end
	-- A box that says how it is held needs no brackets to be found by.
	if how and not on then on = box end
	if on then
		local opts = how or {}
		opts.over = on
		HUD.Grip(box, opts)
	elseif not waiting[box] then
		-- A panel built as the box first shows.
		waiting[box] = 0
		box:HookScript("OnShow", function(self)
			if byBox[self] or waiting[self] >= TRIES then return end
			waiting[self] = waiting[self] + 1
			Soon()
		end)
	end
end

local function Scan()
	soon = nil
	HUD.Each(Scanned.One)
end

function Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Scan)
end

hooksecurefunc(HUD, "Create", Soon)
hooksecurefunc(HUD, "Manage", function(box, frame)
	if box.foreign or not frame or frame == box then return end
	handles[box] = handles[box] or {}
	table.insert(handles[box], frame)
	Soon()
end)

Shy:On("SHY_LOGIN", Soon)
Shy:On("SHY_HUD_LAYOUT", function()
	if drag then Release() end
	Everywhere()
	HOLD.Look()
end)
EventRegistry:RegisterCallback("EditMode.Enter", Everywhere, grips)
EventRegistry:RegisterCallback("EditMode.Exit", Everywhere, grips)

-- /shy grip: what the mouse is on and how every grip stands, to copy when a corner doesn't answer.
local function Named(frame)
	if not frame then return "nothing" end
	if frame:IsForbidden() then return "a forbidden frame" end
	return ("%s (%s %d)"):format(frame:GetDebugName() or "?", tostring(frame:GetFrameStrata()), frame:GetFrameLevel())
end

local function Whole(value)
	if type(value) ~= "number" or issecretvalue(value) then return "?" end
	return tostring(floor(value + 0.5))
end

function HUD.GripReport()
	local lines, under = {}, {}
	for _, frame in ipairs(GetMouseFoci()) do under[#under + 1] = Named(frame) end
	lines[1] = "under the mouse: " .. (#under > 0 and table.concat(under, ", ") or "the world")
	lines[2] = ("the corner takes the mouse %d in and %d out, its arms %d further and %d deep; a side its border, %d in and %d out; the movers are %s")
		:format(CORE, OUT, ARM, DEPTH, BORDER, PAST, HUD.IsUnlocked() and "out" or "away")
	for _, g in ipairs(grips) do
		local box = g.box
		local piece = box.foreign or g.on
		lines[#lines + 1] = ("%s: %s%s, %s, grip %s %s, at %s %s, %s by %s at scale %.2f; piece %s"):format(
			tostring(box.id), Mode(g) or "off", Act.IsLocked(box) and " locked" or "",
			g:IsVisible() and "on screen" or (g:IsShown() and "shown, its parent hidden" or "hidden"),
			tostring(g:GetFrameStrata()), Whole(g:GetFrameLevel()), Whole(g:GetLeft()), Whole(g:GetBottom()),
			Whole(g:GetWidth()), Whole(g:GetHeight()), g:GetEffectiveScale(), Named(piece))
		-- The rest of a sized piece's hold, each with the layer it stands on.
		for i = 2, #g.all do
			local h = g.all[i]
			lines[#lines + 1] = ("   %s: %s, %s %s, at %s %s, %s by %s"):format(h.point,
				h:IsShown() and "shown" or "hidden", tostring(h:GetFrameStrata()), Whole(h:GetFrameLevel()),
				Whole(h:GetLeft()), Whole(h:GetBottom()), Whole(h:GetWidth()), Whole(h:GetHeight()))
		end
	end
	if #grips == 0 then lines[#lines + 1] = "no piece has a grip yet" end
	local worn, squares = HUD.Marks()
	if worn then
		lines[#lines + 1] = ("the picked piece's holds: on %s, %d marks, a corner %d pixels across, a side %d either way of the line")
			:format(tostring(worn.id), squares, HOLD.CORNER, HOLD.SIDE)
		for _, h in ipairs(HOLD.all) do
			lines[#lines + 1] = ("   %s: %s, %s %s, at %s %s, %s by %s"):format(h.point,
				h:IsShown() and "shown" or "hidden", tostring(h:GetFrameStrata()), Whole(h:GetFrameLevel()),
				Whole(h:GetLeft()), Whole(h:GetBottom()), Whole(h:GetWidth()), Whole(h:GetHeight()))
		end
	end
	local stood, where = HUD.Grabbed()
	lines[#lines + 1] = ("the drag handle: %d pieces have one; %s"):format(Grab.n,
		stood and ("by %s at its %s end"):format(tostring(stood.id), where) or "away")
	lines[#lines + 1] = ("cursor: %s; the game's put out of sight: %s; cursor size setting %s; arrow %s wide"):format(
		arrow:IsShown() and ("drawn for " .. tostring(arrow.point)) or "the game's own", BLANK .. " " .. tostring(arrow.hid),
		tostring(C_CVar.GetCVar("cursorSizePreferred")), Whole(arrow.tex:GetWidth()))
	return table.concat(lines, "\n")
end

-- A change of look repaints accent strokes; handles not under the mouse must stay dark (Repaint can leave
-- edge lines lit at full color while h.art still thinks it faded out, or the reverse).
Shy:On("SHY_THEME", function()
	for _, g in ipairs(grips) do
		for _, h in ipairs(g.all) do
			if Lit(h) then
				Dress(h)
				Refresh(h)
			elseif h.level ~= 0 or h.target ~= 0 or (h.flash or 0) > 0 then
				-- (Only one still lit or fading: a dark one is at rest, its art at nothing, no driver on it.)
				h.target, h.level = 0, 0
				h.art:SetAlpha(0)
				h:SetScript("OnUpdate", nil)
			end
		end
	end
	-- (The border a look draws may be another thickness: the holds' marks are sized again.)
	HOLD.Look()
	-- The drag handle's strips take the new look's separator and colors.
	local f = Grab.frame
	if f then
		for i = 1, 3 do
			f.rest[i]:Dress()
			f.hot[i]:Dress()
		end
	end
end)

-- (For finding faults: what the corner grips are doing. Not listed.)
Shy.Command("grip", nil, function()
	UI.ShowCopyBox("Corner grips", HUD.GripReport())
end)
