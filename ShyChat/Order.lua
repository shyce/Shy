-- Which chat window is drawn over which, and over the screen's other pieces. The order is the core's (Shy.Layers),
-- shared with the screen's pieces. The one touched last is on top.
-- A stand is a group of windows: the ones in the game's dock, a shell, or a lone window. Each stand is
-- one unit of the order, and all of it sits in that unit's slot of levels. So nothing lower shows through it.
--
--   O.Keep(region, frame, at[, fixed, after])   puts region `at` levels into the slot of frame's stand. frame may
--                                               be a function returning one. fixed holds the level. after() runs
--                                               when it changes.
--   O.Forget(region)          stops keeping a region
--   O.Ground(under, frame)    a window's ground, the frame its panel is drawn on (Look.lua). Over a lower window it
--                             takes the mouse and is solid.
--   O.Laid()                  a ground moved but the order didn't. Checked next frame.
--   O.Carry(frame)            the mouse moves or sizes a window. Its stand is solid nowhere until it's called with nil.
--   O.Level(frame, at)        returns that level, as last settled
--   O.Settle()                places everything now. Call it after changing what sits together.
--   O.Press(frame)            raises its stand over everything and settles at once
--   O.Stir()                  something may have changed. Settles next frame.
--   O.Stand(up)               turns the look on or off. Off, the game's frames are as the game had them.
--   O.Each(frame, fn)         calls fn(region) for every region of a window's stand
--   O.Bring(frame) / O.Back() raises its stand over every piece for a while, then puts it back
--   O.At(x, y)                returns the highest window at a screen point (UIParent units)
--   O.Wrong(), O.State()      for tests and debugging
--
-- A panel can't be a child of its window, because art on a chat window's child draws over docked tabs. So it's kept
-- at the foot of the window's slot instead. The row and click catchers are kept in the unit too. A row spans windows,
-- and a secure button belongs to the screen.
-- The game's frames join their stand's unit but stay the game's, and go back with the look off. A window's lines
-- never raise themselves while kept, or they'd sit over the ground of every window above.
-- An edit box belongs to the screen. Closed, the game puts it under the chat's strata. We put it one step over its
-- window's lines.
-- In combat the order holds. Tab click catchers can't move then, and a window raised without them would have dead
-- tabs. The window you pressed comes up when combat ends. One that first shows in combat sits under the others.
local _, ns = ...
local Shy = Shy
local L = Shy.Layers

-- Levels within a slot, layered as in the game: dock, docked tab, a window's lines, its edit box. Then a lone
-- window's tab and all our frames on a header (Row.lua, Window.lua). FIRST and APART are where the chat's dock and a
-- lone window start in the order, before you touch anything.
local O = { DOCK = 4, DOCKED = 5, LINES = 7, BOX = 8, TAB = 10, FIRST = 60, APART = 70 }
ns.Order = O
O.TYPING = "DIALOG"                -- strata the game gives an edit box you type in
O.IDLE = "LOW"                     -- ... and one you don't

local kept = setmetatable({}, { __mode = "k" })       -- region -> { frame, at, fixed, after, theirs, u }
local grounds = setmetatable({}, { __mode = "k" })    -- chat window -> the frame that takes the mouse on its ground

if not L then
	-- ShyCore has no Shy.Layers, so the chat's windows stay as the game has them.
	local function Nothing() end
	O.STRATA, O.SPAN, O.TOP = "MEDIUM", 64, 0
	O.Keep, O.Forget, O.Ground, O.Settle, O.Apply, O.Press, O.Stir, O.Stand, O.At, O.Wrong = Nothing, Nothing, Nothing,
		Nothing, Nothing, Nothing, Nothing, Nothing, Nothing, Nothing
	O.Each, O.Bring, O.Back, O.Laid, O.Carry = Nothing, Nothing, Nothing, Nothing, Nothing
	function O.Level(_, at) return at end
	function O.State() return {}, {}, kept, grounds end
	return
end

O.STRATA = L.BANDS.screen.strata
O.SPAN = L.SLOT                    -- the least a stand's slot holds
O.TOP = L.BANDS.window.floor       -- first level over every chat window. The screen's windows start there

