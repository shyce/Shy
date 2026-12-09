-- Shy.Layers: what stands in front of what. The one place the family's frames get a strata and a level.
--
-- A unit is a piece of the screen: a slot of frame levels in a band. Its members are frames kept at set steps into
-- the slot; what hangs from a member goes with it, as the game moves a frame's children. So nothing of a lower piece
-- shows through an upper one. Once a unit stands, only its level is ever set.
--
-- Bands, low to high (L.BANDS):
--   floor     under the game's bars: grounds, the console's housing. Never ordered
--   screen    every piece of the screen, chat with them. The one touched last is on top
--   (hand)    the piece being carried, with what rides on it: over every other piece, under every window
--   window    our windows and the game's, in the game's own order: the one opened or pressed last is on top
--   toast, dialog, menu, tip   what comes up over all of that
--
--   L.Piece(root, opts) -> unit   a piece of the screen. root: its frame (nil: one made of members alone)
--       id            its name in the saved order
--       order         where it starts before it was ever touched: lower is further under (50)
--       span          the least levels it takes (L.SLOT)
--       raiseOnPress  false: a press doesn't raise it, a carry still does (unit frames)
--       theirs        root is the game's: what it had is kept and given back (unit:Free)
--       top           a game frame the game raises on a press of its own (toplevel): never while it is kept, whatever
--                     the game says of it when asked. Given back
--       strata        true: root takes the band's strata. Unless told, a root found on another strata when it is
--                     first stood (the game's, or put there by its owner) keeps it and stands apart from the order
--       hit          the region a press on it is told by (root), or function(unit) -> true while the mouse is on it
--       through      true: a press on it that the world took is its own too (a chat window lets clicks through)
--       hold         true: a fight holds it where it is whatever it has (what takes its clicks is laid by its
--                    owner, and may not be there yet)
--   unit:Keep(frame, at, opts)    a frame stands `at` levels into the slot. One that hangs from another member (a
--                                 panel under its window's lines) is stood after it, whichever was kept first.
--                                 opts: fixed (its level and strata are held: let go, set, held again), theirs,
--                                 top, strata, after(frame, level) once its level changed, back(frame): how a game
--                                 frame is given back when what it had is not where it belongs any more.
--                                 One kept by another unit comes over as it stands
--   unit:Forget(frame)            kept no longer; a game frame gets back what it had
--   unit:Named(id)                its name in the saved order from now on
--   unit:Level(at)                the level `at` into its slot now
--   unit:Free()                   no unit any more: every game frame of it is as the game had it
--   L.Follow(cover, target, over) a frame on the screen that lies over `target` stands `over` levels above it,
--                                 wherever target's unit goes (a secure cover, a handle). L.Unfollow(cover)
--   L.Join(x, lead, over)         x is one in the order with lead: raised and carried together (lead nil: its own).
--                                 over: x stands over its lead, the two brought up as one
--   L.Raise(x)                    comes over its band. A press does it by itself
--   L.Bring(x) / L.Back(x)        over every piece for a while, its turn in the order kept (a drop offered on it),
--                                 and back where it stood
--   L.Carry(x, riders)            taken in hand, with what rides on it (a list)
--   L.Land(x)                     let go: back in its band, on top
--   L.Again(x)                    stood again where it belongs (something else set its level)
--   L.Window(box, band)           a window: raised as it shows, and by the game when it is pressed. band: "window"
--                                 unless told ("dialog"). One put on another strata after is raised there
--   L.Put(frame, band, at)        a frame that is no piece, on a band by name: its strata, and `at` its level
--   L.Of(x) -> unit               x: a unit, a frame of one or under one, or a HUD box
--   L.Above(a, b)                 whether a's unit stands over b's
--   L.Knows(id)                   whether the order has a place for that name: one it doesn't know is new
--   L.Settle()                    everything asked for is stood now, not next frame
--
-- x is anything L.Of takes. Bus: SHY_LAYERS (unit) when the order changed.
--
-- The order is kept over a reload (the core's `layers`, written as you log out): a place is saved, so what lies
-- over what there is too. A unit freed keeps its turn for one made by its name again. Windows are not: one opened
-- is on top.
-- In a fight a unit holding anything protected moves whole or not at all, so a cover never ends up under what it
-- covers. What was asked is remembered and stood as the fight ends. A game frame's strata is never set in a fight.
-- In Edit Mode the picked piece is the screen's own to lift: its unit is stood as it is let go.
-- At rest nothing runs. A raise sets one level a member.

local Shy = Shy
local max, min, sort = math.max, math.min, table.sort

local L = {
	SLOT = 64,       -- the least levels a unit takes
	PAD = 4,         -- levels kept clear over a unit's highest frame
	REACH = 500,     -- further over its frame than this, a child is not the unit's to carry
	DEPTH = 16,      -- how far up its parents a frame's unit is looked for
	ORDER = 50,
	MOST = 10000,    -- the highest level a frame takes
	-- What a frame's children do when its strata changes. "follow": each takes the new one, so what was stood apart
	-- under it (L.Put) is stood again. "keep": one given a strata of its own keeps it, so those on the old one are moved.
	CHILDREN = "follow",
	BANDS = {
		floor = { strata = "LOW" },
		-- floor: its first level. ceil: the first past its slots. hand to roof: the carried.
		screen = { strata = "MEDIUM", floor = 200, ceil = 6000, hand = 6000, roof = 6499 },
		-- sill: a frame of ours there, so whatever the game raises on this strata lands over it.
		-- ceil: past it, our windows are stood again from the floor.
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

local byFrame = setmetatable({}, { __mode = "k" })   -- frame -> its unit (members and covers)
local follows = setmetatable({}, { __mode = "k" })   -- cover -> { cover, target, over, unit }
local had = setmetatable({}, { __mode = "k" })       -- a game frame -> { level, strata, top } as the game had it
local backs = setmetatable({}, { __mode = "k" })     -- a game frame a fight kept from being given back -> what it had
local stood = setmetatable({}, { __mode = "k" })     -- frame -> { band, at } (L.Put)
local wins = setmetatable({}, { __mode = "k" })      -- window -> its band
local waiting = setmetatable({}, { __mode = "k" })   -- a frame or window a fight held where it was -> true
local S = { group = {}, hand = {} }
local touch, made = 0, 0
local asked, late, awake = false, false, false
local saved        -- id -> its turn in the saved order, once read
local picked       -- the unit picked in Edit Mode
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
-- What the game does, asked in one place each
---------------------------------------------------------------------------

-- The highest level among a frame and all that hangs from it. Nil where the game won't say.
function L.Deep(frame)
	local ask = frame.GetHighestFrameLevel
	if not ask then return nil end
	local top = ask(frame, true)
	if type(top) ~= "number" or issecretvalue(top) then return nil end
	return top
end

-- The highest level among `top` and a frame's children, one of them left out. Nil where the game won't say.
local function Without(skip, top, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if child ~= skip and not child:IsForbidden() then
			local deep = L.Deep(child)
			if not deep then return nil end
			if deep > top then top = deep end
		end
	end
	return top
end

-- How far over its own level what hangs from a frame goes. Nil when the game won't say, or when something there is
-- held at a level of its own far off: that is not carried with it. Edit Mode's outline (frame.Selection) is held a
-- thousand over every frame the game's Edit Mode lays, and is never counted.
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

-- A frame's strata, set only when it changes. True when it did.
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

-- The frame on the windows' strata that anything the game raises there lands over.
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

-- (A window its owner put on another strata, a maximized one, is the game's to raise there.)
local function OnBand(frame, band)
	local strata = frame:GetFrameStrata()
	return not issecretvalue(strata) and strata == band.strata
end

-- The first level over every window of ours that shows on a band, but one.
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

-- Our windows that show, stood again from their band's floor in the order they have. Not in a fight: one that
-- can't move would be left among those that did.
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

-- The game's raise. It moves only a frame the game raises itself on a press, a toplevel one: a plain frame stays
-- where it is. A window of ours is made toplevel as it is told (Open), and again here should it be so no longer.
local function Raised(frame)
	local top = frame:IsToplevel()
	if not issecretvalue(top) and top ~= true then frame:SetToplevel(true) end
	frame:Raise()
end

-- The game's raise, then over every window of ours that shows. Its level after.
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

-- A window comes over the others on its strata, the game's way, and never under its band's floor or a window of
-- ours that shows. Where the game's raise goes when the levels run out is its own: this is the place to meet it.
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

-- A member's first time: ours takes the band's strata. The game's keeps what it had, to give back, and a press of
-- its own raises it no longer.
local function Ready(e, strata)
	e.ready = true
	local frame = e.frame
	-- (Held from the first: one that stood right already would go with what it hangs from.)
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
		-- (A fight kept it from being given back: what the game had of it is still that.)
		h, backs[frame] = backs[frame], nil
		had[frame] = h
	end
	if not h then
		-- (Its level over what it hangs from: that may be a member too, moved before it or given back after.)
		local parent = frame:GetParent()
		local under = parent and LevelOf(parent)
		h = { level = LevelOf(frame) }
		h.over = under and h.level and h.level - under or nil
		had[frame] = h
		-- (One its keeper says the game raises is never left to what the game answers here.)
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

-- Whether a fight holds it where it is.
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

-- Every frame of a unit at its level. False when it must wait.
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
	-- (What each had is read before any is moved: one may hang from another.)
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

-- The levels it needs: its least, or as deep as its frames go now. (A frame whose reach can't be told still has its
-- own level in the slot.)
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

-- The saved order, read once the core's settings are there. What was touched before that comes after it.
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

-- A piece whose frame stands on another strata than the band's was put there on purpose, by the game or by its
-- owner: it stands apart from the order, unless it was told to take the band's. Asked once, as it is first stood.
local function Judge(unit)
	unit.judged = true
	local e = unit.members[1]
	if not e or e.frame ~= unit.root or e.strata then return end
	local strata = e.frame:GetFrameStrata()
	unit.apart = (issecretvalue(strata) or strata ~= unit.band.strata) or nil
end

-- Every unit of a band stood again from its floor, in order. Never in a fight, which would leave what can't move
-- among what did.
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

-- Whether it is over its band already, with all that is one with it.
local function OnTop(unit)
	local band = unit.band
	if band.dirty or unit.owed then return false end
	if unit.lead or unit.led then return band.group == (unit.lead or unit) end
	return band.last == unit
end

-- One unit takes the slot on top. Nothing else moves, unless the slots ran out.
local function Rise(unit)
	local band = unit.band
	band.group = nil
	touch = touch + 1
	unit.rank = touch
	local last = band.last
	-- (On top already: its frames are stood there, should anything have moved them.)
	if last == unit and unit.base and not band.dirty then return Put(unit) end
	if last and last.base then
		-- (The one on top may have grown since it was measured.)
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

-- A unit and what is one in the order with it, lowest first, into S.group.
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
-- In hand
---------------------------------------------------------------------------

local function Hold(unit)
	if unit.inHand or unit.apart then return end
	unit.inHand = true
	local band = unit.band
	-- (Edit Mode lifts the piece it picked itself.)
	if Arranging() or not unit.base then return end
	local span = Span(unit)
	if band.handTop + span > band.roof then return end
	unit.held = band.handTop
	band.handTop = band.handTop + span
	Put(unit)
end

-- A unit and what is one with it, added to S.hand once each.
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

-- In hand they stand as they stood among themselves.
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

-- Everything in hand is let go: each back in its band, over the rest, as they stood among themselves.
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
	-- (One brought up for a while is there still: the next taken in hand goes over it.)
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

-- Over every piece for a while, where the carried stand: its turn in the order is not touched.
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

-- ... and back where it stood.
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
-- A press
---------------------------------------------------------------------------

local function On(unit)
	local hit = unit.hit
	if type(hit) == "function" then return hit(unit) == true end
	if not hit then return false end
	local seen = hit:IsVisible()
	if issecretvalue(seen) or seen ~= true then return false end
	local over = hit:IsMouseOver()
	return not issecretvalue(over) and over == true
end

-- Whether what took the mouse is the unit's.
local function Took(unit)
	local foci = GetMouseFoci()
	local frame, n = foci and foci[1], 0
	if frame == WorldFrame then return unit.through == true end
	while frame and n < L.DEPTH do
		if frame == WorldFrame or frame:IsForbidden() then return false end
		local of = byFrame[frame]
		-- (A handle of the screen's on a piece's edge names its piece: a press on it is the piece's.)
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
	-- (On the one on top, nothing can change.)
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

-- A member taken out of a unit as it stands: nothing of it is given back.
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
		-- (Before any member that hangs from it: the game moves those with it, then each is stood where it is kept.)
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
		-- (Stood before it was said to be one the game raises.)
		if e.top and not h.top and not (InCombatLockdown() and frame:IsProtected()) then
			h.top = true
			frame:SetToplevel(false)
		end
	end
	if self.base and not self.band.dirty then
		-- (It may reach past the slot: the one on top has room, any other waits for the band to be stood again.)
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

-- A game frame as the game had it. In a fight, as the fight ends.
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
	-- (Its turn is kept for one made by its name again.)
	if self.id and self.rank then
		Ranks()
		if saved then saved[self.id] = self.rank end
	end
	-- (In the order they were kept: what hangs from another is given back after it.)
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
	-- Over its lead: its turn comes after the lead's, and the two come up as one. They keep that order as they rise.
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
-- Windows, and what is no piece
---------------------------------------------------------------------------

function Stand(frame, p)
	if InCombatLockdown() and frame:IsProtected() then
		-- (Heard from as the fight ends.)
		Wake()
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
	-- (Its band's strata once, as it is told. Put on another after, it is left there.)
	if not (InCombatLockdown() and box:IsProtected()) then L.Stratum(box, to.strata) end
	Open(box)
end

---------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------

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

-- The order as it stands, written as you log out: the pieces touched, lowest first. One that wasn't here this time
-- keeps its turn.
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

-- (The hub's words come after this file: told once they are there.)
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
		-- (Room for a fight's raises, while everything can still move.)
		local band = screen
		if not InCombatLockdown() and not Arranging() and band.top > (band.floor + band.ceil) / 2 then Repack(band) end
	elseif event == "PLAYER_LOGIN" then
		-- (The saved order is there now.)
		screen.dirty = true
		Ask()
		Word()
	elseif event == "PLAYER_LOGOUT" then
		Save()
	end
end))

-- Edit Mode lets go of the piece it picked, or closes: what waited on it is stood.
Shy:On("SHY_HUD_PICKED", function(box)
	local was = picked
	picked = box and L.Of(box) or nil
	if was and was ~= picked and was.owed then Put(was) end
end)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then
		-- (Every piece is stood again: Edit Mode puts back the levels it found.)
		picked, screen.dirty = nil, true
		Ask()
	end
end)

function L.State()
	return screen, watch, saved
end
