-- Shy.Layers: which frame is in front of which. The one place that sets the strata and level of our frames.
--
-- Each HUD piece is a "unit", which owns a range of frame levels. The unit's "members" are frames kept at a fixed
-- offset inside that range, and their children move with them. So no part of one piece shows through another. Raising
-- a unit moves it to the range on top; the others stay.
--
-- L.BANDS, from back to front:
--   floor     below the game's bars: screen-wide backgrounds and bar housings. Not ordered.
--   screen    every HUD piece and the chat windows. The one clicked last is on top.
--   (hand)    the top levels of `screen`, for pieces being dragged: above other pieces, below windows
--   window    our windows and the game's. The one opened or clicked last is on top; the game orders these.
--   toast, dialog, menu, tip   above all that
--
-- Where a function takes x, it can be a unit, a unit's frame or anything inside it, or a HUD box.
--   L.Piece(root, opts) -> unit   make root a unit, or return the one it already is. root nil: only members, added
--                                 with unit:Keep.
--       id            the name its order is saved under
--       order         where it starts until it's first raised (default 50, lower is further back)
--       span          the least levels to reserve (default L.SLOT)
--       raiseOnPress  false: a click doesn't raise it, a drag still does
--       hit           what counts as a click on it: a region (default root), or function(unit) -> whether the mouse is
--                     on it
--       through       true: also raise it when the click went through to the world, as on a chat window
--       hold          true: never move it in combat, even if no member is protected (yet)
--       and Keep's opts for root. Without `strata`, a root on another strata than the band's keeps it and is left out
--       of the order ("apart").
--   unit:Keep(frame, at, opts)    make a frame a member, `at` levels into the range. Takes it from another unit.
--       fixed         keep its level and strata fixed, so its parent can't move it
--       theirs        it's a game frame: remember its level, strata and toplevel, and give them back in unit:Forget
--       top           with theirs: the frame is toplevel (raised by a click), even if IsToplevel can't say so
--       strata        true: change the frame's strata to the band's
--       after         function(frame, level), called after its level changed
--       back          function(frame), used to give a game frame back in place of restoring what it had
--   unit:Forget(frame)            stop keeping a member
--   unit:Named(id)                change its id
--   unit:Level(at)                the frame level `at` into its range now
--   unit:Free()                   end the unit and give every game frame back
--   L.Follow(cover, target, over) keep a frame `over` levels above target, whichever unit target is in. For frames
--                                 that lie on a piece without being its child, such as a secure button.
--   L.Unfollow(cover)
--   L.Join(x, lead, over)         raise and drag x together with lead. over: also keep x above it. lead nil: separate.
--   L.Raise(x)                    put it on top of its band. Returns false if nothing changed.
--   L.Bring(x)                    show it above all other pieces for now, without changing the order
--   L.Back(x)                     undo L.Bring
--   L.Carry(x, riders)            a drag started: lift x and the list of pieces that move with it
--   L.Land(x)                     the drag ended: put them on top of the band
--   L.Again(x)                    set its levels again, after something else changed them
--   L.Window(box, band)           a window. It's raised when shown and when clicked. band: "window" (default) or
--                                 "dialog". If its owner changes its strata later, it's raised there.
--   L.Put(frame, band, at)        put any other frame on a band, at level `at`
--   L.Of(x) -> unit or nil
--   L.Above(a, b)                 whether a's unit is above b's. nil: one of them isn't in a unit
--   L.Knows(id)                   whether the saved order has that id
--   L.Settle()                    do the pending work now, not next frame
-- Bus: SHY_LAYERS(unit) when the order changed.
--
-- The order of pieces is saved in the core's `layers` at logout. A freed unit's place is kept for the next one with
-- the same id. Windows aren't saved.
--
-- In combat, a unit with a protected member moves as a whole or not at all, so its frames keep their order. What was
-- asked for happens after combat. A game frame's strata is never changed in combat.
-- In Edit Mode, HUD sets the levels of the picked piece itself; its unit catches up when another one is picked.
--
-- Fields of a unit:
--   base, span      the first level and the size of its range
--   held            its first level while dragged or brought up; it replaces base
--   rank, start     its place in the order, and the one it has until it's first raised
--   owed            its levels are out of date: combat or Edit Mode was in the way
--   lead, led       the unit it's joined to, and how many are joined to it
--   covers          the L.Follow frames above its members

local Shy = Shy
local max, min, sort = math.max, math.min, table.sort