local DOCK = {}                                       -- the stand of the windows in the game's dock
local on = false
local ours = {}                                       -- our regions, in the order they were first kept
local of = {}                                         -- stand -> { stand, unit, frames }
local byUnit = setmetatable({}, { __mode = "k" })     -- core unit -> the same record
local home = setmetatable({}, { __mode = "k" })       -- chat window -> its stand's record at the last settle
local tabOf = setmetatable({}, { __mode = "k" })      -- a window's tab -> the window
local boxOf = setmetatable({}, { __mode = "k" })      -- edit box -> its window
local seen = { n = 0, frame = {}, l = {}, b = {}, r = {}, t = {}, at = {} }   -- visible windows and their rects
-- stale: something changed since the last settle. owed: the window pressed in combat. held: the window the mouse
-- carries (heldBox: its screen piece). loose: a window was sized and its grounds not checked since.
local S = { stale = true, owed = nil, hooked = false, pass = 0, now = {}, live = {}, rising = {}, dying = {}, opts = {},
	typing = setmetatable({}, { __mode = "k" }), bases = {}, held = nil, heldBox = nil, loose = false, look = 0 }
local driver
local max, min, abs = math.max, math.min, math.abs

local function LevelOf(region)
	local level = region:GetFrameLevel()
	if issecretvalue(level) then return nil end
	return level
end

-- A visible window's ground plus header, in UIParent units. Returns l, b, r, t or nil.
local function Rect(frame)
	if not grounds[frame] then return nil end
	local visible = frame:IsVisible()
	if issecretvalue(visible) or visible ~= true then return nil end
	local bg = frame.Background
	local l, b, r, t = bg:GetLeft(), bg:GetBottom(), bg:GetRight(), bg:GetTop()
	if not (l and b and r and t) then return nil end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) then return nil end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local Look = ns.Look
	return l * k, b * k, r * k, (t + Look.STRIP_FOOT + Look.STRIP) * k
end

-- Uses its lines' level now. In combat a pressed window isn't yet where the order has it.
local function See(frame)
	local l, b, r, t = Rect(frame)
	local at = l and LevelOf(frame)
	if not at then return end
	local n = seen.n + 1
	seen.n = n
	seen.frame[n], seen.l[n], seen.b[n], seen.r[n], seen.t[n], seen.at[n] = frame, l, b, r, t, at
end

local function Survey()
	for i = 1, seen.n do seen.frame[i] = nil end
	seen.n = 0
	ChatFrameUtil.ForEachChatFrame(See)
end

-- A panel is see-through by the Background setting, so a lower window's lines would show through an upper ground.
-- Where a window's ground lies on a lower window's panel, it gets solid patches in the ground's color. They're drawn
-- on its panel's frame just under the fill, and only set when changed.
-- NEAR: closer than this counts as the same place. FLOOR: the lowest draw sublevel there is. POINT: which corner a
-- patch's far side anchors to, by whether it reaches its ground's bottom and right edges. REACH: how far a panel can
-- stick out past its window's lines (a button column, the edit box). Only windows this close are measured, so a
-- window clear of the others costs nothing.
local SOLID = {
	NEAR = 0.01, FLOOR = -8, REACH = 80,
	POINT = { [false] = { [false] = "TOPLEFT", [true] = "TOPRIGHT" }, [true] = { [false] = "BOTTOMLEFT", [true] = "BOTTOMRIGHT" } },
}

-- Returns a region's edges in UIParent units, and how many UIParent units one of its units is.
local function Span(region)
	local l, b, r, t = region:GetLeft(), region:GetBottom(), region:GetRight(), region:GetTop()
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) then return nil end
	if not (l and b and r and t) then return nil end
	local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * k, b * k, r * k, t * k, k
end

-- A window's ground and its panel's edge, measured once per look. m.fill is nil with no panel in sight.
local function Measure(shield, frame, look)
	local m = shield.m
	if shield.measured == look then return m end
	shield.measured = look
	m.fill = nil
	local Ground = ns.Look.Ground
	if not Ground then return m end
	local fill, edge, cr, cg, cb = Ground(frame)
	if not fill then return m end
	local l, b, r, t, k = Span(fill)
	if not l then return m end
	m.l, m.b, m.r, m.t, m.k = l, b, r, t, k
	l, b, r, t = Span(edge)
	if not l then return m end
	m.el, m.eb, m.er, m.et = l, b, r, t
	m.cr, m.cg, m.cb = cr, cg, cb
	m.fill = fill
	return m
end

local function Unsolid(shield, used)
	local list = shield.solid
	for n = used + 1, #list do
		local p = list[n]
		if p.up then
			p.up = false
			p:Hide()
		end
	end
