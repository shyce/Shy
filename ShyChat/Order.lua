-- Which chat window stands over which, and over the pieces of the screen. The order itself is the core's
-- (Shy.Layers): the chat's windows and the screen's pieces are in one, and the one touched last is on top.
--
-- What stands together is one stand: the chat's own windows (the game's dock), a shell's, a window alone. A stand is
-- one unit of that order. Everything of it is in the unit's slot of levels (its ground, its lines, its typing box,
-- its tabs, its tools and what takes their clicks), so nothing of a lower window or piece shows through it.
--
--   O.Keep(region, frame, at[, fixed, after])   region stands `at` levels into the slot of frame's stand. frame: a
--                                               window, or a function giving one. fixed: a region held to its level
--                                               (let go, set, held again). after(): its level changed
--   O.Forget(region)          a region kept no longer
--   O.Ground(under, frame)    a window's ground, at its slot's foot: the frame its panel is drawn on (Look.lua).
--                             Where the window lies over a lower one its ground takes the mouse, and is solid:
--                             a click never reaches what is under it, and nothing of it shows through
--   O.Laid()                  a window's ground changed where it stands, the order didn't: looked at next frame
--   O.Carry(frame)            a window is carried or sized by the mouse: its stand's ground is solid nowhere
--                             until it is let go (nil). Nothing is measured while the mouse moves
--   O.Level(frame, at)        the level that is, as last settled
--   O.Settle()                everything put where it stands, now: each window in its stand's unit, every region
--                             kept with its window, the grounds told what they lie on. Whoever changes what stands
--                             together (a window joined, left, picked, put down, shown, hidden) ends with it
--   O.Press(frame)            its stand comes over everything on the screen, settled at once
--   O.Stir()                  something may have changed, no one knows what: settled next frame
--   O.Stand(up)               the look on or off. Off, the game's frames are as the game had them
--   O.Each(frame, fn)         fn(region) for every region of the stand a window is of
--   O.Bring(frame) / O.Back() its stand over every piece for a while, and back where it stood
--   O.At(x, y)                the window highest at a point of the screen (UIParent's units)
--   O.Wrong()                 nil, or what stands off its level (for whoever looks)
--   O.State()                 for whoever looks at how they stand
--
-- A window's panel can't hang from the window: art on a chat window's child is drawn over the docked tabs. Its
-- frame hangs from the window's parent and is kept at the foot of the window's slot, so nothing of another window
-- comes between a ground and its own words. The row and what takes clicks can't hang from a window either (a row is
-- several windows', a secure button is the screen's): they are kept in the same unit.
-- The game's own frames (its dock, a chat window, its tab) are members of their stand's unit and stay the game's:
-- none is hung from a frame of ours, and each is given back with the look off. A tab goes back where the game
-- stands one now, not where it was found. Where the game sets a layer of theirs again (a tab handed to or from the
-- dock), it is put back at that moment. A window's lines are raised by no press of their own while they are kept:
-- raised, they would stand over the ground of every window above. Should the game move them all the same, they are
-- back in their stand as the mouse is let go.
-- A typing box is the screen's own (the game takes it off its window as it loads). One you type in is the game's
-- to raise: over everything. Closed, the game stands it under the chat's layer: it is put back a step over its
-- window's lines.
--
-- In a fight the order holds. What takes a tab's clicks can't be moved then, so nothing else of a window is: a
-- window raised without it would leave its tabs dead until the fight ended. The window you pressed comes up as the
-- fight ends. A window that first shows in a fight stands under the others until then.
local _, ns = ...
local Shy = Shy
local L = Shy.Layers

-- Into a slot, as the game stands them on its own layers: the dock under its windows, a docked tab on it, a window's
-- lines, its typing box, then the tab of a window alone and everything of ours on a header (Row.lua, Window.lua).
-- FIRST, APART: where the chat's own and a window out of it start among the pieces, before any is touched.
local O = { DOCK = 4, DOCKED = 5, LINES = 7, BOX = 8, TAB = 10, FIRST = 60, APART = 70 }
ns.Order = O
O.TYPING = "DIALOG"                -- where the game stands a box you type in
O.IDLE = "LOW"                     -- ... and one you don't

