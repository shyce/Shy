-- Resizing HUD pieces and windows with the mouse, and the handle that drags small pieces.
--
-- A piece's "grip" is eight handles: four corners and four sides. Dragging one resizes the piece while the opposite
-- edges stay put. The moving edges snap like a dragged piece does (screen, other pieces, grid); Shift turns that off.
-- A right click opens the piece's menu. On a locked piece the sides are hidden and a corner shows a padlock.
--
-- There are four ways to resize (Mode):
--   scale   changes the box's scale. The default for our boxes. Snaps at 100%.
--   flow    changes width and height, and the piece lays itself out again
--   size    sets a game frame's width and height, within its resize bounds
--   shape   a function given by the piece (opts.shape) handles the drag
--
-- A box made by HUD.Create or UI.Window gets its grip by itself, once it has corner brackets or a `grip` table:
--   Shy.HUD.Create{ ..., grip = false }   no handles
--   Shy.HUD.Create{ ..., grip = { flow = true } }
--   Shy.HUD.Grip(box, opts)               the same for a box made earlier, or for an adopted game frame
--
-- The grip table for our boxes. Sizes are in the box's units; a window's are those of its body (UI.Body).
--   flow      true: the content is anchored to the box and follows. Or function(box, width, height) that lays it out.
--             It's called on every step of a drag, when a saved size is applied and on "Reset size".
--   min, max  { width, height }. min defaults to the size it was made at, max (each may be nil) to the screen's.
--   wide      true: the player only sets the width. The height comes from HUD.Made.
--   given     function(): true while something else sets its size. It has no handles then.
--   shape     function(wider, taller, phase, point): how much bigger the handle at `point` asks the box to be since the
--             drag began. wider or taller is nil if the handle doesn't move that way. phase: "start", "drag" or "stop".
--             Either resize the box here (with HUD.Hold to keep the other edges still), or return the width and height
--             it will take on release, in UIParent units, to show an outline of that size.
--   over      the frame the handles are on (default: the one with the brackets)
--   points    the handles to offer, as a list or a function returning one: { "BOTTOM", "BOTTOMRIGHT" }. Default all.
--   corners   "full": all large, except the top right. The default for windows and shape. "slim": only the bottom
--             right one is large. The default otherwise. "foot": both bottom ones are large.
--   core      the size of a large corner's square (default 16)
--   past      how far outside the edge a side still takes the mouse
--   hung      the point a carried box is anchored to its carrier by. It scales around that point.
--   tip       the tooltip, a string or a function (default "Drag to resize.")
--   menu      function(root): entries on top of the box's menu
--
-- For an adopted game frame, also:
--   size      true: drag its width and height
--   over      function(): the region to put the handles on, or nil for none (default: the frame)
--   shown     function(): false hides the handles
--   seen      function(): the frame whose alpha tells whether the piece is visible (default: the piece)
--   above     function(point): a frame that covers that part of the piece, which the handle must be above
--   measure, held   with flow: function() returning its width and height, and function() returning the region whose
--             edges must stay still
--   square    with flow: keep it square
--
--   Shy.HUD.GripNow(box)                  give a new box its grip and its saved size now. Otherwise that's a frame later,
--                                         after the content was laid out for the default size.
--   Shy.HUD.Grip(box) -> grip or nil      the bottom right handle. grip.at[point]: the others. grip.all: a list.
--   grip:Follow()                         update the handles now, after what a function above returns has changed
--   Shy.HUD.GripFrame(frame, opts)        handles for a game window that isn't a HUD piece (see there)
--   Shy.HUD.ShapesItself(frame) -> bool   whether such a window has `shape`, so nothing else should scale it
--   Shy.HUD.GripPast(button, on)          handles normally let a small button below them have the mouse. Not this one.
--   Shy.HUD.Hold(box, point) -> hold      keep the edges a handle at `point` doesn't move. Call hold() after each
--                                         resize and hold(true) after the last one, which saves the place.
--   Shy.HUD.Made(box, width, height)      change the default size of a flowing box. It's applied unless the player has
--                                         a saved size.
--   Shy.HUD.OwnWidth(box)                 a flowing box's width: the one being dragged, the saved one, or the default.
--                                         nil if it doesn't flow.
--   Shy.HUD.SizeHow(box)                  "scale", "flow", "size" or "shape". nil: it can't be resized now
--   Shy.HUD.SizeTo(box, width, height)    resize it without a handle (see there)
--   Shy.HUD.HasGrip(box)                  whether its handles work now
--   Shy.HUD.Sizing()                      whether a handle is being dragged, whether an outline shows, and the box
--   Shy.HUD.OnLocked(box)                 show the padlock for a moment, after the player tried to move a locked piece
--   Shy.HUD.LockMark(region, on)          treat a region as part of a locked piece for the padlock under the mouse
--   Shy.HUD.GripReach()                   how far the Edit Mode handles reach: a side's distance, a corner's size
--   Shy.HUD.GripCursor()                  the cursor drawn now: the handle's point, its rotation, its frame, or nil
--   Shy.HUD.GripReport()                  a text that lists every grip, for /shy grip
--
-- In Edit Mode the picked piece gets eight other handles instead of the usual (HOLD): blocks on the corners of its
-- outline and bars on the sides, sized in screen pixels.
--   Shy.HUD.Marks()                       the piece that has them or nil, how many show, and the handles by point
--
-- The drag handle is three strips beside a piece that's too small, or too full of buttons, to be dragged by itself.
--   Shy.HUD.Create{ ..., grab = true }    give a piece one
--   Shy.HUD.Grab(box, on)                 the same for a box made earlier. false removes it.
--   Shy.HUD.Grabbed()                     the piece it's beside now, the side ("LEFT" or "RIGHT") and its frame, or nil
--
-- The textures Grip and GripLock are drawn for the bottom right corner. The strokes are mirrored for other corners.

local Shy = Shy
local HUD, UI, Theme, B = Shy.HUD, Shy.UI, Shy.Theme, Shy.Brand
local Act = HUD.Act
local abs, floor, max, sqrt = math.abs, math.floor, math.max, math.sqrt

local GRIP, LOCK = Shy.MEDIA .. "Grip", Shy.MEDIA .. "GripLock"
local ART, LOCK_ART = 16, 8     -- the size of the strokes and of the padlock
local ELBOW = 3.2               -- from the piece's corner to the art, past the bracket's lines
-- A large corner takes the mouse in an L: a square, and an arm along each edge.
local CORE, OUT = 16, 4         -- the square's size, and how far it reaches outside the piece
local ARM, DEPTH = 14, 6        -- an arm's length, and how far it reaches into the piece
local BORDER, PAST = 3, 2       -- how far a side reaches in and out. BORDER is also the lit line's width.
local WINDOW_PAST = 4           -- PAST for windows
local SMALL = 8                 -- a small corner's square, which leaves room for buttons in a header
local MIN_SIDE = 6              -- a side shorter than this between its corners is hidden
local GLOW = 30
local FADE, FLASH = 0.12, 0.4   -- seconds: the light fading in, and the flash when a locked piece is dragged
local REST = 0.3                -- seconds before the tooltip
local TELL = 0.9                -- seconds the padlock stays after a locked piece is dragged
local LOCKED = "Your screen is locked. Click the padlock by your minimap to unlock it."
local RISE = 40                 -- frame levels above the piece
local OVER = 10                 -- frame levels above opts.above and a game window's children
local POLL = 0.25               -- seconds between looks at the game frames that have handles

local BRACKET = { TOPLEFT = 1, TOPRIGHT = 2, BOTTOMLEFT = 3, BOTTOMRIGHT = 4 }   -- indexes in UI.BRACKETS
-- The game only has a resize cursor for one diagonal, and SetCursor draws other files as a black square. So a handle
-- hides the cursor and draws the game's arrow texture at the mouse, rotated. No cursor is really empty. The item
-- crosshair is the closest: only a small gold corner of it shows, on top of the arrow.
local BLANK = "Interface\\Cursor\\Item.crosshair"
local ARROW = "Interface\\Cursor\\UIResizeCursor2x"
local SHEET_W, SHEET_H = 512, 256
-- The arrow in five sizes on that texture: left, top, size.
local CELLS = { { 260, 66, 29 }, { 392, 0, 44 }, { 260, 0, 58 }, { 0, 130, 86 }, { 0, 0, 114 } }
local ARROW_PART = 0.72                             -- the arrow's size as a part of the cursor size (the game uses 0.9)
local QUARTER = math.pi / 4
-- HUD.Docked's side of the host -> the side of the piece that faces the host.
local FACING = { LEFT = "RIGHT", RIGHT = "LEFT", TOP = "BOTTOM", BOTTOM = "TOP" }
local TURN = {                                      -- the arrow's rotation, counterclockwise
	BOTTOMRIGHT = 0, TOPLEFT = 0, BOTTOMLEFT = 2 * QUARTER, TOPRIGHT = 2 * QUARTER,
	LEFT = QUARTER, RIGHT = QUARTER, TOP = -QUARTER, BOTTOM = -QUARTER,
}
local HELD = 8001                                   -- a dragged handle's frame level, above the catcher
-- The handles of the picked piece in Edit Mode. Lengths are in screen pixels. A "mark" is the block or bar it draws.
--   THICK         the outline's thickness, if HUD.Rim doesn't say
--   KNOB, OVER    how far a corner's block and a side's bar stick out on both sides of the outline
--   BAR           a side bar's length
--   GROW, LIFT    under the mouse: how much bigger the mark gets, and how far its color moves toward white (0 to 1)
--   EDGE, EDGE_A  the dark line around a mark: its width and alpha
--   CORNER, SIDE  the square that takes the mouse at a corner, and the distance from the outline at a side
--   ROOM          a side with less free length than this gets no bar
--   POLL          seconds between checks of what the picked piece allows
--   NONE          an empty set of snap lines
local HOLD = { THICK = 2, KNOB = 3, BAR = 18, OVER = 2, GROW = 2, EDGE = 1, EDGE_A = 0.9, LIFT = 0.45,
	CORNER = 20, SIDE = 6, ROOM = 24, POLL = 0.25,
	POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
	NONE = { x = {}, y = {} }, all = {}, at = {} }
