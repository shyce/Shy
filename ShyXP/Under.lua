-- Our XP and reputation bars under the action bars, in one frame ("the piece").
--
-- The piece can be in three places:
--   docked      attached to another frame in Edit Mode. ShyCore sets its position and width
--   nested      on a ShyDock layout, inside the bottom of the frame around the action bars (UnderNest)
--   alone       below the action bars, or at the bottom of the screen without a ShyDock layout
-- Nested, or docked where the bars around it share a frame, it has no border.
--
-- It's the same height with one bar or two, so the layout above doesn't move when you start or stop tracking a
-- reputation. ShyPanel's info bar ("facts" in the code) can be its last row, or the only one.
--
-- Sizes are worked out in whole screen pixels, then multiplied by `px`, the size of a pixel in units.
--
--   Room(), Free(), Label()   see UnderRoom, UnderFree and UnderLabel in API.lua
--   Place()                   lays everything out
--   Refresh()                 updates the numbers
--   Seen()                    true if it's on screen

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local UI = Shy.UI
local C = UI.colors

local U = {}
ns.Under = U

local K = {
	bar = 10,                -- a bar's height in units
	text = UI.TYPE.tiny,     -- text size
	inset = 6,               -- from a bar's ends to its text
	least = 3,               -- a bar's least height in pixels
	thin = 7.5,              -- a bar's least height in units inside a border, so its text still fits
	seam = Shy.HUD.SEAM,     -- the gap below the piece
	width = 1024,            -- without a ShyDock layout
	id = "shyxp-under",
	title = "Experience bar",
	game = { "game.MainStatusTrackingBarContainer", "game.SecondaryStatusTrackingBarContainer" },   -- Edit Mode ids
	made = 20, min = { 120, 4 }, max = { 4096, 200 },   -- height before the first layout, then the size limits
	level = 40,              -- above the art of the frame around the action bars (30)
}

local piece, rows

-- False if the game's bar is too wide for the space under the action bars. Ours is used then, in either style.
function ns.GameFits()
	return Shy.Console.UnderFitsGame()
end

-- True if our bars are in the piece.
local function Bars()
	return ns.Place() == "under" and not ns.OnGameBars()
end

local function Panel()
	return Shy.addons.Panel
end
-- True if ShyPanel's info bar is in the piece.
local function Facts()
	local panel = Panel()
	return panel ~= nil and panel:Under() == true
end

function U.Free()
	return not ns.OnGameBars()
end

function U.On()
	if T.asleep then return false end
	return Bars() or Facts()
end

-- The size of a screen pixel in units.
local function Pixel()
	local per = Shy.UI.Per(UIParent)
	return per and 1 / per or 1
end

-- The thickest border that still leaves a bar K.thin units, in pixels. The piece's height is fixed, so a thicker border
-- makes the bars thinner.
local function Most(px, bar)
	return math.max(1, bar + 1 - math.floor(K.thin / px + 0.5))
end

-- Returns units per pixel, then a row's height and the piece's height in pixels. Counted with a 1 pixel border, two
-- bars and a line between the rows. The info bar alone gets the thickest border.
local function Sizes()
	local px = Pixel()
	local bar = math.max(K.least, math.floor(K.bar / px + 0.5))
	local bars, facts = Bars(), Facts()
	if facts and not bars then return px, bar, bar + 2 * Most(px, bar) end
	local inside = (bars and (2 * bar + 1) or 0) + (facts and bar or 0) + ((bars and facts) and 1 or 0)
	return px, bar, inside + 2
end

local function Seam()
	return Shy.Console.Seam() or K.seam
end

function U.Label()
	if not U.On() then return nil end
	local bars, facts = Bars(), Facts()
	return (bars and facts) and "XP bar and info bar" or facts and "Info bar" or "XP bar", bars
end

function U.Room()
	if not U.On() then return nil end
	local px, _, tall = Sizes()
	return tall * px + Seam()
end

-- What the first and second bar show: "xp", "rep" or nil.
local function Sources()
	local xp, rep = S.Active(), ns.Rep ~= nil and ns.Rep.Watched() ~= nil
	if xp and rep then return "xp", "rep" end
	if xp then return "xp" end
	if rep then return "rep" end
