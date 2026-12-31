-- The minimap module. It has three layouts, chosen by SetShape:
--   square       a square map in a panel. The panel's header, called the strip, has the zone name, tracking, our addons'
--                buttons, the clock and the calendar (Place)
--   round        for looks with `minimap.face`: a round map in the look's ring, drawn by Face.lua (Place)
--   the game's   for looks with `minimap.face.game`: the default minimap, with resizing and folding added (ROUNDED.Stay)
-- Clicking the strip folds the map (hides everything below the strip), dragging it moves the map.
--
-- Constraints:
--   - MinimapCluster is managed by Edit Mode. Don't move it or add regions to it, only re-anchor its children. Edit Mode
--     re-anchors them on every layout pass, so the layout is applied again on the next frame (PlaceSoon).
--   - Default action bar positions depend on the cluster's size, so the layout functions (Place, ROUNDED.Stay, Unplace)
--     must not run in combat. Go through ns.AfterCombat(STAND, Stand).
--   - A square map can't rotate. With the rotateMinimap CVar on, the map is always round.
--   - The minimap's mask texture can't be read, so the last one set by the game is stored in `theirs`.

local ADDON, ns = ...
local UI = Shy.UI
local GLYPH = Shy.Skin.GLYPH

-- Returns "bronze" or "silver" for looks with the game's metal art, otherwise nil. C looks colors up in that metal's
-- palette first, then in the theme's.
local function Chrome()
	local chrome = Shy.UI.LookSays("chrome")
	return chrome and chrome() or nil
end
local function Bronze() return Chrome() == "bronze" end
local SKIN = Shy.Skin.colors
local C = setmetatable({}, { __index = function(_, key)
	local chrome = Chrome()
	local colors = chrome and Shy.UI.LookSays("chromeColors")
	local palette = colors and colors[chrome]
	return (palette and palette[key]) or SKIN[key]
end })

-- Returns a field of the current look's `minimap` table. nil: use the default.
--   zone                 "game": the zone name has the game's territory color (friendly, contested...)
--   clock                color of the time
--   line                 false: no line around the map
--   calendar, tracking   { up, over, down, w, h }: atlases and size of the button's art
--   stand                { x, y }: the armor stand's place, from the map's bottom center to the figure's top center
local function Says(what)
	local says = Shy.UI.LookSays("minimap")
	return says and says[what]
end

local SQUARE = "Interface\\Buttons\\WHITE8X8"
local ROUND = "ui-hud-minimap-frame-generic-mask"   -- the game's mask
local CLEAR = { 0, 0, 0, 0 }

local RIM = 4         -- default margin between the map and the panel's edges. See Rim()
local rim = RIM
local STRIP = UI.HEAD.piece.line
local HEAD_RIM = STRIP - 16                      -- height difference between the strip and headerFrame
local MAP_LINE = { -1, -1, -1, -1 }   -- insets of the line around the map
local MAP_DROP = 4    -- gap between the strip and the map
local MAP_X = -5      -- x offset of the map's center from the header's center (Minimap.xml)
local MAP_MIN = 198   -- the default map size (Minimap.xml)
local MAP_LEAST, MAP_MOST = 160, 480   -- resize limits, in MinimapContainer units
local PLANNED_LEAST = 96   -- the least size a ShyDock layout can give the map (ns.T:SizeMap), in the same units
local STRIP_GAP = 2   -- between buttons in the strip
local STRIP_SEP = 5   -- on each side of the divider between the buttons and the clock
local PAD = 2         -- horizontal padding of a 12 wide glyph in a strip button, and of the clock's text
local CLOCK_Y = -0.5  -- aligns the clock's digits with the glyphs and the title
local ZONE_IN = 6     -- left inset of the zone name
local BUTTON = 16     -- strip button size, the same as ShyCore's minimap buttons in the strip
local ON_MAP = 3      -- inset of the mail icon, zoom buttons and day/night icon from the map's edges
local OVER = Shy.MINIMAP_LEVEL.over   -- frame level offset from the map that is above its pins
local STRIP_MID = MAP_DROP + STRIP - UI.HEAD_MID   -- from the map's top up to the middle of the strip's text
ns.MINIMAP = { mid = STRIP_MID, rim = HEAD_RIM }   -- for tests

-- Plate insets { left, top, right, bottom }.
local BAND = {
	tracking = { 0, 0.5, 0, 0.5 },   -- tracking is 17 high, the other buttons 16
}

local theirs = ROUND      -- the mask last set by the game
local laid = false        -- one of our layouts is selected. false: the module only restyles the default minimap
-- State and functions of the round layouts:
--   worn              the look's `minimap.face` table (see Face.lua). nil: the map is square, or laid is false
--   side, top, foot   extra margins between the round map and the panel, compared to a square map, in UIParent units
--   shape             the value last passed to Shy.SetMinimapShape
--   ringed            the face table the game's buttons are currently laid out for, or false
--   Ink               redraws the game's buttons for the current layout
--   stays             the layout currently applied is ROUNDED.Stay
--   seat              the table passed to head:SetSeat by ROUNDED.Stay, reused
local ROUNDED = { worn = nil, side = 0, top = 0, foot = 0, shape = "ROUND", ringed = false, Ink = function() end, stays = false }
local setting = false     -- true during SetMask, so our SetMaskTexture hook ignores the call
local clock = false       -- Blizzard_TimeManager has loaded
local page                -- our icon on the calendar button (PaintCalendar)
local zone                -- the zone name's color as set by the game, { r, g, b, a }

local function SetMask(asset)
	setting = true
	Minimap:SetMaskTexture(asset)
	setting = false
end

-- Shows or hides the rings the game draws at the map's edge for quest areas and dig sites. They only fit a round map.
-- There are no getters for these values, so 1 is assumed to be the default.
local function Rings(on)
	local value = on and 1 or 0
	Minimap:SetQuestBlobRingAlpha(value)
	Minimap:SetQuestBlobRingScalar(value)
	Minimap:SetTaskBlobRingAlpha(value)
	Minimap:SetTaskBlobRingScalar(value)
	Minimap:SetArchBlobRingAlpha(value)
	Minimap:SetArchBlobRingScalar(value)
end

-- Whether the selected layout is the game's default minimap (`minimap.face.game`, see Face.lua).
function ROUNDED.Game()
	return ROUNDED.worn ~= nil and ROUNDED.worn.game == true
end

-- Updates the shape ShyCore uses to place its minimap buttons: "SQUARE" is in the strip, "ROUND" on the map's edge. When
-- a round map is folded only its strip is visible, so the shape is "SQUARE". The game's header has no room for the
-- buttons, so with the game's layout they are hidden with the map.
function ROUNDED.Tell(shut)
	local shape = laid and (shut and not ROUNDED.Game() or not ROUNDED.worn) and "SQUARE" or "ROUND"
	if shape == ROUNDED.shape then return end
	ROUNDED.shape = shape
	Shy.SetMinimapShape(shape)
end

function ROUNDED.Mask()
	if not laid then return theirs end
	if not ROUNDED.worn then return SQUARE end
	return ROUNDED.worn.mask or theirs
end

-- Selects the layout and sets the mask for it. Stand applies it.
-- on: use one of our layouts. face: the look's `minimap.face`, or nil for a square map.
local function SetShape(on, face)
	if on == laid and face == ROUNDED.worn then return end
	local was, cut = laid and not ROUNDED.worn, ROUNDED.Mask()
	if face ~= ROUNDED.worn and ns.Face then ns.Face.Off() end
	laid, ROUNDED.worn = on, face
	local square = on and not face
	ROUNDED.side, ROUNDED.top, ROUNDED.foot = 0, 0, 0
	if face and not face.game then ROUNDED.side, ROUNDED.top, ROUNDED.foot = ns.Face.Hold(face) end
	if ROUNDED.Mask() ~= cut then SetMask(ROUNDED.Mask()) end
	if square ~= was then Rings(not square) end
	ROUNDED.Tell(ns.T.db.mapShut == true)
end

-- Client quirk: after Minimap:SetSize the map is black or stretched until the player moves or zooms. After SetScale it is
-- redrawn immediately, so resizing changes the scale (Place). SetSize is only used when the base size changes, and then a
-- redraw is forced by zooming one step and back, twice:
--   - On the next frame, both steps in the same frame. The client doesn't draw the map every frame, so it can miss this.
--   - After the size hasn't changed for SETTLE seconds, with HOLD seconds between the steps. This always works.
-- A hidden map isn't drawn, so this also runs in OnShow.
local SETTLE = 0.2
local HOLD = 0.1
-- State of a resize drag, nil when there is none:
--   now    the requested width
--   step   true while Stand runs for a drag step
--   told   Placed() is deferred until SHY_HUD_SIZING
local sizing
local share    -- the map's width as a fraction of its default, set by ns.T:SizeMap. nil: 1
local MAP_RANGE = { least = { 0, 0 }, most = { 0, 0 } }   -- resize limits in the cluster's units, updated by the layouts
local redraw = false   -- Quick is scheduled for the next frame
local asked = 0        -- incremented per RedrawSoon, so only the last scheduled Sure runs
local held             -- between Sure and Back: { zoom = the zoom to restore, at = the zoom Sure set }
local drawn = {}       -- the map's size at the last redraw, { width, height }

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

-- Restores the zoom, unless the player changed it since Sure.
local function Back()
	local was = held
	held = nil
	if was and Minimap:GetZoom() == was.at then Minimap:SetZoom(was.zoom) end
end

local function Sure(at)
	-- While `held` is set, the scheduled Back will redraw the map at the new size.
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

-- OnSizeChanged also fires after SetScale, with a rounding error. Smaller differences than SAME are ignored.
local SAME = 0.5
local function Resized()
	if not Minimap:IsVisible() then return end
	local w, h = Minimap:GetSize()
	if drawn[1] and math.abs(w - drawn[1]) < SAME and math.abs(h - drawn[2]) < SAME then return end
	drawn[1], drawn[2] = w, h
	RedrawSoon()
end

-- Returns the arguments for SetShape from the module's options and the current look. A round map needs `minimap.face`.
-- Without it, a round map has the default layout.
function ROUNDED.Wanted(m)
	local face = ns.Face and ns.Face.Says()
	local round = not m.opt.square or GetCVarBool("rotateMinimap")
	if face and (round or m.opt.themed ~= false) then return true, face end
	return not round, nil
end

local LabelFont = UI.TitleFont   -- a font family, because zone names are localized

-- Reused argument tables, and values that aren't locals because of Lua's limit of 200 per function.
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
	clockMid = { "CENTER", nil, "CENTER", 0, 0 },
	pieces = {},   -- passed to ns.Face.Lay
}

local function KeepZoneColor()
	if not zone then zone = {} end
	zone[1], zone[2], zone[3], zone[4] = MinimapZoneText:GetTextColor()
end

