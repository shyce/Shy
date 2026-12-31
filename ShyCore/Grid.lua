-- Shy.Grid: the grid that shows while you drag or resize something, if "Grid while moving" is on. It also shows for a
-- moment when you change its spacing. HUD.lua and Grip.lua do the snapping.
--
--   Shy.Grid.Show(key), Shy.Grid.Hide(key)   key: "drag" or "preview". The grid shows while either is on
--   Shy.Grid.Lines() -> step, x, y            its spacing and the center of the screen, in UIParent units. Lines are at
--                                             x + k * step and y + k * step
--   Shy.Grid.Snaps()                          true if pieces snap to its lines now
--   Shy.Grid.Free()                           true if nothing should snap to anything: Shift is held, or the game's
--                                             Edit Mode is open with Snap off
--   Shy.Grid.See(frame, on)                   fades a frame a little while it's moved
--   Shy.Grid.Cursor(x, y)                     moves the bright patch to the mouse, in screen pixels. Drag and resize
--                                             code calls it, so the grid needs no OnUpdate once it has faded in
--   Shy.Grid.Switched()                       call after "Grid while moving" is turned off, in case the grid is showing
--   Shy.Grid.Warm()                           builds it ahead of the first drag, over several frames
--
-- The lines use the plain accent color, never the gradient. In a look with the game's art (UI.LookGameArt) they have the
-- colors and width of the grid in the game's Edit Mode, without the bright patch and the ruler ticks.
local Shy = Shy
local UI, Theme, B = Shy.UI, Shy.Theme, Shy.Brand
local core = Shy.core
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

local Grid = {}
Shy.Grid = Grid

local G = {
	MAJOR = 4,                  -- every fourth line from the center is stronger
	MINOR_A = 0.06, MAJOR_A = 0.13,   -- alpha
	NEAR = 2.6,                 -- how many times brighter the lines are near the mouse
	LENS = 560,                 -- width of that bright patch
	MIDDLE_A = 0.85,            -- the two center lines
	TICK = 5, TICK_MAJOR = 9, TICK_A = 0.5,   -- the ruler ticks along the center lines
	-- In a look with the game's art: the width in screen pixels, and a factor for the alpha of the lines between every
	-- fourth one. The spacing is smaller than the game's, so they'd be too much at full strength.
	GAME_WIDE = 1.2, GAME_MINOR = 0.4,
	IN = 0.12, OUT = 0.25,      -- fade seconds
	SEE = 0.85,                 -- a moved frame's alpha, times its normal alpha
	PREVIEW = 1.6,              -- seconds shown after the spacing changes
	LEAST = 16, MOST = 128,     -- spacing limits
	MOVING = { drag = true },   -- the keys that need "Grid while moving" on
	TURN = 3, TURN_LINES = 48,  -- Warm: ms and lines per frame
}

local holds = {}       -- key -> true, from Show
local root             -- the grid's frame, once built
local rootOn = false   -- avoids root:IsShown() widget calls on every cursor step
local lines, lens, ticks = {}, {}, {}
local laid             -- "step width height" of the finished grid, drawn in `tint`
-- Lay's work, kept between frames. Line i is vertical[i] at along[i], and strong[i] marks every fourth. `done` of `n`
-- are placed. `at`, r, g and b are what it's being laid for.
local plan = { vertical = {}, along = {}, strong = {}, n = 0, done = 0 }
local tint = {}
local level, target = 0, 0   -- the grid's fade, 0 to 1
local seen = {}        -- frame -> { base = its normal alpha, level, target, set = the alpha we last set }
local preview          -- the latest Preview's token
local driver = CreateFrame("Frame")

local function Db() return core.db and core.db.grid end

local function Spacing()
	local d = Db()
	local step = d and tonumber(d.step) or 32
	return max(G.LEAST, min(G.MOST, step))
end

-- While the game's Edit Mode is open, its grid, spacing and snap options apply instead of ours. They're read again when
-- Edit Mode opens or a drag starts (`fresh`), and never written.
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

function Grid.Free()
	Theirs()
	return IsShiftKeyDown() or (theirs.on and not theirs.snap)
end

