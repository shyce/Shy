-- Housings: the background panels behind action bars and other pieces of the screen. There are two sorts.
--
-- 1. Followed or placed (Shy.Housings.New). Placed by coordinates, so it can move in combat. Its owner places it
-- (h:Place), or it follows a list of frames. Those are measured every frame in Edit Mode or while you drag a piece,
-- else only after a change. Two followed housings closer than their padding both stop halfway, so UI.Meet draws them
-- as one outline.
--
--   Shy.Housings.New{ name = "Global" | nil, strata = "LOW", level = 30,
--                     key = "shybars.bar1" | nil,     -- see h:Key
--                     frame = frame | nil,            -- a frame to draw on, else one is made
--                     make = { ... },                 -- UI.Panel's options, else MAKE
--                     fill = color | nil,             -- for UI.SetFill
--                     frames = { frame, ... } | function() return { ... } end,   -- the frames to follow
--                     shape = function(l, b, r, t) return l, b, r, t end,          -- their bounds to the housing's
--                     pad = 8,                        -- without a shape: padding on every side
--                     stays = function() return on end, -- true: what's docked to it stays put while its frames are
--                                                     -- hidden, since it's coming back
--                     alone = true }                  -- the owner draws it: it gets no look and never joins another
--     -> h
--   h.frame                     the panel's frame
--   h:Place(l, b, r, t, keep)   places it, in UIParent units. keep: its content's insets, for UI.LookContent
--   h:Out(side, k)              slides it in toward an edge ("left", "right", "top", "bottom"): k is 1 for all of it,
--                               0 for hidden. A drawer slides its bars' housing with this.
--   h:Rect() -> l, b, r, t      its full place, even while slid in; nil while it has none
--   h:Away()                    hides it
--   h:Measure()                 measures all followed housings now
--   h:Release()                 stops following and hides it
--   h:Key(key)                  files it under a piece's id (nil for none), so other files find it with Of. h.key
--   Shy.Housings.Of(key) -> h   the housing filed under that id, or nil
--   Shy.Housings.Around(box) -> h   the followed housing around a piece, or nil. h.lead is the first piece in it.
--   Shy.Housings.Is(frame) -> on    whether a frame is any housing's
--   Shy.Housings.Stand(key, fn) a frame of someone else's that followed housings stop at. fn() returns its l, b, r, t,
--                               or nil. A nil fn removes it.
--   Shy.Housings.Measure()      measures all followed housings now
--   Shy.Housings.Touch()        measures next frame, and again once things settle
--
-- 2. Groups (Shy.Housings.Groups). One housing behind each group of docked pieces. The "root" is the piece the others
-- are docked to, and its id is the housing's key. The housing is anchored to the root, so it follows a drag without
-- measuring. If the root is protected, only the housing's alpha can change in combat. Groups are laid out again when
-- a dock, a place, a size, a switch or the look changes. Dragging a piece splits it off into a separate group.
--
-- A docked piece is "attached" (above or below its host, sharing one housing) or a "flyout" (beside it, with a
-- separate housing). A bar docked to something that isn't a bar (the pet bar under your target) is always separate.
-- A protected game bar can't dock to our bars (HUD.Refused). Right above or below them it joins their housing anyway
-- (G.next). If it's narrower than they are (the pet bar), it gets a "tab": a housing as wide as the bar, with one outline
-- around it and the main one (G.tab).
-- Action bars have a housing by default. You can change both in Edit Mode, saved with the layout.
--
--   Shy.Housings.Pads(x) -> l, t, r, b        padding between a housing's edge and its content: the look's art plus
--                                              Margin. x is a look or a housing's shyLook, nil for the current look.
--   Shy.Housings.Margin(x) -> units           the space between the art and the content
--   Shy.Housings.BarGap(box) -> units         the gap between a bar's buttons, or nil if it isn't one of our bars
--   Shy.Housings.Kind(box) -> "attached" | "flyout"
--   Shy.Housings.Windowed(box) -> on          true for a piece that draws a panel (chat, the meter, the quests). It
--                                              never shares a bar's housing, and docks to the housing's border.
--   Shy.Housings.Housed(box) -> on            whether the piece's group has a housing
--   Shy.HUD.SetDockKind(box, kind)            saves a docked piece's kind in this layout; nil for the default
--   Shy.HUD.SetHoused(box, on)                saves whether its group has a housing; nil for the default
--   Shy.Housings.Groups.Want(fn)              sets how housings look. fn(root, members) returns nil for none, or
--                                              { make, fill, level, strata, shape = function(root, l, b, r, t) that
--                                              returns the final bounds in UIParent units, skip = function(box) that
--                                              returns true to leave a piece out, more = function(root) that
--                                              returns the bounds of other frames to stand behind as well, or nil }
--   Shy.Housings.Groups.Soon(quiet)           lays the groups out next frame. quiet: a piece only moved or changed
--                                              size, so only fire the event if a housing changed.
--   Shy.Housings.Groups.Lay()                 lays them out now. In combat only if no housing is placed yet, and again
--                                              after combat
--   Shy.Housings.Groups.Of(box) -> h          the housing behind the piece's group, or nil
--   h.root, h.members                         the group's root and all its pieces, the root included
--
-- Fires "SHY_HOUSINGS" after the groups are laid out (see `quiet`).

local Shy = Shy
local UI = Shy.UI
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- Rounds `v` to a whole screen pixel. `per` is pixels per unit (Shy.Per); nil leaves it as it is.
local function Px(v, per) return per and floor(v * per + 0.5) / per or v end

local Housings = {}
Shy.Housings = Housings

Housings.PAD = 8
Housings.SETTLE = 0.3   -- seconds until the second measure (Touch)
Housings.TOL = 1        -- frames can overlap this much and still count as side by side

local followed = {}   -- the followed housings
local stands = {}     -- Housings.Stand: key -> fn
local keyed = {}      -- piece id -> housing (h:Key)
local drawnOn = setmetatable({}, { __mode = "k" })   -- every housing's frame
local around, was = {}, {}   -- piece -> the followed housing around it, now and at the last measure
local pieces = setmetatable({}, { __mode = "k" })    -- frame -> its piece (Piece)
local Housing = {}
Housing.__index = Housing

local MAKE = { cap = true, bars = true, facets = false, line = false, brackets = 10 }

local function Put(h, l, b, r, t)
	local f = h.frame
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
	f:SetSize(max(1, r - l), max(1, t - b))
end

-- Places the frame at h.rect, slid in by h.side and h.k (h:Out).
local function Show(h)
	local rect, side, k = h.rect, h.side, h.k
	if not rect then return end
	if k <= 0.001 then
		if h.frame:IsShown() then
			h.frame:Hide()
			if UI.Meet then UI.Meet.Soon() end
		end
		return
	end
	local l, b, r, t = rect[1], rect[2], rect[3], rect[4]
	if k < 1 then
		if side == "left" then r = l + (r - l) * k
		elseif side == "right" then l = r - (r - l) * k
		elseif side == "top" then b = t - (t - b) * k
		elseif side == "bottom" then t = b + (t - b) * k end
	end
	Put(h, l, b, r, t)
	if not h.frame:IsShown() then h.frame:Show() end
	if UI.Meet then UI.Meet.Soon() end
end

-- Draws the panel. Called the first time it's placed, so one that never shows costs nothing.
local function Dress(h)
	local frame = h.frame
	if h.alone or frame.shyLook then return end
	UI.Panel(frame, h.make)
	if h.fill then UI.SetFill(frame, h.fill) end
end

function Housing:Place(l, b, r, t, keep)
	Dress(self)
	local rect = self.rect or {}
	rect[1], rect[2], rect[3], rect[4] = l, b, r, t
	self.rect = rect
	UI.LookContent(self.frame.shyLook, keep)
	Show(self)
end

function Housing:Out(side, k)
	self.side, self.k = side, max(0, min(1, k or 1))
	-- `root` is only set for a group's housing.
	if self.root then Housings.Groups.Hang(self) else Show(self) end
end

function Housing:Rect()
	if self.root then
		-- at: the offsets from the root's bottom left corner.
		local at = self.at
		if not (at and at.to) then return nil end
		local l, b = Shy.HUD.Act.Rect(at.to)
		if not l then return nil end
		return l + at[1], b + at[2], l + at[3], b + at[4]
	end
	local rect = self.rect
	if not rect then return nil end
	return rect[1], rect[2], rect[3], rect[4]
end

function Housing:Away()
	self.rect = nil
	if self.frame:IsShown() then
		self.frame:Hide()
		if UI.Meet then UI.Meet.Soon() end
	end
end

local EMPTY_LIST = {}
-- Fades a followed housing with its frames: it takes the highest alpha of them.
local function Alpha(h)
	local list = h.list
	if not list then return end
	local a = 0
	for i = 1, #list do
		local own = list[i]:GetAlpha()
		if own == nil or issecretvalue(own) then return end
		a = max(a, own)
	end
	if h.alpha ~= a then
		h.alpha = a
		h.frame:SetAlpha(a)
	end
end

-- Returns the frames a housing follows now, and hooks new ones for Alpha.
local function Frames(h)
	local frames = h.frames
	if type(frames) == "function" then frames = frames() end
	if not frames then
		h.list = nil
		return EMPTY_LIST
	end
	for i = 1, #frames do
		local frame = frames[i]
		if not h.hooked[frame] then
			h.hooked[frame] = true
			hooksecurefunc(frame, "SetAlpha", function() if h.following then Alpha(h) end end)
		end
	end
	h.list = frames
	return frames
end

-- Returns the bounds of a housing's frames together: nil if none is on screen, false if one is secret. Union and Shape
-- reuse their tables (unionKept, outKept), since Edit Mode measures every frame.
local function Union(h)
	local u
	for _, frame in ipairs(Frames(h)) do
		local l, b, r, t = UI.ScreenRect(frame)
		if l == false then return false end
		if l then
			if u then
				u[1], u[2], u[3], u[4] = min(u[1], l), min(u[2], b), max(u[3], r), max(u[4], t)
			else
				u = h.unionKept or {}
				h.unionKept = u
				u[1], u[2], u[3], u[4] = l, b, r, t
			end
		end
	end
	return u