local kept = setmetatable({}, { __mode = "k" })       -- region -> how it stands: { frame, at, fixed, after, theirs, u }
local grounds = setmetatable({}, { __mode = "k" })    -- chat window -> what takes the mouse on its ground

if not L then
	-- (A core without its order: the chat's windows stand as the game has them.)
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
O.TOP = L.BANDS.window.floor       -- the first level over every chat window: the screen's windows start there

local DOCK = {}                                       -- the chat's own windows: one stand
local on = false
local ours = {}                                       -- the regions of ours, in the order they were first kept
local of = {}                                         -- stand -> { stand, unit, frames }
local byUnit = setmetatable({}, { __mode = "k" })     -- the core's unit -> the same
local home = setmetatable({}, { __mode = "k" })       -- chat window -> what it stood in at the last look
local tabOf = setmetatable({}, { __mode = "k" })      -- a window's tab -> the window
local boxOf = setmetatable({}, { __mode = "k" })      -- a typing box -> its window
local seen = { n = 0, frame = {}, l = {}, b = {}, r = {}, t = {}, at = {} }   -- the windows in sight, where they are
-- stale: something changed since the last settle. owed: the window pressed in a fight. held: the window the mouse
-- carries (heldBox: as a piece of the screen's). loose: a window was sized, its grounds not looked at since.
local S = { stale = true, owed = nil, hooked = false, pass = 0, now = {}, live = {}, rising = {}, dying = {}, opts = {},
	typing = setmetatable({}, { __mode = "k" }), bases = {}, held = nil, heldBox = nil, loose = false, look = 0 }
local driver
local max, min, abs = math.max, math.min, math.abs

local function LevelOf(region)
	local level = region:GetFrameLevel()
	if issecretvalue(level) then return nil end
	return level
end

---------------------------------------------------------------------------
-- Where a window is on the screen
---------------------------------------------------------------------------

-- A window in sight: its ground and its header, in UIParent's units.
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

-- (By the level its lines have now: in a fight a window pressed is not yet where the order has it.)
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

-- A panel is see-through by the Background setting, so a lower window's words would show through an upper one's
-- ground. Where a window's ground lies on a lower window's panel it is solid: plain patches in the ground's own
-- color, drawn on its panel's frame just under the fill. Laid as the grounds are looked at, set only when changed.
-- NEAR: closer than this is the same place. FLOOR: the lowest sublevel there is. POINT: where a patch's far corner
-- hangs from, by whether it reaches its ground's own foot and right side: it follows the edge it reaches.
-- REACH: a panel stands out past its window's lines (a column, the typing row). Only windows this near one another
-- are measured: a window clear of the others costs nothing.
local SOLID = {
	NEAR = 0.01, FLOOR = -8, REACH = 80,
	POINT = { [false] = { [false] = "TOPLEFT", [true] = "TOPRIGHT" }, [true] = { [false] = "BOTTOMLEFT", [true] = "BOTTOMRIGHT" } },
}

-- A region's edges in UIParent's units, and how many of those a unit of its own is.
local function Span(region)
	local l, b, r, t = region:GetLeft(), region:GetBottom(), region:GetRight(), region:GetTop()
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) then return nil end
	if not (l and b and r and t) then return nil end
	local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * k, b * k, r * k, t * k, k
end

-- A window's ground and its panel's edge as they stand now, measured once a look. m.fill is nil with no panel in
-- sight.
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

-- A window's patches past the first `used` are put away.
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

-- The window's n-th patch over l, b, r, t (UIParent's units, inside its ground).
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

-- Every window in sight: solid where its ground lies on a lower window's panel. The stand in hand is solid nowhere.
local function Solid()
	if S.loose then
		-- (Sized by the mouse: looked at when it is let go.)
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
	-- (A window out of sight keeps none.)
	for _, shield in pairs(grounds) do
		if shield.look ~= look then Unsolid(shield, 0) end
	end
