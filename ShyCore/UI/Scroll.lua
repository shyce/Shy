-- Shy.UI's scrolling: UI.ThumbGrip, UI.ScrollArea, UI.PassWheel and UI.InScroll.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.max, math.min
local KINDS = P.KINDS

-- UI.ThumbGrip(parent, thumb, opts) -> bar. Lets you drag a scroll bar's thumb, a texture at the right edge of `parent`. The
-- bar is an invisible button along that edge, wider than the thumb. Clicking next to the thumb moves it there. The caller
-- places the thumb, and hides the bar when there's nothing to scroll.
--   opts.drag(share)   runs while dragging. 0 is the top, 1 the bottom.
--   opts.width         the bar's width (10)
--   opts.out           how far it goes past the edge (0)
--   opts.track         a texture that gets wider together with the thumb
-- hot: the thumb's width while hovered or dragged.
local GRIP = {
	w = 10,
	hot = 5,
}

function UI.ThumbGrip(parent, thumb, opts)
	local bar = CreateFrame("Button", nil, parent)
	local out = opts.out or 0
	bar:SetPoint("TOPRIGHT", out, 0)
	bar:SetPoint("BOTTOMRIGHT", out, 0)
	bar:SetWidth(opts.width or GRIP.w)
	bar:SetFrameLevel(parent:GetFrameLevel() + 10)   -- above the rows
	UI.PadSkip(bar, true, true)   -- a gamepad doesn't need it
	local thin = thumb:GetWidth()
	local grab, over   -- grab: from the thumb's top to where it's held, nil when it isn't

	local function Wide()
		local w = (grab or over) and GRIP.hot or thin
		thumb:SetWidth(w)
		if opts.track then opts.track:SetWidth(w) end
	end
	local function CursorY()
		local _, y = GetCursorPosition()
		return y / bar:GetEffectiveScale()
	end
	local function Follow()
		local top, height, size = bar:GetTop(), bar:GetHeight(), thumb:GetHeight()
		if issecretvalue(top) or issecretvalue(height) or issecretvalue(size) or height <= size then return end
		opts.drag(max(0, min(1, (top - CursorY() - grab) / (height - size))))
	end
	local function Let()
		grab = nil
		bar:SetScript("OnUpdate", nil)
		Wide()
	end

	bar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local y, top, size = CursorY(), thumb:GetTop(), thumb:GetHeight()
		if issecretvalue(top) or issecretvalue(size) then return end
		grab = (y <= top and y >= top - size) and top - y or size / 2
		Wide()
		Follow()
		-- Checks the button itself, because the mouse can be released outside the bar.
		self:SetScript("OnUpdate", function()
			if IsMouseButtonDown("LeftButton") then Follow() else Let() end
		end)
	end)
	bar:SetScript("OnMouseUp", Let)
	bar:SetScript("OnHide", function()
		over = nil
		Let()
	end)
	bar:SetScript("OnEnter", function()
		over = true
		Wide()
	end)
	bar:SetScript("OnLeave", function()
		over = nil
		Wide()
	end)
	bar:EnableMouseWheel(true)
	bar:SetScript("OnMouseWheel", function(_, delta)
		local wheel = parent:GetScript("OnMouseWheel")
		if wheel then wheel(parent, delta) end
	end)
	return bar
end

