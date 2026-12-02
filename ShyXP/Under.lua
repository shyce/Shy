-- Under the action bars: your XP and the reputation you watch as one piece, its edges those of the console's
-- floor (ShyDock's UnderSpan), its top a seam under it, everything in whole screen pixels. One height always: two
-- bars split by a hairline, or one filling it, so the console is never laid out again when you start or stop
-- watching a faction. Without the console it stands at the bottom of the screen's middle, as the game's bar did.
-- It wears the theme's look as a slim piece does (the look's mini border), the bars inside the border: in by as
-- much of it as leaves a bar room for its words, since the piece keeps its height in every look.
--
--   ns.Under.Room()      the height the console keeps for it (the piece and the seam under it), nil when not in use
--   ns.Under.Refresh()   said again; ns.Under.Place() stood again (the console moved, the scale changed)

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local UI = Shy.UI
local C = UI.colors

local U = {}
ns.Under = U

local K = {
	bar = 10,                -- a bar's height in units, rounded to whole pixels where it stands: room for its words
	text = 9,                -- the words' size
	inset = 6,               -- from a bar's ends to its words
	least = 3,               -- pixels: never thinner
	thin = 7.5,              -- a bar inside a look's border keeps this much, in units: its words' room
	seam = 4,                -- the gap under it, the console's seam
	width = 1024,            -- without the console
	hints = { { "left", "Shift: share" }, { "right", "Track" } },
}

local piece, rows

-- Whether the game's own bar fits under the console's bars: Edit Mode keeps it wider than most (ShyDock's
-- UnderFitsGame). Where it doesn't, ours stands there in its stead, as wide as the bars.
function ns.GameFits()
	local dock = Shy.addons.Dock
	if dock and dock.UnderFitsGame then return dock:UnderFitsGame() end
	return true
end

function U.On()
	return ns.Place() == "under" and (ns.Style() ~= "blizzard" or not ns.GameFits())
end

-- Units a pixel where the piece stands (UIParent's scale).
local function Pixel()
	local scale = UIParent:GetEffectiveScale()
	if issecretvalue(scale) or not scale or scale <= 0 then return 1 end
	return PixelUtil.GetPixelToUIUnitFactor() / scale
end

-- In pixels: a bar, and the whole piece (an edge, a bar, the hairline, a bar, an edge).
local function Sizes()
	local px = Pixel()
	local bar = math.max(K.least, math.floor(K.bar / px + 0.5))
	return px, bar, 2 * bar + 3
end

local function Seam()
	local dock = Shy.addons.Dock
	return dock and dock.Seam and dock:Seam() or K.seam
end

function U.Room()
	if not U.On() then return nil end
	local px, _, tall = Sizes()
	return tall * px + Seam()
end

-- What the two rows show: XP over the faction you watch while you level, else whichever there is.
local function Sources()
	local xp, rep = S.Active(), ns.Rep ~= nil and ns.Rep.Watched() ~= nil
	if xp and rep then return "xp", "rep" end
	if xp then return "xp" end
	if rep then return "rep" end
end

local function Line(layer)
	local t = piece:CreateTexture(nil, layer or "BORDER")
	t:SetSnapToPixelGrid(true)
	t:SetTexelSnappingBias(0)
	UI.Paint(t, C.border)
	return t
end

local function Row()
	local bar = ns.CreateXPBar(piece, true)
	-- Its words at its two ends, in the text face (its own outlined title words stay hidden): what it is at the
	-- left, how far along at the right.
	local words = CreateFrame("Frame", nil, bar)
	words:SetAllPoints()
	words:SetFrameLevel(bar:GetFrameLevel() + 2)
	bar.left = UI.Text(words, "", K.text, false, C.text)
	bar.left:SetPoint("LEFT", K.inset, 0)
	bar.right = UI.Text(words, "", K.text, false, C.text)
	bar.right:SetPoint("RIGHT", -K.inset, 0)
	bar:EnableMouse(true)
	bar:SetScript("OnEnter", function(self)
		self.hovered = true
		U.Refresh()
		if T.db.tooltip then ns.ShowSummaryTooltip(self, K.hints, self.source) end
	end)
	bar:SetScript("OnLeave", function(self)
		self.hovered = false
		UI.TipHide(self)
		U.Refresh()
	end)
	bar:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and IsShiftKeyDown() then ns.Share(self.source) end
		if button == "RightButton" and ns.Rep then UI.ContextMenu(self, ns.Rep.Menu) end
	end)
	return bar
