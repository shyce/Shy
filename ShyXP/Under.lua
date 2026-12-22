-- Under the action bars: your XP and the reputation you watch as one piece, its edges those of the console's
-- floor (ShyDock's UnderSpan), its top a seam under it, everything in whole screen pixels. One height always: two
-- bars split by a hairline, or one filling it, so the console is never laid out again when you start or stop
-- watching a faction. Without the console it stands at the bottom of the screen's middle, as the game's bar did.
-- Right under the console's bars it nestles in the housing's foot (ShyDock's UnderNest): the housing's frame grows down
-- round it, the piece as wide as the bars, a seam between them, no frame of its own. Anywhere else it wears the theme's
-- look as a slim piece does (the look's mini border), the bars inside the border: in by as much of it as leaves a bar
-- room for its words, since the piece keeps its height in every look.
-- ShyPanel's info bar, when it stands here, is the piece's last row, under a hairline: one more
-- bar's height for as long as it is switched on, whatever it has to say. With the bars elsewhere it is the piece:
-- its row a bar tall inside the widest border a look may stand round it, so that too is one height in every look.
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
	text = UI.TYPE.tiny,                -- the words' size
	inset = 6,               -- from a bar's ends to its words
	least = 3,               -- pixels: never thinner
	thin = 7.5,              -- a bar inside a look's border keeps this much, in units: its words' room
	seam = Shy.HUD.SEAM,     -- the gap under it, the console's seam
	width = 1024,            -- without the console
	id = "shyxp-under",      -- its piece of the screen (Shy.HUD), and the game's bars it stands in for
	title = "Experience bar",
	game = { "game.MainStatusTrackingBarContainer", "game.SecondaryStatusTrackingBarContainer" },
	made = 20, min = { 120, 4 }, max = { 4096, 200 },   -- its made size and the sizes it may flow to, in units
	level = 40,              -- over the console's housings (LOW, 30): what a look grows out of their edges goes behind the bars
	hints = { { "left", "Shift: share" }, { "right", "Track" } },
}

local piece, rows

-- Whether the game's own bar fits under the console's bars: Edit Mode keeps it wider than most (ShyDock's
-- UnderFitsGame). Where it doesn't, ours stands there in its stead, as wide as the bars.
function ns.GameFits()
	return Shy.Console.UnderFitsGame()
end

-- The bars stand here, ours.
local function Bars()
	return ns.Place() == "under" and (ns.Style() ~= "blizzard" or not ns.GameFits())
end

-- ShyPanel's bar stands here.
local function Panel()
	return Shy.addons.Panel
end
local function Facts()
	local panel = Panel()
	return panel ~= nil and panel:Under() == true
end

-- Whether the row under the action bars is free for ShyPanel's bar: not while the game's own bars stand there.
function U.Free()
	return not (ns.Place() == "under" and ns.Style() == "blizzard" and ns.GameFits())
end

function U.On()
	if T.asleep then return false end
	return Bars() or Facts()
end

-- Units a pixel where the piece stands (UIParent's scale).
local function Pixel()
	local per = Shy.UI.Per(UIParent)
	return per and 1 / per or 1
end

-- The most of a look's border that stands round the bars, in pixels: what leaves a bar room for its words.
local function Most(px, bar)
	return math.max(1, bar + 1 - math.floor(K.thin / px + 0.5))
end

-- In pixels: a bar, and the whole piece (an edge, a bar, the hairline, a bar, an edge; with the facts under them
-- a hairline and their row, a bar tall). The facts alone: their row inside the widest border.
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

-- What stands there, in a word or two, and whether a bar is part of it: for whoever draws the room.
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

-- What the two rows show: XP over the faction you watch while you level, else whichever there is.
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
	-- Nestled, no frame of ours is under it: its empty part is a share of the housing's ground, as the meter's rows.
	local track = bar:CreateTexture(nil, "ARTWORK", nil, -1)
	track:SetAllPoints()
	Shy.Skin.Hatch(track)
	Shy.Skin.grounded[track] = true
	Shy.Skin.GroundTrack(track)
	track:Hide()
	bar.track = track
	-- Its words at its two ends, in the text face (its own outlined title words stay hidden): what it is at the
	-- left, how far along at the right.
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

-- The piece is one of the screen's (Shy.HUD): its outline in Edit Mode is the strip itself. Docked under the bars it
-- flows with them, as wide as they are, and the housing behind them goes round it. Else it stands where Place says.
local function Build()
	piece = Shy.HUD.Create({
		id = K.id, addon = ADDON, group = "screen", title = K.title, name = "ShyXPUnder",
		width = K.width, height = K.made, point = { "BOTTOM", "BOTTOM", 0, K.seam },
		shown = function() return U.standing == true end,
		grip = { flow = true, wide = true, min = K.min, max = K.max, points = { "LEFT", "RIGHT" } },
		stack = true,
		-- (Housed as the action bars are: its own housing alone, theirs under them.)
		housed = true,
	})
	-- The game's own bar is away while this stands in for it: no outline of it in Edit Mode.
	if Shy.HUD.StandIn then
		for _, id in ipairs(K.game) do Shy.HUD.StandIn(id, U.Seen) end
	end
	-- (On the floor, under the game's bars.)
	if Shy.Layers then
		Shy.Layers.Put(piece, "floor", K.level)
	else
		piece:SetFrameStrata("LOW")
		piece:SetFrameLevel(K.level)
	end
	local level = piece:GetFrameLevel()
	rows = { Row(), Row() }
	U.rows = rows
	-- Its own frame, put away while it nestles in the housing's foot.
	local art = CreateFrame("Frame", nil, piece)
	art:SetAllPoints()
	art:SetFrameLevel(level)
	UI.Panel(art, { hud = true, mini = true, slim = true, brackets = false, line = false })
	-- (A look's line stands over the bars: they sit inside it and its shadow.)
	art.shyLineOver = rows[1]
	piece.art = art
	-- The hairlines between its rows, and the seam over it in the housing.
	piece.lines = CreateFrame("Frame", nil, piece)
	piece.lines:SetAllPoints()
	piece.lines:SetFrameLevel(level + 2)
	piece.hairline = Line()
	piece.rule = Line()
	piece.rule:Hide()
	piece.seam = Line()
	piece.seam:Hide()
end

-- The housing lets the strip go (it is put away, or stands elsewhere).
local function Unnest()
	Shy.Console.UnderNest(nil)
end

-- Stands it where it goes, every edge on a pixel, and lays the rows out for what they show.
local function Snap(v, px) return math.floor(v / px + 0.5) * px end

-- Shown or put away through the screen's pieces (Shy.HUD), so its outline comes and goes with it.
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
	-- (ShyPanel's line, made once: the one it lent before stays while that part is on.)
	if facts and not (piece.glance and piece.glanceBy == Panel()) then
		if piece.glance then piece.glance:Hide() end
		piece.glance, piece.glanceBy = Panel():Line(piece), Panel()
	end
	local px, bar, tall = Sizes()
	local h = tall * px
	local HUD = Shy.HUD
	local nested, gap
	-- In a group that wears a housing it is part of it, its frame the housing's: docked under the bars, or with a bar
	-- docked to it.
	local joined = Shy.Housings and Shy.Housings.Groups and Shy.Housings.Groups.Of(piece) ~= nil
	U.host = HUD.HostOf(piece)
	if U.host then
		-- Docked (under the bars): the screen's pieces seat it and give it its width, its height its own.
		Unnest()
		-- (Its own width is the one it stands at free, kept for when it is taken off: the dock gives it its host's.)
		local wide = Shy.Console.UnderWidth()
		HUD.Made(piece, wide and Snap(wide, px) or K.width, h)
		Stand(true)
	else
		-- In the housing's foot where it takes it in, else in the room under the floor.
		local left, right, top
		left, right, top, gap = Shy.Console.UnderNest(h)
		nested = left ~= nil
		if not nested then left, right, top = Shy.Console.UnderSpan() end
		if not left then
			local half = UIParent:GetWidth() / 2
			left, right, top = half - K.width / 2, half + K.width / 2, K.seam + h
		end
		left, right, top = Snap(left, px), Snap(right, px), Snap(top, px)
		-- (The width it is made at: one you gave it with a handle stays yours.)
		HUD.Made(piece, right - left, h)
		HUD.SetHome(piece, { "TOPLEFT", "BOTTOMLEFT", left, top })
		Stand(true)
	end
	U.joined = joined == true
	-- A look's own make of the game's bars (UI.PieceDress "xp"): each bar wears it, and no frame of ours where it
	-- says none.
	local D = UI.Dressed("xp")
	piece.art:SetShown(not (nested or joined or (D and D.bare)))
	-- Nestled: the seam half way down the rim between the bars and it, as wide as the bars.
	piece.seam:SetShown(nested == true)
	nested = nested or joined
	if gap then
		local up = math.max(1, math.floor(gap / 2 / px + 0.5)) * px
		piece.seam:ClearAllPoints()
		piece.seam:SetPoint("BOTTOMLEFT", piece, "TOPLEFT", 0, up)
		piece.seam:SetPoint("BOTTOMRIGHT", piece, "TOPRIGHT", 0, up)
		piece.seam:SetHeight(px)
	end

	-- The bars inside the look's border, in whole pixels: a pixel at least, and no more than leaves a bar its words.
	-- Nestled, the housing's frame is round it: its rows run the bars' width, the facts alone in the middle of their room.
	local edge, side
	if nested then
		edge, side = bars and 1 or Most(px, bar), 0
	else
		local border = UI.LookBorder(piece.art.shyLook)
		edge = math.max(1, math.min(math.floor(border / px + 0.5), Most(px, bar)))
		side = edge
	end
	local slim = bar + 1 - edge   -- a bar of two, in pixels
	local one, two = rows[1], rows[2]
	-- A look that lays its art over the bars (snow, moss): each bar's fill washes it in its color, its words over that.
	local raised = not (nested or D) and UI.LookRaised(piece.art.shyLook) or nil
	-- (Dressed, the second bar stands over the first's shadow.)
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
	-- One bar fills the room of two. Dressed, it keeps the height its dress is drawn for, in the middle of that room.
	local whole = 2 * slim + 1
	local tall = whole
	if D and not second then tall = math.min(whole, math.max(K.least, math.floor(D.tall / px + 0.5))) end
	local drop = math.floor((whole - tall) / 2)
	one:ClearAllPoints()
	one:SetPoint("TOPLEFT", side * px, -(edge + drop) * px)
	one:SetPoint("TOPRIGHT", -side * px, -(edge + drop) * px)
	one:SetShown(first ~= nil)
	-- The facts' row: under the bars and a hairline, or the whole piece while no bar shows.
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
	-- (A dressed bar's own frame parts the two.)
	piece.rule:SetShown(facts and first ~= nil and not D)
	if not first then
		piece.hairline:Hide()
		two:Hide()
	elseif second then
		one:SetHeight(slim * px)
		piece.hairline:ClearAllPoints()
		piece.hairline:SetPoint("TOPLEFT", side * px, -(edge + slim) * px)
		piece.hairline:SetPoint("TOPRIGHT", -side * px, -(edge + slim) * px)
		piece.hairline:SetHeight(px)
		piece.hairline:SetShown(not D)
		two:ClearAllPoints()
		two:SetPoint("TOPLEFT", side * px, -(edge + slim + 1) * px)
		two:SetPoint("TOPRIGHT", -side * px, -(edge + slim + 1) * px)
		two:SetHeight(slim * px)
		two:Show()
	else
		one:SetHeight(tall * px)
		piece.hairline:Hide()
		two:Hide()
	end
	piece:Show()
	U.Refresh()
	-- (The facts' row just came up: it says them all.)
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
	-- (It takes or drops its own frame as the housing behind its group comes or goes.)
	-- (Its dock let go, as a layout without one comes: placed again, never left at the home it had before.)
	Shy:On("SHY_HOUSINGS", function()
		if not (piece and U.standing) then return end
		local host = Shy.HUD.HostOf(piece)
		if host ~= U.host then return U.Place() end
		if (Shy.Housings.Groups.Of(piece) ~= nil) ~= U.joined then U.Place() end
	end)
	Shy:On("SHY_HUD_MOVED", function(box) if box == piece then U.Place() end end)
	-- Another look, or its frame's weight: the bars stand inside its border. (Put away, the place that brings it back
	-- lays it in the look then; out of sight with the UI, as it next shows.)
	Shy:On("SHY_THEME", function()
		if not (piece and piece:IsShown()) then return end
		if not Shy.WhenSeen(piece, "xp: the look", U.Place) then U.Place() end
	end)
	U.Place()
end