-- A mark's color at rest, which is the outline's (HUD.Rim), and under the mouse.
HOLD.REST = UI.colors.hot
function HOLD.Lit()
	local c, lift = HOLD.REST, HOLD.LIFT
	local r, g, b
	if type(c) == "function" then r, g, b = c() else r, g, b = c[1], c[2], c[3] end
	return r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift
end

-- The drag handle's settings and state. Its code is further down.
--   WIDE          its width, in the piece's units
--   OFF           the least distance from the piece
--   STEP          screen pixels between the strips
--   TALL, MOST    the strips are laid out for TALL times the piece's height, which counts as MOST at most. A divider
--                 covers UI.DIVIDER.tall of that.
--   REST          the strips' alpha while the mouse is on the piece but not on the handle
--   PAD           how far the mouse may leave the piece and the handle before it hides (UIParent units)
--   AGE           seconds before the pieces' rects are read again
--   ASK           seconds before a piece is checked again after another frame had the mouse (Grab.Free)
--   DEPTH         how many parents to check for the piece from the frame under the mouse
--   CURSOR, TONE, HOT   the cursor on the handle, and the strips' color at rest and on hover
--   asked, n      the pieces that have a handle, and how many
--   rects         box -> { left, bottom, width, height, s = scale, side = "LEFT", "RIGHT", false: no room, nil: not
--                 worked out yet }
--   at, dirty     when the rects were read, and whether they need to be
--   box, side     the piece it's beside, and on which side
--   show, lit     how far it's faded in and how far to the hover color. showTo, litTo: the targets.
--   over, held    the mouse is on it; a press on it is dragging the piece
local Grab = { WIDE = 16, OFF = 3, STEP = 4, TALL = 1.25, MOST = 40, REST = 0.7, PAD = 4, AGE = 1, ASK = 0.25, DEPTH = 8,
	CURSOR = "UI_MOVE_CURSOR", TONE = UI.colors.text, HOT = Theme.AccentSolid,
	asked = {}, rects = {}, n = 0, at = -1, show = 0, lit = 0, showTo = 0, litTo = 0, pointing = false }

local grips = {}                                   -- every grip, as its bottom right handle
local byBox = setmetatable({}, { __mode = "k" })    -- box -> its grip
local handles = setmetatable({}, { __mode = "k" })  -- box -> frames given to HUD.Manage
local waiting = setmetatable({}, { __mode = "k" })  -- box without brackets yet -> how often it was checked
local over, pressed, drag                           -- the handle under the mouse; the press; the drag (see Start)
local pointed                                       -- the handle that set the cursor
local ghost                                         -- the outline of the size a `shape` will take
local Follow, Layer, Fit, KeepSize
local driver = CreateFrame("Frame")
-- A box is anchored to this while it's scaled, by the point that must stay still, so each step only sets the scale.
local pin = CreateFrame("Frame", nil, UIParent)
pin:SetSize(1, 1)

-- What dragging this handle would do: "size", "shape", "flow", "scale", or nil for nothing.
local function Mode(h)
	local box = h.box
	if box.retired or box.still or box.leader or Act.Busy(box) or not Act.Active(box) then return nil end
	-- loose: a window from HUD.GripFrame.
	if box.loose then
		if h.opts.shape then return "shape" end
		return box.sizes and "size" or "scale"
	end
	if box.foreign then
		if h.opts.shape then return "shape" end
		if h.opts.flow then return "flow" end
		return h.opts.size and HUD.IsSized(box.foreign) and "size" or nil
	end
	if h.edge and Act.IsLocked(box) then return nil end
	if h.edge and h.opts.hung == h.point then return nil end
	if h.opts.shape then return "shape" end
	if h.opts.given and h.opts.given() then return nil end
	-- Docked with dock.tall or dock.wide, the box takes its height or width from the host.
	if h.edge and (h.point == "TOP" or h.point == "BOTTOM") and h.opts.flow and HUD.DockTall(box) then return nil end
	if h.edge and (h.point == "LEFT" or h.point == "RIGHT") and h.opts.flow and HUD.DockWide(box) then return nil end
	-- The side of a docked window that faces a visible host can't be dragged. Its corners can: HUD.Hold undocks it then.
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

function HUD.Sizing()
	return drag ~= nil, ghost ~= nil and ghost:IsShown(), drag and drag.box or nil
end

-- Fades a handle's art to h.target, and out the flash of HUD.OnLocked.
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

-- Shows the strokes in a corner, or the padlock if the piece is locked.
local function Dress(h)
	if h.edge then return end
	local locked = Act.IsLocked(h.box)
	Theme.Tint(h.lit, locked and UI.colors.dim or Theme.AccentSolid)
	h.lines:SetShown(not locked and not h.bare)
	h.glow:SetShown(not locked)
	h.lock:SetShown(locked and not h.bare)
end

-- The cursor a handle draws (see BLANK).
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

-- Moves the arrow to the mouse. For an Edit Mode handle (`to`) it stays on the outline instead, since the piece may
-- only take certain sizes: anchored to a corner's block, or on a side as far along as the mouse is.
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

