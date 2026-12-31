-- Shy.UI.Meet: draws pieces that touch as one shape, with a single outline around all of them.
--
-- A housing (h) is the look's record of a piece's background and border. Its look lists the art at its corners
-- (UI.LookCorners) and the border along its sides (UI.LookSides). Where pieces touch, this file:
--   - drops corner art, except at the four corners of the box around the whole shape
--   - drops the border of a side that is completely against other pieces
--   - cuts the border where only a part of the side is against one, with a mask (Meet.CUT)
--   - sizes the remaining corners for the whole shape (Meet.Reach)
--   - draws a corner above a neighbor that would cover it ("lifts" it)
--   - stretches the backgrounds over the gap between the pieces (UI.LookJoin)
-- It also drops corner art near the screen's edge, unless the player turned that on (core.db.edgeArt).
--
-- Two pieces touch when a side of one runs along a side of the other, up to Meet.TOL apart. One inside or on top of
-- the other doesn't count. Windows only join windows. Not included: nameplates, tooltips, rows, plates inside a
-- window, and housings with h.alone. A piece without corner art (h.noCorners, or a look that has none) keeps its
-- border and doesn't change its neighbors'.
--
-- A tab (Housings.lua, G.tab) is drawn over the border of the housing it's on by h.lap units, on the side of that housing in
-- h.lapOn. That part isn't counted, so the two touch.
--
-- Between a bar section and one docked beside it (Housings.lua, G.Seams), h.seam of the docked one is the other's housing,
-- which keeps its border on that side. So the look's art runs between the two, not a gap in the border.
--
-- It only runs when something may have moved: see Meet.Soon and the events at the end. A look at the pieces reads one
-- rect per housing. Then only what moved is worked out again, with the shapes that touches or touched. Glides and
-- fades send no event, so it looks again every WATCH seconds until SETTLE seconds after the last call. A dragged piece
-- is followed all the time.
--
--   UI.Meet.Soon()                  look again next frame. Call it after moving a housing without resizing it.
--   UI.Meet.Now()                   look at once, if a look is due next frame. Call it after swapping one piece for another.
--   UI.Meet.Again()                 the same as Soon, but work everything out. Call it after changing a setting or h.alone.
--   UI.Meet.Of(h) -> bits           corners without art: TL 1, TR 2, BL 4, BR 8
--   UI.Meet.Joined(h) -> bits       corners at a neighbor's side. A corner in Of but not here is an open one without art,
--                                   where a look with `sides` has to close its border (UI.LookBands)
--   UI.Meet.Lifted(h) -> bits       corners drawn above a neighbor
--   UI.Meet.Dropped(h) -> bits      sides without a border: T 1, B 2, L 4, R 8
--   UI.Meet.Cuts(h, side) -> lo, hi, lo, hi, ...   the cut parts of side "T", "B", "L" or "R", in UIParent units from
--                                   the left or the bottom. Nothing if it isn't cut.
--   UI.Meet.Reach(h, side) -> side, grand   takes the housing's shorter side and returns the length to size its corners
--                                   by. grand: h is a mini housing joined to a full one and should use its corner art.
--   UI.Meet.Edge() -> on            whether corner art shows at the screen's edge
--   UI.Meet.SetEdge(on)             change that setting and update the screen
--   UI.Meet.Report() -> text        every visible housing, what it dropped and what it touches, for finding faults
-- For looks:
--   UI.Meet.Fitted(h)               the look sized or restyled h
--   UI.Meet.Made(h)                 the look made new corner or side regions for h
--   UI.Meet.Home(region, to)        use this in place of SetParent for a corner or side region, which may be moved away
--
-- Regions are never hidden here, since looks show and hide them. A dropped region is parented to a hidden frame and a
-- lifted one to a higher frame. Its real parent is in `homes`.

local Shy = Shy
local UI = Shy.UI
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

local Meet = {
	-- Distances are in UIParent units.
	TOL = 6,        -- how far apart two sides may be and still touch: the gap between docked pieces (4) plus rounding
	NEAR = 32,      -- a piece this close to a corner would cover its art, so the corner is lifted
	OVER = 20,      -- how many frame levels above that piece, to clear its content too
	EDGE = 24,      -- a corner this close to the screen's edge counts as on it
	WATCH = 0.5,    -- seconds between repeated looks
	SETTLE = 1.5,   -- how long they go on after the last Meet.Soon
	FITS = 8,       -- how many housings may be resized for a new corner size per frame
	SEEN = 0.05,    -- below this alpha a piece counts as hidden
	REST = 6,       -- during a drag, a piece that didn't move is only read every so many looks
	PACE = 0.03,    -- least seconds between two looks during a drag
	SAME = 0.05,    -- a side that moved less than this didn't move
	GREW = 0.02,    -- a corner size that changed by less than this factor didn't change
	-- The mask for a cut is transparent, and white outside its rect (CLAMPTOWHITE), so it hides only what's under it.
	-- REACH: how far it extends to both sides of the border, enough to cover any look's art. MOST: a texture can have
	-- 3 masks at most.
	CUT = { REACH = 64, FILE = Shy.MEDIA .. "JoinCut", WRAP = "CLAMPTOWHITE", MOST = 3 },
	BIT = { TL = 1, TR = 2, BL = 4, BR = 8 },
	ORDER = { "TL", "TR", "BL", "BR" },
	SIDE = { T = 1, B = 2, L = 4, R = 8 },
	SIDES = { "T", "B", "L", "R" },
	STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" },
	RANK = {},      -- strata name -> its index in STRATA
	LEVELS = 100000,   -- a frame's rank is its strata index times this, plus its level
}
for i, name in ipairs(Meet.STRATA) do Meet.RANK[name] = i end
UI.Meet = Meet