end

local function Build()
	piece = CreateFrame("Frame", "ShyXPUnder", UIParent)
	piece:SetFrameStrata("LOW")
	UI.Panel(piece, { hud = true, mini = true, slim = true, brackets = false, line = false })
	piece.hairline = Line()
	rows = { Row(), Row() }
	-- (A look's line stands over the bars: they sit inside it and its shadow.)
	piece.shyLineOver = rows[1]
end

-- Stands it where it goes, every edge on a pixel, and lays the rows out for what they show.
function U.Place()
	if not U.On() then
		if piece then piece:Hide() end
		return
	end
	local first, second = Sources()
	if not first then
		if piece then piece:Hide() end
		return
	end
	if not piece then Build() end
	local px, bar, tall = Sizes()
	local function Snap(v) return math.floor(v / px + 0.5) * px end
	local dock = Shy.addons.Dock
	local left, right, top
	if dock and dock.UnderSpan then left, right, top = dock:UnderSpan() end
	if not left then
		local half = UIParent:GetWidth() / 2
		left, right, top = half - K.width / 2, half + K.width / 2, K.seam + tall * px
	end
	left, right, top = Snap(left), Snap(right), Snap(top)
	local w, h = right - left, tall * px
	piece:ClearAllPoints()
	piece:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	piece:SetSize(w, h)

	-- The bars inside the look's border, in whole pixels: a pixel at least, and no more than leaves a bar its words.
	local border = UI.LookBorder(piece.shyLook)
	local edge = math.max(1, math.min(math.floor(border / px + 0.5), bar + 1 - math.floor(K.thin / px + 0.5)))
	local slim = bar + 1 - edge   -- a bar of two, in pixels
	local one, two = rows[1], rows[2]
	one.source, two.source = first, second
	one:ClearAllPoints()
	one:SetPoint("TOPLEFT", edge * px, -edge * px)
	one:SetPoint("TOPRIGHT", -edge * px, -edge * px)
	if second then
		one:SetHeight(slim * px)
		piece.hairline:ClearAllPoints()
		piece.hairline:SetPoint("TOPLEFT", edge * px, -(edge + slim) * px)
		piece.hairline:SetPoint("TOPRIGHT", -edge * px, -(edge + slim) * px)
		piece.hairline:SetHeight(px)
		piece.hairline:Show()
		two:ClearAllPoints()
		two:SetPoint("TOPLEFT", edge * px, -(edge + slim + 1) * px)
		two:SetPoint("TOPRIGHT", -edge * px, -(edge + slim + 1) * px)
		two:SetHeight(slim * px)
		two:Show()
	else
		one:SetHeight((2 * slim + 1) * px)
		piece.hairline:Hide()
		two:Hide()
	end
	piece:Show()
	U.Refresh()
end

function U.Refresh()
	if not (piece and piece:IsShown()) then return end
	for _, bar in ipairs(rows) do
		if bar:IsShown() and bar.source then
			bar:Update()
			local on = T.db.barText == "always" or (T.db.barText == "hover" and bar.hovered)
			if on then
				local left, right = ns.BarParts(bar.source)
				bar.left:SetText(left)
				bar.right:SetText(right)
			end
			bar.left:SetShown(on)
			bar.right:SetShown(on)
		end
	end
end

function U.Start()
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	events:SetScript("OnEvent", function() U.Place() end)
	-- The console moved, or what the bars show changed (a faction watched or let go, the top level reached).
	-- (The console changed: the game's bar may fit there now, or no longer. Its bars put on or away only when that
	-- turns: showing them moves them, and a move tells the console again.)
	-- (And the bars' style, Automatic's, follows the console coming or going: everything said again then.)
	local fitted, styled
	Shy:On("SHY_CONSOLE", function()
		local fits, style = ns.GameFits(), ns.Style()
		if style ~= styled then
			fitted, styled = fits, style
			if ns.Refresh then ns.Refresh() end
			return
		end
		if fits ~= fitted then
			fitted = fits
			if ns.ApplyBlizzardBar then ns.ApplyBlizzardBar() end
		end
		U.Place()
	end)
	Shy:On("SHY_XP_MODE", U.Place)
	-- Another look, or its frame's weight: the bars stand inside its border.
	Shy:On("SHY_THEME", U.Place)
	U.Place()
end