local L = {
	SLOT = 64,       -- the least levels a unit gets
	PAD = 4,         -- levels left free above a unit's highest frame
	REACH = 500,     -- a child further than this above its parent has a fixed level and isn't counted
	DEPTH = 16,      -- how many parents to check for a frame's unit
	ORDER = 50,
	MOST = 10000,    -- the highest level a frame can have
	-- What SetFrameStrata does to children in this client. "follow": they all change with it, so frames placed by L.Put
	-- must be put back. "keep": a child whose strata was set keeps it, so the children have to be moved too.
	CHILDREN = "follow",
	BANDS = {
		floor = { strata = "LOW" },
		-- Ranges are handed out from floor up to ceil. hand to roof is for pieces being dragged.
		-- The floor is above the levels the game fixes in its XML: tracked buff bars go up to 520, button text is 500.
		screen = { strata = "MEDIUM", floor = 600, ceil = 6000, hand = 6000, roof = 6499 },
		-- sill: the level of an empty frame that makes the game's Raise() land above every HUD piece.
		-- ceil: once a window gets past it, our windows are numbered from the floor again.
		window = { strata = "MEDIUM", sill = 6499, floor = 6500, ceil = 9000 },
		toast = { strata = "HIGH", level = 2 },
		dialog = { strata = "DIALOG" },
		menu = { strata = "FULLSCREEN_DIALOG" },
		tip = { strata = "TOOLTIP" },
	},
}
Shy.Layers = L

local screen = L.BANDS.screen
screen.units, screen.top, screen.handTop, screen.dirty = {}, screen.floor, screen.hand, false

local Unit = {}
Unit.__index = Unit

local byFrame = setmetatable({}, { __mode = "k" })   -- member or cover -> its unit
local follows = setmetatable({}, { __mode = "k" })   -- cover -> { cover, target, over, unit }
local had = setmetatable({}, { __mode = "k" })       -- game frame -> what it had: { level, over, strata, top, back }
local backs = setmetatable({}, { __mode = "k" })     -- the same, for frames to give back after combat
local stood = setmetatable({}, { __mode = "k" })     -- frame -> { band, at }, from L.Put
local wins = setmetatable({}, { __mode = "k" })      -- window -> its band
local waiting = setmetatable({}, { __mode = "k" })   -- frames and windows to do after combat
local S = { group = {}, hand = {} }                  -- lists reused between calls
local touch, made = 0, 0                             -- the last rank given out; how many units were made
-- asked: Settle is scheduled. late: something waits for the end of combat. awake: the events are registered.
local asked, late, awake = false, false, false
local saved        -- id -> its rank in the saved order. nil until it's read
local picked       -- the unit of the piece picked in Edit Mode
local sill
local watch = CreateFrame("Frame")
local Settle, Stand

local function Arranging()
	local HUD = Shy.HUD
	return HUD ~= nil and HUD.IsUnlocked ~= nil and HUD.IsUnlocked() == true
end

local function Ask()
	if asked then return end
	asked = true
	C_Timer.After(0, Settle)
end

local function LevelOf(frame)
	local level = frame:GetFrameLevel()
	if issecretvalue(level) then return nil end
	return level
end

local function SetLevel(frame, level, fixed)
	if LevelOf(frame) == level then return false end
	if fixed then frame:SetFixedFrameLevel(false) end
	frame:SetFrameLevel(level)
	if fixed then frame:SetFixedFrameLevel(true) end
	return true
end

local function Within(frame, from)
	local n = 0
	while frame and n < L.DEPTH do
		if frame == from then return true end
		frame, n = frame:GetParent(), n + 1
	end
	return false
end

---------------------------------------------------------------------------
-- Levels, strata and raising
---------------------------------------------------------------------------

-- The highest level among a frame and everything inside it, or nil if it's secret.
function L.Deep(frame)
	local ask = frame.GetHighestFrameLevel
	if not ask then return nil end
	local top = ask(frame, true)
	if type(top) ~= "number" or issecretvalue(top) then return nil end
	return top
end

