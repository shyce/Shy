-- The minimap (MinimapCluster): a square map on a panel, the zone name as its title strip, flat buttons.
-- The cluster is an Edit Mode frame and is never moved; its children are re-anchored inside it (Place).
-- Blizzard anchors Minimap once (Minimap.xml) but re-anchors the container, header, mail and instance
-- flags in SetHeaderUnderneath on every Edit Mode pass, so Place runs again on the frame after each.
-- The right action bars hang from the cluster, so nothing is placed or restored in combat (Stand).
-- Nothing is drawn on the cluster or the mail holder: both lay out their children.
-- The map's mask can't be read back, so the one Blizzard sets is remembered and restored.
-- The zone name is written in the header color; Blizzard's territory color is noted on every zone
-- change and comes back with the skin off (a font object brings its own color, so it is reapplied).
-- The game's addon menu is faded out and deaf: the family has buttons of its own.
-- So are the game's zoom buttons: the zoom is a capsule of ours, which with the day and night dial
-- shows only while the mouse is on the map (the map's furniture).
-- Shy.SetMinimapShape tells the core the map is square: its buttons then leave the map for a row
-- in the strip, between the zone name and the clock (Shy.MinimapStrip, told at every Place).
-- The game can't turn a square map, so with "Rotate Minimap" on the map stays round.
-- The square map folds up to its strip as every piece folds (UI.PieceHead): the zone's name is the header's title
-- and a click across the strip folds it (the world map has its key), the caret after the name. Folded, the map is
-- hidden and the panel is its header alone; the queue's eye joins the strip, and the letter that says mail waits is
-- a row of the family's menu (its button gold). The strip's own pieces hang from the header, never the map.
-- It folds out of a fight only, as every Place; in Edit Mode and layout mode the map stands open to be placed.
-- Let go of low on the screen (Shy.HUD.OpensUp) its header is a bar under the map, open or folded: it opens upward
-- from there, the caret pointing up, and the header never moves. Let go of in the other half, the header stays where
-- you let go of it and the map goes to its other side.
-- The panel's corners and sides size the map through the core's grip, square, live as you drag (Flowed). The size is
-- kept with the map's place; "Reset size" gives the tracker's width back.
-- The strip fits any width and any font. The zone's name and the time are measured and stand whole; the tools have
-- the room they leave, and those that don't fit fold into the family's menu (the core's ladder, Shy.MinimapFit: the
-- lock first, the calendar and the group's button last), each back as soon as it fits. The family's own button
-- stays: it holds the menu. With no tool left to fold, the name alone is cut, and it leads the menu whole.

local ADDON, ns = ...
local UI = Shy.UI
local GLYPH = Shy.Skin.GLYPH

-- The map's metal: in the game's own look its metal (the look's option): bronze, its ring the game's own art and the
-- rest in the look's bronze (its `chromeColors`), or silver; in any other look your theme's (the skin's colors). A
-- color the look's chrome has none of is the theme's.
-- The game's own chrome kept in the look worn (its `chrome`), in its metal; nil in a look of ours.
local function Chrome()
	local chrome = Shy.UI.LookSays("chrome")
	return chrome and chrome() or nil
end
local function Native() return Chrome() ~= nil end
local function Bronze() return Chrome() == "bronze" end
local SKIN = Shy.Skin.colors
local C = setmetatable({}, { __index = function(_, key)
	local chrome = Chrome()
	local colors = chrome and Shy.UI.LookSays("chromeColors")
	local palette = colors and colors[chrome]
	return (palette and palette[key]) or SKIN[key]
end })

-- What the look worn says of the map (its `minimap`): the zone's name in the game's color (`zone`), the time's color
-- (`clock`), no line round the map (`line`), art of its own for the calendar and tracking. nil: ours.
local function Says(what)
	local says = Shy.UI.LookSays("minimap")
	return says and says[what]
end

local SQUARE = "Interface\\Buttons\\WHITE8X8"
local ROUND = "ui-hud-minimap-frame-generic-mask"   -- from Blizzard_Minimap/Camelot/Skin.lua
local CLEAR = { 0, 0, 0, 0 }

local RIM = 4         -- panel outset past the map at the sides and bottom, before a look is worn (Rim)
local rim = RIM       -- and in the look worn now (Rim)
local STRIP = UI.HEAD.piece.line                 -- the header every console piece wears
local HEAD_RIM = STRIP - 16                      -- the panel's reach over BorderTop (16 tall): the header's lip
local MAP_LINE = { -1, -1, -1, -1 }   -- hairline round the map
local MAP_DROP = 4    -- gap between the strip's line and the map
local MAP_X = -5      -- the map's center relative to the header's (Minimap.xml)
local MAP_MIN = 198   -- Blizzard's map size (Minimap.xml)
local MAP_LEAST, MAP_MOST = 160, 480   -- the least and most you can size it to, in the same units
local STRIP_GAP = 2   -- between buttons in the strip
local STRIP_SEP = 5   -- either side of the hairline between the tools and the clock
local PAD = 2         -- a 12 glyph's room each side in a strip button: the clock's words keep it at their button's end
local CLOCK_Y = -0.5  -- the clock's digits on the strip's middle, where the glyphs and the title stand
local ZONE_IN = 6     -- the zone name's inset from the strip's left end
local BUTTON = 16     -- a strip button's side (as the core's)
local ON_MAP = 3      -- inset of the letter and the zoom from the map's edges
local OVER = Shy.MINIMAP_LEVEL.over   -- frame levels over the map for what stands on it: above every pin
-- The strip's middle over the map, where every header's words stand (UI.HEAD_MID down from its top edge): its
-- line's top stands MAP_DROP over the map, the header's top edge STRIP over that.
local STRIP_MID = MAP_DROP + STRIP - UI.HEAD_MID
ns.MINIMAP = { mid = STRIP_MID, rim = HEAD_RIM }   -- (for whoever measures the panel: its tests)

-- Plate insets { left, top, right, bottom } in the strip's 16 high buttons.
local BAND = {
	tracking = { 0, 0.5, 0, 0.5 },   -- tracking is 17 high
}

local theirs = ROUND      -- the mask Blizzard last set
local squared = false     -- our square mask is on
local setting = false     -- guard: we are setting the mask
local clock = false       -- Blizzard_TimeManager has loaded
local page                -- the calendar's glyph, once drawn (PaintCalendar)
local zone                -- the zone name's color as Blizzard last set it

local function SetMask(asset)
	setting = true
	Minimap:SetMaskTexture(asset)
	setting = false
end

-- The rings the game draws round a quest's area, a bonus objective's and a dig site's are drawn for a
-- round map: none on the square one. What the game had can't be read back; 1 is taken to be it.
local function Rings(on)
	local value = on and 1 or 0
	Minimap:SetQuestBlobRingAlpha(value)
	Minimap:SetQuestBlobRingScalar(value)
	Minimap:SetTaskBlobRingAlpha(value)
	Minimap:SetTaskBlobRingScalar(value)
	Minimap:SetArchBlobRingAlpha(value)
	Minimap:SetArchBlobRingScalar(value)
end

local function SetSquare(square)
	if square == squared then return end
	squared = square
	SetMask(square and SQUARE or theirs)
	Rings(not square)
	Shy.SetMinimapShape(square and "SQUARE" or "ROUND")
end

-- The game draws the map's land for the map's size only when the view changes (you move, the zoom changes): a map
-- given another size kept the picture of its old size, or stood black, until you zoomed or walked. A new scale it
-- draws straight away. So the map's frame keeps one size, the map's own, and is scaled to the size it shows
-- (Place): sized by its handles, the land stays as you drag. Its frame takes another size only when its own changes
-- (the world in, the skin on or off, the screen's scale).
-- Then the land is drawn again. The game doesn't draw the map every frame, and keeps whole zoom levels only: a zoom
-- it never saw (a step and straight back) draws nothing. So:
--   - On the frame after the change: a step and straight back. Now and then the game sees it.
--   - Once the size has stood still a moment: a step held a tenth of a second, then back. Seen, so it is sure.
-- A hidden map isn't drawn: a size it took while hidden is drawn as it shows.
local SETTLE = 0.2   -- seconds the size stands still before the sure step
local HOLD = 0.1     -- seconds the sure step is held
local sizing   -- a handle of the map's is in your hand: the width the grip asks for (now)
local share    -- a layout's share of the map's own width (ns.T:SizeMap); nil: all of it
-- The least and most the grip sizes the map to, in the cluster's units (set as it is placed: they go by its scale).
local MAP_RANGE = { least = { 0, 0 }, most = { 0, 0 } }
local redraw = false   -- the quick step waits for the next frame
local asked = 0        -- sure steps asked for: only the last one runs
local held             -- while the sure step is held: { zoom = yours, to go back to, at = the step }
local drawn = {}       -- the frame's size the land was last drawn for

local function Step()
	local zoom = Minimap:GetZoom()
	Minimap:SetZoom(zoom > 0 and zoom - 1 or zoom + 1)
	return zoom
end

local function Quick()
	redraw = false
	if Minimap:GetZoomLevels() < 2 then return end
	Minimap:SetZoom(Step())
end

-- Back to your zoom. Zoomed yourself meanwhile, yours stays.
local function Back()
	local was = held
	held = nil
	if was and Minimap:GetZoom() == was.at then Minimap:SetZoom(was.zoom) end
end

local function Sure(at)
	-- (Mid-hold, the step back draws the land at the new size anyway.)
	if at ~= asked or held or not Minimap:IsVisible() or Minimap:GetZoomLevels() < 2 then return end
	local zoom = Step()
	held = { zoom = zoom, at = Minimap:GetZoom() }
	C_Timer.After(HOLD, function() C_Timer.After(0, Back) end)
end

local function RedrawSoon()
	if not redraw then
		redraw = true
		C_Timer.After(0, Quick)
	end
	asked = asked + 1
	local at = asked
	C_Timer.After(SETTLE, function() Sure(at) end)
end

-- Drawn again only for a size the land wasn't drawn for: a new scale, or the map shown as it was, needs nothing.
-- (Scaled, the game says its size again a hair off: a change under half a unit is the same size.)
local SAME = 0.5
local function Resized()
	if not Minimap:IsVisible() then return end
	local w, h = Minimap:GetSize()
	if drawn[1] and math.abs(w - drawn[1]) < SAME and math.abs(h - drawn[2]) < SAME then return end
	drawn[1], drawn[2] = w, h
	RedrawSoon()
end

-- The game can't turn a square map: with "Rotate Minimap" on, the map stays round.
local function Square(m)
	return m.opt.square and not GetCVarBool("rotateMinimap")
end

-- Zone names and the clock are localized: a font family.
local LabelFont = UI.TitleFont

-- Reusable tables and last-placed layout metrics (folded into one table to stay well within Lua 5.1 local limits).
local CACHE = {
	holdGround = { 0, 0, 0, 0 },
	holdBody = { 0, 0, 0, 0 },
	ground = { key = "ground", panel = true, cap = true, title = STRIP, hud = true, is = "minimap" },
	body = { key = "body", panel = true, cap = true, hud = true },
	line = { key = "line", over = true, fill = CLEAR, inset = MAP_LINE, sunk = true },
	roundHeader = { hover = true },
	roundGloss = { x = 1, y = 1 },
	track = { inset = BAND.tracking, fill = CLEAR, border = CLEAR, hover = true },
	clockPt = { "RIGHT", nil, "RIGHT", -PAD, CLOCK_Y },
}

local function KeepZoneColor()
	if not zone then zone = {} end
	zone[1], zone[2], zone[3], zone[4] = MinimapZoneText:GetTextColor()
end

-- Ours: the header color every Shy title is written in. Else Blizzard's territory color, back with the skin off.
local function InkZone(ours)
	if ours and Says("zone") ~= "game" then
		MinimapZoneText:SetTextColor(C.text[1], C.text[2], C.text[3])
	else
		MinimapZoneText:SetTextColor(zone[1], zone[2], zone[3], zone[4])
	end
end

-- The hairline round the square map: none where the look says the map has no line.
local function MapLine()
	if Says("line") == false then return CLEAR end
	return C.edge
end

-- The zone's name on our header: the game's color for the territory where the look says so, else the header's.
local function ZoneInk()
	if zone and Says("zone") == "game" then return zone[1], zone[2], zone[3] end
	local text = UI.colors.text
	return text[1], text[2], text[3]
end

local function HideArt(kit, button)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
end

local function PaintRing(kit)
	local ring, under = MinimapCompassTexture, MinimapCompassTextureUnderlay
	-- With "Rotate Minimap" on, the underlay is the ring and this texture is only the north pointer, which stays.
	local turning = GetCVarBool("rotateMinimap")
	-- (The game's bronze: its ring as its own art draws it.)
	if not Bronze() then
		kit:Tint(under, C.metal)
		kit:Tint(ring, turning and C.lit or C.metal)
	end
	if squared then
		kit:Hide(under)
		kit:Fade(ring, turning and 1 or 0)
	end
end

-- The zoom: a capsule of the dial's steel in the map's bottom right corner, plus over minus, each half a
-- button that lights under the mouse. Its art (ZoomRim, ZoomFill) is 20 x 44 at two texels a unit; the
-- capsule is scaled against the container's scale (Edit Mode's minimap size) so it keeps that density.
local ZOOM_W, ZOOM_H, ZOOM_GLYPH = 20, 44, 11
local ZOOM_LIT = 0.22   -- the hovered half's light
local zoom

local function ZoomLook(half)
	local on = half:IsEnabled()
	UI.Tint(half.glyph, not on and C.idle or (half.over and C.lit or C.glyph))
	half.lit:SetShown(on and half.over == true)
end

-- In and out as far as the map can go; the mouse wheel zooms too, so this is asked again while the map is hovered.
local function ZoomState()
	if not zoom then return end
	local at, levels = Minimap:GetZoom(), Minimap:GetZoomLevels()
	zoom.zin:SetEnabled(at < levels - 1)
	zoom.zout:SetEnabled(at > 0)
	ZoomLook(zoom.zin)
	ZoomLook(zoom.zout)
end

local function SeatZoom()
	if not zoom then return end
	zoom:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))   -- (whatever the map's scale)
	zoom:ClearAllPoints()
	zoom:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -ON_MAP, ON_MAP)
end

local Wake   -- the furniture's fader, below

local function ZoomHalf(top, glyph, click)
	local half = CreateFrame("Button", nil, zoom)
	half:SetSize(ZOOM_W, ZOOM_H / 2)
	half:SetPoint(top and "TOP" or "BOTTOM")
	half.lit = half:CreateTexture(nil, "ARTWORK")
	UI.Mipped(half.lit, Shy.MEDIA .. "ZoomFill")
	half.lit:SetAllPoints()
	half.lit:SetTexCoord(0, 1, top and 0 or 0.5, top and 0.5 or 1)
	UI.Tint(half.lit, C.hover, ZOOM_LIT)
	half.glyph = half:CreateTexture(nil, "OVERLAY")
	half.glyph:SetTexture(glyph)
	half.glyph:SetSize(ZOOM_GLYPH, ZOOM_GLYPH)
	half.glyph:SetPoint("CENTER", 0, top and -1 or 1)   -- toward the groove: the rounded end makes the half look lower
	half:SetScript("OnClick", function()
		click()
		ZoomState()
	end)
	half:SetScript("OnEnter", function(self)
		self.over = true
		ZoomLook(self)
		Wake()
	end)
	half:SetScript("OnLeave", function(self)
		self.over = false
		ZoomLook(self)
	end)
	return half
end

-- The zoom's rim: the frame's metal, asked at each paint (the frame may be bronze or yours).
local function RimMetal() return unpack(C.metal) end

local function MakeZoom()
	if zoom then return end
	zoom = CreateFrame("Frame", nil, Minimap)
	zoom:SetSize(ZOOM_W, ZOOM_H)
	zoom:SetFrameLevel(Minimap:GetFrameLevel() + OVER)
	zoom.fill = zoom:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(zoom.fill, Shy.MEDIA .. "ZoomFill")
	zoom.fill:SetAllPoints()
	UI.Tint(zoom.fill, UI.colors.bg)
	zoom.rim = zoom:CreateTexture(nil, "BORDER")
	UI.Mipped(zoom.rim, Shy.MEDIA .. "ZoomRim")
	zoom.rim:SetAllPoints()
	UI.Tint(zoom.rim, RimMetal)
	zoom.zin = ZoomHalf(true, GLYPH.plus, function() Minimap_ZoomIn() end)
	zoom.zout = ZoomHalf(false, GLYPH.minus, function() Minimap_ZoomOut() end)
	-- The rim lies over both halves' light.
	zoom.cover = CreateFrame("Frame", nil, zoom)
	zoom.cover:SetAllPoints()
	zoom.cover:SetFrameLevel(zoom.zin:GetFrameLevel() + 1)
	zoom.rim:SetParent(zoom.cover)
end

-- The game's own zoom buttons: faded out and deaf while ours stand in for them.
local function Theirs(on)
	local alpha = on and 1 or 0
	Minimap.ZoomIn:SetAlpha(alpha)
	Minimap.ZoomIn:EnableMouse(on)
	Minimap.ZoomOut:SetAlpha(alpha)
	Minimap.ZoomOut:EnableMouse(on)
end

-- The day and night dial: a glass of the lens's make (Tracking.lua) in the map's top right corner, the sun or the
-- moon in it, so the two top corners match. The game's own dial was larger than either: it stands faded out behind.
local SKY_GLYPH, SKY_REST = 12, 0.62   -- the sun or moon, and how quiet it is (the lens's at rest)
local sky

local function SkyLook()
	if not sky then return end
	local day = C_DateAndTime.IsDayTime() and true or false
	if CACHE.skyDay ~= day then
		CACHE.skyDay = day
		UI.Mipped(sky.glyph, day and GLYPH.sun or GLYPH.moon)
	end
	sky.ring.look:Plain(true)
end

local function MakeSky()
	if sky then return end
	local Make = Shy.Top.Make
	sky = CreateFrame("Frame", nil, Minimap)
	sky:SetSize(Make.FACE, Make.FACE)
	sky:SetFrameLevel(Minimap:GetFrameLevel() + OVER)
	sky:EnableMouse(false)
	sky.ring = sky:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(sky.ring, Shy.MEDIA .. "Dial")
	sky.ring:SetSize(Make.FACE, Make.FACE)
	sky.ring:SetPoint("CENTER")
	sky.glyph = sky:CreateTexture(nil, "ARTWORK", nil, 2)
	sky.glyph:SetSize(SKY_GLYPH, SKY_GLYPH)
	sky.glyph:SetPoint("CENTER")
	UI.Concentric(sky.ring, sky.glyph)
	UI.Tint(sky.glyph, C.glyph, SKY_REST)
	UI.Tint(sky.ring, C.idle)
	-- The look's ring stands over it, as over the lens.
	sky.above = CreateFrame("Frame", nil, sky)
	sky.above:SetAllPoints()
	sky.above:EnableMouse(false)
	sky.ring.look = UI.LookRing(sky.ring, Make.RING, sky.above)
	sky:RegisterEvent("DIEL_CYCLE_CHANGED")
	sky:SetScript("OnEvent", SkyLook)
	sky:Hide()
	SkyLook()
end

-- At the screen's scale whatever the map's, as the lens: in from the corner by whole screen pixels.
local function SeatSky()
	MakeSky()
	sky:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))
	local inset = UI.BoxPixels(sky, ON_MAP)
	sky:ClearAllPoints()
	sky:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -inset, -inset)
	sky:Show()