end

-- A window's ground takes the mouse where it lies over a lower window. Clear of the others it lets a click through
-- to the world, as the game's chat does.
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

-- A window's panel changed size: no ground is solid until they are looked at again. That is the next frame, or
-- as the mouse is let go while it sizes one: nothing more is done at each step of it.
S.Sized = Shy.Clocked("chat: a window sized", function()
	if S.loose or not on then return end
	S.loose = true
	Clear()
	driver:Wake()
end)

function O.Laid()
	if on then driver:Wake() end
end

-- The window the mouse carries or sizes, for as long as it does: its stand's ground is solid nowhere. Nil: let go.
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

-- Whether the mouse is on a stand: on a window of it that shows. Asked by the order as the mouse goes down.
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

---------------------------------------------------------------------------
-- The stands
---------------------------------------------------------------------------

-- The stand a window is of. Nil for one alone and out of sight: it is the game's until it shows.
local function StandOf(frame)
	local Sh = ns.Shells
	local sh = Sh and Sh.Of and Sh.Of(frame)
	if sh then return sh end
	if frame.isDocked or frame == DEFAULT_CHAT_FRAME then return DOCK end
	local shown = frame:IsShown()
	if not issecretvalue(shown) and shown ~= true then return nil end
	return frame
end

-- A stand's name in the saved order: the chat's own, a window alone by its number, a shell by its lowest.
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
	-- (A window out on its own that the order has no place for is new: it comes in on top.)
	local new = stand ~= DOCK and stand.GetID ~= nil and not L.Knows(id)
	local u = { stand = stand, frames = {} }
	-- (In a fight what takes a tab's clicks can't be moved, so nothing of a window is: hold.)
	u.unit = L.Piece(nil, { id = id, order = stand == DOCK and O.FIRST or O.APART, hit = Hit, through = true, hold = true })
	of[stand], byUnit[u.unit] = u, u
	if new then S.rising[#S.rising + 1] = u end
	return u
end

-- A tab goes back where the game stands one now, not where it stood when it was taken: on the dock's layer in the
-- dock, on its own out of it (FCFDock_RemoveChatFrame), a level over what it hangs from either way.
local function TabBack(tab)
	local frame, strata = tabOf[tab], O.STRATA
	if frame and frame.isDocked then strata = GeneralDockManager:GetFrameStrata() end
	if not issecretvalue(strata) then L.Stratum(tab, strata) end
	local parent = tab:GetParent()
	local under = parent and LevelOf(parent)
	if under then tab:SetFrameLevel(under + 1) end
end

-- A frame of the game's in its stand's unit: what it had is kept there, to give back. top: one the game raises on a
-- press of its own (a window's lines). Kept, it never is: the order is the stand's, whole.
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

-- ... and one that is the game's alone again.
local function Drop(region)
	local k = kept[region]
	if not (k and k.theirs) then return end
	kept[region] = nil
	if k.u then k.u.unit:Forget(region) end
end

-- A region of ours in the unit of the window it is kept by. One whose window stands nowhere is in none.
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
			-- (What it stood in is no more: this stands where that did.)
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
		Theirs(tab, frame, frame.isDocked and O.DOCKED or O.TAB, u, TabBack)
	end
	if type(frame.editBox) == "table" then boxOf[frame.editBox] = frame end
end

-- Every window in its stand's unit, and everything kept with its window. A stand left with no window is no unit.
local function Stands()
	S.pass = S.pass + 1
	wipe(S.now)
	wipe(S.live)
	for _, u in pairs(of) do wipe(u.frames) end
	S.live[DOCK] = true
	-- (The game's dock first: the chat's own row hangs from it, and its tabs.)
	local dock = of[DOCK] or Made(DOCK)
	dock.pass = S.pass
	Theirs(GeneralDockManager, DOCK, O.DOCK, dock)
	ChatFrameUtil.ForEachChatFrame(Where)
	ChatFrameUtil.ForEachChatFrame(Seat)
	-- (In the order they were kept: what hangs from another comes after it.)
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

-- A typing box closed stands a step over its window's lines, on their layer. One you type in is the game's.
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

-- Whatever set a level or a layer since: each stand stood again, the game's frames on the layer, the boxes.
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
-- (The name it had: whoever asked for it still gets it.)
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

-- A region of ours is its own again: whoever kept it places it.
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
		-- under: what the solid patches are drawn on. solid: the patches. m: where its ground was last found.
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

-- Every region of the stand a window is of, the game's and ours: fn(region).
function O.Each(frame, fn)
	local u = on and frame and home[frame]
	if not u then return end
	for region, k in pairs(kept) do
		if k.u == u then fn(region) end
	end
end

-- A window's stand over every piece for a while, its place in the order kept: a carried window is offered a place
-- on it. And back where it stood.
-- (One at a time: the one brought before goes back first.)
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

-- Whether the game moved a window's lines since they were stood: a raise of its own. Not asked in a fight, where
-- a stand pressed waits where it was.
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

-- What stands off its level, for whoever looks: nil when all is where it is kept. (In a fight a stand holds
-- together wherever it stood: it is off only when something of it left the rest.)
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

---------------------------------------------------------------------------
-- The look on and off, and what the game does by itself
---------------------------------------------------------------------------

-- The game set a layer of its own again: a tab handed to the dock or back to the screen.
local function Handed()
	if on then O.Settle() end
end

-- ... a typing box closed: the game stands it under the chat's layer.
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

-- (One you type in is where the game stands it. Any other goes where the game stands one closed.)
local function BoxBack(frame)
	local box = frame.editBox
	if type(box) ~= "table" or (InCombatLockdown() and box:IsProtected()) then return end
	L.Stratum(box, S.typing[box] and O.TYPING or O.IDLE)
end

-- The game's frames as the game has them: the dock first, then the windows and what stands by them.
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
		-- (The window pressed in the fight, and what the fight held where it stood.)
		local up = S.owed
		S.owed = nil
		if up then O.Press(up) end
		O.Settle()
		return
	end
	-- (The mouse let go: a window may have been moved onto another. Nothing is carried any more.)
	if S.held and not IsMouseButtonDown("LeftButton") then S.held, S.heldBox = nil, nil end
	driver:Wake()
end))
driver = Shy.Driver(watch, "chat: the windows put in order", function()
	if not on then return false end
	-- (Looked at as the mouse is let go: whatever the game raised by itself is back in its stand.)
	if S.stale or S.Moved() then O.Settle() else Shield() end
	return false
end)