-- Colors MinimapZoneText with the theme's text color, or with the game's if `ours` is false.
local function InkZone(ours)
	if ours and Says("zone") ~= "game" then
		MinimapZoneText:SetTextColor(C.text[1], C.text[2], C.text[3])
	else
		MinimapZoneText:SetTextColor(zone[1], zone[2], zone[3], zone[4])
	end
end

local function MapLine()
	if Says("line") == false then return CLEAR end
	return C.edge
end

-- The color of the zone name in our strip.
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
	if ROUNDED.Game() then return end
	local ring, under = MinimapCompassTexture, MinimapCompassTextureUnderlay
	-- With rotateMinimap on, the game draws the ring on `under` and only the north pointer on `ring`, so `ring` stays
	-- visible.
	local turning = GetCVarBool("rotateMinimap")
	-- In this case Face.lua draws the look's ring on `ring`, and it isn't tinted.
	local own = turning and laid and ROUNDED.worn and ROUNDED.worn.ring.turns
	if not Bronze() and not own then
		kit:Tint(under, C.metal)
		kit:Tint(ring, turning and C.lit or C.metal)
	end
	if laid then
		kit:Hide(under)
		kit:Fade(ring, turning and 1 or 0)
	end
end

-- Our zoom buttons: plus above minus, in the map's bottom right corner. The art is drawn for this size, so SeatZoom
-- compensates for the map's scale.
local ZOOM_W, ZOOM_H, ZOOM_GLYPH = 20, 44, 11
local ZOOM_LIT = 0.22   -- highlight opacity
local zoom

local function ZoomLook(half)
	local on = half:IsEnabled()
	UI.Tint(half.glyph, not on and C.idle or (half.over and C.lit or C.glyph))
	half.lit:SetShown(on and half.over == true)
end

-- Disables plus or minus at the end of the zoom range. The mouse wheel zooms too, so this also runs while the mouse is
-- over the map.
local function ZoomState()
	if not zoom then return end
	local at, levels = Minimap:GetZoom(), Minimap:GetZoomLevels()
	if ROUNDED.worn then ns.Face.Zoomed() end
	zoom.zin:SetEnabled(at < levels - 1)
	zoom.zout:SetEnabled(at > 0)
	ZoomLook(zoom.zin)
	ZoomLook(zoom.zout)
end

local function SeatZoom()
	if not zoom then return end
	zoom:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))
	zoom:ClearAllPoints()
	zoom:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -ON_MAP, ON_MAP)
end

local Wake   -- defined below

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
	half.glyph:SetPoint("CENTER", 0, top and -1 or 1)   -- 1 off center looks centered, because one end is rounded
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

-- Passed to UI.Tint as a function, so each repaint uses the current color.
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
	-- Draws the rim above the highlights.
	zoom.cover = CreateFrame("Frame", nil, zoom)
	zoom.cover:SetAllPoints()
	zoom.cover:SetFrameLevel(zoom.zin:GetFrameLevel() + 1)
	zoom.rim:SetParent(zoom.cover)
end

-- Shows or hides the game's zoom buttons.
local function Theirs(on)
	local alpha = on and 1 or 0
	Minimap.ZoomIn:SetAlpha(alpha)
	Minimap.ZoomIn:EnableMouse(on)
	Minimap.ZoomOut:SetAlpha(alpha)
	Minimap.ZoomOut:EnableMouse(on)
end

-- Our day/night icon, in the top right corner of a square map. It replaces the game's DielFrame, which Show hides. It has
-- the same style as the tracking button in the top left corner (Tracking.lua).
local SKY_GLYPH, SKY_REST = 12, 0.62   -- size and opacity of the sun or moon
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
	-- Parent of the look's ring art, so it draws above the icon.
	sky.above = CreateFrame("Frame", nil, sky)
	sky.above:SetAllPoints()
	sky.above:EnableMouse(false)
	sky.ring.look = UI.LookRing(sky.ring, Make.RING, sky.above)
	sky:RegisterEvent("DIEL_CYCLE_CHANGED")
	sky:SetScript("OnEvent", SkyLook)
	sky:Hide()
	SkyLook()
end

-- Compensates for the map's scale, like SeatZoom.
local function SeatSky()
	MakeSky()
	sky:SetScale(1 / (MinimapCluster.MinimapContainer:GetScale() * Minimap:GetScale()))
	local inset = UI.BoxPixels(sky, ON_MAP)
	sky:ClearAllPoints()
	sky:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -inset, -inset)
	sky:Show()
end

-- The day/night icon, the zoom buttons and the tracking button without an active spell are only visible while the mouse is
-- over the map. `fader` animates their alpha. It keeps running while they are visible, because the map gets no OnLeave
-- when the mouse leaves it over a child button.
local FADE = UI.MOTION.slow   -- seconds
local waiting = false    -- hide them while the mouse is elsewhere. false: always visible, while the module is off
local shown = 1          -- their current alpha
local fader

local function OverMap()
	local over = Minimap:IsMouseOver()
	return not issecretvalue(over) and over
end

local shut = false   -- the map is folded: only the strip is visible
local sunk = false   -- the strip is below the map

local function Show(alpha)
	shown = alpha
	local lens = ns.Lens
	-- away: hide everything on the map. The open tracking menu covers its top, and DielFrame isn't a child of the map, so
	-- folding doesn't hide it.
	local away = shut or (lens and lens.Open())
	local dial = (away or ROUNDED.worn or (sky and sky:IsShown())) and 0 or alpha
	MinimapCluster.DielFrame:SetAlpha(ROUNDED.Game() and 1 or dial)
	if sky then sky:SetAlpha(away and 0 or alpha) end
	local letter = ns.MINIMAP.letter
	local down = away and true or false
	if letter and letter.down ~= down then
		letter.down = down
		letter:SetAlpha(down and 0 or 1)
		letter:SetMouseMotionEnabled(not down)
	end
	if zoom then zoom:SetAlpha(alpha) end
	if ns.Face then ns.Face.Furnish(alpha) end
	if lens then lens.Furnish(alpha) end
end

local function Ease(self, elapsed)
	local target = (not waiting or OverMap()) and 1 or 0
	if ns.Floor then ns.Floor.Point(target == 1) end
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
	if ns.Floor then ns.Floor.Point(on and OverMap() or false) end
	if on and OverMap() then Wake() end
end

-- WakeMap: called when the mouse enters one of our buttons on the map. FurnishMap: when the tracking menu opens or closes.
function ns.WakeMap() Wake() end
function ns.FurnishMap() Show(shown) end

-- The original anchors, saved by Keep and restored by Unplace. Frames that Edit Mode re-anchors aren't saved: for those,
-- Unplace calls the same cluster methods as Edit Mode.
local kept = {}         -- frame -> list of GetPoint results
local placed = false    -- one of our layouts is applied
local placing = false   -- true while a layout function runs, so our hooks ignore the changes it makes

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

-- Returns Edit Mode's "Header Underneath" setting.
local function Underneath(cluster)
	return cluster.GetSettingValueBool ~= nil and cluster:GetSettingValueBool(Enum.EditModeMinimapSetting.HeaderUnderneath) or false
end

local carried   -- the minimap's Shy.HUD box. nil until Carry finds it
local under, body, whole   -- the panels, see Hem

-- Placed fires SHY_MINIMAP_PLACED if any of the values below changed since the last call. During a drag it's called
-- every frame.
local told = {}   -- index -> value at the last call
-- Stores a value and returns whether it changed. A secret value can't be compared, so it always counts as changed.
local function Note(i, v)
	if issecretvalue(v) then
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
	changed = NoteRect(13, whole) or changed
	changed = Note(17, Minimap:GetEffectiveScale()) or changed
	changed = Note(18, placed) or changed
	changed = Note(19, shut) or changed
	changed = Note(20, sunk) or changed
	changed = Note(21, under ~= nil and under:IsShown() or false) or changed
	if changed then Shy:Fire("SHY_MINIMAP_PLACED") end
end

-- The map's width as resized by the player, in UIParent units. nil: not resized.
local function OwnWidth()
	if not (carried and Shy.HUD.Act.HasSize(carried)) then return nil end
	return Shy.HUD.Act.Keep(carried).w
end

-- The map's default width in MinimapContainer units (`scale` is the container's). Its panel is Shy.HUD.COLUMN wide, like
-- the pieces docked below it, and the map is at least as wide as the default minimap. With the game's layout this is the
-- width of the ring, not of the map.
local function BaseWidth(scale)
	if ROUNDED.Game() then return ROUNDED.worn.ring.w end
	local k = MinimapCluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return math.max(MAP_MIN, (Shy.HUD.COLUMN - 2 * rim) / (scale * k))
end

-- The map's width when the player hasn't resized it, in the same units. `share` counts for the whole panel, so the panel
-- has the same width with every look, however wide the look's rim is. In a layout from before Shy.Console.NewPlaces it
-- counts for the map alone, as when the layout was picked, so the map keeps its size.
local function HomeWidth(scale)
	if not share then return BaseWidth(scale) end
	if Shy.Console.NewPlaces() == false then return math.max(MAP_LEAST, BaseWidth(scale) * share) end
	if ROUNDED.Game() then return math.max(PLANNED_LEAST, BaseWidth(scale) * share) end
	local k = MinimapCluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return math.max(PLANNED_LEAST, (Shy.HUD.COLUMN * share - 2 * rim) / (scale * k))
end

-- The width the map should have now, in the same units as BaseWidth.
local function MapWidth(scale)
	local own = sizing and sizing.now or OwnWidth()
	if not own then return math.min(MAP_MOST, HomeWidth(scale)) end
	return math.min(MAP_MOST, math.max(MAP_LEAST, own / scale))
end

-- Original sizes, scales and frame levels by frame, restored by Unplace. Only the first value is saved.
local size = {}

local function KeepSize(frame)
	if not size[frame] then size[frame] = { frame:GetSize() } end
end

local scales = {}
local function KeepScale(frame)
	if not scales[frame] then scales[frame] = frame:GetScale() end
end

local levels = {}
local function KeepLevel(frame)
	if not levels[frame] then levels[frame] = frame:GetFrameLevel() end
end

-- The group finder's queue button (QueueStatusButton, "eye" in the code). We place it in the map's bottom left corner, in
-- the strip while the map is folded, or on a look's ring. It's managed by Edit Mode, whose SetPoint replacement would run
-- tainted if we called it, so use SetPointBase and ClearAllPointsBase.
local EYE = "game.QueueStatusButton"
local EYE_SIDE, EYE_IN = 45, STRIP - 4   -- its size (QueueStatusFrame.xml), and its size in the strip
local eyeHome   -- its original anchors. nil while they are in use

-- Returns the queue button, or nil if the player has moved it.
local function OurEye()
	local eye = QueueStatusButton
	if not eye or not eye.SetPointBase then return nil end
	local box = Shy.HUD.Find(EYE)
	if box and Shy.HUD.IsPlaced(box) then return nil end
	return eye