end

-- Returns the housing's bounds for its frames' bounds `u`.
local function Shape(h, u)
	local o = h.outKept or {}
	h.outKept = o
	if h.shape then
		o[1], o[2], o[3], o[4] = h.shape(u[1], u[2], u[3], u[4])
	else
		local pad = h.pad
		o[1], o[2], o[3], o[4] = u[1] - pad, u[2] - pad, u[3] + pad, u[4] + pad
	end
	return o
end

-- How far two spans overlap. Negative if they're apart.
local function Across(a1, a2, b1, b2) return min(a2, b2) - max(a1, b1) end

-- Ends two followed housings halfway between their frames if they'd overlap otherwise.
local function Meet(a, b)
	local fa, fb, oa, ob = a.union, b.union, a.out, b.out
	local tol = Housings.TOL
	if Across(oa[2], oa[4], ob[2], ob[4]) > 0 then
		if fa[3] <= fb[1] + tol and oa[3] > ob[1] then
			local mid = (fa[3] + fb[1]) / 2
			oa[3], ob[1] = mid, mid
		elseif fb[3] <= fa[1] + tol and ob[3] > oa[1] then
			local mid = (fb[3] + fa[1]) / 2
			ob[3], oa[1] = mid, mid
		end
	end
	if Across(oa[1], oa[3], ob[1], ob[3]) > 0 then
		if fa[4] <= fb[2] + tol and oa[4] > ob[2] then
			local mid = (fa[4] + fb[2]) / 2
			oa[4], ob[2] = mid, mid
		elseif fb[4] <= fa[2] + tol and ob[4] > oa[2] then
			local mid = (fb[4] + fa[2]) / 2
			ob[4], oa[2] = mid, mid
		end
	end
end

-- Ends a followed housing at the edge of a frame `s` from Housings.Stand. The middle of its frames decides which side
-- of `s` it's on, so a small overlap doesn't matter.
local function Against(h, s)
	local f, o = h.union, h.out
	if (f[1] + f[3]) / 2 >= s[1] and (f[1] + f[3]) / 2 <= s[3] and (f[2] + f[4]) / 2 >= s[2] and (f[2] + f[4]) / 2 <= s[4] then
		return   -- inside it
	end
	local cx, cy = (f[1] + f[3]) / 2, (f[2] + f[4]) / 2
	if Across(o[1], o[3], s[1], s[3]) > 0 and Across(f[1], f[3], s[1], s[3]) > 0 then
		if cy > s[4] and o[2] < s[4] then o[2] = min(s[4], cy)
		elseif cy < s[2] and o[4] > s[2] then o[4] = max(s[2], cy) end
	elseif Across(o[2], o[4], s[2], s[4]) > 0 and Across(f[2], f[4], s[2], s[4]) > 0 then
		if cx > s[3] and o[1] < s[3] then o[1] = min(s[3], cx)
		elseif cx < s[1] and o[3] > s[1] then o[3] = max(s[1], cx) end
	end
end

-- Returns the HUD piece a frame belongs to: the one that adopted it, the frame itself, or its parent. Else nil.
local function Piece(frame)
	local box = pieces[frame]
	if box then return box end
	local HUD = Shy.HUD
	local up = frame:GetParent()
	box = HUD.Adopted(frame)
	if not box and frame.id and HUD.Find(frame.id) == frame then box = frame end
	if not box and up and up.id and HUD.Find(up.id) == up then box = up end
	pieces[frame] = box
	return box
end

-- Updates `around` and each housing's lead. Returns true if `around` changed.
local function Note()
	around, was = wipe(was), around
	for _, h in ipairs(followed) do
		if h.rect and not h.alone then
			h.lead = nil
			if h.list then
				for _, frame in ipairs(h.list) do
					local box = Piece(frame)
					if box then
						h.lead = h.lead or box
						around[box] = around[box] or h
					end
				end
			end
		end
	end
	-- Hidden for now but coming back (`stays`): keep it, so what's docked to it doesn't move.
	for box, h in pairs(was) do
		if not (around[box] or h.rect) and h.following and h.stays and h.stays() then around[box] = h end
	end
	for box, h in pairs(around) do
		if was[box] ~= h then return true end
	end
	for box in pairs(was) do
		if not around[box] then return true end
	end
	return false
end

function Housings.Around(box)
	return box and around[box] or nil
end

function Housings.Is(frame)
	return frame ~= nil and drawnOn[frame] == true
end

-- Reused, since this can run every frame.
local live, standing = {}, {}
function Housings.Measure()
	for i = #live, 1, -1 do live[i] = nil end
	for _, h in ipairs(followed) do
		local u = Union(h)
		if u == false then
			h.union = nil   -- secret, so leave it where it is
		elseif not u then
			h.union = nil
			h:Away()
		else
			h.union, h.out = u, Shape(h, u)
			live[#live + 1] = h
		end
	end
	for i = 1, #live do
		for j = i + 1, #live do
			if not (live[i].alone or live[j].alone) then Meet(live[i], live[j]) end
		end
	end
	for _, fn in pairs(stands) do
		local l, b, r, t = fn()
		if l then
			local s = standing
			s[1], s[2], s[3], s[4] = l, b, r, t
			for _, h in ipairs(live) do
				if not h.alone then Against(h, s) end
			end
		end
	end
	for _, h in ipairs(live) do
		local u, o = h.union, h.out
		local keep = h.keep or {}
		h.keep = keep
		keep[1], keep[2], keep[3], keep[4] = max(0, u[1] - o[1]), max(0, o[4] - u[4]), max(0, o[3] - u[3]), max(0, u[2] - o[2])
		local was = h.rect
		if not (was and h.frame:IsShown() and abs(was[1] - o[1]) < 0.01 and abs(was[2] - o[2]) < 0.01
			and abs(was[3] - o[3]) < 0.01 and abs(was[4] - o[4]) < 0.01) then
			h:Place(o[1], o[2], o[3], o[4], keep)
		end
		Alpha(h)
	end
	-- A window docked to a piece is anchored to the housing around it, and laying the groups out anchors it again.
	if Note() then Housings.Groups.Soon() end
end

function Housing:Measure() Housings.Measure() end

function Housing:Release()
	self.following = false
	for i = #followed, 1, -1 do
		if followed[i] == self then table.remove(followed, i) end
	end
	self:Away()
end

function Housings.Stand(key, fn)
	stands[key] = fn
end

function Housing:Key(key)
	if self.key == key then return end
	if self.key and keyed[self.key] == self then keyed[self.key] = nil end
	self.key = key
	if key then keyed[key] = self end
end

function Housings.Of(key)
	return key and keyed[key] or nil
end

-- FollowRun measures every frame in Edit Mode or while a piece is dragged (`watching`). In a drag it skips frames where
-- the cursor didn't move (followX, followY), unless followDirty.
local driver, follow, pending, watching
local followX, followY, followDirty = nil, nil, true

-- Whether moving `box` can move a followed housing.
local function FollowsBox(box)
	if #followed == 0 then return false end
	if type(box) ~= "table" then return true end
	if around[box] ~= nil or rawget(box, "foreign") ~= nil then return true end
	if next(stands) ~= nil and Housings.IsBar and Housings.IsBar(box) then return true end
	for b in pairs(around) do
		local up, k = b, 0
		while up and k < 8 do
			up = rawget(up, "dockedBy") or rawget(up, "leader")
			if up == box then return true end
			k = k + 1
		end
	end
	return false
end

local function FollowRun()
	if not watching or #followed == 0 then
		watching = false
		followX, followY, followDirty = nil, nil, false
		return false
	end
	local edit = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
	local held = Shy.HUD and Shy.HUD.InHand and Shy.HUD.InHand()
	if not edit and held then
		local x, y = GetCursorPosition()
		if not followDirty and x == followX and y == followY then return true end
		followX, followY, followDirty = x, y, false
	else
		followX, followY, followDirty = nil, nil, false
	end
	Housings.Measure()
	if edit or held then return true end
	watching = false
	return false
end
local function Watch(on)
	watching = on and true or false
	if watching then followDirty = true else followX, followY = nil, nil end
	if not follow then return end
	if watching and #followed > 0 then
		follow:Wake()
	else
		follow:Rest()
	end
end

local function Settled()
	pending = nil
	Housings.Measure()
end
function Housings.Touch()
	if #followed == 0 then return end
	followDirty = true
	if pending then return end
	pending = true
	C_Timer.After(0, Housings.Measure)
	C_Timer.After(Housings.SETTLE, Settled)
end

local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED" }

local function Start()
	if driver then return end
	driver = CreateFrame("Frame")
	follow = Shy.Driver(driver, "look: followed housings", FollowRun)
	follow:Rest()
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	driver:SetScript("OnEvent", Housings.Touch)
	if EventRegistry then
		EventRegistry:RegisterCallback("EditMode.Enter", function() Watch(true) end, Housings)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			Watch(false)
			Housings.Touch()
		end, Housings)
	end
	Shy:On("SHY_HUD_MOVING", function(box)
		local edit = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
		if edit or FollowsBox(box) then Watch(true) end
	end)
	Shy:On("SHY_HUD_MOVED", function(box)
		local edit = EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
		Watch(edit == true)
		if edit or FollowsBox(box) then Housings.Touch() end
	end)
	Shy:On("SHY_HUD_RESIZED", function(box)
		if FollowsBox(box) then Housings.Touch() end
	end)
	Shy:On("SHY_HUD_LAYOUT", Housings.Touch)
	if MultiActionBar_Update then hooksecurefunc("MultiActionBar_Update", Housings.Touch) end
end