-- A stand came up or was put down by the order itself: the grounds are told what they lie on now.
Shy:On("SHY_LAYERS", function(unit)
	local u = on and unit and byUnit[unit]
	if not u then return end
	-- (A closed typing box is the screen's: it comes up with its window's lines.)
	for i = 1, #u.frames do Box(u.frames[i]) end
	driver:Wake()
end)

-- A piece of the screen's is taken up by the mouse to move or size: the chat itself, or a chat window by its edges.
Shy:On("SHY_HUD_MOVING", function(box)
	if not (on and box) then return end
	local Look = ns.Look
	local frame = Look.IsChat and Look.IsChat(box) and DEFAULT_CHAT_FRAME or box.foreign
	if not (frame and grounds[frame]) then return end
	O.Carry(frame)
	S.heldBox = box
end)
-- ... and put down, or moved with no mouse (a layout, a size picked): the grounds are looked at where they are.
for _, word in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_STILL", "SHY_HUD_RESIZED", "SHY_HUD_RELAID", "SHY_HUD_SCALED" }) do
	Shy:On(word, function(box)
		if not on then return end
		-- (Said while the mouse still holds it: let go of as the mouse is.)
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

-- The stands, lowest first; each one's unit; what is kept; the grounds.
function O.State()
	local list = {}
	for stand in pairs(of) do list[#list + 1] = stand end
	table.sort(list, function(a, b) return of[a].unit:Level(0) < of[b].unit:Level(0) end)
	return list, of, kept, grounds
end