-- UI.ScrollArea(parent, width, height, opts) -> area. Put widgets on area.content, set its height, then call area:Update().
-- The content is 14 narrower than `width`, for the bar. If you change the area's width, set the content's too. Gamepads can
-- scroll it without more code.
-- opts, all optional:
--   smooth = true    the wheel scrolls smoothly
--   shades = color   shades the top and bottom edge where there's more. color: the background behind the area.
--   quiet = true     takes the mouse wheel only when there's something to scroll. For HUD pieces, where it zooms the camera.
--   room = n         the most width a look's scroll bar can use (14). Doesn't change the content's width.
--   onScroll = f     f(area, offset) runs on every Update
--   range = f        f() -> how far it can scroll, for lists that only make the visible rows. Without it the area asks the
--                    game, which knows only a frame after the content has changed.
--   held = f         while f() is true, nothing scrolls it except Jump, even if the content gets shorter. For secure buttons in
--                    combat.
-- Methods:
--   area:Range(), area:At()      how far it can scroll, and the offset now. Never secret, unlike the game's getters.
--   area:Update()                updates the bar and shades. Scrolls back if the offset is past the end.
--   area:Reveal(top, bottom)     scrolls until that part of the content is visible. bottom is optional.
--   area:Jump(to)                sets the offset at once and stops smooth scrolling. `to` must not be past the end.
--   area:Was()                   the offset before it first moved in this frame
--   area:Overflows()             whether there's something to scroll
--   area:Rest(on)                turns scrolling off, for content that scrolls by itself

-- step: how far one step of the wheel scrolls. ease: speed of smooth scrolling, the share of the way per second. shade: a
-- shade's height. least: a smaller range counts as none, because rounding can make one. room: see opts.room.
local SCROLL = { step = 48, ease = 14, shade = 18, least = 1, room = 14 }

-- UI.PassWheel(frame, delta): gives a wheel event to the nearest parent that uses the wheel. For lists inside a scrolling page
-- that are at their end.
function SCROLL.Pass(frame, delta)
	local up = frame:GetParent()
	while up do
		local wheel = up:IsMouseWheelEnabled() and up:GetScript("OnMouseWheel")
		if wheel then return wheel(up, delta) end
		up = up:GetParent()
	end
end
UI.PassWheel = SCROLL.Pass
-- UI.InScroll(frame): whether any parent uses the mouse wheel
function UI.InScroll(frame)
	local up = frame:GetParent()
	while up do
		if up:IsMouseWheelEnabled() and up:GetScript("OnMouseWheel") then return true end
		up = up:GetParent()
	end
	return false
end

-- Looks can draw the scroll bar themselves: `scroll` in UI.LookKind runs with true when the look is applied to an
-- area, and with false when it's removed.
SCROLL.looks = setmetatable({}, { __mode = "k" })   -- area -> the look applied to it
function SCROLL.Look(area)
	local look = Theme.Look()
	if SCROLL.looks[area] == look then return end
	local was = KINDS[SCROLL.looks[area] or ""]
	if was and was.scroll then was.scroll(area, area.thumb, area.track, false) end
	SCROLL.looks[area] = look
	local kind = KINDS[look]
	if kind and kind.scroll then kind.scroll(area, area.thumb, area.track, true) end
end
Shy:On("SHY_THEME", function()
	local look = Theme.Look()
	for area, wore in pairs(SCROLL.looks) do
		if wore ~= look and not Shy.WhenSeen(area, area, SCROLL.Look) then SCROLL.Look(area) end
	end
end)

-- Keeps the offset from before this frame's first move. The game's gamepad navigation scrolls by itself to center its target,
-- and UI\PadScroll.lua needs the offset from before that.
function SCROLL.Moved(self, offset)
	if issecretvalue(offset) then return end
	local now = GetTime()
	if self.shyMovedAt ~= now then self.shyWas, self.shyMovedAt = self.shyStood or 0, now end
	self.shyStood = offset
end
function SCROLL.Was(self)
	if self.shyMovedAt == GetTime() then return self.shyWas end
	return self:At()
end
-- Scrolls to y or to the end, for gamepads. Works the range out from the heights, because the game's is a frame late.
function SCROLL.PadGo(self, y)
	local far
	if self.shyRange then
		far = self.shyRange()
	else
		local tall, view = self.content:GetHeight(), self:GetHeight()
		if issecretvalue(tall) or issecretvalue(view) or not (tall and view) then far = self:Range() else far = max(0, tall - view) end
	end
	self:Jump(min(y, far))
end

