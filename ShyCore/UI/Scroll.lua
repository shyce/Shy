-- Shy.UI's scrolling: UI.ThumbGrip and UI.ScrollArea.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.max, math.min
local KINDS = P.KINDS

-- UI.ThumbGrip(parent, thumb, opts) -> bar: a slim thumb on parent's right edge, made something to take
-- hold of. A bar down that edge takes the mouse: the thumb drags, a press elsewhere on the bar brings the
-- thumb's middle there and drags on from it, and the wheel over it is the parent's own. Under the mouse
-- and while held the thumb (and opts.track) widen. Show the bar only while there is something to scroll.
--   opts.drag(share)   called as it moves: 0 at the top, 1 at the foot
--   opts.width         the bar's width (10); opts.out: how far it reaches past the edge (0)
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
	bar:SetFrameLevel(parent:GetFrameLevel() + 10)   -- over the rows beside it
	UI.PadSkip(bar, true, true)   -- (no stop of the gamepad's navigation: the game scrolls its way to what is off view)
	local thin = thumb:GetWidth()
	local grab, over   -- where the thumb is held, down from its top; the mouse on the bar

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
		-- Followed every frame while held; a release anywhere lets go.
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

-- Scroll area: wheel scrolling and a slim thumb to drag. Put widgets on area.content, set its height,
-- and call area:Update() after changing it. It may be re-anchored to stretch.
-- Use area:Range() and area:At() instead of the raw getters when comparing (see below).
-- opts (all optional):
--   smooth = true    the wheel glides to where it is going, eased, instead of jumping
--   shades = color   a soft shade at the top and the bottom while there is more that way, fading from
--                    `color` (the surface the area stands on: C.hud for a HUD piece, C.tip for a hover)
--   quiet = true     the wheel is the area's only while it has something to scroll (a HUD piece leaves the
--                    wheel to the camera otherwise)
--   onScroll = f     f(area, offset) after every change of where it is, and of its range
--   range = f        f() -> how far it scrolls, for an area that knows (a list that places its own rows). The
--                    game tells its own count a frame after the content changes
--   held = f         while f() is true the area stays where it is: the wheel, the bar and Reveal do nothing, and
--                    content that grew shorter is not scrolled back (keep it tall enough: what it holds may be
--                    buttons that can't move in a fight)
-- area:Reveal(top, bottom)  brings that stretch of the content into view (gliding with smooth)
-- area:Jump(to)             goes to that offset at once and ends any glide, so the wheel's old goal never drags it back
--                           (the caller keeps it within the range)
-- area:Was()                where it stood before its first move this frame
-- The gamepad steps through it by the core (UI.PadArea, UI\PadScroll.lua): nothing of a page's own is needed.
-- area:Overflows()          whether the content is taller than the area
-- area:Rest(on)             stands still: no bar, no wheel, at its top, whatever it holds (what it holds
--                           scrolls by itself, and two bars side by side are one too many)

local SCROLL = { step = 48, ease = 14, shade = 18, least = 1 }

-- UI.PassWheel(frame, delta): the wheel handed to the nearest frame round `frame` that takes it (the page an inner
-- list or a tab strip stands in), for a part that has nothing to scroll that way.
function SCROLL.Pass(frame, delta)
	local up = frame:GetParent()
	while up do
		local wheel = up:IsMouseWheelEnabled() and up:GetScript("OnMouseWheel")
		if wheel then return wheel(up, delta) end
		up = up:GetParent()
	end
end
UI.PassWheel = SCROLL.Pass
-- UI.InScroll(frame): whether something round `frame` scrolls by the wheel (a room's page). A strip that runs
-- sideways in one leaves the wheel to it: up and down is the page's.
function UI.InScroll(frame)
	local up = frame:GetParent()
	while up do
		if up:IsMouseWheelEnabled() and up:GetScript("OnMouseWheel") then return true end
		up = up:GetParent()
	end
	return false
end

-- A look's own scroll bar (UI.LookKind's `scroll`): told when an area starts wearing it and when it is put away.
SCROLL.looks = setmetatable({}, { __mode = "k" })   -- area -> the look it wears its bar in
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

-- Where an area stood before its first move this frame: the game's gamepad navigation centres its target, and the
-- gamepad's own step puts it back from there.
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
-- There now, within its range. (The game tells the range a frame late: a list that grew this frame reads it from
-- its content.)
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
	content:SetSize(width - 14, 1)
	scroll:SetScrollChild(content)
	scroll.content = content

	local track = scroll:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("TOPRIGHT")
	track:SetPoint("BOTTOMRIGHT")
	track:SetWidth(3)
	Theme.Paint(track, C.border, 0.5)
	local thumb = scroll:CreateTexture(nil, "ARTWORK")
	thumb:SetWidth(3)
	Theme.Paint(thumb, C.hot, 0.9)
	scroll.thumb, scroll.track = thumb, track
	SCROLL.Look(scroll)

	-- Scroll range and offset become secret numbers while the content holds text sized by a secret
	-- value (chat or names in combat or instances), and secrets can't be compared. These keep the
	-- last readable value.
	-- (Under a unit is none: content a hair taller than its area, from rounding, shows no bar.)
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

	-- Where a smooth wheel is gliding to (nil: still).
	local goal
	local placed   -- where the glide last put the area: anywhere else means something else moved it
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

	-- The shades: over the content, under the bar.
	local top, foot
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
	-- (Painted when shown: the surface's color and its strength follow the theme and the Background setting,
	-- so the shade is the surface itself thickening, never a band on a glassy piece.)
	-- (Each shade keeps its two colors, filled in place: painted again only when the surface changed.)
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
		-- (What it holds moved: the ramp finds it where it stands.)
		if now ~= self.stirredAt then
			self.stirredAt = now
			Theme.Stir(self)
		end
		if opts.onScroll then opts.onScroll(self, now) end
	end

	-- Eased toward the goal a frame at a time, and still once there.
	local function Glide(self, elapsed)
		if not goal then return Still() end
		local now = self:At()
		-- Moved by something else since the last step (a list following the pad, a page reset): that is where it
		-- stands now, so the old goal is let go instead of dragging it away again.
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
		-- Nothing more to scroll that way (or nothing at all): the page it stands in scrolls instead, so a list
		-- in a page never holds the wheel at its end.
		local at = goal or self:At()
		if self.rested or (delta > 0 and at <= 0) or (delta < 0 and at >= self:Range() - 0.5) then
			return SCROLL.Pass(self, delta)
		end
		Go(at - delta * SCROLL.step)
	end)
	scroll:SetScript("OnScrollRangeChanged", function(self) self:Update() end)
	scroll:HookScript("OnHide", Still)

	-- The gamepad steps through it by the core (UI.PadArea).
	scroll.shyRange = opts.range
	scroll.Was, scroll.PadGo = SCROLL.Was, SCROLL.PadGo
	scroll:HookScript("OnVerticalScroll", SCROLL.Moved)
	UI.PadArea(scroll, scroll)
	if opts.shades then
		Shy:On("SHY_HUD_CHROME", function() scroll:Update() end)
	end
	return scroll
end