end

-- Places the queue button and returns it, or nil if OurEye returns nil.
-- s: the container's scale. before: the strip button to its right, or nil if it isn't in the strip.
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
	elseif ns.Face and ns.Face.on then
		KeepScale(eye)
		ns.Face.Eye(eye)
	elseif ROUNDED.Game() then
		-- The default anchor has a fixed offset, which only fits the ring at its default size.
		local at, to = ROUNDED.worn.queue.at, map:GetScale() * s / eye:GetScale()
		eye:SetPointBase("CENTER", map, "CENTER", at.x * to, at.y * to)
	else
		-- Clear the saved scale: Edit Mode can change it before the next fold.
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

-- An invisible frame the map and strip are positioned from. It's 15 right of the cluster's center and 4 below its top, or
-- 2 above its bottom with "Header Underneath".
local headerFrame
-- Anchor point -> its position in a rect, as a fraction of the width and height.
local AT = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
	RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- Creates headerFrame if needed, anchors it and returns it. It's anchored to the same point of the cluster that the
-- cluster itself is anchored by. The game resizes the cluster to fit its children, and that point is the only one that
-- doesn't move then.
-- Must be hidden when no layout of ours is applied: the cluster's Layout includes every visible child in its size.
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

-- The line between the strip's buttons and the clock. It's a child of headerFrame, because the map is hidden when folded.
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

-- Returns the map's horizontal offset from the header, in MinimapContainer units.
-- width: the map's width in those units. yours: the player has moved the map.
--   - Cluster anchored by its right or left side: aligns the panel with that side, so it stays there when resized.
--   - Anchored by its center: 0, or less if the panel would extend past the cluster's right side.
--   - Moved by the player: 0, or enough to keep the panel on the screen.
local function Inside(cluster, header, width, yours)
	-- These are all in screen pixels (GetScaledRect). The return value is converted.
	local hl, _, hw = header:GetScaledRect()
	local cl, _, cw = cluster:GetScaledRect()
	local ul, _, uw = UIParent:GetScaledRect()
	if not (hl and hw and cl and cw and ul and uw) then return 0 end
	if issecretvalue(hl) or issecretvalue(hw) or issecretvalue(cl) or issecretvalue(cw) then return 0 end
	if hw <= 0 or cw <= 0 or uw <= 0 then return 0 end   -- not laid out yet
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

local ground, low   -- the backgrounds of `under` and `body`, from kit:Plate (PaintGround)

-- How far the current look moves the header text down.
local function StripDrop()
	if not laid then return 0 end
	return UI.HeadDrop(ground)
end

local REACH = STRIP + MAP_DROP   -- how far the panel extends above the map

-- The margin between the map and the panel's sides and bottom, in UIParent units. It's the thickness of the look's panel
-- border.
local function Rim()
	local h = ground and ground.look
	if not h then return RIM end
	local l, _, r, b = UI.LookHold(h, UI.Per(UIParent))
	return math.max(l, r, b)
end

-- Passes the square map's position in the panel to the look (UI.LookContent). Some looks draw a recessed border around it.
local function Hold()
	local h, b = ground and ground.look, low and low.look
	local open = not shut and not ROUNDED.worn
	if h then
		if not sunk and open then
			local g = CACHE.holdGround
			g[1], g[2], g[3], g[4] = rim, REACH, rim, rim
			UI.LookContent(h, g)
		else
			UI.LookContent(h, nil)
		end
	end
	if b then
		if sunk and open then
			local g = CACHE.holdBody
			g[1], g[2], g[3], g[4] = rim, rim, rim, rim
			UI.LookContent(b, g)
		else
			UI.LookContent(b, nil)
		end
	end
end

-- Anchors the panels to the map. They're children of UIParent, not of MinimapCluster.
--   under   the panel behind the strip and the map, or only behind the strip if that's below the map
--   body    the panel behind the map if the strip is below it, otherwise hidden
--   whole   an invisible frame that covers both, for measuring
local function Hem()
	under:ClearAllPoints()
	body:ClearAllPoints()
	whole:ClearAllPoints()
	local side, foot = rim + ROUNDED.side, rim + ROUNDED.foot
	if sunk then
		under:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT", -side, -foot)
		under:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", side, -foot)
		under:SetHeight(UI.FOLDED)
		body:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -side, rim + ROUNDED.top)
		body:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", side, -foot)
		body:SetShown(not shut)
		whole:SetPoint("BOTTOMLEFT", under, "BOTTOMLEFT")
		whole:SetPoint("TOPRIGHT", shut and under or body, "TOPRIGHT")
		Hold()
		return
	end
	body:Hide()
	under:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -side, REACH + ROUNDED.top)
	under:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", side, REACH + ROUNDED.top)
	if shut then
		under:SetHeight(UI.FOLDED)
	else
		under:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, -foot)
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
		whole = CreateFrame("Frame", nil, under)
		whole:EnableMouse(false)
		Hem()
		-- Registers the panels with immersive mode, which fades them.
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then
			immersion.Watch("minimap", under, "housing")
			immersion.Watch("minimap", body, "housing")
		end
	end
	return under
end

-- Folding: hides the map and leaves the strip. The state is saved in T.db.mapShut.
local fold, head   -- our button over the whole strip, and its UI.PieceHead (title and arrow)
local house        -- the `house` argument of UI.PieceHead for our panel (MakeFold)

-- The distance from the strip's top edge to the middle of its text.
local function StripMid()
	if laid and house then return UI.PieceMid(house) end
	return UI.HEAD_MID + StripDrop()
end
local editing = false   -- Edit Mode is open
local own = false  -- true during ShowMap, so Followed ignores the change

-- Whether the map should be folded. Always false in Edit Mode, so the map can be resized there.
local function Wanted()
	return ns.T.db.mapShut == true and not editing
end

local function ShowMap(on)
	on = on and not C_GameRules.IsGameRuleActive(Enum.GameRule.MinimapDisabled)
	if Minimap:IsShown() == on then return end
	own = true
	Minimap:SetShown(on)
	own = false
end

-- Which buttons fit in the strip. Buttons that don't fit are moved to the menu of ShyCore's minimap button
-- (Shy.MinimapFit). The measurements are from the last layout, so FIT.Again can check new text without a new layout.
--   wide    the panel's width
--   fixed   width that is always used: both ends, and the queue button while it's in the strip
--   hours   whether the clock is shown
--   clock   the clock button's width as set by FitClock, or nil
--   SLACK   extra width for the zone name, because a rounding error would truncate it
local FIT = { wide = 0, fixed = 0, hours = false, SLACK = 1 }

-- Returns the width left for buttons, after the zone name and the clock.
function FIT.Room()
	local name = head and head:Need() or 0
	local time = FIT.hours and (FIT.clock or TimeManagerClockButton:GetWidth()) + 2 * STRIP_SEP + 1 or 0
	return FIT.wide - FIT.fixed - name - time
end

-- calendar, tracking, mail: the Shy.MinimapPiece entries for the game's buttons. We set `on` for those to show in the
-- strip or the menu. Shy.MinimapFit sets `folded` on those that are in the menu.
local TOOLS = {}

-- The text beside the calendar's menu row: the number of pending invites, or today's date.
local function Today()
	local invites = C_Calendar.GetNumPendingInvites()
	if invites > 0 then return UI.Wrap(UI.colors.alert, invites == 1 and "1 invite" or invites .. " invites") end
	local now = date("*t")
	return CALENDAR_FULLDATE_MONTH_NAMES[now.month] .. " " .. now.day
end

function TOOLS.Make()
	if TOOLS.calendar or not Shy.MinimapPiece then return end
	local rank = Shy.MINIMAP_RANK
	TOOLS.calendar = Shy.MinimapPiece({ id = "calendar", rank = rank.calendar, label = "Calendar",
		icon = function() return { GLYPH.calendar, UI.colors.dim } end, detail = Today,
		secure = { type = "click", clickbutton = GameTimeFrame } })
	TOOLS.tracking = Shy.MinimapPiece({ id = "tracking", rank = rank.tracking, loose = true, label = "Tracking",
		sub = "What the minimap shows", icon = function() return UI.MenuGlyph("track") end })
	-- Only used while the map is folded. Otherwise the mail icon on the map is shown.
	TOOLS.mail = Shy.MinimapPiece({ id = "mail", rank = rank.mail, menu = true, alert = true, label = "Mail waiting",
		icon = function() return { GLYPH.mail, UI.colors.alert } end, sub = function()
			local from = Shy.Facts.MailFrom()
			return #from > 0 and ("From " .. table.concat(from, ", ")) or nil
		end })
end

-- Sizes the clock button to its text, because the default width of 40 is too narrow for "12:59" in some fonts. Returns
-- whether the width changed. Not used in the round layouts, where the look sets the size.
local function FitClock()
	if InCombatLockdown() or ROUNDED.ringed then return false end
	local words = TimeManagerClockTicker:GetUnboundedStringWidth()
	if issecretvalue(words) then return false end
	local wide = math.max(BUTTON, math.ceil(words) + 2 * PAD)
	if wide == FIT.clock then return false end
	FIT.clock = wide
	KeepSize(TimeManagerClockButton)
	TimeManagerClockButton:SetWidth(wide)
	return true
end

-- Whether the map should be above the strip, because there's no room on the screen below it. Doesn't change during a
-- resize drag, so the resize handles stay where they are.
local function Low(cluster)
	if editing or Underneath(cluster) then return false end
	if sizing then return sunk end
	return Shy.HUD.TurnedUp(carried)
end

-- The parts that have an option. calendar, clock, mail, tracking: the option's value. on: the module is enabled.
-- folded: the game's tracking button is hidden (PIECE.Track).
local PIECE = { on = false, calendar = true, clock = true, mail = true, tracking = true, folded = false }

-- Hides a frame with alpha and disables its mouse input, or undoes that. Hide() wouldn't work: the game calls Show() on
-- these frames.
function PIECE.Out(frame, out)
	if not frame then return end
	frame:SetAlpha(out and 0 or 1)
	frame:EnableMouse(not out)
end

-- Shows or hides the game's tracking button. folded: hide it, because tracking is in ShyCore's menu or our tracking button
-- is on the map (ns.Lens, Tracking.lua).
function PIECE.Track(folded)
	PIECE.folded = folded
	local tracking = MinimapCluster.Tracking
	local out = folded or (PIECE.on and not PIECE.tracking)
	PIECE.Out(tracking, out)
	-- The child button takes mouse input separately, and would block clicks on the strip.
	if tracking.Button then tracking.Button:EnableMouse(not out) end
end

-- Whether there is unread mail and the option and game rules allow showing it.
function PIECE.Mail()
	return PIECE.mail and not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameMailNotificationDisabled)
		and Shy.Facts.Mail() == true