-- The highest of `top` and the levels of the given children, except `skip` and those that can't be read (Shy.CanReach).
-- nil: one of them is secret.
local function Without(skip, top, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if child ~= skip and Shy.CanReach(child) then
			local deep = L.Deep(child)
			if not deep then return nil end
			if deep > top then top = deep end
		end
	end
	return top
end

-- How far a frame's children reach above the frame's level. nil: secret, or a child with a fixed level is over L.REACH
-- away. The game's Edit Mode outline (frame.Selection) is about 1000 levels up and isn't counted.
local function Reach(frame)
	local level = LevelOf(frame)
	if not level then return nil end
	local top
	local outline = frame.Selection
	if type(outline) == "table" and outline.GetFrameLevel then
		top = Without(outline, level, frame:GetChildren())
	else
		top = L.Deep(frame)
	end
	if not top then return nil end
	local reach = top - level
	if reach < 0 or reach > L.REACH then return nil end
	return reach
end

local function Down(was, strata, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		-- Skip aura buttons while auras are secret: method calls on them error then (Shy.Sealed).
		if not (child:IsForbidden() or Shy.Sealed(child)) then
			local own = child:GetFrameStrata()
			if not issecretvalue(own) and own == was and not stood[child] then child:SetFrameStrata(strata) end
			Down(was, strata, child:GetChildren())
		end
	end
end

-- Sets a frame's strata if it's different. Returns whether it changed.
function L.Stratum(frame, strata, fixed)
	local was = frame:GetFrameStrata()
	if issecretvalue(was) or was == strata then return false end
	if fixed then frame:SetFixedFrameStrata(false) end
	frame:SetFrameStrata(strata)
	if fixed then frame:SetFixedFrameStrata(true) end
	if L.CHILDREN == "follow" then
		for region, p in pairs(stood) do
			if region ~= frame and Within(region, frame) then Stand(region, p) end
		end
	else
		Down(was, strata, frame:GetChildren())
	end
	return true
end

-- An empty frame above every HUD piece. frame:Raise() goes above the highest frame on its strata, so anything the
-- game raises lands above this one.
function L.Sill()
	if sill then return sill end
	local W = L.BANDS.window
	sill = CreateFrame("Frame", nil, UIParent)
	sill:SetSize(1, 1)
	sill:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
	sill:EnableMouse(false)
	sill:SetFrameStrata(W.strata)
	sill:SetFrameLevel(W.sill)
	return sill
end

local function Seen(frame)
	local shown = frame:IsShown()
	return not issecretvalue(shown) and shown == true
end

-- False for a window whose owner changed its strata, such as a maximized one.
local function OnBand(frame, band)
	local strata = frame:GetFrameStrata()
	return not issecretvalue(strata) and strata == band.strata
end

-- The first level above our visible windows on a band, not counting `but`.
local function Clear(band, but)
	local level = band.floor
	for win, of in pairs(wins) do
		if of == band and win ~= but and Seen(win) and OnBand(win, band) then
			local at = LevelOf(win)
			if at then level = max(level, at + (Reach(win) or 0) + 1) end
		end
	end
	return min(level, L.MOST)
end

local function Under(a, b)
	return (LevelOf(a) or 0) < (LevelOf(b) or 0)
end

-- Numbers our visible windows from the band's floor again, in their current order. Not in combat, where a protected
-- one couldn't move and would end up among the others.
local function Ebb(band)
	if InCombatLockdown() then return false end
	local list, n = S.group, 0
	for i = #list, 1, -1 do list[i] = nil end
	for win, of in pairs(wins) do
		if of == band and Seen(win) and OnBand(win, band) then
			n = n + 1
			list[n] = win
		end
	end
	sort(list, Under)
	local level = band.floor
	for i = 1, n do
		local win = list[i]
		local reach = Reach(win)
		SetLevel(win, level)
		level = level + (reach or L.SLOT) + 1
	end
	return true
end

-- Raise() only moves toplevel frames in this client, so toplevel is set again if something cleared it.
local function Raised(frame)
	local top = frame:IsToplevel()
	if not issecretvalue(top) and top ~= true then frame:SetToplevel(true) end
	frame:Raise()
end

-- Raises a frame above our visible windows. Returns its new level, or nil if it's secret.
local function Up(frame, band)
	Raised(frame)
	local level = LevelOf(frame)
	if not level then return nil end
	local least = Clear(band, frame)
	if level < least then
		level = least
		frame:SetFrameLevel(level)
	end
	return level
end

-- Raises a window above the others on its strata. A protected one waits for the end of combat (returns false). Every
-- raise goes a little higher, so past band.ceil our windows are numbered from the floor again.
function L.Lift(frame)
	if InCombatLockdown() and frame:IsProtected() then
		waiting[frame], late = true, true
		return false
	end
	local band = wins[frame] or L.BANDS.window
	if not band.floor or not OnBand(frame, band) then
		Raised(frame)
		return true
	end
	local level = Up(frame, band)
	if level and level > band.ceil and Ebb(band) then Up(frame, band) end
	return true
end

---------------------------------------------------------------------------
-- A unit's frames
---------------------------------------------------------------------------

-- Prepares a member before its level is set for the first time. `e` is an entry of unit.members. For a game frame it
-- remembers what the frame had, and clears toplevel so a click doesn't raise it.
local function Ready(e, strata)
	e.ready = true
	local frame = e.frame
	-- Fixed even if its level is already right, or its parent would still move it.
	if e.fixed then
		frame:SetFixedFrameStrata(true)
		frame:SetFixedFrameLevel(true)
	end
	if not e.theirs then
		L.Stratum(frame, strata, e.fixed)
		return
	end
	local h = had[frame]
	if not h and backs[frame] then
		-- Still waiting to be given back, so what the game had is already known.
		h, backs[frame] = backs[frame], nil
		had[frame] = h
	end
	if not h then
		-- over: its level above its parent, which is what GiveBack restores, since the parent may have moved.
		local parent = frame:GetParent()
		local under = parent and LevelOf(parent)
		h = { level = LevelOf(frame) }
		h.over = under and h.level and h.level - under or nil
		had[frame] = h
		local top = e.top
		if not top then
			top = frame:IsToplevel()
			if issecretvalue(top) then top = nil end
		end
		if top == true then
			h.top = true
			frame:SetToplevel(false)
		end
	end
	h.back = e.back
	if e.strata then
		local was = frame:GetFrameStrata()
		if not issecretvalue(was) and was ~= strata then
			h.strata = h.strata or was
			L.Stratum(frame, strata, e.fixed)
		end
	end
end

-- Whether the unit can't be moved in combat.
local function Guarded(unit)
	if unit.hold then return true end
	local m = unit.members
	for i = 1, #m do
		local e = m[i]
		if e.frame:IsProtected() or (e.theirs and e.strata and not e.ready) then return true end
	end
	local c = unit.covers
	for i = 1, #c do
		if c[i].cover:IsProtected() then return true end
	end
	return false
end

local function StandCover(c)
	local target = c.target
	local strata, level = target:GetFrameStrata(), LevelOf(target)
	if not level or issecretvalue(strata) then return end
	L.Stratum(c.cover, strata)
	SetLevel(c.cover, level + c.over)
end

-- Sets the level of every member and cover. Returns false if the unit is apart, has no range yet, or must wait (owed).
local function Put(unit)
	local base = unit.held or unit.base
	if unit.apart or not base then return false end
	if unit == picked and Arranging() then
		unit.owed = true
		return false
	end
	if InCombatLockdown() and Guarded(unit) then
		unit.owed, late = true, true
		return false
	end
	unit.owed = nil
	local strata, m = unit.band.strata, unit.members
	-- Ready reads what each frame had, so it runs for all of them before a parent moves its children.
	for i = 1, #m do
		if not m[i].ready then Ready(m[i], strata) end
	end
	for i = 1, #m do
		local e = m[i]
		if SetLevel(e.frame, base + e.at, e.fixed) and e.after then e.after(e.frame, base + e.at) end
	end
	local c = unit.covers
	for i = 1, #c do StandCover(c[i]) end
	return true
end

-- How many levels the unit needs now, for its members, their children and its covers.
local function Span(unit)
	local need, m = unit.least, unit.members
	for i = 1, #m do
		local e = m[i]
		need = max(need, e.at + (Reach(e.frame) or 0) + 1 + L.PAD)
	end
	local c, first = unit.covers, m[1]
	local from = first and LevelOf(first.frame)
	if from then
		for i = 1, #c do
			local level = LevelOf(c[i].target)
			if level then need = max(need, first.at + level - from + c[i].over + 1 + L.PAD) end
		end
	end
	return need
end

---------------------------------------------------------------------------
-- The order
---------------------------------------------------------------------------

-- Reads the saved order, once the core's settings are loaded. Units raised before that stay above it.
local function Ranks()
	if saved then return end
	local db = Shy.core and Shy.core.db
	if not db then return end
	saved = {}
	local list, n = db.layers, 0
	if type(list) == "table" then
		for i = 1, #list do
			if type(list[i]) == "string" then
				n = n + 1
				saved[list[i]] = n
			end
		end
	end
	local units = screen.units
	for i = 1, #units do
		local u = units[i]
		if u.rank then
			u.rank = u.rank + n
		elseif u.id and saved[u.id] then
			u.rank = saved[u.id]
		end
	end
	touch = touch + n
end

local function Lower(a, b)
	return (a.rank or a.start) < (b.rank or b.start)
end

-- Decides once whether the unit is left out of the order (`apart`): its root is on another strata on purpose, and
-- opts.strata didn't say to change it.
local function Judge(unit)
	unit.judged = true
	local e = unit.members[1]
	if not e or e.frame ~= unit.root or e.strata then return end
	local strata = e.frame:GetFrameStrata()
	unit.apart = (issecretvalue(strata) or strata ~= unit.band.strata) or nil
end

-- Gives every unit of a band a new range, in order from the floor. Not in combat, where protected ones couldn't move
-- and would end up among the others. band.last is the unit on top, band.dirty means this is needed.
local function Repack(band)
	if InCombatLockdown() then
		late = true
		return false
	end
	Ranks()
	local units = band.units
	sort(units, Lower)
	local level, last = band.floor, nil
	for i = 1, #units do
		local u = units[i]
		if not u.judged then Judge(u) end
		if not u.apart then
			u.span = Span(u)
			u.base = level
			level = level + u.span
			last = u
			Put(u)
		end
	end
	band.top, band.last, band.dirty = level, last, false
	return true
end

-- Whether the unit is already on top, with everything joined to it. band.group is the lead of the group raised last.
local function OnTop(unit)
	local band = unit.band
	if band.dirty or unit.owed then return false end
	if unit.lead or unit.led then return band.group == (unit.lead or unit) end
	return band.last == unit
end

-- Gives one unit the range on top. The others only move if the levels ran out. Returns false if it has to wait.
local function Rise(unit)
	local band = unit.band
	band.group = nil
	touch = touch + 1
	unit.rank = touch
	local last = band.last
	-- Already on top. Set its levels anyway, in case something changed them.
	if last == unit and unit.base and not band.dirty then return Put(unit) end
	if last and last.base then
		-- The unit on top may have got more children since it was measured.
		local span = Span(last)
		if span > last.span then
			last.span = span
			band.top = max(band.top, last.base + span)
		end
	end
	local span = Span(unit)
	if band.dirty or not unit.base or band.top + span > band.ceil then
		band.dirty = true
		if InCombatLockdown() then late = true elseif not Arranging() then return Repack(band) end
		Ask()
		return false
	end
	unit.base, unit.span = band.top, span
	band.top, band.last = band.top + span, unit
	return Put(unit)
end

-- The unit and those joined with it, lowest first. Returns S.group, which the next call overwrites, and its length.
local function Group(unit)
	local group, n = S.group, 0
	for i = #group, 1, -1 do group[i] = nil end
	local lead = unit.lead or unit
	if not unit.lead and not unit.led then
		group[1] = unit
		return group, 1
	end
	local units = unit.band.units
	for i = 1, #units do
		local u = units[i]
		if (u.lead or u) == lead then
			n = n + 1
			group[n] = u
		end
	end
	sort(group, Lower)
	return group, n
end

function L.Of(x)
	if not x then return nil end
	if getmetatable(x) == Unit then return x end
	local frame, n = x.foreign or x, 0
	while frame and n < L.DEPTH do
		local unit = byFrame[frame]
		if unit then return unit end
		if not frame.GetParent then return nil end
		frame, n = frame:GetParent(), n + 1
	end
	return nil
end

function L.Knows(id)
	Ranks()
	return saved ~= nil and saved[id] ~= nil
end

function L.Above(a, b)
	local ua, ub = L.Of(a), L.Of(b)
	if not (ua and ub) then return nil end
	return (ua.held or ua.base or 0) > (ub.held or ub.base or 0)
end

function L.Raise(x)
	local unit = L.Of(x)
	if not unit or unit.apart or unit.held then return false end
	if OnTop(unit) then return false end
	local group, n = Group(unit)
	for i = 1, n do Rise(group[i]) end
	if n > 1 then unit.band.group = unit.lead or unit end
	Shy:Fire("SHY_LAYERS", unit)
	return true
end

function L.Again(x)
	local unit = L.Of(x)
	if not unit then return false end
	return Put(unit)
end

---------------------------------------------------------------------------
-- Dragging
---------------------------------------------------------------------------

local function Hold(unit)
	if unit.inHand or unit.apart then return end
	unit.inHand = true
	local band = unit.band
	-- In Edit Mode, HUD lifts the picked piece itself.
	if Arranging() or not unit.base then return end
	local span = Span(unit)
	if band.handTop + span > band.roof then return end
	unit.held = band.handTop
	band.handTop = band.handTop + span
	Put(unit)
end

-- Adds the unit and those joined with it to S.hand, each once. n: how many are in it. Returns the new count.
local function Take(unit, n)
	local group, count = Group(unit)
	local hand = S.hand
	for i = 1, count do
		local u = group[i]
		if not u.taken then
			u.taken = true
			n = n + 1
			hand[n] = u
		end
	end
	return n
end

-- The lifted units keep their order among themselves, here and in L.Land.
function L.Carry(x, riders)
	local unit = L.Of(x)
	if not unit then return false end
	local hand = S.hand
	for i = #hand, 1, -1 do hand[i] = nil end
	local n = Take(unit, 0)
	if riders then
		for i = 1, #riders do
			local rider = L.Of(riders[i])
			if rider then n = Take(rider, n) end
		end
	end
	sort(hand, Lower)
	for i = 1, n do
		hand[i].taken = nil
		Hold(hand[i])
	end
	return true
end

-- Puts down everything that was lifted, not only x. Returns false if nothing was.
function L.Land(x)
	local unit = L.Of(x)
	local band = unit and unit.band or screen
	local units, group, n = band.units, S.group, 0
	for i = #group, 1, -1 do group[i] = nil end
	for i = 1, #units do
		local u = units[i]
		if u.inHand then
			u.inHand, u.held = nil, nil
			n = n + 1
			group[n] = u
		end
	end
	band.handTop = band.hand
	-- A unit from L.Bring is still up there; the next drag goes above it.
	for i = 1, #units do
		local u = units[i]
		if u.held then band.handTop = max(band.handTop, u.held + Span(u)) end
	end
	if n == 0 then return false end
	sort(group, Lower)
	for i = 1, n do Rise(group[i]) end
	Shy:Fire("SHY_LAYERS", unit)
	return true
end

-- Returns false if it can't: no unit, already up, no levels left, or Edit Mode is open.
function L.Bring(x)
	local unit = L.Of(x)
	if not unit or unit.apart or unit.held or not unit.base or Arranging() then return false end
	local band = unit.band
	local span = Span(unit)
	if band.handTop + span > band.roof then return false end
	unit.held, unit.brought = band.handTop, true
	band.handTop = band.handTop + span
	Put(unit)
	return true
end

function L.Back(x)
	local unit = L.Of(x)
	if not (unit and unit.brought) then return false end
	unit.held, unit.brought = nil, nil
	local band, any = unit.band, false
	local units = band.units
	for i = 1, #units do
		if units[i].held then any = true end
	end
	if not any then band.handTop = band.hand end
	Put(unit)
	return true
end

---------------------------------------------------------------------------
-- Raising a piece by clicking it
---------------------------------------------------------------------------

-- Whether the mouse is over the unit. Something else may still cover it (Took).
local function On(unit)
	local hit = unit.hit
	if type(hit) == "function" then return hit(unit) == true end
	if not hit then return false end
	local seen = hit:IsVisible()
	if issecretvalue(seen) or seen ~= true then return false end
	local over = hit:IsMouseOver()
	return not issecretvalue(over) and over == true
end

-- Whether the frame that got the click belongs to the unit.
local function Took(unit)
	local foci = GetMouseFoci()
	local frame, n = foci and foci[1], 0
	if frame == WorldFrame then return unit.through == true end
	while frame and n < L.DEPTH do
		if frame == WorldFrame or frame:IsForbidden() then return false end
		local of = byFrame[frame]
		-- A resize handle is no child of its piece, but has it in `box`.
		if not of and type(frame.box) == "table" then of = L.Of(frame.box) end
		if of then return of == unit end
		frame, n = frame:GetParent(), n + 1
	end
	return false
end

local function Pressed()
	local band = screen
	local units = band.units
	if #units < 2 or Arranging() then return end
	-- Quick way out: the click is on the unit that's already on top.
	local last = band.last
	if last and not last.held and OnTop(last) and On(last) then return end
	local over
	for i = 1, #units do
		local u = units[i]
		if u.base and not u.apart and not u.held and (not over or u.base > over.base) and On(u) then over = u end
	end
	if not over or not over.press or OnTop(over) then return end
	if Took(over) then L.Raise(over) end
end

---------------------------------------------------------------------------
-- Units
---------------------------------------------------------------------------

local Word

local function Wake()
	Word()
	if awake then return end
	awake = true
	watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:RegisterEvent("PLAYER_LOGIN")
	watch:RegisterEvent("PLAYER_LOGOUT")
	L.Sill()
end

function L.Piece(root, opts)
	opts = opts or {}
	local unit = root and byFrame[root]
	if unit and unit.root == root then return unit end
	Wake()
	made = made + 1
	unit = setmetatable({
		id = opts.id, band = screen, root = root, members = {}, covers = {},
		least = max(L.SLOT, opts.span or 0), press = opts.raiseOnPress ~= false,
		start = -1e9 + (opts.order or L.ORDER) * 1e5 + made,
		hit = opts.hit or root, through = opts.through == true or nil, hold = opts.hold == true or nil,
	}, Unit)
	if saved and unit.id and saved[unit.id] then unit.rank = saved[unit.id] end
	local units = screen.units
	units[#units + 1] = unit
	screen.dirty = true
	if root then unit:Keep(root, 0, opts) else Ask() end
	return unit
end

-- Removes a member without giving anything back, for a move to another unit. Returns its entry, or nil.
local function Leave(unit, frame)
	local m = unit.members
	for i = #m, 1, -1 do
		if m[i].frame == frame then return table.remove(m, i) end
	end
	return nil
end

function Unit:Keep(frame, at, opts)
	local m, e = self.members, nil
	for i = 1, #m do
		if m[i].frame == frame then e = m[i] end
	end
	if not e then
		local was = byFrame[frame]
		e = was and was ~= self and Leave(was, frame) or { frame = frame }
		-- Parents go before their children in the list: setting a parent's level moves its children too.
		local turn = #m + 1
		for i = #m, 1, -1 do
			if Within(m[i].frame, frame) then turn = i end
		end
		table.insert(m, turn, e)
		byFrame[frame] = self
	end
	e.at = at or 0
	e.fixed = opts and opts.fixed == true or nil
	e.theirs = opts and opts.theirs == true or nil
	e.top = opts and opts.top == true or nil
	e.strata = opts and opts.strata == true or nil
	e.after = opts and opts.after or nil
	e.back = opts and opts.back or nil
	local h = had[frame]
	if h then
		h.back = e.back
		-- Ready already ran, before the caller passed `top`.
		if e.top and not h.top and not (InCombatLockdown() and frame:IsProtected()) then
			h.top = true
			frame:SetToplevel(false)
		end
	end
	if self.base and not self.band.dirty then
		-- If the unit outgrew its range, the band needs new ranges, unless it's on top and has free levels above it.
		if self.band.last ~= self and Span(self) > self.span then
			self.band.dirty = true
			Ask()
		end
		Put(self)
	else
		Ask()
	end
	return e
end

-- Gives a game frame its level, strata and toplevel back. In combat it may have to wait in `backs`.
local function GiveBack(frame)
	local h = had[frame] or backs[frame]
	if not h then return end
	had[frame] = nil
	if InCombatLockdown() and (h.strata or h.back or frame:IsProtected()) then
		backs[frame], late = h, true
		return
	end
	backs[frame] = nil
	if h.back then
		h.back(frame)
	else
		if h.strata then L.Stratum(frame, h.strata) end
		local parent = frame:GetParent()
		local under = parent and LevelOf(parent)
		if h.over and under then
			SetLevel(frame, max(0, under + h.over))
		elseif h.level then
			SetLevel(frame, h.level)
		end
	end
	if h.top then frame:SetToplevel(true) end
end

function Unit:Forget(frame)
	local m = self.members
	for i = #m, 1, -1 do
		if m[i].frame == frame then
			local e = table.remove(m, i)
			if byFrame[frame] == self then byFrame[frame] = nil end
			if e.theirs then GiveBack(frame) end
		end
	end
end

function Unit:Level(at)
	return (self.held or self.base or self.band.floor) + (at or 0)
end

function Unit:Named(id)
	self.id = id
end

function Unit:Free()
	local m, c = self.members, self.covers
	-- Keep its rank for the next unit with this id.
	if self.id and self.rank then
		Ranks()
		if saved then saved[self.id] = self.rank end
	end
	-- From the front, so parents are given back before their children.
	while m[1] do self:Forget(m[1].frame) end
	for i = #c, 1, -1 do
		local cover = c[i].cover
		if byFrame[cover] == self then byFrame[cover] = nil end
		follows[cover], c[i] = nil, nil
	end
	L.Join(self, nil)
	local band = self.band
	local units = band.units
	for i = #units, 1, -1 do
		local u = units[i]
		if u == self then table.remove(units, i) elseif u.lead == self then u.lead = nil end
	end
	if band.last == self then band.last = nil end
	if band.group == self then band.group = nil end
	if picked == self then picked = nil end
	self.apart = true
end

function L.Join(x, lead, over)
	local unit, to = L.Of(x), L.Of(lead)
	if not unit then return end
	if to then to = to.lead or to end
	if to == unit then to = nil end
	local was = unit.lead
	if was ~= to then
		unit.band.group = nil
		if was then
			was.led = was.led - 1
			if was.led == 0 then was.led = nil end
		end
		unit.lead = to
		if to then to.led = (to.led or 0) + 1 end
	end
	-- A higher rank than the lead's. Raising them together keeps that order.
	if over and to and Lower(unit, to) then
		touch = touch + 1
		unit.rank = touch
		unit.band.group = nil
		L.Raise(unit)
	end
end

local function Loose(c)
	local unit = c.unit
	if not unit then return end
	local covers = unit.covers
	for i = #covers, 1, -1 do
		if covers[i] == c then table.remove(covers, i) end
	end
	if byFrame[c.cover] == unit then byFrame[c.cover] = nil end
	c.unit = nil
end

function L.Follow(cover, target, over)
	local c = follows[cover]
	if not c then
		c = { cover = cover }
		follows[cover] = c
	end
	c.target, c.over = target, over or 1
	local unit = L.Of(target)
	if c.unit ~= unit then
		Loose(c)
		c.unit = unit
		if unit then
			unit.covers[#unit.covers + 1] = c
			byFrame[cover] = unit
		end
	end
	if InCombatLockdown() and cover:IsProtected() then
		if unit then unit.owed, late = true, true end
		return false
	end
	StandCover(c)
	return true
end

function L.Unfollow(cover)
	local c = follows[cover]
	if not c then return end
	Loose(c)
	follows[cover] = nil
end

---------------------------------------------------------------------------
-- Windows and other frames
---------------------------------------------------------------------------

function Stand(frame, p)
	if InCombatLockdown() and frame:IsProtected() then
		Wake()   -- registers PLAYER_REGEN_ENABLED
		waiting[frame], late = true, true
		return false
	end
	local band = p.band
	L.Stratum(frame, band.strata)
	if band.level or p.at then SetLevel(frame, (band.level or 0) + (p.at or 0)) end
	return true
end

function L.Put(frame, band, at)
	local to = L.BANDS[band]
	if not to then error("Shy.Layers.Put: no band " .. tostring(band), 2) end
	local p = stood[frame]
	if not p then
		p = {}
		stood[frame] = p
	end
	p.band, p.at = to, at
	return Stand(frame, p)
end

local Shown

local function Open(box)
	if InCombatLockdown() and box:IsProtected() then
		waiting[box], late = true, true
		return false
	end
	box:SetToplevel(true)
	if Seen(box) then L.Lift(box) end
	return true
end

function L.Window(box, band)
	if wins[box] then return end
	local to = L.BANDS[band or "window"]
	if not to then error("Shy.Layers.Window: no band " .. tostring(band), 2) end
	Wake()
	wins[box] = to
	box:HookScript("OnShow", Shown)
	-- Only once, so the owner can change the strata later.
	if not (InCombatLockdown() and box:IsProtected()) then L.Stratum(box, to.strata) end
	Open(box)
end

---------------------------------------------------------------------------
-- Pending work, saving and events
---------------------------------------------------------------------------

-- Does what was asked for since the last frame, and after combat what combat held back.
Settle = Shy.Clocked("layers: stood again", function()
	asked, late = false, false
	local band = screen
	if band.dirty and not Arranging() then
		Repack(band)
	else
		local units = band.units
		for i = 1, #units do
			if units[i].owed then Put(units[i]) end
		end
	end
	if InCombatLockdown() then
		if next(waiting) or next(backs) then late = true end
		return
	end
	for frame in pairs(waiting) do
		waiting[frame] = nil
		if wins[frame] then Open(frame) elseif stood[frame] then Stand(frame, stood[frame]) end
	end
	for frame in pairs(backs) do GiveBack(frame) end
end)
L.Settle = Settle

Shown = Shy.Clocked("layers: a window shown", function(box) L.Lift(box) end)

-- Saves the ids of all raised pieces, lowest first. Pieces that weren't there this session keep their place.
local function Save()
	local db = Shy.core and Shy.core.db
	if not db then return end
	Ranks()
	local at, list = {}, {}
	for id, rank in pairs(saved or at) do at[id] = rank end
	local units = screen.units
	for i = 1, #units do
		local u = units[i]
		if u.id and u.rank then at[u.id] = u.rank end
	end
	for id in pairs(at) do list[#list + 1] = id end
	sort(list, function(a, b) return at[a] < at[b] end)
	db.layers = list
end

-- /shy layers: prints every unit from top to bottom.
local function Say()
	local core, band = Shy.core, screen
	local units = band.units
	sort(units, Lower)
	core:Print(("Layers: %d pieces, levels %d to %d of %d."):format(#units, band.floor, band.top, band.ceil))
	for i = #units, 1, -1 do
		local u = units[i]
		core:Print(("%s  %s  +%d%s%s%s"):format(tostring(u.id or "?"), tostring(u.held or u.base or "-"), u.span or 0,
			u.apart and "  apart" or "", u.owed and "  waiting" or "", u.press and "" or "  no press"))
	end
end

-- Shy.Command is defined in a file loaded after this one, so the command is registered later.
local worded = false
function Word()
	if worded or not Shy.Command then return end
	worded = true
	Shy.Command("layers", nil, Say)
end

watch:SetScript("OnEvent", Shy.Clocked("layers: a press, a fight, a login", function(_, event)
	if event == "GLOBAL_MOUSE_DOWN" then return Pressed() end
	if event == "PLAYER_REGEN_ENABLED" then
		if late or screen.dirty then Ask() end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- Frames can still move in this event. Ranges can't be handed out again in combat, so do it now if over half
		-- the levels are used.
		local band = screen
		if not InCombatLockdown() and not Arranging() and band.top > (band.floor + band.ceil) / 2 then Repack(band) end
	elseif event == "PLAYER_LOGIN" then
		-- The saved order can be read now.
		screen.dirty = true
		Ask()
		Word()
	elseif event == "PLAYER_LOGOUT" then
		Save()
	end
end))

-- Edit Mode picked another piece: the last one gets its unit's levels again.
Shy:On("SHY_HUD_PICKED", function(box)
	local was = picked
	picked = box and L.Of(box) or nil
	if was and was ~= picked and was.owed then Put(was) end
end)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then
		-- On closing, Edit Mode restores the levels it found, which may be out of date.
		picked, screen.dirty = nil, true
		Ask()
	end
end)

function L.State()
	return screen, watch, saved
end