function Housings.New(def)
	def = def or {}
	local frame = def.frame
	if not frame then
		frame = CreateFrame("Frame", def.name, UIParent)
		frame:SetFrameStrata(def.strata or "LOW")
		frame:SetFrameLevel(def.level or 30)
		frame:EnableMouse(false)
		frame:Hide()
	end
	local h = setmetatable({ frame = frame, side = "left", k = 1, frames = def.frames, shape = def.shape,
		make = def.make or MAKE, fill = def.fill, pad = def.pad or Housings.PAD, stays = def.stays, hooked = {},
		alone = def.alone }, Housing)
	drawnOn[frame] = true
	h:Key(def.key)
	if def.frames then
		Start()
		h.following = true
		followed[#followed + 1] = h
		if watching then Watch(true) end
		Housings.Touch()
	end
	return h
end

---------------------------------------------------------------------------
-- Groups
---------------------------------------------------------------------------

function Housings.Margin(x)
	return max(UI.LOOK_MARGIN, tonumber(UI.LookDocks(x).margin) or UI.LOOK_MARGIN)
end
function Housings.Pads(x)
	x = x or Shy.Theme.Look()
	local l, t, r, b = UI.LookReach(x)
	local m = Housings.Margin(x)
	return l + m, t + m, r + m, b + m
end

-- Returns the largest Pads of any look (l, t, r, b), and sets G.most to the largest gap between two separate housings,
-- with the art drawn past their frames. Cached until a look is added.
local reach = { n = -1 }
function Housings.Reach()
	local names, n = UI.LOOK_NAMES or Housings.Groups.none, 0
	for _ in pairs(names) do n = n + 1 end
	if reach.n ~= n then
		local l, t, r, b, most = 0, 0, 0, 0, 0
		for name in pairs(names) do
			local ok, bl, bt, br, bb = pcall(Housings.Pads, name)
			if ok and bl then l, t, r, b = max(l, bl), max(t, bt), max(r, br), max(b, bb) end
			local fine, out = pcall(UI.LookOut, name)
			most = max(most, Housings.Gap(name) + 2 * (fine and out or 0))
		end
		reach.n, reach[1], reach[2], reach[3], reach[4] = n, l, t, r, b
		Housings.Groups.most = most
	end
	return reach[1], reach[2], reach[3], reach[4]
end

-- byRoot   root id -> housing, kept once made
-- of       piece -> the housing behind its group
-- cache    a table while Lay runs, else false (HostOf, G.Def)
-- due      Lay runs next frame. late: the full pass waits for combat to end.
-- DEPTH    the longest chain of docks to follow
-- LEAST    smaller changes of an offset are ignored
-- EMPTY    a piece this small has nothing in it and doesn't count
-- lone     `housed` pieces with nothing docked to them (Housings.Housed)
-- next     a game bar that can't dock -> the piece it's right above or below. nextOn: the side of that piece. Both from
--          the last Lay (G.Near)
-- tab      the bars in `next` that have a tab. The others share the piece's housing
-- INSET    how much narrower than that piece a bar has to be at both ends to get a tab
-- TUCK     how far a tab's frame continues behind the main housing, clipped, to hide the border on that side
-- PAST     how far around its frame a tab's clip frame and the opening for it reach, enough for any look's art
local G = { byRoot = {}, of = setmetatable({}, { __mode = "k" }), due = false, late = false, cache = false, DEPTH = 8, LEAST = 0.01,
	EMPTY = 1, hooked = setmetatable({}, { __mode = "k" }), KINDS = { attached = true, flyout = true }, none = {},
	lone = setmetatable({}, { __mode = "k" }), next = setmetatable({}, { __mode = "k" }), nextOn = setmetatable({}, { __mode = "k" }),
	tab = setmetatable({}, { __mode = "k" }), INSET = 16, TUCK = 64, PAST = 64 }
Housings.Groups = G

local function Known(v) return v ~= nil and not issecretvalue(v) end

-- Returns a piece's saved entry in the current layout, or nil. `make` creates it.
local function Saved(box, make)
	local db = Shy.core and Shy.core.db
	local hud = db and db.hud
	if type(hud) ~= "table" then return nil end
	local saved = hud[box.id]
	if not saved and make then
		saved = {}
		hud[box.id] = saved
	end
	return saved
end

-- Shy.HUD.HostOf, the piece a piece is docked to. Cached during Lay, because it can be slow.
function Housings.HostOf(box)
	local cache = G.cache
	if not cache then return Shy.HUD.HostOf(box) end
	local hosts = cache.hosts
	if not hosts then
		hosts = {}
		cache.hosts = hosts
	end
	local host = hosts[box]
	if host == nil then
		host = Shy.HUD.HostOf(box) or false
		hosts[box] = host
	end
	return host or nil
end
local HostOf = Housings.HostOf

-- True for a game window with a panel, and for any piece of ours except bars and pieces made to stack with them (the
-- experience bar, the info bars: HUD.Skirts).
function Housings.Windowed(box)
	if not box or box.window or Housings.IsBar(box) then return false end
	if box.foreign then return box.host == true or Shy.HUD.HousingOf(box.foreign) ~= nil end
	local skirts = Shy.HUD.Skirts
	return not (skirts and skirts(box))
end

-- The saved kind, else the dock plan's (Docks.lua), else by side: a flyout beside its host, attached above or below.
function Housings.Kind(box)
	local saved = Saved(box)
	if saved and G.KINDS[saved.kind] then return saved.kind end
	local docks = Shy.HUD.Docks
	local planned = docks and docks.Kind and docks.Kind(box)
	if planned then return planned end
	-- Windowed pieces are always flyouts, so they never share a bar's housing.
	if box.foreign then
		if Shy.HUD.HousingOf(box.foreign) then return "flyout" end
	elseif Housings.Windowed(box) then
		local host = HostOf(box)
		if host and host ~= box and Housings.Housed(host) then return "flyout" end
	end
	local side = box.dockedOn
	return (side == "LEFT" or side == "RIGHT") and "flyout" or "attached"
end

-- Whether a piece is shown and takes part in groups.
local function Up(box)
	if rawget(box, "window") or rawget(box, "retired") or rawget(box, "still") or rawget(box, "carried")
		or rawget(box, "leader") or rawget(box, "over") then return false end
	local foreign = rawget(box, "foreign")
	local shown = (foreign or box):IsShown()
	if not (Known(shown) and shown == true) then return false end
	-- Shown but empty: no space for it until it has something.
	local emptyFn = not foreign and rawget(box, "emptyFn")
	return not (emptyFn and emptyFn() == true)
end

-- Bar(box): whether the piece is one of Shy.Bars, whose `rule` is the piece's id ("shybars.bar1",
-- "game.PetActionBar"). Don't use box.bars for this. It only means that stack pieces can dock above and below, and the
-- map and chat have it too. findBar is the loop's state, kept so a call makes no closure.
G.findBar = { id = nil, foreign = nil, found = false }
function G.findBar.Each(bar)
	local fb = G.findBar
	if not fb.found and (bar.rule == fb.id or (fb.foreign and bar.frame == fb.foreign)) then fb.found = true end
end
local function Bar(box)
	if not (box and Shy.Bars) then return false end
	local fb = G.findBar
	fb.id, fb.foreign, fb.found = rawget(box, "id"), rawget(box, "foreign"), false
	Shy.Bars.Each(nil, fb.Each)
	fb.foreign = nil
	return fb.found
end

-- True for any action bar, ours or the game's, and for a piece with `housed` set (the experience bar). Cached until
-- SHY_BARS, since a drag asks this often.
G.bars = setmetatable({}, { __mode = "k" })
local function IsBar(box)
	if box and box.housed then return true end
	local is = G.bars[box]
	if is == nil then
		is = Bar(box)
		G.bars[box] = is
	end
	return is
end
Housings.IsBar = IsBar

-- Housings.BarGap, measured between the bar's first two buttons, in UIParent units. Nil for a bar with one button too.
-- Cached until the bars, a size or the scale change. G.find is the loop's state.
G.gaps = setmetatable({}, { __mode = "k" })
G.find = { id = nil, bar = nil }
function G.find.Each(bar)
	local find = G.find
	if not find.bar and bar.rule == find.id then find.bar = bar end
end
local function Gap(bar)
	local a, b = bar.cells and bar.cells[1], bar.cells and bar.cells[2]
	a, b = a and a.button, b and b.button
	if not (a and b) then return nil end
	local al, ab, ar, at = a:GetLeft(), a:GetBottom(), a:GetRight(), a:GetTop()
	local bl, bb, br, bt = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
	if not (Known(al) and Known(ab) and Known(ar) and Known(at) and Known(bl) and Known(bb) and Known(br) and Known(bt)) then
		return nil
	end
	local g
	if math.abs(ab - bb) < 0.5 then
		g = bl > al and bl - ar or al - br
	else
		g = bb < ab and ab - bt or bb - at
	end
	local s = a:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if not (Known(s) and g >= 0) then return nil end
	return g * s
end
function Housings.BarGap(box)
	if not box or box.foreign then return nil end
	local g = G.gaps[box]
	if g == nil then
		g = false
		if Shy.Bars and Shy.Bars.Each then
			local find = G.find
			find.id, find.bar = box.id, nil
			Shy.Bars.Each(nil, find.Each)
			if find.bar then g = Gap(find.bar) or false end
			find.id, find.bar = nil, nil
		end
		G.gaps[box] = g
	end
	return g or nil
end

-- Whether a hidden game bar keeps its housing, at alpha 0. The game can show the pet bar in combat, when a housing can't
-- be made or placed, but its alpha can still change (Fade). Not for one docked in a group: its housing would cover the
-- group's, so that waits for combat to end.
local Root
local function Resting(box)
	if not box.foreign or box.window or box.retired or box.still or box.carried or box.leader then return false end
	local shown = box.foreign:IsShown()
	return Known(shown) and shown == false and IsBar(box)
end
local function Waits(box) return Resting(box) and Root(box) == box end

-- Returns what a piece is docked to. If that piece is turned off (the experience bar at the level cap), returns the
-- one whose place it takes. For a game bar that can't dock, returns the piece it's next to.
local function Above(box)
	local HUD = Shy.HUD
	return HostOf(box) or (HUD.Vacated and HUD.Vacated(box)) or G.next[box] or nil
end

-- Returns the piece at the top of a chain of docks, through flyouts too. The group's style is saved on it. Compare Root.
local function Top(box)
	local up, n = box, 0
	while n < G.DEPTH do
		local host = Above(up)
		if not host or host == box then break end
		up, n = host, n + 1
	end
	return up
end