end
-- Returns the queue button if it's shown and the player hasn't moved it, otherwise nil.
function PIECE.Eye()
	local eye = OurEye()
	return eye ~= nil and eye:IsShown() and eye or nil
end

-- Our mail icon ("letter" in the code), at the top center of the map while there is unread mail. It replaces the game's
-- icon, which PIECE.Stand hides. It passes clicks through to the map. A dark glow and a drop shadow separate it from
-- bright terrain.
PIECE.LETTER = {
	map = 16, tall = 12,                   -- texture size, and the height of the envelope in it
	shade = 0.9, wide = 2.2, high = 1.7,   -- glow: alpha, then width and height as multiples of the texture's
	under = 0.8, drop = 1,                 -- shadow: alpha, then offset
}

function PIECE.Ink()
	local letter = PIECE.letter
	UI.Tint(letter.glyph, letter.over and Shy.Theme.light or Shy.Theme.icon)
	if ns.Face then ns.Face.LetterLit(letter.over) end
end

-- OnEnter of the mail icon: shows a tooltip with the latest senders.
function PIECE.Wrote(letter)
	letter.over = true
	PIECE.Ink()
	Wake()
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
	ns.MINIMAP.letter = letter   -- for Show and tests
	PIECE.Ink()
	return letter
end

-- Shows or hides the mail icon.
function PIECE.Letter()
	local letter = PIECE.letter
	if not letter then return end
	local on, was = PIECE.on and laid and PIECE.seated and not shut and PIECE.Mail(), letter:IsShown()
	letter:SetShown(on and true or false)
	-- Some looks have an animation for it: "fresh" for new mail, "again" for mail that was already there.
	if ns.Face and (on and true or false) ~= was then ns.Face.Post(on and (PIECE.came and "fresh" or "again") or nil) end
	if on then PIECE.came = false end
	if not on and letter.over then
		letter.over = false
		PIECE.Ink()
		UI.TipHide(letter)
	end
end

-- Places the mail icon: where the look has it (Face.lua), or at the top of the map, compensating for the map's scale.
function PIECE.Seat()
	local letter, L = PIECE.MakeLetter(), PIECE.LETTER
	local art = L.map
	local ringed = ns.Face ~= nil and ns.Face.on
	letter.glyph:SetShown(not ringed)
	letter.under:SetShown(not ringed)
	letter.shade:SetShown(not ringed)
	if ringed then
		ns.Face.Letter(letter)
		PIECE.seated = true
		PIECE.Letter()
		return
	end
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

function PIECE.Unseat()
	PIECE.seated = false
	if PIECE.letter then PIECE.letter:ClearAllPoints() end
	PIECE.Letter()
end

-- Called when mail arrives or is read.
function PIECE.Said()
	PIECE.Letter()
	if TOOLS.mail then
		TOOLS.mail.on = shut and PIECE.Mail() and true or false
		FIT.Again()
	end
end

-- Shows or hides the game's calendar, clock, mail and tracking buttons by their options. Shows all if the module is
-- disabled.
function PIECE.Stand()
	local folded = TOOLS.calendar ~= nil and TOOLS.calendar.folded
	PIECE.Out(GameTimeFrame, PIECE.on and (folded or not PIECE.calendar))
	PIECE.Out(TimeManagerClockButton, PIECE.on and not PIECE.clock)
	local flags = MinimapCluster.IndicatorFrame
	PIECE.Out(flags and flags.MailFrame, PIECE.on and (laid and not ROUNDED.Game() or not PIECE.mail))
	PIECE.Letter()
	PIECE.Track(PIECE.folded)
end

-- Measures the strip and calls Shy.MinimapFit, which decides which buttons fit beside the zone name and the clock.
-- wide: the strip's width. inset: unusable width at its right end. hours: the clock is shown. lensed: our tracking button
-- is on the map, so tracking needs no place in the strip. tracking: MinimapCluster.Tracking.
function FIT.Weigh(wide, inset, hours, lensed, tracking)
	FIT.wide, FIT.hours = wide, hours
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

-- Anchors headerFrame and the map for the cluster's current size and returns that size. Has to be called again if the
-- cluster's size changes afterwards.
-- width, yours: see Inside. s: the container's scale. k: the map's scale.
local function Hang(cluster, width, yours, k, s)
	local header, map = Header(cluster), Minimap
	local w, h = cluster:GetSize()
	map:ClearAllPoints()
	local x = MAP_X / s + Inside(cluster, header, width, yours)
	if Underneath(cluster) then
		map:SetPoint("BOTTOM", header, "TOP", x / k, (MAP_DROP + ROUNDED.foot) / s / k)
	elseif sunk then
		-- The strip has the same position as with the map below it.
		map:SetPoint("BOTTOM", header, "BOTTOM", x / k, (STRIP + rim + ROUNDED.foot) / s / k)
	else
		map:SetPoint("TOP", header, "BOTTOM", x / k, -(MAP_DROP + ROUNDED.top) / s / k)
	end
	return w, h
end

-- Saves everything Unplace restores for a frame. Face.lua calls it before it changes one of the game's frames.
function ROUNDED.Keep(frame)
	Keep(frame)
	KeepSize(frame)
	KeepScale(frame)
	KeepLevel(frame)
end

-- Hides Face.lua's ring and restores the size, scale and frame level of the game's buttons on it. Their anchors are set by
-- the next layout.
function ROUNDED.Give(cluster)
	if not ROUNDED.ringed then return end
	ROUNDED.ringed = false
	ns.Face.Off()
	local tracking = cluster.Tracking
	for _, frame in pairs({ GameTimeFrame, tracking, tracking.Button, MinimapBackdrop, clock and TimeManagerClockButton or nil }) do
		if frame ~= MinimapBackdrop then
			if scales[frame] then frame:SetScale(scales[frame]) end
			if size[frame] then frame:SetSize(size[frame][1], size[frame][2]) end
		end
		if levels[frame] then frame:SetFrameLevel(levels[frame]) end
	end
	FIT.clock = nil
	ROUNDED.Ink()
	-- The square map's border and panel art were last fitted while the map had its round size.
	if not (PIECE.on and laid) or ROUNDED.worn then return end
	if CACHE.line.to then CACHE.kit:Plate(MinimapBackdrop, CACHE.line) end
	for _, set in pairs({ ground, low }) do
		if set.look then UI.LookFit(set.look) end
	end
end

-- Places the buttons of a round map with Face.lua. The strip only has the zone name, all buttons are where the look has
-- them. Returns the distance from the map's bottom to the label there (Floor.lua).
--   s, k      the container's and the map's scale
--   side      distance from the map's side to the panel's
--   edge, y   vertical position of the strip's middle: offset y from the map's "TOP" or "BOTTOM"
function ROUNDED.Lay(cluster, s, k, side, edge, y)
	local map, face = Minimap, ROUNDED.worn
	local hours = clock and PIECE.clock
	if ROUNDED.ringed and ROUNDED.ringed ~= face then ROUNDED.Give(cluster) end
	ROUNDED.ringed = face
	TOOLS.Make()
	if TOOLS.calendar then
		TOOLS.calendar.on, TOOLS.tracking.on, TOOLS.mail.on = false, false, false
		if not face.strip then Shy.MinimapFit(nil) end
	end
	-- For a look with `strip`, Face.lua calls Shy.MinimapFit and Shy.MinimapStrip.
	if not face.strip then Shy.MinimapStrip() end
	if dividerFrame then dividerFrame:Hide() end
	PIECE.Out(GameTimeFrame, not PIECE.calendar)
	local pieces = CACHE.pieces
	pieces.clock, pieces.tracking, pieces.under, pieces.header = hours, PIECE.tracking, under, headerFrame
	pieces.calendar = PIECE.calendar
	pieces.panel, pieces.edge, pieces.y, pieces.low = 2 * side + map:GetWidth() * k * s, edge, y, sunk
	ns.Face.Lay(face, 1 / (s * k), map:GetWidth() * k * s, ROUNDED.Keep, pieces)
	-- Draws the north pointer above the ring.
	KeepLevel(MinimapBackdrop)
	MinimapBackdrop:SetFrameLevel(map:GetFrameLevel() + OVER)
	PaintRing(CACHE.kit)   -- the game resets its art when "Rotate Minimap" changes
	PIECE.Track(not PIECE.tracking)
	ROUNDED.Ink()
	local zoneButton = cluster.ZoneTextButton
	Keep(zoneButton)
	KeepSize(zoneButton)
	zoneButton:SetHeight(BUTTON)
	zoneButton:ClearAllPoints()
	zoneButton:SetPoint("LEFT", map, edge .. "LEFT", ZONE_IN - side, y)
	zoneButton:SetPoint("RIGHT", map, edge .. "RIGHT", side - ZONE_IN, y)
	Keep(AddonCompartmentFrame)
	AddonCompartmentFrame:ClearAllPoints()
	AddonCompartmentFrame:SetPoint("RIGHT", zoneButton, "RIGHT")
	return ns.Face.Foot(hours)
end

-- Places the buttons in the strip, for a square map or a folded round one. From left to right: zone name, tracking,
-- ShyCore's buttons, divider, clock, calendar. Returns the leftmost button, which limits the zone name's width.
-- wide: the panel's width. edge, y: see ROUNDED.Lay.
function ROUNDED.Strip(cluster, wide, edge, y)
	local map, tracking = Minimap, cluster.Tracking
	ROUNDED.Give(cluster)
	local inset = house and UI.PieceLeft(house) or rim + ZONE_IN + STRIP_GAP
	local right = house and UI.PieceRight(house) or inset
	-- Some looks have a fold button at the right end.
	local mark = head and head:MarkIn()
	if mark then right = right + mark + ZONE_IN + STRIP_GAP end
	local out = rim + ROUNDED.side + PAD - right   -- x of the rightmost button's right edge, from the map's right
	if clock then FitClock() end
	local hours = clock and PIECE.clock
	local lensed = ns.Lens ~= nil and ns.Lens.Stands() and true or false
	FIT.Weigh(wide, right, hours, lensed, tracking)
	local calendar, track = TOOLS.calendar, TOOLS.tracking
	local day = PIECE.calendar and not (calendar and calendar.folded)
	PIECE.Out(GameTimeFrame, not day)
	Keep(tracking)
	Keep(GameTimeFrame)
	KeepSize(GameTimeFrame)
	GameTimeFrame:ClearAllPoints()
	GameTimeFrame:SetSize(BUTTON, BUTTON)
	GameTimeFrame:SetPoint("RIGHT", map, edge .. "RIGHT", out, y)
	-- The leftmost of the clock and calendar, or nil if both are off.
	local last = day and GameTimeFrame or nil
	if clock then
		Keep(TimeManagerClockButton)
		TimeManagerClockButton:ClearAllPoints()
		if day then
			TimeManagerClockButton:SetPoint("RIGHT", GameTimeFrame, "LEFT", -STRIP_GAP, 0)
		else
			TimeManagerClockButton:SetPoint("RIGHT", map, edge .. "RIGHT", out, y)
		end
		if hours then last = TimeManagerClockButton end
	end
	Keep(AddonCompartmentFrame)
	AddonCompartmentFrame:ClearAllPoints()
	AddonCompartmentFrame:SetPoint("RIGHT", last or GameTimeFrame, "LEFT", -STRIP_GAP, 0)
	-- The buttons left of the divider are anchored to it, so it's placed even if it's hidden.
	local divider = Divider(headerFrame)
	divider:ClearAllPoints()
	if hours then
		divider:SetPoint("RIGHT", TimeManagerClockTicker, "LEFT", -STRIP_SEP - PAD, -CLOCK_Y)
	elseif last then
		divider:SetPoint("RIGHT", last, "LEFT", -STRIP_SEP, 0)
	else
		divider:SetPoint("LEFT", map, edge .. "RIGHT", out, y)
	end
	divider:SetShown(last ~= nil)
	local row = Shy.MinimapStrip(divider, last and STRIP_SEP or 0)
	tracking:ClearAllPoints()
	tracking:SetPoint("RIGHT", row, "LEFT", -STRIP_GAP, 0)
	-- Hidden with alpha only, because ShyCore's menu opens this button's dropdown.
	local folded = lensed or not PIECE.tracking or (track ~= nil and track.folded) or false
	PIECE.Track(folded)
	return folded and row or tracking