local NONE = {}
local state = setmetatable({}, { __mode = "k" })    -- housing -> its entry, or false if it isn't included
local hooked = setmetatable({}, { __mode = "k" })   -- owner -> true once OnShow and OnHide are hooked
local homes = setmetatable({}, { __mode = "k" })    -- a dropped or lifted region -> its real parent
-- One entry per housing, named s, a or b below:
--   h, win               the housing; whether it's a window's
--   on, framed           visible; has corner art
--   l, b, r, t           its rect in UIParent units. nl, nb, nr, nt: what Read just found. was: before the last move.
--   mask, lift, drop     bits: corners without art, lifted corners, sides without a border
--   join                 bits: corners at a neighbor's side. The look reads it with Meet.Joined
--   cut                  per side, the list of cut parts
--   over                 the rank its lifted corners must be above
--   grow, grand          what Meet.Reach returns: the factor for the side, and grand
--   shape                the index of the first piece of its shape
--   nmask, nlift, ...    the same as above while they're being worked out. njoin: nmask without the screen's edge.
--                        ngap: side bit -> the gap to the neighbor there.
--   look                 the look Place last ran for
--   away, up, masks      the hidden frame, the raised frame and the cut masks
local list = {}
-- Tables and state reused between looks, so a look makes no garbage. The first groups are by index in `list`.
--   row, col, shape      union-find parents (First): pieces in one row or column with flush sides, pieces in one shape
--   left, right, foot, top   by first piece: how far the row or column extends
--   sl, sb, sr, st       by first piece of a shape: the box around it
--   shapeSide            by first piece of a shape: the longest corner size among its full housings, or false
--   moved, near, hit     what moved, what has to be worked out again, and the shapes those are in
--   refit, owed          housings waiting for a new corner size, as a list and as a set
--   edge                 the screen's size (in `screen`) while corners at its edge get no art, else nil
--   again                work everything out, even if nothing moved
--   asked, waiting, more   a look, a Watch or a Refit is scheduled
--   settle               when to stop watching
--   fitting              true during this file's UI.LookFit calls, so Fitted ignores them
--   pass, clipAt         counts the looks; a clipping frame's rect, read once per look
--   hx, hy, going, pace, dirty, deferRefit   for a drag (see `driver`)
local W = { row = {}, col = {}, left = {}, right = {}, foot = {}, top = {}, refit = {}, owed = {}, spans = {},
	shape = {}, shapeSide = {}, sl = {}, sb = {}, sr = {}, st = {}, keep = {}, screen = {}, again = false, moved = {}, near = {}, hit = {}, want = {}, laid = {},
	asked = false, more = false, settle = 0, waiting = false, fitting = false, pass = 0, hx = 0, hy = 0, going = false,
	pace = 0, dirty = false, deferRefit = false,
	clipAt = setmetatable({}, { __mode = "k" }), unclipped = {} }
for _, key in ipairs(Meet.SIDES) do W.spans[Meet.SIDE[key]] = {} end
local Look, Refit, Watch
local function Held()
	local HUD = Shy.HUD
	return HUD ~= nil and HUD.InHand ~= nil and HUD.InHand() == true
end
local Asked = Shy.Clocked("look: joined corners", function()
	W.asked = false
	W.deferRefit = Held() and W.going
	Look()
	W.deferRefit = false
end)
-- Follows a dragged piece. It looks at once when the mouse starts to move, then every PACE seconds. New corner sizes
-- are expensive (UI.LookFit), so they wait until the mouse stops (deferRefit). While it's still, nothing runs unless
-- something asked for a look.
local driver = Shy.Driver(CreateFrame("Frame"), "look: joined corners", function(elapsed)
	local held = Held()
	local x, y = GetCursorPosition()
	local going = x ~= W.hx or y ~= W.hy
	local off = going and not W.going
	if not held then
		W.hx, W.hy, W.going, W.pace, W.dirty, W.deferRefit = x, y, false, 0, false, false
		Look(false)
		return false
	end
	if not going then
		if W.going then
			W.going, W.pace, W.dirty, W.deferRefit = false, 0, false, false
			Look(true)
		elseif W.again or W.asked or W.dirty or #W.refit > 0 then
			W.dirty, W.deferRefit = false, false
			Look(true)
		end
		return true
	end
	if off then
		W.hx, W.hy, W.going, W.pace, W.dirty, W.deferRefit = x, y, true, 0, false, true
		Look(false)
		W.deferRefit = false
		return true
	end
	W.hx, W.hy, W.going = x, y, true
	if not W.again then
		W.pace = W.pace + (elapsed or 0)
		if W.pace < Meet.PACE then return true end
	end
	W.pace, W.dirty, W.deferRefit = 0, false, true
	Look(true)
	W.deferRefit = false
	return true
end)
driver:Rest()

function Meet.Soon()
	if Held() then
		W.dirty = true
		driver:Wake()
		W.settle = GetTime() + Meet.SETTLE
		if not W.waiting then
			W.waiting = true
			C_Timer.After(Meet.WATCH, Watch)
		end
		return
	end
	if not W.asked then
		W.asked = true
		C_Timer.After(0, Asked)
	end
	W.settle = GetTime() + Meet.SETTLE
	if not W.waiting then
		W.waiting = true
		C_Timer.After(Meet.WATCH, Watch)
	end
end

-- Looks now if a look is waiting for the next frame, and applies every new corner size. For a piece that takes the place of
-- another, like a chat tab's panel: otherwise it's drawn for a frame with the border it has alone. Not during a drag, which
-- `driver` follows.
function Meet.Now()
	if not W.asked or Held() then return end
	Look()
	Refit(nil, true)
end

-- Whether a housing is included. The skipped ones are nameplates (told), tooltips, rows, and plates in a window.
local function Takes(h)
	if h.told or h.tip or h.row then return false end
	return not h.solid or h.owner.shyWindow == true
end

