-- Shy.Stage: draws the immersive quest dialog (Talk.lua) and the away screen (Away.lua) in the theme's look.
--
-- Both files draw Forged themselves. For any other look, this file hides that art and shows:
--   floor      A panel of the look along the bottom of the screen. It runs past the screen's edges, so only its top
--              edge shows. Both screens have one.
--   name       The speaker's name sits on the line beside the ring, over a soft shadow. Looks with `caption` (Comic)
--              put it in a solid box in the theme color instead.
--   lines      The line across the screen, and the rule between text and answers, use the look's header line.
-- All of it follows a theme change while it's showing.
--
--   Shy.Stage.Talk(box, ui, m)   Talk.lua calls it once its dialog is built. ui: its regions. m: its measurements.
--   Shy.Stage.Floor(board, p)    Away.lua calls it once its floor is built. p: its regions, and dressed(), which is
--                                called after every change of look.
--   Shy.Stage.FloorTop()         Height of the frame along the away floor's top edge, so text can start below it. 0
--                                for Forged.
--   Shy.Stage.Dressed()          The look in use ("forged" for none of the above).
--   Shy.Stage.talk / .away       What was made: floor, plaque, caption, line, rule / floor. Nil until made.
local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local max = math.max

local Stage = {}
Shy.Stage = Stage

-- The caption box's margin around the name strip: left, top, right, bottom.
local PLAQUE_PAD = { 4, 3, 4, 3 }
-- Space above the rule for the glow some looks add to their line.
local RULE_ROOM = 10
-- How far a floor runs past the screen's sides and bottom.
local OVER = 60
-- The name on the line: `gap` right of the ring and `up` above its middle. pool: the shadow's alpha; poolWide is how
-- much wider than the name it is.
local NAME = { gap = 7, up = 11, size = UI.TYPE.figure, poolWide = 90, poolTall = 56, pool = 0.55 }

local talk, away

local function Worn()
	return Theme.Look()
end

-- Whether the look is frosted glass. The stage keeps its frost under those.
local function Frosted(look)
	local parts = UI.LookSays("parts", look)
	return parts ~= nil and parts.frost ~= nil
end

function Stage.Dressed()
	return Worn()
end

-- The floor's fill. Its alpha matches the Forged stage and ignores the Background setting, so text stays readable.
local GROUND = 0.88
local function Ground()
	local c = C.panel
	return c[1], c[2], c[3], GROUND
end

-- The caption box's fill.
local function Solid()
	local c = C.panel
	return c[1], c[2], c[3], 1
end

-- Makes a panel in the theme's look. `window` keeps it from fading with the HUD.
local function Housing(parent, level, fill)
	local f = CreateFrame("Frame", nil, parent)
	f:SetFrameLevel(level)
	UI.Panel(f, { window = true, line = false, fill = fill or Ground })
	return f
end

-- Makes a floor: its top edge on `line`, its bottom past that of `foot`.
local function Floor(parent, level, line, foot)
	local f = Housing(parent, level)
	f:SetPoint("TOPLEFT", line, "TOPLEFT", -OVER, 0)
	f:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", OVER, -OVER)
	return f
end

-- Shows or hides the art Talk.lua and Away.lua drew. Safe because they only ever change its alpha.
local function Own(list, on)
	for _, region in ipairs(list) do region:SetShown(on) end
end

-- Makes a header line along the top of `to`. `room` is the region above it that the line's glow may fill.
local function Line(owner, to, room)
	local line = UI.HeadLine(owner)
	line:SetPoint("TOPLEFT", to, "TOPLEFT")
	line:SetPoint("TOPRIGHT", to, "TOPRIGHT")
	line.room = room
	return line
end

local function DressLine(line, look, plain)
	line:SetShown(not plain)
	if not plain then UI.LookLine(line:GetParent(), line, look, line.room) end
end