end

-- Raises the calendar, tracking and clock buttons above the fold button, which would otherwise take their clicks.
function ROUNDED.Raise(cluster)
	local over = fold:GetFrameLevel() + 1
	for i = 1, 3 do
		local tool = i == 1 and GameTimeFrame or i == 2 and cluster.Tracking or clock and TimeManagerClockButton or nil
		if tool and tool:GetFrameLevel() < over then
			KeepLevel(tool)
			tool:SetFrameLevel(over)
		end
	end
end

-- Registers the default minimap's art with UI.GameTint, which tints it if the look's tint option is on. on: false
-- unregisters it and restores the original colors.
function ROUNDED.Tint(on)
	if (ROUNDED.tinted or false) == on then return end
	ROUNDED.tinted = on
	local cluster, dial = MinimapCluster, MinimapCluster.DielFrame
	local k, look = on and 1, on and ROUNDED.worn.look or nil
	-- A gradient runs across the whole minimap, not each button.
	local function Tint(t)
		if on and CACHE.kit then CACHE.kit:Untint(t) end
		Shy.Theme.Along(t, on and cluster or nil)
		UI.GameTint(t, k, look)
	end
	for _, button in ipairs({ cluster.ZoneTextButton, cluster.Tracking.Button, GameTimeFrame, AddonCompartmentFrame }) do
		Tint(button.StateTexture)
	end
	Tint(MinimapCompassTexture)
	Tint(MinimapCompassTextureUnderlay)
	-- Background is the picture of the sun or moon. It isn't tinted.
	for _, region in ipairs({ dial:GetRegions() }) do
		if region ~= dial.Background then Tint(region) end
	end
end

-- Offsets for the default minimap when there's no room below its header, so the map is above it.
--   LEFT, UP   from headerFrame's top center to the zone button's
--   LAP        overlap of the container and the zone button, the same as with Edit Mode's "Header Underneath"
ROUNDED.TURN = { LEFT = -5, UP = 4, LAP = 1 }

-- The header's frames other than the zone button. They're anchored to it or to each other, so they follow it.
function ROUNDED.Row(cluster)
	return GameTimeFrame, cluster.Tracking, AddonCompartmentFrame, cluster.IndicatorFrame, clock and TimeManagerClockButton or nil
end

-- Stretches only the middle of the zone button's art. The game sets the atlas again on every state change, which resets
-- the margins.
function ROUNDED.Slice()
	if not ROUNDED.Game() then return end
	local button, cap = MinimapCluster.ZoneTextButton, ROUNDED.worn.bar.cap
	for i = 1, 2 do
		local t = i == 1 and button.StateTexture or button.AddTexture
		t:SetTextureSliceMargins(cap, 0, cap, 0)
		t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
		t:SetAllPoints(button)
	end
end

-- Lays out the default header at the look's scale, centered over the map and wider than its ring (face.bar). k: the map's
-- size relative to the default. turned: the header is under the map because there's no room below it.
function ROUNDED.Bar(cluster, k, turned)
	local bar, zoneButton, flags = ROUNDED.worn.bar, cluster.ZoneTextButton, cluster.IndicatorFrame
	local c = bar.scale
	KeepSize(zoneButton)
	KeepScale(zoneButton)
	zoneButton:SetScale(c)
	for _, frame in pairs({ ROUNDED.Row(cluster) }) do
		KeepScale(frame)
		frame:SetScale(c)
	end
	zoneButton:SetWidth(math.max(bar.least, math.floor(bar.wide * k / c - bar.ends + 0.5)))
	zoneButton:ClearAllPoints()
	if turned then
		zoneButton:SetPoint("TOP", headerFrame, "TOP", ROUNDED.TURN.LEFT / c, ROUNDED.TURN.UP / c)
	elseif sunk then
		zoneButton:SetPoint("BOTTOM", cluster, "BOTTOM", 10 / c, 8 / c)
	else
		zoneButton:SetPoint("TOP", cluster, "TOP", 10 / c, 0)
	end
	-- The mail icon is centered under the tracking button, as the addon button is under the calendar.
	flags:ClearAllPoints()
	flags:SetPoint(sunk and "BOTTOMLEFT" or "TOPLEFT", zoneButton, sunk and "TOPLEFT" or "BOTTOMLEFT", bar.mail, 0)
	ROUNDED.Slice()
	if not ROUNDED.sliced then
		ROUNDED.sliced = true
		hooksecurefunc(zoneButton, "OnButtonStateChanged", ROUNDED.Slice)
	end
end

-- Applies the layout for looks with `minimap.face.game`: the default minimap with a larger header (ROUNDED.Bar). At its
-- default size, no other frame is moved relative to the cluster. Adds the player's size, folding, and the map above the
-- header if there's no room below. Must not run in combat.
function ROUNDED.Stay(cluster)
	local face, map, container, zoneButton = ROUNDED.worn, Minimap, cluster.MinimapContainer, cluster.ZoneTextButton
	local header, ring = Header(cluster), face.ring
	header.ignoreInLayout = true   -- so it doesn't change the cluster's size
	header:Show()
	placing = true
	shut, rim = Wanted(), 0
	local s = container:GetScale()
	MAP_RANGE.least[1], MAP_RANGE.least[2] = MAP_LEAST * s, MAP_LEAST * s
	MAP_RANGE.most[1], MAP_RANGE.most[2] = MAP_MOST * s, MAP_MOST * s
	local k = MapWidth(s) / ring.w
	if math.abs(k - 1) < 0.001 then k = 1 end
	ROUNDED.side = (ring.w - face.across) / 2 * k * s
	ROUNDED.ringed = face
	ShowMap(not shut)
	container:SetAlpha(shut and 0 or 1)   -- hides DielFrame and PlayerCoords, which aren't children of the map
	cluster:EnableMouse(not shut)

	KeepScale(map)
	map:SetScale(k)
	local relay = math.abs(container:GetWidth() - ring.w * k) > 0.01
	if relay then container:SetSize(ring.w * k, ring.h * k) end
	local turned = Low(cluster)
	sunk = turned or Underneath(cluster)
	if turned then
		local T = ROUNDED.TURN
		container:ClearAllPoints()
		container:SetPoint("BOTTOM", header, "TOP", T.LEFT / s, (T.UP - T.LAP) / s)
		AddonCompartmentFrame:ClearAllPoints()
		AddonCompartmentFrame:SetPoint("BOTTOM", GameTimeFrame, "TOP", 0, -T.LAP)
	elseif ROUNDED.turned then
		cluster:SetHeaderUnderneath(sunk)
	end
	relay = relay or turned ~= (ROUNDED.turned or false)
	ROUNDED.turned = turned
	ROUNDED.Bar(cluster, k * s, turned)

	-- The default anchors of these two have fixed offsets, which only fit the default size.
	local dial = cluster.DielFrame
	local d = dial:GetScale()
	dial:ClearAllPoints()
	dial:SetPoint("CENTER", container, "CENTER", face.dial.x * k / d, face.dial.y * k / d)
	local coords = container.PlayerCoords
	Keep(coords)
	coords:ClearAllPoints()
	coords:SetPoint("BOTTOM", map, "BOTTOM", 0, face.coords * k)
	if k ~= 1 then PlaceEye(map, s) else UnplaceEye() end
	-- Raise these above our map pins.
	local over = map:GetFrameLevel() + OVER
	for i, frame in ipairs({ MinimapBackdrop, dial, map.ZoomIn, map.ZoomOut }) do
		KeepLevel(frame)
		frame:SetFrameLevel(i == 1 and over - 1 or over)
	end

	under:ClearAllPoints()
	if shut then
		under:SetAllPoints(zoneButton)
	else
		local low = zoneButton:GetHeight() * (turned and face.bar.scale or 1) - ROUNDED.TURN.LAP
		under:SetPoint("TOPLEFT", container, "TOPLEFT", 0, sunk and 0 or face.header)
		under:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, sunk and -low or 0)
	end
	body:Hide()
	whole:SetAllPoints(under)

	ROUNDED.Tell(shut)
	Shy.SetMinimapRim(face.rim)
	Shy.MinimapStrip()
	Shy.MinimapFit(nil)
	if dividerFrame then dividerFrame:Hide() end
	if ns.Floor then
		ns.Floor.inset, ns.Floor.quiet = face.foot * k * s, true
		ns.Floor.Seat(true, s * k)
	end
	if fold then
		fold:ClearAllPoints()
		fold:SetAllPoints(zoneButton)
		KeepLevel(fold)
		fold:SetFrameLevel(zoneButton:GetFrameLevel() + 1)
		ROUNDED.Raise(cluster)
		local name, seat = face.name, ROUNDED.seat or {}
		ROUNDED.seat = seat
		-- The title isn't scaled with the header.
		local c, wide = face.bar.scale, zoneButton:GetWidth()
		seat.to, seat.x, seat.y, seat.words = zoneButton, name.x * c, name.y * c, name.words
		seat.room = (wide - (PIECE.clock and name.room or name.bare)) * c
		seat.free = (wide - (PIECE.clock and name.free or 0)) * c
		if ground then UI.RingDress(ground, true) end
		if ns.Face then ns.Face.Plate(fold, under, 0, STRIP) end   -- hides another look's plate
		head:SetSeat(seat)
		head:Set(not shut)
		head:SetUnder(sunk)
		UI.FoldLine(house, false)
		Shy.HUD.KeepOnScreen(cluster, not editing and header or nil)
	end
	Show(shown)
	if relay then
		cluster:Layout()
		Header(cluster)   -- its anchor offsets depend on the cluster's size
	end
	placing = false
	placed = true
	if sizing and sizing.step then sizing.told = true else Placed() end
