-- Shy.Grid: the grid under what you move or size. Faint lines in the accent, a stronger one every fourth, and the
-- screen's middle lines lit with a ruler's ticks along them. Near the mouse the lines come up brighter. It lies
-- under every window and piece and over the world. It is off until switched on ("Grid while moving"). On, it shows
-- only while something is in your hand, dragged or sized, and for a moment after its spacing changes: never at
-- rest, in Edit Mode or out of it. What is moved goes a little see-through, so the grid shows behind it. A dragged
-- box let go near a line snaps its edge or its middle to it (HUD.lua, Grip.lua). With Shift held nothing snaps, and
-- the grid stays to place by. Off, none of it shows and nothing lands on its lines.
--
--   Shy.Grid.Show(key)   Shy.Grid.Hide(key)   -- "drag", "preview": it shows while any key holds it
--   local step, x, y = Shy.Grid.Lines()       -- its spacing and its middle, in UIParent units: lines at x + k * step
--   Shy.Grid.Snaps()                          -- what is moved snaps to it now: the grid on, its Snap on, no Shift held
--   Shy.Grid.See(frame, on)                   -- a frame goes see-through while it is moved, and comes back
--   Shy.Grid.Warm()                           -- made ahead in turns (Edit Mode opening), so a pickup finds it there
--
-- Made in turns as Edit Mode opens, else the first time it shows. Laid again only when its spacing, the screen or
-- your color changes. Its lines are one flat color: a guide up only while you move something wears no ramp. While it
-- shows, one clock moves the bright patch to the mouse and runs the fades; hidden, nothing runs.
local Shy = Shy
local UI, Theme, B = Shy.UI, Shy.Theme, Shy.Brand
local core = Shy.core
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

local Grid = {}
Shy.Grid = Grid

local G = {
	MAJOR = 4,                  -- every fourth line from the middle is a strong one
	MINOR_A = 0.06, MAJOR_A = 0.13,   -- the lines' strength
	NEAR = 2.6,                 -- how much brighter they are by the mouse
	LENS = 560,                 -- how wide that brighter patch is
	MIDDLE_A = 0.85,            -- the middle lines: one crisp pixel each
	TICK = 5, TICK_MAJOR = 9, TICK_A = 0.5,   -- the ruler's ticks along them
	IN = 0.12, OUT = 0.25,      -- seconds fading in and out
	SEE = 0.85,                 -- a moved window's alpha, of its own
	PREVIEW = 1.6,              -- seconds it shows after its spacing changes
	LEAST = 16, MOST = 128,     -- the spacing it may have
	MOVING = { drag = true },   -- what "Grid while moving" holds back
	TURN = 3, TURN_LINES = 48,  -- made ahead: milliseconds and lines a frame
}

local holds = {}       -- key -> true while it holds the grid up
local root             -- the grid, once built
local rootOn = false   -- avoids root:IsShown() widget calls on every cursor step
local lines, lens, ticks = {}, {}, {}
local laid             -- "step width height" it was laid at, in the color `tint`
-- The lines to lay, kept between turns: plan.vertical[i], plan.along[i], plan.strong[i]; plan.done laid so far
-- for plan.at, in plan.r, plan.g, plan.b.
local plan = { vertical = {}, along = {}, strong = {}, n = 0, done = 0 }
local tint = {}
local level, target = 0, 0
local seen = {}        -- frame -> { base = its alpha, level, target, set = the alpha we gave it }
local preview          -- the last preview asked for
local driver = CreateFrame("Frame")

local function Db() return core.db and core.db.grid end

local function Spacing()
	local d = Db()
	local step = d and tonumber(d.step) or 32
	return max(G.LEAST, min(G.MOST, step))
end

-- Beside Edit Mode the game's own Grid, spacing and Snap boxes are the switches, and ours stand down: one thing,
-- one switch. Read when first asked after the movers come out and as each drag begins, never written.
local theirs = { on = false }
local function Theirs(fresh)
	local hud = Shy.HUD
	theirs.on = hud ~= nil and hud.IsAlongside ~= nil and hud.IsAlongside() == true
	if not theirs.on or not (fresh or theirs.stale) then return end
	theirs.stale = false
	theirs.grid, theirs.snap, theirs.step = false, false, nil
	local S = Enum.EditModeAccountSetting
	for _, entry in ipairs(C_EditMode.GetAccountSettings()) do
		if entry.setting == S.ShowGrid then
			theirs.grid = entry.value ~= 0
		elseif entry.setting == S.EnableSnap then
			theirs.snap = entry.value ~= 0
		elseif entry.setting == S.GridSpacing then
			theirs.step = entry.value
		end
	end
