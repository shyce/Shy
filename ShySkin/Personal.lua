-- The game's personal resource display (PersonalResourceDisplayFrame), the health and power bars under your character.
-- Don't move or size its frames, or Edit Mode's settings for it stop working. We only move the numbers on the bars.
-- ShyDock's cockpit can hold the display. It draws the panel and frames there, so we don't.

local ADDON, ns = ...

local TRACK = "ui-hud-cooldownmanager-bar-bg"   -- atlas of Blizzard's texture behind each bar
local OUT = 2                                   -- how far the frame reaches past the bar
local PANEL = { -5, -5, -5, -5 }

local tracks = setmetatable({}, { __mode = "k" })   -- bar -> Blizzard's texture behind it, or false

-- That texture has no key, so we look for its atlas.
local function Track(bar)
	local track = tracks[bar]
	if track ~= nil then return track or nil end
	track = false
	for _, region in ipairs({ bar:GetRegions() }) do
		if region:IsObjectType("Texture") then
			local atlas = region:GetAtlas()
			if type(atlas) == "string" and atlas:lower() == TRACK then
				track = region
				break
			end
		end
	end
	tracks[bar] = track
	return track or nil
end

local function InCockpit()
	return Shy.Console.CockpitHolds("display")
end

-- The cockpit's bars are lower, so their numbers are sized to the bar: a share of its height, and a least size.
local NUMBER_OF_BAR, NUMBER_LEAST = 0.7, 8

-- How far above the middle of a line the font draws its digits, as a share of the font size. From the font's metrics:
-- ascent 1011 of 1364, digit height 716 of 1000.
local DIGIT_LIFT = 0.5 - (1011 / 1364 - 0.716 / 2)

-- Returns the screen pixels in one unit of the bar, or nil.
local function Pixels(bar)
	local scale = bar:GetEffectiveScale()
	local _, physical = GetPhysicalScreenSize()
	if issecretvalue(scale) or not (physical and physical > 0) then return end
	return scale * physical / 768
end

local function NumberSize(bar, ppu)
	local h = bar:GetHeight()
	if h == nil or issecretvalue(h) or h <= 0 then return end
	local pixels = math.max(math.floor(NUMBER_LEAST * ppu + 0.5), math.floor(h * ppu * NUMBER_OF_BAR))
	return pixels / ppu
end

-- Lowers a number so its digits are in the middle of the bar.
local function Settle(kit, fontString, bar, ppu)
	local point, _, relativePoint, x = fontString:GetPoint(1)
	local _, size = fontString:GetFont()
	if not point or issecretvalue(x) or not size then return end
	-- Blizzard's XML names no relativePoint here. GetPoint then returns x in its place.
	if type(relativePoint) == "number" then relativePoint, x = point, relativePoint end
	local drop = math.floor(DIGIT_LIFT * size * ppu + 0.5) / ppu
	kit:Place(fontString, nil, nil, { point, bar, relativePoint, x, -drop })
end

local function PaintBar(kit, bar, framed)
	if not bar then return end
	kit:Hide(Track(bar))
	-- Below everything Blizzard draws on the bar, like heal predictions.
	local set = kit:Bar(bar)
	set.track:SetDrawLayer("BACKGROUND", 1)
	if framed then kit:Frame(bar, { x = -OUT, y = -OUT }) end
	local ppu = Pixels(bar)
	local size = ppu and not framed and NumberSize(bar, ppu) or nil
	for _, fontString in ipairs({ bar.TextString, bar.LeftText, bar.RightText }) do
		ns.Number(kit, fontString)
		if size and fontString then kit:Font(fontString, Shy.FONT_ROUNDED, size, "OUTLINE") end
		if ppu and fontString then Settle(kit, fontString, bar, ppu) end
	end
end

-- Colors your health like ShyFrames does (HealthFill), or in the plain color you picked if ShyFrames is off. Blizzard
-- sets the default color in UpdateHealthColor, and only when the display is set up. So we keep that color to put it back.
-- `fresh`: Blizzard has just set it.
local hooked = false
local blizzard   -- { r, g, b, a } while the bar has our color
local function HealthFill()
	return PersonalResourceDisplayFrame.HealthBarsContainer.healthBar:GetStatusBarTexture()
end
local function Tone(fresh)
	local fill = HealthFill()
	if not fill then return end
	if fresh or not blizzard then blizzard = { fill:GetVertexColor() } end
	local frames = Shy.addons.Frames
	if frames and frames.HealthFill then
		local r, g, b = frames:HealthFill()
		fill:SetVertexColor(r, g, b)
	else
		fill:SetVertexColor(Shy.Skin.HealthRGB())
	end
end

local m = ns.Module({
	id = "personal",
	title = "Personal resource display",
	desc = "The health and power bars under your character match your cast bar.",
	group = "screen",
	words = "health mana energy rage",

	Ready = function()
		return PersonalResourceDisplayFrame ~= nil
	end,
	sized = function()
		local f = PersonalResourceDisplayFrame
		return f.HealthBarsContainer.healthBar, f.PowerBar, f.AlternatePowerBar
	end,

	Paint = function(m, kit)
		local f = PersonalResourceDisplayFrame
		local alone = not InCockpit()
		if alone then kit:Plate(f, { panel = true, brackets = false, inset = PANEL, hud = true }) end
		PaintBar(kit, f.HealthBarsContainer.healthBar, alone)
		PaintBar(kit, f.PowerBar, alone)
		PaintBar(kit, f.AlternatePowerBar, alone)
		if not hooked then
			hooked = true
			hooksecurefunc(f, "UpdateHealthColor", function()
				if m.on then Tone(true) end
			end)
		end
		Tone()
	end,

	Clear = function()
		local fill = blizzard and HealthFill()
		if fill then fill:SetVertexColor(unpack(blizzard)) end
		blizzard = nil
	end,
})

Shy:On("SHY_HEALTH", function()
	if m.on then Tone() end
end)
Shy:On("SHY_THEME", function()
	if m.on and Shy.Skin.HealthColor() == "accent" then Tone() end
end)

-- This fires whenever the cockpit moves. Only repaint when it takes or lets go of the display.
local held
Shy:On("SHY_COCKPIT", function()
	if not m.on then return end
	local now = InCockpit()
	if now == held then return end
	held = now
	m:Refresh()
end)