-- Styles for pieces that are "apart" from their host (Housings.Apart):
--   joined     the panels touch and share one outline, with a thin line between them
--   separate   one whole panel each, with a gap between
G.STYLES = { joined = true, separate = true }
G.LINE = { alpha = 0.55, pixels = 1 }   -- the line between joined panels. A look's `separator` replaces the alpha.
function Housings.LookStyle(look)
	local family = UI.LookDocks(look)
	if G.STYLES[family.groups] then return family.groups end
	return "joined"
end

-- Returns the gap between two separate housings in a look.
function Housings.Gap(look)
	return tonumber(UI.LookDocks(look).gap) or Shy.HUD.SEAM
end

-- Returns "joined" or "separate" for the piece's group: as set for the group in this layout, else for all groups, else
-- the look's.
function Housings.Style(box)
	local saved = box and Saved(Top(box))
	if saved and G.STYLES[saved.groups] then return saved.groups end
	local db = Shy.core and Shy.core.db
	if db and G.STYLES[db.groupStyle] then return db.groupStyle end
	return Housings.LookStyle()
end

-- Whether a docked piece looks like a separate part instead of more of the same bar: a flyout, a piece with `apart` set,
-- or a dock the plan marks so (Docks.lua, as for the pet bar under the experience bar).
function Housings.Apart(box)
	if box.apart or Housings.Kind(box) == "flyout" then return true end
	local docks = Shy.HUD.Docks
	return docks ~= nil and docks.Apart ~= nil and docks.Apart(box) == true
end

-- Whether a docked piece gets a separate housing: a flyout, or one that's apart in a "separate" group.
-- `host`, `side` and `as` (a kind) ask about a dock it's being dragged to. Nil means the one it's in.
local function Separated(box, host, side, as)
	local now = host == nil or host == HostOf(box)
	local kind = as
	if not kind and now then
		kind = Housings.Kind(box)
	elseif not kind then
		kind = (side == "LEFT" or side == "RIGHT") and "flyout" or "attached"
	end
	if kind == "flyout" then return true end
	local apart = box.apart == true
	if not apart then
		if now then
			apart = Housings.Apart(box)
		else
			local docks = Shy.HUD.Docks
			apart = docks ~= nil and docks.ApartTo ~= nil and docks.ApartTo(box, host) == true
		end
	end
	return apart and Housings.Style(now and box or host) == "separate"
end

-- Returns the root of a piece's group: the top of its chain of docks, stopping at a piece being dragged or one that's
-- Separated. If the top isn't a bar (your target frame), it's the highest bar instead, so bars there have a housing.
-- Hidden hosts are passed through, so a group doesn't split when a piece in the middle hides. The exception is an action
-- bar that's off in a layout with fixed places (HUD.Keeping): its row stays empty, and no housing is drawn around it.
function Root(box)
	local HUD = Shy.HUD
	local up, top, n, bar = box, box, 0, nil
	while n < G.DEPTH do
		if up == box or Up(up) then
			top = up
			if IsBar(up) then bar = up end
		end
		if HUD.IsDragging(up) then break end
		local host = Above(up)
		if not host or host == box or G.tab[up] or (not G.next[up] and Separated(up)) then break end
		if not host.housed and HUD.Keeping and HUD.Keeping(up) and IsBar(host) then break end
		up, n = host, n + 1
	end
	if bar and not IsBar(top) then return bar end
	return top
end
-- A `housed` piece (the experience bar) with nothing docked to it draws a panel, so it gets no housing (G.lone).
function Housings.Housed(box)
	local root = Root(box)
	local saved = Saved(root)
	if saved and saved.housed ~= nil then return saved.housed == true end
	return IsBar(root) and not G.lone[root]
end

-- The setters below save to the current layout, on the piece or on its group's top piece, and Edit Mode can undo them.
-- They return false for a value that isn't valid. Nil goes back to the default.
function Housings.SetDockKind(box, kind)
	if not box or (kind ~= nil and not G.KINDS[kind]) then return false end
	local saved = Saved(box, kind ~= nil)
	if saved then saved.kind = kind end
	if Shy.HUD.Undo then Shy.HUD.Undo.Note(box) end
	G.Soon()
	if Shy.HUD.Panel and Shy.HUD.Panel.Refresh then Shy.HUD.Panel.Refresh() end
	return true
end

function Housings.SetHoused(box, on)
	if not box then return false end
	local root = Root(box)
	if on ~= nil then on = on and true or false end
	local saved = Saved(root, on ~= nil)
	if saved then saved.housed = on end
	if Shy.HUD.Undo then Shy.HUD.Undo.Note(root) end
	G.Soon()
	return true
end
Shy.HUD.SetDockKind, Shy.HUD.SetHoused = Housings.SetDockKind, Housings.SetHoused

-- `style` is "joined" or "separate".
function Housings.SetStyle(box, style)
	if not box or (style ~= nil and not G.STYLES[style]) then return false end
	local top = Top(box)
	local saved = Saved(top, style ~= nil)
	if saved then saved.groups = style end
	if Shy.HUD.Undo then Shy.HUD.Undo.Note(top) end
	G.Soon()
	return true
end

-- Returns the style set for the piece's group in this layout, or nil.
function Housings.StyleSet(box)
	local saved = box and Saved(Top(box))
	return saved and G.STYLES[saved.groups] and saved.groups or nil
end

-- Whether the style makes a difference for the piece's group: some piece in it is apart and has a housing.
function Housings.Styled(box)
	if not (G.want and box) then return false end
	local top = Top(box)
	local found = false
	Shy.HUD.Each(function(other)
		if not found and other ~= top and Top(other) == top and HostOf(other) and Housings.Apart(other)
			and Housings.Housed(other) then
			found = true
		end
	end)
	return found
end

-- Returns the shyLook of the housing behind the piece, else the current look. A housing's options can make its
-- border wider than the look's, so prefer it for measuring.
function Housings.Worn(box)
	local worn = box and G.of[box]
	return worn and worn.frame.shyLook or Shy.Theme.Look()
end

-- Returns the gap between a host's housing and one docked to it: 0 if joined, else the look's gap plus the art drawn
-- past both frames.
function Housings.Spacing(host, per)
	if Housings.Style(host) ~= "separate" then return 0 end
	local look = Housings.Worn(host)
	return Px(Housings.Gap(look) + 2 * UI.LookOut(look), per or Shy.Per(UIParent))
end

-- Returns the extra distance between a piece and `host` when docked on `side`, in UIParent units, or nil for none. It
-- comes on top of the seam every dock leaves (Shy.HUD.Seam). Two separate housings need room for both their pads and
-- the gap. `as` is a kind to try. Also called for every possible dock during a drag, so keep it cheap.
function Housings.Facing(box, host, side, as)
	if not (G.want and box and host and side) then return nil end
	-- The host is the top or bottom of the screen. The housing reaches the edge, so only the housing's pad counts.
	if host.edge then
		if not (IsBar(box) and Housings.Housed(box)) then return nil end
		local worn = G.of[box]
		local _, pt, _, pb = Housings.Pads(worn and worn.frame.shyLook or Shy.Theme.Look())
		return Px(side == "BOTTOM" and pt or pb, Shy.Per(UIParent)) - Shy.HUD.Seam()
	end
	if not Separated(box, host, side, as) then
		-- Two of our bars in one housing: leave the same gap between them as between their buttons.
		local g = Housings.BarGap(host)
		local own = g and Housings.BarGap(box)
		if not (own and Housings.Housed(host)) then return nil end
		-- Not rounded: a side bar's rows aren't either, and the two have to line up.
		return max(g, own) - Shy.HUD.Seam()
	end
	if host == HostOf(box) then
		if not Housings.Housed(box) then return nil end
	elseif not IsBar(box) then
		return nil
	end
	if not Housings.Housed(host) then return nil end
	local per = Shy.Per(UIParent)
	local look = Housings.Worn(host)
	local pl, pt, pr, pb = Housings.Pads(look)
	local near, far
	if side == "BOTTOM" then near, far = pb, pt
	elseif side == "TOP" then near, far = pt, pb
	elseif side == "LEFT" then near, far = pl, pr
	elseif side == "RIGHT" then near, far = pr, pl
	else return nil end
	return Px(near, per) + Px(far, per) + Housings.Spacing(host, per) - Shy.HUD.Seam()
end

-- Facing as four pads (left, top, right, bottom of the piece), or nil. `side` is nil for the side it's docked on.
function Housings.ArtPads(box, side)
	side = side or (box and box.dockedOn)
	local pad = box and Housings.Facing(box, HostOf(box), side)
	if not pad then return nil end
	if side == "BOTTOM" then return 0, 0, 0, pad end
	if side == "TOP" then return 0, pad, 0, 0 end
	if side == "LEFT" then return 0, 0, pad, 0 end
	return pad, 0, 0, 0
end
Shy.HUD.ArtPads, Shy.HUD.ArtFacing = Housings.ArtPads, Housings.Facing

-- The frame a group's housing is anchored to. `foreign` is the game frame a piece wraps.
local function Anchor(root) return root.foreign or root end

-- Gives a group's housing the highest alpha of its pieces. Runs on every SetAlpha of a piece, so keep it cheap.
local function Fade(h)
	local a = 0
	for _, box in ipairs(h.members) do
		local frame = box.foreign or box
		local own, shown = frame:GetAlpha(), frame:IsShown()
		if not (Known(own) and Known(shown)) then return end
		if shown and own > a then a = own end
	end
	if h.alpha ~= a then
		-- Fading in or out of sight changes which panels share an outline.
		local seen = UI.Meet and UI.Meet.SEEN or 0
		if UI.Meet and (a > seen) ~= ((h.alpha or 0) > seen) then UI.Meet.Soon() end
		h.alpha = a
		h.frame:SetAlpha(h.faded and a * (h.k or 1) or a)
		if h.tabOf then G.Open(h) end
	end
end