end
Shy:On("SHY_HUD_LAYOUT", function() theirs.stale = true end)

function Grid.Lines()
	Theirs()
	return theirs.on and theirs.step or Spacing(), UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
end

-- Nothing snaps now: Shift is held, or Edit Mode is open with its Snap box off.
function Grid.Free()
	Theirs()
	return IsShiftKeyDown() or (theirs.on and not theirs.snap)
end

-- What is moved snaps to the grid's lines now. Beside Edit Mode: its Snap box on and its grid showing.
function Grid.Snaps()
	Theirs()
	if theirs.on then return theirs.snap and theirs.grid and theirs.step ~= nil and not IsShiftKeyDown() end
	-- (Nothing lands on a line that isn't shown.)
	local d = Db()
	return d ~= nil and d.shown ~= false and d.snap ~= false and not IsShiftKeyDown()
end

local function Build()
	root = CreateFrame("Frame", nil, UIParent)
	root:SetAllPoints()
	root:SetFrameStrata("BACKGROUND")
	root:SetFrameLevel(2)
	root:SetAlpha(0)
	root:Hide()
	-- The brighter patch by the mouse: a second set of lines seen through a soft round.
	root.lens = root:CreateMaskTexture()
	root.lens:SetTexture(B.GLOW, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	root.lens:SetSize(G.LENS, G.LENS)
	root.lens:SetPoint("CENTER")
	-- The middle lines: one crisp pixel each, brighter than the rest. They and their ticks stand on a frame of
	-- their own.
	root.middle = CreateFrame("Frame", nil, root)
	root.middle:SetAllPoints()
	root.midV, root.midH = root.middle:CreateTexture(nil, "OVERLAY"), root.middle:CreateTexture(nil, "OVERLAY")
end

local function Take(pool, i, layer, masked)
	local t = pool[i]
	if not t then
		t = (pool == ticks and root.middle or root):CreateTexture(nil, layer)
		if masked then t:AddMaskTexture(root.lens) end
		pool[i] = t
	end
	t:ClearAllPoints()
	t:Show()
	return t
end

-- Lines out from the middle each way, so the middle is always a line and the grid is the same on both sides.
local function Plan(step, w, h)
	local n, cx, cy = 0, w / 2, h / 2
	local vertical, along, strong = plan.vertical, plan.along, plan.strong
	local function Add(v, at, s)
		n = n + 1
		vertical[n], along[n], strong[n] = v, at, s
	end
	for k = 1, ceil(cx / step) do
		local s = k % G.MAJOR == 0
		if cx - k * step >= 0 then Add(true, cx - k * step, s) end
		if cx + k * step <= w then Add(true, cx + k * step, s) end
	end
	for k = 1, ceil(cy / step) do
		local s = k % G.MAJOR == 0
		if cy - k * step >= 0 then Add(false, cy - k * step, s) end
		if cy + k * step <= h then Add(false, cy + k * step, s) end
	end
	plan.n, plan.done = n, 0
end

-- Every line on whole screen pixels: one laid across half a pixel is drawn blurred over two.
local function Pixel(v) return PixelUtil.GetNearestPixelSize(v, plan.scale) end

-- Line i of the plan, its brighter twin by the mouse and its tick on the middle line it crosses.
local function Put(i)
	local w, h, px, r, g, b = plan.w, plan.h, plan.px, plan.r, plan.g, plan.b
	local vertical, strong = plan.vertical[i], plan.strong[i]
	local alpha = strong and G.MAJOR_A or G.MINOR_A
	local along = Pixel(plan.along[i])
	for pass = 1, 2 do
		local t = pass == 1 and Take(lines, i, "ARTWORK") or Take(lens, i, "ARTWORK", true)
		if vertical then
			t:SetSize(px, h)
			t:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", along, 0)
		else
			t:SetSize(w, px)
			t:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, along)
		end
		t:SetColorTexture(r, g, b, pass == 1 and alpha or min(1, alpha * G.NEAR))
	end
	local tick = Take(ticks, i, "OVERLAY")
	local long = strong and G.TICK_MAJOR or G.TICK
	if vertical then
		tick:SetSize(px, long)
		tick:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", along, Pixel(h / 2 - long / 2))
	else
		tick:SetSize(long, px)
		tick:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", Pixel(w / 2 - long / 2), along)
	end
	tick:SetColorTexture(r, g, b, G.TICK_A)
end

-- Laid as the spacing, the screen and your color stand now. `most` lines this time and no later than `stop` (nil:
-- all of it). True once the whole grid is laid.
local function Lay(most, stop)
	local step, w, h = Spacing(), UIParent:GetWidth(), UIParent:GetHeight()
	local r, g, b = Theme.AccentSolid()
	local at = step .. " " .. floor(w) .. " " .. floor(h)
	if laid == at and tint[1] == r and tint[2] == g and tint[3] == b then return true end
	if plan.at ~= at or plan.r ~= r or plan.g ~= g or plan.b ~= b then
		laid = nil
		plan.at, plan.r, plan.g, plan.b, plan.w, plan.h = at, r, g, b, w, h
		plan.scale = UIParent:GetEffectiveScale()
		plan.px = PixelUtil.GetNearestPixelSize(1, plan.scale, 1)
		Plan(step, w, h)
		root.midV:SetSize(plan.px, h)
		root.midV:ClearAllPoints()
		root.midV:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", Pixel(w / 2), 0)
		root.midH:SetSize(w, plan.px)
		root.midH:ClearAllPoints()
		root.midH:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, Pixel(h / 2))
		root.midV:SetColorTexture(r, g, b, G.MIDDLE_A)
		root.midH:SetColorTexture(r, g, b, G.MIDDLE_A)
	end
	local n, put = plan.n, 0
	while plan.done < n do
		if most and (put >= most or debugprofilestop() > stop) then return false end
		plan.done = plan.done + 1
		Put(plan.done)
		put = put + 1
	end
	for i = n + 1, #lines do
		lines[i]:Hide()
		lens[i]:Hide()
	end
	for i = n + 1, #ticks do ticks[i]:Hide() end
	laid, tint[1], tint[2], tint[3] = at, r, g, b
	return true