end

-- The window's n-th patch over l, b, r, t (UIParent units, inside its ground).
local function Patch(shield, n, l, b, r, t)
	local m, list = shield.m, shield.solid
	local fill, k = m.fill, m.k
	local p = list[n]
	if not p then
		local layer, sub = fill:GetDrawLayer()
		p = shield.under:CreateTexture(nil, layer, nil, max(SOLID.FLOOR, sub - 1))
		p:Hide()
		p.up = false
		list[n] = p
	end
	if p.cr ~= m.cr or p.cg ~= m.cg or p.cb ~= m.cb then
		p.cr, p.cg, p.cb = m.cr, m.cg, m.cb
		p:SetColorTexture(m.cr, m.cg, m.cb, 1)
	end
	local right, foot = m.r - r < SOLID.NEAR, b - m.b < SOLID.NEAR
	local point = SOLID.POINT[foot][right]
	local x, y = (l - m.l) / k, (t - m.t) / k
	local ox, oy = right and 0 or (r - m.l) / k, foot and 0 or (b - m.t) / k
	if p.to ~= fill or p.point ~= point or abs(p.x - x) > SOLID.NEAR or abs(p.y - y) > SOLID.NEAR
		or abs(p.ox - ox) > SOLID.NEAR or abs(p.oy - oy) > SOLID.NEAR then
		p.to, p.point, p.x, p.y, p.ox, p.oy = fill, point, x, y, ox, oy
		p:ClearAllPoints()
		p:SetPoint("TOPLEFT", fill, "TOPLEFT", x, y)
		p:SetPoint("BOTTOMRIGHT", fill, point, ox, oy)
	end
	if not p.up then
		p.up = true
		p:Show()
	end
end

-- Each visible window is solid where its ground lies on a lower window's panel. The carried stand is solid nowhere.
local function Solid()
	if S.loose then
		-- Still sizing. Check when the mouse is released.
		if IsMouseButtonDown("LeftButton") then return end
		S.loose = false
	end
	local n, look, reach = seen.n, S.look + 1, SOLID.REACH
	S.look = look
	local held = S.held and home[S.held] or nil
	for i = 1, n do
		local frame = seen.frame[i]
		local shield = grounds[frame]
		local used = 0
		shield.look = look
		if not (held and home[frame] == held) then
			for j = 1, n do
				if seen.at[j] < seen.at[i] and seen.l[j] - reach < seen.r[i] and seen.r[j] + reach > seen.l[i]
					and seen.b[j] - reach < seen.t[i] and seen.t[j] + reach > seen.b[i] then
					local m = Measure(shield, frame, look)
					local o = m.fill and Measure(grounds[seen.frame[j]], seen.frame[j], look)
					if o and o.fill then
						local l, b, r, t = max(m.l, o.el), max(m.b, o.eb), min(m.r, o.er), min(m.t, o.et)
						if r - l > SOLID.NEAR and t - b > SOLID.NEAR then
							used = used + 1
							Patch(shield, used, l, b, r, t)
						end
					end
				end
			end
		end
		Unsolid(shield, used)
	end
	-- Hidden windows keep no patches.
	for _, shield in pairs(grounds) do
		if shield.look ~= look then Unsolid(shield, 0) end
	end
end

-- A window's ground takes the mouse where it lies over a lower window. Clear of the others, clicks pass through to
-- the world, as with the game's chat.
local function Shield()
	Survey()
	for i = 1, seen.n do
		local over = false
		for j = 1, seen.n do
			if seen.at[j] < seen.at[i] and seen.l[j] < seen.r[i] and seen.r[j] > seen.l[i]
				and seen.b[j] < seen.t[i] and seen.t[j] > seen.b[i] then
				over = true
				break
			end
		end
		local shield = grounds[seen.frame[i]]
		if shield.on ~= over then
			shield.on = over
			shield:EnableMouse(over)
		end
	end
	Solid()
end

local function Clear()
	for _, shield in pairs(grounds) do Unsolid(shield, 0) end
end

-- A panel changed size. No ground is solid until they're checked again, next frame or when the mouse releases a
-- window being sized. Nothing more runs on each step of a drag.
S.Sized = Shy.Clocked("chat: a window sized", function()
	if S.loose or not on then return end
	S.loose = true
	Clear()
	driver:Wake()
end)

function O.Laid()
	if on then driver:Wake() end
end

