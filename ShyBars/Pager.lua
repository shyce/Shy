-- The main bar's pages: a domed steel cap at each end of the bar, a chevron cut into it. The back one turns to the
-- page before, the forward one to the next. Each brightens under the mouse and names the page you're on. They turn
-- the game's own page switch, so its keys do the same. In Quick Keybind mode they take Previous and Next Action Bar.
-- Each lies a little over its end button's border and reaches into the margin a housing keeps round the bar, so no
-- layout makes room for them. They go, scale and fade with the bar.
--
-- They show while the main bar's page arrows are on (bar1.pager) and it turns with the page switch (bar1.switch).
-- They stand aside while you control something else, as the bars' page is that bar's then.
--
--   Pager.Apply()    laid and shown as the settings say (now, or at the fight's end)
--   Pager.Extras()   the two caps while they're on, for the bar's hover (bar:Extras)
--   Pager.holder     their frame, once made; Pager.forward, Pager.back the caps

local ADDON, ns = ...
local T = ns.T
local UI, Skin = Shy.UI, Shy.Skin
local C = Skin.colors
local pi = math.pi

local Pager = {}
ns.Pager = Pager

-- The art is 10 x 24 units: half an ellipse, its flat side on the left (PageCap), white shading tinted the theme's
-- metal. Each cap shows it with its flat side on the bar: by `coords` on a row bar (row) or a column bar (column), as
-- SetTexCoord's corners. glyph: the chevron's size over the cap's thickness; toward: how far it sits toward the round
-- side, over the thickness. cut: the light caught by the cut's lower edge, how far down over the thickness and how
-- strong. lit: the cap's light under the mouse. above: frame levels over the end buttons, so a cap lies on their
-- borders. skips: the tip's line while the arrows pass pages by. The chevron points onward (right) unturned: `turn`
-- points it away from the bar.
local K = {
	cap = Shy.MEDIA .. "PageCap",
	glyph = 0.62,
	toward = 0.08,
	cut = { down = 0.09, alpha = 0.55 },
	lit = 0.3,
	above = 6,
	skips = "Pages your other bars show are skipped.",
	rule = "[petbattle][vehicleui][overridebar][possessbar] hide; show",
	ends = {
		forward = { side = 1, action = "increment", command = "NEXTACTIONPAGE",
			turn = { row = 0, column = pi / 2 },
			coords = { row = { 0, 0, 0, 1, 1, 0, 1, 1 }, column = { 1, 0, 0, 0, 1, 1, 0, 1 } } },
		back = { side = -1, action = "decrement", command = "PREVIOUSACTIONPAGE",
			turn = { row = pi, column = -pi / 2 },
			coords = { row = { 1, 0, 1, 1, 0, 0, 0, 1 }, column = { 0, 0, 1, 0, 0, 1, 1, 1 } } },
	},
}

local holder
local driven = false
local NONE, shown = {}, {}
local WHITE = { 1, 1, 1 }

local function Wanted()
	local main = T.db.bars.bar1
	return ns.Up() and main.on == true and ns.Bar.Paged(main)
end

---------------------------------------------------------------------------
-- The caps
---------------------------------------------------------------------------

-- A cap under the mouse brightens.
local function Look(b)
	b.lit:SetShown(b.over == true)
end

-- In the game's Quick Keybind mode a cap takes the key for its command, as the game's own arrows do.
local function BindTip(self, anchorToGameTooltip)
	QuickKeybindButtonTemplateMixin.QuickKeybindButtonSetTooltip(self, anchorToGameTooltip)
end

-- The page you're on, named as the page menus name it: the caps are too small to carry it. While other bars show
-- pages of their own, the arrows pass those by, as the game's do: the tip says so.
local function Name(b)
	local page = C_ActionBar.GetActionBarPage()
	local skips
	for n = 1, NUM_ACTIONBAR_PAGES do
		if not VIEWABLE_ACTION_BAR_PAGES[n] then skips = K.skips end
	end
	UI.Tip(b, ns.Paging.Name(page) or PAGE_NUMBER:format(page), skips)
end

local function Enter(self)
	self.over = true
	Look(self)
	if not KeybindFrames_InQuickKeybindMode() then return Name(self) end
	self.commandName = self.command
	QuickKeybindFrame:SetSelected(self.command, self)
	BindTip(self)
end

local function Leave(self)
	self.over = false
	Look(self)
	UI.TipHide(self)
	if KeybindFrames_InQuickKeybindMode() then QuickKeybindFrame:SetSelected(nil, nil) end
	if QuickKeybindTooltip then QuickKeybindTooltip:Hide() end
end

-- The cap's metal, asked at each paint.
local function Metal() return unpack(C.metal) end

local function Texture(b, layer, sub, file)
	local tex = b:CreateTexture(nil, layer, nil, sub)
	UI.Mipped(tex, file)
	return tex
end

local function Cap(name, a)
	local b = CreateFrame("Button", "ShyBarsPage" .. name, holder, "SecureActionButtonTemplate")
	-- (Acts on the release. With the game's key-down casting on, a template button acts only on the press.)
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("type", "actionbar")
	b:SetAttribute("action", a.action)
	b.command = a.command
	b.QuickKeybindButtonSetTooltip = BindTip
	b:SetScript("OnEnter", Enter)
	b:SetScript("OnLeave", Leave)
	-- (The steel, its light under the mouse over it, then the cut: its lit lower edge, the chevron's dark over it.)
	b.cap = Texture(b, "ARTWORK", 0, K.cap)
	b.cap:SetAllPoints()
	UI.Tint(b.cap, Metal)
	b.lit = Texture(b, "ARTWORK", 1, K.cap)
	b.lit:SetAllPoints()
	b.lit:SetBlendMode("ADD")
	UI.Tint(b.lit, WHITE, K.lit)
	b.lit:Hide()
	b.edge = Texture(b, "OVERLAY", 0, Skin.GLYPH.chevron)
	UI.Tint(b.edge, WHITE, K.cut.alpha)
	b.glyph = Texture(b, "OVERLAY", 1, Skin.GLYPH.chevron)
	UI.Tint(b.glyph, UI.colors.track)
	Look(b)
	return b
end

local function Make(bar)
	holder = CreateFrame("Frame", "ShyBarsPages", bar.frame, "SecureHandlerStateTemplate")
	holder:Hide()
	holder:SetAllPoints(bar.frame)
	Pager.forward = Cap("Forward", K.ends.forward)
	Pager.back = Cap("Back", K.ends.back)
	Pager.holder = holder
	shown[1], shown[2] = Pager.back, Pager.forward
end

-- At the bar's two ends, their size, over the end buttons; the chevrons in proportion.
local function Lay(bar)
	local set = T.db.bars.bar1
	local column = (ns.Bar.GROW[set.grow] or ns.Bar.GROW.rightdown).columns == true
	local level = bar.frame:GetFrameLevel()
	for _, cell in ipairs(bar.cells) do level = math.max(level, cell.button:GetFrameLevel()) end
	holder:SetFrameLevel(level + K.above)
	for name, a in pairs(K.ends) do
		local b = Pager[name]
		local point, relative, x, y, w, h = ns.Bar.PagerAt(set, a.side)
		b:ClearAllPoints()
		b:SetPoint(point, holder, relative, x, y)
		b:SetSize(w, h)
		local way = column and "column" or "row"
		local c = a.coords[way]
		b.cap:SetTexCoord(unpack(c))
		b.lit:SetTexCoord(unpack(c))
		local thick = column and h or w
		local size = thick * K.glyph
		local toward = a.side * thick * K.toward
		local x0, y0 = column and 0 or toward, column and toward or 0
		local down = thick * K.cut.down
		for _, tex in ipairs({ b.edge, b.glyph }) do
			tex:SetSize(size, size)
			tex:SetRotation(a.turn[way])
			tex:ClearAllPoints()
		end
		b.glyph:SetPoint("CENTER", b, "CENTER", x0, y0)
		b.edge:SetPoint("CENTER", b, "CENTER", x0, y0 - down)
	end
end

function Pager.Extras()
	return driven and shown or NONE
end

---------------------------------------------------------------------------
-- As the settings say
---------------------------------------------------------------------------

function Pager.Apply()
	ns.Safe("shybars.pages", function()
		local bar = ns.Bar.Get("bar1")
		if not (bar and bar.frame) then return end
		local want = Wanted() and true or false
		if want and not holder then Make(bar) end
		if not holder then return end
		if want ~= driven then
			driven = want
			if want then
				RegisterStateDriver(holder, "visibility", K.rule)
			else
				UnregisterStateDriver(holder, "visibility")
				holder:Hide()
			end
			-- (The bar's hover takes them in, or lets them go.)
			Shy.Bars.Touch()
		end
		if want then Lay(bar) end
	end)
end

-- (A page turned under the mouse: its name again.)
local events = CreateFrame("Frame")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:SetScript("OnEvent", Shy.Clocked("ShyBars: the page's name", function()
	if not holder or KeybindFrames_InQuickKeybindMode() then return end
	for _, b in ipairs(shown) do
		if b.over then Name(b) end
	end
end))