end

-- Toward `to` from `from`, by the fade's seconds.
local function Toward(from, to, elapsed)
	if from < to then return min(to, from + elapsed / G.IN) end
	return max(to, from - elapsed / G.OUT)
end

-- Moves the bright lens mask to the cursor (screen pixels). Called on show, during fades/preview,
-- and by drag/resize drivers while the mouse moves so the grid driver can rest once faded in.
function Grid.Cursor(x, y)
	if not rootOn then return end
	if not x then x, y = GetCursorPosition() end
	local s = plan.scale or UIParent:GetEffectiveScale()
	x, y = x / s, y / s
	if x ~= root.lensX or y ~= root.lensY then
		root.lensX, root.lensY = x, y
		root.lens:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
	end
end

local Run

local function Step(_, elapsed)
	if rootOn then
		if level ~= target or holds.preview then Grid.Cursor() end
		if level ~= target then
			level = Toward(level, target, elapsed)
			root:SetAlpha(level)
		end
		if level == 0 and target == 0 then
			rootOn = false
			root:Hide()
		end
	end
	for frame, w in pairs(seen) do
		local now = frame:GetAlpha()
		if issecretvalue(now) or abs(now - w.set) > 0.01 then
			seen[frame] = nil   -- alpha changed externally; stop controlling it
		elseif w.level ~= w.target or w.target == 0 then
			w.level = Toward(w.level, w.target, elapsed)
			if w.level == 0 and w.target == 0 then
				frame:SetAlpha(w.base)
				seen[frame] = nil
			else
				w.set = w.base * (1 - (1 - G.SEE) * w.level)
				frame:SetAlpha(w.set)
			end
		end
	end
	Run()
end
local clocked = Shy.Clocked("grid: fading and following the mouse", Step)

-- Updates target alpha and enables OnUpdate only while a fade or preview is active.
function Run()
	local up = next(holds) ~= nil
	target = up and 1 or 0
	local busy = rootOn and (level ~= target or (level == 0 and target == 0) or holds.preview == true)
	if not busy then
		for _, w in pairs(seen) do
			if w.level ~= w.target or w.target == 0 then
				busy = true
				break
			end
		end
	end
	if busy then
		if not driver.on then
			driver.on = true
			driver:SetScript("OnUpdate", clocked)
		end
	elseif driver.on then
		driver.on = nil
		driver:SetScript("OnUpdate", nil)
	end
	local listen = up
	if listen ~= driver.listening then
		driver.listening = listen
		if listen then driver:RegisterEvent("MODIFIER_STATE_CHANGED") else driver:UnregisterEvent("MODIFIER_STATE_CHANGED") end
	end
end

function Grid.Show(key)
	if key ~= "drag" and key ~= "preview" then return end
	Theirs(key == "drag")
	if theirs.on then return end   -- Edit Mode draws its own grid
	local d = Db()
	if G.MOVING[key] and d and d.shown == false then return end
	holds[key] = true
	if not root then Build() end
	Lay()
	rootOn = true
	root:Show()
	Grid.Cursor()
	Run()
end

