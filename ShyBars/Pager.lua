-- The page arrows: a "cap" at each end of the main bar with a chevron on it. They change the game's action bar
-- page, like its page keys do, and need both "Page keys" and "Page arrows" on for the main bar.
--
-- They're hidden while you control something else, because the bar shows that thing's abilities then.
--
-- A look with a `buttonFace.pager` (UI\Looks.lua) has the game's page number instead, left of the bar with an arrow above
-- and below it. Only in the game's layouts, where there's room for it.
--
--   Pager.Apply()    applies the settings, now or after combat
--   Pager.Extras()   both arrows while they're on, for bar:Extras()
--   Pager.holder     their frame, nil until needed. Pager.forward and Pager.back are the arrows.

local ADDON, ns = ...
local T = ns.T
local UI, Skin = Shy.UI, Shy.Skin
local C = Skin.colors
local pi = math.pi

local Pager = {}
ns.Pager = Pager

-- PageCap is half an ellipse with its flat side on the left, and the chevron points right. `coords` (SetTexCoord
-- corners) and `turn` rotate them so the flat side touches the bar and the chevron points away. `row` is for bars that
-- fill by rows, `column` by columns. glyph, toward and cut.down are shares of the cap's thickness.
local K = {
	cap = Shy.MEDIA .. "PageCap",
	glyph = 0.62,    -- chevron size
	toward = 0.08,   -- moves the chevron toward the round side
	cut = { down = 0.09, alpha = 0.55 },   -- a light copy of the chevron just below it, so it looks engraved
	lit = 0.3,       -- brightness on hover
	above = 6,       -- frame levels above the buttons
	skips = "Pages on your other bars are skipped.",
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
local number           -- the frame of the game's page number, nil until needed. number.text is its font string
local driven = false   -- the arrows are on
local NONE, shown = {}, {}
local WHITE = { 1, 1, 1 }

local function Wanted()
	local main = T.db.bars.bar1
	return ns.Up() and main.on == true and ns.Bar.Paged(main)
end

---------------------------------------------------------------------------
-- The arrows
---------------------------------------------------------------------------

-- b.art: the atlas name of the game's arrow without its state, or nil while it's a cap.
local function Look(b)
	b.lit:SetShown(b.over == true and not b.art)
end

-- Switches an arrow between the game's art and the cap.
local function Wear(b, art)
	if b.art == art then return end
	b.art = art
	if art then
		b:SetNormalAtlas(art .. "up")
		b:SetPushedAtlas(art .. "down")
		b:SetHighlightAtlas(art .. "mouseover")
	else
		b:ClearNormalTexture()
		b:ClearPushedTexture()
		b:ClearHighlightTexture()
	end
	for _, tex in ipairs({ b.cap, b.edge, b.glyph }) do tex:SetShown(not art) end
	Look(b)
end

-- Returns the look's `buttonFace.pager`, or nil if the caps are used.
local function GameFace()
	local _, where = Shy.Slot.GameWay()
	if not where or not Shy.Slot.GameBar() then return nil end
	local face = UI.LookSays("buttonFace")
	return face and face.pager or nil
end

local function Count()
	if number then number.text:SetText(C_ActionBar.GetActionBarPage()) end
end

-- The game's tooltip for Quick Keybind mode, where the arrows take keys for Previous and Next Action Bar.
local function BindTip(self, anchorToGameTooltip)
	QuickKeybindButtonTemplateMixin.QuickKeybindButtonSetTooltip(self, anchorToGameTooltip)
end

-- Shows the current page in the tooltip. The game skips pages that another bar shows, so the tooltip says so.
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

-- A function, so UI.Tint reads the current theme each time it paints.
local function Metal() return unpack(C.metal) end

local function Texture(b, layer, sub, file)
	local tex = b:CreateTexture(nil, layer, nil, sub)
	UI.Mipped(tex, file)
	return tex
end

local function Cap(name, a)
	local b = CreateFrame("Button", "ShyBarsPage" .. name, holder, "SecureActionButtonTemplate")
	-- Without useOnKeyDown = false, the game's "cast on key down" option would make the button ignore AnyUp clicks.
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("type", "actionbar")
	b:SetAttribute("action", a.action)
	b.command = a.command
	b.QuickKeybindButtonSetTooltip = BindTip
	b:SetScript("OnEnter", Enter)
	b:SetScript("OnLeave", Leave)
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

-- Places the game's page number and its arrows. The number is a separate frame so its text scales with the buttons.
local function LayGame(face)
	local set = T.db.bars.bar1
	local k = math.min(1, set.size / Shy.Slot.GameBar().button)
	if not number then
		number = CreateFrame("Frame", nil, holder)
		number.text = number:CreateFontString(nil, "OVERLAY", face.words.font)
		number.text:SetJustifyH("CENTER")
		Pager.number = number
	end
	number:SetScale(k)
	number:SetSize(face.w, face.h)
	number:ClearAllPoints()
	number:SetPoint("BOTTOMRIGHT", holder, "BOTTOMLEFT", set.padding / k + face.x, set.padding / k + face.y)
	number.text:SetSize(face.words.w, face.words.h)
	number.text:SetPoint("CENTER", number, "CENTER", face.words.x, 0)
	Count()
	for name, a in pairs(K.ends) do
		local b = Pager[name]
		Wear(b, face[name])
		b:ClearAllPoints()
		b:SetPoint("CENTER", number, "CENTER", 0, a.side * face.step * k)
		b:SetSize(face.button[1] * k, face.button[2] * k)
	end
	number:Show()
end

local function Lay(bar)
	local set = T.db.bars.bar1
	local column = (ns.Bar.GROW[set.grow] or ns.Bar.GROW.rightdown).columns == true
	local level = bar.frame:GetFrameLevel()
	for _, cell in ipairs(bar.cells) do level = math.max(level, cell.button:GetFrameLevel()) end
	local face = GameFace()
	holder:SetFrameLevel(face and face.level or level + K.above)
	if face then return LayGame(face) end
	if number then number:Hide() end
	for name, a in pairs(K.ends) do
		local b = Pager[name]
		Wear(b, nil)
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
-- Settings and events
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
			Shy.Bars.Touch()
		end
		if want then Lay(bar) end
	end)
end

-- The page changed, so update the number, and the tooltip if it's showing.
local events = CreateFrame("Frame")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:SetScript("OnEvent", Shy.Clocked("ShyBars: the page's name", function()
	Count()
	if not holder or KeybindFrames_InQuickKeybindMode() then return end
	for _, b in ipairs(shown) do
		if b.over then Name(b) end
	end
end))