end

-- The map's furniture (the dial, the zoom) shows only while the mouse is on the map: it fades in on hover
-- and out after. The fader runs while it shows or fades, to notice the mouse leave by way of a button on the map.
local FADE = UI.MOTION.slow   -- seconds for a whole fade
local waiting = false    -- the skin is on: the furniture waits for the mouse
local shown = 1          -- how far it shows
local fader

local function OverMap()
	local over = Minimap:IsMouseOver()
	return not issecretvalue(over) and over
end

local shut = false   -- the map is folded away (Place)
local sunk = false   -- ... toward the screen's foot: its header at the map's foot (it opens upward)

local function Show(alpha)
	shown = alpha
	local lens = ns.Lens
	-- Tracking's tray lies over the map's top while it is open: the dial stands down under it. So it does while
	-- the map is folded away: it stands on the map's container, not the map.
	local away = shut or (lens and lens.Open())
	MinimapCluster.DielFrame:SetAlpha((away or (sky and sky:IsShown())) and 0 or alpha)
	if sky then sky:SetAlpha(away and 0 or alpha) end
	-- (The letter stands on the map's top too: down under the tray, told only as that changes.)
	local letter = ns.MINIMAP.letter
	local down = away and true or false
	if letter and letter.down ~= down then
		letter.down = down
		letter:SetAlpha(down and 0 or 1)
		letter:SetMouseMotionEnabled(not down)
	end
	if zoom then zoom:SetAlpha(alpha) end
	if lens then lens.Furnish(alpha) end   -- tracking's lens, while it holds nothing
end

local function Ease(self, elapsed)
	local target = (not waiting or OverMap()) and 1 or 0
	local step = elapsed / FADE
	Show(shown < target and math.min(target, shown + step) or math.max(target, shown - step))
	if target == 1 then ZoomState() end
	if shown == target and (target == 0 or not waiting) then self:Hide() end
end

function Wake()
	if not waiting then return end
	if not fader then
		fader = CreateFrame("Frame")
		fader:SetScript("OnUpdate", Ease)
	end
	fader:Show()
end

local function Wait(on)
	waiting = on
	if fader then fader:Hide() end
	Show((on and not OverMap()) and 0 or 1)
	if on and OverMap() then Wake() end
end

-- For what else stands on the map (tracking's lens): the mouse is on it, so the furniture comes up; and its
-- tray opened or closed, so the furniture is shown afresh.
function ns.WakeMap() Wake() end
function ns.FurnishMap() Show(shown) end

-- What Blizzard anchors once has its anchors kept and restored by Unplace; what it anchors on
-- every pass is restored by running that pass again.
local kept = {}         -- frame -> Blizzard's anchors
local placed = false    -- our layout is applied
local placing = false   -- guard: Place's own SetSize must not re-trigger it

local function Keep(frame)
	if kept[frame] then return end
	local points = {}
	for i = 1, frame:GetNumPoints() do points[i] = { frame:GetPoint(i) } end
	kept[frame] = points
end

local function Give(frame)
	local points = kept[frame]
	if not points then return end
	frame:ClearAllPoints()
	for _, point in ipairs(points) do frame:SetPoint(unpack(point)) end
	kept[frame] = nil
end

-- Edit Mode's "Header Underneath" setting.
local function Underneath(cluster)
	return cluster.GetSettingValueBool ~= nil and cluster:GetSettingValueBool(Enum.EditModeMinimapSetting.HeaderUnderneath) or false
end

local carried   -- the map's piece (ShyCore's), once the header drags it

-- SHY_MINIMAP_PLACED is told only when the map or its panel stands otherwise than when it was last told: the map's,
-- the cluster's, its piece's and its panel's rects, the map's scale, and whether it is placed, folded or turned.
-- (A drag asks every frame, mostly where it was.)
local told = {}   -- the numbers last told, in that order
local function Note(i, v)
	if issecretvalue(v) then   -- (can't be compared: told)
		told[i] = nil
		return true
	end
	if v == nil then v = false end
	if told[i] == v then return false end
	told[i] = v
	return true
end
local function NoteRect(i, frame)
	local l, b, w, h
	if frame then l, b, w, h = frame:GetRect() end
	local changed = Note(i, l)
	changed = Note(i + 1, b) or changed
	changed = Note(i + 2, w) or changed
	return Note(i + 3, h) or changed
end
local function Placed()
	local changed = NoteRect(1, Minimap)
	changed = NoteRect(5, MinimapCluster) or changed
	changed = NoteRect(9, carried) or changed
	changed = NoteRect(13, sunk and whole or under) or changed
	changed = Note(17, Minimap:GetEffectiveScale()) or changed
	changed = Note(18, placed) or changed
	changed = Note(19, shut) or changed
	changed = Note(20, sunk) or changed
	changed = Note(21, under ~= nil and under:IsShown() or false) or changed
	if changed then Shy:Fire("SHY_MINIMAP_PLACED") end
end

-- The width you gave the map by its panel's corners and sides (UIParent units), kept with its place; nil while
-- you haven't. While a handle is dragged, the width it asks for (sizing.now, Flowed).
local function OwnWidth()
	if not (carried and Shy.HUD.Act.HasSize(carried)) then return nil end
	return Shy.HUD.Act.Keep(carried).w
end

-- The map's own width in the container's units: its panel as wide as the column's (Shy.HUD.COLUMN), never under Blizzard's.
local function BaseWidth(scale)
	-- (The panel is the screen's, its rims too: the cluster's own scale comes out, so the edges meet whatever Edit Mode says.)
	local k = MinimapCluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return math.max(MAP_MIN, (Shy.HUD.COLUMN - 2 * rim) / (scale * k))
end

-- The width it shows at, in the container's units: the one you gave it (or are giving it), else the layout's share
-- of its own.
local function MapWidth(scale)
	local own = sizing and sizing.now or OwnWidth()
	if not own and not share then return BaseWidth(scale) end
	own = own and own / scale or BaseWidth(scale) * share
	return math.min(MAP_MOST, math.max(MAP_LEAST, own))
end

local size = {}   -- frame -> Blizzard's size

local function KeepSize(frame)
	if not size[frame] then size[frame] = { frame:GetSize() } end
end

-- Scales changed, with Blizzard's, to give back (Unplace).
local scales = {}
local function KeepScale(frame)
	if not scales[frame] then scales[frame] = frame:GetScale() end
end

-- Frame levels changed, with Blizzard's, to give back (Unplace).
local levels = {}
local function KeepLevel(frame)
	if not levels[frame] then levels[frame] = frame:GetFrameLevel() end
end

-- The queue eye (QueueStatusButton, an Edit Mode frame) is anchored by the game at the map's
-- center less (68, 68): the edge of a round map, well inside a square or wider one. On the square
-- map it takes the bottom left corner, by the engine's own anchoring so no Edit Mode code runs.
-- With the map folded away it is one of the strip's tools, `before` the first of them, drawn down to the strip.
-- A place the player gave it in layout mode wins; Blizzard's anchors come back with the round map.
local EYE = "game.QueueStatusButton"
local EYE_SIDE, EYE_IN = 45, STRIP - 4   -- its side (QueueStatusFrame.xml), and in the strip
local eyeHome   -- Blizzard's anchors while ours are set

-- The eye while it is ours to place: not one you gave a place of its own.
local function OurEye()
	local eye = QueueStatusButton
	if not eye or not eye.SetPointBase then return nil end
	local box = Shy.HUD.Find(EYE)
	if box and Shy.HUD.IsPlaced(box) then return nil end
	return eye
end

-- Returns the eye where it stands by us, nil where it isn't ours to place.
local function PlaceEye(map, s, before)
	local eye = OurEye()
	if not eye then return nil end
	if not eyeHome then
		eyeHome = {}
		for i = 1, eye:GetNumPoints() do eyeHome[i] = { eye:GetPoint(i) } end
	end
	eye:ClearAllPointsBase()
	if before then
		KeepScale(eye)
		eye:SetScale(scales[eye] * EYE_IN / EYE_SIDE)
		eye:SetPointBase("RIGHT", before, "LEFT", -STRIP_GAP / eye:GetScale(), 0)
	else
		-- (Its own size again, the one Edit Mode gives it: kept afresh the next time it folds.)
		if scales[eye] then
			eye:SetScale(scales[eye])
			scales[eye] = nil
		end
		local e = eye:GetScale()
		eye:SetPointBase("BOTTOMLEFT", map, "BOTTOMLEFT", ON_MAP * s / e, ON_MAP * s / e)
	end
	return eye
end

local function UnplaceEye()
	local eye = QueueStatusButton
	if not eyeHome or not eye then return end
	eye:ClearAllPointsBase()
	for _, point in ipairs(eyeHome) do eye:SetPointBase(unpack(point)) end
	eyeHome = nil
end

-- The header strip the square map hangs from: our own frame on the cluster, where the game's header
-- (175 x 16, 4 under the top or 2 over the bottom, 15 right of center) stood before it moved into the
-- zone button, which we move.
local headerFrame
-- How far across and up a frame each of its points stands.
local AT = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
	RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- It stands where the game's rule puts it on the cluster now, but hangs by the point the cluster itself is held by.
-- The game sizes the cluster round what it holds, and that point stays still as it does. Hung from the cluster's
-- middle, each new size slid the map sideways by half the change.
-- It shows only while our layout stands (Place, Unplace). The game sizes the cluster round every child it shows, so
-- left up, it widens the round map's cluster and the game's header and map slide left.
local function Header(cluster)
	if not headerFrame then
		headerFrame = CreateFrame("Frame", nil, cluster)
		headerFrame:SetSize(175, 16)
		headerFrame:Hide()
	end
	local point, x, y = "TOP", 15, -4
	if Underneath(cluster) then point, y = "BOTTOM", 2 end
	local by = point
	local held = cluster:GetNumPoints() == 1 and cluster:GetPoint(1) or nil
	local l, b, w, h = cluster:GetRect()
	if held and AT[held] and l and b and w and h and not (issecretvalue(l) or issecretvalue(b) or issecretvalue(w)
		or issecretvalue(h)) and w > 1 and h > 1 then
		local from, to = AT[point], AT[held]
		x, y, by = x + (from[1] - to[1]) * w, y + (from[2] - to[2]) * h, held
	end
	headerFrame:ClearAllPoints()
	headerFrame:SetPoint(point, cluster, by, x, y)
	return headerFrame
end

-- The hairline between the tools and the clock, in the strip's units, over the map's top edge. It hangs from the
-- header, as the family's row beside it does (Shy.MinimapStrip): both stay with the map folded away.
local dividerFrame

local function Divider(header)
	if not dividerFrame then
		dividerFrame = CreateFrame("Frame", nil, header)
		dividerFrame:SetSize(1, BUTTON - 6)
		local line = dividerFrame:CreateTexture(nil, "ARTWORK")
		line:SetAllPoints()
		line:SetSnapToPixelGrid(false)
		line:SetTexelSnappingBias(0)
		Shy.Theme.Paint(line, C.edge)
	end
	return dividerFrame
end

-- How far the map is drawn sideways from its place under the header, in its own units. At home, held by a right
-- corner or side (where the game stands the cluster), its panel's right edge stands on the cluster's, kept on the
-- screen; held by a left one, its left edge on the cluster's. That edge stays still as the game sizes the cluster
-- round the map, so the map never slides as you size it. Held by its middle, it is drawn in only where it would reach
-- past the cluster's right. Placed by you (`yours`), it is kept on the screen, either side. 0 while a place can't be read.
local function Inside(cluster, header, width, yours)
	-- (On the screen, in its pixels: the header's middle, the cluster's edges and the screen's.)
	local hl, _, hw = header:GetScaledRect()
	local cl, _, cw = cluster:GetScaledRect()
	local ul, _, uw = UIParent:GetScaledRect()
	if not (hl and hw and cl and cw and ul and uw) then return 0 end
	if issecretvalue(hl) or issecretvalue(hw) or issecretvalue(cl) or issecretvalue(cw) then return 0 end
	if hw <= 0 or cw <= 0 or uw <= 0 then return 0 end   -- (not laid out yet: nothing to measure)
	local ui, ms = UIParent:GetEffectiveScale(), MinimapCluster.MinimapContainer:GetEffectiveScale()
	local mid = hl + hw / 2 + MAP_X * ui
	local reach = width * ms / 2 + rim * ui
	local held = not yours and cluster:GetNumPoints() == 1 and cluster:GetPoint(1) or ""
	local shift
	if held:find("RIGHT", 1, true) then
		shift = math.min(cl + cw, ul + uw) - (mid + reach)
	elseif held:find("LEFT", 1, true) then
		shift = math.max(cl, ul) - (mid - reach)
	else
		local limit = yours and ul + uw or math.min(cl + cw, ul + uw)
		shift = math.min(0, limit - (mid + reach))
		if yours and mid + shift - reach < ul then shift = ul - (mid - reach) end
	end
	return shift / ms
end

-- The panel's housing (PaintGround): the look it wears says how far the strip's words move down (StripDrop), and how
-- far in the map stands (Rim). `low`: the map's own panel's, low on the screen.
local ground, low

-- How far the strip's words stand under its middle in the look worn (UI.HeadDrop). None with no panel.
local function StripDrop()
	if not squared then return 0 end
	return UI.HeadDrop(ground)
end

-- The panel: our own frame under UIParent, so nothing is drawn on an Edit Mode frame. Its top stands over the map's
-- by the strip and the gap under it; folded, it is the header alone.
-- With no room under its header, the map stands over it (Low): the header is a bar at the map's foot, open or
-- folded, so it never moves as the map opens. The map stands on a plain panel of its own on it (body). `whole` is
-- both, for what measures the panel.
local under, body, whole
local REACH = STRIP + MAP_DROP

-- How far in from its panel's sides and foot the map stands, in UIParent units: inside the frame the look draws, clear
-- of its corners, on whole pixels (UI.LookHold), the same all three ways. Neither lies over the other, however thick
-- the frame (the leathers'). Low on the screen, from the map's foot to its header's top too: the two meet.
local function Rim()
	local h = ground and ground.look
	if not h then return RIM end
	local l, _, r, b = UI.LookHold(h, UI.Per(UIParent))
	return math.max(l, r, b)
end

-- Where the map stands in each housing (UI.LookContent): a look with a well sinks it there. Folded, none.
local function Hold()
	local h, b = ground and ground.look, low and low.look
	if h then
		if not sunk and not shut then
			local g = CACHE.holdGround
			g[1], g[2], g[3], g[4] = rim, REACH, rim, rim
			UI.LookContent(h, g)
		else
			UI.LookContent(h, nil)
		end
	end
	if b then
		if sunk and not shut then
			local g = CACHE.holdBody
			g[1], g[2], g[3], g[4] = rim, rim, rim, rim
			UI.LookContent(b, g)
		else
			UI.LookContent(b, nil)
		end
	end
end

local function Hem()
	under:ClearAllPoints()
	body:ClearAllPoints()
	whole:ClearAllPoints()
	if sunk then
		under:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT", -rim, -rim)
		under:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", rim, -rim)
		under:SetHeight(UI.FOLDED)
		body:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -rim, rim)
		body:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", rim, -rim)
		body:SetShown(not shut)
		whole:SetPoint("BOTTOMLEFT", under, "BOTTOMLEFT")
		whole:SetPoint("TOPRIGHT", shut and under or body, "TOPRIGHT")
		Hold()
		return
	end
	body:Hide()
	under:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -rim, REACH)
	under:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", rim, REACH)
	if shut then
		under:SetHeight(UI.FOLDED)
	else
		under:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, -rim)
	end
	whole:SetAllPoints(under)
	Hold()
end

local function Under()
	if not under then
		under = CreateFrame("Frame", nil, UIParent)
		under:SetFrameStrata("BACKGROUND")
		under:EnableMouse(false)
		body = CreateFrame("Frame", nil, UIParent)
		body:SetFrameStrata("BACKGROUND")
		body:EnableMouse(false)
		body:Hide()
		whole = CreateFrame("Frame", nil, under)   -- (shown while the panel is)
		whole:EnableMouse(false)
		Hem()
		-- The minimap's housing while the HUD is faded: gone while you play, back while you are away.
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then
			immersion.Watch("minimap", under, "housing")
			immersion.Watch("minimap", body, "housing")
		end
	end
	return under
end

-- The fold: the zone's name is the header's title (UI.PieceHead), a click across the strip folds the map away
-- (T.db.mapShut). The game's zone button stays placed, deaf and bare: the tools end the title's room at its right.
-- In Edit Mode the map stands open, to be sized.
local fold, head   -- our button across the strip, and the fold on it
local house        -- the panel as the header sees it: the ground's, its words where the strip's stand

-- The strip's middle down from its top edge, and its ends in from the panel's sides: the core's, as every piece's
-- header (UI.PieceMid, UI.PieceLeft, UI.PieceRight). None with no panel: the strip's own.
local function StripMid()
	if squared and house then return UI.PieceMid(house) end
	return UI.HEAD_MID + StripDrop()
end
local editing = false
local own = false  -- guard: the map shown or hidden by us, not by the game's key

local function Wanted()
	return ns.T.db.mapShut == true and not editing
end

-- (The game keeps the map hidden where its rules have none.)
local function ShowMap(on)
	on = on and not C_GameRules.IsGameRuleActive(Enum.GameRule.MinimapDisabled)
	if Minimap:IsShown() == on then return end
	own = true
	Minimap:SetShown(on)
	own = false
end

-- The strip's measures, kept from the last Place. The words change between two (the zone's name, the time, their
-- font), and only they are measured again (FIT.Again).
--   wide    the panel's width
--   fixed   what never gives way but the name and the time: the strip's ends, the letter and the queue's eye
--   hours   the time shows
--   clock   the clock's button, as wide as its words and their room
--   SLACK   room past the zone's name as measured: a hair short would cut it
local FIT = { wide = 0, fixed = 0, hours = false, SLACK = 1 }

