-- Shy.UI's meter rows: a square class icon, then a class-colored bar with a name on the left and a number on the right.
-- The game's damage meter (ShySkin's Meter.lua) and the threat meter (ShyThreat) both use these sizes, fonts and marks.
-- A look changes them for both with its `rows` (UI.LookKind).

local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors

UI.BAR_ROW = {
	side = 5,               -- from the piece's edge to a row's left and right end
	icon = 3,               -- between the icon and the bar
	text = UI.TYPE.body,    -- font size of the name and the number
	inset = 5,              -- from the bar's ends to the name and the number
	between = 6,            -- the least space between the name and the number
	scroll = 2,             -- width of the scroll marker
	line = 0.75,            -- alpha of the outline around your own bar
	wash = 0.07,            -- alpha of the highlight over your own bar
}
local ROW = UI.BAR_ROW

-- How much taller than Edit Mode's bar height a row is drawn. Rows touch at the game's default bar spacing and below.
-- A wider spacing leaves the rest as a gap.
-- spacing: the damage meter's bar spacing. It can be nil or secret, which counts as the default.
function UI.BarReach(spacing)
	local most = DAMAGE_METER_DEFAULT_BAR_SPACING or 4
	if issecretvalue(spacing) or type(spacing) ~= "number" then return most end
	return math.max(0, math.min(most, spacing))
end

-- Sets the font of a name or a number on a bar. For a font string of the game's, kit is the Shy.Skin kit that restores it.
function UI.BarWords(fs, kit)
	if kit then kit:FontObject(fs, UI.BarFont(ROW.text)) else fs:SetFontObject(UI.BarFont(ROW.text)) end
	UI.BarShadow(fs)
end

-- Shows a name on one line without "...". A name that doesn't fit loses its last word instead, such as the surname. The
-- text wraps, and a frame that clips its children shows only the first line. Nothing is measured, so the name can be
-- secret. Only for left-aligned text: a first word wider than the frame would lose its first letters if it were aligned
-- to the right.
--   parent   the frame the name is on
--   make     make(frame) returns the font string, created on `frame`
-- Returns the font string and the clipping frame. The caller anchors that frame and makes it one line tall.
function UI.WholeWords(parent, make)
	local clip = CreateFrame("Frame", nil, parent)
	clip:SetClipsChildren(true)
	-- The text is on a child frame, because SetClipsChildren doesn't clip a frame's direct regions.
	local inner = CreateFrame("Frame", nil, clip)
	inner:SetAllPoints()
	local fs = make(inner)
	fs:SetPoint("TOPLEFT")
	fs:SetPoint("TOPRIGHT")
	fs:SetJustifyV("TOP")
	fs:SetWordWrap(true)
	return fs, clip
end

-- The name on a bar, as UI.WholeWords returns it.
local function BarName(frame) return UI.Words(frame, UI.BarFont(ROW.text), nil, { world = true }) end
function UI.BarName(bar) return UI.WholeWords(bar, BarName) end

-- Adds the background behind a bar's fill: the bar's texture, as dark as the Background setting makes it. Only for bars
-- an addon of ours created. Blizzard's bars get the same one from kit:Bar(bar, { track = "ground" }).
function UI.BarGround(bar)
	local Skin = Shy.Skin
	local ground = bar:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	Skin.Hatch(ground)
	Skin.grounded[ground] = true
	Skin.GroundTrack(ground)
	return ground
end

-- The light on a bar's fill: a bright top edge, a dark bottom edge and a bright end.
-- UI.BAR_SHINE lists the textures. part.Make(bar, fill) creates one: a texture of `bar`, anchored to the region `fill`.
-- UI.BarShines() is false in a look whose rows have none (`plain`).
local function Shine(key, color, alpha, layer, from, to, side, size)
	return { key = key, Make = function(bar, fill)
		local t = bar:CreateTexture(nil, "ARTWORK", nil, layer)
		t:SetColorTexture(color, color, color, alpha)
		t:SetPoint(from, fill, from)
		t:SetPoint(to, fill, to)
		t[side](t, size)
		return t
	end }
end
UI.BAR_SHINE = {
	Shine("faceLit", 1, 0.16, 3, "TOPLEFT", "TOPRIGHT", "SetHeight", 1),
	Shine("faceShade", 0, 0.4, 3, "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight", 1),
	Shine("faceTip", 1, 0.3, 4, "TOPRIGHT", "BOTTOMRIGHT", "SetWidth", 2),
}
function UI.BarShines()
	local rows = UI.LookSays("rows")
	return not (rows and rows.plain)
end

-- The mark on your own bar: an outline and a faint highlight over it. Returns the frame, which the caller shows and hides.
-- mark:Look() sets the alphas for the current look. Call it again when the look changes.
local SIDES = { { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
	{ "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }
local function Look(mark)
	local rows = UI.LookSays("rows")
	local says = rows and rows.mine or ROW
	Theme.Paint(mark.wash, C.text, says.wash)
	for _, line in ipairs(mark.lines) do
		Theme.Paint(line, C.text, says.line)
		line:SetShown(says.line > 0)
	end
end
function UI.BarMine(bar)
	local mark = CreateFrame("Frame", nil, bar)
	mark:SetAllPoints()
	mark.wash = mark:CreateTexture(nil, "BACKGROUND")
	mark.wash:SetAllPoints()
	mark.lines = {}
	for i, side in ipairs(SIDES) do
		local line = mark:CreateTexture(nil, "ARTWORK")
		line:SetPoint(side[1])
		line:SetPoint(side[2])
		line[side[3]](line, 1)
		mark.lines[i] = line
	end
	mark.Look = Look
	mark:Look()
	return mark
end