end

-- Applies the square layout, or the round one with Face.lua's ring. Must not run in combat. Offsets of the map and the
-- container are in MinimapContainer units (Edit Mode scales the container), all others in UIParent units.
local function Place(cluster)
	local container, map, header = cluster.MinimapContainer, Minimap, Header(cluster)
	header.ignoreInLayout = nil
	header:Show()
	local s = container:GetScale()
	placing = true
	shut = Wanted()
	rim = Rim()
	local yours = carried ~= nil and Shy.HUD.IsPlaced(carried)
	local width = MapWidth(s)
	MAP_RANGE.least[1], MAP_RANGE.least[2] = MAP_LEAST * s, MAP_LEAST * s
	MAP_RANGE.most[1], MAP_RANGE.most[2] = MAP_MOST * s, MAP_MOST * s
	sunk = Low(cluster)
	-- Before StripMid, which depends on it. Below the map, the strip is a separate panel, UI.FOLDED tall also while the map shows.
	if head then
		head:Set(not shut)
		head:SetAlone(sunk)
	end
	local mid = MAP_DROP + STRIP - StripMid()   -- from the map's top up to the strip's middle
	ShowMap(not shut)
	if ROUNDED.worn then
		ROUNDED.side, ROUNDED.top, ROUNDED.foot = ns.Face.Hold(ROUNDED.worn, width * s, rim, sunk and rim + StripMid() or mid, sunk)
	end
	if under then Hem() end
	Show(shown)
	-- While folded, the cluster must not block clicks where the map was.
	cluster:EnableMouse(not shut)
	-- Resized by scale, not size (see SETTLE). A round map is smaller than a square one in the same panel, because the ring
	-- and its buttons need room.
	local own = BaseWidth(s)
	local k = (width - 2 * ROUNDED.side / s) / own
	KeepSize(map)
	map:SetSize(own, own)
	KeepScale(map)
	map:SetScale(k)
	KeepScale(MinimapBackdrop)
	-- Round: scaled with the map, so the north pointer stays at the map's edge. Square: the map's scale is cancelled out,
	-- so the border keeps its thickness.
	MinimapBackdrop:SetScale(scales[MinimapBackdrop] * (ROUNDED.worn and own / MAP_MIN or 1 / k))
	Keep(map)
	local hungW, hungH = Hang(cluster, width, yours, k, s)
	container:ClearAllPoints()
	container:SetPoint("TOP", map, "TOP", 0, ROUNDED.top / s)
	container:SetSize(width, width)

	local zoneButton = cluster.ZoneTextButton
	local edge, y = "TOP", mid + ROUNDED.top   -- the strip's middle, see ROUNDED.Lay
	if sunk then edge, y = "BOTTOM", -rim - ROUNDED.foot - StripMid() end
	ROUNDED.Tell(shut)
	local first           -- the leftmost button in the strip. nil: the buttons are on the ring
	local foot = ON_MAP   -- distance from the map's bottom to the coordinates and the label there
	if ROUNDED.worn and not shut then
		foot = ROUNDED.Lay(cluster, s, k, rim + ROUNDED.side, edge, y)
	else
		first = ROUNDED.Strip(cluster, width * s + 2 * rim, edge, y)
	end
	local lens = ns.Lens and ns.Lens.Stands() and ns.Lens or nil
	-- The game's mail icon is hidden with alpha (PIECE.Stand), so the cluster's Layout still includes it. Anchored inside
	-- the map, it doesn't change the cluster's size.
	local flags = cluster.IndicatorFrame
	flags:ClearAllPoints()
	flags:SetPoint("TOPLEFT", map, "TOPLEFT", ON_MAP, -ON_MAP)
	PIECE.Seat()
	local eye = PlaceEye(map, s, shut and first or nil)
	if shut and eye and eye:IsShown() then first = eye end
	if first then
		Keep(zoneButton)
		KeepSize(zoneButton)
		zoneButton:SetHeight(BUTTON)
		zoneButton:ClearAllPoints()
		zoneButton:SetPoint("LEFT", map, edge .. "LEFT", ZONE_IN - ROUNDED.side, y)
		zoneButton:SetPoint("RIGHT", first, "LEFT", -STRIP_SEP, 0)
	end
	-- The width of the separate box some looks have for their fold button, or nil.
	local box = fold and ns.Face and ns.Face.Plate(fold, under, width * s + 2 * rim, STRIP) or nil
	-- The fold button covers the whole strip, so all of it can be clicked and dragged. The other buttons have higher frame
	-- levels. fold.room is the part that is free for the title.
	if fold then
		local room = fold.room
		room:ClearAllPoints()
		room:SetPoint("TOPLEFT", under, "TOPLEFT")
		if first then
			room:SetPoint("BOTTOMRIGHT", zoneButton, "RIGHT", 0, StripMid() - STRIP)
		else
			room:SetPoint("BOTTOMRIGHT", under, "TOPRIGHT", -(box or 0), -STRIP)
		end
		fold:ClearAllPoints()
		fold:SetPoint("BOTTOMLEFT", room, "BOTTOMLEFT")
		fold:SetPoint("TOPRIGHT", under, "TOPRIGHT")
		ROUNDED.Raise(cluster)
		-- If the look has a bar for the zone name (Face.lua's `strip`), the title is anchored to that, and our strip
		-- has no background.
		local seat = not first and ns.Face and ns.Face.Name() or nil
		if ground then UI.RingDress(ground, seat ~= nil) end
		if seat or head.seat then head:SetSeat(seat) else head:Place() end
		head:SetUnder(sunk)
		UI.FoldLine(house, not shut and not sunk)
		-- Only the strip is clamped to the screen, because the map moves above it if there's no room below.
		Shy.HUD.KeepOnScreen(cluster, not editing and header or nil)
	end

	if lens then lens.Seat() end
	SeatZoom()
	-- PlayerCoords is at the bottom center of the map, below the pins. While our floor label is shown there, Floor.lua hides
	-- it.
	local coords = container.PlayerCoords
	Keep(coords)
	coords:ClearAllPoints()
	coords:SetPoint("BOTTOM", map, "BOTTOM", 0, first and foot or foot / s)
	KeepLevel(coords)
	coords:SetFrameLevel(map:GetFrameLevel())
	if ns.Floor then ns.Floor.inset, ns.Floor.quiet = foot, false end
	if ns.Floor then ns.Floor.Seat(true, container:GetScale() * map:GetScale()) end
	local dial = cluster.DielFrame
	if dial then
		local d = dial:GetScale()
		Keep(dial)
		dial:ClearAllPoints()
		dial:SetPoint("TOPRIGHT", map, "TOPRIGHT", -ON_MAP * s / d, -ON_MAP * s / d)
	end
	-- Face.lua draws other zoom buttons and another day/night icon.
	if zoom then zoom:SetShown(not ROUNDED.worn) end
	if not ROUNDED.worn then SeatSky() elseif sky then sky:Hide() end
	Show(shown)   -- hides DielFrame if our day/night icon is shown
	-- Layout resizes the cluster to fit its children, and the map's anchors depend on the cluster's size. Repeat until the
	-- size stays the same, at most twice.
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
	-- During a resize drag the position isn't final: ShyCore anchors the map after this and then fires SHY_HUD_SIZING.
	if sizing and sizing.step then sizing.told = true else Placed() end
end

local STAND = "minimap"   -- the ns.AfterCombat key
local want = false   -- whether Stand should apply one of our layouts or the default one
local Stand

-- Called when the zone name, the time or the font changes. Only applies the layout again if a button has to move between
-- the strip and the menu.
function FIT.Again()
	if not (placed and want and TOOLS.calendar) or ROUNDED.ringed then return end
	if Shy.MinimapFit(FIT.Room()) then ns.AfterCombat(STAND, Stand) end
end

-- Called when the queue button is shown or hidden.
function FIT.Said()
	if placed and want then ns.AfterCombat(STAND, Stand) end
end

-- Applies the layout again on the next frame. Several calls in a frame are combined into one.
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

-- Restores the default layout. Must not run in combat.
local function Unplace(cluster)
	if sky then sky:Hide() end
	PIECE.Track(false)
	PIECE.Unseat()
	cluster.MinimapContainer.PlayerCoords:SetAlpha(1)
	if ns.Floor then ns.Floor.Seat(false) end
	if not placed then return end
	placed = false
	placing = true
	shut, sunk = false, false
	if head then head:SetUnder(false) end
	Shy.HUD.KeepOnScreen(cluster, nil)
	if body then body:Hide() end
	FIT.clock = nil
	ROUNDED.ringed, ROUNDED.turned = false, false
	if TOOLS.calendar then
		TOOLS.calendar.on, TOOLS.tracking.on, TOOLS.mail.on = false, false, false
		Shy.MinimapFit(nil)
	end
	if ROUNDED.stays then
		ROUNDED.stays = false
		Shy.SetMinimapRim(nil)
		cluster.MinimapContainer:SetAlpha(1)
		if head then head:SetSeat(nil) end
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
	-- Clear all anchors before restoring any: if they were restored one frame at a time, two frames could be anchored to
	-- each other, which is an error. The anchors set here for the container and IndicatorFrame are temporary.
	-- SetHeaderUnderneath below sets the final ones.
	for frame in pairs(kept) do frame:ClearAllPoints() end
	container:ClearAllPoints()
	container:SetPoint("TOPRIGHT", cluster, "TOPRIGHT")
	if cluster.IndicatorFrame then
		cluster.IndicatorFrame:ClearAllPoints()
		cluster.IndicatorFrame:SetPoint("TOPRIGHT", cluster, "TOPRIGHT")
	end
	for frame in pairs(kept) do Give(frame) end
	Shy.MinimapStrip()
	if dividerFrame then dividerFrame:Hide() end
	if headerFrame then headerFrame:Hide() end   -- must be hidden before Layout below
	UnplaceEye()
	local art = C_Texture.GetAtlasInfo(GetCVarBool("rotateMinimap") and "UI-HUD-Minimap-Frame-Pointer" or "UI-HUD-Minimap-Frame")
	container:SetSize(art and art.width or 215, art and art.height or 226)
	cluster:SetHeaderUnderneath(Underneath(cluster))   -- anchors the container, the zone button and IndicatorFrame
	cluster:SetEditModeScale(container:GetScale())      -- anchors DielFrame
	cluster:Layout()
	placing = false
	Placed()
end

-- Applies the selected layout, or Unplace if `want` is false. Must not run in combat.
function Stand()
	local game = want and ROUNDED.Game()
	-- ROUNDED.Stay and Place both expect the default anchors, so restore them when switching between the two.
	if want and placed and game ~= ROUNDED.stays then
		Unplace(MinimapCluster)
		if fold then fold:Show() end
	end
	if game then
		ROUNDED.stays = true
		ROUNDED.Stay(MinimapCluster)
	elseif want then
		Place(MinimapCluster)
	else
		Unplace(MinimapCluster)
	end
	-- The default size, used by "Reset size".
	if want and carried and Shy.HUD.Made then
		local s = MinimapCluster.MinimapContainer:GetScale()
		local base = HomeWidth(s) * s
		Shy.HUD.Made(carried, base, base)
	end
end

-- Creates the fold button. In combat, a click only turns the arrow. The map is folded after combat.
local function MakeFold(cluster)
	if fold then return end
	house = setmetatable({ headTo = Under() },
		{ __index = function(_, key) return ground and ground[key] end })
	fold = CreateFrame("Button", nil, Header(cluster))
	fold.ignoreInLayout = true   -- so the cluster's Layout doesn't include it
	fold:EnableMouse(true)
	fold:RegisterForClicks("LeftButtonUp")
	-- `lay` centers the zone name if the buttons are on a ring.
	head = UI.PieceHead(house, { button = fold, title = GetMinimapZoneText(), ink = ZoneInk, lay = function(h)
		if h.seat or not (ROUNDED.ringed and fold.room) then return end
		h.title:ClearAllPoints()
		h.title:SetPoint("CENTER", fold.room, "TOP", 0, -StripMid())
	end })
	fold:SetScript("OnClick", function()
		if carried and Shy.HUD.WasDragged(carried) then return end
		ns.T.db.mapShut = not ns.T.db.mapShut
		head:Set(not ns.T.db.mapShut)
		ns.AfterCombat(STAND, Stand)
	end)
	-- The space for the title, from the panel's left edge to the leftmost button.
	fold.room = CreateFrame("Frame", nil, fold)
	fold.room.ignoreInLayout = true
	fold.room:SetScript("OnSizeChanged", function(_, width) head:SetRoom(width) end)
end

-- Callbacks for Shy.HUD.Grip (Carry). Measured returns the map's width and height in the cluster's units. For a round map
-- that's the size of the square map in the same panel, so both shapes use the same saved size.
local function Measured()
	local w = Minimap:GetWidth() * Minimap:GetScale() * MinimapCluster.MinimapContainer:GetScale() + 2 * ROUNDED.side
	return w, w
end

-- Called for each new width while a resize handle is dragged. In combat it's applied afterwards.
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

-- For tests.
function ns.MINIMAP.Fold() return fold, head, house end
function ns.MINIMAP.Panel() return under, body, whole end
function ns.MINIMAP.Side() return rim end
function ns.MINIMAP.Sky() return sky end

-- The frame the resize handles are anchored to, or nil while the map is folded.
local function GripOn()
	if placed and not shut and under and under:IsShown() then return whole end
	return nil
end

-- Sets up dragging by the strip and the resize handles. ShyCore creates the minimap's HUD box shortly after login, so this
-- is retried every second until it exists.
local function Carry()
	if carried or not fold then return end
	carried = Shy.HUD.Adopted(MinimapCluster)
	if carried then
		Shy.HUD.Carry(carried, fold)
		carried.host = true   -- other HUD pieces can dock to it
		-- above: a frame the corner handle must be above. core: size of the corner handles, small enough not to cover the
		-- strip.
		Shy.HUD.Grip(carried, { flow = Flowed, measure = Measured, square = true, min = MAP_RANGE.least, max = MAP_RANGE.most,
			held = function() return whole end, over = GripOn, core = 8, tip = "Drag to make the map larger or smaller.",
			above = function() return zoom and zoom.cover or nil end })
		-- The function returns the height needed below the strip. If the screen has less, the map goes above the strip.
		Shy.HUD.Turns(carried, Header(MinimapCluster), function()
			local cluster = MinimapCluster
			local s = cluster.MinimapContainer:GetScale()
			local k = cluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
			-- 20: from the cluster's top to headerFrame's bottom.
			local drop = ROUNDED.Game() and ROUNDED.worn.header - 20 or MAP_DROP
			return (drop + MapWidth(s) * s + rim) * k
		end)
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
		if placed then ns.AfterCombat(STAND, Stand) end   -- the saved size can be read from now on
	else
		C_Timer.After(1, Carry)
	end
end

-- OnShow and OnHide of the Minimap: makes the game's "toggle minimap" key binding fold and unfold the map. Hiding the
-- whole UI is ignored, because IsShown is still true then. So is the away screen (Shy.Immersion.board), which hides the
-- map temporarily.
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

-- MapShut returns whether the map is folded, ShutMap folds or unfolds it. ShyDock unfolds it while a layout is previewed.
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

-- Used by ShyDock. Sets the width of the map's panel as a fraction of Shy.HUD.COLUMN (nil: 1). It has no effect once the player has
-- resized the map. Returns whether the value changed.
function ns.T:SizeMap(k)
	if k == 1 then k = nil end
	if k == share then return false end
	share = k
	if placed then ns.AfterCombat(STAND, Stand) end
	return true
end

-- The width of the map's panel in UIParent units if the player has resized the map, also while they drag. nil: not resized,
-- or the default minimap is used, which has no panel.
function ns.T:OwnMapWidth()
	if not placed or ROUNDED.stays or not (sizing and sizing.now or OwnWidth()) then return nil end
	local s = MinimapCluster.MinimapContainer:GetScale()
	return (MapWidth(s) * s + 2 * rim) * MinimapCluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- Returns the panel's left, bottom, right and top in UIParent units, then whether the strip is below the map. Returns nil
-- if there's no panel. home: return its default position, even if the player has moved it.
function ns.T:MinimapPanel(home)
	if not (placed and whole and under:IsShown()) then return nil end
	local left, bottom, right, top = UI.ScreenRect(sunk and whole or under, true)
	if not left then return nil end
	if home then
		local dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(MinimapCluster))
		left, bottom, right, top = left + dx, bottom + dy, right + dx, top + dy
	end
	return left, bottom, right, top, sunk and true or false