-- What the name and the time leave for the tools: the family's row, the calendar and tracking.
function FIT.Room()
	local name = head and head:Need() or 0
	local time = FIT.hours and (FIT.clock or TimeManagerClockButton:GetWidth()) + 2 * STRIP_SEP + 1 or 0
	return FIT.wide - FIT.fixed - name - time
end

-- The game's own tools in the strip, on the core's ladder with the family's buttons (Shy.MinimapPiece): one the
-- strip has no room for is a row of the family's menu. Made as the strip is first laid out.
local TOOLS = {}

-- What the calendar's row says: invites to answer, else the day.
local function Today()
	local invites = C_Calendar.GetNumPendingInvites()
	if invites > 0 then return UI.Wrap(UI.colors.alert, invites == 1 and "1 invite" or invites .. " invites") end
	local now = date("*t")
	return CALENDAR_FULLDATE_MONTH_NAMES[now.month] .. " " .. now.day
end

function TOOLS.Make()
	if TOOLS.calendar or not Shy.MinimapPiece then return end
	local rank = Shy.MINIMAP_RANK
	-- (Its click is the game's own button's, pressed by the game.)
	TOOLS.calendar = Shy.MinimapPiece({ id = "calendar", rank = rank.calendar, label = "Calendar",
		icon = function() return { GLYPH.calendar, UI.colors.dim } end, detail = Today,
		secure = { type = "click", clickbutton = GameTimeFrame } })
	TOOLS.tracking = Shy.MinimapPiece({ id = "tracking", rank = rank.tracking, loose = true, label = "Tracking",
		sub = "What the minimap shows", icon = function() return UI.MenuGlyph("track") end })
	-- Mail waiting with the map folded away: a row of the menu, the family's button gold (on the map, the letter).
	TOOLS.mail = Shy.MinimapPiece({ id = "mail", rank = rank.mail, menu = true, alert = true, label = "Mail waiting",
		icon = function() return { GLYPH.mail, UI.colors.alert } end, sub = function()
			local from = Shy.Facts.MailFrom()
			return #from > 0 and ("From " .. table.concat(from, ", ")) or nil
		end })