-- Runs Fade when a piece's alpha changes or it shows, or when a game frame (the pet bar) shows or hides, which can be in
-- combat. A protected piece can't be hooked in combat, so that waits for the next pass.
local function Hook(box)
	if G.hooked[box] then return end
	if InCombatLockdown() and (box.foreign or box):IsProtected() then return end
	G.hooked[box] = true
	local function Follow()
		local h = G.of[box]
		if h and h.members then Fade(h) end
	end
	-- An undocked game bar that shows or hides joins or leaves the housing it's next to. In combat, Lay waits for the end.
	local function Turned()
		Follow()
		if not HostOf(box) and IsBar(box) then G.Soon(true) end
	end
	if box.foreign then
		if not (Shy.IsScriptless and Shy.IsScriptless(box.foreign)) then
			box.foreign:HookScript("OnShow", Turned)
			box.foreign:HookScript("OnHide", Turned)
		end
	else
		hooksecurefunc(box, "SetAlpha", Follow)
		-- Fade doesn't count a hidden piece, so an alpha set while it was hidden counts from here on.
		box:HookScript("OnShow", Follow)
	end
end

local function Make(root, def)
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:SetFrameStrata(def.strata or "LOW")
	frame:SetFrameLevel(def.level or 30)
	frame:EnableMouse(false)
	frame:Hide()
	local h = setmetatable({ frame = frame, side = "left", k = 1, make = def.make or MAKE, fill = def.fill, hooked = {},
		root = root, members = {} }, Housing)
	drawnOn[frame] = true
	return h
end

-- Updates h.ready: whether the housing is all the way out. A window docked to its bars is anchored to its border then,
-- else to the bars (HUD's Hand.Housing). Laying the groups out anchors the window again, so ask for that unless it's
-- already running.
function G.Ready(h)
	local ready = (h.k or 1) >= 1 and h.frame:IsShown()
	if h.ready == ready then return end
	h.ready = ready
	if not G.cache then G.Soon() end
end

-- Places a housing in combat that isn't placed yet. The one anchor comes last, in case the client counts the frame as
-- protected from then on. h.hung has no offsets, so the first Hang after combat sets both anchors.
function G.HangInCombat(h)
	local at, f = h.at, h.frame
	if h.hung or f:IsProtected() then return end
	local y1, y2 = at[2], at[4]
	if h.tabOf then
		if h.tabOn == "BOTTOM" then y2 = y2 + G.TUCK else y1 = y1 - G.TUCK end
	end
	h.hung = { to = at.to }
	f:ClearAllPoints()
	f:SetSize(at[3] - at[1], y2 - y1)
	f:Show()
	f:SetPoint("BOTTOMLEFT", at.to, "BOTTOMLEFT", at[1], y1)
	if UI.Meet then UI.Meet.Soon() end
	G.Ready(h)
end

-- Anchors the housing to its root by the offsets in h.at, slid in by h.side and h.k. Runs every frame of a drawer's
-- slide, so it only sets what changed.
local function Hang(h)
	local at, f = h.at, h.frame
	if not (at and at.to) then return end
	local k = h.k or 1
	-- Its root is protected, so in combat it only fades instead of sliding (h.faded).
	if InCombatLockdown() and (at.to:IsProtected() or f:IsProtected()) then
		G.HangInCombat(h)
		h.faded = k < 1 or nil
		f:SetAlpha((h.alpha or 1) * k)
		return
	end
	if h.faded then
		h.faded = nil
		f:SetAlpha(h.alpha or 1)
	end
	if k <= 0.001 then
		if f:IsShown() then
			f:Hide()
			if UI.Meet then UI.Meet.Soon() end
		end
		G.Ready(h)
		return
	end
	local x1, y1, x2, y2 = at[1], at[2], at[3], at[4]
	if k < 1 then
		local side = h.side
		if side == "left" then x2 = x1 + (x2 - x1) * k
		elseif side == "right" then x1 = x2 - (x2 - x1) * k
		elseif side == "top" then y1 = y2 - (y2 - y1) * k
		elseif side == "bottom" then y2 = y1 + (y2 - y1) * k end
	end
	if h.tabOf then
		if h.tabOn == "BOTTOM" then y2 = y2 + G.TUCK else y1 = y1 - G.TUCK end
	end
	local hung = h.hung or {}
	h.hung = hung
	local least = G.LEAST
	if hung.to ~= at.to or not hung[1] or abs(hung[1] - x1) > least or abs(hung[2] - y1) > least
		or abs(hung[3] - x2) > least or abs(hung[4] - y2) > least then
		hung.to, hung[1], hung[2], hung[3], hung[4] = at.to, x1, y1, x2, y2
		f:ClearAllPoints()
		f:SetPoint("BOTTOMLEFT", at.to, "BOTTOMLEFT", x1, y1)
		f:SetPoint("TOPRIGHT", at.to, "BOTTOMLEFT", x2, y2)
		if UI.Meet then UI.Meet.Soon() end
	end
	if not f:IsShown() then
		f:Show()
		if UI.Meet then UI.Meet.Soon() end
	end
	G.Ready(h)
end
G.Hang = Hang

-- Returns the left, bottom, width and height of a piece's visible part (HUD.Face). Cached until G.lays changes: at each
-- layout pass, and within a pass after docked pieces were moved.
G.faces = setmetatable({}, { __mode = "k" })
local function FaceRect(box)
	local kept = G.faces[box]
	if kept and kept.lay == G.lays then return kept[1], kept[2], kept[3], kept[4] end
	local HUD = Shy.HUD
	local l, b, w, h = HUD.Act.Rect(HUD.Face(box))
	if not l then return nil end
	kept = kept or {}
	G.faces[box] = kept
	kept.lay, kept[1], kept[2], kept[3], kept[4] = G.lays, l, b, w, h
	return l, b, w, h
end

-- Returns the middle of the space between a docked piece and its host, on a whole pixel: an x if it's docked to the left
-- or right, else a y.
local function Middle(box, host, per)
	local side = box.dockedOn or G.nextOn[box]
	local fl, fb, fw, fh = FaceRect(box)
	local hl, hb, hw, hh = FaceRect(host)
	if not (fl and hl) then return nil end
	if side == "RIGHT" then return Px((hl + hw + fl) / 2, per)
	elseif side == "LEFT" then return Px((fl + fw + hl) / 2, per)
	elseif side == "BOTTOM" then return Px((fb + fh + hb) / 2, per)
	elseif side == "TOP" then return Px((hb + hh + fb) / 2, per) end
	return nil
end

-- Whether a flyout's housing touches its host's.
local function Meets(box, host)
	return Housings.Style(host) ~= "separate" and IsBar(host)
end

-- Cut and Join take a housing's bounds (left, bottom, right, top) and return them with the edge between a docked piece
-- and its host moved. `own`: the bounds are the docked piece's housing, else the host's.
--
-- Cut is for a piece docked without extra room (no Facing): the edge moves in to the middle between the two.
local function Cut(box, host, own, per, ol, ob, or_, ot)
	local mid = Middle(box, host, per)
	if not mid then return ol, ob, or_, ot end
	local side = box.dockedOn
	local low   -- whether to cut the left or bottom edge, not the right or top
	if side == "RIGHT" or side == "TOP" then low = own else low = not own end
	if side == "LEFT" or side == "RIGHT" then
		if low then ol = max(ol, mid) else or_ = min(or_, mid) end
	else
		if low then ob = max(ob, mid) else ot = min(ot, mid) end
	end
	return ol, ob, or_, ot
end

-- Join is for a piece with extra room (Facing). Both housings take their edge from the same middle, half the gap to each
-- side, so there's no crack between joined ones at any scale.
local function Join(box, host, own, per, ol, ob, or_, ot)
	-- A hidden host's place is taken by the piece, so use the next one up.
	local n = 0
	while host and not Up(host) and n < G.DEPTH do
		local up = HostOf(host)
		if not up then break end
		host, n = up, n + 1
	end
	local mid = Middle(box, host, per)
	if not mid then return ol, ob, or_, ot end
	local g = Housings.Spacing(host, per)
	local side = box.dockedOn
	local dir = (side == "RIGHT" or side == "TOP") and 1 or -1
	local edge = Px(mid - dir * g / 2, per)
	if own then edge = edge + dir * g end
	if side == "RIGHT" then
		if own then ol = edge else or_ = edge end
	elseif side == "LEFT" then
		if own then or_ = edge else ol = edge end
	elseif side == "TOP" then
		if own then ob = edge else ot = edge end
	elseif side == "BOTTOM" then
		if own then ot = edge else ob = edge end
	end
	return ol, ob, or_, ot
end

-- Returns how wide the line around a housing is on each side (left, top, right, bottom): where its background begins.
-- LookReach is no use for that, since it includes art that only some looks have.
function G.Rim(look)
	local at = look.fillAt
	if not at then return 0, 0, 0, 0 end
	return max(0, at[1]), max(0, at[2]), max(0, at[3]), max(0, at[4])
end

-- Returns how wide the solid part of a housing's border is on the left and right: the look's `thick` or `flush`, else
-- where its background begins, else its whole border.
function G.Solid(look)
	local flush = UI.LookSays("thick", look.look) or UI.LookSays("flush", look.look)
	if type(flush) == "function" then flush = flush(look) end
	if type(flush) == "table" then return flush[1], flush[3] end
	if flush then return flush, flush end
	local l, _, r = G.Rim(look)
	if l > 1 and r > 1 then return l, r end
	l, _, r = UI.LookBorder(look)
	return l, r
end

-- Clips a tab's frame where the main housing's background ends, or stops clipping it. h.lap is how far that is inside
-- the main one's edge. Not in combat.
function G.Clip(h)
	local f, clip = h.frame, h.clip
	local to = UIParent
	if h.tabOf then
		if not clip then
			clip = CreateFrame("Frame", nil, UIParent)
			clip:EnableMouse(false)
			clip:SetClipsChildren(true)
			h.clip = clip
		end
		to = clip
		local at, past = h.at, G.PAST
		local x1, y1, x2, y2 = at[1] - past, at[2] - past, at[3] + past, at[4] + past
		if h.tabOn == "BOTTOM" then y2 = at[4] + h.lap else y1 = at[2] - h.lap end
		clip:ClearAllPoints()
		clip:SetPoint("BOTTOMLEFT", at.to, "BOTTOMLEFT", x1, y1)
		clip:SetPoint("TOPRIGHT", at.to, "BOTTOMLEFT", x2, y2)
	end
	if f:GetParent() ~= to then
		-- SetParent resets both.
		local strata, level = f:GetFrameStrata(), f:GetFrameLevel()
		f:SetParent(to)
		f:SetFrameStrata(strata)
		f:SetFrameLevel(level)
	end
	f.shyLook.lap = h.tabOf and h.lap or nil
	f.shyLook.lapOn = h.tabOf and h.tabOn or nil
end

-- Opens the main housing's border where a tab joins it, while the tab is visible, else closes it. The border and the
-- shadow behind the housing get a mask each, per frame they're on and per tab. The background doesn't need one, since it
-- ends where the tab begins. A mask hides what's under its rect, so a closed one is moved off the screen. Only regions and
-- masks change, which is allowed in combat.
--   DEEP   how far into the main housing the border's mask reaches at least: leaves, icicles and rivets go further in than
--          LookReach
G.FAR, G.DEEP = -20000, 14
G.CUTS = { "edge", "behind" }
-- tab: h.opening. tab.edge and tab.behind are the rects of the two masks, relative to the bottom left of `first`, the main
-- housing's frame.
function G.MaskAll(frame, tab, first)
	local masks = tab.masks[frame]
	local n = select("#", frame:GetRegions())
	if not masks or tab.counts[frame] ~= n then
		masks = masks or {}
		tab.masks[frame], tab.counts[frame] = masks, n
		for i = 1, n do
			local region = select(i, frame:GetRegions())
			-- GetRegions returns the masks too, and IsObjectType("Texture") is true for them. They have no GetNumMaskTextures.
			if region.GetNumMaskTextures and not tab.masked[region] and not UI.LookBacks(first.shyLook, region)
				and (region:GetNumMaskTextures() or 0) < UI.Meet.CUT.MOST then
				local cut = UI.LookBehind(first.shyLook, region) and "behind" or "edge"
				local mask = masks[cut]
				if not mask then
					mask = frame:CreateMaskTexture()
					mask:SetTexture(Shy.MEDIA .. "JoinOpen", UI.Meet.CUT.WRAP, UI.Meet.CUT.WRAP)
					masks[cut] = mask
				end
				tab.masked[region] = true
				region:AddMaskTexture(mask)
			end
		end
	end
	for _, cut in ipairs(G.CUTS) do
		local mask, at = masks[cut], tab[cut]
		if mask then
			mask:ClearAllPoints()
			mask:SetPoint("BOTTOMLEFT", first, "BOTTOMLEFT", at[1], at[2])
			mask:SetPoint("TOPRIGHT", first, "BOTTOMLEFT", at[3], at[4])
		end
	end
	for i = 1, select("#", frame:GetChildren()) do G.MaskAll(select(i, frame:GetChildren()), tab, first) end
end
function G.Open(h)
	local tab = h.opening
	if not tab then return end
	local main = h.tabOf
	-- Fade can call this before the main housing has a rect: a tab may be placed first. The layout pass calls it again for
	-- every housing once all of them are placed.
	local on = main ~= nil and main.rect ~= nil and h.rect ~= nil and h.frame:IsShown()
		and (h.alpha or 0) > (UI.Meet and UI.Meet.SEEN or 0)
	local edge, behind = tab.edge, tab.behind
	if on then
		-- The border: from the inside of the tab's left border to the inside of its right one, so the main one's border runs
		-- on under them and closes the corner, and through all of the main one's border. The shadow: as wide as the tab, up to
		-- the main one's edge.
		local r, m, look = h.rect, main.rect, main.frame.shyLook
		local bl, br = G.Solid(h.frame.shyLook)
		local _, bt, _, bb = UI.LookReach(look)
		bt, bb = max(bt, G.DEEP), max(bb, G.DEEP)
		edge[1], edge[3] = r[1] + bl - m[1], r[3] - br - m[1]
		behind[1], behind[3] = r[1] - m[1], r[3] - m[1]
		if h.tabOn == "BOTTOM" then
			edge[2], edge[4], behind[2], behind[4] = -G.PAST, bb, -G.PAST, 0
		else
			local tall = m[4] - m[2]
			edge[2], edge[4], behind[2], behind[4] = tall - bt, tall + G.PAST, tall, tall + G.PAST
		end
	else
		for _, cut in ipairs(G.CUTS) do
			local at = tab[cut]
			at[1], at[2], at[3], at[4] = G.FAR, G.FAR, G.FAR + 1, G.FAR + 1
		end
	end
	G.MaskAll(tab.frame, tab, tab.frame)
end

-- Sets `seam` on the housing of each section docked beside another: the housing it's docked to, whose border runs between
-- them (UI.Meet).
function G.Seams(measured, holds)
	for _, h in ipairs(measured) do
		local root, look = h.root, h.frame.shyLook
		local host = HostOf(root)
		local main = host and not host.edge and holds[host]
		local seam = main and main ~= h and Separated(root) and Meets(root, host) and main.frame.shyLook or nil
		if look.seam ~= seam then
			look.seam = seam
			if UI.Meet then UI.Meet.Again() end
		end
	end
end

-- The thin lines in a joined group, one between each piece that's apart and its host. Lines fills G.join and its two
-- helpers read it, so no closures are made.
--   per, h, f        pixels per unit, the housing, its frame
--   n                lines used so far
--   ol, ob           the housing's left and bottom
--   il, ib, ir, it   the bounds inside its border
--   thick, alpha     the line's width and strength
--   border           draw it in the border's color, not the accent
G.join = { n = 0 }
function G.JoinLine(x1, y1, x2, y2)
	local J = G.join
	local per, h, f = J.per, J.h, J.f
	x1, y1, x2, y2 = Px(x1, per), Px(y1, per), Px(x2, per), Px(y2, per)
	if x2 - x1 <= 0 or y2 - y1 <= 0 then return end
	local n = J.n + 1
	J.n = n
	local lines = h.lines or {}
	h.lines = lines
	local line = lines[n]
	if not line then
		line = f:CreateTexture(nil, "ARTWORK", nil, 7)
		line:SetTexture("Interface\\Buttons\\WHITE8x8")
		lines[n] = line
	end
	-- As offsets from the housing's corner, so the lines move with it.
	x1, y1, x2, y2 = x1 - J.ol, y1 - J.ob, x2 - J.ol, y2 - J.ob
	local alpha, border = J.alpha, J.border
	local at = line.shyAt or {}
	line.shyAt = at
	if at[1] ~= x1 or at[2] ~= y1 or at[3] ~= x2 or at[4] ~= y2 or at[5] ~= alpha or at[6] ~= border then
		at[1], at[2], at[3], at[4], at[5], at[6] = x1, y1, x2, y2, alpha, border
		line:ClearAllPoints()
		line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x1, y1)
		line:SetPoint("TOPRIGHT", f, "BOTTOMLEFT", x2, y2)
		if border then UI.Paint(line, UI.colors.border) else Shy.Theme.Paint(line, Shy.Theme.Accent, alpha) end
	end
	if UI.ScaleChrome then UI.ScaleChrome(line, UI.ChromeScale(f, "bodyBorder")) end
	if not line:IsShown() then line:Show() end
