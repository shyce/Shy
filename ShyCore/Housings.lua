-- Housings: a frame of the console's make behind a piece of the screen, that goes wherever the piece goes.
--
-- A group's housing (Groups, below) hangs from its host; where that host is protected it is placed, shown and hidden
-- only out of a fight, and only its alpha follows in one. Any other housing reads the rectangles of what it holds and
-- is placed by coordinates. It is either
-- placed by its owner (h:Place) or follows its frames by itself (Shy.Housings.New with `frames`): then it is looked at
-- again on every frame while Edit Mode is open or a piece of Shy.HUD's is in hand, and once things settle otherwise.
--
-- Docking. Followed housings whose frames stand side by side closer than their two pads (edge on edge in Edit Mode, or
-- docked in Shy.HUD) reach halfway across the gap between them and no further, so the two meet edge on edge and
-- UI.Meet draws them as one outline. Pulled apart, each wears its full pad again: their art splits as the pieces do.
-- A frame of another's that stands still (a housing round a block of frames) is told with Shy.Housings.Stand, and a
-- followed housing beside it stops at its edge.
--
-- Folding. h:Out(side, k) tucks the housing toward its `side` ("left", "right", "top" or "bottom", the edge it tucks
-- toward): k = 1 is all of it, 0 none, and then it is hidden, never left at alpha 0. A drawer (Shy.Drawer's `wrap`)
-- slides the housing itself this way, so there is one frame behind the bars and never a second one to go stale.
--
-- Keys. A housing stands behind one dock group: the pieces docked on one host (Shy.HUD.DockTo). Its key is the host
-- piece's id (a bar's: its Shy.Bars rule, "shybars.bar1" or "game.MainActionBar"), so whoever draws behind that group
-- finds the one housing there (Shy.Housings.Of) and never makes a second.
--
--   Shy.Housings.New{ name = "Global" | nil, strata = "LOW", level = 30,
--                     key = "shybars.bar1" | nil,     -- the dock group's host piece it stands behind
--                     frame = frame | nil,            -- a frame of the owner's to draw on (else one is made); its
--                                                     -- make is laid the first time it stands somewhere
--                     make = { ... },                 -- UI.Panel's make (default: the console's, with the bars' frame)
--                     fill = color | nil,             -- UI.SetFill's
--                     frames = { frame, ... } | function() return { ... } end,   -- followed: what it goes round
--                     shape = function(l, b, r, t) return l, b, r, t end,          -- followed: the frame round them
--                     pad = 8,                        -- ... without a shape: this far past them on every side
--                     stays = function() return on end } -- followed: while its frames are out of sight, whether it
--                                                     -- comes back round them (what is docked to it then stays put)
--     -> h
--   h.frame                     the drawn frame
--   h:Place(l, b, r, t, keep)   stand it there, UIParent units; keep: UI.LookContent's (the content's insets)
--   h:Out(side, k)              tucked toward `side`, k of it out (1: all of it)
--   h:Rect() -> l, b, r, t      where it stands all the way out; nil while away
--   h:Away()                    hide it
--   h:Measure()                 a followed housing: round its frames now (Shy.Housings.Measure does them all)
--   h:Release()                 a followed housing: no longer followed, and away
--   h:Key(key)                  stands behind another group now (nil: none); h.key is the one it has
--   Shy.Housings.Of(key) -> h   the housing behind that dock group's host, nil with none
--   Shy.Housings.Around(box) -> h   the followed housing a piece stands in, nil with none; h.lead: its first piece
--   Shy.Housings.Is(frame) -> on    whether a frame is a housing's, a group's or another
--   Shy.Housings.Stand(key, fn) fn() -> l, b, r, t of another's frame that stands still (nil: none); nil fn: forget it
--   Shy.Housings.Measure()      every followed housing, now
--   Shy.Housings.Touch()        next frame and once settled
--
-- Groups. One housing stands behind each dock group (a piece and every piece attached to it, however deep), round the
-- union of their faces, that far past it on each side as its art reaches in and a margin (Housings.Pads). It hangs from
-- the group's host by two points, so the engine carries it wherever the host goes, a drag too: nothing is measured
-- while anything moves. It is laid once each time a dock, a place, a size, a switch or the look changes. A piece in
-- hand stands for a group of its own with what rides on it, so pulling a piece out splits the housing, and dropping
-- it in a seat joins them again. A piece with nothing drawn adds nothing. A bar docked in a group whose host is no
-- bar (the pet bar under your target) heads a group of its own: it keeps its housing, cut halfway across the seam.
-- A dock is "attached" (over or under its host, in the stack: one housing) or a "flyout" (beside it: a group and a
-- housing of its own, meeting the host's halfway across the seam, which a drawer may tuck: h:Out). The kind is yours
-- where you set it, saved with the layout, else the dock plan's (Shy.HUD.Docks), else by the side.
-- Only housed groups wear one: an action bar's by default (the console's housing is the bars' look); any group as you
-- set it, saved with the layout on its host. Who draws the housings gives their make (Groups.Want).
--   Shy.Housings.Pads(x) -> l, t, r, b        where the look's art ends and the margin past it, each side (x: a look
--                                              or a housing; nil: the look worn)
--   Shy.Housings.Margin(x) -> units           that margin: its border family's, never under UI.LOOK_MARGIN
--   Shy.Housings.BarGap(box) -> units         the gap a bar of ours keeps between its buttons (its rows in a housing
--                                              keep it too); nil for none
--   Shy.Housings.Kind(box) -> "attached" | "flyout"
--   Shy.Housings.Windowed(box) -> on          whether a piece stands on its own (chat, the meter, the quests, any
--                                              piece that is no bar and no stack piece): it never shares a bar's
--                                              housing, and docks to the housing's border
--   Shy.Housings.Housed(box) -> on            whether the group a piece stands in wears a housing
--   Shy.HUD.SetDockKind(box, kind)            a docked piece made a flyout or attached (nil: the plan's), in the layout
--                                              in use; the housings split or join at once
--   Shy.HUD.SetHoused(box, on)                the housing of a piece's group on or off (nil: by its kind), the same way
--   Shy.Housings.Groups.Want(fn)              fn(root, members) -> def or nil, for each housed group: { make, fill,
--                                              level, strata, shape = function(root, l, b, r, t) -> l, b, r, t (UIParent
--                                              units, after the pads), skip = function(box) -> true (left out) }
--   Shy.Housings.Groups.Soon(quiet)           laid again next frame (said by the core's own events too); quiet: a
--                                              piece moved or sized, told only if a housing changed (below)
--   Shy.Housings.Groups.Lay()                 laid now (out of a fight; in one, as it ends)
--   Shy.Housings.Groups.Of(box) -> h          the housing behind the group a piece stands in, nil with none
--   h.root, h.members                         the group's host and its pieces, as last laid
--   Bus "SHY_HOUSINGS" once the groups were laid again. A lay that only quiet asks led to is told only when a
--                                              housing came, went, moved, took other pieces, wore another look or
--                                              hung a docked piece again.

local Shy = Shy
local UI = Shy.UI
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- `v` UIParent units on a whole screen pixel, at `per` pixels a unit (Shy.Per; nil: as it is).
local function Px(v, per) return per and floor(v * per + 0.5) / per or v end

local Housings = {}
Shy.Housings = Housings

Housings.PAD = 8
Housings.SETTLE = 0.3
Housings.TOL = 1   -- frames overlapping this much still stand side by side

local followed = {}   -- the followed housings, in the order made
local stands = {}     -- key -> fn: another's frames that stand still
local keyed = {}      -- host piece id -> the housing behind its dock group
local drawnOn = setmetatable({}, { __mode = "k" })   -- every housing's frame
local around, was = {}, {}   -- piece -> the followed housing round it: now, and at the measure before
local pieces = setmetatable({}, { __mode = "k" })    -- frame -> the piece it belongs to
local Housing = {}
Housing.__index = Housing

local MAKE = { cap = true, bars = true, facets = false, line = false, brackets = 10 }

local function Put(h, l, b, r, t)
	local f = h.frame
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
	f:SetSize(max(1, r - l), max(1, t - b))
end

-- Stand it at its rect, `k` of the way out from `side`.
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

-- Its make, laid the first time it stands somewhere: a screen that never shows it never builds it.
local function Dress(h)
	local frame = h.frame
	if frame.shyLook then return end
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
	-- (A group's hangs from its host: only its points change.)
	if self.root then Housings.Groups.Hang(self) else Show(self) end
end

function Housing:Rect()
	if self.root then
		-- (A group's hangs from its host: where it stands all the way out, off the host where it is now.)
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

-- What it holds as it is now: their own alpha, the most of them (a bar that fades takes its housing with it).
local EMPTY_LIST = {}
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

-- The union of a followed housing's frames: nil with none on the screen, false while one is secret.
-- (Both fill lists the housing keeps, h.unionKept and h.outKept: Edit Mode measures every frame, and makes nothing.)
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

-- How far two spans overlap (negative: apart).
local function Across(a1, a2, b1, b2) return min(a2, b2) - max(a1, b1) end

-- Two followed housings side by side: where their frames are closer than their pads reach, both stop halfway.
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

-- A followed housing beside another's frame that stands still: it stops at that frame's edge, the side facing it.
-- (Which side faces it is told by their middles: a bar laid a little into the other's lip still stands over it.)
local function Against(h, s)
	local f, o = h.union, h.out
	if (f[1] + f[3]) / 2 >= s[1] and (f[1] + f[3]) / 2 <= s[3] and (f[2] + f[4]) / 2 >= s[2] and (f[2] + f[4]) / 2 <= s[4] then
		return   -- inside it: not beside it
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

-- The piece a housed frame belongs to: the one that adopted it, the frame itself, or the one it fills (a bar's).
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

-- Notes which pieces each followed housing stands round. True where that changed since the last measure.
local function Note()
	around, was = wipe(was), around
	for _, h in ipairs(followed) do
		if h.rect then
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
	-- (Out of sight for now, its frame still stands where it was: what is docked to it keeps its place.)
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

-- (Its working lists kept: in Edit Mode it measures every frame.)
local live, standing = {}, {}
function Housings.Measure()
	for i = #live, 1, -1 do live[i] = nil end
	for _, h in ipairs(followed) do
		local u = Union(h)
		if u == false then
			h.union = nil   -- secret: it stands as it was
		elseif not u then
			h.union = nil
			h:Away()
		else
			h.union, h.out = u, Shape(h, u)
			live[#live + 1] = h
		end
	end
	for i = 1, #live do
		for j = i + 1, #live do Meet(live[i], live[j]) end
	end
	for _, fn in pairs(stands) do
		local l, b, r, t = fn()
		if l then
			local s = standing
			s[1], s[2], s[3], s[4] = l, b, r, t
			for _, h in ipairs(live) do Against(h, s) end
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
	-- (A window docked to a piece hangs from its housing: hung again as that comes or goes, at the end of a lay.)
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

-- Edit Mode open or a followed piece in hand: follows while active, skipping Measure when the
-- cursor stands still during a drag and resting automatically otherwise.
local driver, follow, pending, watching
local followX, followY, followDirty = nil, nil, true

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
		make = def.make or MAKE, fill = def.fill, pad = def.pad or Housings.PAD, stays = def.stays, hooked = {} }, Housing)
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

-- The room a housing keeps round what it holds, each side, units: where its frame's art ends (UI.LookReach, measured
-- off the art) and the margin past that, the same on all four sides and in every housing of a look: its border
-- family's (UI.LookDocks), never under UI.LOOK_MARGIN, the bars' least gap between buttons. A look's border keeps
-- words clear of its art; this keeps buttons.
function Housings.Margin(x)
	return max(UI.LOOK_MARGIN, tonumber(UI.LookDocks(x).margin) or UI.LOOK_MARGIN)
end
function Housings.Pads(x)
	x = x or Shy.Theme.Look()
	local l, t, r, b = UI.LookReach(x)
	local m = Housings.Margin(x)
	return l + m, t + m, r + m, b + m
end

-- The most room any look keeps round a housed group's content on each side (Pads). Read from the looks' metadata
-- once, and again when a look is added.
local reach = { n = -1 }
function Housings.Reach()
	local names, n = UI.LOOK_NAMES or Housings.Groups.none, 0
	for _ in pairs(names) do n = n + 1 end
	if reach.n ~= n then
		-- (Each look's pads, and its gap between separate housings with the art it draws past their frames.)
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

-- byRoot: the housing kept for a host, by its id. of: a piece -> the housing behind its group, as last laid.
-- DEPTH: a chain of docks no longer than this. LEAST: offsets nearer than this are the same. EMPTY: a piece this
-- small or smaller has nothing drawn, and adds nothing to its group's housing. lone: pieces made to be housed as a bar
-- that stood alone at the last lay (Housings.Housed).
local G = { byRoot = {}, of = setmetatable({}, { __mode = "k" }), due = false, late = false, cache = false, DEPTH = 8, LEAST = 0.01,
	EMPTY = 1, hooked = setmetatable({}, { __mode = "k" }), KINDS = { attached = true, flyout = true }, none = {},
	lone = setmetatable({}, { __mode = "k" }) }
Housings.Groups = G

local function Known(v) return v ~= nil and not issecretvalue(v) end

-- A piece's entry in the layout in use (Edit Mode's Revert puts it back with the rest).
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

-- The piece a piece is docked to (Shy.HUD.HostOf), asked once a piece while the groups are laid: a made dock asks
-- its owner where it goes, and that is not free.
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

-- Whether a piece stands on its own beside the bars, never in their housing: a game window in its panel (chat, the
-- meter, the map), or any piece of ours that is no bar and isn't made to stand in a stack (the experience bar, the
-- info bars). It meets a bar's housing by the housing's border.
function Housings.Windowed(box)
	if not box or box.window or Housings.IsBar(box) then return false end
	if box.foreign then return box.host == true or Shy.HUD.HousingOf(box.foreign) ~= nil end
	local skirts = Shy.HUD.Skirts
	return not (skirts and skirts(box))
end

-- How a docked piece stands with its host: "attached" in its stack, sharing the group's housing, or "flyout", its own.
-- Yours where you set one, else the dock plan's, else by the side: beside its host a flyout, over or under attached.
function Housings.Kind(box)
	local saved = Saved(box)
	if saved and G.KINDS[saved.kind] then return saved.kind end
	local docks = Shy.HUD.Docks
	local planned = docks and docks.Kind and docks.Kind(box)
	if planned then return planned end
	-- (A window never shares a bar's housing: chat, the meter, the quests.)
	if box.foreign then
		if Shy.HUD.HousingOf(box.foreign) then return "flyout" end
	elseif Housings.Windowed(box) then
		local host = HostOf(box)
		if host and host ~= box and Housings.Housed(host) then return "flyout" end
	end
	local side = box.dockedOn
	return (side == "LEFT" or side == "RIGHT") and "flyout" or "attached"
end

-- A piece on the screen now: ours shown, a game frame shown.
local function Up(box)
	if rawget(box, "window") or rawget(box, "retired") or rawget(box, "still") or rawget(box, "carried")
		or rawget(box, "leader") or rawget(box, "over") then return false end
	local foreign = rawget(box, "foreign")
	local shown = (foreign or box):IsShown()
	if not (Known(shown) and shown == true) then return false end
	-- (Up for play with nothing in it: no room is kept for it. It is laid round once it has something.)
	local emptyFn = not foreign and rawget(box, "emptyFn")
	return not (emptyFn and emptyFn() == true)
end

-- A group wears a housing: as you set it for its host, else when its host is an action bar (the console's housing
-- is the bars' look; a window wears its own).
-- (A bar of Shy.Bars is the piece whose id is its rule: "shybars.bar1", "game.PetActionBar". A piece's own `bars`
-- says only that stack pieces dock over and under it: the map, chat and the meter have it too.)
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

-- An action bar: one of ours, or the game's (the pet and stance bars), or a piece made to be housed as one
-- (`housed`, the experience bar). Kept until the bars change (SHY_BARS), so a seat tried in a drag asks nothing of
-- Shy.Bars.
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

-- The gap a bar of ours keeps between its buttons, UIParent units, read off its first two buttons; nil for a bar of
-- one button, a game bar or no bar. Kept until the bars, a size or the scale change (G.Fresh).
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

-- A game bar the game hides and shows by itself, in a fight too (the pet bar), that heads a group of its own: hidden,
-- it keeps its housing hung from it at no alpha, so its art comes up with it in a fight (Fade). One docked in a group
-- waits for the fight's end instead: its own housing would lie over the group's.
local Root
local function Waits(box)
	if not box.foreign or box.window or box.retired or box.still or box.carried or box.leader then return false end
	local shown = box.foreign:IsShown()
	return Known(shown) and shown == false and IsBar(box) and Root(box) == box
end

-- What a piece is docked to, or the piece whose place it takes while that one is away (the experience bar at the
-- level cap): a chain goes on through it.
local function Above(box)
	local HUD = Shy.HUD
	return HostOf(box) or (HUD.Vacated and HUD.Vacated(box)) or nil
end

-- The piece at the very top of a piece's docks, whatever their kinds: the docked group's host, where its style is kept.
local function Top(box)
	local up, n = box, 0
	while n < G.DEPTH do
		local host = Above(up)
		if not host or host == box then break end
		up, n = host, n + 1
	end
	return up
end

-- Docked groups' backgrounds: "joined" (docked panels meet border to border, one outline round the group, a thin
-- line where a piece that stands apart meets its host) or "separate" (a piece that stands apart wears a whole housing
-- of its own, the look's gap off its host's). As the family of the look's border has it (UI.LOOK_DOCKS).
G.STYLES = { joined = true, separate = true }
G.LINE = { alpha = 0.55, pixels = 1 }   -- the line in a joined group: its strength (the look's `separator` else), width
function Housings.LookStyle(look)
	local family = UI.LookDocks(look)
	if G.STYLES[family.groups] then return family.groups end
	return "joined"
end

-- The gap a look keeps between two separate housings, frame to frame: its border family's, else the dock's seam.
function Housings.Gap(look)
	return tonumber(UI.LookDocks(look).gap) or Shy.HUD.SEAM
end

-- The style a piece's docked group wears: yours on the group's host in the layout in use, else the one you set for
-- every group, else the look's.
function Housings.Style(box)
	local saved = box and Saved(Top(box))
	if saved and G.STYLES[saved.groups] then return saved.groups end
	local db = Shy.core and Shy.core.db
	if db and G.STYLES[db.groupStyle] then return db.groupStyle end
	return Housings.LookStyle()
end

-- Whether a docked piece reads as a part of its own beside its host, not as more of the same bar: a flyout, a piece
-- made so (`apart`), or a dock the plan says so of (the pet bar under the experience bar).
function Housings.Apart(box)
	if box.apart or Housings.Kind(box) == "flyout" then return true end
	local docks = Shy.HUD.Docks
	return docks ~= nil and docks.Apart ~= nil and docks.Apart(box) == true
end

-- Whether a docked piece wears a housing of its own off its host's: a flyout, or one apart in a separate group.
-- `host`, `side`: a seat it is tried in while carried (its kind then by the side; nil: the dock it stands in).
local function Separated(box, host, side, as)
	local now = host == nil or host == HostOf(box)
	-- (`as`: the kind it is tried as, at a seat that offers both.)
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
	-- (Docked, a piece's group is its host's: the style is kept on the same piece at the top.)
	return apart and Housings.Style(now and box or host) == "separate"
end

-- The host at the top of a piece's chain of attached docks. A piece in hand, and a separated one, heads a group of its
-- own; so does the highest bar in a chain headed by a piece that is no bar (the pet bar under your target): it keeps a
-- housing of its own. A host that is away (the experience bar at the level cap) is passed through: what hangs under it
-- stays in the group above it, its room kept, so the housing never splits as a piece comes and goes.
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
		if not host or host == box or Separated(up) then break end
		up, n = host, n + 1
	end
	if bar and not IsBar(top) then return bar end
	return top
end
-- A piece made to be housed as a bar (`housed`, the experience bar) heads no housing while nothing is docked to it.
-- It wears its own look then, so it never wears two frames.
function Housings.Housed(box)
	local root = Root(box)
	local saved = Saved(root)
	if saved and saved.housed ~= nil then return saved.housed == true end
	return IsBar(root) and not G.lone[root]
end

-- Turn a docked piece into a flyout or back to attached ("attached" | "flyout"; nil: as the plan has it), in the
-- layout in use. The housings split or join at once.
function Housings.SetDockKind(box, kind)
	if not box or (kind ~= nil and not G.KINDS[kind]) then return false end
	local saved = Saved(box, kind ~= nil)
	if saved then saved.kind = kind end
	if Shy.HUD.Undo then Shy.HUD.Undo.Note(box) end
	G.Soon()
	if Shy.HUD.Panel and Shy.HUD.Panel.Refresh then Shy.HUD.Panel.Refresh() end
	return true
end

-- A group's housing on or off (nil: as the piece's kind has it), kept on the group's host in the layout in use.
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

-- A docked group's backgrounds, "joined" or "separate" (nil: as you set them for every group, else the look's), kept
-- on the group's host in the layout in use. Laid again at once, and a step Edit Mode's Undo takes back.
function Housings.SetStyle(box, style)
	if not box or (style ~= nil and not G.STYLES[style]) then return false end
	local top = Top(box)
	local saved = Saved(top, style ~= nil)
	if saved then saved.groups = style end
	if Shy.HUD.Undo then Shy.HUD.Undo.Note(top) end
	G.Soon()
	return true
end

-- The backgrounds you set for a piece's docked group in the layout in use, nil for none.
function Housings.StyleSet(box)
	local saved = box and Saved(Top(box))
	return saved and G.STYLES[saved.groups] and saved.groups or nil
end

-- Whether a piece stands in a docked group whose backgrounds can be joined or kept apart: one docked apart from its
-- host (a flyout, the pet bar) in a housed group, or the host of one.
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

-- The look a piece's group housing wears, its options counted (a bold frame is wider than the look's own); else the
-- look worn.
function Housings.Worn(box)
	local worn = box and G.of[box]
	return worn and worn.frame.shyLook or Shy.Theme.Look()
end

-- The gap between a host's group housing and one docked beside it in a housing of its own, frame to frame, on a whole
-- pixel: none joined; apart, the gap of its look's border family and the art the look draws past both frames.
function Housings.Spacing(host, per)
	if Housings.Style(host) ~= "separate" then return 0 end
	local look = Housings.Worn(host)
	return Px(Housings.Gap(look) + 2 * UI.LookOut(look), per or Shy.Per(UIParent))
end

-- How far past the seam a piece docked to `host` on `side` keeps off it, UIParent units, when it wears a housing of
-- its own beside the host's (Separated): the host's border on that side, its own border facing it, and the gap
-- between the two frames (Spacing). Every housing keeps its pads on all four sides (Pads: where its art ends, and the
-- margin), so the two contents stand two pads and the gap apart; both housings' edges there come from one coordinate
-- (Join).
-- nil for one docked flush. Asked of seats as a piece is carried too, so cheap: a piece that is no bar is let go.
function Housings.Facing(box, host, side, as)
	if not (G.want and box and host and side) then return nil end
	-- (On the screen's top or foot its housing reaches the edge: it stands its border and the one inner pad in.)
	if host.edge then
		if not (IsBar(box) and Housings.Housed(box)) then return nil end
		local worn = G.of[box]
		local _, pt, _, pb = Housings.Pads(worn and worn.frame.shyLook or Shy.Theme.Look())
		return Px(side == "BOTTOM" and pt or pb, Shy.Per(UIParent)) - Shy.HUD.Seam()
	end
	if not Separated(box, host, side, as) then
		-- (A bar of ours over or under another in one housing: its row stands the bars' own gap off, as their buttons
		-- do in a row. Anything else docks the dock's seam off.)
		local g = Housings.BarGap(host)
		local own = g and Housings.BarGap(box)
		if not (own and Housings.Housed(host)) then return nil end
		return Px(max(g, own), Shy.Per(UIParent)) - Shy.HUD.Seam()
	end
	if host == HostOf(box) then
		if not Housings.Housed(box) then return nil end
	elseif not IsBar(box) then
		return nil
	end
	if not Housings.Housed(host) then return nil end
	local per = Shy.Per(UIParent)
	local look = Housings.Worn(host)
	-- (Each keeps its whole pads: the host's side runs on past a shorter piece as outline, its art there.)
	local pl, pt, pr, pb = Housings.Pads(look)
	local near, far
	if side == "BOTTOM" then near, far = pb, pt
	elseif side == "TOP" then near, far = pt, pb
	elseif side == "LEFT" then near, far = pl, pr
	elseif side == "RIGHT" then near, far = pr, pl
	else return nil end
	-- (The two contents stand two pads and the gap apart. The dock keeps its seam itself, in whole pixels:
	-- Shy.HUD.Seam.)
	return Px(near, per) + Px(far, per) + Housings.Spacing(host, per) - Shy.HUD.Seam()
end

-- The same as a docked piece's pads, on its four sides (the one facing its host), for HUD's ApplyDocked. `side`:
-- the side it docks on, while it is being docked.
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

-- The frame a group's housing hangs from: the host's own (a game frame's, for one of the game's).
local function Anchor(root) return root.foreign or root end

-- Its alpha: the most of its pieces' own. Ours are followed through their SetAlpha; a game frame gets no hook and is
-- read as the group is laid. Called from their SetAlpha, so cheap.
local function Fade(h)
	local a = 0
	for _, box in ipairs(h.members) do
		local frame = box.foreign or box
		local own, shown = frame:GetAlpha(), frame:IsShown()
		if not (Known(own) and Known(shown)) then return end
		if shown and own > a then a = own end
	end
	if h.alpha ~= a then
		-- (Coming into sight or going out of it changes what it joins: the outline is looked at again.)
		local seen = UI.Meet and UI.Meet.SEEN or 0
		if UI.Meet and (a > seen) ~= ((h.alpha or 0) > seen) then UI.Meet.Soon() end
		h.alpha = a
		h.frame:SetAlpha(a)
	end
end

-- Ours through SetAlpha. A game frame (the pet bar) through its OnShow and OnHide, which the game runs in a fight
-- too: the housing's alpha follows it there, and it is laid again once the fight is over.
local function Hook(box)
	if G.hooked[box] then return end
	G.hooked[box] = true
	local function Follow()
		local h = G.of[box]
		if h and h.members then Fade(h) end
	end
	if box.foreign then
		if not (Shy.IsScriptless and Shy.IsScriptless(box.foreign)) then
			box.foreign:HookScript("OnShow", Follow)
			box.foreign:HookScript("OnHide", Follow)
		end
	else
		hooksecurefunc(box, "SetAlpha", Follow)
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

-- Whether a group's housing stands all the way out (HUD's Hand.Housing): a window docked to its bars meets its border
-- then, else the bars' own. Changed outside a lay (a drawer's slide), the groups are laid again, which hangs the
-- windows again.
function G.Ready(h)
	local ready = (h.k or 1) >= 1 and h.frame:IsShown()
	if h.ready == ready then return end
	h.ready = ready
	-- (In a lay, its end hangs the windows again: only a change outside one asks for a lay.)
	if not G.cache then G.Soon() end
end

-- Its frame hung from the host at its offsets, `k` of it out from its `side` (a drawer tucks it toward that edge).
-- Only what changed is set: a drawer's slide is one pair of points a step.
local function Hang(h)
	local at, f = h.at, h.frame
	if not (at and at.to) then return end
	local k = h.k or 1
	-- (Hung from a guarded piece it is guarded too: in a fight it fades for a tuck instead of sliding.)
	if InCombatLockdown() and at.to:IsProtected() then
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

-- The middle of the seam between a piece docked flush and its host, UIParent units on a whole pixel: across the x
-- axis for one beside its host, else the y axis.
-- A piece's face rect, read once a lay (Measure reads every member's): l, b, w, h.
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

local function Middle(box, host, per)
	local side = box.dockedOn
	local fl, fb, fw, fh = FaceRect(box)
	local hl, hb, hw, hh = FaceRect(host)
	if not (fl and hl) then return nil end
	if side == "RIGHT" then return Px((hl + hw + fl) / 2, per)
	elseif side == "LEFT" then return Px((fl + fw + hl) / 2, per)
	elseif side == "BOTTOM" then return Px((fb + fh + hb) / 2, per)
	elseif side == "TOP" then return Px((hb + hh + fb) / 2, per) end
	return nil
end

-- Whether a piece docked in a housing of its own meets its host's edge on edge: in a joined group beside a bar.
local function Meets(box, host)
	return Housings.Style(host) ~= "separate" and IsBar(host)
end

-- A housing's edge cut halfway across the seam where a piece docked to its group's host meets it, flush: `own`, the
-- docked piece's housing (its edge toward the host), else the host's (its edge toward the piece). A piece docked
-- apart (Facing) stands far enough off that neither needs a cut.
local function Cut(box, host, own, per, ol, ob, or_, ot)
	local mid = Middle(box, host, per)
	if not mid then return ol, ob, or_, ot end
	local side = box.dockedOn
	local low   -- (whether this housing's low edge, left or foot, is the one cut)
	if side == "RIGHT" or side == "TOP" then low = own else low = not own end
	if side == "LEFT" or side == "RIGHT" then
		if low then ol = max(ol, mid) else or_ = min(or_, mid) end
	else
		if low then ob = max(ob, mid) else ot = min(ot, mid) end
	end
	return ol, ob, or_, ot
end

-- Where a piece docked in a housing of its own beside its host's meets it (Facing): both housings' edges there from
-- one coordinate, the middle between the two contents on a whole pixel. Joined they share it, so no crack shows at
-- any scale; apart they stand the family's gap round it. `own`: the docked piece's housing, else the host's.
local function Join(box, host, own, per, ol, ob, or_, ot)
	-- (A host that is away, the experience bar at the level cap: the piece stands in its place, against the one above.)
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

-- The lines inside a joined group: one between each piece that stands apart in it and its host, in the middle of the
-- band between them, across the housing inside its border. Kept on the housing and laid only as the group is.
-- (What the group's lines are laid with, one group at a time: G.join, filled in place by Lines and read by its two
-- helpers, so a lay makes no functions.)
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
	-- (Kept as offsets from the housing's corner: the housing moves under its lines.)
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
-- (`a`: the line's low edge, a whole pixel; it runs from `lo` to `hi` along the join, inside the border.)
function G.JoinAcross(box, a, lo, hi)
	local J = G.join
	local side = box.dockedOn
	if side == "LEFT" or side == "RIGHT" then
		G.JoinLine(a, max(J.ib, lo), a + J.thick, min(J.it, hi))
	else
		G.JoinLine(max(J.il, lo), a, min(J.ir, hi), a + J.thick)
	end
end

local function Lines(h, members, flyouts, per, ol, ob, or_, ot)
	local f = h.frame
	local bl, bt, br, bb = UI.LookReach(f.shyLook)
	local thick = G.LINE.pixels / (per or 1)
	local meta = UI.LookMeta(f.shyLook)
	local alpha = meta and tonumber(meta.separator) or G.LINE.alpha
	-- (A thin border's family draws the seam in the border's own tone, at its full strength.)
	local border = UI.LookDocks(f.shyLook).seam == "border"
	if border then alpha = 1 end
	local J = G.join
	J.h, J.f, J.per, J.n, J.ol, J.ob, J.thick, J.alpha, J.border = h, f, per, 0, ol, ob, thick, alpha, border
	J.il, J.ib, J.ir, J.it = ol + Px(bl, per), ob + Px(bb, per), or_ - Px(br, per), ot - Px(bt, per)
	local Across = G.JoinAcross
	local half = Px(thick / 2, per)
	for _, box in ipairs(members) do
		local host = box ~= h.root and Housings.Apart(box) and HostOf(box)
		if host then
			local mid = Middle(box, host, per)
			if mid then Across(box, mid - half, -math.huge, math.huge) end
		end
		-- (A flyout met edge on edge: the line just inside this housing's edge there, as far along as the flyout
		-- reaches. The join wears no border.)
		for _, fly in ipairs(flyouts[box] or G.none) do
			local l, b, w, ht = Shy.HUD.Act.Rect(fly)
			if l and Meets(fly, box) then
				local side = fly.dockedOn
				if side == "RIGHT" then Across(fly, or_ - thick, b, b + ht)
				elseif side == "LEFT" then Across(fly, ol, b, b + ht)
				elseif side == "TOP" then Across(fly, ot - thick, l, l + w)
				elseif side == "BOTTOM" then Across(fly, ob, l, l + w) end
			end
		end
	end
	local lines = h.lines or G.none
	for i = J.n + 1, #lines do
		if lines[i]:IsShown() then lines[i]:Hide() end
	end
	-- (Nothing of this group held once laid.)
	J.h, J.f = nil, nil
end

-- Where one group's housing goes round `members` (UIParent units), into h.want; hung from `root` by Stand once every
-- group is measured. `flyouts`: piece -> the housed pieces docked to it in housings of their own. True when it can
-- stand. A piece with nothing drawn (an empty row) adds nothing.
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
	Dress(h)
	-- Its edges its pads off what it holds (Pads: where the art ends, and the margin), on whole pixels. The look grows
	-- it outward and never moves what it holds.
	local per = Shy.Per(UIParent)
	local pl, pt, pr, pb = Housings.Pads(h.frame.shyLook)
	local ol, ob = Px(l - pl, per), Px(b - pb, per)
	local or_, ot = Px(r + pr, per), Px(t + pt, per)
	if def.shape then ol, ob, or_, ot = def.shape(root, ol, ob, or_, ot) end
	local host = HostOf(root)
	local look = h.frame.shyLook
	-- (A separate group's housings keep their whole outlines: none joins the one beside it.)
	local alone = Housings.Style(root) == "separate" or nil
	if look.alone ~= alone then
		look.alone = alone
		G.changed = true
		if UI.Meet then UI.Meet.Again() end
	end
	-- (One in a housing of its own that stands flush with its host, or a bar docked to a piece that is no bar, ends
	-- halfway across the seam; and the host's ends there too. A piece in hand stands whole.)
	-- (One beside its host's housing meets it on one coordinate: Join.)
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
	-- (Docked to the screen's top or foot it reaches that edge, flush, and never past the screen.)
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

-- A group's housing hung where Measure put it.
local function Stand(h, members, def, flyouts)
	local want = h.want
	local per, anchor, rl, rb = want.per, want.anchor, want.rl, want.rb
	local l, b, r, t = want[5], want[6], want[7], want[8]
	-- (A shape may leave an edge between pixels: on whole ones again.)
	local ol, ob, or_, ot = Px(want[1], per), Px(want[2], per), Px(want[3], per), Px(want[4], per)
	-- (A piece in hand keeps its housing's offsets while its size holds: snapped again on each frame of the drag it
	-- would shift by part of a pixel. It stands on whole pixels again once let go.)
	local at = h.at
	if at and at.to == anchor and Shy.HUD.IsDragging(h.root) and abs((at[3] - at[1]) - (or_ - ol)) < 0.01
		and abs((at[4] - at[2]) - (ot - ob)) < 0.01 then
		ol, ob, or_, ot = rl + at[1], rb + at[2], rl + at[3], rb + at[4]
	end
	if #members > 1 or flyouts[members[1]] or (h.lines and #h.lines > 0) then
		Lines(h, members, flyouts, per, ol, ob, or_, ot)
	end
	-- (What it holds stands this far in from its edges: a look with a well sinks it there.)
	local keep = h.keep or {}
	h.keep = keep
	local k1, k2, k3, k4 = max(0, l - ol), max(0, ot - t), max(0, or_ - r), max(0, b - ob)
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
	Hang(h)
	-- Its art's outer edge (the frame and what the look draws past it): what a flyout docks against.
	local out = UI.LookOut(h.frame.shyLook)
	if not h.art then
		h.art = CreateFrame("Frame", nil, UIParent)
		h.art:EnableMouse(false)
	end
	if h.artOut ~= out then
		h.artOut = out
		G.changed = true
		h.art:ClearAllPoints()
		h.art:SetPoint("BOTTOMLEFT", h.frame, "BOTTOMLEFT", -out, -out)
		h.art:SetPoint("TOPRIGHT", h.frame, "TOPRIGHT", out, out)
	end
	return true
end

local function Gone(h)
	if h.rect then G.changed = true end
	if h.at then h.at.to = nil end
	h.rect, h.hung = nil, nil
	if h.frame:IsShown() then
		h.frame:Hide()
		if UI.Meet then UI.Meet.Soon() end
	end
	-- (Its list of members back to the spares, and none held: a lay makes no list for a housing that stays away.)
	local was, S = h.members, G.scratch
	if was and was ~= G.none and #S.spare < S.SPARE then S.spare[#S.spare + 1] = wipe(was) end
	h.members = G.none
end

-- The make a group's housing wears (Want's), asked once a group while the groups are laid.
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

-- Every group laid again: who is docked to whom read now, each group's housing hung from its host.
local function Lay()
	G.due = false
	if not G.want then return end
	if InCombatLockdown() then
		G.late = true
		return
	end
	G.late = false
	G.lays = (G.lays or 0) + 1
	-- (Told at the end when anything but a quiet ask led here, or when a housing changed.)
	local loud = G.loud
	G.loud = false
	G.changed = G.said == nil
	local HUD = Shy.HUD
	-- (Its working lists are kept and wiped each lay: a lay runs on every move. A group's list of members is its
	-- housing's own after; the one it held before goes back to the spares.)
	local S = G.scratch
	local groups, order, docked = wipe(S.groups), wipe(S.order), wipe(S.docked)
	S.Each = S.Each or function(box)
		local up = Up(box)
		-- (A window out of sight is hung again too: it shows where it hangs.)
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
	HUD.Each(S.Each)
	-- (Housed pieces docked apart in a housing of their own, by the piece they are docked to: that group's housing
	-- ends where theirs does, across the band between them.)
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
			if Measure(h, root, members, def, flyouts) then
				measured[#measured + 1] = h
				h.def, h.laid = def, members
				for _, box in ipairs(members) do holds[box] = h end
			end
		end
	end
	local spare = S.spare
	for _, h in ipairs(measured) do
		local members, root = h.laid, h.root
		Stand(h, members, h.def, flyouts)
		local was = h.members
		if not G.changed and not G.Same(was, members) then G.changed = true end
		-- (A piece that left the group isn't held by its housing any more: one undocked by a layout, or pulled out.)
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
	-- A docked piece that stands apart now, or no longer, is seated again: the band off its host, or a seam (HUD's
	-- ApplyDocked asks ArtPads).
	for _, box in ipairs(docked) do
		local al, ab, ar, at = Housings.ArtPads(box, box.dockedOn)
		local seat = box.shyArtSeat
		if not seat or seat[1] ~= al or seat[2] ~= ab or seat[3] ~= ar or seat[4] ~= at then
			seat = seat or {}
			box.shyArtSeat = seat
			seat[1], seat[2], seat[3], seat[4] = al, ab, ar, at
			HUD.Apply(box)
			G.changed = true
			G.Soon(true)   -- (its housing and its host's laid again where it stands now)
		end
		-- (A window docked to housed bars hangs from their housing: hung again as that comes or goes.)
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
-- Whether two lists of a group's pieces hold the same pieces in the same order.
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
	G.cache = false   -- (false, never nil: the key stays, so setting it makes no table anew)
	if not ok then geterrorhandler()(err) end
end
G.Run = Shy.Clocked and Shy.Clocked("housings: groups laid", G.Run) or G.Run

-- Laid now, and told whatever came of it.
function G.Lay()
	G.loud = true
	G.Run()
end

function G.Soon(quiet)
	if not G.want then return end
	if not quiet then G.loud = true end
	if G.due then return end
	G.due = true
	C_Timer.After(0, G.Run)
end

function G.Want(fn)
	G.want = fn
	G.Soon()
end

function G.Of(box)
	return box and G.of[box] or nil
end

-- What moves pieces, docks them, sizes them or changes the look lays the groups again, a frame on.
do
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
	-- (A piece in hand, or one that sized itself: told on only if a housing changed. Both come many times a second.)
	local function Quiet(box)
		if AffectsGroups(box) then G.Soon(true) end
	end
	-- (A bar sized, scaled or laid anew may keep another gap between its buttons: read again.)
	local function Fresh()
		wipe(G.gaps)
		G.Soon()
	end
	local function Resized(box)
		if not AffectsGroups(box) then return end
		wipe(G.gaps)
		G.Soon(true)
	end
	-- (Which pieces are bars is read again once the bars change. A page turned alone changes no bar's shape.)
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
	-- (Edit Mode's Revert, or another layout: every piece and its saved kind and housing read again.)
	hooksecurefunc(Shy.HUD.Act, "ApplyAll", Soon)
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	-- (The game shows and hides its pet and stance bars itself: Shy.Bars says so, SHY_BARS with `shown`, once.)
	events:SetScript("OnEvent", function(_, event)
		if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then wipe(G.gaps) end
		if event ~= "PLAYER_REGEN_ENABLED" or G.late then Soon() end
	end)
end