end

-- Whether the default minimap is used (ROUNDED.Stay), so no panel of ours is drawn around it.
function ns.T:MinimapBare()
	return placed and ROUNDED.stays
end

local function PaintGround(kit, cluster)
	-- shyLineOver: the frame the look's border must be drawn above.
	Under().shyLineOver = Minimap
	ground = kit:Plate(Under(), CACHE.ground)
	body.shyLineOver = Minimap
	low = kit:Plate(body, CACHE.body)
	-- Edit Mode and docking use the panel's size, not the cluster's.
	Shy.HUD.SetHousing(cluster, whole)
	-- The line around the map is drawn on MinimapBackdrop, which is above the map and below its buttons.
	if not ROUNDED.worn then
		CACHE.line.to = Minimap
		CACHE.line.border = MapLine()
		kit:Plate(MinimapBackdrop, CACHE.line)
	end
	if Shy.Chrome then
		local mapBox = Shy.HUD.Adopted(cluster) or "game.MinimapCluster"
		Shy.Chrome.Bind(mapBox, Under(), nil, ns.Face and ns.Face.Shade)
		Shy.Chrome.Bind(mapBox, body)
		Shy.Chrome.Bind(mapBox, MinimapBackdrop)
	end
end

-- Quiet hides the art and highlight of one of the game's buttons. OnButtonStateChanged sets the highlight's alpha again on
-- hover, so a hook resets it each time.
local skinned = false   -- the module is enabled and painted
local quieted = {}      -- button -> true once hooked, or a table whose Ink() redraws our icon on it

local function Quiet(kit, button)
	kit:Hide(button.StateTexture)
	kit:Hide(button.AddTexture)
	if quieted[button] or not button.OnButtonStateChanged then return end
	quieted[button] = true
	hooksecurefunc(button, "OnButtonStateChanged", function(self)
		if not skinned or ROUNDED.Game() then return end
		self.AddTexture:SetAlpha(0)
		-- Some looks have different art for a pressed button.
		local drawn = quieted[self]
		if type(drawn) == "table" then drawn.Ink() end
	end)
end

-- grounded: hide the game's zone name and show it as the title of our fold button. Otherwise the game's zone button is
-- restyled.
local function PaintHeader(kit, cluster, grounded)
	local button = cluster.ZoneTextButton
	if not ROUNDED.Game() then Quiet(kit, button) end
	-- With the fold button above it, a click folds the map instead of opening the world map.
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

-- Our icon on the game's tracking button.
local LENS, LENS_REST = 12, 0.62   -- icon size, and its alpha while the mouse isn't over it
local lenses = {}   -- button -> { holder, mark, art, over, Ink }

local function PaintTracking(kit, tracking)
	local button = tracking.Button
	kit:Hide(tracking.Background)
	Quiet(kit, button)
	if not ROUNDED.worn then
		CACHE.track.to = tracking
		kit:Plate(button, CACHE.track)
	end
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
		if quieted[button] then quieted[button] = lens end
		function lens.Ink()
			local lit = lens.over or button:IsMenuOpen()
			-- In the round layout, Face.lua draws the button.
			if ns.Face and ns.Face.Track(holder, lit) then
				mark:Hide()
				if lens.art then lens.art:Hide() end
				return
			end
			-- The look's art is a separate texture, so the file of `mark` never has to change.
			local art = Says("tracking")
			if art then
				local own = lens.art or holder:CreateTexture(nil, "OVERLAY")
				lens.art = own
				own:SetAtlas(art.down and button:IsDown() == true and art.down or lit and art.over or art.up, false, nil, true)
				own:SetSize(art.w, art.h)
				own:SetPoint("CENTER")
				Shy.Theme.Along(own, MinimapCluster)
				UI.GameTint(own)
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

-- Our icon on the game's calendar button.
local function PaintCalendar(kit)
	if ROUNDED.Game() then return end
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
		if quieted[button] then quieted[button] = page end
		function page.Ink()
			-- If the round layout has a day/night icon, the calendar button is behind it and shows no icon.
			if ns.Face and ns.Face.Has("dial") then
				mark:Hide()
				if page.art then page.art:Hide() end
				return
			end
			-- The atlas names have a %d for the day of the month.
			local art = Says("calendar")
			if art then
				local own = page.art or holder:CreateTexture(nil, "OVERLAY")
				page.art = own
				own:SetAtlas((art.down and button:IsDown() == true and art.down or page.over and art.over or art.up):format(C_DateAndTime.GetCurrentCalendarTime().monthDay), false, nil, true)
				own:SetSize(art.w, art.h)
				own:SetPoint("CENTER")
				Shy.Theme.Along(own, MinimapCluster)
				UI.GameTint(own)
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