end
-- Draws the line for a docked piece. `a` is its left or bottom edge. It runs from `lo` to `hi`, inside the border.
function G.JoinAcross(box, a, lo, hi)
	local J = G.join
	local side = box.dockedOn
	if side == "LEFT" or side == "RIGHT" then
		G.JoinLine(a, max(J.ib, lo), a + J.thick, min(J.it, hi))
	else
		G.JoinLine(max(J.il, lo), a, min(J.ir, hi), a + J.thick)
	end
end

-- A tab or a section beside this one gets no line, since a border already separates them.
local function Lines(h, members, per, ol, ob, or_, ot)
	local f = h.frame
	local bl, bt, br, bb = UI.LookReach(f.shyLook)
	local thick = G.LINE.pixels / (per or 1)
	local meta = UI.LookMeta(f.shyLook)
	local alpha = meta and tonumber(meta.separator) or G.LINE.alpha
	local border = UI.LookDocks(f.shyLook).seam == "border"
	if border then alpha = 1 end
	local J = G.join
	J.h, J.f, J.per, J.n, J.ol, J.ob, J.thick, J.alpha, J.border = h, f, per, 0, ol, ob, thick, alpha, border
	J.il, J.ib, J.ir, J.it = ol + Px(bl, per), ob + Px(bb, per), or_ - Px(br, per), ot - Px(bt, per)
	local Across = G.JoinAcross
	local half = Px(thick / 2, per)
	-- separator = false: a look with no panels behind its bars.
	for _, box in ipairs(meta and meta.separator == false and G.none or members) do
		local host = box ~= h.root and (G.next[box] or Housings.Apart(box) and HostOf(box))
		if host then
			local mid = Middle(box, host, per)
			if mid then Across(box, mid - half, -math.huge, math.huge) end
		end
	end
	local lines = h.lines or G.none
	for i = J.n + 1, #lines do
		if lines[i]:IsShown() then lines[i]:Hide() end
	end
	J.h, J.f = nil, nil
end

