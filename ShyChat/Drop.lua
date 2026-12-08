-- Where a carried chat window would go, shown on the window it is over. That window lights whole: softly with the
-- mouse anywhere on it, in full on its header, where the carried one would join it. There the shape of a tab
-- stands where the carried one's will once let go: in the room the row opened for it. It says nothing: no word is
-- drawn over a window.
-- One light, for the one thing the mouse carries. It is anchored, never measured, and moves only as it comes, goes
-- or the room changes place: at rest nothing runs.
-- Over a header it would join, the carried window itself fades right out (D.Over): only the tab to come shows, in
-- the row under it. Alpha alone, set once as it comes over the header and once as it leaves. However it is carried.

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local abs, floor, min = math.abs, math.floor, math.min

local D = {}
ns.Drop = D

-- EDGE: the outline. NEAR: how lit with the mouse on the window (on its header: in full). WASH: the accent over
-- the window, at its top and its foot. FILL, LINE: the accent under the tab to come, and the line it stands on.
-- RIM: how lit its top and sides are. COME, SLIDE: how fast it lights and the tab glides, the share of what is left
-- a second. THERE: nearer than this it is there.
local K = {
	EDGE = 2, NEAR = 0.4, WASH = { 0.16, 0.03 }, FILL = { 0.34, 0.08 }, LINE = 2, RIM = 0.55,
	COME = 14, SLIDE = 16, THERE = 0.02, STRATA = "HIGH", LEVEL = 40,
}
local S = { a = 0, to = 0, tab = 0, tabTo = 0, x = 0, xTo = 0 }
local light, ghost, driver
-- The window carried over a header and the window whose header that is; was: each faded region's alpha before.
local over = { frame = nil, onto = nil, was = setmetatable({}, { __mode = "k" }) }

local function Fade(region)
	local a = region:GetAlpha()
	if issecretvalue(a) or a == 0 then return end
	over.was[region] = a
	region:SetAlpha(0)
end

-- (One something else has set since is left as that has it.)
local function Unfade()
	for region, a in pairs(over.was) do
		over.was[region] = nil
		local now = region:GetAlpha()
		if not issecretvalue(now) and now == 0 then region:SetAlpha(a) end
	end
end

-- The carried window `frame` is over the header of `onto`, which it would join: everything that stands with it
-- fades right out, and onto's stand comes over every piece of the screen, so its tabs and the tab to come are read
-- whatever lay on them. onto nil: it left, and is seen again; the other stand is back where it stood.
-- Asked as often as you like: only a change of either sets anything.
function D.Over(frame, onto)
	if not onto then frame = nil end
	if over.frame == frame and over.onto == onto then return end
	local O = ns.Order
	if over.frame ~= frame then
		Unfade()
		over.frame = frame
		if frame and O then O.Each(frame, Fade) end
	end
	if over.onto ~= onto then
		over.onto = onto
		if O then
			if onto then O.Bring(onto) else O.Back() end
		end
	end
end

local function Toward(at, to, share, there)
	if at == to then return to end
	at = at + (to - at) * share
	if abs(to - at) < there then return to end
	return at
end

local function Stand()
	local x = floor(S.x + 0.5)
	if S.stood == x then return end
	S.stood = x
	ghost:ClearAllPoints()
	ghost:SetPoint("BOTTOMLEFT", S.on, S.point, x, S.y)
end

local function Step(elapsed)
	local a = Toward(S.a, S.to, min(1, elapsed * K.COME), K.THERE)
	if a ~= S.a then
		S.a = a
		light:SetAlpha(a)
		if a == 0 then
			light:Hide()
			S.frame = nil
		end
	end
	local tab = Toward(S.tab, S.tabTo, min(1, elapsed * K.COME), K.THERE)
	if tab ~= S.tab then
		S.tab = tab
		ghost:SetAlpha(tab)
		if tab == 0 then
			ghost:Hide()
			S.on = nil
		end
	end
	if S.on and S.x ~= S.xTo then
		S.x = Toward(S.x, S.xTo, min(1, elapsed * K.SLIDE), 0.5)
		Stand()
	end
	return S.a ~= S.to or S.tab ~= S.tabTo or (S.on ~= nil and S.x ~= S.xTo)
end

local function Line(parent, alpha)
	local t = parent:CreateTexture(nil, "OVERLAY")
	Theme.Paint(t, Theme.AccentSolid, alpha)
	return t
end