-- Hides the addon compartment button. Uses alpha, because the game calls Show() when an addon registers with it.
local function PaintAddons()
	AddonCompartmentFrame:SetAlpha(0)
	AddonCompartmentFrame:EnableMouse(false)
end

-- Styles the clock's text: in the strip it's right-aligned with the theme's font, on a ring centered with the game's font.
-- colors: only update the color.
local function PaintClock(kit, colors)
	if ROUNDED.Game() then return end
	local ringed = ns.Face ~= nil and ns.Face.on
	if not colors then kit:FontObject(TimeManagerClockTicker, ringed and WhiteNormalNumberFont or LabelFont(11)) end
	kit:Text(TimeManagerClockTicker, Says("clock") or C.text)
	if laid and not colors then
		local at = ringed and CACHE.clockMid or CACHE.clockPt
		at[2] = TimeManagerClockButton
		if ringed then at[4], at[5] = ns.Face.Hour() end
		-- Width 0: as wide as the text.
		kit:Place(TimeManagerClockTicker, 0, nil, at)
		kit:Justify(TimeManagerClockTicker, "CENTER")
	end
end

function ROUNDED.Ink()
	for _, lens in pairs(lenses) do lens.Ink() end
	if page then page.Ink() end
	if clock and CACHE.kit then PaintClock(CACHE.kit) end
end

-- Tints all regions of DielFrame except bg, the picture of the sun or moon.
local function PaintDialRegions(kit, bg, metal, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region and region ~= bg then kit:Tint(region, metal) end
	end
end
local function PaintDial(kit, dial)
	PaintDialRegions(kit, dial.Background, C.metal, dial:GetRegions())
end

-- Hides our icons and zoom buttons and shows the game's.
function ROUNDED.Bare()
	for _, lens in pairs(lenses) do lens.holder:Hide() end
	if page then page.holder:Hide() end
	if zoom then zoom:Hide() end
	Theirs(true)
	AddonCompartmentFrame:SetAlpha(1)
	AddonCompartmentFrame:EnableMouse(true)
end

-- Paints everything. colors: only update what depends on the theme's colors. Regions colored with UI.Tint and the panels
-- are updated by ShyCore. The layout is applied again if the border thickness or header insets changed.
local dressed = {}   -- chrome, face: the values the last paint used, compared in Recolors
local function Dress(m, kit, colors)
	local cluster = MinimapCluster
	dressed.chrome = Chrome()
	if colors then
		if ROUNDED.Game() then return end
		PaintRing(kit)
		if not laid then PaintHeader(kit, cluster, false) end
		if not ROUNDED.worn then
			if laid then
				CACHE.line.to = Minimap
				CACHE.line.border = MapLine()
				kit:Plate(MinimapBackdrop, CACHE.line)
			end
			CACHE.track.to = cluster.Tracking
			kit:Plate(cluster.Tracking.Button, CACHE.track)
		end
		if page then page.Ink() end
		local lens = lenses[cluster.Tracking.Button]
		if lens then lens.Ink() end
		if clock then PaintClock(kit, true) end
		if ns.Face then ns.Face.Shade() end
		PaintDial(kit, cluster.DielFrame)
		if sky then sky.ring.look:Plain(true) end
		if laid and placed then
			local newLeft = house and UI.PieceLeft(house) or nil
			local newRight = house and UI.PieceRight(house) or nil
			if Rim() ~= CACHE.rim or StripMid() ~= CACHE.mid or newLeft ~= CACHE.left or newRight ~= CACHE.right then
				PlaceSoon(cluster)
			end
		end
		return
	end
	dressed.face = ns.Face and ns.Face.Says() or nil
	CACHE.kit, CACHE.opt = kit, m.opt
	skinned = true
	PIECE.on = true
	PIECE.calendar, PIECE.clock = m.opt.calendar ~= false, m.opt.clock ~= false
	PIECE.mail, PIECE.tracking = m.opt.mail ~= false, m.opt.tracking ~= false
	SetShape(ROUNDED.Wanted(m))
	PaintRing(kit)
	want = laid
	-- Must run before Stand, because the strip's layout depends on ns.Lens.Stands().
	if ns.Lens then ns.Lens.Stand(laid and not ROUNDED.worn and PIECE.tracking) end
	if ns.Clock then ns.Clock.Stand(true) end
	if laid then PaintGround(kit, cluster) else Shy.HUD.SetHousing(cluster, nil) end
	PaintHeader(kit, cluster, laid)
	ns.AfterCombat(STAND, Stand)   -- needs the panel and the fold button
	ROUNDED.Tint(ROUNDED.Game())
	if ROUNDED.Game() then
		ROUNDED.Bare()
		Wait(true)
		PIECE.Stand()
		return
	end
	PaintTracking(kit, cluster.Tracking)
	PaintCalendar(kit)
	PaintAddons()
	if clock then PaintClock(kit) end
	MakeZoom()
	UI.Tint(zoom.rim, RimMetal)
	SeatZoom()
	zoom:SetShown(not ROUNDED.worn)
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
	desc = "Your minimap gets a frame, a strip with the zone's name, and buttons that match your theme.",
	group = "screen",
	made = true,
	paintsOver = true,
	words = "tracking clock",
	yields = function() return Shy.Others ~= nil and Shy.Others.Drives("minimap") end,

	options = {
		{ key = "square", label = "Square map", default = true,
			desc = "The minimap is square. A rotating minimap stays round." },
		{ key = "themed", label = "Shape from theme", default = true,
			desc = "Your minimap is round when your theme has a round frame for it.",
			-- Hidden while "Square map" is off, because it has no effect then.
			shown = function() return ns.Face ~= nil and ns.Face.Says() ~= nil and not (CACHE.opt and CACHE.opt.square == false) end },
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
		-- Minimap_Update sets the zone name's text and territory color. Save the color, then apply ours again.
		hooksecurefunc("Minimap_Update", function()
			KeepZoneColor()
			if m.on then InkZone(true) end
			if m.on and head then
				head:SetTitle(GetMinimapZoneText())
				if not head.hot then UI.Ink(head.title, ZoneInk) end
				FIT.Again()
			end
		end)
		-- If the zone name is truncated, ShyCore's menu shows the full name at the top.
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
		Shy:OnFor("SHY_FACT", "mail", function(_, now, was)
			PIECE.came = now == true and was == false   -- `was` is nil at login, and mail from before isn't new
			PIECE.Said()
		end)
		-- SHY_FACT isn't fired for new mail if there already was unread mail.
		local said = CreateFrame("Frame")
		said:RegisterEvent("UPDATE_PENDING_MAIL")
		said:SetScript("OnEvent", function()
			local letter = PIECE.letter
			if letter and letter.over then PIECE.Wrote(letter) end
			if letter and letter:IsShown() and PIECE.Mail() and ns.Face then ns.Face.Post("again") end
		end)
		if QueueStatusButton then
			QueueStatusButton:HookScript("OnShow", function() FIT.Said() end)
			QueueStatusButton:HookScript("OnHide", function() FIT.Said() end)
		end
		-- The game sets the mask and the ring's art when the rotateMinimap CVar changes. The layout can depend on it too.
		hooksecurefunc(Minimap, "SetMaskTexture", function(_, asset)
			if setting then return end
			theirs = asset
			if m.on then
				local on, face = ROUNDED.Wanted(m)
				if on ~= laid or face ~= ROUNDED.worn then
					C_Timer.After(0, function() m:Refresh() end)
					return
				end
			end
			if ROUNDED.Mask() ~= asset then SetMask(ROUNDED.Mask()) end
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
			hooksecurefunc(TimeManagerClockTicker, "SetText", function()
				if placed and want and FitClock() then FIT.Again() end
			end)
			if placed then ns.AfterCombat(STAND, Stand) end
		end)
		-- Hook every method in which the game re-anchors the cluster's children.
		local cluster = MinimapCluster
		local function Again()
			SeatZoom()   -- also needed in the default layout, where PlaceSoon does nothing
			PlaceSoon(cluster)
		end
		hooksecurefunc(cluster, "SetHeaderUnderneath", Again)
		hooksecurefunc(cluster, "SetEditModeScale", Again)
		hooksecurefunc(cluster.MinimapContainer, "SetSize", Again)
		-- A folded map is unfolded while Edit Mode is open.
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			editing = true
			Again()
		end, m)
		EventRegistry:RegisterCallback("EditMode.Exit", function()
			editing = false
			Again()
		end, m)
		-- The game re-anchors the queue button too.
		if QueueStatusButton then
			hooksecurefunc(QueueStatusButton, "UpdateDefaultAnchor", Again)
			hooksecurefunc(QueueStatusButton, "SetPoint", Again)
		end
		Shy:On("SHY_HUD_LAYOUT", Again)
		Shy:On("SHY_MINIMAP_FIT", Again)   -- a button moved between the strip and the menu
		Shy:On("SHY_FONT", function()
			if not (placed and want) then return end
			if clock then FitClock() end
			if head and head.seat then head:SetSeat(head.seat) end
			FIT.Again()
		end)
		Shy:On("SHY_LOGIN", Again)
		Shy:On("SHY_WINGS", Again)
		local function StandNow()
			if placed and not InCombatLockdown() then Stand() else Again() end
		end
		Shy:On("SHY_HUD_PLACES", StandNow)
		Shy:On("SHY_CONSOLE", StandNow)
		Minimap:HookScript("OnEnter", function() Wake() end)
		-- These force a redraw of the map (see SETTLE).
		Minimap:HookScript("OnSizeChanged", Resized)
		Minimap:HookScript("OnShow", Resized)
		local loaded = CreateFrame("Frame")
		loaded:RegisterEvent("LOADING_SCREEN_DISABLED")
		loaded:SetScript("OnEvent", RedrawSoon)
	end,

	Paint = function(m, kit)
		Dress(m, kit)
	end,

	-- When the theme changes, Recolor runs if Recolors returns true, otherwise a full Paint. A full paint is needed if the
	-- metal changed, because the ring's tint has to be removed, or `minimap.face`, because the layout changes.
	Recolor = function(m, kit)
		Dress(m, kit, true)
	end,
	Recolors = function()
		return dressed.chrome == Chrome() and dressed.face == (ns.Face and ns.Face.Says() or nil)
	end,

	Clear = function(m)
		skinned = false
		if ns.Lens then ns.Lens.Stand(false) end
		if ns.Clock then ns.Clock.Stand(false) end
		ROUNDED.Bare()
		ROUNDED.Tint(false)
		InkZone(false)
		Wait(false)
		MinimapCluster.ZoneTextButton:EnableMouse(true)
		if fold then fold:Hide() end
		if not m.on then
			PIECE.on = false
			PIECE.Stand()
			Shy.HUD.SetHousing(MinimapCluster, nil)
			SetShape(false)
			want = false
			ns.AfterCombat(STAND, Stand)
		end
	end,
})
