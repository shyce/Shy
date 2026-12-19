-- Shy.UI.Meet: pieces that stand against each other wear one outline.
--
-- A look's corner accents (its kind's `corners`; the forged make's brackets) stand at the four corners of the box round
-- the whole shape alone (Outer): every step where the outline turns, in or out, keeps its border and no accent. A
-- corner of a piece that lies along the side of another piece, edge on edge or a seam apart, wears none either: the
-- action bars' three housings in a row keep four corners between them, and a wing put away gives its neighbour's back.
--
-- Only a piece that wears the frame carries the outline on. One that wears none of it (a bar too slim for the look,
-- h.noCorners; a piece with no brackets) takes no corner from the piece it hangs under: the outline turns there.
--
-- Every housing on screen takes part while it is in sight, and every window of ours. Never a nameplate's, a hover's
-- or a row's, nor a plate that is part of a window. Two pieces are one shape where a side of one runs along a side of
-- the other; a piece inside another, or over it, is not. A window is one shape with windows alone: it stands over the
-- pieces of the screen, and one lined up with its edge by chance would cut its work.
--
-- A corner left standing is sized for the shape: where a side runs on flush into the next piece's, a look that sizes
-- its corners by the piece is told the longer run (Meet.Reach), so a row of bars one over the other wears the corners
-- a housing as tall as both would. And it is drawn over the piece that comes near it, which would cut it.
--
-- A join wears no border down its middle (a look kind's `sides`): pieces joined read as one shape, outlined round
-- the outside alone. A side that lies whole along other pieces leaves its own off. A side another piece runs along
-- only in part is cut there and keeps the rest: the stretch past a shorter piece's end is outline, and wears it.
-- The cut is a mask on the side's regions (Meet.CUT: clear on the stretch, white past it), so any look's work along a
-- side is cut the same way, whatever it lays there.
--
-- A corner on the screen's edge (Meet.EDGE near it) wears no accent either: it would hang past the screen or over
-- what runs along the edge, the info bar at the foot. Its border stays. "Art on the edge" (core.db.edgeArt) gives
-- the accent back.
--
-- A housing whose look record says `alone` joins nothing: it keeps its whole outline wherever it stands (a docked
-- group whose pieces wear housings of their own). Whoever sets it calls Meet.Again().
--
-- Looked at only when told something may have moved: a housing fitted or dressed, shown or put away, a piece let go
-- of, the console laid again, a fight begun or ended, the screen sized. A piece in hand is followed every frame. What
-- a word sets moving with no word of its own (a glide, a fade) is found by a look every WATCH seconds for SETTLE
-- seconds after it; then nothing is read until the next word. A look reads one rect a housing. Only the pieces that
-- moved are worked out again, with those they stand or stood against and the whole shape each of those was in.
--
--   UI.Meet.Soon()                  look again next frame (whoever moves a housing without sizing it may say so)
--   UI.Meet.Of(h) -> bits           a housing's corners that wear no accent: TL 1, TR 2, BL 4, BR 8
--   UI.Meet.Lifted(h) -> bits       its corners drawn over a piece beside them
--   UI.Meet.Dropped(h) -> bits      its sides that wear no border, a join: T 1, B 2, L 4, R 8
--   UI.Meet.Cuts(h, side) -> lo, hi, ...   the stretches of a side ("T", "B", "L", "R") cut for a join, UIParent
--                                   units along it (left to right, foot to top); nothing for a side not cut
--   UI.Meet.Reach(h, side) -> side, grand
--                                   the side a look sizes h's corners by, given its own shorter one; grand: a mini
--                                   whose shape holds a piece that is none (its corners are that piece's make)
--   UI.Meet.Fitted(h)               the look kit's own: a housing was fitted or dressed
--   UI.Meet.Edge() -> on            whether corners on the screen's edge wear their accents
--   UI.Meet.SetEdge(on)             switches that, at once (the Settings row's own: core.db.edgeArt)
--   UI.Meet.Again()                 look again at once, though nothing moved (a setting changed)
--   UI.Meet.Home(region, to)        a look moves its region onto `to`: kept there, or where it goes back to
--
-- A corner's or a side's regions are not hidden. Left off, they go onto a frame of the housing's that is never
-- shown; lifted, onto one that stands over the piece beside them; and back onto the one they stood on, so a look
-- shows and hides them as it always did. A cut is a mask added to them, taken off again when the join goes.

local Shy = Shy
local UI = Shy.UI
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

local Meet = {
	TOL = 6,        -- how near two sides stand to be one, UIParent units: a seam (4) and the rounding either side
	NEAR = 32,      -- a piece this near a corner left standing would cut its accent: the corner is drawn over it
	OVER = 20,      -- ... this many frame levels over that piece: over what it holds
	EDGE = 24,      -- a piece this near the screen's edge stands on it: its art there would hang past the screen
	WATCH = 0.5,    -- seconds between looks after a word, at what it set moving with no word of its own
	SETTLE = 1.5,   -- ... for this long after the last word
	FITS = 8,       -- pieces laid again for their run in one frame at most; the rest in the next
	SEEN = 0.05,    -- a piece fainter than this isn't there
	REST = 6,       -- while a piece is in hand, one standing still is read every this many frames
	PACE = 0.03,    -- minimum interval between corner scans while actively sweeping a piece in hand
	SAME = 0.05,    -- a side that moved less than this hasn't moved
	GREW = 0.02,    -- a shape's run that changed less than this share hasn't changed
	-- A cut's mask: art clear all over, laid on the stretch cut and REACH units out and in across the side, past what
	-- a look stands out of its edges. Its wrap is clamped to white: past its rect the side is whole.
	-- MOST: the masks the game lets a texture wear.
	CUT = { REACH = 64, FILE = Shy.MEDIA .. "JoinCut", WRAP = "CLAMPTOWHITE", MOST = 3 },
	BIT = { TL = 1, TR = 2, BL = 4, BR = 8 },
	ORDER = { "TL", "TR", "BL", "BR" },
	SIDE = { T = 1, B = 2, L = 4, R = 8 },
	SIDES = { "T", "B", "L", "R" },
	STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" },
	RANK = {},      -- a strata's name -> its place in STRATA
	LEVELS = 100000,
}
for i, name in ipairs(Meet.STRATA) do Meet.RANK[name] = i end
UI.Meet = Meet

local NONE = {}
local state = setmetatable({}, { __mode = "k" })    -- housing -> its entry; false: it takes no part
local hooked = setmetatable({}, { __mode = "k" })   -- owner -> true once its showing and hiding is heard
local homes = setmetatable({}, { __mode = "k" })    -- a region put away or lifted -> the frame it stood on
-- The entries: { h, on, framed, l, b, r, t, mask, lift, drop, cut, over, grow, grand, look, away, up, masks, shape,
-- was }. shape: the index of the shape it was last worked out in; was: where it stood before it last moved.
local list = {}
-- A look's scratch: the rows and columns of pieces whose sides run on flush (index -> the one it is joined to), and
-- by a row's or a column's first piece how far it reaches. W.shape: the
-- pieces joined any way at all, one shape; W.shapeSide by its first piece: the longest run a piece in it that is no
-- mini sizes its corners by (none: it holds none).
-- W.edge: the screen's width and height while corners on its edge wear no art (W.screen holds them); W.again: look
-- again though nothing moved.
-- W.moved: the pieces that moved, by index; W.near: index -> true for those worked out again; W.hit: the shapes they
-- were in. W.refit: housings owed a fit for their run (W.owed: by housing), served FITS a frame. W.asked: look next
-- frame; W.settle: looks after a word go on till then; W.fitting: our own fits, which tell nothing. W.pass: which
-- reading this is; W.clipAt: where each clipping frame stood in it.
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
-- A look next frame, once however often it is asked for.
local Asked = Shy.Clocked("look: joined corners", function()
	W.asked = false
	W.deferRefit = Held() and W.going
	Look()
	W.deferRefit = false
end)
-- Follows a piece in hand: skips Look while the cursor rests still, runs immediately on the first step
-- after a rest so riders update at once, and paces continuous sweeps (deferring heavy LookFit corner
-- resizes until the hand pauses or releases).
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

local function Takes(h)
	if h.told or h.tip or h.row then return false end
	return not h.solid or h.owner.shyWindow == true
end

-- (A frame of the game's that is protected is never hooked: the watch finds it.)
local function Hooked(owner)
	if hooked[owner] or not (owner.HookScript and owner.HasScript and owner:HasScript("OnShow")) then return end
	if (owner.IsProtected and owner:IsProtected()) or (Shy.IsScriptless and Shy.IsScriptless(owner)) then return end
	hooked[owner] = true
	owner:HookScript("OnShow", Meet.Soon)
	owner:HookScript("OnHide", Meet.Soon)
end

-- The frame a housing's joined corners wait on: never shown.
local function Away(s)
	local away = s.away
	if not away then
		away = CreateFrame("Frame", nil, s.h.owner)
		away:Hide()
		s.away = away
	end
	return away
end

-- Where a frame stands among all frames: its strata, then its level.
local function Rank(frame)
	return (Meet.RANK[frame:GetFrameStrata()] or 2) * Meet.LEVELS + frame:GetFrameLevel()
end

-- The frame a housing's lifted corners stand on: over the piece beside them (s.over, its rank), never under the
-- frame they stood on.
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

-- A region onto `to`, or with none back onto the frame it stood on.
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

-- A look moving one of its regions onto another frame of its own (its garland raised over the piece): while the
-- region is left off or lifted, that frame is where it goes back to; else it goes there now.
function Meet.Home(region, to)
	if homes[region] then
		homes[region] = to
	elseif region:GetParent() ~= to then
		region:SetParent(to)
	end
end

-- Whether bit k is in bits.
local function Has(bits, k)
	return floor(bits / k) % 2 == 1
end

-- Each of `parts` (by key: its regions, by name on the housing or themselves) onto the frame its key is given: left
-- off (`off`), lifted (`high`), or neither, where it stood.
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

-- A cut's mask on `frame` (the one a side's regions stand on), made the first time: the n-th of side `key`.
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

-- A cut's mask laid on the stretch from lo to hi along side `key` (UIParent units), REACH out and in across the side.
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

-- The cuts of the look worn now on its sides' regions: each region wears a mask for each stretch cut from its side,
-- and none other (s.cut, by side; a side left off wears none). region.shyCuts: the masks it wears.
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
						-- (The side's regions on one frame share its masks: each laid once.)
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
				-- (A texture takes MOST masks at most, its look's own counted: a stretch past that stays uncut.)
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

-- The corners and sides of the look worn now, each on its frame, away or lifted, and its sides cut. (Another look's
-- stay as they were left: they are put right as that look is worn again.)
local function Place(s)
	local h = s.h
	s.look = h.look
	local corners, sides = UI.LookCorners(h), UI.LookSides(h)
	if not (corners or sides) then return end
	local up = s.lift > 0 and Up(s) or nil
	if corners then Lay(s, corners, Meet.ORDER, Meet.BIT, s.mask, s.lift, up) end
	if sides then
		-- (Cut once each stands on its own frame again: a mask is that frame's.)
		Lay(s, sides, Meet.SIDES, Meet.SIDE, s.drop, 0, nil)
		Cut(s, sides)
	end
end

-- The frames a piece is seen through: each one it stands in that clips what it holds (a scrolled page, a card's
-- scene). Found once, and again when it stands in another frame.
local function Clips(s, owner)
	local parent = owner:GetParent()
	if s.clips and s.under == parent then return s.clips end
	-- (Most pieces stand in none: they share one empty list.)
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

-- Where a clipping frame stands, read once a look however many pieces stand in it: left, bottom, right, top (UIParent
-- units). false: it has no place, and shows nothing; nil: it can't be read now.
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

-- Where a housing's plate stands, into s.nl, s.nb, s.nr, s.nt (UIParent units): the part of it that is seen, where a
-- frame it stands in clips it. true: read; false: not in sight; nil: it can't be read now, and stands as it last did.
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
	return s.nr > s.nl and s.nt > s.nb
end

-- Which corners of a lie along a side of b: top left, top right, foot left, foot right. Then how they stand: 1 side
-- by side, 2 one over the other, nil neither; whether a side of each runs on flush into the other's; a's side that
-- faces b (Meet.SIDE); and whether b's side reaches no further than a's (a's side whole along b's is both its corners).
local function Against(a, b, tol)
	local right, over = b.l - a.r, b.b - a.t        -- how far b stands off a's right side, and off its top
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

-- Where a's side facing b runs along b's: from lo to hi along it (UIParent units). how: 1 side by side, 2 one over the
-- other.
local function Span(a, b, how)
	if how == 1 then return max(a.b, b.b), min(a.t, b.t) end
	return max(a.l, b.l), min(a.r, b.r)
end

-- A side's stretches run along (a flat list, lo and hi in turn) sorted and merged where they touch, into `out`. A
-- stretch reaching one of the side's ends runs on past it: the corner's work there goes with it. true: they cover
-- the whole side.
local function Merge(spans, from, to, tol, out)
	for k = #out, 1, -1 do out[k] = nil end
	local n = #spans / 2
	for x = 2, n do   -- (a few at most: sorted in place by where they start)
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

-- Whether two lists of stretches are the same, to a hair.
local function SameCuts(x, y)
	if #x ~= #y then return false end
	for k = 1, #x do
		if abs(x[k] - y[k]) > Meet.SAME then return false end
	end
	return true
end

-- A piece's rank, read once a look.
local function Ranked(b)
	local rank = b.rank
	if not rank then
		rank = Rank(b.h.over or b.h.owner)
		b.rank = rank
	end
	return rank
end

-- Whether b comes within `near` of a point.
local function Close(x, y, b, near)
	return max(b.l - x, x - b.r, b.b - y, y - b.t) <= near
end

-- The first piece of the row or column piece i is in.
local function First(of, i)
	while of[i] ~= i do
		of[i] = of[of[i]]
		i = of[i]
	end
	return i
end

-- A piece's corners that lie along another's side (mask), those left standing that a piece comes near (lift), its
-- sides left off (drop) and the stretches cut from the others (cut), the rank of the highest piece its lifted parts are
-- drawn over, and the rows and columns its sides run on in.
local function Sides(i, n, tol, near)
	local a = list[i]
	local tl, tr, bl, br = false, false, false, false
	local n1, n2, n3, n4 = false, false, false, false
	local drop, over = 0, 0   -- (over: the highest of the pieces near a corner)
	local spans = W.spans     -- a side's bit -> the stretches of it other pieces run along
	local gaps = a.ngap       -- a side's bit -> how far the pieces along it stand off it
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
					-- (Joined once, from the first of the two. Both are always worked out together: Look.)
					if j > i and W.near[j] then
						if flush then
							local of = how == 1 and W.row or W.col
							of[First(of, j)] = First(of, i)
						end
						W.shape[First(W.shape, j)] = First(W.shape, i)
					end
					-- (a's side lies whole along b's where both its corners there do: left off. Else the stretch b
					-- runs along is cut from it.)
					local whole
					if how == 1 then whole = (x1 and x3) or (x2 and x4) else whole = (x1 and x2) or (x3 and x4) end
					if whole then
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
	-- (Joined corners size the rest by the row they make: Grown. One left off on the screen's edge doesn't.)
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
	-- (Stretches that together run along the whole side leave it off too.)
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

-- A corner of a piece that is no corner of the box round its whole shape wears no accent: a step where the outline
-- turns in, or a corner between two pieces, keeps its border alone. A piece alone is its own shape: it keeps all four.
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

-- Where a look's sides are left off or cut for a join, its face reaches over the gap to the middle of it, and the
-- piece beside reaches back: joined pieces stand on one ground, with no strip of the world between. (Off the
-- screen's edge alone, or in a look whose border is one piece, it keeps to its own edge.)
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

-- How much longer than the piece's own shorter side the run its corners are sized by is. Along a side that keeps
-- both its corners that is the piece's own; else as far as its row or column runs on.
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

-- Whether a and b stand side on side or one over the other (Against's test alone).
local function Touches(a, b, tol)
	local across, down = max(b.l - a.r, a.l - b.r), max(b.b - a.t, a.b - b.t)
	return (abs(across) <= tol and down < -tol) or (abs(down) <= tol and across < -tol)
end

-- Where each piece stands now, and which moved (into W.moved, their count returned). all: every piece counts as moved.
-- follows: a piece in hand is followed. One that stood still at its last reading is read again every REST looks.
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
		-- (Whether it wears the frame: its look has corners to give, and gives this piece some.)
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

-- The pieces to work out again (W.near): those that moved, those they stand or stood against, and every piece of the
-- shapes all those were in. A pair that neither moved stands as it stood, so nothing outside them can change.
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

-- Housings owed a fit for the run they have now, FITS at most and within BUDGET ms each frame (a look that
-- sizes its corners by the piece lays them again). Our own fits tell Meet nothing.
Meet.BUDGET = 3
local More = Shy.Clocked("look: joined corners", function()
	W.more = false
	Refit()
end)
function Refit(began)
	local refit, owed = W.refit, W.owed
	local count = #refit
	if count == 0 then return end
	local start = began or debugprofilestop()
	local limit = min(count, Meet.FITS)
	local served = 0
	W.fitting = true
	for i = 1, limit do
		if (began or served > 0) and debugprofilestop() - start >= Meet.BUDGET then break end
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

function Look(follows)
	local n = #list
	if n == 0 then return end
	local began = debugprofilestop()
	local same = Meet.SAME
	-- (A setting changed, or the screen's edge moved with its size: every piece is worked out again.)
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
	-- How far each row and column reaches.
	for i = 1, n do
		local a = list[i]
		if near[i] and a.framed then
			local row, col = First(W.row, i), First(W.col, i)
			W.left[row], W.right[row] = min(W.left[row] or a.l, a.l), max(W.right[row] or a.r, a.r)
			W.foot[col], W.top[col] = min(W.foot[col] or a.b, a.b), max(W.top[col] or a.t, a.t)
		end
	end
	-- The run a shape's full pieces size their corners by, the longest (by its first piece). And the box round the
	-- whole shape: its corner accents stand at that box's corners alone (Outer).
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
			local grow, grand = 1, false
			if a.framed then
				grow = a.ngrow
				-- (Every piece of a shape wears corners as big as its biggest piece's: one shape, one make. A mini in it
				-- wears that piece's kind of corner too.)
				local full = side[a.shape]
				grand = a.h.mini == true and full ~= false and full ~= nil
				if full then grow = max(grow, full / max(1, min(a.r - a.l, a.t - a.b))) end
				Outer(a, tol)
			end
			if abs(grow - a.grow) > Meet.GREW or grand ~= a.grand then
				a.grow, a.grand = grow, grand
				if not owed[a.h] then
					owed[a.h] = true
					refit[#refit + 1] = a.h
				end
			end
			local cuts, cut = false, false   -- (cuts: they changed; cut: it has some)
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
				-- (Something moved: a cut's mask follows the piece.)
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
			s = { h = h, win = h.owner.shyWindow == true, on = false, framed = false, mask = 0, lift = 0, drop = 0, over = 0, grow = 1, grand = false,
				l = 0, b = 0, r = 0, t = 0, cut = { T = {}, B = {}, L = {}, R = {} }, ncut = { T = {}, B = {}, L = {}, R = {} }, ngap = {},
				still = false, shape = #list + 1, was = { on = false, l = 0, b = 0, r = 0, t = 0 } }
			list[#list + 1] = s
			Hooked(h.owner)
		end
		state[h] = s
	end
	if not s then return end
	if s.look ~= h.look then
		Place(s)
		-- (Another look reaches over a join its own way, or keeps to its edge: nothing moved to say so.)
		Bridge(s)
	end
	-- (Laid again for its run by a look of ours: nothing of it moved.)
	if W.fitting then return end
	Meet.Soon()
end

-- Regions the look made late on h (UI.LookMade): placed with the rest at its next fit.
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

-- (For finding faults: every piece in sight, where it stands, what it leaves off and cuts, and what stands against
-- it. Lines of text.)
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
-- (A fight begun or ended fades pieces; a loading screen and a new screen size move them.)
local told = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED",
	"DISPLAY_SIZE_CHANGED" }) do
	told:RegisterEvent(event)
end
told:SetScript("OnEvent", Meet.Soon)