-- Made ahead, a few lines a frame: what a pickup would show is there before it. Nothing while it is off, or beside
-- the game's Edit Mode (which draws its own).
local warm = CreateFrame("Frame")
warm.run = Shy.Driver(warm, "grid: made ahead, in turns", function()
	-- (Not in the frame it is asked in: Edit Mode lays every name then.)
	if warm.fresh then
		warm.fresh = nil
		return true
	end
	if not root then
		Build()
		return true
	end
	return not Lay(G.TURN_LINES, debugprofilestop() + G.TURN)
end)
function Grid.Warm()
	Theirs()
	if theirs.on then return end
	local d = Db()
	if d and d.shown == false then return end
	if not warm.run:Awake() then warm.fresh = true end
	warm.run:Wake()
end

function Grid.Hide(key)
	if not holds[key] then
		Run()
		return
	end
	holds[key] = nil
	Run()
end

function Grid.See(frame, on)
	if not frame then return end
	local w = seen[frame]
	if on then
		local d = Db()
		if d and d.see == false then return end
		if w then
			w.target = 1
		else
			if frame:IsForbidden() or (InCombatLockdown() and frame:IsProtected()) then return end
			local alpha = frame:GetAlpha()
			if issecretvalue(alpha) then return end
			seen[frame] = { base = alpha, level = 0, target = 1, set = alpha }
		end
	elseif w then
		w.target = 0
	end
	Run()
end

-- A moment of the grid, to see a new spacing on the screen.
local function Preview()
	local mine = {}
	preview = mine
	Grid.Show("preview")
	C_Timer.After(G.PREVIEW, function()
		if preview == mine then Grid.Hide("preview") end
	end)
end

driver:SetScript("OnEvent", function(_, event)
	if event == "MODIFIER_STATE_CHANGED" then
		Run()
	else
		laid, plan.at, plan.scale = nil, nil, nil
		if rootOn then Lay() end
	end
end)
driver:RegisterEvent("UI_SCALE_CHANGED")
driver:RegisterEvent("DISPLAY_SIZE_CHANGED")

-- "Grid while moving" switched off with something in your hand: the grid goes at once.
function Grid.Switched()
	local d = Db()
	if d and d.shown == false then Grid.Hide("drag") end
end

core:Settings({
	{ section = "Moving and sizing" },
	{ key = "editMode", label = "Edit Mode", words = "layout arrange move unlock blizzard default",
		items = { { value = "ours", text = "Ours" }, { value = "game", text = "The game's" } },
		shown = function() return not Shy.Bare() end,
		apply = function()
			local hud = Shy.HUD
			if hud and hud.IsUnlocked() and not hud.IsAlongside() then hud.SetUnlocked(false) end
		end,
		desc = "Which Edit Mode opens when you ask for it. Ours moves everything in one place. The game's stays as it ships." },
	{ key = "grid.shown", label = "Grid while moving", words = "align snap lines drag layout ruler",
		apply = function()
			Grid.Switched()
			if Db().shown then Preview() end
		end,
		desc = "A grid shows under what you move or size, so you can line things up." },
	{ key = "grid.step", label = "Grid spacing", min = G.LEAST, max = 96, step = 8, sub = true, words = "grid size gap",
		apply = Preview,
		desc = "How far apart its lines are. Its middle lines stay on the middle of your screen." },
	{ key = "grid.snap", label = "Snap to the grid", sub = true, words = "align magnet lines",
		desc = "What you move lands on a line when you let go near one. Hold Shift to place it freely." },
	{ key = "grid.see", label = "See-through while moving", words = "transparent fade alpha window",
		desc = "A window goes a little see-through while you move or size it." },
	{ id = "grid.stick", kind = "toggle", label = "Pieces stick together", words = "dock attach anchor glue follow layout",
		get = function() return Db().stick ~= false end,
		set = function(on) Db().stick = on and true or false end,
		default = true, apply = function() end,
		desc = "In Edit Mode, a piece you drop against another's side stays with it when that one moves." },
	{ id = "layout.key", label = "Edit Mode key", words = "bind hotkey shortcut keybind arrange move unlock",
		says = function()
			local key = Shy.HUD.Key
			if not key then return nil end
			if key.Listening() then return "Press a key. Esc keeps it, Delete clears it" end
			return key.Says() or key.Text() or "No key yet"
		end,
		button = function() return Shy.HUD.Key and Shy.HUD.Key.Listening() and "Cancel" or "Set key" end,
		shown = function() return Shy.HUD.Key ~= nil end,
		run = function() Shy.HUD.Key.Listen() end,
		desc = "The key that lets you move your pieces. It's in the game's Key Bindings too." },
})
