-- Shy.UI.Landing: shows where something you drag (a chat tab, a bar plugin) would land. There's one for the whole
-- screen. It has two parts, shown separately: the light over whatever you're dragging onto, and the shape, an
-- outline in the exact spot the dragged thing would take.
--
-- The calls can be repeated every frame. They only do something when an argument changed.
--
--   local L = Shy.UI.Landing
--   L.Light(key, full, region, top)   lights `region`, extended upward by `top`. full: brighter, for when dropping here
--                                     would join. A new key starts the fade over
--   L.Tab(on, point, x, y, wide, tall, words)   the shape, with its bottom left at x, y from `point` of `on`. words: a
--                                     font string to copy the text and font from, or nil. It slides when only x
--                                     changes, and jumps to a new `on`
--   L.NoTab()                         fades the shape out
--   L.Over(carried, onto, each, bring)   makes the dragged frame invisible while it's over `onto`, so only the shape
--                                     shows. each(carried, fade) must call fade(region) for all its regions.
--                                     bring(onto) is called to raise `onto`, and bring(nil) to put it back. With `onto`
--                                     nil, everything is restored
--   L.Off()                           fades everything out
--   L.Gone()                          hides everything at once
--   L.State() -> light, shape, state, driver, over    for tests

local UI, Theme = Shy.UI, Shy.Theme
local abs, floor, min = math.abs, math.floor, math.min

local Landing = {}
UI.Landing = Landing

-- EDGE         the light's outline, in units
-- NEAR         the light's alpha when not full
-- WASH         alpha of the accent color over the lit region, top and bottom
-- FILL         the same inside the shape, bottom and top
-- LINE, RIM    the shape's bottom line (units), and the alpha of its other three sides
-- COME, SLIDE  speed of the fades and the slide: the share of what's left covered per second
-- THERE        an alpha this close to its target counts as there
local K = {
	EDGE = 2, NEAR = 0.4, WASH = { 0.16, 0.03 }, FILL = { 0.34, 0.08 }, LINE = 2, RIM = 0.55,
	COME = 14, SLIDE = UI.MOTION.slide, THERE = 0.02, STRATA = "HIGH", LEVEL = 40,
}
-- What's drawn now, and what it's heading for: a, to (the light's alpha), tab, tabTo (the shape's), x, xTo.
local S = { a = 0, to = 0, tab = 0, tabTo = 0, x = 0, xTo = 0 }
local light, ghost, driver   -- ghost is the shape
-- For Landing.Over. was: region -> the alpha it had before it was hidden.
local over = { frame = nil, onto = nil, bring = nil, was = setmetatable({}, { __mode = "k" }) }

local function Fade(region)
	local a = region:GetAlpha()
	if issecretvalue(a) or a == 0 then return end
	over.was[region] = a
	region:SetAlpha(0)
end

-- Leaves a region alone if something else changed its alpha meanwhile.
local function Unfade()
	for region, a in pairs(over.was) do
		over.was[region] = nil
		local now = region:GetAlpha()
		if not issecretvalue(now) and now == 0 then region:SetAlpha(a) end
	end
end

function Landing.Over(frame, onto, each, bring)
	if not onto then frame = nil end
	if over.frame == frame and over.onto == onto then return end
	if over.frame ~= frame then
		Unfade()
		over.frame = frame
		if frame and each then each(frame, Fade) end
	end
	if over.onto ~= onto then
		local back = over.bring
		over.onto = onto
		if onto then
			over.bring = bring
			if bring then bring(onto) end
		else
			over.bring = nil
			if back then back(nil) end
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
	-- Needs a font right away: SetText errors on a font string without one.
	ghost.name = ghost:CreateFontString(nil, "OVERLAY")
	ghost.name:SetFontObject(UI.NameFont(UI.TYPE.small))
	ghost.name:SetPoint("CENTER")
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
	driver = Shy.Driver(CreateFrame("Frame"), "where a carried thing lands", Step)
	driver:Rest()
end

-- Colors the gradients with your accent. Only when the light appears, not while it shows.
local function Wear()
	local r, g, b = Theme.AccentSolid()
	if S.r == r and S.g == g and S.b == b then return end
	S.r, S.g, S.b = r, g, b
	Shy.Gradient(light.wash, "VERTICAL", r, g, b, K.WASH[2], r, g, b, K.WASH[1])
	Shy.Gradient(ghost.fill, "VERTICAL", r, g, b, K.FILL[1], r, g, b, K.FILL[2])
end

function Landing.Light(key, full, region, top)
	if not light then Build() end
	if S.frame ~= key then
		S.frame = key
		Wear()
		light:ClearAllPoints()
		light:SetPoint("TOPLEFT", region, "TOPLEFT", 0, top or 0)
		light:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
		S.a = 0
		light:SetAlpha(0)
		light:Show()
		driver:Wake()
	end
	local to = full and 1 or K.NEAR
	if S.to ~= to then
		S.to = to
		driver:Wake()
	end
end

-- Copies the text and font of `words` onto the shape. Nothing for nil or secret text.
local function Name(words)
	local text = words and words:GetText()
	if not words or issecretvalue(text) then
		if S.text ~= "" then
			S.named, S.text = nil, ""
			ghost.name:SetText("")
		end
		return
	end
	if S.named ~= words then
		local font, size, flags = words:GetFont()
		if not font then
			S.named, S.text = nil, ""
			ghost.name:SetText("")
			return
		end
		S.named, S.text = words, nil
		ghost.name:SetFont(font, size, flags)
		ghost.name:SetTextColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3])
	end
	text = text or ""
	if S.text ~= text then
		S.text = text
		ghost.name:SetText(text)
	end
end

function Landing.Tab(on, point, x, y, wide, tall, words)
	if not light then Build() end
	Name(words)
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

function Landing.NoTab()
	if not light or S.tabTo == 0 then return end
	S.tabTo = 0
	driver:Wake()
end

function Landing.Off()
	Landing.Over(nil)
	if not light or (S.to == 0 and S.tabTo == 0) then return end
	S.to, S.tabTo = 0, 0
	driver:Wake()
end

function Landing.Gone()
	Landing.Over(nil)
	if not light then return end
	S.to, S.tabTo, S.a, S.tab, S.frame, S.on = 0, 0, 0, 0, nil, nil
	light:SetAlpha(0)
	light:Hide()
	ghost:SetAlpha(0)
	ghost:Hide()
	driver:Rest()
end

function Landing.State()
	if not light then Build() end
	return light, ghost, S, driver, over
end