end

-- The clock's button as wide as its words and their room: the game's is 40 wide, short of a wide face's "12:59".
-- Out of a fight only, as every place of ours here; the time is told again each second. Returns true when its width
-- changed.
local function FitClock()
	if InCombatLockdown() then return false end
	local words = TimeManagerClockTicker:GetUnboundedStringWidth()
	if issecretvalue(words) then return false end
	local wide = math.max(BUTTON, math.ceil(words) + 2 * PAD)
	if wide == FIT.clock then return false end
	FIT.clock = wide
	KeepSize(TimeManagerClockButton)
	TimeManagerClockButton:SetWidth(wide)
	return true
end

-- Whether the open map has no room on the screen under its header: it stands over it then (the core measures it:
-- Shy.HUD.Turns). The header's place is the piece's, the same whichever side the map is on. Not while a handle sizes
-- it (the panel would change sides under the mouse), nor in Edit Mode, nor with Edit Mode's header under the map.
local function Low(cluster)
	if editing or Underneath(cluster) then return false end
	if sizing then return sunk end
	return Shy.HUD.TurnedUp(carried)
end

-- The pieces you can do without (the part's settings). Off, one is out of sight and takes no mouse. The game shows
-- its own again whenever it likes (the mail flag as mail comes), so none is hidden.
local PIECE = { on = false, calendar = true, clock = true, mail = true, tracking = true, folded = false }

function PIECE.Out(frame, out)
	if not frame then return end
	frame:SetAlpha(out and 0 or 1)
	frame:EnableMouse(not out)
end

-- Tracking's button is out while it is a row of the core's menu, while the lens stands for it, or switched off.
function PIECE.Track(folded)
	PIECE.folded = folded
	local tracking = MinimapCluster.Tracking
	local out = folded or (PIECE.on and not PIECE.tracking)
	PIECE.Out(tracking, out)
	-- (Its button too: out of sight it took the header's clicks.)
	if tracking.Button then tracking.Button:EnableMouse(not out) end
end

-- Mail waits, and its switch is on. (Read once for the family and said as it changes: Shy.Facts.)
function PIECE.Mail()
	return PIECE.mail and not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameMailNotificationDisabled)
		and Shy.Facts.Mail() == true
end
-- The queue's eye keeps room in the strip only while a queue is up.
function PIECE.Eye()
	local eye = OurEye()
	return eye ~= nil and eye:IsShown() and eye or nil
end

-- The letter: mail waits for you. The family's mark for mail, on the map's top edge at its middle: the corners are
-- the lens's, the dial's, the eye's and the zoom's, and the foot's middle the coordinates'. It stays while mail
-- waits, whatever else comes and goes. Folded away, the map has no top: the mail is a row of the family's menu then
-- (TOOLS.mail), never a tool in the strip.
-- A soft dark stands behind it and a dark copy under it, as behind the foot's words: it reads on snow.
-- The mouse on it says who wrote. A click goes through it, to the map.
-- The game's own flag is out of sight and reach while ours stands for it (PIECE.Stand).
PIECE.LETTER = {
	map = 16, tall = 12,                   -- its art's square, and the envelope's own height in it
	shade = 0.9, wide = 2.2, high = 1.7,   -- the dark behind it: how dark, and how far it reaches in letters
	under = 0.8, drop = 1,                 -- the dark copy under it: how dark, and how far down and right
}

-- In your color, lit under the mouse.
function PIECE.Ink()
	local letter = PIECE.letter
	UI.Tint(letter.glyph, letter.over and Shy.Theme.light or Shy.Theme.icon)
end

-- Who wrote, as the game's own flag says it.
function PIECE.Wrote(letter)
	letter.over = true
	PIECE.Ink()
	Wake()   -- (the map's furniture comes up)
	local rows = {}
	for _, name in ipairs(Shy.Facts.MailFrom()) do rows[#rows + 1] = { text = name, color = UI.colors.text } end
	UI.Tip(letter, "Mail waiting", nil, { sections = #rows > 0 and { { title = "From", rows = rows } } or nil })
end

function PIECE.MakeLetter()
	local letter = PIECE.letter
	if letter then return letter end
	letter = CreateFrame("Frame", nil, Minimap)
	letter:Hide()
	letter:SetMouseMotionEnabled(true)
	letter:SetMouseClickEnabled(false)
	letter.shade = letter:CreateTexture(nil, "BACKGROUND")
	letter.shade:SetTexture(Shy.MEDIA .. "Glow")
	letter.shade:SetPoint("CENTER")
	letter.shade:SetVertexColor(0, 0, 0, PIECE.LETTER.shade)
	letter.under = letter:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(letter.under, GLYPH.mail)
	letter.under:SetVertexColor(0, 0, 0, PIECE.LETTER.under)
	letter.glyph = letter:CreateTexture(nil, "ARTWORK", nil, 2)
	UI.Mipped(letter.glyph, GLYPH.mail)
	letter.glyph:SetPoint("CENTER")
	letter:SetScript("OnEnter", PIECE.Wrote)
	letter:SetScript("OnLeave", function(self)
		self.over = false
		PIECE.Ink()
		UI.TipHide(self)
	end)
	PIECE.letter = letter
	ns.MINIMAP.letter = letter   -- (for Show, and for whoever looks: its tests)
	PIECE.Ink()
	return letter
end

-- Shown while mail waits and it has a seat: the skin on, the map square, placed and open.
function PIECE.Letter()
	local letter = PIECE.letter
	if not letter then return end
	local on = PIECE.on and squared and PIECE.seated and not shut and PIECE.Mail()
	letter:SetShown(on and true or false)
	if not on and letter.over then
		letter.over = false
		PIECE.Ink()
		UI.TipHide(letter)
	end
end

-- Where it stands: on the map's top at its middle, at the screen's scale whatever the map's (as the lens), in from
-- the edge by whole pixels.
function PIECE.Seat()
	local letter, L = PIECE.MakeLetter(), PIECE.LETTER
	local art = L.map
	letter:ClearAllPoints()
	letter:SetFrameLevel(Minimap:GetFrameLevel() + OVER)
	letter:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))
	letter:SetSize(L.map, L.tall)
	letter:SetPoint("TOP", Minimap, "TOP", 0, -UI.BoxPixels(letter, ON_MAP))
	letter.glyph:SetSize(art, art)
	local drop = UI.BoxPixels(letter, L.drop)
	letter.shade:SetSize(art * L.wide, art * L.high)
	letter.under:SetSize(art, art)
	letter.under:ClearAllPoints()
	letter.under:SetPoint("CENTER", drop, -drop)
	PIECE.seated = true
	PIECE.Letter()
end

-- The round map keeps the game's flag: ours lets go of what it stood by.
function PIECE.Unseat()
	PIECE.seated = false
	if PIECE.letter then PIECE.letter:ClearAllPoints() end
	PIECE.Letter()
end

-- Mail came or was read. Folded away, it is a row of the family's menu: that row, and the button's gold, come or go.
function PIECE.Said()
	PIECE.Letter()
	if TOOLS.mail then
		TOOLS.mail.on = shut and PIECE.Mail() and true or false
		FIT.Again()
	end
end

-- Every piece as its switch has it; the calendar out too while it is a row of the menu. The game's mail flag is out
-- while our letter stands for it (the square map), or switched off. With the part off, each is the game's again.
function PIECE.Stand()
	local folded = TOOLS.calendar ~= nil and TOOLS.calendar.folded
	PIECE.Out(GameTimeFrame, PIECE.on and (folded or not PIECE.calendar))
	PIECE.Out(TimeManagerClockButton, PIECE.on and not PIECE.clock)
	local flags = MinimapCluster.IndicatorFrame
	PIECE.Out(flags and flags.MailFrame, PIECE.on and (squared or not PIECE.mail))
	PIECE.Letter()
	PIECE.Track(PIECE.folded)
end

-- The strip weighed, as it is laid out. The zone's name and the time stand whole; the tools have the room they
-- leave, and the core's ladder folds those that don't fit into the family's menu, the calendar and tracking among
-- them (TOOLS: each says after whether it is `folded`).
--   wide    the panel's width          inset     the strip's ends
--   hours   the time shows             lensed    tracking is the lens on the map: no button of it in the strip
function FIT.Weigh(wide, inset, hours, lensed, tracking)
	FIT.wide, FIT.hours = wide, hours
	-- (The queue's eye never gives way: it says something waits for you. It keeps room in the strip only while it
	-- does, and only with the map folded away: open, it stands on the map. Mail is the menu's then: TOOLS.mail.)
	FIT.fixed = STRIP_SEP + FIT.SLACK + inset - PAD
		+ (shut and PIECE.Eye() and EYE_IN + STRIP_GAP or 0)
	TOOLS.Make()
	local calendar, track = TOOLS.calendar, TOOLS.tracking
	if not calendar then return end
	TOOLS.mail.on = shut and PIECE.Mail() and true or false
	calendar.on, calendar.width = PIECE.calendar, BUTTON + (hours and STRIP_GAP or 2 * STRIP_SEP + 1)
	track.on, track.width, track.dropdown = PIECE.tracking and not lensed, tracking:GetWidth() + STRIP_GAP, tracking.Button
	Shy.MinimapFit(FIT.Room())
end

-- The header and the map hung on the cluster as it stands now: both go by its size (Header, Inside). Returns that size.
-- (Placed by you, it stands where you put it, its panel kept on the screen: Inside. In the map's units: / k.)
local function Hang(cluster, width, yours, k, s)
	local header, map = Header(cluster), Minimap
	local w, h = cluster:GetSize()
	map:ClearAllPoints()
	local x = MAP_X / s + Inside(cluster, header, width, yours)
	if Underneath(cluster) then
		map:SetPoint("BOTTOM", header, "TOP", x / k, MAP_DROP / s / k)
	elseif sunk then
		-- (Its strip where it stands with the map under it, the map's rim on the strip: the header never moves.)
		map:SetPoint("BOTTOM", header, "BOTTOM", x / k, (STRIP + rim) / s / k)
	else
		map:SetPoint("TOP", header, "BOTTOM", x / k, -MAP_DROP / s / k)
	end
	return w, h
end

-- Offsets on the map and container are in the container's scale (Edit Mode's minimap size); the rest in UIParent's.
local function Place(cluster)
	local container, map, header = cluster.MinimapContainer, Minimap, Header(cluster)
	header:Show()
	local s = container:GetScale()
	local mid = MAP_DROP + STRIP - StripMid()   -- (the strip's middle over the map's top)
	placing = true
	shut = Wanted()
	rim = Rim()
	-- The map hangs under its header while the screen has room for it there, else it stands over it (Low): as you
	-- drag it too. The header stays where it is, under the mouse.
	local yours = carried ~= nil and Shy.HUD.IsPlaced(carried)
	local width = MapWidth(s)
	MAP_RANGE.least[1], MAP_RANGE.least[2] = MAP_LEAST * s, MAP_LEAST * s
	MAP_RANGE.most[1], MAP_RANGE.most[2] = MAP_MOST * s, MAP_MOST * s
	sunk = Low(cluster)
	ShowMap(not shut)
	if under then Hem() end
	Show(shown)   -- (the dial: none while the map is away)
	-- The cluster takes the mouse over all the map's room, the map away or not: folded, that room is what stands there.
	cluster:EnableMouse(not shut)
	-- Its frame keeps its own size, scaled to the size it shows. Its line keeps its weight.
	local own = BaseWidth(s)
	local k = width / own
	KeepSize(map)
	map:SetSize(own, own)
	KeepScale(map)
	map:SetScale(k)
	KeepScale(MinimapBackdrop)
	MinimapBackdrop:SetScale(scales[MinimapBackdrop] / k)
	Keep(map)
	local hungW, hungH = Hang(cluster, width, yours, k, s)
	container:ClearAllPoints()
	container:SetPoint("TOP", map, "TOP", 0, 0)
	container:SetSize(width, width)

	-- The strip: tracking, zone name, the family's buttons, clock, calendar. The game's addon menu
	-- (faded out, PaintAddons) is parked under the clock's place.
	local tracking, zoneButton = cluster.Tracking, cluster.ZoneTextButton
	-- (Its glyph ends as far in from the panel's right edge as the title starts from its left.)
	local inset = house and UI.PieceLeft(house) or rim + ZONE_IN + STRIP_GAP
	local right = house and UI.PieceRight(house) or inset
	if clock then FitClock() end
	-- (A piece switched off keeps no room: PIECE.)
	local hours = clock and PIECE.clock
	local lens = ns.Lens and ns.Lens.Stands() and ns.Lens or nil
	FIT.Weigh(width * s + 2 * rim, right, hours, lens ~= nil, tracking)
	local calendar, track = TOOLS.calendar, TOOLS.tracking
	local day = PIECE.calendar and not (calendar and calendar.folded)
	PIECE.Out(GameTimeFrame, not day)
	Keep(tracking)
	Keep(GameTimeFrame)
	KeepSize(GameTimeFrame)
	GameTimeFrame:ClearAllPoints()
	-- The strip stands on the map's top, or folded toward the foot on its foot: the header's middle as far under
	-- the panel's top either way.
	local edge, y = "TOP", mid
	if sunk then edge, y = "BOTTOM", -rim - StripMid() end
	GameTimeFrame:SetSize(BUTTON, BUTTON)   -- the page is drawn to the strip's button, not the game's
	GameTimeFrame:SetPoint("RIGHT", map, edge .. "RIGHT", rim + PAD - right, y)
	-- (The strip's last tool showing: none with the calendar away and the clock switched off.)
	local last = day and GameTimeFrame or nil
	if clock then
		Keep(TimeManagerClockButton)
		TimeManagerClockButton:ClearAllPoints()
		if day then
			TimeManagerClockButton:SetPoint("RIGHT", GameTimeFrame, "LEFT", -STRIP_GAP, 0)
		else
			TimeManagerClockButton:SetPoint("RIGHT", map, edge .. "RIGHT", rim + PAD - right, y)
		end
		if hours then last = TimeManagerClockButton end
	end
	Keep(AddonCompartmentFrame)
	AddonCompartmentFrame:ClearAllPoints()
	AddonCompartmentFrame:SetPoint("RIGHT", last or GameTimeFrame, "LEFT", -STRIP_GAP, 0)
	-- A hairline sets the clock and calendar apart from the tools: tracking and the family's buttons
	-- stand in a row before it, and the zone name has all the room from the strip's left end to them.
	-- It stands as far from the clock's words as from the glyph before it (each PAD in its button).
	-- With neither, there is no line: the row ends where the calendar's glyph did.
	local divider = Divider(header)
	divider:ClearAllPoints()
	if hours then
		divider:SetPoint("RIGHT", TimeManagerClockTicker, "LEFT", -STRIP_SEP - PAD, -CLOCK_Y)
	elseif last then
		divider:SetPoint("RIGHT", last, "LEFT", -STRIP_SEP, 0)
	else
		divider:SetPoint("LEFT", map, edge .. "RIGHT", rim + PAD - right, y)
	end
	divider:SetShown(last ~= nil)
	local row = Shy.MinimapStrip(divider, last and STRIP_SEP or 0)
	tracking:ClearAllPoints()
	tracking:SetPoint("RIGHT", row, "LEFT", -STRIP_GAP, 0)
	-- Folded into the core's menu, tracking is a row there: its button stays placed (the menu reads its rows) but
	-- out of sight and reach. So too while tracking is the lens on the map (Tracking.lua), and switched off.
	local folded = lens ~= nil or not PIECE.tracking or (track ~= nil and track.folded) or false
	PIECE.Track(folded)
	-- The game's mail flag is out of sight and reach here (PIECE.Stand): its holder is parked on the map's corner,
	-- inside the cluster. Our letter says it: on the map's top, at its middle. With the map folded away it is a row
	-- of the family's menu (TOOLS.mail).
	local first = folded and row or tracking   -- the first of the strip's tools
	local flags = cluster.IndicatorFrame
	flags:ClearAllPoints()
	flags:SetPoint("TOPLEFT", map, "TOPLEFT", ON_MAP, -ON_MAP)
	PIECE.Seat()
	-- The queue eye: on the map's bottom left corner, or a tool in the strip with the map away.
	local eye = PlaceEye(map, s, shut and first or nil)
	if shut and eye and eye:IsShown() then first = eye end   -- (no queue: no room kept for it)
	Keep(zoneButton)
	KeepSize(zoneButton)
	zoneButton:SetHeight(BUTTON)   -- the game's is 23 high: it fits the strip
	zoneButton:ClearAllPoints()
	zoneButton:SetPoint("LEFT", map, edge .. "LEFT", ZONE_IN, y)
	zoneButton:SetPoint("RIGHT", first, "LEFT", -STRIP_SEP, 0)
	-- The fold: the whole strip, edge to edge, so a click or a drag anywhere on the name or the ground works. The tools
	-- stand over it and keep their clicks. The title's room ends at the zone button's right end, before the tools.
	if fold then
		local room = fold.room
		room:ClearAllPoints()
		room:SetPoint("TOPLEFT", under, "TOPLEFT")
		room:SetPoint("BOTTOMRIGHT", zoneButton, "RIGHT", 0, StripMid() - STRIP)
		fold:ClearAllPoints()
		fold:SetPoint("BOTTOMLEFT", room, "BOTTOMLEFT")
		fold:SetPoint("TOPRIGHT", under, "TOPRIGHT")
		local over = fold:GetFrameLevel() + 1
		if GameTimeFrame and GameTimeFrame:GetFrameLevel() < over then
			KeepLevel(GameTimeFrame)
			GameTimeFrame:SetFrameLevel(over)
		end
		if clock and TimeManagerClockButton and TimeManagerClockButton:GetFrameLevel() < over then
			KeepLevel(TimeManagerClockButton)
			TimeManagerClockButton:SetFrameLevel(over)
		end
		if tracking and tracking:GetFrameLevel() < over then
			KeepLevel(tracking)
			tracking:SetFrameLevel(over)
		end
		head:Place()
		head:Set(not shut)
		head:SetUnder(sunk)
		UI.FoldLine(house, not shut and not sunk)
		-- (Only its header need stay on the screen: the map turns over it where there's no room under it.)
		Shy.HUD.KeepOnScreen(cluster, not editing and header or nil)   -- (low, the header is a bar of its own: the map over it says it's open)
	end

	-- On the map: tracking's lens, zoom (SeatZoom), which floor, instance flag, dial.
	if lens then lens.Seat() end
	SeatZoom()
	-- The bottom's middle: the queue eye has the left corner, zoom the right. The game's coordinates stand there, on
	-- the map and not under the panel, while you have them switched on in the game's options. They lie under
	-- everything laid on the map (the trail, pins). Which floor you're on stands there wherever ShyWay knows the
	-- ground, and they stand down for it (Floor.lua's F.Coords).
	local coords = container.PlayerCoords
	Keep(coords)
	coords:ClearAllPoints()
	coords:SetPoint("BOTTOM", map, "BOTTOM", 0, ON_MAP)
	KeepLevel(coords)
	coords:SetFrameLevel(map:GetFrameLevel())
	if ns.Floor then ns.Floor.Seat(true, container:GetScale() * map:GetScale()) end
	-- The day and night dial in the top right corner, the instance flag beside it.
	local dial = cluster.DielFrame
	if dial then
		local d = dial:GetScale()
		Keep(dial)   -- Blizzard anchors it by its center and ours is a corner: the two must never add up
		dial:ClearAllPoints()
		dial:SetPoint("TOPRIGHT", map, "TOPRIGHT", -ON_MAP * s / d, -ON_MAP * s / d)
	end
	SeatSky()
	Show(shown)   -- (the game's dial out of sight behind ours)
	local flag = cluster.InstanceDifficulty   -- this client's cluster has no such frame
	if flag then
		flag:ClearAllPoints()
		if dial then
			flag:SetPoint("TOPRIGHT", dial, "TOPLEFT", -STRIP_GAP, 0)
		else
			flag:SetPoint("TOPRIGHT", map, "TOPRIGHT", -ON_MAP, -ON_MAP)
		end
	end
	-- The cluster sizes itself round its children; the right action bars hang from it. Laid out round a map of a new size
	-- it is another size, and what hangs on it by its size is hung again, so one pass leaves the map where it belongs.
	cluster:Layout()
	for _ = 1, 2 do
		local w, h = cluster:GetSize()
		if math.abs(w - hungW) < 0.01 and math.abs(h - hungH) < 0.01 then break end
		hungW, hungH = Hang(cluster, width, yours, k, s)
		cluster:Layout()
	end
	placing = false
	placed = true
	CACHE.rim, CACHE.mid = rim, StripMid()
	CACHE.left = house and UI.PieceLeft(house) or nil
	CACHE.right = house and UI.PieceRight(house) or nil
	-- What lines up on the map's panel looks again (the quest window). A handle's step is told once the core has held
	-- the map where the step leaves it (SHY_HUD_SIZING): told now, it would be read where the map was a moment ago.
	if sizing and sizing.step then sizing.told = true else Placed() end
end

-- Combat lockdown: Place and Unplace move frames that protected frames are anchored to, so they
-- only run from Stand, and Stand only through ns.AfterCombat. `want` holds the latest wish.
local STAND = "minimap"
local want = false   -- skin on and map square
local Stand

-- Only words changed (the zone's name, the time, their font): the strip is weighed again, and laid out again only
-- where a tool must give way or may come back.
function FIT.Again()
	if not (placed and want and TOOLS.calendar) then return end
	if Shy.MinimapFit(FIT.Room()) then ns.AfterCombat(STAND, Stand) end
end

-- A flag in the strip came or went: laid out again.
function FIT.Said()
	if placed and want then ns.AfterCombat(STAND, Stand) end
end

-- Blizzard has just re-anchored the cluster's children: place again next frame, once per pass.
local soon
CACHE.placeLater = Shy.Clocked("skin: minimap placed", function()
	soon = nil
	if placed then ns.AfterCombat(STAND, Stand) end
end)
local function PlaceSoon(cluster)
	if soon or placing or not placed then return end
	soon = true
	C_Timer.After(0, CACHE.placeLater)
end

-- Restores Blizzard's layout: kept anchors and sizes, then the cluster's own passes.
local function Unplace(cluster)
	if sky then sky:Hide() end   -- (the game's dial comes back at the next Show)
	PIECE.Track(false)   -- (the round map has no menu row and no lens for it: out only if switched off)
	PIECE.Unseat()       -- (nor our letter: its flag is the game's)
	cluster.MinimapContainer.PlayerCoords:SetAlpha(1)
	if ns.Floor then ns.Floor.Seat(false) end
	if not placed then return end
	placed = false
	placing = true
	-- (The map folded away comes back: a round map doesn't fold. Its strip has its room again.)
	shut, sunk = false, false
	if head then head:SetUnder(false) end
	Shy.HUD.KeepOnScreen(cluster, nil)
	if body then body:Hide() end
	-- (No strip of ours to fit: nothing folds for want of room, and the clock's button is the game's width again.)
	FIT.clock = nil
	if TOOLS.calendar then
		TOOLS.calendar.on, TOOLS.tracking.on, TOOLS.mail.on = false, false, false
		Shy.MinimapFit(nil)
	end
	ShowMap(true)
	Show(shown)
	cluster:EnableMouse(true)
	if fold then fold:Hide() end
	local container = cluster.MinimapContainer
	for frame, was in pairs(size) do frame:SetSize(was[1], was[2]) end
	wipe(size)
	for frame, was in pairs(levels) do frame:SetFrameLevel(was) end
	wipe(levels)
	for frame, was in pairs(scales) do frame:SetScale(was) end
	wipe(scales)
	-- Everything placed lets go before any of the game's anchors come back: given back one by one, a frame could be
	-- anchored to another still hanging from our strip (the clock to the zone name, the zone name to tracking,
	-- tracking to our row, the row to the clock), and the game refuses an anchor that loops. Those the game stands
	-- again on its own pass (SetHeaderUnderneath below: the container, the mail flag, the instance flag) wait on the
	-- cluster till then.
	for frame in pairs(kept) do frame:ClearAllPoints() end
	container:ClearAllPoints()
	container:SetPoint("TOPRIGHT", cluster, "TOPRIGHT")
	if cluster.IndicatorFrame then
		cluster.IndicatorFrame:ClearAllPoints()
		cluster.IndicatorFrame:SetPoint("TOPRIGHT", cluster, "TOPRIGHT")
	end
	if cluster.InstanceDifficulty then
		cluster.InstanceDifficulty:ClearAllPoints()
		cluster.InstanceDifficulty:SetPoint("TOPRIGHT", cluster, "TOPRIGHT")
	end
	for frame in pairs(kept) do Give(frame) end
	Shy.MinimapStrip()   -- the strip is Blizzard's again: no row of ours in it
	if dividerFrame then dividerFrame:Hide() end
	if headerFrame then headerFrame:Hide() end   -- (before the game sizes the cluster again, below)
	UnplaceEye()
	local art = C_Texture.GetAtlasInfo(GetCVarBool("rotateMinimap") and "UI-HUD-Minimap-Frame-Pointer" or "UI-HUD-Minimap-Frame")
	container:SetSize(art and art.width or 215, art and art.height or 226)
	cluster:SetHeaderUnderneath(Underneath(cluster))   -- container, header, mail and instance flags
	cluster:SetEditModeScale(container:GetScale())      -- the dial (Camelot/Diel.lua)
	cluster:Layout()
	placing = false
	Placed()
end

-- Out of combat only.
function Stand()
	if want then Place(MinimapCluster) else Unplace(MinimapCluster) end
	-- (The size it is made at, for the grip: the tracker's width, or the layout's share of it. A reset or "Reset size"
	-- puts it back on.)
	if want and carried and Shy.HUD.Made then
		local s = MinimapCluster.MinimapContainer:GetScale()
		local base = BaseWidth(s) * (share or 1) * s
		Shy.HUD.Made(carried, base, base)
	end
end

-- The fold's button, made once the panel is: the title stands on its strip. A click turns the caret at once; the
-- map follows out of a fight (Stand).
local function MakeFold(cluster)
	if fold then return end
	house = setmetatable({ headTo = Under() },
		{ __index = function(_, key) return ground and ground[key] end })
	fold = CreateFrame("Button", nil, Header(cluster))
	fold.ignoreInLayout = true   -- (never part of the cluster's size)
	fold:EnableMouse(true)
	fold:RegisterForClicks("LeftButtonUp")
	head = UI.PieceHead(house, { button = fold, title = GetMinimapZoneText(), ink = ZoneInk })
	fold:SetScript("OnClick", function()
		if carried and Shy.HUD.WasDragged(carried) then return end
		ns.T.db.mapShut = not ns.T.db.mapShut
		head:Set(not ns.T.db.mapShut)
		ns.AfterCombat(STAND, Stand)
	end)
	-- (The title's room: from the panel's left edge to the first tool. The button itself spans the whole strip.)
	fold.room = CreateFrame("Frame", nil, fold)
	fold.room.ignoreInLayout = true
	fold.room:SetScript("OnSizeChanged", function(_, width) head:SetRoom(width) end)
end

-- The map sized by the core's grip, as every flowing piece is: square, by whichever way the handle went further,
-- what lies opposite staying put (the panel round the map, `whole`), the size kept with its place. In the cluster's
-- units, the map's width. In a fight it waits for the fight's end.
local function Measured()
	local w = Minimap:GetWidth() * Minimap:GetScale() * MinimapCluster.MinimapContainer:GetScale()
	return w, w
end

local function Flowed(_, width)
	if sizing then sizing.now = width end
	if InCombatLockdown() then
		ns.AfterCombat(STAND, Stand)
		return
	end
	if sizing then sizing.step = true end
	Stand()
	if sizing then sizing.step = nil end
end

-- (For whoever measures the panel: the fold's button, the fold, and the panel as the header sees it.)
function ns.MINIMAP.Fold() return fold, head, house end
function ns.MINIMAP.Panel() return under, body, whole end
function ns.MINIMAP.Side() return rim end
function ns.MINIMAP.Sky() return sky end   -- (the day and night dial)   -- (how far in the map stands now: Rim)

-- What its handles stand on: the panel as you see it (under the header, or over it, low). None while it is folded.
local function GripOn()
	if placed and not shut and under and under:IsShown() then return whole end
	return nil
end

-- The header is the map's handle, as a window's title bar is: pressed and moved it drags the map anywhere (what
-- stands by it goes along), a click still folds it. The map's piece is ShyCore's, made a moment after login.
local function Carry()
	if carried or not fold then return end
	carried = Shy.HUD.Adopted(MinimapCluster)
	if carried then
		Shy.HUD.Carry(carried, fold)
		carried.host = true   -- the quests and the menu dock under its panel
		-- (Small corners: the header is its handle and its fold, the map its own. They stand over all that is on the
		-- map, the zoom included: its corner is theirs.)
		Shy.HUD.Grip(carried, { flow = Flowed, measure = Measured, square = true, min = MAP_RANGE.least, max = MAP_RANGE.most,
			held = function() return whole end, over = GripOn, core = 8, tip = "Drag to make the map larger or smaller.",
			above = function() return zoom and zoom.cover or nil end })
		-- (How far the open map hangs under its header: with no room for it there, it turns over it.)
		Shy.HUD.Turns(carried, Header(MinimapCluster), function()
			local cluster = MinimapCluster
			local s = cluster.MinimapContainer:GetScale()
			local k = cluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
			return (MAP_DROP + MapWidth(s) * s + rim) * k
		end)
		-- Listen only for this HUD box so dragging unrelated HUD frames never wakes the minimap.
		Shy:OnFor("SHY_HUD_TURNED", carried, function()
			if placed and not InCombatLockdown() then Stand() end
		end)
		Shy:OnFor("SHY_HUD_MOVING", carried, function()
			if Shy.HUD.Sizing() then sizing = {} end
		end)
		Shy:OnFor("SHY_HUD_SIZING", carried, function()
			if not (sizing and sizing.told) then return end
			sizing.told = nil
			Placed()
		end)
		Shy:OnFor("SHY_HUD_DRAGGING", carried, function()
			Placed()
		end)
		Shy:OnFor("SHY_HUD_MOVED", carried, function()
			sizing = nil
			SeatZoom()
			PlaceSoon(MinimapCluster)
		end)
		if placed then ns.AfterCombat(STAND, Stand) end   -- (its width is its piece's)
	else
		C_Timer.After(1, Carry)
	end
end

-- The game's own key hides and shows the map too: the fold follows it. (Hidden with the screen, the map is still
-- shown in its own right: IsShown.) The away board hides it too, for a while: that is no fold of yours.
local function Followed()
	if own or not placed or editing then return end
	local board = Shy.Immersion and Shy.Immersion.board
	if board and board.HasMap and board.HasMap() then return end
	local away = not Minimap:IsShown()
	if away == shut then return end
	ns.T.db.mapShut = away
	if head then head:Set(not away) end
	ns.AfterCombat(STAND, Stand)
end

-- For ShyDock: whether the map is folded to its header, and folding or opening it as its button does (a layout tried
-- shows it open; going back folds it again as it was).
function ns.T:MapShut()
	return ns.T.db.mapShut == true
end
function ns.T:ShutMap(shut)
	shut = shut and true or false
	if (ns.T.db.mapShut == true) == shut then return end
	ns.T.db.mapShut = shut
	if head then head:Set(not shut) end
	ns.AfterCombat(STAND, Stand)
end

-- For ShyDock: a layout that plans the map smaller gives it this share of its own width (nil: all of it). Only the
-- map shrinks. Its header, tools and menu stay their size. A size you gave it still wins. True when it changed.
function ns.T:SizeMap(k)
	if k == 1 then k = nil end
	if k == share then return false end
	share = k
	if placed then ns.AfterCombat(STAND, Stand) end
	return true
end

-- For ShyDock: the panel's left, bottom, right, top in UIParent units, or nil when there is no panel. With `home`:
-- where it stands at its home, wherever you moved the map (what stands by the map goes by that). Then whether it
-- stands over its header: its top is the map's then, a map's height over the cluster's.
function ns.T:MinimapPanel(home)
	if not (placed and whole and under:IsShown()) then return nil end
	local left, bottom, right, top = UI.ScreenRect(sunk and whole or under, true)   -- (one panel but low)
	if not left then return nil end
	if home then
		local dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(MinimapCluster))
		left, bottom, right, top = left + dx, bottom + dy, right + dx, top + dy
	end
	return left, bottom, right, top, sunk and true or false
end

local function PaintGround(kit, cluster)
	-- (The map is drawn over the panel: a look's line stands over it, so the map sits inside the line and its shadow.)
	Under().shyLineOver = Minimap
	ground = kit:Plate(Under(), CACHE.ground)
	-- (Low on the screen the map's own panel, over its header.)
	body.shyLineOver = Minimap
	low = kit:Plate(body, CACHE.body)
	-- The layout editor fits its sheet to the panel as you see it, not the cluster (wider and shorter than the square
	-- map), and what docks to the map or lines up with it goes by it: its header and the map, either way up.
	Shy.HUD.SetHousing(cluster, whole)
	-- MinimapBackdrop is above the map and under the buttons.
	-- (The map sinks under the look's shadow at its edges, inside the line: UI.LookSunk.)
	CACHE.line.to = Minimap
	CACHE.line.border = MapLine()
	kit:Plate(MinimapBackdrop, CACHE.line)
	if Shy.Chrome then
		local mapBox = Shy.HUD.Adopted(cluster) or "game.MinimapCluster"
		Shy.Chrome.Bind(mapBox, Under())
		Shy.Chrome.Bind(mapBox, body)
		Shy.Chrome.Bind(mapBox, MinimapBackdrop)
	end
end

-- grounded: the panel carries the strip and the zone's name is the fold's title. Round: the button carries the strip.

-- The art the game draws on its header buttons (the zone name's box, tracking's lens, the calendar's
-- page) is a state texture and a light that comes on under the mouse. Both are faded, and the light
-- is faded again each time the game sets it.
local skinned = false   -- the skin is on: the light stays faded
local quieted = {}

local function Quiet(kit, button)
	kit:Hide(button.StateTexture)
	kit:Hide(button.AddTexture)
	if quieted[button] or not button.OnButtonStateChanged then return end
	quieted[button] = true
	hooksecurefunc(button, "OnButtonStateChanged", function(self)
		if skinned then self.AddTexture:SetAlpha(0) end
	end)
end

local function PaintHeader(kit, cluster, grounded)
	local button = cluster.ZoneTextButton
	Quiet(kit, button)
	-- (Its click opened the world map: the map has its own key.)
	button:EnableMouse(not grounded)
	if grounded then
		kit:Hide(MinimapZoneText)
		if Shy.Chrome then
			local mapBox = Shy.HUD.Adopted(cluster) or "game.MinimapCluster"
			Shy.Chrome.Unbind(mapBox, button)
		end
		MakeFold(cluster)
		Carry()
		head:SetTitle(GetMinimapZoneText())
		fold:Show()
		return
	end
	if fold then fold:Hide() end
	CACHE.roundHeader.fill = C.strip
	kit:Plate(button, CACHE.roundHeader)
	CACHE.roundGloss.over = button
	ns.Gloss(kit, button, CACHE.roundGloss)
	kit:Line(button, button)
	if Shy.Chrome then
		local mapBox = Shy.HUD.Adopted(cluster) or "game.MinimapCluster"
		Shy.Chrome.Bind(mapBox, button, "header")
	end
	kit:FontObject(MinimapZoneText, LabelFont())
	InkZone(true)
end

-- Tracking is the lens the guide's finder wears: the search box's own picture, quiet at rest and
-- lit under the mouse or while its menu is open.
local LENS, LENS_REST = 12, 0.62
local lenses = {}

local function PaintTracking(kit, tracking)
	local button = tracking.Button
	kit:Hide(tracking.Background)
	Quiet(kit, button)
	CACHE.track.to = tracking
	kit:Plate(button, CACHE.track)
	local lens = lenses[button]
	if not lens then
		local holder = CreateFrame("Frame", nil, button)
		holder:SetAllPoints(tracking)
		local mark = holder:CreateTexture(nil, "OVERLAY")
		mark:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
		mark:SetSize(LENS, LENS)
		mark:SetPoint("CENTER", 0, -0.5)
		lens = { holder = holder, mark = mark, over = false }
		lenses[button] = lens
		function lens.Ink()
			local lit = lens.over or button:IsMenuOpen()
			-- (The look's own glass: a texture of its own, so our lens keeps its file.)
			local art = Says("tracking")
			if art then
				local own = lens.art or holder:CreateTexture(nil, "OVERLAY")
				lens.art = own
				own:SetAtlas(lit and art.over or art.up, false, nil, true)
				own:SetSize(art.w, art.h)
				own:SetPoint("CENTER")
			end
			if lens.art then lens.art:SetShown(art ~= nil) end
			mark:SetShown(art == nil)
			UI.Tint(mark, lit and C.lit or C.glyph)
			mark:SetAlpha(lit and 1 or LENS_REST)
		end
		button:HookScript("OnEnter", function() lens.over = true; lens.Ink() end)
		button:HookScript("OnLeave", function() lens.over = false; lens.Ink() end)
	end
	lens.holder:Show()
	lens.Ink()
end

-- The calendar: a glyph of the strip's make, quiet at rest and lit under the mouse, as tracking's lens. (The day is
-- the game's hover.)
local function PaintCalendar(kit)
	local button = GameTimeFrame
	HideArt(kit, button)
	Quiet(kit, button)
	if not page then
		local holder = CreateFrame("Frame", nil, button)
		holder:SetAllPoints()
		local mark = holder:CreateTexture(nil, "OVERLAY")
		UI.Mipped(mark, GLYPH.calendar)
		mark:SetSize(LENS, LENS)
		mark:SetPoint("CENTER")
		page = { holder = holder, mark = mark, over = false }
		function page.Ink()
			-- (The look's own page, the day on it: a texture of its own, so our glyph keeps its file.)
			local art = Says("calendar")
			if art then
				local own = page.art or holder:CreateTexture(nil, "OVERLAY")
				page.art = own
				own:SetAtlas((page.over and art.over or art.up):format(C_DateAndTime.GetCurrentCalendarTime().monthDay), false, nil, true)
				own:SetSize(art.w, art.h)
				own:SetPoint("CENTER")
			end
			if page.art then page.art:SetShown(art ~= nil) end
			mark:SetShown(art == nil)
			UI.Tint(mark, page.over and C.lit or C.glyph)
			mark:SetAlpha(page.over and 1 or LENS_REST)
		end
		button:HookScript("OnEnter", function() page.over = true; page.Ink() end)
		button:HookScript("OnLeave", function() page.over = false; page.Ink() end)
	end
	page.holder:Show()
	page.Ink()
end

-- The game's addon menu: the family has buttons of its own, so it is faded out and deaf.
-- Blizzard shows it again whenever an addon registers (UpdateDisplay), so it is not hidden.
local function PaintAddons()
	AddonCompartmentFrame:SetAlpha(0)
	AddonCompartmentFrame:EnableMouse(false)
end

-- In the strip the time stands at its button's right end, a glyph's room in, so it sits as near the calendar as one
-- glyph to the next (the game centres it in a wider button).
local function PaintClock(kit, colors)
	if not colors then kit:FontObject(TimeManagerClockTicker, LabelFont(11)) end
	kit:Text(TimeManagerClockTicker, Says("clock") or C.text)
	if squared and not colors then
		CACHE.clockPt[2] = TimeManagerClockButton
		kit:Place(TimeManagerClockTicker, nil, nil, CACHE.clockPt)
	end
end

-- Tint dial regions except the sun/moon background without allocating a temporary list.
local function PaintDialRegions(kit, bg, metal, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region and region ~= bg then kit:Tint(region, metal) end
	end
end
local function PaintDial(kit, dial)
	PaintDialRegions(kit, dial.Background, C.metal, dial:GetRegions())
end

-- Full paint, or with colors=true an in-place theme/look recolor (housings self-redress via Skin.lua;
-- layout is only scheduled next frame if rim or header insets changed for the new look).
local dressed = {}
local function Dress(m, kit, colors)
	local cluster = MinimapCluster
	if colors then
		dressed.look, dressed.stamp, dressed.chrome = Shy.Theme.Look(), Shy.Theme.LookStamp(), Chrome()
		PaintRing(kit)
		if squared then
			CACHE.line.to = Minimap
			CACHE.line.border = MapLine()
			kit:Plate(MinimapBackdrop, CACHE.line)
		else
			PaintHeader(kit, cluster, false)
		end
		-- Tracking/calendar/zoom/sky glyphs already follow SHY_THEME via UI.Tint; only kit-owned plates and dial re-tint.
		CACHE.track.to = cluster.Tracking
		kit:Plate(cluster.Tracking.Button, CACHE.track)
		-- (The calendar's page and tracking's glass may be another look's art now.)
		if page then page.Ink() end
		local lens = lenses[cluster.Tracking.Button]
		if lens then lens.Ink() end
		if clock then PaintClock(kit, true) end
		PaintDial(kit, cluster.DielFrame)
		if sky then sky.ring.look:Plain(true) end
		if squared and placed then
			local newLeft = house and UI.PieceLeft(house) or nil
			local newRight = house and UI.PieceRight(house) or nil
			if Rim() ~= CACHE.rim or StripMid() ~= CACHE.mid or newLeft ~= CACHE.left or newRight ~= CACHE.right then
				PlaceSoon(cluster)
			end
		end
		return
	end
	dressed.look, dressed.stamp, dressed.chrome = Shy.Theme.Look(), Shy.Theme.LookStamp(), Chrome()
	skinned = true
	PIECE.on = true
	PIECE.calendar, PIECE.clock = m.opt.calendar ~= false, m.opt.clock ~= false
	PIECE.mail, PIECE.tracking = m.opt.mail ~= false, m.opt.tracking ~= false
	SetSquare(Square(m))
	PaintRing(kit)
	want = squared
	-- (Before the pieces are placed: the strip goes by it.)
	if ns.Lens then ns.Lens.Stand(squared and PIECE.tracking) end
	if ns.Clock then ns.Clock.Stand(true) end
	if squared then PaintGround(kit, cluster) else Shy.HUD.SetHousing(cluster, nil) end
	PaintHeader(kit, cluster, squared)
	ns.AfterCombat(STAND, Stand)   -- (after the panel and its fold are made: they are placed with the rest)
	PaintTracking(kit, cluster.Tracking)
	PaintCalendar(kit)
	PaintAddons()
	if clock then PaintClock(kit) end
	MakeZoom()
	UI.Tint(zoom.rim, RimMetal)
	SeatZoom()
	zoom:Show()
	ZoomState()
	Theirs(false)
	PaintDial(kit, cluster.DielFrame)
	SkyLook()
	Wait(true)
	ns.Number(kit, cluster.MinimapContainer.PlayerCoords.CoordText)
	PIECE.Stand()
end

ns.Module({
	id = "minimap",
	title = "Minimap",
	desc = "Your minimap gets a steel frame, the zone's name on a strip and flat buttons for the calendar and zoom.",
	group = "screen",
	made = true,   -- (square, and laid out anew: yours to pick)
	paintsOver = true,   -- (Dress sets again all that Clear gives back)
	words = "tracking clock",
	-- (Another addon laying the minimap out: it's theirs while they're loaded. Two on one frame clash.)
	yields = function() return Shy.Others ~= nil and Shy.Others.Drives("minimap") end,

	options = {
		{ key = "square", label = "Square map", default = true,
			desc = "The minimap is square. A rotating minimap stays round." },
		{ key = "clock", label = "Clock", default = true,
			desc = "Your minimap shows the time." },
		{ key = "calendar", label = "Calendar button", default = true,
			desc = "Your minimap keeps its calendar button." },
		{ key = "tracking", label = "Tracking button", default = true,
			desc = "Your minimap keeps its tracking button.",
			shown = function() return not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameTrackingDisabled) end },
		{ key = "mail", label = "Mail icon", default = true,
			desc = "A letter shows on your minimap while mail waits for you.",
			shown = function() return not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameMailNotificationDisabled) end },
	},

	Hook = function(m)
		KeepZoneColor()
		-- Blizzard writes the territory color on every zone change: noted for the skin's off, ours put back.
		hooksecurefunc("Minimap_Update", function()
			KeepZoneColor()
			if m.on then InkZone(true) end
			-- (A longer name may ask a tool to give way; a shorter one may bring it back.)
			if m.on and head then
				head:SetTitle(GetMinimapZoneText())
				if not head.hot then UI.Ink(head.title, ZoneInk) end   -- (the territory may be another's now)
				FIT.Again()
			end
		end)
		-- The zone's whole name leads the family's menu while the strip cuts it short.
		if Shy.MinimapLead then
			Shy.MinimapLead(function()
				if not (placed and head) then return nil end
				local cut = head.title:IsTruncated()
				if issecretvalue(cut) or not cut then return nil end
				return GetMinimapZoneText()
			end)
		end
		Minimap:HookScript("OnShow", Followed)
		Minimap:HookScript("OnHide", Followed)
		-- Mail come or read: the letter comes or goes. (Said by the core only as it changes.)
		Shy:OnFor("SHY_FACT", "mail", function() PIECE.Said() end)
		-- (Another letter while the mouse is on ours: who wrote is said again, as the game's flag does.)
		local said = CreateFrame("Frame")
		said:RegisterEvent("UPDATE_PENDING_MAIL")
		said:SetScript("OnEvent", function()
			local letter = PIECE.letter
			if letter and letter.over then PIECE.Wrote(letter) end
		end)
		-- (The queue's eye up or gone: its room in the strip comes and goes.)
		if QueueStatusButton then
			QueueStatusButton:HookScript("OnShow", function() FIT.Said() end)
			QueueStatusButton:HookScript("OnHide", function() FIT.Said() end)
		end
		-- Blizzard resets the mask when "Rotate Minimap" changes, and the ring's textures change.
		hooksecurefunc(Minimap, "SetMaskTexture", function(_, asset)
			if setting then return end
			theirs = asset
			-- Rotation switched on or off: the map changes shape, all of it at once a frame later.
			if m.on and Square(m) ~= squared then
				C_Timer.After(0, function() m:Refresh() end)
				return
			end
			if squared then SetMask(SQUARE) end
			if m.on then PaintRing(m.kit) end
		end)
		hooksecurefunc("GameTimeFrame_SetDate", function()
			if m.on then PaintCalendar(m.kit) end
		end)
		EventUtil.ContinueOnAddOnLoaded("Blizzard_TimeManager", function()
			clock = true
			if m.on then
				PaintClock(m.kit)
				PIECE.Stand()
			end
			-- (Its button as wide as the time: a wide face's words don't fit the game's. Wider or narrower, the strip
			-- is weighed again.)
			hooksecurefunc(TimeManagerClockTicker, "SetText", function()
				if placed and want and FitClock() then FIT.Again() end
			end)
			if placed then ns.AfterCombat(STAND, Stand) end   -- the clock joins the strip
		end)
		-- Every pass in which Blizzard re-anchors the cluster's children.
		local cluster = MinimapCluster
		local function Again()
			SeatZoom()   -- the minimap's size changed, round map or square
			PlaceSoon(cluster)
		end
		hooksecurefunc(cluster, "SetHeaderUnderneath", Again)
		hooksecurefunc(cluster, "SetEditModeScale", Again)
		hooksecurefunc(cluster.MinimapContainer, "SetSize", Again)
		-- So Edit Mode's selection box fits the map, which stands open to be sized.
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			editing = true
			Again()
		end, m)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			editing = false
			Again()
		end, m)
		-- The queue eye is re-anchored by the game on every minimap scale change and Edit Mode pass,
		-- and put back by the layout editor's reset: ours again after each.
		if QueueStatusButton then
			hooksecurefunc(QueueStatusButton, "UpdateDefaultAnchor", Again)
			hooksecurefunc(QueueStatusButton, "SetPoint", Again)
		end
		Shy:On("SHY_HUD_LAYOUT", Again)
		-- One of the family's buttons came, went or grew a count, and the calendar or tracking changed places for it.
		Shy:On("SHY_MINIMAP_FIT", Again)
		-- Another font on screen (one tried on too): the name and the time are another width.
		Shy:On("SHY_FONT", function()
			if not (placed and want) then return end
			if clock then FitClock() end
			FIT.Again()
		end)
		-- The map is as wide as the objective tracker's panel (MapWidth), whose reach is said once everyone has
		-- logged in, after the map was first placed, and again whenever that panel comes or goes: placed again
		-- then, so the map is the same width at every login.
		Shy:On("SHY_LOGIN", Again)
		Shy:On("SHY_WINGS", Again)
		local function StandNow()
			if placed and not InCombatLockdown() then Stand() else Again() end
		end
		Shy:On("SHY_HUD_PLACES", StandNow)
		Shy:On("SHY_CONSOLE", StandNow)
		Minimap:HookScript("OnEnter", function() Wake() end)
		-- The picture drawn again at the map's size: after each resize, as it shows, and once the world is in.
		Minimap:HookScript("OnSizeChanged", Resized)
		Minimap:HookScript("OnShow", Resized)
		local loaded = CreateFrame("Frame")
		loaded:RegisterEvent("LOADING_SCREEN_DISABLED")
		loaded:SetScript("OnEvent", RedrawSoon)
	end,

	Paint = function(m, kit)
		Dress(m, kit)
	end,

	-- Theme and look swaps recolor in place; only chrome (native bronze/silver) transitions need a full repaint
	-- so kit:Repaint restores Blizzard's bronze ring texture.
	Recolor = function(m, kit)
		Dress(m, kit, true)
	end,
	Recolors = function()
		return dressed.chrome == Chrome()
	end,

	-- The kit's restore resets the zone name's font and with it its color.
	Clear = function(m)
		skinned = false
		if ns.Lens then ns.Lens.Stand(false) end
		if ns.Clock then ns.Clock.Stand(false) end
		for _, lens in pairs(lenses) do lens.holder:Hide() end
		if page then page.holder:Hide() end
		InkZone(false)
		Wait(false)
		if zoom then zoom:Hide() end
		Theirs(true)
		AddonCompartmentFrame:SetAlpha(1)
		AddonCompartmentFrame:EnableMouse(true)
		MinimapCluster.ZoneTextButton:EnableMouse(true)
		if fold then fold:Hide() end
		if not m.on then
			PIECE.on = false
			PIECE.Stand()
			SetSquare(false)
			want = false
			ns.AfterCombat(STAND, Stand)
		end
	end,
})