-- Nothing snaps to a grid that isn't shown.
function Grid.Snaps()
	Theirs()
	if theirs.on then return theirs.snap and theirs.grid and theirs.step ~= nil and not IsShiftKeyDown() end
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
	-- The bright patch is a second set of lines (`lens`) behind this mask.
	root.lens = root:CreateMaskTexture()
	root.lens:SetTexture(B.GLOW, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	root.lens:SetSize(G.LENS, G.LENS)
	root.lens:SetPoint("CENTER")
	-- The center lines and the ticks.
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

-- Counts out from the center, so both halves of the screen match.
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

-- A line that isn't on a whole pixel is drawn blurred over two.
local function Pixel(v) return PixelUtil.GetNearestPixelSize(v, plan.scale) end

-- Places line i of the plan, its copy for the bright patch, and its tick.
local function Put(i)
	local w, h, px, r, g, b = plan.w, plan.h, plan.px, plan.r, plan.g, plan.b
	local vertical, strong = plan.vertical[i], plan.strong[i]
	local alpha = strong and G.MAJOR_A or G.MINOR_A
	if plan.game then alpha = plan.a * (strong and 1 or G.GAME_MINOR) end
	local along = Pixel(plan.along[i])
	for pass = 1, plan.game and 1 or 2 do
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
	if plan.game then return end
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

-- Places the lines if the spacing, screen size or color changed. With `most`, it stops after that many lines or at the
-- time `stop` (debugprofilestop). Returns true once all are placed.
local function Lay(most, stop)
	local step, w, h = Spacing(), UIParent:GetWidth(), UIParent:GetHeight()
	local game = UI.LookGameArt()
	local r, g, b, a = nil, nil, nil, 1
	if game then r, g, b, a = EDIT_MODE_GRID_LINE_COLOR:GetRGBA() else r, g, b = Theme.AccentSolid() end
	local at = step .. " " .. floor(w) .. " " .. floor(h) .. (game and " game" or "")
	if laid == at and tint[1] == r and tint[2] == g and tint[3] == b then return true end
	if plan.at ~= at or plan.r ~= r or plan.g ~= g or plan.b ~= b then
		laid = nil
		plan.at, plan.r, plan.g, plan.b, plan.w, plan.h = at, r, g, b, w, h
		plan.scale = UIParent:GetEffectiveScale()
		plan.game, plan.a = game, a
		local wide = game and G.GAME_WIDE or 1
		plan.px = PixelUtil.GetNearestPixelSize(wide, plan.scale, wide)
		Plan(step, w, h)
		root.midV:SetSize(plan.px, h)
		root.midV:ClearAllPoints()
		root.midV:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", Pixel(w / 2), 0)
		root.midH:SetSize(w, plan.px)
		root.midH:ClearAllPoints()
		root.midH:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, Pixel(h / 2))
		local mr, mg, mb, ma = r, g, b, G.MIDDLE_A
		if game then mr, mg, mb, ma = EDIT_MODE_GRID_CENTER_LINE_COLOR:GetRGBA() end
		root.midV:SetColorTexture(mr, mg, mb, ma)
		root.midH:SetColorTexture(mr, mg, mb, ma)
	end
	local n, put = plan.n, 0
	while plan.done < n do
		if most and (put >= most or debugprofilestop() > stop) then return false end
		plan.done = plan.done + 1
		Put(plan.done)
		put = put + 1
	end
	for i = n + 1, #lines do lines[i]:Hide() end
	for i = game and 1 or n + 1, #lens do
		lens[i]:Hide()
		ticks[i]:Hide()
	end
	laid, tint[1], tint[2], tint[3] = at, r, g, b
	return true
end

local function Toward(from, to, elapsed)
	if from < to then return min(to, from + elapsed / G.IN) end
	return max(to, from - elapsed / G.OUT)
end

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
			seen[frame] = nil   -- something else changed its alpha, so leave it alone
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

-- Sets the fade's target, and keeps OnUpdate on only during a fade or preview.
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
	if theirs.on then return end   -- Edit Mode draws a grid already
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

local warm = CreateFrame("Frame")
warm.run = Shy.Driver(warm, "grid: made ahead, in turns", function()
	-- Skip the first frame. Edit Mode is busy opening in it.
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
if Shy.Work then Shy.Work.Driver("ahead", warm.run, "the grid") end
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

-- Shows the grid briefly. `mine` makes the timer of an earlier preview do nothing.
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
		enabled = function() return Db().shown ~= false, "Turn on Grid while moving first." end,
		apply = Preview,
		desc = "How far apart its lines are. Its middle lines stay on the middle of your screen." },
	{ key = "grid.snap", label = "Snap to the grid", sub = true, words = "align magnet lines",
		enabled = function() return Db().shown ~= false, "Turn on Grid while moving first." end,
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