local function DressTalk()
	local t = talk
	if not t then return end
	local look = Worn()
	local plain = UI.LookSays("forged", look) == true
	local caption = UI.LookSays("caption", look) and not plain
	t.floor:SetShown(not plain)
	t.plaque:SetShown(caption and t.ui.plaque:IsShown())
	t.plaque.on = caption
	-- The Forged art. Left on, the wash and floor would darken a band below the line. The dusk over the world isn't
	-- hidden: it blends the world into any floor.
	local stage = t.ui.stage
	local art = stage.art
	Own({ art.frost }, plain or Frosted(look))
	Own({ stage.wash, stage.floor, art.shade, art.glow, stage.light }, plain)
	Own({ t.ui.strip, t.ui.plaque.art.tip, t.ui.plaque.art.gloss }, plain)
	Own({ t.ui.rule }, plain)
	DressLine(t.line, look, plain)
	DressLine(t.rule, look, plain)
	-- seam: the name sits on the line instead of on a plate or caption box.
	local seam = not plain and not caption
	local name = t.ui.name
	name:ClearAllPoints()
	if seam then
		name:SetFontObject(UI.NameFont(NAME.size))
		name:SetPoint("LEFT", t.ui.ring, "RIGHT", NAME.gap, NAME.up)
	else
		name:SetFontObject(UI.NameFont(t.m.nameSize))
		name:SetPoint("LEFT", t.ui.strip, "LEFT", t.m.nameAt[1], t.m.nameAt[2])
	end
	t.pool:SetShown(seam)
	-- Theme.Letter picks dark or light text to suit the ground color it's given.
	t.caption:SetShown(caption)
	if caption then
		Theme.Letter(name, { ground = UI.colors.face })
	else
		Theme.Letter(name, { ground = false })
		UI.Ink(name, seam and function() return UI.TitleInk(C.head) end or C.head)
	end
end

local function DressAway()
	local a = away
	if not a then return end
	local plain = UI.LookSays("forged", Worn()) == true
	a.floor:SetShown(not plain)
	Own({ a.p.ground, a.p.shade, a.p.glow, a.p.light }, plain)
	Own({ a.p.frost }, plain or Frosted(Worn()))
	if a.p.dressed then a.p.dressed() end
end

function Stage.FloorTop()
	local f = away and away.floor
	if not (f and f:IsShown() and f.shyLook) then return 0 end
	local _, top = UI.LookReach(f.shyLook)
	return max(0, top or 0)
end

local function Dress()
	DressTalk()
	DressAway()
end

function Stage.Talk(box, ui, m)
	if talk then return end
	talk = { box = box, ui = ui, m = m }
	Stage.talk = talk
	-- Parented to the stage, so it shows with it and stays below the dialog, which is a strata higher.
	local stage = ui.stage
	local floor = Floor(stage, stage:GetFrameLevel() + 1, ui.line, stage)
	talk.floor = floor
	-- The caption box, behind the name.
	local plaque = Housing(box, ui.plaque:GetFrameLevel() - 1, Solid)
	plaque:SetPoint("TOPLEFT", ui.strip, "TOPLEFT", -PLAQUE_PAD[1], PLAQUE_PAD[2])
	plaque:SetPoint("BOTTOMRIGHT", ui.strip, "BOTTOMRIGHT", m.plaqueEnd + PLAQUE_PAD[3], -PLAQUE_PAD[4])
	talk.plaque = plaque
	local caption = plaque:CreateTexture(nil, "BACKGROUND", nil, -5)
	caption:SetPoint("TOPLEFT", 1.5, -1.5)
	caption:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
	Theme.Paint(caption, UI.colors.face)
	caption:Hide()
	talk.caption = caption
	-- Shows and fades with the dialog's plaque (ui.plaque), which is hidden when there's no name.
	local function Follow()
		plaque:SetShown(plaque.on == true and ui.plaque:IsShown())
		plaque:SetAlpha(ui.plaque:GetAlpha())
	end
	for _, method in ipairs({ "Show", "Hide", "SetShown", "SetAlpha" }) do hooksecurefunc(ui.plaque, method, Follow) end
	-- The shadow behind the name, so it reads over any background.
	local pool = ui.plaque:CreateTexture(nil, "BACKGROUND", nil, -8)
	pool:SetTexture(Shy.MEDIA .. "Glow")
	pool:SetVertexColor(0, 0, 0, NAME.pool)
	pool:SetPoint("TOPLEFT", ui.name, "LEFT", -NAME.poolWide / 2, NAME.poolTall / 2)
	pool:SetPoint("BOTTOMRIGHT", ui.name, "RIGHT", NAME.poolWide / 2, -NAME.poolTall / 2)
	pool:Hide()
	talk.pool = pool
	-- The wash reaches above the line, which gives the line's glow its room.
	talk.line = Line(floor, ui.line, stage.wash)
	local room = box:CreateTexture(nil, "ARTWORK")
	room:SetPoint("BOTTOMLEFT", ui.rule, "TOPLEFT")
	room:SetPoint("BOTTOMRIGHT", ui.rule, "TOPRIGHT")
	room:SetHeight(RULE_ROOM)
	talk.rule = Line(box, ui.rule, room)
	DressTalk()
end

function Stage.Floor(board, p)
	if away then return end
	away = { p = p }
	Stage.away = away
	-- Parented to the board's floor so it fades in with it. The figure and text share its level but are made later, so
	-- they draw on top.
	away.floor = Floor(p.floor, p.floor:GetFrameLevel(), p.line, board)
	DressAway()
end

Shy:On("SHY_THEME", Dress)