-- Works out a group housing's bounds, for Stand to apply once every group is measured. h.want gets the housing's bounds
-- (1 to 4), its content's (5 to 8), the anchor, the anchor's left and bottom (rl, rb) and `per`. Returns false if
-- something can't be measured. `flyouts`: piece -> the pieces docked to it that have separate housings.
local function Measure(h, root, members, def, flyouts)
	local HUD = Shy.HUD
	local Rect, Face = HUD.Act.Rect, HUD.Face
	local l, b, r, t
	for _, box in ipairs(members) do
		local ml, mb, mw, mh = FaceRect(box)
		if not ml then return false end
		if mw > G.EMPTY and mh > G.EMPTY then
			if l then
				l, b, r, t = min(l, ml), min(b, mb), max(r, ml + mw), max(t, mb + mh)
			else
				l, b, r, t = ml, mb, ml + mw, mb + mh
			end
		end
	end
	local anchor = Anchor(root)
	local rl, rb = Rect(anchor)
	if not (l and rl) then return false end
	if def.more then
		local ml, mb, mr, mt = def.more(root)
		if ml then l, b, r, t = min(l, ml), min(b, mb), max(r, mr), max(t, mt) end
	end
	Dress(h)
	local per = Shy.Per(UIParent)
	local pl, pt, pr, pb = Housings.Pads(h.frame.shyLook)
	-- Left and right rounded as in Facing, so a bar docked at the side has the same free space on both sides.
	pl, pr = Px(pl, per), Px(pr, per)
	local ol, ob = Px(l - pl, per), Px(b - pb, per)
	local or_, ot = Px(r + pr, per), Px(t + pt, per)
	if def.shape then ol, ob, or_, ot = def.shape(root, ol, ob, or_, ot) end
	local host = HostOf(root)
	local look = h.frame.shyLook
	-- look.alone: UI.Meet never joins its outline with another.
	local alone = Housings.Style(root) == "separate" or nil
	if look.alone ~= alone then
		look.alone = alone
		G.changed = true
		if UI.Meet then UI.Meet.Again() end
	end
	-- The edge toward its host, then the edges toward its flyouts. A piece being dragged keeps its whole housing.
	if host and not host.edge and not HUD.IsDragging(root) then
		if Housings.ArtPads(root) then
			ol, ob, or_, ot = Join(root, host, true, per, ol, ob, or_, ot)
		elseif Separated(root) or not IsBar(host) then
			ol, ob, or_, ot = Cut(root, host, true, per, ol, ob, or_, ot)
		end
	end
	for _, box in ipairs(members) do
		for _, fly in ipairs(flyouts[box] or G.none) do
			if Housings.ArtPads(fly) then
				ol, ob, or_, ot = Join(fly, box, false, per, ol, ob, or_, ot)
			else
				ol, ob, or_, ot = Cut(fly, box, false, per, ol, ob, or_, ot)
			end
		end
	end
	-- Docked to the top or bottom of the screen: reach that edge, and stay on the screen.
	if host and host.edge and not HUD.IsDragging(root) then
		ol, or_ = max(ol, 0), min(or_, UIParent:GetWidth())
		if host.edge == "BOTTOM" then ot = UIParent:GetHeight() else ob = 0 end
	end
	local want = h.want or {}
	h.want = want
	want[1], want[2], want[3], want[4], want[5], want[6], want[7], want[8] = ol, ob, or_, ot, l, b, r, t
	want.anchor, want.rl, want.rb, want.per = anchor, rl, rb, per
	return true
end

-- Applies what Measure worked out.
local function Stand(h, members, def, flyouts)
	local want = h.want
	local per, anchor, rl, rb = want.per, want.anchor, want.rl, want.rb
	local l, b, r, t = want[5], want[6], want[7], want[8]
	-- def.shape may have left whole pixels.
	local ol, ob, or_, ot = Px(want[1], per), Px(want[2], per), Px(want[3], per), Px(want[4], per)
	-- During a drag, keep the old offsets if the size is the same. Rounding again each frame would make it jitter.
	local at = h.at
	if at and at.to == anchor and Shy.HUD.IsDragging(h.root) and abs((at[3] - at[1]) - (or_ - ol)) < 0.01
		and abs((at[4] - at[2]) - (ot - ob)) < 0.01 then
		ol, ob, or_, ot = rl + at[1], rb + at[2], rl + at[3], rb + at[4]
	end
	if #members > 1 or (h.lines and #h.lines > 0) then
		Lines(h, members, per, ol, ob, or_, ot)
	end
	-- The content's insets: left, top, right, bottom. Some looks draw a sunken area around the content.
	local keep = h.keep or {}
	h.keep = keep
	local k1, k2, k3, k4 = max(0, l - ol), max(0, ot - t), max(0, or_ - r), max(0, b - ob)
	if h.tabOf then
		-- The frame continues behind the main housing (Hang), and a sunken area with it: its rim would cross the opening.
		if h.tabOn == "BOTTOM" then k2 = 0 else k4 = 0 end
	end
	if keep[1] ~= k1 or keep[2] ~= k2 or keep[3] ~= k3 or keep[4] ~= k4 or h.keptOn ~= h.frame.shyLook then
		keep[1], keep[2], keep[3], keep[4], h.keptOn = k1, k2, k3, k4, h.frame.shyLook
		UI.LookContent(h.frame.shyLook, keep)
		G.changed = true
	end
	if h.fill ~= def.fill then
		h.fill = def.fill
		if def.fill then UI.SetFill(h.frame, def.fill) end
		G.changed = true
	end
	at = at or {}
	h.at = at
	if at.to ~= anchor then G.changed = true end
	at.to, at[1], at[2], at[3], at[4] = anchor, ol - rl, ob - rb, or_ - rl, ot - rb
	local rect = h.rect
	if not rect then
		rect = {}
		h.rect = rect
		G.changed = true
	elseif rect[1] ~= ol or rect[2] ~= ob or rect[3] ~= or_ or rect[4] ~= ot then
		G.changed = true
	end
	rect[1], rect[2], rect[3], rect[4] = ol, ob, or_, ot
	if h.tabOf or h.clip then G.Clip(h) end
	Hang(h)
	-- h.art covers the frame and the art the look draws past it.
	local out = UI.LookOut(h.frame.shyLook)
	if not h.art then
		h.art = CreateFrame("Frame", nil, UIParent)
		h.art:EnableMouse(false)
	end
	local on = h.tabOf and h.tabOn or false
	if h.artOut ~= out or h.artOn ~= on then
		h.artOut, h.artOn = out, on
		G.changed = true
		h.art:ClearAllPoints()
		h.art:SetPoint("BOTTOMLEFT", h.frame, "BOTTOMLEFT", -out, on == "TOP" and G.TUCK or -out)
		h.art:SetPoint("TOPRIGHT", h.frame, "TOPRIGHT", out, on == "BOTTOM" and -G.TUCK or out)
	end
	return true
end

-- Whether a piece moves with the one being dragged.
function G.Carried(box)
	local up, n = box, 0
	while up and n < G.DEPTH do
		if Shy.HUD.IsDragging(up) then return true end
		up, n = HostOf(up), n + 1
	end
	return false
end