end

local function Line()
	local t = piece.lines:CreateTexture(nil, "BORDER")
	t:SetSnapToPixelGrid(true)
	t:SetTexelSnappingBias(0)
	UI.Paint(t, C.border)
	return t
end

local function Row()
	local bar = ns.CreateXPBar(piece, true)
	-- The background of the bar's empty part, for when the piece has no panel behind it.
	local track = bar:CreateTexture(nil, "ARTWORK", nil, -1)
	track:SetAllPoints()
	Shy.Skin.Hatch(track)
	Shy.Skin.grounded[track] = true
	Shy.Skin.GroundTrack(track)
	track:Hide()
	bar.track = track
	-- Used instead of bar.text, which stays hidden.
	local words = CreateFrame("Frame", nil, bar)
	words:SetAllPoints()
	words:SetFrameLevel(bar:GetFrameLevel() + 2)
	bar.words = words
	bar.left = UI.Text(words, "", K.text, false, C.text)
	bar.left:SetPoint("LEFT", K.inset, 0)
	bar.right = UI.Text(words, "", K.text, false, C.text)
	bar.right:SetPoint("RIGHT", -K.inset, 0)
	bar:EnableMouse(true)
	bar:SetScript("OnEnter", function(self)
		self.hovered = true
		U.Refresh()
		if T.db.tooltip then ns.ShowSummaryTooltip(self, self.source) end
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
	piece = Shy.HUD.Create({
		id = K.id, addon = ADDON, group = "screen", title = K.title, name = "ShyXPUnder",
		width = K.width, height = K.made, point = { "BOTTOM", "BOTTOM", 0, K.seam },
		shown = function() return U.standing == true end,
		grip = { flow = true, wide = true, min = K.min, max = K.max, points = { "LEFT", "RIGHT" } },
		stack = true,
		housed = true,
	})
	-- Hides the outline of the game's bars in Edit Mode while ours is on screen.
	if Shy.HUD.StandIn then
		for _, id in ipairs(K.game) do Shy.HUD.StandIn(id, U.Seen) end
	end
	if Shy.Layers then
		Shy.Layers.Put(piece, "floor", K.level)
	else
		piece:SetFrameStrata("LOW")
		piece:SetFrameLevel(K.level)
	end
	local level = piece:GetFrameLevel()
	rows = { Row(), Row() }
	U.rows = rows
	-- The background and border, hidden when the frame around the action bars takes their place.
	local art = CreateFrame("Frame", nil, piece)
	art:SetAllPoints()
	art:SetFrameLevel(level)
	UI.Panel(art, { hud = true, mini = true, slim = true, brackets = false, line = false })
	art.shyLineOver = rows[1]   -- draws the border and its shadow above the bars
	piece.art = art
	-- hairline: between the two bars. rule: above the info bar. seam: above the piece when it's nested.
	piece.lines = CreateFrame("Frame", nil, piece)
	piece.lines:SetAllPoints()
	piece.lines:SetFrameLevel(level + 2)
	piece.hairline = Line()
	piece.rule = Line()
	piece.rule:Hide()
	piece.seam = Line()
	piece.seam:Hide()
end

local function Unnest()
	Shy.Console.UnderNest(nil)
end

local function Snap(v, px) return math.floor(v / px + 0.5) * px end

-- Shows or hides the piece. Goes through Shy.HUD so its Edit Mode outline follows.
local function Stand(on)
	U.standing = on
	if not piece then return end
	Shy.HUD.Update(piece)
	Shy.HUD.Apply(piece)
end

function U.Place()
	if not U.On() then
		Stand(false)
		Unnest()
		return
	end
	local bars, facts = Bars(), Facts()
	local first, second
	if bars then first, second = Sources() end
	if not first and not facts then
		Stand(false)
		Unnest()
		return
	end
	if not piece then Build() end
	U.standing = true
	-- `glance` is the info bar's frame, made by ShyPanel.
	if facts and not (piece.glance and piece.glanceBy == Panel()) then
		if piece.glance then piece.glance:Hide() end
		piece.glance, piece.glanceBy = Panel():Line(piece), Panel()
	end
	local px, bar, tall = Sizes()
	local h = tall * px
	local HUD = Shy.HUD
	local nested, gap
	-- `joined`: it's docked with other bars, and one frame is drawn around them all.
	local joined = Shy.Housings and Shy.Housings.Groups and Shy.Housings.Groups.Of(piece) ~= nil
	U.host = HUD.HostOf(piece)
	if U.host then
		Unnest()
		-- The dock sets the width while it's attached. This is the width it goes back to when you undock it.
		local wide = Shy.Console.UnderWidth()
		HUD.Made(piece, wide and Snap(wide, px) or K.width, h)
		Stand(true)
	else
		local left, right, top
		left, right, top, gap = Shy.Console.UnderNest(h)
		nested = left ~= nil
		if not nested then left, right, top = Shy.Console.UnderSpan() end
		if not left then
			local half = UIParent:GetWidth() / 2
			left, right, top = half - K.width / 2, half + K.width / 2, K.seam + h
		end
		left, right, top = Snap(left, px), Snap(right, px), Snap(top, px)
		-- Keeps a width you dragged it to.
		HUD.Made(piece, right - left, h)
		HUD.SetHome(piece, { "TOPLEFT", "BOTTOMLEFT", left, top })
		Stand(true)
	end
	U.joined = joined == true
	-- The look's art for the bars, or nil (see XPBar.lua). `bare`: it needs no border.
	local D = UI.Dressed("xp")
	piece.art:SetShown(not (nested or joined or (D and D.bare)))
	piece.seam:SetShown(nested == true)
	nested = nested or joined   -- from here on: the piece has no border
	if gap then
		local up = math.max(1, math.floor(gap / 2 / px + 0.5)) * px
		piece.seam:ClearAllPoints()
		piece.seam:SetPoint("BOTTOMLEFT", piece, "TOPLEFT", 0, up)
		piece.seam:SetPoint("BOTTOMRIGHT", piece, "TOPRIGHT", 0, up)
		piece.seam:SetHeight(px)
	end

	-- The border in pixels: `edge` at the top and bottom, `side` at the left and right.
	local edge, side
	if nested then
		edge, side = bars and 1 or Most(px, bar), 0
	else
		local border = UI.LookBorder(piece.art.shyLook)
		edge = math.max(1, math.min(math.floor(border / px + 0.5), Most(px, bar)))
		side = edge
	end
	local slim = bar + 1 - edge   -- the height of each bar when there are two, in pixels
	local one, two = rows[1], rows[2]
	-- Art the look draws over the bars, like snow or moss (see bar:Wash in XPBar.lua).
	local raised = not (nested or D) and UI.LookRaised(piece.art.shyLook) or nil
	-- With a dress, the second bar covers the first one's shadow.
	two:SetFrameLevel(one:GetFrameLevel() + (D and 1 or 0))
	for _, row in ipairs(rows) do
		row.track:SetShown(nested and not D)
		local level = row:Wash(raised)
		row.words:SetFrameLevel(math.max(row:GetFrameLevel() + 2, (level or 0) + 1))
		row:Dress(D)
		UI.DressWords(row.left, D and D.words)
		UI.DressWords(row.right, D and D.words)
	end
	one.source, two.source = first, second
	-- One bar is as tall as two. With a dress it's D.tall at most, and centered in that space by `drop`.
	local whole = 2 * slim + 1
	local tall = whole
	if D and not second then tall = math.min(whole, math.max(K.least, math.floor(D.tall / px + 0.5))) end
	local drop = math.floor((whole - tall) / 2)
	-- With two bars, `each` is their height and `down` is where the second starts. In a dress with `lap` they overlap by
	-- that much, so they share one edge.
	local each, down = slim, slim + 1
	if D and D.lap and second then
		each = math.floor(whole * D.tall / (2 * D.tall - D.lap) + 0.5)
		down = whole - each
	end
	one:ClearAllPoints()
	one:SetPoint("TOPLEFT", side * px, -(edge + drop) * px)
	one:SetPoint("TOPRIGHT", -side * px, -(edge + drop) * px)
	one:SetShown(first ~= nil)
	-- The info bar, below the bars or filling the piece.
	local glance = piece.glance
	local stood = glance ~= nil and glance:IsVisible()
	if glance then
		local from = first and (edge + 2 * slim + 2) or edge
		glance:ClearAllPoints()
		glance:SetPoint("TOPLEFT", side * px, -from * px)
		glance:SetPoint("BOTTOMRIGHT", -side * px, edge * px)
		glance:SetShown(facts and piece.glanceBy == Panel())
		piece.rule:ClearAllPoints()
		piece.rule:SetPoint("TOPLEFT", side * px, -(from - 1) * px)
		piece.rule:SetPoint("TOPRIGHT", -side * px, -(from - 1) * px)
		piece.rule:SetHeight(px)
	end
	-- A dress has a frame around each bar, so it needs no lines between them.
	piece.rule:SetShown(facts and first ~= nil and not D)
	if not first then
		piece.hairline:Hide()
		two:Hide()
	elseif second then
		one:SetHeight(each * px)
		piece.hairline:ClearAllPoints()
		piece.hairline:SetPoint("TOPLEFT", side * px, -(edge + slim) * px)
		piece.hairline:SetPoint("TOPRIGHT", -side * px, -(edge + slim) * px)
		piece.hairline:SetHeight(px)
		piece.hairline:SetShown(not D)
		two:ClearAllPoints()
		two:SetPoint("TOPLEFT", side * px, -(edge + down) * px)
		two:SetPoint("TOPRIGHT", -side * px, -(edge + down) * px)
		two:SetHeight(each * px)
		two:Show()
	else
		one:SetHeight(tall * px)
		piece.hairline:Hide()
		two:Hide()
	end
	piece:Show()
	U.Refresh()
	-- The info bar doesn't update while it's hidden.
	if glance and facts and not stood then Panel():Refresh() end
end

function U.Seen()
	return piece ~= nil and piece:IsVisible()
end

function U.Refresh()
	if not (piece and piece:IsShown()) then return end
	for _, bar in ipairs(rows) do
		if bar:IsShown() and bar.source then
			bar:Update()
			local on = T.db.barText == "always" or (T.db.barText == "hover" and bar.hovered)
			if on then
				local left, right = ns.BarParts(bar.source)
				if bar.saidLeft ~= left then
					bar.saidLeft = left
					bar.left:SetText(left)
				end
				if bar.saidRight ~= right then
					bar.saidRight = right
					bar.right:SetText(right)
				end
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
	local fitted, styled, over   -- GameFits, Style and OverGame at the last check
	-- A layout change can change which bars are in use. If it did, this updates everything and returns true.
	local function Restyled()
		local style, on = ns.Style(), ns.OverGame()
		if style == styled and on == over then return false end
		fitted, styled, over = ns.GameFits(), style, on
		if ns.Refresh then ns.Refresh() end
		return true
	end
	Shy:On("SHY_CONSOLE", function()
		if Restyled() then return end
		-- Only when it changes, because showing the game's bars moves them, and that fires SHY_CONSOLE again.
		local fits = ns.GameFits()
		if fits ~= fitted then
			fitted = fits
			if ns.ApplyBlizzardBar then ns.ApplyBlizzardBar() end
		end
		U.Place()
	end)
	-- SHY_CONSOLE doesn't fire when neither the old nor the new layout is ShyDock's.
	Shy:On("SHY_LAYOUTS", function(what) if what == "active" then Restyled() end end)
	Shy:On("SHY_SLAB", function() if not Restyled() and ns.Update then ns.Update() end end)
	Shy:On("SHY_XP_MODE", U.Place)
	-- It was docked or undocked, or the frame around its group came or went.
	Shy:On("SHY_HOUSINGS", function()
		if not (piece and U.standing) or Restyled() then return end
		local host = Shy.HUD.HostOf(piece)
		if host ~= U.host then return U.Place() end
		if (Shy.Housings.Groups.Of(piece) ~= nil) ~= U.joined then U.Place() end
	end)
	Shy:On("SHY_HUD_MOVED", function(box) if box == piece and not Restyled() then U.Place() end end)
	-- A new look can have a thicker border.
	Shy:On("SHY_THEME", function()
		if not (piece and piece:IsShown()) then return end
		if not Shy.WhenSeen(piece, "xp: the look", U.Place) then U.Place() end
	end)
	U.Place()
end