-- Shows the arrow for a handle, at the game's cursor size.
local function ShowArrow(h)
	local point = h.point
	local pixels, high = UI.CursorPixels()
	pixels = pixels * ARROW_PART
	local cell = CELLS[#CELLS]
	for _, c in ipairs(CELLS) do
		if c[3] >= pixels * 1.5 then   -- a larger picture scaled down rotates cleaner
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

-- The sheet covers a box while it's resized and shows its size: a percentage with a gauge when scaling, else width and
-- height. The gauge's needle is at the left end for 50%, on the notch for 100% and at the right end for 200%.
local SHEET = {
	SNAP = 0.03,           -- scaling: this close to 100% it snaps there
	REACH = 5,             -- how close an edge must be to a grid line to snap, as in a move (UIParent units)
	DARK = 0.45,           -- the sheet's alpha
	TRACK = 120,           -- the gauge's length
	GLEAM = 0.35,          -- seconds the flash at 100% takes to fade
	LEVEL = HELD - 10,     -- above everything in the box, below the dragged handle
	TYPES = { 44, 32, 22, 15 },   -- font sizes for the number. The largest that fits is used.
	LOG2 = math.log(2),
	TIMES = " \195\151 ",
}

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
	-- Darker behind the number.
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

-- The line under the number. free: Shift is held.
local function SayFree(free)
	local s = SHEET.frame
	if not s or s.free == free then return end
	s.free = free
	s.hint:SetText(free and "Any size" or "Hold Shift for any size")
	Theme.Ink(s.hint, free and Theme.AccentSolid or UI.colors.dim)
end

-- Shows a scale. ratio: 1 is the box's default size.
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

-- Shows a width and height, in the box's units.
local function SaySize(width, height)
	local s = Sheet()
	width, height = floor(width + 0.5), floor(height + 0.5)
	if s.wide == width and s.tall == height then return end
	s.wide, s.tall = width, height
	s.size:SetText(width .. SHEET.TIMES .. height)
	if s.chip then HUD.SaySize(s.chip, width .. " wide, " .. height .. " tall") end
end

-- Puts the sheet over the box. scaled: with the gauge, if there's room.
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
	-- The number moves up so that it, the gauge and the hint are centered together.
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
	-- In Edit Mode the size goes on the piece's name tab instead (HUD.SaySize), and the sheet stays hidden.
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

-- Covers the screen during a drag, since the mouse can leave the handle. It takes no clicks, but stops the world and
-- other frames from changing the cursor.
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

-- Sets or restores the cursor for a handle.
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
		-- The mouse may have gone straight onto the drag handle, which set its cursor before this ran.
		if Grab.pointing then SetCursor(Grab.CURSOR) end
	end
end

function HUD.GripCursor()
	if not arrow:IsShown() then return nil end
	return arrow.point, TURN[arrow.point], arrow
end

-- Shows the handle's tooltip.
local function Say(h)
	local box, locked = h.box, Act.IsLocked(h.box)
	local title = box.title
	if type(title) == "function" then title = title() end
	local tip = h.opts.tip
	if type(tip) == "function" then tip = tip() end
	if h.edge then
		UI.Tip(h, title or "", tip or "Drag to resize.", { side = "CURSOR" })
		return
	end
	local why = locked and LOCKED or nil
	UI.Tip(h, title or "", why or tip or "Drag to resize.")
end

-- Corner -> the two sides it moves, and side -> the corners at its ends.
local SIDES = {
	BOTTOMRIGHT = { "BOTTOM", "RIGHT" }, BOTTOMLEFT = { "BOTTOM", "LEFT" },
	TOPLEFT = { "TOP", "LEFT" }, TOPRIGHT = { "TOP", "RIGHT" },
}
local ENDS = {
	LEFT = { "TOPLEFT", "BOTTOMLEFT" }, RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" },
	TOP = { "TOPLEFT", "TOPRIGHT" }, BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" },
}

-- Whether a handle should be lit: hovered or dragged, and able to do something.
local function Lit(h)
	return (over == h or Held(h)) and Mode(h) ~= nil
end

-- Lights or darkens a handle. A side also lights with the corner at either end, unless the piece is locked.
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

-- Updates a handle's light, the sides next to a corner, and the cursor. h.hold: an Edit Mode handle.
local function Refresh(h)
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
	-- Another piece is being dragged over this handle.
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

-- One screen pixel, in UIParent units.
local function Pixel()
	local per = UI.Per(UIParent)
	return per and 1 / per or 1
end

-- Snaps one moving edge. Returns its new position, the guide line to show (nil: it didn't snap), and the border it met
-- (see HUD.EdgeSnap).
--   edge            where the mouse puts it, in UIParent units
--   lines           the lines on this axis, from HUD.EdgeLines
--   step, origin    the grid on this axis. step nil: no grid
--   free            Shift is held: only round to a pixel
--   whole           if nothing is near, leave it as it is, without rounding to a pixel
--   firm            only snap to real edges, not to the grid or the screen's middle
--   side            "LEFT", "RIGHT", "TOP" or "BOTTOM"
-- drag.onX and onY remember the line it's on, which is harder to leave. drag.leftX and leftY hold where the edge began,
-- until it's moved well away from there.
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
	local px = drag.px
	if not px then
		px = Pixel()
		drag.px = px
	end
	return floor(edge / px + 0.5) * px, nil
end

-- Tables reused by every press and drag.
local SCRATCH = { drag = {}, press = {}, rect = {}, frame = {}, face = {}, at = {}, least = {}, most = {}, edges = {} }

-- Begins a drag. The fields all modes have: grip (the handle), box, mode, point, x and y (where the mouse was pressed),
-- and byLeft, byRight, byTop, byBottom (the edges that move). Each Begin function adds more.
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

-- The lines to snap to ({ x = ..., y = ... } from HUD.EdgeLines), and the grid's step and its origins on both axes, nil
-- if the grid doesn't snap. Collected once per drag. free: no lines at all.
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

-- Shows the guide lines, and the border one of them met, when they change.
local function Guide(x, y, meets)
	if drag.litX == x and drag.litY == y and drag.litAt == meets then return end
	drag.litX, drag.litY, drag.litAt = x, y, meets
	HUD.ShowGuides(x, y, meets)
end

-- Mode "size". Where the mouse at x, y puts a game frame's edges, snapped and within its resize bounds. What snaps is
-- its "face" (Act.Face: the panel drawn around it), which can be larger than the frame. Returns the frame's left,
-- bottom, width and height in UIParent units, the two guide lines and the border met.
local function SizeAt(x, y, free)
	local k, ui = drag.k, drag.ui
	local dx, dy = (x - drag.x) / ui, (y - drag.y) / ui
	local fl, fb, fw, fh = unpack(drag.frame)
	local al, ab, aw, ah = unpack(drag.face)
	local lines, step, gx, gy = Lands(free)
	-- How far the face reaches past the frame on each side.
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

local function StepSize(x, y)
	SayFree(IsShiftKeyDown())
	local l, b, w, h, lineX, lineY, meets = SizeAt(x, y, HUD.Free())
	Guide(lineX, lineY, meets)
	drag.landedX, drag.landedY = lineX ~= nil, lineY ~= nil
	local at = drag.at
	if at[1] and abs(at[1] - l) < 0.001 and abs(at[2] - b) < 0.001 and abs(at[3] - w) < 0.001 and abs(at[4] - h) < 0.001 then return end
	at[1], at[2], at[3], at[4] = l, b, w, h
	local box, k = drag.box, drag.k
	-- applying: tells HUD.Sized's hook that this size is ours.
	box.applying = true
	box.foreign:SetSize(w / k, h / k)
	box.applying = false
	Act.Place(box, l, b)
	SaySize(w / k, h / k)
	if box.loose then return end
	-- Updates the pieces docked to it.
	if box.handSized then HUD.Apply(box) end
	Shy:Fire("SHY_HUD_SIZING", box)
end

-- drag fields for "size": frame and face (their rects at the start), at (the frame's rect at the last step), least and
-- most (bounds in the frame's units), ui (UIParent's scale), k (the frame's scale relative to it).
local function BeginSize(h, x, y)
	local box = h.box
	local frame = box.foreign
	local fl, fb, fw, fh = Act.Rect(frame)
	local al, ab, aw, ah = Act.Rect(Act.Face(box))
	if not (fl and al) or fw <= 0 or fh <= 0 then return end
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
		box.handSized = true   -- HUD.Apply doesn't put its saved size and place back until this is cleared
		Shy:Fire("SHY_HUD_MOVING", box)
	end
end

local function EndSize()
	-- Always take one last step, in case something else resized the frame since.
	drag.at[1] = nil
	StepSize(GetCursorPosition())
	local box, point = drag.box, drag.point
	box.handSized = nil
	local frame = box.foreign
	HUD.ShowGuides(nil, nil)
	local left, bottom, width, height = Act.Rect(box)
	-- A window from HUD.GripFrame: its owner saves the size.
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

-- Saves a game frame's new size and keeps the edges a handle at `point` doesn't move in place.
--   left, bottom, width, height   its rect now, in UIParent units
--   landedX, landedY              the moving side, or the top or bottom, snapped to a line. Otherwise the size is
--                                 rounded to whole units.
function KeepSize(box, left, bottom, width, height, point, landedX, landedY)
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local w = landedX and width / s or floor(width / s + 0.5)
	local h = landedY and height / s or floor(height / s + 0.5)
	if box.tallAs then
		-- Its owner sets the height (HUD.Tall), so a dragged one is only reported on the bus. The width is saved as usual,
		-- along with the height the frame would have without its owner.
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
	-- The drag changed the frame's anchors. HUD.Apply restores them at the new size. If the edges that shouldn't move did,
	-- move the frame back and save that as its place.
	box.placed = true
	HUD.Apply(box)
	local nowLeft, nowBottom, nowWidth, nowHeight = Act.Rect(box)
	if not nowLeft then
		Act.Place(box, left, bottom)
		Act.Remember(box)
		return
	end
	-- A left handle keeps the right edge still and a top handle the bottom. Otherwise the left and top edges stay.
	local wantLeft = point:find("LEFT", 1, true) and (left + width - nowWidth) or left
	local wantBottom = point:find("TOP", 1, true) and bottom or (bottom + height - nowHeight)
	if Act.Docked(box) then
		-- The saved offset along the host's side is measured again from the edge that stayed still. With the old one the
		-- piece would jump by as much as it was resized.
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

-- An anchor point as fractions of the width and height, from the bottom left: "TOP" is 0.5, 1.
local function Share(point)
	local across = point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and 1 or 0.5
	local up = point:find("BOTTOM", 1, true) and 0 or point:find("TOP", 1, true) and 1 or 0.5
	return across, up
end

-- Mode "scale". The box is anchored to `pin` by the opposite corner. The scale follows the mouse's distance from there,
-- measured along the box's diagonal for a corner, or straight out for a side.
-- drag fields: ax, ay (the fixed point), ux, uy (the direction, as a unit vector), reach (the mouse's distance at the
-- start), from (the scale at the start), base (the scale that shows as 100%), wide, tall (the size at `from`), across,
-- up (where the moving edges are from the fixed point, in parts of that size; 0: that axis doesn't move), asked, now
-- (the last scale asked for, and the one it got).
local function BeginScale(h, x, y)
	local box, point = h.box, h.point
	local left, bottom, width, height = Act.Rect(box)
	if not left or width <= 0 or height <= 0 then return end
	local ui = UIParent:GetEffectiveScale()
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
	Start(h, "scale", x, y)
	drag.ui, drag.ax, drag.ay, drag.ux, drag.uy = ui, ax, ay, ux, uy
	drag.reach, drag.from, drag.base, drag.wide, drag.tall = reach, box:GetScale(), Act.Base(box), width, height
	drag.across, drag.up = ux ~= 0 and px - fx or 0, uy ~= 0 and py - fy or 0
	drag.leftX, drag.leftY = ax + drag.across * width, ay + drag.up * height
	if box.loose then
		-- The owner moves the window back whenever its anchors change, so opts.held tells it to stop. The anchors are kept
		-- for a drag that ends without a change.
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

-- Snaps one axis of a scaled box. from: the fixed point. span: the edge's distance from it when the drag began. Returns
-- the scale that puts the edge on a line, how far that moves it, the guide and the border met, or nil if nothing is
-- near.
local function ScaleTry(scale, from, span, list, step, origin, side)
	if span == 0 then return nil end
	local edge = from + span * scale / drag.from
	local at, guide, meets = Land(edge, list, step, origin, false, true, false, side)
	if not guide then return nil end
	return drag.from * (at - from) / span, abs(at - edge), guide, meets
end

-- Snaps the scale so that one of the moving edges is on a line, whichever is nearer. Only one can be, since both follow
-- the same scale. Returns the scale, the two guides (nil: none) and the border met.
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
	return floor(best * 1e6 + 0.5) / 1e6, lineX, lineY, meets   -- rounded, so float errors don't count as a change
end

-- 100% wins over other lines. A scale that didn't snap is rounded to thousandths.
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

-- The end of scaling a window from HUD.GripFrame. If it changed, it's anchored by its bottom left corner for the owner
-- to save. Otherwise it gets its old anchors back.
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
	-- The steps rescale quietly, so the event is only sent here.
	if drag.now ~= nil then Shy:Fire("SHY_HUD_SCALED", box) end
	if box.loose then
		EndLoose(box, changed)
		return
	end
	local left, bottom = Act.Rect(box)
	-- A box inside another piece only saves its scale, not a place.
	local carried = (box.carried or box.docked) and not HUD.IsPlaced(box)
	if not changed then
		HUD.Apply(box)   -- back from the pin to its normal anchor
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

-- How much wider and taller the mouse at x, y asks the box to be since the press, in the box's units (drag.es is its
-- effective scale). A side returns nil for the axis it doesn't move.
local function Travel(x, y)
	local s = drag.es
	local dx, dy = (x - drag.x) / s, (drag.y - y) / s
	local wider = (drag.byRight and dx) or (drag.byLeft and -dx) or nil
	local taller = (drag.byBottom and dy) or (drag.byTop and -dy) or nil
	return wider, taller
end

-- Shows the outline of the size a `shape` returned, in UIParent units, or hides it if there's none. Not in Edit Mode,
-- where the piece already has an outline.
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

-- The anchor point of a box's default place, such as "TOPRIGHT", or nil if it has none or several.
local function HomePoint(box)
	local home = box.foreign and (box.given or (box.home and #box.home == 1 and box.home[1])) or box.defaultPoint
	local at = type(home) == "table" and home[1]
	return type(at) == "string" and at or nil
end

-- Where that point is on the screen now. If resizing didn't move it, the box can stay at its default place instead of
-- becoming one the player placed.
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

-- Keeps the edges of a box that a handle at `point` doesn't move where they are, while the box is resized.
--   region   hold this region's edges in place of the box's, for a game frame whose visible panel isn't the frame
-- Returns three values:
--   hold     call hold() after each resize, and hold(true) after the last one to save the box's place
--   holds    the point that really stays, such as "TOPRIGHT". It can differ from the one opposite the handle: a box at
--            its default place that others dock to, or one with HUD.HeldBy, keeps the point it's anchored by.
--   mid      true if that point is centered (HUD.HeldBy with "TOP" or "BOTTOM"). Then both sides move by half.
-- A docked box is undocked first if the handle is on the side that faces its host.
function HUD.Hold(box, point, region)
	local own = not box.docked and not Act.Docked(box) and not HUD.IsPlaced(box)
	local by = own and box.heldBy or nil
	local home = not by and box.host and own and HomePoint(box) or nil
	local at = by or home
	-- A host at its default place is held by its corner, not the region's. The game's layout lets the region drift from
	-- the frame as it grows; following it would move the frame off its default place, and that would be saved.
	local seen = (not home and region) or box
	local left, bottom, width, height = Act.Rect(seen)
	local byLeft, byTop = point:find("LEFT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil
	local mid = by ~= nil and not (by:find("LEFT", 1, true) or by:find("RIGHT", 1, true))
	if at and (at:find("LEFT", 1, true) or at:find("RIGHT", 1, true)) then byLeft = at:find("RIGHT", 1, true) ~= nil end
	if at and (at:find("TOP", 1, true) or at:find("BOTTOM", 1, true)) then byTop = at:find("BOTTOM", 1, true) ~= nil end
	-- The box is anchored by the point that stays, so a game frame that sizes itself grows toward the mouse.
	local holds = (byTop and "BOTTOM" or "TOP") .. (mid and "" or byLeft and "RIGHT" or "LEFT")
	local facing = not box.docked and Act.Facing(box)
	if facing and point:find(facing, 1, true) then
		Act.Undock(box)
		left, bottom, width, height = Act.Rect(seen)
	end
	local homeX, homeY = HomeCorner(box)
	-- byCorner: it's anchored by `holds` now, so the engine keeps that corner and a step has nothing to measure.
	local byCorner = false
	return function(done)
		-- box.docked: another piece carries it (HUD.SetDocked). Only the carrier can move, so it's told how far the box
		-- drifted. Without a dockedHold function nothing is held.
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
		-- A docked box stays against its host. Only the edge along the host's side is held.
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
				local wantLeft = byLeft and (left + width - nowWidth) or left
				if mid then wantLeft = left + (width - nowWidth) / 2 end
				local wantBottom = byTop and bottom or (bottom + height - nowHeight)
				if abs(nowLeft - wantLeft) > 0.01 or abs(nowBottom - wantBottom) > 0.01 then
					local bl, bb = Act.Rect(box)
					if bl then
						Act.Place(box, bl + wantLeft - nowLeft, bb + wantBottom - nowBottom, holds)
						byCorner = not mid and seen == box
					end
				else
					byCorner = not mid and seen == box and box:GetPoint(1) == holds
				end
			end
		end
		if not done then return end
		if by then
			-- Moves its default place to where it is now.
			HUD.KeepHeld(box)
			HUD.Apply(box)
		elseif box.hang and not byLeft and not byTop then
			HUD.Apply(box)   -- the top left corner didn't move, so its saved anchor is still right
		elseif home or (homeX and not HUD.IsPlaced(box) and Stayed(box, homeX, homeY)) then
			HUD.Apply(box)   -- still at its default place
		else
			Act.Remember(box)
		end
	end, holds, mid
end

-- Mode "flow". The size is saved as w and h in the box's entry in ShyCoreDB.hud. g.made is the default size.
-- A window's default, saved, min and max sizes are those of its body (UI.Body), so they mean the same in every look.
-- Clear returns the width and height a window adds around its body, and 0, 0 for any other box.
local function Clear(box)
	if not box.window then return 0, 0 end
	local l, t, r, b = UI.BodyIn(box)
	return l + r, t + b
end

-- The box's minimum width and height, then its maximum ones, with the window's frame included.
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

-- Resizes a flowing box and lays it out. Every resize of one goes through here. width and height are the box's, not the
-- body's. A size that comes from its host (HUD.DockTall, HUD.DockWide) wins over what's asked for and over the bounds.
-- kept: the current drag, which already has the bounds. Returns whether the size changed, and the width and height.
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
	width, height = across or max(minW, math.min(maxW, width)), tall or max(minH, math.min(maxH, height))
	-- A game frame's flow function resizes it. g.flowed: the size it was last given.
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
		-- The layout may have raised opts.min, for example when text wrapped.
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

-- Gives a flowing box its saved size, or its default one. Not during its drag, and not while it's folded or another
-- piece carries it. Returns whether its size changed.
local function Wear(g)
	if not g.made or (drag and drag.box == g.box) or Act.Busy(g.box) or g.box.docked or g.box.folded then return false end
	if g.opts.given and g.opts.given() then return false end
	local saved = Shy.core.db.hud[g.box.id]
	local cw, ch = Clear(g.box)
	return Flow(g, (saved and saved.w or g.made[1]) + cw, (not g.opts.wide and saved and saved.h or g.made[2]) + ch)
end

-- Saves and applies a size, given as the box's width and height. The default size isn't saved. A size that comes from
-- the host isn't either: what was saved before stays.
local function KeepFlow(g, width, height)
	local box = g.box
	local cw, ch = Clear(box)
	local saved = Shy.core.db.hud[box.id]
	if HUD.DockTall(box) then height = (saved and saved.h or g.made[2]) + ch end
	if HUD.DockWide(box) then width = (saved and saved.w or g.made[1]) + cw end
	local wide = g.opts.wide
	if wide then height = g.made[2] + ch end
	if abs(width - cw - g.made[1]) < 0.5 and abs(height - ch - g.made[2]) < 0.5 then
		if saved then saved.w, saved.h = nil, nil end
	else
		saved = Act.Keep(box)
		saved.w, saved.h = width - cw, not wide and height - ch or nil
	end
	return Flow(g, width, height)
end

-- drag fields for "flow": w, h (the size at the start), rect (the visible rect at the start, r.s: units to UIParent's),
-- hold, holds, mid (from HUD.Hold), growRight, growUp (which edges move), tall, across (the host's height and width, if
-- they apply), minW to maxH (Bounds), cw, ch (Clear).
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

-- Snaps the two moving edges of a flowing box. Which edges move depends on HUD.Hold, not only on the handle. A size
-- from the host doesn't snap.
--   wider, taller   how much bigger the box is asked to be, each may be nil
--   lead            "x" or "y", for a square piece: only that edge snaps to the grid and the screen's middle, and the
--                   caller shows the guide
-- Returns wider and taller after snapping, and the line each edge is on (nil: none).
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
	-- With drag.mid both sides move, and neither snaps.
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

-- For a square piece: how much further the other axis must be before it leads (StepFlow), in the piece's units.
local TURN = 6

local function StepFlow(x, y)
	local free = HUD.Free()
	SayFree(IsShiftKeyDown())
	local wider, taller = Travel(x, y)
	if wider == drag.wider and taller == drag.taller and free == drag.free then return end
	drag.wider, drag.taller, drag.free = wider, taller, free
	-- It grows on both sides, so it needs twice the width for the dragged side to stay under the mouse.
	if drag.mid and wider then wider = 2 * wider end
	if drag.grip.opts.square then
		-- The axis the mouse went further on leads. Its edge snaps to everything, the other one only to real edges. The
		-- nearer snap sets the size of both, and only its guide shows. TURN keeps the lead from flipping on a diagonal.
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
		Shy:Fire("SHY_HUD_SIZING", box)
	end
end

local function EndFlow()
	StepFlow(GetCursorPosition())
	local box = drag.box
	local g = byBox[box]
	local width, height = box:GetWidth(), box:GetHeight()
	if box.foreign then width, height = g.flowed[1], g.flowed[2] end
	-- Rounded to whole units, except where an edge snapped to a line.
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

-- Ends the drag or the press. A click on a locked piece's corner flashes its padlock.
local function Release()
	local was, press = drag, pressed
	if not was and not press then return end
	pressed = nil
	Stop()
	if was then
		-- Even after an error the drag has to end, or the handle would keep the mouse.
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
	local h = press.grip
	if h.edge or h.hold or not Mode(h) then return end
	if Act.IsLocked(h.box) then HUD.OnLocked(h.box) end
end

-- Runs every frame while a handle is pressed. It starts the drag once the mouse has moved far enough, then steps it. A
-- step is skipped if neither the mouse nor Shift changed.
local Watch = Shy.Clocked("grip: a handle pressed", function(_, elapsed)
	if drag then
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
		Release()   -- this client sometimes doesn't send OnMouseUp to the frame that was pressed
		return
	end
	-- PLAYER_REGEN_DISABLED: secure frames can't be resized or moved from now on. InCombatLockdown() is still false in
	-- this event, so the box itself is checked.
	if drag and (drag.box.secure or (drag.box.loose and drag.box.foreign:IsProtected())) then Release() end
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
		-- In Edit Mode this opens the piece's panel, not its menu.
		if h.hold or (HUD.IsUnlocked() and HUD.OnOpen) then
			if not h.hold and Act.Selected() ~= h.box then Act.Select(h.box) end
			HUD.WantPanel(true)
		else
			Act.Menu(h.box, h)
		end
	end
end

-- Puts a handle above the piece, above opts.above, and in Edit Mode above the piece's mover.
function Layer(h)
	local base = h.box.foreign or h.on
	local strata, level = base:GetFrameStrata(), base:GetFrameLevel() + RISE
	-- A game window's border is a child 500 levels above it, and the title and close button are above that. h.top is
	-- the highest of its children (Follow).
	if h.box.loose and h.top then level = max(level, h.top + OVER) end
	local above = h.opts.above and h.opts.above(h.point)
	if above then strata, level = above:GetFrameStrata(), above:GetFrameLevel() + OVER end
	local mover = h.box.mover
	if mover and HUD.IsUnlocked() and mover:IsShown() then
		strata, level = mover:GetFrameStrata(), mover:GetFrameLevel() + RISE
	end
	if Held(h) then strata, level = "TOOLTIP", HELD end   -- above the catcher, to keep the mouse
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

-- Whether a game frame is visible. Its visibility and alpha can be secret, which counts as no.
local function Seen(frame, region)
	local visible = region:IsVisible()
	if issecretvalue(visible) or visible ~= true then return false end
	local alpha = Shy.Alpha(frame)
	return alpha ~= nil and alpha > 0.05
end

-- Whether opts.points allows this handle.
local function Offered(h)
	local points = h.opts.points
	if type(points) == "function" then points = points() end
	if not points then return true end
	for _, point in ipairs(points) do
		if point == h.point then return true end
	end
	return false
end

-- Updates a grip. A game frame's handles usually aren't its children, so this shows, hides, places and layers them. It
-- runs every POLL, so it returns early when nothing changed.
-- g.away: hidden at the last look. g.worn: the Edit Mode handles replace them. A piece with box.editMode has the game's
-- resize handle while the game's Edit Mode is open.
function Follow(g)
	local box = g.box
	if not box.foreign then
		Fit(g)
		return
	end
	local held = drag ~= nil and drag.box == box
	-- Most game windows are closed, and this is the quick check for them. A piece with opts.over needs the full one: its
	-- region can be visible when the frame isn't.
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
	if show then
		g.away = nil
	elseif g.away then
		return
	else
		g.away = true
	end
	local locked = Act.IsLocked(box)
	local hints = HUD.LockHints and HUD.LockHints() or false
	-- top: the highest frame level among a game window's children, for Layer. Only read again when the window's level or
	-- its number of children changed.
	local top
	if show and box.loose then
		local level, count = box.foreign:GetFrameLevel(), box.foreign:GetNumChildren()
		if g.topLevel ~= level or g.topCount ~= count then
			g.topLevel, g.topCount = level, count
			top = level
			for _, child in ipairs({ box.foreign:GetChildren() }) do
				if Shy.CanReach(child) then top = max(top, child:GetFrameLevel()) end
			end
			g.top = top
		end
		top = g.top
	end
	-- g.saw is what the last look found. If it's the same now, the handles are right already. This can't be known during a
	-- drag, in Edit Mode, or when `above` or `points` is a function.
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

-- There are no events for a game window's layer, alpha or region, so while one is visible all of them are checked every
-- POLL. When all are hidden the timer stops until one shows (Hook, HUD.GripFrame).
local looker = { due = false }

-- Whether a grip can be left alone until its frame's OnShow. Not one with opts.over: see Follow.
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

-- Follows an adopted game frame's Show and Hide. These are method hooks, not OnShow scripts: with an addon's script on
-- the frame, the client rejects Blizzard's SetShown(secret) calls in combat.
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

-- A small button below a handle, such as a window's settings button in its corner, gets the mouse instead: the handle
-- stops taking the mouse until it leaves. This is only checked when the mouse enters.
--   DEPTH   how many levels of children to search
--   TOOL    how big such a button can be, as a part of the piece's size. A unit frame's one large button is too big.
--   held    the handles that let the mouse through now
--   past    the buttons from HUD.GripPast
local Yield = { DEPTH = 4, TOOL = 0.5, held = {}, past = setmetatable({}, { __mode = "k" }) }
-- For a game button that is still there but not used, like the damage meter's resize corner, and for a header that is
-- one wide button.
function HUD.GripPast(button, on)
	Yield.past[button] = on and true or nil
end
-- Whether the mouse is on such a button inside `frame`. w, h: the piece's size.
function Yield.Control(frame, depth, w, h)
	if depth > Yield.DEPTH then return false end
	for _, child in ipairs({ frame:GetChildren() }) do
		-- Skip aura buttons while auras are secret: every method call on them errors then.
		local shown = Shy.CanReach(child) and child:IsVisible()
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
-- Lets the mouse through a handle if there's such a button. Returns whether it did.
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

-- Waits a frame, because the mouse may have only moved to another part of the same handle.
local function Unhover(h)
	if h.leaving then return end
	h.leaving = true
	C_Timer.After(0, function()
		if not h.leaving then return end
		h.leaving = nil
		Leave(h)
	end)
end

-- The scripts all handles share. part.grip: the handle a part belongs to.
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

-- Gives a handle its mouse scripts. parts: every frame of it that takes the mouse, or nil if it's only `h`, which then
-- never yields to a button (Yield.Under).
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

-- Makes a corner handle: a square of `core`, two arms, the strokes and the padlock. bare: only the square.
local function Corner(parent, point, core, bare)
	local right, top = point:find("RIGHT", 1, true) ~= nil, point:find("TOP", 1, true) ~= nil
	local sx, sy = right and 1 or -1, top and 1 or -1   -- outward from the piece
	local h = CreateFrame("Frame", nil, parent)
	h:SetSize(core + OUT, core + OUT)
	h.point, h.core, h.bare = point, core, bare
	h.armX, h.armY = bare and 0 or ARM, bare and 0 or ARM   -- the arms' lengths, horizontal and vertical
	h.level, h.target, h.flash = 0, 0, 0
	h.place = function(self, region) self:SetPoint(point, region, point, sx * OUT, sy * OUT) end
	h.art = CreateFrame("Frame", nil, h)
	h.art:SetAllPoints()
	h.art:SetAlpha(0)
	local ix, iy = -sx * OUT, -sy * OUT                        -- from the handle's corner to the piece's
	local ex, ey = -sx * (OUT + ELBOW), -sy * (OUT + ELBOW)    -- and to the art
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

-- How much of a horizontal (`across`) or vertical side a corner handle covers. corner.away: opts.points leaves it out.
local function Reach(corner, across)
	if corner.away then return 0 end
	return corner.core + (across and corner.armX or corner.armY)
end

-- How far outside the piece a side takes the mouse. The top is 0 for a piece that's carried or docked below another,
-- so it doesn't cover what is right above. WINDOW_PAST is no more than the gap between two docked windows.
local function Past(h, g)
	local box = g and g.box
	if h.point == "TOP" and box and (box.docked or Shy.HUD.Docked(box) == "BOTTOM") then return 0 end
	if h.opts and h.opts.past then return h.opts.past end
	return box and box.window and WINDOW_PAST or PAST
end

-- Makes a side handle for the grip `g`. It takes the mouse between the two corner handles.
local function Edge(parent, point, g)
	local h = CreateFrame("Frame", nil, parent)
	h.point, h.edge = point, true
	h.level, h.target, h.flash = 0, 0, 0
	h.art = CreateFrame("Frame", nil, h)
	h.art:SetAllPoints()
	h.art:SetAlpha(0)
	-- The lit line covers the whole side, corner to corner.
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

-- Adds the other seven handles to a grip.
--   on        the frame they belong to, for our boxes. nil for a game frame.
--   core      the size of a large corner
--   corners   "full", "slim" or "foot", as in the header. nil: "full"
--   into      for a game frame: the parent, if opts.inside. Otherwise they're on UIParent.
local function Around(g, on, core, corners, into)
	local parent = on or into or UIParent
	local function Add(h)
		g.all[#g.all + 1] = h
		g.at[h.point] = h
		if on then
			h.on = on
		else
			h:Hide()   -- Follow shows it
		end
	end
	local slim = corners == "slim"
	local bare = slim or corners == "foot"
	Add(Corner(parent, "BOTTOMLEFT", slim and SMALL or core or CORE, slim))
	Add(Corner(parent, "TOPLEFT", bare and SMALL or core or CORE, bare))
	Add(Corner(parent, "TOPRIGHT", SMALL, true))
	for _, point in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do Add(Edge(parent, point, g)) end
end

-- Shows and hides the handles of one of our boxes, by its lock, opts.points, g.worn and the room at each side
-- (h.none). g.vis is the state it last did this for. nil makes it run again.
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

-- Fits the handles to the size of one of our boxes: shortens the arms on a short side, and hides a side with no room
-- left. width, height: the size of g.on, if the caller has it. This runs on every step of a resize, so it only sets
-- what changed.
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
		local side = g.at[point]
		local none = free - arms * arm < MIN_SIDE
		local past = Past(side, g)
		if side.fit ~= arm or side.none ~= none or side.region ~= on or side.past ~= past or side.gone ~= gone
			or side.worn ~= worn then
			side.fit, side.none, side.region, side.past, side.gone, side.worn = arm, none, on, past, gone, worn
			side:ClearAllPoints()
			side.place(side, on)
			g.vis = nil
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
		h.fit = nil   -- Fit places it again when it unfolds
	end
	if not on then Fit(g) end
	HOLD.Look()
end)

-- The Edit Mode handles: one set of eight that replaces the own handles of whichever piece is picked.
-- They're anchored to `ring`, a frame along the middle of the piece's outline. The ring is parented and anchored to the
-- piece's region, so the engine moves and resizes the handles with it.
--   HOLD.g, region       the piece's grip and the region its outline is around (HUD.Extent)
--   HOLD.px              one screen pixel in UIParent units
--   HOLD.tl, tt, tr, tb  the outline's thickness on each side, in pixels
--   HOLD.il, it, ir, ib  how far inside the region the ring is on each side, in the region's units
--   HOLD.pl, pb          twice il and ib, in pixels
--   h.can                it can be dragged now
--   h.none, h.mark       a side: it has no room, and it has room for its bar
--   h.w, h.h, h.litW, h.litH   the mark's size in pixels, at rest and lit
--   h.a, h.z, h.odd      what a side was last placed with (HOLD.Fit)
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

-- Makes a mark larger and brighter while its handle is hovered or dragged.
function HOLD.Light(h)
	local lit = (over == h or Held(h)) and h.can == true
	if h.lit == lit then return end
	h.lit = lit
	local px = HOLD.px
	h.bar:SetSize((lit and h.litW or h.w) * px, (lit and h.litH or h.h) * px)
	Theme.Paint(h.bar, lit and HOLD.Lit or HOLD.REST)
end

-- Sizes the marks. Each sticks out equally on both sides of the outline, so its edges are on whole pixels. The
-- parameters are the HOLD fields of the same names.
function HOLD.Size(px, tl, tt, tr, tb)
	if HOLD.px == px and HOLD.tl == tl and HOLD.tt == tt and HOLD.tr == tr and HOLD.tb == tb then return end
	HOLD.px, HOLD.tl, HOLD.tt, HOLD.tr, HOLD.tb = px, tl, tt, tr, tb
	local edge, grow = HOLD.EDGE * px, HOLD.GROW
	for _, h in ipairs(HOLD.all) do
		local point = h.point
		-- The thickness of the vertical and the horizontal line it's on.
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

-- Places a side handle. a, z: how much shorter it is at its two ends, for the corners. s: its reach in and out.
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

-- Fits the handles to the ring's size. width, height: the ring's, or nil to work it out from the region. This runs on
-- every step of a drag, so it only sets what changed.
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
		-- With an odd length the middle is half a pixel off, so the bar moves by half a pixel.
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

-- In screen pixels. The name tab and other things at the outline keep clear of these areas.
function HUD.GripReach()
	return HOLD.SIDE, HOLD.CORNER
end

-- Puts the ring on the middle of the piece's outline, and the handles above it.
function HOLD.Stand(box)
	local region, out = HUD.Extent(box)
	local ring = HOLD.ring
	local per = UI.Per(region)
	-- out is 0 when the outline is drawn inside the region's edge, with the thickness HUD.Rim says. Otherwise it's
	-- drawn `out` units outside the region.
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
		out = UI.Px(out, per)   -- whole pixels
		il, it, ir, ib = -out, -out, -out, -out
	end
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
	local under = box.mover or region
	local strata, level = under:GetFrameStrata(), under:GetFrameLevel()
	if HOLD.strata ~= strata or HOLD.level ~= level then
		HOLD.strata, HOLD.level = strata, level
		for _, h in ipairs(HOLD.all) do Layer(h) end
	end
end

-- Points the handles at a grip's piece and works out which can be dragged. free: the piece isn't locked. A piece that
-- only scales gets no sides, since the corners do the same.
function HOLD.Set(g, free)
	local box, opts = g.box, g.opts
	local up = free and not box.folded and (not opts.shown or opts.shown())
	for _, h in ipairs(HOLD.all) do
		h.box, h.opts, h.on = box, opts, g.on
		local mode = up and Offered(h) and Mode(h) or nil
		h.can = mode ~= nil and not (h.edge and mode == "scale")
	end
end

-- Hides a piece's normal handles (away = true), or shows them again.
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
			h.fit, h.vis = nil, false   -- Fit places it and shows it if there's room
		else
			local on = Offered(h)
			h.vis = on
			h:SetShown(on)
		end
	end
	if not away then Fit(g) end
end

-- Moves the Edit Mode handles to a grip's piece. nil: hides them.
function HOLD.Wear(g)
	local was = HOLD.g
	if was == g then return end
	HOLD.g = g
	if was then HOLD.Own(was, false) end
	if not g then
		-- OnLeave may not come for a handle that's hidden under the mouse.
		if over and over.hold then over = nil end
		if pointed and pointed.hold then Point(pointed, false) end
		HOLD.root:Hide()
		return
	end
	if not HOLD.root then HOLD.Build() end
	HOLD.Own(g, true)
	HOLD.root:Show()
end

-- Updates the Edit Mode handles for the piece that's picked now. Runs on the events below, and every HOLD.POLL while a
-- piece has them, because there's no event for what a piece allows. During a drag it waits.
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
-- Edit Mode is about to close, so a drag has to end first.
Shy:On("SHY_HUD_CLOSING", function()
	if drag and drag.grip.hold then Release() end
	HOLD.Look()
end)

-- HUD.lua calls HUD.OnLook when a piece's mover changes how it looks. Each file that sets it calls the one before.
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
	local into = box.loose and opts.inside and box.foreign or nil
	if not g then
		g = Corner(on or into or UIParent, "BOTTOMRIGHT", opts.core or CORE)
		g.all, g.at = { g }, { BOTTOMRIGHT = g }
		g.Follow = Follow
		byBox[box] = g
		grips[#grips + 1] = g
		if box.foreign then g:Hide() end   -- Follow shows it
	end
	if box.foreign and (opts.size or opts.shape or opts.flow or box.loose) and not g.at.LEFT then Around(g, nil, opts.core, nil, into) end
	if on and not g.at.LEFT then
		Around(g, on, opts.core, opts.corners or ((box.window or opts.shape) and "full" or "slim"))
	end
	for _, h in ipairs(g.all) do h.box, h.opts = box, opts end
	if opts.menu then box.menu = opts.menu end
	if box.foreign then
		if opts.size and not box.loose then HUD.Sized(box.foreign) end
		if not box.loose then Hook(g) end   -- HUD.GripFrame hooks its windows itself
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
		-- The default size is box.shyMade (HUD.Made, UI.Window), else the size it has now. Docked with dock.wide its width
		-- now is the host's, so the one it was created with is used.
		if opts.flow then
			local made, cw, ch = box.shyMade, Clear(box)
			local width = HUD.DockWide(box) and box.madeWidth or box:GetWidth() - cw
			g.made = g.made or (made and { made[1], made[2] }) or (box.foreign and opts.measure and { opts.measure() })
				or { width, box:GetHeight() - ch }
			Wear(g)
		else
			g.made = nil
		end
	end
	if g.worn then HOLD.Look() end
	return g
end

-- Handles for a game window that an addon moves itself and that isn't a HUD piece. They scale it, unless `size` or
-- `shape` is given. The caller saves the result. Options, all optional:
--   id          the name its lock is saved under (default "frame:" and the frame's name)
--   title       a string or function for the tooltip
--   size        true: resize it within its resize bounds
--   shape       function(wider, taller, phase, point), as in the header. The window resizes and saves itself.
--   points      only these handles, a list or a function
--   over        function(): the region to put the handles on (default: the frame)
--   shown       function(): false hides the handles
--   inside      true: the handles are children of the frame, for a window that closes on a click outside it
--   held        function(frame, on): a scale drag starts (true) or ends (false). Don't move the window meanwhile.
--   kept        function(frame): the drag ended with a change, so save the window. After scaling it's anchored by its
--               bottom left corner.
local stand = setmetatable({}, { __mode = "k" })   -- frame -> its box

function HUD.GripFrame(frame, opts)
	local box = stand[frame]
	if not box then
		-- As in HUD.Adopt, the box is a table with our fields that forwards method calls to the game's frame. Each forwarder
		-- is kept after its first use.
		box = setmetatable({ id = opts.id or ("frame:" .. tostring(frame:GetName())), foreign = frame, loose = true, window = true, home = {} },
			{ __index = function(proxy, key)
				local value = frame[key]
				if type(value) ~= "function" then return value end
				local forward = function(_, ...) return frame[key](frame, ...) end
				rawset(proxy, key, forward)
				return forward
			end })
		stand[frame] = box
		HUD.Window(box)   -- so other pieces yield to it as they do to our windows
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

-- For a flowing box whose default size depends on a setting or a layout. "Reset size" goes back to it too.
function HUD.Made(box, width, height)
	local g = byBox[box]
	if g and (g.made or (box.foreign and g.opts and g.opts.flow)) then
		if g.made and abs(g.made[1] - width) < 0.5 and abs(g.made[2] - height) < 0.5 then
			Wear(g)
			return
		end
		g.made = { width, height }
		Wear(g)
		return
	end
	-- The box has no grip yet. HUD.Grip reads shyMade when it's made.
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

-- Applies box.shyMade to a flowing box that has no grip yet, plus its look's frame. A size from its host wins.
function HUD.WearMade(box)
	local made = box.shyMade
	if not made or box.foreign then return end   -- a game frame gets its size from its grip
	local cw, ch = Clear(box)
	HUD.Resize(box, HUD.DockWide(box) or made[1] + cw, HUD.DockTall(box) or made[2] + ch)
	local how = box.grip
	if how and type(how.flow) == "function" then how.flow(box, made[1], made[2]) end
end

function HUD.HasGrip(box)
	local g = byBox[box]
	return g ~= nil and g.opts ~= nil and Mode(g) ~= nil
end

function HUD.SizeHow(box)
	local g = byBox[box]
	local how = g and g.opts and Mode(g) or nil
	if how then return how end
	-- Without handles it can still have a scale, set in its menu.
	if box.retired or box.still or box.leader or box.ownSize or Act.Busy(box) or not Act.Active(box) then return nil end
	return Act.Scalable(box) and "scale" or nil
end

-- Resizes a piece to a given size, for the size fields and "match". width and height are in UIParent units and include
-- the panel around a game frame. nil keeps that one. The top left corner stays in place, or the center if it scales. A
-- piece that only scales takes the average of the two scales. Returns the width and height it got and its mode
-- (HUD.SizeHow), or nil if it can't be resized now.
function HUD.SizeTo(box, width, height)
	local how = not drag and HUD.SizeHow(box) or nil
	local _, _, fw, fh = Act.Rect(Act.Face(box))
	if not how or not fw or fw <= 0 or fh <= 0 then return nil end
	local g = byBox[box]
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local wider, taller = ((width or fw) - fw) / s, ((height or fh) - fh) / s   -- in the piece's units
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

-- A hidden box gets its size when it next shows, so closed windows aren't laid out for nothing. Defer returns false if
-- the box needs its size now.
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

-- A box with dock.tall or dock.wide that was undocked gets its undocked size back.
Shy:On("SHY_HUD_MOVED", function(box)
	if type(box) ~= "table" or not (box.dock and (box.dock.tall or box.dock.wide)) or Act.Docked(box) then return end
	local g = byBox[box]
	if not (g and g.made) then return end
	if box.window and not box.foreign and Rewear.Defer(box) then return end
	local hold = HUD.Hold(box, "BOTTOMRIGHT")
	if Wear(g) then hold(true) end
end)

-- A window's look changed how much it adds around its body, so the box has to be resized for the same body.
Shy:On("SHY_BODY", function(box)
	if type(box) ~= "table" or box.maxed then return end
	local g = byBox[box]
	if not ((g and g.made) or box.shyMade) then return end
	if not Rewear.Defer(box) then Rewear.Now(box) end
end)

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

-- While the screen is locked, the piece under the mouse shows a padlock in its bottom right corner. The padlock takes
-- no mouse. The pieces' rects are read at most every AGE seconds, and only while the screen is locked and the mouse
-- moves.
--   rects, n    the rects: { left, bottom, width, height, box = , region = }
--   extra       the regions from HUD.LockMark
--   on, f       the region the padlock is on now, and its frame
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
	-- Where pieces overlap, the smallest one counts.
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
-- The region the padlock is on, or nil, and the padlock's frame. Nothing in the addons calls this.
function HUD.LockMarked() return Mark.on, Mark.f end

-- The drag handle: three strips drawn as the look's divider (UI.Divider). One frame is shared by all pieces and moves
-- to the one under the mouse.
--   - It only shows outside Edit Mode, for a piece that can be moved (Grab.Can), while nothing else is being dragged.
--   - It's left of the piece, or right of it if the screen's edge, another piece or a game frame is in the way
--     (HUD.Clear). With no room on either side it doesn't show.
--   - The left button drags the piece exactly as a press on the piece does (Act.Press). A right click opens its menu.
function Grab.Build()
	local f = CreateFrame("Frame", nil, UIParent)
	Grab.frame = f
	f:SetWidth(Grab.WIDE)
	f:EnableMouse(true)
	f:Hide()
	-- The strips twice, in the rest color and in the accent, so the hover color can be faded in.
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
	-- No OnLeave comes when its piece is hidden.
	f:SetScript("OnHide", function()
		if Grab.box then Grab.Away() end
	end)
	return f
end

function Grab.Lit()
	local box = Grab.box
	return box ~= nil and (Grab.over == true or (Grab.held == true and HUD.IsDragging(box)))
end

-- Sets or restores the cursor.
function Grab.Point(on)
	if Grab.pointing == on then return end
	Grab.pointing = on
	if on then
		SetCursor(Grab.CURSOR)
	elseif not pointed then   -- a resize handle may have set its cursor since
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

-- Fades the handle in (1) or out (0), and its hover color to what applies now.
function Grab.Set(showTo)
	local f = Grab.frame
	if not (f and Grab.box) then return end
	local lit = Grab.Lit()
	Grab.Point(lit)
	Grab.showTo, Grab.litTo = showTo, lit and 1 or 0
	if Grab.show ~= Grab.showTo or Grab.lit ~= Grab.litTo then f:SetScript("OnUpdate", Grab.Animate) end
end

-- Hides the handle without a fade.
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

-- Whether a piece can be dragged now.
function Grab.Can(box)
	if box.retired or box.still or box.leader or box.carried or box.docked then return false end
	return Act.Active(box) and not Act.Busy(box) and not Act.IsLocked(box)
end

-- The handle's distance from the piece, past the area where the piece's side takes the mouse for resizing.
function Grab.Off(box, side)
	local g = byBox[box]
	local edge = g and g.at and g.at[side]
	return max(Grab.OFF, edge and Past(edge, g) + 1 or 0)
end

-- Whether x, y (UIParent units) is on the piece or its handle, or within `pad` of them. r: the piece's entry in rects.
-- side: where the handle is, or "ANY" to count both places it could be.
function Grab.On(box, r, x, y, side, pad)
	local l, b, w, h = r[1], r[2], r[3], r[4]
	if y < b - pad or y > b + h + pad then return false end
	local left, right = l, l + w
	if side ~= "RIGHT" then left = l - (Grab.Off(box, "LEFT") + Grab.WIDE) * r.s end
	if side ~= "LEFT" then right = right + (Grab.Off(box, "RIGHT") + Grab.WIDE) * r.s end
	return x >= left - pad and x <= right + pad
end

-- Which side has room for the handle: "LEFT", "RIGHT" or false.
function Grab.Side(box, r)
	local l, b, w, h = r[1], r[2], r[3], r[4]
	local reach = (Grab.Off(box, "LEFT") + Grab.WIDE) * r.s
	if l - reach >= 0 and HUD.Clear(l - reach, b, l, b + h, box) then return "LEFT" end
	reach = (Grab.Off(box, "RIGHT") + Grab.WIDE) * r.s
	if l + w + reach <= UIParent:GetWidth() and HUD.Clear(l + w, b, l + w + reach, b + h, box) then return "RIGHT" end
	return false
end

-- Whether the mouse is on the world or the piece, and not on a window or another piece that covers it. After a no it
-- says no for ASK seconds without checking.
function Grab.Free(box)
	local now = GetTime()
	if Grab.kept == box and now - Grab.keptAt < Grab.ASK then return false end
	local f, face = GetMouseFoci()[1], Act.Face(box)
	if f == nil or f == WorldFrame then return true end
	for _ = 1, Grab.DEPTH do
		if f == box or f == face then return true end
		if f == UIParent or not Shy.CanReach(f) then break end
		f = f:GetParent()
		if not f then break end
	end
	Grab.kept, Grab.keptAt = box, now
	return false
end

-- Places the strips. tall: the piece's height in its units.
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

-- Moves the handle to a box, on the side r.side, still invisible. It becomes a child of the box, so it moves, scales
-- and hides with it.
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
	-- OnUpdate doesn't run on a hidden frame, so it couldn't fade.
	if not Grab.frame:IsVisible() then return Grab.Away() end
	Grab.Set(0)
end

-- Reads the rects of all visible pieces that have a handle, after a piece moved (Grab.Dirty) and every AGE seconds
-- while the mouse moves. It clears `side` too: there's no event for a game frame next to the piece moving.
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

-- Shows the handle for the piece under the mouse, or hides it. Runs in each frame the mouse moved (Shy.Hover.OnCursor)
-- and after a piece moved.
Grab.Look = function()
	if Grab.n == 0 then return end
	local up = Grab.box
	if up and HUD.IsDragging(up) then return end
	if HUD.IsUnlocked() or HUD.InHand() then return Grab.Go() end
	if Grab.dirty or GetTime() - Grab.at > Grab.AGE then Grab.Read() end
	local x, y = Shy.Hover.Cursor()
	local s = UIParent:GetEffectiveScale()
	x, y = x / s, y / s
	-- It stays at its piece until the mouse is more than PAD away.
	local r = up and Grab.rects[up]
	if r and Grab.Can(up) then
		if r.side == nil then r.side = Grab.Side(up, r) end
		if r.side ~= Grab.side then
			-- No room on this side anymore. The loop below may show it on the other one.
			Grab.Away()
			up = nil
		elseif Grab.over or Grab.On(up, r, x, y, r.side, Grab.PAD) then
			return Grab.Come(up, r)
		end
	end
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
	-- Another piece is being dragged over it.
	if not box or (HUD.InHand() and not HUD.IsDragging(box)) then return end
	Grab.over = true
	Grab.Set(1)
end

-- Only ends the hover color. Grab.Look hides the handle.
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

-- The menu's owner is the piece and not the handle, because a menu closes when its owner hides.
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
	if box.foreign then return end   -- the handle would become a child of a game frame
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
Shy:On("SHY_HUD_LOCK", function()
	Grab.Dirty()
	Grab.Away()
end)
Shy:On("SHY_HUD_LAYOUT", function()
	Grab.Dirty()
	Grab.Away()
end)
-- While a piece is dragged, only its handle stays.
Shy:On("SHY_HUD_MOVING", function()
	local box = Grab.box
	if not box then return end
	if HUD.IsDragging(box) then Grab.Set(1) else Grab.Go() end
end)
-- The piece may have moved away from the mouse, so this doesn't wait for the mouse to move.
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

-- Whether a frame has the four corner brackets. Only the "forged" looks show them. In the others the brackets are
-- hidden, but the frame still counts.
local function Bracketed(frame)
	local brackets = frame.shyBrackets
	if brackets == nil or brackets[4] == nil then return false end
	if brackets[4]:IsShown() then return true end
	local look = frame.shyLook
	return look ~= nil and look.look ~= nil and not Shy.UI.LookSays("forged", look.look)
end

local TRIES = 3   -- how many times a box without brackets is checked again when it shows
local soon, Soon

-- Gives one of our boxes the grip and the drag handle it was made with (box.grip, box.grab). NONE: an empty list.
local Scanned = { NONE = {} }
function Scanned.One(box)
	if box.grab and not Grab.asked[box] then HUD.Grab(box, true) end
	local how = box.grip
	if box.foreign or byBox[box] or how == false or (box.ownSize and not how) then return end
	local on = how and how.over or (Bracketed(box) and box) or nil
	for _, frame in ipairs(handles[box] or Scanned.NONE) do
		if not on and Bracketed(frame) then on = frame end
	end
	if how and not on then on = box end
	if on then
		local opts = how or {}
		opts.over = on
		HUD.Grip(box, opts)
	elseif not waiting[box] then
		-- Its panel may only be built when it first shows.
		waiting[box] = 0
		box:HookScript("OnShow", function(self)
			if byBox[self] or waiting[self] >= TRIES then return end
			waiting[self] = waiting[self] + 1
			Soon()
		end)
	end
end

HUD.GripNow = Scanned.One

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

-- /shy grip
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
		arrow:IsShown() and ("drawn for " .. tostring(arrow.point)) or "the game's", BLANK .. " " .. tostring(arrow.hid),
		tostring(C_CVar.GetCVar("cursorSizePreferred")), Whole(arrow.tex:GetWidth()))
	return table.concat(lines, "\n")
end

-- A theme change repaints the art, so handles that aren't lit are set back to dark.
Shy:On("SHY_THEME", function()
	for _, g in ipairs(grips) do
		for _, h in ipairs(g.all) do
			if Lit(h) then
				Dress(h)
				Refresh(h)
			elseif h.level ~= 0 or h.target ~= 0 or (h.flash or 0) > 0 then
				h.target, h.level = 0, 0
				h.art:SetAlpha(0)
				h:SetScript("OnUpdate", nil)
			end
		end
	end
	HOLD.Look()   -- the outline may have another thickness now
	local f = Grab.frame
	if f then
		for i = 1, 3 do
			f.rest[i]:Dress()
			f.hot[i]:Dress()
		end
	end
end)

-- For debugging. nil: it isn't in the command list.
Shy.Command("grip", nil, function()
	UI.ShowCopyBox("Corner grips", HUD.GripReport())
end)