-- Protected game frames are never hooked. The repeated looks notice when they show or hide.
local function Hooked(owner)
	if hooked[owner] or not (owner.HookScript and owner.HasScript and owner:HasScript("OnShow")) then return end
	if (owner.IsProtected and owner:IsProtected()) or (Shy.IsScriptless and Shy.IsScriptless(owner)) then return end
	hooked[owner] = true
	owner:HookScript("OnShow", Meet.Soon)
	owner:HookScript("OnHide", Meet.Soon)
end

-- The hidden frame that dropped regions are parented to.
local function Away(s)
	local away = s.away
	if not away then
		away = CreateFrame("Frame", nil, s.h.owner)
		away:Hide()
		s.away = away
	end
	return away
end

-- A number that is higher the further in front a frame is.
local function Rank(frame)
	return (Meet.RANK[frame:GetFrameStrata()] or 2) * Meet.LEVELS + frame:GetFrameLevel()
end

-- The frame for lifted corners, above the neighbor (rank s.over) and never below the housing itself.
local function Up(s)
	local h = s.h
	local up = s.up
	if not up then
		up = CreateFrame("Frame", nil, h.owner)
		up:SetAllPoints(h.owner)
		up:EnableMouse(false)
		s.up = up
	end
	local rank = max(Rank(h.over or h.owner), s.over + Meet.OVER)
	if up.rank ~= rank then
		up.rank = rank
		up:SetFrameStrata(Meet.STRATA[floor(rank / Meet.LEVELS)])
		up:SetFrameLevel(min(rank % Meet.LEVELS, 9999))
	end
	return up
end

-- Moves a region to another parent, or back to its real one if `to` is nil.
local function Put(region, to)
	local home = homes[region]
	if to then
		if not home then homes[region] = region:GetParent() end
		if region:GetParent() ~= to then region:SetParent(to) end
	elseif home then
		homes[region] = nil
		region:SetParent(home)
	end
end

-- Changes a region's real parent. A dropped or lifted region goes there once it comes back.
function Meet.Home(region, to)
	if homes[region] then
		homes[region] = to
	elseif region:GetParent() ~= to then
		region:SetParent(to)
	end
end

-- Whether bit k (1, 2, 4 or 8) is set in bits.
local function Has(bits, k)
	return floor(bits / k) % 2 == 1
end

-- Drops, lifts or puts back the regions of each corner or side.
--   parts       key -> list of regions, each a region or the name of a field of h
--   keys, bits  Meet.ORDER with Meet.BIT, or Meet.SIDES with Meet.SIDE
--   off, high   bits to drop and to lift. up: the frame for the lifted ones.
local function Lay(s, parts, keys, bits, off, high, up)
	local h = s.h
	for _, key in ipairs(keys) do
		local k = bits[key]
		local to = (Has(off, k) and Away(s)) or (Has(high, k) and up) or nil
		for _, part in ipairs(parts[key] or NONE) do
			local region = type(part) == "string" and h[part] or part
			if type(region) == "table" then Put(region, to) end
		end
	end
end

-- The n-th mask for side `key`, made on first use. A mask only works on textures of the frame that created it, so
-- there is a set for each parent frame.
local function CutMask(s, frame, key, n)
	s.masks = s.masks or {}
	local on = s.masks[frame]
	if not on then
		on = {}
		s.masks[frame] = on
	end
	local byKey = on[key]
	if not byKey then
		byKey = {}
		on[key] = byKey
	end
	local m = byKey[n]
	if not m then
		m = frame:CreateMaskTexture()
		m:SetTexture(Meet.CUT.FILE, Meet.CUT.WRAP, Meet.CUT.WRAP)
		byKey[n] = m
	end
	return m
end

-- Positions a mask over side `key` from lo to hi, in UIParent units.
local function LayCut(s, m, key, lo, hi)
	local reach = Meet.CUT.REACH
	local k = UIParent:GetEffectiveScale() / m:GetEffectiveScale()
	local l, b, r, t
	if key == "T" or key == "B" then
		local y = key == "T" and s.t or s.b
		l, b, r, t = lo, y - reach, hi, y + reach
	else
		local x = key == "L" and s.l or s.r
		l, b, r, t = x - reach, lo, x + reach, hi
	end
	m:ClearAllPoints()
	m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, b * k)
	m:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", r * k, t * k)
end