-- Fills G.next, G.nextOn and G.tab: for each protected game bar that isn't docked, the nearest of our bars right above or
-- below it. "Right" means no further than the padding of two housings that touch, which is where the layouts put the pet
-- bar (ShyDock/Console.lua, petRow). The bar has to be within the other one's width. A hidden one counts if it gets a tab, which can then show in combat (Waits).
G.near = { bars = {}, hosts = {} }
function G.near.Each(box)
	local N = G.near
	if not IsBar(box) then return end
	if not box.foreign then
		if Up(box) then N.hosts[#N.hosts + 1] = box end
	elseif (Up(box) or Resting(box)) and box.foreign:IsProtected() and not HostOf(box) and not Shy.HUD.IsDragging(box) then
		N.bars[#N.bars + 1] = box
	end
end
-- Whether a bar's ends are both far enough inside a piece's for a tab.
function G.Narrower(box, host)
	local l, _, w = FaceRect(box)
	local hl, _, hw = FaceRect(host)
	return l ~= nil and hl ~= nil and l - hl >= G.INSET and hl + hw - (l + w) >= G.INSET
end
function G.Near()
	local N = G.near
	wipe(N.bars)
	wipe(N.hosts)
	wipe(G.next)
	wipe(G.nextOn)
	wipe(G.tab)
	Shy.HUD.Each(N.Each)
	for _, box in ipairs(N.bars) do
		local l, b, w, h = FaceRect(box)
		local best, near, on
		for _, host in ipairs(l and N.hosts or G.none) do
			local hl, hb, hw, hh = FaceRect(host)
			if hl and l >= hl - G.EMPTY and l + w <= hl + hw + G.EMPTY then
				local under, over = hb - (b + h), b - (hb + hh)
				local gap, side = max(under, over), under >= over and "BOTTOM" or "TOP"
				if gap >= -G.EMPTY and (not near or gap < near) then best, near, on = host, gap, side end
			end
		end
		if best and Housings.Housed(best) and not G.Carried(best) then
			local _, pt, _, pb = Housings.Pads(Housings.Worn(best))
			local apart = Housings.Style(best) == "separate"
			-- With separate backgrounds a bar gets a tab only where two whole housings would overlap.
			if near < pt + pb - G.LEAST or not apart and near <= 2 * max(pt, pb) + 1 / Shy.Per(UIParent) then
				local tab = G.Narrower(box, best)
				if tab or Up(box) and not apart then G.next[box], G.nextOn[box], G.tab[box] = best, on, tab or nil end
			end
		end
	end
end

-- Joins each tab to its main housing. Between Measure and Stand, since it changes the bounds in h.want: a tab begins at
-- the main one's edge. Sets on a tab: tabOf (the main housing), tabOn (the side of it), lap (G.Clip) and opening (the masks
-- in the main one's frame, see G.Open).
--   measured   the housings to place. holds: piece -> its housing
function G.Tabs(measured, holds)
	for _, h in ipairs(measured) do
		local root = h.root
		local main = G.tab[root] and holds[G.next[root]] or nil
		if main == h then main = nil end
		h.tabOf, h.tabOn = main, main and G.nextOn[root]
		if main then
			local a, b = h.want, main.want
			local _, bt, _, bb = G.Rim(main.frame.shyLook)
			if h.tabOn == "BOTTOM" then
				a[4], h.lap = b[2], Px(bb, a.per)
			else
				a[2], h.lap = b[4], Px(bt, a.per)
			end
			if not h.opening or h.opening.frame ~= main.frame then
				h.openings = h.openings or {}
				h.opening = h.openings[main.frame] or { frame = main.frame, masks = {}, masked = {}, counts = {}, edge = {}, behind = {} }
				h.openings[main.frame] = h.opening
			end
		end
	end
end

-- Hides a group housing that isn't needed now.
local function Gone(h)
	if h.rect then G.changed = true end
	if h.at then h.at.to = nil end
	h.rect, h.hung, h.tabOf = nil, nil, nil
	G.Open(h)
	if h.frame:IsShown() then
		h.frame:Hide()
		if UI.Meet then UI.Meet.Soon() end
	end
	local was, S = h.members, G.scratch
	if was and was ~= G.none and #S.spare < S.SPARE then S.spare[#S.spare + 1] = wipe(was) end
	h.members = G.none
end

-- Returns what Want's function gives for a group, or nil. Cached during Lay.
function G.Def(root, members)
	local cache = G.cache
	if not cache then return G.want(root, members or G.none) end
	local def = cache[root]
	if def == nil then
		def = G.want(root, members or G.none) or false
		cache[root] = def
	end
	return def or nil
end

-- Places a docked piece again if its distance to its host changed. HUD.Apply reads ArtPads. Returns whether it did.
function G.Reseat(box)
	local al, ab, ar, at = Housings.ArtPads(box, box.dockedOn)
	local seat = box.shyArtSeat
	if seat and seat[1] == al and seat[2] == ab and seat[3] == ar and seat[4] == at then return false end
	seat = seat or {}
	box.shyArtSeat = seat
	seat[1], seat[2], seat[3], seat[4] = al, ab, ar, at
	Shy.HUD.Apply(box)
	G.changed = true
	return true
end

-- Whether any housing is placed.
function G.Placed()
	for _, h in pairs(G.byRoot) do
		if h.at and h.at.to then return true end
	end
	return false
end

-- Finds the groups and lays out every housing. In combat nothing that is placed can be moved, so the pass waits. If no
-- housing is placed (a login in combat), it runs anyway and places them, but moves no piece and fires no event. The full
-- pass still follows after combat.
local function Lay()
	G.due = false
	if not G.want then return end
	local fight = InCombatLockdown()
	G.late = fight
	-- Only `loud` requests, so a screen without housings isn't searched on every move of a piece.
	if fight and (not G.loud or G.Placed()) then return end
	G.lays = (G.lays or 0) + 1
	-- loud: fire the event even if nothing changed (see Soon). G.said is nil before the first time.
	local loud = G.loud
	G.loud = false
	G.changed = G.said == nil
	local HUD = Shy.HUD
	-- This runs on every move, so its tables are reused. A group's member list becomes h.members, and the housing's old
	-- list goes into S.spare.
	local S = G.scratch
	local groups, order, docked = wipe(S.groups), wipe(S.order), wipe(S.docked)
	S.Each = S.Each or function(box)
		local up = Up(box)
		-- Hidden windows count too, so they're in the right place when they show.
		if not up and box.dockedBy and Housings.Windowed(box) and not HUD.IsDragging(box) then
			S.docked[#S.docked + 1] = box
		end
		if up or Waits(box) then
			if HostOf(box) and not HUD.IsDragging(box) then S.docked[#S.docked + 1] = box end
			local root = up and Root(box) or box
			local list = S.groups[root]
			if not list then
				local spare = S.spare
				list = spare[#spare]
				if list then spare[#spare] = nil else list = {} end
				S.groups[root] = list
				S.order[#S.order + 1] = root
			end
			list[#list + 1] = box
		end
	end
	G.Near()
	HUD.Each(S.Each)
	-- Before the housings are measured, so that a new look's distances and housings show in the same frame.
	if not fight then
		local moved = false
		for _, box in ipairs(docked) do
			if G.Reseat(box) then moved = true end
		end
		-- G.Near has cached rects from before the move (FaceRect). A new count makes them invalid.
		if moved then G.lays = G.lays + 1 end
	end
	local flyouts = wipe(S.flyouts)
	for _, root in ipairs(order) do
		local host = HostOf(root)
		if host and not HUD.IsDragging(root) and Separated(root) and Housings.Housed(root) then
			local list = S.flies[host]
			if not list then
				list = {}
				S.flies[host] = list
			end
			if flyouts[host] ~= list then
				wipe(list)
				flyouts[host] = list
			end
			list[#list + 1] = root
		end
	end
	local stood, measured, holds = wipe(S.stood), wipe(S.measured), wipe(S.holds)
	for _, root in ipairs(order) do
		local members = groups[root]
		G.lone[root] = root.housed == true and #members == 1 or nil
		local def = Housings.Housed(root) and G.Def(root, members)
		if def then
			if def.skip then
				for i = #members, 1, -1 do
					if members[i] ~= root and def.skip(members[i]) then table.remove(members, i) end
				end
			end
			local h = G.byRoot[root.id]
			if not h then
				h = Make(root, def)
				G.byRoot[root.id] = h
			end
			h.root = root
			-- A frame is protected while a protected one is anchored to it.
			local fixed = fight and h.frame:IsProtected()
			if not fixed and Measure(h, root, members, def, flyouts) then
				measured[#measured + 1] = h
				h.def, h.laid = def, members
				for _, box in ipairs(members) do holds[box] = h end
			end
		end
	end
	G.Tabs(measured, holds)
	G.Seams(measured, holds)
	local spare = S.spare
	for _, h in ipairs(measured) do
		local members, root = h.laid, h.root
		Stand(h, members, h.def, flyouts)
		local was = h.members
		if not G.changed and not G.Same(was, members) then G.changed = true end
		-- Forget the pieces that left the group.
		if was and was ~= members then
			for _, box in ipairs(was) do
				if G.of[box] == h then G.of[box] = nil end
			end
		end
		if was and was ~= members and was ~= G.none and #spare < S.SPARE then spare[#spare + 1] = wipe(was) end
		h.members = members
		if h.key ~= root.id then G.changed = true end
		h:Key(root.id)
		stood[h] = true
		for _, box in ipairs(members) do
			G.of[box] = h
			Hook(box)
		end
		Fade(h)
	end
	-- After every housing has its place and alpha.
	for _, h in ipairs(measured) do G.Open(h) end
	for _, root in ipairs(order) do
		local list = groups[root]
		if not holds[root] and #spare < S.SPARE then spare[#spare + 1] = wipe(list) end
	end
	for id, h in pairs(G.byRoot) do
		if not stood[h] then
			for _, box in ipairs(h.members) do
				if G.of[box] == h then G.of[box] = nil end
			end
			Gone(h)
			if h.key == id then h:Key(nil) end
		end
	end
	if fight then return end
	for _, box in ipairs(docked) do
		-- A housing made just now can have changed the distance. The piece moved, so the housings have to follow.
		if G.Reseat(box) then G.Soon(true) end
		-- A window docked to bars is anchored to their housing, which may have come or gone.
		if Housings.Windowed(box) and not HUD.HungRight(box) then
			HUD.Apply(box)
			G.changed = true
		end
	end
	G.said = true
	if loud or G.changed then
		G.changed = false
		Shy:Fire("SHY_HOUSINGS")
	end
end
function G.Same(a, b)
	if a == b then return true end
	if not (a and b) or #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end
G.scratch = { groups = {}, order = {}, docked = {}, flyouts = {}, stood = {}, measured = {}, holds = {},
	flies = setmetatable({}, { __mode = "k" }), cache = {}, hosts = {}, spare = {}, SPARE = 128 }
G.loud = false
G.changed = false
function G.Run()
	local S = G.scratch
	local cache = wipe(S.cache)
	cache.hosts = wipe(S.hosts)
	G.cache = cache
	local ok, err = pcall(Lay)
	G.cache = false
	if not ok then geterrorhandler()(err) end
end
G.Run = Shy.Clocked and Shy.Clocked("housings: groups laid", G.Run) or G.Run

function G.Lay()
	G.loud = true
	G.Run()
end

-- G.due: a pass is needed. Lay clears it, so the timer does nothing if G.Lay ran in the meantime.
-- G.timed: the timer is running.
local function Due()
	G.timed = false
	if G.due then G.Run() end
end
function G.Soon(quiet)
	if not G.want then return end
	if not quiet then G.loud = true end
	G.due = true
	if G.timed then return end
	G.timed = true
	C_Timer.After(0, Due)
end

function G.Want(fn)
	G.want = fn
	G.Soon()
end

function G.Of(box)
	return box and G.of[box] or nil
end

-- When to lay the groups out again
do
	-- Whether a change to `box` can change a housing.
	local function AffectsGroups(box)
		if not G.said or type(box) ~= "table" then return true end
		if G.of[box] ~= nil or G.byRoot[rawget(box, "id")] ~= nil or HostOf(box) ~= nil then return true end
		if rawget(box, "housed") or IsBar(box) then return true end
		for _, h in pairs(G.byRoot) do
			if h.root == box or (h.root and HostOf(h.root) == box) then return true end
		end
		return false
	end
	local function Soon() G.Soon() end
	local function Moved(box)
		if AffectsGroups(box) then G.Soon() end
	end
	-- For a drag, which comes many times a second.
	local function Quiet(box)
		if AffectsGroups(box) then G.Soon(true) end
	end
	-- The gaps between the buttons may have changed.
	local function Fresh()
		wipe(G.gaps)
		G.Soon()
	end
	local function Resized(box)
		if not AffectsGroups(box) then return end
		wipe(G.gaps)
		G.Soon(true)
	end
	-- A turned page (`slots`) doesn't change any bar's shape.
	local function Bars(what)
		if type(what) == "table" and what.slots and not (what.list or what.shown or what.grid or what.switched) then return end
		wipe(G.bars)
		Fresh()
	end
	Shy:On("SHY_BARS", Bars)
	Shy:On("SHY_SWITCH", Bars)
	Shy:On("SHY_HUD_MOVING", Quiet)
	Shy:On("SHY_HUD_RESIZED", Resized)
	Shy:On("SHY_HUD_MOVED", Moved)
	for _, event in ipairs({ "SHY_HUD_PLACES", "SHY_HUD_FOLDED", "SHY_THEME" }) do
		Shy:On(event, Soon)
	end
	for _, event in ipairs({ "SHY_HUD_LAYOUT", "SHY_HUD_SCALED" }) do
		Shy:On(event, Fresh)
	end
	-- Edit Mode's Revert, or another layout.
	hooksecurefunc(Shy.HUD.Act, "ApplyAll", Soon)
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:SetScript("OnEvent", function(_, event)
		if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then wipe(G.gaps) end
		if event ~= "PLAYER_REGEN_ENABLED" or G.late then Soon() end
	end)
end