function O.Carry(frame)
	if not on then frame = nil end
	if S.held == frame then return end
	S.held, S.heldBox = frame, nil
	local u = frame and home[frame]
	if u then
		for i = 1, #u.frames do
			local shield = grounds[u.frames[i]]
			if shield then Unsolid(shield, 0) end
		end
	elseif not frame and on then
		driver:Wake()
	end
end

function O.At(x, y)
	Survey()
	local top, at
	for i = 1, seen.n do
		if x >= seen.l[i] and x <= seen.r[i] and y >= seen.b[i] and y <= seen.t[i] and (not at or seen.at[i] > at) then
			top, at = seen.frame[i], seen.at[i]
		end
	end
	return top
end

-- True when the mouse is on a visible window of the stand. The order asks this on mouse down.
local function Hit(unit)
	local u = byUnit[unit]
	if not u then return false end
	local x, y = GetCursorPosition()
	local ui = UIParent:GetEffectiveScale()
	x, y = x / ui, y / ui
	local frames = u.frames
	for i = 1, #frames do
		local l, b, r, t = Rect(frames[i])
		if l and x >= l and x <= r and y >= b and y <= t then return true end
	end
	return false
end

-- Returns the stand a window belongs to. Nil for a lone hidden window, which is the game's until it shows.
local function StandOf(frame)
	local Sh = ns.Shells
	local sh = Sh and Sh.Of and Sh.Of(frame)
	if sh then return sh end
	if frame.isDocked or frame == DEFAULT_CHAT_FRAME then return DOCK end
	local shown = frame:IsShown()
	if not issecretvalue(shown) and shown ~= true then return nil end
	return frame
end

-- A stand's id in the saved order. "chat" for DOCK, a lone window by its number, a shell by its lowest.
local function Id(stand)
	if stand == DOCK then return "chat" end
	if stand.GetID then return "chat" .. stand:GetID() end
	local low = 0
	for i, frame in ipairs(stand.list) do
		local id = frame:GetID()
		if i == 1 or id < low then low = id end
	end
	return "chats" .. low
end