function UI.ScrollArea(parent, width, height, opts)
	opts = opts or {}
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetSize(width, height)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(width - SCROLL.room, 1)
	scroll:SetScrollChild(content)
	scroll.content = content

	-- The track and the thumb are on separate frames, so a look can hide them with the frame's alpha. The alpha of the
	-- textures doesn't stay at 0, because an accent gradient sets it with every repaint.
	local trackHolder, thumbHolder = CreateFrame("Frame", nil, scroll), CreateFrame("Frame", nil, scroll)
	trackHolder:SetAllPoints()
	thumbHolder:SetAllPoints()
	trackHolder:SetFrameLevel(scroll:GetFrameLevel())
	thumbHolder:SetFrameLevel(scroll:GetFrameLevel() + 1)   -- above what a look draws behind the thumb
	-- For a look's `scroll`: which parts of the slim bar are visible. They keep working while they're invisible.
	function scroll:ShowSlim(thumbOn, trackOn)
		thumbHolder:SetAlpha(thumbOn and 1 or 0)
		trackHolder:SetAlpha(trackOn and 1 or 0)
	end
	local track = trackHolder:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("TOPRIGHT")
	track:SetPoint("BOTTOMRIGHT")
	track:SetWidth(3)
	Theme.Paint(track, C.border, 0.5)
	local thumb = thumbHolder:CreateTexture(nil, "ARTWORK")
	thumb:SetWidth(3)
	Theme.Paint(thumb, C.hot, 0.9)
	scroll.thumb, scroll.track = thumb, track
	scroll.barRoom = opts.room or SCROLL.room
	SCROLL.Look(scroll)

	-- The range and offset are secret while the content's size depends on secret text, such as chat or names in combat. Secret
	-- values can't be compared, so these return the last normal value.
	local range, at = 0, 0
	function scroll:Range()
		if opts.range then return opts.range() end
		local now = self:GetVerticalScrollRange()
		if not issecretvalue(now) then range = now >= SCROLL.least and now or 0 end
		return range
	end
	function scroll:At()
		local now = self:GetVerticalScroll()
		if not issecretvalue(now) then at = now end
		return at
	end

	-- For smooth scrolling. goal: the offset to reach, nil when not scrolling. placed: the offset set last.
	local goal
	local placed
	local function Still()
		goal, placed = nil, nil
		scroll:SetScript("OnUpdate", nil)
	end

	local function Held() return opts.held ~= nil and opts.held() end
	local bar = UI.ThumbGrip(scroll, thumb, { track = track, drag = function(share)
		if Held() then return end
		Still()
		at = share * scroll:Range()
		scroll:SetVerticalScroll(at)
		scroll:Update()
	end })
	bar:Hide()
	scroll.bar = bar

	local top, foot   -- the shades, above the content and below the bar
	if opts.shades then
		local over = CreateFrame("Frame", nil, scroll)
		over:SetAllPoints()
		over:SetFrameLevel(scroll:GetFrameLevel() + 8)
		top = over:CreateTexture(nil, "OVERLAY")
		top:SetPoint("TOPLEFT")
		top:SetPoint("TOPRIGHT")
		foot = over:CreateTexture(nil, "OVERLAY")
		foot:SetPoint("BOTTOMLEFT")
		foot:SetPoint("BOTTOMRIGHT")
		for _, shade in ipairs({ top, foot }) do
			shade:SetHeight(SCROLL.shade)
			shade:SetColorTexture(1, 1, 1, 1)
			shade:Hide()
		end
	end
	-- The background's opacity on the HUD piece this area is in, 1 elsewhere. A full shade would look like a band on a
	-- see-through background.
	local function ShadeScale()
		if not UI.ChromeOf then return 1 end
		local p = scroll:GetParent()
		for _ = 1, 5 do
			if not p then break end
			local ch = UI.ChromeOf(p.column or p) or UI.ChromeOf(p)
			if ch then return ch.bodyBg end
			p = p:GetParent()
		end
		return 1
	end
	-- up: true for the top shade. Runs on every scroll, so it reuses its two colors and skips SetGradient if they're the same.
	local function Shade(shade, on, up)
		local m = on and ShadeScale() or 0
		shade:SetShown(on and m > 0.001)
		if not (on and m > 0.001) then return end
		local c = opts.shades
		local r, g, b, a = c[1], c[2], c[3], (c[4] or 1) * 0.95 * m
		local solid, clear = shade.shySolid, shade.shyClear
		if not solid then
			solid, clear = CreateColor(r, g, b, a), CreateColor(r, g, b, 0)
			shade.shySolid, shade.shyClear = solid, clear
		elseif solid.r == r and solid.g == g and solid.b == b and solid.a == a then
			return
		else
			solid.r, solid.g, solid.b, solid.a = r, g, b, a
			clear.r, clear.g, clear.b = r, g, b
		end
		if up then shade:SetGradient("VERTICAL", clear, solid) else shade:SetGradient("VERTICAL", solid, clear) end
	end

	function scroll:Overflows()
		return self:Range() > 0
	end

	function scroll:Jump(to)
		Still()
		to = max(0, to)
		at = to
		self:SetVerticalScroll(to)
		self:Update()
	end

	function scroll:Rest(on)
		on = on and true or false
		if self.rested == on then return end
		self.rested = on
		Still()
		self:Update()
	end

	function scroll:Update()
		local far, now = self.rested and 0 or self:Range(), self:At()
		if now > far and not Held() then
			self:SetVerticalScroll(far)
			now, at = far, far
		end
		track:SetShown(far > 0)
		thumb:SetShown(far > 0)
		bar:SetShown(far > 0)
		if far > 0 then
			local view = self:GetHeight()
			local h = max(24, view * view / (view + far))
			thumb:SetHeight(h)
			thumb:SetPoint("TOPRIGHT", 0, -(view - h) * now / far)
		end
		if top then
			Shade(top, far > 0 and now > 0.5, true)
			Shade(foot, far > 0 and now < far - 0.5, false)
		end
		if opts.quiet then self:EnableMouseWheel(far > 0) end
		-- The theme's color gradient across the screen depends on where the content is.
		if now ~= self.stirredAt then
			self.stirredAt = now
			Theme.Stir(self)
		end
		if opts.onScroll then opts.onScroll(self, now) end
	end

	local function Glide(self, elapsed)
		if not goal then return Still() end
		local now = self:At()
		-- Something else scrolled it since the last frame, so stop.
		if placed and math.abs(now - placed) > 1 then return Still() end
		local gap = goal - now
		if math.abs(gap) < 0.5 then
			now = goal
			Still()
		else
			now = now + gap * min(1, elapsed * SCROLL.ease)
		end
		at, placed = now, now
		self:SetVerticalScroll(now)
		self:Update()
	end
	local function Go(to)
		if Held() then return Still() end
		to = max(0, min(scroll:Range(), to))
		if opts.smooth and scroll:IsVisible() then
			goal, placed = to, nil
			scroll:SetScript("OnUpdate", Glide)
		else
			Still()
			at = to
			scroll:SetVerticalScroll(to)
			scroll:Update()
		end
	end

	function scroll:Reveal(from, to)
		local view, now = self:GetHeight(), goal or self:At()
		to = to or from
		if from < now then
			Go(from)
		elseif to > now + view then
			Go(min(from, to - view))
		end
	end

	scroll:EnableMouseWheel(not opts.quiet)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		-- At its end, the page around it scrolls instead.
		local at = goal or self:At()
		if self.rested or (delta > 0 and at <= 0) or (delta < 0 and at >= self:Range() - 0.5) then
			return SCROLL.Pass(self, delta)
		end
		Go(at - delta * SCROLL.step)
	end)
	scroll:SetScript("OnScrollRangeChanged", function(self) self:Update() end)
	scroll:HookScript("OnHide", Still)

	-- For gamepads (UI\PadScroll.lua).
	scroll.shyRange = opts.range
	scroll.Was, scroll.PadGo = SCROLL.Was, SCROLL.PadGo
	scroll:HookScript("OnVerticalScroll", SCROLL.Moved)
	UI.PadArea(scroll, scroll)
	if opts.shades then
		Shy:On("SHY_HUD_CHROME", function() scroll:Update() end)
	end
	return scroll
end