-- Gives every side region a mask per cut part of its side and removes the others. region.shyCuts is the set of masks it
-- has from here. Empty sets are kept in W.cutPool for reuse.
local function Cut(s, sides)
	local h = s.h
	local want, laid = W.want, W.laid
	for m in pairs(laid) do laid[m] = nil end
	for _, key in ipairs(Meet.SIDES) do
		local spans = not Has(s.drop, Meet.SIDE[key]) and s.cut[key] or NONE
		for _, part in ipairs(sides[key] or NONE) do
			local region = type(part) == "string" and h[part] or part
			if type(region) == "table" and region.AddMaskTexture then
				local worn = region.shyCuts
				for m in pairs(want) do want[m] = nil end
				if #spans > 0 then
					local frame = homes[region] or region:GetParent()
					for n = 1, #spans / 2 do
						local m = CutMask(s, frame, key, n)
						-- Regions on the same frame share a mask, so it's positioned once.
						if not laid[m] then
							laid[m] = true
							LayCut(s, m, key, spans[2 * n - 1], spans[2 * n])
						end
						want[m] = true
					end
				end
				if worn then
					for m in pairs(worn) do
						if not want[m] then
							region:RemoveMaskTexture(m)
							worn[m] = nil
						end
					end
				end
				-- The look's masks count toward MOST too. Cuts past the limit are left out.
				local pool = W.cutPool
				if not pool then
					pool = {}
					W.cutPool = pool
				end
				for m in pairs(want) do
					if not (worn and worn[m]) and (region:GetNumMaskTextures() or 0) < Meet.CUT.MOST then
						region:AddMaskTexture(m)
						if not worn then
							local n = #pool
							if n > 0 then
								worn = pool[n]
								pool[n] = nil
							else
								worn = {}
							end
						end
						worn[m] = true
					end
				end
				if worn and next(worn) then
					region.shyCuts = worn
				else
					if worn then pool[#pool + 1] = worn end
					region.shyCuts = nil
				end
			end
		end
	end
end

-- Applies s.mask, lift, drop and cut to the regions of the current look. Regions of looks used before are left as they
-- are until that look is used again.
local function Place(s)
	local h = s.h
	s.look = h.look
	local corners, sides = UI.LookCorners(h), UI.LookSides(h)
	if not (corners or sides) then return end
	local up = s.lift > 0 and Up(s) or nil
	if corners then Lay(s, corners, Meet.ORDER, Meet.BIT, s.mask, s.lift, up) end
	if sides then
		-- Lay first: the masks have to be made on the frame each region ends up on.
		Lay(s, sides, Meet.SIDES, Meet.SIDE, s.drop, 0, nil)
		Cut(s, sides)
	end
end

-- The parents that clip a housing, such as a scroll frame. Kept until its parent changes. Most have none and share one
-- empty list.
local function Clips(s, owner)
	local parent = owner:GetParent()
	if s.clips and s.under == parent then return s.clips end
	local clips, n, at = nil, 0, parent
	while at and at ~= UIParent and not at:IsForbidden() do
		if at:IsObjectType("ScrollFrame") or at:DoesClipChildren() then
			n = n + 1
			clips = clips or {}
			clips[n] = at
		end
		at = at:GetParent()
	end
	s.clips, s.under = clips or W.unclipped, parent
	return s.clips
end

-- A clipping frame's rect, read once per look. Returns true and { left, bottom, right, top } in UIParent units, false
-- if it has no rect (nothing in it is visible), or nil if the rect is secret.
local function Window(clip, scale)
	local at = W.clipAt[clip]
	if not at then
		at = { pass = 0 }
		W.clipAt[clip] = at
	end
	if at.pass ~= W.pass then
		at.pass = W.pass
		local left, bottom, wide, tall = clip:GetScaledRect()
		if not (left and bottom and wide and tall) then
			at.read = false
		elseif issecretvalue(left) or issecretvalue(bottom) or issecretvalue(wide) or issecretvalue(tall) then
			at.read = nil
		else
			at.read = true
			at[1], at[2], at[3], at[4] = left / scale, bottom / scale, (left + wide) / scale, (bottom + tall) / scale
		end
	end
	return at.read, at
end

-- Reads the visible part of a housing into s.nl, s.nb, s.nr, s.nt. Returns true if it's visible, false if not, or nil
-- if a value was secret, in which case the last known rect stays.
local function Read(s, scale)
	local h = s.h
	local owner = h.owner
	local seen = owner:IsVisible()
	if issecretvalue(seen) then return nil end
	if not seen or h.bare or (h.fill and not h.fill:IsShown()) then return false end
	local alpha = Shy.Alpha(owner)
	if alpha == nil then return nil end
	if alpha < Meet.SEEN then return false end
	local left, bottom, wide, tall = h.to:GetScaledRect()
	if not (left and bottom and wide and tall) then return false end
	if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(wide) or issecretvalue(tall) then return nil end
	local k, i = owner:GetEffectiveScale(), h.inset
	s.nl, s.nb = (left + i[1] * k) / scale, (bottom + i[4] * k) / scale
	s.nr, s.nt = (left + wide - i[3] * k) / scale, (bottom + tall - i[2] * k) / scale
	local clips = Clips(s, owner)
	for x = 1, #clips do
		local read, at = Window(clips[x], scale)
		if not read then return read end
		s.nl, s.nb, s.nr, s.nt = max(s.nl, at[1]), max(s.nb, at[2]), min(s.nr, at[3]), min(s.nt, at[4])
	end
	if h.lap then
		if h.lapOn == "BOTTOM" then s.nt = s.nt - h.lap else s.nb = s.nb + h.lap end
	end
	return s.nr > s.nl and s.nt > s.nb
end

-- How a touches b. Returns:
--   tl, tr, bl, br   whether that corner of a is against b
--   how              1: side by side. 2: one above the other. nil: they don't touch.
--   flush            whether they line up at one end or the other, so an outer side runs straight on
--   side             the bit of a's side that faces b
--   holds            whether that side covers all of b's
local function Against(a, b, tol)
	local right, over = b.l - a.r, b.b - a.t        -- the gaps to b's left edge and to its bottom
	local left, under = a.l - b.r, a.b - b.t
	local across, down = max(right, left), max(over, under)
	if abs(across) <= tol and down < -tol then
		local top = a.t <= b.t + tol and a.t >= b.b - tol
		local foot = a.b >= b.b - tol and a.b <= b.t + tol
		local flush = abs(a.t - b.t) <= tol or abs(a.b - b.b) <= tol
		local holds = b.t <= a.t + tol and b.b >= a.b - tol
		if right >= left then return false, top, false, foot, 1, flush, Meet.SIDE.R, holds end
		return top, false, foot, false, 1, flush, Meet.SIDE.L, holds
	elseif abs(down) <= tol and across < -tol then
		local l = a.l >= b.l - tol and a.l <= b.r + tol
		local r = a.r <= b.r + tol and a.r >= b.l - tol
		local flush = abs(a.l - b.l) <= tol or abs(a.r - b.r) <= tol
		local holds = b.l >= a.l - tol and b.r <= a.r + tol
		if over >= under then return l, r, false, false, 2, flush, Meet.SIDE.T, holds end
		return false, false, l, r, 2, flush, Meet.SIDE.B, holds
	end
	return false, false, false, false, nil, false
end

-- The part of a's side that b is against, as lo and hi. how: from Against.
local function Span(a, b, how)
	if how == 1 then return max(a.b, b.b), min(a.t, b.t) end
	return max(a.l, b.l), min(a.r, b.r)
end

-- Sorts the parts of a side that neighbors cover and merges those that touch, into `out`. Returns true if they cover
-- the whole side. `spans` and `out` are flat lists: lo, hi, lo, hi. A part that reaches the side's end is extended by
-- CUT.REACH, so the border's end piece goes too.
local function Merge(spans, from, to, tol, out)
	for k = #out, 1, -1 do out[k] = nil end
	local n = #spans / 2
	for x = 2, n do   -- insertion sort in place; there are only a few
		local lo, hi, y = spans[2 * x - 1], spans[2 * x], x - 1
		while y >= 1 and spans[2 * y - 1] > lo do
			spans[2 * y + 1], spans[2 * y + 2] = spans[2 * y - 1], spans[2 * y]
			y = y - 1
		end
		spans[2 * y + 1], spans[2 * y + 2] = lo, hi
	end
	for x = 1, n do
		local lo, hi = max(spans[2 * x - 1], from), min(spans[2 * x], to)
		if hi - lo > tol then
			local m = #out
			if m > 0 and lo <= out[m] + tol then
				out[m] = max(out[m], hi)
			else
				out[m + 1], out[m + 2] = lo, hi
			end
		end
	end
	local reach = Meet.CUT.REACH
	if out[1] and out[1] <= from + tol then out[1] = from - reach end
	if out[#out] and out[#out] >= to - tol then out[#out] = to + reach end
	return #out == 2 and out[1] < from and out[2] > to
end

local function SameCuts(x, y)
	if #x ~= #y then return false end
	for k = 1, #x do
		if abs(x[k] - y[k]) > Meet.SAME then return false end
	end
	return true
end

-- A piece's rank, read once per look.
local function Ranked(b)
	local rank = b.rank
	if not rank then
		rank = Rank(b.h.over or b.h.owner)
		b.rank = rank
	end
	return rank
end

-- Whether b is within `near` of a point.
local function Close(x, y, b, near)
	return max(b.l - x, x - b.r, b.b - y, y - b.t) <= near
end

-- The first piece of the group i is in (union-find, with the path shortened on the way).
local function First(of, i)
	while of[i] ~= i do
		of[i] = of[of[i]]
		i = of[i]
	end
	return i
end

-- Compares piece i with all others. Sets its nmask, njoin, nlift, ndrop, ncut, nover and ngap, and adds it to its row,
-- column and shape.
local function Sides(i, n, tol, near)
	local a = list[i]
	local tl, tr, bl, br = false, false, false, false
	local n1, n2, n3, n4 = false, false, false, false
	local drop, over = 0, 0   -- over: the highest rank among the pieces near a corner
	local spans = W.spans     -- side bit -> the parts of it that other pieces are against
	local gaps = a.ngap       -- side bit -> the widest gap to them
	for k in pairs(gaps) do gaps[k] = nil end
	for _, key in ipairs(Meet.SIDES) do
		local t = spans[Meet.SIDE[key]]
		for k = #t, 1, -1 do t[k] = nil end
	end
	for j = 1, n do
		local b = list[j]
		if b.on and j ~= i and b.win == a.win and not (a.h.alone or b.h.alone) then
			local x1, x2, x3, x4, how, flush, side = Against(a, b, tol)
			if how then
				if b.framed then
					tl, tr, bl, br = tl or x1, tr or x2, bl or x3, br or x4
					local S = Meet.SIDE
					local gap = side == S.R and b.l - a.r or side == S.L and a.l - b.r or side == S.T and b.b - a.t or a.b - b.t
					gaps[side] = max(gaps[side] or 0, gap)
					-- Each pair is joined once, from the lower index. Near always includes both.
					if j > i and W.near[j] then
						if flush then
							local of = how == 1 and W.row or W.col
							of[First(of, j)] = First(of, i)
						end
						W.shape[First(W.shape, j)] = First(W.shape, i)
					end
					-- If both corners of the side are against b, all of it is.
					local whole
					if how == 1 then whole = (x1 and x3) or (x2 and x4) else whole = (x1 and x2) or (x3 and x4) end
					if b.h.seam == a.h then
						-- a's border stays.
					elseif whole then
						if not Has(drop, side) then drop = drop + side end
					else
						local lo, hi = Span(a, b, how)
						local t = spans[side]
						t[#t + 1], t[#t + 2] = lo, hi
					end
				end
				local c1, c2 = Close(a.l, a.t, b, near), Close(a.r, a.t, b, near)
				local c3, c4 = Close(a.l, a.b, b, near), Close(a.r, a.b, b, near)
				if c1 or c2 or c3 or c4 then
					n1, n2, n3, n4 = n1 or c1, n2 or c2, n3 or c3, n4 or c4
					over = max(over, Ranked(b))
				end
			end
		end
	end
	local bit = Meet.BIT
	-- Grown needs the joined corners alone, without those dropped at the screen's edge.
	a.njoin = (tl and bit.TL or 0) + (tr and bit.TR or 0) + (bl and bit.BL or 0) + (br and bit.BR or 0)
	local edge = Meet.EDGE
	if W.edge then
		local sw, sh = W.edge[1], W.edge[2]
		local left, right = a.l <= edge, a.r >= sw - edge
		local foot, top = a.b <= edge, a.t >= sh - edge
		tl, tr = tl or left or top, tr or right or top
		bl, br = bl or left or foot, br or right or foot
	end
	a.nmask = (tl and bit.TL or 0) + (tr and bit.TR or 0) + (bl and bit.BL or 0) + (br and bit.BR or 0)
	a.nlift = ((n1 and not tl) and bit.TL or 0) + ((n2 and not tr) and bit.TR or 0)
		+ ((n3 and not bl) and bit.BL or 0) + ((n4 and not br) and bit.BR or 0)
	-- Several neighbors can cover a whole side together.
	for _, key in ipairs(Meet.SIDES) do
		local k = Meet.SIDE[key]
		local out = a.ncut[key]
		local across = key == "T" or key == "B"
		if Has(drop, k) then
			for x = #out, 1, -1 do out[x] = nil end
		elseif Merge(spans[k], across and a.l or a.b, across and a.r or a.t, tol, out) then
			drop = drop + k
			for x = #out, 1, -1 do out[x] = nil end
		end
	end
	a.ndrop = drop
	a.nover = a.nlift > 0 and over or 0
end

-- Drops the art of every corner that isn't also a corner of the box around the whole shape.
local function Outer(a, tol)
	local s = a.shape
	local L, B, R, T = W.sl[s], W.sb[s], W.sr[s], W.st[s]
	if not L then return end
	local left, right, foot, top = a.l - L <= tol, R - a.r <= tol, a.b - B <= tol, T - a.t <= tol
	local bit = Meet.BIT
	local keep = W.keep
	keep.TL, keep.TR, keep.BL, keep.BR = left and top, right and top, left and foot, right and foot
	for _, key in ipairs(Meet.ORDER) do
		local k = bit[key]
		if not keep[key] then
			if not Has(a.nmask, k) then a.nmask = a.nmask + k end
			if Has(a.nlift, k) then a.nlift = a.nlift - k end
		end
	end
	if a.nlift == 0 then a.nover = 0 end
end

-- Bridge extends a housing's background to the middle of the gap at each joined side, and the neighbor does the same,
-- so the world doesn't show between them. Over returns how far for one side. k converts UIParent units to the housing's
-- own. A look without separate sides keeps its border there, so it isn't extended.
local function Over(a, key, k)
	local bit = Meet.SIDE[key]
	local gap = a.ngap[bit]
	if not gap or not (Has(a.ndrop, bit) or #a.ncut[key] > 0) then return 0 end
	return max(gap, 0) / 2 * k
end
local function Bridge(a)
	local h = a.h
	local l, t, r, b = 0, 0, 0, 0
	if a.framed and UI.LookSides(h) and h.to then
		local k = UIParent:GetEffectiveScale() / h.to:GetEffectiveScale()
		l, t, r, b = Over(a, "L", k), Over(a, "T", k), Over(a, "R", k), Over(a, "B", k)
	end
	UI.LookJoin(h, l, t, r, b)
end

-- The factor for a piece's corner size, at least 1. Where a corner is joined, the piece's width or height counts as
-- that of its whole row or column.
local function Grown(a, i)
	local wide, tall = a.r - a.l, a.t - a.b
	local m = a.njoin
	local tl, tr, bl, br = m % 2 == 1, floor(m / 2) % 2 == 1, floor(m / 4) % 2 == 1, floor(m / 8) % 2 == 1
	local across, down = wide, tall
	if (tl or tr) and (bl or br) then
		local row = First(W.row, i)
		across = W.right[row] - W.left[row]
	end
	if (tl or bl) and (tr or br) then
		local col = First(W.col, i)
		down = W.top[col] - W.foot[col]
	end
	return max(1, min(across, down) / min(wide, tall))
end

-- Whether a and b touch. The same test as in Against.
local function Touches(a, b, tol)
	local across, down = max(b.l - a.r, a.l - b.r), max(b.b - a.t, a.b - b.t)
	return (abs(across) <= tol and down < -tol) or (abs(down) <= tol and across < -tol)
end

-- Reads every piece and puts the indexes of those that moved into W.moved. Returns how many. all: count every piece as
-- moved. follows: a drag is on, so pieces that didn't move last time are read only every REST looks.
local function Moved(n, all, follows)
	local scale, same = UIParent:GetEffectiveScale(), Meet.SAME
	local moved, m = W.moved, 0
	W.pass = W.pass + 1
	for i = 1, n do
		local s = list[i]
		local skip = follows and not all and s.still and (i + W.pass) % Meet.REST ~= 0
		local on
		if not skip then on = Read(s, scale) end
		local now, l, b, r, t = s.on, s.l, s.b, s.r, s.t
		if on ~= nil then
			now = on
			if on and (abs(s.nl - l) > same or abs(s.nb - b) > same or abs(s.nr - r) > same or abs(s.nt - t) > same) then
				l, b, r, t = s.nl, s.nb, s.nr, s.nt
			end
		end
		local framed = now and s.h.noCorners ~= true and UI.LookCorners(s.h) ~= nil
		local moves = now ~= s.on or framed ~= s.framed or l ~= s.l or b ~= s.b or r ~= s.r or t ~= s.t
		if not skip then s.still = not moves end
		if all or moves then
			local was = s.was
			was.on, was.l, was.b, was.r, was.t = s.on, s.l, s.b, s.r, s.t
			s.on, s.framed, s.l, s.b, s.r, s.t = now, framed, l, b, r, t
			m = m + 1
			moved[m] = i
		end
	end
	for x = m + 1, #moved do moved[x] = nil end
	return m
end

-- Fills W.near with the pieces to work out again: those that moved, those they touch or touched before, and the rest of
-- all their shapes. Nothing else can have changed.
local function Near(n, m, all)
	local near, hit, moved, tol = W.near, W.hit, W.moved, Meet.TOL
	for i = 1, n do near[i] = all end
	if all then return end
	for k in pairs(hit) do hit[k] = nil end
	for x = 1, m do near[moved[x]] = true end
	for x = 1, m do
		local d = list[moved[x]]
		local was = d.was
		for j = 1, n do
			local b = list[j]
			if not near[j] and b.on and b.win == d.win and ((d.on and Touches(d, b, tol)) or (was.on and Touches(was, b, tol))) then
				near[j] = true
			end
		end
	end
	for i = 1, n do
		if near[i] then hit[list[i].shape] = true end
	end
	for i = 1, n do
		if not near[i] and hit[list[i].shape] then near[i] = true end
	end
end

-- Refit makes the look apply new corner sizes: at most FITS housings and about BUDGET milliseconds per frame, the rest
-- in the next ones. began: when the frame's work started, from debugprofilestop. nil: now. whole: all of them, however long.
Meet.BUDGET = 3
local More = Shy.Clocked("look: joined corners", function()
	W.more = false
	Refit()
end)
function Refit(began, whole)
	local refit, owed = W.refit, W.owed
	local count = #refit
	if count == 0 then return end
	local start = began or debugprofilestop()
	local limit = whole and count or min(count, Meet.FITS)
	local served = 0
	W.fitting = true
	for i = 1, limit do
		if not whole and (began or served > 0) and debugprofilestop() - start >= Meet.BUDGET then break end
		local h = refit[i]
		owed[h] = nil
		served = i
		local ok, err = pcall(UI.LookFit, h, true)
		if not ok then geterrorhandler()(err) end
	end
	W.fitting = false
	if served > 0 then
		for i = served + 1, count do refit[i - served] = refit[i] end
		for i = count - served + 1, count do refit[i] = nil end
	end
	if #refit > 0 and not W.more then
		W.more = true
		C_Timer.After(0, More)
	end
end

-- One look at the whole screen. follows: see Moved.
function Look(follows)
	local n = #list
	if n == 0 then return end
	local began = debugprofilestop()
	local same = Meet.SAME
	-- Everything is worked out again after Meet.Again, a change of the edge setting, or a new screen size.
	local all = W.again or (W.edge ~= nil) == Meet.Edge()
		or (W.edge ~= nil and (abs(UIParent:GetWidth() - W.screen[1]) > same or abs(UIParent:GetHeight() - W.screen[2]) > same))
	W.again = false
	local m = Moved(n, all, follows)
	if m == 0 then
		if not W.deferRefit then Refit(began) end
		return
	end
	Near(n, m, all)
	local near = W.near
	local tol, close = Meet.TOL, Meet.NEAR
	W.edge = nil
	if not Meet.Edge() then
		W.screen[1], W.screen[2] = UIParent:GetWidth(), UIParent:GetHeight()
		W.edge = W.screen
	end
	local side = W.shapeSide
	for i = 1, n do
		list[i].rank = nil
		if near[i] then
			W.row[i], W.col[i], W.shape[i] = i, i, i
			W.left[i], W.right[i], W.foot[i], W.top[i], side[i] = false, false, false, false, false
		end
	end
	for i = 1, n do
		local a = list[i]
		if near[i] then
			if a.framed then
				Sides(i, n, tol, close)
			else
				a.nmask, a.njoin, a.nlift, a.ndrop, a.nover = 0, 0, 0, 0, 0
				for _, key in ipairs(Meet.SIDES) do
					local out = a.ncut[key]
					for x = #out, 1, -1 do out[x] = nil end
				end
			end
		end
	end
	-- The extent of each row and column.
	for i = 1, n do
		local a = list[i]
		if near[i] and a.framed then
			local row, col = First(W.row, i), First(W.col, i)
			W.left[row], W.right[row] = min(W.left[row] or a.l, a.l), max(W.right[row] or a.r, a.r)
			W.foot[col], W.top[col] = min(W.foot[col] or a.b, a.b), max(W.top[col] or a.t, a.t)
		end
	end
	-- The box around each shape, for Outer, and the longest corner size among its full (not mini) housings.
	local sl, sb, sr, st = W.sl, W.sb, W.sr, W.st
	for i = 1, n do
		if near[i] then sl[i], sb[i], sr[i], st[i] = false, false, false, false end
	end
	for i = 1, n do
		local a = list[i]
		if near[i] and a.framed then
			local first = First(W.shape, i)
			sl[first], sb[first] = min(sl[first] or a.l, a.l), min(sb[first] or a.b, a.b)
			sr[first], st[first] = max(sr[first] or a.r, a.r), max(st[first] or a.t, a.t)
			a.ngrow = Grown(a, i)
			if not a.h.mini then
				local first = First(W.shape, i)
				side[first] = max(side[first] or 0, min(a.r - a.l, a.t - a.b) * a.ngrow)
			end
		end
	end
	local refit, owed = W.refit, W.owed
	for i = 1, n do
		local a = list[i]
		if near[i] then
			a.shape = First(W.shape, i)
		end
		-- A hidden piece stays as it was drawn. Most show again where they were, like the chat's tabs, and then nothing
		-- has to be drawn again.
		if near[i] and a.on then
			local grow, grand = 1, false
			if a.framed then
				grow = a.ngrow
				-- All corners of a shape get the size of its biggest full piece.
				local full = side[a.shape]
				grand = a.h.mini == true and full ~= false and full ~= nil
				if full then grow = max(grow, full / max(1, min(a.r - a.l, a.t - a.b))) end
				Outer(a, tol)
			end
			-- Some looks draw their border differently at a corner with art, a joined one and an open one.
			local ends = (a.nmask ~= a.mask or a.njoin ~= a.join) and UI.LookJoins(a.h)
			a.join = a.njoin
			if ends or abs(grow - a.grow) > Meet.GREW or grand ~= a.grand then
				a.grow, a.grand = grow, grand
				if not owed[a.h] then
					owed[a.h] = true
					refit[#refit + 1] = a.h
				end
			end
			local cuts, cut = false, false   -- cuts: they changed. cut: there are any.
			for _, key in ipairs(Meet.SIDES) do
				local now, was = a.ncut[key], a.cut[key]
				if not SameCuts(now, was) then
					cuts = true
					for x = #was, 1, -1 do was[x] = nil end
					for x = 1, #now do was[x] = now[x] end
				end
				cut = cut or #was > 0
			end
			Bridge(a)
			if cuts or a.nmask ~= a.mask or a.nlift ~= a.lift or a.ndrop ~= a.drop or a.nover ~= a.over then
				a.mask, a.lift, a.drop, a.over = a.nmask, a.nlift, a.ndrop, a.nover
				Place(a)
			elseif cut and a.look == a.h.look then
				-- The masks are anchored to UIParent, so they have to follow a piece that moved.
				local sides = UI.LookSides(a.h)
				if sides then Cut(a, sides) end
			end
		end
	end
	if not W.deferRefit then Refit(began) end
end

Watch = Shy.Clocked("look: joined corners watched", function()
	W.waiting = false
	if not Held() then Look() end
	if GetTime() < W.settle then
		W.waiting = true
		C_Timer.After(Meet.WATCH, Watch)
	end
end)

function Meet.Fitted(h)
	local s = state[h]
	if s == nil then
		s = false
		if Takes(h) then
			s = { h = h, win = h.owner.shyWindow == true, on = false, framed = false, mask = 0, join = 0, lift = 0, drop = 0, over = 0, grow = 1, grand = false,
				l = 0, b = 0, r = 0, t = 0, cut = { T = {}, B = {}, L = {}, R = {} }, ncut = { T = {}, B = {}, L = {}, R = {} }, ngap = {},
				still = false, shape = #list + 1, was = { on = false, l = 0, b = 0, r = 0, t = 0 },
				-- Set later. Created here, so the table doesn't grow when the piece is first dragged.
				up = false, away = false, masks = false, clips = false, under = false, nl = 0, nb = 0, nr = 0, nt = 0,
				nmask = 0, njoin = 0, nlift = 0, ndrop = 0, nover = 0, ngrow = 1 }
			list[#list + 1] = s
			Hooked(h.owner)
		end
		state[h] = s
	end
	if not s then return end
	if s.look ~= h.look then
		Place(s)
		-- Nothing moved, so Look wouldn't call this for the new look.
		Bridge(s)
	end
	if W.fitting then return end
	Meet.Soon()
end

-- The new regions are dropped, lifted or cut at the next Fitted.
function Meet.Made(h)
	local s = state[h]
	if s then s.look = nil end
end

function Meet.Edge()
	local db = Shy.core.db
	return db ~= nil and db.edgeArt == true
end

function Meet.SetEdge(on)
	local db = Shy.core.db
	if not db then return end
	db.edgeArt = on == true
	Meet.Again()
end

function Meet.Again()
	W.again = true
	Meet.Soon()
end

function Meet.Of(h)
	local s = state[h]
	return s and s.mask or 0
end

function Meet.Joined(h)
	local s = state[h]
	return s and s.join or 0
end

function Meet.Lifted(h)
	local s = state[h]
	return s and s.lift or 0
end

function Meet.Dropped(h)
	local s = state[h]
	return s and s.drop or 0
end

function Meet.Cuts(h, side)
	local s = state[h]
	if not s then return end
	return unpack(s.cut[side])
end

function Meet.Reach(h, side)
	local s = state[h]
	if not s then return side, false end
	return side * s.grow, s.grand
end

function Meet.Report()
	local out, n = {}, #list
	local function Name(s)
		local owner = s.h.owner
		local name = owner.GetName and owner:GetName()
		return (type(name) == "string" and name) or owner.shyName or s.h.title or tostring(owner):gsub("table: ", "")
	end
	local function Bits(bits, names)
		local t = {}
		for _, key in ipairs(names) do
			local k = Meet.SIDE[key] or Meet.BIT[key]
			if Has(bits, k) then t[#t + 1] = key end
		end
		return #t > 0 and table.concat(t, " ") or "none"
	end
	for i = 1, n do
		local a = list[i]
		if a.on then
			out[#out + 1] = ("%s  [%.0f %.0f %.0f %.0f]%s  off: %s  corners: %s  sized x%.2f%s%s"):format(Name(a), a.l, a.b, a.r, a.t,
				a.framed and "" or " (no frame)", Bits(a.drop, Meet.SIDES), Bits(a.mask, Meet.ORDER), a.grow,
				a.h.mini and " mini" or "", a.grand and " (the shape's make)" or "")
			for _, key in ipairs(Meet.SIDES) do
				local cut = a.cut[key]
				if #cut > 0 then
					local t = {}
					for k = 1, #cut do t[k] = ("%.0f"):format(cut[k]) end
					out[#out + 1] = "    cut " .. key .. ": " .. table.concat(t, " ")
				end
			end
			for j = 1, n do
				local b = list[j]
				if j ~= i and b.on and b.win == a.win then
					local x1, x2, x3, x4, how, _, side = Against(a, b, Meet.TOL)
					if how then
						local lo, hi = Span(a, b, how)
						out[#out + 1] = ("    against %s on %s, %.0f to %.0f%s"):format(Name(b), Bits(side, Meet.SIDES), lo, hi,
							((how == 1 and ((x1 and x3) or (x2 and x4))) or (how == 2 and ((x1 and x2) or (x3 and x4)))) and " (whole)" or "")
					end
				end
			end
		end
	end
	return table.concat(out, "\n")
end

for _, event in ipairs({ "SHY_HUD_MOVING", "SHY_HUD_MOVED", "SHY_HUD_SIZING", "SHY_HUD_RESIZED", "SHY_HUD_SCALED",
	"SHY_HUD_FOLDED", "SHY_HUD_TURNED", "SHY_HUD_LAYOUT", "SHY_HUD_RELAID", "SHY_HUD_PLACES", "SHY_CONSOLE", "SHY_WINGS",
	"SHY_COCKPIT", "SHY_FRAMES_FIT" }) do
	Shy:On(event, Meet.Soon)
end
-- Pieces may fade when combat starts or ends, which can hide them.
local told = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED",
	"DISPLAY_SIZE_CHANGED" }) do
	told:RegisterEvent(event)
end
told:SetScript("OnEvent", Meet.Soon)