local function Made(stand)
	local id = Id(stand)
	-- A lone window the order doesn't know yet is new. It comes in on top.
	local new = stand ~= DOCK and stand.GetID ~= nil and not L.Knows(id)
	local u = { stand = stand, frames = {} }
	-- hold: in combat the tab click catchers can't move, so nothing of a window may.
	u.unit = L.Piece(nil, { id = id, order = stand == DOCK and O.FIRST or O.APART, hit = Hit, through = true, hold = true })
	of[stand], byUnit[u.unit] = u, u
	if new then S.rising[#S.rising + 1] = u end
	return u
end

-- A tab goes back where the game puts one now, not where it was when taken. That's the dock's strata when docked,
-- else O.STRATA (FCFDock_RemoveChatFrame). Either way it's one level over its parent.
local function TabBack(tab)
	local frame, strata = tabOf[tab], O.STRATA
	if frame and frame.isDocked then strata = GeneralDockManager:GetFrameStrata() end
	if not issecretvalue(strata) then L.Stratum(tab, strata) end
	local parent = tab:GetParent()
	local under = parent and LevelOf(parent)
	if under then tab:SetFrameLevel(under + 1) end
end

-- Puts a game frame in its stand's unit and keeps what it had, to give back. `top` marks one the game raises on its
-- own click (a window's lines). While kept it never is, because the stand moves as a whole.
local function Theirs(region, frame, at, u, back, top)
	local k = kept[region]
	if not k then
		k = { theirs = true }
		kept[region] = k
	end
	k.frame = frame
	if k.u == u and k.at == at then return end
	k.u, k.at = u, at
	local opts = S.opts
	opts.fixed, opts.after, opts.theirs, opts.strata, opts.back, opts.top = nil, nil, true, true, back, top
	u.unit:Keep(region, at, opts)
end

-- Gives a frame back to the game as it was.
local function Drop(region)
	local k = kept[region]
	if not (k and k.theirs) then return end
	kept[region] = nil
	if k.u then k.u.unit:Forget(region) end
end

-- Puts one of our regions in its window's unit, or in no unit if the window has no stand.
local function Seated(region, k)
	local frame = k.frame
	if type(frame) == "function" then frame = frame() end
	local u = frame and home[frame] or nil
	if k.u == u and k.put == k.at and k.held == k.fixed and k.told == k.after then return end
	if k.u and not u then k.u.unit:Forget(region) end
	k.u, k.put, k.held, k.told = u, k.at, k.fixed, k.after
	if not u then return end
	local opts = S.opts
	opts.fixed, opts.after, opts.theirs, opts.strata, opts.back, opts.top = k.fixed == true, k.after, nil, nil, nil, nil
	u.unit:Keep(region, k.at, opts)
end

local function Where(frame)
	local stand = StandOf(frame)
	S.now[frame] = stand or false
	if stand then S.live[stand] = true end
end

local function Seat(frame)
	local stand, was = S.now[frame], home[frame]
	local tab = _G[frame:GetName() .. "Tab"]
	if not stand then
		home[frame] = nil
		Drop(frame)
		if tab then Drop(tab) end
		return
	end
	local u = of[stand]
	if not u then
		if was and not S.live[was.stand] then
			-- Its old stand is gone. Reuse that unit for the new one so it keeps its place.
			of[was.stand] = nil
			was.stand = stand
			of[stand] = was
			was.unit:Named(Id(stand))
			u = was
		else
			u = Made(stand)
		end
	end
	u.pass = S.pass
	u.frames[#u.frames + 1] = frame
	home[frame] = u
	Theirs(frame, frame, O.LINES, u, nil, true)
	if tab then
		tabOf[tab] = frame
		-- In gamepad mode a tab in a row takes the mouse over ours (Row.lua).
		local over = ns.Row and ns.Row.TabLevel and ns.Row.TabLevel(frame)
		Theirs(tab, frame, over or (frame.isDocked and O.DOCKED or O.TAB), u, TabBack)
	end
	if type(frame.editBox) == "table" then boxOf[frame.editBox] = frame end
end

-- Puts every window in its stand's unit and every kept region with its window. A stand with no window left is freed.
local function Stands()
	S.pass = S.pass + 1
	wipe(S.now)
	wipe(S.live)
	for _, u in pairs(of) do wipe(u.frames) end
	S.live[DOCK] = true
	-- The game's dock first. Our tab row and its tabs attach to it.
	local dock = of[DOCK] or Made(DOCK)
	dock.pass = S.pass
	Theirs(GeneralDockManager, DOCK, O.DOCK, dock)
	ChatFrameUtil.ForEachChatFrame(Where)
	ChatFrameUtil.ForEachChatFrame(Seat)
	-- In the order kept, so a region attached to another comes after it.
	for i = 1, #ours do
		local k = kept[ours[i]]
		if k then Seated(ours[i], k) end
	end
	local dying, n = S.dying, 0
	for _, u in pairs(of) do
		if u.pass ~= S.pass then
			n = n + 1
			dying[n] = u
		end
	end
	for i = 1, n do
		local u = dying[i]
		dying[i] = nil
		of[u.stand], byUnit[u.unit] = nil, nil
		u.unit:Free()
	end
	local rising = S.rising
	for i = 1, #rising do
		L.Raise(rising[i].unit)
		rising[i] = nil
	end
end

-- A closed edit box sits one step over its window's lines, on their strata. One you type in is the game's.
local function Box(frame)
	local box = frame.editBox
	if type(box) ~= "table" then return end
	local strata, under = box:GetFrameStrata(), frame:GetFrameStrata()
	if issecretvalue(strata) or issecretvalue(under) or strata == O.TYPING or under ~= O.STRATA then return end
	if InCombatLockdown() and box:IsProtected() then return end
	if strata ~= O.STRATA then L.Stratum(box, O.STRATA) end
	local level, lines = LevelOf(box), LevelOf(frame)
	if level and lines and level ~= lines + O.BOX - O.LINES then box:SetFrameLevel(lines + O.BOX - O.LINES) end
end

-- Puts back any level or strata something else has set since: each stand, the game's frames and the edit boxes.
local function Verify()
	local fight = InCombatLockdown()
	for _, u in pairs(of) do u.ok = L.Again(u.unit) == true end
	for region, k in pairs(kept) do
		if k.theirs and k.u and k.u.ok and not (fight and region:IsProtected()) then
			local strata = region:GetFrameStrata()
			if not issecretvalue(strata) and strata ~= O.STRATA then L.Stratum(region, O.STRATA) end
		end
	end
	for _, u in pairs(of) do
		for i = 1, #u.frames do Box(u.frames[i]) end
	end
end

function O.Settle()
	if not on then return end
	S.stale = false
	Stands()
	L.Settle()
	Verify()
	Shield()
end
-- The old name, still used by callers.
O.Apply = O.Settle

function O.Level(frame, at)
	if type(frame) == "function" then frame = frame() end
	local u = frame and (frame == DOCK and of[DOCK] or home[frame])
	if u then return u.unit:Level(at) end
	return L.BANDS.screen.floor + at
end

function O.Keep(region, frame, at, fixed, after)
	local k = kept[region]
	if not k then
		k = {}
		kept[region] = k
		ours[#ours + 1] = region
	end
	k.frame, k.at, k.fixed, k.after = frame, at, fixed, after
	if on then Seated(region, k) end
end

function O.Forget(region)
	local k = kept[region]
	if not k or k.theirs then return end
	kept[region] = nil
	for i = #ours, 1, -1 do
		if ours[i] == region then table.remove(ours, i) end
	end
	if k.u then k.u.unit:Forget(region) end
end

function O.Ground(under, frame)
	local shield = grounds[frame]
	if not shield then
		shield = CreateFrame("Frame", nil, under)
		shield:SetPoint("TOPLEFT", frame.Background, "TOPLEFT")
		shield:SetPoint("BOTTOMRIGHT", frame.Background, "BOTTOMRIGHT")
		shield:EnableMouse(false)
		shield.on, shield.frame = false, frame
		-- under draws the solid patches. solid holds them. m is where its ground was last measured.
		shield.under, shield.solid, shield.m = under, {}, {}
		grounds[frame] = shield
		under:HookScript("OnSizeChanged", S.Sized)
	end
	O.Keep(under, frame, 0)
	O.Keep(shield, frame, 0)
	O.Stir()
end

function O.Press(frame)
	if not (on and frame) then return end
	if InCombatLockdown() then
		S.owed = frame
		if S.stale then O.Settle() end
		return
	end
	if S.stale then O.Settle() end
	local u = home[frame]
	if u and L.Raise(u.unit) then Shield() end
end

function O.Stir()
	S.stale = true
	if on then driver:Wake() end
end

function O.Each(frame, fn)
	local u = on and frame and home[frame]
	if not u then return end
	for region, k in pairs(kept) do
		if k.u == u then fn(region) end
	end
end

-- Raises a window's stand over every piece for a while, keeping its place in the order. A carried window is offered
-- a place on it. One at a time, so the last one brought goes back first.
function O.Bring(frame)
	O.Back()
	local u = on and frame and home[frame]
	if u and L.Bring(u.unit) then S.brought = u.unit end
end

function O.Back()
	local unit = S.brought
	if not unit then return end
	S.brought = nil
	L.Back(unit)
end

-- True when the game raised a window's lines since they were placed. Not checked in combat, when a
-- pressed stand isn't raised.
local function Moved()
	if InCombatLockdown() then return false end
	for _, u in pairs(of) do
		local frames, at = u.frames, u.unit:Level(O.LINES)
		for i = 1, #frames do
			local level = LevelOf(frames[i])
			if level and level ~= at then return true end
		end
	end
	return false
end
S.Moved = Moved

-- Returns nil when everything is at its kept level. In combat a stand holds together wherever it is. It's only wrong
-- then when part of it left the rest.
function O.Wrong()
	if not on then return nil end
	local fight, bases = InCombatLockdown(), S.bases
	wipe(bases)
	for region, k in pairs(kept) do
		local u = k.u
		local strata, level = region:GetFrameStrata(), LevelOf(region)
		if u and level and not issecretvalue(strata) then
			local base = u.unit:Level(0)
			if fight then
				bases[u] = bases[u] or level - k.at
				base = bases[u]
			end
			if level ~= base + k.at or (strata ~= O.STRATA and not fight) then
				local name = region.GetName and region:GetName()
				return ("%s at %s %s, kept at %s %d"):format(name or "a region of the chat's", tostring(strata), tostring(level),
					O.STRATA, base + k.at)
			end
		end
	end
	return nil
end

-- The game resets a tab's strata when it's handed to or from the dock.
local function Handed()
	if on then O.Settle() end
end

-- The game puts a closed edit box under the chat's strata.
local function Closed(box)
	local frame = on and boxOf[box]
	if frame then Box(frame) end
end

local function Typing(frame)
	local box = frame.editBox
	if type(box) ~= "table" then return end
	local strata = box:GetFrameStrata()
	S.typing[box] = not issecretvalue(strata) and strata == O.TYPING or nil
end

-- Puts an edit box back in the game's strata: one for a box you type in, another for a closed one.
local function BoxBack(frame)
	local box = frame.editBox
	if type(box) ~= "table" or (InCombatLockdown() and box:IsProtected()) then return end
	L.Stratum(box, S.typing[box] and O.TYPING or O.IDLE)
end

-- Gives the game's frames back. The dock goes first, then the windows and what sits by them.
local function GiveBack()
	O.Back()
	ChatFrameUtil.ForEachChatFrame(Typing)
	local dock = of[DOCK]
	if dock then dock.unit:Free() end
	for _, u in pairs(of) do
		if u ~= dock then u.unit:Free() end
	end
	wipe(of)
	wipe(byUnit)
	wipe(home)
	for region, k in pairs(kept) do
		if k.theirs then
			kept[region] = nil
		else
			k.u, k.put = nil, nil
		end
	end
	ChatFrameUtil.ForEachChatFrame(BoxBack)
	wipe(S.typing)
end

local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", Shy.Clocked("chat: the window pressed comes up", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		-- Raise the window pressed in combat, then settle what combat held in place.
		local up = S.owed
		S.owed = nil
		if up then O.Press(up) end
		O.Settle()
		return
	end
	-- Mouse released. A window may have been dropped onto another, and nothing is carried now.
	if S.held and not IsMouseButtonDown("LeftButton") then S.held, S.heldBox = nil, nil end
	driver:Wake()
end))
driver = Shy.Driver(watch, "chat: the windows put in order", function()
	if not on then return false end
	-- Runs on mouse up too, so whatever the game raised goes back in its stand.
	if S.stale or S.Moved() then O.Settle() else Shield() end
	return false
end)

-- The order raised or lowered a stand itself. Its grounds check what they lie on now.
Shy:On("SHY_LAYERS", function(unit)
	local u = on and unit and byUnit[unit]
	if not u then return end
	-- A closed edit box belongs to the screen, so raise it with its window's lines.
	for i = 1, #u.frames do Box(u.frames[i]) end
	driver:Wake()
end)

-- The mouse picked up a screen piece to move or size it: the chat itself, or a chat window by its edges.
Shy:On("SHY_HUD_MOVING", function(box)
	if not (on and box) then return end
	local Look = ns.Look
	local frame = Look.IsChat and Look.IsChat(box) and DEFAULT_CHAT_FRAME or box.foreign
	if not (frame and grounds[frame]) then return end
	O.Carry(frame)
	S.heldBox = box
end)
-- ... and put it down, or it moved without the mouse (a layout, a size picked). Check the grounds where they are.
for _, word in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_STILL", "SHY_HUD_RESIZED", "SHY_HUD_RELAID", "SHY_HUD_SCALED" }) do
	Shy:On(word, function(box)
		if not on then return end
		-- These fire while the mouse still holds it. Release it with the mouse.
		if S.heldBox and box == S.heldBox and not IsMouseButtonDown("LeftButton") then O.Carry(nil) end
		driver:Wake()
	end)
end

function O.Stand(up)
	up = up == true
	if up and not S.hooked then
		S.hooked = true
		hooksecurefunc("FCFDock_AddChatFrame", Handed)
		hooksecurefunc("FCFDock_RemoveChatFrame", Handed)
		hooksecurefunc(ChatFrameUtil, "DeactivateChat", Closed)
	end
	if up == on then
		if up then O.Settle() end
		return
	end
	on = up
	if up then
		watch:RegisterEvent("GLOBAL_MOUSE_UP")
		watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		O.Settle()
		return
	end
	watch:UnregisterEvent("GLOBAL_MOUSE_UP")
	watch:UnregisterEvent("PLAYER_REGEN_ENABLED")
	driver:Rest()
	S.owed, S.held, S.heldBox, S.loose = nil, nil, nil, false
	GiveBack()
	for _, shield in pairs(grounds) do
		if shield.on then
			shield.on = false
			shield:EnableMouse(false)
		end
	end
	Clear()
end

-- For tests. Returns the stands lowest first, their records, what is kept and the grounds.
function O.State()
	local list = {}
	for stand in pairs(of) do list[#list + 1] = stand end
	table.sort(list, function(a, b) return of[a].unit:Level(0) < of[b].unit:Level(0) end)
	return list, of, kept, grounds
end