local function Build()
	light = CreateFrame("Frame", nil, UIParent)
	light:SetFrameStrata(K.STRATA)
	light:SetFrameLevel(K.LEVEL)
	light:SetAlpha(0)
	light:Hide()
	light.wash = light:CreateTexture(nil, "ARTWORK")
	light.wash:SetColorTexture(1, 1, 1, 1)
	light.wash:SetAllPoints()
	local e = K.EDGE
	local top, foot, left, right = Line(light, 1), Line(light, 1), Line(light, 1), Line(light, 1)
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(e)
	foot:SetPoint("BOTTOMLEFT")
	foot:SetPoint("BOTTOMRIGHT")
	foot:SetHeight(e)
	left:SetPoint("TOPLEFT", 0, -e)
	left:SetPoint("BOTTOMLEFT", 0, e)
	left:SetWidth(e)
	right:SetPoint("TOPRIGHT", 0, -e)
	right:SetPoint("BOTTOMRIGHT", 0, e)
	right:SetWidth(e)

	ghost = CreateFrame("Frame", nil, UIParent)
	ghost:SetFrameStrata(K.STRATA)
	ghost:SetFrameLevel(K.LEVEL + 2)
	ghost:SetAlpha(0)
	ghost:Hide()
	ghost.fill = ghost:CreateTexture(nil, "BACKGROUND")
	ghost.fill:SetColorTexture(1, 1, 1, 1)
	ghost.fill:SetAllPoints()
	ghost.line = Line(ghost, 1)
	ghost.line:SetPoint("BOTTOMLEFT")
	ghost.line:SetPoint("BOTTOMRIGHT")
	ghost.line:SetHeight(K.LINE)
	-- The carried tab's own name on it: the window itself has faded out over the row.
	ghost.name = ghost:CreateFontString(nil, "OVERLAY")
	ghost.name:SetPoint("CENTER")
	-- Its top and sides, a line each: the shape of a tab.
	local px = UI.LINE
	local rim, lside, rside = Line(ghost, K.RIM), Line(ghost, K.RIM), Line(ghost, K.RIM)
	rim:SetPoint("TOPLEFT")
	rim:SetPoint("TOPRIGHT")
	rim:SetHeight(px)
	lside:SetPoint("TOPLEFT", 0, -px)
	lside:SetPoint("BOTTOMLEFT", 0, K.LINE)
	lside:SetWidth(px)
	rside:SetPoint("TOPRIGHT", 0, -px)
	rside:SetPoint("BOTTOMRIGHT", 0, K.LINE)
	rside:SetWidth(px)
	driver = Shy.Driver(CreateFrame("Frame"), "chat: where a carried window lands", Step)
	driver:Rest()
end

-- The accent as it is now: asked as the light comes up, never while it shows.
local function Wear()
	local r, g, b = Theme.AccentSolid()
	if S.r == r and S.g == g and S.b == b then return end
	S.r, S.g, S.b = r, g, b
	Shy.Gradient(light.wash, "VERTICAL", r, g, b, K.WASH[2], r, g, b, K.WASH[1])
	Shy.Gradient(ghost.fill, "VERTICAL", r, g, b, K.FILL[1], r, g, b, K.FILL[2])
end

-- The window `frame` lights: softly, or in full (the carried one would join it there).
function D.Light(frame, full)
	if not light then Build() end
	if S.frame ~= frame then
		S.frame = frame
		Wear()
		local L = ns.Look
		local housing = Shy.HUD.HousingOf(frame)
		light:ClearAllPoints()
		if housing then
			light:SetAllPoints(housing)
		else
			local bg = frame.Background
			light:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, L.STRIP + L.STRIP_FOOT)
			light:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT")
		end
		-- (Another window's: it comes up there afresh.)
		S.a = 0
		light:SetAlpha(0)
		light:Show()
	end
	local to = full and 1 or K.NEAR
	if S.to ~= to then
		S.to = to
		driver:Wake()
	end
end

-- The carried tab's name on the tab to come, in its own font. Set only when the tab changes.
local function Name(tab)
	if S.named == tab then return end
	S.named = tab
	local own = tab and tab:GetFontString()
	local text = own and own:GetText()
	local font, size, flags
	if own then font, size, flags = own:GetFont() end
	if not font or issecretvalue(text) then
		ghost.name:SetText("")
		return
	end
	ghost.name:SetFont(font, size, flags)
	ghost.name:SetTextColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3])
	ghost.name:SetText(text or "")
end

-- The tab to come: `wide` by `tall`, its foot `x` along and `y` over `point` of `on`, with `tab`'s name. In a place
-- of the same header it glides there; on another it stands there at once.
function D.Tab(on, point, x, y, wide, tall, tab)
	if not light then Build() end
	Name(tab)
	local changed = S.xTo ~= x or S.tabTo ~= 1
	if S.on ~= on or S.point ~= point or S.y ~= y then
		S.on, S.point, S.y, S.x, S.stood = on, point, y, x, nil
		ghost:SetScale(on:GetEffectiveScale() / UIParent:GetEffectiveScale())
	end
	S.xTo = x
	if S.wide ~= wide or S.tall ~= tall then
		S.wide, S.tall = wide, tall
		ghost:SetSize(wide, tall)
	end
	Stand()
	if S.tabTo ~= 1 then
		S.tabTo = 1
		ghost:Show()
	end
	if changed then driver:Wake() end
end

function D.NoTab()
	if not light or S.tabTo == 0 then return end
	S.tabTo = 0
	driver:Wake()
end

-- Nothing is carried over anything: the light goes out.
function D.Off()
	D.Over(nil)
	if not light or (S.to == 0 and S.tabTo == 0) then return end
	S.to, S.tabTo = 0, 0
	driver:Wake()
end

-- At once: a fight begins, or the look goes.
function D.Gone()
	D.Over(nil)
	if not light then return end
	S.to, S.tabTo, S.a, S.tab, S.frame, S.on = 0, 0, 0, 0, nil, nil
	light:SetAlpha(0)
	light:Hide()
	ghost:SetAlpha(0)
	ghost:Hide()
	driver:Rest()
end

-- (For its tests: the light, the tab, what they are set to, what is faded over what.)
function D.State()
	if not light then Build() end
	return light, ghost, S, driver, over
end
